SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_nodo_retirar_caja.sql
-- Retira un nodo de su caja (cierra la asignacion abierta; el historial se
-- conserva) (V012). Solo administrador (50403). @motivo obligatorio (50400).
-- Nodo inexistente: 50404. Si el nodo no esta en ninguna caja: cambio = 0.
-- La caja NO se apaga sola: queda ACTIVA_SIN_NODO hasta que se apague.
-- Audita NODO_RETIRAR_CAJA con antes/despues.
-- Devuelve: mac, caja_anterior, hasta, cambio (0/1).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_nodo_retirar_caja
    @actor_id  UNIQUEIDENTIFIER,
    @mac       VARCHAR(17),
    @motivo    NVARCHAR(300),
    @ip_origen VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @mac    = UPPER(REPLACE(REPLACE(LTRIM(RTRIM(@mac)), ':', ''), '-', ''));
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'NODO_RETIRAR_CAJA', 'Nodos', @mac, @ip_origen,
                                         @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL
        THROW 50400, N'El motivo es obligatorio.', 1;

    DECLARE @nodo_id UNIQUEIDENTIFIER = (SELECT nodo_id FROM dbo.Nodos WHERE mac = @mac);
    IF @nodo_id IS NULL
        THROW 50404, N'El nodo no esta registrado.', 1;

    BEGIN TRANSACTION;

    DECLARE @asig UNIQUEIDENTIFIER, @caja_codigo VARCHAR(8), @desde DATETIME2(3);
    SELECT @asig = a.asignacion_id, @caja_codigo = c.codigo, @desde = a.desde
    FROM dbo.AsignacionNodoCaja a WITH (UPDLOCK, HOLDLOCK)
    JOIN dbo.CajasInversores c ON c.caja_id = a.caja_id
    WHERE a.nodo_id = @nodo_id AND a.hasta IS NULL;

    IF @asig IS NULL
    BEGIN
        COMMIT TRANSACTION;
        SELECT @mac AS mac, CAST(NULL AS VARCHAR(8)) AS caja_anterior, CAST(NULL AS DATETIME2(3)) AS hasta, CAST(0 AS BIT) AS cambio;
        RETURN;
    END

    DECLARE @ahora DATETIME2(3) = SYSUTCDATETIME();
    UPDATE dbo.AsignacionNodoCaja SET hasta = @ahora WHERE asignacion_id = @asig;
    UPDATE dbo.CajasInversores SET actualizada_en = @ahora WHERE codigo = @caja_codigo;

    DECLARE @antes NVARCHAR(MAX) = (SELECT @mac AS mac, @caja_codigo AS caja, @desde AS desde, CAST(NULL AS DATETIME2(3)) AS hasta FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @despues NVARCHAR(MAX) = (SELECT @mac AS mac, CAST(NULL AS VARCHAR(8)) AS caja, @ahora AS retirado_en FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'NODO_RETIRAR_CAJA', 'Nodos', @mac,
                                  @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT @mac AS mac, @caja_codigo AS caja_anterior, @ahora AS hasta, CAST(1 AS BIT) AS cambio;
END
GO
