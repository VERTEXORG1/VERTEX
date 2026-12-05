SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_motor_guardar.sql  (F07 · S2 · V018)
-- Alta o edicion de un motor con los datos de su placa (leidos de las fotos: placa_verificada = 1) y, opcionalmente,
-- su montaje en un equipo (EquipoMotorHistorial). Solo administrador (50403).
--   - Clave: @codigo. Al crear: @nombre y @funcion_codigo obligatorios. La funcion (BOMBA, AGITADOR, TRACCION_CORREA...) se busca
--     en FuncionesMotor; si el codigo existe en varios tipos hay que indicar @tipo_equipo_codigo (50400). 50404 si no existe.
--   - @conexion: Y, D o D_Y. @placa_verificada = 1 exige @corriente_nominal_a (50400). NULL conserva el valor actual.
--   - @equipo_codigo monta el motor en ese equipo con su funcion: cierra el montaje vigente de esa funcion en el equipo
--     (otro motor) y el montaje vigente del motor en otro equipo, y abre el nuevo con @desde (NULL = ahora UTC).
--     @equipo_codigo = '' retira el motor de su equipo. El equipo y el motor deben tener la misma funcion en un tipo (50400).
--   - @motivo obligatorio (50400). Nada cambia: cambio = 0. Audita MOTOR_GUARDAR.
-- Devuelve: motor, nombre, funcion, marca, modelo, placa_verificada, equipo (montaje vigente), activo, creado (0/1), cambio (0/1).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_motor_guardar
    @actor_id               UNIQUEIDENTIFIER,
    @codigo                 VARCHAR(30),
    @nombre                 NVARCHAR(100)  = NULL,
    @funcion_codigo         VARCHAR(20)    = NULL,
    @tipo_equipo_codigo     VARCHAR(30)    = NULL,
    @marca                  NVARCHAR(40)   = NULL,
    @modelo                 NVARCHAR(100)  = NULL,
    @fabricante             NVARCHAR(100)  = NULL,
    @potencia_kw            DECIMAL(8, 3)  = NULL,
    @rpm_nominal            DECIMAL(8, 2)  = NULL,
    @tiene_reductor         BIT            = NULL,
    @corriente_nominal_a    DECIMAL(6, 2)  = NULL,
    @voltaje_nominal_v      SMALLINT       = NULL,
    @frecuencia_nominal_hz  DECIMAL(4, 1)  = NULL,
    @polos                  TINYINT        = NULL,
    @factor_potencia        DECIMAL(3, 2)  = NULL,
    @eficiencia_pct         DECIMAL(4, 1)  = NULL,
    @factor_servicio        DECIMAL(3, 2)  = NULL,
    @placa_verificada       BIT            = NULL,
    @conexion               VARCHAR(4)     = NULL,
    @regimen_alterno_json   NVARCHAR(600)  = NULL,
    @corriente_nominal_alt_a DECIMAL(6, 2) = NULL,
    @voltaje_trabajo_v      SMALLINT       = NULL,
    @clase_eficiencia       VARCHAR(4)     = NULL,
    @montaje                VARCHAR(12)    = NULL,
    @grado_ip               VARCHAR(4)     = NULL,
    @clase_aislamiento      CHAR(1)        = NULL,
    @servicio               VARCHAR(8)     = NULL,
    @rodamiento_de          VARCHAR(20)    = NULL,
    @rodamiento_nde         VARCHAR(20)    = NULL,
    @peso_kg                DECIMAL(5, 1)  = NULL,
    @fabricado              VARCHAR(7)     = NULL,
    @activo                 BIT            = NULL,
    @equipo_codigo          VARCHAR(30)    = NULL,
    @desde                  DATETIME2(3)   = NULL,
    @motivo                 NVARCHAR(300),
    @ip_origen              VARCHAR(45)    = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @codigo = UPPER(NULLIF(LTRIM(RTRIM(@codigo)), ''));
    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @conexion = UPPER(NULLIF(LTRIM(RTRIM(@conexion)), ''));
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'MOTOR_GUARDAR', 'Motores', @codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @codigo IS NULL THROW 50400, N'El codigo del motor es obligatorio.', 1;
    IF @conexion IS NOT NULL AND @conexion NOT IN ('Y', 'D', 'D_Y') THROW 50400, N'La conexion debe ser Y, D o D_Y.', 1;

    BEGIN TRANSACTION;

    DECLARE @id UNIQUEIDENTIFIER, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX), @func_id SMALLINT = NULL, @func_actual SMALLINT;
    SELECT @id = motor_id, @func_actual = funcion_motor_id FROM dbo.Motores WITH (UPDLOCK, HOLDLOCK) WHERE codigo = @codigo;

    -- Equipo de destino (opcional)
    DECLARE @equipo_id UNIQUEIDENTIFIER = NULL, @equipo_tipo SMALLINT = NULL, @retirar BIT = 0;
    IF @equipo_codigo IS NOT NULL
    BEGIN
        IF LTRIM(RTRIM(@equipo_codigo)) = '' SET @retirar = 1;
        ELSE
        BEGIN
            SELECT @equipo_id = equipo_id, @equipo_tipo = tipo_equipo_num FROM dbo.Equipos WHERE codigo = UPPER(LTRIM(RTRIM(@equipo_codigo)));
            IF @equipo_id IS NULL THROW 50404, N'El equipo no existe.', 1;
        END
    END

    -- Funcion
    IF @funcion_codigo IS NOT NULL
    BEGIN
        DECLARE @tipo_f SMALLINT = @equipo_tipo;
        IF @tipo_f IS NULL AND @tipo_equipo_codigo IS NOT NULL
            SELECT @tipo_f = tipo_equipo_num FROM dbo.TiposEquipo WHERE codigo = UPPER(LTRIM(RTRIM(@tipo_equipo_codigo)));
        IF @tipo_f IS NOT NULL
            SELECT @func_id = funcion_motor_id FROM dbo.FuncionesMotor WHERE tipo_equipo_id = @tipo_f AND codigo = UPPER(LTRIM(RTRIM(@funcion_codigo)));
        ELSE
        BEGIN
            IF (SELECT COUNT(*) FROM dbo.FuncionesMotor WHERE codigo = UPPER(LTRIM(RTRIM(@funcion_codigo)))) > 1
                THROW 50400, N'La funcion existe en varios tipos de equipo: indique @tipo_equipo_codigo.', 1;
            SELECT @func_id = funcion_motor_id FROM dbo.FuncionesMotor WHERE codigo = UPPER(LTRIM(RTRIM(@funcion_codigo)));
        END
        IF @func_id IS NULL THROW 50404, N'La funcion de motor no existe.', 1;
    END

    IF @id IS NULL
    BEGIN
        IF @nombre IS NULL OR @func_id IS NULL THROW 50400, N'El nombre y la funcion del motor son obligatorios al crearlo.', 1;
        SET @creado = 1;
        DECLARE @nuevo TABLE (motor_id UNIQUEIDENTIFIER);
        INSERT INTO dbo.Motores (codigo, nombre, funcion_motor_id) OUTPUT inserted.motor_id INTO @nuevo VALUES (@codigo, @nombre, @func_id);
        SELECT @id = motor_id, @func_actual = @func_id FROM @nuevo;
    END
    ELSE
        SET @antes = (SELECT codigo, nombre, funcion_motor_id, marca, modelo, fabricante, potencia_kw, rpm_nominal, tiene_reductor, corriente_nominal_a, voltaje_nominal_v,
                             frecuencia_nominal_hz, polos, factor_potencia, eficiencia_pct, factor_servicio, placa_verificada, conexion, regimen_alterno_json,
                             corriente_nominal_alt_a, voltaje_trabajo_v, clase_eficiencia, montaje, ip, clase_aislamiento, servicio, rodamiento_de,
                             rodamiento_nde, peso_kg, fabricado, activo
                      FROM dbo.Motores WHERE motor_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);

    UPDATE dbo.Motores
    SET nombre = ISNULL(@nombre, nombre), funcion_motor_id = ISNULL(@func_id, funcion_motor_id), marca = ISNULL(@marca, marca),
        modelo = ISNULL(@modelo, modelo), fabricante = ISNULL(@fabricante, fabricante), potencia_kw = ISNULL(@potencia_kw, potencia_kw),
        rpm_nominal = ISNULL(@rpm_nominal, rpm_nominal), tiene_reductor = ISNULL(@tiene_reductor, tiene_reductor),
        corriente_nominal_a = ISNULL(@corriente_nominal_a, corriente_nominal_a), voltaje_nominal_v = ISNULL(@voltaje_nominal_v, voltaje_nominal_v),
        frecuencia_nominal_hz = ISNULL(@frecuencia_nominal_hz, frecuencia_nominal_hz), polos = ISNULL(@polos, polos),
        factor_potencia = ISNULL(@factor_potencia, factor_potencia), eficiencia_pct = ISNULL(@eficiencia_pct, eficiencia_pct),
        factor_servicio = ISNULL(@factor_servicio, factor_servicio), conexion = ISNULL(@conexion, conexion),
        regimen_alterno_json = ISNULL(@regimen_alterno_json, regimen_alterno_json),
        corriente_nominal_alt_a = ISNULL(@corriente_nominal_alt_a, corriente_nominal_alt_a), voltaje_trabajo_v = ISNULL(@voltaje_trabajo_v, voltaje_trabajo_v),
        clase_eficiencia = ISNULL(@clase_eficiencia, clase_eficiencia), montaje = ISNULL(@montaje, montaje), ip = ISNULL(@grado_ip, ip),
        clase_aislamiento = ISNULL(@clase_aislamiento, clase_aislamiento), servicio = ISNULL(@servicio, servicio),
        rodamiento_de = ISNULL(@rodamiento_de, rodamiento_de), rodamiento_nde = ISNULL(@rodamiento_nde, rodamiento_nde),
        peso_kg = ISNULL(@peso_kg, peso_kg), fabricado = ISNULL(@fabricado, fabricado), activo = ISNULL(@activo, activo),
        placa_verificada = ISNULL(@placa_verificada, placa_verificada)
    WHERE motor_id = @id;
    -- (CK_Motores_placa: placa_verificada = 1 exige corriente_nominal_a; la base lo rechaza con 547)

    SET @despues = (SELECT codigo, nombre, funcion_motor_id, marca, modelo, fabricante, potencia_kw, rpm_nominal, tiene_reductor, corriente_nominal_a, voltaje_nominal_v,
                           frecuencia_nominal_hz, polos, factor_potencia, eficiencia_pct, factor_servicio, placa_verificada, conexion, regimen_alterno_json,
                           corriente_nominal_alt_a, voltaje_trabajo_v, clase_eficiencia, montaje, ip, clase_aislamiento, servicio, rodamiento_de,
                           rodamiento_nde, peso_kg, fabricado, activo
                    FROM dbo.Motores WHERE motor_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;

    -- Montaje en un equipo
    DECLARE @ahora DATETIME2(3) = ISNULL(@desde, SYSUTCDATETIME());
    DECLARE @funcion_final SMALLINT = (SELECT funcion_motor_id FROM dbo.Motores WHERE motor_id = @id);
    IF @equipo_id IS NOT NULL
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM dbo.FuncionesMotor WHERE funcion_motor_id = @funcion_final AND tipo_equipo_id = @equipo_tipo)
            THROW 50400, N'La funcion del motor no corresponde al tipo del equipo.', 1;
        IF NOT EXISTS (SELECT 1 FROM dbo.EquipoMotorHistorial WHERE motor_id = @id AND equipo_id = @equipo_id AND fecha_fin IS NULL)
        BEGIN
            UPDATE dbo.EquipoMotorHistorial SET fecha_fin = @ahora
            WHERE fecha_fin IS NULL AND (motor_id = @id OR (equipo_id = @equipo_id AND funcion_motor_id = @funcion_final));
            INSERT INTO dbo.EquipoMotorHistorial (equipo_id, motor_id, fecha_inicio, motivo, registrado_por, funcion_motor_id)
            VALUES (@equipo_id, @id, @ahora, @motivo, @actor_id, @funcion_final);
            SET @cambio = 1;
        END
    END
    ELSE IF @retirar = 1 AND EXISTS (SELECT 1 FROM dbo.EquipoMotorHistorial WHERE motor_id = @id AND fecha_fin IS NULL)
    BEGIN
        UPDATE dbo.EquipoMotorHistorial SET fecha_fin = @ahora WHERE motor_id = @id AND fecha_fin IS NULL;
        SET @cambio = 1;
    END

    IF @cambio = 1
        EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'MOTOR_GUARDAR', 'Motores', @codigo,
                                      @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT m.codigo AS motor, m.nombre, f.codigo AS funcion, m.marca, m.modelo, m.placa_verificada,
           (SELECT TOP (1) e.codigo FROM dbo.EquipoMotorHistorial h JOIN dbo.Equipos e ON e.equipo_id = h.equipo_id
            WHERE h.motor_id = m.motor_id AND h.fecha_fin IS NULL) AS equipo,
           m.activo, @creado AS creado, @cambio AS cambio
    FROM dbo.Motores m JOIN dbo.FuncionesMotor f ON f.funcion_motor_id = m.funcion_motor_id WHERE m.motor_id = @id;
END
GO
