SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- S3_V031_conexion_energia_pruebas.sql
-- Pruebas de F07 / S3 (V031): tramo en un punto de caja y su nodo (sp_vx_inversor_asignar_toma con MOTOR_TRAMO_CORREA,
-- fn_vx_conexion_en, vw_NodoEquiposVigente); motor vigente antes y despues de un cambio (fn_vx_motor_vigente);
-- fn_vx_lecturas_equipo_conexion con un CERO movido de caja a mitad del dia; energia POR EQUIPO (fn_vx_energia_linea: el tramo con
-- su propia fila, sin totales por tipo); estado de un tramo (sp_vx_estados_recalcular ya no exige CERO); sello lote x mes x
-- equipo (fn_vx_lote_equipo_mes con un tramo que cruza el mes; ProduccionLoteEquipo inalterable) y kwh_otros ausente (dec. 111).
-- Solo VERTEX_PRUEBA. Todo dentro de BEGIN TRAN ... ROLLBACK (no deja nada); estructura propia (linea, cajas, nodo,
-- tramo, CERO, motores, inversores) con codigos TV31-*, sin depender de lo minado. Termina con error 51000 si algo falla.
-- ============================================================
SET NOCOUNT ON;
GO
IF DB_NAME() <> 'VERTEX_PRUEBA'
    RAISERROR (N'Estas pruebas solo se ejecutan en VERTEX_PRUEBA.', 20, 1) WITH LOG;
GO
IF OBJECT_ID('tempdb..#t') IS NOT NULL DROP TABLE #t;
CREATE TABLE #t (id INT IDENTITY(1, 1), nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
GO

