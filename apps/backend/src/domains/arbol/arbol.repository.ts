import sql from 'mssql';
import { errorDeBase } from '../equipos/equipos.service';

/*
 * Arbol unico de lectura (boceto C3): solo SELECT, sin parametros de usuario.
 * Tres consultas pequenas; cada CERO/nodo usa TOP 1 sobre indices existentes
 * (red.LecturasNodo5Min por caja_num + recibido_en; bandeja.SesionesMarcha por equipo_num).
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

const SQL_LINEAS = `SELECT numero, nombre FROM planta.Sistemas WHERE tipo = 'transporte' AND numero BETWEEN 1 AND 6 ORDER BY numero`;

// Un motor de tramo de correa (equipo MT-xxx) cuelga de un inversor de una caja; la caja lleva su ESP32 (Cajas.mac).
// La vista se lee UNA vez (#v) y sin `conectado_desde`, que recorre todo el historial de cada equipo (~1,5 s). Esa fecha solo sirve para
// desempatar si un tramo tuviera mas de un motor conectado: se calcula unicamente en ese caso.
// Con periodo pasado (pasado = true) los tramos salen de red.conexiones_en_rango(@desde, @en): la conexion abierta al cierre (hasta_efectivo >= @en), la de desde mas reciente.
const sqlTramos = (pasado: boolean) => `
SET NOCOUNT ON;
${pasado ? `SELECT e.tramo_id, c.equipo_num, c.caja_num, c.caja_codigo, c.desde_efectivo AS conectado_desde INTO #v
FROM (SELECT x.*, ROW_NUMBER() OVER (PARTITION BY x.equipo_num ORDER BY x.desde_efectivo DESC, x.inversor_num) AS rn
      FROM red.conexiones_en_rango(@desde, @en, NULL) x
      WHERE x.inversor_num IS NOT NULL AND x.hasta_efectivo >= @en) c
JOIN planta.Equipos e ON e.equipo_num = c.equipo_num
JOIN planta.TiposEquipo te ON te.tipo_equipo_num = e.tipo_equipo_num AND te.grupo = 'MOTOR_TRAMO_CORREA'
WHERE c.rn = 1;` : `SELECT x.tramo_id, x.equipo_num, x.caja_num, x.caja_codigo, CAST(NULL AS DATETIME2(3)) AS conectado_desde INTO #v
FROM red.NodoEquiposVigente x WHERE x.tipo_equipo = 'MOTOR_TRAMO_CORREA';`}
${pasado ? '' : `IF EXISTS (SELECT 1 FROM #v WHERE tramo_id IS NOT NULL GROUP BY tramo_id HAVING COUNT(*) > 1)
  UPDATE v SET conectado_desde = c.conectado_desde
  FROM #v v CROSS APPLY red.conexion_en_instante_de_equipo(CAST(SYSUTCDATETIME() AS DATETIME2(3)), v.equipo_num) c
  WHERE v.tramo_id IN (SELECT tramo_id FROM #v GROUP BY tramo_id HAVING COUNT(*) > 1);`}
SELECT l.numero AS linea, t.orden AS numero, t.activo,
       v.caja_codigo, cj.mac AS nodo_mac, eq.codigo AS equipo_codigo
FROM planta.Tramos t
JOIN planta.Sistemas l ON l.sistema_id = t.sistema_id AND l.tipo = 'transporte'
OUTER APPLY (SELECT TOP 1 x.caja_num, x.caja_codigo, x.equipo_num
             FROM #v x
             WHERE x.tramo_id = t.tramo_id
             ORDER BY x.conectado_desde DESC) v
LEFT JOIN red.Cajas cj ON cj.caja_num = v.caja_num
LEFT JOIN planta.Equipos eq ON eq.equipo_num = v.equipo_num
WHERE l.numero BETWEEN 1 AND 6 AND t.orden BETWEEN 1 AND 20
ORDER BY l.numero, t.orden`;

// estado: sesion de marcha abierta = MARCHA; con sesiones pero ninguna abierta = PARO; sin sesiones = NULL.
// lote: lote EN_PROCESO de la linea del CERO (ubicacion LINEA_n). CERO = TiposEquipo.grupo 'CERO'.
// Lugar y caja vigentes ahora (vistas) o, con periodo pasado, los de ese instante (@en; misma regla de planta.EquipoUbicacionVigente).
const LUGAR_HOY = 'LEFT JOIN planta.EquipoUbicacionVigente lv ON lv.equipo_num = e.equipo_num';
// Un solo lugar por CERO aunque haya estado en varios dentro del periodo: el de cierre (conexion/ubicacion abierta en @en); si ninguna sigue abierta, la de desde mas reciente
// (la conexion gana a la ubicacion salvo que la ubicacion sea posterior). Con instante (@desde = @en) equivale a la regla de siempre.
const LUGAR_EN = `
OUTER APPLY (SELECT TOP 1 c.sistema_id, c.desde_efectivo AS desde_ef, CASE WHEN c.hasta_efectivo >= @en THEN 1 ELSE 0 END AS abierta
             FROM #cr c
             WHERE c.equipo_num = e.equipo_num AND c.inversor_num IS NOT NULL
             ORDER BY CASE WHEN c.hasta_efectivo >= @en THEN 0 ELSE 1 END, c.desde_efectivo DESC, c.inversor_num) tm
OUTER APPLY (SELECT TOP 1 c.ubicacion_id, c.desde_efectivo AS desde_ef, CASE WHEN c.hasta_efectivo >= @en THEN 1 ELSE 0 END AS abierta
             FROM #cr c
             WHERE c.equipo_num = e.equipo_num AND c.ubicacion_id IS NOT NULL AND c.fuente IN ('MANUAL', 'BALIZA')
             ORDER BY CASE WHEN c.hasta_efectivo >= @en THEN 0 ELSE 1 END, c.desde_efectivo DESC) ub
OUTER APPLY (SELECT CASE WHEN tm.sistema_id IS NULL THEN NULL
                         WHEN tm.abierta = 0 AND ub.abierta = 1 THEN NULL
                         WHEN tm.abierta = 0 AND ub.abierta = 0 AND ub.desde_ef > tm.desde_ef THEN NULL
                         ELSE tm.sistema_id END AS sistema_id) us
OUTER APPLY (SELECT u.codigo AS ubicacion_codigo FROM planta.Ubicaciones u WHERE u.ubicacion_id = COALESCE(
    (SELECT TOP 1 x.ubicacion_id FROM planta.Ubicaciones x
     WHERE x.sistema_id = us.sistema_id AND x.activa = 1
     ORDER BY CASE WHEN x.tipo = 'LINEA' THEN 0 ELSE 1 END, x.ubicacion_id),
    ub.ubicacion_id,
    (SELECT TOP 1 d.ubicacion_id FROM planta.Ubicaciones d WHERE d.tipo = 'DISPONIBLES' AND d.activa = 1 ORDER BY d.ubicacion_id))) lv`;
// Igual que en los tramos: las conexiones se leen una sola vez (#nv, una fila por equipo) y cada CERO busca la suya ahí.
const sqlCeros = (pasado: boolean) => `
SET NOCOUNT ON;
${pasado ? `SELECT * INTO #cr FROM red.conexiones_en_rango(@desde, @en, NULL);
SELECT x.equipo_num, x.caja_num, x.caja_codigo INTO #nv
FROM (SELECT c.equipo_num, c.caja_num, c.caja_codigo,
             ROW_NUMBER() OVER (PARTITION BY c.equipo_num ORDER BY c.desde_efectivo DESC, c.inversor_num) AS rn
      FROM #cr c
      JOIN planta.Equipos q ON q.equipo_num = c.equipo_num
      JOIN planta.TiposEquipo tq ON tq.tipo_equipo_num = q.tipo_equipo_num AND tq.grupo = 'CERO'
      WHERE c.inversor_num IS NOT NULL AND c.hasta_efectivo >= @en) x WHERE x.rn = 1;` : `SELECT x.equipo_num, x.caja_num, x.caja_codigo INTO #nv
FROM red.NodoEquiposVigente x WHERE x.es_cero = 1;`}
SELECT e.codigo, te.motores_esperados AS motores, lv.ubicacion_codigo AS lugar, nv.caja_codigo, cj.mac AS nodo_mac,
       CASE WHEN ses.sesion_id IS NULL THEN NULL
            WHEN ses.fin IS NULL THEN 'MARCHA' ELSE 'PARO' END AS estado,
       lote.codigo AS lote_codigo, lote.producto AS lote_producto,
       r.rssi_prom_dbm AS rssi, r.instante AS rssi_ts
FROM planta.Equipos e
JOIN planta.TiposEquipo te ON te.tipo_equipo_num = e.tipo_equipo_num AND te.grupo = 'CERO'
${pasado ? LUGAR_EN : LUGAR_HOY}
OUTER APPLY (SELECT TOP 1 x.caja_num, x.caja_codigo
             FROM #nv x
             WHERE x.equipo_num = e.equipo_num) nv
LEFT JOIN red.Cajas cj ON cj.caja_num = nv.caja_num
OUTER APPLY (SELECT TOP 1 s.sesion_id, s.fin
             FROM bandeja.SesionesMarcha s
             WHERE s.equipo_num = e.equipo_num AND s.estado <> 'DESCARTADA'
             ORDER BY s.inicio DESC) ses
OUTER APPLY (SELECT TOP 1 q.rssi_prom_dbm, q.instante
             FROM red.LecturasNodo5Min q WITH (INDEX (IX_LectNodo5_caja_instante), FORCESEEK)
             WHERE q.caja_num = nv.caja_num AND q.instante <= @datos
             ORDER BY q.instante DESC) r
OUTER APPLY (SELECT TOP 1 pl.codigo, pp.nombre AS producto
             FROM produccion.Lotes pl
             JOIN planta.Sistemas sl ON sl.sistema_id = pl.sistema_id
             LEFT JOIN produccion.Productos pp ON pp.producto_id = pl.producto_id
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
const SQL_DATOS_HASTA = `SELECT MAX(instante) AS instante FROM red.LecturasNodo5Min WHERE instante <= @tope`;

/* Lineas cuya fila de calendario vigente en @ref (la de desde mas reciente) no es ACTIVA; sin fila = encendida. */
const SQL_APAGADAS = `
SELECT s.numero AS linea
FROM planta.Sistemas s
CROSS APPLY (SELECT TOP 1 c.estado FROM produccion.CalendarioSistemas c
             WHERE c.sistema_id = s.sistema_id AND c.desde <= @ref AND (c.hasta IS NULL OR c.hasta > @ref)
             ORDER BY c.desde DESC) v
WHERE s.tipo = 'transporte' AND s.numero BETWEEN 1 AND 6 AND v.estado <> 'ACTIVA'`;

