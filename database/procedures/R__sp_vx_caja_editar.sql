SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_caja_editar.sql
-- Edita la ubicacion en planta y las observaciones de una caja (V012).
-- Solo administrador (50403). @motivo obligatorio (50400). Caja inexistente: 50404.
-- Los dos valores REEMPLAZAN a los actuales (NULL o vacio los borra); el
-- backend debe enviar ambos. Si nada cambia: cambio = 0 y no escribe Auditoria.
-- Audita CAJA_EDITAR con antes/despues.
-- Devuelve: caja, ubicacion, observaciones, cambio (0/1).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_caja_editar
    @actor_id      UNIQUEIDENTIFIER,
    @caja_codigo   VARCHAR(8),
    @ubicacion     NVARCHAR(200) = NULL,
    @observaciones NVARCHAR(500) = NULL,
    @motivo        NVARCHAR(300),
    @ip_origen     VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @caja_codigo   = UPPER(LTRIM(RTRIM(@caja_codigo)));
    SET @motivo        = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    SET @ubicacion     = NULLIF(LTRIM(RTRIM(@ubicacion)), N'');
    SET @observaciones = NULLIF(LTRIM(RTRIM(@observaciones)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'CAJA_EDITAR', 'CajasInversores', @caja_codigo, @ip_origen,
                                         @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL
        THROW 50400, N'El motivo es obligatorio.', 1;

    BEGIN TRANSACTION;

    DECLARE @caja_id UNIQUEIDENTIFIER, @ub_ant NVARCHAR(200), @ob_ant NVARCHAR(500);
    SELECT @caja_id = caja_id, @ub_ant = ubicacion, @ob_ant = observaciones
    FROM dbo.CajasInversores WITH (UPDLOCK, HOLDLOCK) WHERE codigo = @caja_codigo;
    IF @caja_id IS NULL
        THROW 50404, N'La caja no existe.', 1;

    IF ISNULL(@ub_ant, N'') = ISNULL(@ubicacion, N'') AND ISNULL(@ob_ant, N'') = ISNULL(@observaciones, N'')
    BEGIN
        COMMIT TRANSACTION;
        SELECT @caja_codigo AS caja, @ubicacion AS ubicacion, @observaciones AS observaciones, CAST(0 AS BIT) AS cambio;
        RETURN;
    END

    UPDATE dbo.CajasInversores
    SET ubicacion = @ubicacion, observaciones = @observaciones, actualizada_en = SYSUTCDATETIME()
    WHERE caja_id = @caja_id;

    DECLARE @antes NVARCHAR(MAX) = (SELECT @ub_ant AS ubicacion, @ob_ant AS observaciones FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @despues NVARCHAR(MAX) = (SELECT @ubicacion AS ubicacion, @observaciones AS observaciones FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'CAJA_EDITAR', 'CajasInversores', @caja_codigo,
                                  @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT @caja_codigo AS caja, @ubicacion AS ubicacion, @observaciones AS observaciones, CAST(1 AS BIT) AS cambio;
END
GO
