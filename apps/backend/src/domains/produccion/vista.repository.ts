import sql from 'mssql';
import { FILA_EXACTA, sqlDiasCalculados } from '../../shared/resumenDiario';
import { errorDeBase } from '../equipos/equipos.service';

/* Pestaña Producción de la vista: solo SELECT, todo parametrizado. Fechas como DateTime2 (UTC); meses como Date. */

export interface VistaFilaLote {
  lote_id: number;
  codigo: string;
  linea: number;
  producto: string | null;
  formato: string | null;
  estado: string;
  inicio_prog: Date | null;
  fin_prog: Date | null;
  inicio_real: Date | null;
  fin_real: Date | null;
  m2_programados: number | null;
  fin_tentativo: Date | null;
  m2_stock: number | null;
  umbral_pct: number | null;
  m2_esperados: number | null;
  duracion_estimada_h: number | null;
  tramo_abierto_id: number | null;
  m2_necesidad: number | null;
  producto_id: number | null;
  formato_id: number | null;
  inicio_vigente: Date | null;
  fin_vigente: Date | null;
  /** Solo EN_PROCESO: hay piezas > 0 en la línea en los últimos 15 min */
  produciendo: boolean | number | null;
}
export interface FilaLoteMes { lote_id: number; mes: Date; m2: number | null; kwh: number | null }
export interface FilaCierre {
  lote_id: number;
  version: number;
  corrige_motivo: string | null;
  m2_censado: number | null;
  m2_digitado_primera: number | null; m2_digitado_segunda: number | null; m2_digitado_rotura: number | null;
  kwh_ceros: number | null;
  cerrado_en: Date | null;
}
export interface FilaTramoM2 { lote_id: number; primera: number | null; segunda: number | null; rotura: number | null }
export interface FilaCalendario { linea: number; desde: Date; hasta: Date | null; estado: string; motivo: string | null }
export interface FilaPiezas { linea: number; piezas: number | null; lecturas_con_piezas: number }
export interface FilaCeroLote { lote_id: number; cero: string; kwh: number | null; seg_marcha: number | null }
export interface FilaCeroVentana { lote_id: number; cero: string; energia_wh: number | null; seg_marcha: number | null }
export interface VentanaCeros { lote_id: number; desde: Date; hasta: Date; mesDesde: Date; mesHasta: Date }
export interface FilaTramoLote { numero: number; formato: string | null; inicio_real: Date | null; fin_real: Date | null }
export interface FilaCeroPeriodo { cero: string; caja: string | null; energia_wh: number | null; seg_marcha: number | null; arranques: number | null }
export interface FilaDiaPiezas { dia: string; piezas: number | null; lecturas_con_piezas: number; m2: number | null }
export interface FilaPiezasLote { piezas_lote: number | null; piezas_ventana: number | null; piezas_hasta?: number | null; lecturas_ventana: number | null }
export interface FilaDiaKwh { dia: string; energia_wh: number | null }
export interface FilaPrograma {
  programa_id: number; mes: Date; estado: string; confirmado_en: Date | null; fecha_lanzamiento: Date | null;
  turnos_dia: number | null; horas_turno: number | null; rendimiento_pct: number | null; m2_total: number | null;
}

const COLUMNAS_LOTE = `
SELECT l.lote_id, l.codigo, s.numero AS linea, p.nombre AS producto, f.codigo AS formato, l.estado,
       l.inicio_prog, l.fin_prog, l.inicio_real, l.fin_real, l.m2_programados, l.fin_tentativo,
       l.m2_stock, l.umbral_pct, l.m2_esperados, l.duracion_estimada_h,
       (SELECT TOP 1 t.tramo_id FROM produccion.CorridasLote t WHERE t.lote_id = l.lote_id AND t.fin_real IS NULL ORDER BY t.numero DESC) AS tramo_abierto_id,
       l.inicio_vigente, l.fin_vigente, l.m2_necesidad, l.producto_id, l.formato_id,
       CASE WHEN l.estado = 'EN_PROCESO' THEN CASE WHEN EXISTS (
         SELECT 1 FROM red.LecturasNodo5Min lp
         JOIN red.Cajas cj ON cj.caja_num = lp.caja_num AND cj.sensor_piezas = 1 AND cj.sistema_id = l.sistema_id
         WHERE lp.instante >= DATEADD(MINUTE, -15, SYSUTCDATETIME()) AND lp.piezas > 0) THEN 1 ELSE 0 END END AS produciendo
FROM produccion.Lotes l
JOIN planta.Sistemas s ON s.sistema_id = l.sistema_id
LEFT JOIN produccion.Productos p ON p.producto_id = l.producto_id
LEFT JOIN produccion.Formatos f ON f.formato_id = l.formato_id`;

const SQL_LOTES = `${COLUMNAS_LOTE}
WHERE l.cancelado_en IS NULL
  AND COALESCE(l.inicio_real, l.inicio_prog) < @fin
  AND (COALESCE(l.fin_real, l.fin_prog) IS NULL OR COALESCE(l.fin_real, l.fin_prog) > @ini)
ORDER BY s.numero, COALESCE(l.inicio_real, l.inicio_prog)`;

const SQL_LOTES_PROGRAMA = `${COLUMNAS_LOTE}
WHERE l.cancelado_en IS NULL
  AND (l.programa_id = @programa_id
       OR (l.origen_lote = 'FUERA_PROGRAMA' AND COALESCE(l.inicio_vigente, l.inicio_real, l.inicio_prog) >= @mes
           AND COALESCE(l.inicio_vigente, l.inicio_real, l.inicio_prog) < DATEADD(MONTH, 1, @mes)))
ORDER BY s.numero, COALESCE(l.inicio_vigente, l.inicio_prog)`;

