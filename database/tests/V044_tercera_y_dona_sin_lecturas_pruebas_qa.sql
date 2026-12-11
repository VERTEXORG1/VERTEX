SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- V044_tercera_y_dona_sin_lecturas_pruebas_qa.sql   (agente 13 QA, escrito desde el contrato, sin ver la implementacion)
-- Solo VERTEX_PRUEBA. Todo lo que escribe corre dentro de BEGIN TRAN ... ROLLBACK con su TRY/CATCH (no deja nada escrito).
-- Se corre DESPUES de aplicar migrations/V044__calidad_tercera_desactivada.sql y de reinstalar los R__ de V044
--   (sp_vx_resumen_estados_sin_lecturas, sp_vx_resumen_estados, sp_vx_resumen_estados_cache, sp_vx_precios_producto_sembrar,
--    sp_vx_precio_producto_guardar, sp_vx_produccion_m2_guardar, sp_vx_produccion_lote_accion, sp_vx_produccion_lote_cerrar).
-- Contrato probado:
--   A) TERCERA no existe: catalogo CALIDAD_PRODUCTO/TERCERA activo = 0; su precio queda cerrado con hasta > desde (hasta = 2026-12-10) y fuente
--      terminada en ' [V044]'; ningun PreciosProducto con hasta <= desde; PRIMERA 48000 y SEGUNDA 45600 vigentes intactas.
--      sp_vx_precio_producto_guardar con TERCERA -> 50400; sp_vx_produccion_m2_guardar / lote_accion / lote_cerrar con tercera > 0 -> 50400,
--      con 0 o NULL no se rechazan por tercera; sp_vx_precios_producto_sembrar no crea filas TERCERA; re-ejecutar el cuerpo de V044 no cambia nada.
--   B) Dona de CEROS sin lecturas (CERO-021, 029, 039, 058, 069 con mantenimiento en julio 2026): sp_vx_resumen_estados con periodo =
--      min_mantenimiento = duracion de su intervencion recortada al periodo; min_apagado = el resto; suma = minutos del periodo;
--      min_encendido = min_evento = 0; estado_actual = estado del ultimo tramo; ciclo nuevo tras la intervencion con reinicia_ciclo = 1.
--      Agosto (sin mantenimiento) = 100 % APAGADO. sp_vx_resumen_estados_cache da lo mismo que sp_vx_resumen_estados (resultado 1).
--      Regresion: CERO-010 (con lecturas) da los mismos valores que el procedimiento ANTERIOR (constantes capturadas antes de aplicar V044).
-- LIMITACION DE CAPTURA (B): sp_vx_resumen_estados devuelve 3 a 6 conjuntos de resultados con formas distintas. INSERT ... EXEC solo admite
--   conjuntos de la misma forma (error 213, comprobado), OPENROWSET/OPENQUERY estan desactivados (Ad Hoc Distributed Queries = 0, sin servidor
--   enlazado de loopback) y no se escribe una variante del procedimiento. Por eso, en B cada caso IMPRIME una fila ESPERADO (calculada aqui desde
--   IntervencionesMantenimiento, con las mismas columnas del resultado 1) seguida de los conjuntos reales; en @r cada grupo queda como INFO
--   y el veredicto es comparar ESPERADO contra el resultado 1 real (y el ciclo contra los resultados 2 y 4). Lo automatico en B son las
--   precondiciones (CEROS sin lecturas, intervenciones presentes) y A completo.
-- Constantes de regresion de CERO-010 (capturadas el 10/12/2026 ejecutando AHORA el sp_vx_resumen_estados ANTERIOR a V044 en VERTEX_PRUEBA,
--   @detalle = 1, @ciclos = 1; CERO-010 tiene 5688 lecturas de 5 min del 01/07 19:05 al 21/07 13:00 y ninguna intervencion):
--   periodo 2026-07-01..2026-08-01 -> resultado 1: desde 07-01 19:05, hasta 07-21 13:00, primer 07-01 19:05, ultimo 07-21 13:00,
--       min_encendido 28420, min_apagado 15, min_evento 0, min_mantenimiento 0, estado_actual ENCENDIDO, sin_corriente 0, sin_senal 0;
--       resultado 2: 1 ciclo (ciclo 1, registros_encendido 5685, con_evento 18, porcentaje 0.3166, estado_evento 0, primera_marca 07-06 08:45);
--       resultado 3: 0 filas; resultado 4: 3 bloques (ENCENDIDO 985 / APAGADO 15 / ENCENDIDO 27435 con 18 marcas, ciclo 1);
--       resultado 5: 1 fila (ciclo 1, completo 0, enc 28420, apag 15); resultado 6: 3 bloques.
--   periodo 2026-07-10..2026-07-11 -> resultado 1: desde 07-10 00:00, hasta 07-11 00:00, min_encendido 1440, apagado 0, evento 0, mant 0, ENCENDIDO;
--       resultado 2: ciclo 1 (registros_encendido 2649, con_evento 3, porcentaje 0.1133, ultimo_registro 07-11 00:00); resultado 3: 0 filas;
--       resultado 4: 1 bloque ENCENDIDO 1440 marcas 0; resultados 5 y 6 iguales a los de julio.
-- Supuestos: actor = usuario 'admin'; cada CERO de B tiene UNA sola intervencion (se suman recortadas sin fusionar traslapes);
--   se pasa @desde/@hasta como DATETIME2(3); caso "0 o NULL pasan" = no hay error 50400 por tercera (puede salir otro error de estado, p. ej. 50409,
--   porque el unico lote/tramo real ya esta TERMINADO / con m2: se informa en el detalle).
-- Imprime OK/FALLO/INFO por prueba; termina con error 51000 si alguna falla.
-- ============================================================
SET NOCOUNT ON;
GO
IF DB_NAME() <> 'VERTEX_PRUEBA'
    RAISERROR (N'Estas pruebas solo se ejecutan en VERTEX_PRUEBA.', 20, 1) WITH LOG;
