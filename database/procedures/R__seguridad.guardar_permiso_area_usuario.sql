SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__seguridad.guardar_permiso_area_usuario.sql  (31/12/2026)
-- Fija el nivel de un AREA para un USUARIO (fila seguridad.Permisos con usuario_id + seccion_id, rol_id NULL). Solo ADMINISTRADOR.
--   @nivel = 'NO' | 'VER' | 'EDITAR' -> la fila del usuario manda sobre el rol (ver seguridad.nivel_area).
--   @nivel NULL o vacio -> se borra la fila: vuelve a lo del rol.
-- Lista blanca de areas: en @permitidas (solo INSUMOS_GAS; una area nueva tambien se agrega en nivel_area).
-- Errores: 50400 datos, usuario ADMINISTRADOR, o VER/EDITAR sin que el rol de el area; 50404 usuario inexistente o retirado; 50403 sin permiso.
-- Audita PERMISO_AREA_USUARIO_GUARDAR. Devuelve area, usuario_id, nivel (NULL si se borro).
-- Requiere R__seguridad.verificar_actor.sql y R__seguridad.nivel_area.sql. REVERSA: DROP PROCEDURE seguridad.guardar_permiso_area_usuario;
-- ============================================================
CREATE OR ALTER PROCEDURE seguridad.guardar_permiso_area_usuario
    @actor_id    UNIQUEIDENTIFIER,
    @usuario_id  UNIQUEIDENTIFIER,
    @area        VARCHAR(30),
    @nivel       VARCHAR(6) = NULL,
    @ip_origen   VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    DECLARE @id_texto NVARCHAR(100) = CONCAT(CONVERT(NVARCHAR(36), @usuario_id), N':', @area);
    EXEC seguridad.verificar_actor @actor_id, 'ADMINISTRADOR', 'PERMISO_AREA_USUARIO_GUARDAR', 'Permisos', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    SET @area = UPPER(LTRIM(RTRIM(ISNULL(@area, ''))));
    SET @nivel = NULLIF(UPPER(LTRIM(RTRIM(@nivel))), '');
    IF @usuario_id IS NULL THROW 50400, N'Indica el usuario.', 1;
    IF @nivel IS NOT NULL AND @nivel NOT IN ('NO', 'VER', 'EDITAR') THROW 50400, N'El nivel debe ser NO, VER o EDITAR.', 1;

    DECLARE @permitidas TABLE (area VARCHAR(30) PRIMARY KEY);   -- lista blanca
    INSERT INTO @permitidas (area) VALUES ('INSUMOS_GAS');
    IF NOT EXISTS (SELECT 1 FROM @permitidas WHERE area = @area) THROW 50400, N'Esa area no se puede marcar por usuario.', 1;

    DECLARE @seccion_id TINYINT = (SELECT seccion_id FROM planta.Secciones WHERE codigo = @area AND activa = 1);
    IF @seccion_id IS NULL THROW 50400, N'El area no existe o no esta activa.', 1;

    DECLARE @antes NVARCHAR(MAX), @nuevo NVARCHAR(MAX);

    BEGIN TRANSACTION;
    IF NOT EXISTS (SELECT 1 FROM seguridad.Usuarios WITH (UPDLOCK, HOLDLOCK) WHERE usuario_id = @usuario_id AND retirado_en IS NULL)
        THROW 50404, N'El usuario no existe o esta retirado.', 1;
    IF EXISTS (SELECT 1 FROM seguridad.UsuarioRoles ur JOIN seguridad.Roles r ON r.rol_id = ur.rol_id AND r.activo = 1
               WHERE ur.usuario_id = @usuario_id AND r.codigo = 'ADMINISTRADOR')
        THROW 50400, N'El administrador puede todo y no depende de este permiso.', 1;
    -- Se mira solo lo que da el ROL (nivel_area ya incluiria la fila del usuario).
    IF @nivel IN ('VER', 'EDITAR') AND NOT EXISTS (SELECT 1 FROM seguridad.Permisos p
                   JOIN seguridad.UsuarioRoles ur ON ur.rol_id = p.rol_id
                   JOIN seguridad.Roles r ON r.rol_id = ur.rol_id AND r.activo = 1
                   WHERE ur.usuario_id = @usuario_id AND p.seccion_id = @seccion_id AND p.nivel IN ('VER', 'EDITAR'))
        THROW 50400, N'Primero hay que darle el area al rol del usuario.', 1;

    SELECT @antes = (SELECT @area AS area, p.nivel FROM seguridad.Permisos p WITH (UPDLOCK, HOLDLOCK)
                     WHERE p.usuario_id = @usuario_id AND p.seccion_id = @seccion_id FOR JSON PATH);
    IF @nivel IS NULL
        DELETE FROM seguridad.Permisos WHERE usuario_id = @usuario_id AND seccion_id = @seccion_id;
    ELSE
    BEGIN
        UPDATE seguridad.Permisos SET nivel = @nivel, cambiado_por = @actor_id, cambiado_en = SYSUTCDATETIME()
        WHERE usuario_id = @usuario_id AND seccion_id = @seccion_id;
        IF @@ROWCOUNT = 0
            INSERT INTO seguridad.Permisos (usuario_id, seccion_id, nivel, cambiado_por, cambiado_en)
            VALUES (@usuario_id, @seccion_id, @nivel, @actor_id, SYSUTCDATETIME());
    END
    SET @nuevo = (SELECT @area AS area, @nivel AS nivel FOR JSON PATH, INCLUDE_NULL_VALUES);
    EXEC seguridad.auditar @actor_id, @username, @contexto, 'PERMISO_AREA_USUARIO_GUARDAR', 'Permisos', @id_texto, @antes, @nuevo, N'Permiso de area por usuario', @ip_origen;
    COMMIT TRANSACTION;

    SELECT @area AS area, @usuario_id AS usuario_id, @nivel AS nivel;
END
GO
