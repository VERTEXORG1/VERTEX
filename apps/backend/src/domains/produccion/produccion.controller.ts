import type { NextFunction, Request, Response } from 'express';
import { PlantaError } from '../admin-planta/admin-planta.db';
import { verificarPasswordPropia } from '../identity/identity.service';
import { ipDe, responderError } from '../identity/responder';
import { filasDelTexto, MAX_FILAS, type FilaPegada } from './programa';
import * as svc from './produccion.service';
import { leerLote } from './vista.repository';

function responder(res: Response, err: unknown, contexto: string) {
  if (err instanceof PlantaError) {
    res.status(err.status).json({ error: err.message, mensaje: err.message, ...(err.codigo ? { codigo: err.codigo } : {}) });
    return;
  }
  responderError(res, err, contexto);
}

function rechazar(res: Response, mensaje: string) {
  res.status(400).json({ error: mensaje, mensaje });
}

const ENTERO = /^\d{1,9}$/;
const MAX_M2 = 1e10;

function idDe(req: Request): number | null {
  const v = typeof req.params.id === 'string' ? req.params.id : '';
  return ENTERO.test(v) && Number(v) > 0 ? Number(v) : null;
}

/** Nota obligatoria de 10 a 500 caracteres; null si es válida, si no el mensaje */
function errorDeNota(nota: unknown): string | null {
  if (typeof nota !== 'string' || nota.trim().length < 10) return 'La nota es obligatoria (mínimo 10 caracteres).';
  if (nota.trim().length > 500) return 'La nota admite hasta 500 caracteres.';
  return null;
}

/** Texto pegado → filas; null y responde 400 si no sirve */
function filasDe(req: Request, res: Response): FilaPegada[] | null {
  const texto: unknown = req.body?.texto;
  if (typeof texto !== 'string' || !texto.trim()) {
    rechazar(res, 'Pega las filas copiadas del Excel.');
    return null;
  }
  const filas = filasDelTexto(texto);
  if (!filas.length) {
    rechazar(res, 'No se encontraron filas en el texto pegado.');
    return null;
  }
  if (filas.length > MAX_FILAS) {
    rechazar(res, `Máximo ${MAX_FILAS} filas por carga (llegaron ${filas.length}).`);
    return null;
  }
  return filas;
}

// ---------- Validaciones previas (antes de pedir la clave, para no gastar un intento) ----------

export function validarPrograma(req: Request, res: Response, next: NextFunction) {
  if (filasDe(req, res)) next();
}

/** Edición de un programa confirmado (dec. 121): motivo y cambios por lote con solo m2_necesidad y umbral_pct; todo se valida antes de pedir la clave */
export function validarModificarPrograma(req: Request, res: Response, next: NextFunction) {
  const b = req.body ?? {};
  if (idDe(req) == null) return rechazar(res, 'El programa no es válido.');
  const motivo = typeof b.motivo === 'string' ? b.motivo.trim() : '';
  if (motivo.length < 10 || motivo.length > 300) return rechazar(res, 'El motivo es obligatorio (de 10 a 300 caracteres).');
  const c = b.cambios;
  if (c == null || typeof c !== 'object' || (Array.isArray(c) ? c.length === 0 : Object.keys(c).length === 0))
    return rechazar(res, 'No llegó ningún cambio.');
  next();
}

const MODOS = ['PROGRAMADO', 'OTRO', 'NUEVO'] as const;
const num = (v: unknown): number | null | undefined => {
  if (v == null || v === '') return null;
  const n = typeof v === 'number' ? v : typeof v === 'string' ? Number(v.replace(',', '.')) : NaN;
  return Number.isFinite(n) ? n : undefined;
};
const idOpc = (v: unknown): number | null | undefined => {
  const n = num(v);
  return n === undefined || (n !== null && !(Number.isInteger(n) && n > 0)) ? undefined : n;
};

