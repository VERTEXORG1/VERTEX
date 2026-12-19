import ExcelJS from 'exceljs';
import type { CampoSap, FilaCargaSap } from './mantenimiento.types';

/*
 * Lectura pura del Excel de ordenes de SAP (sin base de datos): recibe el .xlsx y devuelve los titulos reconocidos, lo que falta,
 * los errores por fila y las filas ya normalizadas. Los cruces con la base (CERO existente, numero SAP repetido) los hace el servicio.
 */

export const MSG_NO_XLSX = 'El archivo no es un Excel .xlsx. Ábralo en Excel y guárdelo como .xlsx.';
export const MAX_FILAS_SAP = 2000;
const FILAS_ENCABEZADO = 30;

export class ErrorArchivoSap extends Error {
  status = 400;
  constructor(message: string = MSG_NO_XLSX) {
    super(message);
  }
}

export interface LecturaSap {
  encontradas: string[];
  reconocidas: { campo: CampoSap; titulo: string }[];
  faltan: string[];
  errores: { fila: number | null; motivo: string }[];
  filas: FilaCargaSap[];
}

const CAMPOS: CampoSap[] = ['numero_sap', 'equipo', 'fecha_programada', 'fecha_ultima_sap', 'tipo', 'descripcion'];
const OBLIGATORIOS: CampoSap[] = ['numero_sap', 'equipo', 'fecha_programada', 'fecha_ultima_sap', 'tipo'];
const NOMBRE_CAMPO: Record<CampoSap, string> = {
  numero_sap: 'Número de orden SAP',
  equipo: 'Equipo (CERO)',
  fecha_programada: 'Fecha programada',
  fecha_ultima_sap: 'Fecha de la última orden',
  tipo: 'Tipo de orden (eléctrico o mecánico)',
  descripcion: 'Descripción',
};

/** Minusculas, sin tildes, sin signos y sin espacios repetidos: «N.º de orden» -> «n de orden». */
export function normalizar(t: string): string {
  return t.normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase().replace(/[^a-z0-9]+/g, ' ').trim();
}

// Sinonimos de SAP PM (es/en), ya normalizados. Coincidencia exacta primero; despues por palabras completas contenidas en el titulo.
const SINONIMOS: Record<CampoSap, string[]> = {
  numero_sap: ['orden', 'n de orden', 'no de orden', 'nro de orden', 'num de orden', 'numero de orden', 'numero orden', 'n orden', 'orden sap', 'numero sap', 'n sap', 'no sap', 'nro sap', 'orden de mantenimiento', 'orden pm', 'order', 'order number', 'order no', 'order nr'],
  equipo: ['equipo', 'cero', 'n de equipo', 'no de equipo', 'nro de equipo', 'numero de equipo', 'codigo de equipo', 'codigo equipo', 'cod equipo', 'id equipo', 'equipment', 'equipment number', 'equipment no'],
  fecha_programada: ['fecha programada', 'fecha de inicio programada', 'fecha inicio programada', 'inicio programado', 'fecha de inicio programado', 'fecha inicio programado', 'fe inic progr', 'fe inicio progr', 'fecha inicio extrema', 'fecha de inicio extrema', 'inicio extremo', 'fecha inicio base', 'inicio base', 'fecha prevista', 'fecha planificada', 'programada', 'basic start date', 'basic start', 'scheduled start', 'scheduled date', 'start date', 'fecha de inicio', 'fecha inicio'],
  fecha_ultima_sap: ['fecha ultima orden', 'fecha de ultima orden', 'fecha de la ultima orden', 'ultima orden', 'fecha ultimo mantenimiento', 'fecha del ultimo mantenimiento', 'ultimo mantenimiento', 'fecha ultima sap', 'fecha ult orden', 'ultima fecha', 'fecha ultima', 'last order date', 'last order', 'last maintenance date', 'last maintenance'],
  tipo: ['tipo', 'tipo de orden', 'tipo orden', 'especialidad', 'clase de orden', 'clase orden', 'clase', 'puesto de trabajo', 'puesto trabajo', 'puesto', 'clase de actividad', 'disciplina', 'order type', 'work center', 'main work center'],
  descripcion: ['descripcion', 'texto breve', 'texto', 'texto de la orden', 'texto de orden', 'denominacion', 'detalle', 'short text', 'description'],
};
// Palabras que descartan un titulo en la coincidencia por contenido («Fecha última orden» no es un numero de orden ni una fecha programada).
const EXCLUYE: Record<CampoSap, string[]> = {
  numero_sap: ['fecha', 'date', 'ultima', 'ultimo', 'last', 'texto', 'descripcion', 'tipo', 'clase', 'equipo', 'cero', 'puesto', 'ubicacion', 'type', 'text'],
  equipo: ['tipo', 'clase', 'ubicacion', 'texto', 'descripcion', 'denominacion', 'fecha', 'orden', 'type'],
  fecha_programada: ['ultima', 'ultimo', 'last', 'anterior', 'fin', 'finalizacion'],
  fecha_ultima_sap: ['programada', 'programado', 'basic', 'scheduled'],
  tipo: ['equipo', 'fecha', 'texto', 'ubicacion', 'numero', 'date'],
  descripcion: ['fecha', 'tipo', 'clase', 'equipo', 'numero', 'date'],
};
const ORDEN_CONTENIDO: CampoSap[] = ['fecha_ultima_sap', 'fecha_programada', 'numero_sap', 'equipo', 'tipo', 'descripcion'];

