SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_inversor_registrar.sql
-- Registra un inversor (modelo + serie) o, si la serie ya existe, edita sus datos (V012, V018). Solo administrador (50403).
-- @motivo obligatorio (50400). @serie y @modelo obligatorios (50400); la serie se guarda en mayusculas.
--   - [S2] V018: Inversores.perfil_id desaparecio; el inversor apunta a ModelosInversor (de cualquier marca). @perfil_codigo
--     conserva su nombre y ahora es el codigo del modelo en la vista de compatibilidad PerfilesRegistros (50404 si no existe).
--     Sin @perfil_codigo: al registrar se usa el modelo cuyo nombre coincide con @modelo (@marca desambigua; 50400 si no hay
--     o hay varios); al editar, si @modelo (o @marca) difiere del modelo actual, se resuelve por nombre igual que al registrar
--     (50400 MODELO_DESCONOCIDO / ambiguo) y modelo_inversor_id cambia con el; si no difiere se conserva el actual.
--   - El texto Inversores.modelo siempre es ModelosInversor.modelo del modelo resuelto (texto e id coherentes).
--   - Parametros nuevos al final (todos opcionales; NULL conserva el valor actual en una edicion): @marca, @corriente_nominal_ca,
--     @corriente_motor_programada_ca, @direccion_modbus (1-247), @potencia_kw, @firmware, @motor_codigo (inversor propio de un
--     motor de tramo, sin toma; '' lo desliga; 50404 si no existe, 50409 si el motor ya tiene otro inversor).
--   - Si nada cambia: cambio = 0 y no escribe Auditoria.
-- Audita INVERSOR_REGISTRAR o INVERSOR_EDITAR con antes/despues.
-- Devuelve: serie, modelo, perfil, creado (0/1), cambio (0/1), marca, motor.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_inversor_registrar
    @actor_id      UNIQUEIDENTIFIER,
    @modelo        NVARCHAR(100),
    @serie         VARCHAR(50),
    @perfil_codigo VARCHAR(30) = NULL,
    @motivo        NVARCHAR(300),
    @ip_origen     VARCHAR(45) = NULL,
    @marca         NVARCHAR(60) = NULL,
    @corriente_nominal_ca         SMALLINT = NULL,
    @corriente_motor_programada_ca SMALLINT = NULL,
    @direccion_modbus             TINYINT = NULL,
    @potencia_kw                  DECIMAL(6, 2) = NULL,
    @firmware                     VARCHAR(20) = NULL,
    @motor_codigo                 VARCHAR(30) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @serie  = UPPER(NULLIF(LTRIM(RTRIM(@serie)), ''));
    SET @modelo = NULLIF(LTRIM(RTRIM(@modelo)), N'');
    SET @marca  = NULLIF(LTRIM(RTRIM(@marca)), N'');
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'INVERSOR_REGISTRAR', 'Inversores', @serie, @ip_origen,
                                         @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL
        THROW 50400, N'El motivo es obligatorio.', 1;
    IF @serie IS NULL OR @modelo IS NULL
        THROW 50400, N'El modelo y la serie del inversor son obligatorios.', 1;
    IF @direccion_modbus IS NOT NULL AND @direccion_modbus NOT BETWEEN 1 AND 247
        THROW 50400, N'La direccion Modbus debe estar entre 1 y 247.', 1;

    -- Modelo (ModelosInversor) por @perfil_codigo o por el nombre del modelo
    DECLARE @modelo_id SMALLINT = NULL, @modelo_buscado BIT = 0;
    IF @perfil_codigo IS NOT NULL
    BEGIN
        IF LTRIM(RTRIM(@perfil_codigo)) = '' THROW 50400, N'El inversor necesita un modelo: el perfil no se puede quitar.', 1;
        SET @modelo_buscado = 1;
        DECLARE @n INT = (SELECT COUNT(*) FROM dbo.ModelosInversor m JOIN dbo.PerfilesRegistros p ON p.modelo_inversor = m.modelo
                          WHERE p.codigo = UPPER(LTRIM(RTRIM(@perfil_codigo))) AND (@marca IS NULL OR m.marca = @marca));
        IF @n = 0 THROW 50404, N'El perfil de registros (modelo de inversor) no existe.', 1;
        IF @n > 1 THROW 50400, N'El perfil corresponde a varios modelos de inversor: indique @marca.', 1;
        SELECT @modelo_id = m.modelo_inversor_id FROM dbo.ModelosInversor m JOIN dbo.PerfilesRegistros p ON p.modelo_inversor = m.modelo
        WHERE p.codigo = UPPER(LTRIM(RTRIM(@perfil_codigo))) AND (@marca IS NULL OR m.marca = @marca);
    END

    DECLARE @motor_id UNIQUEIDENTIFIER = NULL, @quita_motor BIT = 0;
    IF @motor_codigo IS NOT NULL
    BEGIN
        IF LTRIM(RTRIM(@motor_codigo)) = '' SET @quita_motor = 1;
        ELSE
        BEGIN
            SELECT @motor_id = motor_id FROM dbo.Motores WHERE codigo = UPPER(LTRIM(RTRIM(@motor_codigo)));
            IF @motor_id IS NULL THROW 50404, N'El motor no existe.', 1;
        END
    END

    BEGIN TRANSACTION;

    DECLARE @inversor_id UNIQUEIDENTIFIER, @m_ant NVARCHAR(100), @mod_ant SMALLINT;
    SELECT @inversor_id = inversor_id, @m_ant = modelo, @mod_ant = modelo_inversor_id
    FROM dbo.Inversores WITH (UPDLOCK, HOLDLOCK) WHERE serie = @serie;

    IF @motor_id IS NOT NULL AND EXISTS (SELECT 1 FROM dbo.Inversores WHERE motor_id = @motor_id AND (@inversor_id IS NULL OR inversor_id <> @inversor_id))
        THROW 50409, N'MOTOR_CON_INVERSOR: ese motor ya tiene otro inversor propio.', 1;

    DECLARE @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);

    IF @inversor_id IS NULL
    BEGIN
        SET @creado = 1;
        IF @modelo_id IS NULL
        BEGIN
            SET @n = (SELECT COUNT(*) FROM dbo.ModelosInversor WHERE modelo = @modelo AND (@marca IS NULL OR marca = @marca));
            IF @n = 0 THROW 50400, N'MODELO_DESCONOCIDO: el modelo de inversor no existe; registrelo con sp_vx_modelo_inversor_guardar o indique @perfil_codigo.', 1;
            IF @n > 1 THROW 50400, N'Varios modelos de inversor coinciden con ese nombre: indique @marca.', 1;
            SELECT @modelo_id = modelo_inversor_id FROM dbo.ModelosInversor WHERE modelo = @modelo AND (@marca IS NULL OR marca = @marca);
        END
        SELECT @modelo = modelo FROM dbo.ModelosInversor WHERE modelo_inversor_id = @modelo_id;   -- texto = modelo resuelto
        INSERT INTO dbo.Inversores (modelo, serie, modelo_inversor_id, corriente_nominal_ca, corriente_motor_programada_ca, direccion_modbus,
                                    potencia_kw, firmware, motor_id)
        VALUES (@modelo, @serie, @modelo_id, @corriente_nominal_ca, @corriente_motor_programada_ca, @direccion_modbus, @potencia_kw, @firmware, @motor_id);

        SET @despues = (SELECT @serie AS serie, @modelo AS modelo, @modelo_id AS modelo_inversor_id, @motor_codigo AS motor FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'INVERSOR_REGISTRAR', 'Inversores', @serie,
                                      NULL, @despues, @motivo, @ip_origen;
    END
    ELSE
    BEGIN
        SET @antes = (SELECT serie, modelo, modelo_inversor_id, corriente_nominal_ca, corriente_motor_programada_ca, direccion_modbus, potencia_kw, firmware, motor_id
                      FROM dbo.Inversores WHERE inversor_id = @inversor_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);

        -- Sin @perfil_codigo: si el nombre (o la marca) pedido difiere del modelo actual, se resuelve por nombre como al registrar
        IF @modelo_id IS NULL
        BEGIN
            DECLARE @cur_modelo NVARCHAR(100), @cur_marca NVARCHAR(60);
            SELECT @cur_modelo = modelo, @cur_marca = marca FROM dbo.ModelosInversor WHERE modelo_inversor_id = @mod_ant;
            IF @cur_modelo IS NULL OR @modelo <> @cur_modelo OR (@marca IS NOT NULL AND @marca <> @cur_marca)
            BEGIN
                SET @n = (SELECT COUNT(*) FROM dbo.ModelosInversor WHERE modelo = @modelo AND (@marca IS NULL OR marca = @marca));
                IF @n = 0 THROW 50400, N'MODELO_DESCONOCIDO: el modelo de inversor no existe; registrelo con sp_vx_modelo_inversor_guardar o indique @perfil_codigo.', 1;
                IF @n > 1 THROW 50400, N'Varios modelos de inversor coinciden con ese nombre: indique @marca.', 1;
                SELECT @modelo_id = modelo_inversor_id FROM dbo.ModelosInversor WHERE modelo = @modelo AND (@marca IS NULL OR marca = @marca);
            END
        END

        UPDATE dbo.Inversores
        SET modelo = (SELECT mm.modelo FROM dbo.ModelosInversor mm WHERE mm.modelo_inversor_id = ISNULL(@modelo_id, @mod_ant)),
            modelo_inversor_id = ISNULL(@modelo_id, modelo_inversor_id),
            corriente_nominal_ca = ISNULL(@corriente_nominal_ca, corriente_nominal_ca),
            corriente_motor_programada_ca = ISNULL(@corriente_motor_programada_ca, corriente_motor_programada_ca),
            direccion_modbus = ISNULL(@direccion_modbus, direccion_modbus), potencia_kw = ISNULL(@potencia_kw, potencia_kw),
            firmware = ISNULL(@firmware, firmware),
            motor_id = CASE WHEN @quita_motor = 1 THEN NULL ELSE ISNULL(@motor_id, motor_id) END
        WHERE inversor_id = @inversor_id;

        SET @despues = (SELECT serie, modelo, modelo_inversor_id, corriente_nominal_ca, corriente_motor_programada_ca, direccion_modbus, potencia_kw, firmware, motor_id
                        FROM dbo.Inversores WHERE inversor_id = @inversor_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        IF @antes = @despues
        BEGIN
            COMMIT TRANSACTION;
            SELECT i.serie, i.modelo, pr.codigo AS perfil, CAST(0 AS BIT) AS creado, CAST(0 AS BIT) AS cambio, mi.marca, mo.codigo AS motor
            FROM dbo.Inversores i JOIN dbo.ModelosInversor mi ON mi.modelo_inversor_id = i.modelo_inversor_id
            OUTER APPLY (SELECT TOP (1) p.codigo FROM dbo.PerfilesRegistros p WHERE p.modelo_inversor = mi.modelo) pr
            LEFT JOIN dbo.Motores mo ON mo.motor_id = i.motor_id
            WHERE i.serie = @serie;
            RETURN;
        END
        EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'INVERSOR_EDITAR', 'Inversores', @serie,
                                      @antes, @despues, @motivo, @ip_origen;
    END

    COMMIT TRANSACTION;

    SELECT i.serie, i.modelo, pr.codigo AS perfil, @creado AS creado, CAST(1 AS BIT) AS cambio, mi.marca, mo.codigo AS motor
    FROM dbo.Inversores i JOIN dbo.ModelosInversor mi ON mi.modelo_inversor_id = i.modelo_inversor_id
    OUTER APPLY (SELECT TOP (1) p.codigo FROM dbo.PerfilesRegistros p WHERE p.modelo_inversor = mi.modelo) pr
    LEFT JOIN dbo.Motores mo ON mo.motor_id = i.motor_id
    WHERE i.serie = @serie;
END
GO
