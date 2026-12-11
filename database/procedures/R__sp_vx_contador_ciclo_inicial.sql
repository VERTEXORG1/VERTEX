SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_contador_ciclo_inicial.sql   (F07 / V043, 10/12/2026)
-- Abre el CICLO INICIAL (ciclo_numero = 1) de un CERO que ya funciona pero nunca tuvo contador en dbo.ContadoresCicloMotor
-- (el contador solo nacia al reiniciar el ciclo con una intervencion). Procedimiento normal de la operacion real: sirve para
-- un CERO que entra en servicio, para uno migrado con historia y para el minado. Sin el, el CERO no tiene HORAS_CICLO ni horas_acumuladas.
-- Parametros: @equipo_id (CERO), @registrado_por (actor: administrador, ingeniero de mantenimiento, tecnicos o director de produccion,
--   como sp_vx_registrar_intervencion), @motivo (opcional; por defecto N'Ciclo inicial: puesta en servicio'), @origen (MANUAL | MINADO), @ip_origen.
-- Reglas:
--   * Motor del contador = el motor vigente del CERO (EquipoMotorHistorial con fecha_fin NULL); si hay varios (bomba + agitador) el de menor
--     funcion_motor_id, igual que el resto del sistema (un contador por CERO; HORAS_CICLO cuenta las lecturas del CERO, doble cuenta una vez).
--   * inicio_ciclo = fecha de instalacion del motor en el CERO (EquipoMotorHistorial.fecha_inicio). Si esa fecha es NULL o posterior a la primera
--     lectura del CERO (lecturas anteriores a la instalacion: dato incoherente), inicio_ciclo = primera lectura - 1 segundo, para no perder horas.
--     HORAS_CICLO cuenta las lecturas con instante > inicio_ciclo, asi que el ciclo cubre toda la historia del CERO.
--   * Idempotente: si el CERO ya tiene un contador ACTIVO (cualquier motor) no escribe nada y devuelve ese contador con creado = 0.
--   * horas_acumuladas = 0; las llena sp_vx_resultados_individuales_recalcular. reiniciado_por NULL (no nace de una intervencion).
--   * Si el CERO ya tuvo ciclos pero ninguno activo no se inventa un "inicial": error 50409 (se reinicia con una intervencion).
--   * Errores (THROW): 50400 @motivo vacio u @origen no valido; 50403 sin permiso (lo lanza sp_vx_actor_mantenimiento_verificar);
--     50404 el CERO no existe, no tiene motor vigente o no tiene lecturas; 50409 ya tuvo ciclos sin ninguno activo, o el motor ya
--     tiene un contador activo en otro CERO.
-- Audita CONTADOR_CICLO_INICIAL. Devuelve una fila: contador_id, equipo_id, motor_id, ciclo_numero, inicio_ciclo, horas_acumuladas, motivo_inicio, activo, creado.
-- Re-ejecutable (CREATE OR ALTER). No cambia ninguna otra tabla ni procedimiento.
-- ============================================================

SET NOCOUNT ON;
GO

