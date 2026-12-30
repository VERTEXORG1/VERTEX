SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__planta.ResumenMensualEquipo.sql  (F07, esquema v2; V075/V076)
-- ResumenMensualPunto/Equipo -> planta.ResumenMensualEquipo (sobre planta.ResumenDiarioEquipo).
-- No hay tabla mensual: la granularidad guardada es diaria y el mes se agrega al consultar (dias UTC, mes = dia 1 del mes de la fecha). Paros, ordenes, horas-hombre y repuestos
-- ya no se guardan por mes (se consultan en bandeja.Paros / mantenimiento.Intervenciones, que no se purgan). Re-ejecutable.
-- ============================================================
CREATE OR ALTER VIEW planta.ResumenMensualEquipo AS
SELECT mes = DATEFROMPARTS(YEAR(r.fecha), MONTH(r.fecha), 1), r.equipo_num, r.inversor_num,
       seg_marcha = SUM(CAST(r.seg_marcha AS BIGINT)), arranques = SUM(CAST(r.arranques AS BIGINT)), kwh = SUM(r.kwh),
       kwh_contador_ult = MAX(r.kwh_contador_ult), horas_oper_ult = MAX(r.horas_oper_ult),
       fallas = SUM(CAST(r.fallas AS INT)), alarmas = SUM(CAST(r.alarmas AS INT)), bus_dc_min = MIN(r.bus_dc_min), temp_motor_max = MAX(r.temp_motor_max),
       min_encendido = SUM(CAST(r.min_encendido AS INT)), min_apagado = SUM(CAST(r.min_apagado AS INT)), min_evento = SUM(CAST(r.min_evento AS INT)),
       min_mantenimiento = SUM(CAST(r.min_mantenimiento AS INT)), min_sin_datos = SUM(CAST(r.min_sin_datos AS INT)), dias = COUNT(*)
FROM planta.ResumenDiarioEquipo r
GROUP BY DATEFROMPARTS(YEAR(r.fecha), MONTH(r.fecha), 1), r.equipo_num, r.inversor_num;
GO
