-- 50_revision.sql (minado L3 lote 2): registro (sp_vx_minado_indexar) y revision (sp_vx_minado_revisar) de julio y agosto, y corte de produccion por mes (el lote cruza de julio a agosto: ProduccionLoteMes reparte horas, m2 y kWh por mes, lote y linea).
-- Los errores quedan en MinadoError y NO detienen la corrida.
SET NOCOUNT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
--#INCLUDE plan.inc.sql
DECLARE @c INT;
EXEC dbo.sp_vx_minado_indexar @Mes = '2026-07', @Bloque = N'L3_LOTE2', @Guion = N'corre.sh', @Silencioso = 1, @CorridaId = @c OUTPUT;
EXEC dbo.sp_vx_minado_indexar @Mes = '2026-08', @Bloque = N'L3_LOTE2', @Guion = N'corre.sh', @Silencioso = 1, @CorridaId = @c OUTPUT;
EXEC dbo.sp_vx_minado_revisar @Mes = '2026-07', @Silencioso = 1;
EXEC dbo.sp_vx_minado_revisar @Mes = '2026-08', @Silencioso = 1;
EXEC dbo.sp_vx_produccion_corte_mes @mes = '2026-07-01', @instante = '2026-08-01T05:00:00', @devolver = 0;
EXEC dbo.sp_vx_produccion_corte_mes @mes = '2026-08-01', @instante = @rev_hasta, @devolver = 0;
-- (11/12, Opus) corte COMPLETO (sin @instante): es el unico que sella ProduccionLoteEquipo (consumo por CERO); en modo demo rehace las filas CORTE_MES del mes
EXEC dbo.sp_vx_produccion_corte_mes @mes = '2026-07-01', @devolver = 0;
EXEC dbo.sp_vx_produccion_corte_mes @mes = '2026-08-01', @devolver = 0;
SELECT '# ' + CONVERT(VARCHAR(7), k.Mes, 120) + ' errores ' + e.Codigo + ' (' + e.Estado + ') = ' + CAST(COUNT(*) AS VARCHAR(9)) FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId JOIN dbo.MinadoCorrida k ON k.CorridaId = f.CorridaId
WHERE CONVERT(VARCHAR(7), k.Mes, 120) IN ('2026-07', '2026-08') AND e.Estado = 'ABIERTO' GROUP BY CONVERT(VARCHAR(7), k.Mes, 120), e.Codigo, e.Estado ORDER BY 1;
SELECT '# corte lote ' + l.codigo + ' mes ' + CONVERT(VARCHAR(7), lm.mes, 120) + ' ' + lm.estado_lote + ' horas=' + CAST(lm.horas AS VARCHAR(12)) + ' piezas=' + ISNULL(CAST(lm.piezas AS VARCHAR(14)), 'NULL') + ' m2=' + ISNULL(CAST(lm.m2 AS VARCHAR(14)), 'NULL') + ' kwh=' + ISNULL(CAST(lm.kwh AS VARCHAR(14)), 'NULL')
FROM dbo.ProduccionLoteMes lm JOIN dbo.ProduccionLotes l ON l.lote_id = lm.lote_id WHERE l.linea = @lin AND lm.mes >= '2026-07-01' ORDER BY l.codigo, lm.mes;
PRINT '# 50 revision y corte por mes listos';
