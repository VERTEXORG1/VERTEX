import sql from 'mssql';
import { errorDeBase } from '../equipos/equipos.service';
import { traducir } from '../admin-planta/admin-planta.db';
import { FILA_EXACTA, sqlDiasCalculados } from '../../shared/resumenDiario';

/*
 * Mantenimiento: solo SELECT, todo parametrizado.
 * - CEROS = planta.Equipos de un tipo con TiposEquipo.grupo = 'CERO'. Ciclo calculado al corte (no usa mantenimiento.CicloEquipo, que fija el inicio en «ahora»).
 * - Horas: red.LecturasInversor5Min.seg_marcha atribuidas por sonda (equipo_num); llegada = instante + atraso_min.
 *   Se filtra por `instante` con un colchon hacia atras (MARGEN_ATRASO_MIN) y luego se afina por llegada.
 *   Los dias UTC enteros ya calculados salen de planta.ResumenDiarioEquipo (ver sqlPartir).
 * - Ubicacion al corte: planta.MovimientosEquipo con ubicacion_id (ubicacion) y red.conexion_en_instante(@corte) (sistema/caja).
 * - Plan: mantenimiento.PlanesMantenimiento tiene una fila por base; los dias salen del plan CALENDARIO y las horas del plan HORAS (equipo manda sobre tipo).
 */

export const MARGEN_ATRASO_MIN = 1440;

/** Dias de [desde, hasta], hasta 10000 (expresiones DATE de SQL). */
const DIGITOS = '(VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9))';
const sqlCalendario = (desde: string, hasta: string) => `(SELECT DATEADD(DAY, a.n + 10 * b.n + 100 * c.n + 1000 * d.n, ${desde}) AS fecha
      FROM ${DIGITOS} a(n) CROSS JOIN ${DIGITOS} b(n) CROSS JOIN ${DIGITOS} c(n) CROSS JOIN ${DIGITOS} d(n)
      WHERE a.n + 10 * b.n + 100 * c.n + 1000 * d.n <= DATEDIFF(DAY, ${desde}, ${hasta}))`;

/*
 * #td(equipo_num, a, b): (equipo, dia) de [desde, hasta] donde puede haber lecturas atrasadas: las filas del resumen que las tienen y los dias
 * sin calcular. Evita recorrer 22 dias de lecturas (atraso_min es smallint) buscando atrasos que el resumen ya dice que no hay.
 */
const sqlDiasConAtraso = (desde: string, hasta: string) => `
${sqlDiasCalculados(desde, hasta, '#dt')}
SELECT c.fecha INTO #dn FROM ${sqlCalendario(desde, hasta)} c WHERE NOT EXISTS (SELECT 1 FROM #dt d WHERE d.fecha = c.fecha) OPTION (MAXDOP 1);
SELECT z.equipo_num, CAST(z.fecha AS DATETIME2(3)) AS a, DATEADD(DAY, 1, CAST(z.fecha AS DATETIME2(3))) AS b INTO #td
FROM (SELECT r.equipo_num, r.fecha FROM planta.ResumenDiarioEquipo r JOIN #dt d ON d.fecha = r.fecha WHERE r.lecturas_tarde > 0 OR r.lecturas_tarde IS NULL
      UNION ALL
      SELECT e.equipo_num, c.fecha FROM #dn c CROSS JOIN planta.Equipos e) z
OPTION (MAXDOP 1);
`;

/*
 * Parte cada rango de #rg(k, equipo_num, ini, fin, desde, tope): cuenta lo que LLEGA en [ini, fin) mirando instantes en [desde, tope).
 *  #a (k, equipo_num, fecha, inversor_num, seg): dias UTC enteros dentro de [ini, fin) con fila exacta (sin atrasadas, llegada = instante).
 *  #tr(k, equipo_num, a, b): tramos de instantes que se leen de las lecturas, disjuntos de #a: dias sin calcular, filas no exactas
 *  (tambien las del colchon anterior a ini) y los dias de borde. Un dia calculado sin fila no tiene lecturas.
 * `extra`: condicion adicional sobre la fila `r` para poder usarla.
 */
const sqlPartir = (extra = '1 = 1') => `
DECLARE @d0 DATE, @d1 DATE;
SELECT @d0 = CAST(MIN(desde) AS DATE), @d1 = CAST(MAX(tope) AS DATE) FROM #rg;
${sqlDiasCalculados('@d0', '@d1')}
SELECT c.fecha INTO #sc FROM ${sqlCalendario('@d0', '@d1')} c
WHERE NOT EXISTS (SELECT 1 FROM #dc d WHERE d.fecha = c.fecha)
OPTION (MAXDOP 1);

SELECT g.k, g.equipo_num, r.fecha, r.inversor_num, CAST(r.seg_marcha_unica AS BIGINT) AS seg
INTO #a
FROM #rg g
JOIN planta.ResumenDiarioEquipo r ON r.equipo_num = g.equipo_num AND r.fecha >= CAST(g.ini AS DATE) AND r.fecha <= CAST(g.fin AS DATE)
JOIN #dc d ON d.fecha = r.fecha
WHERE ${FILA_EXACTA} AND ${extra}
  AND CAST(r.fecha AS DATETIME2(3)) >= g.ini AND DATEADD(DAY, 1, CAST(r.fecha AS DATETIME2(3))) <= g.fin;

SELECT g.k, g.equipo_num,
       CASE WHEN CAST(x.fecha AS DATETIME2(3)) > g.desde THEN CAST(x.fecha AS DATETIME2(3)) ELSE g.desde END AS a,
       CASE WHEN DATEADD(DAY, 1, CAST(x.fecha AS DATETIME2(3))) < g.tope THEN DATEADD(DAY, 1, CAST(x.fecha AS DATETIME2(3))) ELSE g.tope END AS b
INTO #tr
FROM #rg g
CROSS APPLY (
  SELECT s.fecha FROM #sc s WHERE s.fecha >= CAST(g.desde AS DATE) AND s.fecha <= CAST(g.tope AS DATE)
  UNION
  SELECT r.fecha FROM planta.ResumenDiarioEquipo r JOIN #dc d ON d.fecha = r.fecha
  WHERE r.equipo_num = g.equipo_num AND r.fecha >= CAST(g.desde AS DATE) AND r.fecha <= CAST(g.tope AS DATE)
    AND CASE WHEN ${FILA_EXACTA} AND ${extra} THEN 0 ELSE 1 END = 1
  UNION
  SELECT CAST(v.t AS DATE) FROM (VALUES (g.ini), (g.fin)) v(t) WHERE v.t > CAST(CAST(v.t AS DATE) AS DATETIME2(3))
) x;
`;

