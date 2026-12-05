SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_funcion_motor_guardar.sql  (F07 · S2 · V018)
-- Alta o edicion de una funcion de motor de un tipo de equipo (BOMBA, AGITADOR, TRACCION_CORREA, ...).
-- Solo administrador (50403). Clave: (@tipo_equipo_codigo, @codigo). Tipo inexistente: 50404.
-- Al crear: @nombre obligatorio. NULL conserva el valor actual. @motivo obligatorio. Nada cambia: cambio = 0.
-- Audita FUNCION_MOTOR_GUARDAR. Devuelve: funcion_motor_id, tipo_equipo_codigo, codigo, nombre, activo, creado, cambio.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_funcion_motor_guardar
    @actor_id          UNIQUEIDENTIFIER,
    @tipo_equipo_codigo VARCHAR(30),
    @codigo            VARCHAR(20),
    @nombre            NVARCHAR(60) = NULL,
    @activo            BIT          = NULL,
    @motivo            NVARCHAR(300),
    @ip_origen         VARCHAR(45)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @codigo = UPPER(NULLIF(LTRIM(RTRIM(@codigo)), ''));
    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'FUNCION_MOTOR_GUARDAR', 'FuncionesMotor', @codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @codigo IS NULL THROW 50400, N'El codigo de la funcion es obligatorio.', 1;
    DECLARE @tipo SMALLINT = (SELECT tipo_equipo_num FROM dbo.TiposEquipo WHERE codigo = UPPER(LTRIM(RTRIM(@tipo_equipo_codigo))));
    IF @tipo IS NULL THROW 50404, N'El tipo de equipo no existe.', 1;

    BEGIN TRANSACTION;

    DECLARE @id SMALLINT, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
    SELECT @id = funcion_motor_id FROM dbo.FuncionesMotor WITH (UPDLOCK, HOLDLOCK) WHERE tipo_equipo_id = @tipo AND codigo = @codigo;

    IF @id IS NULL
    BEGIN
        IF @nombre IS NULL THROW 50400, N'El nombre de la funcion es obligatorio.', 1;
        SET @creado = 1;
        DECLARE @nueva TABLE (id SMALLINT);
        INSERT INTO dbo.FuncionesMotor (tipo_equipo_id, codigo, nombre) OUTPUT inserted.funcion_motor_id INTO @nueva VALUES (@tipo, @codigo, @nombre);
        SELECT @id = id FROM @nueva;
    END
    ELSE
        SET @antes = (SELECT codigo, nombre, activo FROM dbo.FuncionesMotor WHERE funcion_motor_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);

    UPDATE dbo.FuncionesMotor SET nombre = ISNULL(@nombre, nombre), activo = ISNULL(@activo, activo) WHERE funcion_motor_id = @id;

    SET @despues = (SELECT codigo, nombre, activo FROM dbo.FuncionesMotor WHERE funcion_motor_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'FUNCION_MOTOR_GUARDAR', 'FuncionesMotor', @codigo,
                                      @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT f.funcion_motor_id, t.codigo AS tipo_equipo_codigo, f.codigo, f.nombre, f.activo, @creado AS creado, @cambio AS cambio
    FROM dbo.FuncionesMotor f JOIN dbo.TiposEquipo t ON t.tipo_equipo_num = f.tipo_equipo_id WHERE f.funcion_motor_id = @id;
END
GO