const contienePalabras = (titulo: string, sin: string) => ` ${titulo} `.includes(` ${sin} `);

/** Campo de cada columna (indice) y titulo: cada titulo sirve a un solo campo y cada campo a un solo titulo. */
function reconocer(titulos: string[]): Map<number, CampoSap> {
  const norm = titulos.map(normalizar);
  const asignado = new Map<number, CampoSap>();
  const usado = new Set<CampoSap>();
  // 1) exacta
  for (const campo of CAMPOS) {
    const i = norm.findIndex((t, k) => t && !asignado.has(k) && SINONIMOS[campo].includes(t));
    if (i >= 0) { asignado.set(i, campo); usado.add(campo); }
  }
  // 2) por contenido
  for (const campo of ORDEN_CONTENIDO) {
    if (usado.has(campo)) continue;
    const i = norm.findIndex((t, k) => t && !asignado.has(k)
      && SINONIMOS[campo].some((s) => contienePalabras(t, s)) && !EXCLUYE[campo].some((x) => contienePalabras(t, x)));
    if (i >= 0) { asignado.set(i, campo); usado.add(campo); }
  }
  return asignado;
}

// ---------------------------------------------------------------- celdas

type Valor = string | number | boolean | Date | null;

/** Valor simple de una celda: formulas -> su resultado, texto enriquecido -> texto, hipervinculo -> texto. */
export function valorCelda(v: unknown): Valor {
  if (v === null || v === undefined) return null;
  if (v instanceof Date || typeof v === 'string' || typeof v === 'number' || typeof v === 'boolean') return v;
  if (typeof v === 'object') {
    const o = v as Record<string, unknown>;
    if ('result' in o) return valorCelda(o.result);
    if ('formula' in o || 'sharedFormula' in o) return null;
    if (Array.isArray(o.richText)) return (o.richText as { text?: string }[]).map((t) => t.text ?? '').join('');
    if ('text' in o) return valorCelda(o.text);
    if ('error' in o) return null;
  }
  return null;
}
export const textoDe = (v: Valor): string => {
  if (v === null) return '';
  if (v instanceof Date) return v.toISOString().slice(0, 10);
  if (typeof v === 'number') return Number.isInteger(v) ? v.toFixed(0) : String(v);
  return String(v).replace(/ /g, ' ').trim();
};

const DIA_MS = 86_400_000;
const pad = (n: number) => String(n).padStart(2, '0');
function fechaValida(a: number, m: number, d: number): string | null {
  if (a < 1900 || a > 2200 || m < 1 || m > 12 || d < 1 || d > 31) return null;
  const f = new Date(Date.UTC(a, m - 1, d));
  return f.getUTCFullYear() === a && f.getUTCMonth() === m - 1 && f.getUTCDate() === d ? `${a}-${pad(m)}-${pad(d)}` : null;
}
const desdeSerie = (n: number): string | null => (n >= 20000 && n < 80000 ? new Date(Date.UTC(1899, 11, 30) + Math.floor(n) * DIA_MS).toISOString().slice(0, 10) : null);

/** Fecha de una celda como AAAA-MM-DD, sin corrimiento de zona (exceljs entrega las fechas de Excel como UTC «ingenuo»). */
export function fechaDe(v: Valor): string | null {
  if (v === null) return null;
  if (v instanceof Date) return Number.isNaN(v.getTime()) ? null : v.toISOString().slice(0, 10);
  if (typeof v === 'number') return desdeSerie(v);
  if (typeof v !== 'string') return null;
  const t = v.replace(/ /g, ' ').trim();
  let m = /^(\d{4})-(\d{1,2})-(\d{1,2})(?:$|[T\s])/.exec(t);
  if (m) return fechaValida(Number(m[1]), Number(m[2]), Number(m[3]));
  m = /^(\d{1,2})[/.\-](\d{1,2})[/.\-](\d{2}|\d{4})(?:$|[T\s])/.exec(t);
  if (m) return fechaValida(m[3].length === 2 ? 2000 + Number(m[3]) : Number(m[3]), Number(m[2]), Number(m[1]));
  if (/^\d{5}(\.\d+)?$/.test(t)) return desdeSerie(Number(t));
  return null;
}

