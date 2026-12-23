import { AsyncLocalStorage } from 'node:async_hooks';
import sql from 'mssql';
import { traducir } from '../admin-planta/admin-planta.db';

/*
 * La restauración de prueba crea y borra una base temporal: eso exige un login aparte con
 * permiso CREATE ANY DATABASE (RETENCION_DB_USER / RETENCION_DB_PASSWORD). El usuario normal de la
 * aplicación nunca tiene ese poder. Sin esas variables se usa la conexión global (pruebas).
 */
const contexto = new AsyncLocalStorage<sql.ConnectionPool>();
let poolRetencion: Promise<sql.ConnectionPool> | null = null;

function abrirPoolRetencion(): Promise<sql.ConnectionPool> | null {
  const user = process.env.RETENCION_DB_USER;
  const password = process.env.RETENCION_DB_PASSWORD;
  if (!user || !password) return null;
  if (!poolRetencion) {
    poolRetencion = new sql.ConnectionPool({
      server: process.env.DB_SERVER ?? 'localhost',
      port: Number(process.env.DB_PORT ?? 1433),
      database: process.env.DB_NAME,
      user,
      password,
      requestTimeout: 30 * 60 * 1000,
      pool: { max: 2, min: 0, idleTimeoutMillis: 30_000 },
      options: { encrypt: true, trustServerCertificate: process.env.DB_TRUST_SERVER_CERTIFICATE !== 'false' },
    })
      .connect()
      .catch((err) => {
        poolRetencion = null;
        throw err;
      });
  }
  return poolRetencion;
}

/** Ejecuta fn con las consultas de `consultar` en el login de retención (si está configurado) */
export async function conLoginRetencion<T>(fn: () => Promise<T>): Promise<T> {
  const p = abrirPoolRetencion();
  if (!p) return fn();
  const pool = await p;
  return contexto.run(pool, fn);
}

/** Consulta T-SQL con parámetros (solo la usa retencion: exportar y reimportar). Las pruebas la sustituyen. */
export async function consultar(texto: string, parametros: [string, sql.ISqlType | (() => sql.ISqlType), unknown][] = []) {
  try {
    const pool = contexto.getStore();
    const req = pool ? pool.request() : new sql.Request();
    for (const [n, t, v] of parametros) req.input(n, t, v);
    const r = await req.query(texto);
    return { recordset: (r.recordset ?? []) as Record<string, unknown>[], columnas: Object.keys(r.recordset?.columns ?? {}) };
  } catch (err) {
    throw traducir(err);
  }
}

/** Carga masiva (bulk) en el mismo pool que `consultar`; la tabla ya existe (table.create = false) */
export async function cargaMasiva(tabla: sql.Table) {
  try {
    const pool = contexto.getStore();
    const req = pool ? pool.request() : new sql.Request();
    await req.bulk(tabla);
  } catch (err) {
    throw traducir(err);
  }
}
