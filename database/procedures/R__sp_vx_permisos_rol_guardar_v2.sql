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
-- R__sp_vx_permisos_rol_guardar_v2.sql  (permisos por pestana, V088). Aplicada en VERTEX_V2 local el 16/12/2026.
-- Guarda el nivel NO/VER/EDITAR de pestanas para un ROL (filas v2.Permisos con rol_id). Solo ADMINISTRADOR (50403 DENEGADO auditado).
-- @matriz_json = [{"pestana":"BANDEJA","nivel":"EDITAR"}, ...] solo las que cambian. Ademas admite {"pestana":"VER_COSTOS","nivel":"EDITAR"|"NO"}
--   (el permiso de ver pesos; es una fila de tipo accion; VER no vale para el).
-- Errores: motivo < 10 caracteres 50400; rol inexistente 50404; rol ADMINISTRADOR 50400; ADMINISTRACION distinta de NO 50400; JSON invalido, vacio,
--   nivel o pestana desconocidos 50400. Audita PERMISOS_ROL_GUARDAR (entidad Permisos, id ROL:codigo) con antes y despues.
-- Devuelve las filas del rol: pestana (o VER_COSTOS), nivel, cambiado_en.
-- REVERSA: DROP PROCEDURE dbo.sp_vx_permisos_rol_guardar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_permisos_rol_guardar_v2
    @actor_id    UNIQUEIDENTIFIER,
    @rol_codigo  VARCHAR(50),
    @motivo      NVARCHAR(300),
    @matriz_json NVARCHAR(MAX),
    @ip_origen   VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = N'ROL:' + ISNULL(@rol_codigo, N'');
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'PERMISOS_ROL_GUARDAR', 'Permisos', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    SET @motivo = LTRIM(RTRIM(ISNULL(@motivo, N'')));
    IF LEN(@motivo) < 10 THROW 50400, N'Escribe el motivo del cambio (al menos 10 caracteres).', 1;
    DECLARE @rol_id UNIQUEIDENTIFIER = (SELECT rol_id FROM v2.Roles WHERE codigo = @rol_codigo);
    IF @rol_id IS NULL THROW 50404, N'El rol no existe.', 1;
    IF @rol_codigo = 'ADMINISTRADOR' THROW 50400, N'El administrador ve todo y no depende de esta matriz.', 1;

    IF @matriz_json IS NULL OR ISJSON(@matriz_json) <> 1 THROW 50400, N'La matriz no es un JSON valido.', 1;
    DECLARE @m TABLE (pestana VARCHAR(20) PRIMARY KEY, nivel VARCHAR(6) NOT NULL);
    INSERT INTO @m (pestana, nivel) SELECT UPPER(pestana), UPPER(nivel) FROM OPENJSON(@matriz_json) WITH (pestana VARCHAR(20), nivel VARCHAR(6));
    IF NOT EXISTS (SELECT 1 FROM @m) THROW 50400, N'La matriz viene vacia.', 1;
    IF EXISTS (SELECT 1 FROM @m WHERE nivel NOT IN ('NO', 'VER', 'EDITAR')) THROW 50400, N'El nivel debe ser NO, VER o EDITAR.', 1;
    IF EXISTS (SELECT 1 FROM @m WHERE pestana = 'ADMINISTRACION' AND nivel <> 'NO') THROW 50400, N'La pestana ADMINISTRACION solo la ve el administrador: no se concede por matriz.', 1;
    IF EXISTS (SELECT 1 FROM @m WHERE pestana = 'VER_COSTOS' AND nivel = 'VER') THROW 50400, N'VER_COSTOS solo admite NO o EDITAR.', 1;
    IF EXISTS (SELECT 1 FROM @m x WHERE x.pestana <> 'VER_COSTOS'
                 AND NOT EXISTS (SELECT 1 FROM v2.Catalogos c WHERE c.catalogo = 'PESTANA' AND c.codigo = x.pestana AND c.activo = 1))
        THROW 50400, N'Hay una pestana que no existe en el catalogo PESTANA.', 1;

    BEGIN TRANSACTION;
    DECLARE @antes NVARCHAR(MAX) = (SELECT COALESCE(p.pestana, p.accion) AS pestana, p.nivel FROM v2.Permisos p WITH (UPDLOCK, HOLDLOCK)
                                    WHERE p.rol_id = @rol_id AND (p.pestana IN (SELECT pestana FROM @m) OR p.accion IN (SELECT pestana FROM @m WHERE pestana = 'VER_COSTOS')) FOR JSON PATH);
    MERGE v2.Permisos AS d
    USING (SELECT pestana, nivel FROM @m WHERE pestana <> 'VER_COSTOS') AS s ON d.rol_id = @rol_id AND d.pestana = s.pestana
    WHEN MATCHED AND d.nivel <> s.nivel THEN UPDATE SET nivel = s.nivel, cambiado_por = @actor_id, cambiado_en = SYSUTCDATETIME()
    WHEN NOT MATCHED THEN INSERT (rol_id, pestana, nivel, cambiado_por, cambiado_en) VALUES (@rol_id, s.pestana, s.nivel, @actor_id, SYSUTCDATETIME());
    MERGE v2.Permisos AS d
    USING (SELECT 'VER_COSTOS' AS accion, nivel FROM @m WHERE pestana = 'VER_COSTOS') AS s ON d.rol_id = @rol_id AND d.accion = s.accion
    WHEN MATCHED AND d.nivel <> s.nivel THEN UPDATE SET nivel = s.nivel, cambiado_por = @actor_id, cambiado_en = SYSUTCDATETIME()
    WHEN NOT MATCHED THEN INSERT (rol_id, accion, nivel, cambiado_por, cambiado_en) VALUES (@rol_id, s.accion, s.nivel, @actor_id, SYSUTCDATETIME());
    DECLARE @nuevo NVARCHAR(MAX) = (SELECT pestana, nivel FROM @m FOR JSON PATH);
    EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'PERMISOS_ROL_GUARDAR', 'Permisos', @id_texto, @antes, @nuevo, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT COALESCE(p.pestana, p.accion) AS pestana, p.nivel, p.cambiado_en
    FROM v2.Permisos p WHERE p.rol_id = @rol_id AND (p.pestana IS NOT NULL OR p.accion = 'VER_COSTOS') ORDER BY COALESCE(p.pestana, p.accion);
END
GO
SET NOEXEC OFF;
GO