GO
DECLARE @r TABLE (id INT IDENTITY(1, 1), n NVARCHAR(500), st VARCHAR(5), d NVARCHAR(MAX));
DECLARE @en INT, @em NVARCHAR(400), @x INT, @y INT, @z INT, @v1 INT, @v2 INT, @v3 INT;
DECLARE @adm UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = N'admin');
DECLARE @cal_t SMALLINT = (SELECT valor_id FROM dbo.CatalogosValores WHERE catalogo = 'CALIDAD_PRODUCTO' AND codigo = 'TERCERA');
DECLARE @cal_1 SMALLINT = (SELECT valor_id FROM dbo.CatalogosValores WHERE catalogo = 'CALIDAD_PRODUCTO' AND codigo = 'PRIMERA');
DECLARE @cal_2 SMALLINT = (SELECT valor_id FROM dbo.CatalogosValores WHERE catalogo = 'CALIDAD_PRODUCTO' AND codigo = 'SEGUNDA');
DECLARE @prod INT = (SELECT TOP (1) producto_id FROM dbo.PreciosProducto WHERE calidad_valor_id = @cal_1 AND hasta IS NULL);
DECLARE @fmt INT = (SELECT TOP (1) formato_id FROM dbo.PreciosProducto WHERE calidad_valor_id = @cal_1 AND hasta IS NULL);
DECLARE @lote INT = (SELECT TOP (1) lote_id FROM dbo.ProduccionLotes ORDER BY lote_id);
DECLARE @tramo INT = (SELECT TOP (1) t.tramo_id FROM dbo.ProduccionTramos t WHERE t.lote_id = @lote ORDER BY t.tramo_id);
-- Linea base (para la prueba final de que nada quedo escrito)
DECLARE @b_pp INT = (SELECT COUNT(*) FROM dbo.PreciosProducto);
DECLARE @b_pp_ck INT = (SELECT CHECKSUM_AGG(CHECKSUM(precio_id, calidad_valor_id, desde, ISNULL(hasta, '19000101'), cop_m2, fuente)) FROM dbo.PreciosProducto);
DECLARE @b_cv_ck INT = (SELECT CHECKSUM_AGG(CHECKSUM(valor_id, catalogo, codigo, activo)) FROM dbo.CatalogosValores);
DECLARE @b_au INT = (SELECT COUNT(*) FROM dbo.Auditoria);
DECLARE @b_au_ck INT = (SELECT CHECKSUM_AGG(CHECKSUM(auditoria_id, accion, resultado)) FROM dbo.Auditoria);
DECLARE @b_m2 INT = (SELECT COUNT(*) FROM dbo.ProduccionTramoM2);
DECLARE @b_lo_ck INT = (SELECT CHECKSUM_AGG(CHECKSUM(lote_id, estado)) FROM dbo.ProduccionLotes);
DECLARE @listo BIT = 1;

IF OBJECT_ID(N'dbo.sp_vx_resumen_estados_sin_lecturas', N'P') IS NULL OR @cal_t IS NULL
BEGIN
    INSERT @r (n, st, d) VALUES (N'0a) V044 instalado (procedimiento sin_lecturas y catalogo TERCERA)', 'FALLO', N'Falta aplicar V044 y los R__ de V044 antes de correr estas pruebas.');
    SET @listo = 0;
END
ELSE INSERT @r (n, st, d) VALUES (N'0a) V044 instalado (procedimiento sin_lecturas y catalogo TERCERA)', 'OK', NULL);

IF @listo = 1
BEGIN
-- ============================================================
-- A) TERCERA desactivada
-- ============================================================
-- A1) Catalogo
SELECT @x = activo FROM dbo.CatalogosValores WHERE valor_id = @cal_t;
SELECT @y = COUNT(*) FROM dbo.CatalogosValores WHERE catalogo = 'CALIDAD_PRODUCTO' AND codigo IN ('PRIMERA', 'SEGUNDA') AND activo = 1;
INSERT @r (n, st, d) VALUES (N'A1) CALIDAD_PRODUCTO/TERCERA activo = 0 y PRIMERA/SEGUNDA activas',
    CASE WHEN @x = 0 AND @y = 2 THEN 'OK' ELSE 'FALLO' END, N'esperado tercera 0 y 2 activas; obtenido ' + CAST(@x AS NVARCHAR(5)) + N' y ' + CAST(@y AS NVARCHAR(5)));

