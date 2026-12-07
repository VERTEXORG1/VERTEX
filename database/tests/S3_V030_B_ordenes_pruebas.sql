SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- S3_V030_B_ordenes_pruebas.sql
-- Pruebas de las ordenes de mantenimiento de SAP (F07 / S3, V030, decisiones 107-109) y sus procedimientos:
-- sp_vx_ordenes_cargar, sp_vx_orden_clasificar, sp_vx_ordenes_confirmar y sp_vx_ordenes_pendientes.
-- Ejecutar SOLO en VERTEX_PRUEBA, con el ayudante de la sesion (vx_run.sh).
-- Cada caso crea sus datos (usuarios, lugar, CERO) dentro de BEGIN TRAN ... ROLLBACK: no deja nada. Los casos de
-- error van en su propio lote porque los procedimientos usan XACT_ABORT (el error deshace la transaccion de la prueba).
-- Resultado al final: lineas FALLO (si hay) y un conteo; termina con error 51000 si algo falla.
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

-- Fixture: usuarios (admin, director de mantenimiento, tecnico electrico, tecnico mecanico, tecnico sin especialidad),
-- planta, un lugar (TC-LUG-1) y un CERO (TC-CERO-1)
CREATE OR ALTER PROCEDURE #fx
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @pl UNIQUEIDENTIFIER = (SELECT TOP (1) planta_id FROM dbo.Plantas ORDER BY planta_num);
    DECLARE @ln UNIQUEIDENTIFIER = (SELECT TOP (1) linea_id FROM dbo.Lineas WHERE planta_id = @pl ORDER BY numero);
    DECLARE @ar UNIQUEIDENTIFIER = (SELECT area_id FROM dbo.Lineas WHERE linea_id = @ln);
    DECLARE @te UNIQUEIDENTIFIER = (SELECT tipo_equipo_id FROM dbo.TiposEquipo WHERE codigo = 'CERO');
    DECLARE @pe UNIQUEIDENTIFIER = (SELECT perfil_id FROM dbo.PerfilesEquipo WHERE codigo = 'CERO_SIMPLE');
    DECLARE @u UNIQUEIDENTIFIER;
    DECLARE @roles TABLE (k VARCHAR(10) COLLATE DATABASE_DEFAULT, rol VARCHAR(30) COLLATE DATABASE_DEFAULT);
    INSERT INTO @roles VALUES ('admin', 'ADMINISTRADOR'), ('ing', 'ING_MANTENIMIENTO'), ('tece', 'TECNICO_ELECTRICO'),
                              ('tecm', 'TECNICO_MECANICO'), ('tec', 'TECNICO');
    DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT k, rol FROM @roles;
    DECLARE @k VARCHAR(10), @rol VARCHAR(30);
    OPEN c; FETCH NEXT FROM c INTO @k, @rol;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @u = NEWID();
        INSERT INTO dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@u, 'to_' + @k COLLATE DATABASE_DEFAULT, N'prueba', N'to_' + @k + N'@prueba.test', '$2b$PRUEBA');
        INSERT INTO dbo.UsuarioRoles (usuario_id, rol_id) SELECT @u, rol_id FROM dbo.Roles WHERE codigo = @rol;
        INSERT INTO #ids (k, g) VALUES (@k, @u);
        FETCH NEXT FROM c INTO @k, @rol;
    END
    CLOSE c; DEALLOCATE c;
    DECLARE @eq UNIQUEIDENTIFIER = NEWID();
    INSERT INTO dbo.Equipos (equipo_id, codigo, nombre, tipo_equipo_id, perfil_id, area_id, linea_id, activo, tipo_equipo_num, planta_id)
    VALUES (@eq, 'TC-CERO-1', N'prueba', @te, @pe, @ar, @ln, 1, 1, @pl);
    DECLARE @lug INT;
    INSERT INTO dbo.Lugares (planta_id, codigo, nombre, tipo_valor_id)
    VALUES (@pl, 'TC-LUG-1', N'Lugar de prueba', (SELECT TOP (1) tipo_valor_id FROM dbo.Lugares));
    SET @lug = SCOPE_IDENTITY();
    INSERT INTO #ids (k, g, n) VALUES ('eq', @eq, NULL), ('planta', @pl, NULL), ('lugar', NULL, @lug);
END
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @ing UNIQUEIDENTIFIER, @tece UNIQUEIDENTIFIER, @tecm UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER,
        @eq UNIQUEIDENTIFIER, @planta UNIQUEIDENTIFIER, @lugar INT;
DECLARE @en INT, @em NVARCHAR(500), @carga INT, @x INT, @oid UNIQUEIDENTIFIER;
DECLARE @map NVARCHAR(MAX) = N'{"Orden":"numero_sap","Ubic":"ubicacion","Equipo":"equipo","Inicio":"fecha_programada","Ult":"fecha_ultima_sap","Texto":"descripcion"}';
DECLARE @filas NVARCHAR(MAX);
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @ing = g FROM #ids WHERE k = 'ing'; SELECT @tece = g FROM #ids WHERE k = 'tece';
SELECT @tecm = g FROM #ids WHERE k = 'tecm'; SELECT @tec = g FROM #ids WHERE k = 'tec';
SELECT @eq = g FROM #ids WHERE k = 'eq'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @lugar = n FROM #ids WHERE k = 'lugar';
SET @filas = N'[{"fila":2,"Orden":"9000001","Ubic":"TC-LUG-1","Equipo":"TC-CERO-1","Inicio":"15/12/2026","Ult":"01/06/2026","Texto":"trabajo","Clase":"Electrico"},{"fila":3,"Orden":"9000002","Ubic":"TC-LUG-1","Equipo":"TC-CERO-1","Inicio":"15/12/2026","Ult":"01/06/2026","Texto":"trabajo","Clase":"MEC\u00c1NICO preventivo"},{"fila":4,"Orden":"9000003","Ubic":"TC-LUG-1","Equipo":"TC-CERO-1","Inicio":"15/12/2026","Ult":"01/06/2026","Texto":"trabajo","Clase":"el\u00e9ctrica"},{"fila":5,"Orden":"9000004","Ubic":"TC-LUG-1","Equipo":"TC-CERO-1","Inicio":"15/12/2026","Ult":"","Texto":"trabajo","Clase":"mecanica"}]';
EXEC dbo.sp_vx_ordenes_cargar @ing, @planta, @filas, @map, N'Clase', NULL, NULL, NULL;
SELECT TOP (1) @carga = carga_id FROM dbo.CargasOrdenesMant WHERE cargado_por = @ing ORDER BY carga_id DESC;
INSERT INTO @r VALUES (N'cargar: carga en BORRADOR con 4 filas y 0 sin clasificar',
  CASE WHEN EXISTS (SELECT 1 FROM dbo.CargasOrdenesMant WHERE carga_id = @carga AND estado = 'BORRADOR' AND filas = 4 AND sin_clasificar = 0 AND archivo_hash IS NOT NULL AND columna_tipo = N'Clase') THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'cargar: ELECTR y MECAN con tildes, mayusculas o minusculas llenan la especialidad',
  CASE WHEN (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE carga_id = @carga AND especialidad = 'ELECTRICA' AND numero_sap IN ('9000001', '9000003')) = 2
        AND (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE carga_id = @carga AND especialidad = 'MECANICA' AND numero_sap IN ('9000002', '9000004')) = 2 THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'cargar: ordenes con origen ARCHIVO, ABIERTA, ubicacion, equipo y fechas',
  CASE WHEN (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE carga_id = @carga AND origen = 'ARCHIVO' AND estado = 'ABIERTA'
             AND lugar_zona_id = @lugar AND equipo_id = @eq AND fecha_programada = '2026-12-15') = 4
        AND (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE carga_id = @carga AND numero_sap = '9000001' AND fecha_ultima_sap = '2026-06-01') = 1
        AND (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE carga_id = @carga AND numero_sap = '9000004' AND fecha_ultima_sap IS NULL) = 1 THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'cargar: audita ORDENES_CARGAR',
  CASE WHEN (SELECT COUNT(*) FROM dbo.Auditoria WHERE accion = 'ORDENES_CARGAR' AND usuario_id = @ing AND resultado = 'EXITO' AND entidad_id = CAST(@carga AS NVARCHAR(100))) = 1 THEN 1 ELSE 0 END, NULL);

ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada 1', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @ing UNIQUEIDENTIFIER, @tece UNIQUEIDENTIFIER, @tecm UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER,
        @eq UNIQUEIDENTIFIER, @planta UNIQUEIDENTIFIER, @lugar INT;