export interface FilaCiclo {
  equipo_num: number;
  codigo: string;
  prev_ultimo: Date | null;
  n_reinicios: number;
  primera: Date | null;
  /** Ultima llegada antes del corte: los «ultimos 7 dias con datos» terminan ahi. */
  ultima: Date | null;
  plan_cada_dias: number | null;
  plan_cada_horas: number | null;
  plan_desde: Date | null;
  seg_ciclo: number | null;
  /** Casos PENDIENTES (CambiosEstado) del equipo detectados antes del corte. */
  pendientes: number;
  /** fecha_ultima_sap (S) de la orden SAP mas reciente con carga CONFIRMADA, a medianoche de Colombia (05:00Z); null si no hay o si S >= corte. */
  sap_ultima?: Date | null;
  /** fecha_programada_sap (05:00Z) de esa orden si sigue abierta (y S existe); si no, null. */
  sap_abierta_prog?: Date | null;
  /** PREVENTIVO_TOLERANCIA_DIAS vigente al corte (7 si no hay parametro). */
  tolerancia_dias?: number | null;
}
export interface FilaUbicacion {
  equipo_num: number;
  codigo: string;
  lugar_nombre: string | null;
  lugar_linea: number | null;
  conn_linea_codigo: string | null;
  caja_codigo: string | null;
  rol: string | null;
}
export interface FilaOrden {
  intervencion_num: number;
  numero_sap: string | null;
  cero: string | null;
  tipo: string | null;
  estado: string | null;
  lugar: string | null;
  trabajo_min: number | null;
  fecha_inicio: Date | null;
  fecha_fin: Date | null;
  retirado_en: Date | null;
  llegada_lugar_en: Date | null;
  regreso_en: Date | null;
  espera_repuesto_min: number | null;
  prioridad: string | null;
  equipo_num?: number | null;
  especialidad?: string | null;
  fecha_programada_sap?: Date | null;
  fecha_ultima_sap?: Date | null;
  horas_reales_al_ejecutar?: number | null;
  /** 1 si la orden toca el periodo consultado (regla de solape). */
  en_periodo?: number | boolean | null;
}
export interface FilaRepuestoBd {
  codigo: string;
  nombre: string;
  tipo_componente: string | null;
  usados: number | null;
  sin_existencia: number | null;
  intervenciones_mes: number;
}
export interface FilaPersonalBd {
  codigo: string;
  rol: string | null;
  especialidad: string | null;
}
export interface FilaHorasMes {
  equipo_num: number;
  codigo: string;
  seg: number;
  /** Linea donde estaba el CERO al leerse (D-07): una fila por CERO y linea; null = fuera de linea */
  linea?: number | null;
}
export interface FilaFallaMes {
  equipo_num: number | null;
  fallas: number;
  /** Linea donde estaba el CERO al empezar el paro (D-07) */
  linea?: number | null;
}
export interface FilaMttr {
  equipo_num: number | null;
  horas: number;
  /** COALESCE(regreso_en, fecha_fin) */
  fin?: Date;
}
export interface FilaCausa {
  codigo: string;
  nombre: string;
  fallas: number;
}
export interface FilaPreventivo {
  equipo_num: number | null;
  fecha_fin: Date;
  fecha_programada: Date | null;
  fecha_ultima_sap: Date | null;
  prev_fin: Date | null;
  cada_dias: number | null;
  plan_desde: Date | null;
}