-- A2) Precio de TERCERA cerrado
SELECT @x = COUNT(*), @y = SUM(CASE WHEN hasta IS NULL THEN 1 ELSE 0 END), @z = SUM(CASE WHEN hasta > desde AND hasta = '2026-12-10' AND RIGHT(fuente, 7) = N' [V044]' THEN 1 ELSE 0 END)
FROM dbo.PreciosProducto WHERE calidad_valor_id = @cal_t;
INSERT @r (n, st, d) VALUES (N'A2) Precios TERCERA: ninguno abierto; todos con hasta = 2026-12-10 > desde y fuente terminada en '' [V044]''',
    CASE WHEN @x >= 1 AND ISNULL(@y, 0) = 0 AND @z = @x THEN 'OK' ELSE 'FALLO' END,
    N'filas ' + CAST(@x AS NVARCHAR(5)) + N', abiertas ' + CAST(ISNULL(@y, 0) AS NVARCHAR(5)) + N', conformes ' + CAST(ISNULL(@z, 0) AS NVARCHAR(5)));

-- A3) Ningun precio con hasta <= desde
SELECT @x = COUNT(*) FROM dbo.PreciosProducto WHERE hasta IS NOT NULL AND hasta <= desde;
INSERT @r (n, st, d) VALUES (N'A3) Ningun PreciosProducto con hasta <= desde', CASE WHEN @x = 0 THEN 'OK' ELSE 'FALLO' END, N'filas con rango no estricto: ' + CAST(@x AS NVARCHAR(5)));

-- A4) PRIMERA / SEGUNDA vigentes intactas
SELECT @x = COUNT(*), @y = SUM(CASE WHEN cop_m2 = 48000 AND RIGHT(fuente, 7) <> N' [V044]' THEN 1 ELSE 0 END)
FROM dbo.PreciosProducto WHERE calidad_valor_id = @cal_1 AND hasta IS NULL;
SELECT @z = COUNT(*), @v1 = SUM(CASE WHEN cop_m2 = 45600 AND RIGHT(fuente, 7) <> N' [V044]' THEN 1 ELSE 0 END)
FROM dbo.PreciosProducto WHERE calidad_valor_id = @cal_2 AND hasta IS NULL;
INSERT @r (n, st, d) VALUES (N'A4) PRIMERA 48000 y SEGUNDA 45600 siguen vigentes (hasta NULL) y sin marca [V044]',
    CASE WHEN @x = 1 AND @y = 1 AND @z = 1 AND @v1 = 1 THEN 'OK' ELSE 'FALLO' END,
    N'primera vigentes ' + CAST(@x AS NVARCHAR(5)) + N' conformes ' + CAST(ISNULL(@y, 0) AS NVARCHAR(5)) + N'; segunda vigentes ' + CAST(@z AS NVARCHAR(5)) + N' conformes ' + CAST(ISNULL(@v1, 0) AS NVARCHAR(5)));

-- A5) sp_vx_precio_producto_guardar: TERCERA -> 50400; control PRIMERA pasa
SET @en = NULL; SET @em = NULL;
BEGIN TRY
    BEGIN TRAN;
    EXEC dbo.sp_vx_precio_producto_guardar @actor_id = @adm, @calidad = 'TERCERA', @desde = '2027-01-01', @cop_m2 = 1000,
         @fuente = N'Prueba QA V044', @producto_id = @prod, @formato_id = @fmt, @motivo = N'Prueba QA V044: tercera no existe';
    SET @en = 0;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
WHILE @@TRANCOUNT > 0 ROLLBACK;
INSERT @r (n, st, d) VALUES (N'A5a) sp_vx_precio_producto_guardar con TERCERA -> error 50400', CASE WHEN @en = 50400 THEN 'OK' ELSE 'FALLO' END,
    N'esperado 50400; obtenido ' + ISNULL(CAST(@en AS NVARCHAR(10)), N'NULL') + N' ' + ISNULL(@em, N''));
SET @en = NULL; SET @em = NULL;
BEGIN TRY
    BEGIN TRAN;
    EXEC dbo.sp_vx_precio_producto_guardar @actor_id = @adm, @calidad = 'PRIMERA', @desde = '2027-01-01', @cop_m2 = 49000,
         @fuente = N'Prueba QA V044', @producto_id = @prod, @formato_id = @fmt, @motivo = N'Prueba QA V044: control primera';
    SET @en = 0;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
WHILE @@TRANCOUNT > 0 ROLLBACK;
INSERT @r (n, st, d) VALUES (N'A5b) Control: la misma llamada con PRIMERA no da error (el rechazo es por la calidad)', CASE WHEN @en = 0 THEN 'OK' ELSE 'INFO' END,
    N'obtenido ' + ISNULL(CAST(@en AS NVARCHAR(10)), N'NULL') + N' ' + ISNULL(@em, N''));

