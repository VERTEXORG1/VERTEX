SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__seguridad.crear_usuario.sql  (F07, esquema v2; version de R__sp_vx_usuario_crear.sql)
-- ESCRITA, SIN APLICAR. Un administrador (o ING_MANTENIMIENTO) crea un usuario con un rol y una clave temporal; no hay autorregistro. Node genera la clave, la muestra una vez y envia solo su hash bcrypt.
-- Reglas (iguales al viejo): actor activo con rol ADMINISTRADOR o ING_MANTENIMIENTO (si no, DENEGADO + 50403); usuario 3 a 50 caracteres a-z 0-9 . _ - ; nombre obligatorio; rol activo (50400);
-- solo un ADMINISTRADOR crea a otro ADMINISTRADOR (DENEGADO + 50403); usuario y correo unicos (50409). Nace activo, con puede_entrar = 1 y cambio obligatorio al entrar.
-- Audita CREAR_USUARIO con los datos (sin clave ni hash). Devuelve: usuario_id.
-- SIN CAMBIO DE FIRMA (@actor_id, @username, @nombre, @email, @rol_codigo, @password_hash, @ip_origen).
-- CAMBIOS: dbo.Usuarios/UsuarioRoles/Roles/Auditoria -> v2.*. puede_entrar = 1 explicito (seguridad.Usuarios, V071). El usuario_id sigue siendo guid (NEWSEQUENTIALID de la tabla).
--   El nombre de usuario tambien debe ser distinto de los de tecnicos sin cuenta (su username = codigo en minusculas): lo cubre el mismo chequeo de unicidad.
-- REVERSA: DROP PROCEDURE seguridad.crear_usuario;
-- ============================================================
CREATE OR ALTER PROCEDURE seguridad.crear_usuario
    @actor_id      UNIQUEIDENTIFIER,
    @username      VARCHAR(50),
    @nombre        NVARCHAR(100),
    @email         NVARCHAR(150) = NULL,
    @rol_codigo    VARCHAR(50),
    @password_hash NVARCHAR(255),
    @ip_origen     VARCHAR(45)   = NULL,
    @pestanas_json NVARCHAR(MAX) = NULL     -- V105: [{"pestana","nivel"}] con las que nace viendo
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

    SELECT @rol_id = rol_id FROM seguridad.Roles WHERE codigo = @rol_codigo AND activo = 1;
    IF @rol_id IS NULL
        THROW 50400, N'Rol no valido.', 1;

    IF @rol_codigo = 'ADMINISTRADOR' AND @actor_es_admin = 0
    BEGIN
        INSERT INTO seguridad.Auditoria
            (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, ip_origen)
        VALUES
            (@actor_id, @actor_username, 'CREAR_USUARIO', 'Usuarios', @username, 'DENEGADO', @contexto,
             N'Solo un administrador crea otro administrador.', @ip_origen);
        THROW 50403, N'Solo un administrador puede crear otro administrador.', 1;
    END

    DECLARE @m TABLE (pestana VARCHAR(20) COLLATE DATABASE_DEFAULT PRIMARY KEY, nivel VARCHAR(6) COLLATE DATABASE_DEFAULT NOT NULL);
    IF @pestanas_json IS NOT NULL AND @rol_codigo <> 'ADMINISTRADOR'
    BEGIN
        IF ISJSON(@pestanas_json) <> 1 THROW 50400, N'Las pestanas no son un JSON valido.', 1;
        INSERT INTO @m (pestana, nivel) SELECT UPPER(pestana), UPPER(nivel) FROM OPENJSON(@pestanas_json) WITH (pestana VARCHAR(20), nivel VARCHAR(6));
        IF EXISTS (SELECT 1 FROM @m WHERE nivel NOT IN ('NO', 'VER', 'EDITAR')) THROW 50400, N'El nivel debe ser NO, VER o EDITAR.', 1;
        IF EXISTS (SELECT 1 FROM @m WHERE pestana = 'ADMINISTRACION' AND nivel <> 'NO') THROW 50400, N'La pestana ADMINISTRACION solo la ve el administrador.', 1;
        IF EXISTS (SELECT 1 FROM @m x WHERE NOT EXISTS (SELECT 1 FROM sistema.Catalogos c WHERE c.catalogo = 'PESTANA' AND c.codigo = x.pestana AND c.activo = 1))
            THROW 50400, N'Hay una pestana que no existe en el catalogo PESTANA.', 1;
    END

    IF EXISTS (SELECT 1 FROM seguridad.Usuarios WHERE retirado_en IS NOT NULL AND username = @username)
        THROW 50409, N'Ese nombre de usuario pertenece a un usuario retirado; usa otro.', 1;
    IF @email IS NOT NULL AND EXISTS (SELECT 1 FROM seguridad.Usuarios WHERE retirado_en IS NOT NULL AND email = @email)
        THROW 50409, N'Ese correo pertenece a un usuario retirado; usa otro.', 1;

    IF EXISTS (SELECT 1 FROM seguridad.Usuarios
               WHERE username = @username OR (@email IS NOT NULL AND email = @email))
        THROW 50409, N'Ya existe un usuario con ese nombre de usuario o correo.', 1;

    BEGIN TRANSACTION;

    INSERT INTO seguridad.Usuarios (username, nombre, email, password_hash, puede_entrar, activo, debe_cambiar_password, password_cambiada_en)
    OUTPUT inserted.usuario_id INTO @nuevo
    VALUES (@username, @nombre, @email, @password_hash, 1, 1, 1, SYSUTCDATETIME());

    INSERT INTO seguridad.UsuarioRoles (usuario_id, rol_id, asignado_por)
    SELECT usuario_id, @rol_id, @actor_id FROM @nuevo;

    INSERT INTO seguridad.Permisos (usuario_id, pestana, nivel, cambiado_por, cambiado_en)
    SELECT n.usuario_id, m.pestana, m.nivel, @actor_id, SYSUTCDATETIME() FROM @nuevo n CROSS JOIN @m m;

    INSERT INTO seguridad.Auditoria
        (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, valor_nuevo, detalle, ip_origen)
    SELECT @actor_id, @actor_username, 'CREAR_USUARIO', 'Usuarios', CAST(usuario_id AS NVARCHAR(100)), 'EXITO', @contexto,
           (SELECT @username AS username, @nombre AS nombre, @email AS email, @rol_codigo AS rol, JSON_QUERY(@pestanas_json) AS pestanas
            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES),
           N'Usuario creado con contrasena temporal; cambio obligatorio al entrar.', @ip_origen
    FROM @nuevo;

    COMMIT TRANSACTION;

    SELECT usuario_id FROM @nuevo;
END
GO
GO
