import sql from 'mssql';
import { errorDeBase } from '../equipos/equipos.service';

/*
 * Arbol unico de lectura (boceto C3): solo SELECT, sin parametros de usuario.
 * Tres consultas pequenas; cada CERO/nodo usa TOP 1 sobre indices existentes
 * (v2.LecturasNodo5min por caja_num + recibido_en; v2.SesionesMarcha por equipo_num).
 */

export interface FilaLinea {
  numero: number;
  nombre: string | null;
}
export interface FilaTramo {
  linea: number;
  numero: number;
  activo: boolean;
  caja_codigo: string | null;
  nodo_mac: string | null;
  /** Código del equipo (MT-xxx) que es el motor del tramo */
  equipo_codigo?: string | null;
}
export interface FilaCero {
  codigo: string;
  /** Motores del tipo de equipo: 1 = CERO_SIMPLE, 2 = CERO_DOBLE */
  motores: number | null;
  lugar: string | null;
  caja_codigo: string | null;
  nodo_mac: string | null;
  estado: string | null;
  lote_codigo: string | null;
  lote_producto: string | null;
  rssi: number | null;
  rssi_ts: Date | null;
}

const SQL_LINEAS = `SELECT numero, nombre FROM v2.Sistemas WHERE tipo = 'transporte' AND numero BETWEEN 1 AND 6 ORDER BY numero`;

// Un motor de tramo de correa (equipo MT-xxx) cuelga de un inversor de una caja; la caja lleva su ESP32 (Cajas.mac).
// La vista se lee UNA vez (#v) y sin `conectado_desde`, que recorre todo el historial de cada equipo (~1,5 s). Esa fecha solo sirve para
// desempatar si un tramo tuviera mas de un motor conectado: se calcula unicamente en ese caso.
const SQL_TRAMOS = `
SET NOCOUNT ON;
SELECT x.tramo_id, x.equipo_num, x.caja_num, x.caja_codigo, CAST(NULL AS DATETIME2(3)) AS conectado_desde INTO #v
FROM dbo.vw_NodoEquiposVigente_v2 x WHERE x.tipo_equipo = 'MOTOR_TRAMO_CORREA';
IF EXISTS (SELECT 1 FROM #v WHERE tramo_id IS NOT NULL GROUP BY tramo_id HAVING COUNT(*) > 1)
  UPDATE v SET conectado_desde = c.conectado_desde
  FROM #v v CROSS APPLY dbo.fn_vx_conexion_en_equipo_v2(CAST(SYSUTCDATETIME() AS DATETIME2(3)), v.equipo_num) c
  WHERE v.tramo_id IN (SELECT tramo_id FROM #v GROUP BY tramo_id HAVING COUNT(*) > 1);
SELECT l.numero AS linea, t.orden AS numero, t.activo,
       v.caja_codigo, cj.mac AS nodo_mac, eq.codigo AS equipo_codigo
FROM v2.Tramos t
JOIN v2.Sistemas l ON l.sistema_id = t.sistema_id AND l.tipo = 'transporte'
OUTER APPLY (SELECT TOP 1 x.caja_num, x.caja_codigo, x.equipo_num
             FROM #v x
             WHERE x.tramo_id = t.tramo_id
             ORDER BY x.conectado_desde DESC) v
LEFT JOIN v2.Cajas cj ON cj.caja_num = v.caja_num
LEFT JOIN v2.Equipos eq ON eq.equipo_num = v.equipo_num
WHERE l.numero BETWEEN 1 AND 6 AND t.orden BETWEEN 1 AND 20
ORDER BY l.numero, t.orden`;