// Lotes heredados: de un programa anterior a @mes que siguen abiertos (sin arrancar o arrancados antes del mes siguiente) o se cerraron
// dentro de @mes. El mes de un FUERA_PROGRAMA es el de su inicio (como en SQL_LOTES_PROGRAMA).
const SQL_LOTES_HEREDADOS = `
SELECT x.*, h.programa_id, h.mes_origen
FROM (${COLUMNAS_LOTE}) x
JOIN (
  SELECT l.lote_id, l.programa_id, l.cancelado_en,
         CASE WHEN l.origen_lote = 'FUERA_PROGRAMA'
              THEN DATEADD(MONTH, DATEDIFF(MONTH, 0, COALESCE(l.inicio_vigente, l.inicio_real, l.inicio_prog)), CAST('19000101' AS date))
              ELSE pm.mes END AS mes_origen
  FROM produccion.Lotes l LEFT JOIN produccion.ProgramasMensuales pm ON pm.programa_id = l.programa_id
) h ON h.lote_id = x.lote_id
WHERE h.cancelado_en IS NULL AND h.mes_origen < @mes
  AND ((x.estado IN ('PROGRAMADO', 'EN_PROCESO', 'DETENIDO') AND (x.inicio_real IS NULL OR x.inicio_real < DATEADD(MONTH, 1, @mes)))
       OR (x.estado = 'TERMINADO' AND x.fin_real >= @mes AND x.fin_real < DATEADD(MONTH, 1, @mes)))
ORDER BY x.linea, COALESCE(x.inicio_vigente, x.inicio_prog)`;

const SQL_PRODUCTOS = `SELECT producto_id AS id, nombre FROM produccion.Productos WHERE activo = 1 ORDER BY nombre`;
const SQL_PRODUCTO_FORMATOS = `
SELECT producto_id, formato_id FROM produccion.PreciosProducto WHERE formato_id IS NOT NULL
UNION SELECT producto_id, formato_id FROM produccion.Lotes WHERE producto_id IS NOT NULL AND formato_id IS NOT NULL`;
// Lotes PROGRAMADO de todas las líneas que arrancan en [@ini, @fin) (mes siguiente al del programa)
const SQL_SIGUIENTES_MES = `${COLUMNAS_LOTE}
WHERE l.cancelado_en IS NULL AND l.estado = 'PROGRAMADO'
  AND l.inicio_prog >= @ini AND l.inicio_prog < @fin
ORDER BY s.numero, COALESCE(l.inicio_vigente, l.inicio_prog)`;
const SQL_FORMATOS = `SELECT formato_id AS id, codigo AS nombre, area_m2 AS area FROM produccion.Formatos ORDER BY ancho_cm, largo_cm`;

const SQL_LOTE_MES = `
SELECT lote_id, mes, m2, kwh FROM produccion.LoteMes WHERE mes >= @mes_desde AND mes <= @mes_hasta`;

const SQL_CIERRES = `
SELECT lote_id, version, corrige_motivo,
       m2_censado,
       m2_digitado_primera, m2_digitado_segunda, m2_digitado_rotura,
       kwh_ceros, cerrado_en
FROM (SELECT c.*, ROW_NUMBER() OVER (PARTITION BY c.lote_id ORDER BY c.version DESC) AS rn FROM produccion.CierresLote c) x
WHERE rn = 1`;

// Tramos del lote que tocan la ventana de meses (SUM de NULL = NULL: no se inventa el dato)
const SQL_TRAMOS_M2 = `
SELECT t.lote_id, SUM(t.m2_primera) AS primera, SUM(t.m2_segunda) AS segunda, SUM(t.m2_rotura) AS rotura
FROM produccion.CorridasLote t
WHERE t.m2_guardado_en IS NOT NULL AND t.inicio_real < @fin AND (t.fin_real IS NULL OR t.fin_real > @ini)
GROUP BY t.lote_id`;

// Lote en curso: m² exactos desde la hora de inicio de cada corrida (la vista por mes suma días completos e incluye el producto anterior)
const SQL_M2_ABIERTOS = `
SELECT t.lote_id, SUM(CAST(lp.piezas AS FLOAT) * t.area_m2) AS m2
FROM produccion.CorridasLote t
JOIN produccion.Lotes l ON l.lote_id = t.lote_id AND l.inicio_real IS NOT NULL AND l.fin_real IS NULL AND l.cancelado_en IS NULL
JOIN red.Cajas c ON c.sistema_id = t.sistema_id AND c.sensor_piezas = 1
JOIN red.LecturasNodo5Min lp ON lp.caja_num = c.caja_num AND lp.instante >= t.inicio_real AND lp.instante < ISNULL(t.fin_real, SYSUTCDATETIME())
GROUP BY t.lote_id`;

const SQL_CALENDARIO = `
SELECT l.numero AS linea, c.desde, c.hasta, c.estado, c.motivo
FROM produccion.CalendarioSistemas c
JOIN planta.Sistemas l ON l.sistema_id = c.sistema_id
WHERE c.desde < @fin AND (c.hasta IS NULL OR c.hasta > @ini)
ORDER BY l.numero, c.desde`;

const SQL_PIEZAS = `
SELECT s.numero AS linea, SUM(CAST(lp.piezas AS FLOAT)) AS piezas,
       SUM(CASE WHEN lp.piezas > 0 THEN 1 ELSE 0 END) AS lecturas_con_piezas
FROM red.LecturasNodo5Min lp
JOIN red.Cajas ci ON ci.caja_num = lp.caja_num AND ci.sensor_piezas = 1
JOIN planta.Sistemas s ON s.sistema_id = ci.sistema_id
WHERE lp.instante >= @desde AND lp.instante < @hasta
GROUP BY s.numero`;

const SQL_PROGRAMA = `
SELECT TOP (1) programa_id, mes, estado, confirmado_en, fecha_lanzamiento, turnos_dia, horas_turno, rendimiento_pct, m2_total
FROM produccion.ProgramasMensuales WHERE mes = @mes ORDER BY programa_id DESC`;

// Misma definición de «mes cerrado» que mantenimiento
const SQL_MES_CERRADO = `
SELECT CASE WHEN EXISTS (SELECT 1 FROM retencion.ArchivosMensuales a WHERE a.tipo = 'COMPILACION' AND a.mes = @mes)
            THEN 1 ELSE 0 END AS cerrado`;

const SQL_ULTIMO_LOTE = `
SELECT TOP (1) COALESCE(inicio_real, inicio_prog) AS inicio FROM produccion.Lotes
WHERE cancelado_en IS NULL AND COALESCE(inicio_real, inicio_prog) <= @ahora
ORDER BY COALESCE(inicio_real, inicio_prog) DESC`;

const SQL_LOTE = `${COLUMNAS_LOTE}
WHERE l.lote_id = @lote_id`;