DECLARE @r TABLE (n NVARCHAR(200), ok BIT, d NVARCHAR(500));
BEGIN TRY
    BEGIN TRANSACTION;
    -- ---------------- Fixture ----------------
    DECLARE @pl UNIQUEIDENTIFIER = (SELECT TOP (1) planta_id FROM dbo.Plantas ORDER BY planta_num);
    DECLARE @ar UNIQUEIDENTIFIER = ISNULL((SELECT TOP (1) area_id FROM dbo.Lineas ORDER BY numero), '22222222-2222-2222-2222-222222222201');
    DECLARE @lnum TINYINT = (SELECT ISNULL(MAX(numero), 0) + 1 FROM dbo.Lineas WHERE planta_id = @pl);
    DECLARE @ln UNIQUEIDENTIFIER = NEWID(), @caja1 UNIQUEIDENTIFIER = NEWID(), @caja2 UNIQUEIDENTIFIER = NEWID();
    DECLARE @tA UNIQUEIDENTIFIER = NEWID(), @tB UNIQUEIDENTIFIER = NEWID(), @tC UNIQUEIDENTIFIER = NEWID();
    INSERT INTO dbo.Lineas (linea_id, area_id, codigo, nombre, planta_id, numero)
    VALUES (@ln, @ar, 'L' + CAST(@lnum AS VARCHAR(3)), N'Linea prueba V31', @pl, @lnum);
    INSERT INTO dbo.CajasInversores (caja_id, linea, posicion, linea_id, activa) VALUES (@caja1, @lnum, 1, @ln, 1), (@caja2, @lnum, 2, @ln, 1);
    DECLARE @cod1 VARCHAR(8) = (SELECT codigo FROM dbo.CajasInversores WHERE caja_id = @caja1);
    -- caja 1: punto 1 (CERO) y punto 2 (inversor del tramo, se agrega como en el minado); caja 2: punto 1 (CERO movido)
    INSERT INTO dbo.Tomas (toma_id, caja_id, numero) VALUES (@tA, @caja1, 1), (@tB, @caja1, 2), (@tC, @caja2, 1);
    DECLARE @numA SMALLINT = (SELECT toma_num FROM dbo.Tomas WHERE toma_id = @tA),
            @numB SMALLINT = (SELECT toma_num FROM dbo.Tomas WHERE toma_id = @tB),
            @numC SMALLINT = (SELECT toma_num FROM dbo.Tomas WHERE toma_id = @tC);
    -- nodo en la caja 1 (la caja 2 queda sin nodo)
    INSERT INTO dbo.Dispositivos (codigo, nombre, tipo) VALUES ('TV31-NODO', N'Nodo prueba V31', 'NODO');
    INSERT INTO dbo.Nodos (mac, nombre, dispositivo_id, tipo)
    SELECT 'AABB3100000A', nombre, dispositivo_id, 'CAJA' FROM dbo.Dispositivos WHERE codigo = 'TV31-NODO';
    DECLARE @nodo UNIQUEIDENTIFIER = (SELECT nodo_id FROM dbo.Nodos WHERE mac = 'AABB3100000A');
    DECLARE @nodo_num SMALLINT = (SELECT nodo_num FROM dbo.Nodos WHERE nodo_id = @nodo);
    INSERT INTO dbo.AsignacionNodoCaja (nodo_id, caja_id, desde, motivo) VALUES (@nodo, @caja1, '2026-06-01', N'prueba V31');
    -- administrador
    DECLARE @admin UNIQUEIDENTIFIER = NEWID();
    INSERT INTO dbo.Usuarios (usuario_id, username, nombre, email, password_hash) VALUES (@admin, 'tv31_admin', N'prueba', N'tv31_admin@prueba.test', '$2b$PRUEBA');
    INSERT INTO dbo.UsuarioRoles (usuario_id, rol_id) SELECT @admin, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';
    -- tramo de la linea y su equipo MOTOR_TRAMO_CORREA; un CERO simple
    INSERT INTO dbo.TramosLinea (linea_id, codigo, nombre, orden) VALUES (@ln, 'TV31-T1', N'Tramo prueba 1', 1);
    DECLARE @tramo INT = SCOPE_IDENTITY();
    DECLARE @eqT UNIQUEIDENTIFIER = NEWID(), @eqC UNIQUEIDENTIFIER = NEWID();
    INSERT INTO dbo.Equipos (equipo_id, codigo, nombre, tipo_equipo_id, perfil_id, area_id, linea_id, activo, tipo_equipo_num, planta_id, tramo_id)
    SELECT @eqT, 'TV31-MT-1', N'Motor de tramo prueba', t.tipo_equipo_id, p.perfil_id, @ar, @ln, 1, t.tipo_equipo_num, @pl, @tramo
    FROM dbo.TiposEquipo t JOIN dbo.PerfilesEquipo p ON p.codigo = 'MOTOR_TRAMO' WHERE t.codigo = 'MOTOR_TRAMO_CORREA';
    INSERT INTO dbo.Equipos (equipo_id, codigo, nombre, tipo_equipo_id, perfil_id, area_id, linea_id, activo, tipo_equipo_num, planta_id)
    SELECT @eqC, 'TV31-CERO-1', N'CERO prueba', t.tipo_equipo_id, p.perfil_id, @ar, @ln, 1, t.tipo_equipo_num, @pl
    FROM dbo.TiposEquipo t JOIN dbo.PerfilesEquipo p ON p.codigo = 'CERO_SIMPLE' WHERE t.codigo = 'CERO';
    DECLARE @numT SMALLINT = (SELECT equipo_num FROM dbo.Equipos WHERE equipo_id = @eqT),
            @numCe SMALLINT = (SELECT equipo_num FROM dbo.Equipos WHERE equipo_id = @eqC);
    -- motores: uno del tramo; dos del CERO (A hasta el 10/06, B desde el 10/06)
    DECLARE @fT SMALLINT = (SELECT f.funcion_motor_id FROM dbo.FuncionesMotor f WHERE f.codigo = 'TRACCION_CORREA'),
            @fB SMALLINT = (SELECT f.funcion_motor_id FROM dbo.FuncionesMotor f JOIN dbo.TiposEquipo t ON t.tipo_equipo_num = f.tipo_equipo_id
                            WHERE t.codigo = 'CERO' AND f.codigo = 'BOMBA');
    INSERT INTO dbo.Motores (codigo, nombre, funcion_motor_id) VALUES ('TV31-M-T', N'Motor tramo', @fT), ('TV31-M-A', N'Motor A', @fB), ('TV31-M-B', N'Motor B', @fB);
    DECLARE @mT UNIQUEIDENTIFIER = (SELECT motor_id FROM dbo.Motores WHERE codigo = 'TV31-M-T'),
            @mA UNIQUEIDENTIFIER = (SELECT motor_id FROM dbo.Motores WHERE codigo = 'TV31-M-A'),
            @mB UNIQUEIDENTIFIER = (SELECT motor_id FROM dbo.Motores WHERE codigo = 'TV31-M-B');
    INSERT INTO dbo.EquipoMotorHistorial (equipo_id, motor_id, fecha_inicio, fecha_fin, motivo, registrado_por, funcion_motor_id)
    VALUES (@eqT, @mT, '2026-06-01', NULL, N'prueba V31', @admin, @fT),
           (@eqC, @mA, '2026-06-01', '2026-06-10', N'prueba V31', @admin, @fB),
           (@eqC, @mB, '2026-06-10', NULL, N'prueba V31', @admin, @fB);
    -- inversores
    DECLARE @mod SMALLINT = (SELECT TOP (1) modelo_inversor_id FROM dbo.ModelosInversor);
    INSERT INTO dbo.Inversores (modelo, serie, modelo_inversor_id) VALUES (N'GA500', 'TV31-INV-C', @mod), (N'GA500', 'TV31-INV-T', @mod);
    DECLARE @invC UNIQUEIDENTIFIER = (SELECT inversor_id FROM dbo.Inversores WHERE serie = 'TV31-INV-C'),
            @invCn SMALLINT = (SELECT inversor_num FROM dbo.Inversores WHERE serie = 'TV31-INV-C'),
            @invTn SMALLINT = (SELECT inversor_num FROM dbo.Inversores WHERE serie = 'TV31-INV-T');
    -- CERO: caja 1 punto 1 hasta el 20/06 12:00, luego caja 2 punto 1 (movido a mitad del dia)
    INSERT INTO dbo.TomaInversorHistorial (toma_id, inversor_id, equipo_id, motor_id, desde, hasta, motivo)
    VALUES (@tA, @invC, @eqC, @mB, '2026-06-01', '2026-06-20 12:00', N'prueba V31'),
           (@tC, @invC, @eqC, @mB, '2026-06-20 12:00', NULL, N'prueba V31');

    -- ---------------- 1. Tramo en un punto de caja y su nodo ----------------
    DECLARE @e1 NVARCHAR(500) = NULL;
    BEGIN TRY
        EXEC dbo.sp_vx_inversor_asignar_toma @actor_id = @admin, @serie = 'TV31-INV-T', @caja_codigo = @cod1, @toma_numero = 2,
             @cero_codigo = 'TV31-MT-1', @motivo = N'prueba V31: inversor del tramo en la caja mas cercana', @silencioso = 1,
             @desde = '2026-06-01';
    END TRY
    BEGIN CATCH
        SET @e1 = LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE()), 500);
    END CATCH
    INSERT INTO @r SELECT N'1a. sp_vx_inversor_asignar_toma acepta un motor de tramo (con su motor)',
        CASE WHEN @e1 IS NULL AND EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial WHERE toma_id = @tB AND equipo_id = @eqT AND motor_id = @mT AND hasta IS NULL)
             THEN 1 ELSE 0 END, @e1;
    INSERT INTO @r SELECT N'1b. fn_vx_conexion_en: el tramo sale en el nodo de su caja, como no CERO y con su orden',
        CASE WHEN EXISTS (SELECT 1 FROM dbo.fn_vx_conexion_en('2026-06-15') c
                          WHERE c.equipo_id = @eqT AND c.nodo_num = @nodo_num AND c.es_cero = 0 AND c.tramo_orden = 1
                            AND c.tipo_equipo = 'MOTOR_TRAMO_CORREA' AND c.toma_num = @numB AND c.motor_id = @mT)
             THEN 1 ELSE 0 END, NULL;
    INSERT INTO @r SELECT N'1c. vw_NodoEquiposVigente: hoy el nodo tiene el tramo y no el CERO (que se movio a la caja 2, sin nodo)',
        CASE WHEN EXISTS (SELECT 1 FROM dbo.vw_NodoEquiposVigente v WHERE v.nodo_id = @nodo AND v.equipo_id = @eqT)
              AND NOT EXISTS (SELECT 1 FROM dbo.vw_NodoEquiposVigente v WHERE v.nodo_id = @nodo AND v.equipo_id = @eqC)
              AND EXISTS (SELECT 1 FROM dbo.vw_NodoEquiposVigente v WHERE v.equipo_id = @eqC AND v.caja_id = @caja2 AND v.nodo_id IS NULL)
             THEN 1 ELSE 0 END, NULL;

    -- ---------------- 2. Motor vigente antes y despues de un cambio ----------------
    INSERT INTO @r SELECT N'2. fn_vx_motor_vigente: motor A el 05/06, motor B el 12/06, ninguno el 31/05',
        CASE WHEN (SELECT motor_id FROM dbo.fn_vx_motor_vigente(@eqC, @fB, '2026-06-05')) = @mA
              AND (SELECT motor_id FROM dbo.fn_vx_motor_vigente(@eqC, @fB, '2026-06-12')) = @mB
              AND (SELECT motor_id FROM dbo.fn_vx_motor_vigente(@eqC, @fB, '2026-06-10')) = @mB
              AND NOT EXISTS (SELECT 1 FROM dbo.fn_vx_motor_vigente(@eqC, @fB, '2026-05-31'))
             THEN 1 ELSE 0 END, NULL;

    -- ---------------- 3. fn_vx_lecturas_equipo_conexion con el CERO movido a mitad del dia ----------------
    INSERT INTO dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits,
                                          frec_cambios, atraso_min, calidad, origen, energia_wh)
    VALUES ('2026-06-20 10:00', @numA, @invCn, @numCe, 300, 0, 300, 1, 0, 0, 1, 2, 250),
           ('2026-06-20 14:00', @numC, @invCn, @numCe, 300, 0, 300, 1, 0, 0, 1, 2, 250);
    INSERT INTO @r SELECT N'3. fn_vx_lecturas_equipo_conexion: 10:00 en la caja 1 con nodo; 14:00 en la caja 2 sin nodo',
        CASE WHEN (SELECT COUNT(*) FROM dbo.fn_vx_lecturas_equipo_conexion(@numCe, '2026-06-20', '2026-06-21')) = 2
              AND EXISTS (SELECT 1 FROM dbo.fn_vx_lecturas_equipo_conexion(@numCe, '2026-06-20', '2026-06-21') x
                          WHERE x.instante = '2026-06-20 10:00' AND x.caja_id = @caja1 AND x.nodo_id = @nodo AND x.motor_id = @mB AND x.funcion_motor_id = @fB)
              AND EXISTS (SELECT 1 FROM dbo.fn_vx_lecturas_equipo_conexion(@numCe, '2026-06-20', '2026-06-21') x
                          WHERE x.instante = '2026-06-20 14:00' AND x.caja_id = @caja2 AND x.nodo_id IS NULL)
             THEN 1 ELSE 0 END, NULL;

    -- ---------------- 4. Energia por equipo: el tramo tiene su propia fila ----------------
    DECLARE @t0 DECIMAL(12, 3) = (SELECT kwh FROM dbo.fn_vx_energia_linea(@ln, '2026-06-01', '2026-07-01') WHERE equipo_id = @eqT);
    DECLARE @c0 DECIMAL(12, 3) = (SELECT kwh FROM dbo.fn_vx_energia_linea(@ln, '2026-06-01', '2026-07-01') WHERE equipo_id = @eqC);
    INSERT INTO dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits,
                                          frec_cambios, atraso_min, calidad, origen, energia_wh)
    VALUES ('2026-06-15 10:00', @numB, @invTn, @numT, 300, 1, 300, 1, 0, 0, 1, 2, 500);
    DECLARE @t1 DECIMAL(12, 3), @t1arr INT, @t1es BIT;
    SELECT @t1 = kwh, @t1arr = arranques, @t1es = es_cero FROM dbo.fn_vx_energia_linea(@ln, '2026-06-01', '2026-07-01') WHERE equipo_id = @eqT;
    DECLARE @c1 DECIMAL(12, 3) = (SELECT kwh FROM dbo.fn_vx_energia_linea(@ln, '2026-06-01', '2026-07-01') WHERE equipo_id = @eqC);
    INSERT INTO @r SELECT N'4. fn_vx_energia_linea: el tramo pasa de 0 a 0,5 kWh en su fila (1 arranque); el CERO sigue en 0,5',
        CASE WHEN @t0 = 0 AND @t1 = 0.5 AND @t1arr = 1 AND @t1es = 0 AND @c0 = 0.5 AND @c1 = 0.5 THEN 1 ELSE 0 END,
        CONCAT(N'tramo ', @t0, N' -> ', @t1, N'; CERO ', @c0, N' -> ', @c1);

    -- ---------------- 5. Estado de un tramo con una fila de prueba ----------------
    DECLARE @e5 NVARCHAR(500) = NULL;
    BEGIN TRY
        EXEC dbo.sp_vx_estados_recalcular @equipo_id = @eqT, @completo = 1;
    END TRY
    BEGIN CATCH
        SET @e5 = LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE()), 500);
    END CATCH
    INSERT INTO @r SELECT N'5. sp_vx_estados_recalcular acepta un motor de tramo (fila de control creada)',
        CASE WHEN @e5 IS NULL AND EXISTS (SELECT 1 FROM dbo.EstadoCalculo WHERE equipo_id = @eqT) THEN 1 ELSE 0 END, @e5;

    -- ---------------- 6. Sello lote x mes x equipo (dec. 111) ----------------
    INSERT INTO @r SELECT N'6a. kwh_otros no existe en ninguna tabla; ProduccionLoteEquipo y su trigger existen',
        CASE WHEN NOT EXISTS (SELECT 1 FROM sys.columns WHERE name = 'kwh_otros')
              AND OBJECT_ID('dbo.ProduccionLoteEquipo', 'U') IS NOT NULL AND OBJECT_ID('dbo.TR_ProdLoteEq_inalterable', 'TR') IS NOT NULL
             THEN 1 ELSE 0 END, NULL;
    DECLARE @prod INT = (SELECT TOP (1) producto_id FROM dbo.ProduccionProductos ORDER BY producto_id),
            @form INT = (SELECT TOP (1) formato_id FROM dbo.ProduccionFormatos ORDER BY formato_id);
    IF @prod IS NOT NULL AND @form IS NOT NULL
    BEGIN
        -- lote con un tramo del 30/06 22:00 al 01/07 02:00; lecturas: CERO el 30/06 23:00 (caja 2), tramo el 01/07 01:00
        INSERT INTO dbo.ProduccionLotes (numero, codigo, producto_id, formato_id, linea, linea_id, inicio_prog, fin_prog, m2_programados,
                                         estado, carga_id, creado_por)
        SELECT ISNULL(MAX(numero), 0) + 1, 'TV31-L1', @prod, @form, @lnum, @ln, '2026-06-30 22:00', '2026-07-01 02:00', 100,
               'PROGRAMADO', NEWID(), @admin
        FROM dbo.ProduccionLotes;
        DECLARE @lote INT = SCOPE_IDENTITY();
        INSERT INTO dbo.ProduccionTramos (lote_id, numero, linea, formato_id, area_m2, inicio_clic, inicio_por, inicio_nota,
                                          inicio_real, inicio_fuente, cierre_tipo, cierre_clic, cierre_por, cierre_nota, fin_real)
        VALUES (@lote, 1, @lnum, @form, 1, '2026-06-30 22:00', @admin, N'prueba V31 tramo', '2026-06-30 22:00', 'CLIC',
                'FINALIZAR', '2026-07-01 02:00', @admin, N'prueba V31 cierre', '2026-07-01 02:00');
        INSERT INTO dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits,
                                              frec_cambios, atraso_min, calidad, origen, energia_wh)
        VALUES ('2026-06-30 23:00', @numC, @invCn, @numCe, 300, 0, 300, 1, 0, 0, 1, 2, 250),
               ('2026-07-01 01:00', @numB, @invTn, @numT, 300, 1, 300, 1, 0, 0, 1, 2, 400);
        INSERT INTO @r SELECT N'6b. fn_vx_lote_equipo_mes: junio = CERO 0,25; julio = tramo 0,4; sin filas cruzadas',
            CASE WHEN EXISTS (SELECT 1 FROM dbo.fn_vx_lote_equipo_mes(@lote, NULL, NULL, '2026-07-02') x
                              WHERE x.mes = '2026-06-01' AND x.equipo_id = @eqC AND x.kwh = 0.25 AND x.ventanas = 1)
                  AND EXISTS (SELECT 1 FROM dbo.fn_vx_lote_equipo_mes(@lote, NULL, NULL, '2026-07-02') x
                              WHERE x.mes = '2026-07-01' AND x.equipo_id = @eqT AND x.kwh = 0.4 AND x.arranques = 1)
                  AND NOT EXISTS (SELECT 1 FROM dbo.fn_vx_lote_equipo_mes(@lote, NULL, NULL, '2026-07-02') x
                                  WHERE x.ventanas > 0 AND ((x.mes = '2026-06-01' AND x.equipo_id = @eqT) OR (x.mes = '2026-07-01' AND x.equipo_id = @eqC)))
                  AND NOT EXISTS (SELECT 1 FROM dbo.fn_vx_lote_equipo_mes(@lote, '2026-07-01', '2026-07-01', '2026-07-02') x WHERE x.mes = '2026-06-01')
                 THEN 1 ELSE 0 END, NULL;
    END
    -- (6c va en su propio lote al final: el THROW del trigger condena la transaccion y no admite puntos de guardado)
    INSERT INTO @r SELECT N'6d. lote_cerrar y cierre_mes_archivar sellan con fn_vx_lote_equipo_mes',
        CASE WHEN OBJECT_DEFINITION(OBJECT_ID('dbo.sp_vx_produccion_lote_cerrar')) LIKE '%fn_vx_lote_equipo_mes%'
              AND OBJECT_DEFINITION(OBJECT_ID('dbo.sp_vx_cierre_mes_archivar')) LIKE '%fn_vx_lote_equipo_mes%'
             THEN 1 ELSE 0 END, NULL;

    -- ---------------- 7. Las cajas del sello siguen siendo solo CEROS ----------------
    INSERT INTO @r SELECT N'7. fn_vx_produccion_tramo_ceros y horas_confirmar filtran tipo CERO',
        CASE WHEN OBJECT_DEFINITION(OBJECT_ID('dbo.fn_vx_produccion_tramo_ceros')) LIKE '%te.codigo = ''CERO''%'
              AND OBJECT_DEFINITION(OBJECT_ID('dbo.sp_vx_produccion_horas_confirmar')) LIKE '%te.codigo = ''CERO''%'
             THEN 1 ELSE 0 END, NULL;

    IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO @r VALUES (N'excepcion inesperada', 0, LEFT(CONCAT(ERROR_NUMBER(), N' ', ERROR_MESSAGE(), N' linea ', ERROR_LINE()), 500));
