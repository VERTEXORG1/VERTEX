import { createHash, randomBytes } from 'node:crypto';
import { createReadStream } from 'node:fs';
import { type FileHandle, mkdir, open, rename, rm } from 'node:fs/promises';
import { join } from 'node:path';
import { pipeline as encadenar } from 'node:stream';
import { pipeline } from 'node:stream/promises';
import { createGunzip, createGzip } from 'node:zlib';
import sql from 'mssql';
import { ejecutarSp } from '../admin-planta/admin-planta.db';
import {
  LectorArchivo,
  lineaFila,
  lineaFin,
  lineasCabecera,
  lineaTabla,
  NIVEL_GZIP,
  partirLineas,
  type Valor,
  VERSION_FORMATO,
} from './archivo-formato';
import { armarTabla, type ColumnaDestino, SQL_COLUMNAS_DESTINO } from './carga-masiva';
import { cargaMasiva, conLoginRetencion, consultar } from './retencion.db';

/*
 * Archivo del mes, copias, restauración, cierre y purga (F07 · S2 · etapa 4).
 * Orden del cierre (decisiones 12 y 14): el mes ya COMPILADO → un archivo DATOS_5MIN por
 * línea (más uno de planta) con huella SHA-256 → copias verificadas → restaurar en una base
 * temporal VERTEX_RESTAURA_* y comparar (diferencia 0) → ARCHIVADO → purga del mes.
 * Las reglas viven en los procedimientos; aquí solo se exporta, se copia y se reimporta.
 * [S2] Las lecturas del inversor van al archivo de su línea (inversor → caja → sistema). Cajas (nodo)
 * y bloques de estado van al archivo de planta: un nodo no tiene línea fija y un CERO
 * cambia de lugar. Así la suma de filas de los archivos es todo el detalle del mes.
 */

type Fila = Record<string, unknown>;
type Param = [string, sql.ISqlType | (() => sql.ISqlType), unknown];

export type Destino = 'DRIVE' | 'CORREO_1' | 'CORREO_2' | 'USB';

/** Tablas de detalle de 5 min: columna de tiempo y, si va por línea, cómo se llega al punto */
const TABLAS = [
  { esquema: 'red', nombre: 'LecturasInversor5Min', tiempo: 'instante', porLinea: true, filtro: '' },
  { esquema: 'red', nombre: 'LecturasNodo5Min', tiempo: 'instante', porLinea: false, filtro: '' },
  { esquema: 'planta', nombre: 'BloquesEstado', tiempo: 'inicio', porLinea: false, filtro: " AND x.clase = 'R'" },
] as const;

const UNION_LINEA = `LEFT JOIN red.Inversores t ON t.inversor_num = x.inversor_num
  LEFT JOIN red.Cajas c ON c.caja_num = t.caja_num
  LEFT JOIN planta.Sistemas l ON l.sistema_id = c.sistema_id`;

/** 'AAAA-MM' → primer día del mes (UTC) */
export function primerDia(mes: string): Date {
  if (!/^\d{4}-(0[1-9]|1[0-2])$/.test(mes)) throw new Error('El mes debe tener la forma AAAA-MM');
  return new Date(`${mes}-01T00:00:00Z`);
}

const parametrosMes = (mes: string): Param[] => {
  const d = primerDia(mes);
  const sig = new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth() + 1, 1));
  return [
    ['mes', sql.DateTime2(0), d],
    ['sig', sql.DateTime2(0), sig],
  ];
};

/** Líneas con lecturas del inversor en el mes (null = puntos sin línea, van al archivo de planta) */
export async function lineasDelMes(mes: string): Promise<number[]> {
  const r = await consultar(
    `SELECT DISTINCT l.numero AS linea FROM (
       SELECT DISTINCT inversor_num FROM red.LecturasInversor5Min WHERE instante >= @mes AND instante < @sig) x
     ${UNION_LINEA} WHERE l.numero IS NOT NULL ORDER BY l.numero`,
    parametrosMes(mes),
  );
  return r.recordset.map((f) => Number(f.linea));
}

type Tabla = (typeof TABLAS)[number];

/** Filas de una tabla en [@mes, @sig): `seleccion` = x.* o el conteo */
function consultaTabla(seleccion: string, tabla: Tabla, linea: number | null, desde: Date, hasta: Date, orden = '') {
  const where = `x.${tabla.tiempo} >= @mes AND x.${tabla.tiempo} < @sig${tabla.filtro}`;
  const texto = tabla.porLinea
    ? `SELECT ${seleccion} FROM ${tabla.esquema}.${tabla.nombre} x ${UNION_LINEA} WHERE ${where} AND ${linea === null ? 'l.numero IS NULL' : 'l.numero = @linea'}${orden}`
    : `SELECT ${seleccion} FROM ${tabla.esquema}.${tabla.nombre} x WHERE ${where}${orden}`;
  const params: Param[] = [
    ['mes', sql.DateTime2(0), desde],
    ['sig', sql.DateTime2(0), hasta],
  ];
  if (linea !== null) params.push(['linea', sql.Int, linea]);
  return consultar(texto, params);
}

