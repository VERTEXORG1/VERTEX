SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__seguridad.retirar_usuario.sql  (V105)
-- «Eliminar» un usuario. Solo ADMINISTRADOR; no a si mismo; queda siempre un administrador activo.
--   Si nunca entro y ninguna tabla lo referencia (salvo sus propias filas de Permisos y UsuarioRoles) se BORRA.
--   Si no (incluido el error 547 de llave foranea) queda RETIRADO: activo = 0 y retirado_en.
-- Errores: 50400 motivo; 50403 sin permiso o sobre si mismo; 50404 no existe o ya retirado; 50409 ultimo administrador.
-- Devuelve una fila: borrado (bit). Audita USUARIO_BORRAR o USUARIO_RETIRAR.
-- Requiere V105 (columna retirado_en). REVERSA: DROP PROCEDURE seguridad.retirar_usuario;
-- ============================================================
CREATE OR ALTER PROCEDURE seguridad.retirar_usuario
    @actor_id   UNIQUEIDENTIFIER,
    @usuario_id UNIQUEIDENTIFIER,
    @motivo     NVARCHAR(300),
    @ip_origen  VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @actor NVARCHAR(200), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = CONVERT(NVARCHAR(36), @usuario_id);
    EXEC seguridad.verificar_actor @actor_id, 'ADMINISTRADOR', 'USUARIO_RETIRAR', 'Usuarios', @id_texto, @ip_origen, @actor OUTPUT, @contexto OUTPUT;

    SET @motivo = LTRIM(RTRIM(ISNULL(@motivo, N'')));
    IF @motivo = N'' THROW 50400, N'El motivo es obligatorio.', 1;
    IF @usuario_id = @actor_id THROW 50403, N'No puedes eliminarte a ti mismo.', 1;

    DECLARE @antes NVARCHAR(MAX), @ultimo DATETIME2(3), @borrado BIT = 0, @es_admin BIT = 0;
    SELECT @ultimo = u.ultimo_acceso,
           @antes = (SELECT u.username, u.nombre, u.email, u.activo,
                            (SELECT MIN(r.codigo) FROM seguridad.UsuarioRoles ur JOIN seguridad.Roles r ON r.rol_id = ur.rol_id WHERE ur.usuario_id = u.usuario_id) AS rol
                     FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES)
    FROM seguridad.Usuarios u WHERE u.usuario_id = @usuario_id AND u.retirado_en IS NULL;
    IF @antes IS NULL THROW 50404, N'El usuario no existe o ya fue retirado.', 1;
    IF EXISTS (SELECT 1 FROM seguridad.UsuarioRoles ur JOIN seguridad.Roles r ON r.rol_id = ur.rol_id
               WHERE ur.usuario_id = @usuario_id AND r.codigo = 'ADMINISTRADOR') SET @es_admin = 1;
    IF @es_admin = 1 AND NOT EXISTS (SELECT 1 FROM seguridad.Usuarios u
            JOIN seguridad.UsuarioRoles ur ON ur.usuario_id = u.usuario_id
            JOIN seguridad.Roles r ON r.rol_id = ur.rol_id AND r.activo = 1
            WHERE r.codigo = 'ADMINISTRADOR' AND u.activo = 1 AND u.puede_entrar = 1 AND u.usuario_id <> @usuario_id)
        THROW 50409, N'Debe quedar al menos un administrador activo.', 1;

    -- Columnas que guardan usuarios sin llave foranea: tambien cuentan como historial
    IF @ultimo IS NULL
       AND NOT EXISTS (SELECT 1 FROM red.Sondas WHERE alta_por = @usuario_id OR baja_por = @usuario_id)
       AND NOT EXISTS (SELECT 1 FROM bandeja.SesionesMarcha WHERE asociada_por = @usuario_id OR resuelto_por = @usuario_id)
       AND NOT EXISTS (SELECT 1 FROM red.EventosRed WHERE clasificado_por = @usuario_id OR resuelto_por = @usuario_id)
       AND NOT EXISTS (SELECT 1 FROM bandeja.AvisosBandeja WHERE clasificado_usuario_id = @usuario_id)
       AND NOT EXISTS (SELECT 1 FROM energia.LecturasMedidorEnergia WHERE registrado_por = @usuario_id)
       AND NOT EXISTS (SELECT 1 FROM bandeja.Paros WHERE clasificado_por = @usuario_id)
    BEGIN
        BEGIN TRY
            BEGIN TRANSACTION;
            DELETE FROM seguridad.Permisos     WHERE usuario_id = @usuario_id;
            DELETE FROM seguridad.UsuarioRoles WHERE usuario_id = @usuario_id;
            DELETE FROM seguridad.Usuarios     WHERE usuario_id = @usuario_id;
            EXEC seguridad.auditar @actor_id, @actor, @contexto, 'USUARIO_BORRAR', 'Usuarios', @id_texto, @antes, NULL, @motivo, @ip_origen;
            COMMIT TRANSACTION;
            SET @borrado = 1;
        END TRY
        BEGIN CATCH
            IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
            IF ERROR_NUMBER() <> 547 THROW;   -- 547: alguna tabla lo referencia, se retira
        END CATCH
    END

    IF @borrado = 0
    BEGIN
        BEGIN TRANSACTION;
        UPDATE seguridad.Usuarios SET activo = 0, retirado_en = SYSUTCDATETIME() WHERE usuario_id = @usuario_id;
        EXEC seguridad.auditar @actor_id, @actor, @contexto, 'USUARIO_RETIRAR', 'Usuarios', @id_texto, @antes, N'{"retirado":true}', @motivo, @ip_origen;
        COMMIT TRANSACTION;
    END

    SELECT @borrado AS borrado;
END
GO
