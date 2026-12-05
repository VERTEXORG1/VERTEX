import sql from 'mssql';
import { traducir } from '../admin-planta/admin-planta.db';

/** Consulta T-SQL con parámetros (solo la usa retencion: exportar y reimportar). Las pruebas la sustituyen. */
export async function consultar(texto: string, parametros: [string, sql.ISqlType | (() => sql.ISqlType), unknown][] = []) {
  try {
    const req = new sql.Request();
    for (const [n, t, v] of parametros) req.input(n, t, v);
    const r = await req.query(texto);
    return { recordset: (r.recordset ?? []) as Record<string, unknown>[], columnas: Object.keys(r.recordset?.columns ?? {}) };
  } catch (err) {
    throw traducir(err);
  }
}
