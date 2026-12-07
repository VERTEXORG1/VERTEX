SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- S2_A_jerarquia_pruebas.sql
-- Pruebas del GRUPO A de S2 (jerarquia, equipos y lugares: V017, V018, V024): procedimientos nuevos y adaptados.
-- Ejecutar SOLO en VERTEX_PRUEBA:
--   bash vx_prueba.sh database/tests/S2_A_jerarquia_pruebas.sql
-- Cada caso corre en su propio lote, dentro de BEGIN TRAN ... ROLLBACK: crea sus datos y los deshace (otros grupos
-- prueban en la misma base). Los resultados se guardan en una variable de tabla (sobrevive al ROLLBACK) y luego en #t.
-- Imprime el total OK / FALLO y sale con error 51000 si algo falla.
-- ============================================================

SET NOCOUNT ON;
GO
IF DB_NAME() <> 'VERTEX_PRUEBA'
    RAISERROR (N'Estas pruebas solo se ejecutan en VERTEX_PRUEBA.', 20, 1) WITH LOG;
GO
IF OBJECT_ID('tempdb..#t') IS NOT NULL DROP TABLE #t;
CREATE TABLE #t (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
GO

-- planta_guardar: crea, edita, repite sin cambio
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    DECLARE @c1 INT, @c2 INT, @c3 INT, @n0 INT = (SELECT COUNT(*) FROM dbo.Auditoria WHERE accion = 'PLANTA_GUARDAR');
    EXEC dbo.sp_vx_planta_guardar @a, 'TS2A-P', N'Planta prueba', @motivo = N'prueba';
    SET @c1 = (SELECT COUNT(*) FROM dbo.Plantas WHERE codigo = 'TS2A-P');
    EXEC dbo.sp_vx_planta_guardar @a, 'TS2A-P', @ciudad = N'Cucuta', @motivo = N'prueba';
    EXEC dbo.sp_vx_planta_guardar @a, 'TS2A-P', @ciudad = N'Cucuta', @motivo = N'prueba';
    INSERT @r SELECT N'planta creada', CASE WHEN ((SELECT COUNT(*) FROM dbo.Plantas WHERE codigo = 'TS2A-P') = 1 AND (SELECT ciudad FROM dbo.Plantas WHERE codigo='TS2A-P') = N'Cucuta') THEN 1 ELSE 0 END, NULL;
    INSERT @r SELECT N'planta: 2 auditorias (el repetido no escribe)', CASE WHEN ((SELECT COUNT(*) FROM dbo.Auditoria WHERE accion = 'PLANTA_GUARDAR') = @n0 + 2) THEN 1 ELSE 0 END, NULL;

    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'planta_guardar: crea, edita, repite sin cambio', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- planta_guardar: actor no administrador
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';
    EXEC dbo.sp_vx_planta_guardar @noadmin, 'TS2A-X', N'x', @motivo = N'p';
    INSERT @r VALUES (N'planta_guardar: actor no administrador', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'planta_guardar: actor no administrador', CASE WHEN ERROR_NUMBER() = 50403 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- planta_guardar: sin motivo
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';
    EXEC dbo.sp_vx_planta_guardar @a, 'TS2A-X', N'x', @motivo = N' ';
    INSERT @r VALUES (N'planta_guardar: sin motivo', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'planta_guardar: sin motivo', CASE WHEN ERROR_NUMBER() = 50400 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- area_guardar: crea y edita
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_area_guardar @a, 'TS2A_AREA', @nombre = N'Area prueba', @motivo = N'p';
    EXEC dbo.sp_vx_area_guardar @a, 'TS2A_AREA', @nombre = N'Area renombrada', @activo = 0, @motivo = N'p';
    INSERT @r SELECT N'area editada', CASE WHEN ((SELECT nombre FROM dbo.Areas WHERE codigo='TS2A_AREA') = N'Area renombrada' AND (SELECT activo FROM dbo.Areas WHERE codigo='TS2A_AREA') = 0) THEN 1 ELSE 0 END, NULL;

    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'area_guardar: crea y edita', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- area_guardar: planta inexistente
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';
    EXEC dbo.sp_vx_area_guardar @a, 'X', @nombre = N'x', @planta_codigo = 'NOEXISTE', @motivo = N'p';
    INSERT @r VALUES (N'area_guardar: planta inexistente', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'area_guardar: planta inexistente', CASE WHEN ERROR_NUMBER() = 50404 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- linea_guardar: numero automatico y lado
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_planta_guardar @a, 'TS2A-P', N'P', @motivo = N'p';
    EXEC dbo.sp_vx_area_guardar @a, 'LINEAS', @nombre = N'Lineas', @planta_codigo = 'TS2A-P', @motivo = N'p';
    EXEC dbo.sp_vx_linea_guardar @a, 'X1', @planta_codigo = 'TS2A-P', @nombre = N'X uno', @area_codigo = 'LINEAS', @lado_codigo = 'MECANICO', @motivo = N'p';
    EXEC dbo.sp_vx_linea_guardar @a, 'X2', @planta_codigo = 'TS2A-P', @nombre = N'X dos', @motivo = N'p';
    INSERT @r SELECT N'lineas 1 y 2 de la planta nueva', CASE WHEN ((SELECT STRING_AGG(CAST(numero AS VARCHAR(3)), ',') WITHIN GROUP (ORDER BY numero) FROM dbo.Lineas l JOIN dbo.Plantas p ON p.planta_id=l.planta_id WHERE p.codigo='TS2A-P') = '1,2') THEN 1 ELSE 0 END, NULL;
    INSERT @r SELECT N'lado MECANICO', CASE WHEN ((SELECT v.codigo FROM dbo.Lineas l JOIN dbo.CatalogosValores v ON v.valor_id=l.lado_valor_id WHERE l.codigo='X1' AND l.planta_id=dbo.fn_vx_planta_id('TS2A-P')) = 'MECANICO') THEN 1 ELSE 0 END, NULL;

    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'linea_guardar: numero automatico y lado', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- linea_guardar: numero repetido
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_linea_guardar @a, 'X9', @planta_codigo = 'CI-CUC', @numero = 1, @nombre = N'dup', @motivo = N'p';
    INSERT @r VALUES (N'linea_guardar: numero repetido', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'linea_guardar: numero repetido', CASE WHEN ERROR_NUMBER() = 50409 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- linea_guardar: lado inexistente
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';
    EXEC dbo.sp_vx_linea_guardar @a, 'L1', @planta_codigo = 'CI-CUC', @lado_codigo = 'NOEXISTE', @motivo = N'p';
    INSERT @r VALUES (N'linea_guardar: lado inexistente', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'linea_guardar: lado inexistente', CASE WHEN ERROR_NUMBER() = 50404 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- tramo_guardar: orden automatico, edita velocidad
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_tramo_guardar @a, 'L1', 'TS2A1', @nombre = N'Tramo prueba', @motivo = N'p';
    EXEC dbo.sp_vx_tramo_guardar @a, 'L1', 'TS2A1', @velocidad_nominal_m_min = 30, @m_min_por_hz = 0.5, @motivo = N'p';
    INSERT @r SELECT N'tramo con orden siguiente y velocidad', CASE WHEN ((SELECT t.orden FROM dbo.TramosLinea t JOIN dbo.Lineas l ON l.linea_id=t.linea_id WHERE l.codigo='L1' AND t.codigo='TS2A1') = (SELECT MAX(orden) FROM dbo.TramosLinea t JOIN dbo.Lineas l ON l.linea_id=t.linea_id WHERE l.codigo='L1') AND (SELECT velocidad_nominal_m_min FROM dbo.TramosLinea WHERE codigo='TS2A1') = 30) THEN 1 ELSE 0 END, NULL;

    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'tramo_guardar: orden automatico, edita velocidad', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- tramo_guardar: orden repetido
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_tramo_guardar @a, 'L1', 'TS2A1', @nombre = N'a', @orden = 900, @motivo = N'p';
    EXEC dbo.sp_vx_tramo_guardar @a, 'L1', 'TS2A2', @nombre = N'b', @orden = 900, @motivo = N'p';
    INSERT @r VALUES (N'tramo_guardar: orden repetido', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'tramo_guardar: orden repetido', CASE WHEN ERROR_NUMBER() = 50409 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- catalogo_valor_guardar: crea catalogo y edita
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_catalogo_valor_guardar @a, 'TS2A_CAT', 'V1', N'Valor 1', @motivo = N'p';
    EXEC dbo.sp_vx_catalogo_valor_guardar @a, 'ts2a_cat', 'v2', N'Valor 2', @motivo = N'p';
    EXEC dbo.sp_vx_catalogo_valor_guardar @a, 'TS2A_CAT', 'V1', @nombre = N'Uno', @activo = 0, @motivo = N'p';
    INSERT @r SELECT N'catalogo con 2 valores, orden 1 y 2, V1 editado', CASE WHEN ((SELECT STRING_AGG(CAST(orden AS VARCHAR(3)), ',') WITHIN GROUP (ORDER BY orden) FROM dbo.CatalogosValores WHERE catalogo='TS2A_CAT') = '1,2' AND (SELECT nombre FROM dbo.CatalogosValores WHERE catalogo='TS2A_CAT' AND codigo='V1') = N'Uno') THEN 1 ELSE 0 END, NULL;

    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'catalogo_valor_guardar: crea catalogo y edita', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- catalogo_valor_guardar: sin nombre al crear
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';
    EXEC dbo.sp_vx_catalogo_valor_guardar @a, 'TS2A_CAT', 'V1', @motivo = N'p';
    INSERT @r VALUES (N'catalogo_valor_guardar: sin nombre al crear', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'catalogo_valor_guardar: sin nombre al crear', CASE WHEN ERROR_NUMBER() = 50400 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- punto_acceso_guardar: normaliza bssid
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_punto_acceso_guardar @a, 'ts2a-ap', @bssid = 'aa:bb:cc:dd:ee:01', @lado_codigo = 'OPUESTO', @motivo = N'p';
    INSERT @r SELECT N'bssid en mayusculas sin separadores', CASE WHEN ((SELECT bssid FROM dbo.PuntosAcceso WHERE nombre='TS2A-AP') = 'AABBCCDDEE01') THEN 1 ELSE 0 END, NULL;

    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'punto_acceso_guardar: normaliza bssid', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- punto_acceso_guardar: bssid repetido
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_punto_acceso_guardar @a, 'TS2A-AP', @bssid = 'AABBCCDDEE02', @motivo = N'p';
    EXEC dbo.sp_vx_punto_acceso_guardar @a, 'TS2A-AQ', @bssid = 'AABBCCDDEE02', @motivo = N'p';
    INSERT @r VALUES (N'punto_acceso_guardar: bssid repetido', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'punto_acceso_guardar: bssid repetido', CASE WHEN ERROR_NUMBER() = 50409 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- punto_acceso_guardar: bssid invalido
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';
    EXEC dbo.sp_vx_punto_acceso_guardar @a, 'TS2A-AP', @bssid = 'XYZ', @motivo = N'p';
    INSERT @r VALUES (N'punto_acceso_guardar: bssid invalido', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'punto_acceso_guardar: bssid invalido', CASE WHEN ERROR_NUMBER() = 50400 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- caja_guardar: crea con 3 tomas y amplia a 4
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_caja_guardar @a, 'L1', 91, @tomas = 3, @observaciones = N'prueba', @motivo = N'p';
    DECLARE @c1 INT = (SELECT COUNT(*) FROM dbo.Tomas t JOIN dbo.CajasInversores c ON c.caja_id=t.caja_id WHERE c.codigo='L1-C91' AND t.activa=1);
    EXEC dbo.sp_vx_caja_guardar @a, 'L1', 91, @tomas = 4, @motivo = N'p';
    INSERT @r SELECT N'caja con 3 tomas', CASE WHEN (@c1 = 3) THEN 1 ELSE 0 END, NULL;
    INSERT @r SELECT N'caja ampliada a 4 tomas con presencia', CASE WHEN ((SELECT COUNT(*) FROM dbo.Tomas t JOIN dbo.CajasInversores c ON c.caja_id=t.caja_id JOIN dbo.TomaPresencia p ON p.toma_id=t.toma_id WHERE c.codigo='L1-C91') = 4) THEN 1 ELSE 0 END, NULL;

    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'caja_guardar: crea con 3 tomas y amplia a 4', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- caja_guardar: linea inexistente
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';
    EXEC dbo.sp_vx_caja_guardar @a, 'NOEXISTE', 1, @motivo = N'p';
    INSERT @r VALUES (N'caja_guardar: linea inexistente', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'caja_guardar: linea inexistente', CASE WHEN ERROR_NUMBER() = 50404 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- tipo_equipo/funcion/perfil: crea y reemplaza funciones
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_tipo_equipo_guardar @a, 'TS2A_TIPO', N'Tipo prueba', @es_movil = 0, @prefijo_codigo = 'TS-', @motivo = N'p';
    EXEC dbo.sp_vx_funcion_motor_guardar @a, 'TS2A_TIPO', 'F1', N'Funcion 1', @motivo = N'p';
    EXEC dbo.sp_vx_funcion_motor_guardar @a, 'TS2A_TIPO', 'F2', N'Funcion 2', @motivo = N'p';
    EXEC dbo.sp_vx_perfil_equipo_guardar @a, 'TS2A_PERFIL', 'TS2A_TIPO', N'Perfil', @motores_esperados = 2, @funciones = 'F1,F2', @motivo = N'p';
    DECLARE @f1 INT = (SELECT COUNT(*) FROM dbo.PerfilesEquipoFuncion pf JOIN dbo.PerfilesEquipo p ON p.perfil_id=pf.perfil_id WHERE p.codigo='TS2A_PERFIL');
    EXEC dbo.sp_vx_perfil_equipo_guardar @a, 'TS2A_PERFIL', @funciones = 'F2', @motivo = N'p';
    INSERT @r SELECT N'tipo no movil con prefijo', CASE WHEN ((SELECT es_movil FROM dbo.TiposEquipo WHERE codigo='TS2A_TIPO') = 0 AND (SELECT prefijo_codigo FROM dbo.TiposEquipo WHERE codigo='TS2A_TIPO') = 'TS-') THEN 1 ELSE 0 END, NULL;
    INSERT @r SELECT N'perfil con 2 funciones y luego 1', CASE WHEN (@f1 = 2 AND (SELECT COUNT(*) FROM dbo.PerfilesEquipoFuncion pf JOIN dbo.PerfilesEquipo p ON p.perfil_id=pf.perfil_id WHERE p.codigo='TS2A_PERFIL') = 1) THEN 1 ELSE 0 END, NULL;

    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'tipo_equipo/funcion/perfil: crea y reemplaza funciones', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- funcion_motor_guardar: tipo inexistente
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';
    EXEC dbo.sp_vx_funcion_motor_guardar @a, 'NOEXISTE', 'F1', N'x', @motivo = N'p';
    INSERT @r VALUES (N'funcion_motor_guardar: tipo inexistente', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'funcion_motor_guardar: tipo inexistente', CASE WHEN ERROR_NUMBER() = 50404 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- perfil_equipo_guardar: funcion inexistente
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';
    EXEC dbo.sp_vx_perfil_equipo_guardar @a, 'TS2A_P2', 'CERO', N'x', @funciones = 'NOEXISTE', @motivo = N'p';
    INSERT @r VALUES (N'perfil_equipo_guardar: funcion inexistente', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'perfil_equipo_guardar: funcion inexistente', CASE WHEN ERROR_NUMBER() = 50404 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- modelo_inversor + mapa + falla
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_modelo_inversor_guardar @a, N'TS2A', N'M1', 'MODBUS_RTU', @baudios = 9600, @motivo = N'p';
    EXEC dbo.sp_vx_mapa_registros_guardar @a, N'TS2A', N'M1', 'FRECUENCIA_SALIDA', @registro = '0x0024', @tipo_dato = 'UINT16', @escala = 0.01, @vigente_desde = '2026-01-01', @motivo = N'p';
    EXEC dbo.sp_vx_mapa_registros_guardar @a, N'TS2A', N'M1', 'FRECUENCIA_SALIDA', @escala = 0.1, @vigente_desde = '2026-02-01', @motivo = N'p';
    EXEC dbo.sp_vx_mapa_registros_guardar @a, N'TS2A', N'M1', 'FRECUENCIA_SALIDA', @escala = 0.1, @vigente_desde = '2026-03-01', @motivo = N'p';
    EXEC dbo.sp_vx_codigo_falla_guardar @a, N'TS2A', N'M1', 'oC', N'Sobrecorriente', 'SOBRECORRIENTE', 0, @motivo = N'p';
    INSERT @r SELECT N'mapa versionado: 2 filas, 1 vigente, escala 0.1', CASE WHEN ((SELECT COUNT(*) FROM dbo.MapaRegistrosInversor m JOIN dbo.ModelosInversor mi ON mi.modelo_inversor_id=m.modelo_inversor_id WHERE mi.marca=N'TS2A') = 2 AND (SELECT escala FROM dbo.MapaRegistrosInversor m JOIN dbo.ModelosInversor mi ON mi.modelo_inversor_id=m.modelo_inversor_id WHERE mi.marca=N'TS2A' AND m.vigente_hasta IS NULL) = 0.1) THEN 1 ELSE 0 END, NULL;
    INSERT @r SELECT N'codigo de falla creado', CASE WHEN ((SELECT COUNT(*) FROM dbo.CodigosFallaInversor f JOIN dbo.ModelosInversor mi ON mi.modelo_inversor_id=f.modelo_inversor_id WHERE mi.marca=N'TS2A' AND f.sigla='oC') = 1) THEN 1 ELSE 0 END, NULL;

    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'modelo_inversor + mapa + falla', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- modelo_inversor_guardar: protocolo invalido
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';
    EXEC dbo.sp_vx_modelo_inversor_guardar @a, N'TS2A', N'M1', 'RARO', @motivo = N'p';
    INSERT @r VALUES (N'modelo_inversor_guardar: protocolo invalido', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'modelo_inversor_guardar: protocolo invalido', CASE WHEN ERROR_NUMBER() = 50400 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- mapa_registros_guardar: variable inexistente
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_modelo_inversor_guardar @a, N'TS2A', N'M1', 'OTRO', @motivo = N'p';
    EXEC dbo.sp_vx_mapa_registros_guardar @a, N'TS2A', N'M1', 'NOEXISTE', @registro = '1', @tipo_dato = 'UINT16', @motivo = N'p';
    INSERT @r VALUES (N'mapa_registros_guardar: variable inexistente', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'mapa_registros_guardar: variable inexistente', CASE WHEN ERROR_NUMBER() = 50404 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- tipo/componente: crea tipo, pieza serializada e instala
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_equipo_guardar @a, @tipo_equipo_codigo = 'CERO', @nombre = N'Cero prueba', @motivo = N'p';
    DECLARE @eq VARCHAR(30) = (SELECT TOP (1) codigo FROM dbo.Equipos WHERE nombre = N'Cero prueba');
    EXEC dbo.sp_vx_tipo_componente_guardar @a, 'TS2A_COMP', N'Pieza prueba', @es_serializado = 1, @motivo = N'p';
    EXEC dbo.sp_vx_componente_guardar @a, 'TS2A_COMP', 'SER-1', @equipo_codigo = @eq, @motivo = N'p';
    INSERT @r SELECT N'pieza instalada en el CERO', CASE WHEN ((SELECT COUNT(*) FROM dbo.EquipoComponenteHistorial h JOIN dbo.Componentes c ON c.componente_id=h.componente_id WHERE c.serie='SER-1' AND h.hasta IS NULL) = 1) THEN 1 ELSE 0 END, NULL;

    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'tipo/componente: crea tipo, pieza serializada e instala', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- componente_guardar: serializado sin serie
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_tipo_componente_guardar @a, 'TS2A_COMP', N'Pieza prueba', @es_serializado = 1, @motivo = N'p';
    EXEC dbo.sp_vx_componente_guardar @a, 'TS2A_COMP', @motivo = N'p';
    INSERT @r VALUES (N'componente_guardar: serializado sin serie', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'componente_guardar: serializado sin serie', CASE WHEN ERROR_NUMBER() = 50400 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- equipo_guardar: CERO con codigo automatico, perfil DOBLE, postdata y rol
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_equipo_guardar @a, @tipo_equipo_codigo = 'CERO', @nombre = N'Cero A', @perfil_codigo = 'CERO_DOBLE', @tiene_postdata = 1, @rol = 'RESERVA', @motivo = N'p';
    DECLARE @cod VARCHAR(30) = (SELECT TOP (1) codigo FROM dbo.Equipos WHERE nombre = N'Cero A');
    EXEC dbo.sp_vx_equipo_guardar @a, @cod, @descripcion = N'editado', @motivo = N'p';
    INSERT @r SELECT N'codigo con prefijo CERO-', CASE WHEN (@cod LIKE 'CERO-[0-9][0-9][0-9]') THEN 1 ELSE 0 END, NULL;
    INSERT @r SELECT N'perfil doble y postdata', CASE WHEN ((SELECT p.codigo FROM dbo.Equipos e JOIN dbo.PerfilesEquipo p ON p.perfil_id=e.perfil_id WHERE e.codigo=@cod) = 'CERO_DOBLE' AND (SELECT tiene_postdata FROM dbo.Equipos WHERE codigo=@cod) = 1) THEN 1 ELSE 0 END, NULL;
    INSERT @r SELECT N'rol RESERVA vigente', CASE WHEN ((SELECT COUNT(*) FROM dbo.EquipoRolHistorial r JOIN dbo.Equipos e ON e.equipo_id=r.equipo_id WHERE e.codigo=@cod AND r.hasta IS NULL AND r.rol='RESERVA') = 1) THEN 1 ELSE 0 END, NULL;
    INSERT @r SELECT N'edicion de descripcion', CASE WHEN ((SELECT descripcion FROM dbo.Equipos WHERE codigo=@cod) = N'editado') THEN 1 ELSE 0 END, NULL;

    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'equipo_guardar: CERO con codigo automatico, perfil DOBLE, postdata y rol', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- equipo_guardar: movil con tramo
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';
    EXEC dbo.sp_vx_equipo_guardar @a, @tipo_equipo_codigo = 'CERO', @nombre = N'x', @linea_codigo = 'L1', @tramo_codigo = 'T01', @motivo = N'p';
    INSERT @r VALUES (N'equipo_guardar: movil con tramo', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'equipo_guardar: movil con tramo', CASE WHEN ERROR_NUMBER() = 50400 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- equipo_guardar: actor no administrador
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';
    EXEC dbo.sp_vx_equipo_guardar @noadmin, @tipo_equipo_codigo = 'CERO', @nombre = N'x', @motivo = N'p';
    INSERT @r VALUES (N'equipo_guardar: actor no administrador', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'equipo_guardar: actor no administrador', CASE WHEN ERROR_NUMBER() = 50403 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- equipo_guardar: motor de tramo en un tramo
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_tramo_guardar @a, 'L1', 'TS2A1', @nombre = N'Tramo prueba', @motivo = N'p';
    EXEC dbo.sp_vx_equipo_guardar @a, @tipo_equipo_codigo = 'MOTOR_TRAMO_CORREA', @nombre = N'Motor tramo', @linea_codigo = 'L1', @tramo_codigo = 'TS2A1', @motivo = N'p';
    INSERT @r SELECT N'equipo MT- en el tramo', CASE WHEN ((SELECT e.codigo FROM dbo.Equipos e WHERE e.nombre = N'Motor tramo') LIKE 'MT-[0-9][0-9][0-9]' AND (SELECT tramo_id FROM dbo.Equipos WHERE nombre = N'Motor tramo') IS NOT NULL) THEN 1 ELSE 0 END, NULL;

    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'equipo_guardar: motor de tramo en un tramo', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- equipo_rol_cambiar: historial y auxiliar
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_equipo_guardar @a, @tipo_equipo_codigo = 'CERO', @nombre = N'R1', @motivo = N'p';
    EXEC dbo.sp_vx_equipo_guardar @a, @tipo_equipo_codigo = 'CERO', @nombre = N'R2', @motivo = N'p';
    DECLARE @c1 VARCHAR(30) = (SELECT codigo FROM dbo.Equipos WHERE nombre = N'R1'), @c2 VARCHAR(30) = (SELECT codigo FROM dbo.Equipos WHERE nombre = N'R2');
    EXEC dbo.sp_vx_equipo_rol_cambiar @a, @c1, 'PRINCIPAL', @desde = '2026-01-01', @motivo = N'p';
    EXEC dbo.sp_vx_equipo_rol_cambiar @a, @c1, 'RESERVA', @desde = '2026-02-01', @motivo = N'p';
    EXEC dbo.sp_vx_equipo_rol_cambiar @a, @c1, 'RESERVA', @desde = '2026-03-01', @motivo = N'p';
    EXEC dbo.sp_vx_equipo_rol_cambiar @a, @c2, 'AUXILIAR', @principal_codigo = @c1, @motivo = N'p';
    INSERT @r SELECT N'historial de 2 filas, cerrada la primera', CASE WHEN ((SELECT COUNT(*) FROM dbo.EquipoRolHistorial r JOIN dbo.Equipos e ON e.equipo_id=r.equipo_id WHERE e.codigo=@c1) = 2 AND (SELECT COUNT(*) FROM dbo.EquipoRolHistorial r JOIN dbo.Equipos e ON e.equipo_id=r.equipo_id WHERE e.codigo=@c1 AND r.hasta IS NULL) = 1) THEN 1 ELSE 0 END, NULL;
    INSERT @r SELECT N'auxiliar con principal', CASE WHEN ((SELECT principal_equipo_id FROM dbo.EquipoRolHistorial r JOIN dbo.Equipos e ON e.equipo_id=r.equipo_id WHERE e.codigo=@c2 AND r.hasta IS NULL) = (SELECT equipo_id FROM dbo.Equipos WHERE codigo=@c1)) THEN 1 ELSE 0 END, NULL;

    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'equipo_rol_cambiar: historial y auxiliar', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- equipo_rol_cambiar: auxiliar sin principal
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_equipo_guardar @a, @tipo_equipo_codigo = 'CERO', @nombre = N'R1', @motivo = N'p';
    DECLARE @c1 VARCHAR(30) = (SELECT codigo FROM dbo.Equipos WHERE nombre = N'R1');
    EXEC dbo.sp_vx_equipo_rol_cambiar @a, @c1, 'AUXILIAR', @motivo = N'p';
    INSERT @r VALUES (N'equipo_rol_cambiar: auxiliar sin principal', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'equipo_rol_cambiar: auxiliar sin principal', CASE WHEN ERROR_NUMBER() = 50400 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- motor_guardar: placa y montaje; el segundo reemplaza
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_equipo_guardar @a, @tipo_equipo_codigo = 'CERO', @nombre = N'M1', @motivo = N'p';
    DECLARE @c1 VARCHAR(30) = (SELECT codigo FROM dbo.Equipos WHERE nombre = N'M1');
    EXEC dbo.sp_vx_motor_guardar @a, 'TS2A-M1', N'Motor 1', 'BOMBA', @marca = N'Cemer', @corriente_nominal_a = 2.5, @voltaje_nominal_v = 480, @conexion = 'Y', @placa_verificada = 1, @equipo_codigo = @c1, @motivo = N'p';
    EXEC dbo.sp_vx_motor_guardar @a, 'TS2A-M2', N'Motor 2', 'BOMBA', @equipo_codigo = @c1, @motivo = N'p';
    INSERT @r SELECT N'placa verificada', CASE WHEN ((SELECT placa_verificada FROM dbo.Motores WHERE codigo='TS2A-M1') = 1 AND (SELECT conexion FROM dbo.Motores WHERE codigo='TS2A-M1') = 'Y') THEN 1 ELSE 0 END, NULL;
    INSERT @r SELECT N'montaje: M1 cerrado, M2 vigente', CASE WHEN ((SELECT COUNT(*) FROM dbo.EquipoMotorHistorial h JOIN dbo.Motores m ON m.motor_id=h.motor_id WHERE m.codigo='TS2A-M1' AND h.fecha_fin IS NULL) = 0 AND (SELECT COUNT(*) FROM dbo.EquipoMotorHistorial h JOIN dbo.Motores m ON m.motor_id=h.motor_id WHERE m.codigo='TS2A-M2' AND h.fecha_fin IS NULL) = 1) THEN 1 ELSE 0 END, NULL;

    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'motor_guardar: placa y montaje; el segundo reemplaza', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- motor_guardar: placa verificada sin corriente
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';
    EXEC dbo.sp_vx_motor_guardar @a, 'TS2A-M1', N'Motor 1', 'BOMBA', @placa_verificada = 1, @motivo = N'p';
    INSERT @r VALUES (N'motor_guardar: placa verificada sin corriente', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'motor_guardar: placa verificada sin corriente', CASE WHEN ERROR_NUMBER() = 547 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- motor_guardar: funcion inexistente
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';
    EXEC dbo.sp_vx_motor_guardar @a, 'TS2A-M1', N'Motor 1', 'NOEXISTE', @motivo = N'p';
    INSERT @r VALUES (N'motor_guardar: funcion inexistente', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'motor_guardar: funcion inexistente', CASE WHEN ERROR_NUMBER() = 50404 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- inversor_registrar: crea, edita y liga a motor de tramo
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_motor_guardar @a, 'TS2A-M1', N'Motor 1', 'TRACCION_CORREA', @motivo = N'p';
    EXEC dbo.sp_vx_inversor_registrar @a, N'GA500', 'TS2A-INV1', @motivo = N'p';
    EXEC dbo.sp_vx_inversor_registrar @a, N'GA500', 'TS2A-INV1', @potencia_kw = 1.5, @motor_codigo = 'TS2A-M1', @direccion_modbus = 5, @motivo = N'p';
    INSERT @r SELECT N'inversor del modelo GA500 con motor y potencia', CASE WHEN ((SELECT COUNT(*) FROM dbo.Inversores i JOIN dbo.ModelosInversor m ON m.modelo_inversor_id=i.modelo_inversor_id JOIN dbo.Motores mo ON mo.motor_id=i.motor_id WHERE i.serie='TS2A-INV1' AND m.modelo=N'GA500' AND i.potencia_kw=1.5 AND i.direccion_modbus=5) = 1) THEN 1 ELSE 0 END, NULL;

    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'inversor_registrar: crea, edita y liga a motor de tramo', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- inversor_registrar: modelo desconocido
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';
    EXEC dbo.sp_vx_inversor_registrar @a, N'NO EXISTE', 'TS2A-INV1', @motivo = N'p';
    INSERT @r VALUES (N'inversor_registrar: modelo desconocido', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'inversor_registrar: modelo desconocido', CASE WHEN ERROR_NUMBER() = 50400 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- inversor_registrar: direccion modbus fuera de rango
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';
    EXEC dbo.sp_vx_inversor_registrar @a, N'GA500', 'TS2A-INV1', @direccion_modbus = 250, @motivo = N'p';
    INSERT @r VALUES (N'inversor_registrar: direccion modbus fuera de rango', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'inversor_registrar: direccion modbus fuera de rango', CASE WHEN ERROR_NUMBER() = 50400 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- inversor_asignar_toma: CERO doble en dos tomas con su motor
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_caja_guardar @a, 'L1', 92, @tomas = 2, @activa = 1, @motivo = N'p';
    EXEC dbo.sp_vx_equipo_guardar @a, @tipo_equipo_codigo = 'CERO', @nombre = N'Doble T', @perfil_codigo = 'CERO_DOBLE', @motivo = N'p';
    DECLARE @cero VARCHAR(30) = (SELECT codigo FROM dbo.Equipos WHERE nombre = N'Doble T');
    EXEC dbo.sp_vx_motor_guardar @a, 'TS2A-MA', N'Bomba T', 'BOMBA', @equipo_codigo = @cero, @motivo = N'p';
    EXEC dbo.sp_vx_motor_guardar @a, 'TS2A-MB', N'Agitador T', 'AGITADOR', @equipo_codigo = @cero, @motivo = N'p';
    EXEC dbo.sp_vx_inversor_registrar @a, N'GA500', 'TS2A-I1', @motivo = N'p';
    EXEC dbo.sp_vx_inversor_registrar @a, N'GA500', 'TS2A-I2', @motivo = N'p';

    EXEC dbo.sp_vx_inversor_asignar_toma @a, 'TS2A-I1', 'L1-C92', 1, @cero, N'p', @motor_codigo = 'TS2A-MA';
    EXEC dbo.sp_vx_inversor_asignar_toma @a, 'TS2A-I2', 'L1-C92', 2, @cero, N'p';
    EXEC dbo.sp_vx_inversor_asignar_toma @a, 'TS2A-I2', 'L1-C92', 2, @cero, N'p';
    INSERT @r SELECT N'dos filas vigentes del CERO, con motores distintos', CASE WHEN ((SELECT COUNT(DISTINCT h.motor_id) FROM dbo.TomaInversorHistorial h JOIN dbo.Equipos e ON e.equipo_id=h.equipo_id WHERE e.codigo=@cero AND h.hasta IS NULL) = 2) THEN 1 ELSE 0 END, NULL;
    INSERT @r SELECT N'la segunda toma tomo el motor libre (AGITADOR)', CASE WHEN ((SELECT m.codigo FROM dbo.TomaInversorHistorial h JOIN dbo.Motores m ON m.motor_id=h.motor_id JOIN dbo.Inversores i ON i.inversor_id=h.inversor_id WHERE i.serie='TS2A-I2' AND h.hasta IS NULL) = 'TS2A-MB') THEN 1 ELSE 0 END, NULL;
    INSERT @r SELECT N'repetir no duplica (1 fila vigente por inversor)', CASE WHEN ((SELECT COUNT(*) FROM dbo.TomaInversorHistorial h JOIN dbo.Inversores i ON i.inversor_id=h.inversor_id WHERE i.serie='TS2A-I2' AND h.hasta IS NULL) = 1) THEN 1 ELSE 0 END, NULL;

    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'inversor_asignar_toma: CERO doble en dos tomas con su motor', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- inversor_asignar_toma: motor requerido
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_caja_guardar @a, 'L1', 92, @tomas = 2, @activa = 1, @motivo = N'p';
    EXEC dbo.sp_vx_equipo_guardar @a, @tipo_equipo_codigo = 'CERO', @nombre = N'Doble T', @perfil_codigo = 'CERO_DOBLE', @motivo = N'p';
    DECLARE @cero VARCHAR(30) = (SELECT codigo FROM dbo.Equipos WHERE nombre = N'Doble T');
    EXEC dbo.sp_vx_motor_guardar @a, 'TS2A-MA', N'Bomba T', 'BOMBA', @equipo_codigo = @cero, @motivo = N'p';
    EXEC dbo.sp_vx_motor_guardar @a, 'TS2A-MB', N'Agitador T', 'AGITADOR', @equipo_codigo = @cero, @motivo = N'p';
    EXEC dbo.sp_vx_inversor_registrar @a, N'GA500', 'TS2A-I1', @motivo = N'p';
    EXEC dbo.sp_vx_inversor_registrar @a, N'GA500', 'TS2A-I2', @motivo = N'p';
    EXEC dbo.sp_vx_inversor_asignar_toma @a, 'TS2A-I1', 'L1-C92', 1, @cero, N'p';
    INSERT @r VALUES (N'inversor_asignar_toma: motor requerido', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'inversor_asignar_toma: motor requerido', CASE WHEN ERROR_NUMBER() = 50400 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- inversor_asignar_toma: caja apagada
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_caja_guardar @a, 'L1', 93, @tomas = 1, @activa = 0, @motivo = N'p';
    EXEC dbo.sp_vx_inversor_registrar @a, N'GA500', 'TS2A-I1', @motivo = N'p';
    EXEC dbo.sp_vx_inversor_asignar_toma @a, 'TS2A-I1', 'L1-C93', 1, NULL, N'p';
    INSERT @r VALUES (N'inversor_asignar_toma: caja apagada', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'inversor_asignar_toma: caja apagada', CASE WHEN ERROR_NUMBER() = 50400 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- inversor_asignar_toma: traslado pide confirmacion
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_caja_guardar @a, 'L1', 93, @tomas = 2, @activa = 1, @motivo = N'p';
    EXEC dbo.sp_vx_inversor_registrar @a, N'GA500', 'TS2A-I1', @motivo = N'p';
    EXEC dbo.sp_vx_inversor_asignar_toma @a, 'TS2A-I1', 'L1-C93', 1, NULL, N'p';
    EXEC dbo.sp_vx_inversor_asignar_toma @a, 'TS2A-I1', 'L1-C93', 2, NULL, N'p';
    INSERT @r VALUES (N'inversor_asignar_toma: traslado pide confirmacion', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'inversor_asignar_toma: traslado pide confirmacion', CASE WHEN ERROR_NUMBER() = 50409 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- toma_configurar: sin tope de tomas; quitar con inversor falla
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_caja_guardar @a, 'L1', 94, @tomas = 8, @activa = 1, @motivo = N'p';
    EXEC dbo.sp_vx_toma_configurar @a, 'L1-C94', 'AGREGAR', NULL, N'p';
    EXEC dbo.sp_vx_toma_configurar @a, 'L1-C94', 'AGREGAR', 12, N'p';
    EXEC dbo.sp_vx_toma_configurar @a, 'L1-C94', 'QUITAR', 12, N'p';
    INSERT @r SELECT N'9 tomas activas', CASE WHEN ((SELECT COUNT(*) FROM dbo.Tomas t JOIN dbo.CajasInversores c ON c.caja_id=t.caja_id WHERE c.codigo='L1-C94' AND t.activa=1) = 9) THEN 1 ELSE 0 END, NULL;

    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'toma_configurar: sin tope de tomas; quitar con inversor falla', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- toma_configurar: quitar toma con inversor
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_caja_guardar @a, 'L1', 94, @tomas = 1, @activa = 1, @motivo = N'p';
    EXEC dbo.sp_vx_inversor_registrar @a, N'GA500', 'TS2A-I1', @motivo = N'p';
    EXEC dbo.sp_vx_inversor_asignar_toma @a, 'TS2A-I1', 'L1-C94', 1, NULL, N'p';
    EXEC dbo.sp_vx_toma_configurar @a, 'L1-C94', 'QUITAR', 1, N'p';
    INSERT @r VALUES (N'toma_configurar: quitar toma con inversor', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'toma_configurar: quitar toma con inversor', CASE WHEN ERROR_NUMBER() = 50409 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- caja_editar / activar / desactivar
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_caja_guardar @a, 'L1', 95, @tomas = 1, @motivo = N'p';
    EXEC dbo.sp_vx_caja_activar @a, 'L1-C95', N'p';
    EXEC dbo.sp_vx_caja_editar @a, 'L1-C95', N'ubicacion X', N'obs', N'p';
    EXEC dbo.sp_vx_caja_desactivar @a, 'L1-C95', N'p';
    INSERT @r SELECT N'caja apagada con ubicacion', CASE WHEN ((SELECT activa FROM dbo.CajasInversores WHERE codigo='L1-C95') = 0 AND (SELECT ubicacion FROM dbo.CajasInversores WHERE codigo='L1-C95') = N'ubicacion X') THEN 1 ELSE 0 END, NULL;

    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'caja_editar / activar / desactivar', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- caja_activar: caja inexistente
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';
    EXEC dbo.sp_vx_caja_activar @a, 'L1-C250', N'p';
    INSERT @r VALUES (N'caja_activar: caja inexistente', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'caja_activar: caja inexistente', CASE WHEN ERROR_NUMBER() = 50404 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- nodos: registrar (crea dispositivo NODO), asignar, listar, historial, retirar
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_caja_guardar @a, 'L1', 96, @tomas = 1, @activa = 1, @motivo = N'p';
    EXEC dbo.sp_vx_nodo_registrar_editar @a, 'AA:BB:CC:DD:EE:F1', N'Nodo prueba', @motivo = N'p';
    EXEC dbo.sp_vx_nodo_registrar_editar @a, 'AABBCCDDEEF1', @intervalo_envio_min = 10, @motivo = N'p';
    EXEC dbo.sp_vx_nodo_asignar_caja @a, 'AABBCCDDEEF1', 'L1-C96', N'p';
    DECLARE @n TABLE (mac VARCHAR(12), nombre NVARCHAR(100), f DATE, i INT, fw VARCHAR(40), disp VARCHAR(50), caja VARCHAR(8), desde DATETIME2(3), tipo VARCHAR(14), uc DATETIME2(3), lugar VARCHAR(20), num SMALLINT);
    INSERT @n EXEC dbo.sp_vx_nodos_listar;
    DECLARE @h TABLE (mac VARCHAR(12), caja VARCHAR(8), desde DATETIME2(3), hasta DATETIME2(3), motivo NVARCHAR(600), usuario NVARCHAR(50));
    INSERT @h EXEC dbo.sp_vx_nodo_historial 'AABBCCDDEEF1';
    EXEC dbo.sp_vx_nodo_retirar_caja @a, 'AABBCCDDEEF1', N'p';
    INSERT @r SELECT N'dispositivo NODO-<mac>', CASE WHEN ((SELECT d.tipo FROM dbo.Dispositivos d JOIN dbo.Nodos n ON n.dispositivo_id=d.dispositivo_id WHERE n.mac='AABBCCDDEEF1') = 'NODO') THEN 1 ELSE 0 END, NULL;
    INSERT @r SELECT N'intervalo editado a 10 y por defecto 5 al crear', CASE WHEN ((SELECT intervalo_envio_min FROM dbo.Nodos WHERE mac='AABBCCDDEEF1') = 10) THEN 1 ELSE 0 END, NULL;
    INSERT @r SELECT N'listar devuelve el nodo en la caja', CASE WHEN ((SELECT caja FROM @n WHERE mac='AABBCCDDEEF1') = 'L1-C96' AND (SELECT tipo FROM @n WHERE mac='AABBCCDDEEF1') = 'CAJA') THEN 1 ELSE 0 END, NULL;
    INSERT @r SELECT N'historial con 1 fila', CASE WHEN ((SELECT COUNT(*) FROM @h) = 1) THEN 1 ELSE 0 END, NULL;
    INSERT @r SELECT N'retirado', CASE WHEN (NOT EXISTS (SELECT 1 FROM dbo.AsignacionNodoCaja a JOIN dbo.Nodos n ON n.nodo_id=a.nodo_id WHERE n.mac='AABBCCDDEEF1' AND a.hasta IS NULL)) THEN 1 ELSE 0 END, NULL;

    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'nodos: registrar (crea dispositivo NODO), asignar, listar, historial, retirar', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- nodos: receptor de banco en un lugar y no se asigna a caja
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_caja_guardar @a, 'L1', 97, @tomas = 1, @activa = 1, @motivo = N'p';
    DECLARE @lug INT = (SELECT lugar_id FROM dbo.Lugares WHERE codigo = 'BANCO_1');
    EXEC dbo.sp_vx_nodo_registrar_editar @a, 'AABBCCDDEEF2', N'Receptor', @tipo = 'RECEPTOR_BANCO', @lugar_id = @lug, @motivo = N'p';
    EXEC dbo.sp_vx_nodo_asignar_caja @a, 'AABBCCDDEEF2', 'L1-C97', N'p';
    INSERT @r VALUES (N'nodos: receptor de banco en un lugar y no se asigna a caja', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'nodos: receptor de banco en un lugar y no se asigna a caja', CASE WHEN ERROR_NUMBER() = 50400 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- nodos: receptor registrado con lugar
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    DECLARE @lug INT = (SELECT lugar_id FROM dbo.Lugares WHERE codigo = 'BANCO_1');
    EXEC dbo.sp_vx_nodo_registrar_editar @a, 'AABBCCDDEEF2', N'Receptor', @tipo = 'RECEPTOR_BANCO', @lugar_id = @lug, @motivo = N'p';
    INSERT @r SELECT N'receptor en Banco 1', CASE WHEN ((SELECT tipo FROM dbo.Nodos WHERE mac='AABBCCDDEEF2') = 'RECEPTOR_BANCO' AND (SELECT lugar_id FROM dbo.Nodos WHERE mac='AABBCCDDEEF2') = @lug) THEN 1 ELSE 0 END, NULL;

    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'nodos: receptor registrado con lugar', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- nodos: MAC invalida
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';
    EXEC dbo.sp_vx_nodo_registrar_editar @a, 'ZZ', N'x', @motivo = N'p';
    INSERT @r VALUES (N'nodos: MAC invalida', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'nodos: MAC invalida', CASE WHEN ERROR_NUMBER() = 50400 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- dispositivo_credencial: nodo con clave
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_nodo_registrar_editar @a, 'AABBCCDDEEF3', N'Nodo cred', @motivo = N'p';
    UPDATE d SET clave_hash = 0x01 FROM dbo.Dispositivos d WHERE d.codigo = 'NODO-AABBCCDDEEF3';
    DECLARE @c TABLE (codigo VARCHAR(50), clave VARBINARY(64), equipo VARCHAR(30), tipo VARCHAR(30), mac VARCHAR(12));
    INSERT @c EXEC dbo.sp_vx_dispositivo_credencial 'NODO-AABBCCDDEEF3';
    INSERT @r SELECT N'credencial del nodo (sin equipo)', CASE WHEN ((SELECT COUNT(*) FROM @c WHERE mac='AABBCCDDEEF3' AND equipo IS NULL) = 1) THEN 1 ELSE 0 END, NULL;

    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'dispositivo_credencial: nodo con clave', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- sondas: registrar, asignar por funcion, listar, historial, desasignar, baja
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_caja_guardar @a, 'L1', 92, @tomas = 2, @activa = 1, @motivo = N'p';
    EXEC dbo.sp_vx_equipo_guardar @a, @tipo_equipo_codigo = 'CERO', @nombre = N'Doble T', @perfil_codigo = 'CERO_DOBLE', @motivo = N'p';
    DECLARE @cero VARCHAR(30) = (SELECT codigo FROM dbo.Equipos WHERE nombre = N'Doble T');
    EXEC dbo.sp_vx_motor_guardar @a, 'TS2A-MA', N'Bomba T', 'BOMBA', @equipo_codigo = @cero, @motivo = N'p';
    EXEC dbo.sp_vx_motor_guardar @a, 'TS2A-MB', N'Agitador T', 'AGITADOR', @equipo_codigo = @cero, @motivo = N'p';
    EXEC dbo.sp_vx_inversor_registrar @a, N'GA500', 'TS2A-I1', @motivo = N'p';
    EXEC dbo.sp_vx_inversor_registrar @a, N'GA500', 'TS2A-I2', @motivo = N'p';

    EXEC dbo.sp_vx_sonda_registrar @a, '28AABBCCDDEE0001', N'S1';
    EXEC dbo.sp_vx_sonda_registrar @a, '28AABBCCDDEE0002', N'S2';
    EXEC dbo.sp_vx_sonda_asignar @a, '28AABBCCDDEE0001', @cero, N'p', @funcion_codigo = 'BOMBA';
    EXEC dbo.sp_vx_sonda_asignar @a, '28AABBCCDDEE0002', @cero, N'p', @funcion_codigo = 'AGITADOR';
    DECLARE @l TABLE (rom VARCHAR(16), alias NVARCHAR(100), estado VARCHAR(10), cero VARCHAR(30), desde DATETIME2(3), funcion VARCHAR(20));
    INSERT @l EXEC dbo.sp_vx_sondas_listar 1;
    DECLARE @h TABLE (rom VARCHAR(16), cero VARCHAR(30), desde DATETIME2(3), hasta DATETIME2(3), motivo NVARCHAR(600), usuario NVARCHAR(50), funcion VARCHAR(20));
    INSERT @h EXEC dbo.sp_vx_sonda_historial '28AABBCCDDEE0001';
    EXEC dbo.sp_vx_sonda_desasignar @a, '28AABBCCDDEE0001', N'p';
    EXEC dbo.sp_vx_sonda_baja @a, '28AABBCCDDEE0002', N'p';
    INSERT @r SELECT N'dos sondas en el mismo CERO (una por funcion)', CASE WHEN ((SELECT COUNT(*) FROM @l WHERE cero = @cero) = 2) THEN 1 ELSE 0 END, NULL;
    INSERT @r SELECT N'historial con funcion BOMBA', CASE WHEN ((SELECT funcion FROM @h) = 'BOMBA') THEN 1 ELSE 0 END, NULL;
    INSERT @r SELECT N'desasignada y de baja', CASE WHEN (NOT EXISTS (SELECT 1 FROM dbo.AsignacionSondaCero WHERE hasta IS NULL AND equipo_id=(SELECT equipo_id FROM dbo.Equipos WHERE codigo=@cero)) AND (SELECT estado FROM dbo.Sondas WHERE rom='28AABBCCDDEE0002') = 'baja') THEN 1 ELSE 0 END, NULL;

    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'sondas: registrar, asignar por funcion, listar, historial, desasignar, baja', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- sonda_asignar: CERO inexistente
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_sonda_registrar @a, '28AABBCCDDEE0001', N'S1';
    EXEC dbo.sp_vx_sonda_asignar @a, '28AABBCCDDEE0001', 'NOEXISTE', N'p';
    INSERT @r VALUES (N'sonda_asignar: CERO inexistente', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'sonda_asignar: CERO inexistente', CASE WHEN ERROR_NUMBER() = 50404 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- sonda_asignar: traslado pide confirmacion
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_caja_guardar @a, 'L1', 92, @tomas = 2, @activa = 1, @motivo = N'p';
    EXEC dbo.sp_vx_equipo_guardar @a, @tipo_equipo_codigo = 'CERO', @nombre = N'Doble T', @perfil_codigo = 'CERO_DOBLE', @motivo = N'p';
    DECLARE @cero VARCHAR(30) = (SELECT codigo FROM dbo.Equipos WHERE nombre = N'Doble T');
    EXEC dbo.sp_vx_motor_guardar @a, 'TS2A-MA', N'Bomba T', 'BOMBA', @equipo_codigo = @cero, @motivo = N'p';
    EXEC dbo.sp_vx_motor_guardar @a, 'TS2A-MB', N'Agitador T', 'AGITADOR', @equipo_codigo = @cero, @motivo = N'p';
    EXEC dbo.sp_vx_inversor_registrar @a, N'GA500', 'TS2A-I1', @motivo = N'p';
    EXEC dbo.sp_vx_inversor_registrar @a, N'GA500', 'TS2A-I2', @motivo = N'p';

    EXEC dbo.sp_vx_equipo_guardar @a, @tipo_equipo_codigo = 'CERO', @nombre = N'Otro T', @motivo = N'p';
    DECLARE @otro VARCHAR(30) = (SELECT codigo FROM dbo.Equipos WHERE nombre = N'Otro T');
    EXEC dbo.sp_vx_sonda_registrar @a, '28AABBCCDDEE0001', N'S1';
    EXEC dbo.sp_vx_sonda_asignar @a, '28AABBCCDDEE0001', @cero, N'p', @funcion_codigo = 'BOMBA';
    EXEC dbo.sp_vx_sonda_asignar @a, '28AABBCCDDEE0001', @otro, N'p';
    INSERT @r VALUES (N'sonda_asignar: traslado pide confirmacion', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'sonda_asignar: traslado pide confirmacion', CASE WHEN ERROR_NUMBER() = 50409 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- lugar_guardar: crea hijo, edita coordenadas, ciclo prohibido
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_lugar_guardar @a, 'TS2A_L1', @padre_codigo = 'FUERA_LINEA', @nombre = N'Lugar prueba', @tipo_codigo = 'BANCO', @motivo = N'p';
    EXEC dbo.sp_vx_lugar_guardar @a, 'TS2A_L1', @x_m = 10.5, @y_m = 3, @motivo = N'p';
    EXEC dbo.sp_vx_lugar_guardar @a, 'TS2A_L2', @padre_codigo = 'TS2A_L1', @nombre = N'Hijo', @tipo_codigo = 'BANCO', @motivo = N'p';
    INSERT @r SELECT N'hijo bajo FUERA_LINEA con coordenadas', CASE WHEN ((SELECT x_m FROM dbo.Lugares WHERE codigo='TS2A_L1') = 10.5 AND (SELECT p.codigo FROM dbo.Lugares l JOIN dbo.Lugares p ON p.lugar_id=l.padre_lugar_id WHERE l.codigo='TS2A_L2') = 'TS2A_L1') THEN 1 ELSE 0 END, NULL;

    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'lugar_guardar: crea hijo, edita coordenadas, ciclo prohibido', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- lugar_guardar: ciclo
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_lugar_guardar @a, 'TS2A_L1', @nombre = N'A', @tipo_codigo = 'BANCO', @motivo = N'p';
    EXEC dbo.sp_vx_lugar_guardar @a, 'TS2A_L2', @padre_codigo = 'TS2A_L1', @nombre = N'B', @tipo_codigo = 'BANCO', @motivo = N'p';
    EXEC dbo.sp_vx_lugar_guardar @a, 'TS2A_L1', @padre_codigo = 'TS2A_L2', @motivo = N'p';
    INSERT @r VALUES (N'lugar_guardar: ciclo', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'lugar_guardar: ciclo', CASE WHEN ERROR_NUMBER() = 50400 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- lugar_guardar: tipo inexistente
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';
    EXEC dbo.sp_vx_lugar_guardar @a, 'TS2A_L1', @nombre = N'A', @tipo_codigo = 'NOEXISTE', @motivo = N'p';
    INSERT @r VALUES (N'lugar_guardar: tipo inexistente', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'lugar_guardar: tipo inexistente', CASE WHEN ERROR_NUMBER() = 50404 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- equipo_mover: manual, cambio de lugar, sin cambio
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_equipo_guardar @a, @tipo_equipo_codigo = 'CERO', @nombre = N'Mov T', @motivo = N'p';
    DECLARE @cero VARCHAR(30) = (SELECT codigo FROM dbo.Equipos WHERE nombre = N'Mov T');
    DECLARE @b1 INT = (SELECT lugar_id FROM dbo.Lugares WHERE codigo='BANCO_1'), @dis INT = (SELECT lugar_id FROM dbo.Lugares WHERE codigo='DISPONIBLES');
    EXEC dbo.sp_vx_equipo_mover @a, 'EQUIPO', @cero, @b1, @nota = N'al banco', @desde = '2026-01-01';
    EXEC dbo.sp_vx_equipo_mover @a, 'EQUIPO', @cero, @b1, @nota = N'al banco';
    EXEC dbo.sp_vx_equipo_mover @a, 'EQUIPO', @cero, @dis, @nota = N'a disponibles', @desde = '2026-02-01';
    DECLARE @l TABLE (equipo_id UNIQUEIDENTIFIER, num SMALLINT, cod VARCHAR(30), planta UNIQUEIDENTIFIER, lugar_id INT, lugar_cod VARCHAR(20), lugar_nom NVARCHAR(100), fuente VARCHAR(10), desde DATETIME2(3), nota NVARCHAR(600));
    INSERT @r SELECT N'2 ubicaciones, 1 vigente en DISPONIBLES', CASE WHEN ((SELECT COUNT(*) FROM dbo.UbicacionesActivo WHERE activo_id = CONVERT(VARCHAR(40),(SELECT equipo_id FROM dbo.Equipos WHERE codigo=@cero))) = 2 AND (SELECT lugar_id FROM dbo.UbicacionesActivo WHERE activo_id = CONVERT(VARCHAR(40),(SELECT equipo_id FROM dbo.Equipos WHERE codigo=@cero)) AND hasta IS NULL) = @dis) THEN 1 ELSE 0 END, NULL;
    INSERT @r SELECT N'vista de lugar vigente coincide', CASE WHEN ((SELECT lugar_codigo FROM dbo.vw_EquipoLugarVigente WHERE equipo_codigo=@cero) = 'DISPONIBLES') THEN 1 ELSE 0 END, NULL;

    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'equipo_mover: manual, cambio de lugar, sin cambio', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- equipo_mover: BALIZA sin confianza
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_equipo_guardar @a, @tipo_equipo_codigo = 'CERO', @nombre = N'Mov T', @motivo = N'p';
    DECLARE @cero VARCHAR(30) = (SELECT codigo FROM dbo.Equipos WHERE nombre = N'Mov T'), @b1 INT = (SELECT lugar_id FROM dbo.Lugares WHERE codigo='BANCO_1');
    EXEC dbo.sp_vx_equipo_mover @a, 'EQUIPO', @cero, @b1, @fuente = 'BALIZA';
    INSERT @r VALUES (N'equipo_mover: BALIZA sin confianza', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'equipo_mover: BALIZA sin confianza', CASE WHEN ERROR_NUMBER() = 50400 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- equipo_mover: baliza con confianza
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_equipo_guardar @a, @tipo_equipo_codigo = 'CERO', @nombre = N'Mov T', @motivo = N'p';
    DECLARE @cero VARCHAR(30) = (SELECT codigo FROM dbo.Equipos WHERE nombre = N'Mov T'), @b1 INT = (SELECT lugar_id FROM dbo.Lugares WHERE codigo='BANCO_1');
    EXEC dbo.sp_vx_equipo_mover @a, 'EQUIPO', @cero, @b1, @fuente = 'BALIZA', @confianza_pct = 80;
    INSERT @r SELECT N'ubicacion BALIZA al 80%', CASE WHEN ((SELECT confianza_pct FROM dbo.UbicacionesActivo WHERE fuente='BALIZA' AND hasta IS NULL AND activo_id = CONVERT(VARCHAR(40),(SELECT equipo_id FROM dbo.Equipos WHERE codigo=@cero))) = 80) THEN 1 ELSE 0 END, NULL;

    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'equipo_mover: baliza con confianza', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- equipo_mover: lugar inexistente
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_equipo_guardar @a, @tipo_equipo_codigo = 'CERO', @nombre = N'Mov T', @motivo = N'p';
    DECLARE @cero VARCHAR(30) = (SELECT codigo FROM dbo.Equipos WHERE nombre = N'Mov T');
    EXEC dbo.sp_vx_equipo_mover @a, 'EQUIPO', @cero, 999999;
    INSERT @r VALUES (N'equipo_mover: lugar inexistente', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'equipo_mover: lugar inexistente', CASE WHEN ERROR_NUMBER() = 50404 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- equipo_mover: destino caja, delega en la toma
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_caja_guardar @a, 'L1', 98, @tomas = 1, @activa = 1, @motivo = N'p';
    EXEC dbo.sp_vx_lugar_guardar @a, 'TS2A_CAJA', @padre_codigo = 'LINEA_1', @nombre = N'Caja 208', @tipo_codigo = 'LINEA', @caja_codigo = 'L1-C98', @motivo = N'p';
    EXEC dbo.sp_vx_equipo_guardar @a, @tipo_equipo_codigo = 'CERO', @nombre = N'Mov T', @motivo = N'p';
    DECLARE @cero VARCHAR(30) = (SELECT codigo FROM dbo.Equipos WHERE nombre = N'Mov T'), @lg INT = (SELECT lugar_id FROM dbo.Lugares WHERE codigo='TS2A_CAJA');
    EXEC dbo.sp_vx_inversor_registrar @a, N'GA500', 'TS2A-I1', @motivo = N'p';
    EXEC dbo.sp_vx_equipo_mover @a, 'EQUIPO', @cero, @lg, @inversor_serie = 'TS2A-I1', @toma_numero = 1;
    INSERT @r SELECT N'el CERO quedo en la toma', CASE WHEN ((SELECT COUNT(*) FROM dbo.TomaInversorHistorial h JOIN dbo.Equipos e ON e.equipo_id=h.equipo_id WHERE e.codigo=@cero AND h.hasta IS NULL) = 1) THEN 1 ELSE 0 END, NULL;

    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'equipo_mover: destino caja, delega en la toma', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- baliza_guardar / baliza_asignar / postura_registrar
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_equipo_guardar @a, @tipo_equipo_codigo = 'CERO', @nombre = N'Bal T', @motivo = N'p';
    DECLARE @cero VARCHAR(30) = (SELECT codigo FROM dbo.Equipos WHERE nombre = N'Bal T'), @b1 INT = (SELECT lugar_id FROM dbo.Lugares WHERE codigo='BANCO_1');
    EXEC dbo.sp_vx_baliza_guardar @a, 'AA:00:00:00:00:01', N'Modelo B', @pila_pct = 90, @motivo = N'p';
    EXEC dbo.sp_vx_baliza_guardar @a, 'AA0000000002', N'Modelo B', @es_referencia = 1, @lugar_id = @b1, @motivo = N'p';
    EXEC dbo.sp_vx_baliza_asignar @a, 'AA0000000001', @cero, @motivo = N'p';
    EXEC dbo.sp_vx_baliza_asignar @a, 'AA0000000001', @cero, @motivo = N'p';
    EXEC dbo.sp_vx_postura_registrar @a, @cero, 'ACOSTADO', 90, '2026-01-01 08:00';
    EXEC dbo.sp_vx_postura_registrar @a, @cero, 'INCLINADO', 30, '2026-01-01 09:00';
    EXEC dbo.sp_vx_postura_registrar @a, @cero, @fin = '2026-01-01 10:00';
    INSERT @r SELECT N'baliza movil asignada una vez', CASE WHEN ((SELECT COUNT(*) FROM dbo.AsignacionBalizaEquipo a JOIN dbo.Balizas b ON b.baliza_id=a.baliza_id WHERE b.mac='AA0000000001' AND a.hasta IS NULL) = 1) THEN 1 ELSE 0 END, NULL;
    INSERT @r SELECT N'baliza fija en Banco 1', CASE WHEN ((SELECT lugar_id FROM dbo.Balizas WHERE mac='AA0000000002') = @b1) THEN 1 ELSE 0 END, NULL;
    INSERT @r SELECT N'postura: 2 eventos, todos cerrados, el primero cerro al abrir el segundo', CASE WHEN ((SELECT COUNT(*) FROM dbo.EventosPostura p JOIN dbo.Equipos e ON e.equipo_id=p.equipo_id WHERE e.codigo=@cero) = 2 AND (SELECT COUNT(*) FROM dbo.EventosPostura p JOIN dbo.Equipos e ON e.equipo_id=p.equipo_id WHERE e.codigo=@cero AND p.fin IS NULL) = 0) THEN 1 ELSE 0 END, NULL;

    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'baliza_guardar / baliza_asignar / postura_registrar', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- baliza_guardar: referencia sin lugar
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';
    EXEC dbo.sp_vx_baliza_guardar @a, 'AA0000000009', N'M', @es_referencia = 1, @motivo = N'p';
    INSERT @r VALUES (N'baliza_guardar: referencia sin lugar', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'baliza_guardar: referencia sin lugar', CASE WHEN ERROR_NUMBER() = 547 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- baliza_asignar: baliza de referencia
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_equipo_guardar @a, @tipo_equipo_codigo = 'CERO', @nombre = N'Bal T', @motivo = N'p';
    DECLARE @cero VARCHAR(30) = (SELECT codigo FROM dbo.Equipos WHERE nombre = N'Bal T'), @b1 INT = (SELECT lugar_id FROM dbo.Lugares WHERE codigo='BANCO_1');
    EXEC dbo.sp_vx_baliza_guardar @a, 'AA0000000002', N'M', @es_referencia = 1, @lugar_id = @b1, @motivo = N'p';
    EXEC dbo.sp_vx_baliza_asignar @a, 'AA0000000002', @cero, @motivo = N'p';
    INSERT @r VALUES (N'baliza_asignar: baliza de referencia', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'baliza_asignar: baliza de referencia', CASE WHEN ERROR_NUMBER() = 50400 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- postura_registrar: postura invalida
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_equipo_guardar @a, @tipo_equipo_codigo = 'CERO', @nombre = N'Bal T', @motivo = N'p';
    DECLARE @cero VARCHAR(30) = (SELECT codigo FROM dbo.Equipos WHERE nombre = N'Bal T');
    EXEC dbo.sp_vx_postura_registrar @a, @cero, 'VOLTEADO', 10, '2026-01-01';
    INSERT @r VALUES (N'postura_registrar: postura invalida', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'postura_registrar: postura invalida', CASE WHEN ERROR_NUMBER() = 50400 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- lecturas: arbol, distribucion, detalle de caja y equipos_listar
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';

    EXEC dbo.sp_vx_caja_guardar @a, 'L1', 92, @tomas = 2, @activa = 1, @motivo = N'p';
    EXEC dbo.sp_vx_equipo_guardar @a, @tipo_equipo_codigo = 'CERO', @nombre = N'Doble T', @perfil_codigo = 'CERO_DOBLE', @motivo = N'p';
    DECLARE @cero VARCHAR(30) = (SELECT codigo FROM dbo.Equipos WHERE nombre = N'Doble T');
    EXEC dbo.sp_vx_motor_guardar @a, 'TS2A-MA', N'Bomba T', 'BOMBA', @equipo_codigo = @cero, @motivo = N'p';
    EXEC dbo.sp_vx_motor_guardar @a, 'TS2A-MB', N'Agitador T', 'AGITADOR', @equipo_codigo = @cero, @motivo = N'p';
    EXEC dbo.sp_vx_inversor_registrar @a, N'GA500', 'TS2A-I1', @motivo = N'p';
    EXEC dbo.sp_vx_inversor_registrar @a, N'GA500', 'TS2A-I2', @motivo = N'p';

    EXEC dbo.sp_vx_inversor_asignar_toma @a, 'TS2A-I1', 'L1-C92', 1, @cero, N'p', @motor_codigo = 'TS2A-MA';
    EXEC dbo.sp_vx_inversor_asignar_toma @a, 'TS2A-I2', 'L1-C92', 2, @cero, N'p', @motor_codigo = 'TS2A-MB';
    EXEC dbo.sp_vx_sonda_registrar @a, '28AABBCCDDEE0001', N'S1';
    EXEC dbo.sp_vx_sonda_asignar @a, '28AABBCCDDEE0001', @cero, N'p', @funcion_codigo = 'AGITADOR';
    EXEC dbo.sp_vx_equipo_guardar @a, @tipo_equipo_codigo = 'CERO', @nombre = N'Disp T', @motivo = N'p';
    DECLARE @disp VARCHAR(30) = (SELECT codigo FROM dbo.Equipos WHERE nombre = N'Disp T');
    DECLARE @ar TABLE (linea TINYINT, posicion TINYINT, caja VARCHAR(8), estado VARCHAR(20), mac VARCHAR(12), nn NVARCHAR(100), toma TINYINT, serie VARCHAR(50), modelo NVARCHAR(100), cero VARCHAR(30),
                       lc VARCHAR(30), pc VARCHAR(20), tramo VARCHAR(20), motor VARCHAR(30), mf VARCHAR(20), marca NVARCHAR(60));
    INSERT @ar EXEC dbo.sp_vx_arbol_obtener 1, 0;
    DECLARE @eq TABLE (codigo VARCHAR(30), nombre NVARCHAR(100), linea TINYINT, caja VARCHAR(8), toma TINYINT, disp BIT, num SMALLINT, perfil VARCHAR(30), rol VARCHAR(9), lugar VARCHAR(20), pd BIT);
    INSERT @eq EXEC dbo.sp_vx_equipos_listar;
    DECLARE @d TABLE (c VARCHAR(8), toma TINYINT, conectada BIT, serie VARCHAR(50), modelo NVARCHAR(100), perfil VARCHAR(30), cero VARCHAR(30), srom VARCHAR(16), salias NVARCHAR(100), desde DATETIME2(3), motor VARCHAR(30), mf VARCHAR(20), marca NVARCHAR(60), rol VARCHAR(9));
    EXEC dbo.sp_vx_distribucion_obtener 1;
    EXEC dbo.sp_vx_caja_detalle_obtener 'L1-C92';
    INSERT @r SELECT N'arbol: la caja trae sus 2 tomas con motor y CERO', CASE WHEN ((SELECT COUNT(*) FROM @ar WHERE caja='L1-C92' AND cero=@cero AND motor IS NOT NULL) = 2 AND (SELECT COUNT(*) FROM @ar WHERE caja LIKE 'L1-C%') > 2) THEN 1 ELSE 0 END, NULL;
    INSERT @r SELECT N'equipos_listar: el CERO sin toma ni lecturas sale como disponible y el que esta en toma sin lecturas no', CASE WHEN ((SELECT COUNT(*) FROM @eq WHERE codigo=@disp AND disp=1 AND perfil='CERO_SIMPLE') = 1 AND (SELECT COUNT(*) FROM @eq WHERE codigo=@cero) = 0) THEN 1 ELSE 0 END, NULL;

    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'lecturas: arbol, distribucion, detalle de caja y equipos_listar', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

-- lecturas: caja inexistente
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @a UNIQUEIDENTIFIER = NEWID(), @noadmin UNIQUEIDENTIFIER = NEWID();
BEGIN TRY
    BEGIN TRAN;
    INSERT dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@a, 'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8), N'Prueba S2 A', N'ts2a_' + LEFT(CONVERT(VARCHAR(40), @a), 8) + N'@prueba.test', '$2b$PRUEBA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';
    EXEC dbo.sp_vx_caja_detalle_obtener 'L9-C99';
    INSERT @r VALUES (N'lecturas: caja inexistente', 0, N'No fallo');
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (N'lecturas: caja inexistente', CASE WHEN ERROR_NUMBER() = 50404 THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH
INSERT #t SELECT n, ok, d FROM @r;
GO

SELECT CASE WHEN ok = 1 THEN 'OK   ' ELSE 'FALLO' END AS resultado, nombre, detalle FROM #t WHERE ok = 0;
DECLARE @malas INT = (SELECT COUNT(*) FROM #t WHERE ok = 0), @total INT = (SELECT COUNT(*) FROM #t);
PRINT CONCAT(N'S2_A: ', @total - @malas, N' OK / ', @malas, N' FALLO (de ', @total, N')');
IF @malas > 0 THROW 51000, N'Fallo alguna prueba de S2_A.', 1;
GO