// Marcha y energía por corte y equipo, del sistema del corte. Entrada: #seg(n, sistema_id, ini, fin) y #dc; salida: #s(n, sistema_id, ini, equipo_num, wh, seg).
// Los días UTC completos de un corte salen de planta.ResumenDiarioEquipo si la fila es exacta y sus inversores están en el mismo sistema (#dia, #fr); lo demás
// se lee de las lecturas (#p): bordes y días sin calcular, cada inversor y tramo por IX_LectInv5_inversor; los (equipo, día) no exactos, por el equipo
// (IX_LectInv5_equipo) y luego el sistema del inversor. El máximo por instante del doble motor solo se calcula para los equipos con dos inversores a la vez
// en el mismo tramo (#m, #d); en los demás la suma directa da lo mismo.
const SQL_MARCHA_CORTES = `
SELECT iv.inversor_num, cj.sistema_id INTO #inv
FROM red.Inversores iv JOIN red.Cajas cj ON cj.caja_num = iv.caja_num;
SELECT sg.n, sg.sistema_id, d.fecha, CAST(d.fecha AS DATETIME2(3)) AS a, DATEADD(DAY, 1, CAST(d.fecha AS DATETIME2(3))) AS b INTO #dia
FROM #seg sg JOIN #dc d ON CAST(d.fecha AS DATETIME2(3)) >= sg.ini AND DATEADD(DAY, 1, CAST(d.fecha AS DATETIME2(3))) <= sg.fin;
SELECT r.fecha, r.equipo_num, CASE WHEN ${FILA_EXACTA} AND x.sistema_id = y.sistema_id THEN x.sistema_id END AS sistema_id,
       ISNULL(CAST(r.kwh * 1000 AS BIGINT), 0) AS wh, CAST(r.seg_marcha_unica AS BIGINT) AS seg, r.muestras AS c INTO #fr
FROM #dc d
JOIN planta.ResumenDiarioEquipo r ON r.fecha = d.fecha
LEFT JOIN #inv x ON x.inversor_num = r.inversor_num
LEFT JOIN #inv y ON y.inversor_num = r.inversor_min_num
WHERE r.muestras > 0;

-- Días calculados que un corte parte: #t son los trozos de cada corte y #pz esos más los huecos del día sin corte (n negativo). Si juntos hacen el día entero
-- y el más largo es de un corte (resta = 1), ese no se lee: es el total del resumen menos los demás. leer = 0: no hace falta.
SELECT sg.n, sg.sistema_id, d.fecha, CASE WHEN sg.ini > x.a THEN sg.ini ELSE x.a END AS a, CASE WHEN sg.fin < x.b THEN sg.fin ELSE x.b END AS b INTO #t
FROM #seg sg JOIN #dc d ON d.fecha >= CAST(sg.ini AS DATE) AND d.fecha <= CAST(sg.fin AS DATE)
CROSS APPLY (SELECT CAST(d.fecha AS DATETIME2(3)) AS a, DATEADD(DAY, 1, CAST(d.fecha AS DATETIME2(3))) AS b) x
WHERE sg.ini < x.b AND sg.fin > x.a AND (sg.ini > x.a OR sg.fin < x.b);
SELECT z.n, z.sistema_id, z.fecha, z.a, z.b, CASE WHEN z.k = 1 AND z.n > 0 AND z.ms = 86400000 THEN 1 ELSE 0 END AS resta,
       CASE WHEN z.n > 0 OR (z.n1 > 0 AND z.ms = 86400000) THEN 1 ELSE 0 END AS leer INTO #pz
FROM (SELECT y.*, SUM(DATEDIFF(MILLISECOND, y.a, y.b)) OVER (PARTITION BY y.sistema_id, y.fecha) AS ms,
             ROW_NUMBER() OVER (PARTITION BY y.sistema_id, y.fecha ORDER BY DATEDIFF(MILLISECOND, y.a, y.b) DESC, y.n DESC) AS k,
             FIRST_VALUE(y.n) OVER (PARTITION BY y.sistema_id, y.fecha ORDER BY DATEDIFF(MILLISECOND, y.a, y.b) DESC, y.n DESC ROWS UNBOUNDED PRECEDING) AS n1
      FROM (SELECT n, sistema_id, fecha, a, b FROM #t
            UNION ALL
            SELECT -ROW_NUMBER() OVER (ORDER BY h.sistema_id, h.a), h.sistema_id, h.fecha, h.a, h.b
            FROM (SELECT v.sistema_id, v.fecha, LAG(v.y) OVER (PARTITION BY v.sistema_id, v.fecha ORDER BY v.x, v.y) AS a, v.x AS b
                  FROM (SELECT sistema_id, fecha, a AS x, b AS y FROM #t
                        UNION ALL SELECT DISTINCT sistema_id, fecha, CAST(fecha AS DATETIME2(3)), CAST(fecha AS DATETIME2(3)) FROM #t
                        UNION ALL SELECT DISTINCT sistema_id, fecha, DATEADD(DAY, 1, CAST(fecha AS DATETIME2(3))), DATEADD(DAY, 1, CAST(fecha AS DATETIME2(3))) FROM #t) v) h
            WHERE h.b > h.a) y) z;

SELECT g.n, g.a, a.equipo_num, i.inversor_num, a.wh, a.seg, a.c, a.t1, a.t2 INTO #p
FROM (SELECT * FROM (SELECT u.n, u.sistema_id, LAG(u.y) OVER (PARTITION BY u.n ORDER BY u.x, u.y) AS a, u.x AS b
      FROM (SELECT n, sistema_id, ini AS x, ini AS y FROM #seg
            UNION ALL SELECT n, sistema_id, a, b FROM #dia
            UNION ALL SELECT n, sistema_id, a, b FROM #t
            UNION ALL SELECT n, sistema_id, fin, fin FROM #seg) u) q
      UNION ALL SELECT n, sistema_id, a, b FROM #pz WHERE resta = 0 AND leer = 1) g
JOIN #inv i ON i.sistema_id = g.sistema_id CROSS APPLY (
  SELECT li.equipo_num, SUM(CAST(ISNULL(li.energia_wh, 0) AS BIGINT)) AS wh, SUM(CAST(ISNULL(li.seg_marcha, 0) AS BIGINT)) AS seg, COUNT(*) AS c, MIN(li.instante) AS t1, MAX(li.instante) AS t2
  FROM red.LecturasInversor5Min li WITH (INDEX(IX_LectInv5_inversor), FORCESEEK)
  WHERE li.inversor_num = i.inversor_num AND li.instante >= g.a AND li.instante < g.b AND li.equipo_num IS NOT NULL
  GROUP BY li.equipo_num) a
WHERE g.b > g.a
UNION ALL
SELECT d.n, d.a, f.equipo_num, i.inversor_num, a.wh, a.seg, 0, a.t1, a.t2
FROM #fr f CROSS APPLY (
  SELECT li.inversor_num, SUM(CAST(ISNULL(li.energia_wh, 0) AS BIGINT)) AS wh, SUM(CAST(ISNULL(li.seg_marcha, 0) AS BIGINT)) AS seg, MIN(li.instante) AS t1, MAX(li.instante) AS t2
  FROM red.LecturasInversor5Min li WITH (INDEX(IX_LectInv5_equipo), FORCESEEK)
  WHERE li.equipo_num = f.equipo_num AND li.instante >= CAST(f.fecha AS DATETIME2(3)) AND li.instante < DATEADD(DAY, 1, CAST(f.fecha AS DATETIME2(3)))
  GROUP BY li.inversor_num) a
JOIN #inv i ON i.inversor_num = a.inversor_num
JOIN #dia d ON d.fecha = f.fecha AND d.sistema_id = i.sistema_id
WHERE f.sistema_id IS NULL AND EXISTS (SELECT 1 FROM #dia x WHERE x.fecha = f.fecha)
UNION ALL
SELECT z.n, z.a, f.equipo_num, i.inversor_num, a.wh, a.seg, 0, a.t1, a.t2
FROM #pz z JOIN #fr f ON f.fecha = z.fecha AND f.sistema_id IS NULL CROSS APPLY (
  SELECT li.inversor_num, SUM(CAST(ISNULL(li.energia_wh, 0) AS BIGINT)) AS wh, SUM(CAST(ISNULL(li.seg_marcha, 0) AS BIGINT)) AS seg, MIN(li.instante) AS t1, MAX(li.instante) AS t2
  FROM red.LecturasInversor5Min li WITH (INDEX(IX_LectInv5_equipo), FORCESEEK)
  WHERE li.equipo_num = f.equipo_num AND li.instante >= z.a AND li.instante < z.b
  GROUP BY li.inversor_num) a
JOIN #inv i ON i.inversor_num = a.inversor_num AND i.sistema_id = z.sistema_id
WHERE z.resta = 1
OPTION (MAXDOP 1);
SELECT DISTINCT p.n, p.a, p.equipo_num INTO #m
FROM #p p JOIN #p o ON o.n = p.n AND o.a = p.a AND o.equipo_num = p.equipo_num AND o.inversor_num <> p.inversor_num AND o.t1 <= p.t2 AND o.t2 >= p.t1;
SELECT x.n, x.a, x.equipo_num, SUM(x.seg) AS seg INTO #d
FROM (SELECT p.n, p.a, p.equipo_num, li.instante, MAX(CAST(ISNULL(li.seg_marcha, 0) AS BIGINT)) AS seg
      FROM #m m JOIN #p p ON p.n = m.n AND p.a = m.a AND p.equipo_num = m.equipo_num
      JOIN red.LecturasInversor5Min li ON li.inversor_num = p.inversor_num AND li.equipo_num = p.equipo_num AND li.instante >= p.t1 AND li.instante <= p.t2
      GROUP BY p.n, p.a, p.equipo_num, li.instante) x
GROUP BY x.n, x.a, x.equipo_num
OPTION (MAXDOP 1);

SELECT p.n, p.a, p.equipo_num, SUM(p.wh) AS wh, ISNULL(MAX(d.seg), SUM(p.seg)) AS seg, SUM(p.c) AS c INTO #q
FROM #p p LEFT JOIN #d d ON d.n = p.n AND d.a = p.a AND d.equipo_num = p.equipo_num
GROUP BY p.n, p.a, p.equipo_num;
SELECT t.n, sg.sistema_id, sg.ini, t.equipo_num, SUM(t.wh) AS wh, SUM(t.seg) AS seg INTO #s
FROM (SELECT n, equipo_num, wh, seg FROM #q
      UNION ALL
      SELECT d.n, f.equipo_num, f.wh, f.seg FROM #dia d JOIN #fr f ON f.fecha = d.fecha AND f.sistema_id = d.sistema_id
      UNION ALL
      SELECT z.n, f.equipo_num, f.wh - ISNULL(o.wh, 0), f.seg - ISNULL(o.seg, 0)
      FROM #pz z JOIN #fr f ON f.fecha = z.fecha AND f.sistema_id = z.sistema_id
      LEFT JOIN (SELECT y.sistema_id, y.fecha, q.equipo_num, SUM(q.wh) AS wh, SUM(q.seg) AS seg, SUM(q.c) AS c
                 FROM #pz y JOIN #q q ON q.n = y.n AND q.a = y.a
                 WHERE y.resta = 0
                 GROUP BY y.sistema_id, y.fecha, q.equipo_num) o ON o.sistema_id = z.sistema_id AND o.fecha = z.fecha AND o.equipo_num = f.equipo_num
      WHERE z.resta = 1 AND f.c > ISNULL(o.c, 0)) t
JOIN #seg sg ON sg.n = t.n
GROUP BY t.n, sg.sistema_id, sg.ini, t.equipo_num;
`;

