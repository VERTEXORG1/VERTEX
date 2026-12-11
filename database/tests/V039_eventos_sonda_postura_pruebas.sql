SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- V039_eventos_sonda_postura_pruebas.sql
-- Pruebas de V039: EVENTO por temperatura de la sonda y por postura (ciclo en EVENTO como indicador, el CERO sigue con lecturas), ubicacion con movimiento
-- manual, conexion y relevos por sonda (sin listado). Solo VERTEX_PRUEBA. Todo dentro de BEGIN TRAN ... ROLLBACK (no deja nada).
-- Usa lecturas SINTETICAS de los CEROS 153-159 (sin datos reales) en 22-25/07/2026, justo despues de la ultima lectura real (21/07 13:00): evita rangos largos.
-- Imprime OK/FALLO por prueba; termina con error 51000 si alguna falla. Requiere V039 y sus procedimientos instalados.
-- ============================================================
SET NOCOUNT ON;
GO
IF DB_NAME() <> 'VERTEX_PRUEBA'
    RAISERROR (N'Estas pruebas solo se ejecutan en VERTEX_PRUEBA.', 20, 1) WITH LOG;
GO
DECLARE @r TABLE (id INT IDENTITY(1, 1), n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @msg NVARCHAR(400), @n1 INT, @n2 INT, @x NVARCHAR(100);
DECLARE @e153 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 153);
DECLARE @e154 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 154);
DECLARE @e155 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 155);
DECLARE @e156 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 156);
DECLARE @e157 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 157);
DECLARE @e159 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 159);
DECLARE @toma22 UNIQUEIDENTIFIER = (SELECT toma_id FROM dbo.Tomas WHERE toma_num = 22);
BEGIN TRY
    BEGIN TRANSACTION;
    UPDATE dbo.ConfiguracionSistema SET valor = N'1' WHERE clave = 'MODO_DEMO_SIN_SELLO';

    -- ---------------- Datos sinteticos (se deshacen con el ROLLBACK) ----------------
    -- 20 lecturas de 5 min por CERO (08:00-09:35), encendido (1 A, bajo el umbral de corriente); la lista «marcas» son los indices con temperatura de 70 C
    -- (umbral TEMPERATURA_MOT = 65 C); los demas 40 C. «sin temp» = la sonda no manda temperatura.
    DECLARE @cfg TABLE (eq SMALLINT, toma SMALLINT, inv SMALLINT, dia DATETIME2(0), marcas VARCHAR(60), con_temp BIT);
    INSERT @cfg VALUES
        (153, 22, 166, '2026-07-22T08:00:00', '3,6,9,12,15,18', 1),   -- A: 6 de 20 con temperatura alta, SALTEADAS (30 % al final; pasa de 30 % en el registro 12)
        (154, 22, 166, '2026-07-23T08:00:00', '5,9,13,17', 1),        -- B: 4 de 20 (20 %): no llega al porcentaje
        (155, 22, 166, '2026-07-24T08:00:00', '', 1),                 -- C: temperatura normal; la postura ACOSTADO marca
        (159, 26, 170, '2026-07-24T08:00:00', '', 1),                 -- D: temperatura normal; solo INCLINADO (no marca)
        (156, 27, 171, '2026-07-25T08:00:00', '', 1),                 -- relevos: CERO que sigue leyendo
        (157, 26, 170, '2026-07-25T08:00:00', '', 0),                 -- relevos: el inversor lee pero la sonda no manda temperatura
        (158, 22, 166, '2026-07-25T08:00:00', '', 1);                 -- relevos: otra sonda aparece leyendo en la toma 22
    ;WITH n AS (SELECT TOP (20) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
    INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min,
                                     calidad, origen, corr_prom_ca, temp_motor_prom_dc)
    SELECT DATEADD(MINUTE, 5 * n.i, c.dia), c.toma, c.inv, c.eq, 300, 0, 1, 0, 0, 0, 0, 1, 100,
           CASE WHEN c.con_temp = 0 THEN NULL
                WHEN CHARINDEX(',' + CAST(n.i AS VARCHAR(3)) + ',', ',' + c.marcas + ',') > 0 THEN 700 ELSE 400 END
    FROM @cfg c CROSS JOIN n;
    INSERT @r (n, ok, d) VALUES (N'Datos sinteticos: 7 CEROS x 20 lecturas', CASE WHEN (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE instante >= '2026-07-22') = 140 THEN 1 ELSE 0 END, NULL);
    -- Postura: C ACOSTADO 08:10-08:50 (registros 2 a 9); D solo INCLINADO en la misma franja
    INSERT dbo.EventosPostura (equipo_id, inicio, fin, postura, angulo_max_gr) VALUES
        (@e155, '2026-07-24T08:10:00', '2026-07-24T08:50:00', 'ACOSTADO', 80),
        (@e159, '2026-07-24T08:10:00', '2026-07-24T08:50:00', 'INCLINADO', 40);
    -- El listado (siembra) deja de decidir: se cierra todo punto vigente; todo lo siguiente debe salir igual por sonda
    UPDATE dbo.TomaInversorHistorial SET hasta = desde WHERE hasta IS NULL;

    -- ---------------- 1) EVENTO por temperatura de la sonda y por postura ----------------
    EXEC dbo.sp_vx_estados_recalcular @equipo_id = @e153, @completo = 1;
    EXEC dbo.sp_vx_estados_recalcular @equipo_id = @e154, @completo = 1;
    EXEC dbo.sp_vx_estados_recalcular @equipo_id = @e155, @completo = 1;
    EXEC dbo.sp_vx_estados_recalcular @equipo_id = @e159, @completo = 1;
    INSERT @r (n, ok, d) VALUES (N'PORCENTAJE_EVENTO sigue en 30 (parametro, indicador)',
        CASE WHEN (SELECT valor FROM dbo.ConfiguracionCalculo WHERE clave = 'PORCENTAJE_EVENTO') = N'30' THEN 1 ELSE 0 END, NULL);
    INSERT @r (n, ok, d) VALUES (N'Temperatura de la sonda: 6 de 20 registros salteados superan el porcentaje: el ciclo queda en EVENTO',
        CASE WHEN EXISTS (SELECT 1 FROM dbo.EstadoCiclos WHERE equipo_id = @e153 AND evento_desde IS NOT NULL)
              AND EXISTS (SELECT 1 FROM dbo.EstadoTramos WHERE equipo_id = @e153 AND segmento = 'EVENTO') THEN 1 ELSE 0 END, NULL);
    SELECT @n1 = COUNT(*) FROM dbo.EstadoRegistros WHERE equipo_id = @e153;
    SELECT @n2 = COUNT(*) FROM dbo.EstadoRegistros r WHERE r.equipo_id = @e153
        AND r.event_time > (SELECT MIN(evento_desde) FROM dbo.EstadoCiclos WHERE equipo_id = @e153);
    INSERT @r (n, ok, d) VALUES (N'El CERO en EVENTO sigue con lecturas: ninguna se descarta ni se bloquea (20 registros, varios despues del evento)',
        CASE WHEN @n1 = 20 AND @n2 > 0 THEN 1 ELSE 0 END, CONCAT(@n1, N' registros, ', @n2, N' despues del evento'));
    INSERT @r (n, ok, d) VALUES (N'Temperatura: 4 de 20 (menos del porcentaje) NO deja el ciclo en EVENTO',
        CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.EstadoCiclos WHERE equipo_id = @e154 AND evento_desde IS NOT NULL)
              AND NOT EXISTS (SELECT 1 FROM dbo.EstadoTramos WHERE equipo_id = @e154 AND segmento = 'EVENTO')
              AND EXISTS (SELECT 1 FROM dbo.EstadoTramos WHERE equipo_id = @e154 AND segmento = 'ENCENDIDO') THEN 1 ELSE 0 END, NULL);
    INSERT @r (n, ok, d) VALUES (N'Postura ACOSTADO de la baliza marca EVENTO (temperatura normal)',
        CASE WHEN EXISTS (SELECT 1 FROM dbo.EstadoCiclos WHERE equipo_id = @e155 AND evento_desde IS NOT NULL) THEN 1 ELSE 0 END, NULL);
    INSERT @r (n, ok, d) VALUES (N'Postura INCLINADO sola no marca EVENTO',
        CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.EstadoCiclos WHERE equipo_id = @e159 AND evento_desde IS NOT NULL) THEN 1 ELSE 0 END, NULL);
    INSERT @r (n, ok, d) VALUES (N'Estatica: el algoritmo de estados es v3 y estados_recalcular/resumen_estados leen EventosPostura',
        CASE WHEN (SELECT COUNT(*) FROM sys.sql_modules m WHERE m.object_id IN (OBJECT_ID('dbo.sp_vx_estados_recalcular'), OBJECT_ID('dbo.sp_vx_resumen_estados'))
                   AND m.definition LIKE N'%dbo.EventosPostura%') = 2
              AND OBJECT_DEFINITION(OBJECT_ID('dbo.fn_vx_estados_parametros')) LIKE N'%''v3''%' THEN 1 ELSE 0 END, NULL);

    -- ---------------- 2) Ubicacion por la senal mas reciente: sonda, baliza y movimiento manual ----------------
    -- A (153) leyo en la toma 22 hasta las 09:35 del 22/07. Se cierra cualquier ubicacion abierta de A y se registran una baliza (09:36) y un movimiento manual (09:40).
    UPDATE dbo.UbicacionesActivo SET hasta = desde WHERE tipo_activo = 'EQUIPO' AND activo_id = CAST(@e153 AS VARCHAR(40)) AND hasta IS NULL;
    INSERT dbo.UbicacionesActivo (tipo_activo, activo_id, lugar_id, nota, desde, hasta, confianza_pct, fuente)
    VALUES ('EQUIPO', CAST(@e153 AS VARCHAR(40)), 4, N'prueba V039 baliza', '2026-07-22T09:36:00', '2026-07-22T09:39:00', 80, 'BALIZA');
    INSERT dbo.UbicacionesActivo (tipo_activo, activo_id, lugar_id, nota, desde, hasta, confianza_pct, fuente)
    VALUES ('EQUIPO', CAST(@e153 AS VARCHAR(40)), 5, N'prueba V039 manual', '2026-07-22T09:40:00', NULL, 100, 'MANUAL');
    INSERT @r (n, ok, d)
    SELECT N'09:35 (antes de baliza y manual): CONECTADO en la caja de la toma 22 (por sonda, con el listado cerrado)',
           CASE WHEN u.ubicado_por = 'CONECTADO' AND u.conectado = 1 AND u.caja_id = (SELECT caja_id FROM dbo.Tomas WHERE toma_num = 22) THEN 1 ELSE 0 END, u.ubicado_por
    FROM dbo.fn_vx_ubicacion_cero_en('2026-07-22T09:35:00') u WHERE u.equipo_id = @e153;
    INSERT @r (n, ok, d)
    SELECT N'09:38: la baliza (posterior a la ultima lectura) manda: BALIZA en BANCO_1, desconectado',
           CASE WHEN u.ubicado_por = 'BALIZA' AND u.conectado = 0 AND u.lugar_codigo = 'BANCO_1' THEN 1 ELSE 0 END, CONCAT(u.ubicado_por, N' ', u.lugar_codigo)
    FROM dbo.fn_vx_ubicacion_cero_en('2026-07-22T09:38:00') u WHERE u.equipo_id = @e153;
    INSERT @r (n, ok, d)
    SELECT N'09:50: la ubicacion manual posterior gana a la baliza y a la lectura: MANUAL en BANCO_2, desconectado',
           CASE WHEN u.ubicado_por = 'MANUAL' AND u.conectado = 0 AND u.lugar_codigo = 'BANCO_2' AND u.ultima_senal_manual = '2026-07-22T09:40:00' THEN 1 ELSE 0 END,
           CONCAT(u.ubicado_por, N' ', u.lugar_codigo)
    FROM dbo.fn_vx_ubicacion_cero_en('2026-07-22T09:50:00') u WHERE u.equipo_id = @e153;
    INSERT @r (n, ok, d)
    SELECT N'09:50: un CERO ubicado a mano (desconectado) no sale en la conexion de nodos',
           CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.fn_vx_conexion_en('2026-07-22T09:50:00') c WHERE c.equipo_id = @e153) THEN 1 ELSE 0 END, NULL;
    -- Vuelve a leerse la sonda (09:55): la lectura es la senal mas reciente
    INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
    VALUES ('2026-07-22T09:55:00', 22, 166, 153, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400);
    INSERT @r (n, ok, d)
    SELECT N'10:00: una lectura posterior al movimiento manual vuelve a CONECTADO en la caja de la toma 22',
           CASE WHEN u.ubicado_por = 'CONECTADO' AND u.conectado = 1 AND u.caja_id = (SELECT caja_id FROM dbo.Tomas WHERE toma_num = 22) AND u.lugar_id IS NULL THEN 1 ELSE 0 END, u.ubicado_por
    FROM dbo.fn_vx_ubicacion_cero_en('2026-07-22T10:00:00') u WHERE u.equipo_id = @e153;
    INSERT @r (n, ok, d)
    SELECT N'10:00: la conexion por sonda ubica a A en la toma 22 y su caja, sin el listado (cerrado en la prueba)',
           CASE WHEN c.toma_num = 22 AND c.toma_id = @toma22 AND c.caja_id = (SELECT caja_id FROM dbo.Tomas WHERE toma_num = 22) AND c.conectado_desde = '2026-07-22T08:00:00' THEN 1 ELSE 0 END,
           CONCAT(N'toma ', c.toma_num, N' desde ', CONVERT(VARCHAR(19), c.conectado_desde, 120))
    FROM dbo.fn_vx_conexion_en('2026-07-22T10:00:00') c WHERE c.equipo_id = @e153;
    INSERT @r (n, ok, d) VALUES (N'Una fila por equipo en la conexion (sin duplicados)',
        CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.fn_vx_conexion_en('2026-07-25T09:35:00') GROUP BY equipo_id HAVING COUNT(*) > 1) THEN 1 ELSE 0 END, NULL);
    INSERT @r (n, ok, d) VALUES (N'Estatica: ubicacion y detector de cambios no deciden por el listado (FROM/JOIN TomaInversorHistorial como fuente de CERO)',
        CASE WHEN NOT EXISTS (SELECT 1 FROM sys.sql_modules m WHERE m.object_id IN (OBJECT_ID('dbo.fn_vx_ubicacion_cero_en'), OBJECT_ID('dbo.sp_vx_cambios_estado_detectar'))
                              AND m.definition LIKE N'%FROM dbo.TomaInversorHistorial%') THEN 1 ELSE 0 END, NULL);

    -- ---------------- 3) Relevos por sonda (al final: revisa hasta «ahora» = ultima lectura sintetica, 25/07 09:35) ----------------
    EXEC dbo.sp_vx_cambios_estado_detectar;
    INSERT @r (n, ok, d) VALUES (N'Relevo por sonda: A (153) queda REEMPLAZADO por la sonda que aparece despues en su toma (CERO-002), con la toma donde se leyo',
        CASE WHEN EXISTS (SELECT 1 FROM dbo.CambiosEstado WHERE equipo_id = @e153 AND tipo = 'REEMPLAZADO' AND toma_id = @toma22
                          AND detectado_en = '2026-07-23T08:00:00' AND detalle LIKE N'%CERO-002%') THEN 1 ELSE 0 END, NULL);
    INSERT @r (n, ok, d) VALUES (N'Inversor lee y la sonda no manda temperatura: aviso SONDA abierto (157)',
        CASE WHEN EXISTS (SELECT 1 FROM dbo.CambiosEstado WHERE equipo_id = @e157 AND tipo = 'SONDA' AND estado <> 'CERRADO') THEN 1 ELSE 0 END, NULL);
    INSERT @r (n, ok, d) VALUES (N'CERO que sigue leyendo con temperatura (156): sin aviso de sin datos ni de sonda',
        CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.CambiosEstado WHERE equipo_id = @e156 AND tipo IN ('SIN_DATOS', 'SONDA') AND estado <> 'CERRADO') THEN 1 ELSE 0 END, NULL);
    INSERT @r (n, ok, d) VALUES (N'Modo demo sigue en 1 (nada bloquea el minado)',
        CASE WHEN dbo.fn_vx_modo_demo() = 1 THEN 1 ELSE 0 END, NULL);
END TRY
BEGIN CATCH
    SET @msg = CONCAT(N'ERROR ', ERROR_NUMBER(), N' en linea ', ERROR_LINE(), N': ', ERROR_MESSAGE());
    INSERT @r (n, ok, d) VALUES (N'Las pruebas corren sin error', 0, @msg);
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

SELECT CASE WHEN ok = 1 THEN 'OK   ' ELSE 'FALLO' END AS resultado, n AS prueba, d AS detalle FROM @r ORDER BY id;
IF EXISTS (SELECT 1 FROM @r WHERE ok = 0) THROW 51000, N'V039: hay pruebas en FALLO.', 1;
PRINT 'V039: todas las pruebas OK.';
GO
