import { ReglaError } from '../identity/identity.repository';
import { AMBITOS, type Ambito, type CampoFormulario, type ColumnaTabla, type FormularioTabla, type NuevaVigencia, type PrecioCelda, type RespuestaCatalogoTablas, type RespuestaGuardado, type RespuestaParametros, type RespuestaTabla, type ValoresFila } from './admin-tablas.types';
import { FORMULARIOS, validarFilaTabla, validarMotivo, type FormularioDef } from './tablas.formularios';
import { escritura, type Parametro } from '../admin-planta/admin-planta.db';
import sql from 'mssql';
import { TAB_SEC } from './tablas.catalogo';
import * as repo from './admin-tablas.repository';

export const LIMITE_DEFECTO = 200;
export const LIMITE_MAXIMO = 500;
const SENSIBLE = /hash|password|contrasena|token|secret|salt/i;
const ID_GUID = new Set(['Roles', 'Usuarios']); // las demás tablas de v2 usan llave numérica
const CON_EDITOR = new Set([...Object.keys(FORMULARIOS), 'Parametros']);
const TABLAS_PERMITIDAS = new Set(TAB_SEC.flatMap((s) => s[2].map((t) => t[0])));

/** Parámetros de cabecera de toda escritura: actor, ip y motivo */
function cabecera(def: FormularioDef, usuarioId: string, ip: string | null, motivo: string, motivoParam?: string): Parametro[] {
  const [actor, ipP] = escritura(usuarioId, ip);
  const base: Parametro[] = [['actor_id', actor[1], actor[2]], ipP];
  return def.sinMotivo ? base : [...base, [motivoParam ?? def.motivoParam ?? 'motivo', sql.NVarChar(300), motivo]];
}

const contar = (v: unknown): number | null => (v == null || Number.isNaN(Number(v)) ? null : Number(v));

/** GET /api/admin/tablas → sectores y tablas de la lista blanca con conteo aproximado */
export async function listarCatalogo(): Promise<RespuestaCatalogoTablas> {
  let conteos = new Map<string, number | null>();
  try {
    conteos = new Map((await repo.leerConteos()).map((f) => [String(f.tabla), contar(f.filas)]));
  } catch {
    // sin conteo: filas = null
  }
  return {
    sectores: TAB_SEC.map(([codigo, nombre, tablas]) => ({
      codigo,
      nombre,
      tablas: tablas.map(([tabla, queGuarda, edicion, vacia]) => ({
        tabla,
        queGuarda,
        edicion,
        vaciaPermitida: vacia !== 0,
        conEditor: CON_EDITOR.has(tabla),
        filas: conteos.get(tabla) ?? null,
      })),
    })),
  };
}

/** Límite 1–500 (por defecto 200); fuera de rango se acota */
export function acotarLimite(v: unknown): number {
  const n = Number.parseInt(String(v ?? ''), 10);
  if (!Number.isFinite(n)) return LIMITE_DEFECTO;
  return Math.min(LIMITE_MAXIMO, Math.max(1, n));
}

function valor(v: unknown): string | number | boolean | null {
  if (v == null) return null;
  if (v instanceof Date) return Number.isNaN(v.getTime()) ? null : v.toISOString();
  if (Buffer.isBuffer(v)) return '(binario)';
  if (typeof v === 'string' || typeof v === 'number' || typeof v === 'boolean') return v;
  if (typeof v === 'bigint') return v.toString();
  return String(v);
}

/** GET /api/admin/tablas/:tabla → columnas (sin sensibles) y filas; 404 si la tabla no está en la lista blanca */
export async function leerTabla(tabla: string, limiteCrudo: unknown): Promise<RespuestaTabla> {
  if (!TABLAS_PERMITIDAS.has(tabla)) throw new ReglaError(404, 'La tabla no existe.');
  const limite = acotarLimite(limiteCrudo);
  const cols = (await repo.leerColumnas(tabla)).filter((c) => !SENSIBLE.test(String(c.nombre)));
  if (cols.length === 0) throw new ReglaError(404, 'La tabla no existe.');
  const columnas: ColumnaTabla[] = cols.map((c) => ({
    nombre: String(c.nombre),
    tipo: String(c.tipo),
    nula: Boolean(c.nula),
    esClave: Boolean(c.es_clave),
  }));
  const [filas, conteos] = await Promise.all([repo.leerFilas(tabla, limite), repo.leerConteos().catch(() => [])]);
  const total = contar(conteos.find((f) => String(f.tabla) === tabla)?.filas);
  return { tabla, columnas, filas: filas.map((f) => columnas.map((_, i) => valor(f[i]))), total, limite };
}

