-- Bloque 4, paso 1 (17/12/2026): prueba de los procedimientos que no tenian caso real.
-- Cada caso corre en su propia transaccion y se deshace (ROLLBACK). No cambia datos.
-- Salida: caso | esperado | obtenido | OK/FALLO | mensaje.
SET NOCOUNT ON;
DECLARE @admin UNIQUEIDENTIFIER = (SELECT usuario_id FROM v2.Usuarios WHERE username = 'admin');
DECLARE @r TABLE (n INT IDENTITY, caso NVARCHAR(120), esperado VARCHAR(10), obtenido VARCHAR(10), msg NVARCHAR(400));
DECLARE @cant_antes TABLE (t SYSNAME, n BIGINT);
INSERT @cant_antes SELECT 'Intervenciones', COUNT_BIG(*) FROM v2.Intervenciones
UNION ALL SELECT 'PlanesMantenimiento', COUNT_BIG(*) FROM v2.PlanesMantenimiento
UNION ALL SELECT 'Equipos', COUNT_BIG(*) FROM v2.Equipos
UNION ALL SELECT 'ProduccionLotes', COUNT_BIG(*) FROM v2.ProduccionLotes
UNION ALL SELECT 'ArchivosDetalle', COUNT_BIG(*) FROM v2.ArchivosDetalle;
DECLARE @m2_antes DECIMAL(12,2) = (SELECT m2_programados FROM v2.ProduccionLotes WHERE lote_id = 271);
DECLARE @nom_antes NVARCHAR(100) = (SELECT nombre FROM v2.Equipos WHERE equipo_num = 153);
DECLARE @e VARCHAR(10), @m NVARCHAR(400), @ini DATETIME2(3) = DATEADD(HOUR, -3, SYSUTCDATETIME()), @fin DATETIME2(3) = DATEADD(MINUTE, -5, SYSUTCDATETIME()), @num INT;

-- 1. intervencion_cerrar: abrir orden, pasar a EN_CURSO y CERRAR
BEGIN TRY BEGIN TRAN;
  EXEC dbo.sp_vx_registrar_intervencion_v2 @equipo_num = 153, @tipo_mantenimiento = 'MECANICO', @fecha_inicio = @ini,
       @registrado_por = @admin, @motivo = N'Prueba bloque 4, se deshace', @estado = 'ABIERTA';
  SET @num = (SELECT MAX(intervencion_num) FROM v2.Intervenciones);
  EXEC dbo.sp_vx_intervencion_cerrar_v2 @actor_id = @admin, @intervencion_num = @num, @accion = 'EN_CURSO';
  EXEC dbo.sp_vx_intervencion_cerrar_v2 @actor_id = @admin, @intervencion_num = @num, @accion = 'CERRAR',
       @fecha_fin = @fin, @hallazgos = N'prueba', @acciones = N'prueba', @trabajo_min = 60;
  SELECT @e = 'OK', @m = CONCAT(N'estado final ', (SELECT estado FROM v2.Intervenciones WHERE intervencion_num = @num));
  ROLLBACK;
END TRY BEGIN CATCH IF XACT_STATE() <> 0 ROLLBACK; SELECT @e = CAST(ERROR_NUMBER() AS VARCHAR(10)), @m = ERROR_MESSAGE(); END CATCH;
INSERT @r VALUES (N'intervencion_cerrar: abrir > EN_CURSO > CERRAR', 'OK', @e, @m);

BEGIN TRY BEGIN TRAN;
  EXEC dbo.sp_vx_intervencion_cerrar_v2 @actor_id = @admin, @intervencion_num = 1, @accion = 'CERRAR';
  SELECT @e = 'OK', @m = NULL; ROLLBACK;
END TRY BEGIN CATCH IF XACT_STATE() <> 0 ROLLBACK; SELECT @e = CAST(ERROR_NUMBER() AS VARCHAR(10)), @m = ERROR_MESSAGE(); END CATCH;
INSERT @r VALUES (N'intervencion_cerrar: orden ya cerrada', '50409', @e, @m);

