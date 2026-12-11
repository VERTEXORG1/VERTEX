-- 15_cambios_cero.sql (minado L3/L5/L6 jul): los 3 relevos de CERO por falla (L5 x2, L6 x1) en el historial de tomas, ANTES de las lecturas. Procedimiento normal sp_vx_inversor_asignar_toma.
-- Sale el CERO (la toma queda vacia 50 min) y entra el de Disponibles (mismo codigo de toma). El motivo lleva la marca «MINADO L3L5L6 jul».
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @seed INT = 20260701;
--#INCLUDE plan.inc.sql
DECLARE @a UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin');
IF @a IS NULL THROW 50404, N'Falta admin.', 1;
IF EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial WHERE motivo LIKE N'MINADO L3L5L6 jul%') THROW 50005, N'Ya hay relevos de este minado.', 1;
DECLARE @sale VARCHAR(30), @entra VARCHAR(30), @caja VARCHAR(8), @toma TINYINT, @serie VARCHAR(30), @ts DATETIME2(0), @te DATETIME2(0), @f VARCHAR(4), @n INT = 0;
BEGIN TRAN;
DECLARE cr CURSOR LOCAL FAST_FORWARD FOR SELECT sale, entra, caja, toma, serie, t_sale, t_entra, falla FROM #rel ORDER BY t_sale;
OPEN cr; FETCH cr INTO @sale, @entra, @caja, @toma, @serie, @ts, @te, @f;
WHILE @@FETCH_STATUS = 0
BEGIN
    EXEC dbo.sp_vx_inversor_asignar_toma @actor_id = @a, @serie = @serie, @caja_codigo = @caja, @toma_numero = @toma, @cero_codigo = NULL,
         @motivo = N'MINADO L3L5L6 jul: falla del CERO (secuencia de desajuste, consumo, temperatura y corriente); sale al banco', @desde = @ts, @silencioso = 1;
    EXEC dbo.sp_vx_inversor_asignar_toma @actor_id = @a, @serie = @serie, @caja_codigo = @caja, @toma_numero = @toma, @cero_codigo = @entra,
         @motivo = N'MINADO L3L5L6 jul: entra el CERO de Disponibles en lugar del que fallo', @confirmar_traslado = 1, @desde = @te, @silencioso = 1;
    SET @n += 1; FETCH cr INTO @sale, @entra, @caja, @toma, @serie, @ts, @te, @f;
END
CLOSE cr; DEALLOCATE cr;
IF EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial h JOIN dbo.Equipos e ON e.equipo_id = h.equipo_id JOIN #rel r ON r.sale = e.codigo WHERE h.hasta IS NULL) THROW 50006, N'Un CERO que debia salir sigue en una toma.', 1;
IF (SELECT COUNT(DISTINCT h.toma_id) FROM dbo.TomaInversorHistorial h JOIN dbo.Equipos e ON e.equipo_id = h.equipo_id JOIN #rel r ON r.entra = e.codigo WHERE h.hasta IS NULL) <> 3 THROW 50006, N'Los 3 CEROS entrantes deben quedar cada uno en una toma.', 1;
IF EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial WHERE motivo LIKE N'MINADO L3L5L6 jul%' AND (desde IS NULL OR desde < @t0 OR desde > @t1)) THROW 50006, N'Hora de relevo NULL o fuera de julio.', 1;
COMMIT;
PRINT '# relevos de CERO hechos: ' + CAST(@n AS VARCHAR(2));
