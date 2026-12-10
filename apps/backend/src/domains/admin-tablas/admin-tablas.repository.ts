import sql from 'mssql';
import { ejecutarConsulta, ejecutarSp, traducir } from '../admin-planta/admin-planta.db';

/*
 * Lectura de tablas de la lista blanca. El nombre de tabla llega ya validado contra la lista blanca (servicio) y
 * se pasa SIEMPRE como parámetro; el SELECT dinámico se arma dentro de T-SQL con QUOTENAME sobre nombres leídos de
 * INFORMATION_SCHEMA, con las columnas sensibles excluidas del propio SELECT.
 */

type Fila = Record<string, unknown>;

/** Patrones de columnas que nunca se leen (se comparan sin distinguir mayúsculas) */
export const PATRONES_SENSIBLES = ['hash', 'password', 'contrasena', 'token', 'secret', 'salt'] as const;

const FILTRO_SENSIBLE = PATRONES_SENSIBLES.map((p) => `c.COLUMN_NAME NOT LIKE '%${p}%' COLLATE Latin1_General_CI_AI`).join(' AND ');

/** Conteo aproximado (sys.partitions, index_id 0/1) de todas las tablas de dbo */
export const leerConteos = (): Promise<Fila[]> =>
  ejecutarConsulta(`
    SELECT t.name AS tabla, SUM(p.rows) AS filas
    FROM sys.tables t
    JOIN sys.partitions p ON p.object_id = t.object_id AND p.index_id IN (0, 1)
    WHERE t.schema_id = SCHEMA_ID('dbo')
    GROUP BY t.name`);

/** Columnas de INFORMATION_SCHEMA en su orden, con marca de clave primaria */
export async function leerColumnas(tabla: string): Promise<Fila[]> {
  try {
    const r = await new sql.Request().input('tabla', sql.NVarChar(128), tabla).query(`
      SELECT c.COLUMN_NAME AS nombre, c.DATA_TYPE AS tipo,
             CAST(CASE WHEN c.IS_NULLABLE = 'YES' THEN 1 ELSE 0 END AS BIT) AS nula,
             CAST(CASE WHEN EXISTS (SELECT 1 FROM INFORMATION_SCHEMA.KEY_COLUMN_USAGE k
                                    JOIN INFORMATION_SCHEMA.TABLE_CONSTRAINTS tc
                                      ON tc.CONSTRAINT_NAME = k.CONSTRAINT_NAME AND tc.TABLE_SCHEMA = k.TABLE_SCHEMA
                                    WHERE tc.CONSTRAINT_TYPE = 'PRIMARY KEY' AND k.TABLE_SCHEMA = c.TABLE_SCHEMA
                                      AND k.TABLE_NAME = c.TABLE_NAME AND k.COLUMN_NAME = c.COLUMN_NAME)
                       THEN 1 ELSE 0 END AS BIT) AS es_clave
      FROM INFORMATION_SCHEMA.COLUMNS c
      WHERE c.TABLE_SCHEMA = 'dbo' AND c.TABLE_NAME = @tabla
      ORDER BY c.ORDINAL_POSITION`);
    return (r.recordset ?? []) as Fila[];
  } catch (err) {
    throw traducir(err);
  }
}