END CATCH
INSERT INTO #t (nombre, ok, detalle) SELECT n, ok, d FROM @r;
GO

-- ---------------- 6c. Sello inalterable: una transaccion por intento (el THROW del trigger la condena) ----------------
DECLARE @lote INT = (SELECT TOP (1) lote_id FROM dbo.ProduccionLotes ORDER BY lote_id),
        @eq UNIQUEIDENTIFIER = (SELECT TOP (1) equipo_id FROM dbo.Equipos ORDER BY codigo);
DECLARE @num SMALLINT = (SELECT equipo_num FROM dbo.Equipos WHERE equipo_id = @eq);
DECLARE @eu INT = NULL, @ed INT = NULL, @ins BIT = 0, @k INT = 1;
IF @lote IS NOT NULL AND @eq IS NOT NULL
BEGIN
    WHILE @k <= 2
    BEGIN
        BEGIN TRY
            BEGIN TRANSACTION;
            INSERT INTO dbo.ProduccionLoteEquipo (lote_id, mes, equipo_id, equipo_num, linea_id, kwh, seg_marcha, arranques, ventanas, origen, sellado_en, hash)
            VALUES (@lote, '2000-01-01', @eq, @num, NULL, 0.4, 300, 1, 1, 'CIERRE_LOTE', '2000-02-01', HASHBYTES('SHA2_256', 'prueba'));
            IF EXISTS (SELECT 1 FROM dbo.ProduccionLoteEquipo WHERE lote_id = @lote AND mes = '2000-01-01') SET @ins = 1;
            BEGIN TRY
                IF @k = 1 UPDATE dbo.ProduccionLoteEquipo SET kwh = kwh + 1 WHERE lote_id = @lote AND mes = '2000-01-01';
                ELSE DELETE FROM dbo.ProduccionLoteEquipo WHERE lote_id = @lote AND mes = '2000-01-01';
            END TRY
            BEGIN CATCH
                IF @k = 1 SET @eu = ERROR_NUMBER(); ELSE SET @ed = ERROR_NUMBER();
            END CATCH
            IF @@TRANCOUNT > 0 ROLLBACK;
        END TRY
        BEGIN CATCH
            IF @@TRANCOUNT > 0 ROLLBACK;
            IF @k = 1 SET @eu = -ERROR_NUMBER(); ELSE SET @ed = -ERROR_NUMBER();
        END CATCH
        SET @k += 1;
    END
    INSERT INTO #t (nombre, ok, detalle) SELECT N'6c. ProduccionLoteEquipo no acepta UPDATE ni DELETE (50400)',
        CASE WHEN @ins = 1 AND @eu = 50400 AND @ed = 50400
              AND NOT EXISTS (SELECT 1 FROM dbo.ProduccionLoteEquipo WHERE lote_id = @lote AND mes = '2000-01-01') THEN 1 ELSE 0 END,
        CONCAT(N'update ', @eu, N'; delete ', @ed);
END
GO

DECLARE @ok INT = (SELECT COUNT(*) FROM #t WHERE ok = 1), @mal INT = (SELECT COUNT(*) FROM #t WHERE ok = 0);
SELECT CASE WHEN ok = 1 THEN 'OK' ELSE 'FALLO' END AS resultado, nombre, detalle FROM #t ORDER BY id;
SELECT @ok AS ok, @mal AS fallos;
IF @mal > 0 THROW 51000, N'Hay pruebas que fallaron.', 1;
GO
