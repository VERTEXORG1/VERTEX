SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @ini DATETIME2(0) = DATEADD(HOUR, 5, CAST('$(MES)' AS DATETIME2(0))), @fin DATETIME2(0), @pn INT;
SET @fin = DATEADD(MONTH, 1, @ini);
EXEC dbo.sp_vx_interrupciones_revisar @desde = @ini, @hasta = @fin, @planta_nuevas = @pn OUTPUT, @silencioso = 1;
PRINT '# interrupciones revisadas; cortes de planta nuevos=' + CAST(ISNULL(@pn, 0) AS VARCHAR(5));
EXEC dbo.sp_vx_cambios_estado_detectar;
PRINT '# cambios de estado detectados';