const DIA_MS = 86_400_000;
const LINEAS_POR_BLOQUE = 1_000;

/** Texto del archivo por bloques: las filas se consultan día a día para no tener el mes en memoria */
async function* textoArchivo(mes: string, linea: number | null, tablas: { tabla: Tabla; filas: number }[]): AsyncGenerator<Buffer> {
  const bloque = (lineas: string[]) => Buffer.from(lineas.join('\n') + '\n', 'utf8');
  const [desde, hasta] = parametrosMes(mes).map((p) => (p[2] as Date).getTime());
  yield bloque(lineasCabecera(`${mes}-01`, linea));
  let total = 0;
  for (const { tabla, filas } of tablas) {
    let escritas = 0;
    for (let d = desde; d < hasta; d += DIA_MS) {
      const r = await consultaTabla('x.*', tabla, linea, new Date(d), new Date(d + DIA_MS), ` ORDER BY x.${tabla.tiempo}`);
      // las columnas salen de la consulta, también con 0 filas
      if (d === desde) yield bloque([lineaTabla(tabla.nombre, filas, r.columnas)]);
      for (let i = 0; i < r.recordset.length; i += LINEAS_POR_BLOQUE) {
        yield bloque(r.recordset.slice(i, i + LINEAS_POR_BLOQUE).map((f) => lineaFila(r.columnas, f)));
      }
      escritas += r.recordset.length;
    }
    if (escritas !== filas) throw new Error(`Tabla ${tabla.nombre}: se contaron ${filas} filas y se escribieron ${escritas}`);
    total += escritas;
  }
  yield bloque([lineaFin(total)]);
}

export interface ArchivoExportado {
  linea: number | null;
  nombre: string;
  ruta: string;
  huella: Buffer;
  tamano: number;
  filas: number;
  tablas: string[];
}

/** Arma y guarda en disco el archivo de una línea (o de planta con null), en flujo */
export async function exportarLinea(mes: string, linea: number | null, dir: string): Promise<ArchivoExportado> {
  const [desde, hasta] = parametrosMes(mes).map((p) => p[2] as Date);
  const tablas: { tabla: Tabla; filas: number }[] = [];
  for (const tabla of TABLAS) {
    if (linea !== null && !tabla.porLinea) continue;
    const r = await consultaTabla('COUNT_BIG(*) AS filas', tabla, linea, desde, hasta);
    tablas.push({ tabla, filas: Number(r.recordset[0]?.filas ?? 0) });
  }
  const nombre = `VERTEX_${mes.replace('-', '')}_${linea === null ? 'planta' : `L${linea}`}_${VERSION_FORMATO}.csv.gz`;
  const filas = tablas.reduce((s, t) => s + t.filas, 0);
  const ruta = join(dir, nombre);
  const temporal = `${ruta}.${randomBytes(4).toString('hex')}.tmp`;
  // sin detalle de planta no se escribe archivo (no quedaría registrado)
  const escribir = linea !== null || filas > 0;
  const hash = createHash('sha256');
  let tamano = 0;
  let destino: FileHandle | null = null;
  try {
    if (escribir) {
      await mkdir(dir, { recursive: true });
      destino = await open(temporal, 'wx');
    }
    await pipeline(textoArchivo(mes, linea, tablas), createGzip({ level: NIVEL_GZIP }), async (fuente: AsyncIterable<Buffer>) => {
      for await (const trozo of fuente) {
        hash.update(trozo);
        tamano += trozo.length;
        await destino?.writeFile(trozo);
      }
    });
    if (destino) {
      await destino.close();
      destino = null;
      await rename(temporal, ruta);
    }
  } finally {
    await destino?.close();
    await rm(temporal, { force: true });
  }
  return {
    linea,
    nombre,
    ruta,
    huella: hash.digest(),
    tamano,
    filas,
    tablas: tablas.filter((t) => t.filas > 0).map((t) => t.tabla.nombre),
  };
}