/** SELECT dinámico: TOP (@limite), columnas no sensibles, orden por clave primaria DESC (o 1.ª columna) */
export const SQL_FILAS = `
DECLARE @cols nvarchar(max), @orden nvarchar(max), @q nvarchar(max);
SELECT @cols = STRING_AGG(CAST(QUOTENAME(c.COLUMN_NAME) AS nvarchar(max)), N',') WITHIN GROUP (ORDER BY c.ORDINAL_POSITION)
FROM INFORMATION_SCHEMA.COLUMNS c
WHERE c.TABLE_SCHEMA = 'dbo' AND c.TABLE_NAME = @tabla AND ${FILTRO_SENSIBLE};
SELECT @orden = STRING_AGG(CAST(QUOTENAME(k.COLUMN_NAME) + N' DESC' AS nvarchar(max)), N',') WITHIN GROUP (ORDER BY k.ORDINAL_POSITION)
FROM INFORMATION_SCHEMA.KEY_COLUMN_USAGE k
JOIN INFORMATION_SCHEMA.TABLE_CONSTRAINTS tc ON tc.CONSTRAINT_NAME = k.CONSTRAINT_NAME AND tc.TABLE_SCHEMA = k.TABLE_SCHEMA
JOIN INFORMATION_SCHEMA.COLUMNS c ON c.TABLE_SCHEMA = k.TABLE_SCHEMA AND c.TABLE_NAME = k.TABLE_NAME AND c.COLUMN_NAME = k.COLUMN_NAME
WHERE tc.CONSTRAINT_TYPE = 'PRIMARY KEY' AND k.TABLE_SCHEMA = 'dbo' AND k.TABLE_NAME = @tabla AND ${FILTRO_SENSIBLE};
IF @orden IS NULL
  SELECT @orden = QUOTENAME(c.COLUMN_NAME) FROM INFORMATION_SCHEMA.COLUMNS c
  WHERE c.TABLE_SCHEMA = 'dbo' AND c.TABLE_NAME = @tabla AND c.ORDINAL_POSITION = (
    SELECT MIN(c2.ORDINAL_POSITION) FROM INFORMATION_SCHEMA.COLUMNS c2 WHERE c2.TABLE_SCHEMA = 'dbo' AND c2.TABLE_NAME = @tabla);
IF @cols IS NULL RETURN;
SET @q = N'SELECT TOP (' + CAST(@limite AS nvarchar(10)) + N') ' + @cols + N' FROM dbo.' + QUOTENAME(@tabla) + N' ORDER BY ' + @orden;
EXEC sys.sp_executesql @q;`;

/** Filas en arreglos (en el orden de las columnas no sensibles) */
export async function leerFilas(tabla: string, limite: number): Promise<unknown[][]> {
  try {
    const req = new sql.Request();
    (req as unknown as { arrayRowMode: boolean }).arrayRowMode = true;
    req.input('tabla', sql.NVarChar(128), tabla).input('limite', sql.Int, limite);
    const r = await req.query(SQL_FILAS);
    return (r.recordset ?? []) as unknown as unknown[][];
  } catch (err) {
    throw traducir(err);
  }
}

/** ParametrosHistorial con el username de quien cambió; por defecto solo vigentes */
export async function leerParametros(ambito: string | null, ambitoId: string | null, todos: boolean): Promise<Fila[]> {
  try {
    const r = await new sql.Request()
      .input('ambito', sql.VarChar(16), ambito)
      .input('ambito_id', sql.VarChar(40), ambitoId)
      .input('todos', sql.Bit, todos ? 1 : 0).query(`
      SELECT h.param_hist_id, h.clave, h.ambito, h.ambito_id, h.valor, h.vigente_desde, h.vigente_hasta, h.motivo,
             u.username AS cambiado_por
      FROM dbo.ParametrosHistorial h
      LEFT JOIN dbo.Usuarios u ON u.usuario_id = h.cambiado_por
      WHERE (@todos = 1 OR h.vigente_hasta IS NULL)
        AND (@ambito IS NULL OR h.ambito = @ambito)
        AND (@ambito_id IS NULL OR h.ambito_id = @ambito_id)
      ORDER BY h.clave, h.ambito, h.ambito_id, h.vigente_desde DESC`);
    return (r.recordset ?? []) as Fila[];
  } catch (err) {
    throw traducir(err);
  }
}

export async function guardarParametro(
  usuarioId: string,
  p: { clave: string; ambito: string; ambitoId: string | null; valor: string; motivo: string; vigenteDesde: Date | null },
  ip: string | null,
): Promise<void> {
  await ejecutarSp('dbo.sp_vx_parametro_guardar', [
    ['clave', sql.VarChar(80), p.clave],
    ['ambito', sql.VarChar(16), p.ambito],
    ['ambito_id', sql.VarChar(40), p.ambitoId],
    ['valor', sql.NVarChar(500), p.valor],
    ['motivo', sql.NVarChar(300), p.motivo],
    ['usuario_id', sql.UniqueIdentifier, usuarioId],
    ['vigente_desde', sql.DateTime2, p.vigenteDesde],
    ['ip_origen', sql.VarChar(45), ip],
    ['sin_auditoria', sql.Bit, 0],
  ]);
}