/* Cajas por linea y las que tienen lectura en los 12 min previos a @ref (busqueda acotada por instante, indice por instante). */
const SQL_NODOS_SENAL = `
SELECT s.numero AS linea, COUNT(*) AS nodos, SUM(CASE WHEN x.caja_num IS NULL THEN 0 ELSE 1 END) AS con_senal
FROM red.Cajas c
JOIN planta.Sistemas s ON s.sistema_id = c.sistema_id AND s.tipo = 'transporte'
LEFT JOIN (SELECT DISTINCT q.caja_num FROM red.LecturasNodo5Min q
           WHERE q.instante >= DATEADD(MINUTE, -${12}, @datos) AND q.instante <= @datos) x ON x.caja_num = c.caja_num
WHERE s.numero BETWEEN 1 AND 6
GROUP BY s.numero`;

export async function leerFilas(ahora: Date = new Date(), hasta: Date | null = null, desde: Date | null = null) {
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
      consulta<FilaTramo>(sqlTramos(pasado), (rq) => {
        if (pasado) {
          rq.input('en', sql.DateTime2(3), hasta);
          rq.input('desde', sql.DateTime2(3), desde && desde.getTime() < hasta!.getTime() ? desde : hasta);
        }
      }),
      consulta<FilaCero>(sqlCeros(pasado), (rq) => {
        rq.input('datos', sql.DateTime2(3), ult ?? new Date(0));
        if (pasado) {
          rq.input('en', sql.DateTime2(3), hasta);
          rq.input('desde', sql.DateTime2(3), desde && desde.getTime() < hasta!.getTime() ? desde : hasta);
        }
      }),
      consulta<{ linea: number }>(SQL_APAGADAS, (rq) => rq.input('ref', sql.DateTime2(3), ref)),
      consulta<FilaNodosLinea>(SQL_NODOS_SENAL, (rq) => rq.input('datos', sql.DateTime2(3), ult ?? new Date(0))),
    ]);
    return { lineas, tramos, ceros, datosHasta: ult, apagadas: apagadas.map((a) => Number(a.linea)), nodos };
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}

