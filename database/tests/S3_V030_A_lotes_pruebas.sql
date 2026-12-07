SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- S3_V030_A_lotes_pruebas.sql
-- Pruebas de F07 / S3 (V030, decisiones 101-106): lote vencido (sp_vx_lotes_vencer), cierre con hora real encadenado
-- (sp_vx_produccion_lote_cerrar + sp_vx_lote_siguiente_elegir: SIGUE, ADELANTAR, NUEVO), bitacora inmutable de fechas,
-- vista de franja roja y ProduccionLoteMes (lote que cruza de mes, llenado por sp_vx_cierre_mes_archivar).
-- Solo VERTEX_PRUEBA. Cada caso crea sus datos dentro de BEGIN TRAN ... ROLLBACK (no deja nada); los casos de error van en su
-- propio lote porque los procedimientos usan XACT_ABORT. Termina con error 51000 si algo falla.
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

-- Fixture: 4 usuarios con rol, 1 CERO con inversor y estancia en una toma de la primera linea, producto y formato 60x60, otra linea
CREATE OR ALTER PROCEDURE #fx
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @pl UNIQUEIDENTIFIER = (SELECT TOP (1) planta_id FROM dbo.Plantas ORDER BY planta_num);
    DECLARE @toma_id UNIQUEIDENTIFIER, @toma_num SMALLINT, @caja UNIQUEIDENTIFIER, @ln UNIQUEIDENTIFIER;
    -- Estructura propia (2 lineas nuevas con numero libre, y caja y toma en la primera): no depende de lo que traiga la base (minada o limpia)
    DECLARE @ar UNIQUEIDENTIFIER = ISNULL((SELECT TOP (1) area_id FROM dbo.Lineas ORDER BY numero), '22222222-2222-2222-2222-222222222201');
    DECLARE @lnum TINYINT = (SELECT ISNULL(MAX(numero), 0) + 1 FROM dbo.Lineas WHERE planta_id = @pl), @otra UNIQUEIDENTIFIER = NEWID();
    SET @ln = NEWID(); SET @caja = NEWID(); SET @toma_id = NEWID();
    INSERT INTO dbo.Lineas (linea_id, area_id, codigo, nombre, planta_id, numero)
    VALUES (@ln, @ar, 'L' + CAST(@lnum AS VARCHAR(3)), N'Linea prueba V30 A', @pl, @lnum), (@otra, @ar, 'L' + CAST(@lnum + 1 AS VARCHAR(3)), N'Linea prueba V30 B', @pl, @lnum + 1);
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
        INSERT INTO dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@u, 'tv_' + @k COLLATE DATABASE_DEFAULT, N'prueba', N'tv_' + @k + N'@prueba.test', '$2b$PRUEBA');
        INSERT INTO dbo.UsuarioRoles (usuario_id, rol_id) SELECT @u, rol_id FROM dbo.Roles WHERE codigo = @rol;
        INSERT INTO #ids (k, g) VALUES (@k, @u);
        FETCH NEXT FROM c INTO @k, @rol;
    END
    CLOSE c; DEALLOCATE c;
    -- La base de pruebas ya trae un CERO minado (desde 2026-07-01) en cada toma: se usa el de la toma elegida (no se inserta nada)
    DECLARE @eq UNIQUEIDENTIFIER, @inv UNIQUEIDENTIFIER;
    SELECT @eq = h.equipo_id, @inv = h.inversor_id FROM dbo.TomaInversorHistorial h WHERE h.toma_id = @toma_id AND h.hasta IS NULL;
    IF @eq IS NULL   -- base limpia (sin minado): se crea el CERO, el inversor y la estancia como en S2_C
    BEGIN
        SET @eq = NEWID(); SET @inv = NEWID();
        INSERT INTO dbo.Equipos (equipo_id, codigo, nombre, tipo_equipo_id, perfil_id, area_id, linea_id, activo, tipo_equipo_num, planta_id)
        VALUES (@eq, 'TV-CERO-1', N'prueba', @te, @pe, @ar, @ln, 1, 1, @pl);
        INSERT INTO dbo.Inversores (inversor_id, modelo, serie, modelo_inversor_id)
        VALUES (@inv, 'GA500', 'TV-1', (SELECT TOP (1) modelo_inversor_id FROM dbo.ModelosInversor));
        INSERT INTO dbo.TomaInversorHistorial (historial_id, toma_id, inversor_id, equipo_id, desde, hasta, motivo)
        VALUES (NEWID(), @toma_id, @inv, @eq, '2026-06-01', NULL, N'prueba');
    END
    IF NOT EXISTS (SELECT 1 FROM dbo.ProduccionProductos WHERE nombre = N'Producto prueba V30') INSERT INTO dbo.ProduccionProductos (nombre) VALUES (N'Producto prueba V30');
    IF NOT EXISTS (SELECT 1 FROM dbo.ProduccionFormatos WHERE ancho_cm = 60 AND largo_cm = 60) INSERT INTO dbo.ProduccionFormatos (ancho_cm, largo_cm) VALUES (60, 60);
    INSERT INTO #ids (k, g, n) VALUES ('eq', @eq, (SELECT equipo_num FROM dbo.Equipos WHERE equipo_id = @eq)),
        ('toma', @toma_id, @toma_num), ('linea', @ln, (SELECT numero FROM dbo.Lineas WHERE linea_id = @ln)),
        ('planta', @pl, NULL), ('inv', @inv, (SELECT inversor_num FROM dbo.Inversores WHERE inversor_id = @inv)), ('caja', @caja, NULL),
        ('otra', @otra, (SELECT numero FROM dbo.Lineas WHERE linea_id = @otra)),
        ('prod', NULL, (SELECT producto_id FROM dbo.ProduccionProductos WHERE nombre = N'Producto prueba V30')),
        ('form', NULL, (SELECT formato_id FROM dbo.ProduccionFormatos WHERE ancho_cm = 60 AND largo_cm = 60));
END
GO