/** Numero de orden: sin «.0», conservando ceros a la izquierda cuando viene como texto. */
export function numeroOrden(v: Valor): string {
  if (v === null) return '';
  if (typeof v === 'number') return Number.isFinite(v) ? (Number.isInteger(v) ? v.toFixed(0) : String(v)) : '';
  const t = textoDe(v);
  return /^\d+\.0+$/.test(t) ? t.replace(/\.0+$/, '') : t;
}

/** «CERO-009», «CERO 9», «cero009», «9» -> «CERO-009»; null si no se reconoce. */
export function codigoCero(v: Valor): string | null {
  const t = textoDe(v).replace(/\.0+$/, '');
  const m = /^(?:cero)?[\s_.\-]*(\d{1,3})$/i.exec(t);
  return m ? `CERO-${m[1].padStart(3, '0')}` : null;
}

function especialidadDe(v: Valor): 'ELECTRICA' | 'MECANICA' | 'AMBAS' | null {
  const t = normalizar(textoDe(v));
  const e = t.includes('electr');
  const m = t.includes('mecan');
  if (e && m) return 'AMBAS';
  return e ? 'ELECTRICA' : m ? 'MECANICA' : null;
}

// ---------------------------------------------------------------- lectura

export async function leerExcelSap(archivo: Buffer): Promise<LecturaSap> {
  const wb = new ExcelJS.Workbook();
  try {
    // Un .xls antiguo, un .csv o cualquier otro archivo no es un zip de Office: exceljs lanza.
    if (archivo.length < 4 || archivo[0] !== 0x50 || archivo[1] !== 0x4b) throw new Error('no zip');
    await wb.xlsx.load(archivo as unknown as ArrayBuffer);
  } catch {
    throw new ErrorArchivoSap();
  }
  if (!wb.worksheets.length) throw new ErrorArchivoSap();

  // Encabezado: la fila (de las primeras 30 de cada hoja) que reconoce mas campos.
  let mejor: { hoja: ExcelJS.Worksheet; fila: number; titulos: string[]; cols: Map<number, CampoSap> } | null = null;
  let primeraNoVacia: string[] | null = null;
  for (const hoja of wb.worksheets) {
    const tope = Math.min(hoja.rowCount, FILAS_ENCABEZADO);
    for (let r = 1; r <= tope; r++) {
      const fila = hoja.getRow(r);
      const titulos: string[] = [];
      for (let c = 1; c <= Math.max(fila.cellCount, 1); c++) titulos.push(textoDe(valorCelda(fila.getCell(c).value)));
      if (!titulos.some(Boolean)) continue;
      if (!primeraNoVacia) primeraNoVacia = titulos.filter(Boolean);
      const cols = reconocer(titulos);
      if (cols.size > (mejor?.cols.size ?? 0)) mejor = { hoja, fila: r, titulos, cols };
    }
  }
  if (!mejor) {
    return { encontradas: primeraNoVacia ?? [], reconocidas: [], faltan: OBLIGATORIOS.map((c) => NOMBRE_CAMPO[c]), errores: [], filas: [] };
  }
  const colDe = new Map<CampoSap, number>();
  for (const [i, campo] of mejor.cols) colDe.set(campo, i + 1);
  const reconocidas = CAMPOS.filter((c) => colDe.has(c)).map((campo) => ({ campo, titulo: mejor!.titulos[(colDe.get(campo) as number) - 1] }));
  const encontradas = mejor.titulos.filter(Boolean);
  const faltan = OBLIGATORIOS.filter((c) => !colDe.has(c)).map((c) => NOMBRE_CAMPO[c]);
  if (faltan.length) return { encontradas, reconocidas, faltan, errores: [], filas: [] };

  const errores: LecturaSap['errores'] = [];
  const filas: FilaCargaSap[] = [];
  const vistos = new Map<string, number>();
  const { hoja } = mejor;
  let datos = 0;
  for (let r = mejor.fila + 1; r <= hoja.rowCount; r++) {
    const fila = hoja.getRow(r);
    const celda = (campo: CampoSap): Valor => {
      const c = colDe.get(campo);
      return c ? valorCelda(fila.getCell(c).value) : null;
    };
    let vacia = true;
    for (let c = 1; c <= fila.cellCount; c++) if (textoDe(valorCelda(fila.getCell(c).value)) !== '') { vacia = false; break; }
    if (vacia) continue;
    if (++datos > MAX_FILAS_SAP) {
      errores.push({ fila: null, motivo: `El archivo tiene más de ${MAX_FILAS_SAP} filas con datos.` });
      break;
    }
    const antes = errores.length;
    const err = (motivo: string) => errores.push({ fila: r, motivo });

    const numero = numeroOrden(celda('numero_sap'));
    if (!numero) err('Falta el número de orden.');
    else if (numero.length > 20) err(`El número de orden «${numero}» supera 20 caracteres.`);
    else if (vistos.has(numero)) err(`El número de orden ${numero} está repetido en el archivo (filas ${vistos.get(numero)} y ${r}).`);
    else vistos.set(numero, r);

    const eqRaw = celda('equipo');
    const cero = codigoCero(eqRaw);
    if (textoDe(eqRaw) === '') err('Falta el equipo.');
    else if (!cero) err(`El equipo «${textoDe(eqRaw)}» no se reconoce como un CERO (ej. CERO-009).`);

    const progRaw = celda('fecha_programada');
    const prog = fechaDe(progRaw);
    if (textoDe(progRaw) === '') err('Falta la fecha programada.');
    else if (!prog) err(`La fecha programada «${textoDe(progRaw)}» no es válida (dd/mm/aaaa).`);

    const ultRaw = celda('fecha_ultima_sap');
    const ult = fechaDe(ultRaw);
    if (textoDe(ultRaw) === '') err('Falta la fecha de la última orden.');
    else if (!ult) err(`La fecha de la última orden «${textoDe(ultRaw)}» no es válida (dd/mm/aaaa).`);
    if (prog && ult && ult > prog) err(`La fecha de la última orden (${ult}) no puede ser posterior a la fecha programada (${prog}).`);

    const tipoRaw = celda('tipo');
    const esp = especialidadDe(tipoRaw);
    if (textoDe(tipoRaw) === '') err('Falta el tipo de orden (eléctrico o mecánico).');
    else if (esp === 'AMBAS') err(`El tipo «${textoDe(tipoRaw)}» dice eléctrico y mecánico a la vez; debe ser uno solo.`);
    else if (!esp) err(`El tipo «${textoDe(tipoRaw)}» no es eléctrico ni mecánico.`);

    if (errores.length === antes && cero && prog && ult && (esp === 'ELECTRICA' || esp === 'MECANICA')) {
      filas.push({ fila: r, numeroSap: numero, cero, especialidad: esp, fechaProgramada: prog, fechaUltima: ult, descripcion: textoDe(celda('descripcion')) || null });
    }
  }
  return { encontradas, reconocidas, faltan: [], errores, filas };
}

