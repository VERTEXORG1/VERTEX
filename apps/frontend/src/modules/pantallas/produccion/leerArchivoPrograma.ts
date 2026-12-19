/*
 * Lector de archivos del «programa del mes»: convierte .xlsx, .docx, .csv o .txt
 * al TSV canónico que entiende el backend (programa.ts → produccion.cargar_programa):
 * Producto, Formato, Línea, Inicio, Fin, m². Fechas dd/mm/aaaa (estilo 103 de SQL);
 * números con coma decimal (el procedimiento quita los puntos como miles).
 */
import JSZip from 'jszip';

export const ENCABEZADO_PROGRAMA = 'Producto\tFormato\tLínea\tInicio\tFin\tm²';
type Campo = 'producto' | 'formato' | 'linea' | 'inicio' | 'fin' | 'm2';
const CAMPOS: Campo[] = ['producto', 'formato', 'linea', 'inicio', 'fin', 'm2'];

const quitarTildes = (s: string) => s.normalize('NFD').replace(/[̀-ͯ]/g, '');
const norm = (s: string) => quitarTildes(s).toLowerCase().replace(/\s+/g, ' ').trim();
const limpia = (s: string) => s.replace(/[\t\r\n]+/g, ' ').trim();

function campoDe(enc: string): Campo | null {
  const n = norm(enc).replace(/²/g, '2');
  if (n === 'producto') return 'producto';
  if (n === 'formato') return 'formato';
  if (['linea', 'ln'].includes(n)) return 'linea';
  if (['inicio', 'desde', 'fecha inicio'].includes(n)) return 'inicio';
  if (['fin', 'hasta', 'fecha fin'].includes(n)) return 'fin';
  if (['m2', 'm2 meta', 'metros'].includes(n)) return 'm2';
  return null;
}

/** Filas de celdas → TSV canónico. Sin encabezado reconocible: orden viejo o del backend. */
function filasATsv(filas: string[][]): string {
  const datos = filas.map((f) => f.map(limpia)).filter((f) => f.some((c) => c !== ''));
  if (!datos.length) return ENCABEZADO_PROGRAMA;
  const mapa: Partial<Record<Campo, number>> = {};
  datos[0].forEach((c, i) => {
    const k = campoDe(c);
    if (k && mapa[k] === undefined) mapa[k] = i;
  });
  let cuerpo = datos;
  let idx: number[];
  if (mapa.producto !== undefined && mapa.linea !== undefined) {
    idx = CAMPOS.map((k) => mapa[k] ?? -1);
    cuerpo = datos.slice(1);
  } else {
    const p = datos[0][0] ?? '';
    if (/^(\d+|l\d+)$/i.test(p)) idx = [1, 2, 0, 3, 4, 5]; // Línea, Producto, Formato, Desde, Hasta, m²
    else idx = [0, 1, 2, 3, 4, 5];
    if (/^producto\b/.test(norm(p))) cuerpo = datos.slice(1);
  }
  const out = cuerpo.map((f) => idx.map((i) => (i >= 0 ? f[i] ?? '' : '')).join('\t'));
  return [ENCABEZADO_PROGRAMA, ...out].join('\n');
}

/** Texto delimitado (tab, ; o ,) con comillas dobles → filas de celdas */
function partirDelimitado(texto: string): string[][] {
  texto = texto.replace(/^\uFEFF/, '');
  const primera = texto.split(/\r?\n/).find((l) => l.trim() !== '') ?? '';
  const cuenta = (c: string) => primera.split(c).length - 1;
  let sep = '\t';
  let mejor = cuenta('\t');
  for (const c of [';', ',']) if (cuenta(c) > mejor) { mejor = cuenta(c); sep = c; }
  const filas: string[][] = [];
  let fila: string[] = [];
  let celda = '';
  let i = 0;
  while (i < texto.length) {
    const ch = texto[i];
    if (ch === '"' && celda === '') {
      i++;
      while (i < texto.length) {
        if (texto[i] === '"') {
          if (texto[i + 1] === '"') { celda += '"'; i += 2; continue; }
          i++;
          break;
        }
        celda += texto[i++];
      }
      continue;
    }
    if (ch === sep) { fila.push(celda); celda = ''; }
    else if (ch === '\n') { fila.push(celda); filas.push(fila); fila = []; celda = ''; }
    else if (ch !== '\r') celda += ch;
    i++;
  }
  fila.push(celda);
  filas.push(fila);
  return filas;
}

