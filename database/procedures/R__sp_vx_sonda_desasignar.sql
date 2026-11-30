SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_sonda_desasignar.sql
-- Cierra la asignacion abierta de una sonda (V011). La sonda sigue activa.
-- @motivo obligatorio (50400). Sonda inexistente: 50404. Si no tiene
-- asignacion abierta no hace nada (cambio = 0).
-- Audita SONDA_DESASIGNAR. Devuelve: rom, cambio (0/1), cero_anterior.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_sonda_desasignar
    @actor_id  UNIQUEIDENTIFIER,
    @rom       VARCHAR(16),
    @motivo    NVARCHAR(300),
    @ip_origen VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @rom    = UPPER(LTRIM(RTRIM(@rom)));
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'SONDA_DESASIGNAR', 'Sondas', @rom, @ip_origen,
                                         @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL
        THROW 50400, N'El motivo es obligatorio.', 1;

    DECLARE @sonda_id UNIQUEIDENTIFIER;
    SELECT @sonda_id = sonda_id FROM dbo.Sondas WHERE rom = @rom;
    IF @sonda_id IS NULL
        THROW 50404, N'La sonda no esta registrada.', 1;

    BEGIN TRANSACTION;

    DECLARE @ahora DATETIME2(3) = SYSUTCDATETIME();
    DECLARE @codigo VARCHAR(30), @desde DATETIME2(3);

    SELECT @codigo = e.codigo, @desde = a.desde
    FROM dbo.AsignacionSondaCero a WITH (UPDLOCK, HOLDLOCK)
    JOIN dbo.EquiposCero e ON e.equipo_id = a.equipo_id
    WHERE a.sonda_id = @sonda_id AND a.hasta IS NULL;

    IF @codigo IS NULL
    BEGIN
        COMMIT TRANSACTION;
        SELECT @rom AS rom, CAST(0 AS BIT) AS cambio, CAST(NULL AS VARCHAR(30)) AS cero_anterior;
        RETURN;
    END

    UPDATE dbo.AsignacionSondaCero SET hasta = @ahora WHERE sonda_id = @sonda_id AND hasta IS NULL;

    INSERT INTO dbo.Auditoria
        (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, valor_anterior, valor_nuevo, detalle, ip_origen)
    VALUES
        (@actor_id, @username, 'SONDA_DESASIGNAR', 'Sondas', @rom, 'EXITO', @contexto,
         (SELECT @rom AS rom, @codigo AS cero, @desde AS desde, CAST(NULL AS DATETIME2) AS hasta FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES),
         (SELECT @rom AS rom, @codigo AS cero, @desde AS desde, @ahora AS hasta FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES),
         @motivo, @ip_origen);

    COMMIT TRANSACTION;

    SELECT @rom AS rom, CAST(1 AS BIT) AS cambio, @codigo AS cero_anterior;
END
GO