DECLARE @en INT, @em NVARCHAR(500), @carga INT, @x INT, @oid UNIQUEIDENTIFIER;
DECLARE @map NVARCHAR(MAX) = N'{"Orden":"numero_sap","Ubic":"ubicacion","Equipo":"equipo","Inicio":"fecha_programada","Ult":"fecha_ultima_sap","Texto":"descripcion"}';
DECLARE @filas NVARCHAR(MAX);
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @ing = g FROM #ids WHERE k = 'ing'; SELECT @tece = g FROM #ids WHERE k = 'tece';
SELECT @tecm = g FROM #ids WHERE k = 'tecm'; SELECT @tec = g FROM #ids WHERE k = 'tec';
SELECT @eq = g FROM #ids WHERE k = 'eq'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @lugar = n FROM #ids WHERE k = 'lugar';
SET @filas = N'[{"fila":2,"Orden":"9000011","Ubic":"TC-LUG-1","Equipo":"TC-CERO-1","Inicio":"15/12/2026","Ult":"01/06/2026","Texto":"trabajo","Clase":"Civil"},{"fila":3,"Orden":"9000012","Ubic":"TC-LUG-1","Equipo":"TC-CERO-1","Inicio":"15/12/2026","Ult":"01/06/2026","Texto":"trabajo","Clase":"Electrico y mecanico"},{"fila":4,"Orden":"9000013","Ubic":"TC-LUG-1","Equipo":"TC-CERO-1","Inicio":"15/12/2026","Ult":"01/06/2026","Texto":"trabajo","Clase":"mecanico"}]';
EXEC dbo.sp_vx_ordenes_cargar @ing, @planta, @filas, @map, N'Clase', NULL, NULL, NULL;
SELECT TOP (1) @carga = carga_id FROM dbo.CargasOrdenesMant WHERE cargado_por = @ing ORDER BY carga_id DESC;
INSERT INTO @r VALUES (N'cargar: sin ELECTR/MECAN o con las dos queda sin especialidad y cuenta en sin_clasificar',
  CASE WHEN (SELECT sin_clasificar FROM dbo.CargasOrdenesMant WHERE carga_id = @carga) = 2
        AND (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE carga_id = @carga AND especialidad IS NULL) = 2 THEN 1 ELSE 0 END, NULL);

ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada 2', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @ing UNIQUEIDENTIFIER, @tece UNIQUEIDENTIFIER, @tecm UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER,
        @eq UNIQUEIDENTIFIER, @planta UNIQUEIDENTIFIER, @lugar INT;
DECLARE @en INT, @em NVARCHAR(500), @carga INT, @x INT, @oid UNIQUEIDENTIFIER;
DECLARE @map NVARCHAR(MAX) = N'{"Orden":"numero_sap","Ubic":"ubicacion","Equipo":"equipo","Inicio":"fecha_programada","Ult":"fecha_ultima_sap","Texto":"descripcion"}';
DECLARE @filas NVARCHAR(MAX);
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @ing = g FROM #ids WHERE k = 'ing'; SELECT @tece = g FROM #ids WHERE k = 'tece';
SELECT @tecm = g FROM #ids WHERE k = 'tecm'; SELECT @tec = g FROM #ids WHERE k = 'tec';
SELECT @eq = g FROM #ids WHERE k = 'eq'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @lugar = n FROM #ids WHERE k = 'lugar';

