SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_sonda_editar.sql  (2c-5)
-- Edita el alias de una sonda (el ROM no cambia). Solo administrador (50403). @motivo obligatorio (50400).
-- Sonda inexistente: 50404. Sonda de baja: 50400. Alias igual al actual (NULL = vacio): cambio = 0 y no audita.
-- Audita SONDA_EDITAR con antes/despues (requiere V045: accion en AuditoriaAcciones).
-- Devuelve: rom, alias, estado, cambio (0/1).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_sonda_editar
    @actor_id  UNIQUEIDENTIFIER,
    @rom       VARCHAR(16),
    @alias     NVARCHAR(100) = NULL,
    @motivo    NVARCHAR(300),
    @ip_origen VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @rom    = UPPER(LTRIM(RTRIM(@rom)));
    SET @alias  = NULLIF(LTRIM(RTRIM(@alias)), N'');
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'SONDA_EDITAR', 'Sondas', @rom, @ip_origen,
                                         @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL
        THROW 50400, N'El motivo es obligatorio.', 1;

    BEGIN TRANSACTION;

    DECLARE @sonda_id UNIQUEIDENTIFIER, @estado VARCHAR(10), @alias_ant NVARCHAR(100);
    SELECT @sonda_id = sonda_id, @estado = estado, @alias_ant = alias
    FROM dbo.Sondas WITH (UPDLOCK, HOLDLOCK) WHERE rom = @rom;

    IF @sonda_id IS NULL
        THROW 50404, N'La sonda no esta registrada.', 1;
    IF @estado = 'baja'
        THROW 50400, N'La sonda esta de baja: no se puede editar.', 1;

    IF ISNULL(@alias, N'') = ISNULL(@alias_ant, N'')
    BEGIN
        COMMIT TRANSACTION;
        SELECT @rom AS rom, @alias_ant AS alias, @estado AS estado, CAST(0 AS BIT) AS cambio;
        RETURN;
    END

    DECLARE @antes NVARCHAR(MAX) = (SELECT @rom AS rom, @alias_ant AS alias, @estado AS estado FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);

    UPDATE dbo.Sondas SET alias = @alias WHERE sonda_id = @sonda_id;

    DECLARE @despues NVARCHAR(MAX) = (SELECT @rom AS rom, @alias AS alias, @estado AS estado FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'SONDA_EDITAR', 'Sondas', @rom,
                                  @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT @rom AS rom, @alias AS alias, @estado AS estado, CAST(1 AS BIT) AS cambio;
END
GO
