SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- sp_2c5_correcciones_pruebas.sql
-- Pruebas de las correcciones 2c-5 (requiere V045 y los 4 procedimientos aplicados):
--   1) sp_vx_inversor_registrar: editar con otro @modelo resuelve modelo_inversor_id (GA500-L1C01T1 -> 'Por confirmar' = id 2 y vuelta).
--   2) sp_vx_sonda_registrar: @motivo al final (va a Auditoria.motivo; llamada posicional antigua sigue valida).
--   3) sp_vx_sonda_editar (nuevo).  4) sp_vx_umbral_inversor_guardar con @actor_id.
-- Cada caso corre en su propia transaccion con ROLLBACK: no queda nada. Imprime OK/FALLO por caso y sale con error 51000 si alguno falla.
-- Ejecutar SOLO en VERTEX_PRUEBA:  sqlcmd -S localhost -E -C -b -I -f 65001 -d VERTEX_PRUEBA -i sp_2c5_correcciones_pruebas.sql
-- Necesita el usuario 'admin' (ADMINISTRADOR), otro usuario sin rol admin, la serie GA500-L1C01T1 y los modelos GA500 y 'Por confirmar'.
-- ============================================================
SET NOCOUNT ON;
GO
IF DB_NAME() IN ('VERTEX_DEMO', 'VERTEX_REAL')
    RAISERROR (N'Estas pruebas no se ejecutan en VERTEX_DEMO ni VERTEX_REAL.', 20, 1) WITH LOG;
GO
CREATE TABLE #t (n INT IDENTITY, nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
CREATE TABLE #cfg (admin UNIQUEIDENTIFIER, otro UNIQUEIDENTIFIER, serie VARCHAR(50), rom VARCHAR(16));
INSERT #cfg SELECT (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin'),
                   (SELECT TOP 1 usuario_id FROM dbo.Usuarios WHERE username = 'director.produccion1'), 'GA500-L1C01T1', 'FFFFFFFF000000C5';