export function aTextoCanonico(texto: string): string {
  const filas = partirDelimitado(texto);
  const con = filas.filter((f) => f.some((c) => c.trim() !== ''));
  if (!con.length) return texto;
  const hay = con[0].some((c) => campoDe(c) !== null) && con[0].some((c) => campoDe(c) === 'producto') && con[0].some((c) => campoDe(c) === 'linea');
  return hay ? filasATsv(con) : texto;
}

export function unirProgramas(textos: string[]): string {
  const filas: string[] = [];
  for (const t of textos)
    for (const l of t.split(/\r?\n/)) {
      if (l.trim() === '') continue;
      if (/^producto\b/.test(norm(l.split('\t')[0] ?? ''))) continue;
      filas.push(l);
    }
  return [ENCABEZADO_PROGRAMA, ...filas].join('\n');
}

// ───────────── Excel ─────────────
const parseXml = (s: string) => new DOMParser().parseFromString(s, 'application/xml');
const hijos = (el: Element, nombre: string) => Array.from(el.getElementsByTagName(nombre));
const colIndice = (ref: string) => {
  const m = /^([A-Z]+)/i.exec(ref);
  let n = 0;
  for (const ch of (m?.[1] ?? 'A').toUpperCase()) n = n * 26 + ch.charCodeAt(0) - 64;
  return n - 1;
};
const dd = (n: number) => String(n).padStart(2, '0');

/** Serial de Excel (1900; 25569 = 1970-01-01) → dd/mm/aaaa [hh:mm] */
function serialAFecha(v: number): string {
  const ms = Math.round((v - 25569) * 86400000);
  const d = new Date(ms);
  const base = `${dd(d.getUTCDate())}/${dd(d.getUTCMonth() + 1)}/${d.getUTCFullYear()}`;
  const h = d.getUTCHours(), mi = d.getUTCMinutes();
  return h || mi ? `${base} ${dd(h)}:${dd(mi)}` : base;
}
const numATexto = (s: string) => {
  const n = Number(s);
  if (!Number.isFinite(n)) return s;
  return String(Math.round(n * 1e6) / 1e6).replace('.', ',');
};