/** Datos del siguiente lote (solo con FINALIZAR); string = mensaje de error */
function siguienteDe(b: Record<string, unknown>): svc.Siguiente | string {
  const modo = typeof b.siguiente_modo === 'string' && b.siguiente_modo.trim() ? b.siguiente_modo.trim().toUpperCase() : null;
  if (modo != null && !MODOS.includes(modo as (typeof MODOS)[number])) return 'El modo del siguiente lote no es válido (programado, otro o nuevo).';
  const loteId = idOpc(b.siguiente_lote_id), prod = idOpc(b.nuevo_producto_id), fmt = idOpc(b.nuevo_formato_id);
  const m2 = num(b.nuevo_m2), umbral = num(b.nuevo_umbral);
  if (loteId === undefined || prod === undefined || fmt === undefined) return 'Los identificadores del siguiente lote no son válidos.';
  if (m2 === undefined || (m2 !== null && !(m2 > 0 && m2 < MAX_M2))) return 'Los m² del lote nuevo deben ser mayores que cero.';
  if (umbral === undefined || (umbral !== null && !(umbral >= 0 && umbral <= 100))) return 'El umbral debe estar entre 0 y 100 %.';
  const ab = typeof b.accion_b === 'string' && b.accion_b.trim() ? b.accion_b.trim().toUpperCase() : null;
  if (ab != null && ab !== 'CANCELAR' && ab !== 'APLAZAR') return 'Lo que se hace con el lote programado debe ser cancelar o aplazar.';
  if (modo === 'OTRO' && loteId == null) return 'Elige el lote que sigue.';
  if (modo === 'NUEVO' && (prod == null || m2 == null)) return 'Para un lote nuevo indica el producto y los m² a producir.';
  const pc = typeof b.producto_en_curso === 'string' && b.producto_en_curso.trim() ? b.producto_en_curso.trim().slice(0, 200) : null;
  return { modo: modo as svc.Siguiente['modo'], lote_id: loteId, accion_b: ab as svc.Siguiente['accion_b'], nuevo_producto_id: prod, nuevo_formato_id: fmt, nuevo_m2: m2, nuevo_umbral: umbral, producto_en_curso: pc };
}

/** Nota del cuerpo si es válida; si falta o es corta, la compone el backend (≥ 10 caracteres) */
function notaDe(b: Record<string, unknown>, accion: string, loteId: number, cod: string, codSig: string | null): string {
  const n = typeof b.nota === 'string' ? b.nota.trim() : '';
  if (n.length >= 10) return n.slice(0, 500);
  const sig = siguienteDe(b);
  const sigTxt = typeof sig === 'string' || !sig.modo ? 'sin siguiente lote'
    : sig.modo === 'NUEVO' ? 'sigue un lote nuevo'
      : sig.modo === 'OTRO' ? `sigue ${codSig ?? `el lote #${sig.lote_id}`}` : 'sigue el siguiente programado';
  const base = accion === 'FINALIZAR' ? `Cierre de lote ${cod} · ${sigTxt}`
    : accion === 'INICIAR' ? `Inicio de lote ${cod}`
      : `${accion.charAt(0)}${accion.slice(1).toLowerCase()} de lote ${cod}`;
  return base.padEnd(10, '.');
}

export function validarAccion(req: Request, res: Response, next: NextFunction) {
  const accion = typeof req.body?.accion === 'string' ? req.body.accion.trim().toUpperCase() : '';
  if (idDe(req) == null) return rechazar(res, 'El lote no es válido.');
  if (!svc.ACCIONES.includes(accion as svc.Accion)) return rechazar(res, 'Acción no válida: iniciar, detener, reanudar, finalizar o cancelar.');
  // La nota es opcional: si falta o es corta la compone el backend; solo se limita el máximo
  if (typeof req.body?.nota === 'string' && req.body.nota.trim().length > 500) return rechazar(res, 'La nota admite hasta 500 caracteres.');
  if (accion === 'FINALIZAR') {
    // primera y segunda obligatorias; la rotura la calcula la base
    const p = num(req.body?.m2_primera), s = num(req.body?.m2_segunda);
    if (p == null || s == null || p < 0 || s < 0 || p >= MAX_M2 || s >= MAX_M2) return rechazar(res, 'Digita los m² de primera y de segunda (cero o más).');
  } else if (hayM2(req.body)) {
    // m² opcionales: los tres o ninguno, solo al pausar (DETENER) o cancelar (CANCELAR)
    if (accion !== 'DETENER' && accion !== 'CANCELAR') return rechazar(res, 'Los m² solo se graban al pausar, cerrar o cancelar el lote.');
    if (!m2De(req.body)) return rechazar(res, 'Digita los tres valores de m² (cero o más).');
  }
  const sig = siguienteDe(req.body ?? {});
  if (typeof sig === 'string') return rechazar(res, sig);
  if (accion !== 'FINALIZAR' && sig.modo) return rechazar(res, 'El siguiente lote solo se indica al finalizar.');
  next();
}

