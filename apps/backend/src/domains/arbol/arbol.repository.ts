import sql from 'mssql';
import { errorDeBase } from '../equipos/equipos.service';

/*
 * Arbol unico de lectura (boceto C3): solo SELECT, sin parametros de usuario.
 * Tres consultas pequenas; cada CERO/nodo usa TOP 1 sobre indices existentes
 * (LecturasNodo5min por nodo_num + recibido_en; SesionesMarcha por equipo_num).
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
}
export interface FilaCero {
  codigo: string;
  lugar: string | null;
  caja_codigo: string | null;
  nodo_mac: string | null;
  estado: string | null;
  lote_codigo: string | null;
  lote_producto: string | null;
  rssi: number | null;
  rssi_ts: Date | null;
}

const SQL_LINEAS = `SELECT numero, nombre FROM dbo.Lineas WHERE numero BETWEEN 1 AND 6 ORDER BY numero`;

// Un motor de tramo de correa (equipo MT-xxx) cuelga de una toma de una caja con nodo vigente.
const SQL_TRAMOS = `
SELECT l.numero AS linea, t.orden AS numero, t.activo,
       v.caja_codigo, n.mac AS nodo_mac
FROM dbo.TramosLinea t
JOIN dbo.Lineas l ON l.linea_id = t.linea_id
OUTER APPLY (SELECT TOP 1 x.caja_codigo, x.nodo_id
             FROM dbo.vw_NodoEquiposVigente x
             WHERE x.tramo_id = t.tramo_id AND x.tipo_equipo = 'MOTOR_TRAMO_CORREA'
             ORDER BY x.conectado_desde DESC) v
LEFT JOIN dbo.Nodos n ON n.nodo_id = v.nodo_id
WHERE l.numero BETWEEN 1 AND 6 AND t.orden BETWEEN 1 AND 20
ORDER BY l.numero, t.orden`;

// estado: sesion de marcha abierta = MARCHA; con sesiones pero ninguna abierta = PARO; sin sesiones = NULL.
// lote: lote EN_PROCESO de la linea del CERO (lugar LINEA_n).
const SQL_CEROS = `
SELECT e.codigo, lv.lugar_codigo AS lugar, nv.caja_codigo, n.mac AS nodo_mac,
       CASE WHEN ses.sesion_id IS NULL THEN NULL
            WHEN ses.fin IS NULL THEN 'MARCHA' ELSE 'PARO' END AS estado,
       lote.codigo AS lote_codigo, lote.producto AS lote_producto,
       r.rssi_prom_dbm AS rssi, r.instante AS rssi_ts
FROM dbo.Equipos e
JOIN dbo.TiposEquipo te ON te.tipo_equipo_id = e.tipo_equipo_id AND te.codigo = 'CERO'
LEFT JOIN dbo.vw_EquipoLugarVigente lv ON lv.equipo_id = e.equipo_id
OUTER APPLY (SELECT TOP 1 x.caja_codigo, x.nodo_id
             FROM dbo.vw_NodoEquiposVigente x
             WHERE x.equipo_id = e.equipo_id
             ORDER BY x.conectado_desde DESC) nv
LEFT JOIN dbo.Nodos n ON n.nodo_id = nv.nodo_id
OUTER APPLY (SELECT TOP 1 s.sesion_id, s.fin
             FROM dbo.SesionesMarcha s
             WHERE s.equipo_num = e.equipo_num AND s.estado <> 'DESCARTADA'
             ORDER BY s.inicio DESC) ses
OUTER APPLY (SELECT TOP 1 q.rssi_prom_dbm, q.instante
             FROM dbo.LecturasNodo5min q
             WHERE q.nodo_num = n.nodo_num
             ORDER BY q.recibido_en DESC) r
OUTER APPLY (SELECT TOP 1 pl.codigo, pp.nombre AS producto
             FROM dbo.ProduccionLotes pl
             LEFT JOIN dbo.ProduccionProductos pp ON pp.producto_id = pl.producto_id
             WHERE pl.estado = 'EN_PROCESO' AND lv.lugar_codigo = CONCAT('LINEA_', pl.linea)
             ORDER BY pl.inicio_real DESC) lote
WHERE e.activo = 1
ORDER BY e.codigo`;

export async function leerFilas() {
  try {
    const consulta = async <T>(texto: string) => (await new sql.Request().query(texto)).recordset as unknown as T[];
    const [lineas, tramos, ceros] = await Promise.all([
      consulta<FilaLinea>(SQL_LINEAS),
      consulta<FilaTramo>(SQL_TRAMOS),
      consulta<FilaCero>(SQL_CEROS),
    ]);
    return { lineas, tramos, ceros };
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}
