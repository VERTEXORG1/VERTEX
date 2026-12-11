SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- V041_resultados_individuales_pruebas_qa.sql
-- Pruebas QA (independientes, escritas desde el contrato) de dbo.sp_vx_resultados_individuales_recalcular (V041).
-- Solo VERTEX_PRUEBA. Todo dentro de BEGIN TRAN ... ROLLBACK (no deja nada).
-- Datos SINTETICOS en enero de 2027 (posterior a todo dato real; ultima real 21/07/2026) de los CEROS 153, 154, 156 y 158 (sin lecturas reales).
-- Escenarios (cada lectura = 300 s de marcha; 12 instantes de 5 min = 1 h exacta):
--   CERO 153 (toma 22, inv 166), 10/01: 07:00-07:55 (antes del ciclo) + 08:00-08:55 => 2 h; ciclo activo desde 07:57 => 1 h.
--                                       Despues 09:00-09:55 => 3 h; ciclo 2 h.
--   CERO 154 (doble: toma 22 inv 166 y toma 26 inv 170), 12/01 08:00-08:55; hora de reloj = 1 h (no 2 h).
--   CERO 156: sin lecturas, con contador activo => HORAS_CICLO 0 y ningun HORAS_EQUIPO_AGREGADO.
--   CERO 158 (toma 27, inv 171), 11/01: 10:00-10:55 y 11:00-11:55 (con @hasta 10:57 solo cuenta la primera hora).
-- Supuestos (contrato ambiguo): @hasta incluye lecturas con instante <= @hasta (se usa 10:57, entre dos instantes);
--   el contador usa lecturas posteriores a inicio_ciclo (se usa 07:57, entre dos instantes); un CERO sin lecturas con contador
--   debe tener fila HORAS_CICLO con valor 0; el CERO se une al motor por el contador activo (motor_id + equipo_id).
-- Imprime OK/FALLO por prueba; termina con error 51000 si alguna falla. Requiere V041 aplicada.
-- ============================================================
SET NOCOUNT ON;
GO
IF DB_NAME() <> 'VERTEX_PRUEBA'
    RAISERROR (N'Estas pruebas solo se ejecutan en VERTEX_PRUEBA.', 20, 1) WITH LOG;
GO
DECLARE @r TABLE (id INT IDENTITY(1, 1), n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @msg NVARCHAR(400), @ok BIT;
DECLARE @c1 INT, @c2 INT, @nv INT, @t1 DATETIME2, @t2 DATETIME2;
DECLARE @v DECIMAL(18, 6), @w DECIMAL(18, 6), @old UNIQUEIDENTIFIER, @old_ciclo UNIQUEIDENTIFIER, @prev UNIQUEIDENTIFIER;
DECLARE @e153 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 153);
DECLARE @e154 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 154);
DECLARE @e156 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 156);
DECLARE @e158 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 158);
DECLARE @m153 UNIQUEIDENTIFIER = (SELECT TOP 1 motor_id FROM dbo.EquipoMotorHistorial WHERE equipo_id = @e153 AND fecha_fin IS NULL);
DECLARE @m156 UNIQUEIDENTIFIER = (SELECT TOP 1 motor_id FROM dbo.EquipoMotorHistorial WHERE equipo_id = @e156 AND fecha_fin IS NULL);
DECLARE @propios TABLE (id UNIQUEIDENTIFIER PRIMARY KEY);
INSERT @propios VALUES (@e153), (@e154), (@e156), (@e158), (@m153), (@m156);

IF OBJECT_ID(N'dbo.sp_vx_resultados_individuales_recalcular', N'P') IS NULL
BEGIN
    INSERT @r (n, ok, d) VALUES (N'0) El procedimiento dbo.sp_vx_resultados_individuales_recalcular existe', 0,
        N'No esta instalado: aplicar R__sp_vx_resultados_individuales_recalcular.sql antes de correr estas pruebas.');
