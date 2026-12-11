SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- F07_mejora_22_pruebas.sql
-- Pruebas de la mejora 22 (V047): baja logica de productos (ProduccionProductos.activo, @activo en sp_vx_producto_guardar)
-- y rechazo de productos inactivos en sp_vx_lote_siguiente_elegir (50404), sp_vx_precio_producto_guardar (50400),
-- sp_vx_produccion_programa_cargar (rechazo de fila) y sp_vx_programa_modificar (50409).
-- Solo VERTEX_PRUEBA. Cada caso corre en SU PROPIA transaccion y termina en ROLLBACK. Datos reales de la base (productos 50..56,
-- formato 30x60, linea L1/L2, programa 25 de julio, lote cerrado 158); lo que no existe se crea DENTRO del caso.
-- Resultado OK / FALLO / AVISO por caso (AVISO = el caso activo fallo por otra regla ajena a «activo»). Caso final de huella.
-- Salida larga: usar sqlcmd -o y leer el final.
-- ============================================================
SET NOCOUNT ON;
GO
IF DB_NAME() <> 'VERTEX_PRUEBA'
    RAISERROR (N'Estas pruebas solo se ejecutan en VERTEX_PRUEBA.', 20, 1) WITH LOG;
GO
DECLARE @r TABLE (id INT IDENTITY(1, 1), caso NVARCHAR(120), res VARCHAR(5), detalle NVARCHAR(500));
DECLARE @c TABLE (n INT IDENTITY(1, 1), caso NVARCHAR(120), setup NVARCHAR(MAX), ex NVARCHAR(MAX), err_exp INT, acc VARCHAR(50), res_exp VARCHAR(10),
                  mot_exp NVARCHAR(300), cam_exp INT, chk NVARCHAR(MAX), soft BIT);

