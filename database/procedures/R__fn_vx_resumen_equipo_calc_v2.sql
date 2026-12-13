SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- guarda: solo VERTEX_V2
IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'Solo se aplica en VERTEX_V2 (base actual: %s).', 16, 1, N'otra');
    SET NOEXEC ON;
END;
GO

-- ============================================================
-- R__fn_vx_resumen_equipo_calc_v2.sql   (F07, resumen diario)
-- ESCRITA, SIN APLICAR. Requiere V075 no (solo lee); lee dbo.LecturasInversor5min, dbo.EventosInversor, dbo.EstadoTramos,
-- dbo.IntervencionesMantenimiento y v2.MapaLlaves (entidad 'Equipo': guid viejo -> equipo_num).
-- Calculo del resumen diario por equipo para los dias UTC [@desde, @hasta] (@desde <= @hasta; maximo ~4000 dias).
-- Devuelve las mismas columnas que v2.ResumenDiarioEquipo (menos calculado_en). Lo usan sp_vx_resumen_diario_recalcular_v2
-- y sp_vx_resumen_diario_control_v2 (misma formula en los dos: el control detecta cambios del detalle, no de la formula).
-- Reglas: fila si el equipo tiene lecturas ese dia o algun bloque de EstadoTramos que lo toque. Minutos de estado = segundos de
--   solape con el dia / 60 redondeados; hoy el dia mide hasta ahora. min_sin_datos = minutos del dia - (encendido+apagado+evento) (A 12/12); muestras = instantes con lectura.
-- REVERSA: DROP FUNCTION dbo.fn_vx_resumen_equipo_calc_v2;
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_resumen_equipo_calc_v2 (@desde date, @hasta date)
RETURNS TABLE
AS
RETURN
WITH dias AS (
    SELECT TOP (DATEDIFF(DAY, @desde, @hasta) + 1)
           DATEADD(DAY, ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1, @desde) AS fecha
    FROM sys.all_columns
),
l AS (
    SELECT CAST(x.instante AS date) AS fecha, x.equipo_num,
           MAX(x.inversor_num) AS inversor_num,
           SUM(CAST(x.seg_marcha AS int)) AS seg_marcha,
           SUM(CAST(x.arranques AS int)) AS arranques,
           SUM(CAST(x.energia_wh AS bigint)) AS wh,
           MAX(x.kwh_contador_dkwh) AS kc, MAX(x.horas_oper_contador) AS hc,
           MIN(x.bus_dc_min_v) AS bus, MAX(x.temp_motor_max_dc) AS tm,
           COUNT(*) AS muestras, COUNT(DISTINCT x.instante) AS instantes
    FROM dbo.LecturasInversor5min x
    WHERE x.instante >= @desde AND x.instante < DATEADD(DAY, 1, @hasta) AND x.equipo_num IS NOT NULL
    GROUP BY CAST(x.instante AS date), x.equipo_num
),
ev AS (
    SELECT CAST(e.instante AS date) AS fecha, e.equipo_num,
           SUM(CASE WHEN e.tipo = 'FALLA'  THEN 1 ELSE 0 END) AS fallas,
           SUM(CASE WHEN e.tipo = 'ALARMA' THEN 1 ELSE 0 END) AS alarmas
    FROM dbo.EventosInversor e
    WHERE e.instante >= @desde AND e.instante < DATEADD(DAY, 1, @hasta) AND e.equipo_num IS NOT NULL
    GROUP BY CAST(e.instante AS date), e.equipo_num
),
bl AS (
    SELECT d.fecha, m.num_nuevo AS equipo_num,
           SUM(CASE WHEN t.segmento = 'ENCENDIDO' THEN s.seg ELSE 0 END) AS seg_enc,
           SUM(CASE WHEN t.segmento = 'APAGADO'   THEN s.seg ELSE 0 END) AS seg_apa,
           SUM(CASE WHEN t.segmento = 'EVENTO'    THEN s.seg ELSE 0 END) AS seg_eve
    FROM dias d
    JOIN dbo.EstadoTramos t ON t.inicio < DATEADD(DAY, 1, d.fecha) AND ISNULL(t.fin, SYSUTCDATETIME()) > d.fecha
    JOIN v2.MapaLlaves m ON m.entidad = 'Equipo' AND m.guid_viejo = t.equipo_id
    CROSS APPLY (SELECT DATEDIFF(SECOND,
                        CASE WHEN t.inicio > d.fecha THEN t.inicio ELSE CAST(d.fecha AS datetime2(0)) END,
                        CASE WHEN ISNULL(t.fin, SYSUTCDATETIME()) < DATEADD(DAY, 1, d.fecha) THEN ISNULL(t.fin, SYSUTCDATETIME())
                             ELSE CAST(DATEADD(DAY, 1, d.fecha) AS datetime2(0)) END) AS seg) s
    GROUP BY d.fecha, m.num_nuevo
),
mn AS (
    SELECT d.fecha, m.num_nuevo AS equipo_num, SUM(s.seg) AS seg_man
    FROM dias d
    JOIN dbo.IntervencionesMantenimiento i ON i.fecha_inicio < DATEADD(DAY, 1, d.fecha) AND ISNULL(i.fecha_fin, SYSUTCDATETIME()) > d.fecha
    JOIN v2.MapaLlaves m ON m.entidad = 'Equipo' AND m.guid_viejo = i.equipo_id
    CROSS APPLY (SELECT DATEDIFF(SECOND,
                        CASE WHEN i.fecha_inicio > d.fecha THEN i.fecha_inicio ELSE CAST(d.fecha AS datetime2(0)) END,
                        CASE WHEN ISNULL(i.fecha_fin, SYSUTCDATETIME()) < DATEADD(DAY, 1, d.fecha) THEN ISNULL(i.fecha_fin, SYSUTCDATETIME())
                             ELSE CAST(DATEADD(DAY, 1, d.fecha) AS datetime2(0)) END) AS seg) s
    GROUP BY d.fecha, m.num_nuevo
),
k AS (
    SELECT fecha, equipo_num FROM l
    UNION
    SELECT fecha, equipo_num FROM bl
)
SELECT k.fecha, k.equipo_num,
       CAST(l.inversor_num AS smallint)                                  AS inversor_num,
       CAST(ISNULL(l.seg_marcha, 0) AS int)                               AS seg_marcha,
       CAST(ISNULL(l.arranques, 0) AS int)                                AS arranques,
       CAST(l.wh / 1000.0 AS decimal(12, 3))                              AS kwh,
       l.kc                                                               AS kwh_contador_ult,
       l.hc                                                               AS horas_oper_ult,
       CAST(ISNULL(ev.fallas, 0) AS smallint)                             AS fallas,
       CAST(ISNULL(ev.alarmas, 0) AS smallint)                            AS alarmas,
       CAST(l.bus AS smallint)                                            AS bus_dc_min,
       CAST(l.tm AS smallint)                                             AS temp_motor_max,
       CAST(CASE WHEN (ISNULL(bl.seg_enc, 0) + 30) / 60 > 1440 THEN 1440 ELSE (ISNULL(bl.seg_enc, 0) + 30) / 60 END AS smallint) AS min_encendido,
       CAST(CASE WHEN (ISNULL(bl.seg_apa, 0) + 30) / 60 > 1440 THEN 1440 ELSE (ISNULL(bl.seg_apa, 0) + 30) / 60 END AS smallint) AS min_apagado,
       CAST(CASE WHEN (ISNULL(bl.seg_eve, 0) + 30) / 60 > 1440 THEN 1440 ELSE (ISNULL(bl.seg_eve, 0) + 30) / 60 END AS smallint) AS min_evento,
       CAST(CASE WHEN (ISNULL(mn.seg_man, 0) + 30) / 60 > 1440 THEN 1440 ELSE (ISNULL(mn.seg_man, 0) + 30) / 60 END AS smallint) AS min_mantenimiento,
