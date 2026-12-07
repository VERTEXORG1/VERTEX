SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- S2_B_lecturas_pruebas.sql  (F07 · S2 · grupo B)
-- Pruebas de los procedimientos de parametros, lecturas, eventos, sesiones, interrupciones y estados.
-- Ejecutar SOLO en la base de pruebas (bash vx_prueba.sh database/tests/S2_B_lecturas_pruebas.sql).
-- Cada caso crea sus datos (cajas L1-C01 y L1-C02 del esquema, tomas 1 a 4, dos nodos, cuatro inversores y un CERO) dentro de
-- BEGIN TRAN ... ROLLBACK: no queda nada. Sale con error 51000 si algun caso falla. Fechas de julio de 2026 (la base esta vacia).
-- ============================================================

SET NOCOUNT ON;
GO

IF DB_NAME() <> 'VERTEX_PRUEBA'
    RAISERROR (N'Estas pruebas solo se ejecutan en la base de pruebas.', 20, 1) WITH LOG;
GO

IF OBJECT_ID('tempdb..#res_b') IS NOT NULL DROP TABLE #res_b;
CREATE TABLE #res_b (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
GO

IF OBJECT_ID('tempdb..#tn') IS NOT NULL DROP TABLE #tn;
CREATE TABLE #tn (k TINYINT PRIMARY KEY, num SMALLINT NOT NULL, caja VARCHAR(8) NOT NULL);
GO

CREATE OR ALTER PROCEDURE #ok @nombre NVARCHAR(200), @cond BIT, @detalle NVARCHAR(500) = NULL
AS INSERT INTO #res_b VALUES (@nombre, ISNULL(@cond, 0), @detalle);
GO

-- Datos comunes de cada caso (dentro de la transaccion del caso)
CREATE OR ALTER PROCEDURE #setup
AS
BEGIN
    -- Estructura propia (linea nueva con numero libre, 2 cajas y 4 tomas): no depende de lo que traiga la base (minada o limpia)
    DECLARE @pl UNIQUEIDENTIFIER = (SELECT TOP (1) planta_id FROM dbo.Plantas ORDER BY planta_num);
    DECLARE @ar UNIQUEIDENTIFIER = ISNULL((SELECT TOP (1) area_id FROM dbo.Lineas ORDER BY numero), '22222222-2222-2222-2222-222222222201');
    DECLARE @lnum TINYINT = (SELECT ISNULL(MAX(numero), 0) + 1 FROM dbo.Lineas WHERE planta_id = @pl);
    DECLARE @ln UNIQUEIDENTIFIER = NEWID(), @caja1 UNIQUEIDENTIFIER = NEWID(), @caja2 UNIQUEIDENTIFIER = NEWID();
    INSERT INTO dbo.Lineas (linea_id, area_id, codigo, nombre, planta_id, numero) VALUES (@ln, @ar, 'L' + CAST(@lnum AS VARCHAR(3)), N'Linea prueba B', @pl, @lnum);
    INSERT INTO dbo.CajasInversores (caja_id, linea, posicion, linea_id, activa) VALUES (@caja1, @lnum, 1, @ln, 1), (@caja2, @lnum, 2, @ln, 1);
    DECLARE @tm TABLE (k TINYINT, caja_id UNIQUEIDENTIFIER, numero TINYINT);
    INSERT INTO @tm VALUES (1, @caja1, 1), (2, @caja1, 2), (3, @caja2, 1), (4, @caja2, 2);
    INSERT INTO dbo.Tomas (caja_id, numero) SELECT caja_id, numero FROM @tm ORDER BY k;
    DELETE FROM #tn;
    INSERT INTO #tn (k, num, caja) SELECT m.k, t.toma_num, c.codigo FROM @tm m JOIN dbo.Tomas t ON t.caja_id = m.caja_id AND t.numero = m.numero JOIN dbo.CajasInversores c ON c.caja_id = m.caja_id;
    DECLARE @modelo SMALLINT = (SELECT TOP (1) modelo_inversor_id FROM dbo.ModelosInversor WHERE modelo = N'GA500');
    INSERT INTO dbo.Usuarios (username, nombre, email, password_hash) VALUES ('tb_admin', N'Prueba B', N'tb_admin@prueba.test', '$2b$PRUEBA');
    INSERT INTO dbo.UsuarioRoles (usuario_id, rol_id) SELECT usuario_id, '11111111-1111-1111-1111-111111111101' FROM dbo.Usuarios WHERE username = 'tb_admin';
    INSERT INTO dbo.Dispositivos (codigo, nombre, tipo) VALUES ('TB-NODO-A', N'Nodo A', 'NODO'), ('TB-NODO-B', N'Nodo B', 'NODO');
    INSERT INTO dbo.Nodos (mac, nombre, dispositivo_id, tipo)
    SELECT CASE codigo WHEN 'TB-NODO-A' THEN 'AABB00000001' ELSE 'AABB00000002' END, nombre, dispositivo_id, 'CAJA' FROM dbo.Dispositivos WHERE codigo LIKE 'TB-NODO-%';
    INSERT INTO dbo.AsignacionNodoCaja (nodo_id, caja_id, desde, motivo)
    SELECT n.nodo_id, CASE n.mac WHEN 'AABB00000001' THEN @caja1 ELSE @caja2 END, '2025-06-01', N'prueba' FROM dbo.Nodos n WHERE n.mac LIKE 'AABB0000000_';
    INSERT INTO dbo.Inversores (modelo, serie, modelo_inversor_id) VALUES (N'GA500', 'TB-INV-1', @modelo), (N'GA500', 'TB-INV-2', @modelo), (N'GA500', 'TB-INV-3', @modelo), (N'GA500', 'TB-INV-4', @modelo);
    INSERT INTO dbo.Equipos (codigo, nombre, tipo_equipo_id, perfil_id, area_id, planta_id, tipo_equipo_num)
    VALUES ('TB-CERO-1', N'CERO de prueba', '33333333-3333-3333-3333-333333333301', '33333333-3333-3333-3333-333333333302',
            '22222222-2222-2222-2222-222222222201', 'AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA', 1);
    INSERT INTO dbo.TomaInversorHistorial (toma_id, inversor_id, equipo_id, desde, motivo)
    SELECT t.toma_id, i.inversor_id, CASE n.k WHEN 1 THEN (SELECT equipo_id FROM dbo.Equipos WHERE codigo = 'TB-CERO-1') END, '2025-06-01', N'prueba'
    FROM dbo.Tomas t JOIN #tn n ON n.num = t.toma_num JOIN dbo.Inversores i ON i.serie = CONCAT('TB-INV-', n.k);