async function leerXlsx(buf: ArrayBuffer): Promise<string[][]> {
  const zip = await JSZip.loadAsync(buf);
  const txt = async (p: string) => (await zip.file(p)?.async('string')) ?? null;
  const wb = await txt('xl/workbook.xml');
  if (!wb) throw new Error('El archivo .xlsx no es válido');
  const hoja = hijos(parseXml(wb).documentElement, 'sheet')[0];
  const rid = hoja?.getAttribute('r:id') ?? hoja?.getAttributeNS('http://schemas.openxmlformats.org/officeDocument/2006/relationships', 'id');
  let ruta = 'xl/worksheets/sheet1.xml';
  const rels = await txt('xl/_rels/workbook.xml.rels');
  if (rels && rid) {
    const rel = hijos(parseXml(rels).documentElement, 'Relationship').find((r) => r.getAttribute('Id') === rid);
    const destino = rel?.getAttribute('Target');
    if (destino) ruta = destino.startsWith('/') ? destino.slice(1) : 'xl/' + destino.replace(/^\.\//, '');
  }
  const xmlHoja = await txt(ruta);
  if (!xmlHoja) throw new Error('No se encontró la primera hoja del .xlsx');
  const compartidas: string[] = [];
  const ss = await txt('xl/sharedStrings.xml');
  if (ss) for (const si of hijos(parseXml(ss).documentElement, 'si')) compartidas.push(hijos(si, 't').map((t) => t.textContent ?? '').join(''));
  // estilos de fecha
  const fechaXf = new Set<number>();
  const st = await txt('xl/styles.xml');
  if (st) {
    const sx = parseXml(st).documentElement;
    const fmtsFecha = new Set<number>([14, 15, 16, 17, 22, 27, 30, 36, 45, 46, 47, 50, 57]);
    for (const nf of hijos(sx, 'numFmt')) if (/[dy]/i.test((nf.getAttribute('formatCode') ?? '').replace(/"[^"]*"|\[[^\]]*\]/g, ''))) fmtsFecha.add(Number(nf.getAttribute('numFmtId')));
    const cx = hijos(sx, 'cellXfs')[0];
    if (cx) Array.from(cx.children).forEach((xf, i) => { if (fmtsFecha.has(Number(xf.getAttribute('numFmtId')))) fechaXf.add(i); });
  }
  const filasXml = hijos(parseXml(xmlHoja).documentElement, 'row');
  const filas: string[][] = [];
  const colsFecha = new Set<number>();
  const datos: { c: number; t: string; v: string; s: number }[][] = [];
  for (const r of filasXml) {
    const fila: { c: number; t: string; v: string; s: number }[] = [];
    let sig = 0;
    for (const c of Array.from(r.children).filter((e) => e.localName === 'c')) {
      const ref = c.getAttribute('r');
      const col = ref ? colIndice(ref) : sig;
      sig = col + 1;
      const t = c.getAttribute('t') ?? 'n';
      const vEl = hijos(c, 'v')[0];
      let v = vEl?.textContent ?? '';
      if (t === 's') v = compartidas[Number(v)] ?? '';
      else if (t === 'inlineStr') v = hijos(c, 't').map((x) => x.textContent ?? '').join('');
      else if (t === 'b') v = v === '1' ? 'VERDADERO' : 'FALSO';
      fila.push({ c: col, t, v, s: Number(c.getAttribute('s') ?? 0) });
    }
    datos.push(fila);
  }
  // columnas de fecha por encabezado (primera fila con datos)
  const enc = datos.find((f) => f.length);
  enc?.forEach((x) => { const k = campoDe(x.v); if (k === 'inicio' || k === 'fin') colsFecha.add(x.c); });
  datos.forEach((fila, ri) => {
    const out: string[] = [];
    for (const x of fila) {
      let v = x.v;
      const numerica = x.t === 'n' || x.t === '';
      if (numerica && v !== '' && Number.isFinite(Number(v))) {
        v = (colsFecha.has(x.c) && datos[ri] !== enc) || fechaXf.has(x.s) ? serialAFecha(Number(v)) : numATexto(v);
      }
      out[x.c] = v;
    }
    filas.push(Array.from(out, (c) => c ?? ''));
  });
  return filas;
}

// ───────────── Word ─────────────
async function leerDocx(buf: ArrayBuffer): Promise<string[][]> {
  const zip = await JSZip.loadAsync(buf);
  const xml = await zip.file('word/document.xml')?.async('string');
  if (!xml) throw new Error('El archivo .docx no es válido');
  const tbl = hijos(parseXml(xml).documentElement, 'w:tbl')[0];
  if (!tbl) throw new Error('El documento de Word no tiene ninguna tabla');
  return hijos(tbl, 'w:tr').map((tr) =>
    Array.from(tr.children)
      .filter((e) => e.nodeName === 'w:tc')
      .map((tc) => hijos(tc, 'w:p').map((p) => hijos(p, 'w:t').map((t) => t.textContent ?? '').join('')).filter((x) => x !== '').join(' ')),
  );
}

const leerBuffer = (f: File): Promise<ArrayBuffer> =>
  typeof f.arrayBuffer === 'function'
    ? f.arrayBuffer()
    : new Promise((ok, mal) => { const r = new FileReader(); r.onload = () => ok(r.result as ArrayBuffer); r.onerror = () => mal(r.error); r.readAsArrayBuffer(f); });
const leerTexto = async (f: File) => new TextDecoder('utf-8').decode(await leerBuffer(f));

export async function leerArchivoPrograma(archivo: File): Promise<string> {
  const ext = /\.([a-z0-9]+)$/i.exec(archivo.name)?.[1].toLowerCase();
  if (ext === 'xlsx') return filasATsv(await leerXlsx(await leerBuffer(archivo)));
  if (ext === 'docx') return filasATsv(await leerDocx(await leerBuffer(archivo)));
  if (ext === 'csv' || ext === 'txt') return filasATsv(partirDelimitado(await leerTexto(archivo)));
  throw new Error('Formato no admitido: usa .xlsx, .docx, .csv o .txt');
}