-- A6) sp_vx_produccion_m2_guardar (tramo real cerrado)
DECLARE @k INT = 0, @tv DECIMAL(12, 2), @etq NVARCHAR(40);
WHILE @k < 3
BEGIN
    SET @k += 1;
    SET @tv = CASE @k WHEN 1 THEN 5 WHEN 2 THEN 0 ELSE NULL END;
    SET @etq = CASE @k WHEN 1 THEN N'tercera = 5' WHEN 2 THEN N'tercera = 0' ELSE N'tercera NULL' END;
    SET @en = NULL; SET @em = NULL;
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.sp_vx_produccion_m2_guardar @actor_id = @adm, @tramo_id = @tramo, @m2_primera = 1, @m2_segunda = 1, @m2_rotura = 1,
             @nota = N'Prueba QA V044 tercera', @m2_tercera = @tv;
        SET @en = 0;
    END TRY
    BEGIN CATCH
        SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
    END CATCH
    WHILE @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r (n, st, d) VALUES (N'A6' + CHAR(96 + @k) + N') sp_vx_produccion_m2_guardar con ' + @etq + CASE WHEN @k = 1 THEN N' -> 50400' ELSE N' no se rechaza por tercera' END,
        CASE WHEN @k = 1 THEN CASE WHEN @en = 50400 THEN 'OK' ELSE 'FALLO' END
             ELSE CASE WHEN @en = 0 OR NOT (@en = 50400 AND @em LIKE N'%tercera%') THEN 'OK' ELSE 'FALLO' END END,
        N'obtenido ' + ISNULL(CAST(@en AS NVARCHAR(10)), N'NULL') + N' ' + ISNULL(@em, N''));
END

-- A7) sp_vx_produccion_lote_accion (accion DETENER con m2)
SET @k = 0;
WHILE @k < 3
BEGIN
    SET @k += 1;
    SET @tv = CASE @k WHEN 1 THEN 5 WHEN 2 THEN 0 ELSE NULL END;
    SET @etq = CASE @k WHEN 1 THEN N'tercera = 5' WHEN 2 THEN N'tercera = 0' ELSE N'tercera NULL' END;
    SET @en = NULL; SET @em = NULL;
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.sp_vx_produccion_lote_accion @actor_id = @adm, @lote_id = @lote, @accion = 'DETENER', @nota = N'Prueba QA V044 tercera',
             @m2_primera = 1, @m2_segunda = 1, @m2_rotura = 1, @m2_tercera = @tv;
        SET @en = 0;
    END TRY
    BEGIN CATCH
        SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
    END CATCH
    WHILE @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r (n, st, d) VALUES (N'A7' + CHAR(96 + @k) + N') sp_vx_produccion_lote_accion con ' + @etq + CASE WHEN @k = 1 THEN N' -> 50400' ELSE N' no se rechaza por tercera' END,
        CASE WHEN @k = 1 THEN CASE WHEN @en = 50400 THEN 'OK' ELSE 'FALLO' END
             ELSE CASE WHEN @en = 0 OR NOT (@en = 50400 AND @em LIKE N'%tercera%') THEN 'OK' ELSE 'FALLO' END END,
        N'obtenido ' + ISNULL(CAST(@en AS NVARCHAR(10)), N'NULL') + N' ' + ISNULL(@em, N''));
END

-- A8) sp_vx_produccion_lote_cerrar: censada > 0, digitada > 0, y 0 / NULL
SET @k = 0;
WHILE @k < 4
BEGIN
    SET @k += 1;
    SET @tv = CASE @k WHEN 1 THEN 5 WHEN 3 THEN 0 ELSE NULL END;                 -- tercera censada
    DECLARE @td DECIMAL(12, 2) = CASE @k WHEN 2 THEN 5 WHEN 3 THEN 0 ELSE NULL END; -- tercera digitada
    SET @etq = CASE @k WHEN 1 THEN N'censada tercera = 5' WHEN 2 THEN N'digitada tercera = 5' WHEN 3 THEN N'tercera 0 y 0' ELSE N'tercera NULL y NULL' END;
    SET @en = NULL; SET @em = NULL;
    BEGIN TRY
        BEGIN TRAN;
        EXEC dbo.sp_vx_produccion_lote_cerrar @actor_id = @adm, @lote_id = @lote, @m2_censado_primera = 1, @m2_censado_segunda = 1, @m2_censado_rotura = 1,
             @m2_censado_tercera = @tv, @m2_digitado_tercera = @td, @nota = N'Prueba QA V044 tercera';
        SET @en = 0;
    END TRY
    BEGIN CATCH
        SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
    END CATCH
    WHILE @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r (n, st, d) VALUES (N'A8' + CHAR(96 + @k) + N') sp_vx_produccion_lote_cerrar con ' + @etq + CASE WHEN @k <= 2 THEN N' -> 50400' ELSE N' no se rechaza por tercera' END,
        CASE WHEN @k <= 2 THEN CASE WHEN @en = 50400 THEN 'OK' ELSE 'FALLO' END
             ELSE CASE WHEN @en = 0 OR NOT (@en = 50400 AND @em LIKE N'%tercera%') THEN 'OK' ELSE 'FALLO' END END,
        N'obtenido ' + ISNULL(CAST(@en AS NVARCHAR(10)), N'NULL') + N' ' + ISNULL(@em, N''));
END

