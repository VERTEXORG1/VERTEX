import ExcelJS from 'exceljs';
import { ErrorArchivoSap, normalizar, textoDe, valorCelda } from './cargaSap';

/*
 * Hoja Excel de repuestos (lectura y comparacion puras, sin base de datos): columnas codigo, nombre, precio; opcionales unidad y generico.
 * El servicio cruza el resultado con lo que ya esta en mantenimiento.Repuestos / PreciosRepuesto.
 */

export const MAX_FILAS_HOJA = 5000;
const FILAS_ENCABEZADO = 30;
export const PRECIO_MAX = 9_999_999_999.99;

export type CampoHoja = 'codigo' | 'nombre' | 'precio' | 'unidad' | 'generico';
const OBLIGATORIOS: CampoHoja[] = ['codigo', 'nombre', 'precio'];
// Sinonimos ya normalizados (minusculas, sin tildes ni signos); coincidencia exacta.
const SINONIMOS: Record<CampoHoja, string[]> = {
  codigo: ['codigo', 'cod', 'codigo repuesto', 'codigo del repuesto', 'ref', 'referencia'],
  nombre: ['nombre', 'nombre repuesto', 'nombre del repuesto', 'descripcion', 'repuesto'],
  precio: ['precio', 'precio cop', 'precio unitario', 'valor', 'valor unitario', 'costo', 'cop', 'cop unidad'],
  unidad: ['unidad', 'und', 'um', 'unidad de medida'],
  generico: ['generico', 'codigo generico', 'repuesto generico'],
};

export interface FilaHoja {
  fila: number;
  codigo: string;
  nombre: string;
  precio: number;
  unidad?: string;
  generico?: string;
}
export interface ErrorFila { fila: number; mensaje: string }
export interface LecturaHoja { faltan: string[]; errores: ErrorFila[]; filas: FilaHoja[] }

export interface RepuestoBase { codigo: string; precio: number | null; desde: string | null }
export interface Nuevo { fila: number; codigo: string; nombre: string; precio: number; unidad?: string; generico?: string }
export interface Cambiado { fila: number; codigo: string; nombre: string; precioActual: number | null; precioNuevo: number }
export interface Comparacion { nuevos: Nuevo[]; cambiados: Cambiado[]; iguales: number; errores: ErrorFila[] }

/** «1.234,50», «$ 1,234.5», «1234» o un numero de Excel -> numero; null si no se entiende. */
export function leerPrecio(v: unknown): number | null {
  if (typeof v === 'number') return Number.isFinite(v) ? v : null;
  if (typeof v !== 'string') return null;
  let s = v.replace(/[\s$]/g, '').replace(/cop/gi, '');
  if (!s || !/^-?[\d.,]+$/.test(s)) return null;
  const c = s.lastIndexOf(','), p = s.lastIndexOf('.');
  if (c >= 0 && p >= 0) {
    // El ultimo separador es el decimal.
    s = c > p ? s.replace(/\./g, '').replace(',', '.') : s.replace(/,/g, '');
  } else if (c >= 0) {
    s = /,\d{1,2}$/.test(s) && s.indexOf(',') === c ? s.replace(',', '.') : s.replace(/,/g, '');
  } else if (p >= 0) {
    s = (s.match(/\./g) ?? []).length > 1 || /\.\d{3}$/.test(s) ? s.replace(/\./g, '') : s;
  }
  const n = Number(s);
  return Number.isFinite(n) ? n : null;
}

export const precioIgual = (a: number | null, b: number | null) => a !== null && b !== null && Math.abs(a - b) < 0.005;

/** Valida una fila ya normalizada (la usa tambien el guardado, que no confia en el cliente). Devuelve el mensaje o null. */
export function errorDeFila(x: { codigo: unknown; nombre: unknown; precio: unknown; unidad?: unknown; generico?: unknown }): string | null {
  if (typeof x.codigo !== 'string' || !/^[A-Z0-9_-]{1,30}$/.test(x.codigo)) return 'El código lleva solo mayúsculas, dígitos, guion y guion bajo (máximo 30).';
  if (typeof x.nombre !== 'string' || !x.nombre.trim() || x.nombre.length > 150) return 'El nombre es obligatorio (máximo 150 caracteres).';
  if (typeof x.precio !== 'number' || !Number.isFinite(x.precio) || x.precio < 0 || x.precio > PRECIO_MAX) return 'El precio debe ser un número de 0 en adelante.';
  if (x.unidad !== undefined && (typeof x.unidad !== 'string' || !x.unidad || x.unidad.length > 6)) return 'La unidad tiene como máximo 6 caracteres.';
  if (x.generico !== undefined && (typeof x.generico !== 'string' || !/^[A-Z0-9_-]{1,30}$/.test(x.generico))) return 'El código del genérico no es válido.';
  return null;
}