/**
 * Clave del usuario autenticado (cuerpo: clave, o password_actual por compatibilidad), con el mismo mecanismo del login
 * (verificarPasswordPropia: bcrypt + bloqueo por intentos). Obligatoria en todas las acciones (INICIAR y FINALIZAR incluidas);
 * clave errónea → 401 sin llamar al procedimiento.
 */
export async function exigirClave(req: Request, res: Response, next: NextFunction) {
  // 19/12 y 22/12 (usuario): la clave se pide al iniciar y al cerrar
  const accion = typeof req.body?.accion === 'string' ? req.body.accion.trim().toUpperCase() : '';
  if (accion !== 'INICIAR' && accion !== 'FINALIZAR') return next();
  await pedirClave(req, res, next);
}

/** Reautenticación sin condiciones (la misma de las acciones del lote) */
export async function pedirClave(req: Request, res: Response, next: NextFunction) {
  const b = (req.body ?? {}) as { clave?: unknown; password_actual?: unknown };
  const clave = typeof b.clave === 'string' && b.clave ? b.clave : b.password_actual;
  if (!req.usuario) return void res.status(401).json({ error: 'Inicia sesión para continuar.' });
  if (typeof clave !== 'string' || !clave) return rechazar(res, 'Confirma tu contraseña para continuar.');
  try {
    await verificarPasswordPropia(req.usuario.userId, clave, ipDe(req), 'REAUTENTICAR');
  } catch (err) {
    if ((err as { status?: unknown } | null)?.status === 403) {
      res.status(401).json({ error: 'La contraseña no es correcta.', mensaje: 'La contraseña no es correcta.' });
      return;
    }
    responderError(res, err, 'clave de la acción del lote');
    return;
  }
  next();
}

const CAMPOS_M2 = ['m2_primera', 'm2_segunda', 'm2_rotura'] as const;
function hayM2(body: Record<string, unknown> | undefined): boolean {
  return CAMPOS_M2.some((n) => body?.[n] !== undefined && body?.[n] !== null && body?.[n] !== '');
}

function m2De(body: Record<string, unknown> | undefined): svc.M2 | null {
  const leer = (n: string) => {
    const v = body?.[n];
    const num = typeof v === 'number' ? v : typeof v === 'string' && v.trim() !== '' ? Number(v.replace(',', '.')) : NaN;
    return Number.isFinite(num) && num >= 0 && num < MAX_M2 ? Math.round(num * 100) / 100 : null;
  };
  const m2_primera = leer('m2_primera');
  const m2_segunda = leer('m2_segunda');
  const m2_rotura = leer('m2_rotura');
  if (m2_primera == null || m2_segunda == null || m2_rotura == null) return null;
  return { m2_primera, m2_segunda, m2_rotura };
}

export function validarM2(req: Request, res: Response, next: NextFunction) {
  if (idDe(req) == null) return rechazar(res, 'El tramo no es válido.');
  if (!m2De(req.body)) return rechazar(res, 'Digita los tres valores de m² (cero o más).');
  const e = errorDeNota(req.body?.nota);
  if (e) return rechazar(res, e);
  next();
}

export function validarConfig(req: Request, res: Response, next: NextFunction) {
  const clave = typeof req.body?.clave === 'string' ? req.body.clave.trim().toUpperCase() : '';
  const valor: unknown = req.body?.valor;
  if (!svc.CLAVES_CONFIG.includes(clave as svc.ClaveConfig)) return rechazar(res, 'Ajuste no válido.');
  if (!(typeof valor === 'number' || typeof valor === 'string') || !/^\d{1,4}$/.test(String(valor).trim()))
    return rechazar(res, 'El valor debe ser un número entero.');
  next();
}

const MES = /^\d{4}-(0[1-9]|1[0-2])$/;

/** ?mes=AAAA-MM opcional: undefined = no vino (mes actual); null = inválido (ya respondió 400) */
function mesDe(req: Request, res: Response): string | null | undefined {
  const m = req.query.mes;
  if (m === undefined || m === '') return undefined;
  if (typeof m !== 'string' || !MES.test(m)) {
    rechazar(res, 'El mes debe tener el formato AAAA-MM.');
    return null;
  }
  return m;
}

// ---------- Rutas ----------

