-- 30_derivados.sql (minado L3/L5/L6 jul): derivados normales de las lecturas (interrupciones, cambios de estado, paros dia a dia hasta el 27/07). No hay paros programados en julio (sin cambios de formato).
-- Nota: los procedimientos revisan el rango completo, tambien los dias de L2 (idempotentes; ver README, riesgo 2).
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @seed INT = 20260701;
--#INCLUDE plan.inc.sql
IF NOT EXISTS (SELECT 1 FROM dbo.LecturasInversor5min li JOIN dbo.Tomas tm ON tm.toma_num = li.toma_num JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id WHERE cj.linea IN (3, 5, 6) AND li.instante > @t0 AND li.instante <= @t1)
    THROW 50002, N'No hay lecturas de L3/L5/L6: corre antes la etapa 20.', 1;
DECLARE @hasta DATETIME2(0) = (SELECT DATEADD(DAY, 1, MAX(fin)) FROM #plan), @pn INT, @d DATETIME2(0) = @t0, @h DATETIME2(0), @np INT = 0;
EXEC dbo.sp_vx_interrupciones_revisar @desde = @t0, @hasta = @hasta, @planta_nuevas = @pn OUTPUT, @silencioso = 1;
EXEC dbo.sp_vx_cambios_estado_detectar;
PRINT '# interrupciones y cambios de estado revisados';
WHILE @d < @hasta
BEGIN
    SET @h = DATEADD(DAY, 1, @d);
    EXEC dbo.sp_vx_paros_revisar @desde = @d, @hasta = @h, @instante = @h;
    SET @d = @h; SET @np += 1;
END
PRINT '# paros revisados dia a dia: ' + CAST(@np AS VARCHAR(4)) + ' dias';
