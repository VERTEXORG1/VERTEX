SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- V042_detector_y_horas_pruebas_qa.sql   (agente 13 QA, escrito desde el contrato V042)
-- Solo VERTEX_PRUEBA. Cada grupo corre dentro de BEGIN TRAN ... ROLLBACK con su TRY/CATCH (no deja nada escrito).
-- Datos SINTETICOS de enero de 2027 (posterior a todo dato real; ultima lectura real 21/07/2026) en CEROS sin lecturas reales
-- (equipo_num 153, 154, 156, 157, 158, 159, 160 y 161).
-- Contrato 1: dbo.sp_vx_cambios_estado_detectar (@completo, @hasta). "Ahora" = ultima lectura de la planta; SIN_DATOS si calla > 30 min;
--   SONDA si llega inversor sin temperatura; relevo por sonda F->G deja a F REEMPLAZADO/RETIRADO. Correccion V042: un CERO cuyo REEMPLAZADO
--   mas reciente es >= su ultima lectura NO recibe avisos nuevos; si vuelve a leerse despues del reemplazo, se comporta como cualquier CERO.
-- Contrato 2: dbo.sp_vx_resultados_individuales_recalcular deja ContadoresCicloMotor.horas_acumuladas del contador ACTIVO = HORAS_CICLO vigente.
-- Grupos:
--   1) Relevo F(160)->G(161) en la toma 35: 1.a corrida F REEMPLAZADO + aviso RETIRADO; 2.a y 3.a sin filas nuevas; con "ahora" avanzado
--      (otro CERO lee hasta las 14:00) F sigue sin avisos nuevos (la correccion V042).
--   2) F vuelve a leerse despues del reemplazo (toma 36, 13:00-13:05) y calla > 30 min => SI recibe SIN_DATOS nuevo; sin duplicar.
--   3) No regresion: CERO que calla (E 159) recibe SIN_DATOS; C (156) con inversor sin temperatura recibe SONDA y cierra su SIN_DATOS; D (157) al dia sin avisos.
--   4) horas_acumuladas del contador activo = HORAS_CICLO: CERO simple (153, 1 h) y CERO doble (154, 1 h de reloj, no 2 h).
--   5) Contador cerrado (activo = 0) no cambia.   6) CERO con contador activo sin lecturas (156) => 0.
--   7) Nada quedo escrito (lecturas, avisos, contadores, resultados y marca DETECTOR_RELEVOS_HASTA como al inicio).
-- Supuestos: se llama al detector sin parametros (procesa todo lo posterior a la marca, que dentro de la transaccion se revierte);
--   los avisos SIN_DATOS de julio de los CEROS sinteticos se cierran a mano dentro de la transaccion al inicio de cada grupo;
--   toma 36 / inversor 180 sin otro CERO leyendo en ella; el contador activo cuenta lecturas posteriores a inicio_ciclo (como V041).
-- Imprime OK/FALLO por prueba (esperado vs obtenido); termina con error 51000 si alguna falla.
-- ============================================================
SET NOCOUNT ON;
GO
IF DB_NAME() <> 'VERTEX_PRUEBA'
    RAISERROR (N'Estas pruebas solo se ejecutan en VERTEX_PRUEBA.', 20, 1) WITH LOG;
