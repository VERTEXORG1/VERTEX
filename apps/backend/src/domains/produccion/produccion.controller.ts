import type { NextFunction, Request, Response } from 'express';
import { PlantaError } from '../admin-planta/admin-planta.db';
import { ipDe, responderError } from '../identity/responder';
import { filasDelTexto, MAX_FILAS, type FilaPegada } from './programa';
import * as svc from './produccion.service';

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

/** Edición de un programa confirmado: motivo y al menos un cambio; todo se valida antes de pedir la clave */
export function validarModificarPrograma(req: Request, res: Response, next: NextFunction) {
  const b = req.body ?? {};
  if (idDe(req) == null) return rechazar(res, 'El programa no es válido.');
  const motivo = typeof b.motivo === 'string' ? b.motivo.trim() : '';
  if (motivo.length < 10 || motivo.length > 300) return rechazar(res, 'El motivo es obligatorio (de 10 a 300 caracteres).');
  const json = (v: unknown) => v === undefined || v === null || (typeof v === 'object');
  if (!json(b.cambios)) return rechazar(res, 'Los cambios no tienen el formato esperado.');
  if (!json(b.agregar)) return rechazar(res, 'Los lotes a agregar no tienen el formato esperado.');
  const vacio = (v: unknown) => v == null || (Array.isArray(v) ? v.length === 0 : Object.keys(v as object).length === 0);
  const f = b.fecha_lanzamiento;
  if (f != null && f !== '' && !(typeof f === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(f)))
    return rechazar(res, 'La fecha de lanzamiento debe tener el formato AAAA-MM-DD.');
  const num = (v: unknown) => (v == null || v === '' ? null : Number(v));
  const turnos = num(b.turnos_dia);
  const horas = num(b.horas_turno);
  const rend = num(b.rendimiento_pct);
  if (turnos !== null && !(Number.isInteger(turnos) && turnos >= 1 && turnos <= 255)) return rechazar(res, 'Los turnos por día no son válidos.');
  if (horas !== null && !(Number.isInteger(horas) && horas >= 1 && horas <= 24)) return rechazar(res, 'Las horas por turno no son válidas.');
  if (rend !== null && !(Number.isFinite(rend) && rend > 0 && rend <= 100)) return rechazar(res, 'El rendimiento esperado debe estar entre 0 y 100 %.');
  if (vacio(b.cambios) && vacio(b.agregar) && !(f != null && f !== '') && turnos === null && horas === null && rend === null)
    return rechazar(res, 'No llegó ningún cambio.');
  next();
}

export function validarAccion(req: Request, res: Response, next: NextFunction) {
  const accion = typeof req.body?.accion === 'string' ? req.body.accion.trim().toUpperCase() : '';
  if (idDe(req) == null) return rechazar(res, 'El lote no es válido.');
  if (!svc.ACCIONES.includes(accion as svc.Accion)) return rechazar(res, 'Acción no válida: iniciar, detener, reanudar, finalizar o cancelar.');
  const e = errorDeNota(req.body?.nota);
  if (e) return rechazar(res, e);
  // m² opcionales: los tres o ninguno, solo al pausar (DETENER), cerrar (FINALIZAR) o cancelar (CANCELAR)
  if (hayM2(req.body)) {
    if (accion !== 'DETENER' && accion !== 'FINALIZAR' && accion !== 'CANCELAR') return rechazar(res, 'Los m² solo se graban al pausar, cerrar o cancelar el lote.');
    if (!m2De(req.body)) return rechazar(res, 'Digita los tres valores de m² (cero o más).');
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
    const num = (v: unknown) => (v == null || v === '' ? null : Number(v));
    const json = (v: unknown) => (v == null ? null : JSON.stringify(v));
    res.json(
      await svc.modificarPrograma(req.usuario!.userId, idDe(req)!, {
        motivo: String(b.motivo).trim(),
        cambios: json(b.cambios),
        agregar: json(b.agregar),
        fecha_lanzamiento: typeof b.fecha_lanzamiento === 'string' && b.fecha_lanzamiento ? b.fecha_lanzamiento : null,
        turnos_dia: num(b.turnos_dia),
        horas_turno: num(b.horas_turno),
        rendimiento_pct: num(b.rendimiento_pct),
      }, ipDe(req)),
    );
  } catch (err) {
    responder(res, err, 'modificación del programa');
  }
}

export async function postAccion(req: Request, res: Response) {
  try {
    const accion = String(req.body.accion).trim().toUpperCase() as svc.Accion;
    const m2 = hayM2(req.body) ? m2De(req.body) : null;
    const r = await svc.accion(req.usuario!.userId, idDe(req)!, accion, String(req.body.nota).trim(), ipDe(req), m2);
    // La hora real: si la línea no envía datos, queda la del clic enseguida
    await svc.confirmarHorasSinFallar();
    res.json(r);
  } catch (err) {
    responder(res, err, 'acción del lote');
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
  const cp = m2Cierre(b.censadoPrimera, true), cs = m2Cierre(b.censadoSegunda, true), cr = m2Cierre(b.censadoRotura, true);
  if (cp == null || cs == null || cr == null) return 'Los m² censados de primera, segunda y rotura son obligatorios (cero o más).';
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
  return { censadoPrimera: cp, censadoSegunda: cs, censadoRotura: cr, digitadoPrimera: dp, digitadoSegunda: ds, digitadoRotura: dr, finReal, motivo };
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
