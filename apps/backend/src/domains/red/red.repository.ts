import sql from 'mssql';
import { SQL_PARTIR_VENTANAS, sqlDiasCalculados } from '../../shared/resumenDiario';
import { errorDeBase } from '../equipos/equipos.service';

/* Pestaña Red y nodos de la vista: solo SELECT (esquema v2), todo parametrizado. */

export interface FilaNodo { caja_num: number; nombre: string | null; tipo: string | null; linea: number | null; caja: string | null; posicion: number | null }
export interface FilaAsignacion { caja_num: number; desde: Date; hasta: Date | null }
export interface FilaAgregado {
  caja_num: number; recibidas: number; rssi_prom: number | null; rssi_min: number | null; bajo: number | null;
  reconexiones: number | null; reinicios: number | null; recibidas_hoy: number;
}
export interface FilaUltima { caja_num: number; instante: Date; rssi_prom_dbm: number | null; cola: number | null }
export interface FilaBssid { caja_num: number; bssid: string; n: number }
export interface FilaAp { ap_id: number; nombre: string; bssid: string | null; lado: string | null }
export interface FilaReceptor { nodo: string; lugar: string | null; baliza: string | null }
export interface FilaInterrupcion { clase: string; inicio: Date; fin: Date | null; duracion_min: number | null; linea: number | null; cajas_afectadas: number | null }

const SQL_NODOS = `
SELECT c.caja_num, N'NODO ' + c.codigo AS nombre, 'CAJA' AS tipo, s.numero AS linea, c.codigo AS caja, c.posicion
FROM red.Cajas c JOIN planta.Sistemas s ON s.sistema_id = c.sistema_id
WHERE c.instalada_en IS NULL OR c.instalada_en < @hasta`;

/* El nodo ESP32 es la caja: «asignada» desde instalada_en (sin fecha: desde siempre) y sin fecha de baja. */
const SQL_ASIGNACIONES = `
SELECT c.caja_num, COALESCE(c.instalada_en, CAST('2000-01-01' AS datetime2(0))) AS desde, CAST(NULL AS datetime2(0)) AS hasta
FROM red.Cajas c
WHERE COALESCE(c.instalada_en, CAST('2000-01-01' AS datetime2(0))) < @hasta`;

/*
 * Días UTC completos desde planta.ResumenDiarioCaja (V100); bordes, días sin calcular y filas sin las columnas que se piden, de las lecturas.
 * Índices fijados: hay cajas sin lecturas y, sin fijarlos, SQL Server recorría el mes entero por cada caja (5 s por consulta).
 */
const POR_INSTANTE = 'WITH (INDEX (PK_v2_LectNodo5), FORCESEEK)';
const POR_CAJA = 'WITH (INDEX (IX_LectNodo5_caja_instante), FORCESEEK)';
const SQL_PERIODO_CAJAS = `
SELECT 0 AS k, @desde AS a, @hasta AS b INTO #w;
${sqlDiasCalculados('CAST(@desde AS DATE)', 'CAST(@hasta AS DATE)', '#dc', 'planta.ResumenDiarioCaja')}
${SQL_PARTIR_VENTANAS}`;
const DIA_DE_F = `l.instante >= CAST(f.fecha AS DATETIME2(3)) AND l.instante < DATEADD(DAY, 1, CAST(f.fecha AS DATETIME2(3)))`;

const COLUMNAS_AGREGADO = `COUNT(*) AS n, SUM(CAST(l.rssi_prom_dbm AS bigint)) AS suma, COUNT(l.rssi_prom_dbm) AS num, MIN(l.rssi_min_dbm) AS mn,
       SUM(CASE WHEN l.rssi_prom_dbm < @debil THEN 1 ELSE 0 END) AS debiles, SUM(CAST(l.reconexiones AS int)) AS rec,
       SUM(CASE WHEN l.causa_reinicio IS NOT NULL THEN 1 ELSE 0 END) AS rei`;

