SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__mantenimiento.guardar_motor.sql  (F07, esquema v2; version de R__sp_vx_motor_guardar.sql)
-- ESCRITA, SIN APLICAR. Alta o edicion de un motor con los datos de su placa (placa_verificada = 1 exige @corriente_nominal_a) y, opcionalmente, su montaje en un equipo
-- (planta.AsignacionesEquipo, objeto motor; absorbe EquipoMotorHistorial). Solo ADMINISTRADOR (50403). Clave: @codigo. Al crear: @nombre y @funcion_codigo obligatorios; motor_id = MAX + 1 (no es IDENTITY).
-- @equipo_codigo monta el motor en ese equipo con su funcion (cierra el montaje vigente del motor y el de esa funcion en el equipo); '' lo retira. La funcion debe ser de un perfil del equipo (50400).
-- @motivo obligatorio. Nada cambia: cambio = 0. Audita MOTOR_GUARDAR. Devuelve: motor, nombre, funcion, marca, modelo, placa_verificada, equipo, activo, creado, cambio. Misma firma.
-- CAMBIOS: la funcion se busca en mantenimiento.FuncionesMotor (tipo_equipo_num; @tipo_equipo_codigo = codigo de perfil o GRUPO); si el codigo existe con distintos funcion_motor_id: 50400. Insertar un motor
--   da tiene_reductor = 0, placa_verificada = 0, activo = 1 (columnas NOT NULL sin default). Requiere R__seguridad.verificar_actor.sql. REVERSA: DROP PROCEDURE mantenimiento.guardar_motor;
-- ============================================================
CREATE OR ALTER PROCEDURE mantenimiento.guardar_motor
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
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC seguridad.verificar_actor @actor_id, 'ADMINISTRADOR', 'MOTOR_GUARDAR', 'Motores', @codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @codigo IS NULL THROW 50400, N'El codigo del motor es obligatorio.', 1;
    IF @conexion IS NOT NULL AND @conexion NOT IN ('Y', 'D', 'D_Y') THROW 50400, N'La conexion debe ser Y, D o D_Y.', 1;

    BEGIN TRANSACTION;
    DECLARE @id SMALLINT, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX), @func_id SMALLINT = NULL;
    SELECT @id = motor_id FROM mantenimiento.Motores WITH (UPDLOCK, HOLDLOCK) WHERE codigo = @codigo;

    DECLARE @equipo_num SMALLINT = NULL, @equipo_tipo SMALLINT = NULL, @retirar BIT = 0;
    IF @equipo_codigo IS NOT NULL
    BEGIN
        IF LTRIM(RTRIM(@equipo_codigo)) = '' SET @retirar = 1;
        ELSE
        BEGIN
            SELECT @equipo_num = equipo_num, @equipo_tipo = tipo_equipo_num FROM planta.Equipos WHERE codigo = UPPER(LTRIM(RTRIM(@equipo_codigo)));
            IF @equipo_num IS NULL THROW 50404, N'El equipo no existe.', 1;
        END
    END

    IF @funcion_codigo IS NOT NULL
    BEGIN
        SET @funcion_codigo = UPPER(LTRIM(RTRIM(@funcion_codigo)));
        DECLARE @fx TABLE (funcion_motor_id SMALLINT PRIMARY KEY);
        IF @equipo_tipo IS NOT NULL
            INSERT INTO @fx (funcion_motor_id) SELECT funcion_motor_id FROM mantenimiento.FuncionesMotor WHERE tipo_equipo_num = @equipo_tipo AND codigo = @funcion_codigo;
        ELSE IF @tipo_equipo_codigo IS NOT NULL
            INSERT INTO @fx (funcion_motor_id)
            SELECT DISTINCT f.funcion_motor_id FROM mantenimiento.FuncionesMotor f JOIN planta.TiposEquipo t ON t.tipo_equipo_num = f.tipo_equipo_num
            WHERE f.codigo = @funcion_codigo AND (t.codigo = UPPER(LTRIM(RTRIM(@tipo_equipo_codigo))) OR t.grupo = UPPER(LTRIM(RTRIM(@tipo_equipo_codigo))));
        ELSE
            INSERT INTO @fx (funcion_motor_id) SELECT DISTINCT funcion_motor_id FROM mantenimiento.FuncionesMotor WHERE codigo = @funcion_codigo;
        IF (SELECT COUNT(*) FROM @fx) > 1 THROW 50400, N'La funcion existe en varios tipos de equipo: indique @tipo_equipo_codigo.', 1;
        SELECT @func_id = funcion_motor_id FROM @fx;
        IF @func_id IS NULL THROW 50404, N'La funcion de motor no existe.', 1;
    END

    IF @id IS NULL
    BEGIN
        IF @nombre IS NULL OR @func_id IS NULL THROW 50400, N'El nombre y la funcion del motor son obligatorios al crearlo.', 1;
        SET @creado = 1;
        SET @id = (SELECT ISNULL(MAX(motor_id), 0) + 1 FROM mantenimiento.Motores WITH (UPDLOCK, HOLDLOCK));
        INSERT INTO mantenimiento.Motores (motor_id, codigo, nombre, funcion_motor_id, tiene_reductor, placa_verificada, activo) VALUES (@id, @codigo, @nombre, @func_id, 0, 0, 1);
    END
    ELSE
        SET @antes = (SELECT codigo, nombre, funcion_motor_id, marca, modelo, fabricante, potencia_kw, rpm_nominal, tiene_reductor, corriente_nominal_a, voltaje_nominal_v,
                             frecuencia_nominal_hz, polos, factor_potencia, eficiencia_pct, factor_servicio, placa_verificada, conexion, regimen_alterno_json,
                             corriente_nominal_alt_a, voltaje_trabajo_v, clase_eficiencia, montaje, ip, clase_aislamiento, servicio, rodamiento_de,
                             rodamiento_nde, peso_kg, fabricado, activo
                      FROM mantenimiento.Motores WHERE motor_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    UPDATE mantenimiento.Motores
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
    SET @despues = (SELECT codigo, nombre, funcion_motor_id, marca, modelo, fabricante, potencia_kw, rpm_nominal, tiene_reductor, corriente_nominal_a, voltaje_nominal_v,
                           frecuencia_nominal_hz, polos, factor_potencia, eficiencia_pct, factor_servicio, placa_verificada, conexion, regimen_alterno_json,
                           corriente_nominal_alt_a, voltaje_trabajo_v, clase_eficiencia, montaje, ip, clase_aislamiento, servicio, rodamiento_de,
                           rodamiento_nde, peso_kg, fabricado, activo
                    FROM mantenimiento.Motores WHERE motor_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;

    -- Montaje en un equipo (planta.AsignacionesEquipo, objeto motor)
    DECLARE @ahora DATETIME2(3) = ISNULL(@desde, SYSUTCDATETIME());
    DECLARE @funcion_final SMALLINT = (SELECT funcion_motor_id FROM mantenimiento.Motores WHERE motor_id = @id);
    IF @equipo_num IS NOT NULL
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM mantenimiento.FuncionesMotor WHERE funcion_motor_id = @funcion_final AND tipo_equipo_num = @equipo_tipo)
            THROW 50400, N'La funcion del motor no corresponde al tipo del equipo.', 1;
        IF NOT EXISTS (SELECT 1 FROM planta.AsignacionesEquipo WHERE motor_id = @id AND equipo_num = @equipo_num AND hasta IS NULL)
        BEGIN
            IF EXISTS (SELECT 1 FROM planta.AsignacionesEquipo WHERE hasta IS NULL AND motor_id IS NOT NULL AND desde >= @ahora AND (motor_id = @id OR (equipo_num = @equipo_num AND funcion_motor_id = @funcion_final)))
                THROW 50400, N'@desde debe ser posterior al inicio del montaje que se cierra.', 1;
            UPDATE planta.AsignacionesEquipo SET hasta = @ahora
            WHERE hasta IS NULL AND motor_id IS NOT NULL AND (motor_id = @id OR (equipo_num = @equipo_num AND funcion_motor_id = @funcion_final));
            DECLARE @n INT = (SELECT ISNULL(MAX(asignacion_num), 0) + 1 FROM planta.AsignacionesEquipo WITH (UPDLOCK, HOLDLOCK));
            INSERT INTO planta.AsignacionesEquipo (asignacion_num, equipo_num, motor_id, funcion_motor_id, desde, motivo, quien)
            VALUES (@n, @equipo_num, @id, @funcion_final, @ahora, @motivo, @actor_id);
            SET @cambio = 1;
        END
    END
    ELSE IF @retirar = 1 AND EXISTS (SELECT 1 FROM planta.AsignacionesEquipo WHERE motor_id = @id AND hasta IS NULL)
    BEGIN
        UPDATE planta.AsignacionesEquipo SET hasta = CASE WHEN desde < @ahora THEN @ahora ELSE DATEADD(MILLISECOND, 1, desde) END WHERE motor_id = @id AND hasta IS NULL;
        SET @cambio = 1;
    END
    IF @cambio = 1
        EXEC seguridad.auditar @actor_id, @username, @contexto, 'MOTOR_GUARDAR', 'Motores', @codigo, @antes, @despues, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT m.codigo AS motor, m.nombre, f.codigo AS funcion, m.marca, m.modelo, m.placa_verificada,
           (SELECT TOP (1) e.codigo FROM planta.AsignacionesEquipo h JOIN planta.Equipos e ON e.equipo_num = h.equipo_num WHERE h.motor_id = m.motor_id AND h.hasta IS NULL) AS equipo,
           m.activo, @creado AS creado, @cambio AS cambio
    FROM mantenimiento.Motores m
    CROSS APPLY (SELECT TOP (1) codigo FROM mantenimiento.FuncionesMotor ff WHERE ff.funcion_motor_id = m.funcion_motor_id ORDER BY ff.tipo_equipo_num) f
    WHERE m.motor_id = @id;
END
GO