export interface FilaHistorialPunto {
  linea: number;
  caja_codigo: string;
  posicion_en_caja: number;
  codigo: string;
  desde: Date;
  hasta: Date;
}

// Modo periodo: TODOS los CEROS conectados en cada punto (caja + posicion_en_caja) dentro de [@desde, @hasta], recortados al periodo
// (red.conexiones_en_rango: la conexion abierta usa @hasta como fin). Solo SELECT.
const SQL_HISTORIAL_PUNTOS = `
SELECT s.numero AS linea, c.caja_codigo, c.posicion_en_caja, c.equipo_codigo AS codigo, c.desde_efectivo AS desde, c.hasta_efectivo AS hasta
FROM red.conexiones_en_rango(@desde, @hasta, NULL) c
JOIN planta.Equipos q ON q.equipo_num = c.equipo_num
JOIN planta.TiposEquipo tq ON tq.tipo_equipo_num = q.tipo_equipo_num AND tq.grupo = 'CERO'
JOIN planta.Sistemas s ON s.sistema_id = c.sistema_id AND s.tipo = 'transporte'
WHERE c.inversor_num IS NOT NULL AND c.posicion_en_caja IS NOT NULL
ORDER BY s.numero, c.caja_codigo, c.posicion_en_caja, c.desde_efectivo, c.equipo_codigo`;

export async function leerHistorialPuntos(desde: Date, hasta: Date) {
  try {
    const rq = new sql.Request();
    rq.input('desde', sql.DateTime2(3), desde);
    rq.input('hasta', sql.DateTime2(3), hasta);
    return (await rq.query(SQL_HISTORIAL_PUNTOS)).recordset as unknown as FilaHistorialPunto[];
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}