DECLARE @ADM UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin');
DECLARE @pre NVARCHAR(MAX) = CONCAT(N'DECLARE @ADM UNIQUEIDENTIFIER=''', @ADM, N'''; ');
DECLARE @PT NVARCHAR(400) = N'DECLARE @t TABLE(producto_id INT,nombre NVARCHAR(100),espesor_mm DECIMAL(4,1),esmalte_g_m2 DECIMAL(6,1),absorcion VARCHAR(20),activo BIT,creado BIT,cambio BIT); ';
DECLARE @pge NVARCHAR(100) = N'INSERT @t EXEC dbo.sp_vx_producto_guardar ';
-- desactiva un producto por nombre (setup directo)
DECLARE @off NVARCHAR(200) = N'UPDATE dbo.ProduccionProductos SET activo=0 WHERE nombre=';
-- lote PROGRAMADO dentro del programa 25 (julio), solo dentro del caso
DECLARE @lote NVARCHAR(600) = N'INSERT dbo.ProduccionLotes(numero,codigo,producto_id,formato_id,linea,linea_id,inicio_prog,fin_prog,m2_programados,estado,carga_id,creado_por,programa_id)
 VALUES (900001,''L1-2607-98'',50,54,1,''AA29483E-F36B-1410-8D9B-00DC4E3E9560'',''2026-07-25 06:00'',''2026-07-26 06:00'',100,''PROGRAMADO'',NEWID(),@ADM,25); ';
DECLARE @J2 NVARCHAR(900) = N'N''[{"fila":1,"producto":"Diamante","formato":"30x60","linea":"L1","inicio":"05/01/2031 06:00","fin":"06/01/2031 06:00","m2":"1000"},{"fila":2,"producto":"Granito","formato":"30x60","linea":"L1","inicio":"07/01/2031 06:00","fin":"08/01/2031 06:00","m2":"2000"}]''';
DECLARE @J1 NVARCHAR(900) = N'N''[{"fila":1,"producto":"Diamante","formato":"30x60","linea":"L1","inicio":"05/01/2031 06:00","fin":"06/01/2031 06:00","m2":"1000"}]''';
DECLARE @aud NVARCHAR(300) = N'EXISTS(SELECT 1 FROM dbo.Auditoria WHERE accion=''PROD_PRODUCTO_GUARDAR'' AND entidad_id=''';

-- (a) producto_guardar: @activo
INSERT @c (caso, setup, ex, err_exp, acc, res_exp, mot_exp, cam_exp, chk, soft) VALUES
 (N'a1 desactivar producto (activo=0) con auditoria antes/despues', N'', @PT + @pge + N'@actor_id=@ADM,@producto_id=50,@activo=0,@motivo=N''prueba motivo 22a1''; SELECT @cambio=cambio FROM @t;', 0, 'PROD_PRODUCTO_GUARDAR', 'EXITO', N'prueba motivo 22a1', 1,
   N'(SELECT activo FROM dbo.ProduccionProductos WHERE producto_id=50)=0 AND ' + @aud + N'50'' AND valor_anterior LIKE ''%"activo":true%'' AND valor_nuevo LIKE ''%"activo":false%'' AND motivo=N''prueba motivo 22a1'')', 0),
 (N'a2 reactivar producto (activo=1) con auditoria 0 -> 1', @off + N'N''Diamante'';', @PT + @pge + N'@actor_id=@ADM,@producto_id=50,@activo=1,@motivo=N''prueba motivo 22a2''; SELECT @cambio=cambio FROM @t;', 0, 'PROD_PRODUCTO_GUARDAR', 'EXITO', N'prueba motivo 22a2', 1,
   N'(SELECT activo FROM dbo.ProduccionProductos WHERE producto_id=50)=1 AND ' + @aud + N'50'' AND valor_anterior LIKE ''%"activo":false%'' AND valor_nuevo LIKE ''%"activo":true%'' AND motivo=N''prueba motivo 22a2'')', 0),
 (N'a3 sin @activo NO cambia un producto inactivo (editar espesor)', @off + N'N''Diamante'';', @PT + @pge + N'@actor_id=@ADM,@producto_id=50,@espesor_mm=8.8,@motivo=N''prueba motivo 22a3''; SELECT @cambio=cambio FROM @t;', 0, 'PROD_PRODUCTO_GUARDAR', 'EXITO', N'prueba motivo 22a3', 1,
   N'(SELECT activo FROM dbo.ProduccionProductos WHERE producto_id=50)=0 AND (SELECT espesor_mm FROM dbo.ProduccionProductos WHERE producto_id=50)=8.8', 0),
 (N'a4 sin @activo NO cambia un producto activo (editar espesor)', N'', @PT + @pge + N'@actor_id=@ADM,@producto_id=50,@espesor_mm=8.7,@motivo=N''prueba motivo 22a4''; SELECT @cambio=cambio FROM @t;', 0, 'PROD_PRODUCTO_GUARDAR', 'EXITO', N'prueba motivo 22a4', 1,
   N'(SELECT activo FROM dbo.ProduccionProductos WHERE producto_id=50)=1 AND (SELECT espesor_mm FROM dbo.ProduccionProductos WHERE producto_id=50)=8.7', 0),
 (N'a5 alta nueva sin @activo queda activo=1', N'', @PT + @pge + N'@actor_id=@ADM,@nombre=N''PRUEBA PRODUCTO 22'',@espesor_mm=9.5,@motivo=N''prueba motivo 22a5''; SELECT @cambio=cambio FROM @t;', 0, 'PROD_PRODUCTO_GUARDAR', 'EXITO', N'prueba motivo 22a5', 1,
   N'(SELECT activo FROM dbo.ProduccionProductos WHERE nombre=N''PRUEBA PRODUCTO 22'')=1', 0),
 (N'a6 alta nueva con @activo=0 queda activo=0', N'', @PT + @pge + N'@actor_id=@ADM,@nombre=N''PRUEBA PRODUCTO 22B'',@activo=0,@motivo=N''prueba motivo 22a6''; SELECT @cambio=cambio FROM @t;', 0, 'PROD_PRODUCTO_GUARDAR', 'EXITO', N'prueba motivo 22a6', 1,
   N'(SELECT activo FROM dbo.ProduccionProductos WHERE nombre=N''PRUEBA PRODUCTO 22B'')=0', 0),
 (N'a7 @activo igual al actual: cambio=0 y sin auditoria de exito', N'', @PT + @pge + N'@actor_id=@ADM,@producto_id=50,@activo=1; SELECT @cambio=cambio FROM @t;', 0, 'PROD_PRODUCTO_GUARDAR', 'NINGUNA', NULL, 0, NULL, 0);

-- (b) lote_siguiente_elegir (modo NUEVO sobre el lote cerrado 158)
INSERT @c (caso, setup, ex, err_exp, acc, res_exp, mot_exp, cam_exp, chk, soft) VALUES
 (N'b1 lote_siguiente_elegir producto INACTIVO -> 50404', @off + N'N''Granito'';', N'EXEC dbo.sp_vx_lote_siguiente_elegir @actor_id=@ADM,@lote_cerrado_id=158,@modo=''NUEVO'',@producto_id=51,@formato_id=54,@motivo=N''prueba motivo 22b1'';', 50404, NULL, NULL, NULL, NULL, NULL, 0),
 (N'b2 lote_siguiente_elegir producto ACTIVO pasa la regla', N'', N'EXEC dbo.sp_vx_lote_siguiente_elegir @actor_id=@ADM,@lote_cerrado_id=158,@modo=''NUEVO'',@producto_id=51,@formato_id=54,@motivo=N''prueba motivo 22b2'';', 0, NULL, NULL, NULL, NULL,
   N'EXISTS(SELECT 1 FROM dbo.ProduccionLotes WHERE producto_id=51 AND origen_lote=''FUERA_PROGRAMA'' AND estado=''EN_PROCESO'')', 1);

-- (c) precio_producto_guardar
INSERT @c (caso, setup, ex, err_exp, acc, res_exp, mot_exp, cam_exp, chk, soft) VALUES
 (N'c1 precio_producto_guardar producto INACTIVO -> 50400', @off + N'N''Marmol'';', N'EXEC dbo.sp_vx_precio_producto_guardar @actor_id=@ADM,@calidad=''PRIMERA'',@desde=''2035-01-01'',@cop_m2=1000,@fuente=N''prueba'',@producto_id=52,@motivo=N''prueba motivo 22c1'';', 50400, NULL, NULL, NULL, NULL, NULL, 0),
 (N'c2 precio_producto_guardar producto ACTIVO pasa', N'', N'EXEC dbo.sp_vx_precio_producto_guardar @actor_id=@ADM,@calidad=''PRIMERA'',@desde=''2035-01-01'',@cop_m2=1000,@fuente=N''prueba'',@producto_id=52,@motivo=N''prueba motivo 22c2'';', 0, 'PRECIO_PRODUCTO_GUARDAR', 'EXITO', N'prueba motivo 22c2', NULL,
   N'EXISTS(SELECT 1 FROM dbo.PreciosProducto WHERE producto_id=52 AND desde=''2035-01-01'')', 1);

-- (d) programa_modificar (programa 25 confirmado; el lote PROGRAMADO se crea dentro del caso)
INSERT @c (caso, setup, ex, err_exp, acc, res_exp, mot_exp, cam_exp, chk, soft) VALUES
 (N'd1 programa_modificar cambia a producto INACTIVO -> 50409', @lote + @off + N'N''Granito'';', N'EXEC dbo.sp_vx_programa_modificar @actor_id=@ADM,@programa_id=25,@motivo=N''prueba motivo 22d1'',@cambios=N''[{"codigo":"L1-2607-98","producto":"Granito"}]'';', 50409, NULL, NULL, NULL, NULL, NULL, 0),
 (N'd2 programa_modificar cambia a producto ACTIVO pasa', @lote, N'EXEC dbo.sp_vx_programa_modificar @actor_id=@ADM,@programa_id=25,@motivo=N''prueba motivo 22d2'',@cambios=N''[{"codigo":"L1-2607-98","producto":"Granito"}]'';', 0, 'PROD_PROGRAMA_MODIFICAR', 'EXITO', NULL, NULL,
   N'(SELECT producto_id FROM dbo.ProduccionLotes WHERE codigo=''L1-2607-98'')=51', 1);

-- (e) programa_cargar: fila 1 Diamante (inactivo) + fila 2 Granito (activo), mes 2031-01 (sin programa)
DECLARE @eBase NVARCHAR(MAX) = N'DECLARE @np INT=(SELECT COUNT(*) FROM dbo.ProduccionProductos); EXEC sp_set_session_context N''np'', @np; ';
INSERT @c (caso, setup, ex, err_exp, acc, res_exp, mot_exp, cam_exp, chk, soft) VALUES
 (N'e1 programa_cargar 2 filas (inactiva+activa): rechaza solo la inactiva, no reactiva ni duplica', @eBase + @off + N'N''Diamante'';',
   N'EXEC dbo.sp_vx_produccion_programa_cargar @actor_id=@ADM,@filas=' + @J2 + N',@confirmar=1,@mes=''2031-01-01'';', 0, 'PROD_PROGRAMA_CARGAR', 'EXITO', N'1 lotes cargados (%); 1 filas rechazadas.', NULL,
   N'(SELECT COUNT(*) FROM dbo.ProduccionLotes l JOIN dbo.ProgramasMensuales m ON m.programa_id=l.programa_id WHERE m.mes=''2031-01-01'')=1
     AND EXISTS(SELECT 1 FROM dbo.ProduccionLotes l JOIN dbo.ProgramasMensuales m ON m.programa_id=l.programa_id WHERE m.mes=''2031-01-01'' AND l.producto_id=51)
     AND NOT EXISTS(SELECT 1 FROM dbo.ProduccionLotes l JOIN dbo.ProgramasMensuales m ON m.programa_id=l.programa_id WHERE m.mes=''2031-01-01'' AND l.producto_id=50)
     AND (SELECT activo FROM dbo.ProduccionProductos WHERE producto_id=50)=0
     AND (SELECT COUNT(*) FROM dbo.ProduccionProductos WHERE nombre=N''Diamante'')=1
     AND (SELECT COUNT(*) FROM dbo.ProduccionProductos)=CAST(SESSION_CONTEXT(N''np'') AS INT)', 0),
 (N'e2 programa_cargar solo filas con producto inactivo -> 50400 (sin filas validas)', @off + N'N''Diamante'';',
   N'EXEC dbo.sp_vx_produccion_programa_cargar @actor_id=@ADM,@filas=' + @J1 + N',@confirmar=1,@mes=''2031-01-01'';', 50400, NULL, NULL, NULL, NULL, NULL, 0),
 (N'e3 programa_cargar las 2 filas con productos ACTIVOS: carga las 2', N'',
   N'EXEC dbo.sp_vx_produccion_programa_cargar @actor_id=@ADM,@filas=' + @J2 + N',@confirmar=1,@mes=''2031-01-01'';', 0, 'PROD_PROGRAMA_CARGAR', 'EXITO', N'2 lotes cargados (%); 0 filas rechazadas.', NULL,
   N'(SELECT COUNT(*) FROM dbo.ProduccionLotes l JOIN dbo.ProgramasMensuales m ON m.programa_id=l.programa_id WHERE m.mes=''2031-01-01'')=2', 0);

-- Huella previa
DECLARE @h0 BIGINT = CAST((SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM dbo.ProduccionProductos) AS BIGINT) + CAST((SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM dbo.ProduccionLotes) AS BIGINT)
    + CAST((SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM dbo.ProgramasMensuales) AS BIGINT) + CAST((SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM dbo.PreciosProducto) AS BIGINT)
    + CAST((SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM dbo.ProduccionFormatos) AS BIGINT) + CAST((SELECT ultimo FROM dbo.ProduccionLoteConsecutivo WHERE id = 1) AS BIGINT);
DECLARE @a0 INT = (SELECT COUNT(*) FROM dbo.Auditoria);

DECLARE @i INT = 1, @max INT = (SELECT MAX(n) FROM @c);
DECLARE @caso NVARCHAR(120), @setup NVARCHAR(MAX), @ex NVARCHAR(MAX), @err_exp INT, @acc VARCHAR(50), @res_exp VARCHAR(10),
        @mot_exp NVARCHAR(300), @cam_exp INT, @chk NVARCHAR(MAX), @soft BIT;
DECLARE @err INT, @emsg NVARCHAR(400), @cambio INT, @n0 INT, @n1 INT, @res VARCHAR(10), @mot NVARCHAR(300), @ok INT, @det NVARCHAR(500), @fallo BIT, @aviso BIT, @sql NVARCHAR(MAX);

WHILE @i <= @max
BEGIN
    SELECT @caso = caso, @setup = setup, @ex = ex, @err_exp = err_exp, @acc = acc, @res_exp = res_exp, @mot_exp = mot_exp, @cam_exp = cam_exp, @chk = chk, @soft = soft
    FROM @c WHERE n = @i;
    SELECT @err = 0, @emsg = NULL, @cambio = NULL, @res = NULL, @mot = NULL, @ok = NULL, @fallo = 0, @aviso = 0, @det = N'';
    BEGIN TRY
        BEGIN TRANSACTION;
        IF @setup <> N'' BEGIN SET @sql = @pre + @setup; EXEC sp_executesql @sql; END
        SET @n0 = (SELECT COUNT(*) FROM dbo.Auditoria WHERE accion = @acc AND usuario_id = @ADM);
        BEGIN TRY
            SET @sql = @pre + @ex;
            EXEC sp_executesql @sql, N'@cambio INT OUTPUT', @cambio OUTPUT;
        END TRY
        BEGIN CATCH
            SELECT @err = ERROR_NUMBER(), @emsg = LEFT(ERROR_MESSAGE(), 200);
        END CATCH
        IF @acc IS NOT NULL
        BEGIN
            SET @n1 = (SELECT COUNT(*) FROM dbo.Auditoria WHERE accion = @acc AND usuario_id = @ADM);
            IF @n1 > @n0
                SELECT TOP (1) @res = resultado, @mot = motivo FROM dbo.Auditoria WHERE accion = @acc AND usuario_id = @ADM ORDER BY fecha DESC, auditoria_id DESC;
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
        IF @err <> @err_exp
        BEGIN
            -- caso «activo» que falla por una regla ajena a activo: AVISO, no se fuerza
            IF @soft = 1 AND @err_exp = 0 AND @emsg NOT LIKE N'%desactivado%' SELECT @aviso = 1, @det = CONCAT(N'Fallo por otra regla (no activo): ', @err, N' ', @emsg);
            ELSE SELECT @fallo = 1, @det = CONCAT(N'Error esperado ', @err_exp, N', obtenido ', @err, N' ', @emsg);
        END
        ELSE IF @res_exp IS NOT NULL AND ISNULL(@res, 'NINGUNA') <> @res_exp SELECT @fallo = 1, @det = CONCAT(N'Auditoria resultado esperado ', @res_exp, N', obtenido ', ISNULL(@res, 'NINGUNA'));
        ELSE IF @mot_exp IS NOT NULL AND ISNULL(@mot, N'') NOT LIKE @mot_exp SELECT @fallo = 1, @det = CONCAT(N'Motivo esperado [', @mot_exp, N'], obtenido [', ISNULL(@mot, N'NULL'), N']');
        ELSE IF @cam_exp IS NOT NULL AND ISNULL(@cambio, -1) <> @cam_exp SELECT @fallo = 1, @det = CONCAT(N'cambio esperado ', @cam_exp, N', obtenido ', ISNULL(@cambio, -1));
        ELSE IF @chk IS NOT NULL AND @err_exp = 0 AND ISNULL(@ok, 0) <> 1 SELECT @fallo = 1, @det = N'La comprobacion de datos tras el SP no se cumplio';
        ELSE SET @det = CONCAT(N'err=', @err, N' aud=', ISNULL(@res, '-'), N' motivo=', ISNULL(@mot, N'-'), N' cambio=', ISNULL(CAST(@cambio AS NVARCHAR(5)), N'-'), CASE WHEN @err <> 0 THEN CONCAT(N' msg=', @emsg) ELSE N'' END);
    END
    INSERT @r (caso, res, detalle) VALUES (@caso, CASE WHEN @fallo = 1 THEN 'FALLO' WHEN @aviso = 1 THEN 'AVISO' ELSE 'OK' END, @det);
    SET @i += 1;
END

-- Comprobacion de que no quedo nada
DECLARE @h1 BIGINT = CAST((SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM dbo.ProduccionProductos) AS BIGINT) + CAST((SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM dbo.ProduccionLotes) AS BIGINT)
    + CAST((SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM dbo.ProgramasMensuales) AS BIGINT) + CAST((SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM dbo.PreciosProducto) AS BIGINT)
    + CAST((SELECT CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM dbo.ProduccionFormatos) AS BIGINT) + CAST((SELECT ultimo FROM dbo.ProduccionLoteConsecutivo WHERE id = 1) AS BIGINT);
DECLARE @a1 INT = (SELECT COUNT(*) FROM dbo.Auditoria);
INSERT @r (caso, res, detalle) VALUES (N'z Sin datos residuales (huella y Auditoria)',
    CASE WHEN @h0 = @h1 AND @a0 = @a1 AND @@TRANCOUNT = 0 THEN 'OK' ELSE 'FALLO' END,
    CONCAT(N'Auditoria antes=', @a0, N' despues=', @a1, N'; huella ', CASE WHEN @h0 = @h1 THEN N'igual' ELSE N'DISTINTA' END, N'; trancount=', @@TRANCOUNT));

SELECT id, caso, res, detalle FROM @r ORDER BY id;
SELECT SUM(CASE WHEN res = 'OK' THEN 1 ELSE 0 END) AS ok, SUM(CASE WHEN res = 'FALLO' THEN 1 ELSE 0 END) AS fallo, SUM(CASE WHEN res = 'AVISO' THEN 1 ELSE 0 END) AS aviso FROM @r;
GO
