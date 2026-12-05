SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_permisos_pestana_guardar.sql  (F07 / S2 etapa 3, V028)
-- Matriz usuario x pestana de Administracion > Roles (NO / VER / EDITAR) y su lectura. Solo ADMINISTRADOR (50403).
-- sp_vx_permisos_pestana_guardar:
--   @usuario_objetivo_id: el usuario cuya fila se cambia (50404 si no existe; 50400 si es ADMINISTRADOR: ve todo y no depende de la tabla).
--   Una pestana: @pestana (catalogo PESTANA, 50400 si no existe) + @nivel ('NO' | 'VER' | 'EDITAR').
--   Varias a la vez: @matriz_json = [{"pestana":"DASHBOARD","nivel":"VER"}, ...] (todo o nada).
--   @motivo obligatorio (10 a 300). Solo se escribe lo que cambia; cambiado_por/cambiado_en llevan al actor y el instante.
--   Audita PERMISOS_PESTANA_GUARDAR con antes y despues. Devuelve las filas del usuario: pestana, nivel, cambiado_en.
-- sp_vx_permisos_pestana_listar @usuario_objetivo_id NULL = todos los usuarios activos: usuario_id, username, es_admin, pestana, nivel
--   (NULL = sin fila), orden de pestana. Solo lectura.
-- Re-ejecutable. Requiere V028.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_permisos_pestana_guardar
    @actor_id            UNIQUEIDENTIFIER,
    @usuario_objetivo_id UNIQUEIDENTIFIER,
    @motivo              NVARCHAR(300),
    @pestana             VARCHAR(20) = NULL,
    @nivel               VARCHAR(6) = NULL,
    @matriz_json         NVARCHAR(MAX) = NULL,
    @ip_origen           VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = CONVERT(NVARCHAR(36), @usuario_objetivo_id);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'PERMISOS_PESTANA_GUARDAR', 'PermisosPestana', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    SET @motivo = LTRIM(RTRIM(ISNULL(@motivo, N'')));
    IF LEN(@motivo) < 10 THROW 50400, N'Escribe el motivo del cambio (al menos 10 caracteres).', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.Usuarios WHERE usuario_id = @usuario_objetivo_id) THROW 50404, N'El usuario no existe.', 1;
    IF EXISTS (SELECT 1 FROM dbo.UsuarioRoles ur JOIN dbo.Roles r ON r.rol_id = ur.rol_id WHERE ur.usuario_id = @usuario_objetivo_id AND r.codigo = 'ADMINISTRADOR')
        THROW 50400, N'El administrador ve todas las pestanas y no depende de esta matriz.', 1;

    DECLARE @m TABLE (pestana VARCHAR(20) PRIMARY KEY, nivel VARCHAR(6) NOT NULL);
    IF @matriz_json IS NOT NULL
    BEGIN
        IF ISJSON(@matriz_json) <> 1 THROW 50400, N'La matriz no es un JSON valido.', 1;
        INSERT INTO @m (pestana, nivel) SELECT UPPER(pestana), UPPER(nivel) FROM OPENJSON(@matriz_json) WITH (pestana VARCHAR(20), nivel VARCHAR(6));
    END
    ELSE IF @pestana IS NOT NULL AND @nivel IS NOT NULL
        INSERT INTO @m (pestana, nivel) VALUES (UPPER(@pestana), UPPER(@nivel));
    ELSE
        THROW 50400, N'Indica una pestana y su nivel, o la matriz completa.', 1;
    IF EXISTS (SELECT 1 FROM @m WHERE nivel NOT IN ('NO', 'VER', 'EDITAR')) THROW 50400, N'El nivel debe ser NO, VER o EDITAR.', 1;
    IF EXISTS (SELECT 1 FROM @m x WHERE NOT EXISTS (SELECT 1 FROM dbo.CatalogosValores c WHERE c.catalogo = 'PESTANA' AND c.codigo = x.pestana AND c.activo = 1))
        THROW 50400, N'Hay una pestana que no existe en el catalogo PESTANA.', 1;

    BEGIN TRANSACTION;
    DECLARE @antes NVARCHAR(MAX) = (SELECT p.pestana, p.nivel FROM dbo.PermisosPestana p WITH (UPDLOCK, HOLDLOCK)
                                    WHERE p.usuario_id = @usuario_objetivo_id AND p.pestana IN (SELECT pestana FROM @m) FOR JSON PATH);
    MERGE dbo.PermisosPestana AS d
    USING @m AS s ON d.usuario_id = @usuario_objetivo_id AND d.pestana = s.pestana
    WHEN MATCHED AND d.nivel <> s.nivel THEN UPDATE SET nivel = s.nivel, cambiado_por = @actor_id, cambiado_en = SYSUTCDATETIME()
    WHEN NOT MATCHED THEN INSERT (usuario_id, pestana, nivel, cambiado_por) VALUES (@usuario_objetivo_id, s.pestana, s.nivel, @actor_id);
    DECLARE @nuevo NVARCHAR(MAX) = (SELECT pestana, nivel FROM @m FOR JSON PATH);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'PERMISOS_PESTANA_GUARDAR', 'PermisosPestana', @id_texto, @antes, @nuevo, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT p.pestana, p.nivel, p.cambiado_en FROM dbo.PermisosPestana p WHERE p.usuario_id = @usuario_objetivo_id ORDER BY p.pestana;
END
GO

CREATE OR ALTER PROCEDURE dbo.sp_vx_permisos_pestana_listar
    @usuario_objetivo_id UNIQUEIDENTIFIER = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT u.usuario_id, u.username,
           es_admin = CAST(CASE WHEN EXISTS (SELECT 1 FROM dbo.UsuarioRoles ur JOIN dbo.Roles r ON r.rol_id = ur.rol_id
                                             WHERE ur.usuario_id = u.usuario_id AND r.codigo = 'ADMINISTRADOR') THEN 1 ELSE 0 END AS BIT),
           c.codigo AS pestana, p.nivel, c.orden
    FROM dbo.Usuarios u
    CROSS JOIN dbo.CatalogosValores c
    LEFT JOIN dbo.PermisosPestana p ON p.usuario_id = u.usuario_id AND p.pestana = c.codigo
    WHERE c.catalogo = 'PESTANA' AND c.activo = 1 AND u.activo = 1 AND (@usuario_objetivo_id IS NULL OR u.usuario_id = @usuario_objetivo_id)
    ORDER BY u.username, c.orden;
END
GO
