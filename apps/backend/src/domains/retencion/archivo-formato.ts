import { createHash } from 'node:crypto';
import { StringDecoder } from 'node:string_decoder';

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

/* Funciones por línea del formato: las comparten la versión en memoria y la versión en flujo. */

export const lineasCabecera = (mes: string, linea: number | null): string[] => [
  `VERTEX-ARCHIVO-MENSUAL;${VERSION_FORMATO}`,
  `mes;${mes}`,
  `linea;${linea ?? 'planta'}`,
  `escalas;${ESCALAS}`,
];
export const lineaTabla = (nombre: string, filas: number, columnas: string[]) => ['tabla', nombre, 'filas', String(filas), ...columnas].join(';');
export const lineaFila = (columnas: string[], fila: Record<string, unknown>) => columnas.map((c) => codificar(fila[c])).join(';');
export const lineaFin = (total: number) => `fin;${total}`;

export type Evento = { tipo: 'tabla'; nombre: string; columnas: string[] } | { tipo: 'fila'; valores: Valor[] };

/** Lee el archivo línea a línea y aplica todas las validaciones; `cerrar()` al terminar */
export class LectorArchivo {
  version = '';
  mes = '';
  /** null = archivo de planta */
  linea: number | null = null;
  escalas = '';
  private numero = 0;
  private total = 0;
  private terminado = false;
  private tabla = { nombre: '', columnas: [] as string[], filas: 0, leidas: 0 };

  leerLinea(texto: string): Evento | null {
    if (this.terminado) return null;
    const i = this.numero++;
    if (i === 0) {
      const [marca, version] = campos(texto);
      if (marca !== 'VERTEX-ARCHIVO-MENSUAL' || version !== VERSION_FORMATO) throw new Error('El archivo no es un archivo mensual de VERTEX en formato ' + VERSION_FORMATO);
      this.version = version;
    } else if (i === 1) this.mes = campos(texto)[1];
    else if (i === 2) {
      const l = campos(texto)[1];
      this.linea = l === 'planta' ? null : Number(l);
    } else if (i === 3) this.escalas = texto.slice('escalas;'.length);
    else if (this.tabla.leidas < this.tabla.filas) {
      const { nombre, columnas } = this.tabla;
      const k = ++this.tabla.leidas;
      const f = campos(texto);
      if (f.length !== columnas.length) throw new Error(`Tabla ${nombre}: fila ${k} con ${f.length} campos (se esperaban ${columnas.length})`);
      return { tipo: 'fila', valores: f.map(decodificar) };
    } else {
      const c = campos(texto);
      if (c[0] === 'fin') {
        if (Number(c[1]) !== this.total) throw new Error(`El archivo dice ${c[1]} filas y trae ${this.total}`);
        this.terminado = true;
        return null;
      }
      if (c[0] !== 'tabla') throw new Error(`Línea ${i + 1}: se esperaba «tabla»`);
      this.tabla = { nombre: c[1], columnas: c.slice(4), filas: Number(c[3]), leidas: 0 };
      this.total += this.tabla.filas;
      return { tipo: 'tabla', nombre: this.tabla.nombre, columnas: this.tabla.columnas };
    }
    return null;
  }

  cerrar() {
    if (!this.terminado) throw new Error('El archivo está incompleto (falta «fin»)');
  }
}

/**
 * Trozos de bytes → grupos de líneas. Separa SOLO por «\n» y no corta caracteres
 * UTF-8 partidos entre dos trozos (readline también cortaría en «\r» y otros separadores).
 */
export async function* partirLineas(trozos: AsyncIterable<Buffer> | Iterable<Buffer>): AsyncGenerator<string[]> {
  const utf8 = new StringDecoder('utf8');
  let resto = '';
  for await (const trozo of trozos) {
    const partes = (resto + utf8.write(trozo)).split('\n');
    resto = partes.pop() as string;
    yield partes;
  }
  resto += utf8.end();
  if (resto !== '') yield [resto];
}

export function serializar(mes: string, linea: number | null, tablas: { nombre: string; columnas: string[]; filas: Record<string, unknown>[] }[]): string {
  const lineas = lineasCabecera(mes, linea);
  let total = 0;
  for (const t of tablas) {
    lineas.push(lineaTabla(t.nombre, t.filas.length, t.columnas));
    for (const f of t.filas) lineas.push(lineaFila(t.columnas, f));
    total += t.filas.length;
  }
  lineas.push(lineaFin(total));
  return lineas.join('\n') + '\n';
}

export function leer(texto: string): ContenidoArchivo {
  const ls = texto.split('\n');
  if (ls[ls.length - 1] === '') ls.pop();
  const lector = new LectorArchivo();
  const tablas: TablaArchivo[] = [];
  for (const l of ls) {
    const e = lector.leerLinea(l);
    if (e?.tipo === 'tabla') tablas.push({ nombre: e.nombre, columnas: e.columnas, filas: [] });
    else if (e?.tipo === 'fila') tablas[tablas.length - 1].filas.push(e.valores);
  }
  lector.cerrar();
  return { version: lector.version, mes: lector.mes, linea: lector.linea, escalas: lector.escalas, tablas };
}

export const NIVEL_GZIP = 9;
export const huella = (datos: Buffer): Buffer => createHash('sha256').update(datos).digest();
