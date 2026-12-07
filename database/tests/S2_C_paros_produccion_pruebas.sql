SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- S2_C_paros_produccion_pruebas.sql
-- Pruebas del GRUPO C de F07 / S2 (etapa 3): paros, causas, calendario de lineas, mantenimiento y produccion
-- (V023, V025, V026) y sus procedimientos R__*.
-- Ejecutar SOLO en la base de pruebas de S2, con el ayudante de la sesion (vx_prueba.sh).
-- Cada caso crea sus datos (usuarios, CERO, inversor, sesiones, lecturas...) dentro de BEGIN TRAN ... ROLLBACK:
-- no deja nada y otros grupos pueden probar a la vez. Los casos de error van en su propio lote porque los
-- procedimientos usan XACT_ABORT (el error deshace toda la transaccion de la prueba).
-- Resultado al final: lineas OK / FALLO y un conteo; termina con error 51000 si algo falla.
-- V015_produccion_pruebas.sql necesita los datos de la copia demo (CEROS, mediciones); en la base vacia de S2 no
-- aplica, y sus caminos (iniciar, detener, reanudar, finalizar, m2, horas, sello) se repiten aqui con datos propios.
-- ============================================================

SET NOCOUNT ON;
GO
IF DB_NAME() <> 'VERTEX_PRUEBA'
    RAISERROR (N'Estas pruebas solo se ejecutan en VERTEX_PRUEBA.', 20, 1) WITH LOG;
GO

IF OBJECT_ID('tempdb..#t') IS NOT NULL DROP TABLE #t;
CREATE TABLE #t (id INT IDENTITY(1, 1), nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
IF OBJECT_ID('tempdb..#ids') IS NOT NULL DROP TABLE #ids;
CREATE TABLE #ids (k VARCHAR(20) COLLATE DATABASE_DEFAULT PRIMARY KEY, g UNIQUEIDENTIFIER NULL, n BIGINT NULL);
GO

-- Fixture: 4 usuarios con rol, 1 CERO con inversor, estancia en una toma real de la caja de la primera linea
CREATE OR ALTER PROCEDURE #fx
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @pl UNIQUEIDENTIFIER = (SELECT TOP (1) planta_id FROM dbo.Plantas ORDER BY planta_num);
    DECLARE @toma_id UNIQUEIDENTIFIER, @toma_num SMALLINT, @caja UNIQUEIDENTIFIER, @ln UNIQUEIDENTIFIER;
    -- Estructura propia (linea, caja y toma nuevas con numero libre): no depende de lo que traiga la base (minada o limpia)
    DECLARE @ar UNIQUEIDENTIFIER = ISNULL((SELECT TOP (1) area_id FROM dbo.Lineas ORDER BY numero), '22222222-2222-2222-2222-222222222201');
    DECLARE @lnum TINYINT = (SELECT ISNULL(MAX(numero), 0) + 1 FROM dbo.Lineas WHERE planta_id = @pl);
    SET @ln = NEWID(); SET @caja = NEWID(); SET @toma_id = NEWID();
    INSERT INTO dbo.Lineas (linea_id, area_id, codigo, nombre, planta_id, numero) VALUES (@ln, @ar, 'L' + CAST(@lnum AS VARCHAR(3)), N'Linea prueba C', @pl, @lnum);
    INSERT INTO dbo.CajasInversores (caja_id, linea, posicion, linea_id) VALUES (@caja, @lnum, 1, @ln);
    INSERT INTO dbo.Tomas (toma_id, caja_id, numero) VALUES (@toma_id, @caja, 1);
    SET @toma_num = (SELECT toma_num FROM dbo.Tomas WHERE toma_id = @toma_id);
    DECLARE @te UNIQUEIDENTIFIER = (SELECT tipo_equipo_id FROM dbo.TiposEquipo WHERE codigo = 'CERO');
    DECLARE @pe UNIQUEIDENTIFIER = (SELECT perfil_id FROM dbo.PerfilesEquipo WHERE codigo = 'CERO_SIMPLE');
    DECLARE @u UNIQUEIDENTIFIER;
    DECLARE @roles TABLE (k VARCHAR(10) COLLATE DATABASE_DEFAULT, rol VARCHAR(30) COLLATE DATABASE_DEFAULT);
    INSERT INTO @roles VALUES ('admin', 'ADMINISTRADOR'), ('dir', 'DIRECTOR_PRODUCCION'), ('tec', 'TECNICO'), ('cons', 'CONSULTA');
    DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT k, rol FROM @roles;
    DECLARE @k VARCHAR(10), @rol VARCHAR(30);
    OPEN c; FETCH NEXT FROM c INTO @k, @rol;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @u = NEWID();
        INSERT INTO dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@u, 'tc_' + @k COLLATE DATABASE_DEFAULT, N'prueba', N'tc_' + @k + N'@prueba.test', '$2b$PRUEBA');
        INSERT INTO dbo.UsuarioRoles (usuario_id, rol_id) SELECT @u, rol_id FROM dbo.Roles WHERE codigo = @rol;
        INSERT INTO #ids (k, g) VALUES (@k, @u);
        FETCH NEXT FROM c INTO @k, @rol;
    END
    CLOSE c; DEALLOCATE c;
    DECLARE @eq UNIQUEIDENTIFIER = NEWID();
    INSERT INTO dbo.Equipos (equipo_id, codigo, nombre, tipo_equipo_id, perfil_id, area_id, linea_id, activo, tipo_equipo_num, planta_id)
    VALUES (@eq, 'TC-CERO-1', N'prueba', @te, @pe, @ar, @ln, 1, 1, @pl);
    DECLARE @inv UNIQUEIDENTIFIER = NEWID();
    INSERT INTO dbo.Inversores (inversor_id, modelo, serie, modelo_inversor_id)
    VALUES (@inv, 'GA500', 'TC-1', (SELECT TOP (1) modelo_inversor_id FROM dbo.ModelosInversor));
    INSERT INTO dbo.TomaInversorHistorial (historial_id, toma_id, inversor_id, equipo_id, desde, hasta, motivo)
    VALUES (NEWID(), @toma_id, @inv, @eq, '2025-09-01', NULL, N'prueba');
    INSERT INTO #ids (k, g, n) VALUES ('eq', @eq, (SELECT equipo_num FROM dbo.Equipos WHERE equipo_id = @eq)),
        ('toma', @toma_id, @toma_num), ('linea', @ln, (SELECT numero FROM dbo.Lineas WHERE linea_id = @ln)),
        ('planta', @pl, NULL), ('inv', @inv, (SELECT inversor_num FROM dbo.Inversores WHERE inversor_id = @inv)), ('caja', @caja, NULL);
END
GO

