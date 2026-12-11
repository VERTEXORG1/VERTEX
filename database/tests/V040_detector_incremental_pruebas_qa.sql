SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- V040_detector_incremental_pruebas_qa.sql
-- Pruebas QA (independientes, escritas desde el contrato) del detector incremental sp_vx_cambios_estado_detectar (V040).
-- Solo VERTEX_PRUEBA. Todo dentro de BEGIN TRAN ... ROLLBACK (no deja nada, tampoco la marca de agua).
-- Datos SINTETICOS de los CEROS 153-159 (sin lecturas reales) en 10-12/01/2027, posteriores a todo dato real (ultima real: 21/07/2026).
-- Imprime OK/FALLO por prueba; termina con error 51000 si alguna falla. Requiere V040 aplicada.
-- Escenarios (cada relevo en su propia toma, para no mezclarlos): toma 22 = 153 -> 154; toma 28 = 157 -> 158; toma 26 = 155 -> 156;
--   toma 27 = 159 (solo avanza el "ahora"). Inversores: toma 22=166, 26=170, 27=171, 28=172.
-- ============================================================
SET NOCOUNT ON;
GO
IF DB_NAME() <> 'VERTEX_PRUEBA'
    RAISERROR (N'Estas pruebas solo se ejecutan en VERTEX_PRUEBA.', 20, 1) WITH LOG;
