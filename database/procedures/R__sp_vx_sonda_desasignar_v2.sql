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
-- R__sp_vx_sonda_desasignar_v2.sql  (F07, esquema v2; version de R__sp_vx_sonda_desasignar.sql)
-- ESCRITA, SIN APLICAR. Cierra la asignacion abierta de una sonda en v2.AsignacionesEquipo. La sonda sigue activa. Solo ADMINISTRADOR (50403). @motivo obligatorio (50400).
-- Sonda inexistente: 50404. Sin asignacion abierta: cambio = 0. Audita SONDA_DESASIGNAR. Devuelve: rom, cambio, cero_anterior.
-- CAMBIOS: AsignacionSondaCero -> v2.AsignacionesEquipo (objeto sonda); Sondas -> v2.Sondas (sonda_id SMALLINT, huella_64). Misma firma.
-- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_sonda_desasignar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_sonda_desasignar_v2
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
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'SONDA_DESASIGNAR', 'Sondas', @rom, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @motivo IS NULL
        THROW 50400, N'El motivo es obligatorio.', 1;
    DECLARE @huella BIGINT = CASE WHEN LEN(@rom) = 16 AND @rom NOT LIKE '%[^0-9A-F]%' THEN TRY_CONVERT(BIGINT, TRY_CONVERT(VARBINARY(8), '0x' + @rom, 1)) END;
    IF @huella IS NULL
        THROW 50400, N'El identificador de la sonda debe tener 16 caracteres hexadecimales (0-9, A-F).', 1;
    DECLARE @sonda_id SMALLINT = (SELECT sonda_id FROM v2.Sondas WHERE huella_64 = @huella);
    IF @sonda_id IS NULL
        THROW 50404, N'La sonda no esta registrada.', 1;

    BEGIN TRANSACTION;
    DECLARE @ahora DATETIME2(3) = SYSUTCDATETIME();
    DECLARE @codigo VARCHAR(30), @desde DATETIME2(3);
    SELECT @codigo = e.codigo, @desde = a.desde
    FROM v2.AsignacionesEquipo a WITH (UPDLOCK, HOLDLOCK)
    JOIN v2.Equipos e ON e.equipo_num = a.equipo_num
    WHERE a.sonda_id = @sonda_id AND a.hasta IS NULL;
    IF @codigo IS NULL
    BEGIN
        COMMIT TRANSACTION;
        SELECT @rom AS rom, CAST(0 AS BIT) AS cambio, CAST(NULL AS VARCHAR(30)) AS cero_anterior;
        RETURN;
    END
    UPDATE v2.AsignacionesEquipo SET hasta = CASE WHEN desde < @ahora THEN @ahora ELSE DATEADD(MILLISECOND, 1, desde) END
    WHERE sonda_id = @sonda_id AND hasta IS NULL;
    DECLARE @antes   NVARCHAR(MAX) = (SELECT @rom AS rom, @codigo AS cero, @desde AS desde, CAST(NULL AS DATETIME2) AS hasta FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @despues NVARCHAR(MAX) = (SELECT @rom AS rom, @codigo AS cero, @desde AS desde, @ahora AS hasta FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'SONDA_DESASIGNAR', 'Sondas', @rom, @antes, @despues, @motivo, @ip_origen;
    COMMIT TRANSACTION;
    SELECT @rom AS rom, CAST(1 AS BIT) AS cambio, @codigo AS cero_anterior;
END
GO