const OFFSET_COLOMBIA_H = 5;
const SQL_CICLOS = `
SET NOCOUNT ON;
DECLARE @tol INT = ISNULL((SELECT TOP 1 TRY_CAST(valor AS INT) FROM sistema.Parametros
                           WHERE clave = 'PREVENTIVO_TOLERANCIA_DIAS' AND ambito = 'GLOBAL' AND vigente_desde <= @corte AND (vigente_hasta IS NULL OR vigente_hasta > @corte)
                           ORDER BY vigente_desde DESC), 7);
-- #p0: primera lectura y ultima con atraso 0 (dos busquedas por indice por CERO). #p1: ultima llegada de las lecturas con atraso <> 0, que solo importan
-- si su llegada supera a u0, o sea instante >= u0 - 32768 min (atraso_min es smallint); solo se buscan en los dias que las tienen (#td).
SELECT e.equipo_num,
       (SELECT TOP 1 l.instante FROM red.LecturasInversor5Min l WHERE l.equipo_num = e.equipo_num AND l.instante < @corte ORDER BY l.instante) AS primera,
       (SELECT TOP 1 l.instante FROM red.LecturasInversor5Min l WHERE l.equipo_num = e.equipo_num AND l.instante < @corte AND l.atraso_min = 0 ORDER BY l.instante DESC) AS u0
INTO #p0
FROM planta.Equipos e
JOIN planta.TiposEquipo te ON te.tipo_equipo_num = e.tipo_equipo_num AND te.grupo = 'CERO' /*EQ*/;

DECLARE @t0 DATE = (SELECT CAST(MIN(COALESCE(DATEADD(MINUTE, -32768, u0), primera)) AS DATE) FROM #p0), @t1 DATE = CAST(@corte AS DATE);
${sqlDiasConAtraso('@t0', '@t1')}
SELECT p0.equipo_num, MAX(x.u1) AS u1
INTO #p1
FROM #p0 p0
JOIN #td t ON t.equipo_num = p0.equipo_num
CROSS APPLY (SELECT MAX(DATEADD(MINUTE, l.atraso_min, l.instante)) AS u1
             FROM red.LecturasInversor5Min l WITH (FORCESEEK)
             WHERE l.equipo_num = t.equipo_num AND l.instante >= t.a AND l.instante < t.b AND l.instante < @corte AND l.atraso_min <> 0
               AND (p0.u0 IS NULL OR l.instante >= DATEADD(MINUTE, -32768, p0.u0))
               AND DATEADD(MINUTE, l.atraso_min, l.instante) < @corte) x
GROUP BY p0.equipo_num;

WITH eq AS (
  SELECT e.equipo_num, e.codigo, e.tipo_equipo_num
  FROM planta.Equipos e
  JOIN planta.TiposEquipo te ON te.tipo_equipo_num = e.tipo_equipo_num AND te.grupo = 'CERO' /*EQ*/
), base AS (
  SELECT eq.equipo_num, eq.codigo,
         pv.ultimo AS prev_ultimo, ISNULL(pv.n, 0) AS n_reinicios,
         pr.primera, pr.ultima,
         pc.cada_dias AS plan_cada_dias, ph.cada_horas AS plan_cada_horas,
         CAST(COALESCE(pc.vigente_desde, ph.vigente_desde) AS DATETIME2(3)) AS plan_desde,
         CASE WHEN sp.ultima < @corte THEN sp.ultima END AS sap_ultima,
         CASE WHEN sp.ultima < @corte AND sp.abierta = 1 THEN sp.prog END AS sap_abierta_prog
  FROM eq
  OUTER APPLY (SELECT MAX(COALESCE(i.fecha_corte_ciclo, i.fecha_fin)) AS ultimo, COUNT(*) AS n
               FROM mantenimiento.Intervenciones i
               WHERE i.equipo_num = eq.equipo_num AND i.clase = 'PREVENTIVO' AND i.reinicia_ciclo = 1
                 AND COALESCE(i.fecha_corte_ciclo, i.fecha_fin) < @corte) pv
  -- Orden SAP del CERO con carga CONFIRMADA (sin anuladas): la abierta que vence primero; sin abiertas, la cerrada mas reciente.
  -- S = su fecha_ultima_sap, a medianoche de Colombia (05:00Z).
  OUTER APPLY (SELECT TOP 1 DATEADD(HOUR, ${OFFSET_COLOMBIA_H}, CAST(i.fecha_ultima_sap AS DATETIME2(3))) AS ultima,
                            DATEADD(HOUR, ${OFFSET_COLOMBIA_H}, CAST(i.fecha_programada_sap AS DATETIME2(3))) AS prog, o.abierta
               FROM mantenimiento.Intervenciones i
               JOIN mantenimiento.CargasOrdenesMantenimiento cg ON cg.carga_id = i.carga_id AND cg.estado = 'CONFIRMADO'
               CROSS APPLY (SELECT CASE WHEN i.estado = 'CERRADA' THEN 0 ELSE 1 END AS abierta) o
               WHERE i.equipo_num = eq.equipo_num AND i.fecha_programada_sap IS NOT NULL AND i.estado <> 'ANULADA'
                 AND DATEADD(HOUR, ${OFFSET_COLOMBIA_H}, CAST(i.fecha_ultima_sap AS DATETIME2(3))) < @corte
               ORDER BY o.abierta DESC, CASE WHEN o.abierta = 1 THEN i.fecha_programada_sap END, i.fecha_programada_sap DESC, i.intervencion_num DESC) sp
  -- primera/ultima sin recorrer toda la tabla con DATEADD por fila: las lecturas con atraso_min = 0 (llegada = instante) salen de dos busquedas por indice;
  -- las de atraso_min <> 0 solo importan si su llegada supera a u0, o sea instante >= u0 - 32768 min (atraso_min es smallint).
  OUTER APPLY (SELECT p0.primera,
                      CASE WHEN p0.u0 IS NULL THEN p1.u1 WHEN p1.u1 IS NULL THEN p0.u0 WHEN p1.u1 > p0.u0 THEN p1.u1 ELSE p0.u0 END AS ultima
               FROM #p0 p0 LEFT JOIN #p1 p1 ON p1.equipo_num = p0.equipo_num
               WHERE p0.equipo_num = eq.equipo_num) pr
  OUTER APPLY (SELECT TOP 1 p.cada_dias, p.vigente_desde FROM mantenimiento.PlanesMantenimiento p
               WHERE p.base = 'CALENDARIO' AND (p.equipo_num = eq.equipo_num OR (p.equipo_num IS NULL AND p.tipo_equipo_num = eq.tipo_equipo_num))
                 AND p.vigente_desde <= CAST(@corte AS DATE) AND (p.vigente_hasta IS NULL OR p.vigente_hasta >= CAST(@corte AS DATE))
               ORDER BY CASE WHEN p.equipo_num IS NOT NULL THEN 0 ELSE 1 END, p.vigente_desde DESC) pc
  OUTER APPLY (SELECT TOP 1 p.cada_horas, p.vigente_desde FROM mantenimiento.PlanesMantenimiento p
               WHERE p.base = 'HORAS' AND (p.equipo_num = eq.equipo_num OR (p.equipo_num IS NULL AND p.tipo_equipo_num = eq.tipo_equipo_num))
                 AND p.vigente_desde <= CAST(@corte AS DATE) AND (p.vigente_hasta IS NULL OR p.vigente_hasta >= CAST(@corte AS DATE))
               ORDER BY CASE WHEN p.equipo_num IS NOT NULL THEN 0 ELSE 1 END, p.vigente_desde DESC) ph
), ini AS (
  -- ciclo_inicio = vertexInicio (misma regla que calcularCero): con preventivo P y sin S posterior a P + tolerancia arranca en P; con S, en max(S, primera).
  SELECT b.*, CASE WHEN b.prev_ultimo IS NOT NULL AND (b.sap_ultima IS NULL OR b.sap_ultima <= DATEADD(DAY, @tol, b.prev_ultimo)) THEN b.prev_ultimo
                   WHEN b.sap_ultima IS NOT NULL THEN CASE WHEN b.primera IS NOT NULL AND b.primera > b.sap_ultima THEN b.primera ELSE b.sap_ultima END
                   WHEN b.primera IS NOT NULL AND b.plan_desde IS NOT NULL THEN CASE WHEN b.primera > b.plan_desde THEN b.primera ELSE b.plan_desde END
                   WHEN b.primera IS NOT NULL THEN b.primera
                   ELSE b.plan_desde END AS ciclo_inicio
  FROM base b
), lim AS (
  SELECT i.*,
         DATEADD(MINUTE, -${MARGEN_ATRASO_MIN}, CASE WHEN i.ciclo_inicio IS NOT NULL AND i.ciclo_inicio < DATEADD(DAY, -7, ISNULL(i.ultima, @corte)) THEN i.ciclo_inicio ELSE DATEADD(DAY, -7, ISNULL(i.ultima, @corte)) END) AS desde_lect
  FROM ini i
) SELECT * INTO #lim FROM lim;

-- Horas del ciclo: llegada en [ciclo_inicio, corte). Dias enteros del resumen; el resto, de las lecturas (ver sqlPartir).
SELECT 0 AS k, equipo_num, CAST(ciclo_inicio AS DATETIME2(3)) AS ini, @corte AS fin, desde_lect AS desde, DATEADD(MILLISECOND, 1, @corte) AS tope
INTO #rg FROM #lim WHERE ciclo_inicio < @corte;
${sqlPartir()}
-- Un CERO cuenta una vez por instante (MAX de seg_marcha, MIN de atraso_min).
SELECT x.equipo_num, SUM(x.seg) AS seg_ciclo
INTO #s
FROM (
  SELECT equipo_num, seg FROM #a
  UNION ALL
  SELECT tr.equipo_num, t.seg
  FROM #tr tr
  JOIN #rg g ON g.equipo_num = tr.equipo_num
  CROSS APPLY (SELECT l.instante, MAX(CAST(l.seg_marcha AS BIGINT)) AS seg, MIN(l.atraso_min) AS atr
               FROM red.LecturasInversor5Min l WITH (FORCESEEK)
               WHERE l.equipo_num = tr.equipo_num AND l.instante >= tr.a AND l.instante < tr.b
               GROUP BY l.instante) t
  WHERE DATEADD(MINUTE, t.atr, t.instante) >= g.ini AND DATEADD(MINUTE, t.atr, t.instante) < g.fin
) x
GROUP BY x.equipo_num
OPTION (MAX_GRANT_PERCENT = 10);

SELECT i.equipo_num, i.codigo, i.prev_ultimo, i.n_reinicios, i.primera, i.ultima, i.plan_cada_dias, i.plan_cada_horas, i.plan_desde,
       s.seg_ciclo,
       ISNULL(pd.n, 0) AS pendientes, i.sap_ultima, i.sap_abierta_prog, @tol AS tolerancia_dias
FROM #lim i
LEFT JOIN #s s ON s.equipo_num = i.equipo_num
-- Casos PENDIENTES de la bandeja (CambiosEstado sin cerrar, mismo criterio que domains/bandeja) detectados antes del corte.
OUTER APPLY (SELECT COUNT(*) AS n FROM bandeja.AvisosBandeja ce
             WHERE ce.equipo_num = i.equipo_num AND ce.estado = 'PENDIENTE' AND ce.cerrado_en IS NULL
               AND NOT EXISTS (SELECT 1 FROM bandeja.CasosGestion g WHERE g.origen = 'CE' AND g.clave = CAST(ce.cambio_num AS BIGINT) AND g.estado IN ('CERRADO', 'DESCARTADO'))
               AND ce.tipo NOT IN ('LECT_SIN_IDENT', 'CONTROL_RESUMEN') AND ce.detectado_en < @corte) pd
ORDER BY i.codigo
OPTION (MAX_GRANT_PERCENT = 10, USE HINT('ENABLE_PARALLEL_PLAN_PREFERENCE'))`;