export async function leerHojaRepuestos(archivo: Buffer): Promise<LecturaHoja> {
  const wb = new ExcelJS.Workbook();
  try {
    if (archivo.length < 4 || archivo[0] !== 0x50 || archivo[1] !== 0x4b) throw new Error('no zip');
    await wb.xlsx.load(archivo as unknown as ArrayBuffer);
  } catch {
    throw new ErrorArchivoSap();
  }
  if (!wb.worksheets.length) throw new ErrorArchivoSap();

  let mejor: { hoja: ExcelJS.Worksheet; fila: number; cols: Map<CampoHoja, number> } | null = null;
  for (const hoja of wb.worksheets) {
    const tope = Math.min(hoja.rowCount, FILAS_ENCABEZADO);
    for (let r = 1; r <= tope; r++) {
      const fila = hoja.getRow(r);
      const cols = new Map<CampoHoja, number>();
      for (let c = 1; c <= fila.cellCount; c++) {
        const t = normalizar(textoDe(valorCelda(fila.getCell(c).value)));
        if (!t) continue;
        for (const campo of Object.keys(SINONIMOS) as CampoHoja[]) if (!cols.has(campo) && SINONIMOS[campo].includes(t)) cols.set(campo, c);
      }
      if (cols.size > (mejor?.cols.size ?? 0)) mejor = { hoja, fila: r, cols };
    }
  }
  const faltan = OBLIGATORIOS.filter((c) => !mejor?.cols.has(c));
  if (!mejor || faltan.length) return { faltan: (mejor ? faltan : OBLIGATORIOS) as string[], errores: [], filas: [] };

  const { hoja, cols } = mejor;
  const get = (fila: ExcelJS.Row, campo: CampoHoja) => {
    const c = cols.get(campo);
    return c ? valorCelda(fila.getCell(c).value) : null;
  };
  const errores: ErrorFila[] = [];
  const filas: FilaHoja[] = [];
  const vistos = new Map<string, number>();
  let datos = 0;
  for (let r = mejor.fila + 1; r <= hoja.rowCount; r++) {
    const fila = hoja.getRow(r);
    const codigoTxt = textoDe(get(fila, 'codigo')).toUpperCase();
    const nombre = textoDe(get(fila, 'nombre'));
    const bruto = get(fila, 'precio');
    if (!codigoTxt && !nombre && textoDe(bruto) === '') continue;
    if (++datos > MAX_FILAS_HOJA) { errores.push({ fila: r, mensaje: `La hoja pasa de ${MAX_FILAS_HOJA} filas.` }); break; }
    const precio = typeof bruto === 'number' || typeof bruto === 'string' ? leerPrecio(bruto) : null;
    const unidad = textoDe(get(fila, 'unidad')).toUpperCase();
    const generico = textoDe(get(fila, 'generico')).toUpperCase();
    const x: FilaHoja = { fila: r, codigo: codigoTxt, nombre, precio: precio as number };
    if (unidad) x.unidad = unidad;
    if (generico) x.generico = generico;
    const msg = precio === null ? 'El precio está vacío o no es un número.' : errorDeFila(x);
    if (msg) { errores.push({ fila: r, mensaje: msg }); continue; }
    const antes = vistos.get(x.codigo);
    if (antes) { errores.push({ fila: r, mensaje: `El código ${x.codigo} se repite (ya está en la fila ${antes}).` }); continue; }
    vistos.set(x.codigo, r);
    filas.push(x);
  }
  return { faltan: [], errores, filas };
}

/** Cruza las filas con la base (por codigo). `codigos` = todos los codigos de repuesto (para validar el generico). */
export function compararHoja(lect: LecturaHoja, base: Map<string, RepuestoBase>, hoy: string): Comparacion {
  const out: Comparacion = { nuevos: [], cambiados: [], iguales: 0, errores: [...lect.errores] };
  for (const x of lect.filas) {
    const b = base.get(x.codigo);
    if (!b) {
      if (x.generico && !base.has(x.generico) && !lect.filas.some((y) => y.codigo === x.generico)) {
        out.errores.push({ fila: x.fila, mensaje: `El genérico ${x.generico} no existe.` });
        continue;
      }
      const n: Nuevo = { fila: x.fila, codigo: x.codigo, nombre: x.nombre, precio: x.precio };
      if (x.unidad) n.unidad = x.unidad;
      if (x.generico) n.generico = x.generico;
      out.nuevos.push(n);
    } else if (precioIgual(b.precio, x.precio)) {
      out.iguales++;
    } else if (b.desde !== null && b.desde >= hoy) {
      out.errores.push({ fila: x.fila, mensaje: `${x.codigo} ya tiene un precio con vigencia desde hoy; el cambio se puede hacer mañana.` });
    } else {
      out.cambiados.push({ fila: x.fila, codigo: x.codigo, nombre: x.nombre, precioActual: b.precio, precioNuevo: x.precio });
    }
  }
  out.errores.sort((a, b) => a.fila - b.fila);
  return out;
}
