import { createHash } from 'node:crypto';
import { gunzipSync, gzipSync } from 'node:zlib';

/*
 * Formato del archivo del mes (F07 · S2 · etapa 4, decisiones 12 y 14).
 * Texto UTF-8 separado por «;», comprimido con gzip. Primero un encabezado con la
 * versión, el mes, la línea y las escalas de las columnas enteras; luego, por cada
 * tabla, una línea «tabla;<nombre>;filas;<n>;<col1>;<col2>…» seguida de sus filas;
 * al final «fin;<total de filas>». Valores: \N = NULL; \x<hex> = binario; el resto
 * es texto con «\» «;» y saltos de línea escapados. Las fechas van en ISO UTC sin Z.
 */

export const VERSION_FORMATO = 'VX-CSV-1';

/** Escalas de los sufijos de columna (los datos se guardan enteros, como en la base) */
export const ESCALAS =
  'chz=0.01 Hz;ca=0.01 A;dv=0.1 V;dpct=0.1 %;dc=0.1 C;dkwh=0.1 kWh;wh=1 Wh;v=1 V;w=1 W;dbm=1 dBm;ms=1 ms;s=1 s';

export type Valor = string | null | { hex: string };

export interface TablaArchivo {
  nombre: string;
  columnas: string[];
  filas: Valor[][];
}

export interface ContenidoArchivo {
  version: string;
  mes: string;
  /** null = archivo de planta */
  linea: number | null;
  escalas: string;
  tablas: TablaArchivo[];
}

const NULO = '\\N';

function escapar(texto: string): string {
  return texto.replace(/\\/g, '\\\\').replace(/;/g, '\\s').replace(/\n/g, '\\n').replace(/\r/g, '\\r');
}

function desescapar(texto: string): string {
  return texto.replace(/\\(.)/g, (_, c: string) => (c === 's' ? ';' : c === 'n' ? '\n' : c === 'r' ? '\r' : c));
}

/** Un valor tal como lo devuelve mssql → texto del archivo */
export function codificar(v: unknown): string {
  if (v === null || v === undefined) return NULO;
  if (Buffer.isBuffer(v)) return `\\x${v.toString('hex').toUpperCase()}`;
  if (v instanceof Date) return v.toISOString().slice(0, 23);
  if (typeof v === 'boolean') return v ? '1' : '0';
  return escapar(String(v));
}

export function decodificar(campo: string): Valor {
  if (campo === NULO) return null;
  if (campo.startsWith('\\x')) return { hex: campo.slice(2) };
  return desescapar(campo);
}

/** Divide una línea por «;» sin romper los escapes */
function campos(linea: string): string[] {
  const salida: string[] = [];
  let actual = '';
  for (let i = 0; i < linea.length; i++) {
    const c = linea[i];
    if (c === '\\' && i + 1 < linea.length) {
      actual += c + linea[i + 1];
      i++;
    } else if (c === ';') {
      salida.push(actual);
      actual = '';
    } else actual += c;
  }
  salida.push(actual);
  return salida;
}

export function serializar(mes: string, linea: number | null, tablas: { nombre: string; columnas: string[]; filas: Record<string, unknown>[] }[]): string {
  const lineas = [`VERTEX-ARCHIVO-MENSUAL;${VERSION_FORMATO}`, `mes;${mes}`, `linea;${linea ?? 'planta'}`, `escalas;${ESCALAS}`];
  let total = 0;
  for (const t of tablas) {
    lineas.push(['tabla', t.nombre, 'filas', String(t.filas.length), ...t.columnas].join(';'));
    for (const f of t.filas) lineas.push(t.columnas.map((c) => codificar(f[c])).join(';'));
    total += t.filas.length;
  }
  lineas.push(`fin;${total}`);
  return lineas.join('\n') + '\n';
}

export function leer(texto: string): ContenidoArchivo {
  const ls = texto.split('\n');
  if (ls[ls.length - 1] === '') ls.pop();
  const [marca, version] = campos(ls[0] ?? '');
  if (marca !== 'VERTEX-ARCHIVO-MENSUAL' || version !== VERSION_FORMATO) throw new Error('El archivo no es un archivo mensual de VERTEX en formato ' + VERSION_FORMATO);
  const mes = campos(ls[1])[1];
  const lin = campos(ls[2])[1];
  const escalas = ls[3].slice('escalas;'.length);
  const tablas: TablaArchivo[] = [];
  let i = 4;
  let total = 0;
  while (i < ls.length) {
    const c = campos(ls[i]);
    if (c[0] === 'fin') {
      if (Number(c[1]) !== total) throw new Error(`El archivo dice ${c[1]} filas y trae ${total}`);
      return { version, mes, linea: lin === 'planta' ? null : Number(lin), escalas, tablas };
    }
    if (c[0] !== 'tabla') throw new Error(`Línea ${i + 1}: se esperaba «tabla»`);
    const n = Number(c[3]);
    const columnas = c.slice(4);
    const filas: Valor[][] = [];
    for (let k = 0; k < n; k++) {
      const f = campos(ls[i + 1 + k] ?? '');
      if (f.length !== columnas.length) throw new Error(`Tabla ${c[1]}: fila ${k + 1} con ${f.length} campos (se esperaban ${columnas.length})`);
      filas.push(f.map(decodificar));
    }
    tablas.push({ nombre: c[1], columnas, filas });
    total += n;
    i += 1 + n;
  }
  throw new Error('El archivo está incompleto (falta «fin»)');
}

export const comprimir = (texto: string): Buffer => gzipSync(Buffer.from(texto, 'utf8'), { level: 9 });
export const descomprimir = (datos: Buffer): string => gunzipSync(datos).toString('utf8');
export const huella = (datos: Buffer): Buffer => createHash('sha256').update(datos).digest();

/** Literal T-SQL para reimportar un valor (SQL Server convierte el texto al tipo de la columna) */
export function literalSql(v: Valor): string {
  if (v === null) return 'NULL';
  if (typeof v === 'object') return `0x${v.hex}`;
  return `N'${v.replace(/'/g, "''")}'`;
}
