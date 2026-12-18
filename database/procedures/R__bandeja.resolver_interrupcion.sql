SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__bandeja.resolver_interrupcion.sql   (F07, esquema nuevo v2; requiere V053 red.EventosRed, bandeja.CausasParo)
-- ESCRITA, SIN APLICAR. Version v2 de dbo.sp_vx_interrupcion_resolver: anota la causa de una interrupcion de energia / red o de un bajon de
-- tension (queda "resuelto"). Solo ADMINISTRADOR (50403, DENEGADO en seguridad.Auditoria).
--   @tipo 'INTERRUPCION' (red.EventosRed tipo ENERGIA o WIFI) o 'TENSION' (red.EventosRed tipo TENSION); @causa_id de bandeja.CausasParo (50404).
--   @causa (solo INTERRUPCION): RED_EXTERNA, INTERNA, GUARDAMOTOR_RIEL, GUARDAMOTOR_CAJA, WIFI_PLANTA, PROGRAMADA, DESCONOCIDA.
-- CAMBIO DE FIRMA: ninguno de tipo. @id sigue BIGINT, pero ahora es SIEMPRE red.EventosRed.evento_red_id (una sola tabla para las dos clases; el @tipo
--   solo comprueba que la fila sea de esa clase: si no, 50404). Los ids de interrupciones viejas se conservaron (V053); los de EventosTension no (ids nuevos).
-- Audita INTERRUPCION_RESOLVER (entidad EventosRed). Devuelve: id, tipo, causa_id, resuelto_en.
-- ============================================================
CREATE OR ALTER PROCEDURE bandeja.resolver_interrupcion
    @tipo       VARCHAR(12),
    @id         BIGINT,
    @causa_id   SMALLINT,
    @usuario_id UNIQUEIDENTIFIER,
    @causa      VARCHAR(16)   = NULL,
    @nota       NVARCHAR(500) = NULL,
    @ip_origen  VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @tipo = UPPER(LTRIM(RTRIM(ISNULL(@tipo, ''))));
    DECLARE @username NVARCHAR(100), @es_admin BIT = 0, @contexto VARCHAR(20) = CASE DB_NAME() WHEN N'VERTEX_DEMO' THEN 'DEMO' ELSE 'REAL' END;
    DECLARE @id_texto NVARCHAR(100) = CONCAT(@tipo, N'|', @id);
    SELECT @username = u.username, @es_admin = MAX(CASE WHEN r.codigo = 'ADMINISTRADOR' THEN 1 ELSE 0 END)
    FROM seguridad.Usuarios u
    LEFT JOIN seguridad.UsuarioRoles ur ON ur.usuario_id = u.usuario_id
    LEFT JOIN seguridad.Roles r ON r.rol_id = ur.rol_id AND r.activo = 1
    WHERE u.usuario_id = @usuario_id AND u.activo = 1
    GROUP BY u.username;
    IF @es_admin = 0
    BEGIN
        INSERT INTO seguridad.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, ip_origen)
        VALUES (CASE WHEN @username IS NULL THEN NULL ELSE @usuario_id END, @username, 'INTERRUPCION_RESOLVER', 'EventosRed', @id_texto,
                'DENEGADO', @contexto, N'Solo un administrador puede hacer este cambio.', @ip_origen);
        THROW 50403, N'No tienes permiso para esta accion.', 1;
    END
    IF @tipo NOT IN ('INTERRUPCION', 'TENSION') THROW 50400, N'Tipo invalido: INTERRUPCION o TENSION.', 1;
    IF NOT EXISTS (SELECT 1 FROM bandeja.CausasParo WHERE causa_id = @causa_id) THROW 50404, N'La causa no existe.', 1;
    IF @causa IS NOT NULL AND @causa NOT IN ('RED_EXTERNA', 'INTERNA', 'GUARDAMOTOR_RIEL', 'GUARDAMOTOR_CAJA', 'WIFI_PLANTA', 'PROGRAMADA', 'DESCONOCIDA')
        THROW 50400, N'Causa invalida.', 1;
    DECLARE @ahora DATETIME2(3) = SYSUTCDATETIME(), @n INT;
    BEGIN TRANSACTION;
    IF @tipo = 'INTERRUPCION'
        UPDATE red.EventosRed
        SET causa_id = @causa_id, resuelto_por = @usuario_id, resuelto_en = @ahora, causa = ISNULL(@causa, causa),
            clasificado_por = @usuario_id, clasificado_en = @ahora, nota = ISNULL(@nota, nota)
        WHERE evento_red_id = @id AND tipo IN ('ENERGIA', 'WIFI');
    ELSE
        UPDATE red.EventosRed SET causa_id = @causa_id, resuelto_por = @usuario_id, resuelto_en = @ahora
        WHERE evento_red_id = @id AND tipo = 'TENSION';
    SET @n = @@ROWCOUNT;
    IF @n = 0 THROW 50404, N'El registro no existe.', 1;
    DECLARE @d NVARCHAR(MAX) = (SELECT @tipo AS tipo, @causa_id AS causa_id, @causa AS causa FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    INSERT INTO seguridad.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, valor_nuevo, motivo, ip_origen)
    VALUES (@usuario_id, @username, 'INTERRUPCION_RESOLVER', 'EventosRed', @id_texto, 'EXITO', @contexto, @d, @nota, @ip_origen);
    COMMIT TRANSACTION;
    SELECT @id AS id, @tipo AS tipo, @causa_id AS causa_id, CAST(@ahora AS DATETIME2(0)) AS resuelto_en;
END
GO
