-- 60_revision.sql (minado L2 jul-ago): registro del minado (sp_vx_minado_indexar) y revision (sp_vx_minado_revisar) de UN mes ($(MES) = 2026-07 o 2026-08). Los errores quedan en la tabla de errores
-- del minado (MinadoError) y NO detienen la corrida; al final se listan por codigo.
SET NOCOUNT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @c INT;
EXEC dbo.sp_vx_minado_indexar @Mes = '$(MES)', @Bloque = N'L2_JUL_AGO', @Guion = N'corre_L2.sh', @Silencioso = 1, @CorridaId = @c OUTPUT;
EXEC dbo.sp_vx_minado_revisar @Mes = '$(MES)', @Silencioso = 1;
SELECT '# $(MES) errores ' + e.Codigo + ' (' + e.Estado + ') = ' + CAST(COUNT(*) AS VARCHAR(9)) FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId JOIN dbo.MinadoCorrida k ON k.CorridaId = f.CorridaId
WHERE CONVERT(VARCHAR(7), k.Mes, 120) = '$(MES)' GROUP BY e.Codigo, e.Estado ORDER BY e.Codigo;
PRINT '# $(MES) revisado';
