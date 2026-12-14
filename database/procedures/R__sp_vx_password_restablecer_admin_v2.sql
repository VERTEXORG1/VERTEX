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
-- R__sp_vx_password_restablecer_admin_v2.sql  (F07, esquema v2; version de R__sp_vx_password_restablecer_admin.sql)
-- ESCRITA, SIN APLICAR. Un administrador (o ING_MANTENIMIENTO) asigna una clave temporal a otro usuario. Node genera la clave, la muestra una vez y envia solo su hash bcrypt.
-- Reglas (iguales al viejo): actor activo con rol ADMINISTRADOR o ING_MANTENIMIENTO (si no, DENEGADO + 50403); destino activo (50404) y distinto del actor (50400);
-- solo un ADMINISTRADOR restablece a otro ADMINISTRADOR (DENEGADO + 50403). Guarda el hash con cambio obligatorio y sin bloqueo. Audita RESTABLECER_PASSWORD (sin la clave ni el hash).
-- SIN CAMBIO DE FIRMA (@actor_id, @usuario_id, @password_hash, @ip_origen).
-- CAMBIOS: dbo.* -> v2.*. NUEVA regla (v2: personal fusionado en Usuarios): un destino con puede_entrar = 0 (tecnico sin cuenta) no se restablece: 50400
--   (la cuenta se habilita al crear el usuario con sp_vx_usuario_crear_v2, no dandole una clave).
-- REVERSA: DROP PROCEDURE dbo.sp_vx_password_restablecer_admin_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_password_restablecer_admin_v2
    @actor_id      UNIQUEIDENTIFIER,
    @usuario_id    UNIQUEIDENTIFIER,
    @password_hash NVARCHAR(255),
    @ip_origen     VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @contexto       VARCHAR(20)  = CASE WHEN DB_NAME() LIKE N'%DEMO' THEN 'DEMO' ELSE 'REAL' END;
    DECLARE @ahora          DATETIME2(3) = SYSUTCDATETIME();
    DECLARE @actor_username NVARCHAR(100);
    DECLARE @actor_es_admin BIT = 0;
    DECLARE @actor_puede    BIT = 0;
    DECLARE @username       NVARCHAR(100);
    DECLARE @destino_admin  BIT = 0;
    DECLARE @destino_entra  BIT = 0;

    SELECT @actor_username = u.username,
           @actor_es_admin = MAX(CASE WHEN r.codigo = 'ADMINISTRADOR' THEN 1 ELSE 0 END),
           @actor_puede    = MAX(CASE WHEN r.codigo IN ('ADMINISTRADOR', 'ING_MANTENIMIENTO') THEN 1 ELSE 0 END)
    FROM v2.Usuarios u
    LEFT JOIN v2.UsuarioRoles ur ON ur.usuario_id = u.usuario_id
    LEFT JOIN v2.Roles r         ON r.rol_id = ur.rol_id AND r.activo = 1
    WHERE u.usuario_id = @actor_id AND u.activo = 1
    GROUP BY u.username;

    IF @actor_puede = 0
    BEGIN
        INSERT INTO v2.Auditoria
            (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, ip_origen)
        VALUES
            (CASE WHEN @actor_username IS NULL THEN NULL ELSE @actor_id END, @actor_username,
             'RESTABLECER_PASSWORD', 'Usuarios', CAST(@usuario_id AS NVARCHAR(100)), 'DENEGADO', @contexto,
             N'Sin rol para restablecer contrasenas.', @ip_origen);
        THROW 50403, N'No tienes permiso para esta accion.', 1;
    END

    SELECT @username       = u.username,
           @destino_entra  = u.puede_entrar,
           @destino_admin  = MAX(CASE WHEN r.codigo = 'ADMINISTRADOR' THEN 1 ELSE 0 END)
    FROM v2.Usuarios u
    LEFT JOIN v2.UsuarioRoles ur ON ur.usuario_id = u.usuario_id
    LEFT JOIN v2.Roles r         ON r.rol_id = ur.rol_id AND r.activo = 1
    WHERE u.usuario_id = @usuario_id AND u.activo = 1
    GROUP BY u.username, u.puede_entrar;

    IF @username IS NULL
        THROW 50404, N'Usuario no encontrado.', 1;

    IF @usuario_id = @actor_id
        THROW 50400, N'Para tu propia cuenta usa el cambio de contrasena.', 1;

    IF @destino_entra = 0
        THROW 50400, N'Esa persona no tiene cuenta para entrar (tecnico sin acceso).', 1;

    IF @destino_admin = 1 AND @actor_es_admin = 0
    BEGIN
        INSERT INTO v2.Auditoria
            (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, ip_origen)
        VALUES
            (@actor_id, @actor_username, 'RESTABLECER_PASSWORD', 'Usuarios', CAST(@usuario_id AS NVARCHAR(100)),
             'DENEGADO', @contexto, CONCAT(N'Solo un administrador restablece a otro administrador (', @username, N').'), @ip_origen);
        THROW 50403, N'Solo un administrador puede restablecer la contrasena de otro administrador.', 1;
    END

    BEGIN TRANSACTION;

    UPDATE v2.Usuarios
    SET password_hash         = @password_hash,
        debe_cambiar_password = 1,
        password_cambiada_en  = @ahora,
        intentos_fallidos     = 0,
        bloqueado_hasta       = NULL
    WHERE usuario_id = @usuario_id;

    INSERT INTO v2.Auditoria
        (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, ip_origen)
    VALUES
        (@actor_id, @actor_username, 'RESTABLECER_PASSWORD', 'Usuarios', CAST(@usuario_id AS NVARCHAR(100)),
         'EXITO', @contexto, CONCAT(N'Contrasena temporal asignada a ', @username, N'; cambio obligatorio al entrar.'),
         @ip_origen);

    COMMIT TRANSACTION;
END
GO
SET NOEXEC OFF;
GO
