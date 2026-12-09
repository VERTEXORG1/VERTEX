SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- S3_regla_sonda_pruebas.sql  (F07 · S3 · V032)
-- Regla de sonda: el equipo de una lectura de inversor sale SOLO de la sonda. Sin sonda la ventana queda huerfana, se abre el aviso
-- por caja e inversor (dbo.AvisosLecturasSinIdentificar) y la sesion queda HUERFANA; cuando la sonda identifica el equipo,
-- sp_vx_huerfanas_reatribuir pasa las ventanas, la sesion y el aviso al equipo.
-- Ejecutar SOLO en la base de pruebas. Cada caso crea sus datos (estructura propia: linea nueva, 2 cajas, 4 tomas, 2 nodos, 4 inversores,
-- un CERO y un motor de tramo, dos sondas) dentro de BEGIN TRAN ... ROLLBACK: no queda nada. Sale con error 51000 si algun caso falla.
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

-- Motor de tramo (equipo que NO es CERO) en la toma 3 y dos sondas: S1 del CERO (toma 1), S2 del motor de tramo (toma 3)
CREATE OR ALTER PROCEDURE #setup2
AS
BEGIN
    EXEC #setup;
    DECLARE @pl UNIQUEIDENTIFIER = (SELECT TOP (1) planta_id FROM dbo.Plantas ORDER BY planta_num);
    DECLARE @ar UNIQUEIDENTIFIER = ISNULL((SELECT TOP (1) area_id FROM dbo.Lineas ORDER BY numero), '22222222-2222-2222-2222-222222222201');
    INSERT INTO dbo.Equipos (codigo, nombre, tipo_equipo_id, perfil_id, area_id, activo, tipo_equipo_num, planta_id)
    SELECT 'TB-MT-1', N'Motor de tramo prueba', t.tipo_equipo_id, p.perfil_id, @ar, 1, t.tipo_equipo_num, @pl
    FROM dbo.TiposEquipo t JOIN dbo.PerfilesEquipo p ON p.codigo = 'MOTOR_TRAMO' WHERE t.codigo = 'MOTOR_TRAMO_CORREA';
    UPDATE h SET equipo_id = (SELECT equipo_id FROM dbo.Equipos WHERE codigo = 'TB-MT-1')
    FROM dbo.TomaInversorHistorial h JOIN dbo.Tomas t ON t.toma_id = h.toma_id JOIN #tn n ON n.num = t.toma_num AND n.k = 3;
    INSERT INTO dbo.Sondas (rom) VALUES ('28FF000000000A01'), ('28FF000000000A02');
    INSERT INTO dbo.AsignacionSondaCero (sonda_id, equipo_id, desde, motivo, funcion_motor_id)
    SELECT s.sonda_id, e.equipo_id, '2025-06-01', N'prueba', f.funcion_motor_id
    FROM dbo.Sondas s
    JOIN dbo.Equipos e ON e.codigo = CASE s.rom WHEN '28FF000000000A01' THEN 'TB-CERO-1' ELSE 'TB-MT-1' END
    JOIN dbo.FuncionesMotor f ON f.codigo = CASE s.rom WHEN '28FF000000000A01' THEN 'BOMBA' ELSE 'TRACCION_CORREA' END
    WHERE s.rom IN ('28FF000000000A01', '28FF000000000A02');
END
GO

-- Arma el JSON de un lote: n ventanas de 5 min de una toma desde @desde (fin de la primera ventana), con o sin sonda
CREATE OR ALTER PROCEDURE #lote @toma SMALLINT, @desde DATETIME2(0), @n INT, @seg SMALLINT, @sonda VARCHAR(16), @out NVARCHAR(MAX) OUTPUT
AS
BEGIN
    SELECT @out = N'[' + STRING_AGG(CAST(CONCAT(N'{"instante":"', CONVERT(VARCHAR(19), DATEADD(MINUTE, 5 * k.n, @desde), 126), N'","tomas":[{"toma_num":', @toma,
           N',"seg_marcha":', @seg, N',"arranques":0,"muestras":300,"estado_bits":', CASE WHEN @seg > 0 THEN 1 ELSE 0 END,
           N',"frec_ref_chz":4500,"frec_prom_chz":4500,"corr_prom_ca":', CASE WHEN @seg > 0 THEN 210 ELSE 0 END,
           CASE WHEN @sonda IS NULL THEN N'' ELSE CONCAT(N',"sonda_rom":"', @sonda, N'"') END, N'}]}') AS NVARCHAR(MAX)) COLLATE DATABASE_DEFAULT, N',') WITHIN GROUP (ORDER BY k.n) + N']'
    FROM (SELECT TOP (@n) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS n FROM sys.all_objects) k;
