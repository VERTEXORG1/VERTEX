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
-- R__sp_vx_usuario_crear_v2.sql  (F07, esquema v2; version de R__sp_vx_usuario_crear.sql)
-- ESCRITA, SIN APLICAR. Un administrador (o ING_MANTENIMIENTO) crea un usuario con un rol y una clave temporal; no hay autorregistro. Node genera la clave, la muestra una vez y envia solo su hash bcrypt.
-- Reglas (iguales al viejo): actor activo con rol ADMINISTRADOR o ING_MANTENIMIENTO (si no, DENEGADO + 50403); usuario 3 a 50 caracteres a-z 0-9 . _ - ; nombre obligatorio; rol activo (50400);
-- solo un ADMINISTRADOR crea a otro ADMINISTRADOR (DENEGADO + 50403); usuario y correo unicos (50409). Nace activo, con puede_entrar = 1 y cambio obligatorio al entrar.
-- Audita CREAR_USUARIO con los datos (sin clave ni hash). Devuelve: usuario_id.
-- SIN CAMBIO DE FIRMA (@actor_id, @username, @nombre, @email, @rol_codigo, @password_hash, @ip_origen).
-- CAMBIOS: dbo.Usuarios/UsuarioRoles/Roles/Auditoria -> v2.*. puede_entrar = 1 explicito (v2.Usuarios, V071). El usuario_id sigue siendo guid (NEWSEQUENTIALID de la tabla).
--   El nombre de usuario tambien debe ser distinto de los de tecnicos sin cuenta (su username = codigo en minusculas): lo cubre el mismo chequeo de unicidad.
-- REVERSA: DROP PROCEDURE dbo.sp_vx_usuario_crear_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_usuario_crear_v2
    @actor_id      UNIQUEIDENTIFIER,
    @username      VARCHAR(50),
    @nombre        NVARCHAR(100),
    @email         NVARCHAR(150) = NULL,
    @rol_codigo    VARCHAR(50),
    @password_hash NVARCHAR(255),
    @ip_origen     VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @contexto       VARCHAR(20) = CASE WHEN DB_NAME() LIKE N'%DEMO' THEN 'DEMO' ELSE 'REAL' END;
    DECLARE @actor_username NVARCHAR(100);
    DECLARE @actor_es_admin BIT = 0;
    DECLARE @actor_puede    BIT = 0;
    DECLARE @rol_id         UNIQUEIDENTIFIER;
    DECLARE @nuevo          TABLE (usuario_id UNIQUEIDENTIFIER);

    SET @username = LTRIM(RTRIM(@username));
    SET @nombre   = LTRIM(RTRIM(@nombre));
    SET @email    = NULLIF(LTRIM(RTRIM(@email)), N'');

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
             'CREAR_USUARIO', 'Usuarios', @username, 'DENEGADO', @contexto,
             N'Sin rol para crear usuarios.', @ip_origen);
        THROW 50403, N'No tienes permiso para esta accion.', 1;
    END

    IF @username IS NULL OR LEN(@username) < 3 OR @username LIKE '%[^a-z0-9._-]%'
        THROW 50400, N'El usuario debe tener de 3 a 50 caracteres: letras minusculas, numeros, punto, guion o guion bajo.', 1;
    IF @nombre IS NULL OR @nombre = N''
        THROW 50400, N'El nombre es obligatorio.', 1;
    IF @password_hash IS NULL OR @password_hash = N''
        THROW 50400, N'La contrasena temporal es obligatoria.', 1;

    SELECT @rol_id = rol_id FROM v2.Roles WHERE codigo = @rol_codigo AND activo = 1;
    IF @rol_id IS NULL
        THROW 50400, N'Rol no valido.', 1;

    IF @rol_codigo = 'ADMINISTRADOR' AND @actor_es_admin = 0
    BEGIN
        INSERT INTO v2.Auditoria
            (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, ip_origen)
        VALUES
            (@actor_id, @actor_username, 'CREAR_USUARIO', 'Usuarios', @username, 'DENEGADO', @contexto,
             N'Solo un administrador crea otro administrador.', @ip_origen);
        THROW 50403, N'Solo un administrador puede crear otro administrador.', 1;
    END

    IF EXISTS (SELECT 1 FROM v2.Usuarios
               WHERE username = @username OR (@email IS NOT NULL AND email = @email))
        THROW 50409, N'Ya existe un usuario con ese nombre de usuario o correo.', 1;

    BEGIN TRANSACTION;

    INSERT INTO v2.Usuarios (username, nombre, email, password_hash, puede_entrar, activo, debe_cambiar_password, password_cambiada_en)
    OUTPUT inserted.usuario_id INTO @nuevo
    VALUES (@username, @nombre, @email, @password_hash, 1, 1, 1, SYSUTCDATETIME());

    INSERT INTO v2.UsuarioRoles (usuario_id, rol_id, asignado_por)
    SELECT usuario_id, @rol_id, @actor_id FROM @nuevo;

    INSERT INTO v2.Auditoria
        (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, valor_nuevo, detalle, ip_origen)
    SELECT @actor_id, @actor_username, 'CREAR_USUARIO', 'Usuarios', CAST(usuario_id AS NVARCHAR(100)), 'EXITO', @contexto,
           (SELECT @username AS username, @nombre AS nombre, @email AS email, @rol_codigo AS rol
            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES),
           N'Usuario creado con contrasena temporal; cambio obligatorio al entrar.', @ip_origen
    FROM @nuevo;

    COMMIT TRANSACTION;

    SELECT usuario_id FROM @nuevo;
END
GO
SET NOEXEC OFF;
GO
