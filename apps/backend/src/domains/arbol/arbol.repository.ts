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

const SQL_LINEAS = `SELECT numero, nombre FROM v2.Sistemas WHERE tipo = 'transporte' AND numero BETWEEN 1 AND 6 ORDER BY numero`;

// Un motor de tramo de correa (equipo MT-xxx) cuelga de un inversor de una caja; la caja lleva su ESP32 (Cajas.mac).
const SQL_TRAMOS = `
SELECT l.numero AS linea, t.orden AS numero, t.activo,
       v.caja_codigo, cj.mac AS nodo_mac
FROM v2.Tramos t
JOIN v2.Sistemas l ON l.sistema_id = t.sistema_id AND l.tipo = 'transporte'
OUTER APPLY (SELECT TOP 1 x.caja_num, x.caja_codigo
             FROM dbo.vw_NodoEquiposVigente_v2 x
             WHERE x.tramo_id = t.tramo_id AND x.tipo_equipo = 'MOTOR_TRAMO_CORREA'
             ORDER BY x.conectado_desde DESC) v
LEFT JOIN v2.Cajas cj ON cj.caja_num = v.caja_num
WHERE l.numero BETWEEN 1 AND 6 AND t.orden BETWEEN 1 AND 20
ORDER BY l.numero, t.orden`;

// estado: sesion de marcha abierta = MARCHA; con sesiones pero ninguna abierta = PARO; sin sesiones = NULL.
// lote: lote EN_PROCESO de la linea del CERO (ubicacion LINEA_n). CERO = TiposEquipo.grupo 'CERO'.
const SQL_CEROS = `
SELECT e.codigo, lv.ubicacion_codigo AS lugar, nv.caja_codigo, cj.mac AS nodo_mac,
       CASE WHEN ses.sesion_id IS NULL THEN NULL
            WHEN ses.fin IS NULL THEN 'MARCHA' ELSE 'PARO' END AS estado,
       lote.codigo AS lote_codigo, lote.producto AS lote_producto,
       r.rssi_prom_dbm AS rssi, r.instante AS rssi_ts
FROM v2.Equipos e
JOIN v2.TiposEquipo te ON te.tipo_equipo_num = e.tipo_equipo_num AND te.grupo = 'CERO'
LEFT JOIN dbo.vw_EquipoLugarVigente_v2 lv ON lv.equipo_num = e.equipo_num
OUTER APPLY (SELECT TOP 1 x.caja_num, x.caja_codigo
             FROM dbo.vw_NodoEquiposVigente_v2 x
             WHERE x.equipo_num = e.equipo_num
             ORDER BY x.conectado_desde DESC) nv
LEFT JOIN v2.Cajas cj ON cj.caja_num = nv.caja_num
OUTER APPLY (SELECT TOP 1 s.sesion_id, s.fin
             FROM v2.SesionesMarcha s
             WHERE s.equipo_num = e.equipo_num AND s.estado <> 'DESCARTADA'
             ORDER BY s.inicio DESC) ses
OUTER APPLY (SELECT TOP 1 q.rssi_prom_dbm, q.instante
             FROM v2.LecturasNodo5min q
             WHERE q.caja_num = nv.caja_num
             ORDER BY q.recibido_en DESC) r
OUTER APPLY (SELECT TOP 1 pl.codigo, pp.nombre AS producto
             FROM v2.ProduccionLotes pl
             JOIN v2.Sistemas sl ON sl.sistema_id = pl.sistema_id
             LEFT JOIN v2.ProduccionProductos pp ON pp.producto_id = pl.producto_id
             WHERE pl.estado = 'EN_PROCESO' AND lv.ubicacion_codigo = CONCAT('LINEA_', sl.numero)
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