-- A9) sp_vx_precios_producto_sembrar no crea filas TERCERA (se cierran PRIMERA/SEGUNDA dentro de la transaccion para que siembre de verdad)
SET @en = NULL; SET @em = NULL; SET @x = NULL; SET @y = NULL; SET @z = NULL;
DECLARE @t0 INT = (SELECT COUNT(*) FROM dbo.PreciosProducto WHERE calidad_valor_id = @cal_t);
BEGIN TRY
    BEGIN TRAN;
    UPDATE dbo.PreciosProducto SET hasta = '2026-07-31' WHERE calidad_valor_id IN (@cal_1, @cal_2) AND hasta IS NULL;
    CREATE TABLE #sb (sembrados INT);
    INSERT #sb EXEC dbo.sp_vx_precios_producto_sembrar @actor_id = @adm, @motivo = N'Prueba QA V044: sembrar sin tercera', @desde = '2026-08-01';
    SELECT @x = sembrados FROM #sb;
    SELECT @y = COUNT(*) FROM dbo.PreciosProducto WHERE calidad_valor_id = @cal_t;
    SELECT @z = COUNT(*) FROM dbo.PreciosProducto WHERE calidad_valor_id IN (@cal_1, @cal_2) AND hasta IS NULL AND desde = '2026-08-01';
    DROP TABLE #sb;
    SET @en = 0;
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
WHILE @@TRANCOUNT > 0 ROLLBACK;
INSERT @r (n, st, d) VALUES (N'A9) sp_vx_precios_producto_sembrar: siembra PRIMERA/SEGUNDA y ninguna fila TERCERA nueva',
    CASE WHEN @en = 0 AND @y = @t0 AND ISNULL(@x, 0) >= 1 AND @z = @x THEN 'OK' WHEN @en <> 0 THEN 'FALLO' ELSE 'FALLO' END,
    N'error ' + ISNULL(CAST(@en AS NVARCHAR(10)), N'NULL') + N' ' + ISNULL(@em, N'') + N'; sembrados ' + ISNULL(CAST(@x AS NVARCHAR(10)), N'NULL')
    + N'; PRIMERA/SEGUNDA nuevas ' + ISNULL(CAST(@z AS NVARCHAR(10)), N'NULL') + N'; filas TERCERA antes ' + CAST(@t0 AS NVARCHAR(10)) + N' despues ' + ISNULL(CAST(@y AS NVARCHAR(10)), N'NULL'));

-- A10) Idempotencia: re-ejecutar el cuerpo de V044 (copia de sus dos bloques IF, sin BEGIN/COMMIT propios) no cambia nada
DECLARE @i_ck1 INT, @i_ck2 INT, @i_cv1 INT, @i_cv2 INT, @rc1 INT = -1, @rc2 INT = -1;
SET @en = NULL; SET @em = NULL;
BEGIN TRY
    BEGIN TRAN;
    SET @i_ck1 = (SELECT CHECKSUM_AGG(CHECKSUM(precio_id, calidad_valor_id, desde, ISNULL(hasta, '19000101'), cop_m2, fuente)) FROM dbo.PreciosProducto);
    SET @i_cv1 = (SELECT CHECKSUM_AGG(CHECKSUM(valor_id, catalogo, codigo, activo)) FROM dbo.CatalogosValores);
    IF EXISTS (SELECT 1 FROM dbo.CatalogosValores WHERE catalogo = 'CALIDAD_PRODUCTO' AND codigo = 'TERCERA' AND activo = 1)
    BEGIN
        UPDATE dbo.CatalogosValores SET activo = 0 WHERE catalogo = 'CALIDAD_PRODUCTO' AND codigo = 'TERCERA';
        SET @rc1 = @@ROWCOUNT;
    END
    IF EXISTS (SELECT 1 FROM dbo.PreciosProducto p JOIN dbo.CatalogosValores c ON c.valor_id = p.calidad_valor_id
               WHERE c.catalogo = 'CALIDAD_PRODUCTO' AND c.codigo = 'TERCERA' AND p.hasta IS NULL)
    BEGIN
        UPDATE p SET hasta = CASE WHEN p.desde < '2026-12-10' THEN CAST('2026-12-10' AS DATE) ELSE DATEADD(DAY, 1, p.desde) END,
                     fuente = LEFT(p.fuente, 293) + N' [V044]'
        FROM dbo.PreciosProducto p JOIN dbo.CatalogosValores c ON c.valor_id = p.calidad_valor_id
        WHERE c.catalogo = 'CALIDAD_PRODUCTO' AND c.codigo = 'TERCERA' AND p.hasta IS NULL;
        SET @rc2 = @@ROWCOUNT;
    END
    SET @i_ck2 = (SELECT CHECKSUM_AGG(CHECKSUM(precio_id, calidad_valor_id, desde, ISNULL(hasta, '19000101'), cop_m2, fuente)) FROM dbo.PreciosProducto);
    SET @i_cv2 = (SELECT CHECKSUM_AGG(CHECKSUM(valor_id, catalogo, codigo, activo)) FROM dbo.CatalogosValores);
END TRY
BEGIN CATCH
    SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
END CATCH
WHILE @@TRANCOUNT > 0 ROLLBACK;
INSERT @r (n, st, d) VALUES (N'A10) Re-ejecutar el cuerpo de V044 no cambia nada (ni catalogo ni precios)',
    CASE WHEN @en IS NULL AND @rc1 = -1 AND @rc2 = -1 AND @i_ck1 = @i_ck2 AND @i_cv1 = @i_cv2 THEN 'OK' ELSE 'FALLO' END,
    N'filas tocadas catalogo ' + CAST(@rc1 AS NVARCHAR(10)) + N' / precios ' + CAST(@rc2 AS NVARCHAR(10)) + N' (-1 = el IF no entro); checksums iguales: '
    + CASE WHEN @i_ck1 = @i_ck2 AND @i_cv1 = @i_cv2 THEN N'si' ELSE N'no' END + ISNULL(N'; error ' + CAST(@en AS NVARCHAR(10)) + N' ' + @em, N''));

