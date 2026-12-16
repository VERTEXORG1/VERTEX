import sql from 'mssql';
import { errorDeBase } from '../equipos/equipos.service';

/*
 * Mantenimiento: solo SELECT, todo parametrizado.
 * - CEROS = v2.Equipos de un tipo con TiposEquipo.grupo = 'CERO'. Ciclo calculado al corte (no usa vw_CicloEquipo_v2, que fija el inicio en «ahora»).
 * - Horas: v2.LecturasInversor5min.seg_marcha atribuidas por sonda (equipo_num); llegada = instante + atraso_min.
 *   Se filtra por `instante` con un colchon hacia atras (MARGEN_ATRASO_MIN) y luego se afina por llegada.
 * - Ubicacion al corte: v2.MovimientosEquipo con ubicacion_id (ubicacion) y dbo.fn_vx_conexion_en_v2(@corte) (sistema/caja).
 * - Plan: v2.PlanesMantenimiento tiene una fila por base; los dias salen del plan CALENDARIO y las horas del plan HORAS (equipo manda sobre tipo).
 */

export const MARGEN_ATRASO_MIN = 1440;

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
  seg_7d: number | null;
  n_7d: number | null;
  /** Casos PENDIENTES (CambiosEstado) del equipo detectados antes del corte. */
  pendientes: number;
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

