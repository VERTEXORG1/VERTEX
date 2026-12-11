-- 60_revision.sql (minado L3/L5/L6 jul): registro (sp_vx_minado_indexar), revision (sp_vx_minado_revisar) y corte de produccion de julio. Los errores quedan en MinadoError y NO detienen la corrida.
SET NOCOUNT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @c INT;
EXEC dbo.sp_vx_minado_indexar @Mes = '2026-07', @Bloque = N'L3L5L6_JUL', @Guion = N'corre_jul.sh', @Silencioso = 1, @CorridaId = @c OUTPUT;
EXEC dbo.sp_vx_minado_revisar @Mes = '2026-07', @Silencioso = 1;
EXEC dbo.sp_vx_produccion_corte_mes @mes = '2026-07-01', @instante = '2026-08-01T05:00:00', @devolver = 0;
SELECT '# 2026-07 errores ' + e.Codigo + ' (' + e.Estado + ') = ' + CAST(COUNT(*) AS VARCHAR(9)) FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId JOIN dbo.MinadoCorrida k ON k.CorridaId = f.CorridaId
WHERE CONVERT(VARCHAR(7), k.Mes, 120) = '2026-07' GROUP BY e.Codigo, e.Estado ORDER BY e.Codigo;
SELECT '# corte lote ' + l.codigo + ' ' + lm.estado_lote + ' horas=' + CAST(lm.horas AS VARCHAR(12)) + ' m2=' + CAST(lm.m2 AS VARCHAR(14)) + ' kwh=' + CAST(lm.kwh AS VARCHAR(14))
FROM dbo.ProduccionLoteMes lm JOIN dbo.ProduccionLotes l ON l.lote_id = lm.lote_id WHERE lm.mes = '2026-07-01' AND l.linea IN (3, 5, 6) ORDER BY l.codigo;
PRINT '# julio revisado';
