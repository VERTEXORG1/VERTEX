SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- V043_contador_ciclo_inicial_pruebas_qa.sql   (agente 13 QA, escrito desde el contrato, sin ver la implementacion)
-- Solo VERTEX_PRUEBA. Cada grupo/caso corre dentro de BEGIN TRAN ... ROLLBACK con su TRY/CATCH (no deja nada escrito).
-- Datos SINTETICOS de enero de 2027 (posterior a todo dato real) en CEROS sin lecturas reales ni contadores
-- (equipo_num 153, 154, 156, 157, 158 y 160; el 157 tiene dos motores vigentes, funcion 1 y 2).
-- Contrato: dbo.sp_vx_contador_ciclo_inicial (@equipo_id, @registrado_por, @motivo = NULL -> 'Ciclo inicial: puesta en servicio',
--   @origen 'MANUAL'|'MINADO', @ip_origen). Abre ciclo 1 (horas 0, reiniciado_por NULL, activo 1) con el motor vigente de menor funcion_motor_id;
--   inicio_ciclo = EquipoMotorHistorial.fecha_inicio o (primera lectura - 1 s) si es NULL o posterior a la primera lectura.
--   Devuelve 1 fila (contador_id, equipo_id, motor_id, ciclo_numero, inicio_ciclo, horas_acumuladas, motivo_inicio, activo, creado).
--   Audita CONTADOR_CICLO_INICIAL solo si crea. Idempotente (contador activo de cualquier motor => creado 0). Errores 50400/50403/50404/50409.
--   Transaccion propia solo si no hay una abierta. Integracion: tras el recalculo, HORAS_CICLO = horas de reloj desde inicio_ciclo
--   y ContadoresCicloMotor.horas_acumuladas del contador activo = ese valor.
-- Pruebas:
--   0a/0b) Existe el procedimiento; datos limpios.
--   1a-1d) Crea ciclo 1 con todos sus campos (fecha_inicio valida), fila y auditoria; fecha_inicio posterior a la 1.a lectura con origen MINADO y motivo propio;
--          CERO con dos motores usa el de menor funcion_motor_id.
--   2a-2b) Idempotencia: 2.a llamada creado = 0 sin fila ni auditoria nueva; CERO con contador activo preexistente (de otro motor) no cambia.
--   3a-3i) Errores: 50400 motivo vacio, 50400 origen invalido, 50403 rol sin permiso, 50403 actor inexistente, 50404 CERO inexistente,
--          50404 sin motor vigente, 50404 sin lecturas, 50409 con ciclos y ninguno activo, 50409 motor con contador activo en otro CERO.
--   4a-4b) Dentro de una transaccion externa no hace COMMIT (@@TRANCOUNT igual); un error no deshace la transaccion del llamador.
--   5a-5b) Integracion con sp_vx_resultados_individuales_recalcular: CERO simple (1 h) y CERO doble (1 h de reloj, no 2 h).
--   6) Nada quedo escrito (conteos y checksum de ContadoresCicloMotor, Auditoria, ResultadosIndividuales, EquipoMotorHistorial, lecturas).
-- Supuestos: actor valido = usuario 'admin' (ADMINISTRADOR); actor sin permiso = 'tecnico.operativo1' (TECNICO_OPERATIVO, fuera de la lista de
--   mantenimiento); la auditoria de creacion se cuenta con resultado <> 'DENEGADO' (el verificador del actor escribe DENEGADO con su accion);
--   los parametros se pasan por nombre; el contador activo cuenta lecturas posteriores a inicio_ciclo (como V042); EquipoMotorHistorial.fecha_inicio
--   es NOT NULL, por eso el caso fecha_inicio NULL no se puede construir y solo se prueba el de fecha posterior; la rama "transaccion propia"
--   (sin transaccion abierta) no se prueba aqui porque haria COMMIT real: la cubre el guion 43 al instalar.
-- Imprime OK/FALLO por prueba (esperado vs obtenido); termina con error 51000 si alguna falla.
-- ============================================================
SET NOCOUNT ON;
GO
IF DB_NAME() <> 'VERTEX_PRUEBA'
    RAISERROR (N'Estas pruebas solo se ejecutan en VERTEX_PRUEBA.', 20, 1) WITH LOG;
GO
DECLARE @r TABLE (id INT IDENTITY(1, 1), n NVARCHAR(500), st VARCHAR(5), d NVARCHAR(MAX));
DECLARE @t TABLE (contador_id UNIQUEIDENTIFIER, equipo_id UNIQUEIDENTIFIER, motor_id UNIQUEIDENTIFIER, ciclo_numero INT, inicio_ciclo DATETIME2(7),
                  horas_acumuladas DECIMAL(18, 6), motivo_inicio NVARCHAR(400), activo BIT, creado INT);