GO
DECLARE @r TABLE (id INT IDENTITY(1, 1), n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @msg NVARCHAR(400), @n1 INT, @n2 INT, @ok BIT;
DECLARE @m1 DATETIME2(3), @m2 DATETIME2(3), @ahora DATETIME2(3);
DECLARE @e153 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 153);
DECLARE @e154 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 154);
DECLARE @e155 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 155);
DECLARE @e157 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 157);
-- Los siete CEROS sinteticos (para contar solo lo nuestro, sin tocar lo que el detector haga con datos reales)
DECLARE @propios TABLE (equipo_id UNIQUEIDENTIFIER PRIMARY KEY);
INSERT @propios SELECT equipo_id FROM dbo.Equipos WHERE equipo_num BETWEEN 153 AND 159;
BEGIN TRY
    BEGIN TRANSACTION;
    UPDATE dbo.ConfiguracionSistema SET valor = N'1' WHERE clave = 'MODO_DEMO_SIN_SELLO';
    -- Estado conocido: sin marca, margen de 60 min (la migracion V040 lo crea; aqui se fija por si acaso)
    DELETE FROM dbo.ConfiguracionSistema WHERE clave = 'DETECTOR_RELEVOS_HASTA';
    IF EXISTS (SELECT 1 FROM dbo.ConfiguracionSistema WHERE clave = 'DETECTOR_RELEVOS_MARGEN_MIN')
        UPDATE dbo.ConfiguracionSistema SET valor = N'60' WHERE clave = 'DETECTOR_RELEVOS_MARGEN_MIN';
    ELSE
        INSERT dbo.ConfiguracionSistema (clave, valor) VALUES ('DETECTOR_RELEVOS_MARGEN_MIN', N'60');
    INSERT @r (n, ok, d) VALUES (N'Datos limpios: no hay lecturas ni avisos sinteticos previos (>= 2027) y existen los 7 CEROS',
        CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.LecturasInversor5min WHERE instante >= '2027-01-01')
              AND NOT EXISTS (SELECT 1 FROM dbo.CambiosEstado WHERE detectado_en >= '2027-01-01')
              AND (SELECT COUNT(*) FROM @propios) = 7 THEN 1 ELSE 0 END, NULL);

    -- ================= Fase 1 (10/01/2027): A = CERO 153 lee en la toma 22, 08:00-08:20 =================
    ;WITH n AS (SELECT TOP (5) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
    INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min,
                                     calidad, origen, corr_prom_ca, temp_motor_prom_dc)
    SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-10T08:00:00'), 22, 166, 153, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;

    -- ---- 1) Primera corrida sin marca: crea la marca = ahora ----
    EXEC dbo.sp_vx_cambios_estado_detectar;
    SET @m1 = (SELECT TRY_CONVERT(DATETIME2(3), valor, 126) FROM dbo.ConfiguracionSistema WHERE clave = 'DETECTOR_RELEVOS_HASTA');
    SET @ahora = (SELECT MAX(instante) FROM dbo.LecturasInversor5min);
    INSERT @r (n, ok, d) VALUES (N'1) Primera corrida sin marca: la crea y vale el «ahora» (ultima lectura, 10/01 08:20)',
        CASE WHEN @m1 IS NOT NULL AND @m1 = @ahora AND @ahora = '2027-01-10T08:20:00' THEN 1 ELSE 0 END,
        CONCAT(N'marca=', CONVERT(VARCHAR(30), @m1, 126), N' ahora=', CONVERT(VARCHAR(30), @ahora, 126)));

    -- ---- 2) Segunda corrida sin lecturas nuevas: nada nuevo, marca igual ----
    SELECT @n1 = COUNT(*) FROM dbo.CambiosEstado WHERE tipo = 'REEMPLAZADO' AND equipo_id IN (SELECT equipo_id FROM @propios);
    EXEC dbo.sp_vx_cambios_estado_detectar;
    SELECT @n2 = COUNT(*) FROM dbo.CambiosEstado WHERE tipo = 'REEMPLAZADO' AND equipo_id IN (SELECT equipo_id FROM @propios);
    SET @m2 = (SELECT TRY_CONVERT(DATETIME2(3), valor, 126) FROM dbo.ConfiguracionSistema WHERE clave = 'DETECTOR_RELEVOS_HASTA');
    INSERT @r (n, ok, d) VALUES (N'2) Segunda corrida sin lecturas nuevas: 0 REEMPLAZADO nuevos y marca igual',
        CASE WHEN @n1 = 0 AND @n2 = @n1 AND @m2 = @m1 THEN 1 ELSE 0 END,
        CONCAT(N'reemplazos antes=', @n1, N' despues=', @n2, N'; marca ', CONVERT(VARCHAR(30), @m1, 126), N' -> ', CONVERT(VARCHAR(30), @m2, 126)));

    -- ---- 3) Relevo nuevo justo despues de la marca: B = CERO 154 aparece en la toma 22 a las 08:25 (lee hasta 08:30) ----
    INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min,
                                     calidad, origen, corr_prom_ca, temp_motor_prom_dc)
    VALUES ('2027-01-10T08:25:00', 22, 166, 154, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400),
           ('2027-01-10T08:30:00', 22, 166, 154, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400);
    EXEC dbo.sp_vx_cambios_estado_detectar;
    INSERT @r (n, ok, d) VALUES (N'3) Relevo nuevo tras la marca: 153 REEMPLAZADO, detectado_en = primera lectura de 154 (08:25), CERRADO, motivo RETIRADO, una sola fila',
        CASE WHEN (SELECT COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id = @e153 AND tipo = 'REEMPLAZADO') = 1
              AND EXISTS (SELECT 1 FROM dbo.CambiosEstado WHERE equipo_id = @e153 AND tipo = 'REEMPLAZADO' AND detectado_en = '2027-01-10T08:25:00'
                          AND estado = 'CERRADO' AND motivo = 'RETIRADO') THEN 1 ELSE 0 END,
        (SELECT TOP 1 CONCAT(N'detectado_en=', CONVERT(VARCHAR(30), detectado_en, 126), N' estado=', estado, N' motivo=', motivo) FROM dbo.CambiosEstado WHERE equipo_id = @e153 AND tipo = 'REEMPLAZADO'));
    SET @m2 = (SELECT TRY_CONVERT(DATETIME2(3), valor, 126) FROM dbo.ConfiguracionSistema WHERE clave = 'DETECTOR_RELEVOS_HASTA');
    INSERT @r (n, ok, d) VALUES (N'3b) La marca avanza al nuevo «ahora» (08:30)', CASE WHEN @m2 = '2027-01-10T08:30:00' THEN 1 ELSE 0 END, CONVERT(VARCHAR(30), @m2, 126));

    -- ---- 4) Incremental vs completo: @completo = 1 no agrega nada que el incremental debio ver (dentro de la ventana) ----
    SELECT @n1 = COUNT(*) FROM dbo.CambiosEstado WHERE tipo = 'REEMPLAZADO' AND equipo_id IN (SELECT equipo_id FROM @propios);
    EXEC dbo.sp_vx_cambios_estado_detectar @completo = 1;
    SELECT @n2 = COUNT(*) FROM dbo.CambiosEstado WHERE tipo = 'REEMPLAZADO' AND equipo_id IN (SELECT equipo_id FROM @propios);
    INSERT @r (n, ok, d) VALUES (N'4) Tras las corridas incrementales, @completo = 1 no agrega REEMPLAZADOS (y no duplica el de 153)',
        CASE WHEN @n1 = 1 AND @n2 = @n1 THEN 1 ELSE 0 END, CONCAT(N'antes=', @n1, N' despues=', @n2));

    -- ================= Fase 2 (11/01/2027): sube el «ahora» a 10:00 con un CERO aparte (159, toma 27) =================
    -- C = 155 en toma 26 (08:00-09:00, sera el A del caso 6); A5 = 157 en toma 28 (08:00-08:20, A del caso 5); relleno 159 en toma 27 (08:00-10:00)
    ;WITH n AS (SELECT TOP (25) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
    INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min,
                                     calidad, origen, corr_prom_ca, temp_motor_prom_dc)
    SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-11T08:00:00'), v.toma, v.inv, v.eq, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400
    FROM n JOIN (VALUES (26, 170, 155, 12), (28, 172, 157, 4), (27, 171, 159, 24)) v(toma, inv, eq, maxi) ON n.i <= v.maxi;
    EXEC dbo.sp_vx_cambios_estado_detectar;
    SET @m1 = (SELECT TRY_CONVERT(DATETIME2(3), valor, 126) FROM dbo.ConfiguracionSistema WHERE clave = 'DETECTOR_RELEVOS_HASTA');
    SELECT @n1 = COUNT(*) FROM dbo.CambiosEstado WHERE tipo = 'REEMPLAZADO' AND equipo_id IN (SELECT equipo_id FROM @propios);
    INSERT @r (n, ok, d) VALUES (N'Preparacion fase 2: marca = 11/01 10:00 y sin relevos nuevos (nadie ha entrado en las tomas 26 y 28)',
        CASE WHEN @m1 = '2027-01-11T10:00:00' AND @n1 = 1 THEN 1 ELSE 0 END, CONCAT(N'marca=', CONVERT(VARCHAR(30), @m1, 126), N' reemplazos propios=', @n1));

    -- ---- 5) Lectura tardia FUERA de (marca - margen = 09:00): 158 aparece en toma 28 a las 08:30, tras llegar el «ahora» 10:00 ----
    INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min,
                                     calidad, origen, corr_prom_ca, temp_motor_prom_dc)
    VALUES ('2027-01-11T08:30:00', 28, 172, 158, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400);
    EXEC dbo.sp_vx_cambios_estado_detectar;
    INSERT @r (n, ok, d) VALUES (N'5a) Lectura tardia fuera del margen: el incremental NO la detecta (157 sin REEMPLAZADO)',
        CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.CambiosEstado WHERE equipo_id = @e157 AND tipo = 'REEMPLAZADO') THEN 1 ELSE 0 END, NULL);
    EXEC dbo.sp_vx_cambios_estado_detectar @completo = 1;
    INSERT @r (n, ok, d) VALUES (N'5b) Esa misma lectura SI se detecta con @completo = 1 (157 REEMPLAZADO, detectado_en 08:30, RETIRADO)',
        CASE WHEN (SELECT COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id = @e157 AND tipo = 'REEMPLAZADO') = 1
              AND EXISTS (SELECT 1 FROM dbo.CambiosEstado WHERE equipo_id = @e157 AND tipo = 'REEMPLAZADO' AND detectado_en = '2027-01-11T08:30:00'
                          AND estado = 'CERRADO' AND motivo = 'RETIRADO') THEN 1 ELSE 0 END, NULL);

    -- ---- 6) Lectura tardia DENTRO del margen (09:30 > 09:00): 156 aparece en toma 26 tras la ultima lectura de 155 (09:00) ----
    SET @m1 = (SELECT TRY_CONVERT(DATETIME2(3), valor, 126) FROM dbo.ConfiguracionSistema WHERE clave = 'DETECTOR_RELEVOS_HASTA');
    INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min,
                                     calidad, origen, corr_prom_ca, temp_motor_prom_dc)
    VALUES ('2027-01-11T09:30:00', 26, 170, 156, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400);
    EXEC dbo.sp_vx_cambios_estado_detectar;
    INSERT @r (n, ok, d) VALUES (N'6) Lectura tardia dentro del margen: el incremental la detecta (155 REEMPLAZADO, detectado_en 09:30, RETIRADO)',
        CASE WHEN (SELECT COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id = @e155 AND tipo = 'REEMPLAZADO') = 1
              AND EXISTS (SELECT 1 FROM dbo.CambiosEstado WHERE equipo_id = @e155 AND tipo = 'REEMPLAZADO' AND detectado_en = '2027-01-11T09:30:00'
                          AND estado = 'CERRADO' AND motivo = 'RETIRADO') THEN 1 ELSE 0 END, NULL);

    -- ---- 7) @hasta anterior a la marca: la marca no retrocede ----
    SET @m1 = (SELECT TRY_CONVERT(DATETIME2(3), valor, 126) FROM dbo.ConfiguracionSistema WHERE clave = 'DETECTOR_RELEVOS_HASTA');
    SELECT @n1 = COUNT(*) FROM dbo.CambiosEstado WHERE tipo = 'REEMPLAZADO' AND equipo_id IN (SELECT equipo_id FROM @propios);
    EXEC dbo.sp_vx_cambios_estado_detectar @hasta = '2027-01-10T12:00:00';
    SET @m2 = (SELECT TRY_CONVERT(DATETIME2(3), valor, 126) FROM dbo.ConfiguracionSistema WHERE clave = 'DETECTOR_RELEVOS_HASTA');
    SELECT @n2 = COUNT(*) FROM dbo.CambiosEstado WHERE tipo = 'REEMPLAZADO' AND equipo_id IN (SELECT equipo_id FROM @propios);
    INSERT @r (n, ok, d) VALUES (N'7) @hasta anterior a la marca: la marca no baja (sigue en 11/01 10:00) y no se pierden ni duplican relevos',
        CASE WHEN @m1 = '2027-01-11T10:00:00' AND @m2 = @m1 AND @n2 = @n1 THEN 1 ELSE 0 END,
        CONCAT(N'marca ', CONVERT(VARCHAR(30), @m1, 126), N' -> ', CONVERT(VARCHAR(30), @m2, 126), N'; reemplazos ', @n1, N' -> ', @n2));

    -- ================= Fase 3 (12/01/2027) =================
    -- ---- 8) A (153) vuelve a leerse en la toma 22 tras B (154): su ultima lectura ya no es la anterior a B ----
    INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min,
                                     calidad, origen, corr_prom_ca, temp_motor_prom_dc)
    VALUES ('2027-01-12T08:00:00', 22, 166, 153, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400),
           ('2027-01-12T08:05:00', 22, 166, 153, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400);
    EXEC dbo.sp_vx_cambios_estado_detectar;
    EXEC dbo.sp_vx_cambios_estado_detectar @completo = 1;
    INSERT @r (n, ok, d) VALUES (N'8a) A (153) vuelve a leerse tras B: sin REEMPLAZADO nuevo para 153 (incremental y completo): sigue la unica fila de 10/01 08:25',
        CASE WHEN (SELECT COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id = @e153 AND tipo = 'REEMPLAZADO') = 1
              AND EXISTS (SELECT 1 FROM dbo.CambiosEstado WHERE equipo_id = @e153 AND tipo = 'REEMPLAZADO' AND detectado_en = '2027-01-10T08:25:00') THEN 1 ELSE 0 END,
        CONCAT(N'filas 153=', (SELECT COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id = @e153 AND tipo = 'REEMPLAZADO')));
    -- Consecuencia simetrica de la misma regla (supuesto): ahora B (154) es la sonda reemplazada por 153 (primera lectura 12/01 08:00)
    INSERT @r (n, ok, d) VALUES (N'8b) (supuesto, regla simetrica) 154 queda REEMPLAZADO por 153 con detectado_en = 12/01 08:00, una sola fila',
        CASE WHEN (SELECT COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id = @e154 AND tipo = 'REEMPLAZADO') = 1
              AND EXISTS (SELECT 1 FROM dbo.CambiosEstado WHERE equipo_id = @e154 AND tipo = 'REEMPLAZADO' AND detectado_en = '2027-01-12T08:00:00') THEN 1 ELSE 0 END, NULL);

    -- ---- 9) Llamada sin parametros funciona; modo demo sigue en 1 ----
    SET @ok = 1;
    BEGIN TRY
        EXEC dbo.sp_vx_cambios_estado_detectar;
    END TRY
    BEGIN CATCH
        SET @ok = 0;
        SET @msg = CONCAT(N'ERROR ', ERROR_NUMBER(), N': ', ERROR_MESSAGE());
    END CATCH;
    INSERT @r (n, ok, d) VALUES (N'9a) Llamada sin parametros funciona (sin error)', @ok, @msg);
    INSERT @r (n, ok, d) VALUES (N'9b) MODO_DEMO_SIN_SELLO sigue en 1',
        CASE WHEN (SELECT valor FROM dbo.ConfiguracionSistema WHERE clave = 'MODO_DEMO_SIN_SELLO') = N'1' THEN 1 ELSE 0 END, NULL);
END TRY
BEGIN CATCH
    SET @msg = CONCAT(N'ERROR ', ERROR_NUMBER(), N' en linea ', ERROR_LINE(), N': ', ERROR_MESSAGE());
    INSERT @r (n, ok, d) VALUES (N'Las pruebas corren sin error', 0, @msg);
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

INSERT @r (n, ok, d) SELECT CASE WHEN COUNT(*) = 0 THEN N'V040 QA: todas las pruebas OK' ELSE CONCAT(N'V040 QA: FALLO en ', COUNT(*), N' prueba(s)') END,
                            CASE WHEN COUNT(*) = 0 THEN 1 ELSE 0 END, NULL FROM @r WHERE ok = 0;
SELECT CASE WHEN ok = 1 THEN 'OK   ' ELSE 'FALLO' END AS resultado, n AS prueba, d AS detalle FROM @r ORDER BY id;
IF EXISTS (SELECT 1 FROM @r WHERE ok = 0) THROW 51000, N'V040 QA: hay pruebas en FALLO.', 1;
PRINT 'V040 QA: todas las pruebas OK.';
GO