// Dos pasos en un mismo lote: #lim (limites por CERO, 70 filas) y despues una sola pasada por las lecturas. Con #lim materializado el optimizador
// abre un plan paralelo y una sola agregacion por (equipo, instante) sirve al ciclo y a los ultimos 7 dias; encadenado en un CTE el plan sale 5-10 veces peor.
const SQL_CICLOS = `
SET NOCOUNT ON;
-- #p0: primera lectura y ultima con atraso 0 (dos busquedas por indice por CERO). #p1: ultima llegada de las lecturas con atraso <> 0, que solo importan
-- si su llegada supera a u0, o sea instante >= u0 - 32768 min (atraso_min es smallint); en un solo grupo para que el plan sea paralelo.
SELECT e.equipo_num,
       (SELECT TOP 1 l.instante FROM v2.LecturasInversor5min l WHERE l.equipo_num = e.equipo_num AND l.instante < @corte ORDER BY l.instante) AS primera,
       (SELECT TOP 1 l.instante FROM v2.LecturasInversor5min l WHERE l.equipo_num = e.equipo_num AND l.instante < @corte AND l.atraso_min = 0 ORDER BY l.instante DESC) AS u0
INTO #p0
FROM v2.Equipos e
JOIN v2.TiposEquipo te ON te.tipo_equipo_num = e.tipo_equipo_num AND te.grupo = 'CERO';

SELECT p0.equipo_num, MAX(DATEADD(MINUTE, l.atraso_min, l.instante)) AS u1
INTO #p1
FROM #p0 p0
JOIN v2.LecturasInversor5min l ON l.equipo_num = p0.equipo_num AND l.instante < @corte AND l.atraso_min <> 0
 AND (p0.u0 IS NULL OR l.instante >= DATEADD(MINUTE, -32768, p0.u0))
 AND DATEADD(MINUTE, l.atraso_min, l.instante) < @corte
GROUP BY p0.equipo_num;

WITH eq AS (
  SELECT e.equipo_num, e.codigo, e.tipo_equipo_num
  FROM v2.Equipos e
  JOIN v2.TiposEquipo te ON te.tipo_equipo_num = e.tipo_equipo_num AND te.grupo = 'CERO'
), base AS (
  SELECT eq.equipo_num, eq.codigo,
         pv.ultimo AS prev_ultimo, ISNULL(pv.n, 0) AS n_reinicios,
         pr.primera, pr.ultima,
         pc.cada_dias AS plan_cada_dias, ph.cada_horas AS plan_cada_horas,
         CAST(COALESCE(pc.vigente_desde, ph.vigente_desde) AS DATETIME2(3)) AS plan_desde
  FROM eq
  OUTER APPLY (SELECT MAX(COALESCE(i.fecha_corte_ciclo, i.fecha_fin)) AS ultimo, COUNT(*) AS n
               FROM v2.Intervenciones i
               WHERE i.equipo_num = eq.equipo_num AND i.clase = 'PREVENTIVO' AND i.reinicia_ciclo = 1
                 AND COALESCE(i.fecha_corte_ciclo, i.fecha_fin) < @corte) pv
  -- primera/ultima sin recorrer toda la tabla con DATEADD por fila: las lecturas con atraso_min = 0 (llegada = instante) salen de dos busquedas por indice;
  -- las de atraso_min <> 0 solo importan si su llegada supera a u0, o sea instante >= u0 - 32768 min (atraso_min es smallint).
  OUTER APPLY (SELECT p0.primera,
                      CASE WHEN p0.u0 IS NULL THEN p1.u1 WHEN p1.u1 IS NULL THEN p0.u0 WHEN p1.u1 > p0.u0 THEN p1.u1 ELSE p0.u0 END AS ultima
               FROM #p0 p0 LEFT JOIN #p1 p1 ON p1.equipo_num = p0.equipo_num
               WHERE p0.equipo_num = eq.equipo_num) pr
  OUTER APPLY (SELECT TOP 1 p.cada_dias, p.vigente_desde FROM v2.PlanesMantenimiento p
               WHERE p.base = 'CALENDARIO' AND (p.equipo_num = eq.equipo_num OR (p.equipo_num IS NULL AND p.tipo_equipo_num = eq.tipo_equipo_num))
                 AND p.vigente_desde <= CAST(@corte AS DATE) AND (p.vigente_hasta IS NULL OR p.vigente_hasta >= CAST(@corte AS DATE))
               ORDER BY CASE WHEN p.equipo_num IS NOT NULL THEN 0 ELSE 1 END, p.vigente_desde DESC) pc
  OUTER APPLY (SELECT TOP 1 p.cada_horas, p.vigente_desde FROM v2.PlanesMantenimiento p
               WHERE p.base = 'HORAS' AND (p.equipo_num = eq.equipo_num OR (p.equipo_num IS NULL AND p.tipo_equipo_num = eq.tipo_equipo_num))
                 AND p.vigente_desde <= CAST(@corte AS DATE) AND (p.vigente_hasta IS NULL OR p.vigente_hasta >= CAST(@corte AS DATE))
               ORDER BY CASE WHEN p.equipo_num IS NOT NULL THEN 0 ELSE 1 END, p.vigente_desde DESC) ph
), ini AS (
  SELECT b.*, COALESCE(b.prev_ultimo,
                       CASE WHEN b.primera IS NOT NULL AND b.plan_desde IS NOT NULL THEN CASE WHEN b.primera > b.plan_desde THEN b.primera ELSE b.plan_desde END
                            WHEN b.primera IS NOT NULL THEN b.primera
                            ELSE b.plan_desde END) AS ciclo_inicio
  FROM base b
), lim AS (
  SELECT i.*,
         DATEADD(MINUTE, -${MARGEN_ATRASO_MIN}, CASE WHEN i.ciclo_inicio IS NOT NULL AND i.ciclo_inicio < DATEADD(DAY, -7, ISNULL(i.ultima, @corte)) THEN i.ciclo_inicio ELSE DATEADD(DAY, -7, ISNULL(i.ultima, @corte)) END) AS desde_lect,
         DATEADD(MINUTE, -${MARGEN_ATRASO_MIN}, DATEADD(DAY, -7, ISNULL(i.ultima, @corte))) AS desde_7d,
         CAST(i.ciclo_inicio AS DATETIME2(7)) AS ci7, CAST(i.ultima AS DATETIME2(7)) AS ult7_fin,
         CAST(DATEADD(DAY, -7, i.ultima) AS DATETIME2(7)) AS ult7_ini, CAST(@corte AS DATETIME2(7)) AS corte7,
         CAST(DATEADD(MINUTE, -32768, @corte) AS DATETIME2(7)) AS in_fin,
         CAST(CASE WHEN i.ciclo_inicio IS NULL THEN DATEADD(MINUTE, -32768, @corte) ELSE DATEADD(MINUTE, 32768, i.ciclo_inicio) END AS DATETIME2(7)) AS in_ini
  FROM ini i
) SELECT * INTO #lim FROM lim;

WITH g AS (
  -- Un CERO cuenta una vez por instante (MAX de seg_marcha, MIN de atraso_min). atraso_min es smallint (|atraso| < 32768 min):
  -- los instantes en [ciclo_inicio+32768 min, corte-32768 min) llegan seguro dentro del ciclo y se cuentan sin comparar; solo los extremos comparan.
  SELECT i.equipo_num, l.instante, MAX(CAST(l.seg_marcha AS BIGINT)) AS seg, MIN(l.atraso_min) AS atr
  FROM #lim i
  JOIN v2.LecturasInversor5min l ON l.equipo_num = i.equipo_num AND l.instante <= @corte AND l.instante >= i.desde_lect
  GROUP BY i.equipo_num, l.instante
), f AS (
  SELECT g.equipo_num, g.seg,
         CASE WHEN i.ci7 IS NULL THEN 0
              WHEN g.instante >= i.in_ini AND g.instante < i.in_fin AND i.in_ini < i.in_fin THEN 1
              WHEN g.atr = 0 THEN CASE WHEN g.instante >= i.ci7 AND g.instante < i.corte7 THEN 1 ELSE 0 END
              WHEN DATEADD(MINUTE, g.atr, g.instante) >= i.ci7 AND DATEADD(MINUTE, g.atr, g.instante) < i.corte7 THEN 1 ELSE 0 END AS fc,
         -- Ultimos 7 dias con datos: mismo colchon de atraso, por llegada.
         CASE WHEN g.instante >= i.desde_7d AND DATEADD(MINUTE, g.atr, g.instante) > i.ult7_ini AND DATEADD(MINUTE, g.atr, g.instante) <= i.ult7_fin THEN 1 ELSE 0 END AS f7
  FROM g JOIN #lim i ON i.equipo_num = g.equipo_num
), a AS (
  SELECT equipo_num, SUM(CASE WHEN fc = 1 THEN seg END) AS seg_ciclo, COUNT(*) AS n_grupos,
         SUM(CASE WHEN f7 = 1 THEN seg END) AS seg_7d, SUM(f7) AS n_7d
  FROM f GROUP BY equipo_num
)
SELECT i.equipo_num, i.codigo, i.prev_ultimo, i.n_reinicios, i.primera, i.ultima, i.plan_cada_dias, i.plan_cada_horas, i.plan_desde,
       a.seg_ciclo, a.seg_7d, CASE WHEN ISNULL(a.n_grupos, 0) > 0 THEN ISNULL(a.n_7d, 0) END AS n_7d,
       ISNULL(pd.n, 0) AS pendientes
FROM #lim i
LEFT JOIN a ON a.equipo_num = i.equipo_num
-- Casos PENDIENTES de la bandeja (CambiosEstado sin cerrar, mismo criterio que domains/bandeja) detectados antes del corte.
OUTER APPLY (SELECT COUNT(*) AS n FROM v2.CambiosEstado ce
             WHERE ce.equipo_num = i.equipo_num AND ce.estado = 'PENDIENTE' AND ce.cerrado_en IS NULL
               AND NOT EXISTS (SELECT 1 FROM v2.CasosGestion g WHERE g.origen = 'CE' AND g.clave = CAST(ce.cambio_num AS BIGINT) AND g.estado IN ('CERRADO', 'DESCARTADO'))
               AND ce.tipo NOT IN ('LECT_SIN_IDENT', 'CONTROL_RESUMEN') AND ce.detectado_en < @corte) pd
ORDER BY i.codigo
OPTION (USE HINT('ENABLE_PARALLEL_PLAN_PREFERENCE'))`;