DECLARE @x INT, @y INT, @z INT, @en INT, @em NVARCHAR(400), @a0 INT, @c0 INT, @tc0 INT, @tc1 INT, @ok BIT;
DECLARE @t1 DATETIME2(7), @id1 UNIQUEIDENTIFIER;
DECLARE @v DECIMAL(18, 6), @w DECIMAL(18, 6), @nv INT, @nw INT;
DECLARE @adm UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = N'admin');
DECLARE @op  UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = N'tecnico.operativo1');
DECLARE @e153 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 153);
DECLARE @e154 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 154);
DECLARE @e156 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 156);
DECLARE @e157 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 157);
DECLARE @e158 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 158);
DECLARE @e160 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 160);
DECLARE @m153 UNIQUEIDENTIFIER = (SELECT TOP (1) motor_id FROM dbo.EquipoMotorHistorial WHERE equipo_id = @e153 AND fecha_fin IS NULL ORDER BY funcion_motor_id);
DECLARE @m154 UNIQUEIDENTIFIER = (SELECT TOP (1) motor_id FROM dbo.EquipoMotorHistorial WHERE equipo_id = @e154 AND fecha_fin IS NULL ORDER BY funcion_motor_id);
DECLARE @m156 UNIQUEIDENTIFIER = (SELECT TOP (1) motor_id FROM dbo.EquipoMotorHistorial WHERE equipo_id = @e156 AND fecha_fin IS NULL ORDER BY funcion_motor_id);
DECLARE @m157a UNIQUEIDENTIFIER = (SELECT TOP (1) motor_id FROM dbo.EquipoMotorHistorial WHERE equipo_id = @e157 AND fecha_fin IS NULL ORDER BY funcion_motor_id);
DECLARE @m157b UNIQUEIDENTIFIER = (SELECT TOP (1) motor_id FROM dbo.EquipoMotorHistorial WHERE equipo_id = @e157 AND fecha_fin IS NULL ORDER BY funcion_motor_id DESC);
DECLARE @m158 UNIQUEIDENTIFIER = (SELECT TOP (1) motor_id FROM dbo.EquipoMotorHistorial WHERE equipo_id = @e158 AND fecha_fin IS NULL ORDER BY funcion_motor_id);
DECLARE @m160 UNIQUEIDENTIFIER = (SELECT TOP (1) motor_id FROM dbo.EquipoMotorHistorial WHERE equipo_id = @e160 AND fecha_fin IS NULL ORDER BY funcion_motor_id);
DECLARE @sint TABLE (id UNIQUEIDENTIFIER PRIMARY KEY);
INSERT @sint VALUES (@e153), (@e154), (@e156), (@e157), (@e158), (@e160);
-- Linea base (para la prueba final de que nada quedo escrito)
DECLARE @b_cc INT = (SELECT COUNT(*) FROM dbo.ContadoresCicloMotor);
DECLARE @b_cc_ck INT = (SELECT CHECKSUM_AGG(CHECKSUM(contador_id, horas_acumuladas, activo, ciclo_numero)) FROM dbo.ContadoresCicloMotor);
DECLARE @b_au INT = (SELECT COUNT(*) FROM dbo.Auditoria);
DECLARE @b_au_ck INT = (SELECT CHECKSUM_AGG(CHECKSUM(auditoria_id, accion, resultado)) FROM dbo.Auditoria);
DECLARE @b_ri INT = (SELECT COUNT(*) FROM dbo.ResultadosIndividuales);
DECLARE @b_ri_ck INT = (SELECT CHECKSUM_AGG(CHECKSUM(motor_id, tipo_resultado, valor, is_current)) FROM dbo.ResultadosIndividuales);
DECLARE @b_li INT = (SELECT COUNT(*) FROM dbo.LecturasInversor5min);
DECLARE @b_eh INT = (SELECT COUNT(*) FROM dbo.EquipoMotorHistorial);
DECLARE @b_eh_ck INT = (SELECT CHECKSUM_AGG(CHECKSUM(historial_id, fecha_inicio, ISNULL(fecha_fin, '19000101'))) FROM dbo.EquipoMotorHistorial);
DECLARE @listo BIT;

IF OBJECT_ID(N'dbo.sp_vx_contador_ciclo_inicial', N'P') IS NULL
BEGIN
    INSERT @r (n, st, d) VALUES (N'0a) Existe dbo.sp_vx_contador_ciclo_inicial', 'FALLO', N'El procedimiento no esta instalado: el guion 43 lo instala antes de correr estas pruebas.');
    SET @listo = 0;
END
ELSE
BEGIN
    INSERT @r (n, st, d) VALUES (N'0a) Existe dbo.sp_vx_contador_ciclo_inicial', 'OK', NULL);
    SET @listo = CASE WHEN @adm IS NOT NULL AND @op IS NOT NULL
                       AND (SELECT COUNT(*) FROM @sint WHERE id IS NOT NULL) = 6
                       AND @m153 IS NOT NULL AND @m154 IS NOT NULL AND @m156 IS NOT NULL AND @m157a IS NOT NULL AND @m157b IS NOT NULL
                       AND @m158 IS NOT NULL AND @m160 IS NOT NULL AND @m157a <> @m157b
                       AND (SELECT COUNT(*) FROM dbo.EquipoMotorHistorial WHERE equipo_id = @e157 AND fecha_fin IS NULL) = 2
                       AND (SELECT COUNT(*) FROM dbo.EquipoMotorHistorial WHERE equipo_id IN (@e153, @e154, @e156, @e158, @e160) AND fecha_fin IS NULL) = 5
                       AND NOT EXISTS (SELECT 1 FROM dbo.LecturasInversor5min WHERE instante >= '2027-01-01')
                       AND NOT EXISTS (SELECT 1 FROM dbo.LecturasInversor5min WHERE equipo_num IN (153, 154, 156, 157, 158, 160))
                       AND NOT EXISTS (SELECT 1 FROM dbo.ContadoresCicloMotor WHERE equipo_id IN (SELECT id FROM @sint) OR motor_id IN (@m153, @m154, @m156, @m157a, @m157b, @m158, @m160))
                       AND NOT EXISTS (SELECT 1 FROM dbo.ResultadosIndividuales WHERE equipo_id IN (SELECT id FROM @sint) OR motor_id IN (@m153, @m154, @m157a, @m157b))
                      THEN 1 ELSE 0 END;
END
INSERT @r (n, st, d) VALUES (N'0b) Datos limpios: actores admin y tecnico.operativo1; 6 CEROS sinteticos (157 con 2 motores, el resto con 1); sin lecturas reales ni de 2027, sin contadores ni resultados. Si FALLO se omiten los grupos 1 a 5',
    CASE WHEN @listo = 1 THEN 'OK' ELSE 'FALLO' END,
    CONCAT(N'actores ', CASE WHEN @adm IS NOT NULL THEN 1 ELSE 0 END, CASE WHEN @op IS NOT NULL THEN 1 ELSE 0 END, N'; CEROS ', (SELECT COUNT(*) FROM @sint WHERE id IS NOT NULL), N'/6; lecturas >= 2027: ',
           (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE instante >= '2027-01-01'), N'; contadores de los CEROS: ', (SELECT COUNT(*) FROM dbo.ContadoresCicloMotor WHERE equipo_id IN (SELECT id FROM @sint))));