const SQL_UBICACIONES = `
SELECT e.equipo_num, e.codigo, lg.nombre AS lugar_nombre, sx.numero AS lugar_linea, c.sistema_codigo AS conn_linea_codigo,
       c.caja_codigo, rl.rol
FROM planta.Equipos e
JOIN planta.TiposEquipo te ON te.tipo_equipo_num = e.tipo_equipo_num AND te.grupo = 'CERO'
OUTER APPLY (SELECT TOP 1 u.ubicacion_id FROM planta.MovimientosEquipo u
             WHERE u.equipo_num = e.equipo_num AND u.ubicacion_id IS NOT NULL
               AND u.desde <= @corte AND (u.hasta IS NULL OR u.hasta > @corte)
             ORDER BY u.desde DESC) u
LEFT JOIN planta.Ubicaciones lg ON lg.ubicacion_id = u.ubicacion_id
LEFT JOIN planta.Sistemas sx ON sx.sistema_id = lg.sistema_id
LEFT JOIN red.conexion_en_instante(@corte) c ON c.equipo_num = e.equipo_num AND c.es_cero = 1
OUTER APPLY (SELECT TOP 1 r.rol FROM planta.AsignacionesEquipo r
             WHERE r.equipo_num = e.equipo_num AND r.rol IS NOT NULL AND r.desde <= @corte AND (r.hasta IS NULL OR r.hasta > @corte)
             ORDER BY r.desde DESC) rl`;

// Mes cerrado = el mes ya tiene su fila COMPILACION en retencion.ArchivosMensuales (antes: CompilacionesMensuales archivado o ResumenMensualEquipo con filas;
// el resumen diario de v2 se llena siempre, por eso ya no sirve de señal de cierre).
const SQL_MES_CERRADO = `
SELECT CASE WHEN EXISTS (SELECT 1 FROM retencion.ArchivosMensuales a WHERE a.tipo = 'COMPILACION' AND a.mes = @mes)
            THEN 1 ELSE 0 END AS cerrado`;

// Todas las ordenes (las mas recientes primero), no solo las del periodo: en_periodo marca las que tocan [desde, hasta). Una orden de una carga que no esta CONFIRMADA no sale.
const SQL_ORDENES = `
SELECT TOP (500) i.intervencion_num, i.numero_sap, i.equipo_num, e.codigo AS cero,
       i.clase AS tipo, i.estado, lg.nombre AS lugar, i.trabajo_min,
       i.fecha_inicio, i.fecha_fin, i.retirado_en, i.llegada_lugar_en, i.regreso_en, i.espera_repuesto_min, i.prioridad,
       i.especialidad, i.fecha_programada_sap, i.fecha_ultima_sap, i.horas_reales_al_ejecutar,
       CASE WHEN COALESCE(i.fecha_inicio, i.retirado_en, i.creado_en) < @hasta
             AND (COALESCE(i.fecha_fin, i.regreso_en) IS NULL OR COALESCE(i.fecha_fin, i.regreso_en) >= @desde) THEN 1 ELSE 0 END AS en_periodo
FROM mantenimiento.Intervenciones i
LEFT JOIN mantenimiento.CargasOrdenesMantenimiento cg ON cg.carga_id = i.carga_id
LEFT JOIN planta.Equipos e ON e.equipo_num = i.equipo_num
LEFT JOIN planta.Ubicaciones lg ON lg.ubicacion_id = i.ubicacion_id
WHERE i.carga_id IS NULL OR cg.estado = 'CONFIRMADO'
ORDER BY COALESCE(i.fecha_inicio, i.retirado_en, i.creado_en) DESC`;

// Horas reales de marcha por orden ya vencida: un rango por (orden, CERO) con el mismo criterio que SQL_HORAS_MES (MAX por instante, llegada dentro del rango).
const SQL_HORAS_HASTA = `
SET NOCOUNT ON;
SELECT j.idx AS k, j.equipo_num, j.desde AS ini, j.hasta AS fin, DATEADD(MINUTE, -${MARGEN_ATRASO_MIN}, j.desde) AS desde, j.hasta AS tope
INTO #rg
FROM OPENJSON(@items) WITH (idx INT '$.idx', equipo_num SMALLINT '$.equipo_num', desde DATETIME2(3) '$.desde', hasta DATETIME2(3) '$.hasta') j
WHERE j.desde < j.hasta;
${sqlPartir()}
SELECT x.idx, SUM(x.seg) AS seg
FROM (
  SELECT k AS idx, seg FROM #a
  UNION ALL
  SELECT tr.k, t.seg
  FROM #tr tr
  JOIN #rg g ON g.k = tr.k
  CROSS APPLY (SELECT l.instante, MAX(CAST(l.seg_marcha AS BIGINT)) AS seg
               FROM red.LecturasInversor5Min l WITH (FORCESEEK)
               WHERE l.equipo_num = tr.equipo_num AND l.instante >= tr.a AND l.instante < tr.b
                 AND DATEADD(MINUTE, l.atraso_min, l.instante) >= g.ini AND DATEADD(MINUTE, l.atraso_min, l.instante) < g.fin
               GROUP BY l.instante) t
) x
GROUP BY x.idx
OPTION (MAX_GRANT_PERCENT = 10)`;

// tipo_componente: el repuesto generico del que es variante (Repuestos absorbio TiposComponente); sin generico, su propio nombre.
const SQL_REPUESTOS = `
SELECT r.codigo, r.nombre, COALESCE(g.nombre, r.nombre) AS tipo_componente, u.usados, u.sin_existencia, m.n AS intervenciones_mes
FROM mantenimiento.Repuestos r
LEFT JOIN mantenimiento.Repuestos g ON g.repuesto_id = r.generico_id
LEFT JOIN (SELECT ir.repuesto_id, SUM(ir.cantidad_usada) AS usados, SUM(CASE WHEN ir.sin_existencia = 1 THEN 1 ELSE 0 END) AS sin_existencia
           FROM mantenimiento.RepuestosIntervencion ir
           JOIN mantenimiento.Intervenciones i ON i.intervencion_num = ir.intervencion_num
           WHERE COALESCE(i.fecha_inicio, i.retirado_en, i.creado_en) >= @mes_desde AND COALESCE(i.fecha_inicio, i.retirado_en, i.creado_en) < @mes_hasta
           GROUP BY ir.repuesto_id) u ON u.repuesto_id = r.repuesto_id
CROSS JOIN (SELECT COUNT(*) AS n FROM mantenimiento.Intervenciones i
            WHERE COALESCE(i.fecha_inicio, i.retirado_en, i.creado_en) >= @mes_desde AND COALESCE(i.fecha_inicio, i.retirado_en, i.creado_en) < @mes_hasta) m
WHERE r.activo = 1
ORDER BY r.codigo`;

