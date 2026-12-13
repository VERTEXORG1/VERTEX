-- 30_derivados.sql (minado L3 lote 2): derivados normales de las lecturas, con @desde EXPLICITO = inicio del dia 16/07 de Colombia (05:00 UTC): interrupciones, cambios de estado y paros dia a dia hasta el fin de las lecturas.
-- El paro de cambio de referencia ya lo registro la etapa 15. La revision del corte por linea (muro) recorta cada linea a su ultima lectura: L3 avanza sola hasta el 11/08 13:45 UTC; L2, L5 y L6 no cambian (idempotente; 00_conteo lo comprueba).
-- Avisos SIN_DATOS CERRADOS falsos de los 9 CEROS de L3 (detectado 21/07): ver etapa 00 (BORRA_SD) y README. Los CEROS apagados (070, 040, 046, 055) envian sonda: no deberian generar SIN_DATOS (README, duda 3).
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
--#INCLUDE plan.inc.sql
DECLARE @l0 DATETIME2(0) = @l0run;
IF NOT EXISTS (SELECT 1 FROM dbo.LecturasInversor5min li JOIN dbo.Tomas tm ON tm.toma_num = li.toma_num JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id WHERE cj.linea = @lin AND li.instante > @l0)
    PRINT '# AVISO 30: sin lecturas nuevas de la linea';
DECLARE @pn INT, @d DATETIME2(0) = @rev_desde, @h DATETIME2(0), @np INT = 0;
BEGIN TRY EXEC dbo.sp_vx_interrupciones_revisar @desde = @rev_desde, @hasta = @rev_hasta, @planta_nuevas = @pn OUTPUT, @silencioso = 1; END TRY BEGIN CATCH PRINT '# ERROR interrupciones: ' + ERROR_MESSAGE(); END CATCH
-- (11/12, Opus) el detector va dentro del bucle diario con @hasta: revisar todo de una vez dejaba SIN_DATOS falsos con lecturas parciales
PRINT '# 30 interrupciones y cambios de estado revisados desde ' + CONVERT(VARCHAR(19), @rev_desde, 120) + ' UTC';
WHILE @d < @rev_hasta
BEGIN
    SET @h = DATEADD(DAY, 1, @d);
    BEGIN TRY
    EXEC dbo.sp_vx_cambios_estado_detectar @hasta = @h;
    EXEC dbo.sp_vx_paros_revisar @desde = @d, @hasta = @h, @instante = @h;
    END TRY BEGIN CATCH PRINT '# ERROR derivados dia ' + CONVERT(VARCHAR(10), @d, 120) + ': ' + ERROR_MESSAGE(); END CATCH
    SET @d = @h; SET @np += 1;
END
PRINT '# 30 paros revisados dia a dia: ' + CAST(@np AS VARCHAR(4)) + ' dias';