CREATE OR ALTER PROCEDURE dbo.sp_vx_contador_ciclo_inicial
    @equipo_id      UNIQUEIDENTIFIER,
    @registrado_por UNIQUEIDENTIFIER,
    @motivo         NVARCHAR(300) = NULL,
    @origen         VARCHAR(10)   = 'MANUAL',
    @ip_origen      VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @motivo = LTRIM(RTRIM(ISNULL(@motivo, N'Ciclo inicial: puesta en servicio')));
    SET @origen = UPPER(ISNULL(@origen, 'MANUAL'));

    DECLARE @id_texto NVARCHAR(100) = CAST(@equipo_id AS NVARCHAR(100)), @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_mantenimiento_verificar @registrado_por, 'CONTADOR_CICLO_INICIAL', 'ContadoresCicloMotor', @id_texto, @ip_origen,
                                                 @username OUTPUT, @contexto OUTPUT;

    IF LEN(@motivo) < 1 THROW 50400, N'El motivo no puede quedar vacio.', 1;
    IF @origen NOT IN ('MANUAL', 'MINADO') THROW 50400, N'Origen no valido.', 1;

    DECLARE @equipo_num INT, @motor_id UNIQUEIDENTIFIER, @instalado DATETIME2(7), @primera DATETIME2(7), @inicio DATETIME2(7);
    SELECT @equipo_num = equipo_num FROM dbo.Equipos WHERE equipo_id = @equipo_id;
    IF @@ROWCOUNT = 0 THROW 50404, N'El CERO no existe.', 1;

    DECLARE @propia BIT = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
    IF @propia = 1 BEGIN TRANSACTION;

    -- idempotencia: ya hay un contador activo del CERO -> se devuelve sin escribir
    IF EXISTS (SELECT 1 FROM dbo.ContadoresCicloMotor WITH (UPDLOCK, HOLDLOCK) WHERE equipo_id = @equipo_id AND activo = 1)
    BEGIN
        IF @propia = 1 COMMIT TRANSACTION;
        SELECT TOP (1) k.contador_id, k.equipo_id, k.motor_id, k.ciclo_numero, k.inicio_ciclo, k.horas_acumuladas, k.motivo_inicio, k.activo, CAST(0 AS BIT) AS creado
        FROM dbo.ContadoresCicloMotor k WHERE k.equipo_id = @equipo_id AND k.activo = 1;
        RETURN;
    END

    IF EXISTS (SELECT 1 FROM dbo.ContadoresCicloMotor WHERE equipo_id = @equipo_id)
        THROW 50409, N'El CERO ya tuvo ciclos y ninguno esta activo: un ciclo nuevo se abre reiniciando con una intervencion.', 1;

    SELECT TOP (1) @motor_id = h.motor_id, @instalado = h.fecha_inicio
    FROM dbo.EquipoMotorHistorial h
    WHERE h.equipo_id = @equipo_id AND h.fecha_fin IS NULL
    ORDER BY h.funcion_motor_id, h.fecha_inicio DESC;
    IF @motor_id IS NULL THROW 50404, N'El CERO no tiene un motor vigente.', 1;

    IF EXISTS (SELECT 1 FROM dbo.ContadoresCicloMotor WITH (UPDLOCK) WHERE motor_id = @motor_id AND activo = 1)
        THROW 50409, N'El motor vigente ya tiene un contador activo en otro CERO.', 1;

    SELECT @primera = MIN(l.instante) FROM dbo.LecturasInversor5min l WHERE l.equipo_num = @equipo_num;
    IF @primera IS NULL THROW 50404, N'El CERO no tiene lecturas: no hay historia que contar.', 1;

    SET @inicio = CASE WHEN @instalado IS NOT NULL AND @instalado <= @primera THEN @instalado ELSE DATEADD(SECOND, -1, @primera) END;

    DECLARE @contador_id UNIQUEIDENTIFIER = NEWID();
    INSERT INTO dbo.ContadoresCicloMotor (contador_id, motor_id, equipo_id, ciclo_numero, inicio_ciclo, horas_acumuladas, motivo_inicio, reiniciado_por, activo)
    VALUES (@contador_id, @motor_id, @equipo_id, 1, @inicio, 0, LEFT(@motivo, 400), NULL, 1);

    DECLARE @despues NVARCHAR(MAX) = (SELECT @motor_id AS motor_id, 1 AS ciclo_numero, @inicio AS inicio_ciclo, @origen AS origen FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @motivo_aud NVARCHAR(300) = LEFT(CONCAT(N'Ciclo inicial | ', @motivo), 300);
    EXEC dbo.sp_vx_planta_auditar @registrado_por, @username, @contexto, 'CONTADOR_CICLO_INICIAL', 'ContadoresCicloMotor', @id_texto,
                                  NULL, @despues, @motivo_aud, @ip_origen;

    IF @propia = 1 COMMIT TRANSACTION;

    SELECT k.contador_id, k.equipo_id, k.motor_id, k.ciclo_numero, k.inicio_ciclo, k.horas_acumuladas, k.motivo_inicio, k.activo, CAST(1 AS BIT) AS creado
    FROM dbo.ContadoresCicloMotor k WHERE k.contador_id = @contador_id;
END
GO