/** Exporta todas las líneas y el archivo de planta, y los registra (retencion.registrar_archivo_mensual) */
export async function exportarMes(actorId: string, mes: string, dir: string) {
  const salida: (ArchivoExportado & { archivoId: number })[] = [];
  for (const linea of [...(await lineasDelMes(mes)), null]) {
    const a = await exportarLinea(mes, linea, dir);
    if (linea === null && a.filas === 0) continue; // sin detalle de planta: no hace falta archivo vacío
    const r = await ejecutarSp('retencion.registrar_archivo_mensual', [
      ['actor_id', sql.UniqueIdentifier, actorId],
      ['mes', sql.Date, primerDia(mes)],
      ['tipo', sql.VarChar(12), 'DATOS_5MIN'],
      ['nombre_archivo', sql.NVarChar(200), a.nombre],
      ['huella_sha256', sql.VarBinary(32), a.huella],
      ['tamano_bytes', sql.BigInt, a.tamano],
      ['filas', sql.BigInt, a.filas],
      ['tablas_incluidas', sql.VarChar(200), a.tablas.join(',').slice(0, 200)],
      ['version_formato', sql.VarChar(20), VERSION_FORMATO],
      ['linea', sql.Int, linea],
    ]);
    salida.push({ ...a, archivoId: Number(r.recordset[0]?.archivo_id) });
  }
  return salida;
}

const NOMBRE_TEMPORAL = /^VERTEX_(TEMP|RESTAURA)[A-Za-z0-9_]*$/;

/** Crea la base temporal con las 5 tablas vacías (sin IDENTITY: UNION ALL lo quita) */
async function crearBaseTemporal(nombre: string) {
  if (!NOMBRE_TEMPORAL.test(nombre)) throw new Error('Nombre de base temporal no permitido');
  const existe = await consultar(`SELECT DB_ID(N'${nombre}') AS id`);
  if (existe.recordset[0]?.id != null) throw new Error(`La base ${nombre} ya existe`);
  await consultar(`CREATE DATABASE [${nombre}]`);
  // retencion.comparar_restauracion lee las tablas de los esquemas red y planta de la base temporal
  for (const esq of new Set(TABLAS.map((x) => x.esquema))) {
    await consultar(`EXEC [${nombre}].sys.sp_executesql N'CREATE SCHEMA ${esq}'`);
  }
  for (const t of TABLAS) {
    await consultar(`SELECT TOP (0) * INTO [${nombre}].${t.esquema}.[${t.nombre}] FROM ${t.esquema}.[${t.nombre}] UNION ALL SELECT TOP (0) * FROM ${t.esquema}.[${t.nombre}]`);
  }
}

async function borrarBaseTemporal(nombre: string) {
  if (!NOMBRE_TEMPORAL.test(nombre)) return;
  await consultar(`IF DB_ID(N'${nombre}') IS NOT NULL BEGIN ALTER DATABASE [${nombre}] SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE [${nombre}]; END`);
}

const LOTE_CARGA = 5_000;

/** SHA-256 de un archivo leído en flujo */
async function huellaArchivo(ruta: string): Promise<Buffer> {
  const hash = createHash('sha256');
  for await (const trozo of createReadStream(ruta)) hash.update(trozo as Buffer);
  return hash.digest();
}

/** Verifica la huella y, en flujo, descomprime y reimporta un archivo en la base temporal */
export async function reimportar(base: string, ruta: string, huellaEsperada: Buffer) {
  if (!NOMBRE_TEMPORAL.test(base)) throw new Error('Nombre de base temporal no permitido');
  if (!(await huellaArchivo(ruta)).equals(huellaEsperada)) throw new Error('La huella del archivo no coincide con la registrada');
  const lector = new LectorArchivo();
  let actual: { nombreCompleto: string; columnas: string[]; destino: ColumnaDestino[] } | null = null;
  let lote: Valor[][] = [];
  let filas = 0;
  const cargarLote = async () => {
    if (!actual || lote.length === 0) return;
    await cargaMasiva(armarTabla(actual.nombreCompleto, actual.columnas, actual.destino, lote));
    filas += lote.length;
    lote = [];
  };
  const descomprimido = createGunzip();
  // los errores de lectura o de gzip destruyen `descomprimido` y saltan en el `for await`
  encadenar(createReadStream(ruta), descomprimido, () => {});
  for await (const lineas of partirLineas(descomprimido)) {
    for (const linea of lineas) {
      const e = lector.leerLinea(linea);
      if (e?.tipo === 'fila') {
        lote.push(e.valores);
        if (lote.length === LOTE_CARGA) await cargarLote();
      } else if (e?.tipo === 'tabla') {
        await cargarLote();
        const def = TABLAS.find((x) => x.nombre.toLowerCase() === e.nombre.toLowerCase());
        if (!def) throw new Error(`Tabla desconocida en el archivo: ${e.nombre}`);
        const nombreCompleto = `[${base}].${def.esquema}.[${def.nombre}]`;
        const destino = (await consultar(SQL_COLUMNAS_DESTINO(base), [['obj', sql.NVarChar(300), nombreCompleto]])).recordset as unknown as ColumnaDestino[];
        actual = { nombreCompleto, columnas: e.columnas, destino };
      }
    }
  }
  await cargarLote();
  lector.cerrar();
  return { linea: lector.linea, filas };
}

