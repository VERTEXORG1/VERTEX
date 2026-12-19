SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__seguridad.guardar_permiso_accion.sql  (F07; ESCRITA, SIN APLICAR)
-- Marca o desmarca una accion (p. ej. CARGAR_ORDENES_MANT) para un ROL o para un USUARIO. Solo ADMINISTRADOR. Exactamente uno de @rol_codigo / @usuario_id.
--   @permitido = 1 -> fila (accion, EDITAR).  @permitido = 0 -> ROL: se borra la fila; USUARIO: fila con nivel NO (la fila de usuario manda sobre el rol; ver seguridad.tiene_accion).
--   Para volver a «lo que dice el rol» de un usuario, borrar su fila (no cubierto aqui).
-- Lista blanca de acciones: en @permitidas (agregar mas valores a la lista). Errores: 50400 datos, 50404 inexistente, 50403 sin permiso. Audita PERMISO_ACCION_GUARDAR.
-- Requiere R__seguridad.verificar_actor.sql y R__seguridad.tiene_accion.sql. REVERSA: DROP PROCEDURE seguridad.guardar_permiso_accion;
-- ============================================================
CREATE OR ALTER PROCEDURE seguridad.guardar_permiso_accion
    @actor_id    UNIQUEIDENTIFIER,
    @rol_codigo  VARCHAR(50) = NULL,
    @usuario_id  UNIQUEIDENTIFIER = NULL,
    @accion      VARCHAR(50),
    @permitido   BIT,
    @ip_origen   VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    DECLARE @id_texto NVARCHAR(100) = CONCAT(ISNULL(@rol_codigo, CONVERT(NVARCHAR(36), @usuario_id)), N':', @accion);
    EXEC seguridad.verificar_actor @actor_id, 'ADMINISTRADOR', 'PERMISO_ACCION_GUARDAR', 'Permisos', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    SET @rol_codigo = NULLIF(UPPER(LTRIM(RTRIM(@rol_codigo))), '');
    SET @accion = UPPER(LTRIM(RTRIM(ISNULL(@accion, ''))));
    IF (@rol_codigo IS NULL AND @usuario_id IS NULL) OR (@rol_codigo IS NOT NULL AND @usuario_id IS NOT NULL)
        THROW 50400, N'Indica un rol o un usuario, no ambos.', 1;
    IF @permitido IS NULL THROW 50400, N'Indica si la accion queda permitida.', 1;

    DECLARE @permitidas TABLE (accion VARCHAR(50) PRIMARY KEY);   -- lista blanca: agregar aqui las acciones nuevas
    INSERT INTO @permitidas (accion) VALUES ('CARGAR_ORDENES_MANT');
    IF NOT EXISTS (SELECT 1 FROM @permitidas WHERE accion = @accion) THROW 50400, N'Esa accion no se puede marcar desde aqui.', 1;

    DECLARE @rol_id UNIQUEIDENTIFIER = NULL;
    IF @rol_codigo IS NOT NULL
    BEGIN
        SELECT @rol_id = rol_id FROM seguridad.Roles WHERE codigo = @rol_codigo;
        IF @rol_id IS NULL THROW 50404, N'El rol no existe.', 1;
        IF @rol_codigo = 'ADMINISTRADOR' THROW 50400, N'El administrador puede todo y no depende de este permiso.', 1;
    END
    ELSE IF NOT EXISTS (SELECT 1 FROM seguridad.Usuarios WHERE usuario_id = @usuario_id) THROW 50404, N'El usuario no existe.', 1;

    DECLARE @nivel VARCHAR(6) = CASE WHEN @permitido = 1 THEN 'EDITAR' ELSE 'NO' END;
    DECLARE @antes NVARCHAR(MAX), @nuevo NVARCHAR(MAX);

    BEGIN TRANSACTION;
    SELECT @antes = (SELECT p.accion, p.nivel FROM seguridad.Permisos p WITH (UPDLOCK, HOLDLOCK)
                     WHERE p.accion = @accion AND ((@rol_id IS NOT NULL AND p.rol_id = @rol_id) OR (@usuario_id IS NOT NULL AND p.usuario_id = @usuario_id)) FOR JSON PATH);
    IF @rol_id IS NOT NULL AND @permitido = 0
    BEGIN
        DELETE FROM seguridad.Permisos WHERE rol_id = @rol_id AND accion = @accion;
        SET @nuevo = (SELECT @accion AS accion, CAST(NULL AS VARCHAR(6)) AS nivel FOR JSON PATH, INCLUDE_NULL_VALUES);
    END
    ELSE
    BEGIN
        MERGE seguridad.Permisos AS d
        USING (SELECT @rol_id AS rol_id, @usuario_id AS usuario_id) AS s
           ON d.accion = @accion AND ((s.rol_id IS NOT NULL AND d.rol_id = s.rol_id) OR (s.usuario_id IS NOT NULL AND d.usuario_id = s.usuario_id))
        WHEN MATCHED THEN UPDATE SET nivel = @nivel, cambiado_por = @actor_id, cambiado_en = SYSUTCDATETIME()
        WHEN NOT MATCHED THEN INSERT (rol_id, usuario_id, accion, nivel, cambiado_por, cambiado_en) VALUES (s.rol_id, s.usuario_id, @accion, @nivel, @actor_id, SYSUTCDATETIME());
        SET @nuevo = (SELECT @accion AS accion, @nivel AS nivel FOR JSON PATH);
    END
    EXEC seguridad.auditar @actor_id, @username, @contexto, 'PERMISO_ACCION_GUARDAR', 'Permisos', @id_texto, @antes, @nuevo, N'Permiso de accion', @ip_origen;
    COMMIT TRANSACTION;

    SELECT @accion AS accion, @rol_codigo AS rol_codigo, @usuario_id AS usuario_id, CASE WHEN @rol_id IS NOT NULL AND @permitido = 0 THEN CAST(0 AS BIT) ELSE @permitido END AS permitido;
END
GO