-- 2. plan_mantenimiento_guardar
BEGIN TRY BEGIN TRAN;
  EXEC dbo.sp_vx_plan_mantenimiento_guardar_v2 @actor_id = @admin, @tipo_equipo_num = 1, @base = 'CALENDARIO', @cada_dias = 90,
       @duracion_min = 120, @vigente_desde = '2027-01-01', @motivo = N'Prueba bloque 4, se deshace';
  SELECT @e = 'OK', @m = CONCAT(N'planes en la transaccion: ', (SELECT COUNT(*) FROM v2.PlanesMantenimiento)); ROLLBACK;
END TRY BEGIN CATCH IF XACT_STATE() <> 0 ROLLBACK; SELECT @e = CAST(ERROR_NUMBER() AS VARCHAR(10)), @m = ERROR_MESSAGE(); END CATCH;
INSERT @r VALUES (N'plan_mantenimiento_guardar: plan nuevo CERO desde 2027-01', 'OK', @e, @m);

BEGIN TRY BEGIN TRAN;
  EXEC dbo.sp_vx_plan_mantenimiento_guardar_v2 @actor_id = @admin, @tipo_equipo_num = 1, @base = 'CONDICION', @duracion_min = 60,
       @vigente_desde = '2027-01-01', @motivo = N'Prueba bloque 4, se deshace';
  SELECT @e = 'OK', @m = NULL; ROLLBACK;
END TRY BEGIN CATCH IF XACT_STATE() <> 0 ROLLBACK; SELECT @e = CAST(ERROR_NUMBER() AS VARCHAR(10)), @m = ERROR_MESSAGE(); END CATCH;
INSERT @r VALUES (N'plan_mantenimiento_guardar: condicion sin variable', '50400', @e, @m);

-- 3. toma_configurar
BEGIN TRY BEGIN TRAN;
  EXEC dbo.sp_vx_toma_configurar_v2 @actor_id = @admin, @caja_codigo = 'L1-C01', @accion = 'AGREGAR', @numero = 9, @motivo = N'Prueba bloque 4';
  SELECT @e = 'OK', @m = NULL; ROLLBACK;
END TRY BEGIN CATCH IF XACT_STATE() <> 0 ROLLBACK; SELECT @e = CAST(ERROR_NUMBER() AS VARCHAR(10)), @m = ERROR_MESSAGE(); END CATCH;
INSERT @r VALUES (N'toma_configurar: agregar toma 9 sin inversor', '50404', @e, @m);

BEGIN TRY BEGIN TRAN;
  EXEC dbo.sp_vx_toma_configurar_v2 @actor_id = @admin, @caja_codigo = 'L1-C01', @accion = 'QUITAR', @numero = 1, @motivo = N'Prueba bloque 4';
  SELECT @e = 'OK', @m = NULL; ROLLBACK;
END TRY BEGIN CATCH IF XACT_STATE() <> 0 ROLLBACK; SELECT @e = CAST(ERROR_NUMBER() AS VARCHAR(10)), @m = ERROR_MESSAGE(); END CATCH;
INSERT @r VALUES (N'toma_configurar: quitar toma 1 sin CERO', 'OK', @e, @m);

BEGIN TRY BEGIN TRAN;
  EXEC dbo.sp_vx_toma_configurar_v2 @actor_id = @admin, @caja_codigo = 'L1-C01', @accion = 'QUITAR', @numero = 3, @motivo = N'Prueba bloque 4';
  SELECT @e = 'OK', @m = NULL; ROLLBACK;
END TRY BEGIN CATCH IF XACT_STATE() <> 0 ROLLBACK; SELECT @e = CAST(ERROR_NUMBER() AS VARCHAR(10)), @m = ERROR_MESSAGE(); END CATCH;
INSERT @r VALUES (N'toma_configurar: quitar toma 3 con CERO', '50409', @e, @m);

BEGIN TRY BEGIN TRAN;
  EXEC dbo.sp_vx_toma_configurar_v2 @actor_id = @admin, @caja_codigo = 'ZZ-C99', @accion = 'AGREGAR', @numero = 1, @motivo = N'Prueba bloque 4';
  SELECT @e = 'OK', @m = NULL; ROLLBACK;