-- ===== Calendario de lineas =====
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
EXEC dbo.sp_vx_calendario_lineas_guardar @admin, @linea, '2025-10-01', NULL, 'ACTIVA', N'inicio del calendario';
EXEC dbo.sp_vx_calendario_lineas_guardar @dir, @linea, '2025-10-15', '2025-11-01', 'APAGADA_PROGRAMA', N'rotacion de lineas';
INSERT INTO @r VALUES (N'calendario: parte el vigente en 3 periodos', CASE WHEN ((SELECT COUNT(*) FROM dbo.CalendarioLineas WHERE linea_id = @linea) = 3) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'calendario: queda un solo vigente ACTIVA desde el 1 de agosto', CASE WHEN ((SELECT COUNT(*) FROM dbo.CalendarioLineas WHERE linea_id = @linea AND hasta IS NULL AND estado = 'ACTIVA' AND desde = '2025-11-01') = 1) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'calendario: periodo apagado 15 jul - 1 ago', CASE WHEN (EXISTS (SELECT 1 FROM dbo.CalendarioLineas WHERE linea_id = @linea AND estado = 'APAGADA_PROGRAMA' AND desde = '2025-10-15' AND hasta = '2025-11-01')) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'calendario: audita CALENDARIO_LINEA_GUARDAR', CASE WHEN ((SELECT COUNT(*) FROM dbo.Auditoria WHERE accion = 'CALENDARIO_LINEA_GUARDAR' AND usuario_id IN (@admin, @dir)) = 2) THEN 1 ELSE 0 END, NULL);
ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada lote 1', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
BEGIN TRY
EXEC dbo.sp_vx_calendario_lineas_guardar @admin, @linea, '2025-10-01', '2025-10-20', 'APAGADA_PROGRAMA';
EXEC dbo.sp_vx_calendario_lineas_guardar @admin, @linea, '2025-10-10', '2025-10-12', 'ACTIVA';
 INSERT INTO @r VALUES (N'calendario: rechaza el solape (50409)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'calendario: rechaza el solape (50409)', CASE WHEN @en = 50409 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion lote 2', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
BEGIN TRY
EXEC dbo.sp_vx_calendario_lineas_guardar @cons, @linea, '2025-10-01', NULL, 'ACTIVA';
 INSERT INTO @r VALUES (N'calendario: rol sin permiso (50403)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'calendario: rol sin permiso (50403)', CASE WHEN @en = 50403 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion lote 3', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
BEGIN TRY
EXEC dbo.sp_vx_calendario_lineas_guardar @admin, @linea, '2025-10-05', '2025-10-01', 'ACTIVA';
 INSERT INTO @r VALUES (N'calendario: fin antes del inicio (50400)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'calendario: fin antes del inicio (50400)', CASE WHEN @en = 50400 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion lote 4', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

-- ===== Causas de paro =====
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
EXEC dbo.sp_vx_causa_paro_guardar @admin, @codigo = 'TC_CAUSA', @nombre = N'Causa de prueba', @grupo = 'OPERACION', @planificado = 0, @es_falla = 1;
INSERT INTO @r VALUES (N'causa: se crea', CASE WHEN (EXISTS (SELECT 1 FROM dbo.CausasParo WHERE codigo = 'TC_CAUSA' AND activo = 1)) THEN 1 ELSE 0 END, NULL);
EXEC dbo.sp_vx_causa_paro_guardar @admin, @codigo = 'TC_CAUSA', @activo = 0, @firma = N'regla de prueba';
INSERT INTO @r VALUES (N'causa: se apaga sin borrar y guarda la firma', CASE WHEN (EXISTS (SELECT 1 FROM dbo.CausasParo WHERE codigo = 'TC_CAUSA' AND activo = 0 AND firma = N'regla de prueba')) THEN 1 ELSE 0 END, NULL);
ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada lote 5', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
BEGIN TRY
EXEC dbo.sp_vx_causa_paro_guardar @admin, @codigo = 'SIN_CLASIFICAR', @activo = 0;
 INSERT INTO @r VALUES (N'causa: SIN_CLASIFICAR no se apaga (50409)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'causa: SIN_CLASIFICAR no se apaga (50409)', CASE WHEN @en = 50409 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion lote 6', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
BEGIN TRY
EXEC dbo.sp_vx_causa_paro_guardar @tec, @codigo = 'TC_X', @nombre = N'x', @grupo = 'FALLA', @planificado = 0, @es_falla = 1;
 INSERT INTO @r VALUES (N'causa: solo administrador (50403)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'causa: solo administrador (50403)', CASE WHEN @en = 50403 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion lote 7', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

-- ===== Paros, advertencias y clasificacion =====
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
INSERT INTO dbo.SesionesMarcha (toma_num, inversor_num, equipo_num, inicio, fin, ultima_lectura, estado, seg_marcha, kwh, arranques, arranque_pico_ca, fin_motivo, rol_cero, origen)
VALUES (@toman, @invn, @eqn, '2025-10-01 06:00', '2025-10-01 10:00', '2025-10-01 10:00', 'ASIGNADA', 14400, 1, 1, 100, 'PARADA', 'PRINCIPAL', 'MANUAL'),
       (@toman, @invn, @eqn, '2025-10-02 06:00', '2025-10-02 10:00', '2025-10-02 10:00', 'ASIGNADA', 14400, 1, 1, 100, 'PARADA', 'PRINCIPAL', 'MANUAL'),
       (@toman, @invn, @eqn, '2025-10-03 06:00', '2025-10-03 10:00', '2025-10-03 10:00', 'ASIGNADA', 14400, 1, 1, 100, 'PARADA', 'PRINCIPAL', 'MANUAL'),
       (@toman, @invn, @eqn, '2025-10-04 06:00', '2025-10-04 06:35', '2025-10-04 06:35', 'ASIGNADA', 2100, 1, 1, 250, 'DESCONEXION', 'PRINCIPAL', 'MANUAL');
INSERT INTO dbo.EventosInversor (toma_num, inversor_num, equipo_num, instante, tipo, valor_antes, valor_despues, origen)
VALUES (@toman, @invn, @eqn, '2025-10-04 06:00', 'ARRANQUE', 0, 250, 1);
INSERT INTO dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen)
VALUES ('2025-10-03 12:00', @toman, @invn, @eqn, 0, 0, 5, 0, 0, 0, 1, 1);
INSERT INTO dbo.EventosPostura (equipo_id, inicio, postura, angulo_max_gr) VALUES (@eq, '2025-10-04 06:20', 'ACOSTADO', 90);
EXEC dbo.sp_vx_paros_revisar '2025-10-01', '2025-10-04 12:00', '2025-10-04 12:00';
INSERT INTO @r VALUES (N'paros_revisar: propone 4 paros de equipo', CASE WHEN ((SELECT COUNT(*) FROM dbo.Paros WHERE equipo_id = @eq AND estado = 'PROPUESTO' AND origen = 'SISTEMA') = 4) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'paros_revisar: los tres primeros se cierran con la siguiente sesion', CASE WHEN ((SELECT COUNT(*) FROM dbo.Paros WHERE equipo_id = @eq AND fin IS NOT NULL) = 3) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'paros_revisar: el ultimo queda abierto', CASE WHEN ((SELECT COUNT(*) FROM dbo.Paros WHERE equipo_id = @eq AND fin IS NULL AND inicio = '2025-10-04 06:35') = 1) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'paros_revisar: conectado en stand-by sugiere STANDBY_PRODUCCION (60)', CASE WHEN (EXISTS (SELECT 1 FROM dbo.Paros p JOIN dbo.CausasParo c ON c.causa_id = p.causa_sugerida_id WHERE p.equipo_id = @eq AND p.inicio = '2025-10-03 10:00' AND p.conectado = 1 AND c.codigo = 'STANDBY_PRODUCCION' AND p.puntaje_firma = 60 AND p.detiene_linea = 1)) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'paros_revisar: enlaza la sesion con su paro', CASE WHEN ((SELECT COUNT(*) FROM dbo.SesionesMarcha WHERE equipo_num = @eqn AND paro_id IS NOT NULL) = 4) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'paros_revisar: una advertencia POSIBLE_SEDIMENTACION con 3 refuerzos', CASE WHEN ((SELECT COUNT(*) FROM dbo.CambiosEstado c JOIN dbo.CatalogosValores v ON v.valor_id = c.advertencia_valor_id WHERE c.equipo_id = @eq AND c.tipo = 'ADVERTENCIA' AND v.codigo = 'POSIBLE_SEDIMENTACION' AND c.refuerzos = 3 AND c.estado = 'PENDIENTE') = 1) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'paros_revisar: enciende revisar_antes_uso', CASE WHEN (EXISTS (SELECT 1 FROM dbo.Equipos WHERE equipo_id = @eq AND revisar_antes_uso = 1 AND revisar_cambio_id IS NOT NULL)) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'paros_revisar: enlaza la advertencia con el paro', CASE WHEN (EXISTS (SELECT 1 FROM dbo.CambiosEstado c JOIN dbo.Paros p ON p.paro_id = c.paro_id WHERE c.equipo_id = @eq AND c.tipo = 'ADVERTENCIA' AND p.inicio = '2025-10-04 06:35')) THEN 1 ELSE 0 END, NULL);
EXEC dbo.sp_vx_paros_revisar '2025-10-01', '2025-10-04 12:00', '2025-10-04 12:00';
INSERT INTO @r VALUES (N'paros_revisar: repetirlo no duplica (idempotente)', CASE WHEN ((SELECT COUNT(*) FROM dbo.Paros WHERE equipo_id = @eq) = 4 AND (SELECT COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id = @eq AND tipo = 'ADVERTENCIA') = 1) THEN 1 ELSE 0 END, NULL);
SELECT @pid = paro_id FROM dbo.Paros WHERE equipo_id = @eq AND inicio = '2025-10-04 06:35';
DECLARE @sed SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'SEDIMENTACION'), @fm SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'FALLA_MECANICA');
DECLARE @cam UNIQUEIDENTIFIER = (SELECT cambio_id FROM dbo.CambiosEstado WHERE equipo_id = @eq AND tipo = 'ADVERTENCIA');
EXEC dbo.sp_vx_paro_clasificar @tec, @pid, 'CONFIRMAR', @sed, N'se vio sedimento en el tanque';
INSERT INTO @r VALUES (N'paro_clasificar: confirma con la causa elegida', CASE WHEN (EXISTS (SELECT 1 FROM dbo.Paros WHERE paro_id = @pid AND estado = 'CONFIRMADO' AND causa_id = @sed AND clasificado_por = @tec)) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'paro_clasificar: SEDIMENTACION mantiene la marca y clasifica el aviso', CASE WHEN (EXISTS (SELECT 1 FROM dbo.Equipos WHERE equipo_id = @eq AND revisar_antes_uso = 1) AND EXISTS (SELECT 1 FROM dbo.CambiosEstado WHERE cambio_id = @cam AND estado = 'CLASIFICADO' AND causa_id = @sed)) THEN 1 ELSE 0 END, NULL);
EXEC dbo.sp_vx_cambio_estado_clasificar @admin, @cam, NULL, N'otra causa', NULL, @fm;
INSERT INTO @r VALUES (N'cambio_estado_clasificar: la causa que descarta apaga revisar_antes_uso', CASE WHEN (EXISTS (SELECT 1 FROM dbo.Equipos WHERE equipo_id = @eq AND revisar_antes_uso = 0) AND EXISTS (SELECT 1 FROM dbo.CambiosEstado WHERE cambio_id = @cam AND causa_id = @fm AND motivo = 'OTRO')) THEN 1 ELSE 0 END, NULL);
SELECT @pid = paro_id FROM dbo.Paros WHERE equipo_id = @eq AND inicio = '2025-10-01 10:00';
EXEC dbo.sp_vx_paro_clasificar @dir, @pid, 'DESCARTAR', NULL, N'no fue un paro, cambio de turno';
INSERT INTO @r VALUES (N'paro_clasificar: descarta con nota', CASE WHEN (EXISTS (SELECT 1 FROM dbo.Paros WHERE paro_id = @pid AND estado = 'DESCARTADO' AND nota_descarte LIKE N'no fue un paro%')) THEN 1 ELSE 0 END, NULL);
ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada lote 8', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
INSERT INTO dbo.InterrupcionesEnergiaRed (alcance, clase, planta_id, inicio, fin, nodos_afectados, tomas_en_marcha, lecturas_recuperadas, origen)
VALUES ('PLANTA', 'ENERGIA_PLANTA', @planta, '2025-10-04 08:00', '2025-10-04 08:40', 60, 20, 0, 'SISTEMA');
EXEC dbo.sp_vx_paros_revisar '2025-10-04', '2025-10-04 12:00', '2025-10-04 12:00';
INSERT INTO @r VALUES (N'paros_revisar: la interrupcion de planta genera un paro PLANTA con CORTE_ENERGIA', CASE WHEN (EXISTS (SELECT 1 FROM dbo.Paros p JOIN dbo.CausasParo c ON c.causa_id = p.causa_sugerida_id WHERE p.alcance = 'PLANTA' AND p.estado = 'PROPUESTO' AND p.inicio = '2025-10-04 08:00' AND c.codigo = 'CORTE_ENERGIA' AND p.detiene_linea = 1)) THEN 1 ELSE 0 END, NULL);
ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada lote 9', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
BEGIN TRY
INSERT INTO dbo.SesionesMarcha (toma_num, inversor_num, equipo_num, inicio, fin, ultima_lectura, estado, seg_marcha, kwh, arranques, arranque_pico_ca, fin_motivo, rol_cero, origen)
VALUES (@toman, @invn, @eqn, '2025-10-01 06:00', '2025-10-01 10:00', '2025-10-01 10:00', 'ASIGNADA', 14400, 1, 1, 100, 'PARADA', 'PRINCIPAL', 'MANUAL'),
       (@toman, @invn, @eqn, '2025-10-02 06:00', '2025-10-02 10:00', '2025-10-02 10:00', 'ASIGNADA', 14400, 1, 1, 100, 'PARADA', 'PRINCIPAL', 'MANUAL'),
       (@toman, @invn, @eqn, '2025-10-03 06:00', '2025-10-03 10:00', '2025-10-03 10:00', 'ASIGNADA', 14400, 1, 1, 100, 'PARADA', 'PRINCIPAL', 'MANUAL'),
       (@toman, @invn, @eqn, '2025-10-04 06:00', '2025-10-04 06:35', '2025-10-04 06:35', 'ASIGNADA', 2100, 1, 1, 250, 'DESCONEXION', 'PRINCIPAL', 'MANUAL');
INSERT INTO dbo.EventosInversor (toma_num, inversor_num, equipo_num, instante, tipo, valor_antes, valor_despues, origen)
VALUES (@toman, @invn, @eqn, '2025-10-04 06:00', 'ARRANQUE', 0, 250, 1);
INSERT INTO dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen)
VALUES ('2025-10-03 12:00', @toman, @invn, @eqn, 0, 0, 5, 0, 0, 0, 1, 1);
INSERT INTO dbo.EventosPostura (equipo_id, inicio, postura, angulo_max_gr) VALUES (@eq, '2025-10-04 06:20', 'ACOSTADO', 90);
EXEC dbo.sp_vx_paros_revisar '2025-10-01', '2025-10-04 12:00', '2025-10-04 12:00';
SELECT @pid = paro_id FROM dbo.Paros WHERE equipo_id = @eq AND inicio = '2025-10-04 06:35';
EXEC dbo.sp_vx_paro_clasificar @admin, @pid, 'DESCARTAR', NULL, N'corto';
 INSERT INTO @r VALUES (N'paro_clasificar: descartar sin motivo suficiente (50400)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'paro_clasificar: descartar sin motivo suficiente (50400)', CASE WHEN @en = 50400 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion lote 10', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
BEGIN TRY
INSERT INTO dbo.SesionesMarcha (toma_num, inversor_num, equipo_num, inicio, fin, ultima_lectura, estado, seg_marcha, kwh, arranques, arranque_pico_ca, fin_motivo, rol_cero, origen)
VALUES (@toman, @invn, @eqn, '2025-10-01 06:00', '2025-10-01 10:00', '2025-10-01 10:00', 'ASIGNADA', 14400, 1, 1, 100, 'PARADA', 'PRINCIPAL', 'MANUAL'),
       (@toman, @invn, @eqn, '2025-10-02 06:00', '2025-10-02 10:00', '2025-10-02 10:00', 'ASIGNADA', 14400, 1, 1, 100, 'PARADA', 'PRINCIPAL', 'MANUAL'),
       (@toman, @invn, @eqn, '2025-10-03 06:00', '2025-10-03 10:00', '2025-10-03 10:00', 'ASIGNADA', 14400, 1, 1, 100, 'PARADA', 'PRINCIPAL', 'MANUAL'),
       (@toman, @invn, @eqn, '2025-10-04 06:00', '2025-10-04 06:35', '2025-10-04 06:35', 'ASIGNADA', 2100, 1, 1, 250, 'DESCONEXION', 'PRINCIPAL', 'MANUAL');
INSERT INTO dbo.EventosInversor (toma_num, inversor_num, equipo_num, instante, tipo, valor_antes, valor_despues, origen)
VALUES (@toman, @invn, @eqn, '2025-10-04 06:00', 'ARRANQUE', 0, 250, 1);
INSERT INTO dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen)
VALUES ('2025-10-03 12:00', @toman, @invn, @eqn, 0, 0, 5, 0, 0, 0, 1, 1);
INSERT INTO dbo.EventosPostura (equipo_id, inicio, postura, angulo_max_gr) VALUES (@eq, '2025-10-04 06:20', 'ACOSTADO', 90);
EXEC dbo.sp_vx_paros_revisar '2025-10-01', '2025-10-04 12:00', '2025-10-04 12:00';
SELECT @pid = paro_id FROM dbo.Paros WHERE equipo_id = @eq AND inicio = '2025-10-04 06:35';
EXEC dbo.sp_vx_paro_clasificar @cons, @pid, 'CONFIRMAR', 1, NULL;
 INSERT INTO @r VALUES (N'paro_clasificar: rol sin permiso (50403)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'paro_clasificar: rol sin permiso (50403)', CASE WHEN @en = 50403 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion lote 11', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
DECLARE @cp SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'OTRA');
EXEC dbo.sp_vx_paro_registrar @tec, 'LINEA', '2025-10-05 10:00', '2025-10-05 11:00', @linea_id = @linea, @causa_id = @cp, @nota = N'paro de linea de prueba', @origen = 'MINADO';
INSERT INTO @r VALUES (N'paro_registrar: LINEA confirmado con causa', CASE WHEN (EXISTS (SELECT 1 FROM dbo.Paros WHERE alcance = 'LINEA' AND linea_id = @linea AND estado = 'CONFIRMADO' AND origen = 'MINADO' AND planta_id = @planta AND clasificado_por = @tec)) THEN 1 ELSE 0 END, NULL);
ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada lote 12', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
BEGIN TRY
EXEC dbo.sp_vx_paro_registrar @tec, 'LINEA', '2025-10-05 10:00';
 INSERT INTO @r VALUES (N'paro_registrar: falta el objeto del alcance (50400)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'paro_registrar: falta el objeto del alcance (50400)', CASE WHEN @en = 50400 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion lote 13', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

-- ===== Mantenimiento =====
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
INSERT INTO dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen)
VALUES ('2025-10-04 12:00', @toman, @invn, @eqn, 300, 0, 5, 0, 0, 0, 1, 1);
UPDATE dbo.Equipos SET revisar_antes_uso = 1, revisar_desde = '2025-10-04' WHERE equipo_id = @eq;
EXEC dbo.sp_vx_registrar_intervencion @eq, NULL, 'MECANICO', 'PREVENTIVO', '2025-10-01 08:00', '2025-10-01 12:00', @tec, N'preventivo trimestral', N'sin novedad', N'cambio de rodamiento', 1,
     @prioridad = 'ALTA', @numero_sap = '4001', @retirado_en = '2025-10-01 08:10', @llegada_lugar_en = '2025-10-01 08:30', @regreso_en = '2025-10-01 11:30', @trabajo_min = 150, @espera_repuesto_min = 20, @origen = 'MINADO';
INSERT INTO @r VALUES (N'registrar_intervencion: retroactiva permitida y marcada', CASE WHEN (EXISTS (SELECT 1 FROM dbo.IntervencionesMantenimiento WHERE equipo_id = @eq AND es_retroactivo = 1 AND clase = 'PREVENTIVO' AND estado = 'CERRADA' AND prioridad = 'ALTA' AND origen = 'MINADO' AND trabajo_min = 150)) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'registrar_intervencion: cerrada apaga revisar_antes_uso', CASE WHEN (EXISTS (SELECT 1 FROM dbo.Equipos WHERE equipo_id = @eq AND revisar_antes_uso = 0)) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'registrar_intervencion: reinicia el ciclo (vw_CicloEquipo = ciclo 2)', CASE WHEN (EXISTS (SELECT 1 FROM dbo.vw_CicloEquipo WHERE equipo_id = @eq AND ciclo_numero = 2)) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'registrar_intervencion: audita REGISTRAR_INTERVENCION retroactiva', CASE WHEN (EXISTS (SELECT 1 FROM dbo.Auditoria WHERE accion = 'REGISTRAR_INTERVENCION' AND usuario_id = @tec AND motivo LIKE N'[[]RETROACTIVA]%')) THEN 1 ELSE 0 END, NULL);
ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada lote 14', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
EXEC dbo.sp_vx_repuesto_guardar @admin, @codigo = 'TC_REP', @nombre = N'Repuesto de prueba', @tipo_componente = 'RODAMIENTO';
INSERT INTO @r VALUES (N'repuesto_guardar: crea con tipo de componente', CASE WHEN (EXISTS (SELECT 1 FROM dbo.Repuestos WHERE codigo = 'TC_REP' AND tipo_componente_id IS NOT NULL AND activo = 1)) THEN 1 ELSE 0 END, NULL);
EXEC dbo.sp_vx_repuesto_guardar @admin, @codigo = 'TC_REP', @activo = 0, @codigo_sap = '99';
INSERT INTO @r VALUES (N'repuesto_guardar: edita y apaga', CASE WHEN (EXISTS (SELECT 1 FROM dbo.Repuestos WHERE codigo = 'TC_REP' AND activo = 0 AND codigo_sap = '99')) THEN 1 ELSE 0 END, NULL);
EXEC dbo.sp_vx_repuesto_guardar @admin, @codigo = 'TC_REP', @activo = 1;
EXEC dbo.sp_vx_personal_guardar @admin, @codigo = 'TEC-99', @rol = 'TECNICO', @especialidad = 'ELECTRICO';
INSERT INTO @r VALUES (N'personal_guardar: crea TEC-99', CASE WHEN (EXISTS (SELECT 1 FROM dbo.Personal WHERE codigo = 'TEC-99' AND especialidad_valor_id IS NOT NULL AND activo = 1)) THEN 1 ELSE 0 END, NULL);
DECLARE @cf SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'FALLA_ELECTRICA');
EXEC dbo.sp_vx_registrar_intervencion @eq, NULL, 'ELECTRICO', NULL, '2025-10-10 08:00', NULL, @tec, N'falla del inversor', @clase = 'CORRECTIVO', @causa_id = @cf, @instante = '2025-10-10 08:00';
SELECT @oid = intervencion_id FROM dbo.IntervencionesMantenimiento WHERE equipo_id = @eq;
INSERT INTO @r VALUES (N'registrar_intervencion: sin fecha_fin queda ABIERTA', CASE WHEN (EXISTS (SELECT 1 FROM dbo.IntervencionesMantenimiento WHERE intervencion_id = @oid AND estado = 'ABIERTA' AND prioridad = 'NORMAL' AND es_retroactivo = 0)) THEN 1 ELSE 0 END, NULL);
EXEC dbo.sp_vx_intervencion_cerrar @tec, @oid, 'EN_CURSO', @llegada_lugar_en = '2025-10-10 09:00', @retirado_en = '2025-10-10 08:30';
EXEC dbo.sp_vx_intervencion_cerrar @tec, @oid, 'ESPERA_REPUESTO', @espera_repuesto_min = 120;
EXEC dbo.sp_vx_intervencion_cerrar @tec, @oid, 'EN_CURSO';
INSERT INTO @r VALUES (N'intervencion_cerrar: ABIERTA -> EN_CURSO -> ESPERA_REPUESTO -> EN_CURSO', CASE WHEN (EXISTS (SELECT 1 FROM dbo.IntervencionesMantenimiento WHERE intervencion_id = @oid AND estado = 'EN_CURSO' AND espera_repuesto_min = 120 AND llegada_lugar_en = '2025-10-10 09:00')) THEN 1 ELSE 0 END, NULL);
EXEC dbo.sp_vx_intervencion_personal_guardar @tec, @oid, N'[{"codigo":"TEC-01","horas":3.5},{"codigo":"TEC-99","horas":1}]';
EXEC dbo.sp_vx_intervencion_repuestos_guardar @tec, @oid, N'[{"codigo":"TC_REP","cantidad":2,"sin_existencia":1}]';
INSERT INTO @r VALUES (N'intervencion_personal_guardar: 4,5 horas-hombre', CASE WHEN ((SELECT SUM(horas) FROM dbo.IntervencionPersonal WHERE intervencion_id = @oid) = 4.5) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'intervencion_repuestos_guardar: repuesto sin existencia', CASE WHEN (EXISTS (SELECT 1 FROM dbo.IntervencionRepuestos ir JOIN dbo.Repuestos r ON r.repuesto_id = ir.repuesto_id WHERE ir.intervencion_id = @oid AND r.codigo = 'TC_REP' AND ir.cantidad = 2 AND ir.sin_existencia = 1)) THEN 1 ELSE 0 END, NULL);
EXEC dbo.sp_vx_intervencion_personal_guardar @tec, @oid, N'[{"codigo":"TEC-01","horas":2}]';
INSERT INTO @r VALUES (N'intervencion_personal_guardar: reemplaza el conjunto', CASE WHEN ((SELECT COUNT(*) FROM dbo.IntervencionPersonal WHERE intervencion_id = @oid) = 1) THEN 1 ELSE 0 END, NULL);
EXEC dbo.sp_vx_intervencion_cerrar @tec, @oid, 'CERRAR', '2025-10-10 14:00', N'inversor reemplazado', N'cambio de modulo';
INSERT INTO @r VALUES (N'intervencion_cerrar: CERRADA con fecha de fin', CASE WHEN (EXISTS (SELECT 1 FROM dbo.IntervencionesMantenimiento WHERE intervencion_id = @oid AND estado = 'CERRADA' AND fecha_fin = '2025-10-10 14:00')) THEN 1 ELSE 0 END, NULL);
UPDATE dbo.Equipos SET revisar_antes_uso = 1, revisar_desde = '2025-10-11' WHERE equipo_id = @eq;
EXEC dbo.sp_vx_revision_confirmar @admin, @eq, N'revisado en banco, sin sedimento';
INSERT INTO @r VALUES (N'revision_confirmar: apaga la marca sin abrir orden', CASE WHEN (EXISTS (SELECT 1 FROM dbo.Equipos WHERE equipo_id = @eq AND revisar_antes_uso = 0) AND (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE equipo_id = @eq) = 1) THEN 1 ELSE 0 END, NULL);
EXEC dbo.sp_vx_plan_mantenimiento_guardar @admin, @equipo_id = @eq, @base = 'HORAS', @cada_horas = 1500, @vigente_desde = '2025-10-01';
EXEC dbo.sp_vx_plan_mantenimiento_guardar @admin, @equipo_id = @eq, @base = 'HORAS', @cada_horas = 2000, @vigente_desde = '2025-12-01';
INSERT INTO @r VALUES (N'plan_mantenimiento_guardar: cierra el plan anterior y abre otro', CASE WHEN ((SELECT COUNT(*) FROM dbo.PlanesMantenimiento WHERE equipo_id = @eq) = 2 AND EXISTS (SELECT 1 FROM dbo.PlanesMantenimiento WHERE equipo_id = @eq AND cada_horas = 1500 AND vigente_hasta = '2025-11-30')) THEN 1 ELSE 0 END, NULL);
ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada lote 15', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
BEGIN TRY
EXEC dbo.sp_vx_registrar_intervencion @eq, NULL, 'MECANICO', 'PREVENTIVO', '2025-10-01 08:00', '2025-10-01 12:00', @tec, N'x';
SELECT @oid = intervencion_id FROM dbo.IntervencionesMantenimiento WHERE equipo_id = @eq;
EXEC dbo.sp_vx_intervencion_cerrar @tec, @oid, 'CERRAR';
 INSERT INTO @r VALUES (N'intervencion_cerrar: orden ya cerrada (50409)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'intervencion_cerrar: orden ya cerrada (50409)', CASE WHEN @en = 50409 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion lote 16', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
BEGIN TRY
EXEC dbo.sp_vx_registrar_intervencion @eq, NULL, 'OTRO', NULL, '2025-10-01 08:00', NULL, @tec, N'x';
 INSERT INTO @r VALUES (N'registrar_intervencion: tipo de mantenimiento invalido (50400)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'registrar_intervencion: tipo de mantenimiento invalido (50400)', CASE WHEN @en = 50400 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion lote 17', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
BEGIN TRY
EXEC dbo.sp_vx_registrar_intervencion @eq, NULL, 'MECANICO', NULL, '2025-10-01 08:00', NULL, @cons, N'x';
 INSERT INTO @r VALUES (N'registrar_intervencion: rol sin permiso (50403)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'registrar_intervencion: rol sin permiso (50403)', CASE WHEN @en = 50403 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion lote 18', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
BEGIN TRY
EXEC dbo.sp_vx_revision_confirmar @admin, @eq, N'nada que revisar aqui';
 INSERT INTO @r VALUES (N'revision_confirmar: equipo sin marca (50409)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'revision_confirmar: equipo sin marca (50409)', CASE WHEN @en = 50409 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion lote 19', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
BEGIN TRY
EXEC dbo.sp_vx_registrar_intervencion @eq, NULL, 'MECANICO', 'PREVENTIVO', '2025-10-01 08:00', '2025-10-01 12:00', @tec, N'x';
SELECT @oid = intervencion_id FROM dbo.IntervencionesMantenimiento WHERE equipo_id = @eq;
EXEC dbo.sp_vx_intervencion_personal_guardar @tec, @oid, N'[{"codigo":"TEC-01","horas":500}]';
 INSERT INTO @r VALUES (N'intervencion_personal_guardar: horas fuera de rango (50400)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'intervencion_personal_guardar: horas fuera de rango (50400)', CASE WHEN @en = 50400 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion lote 20', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
BEGIN TRY
EXEC dbo.sp_vx_registrar_intervencion @eq, NULL, 'MECANICO', 'PREVENTIVO', '2025-10-01 08:00', '2025-10-01 12:00', @tec, N'x';
SELECT @oid = intervencion_id FROM dbo.IntervencionesMantenimiento WHERE equipo_id = @eq;
EXEC dbo.sp_vx_intervencion_repuestos_guardar @tec, @oid, N'[{"codigo":"NO_EXISTE","cantidad":1}]';
 INSERT INTO @r VALUES (N'intervencion_repuestos_guardar: repuesto inexistente (50400)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'intervencion_repuestos_guardar: repuesto inexistente (50400)', CASE WHEN @en = 50400 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion lote 21', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
BEGIN TRY
EXEC dbo.sp_vx_personal_guardar @admin, @codigo = 'TEC-98';
 INSERT INTO @r VALUES (N'personal_guardar: crear sin rol (50400)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'personal_guardar: crear sin rol (50400)', CASE WHEN @en = 50400 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion lote 22', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
BEGIN TRY
EXEC dbo.sp_vx_repuesto_guardar @admin, @codigo = 'TC_REP2';
 INSERT INTO @r VALUES (N'repuesto_guardar: crear sin nombre (50400)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'repuesto_guardar: crear sin nombre (50400)', CASE WHEN @en = 50400 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion lote 23', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
BEGIN TRY
EXEC dbo.sp_vx_plan_mantenimiento_guardar @admin, @equipo_id = @eq, @base = 'HORAS';
 INSERT INTO @r VALUES (N'plan_mantenimiento_guardar: sin intervalo (50400)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'plan_mantenimiento_guardar: sin intervalo (50400)', CASE WHEN @en = 50400 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion lote 24', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

-- ===== Produccion =====
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
EXEC dbo.sp_vx_capacidad_linea_formato_guardar @dir, @linea, 10, @formato = '60x60', @vigente_desde = '2025-09-01';
EXEC dbo.sp_vx_capacidad_linea_formato_guardar @dir, @linea, 12, @formato = '60x60', @vigente_desde = '2025-10-01';
INSERT INTO @r VALUES (N'capacidad_guardar: cierra la anterior y abre la nueva', CASE WHEN ((SELECT COUNT(*) FROM dbo.CapacidadLineaFormato WHERE linea_id = @linea) = 2 AND EXISTS (SELECT 1 FROM dbo.CapacidadLineaFormato WHERE linea_id = @linea AND piezas_min = 10 AND vigente_hasta = '2025-09-30') AND EXISTS (SELECT 1 FROM dbo.CapacidadLineaFormato WHERE linea_id = @linea AND piezas_min = 12 AND vigente_hasta IS NULL)) THEN 1 ELSE 0 END, NULL);
ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada lote 25', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
BEGIN TRY
EXEC dbo.sp_vx_capacidad_linea_formato_guardar @dir, @linea, 0, @formato = '60x60';
 INSERT INTO @r VALUES (N'capacidad_guardar: piezas por minuto en cero (50400)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'capacidad_guardar: piezas por minuto en cero (50400)', CASE WHEN @en = 50400 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion lote 26', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
DECLARE @f NVARCHAR(MAX) = N'[{"fila":1,"producto":"Diamante","formato":"60x60","linea":"1","inicio":"02/10/2025 06:00","fin":"03/10/2025 18:00","m2":"1.000,5"},
 {"fila":2,"producto":"Diamante","formato":"60x60","linea":"L99","inicio":"04/10/2025 06:00","fin":"05/10/2025 18:00","m2":"10"}]';
SET @f = REPLACE(REPLACE(@f, '"linea":"1"', '"linea":"' + CAST(@lineanum AS VARCHAR(3)) + '"'), '"linea":"L1"', '"linea":"L' + CAST(@lineanum AS VARCHAR(3)) + '"');
EXEC dbo.sp_vx_produccion_programa_cargar @admin, @f, 0, NULL, @planta, NULL, NULL, NULL, NULL, NULL, '2025-10-01';
INSERT INTO @r VALUES (N'programa_cargar: la vista previa no graba', CASE WHEN ((SELECT COUNT(*) FROM dbo.ProduccionLotes WHERE codigo LIKE '%-2510-%') = 0 AND (SELECT COUNT(*) FROM dbo.ProgramasMensuales WHERE mes = '2025-10-01') = 0) THEN 1 ELSE 0 END, NULL);
ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada lote 27', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
DECLARE @filas NVARCHAR(MAX) = N'[{"fila":1,"producto":"Diamante","formato":"60x60","linea":"1","inicio":"02/10/2025 06:00","fin":"03/10/2025 18:00","m2":"1.000,5"},
 {"fila":2,"producto":"Diamante","formato":"60x60","linea":"L1","inicio":"04/10/2025 06:00","fin":"05/10/2025 18:00","m2":"2000"},
 {"fila":3,"producto":"Roto","formato":"60x60","linea":"L99","inicio":"04/10/2025 06:00","fin":"05/10/2025 18:00","m2":"10"}]';
SET @filas = REPLACE(REPLACE(@filas, '"linea":"1"', '"linea":"' + CAST(@lineanum AS VARCHAR(3)) + '"'), '"linea":"L1"', '"linea":"L' + CAST(@lineanum AS VARCHAR(3)) + '"');
EXEC dbo.sp_vx_produccion_programa_cargar @admin, @filas, 1, NULL, @planta, '2025-10-01', '2025-09-25', 3, 8, 85.5, '2025-10-01 00:00';
SELECT @loteA = lote_id FROM dbo.ProduccionLotes WHERE codigo = 'L' + CAST(@lineanum AS VARCHAR(3)) + '-2510-01';
SELECT @loteB = lote_id FROM dbo.ProduccionLotes WHERE codigo = 'L' + CAST(@lineanum AS VARCHAR(3)) + '-2510-02';
INSERT INTO @r VALUES (N'programa_cargar: crea el programa CONFIRMADO con huella y variables', CASE WHEN (EXISTS (SELECT 1 FROM dbo.ProgramasMensuales WHERE planta_id = @planta AND mes = '2025-10-01' AND estado = 'CONFIRMADO' AND archivo_hash IS NOT NULL AND filas = 2 AND turnos_dia = 3 AND horas_turno = 8 AND rendimiento_pct = 85.5 AND fecha_lanzamiento = '2025-09-25')) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'programa_cargar: codigos L{linea}-2510-01 y -02 y rechaza la linea inexistente', CASE WHEN (@loteA IS NOT NULL AND @loteB IS NOT NULL AND (SELECT COUNT(*) FROM dbo.ProduccionLotes WHERE codigo LIKE '%-2510-%') = 2) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'programa_cargar: necesidad, stock, esperados, duracion y fin_tentativo', CASE WHEN (EXISTS (SELECT 1 FROM dbo.ProduccionLotes WHERE lote_id = @loteA AND m2_necesidad = 1000.5 AND m2_stock = 0 AND m2_esperados = 1100.55 AND duracion_estimada_h IS NOT NULL AND fin_tentativo IS NOT NULL AND linea_id = @linea AND programa_id IS NOT NULL AND estado = 'PROGRAMADO')) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'programa_cargar: hora de Colombia a UTC (06:00 -> 11:00)', CASE WHEN (EXISTS (SELECT 1 FROM dbo.ProduccionLotes WHERE lote_id = @loteA AND inicio_prog = '2025-10-02 11:00')) THEN 1 ELSE 0 END, NULL);
ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada lote 28', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
DECLARE @filas NVARCHAR(MAX) = N'[{"fila":1,"producto":"Diamante","formato":"60x60","linea":"1","inicio":"02/10/2025 06:00","fin":"03/10/2025 18:00","m2":"1.000,5"},
 {"fila":2,"producto":"Diamante","formato":"60x60","linea":"L1","inicio":"04/10/2025 06:00","fin":"05/10/2025 18:00","m2":"2000"},
 {"fila":3,"producto":"Roto","formato":"60x60","linea":"L99","inicio":"04/10/2025 06:00","fin":"05/10/2025 18:00","m2":"10"}]';
SET @filas = REPLACE(REPLACE(@filas, '"linea":"1"', '"linea":"' + CAST(@lineanum AS VARCHAR(3)) + '"'), '"linea":"L1"', '"linea":"L' + CAST(@lineanum AS VARCHAR(3)) + '"');
EXEC dbo.sp_vx_produccion_programa_cargar @admin, @filas, 1, NULL, @planta, '2025-10-01', '2025-09-25', 3, 8, 85.5, '2025-10-01 00:00';
SELECT @loteA = lote_id FROM dbo.ProduccionLotes WHERE codigo = 'L' + CAST(@lineanum AS VARCHAR(3)) + '-2510-01';
SELECT @loteB = lote_id FROM dbo.ProduccionLotes WHERE codigo = 'L' + CAST(@lineanum AS VARCHAR(3)) + '-2510-02';
BEGIN TRY
EXEC dbo.sp_vx_produccion_programa_cargar @admin, N'[{"fila":9,"producto":"Otro","formato":"60x60","linea":"1","inicio":"10/10/2025 06:00","fin":"11/10/2025 06:00","m2":"100"}]', 1, NULL, @planta, '2025-10-01';
 INSERT INTO @r VALUES (N'programa_cargar: sin nueva carga para un mes confirmado (50409)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'programa_cargar: sin nueva carga para un mes confirmado (50409)', CASE WHEN @en = 50409 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion lote 29', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
BEGIN TRY
EXEC dbo.sp_vx_produccion_programa_cargar @cons, N'[]', 0;
 INSERT INTO @r VALUES (N'programa_cargar: rol sin permiso (50403)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'programa_cargar: rol sin permiso (50403)', CASE WHEN @en = 50403 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion lote 30', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
DECLARE @filas NVARCHAR(MAX) = N'[{"fila":1,"producto":"Diamante","formato":"60x60","linea":"1","inicio":"02/10/2025 06:00","fin":"03/10/2025 18:00","m2":"1.000,5"},
 {"fila":2,"producto":"Diamante","formato":"60x60","linea":"L1","inicio":"04/10/2025 06:00","fin":"05/10/2025 18:00","m2":"2000"},
 {"fila":3,"producto":"Roto","formato":"60x60","linea":"L99","inicio":"04/10/2025 06:00","fin":"05/10/2025 18:00","m2":"10"}]';
SET @filas = REPLACE(REPLACE(@filas, '"linea":"1"', '"linea":"' + CAST(@lineanum AS VARCHAR(3)) + '"'), '"linea":"L1"', '"linea":"L' + CAST(@lineanum AS VARCHAR(3)) + '"');
EXEC dbo.sp_vx_produccion_programa_cargar @admin, @filas, 1, NULL, @planta, '2025-10-01', '2025-09-25', 3, 8, 85.5, '2025-10-01 00:00';
SELECT @loteA = lote_id FROM dbo.ProduccionLotes WHERE codigo = 'L' + CAST(@lineanum AS VARCHAR(3)) + '-2510-01';
SELECT @loteB = lote_id FROM dbo.ProduccionLotes WHERE codigo = 'L' + CAST(@lineanum AS VARCHAR(3)) + '-2510-02';
INSERT INTO dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, energia_wh)
VALUES ('2025-10-02 11:30', @toman, @invn, @eqn, 300, 1, 5, 1, 0, 0, 1, 1, 1000), ('2025-10-02 12:00', @toman, @invn, @eqn, 300, 0, 5, 1, 0, 0, 1, 1, 1000),
       ('2025-10-02 14:30', @toman, @invn, @eqn, 300, 0, 5, 1, 0, 0, 1, 1, 1000);
EXEC dbo.sp_vx_produccion_lote_accion @admin, @loteA, 'INICIAR', N'inicio de la produccion', NULL, NULL, NULL, NULL, NULL, '2025-10-02 11:00';
EXEC dbo.sp_vx_produccion_lote_accion @admin, @loteA, 'DETENER', N'pausa por cambio de esmalte', NULL, 100, 20, 5, 7, '2025-10-02 13:00';
EXEC dbo.sp_vx_produccion_lote_accion @admin, @loteA, 'REANUDAR', N'se reanuda la produccion', NULL, NULL, NULL, NULL, NULL, '2025-10-02 14:00';
EXEC dbo.sp_vx_produccion_lote_accion @admin, @loteA, 'FINALIZAR', N'fin de la produccion', NULL, 200, 30, 10, 15, '2025-10-02 16:00';
INSERT INTO @r VALUES (N'lote_accion: ciclo completo con 2 tramos y m2 con tercera', CASE WHEN ((SELECT estado FROM dbo.ProduccionLotes WHERE lote_id = @loteA) = 'TERMINADO' AND (SELECT COUNT(*) FROM dbo.ProduccionTramos WHERE lote_id = @loteA) = 2 AND (SELECT SUM(m2_tercera) FROM dbo.ProduccionTramoM2 q JOIN dbo.ProduccionTramos t ON t.tramo_id = q.tramo_id WHERE t.lote_id = @loteA) = 22) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'lote_accion: el tramo conserva la copia de la linea', CASE WHEN ((SELECT COUNT(*) FROM dbo.ProduccionTramos WHERE lote_id = @loteA AND linea = @lineanum) = 2) THEN 1 ELSE 0 END, NULL);
EXEC dbo.sp_vx_produccion_horas_confirmar '2025-10-03';
INSERT INTO @r VALUES (N'horas_confirmar: sella los 2 tramos con hash', CASE WHEN ((SELECT COUNT(*) FROM dbo.ProduccionTramos WHERE lote_id = @loteA AND sellado_en IS NOT NULL AND hash IS NOT NULL AND inicio_real IS NOT NULL AND fin_real IS NOT NULL) = 2) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'horas_confirmar: kWh por tramo desde la tabla ancha (2 y 1)', CASE WHEN ((SELECT kwh FROM dbo.ProduccionTramos WHERE lote_id = @loteA AND numero = 1) = 2.000 AND (SELECT kwh FROM dbo.ProduccionTramos WHERE lote_id = @loteA AND numero = 2) = 1.000) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'horas_confirmar: la foto por caja guarda kwh y seg_marcha', CASE WHEN (EXISTS (SELECT 1 FROM dbo.ProduccionTramoCajas c JOIN dbo.ProduccionTramos t ON t.tramo_id = c.tramo_id WHERE t.lote_id = @loteA AND t.numero = 1 AND c.kwh = 2.000 AND c.seg_marcha = 600 AND c.equipo_id = @eq)) THEN 1 ELSE 0 END, NULL);
EXEC dbo.sp_vx_produccion_lote_detalle @loteA;
EXEC dbo.sp_vx_produccion_lotes_listar @lineanum, NULL;
EXEC dbo.sp_vx_produccion_lote_cerrar @admin, @loteA, 280, 40, 10, 20, N'cierre de prueba', @instante = '2025-10-03 08:00';
INSERT INTO @r VALUES (N'lote_cerrar: version 1 con kWh y CEROS usados', CASE WHEN (EXISTS (SELECT 1 FROM dbo.ProduccionLoteCierre WHERE lote_id = @loteA AND version = 1 AND kwh_ceros = 3.000 AND ceros_usados = 1 AND m2_censado_tercera = 20 AND m2_digitado_primera = 300 AND m2_digitado_tercera = 22)) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'lote_cerrar: vw_EnergiaProductoLinea suma el lote', CASE WHEN (EXISTS (SELECT 1 FROM dbo.vw_EnergiaProductoLinea WHERE linea_id = @linea AND lotes = 1 AND kwh = 3.000 AND mes = '2025-10-01')) THEN 1 ELSE 0 END, NULL);
EXEC dbo.sp_vx_produccion_lote_cerrar @admin, @loteA, 285, 40, 10, 20, N'recuento', N'se recontaron las tarimas';
INSERT INTO @r VALUES (N'lote_cerrar: la correccion es la version 2 con motivo', CASE WHEN (EXISTS (SELECT 1 FROM dbo.ProduccionLoteCierre WHERE lote_id = @loteA AND version = 2 AND m2_censado_primera = 285 AND corrige_motivo IS NOT NULL)) THEN 1 ELSE 0 END, NULL);
ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada lote 31', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
DECLARE @filas NVARCHAR(MAX) = N'[{"fila":1,"producto":"Diamante","formato":"60x60","linea":"1","inicio":"02/10/2025 06:00","fin":"03/10/2025 18:00","m2":"1.000,5"},
 {"fila":2,"producto":"Diamante","formato":"60x60","linea":"L1","inicio":"04/10/2025 06:00","fin":"05/10/2025 18:00","m2":"2000"},
 {"fila":3,"producto":"Roto","formato":"60x60","linea":"L99","inicio":"04/10/2025 06:00","fin":"05/10/2025 18:00","m2":"10"}]';
SET @filas = REPLACE(REPLACE(@filas, '"linea":"1"', '"linea":"' + CAST(@lineanum AS VARCHAR(3)) + '"'), '"linea":"L1"', '"linea":"L' + CAST(@lineanum AS VARCHAR(3)) + '"');
EXEC dbo.sp_vx_produccion_programa_cargar @admin, @filas, 1, NULL, @planta, '2025-10-01', '2025-09-25', 3, 8, 85.5, '2025-10-01 00:00';
SELECT @loteA = lote_id FROM dbo.ProduccionLotes WHERE codigo = 'L' + CAST(@lineanum AS VARCHAR(3)) + '-2510-01';
SELECT @loteB = lote_id FROM dbo.ProduccionLotes WHERE codigo = 'L' + CAST(@lineanum AS VARCHAR(3)) + '-2510-02';
BEGIN TRY
EXEC dbo.sp_vx_produccion_lote_cerrar @admin, @loteB, 1, 1, 1;
 INSERT INTO @r VALUES (N'lote_cerrar: solo un lote TERMINADO (50409)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'lote_cerrar: solo un lote TERMINADO (50409)', CASE WHEN @en = 50409 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion lote 32', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
DECLARE @filas NVARCHAR(MAX) = N'[{"fila":1,"producto":"Diamante","formato":"60x60","linea":"1","inicio":"02/10/2025 06:00","fin":"03/10/2025 18:00","m2":"1.000,5"},
 {"fila":2,"producto":"Diamante","formato":"60x60","linea":"L1","inicio":"04/10/2025 06:00","fin":"05/10/2025 18:00","m2":"2000"},
 {"fila":3,"producto":"Roto","formato":"60x60","linea":"L99","inicio":"04/10/2025 06:00","fin":"05/10/2025 18:00","m2":"10"}]';
SET @filas = REPLACE(REPLACE(@filas, '"linea":"1"', '"linea":"' + CAST(@lineanum AS VARCHAR(3)) + '"'), '"linea":"L1"', '"linea":"L' + CAST(@lineanum AS VARCHAR(3)) + '"');
EXEC dbo.sp_vx_produccion_programa_cargar @admin, @filas, 1, NULL, @planta, '2025-10-01', '2025-09-25', 3, 8, 85.5, '2025-10-01 00:00';
SELECT @loteA = lote_id FROM dbo.ProduccionLotes WHERE codigo = 'L' + CAST(@lineanum AS VARCHAR(3)) + '-2510-01';
SELECT @loteB = lote_id FROM dbo.ProduccionLotes WHERE codigo = 'L' + CAST(@lineanum AS VARCHAR(3)) + '-2510-02';
BEGIN TRY
INSERT INTO dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, energia_wh)
VALUES ('2025-10-02 11:30', @toman, @invn, @eqn, 300, 1, 5, 1, 0, 0, 1, 1, 1000), ('2025-10-02 12:00', @toman, @invn, @eqn, 300, 0, 5, 1, 0, 0, 1, 1, 1000),
       ('2025-10-02 14:30', @toman, @invn, @eqn, 300, 0, 5, 1, 0, 0, 1, 1, 1000);
EXEC dbo.sp_vx_produccion_lote_accion @admin, @loteA, 'INICIAR', N'inicio de la produccion', NULL, NULL, NULL, NULL, NULL, '2025-10-02 11:00';
EXEC dbo.sp_vx_produccion_lote_accion @admin, @loteA, 'FINALIZAR', N'fin de la produccion', NULL, NULL, NULL, NULL, NULL, '2025-10-02 16:00';
EXEC dbo.sp_vx_produccion_lote_cerrar @admin, @loteA, 1, 1, 1;
 INSERT INTO @r VALUES (N'lote_cerrar: tramos sin sellar (50409)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'lote_cerrar: tramos sin sellar (50409)', CASE WHEN @en = 50409 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion lote 33', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
DECLARE @filas NVARCHAR(MAX) = N'[{"fila":1,"producto":"Diamante","formato":"60x60","linea":"1","inicio":"02/10/2025 06:00","fin":"03/10/2025 18:00","m2":"1.000,5"},
 {"fila":2,"producto":"Diamante","formato":"60x60","linea":"L1","inicio":"04/10/2025 06:00","fin":"05/10/2025 18:00","m2":"2000"},
 {"fila":3,"producto":"Roto","formato":"60x60","linea":"L99","inicio":"04/10/2025 06:00","fin":"05/10/2025 18:00","m2":"10"}]';
SET @filas = REPLACE(REPLACE(@filas, '"linea":"1"', '"linea":"' + CAST(@lineanum AS VARCHAR(3)) + '"'), '"linea":"L1"', '"linea":"L' + CAST(@lineanum AS VARCHAR(3)) + '"');
EXEC dbo.sp_vx_produccion_programa_cargar @admin, @filas, 1, NULL, @planta, '2025-10-01', '2025-09-25', 3, 8, 85.5, '2025-10-01 00:00';
SELECT @loteA = lote_id FROM dbo.ProduccionLotes WHERE codigo = 'L' + CAST(@lineanum AS VARCHAR(3)) + '-2510-01';
SELECT @loteB = lote_id FROM dbo.ProduccionLotes WHERE codigo = 'L' + CAST(@lineanum AS VARCHAR(3)) + '-2510-02';
BEGIN TRY
EXEC dbo.sp_vx_produccion_lote_accion @admin, @loteA, 'INICIAR', N'inicio de la produccion', NULL, NULL, NULL, NULL, NULL, '2025-10-02 11:00';
EXEC dbo.sp_vx_produccion_lote_accion @admin, @loteB, 'INICIAR', N'inicio de la produccion', NULL, NULL, NULL, NULL, NULL, '2025-10-02 11:05';
 INSERT INTO @r VALUES (N'lote_accion: un solo lote EN_PROCESO por linea (50409)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'lote_accion: un solo lote EN_PROCESO por linea (50409)', CASE WHEN @en = 50409 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion lote 34', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
DECLARE @filas NVARCHAR(MAX) = N'[{"fila":1,"producto":"Diamante","formato":"60x60","linea":"1","inicio":"02/10/2025 06:00","fin":"03/10/2025 18:00","m2":"1.000,5"},
 {"fila":2,"producto":"Diamante","formato":"60x60","linea":"L1","inicio":"04/10/2025 06:00","fin":"05/10/2025 18:00","m2":"2000"},
 {"fila":3,"producto":"Roto","formato":"60x60","linea":"L99","inicio":"04/10/2025 06:00","fin":"05/10/2025 18:00","m2":"10"}]';
SET @filas = REPLACE(REPLACE(@filas, '"linea":"1"', '"linea":"' + CAST(@lineanum AS VARCHAR(3)) + '"'), '"linea":"L1"', '"linea":"L' + CAST(@lineanum AS VARCHAR(3)) + '"');
EXEC dbo.sp_vx_produccion_programa_cargar @admin, @filas, 1, NULL, @planta, '2025-10-01', '2025-09-25', 3, 8, 85.5, '2025-10-01 00:00';
SELECT @loteA = lote_id FROM dbo.ProduccionLotes WHERE codigo = 'L' + CAST(@lineanum AS VARCHAR(3)) + '-2510-01';
SELECT @loteB = lote_id FROM dbo.ProduccionLotes WHERE codigo = 'L' + CAST(@lineanum AS VARCHAR(3)) + '-2510-02';
BEGIN TRY
EXEC dbo.sp_vx_produccion_lote_accion @admin, @loteA, 'INICIAR', N'corta';
 INSERT INTO @r VALUES (N'lote_accion: nota demasiado corta (50400)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'lote_accion: nota demasiado corta (50400)', CASE WHEN @en = 50400 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion lote 35', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
DECLARE @filas NVARCHAR(MAX) = N'[{"fila":1,"producto":"Diamante","formato":"60x60","linea":"1","inicio":"02/10/2025 06:00","fin":"03/10/2025 18:00","m2":"1.000,5"},
 {"fila":2,"producto":"Diamante","formato":"60x60","linea":"L1","inicio":"04/10/2025 06:00","fin":"05/10/2025 18:00","m2":"2000"},
 {"fila":3,"producto":"Roto","formato":"60x60","linea":"L99","inicio":"04/10/2025 06:00","fin":"05/10/2025 18:00","m2":"10"}]';
SET @filas = REPLACE(REPLACE(@filas, '"linea":"1"', '"linea":"' + CAST(@lineanum AS VARCHAR(3)) + '"'), '"linea":"L1"', '"linea":"L' + CAST(@lineanum AS VARCHAR(3)) + '"');
EXEC dbo.sp_vx_produccion_programa_cargar @admin, @filas, 1, NULL, @planta, '2025-10-01', '2025-09-25', 3, 8, 85.5, '2025-10-01 00:00';
SELECT @loteA = lote_id FROM dbo.ProduccionLotes WHERE codigo = 'L' + CAST(@lineanum AS VARCHAR(3)) + '-2510-01';
SELECT @loteB = lote_id FROM dbo.ProduccionLotes WHERE codigo = 'L' + CAST(@lineanum AS VARCHAR(3)) + '-2510-02';
EXEC dbo.sp_vx_produccion_lote_accion @admin, @loteB, 'INICIAR', N'inicio de la produccion', NULL, NULL, NULL, NULL, NULL, '2025-10-04 11:00';
EXEC dbo.sp_vx_produccion_lote_accion @admin, @loteB, 'DETENER', N'pausa sin m2 por ahora', NULL, NULL, NULL, NULL, NULL, '2025-10-04 13:00';
SELECT @tramo = tramo_id FROM dbo.ProduccionTramos WHERE lote_id = @loteB;
EXEC dbo.sp_vx_produccion_m2_guardar @dir, @tramo, 50, 10, 5, N'm2 digitados despues', NULL, 7;
INSERT INTO @r VALUES (N'm2_guardar: guarda primera, segunda, rotura y tercera', CASE WHEN (EXISTS (SELECT 1 FROM dbo.ProduccionTramoM2 WHERE tramo_id = @tramo AND m2_primera = 50 AND m2_segunda = 10 AND m2_rotura = 5 AND m2_tercera = 7)) THEN 1 ELSE 0 END, NULL);
ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada lote 36', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
DECLARE @filas NVARCHAR(MAX) = N'[{"fila":1,"producto":"Diamante","formato":"60x60","linea":"1","inicio":"02/10/2025 06:00","fin":"03/10/2025 18:00","m2":"1.000,5"},
 {"fila":2,"producto":"Diamante","formato":"60x60","linea":"L1","inicio":"04/10/2025 06:00","fin":"05/10/2025 18:00","m2":"2000"},
 {"fila":3,"producto":"Roto","formato":"60x60","linea":"L99","inicio":"04/10/2025 06:00","fin":"05/10/2025 18:00","m2":"10"}]';
SET @filas = REPLACE(REPLACE(@filas, '"linea":"1"', '"linea":"' + CAST(@lineanum AS VARCHAR(3)) + '"'), '"linea":"L1"', '"linea":"L' + CAST(@lineanum AS VARCHAR(3)) + '"');
EXEC dbo.sp_vx_produccion_programa_cargar @admin, @filas, 1, NULL, @planta, '2025-10-01', '2025-09-25', 3, 8, 85.5, '2025-10-01 00:00';
SELECT @loteA = lote_id FROM dbo.ProduccionLotes WHERE codigo = 'L' + CAST(@lineanum AS VARCHAR(3)) + '-2510-01';
SELECT @loteB = lote_id FROM dbo.ProduccionLotes WHERE codigo = 'L' + CAST(@lineanum AS VARCHAR(3)) + '-2510-02';
BEGIN TRY
EXEC dbo.sp_vx_produccion_lote_accion @admin, @loteB, 'INICIAR', N'inicio de la produccion', NULL, NULL, NULL, NULL, NULL, '2025-10-04 11:00';
SELECT @tramo = tramo_id FROM dbo.ProduccionTramos WHERE lote_id = @loteB;
EXEC dbo.sp_vx_produccion_m2_guardar @dir, @tramo, 50, 10, 5, N'tramo todavia abierto';
 INSERT INTO @r VALUES (N'm2_guardar: tramo abierto (50409)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'm2_guardar: tramo abierto (50409)', CASE WHEN @en = 50409 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion lote 37', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
DECLARE @filas NVARCHAR(MAX) = N'[{"fila":1,"producto":"Diamante","formato":"60x60","linea":"1","inicio":"02/10/2025 06:00","fin":"03/10/2025 18:00","m2":"1.000,5"},
 {"fila":2,"producto":"Diamante","formato":"60x60","linea":"L1","inicio":"04/10/2025 06:00","fin":"05/10/2025 18:00","m2":"2000"},
 {"fila":3,"producto":"Roto","formato":"60x60","linea":"L99","inicio":"04/10/2025 06:00","fin":"05/10/2025 18:00","m2":"10"}]';
SET @filas = REPLACE(REPLACE(@filas, '"linea":"1"', '"linea":"' + CAST(@lineanum AS VARCHAR(3)) + '"'), '"linea":"L1"', '"linea":"L' + CAST(@lineanum AS VARCHAR(3)) + '"');
EXEC dbo.sp_vx_produccion_programa_cargar @admin, @filas, 1, NULL, @planta, '2025-10-01', '2025-09-25', 3, 8, 85.5, '2025-10-01 00:00';
SELECT @loteA = lote_id FROM dbo.ProduccionLotes WHERE codigo = 'L' + CAST(@lineanum AS VARCHAR(3)) + '-2510-01';
SELECT @loteB = lote_id FROM dbo.ProduccionLotes WHERE codigo = 'L' + CAST(@lineanum AS VARCHAR(3)) + '-2510-02';
SELECT @x = programa_id FROM dbo.ProduccionLotes WHERE lote_id = @loteB;
DECLARE @cam NVARCHAR(MAX) = N'[{"lote_id":' + CAST(@loteB AS NVARCHAR(10)) + N',"m2_stock":150,"formato":"45x90","umbral_pct":5}]';
EXEC dbo.sp_vx_programa_modificar @dir, @x, N'cambia el stock y el formato', @cam, NULL, NULL, 2, NULL, 90;
INSERT INTO @r VALUES (N'programa_modificar: aplica el cambio al lote (stock, umbral, formato)', CASE WHEN (EXISTS (SELECT 1 FROM dbo.ProduccionLotes l JOIN dbo.ProduccionFormatos f ON f.formato_id = l.formato_id WHERE l.lote_id = @loteB AND l.m2_stock = 150 AND l.umbral_pct = 5 AND f.ancho_cm = 45 AND f.largo_cm = 90)) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'programa_modificar: deja la bitacora con hash (lote y programa)', CASE WHEN ((SELECT COUNT(*) FROM dbo.ProgramaMensualHistorial WHERE programa_id = @x) = 2 AND NOT EXISTS (SELECT 1 FROM dbo.ProgramaMensualHistorial WHERE programa_id = @x AND LEN(hash_sha256) <> 64)) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'programa_modificar: apaga el contexto de sesion', CASE WHEN (ISNULL(CAST(SESSION_CONTEXT(N'vx_programa_modificar') AS INT), 0) = 0) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'programa_modificar: cambia las variables del programa', CASE WHEN (EXISTS (SELECT 1 FROM dbo.ProgramasMensuales WHERE programa_id = @x AND turnos_dia = 2 AND rendimiento_pct = 90)) THEN 1 ELSE 0 END, NULL);
ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada lote 38', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
DECLARE @filas NVARCHAR(MAX) = N'[{"fila":1,"producto":"Diamante","formato":"60x60","linea":"1","inicio":"02/10/2025 06:00","fin":"03/10/2025 18:00","m2":"1.000,5"},
 {"fila":2,"producto":"Diamante","formato":"60x60","linea":"L1","inicio":"04/10/2025 06:00","fin":"05/10/2025 18:00","m2":"2000"},
 {"fila":3,"producto":"Roto","formato":"60x60","linea":"L99","inicio":"04/10/2025 06:00","fin":"05/10/2025 18:00","m2":"10"}]';
SET @filas = REPLACE(REPLACE(@filas, '"linea":"1"', '"linea":"' + CAST(@lineanum AS VARCHAR(3)) + '"'), '"linea":"L1"', '"linea":"L' + CAST(@lineanum AS VARCHAR(3)) + '"');
EXEC dbo.sp_vx_produccion_programa_cargar @admin, @filas, 1, NULL, @planta, '2025-10-01', '2025-09-25', 3, 8, 85.5, '2025-10-01 00:00';
SELECT @loteA = lote_id FROM dbo.ProduccionLotes WHERE codigo = 'L' + CAST(@lineanum AS VARCHAR(3)) + '-2510-01';
SELECT @loteB = lote_id FROM dbo.ProduccionLotes WHERE codigo = 'L' + CAST(@lineanum AS VARCHAR(3)) + '-2510-02';
BEGIN TRY
SELECT @x = programa_id FROM dbo.ProduccionLotes WHERE lote_id = @loteB;
EXEC dbo.sp_vx_programa_modificar @dir, @x, N'corto', N'[{"lote_id":1,"m2_stock":1}]';
 INSERT INTO @r VALUES (N'programa_modificar: motivo corto (50400)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'programa_modificar: motivo corto (50400)', CASE WHEN @en = 50400 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion lote 39', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
DECLARE @filas NVARCHAR(MAX) = N'[{"fila":1,"producto":"Diamante","formato":"60x60","linea":"1","inicio":"02/10/2025 06:00","fin":"03/10/2025 18:00","m2":"1.000,5"},
 {"fila":2,"producto":"Diamante","formato":"60x60","linea":"L1","inicio":"04/10/2025 06:00","fin":"05/10/2025 18:00","m2":"2000"},
 {"fila":3,"producto":"Roto","formato":"60x60","linea":"L99","inicio":"04/10/2025 06:00","fin":"05/10/2025 18:00","m2":"10"}]';
SET @filas = REPLACE(REPLACE(@filas, '"linea":"1"', '"linea":"' + CAST(@lineanum AS VARCHAR(3)) + '"'), '"linea":"L1"', '"linea":"L' + CAST(@lineanum AS VARCHAR(3)) + '"');
EXEC dbo.sp_vx_produccion_programa_cargar @admin, @filas, 1, NULL, @planta, '2025-10-01', '2025-09-25', 3, 8, 85.5, '2025-10-01 00:00';
SELECT @loteA = lote_id FROM dbo.ProduccionLotes WHERE codigo = 'L' + CAST(@lineanum AS VARCHAR(3)) + '-2510-01';
SELECT @loteB = lote_id FROM dbo.ProduccionLotes WHERE codigo = 'L' + CAST(@lineanum AS VARCHAR(3)) + '-2510-02';
BEGIN TRY
UPDATE dbo.ProduccionLotes SET m2_stock = 99 WHERE lote_id = @loteB;
 INSERT INTO @r VALUES (N'trigger: el programa confirmado no se edita sin el procedimiento (50400)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'trigger: el programa confirmado no se edita sin el procedimiento (50400)', CASE WHEN @en = 50400 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion lote 40', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
DECLARE @t TABLE (clave VARCHAR(80), valor NVARCHAR(1000), descripcion NVARCHAR(500), actualizado_en DATETIME2, actualizado_por NVARCHAR(100));
INSERT INTO @t EXEC dbo.sp_vx_produccion_config_leer;
INSERT INTO @r VALUES (N'config_leer: 4 claves', CASE WHEN ((SELECT COUNT(*) FROM @t) = 4) THEN 1 ELSE 0 END, NULL);
EXEC dbo.sp_vx_produccion_config_cambiar @admin, 'PROD_HUECO_MAX_MIN', N'20';
INSERT INTO @r VALUES (N'config_cambiar: fn_vx_parametro ve el valor nuevo', CASE WHEN (dbo.fn_vx_parametro('PROD_HUECO_MAX_MIN', 'GLOBAL', NULL, NULL) = N'20' AND (SELECT valor FROM dbo.ConfiguracionSistema WHERE clave = 'PROD_HUECO_MAX_MIN') = N'20') THEN 1 ELSE 0 END, NULL);
ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada lote 41', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
BEGIN TRY
EXEC dbo.sp_vx_produccion_config_cambiar @admin, 'PROD_HUECO_MAX_MIN', N'9999';
 INSERT INTO @r VALUES (N'config_cambiar: fuera de rango (50400)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'config_cambiar: fuera de rango (50400)', CASE WHEN @en = 50400 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion lote 42', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
BEGIN TRY
EXEC dbo.sp_vx_produccion_lote_detalle 0;
 INSERT INTO @r VALUES (N'lote_detalle: lote inexistente (50404)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'lote_detalle: lote inexistente (50404)', CASE WHEN @en = 50404 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion lote 43', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER, @invn SMALLINT, @caja UNIQUEIDENTIFIER;
DECLARE @en INT, @em NVARCHAR(500), @x INT, @loteA INT, @loteB INT, @tramo INT, @oid UNIQUEIDENTIFIER, @pid BIGINT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta';
SELECT @inv = g, @invn = n FROM #ids WHERE k = 'inv'; SELECT @caja = g FROM #ids WHERE k = 'caja';
BEGIN TRY
EXEC dbo.sp_vx_cambio_estado_clasificar @admin, '00000000-0000-0000-0000-000000000000', 'OTRO';
 INSERT INTO @r VALUES (N'cambio_estado_clasificar: aviso inexistente (50404)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'cambio_estado_clasificar: aviso inexistente (50404)', CASE WHEN @en = 50404 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion lote 44', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO


DECLARE @ok INT = (SELECT COUNT(*) FROM #t WHERE ok = 1), @mal INT = (SELECT COUNT(*) FROM #t WHERE ok = 0);
SELECT CASE WHEN ok = 1 THEN 'OK' ELSE 'FALLO' END AS resultado, nombre, detalle FROM #t WHERE ok = 0 ORDER BY id;
SELECT @ok AS ok, @mal AS fallos;
IF @mal > 0 THROW 51000, N'Hay pruebas que fallaron.', 1;
GO
