SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_caja_desactivar.sql
-- Apaga una caja de inversores (V012). Solo administrador (50403).
--   - @motivo es obligatorio (50400). Caja inexistente: 50404.
--   - Con un nodo asignado NO se puede apagar: falla con 50409 y el mensaje
--     empieza por 'CAJA_CON_NODO' (primero se retira el nodo).
--   - Si la caja ya esta apagada no hace nada (cambio = 0).
-- El historial no se borra. Audita CAJA_DESACTIVAR con antes/despues.
-- Devuelve: caja, activa, cambio (0/1).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_caja_desactivar
    @actor_id    UNIQUEIDENTIFIER,
    @caja_codigo VARCHAR(8),
    @motivo      NVARCHAR(300),
    @ip_origen   VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @caja_codigo = UPPER(LTRIM(RTRIM(@caja_codigo)));
    SET @motivo      = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'CAJA_DESACTIVAR', 'CajasInversores', @caja_codigo, @ip_origen,
                                         @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL
        THROW 50400, N'El motivo es obligatorio.', 1;

    BEGIN TRANSACTION;

    DECLARE @caja_id UNIQUEIDENTIFIER, @activa BIT;
    SELECT @caja_id = caja_id, @activa = activa
    FROM dbo.CajasInversores WITH (UPDLOCK, HOLDLOCK) WHERE codigo = @caja_codigo;
    IF @caja_id IS NULL
        THROW 50404, N'La caja no existe.', 1;

    IF @activa = 0
    BEGIN
        COMMIT TRANSACTION;
        SELECT @caja_codigo AS caja, CAST(0 AS BIT) AS activa, CAST(0 AS BIT) AS cambio;
        RETURN;
    END

    DECLARE @mac VARCHAR(12);
    SELECT @mac = n.mac
    FROM dbo.AsignacionNodoCaja a WITH (UPDLOCK, HOLDLOCK)
    JOIN dbo.Nodos n ON n.nodo_id = a.nodo_id
    WHERE a.caja_id = @caja_id AND a.hasta IS NULL;
    IF @mac IS NOT NULL
    BEGIN
        DECLARE @msg NVARCHAR(400) = N'CAJA_CON_NODO: la caja ' + @caja_codigo + N' tiene el nodo ' + @mac
            + N' asignado. Retire el nodo antes de apagarla.';
        THROW 50409, @msg, 1;
    END

    DECLARE @ahora DATETIME2(3) = SYSUTCDATETIME();
    UPDATE dbo.CajasInversores SET activa = 0, actualizada_en = @ahora WHERE caja_id = @caja_id;

    DECLARE @antes NVARCHAR(MAX) = (SELECT @caja_codigo AS caja, CAST(1 AS BIT) AS activa FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @despues NVARCHAR(MAX) = (SELECT @caja_codigo AS caja, CAST(0 AS BIT) AS activa FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'CAJA_DESACTIVAR', 'CajasInversores', @caja_codigo,
                                  @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT @caja_codigo AS caja, CAST(0 AS BIT) AS activa, CAST(1 AS BIT) AS cambio;
END
GO