GO
-- Falla (error 51000 al final) si falta el usuario admin
IF (SELECT admin FROM #cfg) IS NULL RAISERROR (N'Falta el usuario admin.', 20, 1) WITH LOG;
GO
-- Ejecuta @sql (en su propia transaccion), comprueba que falle con @num y, si se da, que el mensaje cumpla @like; deshace todo
CREATE OR ALTER PROCEDURE #esperar_error @nombre NVARCHAR(200), @sql NVARCHAR(MAX), @num INT, @like NVARCHAR(200) = NULL
AS
BEGIN
    DECLARE @ok BIT = 0, @detalle NVARCHAR(500) = N'no fallo';
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC sys.sp_executesql @sql;
    END TRY
    BEGIN CATCH
        SET @detalle = CONCAT(N'error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE());
        IF ERROR_NUMBER() = @num AND (@like IS NULL OR ERROR_MESSAGE() COLLATE Latin1_General_CI_AS LIKE @like COLLATE Latin1_General_CI_AS) SET @ok = 1;
    END CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT #t (nombre, ok, detalle) VALUES (@nombre, @ok, CASE WHEN @ok = 1 THEN NULL ELSE @detalle END);
END
GO
-- ===== 1) INVERSOR =====
-- 1.1-1.4 GA500-L1C01T1: GA500 -> 'Por confirmar' (id 2) -> vuelta a GA500 (id 1) -> mismo modelo (sin cambio)
DECLARE @res TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));   -- no transaccional: sobrevive al ROLLBACK
BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE @adm UNIQUEIDENTIFIER = (SELECT admin FROM #cfg), @s VARCHAR(50) = (SELECT serie FROM #cfg);
    DECLARE @r TABLE (serie SQL_VARIANT, modelo SQL_VARIANT, perfil SQL_VARIANT, creado SQL_VARIANT, cambio SQL_VARIANT, marca SQL_VARIANT, motor SQL_VARIANT);
    UPDATE dbo.Inversores SET modelo = N'GA500', modelo_inversor_id = (SELECT modelo_inversor_id FROM dbo.ModelosInversor WHERE modelo = N'GA500') WHERE serie = @s;   -- punto de partida coherente

    DELETE @r; INSERT @r EXEC dbo.sp_vx_inversor_registrar @actor_id = @adm, @modelo = N'Por confirmar', @serie = @s, @motivo = N'prueba 2c5 a Por confirmar';
    INSERT @res (nombre, ok, detalle) SELECT N'1.1 editar a ''Por confirmar'' deja modelo_inversor_id = 2 y texto coherente',
        CASE WHEN i.modelo_inversor_id = 2 AND i.modelo = m.modelo AND CONVERT(INT, r.cambio) = 1 THEN 1 ELSE 0 END, CONCAT(N'id=', i.modelo_inversor_id, N' texto=', i.modelo, N' cambio=', CONVERT(INT, r.cambio))
        FROM dbo.Inversores i JOIN dbo.ModelosInversor m ON m.modelo_inversor_id = i.modelo_inversor_id CROSS JOIN @r r WHERE i.serie = @s;
    INSERT @res (nombre, ok, detalle) SELECT N'1.2 la Auditoria INVERSOR_EDITAR lleva el id nuevo (antes 1, despues 2)',
        CASE WHEN COUNT(*) >= 1 THEN 1 ELSE 0 END, NULL FROM dbo.Auditoria
        WHERE accion = 'INVERSOR_EDITAR' AND entidad_id = @s AND valor_anterior LIKE '%"modelo_inversor_id":1%' AND valor_nuevo LIKE '%"modelo_inversor_id":2%';

    DELETE @r; INSERT @r EXEC dbo.sp_vx_inversor_registrar @actor_id = @adm, @modelo = N'GA500', @serie = @s, @marca = N'Yaskawa', @motivo = N'prueba 2c5 vuelta';
    INSERT @res (nombre, ok, detalle) SELECT N'1.3 la vuelta a GA500 (Yaskawa) deja modelo_inversor_id = 1',
        CASE WHEN i.modelo_inversor_id = 1 AND i.modelo = N'GA500' AND CONVERT(INT, r.cambio) = 1 THEN 1 ELSE 0 END, CONCAT(N'id=', i.modelo_inversor_id, N' texto=', i.modelo)
        FROM dbo.Inversores i CROSS JOIN @r r WHERE i.serie = @s;

    DELETE @r; INSERT @r EXEC dbo.sp_vx_inversor_registrar @actor_id = @adm, @modelo = N'GA500', @serie = @s, @motivo = N'prueba 2c5 igual';
    INSERT @res (nombre, ok, detalle) SELECT N'1.4 mismo modelo: cambio = 0', CASE WHEN CONVERT(INT, cambio) = 0 THEN 1 ELSE 0 END, NULL FROM @r;

    -- 1.5 estado incoherente heredado (texto 'Por confirmar', id 1): al repetir 'Por confirmar' se repara a id 2
    UPDATE dbo.Inversores SET modelo = N'Por confirmar', modelo_inversor_id = 1 WHERE serie = @s;
    DELETE @r; INSERT @r EXEC dbo.sp_vx_inversor_registrar @actor_id = @adm, @modelo = N'Por confirmar', @serie = @s, @motivo = N'prueba 2c5 reparar';
    INSERT @res (nombre, ok, detalle) SELECT N'1.5 estado incoherente (texto Por confirmar, id 1) se repara a id 2', CASE WHEN modelo_inversor_id = 2 THEN 1 ELSE 0 END, CONCAT(N'id=', modelo_inversor_id)
        FROM dbo.Inversores WHERE serie = @s;
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    INSERT @res (nombre, ok, detalle) VALUES (N'1.x inversor: error inesperado', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
END CATCH
INSERT #t (nombre, ok, detalle) SELECT nombre, ok, detalle FROM @res;
GO
EXEC #esperar_error N'1.6 modelo inexistente al editar: 50400 MODELO_DESCONOCIDO',
    N'DECLARE @a UNIQUEIDENTIFIER = (SELECT admin FROM #cfg), @o UNIQUEIDENTIFIER = (SELECT otro FROM #cfg); EXEC dbo.sp_vx_inversor_registrar @actor_id = @a, @modelo = N''Modelo que no existe'', @serie = ''GA500-L1C01T1'', @motivo = N''prueba 2c5''', 50400, N'MODELO_DESCONOCIDO%';
GO
-- ===== 2) SONDA_REGISTRAR con @motivo =====
DECLARE @res TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));   -- no transaccional: sobrevive al ROLLBACK
BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE @adm2 UNIQUEIDENTIFIER = (SELECT admin FROM #cfg), @rom2 VARCHAR(16) = (SELECT rom FROM #cfg);
    -- llamada posicional antigua (4 argumentos): sigue valida y el detalle es el de siempre
    EXEC dbo.sp_vx_sonda_registrar @adm2, @rom2, N'alias prueba', NULL;
    INSERT @res (nombre, ok, detalle) SELECT N'2.1 llamada posicional antigua sin @motivo: detalle ''Sonda registrada.'' y motivo NULL',
        CASE WHEN COUNT(*) = 1 THEN 1 ELSE 0 END, NULL FROM dbo.Auditoria
        WHERE accion = 'SONDA_REGISTRAR' AND entidad_id = @rom2 AND resultado = 'EXITO' AND detalle = N'Sonda registrada.' AND motivo IS NULL;
    ROLLBACK TRANSACTION;

    BEGIN TRANSACTION;
    EXEC dbo.sp_vx_sonda_registrar @actor_id = @adm2, @rom = @rom2, @alias = N'alias prueba', @motivo = N'sonda nueva de prueba 2c5';
    INSERT @res (nombre, ok, detalle) SELECT N'2.2 con @motivo: va a Auditoria.motivo',
        CASE WHEN COUNT(*) = 1 THEN 1 ELSE 0 END, NULL FROM dbo.Auditoria
        WHERE accion = 'SONDA_REGISTRAR' AND entidad_id = @rom2 AND resultado = 'EXITO' AND motivo = N'sonda nueva de prueba 2c5';
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    INSERT @res (nombre, ok, detalle) VALUES (N'2.x sonda_registrar: error inesperado', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
END CATCH
INSERT #t (nombre, ok, detalle) SELECT nombre, ok, detalle FROM @res;
GO
-- ===== 3) SONDA_EDITAR =====
DECLARE @res TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));   -- no transaccional: sobrevive al ROLLBACK
BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE @adm3 UNIQUEIDENTIFIER = (SELECT admin FROM #cfg), @rom3 VARCHAR(16) = (SELECT rom FROM #cfg);
    DECLARE @e TABLE (rom SQL_VARIANT, alias SQL_VARIANT, estado SQL_VARIANT, cambio SQL_VARIANT);
    EXEC dbo.sp_vx_sonda_registrar @actor_id = @adm3, @rom = @rom3, @alias = N'alias uno';

    INSERT @e EXEC dbo.sp_vx_sonda_editar @actor_id = @adm3, @rom = @rom3, @alias = N'alias dos', @motivo = N'cambio de alias 2c5';
    INSERT @res (nombre, ok, detalle) SELECT N'3.1 cambia el alias: cambio = 1 y la sonda queda con el alias nuevo',
        CASE WHEN CONVERT(INT, e.cambio) = 1 AND s.alias = N'alias dos' AND CONVERT(VARCHAR(10), e.estado) = 'activa' THEN 1 ELSE 0 END, CONCAT(N'alias=', s.alias)
        FROM @e e CROSS JOIN dbo.Sondas s WHERE s.rom = @rom3;
    INSERT @res (nombre, ok, detalle) SELECT N'3.2 audita SONDA_EDITAR con antes/despues y motivo',
        CASE WHEN COUNT(*) = 1 THEN 1 ELSE 0 END, NULL FROM dbo.Auditoria
        WHERE accion = 'SONDA_EDITAR' AND entidad_id = @rom3 AND resultado = 'EXITO' AND valor_anterior LIKE N'%alias uno%' AND valor_nuevo LIKE N'%alias dos%' AND motivo = N'cambio de alias 2c5';

    DELETE @e; INSERT @e EXEC dbo.sp_vx_sonda_editar @actor_id = @adm3, @rom = @rom3, @alias = N'alias dos', @motivo = N'igual';
    INSERT @res (nombre, ok, detalle) SELECT N'3.3 alias igual: cambio = 0 y no audita de nuevo',
        CASE WHEN CONVERT(INT, (SELECT TOP 1 cambio FROM @e)) = 0 AND (SELECT COUNT(*) FROM dbo.Auditoria WHERE accion = 'SONDA_EDITAR' AND entidad_id = @rom3 AND resultado = 'EXITO') = 1 THEN 1 ELSE 0 END, NULL;
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    INSERT @res (nombre, ok, detalle) VALUES (N'3.x sonda_editar: error inesperado', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
END CATCH
INSERT #t (nombre, ok, detalle) SELECT nombre, ok, detalle FROM @res;
GO
EXEC #esperar_error N'3.4 sin motivo: 50400',
    N'DECLARE @a UNIQUEIDENTIFIER = (SELECT admin FROM #cfg), @o UNIQUEIDENTIFIER = (SELECT otro FROM #cfg); EXEC dbo.sp_vx_sonda_registrar @actor_id = @a, @rom = ''FFFFFFFF000000C5''; EXEC dbo.sp_vx_sonda_editar @actor_id = @a, @rom = ''FFFFFFFF000000C5'', @alias = N''x'', @motivo = N''  ''', 50400, N'%motivo%';
EXEC #esperar_error N'3.5 sonda inexistente: 50404',
    N'DECLARE @a UNIQUEIDENTIFIER = (SELECT admin FROM #cfg), @o UNIQUEIDENTIFIER = (SELECT otro FROM #cfg); EXEC dbo.sp_vx_sonda_editar @actor_id = @a, @rom = ''FFFFFFFF000000C6'', @alias = N''x'', @motivo = N''prueba''', 50404;
EXEC #esperar_error N'3.6 sonda de baja: 50400',
    N'DECLARE @a UNIQUEIDENTIFIER = (SELECT admin FROM #cfg), @o UNIQUEIDENTIFIER = (SELECT otro FROM #cfg); EXEC dbo.sp_vx_sonda_registrar @actor_id = @a, @rom = ''FFFFFFFF000000C5''; EXEC dbo.sp_vx_sonda_baja @actor_id = @a, @rom = ''FFFFFFFF000000C5'', @motivo = N''baja de prueba''; EXEC dbo.sp_vx_sonda_editar @actor_id = @a, @rom = ''FFFFFFFF000000C5'', @alias = N''x'', @motivo = N''prueba''', 50400;
-- 3.7 sin transaccion externa: sp_vx_actor_admin_verificar audita el rechazo (FALLO) y lanza 50403; la sonda C6 no existe y no se toca
BEGIN TRY
    DECLARE @o7 UNIQUEIDENTIFIER = (SELECT otro FROM #cfg);
    EXEC dbo.sp_vx_sonda_editar @actor_id = @o7, @rom = 'FFFFFFFF000000C6', @alias = N'x', @motivo = N'prueba 50403';
    INSERT #t (nombre, ok, detalle) VALUES (N'3.7 usuario sin rol administrador: 50403', 0, N'no fallo');
END TRY
BEGIN CATCH
    INSERT #t (nombre, ok, detalle) VALUES (N'3.7 usuario sin rol administrador: 50403', CASE WHEN ERROR_NUMBER() = 50403 THEN 1 ELSE 0 END, CASE WHEN ERROR_NUMBER() = 50403 THEN NULL ELSE CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()) END);
END CATCH
GO
-- ===== 4) UMBRAL_INVERSOR_GUARDAR con @actor_id (modelo 'Por confirmar', sin umbral vigente: ver nota del informe sobre ISNULL(...,-9E15) con umbral previo) =====
DECLARE @res TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));   -- no transaccional: sobrevive al ROLLBACK
BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE @adm4 UNIQUEIDENTIFIER = (SELECT admin FROM #cfg), @mod4 SMALLINT = (SELECT modelo_inversor_id FROM dbo.ModelosInversor WHERE modelo = N'Por confirmar');
    DECLARE @u TABLE (umbral_id SQL_VARIANT, ambito SQL_VARIANT, modelo_inversor_id SQL_VARIANT, inversor_num SQL_VARIANT, variable_codigo SQL_VARIANT, umbral_min SQL_VARIANT,
                      umbral_max SQL_VARIANT, habilitado SQL_VARIANT, umbral_paro SQL_VARIANT, histeresis SQL_VARIANT, vigente_desde SQL_VARIANT, cambio SQL_VARIANT);
    INSERT @u EXEC dbo.sp_vx_umbral_inversor_guardar @actor_id = @adm4, @ambito = 'MODELO', @variable_codigo = 'CORRIENTE_MOTOR', @modelo_inversor_id = @mod4,
                                                     @umbral_max = 3, @habilitado = 1, @motivo = N'prueba 2c5 umbral', @vigente_desde = '2031-01-01';
    INSERT @res (nombre, ok, detalle) SELECT N'4.1 umbral por modelo con @actor_id: cambio = 1',
        CASE WHEN CONVERT(INT, cambio) = 1 THEN 1 ELSE 0 END, NULL FROM @u;
    INSERT @res (nombre, ok, detalle) SELECT N'4.2 audita UMBRAL_INVERSOR_GUARDAR a nombre del actor',
        CASE WHEN COUNT(*) = 1 THEN 1 ELSE 0 END, NULL FROM dbo.Auditoria
        WHERE accion = 'UMBRAL_INVERSOR_GUARDAR' AND usuario_id = @adm4 AND resultado = 'EXITO' AND motivo = N'prueba 2c5 umbral';
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    INSERT @res (nombre, ok, detalle) VALUES (N'4.x umbral: error inesperado', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
END CATCH
INSERT #t (nombre, ok, detalle) SELECT nombre, ok, detalle FROM @res;
GO
EXEC #esperar_error N'4.3 el nombre antiguo @usuario_id ya no existe (error 201: falta @actor_id)',
    N'DECLARE @a UNIQUEIDENTIFIER = (SELECT admin FROM #cfg), @o UNIQUEIDENTIFIER = (SELECT otro FROM #cfg); EXEC dbo.sp_vx_umbral_inversor_guardar @ambito = ''MODELO'', @variable_codigo = ''CORRIENTE_MOTOR'', @modelo_inversor_id = 1, @umbral_max = 5, @motivo = N''x'', @usuario_id = @a', 201;
GO
-- ===== Resultado =====
SELECT n, CASE WHEN ok = 1 THEN 'OK' ELSE 'FALLO' END AS resultado, nombre, detalle FROM #t ORDER BY n;
DECLARE @malos INT = (SELECT COUNT(*) FROM #t WHERE ok = 0), @total INT = (SELECT COUNT(*) FROM #t);
PRINT CONCAT('casos: ', @total, ' - fallos: ', @malos);
IF @malos > 0 RAISERROR (N'Hay casos con FALLO.', 11, 51000);
GO