const SQL_UBICACIONES = `
SELECT e.equipo_num, e.codigo, lg.nombre AS lugar_nombre, sx.numero AS lugar_linea, c.sistema_codigo AS conn_linea_codigo,
       c.caja_codigo, rl.rol
FROM v2.Equipos e
JOIN v2.TiposEquipo te ON te.tipo_equipo_num = e.tipo_equipo_num AND te.grupo = 'CERO'
OUTER APPLY (SELECT TOP 1 u.ubicacion_id FROM v2.MovimientosEquipo u
             WHERE u.equipo_num = e.equipo_num AND u.ubicacion_id IS NOT NULL
               AND u.desde <= @corte AND (u.hasta IS NULL OR u.hasta > @corte)
             ORDER BY u.desde DESC) u
LEFT JOIN v2.Ubicaciones lg ON lg.ubicacion_id = u.ubicacion_id
LEFT JOIN v2.Sistemas sx ON sx.sistema_id = lg.sistema_id
LEFT JOIN dbo.fn_vx_conexion_en_v2(@corte) c ON c.equipo_num = e.equipo_num AND c.es_cero = 1
OUTER APPLY (SELECT TOP 1 r.rol FROM v2.AsignacionesEquipo r
             WHERE r.equipo_num = e.equipo_num AND r.rol IS NOT NULL AND r.desde <= @corte AND (r.hasta IS NULL OR r.hasta > @corte)
             ORDER BY r.desde DESC) rl`;

