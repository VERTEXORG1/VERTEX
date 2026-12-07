SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__sp_vx_rol_guardar.sql  (F07 / S3, V029)
-- Alta o edicion de un rol (dbo.Roles). Solo ADMINISTRADOR (50403). Clave: @codigo (MAYUSCULAS, A-Z 0-9 _, 3 a 50).
--   - Al crear: @nombre obligatorio (50400). NULL conserva el valor actual en una edicion.
--   - ADMINISTRADOR no se desactiva (50400). @motivo obligatorio (50400). Nada cambia: cambio = 0 y no audita.
-- Audita ROL_GUARDAR con antes/despues. Devuelve: codigo, nombre, descripcion, activo, creado (0/1), cambio (0/1).
-- Re-ejecutable (CREATE OR ALTER). Requiere V029 (accion de auditoria).
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_rol_guardar
    @actor_id    UNIQUEIDENTIFIER,
    @codigo      VARCHAR(50),
    @nombre      NVARCHAR(100) = NULL,
    @descripcion NVARCHAR(500) = NULL,
    @activo      BIT           = NULL,
    @motivo      NVARCHAR(300),
    @ip_origen   VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @codigo = UPPER(LTRIM(RTRIM(@codigo)));
    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'ROL_GUARDAR', 'Roles', @codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @codigo IS NULL OR LEN(@codigo) < 3 OR @codigo LIKE '%[^A-Z0-9_]%'
        THROW 50400, N'El codigo del rol debe tener 3 a 50 caracteres: letras mayusculas, numeros o guion bajo.', 1;
    IF @codigo = 'ADMINISTRADOR' AND @activo = 0
        THROW 50400, N'El rol ADMINISTRADOR no se puede desactivar.', 1;

    BEGIN TRANSACTION;
    DECLARE @rol_id UNIQUEIDENTIFIER, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
    SELECT @rol_id = rol_id FROM dbo.Roles WITH (UPDLOCK, HOLDLOCK) WHERE codigo = @codigo;

    IF @rol_id IS NULL
    BEGIN
        IF @nombre IS NULL THROW 50400, N'El nombre del rol es obligatorio al crearlo.', 1;
        INSERT INTO dbo.Roles (codigo, nombre, descripcion, activo) VALUES (@codigo, @nombre, @descripcion, ISNULL(@activo, 1));
        SET @creado = 1;
    END
    ELSE
    BEGIN
        SET @antes = (SELECT codigo, nombre, descripcion, activo FROM dbo.Roles WHERE rol_id = @rol_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        IF (@nombre IS NULL OR @nombre = (SELECT nombre FROM dbo.Roles WHERE rol_id = @rol_id))
           AND (@descripcion IS NULL OR @descripcion = ISNULL((SELECT descripcion FROM dbo.Roles WHERE rol_id = @rol_id), N''))
           AND (@activo IS NULL OR @activo = (SELECT activo FROM dbo.Roles WHERE rol_id = @rol_id))
        BEGIN
            COMMIT TRANSACTION;
            SELECT codigo, nombre, descripcion, activo, CAST(0 AS BIT) AS creado, CAST(0 AS BIT) AS cambio FROM dbo.Roles WHERE rol_id = @rol_id;
            RETURN;
        END
        UPDATE dbo.Roles SET nombre = ISNULL(@nombre, nombre), descripcion = ISNULL(@descripcion, descripcion), activo = ISNULL(@activo, activo)
        WHERE rol_id = @rol_id;
    END

    SET @despues = (SELECT codigo, nombre, descripcion, activo FROM dbo.Roles WHERE codigo = @codigo FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'ROL_GUARDAR', 'Roles', @codigo, @antes, @despues, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT codigo, nombre, descripcion, activo, @creado AS creado, CAST(1 AS BIT) AS cambio FROM dbo.Roles WHERE codigo = @codigo;
END
GO
