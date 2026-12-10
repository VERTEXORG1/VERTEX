-- 60_revision.sql (minado L2 lote A): corte de produccion de julio (procedimiento normal sp_vx_produccion_corte_mes; NO es el cierre del mes), registro del minado (sp_vx_minado_indexar)
-- y revision (sp_vx_minado_revisar) de julio. Los errores quedan en MinadoError y NO detienen la corrida; al final se listan por codigo. Julio NO se cierra.
SET NOCOUNT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
EXEC dbo.sp_vx_produccion_corte_mes @mes = '2026-07-01', @instante = '2026-08-01T05:00:00', @devolver = 0;
DECLARE @c INT;
EXEC dbo.sp_vx_minado_indexar @Mes = '2026-07', @Bloque = N'L2_LOTE_A', @Guion = N'corre_loteA.sh', @Silencioso = 1, @CorridaId = @c OUTPUT;
EXEC dbo.sp_vx_minado_revisar @Mes = '2026-07', @Silencioso = 1;
SELECT '# 2026-07 errores ' + e.Codigo + ' (' + e.Estado + ') = ' + CAST(COUNT(*) AS VARCHAR(9)) FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId JOIN dbo.MinadoCorrida k ON k.CorridaId = f.CorridaId
WHERE CONVERT(VARCHAR(7), k.Mes, 120) = '2026-07' GROUP BY e.Codigo, e.Estado ORDER BY e.Codigo;
PRINT '# 2026-07 revisado';