END
ELSE
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT @r (n, ok, d) VALUES (N'0) El procedimiento dbo.sp_vx_resultados_individuales_recalcular existe', 1, NULL);
    INSERT @r (n, ok, d) VALUES (N'0b) Datos limpios: CEROS 153/154/156/158 y motores existen; sin lecturas ni resultados >= 2027; motores sin contador activo',
        CASE WHEN @e153 IS NOT NULL AND @e154 IS NOT NULL AND @e156 IS NOT NULL AND @e158 IS NOT NULL AND @m153 IS NOT NULL AND @m156 IS NOT NULL
              AND NOT EXISTS (SELECT 1 FROM dbo.LecturasInversor5min WHERE instante >= '2027-01-01')
              AND NOT EXISTS (SELECT 1 FROM dbo.LecturasInversor5min WHERE equipo_num IN (153, 154, 156, 158))
              AND NOT EXISTS (SELECT 1 FROM dbo.ResultadosIndividuales WHERE equipo_id IN (SELECT id FROM @propios) OR motor_id IN (SELECT id FROM @propios))
              AND NOT EXISTS (SELECT 1 FROM dbo.ContadoresCicloMotor WHERE activo = 1 AND motor_id IN (SELECT id FROM @propios))
             THEN 1 ELSE 0 END, NULL);

    -- Contadores activos: 153 desde 07:57 del 10/01; 156 desde las 00:00 del 10/01
    INSERT dbo.ContadoresCicloMotor (motor_id, equipo_id, ciclo_numero, inicio_ciclo, activo, motivo_inicio)
    VALUES (@m153, @e153, 9001, '2027-01-10T07:57:00', 1, N'QA V041'),
           (@m156, @e156, 9001, '2027-01-10T00:00:00', 1, N'QA V041');

    -- ===== Lecturas: 153 (07:00-08:55), 154 doble (08:00-08:55 en dos tomas), 158 (10:00-11:55) =====
    ;WITH n AS (SELECT TOP (24) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
    INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min,
                                     calidad, origen, corr_prom_ca, temp_motor_prom_dc)
    SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-10T07:00:00'), 22, 166, 153, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;
    ;WITH n AS (SELECT TOP (12) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
    INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min,
                                     calidad, origen, corr_prom_ca, temp_motor_prom_dc)
    SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-12T08:00:00'), 22, 166, 154, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n
    UNION ALL
    -- segunda toma del mismo CERO en los mismos instantes: 300 s los 6 primeros, 150 s los 6 ultimos (MAX por instante = 300 en todos)
    SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-12T08:00:00'), 26, 170, 154, CASE WHEN n.i < 6 THEN 300 ELSE 150 END, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;
    ;WITH n AS (SELECT TOP (24) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
    INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min,
                                     calidad, origen, corr_prom_ca, temp_motor_prom_dc)
    SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-11T10:00:00'), 27, 171, 158, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;

    -- ================= Primera corrida (todos los CEROS) =================
    EXEC dbo.sp_vx_resultados_individuales_recalcular @equipo_id = @e153, @silencioso = 1;
    EXEC dbo.sp_vx_resultados_individuales_recalcular @equipo_id = @e154, @silencioso = 1;
    EXEC dbo.sp_vx_resultados_individuales_recalcular @equipo_id = @e156, @silencioso = 1;

    -- ---- 1) CERO simple: 24 x 300 s / 3600 = 2 h exactas ----
    SELECT @v = MAX(valor), @nv = COUNT(*) FROM dbo.ResultadosIndividuales
     WHERE equipo_id = @e153 AND entidad_tipo = 'EQUIPO' AND tipo_resultado = 'HORAS_EQUIPO_AGREGADO' AND is_current = 1;
    INSERT @r (n, ok, d) VALUES (N'1) CERO simple: HORAS_EQUIPO_AGREGADO = suma seg_marcha / 3600 (24 x 300 s = 2 h)',
        CASE WHEN @nv = 1 AND @v = 2.000000 THEN 1 ELSE 0 END, CONCAT(N'vigentes=', @nv, N' valor=', @v, N' esperado=2'));

    -- ---- 2) CERO doble: tiempo de reloj ----
    SELECT @v = MAX(valor), @nv = COUNT(*) FROM dbo.ResultadosIndividuales
     WHERE equipo_id = @e154 AND entidad_tipo = 'EQUIPO' AND tipo_resultado = 'HORAS_EQUIPO_AGREGADO' AND is_current = 1;
    INSERT @r (n, ok, d) VALUES (N'2) CERO doble (2 tomas, mismos instantes): horas de reloj = MAX por instante (1 h, no 2 h ni 0,875 h)',
        CASE WHEN @nv = 1 AND @v = 1.000000 THEN 1 ELSE 0 END, CONCAT(N'vigentes=', @nv, N' valor=', @v, N' esperado=1'));

    -- ---- 7) HORAS_CICLO: solo lecturas del contador activo; CERO sin lecturas con contador => 0 ----
    SELECT @v = MAX(valor), @nv = COUNT(*) FROM dbo.ResultadosIndividuales
     WHERE motor_id = @m153 AND entidad_tipo = 'MOTOR' AND tipo_resultado = 'HORAS_CICLO' AND is_current = 1;
    INSERT @r (n, ok, d) VALUES (N'7a) HORAS_CICLO cuenta solo desde inicio_ciclo (07:57): 08:00-08:55 = 1 h; las 07:00-07:55 no cuentan',
        CASE WHEN @nv = 1 AND @v = 1.000000 THEN 1 ELSE 0 END, CONCAT(N'vigentes=', @nv, N' valor=', @v, N' esperado=1'));
    SELECT @v = MAX(valor), @nv = COUNT(*) FROM dbo.ResultadosIndividuales
     WHERE motor_id = @m156 AND entidad_tipo = 'MOTOR' AND tipo_resultado = 'HORAS_CICLO' AND is_current = 1;
    INSERT @r (n, ok, d) VALUES (N'7b) CERO sin lecturas con contador activo: HORAS_CICLO = 0 h',
        CASE WHEN @nv = 1 AND @v = 0 THEN 1 ELSE 0 END, CONCAT(N'vigentes=', @nv, N' valor=', @v, N' esperado=0'));
    INSERT @r (n, ok, d) VALUES (N'7c) CERO sin lecturas: no tiene HORAS_EQUIPO_AGREGADO (solo CEROS con lecturas)',
        CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.ResultadosIndividuales WHERE equipo_id = @e156 AND tipo_resultado = 'HORAS_EQUIPO_AGREGADO') THEN 1 ELSE 0 END, NULL);

    -- ---- 3) Segunda corrida sin lecturas nuevas: no inserta filas ----
    SELECT @c1 = COUNT(*), @t1 = MAX(creado_en) FROM dbo.ResultadosIndividuales WHERE equipo_id IN (SELECT id FROM @propios) OR motor_id IN (SELECT id FROM @propios);
    EXEC dbo.sp_vx_resultados_individuales_recalcular @equipo_id = @e153, @silencioso = 1;
    EXEC dbo.sp_vx_resultados_individuales_recalcular @equipo_id = @e154, @silencioso = 1;
    EXEC dbo.sp_vx_resultados_individuales_recalcular @equipo_id = @e156, @silencioso = 1;
    SELECT @c2 = COUNT(*), @t2 = MAX(creado_en) FROM dbo.ResultadosIndividuales WHERE equipo_id IN (SELECT id FROM @propios) OR motor_id IN (SELECT id FROM @propios);
    INSERT @r (n, ok, d) VALUES (N'3) Segunda corrida sin lecturas nuevas: no inserta filas (ni versiones nuevas)',
        CASE WHEN @c1 = @c2 AND @c1 > 0 AND @t1 = @t2 THEN 1 ELSE 0 END, CONCAT(N'filas antes=', @c1, N' despues=', @c2));

    -- ---- 4) Lecturas nuevas (153, 09:00-09:55): nueva version, anterior is_current = 0, enlace, un solo vigente ----
    SELECT @old = resultado_id FROM dbo.ResultadosIndividuales
     WHERE equipo_id = @e153 AND tipo_resultado = 'HORAS_EQUIPO_AGREGADO' AND is_current = 1;
    SELECT @old_ciclo = resultado_id FROM dbo.ResultadosIndividuales
     WHERE motor_id = @m153 AND tipo_resultado = 'HORAS_CICLO' AND is_current = 1;
    ;WITH n AS (SELECT TOP (12) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
    INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min,
                                     calidad, origen, corr_prom_ca, temp_motor_prom_dc)
    SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-10T09:00:00'), 22, 166, 153, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;
    EXEC dbo.sp_vx_resultados_individuales_recalcular @equipo_id = @e153, @silencioso = 1;
    SELECT @v = MAX(valor), @nv = COUNT(*), @prev = MAX(previous_version_id) FROM dbo.ResultadosIndividuales
     WHERE equipo_id = @e153 AND tipo_resultado = 'HORAS_EQUIPO_AGREGADO' AND is_current = 1;
    INSERT @r (n, ok, d) VALUES (N'4a) Lecturas nuevas: HORAS_EQUIPO_AGREGADO pasa a 3 h con un solo vigente y previous_version_id = id anterior',
        CASE WHEN @nv = 1 AND @v = 3.000000 AND @prev = @old AND @old IS NOT NULL THEN 1 ELSE 0 END, CONCAT(N'vigentes=', @nv, N' valor=', @v, N' esperado=3'));
    INSERT @r (n, ok, d) VALUES (N'4b) La version anterior queda is_current = 0 con su valor (2 h) y no se borra',
        CASE WHEN EXISTS (SELECT 1 FROM dbo.ResultadosIndividuales WHERE resultado_id = @old AND is_current = 0 AND valor = 2.000000)
              AND (SELECT COUNT(*) FROM dbo.ResultadosIndividuales WHERE equipo_id = @e153 AND tipo_resultado = 'HORAS_EQUIPO_AGREGADO') = 2 THEN 1 ELSE 0 END, NULL);
    SELECT @v = MAX(valor), @nv = COUNT(*), @prev = MAX(previous_version_id) FROM dbo.ResultadosIndividuales
     WHERE motor_id = @m153 AND tipo_resultado = 'HORAS_CICLO' AND is_current = 1;
    INSERT @r (n, ok, d) VALUES (N'4c) HORAS_CICLO tambien versiona: 2 h vigente, anterior (1 h) is_current = 0 y enlazada',
        CASE WHEN @nv = 1 AND @v = 2.000000 AND @prev = @old_ciclo AND @old_ciclo IS NOT NULL
              AND EXISTS (SELECT 1 FROM dbo.ResultadosIndividuales WHERE resultado_id = @old_ciclo AND is_current = 0) THEN 1 ELSE 0 END,
        CONCAT(N'vigentes=', @nv, N' valor=', @v, N' esperado=2'));

    -- ---- 5) @hasta ignora lecturas posteriores (158: 10:00-11:55, @hasta = 10:57 => 1 h) ----
    EXEC dbo.sp_vx_resultados_individuales_recalcular @equipo_id = @e158, @hasta = '2027-01-11T10:57:00', @silencioso = 1;
    SELECT @v = MAX(valor), @nv = COUNT(*) FROM dbo.ResultadosIndividuales
     WHERE equipo_id = @e158 AND tipo_resultado = 'HORAS_EQUIPO_AGREGADO' AND is_current = 1;
    INSERT @r (n, ok, d) VALUES (N'5a) @hasta = 10:57: ignora las lecturas de 11:00-11:55 (1 h)',
        CASE WHEN @nv = 1 AND @v = 1.000000 THEN 1 ELSE 0 END, CONCAT(N'vigentes=', @nv, N' valor=', @v, N' esperado=1'));
    EXEC dbo.sp_vx_resultados_individuales_recalcular @equipo_id = @e158, @silencioso = 1;
    SELECT @v = MAX(valor), @nv = COUNT(*) FROM dbo.ResultadosIndividuales
     WHERE equipo_id = @e158 AND tipo_resultado = 'HORAS_EQUIPO_AGREGADO' AND is_current = 1;
    INSERT @r (n, ok, d) VALUES (N'5b) Sin @hasta: cuenta todo (2 h) con un solo vigente',
        CASE WHEN @nv = 1 AND @v = 2.000000 THEN 1 ELSE 0 END, CONCAT(N'vigentes=', @nv, N' valor=', @v, N' esperado=2'));

    -- ---- 6) @completo = 1 da el mismo valor que el incremental ----
    EXEC dbo.sp_vx_resultados_individuales_recalcular @equipo_id = @e153, @completo = 1, @silencioso = 1;
    SELECT @v = MAX(valor), @nv = COUNT(*) FROM dbo.ResultadosIndividuales
     WHERE equipo_id = @e153 AND tipo_resultado = 'HORAS_EQUIPO_AGREGADO' AND is_current = 1;
    SELECT @w = MAX(valor) FROM dbo.ResultadosIndividuales WHERE motor_id = @m153 AND tipo_resultado = 'HORAS_CICLO' AND is_current = 1;
    INSERT @r (n, ok, d) VALUES (N'6a) @completo = 1 sobre el vigente: mismo valor (equipo 3 h, ciclo 2 h) y un solo vigente de cada tipo',
        CASE WHEN @nv = 1 AND @v = 3.000000 AND @w = 2.000000
              AND (SELECT COUNT(*) FROM dbo.ResultadosIndividuales WHERE motor_id = @m153 AND tipo_resultado = 'HORAS_CICLO' AND is_current = 1) = 1 THEN 1 ELSE 0 END,
        CONCAT(N'equipo=', @v, N' ciclo=', @w));
    -- desde cero: se borran los resultados sinteticos del 158 (en la transaccion) y se recalcula completo
    DELETE FROM dbo.ResultadosIndividuales WHERE equipo_id = @e158;
    EXEC dbo.sp_vx_resultados_individuales_recalcular @equipo_id = @e158, @completo = 1, @silencioso = 1;
    SELECT @v = MAX(valor), @nv = COUNT(*) FROM dbo.ResultadosIndividuales
     WHERE equipo_id = @e158 AND tipo_resultado = 'HORAS_EQUIPO_AGREGADO' AND is_current = 1;
    INSERT @r (n, ok, d) VALUES (N'6b) @completo = 1 desde cero (sin resultados previos) = valor del incremental (2 h)',
        CASE WHEN @nv = 1 AND @v = 2.000000 THEN 1 ELSE 0 END, CONCAT(N'vigentes=', @nv, N' valor=', @v, N' esperado=2'));

    -- ---- 8) Atributos de las filas ----
    INSERT @r (n, ok, d) VALUES (N'8a) Todas las filas: PROVISIONAL, unidad HORAS, precargado_demo = 0',
        CASE WHEN (SELECT COUNT(*) FROM dbo.ResultadosIndividuales WHERE equipo_id IN (SELECT id FROM @propios) OR motor_id IN (SELECT id FROM @propios)) > 0
              AND NOT EXISTS (SELECT 1 FROM dbo.ResultadosIndividuales WHERE (equipo_id IN (SELECT id FROM @propios) OR motor_id IN (SELECT id FROM @propios))
                              AND (estado_confianza <> 'PROVISIONAL' OR unidad <> 'HORAS' OR precargado_demo <> 0)) THEN 1 ELSE 0 END, NULL);
    INSERT @r (n, ok, d) VALUES (N'8b) Horas nunca NULL ni negativas',
        CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.ResultadosIndividuales WHERE (equipo_id IN (SELECT id FROM @propios) OR motor_id IN (SELECT id FROM @propios))
                              AND (valor IS NULL OR valor < 0)) THEN 1 ELSE 0 END, NULL);
    INSERT @r (n, ok, d) VALUES (N'8c) Un solo vigente por (equipo/motor, tipo_resultado)',
        CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.ResultadosIndividuales WHERE is_current = 1 AND (equipo_id IN (SELECT id FROM @propios) OR motor_id IN (SELECT id FROM @propios))
                              GROUP BY COALESCE(equipo_id, motor_id), tipo_resultado HAVING COUNT(*) > 1) THEN 1 ELSE 0 END, NULL);

    -- ---- 9) Modo demo ----
    INSERT @r (n, ok, d) VALUES (N'9) MODO_DEMO_SIN_SELLO sigue en 1',
        CASE WHEN (SELECT valor FROM dbo.ConfiguracionSistema WHERE clave = 'MODO_DEMO_SIN_SELLO') = N'1' THEN 1 ELSE 0 END, NULL);
END TRY
BEGIN CATCH
    SET @msg = CONCAT(N'ERROR ', ERROR_NUMBER(), N' en linea ', ERROR_LINE(), N': ', ERROR_MESSAGE());
    INSERT @r (n, ok, d) VALUES (N'Las pruebas corren sin error', 0, @msg);
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

INSERT @r (n, ok, d) SELECT CASE WHEN COUNT(*) = 0 THEN N'V041 QA: todas las pruebas OK' ELSE CONCAT(N'V041 QA: FALLO en ', COUNT(*), N' prueba(s)') END,
                            CASE WHEN COUNT(*) = 0 THEN 1 ELSE 0 END, NULL FROM @r WHERE ok = 0;
SELECT CASE WHEN ok = 1 THEN 'OK   ' ELSE 'FALLO' END AS resultado, n AS prueba, d AS detalle FROM @r ORDER BY id;
IF EXISTS (SELECT 1 FROM @r WHERE ok = 0) THROW 51000, N'V041 QA: hay pruebas en FALLO.', 1;
PRINT 'V041 QA: todas las pruebas OK.';
GO
