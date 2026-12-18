SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__red.cambiar_opcion_captura.sql  (F07, esquema v2; requiere V072 sistema.Parametros y R__sistema.guardar_parametro)
-- Cambia la opcion de captura A/B. @opcion 'A' o 'B' (50400 si no); @motivo obligatorio (50400). Si ya esta en esa opcion no hace
-- nada (cambio = 0). Falta la clave: 50404. Solo ADMINISTRADOR (50403, lo verifica sistema.guardar_parametro y audita el DENEGADO).
-- v2: la clave vive SOLO en sistema.Parametros (se acabo la doble escritura ConfiguracionSistema + ParametrosHistorial). El cambio delega en
--   sistema.guardar_parametro (cierra la vigencia GLOBAL y abre otra); la auditoria 'OPCION_CAPTURA_CAMBIAR' la escribe este
--   procedimiento en seguridad.Auditoria con el mismo patron (guardar se llama con @sin_auditoria = 1, solo permitido desde un procedimiento).
--   Admin verificado aqui con seguridad.Usuarios/UsuarioRoles/Roles (patron de parametro_guardar_v2; sp_vx_actor_admin_verificar sigue en dbo).
-- Firma igual que la vieja (@actor_id sigue siendo UNIQUEIDENTIFIER: seguridad.Usuarios conserva el guid). Devuelve: opcion, desde, cambio (0/1).
-- Re-ejecutable (CREATE OR ALTER).
-- ============================================================
CREATE OR ALTER PROCEDURE red.cambiar_opcion_captura
    @actor_id  UNIQUEIDENTIFIER,
    @opcion    VARCHAR(1),
    @motivo    NVARCHAR(300),
    @ip_origen VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @opcion = UPPER(LTRIM(RTRIM(@opcion)));
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username VARCHAR(100), @es_admin BIT = 0, @contexto VARCHAR(20) = CASE DB_NAME() WHEN N'VERTEX_DEMO' THEN 'DEMO' ELSE 'REAL' END;
    SELECT @username = u.username, @es_admin = MAX(CASE WHEN r.codigo = 'ADMINISTRADOR' THEN 1 ELSE 0 END)
    FROM seguridad.Usuarios u
    LEFT JOIN seguridad.UsuarioRoles ur ON ur.usuario_id = u.usuario_id
    LEFT JOIN seguridad.Roles r ON r.rol_id = ur.rol_id AND r.activo = 1
    WHERE u.usuario_id = @actor_id AND u.activo = 1
    GROUP BY u.username;
    IF @es_admin = 0
    BEGIN
        INSERT INTO seguridad.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, ip_origen)
        VALUES (CASE WHEN @username IS NULL THEN NULL ELSE @actor_id END, @username, 'OPCION_CAPTURA_CAMBIAR', 'Parametros', 'OPCION_CAPTURA',
                'DENEGADO', @contexto, N'Solo un administrador puede hacer este cambio.', @ip_origen);
        THROW 50403, N'No tienes permiso para esta accion.', 1;
    END

    IF @opcion IS NULL OR @opcion NOT IN ('A', 'B')
        THROW 50400, N'La opcion de captura debe ser A o B.', 1;
    IF @motivo IS NULL
        THROW 50400, N'El motivo es obligatorio.', 1;

    BEGIN TRANSACTION;

    DECLARE @actual NVARCHAR(1000), @desde DATETIME2(3);
    SELECT @actual = valor, @desde = vigente_desde
    FROM sistema.Parametros WITH (UPDLOCK, HOLDLOCK)
    WHERE clave = 'OPCION_CAPTURA' AND ambito = 'GLOBAL' AND ambito_id IS NULL AND vigente_hasta IS NULL;

    IF @actual IS NULL
        THROW 50404, N'Falta la clave OPCION_CAPTURA en sistema.Parametros.', 1;

    IF @actual = @opcion
    BEGIN
        COMMIT TRANSACTION;
        SELECT @opcion AS opcion, @desde AS desde, CAST(0 AS BIT) AS cambio;
        RETURN;
    END

    DECLARE @ahora DATETIME2(3) = SYSUTCDATETIME();
    EXEC sistema.guardar_parametro @clave = 'OPCION_CAPTURA', @ambito = 'GLOBAL', @ambito_id = NULL, @valor = @opcion,
                                        @motivo = @motivo, @usuario_id = @actor_id, @vigente_desde = @ahora, @sin_auditoria = 1;

    INSERT INTO seguridad.Auditoria
        (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, valor_anterior, valor_nuevo, detalle, motivo, ip_origen)
    VALUES
        (@actor_id, @username, 'OPCION_CAPTURA_CAMBIAR', 'Parametros', 'OPCION_CAPTURA', 'EXITO', @contexto,
         (SELECT @actual AS opcion, @desde AS desde FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
         (SELECT @opcion AS opcion, @ahora AS desde FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
         @motivo, @motivo, @ip_origen);

    COMMIT TRANSACTION;

    SELECT @opcion AS opcion, @ahora AS desde, CAST(1 AS BIT) AS cambio;
END
GO