END TRY BEGIN CATCH IF XACT_STATE() <> 0 ROLLBACK; SELECT @e = CAST(ERROR_NUMBER() AS VARCHAR(10)), @m = ERROR_MESSAGE(); END CATCH;
INSERT @r VALUES (N'toma_configurar: caja inexistente', '50404', @e, @m);

-- 4. equipo_guardar
BEGIN TRY BEGIN TRAN;
  EXEC dbo.sp_vx_equipo_guardar_v2 @actor_id = @admin, @codigo = 'CERO-001', @nombre = N'CERO-001 prueba', @motivo = N'Prueba bloque 4';
  SELECT @e = 'OK', @m = CONCAT(N'nombre en la transaccion: ', (SELECT nombre FROM v2.Equipos WHERE equipo_num = 153)); ROLLBACK;
END TRY BEGIN CATCH IF XACT_STATE() <> 0 ROLLBACK; SELECT @e = CAST(ERROR_NUMBER() AS VARCHAR(10)), @m = ERROR_MESSAGE(); END CATCH;
INSERT @r VALUES (N'equipo_guardar: renombrar CERO-001', 'OK', @e, @m);

BEGIN TRY BEGIN TRAN;
  EXEC dbo.sp_vx_equipo_guardar_v2 @actor_id = @admin, @codigo = 'CERO-001', @activo = 0, @motivo = N'Prueba bloque 4';
  SELECT @e = 'OK', @m = NULL; ROLLBACK;
END TRY BEGIN CATCH IF XACT_STATE() <> 0 ROLLBACK; SELECT @e = CAST(ERROR_NUMBER() AS VARCHAR(10)), @m = ERROR_MESSAGE(); END CATCH;
INSERT @r VALUES (N'equipo_guardar: baja de CERO con inversor', '50409', @e, @m);

BEGIN TRY BEGIN TRAN;
  EXEC dbo.sp_vx_equipo_guardar_v2 @actor_id = @admin, @codigo = 'CERO-001', @motivo = NULL;
  SELECT @e = 'OK', @m = NULL; ROLLBACK;
END TRY BEGIN CATCH IF XACT_STATE() <> 0 ROLLBACK; SELECT @e = CAST(ERROR_NUMBER() AS VARCHAR(10)), @m = ERROR_MESSAGE(); END CATCH;
INSERT @r VALUES (N'equipo_guardar: sin motivo', '50400', @e, @m);

-- 5. cierre_mes_archivar (noviembre compilado, sin archivos DATOS_5MIN)
BEGIN TRY BEGIN TRAN;
  EXEC dbo.sp_vx_cierre_mes_archivar_v2 @actor_id = @admin, @mes = '2026-11-01', @restauracion_ok = 0;
  SELECT @e = 'OK', @m = NULL; ROLLBACK;
END TRY BEGIN CATCH IF XACT_STATE() <> 0 ROLLBACK; SELECT @e = CAST(ERROR_NUMBER() AS VARCHAR(10)), @m = ERROR_MESSAGE(); END CATCH;
INSERT @r VALUES (N'cierre_mes_archivar: sin prueba de restauracion', '50400', @e, @m);

BEGIN TRY BEGIN TRAN;
  EXEC dbo.sp_vx_cierre_mes_archivar_v2 @actor_id = @admin, @mes = '2026-11-01', @restauracion_ok = 1;
  SELECT @e = 'OK', @m = NULL; ROLLBACK;
END TRY BEGIN CATCH IF XACT_STATE() <> 0 ROLLBACK; SELECT @e = CAST(ERROR_NUMBER() AS VARCHAR(10)), @m = ERROR_MESSAGE(); END CATCH;
INSERT @r VALUES (N'cierre_mes_archivar: sin archivos DATOS_5MIN', '50409', @e, @m);

BEGIN TRY BEGIN TRAN;
  EXEC dbo.sp_vx_cierre_mes_archivar_v2 @actor_id = @admin, @mes = '2026-08-01', @restauracion_ok = 1;
  SELECT @e = 'OK', @m = NULL; ROLLBACK;