/** GET /api/admin/parametros */
export async function listarParametros(ambito: unknown, ambitoId: unknown, todos: unknown): Promise<RespuestaParametros> {
  const a = typeof ambito === 'string' && ambito.trim() ? ambito.trim().toUpperCase() : null;
  if (a && !(AMBITOS as readonly string[]).includes(a)) throw new ReglaError(400, 'El ámbito no es válido.');
  const id = typeof ambitoId === 'string' && ambitoId.trim() ? ambitoId.trim().slice(0, 40) : null;
  const filas = await repo.leerParametros(a, id, String(todos) === '1' || String(todos) === 'true');
  return {
    filas: filas.map((f) => ({
      id: Number(f.parametro_num),
      clave: String(f.clave),
      valor: String(f.valor ?? ''),
      ambito: String(f.ambito),
      ambitoId: f.ambito_id == null ? null : String(f.ambito_id),
      vigenteDesde: f.vigente_desde instanceof Date ? f.vigente_desde.toISOString() : String(f.vigente_desde),
      vigenteHasta: f.vigente_hasta == null ? null : f.vigente_hasta instanceof Date ? f.vigente_hasta.toISOString() : String(f.vigente_hasta),
      motivo: f.motivo == null ? null : String(f.motivo),
      cambiadoPor: f.cambiado_por == null ? null : String(f.cambiado_por),
    })),
  };
}

interface Validada {
  clave: string;
  ambito: Ambito;
  ambitoId: string | null;
  valor: string;
  motivo: string;
  vigenteDesde: Date | null;
}

/** Valida el cuerpo del POST; lanza ReglaError 400 */
export function validarVigencia(cuerpo: unknown): Validada {
  const c = (cuerpo ?? {}) as Partial<Record<keyof NuevaVigencia, unknown>>;
  const clave = typeof c.clave === 'string' ? c.clave.trim() : '';
  if (!/^[A-Za-z0-9_.-]{1,80}$/.test(clave)) throw new ReglaError(400, 'La clave del parámetro no es válida.');
  const ambito = typeof c.ambito === 'string' ? c.ambito.trim().toUpperCase() : '';
  if (!(AMBITOS as readonly string[]).includes(ambito)) throw new ReglaError(400, 'El ámbito no es válido.');
  const ambitoId = typeof c.ambitoId === 'string' && c.ambitoId.trim() ? c.ambitoId.trim() : null;
  if (ambito === 'GLOBAL' && ambitoId) throw new ReglaError(400, 'Un parámetro GLOBAL no lleva identificador de ámbito.');
  if (ambito !== 'GLOBAL' && !ambitoId) throw new ReglaError(400, 'Indica el identificador del ámbito.');
  if (ambitoId && ambitoId.length > 40) throw new ReglaError(400, 'El identificador del ámbito es demasiado largo.');
  const valor = typeof c.valor === 'string' ? c.valor.trim() : typeof c.valor === 'number' ? String(c.valor) : '';
  if (!valor) throw new ReglaError(400, 'Indica el valor.');
  if (valor.length > 500) throw new ReglaError(400, 'El valor es demasiado largo (máximo 500 caracteres).');
  if (clave === 'SOBRECARGA_CORTE_MIN') {
    if (ambito !== 'GLOBAL') throw new ReglaError(400, 'SOBRECARGA_CORTE_MIN solo admite ámbito GLOBAL.');
    if (!/^\d{1,4}$/.test(valor) || Number(valor) < 5 || Number(valor) > 1440) {
      throw new ReglaError(400, 'SOBRECARGA_CORTE_MIN debe ser un número entero de minutos entre 5 y 1440.');
    }
  }
  const motivo = typeof c.motivo === 'string' ? c.motivo.trim() : '';
  if (motivo.length < 10) throw new ReglaError(400, 'El motivo debe tener al menos 10 caracteres.');
  if (motivo.length > 300) throw new ReglaError(400, 'El motivo es demasiado largo (máximo 300 caracteres).');
  let vigenteDesde: Date | null = null;
  if (c.vigenteDesde != null && c.vigenteDesde !== '') {
    vigenteDesde = new Date(String(c.vigenteDesde));
    if (Number.isNaN(vigenteDesde.getTime())) throw new ReglaError(400, 'La fecha de vigencia no es válida.');
  }
  return { clave, ambito: ambito as Ambito, ambitoId, valor, motivo, vigenteDesde };
}