// estado: sesion de marcha abierta = MARCHA; con sesiones pero ninguna abierta = PARO; sin sesiones = NULL.
// lote: lote EN_PROCESO de la linea del CERO (ubicacion LINEA_n). CERO = TiposEquipo.grupo 'CERO'.
// Lugar y caja vigentes ahora (vistas) o, con periodo pasado, los de ese instante (@en; misma regla de vw_EquipoLugarVigente_v2).
const LUGAR_HOY = 'LEFT JOIN dbo.vw_EquipoLugarVigente_v2 lv ON lv.equipo_num = e.equipo_num';
const LUGAR_EN = `
OUTER APPLY (SELECT TOP 1 cj2.sistema_id
             FROM v2.MovimientosEquipo mv
             JOIN v2.Inversores iv ON iv.inversor_num = mv.inversor_num
             JOIN v2.Cajas cj2 ON cj2.caja_num = iv.caja_num
             WHERE mv.equipo_num = e.equipo_num AND mv.desde <= @en AND (mv.hasta IS NULL OR mv.hasta > @en)
             ORDER BY mv.desde DESC, mv.inversor_num) tm
OUTER APPLY (SELECT TOP 1 mv.ubicacion_id
             FROM v2.MovimientosEquipo mv
             WHERE mv.equipo_num = e.equipo_num AND mv.ubicacion_id IS NOT NULL AND mv.fuente IN ('MANUAL', 'BALIZA')
               AND mv.desde <= @en AND (mv.hasta IS NULL OR mv.hasta > @en)
             ORDER BY mv.desde DESC) ub
OUTER APPLY (SELECT u.codigo AS ubicacion_codigo FROM v2.Ubicaciones u WHERE u.ubicacion_id = COALESCE(
    (SELECT TOP 1 x.ubicacion_id FROM v2.Ubicaciones x
     WHERE x.sistema_id = tm.sistema_id AND x.activa = 1
     ORDER BY CASE WHEN x.tipo = 'LINEA' THEN 0 ELSE 1 END, x.ubicacion_id),
    ub.ubicacion_id,
    (SELECT TOP 1 d.ubicacion_id FROM v2.Ubicaciones d WHERE d.tipo = 'DISPONIBLES' AND d.activa = 1 ORDER BY d.ubicacion_id))) lv`;
// Igual que en los tramos: las conexiones se leen una sola vez (#nv, una fila por equipo) y cada CERO busca la suya ahí.
const sqlCeros = (pasado: boolean) => `
SET NOCOUNT ON;
SELECT x.equipo_num, x.caja_num, x.caja_codigo INTO #nv
FROM ${pasado ? 'dbo.fn_vx_conexion_en_v2(@en)' : 'dbo.vw_NodoEquiposVigente_v2'} x WHERE x.es_cero = 1;
SELECT e.codigo, te.motores_esperados AS motores, lv.ubicacion_codigo AS lugar, nv.caja_codigo, cj.mac AS nodo_mac,
       CASE WHEN ses.sesion_id IS NULL THEN NULL
            WHEN ses.fin IS NULL THEN 'MARCHA' ELSE 'PARO' END AS estado,
       lote.codigo AS lote_codigo, lote.producto AS lote_producto,
       r.rssi_prom_dbm AS rssi, r.instante AS rssi_ts
FROM v2.Equipos e
JOIN v2.TiposEquipo te ON te.tipo_equipo_num = e.tipo_equipo_num AND te.grupo = 'CERO'
${pasado ? LUGAR_EN : LUGAR_HOY}
OUTER APPLY (SELECT TOP 1 x.caja_num, x.caja_codigo
             FROM #nv x
             WHERE x.equipo_num = e.equipo_num) nv
LEFT JOIN v2.Cajas cj ON cj.caja_num = nv.caja_num
OUTER APPLY (SELECT TOP 1 s.sesion_id, s.fin
             FROM v2.SesionesMarcha s
             WHERE s.equipo_num = e.equipo_num AND s.estado <> 'DESCARTADA'
             ORDER BY s.inicio DESC) ses
OUTER APPLY (SELECT TOP 1 q.rssi_prom_dbm, q.instante
             FROM v2.LecturasNodo5min q WITH (INDEX (IX_LectNodo5_caja_instante), FORCESEEK)
             WHERE q.caja_num = nv.caja_num AND q.instante <= @datos
             ORDER BY q.instante DESC) r
OUTER APPLY (SELECT TOP 1 pl.codigo, pp.nombre AS producto
             FROM v2.ProduccionLotes pl
             JOIN v2.Sistemas sl ON sl.sistema_id = pl.sistema_id
             LEFT JOIN v2.ProduccionProductos pp ON pp.producto_id = pl.producto_id
             WHERE pl.estado = 'EN_PROCESO' AND lv.ubicacion_codigo = CONCAT('LINEA_', sl.numero)
             ORDER BY pl.inicio_real DESC) lote
WHERE e.activo = 1
ORDER BY e.codigo`;