// Mes cerrado = el mes ya tiene su fila COMPILACION en v2.ArchivosDetalle (antes: CompilacionesMensuales archivado o ResumenMensualEquipo con filas;
// el resumen diario de v2 se llena siempre, por eso ya no sirve de señal de cierre).
const SQL_MES_CERRADO = `
SELECT CASE WHEN EXISTS (SELECT 1 FROM v2.ArchivosDetalle a WHERE a.tipo = 'COMPILACION' AND a.mes = @mes)
            THEN 1 ELSE 0 END AS cerrado`;

const SQL_ORDENES = `
SELECT TOP (500) i.intervencion_num, i.numero_sap, e.codigo AS cero,
       i.clase AS tipo, i.estado, lg.nombre AS lugar, i.trabajo_min,
       i.fecha_inicio, i.fecha_fin, i.retirado_en, i.llegada_lugar_en, i.regreso_en, i.espera_repuesto_min, i.prioridad
FROM v2.Intervenciones i
LEFT JOIN v2.Equipos e ON e.equipo_num = i.equipo_num
LEFT JOIN v2.Ubicaciones lg ON lg.ubicacion_id = i.ubicacion_id
WHERE ISNULL(i.estado, '') <> 'CERRADA'
   OR (COALESCE(i.fecha_inicio, i.retirado_en, i.creado_en) < @hasta
       AND (COALESCE(i.fecha_fin, i.regreso_en) IS NULL OR COALESCE(i.fecha_fin, i.regreso_en) >= @desde))
ORDER BY COALESCE(i.fecha_inicio, i.retirado_en, i.creado_en) DESC`;

// tipo_componente: el repuesto generico del que es variante (Repuestos absorbio TiposComponente); sin generico, su propio nombre.
const SQL_REPUESTOS = `
SELECT r.codigo, r.nombre, COALESCE(g.nombre, r.nombre) AS tipo_componente, u.usados, u.sin_existencia, m.n AS intervenciones_mes
FROM v2.Repuestos r
LEFT JOIN v2.Repuestos g ON g.repuesto_id = r.generico_id
LEFT JOIN (SELECT ir.repuesto_id, SUM(ir.cantidad_usada) AS usados, SUM(CASE WHEN ir.sin_existencia = 1 THEN 1 ELSE 0 END) AS sin_existencia
           FROM v2.IntervencionRepuestos ir
           JOIN v2.Intervenciones i ON i.intervencion_num = ir.intervencion_num
           WHERE COALESCE(i.fecha_inicio, i.retirado_en, i.creado_en) >= @mes_desde AND COALESCE(i.fecha_inicio, i.retirado_en, i.creado_en) < @mes_hasta
           GROUP BY ir.repuesto_id) u ON u.repuesto_id = r.repuesto_id
CROSS JOIN (SELECT COUNT(*) AS n FROM v2.Intervenciones i
            WHERE COALESCE(i.fecha_inicio, i.retirado_en, i.creado_en) >= @mes_desde AND COALESCE(i.fecha_inicio, i.retirado_en, i.creado_en) < @mes_hasta) m
WHERE r.activo = 1
ORDER BY r.codigo`;