/* recibidas_hoy (últimas 24 h) sale siempre de las lecturas. */
const SQL_AGREGADOS = `
SET NOCOUNT ON;
${SQL_PERIODO_CAJAS}
SELECT r.fecha, r.caja_num,
       CASE WHEN r.rssi_num IS NOT NULL AND r.reinicios IS NOT NULL AND r.rssi_debiles IS NOT NULL AND r.rssi_umbral = @debil THEN 1 ELSE 0 END AS sirve,
       CAST(r.muestras AS int) AS n, CAST(r.rssi_suma AS bigint) AS suma, r.rssi_num AS num, r.rssi_min AS mn, r.rssi_debiles AS debiles,
       CAST(r.reconexiones AS int) AS rec, r.reinicios AS rei INTO #fr
FROM #vd d JOIN planta.ResumenDiarioCaja r ON r.fecha = d.fecha
WHERE r.muestras > 0
OPTION (RECOMPILE);

SELECT t.caja_num, t.n, t.suma, t.num, t.mn, t.debiles, t.rec, t.rei INTO #p
FROM (SELECT l.caja_num, ${COLUMNAS_AGREGADO}
      FROM #g g INNER LOOP JOIN red.LecturasNodo5Min l ${POR_INSTANTE} ON l.instante >= g.a AND l.instante < g.b
      GROUP BY l.caja_num
      UNION ALL
      SELECT f.caja_num, a.n, a.suma, a.num, a.mn, a.debiles, a.rec, a.rei
      FROM #fr f
      CROSS APPLY (SELECT ${COLUMNAS_AGREGADO}
                   FROM red.LecturasNodo5Min l ${POR_CAJA}
                   WHERE l.caja_num = f.caja_num AND ${DIA_DE_F} HAVING COUNT(*) > 0) a
      WHERE f.sirve = 0
      UNION ALL
      SELECT caja_num, n, suma, num, mn, debiles, rec, rei FROM #fr WHERE sirve = 1) t
OPTION (RECOMPILE);

SELECT l.caja_num, COUNT(*) AS n INTO #h
FROM red.LecturasNodo5Min l ${POR_INSTANTE}
WHERE l.instante >= @hoy AND l.instante >= @desde AND l.instante < @hasta
GROUP BY l.caja_num
OPTION (RECOMPILE);

SELECT t.caja_num, SUM(t.n) AS recibidas, CAST(SUM(t.suma) AS float) / NULLIF(SUM(t.num), 0) AS rssi_prom, MIN(t.mn) AS rssi_min,
       SUM(t.debiles) AS bajo, SUM(t.rec) AS reconexiones, SUM(t.rei) AS reinicios, ISNULL(MAX(h.n), 0) AS recibidas_hoy
FROM #p t LEFT JOIN #h h ON h.caja_num = t.caja_num
GROUP BY t.caja_num
OPTION (RECOMPILE);`;

const SQL_ULTIMAS = `
SELECT c.caja_num, u.instante, u.rssi_prom_dbm, u.cola
FROM red.Cajas c
CROSS APPLY (SELECT TOP 1 l.instante, l.rssi_prom_dbm, l.cola FROM red.LecturasNodo5Min l ${POR_CAJA}
             WHERE l.caja_num = c.caja_num AND l.instante >= @desde AND l.instante < @hasta
             ORDER BY l.instante DESC) u
OPTION (RECOMPILE);`;

/* Del resumen las cajas-día con un solo BSSID (o ninguno); con varios, de las lecturas. */
const COLUMNAS_BSSID = `SELECT l.bssid, COUNT(*) AS n FROM red.LecturasNodo5Min l ${POR_CAJA}`;
const SQL_BSSID = `
SET NOCOUNT ON;
${SQL_PERIODO_CAJAS}
SELECT r.fecha, r.caja_num,
       CASE WHEN r.bssid_distintos = 0 OR (r.bssid_distintos = 1 AND r.bssid IS NOT NULL AND r.bssid_num IS NOT NULL) THEN 1 ELSE 0 END AS sirve,
       r.bssid, r.bssid_num AS n INTO #fr
FROM #vd d JOIN planta.ResumenDiarioCaja r ON r.fecha = d.fecha
WHERE r.muestras > 0
OPTION (RECOMPILE);

SELECT t.caja_num, CONVERT(varchar(12), t.bssid, 2) AS bssid, SUM(t.n) AS n
FROM (SELECT l.caja_num, l.bssid, COUNT(*) AS n
      FROM #g g INNER LOOP JOIN red.LecturasNodo5Min l ${POR_INSTANTE} ON l.instante >= g.a AND l.instante < g.b
      WHERE l.bssid IS NOT NULL
      GROUP BY l.caja_num, l.bssid
      UNION ALL
      SELECT f.caja_num, a.bssid, a.n
      FROM #fr f
      CROSS APPLY (${COLUMNAS_BSSID}
                   WHERE l.caja_num = f.caja_num AND ${DIA_DE_F} AND l.bssid IS NOT NULL GROUP BY l.bssid) a
      WHERE f.sirve = 0
      UNION ALL
      SELECT caja_num, bssid, n FROM #fr WHERE sirve = 1 AND bssid IS NOT NULL) t
GROUP BY t.caja_num, t.bssid
ORDER BY t.caja_num, t.bssid
OPTION (RECOMPILE);`;