-- ---------- 1a) Crea ciclo 1 con todos sus campos (fecha_inicio valida) ----------
IF @listo = 1
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;
        ;WITH n AS (SELECT TOP (24) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-10T07:00:00'), 22, 166, 153, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;
        SELECT @a0 = COUNT(*) FROM dbo.Auditoria WHERE accion = 'CONTADOR_CICLO_INICIAL' AND resultado <> 'DENEGADO';
        DELETE @t;
        INSERT @t EXEC dbo.sp_vx_contador_ciclo_inicial @equipo_id = @e153, @registrado_por = @adm, @motivo = NULL, @origen = 'MANUAL', @ip_origen = '127.0.0.1';
        SELECT @x = COUNT(*) FROM @t;
        SELECT @ok = CASE WHEN COUNT(*) = 1 AND MAX(CASE WHEN equipo_id = @e153 AND motor_id = @m153 AND ciclo_numero = 1 AND inicio_ciclo = '2026-07-01T00:00:00'
                                                           AND horas_acumuladas = 0 AND motivo_inicio = N'Ciclo inicial: puesta en servicio' AND activo = 1 AND creado = 1 AND contador_id IS NOT NULL
                                                      THEN 1 ELSE 0 END) = 1 THEN 1 ELSE 0 END FROM @t;
        INSERT @r (n, st, d) SELECT N'1a) Crea el ciclo 1 (motivo por defecto, fecha_inicio valida): 1 fila con equipo, motor, ciclo 1, inicio = fecha_inicio del motor (01/07/2026), 0 h, motivo por defecto, activo 1, creado 1',
            CASE WHEN @x = 1 AND @ok = 1 THEN 'OK' ELSE 'FALLO' END,
            CONCAT(N'esperado 1 fila ok; filas ', @x, N', ciclo ', t.ciclo_numero, N', inicio ', CONVERT(VARCHAR(19), t.inicio_ciclo, 120), N', horas ', t.horas_acumuladas, N', motivo [', t.motivo_inicio, N'], activo ', t.activo, N', creado ', t.creado, N', motor ok ', CASE WHEN t.motor_id = @m153 THEN 1 ELSE 0 END)
            FROM (SELECT COUNT(*) AS c) q LEFT JOIN @t t ON 1 = 1;
        SELECT @y = COUNT(*) FROM dbo.ContadoresCicloMotor WHERE equipo_id = @e153 AND motor_id = @m153 AND ciclo_numero = 1 AND horas_acumuladas = 0 AND activo = 1 AND reiniciado_por IS NULL AND fin_ciclo IS NULL
                                                             AND motivo_inicio = N'Ciclo inicial: puesta en servicio' AND inicio_ciclo = '2026-07-01T00:00:00' AND contador_id = (SELECT MAX(contador_id) FROM @t);
        SELECT @z = COUNT(*) FROM dbo.ContadoresCicloMotor WHERE equipo_id = @e153;
        INSERT @r (n, st, d) VALUES (N'1b) La fila escrita en ContadoresCicloMotor coincide (reiniciado_por NULL, fin_ciclo NULL) y es la unica del CERO',
            CASE WHEN @y = 1 AND @z = 1 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 1 y 1 obtenido ', @y, N' y ', @z));
        SELECT @x = COUNT(*) - @a0 FROM dbo.Auditoria WHERE accion = 'CONTADOR_CICLO_INICIAL' AND resultado <> 'DENEGADO';
        SELECT @y = COUNT(*) FROM dbo.Auditoria WHERE accion = 'CONTADOR_CICLO_INICIAL' AND resultado <> 'DENEGADO' AND usuario_id = @adm;
        INSERT @r (n, st, d) VALUES (N'1c) Audita CONTADOR_CICLO_INICIAL una sola vez al crear, a nombre del actor', CASE WHEN @x = 1 AND @y >= 1 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado +1 auditoria obtenido +', @x, N'; del actor ', @y));
        ROLLBACK TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT @r (n, st, d) VALUES (N'1a-1c) Crear ciclo 1: el grupo corre sin error', 'FALLO', CONCAT(N'ERROR ', ERROR_NUMBER(), N' en linea ', ERROR_LINE(), N': ', ERROR_MESSAGE()));
    END CATCH
END

-- ---------- 1d) fecha_inicio posterior a la primera lectura, origen MINADO y motivo propio ----------
IF @listo = 1
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;
        UPDATE dbo.EquipoMotorHistorial SET fecha_inicio = '2027-03-01T00:00:00' WHERE equipo_id = @e158 AND motor_id = @m158 AND fecha_fin IS NULL;
        ;WITH n AS (SELECT TOP (12) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-10T08:00:00'), 30, 174, 158, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;
        SELECT @a0 = COUNT(*) FROM dbo.Auditoria WHERE accion = 'CONTADOR_CICLO_INICIAL' AND resultado <> 'DENEGADO';
        DELETE @t;
        INSERT @t EXEC dbo.sp_vx_contador_ciclo_inicial @equipo_id = @e158, @registrado_por = @adm, @motivo = N'Prueba QA minado', @origen = 'MINADO', @ip_origen = NULL;
        SELECT @x = COUNT(*), @t1 = MAX(inicio_ciclo) FROM @t WHERE equipo_id = @e158 AND motor_id = @m158 AND ciclo_numero = 1 AND horas_acumuladas = 0 AND activo = 1 AND creado = 1 AND motivo_inicio = N'Prueba QA minado';
        INSERT @r (n, st, d) VALUES (N'1d) fecha_inicio (01/03/2027) posterior a la primera lectura (10/01/2027 08:00): inicio_ciclo = primera lectura - 1 s; origen MINADO y motivo propio respetado',
            CASE WHEN @x = 1 AND @t1 = '2027-01-10T07:59:59' THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 1 fila con inicio 2027-01-10 07:59:59 obtenido ', @x, N' con ', CONVERT(VARCHAR(23), @t1, 121)));
        SELECT @x = COUNT(*) FROM dbo.ContadoresCicloMotor WHERE equipo_id = @e158 AND inicio_ciclo = '2027-01-10T07:59:59' AND activo = 1 AND motivo_inicio = N'Prueba QA minado';
        SELECT @y = COUNT(*) - @a0 FROM dbo.Auditoria WHERE accion = 'CONTADOR_CICLO_INICIAL' AND resultado <> 'DENEGADO';
        INSERT @r (n, st, d) VALUES (N'1e) Con origen MINADO tambien queda la fila escrita y una auditoria', CASE WHEN @x = 1 AND @y = 1 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 1 fila y +1 auditoria obtenido ', @x, N' y +', @y));
        ROLLBACK TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT @r (n, st, d) VALUES (N'1d-1e) fecha_inicio posterior: el grupo corre sin error', 'FALLO', CONCAT(N'ERROR ', ERROR_NUMBER(), N' en linea ', ERROR_LINE(), N': ', ERROR_MESSAGE()));
    END CATCH
END

-- ---------- 1f) CERO con dos motores vigentes: el de menor funcion_motor_id ----------
IF @listo = 1
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;
        ;WITH n AS (SELECT TOP (12) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-10T08:00:00'), 32, 176, 157, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;
        DELETE @t;
        INSERT @t EXEC dbo.sp_vx_contador_ciclo_inicial @equipo_id = @e157, @registrado_por = @adm, @motivo = NULL, @origen = 'MANUAL', @ip_origen = NULL;
        SELECT @x = COUNT(*) FROM @t WHERE motor_id = @m157a AND creado = 1 AND ciclo_numero = 1;
        SELECT @y = COUNT(*) FROM dbo.ContadoresCicloMotor WHERE equipo_id = @e157;
        INSERT @r (n, st, d) VALUES (N'1f) CERO con 2 motores vigentes: el contador se abre para el de menor funcion_motor_id y es el unico del CERO',
            CASE WHEN @x = 1 AND @y = 1 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 1 fila del motor de funcion menor y 1 contador obtenido ', @x, N' y ', @y));
        ROLLBACK TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT @r (n, st, d) VALUES (N'1f) CERO con 2 motores: el grupo corre sin error', 'FALLO', CONCAT(N'ERROR ', ERROR_NUMBER(), N' en linea ', ERROR_LINE(), N': ', ERROR_MESSAGE()));
    END CATCH
END

-- ---------- 2) Idempotencia ----------
IF @listo = 1
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;
        ;WITH n AS (SELECT TOP (24) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-10T07:00:00'), 22, 166, 153, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;
        DELETE @t;
        INSERT @t EXEC dbo.sp_vx_contador_ciclo_inicial @equipo_id = @e153, @registrado_por = @adm, @motivo = NULL, @origen = 'MANUAL', @ip_origen = NULL;
        SELECT @id1 = MAX(contador_id) FROM @t WHERE creado = 1;
        SELECT @a0 = COUNT(*) FROM dbo.Auditoria WHERE accion = 'CONTADOR_CICLO_INICIAL' AND resultado <> 'DENEGADO';
        SELECT @c0 = COUNT(*) FROM dbo.ContadoresCicloMotor;
        DELETE @t;
        INSERT @t EXEC dbo.sp_vx_contador_ciclo_inicial @equipo_id = @e153, @registrado_por = @adm, @motivo = NULL, @origen = 'MANUAL', @ip_origen = NULL;
        SELECT @x = COUNT(*) FROM @t WHERE creado = 0 AND contador_id = @id1 AND equipo_id = @e153 AND motor_id = @m153 AND ciclo_numero = 1 AND activo = 1 AND horas_acumuladas = 0;
        INSERT @r (n, st, d) VALUES (N'2a) 2.a llamada: devuelve 1 fila con creado = 0 y el mismo contador_id', CASE WHEN @id1 IS NOT NULL AND @x = 1 AND (SELECT COUNT(*) FROM @t) = 1 THEN 'OK' ELSE 'FALLO' END,
            CONCAT(N'esperado 1 fila creado 0 del contador de la 1.a llamada obtenido ', @x, N' (filas ', (SELECT COUNT(*) FROM @t), N')'));
        SELECT @y = COUNT(*) - @a0 FROM dbo.Auditoria WHERE accion = 'CONTADOR_CICLO_INICIAL' AND resultado <> 'DENEGADO';
        SELECT @z = COUNT(*) - @c0 FROM dbo.ContadoresCicloMotor;
        INSERT @r (n, st, d) VALUES (N'2b) 2.a llamada: no agrega fila a ContadoresCicloMotor ni auditoria', CASE WHEN @y = 0 AND @z = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 0 y 0 obtenido ', @y, N' y ', @z));
        ROLLBACK TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT @r (n, st, d) VALUES (N'2a-2b) Idempotencia: el grupo corre sin error', 'FALLO', CONCAT(N'ERROR ', ERROR_NUMBER(), N' en linea ', ERROR_LINE(), N': ', ERROR_MESSAGE()));
    END CATCH
END

IF @listo = 1
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;
        ;WITH n AS (SELECT TOP (12) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-10T08:00:00'), 32, 176, 157, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;
        -- contador activo preexistente del segundo motor (ciclo 5, 7,5 h): no se crea otro para el motor de funcion 1
        SET @id1 = NEWID();
        INSERT dbo.ContadoresCicloMotor (contador_id, motor_id, equipo_id, ciclo_numero, inicio_ciclo, horas_acumuladas, activo, motivo_inicio)
        VALUES (@id1, @m157b, @e157, 5, '2027-01-02T00:00:00', 7.5, 1, N'QA V043 previo');
        SELECT @a0 = COUNT(*) FROM dbo.Auditoria WHERE accion = 'CONTADOR_CICLO_INICIAL' AND resultado <> 'DENEGADO';
        SELECT @c0 = COUNT(*) FROM dbo.ContadoresCicloMotor;
        DELETE @t;
        INSERT @t EXEC dbo.sp_vx_contador_ciclo_inicial @equipo_id = @e157, @registrado_por = @adm, @motivo = NULL, @origen = 'MANUAL', @ip_origen = NULL;
        SELECT @x = COUNT(*) FROM @t WHERE creado = 0 AND contador_id = @id1 AND motor_id = @m157b AND ciclo_numero = 5 AND horas_acumuladas = 7.5 AND activo = 1 AND motivo_inicio = N'QA V043 previo';
        INSERT @r (n, st, d) VALUES (N'2c) CERO con contador activo (de otro motor, ciclo 5, 7,5 h): devuelve ese contador con creado = 0', CASE WHEN @x = 1 AND (SELECT COUNT(*) FROM @t) = 1 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 1 obtenido ', @x, N' (filas ', (SELECT COUNT(*) FROM @t), N')'));
        SELECT @y = COUNT(*) - @a0 FROM dbo.Auditoria WHERE accion = 'CONTADOR_CICLO_INICIAL' AND resultado <> 'DENEGADO';
        SELECT @z = COUNT(*) - @c0 FROM dbo.ContadoresCicloMotor;
        SELECT @x = COUNT(*) FROM dbo.ContadoresCicloMotor WHERE contador_id = @id1 AND ciclo_numero = 5 AND horas_acumuladas = 7.5 AND activo = 1 AND motor_id = @m157b AND inicio_ciclo = '2027-01-02T00:00:00';
        INSERT @r (n, st, d) VALUES (N'2d) El contador preexistente no cambia y no se escribe fila ni auditoria nuevas', CASE WHEN @x = 1 AND @y = 0 AND @z = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 1/0/0 obtenido ', @x, N'/', @y, N'/', @z));
        ROLLBACK TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT @r (n, st, d) VALUES (N'2c-2d) Contador activo preexistente: el grupo corre sin error', 'FALLO', CONCAT(N'ERROR ', ERROR_NUMBER(), N' en linea ', ERROR_LINE(), N': ', ERROR_MESSAGE()));
    END CATCH
END

-- ---------- 3) Errores (una transaccion por caso) ----------
-- 3a) 50400 motivo vacio
IF @listo = 1
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;
        ;WITH n AS (SELECT TOP (12) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-10T08:00:00'), 22, 166, 153, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;
        SELECT @a0 = COUNT(*) FROM dbo.Auditoria WHERE accion = 'CONTADOR_CICLO_INICIAL' AND resultado <> 'DENEGADO';
        SELECT @c0 = COUNT(*) FROM dbo.ContadoresCicloMotor;
        SET @en = NULL; SET @em = NULL;
        BEGIN TRY EXEC dbo.sp_vx_contador_ciclo_inicial @equipo_id = @e153, @registrado_por = @adm, @motivo = N'', @origen = 'MANUAL', @ip_origen = NULL; END TRY
        BEGIN CATCH SET @en = ERROR_NUMBER(); SET @em = LEFT(ERROR_MESSAGE(), 150); END CATCH
        SELECT @y = COUNT(*) - @a0 FROM dbo.Auditoria WHERE accion = 'CONTADOR_CICLO_INICIAL' AND resultado <> 'DENEGADO';
        SELECT @z = COUNT(*) - @c0 FROM dbo.ContadoresCicloMotor;
        INSERT @r (n, st, d) VALUES (N'3a) @motivo vacio => 50400 y no escribe', CASE WHEN @en = 50400 AND @y = 0 AND @z = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 50400/0/0 obtenido ', ISNULL(CAST(@en AS NVARCHAR(10)), N'sin error'), N'/', @y, N'/', @z, N' ', ISNULL(@em, N'')));
        ROLLBACK TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT @r (n, st, d) VALUES (N'3a) 50400 motivo vacio: el caso corre sin error propio', 'FALLO', CONCAT(N'ERROR ', ERROR_NUMBER(), N' en linea ', ERROR_LINE(), N': ', ERROR_MESSAGE()));
    END CATCH
END
-- 3b) 50400 origen invalido
IF @listo = 1
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;
        ;WITH n AS (SELECT TOP (12) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-10T08:00:00'), 22, 166, 153, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;
        SELECT @a0 = COUNT(*) FROM dbo.Auditoria WHERE accion = 'CONTADOR_CICLO_INICIAL' AND resultado <> 'DENEGADO';
        SELECT @c0 = COUNT(*) FROM dbo.ContadoresCicloMotor;
        SET @en = NULL; SET @em = NULL;
        BEGIN TRY EXEC dbo.sp_vx_contador_ciclo_inicial @equipo_id = @e153, @registrado_por = @adm, @motivo = N'QA', @origen = 'OTRO', @ip_origen = NULL; END TRY
        BEGIN CATCH SET @en = ERROR_NUMBER(); SET @em = LEFT(ERROR_MESSAGE(), 150); END CATCH
        SELECT @y = COUNT(*) - @a0 FROM dbo.Auditoria WHERE accion = 'CONTADOR_CICLO_INICIAL' AND resultado <> 'DENEGADO';
        SELECT @z = COUNT(*) - @c0 FROM dbo.ContadoresCicloMotor;
        INSERT @r (n, st, d) VALUES (N'3b) @origen invalido => 50400 y no escribe', CASE WHEN @en = 50400 AND @y = 0 AND @z = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 50400/0/0 obtenido ', ISNULL(CAST(@en AS NVARCHAR(10)), N'sin error'), N'/', @y, N'/', @z, N' ', ISNULL(@em, N'')));
        ROLLBACK TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT @r (n, st, d) VALUES (N'3b) 50400 origen invalido: el caso corre sin error propio', 'FALLO', CONCAT(N'ERROR ', ERROR_NUMBER(), N' en linea ', ERROR_LINE(), N': ', ERROR_MESSAGE()));
    END CATCH
END
-- 3c) 50403 rol sin permiso; 3d) 50403 actor inexistente
IF @listo = 1
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;
        ;WITH n AS (SELECT TOP (12) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-10T08:00:00'), 22, 166, 153, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;
        SELECT @a0 = COUNT(*) FROM dbo.Auditoria WHERE accion = 'CONTADOR_CICLO_INICIAL' AND resultado <> 'DENEGADO';
        SELECT @c0 = COUNT(*) FROM dbo.ContadoresCicloMotor;
        SET @en = NULL; SET @em = NULL;
        BEGIN TRY EXEC dbo.sp_vx_contador_ciclo_inicial @equipo_id = @e153, @registrado_por = @op, @motivo = N'QA', @origen = 'MANUAL', @ip_origen = NULL; END TRY
        BEGIN CATCH SET @en = ERROR_NUMBER(); SET @em = LEFT(ERROR_MESSAGE(), 150); END CATCH
        SELECT @y = COUNT(*) - @a0 FROM dbo.Auditoria WHERE accion = 'CONTADOR_CICLO_INICIAL' AND resultado <> 'DENEGADO';
        SELECT @z = COUNT(*) - @c0 FROM dbo.ContadoresCicloMotor;
        INSERT @r (n, st, d) VALUES (N'3c) Rol sin permiso (TECNICO_OPERATIVO) => 50403, sin contador ni auditoria de creacion', CASE WHEN @en = 50403 AND @y = 0 AND @z = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 50403/0/0 obtenido ', ISNULL(CAST(@en AS NVARCHAR(10)), N'sin error'), N'/', @y, N'/', @z, N' ', ISNULL(@em, N'')));
        ROLLBACK TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT @r (n, st, d) VALUES (N'3c) 50403 rol sin permiso: el caso corre sin error propio', 'FALLO', CONCAT(N'ERROR ', ERROR_NUMBER(), N' en linea ', ERROR_LINE(), N': ', ERROR_MESSAGE()));
    END CATCH
    BEGIN TRY
        BEGIN TRANSACTION;
        ;WITH n AS (SELECT TOP (12) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-10T08:00:00'), 22, 166, 153, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;
        SELECT @c0 = COUNT(*) FROM dbo.ContadoresCicloMotor;
        SET @en = NULL; SET @em = NULL;
        BEGIN TRY EXEC dbo.sp_vx_contador_ciclo_inicial @equipo_id = @e153, @registrado_por = '00000000-0000-0000-0000-00000000DEAD', @motivo = N'QA', @origen = 'MANUAL', @ip_origen = NULL; END TRY
        BEGIN CATCH SET @en = ERROR_NUMBER(); SET @em = LEFT(ERROR_MESSAGE(), 150); END CATCH
        SELECT @z = COUNT(*) - @c0 FROM dbo.ContadoresCicloMotor;
        INSERT @r (n, st, d) VALUES (N'3d) Actor inexistente => 50403 y no escribe', CASE WHEN @en = 50403 AND @z = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 50403/0 obtenido ', ISNULL(CAST(@en AS NVARCHAR(10)), N'sin error'), N'/', @z, N' ', ISNULL(@em, N'')));
        ROLLBACK TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT @r (n, st, d) VALUES (N'3d) 50403 actor inexistente: el caso corre sin error propio', 'FALLO', CONCAT(N'ERROR ', ERROR_NUMBER(), N' en linea ', ERROR_LINE(), N': ', ERROR_MESSAGE()));
    END CATCH
END
-- 3e) 50404 CERO inexistente; 3f) sin motor vigente; 3g) sin lecturas
IF @listo = 1
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;
        SELECT @c0 = COUNT(*) FROM dbo.ContadoresCicloMotor;
        SET @en = NULL; SET @em = NULL;
        BEGIN TRY EXEC dbo.sp_vx_contador_ciclo_inicial @equipo_id = '00000000-0000-0000-0000-00000000BEEF', @registrado_por = @adm, @motivo = N'QA', @origen = 'MANUAL', @ip_origen = NULL; END TRY
        BEGIN CATCH SET @en = ERROR_NUMBER(); SET @em = LEFT(ERROR_MESSAGE(), 150); END CATCH
        SELECT @z = COUNT(*) - @c0 FROM dbo.ContadoresCicloMotor;
        INSERT @r (n, st, d) VALUES (N'3e) CERO inexistente => 50404 y no escribe', CASE WHEN @en = 50404 AND @z = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 50404/0 obtenido ', ISNULL(CAST(@en AS NVARCHAR(10)), N'sin error'), N'/', @z, N' ', ISNULL(@em, N'')));
        ROLLBACK TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT @r (n, st, d) VALUES (N'3e) 50404 CERO inexistente: el caso corre sin error propio', 'FALLO', CONCAT(N'ERROR ', ERROR_NUMBER(), N' en linea ', ERROR_LINE(), N': ', ERROR_MESSAGE()));
    END CATCH
    BEGIN TRY
        BEGIN TRANSACTION;
        UPDATE dbo.EquipoMotorHistorial SET fecha_fin = '2026-12-31T00:00:00' WHERE equipo_id = @e160 AND fecha_fin IS NULL;
        ;WITH n AS (SELECT TOP (6) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-10T09:00:00'), 35, 179, 160, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;
        SELECT @c0 = COUNT(*) FROM dbo.ContadoresCicloMotor;
        SET @en = NULL; SET @em = NULL;
        BEGIN TRY EXEC dbo.sp_vx_contador_ciclo_inicial @equipo_id = @e160, @registrado_por = @adm, @motivo = N'QA', @origen = 'MANUAL', @ip_origen = NULL; END TRY
        BEGIN CATCH SET @en = ERROR_NUMBER(); SET @em = LEFT(ERROR_MESSAGE(), 150); END CATCH
        SELECT @z = COUNT(*) - @c0 FROM dbo.ContadoresCicloMotor;
        INSERT @r (n, st, d) VALUES (N'3f) CERO sin motor vigente (fecha_fin puesta) pero con lecturas => 50404 y no escribe', CASE WHEN @en = 50404 AND @z = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 50404/0 obtenido ', ISNULL(CAST(@en AS NVARCHAR(10)), N'sin error'), N'/', @z, N' ', ISNULL(@em, N'')));
        ROLLBACK TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT @r (n, st, d) VALUES (N'3f) 50404 sin motor vigente: el caso corre sin error propio', 'FALLO', CONCAT(N'ERROR ', ERROR_NUMBER(), N' en linea ', ERROR_LINE(), N': ', ERROR_MESSAGE()));
    END CATCH
    BEGIN TRY
        BEGIN TRANSACTION;
        SELECT @c0 = COUNT(*) FROM dbo.ContadoresCicloMotor;
        SET @en = NULL; SET @em = NULL;
        BEGIN TRY EXEC dbo.sp_vx_contador_ciclo_inicial @equipo_id = @e156, @registrado_por = @adm, @motivo = N'QA', @origen = 'MANUAL', @ip_origen = NULL; END TRY
        BEGIN CATCH SET @en = ERROR_NUMBER(); SET @em = LEFT(ERROR_MESSAGE(), 150); END CATCH
        SELECT @z = COUNT(*) - @c0 FROM dbo.ContadoresCicloMotor;
        INSERT @r (n, st, d) VALUES (N'3g) CERO con motor vigente pero sin lecturas => 50404 y no escribe', CASE WHEN @en = 50404 AND @z = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 50404/0 obtenido ', ISNULL(CAST(@en AS NVARCHAR(10)), N'sin error'), N'/', @z, N' ', ISNULL(@em, N'')));
        ROLLBACK TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT @r (n, st, d) VALUES (N'3g) 50404 sin lecturas: el caso corre sin error propio', 'FALLO', CONCAT(N'ERROR ', ERROR_NUMBER(), N' en linea ', ERROR_LINE(), N': ', ERROR_MESSAGE()));
    END CATCH
END
-- 3h) 50409 el CERO ya tuvo ciclos y ninguno activo; 3i) su motor ya tiene contador activo en otro CERO (+ 4b: el error no deshace la transaccion del llamador)
IF @listo = 1
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;
        ;WITH n AS (SELECT TOP (12) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-10T08:00:00'), 22, 166, 153, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;
        INSERT dbo.ContadoresCicloMotor (motor_id, equipo_id, ciclo_numero, inicio_ciclo, fin_ciclo, horas_acumuladas, activo, motivo_inicio)
        VALUES (@m153, @e153, 1, '2027-01-01T00:00:00', '2027-01-09T00:00:00', 12.5, 0, N'QA V043 cerrado');
        SELECT @a0 = COUNT(*) FROM dbo.Auditoria WHERE accion = 'CONTADOR_CICLO_INICIAL' AND resultado <> 'DENEGADO';
        SELECT @c0 = COUNT(*) FROM dbo.ContadoresCicloMotor;
        SET @en = NULL; SET @em = NULL;
        BEGIN TRY EXEC dbo.sp_vx_contador_ciclo_inicial @equipo_id = @e153, @registrado_por = @adm, @motivo = N'QA', @origen = 'MANUAL', @ip_origen = NULL; END TRY
        BEGIN CATCH SET @en = ERROR_NUMBER(); SET @em = LEFT(ERROR_MESSAGE(), 150); END CATCH
        SELECT @y = COUNT(*) - @a0 FROM dbo.Auditoria WHERE accion = 'CONTADOR_CICLO_INICIAL' AND resultado <> 'DENEGADO';
        SELECT @z = COUNT(*) - @c0 FROM dbo.ContadoresCicloMotor;
        INSERT @r (n, st, d) VALUES (N'3h) CERO que ya tuvo ciclos y ninguno activo => 50409, sin contador ni auditoria nuevos', CASE WHEN @en = 50409 AND @y = 0 AND @z = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 50409/0/0 obtenido ', ISNULL(CAST(@en AS NVARCHAR(10)), N'sin error'), N'/', @y, N'/', @z, N' ', ISNULL(@em, N'')));
        -- 4b) el error no deshizo la transaccion del llamador: su fila de preparacion sigue visible y la transaccion sigue abierta
        SELECT @x = COUNT(*) FROM dbo.ContadoresCicloMotor WHERE motor_id = @m153 AND motivo_inicio = N'QA V043 cerrado';
        INSERT @r (n, st, d) VALUES (N'4b) Un error del procedimiento (50409) no deshace la transaccion del llamador: sigue abierta y su preparacion sigue visible', CASE WHEN @@TRANCOUNT >= 1 AND @x = 1 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado trancount>=1 y 1 fila obtenido ', @@TRANCOUNT, N' y ', @x));
        ROLLBACK TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT @r (n, st, d) VALUES (N'3h) 50409 sin ciclo activo: el caso corre sin error propio', 'FALLO', CONCAT(N'ERROR ', ERROR_NUMBER(), N' en linea ', ERROR_LINE(), N': ', ERROR_MESSAGE()));
    END CATCH
    BEGIN TRY
        BEGIN TRANSACTION;
        ;WITH n AS (SELECT TOP (12) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-10T08:00:00'), 22, 166, 153, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;
        -- el motor del 153 ya tiene contador activo, pero en el CERO 154
        INSERT dbo.ContadoresCicloMotor (motor_id, equipo_id, ciclo_numero, inicio_ciclo, horas_acumuladas, activo, motivo_inicio)
        VALUES (@m153, @e154, 1, '2027-01-01T00:00:00', 0, 1, N'QA V043 motor en otro CERO');
        SELECT @a0 = COUNT(*) FROM dbo.Auditoria WHERE accion = 'CONTADOR_CICLO_INICIAL' AND resultado <> 'DENEGADO';
        SELECT @c0 = COUNT(*) FROM dbo.ContadoresCicloMotor;
        SET @en = NULL; SET @em = NULL;
        BEGIN TRY EXEC dbo.sp_vx_contador_ciclo_inicial @equipo_id = @e153, @registrado_por = @adm, @motivo = N'QA', @origen = 'MANUAL', @ip_origen = NULL; END TRY
        BEGIN CATCH SET @en = ERROR_NUMBER(); SET @em = LEFT(ERROR_MESSAGE(), 150); END CATCH
        SELECT @y = COUNT(*) - @a0 FROM dbo.Auditoria WHERE accion = 'CONTADOR_CICLO_INICIAL' AND resultado <> 'DENEGADO';
        SELECT @z = COUNT(*) - @c0 FROM dbo.ContadoresCicloMotor;
        INSERT @r (n, st, d) VALUES (N'3i) Motor del CERO con contador activo en otro CERO => 50409, sin contador ni auditoria nuevos', CASE WHEN @en = 50409 AND @y = 0 AND @z = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 50409/0/0 obtenido ', ISNULL(CAST(@en AS NVARCHAR(10)), N'sin error'), N'/', @y, N'/', @z, N' ', ISNULL(@em, N'')));
        ROLLBACK TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT @r (n, st, d) VALUES (N'3i) 50409 motor en otro CERO: el caso corre sin error propio', 'FALLO', CONCAT(N'ERROR ', ERROR_NUMBER(), N' en linea ', ERROR_LINE(), N': ', ERROR_MESSAGE()));
    END CATCH
END

-- ---------- 4a) Dentro de una transaccion externa no hace COMMIT ----------
IF @listo = 1
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;
        BEGIN TRANSACTION;   -- transaccion anidada del llamador: @@TRANCOUNT = 2
        ;WITH n AS (SELECT TOP (12) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-10T08:00:00'), 22, 166, 153, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;
        SET @tc0 = @@TRANCOUNT;
        DELETE @t;
        INSERT @t EXEC dbo.sp_vx_contador_ciclo_inicial @equipo_id = @e153, @registrado_por = @adm, @motivo = NULL, @origen = 'MANUAL', @ip_origen = NULL;
        SET @tc1 = @@TRANCOUNT;
        SELECT @x = COUNT(*) FROM @t WHERE creado = 1;
        INSERT @r (n, st, d) VALUES (N'4a) Con una transaccion abierta (@@TRANCOUNT = 2) crea el ciclo y no hace COMMIT ni ROLLBACK: @@TRANCOUNT igual tras la llamada',
            CASE WHEN @tc0 = 2 AND @tc1 = @tc0 AND @x = 1 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado trancount 2 -> 2 y creado 1 obtenido ', @tc0, N' -> ', @tc1, N' y creado ', @x));
        ROLLBACK TRANSACTION;   -- revierte todas las anidadas
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT @r (n, st, d) VALUES (N'4a) Transaccion externa: el grupo corre sin error', 'FALLO', CONCAT(N'ERROR ', ERROR_NUMBER(), N' en linea ', ERROR_LINE(), N': ', ERROR_MESSAGE()));
    END CATCH
END

-- ---------- 5a) Integracion con el recalculo: CERO simple (1 h) ----------
IF @listo = 1
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;
        UPDATE dbo.EquipoMotorHistorial SET fecha_inicio = '2027-01-10T07:57:00' WHERE equipo_id = @e153 AND motor_id = @m153 AND fecha_fin IS NULL;
        -- [Opus 10/12] lecturas desde 08:00 (antes 07:00: con la 1.a lectura anterior a fecha_inicio el contrato fija inicio = 06:59:59 y daba 2 h)
        ;WITH n AS (SELECT TOP (12) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-10T08:00:00'), 22, 166, 153, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;
        DELETE @t;
        INSERT @t EXEC dbo.sp_vx_contador_ciclo_inicial @equipo_id = @e153, @registrado_por = @adm, @motivo = NULL, @origen = 'MANUAL', @ip_origen = NULL;
        SELECT @x = COUNT(*) FROM @t WHERE creado = 1 AND inicio_ciclo = '2027-01-10T07:57:00' AND horas_acumuladas = 0;
        EXEC dbo.sp_vx_resultados_individuales_recalcular @equipo_id = @e153, @hasta = '2027-01-20T00:00:00', @silencioso = 1;
        SELECT @v = MAX(valor), @nv = COUNT(*) FROM dbo.ResultadosIndividuales WHERE motor_id = @m153 AND tipo_resultado = 'HORAS_CICLO' AND is_current = 1;
        SELECT @w = MAX(horas_acumuladas), @nw = COUNT(*) FROM dbo.ContadoresCicloMotor WHERE motor_id = @m153 AND equipo_id = @e153 AND activo = 1;
        INSERT @r (n, st, d) VALUES (N'5a) Integracion CERO simple: contador creado (inicio 07:57, 0 h); tras el recalculo HORAS_CICLO = 1 h (lecturas 08:00-08:55) y horas_acumuladas del contador activo = ese valor',
            CASE WHEN @x = 1 AND @nv = 1 AND @nw = 1 AND @v = 1.000000 AND ABS(@w - @v) < 0.0001 THEN 'OK' ELSE 'FALLO' END,
            CONCAT(N'creado ok ', @x, N'; HORAS_CICLO(', @nv, N')=', @v, N' horas_acumuladas(', @nw, N')=', @w, N' esperado ambos 1'));
        ROLLBACK TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT @r (n, st, d) VALUES (N'5a) Integracion CERO simple: el grupo corre sin error', 'FALLO', CONCAT(N'ERROR ', ERROR_NUMBER(), N' en linea ', ERROR_LINE(), N': ', ERROR_MESSAGE()));
    END CATCH
END

-- ---------- 5b) Integracion con el recalculo: CERO doble (1 h de reloj, no 2 h) ----------
IF @listo = 1
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;
        UPDATE dbo.EquipoMotorHistorial SET fecha_inicio = '2027-01-12T00:00:00' WHERE equipo_id = @e154 AND motor_id = @m154 AND fecha_fin IS NULL;
        -- dos tomas/inversores (22/166 y 26/170) en los mismos 12 instantes de 08:00 a 08:55
        ;WITH n AS (SELECT TOP (12) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-12T08:00:00'), 22, 166, 154, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n
        UNION ALL
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-12T08:00:00'), 26, 170, 154, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;
        DELETE @t;
        INSERT @t EXEC dbo.sp_vx_contador_ciclo_inicial @equipo_id = @e154, @registrado_por = @adm, @motivo = NULL, @origen = 'MANUAL', @ip_origen = NULL;
        SELECT @x = COUNT(*) FROM @t WHERE creado = 1 AND inicio_ciclo = '2027-01-12T00:00:00' AND horas_acumuladas = 0;
        EXEC dbo.sp_vx_resultados_individuales_recalcular @equipo_id = @e154, @hasta = '2027-01-20T00:00:00', @silencioso = 1;
        SELECT @v = MAX(valor), @nv = COUNT(*) FROM dbo.ResultadosIndividuales WHERE motor_id = @m154 AND tipo_resultado = 'HORAS_CICLO' AND is_current = 1;
        SELECT @w = MAX(horas_acumuladas), @nw = COUNT(*) FROM dbo.ContadoresCicloMotor WHERE motor_id = @m154 AND equipo_id = @e154 AND activo = 1;
        INSERT @r (n, st, d) VALUES (N'5b) Integracion CERO doble (2 inversores en los mismos instantes): HORAS_CICLO = 1 h de reloj (no 2 h) y horas_acumuladas del contador activo = ese valor',
            CASE WHEN @x = 1 AND @nv = 1 AND @nw = 1 AND @v = 1.000000 AND ABS(@w - @v) < 0.0001 THEN 'OK' ELSE 'FALLO' END,
            CONCAT(N'creado ok ', @x, N'; HORAS_CICLO(', @nv, N')=', @v, N' horas_acumuladas(', @nw, N')=', @w, N' esperado ambos 1'));
        ROLLBACK TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT @r (n, st, d) VALUES (N'5b) Integracion CERO doble: el grupo corre sin error', 'FALLO', CONCAT(N'ERROR ', ERROR_NUMBER(), N' en linea ', ERROR_LINE(), N': ', ERROR_MESSAGE()));
    END CATCH
END

-- ---------- 6) Nada quedo escrito ----------
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (n, st, d) VALUES (N'6) Nada quedo escrito: ContadoresCicloMotor, Auditoria, ResultadosIndividuales, EquipoMotorHistorial y lecturas iguales que al inicio (conteo y checksum)',
    CASE WHEN (SELECT COUNT(*) FROM dbo.ContadoresCicloMotor) = @b_cc
          AND ISNULL((SELECT CHECKSUM_AGG(CHECKSUM(contador_id, horas_acumuladas, activo, ciclo_numero)) FROM dbo.ContadoresCicloMotor), 0) = ISNULL(@b_cc_ck, 0)
          AND (SELECT COUNT(*) FROM dbo.Auditoria) = @b_au
          AND ISNULL((SELECT CHECKSUM_AGG(CHECKSUM(auditoria_id, accion, resultado)) FROM dbo.Auditoria), 0) = ISNULL(@b_au_ck, 0)
          AND (SELECT COUNT(*) FROM dbo.ResultadosIndividuales) = @b_ri
          AND ISNULL((SELECT CHECKSUM_AGG(CHECKSUM(motor_id, tipo_resultado, valor, is_current)) FROM dbo.ResultadosIndividuales), 0) = ISNULL(@b_ri_ck, 0)
          AND (SELECT COUNT(*) FROM dbo.EquipoMotorHistorial) = @b_eh
          AND ISNULL((SELECT CHECKSUM_AGG(CHECKSUM(historial_id, fecha_inicio, ISNULL(fecha_fin, '19000101'))) FROM dbo.EquipoMotorHistorial), 0) = ISNULL(@b_eh_ck, 0)
          AND (SELECT COUNT(*) FROM dbo.LecturasInversor5min) = @b_li
          AND NOT EXISTS (SELECT 1 FROM dbo.LecturasInversor5min WHERE instante >= '2027-01-01')
         THEN 'OK' ELSE 'FALLO' END,
    CONCAT(N'Contadores ', @b_cc, N'->', (SELECT COUNT(*) FROM dbo.ContadoresCicloMotor), N'; Auditoria ', @b_au, N'->', (SELECT COUNT(*) FROM dbo.Auditoria),
           N'; Resultados ', @b_ri, N'->', (SELECT COUNT(*) FROM dbo.ResultadosIndividuales), N'; EquipoMotorHistorial ', @b_eh, N'->', (SELECT COUNT(*) FROM dbo.EquipoMotorHistorial),
           N'; Lecturas ', @b_li, N'->', (SELECT COUNT(*) FROM dbo.LecturasInversor5min), N'; trancount ', @@TRANCOUNT));

INSERT @r (n, st, d) SELECT CASE WHEN COUNT(*) = 0 THEN N'V043 QA: todas las pruebas OK' ELSE CONCAT(N'V043 QA: FALLO en ', COUNT(*), N' prueba(s)') END,
                            CASE WHEN COUNT(*) = 0 THEN 'OK' ELSE 'FALLO' END, NULL FROM @r WHERE st = 'FALLO';
SELECT st AS resultado, n AS prueba, d AS detalle FROM @r ORDER BY id;
IF EXISTS (SELECT 1 FROM @r WHERE st = 'FALLO') THROW 51000, N'V043 QA: hay pruebas en FALLO.', 1;
PRINT 'V043 QA: todas las pruebas OK.';
GO