// Personal se fundio en v2.Usuarios (personal_codigo; rol y especialidad = v2.Catalogos ROL_PERSONAL / ESPECIALIDAD).
const SQL_PERSONAL = `
SELECT p.personal_codigo AS codigo, rv.nombre AS rol, ev.nombre AS especialidad
FROM v2.Usuarios p
LEFT JOIN v2.Catalogos rv ON rv.catalogo_id = p.rol_personal_id AND rv.catalogo = 'ROL_PERSONAL'
LEFT JOIN v2.Catalogos ev ON ev.catalogo_id = p.especialidad_id AND ev.catalogo = 'ESPECIALIDAD'
WHERE p.personal_codigo IS NOT NULL AND p.activo = 1
ORDER BY p.personal_codigo`;

const SQL_HORAS_MES = `
SELECT t.equipo_num, t.codigo, t.linea, SUM(t.seg) AS seg
FROM (
  -- Una vez por instante: si dos inversores reportan el mismo CERO a la vez, MAX(seg_marcha).
  SELECT e.equipo_num, e.codigo, l.instante, MAX(s.numero) AS linea, MAX(CAST(l.seg_marcha AS BIGINT)) AS seg
  FROM v2.LecturasInversor5min l
  JOIN v2.Equipos e ON e.equipo_num = l.equipo_num
  JOIN v2.TiposEquipo te ON te.tipo_equipo_num = e.tipo_equipo_num AND te.grupo = 'CERO'
  LEFT JOIN v2.Inversores iv ON iv.inversor_num = l.inversor_num
  LEFT JOIN v2.Cajas cj ON cj.caja_num = iv.caja_num
  LEFT JOIN v2.Sistemas s ON s.sistema_id = cj.sistema_id AND s.tipo = 'transporte'
  CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
  WHERE l.instante >= DATEADD(MINUTE, -${MARGEN_ATRASO_MIN}, @mes_desde) AND l.instante < @mes_hasta
    AND x.llegada >= @mes_desde AND x.llegada < @mes_hasta
  GROUP BY e.equipo_num, e.codigo, l.instante
) t
GROUP BY t.equipo_num, t.codigo, t.linea`;

/** Ultimo instante del mes leido sin atraso (una busqueda por indice): casi siempre ya es la ultima llegada. */
const SQL_ULTIMA_SIN_ATRASO = `
SELECT TOP 1 l.instante AS ultima FROM v2.LecturasInversor5min l
WHERE l.instante >= @mes_desde AND l.instante < @mes_hasta AND l.atraso_min = 0 ORDER BY l.instante DESC`;

/** Ultima llegada de la PLANTA (todos los equipos) dentro del mes [mes_desde, mes_hasta). */
const SQL_ULTIMA_LLEGADA = `
-- Las lecturas con atraso_min = 0 (llegada = instante) dan u0 con una sola busqueda por indice; las de atraso_min <> 0 solo pueden superarla
-- si su instante >= u0 - 32768 min (atraso_min es smallint). Sin lecturas atraso 0 en el mes se revisan todas. En dos pasos para que el plan sea paralelo.
SET NOCOUNT ON;
DECLARE @u0 DATETIME2(3) = (SELECT TOP 1 l.instante FROM v2.LecturasInversor5min l
                            WHERE l.instante >= @mes_desde AND l.instante < @mes_hasta AND l.atraso_min = 0 ORDER BY l.instante DESC);
DECLARE @ini DATETIME2(3) = DATEADD(MINUTE, -${MARGEN_ATRASO_MIN}, @mes_desde);
IF @u0 IS NOT NULL AND DATEADD(MINUTE, -32768, @u0) > @ini SET @ini = DATEADD(MINUTE, -32768, @u0);
SELECT MAX(t.v) AS ultima
FROM (SELECT @u0 AS v
      UNION ALL
      SELECT MAX(DATEADD(MINUTE, l.atraso_min, l.instante)) FROM v2.LecturasInversor5min l
      WHERE l.atraso_min <> 0 AND l.instante >= @ini AND l.instante < @mes_hasta
        AND DATEADD(MINUTE, l.atraso_min, l.instante) >= @mes_desde AND DATEADD(MINUTE, l.atraso_min, l.instante) < @mes_hasta) t
OPTION (RECOMPILE, USE HINT('ENABLE_PARALLEL_PLAN_PREFERENCE'))`;

