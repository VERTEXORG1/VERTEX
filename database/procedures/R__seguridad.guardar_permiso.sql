SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__seguridad.guardar_permiso.sql  (F07, esquema nuevo v2; requiere V073 seguridad.Permisos, V070 sistema.Catalogos, V071)
-- Version _v2 que reemplaza a la vez sp_vx_permisos_pestana_guardar, sp_vx_usuario_area_asignar y la gestion de RolPermisos:
-- pone o quita UN permiso de un rol o de un usuario en seguridad.Permisos. Solo ADMINISTRADOR (50403).
--   Sujeto: exactamente uno de @rol_id o @usuario_id (50400; 50404 si no existe). Un usuario ADMINISTRADOR no se edita (50400):
--           ve todo y no depende de la tabla.
--   Objeto: exactamente uno de @pestana (catalogo PESTANA), @accion (catalogo PERMISO_ACCION) o @seccion_codigo (planta.Secciones.codigo,
--           activa). 50400 si el texto no esta en el catalogo, 50404 si la seccion no existe.
--   @nivel: pestana NO/VER/EDITAR; accion NO/EDITAR (EDITAR = otorgado); seccion NO/VER (VER = el usuario ve esa seccion).
--           Obligatorio salvo @quitar = 1 (borra la fila).
--   @motivo obligatorio, 10 a 300 caracteres (50400). Sin cambio real: cambio = 0 y no audita.
-- Audita PERMISO_GUARDAR en seguridad.Auditoria (entidad nueva 'Permisos') con antes y despues.
-- Devuelve: tipo (pestana/accion/seccion), objeto, nivel (NULL si se quito), cambio (0/1).
-- Re-ejecutable (CREATE OR ALTER). Solo se crea en VERTEX_V2.
-- ============================================================
CREATE OR ALTER PROCEDURE seguridad.guardar_permiso
    @actor_id       UNIQUEIDENTIFIER,
    @motivo         NVARCHAR(300),
    @rol_id         UNIQUEIDENTIFIER = NULL,
    @usuario_id     UNIQUEIDENTIFIER = NULL,
    @pestana        VARCHAR(20)  = NULL,
    @accion         VARCHAR(100) = NULL,
    @seccion_codigo VARCHAR(30)  = NULL,
    @nivel          VARCHAR(6)   = NULL,
    @quitar         BIT          = 0,
    @ip_origen      VARCHAR(45)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @pestana = NULLIF(UPPER(LTRIM(RTRIM(@pestana))), '');
    SET @accion = NULLIF(UPPER(LTRIM(RTRIM(@accion))), '');
    SET @seccion_codigo = NULLIF(UPPER(LTRIM(RTRIM(@seccion_codigo))), '');
    SET @nivel = NULLIF(UPPER(LTRIM(RTRIM(@nivel))), '');
    SET @motivo = LTRIM(RTRIM(ISNULL(@motivo, N'')));
    SET @quitar = ISNULL(@quitar, 0);

    DECLARE @tipo VARCHAR(7) = CASE WHEN @pestana IS NOT NULL THEN 'pestana' WHEN @accion IS NOT NULL THEN 'accion' ELSE 'seccion' END;
    DECLARE @objeto NVARCHAR(100) = COALESCE(@pestana, @accion, @seccion_codigo, N'');
    DECLARE @id_texto NVARCHAR(200) = CONCAT(CASE WHEN @rol_id IS NOT NULL THEN CONCAT(N'rol:', @rol_id) ELSE CONCAT(N'usuario:', @usuario_id) END, N'|', @tipo, N':', @objeto);

    -- Actor administrador (v2)
    DECLARE @username NVARCHAR(100), @es_admin BIT = 0, @contexto VARCHAR(20) = CASE DB_NAME() WHEN N'VERTEX_DEMO' THEN 'DEMO' ELSE 'REAL' END;
    SELECT @username = u.username, @es_admin = MAX(CASE WHEN r.codigo = 'ADMINISTRADOR' THEN 1 ELSE 0 END)
    FROM seguridad.Usuarios u
    LEFT JOIN seguridad.UsuarioRoles ur ON ur.usuario_id = u.usuario_id
    LEFT JOIN seguridad.Roles r ON r.rol_id = ur.rol_id AND r.activo = 1
    WHERE u.usuario_id = @actor_id AND u.activo = 1
    GROUP BY u.username;
    IF @es_admin = 0
    BEGIN
        INSERT INTO seguridad.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, ip_origen)
        VALUES (CASE WHEN @username IS NULL THEN NULL ELSE @actor_id END, @username, 'PERMISO_GUARDAR', 'Permisos', @id_texto,
                'DENEGADO', @contexto, N'Solo un administrador puede hacer este cambio.', @ip_origen);
        THROW 50403, N'No tienes permiso para esta accion.', 1;
    END

    IF LEN(@motivo) < 10 OR LEN(@motivo) > 300
        THROW 50400, N'Escribe el motivo del cambio (de 10 a 300 caracteres).', 1;
    IF (@rol_id IS NULL AND @usuario_id IS NULL) OR (@rol_id IS NOT NULL AND @usuario_id IS NOT NULL)
        THROW 50400, N'Indica exactamente uno: el rol o el usuario.', 1;
    IF (CASE WHEN @pestana IS NULL THEN 0 ELSE 1 END + CASE WHEN @accion IS NULL THEN 0 ELSE 1 END + CASE WHEN @seccion_codigo IS NULL THEN 0 ELSE 1 END) <> 1
        THROW 50400, N'Indica exactamente uno: pestana, accion o seccion.', 1;

    IF @quitar = 0
    BEGIN
        IF @nivel IS NULL OR @nivel NOT IN ('NO', 'VER', 'EDITAR')
            THROW 50400, N'El nivel debe ser NO, VER o EDITAR.', 1;
        IF @tipo = 'accion' AND @nivel NOT IN ('NO', 'EDITAR')
            THROW 50400, N'Una accion se otorga con EDITAR o se niega con NO.', 1;
        IF @tipo = 'seccion' AND @nivel NOT IN ('NO', 'VER')
            THROW 50400, N'Una seccion se concede con VER o se niega con NO.', 1;
    END

    IF @usuario_id IS NOT NULL
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM seguridad.Usuarios WHERE usuario_id = @usuario_id) THROW 50404, N'El usuario no existe.', 1;
        IF EXISTS (SELECT 1 FROM seguridad.UsuarioRoles ur JOIN seguridad.Roles r ON r.rol_id = ur.rol_id WHERE ur.usuario_id = @usuario_id AND r.codigo = 'ADMINISTRADOR')
            THROW 50400, N'El administrador ve todo y no depende de los permisos.', 1;
    END
    ELSE IF NOT EXISTS (SELECT 1 FROM seguridad.Roles WHERE rol_id = @rol_id) THROW 50404, N'El rol no existe.', 1;

    DECLARE @seccion_id TINYINT = NULL;
    IF @tipo = 'pestana' AND NOT EXISTS (SELECT 1 FROM sistema.Catalogos WHERE catalogo = 'PESTANA' AND codigo = @pestana AND activo = 1)
        THROW 50400, N'La pestana no existe en el catalogo PESTANA.', 1;
    IF @tipo = 'accion' AND NOT EXISTS (SELECT 1 FROM sistema.Catalogos WHERE catalogo = 'PERMISO_ACCION' AND codigo = @accion AND activo = 1)
        THROW 50400, N'La accion no existe en el catalogo PERMISO_ACCION.', 1;
    IF @tipo = 'seccion'
    BEGIN
        SELECT @seccion_id = seccion_id FROM planta.Secciones WHERE codigo = @seccion_codigo AND activa = 1;
        IF @seccion_id IS NULL THROW 50404, N'La seccion no existe.', 1;
    END

    BEGIN TRANSACTION;

    DECLARE @num INT, @nivel_ant VARCHAR(6);
    SELECT @num = permiso_num, @nivel_ant = nivel FROM seguridad.Permisos WITH (UPDLOCK, HOLDLOCK)
    WHERE ((@rol_id IS NOT NULL AND rol_id = @rol_id) OR (@usuario_id IS NOT NULL AND usuario_id = @usuario_id))
      AND ISNULL(pestana, '') = ISNULL(@pestana, '') AND ISNULL(accion, '') = ISNULL(@accion, '') AND ISNULL(seccion_id, 0) = ISNULL(@seccion_id, 0);

    IF (@quitar = 1 AND @num IS NULL) OR (@quitar = 0 AND @num IS NOT NULL AND @nivel_ant = @nivel)
    BEGIN
        COMMIT TRANSACTION;
        SELECT @tipo AS tipo, @objeto AS objeto, @nivel_ant AS nivel, CAST(0 AS BIT) AS cambio;
        RETURN;
    END

    IF @quitar = 1
        DELETE FROM seguridad.Permisos WHERE permiso_num = @num;
    ELSE IF @num IS NOT NULL
        UPDATE seguridad.Permisos SET nivel = @nivel, cambiado_por = @actor_id, cambiado_en = SYSUTCDATETIME() WHERE permiso_num = @num;
    ELSE
        INSERT INTO seguridad.Permisos (rol_id, usuario_id, pestana, accion, seccion_id, nivel, cambiado_por)
        VALUES (@rol_id, @usuario_id, @pestana, @accion, @seccion_id, @nivel, @actor_id);

    DECLARE @a NVARCHAR(MAX) = (SELECT @tipo AS tipo, @objeto AS objeto, @nivel_ant AS nivel FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @d NVARCHAR(MAX) = (SELECT @tipo AS tipo, @objeto AS objeto, CASE WHEN @quitar = 1 THEN NULL ELSE @nivel END AS nivel FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    INSERT INTO seguridad.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, valor_anterior, valor_nuevo, detalle, motivo, ip_origen)
    VALUES (@actor_id, @username, 'PERMISO_GUARDAR', 'Permisos', @id_texto, 'EXITO', @contexto, @a, @d, @motivo, @motivo, @ip_origen);

    COMMIT TRANSACTION;

    SELECT @tipo AS tipo, @objeto AS objeto, CASE WHEN @quitar = 1 THEN NULL ELSE @nivel END AS nivel, CAST(1 AS BIT) AS cambio;
END
GO
