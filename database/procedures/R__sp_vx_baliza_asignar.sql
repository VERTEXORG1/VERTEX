SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_baliza_asignar.sql  (F07 · S2 · V024, hardware N)
-- Pega una baliza movil a un CERO (o la retira). Solo administrador (50403). Cierra la asignacion anterior de la baliza y la
-- del CERO (misma hora, sin traslape) y abre la nueva.
--   - @mac: baliza registrada, no de baja ni de referencia (50404 / 50400). @equipo_codigo NULL o '' = retira la baliza de su CERO.
--   - Si la baliza esta en OTRO CERO, o el CERO tiene OTRA baliza, y @confirmar_reemplazo = 0: 50409 REEMPLAZO_REQUIERE_CONFIRMACION.
--   - Si ya esta asignada a ese CERO: cambio = 0. @desde NULL = ahora (UTC). @motivo obligatorio. Audita BALIZA_ASIGNAR.
-- Devuelve: mac, cero, desde, cambio (0/1), cero_anterior, baliza_reemplazada.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_baliza_asignar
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

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'BALIZA_ASIGNAR', 'Balizas', @mac, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;

    DECLARE @baliza_id INT, @estado VARCHAR(6), @ref BIT;
    SELECT @baliza_id = baliza_id, @estado = estado, @ref = es_referencia FROM dbo.Balizas WHERE mac = @mac;
    IF @baliza_id IS NULL THROW 50404, N'La baliza no esta registrada.', 1;
    DECLARE @equipo_id UNIQUEIDENTIFIER = NULL;
    IF @equipo_codigo IS NOT NULL
    BEGIN
        IF @estado = 'BAJA' THROW 50400, N'La baliza esta de baja y no se puede asignar.', 1;
        IF @ref = 1 THROW 50400, N'Una baliza de referencia es fija: no se asigna a un CERO.', 1;
        SELECT @equipo_id = equipo_id FROM dbo.Equipos WHERE codigo = @equipo_codigo;
        IF @equipo_id IS NULL THROW 50404, N'El CERO no existe.', 1;
    END

    BEGIN TRANSACTION;

    DECLARE @ahora DATETIME2(3) = ISNULL(@desde, SYSUTCDATETIME());
    DECLARE @asig INT, @eq_ant UNIQUEIDENTIFIER, @cod_ant VARCHAR(30), @desde_ant DATETIME2(3), @otra_mac CHAR(12);
    SELECT @asig = a.asig_id, @eq_ant = a.equipo_id, @cod_ant = e.codigo, @desde_ant = a.desde
    FROM dbo.AsignacionBalizaEquipo a WITH (UPDLOCK, HOLDLOCK) JOIN dbo.Equipos e ON e.equipo_id = a.equipo_id
    WHERE a.baliza_id = @baliza_id AND a.hasta IS NULL;

    IF @equipo_id IS NULL
    BEGIN
        IF @asig IS NULL
        BEGIN
            COMMIT TRANSACTION;
            SELECT @mac AS mac, CAST(NULL AS VARCHAR(30)) AS cero, CAST(NULL AS DATETIME2(3)) AS desde, CAST(0 AS BIT) AS cambio,
                   CAST(NULL AS VARCHAR(30)) AS cero_anterior, CAST(NULL AS CHAR(12)) AS baliza_reemplazada;
            RETURN;
        END
        UPDATE dbo.AsignacionBalizaEquipo SET hasta = @ahora WHERE asig_id = @asig;
        DECLARE @a1 NVARCHAR(MAX) = (SELECT @mac AS mac, @cod_ant AS cero, @desde_ant AS desde FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        DECLARE @d1 NVARCHAR(MAX) = (SELECT @mac AS mac, CAST(NULL AS VARCHAR(30)) AS cero, @ahora AS hasta FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'BALIZA_ASIGNAR', 'Balizas', @mac, @a1, @d1, @motivo, @ip_origen;
        COMMIT TRANSACTION;
        SELECT @mac AS mac, CAST(NULL AS VARCHAR(30)) AS cero, @ahora AS desde, CAST(1 AS BIT) AS cambio, @cod_ant AS cero_anterior, CAST(NULL AS CHAR(12)) AS baliza_reemplazada;
        RETURN;
    END

    IF @eq_ant = @equipo_id
    BEGIN
        COMMIT TRANSACTION;
        SELECT @mac AS mac, @equipo_codigo AS cero, @desde_ant AS desde, CAST(0 AS BIT) AS cambio, CAST(NULL AS VARCHAR(30)) AS cero_anterior, CAST(NULL AS CHAR(12)) AS baliza_reemplazada;
        RETURN;
    END

    SELECT @otra_mac = b.mac FROM dbo.AsignacionBalizaEquipo a WITH (UPDLOCK, HOLDLOCK) JOIN dbo.Balizas b ON b.baliza_id = a.baliza_id
    WHERE a.equipo_id = @equipo_id AND a.hasta IS NULL;
    IF (@asig IS NOT NULL OR @otra_mac IS NOT NULL) AND @confirmar_reemplazo = 0
    BEGIN
        DECLARE @msg NVARCHAR(400) = N'REEMPLAZO_REQUIERE_CONFIRMACION: ' + CASE WHEN @asig IS NOT NULL THEN N'la baliza ' + @mac + N' esta en ' + @cod_ant ELSE N'' END
            + CASE WHEN @asig IS NOT NULL AND @otra_mac IS NOT NULL THEN N' y ' ELSE N'' END
            + CASE WHEN @otra_mac IS NOT NULL THEN N'el CERO ' + @equipo_codigo + N' ya tiene la baliza ' + @otra_mac ELSE N'' END + N'. Confirme el cambio.';
        THROW 50409, @msg, 1;
    END

    UPDATE dbo.AsignacionBalizaEquipo SET hasta = @ahora WHERE hasta IS NULL AND (baliza_id = @baliza_id OR equipo_id = @equipo_id);
    INSERT INTO dbo.AsignacionBalizaEquipo (baliza_id, equipo_id, desde) VALUES (@baliza_id, @equipo_id, @ahora);

    DECLARE @antes NVARCHAR(MAX) = (SELECT @cod_ant AS cero_de_la_baliza, @otra_mac AS baliza_del_cero FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @despues NVARCHAR(MAX) = (SELECT @mac AS mac, @equipo_codigo AS cero, @ahora AS desde FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'BALIZA_ASIGNAR', 'Balizas', @mac, @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT @mac AS mac, @equipo_codigo AS cero, @ahora AS desde, CAST(1 AS BIT) AS cambio, @cod_ant AS cero_anterior, @otra_mac AS baliza_reemplazada;
END
GO