GO
DECLARE @r TABLE (id INT IDENTITY(1, 1), n NVARCHAR(500), st VARCHAR(5), d NVARCHAR(MAX));
DECLARE @msg NVARCHAR(600), @x INT, @y INT, @z INT, @z2 INT, @cF INT, @cF2 INT, @cF3 INT;
DECLARE @t1 DATETIME2(3), @t2 DATETIME2(3);
DECLARE @v DECIMAL(18, 6), @w DECIMAL(18, 6), @nv INT, @nw INT;
DECLARE @e153 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 153);
DECLARE @e154 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 154);
DECLARE @eC UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 156);
DECLARE @eD UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 157);
DECLARE @e158 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 158);
DECLARE @eE UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 159);
DECLARE @eF UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 160);
DECLARE @eG UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 161);
DECLARE @m153 UNIQUEIDENTIFIER = (SELECT TOP (1) motor_id FROM dbo.EquipoMotorHistorial WHERE equipo_id = @e153 AND fecha_fin IS NULL);
DECLARE @m154 UNIQUEIDENTIFIER = (SELECT TOP (1) motor_id FROM dbo.EquipoMotorHistorial WHERE equipo_id = @e154 AND fecha_fin IS NULL);
DECLARE @mC UNIQUEIDENTIFIER = (SELECT TOP (1) motor_id FROM dbo.EquipoMotorHistorial WHERE equipo_id = @eC AND fecha_fin IS NULL);
DECLARE @sint TABLE (id UNIQUEIDENTIFIER PRIMARY KEY);
INSERT @sint VALUES (@e153), (@e154), (@eC), (@eD), (@e158), (@eE), (@eF), (@eG);
-- Linea base (para la prueba final de que nada quedo escrito)
DECLARE @b_ce INT = (SELECT COUNT(*) FROM dbo.CambiosEstado);
DECLARE @b_ce_ck INT = (SELECT CHECKSUM_AGG(CHECKSUM(cambio_id, estado, tipo, ISNULL(cerrado_por, ''), ISNULL(motivo, ''))) FROM dbo.CambiosEstado);
DECLARE @b_cc INT = (SELECT COUNT(*) FROM dbo.ContadoresCicloMotor);
DECLARE @b_cc_ck INT = (SELECT CHECKSUM_AGG(CHECKSUM(contador_id, horas_acumuladas, activo)) FROM dbo.ContadoresCicloMotor);
DECLARE @b_ri INT = (SELECT COUNT(*) FROM dbo.ResultadosIndividuales);
DECLARE @b_li INT = (SELECT COUNT(*) FROM dbo.LecturasInversor5min);
DECLARE @b_marca NVARCHAR(200) = (SELECT CONVERT(NVARCHAR(200), valor) FROM dbo.ConfiguracionSistema WHERE clave = 'DETECTOR_RELEVOS_HASTA');
DECLARE @listo BIT;

IF OBJECT_ID(N'dbo.sp_vx_cambios_estado_detectar', N'P') IS NULL OR OBJECT_ID(N'dbo.sp_vx_resultados_individuales_recalcular', N'P') IS NULL
BEGIN
    INSERT @r (n, st, d) VALUES (N'0a) Existen sp_vx_cambios_estado_detectar y sp_vx_resultados_individuales_recalcular', 'FALLO', N'Falta alguno de los dos procedimientos: aplicar V042 antes de correr estas pruebas.');
    SET @listo = 0;
END
ELSE
BEGIN
    INSERT @r (n, st, d) VALUES (N'0a) Existen sp_vx_cambios_estado_detectar y sp_vx_resultados_individuales_recalcular', 'OK', NULL);
    SET @listo = CASE WHEN (SELECT COUNT(*) FROM @sint WHERE id IS NOT NULL) = 8
                       AND @m153 IS NOT NULL AND @m154 IS NOT NULL AND @mC IS NOT NULL
                       AND NOT EXISTS (SELECT 1 FROM dbo.LecturasInversor5min WHERE instante >= '2027-01-01')
                       AND NOT EXISTS (SELECT 1 FROM dbo.LecturasInversor5min WHERE equipo_num IN (153, 154, 156, 157, 158, 159, 160, 161))
                       AND NOT EXISTS (SELECT 1 FROM dbo.ContadoresCicloMotor WHERE activo = 1 AND equipo_id IN (SELECT id FROM @sint))
                       AND NOT EXISTS (SELECT 1 FROM dbo.ResultadosIndividuales WHERE equipo_id IN (SELECT id FROM @sint) OR motor_id IN (@m153, @m154, @mC))
                       AND NOT EXISTS (SELECT 1 FROM dbo.CambiosEstado WHERE equipo_id IN (SELECT id FROM @sint) AND tipo = 'REEMPLAZADO')
                      THEN 1 ELSE 0 END;
