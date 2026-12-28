SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__seguridad.guardar_usuario.sql  (F07, esquema v2; version de R__sp_vx_usuario_guardar.sql)
-- ESCRITA, SIN APLICAR. Edita un usuario existente: nombre, correo, rol y activo. NO toca claves (eso es de usuario_crear / restablecer) ni la ficha de tecnico (mantenimiento.guardar_tecnico).
--   @username usuario a editar (50404 si no existe; no se cambia). @nombre NULL = sin cambio. @email NULL = sin cambio; N'' = quitar el correo; unico (50409); formato basico (50400).
--   @rol_codigo NULL = sin cambio; rol activo de seguridad.Roles (50400); el usuario queda con ESE unico rol. @activo NULL = sin cambio (no se borra). @motivo obligatorio (50400).
-- Actor activo con rol ADMINISTRADOR o ING_MANTENIMIENTO (si no, DENEGADO + 50403). Reglas DENEGADO + 50403: solo un ADMINISTRADOR modifica a otro ADMINISTRADOR o asigna ese rol;
-- el actor no se desactiva ni se quita su propio rol ADMINISTRADOR. Rechazos 50400 / 50404 / 50409 se auditan como FALLO. Sin cambios reales: cambio = 0 y no audita el exito.
-- Audita USUARIO_EDITAR con antes/despues (sin claves). Devuelve: usuario_id, username, nombre, email, rol, activo, cambio (0/1).
-- SIN CAMBIO DE FIRMA (@actor_id, @username, @nombre, @email, @rol_codigo, @activo, @motivo, @ip_origen; lo que envia admin-tablas, ficha USUARIO). Tamanos: nombre 200, email 300 (columnas v2).
-- CAMBIOS: dbo.Usuarios/UsuarioRoles/Roles/Auditoria -> v2.*; auditoria de exito: seguridad.auditar (era sp_vx_planta_auditar). Se puede editar tambien una persona sin cuenta (puede_entrar = 0).
-- Requiere R__seguridad.verificar_actor.sql. REVERSA: DROP PROCEDURE seguridad.guardar_usuario;
-- ============================================================
CREATE OR ALTER PROCEDURE seguridad.guardar_usuario
    @actor_id   UNIQUEIDENTIFIER,
    @username   VARCHAR(50)   = NULL,
    @nombre     NVARCHAR(200) = NULL,
    @email      NVARCHAR(300) = NULL,
    @rol_codigo VARCHAR(50)   = NULL,
    @activo     BIT           = NULL,
    @motivo     NVARCHAR(300),
    @ip_origen  VARCHAR(45)   = NULL,
    @usuario_id UNIQUEIDENTIFIER = NULL     -- V105: en lugar de @username
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @contexto       VARCHAR(20) = CASE WHEN DB_NAME() LIKE N'%DEMO' THEN 'DEMO' ELSE 'REAL' END;
    DECLARE @actor_username NVARCHAR(100);
    DECLARE @actor_es_admin BIT = 0;
    DECLARE @actor_puede    BIT = 0;
    DECLARE @borrar_email   BIT = 0;
    DECLARE @msg            NVARCHAR(300);

    IF @usuario_id IS NOT NULL
    BEGIN
        SET @username = NULL;
        SELECT @username = username FROM seguridad.Usuarios WHERE usuario_id = @usuario_id;
        IF @username IS NULL THROW 50404, N'El usuario no existe.', 1;
    END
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
    FROM seguridad.Usuarios u
    LEFT JOIN seguridad.UsuarioRoles ur ON ur.usuario_id = u.usuario_id
    LEFT JOIN seguridad.Roles r         ON r.rol_id = ur.rol_id AND r.activo = 1
    WHERE u.usuario_id = @actor_id AND u.activo = 1
    GROUP BY u.username;

    IF @actor_puede = 0
    BEGIN
        INSERT INTO seguridad.Auditoria
            (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, ip_origen)
        VALUES
            (CASE WHEN @actor_username IS NULL THEN NULL ELSE @actor_id END, @actor_username,
             'USUARIO_EDITAR', 'Usuarios', @username, 'DENEGADO', @contexto,
             N'Sin rol para editar usuarios.', @ip_origen);
        THROW 50403, N'No tienes permiso para esta accion.', 1;
    END

    -- Validaciones de entrada (50400): se auditan como FALLO
    SET @msg = CASE
        WHEN @motivo IS NULL THEN N'El motivo es obligatorio.'
        WHEN @username IS NULL OR @username = '' THEN N'Indica el usuario a editar.'
        WHEN @email IS NOT NULL AND (@email LIKE N'% %' OR @email NOT LIKE N'_%@_%._%') THEN N'El correo no es valido.'
        END;
    IF @msg IS NULL AND @nombre IS NULL AND @email IS NULL AND @borrar_email = 0 AND @rol_codigo IS NULL AND @activo IS NULL
        SET @msg = N'No hay nada que cambiar: indica nombre, correo, rol o activo.';

    DECLARE @rol_id UNIQUEIDENTIFIER;
    IF @msg IS NULL AND @rol_codigo IS NOT NULL
    BEGIN
        SELECT @rol_id = rol_id FROM seguridad.Roles WHERE codigo = @rol_codigo AND activo = 1;
        IF @rol_id IS NULL SET @msg = N'Rol no valido.';
    END

    IF @msg IS NOT NULL
    BEGIN
        INSERT INTO seguridad.Auditoria
            (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, ip_origen)
        VALUES (@actor_id, @actor_username, 'USUARIO_EDITAR', 'Usuarios', @username, 'FALLO', @contexto, @msg, @ip_origen);
        THROW 50400, @msg, 1;
    END

    -- Usuario a editar
    DECLARE @uid UNIQUEIDENTIFIER, @nom_ant NVARCHAR(200), @mail_ant NVARCHAR(300), @act_ant BIT;
    SELECT @uid = usuario_id, @nom_ant = nombre, @mail_ant = email, @act_ant = activo
    FROM seguridad.Usuarios WHERE username = @username;
    IF @uid IS NULL
    BEGIN
        INSERT INTO seguridad.Auditoria
            (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, ip_origen)
        VALUES (@actor_id, @actor_username, 'USUARIO_EDITAR', 'Usuarios', @username, 'FALLO', @contexto, N'El usuario no existe.', @ip_origen);
        THROW 50404, N'El usuario no existe.', 1;
    END

    IF EXISTS (SELECT 1 FROM seguridad.Usuarios WHERE usuario_id = @uid AND retirado_en IS NOT NULL)
    BEGIN
        INSERT INTO seguridad.Auditoria
            (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, motivo, ip_origen)
        VALUES (@actor_id, @actor_username, 'USUARIO_EDITAR', 'Usuarios', CAST(@uid AS NVARCHAR(100)), 'DENEGADO', @contexto,
                N'El usuario fue retirado.', @motivo, @ip_origen);
        THROW 50409, N'El usuario fue retirado; no se puede editar ni reactivar.', 1;
    END

    DECLARE @es_propio BIT = CASE WHEN @uid = @actor_id THEN 1 ELSE 0 END;
    DECLARE @obj_es_admin BIT = CASE WHEN EXISTS (SELECT 1 FROM seguridad.UsuarioRoles ur JOIN seguridad.Roles r ON r.rol_id = ur.rol_id
                                                  WHERE ur.usuario_id = @uid AND r.codigo = 'ADMINISTRADOR') THEN 1 ELSE 0 END;

    -- Reglas de jerarquia (DENEGADO, 50403)
    SET @msg = CASE
        WHEN @obj_es_admin = 1 AND @actor_es_admin = 0 AND @es_propio = 0
            THEN N'Solo un administrador modifica a otro administrador.'
        WHEN @rol_codigo = 'ADMINISTRADOR' AND @actor_es_admin = 0
            THEN N'Solo un administrador asigna el rol administrador.'
        WHEN @es_propio = 1 AND @activo = 0
            THEN N'No puedes suspenderte a ti mismo.'
        WHEN @es_propio = 1 AND @obj_es_admin = 1 AND @rol_codigo IS NOT NULL AND @rol_codigo <> 'ADMINISTRADOR'
            THEN N'No puedes quitarte tu propio rol de administrador.'
        END;
    IF @msg IS NOT NULL
    BEGIN
        INSERT INTO seguridad.Auditoria
            (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, motivo, ip_origen)
        VALUES (@actor_id, @actor_username, 'USUARIO_EDITAR', 'Usuarios', CAST(@uid AS NVARCHAR(100)), 'DENEGADO', @contexto, @msg, @motivo, @ip_origen);
        THROW 50403, @msg, 1;
    END

    -- Correo unico (50409)
    IF @email IS NOT NULL AND EXISTS (SELECT 1 FROM seguridad.Usuarios WHERE email = @email AND usuario_id <> @uid)
    BEGIN
        INSERT INTO seguridad.Auditoria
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
        FROM seguridad.Usuarios WITH (UPDLOCK, HOLDLOCK) WHERE usuario_id = @uid;
        SELECT @n_roles = COUNT(*), @rol_ant = MIN(r.codigo)
        FROM seguridad.UsuarioRoles ur JOIN seguridad.Roles r ON r.rol_id = ur.rol_id WHERE ur.usuario_id = @uid;

        DECLARE @nom_nuevo  NVARCHAR(200) = ISNULL(@nombre, @nom_ant);
        DECLARE @mail_nuevo NVARCHAR(300) = CASE WHEN @borrar_email = 1 THEN NULL ELSE ISNULL(@email, @mail_ant) END;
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

            UPDATE seguridad.Usuarios SET nombre = @nom_nuevo, email = @mail_nuevo, activo = @act_nuevo WHERE usuario_id = @uid;

            IF @rol_codigo IS NOT NULL AND NOT (@n_roles = 1 AND @rol_ant = @rol_codigo)
            BEGIN
                DELETE FROM seguridad.UsuarioRoles WHERE usuario_id = @uid;
                INSERT INTO seguridad.UsuarioRoles (usuario_id, rol_id, asignado_por) VALUES (@uid, @rol_id, @actor_id);
            END

            -- V105: siempre queda un administrador activo (dos cambios a la vez)
            IF @obj_es_admin = 1 AND NOT EXISTS (SELECT 1 FROM seguridad.Usuarios u WITH (UPDLOCK, HOLDLOCK)
                    JOIN seguridad.UsuarioRoles ur ON ur.usuario_id = u.usuario_id
                    JOIN seguridad.Roles r ON r.rol_id = ur.rol_id AND r.activo = 1
                    WHERE r.codigo = 'ADMINISTRADOR' AND u.activo = 1 AND u.puede_entrar = 1)
                THROW 50409, N'Debe quedar al menos un administrador activo.', 1;

            SET @despues = (SELECT @username AS username, @nom_nuevo AS nombre, @mail_nuevo AS email, @rol_nuevo AS rol, @act_nuevo AS activo
                            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);

            DECLARE @ent NVARCHAR(400) = @username;
            EXEC seguridad.auditar @actor_id, @actor_username, @contexto, 'USUARIO_EDITAR', 'Usuarios',
                                      @ent, @antes, @despues, @motivo, @ip_origen;
            SET @cambio = 1;
            COMMIT TRANSACTION;
        END
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH

    SELECT u.usuario_id, u.username, u.nombre, u.email,
           (SELECT MIN(r.codigo) FROM seguridad.UsuarioRoles ur JOIN seguridad.Roles r ON r.rol_id = ur.rol_id WHERE ur.usuario_id = u.usuario_id) AS rol,
           u.activo, @cambio AS cambio
    FROM seguridad.Usuarios u WHERE u.usuario_id = @uid;
END
GO
GO