// Mes sin lecturas (purgado): v2.ResumenDiarioEquipo (diario, no se purga) en lugar de ResumenMensualEquipo.
const SQL_HORAS_RESUMEN = `
SELECT e.equipo_num, e.codigo, s.numero AS linea, SUM(CAST(r.seg_marcha AS BIGINT)) AS seg
FROM v2.ResumenDiarioEquipo r
JOIN v2.Equipos e ON e.equipo_num = r.equipo_num
JOIN v2.TiposEquipo te ON te.tipo_equipo_num = e.tipo_equipo_num AND te.grupo = 'CERO'
LEFT JOIN v2.Inversores iv ON iv.inversor_num = r.inversor_num
LEFT JOIN v2.Cajas cj ON cj.caja_num = iv.caja_num
LEFT JOIN v2.Sistemas s ON s.sistema_id = cj.sistema_id AND s.tipo = 'transporte'
WHERE r.fecha >= @mes AND r.fecha < DATEADD(MONTH, 1, @mes)
GROUP BY e.equipo_num, e.codigo, s.numero`;

// linea: la de la ultima lectura del CERO hasta el inicio del paro (misma regla que dbo.fn_vx_conexion_en_v2);
// paro sin equipo (para la linea completa): la linea del propio paro.
const SQL_FALLAS = `
SELECT p.equipo_num, COALESCE(z.numero, sp.numero) AS linea, COUNT(*) AS fallas
FROM v2.Paros p
JOIN v2.CausasParo c ON c.causa_id = p.causa_id AND c.es_falla = 1
OUTER APPLY (SELECT TOP 1 s.numero
             FROM v2.LecturasInversor5min li
             JOIN v2.Inversores iv ON iv.inversor_num = li.inversor_num
             JOIN v2.Cajas cj ON cj.caja_num = iv.caja_num
             LEFT JOIN v2.Sistemas s ON s.sistema_id = cj.sistema_id AND s.tipo = 'transporte'
             WHERE li.equipo_num = p.equipo_num AND li.instante <= p.inicio
             ORDER BY li.instante DESC) z
LEFT JOIN v2.Sistemas sp ON p.equipo_num IS NULL AND sp.sistema_id = p.sistema_id AND sp.tipo = 'transporte'
WHERE p.estado = 'CONFIRMADO' AND p.inicio >= @mes_desde AND p.inicio < @mes_hasta
GROUP BY p.equipo_num, COALESCE(z.numero, sp.numero)`;

const SQL_MTTR = `
SELECT i.equipo_num, DATEDIFF(MINUTE, i.retirado_en, i.regreso_en) / 60.0 AS horas
FROM v2.Intervenciones i
WHERE i.clase = 'CORRECTIVO' AND i.estado = 'CERRADA' AND i.retirado_en IS NOT NULL AND i.regreso_en IS NOT NULL
  AND i.regreso_en >= @mes_desde AND i.regreso_en < @mes_hasta`;

