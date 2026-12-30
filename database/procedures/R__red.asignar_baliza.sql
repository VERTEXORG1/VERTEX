SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__red.asignar_baliza.sql  (F07, esquema v2; version de R__sp_vx_baliza_asignar.sql)  ESCRITA, SIN APLICAR.
-- Pega una baliza movil a un CERO (o la retira). Solo administrador (50403). Cierra la asignacion anterior de la baliza y la del CERO (misma hora, sin traslape) y abre la nueva.
-- Misma logica y errores: 50400 / 50404 / 50409 REEMPLAZO_REQUIERE_CONFIRMACION. Devuelve: mac, cero, desde, cambio (0/1), cero_anterior, baliza_reemplazada. Audita BALIZA_ASIGNAR.
-- CAMBIOS: dbo.AsignacionBalizaEquipo -> planta.AsignacionesEquipo (objeto baliza; quien = actor, motivo = motivo); baliza_id INT -> SMALLINT; equipo_id guid -> equipo_num SMALLINT;
--   actor: seguridad.verificar_actor (rol ADMINISTRADOR) y auditoria seguridad.auditar. NUEVO: v2 exige hasta > desde; si @desde (o ahora) no es posterior al inicio de la asignacion que se cierra: 50400.
-- Firma de entrada SIN cambio. Re-ejecutable. REVERSA: DROP PROCEDURE red.asignar_baliza;
-- ============================================================
CREATE OR ALTER PROCEDURE red.asignar_baliza
    @actor_id            UNIQUEIDENTIFIER,
    @mac                 VARCHAR(17),
    @equipo_codigo       VARCHAR(30)  = NULL,
    @desde               DATETIME2(3) = NULL,
    @confirmar_reemplazo BIT          = 0,
    @motivo              NVARCHAR(300),
    @ip_origen           VARCHAR(45)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @mac = UPPER(REPLACE(REPLACE(LTRIM(RTRIM(@mac)), ':', ''), '-', ''));
    SET @equipo_codigo = UPPER(NULLIF(LTRIM(RTRIM(@equipo_codigo)), ''));
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC seguridad.verificar_actor @actor_id, 'ADMINISTRADOR', 'BALIZA_ASIGNAR', 'Balizas', @mac, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;

    DECLARE @baliza_id SMALLINT, @estado VARCHAR(6), @ref BIT;
    SELECT @baliza_id = baliza_id, @estado = estado, @ref = es_referencia FROM red.Balizas WHERE mac = @mac;
    IF @baliza_id IS NULL THROW 50404, N'La baliza no esta registrada.', 1;
    DECLARE @equipo_num SMALLINT = NULL;
    IF @equipo_codigo IS NOT NULL
    BEGIN
        IF @estado = 'BAJA' THROW 50400, N'La baliza esta de baja y no se puede asignar.', 1;
        IF @ref = 1 THROW 50400, N'Una baliza de referencia es fija: no se asigna a un CERO.', 1;
        SELECT @equipo_num = equipo_num FROM planta.Equipos WHERE codigo = @equipo_codigo;
        IF @equipo_num IS NULL THROW 50404, N'El equipo no existe.', 1;
        IF NOT EXISTS (SELECT 1 FROM planta.Equipos e JOIN planta.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num
                       WHERE e.equipo_num = @equipo_num AND t.es_movil = 1)
            THROW 50400, N'La baliza solo se asigna a un equipo movil.', 1;
    END

    BEGIN TRANSACTION;

    DECLARE @ahora DATETIME2(3) = ISNULL(@desde, SYSUTCDATETIME());
    DECLARE @asig INT, @eq_ant SMALLINT, @cod_ant VARCHAR(30), @desde_ant DATETIME2(7), @otra_mac CHAR(12);
    SELECT @asig = a.asignacion_num, @eq_ant = a.equipo_num, @cod_ant = e.codigo, @desde_ant = a.desde
    FROM planta.AsignacionesEquipo a WITH (UPDLOCK, HOLDLOCK) JOIN planta.Equipos e ON e.equipo_num = a.equipo_num
    WHERE a.baliza_id = @baliza_id AND a.hasta IS NULL;

    IF @equipo_num IS NULL
    BEGIN
        IF @asig IS NULL
        BEGIN
            COMMIT TRANSACTION;
            SELECT @mac AS mac, CAST(NULL AS VARCHAR(30)) AS cero, CAST(NULL AS DATETIME2(3)) AS desde, CAST(0 AS BIT) AS cambio,
                   CAST(NULL AS VARCHAR(30)) AS cero_anterior, CAST(NULL AS CHAR(12)) AS baliza_reemplazada;
            RETURN;
        END
        IF @ahora <= @desde_ant THROW 50400, N'La fecha de retiro debe ser posterior al inicio de la asignacion vigente.', 1;
        UPDATE planta.AsignacionesEquipo SET hasta = @ahora WHERE asignacion_num = @asig;
        DECLARE @a1 NVARCHAR(MAX) = (SELECT @mac AS mac, @cod_ant AS cero, @desde_ant AS desde FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        DECLARE @d1 NVARCHAR(MAX) = (SELECT @mac AS mac, CAST(NULL AS VARCHAR(30)) AS cero, @ahora AS hasta FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        EXEC seguridad.auditar @actor_id, @username, @contexto, 'BALIZA_ASIGNAR', 'Balizas', @mac, @a1, @d1, @motivo, @ip_origen;
        COMMIT TRANSACTION;
        SELECT @mac AS mac, CAST(NULL AS VARCHAR(30)) AS cero, @ahora AS desde, CAST(1 AS BIT) AS cambio, @cod_ant AS cero_anterior, CAST(NULL AS CHAR(12)) AS baliza_reemplazada;
        RETURN;
    END

    IF @eq_ant = @equipo_num
    BEGIN
        COMMIT TRANSACTION;
        SELECT @mac AS mac, @equipo_codigo AS cero, @desde_ant AS desde, CAST(0 AS BIT) AS cambio, CAST(NULL AS VARCHAR(30)) AS cero_anterior, CAST(NULL AS CHAR(12)) AS baliza_reemplazada;
        RETURN;
    END

    SELECT @otra_mac = b.mac FROM planta.AsignacionesEquipo a WITH (UPDLOCK, HOLDLOCK) JOIN red.Balizas b ON b.baliza_id = a.baliza_id
    WHERE a.equipo_num = @equipo_num AND a.baliza_id IS NOT NULL AND a.hasta IS NULL;
    IF (@asig IS NOT NULL OR @otra_mac IS NOT NULL) AND @confirmar_reemplazo = 0
    BEGIN
        DECLARE @msg NVARCHAR(400) = N'REEMPLAZO_REQUIERE_CONFIRMACION: ' + CASE WHEN @asig IS NOT NULL THEN N'la baliza ' + @mac + N' esta en ' + @cod_ant ELSE N'' END
            + CASE WHEN @asig IS NOT NULL AND @otra_mac IS NOT NULL THEN N' y ' ELSE N'' END
            + CASE WHEN @otra_mac IS NOT NULL THEN N'el CERO ' + @equipo_codigo + N' ya tiene la baliza ' + @otra_mac ELSE N'' END + N'. Confirme el cambio.';
        THROW 50409, @msg, 1;
    END

    IF EXISTS (SELECT 1 FROM planta.AsignacionesEquipo WHERE hasta IS NULL AND baliza_id IS NOT NULL AND (baliza_id = @baliza_id OR equipo_num = @equipo_num) AND desde >= @ahora)
        THROW 50400, N'La fecha de asignacion debe ser posterior al inicio de las asignaciones vigentes que se cierran.', 1;
    UPDATE planta.AsignacionesEquipo SET hasta = @ahora WHERE hasta IS NULL AND baliza_id IS NOT NULL AND (baliza_id = @baliza_id OR equipo_num = @equipo_num);
    DECLARE @num INT = (SELECT ISNULL(MAX(asignacion_num), 0) + 1 FROM planta.AsignacionesEquipo WITH (UPDLOCK, HOLDLOCK));
    INSERT INTO planta.AsignacionesEquipo (asignacion_num, equipo_num, baliza_id, desde, motivo, quien) VALUES (@num, @equipo_num, @baliza_id, @ahora, @motivo, @actor_id);

    DECLARE @antes NVARCHAR(MAX) = (SELECT @cod_ant AS cero_de_la_baliza, @otra_mac AS baliza_del_cero FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @despues NVARCHAR(MAX) = (SELECT @mac AS mac, @equipo_codigo AS cero, @ahora AS desde FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC seguridad.auditar @actor_id, @username, @contexto, 'BALIZA_ASIGNAR', 'Balizas', @mac, @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT @mac AS mac, @equipo_codigo AS cero, @ahora AS desde, CAST(1 AS BIT) AS cambio, @cod_ant AS cero_anterior, @otra_mac AS baliza_reemplazada;
END
GO
