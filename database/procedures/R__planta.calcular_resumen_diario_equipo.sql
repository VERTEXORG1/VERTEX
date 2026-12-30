SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__planta.calcular_resumen_diario_equipo.sql   (F07, resumen diario)
-- ESTADOS (numero, V107): 1 Activo, 2 Inactivo, 3 Evento, 4 Mantenimiento, 5 Sin senal.
-- ESCRITA, SIN APLICAR. Requiere V075 no (solo lee); lee red.LecturasInversor5Min, bandeja.EventosInversor (FALLA/ALARMA), planta.BloquesEstado (clase 'T')
-- y mantenimiento.Intervenciones (todo por equipo_num; sin MapaLlaves).
-- Calculo del resumen diario por equipo para los dias UTC [@desde, @hasta] (@desde <= @hasta; maximo ~4000 dias).
-- Devuelve las mismas columnas que planta.ResumenDiarioEquipo (menos calculado_en). Lo usan planta.recalcular_resumen_diario
-- y planta.controlar_resumen_diario (misma formula en los dos: el control detecta cambios del detalle, no de la formula).
-- Reglas: fila si el equipo tiene lecturas ese dia o algun bloque de EstadoTramos que lo toque. Minutos de estado = segundos de
--   solape con el dia / 60 redondeados; hoy el dia mide hasta ahora. min_sin_datos = minutos del dia - (encendido+apagado+evento) (A 12/12); muestras = lecturas del dia.
-- V098: seg_marcha_unica = suma por instante del MAX(seg_marcha) (seg_marcha suma todos los inversores);
--   inversor_min_num = MIN(inversor_num), NULL si hubo mas de dos inversores (leer el detalle) o no hubo lecturas;
--   lecturas_tarde = lecturas con atraso_min <> 0. Dia sin lecturas: 0 / NULL / 0.
-- V100: instantes = instantes distintos del equipo en el dia; pot_seg = suma de pot_prom_w x seg_marcha (NULL cuenta 0). Dia sin lecturas: 0 / 0.
-- REVERSA: DROP FUNCTION planta.calcular_resumen_diario_equipo;
-- ============================================================
CREATE OR ALTER FUNCTION planta.calcular_resumen_diario_equipo (@desde date, @hasta date)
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
           MAX(x.inversor_num) AS inversor_num, MIN(x.inversor_num) AS inversor_min, COUNT(DISTINCT x.inversor_num) AS inversores,
           SUM(CAST(x.seg_marcha AS int)) AS seg_marcha, SUM(CAST(x.arranques AS int)) AS arranques,
           SUM(CAST(x.energia_wh AS bigint)) AS wh, MAX(x.kwh_contador_dkwh) AS kc, MAX(x.horas_oper_contador) AS hc,
           MIN(x.bus_dc_min_v) AS bus, MAX(x.temp_motor_max_dc) AS tm, COUNT(*) AS muestras, COUNT(DISTINCT x.instante) AS instantes,
           SUM(CASE WHEN x.atraso_min <> 0 THEN 1 ELSE 0 END) AS tarde,
           SUM(CAST(ISNULL(x.pot_prom_w, 0) AS bigint) * ISNULL(x.seg_marcha, 0)) AS pot_seg
    FROM red.LecturasInversor5Min x
    WHERE x.instante >= @desde AND x.instante < DATEADD(DAY, 1, @hasta) AND x.equipo_num IS NOT NULL
    GROUP BY CAST(x.instante AS date), x.equipo_num
),
u AS (
    -- marcha unica: dos inversores pueden reportar el mismo equipo en el mismo instante. CTE aparte (no ventana): medido mas rapido
    SELECT fecha, equipo_num, SUM(seg) AS seg_unica
    FROM (SELECT CAST(x.instante AS date) AS fecha, x.equipo_num, MAX(CAST(x.seg_marcha AS int)) AS seg
          FROM red.LecturasInversor5Min x
          WHERE x.instante >= @desde AND x.instante < DATEADD(DAY, 1, @hasta) AND x.equipo_num IS NOT NULL
          GROUP BY CAST(x.instante AS date), x.equipo_num, x.instante) g
    GROUP BY fecha, equipo_num
),
ev AS (
    SELECT CAST(e.instante AS date) AS fecha, e.equipo_num,
           SUM(CASE WHEN e.tipo = 'FALLA'  THEN 1 ELSE 0 END) AS fallas,
           SUM(CASE WHEN e.tipo = 'ALARMA' THEN 1 ELSE 0 END) AS alarmas
    FROM bandeja.EventosInversor e
    WHERE e.tipo IN ('FALLA', 'ALARMA') AND e.instante >= @desde AND e.instante < DATEADD(DAY, 1, @hasta) AND e.equipo_num IS NOT NULL
    GROUP BY CAST(e.instante AS date), e.equipo_num
),
bl AS (
    SELECT d.fecha, t.equipo_num,
           SUM(CASE WHEN t.segmento = 1 THEN s.seg ELSE 0 END) AS seg_enc,
           SUM(CASE WHEN t.segmento = 2   THEN s.seg ELSE 0 END) AS seg_apa,
           SUM(CASE WHEN t.segmento = 3    THEN s.seg ELSE 0 END) AS seg_eve
    FROM dias d
    JOIN planta.BloquesEstado t ON t.clase = 'T' AND t.inicio < DATEADD(DAY, 1, d.fecha) AND ISNULL(t.fin, SYSUTCDATETIME()) > d.fecha
    CROSS APPLY (SELECT DATEDIFF(SECOND,
                        CASE WHEN t.inicio > d.fecha THEN t.inicio ELSE CAST(d.fecha AS datetime2(0)) END,
                        CASE WHEN ISNULL(t.fin, SYSUTCDATETIME()) < DATEADD(DAY, 1, d.fecha) THEN ISNULL(t.fin, SYSUTCDATETIME())
                             ELSE CAST(DATEADD(DAY, 1, d.fecha) AS datetime2(0)) END) AS seg) s
    GROUP BY d.fecha, t.equipo_num
),
mn AS (
    SELECT d.fecha, i.equipo_num, SUM(s.seg) AS seg_man
    FROM dias d
    JOIN mantenimiento.Intervenciones i ON i.equipo_num IS NOT NULL AND i.fecha_inicio < DATEADD(DAY, 1, d.fecha) AND ISNULL(i.fecha_fin, SYSUTCDATETIME()) > d.fecha
    CROSS APPLY (SELECT DATEDIFF(SECOND,
                        CASE WHEN i.fecha_inicio > d.fecha THEN i.fecha_inicio ELSE CAST(d.fecha AS datetime2(0)) END,
                        CASE WHEN ISNULL(i.fecha_fin, SYSUTCDATETIME()) < DATEADD(DAY, 1, d.fecha) THEN ISNULL(i.fecha_fin, SYSUTCDATETIME())
                             ELSE CAST(DATEADD(DAY, 1, d.fecha) AS datetime2(0)) END) AS seg) s
    GROUP BY d.fecha, i.equipo_num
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
       CAST(ISNULL(l.muestras, 0) AS smallint)                            AS muestras,
       CAST(ISNULL(u.seg_unica, 0) AS int)                                AS seg_marcha_unica,
       CAST(CASE WHEN l.inversores <= 2 THEN l.inversor_min END AS smallint) AS inversor_min_num,
       CAST(ISNULL(l.tarde, 0) AS int)                                    AS lecturas_tarde,
       CAST(ISNULL(l.instantes, 0) AS int)                                AS instantes,
       CAST(ISNULL(l.pot_seg, 0) AS bigint)                               AS pot_seg
FROM k
LEFT JOIN l  ON l.fecha  = k.fecha AND l.equipo_num  = k.equipo_num
LEFT JOIN u  ON u.fecha  = k.fecha AND u.equipo_num  = k.equipo_num
LEFT JOIN ev ON ev.fecha = k.fecha AND ev.equipo_num = k.equipo_num
LEFT JOIN bl ON bl.fecha = k.fecha AND bl.equipo_num = k.equipo_num
LEFT JOIN mn ON mn.fecha = k.fecha AND mn.equipo_num = k.equipo_num
CROSS APPLY (SELECT CASE WHEN k.fecha = CAST(SYSUTCDATETIME() AS date) THEN DATEDIFF(MINUTE, CAST(k.fecha AS datetime2(0)), SYSUTCDATETIME())
                         ELSE 1440 END AS minutos) dm;
GO
GO