// Marcha y energía de equipos en ventanas exactas, por cualquier inversor. Entrada: #w(k, a, b), #c(k, equipo_num) y #dc; salida: #v(k, equipo_num, wh, seg, arr).
// Días completos del resumen (#vd); bordes, días sin calcular y filas no exactas, de las lecturas (#vr).
// Doble motor: la energía y los arranques se suman; las horas son de la máquina (una vez por instante: el motor que más marchó).
const SQL_MARCHA_VENTANAS = `
SELECT w.k, d.fecha, CAST(d.fecha AS DATETIME2(3)) AS a, DATEADD(DAY, 1, CAST(d.fecha AS DATETIME2(3))) AS b INTO #vd
FROM #w w JOIN #dc d ON CAST(d.fecha AS DATETIME2(3)) >= w.a AND DATEADD(DAY, 1, CAST(d.fecha AS DATETIME2(3))) <= w.b;
SELECT c.k, c.equipo_num, g.a, g.b INTO #vr
FROM (SELECT u.k, LAG(u.y) OVER (PARTITION BY u.k ORDER BY u.x, u.y) AS a, u.x AS b
      FROM (SELECT k, a AS x, a AS y FROM #w UNION ALL SELECT k, a, b FROM #vd UNION ALL SELECT k, b, b FROM #w) u) g
JOIN #c c ON c.k = g.k
WHERE g.b > g.a
UNION ALL
SELECT c.k, c.equipo_num, d.a, d.b
FROM #vd d JOIN #c c ON c.k = d.k JOIN planta.ResumenDiarioEquipo r ON r.fecha = d.fecha AND r.equipo_num = c.equipo_num
WHERE r.muestras > 0 AND NOT (${FILA_EXACTA});

SELECT t.k, t.equipo_num, SUM(t.wh) AS wh, SUM(t.seg) AS seg, SUM(t.arr) AS arr INTO #v
FROM (SELECT c.k, r.equipo_num, CAST(r.kwh * 1000 AS BIGINT) AS wh, CAST(r.seg_marcha_unica AS BIGINT) AS seg, CAST(r.arranques AS INT) AS arr
      FROM #vd d JOIN #c c ON c.k = d.k JOIN planta.ResumenDiarioEquipo r ON r.fecha = d.fecha AND r.equipo_num = c.equipo_num
      WHERE ${FILA_EXACTA}
      UNION ALL
      SELECT v.k, v.equipo_num, l.wh, l.seg, l.arr
      FROM #vr v CROSS APPLY (SELECT SUM(CAST(li.energia_wh AS BIGINT)) AS wh, MAX(CAST(li.seg_marcha AS BIGINT)) AS seg, SUM(CAST(li.arranques AS INT)) AS arr
                              FROM red.LecturasInversor5Min li
                              WHERE li.equipo_num = v.equipo_num AND li.instante >= v.a AND li.instante < v.b
                              GROUP BY li.instante) l) t
GROUP BY t.k, t.equipo_num
OPTION (MAXDOP 1);
`;