-- ============================================================
-- B) Dona de CEROS sin lecturas
-- ============================================================
-- B0) Precondiciones automaticas
DECLARE @cod VARCHAR(30), @eid UNIQUEIDENTIFIER, @enum SMALLINT, @nl INT, @ni INT;
DECLARE cb CURSOR LOCAL FAST_FORWARD FOR
    SELECT e.codigo, e.equipo_id FROM dbo.EquiposCero e WHERE e.codigo IN ('CERO-021', 'CERO-029', 'CERO-039', 'CERO-058', 'CERO-069') ORDER BY e.codigo;
OPEN cb; FETCH NEXT FROM cb INTO @cod, @eid;
WHILE @@FETCH_STATUS = 0
BEGIN
    SELECT @nl = COUNT(*) FROM dbo.LecturasInversor5min l JOIN dbo.Equipos q ON q.equipo_num = l.equipo_num WHERE q.equipo_id = @eid;
    SELECT @ni = COUNT(*) FROM dbo.IntervencionesMantenimiento i WHERE i.equipo_id = @eid AND i.reinicia_ciclo = 1 AND i.fecha_inicio >= '2026-07-01' AND i.fecha_inicio < '2026-08-01';
    INSERT @r (n, st, d) VALUES (N'B0) ' + @cod + N': sin lecturas y con una intervencion de julio que reinicia ciclo', CASE WHEN @nl = 0 AND @ni = 1 THEN 'OK' ELSE 'FALLO' END,
        N'lecturas ' + CAST(@nl AS NVARCHAR(10)) + N' (esperado 0); intervenciones julio con reinicia_ciclo ' + CAST(@ni AS NVARCHAR(10)) + N' (esperado 1)');
    FETCH NEXT FROM cb INTO @cod, @eid;
END
CLOSE cb; DEALLOCATE cb;
SELECT @x = COUNT(*) FROM dbo.LecturasInversor5min l JOIN dbo.Equipos q ON q.equipo_num = l.equipo_num JOIN dbo.EquiposCero e ON e.equipo_id = q.equipo_id WHERE e.codigo = 'CERO-010';
INSERT @r (n, st, d) VALUES (N'B0) CERO-010 (regresion) tiene lecturas (5688 esperadas)', CASE WHEN @x = 5688 THEN 'OK' ELSE 'FALLO' END, N'lecturas ' + CAST(@x AS NVARCHAR(10)));
-- Vistas previas para el orquestador (B: veredicto = comparar ESPERADO contra el resultado real)
PRINT '#### B: para cada caso se imprime una fila ESPERADO y despues los conjuntos REALES (resultado 1 = resumen, 2 = ciclos, 3 = mantenimientos, 4 = bloques, 5/6 = ciclos completos).';
PRINT '#### Veredicto: ESPERADO.min_mantenimiento = real.min_mantenimiento; ESPERADO.min_apagado = real.min_apagado; suma = periodo; min_encendido = min_evento = 0; estado_actual igual; nro de ciclos del resultado 2 = ciclos_esperados.';
-- ============================================================
-- B1..B4) Impresion: cinco CEROS x cinco periodos con @detalle = 1, @ciclos = 1; mas el procedimiento _cache y @detalle = 0
-- ============================================================
DECLARE @d DATETIME2(3), @h DATETIME2(3);
DECLARE @mm DECIMAL(18, 6), @ult DATETIME2(3), @nc INT, @tot DECIMAL(18, 6);
DECLARE @w TABLE (etq VARCHAR(20), d DATETIME2(3), h DATETIME2(3));
DECLARE cb CURSOR LOCAL FAST_FORWARD FOR
    SELECT e.codigo, e.equipo_id FROM dbo.EquiposCero e WHERE e.codigo IN ('CERO-021', 'CERO-029', 'CERO-039', 'CERO-058', 'CERO-069') ORDER BY e.codigo;
