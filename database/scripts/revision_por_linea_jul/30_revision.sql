-- 30_revision.sql (revision por linea, julio): derivados normales de julio con los procedimientos nuevos (corte por linea): interrupciones, cambios de estado y paros dia a dia.
-- Mismos procedimientos y rangos que minado_L3L5L6_jul/30_derivados.sql. Lo no minado de cada linea no genera nada.
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
IF dbo.fn_vx_modo_demo() <> 1 THROW 50001, N'Modo demo apagado: el corte por linea solo rige con dbo.fn_vx_modo_demo() = 1.', 1;
DECLARE @t0 DATETIME2(0) = '2026-07-01T05:00:00', @hasta DATETIME2(0) = '2026-07-28T13:00:00', @pn INT, @d DATETIME2(0), @h DATETIME2(0), @np INT = 0;
SET @d = @t0;
EXEC dbo.sp_vx_interrupciones_revisar @desde = @t0, @hasta = @hasta, @planta_nuevas = @pn OUTPUT, @silencioso = 1;
EXEC dbo.sp_vx_cambios_estado_detectar;
PRINT '# interrupciones y cambios de estado revisados (cortes de planta nuevos = ' + CAST(@pn AS VARCHAR(6)) + ')';
WHILE @d < @hasta
BEGIN
    SET @h = DATEADD(DAY, 1, @d);
    EXEC dbo.sp_vx_paros_revisar @desde = @d, @hasta = @h, @instante = @h;
    SET @d = @h; SET @np += 1;
END
PRINT '# paros revisados dia a dia: ' + CAST(@np AS VARCHAR(4)) + ' dias';
