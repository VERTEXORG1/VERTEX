SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO
-- ============================================================
-- V080__v2_vw_produccion_lote_mes_m2.sql   (F07, esquema v2)
-- ESCRITA, SIN APLICAR. Ejecutar solo en VERTEX_V2 despues de V058 y V076:
--   sqlcmd -S localhost -E -d VERTEX_V2 -I -i V080__v2_vw_produccion_lote_mes_m2.sql
-- Agrega la columna m2 (al FINAL; las demas columnas y su orden no cambian) a v2.vw_ProduccionLoteMes (definida en V058, etapa B). Solo recrea la vista (CREATE OR ALTER): no toca tablas ni datos.
-- FUENTE DEL m2 (por lote x mes): piezas del sensor de fin de linea x area de la corrida.
--   v2.ResumenDiarioCaja (V076: piezas por dia local UTC-5 y caja) de las cajas con sensor_piezas = 1 del sistema de cada corrida (v2.CorridasLote), en los dias locales de la corrida
--   (de CAST(DATEADD(HOUR,-5,inicio_real) AS date) a CAST(DATEADD(HOUR,-5,fin_real o ahora) AS date): la misma regla de dias de v2.vw_CorridaCajas), dentro del mes (mes .. fin del mes),
--   m2 = SUM(piezas) x CorridasLote.area_m2 (el formato de ESA corrida, igual que sp_vx_produccion_corte_mes_v2 y fn_vx_produccion_tramo_resumen_v2).
--   Por que no otra fuente: ProduccionLoteCierre solo trae m2 censado/digitado de TODO el lote (sin mes); CorridasLote.m2_prom/m2_primera.. son de toda la corrida (sin mes) y solo existen selladas;
--   ResumenDiarioCaja es la unica que conserva el detalle por dia tras cerrar el mes (el detalle de 5 min se archiva) y el dia local coincide con el corte de mes (05:00 UTC).
--   Se usa piezas x area (no ResumenDiarioCaja.m2) para que el m2 del mes use el formato de la corrida, no el vigente del dia.
-- LIMITES: (1) el primer y ultimo dia de cada corrida cuentan completos (el resumen es diario); si dos corridas del mismo sistema comparten un dia limite, ese dia se cuenta en ambas.
--   El corte exacto por hora sigue siendo sp_vx_produccion_corte_mes_v2. (2) m2 = NULL si no hay filas de resumen (no 0): sin dato no es cero. (3) Lote sin corrida con inicio_real: m2 NULL.
-- IDEMPOTENTE. V058 (etapa B) recrea esta vista SIN m2 si se vuelve a ejecutar: despues de re-correr V058, reaplicar V080.
-- REVERSA: reaplicar la definicion de V058 (CREATE OR ALTER VIEW v2.vw_ProduccionLoteMes ... sin la columna m2); el backend (c3.repository.ts) vuelve a leer m2 como NULL.
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'V080: solo se ejecuta en VERTEX_V2 (base actual: %s).', 16, 1, N'otra');
    SET NOEXEC ON;
END;
GO

IF OBJECT_ID(N'v2.vw_ProduccionLoteMes', N'V') IS NULL OR OBJECT_ID(N'v2.ResumenDiarioCaja', N'U') IS NULL
   OR OBJECT_ID(N'v2.CorridasLote', N'U') IS NULL OR OBJECT_ID(N'v2.Cajas', N'U') IS NULL
BEGIN
    RAISERROR(N'V080: falta V058 (vw_ProduccionLoteMes, CorridasLote), V076 (ResumenDiarioCaja) o v2.Cajas.', 16, 1);
    SET NOEXEC ON;
END;
GO

CREATE OR ALTER VIEW v2.vw_ProduccionLoteMes AS
SELECT e.lote_id, e.mes,
       COUNT(*)                              AS equipos,
       SUM(e.kwh)                            AS kwh,
       SUM(e.seg_marcha)                     AS seg_marcha,
       CAST(SUM(e.seg_marcha) / 3600.0 AS decimal(12, 2)) AS horas_marcha,
       SUM(e.arranques)                      AS arranques,
       MAX(e.sellado_en)                     AS calculado_en,
       l.estado                              AS estado_lote,
       mm.m2                                 AS m2
FROM v2.ProduccionLoteEquipo e
JOIN v2.ProduccionLotes l ON l.lote_id = e.lote_id
OUTER APPLY (SELECT CAST(SUM(CAST(p.piezas AS decimal(18, 4)) * p.area_m2) AS decimal(14, 4)) AS m2
             FROM (SELECT t.tramo_id, t.area_m2, SUM(r.piezas) AS piezas
                   FROM v2.CorridasLote t
                   JOIN v2.Cajas c ON c.sistema_id = t.sistema_id AND c.sensor_piezas = 1
                   JOIN v2.ResumenDiarioCaja r ON r.caja_num = c.caja_num
                                              AND r.fecha >= e.mes
                                              AND r.fecha <= EOMONTH(e.mes)
                                              AND r.fecha >= CAST(DATEADD(HOUR, -5, t.inicio_real) AS date)
                                              AND r.fecha <= CAST(DATEADD(HOUR, -5, ISNULL(t.fin_real, SYSUTCDATETIME())) AS date)
                   WHERE t.lote_id = e.lote_id AND t.inicio_real IS NOT NULL
                   GROUP BY t.tramo_id, t.area_m2) p) mm
GROUP BY e.lote_id, e.mes, l.estado, mm.m2;
GO
SET NOEXEC OFF;
GO
