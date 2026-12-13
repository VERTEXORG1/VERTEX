-- 80_cierre.sql (minado mensual): registro (sp_vx_minado_indexar) y revision (sp_vx_minado_revisar) de cada mes de MES_DESDE a MES, y corte de produccion por mes (sp_vx_produccion_corte_mes completo, sella ProduccionLoteEquipo) salvo diciembre (el mes sigue abierto).
-- Una vez por corrida (LINEA solo da el plan). Cada llamada en TRY/CATCH: el error se imprime y sigue.
SET NOCOUNT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
--#INCLUDE plan.inc.sql
DECLARE @md DATE = '$(MES_DESDE)', @m DATE, @c INT, @ms CHAR(7), @bloque NVARCHAR(40) = N'MENSUAL_' + REPLACE(CONVERT(CHAR(7), @mes, 120), '-', '');
SET @m = @md;
WHILE @m <= @mes
BEGIN
    SET @ms = CONVERT(CHAR(7), @m, 120);
    BEGIN TRY EXEC dbo.sp_vx_minado_indexar @Mes = @ms, @Bloque = @bloque, @Guion = N'corre_mes.sh', @Silencioso = 1, @CorridaId = @c OUTPUT; END TRY BEGIN CATCH PRINT '# ERROR indexar ' + @ms + ': ' + ERROR_MESSAGE(); END CATCH
    BEGIN TRY EXEC dbo.sp_vx_minado_revisar @Mes = @ms, @Silencioso = 1; END TRY BEGIN CATCH PRINT '# ERROR revisar ' + @ms + ': ' + ERROR_MESSAGE(); END CATCH
    IF MONTH(@m) <> 12 OR YEAR(@m) <> 2026
        BEGIN TRY EXEC dbo.sp_vx_produccion_corte_mes @mes = @m, @devolver = 0; PRINT '# 80 corte de ' + @ms + ' hecho'; END TRY BEGIN CATCH PRINT '# ERROR corte ' + @ms + ': ' + ERROR_MESSAGE(); END CATCH
    SET @m = DATEADD(MONTH, 1, @m);
END
SELECT '# ' + CONVERT(VARCHAR(7), k.Mes, 120) + ' errores ' + e.Codigo + ' (' + e.Estado + ') = ' + CAST(COUNT(*) AS VARCHAR(9)) FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId JOIN dbo.MinadoCorrida k ON k.CorridaId = f.CorridaId
WHERE e.Estado = 'ABIERTO' AND CONVERT(VARCHAR(7), k.Mes, 120) >= CONVERT(CHAR(7), @md, 120) GROUP BY CONVERT(VARCHAR(7), k.Mes, 120), e.Codigo, e.Estado ORDER BY 1;
PRINT '# 80 revision y corte listos';
