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
-- [S2] V018: la sonda se asigna a un equipo y una FUNCION de motor (AsignacionSondaCero.funcion_motor_id; un CERO doble tiene dos
-- sondas). @funcion_codigo (nuevo, al final) NULL = la del unico motor montado; si no hay, la primera funcion activa del tipo del equipo.
-- [S3] @desde DATETIME2(3) = NULL (al final): inicio de la vigencia (NULL = ahora UTC); no futuro (50400) ni solapado (50400).
-- Audita SONDA_ASIGNAR con antes/despues.
-- Devuelve: rom, cero, desde, cambio (0/1), trasladada (0/1), cero_anterior, sonda_reemplazada.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_sonda_asignar
    @actor_id            UNIQUEIDENTIFIER,
    @rom                 VARCHAR(16),
    @equipo_codigo       VARCHAR(30),
    @motivo              NVARCHAR(300),
    @confirmar_traslado  BIT = 0,
    @ip_origen           VARCHAR(45) = NULL,
    @funcion_codigo      VARCHAR(20) = NULL,
    @desde               DATETIME2(3) = NULL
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

    DECLARE @tipo_eq SMALLINT, @funcion_id SMALLINT = NULL;
    SELECT @equipo_id = equipo_id, @tipo_eq = tipo_equipo_num FROM dbo.Equipos WHERE codigo = @equipo_codigo;
    IF @equipo_id IS NULL
        THROW 50404, N'El CERO no existe.', 1;
    IF @funcion_codigo IS NOT NULL
    BEGIN
        SELECT @funcion_id = funcion_motor_id FROM dbo.FuncionesMotor WHERE tipo_equipo_id = @tipo_eq AND codigo = UPPER(LTRIM(RTRIM(@funcion_codigo)));
        IF @funcion_id IS NULL THROW 50404, N'La funcion de motor no existe para ese equipo.', 1;
    END
    ELSE IF (SELECT COUNT(*) FROM dbo.EquipoMotorHistorial WHERE equipo_id = @equipo_id AND fecha_fin IS NULL) = 1
        SELECT @funcion_id = funcion_motor_id FROM dbo.EquipoMotorHistorial WHERE equipo_id = @equipo_id AND fecha_fin IS NULL;
    ELSE
        SELECT TOP (1) @funcion_id = funcion_motor_id FROM dbo.FuncionesMotor WHERE tipo_equipo_id = @tipo_eq AND activo = 1 ORDER BY funcion_motor_id;
    IF @funcion_id IS NULL THROW 50400, N'El equipo no tiene funcion de motor: indique @funcion_codigo.', 1;

    BEGIN TRANSACTION;

    DECLARE @ahora DATETIME2(3) = ISNULL(@desde, SYSUTCDATETIME());   -- [S3] @desde opcional (NULL = ahora UTC)
    IF @ahora > SYSUTCDATETIME() THROW 50400, N'@desde no puede ser futuro.', 1;
    DECLARE @ant_equipo UNIQUEIDENTIFIER, @ant_codigo VARCHAR(30), @ant_desde DATETIME2(3);
    DECLARE @otra_rom VARCHAR(16);

    SELECT @ant_equipo = a.equipo_id, @ant_codigo = e.codigo, @ant_desde = a.desde
    FROM dbo.AsignacionSondaCero a WITH (UPDLOCK, HOLDLOCK)
    JOIN dbo.Equipos e ON e.equipo_id = a.equipo_id
    WHERE a.sonda_id = @sonda_id AND a.hasta IS NULL;

    IF @ant_equipo = @equipo_id AND EXISTS (SELECT 1 FROM dbo.AsignacionSondaCero WHERE sonda_id = @sonda_id AND hasta IS NULL AND funcion_motor_id = @funcion_id)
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
    WHERE a.equipo_id = @equipo_id AND a.funcion_motor_id = @funcion_id AND a.hasta IS NULL;

    -- [S3] @desde no solapa vigencias: ni anterior al inicio de la que se cierra ni dentro de una ya cerrada
    IF EXISTS (SELECT 1 FROM dbo.AsignacionSondaCero WHERE (sonda_id = @sonda_id OR (equipo_id = @equipo_id AND funcion_motor_id = @funcion_id))
               AND ((hasta IS NULL AND desde > @ahora) OR hasta > @ahora))
        THROW 50400, N'@desde se solapa con una vigencia de la sonda o de la funcion del CERO.', 1;

    UPDATE dbo.AsignacionSondaCero SET hasta = @ahora
    WHERE hasta IS NULL AND (sonda_id = @sonda_id OR (equipo_id = @equipo_id AND funcion_motor_id = @funcion_id));

    INSERT INTO dbo.AsignacionSondaCero (sonda_id, equipo_id, desde, motivo, usuario_id, funcion_motor_id)
    VALUES (@sonda_id, @equipo_id, @ahora, @motivo, @actor_id, @funcion_id);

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
