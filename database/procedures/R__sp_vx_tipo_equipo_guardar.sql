SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_tipo_equipo_guardar.sql  (F07 · S2 · V018)
-- Alta o edicion de un tipo de equipo (CERO, MOTOR_TRAMO_CORREA, ...). Solo administrador (50403).
-- Clave: @codigo. Al crear: @nombre obligatorio; es_movil y usa_roles toman el DEFAULT de la tabla si no se envian.
-- NULL conserva el valor actual. Cambiar es_movil de un tipo con equipos en tramo o sin tramo no los modifica:
-- la coherencia (movil => sin tramo) se valida al guardar cada equipo (sp_vx_equipo_guardar).
-- @motivo obligatorio. Nada cambia: cambio = 0. Audita TIPO_EQUIPO_GUARDAR.
-- Devuelve: tipo_equipo_codigo, tipo_equipo_num, nombre, es_movil, usa_roles, prefijo_codigo, activo, creado, cambio.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_tipo_equipo_guardar
    @actor_id       UNIQUEIDENTIFIER,
    @codigo         VARCHAR(30),
    @nombre         NVARCHAR(100) = NULL,
    @descripcion    NVARCHAR(300) = NULL,
    @es_movil       BIT           = NULL,
    @usa_roles      BIT           = NULL,
    @prefijo_codigo VARCHAR(10)   = NULL,
    @activo         BIT           = NULL,
    @motivo         NVARCHAR(300),
    @ip_origen      VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @codigo = UPPER(NULLIF(LTRIM(RTRIM(@codigo)), ''));
    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'TIPO_EQUIPO_GUARDAR', 'TiposEquipo', @codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @codigo IS NULL THROW 50400, N'El codigo del tipo de equipo es obligatorio.', 1;

    BEGIN TRANSACTION;

    DECLARE @num SMALLINT, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
    SELECT @num = tipo_equipo_num FROM dbo.TiposEquipo WITH (UPDLOCK, HOLDLOCK) WHERE codigo = @codigo;

    IF @num IS NULL
    BEGIN
        IF @nombre IS NULL THROW 50400, N'El nombre del tipo de equipo es obligatorio.', 1;
        SET @creado = 1;
        INSERT INTO dbo.TiposEquipo (codigo, nombre) VALUES (@codigo, @nombre);
        SELECT @num = tipo_equipo_num FROM dbo.TiposEquipo WHERE codigo = @codigo;
    END
    ELSE
        SET @antes = (SELECT codigo, nombre, descripcion, es_movil, usa_roles, prefijo_codigo, activo FROM dbo.TiposEquipo WHERE tipo_equipo_num = @num
                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);

    UPDATE dbo.TiposEquipo
    SET nombre = ISNULL(@nombre, nombre), descripcion = ISNULL(@descripcion, descripcion), es_movil = ISNULL(@es_movil, es_movil),
        usa_roles = ISNULL(@usa_roles, usa_roles), prefijo_codigo = ISNULL(@prefijo_codigo, prefijo_codigo), activo = ISNULL(@activo, activo)
    WHERE tipo_equipo_num = @num;

    SET @despues = (SELECT codigo, nombre, descripcion, es_movil, usa_roles, prefijo_codigo, activo FROM dbo.TiposEquipo WHERE tipo_equipo_num = @num
                    FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'TIPO_EQUIPO_GUARDAR', 'TiposEquipo', @codigo,
                                      @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT codigo AS tipo_equipo_codigo, tipo_equipo_num, nombre, es_movil, usa_roles, prefijo_codigo, activo, @creado AS creado, @cambio AS cambio
    FROM dbo.TiposEquipo WHERE tipo_equipo_num = @num;
END
GO