END
GO

-- Genera ventanas de 5 min de una toma en la tabla ancha (directo)
CREATE OR ALTER PROCEDURE #ventanas @toma SMALLINT, @desde DATETIME2(0), @n INT, @seg SMALLINT, @corr SMALLINT, @eq SMALLINT = NULL, @bus SMALLINT = 560, @busmin SMALLINT = 555
AS
BEGIN
    INSERT INTO dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, corr_prom_ca,
                                          bus_dc_prom_v, bus_dc_min_v, frec_ref_chz, frec_prom_chz, atraso_min, calidad, origen)
    SELECT DATEADD(MINUTE, 5 * k.n, @desde), @toma, (SELECT i.inversor_num FROM dbo.Inversores i WHERE i.serie = CONCAT('TB-INV-', (SELECT k FROM #tn WHERE num = @toma))), @eq,
           @seg, 0, 300, CASE WHEN @seg > 0 THEN 1 ELSE 0 END, CASE WHEN @seg > 0 THEN @corr ELSE 0 END, @bus, @busmin, 4500, 4500, 0, 0, 2
    FROM (SELECT TOP (@n) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS n FROM sys.all_objects) k;
END
GO

-- ============================================================
-- Caso 1: captura de un lote por toma -> tablas anchas y eventos
-- ============================================================
BEGIN TRY
    DECLARE @dd TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
    BEGIN TRAN;
    EXEC #setup;
    DECLARE @t1 SMALLINT = (SELECT num FROM #tn WHERE k = 1), @t2 SMALLINT = (SELECT num FROM #tn WHERE k = 2), @t3 SMALLINT = (SELECT num FROM #tn WHERE k = 3), @c1 VARCHAR(8) = (SELECT caja FROM #tn WHERE k = 1);
    DECLARE @eq SMALLINT = (SELECT equipo_num FROM dbo.Equipos WHERE codigo = 'TB-CERO-1');
    DECLARE @lote NVARCHAR(MAX) = N'[
      {"instante":"2025-10-01T00:05:00","nodo":{"rssi_prom_dbm":-61,"rssi_min_dbm":-70,"canal":6,"uptime_s":3600,"heap_libre_kb":180,"t_nodo_c":41,"bssid":"AABBCCDDEEFF"},
       "tomas":[{"toma_num":1,"seg_marcha":300,"arranques":0,"muestras":300,"estado_bits":1,"frec_ref_chz":4500,"frec_prom_chz":4500,"corr_prom_ca":210,"bus_dc_prom_v":560,"bus_dc_min_v":555},
                {"toma_num":2,"seg_marcha":0,"arranques":0,"muestras":300,"estado_bits":0}]},
      {"instante":"2025-10-01T00:10:00","nodo":{"uptime_s":3900},
       "tomas":[{"toma_num":1,"seg_marcha":300,"arranques":1,"muestras":300,"estado_bits":1,"frec_ref_chz":4800,"frec_prom_chz":4800,"corr_pico_arranque_ca":900,"corr_prom_ca":230},
                {"toma_num":2,"seg_marcha":0,"arranques":0,"muestras":300,"estado_bits":0}]},
      {"instante":"2025-10-01T00:15:00","nodo":{"uptime_s":4200},
       "tomas":[{"toma_num":1,"seg_marcha":120,"arranques":0,"muestras":300,"estado_bits":8,"falla_codigo":7,"falla_bits":1,"frec_ref_chz":4800},
                {"toma_num":2,"seg_marcha":0,"arranques":0,"muestras":300,"estado_bits":0}]}]';
    SET @lote = REPLACE(REPLACE(REPLACE(REPLACE(@lote, '"toma_num":1,', '"toma_num":@@T1@@,'), '"toma_num":2,', '"toma_num":@@T2@@,'), '@@T1@@', CAST(@t1 AS VARCHAR(6))), '@@T2@@', CAST(@t2 AS VARCHAR(6)));
    DECLARE @r TABLE (recibidas INT, nuevas INT, duplicadas INT, mediciones INT, ventanas_nodo INT, eventos INT, omitidas INT);
    INSERT INTO @r EXEC dbo.sp_vx_captura_lote_recibir @dispositivo_codigo = 'TB-NODO-A', @lecturas = @lote, @provenance = 'SIMULADA';
    DECLARE @n_inv INT = (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE instante >= '2025-10-01' AND instante < '2025-10-02' AND toma_num IN (@t1, @t2));
    DECLARE @n_nodo INT = (SELECT COUNT(*) FROM dbo.LecturasNodo5min l JOIN dbo.Nodos n ON n.nodo_num = l.nodo_num WHERE n.mac = 'AABB00000001' AND l.instante >= '2025-10-01' AND l.instante < '2025-10-02');
    INSERT INTO @dd SELECT N'1.1 captura: 6 filas en la tabla ancha y 3 de nodo', CASE WHEN @n_inv = 6 AND @n_nodo = 3 THEN 1 ELSE 0 END, CONCAT(@n_inv, '/', @n_nodo);
    INSERT INTO @dd SELECT N'1.2 resultado trae las columnas de siempre y las nuevas', CASE WHEN (SELECT recibidas FROM @r) = 6 AND (SELECT nuevas FROM @r) = 6 AND (SELECT mediciones FROM @r) = 0
                                                                   AND (SELECT ventanas_nodo FROM @r) = 3 AND (SELECT eventos FROM @r) >= 3 THEN 1 ELSE 0 END, NULL;
    INSERT INTO @dd SELECT N'1.3 toma 1 con CERO, toma 2 sin CERO', CASE WHEN (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE toma_num = @t1 AND instante >= '2025-10-01' AND equipo_num = @eq) = 3
                                                       AND (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE toma_num = @t2 AND instante >= '2025-10-01' AND equipo_num IS NULL) = 3 THEN 1 ELSE 0 END, NULL;
    INSERT INTO @dd SELECT N'1.4 lote guardado comprimido sin raw_payload', CASE WHEN EXISTS (SELECT 1 FROM dbo.RegistrosOriginales o JOIN dbo.Dispositivos d ON d.dispositivo_id = o.dispositivo_id
                                                                         WHERE d.codigo = 'TB-NODO-A' AND o.raw_payload IS NULL AND o.payload_comprimido IS NOT NULL
                                                                           AND CAST(DECOMPRESS(o.payload_comprimido) AS NVARCHAR(MAX)) LIKE N'%toma_num%') THEN 1 ELSE 0 END, NULL;
    INSERT INTO @dd SELECT N'1.5 eventos: cambio de frecuencia, arranque con pico y falla', CASE WHEN
        EXISTS (SELECT 1 FROM dbo.EventosInversor WHERE toma_num = @t1 AND tipo = 'CAMBIO_FRECUENCIA' AND valor_antes = 4500 AND valor_despues = 4800 AND instante = '2025-10-01T00:10:00')
        AND EXISTS (SELECT 1 FROM dbo.EventosInversor WHERE toma_num = @t1 AND tipo = 'ARRANQUE' AND valor_despues = 900)
        AND EXISTS (SELECT 1 FROM dbo.EventosInversor WHERE toma_num = @t1 AND tipo = 'FALLA' AND valor_despues = 7 AND origen = 2) THEN 1 ELSE 0 END, NULL;
    DECLARE @r2 TABLE (recibidas INT, nuevas INT, duplicadas INT, mediciones INT, ventanas_nodo INT, eventos INT, omitidas INT);
    INSERT INTO @r2 EXEC dbo.sp_vx_captura_lote_recibir @dispositivo_codigo = 'TB-NODO-A', @lecturas = @lote, @provenance = 'SIMULADA';
    INSERT INTO @dd SELECT N'1.6 reenviar el mismo lote no duplica nada', CASE WHEN (SELECT nuevas FROM @r2) = 0 AND (SELECT duplicadas FROM @r2) = 6 AND (SELECT eventos FROM @r2) = 0
                                                              AND (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE instante >= '2025-10-01' AND toma_num IN (@t1, @t2)) = 6 THEN 1 ELSE 0 END, NULL;
    BEGIN TRY
        EXEC dbo.sp_vx_captura_lote_recibir @dispositivo_codigo = 'TB-NODO-A', @lecturas = N'[{"instante":"2025-10-01T00:07:00","tomas":[{"toma_num":1,"seg_marcha":0}]}]', @provenance = 'SIMULADA';
        INSERT INTO @dd SELECT N'1.7 instante fuera de la rejilla de 5 min se rechaza', 0, N'No fallo';
    END TRY
    BEGIN CATCH
        INSERT INTO @dd SELECT N'1.7 instante fuera de la rejilla de 5 min se rechaza', CASE WHEN ERROR_NUMBER() = 50400 THEN 1 ELSE 0 END, ERROR_MESSAGE();
    END CATCH
    ROLLBACK;
    INSERT INTO #res_b SELECT nombre, ok, detalle FROM @dd;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #res_b VALUES (N'1 captura (error inesperado)', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()));
END CATCH
GO

-- ============================================================
-- Caso 2: estados con hueco = SIN_SENAL (nunca MANTENIMIENTO) y contrato de los resumenes
-- ============================================================
BEGIN TRY
    DECLARE @dd TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
    BEGIN TRAN;
    EXEC #setup;
    DECLARE @t1 SMALLINT = (SELECT num FROM #tn WHERE k = 1), @t2 SMALLINT = (SELECT num FROM #tn WHERE k = 2), @t3 SMALLINT = (SELECT num FROM #tn WHERE k = 3), @c1 VARCHAR(8) = (SELECT caja FROM #tn WHERE k = 1);
    DECLARE @eq SMALLINT = (SELECT equipo_num FROM dbo.Equipos WHERE codigo = 'TB-CERO-1');
    DECLARE @eqid UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE codigo = 'TB-CERO-1');
    EXEC #ventanas @t1, '2025-10-01T00:05:00', 6, 300, 210, @eq;
    EXEC #ventanas @t1, '2025-10-01T02:05:00', 6, 300, 210, @eq;
    EXEC dbo.sp_vx_estados_recalcular @equipo_id = @eqid, @completo = 1;
    DECLARE @sin INT = (SELECT COUNT(*) FROM dbo.EstadoTramos WHERE equipo_id = @eqid AND segmento = 'SIN_SENAL');
    DECLARE @mant INT = (SELECT COUNT(*) FROM dbo.EstadoTramos WHERE equipo_id = @eqid AND segmento = 'MANTENIMIENTO');
    DECLARE @ciclos INT = (SELECT COUNT(*) FROM dbo.EstadoCiclos WHERE equipo_id = @eqid);
    INSERT INTO @dd SELECT N'2.1 el hueco queda SIN_SENAL, no MANTENIMIENTO', CASE WHEN @sin = 1 AND @mant = 0 THEN 1 ELSE 0 END, CONCAT(@sin, '/', @mant);
    INSERT INTO @dd SELECT N'2.2 el hueco no reinicia el ciclo', CASE WHEN @ciclos = 1 THEN 1 ELSE 0 END, CAST(@ciclos AS NVARCHAR(10));
    INSERT INTO @dd SELECT N'2.3 el tramo en marcha es ENCENDIDO', CASE WHEN EXISTS (SELECT 1 FROM dbo.EstadoTramos WHERE equipo_id = @eqid AND segmento = 'ENCENDIDO') THEN 1 ELSE 0 END, NULL;
    DECLARE @def NVARCHAR(MAX) = OBJECT_DEFINITION(OBJECT_ID('dbo.sp_vx_resumen_estados'));
    INSERT INTO @dd SELECT N'2.4 resumen_estados conserva columnas y agrega min_sin_senal', CASE WHEN @def LIKE N'%AS min_encendido%' AND @def LIKE N'%AS min_mantenimiento%' AND @def LIKE N'%AS estado_actual%'
        AND @def LIKE N'%AS registros_sin_corriente_ni_estado%' AND @def LIKE N'%AS min_sin_senal%' AND @def LIKE N'%AS duracion_min%' AND @def LIKE N'%AS completo%' THEN 1 ELSE 0 END, NULL;
    SET @def = OBJECT_DEFINITION(OBJECT_ID('dbo.sp_vx_resumen_estados_cache'));
    INSERT INTO @dd SELECT N'2.5 resumen_estados_cache conserva columnas y agrega min_sin_senal', CASE WHEN @def LIKE N'%AS min_encendido%' AND @def LIKE N'%AS min_mantenimiento%' AND @def LIKE N'%AS min_sin_senal%' AND @def LIKE N'%AS completo%' THEN 1 ELSE 0 END, NULL;
    EXEC dbo.sp_vx_resumen_estados @equipo_codigo = 'TB-CERO-1';
    EXEC dbo.sp_vx_resumen_estados_cache @equipo_codigo = 'TB-CERO-1';
    EXEC dbo.sp_vx_tendencia_variable @equipo_codigo = 'TB-CERO-1', @variable_codigo = 'CORRIENTE_MOTOR', @dias = 2;
    INSERT INTO @dd SELECT N'2.6 resumen, cache y tendencia se ejecutan sobre la tabla ancha', 1, NULL;
    ROLLBACK;
    INSERT INTO #res_b SELECT nombre, ok, detalle FROM @dd;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #res_b VALUES (N'2 estados (error inesperado)', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()));
END CATCH
GO

-- ============================================================
-- Caso 3: sesiones de marcha (asignada, huerfana, abierta) y resolver
-- ============================================================
BEGIN TRY
    DECLARE @dd TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
    BEGIN TRAN;
    EXEC #setup;
    DECLARE @t1 SMALLINT = (SELECT num FROM #tn WHERE k = 1), @t2 SMALLINT = (SELECT num FROM #tn WHERE k = 2), @t3 SMALLINT = (SELECT num FROM #tn WHERE k = 3), @c1 VARCHAR(8) = (SELECT caja FROM #tn WHERE k = 1);
    DECLARE @eq SMALLINT = (SELECT equipo_num FROM dbo.Equipos WHERE codigo = 'TB-CERO-1');
    DECLARE @admin UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'tb_admin');
    EXEC #ventanas @t1, '2025-10-02T00:05:00', 4, 300, 210, @eq;
    EXEC #ventanas @t1, '2025-10-02T00:25:00', 2, 0, 0, @eq;
    EXEC #ventanas @t2, '2025-10-02T00:05:00', 3, 300, 150, NULL;
    EXEC #ventanas @t2, '2025-10-02T00:20:00', 3, 0, 0, NULL;
    EXEC #ventanas @t3, '2025-10-02T00:05:00', 6, 300, 150, NULL;
    DECLARE @res TABLE (nuevas INT, actualizadas INT, cerradas INT, abiertas INT, huerfanas_nuevas INT, asignadas_por_historial INT);
    INSERT INTO @res EXEC dbo.sp_vx_sesiones_revisar @desde = '2025-10-01', @hasta = '2025-10-02T00:30:00';
    DECLARE @s1 INT = (SELECT COUNT(*) FROM dbo.SesionesMarcha WHERE toma_num = @t1 AND estado = 'ASIGNADA' AND equipo_num = @eq AND seg_marcha = 1200 AND fin_motivo = 'PARADA');
    DECLARE @s2 INT = (SELECT COUNT(*) FROM dbo.SesionesMarcha WHERE toma_num = @t2 AND estado = 'HUERFANA' AND equipo_num IS NULL AND fin IS NOT NULL);
    DECLARE @s3 INT = (SELECT COUNT(*) FROM dbo.SesionesMarcha WHERE toma_num = @t3 AND estado = 'ABIERTA' AND fin IS NULL);
    INSERT INTO @dd SELECT N'3.1 sesion asignada del CERO (1200 s, cierre PARADA)', CASE WHEN @s1 = 1 THEN 1 ELSE 0 END, CAST(@s1 AS NVARCHAR(10));
    INSERT INTO @dd SELECT N'3.2 sesion huerfana (sin CERO)', CASE WHEN @s2 = 1 THEN 1 ELSE 0 END, CAST(@s2 AS NVARCHAR(10));
    INSERT INTO @dd SELECT N'3.3 sesion abierta al final de los datos', CASE WHEN @s3 = 1 THEN 1 ELSE 0 END, CAST(@s3 AS NVARCHAR(10));
    DECLARE @res2 TABLE (nuevas INT, actualizadas INT, cerradas INT, abiertas INT, huerfanas_nuevas INT, asignadas_por_historial INT);
    INSERT INTO @res2 EXEC dbo.sp_vx_sesiones_revisar @desde = '2025-10-01', @hasta = '2025-10-02T00:30:00';
    INSERT INTO @dd SELECT N'3.4 repetir la revision no duplica', CASE WHEN (SELECT nuevas FROM @res2) = 0 AND (SELECT COUNT(*) FROM dbo.SesionesMarcha WHERE toma_num IN (@t1, @t2, @t3)) = 3 THEN 1 ELSE 0 END, NULL;
    EXEC #ventanas @t3, '2025-10-02T00:35:00', 1, 0, 0, NULL;
    EXEC dbo.sp_vx_sesiones_revisar @desde = '2025-10-01', @hasta = '2025-10-02T00:35:00';
    INSERT INTO @dd SELECT N'3.5 la sesion abierta se cierra con la ventana sin marcha (misma fila)', CASE WHEN (SELECT COUNT(*) FROM dbo.SesionesMarcha WHERE toma_num = @t3) = 1
        AND EXISTS (SELECT 1 FROM dbo.SesionesMarcha WHERE toma_num = @t3 AND estado = 'HUERFANA' AND fin IS NOT NULL AND seg_marcha = 1800) THEN 1 ELSE 0 END, NULL;
    DECLARE @sid BIGINT = (SELECT sesion_id FROM dbo.SesionesMarcha WHERE toma_num = @t2);
    EXEC dbo.sp_vx_sesion_resolver @sesion_id = @sid, @accion = 'ASOCIAR', @usuario_id = @admin, @equipo_codigo = 'TB-CERO-1', @nota = N'prueba';
    INSERT INTO @dd SELECT N'3.6 asociar a mano actualiza la sesion y las ventanas', CASE WHEN EXISTS (SELECT 1 FROM dbo.SesionesMarcha WHERE sesion_id = @sid AND estado = 'ASOCIADA_A_MANO' AND equipo_num = @eq)
        AND (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE toma_num = @t2 AND instante >= '2025-10-02' AND seg_marcha > 0 AND equipo_num = @eq) = 3 THEN 1 ELSE 0 END, NULL;
    DECLARE @sid3 BIGINT = (SELECT sesion_id FROM dbo.SesionesMarcha WHERE toma_num = @t3);
    DECLARE @causa SMALLINT = (SELECT TOP (1) causa_id FROM dbo.CausasParo);
    IF @causa IS NOT NULL
    BEGIN
        EXEC dbo.sp_vx_sesion_resolver @sesion_id = @sid3, @accion = 'CAUSA', @usuario_id = @admin, @causa_id = @causa;
        INSERT INTO @dd SELECT N'3.7 resolver con causa marca resuelto_por/resuelto_en', CASE WHEN EXISTS (SELECT 1 FROM dbo.SesionesMarcha WHERE sesion_id = @sid3 AND causa_id = @causa AND resuelto_por = @admin AND resuelto_en IS NOT NULL) THEN 1 ELSE 0 END, NULL;
    END
    ELSE INSERT INTO @dd SELECT N'3.7 resolver con causa (sin causas sembradas aun: se omite)', 1, NULL;
    ROLLBACK;
    INSERT INTO #res_b SELECT nombre, ok, detalle FROM @dd;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #res_b VALUES (N'3 sesiones (error inesperado)', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()));
END CATCH
GO

-- ============================================================
-- Caso 4: interrupciones (caja por reinicio, planta) y bajon de tension
-- ============================================================
BEGIN TRY
    DECLARE @dd TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
    BEGIN TRAN;
    EXEC #setup;
    DECLARE @t1 SMALLINT = (SELECT num FROM #tn WHERE k = 1), @t2 SMALLINT = (SELECT num FROM #tn WHERE k = 2), @t3 SMALLINT = (SELECT num FROM #tn WHERE k = 3), @c1 VARCHAR(8) = (SELECT caja FROM #tn WHERE k = 1);
    DECLARE @admin UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'tb_admin');
    DECLARE @na SMALLINT = (SELECT nodo_num FROM dbo.Nodos WHERE mac = 'AABB00000001'), @nb SMALLINT = (SELECT nodo_num FROM dbo.Nodos WHERE mac = 'AABB00000002');
    INSERT INTO dbo.LecturasNodo5min (instante, nodo_num, recibido_en, uptime_s, origen, causa_reinicio)
    SELECT DATEADD(MINUTE, 5 * k.n, '2025-10-03T00:05:00'), @nb, DATEADD(MINUTE, 5 * k.n, '2025-10-03T00:05:00'), 100000 + k.n, 2, NULL
    FROM (SELECT TOP (16) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS n FROM sys.all_objects) k;
    INSERT INTO dbo.LecturasNodo5min (instante, nodo_num, recibido_en, uptime_s, origen, causa_reinicio)
    SELECT DATEADD(MINUTE, 5 * k.n, v.ini), @na, DATEADD(MINUTE, 5 * k.n, v.ini), CASE WHEN v.ini = '2025-10-03T01:00:00' AND k.n = 0 THEN 30 ELSE 100000 + k.n END, 2,
           CASE WHEN v.ini = '2025-10-03T01:00:00' THEN 1 END
    FROM (VALUES (CAST('2025-10-03T00:05:00' AS DATETIME2(0)), 4), (CAST('2025-10-03T01:00:00' AS DATETIME2(0)), 6)) v (ini, c)
    CROSS APPLY (SELECT TOP (v.c) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS n FROM sys.all_objects) k;
    DECLARE @pn INT;
    EXEC dbo.sp_vx_interrupciones_revisar @desde = '2025-10-03', @hasta = '2025-10-03T02:00:00', @planta_nuevas = @pn OUTPUT;
    INSERT INTO @dd SELECT N'4.1 un nodo calla con reinicio POWERON y vecino vivo: ENERGIA_CAJA de su caja', CASE WHEN EXISTS (
        SELECT 1 FROM dbo.InterrupcionesEnergiaRed i JOIN dbo.CajasInversores c ON c.caja_id = i.caja_id
        WHERE i.alcance = 'CAJA' AND i.clase = 'ENERGIA_CAJA' AND c.codigo = @c1 AND i.nodo_num = @na AND i.inicio = '2025-10-03T00:20:00' AND i.fin = '2025-10-03T01:00:00' AND i.duracion_min = 40.0) THEN 1 ELSE 0 END, NULL;
    DECLARE @n1 INT = (SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed WHERE inicio >= '2025-10-03' AND inicio < '2025-10-04');
    EXEC dbo.sp_vx_interrupciones_revisar @desde = '2025-10-03', @hasta = '2025-10-03T02:00:00', @silencioso = 1;
    INSERT INTO @dd SELECT N'4.2 repetir la revision no duplica', CASE WHEN (SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed WHERE inicio >= '2025-10-03' AND inicio < '2025-10-04') = @n1 THEN 1 ELSE 0 END, CAST(@n1 AS NVARCHAR(10));
    DECLARE @iid BIGINT = (SELECT TOP (1) interrupcion_id FROM dbo.InterrupcionesEnergiaRed WHERE inicio >= '2025-10-03' AND inicio < '2025-10-04');
    DECLARE @causa SMALLINT = (SELECT TOP (1) causa_id FROM dbo.CausasParo);
    IF @causa IS NOT NULL
    BEGIN
        EXEC dbo.sp_vx_interrupcion_resolver @tipo = 'INTERRUPCION', @id = @iid, @causa_id = @causa, @usuario_id = @admin, @causa = 'GUARDAMOTOR_CAJA';
        INSERT INTO @dd SELECT N'4.3 resolver una interrupcion anota causa y resuelto_en', CASE WHEN EXISTS (SELECT 1 FROM dbo.InterrupcionesEnergiaRed WHERE interrupcion_id = @iid AND causa_id = @causa AND causa = 'GUARDAMOTOR_CAJA' AND resuelto_en IS NOT NULL) THEN 1 ELSE 0 END, NULL;
    END
    ELSE INSERT INTO @dd SELECT N'4.3 resolver interrupcion (sin causas sembradas aun: se omite)', 1, NULL;
    INSERT INTO dbo.LecturasNodo5min (instante, nodo_num, recibido_en, uptime_s, origen)
    SELECT DATEADD(MINUTE, 5 * k.n, v.ini), n.nodo_num, DATEADD(MINUTE, 5 * k.n, v.ini), 500 + k.n, 2
    FROM (VALUES (CAST('2025-10-04T00:05:00' AS DATETIME2(0)), 3), (CAST('2025-10-04T01:30:00' AS DATETIME2(0)), 3)) v (ini, c)
    CROSS APPLY (SELECT TOP (v.c) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS n FROM sys.all_objects) k
    CROSS JOIN (SELECT nodo_num FROM dbo.Nodos WHERE mac LIKE 'AABB0000000_') n;
    EXEC dbo.sp_vx_interrupciones_revisar @desde = '2025-10-04', @hasta = '2025-10-04T01:45:00', @planta_nuevas = @pn OUTPUT;
    INSERT INTO @dd SELECT N'4.4 todos los nodos callan: una sola fila PLANTA / ENERGIA_PLANTA y la vista CortesEnergia la muestra',
        CASE WHEN (SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed WHERE alcance = 'PLANTA' AND clase = 'ENERGIA_PLANTA' AND inicio = '2025-10-04T00:15:00' AND fin = '2025-10-04T01:30:00') = 1
              AND (SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed WHERE alcance = 'NODO' AND inicio = '2025-10-04T00:15:00') = 0
              AND (SELECT COUNT(*) FROM dbo.CortesEnergia WHERE inicio = '2025-10-04T00:15:00') = 1 AND @pn >= 1 THEN 1 ELSE 0 END, CAST(@pn AS NVARCHAR(10));
    EXEC #ventanas @t1, '2025-10-05T00:05:00', 8, 300, 210, NULL;
    UPDATE dbo.LecturasInversor5min SET bus_dc_min_v = 300 WHERE toma_num = @t1 AND instante = '2025-10-05T00:25:00';
    EXEC dbo.sp_vx_interrupciones_revisar @desde = '2025-10-05', @hasta = '2025-10-05T01:00:00', @silencioso = 1;
    INSERT INTO @dd SELECT N'4.5 bajon de bus DC: un EventosTension de la toma con minimo 300',
        CASE WHEN (SELECT COUNT(*) FROM dbo.EventosTension WHERE alcance = 'TOMA' AND toma_num = @t1 AND inicio = '2025-10-05T00:25:00' AND bus_dc_min_v = 300 AND origen_deteccion = 'BUS_DC_BAJO') = 1 THEN 1 ELSE 0 END, NULL;
    DECLARE @def NVARCHAR(MAX) = OBJECT_DEFINITION(OBJECT_ID('dbo.sp_vx_cambios_estado_listar'));
    INSERT INTO @dd SELECT N'4.6 cambios_estado_listar conserva columnas y agrega las interrupciones', CASE WHEN @def LIKE N'%AS pendientes%' AND @def LIKE N'%AS clave_min%' AND @def LIKE N'%AS clasificado_usuario%'
        AND @def LIKE N'%FROM dbo.CortesEnergia%' AND @def LIKE N'%FROM dbo.InterrupcionesEnergiaRed%' THEN 1 ELSE 0 END, NULL;
    EXEC dbo.sp_vx_cambios_estado_listar;
    ROLLBACK;
    INSERT INTO #res_b SELECT nombre, ok, detalle FROM @dd;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #res_b VALUES (N'4 interrupciones (error inesperado)', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()));
END CATCH
GO

-- ============================================================
-- Caso 5: parametros y umbrales con vigencia; opcion de captura
-- ============================================================
BEGIN TRY
    DECLARE @dd TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
    BEGIN TRAN;
    EXEC #setup;
    DECLARE @t1 SMALLINT = (SELECT num FROM #tn WHERE k = 1), @t2 SMALLINT = (SELECT num FROM #tn WHERE k = 2), @t3 SMALLINT = (SELECT num FROM #tn WHERE k = 3), @c1 VARCHAR(8) = (SELECT caja FROM #tn WHERE k = 1);
    DECLARE @admin UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'tb_admin');
    DECLARE @nodo_a SMALLINT = (SELECT nodo_num FROM dbo.Nodos WHERE mac = 'AABB00000001');
    EXEC dbo.sp_vx_parametro_guardar @clave = 'TOLERANCIA_HUECO_MIN', @ambito = 'GLOBAL', @valor = N'60', @motivo = N'prueba de vigencia', @usuario_id = @admin, @vigente_desde = '2026-07-15';
    INSERT INTO @dd SELECT N'5.1 parametro con vigencia: valor distinto antes y despues del cambio',
        CASE WHEN dbo.fn_vx_parametro('TOLERANCIA_HUECO_MIN', 'GLOBAL', NULL, '2026-07-10') = N'30' AND dbo.fn_vx_parametro('TOLERANCIA_HUECO_MIN', 'GLOBAL', NULL, '2026-07-20') = N'60' THEN 1 ELSE 0 END, NULL;
    INSERT INTO @dd SELECT N'5.2 se cerro la vigencia anterior y hay una sola vigente',
        CASE WHEN (SELECT COUNT(*) FROM dbo.ParametrosHistorial WHERE clave = 'TOLERANCIA_HUECO_MIN' AND ambito = 'GLOBAL' AND vigente_hasta IS NULL) = 1
              AND EXISTS (SELECT 1 FROM dbo.ParametrosHistorial WHERE clave = 'TOLERANCIA_HUECO_MIN' AND ambito = 'GLOBAL' AND valor = N'30' AND vigente_hasta = '2026-07-15') THEN 1 ELSE 0 END, NULL;
    INSERT INTO @dd SELECT N'5.3 queda auditado PARAMETRO_GUARDAR', CASE WHEN EXISTS (SELECT 1 FROM dbo.Auditoria WHERE accion = 'PARAMETRO_GUARDAR' AND usuario_id = @admin AND resultado = 'EXITO') THEN 1 ELSE 0 END, NULL;
    DECLARE @txt VARCHAR(40) = CAST(@nodo_a AS VARCHAR(40));
    EXEC dbo.sp_vx_parametro_guardar @clave = 'INTERVALO_ENVIO_MIN', @ambito = 'NODO', @ambito_id = @txt, @valor = N'5', @motivo = N'base', @usuario_id = @admin, @vigente_desde = '2026-07-01';
    EXEC dbo.sp_vx_parametro_guardar @clave = 'INTERVALO_ENVIO_MIN', @ambito = 'NODO', @ambito_id = @txt, @valor = N'15', @motivo = N'programar nodo', @usuario_id = @admin, @vigente_desde = '2026-07-20';
    INSERT INTO @dd SELECT N'5.4 intervalo de un nodo cambia con vigencia y se refleja en Nodos',
        CASE WHEN dbo.fn_vx_parametro('INTERVALO_ENVIO_MIN', 'NODO', @txt, '2026-07-10') = N'5' AND dbo.fn_vx_parametro('INTERVALO_ENVIO_MIN', 'NODO', @txt, '2026-07-25') = N'15'
              AND (SELECT intervalo_envio_min FROM dbo.Nodos WHERE nodo_num = @nodo_a) = 15 THEN 1 ELSE 0 END, NULL;
    DECLARE @varid UNIQUEIDENTIFIER = (SELECT variable_id FROM dbo.Variables WHERE codigo = 'CORRIENTE_MOTOR');
    DECLARE @inv UNIQUEIDENTIFIER = (SELECT inversor_id FROM dbo.Inversores WHERE serie = 'TB-INV-1');
    DECLARE @mod SMALLINT = (SELECT modelo_inversor_id FROM dbo.Inversores WHERE serie = 'TB-INV-1');
    EXEC dbo.sp_vx_umbral_inversor_guardar @ambito = 'MODELO', @variable_codigo = 'CORRIENTE_MOTOR', @modelo_inversor_id = @mod, @umbral_min = 0, @umbral_max = 3, @motivo = N'base', @usuario_id = @admin, @vigente_desde = '2026-07-01';
    EXEC dbo.sp_vx_umbral_inversor_guardar @ambito = 'INVERSOR', @variable_codigo = 'CORRIENTE_MOTOR', @inversor_id = @inv, @umbral_min = 0, @umbral_max = 5, @motivo = N'mas holgado', @usuario_id = @admin, @vigente_desde = '2026-11-15';
    DECLARE @antes DECIMAL(18, 6) = (SELECT umbral_max FROM dbo.fn_vx_umbral(@inv, @varid, '2026-11-10'));
    DECLARE @despues DECIMAL(18, 6) = (SELECT umbral_max FROM dbo.fn_vx_umbral(@inv, @varid, '2026-11-20'));
    INSERT INTO @dd SELECT N'5.6 umbral por modelo y luego por inversor: cambia en el instante de la vigencia', CASE WHEN @antes = 3 AND @despues = 5 THEN 1 ELSE 0 END, CONCAT(@antes, '/', @despues);
    EXEC dbo.sp_vx_umbral_inversor_guardar @ambito = 'INVERSOR', @variable_codigo = 'CORRIENTE_MOTOR', @inversor_id = @inv, @umbral_min = 0, @umbral_max = 6, @motivo = N'otro', @usuario_id = @admin, @vigente_desde = '2026-12-01';
    INSERT INTO @dd SELECT N'5.7 el umbral anterior queda cerrado (historial, una sola vigente)', CASE WHEN (SELECT COUNT(*) FROM dbo.UmbralesInversor WHERE inversor_id = @inv AND variable_id = @varid AND vigente_hasta IS NULL) = 1
        AND (SELECT COUNT(*) FROM dbo.UmbralesInversor WHERE inversor_id = @inv AND variable_id = @varid) = 2 THEN 1 ELSE 0 END, NULL;
    DECLARE @op TABLE (opcion VARCHAR(1), desde DATETIME2(3));
    INSERT INTO @op EXEC dbo.sp_vx_opcion_captura_leer;
    DECLARE @o1 VARCHAR(1) = (SELECT opcion FROM @op);
    DECLARE @nuevo VARCHAR(1) = CASE WHEN @o1 = 'A' THEN 'B' ELSE 'A' END;
    EXEC dbo.sp_vx_opcion_captura_cambiar @actor_id = @admin, @opcion = @nuevo, @motivo = N'prueba';
    DECLARE @op2 TABLE (opcion VARCHAR(1), desde DATETIME2(3));
    INSERT INTO @op2 EXEC dbo.sp_vx_opcion_captura_leer;
    INSERT INTO @dd SELECT N'5.9 opcion de captura: leer devuelve opcion y desde, y el cambio llega a fn_vx_parametro',
        CASE WHEN @o1 IN ('A', 'B') AND (SELECT opcion FROM @op2) = @nuevo AND dbo.fn_vx_parametro('OPCION_CAPTURA', 'GLOBAL', NULL, NULL) = @nuevo THEN 1 ELSE 0 END, CONCAT(@o1, '>', @nuevo);
    BEGIN TRY
        EXEC dbo.sp_vx_parametro_guardar @clave = 'INTERVALO_ENVIO_MIN', @ambito = 'NODO', @ambito_id = @txt, @valor = N'0', @motivo = N'mal', @usuario_id = @admin;
        INSERT INTO @dd SELECT N'5.5 intervalo fuera de 1..1440 se rechaza', 0, N'No fallo';
    END TRY
    BEGIN CATCH
        INSERT INTO @dd SELECT N'5.5 intervalo fuera de 1..1440 se rechaza', CASE WHEN ERROR_NUMBER() = 50400 THEN 1 ELSE 0 END, ERROR_MESSAGE();
    END CATCH
    ROLLBACK;
    INSERT INTO #res_b SELECT nombre, ok, detalle FROM @dd;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #res_b VALUES (N'5 parametros (error inesperado)', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()));
END CATCH
GO

BEGIN TRY
    DECLARE @dd TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
    BEGIN TRAN;
    EXEC #setup;
    DECLARE @t1 SMALLINT = (SELECT num FROM #tn WHERE k = 1), @t2 SMALLINT = (SELECT num FROM #tn WHERE k = 2), @t3 SMALLINT = (SELECT num FROM #tn WHERE k = 3), @c1 VARCHAR(8) = (SELECT caja FROM #tn WHERE k = 1);
    DECLARE @consulta UNIQUEIDENTIFIER = NEWID();
    BEGIN TRY
        EXEC dbo.sp_vx_parametro_guardar @clave = 'IVA_PCT', @valor = N'20', @motivo = N'x', @usuario_id = @consulta;
        INSERT INTO @dd SELECT N'5.8 un usuario sin rol de administrador no cambia parametros', 0, N'No fallo';
    END TRY
    BEGIN CATCH
        INSERT INTO @dd SELECT N'5.8 un usuario sin rol de administrador no cambia parametros', CASE WHEN ERROR_NUMBER() = 50403 THEN 1 ELSE 0 END, ERROR_MESSAGE();
    END CATCH
    ROLLBACK;
    INSERT INTO #res_b SELECT nombre, ok, detalle FROM @dd;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #res_b VALUES (N'5.8 (error inesperado)', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()));
END CATCH
GO

-- ============================================================
-- Caso 6: contrato de los procedimientos adaptados (columnas de siempre)
-- ============================================================
DECLARE @d NVARCHAR(MAX);
SET @d = OBJECT_DEFINITION(OBJECT_ID('dbo.sp_vx_captura_lote_recibir'));
INSERT INTO #res_b SELECT N'6.1 captura: parametros y columnas de siempre', CASE WHEN @d LIKE N'%@dispositivo_codigo%' AND @d LIKE N'%@registros%' AND @d LIKE N'%@provenance%' AND @d LIKE N'%AS recibidas%'
    AND @d LIKE N'%AS nuevas%' AND @d LIKE N'%AS duplicadas%' AND @d LIKE N'%AS mediciones%' THEN 1 ELSE 0 END, NULL;
SET @d = OBJECT_DEFINITION(OBJECT_ID('dbo.sp_vx_tendencia_variable'));
INSERT INTO #res_b SELECT N'6.2 tendencia: columnas de siempre', CASE WHEN @d LIKE N'%AS unidad%' AND @d LIKE N'%AS fecha_referencia%' AND @d LIKE N'%AS minutos_punto%' AND @d LIKE N'%AS umbral_habilitado%'
    AND @d LIKE N'%AS promedio%' AND @d LIKE N'%AS minimo%' AND @d LIKE N'%AS maximo%' AND @d LIKE N'%AS lecturas%' AND @d LIKE N'%AS marcas%' THEN 1 ELSE 0 END, NULL;
SET @d = OBJECT_DEFINITION(OBJECT_ID('dbo.sp_vx_cambios_estado_detectar'));
INSERT INTO #res_b SELECT N'6.3 detectar: columnas de siempre y ya no escribe cortes', CASE WHEN @d LIKE N'%AS referencia%' AND @d LIKE N'%AS clave_min%' AND @d LIKE N'%AS cortes_nuevos%' AND @d NOT LIKE N'%INSERT INTO dbo.CortesEnergia%' THEN 1 ELSE 0 END, NULL;
SET @d = OBJECT_DEFINITION(OBJECT_ID('dbo.sp_vx_get_serie_variable'));
INSERT INTO #res_b SELECT N'6.4 serie y estado de datos: columnas de siempre', CASE WHEN @d LIKE N'%AS valor_vigente%' AND @d LIKE N'%AS total_puntos%' AND @d LIKE N'%AS variable_codigo%' THEN 1 ELSE 0 END, NULL;
BEGIN TRY
    DECLARE @dd TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
    BEGIN TRAN;
    EXEC #setup;
    DECLARE @t1 SMALLINT = (SELECT num FROM #tn WHERE k = 1), @t2 SMALLINT = (SELECT num FROM #tn WHERE k = 2), @t3 SMALLINT = (SELECT num FROM #tn WHERE k = 3), @c1 VARCHAR(8) = (SELECT caja FROM #tn WHERE k = 1);
    DECLARE @eqid UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE codigo = 'TB-CERO-1');
    DECLARE @eqn SMALLINT = (SELECT equipo_num FROM dbo.Equipos WHERE equipo_id = @eqid);
    EXEC #ventanas @t1, '2025-10-06T00:05:00', 4, 300, 210, @eqn;
    EXEC dbo.sp_vx_get_serie_variable @variable_codigo = 'CORRIENTE_MOTOR', @equipo_id = @eqid, @desde = '2025-10-06', @hasta = '2026-07-07';
    EXEC dbo.sp_vx_get_estado_datos @equipo_id = @eqid;
    EXEC dbo.sp_vx_get_horas_motor @equipo_id = @eqid;
    EXEC dbo.sp_vx_cambios_estado_detectar;
    INSERT INTO @dd SELECT N'6.5 serie, estado de datos, horas y detectar se ejecutan sobre la tabla ancha', 1, NULL;
    ROLLBACK;
    INSERT INTO #res_b SELECT nombre, ok, detalle FROM @dd;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #res_b VALUES (N'6.5 serie/horas (error inesperado)', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()));
END CATCH
GO

-- ============================================================
-- Resultado
-- ============================================================
SELECT nombre, CASE ok WHEN 1 THEN 'OK' ELSE 'FALLO' END AS resultado, detalle FROM #res_b ORDER BY 1;
DECLARE @ok INT = (SELECT COUNT(*) FROM #res_b WHERE ok = 1), @mal INT = (SELECT COUNT(*) FROM #res_b WHERE ok = 0);
PRINT CONCAT(N'S2_B: ', @ok, N' OK / ', @mal, N' FALLO');
IF @mal > 0 THROW 51000, N'Hay pruebas del grupo B que fallan.', 1;
GO