END
GO

-- ============================================================
-- Casos a, b y d: CERO sin sonda, con sonda y reenvio
-- ============================================================
BEGIN TRY
    DECLARE @dd TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
    BEGIN TRAN;
    EXEC #setup2;
    DECLARE @t1 SMALLINT = (SELECT num FROM #tn WHERE k = 1), @t2 SMALLINT = (SELECT num FROM #tn WHERE k = 2), @t3 SMALLINT = (SELECT num FROM #tn WHERE k = 3);
    DECLARE @eq SMALLINT = (SELECT equipo_num FROM dbo.Equipos WHERE codigo = 'TB-CERO-1'), @mt SMALLINT = (SELECT equipo_num FROM dbo.Equipos WHERE codigo = 'TB-MT-1');
    DECLARE @i1 SMALLINT = (SELECT inversor_num FROM dbo.Inversores WHERE serie = 'TB-INV-1'), @i3 SMALLINT = (SELECT inversor_num FROM dbo.Inversores WHERE serie = 'TB-INV-3');
    DECLARE @caja1 UNIQUEIDENTIFIER = (SELECT caja_id FROM dbo.Tomas WHERE toma_num = @t1), @caja2 UNIQUEIDENTIFIER = (SELECT caja_id FROM dbo.Tomas WHERE toma_num = @t3);
    DECLARE @l NVARCHAR(MAX), @l0 NVARCHAR(MAX), @l2 NVARCHAR(MAX);
    -- (a) lote SIN sonda en una toma cuyo historial tiene el CERO: 5 ventanas (4 en marcha y una parada), sin equipo
    EXEC #lote @t1, '2025-10-01T00:05:00', 4, 300, NULL, @l0 OUTPUT;
    EXEC #lote @t1, '2025-10-01T00:25:00', 1, 0, NULL, @l2 OUTPUT;
    SET @l = LEFT(@l0, LEN(@l0) - 1) + N',' + SUBSTRING(@l2, 2, LEN(@l2));
    EXEC dbo.sp_vx_captura_lote_recibir @dispositivo_codigo = 'TB-NODO-A', @lecturas = @l, @provenance = 'SIMULADA';
    INSERT INTO @dd SELECT N'a.1 sin sonda: 5 ventanas con equipo_num NULL aunque el historial tenga el CERO', CASE WHEN
        (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE toma_num = @t1 AND instante >= '2025-10-01' AND instante < '2025-10-02' AND equipo_num IS NULL) = 5
        AND (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE toma_num = @t1 AND instante >= '2025-10-01' AND instante < '2025-10-02' AND inversor_num = @i1) = 5 THEN 1 ELSE 0 END, NULL;
    INSERT INTO @dd SELECT N'a.2 aviso ACTIVO de la caja e inversor con 5 ventanas', CASE WHEN EXISTS (SELECT 1 FROM dbo.AvisosLecturasSinIdentificar
        WHERE caja_id = @caja1 AND inversor_num = @i1 AND estado = 'ACTIVO' AND ventanas = 5 AND desde = '2025-10-01T00:05:00' AND hasta = '2025-10-01T00:25:00' AND equipo_num IS NULL) THEN 1 ELSE 0 END, NULL;
    INSERT INTO @dd SELECT N'a.3 la Bandeja muestra LECTURAS_SIN_IDENTIFICAR pendiente', CASE WHEN EXISTS (SELECT 1 FROM dbo.vw_Bandeja b
        WHERE b.tipo = 'LECTURAS_SIN_IDENTIFICAR' AND b.caja_id = @caja1 AND b.estado = 'PENDIENTE') THEN 1 ELSE 0 END, NULL;
    EXEC dbo.sp_vx_sesiones_revisar @desde = '2025-10-01', @hasta = '2025-10-01T01:00:00', @toma_num = @t1;
    INSERT INTO @dd SELECT N'a.4 la sesion queda HUERFANA (sin equipo) tras sp_vx_sesiones_revisar', CASE WHEN
        (SELECT COUNT(*) FROM dbo.SesionesMarcha WHERE toma_num = @t1 AND estado = 'HUERFANA' AND equipo_num IS NULL AND fin IS NOT NULL) = 1
        AND (SELECT COUNT(*) FROM dbo.SesionesMarcha WHERE toma_num = @t1) = 1 THEN 1 ELSE 0 END, NULL;
    -- la alarma: el segundo conjunto de resultados se ejecuta (una fila por caja e inversor sin identificar)
    EXEC dbo.sp_vx_captura_lote_recibir @dispositivo_codigo = 'TB-NODO-A', @lecturas = @l, @provenance = 'SIMULADA', @con_alarma = 1;
    -- (b) lote siguiente CON sonda del CERO
    EXEC #lote @t1, '2025-10-01T00:30:00', 3, 0, '28FF000000000A01', @l OUTPUT;
    DECLARE @nv0 INT = (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE toma_num = @t1 AND instante >= '2025-10-01' AND instante < '2025-10-02');
    EXEC dbo.sp_vx_captura_lote_recibir @dispositivo_codigo = 'TB-NODO-A', @lecturas = @l, @provenance = 'SIMULADA';
    INSERT INTO @dd SELECT N'b.1 las 8 ventanas de la toma son ahora del CERO (las 5 previas re-atribuidas)', CASE WHEN
        (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE toma_num = @t1 AND instante >= '2025-10-01' AND instante < '2025-10-02' AND equipo_num = @eq) = 8 THEN 1 ELSE 0 END, NULL;
    INSERT INTO @dd SELECT N'b.2 la sesion HUERFANA pasa a ASIGNADA con el CERO', CASE WHEN
        (SELECT COUNT(*) FROM dbo.SesionesMarcha WHERE toma_num = @t1 AND estado = 'ASIGNADA' AND equipo_num = @eq AND sonda_id IS NOT NULL) = 1 THEN 1 ELSE 0 END, NULL;
    INSERT INTO @dd SELECT N'b.3 el aviso queda RESUELTO con el equipo y sale de la Bandeja pendiente', CASE WHEN
        EXISTS (SELECT 1 FROM dbo.AvisosLecturasSinIdentificar WHERE caja_id = @caja1 AND inversor_num = @i1 AND estado = 'RESUELTO' AND equipo_num = @eq AND resuelto_en IS NOT NULL)
        AND NOT EXISTS (SELECT 1 FROM dbo.AvisosLecturasSinIdentificar WHERE caja_id = @caja1 AND inversor_num = @i1 AND estado = 'ACTIVO')
        AND EXISTS (SELECT 1 FROM dbo.vw_Bandeja b WHERE b.tipo = 'LECTURAS_SIN_IDENTIFICAR' AND b.caja_id = @caja1 AND b.estado = 'RESUELTO' AND b.equipo_id = (SELECT equipo_id FROM dbo.Equipos WHERE codigo = 'TB-CERO-1')) THEN 1 ELSE 0 END, NULL;
    -- (d) reenvio de los dos lotes y re-ejecuciones: no duplica ni cambia nada
    DECLARE @na INT = (SELECT COUNT(*) FROM dbo.AvisosLecturasSinIdentificar), @ns INT = (SELECT COUNT(*) FROM dbo.SesionesMarcha WHERE toma_num = @t1);
    DECLARE @r TABLE (recibidas INT, nuevas INT, duplicadas INT, mediciones INT, ventanas_nodo INT, eventos INT, omitidas INT);
    INSERT INTO @r EXEC dbo.sp_vx_captura_lote_recibir @dispositivo_codigo = 'TB-NODO-A', @lecturas = @l, @provenance = 'SIMULADA';
    DECLARE @r2 TABLE (ventanas INT, sesiones INT, avisos_resueltos INT);
    INSERT INTO @r2 EXEC dbo.sp_vx_huerfanas_reatribuir @toma_num = @t1;
    INSERT INTO @r2 EXEC dbo.sp_vx_huerfanas_reatribuir @toma_num = @t1, @instante = '2025-10-01T00:30:00', @hasta = '2025-10-01T00:40:00';
    EXEC dbo.sp_vx_sesiones_revisar @desde = '2025-10-01', @hasta = '2025-10-01T01:00:00', @toma_num = @t1;
    INSERT INTO @dd SELECT N'd.1 reenviar el lote y re-atribuir otra vez no duplica ni cambia nada', CASE WHEN
        (SELECT nuevas FROM @r) = 0 AND (SELECT SUM(ventanas) + SUM(sesiones) + SUM(avisos_resueltos) FROM @r2) = 0
        AND (SELECT COUNT(*) FROM dbo.AvisosLecturasSinIdentificar) = @na AND (SELECT COUNT(*) FROM dbo.SesionesMarcha WHERE toma_num = @t1) = @ns
        AND (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE toma_num = @t1 AND instante >= '2025-10-01' AND instante < '2025-10-02') = @nv0 + 3 THEN 1 ELSE 0 END,
        CONCAT((SELECT SUM(ventanas) FROM @r2), '/', @na, '/', @ns);
    -- (d.2) una sesion con causa resuelta o asociada a mano no se toca: HUERFANA con causa_id y ASOCIADA_A_MANO
    EXEC #lote @t2, '2025-10-01T00:05:00', 3, 300, NULL, @l OUTPUT;
    EXEC dbo.sp_vx_captura_lote_recibir @dispositivo_codigo = 'TB-NODO-A', @lecturas = @l, @provenance = 'SIMULADA';
    EXEC #lote @t2, '2025-10-01T00:20:00', 1, 0, NULL, @l OUTPUT;
    EXEC dbo.sp_vx_captura_lote_recibir @dispositivo_codigo = 'TB-NODO-A', @lecturas = @l, @provenance = 'SIMULADA';
    EXEC dbo.sp_vx_sesiones_revisar @desde = '2025-10-01', @hasta = '2025-10-01T01:00:00', @toma_num = @t2;
    DECLARE @causa SMALLINT = (SELECT TOP (1) causa_id FROM dbo.CausasParo);
    UPDATE dbo.SesionesMarcha SET causa_id = @causa, resuelto_en = SYSUTCDATETIME() WHERE toma_num = @t2 AND @causa IS NOT NULL;
    DECLARE @v_antes INT = (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE toma_num = @t2 AND equipo_num IS NULL AND instante >= '2025-10-01' AND instante < '2025-10-02');
    -- sonda S1 en la toma 2 (otro inversor): las ventanas se re-atribuyen, pero la sesion con causa resuelta no cambia
    EXEC #lote @t2, '2025-10-01T00:25:00', 1, 0, '28FF000000000A01', @l OUTPUT;
    EXEC dbo.sp_vx_captura_lote_recibir @dispositivo_codigo = 'TB-NODO-A', @lecturas = @l, @provenance = 'SIMULADA';
    INSERT INTO @dd SELECT N'd.2 las ventanas se re-atribuyen pero la sesion con causa resuelta (o a mano) no se toca', CASE WHEN
        @v_antes = 4 AND (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE toma_num = @t2 AND instante >= '2025-10-01' AND instante < '2025-10-02' AND equipo_num = @eq) = 5
        AND (@causa IS NULL OR EXISTS (SELECT 1 FROM dbo.SesionesMarcha WHERE toma_num = @t2 AND estado = 'HUERFANA' AND equipo_num IS NULL AND causa_id = @causa)) THEN 1 ELSE 0 END,
        CONCAT(@v_antes, '/', ISNULL(@causa, 0));
    ROLLBACK;
    INSERT INTO #res_b SELECT nombre, ok, detalle FROM @dd;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #res_b VALUES (N'caso (error inesperado)', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()));
END CATCH
GO

-- ============================================================
-- Caso c: motor de tramo (no CERO)
-- ============================================================
BEGIN TRY
    DECLARE @dd TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
    BEGIN TRAN;
    EXEC #setup2;
    DECLARE @t1 SMALLINT = (SELECT num FROM #tn WHERE k = 1), @t2 SMALLINT = (SELECT num FROM #tn WHERE k = 2), @t3 SMALLINT = (SELECT num FROM #tn WHERE k = 3);
    DECLARE @eq SMALLINT = (SELECT equipo_num FROM dbo.Equipos WHERE codigo = 'TB-CERO-1'), @mt SMALLINT = (SELECT equipo_num FROM dbo.Equipos WHERE codigo = 'TB-MT-1');
    DECLARE @i1 SMALLINT = (SELECT inversor_num FROM dbo.Inversores WHERE serie = 'TB-INV-1'), @i3 SMALLINT = (SELECT inversor_num FROM dbo.Inversores WHERE serie = 'TB-INV-3');
    DECLARE @caja1 UNIQUEIDENTIFIER = (SELECT caja_id FROM dbo.Tomas WHERE toma_num = @t1), @caja2 UNIQUEIDENTIFIER = (SELECT caja_id FROM dbo.Tomas WHERE toma_num = @t3);
    DECLARE @l NVARCHAR(MAX), @l0 NVARCHAR(MAX), @l2 NVARCHAR(MAX);
    -- (c) motor de tramo (no CERO) en la toma 3 de la caja 2 (nodo B): sin sonda queda huerfano aunque el historial lo tenga
    EXEC #lote @t3, '2025-10-01T00:05:00', 4, 300, NULL, @l0 OUTPUT;
    EXEC #lote @t3, '2025-10-01T00:25:00', 1, 0, NULL, @l2 OUTPUT;
    SET @l = LEFT(@l0, LEN(@l0) - 1) + N',' + SUBSTRING(@l2, 2, LEN(@l2));
    EXEC dbo.sp_vx_captura_lote_recibir @dispositivo_codigo = 'TB-NODO-B', @lecturas = @l, @provenance = 'SIMULADA';
    INSERT INTO @dd SELECT N'c.1 motor de tramo sin sonda: 5 ventanas sin equipo y aviso ACTIVO de la caja 2 e inversor', CASE WHEN
        (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE toma_num = @t3 AND instante >= '2025-10-01' AND instante < '2025-10-02' AND equipo_num IS NULL) = 5
        AND EXISTS (SELECT 1 FROM dbo.AvisosLecturasSinIdentificar WHERE caja_id = @caja2 AND inversor_num = @i3 AND estado = 'ACTIVO' AND ventanas = 5) THEN 1 ELSE 0 END, NULL;
    EXEC dbo.sp_vx_sesiones_revisar @desde = '2025-10-01', @hasta = '2025-10-01T01:00:00', @toma_num = @t3;
    INSERT INTO @dd SELECT N'c.2 sesion HUERFANA del motor de tramo', CASE WHEN
        (SELECT COUNT(*) FROM dbo.SesionesMarcha WHERE toma_num = @t3 AND estado = 'HUERFANA' AND equipo_num IS NULL AND fin IS NOT NULL) = 1 THEN 1 ELSE 0 END, NULL;
    EXEC #lote @t3, '2025-10-01T00:30:00', 2, 0, '28FF000000000A02', @l OUTPUT;
    EXEC dbo.sp_vx_captura_lote_recibir @dispositivo_codigo = 'TB-NODO-B', @lecturas = @l, @provenance = 'SIMULADA';
    INSERT INTO @dd SELECT N'c.3 la sonda del motor de tramo re-atribuye las 5 ventanas, la sesion pasa a ASIGNADA y el aviso a RESUELTO', CASE WHEN
        (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE toma_num = @t3 AND instante >= '2025-10-01' AND instante < '2025-10-02' AND equipo_num = @mt) = 7
        AND (SELECT COUNT(*) FROM dbo.SesionesMarcha WHERE toma_num = @t3 AND estado = 'ASIGNADA' AND equipo_num = @mt) = 1
        AND EXISTS (SELECT 1 FROM dbo.AvisosLecturasSinIdentificar WHERE caja_id = @caja2 AND inversor_num = @i3 AND estado = 'RESUELTO' AND equipo_num = @mt) THEN 1 ELSE 0 END, NULL;
    -- sin cruzar una ventana ya identificada con otro equipo: ventanas huerfanas, una identificada con el CERO y de nuevo huerfanas, luego sonda del motor
    EXEC #lote @t3, '2025-10-01T01:00:00', 2, 0, NULL, @l OUTPUT;
    EXEC dbo.sp_vx_captura_lote_recibir @dispositivo_codigo = 'TB-NODO-B', @lecturas = @l, @provenance = 'SIMULADA';
    EXEC #lote @t3, '2025-10-01T01:10:00', 1, 0, '28FF000000000A01', @l OUTPUT;
    EXEC dbo.sp_vx_captura_lote_recibir @dispositivo_codigo = 'TB-NODO-B', @lecturas = @l, @provenance = 'SIMULADA';
    EXEC #lote @t3, '2025-10-01T01:15:00', 2, 0, NULL, @l OUTPUT;
    EXEC dbo.sp_vx_captura_lote_recibir @dispositivo_codigo = 'TB-NODO-B', @lecturas = @l, @provenance = 'SIMULADA';
    EXEC #lote @t3, '2025-10-01T01:25:00', 1, 0, '28FF000000000A02', @l OUTPUT;
    EXEC dbo.sp_vx_captura_lote_recibir @dispositivo_codigo = 'TB-NODO-B', @lecturas = @l, @provenance = 'SIMULADA';
    INSERT INTO @dd SELECT N'c.4 la re-atribucion no cruza una ventana ya identificada con otro equipo (CERO en medio)', CASE WHEN
        (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE toma_num = @t3 AND instante >= '2025-10-01T01:00:00' AND instante < '2025-10-01T01:15:00' AND equipo_num = @eq) = 3
        AND (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE toma_num = @t3 AND instante >= '2025-10-01T01:15:00' AND instante < '2025-10-01T01:30:00' AND equipo_num = @mt) = 3 THEN 1 ELSE 0 END, NULL;
    ROLLBACK;
    INSERT INTO #res_b SELECT nombre, ok, detalle FROM @dd;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #res_b VALUES (N'caso (error inesperado)', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()));
END CATCH
GO

-- ============================================================
-- Caso e: «inversor en la caja» de la alarma (programado o automatico) y compilacion mensual sin atribuir huerfanas
-- ============================================================
BEGIN TRY
    DECLARE @dd TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
    BEGIN TRAN;
    EXEC #setup;
    DECLARE @t1 SMALLINT = (SELECT num FROM #tn WHERE k = 1), @t2 SMALLINT = (SELECT num FROM #tn WHERE k = 2), @c1 VARCHAR(8) = (SELECT caja FROM #tn WHERE k = 1);
    DECLARE @eq SMALLINT = (SELECT equipo_num FROM dbo.Equipos WHERE codigo = 'TB-CERO-1'), @i1 SMALLINT = (SELECT inversor_num FROM dbo.Inversores WHERE serie = 'TB-INV-1');
    DECLARE @actor UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'tb_admin');
    DECLARE @l NVARCHAR(MAX), @l0 NVARCHAR(MAX), @l2 NVARCHAR(MAX), @nodoA UNIQUEIDENTIFIER = (SELECT nodo_id FROM dbo.Nodos WHERE mac = 'AABB00000001');
    -- 4 ventanas en marcha + 1 parada, sin sonda (toma 1): aviso ACTIVO y sesion HUERFANA sin equipo
    EXEC #lote @t1, '2025-10-01T00:05:00', 4, 300, NULL, @l0 OUTPUT;
    EXEC #lote @t1, '2025-10-01T00:25:00', 1, 0, NULL, @l2 OUTPUT;
    SET @l = LEFT(@l0, LEN(@l0) - 1) + N',' + SUBSTRING(@l2, 2, LEN(@l2));
    EXEC dbo.sp_vx_captura_lote_recibir @dispositivo_codigo = 'TB-NODO-A', @lecturas = @l, @provenance = 'SIMULADA';
    INSERT INTO @dd SELECT N'e.1 sin programar: la alarma devuelve la entrada del ESP32 (Tomas.numero)', CASE WHEN
        (SELECT COUNT(*) FROM dbo.vw_AlarmaLecturasSinIdentificar WHERE nodo_id = @nodoA AND inversor_num = @i1) = 1
        AND (SELECT inversor_en_caja FROM dbo.vw_AlarmaLecturasSinIdentificar WHERE nodo_id = @nodoA AND inversor_num = @i1)
            = (SELECT numero FROM dbo.Tomas WHERE toma_num = @t1) THEN 1 ELSE 0 END, NULL;
    -- el administrador programa el numero al asignar el inversor a la toma
    EXEC dbo.sp_vx_inversor_asignar_toma @actor_id = @actor, @serie = 'TB-INV-1', @caja_codigo = @c1, @toma_numero = 1, @cero_codigo = 'TB-CERO-1',
         @motivo = N'prueba numero', @silencioso = 1, @numero_en_caja = 2;
    INSERT INTO @dd SELECT N'e.2 programado por el admin: la alarma devuelve el numero programado (2)', CASE WHEN
        (SELECT inversor_en_caja FROM dbo.vw_AlarmaLecturasSinIdentificar WHERE nodo_id = @nodoA AND inversor_num = @i1) = 2
        AND (SELECT numero_en_caja FROM dbo.TomaInversorHistorial h JOIN dbo.Inversores i ON i.inversor_id = h.inversor_id WHERE i.serie = 'TB-INV-1' AND h.hasta IS NULL) = 2 THEN 1 ELSE 0 END, NULL;
    -- ventanas identificadas con la sonda del CERO en la toma 2 (otra toma): la compilacion no debe atribuir la sesion huerfana de la toma 1
    EXEC #lote @t2, '2025-10-01T03:00:00', 3, 300, '28FF000000000A01', @l OUTPUT;
    EXEC dbo.sp_vx_captura_lote_recibir @dispositivo_codigo = 'TB-NODO-A', @lecturas = @l, @provenance = 'SIMULADA';
    EXEC dbo.sp_vx_sesiones_revisar @desde = '2025-10-01', @hasta = '2025-10-01T02:00:00', @toma_num = @t1;
    INSERT INTO @dd SELECT N'e.3 hay una sesion HUERFANA sin equipo en la toma 1', CASE WHEN
        (SELECT COUNT(*) FROM dbo.SesionesMarcha WHERE toma_num = @t1 AND estado = 'HUERFANA' AND equipo_num IS NULL AND inicio >= '2025-10-01' AND inicio < '2025-11-01') >= 1 THEN 1 ELSE 0 END, NULL;
    -- el CERO de prueba necesita una funcion de motor conocida para que la compilacion lo resuma
    UPDATE dbo.Equipos SET tipo_equipo_num = (SELECT TOP (1) f.tipo_equipo_id FROM dbo.FuncionesMotor f WHERE f.activo = 1 ORDER BY f.funcion_motor_id) WHERE equipo_num = @eq;
    EXEC dbo.sp_vx_compilacion_mensual @mes = '2025-10-01', @silencioso = 1;
    INSERT INTO @dd SELECT N'e.4 la compilacion mensual no atribuye la huerfana sin equipo al CERO (sesiones_huerfanas = 0)', CASE WHEN
        (SELECT ISNULL(SUM(sesiones_huerfanas), 0) FROM dbo.ResumenMensualEquipo WHERE equipo_num = @eq AND mes = '2025-10-01') = 0 THEN 1 ELSE 0 END,
        CONCAT(N'filas equipo=', (SELECT COUNT(*) FROM dbo.ResumenMensualEquipo WHERE equipo_num = @eq AND mes = '2025-10-01'), N' todas=', (SELECT COUNT(*) FROM dbo.ResumenMensualEquipo WHERE mes = '2025-10-01'), N' huerf=', (SELECT ISNULL(SUM(sesiones_huerfanas), 0) FROM dbo.ResumenMensualEquipo WHERE mes = '2025-10-01'));
    ROLLBACK;
    INSERT INTO #res_b SELECT nombre, ok, detalle FROM @dd;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #res_b VALUES (N'caso e (error inesperado)', 0, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()));
END CATCH
GO

-- ============================================================
-- Resultado
-- ============================================================
SELECT nombre, CASE ok WHEN 1 THEN 'OK' ELSE 'FALLO' END AS resultado, detalle FROM #res_b ORDER BY 1;
DECLARE @ok INT = (SELECT COUNT(*) FROM #res_b WHERE ok = 1), @mal INT = (SELECT COUNT(*) FROM #res_b WHERE ok = 0);
PRINT CONCAT(N'S3_regla_sonda: ', @ok, N' OK / ', @mal, N' FALLO');
IF @mal > 0 THROW 51000, N'Hay pruebas de la regla de sonda que fallan.', 1;
GO
