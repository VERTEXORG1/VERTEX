import { ReglaError } from '../identity/identity.repository';
import { AMBITOS, type Ambito, type ColumnaTabla, type NuevaVigencia, type RespuestaCatalogoTablas, type RespuestaParametros, type RespuestaTabla } from './admin-tablas.types';
import { TAB_SEC } from './tablas.catalogo';
import * as repo from './admin-tablas.repository';

export const LIMITE_DEFECTO = 200;
export const LIMITE_MAXIMO = 500;
const SENSIBLE = /hash|password|contrasena|token|secret|salt/i;
const TABLAS_PERMITIDAS = new Set(TAB_SEC.flatMap((s) => s[2].map((t) => t[0])));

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
      id: Number(f.param_hist_id),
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
