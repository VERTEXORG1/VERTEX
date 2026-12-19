import sql from 'mssql';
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

const SQL_AGREGADOS = `
SELECT l.caja_num, COUNT(*) AS recibidas, AVG(CAST(l.rssi_prom_dbm AS float)) AS rssi_prom, MIN(l.rssi_min_dbm) AS rssi_min,
       SUM(CASE WHEN l.rssi_prom_dbm < @debil THEN 1 ELSE 0 END) AS bajo,
       SUM(CAST(l.reconexiones AS int)) AS reconexiones,
       SUM(CASE WHEN l.causa_reinicio IS NOT NULL THEN 1 ELSE 0 END) AS reinicios,
       SUM(CASE WHEN l.instante >= @hoy THEN 1 ELSE 0 END) AS recibidas_hoy
FROM red.LecturasNodo5Min l
WHERE l.instante >= @desde AND l.instante < @hasta
GROUP BY l.caja_num`;

const SQL_ULTIMAS = `
SELECT x.caja_num, x.instante, x.rssi_prom_dbm, x.cola
FROM (SELECT l.caja_num, l.instante, l.rssi_prom_dbm, l.cola,
             ROW_NUMBER() OVER (PARTITION BY l.caja_num ORDER BY l.instante DESC) AS rn
      FROM red.LecturasNodo5Min l WHERE l.instante >= @desde AND l.instante < @hasta) x
WHERE x.rn = 1`;

const SQL_BSSID = `
SELECT l.caja_num, CONVERT(varchar(12), l.bssid, 2) AS bssid, COUNT(*) AS n
FROM red.LecturasNodo5Min l
WHERE l.instante >= @desde AND l.instante < @hasta AND l.bssid IS NOT NULL
GROUP BY l.caja_num, l.bssid`;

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
