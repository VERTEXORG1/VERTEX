SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'Solo se aplica en VERTEX_V2.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- ============================================================
-- R__vw_ResumenMensual_v2.sql  (F07, esquema v2; V075/V076)
-- ResumenMensualToma/Equipo -> vw_ResumenMensualEquipo_v2 (sobre v2.ResumenDiarioEquipo); ResumenMensualNodo -> vw_ResumenMensualCaja_v2 (sobre v2.ResumenDiarioCaja).
-- No hay tabla mensual: la granularidad guardada es diaria y el mes se agrega al consultar (dias UTC, mes = dia 1 del mes de la fecha). Paros, ordenes, horas-hombre y repuestos
-- ya no se guardan por mes (se consultan en v2.Paros / v2.Intervenciones, que no se purgan). Re-ejecutable.
-- ============================================================
CREATE OR ALTER VIEW dbo.vw_ResumenMensualEquipo_v2 AS
SELECT mes = DATEFROMPARTS(YEAR(r.fecha), MONTH(r.fecha), 1), r.equipo_num, r.inversor_num,
       seg_marcha = SUM(CAST(r.seg_marcha AS BIGINT)), arranques = SUM(CAST(r.arranques AS BIGINT)), kwh = SUM(r.kwh),
       kwh_contador_ult = MAX(r.kwh_contador_ult), horas_oper_ult = MAX(r.horas_oper_ult),
       fallas = SUM(CAST(r.fallas AS INT)), alarmas = SUM(CAST(r.alarmas AS INT)), bus_dc_min = MIN(r.bus_dc_min), temp_motor_max = MAX(r.temp_motor_max),
       min_encendido = SUM(CAST(r.min_encendido AS INT)), min_apagado = SUM(CAST(r.min_apagado AS INT)), min_evento = SUM(CAST(r.min_evento AS INT)),
       min_mantenimiento = SUM(CAST(r.min_mantenimiento AS INT)), min_sin_datos = SUM(CAST(r.min_sin_datos AS INT)), dias = COUNT(*)
FROM v2.ResumenDiarioEquipo r
GROUP BY DATEFROMPARTS(YEAR(r.fecha), MONTH(r.fecha), 1), r.equipo_num, r.inversor_num;
GO
CREATE OR ALTER VIEW dbo.vw_ResumenMensualCaja_v2 AS
SELECT mes = DATEFROMPARTS(YEAR(r.fecha), MONTH(r.fecha), 1), r.caja_num,
       piezas = SUM(CAST(r.piezas AS BIGINT)), m2 = SUM(r.m2), perdida = SUM(CAST(r.perdida AS BIGINT)), obstruido_s = SUM(r.obstruido_s),
       rssi_min = MIN(r.rssi_min), reconexiones = SUM(CAST(r.reconexiones AS BIGINT)), seg_sin_red = SUM(CAST(r.seg_sin_red AS BIGINT)),
       muestras = SUM(CAST(r.muestras AS INT)), dias = COUNT(*)
FROM v2.ResumenDiarioCaja r
GROUP BY DATEFROMPARTS(YEAR(r.fecha), MONTH(r.fecha), 1), r.caja_num;
GO
