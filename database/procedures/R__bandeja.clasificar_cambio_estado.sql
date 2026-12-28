SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__bandeja.clasificar_cambio_estado.sql   (F07, esquema nuevo v2; requiere V053 bandeja.AvisosBandeja/Paros, V070 sistema.Catalogos/CausasParo)
-- Aplicada en VERTEX_V2 local el 16/12/2026. Version v2 de dbo.sp_vx_cambio_estado_clasificar: el administrador elige el motivo de un aviso de la Bandeja.
-- CAMBIO DE FIRMA: @cambio_id UNIQUEIDENTIFIER -> @cambio_num INT (bandeja.AvisosBandeja.cambio_num). El resultado devuelve cambio_num.
-- Misma logica: permiso = pestana BANDEJA con nivel EDITAR (V088; el ADMINISTRADOR siempre; antes lista fija de roles) (50403, DENEGADO en seguridad.Auditoria); aviso inexistente 50404; motivo fuera de lista o aviso cerrado 50400;
-- reclasificable mientras siga abierto. Motivos: RETIRADO, SONDA_DANADA, MANTENIMIENTO, APAGADO, OTRO. @causa_id enlaza con bandeja.CausasParo (activa);
-- si el aviso tiene paro enlazado, el paro PROPUESTO pasa a CONFIRMADO con esa causa. Aplica a todo tipo de aviso (tambien LECT_SIN_IDENT y CONTROL_RESUMEN).
-- Cambios de esquema: el CERO sale de planta.Equipos por equipo_num (LECT_SIN_IDENT puede no tener equipo: se rotula con el inversor);
--   CatalogosValores -> sistema.Catalogos (advertencia_valor_id = catalogo_id); admin por seguridad.Usuarios/UsuarioRoles/Roles; auditoria directa en seguridad.Auditoria.
-- DUDA DE DISENO: planta.Equipos ya no tiene revisar_cambio_id (el vinculo "esta marca la puso este aviso"). Se apaga revisar_antes_uso solo si NO queda
--   otro aviso abierto POSIBLE_SEDIMENTACION del equipo (el aviso que se clasifica no cuenta). Alternativa: agregar columna revisar_cambio_num a planta.Equipos.
-- ============================================================
CREATE OR ALTER PROCEDURE bandeja.clasificar_cambio_estado
    @actor_id   UNIQUEIDENTIFIER,
    @cambio_num INT,
    @motivo     VARCHAR(15) = NULL,
    @nota       NVARCHAR(500) = NULL,
    @ip_origen  VARCHAR(45) = NULL,
    @causa_id   SMALLINT = NULL,
    @instante   DATETIME2(3) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @motivo = UPPER(NULLIF(LTRIM(RTRIM(@motivo)), ''));
    SET @nota   = NULLIF(LTRIM(RTRIM(@nota)), N'');

    DECLARE @username NVARCHAR(100), @es_admin BIT = 0, @contexto VARCHAR(20) = CASE DB_NAME() WHEN N'VERTEX_DEMO' THEN 'DEMO' ELSE 'REAL' END;
    DECLARE @id_texto NVARCHAR(100) = CAST(@cambio_num AS NVARCHAR(100));
    -- Permiso (V088): pestana BANDEJA con nivel EDITAR (el ADMINISTRADOR siempre); antes, lista fija de roles (igual que bandeja.clasificar_paro)
    SELECT @username = u.username FROM seguridad.Usuarios u WHERE u.usuario_id = @actor_id AND u.activo = 1;
    IF @username IS NOT NULL AND seguridad.nivel_efectivo(@actor_id, 'BANDEJA') = 'EDITAR' SET @es_admin = 1;
    IF @es_admin = 0
    BEGIN
        INSERT INTO seguridad.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, ip_origen)
        VALUES (CASE WHEN @username IS NULL THEN NULL ELSE @actor_id END, @username, 'CAMBIO_ESTADO_CLASIFICAR', 'CambiosEstado', @id_texto,
                'DENEGADO', @contexto, N'Tu rol no puede hacer este cambio.', @ip_origen);
        THROW 50403, N'No tienes permiso para esta accion.', 1;
    END

    DECLARE @cod_causa VARCHAR(30);
    IF @causa_id IS NOT NULL
    BEGIN
        SELECT @cod_causa = codigo FROM bandeja.CausasParo WHERE causa_id = @causa_id AND activo = 1;
        IF @cod_causa IS NULL
            THROW 50400, N'La causa no existe o esta apagada.', 1;
        IF @motivo IS NULL
            SET @motivo = CASE @cod_causa WHEN 'STANDBY_PRODUCCION' THEN 'APAGADO' WHEN 'ORDEN_MANTENIMIENTO' THEN 'MANTENIMIENTO' ELSE 'OTRO' END;
    END
    IF @motivo IS NULL OR @motivo NOT IN ('RETIRADO', 'SONDA_DANADA', 'MANTENIMIENTO', 'APAGADO', 'OTRO')
        THROW 50400, N'Elija un motivo: retirado, sonda danada, mantenimiento, apagado u otro.', 1;

    BEGIN TRANSACTION;

    DECLARE @estado VARCHAR(12), @antes NVARCHAR(MAX), @cero VARCHAR(30), @paro BIGINT, @adv SMALLINT, @equipo SMALLINT, @existe BIT = 0;
    SELECT @existe = 1, @estado = c.estado, @cero = ISNULL(e.codigo, CONCAT('INV-', c.inversor_num)), @paro = c.paro_id, @adv = c.advertencia_valor_id,
           @equipo = c.equipo_num,
           @antes = (SELECT c.estado, c.motivo, c.nota, c.clasificado_por, c.causa_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES)
    FROM bandeja.AvisosBandeja c WITH (UPDLOCK, HOLDLOCK)
    LEFT JOIN planta.Equipos e ON e.equipo_num = c.equipo_num
    WHERE c.cambio_num = @cambio_num;

    IF @existe = 0
        THROW 50404, N'El aviso no existe.', 1;
    IF @estado = 'CERRADO'
        THROW 50400, N'El aviso ya esta cerrado.', 1;

    DECLARE @ahora DATETIME2(3) = ISNULL(@instante, SYSUTCDATETIME());
    UPDATE bandeja.AvisosBandeja
    SET estado = 'CLASIFICADO', motivo = @motivo, nota = @nota, causa_id = ISNULL(@causa_id, causa_id),
        clasificado_por = 'USUARIO', clasificado_usuario_id = @actor_id, clasificado_en = @ahora
    WHERE cambio_num = @cambio_num;

    -- El paro enlazado queda CONFIRMADO con la causa que anoto el usuario; la causa que descarta la sedimentacion apaga la marca
    DECLARE @paro_confirmado BIT = 0, @marca_apagada BIT = 0;
    IF @causa_id IS NOT NULL
    BEGIN
        IF @paro IS NOT NULL
        BEGIN
            UPDATE bandeja.Paros SET estado = 'CONFIRMADO', causa_id = @causa_id, clasificado_por = @actor_id, clasificado_en = @ahora
            WHERE paro_id = @paro AND estado = 'PROPUESTO';
            SET @paro_confirmado = CASE WHEN @@ROWCOUNT > 0 THEN 1 ELSE 0 END;
        END
        IF @cod_causa <> 'SEDIMENTACION'
           AND EXISTS (SELECT 1 FROM sistema.Catalogos v WHERE v.catalogo_id = @adv AND v.codigo = 'POSIBLE_SEDIMENTACION')
        BEGIN
            UPDATE planta.Equipos SET revisar_antes_uso = 0, revisar_desde = NULL
            WHERE equipo_num = @equipo AND revisar_antes_uso = 1
              AND NOT EXISTS (SELECT 1 FROM bandeja.AvisosBandeja o
                              JOIN sistema.Catalogos cv ON cv.catalogo_id = o.advertencia_valor_id AND cv.codigo = 'POSIBLE_SEDIMENTACION'
                              WHERE o.equipo_num = @equipo AND o.cambio_num <> @cambio_num AND o.estado <> 'CERRADO');
            SET @marca_apagada = CASE WHEN @@ROWCOUNT > 0 THEN 1 ELSE 0 END;
        END
    END

    DECLARE @despues NVARCHAR(MAX) = (SELECT 'CLASIFICADO' AS estado, @motivo AS motivo, @nota AS nota, 'USUARIO' AS clasificado_por, @causa_id AS causa_id
                                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @motivo_audit NVARCHAR(300) = LEFT(@cero + N': ' + @motivo + ISNULL(N' (' + @cod_causa + N')', N'') + ISNULL(N' - ' + @nota, N''), 300);
    INSERT INTO seguridad.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, valor_anterior, valor_nuevo, detalle, motivo, ip_origen)
    VALUES (@actor_id, @username, 'CAMBIO_ESTADO_CLASIFICAR', 'CambiosEstado', @id_texto, 'EXITO', @contexto, @antes, @despues, @motivo_audit, @motivo_audit, @ip_origen);

    COMMIT TRANSACTION;

    SELECT @cambio_num AS cambio_num, @cero AS cero, 'CLASIFICADO' AS estado, @motivo AS motivo, @nota AS nota,
           'USUARIO' AS clasificado_por, @ahora AS clasificado_en,
           @causa_id AS causa_id, @cod_causa AS causa, @paro_confirmado AS paro_confirmado, @marca_apagada AS marca_revisar_apagada;
END
GO