-- Crea un lote PROGRAMADO en la linea @lin (linea_id, numero) con su codigo; devuelve lote_id
CREATE OR ALTER PROCEDURE #mk @lin UNIQUEIDENTIFIER, @linn TINYINT, @num INT, @cod VARCHAR(20), @ini DATETIME2(0), @fin DATETIME2(0), @admin UNIQUEIDENTIFIER, @id INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    INSERT INTO dbo.ProduccionLotes (numero, codigo, producto_id, formato_id, linea, linea_id, inicio_prog, fin_prog, m2_programados, estado, carga_id, creado_por)
    SELECT @num, @cod, (SELECT n FROM #ids WHERE k = 'prod'), (SELECT n FROM #ids WHERE k = 'form'), @linn, @lin, @ini, @fin, 1000, 'PROGRAMADO', NEWID(), @admin;
    SET @id = SCOPE_IDENTITY();
END
GO

-- Escenario: lotes A (2 jul 06:00-14:00), B (14:00-22:00) y C (3 jul 06:00-14:00) en la linea 1 del fixture; A se inicia 11:00 y se
-- cierra con hora real 15:00 (instante 16:00). Lecturas de 5 min: 11:30 y 12:00 (dentro de A) y 15:30 (despues del cierre)
CREATE OR ALTER PROCEDURE #escenario
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @admin UNIQUEIDENTIFIER = (SELECT g FROM #ids WHERE k = 'admin'), @ln UNIQUEIDENTIFIER = (SELECT g FROM #ids WHERE k = 'linea'), @lnn TINYINT = (SELECT n FROM #ids WHERE k = 'linea');
    DECLARE @a INT, @b INT, @c INT, @toman SMALLINT = (SELECT n FROM #ids WHERE k = 'toma'), @invn SMALLINT = (SELECT n FROM #ids WHERE k = 'inv'), @eqn SMALLINT = (SELECT n FROM #ids WHERE k = 'eq');
    EXEC #mk @ln, @lnn, 93001, 'TV-A', '2026-07-02 06:00', '2026-07-02 14:00', @admin, @a OUTPUT;
    EXEC #mk @ln, @lnn, 93002, 'TV-B', '2026-07-02 14:00', '2026-07-02 22:00', @admin, @b OUTPUT;
    EXEC #mk @ln, @lnn, 93003, 'TV-C', '2026-07-03 06:00', '2026-07-03 14:00', @admin, @c OUTPUT;
    INSERT INTO dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, energia_wh)
    VALUES ('2026-07-02 11:30', @toman, @invn, @eqn, 300, 1, 5, 1, 0, 0, 1, 1, 1000), ('2026-07-02 12:00', @toman, @invn, @eqn, 300, 0, 5, 1, 0, 0, 1, 1, 1000),
           ('2026-07-02 15:30', @toman, @invn, @eqn, 300, 0, 5, 1, 0, 0, 1, 1, 1000);
    EXEC dbo.sp_vx_produccion_lote_accion @admin, @a, 'INICIAR', N'inicio de la produccion', NULL, NULL, NULL, NULL, NULL, '2026-07-02 11:00';
    EXEC dbo.sp_vx_produccion_lote_cerrar @admin, @a, 100, 10, 5, @instante = '2026-07-02 16:00', @fin_real = '2026-07-02 15:00';
    INSERT INTO #ids (k, n) VALUES ('A', @a), ('B', @b), ('C', @c);
END
GO
DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @otra UNIQUEIDENTIFIER, @otran TINYINT;
DECLARE @en INT, @em NVARCHAR(500), @A INT, @B INT, @C INT, @c1 BIT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @otra = g, @otran = n FROM #ids WHERE k = 'otra';
DECLARE @s INT;
EXEC #mk @linea, @lineanum, 93001, 'TV-A', '2026-07-02 06:00', '2026-07-02 18:00', @admin, @A OUTPUT;
EXEC dbo.sp_vx_produccion_lote_accion @admin, @A, 'INICIAR', N'inicio de la produccion', NULL, NULL, NULL, NULL, NULL, '2026-07-02 11:00';
UPDATE dbo.ProduccionLotes SET fin_vigente = '2026-07-02 21:00' WHERE lote_id = @A;
EXEC dbo.sp_vx_lotes_vencer @instante = '2026-07-02 19:30', @selladas = @s OUTPUT;
INSERT INTO @r VALUES (N'vencer: con fin vigente futuro (21:00) no sella', CASE WHEN (@s = 0 AND (SELECT fin_abierto_en FROM dbo.ProduccionLotes WHERE lote_id = @A) IS NULL) THEN 1 ELSE 0 END, NULL);
UPDATE dbo.ProduccionLotes SET fin_vigente = NULL WHERE lote_id = @A;
EXEC dbo.sp_vx_lotes_vencer @instante = '2026-07-02 17:00', @selladas = @s OUTPUT;
INSERT INTO @r VALUES (N'vencer: antes del fin programado no sella', CASE WHEN (@s = 0 AND (SELECT fin_abierto_en FROM dbo.ProduccionLotes WHERE lote_id = @A) IS NULL) THEN 1 ELSE 0 END, NULL);
EXEC dbo.sp_vx_lotes_vencer @instante = '2026-07-02 19:30', @selladas = @s OUTPUT;
INSERT INTO @r VALUES (N'vencer: pasado el fin sella fin_abierto_en una vez', CASE WHEN ((SELECT COUNT(*) FROM dbo.ProduccionLotes WHERE lote_id = @A AND fin_abierto_en = '2026-07-02 19:30' AND estado = 'EN_PROCESO') = 1 AND @s >= 1) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'vencer: escribe FIN_ABIERTO (SISTEMA, sin persona)', CASE WHEN ((SELECT COUNT(*) FROM dbo.ProduccionLoteFechas WHERE lote_id = @A AND campo = 'FIN_ABIERTO' AND origen = 'SISTEMA' AND cambiado_por IS NULL AND despues = '2026-07-02 19:30' AND antes IS NULL) = 1) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'vencer: audita PROD_LOTE_VENCER', CASE WHEN ((SELECT COUNT(*) FROM dbo.Auditoria WHERE accion = 'PROD_LOTE_VENCER' AND entidad_id = 'TV-A') = 1) THEN 1 ELSE 0 END, NULL);
EXEC dbo.sp_vx_lotes_vencer @instante = '2026-07-02 20:00', @selladas = @s OUTPUT;
INSERT INTO @r VALUES (N'vencer: la segunda vuelta no hace nada (idempotente)', CASE WHEN (@s = 0 AND (SELECT fin_abierto_en FROM dbo.ProduccionLotes WHERE lote_id = @A) = '2026-07-02 19:30' AND (SELECT COUNT(*) FROM dbo.ProduccionLoteFechas WHERE lote_id = @A AND campo = 'FIN_ABIERTO') = 1 AND (SELECT COUNT(*) FROM dbo.Auditoria WHERE accion = 'PROD_LOTE_VENCER' AND entidad_id = 'TV-A') = 1) THEN 1 ELSE 0 END, NULL);
UPDATE dbo.ProduccionLotes SET fin_abierto_en = NULL WHERE lote_id = @A;
EXEC dbo.sp_vx_produccion_horas_confirmar '2026-07-02 23:00';
INSERT INTO @r VALUES (N'vencer: la vuelta de 5 min (horas_confirmar) lo llama', CASE WHEN ((SELECT fin_abierto_en FROM dbo.ProduccionLotes WHERE lote_id = @A) = '2026-07-02 23:00') THEN 1 ELSE 0 END, NULL);

IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada: vencer', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @otra UNIQUEIDENTIFIER, @otran TINYINT;
DECLARE @en INT, @em NVARCHAR(500), @A INT, @B INT, @C INT, @c1 BIT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @otra = g, @otran = n FROM #ids WHERE k = 'otra';
EXEC #escenario;
SELECT @A = n FROM #ids WHERE k = 'A'; SELECT @B = n FROM #ids WHERE k = 'B'; SELECT @C = n FROM #ids WHERE k = 'C';
SELECT @c1 = CASE WHEN estado = 'TERMINADO' AND fin_real = '2026-07-02 15:00' AND inicio_real = '2026-07-02 11:00' AND inicio_prog = '2026-07-02 06:00' AND fin_prog = '2026-07-02 14:00' THEN 1 ELSE 0 END FROM dbo.ProduccionLotes WHERE lote_id = @A;
INSERT INTO @r VALUES (N'cierre: A queda TERMINADO con fin_real e inicio_real (plan intacto)', @c1, NULL);
INSERT INTO @r VALUES (N'cierre: el tramo de A se cierra en fin_real con fuente CIERRE y queda sellado', CASE WHEN (EXISTS (SELECT 1 FROM dbo.ProduccionTramos WHERE lote_id = @A AND numero = 1 AND fin_real = '2026-07-02 15:00' AND fin_fuente = 'CIERRE' AND cierre_tipo = 'FINALIZAR' AND sellado_en IS NOT NULL AND hash IS NOT NULL AND inicio_real = '2026-07-02 11:00')) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'cierre: kWh de A hasta fin_real (11:30 y 12:00 = 2, sin la lectura de 15:30)', CASE WHEN ((SELECT kwh FROM dbo.ProduccionTramos WHERE lote_id = @A AND numero = 1) = 2.000) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'cierre: FIN_REAL (PERSONA, DIGITADO) e INICIO_REAL (SISTEMA) en la bitacora', CASE WHEN (EXISTS (SELECT 1 FROM dbo.ProduccionLoteFechas WHERE lote_id = @A AND campo = 'FIN_REAL' AND origen = 'PERSONA' AND fuente = 'DIGITADO' AND cambiado_por = @admin AND despues = '2026-07-02 15:00') AND EXISTS (SELECT 1 FROM dbo.ProduccionLoteFechas WHERE lote_id = @A AND campo = 'INICIO_REAL' AND origen = 'SISTEMA' AND despues = '2026-07-02 11:00')) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'cierre: sigue el cierre normal (version 1 con kWh 2)', CASE WHEN (EXISTS (SELECT 1 FROM dbo.ProduccionLoteCierre WHERE lote_id = @A AND version = 1 AND kwh_ceros = 2.000)) THEN 1 ELSE 0 END, NULL);
EXEC dbo.sp_vx_lote_siguiente_elegir @admin, @A, 'SIGUE', @instante = '2026-07-02 16:00';
INSERT INTO @r VALUES (N'SIGUE: B arranca EN_PROCESO con inicio_real = fin_real de A', CASE WHEN (EXISTS (SELECT 1 FROM dbo.ProduccionLotes WHERE lote_id = @B AND estado = 'EN_PROCESO' AND inicio_real = '2026-07-02 15:00' AND adelantado = 0 AND origen_lote = 'PROGRAMA')) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'SIGUE: el tramo de B nace abierto en ese instante (fuente CIERRE)', CASE WHEN (EXISTS (SELECT 1 FROM dbo.ProduccionTramos WHERE lote_id = @B AND numero = 1 AND inicio_real = '2026-07-02 15:00' AND inicio_fuente = 'CIERRE' AND cierre_clic IS NULL AND sellado_en IS NULL)) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'SIGUE: nunca hay hueco (fin_real de A = inicio_real de B)', CASE WHEN ((SELECT fin_real FROM dbo.ProduccionLotes WHERE lote_id = @A) = (SELECT inicio_real FROM dbo.ProduccionLotes WHERE lote_id = @B)) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'SIGUE: lo leido desde fin_real pasa a B (kWh vivo de B = 1, lectura de 15:30)', CASE WHEN ((SELECT kwh FROM dbo.fn_vx_produccion_tramo_resumen((SELECT tramo_id FROM dbo.ProduccionTramos WHERE lote_id = @B AND numero = 1))) = 1.000) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'SIGUE: B toma inicio vigente 15:00 y fin vigente 23:00 (duracion estimada 8 h)', CASE WHEN (EXISTS (SELECT 1 FROM dbo.ProduccionLotes WHERE lote_id = @B AND inicio_vigente = '2026-07-02 15:00' AND fin_vigente = '2026-07-02 23:00' AND inicio_prog = '2026-07-02 14:00' AND fin_prog = '2026-07-02 22:00')) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'SIGUE: C se desplaza en cadena (conserva el hueco de 8 h): 3 jul 07:00 a 15:00', CASE WHEN (EXISTS (SELECT 1 FROM dbo.ProduccionLotes WHERE lote_id = @C AND estado = 'PROGRAMADO' AND inicio_vigente = '2026-07-03 07:00' AND fin_vigente = '2026-07-03 15:00' AND inicio_prog = '2026-07-03 06:00' AND fin_prog = '2026-07-03 14:00')) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'SIGUE: cada cambio de fecha va a la bitacora (SISTEMA); inicio real de B (PERSONA)', CASE WHEN (EXISTS (SELECT 1 FROM dbo.ProduccionLoteFechas WHERE lote_id = @C AND campo = 'INICIO_VIGENTE' AND origen = 'SISTEMA' AND antes = '2026-07-03 06:00' AND despues = '2026-07-03 07:00') AND EXISTS (SELECT 1 FROM dbo.ProduccionLoteFechas WHERE lote_id = @B AND campo = 'FIN_VIGENTE' AND origen = 'SISTEMA' AND antes = '2026-07-02 22:00' AND despues = '2026-07-02 23:00') AND EXISTS (SELECT 1 FROM dbo.ProduccionLoteFechas WHERE lote_id = @B AND campo = 'INICIO_REAL' AND origen = 'PERSONA' AND cambiado_por = @admin)) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'SIGUE: audita PROD_LOTE_SIGUIENTE', CASE WHEN ((SELECT COUNT(*) FROM dbo.Auditoria WHERE accion = 'PROD_LOTE_SIGUIENTE' AND entidad_id = 'TV-B' AND resultado = 'EXITO') = 1) THEN 1 ELSE 0 END, NULL);

IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada: cierre encadenado y SIGUE', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @otra UNIQUEIDENTIFIER, @otran TINYINT;
DECLARE @en INT, @em NVARCHAR(500), @A INT, @B INT, @C INT, @c1 BIT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @otra = g, @otran = n FROM #ids WHERE k = 'otra';
EXEC #escenario;
SELECT @A = n FROM #ids WHERE k = 'A'; SELECT @B = n FROM #ids WHERE k = 'B'; SELECT @C = n FROM #ids WHERE k = 'C';
EXEC dbo.sp_vx_lote_siguiente_elegir @admin, @A, 'ADELANTAR', @lote_id = @C, @instante = '2026-07-02 16:00';
INSERT INTO @r VALUES (N'ADELANTAR: C arranca en fin_real de A y queda adelantado = 1', CASE WHEN (EXISTS (SELECT 1 FROM dbo.ProduccionLotes WHERE lote_id = @C AND estado = 'EN_PROCESO' AND inicio_real = '2026-07-02 15:00' AND adelantado = 1 AND inicio_vigente = '2026-07-02 15:00' AND fin_vigente = '2026-07-02 23:00')) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'ADELANTAR: su tramo 1 abre en ese instante (CIERRE)', CASE WHEN (EXISTS (SELECT 1 FROM dbo.ProduccionTramos WHERE lote_id = @C AND numero = 1 AND inicio_real = '2026-07-02 15:00' AND inicio_fuente = 'CIERRE' AND cierre_clic IS NULL)) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'ADELANTAR: B (el saltado) se reprograma despues de C: 23:00 a 3 jul 07:00', CASE WHEN (EXISTS (SELECT 1 FROM dbo.ProduccionLotes WHERE lote_id = @B AND estado = 'PROGRAMADO' AND inicio_vigente = '2026-07-02 23:00' AND fin_vigente = '2026-07-03 07:00' AND inicio_prog = '2026-07-02 14:00' AND fin_prog = '2026-07-02 22:00')) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'ADELANTAR: la bitacora tiene los cambios de B (SISTEMA)', CASE WHEN (EXISTS (SELECT 1 FROM dbo.ProduccionLoteFechas WHERE lote_id = @B AND campo = 'INICIO_VIGENTE' AND origen = 'SISTEMA' AND despues = '2026-07-02 23:00')) THEN 1 ELSE 0 END, NULL);

IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada: ADELANTAR', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @otra UNIQUEIDENTIFIER, @otran TINYINT;
DECLARE @en INT, @em NVARCHAR(500), @A INT, @B INT, @C INT, @c1 BIT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @otra = g, @otran = n FROM #ids WHERE k = 'otra';
EXEC #escenario;
SELECT @A = n FROM #ids WHERE k = 'A'; SELECT @B = n FROM #ids WHERE k = 'B'; SELECT @C = n FROM #ids WHERE k = 'C';
DECLARE @prod INT = (SELECT n FROM #ids WHERE k = 'prod'), @form INT = (SELECT n FROM #ids WHERE k = 'form'), @nuevo INT;
EXEC dbo.sp_vx_lote_siguiente_elegir @admin, @A, 'NUEVO', @producto_id = @prod, @formato_id = @form, @motivo = N'pedido urgente', @instante = '2026-07-02 16:00', @m2_programados = 500;
SELECT @nuevo = lote_id FROM dbo.ProduccionLotes WHERE linea_id = @linea AND origen_lote = 'FUERA_PROGRAMA';
INSERT INTO @r VALUES (N'NUEVO: crea un lote FUERA_PROGRAMA EN_PROCESO sin programa, inicio_real = fin_real de A', CASE WHEN (EXISTS (SELECT 1 FROM dbo.ProduccionLotes WHERE lote_id = @nuevo AND estado = 'EN_PROCESO' AND origen_lote = 'FUERA_PROGRAMA' AND programa_id IS NULL AND inicio_real = '2026-07-02 15:00' AND producto_id = @prod AND formato_id = @form AND m2_programados = 500 AND inicio_prog = '2026-07-02 15:00' AND fin_prog = '2026-07-02 23:00')) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'NUEVO: su tramo 1 abre en fin_real (CIERRE)', CASE WHEN (EXISTS (SELECT 1 FROM dbo.ProduccionTramos WHERE lote_id = @nuevo AND numero = 1 AND inicio_real = '2026-07-02 15:00' AND inicio_fuente = 'CIERRE' AND cierre_clic IS NULL)) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'NUEVO: los lotes del programa se desplazan despues (B 23:00-7:00; C 3 jul 15:00-23:00)', CASE WHEN (EXISTS (SELECT 1 FROM dbo.ProduccionLotes WHERE lote_id = @B AND inicio_vigente = '2026-07-02 23:00' AND fin_vigente = '2026-07-03 07:00') AND EXISTS (SELECT 1 FROM dbo.ProduccionLotes WHERE lote_id = @C AND inicio_vigente = '2026-07-03 15:00' AND fin_vigente = '2026-07-03 23:00')) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'NUEVO: audita PROD_LOTE_SIGUIENTE y la bitacora trae INICIO_REAL del nuevo', CASE WHEN ((SELECT COUNT(*) FROM dbo.Auditoria WHERE accion = 'PROD_LOTE_SIGUIENTE') = 1 AND EXISTS (SELECT 1 FROM dbo.ProduccionLoteFechas WHERE lote_id = @nuevo AND campo = 'INICIO_REAL' AND despues = '2026-07-02 15:00')) THEN 1 ELSE 0 END, NULL);

IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada: NUEVO', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @otra UNIQUEIDENTIFIER, @otran TINYINT;
DECLARE @en INT, @em NVARCHAR(500), @A INT, @B INT, @C INT, @c1 BIT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @otra = g, @otran = n FROM #ids WHERE k = 'otra';
EXEC #mk @linea, @lineanum, 93001, 'TV-A', '2026-07-02 06:00', '2026-07-02 14:00', @admin, @A OUTPUT;
EXEC dbo.sp_vx_produccion_lote_accion @admin, @A, 'INICIAR', N'inicio de la produccion', NULL, NULL, NULL, NULL, NULL, '2026-07-02 11:00';
BEGIN TRY
EXEC dbo.sp_vx_produccion_lote_cerrar @tec, @A, 1, 1, 1, @instante = '2026-07-02 16:00', @fin_real = '2026-07-02 15:00';
 INSERT INTO @r VALUES (N'cerrar con hora real: tecnico sin permiso (50403)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'cerrar con hora real: tecnico sin permiso (50403)', CASE WHEN @en = 50403 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH

IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada: rol cerrar tecnico', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @otra UNIQUEIDENTIFIER, @otran TINYINT;
DECLARE @en INT, @em NVARCHAR(500), @A INT, @B INT, @C INT, @c1 BIT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @otra = g, @otran = n FROM #ids WHERE k = 'otra';
EXEC #mk @linea, @lineanum, 93001, 'TV-A', '2026-07-02 06:00', '2026-07-02 14:00', @admin, @A OUTPUT;
EXEC dbo.sp_vx_produccion_lote_accion @admin, @A, 'INICIAR', N'inicio de la produccion', NULL, NULL, NULL, NULL, NULL, '2026-07-02 11:00';
BEGIN TRY
EXEC dbo.sp_vx_produccion_lote_cerrar @cons, @A, 1, 1, 1, @instante = '2026-07-02 16:00', @fin_real = '2026-07-02 15:00';
 INSERT INTO @r VALUES (N'cerrar: rol CONSULTA sin permiso (50403)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'cerrar: rol CONSULTA sin permiso (50403)', CASE WHEN @en = 50403 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH

IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada: rol cerrar consulta', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @otra UNIQUEIDENTIFIER, @otran TINYINT;
DECLARE @en INT, @em NVARCHAR(500), @A INT, @B INT, @C INT, @c1 BIT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @otra = g, @otran = n FROM #ids WHERE k = 'otra';
EXEC #escenario;
SELECT @A = n FROM #ids WHERE k = 'A'; SELECT @B = n FROM #ids WHERE k = 'B'; SELECT @C = n FROM #ids WHERE k = 'C';
BEGIN TRY
EXEC dbo.sp_vx_lote_siguiente_elegir @tec, @A, 'SIGUE', @instante = '2026-07-02 16:00';
 INSERT INTO @r VALUES (N'siguiente_elegir: tecnico sin permiso (50403)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'siguiente_elegir: tecnico sin permiso (50403)', CASE WHEN @en = 50403 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH

IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada: rol elegir', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @otra UNIQUEIDENTIFIER, @otran TINYINT;
DECLARE @en INT, @em NVARCHAR(500), @A INT, @B INT, @C INT, @c1 BIT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @otra = g, @otran = n FROM #ids WHERE k = 'otra';
EXEC #mk @linea, @lineanum, 93001, 'TV-A', '2026-07-02 06:00', '2026-07-02 14:00', @admin, @A OUTPUT;
EXEC dbo.sp_vx_produccion_lote_accion @admin, @A, 'INICIAR', N'inicio de la produccion', NULL, NULL, NULL, NULL, NULL, '2026-07-02 11:00';
BEGIN TRY
EXEC dbo.sp_vx_produccion_lote_cerrar @admin, @A, 1, 1, 1, @instante = '2026-07-02 16:00', @fin_real = '2026-07-02 15:00', @fuente = 'DETECTADO';
 INSERT INTO @r VALUES (N'cerrar: fuente DETECTADO reservada (50400)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'cerrar: fuente DETECTADO reservada (50400)', CASE WHEN @en = 50400 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH

IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada: detectado', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @otra UNIQUEIDENTIFIER, @otran TINYINT;
DECLARE @en INT, @em NVARCHAR(500), @A INT, @B INT, @C INT, @c1 BIT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @otra = g, @otran = n FROM #ids WHERE k = 'otra';
EXEC #mk @linea, @lineanum, 93001, 'TV-A', '2026-07-02 06:00', '2026-07-02 14:00', @admin, @A OUTPUT;
EXEC dbo.sp_vx_produccion_lote_accion @admin, @A, 'INICIAR', N'inicio de la produccion', NULL, NULL, NULL, NULL, NULL, '2026-07-02 11:00';
BEGIN TRY
EXEC dbo.sp_vx_produccion_lote_cerrar @admin, @A, 1, 1, 1, @instante = '2026-07-02 16:00', @fin_real = '2026-07-02 17:00';
 INSERT INTO @r VALUES (N'cerrar: fin_real en el futuro (50400)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'cerrar: fin_real en el futuro (50400)', CASE WHEN @en = 50400 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH

IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada: futuro', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @otra UNIQUEIDENTIFIER, @otran TINYINT;
DECLARE @en INT, @em NVARCHAR(500), @A INT, @B INT, @C INT, @c1 BIT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @otra = g, @otran = n FROM #ids WHERE k = 'otra';
EXEC #mk @linea, @lineanum, 93001, 'TV-A', '2026-07-02 06:00', '2026-07-02 14:00', @admin, @A OUTPUT;
EXEC dbo.sp_vx_produccion_lote_accion @admin, @A, 'INICIAR', N'inicio de la produccion', NULL, NULL, NULL, NULL, NULL, '2026-07-02 11:00';
BEGIN TRY
EXEC dbo.sp_vx_produccion_lote_cerrar @admin, @A, 1, 1, 1, @instante = '2026-07-02 16:00', @fin_real = '2026-07-02 10:00';
 INSERT INTO @r VALUES (N'cerrar: fin_real anterior al inicio del lote (50400)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'cerrar: fin_real anterior al inicio del lote (50400)', CASE WHEN @en = 50400 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH

IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada: anterior', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @otra UNIQUEIDENTIFIER, @otran TINYINT;
DECLARE @en INT, @em NVARCHAR(500), @A INT, @B INT, @C INT, @c1 BIT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @otra = g, @otran = n FROM #ids WHERE k = 'otra';
EXEC #mk @linea, @lineanum, 93001, 'TV-A', '2026-07-02 06:00', '2026-07-02 14:00', @admin, @A OUTPUT;
EXEC dbo.sp_vx_produccion_lote_accion @admin, @A, 'INICIAR', N'inicio de la produccion', NULL, NULL, NULL, NULL, NULL, '2026-07-02 11:00';
EXEC dbo.sp_vx_produccion_lote_accion @admin, @A, 'FINALIZAR', N'fin de la produccion', NULL, NULL, NULL, NULL, NULL, '2026-07-02 14:00';
BEGIN TRY
EXEC dbo.sp_vx_lote_siguiente_elegir @admin, @A, 'SIGUE', @instante = '2026-07-02 16:00';
 INSERT INTO @r VALUES (N'siguiente_elegir: A sin fin_real (50409)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'siguiente_elegir: A sin fin_real (50409)', CASE WHEN @en = 50409 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH

IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada: sin fin_real', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @otra UNIQUEIDENTIFIER, @otran TINYINT;
DECLARE @en INT, @em NVARCHAR(500), @A INT, @B INT, @C INT, @c1 BIT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @otra = g, @otran = n FROM #ids WHERE k = 'otra';
EXEC #escenario;
SELECT @A = n FROM #ids WHERE k = 'A'; SELECT @B = n FROM #ids WHERE k = 'B'; SELECT @C = n FROM #ids WHERE k = 'C';
DECLARE @X INT;
EXEC #mk @otra, @otran, 93004, 'TV-X', '2026-07-02 14:00', '2026-07-02 22:00', @admin, @X OUTPUT;
BEGIN TRY
EXEC dbo.sp_vx_lote_siguiente_elegir @admin, @A, 'ADELANTAR', @lote_id = @X, @instante = '2026-07-02 16:00';
 INSERT INTO @r VALUES (N'siguiente_elegir: B de otra linea (50409)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'siguiente_elegir: B de otra linea (50409)', CASE WHEN @en = 50409 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH

IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada: otra linea', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @otra UNIQUEIDENTIFIER, @otran TINYINT;
DECLARE @en INT, @em NVARCHAR(500), @A INT, @B INT, @C INT, @c1 BIT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @otra = g, @otran = n FROM #ids WHERE k = 'otra';
EXEC #escenario;
SELECT @A = n FROM #ids WHERE k = 'A'; SELECT @B = n FROM #ids WHERE k = 'B'; SELECT @C = n FROM #ids WHERE k = 'C';
BEGIN TRY
EXEC dbo.sp_vx_lote_siguiente_elegir @admin, @A, 'ADELANTAR', @lote_id = @A, @instante = '2026-07-02 16:00';
 INSERT INTO @r VALUES (N'siguiente_elegir: B en otro estado (A ya TERMINADO) (50409)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'siguiente_elegir: B en otro estado (A ya TERMINADO) (50409)', CASE WHEN @en = 50409 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH

IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada: otro estado', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @otra UNIQUEIDENTIFIER, @otran TINYINT;
DECLARE @en INT, @em NVARCHAR(500), @A INT, @B INT, @C INT, @c1 BIT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @otra = g, @otran = n FROM #ids WHERE k = 'otra';
EXEC #escenario;
SELECT @A = n FROM #ids WHERE k = 'A'; SELECT @B = n FROM #ids WHERE k = 'B'; SELECT @C = n FROM #ids WHERE k = 'C';
BEGIN TRY
EXEC dbo.sp_vx_lote_siguiente_elegir @admin, @A, 'OTRO', @instante = '2026-07-02 16:00';
 INSERT INTO @r VALUES (N'siguiente_elegir: modo invalido (50400)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'siguiente_elegir: modo invalido (50400)', CASE WHEN @en = 50400 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH

IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada: modo', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @otra UNIQUEIDENTIFIER, @otran TINYINT;
DECLARE @en INT, @em NVARCHAR(500), @A INT, @B INT, @C INT, @c1 BIT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @otra = g, @otran = n FROM #ids WHERE k = 'otra';
EXEC #escenario;
SELECT @A = n FROM #ids WHERE k = 'A'; SELECT @B = n FROM #ids WHERE k = 'B'; SELECT @C = n FROM #ids WHERE k = 'C';
EXEC dbo.sp_vx_lote_siguiente_elegir @admin, @A, 'SIGUE', @instante = '2026-07-02 16:00';
BEGIN TRY
EXEC dbo.sp_vx_lote_siguiente_elegir @admin, @A, 'ADELANTAR', @lote_id = @C, @instante = '2026-07-02 16:30';
 INSERT INTO @r VALUES (N'siguiente_elegir: el cierre ya tiene su siguiente (50409)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'siguiente_elegir: el cierre ya tiene su siguiente (50409)', CASE WHEN @en = 50409 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH

IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada: doble', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @otra UNIQUEIDENTIFIER, @otran TINYINT;
DECLARE @en INT, @em NVARCHAR(500), @A INT, @B INT, @C INT, @c1 BIT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @otra = g, @otran = n FROM #ids WHERE k = 'otra';
EXEC #escenario;
SELECT @A = n FROM #ids WHERE k = 'A'; SELECT @B = n FROM #ids WHERE k = 'B'; SELECT @C = n FROM #ids WHERE k = 'C';
BEGIN TRY
UPDATE dbo.ProduccionLoteFechas SET motivo = N'cambiado' WHERE lote_id = @A;
 INSERT INTO @r VALUES (N'bitacora de fechas: UPDATE no se permite (50400)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'bitacora de fechas: UPDATE no se permite (50400)', CASE WHEN @en = 50400 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH

IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada: inmutable upd', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @otra UNIQUEIDENTIFIER, @otran TINYINT;
DECLARE @en INT, @em NVARCHAR(500), @A INT, @B INT, @C INT, @c1 BIT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @otra = g, @otran = n FROM #ids WHERE k = 'otra';
EXEC #escenario;
SELECT @A = n FROM #ids WHERE k = 'A'; SELECT @B = n FROM #ids WHERE k = 'B'; SELECT @C = n FROM #ids WHERE k = 'C';
BEGIN TRY
DELETE FROM dbo.ProduccionLoteFechas WHERE lote_id = @A;
 INSERT INTO @r VALUES (N'bitacora de fechas: DELETE no se permite (50400)', 0, N'no fallo');
END TRY
BEGIN CATCH
 SELECT @en = ERROR_NUMBER(), @em = ERROR_MESSAGE();
 INSERT INTO @r VALUES (N'bitacora de fechas: DELETE no se permite (50400)', CASE WHEN @en = 50400 THEN 1 ELSE 0 END, CONCAT(@en, N': ', @em));
END CATCH

IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada: inmutable del', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @otra UNIQUEIDENTIFIER, @otran TINYINT;
DECLARE @en INT, @em NVARCHAR(500), @A INT, @B INT, @C INT, @c1 BIT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @otra = g, @otran = n FROM #ids WHERE k = 'otra';
DECLARE @X INT, @pv UNIQUEIDENTIFIER = (SELECT variable_id FROM dbo.Variables WHERE codigo = 'PIEZAS');
EXEC #mk @linea, @lineanum, 93001, 'TV-A', '2026-07-02 06:00', '2026-07-02 18:00', @admin, @A OUTPUT;
EXEC #mk @otra, @otran, 93004, 'TV-X', '2026-07-02 06:00', '2026-07-02 18:00', @admin, @X OUTPUT;
EXEC dbo.sp_vx_produccion_lote_accion @admin, @A, 'INICIAR', N'inicio de la produccion', NULL, NULL, NULL, NULL, NULL, '2026-07-02 11:00';
EXEC dbo.sp_vx_produccion_lote_accion @admin, @X, 'INICIAR', N'inicio de la produccion', NULL, NULL, NULL, NULL, NULL, '2026-07-02 11:00';
UPDATE dbo.ProduccionLotes SET fin_vigente = '2099-01-01' WHERE lote_id = @X;
EXEC dbo.sp_vx_produccion_horas_confirmar '2026-07-02 12:00';
INSERT INTO dbo.Mediciones (variable_id, equipo_id, valor, unidad, event_time, provenance)
VALUES (@pv, @eq, 100, 'u', '2026-07-02 12:00', 'SIMULADA'), (@pv, @eq, 50, 'u', '2026-07-02 13:00', 'SIMULADA');
INSERT INTO @r VALUES (N'franja roja: lista el lote EN_PROCESO vencido, desde su fin programado', CASE WHEN (EXISTS (SELECT 1 FROM dbo.vw_LotesFranjaRoja WHERE lote_id = @A AND franja_desde = '2026-07-02 18:00' AND fin_vigente = '2026-07-02 18:00' AND minutos_vencido > 0)) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'franja roja: m2 parciales = piezas x area del formato (piezas del tramo vivo, area 0,36)', CASE WHEN (EXISTS (SELECT 1 FROM dbo.vw_LotesFranjaRoja v WHERE v.lote_id = @A AND v.piezas >= 150 AND v.area_m2 = 0.36 AND v.m2_parciales = CAST(v.piezas * 0.36 AS DECIMAL(14, 4)) AND v.piezas = (SELECT r.piezas_prom FROM dbo.ProduccionTramos t CROSS APPLY dbo.fn_vx_produccion_tramo_resumen(t.tramo_id) r WHERE t.lote_id = @A))) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'franja roja: un lote con fin vigente futuro no sale', CASE WHEN (NOT EXISTS (SELECT 1 FROM dbo.vw_LotesFranjaRoja WHERE lote_id = @X)) THEN 1 ELSE 0 END, NULL);
UPDATE dbo.ProduccionLotes SET fin_vigente = '2026-07-02 20:00' WHERE lote_id = @A;
INSERT INTO @r VALUES (N'franja roja: el fin vigente manda sobre el programado', CASE WHEN (EXISTS (SELECT 1 FROM dbo.vw_LotesFranjaRoja WHERE lote_id = @A AND franja_desde = '2026-07-02 20:00')) THEN 1 ELSE 0 END, NULL);
EXEC dbo.sp_vx_produccion_lote_cerrar @admin, @A, 1, 1, 1, @instante = '2026-07-02 21:00', @fin_real = '2026-07-02 20:30';
INSERT INTO @r VALUES (N'franja roja: al cerrar el lote deja de salir', CASE WHEN (NOT EXISTS (SELECT 1 FROM dbo.vw_LotesFranjaRoja WHERE lote_id = @A)) THEN 1 ELSE 0 END, NULL);

IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada: franja roja', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @admin UNIQUEIDENTIFIER, @dir UNIQUEIDENTIFIER, @tec UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @eq UNIQUEIDENTIFIER, @eqn SMALLINT,
        @toma UNIQUEIDENTIFIER, @toman SMALLINT, @linea UNIQUEIDENTIFIER, @lineanum TINYINT, @planta UNIQUEIDENTIFIER, @otra UNIQUEIDENTIFIER, @otran TINYINT;
DECLARE @en INT, @em NVARCHAR(500), @A INT, @B INT, @C INT, @c1 BIT;
BEGIN TRY
BEGIN TRAN;
EXEC #fx;
SELECT @admin = g FROM #ids WHERE k = 'admin'; SELECT @dir = g FROM #ids WHERE k = 'dir'; SELECT @tec = g FROM #ids WHERE k = 'tec'; SELECT @cons = g FROM #ids WHERE k = 'cons';
SELECT @eq = g, @eqn = n FROM #ids WHERE k = 'eq'; SELECT @toma = g, @toman = n FROM #ids WHERE k = 'toma';
SELECT @linea = g, @lineanum = n FROM #ids WHERE k = 'linea'; SELECT @planta = g FROM #ids WHERE k = 'planta'; SELECT @otra = g, @otran = n FROM #ids WHERE k = 'otra';
DECLARE @pv UNIQUEIDENTIFIER = (SELECT variable_id FROM dbo.Variables WHERE codigo = 'PIEZAS'), @invn SMALLINT = (SELECT n FROM #ids WHERE k = 'inv');
DECLARE @mes DATE, @arch INT, @tot BIGINT, @h BINARY(32), @d VARCHAR(8), @cop DECIMAL(10, 2);
EXEC #mk @linea, @lineanum, 93001, 'TV-A', '2026-08-31 18:00', '2026-09-01 06:00', @admin, @A OUTPUT;
INSERT INTO dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, energia_wh)
VALUES ('2026-08-31 22:00', @toman, @invn, @eqn, 300, 1, 5, 1, 0, 0, 1, 1, 1000), ('2026-09-01 02:00', @toman, @invn, @eqn, 300, 0, 5, 1, 0, 0, 1, 1, 3000);
INSERT INTO dbo.Mediciones (variable_id, equipo_id, valor, unidad, event_time, provenance)
VALUES (@pv, @eq, 80, 'u', '2026-08-31 22:00', 'SIMULADA'), (@pv, @eq, 40, 'u', '2026-09-01 01:00', 'SIMULADA');
EXEC dbo.sp_vx_produccion_lote_accion @admin, @A, 'INICIAR', N'inicio de la produccion', NULL, NULL, NULL, NULL, NULL, '2026-08-31 20:00';
EXEC dbo.sp_vx_produccion_lote_cerrar @admin, @A, 1, 1, 1, @instante = '2026-09-01 05:00', @fin_real = '2026-09-01 04:00';
SELECT @cop = cop_kwh FROM dbo.TarifasEnergia te JOIN dbo.CatalogosValores cv ON cv.valor_id = te.franja_valor_id AND cv.codigo = 'UNICA' AND cv.catalogo = 'FRANJA_TARIFA'
  WHERE te.planta_id = @planta AND te.desde <= '2026-08-31' AND (te.hasta IS NULL OR te.hasta >= '2026-08-01');
DECLARE @meses TABLE (mes DATE);
INSERT INTO @meses VALUES ('2026-08-01'), ('2026-09-01');
DECLARE @dst TABLE (d VARCHAR(8));
WHILE EXISTS (SELECT 1 FROM @meses)
BEGIN
    SELECT TOP (1) @mes = mes FROM @meses ORDER BY mes;
    DELETE FROM @meses WHERE mes = @mes;
    EXEC dbo.sp_vx_compilacion_mensual @mes = @mes, @silencioso = 1;
    SELECT @tot = total FROM dbo.fn_vx_detalle_filas_mes(@mes);
    SET @h = HASHBYTES('SHA2_256', CONVERT(VARCHAR(10), @mes, 126));
    EXEC dbo.sp_vx_archivo_mensual_registrar @actor_id = @admin, @mes = @mes, @tipo = 'DATOS_5MIN', @nombre_archivo = N'prueba.csv.gz', @huella_sha256 = @h,
         @tamano_bytes = 1000, @filas = @tot, @tablas_incluidas = 'LecturasInversor5min', @version_formato = 'VX5-1', @planta_id = @planta;
    SELECT @arch = archivo_id FROM dbo.ArchivosMensuales WHERE mes = @mes AND tipo = 'DATOS_5MIN';
    DELETE FROM @dst; INSERT INTO @dst VALUES ('DRIVE'), ('CORREO_1'), ('CORREO_2'), ('USB');
    WHILE EXISTS (SELECT 1 FROM @dst)
    BEGIN
        SELECT TOP (1) @d = d FROM @dst;
        EXEC dbo.sp_vx_copia_archivo_registrar @actor_id = @admin, @archivo_id = @arch, @destino = @d, @huella_ok = 1, @simulada = 1;
        DELETE FROM @dst WHERE d = @d;
    END
    EXEC dbo.sp_vx_cierre_mes_archivar @actor_id = @admin, @mes = @mes, @restauracion_ok = 1, @nota = N'prueba lote que cruza de mes';
END
INSERT INTO @r VALUES (N'LoteMes: el lote que cruza de mes tiene una fila por mes', CASE WHEN ((SELECT COUNT(*) FROM dbo.ProduccionLoteMes WHERE lote_id = @A) = 2) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'LoteMes: horas del mes 1 + mes 2 = total (4 + 4 = 8 h)', CASE WHEN ((SELECT SUM(horas) FROM dbo.ProduccionLoteMes WHERE lote_id = @A) = 8.00 AND (SELECT horas FROM dbo.ProduccionLoteMes WHERE lote_id = @A AND mes = '2026-08-01') = 4.00) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'LoteMes: kWh, piezas y m2 prorrateados suman el total del lote (4 kWh, 120 piezas, 43,2 m2)', CASE WHEN ((SELECT SUM(kwh) FROM dbo.ProduccionLoteMes WHERE lote_id = @A) = 4.000 AND (SELECT kwh FROM dbo.ProduccionLoteMes WHERE lote_id = @A AND mes = '2026-09-01') = 2.000 AND (SELECT SUM(piezas) FROM dbo.ProduccionLoteMes WHERE lote_id = @A) = 120.00 AND (SELECT SUM(m2) FROM dbo.ProduccionLoteMes WHERE lote_id = @A) = 43.2000) THEN 1 ELSE 0 END, NULL);
INSERT INTO @r VALUES (N'LoteMes: costo energetico con la tarifa unica vigente (kWh x COP/kWh; NULL si no hay tarifa)', CASE WHEN ((@cop IS NULL AND (SELECT COUNT(*) FROM dbo.ProduccionLoteMes WHERE lote_id = @A AND costo_energia IS NOT NULL) = 0) OR (@cop IS NOT NULL AND (SELECT costo_energia FROM dbo.ProduccionLoteMes WHERE lote_id = @A AND mes = '2026-08-01') = CAST(2.000 * @cop AS DECIMAL(14, 2)))) THEN 1 ELSE 0 END, NULL);

IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK;
 INSERT INTO @r VALUES (N'excepcion inesperada: lote por mes', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO


DECLARE @ok INT = (SELECT COUNT(*) FROM #t WHERE ok = 1), @mal INT = (SELECT COUNT(*) FROM #t WHERE ok = 0);
SELECT CASE WHEN ok = 1 THEN 'OK' ELSE 'FALLO' END AS resultado, nombre, detalle FROM #t WHERE ok = 0 ORDER BY id;
SELECT @ok AS ok, @mal AS fallos;
IF @mal > 0 THROW 51000, N'Hay pruebas que fallaron.', 1;
GO
