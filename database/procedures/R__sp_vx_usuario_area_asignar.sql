SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__sp_vx_usuario_area_asignar.sql  (F07 / S3, V029)
-- Asigna o quita un area a un usuario (dbo.UsuarioAreas), con cualquier rol. Solo ADMINISTRADOR (50403).
--   - @username (50404 si no existe), @area_codigo (50404 si no existe). @quitar = 1 quita la asignacion; 0 (defecto) la pone.
--   - @motivo obligatorio (50400). Ya asignada / ya sin asignar: cambio = 0 y no audita.
-- Audita USUARIO_AREA_ASIGNAR con antes/despues. Devuelve: username, area, asignada (0/1), cambio (0/1).
-- Re-ejecutable (CREATE OR ALTER). Requiere V029 (accion de auditoria).
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_usuario_area_asignar
    @actor_id    UNIQUEIDENTIFIER,
    @username    NVARCHAR(50),
    @area_codigo VARCHAR(30),
    @motivo      NVARCHAR(300),
    @quitar      BIT         = 0,
    @ip_origen   VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @username    = LTRIM(RTRIM(@username));
    SET @area_codigo = UPPER(LTRIM(RTRIM(@area_codigo)));
    SET @motivo      = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @actor_nombre NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'USUARIO_AREA_ASIGNAR', 'UsuarioAreas', @username, @ip_origen, @actor_nombre OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    DECLARE @usuario_id UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = @username);
    IF @usuario_id IS NULL THROW 50404, N'El usuario no existe.', 1;
    DECLARE @area_id UNIQUEIDENTIFIER = (SELECT area_id FROM dbo.Areas WHERE codigo = @area_codigo);
    IF @area_id IS NULL THROW 50404, N'El area no existe.', 1;

    BEGIN TRANSACTION;
    DECLARE @ya BIT = CASE WHEN EXISTS (SELECT 1 FROM dbo.UsuarioAreas WITH (UPDLOCK, HOLDLOCK) WHERE usuario_id = @usuario_id AND area_id = @area_id) THEN 1 ELSE 0 END;
    IF @ya = (CASE WHEN @quitar = 1 THEN 0 ELSE 1 END)
    BEGIN
        COMMIT TRANSACTION;
        SELECT @username AS username, @area_codigo AS area, @ya AS asignada, CAST(0 AS BIT) AS cambio;
        RETURN;
    END

    IF @quitar = 1 DELETE FROM dbo.UsuarioAreas WHERE usuario_id = @usuario_id AND area_id = @area_id;
    ELSE INSERT INTO dbo.UsuarioAreas (usuario_id, area_id) VALUES (@usuario_id, @area_id);

    DECLARE @antes NVARCHAR(MAX) = (SELECT @username AS username, @area_codigo AS area, @ya AS asignada FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @despues NVARCHAR(MAX) = (SELECT @username AS username, @area_codigo AS area, CAST(CASE WHEN @quitar = 1 THEN 0 ELSE 1 END AS BIT) AS asignada FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @ent NVARCHAR(100) = @username + N'/' + @area_codigo;
    EXEC dbo.sp_vx_planta_auditar @actor_id, @actor_nombre, @contexto, 'USUARIO_AREA_ASIGNAR', 'UsuarioAreas', @ent, @antes, @despues, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT @username AS username, @area_codigo AS area, CAST(CASE WHEN @quitar = 1 THEN 0 ELSE 1 END AS BIT) AS asignada, CAST(1 AS BIT) AS cambio;
END
GO