const SQL_APS = `
SELECT p.ap_id, p.nombre, p.bssid, p.lado
FROM red.PuntosAcceso p
WHERE p.activo = 1 ORDER BY p.ap_id`;

const SQL_INTERRUPCIONES = `
SELECT i.clase, i.inicio, i.fin, i.duracion_min, s.numero AS linea, i.cajas_afectadas
FROM red.EventosRed i LEFT JOIN planta.Sistemas s ON s.sistema_id = i.sistema_id
WHERE i.tipo = 'ENERGIA' AND i.inicio >= @desde AND i.inicio < @hasta ORDER BY i.inicio`;

export interface FilaCalendarioLinea { linea: number; desde: Date; hasta: Date | null; estado: string }

/* Calendario por linea que toca el periodo; activaPorCalendario (periodo.service) decide si lo cubre entero. */
const SQL_CALENDARIO_LINEAS = `
SELECT s.numero AS linea, c.desde, c.hasta, c.estado
FROM produccion.CalendarioSistemas c JOIN planta.Sistemas s ON s.sistema_id = c.sistema_id AND s.tipo = 'transporte'
WHERE s.numero BETWEEN 1 AND 6 AND c.desde <= @hasta AND (c.hasta IS NULL OR c.hasta > @desde)
ORDER BY s.numero, c.desde`;

const SQL_ULTIMA_LECTURA = `SELECT MAX(instante) AS instante FROM red.LecturasNodo5Min`;

type Entradas = Record<string, Date | number | null>;

async function consulta<T>(texto: string, entradas: Entradas = {}): Promise<T[]> {
  try {
    const rq = new sql.Request();
    for (const [k, v] of Object.entries(entradas)) {
      if (v instanceof Date) rq.input(k, sql.DateTime2(3), v);
      else rq.input(k, sql.Int, v);
    }
    return (await rq.query(texto)).recordset as unknown as T[];
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}

export const leerNodos = (hasta: Date) => consulta<FilaNodo>(SQL_NODOS, { hasta });
export const leerAsignaciones = (desde: Date, hasta: Date) => consulta<FilaAsignacion>(SQL_ASIGNACIONES, { desde, hasta });
export const leerAgregados = (desde: Date, hasta: Date, hoy: Date, debil: number) => consulta<FilaAgregado>(SQL_AGREGADOS, { desde, hasta, hoy, debil });
export const leerUltimas = (desde: Date, hasta: Date) => consulta<FilaUltima>(SQL_ULTIMAS, { desde, hasta });
export const leerBssid = (desde: Date, hasta: Date) => consulta<FilaBssid>(SQL_BSSID, { desde, hasta });
export const leerAps = () => consulta<FilaAp>(SQL_APS);
/* El receptor de banco no se migró a v2 (V050, decisión 1): no hay tabla de nodos distinta de las cajas. */
export const leerReceptores = async (): Promise<FilaReceptor[]> => [];
export const leerInterrupciones = (desde: Date, hasta: Date) => consulta<FilaInterrupcion>(SQL_INTERRUPCIONES, { desde, hasta });
export const leerCalendarioLineas = (desde: Date, hasta: Date) => consulta<FilaCalendarioLinea>(SQL_CALENDARIO_LINEAS, { desde, hasta });
export async function leerUltimaLectura(): Promise<Date | null> {
  return (await consulta<{ instante: Date | null }>(SQL_ULTIMA_LECTURA))[0]?.instante ?? null;
}