// Personal se fundio en seguridad.Usuarios (personal_codigo; rol y especialidad = sistema.Catalogos ROL_PERSONAL / ESPECIALIDAD).
const SQL_PERSONAL = `
SELECT p.personal_codigo AS codigo, rv.nombre AS rol, ev.nombre AS especialidad
FROM seguridad.Usuarios p
LEFT JOIN sistema.Catalogos rv ON rv.catalogo_id = p.rol_personal_id AND rv.catalogo = 'ROL_PERSONAL'
LEFT JOIN sistema.Catalogos ev ON ev.catalogo_id = p.especialidad_id AND ev.catalogo = 'ESPECIALIDAD'
WHERE p.personal_codigo IS NOT NULL AND p.activo = 1
ORDER BY p.personal_codigo`;

// Horas por CERO y linea de un rango. La linea es la del inversor (el menor de cada instante) -> caja -> sistema de transporte, hoy.
// Una fila del resumen solo sirve si sus inversores estan hoy en la misma linea. Rango sin lecturas (purgado): planta.ResumenDiarioEquipo
// (diario, no se purga) por fecha de Colombia; los dias enteros solos perderian el primer dia del rango.
const SQL_HORAS_MES = `
SET NOCOUNT ON;
IF NOT EXISTS (SELECT 1 FROM red.LecturasInversor5Min WHERE instante >= @mes_desde AND instante < @mes_hasta)
BEGIN
  SELECT e.equipo_num, e.codigo, s.numero AS linea, SUM(CAST(r.seg_marcha AS BIGINT)) AS seg
  FROM planta.ResumenDiarioEquipo r
  JOIN planta.Equipos e ON e.equipo_num = r.equipo_num
  JOIN planta.TiposEquipo te ON te.tipo_equipo_num = e.tipo_equipo_num AND te.grupo = 'CERO'
  LEFT JOIN red.Inversores iv ON iv.inversor_num = r.inversor_num
  LEFT JOIN red.Cajas cj ON cj.caja_num = iv.caja_num
  LEFT JOIN planta.Sistemas s ON s.sistema_id = cj.sistema_id AND s.tipo = 'transporte'
  WHERE r.fecha >= CAST(DATEADD(HOUR, -${OFFSET_COLOMBIA_H}, @mes_desde) AS DATE) AND r.fecha < CAST(DATEADD(HOUR, -${OFFSET_COLOMBIA_H}, @mes_hasta) AS DATE)
  GROUP BY e.equipo_num, e.codigo, s.numero;
  RETURN;
END;

SELECT iv.inversor_num, s.numero AS linea
INTO #iv
FROM red.Inversores iv
LEFT JOIN red.Cajas cj ON cj.caja_num = iv.caja_num
LEFT JOIN planta.Sistemas s ON s.sistema_id = cj.sistema_id AND s.tipo = 'transporte';

SELECT 0 AS k, e.equipo_num, @mes_desde AS ini, @mes_hasta AS fin, DATEADD(MINUTE, -${MARGEN_ATRASO_MIN}, @mes_desde) AS desde, @mes_hasta AS tope
INTO #rg
FROM planta.Equipos e
JOIN planta.TiposEquipo te ON te.tipo_equipo_num = e.tipo_equipo_num AND te.grupo = 'CERO';
${sqlPartir(`ISNULL((SELECT CAST(i.linea AS INT) FROM #iv i WHERE i.inversor_num = r.inversor_num), -1) = ISNULL((SELECT CAST(i.linea AS INT) FROM #iv i WHERE i.inversor_num = r.inversor_min_num), -1)`)}
SELECT e.equipo_num, e.codigo, iv.linea, SUM(x.seg) AS seg
FROM (
  SELECT equipo_num, inversor_num, seg FROM #a
  UNION ALL
  -- Una vez por instante: si dos inversores reportan el mismo CERO a la vez, MAX(seg_marcha).
  SELECT tr.equipo_num, t.inversor_num, t.seg
  FROM #tr tr
  CROSS APPLY (SELECT l.instante, MIN(l.inversor_num) AS inversor_num, MAX(CAST(l.seg_marcha AS BIGINT)) AS seg
               FROM red.LecturasInversor5Min l WITH (FORCESEEK)
               WHERE l.equipo_num = tr.equipo_num AND l.instante >= tr.a AND l.instante < tr.b
                 AND DATEADD(MINUTE, l.atraso_min, l.instante) >= @mes_desde AND DATEADD(MINUTE, l.atraso_min, l.instante) < @mes_hasta
               GROUP BY l.instante) t
) x
JOIN planta.Equipos e ON e.equipo_num = x.equipo_num
LEFT JOIN #iv iv ON iv.inversor_num = x.inversor_num
GROUP BY e.equipo_num, e.codigo, iv.linea
ORDER BY e.equipo_num, iv.linea
OPTION (MAX_GRANT_PERCENT = 10)`;

/** Ultimo instante del mes leido sin atraso (una busqueda por indice): casi siempre ya es la ultima llegada. */
const SQL_ULTIMA_SIN_ATRASO = `
SELECT TOP 1 l.instante AS ultima FROM red.LecturasInversor5Min l
WHERE l.instante >= @mes_desde AND l.instante < @mes_hasta AND l.atraso_min = 0 ORDER BY l.instante DESC`;

/** Ultima llegada de la PLANTA (todos los equipos) dentro del mes [mes_desde, mes_hasta). */
const SQL_ULTIMA_LLEGADA = `
-- Las lecturas con atraso_min = 0 (llegada = instante) dan u0 con una sola busqueda por indice; las de atraso_min <> 0 solo pueden superarla
-- si su instante >= u0 - 32768 min (atraso_min es smallint) y solo se buscan en los dias que las tienen (#td). Las de inversor sin equipo no estan
-- en el resumen: se buscan aparte. Sin lecturas de atraso 0 en el mes se revisa todo el mes.
SET NOCOUNT ON;
DECLARE @u0 DATETIME2(3) = (SELECT TOP 1 l.instante FROM red.LecturasInversor5Min l
                            WHERE l.instante >= @mes_desde AND l.instante < @mes_hasta AND l.atraso_min = 0 ORDER BY l.instante DESC);
DECLARE @ini DATETIME2(3) = DATEADD(MINUTE, -${MARGEN_ATRASO_MIN}, @mes_desde);
IF @u0 IS NOT NULL AND DATEADD(MINUTE, -32768, @u0) > @ini SET @ini = DATEADD(MINUTE, -32768, @u0);
DECLARE @t0 DATE = CAST(@ini AS DATE), @t1 DATE = CAST(@mes_hasta AS DATE);
${sqlDiasConAtraso('@t0', '@t1')}
SELECT MAX(t.v) AS ultima
FROM (SELECT @u0 AS v
      UNION ALL
      SELECT MAX(DATEADD(MINUTE, l.atraso_min, l.instante))
      FROM (SELECT equipo_num, a, b FROM #td UNION ALL SELECT NULL, @ini, @mes_hasta) d
      CROSS APPLY (SELECT x.instante, x.atraso_min FROM red.LecturasInversor5Min x WHERE x.equipo_num = d.equipo_num AND x.instante >= d.a AND x.instante < d.b
                   UNION ALL
                   SELECT x.instante, x.atraso_min FROM red.LecturasInversor5Min x WHERE d.equipo_num IS NULL AND x.equipo_num IS NULL AND x.instante >= d.a AND x.instante < d.b) l
      WHERE l.atraso_min <> 0 AND l.instante >= @ini AND l.instante < @mes_hasta
        AND DATEADD(MINUTE, l.atraso_min, l.instante) >= @mes_desde AND DATEADD(MINUTE, l.atraso_min, l.instante) < @mes_hasta) t`;

// linea: la de la ultima lectura del CERO hasta el inicio del paro (misma regla que red.conexion_en_instante);
// paro sin equipo (para la linea completa): la linea del propio paro.
const SQL_FALLAS = `
SELECT p.equipo_num, COALESCE(z.numero, sp.numero) AS linea, COUNT(*) AS fallas
FROM bandeja.Paros p
JOIN bandeja.CausasParo c ON c.causa_id = p.causa_id AND c.es_falla = 1
OUTER APPLY (SELECT TOP 1 s.numero
             FROM red.LecturasInversor5Min li
             JOIN red.Inversores iv ON iv.inversor_num = li.inversor_num
             JOIN red.Cajas cj ON cj.caja_num = iv.caja_num
             LEFT JOIN planta.Sistemas s ON s.sistema_id = cj.sistema_id AND s.tipo = 'transporte'
             WHERE li.equipo_num = p.equipo_num AND li.instante <= p.inicio
             ORDER BY li.instante DESC) z
LEFT JOIN planta.Sistemas sp ON p.equipo_num IS NULL AND sp.sistema_id = p.sistema_id AND sp.tipo = 'transporte'
WHERE p.estado = 'CONFIRMADO' AND p.inicio >= @mes_desde AND p.inicio < @mes_hasta AND (@causa IS NULL OR c.codigo = @causa)
GROUP BY p.equipo_num, COALESCE(z.numero, sp.numero)`;

// Sin regreso_en (la mayoria de los correctivos) cuenta fecha_fin.
const SQL_MTTR = `
SELECT i.equipo_num, DATEDIFF(MINUTE, i.retirado_en, COALESCE(i.regreso_en, i.fecha_fin)) / 60.0 AS horas, COALESCE(i.regreso_en, i.fecha_fin) AS fin
FROM mantenimiento.Intervenciones i
WHERE i.clase = 'CORRECTIVO' AND i.estado = 'CERRADA' AND i.retirado_en IS NOT NULL AND COALESCE(i.regreso_en, i.fecha_fin) IS NOT NULL
  AND COALESCE(i.regreso_en, i.fecha_fin) >= @mes_desde AND COALESCE(i.regreso_en, i.fecha_fin) < @mes_hasta`;

const SQL_CAUSA_EXISTE = `SELECT 1 AS ok FROM bandeja.CausasParo WHERE codigo = @causa AND es_falla = 1`;

const SQL_CAUSAS = `
SELECT c.codigo, c.nombre, COUNT(p.paro_id) AS fallas
FROM bandeja.CausasParo c
LEFT JOIN bandeja.Paros p ON p.causa_id = c.causa_id AND p.estado = 'CONFIRMADO' AND p.inicio >= @mes_desde AND p.inicio < @mes_hasta
WHERE c.es_falla = 1 AND c.activo = 1
GROUP BY c.codigo, c.nombre
ORDER BY COUNT(p.paro_id) DESC, c.nombre`;

// Tendencia: horas de TODOS los CEROS por mes de Colombia en una sola consulta (el mes sale de la llegada - 5 h). El dia 1 UTC reparte entre dos
// meses: siempre de las lecturas. Un mes sin lecturas (purgado) no sale.
const SQL_HORAS_TENDENCIA = `
SET NOCOUNT ON;
SELECT 0 AS k, e.equipo_num, @mes_desde AS ini, @mes_hasta AS fin, DATEADD(MINUTE, -${MARGEN_ATRASO_MIN}, @mes_desde) AS desde, @mes_hasta AS tope
INTO #rg
FROM planta.Equipos e
JOIN planta.TiposEquipo te ON te.tipo_equipo_num = e.tipo_equipo_num AND te.grupo = 'CERO';
${sqlPartir('DAY(r.fecha) <> 1')}
SELECT m.mes, m.seg
FROM (
  SELECT x.mes, SUM(x.seg) AS seg
  FROM (
    SELECT CONVERT(CHAR(7), fecha, 23) AS mes, seg FROM #a
    UNION ALL
    SELECT CONVERT(CHAR(7), DATEADD(HOUR, -${OFFSET_COLOMBIA_H}, DATEADD(MINUTE, t.atr, t.instante)), 23), t.seg
    FROM #tr tr
    CROSS APPLY (SELECT l.instante, MIN(l.atraso_min) AS atr, MAX(CAST(l.seg_marcha AS BIGINT)) AS seg
                 FROM red.LecturasInversor5Min l WITH (FORCESEEK)
                 WHERE l.equipo_num = tr.equipo_num AND l.instante >= tr.a AND l.instante < tr.b
                   AND DATEADD(MINUTE, l.atraso_min, l.instante) >= @mes_desde AND DATEADD(MINUTE, l.atraso_min, l.instante) < @mes_hasta
                 GROUP BY l.instante) t
  ) x
  GROUP BY x.mes
) m
CROSS APPLY (SELECT DATEADD(HOUR, ${OFFSET_COLOMBIA_H}, CAST(m.mes + '-01' AS DATETIME2(3))) AS ini) r
WHERE EXISTS (SELECT 1 FROM red.LecturasInversor5Min l WHERE l.instante >= r.ini AND l.instante < DATEADD(MONTH, 1, r.ini))
OPTION (MAX_GRANT_PERCENT = 10)`;

const SQL_FALLAS_MESES = `
SELECT CONVERT(CHAR(7), DATEADD(HOUR, -${OFFSET_COLOMBIA_H}, p.inicio), 23) AS mes, COUNT(*) AS fallas
FROM bandeja.Paros p
JOIN bandeja.CausasParo c ON c.causa_id = p.causa_id AND c.es_falla = 1
WHERE p.estado = 'CONFIRMADO' AND p.inicio >= @mes_desde AND p.inicio < @mes_hasta AND (@causa IS NULL OR c.codigo = @causa)
GROUP BY CONVERT(CHAR(7), DATEADD(HOUR, -${OFFSET_COLOMBIA_H}, p.inicio), 23)`;

const SQL_PREVENTIVOS = `
SELECT i.equipo_num, i.fecha_fin, i.fecha_programada_sap AS fecha_programada, i.fecha_ultima_sap, pv.prev_fin, pl.cada_dias,
       CAST(pl.vigente_desde AS DATETIME2(3)) AS plan_desde
FROM mantenimiento.Intervenciones i
LEFT JOIN planta.Equipos e ON e.equipo_num = i.equipo_num
OUTER APPLY (SELECT MAX(COALESCE(j.fecha_corte_ciclo, j.fecha_fin)) AS prev_fin FROM mantenimiento.Intervenciones j
             WHERE j.equipo_num = i.equipo_num AND j.clase = 'PREVENTIVO' AND j.reinicia_ciclo = 1
               AND j.intervencion_num <> i.intervencion_num AND COALESCE(j.fecha_corte_ciclo, j.fecha_fin) < i.fecha_fin) pv
OUTER APPLY (SELECT TOP 1 p.cada_dias, p.vigente_desde FROM mantenimiento.PlanesMantenimiento p
             WHERE p.base = 'CALENDARIO' AND (p.equipo_num = i.equipo_num OR (p.equipo_num IS NULL AND p.tipo_equipo_num = e.tipo_equipo_num))
               AND p.vigente_desde <= CAST(i.fecha_fin AS DATE) AND (p.vigente_hasta IS NULL OR p.vigente_hasta >= CAST(i.fecha_fin AS DATE))
             ORDER BY CASE WHEN p.equipo_num IS NOT NULL THEN 0 ELSE 1 END, p.vigente_desde DESC) pl
WHERE i.clase = 'PREVENTIVO' AND i.reinicia_ciclo = 1 AND i.estado = 'CERRADA' AND i.fecha_fin IS NOT NULL
  AND i.fecha_fin >= @mes_desde AND i.fecha_fin < @mes_hasta`;

const SQL_TOLERANCIA = `
SELECT TOP 1 valor FROM sistema.Parametros
WHERE clave = 'PREVENTIVO_TOLERANCIA_DIAS' AND ambito = 'GLOBAL' AND vigente_desde <= @hasta AND (vigente_hasta IS NULL OR vigente_hasta > @hasta)
ORDER BY vigente_desde DESC`;

async function consulta<T>(texto: string, entradas: Record<string, Date | string | number | null>): Promise<T[]> {
  try {
    const rq = new sql.Request();
    for (const [k, v] of Object.entries(entradas)) {
      if (k === 'mes') rq.input(k, sql.Date, new Date(`${v}T00:00:00Z`));
      else if (k === 'items') rq.input(k, sql.NVarChar(sql.MAX), v);
      else if (typeof v === 'number') rq.input(k, sql.Int, v);
      else if (v instanceof Date) rq.input(k, sql.DateTime2(3), v);
      else rq.input(k, sql.NVarChar(50), v);
    }
    return (await rq.query(texto)).recordset as unknown as T[];
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}

export async function leerUltimaLlegada(mesDesde: Date, mesHasta: Date): Promise<Date | null> {
  const f = await consulta<{ ultima: Date | null }>(SQL_ULTIMA_LLEGADA, { mes_desde: mesDesde, mes_hasta: mesHasta });
  return f[0]?.ultima ?? null;
}
export async function leerUltimaSinAtraso(mesDesde: Date, mesHasta: Date): Promise<Date | null> {
  const f = await consulta<{ ultima: Date | null }>(SQL_ULTIMA_SIN_ATRASO, { mes_desde: mesDesde, mes_hasta: mesHasta });
  return f[0]?.ultima ?? null;
}
export const leerCiclos = (corte: Date) => consulta<FilaCiclo>(SQL_CICLOS.replaceAll('/*EQ*/', ''), { corte });
/** Mismo ciclo, solo un CERO (la ficha del equipo): no recorre los 70. */
export const leerCicloDe = (corte: Date, equipoNum: number) =>
  consulta<FilaCiclo>(SQL_CICLOS.replaceAll('/*EQ*/', 'AND e.equipo_num = @equipo_num'), { corte, equipo_num: equipoNum });
export const leerUbicaciones = (corte: Date) => consulta<FilaUbicacion>(SQL_UBICACIONES, { corte });
/** mes = 'AAAA-MM-01' */
export async function mesCerrado(mes: string): Promise<boolean> {
  const f = await consulta<{ cerrado: number }>(SQL_MES_CERRADO, { mes });
  return Boolean(f[0]?.cerrado);
}
export const leerOrdenes = (desde: Date, hasta: Date) => consulta<FilaOrden>(SQL_ORDENES, { desde, hasta });
export const leerRepuestos = (mesDesde: Date, mesHasta: Date) => consulta<FilaRepuestoBd>(SQL_REPUESTOS, { mes_desde: mesDesde, mes_hasta: mesHasta });
export const leerPersonal = () => consulta<FilaPersonalBd>(SQL_PERSONAL, {});
/** Horas de marcha del rango por CERO y linea (ver SQL_HORAS_MES). */
export async function leerHorasMes(mesDesde: Date, mesHasta: Date): Promise<FilaHorasMes[]> {
  const f = await consulta<FilaHorasMes>(SQL_HORAS_MES, { mes_desde: mesDesde, mes_hasta: mesHasta });
  return f.map((r) => ({ ...r, seg: Number(r.seg) }));
}
/** `causa` (codigo de CausasParo) filtra las fallas; null = todas. */
export const leerFallasMes = (mesDesde: Date, mesHasta: Date, causa: string | null = null) =>
  consulta<FilaFallaMes>(SQL_FALLAS, { mes_desde: mesDesde, mes_hasta: mesHasta, causa });
export async function existeCausaFalla(causa: string): Promise<boolean> {
  return (await consulta<{ ok: number }>(SQL_CAUSA_EXISTE, { causa })).length > 0;
}
export const leerCausasFalla = (desde: Date, hasta: Date) => consulta<FilaCausa>(SQL_CAUSAS, { mes_desde: desde, mes_hasta: hasta });
/** Horas por mes (AAAA-MM, hora de Colombia) de todos los CEROS en una sola consulta. */
export const leerHorasTendencia = (desde: Date, hasta: Date) => consulta<{ mes: string; seg: number }>(SQL_HORAS_TENDENCIA, { mes_desde: desde, mes_hasta: hasta });
export const leerFallasTendencia = (desde: Date, hasta: Date, causa: string | null) =>
  consulta<{ mes: string; fallas: number }>(SQL_FALLAS_MESES, { mes_desde: desde, mes_hasta: hasta, causa });
/** Horas reales por orden vencida: una sola consulta para todas; no se ejecuta sin items. Devuelve idx -> segundos. */
export async function leerHorasHasta(items: { idx: number; equipo_num: number; desde: Date; hasta: Date }[]): Promise<Map<number, number>> {
  if (!items.length) return new Map();
  const json = JSON.stringify(items.map((x) => ({ idx: x.idx, equipo_num: x.equipo_num, desde: x.desde.toISOString().slice(0, 23), hasta: x.hasta.toISOString().slice(0, 23) })));
  const f = await consulta<{ idx: number; seg: number }>(SQL_HORAS_HASTA, { items: json });
  return new Map(f.map((r) => [Number(r.idx), Number(r.seg)]));
}
export const leerMttrMes = (mesDesde: Date, mesHasta: Date) => consulta<FilaMttr>(SQL_MTTR, { mes_desde: mesDesde, mes_hasta: mesHasta });
export const leerPreventivosMes = (mesDesde: Date, mesHasta: Date) => consulta<FilaPreventivo>(SQL_PREVENTIVOS, { mes_desde: mesDesde, mes_hasta: mesHasta });
export async function leerToleranciaDias(hasta: Date): Promise<number | null> {
  const f = await consulta<{ valor: string }>(SQL_TOLERANCIA, { hasta });
  const n = Number(f[0]?.valor);
  return f.length && Number.isFinite(n) ? n : null;
}

// ---------------------------------------------------------------- Carga del Excel de SAP

/** Codigos de los CEROS (planta.Equipos de un tipo con grupo = 'CERO'). */
export async function leerCodigosCero(): Promise<Set<string>> {
  const f = await consulta<{ codigo: string }>(
    `SELECT e.codigo FROM planta.Equipos e JOIN planta.TiposEquipo te ON te.tipo_equipo_num = e.tipo_equipo_num AND te.grupo = 'CERO'`, {});
  return new Set(f.map((r) => String(r.codigo).toUpperCase()));
}
/** Numeros SAP (de la lista) que ya existen en mantenimiento.Intervenciones. */
export async function leerNumerosSapExistentes(numeros: string[]): Promise<Set<string>> {
  if (!numeros.length) return new Set();
  const f = await consulta<{ numero_sap: string }>(
    `SELECT i.numero_sap FROM mantenimiento.Intervenciones i WHERE i.numero_sap IN (SELECT j.value COLLATE DATABASE_DEFAULT FROM OPENJSON(@items) j)`, { items: JSON.stringify(numeros) });
  return new Set(f.map((r) => String(r.numero_sap)));
}

/**
 * Ejecuta mantenimiento.cargar_ordenes_sap (y, con confirmar, mantenimiento.confirmar_carga_ordenes) en UNA transaccion; sin confirmar siempre se deshace.
 * Los procedimientos usan XACT_ABORT: tras un error la transaccion ya esta abortada y rollback() puede lanzar (se ignora).
 * Los THROW 50400/50403/50404/50409 salen como PlantaError (status 400/403/404/409).
 */
export async function ejecutarCargaSap(p: { filasJson: string; hash: Buffer; actorId: string; ip: string | null; confirmar: boolean }): Promise<{ carga_id: number; avisos: { cero: string; detalle: string }[] }> {
  const tx = new sql.Transaction();
  await tx.begin();
  try {
    const r1 = await new sql.Request(tx)
      .input('actor_id', sql.UniqueIdentifier, p.actorId)
      .input('filas', sql.NVarChar(sql.MAX), p.filasJson)
      .input('mapeo', sql.NVarChar(sql.MAX), JSON.stringify({ numero_sap: 'numero_sap', equipo: 'equipo', fecha_programada: 'fecha_programada', fecha_ultima_sap: 'fecha_ultima_sap', descripcion: 'descripcion' }))
      .input('columna_tipo', sql.NVarChar(100), 'tipo')
      .input('archivo_hash', sql.VarBinary(32), p.hash)
      .input('ip_origen', sql.VarChar(45), p.ip)
      .execute('mantenimiento.cargar_ordenes_sap');
    const cargaId = Number((r1.recordsets as unknown as { carga_id: number }[][])[0][0].carga_id);
    let avisos: { cero: string; detalle: string }[] = [];
    if (p.confirmar) {
      const r2 = await new sql.Request(tx)
        .input('actor_id', sql.UniqueIdentifier, p.actorId)
        .input('carga_id', sql.Int, cargaId)
        .input('ip_origen', sql.VarChar(45), p.ip)
        .execute('mantenimiento.confirmar_carga_ordenes');
      avisos = ((r2.recordsets as unknown as { equipo: string; detalle: string }[][])[1] ?? []).map((a) => ({ cero: a.equipo, detalle: a.detalle }));
      await tx.commit();
    } else {
      await tx.rollback();
    }
    return { carga_id: cargaId, avisos };
  } catch (err) {
    try { await tx.rollback(); } catch { /* la transaccion ya estaba abortada */ }
    throw traducir(err);
  }
}

/** Repuestos con su precio general vigente (planta NULL, sin fecha de cierre). */
export async function leerRepuestosConPrecio(): Promise<{ codigo: string; precio: number | null; desde: string | null }[]> {
  const f = await consulta<{ codigo: string; precio: number | null; desde: Date | string | null }>(
    `SELECT r.codigo, p.cop_unidad AS precio, p.desde
     FROM mantenimiento.Repuestos r
     LEFT JOIN mantenimiento.PreciosRepuesto p ON p.repuesto_id = r.repuesto_id AND p.planta_num IS NULL AND p.hasta IS NULL`, {});
  return f.map((x) => ({
    codigo: String(x.codigo).toUpperCase(),
    precio: x.precio === null || x.precio === undefined ? null : Number(x.precio),
    desde: x.desde instanceof Date ? x.desde.toISOString().slice(0, 10) : x.desde ? String(x.desde).slice(0, 10) : null,
  }));
}

export interface GuardarHoja {
  actorId: string; ip: string | null; fuente: string; motivo: string; desde: string;
  nuevos: { codigo: string; nombre: string; precio: number; unidad?: string; generico?: string }[];
  cambiados: { codigo: string; precio: number }[];
}
/**
 * Crea los repuestos nuevos (mantenimiento.guardar_repuesto) y guarda los precios (mantenimiento.guardar_precio_repuesto) en UNA transaccion:
 * si algo falla no queda nada. Ambos procedimientos verifican al actor (ADMINISTRADOR) y escriben la auditoria.
 */
export async function guardarHojaRepuestos(p: GuardarHoja): Promise<{ creados: number; actualizados: number }> {
  const tx = new sql.Transaction();
  await tx.begin();
  try {
    const precio = (id: number, cop: number) => new sql.Request(tx)
      .input('actor_id', sql.UniqueIdentifier, p.actorId)
      .input('repuesto_id', sql.SmallInt, id)
      .input('desde', sql.Date, new Date(`${p.desde}T00:00:00Z`))
      .input('cop_unidad', sql.Decimal(12, 2), cop)
      .input('fuente', sql.NVarChar(300), p.fuente)
      .input('motivo', sql.NVarChar(300), p.motivo)
      .input('ip_origen', sql.VarChar(45), p.ip)
      .execute('mantenimiento.guardar_precio_repuesto');
    for (const n of p.nuevos) {
      const r = await new sql.Request(tx)
        .input('actor_id', sql.UniqueIdentifier, p.actorId)
        .input('codigo', sql.VarChar(30), n.codigo)
        .input('nombre', sql.NVarChar(150), n.nombre)
        .input('unidad', sql.VarChar(6), n.unidad ?? null)
        .input('generico', sql.VarChar(30), n.generico ?? null)
        .input('ip_origen', sql.VarChar(45), p.ip)
        .input('motivo', sql.NVarChar(300), p.motivo)
        .execute('mantenimiento.guardar_repuesto');
      await precio(Number((r.recordset as { repuesto_id: number }[])[0].repuesto_id), n.precio);
    }
    for (const c of p.cambiados) {
      const r = await new sql.Request(tx).input('codigo', sql.VarChar(30), c.codigo)
        .query('SELECT repuesto_id FROM mantenimiento.Repuestos WHERE codigo = @codigo');
      const id = (r.recordset as { repuesto_id: number }[])[0]?.repuesto_id;
      if (id === undefined) throw Object.assign(new Error(`El repuesto ${c.codigo} no existe.`), { status: 400 });
      await precio(Number(id), c.precio);
    }
    await tx.commit();
    return { creados: p.nuevos.length, actualizados: p.cambiados.length };
  } catch (err) {
    try { await tx.rollback(); } catch { /* la transaccion ya estaba abortada */ }
    throw traducir(err);
  }
}
