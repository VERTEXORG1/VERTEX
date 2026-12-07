SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- S2_D_cierre_costos_pruebas.sql  (F07 / S2 etapa 3, grupo D)
-- Pruebas de cierre mensual, archivo, copias, purga, espacio, medidores, tarifas, precios y permisos (V027, V028).
-- Solo VERTEX_PRUEBA. Cada caso crea sus datos dentro de BEGIN TRAN ... ROLLBACK (no deja nada). Mes de prueba: 2025-02.
-- Sale con error 51000 si alguna prueba falla.
-- ============================================================
SET NOCOUNT ON;
GO
IF DB_NAME() <> 'VERTEX_PRUEBA' RAISERROR (N'Estas pruebas solo se ejecutan en VERTEX_PRUEBA.', 20, 1) WITH LOG;
GO
IF OBJECT_ID('tempdb..#t') IS NOT NULL DROP TABLE #t;
CREATE TABLE #t (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
CREATE TABLE #ctx (k VARCHAR(20) PRIMARY KEY, v UNIQUEIDENTIFIER NULL, n INT NULL);
GO
CREATE OR ALTER PROCEDURE #ok @nombre NVARCHAR(200), @cond BIT, @detalle NVARCHAR(500) = NULL
AS INSERT INTO #t VALUES (@nombre, ISNULL(@cond, 0), @detalle);
GO
-- Datos base: admin y consulta, 2 CEROS en lineas 1 y 2, un dia de lecturas, nodo, eventos, paros, orden, lote con cierre
CREATE OR ALTER PROCEDURE #prep
AS
BEGIN
    SET NOCOUNT ON;
    DELETE FROM #ctx;
    DECLARE @admin UNIQUEIDENTIFIER, @cons UNIQUEIDENTIFIER, @planta UNIQUEIDENTIFIER = (SELECT TOP (1) planta_id FROM dbo.Plantas ORDER BY planta_num);
    -- Estructura propia (2 lineas con caja y toma nuevas, numeros libres): no depende de lo que traiga la base (minada o limpia)
    DECLARE @ar UNIQUEIDENTIFIER = ISNULL((SELECT TOP (1) area_id FROM dbo.Lineas ORDER BY numero), '22222222-2222-2222-2222-222222222201');
    DECLARE @n1 TINYINT = (SELECT ISNULL(MAX(numero), 0) + 1 FROM dbo.Lineas WHERE planta_id = @planta), @n2 TINYINT;
    SET @n2 = @n1 + 1;
    DECLARE @l1 UNIQUEIDENTIFIER = NEWID(), @l2 UNIQUEIDENTIFIER = NEWID(), @cj1 UNIQUEIDENTIFIER = NEWID(), @cj2 UNIQUEIDENTIFIER = NEWID();
    INSERT INTO dbo.Lineas (linea_id, area_id, codigo, nombre, planta_id, numero)
    VALUES (@l1, @ar, 'L' + CAST(@n1 AS VARCHAR(3)), N'Linea prueba D1', @planta, @n1), (@l2, @ar, 'L' + CAST(@n2 AS VARCHAR(3)), N'Linea prueba D2', @planta, @n2);
    INSERT INTO dbo.CajasInversores (caja_id, linea, posicion, linea_id) VALUES (@cj1, @n1, 1, @l1), (@cj2, @n2, 1, @l2);
    INSERT INTO dbo.Tomas (caja_id, numero) VALUES (@cj1, 1), (@cj2, 1);
    INSERT INTO dbo.Usuarios (username, nombre, email, password_hash) VALUES ('zz_admin_d', N'Admin prueba D', N'zza@prueba.test', '$2b$PRUEBA'), ('zz_cons_d', N'Consulta prueba D', N'zzc@prueba.test', '$2b$PRUEBA');
    SELECT @admin = usuario_id FROM dbo.Usuarios WHERE username = 'zz_admin_d';
    SELECT @cons = usuario_id FROM dbo.Usuarios WHERE username = 'zz_cons_d';
    INSERT INTO dbo.UsuarioRoles (usuario_id, rol_id) SELECT @admin, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';
    INSERT INTO dbo.UsuarioRoles (usuario_id, rol_id) SELECT @cons, rol_id FROM dbo.Roles WHERE codigo = 'CONSULTA';

    INSERT INTO dbo.Equipos (codigo, nombre, tipo_equipo_id, perfil_id, area_id, tipo_equipo_num, planta_id, linea_id)
    SELECT c, N'CERO de prueba D', '33333333-3333-3333-3333-333333333301', '33333333-3333-3333-3333-333333333302', '22222222-2222-2222-2222-222222222201',
           (SELECT tipo_equipo_num FROM dbo.TiposEquipo WHERE codigo = 'CERO'), @planta, l
    FROM (VALUES ('ZZD-CERO-1', @l1), ('ZZD-CERO-2', @l2)) v (c, l);
    DECLARE @e1 SMALLINT = (SELECT equipo_num FROM dbo.Equipos WHERE codigo = 'ZZD-CERO-1'), @e2 SMALLINT = (SELECT equipo_num FROM dbo.Equipos WHERE codigo = 'ZZD-CERO-2');
    DECLARE @t1 SMALLINT = (SELECT MIN(t.toma_num) FROM dbo.Tomas t JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id WHERE c.linea_id = @l1);
    DECLARE @t2 SMALLINT = (SELECT MIN(t.toma_num) FROM dbo.Tomas t JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id WHERE c.linea_id = @l2);
    DECLARE @mod SMALLINT = (SELECT MIN(modelo_inversor_id) FROM dbo.ModelosInversor);
    INSERT INTO dbo.Inversores (modelo, serie, modelo_inversor_id) VALUES (N'GA500 prueba', 'ZZD-INV-1', @mod), (N'GA500 prueba', 'ZZD-INV-2', @mod);
    DECLARE @i1 SMALLINT = (SELECT inversor_num FROM dbo.Inversores WHERE serie = 'ZZD-INV-1'), @i2 SMALLINT = (SELECT inversor_num FROM dbo.Inversores WHERE serie = 'ZZD-INV-2');

    -- Un dia (2025-02-10) cada 5 min: 288 ventanas por toma. marcha 300 s salvo las 12 primeras; 40 Wh por ventana; 3 puntos anomalos
    ;WITH n AS (SELECT TOP (288) ROW_NUMBER() OVER (ORDER BY (SELECT 1)) - 1 AS i FROM sys.all_objects a CROSS JOIN sys.all_objects b)
    INSERT INTO dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, atraso_min, calidad, origen,
           energia_wh, kwh_contador_dkwh, horas_oper_contador, temp_motor_max_dc, temp_motor_prom_dc, anomalia_idx_m, bus_dc_min_v, corr_prom_ca, pot_prom_w)
    SELECT DATEADD(MINUTE, n.i * 5, CAST('2025-02-10T00:00:00' AS DATETIME2(0))), x.toma, x.inv, x.eq,
           CASE WHEN n.i < 12 THEN 0 ELSE 300 END, CASE WHEN n.i = 12 THEN x.arr ELSE 0 END, 5, 1, 0, 0, 2,
           40, 1000 + n.i, 10 + n.i / 12, 500 + (n.i % 50), 480, CASE WHEN n.i IN (10, 11, 12) THEN 2000 ELSE 100 END, 300 + (n.i % 7), 200 + (n.i % 4), 900
    FROM n CROSS JOIN (VALUES (@t1, @i1, @e1, 1), (@t2, @i2, @e2, 2)) x (toma, inv, eq, arr);

    -- Piloto: 8 mediciones de CORRIENTE_MOTOR del CERO 1 (horas 8 y 9) que deben ganar a la tabla ancha
    DECLARE @var UNIQUEIDENTIFIER = (SELECT variable_id FROM dbo.Variables WHERE codigo = 'CORRIENTE_MOTOR');
    INSERT INTO dbo.Mediciones (variable_id, equipo_id, valor, unidad, event_time, provenance)
    SELECT @var, (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = @e1), 10 + (i % 4), 'A', DATEADD(MINUTE, i * 15, CAST('2025-02-10T08:00:00' AS DATETIME2(3))), 'SIMULADA'
    FROM (VALUES (0), (1), (2), (3), (4), (5), (6), (7)) v (i);
    INSERT INTO dbo.EstadoRegistros (equipo_id, event_time, ciclo, reg_enc, reg_enc_marca, marca, sin_dato)
    SELECT (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = @e1), DATEADD(MINUTE, i, CAST('2025-02-10T09:00:00' AS DATETIME2(3))), 1, 1, 0, 0, 0
    FROM (VALUES (0), (1), (2)) v (i);

    -- Nodo con 288 ventanas: 20 con senal debil, 1 reinicio, 3 errores de modbus
    INSERT INTO dbo.Dispositivos (codigo, nombre, tipo) VALUES ('ZZD-DISP', N'Dispositivo prueba D', 'NODO');
    INSERT INTO dbo.Nodos (mac, nombre, dispositivo_id) SELECT 'AABBCCDDEE01', N'Nodo prueba D', dispositivo_id FROM dbo.Dispositivos WHERE codigo = 'ZZD-DISP';
    DECLARE @nodo SMALLINT = (SELECT nodo_num FROM dbo.Nodos WHERE mac = 'AABBCCDDEE01');
    ;WITH n AS (SELECT TOP (288) ROW_NUMBER() OVER (ORDER BY (SELECT 1)) - 1 AS i FROM sys.all_objects a CROSS JOIN sys.all_objects b)
    INSERT INTO dbo.LecturasNodo5min (instante, nodo_num, recibido_en, rssi_prom_dbm, rssi_min_dbm, reconexiones, seg_sin_red, causa_reinicio, uptime_s, cola, modbus_errores, origen)
    SELECT DATEADD(MINUTE, i * 5, CAST('2025-02-10T00:00:00' AS DATETIME2(0))), @nodo, DATEADD(MINUTE, i * 5 + 1, CAST('2025-02-10T00:00:00' AS DATETIME2(0))),
           CASE WHEN i < 20 THEN -80 ELSE -70 END, -85, CASE WHEN i = 5 THEN 1 ELSE 0 END, CASE WHEN i = 5 THEN 10 ELSE 0 END,
           CASE WHEN i = 0 THEN 1 END, 1000 + i, 0, CASE WHEN i < 3 THEN 1 ELSE 0 END, 2
    FROM n;

    -- Eventos permanentes y una sesion huerfana de la toma 1
    INSERT INTO dbo.EventosInversor (toma_num, inversor_num, equipo_num, instante, tipo, origen)
    SELECT @t1, @i1, @e1, DATEADD(MINUTE, m, CAST('2025-02-10T10:00:00' AS DATETIME2(0))), t, 2
    FROM (VALUES (0, 'CAMBIO_FRECUENCIA'), (10, 'CAMBIO_FRECUENCIA'), (20, 'CAMBIO_FRECUENCIA'), (30, 'FALLA'), (40, 'ALARMA'), (50, 'ALARMA')) v (m, t);
    INSERT INTO dbo.SesionesMarcha (toma_num, inversor_num, inicio, ultima_lectura, estado)
    VALUES (@t1, @i1, '2025-02-10T05:00:00', '2025-02-10T06:00:00', 'HUERFANA');

    -- Paros del CERO 1: uno planificado de 120 min y uno NO planificado de 60 min que detiene la linea; una orden con 2,5 h y 3 repuestos
    DECLARE @eq1 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = @e1);
    INSERT INTO dbo.Paros (alcance, planta_id, linea_id, equipo_id, inicio, fin, detiene_linea, estado, causa_id)
    VALUES ('EQUIPO', @planta, @l1, @eq1, '2025-02-12T08:00:00', '2025-02-12T10:00:00', 0, 'CONFIRMADO', 1),
           ('EQUIPO', @planta, @l1, @eq1, '2025-02-12T12:00:00', '2025-02-12T13:00:00', 1, 'CONFIRMADO', 4);
    DECLARE @int UNIQUEIDENTIFIER = NEWID();
    INSERT INTO dbo.IntervencionesMantenimiento (intervencion_id, equipo_id, tipo_mantenimiento, fecha_inicio, fecha_fin, registrado_por, motivo, clase)
    VALUES (@int, @eq1, 'MECANICO', '2025-02-14T08:00:00', '2025-02-14T11:00:00', @admin, N'Preventivo de prueba D', 'PREVENTIVO');
    INSERT INTO dbo.IntervencionPersonal (intervencion_id, personal_id, horas) SELECT @int, MIN(personal_id), 2.5 FROM dbo.Personal;
    INSERT INTO dbo.IntervencionRepuestos (intervencion_id, repuesto_id, cantidad) SELECT @int, MIN(repuesto_id), 3 FROM dbo.Repuestos;
    INSERT INTO dbo.CalendarioLineas (linea_id, desde, hasta, estado, registrado_por) VALUES (@l2, '2025-02-01', '2025-02-08', 'APAGADA_PROGRAMA', @admin);

    -- Producto, formato 60x60, lote de la linea 1 con capacidad y cierre
    INSERT INTO dbo.ProduccionProductos (nombre) VALUES (N'Producto prueba D');
    IF NOT EXISTS (SELECT 1 FROM dbo.ProduccionFormatos WHERE ancho_cm = 60 AND largo_cm = 60) INSERT INTO dbo.ProduccionFormatos (ancho_cm, largo_cm) VALUES (60, 60);
    DECLARE @prod INT = (SELECT MAX(producto_id) FROM dbo.ProduccionProductos), @form INT = (SELECT formato_id FROM dbo.ProduccionFormatos WHERE ancho_cm = 60 AND largo_cm = 60);
    INSERT INTO dbo.ProduccionLotes (numero, producto_id, formato_id, linea, inicio_prog, fin_prog, m2_programados, carga_id, creado_por, linea_id, codigo)
    VALUES (9901, @prod, @form, 1, '2025-02-10T00:00:00', '2025-02-20T00:00:00', 1000, NEWID(), @admin, @l1, 'ZZD-L1-2502-01');
    DECLARE @lote INT = (SELECT lote_id FROM dbo.ProduccionLotes WHERE codigo = 'ZZD-L1-2502-01');
    INSERT INTO dbo.CapacidadLineaFormato (linea_id, formato_id, piezas_min, vigente_desde) VALUES (@l1, @form, 10, '2025-01-01');
    INSERT INTO dbo.ProduccionLoteCierre (lote_id, version, m2_censado_primera, m2_censado_segunda, m2_censado_tercera, m2_censado_rotura,
           m2_digitado_primera, m2_digitado_segunda, m2_digitado_rotura, kwh_ceros, horas_marcha_ceros, ceros_usados, cerrado_por)
    VALUES (@lote, 1, 800, 150, NULL, 20, 800, 150, 20, 100, 20, 1, @admin);

    INSERT INTO #ctx (k, v, n) VALUES ('admin', @admin, NULL), ('cons', @cons, NULL), ('eq1', @eq1, @e1), ('t1', NULL, @t1), ('t2', NULL, @t2),
           ('nodo', NULL, @nodo), ('prod', NULL, @prod), ('form', NULL, @form), ('l1', @l1, @n1), ('l2', @l2, @n2), ('planta', @planta, NULL);
