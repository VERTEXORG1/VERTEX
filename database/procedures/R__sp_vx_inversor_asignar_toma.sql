SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_inversor_asignar_toma.sql
-- Pone un inversor en una toma de una caja ACTIVA, con el CERO que mueve (V012).
-- Cierra la vigencia anterior y abre la nueva (misma hora UTC). Solo administrador (50403).
--   - @motivo obligatorio (50400). Inversor, caja, toma o CERO inexistente: 50404.
--   - Caja apagada: 50400 'CAJA_APAGADA'. Toma quitada (activa = 0): 50400.
--   - @cero_codigo NULL = toma sin CERO.
--   - Si el inversor esta vigente en OTRA toma y @confirmar_traslado = 0: 50409
--     'TRASLADO_REQUIERE_CONFIRMACION'.
--   - Si el CERO esta vigente en otro inversor/toma y @confirmar_traslado = 0: 50409
--     'CERO_EN_OTRA_TOMA'. Confirmado, a esa otra toma se le deja el inversor sin CERO.
--   - Si la toma tenia otro inversor, se retira (reemplazo).
--   - Si el inversor ya esta en esa toma con el mismo CERO: cambio = 0.
--   - Marca la toma como conectada (TomaPresencia).
-- Audita INVERSOR_ASIGNAR_TOMA con antes/despues.
-- Devuelve: serie, caja, toma, cero, desde, cambio (0/1), trasladado (0/1), inversor_reemplazado.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_inversor_asignar_toma
    @actor_id           UNIQUEIDENTIFIER,
    @serie              VARCHAR(50),
    @caja_codigo        VARCHAR(8),
    @toma_numero        TINYINT,
    @cero_codigo        VARCHAR(30) = NULL,
    @motivo             NVARCHAR(300),
    @confirmar_traslado BIT = 0,
    @ip_origen          VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @serie       = UPPER(LTRIM(RTRIM(@serie)));
    SET @caja_codigo = UPPER(LTRIM(RTRIM(@caja_codigo)));
    SET @cero_codigo = NULLIF(LTRIM(RTRIM(@cero_codigo)), '');
    SET @motivo      = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'INVERSOR_ASIGNAR_TOMA', 'Inversores', @serie, @ip_origen,
                                         @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL
        THROW 50400, N'El motivo es obligatorio.', 1;

    DECLARE @inversor_id UNIQUEIDENTIFIER, @caja_id UNIQUEIDENTIFIER, @caja_activa BIT,
            @toma_id UNIQUEIDENTIFIER, @toma_activa BIT, @equipo_id UNIQUEIDENTIFIER = NULL;
    SELECT @inversor_id = inversor_id FROM dbo.Inversores WHERE serie = @serie;
    IF @inversor_id IS NULL
        THROW 50404, N'El inversor no esta registrado.', 1;
    SELECT @caja_id = caja_id, @caja_activa = activa FROM dbo.CajasInversores WHERE codigo = @caja_codigo;
    IF @caja_id IS NULL
        THROW 50404, N'La caja no existe.', 1;
    IF @caja_activa = 0
    BEGIN
        DECLARE @m1 NVARCHAR(300) = N'CAJA_APAGADA: la caja ' + @caja_codigo + N' esta apagada. Enciendala antes de asignarle inversores.';
        THROW 50400, @m1, 1;
    END
    SELECT @toma_id = toma_id, @toma_activa = activa FROM dbo.Tomas WHERE caja_id = @caja_id AND numero = @toma_numero;
    IF @toma_id IS NULL
        THROW 50404, N'La toma no existe.', 1;
    IF @toma_activa = 0
        THROW 50400, N'La toma esta quitada. Agreguela de nuevo antes de asignarle un inversor.', 1;
    IF @cero_codigo IS NOT NULL
    BEGIN
        SELECT @equipo_id = equipo_id FROM dbo.EquiposCero WHERE codigo = @cero_codigo;
        IF @equipo_id IS NULL
            THROW 50404, N'El CERO no existe.', 1;
    END

    BEGIN TRANSACTION;

    DECLARE @ahora DATETIME2(3) = SYSUTCDATETIME();

    -- Estado actual
    DECLARE @inv_toma UNIQUEIDENTIFIER, @inv_equipo UNIQUEIDENTIFIER, @inv_desde DATETIME2(3), @inv_caja VARCHAR(8), @inv_num TINYINT;
    SELECT @inv_toma = h.toma_id, @inv_equipo = h.equipo_id, @inv_desde = h.desde, @inv_caja = c.codigo, @inv_num = t.numero
    FROM dbo.TomaInversorHistorial h WITH (UPDLOCK, HOLDLOCK)
    JOIN dbo.Tomas t ON t.toma_id = h.toma_id
    JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
    WHERE h.inversor_id = @inversor_id AND h.hasta IS NULL;

    IF @inv_toma = @toma_id AND ISNULL(@inv_equipo, '00000000-0000-0000-0000-000000000000') = ISNULL(@equipo_id, '00000000-0000-0000-0000-000000000000')
    BEGIN
        COMMIT TRANSACTION;
        SELECT @serie AS serie, @caja_codigo AS caja, @toma_numero AS toma, @cero_codigo AS cero, @inv_desde AS desde,
               CAST(0 AS BIT) AS cambio, CAST(0 AS BIT) AS trasladado, CAST(NULL AS VARCHAR(50)) AS inversor_reemplazado;
        RETURN;
    END

    IF @inv_toma IS NOT NULL AND @inv_toma <> @toma_id AND @confirmar_traslado = 0
    BEGIN
        DECLARE @m2 NVARCHAR(400) = N'TRASLADO_REQUIERE_CONFIRMACION: el inversor ' + @serie + N' esta en la toma '
            + CAST(@inv_num AS NVARCHAR(2)) + N' de ' + @inv_caja + N'. Confirme el traslado a la toma '
            + CAST(@toma_numero AS NVARCHAR(2)) + N' de ' + @caja_codigo + N'.';
        THROW 50409, @m2, 1;
    END

    -- CERO ya en uso en otra fila vigente (de otro inversor, o del mismo en otra toma, que se cierra mas abajo)
    DECLARE @cero_hist UNIQUEIDENTIFIER, @cero_inv UNIQUEIDENTIFIER, @cero_toma UNIQUEIDENTIFIER, @cero_serie VARCHAR(50), @cero_caja VARCHAR(8), @cero_num TINYINT;
    IF @equipo_id IS NOT NULL
    BEGIN
        SELECT @cero_hist = h.historial_id, @cero_inv = h.inversor_id, @cero_toma = h.toma_id,
               @cero_serie = i.serie, @cero_caja = c.codigo, @cero_num = t.numero
        FROM dbo.TomaInversorHistorial h WITH (UPDLOCK, HOLDLOCK)
        JOIN dbo.Inversores i ON i.inversor_id = h.inversor_id
        JOIN dbo.Tomas t ON t.toma_id = h.toma_id
        JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
        WHERE h.equipo_id = @equipo_id AND h.hasta IS NULL;

        IF @cero_hist IS NOT NULL AND @cero_inv <> @inversor_id AND @confirmar_traslado = 0
        BEGIN
            DECLARE @m3 NVARCHAR(400) = N'CERO_EN_OTRA_TOMA: ' + @cero_codigo + N' ya lo mueve el inversor ' + @cero_serie
                + N' (toma ' + CAST(@cero_num AS NVARCHAR(2)) + N' de ' + @cero_caja + N'). Confirme el cambio.';
            THROW 50409, @m3, 1;
        END
    END

    -- Inversor que habia en la toma destino
    DECLARE @otro_serie VARCHAR(50);
    SELECT @otro_serie = i.serie
    FROM dbo.TomaInversorHistorial h WITH (UPDLOCK, HOLDLOCK)
    JOIN dbo.Inversores i ON i.inversor_id = h.inversor_id
    WHERE h.toma_id = @toma_id AND h.hasta IS NULL AND h.inversor_id <> @inversor_id;

    -- El inversor de otra toma que usaba el CERO se queda sin CERO (fila nueva, misma toma)
    IF @cero_hist IS NOT NULL AND @cero_inv <> @inversor_id
    BEGIN
        UPDATE dbo.TomaInversorHistorial SET hasta = @ahora WHERE historial_id = @cero_hist;
        IF @cero_toma <> @toma_id
            INSERT INTO dbo.TomaInversorHistorial (toma_id, inversor_id, equipo_id, desde, motivo, usuario_id)
            VALUES (@cero_toma, @cero_inv, NULL, @ahora, N'CERO reasignado: ' + @motivo, @actor_id);
    END

    -- Cierra: la vigencia del inversor, la de la toma destino y (si quedara) la del CERO
    UPDATE dbo.TomaInversorHistorial SET hasta = @ahora
    WHERE hasta IS NULL AND (inversor_id = @inversor_id OR toma_id = @toma_id);

    INSERT INTO dbo.TomaInversorHistorial (toma_id, inversor_id, equipo_id, desde, motivo, usuario_id)
    VALUES (@toma_id, @inversor_id, @equipo_id, @ahora, @motivo, @actor_id);

    UPDATE dbo.TomaPresencia SET conectada = 1, actualizada_en = @ahora, origen = 'CONSOLA' WHERE toma_id = @toma_id;
    UPDATE dbo.CajasInversores SET actualizada_en = @ahora WHERE caja_id = @caja_id;

    DECLARE @inv_equipo_cod VARCHAR(30) = (SELECT codigo FROM dbo.EquiposCero WHERE equipo_id = @inv_equipo);
    DECLARE @antes NVARCHAR(MAX) = (SELECT @inv_caja AS caja_del_inversor, @inv_num AS toma_del_inversor, @inv_equipo_cod AS cero_del_inversor,
                                           @otro_serie AS inversor_de_la_toma_destino, @cero_serie AS inversor_que_tenia_el_cero
                                    FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @despues NVARCHAR(MAX) = (SELECT @serie AS serie, @caja_codigo AS caja, @toma_numero AS toma, @cero_codigo AS cero, @ahora AS desde
                                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'INVERSOR_ASIGNAR_TOMA', 'Inversores', @serie,
                                  @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT @serie AS serie, @caja_codigo AS caja, @toma_numero AS toma, @cero_codigo AS cero, @ahora AS desde,
           CAST(1 AS BIT) AS cambio,
           CAST(CASE WHEN @inv_toma IS NOT NULL AND @inv_toma <> @toma_id THEN 1 ELSE 0 END AS BIT) AS trasladado,
           @otro_serie AS inversor_reemplazado;
END
GO
