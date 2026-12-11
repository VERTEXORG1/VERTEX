SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- V040_detector_incremental_pruebas.sql
-- Pruebas de V040: detector de relevos incremental (marca de agua). Solo VERTEX_PRUEBA. Todo dentro de BEGIN TRAN ... ROLLBACK (no deja nada).
-- Usa lecturas SINTETICAS de los CEROS 153, 154, 156 y 158 (22/07/2026 y una pareja "tardia" del 21/07 14:00), despues de la ultima lectura real (21/07 13:00).
-- Imprime OK/FALLO por prueba; termina con error 51000 si alguna falla. Requiere V040 y el procedimiento instalado.
-- ============================================================
SET NOCOUNT ON;
GO
IF DB_NAME() <> 'VERTEX_PRUEBA'
    RAISERROR (N'Estas pruebas solo se ejecutan en VERTEX_PRUEBA.', 20, 1) WITH LOG;
GO
DECLARE @r TABLE (id INT IDENTITY(1, 1), n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @msg NVARCHAR(400), @c1 INT, @c2 INT, @m1 NVARCHAR(40), @m2 NVARCHAR(40);
DECLARE @e153 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 153);
DECLARE @e154 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 154);
DECLARE @e156 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 156);
DECLARE @e158 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 158);
BEGIN TRY
    BEGIN TRANSACTION;
    UPDATE dbo.ConfiguracionSistema SET valor = N'1' WHERE clave = 'MODO_DEMO_SIN_SELLO';
    INSERT @r (n, ok, d) VALUES (N'Existe el margen DETECTOR_RELEVOS_MARGEN_MIN (V040)',
        CASE WHEN EXISTS (SELECT 1 FROM dbo.ConfiguracionSistema WHERE clave = 'DETECTOR_RELEVOS_MARGEN_MIN') THEN 1 ELSE 0 END, NULL);
    DELETE FROM dbo.ConfiguracionSistema WHERE clave = 'DETECTOR_RELEVOS_HASTA';   -- sin marca: la primera corrida recorre todo
    UPDATE dbo.TomaInversorHistorial SET hasta = desde WHERE hasta IS NULL;        -- el listado no decide (V039)

    -- ---------------- Fase 1: el CERO 153 lee en la toma 22 (22/07 08:00-09:35) ----------------
    ;WITH n AS (SELECT TOP (20) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
    INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min,
                                     calidad, origen, corr_prom_ca, temp_motor_prom_dc)
    SELECT DATEADD(MINUTE, 5 * n.i, CAST('2026-07-22T08:00:00' AS DATETIME2(0))), 22, 166, 153, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;

    EXEC dbo.sp_vx_cambios_estado_detectar;   -- 1.a corrida: sin marca = total
    SET @m1 = (SELECT valor FROM dbo.ConfiguracionSistema WHERE clave = 'DETECTOR_RELEVOS_HASTA');
    INSERT @r (n, ok, d) VALUES (N'(d) La primera corrida crea la marca = ultima lectura (22/07 09:35)',
        CASE WHEN TRY_CONVERT(DATETIME2(3), @m1, 126) = '2026-07-22T09:35:00' THEN 1 ELSE 0 END, @m1);
    INSERT @r (n, ok, d) VALUES (N'153 aun sin relevo (nadie mas lee en su toma)',
        CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.CambiosEstado WHERE equipo_id = @e153 AND tipo = 'REEMPLAZADO') THEN 1 ELSE 0 END, NULL);

    -- ---------------- Fase 2: la sonda 154 aparece en la toma 22 justo DESPUES de la marca (09:40) ----------------
    ;WITH n AS (SELECT TOP (20) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
    INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min,
                                     calidad, origen, corr_prom_ca, temp_motor_prom_dc)
    SELECT DATEADD(MINUTE, 5 * n.i, CAST('2026-07-22T09:40:00' AS DATETIME2(0))), 22, 166, 154, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;
    EXEC dbo.sp_vx_cambios_estado_detectar;   -- incremental
    INSERT @r (n, ok, d) VALUES (N'(c) Relevo justo despues de la marca: 153 queda REEMPLAZADO a las 09:40 por CERO-002 (154)',
        CASE WHEN EXISTS (SELECT 1 FROM dbo.CambiosEstado WHERE equipo_id = @e153 AND tipo = 'REEMPLAZADO' AND detectado_en = '2026-07-22T09:40:00') THEN 1 ELSE 0 END, NULL);
    SET @m2 = (SELECT valor FROM dbo.ConfiguracionSistema WHERE clave = 'DETECTOR_RELEVOS_HASTA');
    INSERT @r (n, ok, d) VALUES (N'(d) La marca avanza a la ultima lectura (22/07 11:15)',
        CASE WHEN TRY_CONVERT(DATETIME2(3), @m2, 126) = '2026-07-22T11:15:00' AND TRY_CONVERT(DATETIME2(3), @m2, 126) > TRY_CONVERT(DATETIME2(3), @m1, 126) THEN 1 ELSE 0 END, @m2);

    -- ---------------- (b) segunda corrida sin lecturas nuevas: no inserta nada ----------------
    SET @c1 = (SELECT COUNT(*) FROM dbo.CambiosEstado);
    EXEC dbo.sp_vx_cambios_estado_detectar;
    SET @c2 = (SELECT COUNT(*) FROM dbo.CambiosEstado);
    INSERT @r (n, ok, d) VALUES (N'(b) Segunda corrida sin lecturas nuevas: no inserta ningun aviso ni relevo',
        CASE WHEN @c1 = @c2 THEN 1 ELSE 0 END, CONCAT(@c1, N' -> ', @c2));
    INSERT @r (n, ok, d) VALUES (N'(d) Sin lecturas nuevas la marca no cambia ni retrocede',
        CASE WHEN (SELECT valor FROM dbo.ConfiguracionSistema WHERE clave = 'DETECTOR_RELEVOS_HASTA') = @m2 THEN 1 ELSE 0 END, NULL);

    -- ---------------- (a) el recorrido total no agrega nada que el incremental no haya visto ----------------
    EXEC dbo.sp_vx_cambios_estado_detectar @completo = 1;
    SET @c2 = (SELECT COUNT(*) FROM dbo.CambiosEstado);
    INSERT @r (n, ok, d) VALUES (N'(a) @completo = 1 sobre los mismos datos da el mismo resultado (no agrega ni duplica)',
        CASE WHEN @c1 = @c2 THEN 1 ELSE 0 END, CONCAT(@c1, N' -> ', @c2));
    INSERT @r (n, ok, d) VALUES (N'(a) Un solo REEMPLAZADO para 153 (sin duplicados)',
        CASE WHEN (SELECT COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id = @e153 AND tipo = 'REEMPLAZADO') = 1 THEN 1 ELSE 0 END, NULL);

    -- ---------------- (e) lecturas antiguas (anteriores a marca - margen) no se vuelven a procesar; @completo las recupera ----------------
    -- Pareja "tardia": 156 lee en la toma 27 el 21/07 14:00-14:25 y 158 aparece alli a las 14:40 (muy antes de 11:15 - 60 min del 22/07).
    ;WITH n AS (SELECT TOP (6) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
    INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min,
                                     calidad, origen, corr_prom_ca, temp_motor_prom_dc)
    SELECT DATEADD(MINUTE, 5 * n.i, CAST('2026-07-21T14:00:00' AS DATETIME2(0))), 27, 171, 156, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;
    ;WITH n AS (SELECT TOP (4) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
    INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min,
                                     calidad, origen, corr_prom_ca, temp_motor_prom_dc)
    SELECT DATEADD(MINUTE, 5 * n.i, CAST('2026-07-21T14:40:00' AS DATETIME2(0))), 27, 171, 158, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;
    EXEC dbo.sp_vx_cambios_estado_detectar;   -- incremental: no mira lo anterior a la ventana
    INSERT @r (n, ok, d) VALUES (N'(e) Lectura antigua (anterior a marca - margen) no se vuelve a procesar en la corrida incremental: 156 sin REEMPLAZADO',
        CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.CambiosEstado WHERE equipo_id = @e156 AND tipo = 'REEMPLAZADO') THEN 1 ELSE 0 END, NULL);
    INSERT @r (n, ok, d) VALUES (N'(e) La marca no retrocede por datos antiguos',
        CASE WHEN (SELECT valor FROM dbo.ConfiguracionSistema WHERE clave = 'DETECTOR_RELEVOS_HASTA') = @m2 THEN 1 ELSE 0 END, NULL);
    EXEC dbo.sp_vx_cambios_estado_detectar @completo = 1;   -- recuperacion manual
    INSERT @r (n, ok, d) VALUES (N'(e) @completo = 1 si recupera el relevo antiguo: 156 queda REEMPLAZADO a las 14:40 del 21/07',
        CASE WHEN EXISTS (SELECT 1 FROM dbo.CambiosEstado WHERE equipo_id = @e156 AND tipo = 'REEMPLAZADO' AND detectado_en = '2026-07-21T14:40:00') THEN 1 ELSE 0 END, NULL);
    EXEC dbo.sp_vx_cambios_estado_detectar @completo = 1;   -- y repetirlo no duplica
    INSERT @r (n, ok, d) VALUES (N'(a) Repetir @completo = 1 no duplica relevos',
        CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.CambiosEstado WHERE tipo = 'REEMPLAZADO' GROUP BY equipo_id, detectado_en HAVING COUNT(*) > 1) THEN 1 ELSE 0 END, NULL);

    -- ---------------- @hasta: tope del "ahora"; la marca nunca retrocede ----------------
    EXEC dbo.sp_vx_cambios_estado_detectar @hasta = '2026-07-22T10:00:00';
    INSERT @r (n, ok, d) VALUES (N'(d) Con @hasta anterior a la marca, la marca no retrocede',
        CASE WHEN (SELECT valor FROM dbo.ConfiguracionSistema WHERE clave = 'DETECTOR_RELEVOS_HASTA') = @m2 THEN 1 ELSE 0 END, NULL);

    INSERT @r (n, ok, d) VALUES (N'(f) Modo demo sigue en 1 (nada bloquea el minado)',
        CASE WHEN dbo.fn_vx_modo_demo() = 1 THEN 1 ELSE 0 END, NULL);
END TRY
BEGIN CATCH
    SET @msg = CONCAT(N'ERROR ', ERROR_NUMBER(), N' en linea ', ERROR_LINE(), N': ', ERROR_MESSAGE());
    INSERT @r (n, ok, d) VALUES (N'Las pruebas corren sin error', 0, @msg);
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

SELECT CASE WHEN ok = 1 THEN 'OK   ' ELSE 'FALLO' END AS resultado, n AS prueba, d AS detalle FROM @r ORDER BY id;
IF EXISTS (SELECT 1 FROM @r WHERE ok = 0) THROW 51000, N'V040: hay pruebas en FALLO.', 1;
PRINT 'V040: todas las pruebas OK.';
GO