// ---------------------------------------------------------------- plantilla

/** plantilla_ordenes_SAP.xlsx: hoja de datos con los titulos claros y hoja de ayuda con una fila de ejemplo. */
export async function plantillaSap(): Promise<Buffer> {
  const wb = new ExcelJS.Workbook();
  const datos = wb.addWorksheet('Órdenes');
  datos.columns = [
    { header: 'Orden', key: 'orden', width: 16 },
    { header: 'Equipo', key: 'equipo', width: 14 },
    { header: 'Fecha programada', key: 'prog', width: 20, style: { numFmt: 'dd/mm/yyyy' } },
    { header: 'Fecha última orden', key: 'ult', width: 20, style: { numFmt: 'dd/mm/yyyy' } },
    { header: 'Tipo', key: 'tipo', width: 14 },
    { header: 'Descripción', key: 'desc', width: 40 },
  ];
  datos.getRow(1).font = { bold: true };
  datos.views = [{ state: 'frozen', ySplit: 1 }];
  const ayuda = wb.addWorksheet('Ayuda');
  ayuda.columns = [
    { header: 'Orden', width: 16 }, { header: 'Equipo', width: 14 },
    { header: 'Fecha programada', width: 20, style: { numFmt: 'dd/mm/yyyy' } },
    { header: 'Fecha última orden', width: 20, style: { numFmt: 'dd/mm/yyyy' } },
    { header: 'Tipo', width: 14 }, { header: 'Descripción', width: 40 },
  ];
  ayuda.getRow(1).font = { bold: true };
  ayuda.addRow(['4000123456', 'CERO-009', new Date(Date.UTC(2026, 11, 15)), new Date(Date.UTC(2026, 8, 1)), 'Eléctrico', 'Preventivo trimestral (ejemplo)']);
  ayuda.addRow([]);
  const notas = [
    'Una fila por orden, en la hoja «Órdenes» (esta hoja es solo de ayuda y no se lee).',
    'Orden: número de la orden de SAP. Equipo: CERO-009, CERO 9 o solo 9.',
    'Fecha programada y Fecha última orden: dd/mm/aaaa; la última orden no puede ser posterior a la programada.',
    'Tipo: debe decir «eléctrico» o «mecánico».',
    'Se aceptan los títulos de columna de SAP (Orden, Fe.inic.progr., Texto breve…); las columnas que sobren se ignoran.',
  ];
  for (const n of notas) ayuda.addRow([n]);
  return Buffer.from(await wb.xlsx.writeBuffer());
}
