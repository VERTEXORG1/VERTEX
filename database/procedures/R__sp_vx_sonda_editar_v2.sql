SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'Solo se aplica en VERTEX_V2.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- ============================================================
-- R__sp_vx_sonda_editar_v2.sql  (F07, esquema v2; version de R__sp_vx_sonda_editar.sql)
-- ESCRITA, SIN APLICAR. Edita el alias de una sonda (el ROM no cambia). Solo ADMINISTRADOR (50403). @motivo obligatorio (50400). Sonda inexistente: 50404. De baja: 50400.
-- Alias igual al actual (NULL = vacio): cambio = 0 y no audita. Audita SONDA_EDITAR. Devuelve: rom, alias, estado, cambio.
-- CAMBIOS: Sondas.sonda_id/rom -> v2.Sondas (sonda_id SMALLINT, huella_64 = rom en hex); misma firma. Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_sonda_editar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_sonda_editar_v2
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
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'SONDA_EDITAR', 'Sondas', @rom, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @motivo IS NULL
        THROW 50400, N'El motivo es obligatorio.', 1;
    DECLARE @huella BIGINT = CASE WHEN LEN(@rom) = 16 AND @rom NOT LIKE '%[^0-9A-F]%' THEN TRY_CONVERT(BIGINT, TRY_CONVERT(VARBINARY(8), '0x' + @rom, 1)) END;
    IF @huella IS NULL
        THROW 50400, N'El identificador de la sonda debe tener 16 caracteres hexadecimales (0-9, A-F).', 1;

    BEGIN TRANSACTION;
    DECLARE @sonda_id SMALLINT, @estado VARCHAR(10), @alias_ant NVARCHAR(200);
    SELECT @sonda_id = sonda_id, @estado = estado, @alias_ant = alias FROM v2.Sondas WITH (UPDLOCK, HOLDLOCK) WHERE huella_64 = @huella;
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
    UPDATE v2.Sondas SET alias = @alias WHERE sonda_id = @sonda_id;
    DECLARE @despues NVARCHAR(MAX) = (SELECT @rom AS rom, @alias AS alias, @estado AS estado FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'SONDA_EDITAR', 'Sondas', @rom, @antes, @despues, @motivo, @ip_origen;
    COMMIT TRANSACTION;
    SELECT @rom AS rom, @alias AS alias, @estado AS estado, CAST(1 AS BIT) AS cambio;
END
GO