// kWh por línea, kWh por lote y CEROS de los lotes pedidos, en UNA sola pasada por el período. Reglas iguales a SQL_ENERGIA, SQL_ENERGIA_LOTES
// (domains/energia) y produccion.lote_equipo_mes:
// - línea: Σ energia_wh de todos los equipos en la ventana [@vd, @vh); lote: los de su línea en [max(inicio, @vd), min(fin_real ?? @ahora, @vh));
// - CEROS del lote: corridas reales recortadas al período, Σ energia_wh y seg_marcha una vez por instante (doble motor), con los filtros de lote de la lista.
// El período [@desde, @hasta) se corta por línea donde empieza o termina un lote, una corrida o la ventana (#seg) y cada lote suma los cortes que le caben.
// Los CEROS van por el período entero (meses completos); línea y lote, por la ventana, que cabe dentro.
const sqlLecturasPeriodo = (n: number, nv: number) => `
SET NOCOUNT ON;${nv === 0 ? '' : `
SELECT x.k, CAST(x.a AS DATETIME2(3)) AS a, CAST(x.b AS DATETIME2(3)) AS b, CAST(x.mi AS DATETIME2(3)) AS mi, CAST(x.mf AS DATETIME2(3)) AS mf INTO #w
FROM (VALUES ${Array.from({ length: nv }, (_, i) => `(@wk${i}, @wa${i}, @wb${i}, @wi${i}, @wf${i})`).join(', ')}) x(k, a, b, mi, mf);`}
DECLARE @d DATETIME2(3) = @desde, @h DATETIME2(3) = @hasta, @a DATETIME2(3) = @vd, @b DATETIME2(3) = @vh;
SELECT l.lote_id, l.sistema_id, CAST(COALESCE(l.inicio_real, l.inicio_prog) AS DATETIME2(3)) AS ini, CAST(COALESCE(l.fin_real, @ahora) AS DATETIME2(3)) AS fin INTO #wl
FROM produccion.Lotes l WHERE l.cancelado_en IS NULL AND COALESCE(l.inicio_real, l.inicio_prog) IS NOT NULL;
SELECT t.lote_id, l.sistema_id, CAST(t.inicio_real AS DATETIME2(3)) AS ini, CAST(COALESCE(t.fin_real, SYSUTCDATETIME()) AS DATETIME2(3)) AS fin INTO #wc
FROM produccion.CorridasLote t JOIN produccion.Lotes l ON l.lote_id = t.lote_id
WHERE l.lote_id IN (${['-1', ...Array.from({ length: n }, (_, k) => `@l${k}`)].join(', ')}) AND l.cancelado_en IS NULL AND t.inicio_real IS NOT NULL
  AND COALESCE(l.inicio_real, l.inicio_prog) < @h
  AND (COALESCE(l.fin_real, l.fin_prog) IS NULL OR COALESCE(l.fin_real, l.fin_prog) > @d);

SELECT ROW_NUMBER() OVER (ORDER BY p.sistema_id, p.ini) AS n, p.sistema_id, p.ini, LEAD(p.ini, 1, @h) OVER (PARTITION BY p.sistema_id ORDER BY p.ini) AS fin INTO #seg
FROM (SELECT sistema_id, @d AS ini FROM planta.Sistemas WHERE tipo = 'transporte'
      UNION SELECT s.sistema_id, v.x FROM planta.Sistemas s CROSS APPLY (VALUES (@a), (@b)) v(x) WHERE s.tipo = 'transporte' AND v.x > @d AND v.x < @h${nv === 0 ? '' : `
      UNION SELECT s.sistema_id, v.x FROM planta.Sistemas s CROSS JOIN #w w CROSS APPLY (VALUES (w.mi), (w.mf)) v(x) WHERE s.tipo = 'transporte' AND v.x > @d AND v.x < @h`}
      UNION SELECT w.sistema_id, b.x FROM (SELECT * FROM #wl UNION ALL SELECT * FROM #wc) w CROSS APPLY (VALUES (w.ini), (w.fin)) b(x) WHERE b.x > @d AND b.x < @h) p;
${sqlDiasCalculados('CAST(@d AS DATE)', 'CAST(@h AS DATE)')}${SQL_MARCHA_CORTES}
SELECT ln.numero AS linea, CAST(SUM(s.wh) / 1000.0 AS DECIMAL(14, 3)) AS kwh
FROM #s s JOIN planta.Sistemas ln ON ln.sistema_id = s.sistema_id WHERE s.ini >= @a AND s.ini < @b GROUP BY ln.numero;

SELECT w.lote_id, CAST(SUM(s.wh) / 1000.0 AS DECIMAL(14, 3)) AS kwh
FROM #wl w JOIN #s s ON s.sistema_id = w.sistema_id AND s.ini >= w.ini AND s.ini < w.fin AND s.ini >= @a AND s.ini < @b
GROUP BY w.lote_id;

SELECT w.lote_id, eq.codigo AS cero, CAST(SUM(s.wh) / 1000.0 AS DECIMAL(12, 3)) AS kwh, SUM(s.seg) AS seg_marcha
FROM #wc w
JOIN #s s ON s.sistema_id = w.sistema_id AND s.ini >= w.ini AND s.ini < w.fin
JOIN planta.Equipos eq ON eq.equipo_num = s.equipo_num
JOIN planta.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num AND te.grupo = 'CERO'
GROUP BY w.lote_id, eq.codigo;${nv === 0 ? '' : `
-- CEROS por ventana (#w: k = lote): los que marcharon en las corridas del lote, por su sistema, en los meses de la ventana; su marcha en ella, por cualquier inversor
SELECT DISTINCT w.k, s.equipo_num INTO #c
FROM #w w
JOIN #wc c ON c.lote_id = w.k
JOIN #s s ON s.sistema_id = c.sistema_id AND s.ini >= c.ini AND s.ini < c.fin AND s.ini >= w.mi AND s.ini < w.mf
JOIN planta.Equipos eq ON eq.equipo_num = s.equipo_num
JOIN planta.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num AND te.grupo = 'CERO';
${SQL_MARCHA_VENTANAS}
SELECT v.k AS lote_id, eq.codigo AS cero, SUM(v.wh) AS energia_wh, SUM(v.seg) AS seg_marcha
FROM #v v JOIN planta.Equipos eq ON eq.equipo_num = v.equipo_num
GROUP BY v.k, eq.codigo;`}`;

const SQL_TRAMOS_LOTE = `
SELECT t.numero, f.codigo AS formato, t.inicio_real, t.fin_real
FROM produccion.CorridasLote t LEFT JOIN produccion.Formatos f ON f.formato_id = t.formato_id
WHERE t.lote_id = @lote_id ORDER BY t.numero`;

// Detalle de CEROS del lote en UN lote de SQL: [0] CEROS del lote (corridas reales recortadas a los meses pedidos, por el sistema del lote; con los filtros de
// la lista) y, solo con ventana: [1] marcha por CERO en ella (cualquier inversor) con su caja, [2] kWh por día.
// [0] y [1] usan el resumen diario en los días completos; [2] va por día de Colombia (UTC-5), que no coincide con el día UTC del resumen: sale de las lecturas.
const sqlDetalleCeros = (conVentana: boolean) => `
SET NOCOUNT ON;
DECLARE @mi DATETIME2(3) = DATEADD(HOUR, 5, CAST(@mes_desde AS DATETIME2(3))), @mf DATETIME2(3) = DATEADD(HOUR, 5, CAST(DATEADD(MONTH, 1, @mes_hasta) AS DATETIME2(3)));
${sqlDiasCalculados('@mes_desde', 'CAST(@mf AS DATE)')}
SELECT ROW_NUMBER() OVER (ORDER BY c.ini) AS n, c.sistema_id, c.ini, c.fin INTO #seg
FROM (SELECT l.sistema_id,
             CASE WHEN t.inicio_real > @mi THEN CAST(t.inicio_real AS DATETIME2(3)) ELSE @mi END AS ini,
             CASE WHEN COALESCE(t.fin_real, SYSUTCDATETIME()) < @mf THEN CAST(COALESCE(t.fin_real, SYSUTCDATETIME()) AS DATETIME2(3)) ELSE @mf END AS fin
      FROM produccion.CorridasLote t JOIN produccion.Lotes l ON l.lote_id = t.lote_id
      WHERE t.lote_id = @lote_id AND t.inicio_real IS NOT NULL) c
WHERE c.fin > c.ini;
${SQL_MARCHA_CORTES}
SELECT s.equipo_num, eq.codigo AS equipo_codigo, CAST(SUM(s.wh) / 1000.0 AS DECIMAL(12, 3)) AS kwh, SUM(s.seg) AS seg_marcha INTO #f
FROM #s s
JOIN planta.Equipos eq ON eq.equipo_num = s.equipo_num
JOIN planta.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num AND te.grupo = 'CERO'
GROUP BY s.equipo_num, eq.codigo;

SELECT @lote_id AS lote_id, f.equipo_codigo AS cero, SUM(f.kwh) AS kwh, SUM(CAST(f.seg_marcha AS BIGINT)) AS seg_marcha
FROM #f f
WHERE EXISTS (SELECT 1 FROM produccion.Lotes l WHERE l.lote_id = @lote_id AND l.cancelado_en IS NULL
              AND COALESCE(l.inicio_real, l.inicio_prog) < @fin
              AND (COALESCE(l.fin_real, l.fin_prog) IS NULL OR COALESCE(l.fin_real, l.fin_prog) > @ini))
GROUP BY f.equipo_codigo;
${conVentana ? `
SELECT 0 AS k, @desde AS a, @hasta AS b INTO #w;
SELECT 0 AS k, equipo_num INTO #c FROM #f;
${SQL_MARCHA_VENTANAS}
SELECT x.equipo_num, x.caja_codigo INTO #cx FROM red.conexion_en_instante(@hasta) x;
SELECT c.equipo_codigo AS cero, cx.caja_codigo AS caja, SUM(l.wh) AS energia_wh, SUM(l.seg) AS seg_marcha, SUM(l.arr) AS arranques
FROM #f c
LEFT JOIN #v l ON l.equipo_num = c.equipo_num
OUTER APPLY (SELECT TOP 1 x.caja_codigo FROM #cx x WHERE x.equipo_num = c.equipo_num) cx
GROUP BY c.equipo_codigo, cx.caja_codigo;

SELECT CONVERT(CHAR(10), DATEADD(HOUR, -5, l.instante), 23) AS dia, SUM(CAST(l.energia_wh AS BIGINT)) AS energia_wh
FROM #f c
JOIN red.LecturasInversor5Min l ON l.equipo_num = c.equipo_num AND l.instante >= @desde AND l.instante < @hasta
GROUP BY CONVERT(CHAR(10), DATEADD(HOUR, -5, l.instante), 23)` : ''}`;

// Día Colombia (UTC-5). m² = piezas × área del tramo vigente en la lectura (si no hay tramo, área del formato del lote)
const SQL_DIAS_PIEZAS = `
SELECT CONVERT(CHAR(10), DATEADD(HOUR, -5, lp.instante), 23) AS dia, SUM(CAST(lp.piezas AS FLOAT)) AS piezas,
       SUM(CASE WHEN lp.piezas > 0 THEN 1 ELSE 0 END) AS lecturas_con_piezas,
       SUM(CAST(lp.piezas AS FLOAT) * COALESCE(t.area_m2, fl.area_m2)) AS m2
FROM red.LecturasNodo5Min lp
JOIN produccion.Lotes lo ON lo.lote_id = @lote_id
JOIN planta.Sistemas s ON s.sistema_id = lo.sistema_id AND s.numero = @linea
JOIN red.Cajas ci ON ci.caja_num = lp.caja_num AND ci.sistema_id = s.sistema_id AND ci.sensor_piezas = 1
OUTER APPLY (SELECT TOP 1 tr.area_m2 FROM produccion.CorridasLote tr
             WHERE tr.lote_id = @lote_id AND tr.inicio_real <= lp.instante AND (tr.fin_real IS NULL OR tr.fin_real > lp.instante)
             ORDER BY tr.numero DESC) t
OUTER APPLY (SELECT f.area_m2 FROM produccion.Lotes l JOIN produccion.Formatos f ON f.formato_id = l.formato_id WHERE l.lote_id = @lote_id) fl
WHERE lp.instante >= @desde AND lp.instante < @hasta
GROUP BY CONVERT(CHAR(10), DATEADD(HOUR, -5, lp.instante), 23)`;

// Piezas del lote entero ([@ini, @fin)) y las de la ventana [@desde, @hasta): misma fuente (LecturasNodo5min de las cajas con sensor de la línea del lote)
// que SQL_DIAS_PIEZAS. Sirve para repartir los m² del cierre entre períodos.
const SQL_PIEZAS_LOTE = `
SELECT SUM(CAST(lp.piezas AS FLOAT)) AS piezas_lote,
       SUM(CASE WHEN lp.instante >= @desde AND lp.instante < @hasta THEN CAST(lp.piezas AS FLOAT) END) AS piezas_ventana,
       SUM(CASE WHEN lp.instante < @hasta THEN CAST(lp.piezas AS FLOAT) END) AS piezas_hasta,
       SUM(CASE WHEN lp.instante >= @desde AND lp.instante < @hasta AND lp.piezas > 0 THEN 1 ELSE 0 END) AS lecturas_ventana
FROM red.LecturasNodo5Min lp
JOIN produccion.Lotes lo ON lo.lote_id = @lote_id
JOIN planta.Sistemas s ON s.sistema_id = lo.sistema_id AND s.numero = @linea
JOIN red.Cajas ci ON ci.caja_num = lp.caja_num AND ci.sistema_id = s.sistema_id AND ci.sensor_piezas = 1
WHERE lp.instante >= @ini AND lp.instante < @fin`;

type Entradas = Record<string, Date | number>;
const TIPO_MES = new Set(['mes', 'mes_desde', 'mes_hasta']);

async function consulta<T>(texto: string, entradas: Entradas): Promise<T[]> {
  try {
    const rq = new sql.Request();
    for (const [k, v] of Object.entries(entradas)) {
      if (v instanceof Date) rq.input(k, TIPO_MES.has(k) ? sql.Date : sql.DateTime2(3), v);
      else rq.input(k, sql.Int, v);
    }
    return (await rq.query(texto)).recordset as unknown as T[];
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}

export async function leerInicioUltimoLote(ahora: Date): Promise<Date | null> {
  return (await consulta<{ inicio: Date }>(SQL_ULTIMO_LOTE, { ahora }))[0]?.inicio ?? null;
}
export async function leerLote(lote_id: number): Promise<VistaFilaLote | null> {
  return (await consulta<VistaFilaLote>(SQL_LOTE, { lote_id }))[0] ?? null;
}
const mesesEntre = (desde: Date, hasta: Date): Date[] => {
  const r: Date[] = [];
  for (let m = new Date(Date.UTC(desde.getUTCFullYear(), desde.getUTCMonth(), 1)); m.getTime() <= hasta.getTime(); m = new Date(Date.UTC(m.getUTCFullYear(), m.getUTCMonth() + 1, 1))) r.push(m);
  return r;
};

/**
 * CEROS por lote (solo los de `loteIds`) sumando los meses [mes_desde, mes_hasta]. Una consulta por lote y mes en paralelo; la suma se hace en
 * milesimas enteras (kwh es DECIMAL(12,3)) para dar exactamente el valor que daba SUM en SQL.
 */
export interface LecturasPeriodo { lineas: { linea: number; kwh: number | null }[]; lotes: { lote_id: number; kwh: number | null }[]; ceros: FilaCeroLote[]; cerosVentana: FilaCeroVentana[] }
/**
 * CEROS de `loteIds` en [desde, hasta) (meses completos), kWh por línea y por lote en `ventana` (dentro de ellos) y, para cada lote de `ventanasCeros`
 * (incluido en `loteIds`), sus CEROS en su ventana exacta. Todo en una sola consulta.
 */
export async function leerLecturasPeriodo(desde: Date, hasta: Date, ahora: Date, loteIds: number[], ventana = { desde, hasta }, ventanasCeros: VentanaCeros[] = []): Promise<LecturasPeriodo> {
  const ids = [...new Set(loteIds)];
  try {
    const rq = new sql.Request();
    rq.input('desde', sql.DateTime2(3), desde);
    rq.input('hasta', sql.DateTime2(3), hasta);
    rq.input('ahora', sql.DateTime2(3), ahora);
    rq.input('vd', sql.DateTime2(3), ventana.desde);
    rq.input('vh', sql.DateTime2(3), ventana.hasta);
    ids.forEach((id, k) => rq.input(`l${k}`, sql.Int, id));
    ventanasCeros.forEach((v, i) => {
      rq.input(`wk${i}`, sql.Int, v.lote_id);
      rq.input(`wa${i}`, sql.DateTime2(3), v.desde);
      rq.input(`wb${i}`, sql.DateTime2(3), v.hasta);
      rq.input(`wi${i}`, sql.DateTime2(3), v.mesDesde);
      rq.input(`wf${i}`, sql.DateTime2(3), v.mesHasta);
    });
    const rs = (await rq.query(sqlLecturasPeriodo(ids.length, ventanasCeros.length))).recordsets as unknown as unknown[][];
    return { lineas: (rs[0] ?? []) as LecturasPeriodo['lineas'], lotes: (rs[1] ?? []) as LecturasPeriodo['lotes'], ceros: (rs[2] ?? []) as FilaCeroLote[], cerosVentana: (rs[3] ?? []) as FilaCeroVentana[] };
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}
export interface DetalleCeros { cerosLote: FilaCeroLote[]; ceros: FilaCeroPeriodo[]; diasKwh: FilaDiaKwh[] }
export async function leerDetalleCeros(
  lote_id: number, mes_desde: Date, mes_hasta: Date, ini: Date, fin: Date, ventana: { desde: Date; hasta: Date } | null,
): Promise<DetalleCeros> {
  try {
    const rq = new sql.Request();
    rq.input('lote_id', sql.Int, lote_id);
    rq.input('mes_desde', sql.Date, mes_desde);
    rq.input('mes_hasta', sql.Date, mes_hasta);
    rq.input('ini', sql.DateTime2(3), ini);
    rq.input('fin', sql.DateTime2(3), fin);
    rq.input('desde', sql.DateTime2(3), ventana?.desde ?? new Date(0));
    rq.input('hasta', sql.DateTime2(3), ventana?.hasta ?? new Date(0));
    const r = await rq.query(sqlDetalleCeros(ventana !== null));
    const rs = r.recordsets as unknown as unknown[][];
    return { cerosLote: rs[0] as FilaCeroLote[], ceros: (rs[1] ?? []) as FilaCeroPeriodo[], diasKwh: (rs[2] ?? []) as FilaDiaKwh[] };
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}
export const leerTramosLote = (lote_id: number) => consulta<FilaTramoLote>(SQL_TRAMOS_LOTE, { lote_id });
export const leerDiasPiezas = (lote_id: number, linea: number, desde: Date, hasta: Date) =>
  consulta<FilaDiaPiezas>(SQL_DIAS_PIEZAS, { lote_id, linea, desde, hasta });
export async function leerPiezasLote(lote_id: number, linea: number, ini: Date, fin: Date, desde: Date, hasta: Date): Promise<FilaPiezasLote> {
  return (await consulta<FilaPiezasLote>(SQL_PIEZAS_LOTE, { lote_id, linea, ini, fin, desde, hasta }))[0] ?? { piezas_lote: null, piezas_ventana: null, piezas_hasta: null, lecturas_ventana: null };
}
export const leerLotes = (ini: Date, fin: Date) => consulta<VistaFilaLote>(SQL_LOTES, { ini, fin });
/** Lotes del programa más los FUERA_PROGRAMA que arrancan en el mes (mes = primer día, Date UTC) */
export const leerLotesPrograma = (programa_id: number, mes: Date) => consulta<VistaFilaLote>(SQL_LOTES_PROGRAMA, { programa_id, mes });
export const leerLotesHeredados = (mes: Date) => consulta<VistaFilaLote & { programa_id: number | null; mes_origen: Date }>(SQL_LOTES_HEREDADOS, { mes });
export async function leerCatalogo(): Promise<{ productos: { id: number; nombre: string; formatos: number[] }[]; formatos: { id: number; nombre: string; area: number | null }[] }> {
  const [prods, pf, formatos] = await Promise.all([
    consulta<{ id: number; nombre: string }>(SQL_PRODUCTOS, {}),
    consulta<{ producto_id: number; formato_id: number }>(SQL_PRODUCTO_FORMATOS, {}),
    consulta<{ id: number; nombre: string; area: number | null }>(SQL_FORMATOS, {}),
  ]);
  const productos = prods.map((p) => ({ ...p, formatos: pf.filter((x) => x.producto_id === p.id).map((x) => x.formato_id) }));
  return { productos, formatos };
}
/** Lotes PROGRAMADO de todas las líneas que arrancan en [ini, fin) */
export const leerSiguientesMes = (ini: Date, fin: Date) => consulta<VistaFilaLote>(SQL_SIGUIENTES_MES, { ini, fin });
export const leerLoteMes = (mes_desde: Date, mes_hasta: Date) => consulta<FilaLoteMes>(SQL_LOTE_MES, { mes_desde, mes_hasta });
export const leerCierres = () => consulta<FilaCierre>(SQL_CIERRES, {});
export const leerM2Abiertos = () => consulta<{ lote_id: number; m2: number | null }>(SQL_M2_ABIERTOS, {});
export const leerTramosM2 = (ini: Date, fin: Date) => consulta<FilaTramoM2>(SQL_TRAMOS_M2, { ini, fin });
// m² digitados al cerrar (■), guardados en la corrida; por lote, sin ventana de fechas (un cierre sin piezas no tiene inicio real)
const SQL_M2_CORRIDAS = `
SELECT t.lote_id, SUM(t.m2_primera) AS primera, SUM(t.m2_segunda) AS segunda, SUM(t.m2_rotura) AS rotura
FROM produccion.CorridasLote t WHERE t.m2_guardado_en IS NOT NULL GROUP BY t.lote_id`;
export const leerM2Corridas = () => consulta<FilaTramoM2>(SQL_M2_CORRIDAS, {});
export const leerCalendario = (ini: Date, fin: Date) => consulta<FilaCalendario>(SQL_CALENDARIO, { ini, fin });
export const leerPiezas = (desde: Date, hasta: Date) => consulta<FilaPiezas>(SQL_PIEZAS, { desde, hasta });
export async function leerPrograma(mes: Date): Promise<FilaPrograma | null> {
  return (await consulta<FilaPrograma>(SQL_PROGRAMA, { mes }))[0] ?? null;
}
/** mes = primer día del mes (Date a medianoche UTC) */
export async function mesCerrado(mes: Date): Promise<boolean> {
  const f = await consulta<{ cerrado: number }>(SQL_MES_CERRADO, { mes });
  return Boolean(f[0]?.cerrado);
}
