SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__seguridad.guardar_permisos_pestana.sql  (F07, esquema v2; version de R__sp_vx_permisos_pestana_guardar.sql). ESCRITA, SIN APLICAR.
-- Guarda el nivel NO/VER/EDITAR de pestanas para un USUARIO. Misma firma y errores. Solo ADMINISTRADOR.
-- CAMBIOS: PermisosPestana -> seguridad.Permisos (tipo calculado = 'pestana'; usuario_id, rol_id NULL); CatalogosValores PESTANA -> sistema.Catalogos;
--   Usuarios/UsuarioRoles/Roles -> v2; actor: seguridad.verificar_actor; auditoria: seguridad.auditar (entidad Permisos).
-- V088 (16/12/2026): el nivel acepta tambien HEREDA = borra la fila propia del usuario (vuelve a lo de su rol; ver seguridad.nivel_pestana). Para ADMINISTRACION solo
--   se admite NO o HEREDA (otro nivel: 50400). Sin dependencias nuevas.
-- REVERSA: DROP PROCEDURE seguridad.guardar_permisos_pestana;
-- ============================================================
CREATE OR ALTER PROCEDURE seguridad.guardar_permisos_pestana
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

    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = CONVERT(NVARCHAR(36), @usuario_objetivo_id);
    EXEC seguridad.verificar_actor @actor_id, 'ADMINISTRADOR', 'PERMISOS_PESTANA_GUARDAR', 'Permisos', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    SET @motivo = LTRIM(RTRIM(ISNULL(@motivo, N'')));
    IF LEN(@motivo) < 10 THROW 50400, N'Escribe el motivo del cambio (al menos 10 caracteres).', 1;
    IF NOT EXISTS (SELECT 1 FROM seguridad.Usuarios WHERE usuario_id = @usuario_objetivo_id) THROW 50404, N'El usuario no existe.', 1;
    IF EXISTS (SELECT 1 FROM seguridad.UsuarioRoles ur JOIN seguridad.Roles r ON r.rol_id = ur.rol_id WHERE ur.usuario_id = @usuario_objetivo_id AND r.codigo = 'ADMINISTRADOR')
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
    IF EXISTS (SELECT 1 FROM @m WHERE nivel NOT IN ('NO', 'VER', 'EDITAR', 'HEREDA')) THROW 50400, N'El nivel debe ser NO, VER, EDITAR o HEREDA.', 1;
    IF EXISTS (SELECT 1 FROM @m WHERE pestana = 'ADMINISTRACION' AND nivel NOT IN ('NO', 'HEREDA')) THROW 50400, N'La pestana ADMINISTRACION solo la ve el administrador: no se concede por matriz.', 1;
    IF EXISTS (SELECT 1 FROM @m x WHERE NOT EXISTS (SELECT 1 FROM sistema.Catalogos c WHERE c.catalogo = 'PESTANA' AND c.codigo = x.pestana AND c.activo = 1))
        THROW 50400, N'Hay una pestana que no existe en el catalogo PESTANA.', 1;

    BEGIN TRANSACTION;
    DECLARE @antes NVARCHAR(MAX) = (SELECT p.pestana, p.nivel FROM seguridad.Permisos p WITH (UPDLOCK, HOLDLOCK)
                                    WHERE p.usuario_id = @usuario_objetivo_id AND p.tipo = 'pestana' AND p.pestana IN (SELECT pestana FROM @m) FOR JSON PATH);
    MERGE seguridad.Permisos AS d
    USING (SELECT pestana, nivel FROM @m WHERE nivel <> 'HEREDA') AS s ON d.usuario_id = @usuario_objetivo_id AND d.tipo = 'pestana' AND d.pestana = s.pestana
    WHEN MATCHED AND d.nivel <> s.nivel THEN UPDATE SET nivel = s.nivel, cambiado_por = @actor_id, cambiado_en = SYSUTCDATETIME()
    WHEN NOT MATCHED THEN INSERT (usuario_id, pestana, nivel, cambiado_por, cambiado_en) VALUES (@usuario_objetivo_id, s.pestana, s.nivel, @actor_id, SYSUTCDATETIME());
    DELETE d FROM seguridad.Permisos d JOIN @m x ON x.pestana = d.pestana
    WHERE d.usuario_id = @usuario_objetivo_id AND d.pestana IS NOT NULL AND x.nivel = 'HEREDA';
    DECLARE @nuevo NVARCHAR(MAX) = (SELECT pestana, nivel FROM @m FOR JSON PATH);
    EXEC seguridad.auditar @actor_id, @username, @contexto, 'PERMISOS_PESTANA_GUARDAR', 'Permisos', @id_texto, @antes, @nuevo, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT p.pestana, p.nivel, p.cambiado_en FROM seguridad.Permisos p WHERE p.usuario_id = @usuario_objetivo_id AND p.tipo = 'pestana' ORDER BY p.pestana;
END
GO
