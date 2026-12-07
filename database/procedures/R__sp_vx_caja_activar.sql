SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_caja_activar.sql
-- Enciende una caja de inversores (V012). Solo administrador (50403).
--   - @motivo es obligatorio (50400). Caja inexistente: 50404.
--   - Si la caja ya esta activa no hace nada (cambio = 0).
-- Audita CAJA_ACTIVAR con antes/despues.
-- Devuelve: caja, activa, cambio (0/1), activada_en.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_caja_activar
    @actor_id    UNIQUEIDENTIFIER,
    @caja_codigo VARCHAR(8),
    @motivo      NVARCHAR(300),
    @ip_origen   VARCHAR(45) = NULL,
    @desde       DATETIME2(3) = NULL   -- [S3] inicio real (NULL = ahora UTC); no futuro
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @caja_codigo = UPPER(LTRIM(RTRIM(@caja_codigo)));
    SET @motivo      = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'CAJA_ACTIVAR', 'CajasInversores', @caja_codigo, @ip_origen,
                                         @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL
        THROW 50400, N'El motivo es obligatorio.', 1;

    BEGIN TRANSACTION;

    DECLARE @caja_id UNIQUEIDENTIFIER, @activa BIT, @activada DATETIME2(3);
    SELECT @caja_id = caja_id, @activa = activa, @activada = activada_en
    FROM dbo.CajasInversores WITH (UPDLOCK, HOLDLOCK) WHERE codigo = @caja_codigo;
    IF @caja_id IS NULL
        THROW 50404, N'La caja no existe.', 1;

    IF @activa = 1
    BEGIN
        COMMIT TRANSACTION;
        SELECT @caja_codigo AS caja, CAST(1 AS BIT) AS activa, CAST(0 AS BIT) AS cambio, @activada AS activada_en;
        RETURN;
    END

    DECLARE @ahora DATETIME2(3) = ISNULL(@desde, SYSUTCDATETIME());   -- [S3] @desde opcional
    IF @desde > SYSUTCDATETIME() THROW 50400, N'@desde no puede ser futuro.', 1;
    UPDATE dbo.CajasInversores SET activa = 1, activada_en = @ahora, actualizada_en = @ahora WHERE caja_id = @caja_id;

    DECLARE @antes NVARCHAR(MAX) = (SELECT @caja_codigo AS caja, CAST(0 AS BIT) AS activa FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @despues NVARCHAR(MAX) = (SELECT @caja_codigo AS caja, CAST(1 AS BIT) AS activa, @ahora AS activada_en FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'CAJA_ACTIVAR', 'CajasInversores', @caja_codigo,
                                  @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT @caja_codigo AS caja, CAST(1 AS BIT) AS activa, CAST(1 AS BIT) AS cambio, @ahora AS activada_en;
END
GO