export interface FilaNodosLinea {
  linea: number;
  nodos: number;
  con_senal: number;
}

/** Ultima lectura de nodos (fin de los datos), sin pasar del fin del periodo elegido. */
const SQL_DATOS_HASTA = `SELECT MAX(instante) AS instante FROM v2.LecturasNodo5min WHERE instante <= @tope`;

/* Lineas cuya fila de calendario vigente en @ref (la de desde mas reciente) no es ACTIVA; sin fila = encendida. */
const SQL_APAGADAS = `
SELECT s.numero AS linea
FROM v2.Sistemas s
CROSS APPLY (SELECT TOP 1 c.estado FROM v2.CalendarioSistemas c
             WHERE c.sistema_id = s.sistema_id AND c.desde <= @ref AND (c.hasta IS NULL OR c.hasta > @ref)
             ORDER BY c.desde DESC) v
WHERE s.tipo = 'transporte' AND s.numero BETWEEN 1 AND 6 AND v.estado <> 'ACTIVA'`;

/* Cajas por linea y las que tienen lectura en los 12 min previos a @ref (busqueda acotada por instante, indice por instante). */
const SQL_NODOS_SENAL = `
SELECT s.numero AS linea, COUNT(*) AS nodos, SUM(CASE WHEN x.caja_num IS NULL THEN 0 ELSE 1 END) AS con_senal
FROM v2.Cajas c
JOIN v2.Sistemas s ON s.sistema_id = c.sistema_id AND s.tipo = 'transporte'
LEFT JOIN (SELECT DISTINCT q.caja_num FROM v2.LecturasNodo5min q
           WHERE q.instante >= DATEADD(MINUTE, -${12}, @datos) AND q.instante <= @datos) x ON x.caja_num = c.caja_num
WHERE s.numero BETWEEN 1 AND 6
GROUP BY s.numero`;

export async function leerFilas(ahora: Date = new Date(), hasta: Date | null = null) {
  try {
    const consulta = async <T>(texto: string, entradas?: (rq: sql.Request) => void) => {
      const rq = new sql.Request();
      entradas?.(rq);
      return (await rq.query(texto)).recordset as unknown as T[];
    };
    const ult = (await consulta<{ instante: Date | null }>(SQL_DATOS_HASTA, (rq) => rq.input('tope', sql.DateTime2(3), hasta ?? new Date('9999-12-31T00:00:00Z'))))[0]?.instante ?? null;
    const ref = ult && ult.getTime() < ahora.getTime() ? ult : ahora;
    const pasado = hasta !== null && hasta.getTime() < ahora.getTime(); // D-09: la ubicacion es la del cierre del periodo
    const [lineas, tramos, ceros, apagadas, nodos] = await Promise.all([
      consulta<FilaLinea>(SQL_LINEAS),
      consulta<FilaTramo>(SQL_TRAMOS),
      consulta<FilaCero>(sqlCeros(pasado), (rq) => {
        rq.input('datos', sql.DateTime2(3), ult ?? new Date(0));
        if (pasado) rq.input('en', sql.DateTime2(3), hasta);
      }),
      consulta<{ linea: number }>(SQL_APAGADAS, (rq) => rq.input('ref', sql.DateTime2(3), ref)),
      consulta<FilaNodosLinea>(SQL_NODOS_SENAL, (rq) => rq.input('datos', sql.DateTime2(3), ult ?? new Date(0))),
    ]);
    return { lineas, tramos, ceros, datosHasta: ult, apagadas: apagadas.map((a) => Number(a.linea)), nodos };
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}