END
INSERT @r (n, st, d) VALUES (N'0b) Datos limpios: 8 CEROS sinteticos y sus motores existen; sin lecturas reales ni en 2027; sin contador activo, resultados ni REEMPLAZADO previos. Si FALLO se omiten los grupos 1 a 6',
    CASE WHEN @listo = 1 THEN 'OK' ELSE 'FALLO' END,
    CONCAT(N'CEROS ', (SELECT COUNT(*) FROM @sint WHERE id IS NOT NULL), N'/8; lecturas >= 2027: ', (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE instante >= '2027-01-01'),
           N'; contadores activos de los CEROS: ', (SELECT COUNT(*) FROM dbo.ContadoresCicloMotor WHERE activo = 1 AND equipo_id IN (SELECT id FROM @sint))));

-- ---------- 1) Relevo F(160) -> G(161) en la toma 35 ----------
IF @listo = 1
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;
        UPDATE dbo.CambiosEstado SET estado = 'CERRADO', cerrado_por = 'USUARIO', cerrado_en = '2027-01-10T00:00:00' WHERE equipo_id IN (@eF, @eG) AND estado <> 'CERRADO';
        -- F: aviso SIN_DATOS abierto previo (el que el relevo debe cerrar como RETIRADO)
        INSERT dbo.CambiosEstado (equipo_id, tipo, detectado_en, ultima_lectura, prioridad) VALUES (@eF, 'SIN_DATOS', '2027-01-10T08:30:00', '2027-01-10T08:10:00', 'ALTA');
        -- F lee 08:00-08:10 y calla; G entra en la misma toma 09:00-12:00
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        VALUES ('2027-01-10T08:00:00', 35, 179, 160, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400),
               ('2027-01-10T08:05:00', 35, 179, 160, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400),
               ('2027-01-10T08:10:00', 35, 179, 160, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400);
        ;WITH n AS (SELECT TOP (37) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-10T09:00:00'), 35, 179, 161, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;

        EXEC dbo.sp_vx_cambios_estado_detectar;
        SELECT @x = COUNT(*), @t1 = MAX(detectado_en) FROM dbo.CambiosEstado
         WHERE equipo_id = @eF AND tipo = 'REEMPLAZADO' AND estado = 'CERRADO' AND motivo = 'RETIRADO' AND clasificado_por = 'SISTEMA' AND cerrado_por = 'SISTEMA';
        INSERT @r (n, st, d) VALUES (N'1a) 1.a corrida: F queda REEMPLAZADO / RETIRADO, cerrado por SISTEMA, con detectado_en = primera lectura de G (09:00)',
            CASE WHEN @x = 1 AND @t1 = '2027-01-10T09:00:00' THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 1 fila a las 09:00 obtenido ', @x, N' a las ', CONVERT(VARCHAR(16), @t1, 120)));
        SELECT @x = COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id = @eF AND tipo = 'SIN_DATOS' AND estado = 'CERRADO' AND motivo = 'RETIRADO' AND cerrado_por = 'SISTEMA';
        SELECT @y = COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id = @eF AND estado <> 'CERRADO';
        INSERT @r (n, st, d) VALUES (N'1b) 1.a corrida: el aviso SIN_DATOS abierto de F se cierra RETIRADO por SISTEMA y F no queda con avisos abiertos',
            CASE WHEN @x = 1 AND @y = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 1 cerrado RETIRADO y 0 abiertos obtenido ', @x, N' y ', @y));
        SELECT @x = COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id = @eG AND estado <> 'CERRADO';
        INSERT @r (n, st, d) VALUES (N'1c) G (el que releva, lee hasta 12:00 = ahora) no queda con avisos abiertos', CASE WHEN @x = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 0 obtenido ', @x));

        SELECT @y = COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id IN (@eF, @eG);
        SELECT @cF = COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id = @eF;
        EXEC dbo.sp_vx_cambios_estado_detectar;
        SELECT @z = COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id IN (@eF, @eG);
        EXEC dbo.sp_vx_cambios_estado_detectar;
        SELECT @z2 = COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id IN (@eF, @eG);
        INSERT @r (n, st, d) VALUES (N'1d) 2.a y 3.a corrida sin lecturas nuevas: la cuenta total de CambiosEstado de F y G no cambia (idempotente)',
            CASE WHEN @y = @z AND @y = @z2 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'filas tras la 1.a ', @y, N', 2.a ', @z, N', 3.a ', @z2));
        SELECT @x = COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id = @eF AND tipo = 'REEMPLAZADO';
        INSERT @r (n, st, d) VALUES (N'1e) Tras 3 corridas F tiene un solo REEMPLAZADO (no se repite el relevo)', CASE WHEN @x = 1 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 1 obtenido ', @x));

        -- "ahora" avanza: D (toma 32) lee 13:00-14:00; F sigue callado desde 08:10 pero esta REEMPLAZADO (09:00 >= su ultima lectura) => sin avisos nuevos
        ;WITH n AS (SELECT TOP (13) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-10T13:00:00'), 32, 176, 157, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;
        EXEC dbo.sp_vx_cambios_estado_detectar;
        SELECT @cF2 = COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id = @eF;
        SELECT @x = COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id = @eF AND estado <> 'CERRADO';
        EXEC dbo.sp_vx_cambios_estado_detectar;
        SELECT @cF3 = COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id = @eF;
        INSERT @r (n, st, d) VALUES (N'1f) [V042] Con "ahora" 14:00 y F callado desde 08:10, F (REEMPLAZADO a las 09:00) NO recibe SIN_DATOS ni SONDA nuevos, ni en la 1.a ni en la 2.a corrida posterior',
            CASE WHEN @cF = @cF2 AND @cF = @cF3 AND @x = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'filas de F: antes ', @cF, N', despues ', @cF2, N', otra corrida ', @cF3, N'; abiertos ', @x));
        SELECT @x = COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id = @eG AND tipo = 'SIN_DATOS' AND estado = 'PENDIENTE';
        INSERT @r (n, st, d) VALUES (N'1g) Control: G (callado desde 12:00, no reemplazado) SI recibe su SIN_DATOS con "ahora" 14:00', CASE WHEN @x = 1 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 1 obtenido ', @x));
        ROLLBACK TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT @r (n, st, d) VALUES (N'1) Relevo F->G: el grupo corre sin error', 'FALLO', CONCAT(N'ERROR ', ERROR_NUMBER(), N' en linea ', ERROR_LINE(), N': ', ERROR_MESSAGE()));
    END CATCH
END

-- ---------- 2) F vuelve a leerse despues del reemplazo y luego calla > 30 min ----------
IF @listo = 1
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;
        UPDATE dbo.CambiosEstado SET estado = 'CERRADO', cerrado_por = 'USUARIO', cerrado_en = '2027-01-10T00:00:00' WHERE equipo_id IN (@eF, @eG, @eD) AND estado <> 'CERRADO';
        INSERT dbo.CambiosEstado (equipo_id, tipo, detectado_en, ultima_lectura, prioridad) VALUES (@eF, 'SIN_DATOS', '2027-01-10T08:30:00', '2027-01-10T08:10:00', 'ALTA');
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        VALUES ('2027-01-10T08:00:00', 35, 179, 160, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400),
               ('2027-01-10T08:05:00', 35, 179, 160, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400),
               ('2027-01-10T08:10:00', 35, 179, 160, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400);
        ;WITH n AS (SELECT TOP (37) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-10T09:00:00'), 35, 179, 161, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;
        EXEC dbo.sp_vx_cambios_estado_detectar;
        SELECT @x = COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id = @eF AND tipo = 'REEMPLAZADO' AND detectado_en = '2027-01-10T09:00:00';
        INSERT @r (n, st, d) VALUES (N'2a) Preparacion: tras la 1.a corrida F esta REEMPLAZADO a las 09:00', CASE WHEN @x = 1 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 1 obtenido ', @x));

        -- F se lee de nuevo a las 13:00-13:05 (toma 36, sin otro CERO), D lleva "ahora" hasta las 14:00 => F calla 55 min
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        VALUES ('2027-01-10T13:00:00', 36, 180, 160, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400),
               ('2027-01-10T13:05:00', 36, 180, 160, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400);
        ;WITH n AS (SELECT TOP (13) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-10T13:00:00'), 32, 176, 157, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;
        EXEC dbo.sp_vx_cambios_estado_detectar;
        SELECT @x = COUNT(*), @t1 = MAX(ultima_lectura), @t2 = MAX(detectado_en) FROM dbo.CambiosEstado WHERE equipo_id = @eF AND tipo = 'SIN_DATOS' AND estado = 'PENDIENTE' AND prioridad = 'ALTA';
        INSERT @r (n, st, d) VALUES (N'2b) [V042] F se lee despues del reemplazo (13:05) y calla > 30 min (ahora 14:00): SI recibe 1 SIN_DATOS nuevo, PENDIENTE, ALTA, ultima_lectura 13:05',
            CASE WHEN @x = 1 AND @t1 = '2027-01-10T13:05:00' THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 1 con ultima_lectura 13:05 obtenido ', @x, N' con ', CONVERT(VARCHAR(16), @t1, 120), N' (detectado ', CONVERT(VARCHAR(16), @t2, 120), N')'));
        SELECT @x = COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id = @eF AND tipo = 'REEMPLAZADO';
        INSERT @r (n, st, d) VALUES (N'2c) F sigue con un solo REEMPLAZADO (las lecturas de G terminaron antes de que F volviera a leer: no hay relevo nuevo)', CASE WHEN @x = 1 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 1 obtenido ', @x));
        SELECT @y = COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id = @eF;
        EXEC dbo.sp_vx_cambios_estado_detectar;
        EXEC dbo.sp_vx_cambios_estado_detectar;
        SELECT @z = COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id = @eF;
        INSERT @r (n, st, d) VALUES (N'2d) Repetir el detector dos veces mas no duplica el SIN_DATOS nuevo de F (un aviso abierto por CERO y tipo)', CASE WHEN @y = @z THEN 'OK' ELSE 'FALLO' END, CONCAT(N'filas de F antes ', @y, N' despues ', @z));
        ROLLBACK TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT @r (n, st, d) VALUES (N'2) F vuelve a leerse: el grupo corre sin error', 'FALLO', CONCAT(N'ERROR ', ERROR_NUMBER(), N' en linea ', ERROR_LINE(), N': ', ERROR_MESSAGE()));
    END CATCH
END

-- ---------- 3) No regresion: SIN_DATOS de un CERO normal y SONDA ----------
IF @listo = 1
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;
        UPDATE dbo.CambiosEstado SET estado = 'CERRADO', cerrado_por = 'USUARIO', cerrado_en = '2027-01-10T00:00:00' WHERE equipo_id IN (@eC, @eD, @eE) AND estado <> 'CERRADO';
        INSERT dbo.CambiosEstado (equipo_id, tipo, detectado_en, ultima_lectura, prioridad) VALUES (@eC, 'SIN_DATOS', '2027-01-10T10:30:00', '2027-01-10T10:00:00', 'ALTA');
        -- C (toma 30): inversor SI, sonda NO, 11:00-12:00; D (toma 32): todo al dia 11:00-12:00; E (toma 33): todo calla desde las 10:00 (09:00-10:00)
        ;WITH n AS (SELECT TOP (13) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-10T11:00:00'), 30, 174, 156, 300, 0, 1, 0, 0, 0, 0, 1, 100, NULL FROM n;
        ;WITH n AS (SELECT TOP (13) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-10T11:00:00'), 32, 176, 157, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;
        ;WITH n AS (SELECT TOP (13) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-10T09:00:00'), 33, 177, 159, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;
        EXEC dbo.sp_vx_cambios_estado_detectar;

        SELECT @x = COUNT(*), @t1 = MAX(detectado_en), @t2 = MAX(ultima_lectura) FROM dbo.CambiosEstado WHERE equipo_id = @eE AND tipo = 'SIN_DATOS' AND estado = 'PENDIENTE' AND prioridad = 'ALTA';
        INSERT @r (n, st, d) VALUES (N'3a) No regresion: CERO normal que calla > 30 min (ultima lectura 10:00, ahora 12:00) recibe 1 SIN_DATOS ALTA con detectado_en 12:00 y ultima_lectura 10:00',
            CASE WHEN @x = 1 AND @t1 = '2027-01-10T12:00:00' AND @t2 = '2027-01-10T10:00:00' THEN 'OK' ELSE 'FALLO' END,
            CONCAT(N'esperado 1/12:00/10:00 obtenido ', @x, N'/', CONVERT(VARCHAR(16), @t1, 120), N'/', CONVERT(VARCHAR(16), @t2, 120)));
        SELECT @x = COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id = @eC AND tipo = 'SONDA' AND estado = 'PENDIENTE' AND prioridad = 'ALTA';
        INSERT @r (n, st, d) VALUES (N'3b) No regresion: llega inversor pero no temperatura => 1 aviso SONDA PENDIENTE ALTA', CASE WHEN @x = 1 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 1 obtenido ', @x));
        SELECT @x = COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id = @eC AND tipo = 'SIN_DATOS' AND estado = 'CERRADO' AND cerrado_por = 'SISTEMA';
        INSERT @r (n, st, d) VALUES (N'3c) No regresion: si el CERO vuelve a enviar, su SIN_DATOS abierto se cierra por SISTEMA', CASE WHEN @x = 1 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 1 obtenido ', @x));
        SELECT @x = COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id = @eD AND estado <> 'CERRADO';
        INSERT @r (n, st, d) VALUES (N'3d) CERO con inversor y sonda al dia: ningun aviso abierto', CASE WHEN @x = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 0 obtenido ', @x));
        SELECT @y = COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id IN (@eC, @eD, @eE);
        EXEC dbo.sp_vx_cambios_estado_detectar;
        EXEC dbo.sp_vx_cambios_estado_detectar;
        SELECT @z = COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id IN (@eC, @eD, @eE);
        INSERT @r (n, st, d) VALUES (N'3e) Idempotencia en CEROS normales: 2 corridas mas no cambian CambiosEstado de C, D y E', CASE WHEN @y = @z THEN 'OK' ELSE 'FALLO' END, CONCAT(N'filas tras la 1.a ', @y, N' y tras 3 corridas ', @z));
        ROLLBACK TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT @r (n, st, d) VALUES (N'3) No regresion SIN_DATOS / SONDA: el grupo corre sin error', 'FALLO', CONCAT(N'ERROR ', ERROR_NUMBER(), N' en linea ', ERROR_LINE(), N': ', ERROR_MESSAGE()));
    END CATCH
END

-- ---------- 4-6) horas_acumuladas del contador activo = HORAS_CICLO ----------
IF @listo = 1
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;
        -- Contadores CERRADOS (activo = 0) de 153 y 154: no deben cambiar
        INSERT dbo.ContadoresCicloMotor (motor_id, equipo_id, ciclo_numero, inicio_ciclo, fin_ciclo, horas_acumuladas, activo, motivo_inicio)
        VALUES (@m153, @e153, 9000, '2027-01-01T00:00:00', '2027-01-10T07:57:00', 7.5, 0, N'QA V042 cerrado'),
               (@m154, @e154, 9000, '2027-01-01T00:00:00', '2027-01-12T00:00:00', 3.25, 0, N'QA V042 cerrado');
        -- Contadores ACTIVOS con un valor viejo que el procedimiento debe corregir: 153 desde 07:57 (10/01), 154 desde 00:00 (12/01), C (156) sin lecturas
        INSERT dbo.ContadoresCicloMotor (motor_id, equipo_id, ciclo_numero, inicio_ciclo, horas_acumuladas, activo, motivo_inicio)
        VALUES (@m153, @e153, 9001, '2027-01-10T07:57:00', 99, 1, N'QA V042'),
               (@m154, @e154, 9001, '2027-01-12T00:00:00', 99, 1, N'QA V042'),
               (@mC,   @eC,   9001, '2027-01-10T00:00:00', 5, 1, N'QA V042');
        -- 153 (toma 22, inv 166): 07:00-08:55 (24 lecturas); solo las 12 de 08:00-08:55 son del ciclo => 1 h
        ;WITH n AS (SELECT TOP (24) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-10T07:00:00'), 22, 166, 153, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;
        -- 154 doble (tomas 22/inv 166 y 26/inv 170 en los mismos 12 instantes): 1 h de reloj, no 2 h
        ;WITH n AS (SELECT TOP (12) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-12T08:00:00'), 22, 166, 154, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n
        UNION ALL
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-12T08:00:00'), 26, 170, 154, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;

        EXEC dbo.sp_vx_resultados_individuales_recalcular @equipo_id = @e153, @silencioso = 1;
        EXEC dbo.sp_vx_resultados_individuales_recalcular @equipo_id = @e154, @silencioso = 1;
        EXEC dbo.sp_vx_resultados_individuales_recalcular @equipo_id = @eC, @silencioso = 1;

        -- 4a) CERO simple
        SELECT @v = MAX(valor), @nv = COUNT(*) FROM dbo.ResultadosIndividuales WHERE motor_id = @m153 AND tipo_resultado = 'HORAS_CICLO' AND is_current = 1;
        SELECT @w = MAX(horas_acumuladas), @nw = COUNT(*) FROM dbo.ContadoresCicloMotor WHERE motor_id = @m153 AND equipo_id = @e153 AND activo = 1;
        INSERT @r (n, st, d) VALUES (N'4a) CERO simple: horas_acumuladas del contador activo (antes 99) = HORAS_CICLO vigente = 1 h (solo desde inicio_ciclo 07:57)',
            CASE WHEN @nv = 1 AND @nw = 1 AND @v = 1.000000 AND ABS(@w - @v) < 0.0001 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'HORAS_CICLO(', @nv, N')=', @v, N' horas_acumuladas(', @nw, N')=', @w, N' esperado ambos 1'));
        -- 4b) CERO doble
        SELECT @v = MAX(valor), @nv = COUNT(*) FROM dbo.ResultadosIndividuales WHERE motor_id = @m154 AND tipo_resultado = 'HORAS_CICLO' AND is_current = 1;
        SELECT @w = MAX(horas_acumuladas), @nw = COUNT(*) FROM dbo.ContadoresCicloMotor WHERE motor_id = @m154 AND equipo_id = @e154 AND activo = 1;
        INSERT @r (n, st, d) VALUES (N'4b) CERO doble (2 inversores, mismos instantes): horas_acumuladas del contador activo (antes 99) = HORAS_CICLO vigente = 1 h de reloj (no 2 h)',
            CASE WHEN @nv = 1 AND @nw = 1 AND @v = 1.000000 AND ABS(@w - @v) < 0.0001 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'HORAS_CICLO(', @nv, N')=', @v, N' horas_acumuladas(', @nw, N')=', @w, N' esperado ambos 1'));
        -- 5) cerrados sin cambio
        SELECT @x = COUNT(*) FROM dbo.ContadoresCicloMotor WHERE motor_id = @m153 AND ciclo_numero = 9000 AND activo = 0 AND horas_acumuladas = 7.5 AND fin_ciclo = '2027-01-10T07:57:00';
        SELECT @y = COUNT(*) FROM dbo.ContadoresCicloMotor WHERE motor_id = @m154 AND ciclo_numero = 9000 AND activo = 0 AND horas_acumuladas = 3.25 AND fin_ciclo = '2027-01-12T00:00:00';
        INSERT @r (n, st, d) VALUES (N'5) Contadores cerrados (activo = 0) no cambian: 153 sigue en 7,5 h y 154 en 3,25 h, con su fin_ciclo',
            CASE WHEN @x = 1 AND @y = 1 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 1 y 1 obtenido ', @x, N' y ', @y, N' (contador cerrado 153: ', (SELECT MAX(horas_acumuladas) FROM dbo.ContadoresCicloMotor WHERE motor_id = @m153 AND ciclo_numero = 9000), N')'));
        -- 6) sin lecturas con contador activo => 0
        SELECT @w = MAX(horas_acumuladas), @nw = COUNT(*) FROM dbo.ContadoresCicloMotor WHERE motor_id = @mC AND equipo_id = @eC AND activo = 1;
        INSERT @r (n, st, d) VALUES (N'6) CERO con contador activo y sin lecturas (antes 5 h): horas_acumuladas = 0',
            CASE WHEN @nw = 1 AND @w = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 0 obtenido ', @w, N' en ', @nw, N' contador(es) activo(s)'));
        ROLLBACK TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT @r (n, st, d) VALUES (N'4-6) horas_acumuladas: el grupo corre sin error', 'FALLO', CONCAT(N'ERROR ', ERROR_NUMBER(), N' en linea ', ERROR_LINE(), N': ', ERROR_MESSAGE()));
    END CATCH
END

-- ---------- 7) Nada quedo escrito ----------
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (n, st, d) VALUES (N'7) Nada quedo escrito: CambiosEstado, ContadoresCicloMotor, ResultadosIndividuales, lecturas y marca DETECTOR_RELEVOS_HASTA iguales que al inicio',
    CASE WHEN (SELECT COUNT(*) FROM dbo.CambiosEstado) = @b_ce
          AND ISNULL((SELECT CHECKSUM_AGG(CHECKSUM(cambio_id, estado, tipo, ISNULL(cerrado_por, ''), ISNULL(motivo, ''))) FROM dbo.CambiosEstado), 0) = ISNULL(@b_ce_ck, 0)
          AND (SELECT COUNT(*) FROM dbo.ContadoresCicloMotor) = @b_cc
          AND ISNULL((SELECT CHECKSUM_AGG(CHECKSUM(contador_id, horas_acumuladas, activo)) FROM dbo.ContadoresCicloMotor), 0) = ISNULL(@b_cc_ck, 0)
          AND (SELECT COUNT(*) FROM dbo.ResultadosIndividuales) = @b_ri
          AND (SELECT COUNT(*) FROM dbo.LecturasInversor5min) = @b_li
          AND NOT EXISTS (SELECT 1 FROM dbo.LecturasInversor5min WHERE instante >= '2027-01-01')
          AND ISNULL((SELECT CONVERT(NVARCHAR(200), valor) FROM dbo.ConfiguracionSistema WHERE clave = 'DETECTOR_RELEVOS_HASTA'), N'') = ISNULL(@b_marca, N'')
         THEN 'OK' ELSE 'FALLO' END,
    CONCAT(N'CambiosEstado ', @b_ce, N'->', (SELECT COUNT(*) FROM dbo.CambiosEstado), N'; Contadores ', @b_cc, N'->', (SELECT COUNT(*) FROM dbo.ContadoresCicloMotor),
           N'; Resultados ', @b_ri, N'->', (SELECT COUNT(*) FROM dbo.ResultadosIndividuales), N'; Lecturas ', @b_li, N'->', (SELECT COUNT(*) FROM dbo.LecturasInversor5min),
           N'; marca ', ISNULL(@b_marca, N'NULL'), N'->', ISNULL((SELECT CONVERT(NVARCHAR(200), valor) FROM dbo.ConfiguracionSistema WHERE clave = 'DETECTOR_RELEVOS_HASTA'), N'NULL')));

INSERT @r (n, st, d) SELECT CASE WHEN COUNT(*) = 0 THEN N'V042 QA: todas las pruebas OK' ELSE CONCAT(N'V042 QA: FALLO en ', COUNT(*), N' prueba(s)') END,
                            CASE WHEN COUNT(*) = 0 THEN 'OK' ELSE 'FALLO' END, NULL FROM @r WHERE st = 'FALLO';
SELECT st AS resultado, n AS prueba, d AS detalle FROM @r ORDER BY id;
IF EXISTS (SELECT 1 FROM @r WHERE st = 'FALLO') THROW 51000, N'V042 QA: hay pruebas en FALLO.', 1;
PRINT 'V042 QA: todas las pruebas OK.';
GO
