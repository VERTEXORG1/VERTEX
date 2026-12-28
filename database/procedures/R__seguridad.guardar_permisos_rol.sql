SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__seguridad.guardar_permisos_rol.sql  (V105: areas por rol)
-- Guarda el nivel NO/VER/EDITAR de AREAS (planta.Secciones) para un ROL (filas seguridad.Permisos con rol_id + seccion_id). Solo ADMINISTRADOR.
-- @matriz_json = [{"area":"LINEAS","nivel":"EDITAR"}, ...] solo las que cambian. Ademas admite {"area":"VER_COSTOS","nivel":"EDITAR"|"NO"}
--   (el permiso de ver pesos; es una fila de tipo accion; VER no vale para el).
-- Errores: motivo < 10 caracteres 50400; rol inexistente 50404; rol ADMINISTRADOR 50400; JSON invalido, vacio, nivel o area desconocidos 50400.
--   Audita PERMISOS_ROL_GUARDAR (entidad Permisos, id ROL:codigo) con antes y despues.
-- Devuelve las filas del rol: area (o VER_COSTOS), nivel, cambiado_en.
-- REVERSA: volver a la version V088 de este archivo.
-- ============================================================
CREATE OR ALTER PROCEDURE seguridad.guardar_permisos_rol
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
    EXEC seguridad.verificar_actor @actor_id, 'ADMINISTRADOR', 'PERMISOS_ROL_GUARDAR', 'Permisos', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    SET @motivo = LTRIM(RTRIM(ISNULL(@motivo, N'')));
    IF LEN(@motivo) < 10 THROW 50400, N'Escribe el motivo del cambio (al menos 10 caracteres).', 1;
    DECLARE @rol_id UNIQUEIDENTIFIER = (SELECT rol_id FROM seguridad.Roles WHERE codigo = @rol_codigo);
    IF @rol_id IS NULL THROW 50404, N'El rol no existe.', 1;
    IF @rol_codigo = 'ADMINISTRADOR' THROW 50400, N'El administrador ve todo y no depende de esta matriz.', 1;

    IF @matriz_json IS NULL OR ISJSON(@matriz_json) <> 1 THROW 50400, N'La matriz no es un JSON valido.', 1;
    DECLARE @m TABLE (area VARCHAR(30) COLLATE DATABASE_DEFAULT PRIMARY KEY, nivel VARCHAR(6) COLLATE DATABASE_DEFAULT NOT NULL);
    INSERT INTO @m (area, nivel) SELECT UPPER(area), UPPER(nivel) FROM OPENJSON(@matriz_json) WITH (area VARCHAR(30), nivel VARCHAR(6));
    IF NOT EXISTS (SELECT 1 FROM @m) THROW 50400, N'La matriz viene vacia.', 1;
    IF EXISTS (SELECT 1 FROM @m WHERE nivel NOT IN ('NO', 'VER', 'EDITAR')) THROW 50400, N'El nivel debe ser NO, VER o EDITAR.', 1;
    IF EXISTS (SELECT 1 FROM @m WHERE area = 'VER_COSTOS' AND nivel = 'VER') THROW 50400, N'VER_COSTOS solo admite NO o EDITAR.', 1;
    IF EXISTS (SELECT 1 FROM @m x WHERE x.area <> 'VER_COSTOS'
                 AND NOT EXISTS (SELECT 1 FROM planta.Secciones s WHERE s.codigo = x.area AND s.activa = 1))
        THROW 50400, N'Hay un area que no existe o no esta activa.', 1;

    BEGIN TRANSACTION;
    DECLARE @antes NVARCHAR(MAX) = (SELECT COALESCE(s.codigo, p.accion) AS area, p.nivel
                                    FROM seguridad.Permisos p WITH (UPDLOCK, HOLDLOCK)
                                    LEFT JOIN planta.Secciones s ON s.seccion_id = p.seccion_id
                                    WHERE p.rol_id = @rol_id AND (s.codigo IN (SELECT area FROM @m) OR (p.accion = 'VER_COSTOS' AND EXISTS (SELECT 1 FROM @m WHERE area = 'VER_COSTOS')))
                                    FOR JSON PATH);
    MERGE seguridad.Permisos AS d
    USING (SELECT s.seccion_id, x.nivel FROM @m x JOIN planta.Secciones s ON s.codigo = x.area AND s.activa = 1) AS o ON d.rol_id = @rol_id AND d.seccion_id = o.seccion_id
    WHEN MATCHED AND d.nivel <> o.nivel THEN UPDATE SET nivel = o.nivel, cambiado_por = @actor_id, cambiado_en = SYSUTCDATETIME()
    WHEN NOT MATCHED THEN INSERT (rol_id, seccion_id, nivel, cambiado_por, cambiado_en) VALUES (@rol_id, o.seccion_id, o.nivel, @actor_id, SYSUTCDATETIME());
    MERGE seguridad.Permisos AS d
    USING (SELECT 'VER_COSTOS' AS accion, nivel FROM @m WHERE area = 'VER_COSTOS') AS o ON d.rol_id = @rol_id AND d.accion = o.accion
    WHEN MATCHED AND d.nivel <> o.nivel THEN UPDATE SET nivel = o.nivel, cambiado_por = @actor_id, cambiado_en = SYSUTCDATETIME()
    WHEN NOT MATCHED THEN INSERT (rol_id, accion, nivel, cambiado_por, cambiado_en) VALUES (@rol_id, o.accion, o.nivel, @actor_id, SYSUTCDATETIME());
    DECLARE @nuevo NVARCHAR(MAX) = (SELECT area, nivel FROM @m FOR JSON PATH);
    EXEC seguridad.auditar @actor_id, @username, @contexto, 'PERMISOS_ROL_GUARDAR', 'Permisos', @id_texto, @antes, @nuevo, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT COALESCE(s.codigo, p.accion) AS area, p.nivel, p.cambiado_en
    FROM seguridad.Permisos p LEFT JOIN planta.Secciones s ON s.seccion_id = p.seccion_id
    WHERE p.rol_id = @rol_id AND (p.seccion_id IS NOT NULL OR p.accion = 'VER_COSTOS') ORDER BY COALESCE(s.codigo, p.accion);
END
GO
