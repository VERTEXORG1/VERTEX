SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'Solo se aplica en VERTEX_V2.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- ============================================================
-- R__sp_vx_rol_guardar_v2.sql  (F07, esquema v2; version de R__sp_vx_rol_guardar.sql)
-- ESCRITA, SIN APLICAR. Alta o edicion de un rol (v2.Roles). Solo ADMINISTRADOR (50403). @motivo obligatorio (50400). El codigo es la clave (3 a 50: A-Z, 0-9, _).
-- Al crear @nombre es obligatorio; al editar NULL = sin cambio. ADMINISTRADOR no se desactiva (50400). Sin cambios reales: cambio = 0 y no audita. Audita ROL_GUARDAR (antes/despues).
-- Devuelve: codigo, nombre, descripcion, activo, creado (0/1), cambio (0/1).
-- SIN CAMBIO DE FIRMA (@actor_id, @codigo, @nombre, @descripcion, @activo, @motivo, @ip_origen; lo que envia admin-tablas para Roles). Los tamanos siguen las columnas v2 (nombre 200, descripcion 1000).
-- CAMBIOS: dbo.Roles -> v2.Roles (rol_id guid, igual). Actor: dbo.sp_vx_actor_verificar_v2 ('ADMINISTRADOR'); auditoria: dbo.sp_vx_auditar_v2.
-- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_rol_guardar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_rol_guardar_v2
    @actor_id    UNIQUEIDENTIFIER,
    @codigo      VARCHAR(50),
    @nombre      NVARCHAR(200)  = NULL,
    @descripcion NVARCHAR(1000) = NULL,
    @activo      BIT            = NULL,
    @motivo      NVARCHAR(300),
    @ip_origen   VARCHAR(45)    = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @codigo      = UPPER(LTRIM(RTRIM(@codigo)));
    SET @nombre      = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @descripcion = NULLIF(LTRIM(RTRIM(@descripcion)), N'');
    SET @motivo      = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'ROL_GUARDAR', 'Roles', @codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @codigo IS NULL OR LEN(@codigo) < 3 OR @codigo LIKE '%[^A-Z0-9_]%'
        THROW 50400, N'El codigo del rol debe tener 3 a 50 caracteres: letras mayusculas, numeros o guion bajo.', 1;
    IF @codigo = 'ADMINISTRADOR' AND @activo = 0
        THROW 50400, N'El rol ADMINISTRADOR no se puede desactivar.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;
        DECLARE @rol_id UNIQUEIDENTIFIER, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
        SELECT @rol_id = rol_id FROM v2.Roles WITH (UPDLOCK, HOLDLOCK) WHERE codigo = @codigo;

        IF @rol_id IS NULL
        BEGIN
            IF @nombre IS NULL THROW 50400, N'El nombre del rol es obligatorio al crearlo.', 1;
            INSERT INTO v2.Roles (codigo, nombre, descripcion, activo) VALUES (@codigo, @nombre, @descripcion, ISNULL(@activo, 1));
            SET @creado = 1;
        END
        ELSE
        BEGIN
            SET @antes = (SELECT codigo, nombre, descripcion, activo FROM v2.Roles WHERE rol_id = @rol_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
            IF (@nombre IS NULL OR @nombre = (SELECT nombre FROM v2.Roles WHERE rol_id = @rol_id))
               AND (@descripcion IS NULL OR @descripcion = ISNULL((SELECT descripcion FROM v2.Roles WHERE rol_id = @rol_id), N''))
               AND (@activo IS NULL OR @activo = (SELECT activo FROM v2.Roles WHERE rol_id = @rol_id))
            BEGIN
                COMMIT TRANSACTION;
                SELECT codigo, nombre, descripcion, activo, CAST(0 AS BIT) AS creado, CAST(0 AS BIT) AS cambio FROM v2.Roles WHERE rol_id = @rol_id;
                RETURN;
            END
            UPDATE v2.Roles SET nombre = ISNULL(@nombre, nombre), descripcion = ISNULL(@descripcion, descripcion), activo = ISNULL(@activo, activo)
            WHERE rol_id = @rol_id;
        END

        SET @despues = (SELECT codigo, nombre, descripcion, activo FROM v2.Roles WHERE codigo = @codigo FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'ROL_GUARDAR', 'Roles', @codigo, @antes, @despues, @motivo, @ip_origen;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH

    SELECT codigo, nombre, descripcion, activo, @creado AS creado, CAST(1 AS BIT) AS cambio FROM v2.Roles WHERE codigo = @codigo;
END
GO
SET NOEXEC OFF;
GO
