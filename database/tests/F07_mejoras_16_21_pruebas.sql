SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- F07_mejoras_16_21_pruebas.sql
-- Pruebas de las mejoras 16-21: @motivo en 5 SP de guardado + sp_vx_usuario_guardar, sp_vx_producto_guardar, sp_vx_formato_guardar (V046).
-- Solo VERTEX_PRUEBA. Cada caso corre en SU PROPIA transaccion y termina en ROLLBACK (un THROW con XACT_ABORT deja la transaccion
-- inconfirmable y los SP de producto/formato hacen ROLLBACK interno al fallar, asi que no se puede anidar todo en una sola).
-- Actores y datos: reales de la base (admin, ing.mant.mecanico1 -> ING_MANTENIMIENTO dentro del caso, director.produccion1, tecnico.*).
-- Imprime OK/FALLO por caso y un resumen; no deja datos. Salida larga: usar sqlcmd -o y leer el final.
-- ============================================================
SET NOCOUNT ON;
GO
IF DB_NAME() <> 'VERTEX_PRUEBA'
    RAISERROR (N'Estas pruebas solo se ejecutan en VERTEX_PRUEBA.', 20, 1) WITH LOG;
GO
DECLARE @r TABLE (id INT IDENTITY(1, 1), caso NVARCHAR(60), res VARCHAR(5), detalle NVARCHAR(500));
DECLARE @c TABLE (n INT IDENTITY(1, 1), caso NVARCHAR(60), actor VARCHAR(3), setup NVARCHAR(MAX), ex NVARCHAR(MAX), err_exp INT,
                  acc VARCHAR(50), res_exp VARCHAR(10), mot_exp NVARCHAR(300), cam_exp INT, chk NVARCHAR(MAX));

