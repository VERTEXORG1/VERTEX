SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_sonda_asignar.sql
-- Asigna una sonda a un CERO (V011): cierra la asignacion anterior de la
-- sonda y abre la nueva (misma hora UTC, sin traslape).
--   - @motivo es obligatorio (50400).
--   - Si la sonda esta abierta en OTRO CERO y @confirmar_traslado = 0 falla con
--     50409 y el mensaje empieza por 'TRASLADO_REQUIERE_CONFIRMACION'
--     (el backend responde 409 y pide confirmar).
--   - Si el CERO destino ya tiene otra sonda, esa se cierra (reemplazo).
--   - Si la sonda ya esta abierta en ese CERO no hace nada (cambio = 0).
--   - Sonda dada de baja: 50400. Sonda o CERO inexistente: 50404.
-- Audita SONDA_ASIGNAR con antes/despues.
-- Devuelve: rom, cero, desde, cambio (0/1), trasladada (0/1), cero_anterior, sonda_reemplazada.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_sonda_asignar
    @actor_id            UNIQUEIDENTIFIER,
    @rom                 VARCHAR(16),
    @equipo_codigo       VARCHAR(30),
    @motivo              NVARCHAR(300),
    @confirmar_traslado  BIT = 0,
    @ip_origen           VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @rom    = UPPER(LTRIM(RTRIM(@rom)));
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'SONDA_ASIGNAR', 'Sondas', @rom, @ip_origen,
                                         @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL
        THROW 50400, N'El motivo es obligatorio.', 1;

    DECLARE @sonda_id UNIQUEIDENTIFIER, @estado VARCHAR(10), @equipo_id UNIQUEIDENTIFIER;
    SELECT @sonda_id = sonda_id, @estado = estado FROM dbo.Sondas WHERE rom = @rom;
    IF @sonda_id IS NULL
        THROW 50404, N'La sonda no esta registrada.', 1;
    IF @estado = 'baja'
        THROW 50400, N'La sonda esta dada de baja y no se puede asignar.', 1;

    SELECT @equipo_id = equipo_id FROM dbo.EquiposCero WHERE codigo = @equipo_codigo;
    IF @equipo_id IS NULL
        THROW 50404, N'El CERO no existe.', 1;

    BEGIN TRANSACTION;

    DECLARE @ahora DATETIME2(3) = SYSUTCDATETIME();
    DECLARE @ant_equipo UNIQUEIDENTIFIER, @ant_codigo VARCHAR(30), @ant_desde DATETIME2(3);
    DECLARE @otra_rom VARCHAR(16);

    SELECT @ant_equipo = a.equipo_id, @ant_codigo = e.codigo, @ant_desde = a.desde
    FROM dbo.AsignacionSondaCero a WITH (UPDLOCK, HOLDLOCK)
    JOIN dbo.EquiposCero e ON e.equipo_id = a.equipo_id
    WHERE a.sonda_id = @sonda_id AND a.hasta IS NULL;

    IF @ant_equipo = @equipo_id
    BEGIN
        -- Idempotente: ya esta asignada a ese CERO
        COMMIT TRANSACTION;
        SELECT @rom AS rom, @equipo_codigo AS cero, @ant_desde AS desde,
               CAST(0 AS BIT) AS cambio, CAST(0 AS BIT) AS trasladada,
               CAST(NULL AS VARCHAR(30)) AS cero_anterior, CAST(NULL AS VARCHAR(16)) AS sonda_reemplazada;
        RETURN;
    END

    IF @ant_equipo IS NOT NULL AND @confirmar_traslado = 0
    BEGIN
        DECLARE @msg NVARCHAR(400) = N'TRASLADO_REQUIERE_CONFIRMACION: la sonda ' + @rom
            + N' esta asignada a ' + @ant_codigo + N'. Confirme el traslado a ' + @equipo_codigo + N'.';
        THROW 50409, @msg, 1;
    END

    SELECT @otra_rom = s.rom
    FROM dbo.AsignacionSondaCero a WITH (UPDLOCK, HOLDLOCK)
    JOIN dbo.Sondas s ON s.sonda_id = a.sonda_id
    WHERE a.equipo_id = @equipo_id AND a.hasta IS NULL;

    UPDATE dbo.AsignacionSondaCero SET hasta = @ahora
    WHERE hasta IS NULL AND (sonda_id = @sonda_id OR equipo_id = @equipo_id);

    INSERT INTO dbo.AsignacionSondaCero (sonda_id, equipo_id, desde, motivo, usuario_id)
    VALUES (@sonda_id, @equipo_id, @ahora, @motivo, @actor_id);

    INSERT INTO dbo.Auditoria
        (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, valor_anterior, valor_nuevo, detalle, ip_origen)
    VALUES
        (@actor_id, @username, 'SONDA_ASIGNAR', 'Sondas', @rom, 'EXITO', @contexto,
         (SELECT @ant_codigo AS cero_de_la_sonda, @otra_rom AS sonda_del_cero_destino FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES),
         (SELECT @rom AS rom, @equipo_codigo AS cero, @ahora AS desde FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES),
         @motivo, @ip_origen);

    COMMIT TRANSACTION;

    SELECT @rom AS rom, @equipo_codigo AS cero, @ahora AS desde,
           CAST(1 AS BIT) AS cambio,
           CAST(CASE WHEN @ant_equipo IS NULL THEN 0 ELSE 1 END AS BIT) AS trasladada,
           @ant_codigo AS cero_anterior, @otra_rom AS sonda_reemplazada;
END
GO