BEGIN TRY
SET @filas = N'[{"fila":2,"Orden":"9000021","Ubic":"TC-LUG-1","Equipo":"TC-CERO-1","Inicio":"15/12/2026","Ult":"01/06/2026","Texto":"trabajo","Clase":"Electrico"}]';
DECLARE @map2 NVARCHAR(MAX) = N'{"Orden":"numero_sap","Inicio":"fecha_programada"}';
EXEC dbo.sp_vx_ordenes_cargar @ing, @planta, @filas, @map2, N'Clase', NULL, NULL, NULL;
 INSERT INTO @r VALUES (N'cargar: mapeo sin ubicacion nombra la columna (50400)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'cargar: mapeo sin ubicacion nombra la columna (50400)', CASE WHEN @en = 50400 AND @em LIKE N'%ubicacion%' THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion de cargar: mapeo sin ubicacion nombra la columna (50400)', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @ing UNIQUEIDENTIFIER, @tece UNIQUEIDENTIFIER, @tecm UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER,
        @eq UNIQUEIDENTIFIER, @planta UNIQUEIDENTIFIER, @lugar INT;
DECLARE @en INT, @em NVARCHAR(500), @carga INT, @x INT, @oid UNIQUEIDENTIFIER;
DECLARE @map NVARCHAR(MAX) = N'{"Orden":"numero_sap","Ubic":"ubicacion","Equipo":"equipo","Inicio":"fecha_programada","Ult":"fecha_ultima_sap","Texto":"descripcion"}';
DECLARE @filas NVARCHAR(MAX);
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @ing = g FROM #ids WHERE k = 'ing'; SELECT @tece = g FROM #ids WHERE k = 'tece';
SELECT @tecm = g FROM #ids WHERE k = 'tecm'; SELECT @tec = g FROM #ids WHERE k = 'tec';
SELECT @eq = g FROM #ids WHERE k = 'eq'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @lugar = n FROM #ids WHERE k = 'lugar';

BEGIN TRY
SET @filas = N'[{"fila":2,"Orden":"9000022","Ubic":"TC-LUG-1","Equipo":"TC-CERO-1","Inicio":"15/12/2026","Ult":"01/06/2026","Texto":"trabajo","Clase":"Electrico"}]';
DECLARE @map2 NVARCHAR(MAX) = N'{"Orden":"numero_sap","Ubicacion tecnica":"ubicacion","Inicio":"fecha_programada"}';
EXEC dbo.sp_vx_ordenes_cargar @ing, @planta, @filas, @map2, N'Clase', NULL, NULL, NULL;
 INSERT INTO @r VALUES (N'cargar: columna mapeada que no viene en el archivo se nombra (50400)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'cargar: columna mapeada que no viene en el archivo se nombra (50400)', CASE WHEN @en = 50400 AND @em LIKE N'%Ubicacion tecnica%' THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion de cargar: columna mapeada que no viene en el archivo se nombra (50400)', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @ing UNIQUEIDENTIFIER, @tece UNIQUEIDENTIFIER, @tecm UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER,
        @eq UNIQUEIDENTIFIER, @planta UNIQUEIDENTIFIER, @lugar INT;
DECLARE @en INT, @em NVARCHAR(500), @carga INT, @x INT, @oid UNIQUEIDENTIFIER;
DECLARE @map NVARCHAR(MAX) = N'{"Orden":"numero_sap","Ubic":"ubicacion","Equipo":"equipo","Inicio":"fecha_programada","Ult":"fecha_ultima_sap","Texto":"descripcion"}';
DECLARE @filas NVARCHAR(MAX);
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @ing = g FROM #ids WHERE k = 'ing'; SELECT @tece = g FROM #ids WHERE k = 'tece';
SELECT @tecm = g FROM #ids WHERE k = 'tecm'; SELECT @tec = g FROM #ids WHERE k = 'tec';
SELECT @eq = g FROM #ids WHERE k = 'eq'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @lugar = n FROM #ids WHERE k = 'lugar';

BEGIN TRY
SET @filas = N'[{"fila":2,"Orden":"9000023","Ubic":"TC-LUG-1","Equipo":"TC-CERO-1","Inicio":"15/12/2026","Ult":"01/06/2026","Texto":"trabajo","Clase":"Electrico"},{"fila":3,"Orden":"","Ubic":"TC-LUG-1","Equipo":"TC-CERO-1","Inicio":"15/12/2026","Ult":"01/06/2026","Texto":"trabajo","Clase":"Electrico"}]';
EXEC dbo.sp_vx_ordenes_cargar @ing, @planta, @filas, @map, N'Clase', NULL, NULL, NULL;
 INSERT INTO @r VALUES (N'cargar: fila sin numero_sap nombra la columna y la fila (50400)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'cargar: fila sin numero_sap nombra la columna y la fila (50400)', CASE WHEN @en = 50400 AND @em LIKE N'%Fila 3: falta la columna obligatoria numero_sap%' THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion de cargar: fila sin numero_sap nombra la columna y la fila (50400)', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @ing UNIQUEIDENTIFIER, @tece UNIQUEIDENTIFIER, @tecm UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER,
        @eq UNIQUEIDENTIFIER, @planta UNIQUEIDENTIFIER, @lugar INT;
DECLARE @en INT, @em NVARCHAR(500), @carga INT, @x INT, @oid UNIQUEIDENTIFIER;
DECLARE @map NVARCHAR(MAX) = N'{"Orden":"numero_sap","Ubic":"ubicacion","Equipo":"equipo","Inicio":"fecha_programada","Ult":"fecha_ultima_sap","Texto":"descripcion"}';
DECLARE @filas NVARCHAR(MAX);
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @ing = g FROM #ids WHERE k = 'ing'; SELECT @tece = g FROM #ids WHERE k = 'tece';
SELECT @tecm = g FROM #ids WHERE k = 'tecm'; SELECT @tec = g FROM #ids WHERE k = 'tec';
SELECT @eq = g FROM #ids WHERE k = 'eq'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @lugar = n FROM #ids WHERE k = 'lugar';

BEGIN TRY
SET @filas = N'[{"fila":2,"Orden":"9000024","Ubic":"NO-EXISTE-77","Equipo":"TC-CERO-1","Inicio":"15/12/2026","Ult":"01/06/2026","Texto":"trabajo","Clase":"Electrico"}]';
EXEC dbo.sp_vx_ordenes_cargar @ing, @planta, @filas, @map, N'Clase', NULL, NULL, NULL;
 INSERT INTO @r VALUES (N'cargar: ubicacion inexistente nombra el valor (50400)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'cargar: ubicacion inexistente nombra el valor (50400)', CASE WHEN @en = 50400 AND @em LIKE N'%NO-EXISTE-77%' THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion de cargar: ubicacion inexistente nombra el valor (50400)', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @ing UNIQUEIDENTIFIER, @tece UNIQUEIDENTIFIER, @tecm UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER,
        @eq UNIQUEIDENTIFIER, @planta UNIQUEIDENTIFIER, @lugar INT;
DECLARE @en INT, @em NVARCHAR(500), @carga INT, @x INT, @oid UNIQUEIDENTIFIER;
DECLARE @map NVARCHAR(MAX) = N'{"Orden":"numero_sap","Ubic":"ubicacion","Equipo":"equipo","Inicio":"fecha_programada","Ult":"fecha_ultima_sap","Texto":"descripcion"}';
DECLARE @filas NVARCHAR(MAX);
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @ing = g FROM #ids WHERE k = 'ing'; SELECT @tece = g FROM #ids WHERE k = 'tece';
SELECT @tecm = g FROM #ids WHERE k = 'tecm'; SELECT @tec = g FROM #ids WHERE k = 'tec';
SELECT @eq = g FROM #ids WHERE k = 'eq'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @lugar = n FROM #ids WHERE k = 'lugar';

BEGIN TRY
SET @filas = N'[{"fila":2,"Orden":"9000025","Ubic":"TC-LUG-1","Equipo":"TC-CERO-1","Inicio":"15/12/2026","Ult":"01/06/2026","Texto":"trabajo","Clase":"Electrico"}]';
EXEC dbo.sp_vx_ordenes_cargar @ing, @planta, @filas, @map, N'Clase', NULL, NULL, NULL;
EXEC dbo.sp_vx_ordenes_cargar @ing, @planta, @filas, @map, N'Clase', NULL, NULL, NULL;
 INSERT INTO @r VALUES (N'cargar: numero_sap ya existente nombra el numero (50409)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'cargar: numero_sap ya existente nombra el numero (50409)', CASE WHEN @en = 50409 AND @em LIKE N'%9000025%' THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion de cargar: numero_sap ya existente nombra el numero (50409)', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @ing UNIQUEIDENTIFIER, @tece UNIQUEIDENTIFIER, @tecm UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER,
        @eq UNIQUEIDENTIFIER, @planta UNIQUEIDENTIFIER, @lugar INT;
DECLARE @en INT, @em NVARCHAR(500), @carga INT, @x INT, @oid UNIQUEIDENTIFIER;
DECLARE @map NVARCHAR(MAX) = N'{"Orden":"numero_sap","Ubic":"ubicacion","Equipo":"equipo","Inicio":"fecha_programada","Ult":"fecha_ultima_sap","Texto":"descripcion"}';
DECLARE @filas NVARCHAR(MAX);
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @ing = g FROM #ids WHERE k = 'ing'; SELECT @tece = g FROM #ids WHERE k = 'tece';
SELECT @tecm = g FROM #ids WHERE k = 'tecm'; SELECT @tec = g FROM #ids WHERE k = 'tec';
SELECT @eq = g FROM #ids WHERE k = 'eq'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @lugar = n FROM #ids WHERE k = 'lugar';

BEGIN TRY
SET @filas = N'[{"fila":2,"Orden":"9000026","Ubic":"TC-LUG-1","Equipo":"TC-CERO-1","Inicio":"15/12/2026","Ult":"01/06/2026","Texto":"trabajo","Clase":"Electrico"},{"fila":3,"Orden":"9000026","Ubic":"TC-LUG-1","Equipo":"TC-CERO-1","Inicio":"15/12/2026","Ult":"01/06/2026","Texto":"trabajo","Clase":"Mecanico"}]';
EXEC dbo.sp_vx_ordenes_cargar @ing, @planta, @filas, @map, N'Clase', NULL, NULL, NULL;
 INSERT INTO @r VALUES (N'cargar: numero_sap repetido en el archivo (50409)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'cargar: numero_sap repetido en el archivo (50409)', CASE WHEN @en = 50409 AND @em LIKE N'%9000026%' THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion de cargar: numero_sap repetido en el archivo (50409)', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @ing UNIQUEIDENTIFIER, @tece UNIQUEIDENTIFIER, @tecm UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER,
        @eq UNIQUEIDENTIFIER, @planta UNIQUEIDENTIFIER, @lugar INT;
DECLARE @en INT, @em NVARCHAR(500), @carga INT, @x INT, @oid UNIQUEIDENTIFIER;
DECLARE @map NVARCHAR(MAX) = N'{"Orden":"numero_sap","Ubic":"ubicacion","Equipo":"equipo","Inicio":"fecha_programada","Ult":"fecha_ultima_sap","Texto":"descripcion"}';
DECLARE @filas NVARCHAR(MAX);
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @ing = g FROM #ids WHERE k = 'ing'; SELECT @tece = g FROM #ids WHERE k = 'tece';
SELECT @tecm = g FROM #ids WHERE k = 'tecm'; SELECT @tec = g FROM #ids WHERE k = 'tec';
SELECT @eq = g FROM #ids WHERE k = 'eq'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @lugar = n FROM #ids WHERE k = 'lugar';

BEGIN TRY
SET @filas = N'[{"fila":2,"Orden":"9000027","Ubic":"TC-LUG-1","Equipo":"TC-CERO-1","Inicio":"15/12/2026","Ult":"01/06/2026","Texto":"trabajo","Clase":"Electrico"}]';
EXEC dbo.sp_vx_ordenes_cargar @ing, @planta, @filas, @map, N'Tipo orden', NULL, NULL, NULL;
 INSERT INTO @r VALUES (N'cargar: columna del tipo que no esta en el archivo (50400)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'cargar: columna del tipo que no esta en el archivo (50400)', CASE WHEN @en = 50400 AND @em LIKE N'%Tipo orden%' THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion de cargar: columna del tipo que no esta en el archivo (50400)', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @ing UNIQUEIDENTIFIER, @tece UNIQUEIDENTIFIER, @tecm UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER,
        @eq UNIQUEIDENTIFIER, @planta UNIQUEIDENTIFIER, @lugar INT;
DECLARE @en INT, @em NVARCHAR(500), @carga INT, @x INT, @oid UNIQUEIDENTIFIER;
DECLARE @map NVARCHAR(MAX) = N'{"Orden":"numero_sap","Ubic":"ubicacion","Equipo":"equipo","Inicio":"fecha_programada","Ult":"fecha_ultima_sap","Texto":"descripcion"}';
DECLARE @filas NVARCHAR(MAX);
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @ing = g FROM #ids WHERE k = 'ing'; SELECT @tece = g FROM #ids WHERE k = 'tece';
SELECT @tecm = g FROM #ids WHERE k = 'tecm'; SELECT @tec = g FROM #ids WHERE k = 'tec';
SELECT @eq = g FROM #ids WHERE k = 'eq'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @lugar = n FROM #ids WHERE k = 'lugar';

BEGIN TRY
SET @filas = N'[{"fila":2,"Orden":"9000031","Ubic":"TC-LUG-1","Equipo":"TC-CERO-1","Inicio":"15/12/2026","Ult":"01/06/2026","Texto":"trabajo","Clase":"Civil"},{"fila":3,"Orden":"9000032","Ubic":"TC-LUG-1","Equipo":"TC-CERO-1","Inicio":"15/12/2026","Ult":"01/06/2026","Texto":"trabajo","Clase":"Mecanico"}]';
EXEC dbo.sp_vx_ordenes_cargar @ing, @planta, @filas, @map, N'Clase', NULL, NULL, NULL;
SELECT TOP (1) @carga = carga_id FROM dbo.CargasOrdenesMant WHERE cargado_por = @ing ORDER BY carga_id DESC;
EXEC dbo.sp_vx_ordenes_confirmar @ing, @carga;
 INSERT INTO @r VALUES (N'confirmar: con filas sin clasificar no deja confirmar (50409)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'confirmar: con filas sin clasificar no deja confirmar (50409)', CASE WHEN @en = 50409 AND @em LIKE N'%ordenes por clasificar%' THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion de confirmar: con filas sin clasificar no deja confirmar (50409)', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @ing UNIQUEIDENTIFIER, @tece UNIQUEIDENTIFIER, @tecm UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER,
        @eq UNIQUEIDENTIFIER, @planta UNIQUEIDENTIFIER, @lugar INT;
DECLARE @en INT, @em NVARCHAR(500), @carga INT, @x INT, @oid UNIQUEIDENTIFIER;
DECLARE @map NVARCHAR(MAX) = N'{"Orden":"numero_sap","Ubic":"ubicacion","Equipo":"equipo","Inicio":"fecha_programada","Ult":"fecha_ultima_sap","Texto":"descripcion"}';
DECLARE @filas NVARCHAR(MAX);
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @ing = g FROM #ids WHERE k = 'ing'; SELECT @tece = g FROM #ids WHERE k = 'tece';
SELECT @tecm = g FROM #ids WHERE k = 'tecm'; SELECT @tec = g FROM #ids WHERE k = 'tec';
SELECT @eq = g FROM #ids WHERE k = 'eq'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @lugar = n FROM #ids WHERE k = 'lugar';
SET @filas = N'[{"fila":2,"Orden":"9000033","Ubic":"TC-LUG-1","Equipo":"TC-CERO-1","Inicio":"15/12/2026","Ult":"01/06/2026","Texto":"trabajo","Clase":"Civil"},{"fila":3,"Orden":"9000034","Ubic":"TC-LUG-1","Equipo":"TC-CERO-1","Inicio":"15/12/2026","Ult":"01/06/2026","Texto":"trabajo","Clase":"Mecanico"}]';
EXEC dbo.sp_vx_ordenes_cargar @ing, @planta, @filas, @map, N'Clase', NULL, NULL, NULL;
SELECT TOP (1) @carga = carga_id FROM dbo.CargasOrdenesMant WHERE cargado_por = @ing ORDER BY carga_id DESC;
SELECT @oid = intervencion_id FROM dbo.IntervencionesMantenimiento WHERE numero_sap = '9000033';
EXEC dbo.sp_vx_orden_clasificar @ing, @oid, 'Electrico';
INSERT INTO @r VALUES (N'clasificar: fija la especialidad, el tipo y recalcula sin_clasificar',
  CASE WHEN EXISTS (SELECT 1 FROM dbo.IntervencionesMantenimiento WHERE intervencion_id = @oid AND especialidad = 'ELECTRICA' AND tipo_mantenimiento = 'ELECTRICO')
        AND (SELECT sin_clasificar FROM dbo.CargasOrdenesMant WHERE carga_id = @carga) = 0 THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'clasificar: audita ORDEN_CLASIFICAR', CASE WHEN (SELECT COUNT(*) FROM dbo.Auditoria WHERE accion = 'ORDEN_CLASIFICAR' AND usuario_id = @ing AND resultado = 'EXITO' AND entidad_id = CAST(@oid AS NVARCHAR(100))) = 1 THEN 1 ELSE 0 END, NULL);
EXEC dbo.sp_vx_ordenes_confirmar @ing, @carga;
INSERT INTO @r VALUES (N'confirmar: pasa a CONFIRMADO con huella, fecha y sin_clasificar 0',
  CASE WHEN EXISTS (SELECT 1 FROM dbo.CargasOrdenesMant WHERE carga_id = @carga AND estado = 'CONFIRMADO' AND archivo_hash IS NOT NULL AND confirmado_en IS NOT NULL AND confirmado_por = @ing AND sin_clasificar = 0) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'confirmar: audita ORDENES_CONFIRMAR', CASE WHEN (SELECT COUNT(*) FROM dbo.Auditoria WHERE accion = 'ORDENES_CONFIRMAR' AND usuario_id = @ing AND resultado = 'EXITO') = 1 THEN 1 ELSE 0 END, NULL);

ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada 11', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @ing UNIQUEIDENTIFIER, @tece UNIQUEIDENTIFIER, @tecm UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER,
        @eq UNIQUEIDENTIFIER, @planta UNIQUEIDENTIFIER, @lugar INT;
DECLARE @en INT, @em NVARCHAR(500), @carga INT, @x INT, @oid UNIQUEIDENTIFIER;
DECLARE @map NVARCHAR(MAX) = N'{"Orden":"numero_sap","Ubic":"ubicacion","Equipo":"equipo","Inicio":"fecha_programada","Ult":"fecha_ultima_sap","Texto":"descripcion"}';
DECLARE @filas NVARCHAR(MAX);
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @ing = g FROM #ids WHERE k = 'ing'; SELECT @tece = g FROM #ids WHERE k = 'tece';
SELECT @tecm = g FROM #ids WHERE k = 'tecm'; SELECT @tec = g FROM #ids WHERE k = 'tec';
SELECT @eq = g FROM #ids WHERE k = 'eq'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @lugar = n FROM #ids WHERE k = 'lugar';

BEGIN TRY
SET @filas = N'[{"fila":2,"Orden":"9000035","Ubic":"TC-LUG-1","Equipo":"TC-CERO-1","Inicio":"15/12/2026","Ult":"01/06/2026","Texto":"trabajo","Clase":"Electrico"}]';
EXEC dbo.sp_vx_ordenes_cargar @ing, @planta, @filas, @map, N'Clase', NULL, NULL, NULL;
SELECT TOP (1) @carga = carga_id FROM dbo.CargasOrdenesMant WHERE cargado_por = @ing ORDER BY carga_id DESC;
EXEC dbo.sp_vx_ordenes_confirmar @ing, @carga;
EXEC dbo.sp_vx_ordenes_confirmar @ing, @carga;
 INSERT INTO @r VALUES (N'confirmar: una carga ya confirmada no se confirma otra vez (50409)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'confirmar: una carga ya confirmada no se confirma otra vez (50409)', CASE WHEN @en = 50409 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion de confirmar: una carga ya confirmada no se confirma otra vez (50409)', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @ing UNIQUEIDENTIFIER, @tece UNIQUEIDENTIFIER, @tecm UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER,
        @eq UNIQUEIDENTIFIER, @planta UNIQUEIDENTIFIER, @lugar INT;
DECLARE @en INT, @em NVARCHAR(500), @carga INT, @x INT, @oid UNIQUEIDENTIFIER;
DECLARE @map NVARCHAR(MAX) = N'{"Orden":"numero_sap","Ubic":"ubicacion","Equipo":"equipo","Inicio":"fecha_programada","Ult":"fecha_ultima_sap","Texto":"descripcion"}';
DECLARE @filas NVARCHAR(MAX);
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @ing = g FROM #ids WHERE k = 'ing'; SELECT @tece = g FROM #ids WHERE k = 'tece';
SELECT @tecm = g FROM #ids WHERE k = 'tecm'; SELECT @tec = g FROM #ids WHERE k = 'tec';
SELECT @eq = g FROM #ids WHERE k = 'eq'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @lugar = n FROM #ids WHERE k = 'lugar';

BEGIN TRY

EXEC dbo.sp_vx_ordenes_confirmar @ing, 2000000000;
 INSERT INTO @r VALUES (N'confirmar: carga inexistente (50404)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'confirmar: carga inexistente (50404)', CASE WHEN @en = 50404 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion de confirmar: carga inexistente (50404)', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @ing UNIQUEIDENTIFIER, @tece UNIQUEIDENTIFIER, @tecm UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER,
        @eq UNIQUEIDENTIFIER, @planta UNIQUEIDENTIFIER, @lugar INT;
DECLARE @en INT, @em NVARCHAR(500), @carga INT, @x INT, @oid UNIQUEIDENTIFIER;
DECLARE @map NVARCHAR(MAX) = N'{"Orden":"numero_sap","Ubic":"ubicacion","Equipo":"equipo","Inicio":"fecha_programada","Ult":"fecha_ultima_sap","Texto":"descripcion"}';
DECLARE @filas NVARCHAR(MAX);
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @ing = g FROM #ids WHERE k = 'ing'; SELECT @tece = g FROM #ids WHERE k = 'tece';
SELECT @tecm = g FROM #ids WHERE k = 'tecm'; SELECT @tec = g FROM #ids WHERE k = 'tec';
SELECT @eq = g FROM #ids WHERE k = 'eq'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @lugar = n FROM #ids WHERE k = 'lugar';

BEGIN TRY
SET @filas = N'[{"fila":2,"Orden":"9000036","Ubic":"TC-LUG-1","Equipo":"TC-CERO-1","Inicio":"15/12/2026","Ult":"01/06/2026","Texto":"trabajo","Clase":"Electrico"}]';
EXEC dbo.sp_vx_ordenes_cargar @ing, @planta, @filas, @map, N'Clase', NULL, NULL, NULL;
SELECT TOP (1) @carga = carga_id FROM dbo.CargasOrdenesMant WHERE cargado_por = @ing ORDER BY carga_id DESC;
EXEC dbo.sp_vx_ordenes_confirmar @ing, @carga;
SELECT @oid = intervencion_id FROM dbo.IntervencionesMantenimiento WHERE numero_sap = '9000036';
EXEC dbo.sp_vx_orden_clasificar @ing, @oid, 'MECANICA';
 INSERT INTO @r VALUES (N'clasificar: carga ya confirmada no se cambia (50409)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'clasificar: carga ya confirmada no se cambia (50409)', CASE WHEN @en = 50409 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion de clasificar: carga ya confirmada no se cambia (50409)', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @ing UNIQUEIDENTIFIER, @tece UNIQUEIDENTIFIER, @tecm UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER,
        @eq UNIQUEIDENTIFIER, @planta UNIQUEIDENTIFIER, @lugar INT;
DECLARE @en INT, @em NVARCHAR(500), @carga INT, @x INT, @oid UNIQUEIDENTIFIER;
DECLARE @map NVARCHAR(MAX) = N'{"Orden":"numero_sap","Ubic":"ubicacion","Equipo":"equipo","Inicio":"fecha_programada","Ult":"fecha_ultima_sap","Texto":"descripcion"}';
DECLARE @filas NVARCHAR(MAX);
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @ing = g FROM #ids WHERE k = 'ing'; SELECT @tece = g FROM #ids WHERE k = 'tece';
SELECT @tecm = g FROM #ids WHERE k = 'tecm'; SELECT @tec = g FROM #ids WHERE k = 'tec';
SELECT @eq = g FROM #ids WHERE k = 'eq'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @lugar = n FROM #ids WHERE k = 'lugar';

BEGIN TRY
SET @filas = N'[{"fila":2,"Orden":"9000037","Ubic":"TC-LUG-1","Equipo":"TC-CERO-1","Inicio":"15/12/2026","Ult":"01/06/2026","Texto":"trabajo","Clase":"Civil"}]';
EXEC dbo.sp_vx_ordenes_cargar @ing, @planta, @filas, @map, N'Clase', NULL, NULL, NULL;
SELECT TOP (1) @carga = carga_id FROM dbo.CargasOrdenesMant WHERE cargado_por = @ing ORDER BY carga_id DESC;
SELECT @oid = intervencion_id FROM dbo.IntervencionesMantenimiento WHERE numero_sap = '9000037';
EXEC dbo.sp_vx_orden_clasificar @tece, @oid, 'ELECTRICA';
 INSERT INTO @r VALUES (N'permisos: el tecnico no clasifica (50403)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'permisos: el tecnico no clasifica (50403)', CASE WHEN @en = 50403 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion de permisos: el tecnico no clasifica (50403)', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @ing UNIQUEIDENTIFIER, @tece UNIQUEIDENTIFIER, @tecm UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER,
        @eq UNIQUEIDENTIFIER, @planta UNIQUEIDENTIFIER, @lugar INT;
DECLARE @en INT, @em NVARCHAR(500), @carga INT, @x INT, @oid UNIQUEIDENTIFIER;
DECLARE @map NVARCHAR(MAX) = N'{"Orden":"numero_sap","Ubic":"ubicacion","Equipo":"equipo","Inicio":"fecha_programada","Ult":"fecha_ultima_sap","Texto":"descripcion"}';
DECLARE @filas NVARCHAR(MAX);
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @ing = g FROM #ids WHERE k = 'ing'; SELECT @tece = g FROM #ids WHERE k = 'tece';
SELECT @tecm = g FROM #ids WHERE k = 'tecm'; SELECT @tec = g FROM #ids WHERE k = 'tec';
SELECT @eq = g FROM #ids WHERE k = 'eq'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @lugar = n FROM #ids WHERE k = 'lugar';

BEGIN TRY
SET @filas = N'[{"fila":2,"Orden":"9000038","Ubic":"TC-LUG-1","Equipo":"TC-CERO-1","Inicio":"15/12/2026","Ult":"01/06/2026","Texto":"trabajo","Clase":"Electrico"}]';
EXEC dbo.sp_vx_ordenes_cargar @tece, @planta, @filas, @map, N'Clase', NULL, NULL, NULL;
 INSERT INTO @r VALUES (N'permisos: el tecnico no carga ordenes (50403)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'permisos: el tecnico no carga ordenes (50403)', CASE WHEN @en = 50403 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion de permisos: el tecnico no carga ordenes (50403)', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @ing UNIQUEIDENTIFIER, @tece UNIQUEIDENTIFIER, @tecm UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER,
        @eq UNIQUEIDENTIFIER, @planta UNIQUEIDENTIFIER, @lugar INT;
DECLARE @en INT, @em NVARCHAR(500), @carga INT, @x INT, @oid UNIQUEIDENTIFIER;
DECLARE @map NVARCHAR(MAX) = N'{"Orden":"numero_sap","Ubic":"ubicacion","Equipo":"equipo","Inicio":"fecha_programada","Ult":"fecha_ultima_sap","Texto":"descripcion"}';
DECLARE @filas NVARCHAR(MAX);
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @ing = g FROM #ids WHERE k = 'ing'; SELECT @tece = g FROM #ids WHERE k = 'tece';
SELECT @tecm = g FROM #ids WHERE k = 'tecm'; SELECT @tec = g FROM #ids WHERE k = 'tec';
SELECT @eq = g FROM #ids WHERE k = 'eq'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @lugar = n FROM #ids WHERE k = 'lugar';

BEGIN TRY
SET @filas = N'[{"fila":2,"Orden":"9000039","Ubic":"TC-LUG-1","Equipo":"TC-CERO-1","Inicio":"15/12/2026","Ult":"01/06/2026","Texto":"trabajo","Clase":"Electrico"}]';
EXEC dbo.sp_vx_ordenes_cargar @ing, @planta, @filas, @map, N'Clase', NULL, NULL, NULL;
SELECT TOP (1) @carga = carga_id FROM dbo.CargasOrdenesMant WHERE cargado_por = @ing ORDER BY carga_id DESC;
EXEC dbo.sp_vx_ordenes_confirmar @tecm, @carga;
 INSERT INTO @r VALUES (N'permisos: el tecnico no confirma (50403)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'permisos: el tecnico no confirma (50403)', CASE WHEN @en = 50403 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion de permisos: el tecnico no confirma (50403)', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @ing UNIQUEIDENTIFIER, @tece UNIQUEIDENTIFIER, @tecm UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER,
        @eq UNIQUEIDENTIFIER, @planta UNIQUEIDENTIFIER, @lugar INT;
DECLARE @en INT, @em NVARCHAR(500), @carga INT, @x INT, @oid UNIQUEIDENTIFIER;
DECLARE @map NVARCHAR(MAX) = N'{"Orden":"numero_sap","Ubic":"ubicacion","Equipo":"equipo","Inicio":"fecha_programada","Ult":"fecha_ultima_sap","Texto":"descripcion"}';
DECLARE @filas NVARCHAR(MAX);
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @ing = g FROM #ids WHERE k = 'ing'; SELECT @tece = g FROM #ids WHERE k = 'tece';
SELECT @tecm = g FROM #ids WHERE k = 'tecm'; SELECT @tec = g FROM #ids WHERE k = 'tec';
SELECT @eq = g FROM #ids WHERE k = 'eq'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @lugar = n FROM #ids WHERE k = 'lugar';

BEGIN TRY
DECLARE @cons UNIQUEIDENTIFIER = NEWID(); INSERT INTO dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@cons, 'to_cons', N'prueba', N'to_cons@prueba.test', '$2b$PRUEBA'); INSERT INTO dbo.UsuarioRoles (usuario_id, rol_id) SELECT @cons, rol_id FROM dbo.Roles WHERE codigo = 'CONSULTA';
EXEC dbo.sp_vx_ordenes_pendientes @cons;
 INSERT INTO @r VALUES (N'permisos: rol sin acceso a mantenimiento no ve pendientes (50403)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'permisos: rol sin acceso a mantenimiento no ve pendientes (50403)', CASE WHEN @en = 50403 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion en la preparacion de permisos: rol sin acceso a mantenimiento no ve pendientes (50403)', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @ing UNIQUEIDENTIFIER, @tece UNIQUEIDENTIFIER, @tecm UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER,
        @eq UNIQUEIDENTIFIER, @planta UNIQUEIDENTIFIER, @lugar INT;
DECLARE @en INT, @em NVARCHAR(500), @carga INT, @x INT, @oid UNIQUEIDENTIFIER;
DECLARE @map NVARCHAR(MAX) = N'{"Orden":"numero_sap","Ubic":"ubicacion","Equipo":"equipo","Inicio":"fecha_programada","Ult":"fecha_ultima_sap","Texto":"descripcion"}';
DECLARE @filas NVARCHAR(MAX);
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @ing = g FROM #ids WHERE k = 'ing'; SELECT @tece = g FROM #ids WHERE k = 'tece';
SELECT @tecm = g FROM #ids WHERE k = 'tecm'; SELECT @tec = g FROM #ids WHERE k = 'tec';
SELECT @eq = g FROM #ids WHERE k = 'eq'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @lugar = n FROM #ids WHERE k = 'lugar';
SET @filas = N'[{"fila":2,"Orden":"9000041","Ubic":"TC-LUG-1","Equipo":"TC-CERO-1","Inicio":"20/12/2026","Ult":"01/06/2026","Texto":"trabajo","Clase":"Electrico"},{"fila":3,"Orden":"9000042","Ubic":"TC-LUG-1","Equipo":"TC-CERO-1","Inicio":"10/12/2026","Ult":"01/06/2026","Texto":"trabajo","Clase":"Mecanico"},{"fila":4,"Orden":"9000043","Ubic":"TC-LUG-1","Equipo":"TC-CERO-1","Inicio":"05/12/2026","Ult":"01/06/2026","Texto":"trabajo","Clase":"Electrico"}]';
EXEC dbo.sp_vx_ordenes_cargar @ing, @planta, @filas, @map, N'Clase', NULL, NULL, NULL;
SELECT TOP (1) @carga = carga_id FROM dbo.CargasOrdenesMant WHERE cargado_por = @ing ORDER BY carga_id DESC;
DECLARE @p TABLE (intervencion_id UNIQUEIDENTIFIER, numero_sap VARCHAR(20), especialidad VARCHAR(9), estado VARCHAR(16), clase VARCHAR(12), prioridad VARCHAR(6),
  fecha_programada DATE, fecha_ultima_sap DATE, equipo_id UNIQUEIDENTIFIER, equipo_codigo VARCHAR(30), lugar_id INT, lugar_codigo VARCHAR(20), lugar_nombre NVARCHAR(200),
  motivo NVARCHAR(1000), carga_id INT, origen VARCHAR(10));
INSERT INTO @p EXEC dbo.sp_vx_ordenes_pendientes @tece;
INSERT INTO @r VALUES (N'pendientes: una carga en BORRADOR no se ve todavia', CASE WHEN (SELECT COUNT(*) FROM @p) = 0 THEN 1 ELSE 0 END, NULL);
EXEC dbo.sp_vx_ordenes_confirmar @ing, @carga;
DELETE FROM @p; INSERT INTO @p EXEC dbo.sp_vx_ordenes_pendientes @tece;
INSERT INTO @r VALUES (N'pendientes: el tecnico electrico ve solo las electricas, por fecha programada',
  CASE WHEN (SELECT COUNT(*) FROM @p) = 2 AND NOT EXISTS (SELECT 1 FROM @p WHERE especialidad <> 'ELECTRICA')
        AND (SELECT TOP (1) numero_sap FROM @p ORDER BY fecha_programada) = '9000043' THEN 1 ELSE 0 END, NULL);
DELETE FROM @p; INSERT INTO @p EXEC dbo.sp_vx_ordenes_pendientes @tecm;
INSERT INTO @r VALUES (N'pendientes: el tecnico mecanico ve solo las mecanicas',
  CASE WHEN (SELECT COUNT(*) FROM @p) = 1 AND EXISTS (SELECT 1 FROM @p WHERE numero_sap = '9000042' AND especialidad = 'MECANICA') THEN 1 ELSE 0 END, NULL);
DELETE FROM @p; INSERT INTO @p EXEC dbo.sp_vx_ordenes_pendientes @ing;
INSERT INTO @r VALUES (N'pendientes: el director ve todas, ordenadas por fecha_programada',
  CASE WHEN (SELECT COUNT(*) FROM @p) >= 3 AND (SELECT TOP (1) numero_sap FROM @p WHERE carga_id = @carga ORDER BY fecha_programada) = '9000043' THEN 1 ELSE 0 END, NULL);
DELETE FROM @p; INSERT INTO @p EXEC dbo.sp_vx_ordenes_pendientes @admin, 'MECANICA';
INSERT INTO @r VALUES (N'pendientes: el administrador filtra por especialidad',
  CASE WHEN EXISTS (SELECT 1 FROM @p WHERE numero_sap = '9000042') AND NOT EXISTS (SELECT 1 FROM @p WHERE especialidad <> 'MECANICA') THEN 1 ELSE 0 END, NULL);
DELETE FROM @p; INSERT INTO @p EXEC dbo.sp_vx_ordenes_pendientes @tec;
INSERT INTO @r VALUES (N'pendientes: el tecnico sin especialidad no ve ninguna', CASE WHEN (SELECT COUNT(*) FROM @p) = 0 THEN 1 ELSE 0 END, NULL);

ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada 19', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @ing UNIQUEIDENTIFIER, @tece UNIQUEIDENTIFIER, @tecm UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER,
        @eq UNIQUEIDENTIFIER, @planta UNIQUEIDENTIFIER, @lugar INT;
DECLARE @en INT, @em NVARCHAR(500), @carga INT, @x INT, @oid UNIQUEIDENTIFIER;
DECLARE @map NVARCHAR(MAX) = N'{"Orden":"numero_sap","Ubic":"ubicacion","Equipo":"equipo","Inicio":"fecha_programada","Ult":"fecha_ultima_sap","Texto":"descripcion"}';
DECLARE @filas NVARCHAR(MAX);
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @ing = g FROM #ids WHERE k = 'ing'; SELECT @tece = g FROM #ids WHERE k = 'tece';
SELECT @tecm = g FROM #ids WHERE k = 'tecm'; SELECT @tec = g FROM #ids WHERE k = 'tec';
SELECT @eq = g FROM #ids WHERE k = 'eq'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @lugar = n FROM #ids WHERE k = 'lugar';

INSERT INTO dbo.IntervencionesMantenimiento (intervencion_id, equipo_id, tipo_mantenimiento, fecha_inicio, fecha_fin, registrado_por, motivo,
    reinicia_ciclo, es_retroactivo, clase, estado, origen, prioridad)
VALUES (NEWID(), @eq, 'MECANICO', '2026-06-01 08:00', '2026-06-01 12:00', @admin, N'cierre previo de prueba', 0, 0, 'PREVENTIVO', 'CERRADA', 'MANUAL', 'NORMAL');
SET @filas = N'[{"fila":2,"Orden":"9000051","Ubic":"TC-LUG-1","Equipo":"TC-CERO-1","Inicio":"15/12/2026","Ult":"20/06/2026","Texto":"trabajo","Clase":"Electrico"}]';
EXEC dbo.sp_vx_ordenes_cargar @ing, @planta, @filas, @map, N'Clase', NULL, NULL, NULL;
SELECT TOP (1) @carga = carga_id FROM dbo.CargasOrdenesMant WHERE cargado_por = @ing ORDER BY carga_id DESC;
EXEC dbo.sp_vx_ordenes_confirmar @ing, @carga;
INSERT INTO @r VALUES (N'cruce SAP: diferencia de 19 dias (> 7) deja aviso CRUCE_SAP pendiente en la Bandeja',
  CASE WHEN (SELECT COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id = @eq AND tipo = 'CRUCE_SAP' AND estado = 'PENDIENTE' AND detalle LIKE N'%9000051%') = 1
        AND EXISTS (SELECT 1 FROM dbo.vw_Bandeja WHERE equipo_id = @eq AND estado = 'PENDIENTE' AND detalle LIKE N'%9000051%') THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'cruce SAP: la orden cerrada de VERTEX no cambia',
  CASE WHEN (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE equipo_id = @eq AND estado = 'CERRADA' AND fecha_fin = '2026-06-01 12:00') = 1 THEN 1 ELSE 0 END, NULL);

ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada 20', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @ing UNIQUEIDENTIFIER, @tece UNIQUEIDENTIFIER, @tecm UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER,
        @eq UNIQUEIDENTIFIER, @planta UNIQUEIDENTIFIER, @lugar INT;
DECLARE @en INT, @em NVARCHAR(500), @carga INT, @x INT, @oid UNIQUEIDENTIFIER;
DECLARE @map NVARCHAR(MAX) = N'{"Orden":"numero_sap","Ubic":"ubicacion","Equipo":"equipo","Inicio":"fecha_programada","Ult":"fecha_ultima_sap","Texto":"descripcion"}';
DECLARE @filas NVARCHAR(MAX);
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @ing = g FROM #ids WHERE k = 'ing'; SELECT @tece = g FROM #ids WHERE k = 'tece';
SELECT @tecm = g FROM #ids WHERE k = 'tecm'; SELECT @tec = g FROM #ids WHERE k = 'tec';
SELECT @eq = g FROM #ids WHERE k = 'eq'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @lugar = n FROM #ids WHERE k = 'lugar';

INSERT INTO dbo.IntervencionesMantenimiento (intervencion_id, equipo_id, tipo_mantenimiento, fecha_inicio, fecha_fin, registrado_por, motivo,
    reinicia_ciclo, es_retroactivo, clase, estado, origen, prioridad)
VALUES (NEWID(), @eq, 'MECANICO', '2026-06-01 08:00', '2026-06-01 12:00', @admin, N'cierre previo de prueba', 0, 0, 'PREVENTIVO', 'CERRADA', 'MANUAL', 'NORMAL');
SET @filas = N'[{"fila":2,"Orden":"9000052","Ubic":"TC-LUG-1","Equipo":"TC-CERO-1","Inicio":"15/12/2026","Ult":"07/06/2026","Texto":"trabajo","Clase":"Electrico"},{"fila":3,"Orden":"9000053","Ubic":"TC-LUG-1","Equipo":"TC-CERO-1","Inicio":"15/12/2026","Ult":"08/06/2026","Texto":"trabajo","Clase":"Mecanico"}]';
EXEC dbo.sp_vx_ordenes_cargar @ing, @planta, @filas, @map, N'Clase', NULL, NULL, NULL;
SELECT TOP (1) @carga = carga_id FROM dbo.CargasOrdenesMant WHERE cargado_por = @ing ORDER BY carga_id DESC;
EXEC dbo.sp_vx_ordenes_confirmar @ing, @carga;
INSERT INTO @r VALUES (N'cruce SAP: diferencias de 6 y 7 dias (<= 7) no dejan aviso',
  CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.CambiosEstado WHERE equipo_id = @eq AND tipo = 'CRUCE_SAP') THEN 1 ELSE 0 END, NULL);

ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada 21', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @ing UNIQUEIDENTIFIER, @tece UNIQUEIDENTIFIER, @tecm UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER,
        @eq UNIQUEIDENTIFIER, @planta UNIQUEIDENTIFIER, @lugar INT;
DECLARE @en INT, @em NVARCHAR(500), @carga INT, @x INT, @oid UNIQUEIDENTIFIER;
DECLARE @map NVARCHAR(MAX) = N'{"Orden":"numero_sap","Ubic":"ubicacion","Equipo":"equipo","Inicio":"fecha_programada","Ult":"fecha_ultima_sap","Texto":"descripcion"}';
DECLARE @filas NVARCHAR(MAX);
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @ing = g FROM #ids WHERE k = 'ing'; SELECT @tece = g FROM #ids WHERE k = 'tece';
SELECT @tecm = g FROM #ids WHERE k = 'tecm'; SELECT @tec = g FROM #ids WHERE k = 'tec';
SELECT @eq = g FROM #ids WHERE k = 'eq'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @lugar = n FROM #ids WHERE k = 'lugar';
SET @filas = N'[{"fila":2,"Orden":"9000054","Ubic":"TC-LUG-1","Equipo":"TC-CERO-1","Inicio":"15/12/2026","Ult":"20/06/2026","Texto":"trabajo","Clase":"Electrico"}]';
EXEC dbo.sp_vx_ordenes_cargar @ing, @planta, @filas, @map, N'Clase', NULL, NULL, NULL;
SELECT TOP (1) @carga = carga_id FROM dbo.CargasOrdenesMant WHERE cargado_por = @ing ORDER BY carga_id DESC;
EXEC dbo.sp_vx_ordenes_confirmar @ing, @carga;
INSERT INTO @r VALUES (N'cruce SAP: sin orden cerrada que comparar no hay aviso',
  CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.CambiosEstado WHERE equipo_id = @eq AND tipo = 'CRUCE_SAP') THEN 1 ELSE 0 END, NULL);

ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada 22', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO


DECLARE @ok INT = (SELECT COUNT(*) FROM #t WHERE ok = 1), @mal INT = (SELECT COUNT(*) FROM #t WHERE ok = 0);
SELECT CASE WHEN ok = 1 THEN 'OK' ELSE 'FALLO' END AS resultado, nombre, detalle FROM #t WHERE ok = 0 ORDER BY id;
SELECT @ok AS ok, @mal AS fallos;
IF @mal > 0 THROW 51000, N'Hay pruebas que fallaron.', 1;
GO
