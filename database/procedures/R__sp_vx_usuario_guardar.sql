SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_usuario_guardar.sql  (F07, mejora 19; requiere V046)
-- Edita un usuario existente: nombre, correo, rol y activo. NO toca contrasenas (eso es de usuario_crear / restablecer).
--   @username   usuario a editar (50404 si no existe). No se cambia el nombre de usuario.
--   @nombre     NULL = sin cambio.
--   @email      NULL = sin cambio; N'' = quitar el correo. Unico (50409). Formato basico (50400).
--   @rol_codigo NULL = sin cambio; rol activo de dbo.Roles (50400). El usuario queda con ESE unico rol.
--   @activo     NULL = sin cambio; 1/0 (no se borra).
--   @motivo     obligatorio (50400).
-- Quien edita (@actor_id) esta activo y es ADMINISTRADOR o ING_MANTENIMIENTO; si no, DENEGADO y 50403 (igual que usuario_crear).
-- Reglas (todas DENEGADO + 50403, auditadas):
--   1. Solo un ADMINISTRADOR modifica a otro usuario que ya es ADMINISTRADOR.
--   2. Solo un ADMINISTRADOR asigna el rol ADMINISTRADOR.
--   3. El actor no puede desactivarse a si mismo ni quitarse su propio rol ADMINISTRADOR.
-- Rechazos de validacion (50400 / 50404 / 50409) tambien se auditan, con resultado FALLO (Auditoria no admite 'ERROR').
-- Sin cambios reales: cambio = 0 y no audita el exito. Audita USUARIO_EDITAR con antes/despues (sin contrasena ni hash).
-- Devuelve: usuario_id, username, nombre, email, rol, activo, cambio (0/1).
-- Re-ejecutable (CREATE OR ALTER).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_usuario_guardar
    @actor_id   UNIQUEIDENTIFIER,
    @username   VARCHAR(50),
    @nombre     NVARCHAR(100) = NULL,
    @email      NVARCHAR(150) = NULL,
    @rol_codigo VARCHAR(50)   = NULL,
    @activo     BIT           = NULL,
    @motivo     NVARCHAR(300),
    @ip_origen  VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @contexto       VARCHAR(20) = CASE DB_NAME() WHEN 'VERTEX_DEMO' THEN 'DEMO' ELSE 'REAL' END;
    DECLARE @actor_username NVARCHAR(50);
    DECLARE @actor_es_admin BIT = 0;
    DECLARE @actor_puede    BIT = 0;
    DECLARE @borrar_email   BIT = 0;
    DECLARE @msg            NVARCHAR(300);

    SET @username   = LTRIM(RTRIM(@username));
    SET @nombre     = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @motivo     = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    SET @rol_codigo = NULLIF(LTRIM(RTRIM(@rol_codigo)), '');
    IF @email IS NOT NULL
    BEGIN
        SET @email = LTRIM(RTRIM(@email));
        IF @email = N'' BEGIN SET @borrar_email = 1; SET @email = NULL; END
    END

    SELECT @actor_username = u.username,
           @actor_es_admin = MAX(CASE WHEN r.codigo = 'ADMINISTRADOR' THEN 1 ELSE 0 END),
           @actor_puede    = MAX(CASE WHEN r.codigo IN ('ADMINISTRADOR', 'ING_MANTENIMIENTO') THEN 1 ELSE 0 END)
    FROM dbo.Usuarios u
    LEFT JOIN dbo.UsuarioRoles ur ON ur.usuario_id = u.usuario_id
    LEFT JOIN dbo.Roles r         ON r.rol_id = ur.rol_id AND r.activo = 1
    WHERE u.usuario_id = @actor_id AND u.activo = 1
    GROUP BY u.username;

    IF @actor_puede = 0
    BEGIN
        INSERT INTO dbo.Auditoria
            (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, ip_origen)
        VALUES
            (CASE WHEN @actor_username IS NULL THEN NULL ELSE @actor_id END, @actor_username,
             'USUARIO_EDITAR', 'Usuarios', @username, 'DENEGADO', @contexto,
             N'Sin rol para editar usuarios.', @ip_origen);
        THROW 50403, N'No tienes permiso para esta acción.', 1;
    END

    -- Validaciones de entrada (50400): se auditan como FALLO
    SET @msg = CASE
        WHEN @motivo IS NULL THEN N'El motivo es obligatorio.'
        WHEN @username IS NULL OR @username = '' THEN N'Indica el usuario a editar.'
        WHEN @email IS NOT NULL AND (@email LIKE N'% %' OR @email NOT LIKE N'_%@_%._%') THEN N'El correo no es válido.'
        END;
    IF @msg IS NULL AND @nombre IS NULL AND @email IS NULL AND @borrar_email = 0 AND @rol_codigo IS NULL AND @activo IS NULL
        SET @msg = N'No hay nada que cambiar: indica nombre, correo, rol o activo.';

    DECLARE @rol_id UNIQUEIDENTIFIER;
    IF @msg IS NULL AND @rol_codigo IS NOT NULL
    BEGIN
        SELECT @rol_id = rol_id FROM dbo.Roles WHERE codigo = @rol_codigo AND activo = 1;
        IF @rol_id IS NULL SET @msg = N'Rol no válido.';
    END

    IF @msg IS NOT NULL
    BEGIN
        INSERT INTO dbo.Auditoria
            (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, ip_origen)
        VALUES (@actor_id, @actor_username, 'USUARIO_EDITAR', 'Usuarios', @username, 'FALLO', @contexto, @msg, @ip_origen);
        THROW 50400, @msg, 1;
    END

    -- Usuario a editar
    DECLARE @uid UNIQUEIDENTIFIER, @nom_ant NVARCHAR(100), @mail_ant NVARCHAR(150), @act_ant BIT;
    SELECT @uid = usuario_id, @nom_ant = nombre, @mail_ant = email, @act_ant = activo
    FROM dbo.Usuarios WHERE username = @username;
    IF @uid IS NULL
    BEGIN
        INSERT INTO dbo.Auditoria
            (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, ip_origen)
        VALUES (@actor_id, @actor_username, 'USUARIO_EDITAR', 'Usuarios', @username, 'FALLO', @contexto, N'El usuario no existe.', @ip_origen);
        THROW 50404, N'El usuario no existe.', 1;
    END

    DECLARE @es_propio BIT = CASE WHEN @uid = @actor_id THEN 1 ELSE 0 END;
    DECLARE @obj_es_admin BIT = CASE WHEN EXISTS (SELECT 1 FROM dbo.UsuarioRoles ur JOIN dbo.Roles r ON r.rol_id = ur.rol_id
                                                  WHERE ur.usuario_id = @uid AND r.codigo = 'ADMINISTRADOR') THEN 1 ELSE 0 END;

    -- Reglas de jerarquia (DENEGADO, 50403)
    SET @msg = CASE
        WHEN @obj_es_admin = 1 AND @actor_es_admin = 0 AND @es_propio = 0
            THEN N'Solo un administrador modifica a otro administrador.'
        WHEN @rol_codigo = 'ADMINISTRADOR' AND @actor_es_admin = 0
            THEN N'Solo un administrador asigna el rol administrador.'
        WHEN @es_propio = 1 AND @activo = 0
            THEN N'No puedes desactivarte a ti mismo.'
        WHEN @es_propio = 1 AND @obj_es_admin = 1 AND @rol_codigo IS NOT NULL AND @rol_codigo <> 'ADMINISTRADOR'
            THEN N'No puedes quitarte tu propio rol de administrador.'
        END;
    IF @msg IS NOT NULL
    BEGIN
        INSERT INTO dbo.Auditoria
            (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, motivo, ip_origen)
        VALUES (@actor_id, @actor_username, 'USUARIO_EDITAR', 'Usuarios', CAST(@uid AS NVARCHAR(100)), 'DENEGADO', @contexto, @msg, @motivo, @ip_origen);
        THROW 50403, @msg, 1;
    END

    -- Correo unico (50409)
    IF @email IS NOT NULL AND EXISTS (SELECT 1 FROM dbo.Usuarios WHERE email = @email AND usuario_id <> @uid)
    BEGIN
        INSERT INTO dbo.Auditoria
            (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, motivo, ip_origen)
        VALUES (@actor_id, @actor_username, 'USUARIO_EDITAR', 'Usuarios', CAST(@uid AS NVARCHAR(100)), 'FALLO', @contexto,
                N'Ya existe un usuario con ese correo.', @motivo, @ip_origen);
        THROW 50409, N'Ya existe un usuario con ese correo.', 1;
    END

    DECLARE @antes NVARCHAR(MAX), @despues NVARCHAR(MAX), @cambio BIT = 0;
    DECLARE @rol_ant VARCHAR(50), @n_roles INT;

    BEGIN TRY
        BEGIN TRANSACTION;

        -- Estado actual bajo bloqueo
        SELECT @nom_ant = nombre, @mail_ant = email, @act_ant = activo
        FROM dbo.Usuarios WITH (UPDLOCK, HOLDLOCK) WHERE usuario_id = @uid;
        SELECT @n_roles = COUNT(*), @rol_ant = MIN(r.codigo)
        FROM dbo.UsuarioRoles ur JOIN dbo.Roles r ON r.rol_id = ur.rol_id WHERE ur.usuario_id = @uid;

        DECLARE @nom_nuevo  NVARCHAR(100) = ISNULL(@nombre, @nom_ant);
        DECLARE @mail_nuevo NVARCHAR(150) = CASE WHEN @borrar_email = 1 THEN NULL ELSE ISNULL(@email, @mail_ant) END;
        DECLARE @act_nuevo  BIT           = ISNULL(@activo, @act_ant);
        DECLARE @rol_nuevo  VARCHAR(50)   = ISNULL(@rol_codigo, @rol_ant);

        IF @nom_nuevo = @nom_ant AND ISNULL(@mail_nuevo, N'') = ISNULL(@mail_ant, N'') AND @act_nuevo = @act_ant
           AND (@rol_codigo IS NULL OR (@n_roles = 1 AND @rol_ant = @rol_codigo))
        BEGIN
            COMMIT TRANSACTION;
        END
        ELSE
        BEGIN
            SET @antes = (SELECT @username AS username, @nom_ant AS nombre, @mail_ant AS email, @rol_ant AS rol, @act_ant AS activo
                          FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);

            UPDATE dbo.Usuarios SET nombre = @nom_nuevo, email = @mail_nuevo, activo = @act_nuevo WHERE usuario_id = @uid;

            IF @rol_codigo IS NOT NULL AND NOT (@n_roles = 1 AND @rol_ant = @rol_codigo)
            BEGIN
                DELETE FROM dbo.UsuarioRoles WHERE usuario_id = @uid;
                INSERT INTO dbo.UsuarioRoles (usuario_id, rol_id, asignado_por) VALUES (@uid, @rol_id, @actor_id);
            END

            SET @despues = (SELECT @username AS username, @nom_nuevo AS nombre, @mail_nuevo AS email, @rol_nuevo AS rol, @act_nuevo AS activo
                            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);

            EXEC dbo.sp_vx_planta_auditar @actor_id, @actor_username, @contexto, 'USUARIO_EDITAR', 'Usuarios',
                                          @username, @antes, @despues, @motivo, @ip_origen;
            SET @cambio = 1;
            COMMIT TRANSACTION;
        END
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH

    SELECT u.usuario_id, u.username, u.nombre, u.email,
           (SELECT MIN(r.codigo) FROM dbo.UsuarioRoles ur JOIN dbo.Roles r ON r.rol_id = ur.rol_id WHERE ur.usuario_id = u.usuario_id) AS rol,
           u.activo, @cambio AS cambio
    FROM dbo.Usuarios u WHERE u.usuario_id = @uid;
END
GO