/** POST /api/admin/parametros → guarda y devuelve los vigentes */
export async function guardarVigencia(usuarioId: string, cuerpo: unknown, ip: string | null): Promise<RespuestaParametros> {
  const v = validarVigencia(cuerpo);
  await repo.guardarParametro(usuarioId, v, ip);
  return listarParametros(null, null, 0);
}

/* ───────────── Formularios y guardado por tabla (esquema v2) ───────────── */

function definicion(tabla: string): FormularioDef {
  const def = Object.prototype.hasOwnProperty.call(FORMULARIOS, tabla) ? FORMULARIOS[tabla] : undefined;
  if (!def) throw new ReglaError(404, 'La tabla no tiene editor.');
  return def;
}

const filaValor = (v: unknown): string | number | boolean | null =>
  v == null ? null : typeof v === 'string' || typeof v === 'number' || typeof v === 'boolean' ? v : String(v);

const dia = (v: unknown): string | null => (v instanceof Date ? v.toISOString().slice(0, 10) : v == null ? null : String(v).slice(0, 10));

/** Matriz producto·formato × calidad; «General» si producto y formato son NULL */
function celdas(filas: Record<string, unknown>[]): PrecioCelda[] {
  return filas.map((f) => {
    const productoId = f.producto_id == null ? null : Number(f.producto_id);
    const formatoId = f.formato_id == null ? null : Number(f.formato_id);
    const nombre = [f.producto == null ? null : String(f.producto), f.formato == null ? null : String(f.formato)].filter(Boolean).join(' ');
    return {
      productoId,
      formatoId,
      productoFormato: productoId == null && formatoId == null ? 'General' : nombre,
      calidad: String(f.calidad),
      calidadActiva: Boolean(f.calidad_activa),
      copM2: f.cop_m2 == null ? null : Number(f.cop_m2),
      desde: dia(f.desde),
      hasta: dia(f.hasta),
    };
  });
}

/** GET /api/admin/tablas/:tabla/formulario */
export async function formulario(tabla: string): Promise<FormularioTabla> {
  const def = definicion(tabla);
  const fuentes = [...new Set(def.campos.map((c) => c.fuente).filter((x): x is string => !!x))];
  const lista = await Promise.all(fuentes.map((f) => repo.leerOpciones(f)));
  const porFuente = new Map(fuentes.map((f, i) => [f, lista[i]]));
  const campos: CampoFormulario[] = def.campos.map(({ sql: _s, fuente, ...c }) => (fuente ? { ...c, opciones: porFuente.get(fuente) ?? [] } : c));
  if (def.campos.some((c) => c.fuente === 'plantas_cod')) {
    const activas = await repo.leerOpciones('plantas_cod_activas');
    if (activas.length === 1) for (const c of campos) if (c.nombre === 'planta_codigo') c.porDefecto = activas[0].valor;
  }
  const r: FormularioTabla = { tabla, edicion: def.edicion, campos, ...(def.sinAlta ? { sinAlta: true } : {}) };
  if (def.porFila) {
    const nombres = def.campos.map((c) => c.nombre);
    r.filasEditables = (await repo.leerFilasEditables(tabla)).map((f) => ({
      id: ID_GUID.has(tabla) ? String(f.id) : Number(f.id),
      valores: Object.fromEntries(nombres.map((n) => [n, filaValor(f[n])])),
    }));
  }
  if (tabla === 'PreciosProducto') {
    const [precios, iva] = await Promise.all([repo.leerPreciosMatriz(), repo.leerIva()]);
    r.precios = celdas(precios);
    const n = iva == null ? Number.NaN : Number(iva.replace(',', '.'));
    r.ivaPct = Number.isFinite(n) ? n : null;
  }
  return r;
}