export async function getLotes(req: Request, res: Response) {
  try {
    const l = typeof req.query.linea === 'string' && req.query.linea !== '' ? req.query.linea : null;
    const e = typeof req.query.estado === 'string' && req.query.estado !== '' ? req.query.estado.trim().toUpperCase().replace(/ /g, '_') : null;
    if (req.query.linea !== undefined && typeof req.query.linea !== 'string') return rechazar(res, 'La línea no es válida.');
    if (req.query.estado !== undefined && typeof req.query.estado !== 'string') return rechazar(res, 'El estado no es válido.');
    const linea = l == null ? null : /^[1-6]$/.test(l) ? Number(l) : NaN;
    if (Number.isNaN(linea)) return rechazar(res, 'La línea debe ser de 1 a 6.');
    if (e && !svc.ESTADOS.includes(e as svc.Estado)) return rechazar(res, 'El estado no es válido.');
    const mes = mesDe(req, res);
    if (mes === null) return;
    await svc.confirmarHorasSinFallar();
    res.json(await svc.listar(linea, e as svc.Estado | null, mes ?? null));
  } catch (err) {
    responder(res, err, 'lotes de producción');
  }
}

export async function getLote(req: Request, res: Response) {
  try {
    const id = idDe(req);
    if (id == null) return rechazar(res, 'El lote no es válido.');
    const mes = mesDe(req, res);
    if (mes === null) return;
    await svc.confirmarHorasSinFallar();
    res.json(await svc.detalle(id, mes ?? null));
  } catch (err) {
    responder(res, err, 'detalle del lote');
  }
}

export async function postValidarPrograma(req: Request, res: Response) {
  try {
    const filas = filasDe(req, res);
    if (!filas) return;
    res.json(await svc.cargarPrograma(req.usuario!.userId, filas, false, ipDe(req)));
  } catch (err) {
    responder(res, err, 'vista previa del programa');
  }
}

export async function postPrograma(req: Request, res: Response) {
  try {
    const filas = filasDe(req, res);
    if (!filas) return;
    res.json(await svc.cargarPrograma(req.usuario!.userId, filas, true, ipDe(req)));
  } catch (err) {
    responder(res, err, 'carga del programa');
  }
}

export async function putPrograma(req: Request, res: Response) {
  try {
    const b = req.body;
    res.json(await svc.modificarPrograma(req.usuario!.userId, idDe(req)!, { motivo: String(b.motivo).trim(), cambios: JSON.stringify(b.cambios) }, ipDe(req)));
  } catch (err) {
    responder(res, err, 'modificación del programa');
  }
}

/** Nota del cuerpo o compuesta con el código del lote (consulta ligera; si falla, queda el id) */
async function notaCompuesta(b: Record<string, unknown>, accion: string, id: number): Promise<string> {
  if (typeof b.nota === 'string' && b.nota.trim().length >= 10) return notaDe(b, accion, id, '', null);
  const codigo = async (x: number) => { try { return (await leerLote(x))?.codigo ?? null; } catch { return null; } };
  const sigId = accion === 'FINALIZAR' && typeof b.siguiente_modo === 'string' && b.siguiente_modo.toUpperCase() === 'OTRO' ? idOpc(b.siguiente_lote_id) : null;
  return notaDe(b, accion, id, (await codigo(id)) ?? `#${id}`, sigId ? await codigo(sigId) : null);
}

export async function postAccion(req: Request, res: Response) {
  try {
    const accion = String(req.body.accion).trim().toUpperCase() as svc.Accion;
    const id = idDe(req)!;
    let m2: svc.M2 | null = hayM2(req.body) ? m2De(req.body) : null;
    if (accion === 'FINALIZAR') m2 = { m2_primera: num(req.body.m2_primera)!, m2_segunda: num(req.body.m2_segunda)!, m2_rotura: null };
    const sig = accion === 'FINALIZAR' ? (siguienteDe(req.body) as svc.Siguiente) : null;
    // Inicio o fin real digitado (aún no se captura solo): hora UTC
    const t = typeof req.body.instante === 'string' && (accion === 'INICIAR' || accion === 'FINALIZAR') ? new Date(req.body.instante) : null;
    if (t && Number.isNaN(t.getTime())) { rechazar(res, 'La fecha real no es válida.'); return; }
    const r = await svc.accion(req.usuario!.userId, id, accion, await notaCompuesta(req.body, accion, id), ipDe(req), m2, sig, t);
    // La hora real: si la línea no envía datos, queda la del clic enseguida
    await svc.confirmarHorasSinFallar();
    res.json(r);
  } catch (err) {
    responder(res, err, 'acción del lote');
  }
}