/**
 * Guion de restauración (decisión 14): verifica la huella de cada copia, reimporta cada
 * archivo en VERTEX_RESTAURA_<aaaamm>_<azar> y compara con retencion.comparar_restauracion.
 * La base temporal se borra siempre al terminar.
 */
export async function restaurarYComparar(mes: string, archivos: { ruta: string; huella: Buffer; copias?: string[] }[]) {
  return conLoginRetencion(() => restaurarYCompararEnSesion(mes, archivos));
}

async function restaurarYCompararEnSesion(mes: string, archivos: { ruta: string; huella: Buffer; copias?: string[] }[]) {
  const base = `VERTEX_RESTAURA_${mes.replace('-', '')}_${randomBytes(3).toString('hex')}`;
  let creada = false;
  try {
    await crearBaseTemporal(base);
    creada = true;
    let filas = 0;
    for (const a of archivos) {
      for (const copia of a.copias ?? []) {
        if (!(await huellaArchivo(copia)).equals(a.huella)) throw new Error(`La copia ${copia} no coincide con la huella registrada`);
      }
      filas += (await reimportar(base, a.copias?.[0] ?? a.ruta, a.huella)).filas;
    }
    // Por `consultar` (no ejecutarSp) para que corra en el login de retención, dueño de la base temporal
    const r = await consultar('EXEC retencion.comparar_restauracion @mes = @mes, @base_temporal = @base_temporal', [
      ['mes', sql.Date, primerDia(mes)],
      ['base_temporal', sql.NVarChar(128), base],
    ]);
    const conceptos = [...(r.recordset as Fila[]), ...(await compararTablas(mes, base))];
    const diferencias = conceptos.filter((c) => Number(c.diferencia) !== 0);
    return { base, filas, conceptos: conceptos.length, diferencias };
  } finally {
    if (creada) await borrarBaseTemporal(base);
  }
}

/**
 * Además de las sumas de retencion.comparar_restauracion: por tabla, filas y suma de verificación
 * de TODAS las columnas (BINARY_CHECKSUM) entre el detalle del mes y la base temporal, para que
 * una pérdida en columnas que no entran en esas sumas (valor, temperaturas, extras) no pase.
 */
async function compararTablas(mes: string, base: string): Promise<Fila[]> {
  const salida: Fila[] = [];
  for (const t of TABLAS) {
    const origen = await consultar(
      `SELECT COUNT_BIG(*) AS filas, ISNULL(CHECKSUM_AGG(BINARY_CHECKSUM(*)), 0) AS suma FROM ${t.esquema}.[${t.nombre}] x WHERE x.${t.tiempo} >= @mes AND x.${t.tiempo} < @sig${t.filtro}`,
      parametrosMes(mes),
    );
    const copia = await consultar(`SELECT COUNT_BIG(*) AS filas, ISNULL(CHECKSUM_AGG(BINARY_CHECKSUM(*)), 0) AS suma FROM [${base}].${t.esquema}.[${t.nombre}]`);
    const o = origen.recordset[0] ?? {};
    const c = copia.recordset[0] ?? {};
    const difFilas = Number(c.filas ?? 0) - Number(o.filas ?? 0);
    salida.push({ concepto: 'TABLA_FILAS', clave: t.nombre, esperado: Number(o.filas ?? 0), obtenido: Number(c.filas ?? 0), diferencia: difFilas });
    salida.push({ concepto: 'TABLA_SUMA', clave: t.nombre, esperado: Number(o.suma ?? 0), obtenido: Number(c.suma ?? 0), diferencia: Number(o.suma ?? 0) === Number(c.suma ?? 0) ? 0 : 1 });
  }
  return salida;
}

export async function archivarMes(actorId: string, mes: string, restauracionOk: boolean, nota: string | null = null) {
  const r = await ejecutarSp('retencion.archivar_cierre_mes', [
    ['actor_id', sql.UniqueIdentifier, actorId],
    ['mes', sql.Date, primerDia(mes)],
    ['restauracion_ok', sql.Bit, restauracionOk],
    ['nota', sql.NVarChar(300), nota],
  ]);
  return r.recordset[0] ?? null;
}

export async function purgarMes(mes: string) {
  const r = await ejecutarSp('retencion.ejecutar_purga', [
    ['lote_filas', sql.Int, 20000],
    ['forzar', sql.Bit, true],
    ['mes', sql.Date, primerDia(mes)],
  ]);
  return r.recordset[0] ?? null;
}