END
GO
-- Compila el mes, registra los dos archivos (linea 1 y 2) y, si se pide, sus 4 copias simuladas verificadas
CREATE OR ALTER PROCEDURE #prep_archivos @con_copias BIT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @admin UNIQUEIDENTIFIER = (SELECT v FROM #ctx WHERE k = 'admin');
    DECLARE @ln1 TINYINT = (SELECT n FROM #ctx WHERE k = 'l1'), @ln2 TINYINT = (SELECT n FROM #ctx WHERE k = 'l2');
    EXEC dbo.sp_vx_compilacion_mensual @mes = '2025-02-01', @silencioso = 1;
    DECLARE @total BIGINT = (SELECT total FROM dbo.fn_vx_detalle_filas_mes('2025-02-01'));
    DECLARE @h BINARY(32) = HASHBYTES('SHA2_256', 'archivo1'), @h2 BINARY(32) = HASHBYTES('SHA2_256', 'archivo2');
    EXEC dbo.sp_vx_archivo_mensual_registrar @actor_id = @admin, @mes = '2025-02-01', @tipo = 'DATOS_5MIN', @nombre_archivo = N'2025-02_L1.csv.gz', @huella_sha256 = @h,
         @tamano_bytes = 1000, @filas = 600, @tablas_incluidas = 'LecturasInversor5min,LecturasNodo5min', @version_formato = 'VX5-1', @linea = @ln1;
    DECLARE @f2 BIGINT = @total - 600;
    EXEC dbo.sp_vx_archivo_mensual_registrar @actor_id = @admin, @mes = '2025-02-01', @tipo = 'DATOS_5MIN', @nombre_archivo = N'2025-02_L2.csv.gz', @huella_sha256 = @h2,
         @tamano_bytes = 900, @filas = @f2, @tablas_incluidas = 'LecturasInversor5min', @version_formato = 'VX5-1', @linea = @ln2;
    IF @con_copias = 1
    BEGIN
        DECLARE @a INT, @d VARCHAR(8);
        DECLARE @c TABLE (a INT, d VARCHAR(8));
        INSERT INTO @c SELECT a.archivo_id, d.dest FROM dbo.ArchivosMensuales a CROSS JOIN (VALUES ('DRIVE'), ('CORREO_1'), ('CORREO_2'), ('USB')) d (dest) WHERE a.mes = '2025-02-01';
        WHILE EXISTS (SELECT 1 FROM @c)
        BEGIN
            SELECT TOP (1) @a = a, @d = d FROM @c;
            EXEC dbo.sp_vx_copia_archivo_registrar @actor_id = @admin, @archivo_id = @a, @destino = @d, @huella_ok = 1, @simulada = 1;
            DELETE FROM @c WHERE a = @a AND d = @d;
        END
    END
END
GO

-- ===== CASO 1: compilacion, resumenes, archivos, copias, cierre, restauracion, purga, graficas =====
DECLARE @r TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
BEGIN TRY
    BEGIN TRAN;
    EXEC #prep;
    DECLARE @admin UNIQUEIDENTIFIER = (SELECT v FROM #ctx WHERE k = 'admin'), @e1 SMALLINT = (SELECT n FROM #ctx WHERE k = 'eq1');
    DECLARE @l1 UNIQUEIDENTIFIER = (SELECT v FROM #ctx WHERE k = 'l1'), @l2 UNIQUEIDENTIFIER = (SELECT v FROM #ctx WHERE k = 'l2');
    DECLARE @c BIT, @x NVARCHAR(500), @mes DATE = '2025-02-01';
    CREATE TABLE #comp (mes DATE, resultado VARCHAR(10), filas_detalle BIGINT, filas_resumen INT, duracion_ms INT, mensaje NVARCHAR(400),
                        filas_ancha BIGINT, filas_nodo BIGINT, filas_extra BIGINT, filas_estados BIGINT, filas_mediciones BIGINT);
    INSERT INTO #comp EXEC dbo.sp_vx_compilacion_mensual @mes = '2025-02-15';
    SELECT @c = CASE WHEN resultado = 'OK' AND mes = @mes AND filas_ancha = 576 AND filas_nodo = 288 AND filas_estados = 3 AND filas_mediciones = 8
                      AND filas_detalle = 576 + 288 + 3 + 8 THEN 1 ELSE 0 END, @x = mensaje FROM #comp;
    INSERT INTO @r VALUES (N'Compila febrero 2025: filas por tabla y total de detalle', @c, @x);

    SELECT @c = CASE WHEN seg_marcha = 276 * 300 AND arranques = 1 AND kwh = 11.520 AND paros = 2 AND min_paro_planificado = 120 AND min_paro_no_planificado = 60
                      AND ordenes = 1 AND horas_hombre = 2.50 AND repuestos_cant = 3 AND puntos_anomalos = 3 AND cambios_frecuencia = 3
                      AND sesiones_huerfanas = 1 AND anomalia_max_m = 2000 AND linea_id = @l1 THEN 1 ELSE 0 END,
           @x = CONCAT(seg_marcha, N'/', arranques, N'/', kwh, N'/', paros, N'/', min_paro_planificado, N'/', min_paro_no_planificado, N'/', ordenes, N'/', horas_hombre, N'/', repuestos_cant, N'/', puntos_anomalos, N'/', cambios_frecuencia, N'/', sesiones_huerfanas)
    FROM dbo.ResumenMensualEquipo WHERE mes = @mes AND equipo_num = @e1;
    INSERT INTO @r VALUES (N'ResumenMensualEquipo del CERO 1 (marcha, kWh, paros, ordenes, anomalos, frecuencia, huerfanas, linea)', @c, @x);
    SET @c = CASE WHEN (SELECT COUNT(*) FROM dbo.ResumenMensualEquipo WHERE mes = @mes) = 2 AND (SELECT COUNT(*) FROM dbo.ResumenMensualToma WHERE mes = @mes) = 2 THEN 1 ELSE 0 END;
    INSERT INTO @r VALUES (N'Un resumen por CERO y por toma', @c, NULL);
    SET @c = CASE WHEN EXISTS (SELECT 1 FROM dbo.ResumenMensualToma WHERE mes = @mes AND fallas = 1 AND alarmas = 2 AND bus_dc_min_v = 300) THEN 1 ELSE 0 END;
    INSERT INTO @r VALUES (N'ResumenMensualToma: fallas, alarmas y bus DC minimo', @c, NULL);
    SELECT @c = CASE WHEN rssi_prom_dbm = -71 AND rssi_min_dbm = -85 AND ventanas_rssi_bajo = 20 AND seg_sin_red = 10 AND reconexiones = 1 AND reinicios = 1
                      AND modbus_errores = 3 AND ventanas_recibidas = 288 AND ventanas_esperadas = 8064 THEN 1 ELSE 0 END,
           @x = CONCAT(rssi_prom_dbm, N'/', ventanas_rssi_bajo, N'/', ventanas_esperadas) FROM dbo.ResumenMensualNodo WHERE mes = @mes;
    INSERT INTO @r VALUES (N'ResumenMensualNodo: RSSI, ventanas debiles, reinicios, recibidas y esperadas', @c, @x);
    SELECT @c = CASE WHEN min_activa = 40320 AND kwh_ceros = 11.520 AND min_paro_no_planificado = 60 AND m2_primera = 800 AND m2_segunda = 150 AND m2_tercera IS NULL
                      AND m2_rotura = 20 AND kwh_por_m2 = 0.1053 AND ceros_distintos = 1 THEN 1 ELSE 0 END,
           @x = CONCAT(min_activa, N'/', kwh_ceros, N'/', kwh_por_m2) FROM dbo.ResumenMensualLinea WHERE mes = @mes AND linea_id = @l1;
    INSERT INTO @r VALUES (N'ResumenMensualLinea 1: minutos, kWh, m2 del cierre y kWh/m2', @c, @x);
    SET @c = CASE WHEN (SELECT min_activa FROM dbo.ResumenMensualLinea WHERE mes = @mes AND linea_id = @l2) = 40320 - 7 * 1440 THEN 1 ELSE 0 END;
    INSERT INTO @r VALUES (N'Linea apagada 7 dias: minutos activa descontados', @c, NULL);
    SELECT @c = CASE WHEN promedio = 11.5 AND minimo = 10 AND maximo = 13 AND muestras = 4 THEN 1 ELSE 0 END
    FROM dbo.ResumenMedicionHora r JOIN dbo.Variables v ON v.variable_id = r.variable_id AND v.codigo = 'CORRIENTE_MOTOR'
    WHERE r.hora = '2025-02-10T08:00:00' AND r.equipo_id = (SELECT v FROM #ctx WHERE k = 'eq1');
    INSERT INTO @r VALUES (N'ResumenMedicionHora: la medicion del piloto gana a la tabla ancha', @c, NULL);
    SET @c = CASE WHEN (SELECT COUNT(DISTINCT variable_id) FROM dbo.ResumenMedicionHora WHERE hora >= @mes AND hora < '2025-03-01') >= 3
                  AND (SELECT COUNT(*) FROM dbo.ResumenMedicionHora WHERE hora >= '2025-02-10T23:00:00' AND hora < '2025-02-11') > 0 THEN 1 ELSE 0 END;
    INSERT INTO @r VALUES (N'ResumenMedicionHora desde la tabla ancha (variables del parametro GRAFICA_VARIABLES)', @c, NULL);
    SET @c = CASE WHEN EXISTS (SELECT 1 FROM dbo.CompilacionesMensuales WHERE mes = @mes AND estado = 'COMPILADO' AND parametros_hash IS NOT NULL AND ISJSON(parametros_json) = 1
                                 AND filas_ancha = 576 AND filas_nodo = 288) THEN 1 ELSE 0 END;
    INSERT INTO @r VALUES (N'Foto de parametros (json + hash) y filas por tabla', @c, NULL);
    DELETE FROM #comp;
    INSERT INTO #comp EXEC dbo.sp_vx_compilacion_mensual @mes = @mes;
    SET @c = CASE WHEN (SELECT COUNT(*) FROM dbo.ResumenMensualEquipo WHERE mes = @mes) = 2 AND (SELECT resultado FROM #comp) = 'OK' THEN 1 ELSE 0 END;
    INSERT INTO @r VALUES (N'Compilar de nuevo es idempotente', @c, NULL);

    -- Graficas
    EXEC dbo.sp_vx_grafica_guardar '2025-02-01', 1, N'<svg xmlns="http://www.w3.org/2000/svg"><text>uno</text></svg>';
    EXEC dbo.sp_vx_grafica_guardar '2025-02-01', 1, N'<svg xmlns="http://www.w3.org/2000/svg"><text>dos</text></svg>';
    EXEC dbo.sp_vx_grafica_guardar '2025-02-01', 2, N'<svg xmlns="http://www.w3.org/2000/svg"><text>linea 2</text></svg>';
    CREATE TABLE #g (mes DATE, linea INT, svg NVARCHAR(MAX), generada_utc DATETIME2(3));
    INSERT INTO #g EXEC dbo.sp_vx_grafica_obtener '2025-02-01', 1;
    SET @c = CASE WHEN (SELECT COUNT(*) FROM dbo.GraficasMensuales WHERE mes = @mes) = 2 AND (SELECT svg FROM #g) LIKE N'%dos%'
                   AND (SELECT COUNT(*) FROM dbo.GraficasMensuales WHERE mes = @mes AND svg IS NULL AND svg_comprimido IS NOT NULL) = 2 THEN 1 ELSE 0 END;
    INSERT INTO @r VALUES (N'Grafica comprimida: reemplaza la de la misma linea y se lee de nuevo', @c, NULL);
    CREATE TABLE #lst (mes DATE, estado VARCHAR(10), filas_detalle BIGINT, filas_resumen INT, compilado_utc DATETIME2(3), purgado_utc DATETIME2(3), filas_purgadas BIGINT,
                       graficas INT, lineas_con_grafica VARCHAR(40), archivado_en DATETIME2(3), filas_ancha BIGINT, filas_nodo BIGINT, archivos INT, copias_verificadas INT, copias_requeridas INT);
    INSERT INTO #lst EXEC dbo.sp_vx_compilaciones_listar;
    SET @c = CASE WHEN EXISTS (SELECT 1 FROM #lst WHERE mes = @mes AND estado = 'COMPILADO' AND graficas = 2 AND lineas_con_grafica = '1,2') THEN 1 ELSE 0 END;
    INSERT INTO @r VALUES (N'Listar compilaciones: estado, graficas y lineas', @c, NULL);

    -- Archivos y copias
    EXEC #prep_archivos 0;
    SET @c = CASE WHEN (SELECT COUNT(*) FROM dbo.ArchivosMensuales WHERE mes = @mes AND tipo = 'DATOS_5MIN') = 2 THEN 1 ELSE 0 END;
    INSERT INTO @r VALUES (N'Archivos DATOS_5MIN de las lineas 1 y 2 registrados', @c, NULL);
    DECLARE @h3 BINARY(32) = HASHBYTES('SHA2_256', 'archivo1b'), @arch1 INT = (SELECT archivo_id FROM dbo.ArchivosMensuales WHERE mes = @mes AND linea_id = @l1);
    EXEC dbo.sp_vx_copia_archivo_registrar @actor_id = @admin, @archivo_id = @arch1, @destino = 'DRIVE', @huella_ok = 1, @simulada = 1;
    DECLARE @lnd TINYINT = (SELECT n FROM #ctx WHERE k = 'l1');
    EXEC dbo.sp_vx_archivo_mensual_registrar @actor_id = @admin, @mes = @mes, @tipo = 'DATOS_5MIN', @nombre_archivo = N'2025-02_L1.csv.gz', @huella_sha256 = @h3,
         @tamano_bytes = 1100, @filas = 600, @tablas_incluidas = 'LecturasInversor5min,LecturasNodo5min', @version_formato = 'VX5-1', @linea = @lnd;
    SET @c = CASE WHEN (SELECT COUNT(*) FROM dbo.ArchivosMensuales WHERE mes = @mes) = 2 AND (SELECT tamano_bytes FROM dbo.ArchivosMensuales WHERE archivo_id = @arch1) = 1100
                   AND EXISTS (SELECT 1 FROM dbo.CopiasArchivoMensual WHERE archivo_id = @arch1 AND destino = 'DRIVE' AND huella_ok IS NULL AND verificado_en IS NULL AND nota LIKE N'%regenerado%') THEN 1 ELSE 0 END;
    INSERT INTO @r VALUES (N'Volver a registrar un archivo lo reemplaza y deja sus copias sin verificar', @c, NULL);
    EXEC dbo.sp_vx_archivo_mensual_listar @mes = @mes;   -- 2 conjuntos: aqui solo se comprueba que corre; el detalle sale de las tablas
    SET @c = CASE WHEN (SELECT COUNT(*) FROM dbo.CopiasArchivoMensual WHERE archivo_id = @arch1) = 1
                  AND (SELECT COUNT(*) FROM dbo.CopiasArchivoMensual WHERE archivo_id = @arch1 AND huella_ok = 1) = 0
                  AND (SELECT LEN(CONVERT(VARCHAR(64), huella_sha256, 2)) FROM dbo.ArchivosMensuales WHERE archivo_id = @arch1) = 64 THEN 1 ELSE 0 END;
    INSERT INTO @r VALUES (N'Listar archivos: copias registradas, verificadas y destinos faltantes', @c, NULL);
    EXEC #prep_archivos 1;
    SET @c = CASE WHEN (SELECT COUNT(*) FROM dbo.CopiasArchivoMensual k JOIN dbo.ArchivosMensuales a ON a.archivo_id = k.archivo_id WHERE a.mes = @mes AND k.huella_ok = 1 AND k.referencia = N'SIMULADA') = 8 THEN 1 ELSE 0 END;
    INSERT INTO @r VALUES (N'4 copias simuladas verificadas por archivo', @c, NULL);

    -- Restauracion: contra el detalle actual da 0; con una diferencia se detecta
    CREATE TABLE #rc (concepto VARCHAR(20), clave NVARCHAR(40), esperado DECIMAL(18, 3), obtenido DECIMAL(18, 3), diferencia DECIMAL(18, 3));
    DECLARE @dif INT;
    INSERT INTO #rc EXEC dbo.sp_vx_restauracion_comparar @mes = @mes, @diferencias = @dif OUTPUT;
    SET @c = CASE WHEN @dif = 0 AND EXISTS (SELECT 1 FROM #rc WHERE concepto = 'FILAS_DATOS' AND esperado = 875 AND obtenido = 875) THEN 1 ELSE 0 END;
    INSERT INTO @r VALUES (N'Restauracion: totales recalculados = resumenes y archivos (diferencia 0)', @c, @dif);
    UPDATE dbo.ResumenMensualToma SET seg_marcha = seg_marcha + 1 WHERE mes = @mes AND toma_num = (SELECT n FROM #ctx WHERE k = 't1');
    DELETE FROM #rc;
    INSERT INTO #rc EXEC dbo.sp_vx_restauracion_comparar @mes = @mes, @diferencias = @dif OUTPUT;
    SET @c = CASE WHEN @dif = 1 AND EXISTS (SELECT 1 FROM #rc WHERE concepto = 'SEG_MARCHA_TOMA' AND diferencia = -1) THEN 1 ELSE 0 END;
    INSERT INTO @r VALUES (N'Restauracion: una diferencia en un resumen se detecta', @c, @dif);
    UPDATE dbo.ResumenMensualToma SET seg_marcha = seg_marcha - 1 WHERE mes = @mes AND toma_num = (SELECT n FROM #ctx WHERE k = 't1');

    -- Cierre: archivar y purgar
    DECLARE @ar TABLE (mes DATE, estado VARCHAR(10), archivado_en DATETIME2(3), archivos INT, filas BIGINT);
    INSERT INTO @ar EXEC dbo.sp_vx_cierre_mes_archivar @actor_id = @admin, @mes = @mes, @restauracion_ok = 1, @nota = N'prueba';
    SET @c = CASE WHEN (SELECT estado FROM dbo.CompilacionesMensuales WHERE mes = @mes) = 'ARCHIVADO' AND (SELECT archivos FROM @ar) = 2 THEN 1 ELSE 0 END;
    INSERT INTO @r VALUES (N'Con copias verificadas y restauracion en cero el mes queda ARCHIVADO', @c, NULL);
    DELETE FROM #comp;
    INSERT INTO #comp EXEC dbo.sp_vx_compilacion_mensual @mes = @mes;
    SET @c = CASE WHEN (SELECT resultado FROM #comp) = 'OMITIDA' THEN 1 ELSE 0 END;
    INSERT INTO @r VALUES (N'Un mes ARCHIVADO no se recompila', @c, NULL);

    CREATE TABLE #pur (resultado VARCHAR(10), meses_purgados INT, filas_purgadas BIGINT, porcentaje_antes DECIMAL(5, 1), porcentaje_despues DECIMAL(5, 1), duracion_ms INT, mensaje NVARCHAR(400), meses_omitidos INT);
    INSERT INTO #pur EXEC dbo.sp_vx_purga_ejecutar @lote_filas = 1000, @forzar = 1, @mes = @mes;
    SELECT @c = CASE WHEN resultado = 'OK' AND meses_purgados = 1 AND filas_purgadas = 875 THEN 1 ELSE 0 END, @x = mensaje FROM #pur;
    INSERT INTO @r VALUES (N'Purga del mes ARCHIVADO: 875 filas de detalle', @c, @x);
    SET @c = CASE WHEN (SELECT total FROM dbo.fn_vx_detalle_filas_mes(@mes)) = 0
                   AND (SELECT COUNT(*) FROM dbo.ResumenMedicionHora WHERE hora >= @mes AND hora < '2025-03-01') = 0
                   AND (SELECT estado FROM dbo.CompilacionesMensuales WHERE mes = @mes) = 'PURGADO'
                   AND (SELECT COUNT(*) FROM dbo.ResumenMensualEquipo WHERE mes = @mes) = 2 AND (SELECT COUNT(*) FROM dbo.GraficasMensuales WHERE mes = @mes) = 2 THEN 1 ELSE 0 END;
    INSERT INTO @r VALUES (N'Tras la purga: detalle y ResumenMedicionHora en 0; resumenes y graficas se quedan', @c, NULL);
    SET @c = CASE WHEN EXISTS (SELECT 1 FROM dbo.Auditoria WHERE accion = 'PURGA_MEDICIONES' AND detalle LIKE N'Purgados 1 mes%' AND fecha > DATEADD(MINUTE, -5, SYSUTCDATETIME())) THEN 1 ELSE 0 END;
    INSERT INTO @r VALUES (N'Auditoria de la purga', @c, NULL);
    ROLLBACK;
END TRY
BEGIN CATCH
    DECLARE @em NVARCHAR(500) = CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE(), N' [', ERROR_PROCEDURE(), N' linea ', ERROR_LINE(), N']');
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO @r VALUES (N'CASO 1: error inesperado', 0, @em);
END CATCH
INSERT INTO #t SELECT nombre, ok, detalle FROM @r;
GO

-- ===== CASO 2: la purga no borra un mes sin copias =====
DECLARE @r TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
BEGIN TRY
    BEGIN TRAN;
    EXEC #prep;
    EXEC #prep_archivos 0;
    DECLARE @mes2 DATE = '2025-02-01', @c2 BIT;
    CREATE TABLE #pur2 (resultado VARCHAR(10), meses_purgados INT, filas_purgadas BIGINT, porcentaje_antes DECIMAL(5, 1), porcentaje_despues DECIMAL(5, 1), duracion_ms INT, mensaje NVARCHAR(400), meses_omitidos INT);
    INSERT INTO #pur2 EXEC dbo.sp_vx_purga_ejecutar @forzar = 1;
    SET @c2 = CASE WHEN (SELECT meses_purgados FROM #pur2) = 0 AND (SELECT total FROM dbo.fn_vx_detalle_filas_mes(@mes2)) = 875 THEN 1 ELSE 0 END;
    INSERT INTO @r VALUES (N'Un mes solo COMPILADO no se purga', @c2, NULL);
    UPDATE dbo.CompilacionesMensuales SET estado = 'ARCHIVADO', archivado_en = SYSUTCDATETIME() WHERE mes = @mes2;   -- salto del flujo: sin copias
    DELETE FROM #pur2;
    INSERT INTO #pur2 EXEC dbo.sp_vx_purga_ejecutar @forzar = 1;
    SET @c2 = CASE WHEN (SELECT meses_purgados FROM #pur2) = 0 AND (SELECT meses_omitidos FROM #pur2) = 1 AND (SELECT total FROM dbo.fn_vx_detalle_filas_mes(@mes2)) = 875
                   AND (SELECT mensaje FROM #pur2) LIKE N'%copias%' THEN 1 ELSE 0 END;
    DECLARE @mp NVARCHAR(400) = (SELECT mensaje FROM #pur2);
    INSERT INTO @r VALUES (N'Un mes ARCHIVADO sin copias verificadas no se purga (defensa)', @c2, @mp);
    ROLLBACK;
END TRY
BEGIN CATCH
    DECLARE @em2 NVARCHAR(500) = CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE(), N' [', ERROR_PROCEDURE(), N' linea ', ERROR_LINE(), N']');
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO @r VALUES (N'CASO 2: error inesperado', 0, @em2);
END CATCH
INSERT INTO #t SELECT nombre, ok, detalle FROM @r;
GO

-- ===== CASOS de error esperado (cada uno al final de su transaccion) =====
DECLARE @r TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
BEGIN TRY
    BEGIN TRAN; EXEC #prep; EXEC #prep_archivos 0;
    DECLARE @a3 UNIQUEIDENTIFIER = (SELECT v FROM #ctx WHERE k = 'admin');
    EXEC dbo.sp_vx_cierre_mes_archivar @actor_id = @a3, @mes = '2025-02-01', @restauracion_ok = 1;
    ROLLBACK; INSERT INTO @r VALUES (N'Archivar sin copias verificadas falla (50409)', 0, N'No fallo');
END TRY
BEGIN CATCH
    DECLARE @n3 INT = ERROR_NUMBER(), @m3 NVARCHAR(400) = ERROR_MESSAGE(); IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO @r VALUES (N'Archivar sin copias verificadas falla (50409)', CASE WHEN @n3 = 50409 AND @m3 LIKE N'%copias%' THEN 1 ELSE 0 END, CONCAT(@n3, N': ', @m3));
END CATCH
INSERT INTO #t SELECT nombre, ok, detalle FROM @r;
GO
DECLARE @r TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
BEGIN TRY
    BEGIN TRAN; EXEC #prep; EXEC #prep_archivos 1;
    DECLARE @a4 UNIQUEIDENTIFIER = (SELECT v FROM #ctx WHERE k = 'admin');
    EXEC dbo.sp_vx_cierre_mes_archivar @actor_id = @a4, @mes = '2025-02-01', @restauracion_ok = 0;
    ROLLBACK; INSERT INTO @r VALUES (N'Archivar sin restauracion en cero falla (50400)', 0, N'No fallo');
END TRY
BEGIN CATCH
    DECLARE @n4 INT = ERROR_NUMBER(); IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO @r VALUES (N'Archivar sin restauracion en cero falla (50400)', CASE WHEN @n4 = 50400 THEN 1 ELSE 0 END, CAST(@n4 AS NVARCHAR(20)));
END CATCH
INSERT INTO #t SELECT nombre, ok, detalle FROM @r;
GO
DECLARE @r TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
BEGIN TRY
    BEGIN TRAN; EXEC #prep; EXEC #prep_archivos 1;
    DECLARE @a5 UNIQUEIDENTIFIER = (SELECT v FROM #ctx WHERE k = 'admin'), @h5 BINARY(32) = HASHBYTES('SHA2_256', 'otro');
    EXEC dbo.sp_vx_archivo_mensual_registrar @actor_id = @a5, @mes = '2025-02-01', @tipo = 'DATOS_5MIN', @nombre_archivo = N'x.csv.gz', @huella_sha256 = @h5, @tamano_bytes = 10, @filas = 1,
         @tablas_incluidas = 'LecturasInversor5min', @version_formato = 'VX5-1', @linea = 3;
    EXEC dbo.sp_vx_cierre_mes_archivar @actor_id = @a5, @mes = '2025-02-01', @restauracion_ok = 1;
    ROLLBACK; INSERT INTO @r VALUES (N'Archivar con filas que no coinciden falla (50409)', 0, N'No fallo');
END TRY
BEGIN CATCH
    DECLARE @n5 INT = ERROR_NUMBER(), @m5 NVARCHAR(400) = ERROR_MESSAGE(); IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO @r VALUES (N'Archivar con filas que no coinciden falla (50409)', CASE WHEN @n5 = 50409 THEN 1 ELSE 0 END, CONCAT(@n5, N': ', @m5));
END CATCH
INSERT INTO #t SELECT nombre, ok, detalle FROM @r;
GO
DECLARE @r TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
BEGIN TRY
    BEGIN TRAN; EXEC #prep; EXEC dbo.sp_vx_compilacion_mensual @mes = '2025-02-01', @silencioso = 1;
    DECLARE @a6 UNIQUEIDENTIFIER = (SELECT v FROM #ctx WHERE k = 'cons'), @h6 BINARY(32) = HASHBYTES('SHA2_256', 'z');
    DECLARE @lnd TINYINT = (SELECT n FROM #ctx WHERE k = 'l1');
    EXEC dbo.sp_vx_archivo_mensual_registrar @actor_id = @a6, @mes = '2025-02-01', @tipo = 'DATOS_5MIN', @nombre_archivo = N'x', @huella_sha256 = @h6, @tamano_bytes = 10, @filas = 1,
         @tablas_incluidas = 'x', @version_formato = 'v', @linea = @lnd;
    ROLLBACK; INSERT INTO @r VALUES (N'Solo el administrador registra archivos (50403)', 0, N'No fallo');
END TRY
BEGIN CATCH
    DECLARE @n6 INT = ERROR_NUMBER(); IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO @r VALUES (N'Solo el administrador registra archivos (50403)', CASE WHEN @n6 = 50403 THEN 1 ELSE 0 END, CAST(@n6 AS NVARCHAR(20)));
END CATCH
INSERT INTO #t SELECT nombre, ok, detalle FROM @r;
GO
DECLARE @r TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
BEGIN TRY
    DECLARE @mc DATE = DATEFROMPARTS(YEAR(SYSUTCDATETIME()), MONTH(SYSUTCDATETIME()), 1);
    EXEC dbo.sp_vx_compilacion_mensual @mes = @mc;
    INSERT INTO @r VALUES (N'No compila el mes en curso (50400)', 0, N'No fallo');
END TRY
BEGIN CATCH
    DECLARE @n7 INT = ERROR_NUMBER(); IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO @r VALUES (N'No compila el mes en curso (50400)', CASE WHEN @n7 = 50400 THEN 1 ELSE 0 END, CAST(@n7 AS NVARCHAR(20)));
END CATCH
INSERT INTO #t SELECT nombre, ok, detalle FROM @r;
GO
DECLARE @r TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
BEGIN TRY
    BEGIN TRAN; EXEC #prep; EXEC #prep_archivos 0;
    DECLARE @a8 UNIQUEIDENTIFIER = (SELECT v FROM #ctx WHERE k = 'admin'), @id8 INT = (SELECT MIN(archivo_id) FROM dbo.ArchivosMensuales WHERE mes = '2025-02-01');
    EXEC dbo.sp_vx_copia_archivo_registrar @actor_id = @a8, @archivo_id = @id8, @destino = 'DISCO';
    ROLLBACK; INSERT INTO @r VALUES (N'Destino de copia invalido falla (50400)', 0, N'No fallo');
END TRY
BEGIN CATCH
    DECLARE @n8 INT = ERROR_NUMBER(); IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO @r VALUES (N'Destino de copia invalido falla (50400)', CASE WHEN @n8 = 50400 THEN 1 ELSE 0 END, CAST(@n8 AS NVARCHAR(20)));
END CATCH
INSERT INTO #t SELECT nombre, ok, detalle FROM @r;
GO
DECLARE @r TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
BEGIN TRY
    BEGIN TRAN; EXEC #prep; EXEC dbo.sp_vx_compilacion_mensual @mes = '2025-02-01', @silencioso = 1;
    UPDATE dbo.CompilacionesMensuales SET estado = 'PURGADO', purgado_utc = SYSUTCDATETIME() WHERE mes = '2025-02-01';
    EXEC dbo.sp_vx_grafica_guardar '2025-02-01', 1, N'<svg/>';
    ROLLBACK; INSERT INTO @r VALUES (N'Grafica de un mes PURGADO falla (50409)', 0, N'No fallo');
END TRY
BEGIN CATCH
    DECLARE @n9 INT = ERROR_NUMBER(); IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO @r VALUES (N'Grafica de un mes PURGADO falla (50409)', CASE WHEN @n9 = 50409 THEN 1 ELSE 0 END, CAST(@n9 AS NVARCHAR(20)));
END CATCH
INSERT INTO #t SELECT nombre, ok, detalle FROM @r;
GO
DECLARE @r TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
BEGIN TRY
    EXEC dbo.sp_vx_grafica_guardar '2020-01-01', 1, N'<svg/>';
    INSERT INTO @r VALUES (N'Grafica de un mes sin compilar falla (50404)', 0, N'No fallo');
END TRY
BEGIN CATCH
    DECLARE @n9b INT = ERROR_NUMBER(); IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO @r VALUES (N'Grafica de un mes sin compilar falla (50404)', CASE WHEN @n9b = 50404 THEN 1 ELSE 0 END, CAST(@n9b AS NVARCHAR(20)));
END CATCH
INSERT INTO #t SELECT nombre, ok, detalle FROM @r;
GO
DECLARE @r TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
BEGIN TRY
    BEGIN TRAN; EXEC #prep; EXEC dbo.sp_vx_compilacion_mensual @mes = '2025-02-01', @silencioso = 1;
    EXEC dbo.sp_vx_compilacion_datos '2025-02-01', 1;
    INSERT INTO @r VALUES (N'compilacion_datos de la linea 1 (4 conjuntos) sin error', 1, NULL);
    EXEC dbo.sp_vx_compilacion_datos '2025-02-01', 99;
    ROLLBACK; INSERT INTO @r VALUES (N'compilacion_datos de una linea que no existe falla (50400)', 0, N'No fallo');
END TRY
BEGIN CATCH
    DECLARE @n10 INT = ERROR_NUMBER(); IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO @r VALUES (N'compilacion_datos de una linea que no existe falla (50400)', CASE WHEN @n10 = 50400 THEN 1 ELSE 0 END, CAST(@n10 AS NVARCHAR(20)));
END CATCH
INSERT INTO #t SELECT nombre, ok, detalle FROM @r;
GO

-- ===== CASO 11: espacio y umbral =====
DECLARE @r TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
BEGIN TRY
    BEGIN TRAN; EXEC #prep;
    DECLARE @adm UNIQUEIDENTIFIER = (SELECT v FROM #ctx WHERE k = 'admin'), @c11 BIT, @x11 NVARCHAR(500), @um INT, @pct DECIMAL(5, 1);
    CREATE TABLE #esp (datos_usados_mb DECIMAL(14,1), datos_archivo_mb DECIMAL(14,1), log_usados_mb DECIMAL(14,1), log_archivo_mb DECIMAL(14,1), disco_total_mb DECIMAL(14,1), disco_libre_mb DECIMAL(14,1),
                       reserva_mb DECIMAL(14,1), capacidad_mb DECIMAL(14,1), porcentaje DECIMAL(5,1), limite VARCHAR(12), umbral_pct INT, ultima_compilacion DATE, ultima_purga_utc DATETIME2(3),
                       meta_pct INT, meses_con_detalle INT);
    INSERT INTO #esp EXEC dbo.sp_vx_espacio_obtener;
    SELECT @c11 = CASE WHEN COUNT(*) = 1 AND MAX(porcentaje) BETWEEN 0 AND 999.9 AND MAX(capacidad_mb) <= 10240 AND MAX(limite) IN ('DISCO', 'LIMITE_10GB') AND MAX(datos_usados_mb) > 0
                         AND MAX(umbral_pct) = 80 AND MAX(meta_pct) = 50 THEN 1 ELSE 0 END,
           @x11 = CONCAT(MAX(porcentaje), N' % de ', MAX(capacidad_mb), N' MB, umbral ', MAX(umbral_pct), N', meta ', MAX(meta_pct)) FROM #esp;
    INSERT INTO @r VALUES (N'Espacio: 10 GB, porcentaje, umbral 80 y meta 50', @c11, @x11);
    EXEC dbo.sp_vx_retencion_umbral_guardar 70, @adm, N'Prueba: umbral de 70 por ciento';
    EXEC dbo.sp_vx_espacio_obtener @porcentaje_out = @pct OUTPUT, @umbral_out = @um OUTPUT, @silencioso = 1;
    SET @c11 = CASE WHEN @um = 70 AND (SELECT COUNT(*) FROM dbo.ParametrosHistorial WHERE clave = 'retencion_umbral_pct' AND ambito = 'GLOBAL' AND vigente_hasta IS NULL) = 1
                    AND (SELECT COUNT(*) FROM dbo.ParametrosHistorial WHERE clave = 'retencion_umbral_pct' AND ambito = 'GLOBAL') = 2 THEN 1 ELSE 0 END;
    INSERT INTO @r VALUES (N'Umbral 70 guardado: lo lee fn_vx_parametro y queda el historial de vigencias', @c11, NULL);
    EXEC dbo.sp_vx_retencion_umbral_guardar NULL, @adm, N'Prueba: volver a nunca despues';
    EXEC dbo.sp_vx_espacio_obtener @porcentaje_out = @pct OUTPUT, @umbral_out = @um OUTPUT, @silencioso = 1;
    INSERT INTO @r VALUES (N'Umbral nunca (NULL)', CASE WHEN @um IS NULL THEN 1 ELSE 0 END, NULL);
    ROLLBACK;
END TRY
BEGIN CATCH
    DECLARE @em11 NVARCHAR(500) = CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE(), N' [', ERROR_PROCEDURE(), N' linea ', ERROR_LINE(), N']');
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO @r VALUES (N'CASO 11: error inesperado', 0, @em11);
END CATCH
INSERT INTO #t SELECT nombre, ok, detalle FROM @r;
GO
DECLARE @r TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
BEGIN TRY
    BEGIN TRAN; EXEC #prep; DECLARE @a12 UNIQUEIDENTIFIER = (SELECT v FROM #ctx WHERE k = 'admin');
    EXEC dbo.sp_vx_retencion_umbral_guardar 40, @a12, N'Prueba de umbral fuera de rango';
    ROLLBACK; INSERT INTO @r VALUES (N'Umbral 40 fuera de rango (50400)', 0, N'No fallo');
END TRY
BEGIN CATCH
    DECLARE @n12 INT = ERROR_NUMBER(); IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO @r VALUES (N'Umbral 40 fuera de rango (50400)', CASE WHEN @n12 = 50400 THEN 1 ELSE 0 END, CAST(@n12 AS NVARCHAR(20)));
END CATCH
INSERT INTO #t SELECT nombre, ok, detalle FROM @r;
GO
DECLARE @r TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
BEGIN TRY
    BEGIN TRAN; EXEC #prep; DECLARE @a13 UNIQUEIDENTIFIER = (SELECT v FROM #ctx WHERE k = 'cons');
    EXEC dbo.sp_vx_retencion_umbral_guardar 80, @a13, N'Prueba sin permiso de administrador';
    ROLLBACK; INSERT INTO @r VALUES (N'Solo el administrador cambia el umbral (50403)', 0, N'No fallo');
END TRY
BEGIN CATCH
    DECLARE @n13 INT = ERROR_NUMBER(); IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO @r VALUES (N'Solo el administrador cambia el umbral (50403)', CASE WHEN @n13 = 50403 THEN 1 ELSE 0 END, CAST(@n13 AS NVARCHAR(20)));
END CATCH
INSERT INTO #t SELECT nombre, ok, detalle FROM @r;
GO

-- ===== CASO 14: medidor y lectura =====
DECLARE @r TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
BEGIN TRY
    BEGIN TRAN; EXEC #prep;
    DECLARE @a14 UNIQUEIDENTIFIER = (SELECT v FROM #ctx WHERE k = 'admin'), @c14 BIT, @mid INT;
    CREATE TABLE #med (medidor_id INT, planta_id UNIQUEIDENTIFIER, codigo VARCHAR(20), alcance VARCHAR(6), linea_id UNIQUEIDENTIFIER, area_id UNIQUEIDENTIFIER, activo BIT);
    DECLARE @lnd TINYINT = (SELECT n FROM #ctx WHERE k = 'l1');
    INSERT INTO #med EXEC dbo.sp_vx_medidor_guardar @actor_id = @a14, @codigo = 'zzd-m1', @alcance = 'LINEA', @linea = @lnd, @motivo = N'Medidor de prueba de la linea 1';
    SELECT @mid = medidor_id, @c14 = CASE WHEN codigo = 'ZZD-M1' AND alcance = 'LINEA' AND linea_id = (SELECT v FROM #ctx WHERE k = 'l1') THEN 1 ELSE 0 END FROM #med;
    INSERT INTO @r VALUES (N'Medidor de linea creado (linea por numero, codigo en mayusculas)', @c14, NULL);
    CREATE TABLE #lec (medidor_id INT, periodo_desde DATE, periodo_hasta DATE, kwh DECIMAL(12,1), fuente VARCHAR(10), reemplazada BIT);
    INSERT INTO #lec EXEC dbo.sp_vx_medidor_lectura_registrar @actor_id = @a14, @medidor_id = @mid, @periodo_desde = '2025-02-01', @periodo_hasta = '2025-03-01', @kwh = 1000, @fuente = 'MINADO', @motivo = N'Lectura simulada de prueba';
    DELETE FROM #lec;
    INSERT INTO #lec EXEC dbo.sp_vx_medidor_lectura_registrar @actor_id = @a14, @medidor_id = @mid, @periodo_desde = '2025-02-01', @periodo_hasta = '2025-03-01', @kwh = 1200.5, @fuente = 'FACTURA', @motivo = N'La factura reemplaza la lectura';
    SET @c14 = CASE WHEN (SELECT reemplazada FROM #lec) = 1 AND (SELECT COUNT(*) FROM dbo.LecturasMedidorEnergia WHERE medidor_id = @mid) = 1
                    AND (SELECT kwh FROM dbo.LecturasMedidorEnergia WHERE medidor_id = @mid) = 1200.5 AND EXISTS (SELECT 1 FROM dbo.Auditoria WHERE accion = 'MEDIDOR_LECTURA_REGISTRAR' AND valor_anterior LIKE N'%MINADO%') THEN 1 ELSE 0 END;
    INSERT INTO @r VALUES (N'Lectura del medidor: la factura reemplaza la MINADO y la auditoria guarda el antes', @c14, NULL);
    EXEC dbo.sp_vx_compilacion_mensual @mes = '2025-02-01', @silencioso = 1;
    SET @c14 = CASE WHEN (SELECT kwh_medidor FROM dbo.ResumenMensualLinea WHERE mes = '2025-02-01' AND linea_id = (SELECT v FROM #ctx WHERE k = 'l1')) = 1200.5 THEN 1 ELSE 0 END;
    INSERT INTO @r VALUES (N'La compilacion toma los kWh del medidor de la linea', @c14, NULL);
    EXEC dbo.sp_vx_medidor_lectura_registrar @actor_id = @a14, @medidor_id = @mid, @periodo_desde = '2025-02-15', @periodo_hasta = '2025-03-15', @kwh = 10, @fuente = 'CONTADOR', @motivo = N'Periodo que se traslapa';
    ROLLBACK; INSERT INTO @r VALUES (N'Lectura con periodo traslapado falla (50409)', 0, N'No fallo');
END TRY
BEGIN CATCH
    DECLARE @n14 INT = ERROR_NUMBER(), @m14 NVARCHAR(500) = CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE(), N' [', ERROR_PROCEDURE(), N' linea ', ERROR_LINE(), N']'); IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO @r VALUES (N'Lectura con periodo traslapado falla (50409)', CASE WHEN @n14 = 50409 THEN 1 ELSE 0 END, @m14);
END CATCH
INSERT INTO #t SELECT nombre, ok, detalle FROM @r;
GO
DECLARE @r TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
BEGIN TRY
    BEGIN TRAN; EXEC #prep; DECLARE @a15 UNIQUEIDENTIFIER = (SELECT v FROM #ctx WHERE k = 'admin');
    EXEC dbo.sp_vx_medidor_guardar @actor_id = @a15, @codigo = 'ZZD-M2', @alcance = 'LINEA', @motivo = N'Medidor de linea sin indicar la linea';
    ROLLBACK; INSERT INTO @r VALUES (N'Medidor de linea sin linea falla (50400)', 0, N'No fallo');
END TRY
BEGIN CATCH
    DECLARE @n15 INT = ERROR_NUMBER(); IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO @r VALUES (N'Medidor de linea sin linea falla (50400)', CASE WHEN @n15 = 50400 THEN 1 ELSE 0 END, CAST(@n15 AS NVARCHAR(20)));
END CATCH
INSERT INTO #t SELECT nombre, ok, detalle FROM @r;
GO

-- ===== CASO 16: tarifa, precios, costos, vistas =====
DECLARE @r TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
BEGIN TRY
    BEGIN TRAN; EXEC #prep;
    DECLARE @a16 UNIQUEIDENTIFIER = (SELECT v FROM #ctx WHERE k = 'admin'), @c16 BIT, @pl UNIQUEIDENTIFIER = (SELECT v FROM #ctx WHERE k = 'planta');
    DECLARE @prod INT = (SELECT n FROM #ctx WHERE k = 'prod'), @form INT = (SELECT n FROM #ctx WHERE k = 'form');
    EXEC dbo.sp_vx_tarifa_energia_guardar @actor_id = @a16, @desde = '2026-09-01', @cop_kwh = 700, @fuente = N'Factura de prueba', @es_estimado = 0, @motivo = N'Nueva tarifa desde septiembre';
    SET @c16 = CASE WHEN (SELECT COUNT(*) FROM dbo.TarifasEnergia WHERE planta_id = @pl) = 2 AND (SELECT COUNT(*) FROM dbo.TarifasEnergia WHERE planta_id = @pl AND hasta IS NULL) = 1
                     AND (SELECT hasta FROM dbo.TarifasEnergia WHERE planta_id = @pl AND cop_kwh = 650) = '2026-08-31' AND (SELECT cop_kwh FROM dbo.TarifasEnergia WHERE planta_id = @pl AND hasta IS NULL) = 700 THEN 1 ELSE 0 END;
    INSERT INTO @r VALUES (N'Tarifa nueva: cierra la anterior el dia previo y no se borra nada (2 filas)', @c16, NULL);
    DECLARE @sem TABLE (sembrados INT);
    INSERT INTO @sem EXEC dbo.sp_vx_precios_producto_sembrar @actor_id = @a16, @desde = '2025-01-01', @motivo = N'Siembra de precios del minado de prueba';
    SET @c16 = CASE WHEN (SELECT sembrados FROM @sem) >= 3 AND (SELECT cop_m2 FROM dbo.PreciosProducto p JOIN dbo.CatalogosValores c ON c.valor_id = p.calidad_valor_id WHERE p.producto_id = @prod AND p.formato_id = @form AND c.codigo = 'PRIMERA') = 48000
                     AND (SELECT cop_m2 FROM dbo.PreciosProducto p JOIN dbo.CatalogosValores c ON c.valor_id = p.calidad_valor_id WHERE p.producto_id = @prod AND p.formato_id = @form AND c.codigo = 'SEGUNDA') = 45600
                     AND (SELECT cop_m2 FROM dbo.PreciosProducto p JOIN dbo.CatalogosValores c ON c.valor_id = p.calidad_valor_id WHERE p.producto_id = @prod AND p.formato_id = @form AND c.codigo = 'TERCERA') = 0 THEN 1 ELSE 0 END;
    INSERT INTO @r VALUES (N'Siembra de precios: PRIMERA 48.000, SEGUNDA -5 %, TERCERA 0 (pendiente)', @c16, NULL);
    DELETE FROM @sem;
    INSERT INTO @sem EXEC dbo.sp_vx_precios_producto_sembrar @actor_id = @a16, @motivo = N'Siembra repetida (idempotente)';
    SET @c16 = CASE WHEN (SELECT COUNT(*) FROM dbo.PreciosProducto WHERE producto_id = @prod AND formato_id = @form) = 3 AND (SELECT sembrados FROM @sem) = 0 THEN 1 ELSE 0 END;
    INSERT INTO @r VALUES (N'La siembra repetida no duplica precios', @c16, NULL);
    -- vista de costo de oportunidad con el precio sembrado (antes de subirlo)
    SELECT @c16 = CASE WHEN COUNT(*) = 1 AND MAX(minutos) = 60 AND MAX(m2_perdidos) = 60 * 10 * 0.36 AND MAX(cop) = 60 * 10 * 0.36 * 48000 THEN 1 ELSE 0 END
    FROM dbo.vw_CostoOportunidad WHERE producto_id = @prod;
    INSERT INTO @r VALUES (N'vw_CostoOportunidad: 60 min x 10 piezas/min x 0,36 m2 x 48.000 COP', @c16, NULL);
    SELECT @c16 = CASE WHEN COUNT(*) = 1 AND MAX(kwh) = 100 AND MAX(m2_total) = 950 AND MAX(kwh_por_m2) = 0.1053 THEN 1 ELSE 0 END FROM dbo.vw_EnergiaProductoLinea WHERE producto_id = @prod;
    INSERT INTO @r VALUES (N'vw_EnergiaProductoLinea: kWh, m2 y kWh/m2 del lote', @c16, NULL);
    EXEC dbo.sp_vx_precio_producto_guardar @actor_id = @a16, @producto_id = @prod, @formato_id = @form, @calidad = 'PRIMERA', @desde = '2025-03-01', @cop_m2 = 50000, @fuente = N'Lista nueva', @es_estimado = 0, @motivo = N'Aumento de precio de prueba';
    SET @c16 = CASE WHEN (SELECT COUNT(*) FROM dbo.PreciosProducto p JOIN dbo.CatalogosValores c ON c.valor_id = p.calidad_valor_id WHERE p.producto_id = @prod AND c.codigo = 'PRIMERA') = 2
                     AND (SELECT hasta FROM dbo.PreciosProducto p JOIN dbo.CatalogosValores c ON c.valor_id = p.calidad_valor_id WHERE p.producto_id = @prod AND c.codigo = 'PRIMERA' AND p.cop_m2 = 48000) = '2025-02-28' THEN 1 ELSE 0 END;
    INSERT INTO @r VALUES (N'Precio nuevo con vigencia: el anterior queda cerrado el 28/02 (sin borrar)', @c16, NULL);
    EXEC dbo.sp_vx_costo_unitario_guardar @actor_id = @a16, @concepto = 'HORA_TECNICO', @desde = '2025-01-01', @fuente = N'Rango dado por el usuario', @valor_min_cop = 15000, @valor_max_cop = 18000, @motivo = N'Rango de hora de tecnico';
    DECLARE @rep INT = (SELECT MIN(repuesto_id) FROM dbo.Repuestos);
    EXEC dbo.sp_vx_precio_repuesto_guardar @actor_id = @a16, @repuesto_id = @rep, @desde = '2025-01-01', @cop_unidad = 25000, @fuente = N'Cotizacion de prueba', @motivo = N'Precio de repuesto de prueba';
    SET @c16 = CASE WHEN (SELECT COUNT(*) FROM dbo.CostosUnitarios) >= 1 AND (SELECT COUNT(*) FROM dbo.PreciosRepuesto) >= 1 THEN 1 ELSE 0 END;
    INSERT INTO @r VALUES (N'Costo unitario (rango) y precio de repuesto guardados', @c16, NULL);
    EXEC dbo.sp_vx_costos_listar @usuario_id = @a16, @mes = '2025-02-01';   -- 5 conjuntos: el admin tiene VER_COSTOS y no falla
    INSERT INTO @r VALUES (N'Costos listados para quien tiene VER_COSTOS (admin): 5 conjuntos', 1, NULL);
    EXEC dbo.sp_vx_precio_producto_guardar @actor_id = @a16, @producto_id = @prod, @formato_id = @form, @calidad = 'PRIMERA', @desde = '2025-02-15', @cop_m2 = 1, @fuente = N'x', @motivo = N'Vigencia que se traslapa con la anterior';
    ROLLBACK; INSERT INTO @r VALUES (N'Precio con vigencia traslapada falla (50409)', 0, N'No fallo');
END TRY
BEGIN CATCH
    DECLARE @n16 INT = ERROR_NUMBER(), @m16 NVARCHAR(500) = CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE(), N' [', ERROR_PROCEDURE(), N' linea ', ERROR_LINE(), N']'); IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO @r VALUES (N'Precio con vigencia traslapada falla (50409)', CASE WHEN @n16 = 50409 THEN 1 ELSE 0 END, @m16);
END CATCH
INSERT INTO #t SELECT nombre, ok, detalle FROM @r;
GO
DECLARE @r TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
BEGIN TRY
    BEGIN TRAN; EXEC #prep; DECLARE @c17 UNIQUEIDENTIFIER = (SELECT v FROM #ctx WHERE k = 'cons');
    EXEC dbo.sp_vx_costos_listar @usuario_id = @c17;
    ROLLBACK; INSERT INTO @r VALUES (N'Sin VER_COSTOS no se listan los costos (50403)', 0, N'No fallo');
END TRY
BEGIN CATCH
    DECLARE @n17 INT = ERROR_NUMBER(); IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO @r VALUES (N'Sin VER_COSTOS no se listan los costos (50403)', CASE WHEN @n17 = 50403 THEN 1 ELSE 0 END, CAST(@n17 AS NVARCHAR(20)));
END CATCH
INSERT INTO #t SELECT nombre, ok, detalle FROM @r;
GO
DECLARE @r TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
BEGIN TRY
    BEGIN TRAN; EXEC #prep; DECLARE @a18 UNIQUEIDENTIFIER = (SELECT v FROM #ctx WHERE k = 'admin');
    EXEC dbo.sp_vx_tarifa_energia_guardar @actor_id = @a18, @desde = '2026-07-01', @cop_kwh = 600, @fuente = N'x', @motivo = N'Tarifa que choca con la vigente';
    ROLLBACK; INSERT INTO @r VALUES (N'Tarifa con la misma fecha de inicio que la vigente falla (50409)', 0, N'No fallo');
END TRY
BEGIN CATCH
    DECLARE @n18 INT = ERROR_NUMBER(); IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO @r VALUES (N'Tarifa con la misma fecha de inicio que la vigente falla (50409)', CASE WHEN @n18 = 50409 THEN 1 ELSE 0 END, CAST(@n18 AS NVARCHAR(20)));
END CATCH
INSERT INTO #t SELECT nombre, ok, detalle FROM @r;
GO

-- ===== CASO 19: permisos por pestana =====
DECLARE @r TABLE (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
BEGIN TRY
    BEGIN TRAN; EXEC #prep;
    DECLARE @a19 UNIQUEIDENTIFIER = (SELECT v FROM #ctx WHERE k = 'admin'), @u19 UNIQUEIDENTIFIER = (SELECT v FROM #ctx WHERE k = 'cons'), @c19 BIT;
    EXEC dbo.sp_vx_permisos_pestana_guardar @actor_id = @a19, @usuario_objetivo_id = @u19, @motivo = N'Matriz de prueba del consulta',
         @matriz_json = N'[{"pestana":"DASHBOARD","nivel":"VER"},{"pestana":"ENERGIA","nivel":"EDITAR"},{"pestana":"RED","nivel":"NO"}]';
    EXEC dbo.sp_vx_permisos_pestana_guardar @actor_id = @a19, @usuario_objetivo_id = @u19, @motivo = N'Cambia energia a solo ver', @pestana = 'ENERGIA', @nivel = 'VER';
    SET @c19 = CASE WHEN (SELECT COUNT(*) FROM dbo.PermisosPestana WHERE usuario_id = @u19) = 3 AND (SELECT nivel FROM dbo.PermisosPestana WHERE usuario_id = @u19 AND pestana = 'ENERGIA') = 'VER'
                    AND EXISTS (SELECT 1 FROM dbo.Auditoria WHERE accion = 'PERMISOS_PESTANA_GUARDAR' AND valor_anterior LIKE N'%EDITAR%') THEN 1 ELSE 0 END;
    INSERT INTO @r VALUES (N'Matriz por pestana: crea, cambia solo lo distinto y audita el antes', @c19, NULL);
    CREATE TABLE #pl (usuario_id UNIQUEIDENTIFIER, username VARCHAR(50), es_admin BIT, pestana VARCHAR(30), nivel VARCHAR(6), orden SMALLINT);
    INSERT INTO #pl EXEC dbo.sp_vx_permisos_pestana_listar @usuario_objetivo_id = @u19;
    SET @c19 = CASE WHEN (SELECT COUNT(*) FROM #pl) = 10 AND (SELECT COUNT(*) FROM #pl WHERE nivel IS NOT NULL) = 3 THEN 1 ELSE 0 END;
    INSERT INTO @r VALUES (N'Listar la matriz: 10 pestanas del catalogo, 3 con nivel', @c19, NULL);
    EXEC dbo.sp_vx_permisos_pestana_guardar @actor_id = @a19, @usuario_objetivo_id = @a19, @motivo = N'El administrador no depende de la matriz', @pestana = 'RED', @nivel = 'NO';
    ROLLBACK; INSERT INTO @r VALUES (N'La matriz no se aplica al administrador (50400)', 0, N'No fallo');
END TRY
BEGIN CATCH
    DECLARE @n19 INT = ERROR_NUMBER(), @m19 NVARCHAR(500) = CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE(), N' [', ERROR_PROCEDURE(), N' linea ', ERROR_LINE(), N']'); IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO @r VALUES (N'La matriz no se aplica al administrador (50400)', CASE WHEN @n19 = 50400 THEN 1 ELSE 0 END, @m19);
END CATCH
INSERT INTO #t SELECT nombre, ok, detalle FROM @r;
GO

-- Resultado
SELECT CASE WHEN ok = 1 THEN 'OK   ' ELSE 'FALLA' END AS resultado, nombre, detalle FROM #t ORDER BY (SELECT 1);
DECLARE @malas INT = (SELECT COUNT(*) FROM #t WHERE ok = 0);
DECLARE @msg NVARCHAR(200) = CONCAT(N'S2_D: ', (SELECT COUNT(*) FROM #t) - @malas, N' OK, ', @malas, N' FALLO de ', (SELECT COUNT(*) FROM #t), N' pruebas.');
PRINT @msg;
IF @malas > 0 THROW 51000, N'Fallo alguna prueba de S2_D.', 1;
GO
