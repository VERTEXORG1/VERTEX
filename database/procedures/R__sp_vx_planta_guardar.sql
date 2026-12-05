SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_planta_guardar.sql  (F07 · S2 · V017)
-- Alta o edicion de una planta (consola Administracion > Tablas). Solo administrador (50403).
-- La clave es @codigo. Al crear, @nombre es obligatorio (50400); en una edicion, un parametro NULL
-- conserva el valor actual. zona_horaria, moneda y opera_24_7 toman el DEFAULT de la tabla si no se envian.
-- @motivo obligatorio (50400). Si nada cambia: cambio = 0 y no escribe Auditoria.
-- Audita PLANTA_GUARDAR con antes/despues.
-- Devuelve: planta_codigo, planta_num, nombre, ciudad, zona_horaria, moneda, opera_24_7, activo, creado (0/1), cambio (0/1).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_planta_guardar
    @actor_id     UNIQUEIDENTIFIER,
    @codigo       VARCHAR(20),
    @nombre       NVARCHAR(100) = NULL,
    @ciudad       NVARCHAR(80)  = NULL,
    @descripcion  NVARCHAR(300) = NULL,
    @zona_horaria VARCHAR(40)   = NULL,
    @moneda       CHAR(3)       = NULL,
    @opera_24_7   BIT           = NULL,
    @activo       BIT           = NULL,
    @motivo       NVARCHAR(300),
    @ip_origen    VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @codigo = UPPER(NULLIF(LTRIM(RTRIM(@codigo)), ''));
    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'PLANTA_GUARDAR', 'Plantas', @codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @codigo IS NULL THROW 50400, N'El codigo de la planta es obligatorio.', 1;

    BEGIN TRANSACTION;

    DECLARE @id UNIQUEIDENTIFIER, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
    SELECT @id = planta_id FROM dbo.Plantas WITH (UPDLOCK, HOLDLOCK) WHERE codigo = @codigo;

    IF @id IS NULL
    BEGIN
        IF @nombre IS NULL THROW 50400, N'El nombre de la planta es obligatorio.', 1;
        SET @creado = 1;
        DECLARE @nueva TABLE (planta_id UNIQUEIDENTIFIER);
        INSERT INTO dbo.Plantas (codigo, nombre) OUTPUT inserted.planta_id INTO @nueva VALUES (@codigo, @nombre);
        SELECT @id = planta_id FROM @nueva;
    END
    ELSE
        SET @antes = (SELECT codigo, nombre, descripcion, ciudad, zona_horaria, moneda, opera_24_7, activo
                      FROM dbo.Plantas WHERE planta_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);

    UPDATE dbo.Plantas
    SET nombre = ISNULL(@nombre, nombre), descripcion = ISNULL(@descripcion, descripcion), ciudad = ISNULL(@ciudad, ciudad),
        zona_horaria = ISNULL(@zona_horaria, zona_horaria), moneda = ISNULL(@moneda, moneda),
        opera_24_7 = ISNULL(@opera_24_7, opera_24_7), activo = ISNULL(@activo, activo)
    WHERE planta_id = @id;

    SET @despues = (SELECT codigo, nombre, descripcion, ciudad, zona_horaria, moneda, opera_24_7, activo
                    FROM dbo.Plantas WHERE planta_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);

    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'PLANTA_GUARDAR', 'Plantas', @codigo,
                                      @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT p.codigo AS planta_codigo, p.planta_num, p.nombre, p.ciudad, p.zona_horaria, p.moneda, p.opera_24_7, p.activo,
           @creado AS creado, @cambio AS cambio
    FROM dbo.Plantas p WHERE p.planta_id = @id;
END
GO