/** POST /api/admin/tablas/:tabla/filas: todas las filas en una transacción; si una falla, ninguna se guarda */
export async function guardarFilas(usuarioId: string, tabla: string, cuerpo: unknown, ip: string | null): Promise<RespuestaGuardado> {
  const def = definicion(tabla);
  if (def.sinAlta) throw new ReglaError(405, 'Esta tabla no permite altas desde Tablas.');
  const c = (cuerpo ?? {}) as { filas?: unknown; motivo?: unknown };
  if (!Array.isArray(c.filas) || c.filas.length === 0) throw new ReglaError(400, 'Indica al menos una fila.');
  if (c.filas.length > 200) throw new ReglaError(400, 'Demasiadas filas (máximo 200).');
  const motivo = validarMotivo(c.motivo);
  const planta = def.plantaUnica ? await repo.leerOpciones('plantas_cod_activas') : [];
  const lotes = c.filas.map((f, i) => {
    try {
      const p = validarFilaTabla(def, f, 'agregar');
      if (def.plantaUnica) {
        const linea = p.find((x) => x[0] === 'linea_codigo')?.[2];
        if (linea != null && planta.length !== 1) throw new ReglaError(400, 'Hay más de una planta activa: no se puede asignar la línea.');
        if (linea != null) p.push(['planta_codigo', sql.VarChar(20), planta[0].valor]);
      }
      return p;
    } catch (e) {
      throw e instanceof ReglaError ? new ReglaError(e.status, `Fila ${i + 1}: ${e.message}`) : e;
    }
  });
  const tx = await repo.abrirTransaccion();
  try {
    for (let i = 0; i < lotes.length; i++) {
      try {
        const sel = def.spSegun ? def.spSegun(lotes[i]) : { sp: def.sp, params: lotes[i] };
        await tx.ejecutar(sel.sp, [...cabecera(def, usuarioId, ip, motivo, 'motivoParam' in sel ? sel.motivoParam : undefined), ...sel.params, ...(def.fijos ?? [])]);
      } catch (e) {
        throw e instanceof ReglaError ? new ReglaError(e.status, `Fila ${i + 1}: ${e.message}`) : e;
      }
    }
    await tx.commit();
  } catch (e) {
    await tx.rollback();
    throw e;
  }
  return { guardadas: lotes.length };
}

/** PUT /api/admin/tablas/:tabla/filas/:id (solo VAE) */
export async function editarFila(usuarioId: string, tabla: string, idCrudo: unknown, cuerpo: unknown, ip: string | null): Promise<RespuestaGuardado> {
  const def = definicion(tabla);
  if (def.edicion !== 'VAE' || (!def.idParam && !def.porFila)) throw new ReglaError(405, 'Esta tabla es un historial: solo se agregan vigencias nuevas.');
  const GUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
  const id: number | string | null = ID_GUID.has(tabla) ? (GUID.test(String(idCrudo)) ? String(idCrudo) : null) : /^\d{1,9}$/.test(String(idCrudo)) ? Number(idCrudo) : null;
  if (id == null) throw new ReglaError(400, 'El identificador de la fila no es válido.');
  const c = (cuerpo ?? {}) as { valores?: unknown; motivo?: unknown };
  const motivo = validarMotivo(c.motivo);
  let valores = c.valores;
  let extra: Parametro[] = [];
  if (def.porFila) {
    // 2c-2: las claves (códigos) salen de la fila guardada, no del cuerpo
    const fila = (await repo.leerFilasEditables(tabla, id))[0];
    if (!fila) throw new ReglaError(404, 'La fila no existe.');
    if (valores === null || typeof valores !== 'object' || Array.isArray(valores)) throw new ReglaError(400, 'La fila no es válida.');
    const resto: ValoresFila = { ...(valores as ValoresFila) };
    for (const k of def.campos) if (k.clave) resto[k.nombre] = filaValor(fila[k.nombre]);
    valores = resto;
    if (def.plantaDeFila && fila.planta_codigo != null) extra = [['planta_codigo', sql.VarChar(20), String(fila.planta_codigo)]];
  }
  const validados = validarFilaTabla(def, valores, 'editar');
  const sel = def.spEditarSegun ? def.spEditarSegun(validados) : { sp: def.sp, params: validados };
  const tx = await repo.abrirTransaccion();
  try {
    await tx.ejecutar(sel.sp, [...cabecera(def, usuarioId, ip, motivo, 'motivoParam' in sel ? sel.motivoParam : undefined), ...(def.idParam ? ([[def.idParam, sql.Int, id]] as Parametro[]) : []), ...('sinExtra' in sel && sel.sinExtra ? [] : extra), ...sel.params]);
    await tx.commit();
  } catch (e) {
    await tx.rollback();
    throw e;
  }
  return { guardadas: 1 };
}
