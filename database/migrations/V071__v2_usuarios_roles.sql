SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO
-- ============================================================
-- V071__v2_usuarios_roles.sql   (F07, grupo Seguridad y Configuracion 2/5: v2.Roles, v2.Usuarios, v2.UsuarioRoles)
-- ESCRITA, SIN APLICAR. Ejecutar solo en VERTEX_V2:
--   sqlcmd -S localhost -E -d VERTEX_V2 -I -i V071__v2_usuarios_roles.sql
-- Requiere V070 (v2.Catalogos). NO borra ni altera nada de dbo.
--
-- MAPEO VIEJA -> NUEVA
--   Roles (13)        -> v2.Roles        rol_id guid CONSERVADO (decision cerrada: Usuarios y Roles conservan guid)
--   Usuarios (11)     -> v2.Usuarios     usuario_id guid CONSERVADO; todos con puede_entrar = 1
--   Personal (3)      -> columnas de v2.Usuarios: personal_codigo (UNIQUE filtrado), rol_personal_id y especialidad_id
--                        (FK a v2.Catalogos; el valor_id viejo se conserva). Personal con usuario_id -> se funde en esa fila.
--                        Personal SIN usuario (hoy las 3) -> fila NUEVA en v2.Usuarios: usuario_id = NEWID(),
--                        username = LOWER(codigo), nombre = codigo, puede_entrar = 0, password_hash NULL (no entra al sistema).
--   UsuarioRoles (11) -> v2.UsuarioRoles PK (usuario_id, rol_id), FK a ambas y asignado_por -> v2.Usuarios
--   MapaLlaves 'Persona' (3): num_nuevo = personal_id viejo, codigo = codigo de personal (el enlace al usuario es
--   v2.Usuarios.personal_codigo; Mantenimiento lo usa para traducir personal_id).
--   Total esperado de v2.Usuarios = Usuarios + Personal sin usuario = 11 + 3 = 14.
-- CHECK de hash: password_hash NULL solo con puede_entrar = 0; si hay hash debe ser bcrypt/argon2 ($2a$, $2b$, $argon2).
-- UNIQUE: username; email filtrado (IS NOT NULL); personal_codigo filtrado; Roles.codigo.
--
-- IDEMPOTENTE: si las 3 tablas ya existen solo verifica conteos; estado parcial = THROW. TRY/CATCH + transaccion.
--
-- REVERSA (en este orden; solo si V072..V074 no estan aplicadas):
--   DROP TABLE v2.UsuarioRoles; DROP TABLE v2.Usuarios; DROP TABLE v2.Roles;
--   DELETE v2.MapaLlaves WHERE entidad = N'Persona';
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

DECLARE @bd sysname = DB_NAME();
IF @bd <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'V071: solo se ejecuta en VERTEX_V2 (base actual: %s).', 16, 1, @bd);
    SET NOEXEC ON;
END;
GO

CREATE TABLE #det (det nvarchar(400) NULL);
GO

