SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_cambio_estado_clasificar.sql
-- El administrador elige el motivo de un "Cambio de estado" (V013).
-- Solo administrador (50403). Aviso inexistente: 50404. Motivo fuera de la
-- lista o aviso cerrado: 50400. Se puede reclasificar mientras siga abierto.
-- Motivos: RETIRADO, SONDA_DANADA, MANTENIMIENTO, APAGADO, OTRO (nota opcional).
-- Queda clasificado_por = USUARIO; lo cierra el SISTEMA cuando el CERO vuelve a enviar.
-- Audita CAMBIO_ESTADO_CLASIFICAR con antes/despues.
-- Devuelve: cambio_id, cero, estado, motivo, nota, clasificado_por, clasificado_en y, al final, causa_id, causa,
--   paro_confirmado (el paro enlazado queda CONFIRMADO con esa causa) y marca_revisar_apagada.
-- [S2] (V023) Parametro opcional @causa_id (CausasParo activa), que enlaza el aviso con el catalogo unico de causas:
--      * @motivo sigue siendo obligatorio por compatibilidad; si llega @causa_id y @motivo viene NULL, el motivo viejo se
--        deduce (STANDBY_PRODUCCION -> APAGADO, ORDEN_MANTENIMIENTO -> MANTENIMIENTO, otras -> OTRO).
--      * Una ADVERTENCIA (POSIBLE_SEDIMENTACION, PICO_VOLTAJE...) no es una causa: se clasifica con la causa que anota el
--        usuario. Si el aviso tiene un paro enlazado (paro_id), ese paro pasa a CONFIRMADO con la causa elegida. Si era
--        POSIBLE_SEDIMENTACION y la causa NO es SEDIMENTACION, se apaga la marca Equipos.revisar_antes_uso.
--      Tambien @instante (default ahora), para la clasificacion retroactiva del minado.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_cambio_estado_clasificar
    @actor_id  UNIQUEIDENTIFIER,
    @cambio_id UNIQUEIDENTIFIER,
    @motivo    VARCHAR(15) = NULL,
    @nota      NVARCHAR(500) = NULL,
    @ip_origen VARCHAR(45) = NULL,
    @causa_id  SMALLINT = NULL,
    @instante  DATETIME2(3) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @motivo = UPPER(NULLIF(LTRIM(RTRIM(@motivo)), ''));
    SET @nota   = NULLIF(LTRIM(RTRIM(@nota)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = CAST(@cambio_id AS NVARCHAR(100));
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'CAMBIO_ESTADO_CLASIFICAR', 'CambiosEstado', @id_texto, @ip_origen,
                                         @username OUTPUT, @contexto OUTPUT;

    DECLARE @cod_causa VARCHAR(30);
    IF @causa_id IS NOT NULL
    BEGIN
        SELECT @cod_causa = codigo FROM dbo.CausasParo WHERE causa_id = @causa_id AND activo = 1;
        IF @cod_causa IS NULL
            THROW 50400, N'La causa no existe o esta apagada.', 1;
        IF @motivo IS NULL
            SET @motivo = CASE @cod_causa WHEN 'STANDBY_PRODUCCION' THEN 'APAGADO' WHEN 'ORDEN_MANTENIMIENTO' THEN 'MANTENIMIENTO' ELSE 'OTRO' END;
    END
    IF @motivo IS NULL OR @motivo NOT IN ('RETIRADO', 'SONDA_DANADA', 'MANTENIMIENTO', 'APAGADO', 'OTRO')
        THROW 50400, N'Elija un motivo: retirado, sonda danada, mantenimiento, apagado u otro.', 1;

    BEGIN TRANSACTION;

    DECLARE @estado VARCHAR(12), @antes NVARCHAR(MAX), @cero VARCHAR(30), @paro BIGINT, @adv SMALLINT, @equipo UNIQUEIDENTIFIER;
    SELECT @estado = c.estado, @cero = e.codigo, @paro = c.paro_id, @adv = c.advertencia_valor_id, @equipo = c.equipo_id,
           @antes = (SELECT c.estado, c.motivo, c.nota, c.clasificado_por, c.causa_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES)
    FROM dbo.CambiosEstado c WITH (UPDLOCK, HOLDLOCK)
    JOIN dbo.Equipos e ON e.equipo_id = c.equipo_id
    WHERE c.cambio_id = @cambio_id;

    IF @estado IS NULL
        THROW 50404, N'El aviso no existe.', 1;
    IF @estado = 'CERRADO'
        THROW 50400, N'El aviso ya esta cerrado.', 1;

    DECLARE @ahora DATETIME2(3) = ISNULL(@instante, SYSUTCDATETIME());
    UPDATE dbo.CambiosEstado
    SET estado = 'CLASIFICADO', motivo = @motivo, nota = @nota, causa_id = ISNULL(@causa_id, causa_id),
        clasificado_por = 'USUARIO', clasificado_usuario_id = @actor_id, clasificado_en = @ahora
    WHERE cambio_id = @cambio_id;

    -- El paro enlazado queda CONFIRMADO con la causa que anoto el usuario; la causa que descarta la sedimentacion apaga la marca
    DECLARE @paro_confirmado BIT = 0, @marca_apagada BIT = 0;
    IF @causa_id IS NOT NULL
    BEGIN
        IF @paro IS NOT NULL
        BEGIN
            UPDATE dbo.Paros SET estado = 'CONFIRMADO', causa_id = @causa_id, clasificado_por = @actor_id, clasificado_en = @ahora
            WHERE paro_id = @paro AND estado = 'PROPUESTO';
            SET @paro_confirmado = CASE WHEN @@ROWCOUNT > 0 THEN 1 ELSE 0 END;
        END
        IF @cod_causa <> 'SEDIMENTACION'
           AND EXISTS (SELECT 1 FROM dbo.CatalogosValores v WHERE v.valor_id = @adv AND v.codigo = 'POSIBLE_SEDIMENTACION')
        BEGIN
            UPDATE dbo.Equipos SET revisar_antes_uso = 0, revisar_cambio_id = NULL, revisar_desde = NULL
            WHERE equipo_id = @equipo AND revisar_antes_uso = 1 AND revisar_cambio_id = @cambio_id;
            SET @marca_apagada = CASE WHEN @@ROWCOUNT > 0 THEN 1 ELSE 0 END;
        END
    END

    DECLARE @despues NVARCHAR(MAX) = (SELECT 'CLASIFICADO' AS estado, @motivo AS motivo, @nota AS nota, 'USUARIO' AS clasificado_por, @causa_id AS causa_id
                                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @motivo_audit NVARCHAR(300) = LEFT(@cero + N': ' + @motivo + ISNULL(N' (' + @cod_causa + N')', N'') + ISNULL(N' - ' + @nota, N''), 300);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'CAMBIO_ESTADO_CLASIFICAR', 'CambiosEstado', @id_texto,
                                  @antes, @despues, @motivo_audit, @ip_origen;

    COMMIT TRANSACTION;

    SELECT @cambio_id AS cambio_id, @cero AS cero, 'CLASIFICADO' AS estado, @motivo AS motivo, @nota AS nota,
           'USUARIO' AS clasificado_por, @ahora AS clasificado_en,
           @causa_id AS causa_id, @cod_causa AS causa, @paro_confirmado AS paro_confirmado, @marca_apagada AS marca_revisar_apagada;
END
GO