CAST(CASE WHEN dm.minutos - (ISNULL(bl.seg_enc, 0) + ISNULL(bl.seg_apa, 0) + ISNULL(bl.seg_eve, 0) + 30) / 60 < 0 THEN 0 ELSE dm.minutos - (ISNULL(bl.seg_enc, 0) + ISNULL(bl.seg_apa, 0) + ISNULL(bl.seg_eve, 0) + 30) / 60 END AS smallint) AS min_sin_datos, -- A 12/12: resto del dia sin estado, asi encendido+apagado+evento+sin_datos = minutos del dia
       CAST(ISNULL(l.muestras, 0) AS smallint)                            AS muestras
FROM k
LEFT JOIN l  ON l.fecha  = k.fecha AND l.equipo_num  = k.equipo_num
LEFT JOIN ev ON ev.fecha = k.fecha AND ev.equipo_num = k.equipo_num
LEFT JOIN bl ON bl.fecha = k.fecha AND bl.equipo_num = k.equipo_num
LEFT JOIN mn ON mn.fecha = k.fecha AND mn.equipo_num = k.equipo_num
CROSS APPLY (SELECT CASE WHEN k.fecha = CAST(SYSUTCDATETIME() AS date) THEN DATEDIFF(MINUTE, CAST(k.fecha AS datetime2(0)), SYSUTCDATETIME())
                         ELSE 1440 END AS minutos) dm;
GO
SET NOEXEC OFF;
GO
