-- 60_corte.sql: corte de produccion por mes (V034, procedimiento normal) y resumen por linea x lote.
SET NOCOUNT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
EXEC dbo.sp_vx_produccion_corte_mes @mes = '2026-07-01', @instante = '2026-08-01T05:00:00', @devolver = 0;
EXEC dbo.sp_vx_produccion_corte_mes @mes = '2026-08-01', @instante = '2026-09-01T05:00:00', @devolver = 0;
SELECT '# corte ' + CONVERT(VARCHAR(7), lm.mes, 120) + ' lote ' + l.codigo + ' ' + lm.estado_lote + ' horas=' + CAST(lm.horas AS VARCHAR(12)) + ' m2=' + CAST(lm.m2 AS VARCHAR(14)) + ' kwh=' + CAST(lm.kwh AS VARCHAR(14))
FROM dbo.ProduccionLoteMes lm JOIN dbo.ProduccionLotes l ON l.lote_id = lm.lote_id WHERE lm.mes IN ('2026-07-01', '2026-08-01') AND l.linea = 2 ORDER BY lm.mes, lm.desde;
