SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__red.dar_de_baja_sonda.sql  (F07, esquema v2; version de R__sp_vx_sonda_baja.sql)
-- ESCRITA, SIN APLICAR. Da de baja una sonda: estado 'baja' (baja_en, baja_motivo, baja_por) y cierra su asignacion abierta en planta.AsignacionesEquipo. La fila nunca se borra.
-- Solo ADMINISTRADOR (50403). @motivo obligatorio (50400). Sonda inexistente: 50404. Ya de baja: cambio = 0. Audita SONDA_BAJA. Devuelve: rom, cambio, cero_anterior.
-- CAMBIOS: AsignacionSondaCero -> planta.AsignacionesEquipo (objeto sonda); Sondas -> red.Sondas (sonda_id SMALLINT, huella_64). Misma firma. La asignacion se cierra en el instante actual
--   (o 1 ms despues de su inicio si empezara en el futuro, por CHECK hasta > desde).
-- Requiere R__seguridad.verificar_actor.sql. REVERSA: DROP PROCEDURE red.dar_de_baja_sonda;
-- ============================================================
CREATE OR ALTER PROCEDURE red.dar_de_baja_sonda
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
    EXEC seguridad.verificar_actor @actor_id, 'ADMINISTRADOR', 'SONDA_BAJA', 'Sondas', @rom, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @motivo IS NULL
        THROW 50400, N'El motivo es obligatorio.', 1;
    DECLARE @huella BIGINT = CASE WHEN LEN(@rom) = 16 AND @rom NOT LIKE '%[^0-9A-F]%' THEN TRY_CONVERT(BIGINT, TRY_CONVERT(VARBINARY(8), '0x' + @rom, 1)) END;
    IF @huella IS NULL
        THROW 50400, N'El identificador de la sonda debe tener 16 caracteres hexadecimales (0-9, A-F).', 1;
    DECLARE @sonda_id SMALLINT, @estado VARCHAR(10);
    SELECT @sonda_id = sonda_id, @estado = estado FROM red.Sondas WHERE huella_64 = @huella;
    IF @sonda_id IS NULL
        THROW 50404, N'La sonda no esta registrada.', 1;
    IF @estado = 'baja'
    BEGIN
        SELECT @rom AS rom, CAST(0 AS BIT) AS cambio, CAST(NULL AS VARCHAR(30)) AS cero_anterior;
        RETURN;
    END

    BEGIN TRANSACTION;
    DECLARE @ahora DATETIME2(3) = SYSUTCDATETIME();
    DECLARE @codigo VARCHAR(30);
    SELECT @codigo = e.codigo
    FROM planta.AsignacionesEquipo a WITH (UPDLOCK, HOLDLOCK)
    JOIN planta.Equipos e ON e.equipo_num = a.equipo_num
    WHERE a.sonda_id = @sonda_id AND a.hasta IS NULL;
    UPDATE planta.AsignacionesEquipo SET hasta = CASE WHEN desde < @ahora THEN @ahora ELSE DATEADD(MILLISECOND, 1, desde) END
    WHERE sonda_id = @sonda_id AND hasta IS NULL;
    UPDATE red.Sondas SET estado = 'baja', baja_en = @ahora, baja_motivo = @motivo, baja_por = @actor_id WHERE sonda_id = @sonda_id;
    DECLARE @antes   NVARCHAR(MAX) = (SELECT @rom AS rom, 'activa' AS estado, @codigo AS cero FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @despues NVARCHAR(MAX) = (SELECT @rom AS rom, 'baja' AS estado, CAST(NULL AS VARCHAR(30)) AS cero FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC seguridad.auditar @actor_id, @username, @contexto, 'SONDA_BAJA', 'Sondas', @rom, @antes, @despues, @motivo, @ip_origen;
    COMMIT TRANSACTION;
    SELECT @rom AS rom, CAST(1 AS BIT) AS cambio, @codigo AS cero_anterior;
END
GO