DECLARE @ADM UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin');
DECLARE @ING UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'ing.mant.mecanico1');
DECLARE @DIR UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'director.produccion1');
DECLARE @TEC UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'tecnico.mecanico1');
DECLARE @T2  UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'tecnico.mecanico2');
DECLARE @A2  UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'tecnico.operativo3');
DECLARE @pre NVARCHAR(MAX) = CONCAT(N'DECLARE @ADM UNIQUEIDENTIFIER=''', @ADM, N''',@ING UNIQUEIDENTIFIER=''', @ING, N''',@DIR UNIQUEIDENTIFIER=''', @DIR,
    N''',@TEC UNIQUEIDENTIFIER=''', @TEC, N''',@T2 UNIQUEIDENTIFIER=''', @T2, N''',@A2 UNIQUEIDENTIFIER=''', @A2, N'''; ');
DECLARE @UT NVARCHAR(400) = N'DECLARE @t TABLE(usuario_id UNIQUEIDENTIFIER,username VARCHAR(50),nombre NVARCHAR(100),email NVARCHAR(150),rol VARCHAR(50),activo BIT,cambio BIT); ';
DECLARE @PT NVARCHAR(400) = N'DECLARE @t TABLE(producto_id INT,nombre NVARCHAR(100),espesor_mm DECIMAL(4,1),esmalte_g_m2 DECIMAL(6,1),absorcion VARCHAR(20),activo BIT,creado BIT,cambio BIT); ';
DECLARE @FT NVARCHAR(400) = N'DECLARE @t TABLE(formato_id INT,formato NVARCHAR(12),ancho_cm SMALLINT,largo_cm SMALLINT,area_m2 DECIMAL(9,4),creado BIT,cambio BIT); ';
DECLARE @sING NVARCHAR(400) = N'DELETE FROM dbo.UsuarioRoles WHERE usuario_id=@ING; INSERT dbo.UsuarioRoles(usuario_id,rol_id,asignado_por) SELECT @ING,rol_id,@ADM FROM dbo.Roles WHERE codigo=''ING_MANTENIMIENTO''; ';
DECLARE @sA2 NVARCHAR(400) = N'INSERT dbo.UsuarioRoles(usuario_id,rol_id,asignado_por) SELECT @A2,rol_id,@ADM FROM dbo.Roles WHERE codigo=''ADMINISTRADOR''; ';
DECLARE @uge NVARCHAR(100) = N'EXEC dbo.sp_vx_usuario_guardar ';

-- (a) @motivo en los 5 SP existentes (+ uno sin motivo = texto automatico)
INSERT @c (caso, actor, setup, ex, err_exp, acc, res_exp, mot_exp, cam_exp, chk) VALUES
 (N'a1 personal con motivo', 'ADM', N'', N'EXEC dbo.sp_vx_personal_guardar @actor_id=@ADM,@personal_id=1,@activo=0,@motivo=N''prueba motivo personal'';', 0, 'PERSONAL_GUARDAR', 'EXITO', N'prueba motivo personal', NULL, NULL),
 (N'a2 repuesto con motivo', 'ADM', N'', N'EXEC dbo.sp_vx_repuesto_guardar @actor_id=@ADM,@repuesto_id=1,@nombre=N''Cuerpo de bomba prueba'',@motivo=N''prueba motivo repuesto'';', 0, 'REPUESTO_GUARDAR', 'EXITO', N'prueba motivo repuesto', NULL, NULL),
 (N'a3 plan_mantenimiento con motivo', 'ADM', N'', N'EXEC dbo.sp_vx_plan_mantenimiento_guardar @actor_id=@ADM,@plan_id=1,@cada_dias=91,@motivo=N''prueba motivo plan'';', 0, 'PLAN_MANTENIMIENTO_GUARDAR', 'EXITO', N'prueba motivo plan', NULL, NULL),
 (N'a4 causa_paro con motivo', 'ADM', N'', N'EXEC dbo.sp_vx_causa_paro_guardar @actor_id=@ADM,@causa_id=2,@nombre=N''Sospecha prueba'',@motivo=N''prueba motivo causa'';', 0, 'CAUSA_PARO_GUARDAR', 'EXITO', N'prueba motivo causa', NULL, NULL),
 (N'a5 capacidad_linea_formato con motivo', 'ADM', N'', N'EXEC dbo.sp_vx_capacidad_linea_formato_guardar @actor_id=@ADM,@linea_id=''AE29483E-F36B-1410-8D9B-00DC4E3E9560'',@formato_id=52,@piezas_min=13.55,@vigente_desde=''2030-01-01'',@motivo=N''prueba motivo capacidad'';', 0, 'PROD_CAPACIDAD_GUARDAR', 'EXITO', N'prueba motivo capacidad', NULL, NULL),
 (N'a6 causa_paro SIN motivo (texto automatico)', 'ADM', N'', N'EXEC dbo.sp_vx_causa_paro_guardar @actor_id=@ADM,@causa_id=2,@nombre=N''Sospecha prueba'';', 0, 'CAUSA_PARO_GUARDAR', 'EXITO', N'Causa editada: SOSPECHA_DEFECTO', NULL, NULL),
 (N'a7 personal SIN motivo (texto automatico = codigo)', 'ADM', N'', N'EXEC dbo.sp_vx_personal_guardar @actor_id=@ADM,@personal_id=1,@activo=0;', 0, 'PERSONAL_GUARDAR', 'EXITO', N'TEC-01', NULL, NULL);

-- (b) usuario_guardar
INSERT @c (caso, actor, setup, ex, err_exp, acc, res_exp, mot_exp, cam_exp, chk) VALUES
 (N'b1 admin edita nombre/correo de no admin', 'ADM', N'', @UT + N'INSERT @t ' + @uge + N'@actor_id=@ADM,@username=''tecnico.mecanico2'',@nombre=N''Prueba Nombre'',@email=N''prueba.t2@test.local'',@motivo=N''prueba motivo U1''; SELECT @cambio=cambio FROM @t;', 0, 'USUARIO_EDITAR', 'EXITO', N'prueba motivo U1', 1,
   N'EXISTS(SELECT 1 FROM dbo.Usuarios WHERE usuario_id=@T2 AND nombre=N''Prueba Nombre'' AND email=N''prueba.t2@test.local'')'),
 (N'b2 sin motivo -> 50400', 'ADM', N'', @uge + N'@actor_id=@ADM,@username=''tecnico.mecanico2'',@nombre=N''X'',@motivo=NULL;', 50400, 'USUARIO_EDITAR', 'FALLO', NULL, NULL, NULL),
 (N'b3 correo duplicado -> 50409', 'ADM', N'', N'DECLARE @e NVARCHAR(150)=(SELECT email FROM dbo.Usuarios WHERE usuario_id=@TEC); ' + @uge + N'@actor_id=@ADM,@username=''tecnico.mecanico2'',@email=@e,@motivo=N''prueba motivo U3'';', 50409, 'USUARIO_EDITAR', 'FALLO', N'prueba motivo U3', NULL, NULL),
 (N'b4 usuario inexistente -> 50404', 'ADM', N'', @uge + N'@actor_id=@ADM,@username=''no.existe.xx'',@nombre=N''X'',@motivo=N''prueba motivo U4'';', 50404, 'USUARIO_EDITAR', 'FALLO', NULL, NULL, NULL),
 (N'b5 ING_MANTENIMIENTO edita a ADMINISTRADOR -> 50403', 'ING', @sING + @sA2, @uge + N'@actor_id=@ING,@username=''tecnico.operativo3'',@nombre=N''X'',@motivo=N''prueba motivo U5'';', 50403, 'USUARIO_EDITAR', 'DENEGADO', N'prueba motivo U5', NULL, NULL),
 (N'b6 ING_MANTENIMIENTO asigna rol ADMINISTRADOR -> 50403', 'ING', @sING, @uge + N'@actor_id=@ING,@username=''tecnico.mecanico2'',@rol_codigo=''ADMINISTRADOR'',@motivo=N''prueba motivo U6'';', 50403, 'USUARIO_EDITAR', 'DENEGADO', N'prueba motivo U6', NULL, NULL),
 (N'b7 admin se desactiva a si mismo -> 50403', 'ADM', N'', @uge + N'@actor_id=@ADM,@username=''admin'',@activo=0,@motivo=N''prueba motivo U7'';', 50403, 'USUARIO_EDITAR', 'DENEGADO', N'prueba motivo U7', NULL, NULL),
 (N'b8 admin se quita su rol admin -> 50403', 'ADM', N'', @uge + N'@actor_id=@ADM,@username=''admin'',@rol_codigo=''CONSULTA'',@motivo=N''prueba motivo U8'';', 50403, 'USUARIO_EDITAR', 'DENEGADO', N'prueba motivo U8', NULL, NULL),
 (N'b9 actor DIRECTOR_PRODUCCION -> 50403', 'DIR', N'', @uge + N'@actor_id=@DIR,@username=''tecnico.mecanico2'',@nombre=N''X'',@motivo=N''prueba motivo U9'';', 50403, 'USUARIO_EDITAR', 'DENEGADO', NULL, NULL, NULL),
 (N'b10 sin cambios -> cambio=0 sin auditar exito', 'ADM', N'', N'DECLARE @n NVARCHAR(100)=(SELECT nombre FROM dbo.Usuarios WHERE usuario_id=@T2); ' + @UT + N'INSERT @t ' + @uge + N'@actor_id=@ADM,@username=''tecnico.mecanico2'',@nombre=@n,@motivo=N''prueba motivo U10''; SELECT @cambio=cambio FROM @t;', 0, 'USUARIO_EDITAR', 'NINGUNA', NULL, 0, NULL),
 (N'b11 admin edita a otro admin (permitido)', 'ADM', @sA2, @UT + N'INSERT @t ' + @uge + N'@actor_id=@ADM,@username=''tecnico.operativo3'',@nombre=N''Prueba Admin2'',@motivo=N''prueba motivo U11''; SELECT @cambio=cambio FROM @t;', 0, 'USUARIO_EDITAR', 'EXITO', N'prueba motivo U11', 1, NULL),
 (N'b12 ING_MANTENIMIENTO edita no admin (permitido)', 'ING', @sING, @UT + N'INSERT @t ' + @uge + N'@actor_id=@ING,@username=''tecnico.mecanico2'',@nombre=N''Prueba ING'',@motivo=N''prueba motivo U12''; SELECT @cambio=cambio FROM @t;', 0, 'USUARIO_EDITAR', 'EXITO', N'prueba motivo U12', 1, NULL);

-- (c) producto_guardar
INSERT @c (caso, actor, setup, ex, err_exp, acc, res_exp, mot_exp, cam_exp, chk) VALUES
 (N'c1 alta producto (sin motivo = automatico)', 'ADM', N'', @PT + N'INSERT @t EXEC dbo.sp_vx_producto_guardar @actor_id=@ADM,@nombre=N''PRUEBA PRODUCTO XYZ'',@espesor_mm=9.5,@esmalte_g_m2=100.5,@absorcion=''BIa''; SELECT @cambio=cambio FROM @t;', 0, 'PROD_PRODUCTO_GUARDAR', 'EXITO', N'Producto creado: PRUEBA PRODUCTO XYZ', 1,
   N'EXISTS(SELECT 1 FROM dbo.ProduccionProductos WHERE nombre=N''PRUEBA PRODUCTO XYZ'' AND espesor_mm=9.5)'),
 (N'c2 edicion producto con motivo', 'ADM', N'', N'DECLARE @pid INT=(SELECT TOP 1 producto_id FROM dbo.ProduccionProductos ORDER BY producto_id); ' + @PT + N'INSERT @t EXEC dbo.sp_vx_producto_guardar @actor_id=@ADM,@producto_id=@pid,@espesor_mm=8.7,@motivo=N''prueba motivo P2''; SELECT @cambio=cambio FROM @t;', 0, 'PROD_PRODUCTO_GUARDAR', 'EXITO', N'prueba motivo P2', 1,
   N'EXISTS(SELECT 1 FROM dbo.ProduccionProductos WHERE producto_id=(SELECT TOP 1 producto_id FROM dbo.ProduccionProductos ORDER BY producto_id) AND espesor_mm=8.7)'),
 (N'c3 nombre repetido -> 50409', 'ADM', N'', N'DECLARE @nm NVARCHAR(100)=(SELECT TOP 1 nombre FROM dbo.ProduccionProductos ORDER BY producto_id); EXEC dbo.sp_vx_producto_guardar @actor_id=@ADM,@nombre=@nm;', 50409, NULL, NULL, NULL, NULL, NULL),
 (N'c4 espesor <= 0 -> 50400', 'ADM', N'', N'EXEC dbo.sp_vx_producto_guardar @actor_id=@ADM,@nombre=N''PRUEBA PRODUCTO E0'',@espesor_mm=0;', 50400, NULL, NULL, NULL, NULL, NULL),
 (N'c5 id inexistente -> 50404', 'ADM', N'', N'EXEC dbo.sp_vx_producto_guardar @actor_id=@ADM,@producto_id=999999,@espesor_mm=5.0;', 50404, NULL, NULL, NULL, NULL, NULL),
 (N'c6 actor sin permiso -> 50403', 'TEC', N'', N'EXEC dbo.sp_vx_producto_guardar @actor_id=@TEC,@nombre=N''PRUEBA PRODUCTO P6'';', 50403, 'PROD_PRODUCTO_GUARDAR', 'DENEGADO', NULL, NULL, NULL),
 (N'c7 director produccion puede (alta)', 'DIR', N'', @PT + N'INSERT @t EXEC dbo.sp_vx_producto_guardar @actor_id=@DIR,@nombre=N''PRUEBA PRODUCTO DIR'',@motivo=N''prueba motivo P7''; SELECT @cambio=cambio FROM @t;', 0, 'PROD_PRODUCTO_GUARDAR', 'EXITO', N'prueba motivo P7', 1, NULL);

-- (d) formato_guardar
INSERT @c (caso, actor, setup, ex, err_exp, acc, res_exp, mot_exp, cam_exp, chk) VALUES
 (N'd1 alta 61x61 con motivo', 'ADM', N'', @FT + N'INSERT @t EXEC dbo.sp_vx_formato_guardar @actor_id=@ADM,@formato=N''61x61'',@motivo=N''prueba motivo F1''; SELECT @cambio=cambio FROM @t;', 0, 'PROD_FORMATO_GUARDAR', 'EXITO', N'prueba motivo F1', 1,
   N'EXISTS(SELECT 1 FROM dbo.ProduccionFormatos WHERE ancho_cm=61 AND largo_cm=61)'),
 (N'd2 alta repetida (60x60) -> 50409', 'ADM', N'', N'EXEC dbo.sp_vx_formato_guardar @actor_id=@ADM,@formato=N''60x60'';', 50409, NULL, NULL, NULL, NULL, NULL),
 (N'd3 medidas fuera de 1..999 (1000) -> 50400', 'ADM', N'', N'EXEC dbo.sp_vx_formato_guardar @actor_id=@ADM,@ancho_cm=1000,@largo_cm=60;', 50400, NULL, NULL, NULL, NULL, NULL),
 (N'd3b medidas fuera de 1..999 (0x5) -> 50400', 'ADM', N'', N'EXEC dbo.sp_vx_formato_guardar @actor_id=@ADM,@formato=N''0x5'';', 50400, NULL, NULL, NULL, NULL, NULL),
 (N'd4 cambiar medidas de formato en uso -> 50409', 'ADM', N'', N'DECLARE @f INT=(SELECT TOP 1 formato_id FROM dbo.CapacidadLineaFormato ORDER BY cap_id); EXEC dbo.sp_vx_formato_guardar @actor_id=@ADM,@formato_id=@f,@ancho_cm=61,@largo_cm=61;', 50409, NULL, NULL, NULL, NULL, NULL),
 (N'd5 actor sin permiso -> 50403', 'TEC', N'', N'EXEC dbo.sp_vx_formato_guardar @actor_id=@TEC,@formato=N''61x61'';', 50403, 'PROD_FORMATO_GUARDAR', 'DENEGADO', NULL, NULL, NULL),
 (N'd6 id inexistente -> 50404', 'ADM', N'', N'EXEC dbo.sp_vx_formato_guardar @actor_id=@ADM,@formato_id=999999,@ancho_cm=61,@largo_cm=61;', 50404, NULL, NULL, NULL, NULL, NULL),
 (N'd7 editar medidas de formato libre (cambio=1)', 'ADM', N'INSERT dbo.ProduccionFormatos(ancho_cm,largo_cm) VALUES (61,61); ', @FT + N'DECLARE @f INT=(SELECT formato_id FROM dbo.ProduccionFormatos WHERE ancho_cm=61 AND largo_cm=61); INSERT @t EXEC dbo.sp_vx_formato_guardar @actor_id=@ADM,@formato_id=@f,@ancho_cm=62,@motivo=N''prueba motivo F7''; SELECT @cambio=cambio FROM @t;', 0, 'PROD_FORMATO_GUARDAR', 'EXITO', N'prueba motivo F7', 1,
   N'EXISTS(SELECT 1 FROM dbo.ProduccionFormatos WHERE ancho_cm=62 AND largo_cm=61)');

-- Huella previa (para comprobar al final que no queda nada)
DECLARE @h0 BIGINT = CAST((SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM dbo.Usuarios) AS BIGINT) + CAST((SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM dbo.UsuarioRoles) AS BIGINT)
    + CAST((SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM dbo.Personal) AS BIGINT) + CAST((SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM dbo.Repuestos) AS BIGINT)
    + CAST((SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM dbo.PlanesMantenimiento) AS BIGINT) + CAST((SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM dbo.CausasParo) AS BIGINT)
    + CAST((SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM dbo.CapacidadLineaFormato) AS BIGINT) + CAST((SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM dbo.ProduccionProductos) AS BIGINT)
    + CAST((SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM dbo.ProduccionFormatos) AS BIGINT);
DECLARE @a0 INT = (SELECT COUNT(*) FROM dbo.Auditoria);

DECLARE @i INT = 1, @max INT = (SELECT MAX(n) FROM @c);
DECLARE @caso NVARCHAR(60), @actor VARCHAR(3), @setup NVARCHAR(MAX), @ex NVARCHAR(MAX), @err_exp INT, @acc VARCHAR(50), @res_exp VARCHAR(10),
        @mot_exp NVARCHAR(300), @cam_exp INT, @chk NVARCHAR(MAX);
DECLARE @aid UNIQUEIDENTIFIER, @err INT, @emsg NVARCHAR(400), @cambio INT, @n0 INT, @n1 INT, @res VARCHAR(10), @mot NVARCHAR(300), @ok INT, @det NVARCHAR(500), @fallo BIT, @sql NVARCHAR(MAX);

WHILE @i <= @max
BEGIN
    SELECT @caso = caso, @actor = actor, @setup = setup, @ex = ex, @err_exp = err_exp, @acc = acc, @res_exp = res_exp, @mot_exp = mot_exp, @cam_exp = cam_exp, @chk = chk
    FROM @c WHERE n = @i;
    SET @aid = CASE @actor WHEN 'ADM' THEN @ADM WHEN 'ING' THEN @ING WHEN 'DIR' THEN @DIR ELSE @TEC END;
    SELECT @err = 0, @emsg = NULL, @cambio = NULL, @res = NULL, @mot = NULL, @ok = NULL, @fallo = 0, @det = N'';
    BEGIN TRY
        BEGIN TRANSACTION;
        IF @setup <> N'' BEGIN SET @sql = @pre + @setup; EXEC sp_executesql @sql; END
        SET @n0 = (SELECT COUNT(*) FROM dbo.Auditoria WHERE accion = @acc AND usuario_id = @aid);
        BEGIN TRY
            SET @sql = @pre + @ex;
            EXEC sp_executesql @sql, N'@cambio INT OUTPUT', @cambio OUTPUT;
        END TRY
        BEGIN CATCH
            SELECT @err = ERROR_NUMBER(), @emsg = LEFT(ERROR_MESSAGE(), 200);
        END CATCH
        -- lectura (permitida aun con XACT_STATE() = -1)
        IF @acc IS NOT NULL
        BEGIN
            SET @n1 = (SELECT COUNT(*) FROM dbo.Auditoria WHERE accion = @acc AND usuario_id = @aid);
            IF @n1 > @n0
                SELECT TOP (1) @res = resultado, @mot = motivo FROM dbo.Auditoria WHERE accion = @acc AND usuario_id = @aid ORDER BY fecha DESC;
            ELSE SET @res = 'NINGUNA';
        END
        IF @err_exp = 0 AND @err = 0 AND @chk IS NOT NULL AND XACT_STATE() = 1
        BEGIN
            SET @sql = @pre + N'SELECT @ok = CASE WHEN ' + @chk + N' THEN 1 ELSE 0 END';
            EXEC sp_executesql @sql, N'@ok INT OUTPUT', @ok OUTPUT;
        END
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT @fallo = 1, @det = CONCAT(N'Error del arnes: ', ERROR_NUMBER(), N' ', LEFT(ERROR_MESSAGE(), 300));
    END CATCH

    IF @fallo = 0
    BEGIN
        IF @err <> @err_exp SELECT @fallo = 1, @det = CONCAT(N'Error esperado ', @err_exp, N', obtenido ', @err, N' ', @emsg);
        ELSE IF @res_exp IS NOT NULL AND ISNULL(@res, 'NINGUNA') <> @res_exp SELECT @fallo = 1, @det = CONCAT(N'Auditoria resultado esperado ', @res_exp, N', obtenido ', ISNULL(@res, 'NINGUNA'));
        ELSE IF @mot_exp IS NOT NULL AND ISNULL(@mot, N'') <> @mot_exp SELECT @fallo = 1, @det = CONCAT(N'Motivo esperado [', @mot_exp, N'], obtenido [', ISNULL(@mot, N'NULL'), N']');
        ELSE IF @cam_exp IS NOT NULL AND ISNULL(@cambio, -1) <> @cam_exp SELECT @fallo = 1, @det = CONCAT(N'cambio esperado ', @cam_exp, N', obtenido ', ISNULL(@cambio, -1));
        ELSE IF @chk IS NOT NULL AND @err_exp = 0 AND ISNULL(@ok, 0) <> 1 SELECT @fallo = 1, @det = N'La comprobacion de datos tras el SP no se cumplio';
        ELSE SET @det = CONCAT(N'err=', @err, N' aud=', ISNULL(@res, '-'), N' motivo=', ISNULL(@mot, N'-'), N' cambio=', ISNULL(CAST(@cambio AS NVARCHAR(5)), N'-'));
    END
    INSERT @r (caso, res, detalle) VALUES (@caso, CASE WHEN @fallo = 1 THEN 'FALLO' ELSE 'OK' END, @det);
    SET @i += 1;
END

-- Comprobacion de que no quedo nada
DECLARE @h1 BIGINT = CAST((SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM dbo.Usuarios) AS BIGINT) + CAST((SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM dbo.UsuarioRoles) AS BIGINT)
    + CAST((SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM dbo.Personal) AS BIGINT) + CAST((SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM dbo.Repuestos) AS BIGINT)
    + CAST((SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM dbo.PlanesMantenimiento) AS BIGINT) + CAST((SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM dbo.CausasParo) AS BIGINT)
    + CAST((SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM dbo.CapacidadLineaFormato) AS BIGINT) + CAST((SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM dbo.ProduccionProductos) AS BIGINT)
    + CAST((SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM dbo.ProduccionFormatos) AS BIGINT);
DECLARE @a1 INT = (SELECT COUNT(*) FROM dbo.Auditoria);
INSERT @r (caso, res, detalle) VALUES (N'z Sin datos residuales (huella y Auditoria)',
    CASE WHEN @h0 = @h1 AND @a0 = @a1 AND @@TRANCOUNT = 0 THEN 'OK' ELSE 'FALLO' END,
    CONCAT(N'Auditoria antes=', @a0, N' despues=', @a1, N'; huella ', CASE WHEN @h0 = @h1 THEN N'igual' ELSE N'DISTINTA' END, N'; trancount=', @@TRANCOUNT));

SELECT id, caso, res, detalle FROM @r ORDER BY id;
SELECT SUM(CASE WHEN res = 'OK' THEN 1 ELSE 0 END) AS ok, SUM(CASE WHEN res = 'FALLO' THEN 1 ELSE 0 END) AS fallo FROM @r;
GO
