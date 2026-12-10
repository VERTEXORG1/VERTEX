import sql from 'mssql';
import { errorDeBase } from '../equipos/equipos.service';

/* Pestaña Red y nodos del C3: solo SELECT, todo parametrizado. */

export interface FilaNodo { nodo_num: number; nombre: string | null; tipo: string | null; linea: number | null; caja: string | null; posicion: number | null }
export interface FilaAsignacion { nodo_num: number; desde: Date; hasta: Date | null }
export interface FilaAgregado {
  nodo_num: number; recibidas: number; rssi_prom: number | null; rssi_min: number | null; bajo: number | null;
  reconexiones: number | null; reinicios: number | null; recibidas_hoy: number;
}
export interface FilaUltima { nodo_num: number; instante: Date; rssi_prom_dbm: number | null; cola: number | null }
export interface FilaBssid { nodo_num: number; bssid: string; n: number }
export interface FilaAp { ap_id: number; nombre: string; bssid: string | null; lado: string | null }
export interface FilaReceptor { nodo: string; lugar: string | null; baliza: string | null }
export interface FilaInterrupcion { clase: string; inicio: Date; fin: Date | null; duracion_min: number | null; linea: number | null; nodos_afectados: number | null }

const SQL_NODOS = `
SELECT n.nodo_num, n.nombre, n.tipo, ln.numero AS linea, cj.codigo AS caja, cj.posicion
FROM dbo.Nodos n
OUTER APPLY (SELECT TOP 1 a.caja_id FROM dbo.AsignacionNodoCaja a
             WHERE a.nodo_id = n.nodo_id AND a.desde < @hasta AND (a.hasta IS NULL OR a.hasta >= @hasta)
             ORDER BY a.desde DESC) v
LEFT JOIN dbo.CajasInversores cj ON cj.caja_id = v.caja_id
LEFT JOIN dbo.Lineas ln ON ln.linea_id = cj.linea_id
WHERE v.caja_id IS NOT NULL OR n.tipo = 'RECEPTOR_BANCO'`;

const SQL_ASIGNACIONES = `
SELECT n.nodo_num, a.desde, a.hasta
FROM dbo.AsignacionNodoCaja a JOIN dbo.Nodos n ON n.nodo_id = a.nodo_id
WHERE a.desde < @hasta AND (a.hasta IS NULL OR a.hasta > @desde)`;

const SQL_AGREGADOS = `
SELECT l.nodo_num, COUNT(*) AS recibidas, AVG(CAST(l.rssi_prom_dbm AS float)) AS rssi_prom, MIN(l.rssi_min_dbm) AS rssi_min,
       SUM(CASE WHEN l.rssi_prom_dbm < @debil THEN 1 ELSE 0 END) AS bajo,
       SUM(CAST(l.reconexiones AS int)) AS reconexiones,
       SUM(CASE WHEN l.causa_reinicio IS NOT NULL THEN 1 ELSE 0 END) AS reinicios,
       SUM(CASE WHEN l.instante >= @hoy THEN 1 ELSE 0 END) AS recibidas_hoy
FROM dbo.LecturasNodo5min l
WHERE l.instante >= @desde AND l.instante < @hasta
GROUP BY l.nodo_num`;

const SQL_ULTIMAS = `
SELECT x.nodo_num, x.instante, x.rssi_prom_dbm, x.cola
FROM (SELECT l.nodo_num, l.instante, l.rssi_prom_dbm, l.cola,
             ROW_NUMBER() OVER (PARTITION BY l.nodo_num ORDER BY l.instante DESC) AS rn
      FROM dbo.LecturasNodo5min l WHERE l.instante >= @desde AND l.instante < @hasta) x
WHERE x.rn = 1`;

const SQL_BSSID = `
SELECT l.nodo_num, CONVERT(varchar(12), l.bssid, 2) AS bssid, COUNT(*) AS n
FROM dbo.LecturasNodo5min l
WHERE l.instante >= @desde AND l.instante < @hasta AND l.bssid IS NOT NULL
GROUP BY l.nodo_num, l.bssid`;

const SQL_APS = `
SELECT p.ap_id, p.nombre, p.bssid, v.nombre AS lado
FROM dbo.PuntosAcceso p LEFT JOIN dbo.CatalogosValores v ON v.valor_id = p.lado_valor_id
WHERE p.activo = 1 ORDER BY p.ap_id`;

const SQL_RECEPTORES = `
SELECT COALESCE(n.nombre, 'ND-' + CAST(n.nodo_num AS varchar(10))) AS nodo, lu.nombre AS lugar,
       (SELECT TOP 1 b.mac FROM dbo.Balizas b WHERE b.es_referencia = 1 AND b.lugar_id = n.lugar_id ORDER BY b.baliza_id) AS baliza
FROM dbo.Nodos n LEFT JOIN dbo.Lugares lu ON lu.lugar_id = n.lugar_id
WHERE n.tipo = 'RECEPTOR_BANCO' ORDER BY n.nodo_num`;

const SQL_INTERRUPCIONES = `
SELECT i.clase, i.inicio, i.fin, i.duracion_min, ln.numero AS linea, i.nodos_afectados
FROM dbo.InterrupcionesEnergiaRed i LEFT JOIN dbo.Lineas ln ON ln.linea_id = i.linea_id
WHERE i.inicio >= @desde AND i.inicio < @hasta ORDER BY i.inicio`;

const SQL_ULTIMA_LECTURA = `SELECT MAX(instante) AS instante FROM dbo.LecturasNodo5min`;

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
export const leerReceptores = () => consulta<FilaReceptor>(SQL_RECEPTORES);
export const leerInterrupciones = (desde: Date, hasta: Date) => consulta<FilaInterrupcion>(SQL_INTERRUPCIONES, { desde, hasta });
export async function leerUltimaLectura(): Promise<Date | null> {
  return (await consulta<{ instante: Date | null }>(SQL_ULTIMA_LECTURA))[0]?.instante ?? null;
}