OPEN cb; FETCH NEXT FROM cb INTO @cod, @eid;
WHILE @@FETCH_STATUS = 0
BEGIN
    DELETE @w;
    INSERT @w VALUES ('julio completo', '2026-07-01', '2026-08-01'), ('dia 01/07 (antes)', '2026-07-01', '2026-07-02');
    INSERT @w SELECT 'dia de inicio', CAST(CAST(i.fecha_inicio AS DATE) AS DATETIME2(3)), DATEADD(DAY, 1, CAST(CAST(i.fecha_inicio AS DATE) AS DATETIME2(3)))
              FROM dbo.IntervencionesMantenimiento i WHERE i.equipo_id = @eid AND i.reinicia_ciclo = 1;
    INSERT @w SELECT 'dia de fin', CAST(CAST(i.fecha_fin AS DATE) AS DATETIME2(3)), DATEADD(DAY, 1, CAST(CAST(i.fecha_fin AS DATE) AS DATETIME2(3)))
              FROM dbo.IntervencionesMantenimiento i WHERE i.equipo_id = @eid AND i.reinicia_ciclo = 1;
    INSERT @w VALUES ('agosto completo', '2026-08-01', '2026-09-01');
    DECLARE cw CURSOR LOCAL FAST_FORWARD FOR SELECT etq, d, h FROM @w ORDER BY d, h;
    OPEN cw; FETCH NEXT FROM cw INTO @etq, @d, @h;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        SELECT @mm = ISNULL(SUM(DATEDIFF_BIG(SECOND, x.ini, x.fin)), 0) / 60.0, @ult = MAX(x.fin)
        FROM dbo.IntervencionesMantenimiento i
        CROSS APPLY (SELECT CASE WHEN i.fecha_inicio < @d THEN @d ELSE CAST(i.fecha_inicio AS DATETIME2(3)) END AS ini,
                            CASE WHEN ISNULL(i.fecha_fin, i.fecha_inicio) > @h THEN @h ELSE CAST(ISNULL(i.fecha_fin, i.fecha_inicio) AS DATETIME2(3)) END AS fin) x
        WHERE i.equipo_id = @eid AND x.fin > x.ini;
        SET @tot = DATEDIFF_BIG(SECOND, @d, @h) / 60.0;
        SELECT @nc = 1 + COUNT(DISTINCT ISNULL(i.fecha_corte_ciclo, ISNULL(i.fecha_fin, i.fecha_inicio)))
        FROM dbo.IntervencionesMantenimiento i
        WHERE i.equipo_id = @eid AND i.reinicia_ciclo = 1
          AND ISNULL(i.fecha_corte_ciclo, ISNULL(i.fecha_fin, i.fecha_inicio)) > @d AND ISNULL(i.fecha_corte_ciclo, ISNULL(i.fecha_fin, i.fecha_inicio)) <= @h;
        PRINT '#### B | ' + @cod + ' | ' + @etq + ' | ' + CONVERT(VARCHAR(19), @d, 120) + ' -> ' + CONVERT(VARCHAR(19), @h, 120);
        SELECT 'ESPERADO' AS fila, @cod AS equipo_codigo, @d AS desde, @h AS hasta, CAST(0 AS DECIMAL(18, 6)) AS min_encendido,
               @tot - @mm AS min_apagado, CAST(0 AS DECIMAL(18, 6)) AS min_evento, @mm AS min_mantenimiento, @tot AS suma_periodo,
               CASE WHEN @ult = @h THEN 'MANTENIMIENTO' ELSE 'APAGADO' END AS estado_actual, @nc AS ciclos_esperados;
        EXEC dbo.sp_vx_resumen_estados @equipo_codigo = @cod, @desde = @d, @hasta = @h, @detalle = 1, @ciclos = 1;
        IF @etq IN ('julio completo', 'dia de inicio')
        BEGIN
            PRINT '#### B | ' + @cod + ' | ' + @etq + ' | sp_vx_resumen_estados_cache (resultado 1 debe ser igual al de arriba)';
            EXEC dbo.sp_vx_resumen_estados_cache @equipo_codigo = @cod, @desde = @d, @hasta = @h, @detalle = 0, @ciclos = 0;
        END
        FETCH NEXT FROM cw INTO @etq, @d, @h;
    END
    CLOSE cw; DEALLOCATE cw;
    FETCH NEXT FROM cb INTO @cod, @eid;
END
CLOSE cb; DEALLOCATE cb;

-- Con @dias en lugar de @desde (sin lecturas: desde = hasta - @dias) y sin periodo (fila vacia)
PRINT '#### B | CERO-021 | @hasta = 2026-08-01 y @dias = 30 (esperado: desde 2026-07-02, mantenimiento recortado a [2026-07-17 14:50, 2026-07-18 17:00] = 1570 min, apagado 41630)';
EXEC dbo.sp_vx_resumen_estados @equipo_codigo = 'CERO-021', @hasta = '2026-08-01', @dias = 30;
PRINT '#### B | CERO-021 | sin @desde/@hasta (esperado: una fila con desde/hasta/estado_actual NULL y minutos 0)';
EXEC dbo.sp_vx_resumen_estados @equipo_codigo = 'CERO-021';

-- ============================================================
-- B5) Regresion CERO-010 (con lecturas): comparar con las constantes del encabezado
-- ============================================================
PRINT '#### B5 | CERO-010 | julio: ESPERADO (constantes del procedimiento anterior)';
SELECT 'ESPERADO' AS fila, 'CERO-010' AS equipo_codigo, CAST('2026-07-01 19:05' AS DATETIME2(3)) AS desde, CAST('2026-07-21 13:00' AS DATETIME2(3)) AS hasta,
       CAST('2026-07-01 19:05' AS DATETIME2(3)) AS primer_registro, CAST('2026-07-21 13:00' AS DATETIME2(3)) AS ultimo_registro,
       28420.0 AS min_encendido, 15.0 AS min_apagado, 0.0 AS min_evento, 0.0 AS min_mantenimiento, 'ENCENDIDO' AS estado_actual,
       0 AS registros_sin_corriente_ni_estado, 0.0 AS min_sin_senal,
       '2:1 ciclo (5685 enc, 18 con evento, 0.3166, evento 0); 3:0 filas; 4:3 bloques ENC 985/APAG 15/ENC 27435; 5:1 fila; 6:3 bloques' AS conjuntos;
