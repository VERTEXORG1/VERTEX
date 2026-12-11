-- 60_revision.sql (revision por linea, julio): registro (sp_vx_minado_indexar) y revision (sp_vx_minado_revisar) del mes. Los errores quedan en MinadoError y NO detienen la corrida.
SET NOCOUNT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @c INT;
EXEC dbo.sp_vx_minado_indexar @Mes = '2026-07', @Bloque = N'REVISION_POR_LINEA_JUL', @Guion = N'corre.sh', @Silencioso = 1, @CorridaId = @c OUTPUT;
EXEC dbo.sp_vx_minado_revisar @Mes = '2026-07', @Silencioso = 1;
PRINT '# julio revisado';
