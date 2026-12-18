import { randomBytes } from 'node:crypto';
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { join } from 'node:path';
import sql from 'mssql';
import { ejecutarSp } from '../admin-planta/admin-planta.db';
import { comprimir, descomprimir, huella, leer, serializar, VERSION_FORMATO } from './archivo-formato';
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

export const DESTINOS = ['DRIVE', 'CORREO_1', 'CORREO_2', 'USB'] as const;
export type Destino = (typeof DESTINOS)[number];

/** Tablas de detalle de 5 min: columna de tiempo y, si va por línea, cómo se llega a la toma */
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

/** Líneas con lecturas del inversor en el mes (null = tomas sin línea, van al archivo de planta) */
export async function lineasDelMes(mes: string): Promise<number[]> {
  const r = await consultar(
    `SELECT DISTINCT l.numero AS linea FROM (
       SELECT DISTINCT inversor_num FROM red.LecturasInversor5Min WHERE instante >= @mes AND instante < @sig) x
     ${UNION_LINEA} WHERE l.numero IS NOT NULL ORDER BY l.numero`,
    parametrosMes(mes),
  );
  return r.recordset.map((f) => Number(f.linea));
}

async function filasTabla(mes: string, tabla: (typeof TABLAS)[number], linea: number | null) {
  const where = `x.${tabla.tiempo} >= @mes AND x.${tabla.tiempo} < @sig${tabla.filtro}`;
  const texto = tabla.porLinea
    ? `SELECT x.* FROM ${tabla.esquema}.${tabla.nombre} x ${UNION_LINEA} WHERE ${where} AND ${linea === null ? 'l.numero IS NULL' : 'l.numero = @linea'} ORDER BY x.${tabla.tiempo}`
    : `SELECT x.* FROM ${tabla.esquema}.${tabla.nombre} x WHERE ${where} ORDER BY x.${tabla.tiempo}`;
  const params = parametrosMes(mes);
  if (linea !== null) params.push(['linea', sql.Int, linea]);
  return consultar(texto, params);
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

/** Arma y guarda en disco el archivo de una línea (o de planta con null) */
export async function exportarLinea(mes: string, linea: number | null, dir: string): Promise<ArchivoExportado> {
  const tablas = [];
  for (const t of TABLAS) {
    if (linea !== null && !t.porLinea) continue;
    const r = await filasTabla(mes, t, linea);
    tablas.push({ nombre: t.nombre, columnas: r.columnas, filas: r.recordset });
  }
  const datos = comprimir(serializar(`${mes}-01`, linea, tablas));
  const nombre = `VERTEX_${mes.replace('-', '')}_${linea === null ? 'planta' : `L${linea}`}_${VERSION_FORMATO}.csv.gz`;
  const filas = tablas.reduce((s, t) => s + t.filas.length, 0);
  const ruta = join(dir, nombre);
  // sin detalle de planta no se escribe archivo (no quedaría registrado)
  if (linea !== null || filas > 0) {
    await mkdir(dir, { recursive: true });
    await writeFile(ruta, datos);
  }
  return {
    linea,
    nombre,
    ruta,
    huella: huella(datos),
    tamano: datos.length,
    filas,
    tablas: tablas.filter((t) => t.filas.length > 0).map((t) => t.nombre),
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

/**
 * Copias simuladas (solo VERTEX_PRUEBA; el procedimiento lo exige): se copia el archivo a
 * <dir>/copias/<DESTINO>/, se vuelve a leer y se registra si su huella coincide.
 * Las copias reales (Drive, correos, USB) se conectan en S11.
 */
export async function copiarSimulado(actorId: string, archivo: { archivoId: number; nombre: string; ruta: string; huella: Buffer }, dir: string, destinos: readonly Destino[] = DESTINOS) {
  const datos = await readFile(archivo.ruta);
  const resultado: { destino: Destino; ruta: string; huellaOk: boolean }[] = [];
  for (const destino of destinos) {
    const carpeta = join(dir, 'copias', destino);
    await mkdir(carpeta, { recursive: true });
    const ruta = join(carpeta, archivo.nombre);
    await writeFile(ruta, datos);
    const huellaOk = huella(await readFile(ruta)).equals(archivo.huella);
    await ejecutarSp('retencion.registrar_copia_archivo', [
      ['actor_id', sql.UniqueIdentifier, actorId],
      ['archivo_id', sql.Int, archivo.archivoId],
      ['destino', sql.VarChar(8), destino],
      ['huella_ok', sql.Bit, huellaOk],
      ['simulada', sql.Bit, true],
    ]);
    resultado.push({ destino, ruta, huellaOk });
  }
  return resultado;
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

const LOTE_CARGA = 50_000;

/** Descomprime, verifica la huella y reimporta un archivo en la base temporal */
export async function reimportar(base: string, datos: Buffer, huellaEsperada: Buffer) {
  if (!NOMBRE_TEMPORAL.test(base)) throw new Error('Nombre de base temporal no permitido');
  if (!huella(datos).equals(huellaEsperada)) throw new Error('La huella del archivo no coincide con la registrada');
  const contenido = leer(descomprimir(datos));
  let filas = 0;
  for (const t of contenido.tablas) {
    const def = TABLAS.find((x) => x.nombre.toLowerCase() === t.nombre.toLowerCase());
    if (!def) throw new Error(`Tabla desconocida en el archivo: ${t.nombre}`);
    const nombreCompleto = `[${base}].${def.esquema}.[${def.nombre}]`;
    const destino = (await consultar(SQL_COLUMNAS_DESTINO(base), [['obj', sql.NVarChar(300), nombreCompleto]])).recordset as unknown as ColumnaDestino[];
    for (let i = 0; i < t.filas.length; i += LOTE_CARGA) {
      await cargaMasiva(armarTabla(nombreCompleto, t.columnas, destino, t.filas.slice(i, i + LOTE_CARGA)));
    }
    filas += t.filas.length;
  }
  return { linea: contenido.linea, filas };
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
        if (!huella(await readFile(copia)).equals(a.huella)) throw new Error(`La copia ${copia} no coincide con la huella registrada`);
      }
      filas += (await reimportar(base, await readFile(a.copias?.[0] ?? a.ruta), a.huella)).filas;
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

/** El cierre con copias simuladas solo corre en VERTEX_PRUEBA (las copias reales llegan en S11) */
async function exigirBasePrueba() {
  const r = await consultar('SELECT DB_NAME() AS base');
  const nombre = r.recordset[0]?.base;
  if (nombre !== 'VERTEX_PRUEBA') throw new Error(`El cierre con copias simuladas solo corre en VERTEX_PRUEBA (conectado a ${String(nombre)})`);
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

/**
 * Cierre completo de un mes ya COMPILADO: exportar → copias (simuladas) → restaurar y
 * comparar → archivar → purgar. Si la restauración tiene diferencias se detiene antes de
 * archivar (el mes sigue COMPILADO y su detalle intacto).
 */
export async function cerrarMes(actorId: string, mes: string, dir: string, opciones: { purgar?: boolean } = {}) {
  await exigirBasePrueba();
  const archivos = await exportarMes(actorId, mes, dir);
  if (archivos.length === 0) throw new Error(`El mes ${mes} no tiene detalle de 5 min para archivar`);
  const copias: { archivo: string; copias: Awaited<ReturnType<typeof copiarSimulado>> }[] = [];
  for (const a of archivos) copias.push({ archivo: a.nombre, copias: await copiarSimulado(actorId, a, dir) });
  const restauracion = await restaurarYComparar(
    mes,
    archivos.map((a, i) => ({ ruta: a.ruta, huella: a.huella, copias: copias[i].copias.map((c) => c.ruta) })),
  );
  const resumen = {
    mes,
    archivos: archivos.map((a) => ({ nombre: a.nombre, linea: a.linea, filas: a.filas, bytes: a.tamano, huella: a.huella.toString('hex') })),
    restauracion: { filas: restauracion.filas, conceptos: restauracion.conceptos, diferencias: restauracion.diferencias },
    archivado: null as Fila | null,
    purga: null as Fila | null,
  };
  if (restauracion.diferencias.length > 0) return resumen;
  resumen.archivado = await archivarMes(actorId, mes, true, `Cierre ${mes}: ${archivos.length} archivos, restauración con diferencia 0`);
  if (opciones.purgar !== false) resumen.purga = await purgarMes(mes);
  return resumen;
}