-- Ayudante: si #det trae filas, THROW con cuenta y las primeras 8 (el llamador hace DELETE #det antes de llenarla).
CREATE PROCEDURE #vx071_chk @cod int, @etq nvarchar(200)
AS
BEGIN
    -- Solo variables: base Latin1_General_CI_AS y tempdb Modern_Spanish_CI_AS; mezclar literales y variables da "collation conflict".
    SET NOCOUNT ON;
    DECLARE @n int = (SELECT COUNT(*) FROM #det), @m nvarchar(max) = N'', @sep nvarchar(5) = N'; ', @pre nvarchar(10) = N'V071 ',
            @dos nvarchar(5) = N': ', @fil nvarchar(20) = N' fila(s): ', @d nvarchar(400);
    IF @n > 0
    BEGIN
        DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT TOP (8) det FROM #det ORDER BY det;
        OPEN c; FETCH NEXT FROM c INTO @d;
        WHILE @@FETCH_STATUS = 0 BEGIN SET @m = CONCAT(@m, @d, @sep); FETCH NEXT FROM c INTO @d; END;
        CLOSE c; DEALLOCATE c;
        SET @m = LEFT(CONCAT(@pre, @etq, @dos, @n, @fil, @m), 2040);
        THROW @cod, @m, 1;
    END;
END;
GO

DECLARE @ya bit, @n_exist int, @msg nvarchar(2000);

BEGIN TRY
    IF OBJECT_ID(N'v2.MapaLlaves', N'U') IS NULL OR OBJECT_ID(N'v2.Catalogos', N'U') IS NULL
        THROW 51710, N'V071: falta V049/V070 (v2.MapaLlaves o v2.Catalogos no existen).', 1;

    DELETE #det;
    INSERT #det SELECT n FROM (VALUES (N'Usuarios'), (N'Roles'), (N'UsuarioRoles'), (N'Personal')) t(n) WHERE OBJECT_ID(N'dbo.' + n, N'U') IS NULL;
    EXEC #vx071_chk 51711, N'faltan tablas viejas en dbo';

    SELECT @n_exist = COUNT(*) FROM (VALUES (N'Roles'), (N'Usuarios'), (N'UsuarioRoles')) t(n) WHERE OBJECT_ID(N'v2.' + n, N'U') IS NOT NULL;
    IF @n_exist NOT IN (0, 3)
        THROW 51712, N'V071: estado parcial (existen algunas de las 3 tablas v2 pero no todas). Revisar a mano.', 1;
    SET @ya = CASE WHEN @n_exist = 3 THEN 1 ELSE 0 END;

    BEGIN TRAN;

    IF @ya = 0
    BEGIN
        -- ---------- Comprobaciones previas (no se corrige nada) ----------
        DELETE #det;
        INSERT #det SELECT CONCAT(N'personal ', p.codigo, N' rol_valor_id=', p.rol_valor_id, N' especialidad=', p.especialidad_valor_id) FROM dbo.Personal p
        WHERE NOT EXISTS (SELECT 1 FROM v2.Catalogos c WHERE c.catalogo_id = p.rol_valor_id AND c.catalogo = 'ROL_PERSONAL')
           OR (p.especialidad_valor_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Catalogos c WHERE c.catalogo_id = p.especialidad_valor_id AND c.catalogo = 'ESPECIALIDAD'));
        EXEC #vx071_chk 51713, N'Personal con rol/especialidad que no esta en v2.Catalogos (ROL_PERSONAL / ESPECIALIDAD)';

        DELETE #det;
        INSERT #det SELECT CONCAT(N'usuario ', p.usuario_id, N' en ', COUNT(*), N' filas de Personal') FROM dbo.Personal p
        WHERE p.usuario_id IS NOT NULL GROUP BY p.usuario_id HAVING COUNT(*) > 1;
        EXEC #vx071_chk 51714, N'un usuario con mas de un Personal (no cabe en columnas de Usuarios)';

        DELETE #det;
        INSERT #det SELECT CONCAT(N'personal ', p.codigo, N' choca con username ', u.username) FROM dbo.Personal p
        JOIN dbo.Usuarios u ON u.username = LOWER(p.codigo) WHERE p.usuario_id IS NULL;
        EXEC #vx071_chk 51715, N'username generado desde Personal.codigo ya existe en Usuarios';

        DELETE #det;
        INSERT #det SELECT CONCAT(N'usuario ', u.username, N' hash no valido') FROM dbo.Usuarios u
        WHERE NOT (u.password_hash LIKE '$2b$%' OR u.password_hash LIKE '$2a$%' OR u.password_hash LIKE '$argon2%');
        EXEC #vx071_chk 51716, N'Usuarios con hash fuera del formato permitido';

        DELETE #det;
        INSERT #det SELECT CONCAT(N'usuario_rol ', ur.usuario_id, N'/', ur.rol_id, N' asignado_por=', ur.asignado_por) FROM dbo.UsuarioRoles ur
        WHERE ur.asignado_por IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.Usuarios u WHERE u.usuario_id = ur.asignado_por);
        EXEC #vx071_chk 51717, N'huerfanos UsuarioRoles.asignado_por';

        -- ---------- Tablas ----------
        CREATE TABLE v2.Roles (
            rol_id      uniqueidentifier NOT NULL CONSTRAINT PK_v2_Roles PRIMARY KEY CONSTRAINT DF_v2_Roles_id DEFAULT NEWSEQUENTIALID(),
            codigo      varchar(50)   NOT NULL,
            nombre      nvarchar(200) NOT NULL,
            descripcion nvarchar(1000) NULL,
            activo      bit           NOT NULL CONSTRAINT DF_v2_Roles_activo DEFAULT 1,
            creado_en   datetime2(3)  NOT NULL CONSTRAINT DF_v2_Roles_creado DEFAULT SYSUTCDATETIME()
        );
        CREATE UNIQUE INDEX UX_v2_Roles_codigo ON v2.Roles (codigo);

        CREATE TABLE v2.Usuarios (
            usuario_id            uniqueidentifier NOT NULL CONSTRAINT PK_v2_Usuarios PRIMARY KEY CONSTRAINT DF_v2_Usuarios_id DEFAULT NEWSEQUENTIALID(),
            username              varchar(50)   NOT NULL,
            nombre                nvarchar(200) NOT NULL,
            email                 nvarchar(300) NULL,
            password_hash         nvarchar(510) NULL,
            puede_entrar          bit           NOT NULL CONSTRAINT DF_v2_Usuarios_entrar DEFAULT 1,
            activo                bit           NOT NULL CONSTRAINT DF_v2_Usuarios_activo DEFAULT 1,
            creado_en             datetime2(3)  NOT NULL CONSTRAINT DF_v2_Usuarios_creado DEFAULT SYSUTCDATETIME(),
            ultimo_acceso         datetime2(3)  NULL,
            debe_cambiar_password bit           NOT NULL CONSTRAINT DF_v2_Usuarios_debe DEFAULT 0,
            intentos_fallidos     int           NOT NULL CONSTRAINT DF_v2_Usuarios_intentos DEFAULT 0,
            bloqueado_hasta       datetime2(3)  NULL,
            password_cambiada_en  datetime2(3)  NULL,
            personal_codigo       varchar(20)   NULL,
            rol_personal_id       smallint      NULL,
            especialidad_id       smallint      NULL
        );
        CREATE UNIQUE INDEX UX_v2_Usuarios_username ON v2.Usuarios (username);
        CREATE UNIQUE INDEX UX_v2_Usuarios_email ON v2.Usuarios (email) WHERE email IS NOT NULL;
        CREATE UNIQUE INDEX UX_v2_Usuarios_personal ON v2.Usuarios (personal_codigo) WHERE personal_codigo IS NOT NULL;
        ALTER TABLE v2.Usuarios ADD CONSTRAINT CK_v2_Usuarios_hash CHECK
            ((password_hash IS NULL AND puede_entrar = 0) OR password_hash LIKE '$2b$%' OR password_hash LIKE '$2a$%' OR password_hash LIKE '$argon2%');
        ALTER TABLE v2.Usuarios ADD CONSTRAINT CK_v2_Usuarios_personal CHECK
            ((personal_codigo IS NULL AND rol_personal_id IS NULL AND especialidad_id IS NULL) OR (personal_codigo IS NOT NULL AND rol_personal_id IS NOT NULL));
        ALTER TABLE v2.Usuarios WITH CHECK ADD CONSTRAINT FK_v2_Usuarios_rol_personal FOREIGN KEY (rol_personal_id) REFERENCES v2.Catalogos (catalogo_id);
        ALTER TABLE v2.Usuarios WITH CHECK ADD CONSTRAINT FK_v2_Usuarios_especialidad FOREIGN KEY (especialidad_id) REFERENCES v2.Catalogos (catalogo_id);

        CREATE TABLE v2.UsuarioRoles (
            usuario_id   uniqueidentifier NOT NULL,
            rol_id       uniqueidentifier NOT NULL,
            asignado_en  datetime2(3)  NOT NULL CONSTRAINT DF_v2_UsuarioRoles_en DEFAULT SYSUTCDATETIME(),
            asignado_por uniqueidentifier NULL,
            CONSTRAINT PK_v2_UsuarioRoles PRIMARY KEY (usuario_id, rol_id)
        );

        -- ---------- Datos ----------
        INSERT v2.Roles (rol_id, codigo, nombre, descripcion, activo, creado_en)
        SELECT rol_id, codigo, nombre, descripcion, activo, creado_en FROM dbo.Roles;

        INSERT v2.Usuarios (usuario_id, username, nombre, email, password_hash, puede_entrar, activo, creado_en, ultimo_acceso,
                            debe_cambiar_password, intentos_fallidos, bloqueado_hasta, password_cambiada_en,
                            personal_codigo, rol_personal_id, especialidad_id)
        SELECT u.usuario_id, u.username, u.nombre, u.email, u.password_hash, 1, u.activo, u.creado_en, u.ultimo_acceso,
               u.debe_cambiar_password, u.intentos_fallidos, u.bloqueado_hasta, u.password_cambiada_en,
               p.codigo, p.rol_valor_id, p.especialidad_valor_id
        FROM dbo.Usuarios u LEFT JOIN dbo.Personal p ON p.usuario_id = u.usuario_id;

        INSERT v2.Usuarios (usuario_id, username, nombre, email, password_hash, puede_entrar, activo, personal_codigo, rol_personal_id, especialidad_id)
        SELECT NEWID(), LOWER(p.codigo), p.codigo, NULL, NULL, 0, p.activo, p.codigo, p.rol_valor_id, p.especialidad_valor_id
        FROM dbo.Personal p WHERE p.usuario_id IS NULL;

        INSERT v2.MapaLlaves (entidad, guid_viejo, num_nuevo, tabla_vieja, codigo)
        SELECT N'Persona', NULL, p.personal_id, N'Personal', p.codigo FROM dbo.Personal p;

        INSERT v2.UsuarioRoles (usuario_id, rol_id, asignado_en, asignado_por)
        SELECT usuario_id, rol_id, asignado_en, asignado_por FROM dbo.UsuarioRoles;

        -- ---------- FK WITH CHECK (consulta previa de huerfanos) ----------
        DELETE #det;
        INSERT #det SELECT CONCAT(N'usuario ', ur.usuario_id, N' rol ', ur.rol_id) FROM v2.UsuarioRoles ur
        WHERE NOT EXISTS (SELECT 1 FROM v2.Usuarios u WHERE u.usuario_id = ur.usuario_id) OR NOT EXISTS (SELECT 1 FROM v2.Roles r WHERE r.rol_id = ur.rol_id);
        EXEC #vx071_chk 51718, N'huerfanos UsuarioRoles (usuario o rol)';
        ALTER TABLE v2.UsuarioRoles WITH CHECK ADD CONSTRAINT FK_v2_UsuarioRoles_usuario FOREIGN KEY (usuario_id) REFERENCES v2.Usuarios (usuario_id);
        ALTER TABLE v2.UsuarioRoles WITH CHECK ADD CONSTRAINT FK_v2_UsuarioRoles_rol FOREIGN KEY (rol_id) REFERENCES v2.Roles (rol_id);
        ALTER TABLE v2.UsuarioRoles WITH CHECK ADD CONSTRAINT FK_v2_UsuarioRoles_por FOREIGN KEY (asignado_por) REFERENCES v2.Usuarios (usuario_id);
    END;  -- @ya = 0

    -- ---------- Verificacion: conteos viejos vs nuevos (THROW si difieren) ----------
    DELETE #det;
    INSERT #det
    SELECT CONCAT(x.t, N': viejo=', x.v, N' nuevo=', x.n)
    FROM (VALUES
        (N'Roles',        (SELECT COUNT(*) FROM dbo.Roles),        (SELECT COUNT(*) FROM v2.Roles)),
        (N'Usuarios (Usuarios + Personal sin usuario)', (SELECT COUNT(*) FROM dbo.Usuarios) + (SELECT COUNT(*) FROM dbo.Personal WHERE usuario_id IS NULL),
            (SELECT COUNT(*) FROM v2.Usuarios)),
        (N'Usuarios que pueden entrar', (SELECT COUNT(*) FROM dbo.Usuarios), (SELECT COUNT(*) FROM v2.Usuarios WHERE puede_entrar = 1)),
        (N'Personal absorbido (personal_codigo)', (SELECT COUNT(*) FROM dbo.Personal), (SELECT COUNT(*) FROM v2.Usuarios WHERE personal_codigo IS NOT NULL)),
        (N'UsuarioRoles', (SELECT COUNT(*) FROM dbo.UsuarioRoles), (SELECT COUNT(*) FROM v2.UsuarioRoles)),
        (N'guid de usuario conservado (viejos que faltan)', 0, (SELECT COUNT(*) FROM dbo.Usuarios u WHERE NOT EXISTS (SELECT 1 FROM v2.Usuarios n WHERE n.usuario_id = u.usuario_id AND n.username = u.username))),
        (N'guid de rol conservado (viejos que faltan)', 0, (SELECT COUNT(*) FROM dbo.Roles r WHERE NOT EXISTS (SELECT 1 FROM v2.Roles n WHERE n.rol_id = r.rol_id AND n.codigo = r.codigo))),
        (N'MapaLlaves Persona', (SELECT COUNT(*) FROM dbo.Personal), (SELECT COUNT(*) FROM v2.MapaLlaves WHERE entidad = N'Persona'))
    ) x(t, v, n)
    WHERE x.v <> x.n;
    EXEC #vx071_chk 51719, N'conteos viejos vs nuevos distintos';

    COMMIT;

    SET @msg = CONCAT(N'V071 OK. ', (SELECT COUNT(*) FROM v2.Usuarios), N' usuarios (', (SELECT COUNT(*) FROM v2.Usuarios WHERE puede_entrar = 1),
        N' con acceso), ', (SELECT COUNT(*) FROM v2.Roles), N' roles, ', (SELECT COUNT(*) FROM v2.UsuarioRoles), N' asignaciones de rol.');
    RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    THROW;
END CATCH;
GO

DROP PROCEDURE #vx071_chk;
DROP TABLE #det;
GO
SET NOEXEC OFF;
GO