const SQL_PREVENTIVOS = `
SELECT i.equipo_num, i.fecha_fin, i.fecha_programada_sap AS fecha_programada, i.fecha_ultima_sap, pv.prev_fin, pl.cada_dias,
       CAST(pl.vigente_desde AS DATETIME2(3)) AS plan_desde
FROM v2.Intervenciones i
LEFT JOIN v2.Equipos e ON e.equipo_num = i.equipo_num
OUTER APPLY (SELECT MAX(COALESCE(j.fecha_corte_ciclo, j.fecha_fin)) AS prev_fin FROM v2.Intervenciones j
             WHERE j.equipo_num = i.equipo_num AND j.clase = 'PREVENTIVO' AND j.reinicia_ciclo = 1
               AND j.intervencion_num <> i.intervencion_num AND COALESCE(j.fecha_corte_ciclo, j.fecha_fin) < i.fecha_fin) pv
OUTER APPLY (SELECT TOP 1 p.cada_dias, p.vigente_desde FROM v2.PlanesMantenimiento p
             WHERE p.base = 'CALENDARIO' AND (p.equipo_num = i.equipo_num OR (p.equipo_num IS NULL AND p.tipo_equipo_num = e.tipo_equipo_num))
               AND p.vigente_desde <= CAST(i.fecha_fin AS DATE) AND (p.vigente_hasta IS NULL OR p.vigente_hasta >= CAST(i.fecha_fin AS DATE))
             ORDER BY CASE WHEN p.equipo_num IS NOT NULL THEN 0 ELSE 1 END, p.vigente_desde DESC) pl
WHERE i.clase = 'PREVENTIVO' AND i.reinicia_ciclo = 1 AND i.estado = 'CERRADA' AND i.fecha_fin IS NOT NULL
  AND i.fecha_fin >= @mes_desde AND i.fecha_fin < @mes_hasta`;

const SQL_TOLERANCIA = `
SELECT TOP 1 valor FROM v2.Parametros
WHERE clave = 'PREVENTIVO_TOLERANCIA_DIAS' AND ambito = 'GLOBAL' AND vigente_desde <= @hasta AND (vigente_hasta IS NULL OR vigente_hasta > @hasta)
ORDER BY vigente_desde DESC`;

async function consulta<T>(texto: string, entradas: Record<string, Date | string>): Promise<T[]> {
  try {
    const rq = new sql.Request();
    for (const [k, v] of Object.entries(entradas)) {
      if (k === 'mes') rq.input(k, sql.Date, new Date(`${v}T00:00:00Z`));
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
export const leerCiclos = (corte: Date) => consulta<FilaCiclo>(SQL_CICLOS, { corte });
export const leerUbicaciones = (corte: Date) => consulta<FilaUbicacion>(SQL_UBICACIONES, { corte });
/** mes = 'AAAA-MM-01' */
export async function mesCerrado(mes: string): Promise<boolean> {
  const f = await consulta<{ cerrado: number }>(SQL_MES_CERRADO, { mes });
  return Boolean(f[0]?.cerrado);
}
export const leerOrdenes = (desde: Date, hasta: Date) => consulta<FilaOrden>(SQL_ORDENES, { desde, hasta });
export const leerRepuestos = (mesDesde: Date, mesHasta: Date) => consulta<FilaRepuestoBd>(SQL_REPUESTOS, { mes_desde: mesDesde, mes_hasta: mesHasta });
export const leerPersonal = () => consulta<FilaPersonalBd>(SQL_PERSONAL, {});
/** Horas de marcha del mes por CERO: de las lecturas; si ya no estan (mes archivado), del resumen mensual. */
export async function leerHorasMes(mesDesde: Date, mesHasta: Date, mes: string): Promise<FilaHorasMes[]> {
  const f = await consulta<FilaHorasMes>(SQL_HORAS_MES, { mes_desde: mesDesde, mes_hasta: mesHasta });
  return f.length ? f : consulta<FilaHorasMes>(SQL_HORAS_RESUMEN, { mes });
}
export const leerFallasMes = (mesDesde: Date, mesHasta: Date) => consulta<FilaFallaMes>(SQL_FALLAS, { mes_desde: mesDesde, mes_hasta: mesHasta });
export const leerMttrMes = (mesDesde: Date, mesHasta: Date) => consulta<FilaMttr>(SQL_MTTR, { mes_desde: mesDesde, mes_hasta: mesHasta });
export const leerPreventivosMes = (mesDesde: Date, mesHasta: Date) => consulta<FilaPreventivo>(SQL_PREVENTIVOS, { mes_desde: mesDesde, mes_hasta: mesHasta });
export async function leerToleranciaDias(hasta: Date): Promise<number | null> {
  const f = await consulta<{ valor: string }>(SQL_TOLERANCIA, { hasta });
  const n = Number(f[0]?.valor);
  return f.length && Number.isFinite(n) ? n : null;
}