END TRY BEGIN CATCH IF XACT_STATE() <> 0 ROLLBACK; SELECT @e = CAST(ERROR_NUMBER() AS VARCHAR(10)), @m = ERROR_MESSAGE(); END CATCH;
INSERT @r VALUES (N'cierre_mes_archivar: mes no compilado', '50404', @e, @m);

-- 6. programa_modificar_v2 (lote 271 del programa 41, en proceso)
BEGIN TRY BEGIN TRAN;
  EXEC dbo.sp_vx_programa_modificar_v2 @actor_id = @admin, @programa_id = 41, @motivo = N'Prueba bloque 4, se deshace',
       @cambios = N'[{"lote_id":271,"m2_programados":"72500"}]';
  SELECT @e = 'OK', @m = CONCAT(N'm2 en la transaccion: ', (SELECT m2_programados FROM v2.ProduccionLotes WHERE lote_id = 271)); ROLLBACK;
END TRY BEGIN CATCH IF XACT_STATE() <> 0 ROLLBACK; SELECT @e = CAST(ERROR_NUMBER() AS VARCHAR(10)), @m = ERROR_MESSAGE(); END CATCH;
INSERT @r VALUES (N'programa_modificar: m2 del lote 271', 'OK', @e, @m);

BEGIN TRY BEGIN TRAN;
  EXEC dbo.sp_vx_programa_modificar_v2 @actor_id = @admin, @programa_id = 41, @motivo = N'corto',
       @cambios = N'[{"lote_id":271,"m2_programados":"72500"}]';
  SELECT @e = 'OK', @m = NULL; ROLLBACK;
END TRY BEGIN CATCH IF XACT_STATE() <> 0 ROLLBACK; SELECT @e = CAST(ERROR_NUMBER() AS VARCHAR(10)), @m = ERROR_MESSAGE(); END CATCH;
INSERT @r VALUES (N'programa_modificar: motivo corto', '50400', @e, @m);

BEGIN TRY BEGIN TRAN;
  EXEC dbo.sp_vx_programa_modificar_v2 @actor_id = @admin, @programa_id = 41, @motivo = N'Prueba bloque 4, se deshace',
       @cambios = N'[{"lote_id":1,"m2_programados":"100"}]';
  SELECT @e = 'OK', @m = NULL; ROLLBACK;
END TRY BEGIN CATCH IF XACT_STATE() <> 0 ROLLBACK; SELECT @e = CAST(ERROR_NUMBER() AS VARCHAR(10)), @m = ERROR_MESSAGE(); END CATCH;
INSERT @r VALUES (N'programa_modificar: lote de otro programa', '50404', @e, @m);

-- Resultado
SELECT n, caso, esperado, obtenido, CASE WHEN esperado = obtenido THEN 'OK' ELSE 'FALLO' END AS res, LEFT(msg, 110) AS msg FROM @r ORDER BY n;
-- Nada cambio
SELECT a.t, a.n AS antes, d.n AS despues, CASE WHEN a.n = d.n THEN 'igual' ELSE 'CAMBIO' END AS chk
FROM @cant_antes a JOIN (SELECT 'Intervenciones' t, COUNT_BIG(*) n FROM v2.Intervenciones
  UNION ALL SELECT 'PlanesMantenimiento', COUNT_BIG(*) FROM v2.PlanesMantenimiento
  UNION ALL SELECT 'Equipos', COUNT_BIG(*) FROM v2.Equipos
  UNION ALL SELECT 'ProduccionLotes', COUNT_BIG(*) FROM v2.ProduccionLotes
  UNION ALL SELECT 'ArchivosDetalle', COUNT_BIG(*) FROM v2.ArchivosDetalle) d ON d.t = a.t;
SELECT CASE WHEN (SELECT m2_programados FROM v2.ProduccionLotes WHERE lote_id = 271) = @m2_antes
             AND (SELECT nombre FROM v2.Equipos WHERE equipo_num = 153) = @nom_antes THEN 'lote 271 y CERO-001 intactos' ELSE 'CAMBIO en lote 271 o CERO-001' END AS chk;
SELECT @@TRANCOUNT AS trancount_final;