EXEC dbo.sp_vx_resumen_estados @equipo_codigo = 'CERO-010', @desde = '2026-07-01', @hasta = '2026-08-01', @detalle = 1, @ciclos = 1;
PRINT '#### B5 | CERO-010 | dia 2026-07-10: ESPERADO';
SELECT 'ESPERADO' AS fila, 'CERO-010' AS equipo_codigo, CAST('2026-07-10' AS DATETIME2(3)) AS desde, CAST('2026-07-11' AS DATETIME2(3)) AS hasta,
       CAST('2026-07-01 19:05' AS DATETIME2(3)) AS primer_registro, CAST('2026-07-21 13:00' AS DATETIME2(3)) AS ultimo_registro,
       1440.0 AS min_encendido, 0.0 AS min_apagado, 0.0 AS min_evento, 0.0 AS min_mantenimiento, 'ENCENDIDO' AS estado_actual,
       0 AS registros_sin_corriente_ni_estado, 0.0 AS min_sin_senal,
       '2:ciclo 1 (2649 enc, 3 con evento, 0.1133, ultimo_registro 07-11 00:00); 3:0 filas; 4:1 bloque ENC 1440; 5 y 6 como julio' AS conjuntos;
EXEC dbo.sp_vx_resumen_estados @equipo_codigo = 'CERO-010', @desde = '2026-07-10', @hasta = '2026-07-11', @detalle = 1, @ciclos = 1;
PRINT '#### B5 | CERO-010 | _cache julio (resultado 1 igual al ESPERADO de julio)';
EXEC dbo.sp_vx_resumen_estados_cache @equipo_codigo = 'CERO-010', @desde = '2026-07-01', @hasta = '2026-08-01', @detalle = 0, @ciclos = 0;

-- Resumen de B en @r (veredicto manual) y A5..A10 ya evaluados arriba
INSERT @r (n, st, d) VALUES (N'B1) Dona sin lecturas: 5 CEROS x (julio, dia antes, dia de inicio, dia de fin, agosto) + @dias + sin periodo', 'INFO', N'Comparar la fila ESPERADO con el resultado 1 real de cada caso (impresion arriba)');
INSERT @r (n, st, d) VALUES (N'B2) sp_vx_resumen_estados_cache == sp_vx_resumen_estados (resultado 1) en julio y dia de inicio de los 5 CEROS', 'INFO', N'Comparar los dos resultados 1 consecutivos impresos arriba');
INSERT @r (n, st, d) VALUES (N'B3) Ciclo nuevo tras la intervencion (reinicia_ciclo = 1): resultado 2 con ciclos_esperados filas; en el resultado 4 el APAGADO posterior tiene ciclo mayor que el anterior', 'INFO', N'Ver resultados 2 y 4 impresos arriba');
INSERT @r (n, st, d) VALUES (N'B4) Agosto = 100 % APAGADO (min_apagado = 44640, mantenimiento 0)', 'INFO', N'Ver caso agosto completo de cada CERO');
INSERT @r (n, st, d) VALUES (N'B5) Regresion CERO-010 igual al procedimiento anterior (constantes del encabezado)', 'INFO', N'Comparar ESPERADO y real de julio y del dia 2026-07-10, y el _cache de julio');
END   -- IF @listo

-- Nada quedo escrito
DECLARE @a_pp_ck INT = (SELECT CHECKSUM_AGG(CHECKSUM(precio_id, calidad_valor_id, desde, ISNULL(hasta, '19000101'), cop_m2, fuente)) FROM dbo.PreciosProducto);
DECLARE @a_cv_ck INT = (SELECT CHECKSUM_AGG(CHECKSUM(valor_id, catalogo, codigo, activo)) FROM dbo.CatalogosValores);
DECLARE @a_au_ck INT = (SELECT CHECKSUM_AGG(CHECKSUM(auditoria_id, accion, resultado)) FROM dbo.Auditoria);
DECLARE @a_lo_ck INT = (SELECT CHECKSUM_AGG(CHECKSUM(lote_id, estado)) FROM dbo.ProduccionLotes);
INSERT @r (n, st, d) VALUES (N'Z) Nada quedo escrito (PreciosProducto, CatalogosValores, Auditoria, ProduccionTramoM2, ProduccionLotes)',
    CASE WHEN @@TRANCOUNT = 0 AND @a_pp_ck = @b_pp_ck AND @b_pp = (SELECT COUNT(*) FROM dbo.PreciosProducto) AND @a_cv_ck = @b_cv_ck
              AND @a_au_ck = @b_au_ck AND @b_au = (SELECT COUNT(*) FROM dbo.Auditoria) AND @b_m2 = (SELECT COUNT(*) FROM dbo.ProduccionTramoM2) AND @a_lo_ck = @b_lo_ck THEN 'OK' ELSE 'FALLO' END,
    N'trancount ' + CAST(@@TRANCOUNT AS NVARCHAR(5)));

SELECT id, n AS prueba, st AS resultado, d AS detalle FROM @r ORDER BY id;
SELECT SUM(CASE WHEN st = 'OK' THEN 1 ELSE 0 END) AS ok, SUM(CASE WHEN st = 'FALLO' THEN 1 ELSE 0 END) AS fallo, SUM(CASE WHEN st = 'INFO' THEN 1 ELSE 0 END) AS info FROM @r;
IF EXISTS (SELECT 1 FROM @r WHERE st = 'FALLO')
    RAISERROR (N'V044: hay pruebas en FALLO.', 16, 1);
GO