/** Corrección del inicio real de un lote en curso: todo se valida antes de pedir la clave */
export function validarInicioReal(req: Request, res: Response, next: NextFunction) {
  if (idDe(req) == null) return rechazar(res, 'El lote no es válido.');
  const v: unknown = req.body?.inicio_real;
  if (typeof v !== 'string' || Number.isNaN(new Date(v).getTime())) return rechazar(res, 'La fecha real no es válida.');
  if (typeof req.body?.nota === 'string' && req.body.nota.trim().length > 500) return rechazar(res, 'La nota admite hasta 500 caracteres.');
  next();
}

export async function postInicioReal(req: Request, res: Response) {
  try {
    const id = idDe(req)!;
    let nota = typeof req.body.nota === 'string' ? req.body.nota.trim() : '';
    if (nota.length < 10) {
      // Consulta ligera del código; si falla, queda el id
      let cod: string | null = null;
      try { cod = (await leerLote(id))?.codigo ?? null; } catch { cod = null; }
      nota = `Corrección del inicio real del lote ${cod ?? `#${id}`}`;
    }
    const r = await svc.corregirInicioReal(req.usuario!.userId, id, new Date(req.body.inicio_real), nota, ipDe(req));
    await svc.confirmarHorasSinFallar();
    res.json(r);
  } catch (err) {
    responder(res, err, 'corrección del inicio real');
  }
}

export async function putM2(req: Request, res: Response) {
  try {
    res.json(await svc.guardarM2(req.usuario!.userId, idDe(req)!, m2De(req.body)!, String(req.body.nota).trim(), ipDe(req)));
  } catch (err) {
    responder(res, err, 'm² del tramo');
  }
}

export async function getConfig(_req: Request, res: Response) {
  try {
    res.json({ ajustes: await svc.leerConfig() });
  } catch (err) {
    responder(res, err, 'ajustes de producción');
  }
}

export async function putConfig(req: Request, res: Response) {
  try {
    const clave = String(req.body.clave).trim().toUpperCase() as svc.ClaveConfig;
    res.json(await svc.cambiarConfig(req.usuario!.userId, clave, String(req.body.valor).trim(), ipDe(req)));
  } catch (err) {
    responder(res, err, 'ajuste de producción');
  }
}

// ---------- Cierre / corrección de lote terminado ----------

const FIN_REAL = /^(\d{4}-\d{2}-\d{2})(?:T(\d{2}:\d{2}:\d{2}))?$/;

/** m² ≥ 0 (obligatorio o nullable); undefined = inválido */
function m2Cierre(v: unknown, obligatorio: boolean): number | null | undefined {
  if (v == null || v === '') return obligatorio ? undefined : null;
  const n = typeof v === 'number' ? v : typeof v === 'string' ? Number(v) : NaN;
  return Number.isFinite(n) && n >= 0 && n <= MAX_M2 ? n : undefined;
}

function leerCierre(b: Record<string, unknown>): svc.DatosCierre | string {
  const dp = m2Cierre(b.digitadoPrimera, false), ds = m2Cierre(b.digitadoSegunda, false), dr = m2Cierre(b.digitadoRotura, false);
  if (dp === undefined || ds === undefined || dr === undefined) return 'Los m² digitados deben ser números de cero o más.';
  let finReal: string | null = null;
  if (b.finReal != null && b.finReal !== '') {
    const m = typeof b.finReal === 'string' ? FIN_REAL.exec(b.finReal) : null;
    if (!m || Number.isNaN(Date.parse(`${m[1]}T${m[2] ?? '00:00:00'}Z`))) return 'La hora real de fin debe tener el formato AAAA-MM-DD o AAAA-MM-DDTHH:MM:SS.';
    finReal = `${m[1]}T${m[2] ?? '23:59:59'}`;
  }
  const motivo = typeof b.motivo === 'string' ? b.motivo.trim() : '';
  if (motivo.length < 10 || motivo.length > 300) return 'El motivo es obligatorio (de 10 a 300 caracteres).';
  return { digitadoPrimera: dp, digitadoSegunda: ds, digitadoRotura: dr, finReal, motivo };
}

export function validarCierre(req: Request, res: Response, next: NextFunction) {
  if (idDe(req) == null) return rechazar(res, 'El lote no es válido.');
  const d = leerCierre(req.body ?? {});
  if (typeof d === 'string') return rechazar(res, d);
  next();
}

export async function postCierre(req: Request, res: Response) {
  try {
    const d = leerCierre(req.body) as svc.DatosCierre;
    res.json(await svc.cerrarLote(req.usuario!.userId, idDe(req)!, d, ipDe(req)));
  } catch (err) {
    responder(res, err, 'cierre del lote');
  }
}
