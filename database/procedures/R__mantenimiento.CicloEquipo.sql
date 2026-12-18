SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__mantenimiento.CicloEquipo.sql  (F07, esquema v2; version de dbo.vw_CicloEquipo)
-- ESCRITA, SIN APLICAR. Ciclo de mantenimiento de cada equipo: inicio = fin de la ultima intervencion CERRADA con reinicia_ciclo = 1 (si no hay, el alta del equipo);
-- dias del ciclo (dia SAP) frente al plan CALENDARIO; horas de marcha (suma de seg_marcha de bandeja.SesionesMarcha ASIGNADA / ASOCIADA_A_MANO) frente al plan HORAS o
-- HORAS_CICLO_OBJETIVO (2160). El plan del equipo manda sobre el del tipo. Misma logica.
-- CAMBIOS: equipo_id (guid) sale; perfil_id -> tipo_equipo_num; linea_id -> sistema_id; IntervencionesMantenimiento -> mantenimiento.Intervenciones; PlanesMantenimiento.perfil_id ->
--   tipo_equipo_num; ParametrosHistorial -> sistema.valor_parametro. El alta del equipo (Equipos.creado_en) NO se migro: se usa el primer ciclo de motor, o la primera
--   asignacion, o el primer movimiento del equipo; sin ninguno, ahora.
-- REVERSA: DROP VIEW mantenimiento.CicloEquipo;
-- ============================================================
CREATE OR ALTER VIEW mantenimiento.CicloEquipo AS
SELECT
    e.equipo_num,
    e.codigo                                         AS equipo_codigo,
    e.tipo_equipo_num,
    e.sistema_id,
    e.activo,
    c.ciclo_numero,
    ciclo_romano = CASE c.ciclo_numero
                       WHEN 1 THEN 'I'   WHEN 2 THEN 'II'  WHEN 3 THEN 'III' WHEN 4 THEN 'IV'  WHEN 5 THEN 'V'
                       WHEN 6 THEN 'VI'  WHEN 7 THEN 'VII' WHEN 8 THEN 'VIII' WHEN 9 THEN 'IX' WHEN 10 THEN 'X'
                       ELSE CAST(c.ciclo_numero AS VARCHAR(10)) END,
    c.ciclo_inicio,
    dias_ciclo      = DATEDIFF(DAY, c.ciclo_inicio, SYSUTCDATETIME()),
    dia_sap         = DATEDIFF(DAY, c.ciclo_inicio, SYSUTCDATETIME()) + 1,
    pc.cada_dias,
    pct_calendario  = CASE WHEN pc.cada_dias > 0
                           THEN CAST(100.0 * DATEDIFF(DAY, c.ciclo_inicio, SYSUTCDATETIME()) / pc.cada_dias AS DECIMAL(7, 2)) END,
    horas_ciclo     = CAST(ISNULL(h.seg, 0) / 3600.0 AS DECIMAL(10, 2)),
    cada_horas      = ISNULL(ph.cada_horas, obj.horas_objetivo),
    pct_horas       = CASE WHEN ISNULL(ph.cada_horas, obj.horas_objetivo) > 0
                           THEN CAST(100.0 * (ISNULL(h.seg, 0) / 3600.0) / ISNULL(ph.cada_horas, obj.horas_objetivo) AS DECIMAL(7, 2)) END
FROM planta.Equipos e
CROSS APPLY (
    SELECT ciclo_numero = COUNT(im.intervencion_num) + 1,
           ciclo_inicio = ISNULL(MAX(COALESCE(im.fecha_fin, im.fecha_inicio)), MAX(alta.f))
    FROM (SELECT f = COALESCE((SELECT MIN(cm.inicio) FROM mantenimiento.CiclosMotor cm WHERE cm.equipo_num = e.equipo_num AND cm.clase = 'C'),
                              (SELECT MIN(a.desde) FROM planta.AsignacionesEquipo a WHERE a.equipo_num = e.equipo_num),
                              (SELECT MIN(mv.desde) FROM planta.MovimientosEquipo mv WHERE mv.equipo_num = e.equipo_num),
                              SYSUTCDATETIME())) alta
    LEFT JOIN mantenimiento.Intervenciones im ON im.equipo_num = e.equipo_num AND im.reinicia_ciclo = 1 AND im.estado = 'CERRADA'
) c
OUTER APPLY (
    SELECT TOP (1) p.cada_dias
    FROM mantenimiento.PlanesMantenimiento p
    WHERE p.base = 'CALENDARIO'
      AND (p.equipo_num = e.equipo_num OR (p.equipo_num IS NULL AND p.tipo_equipo_num = e.tipo_equipo_num))
      AND p.vigente_desde <= CAST(SYSUTCDATETIME() AS DATE)
      AND (p.vigente_hasta IS NULL OR p.vigente_hasta >= CAST(SYSUTCDATETIME() AS DATE))
    ORDER BY CASE WHEN p.equipo_num IS NOT NULL THEN 0 ELSE 1 END, p.vigente_desde DESC
) pc
OUTER APPLY (
    SELECT TOP (1) p.cada_horas
    FROM mantenimiento.PlanesMantenimiento p
    WHERE p.base = 'HORAS'
      AND (p.equipo_num = e.equipo_num OR (p.equipo_num IS NULL AND p.tipo_equipo_num = e.tipo_equipo_num))
      AND p.vigente_desde <= CAST(SYSUTCDATETIME() AS DATE)
      AND (p.vigente_hasta IS NULL OR p.vigente_hasta >= CAST(SYSUTCDATETIME() AS DATE))
    ORDER BY CASE WHEN p.equipo_num IS NOT NULL THEN 0 ELSE 1 END, p.vigente_desde DESC
) ph
OUTER APPLY (
    SELECT horas_objetivo = ISNULL(TRY_CONVERT(INT, sistema.valor_parametro('HORAS_CICLO_OBJETIVO', 'GLOBAL', NULL, NULL)), 2160)
) obj
OUTER APPLY (
    SELECT seg = SUM(CAST(s.seg_marcha AS BIGINT))
    FROM bandeja.SesionesMarcha s
    WHERE s.equipo_num = e.equipo_num
      AND s.estado IN ('ASIGNADA', 'ASOCIADA_A_MANO')
      AND s.inicio >= c.ciclo_inicio
) h;
GO
