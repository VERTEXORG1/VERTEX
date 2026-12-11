SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_equipo_mover.sql  (F07 · S2 · V024, C3-1)
-- «Mover equipo...» y Bandeja «Mover»: pone un activo (CERO, nodo, caja o pieza) en un lugar. Cierra la ubicacion vigente
-- (hasta = @desde) y abre otra en la MISMA transaccion que la auditoria. Solo administrador (50403).
--   - @tipo_activo: EQUIPO, NODO, CAJA o COMPONENTE. @activo_id: el GUID (o el codigo del equipo / la caja, la MAC del nodo,
--     el id de la pieza); se guarda como texto del identificador (50404 si no existe).
--   - @lugar_id: destino (50404 si no existe, 50400 si esta inactivo).
--   - @fuente: MANUAL (defecto; confianza 100 si no se indica), BALIZA o SONDA (la confianza_pct es obligatoria, 0-100).
--   - @nota: texto libre de la ubicacion. @desde NULL = ahora (UTC); debe ser posterior al inicio de la ubicacion vigente (50400).
--   - Si el destino es una caja (Lugares.caja_id) y el activo es un CERO, delega en sp_vx_inversor_asignar_toma: exige
--     @inversor_serie y @toma_numero (50400) y la toma se registra como siembra y [V039] el movimiento tambien queda como senal de ubicacion (UbicacionesActivo, fuente indicada).
--   - Si el activo ya esta vigente en ese lugar con la misma fuente: cambio = 0 y no escribe.
-- Audita EQUIPO_MOVER. Devuelve: tipo_activo, activo_id, lugar_id, lugar, fuente, desde, cambio (0/1).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_equipo_mover
    @actor_id       UNIQUEIDENTIFIER,
    @tipo_activo    VARCHAR(10),
    @activo_id      VARCHAR(40),
    @lugar_id       INT,
    @nota           NVARCHAR(300) = NULL,
    @fuente         VARCHAR(7)    = 'MANUAL',
    @confianza_pct  TINYINT       = NULL,
    @desde          DATETIME2(0)  = NULL,
    @inversor_serie VARCHAR(50)   = NULL,
    @toma_numero    TINYINT       = NULL,
    @ip_origen      VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @tipo_activo = UPPER(NULLIF(LTRIM(RTRIM(@tipo_activo)), ''));
    SET @activo_id = NULLIF(LTRIM(RTRIM(@activo_id)), '');
    SET @fuente = UPPER(ISNULL(NULLIF(LTRIM(RTRIM(@fuente)), ''), 'MANUAL'));
    SET @nota = NULLIF(LTRIM(RTRIM(@nota)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'EQUIPO_MOVER', 'UbicacionesActivo', @activo_id, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @tipo_activo IS NULL OR @tipo_activo NOT IN ('EQUIPO', 'NODO', 'CAJA', 'COMPONENTE') THROW 50400, N'El tipo de activo debe ser EQUIPO, NODO, CAJA o COMPONENTE.', 1;
    IF @activo_id IS NULL THROW 50400, N'El activo es obligatorio.', 1;
    IF @fuente NOT IN ('MANUAL', 'BALIZA', 'SONDA') THROW 50400, N'La fuente debe ser MANUAL, BALIZA o SONDA.', 1;
    IF @confianza_pct IS NULL AND @fuente <> 'MANUAL' THROW 50400, N'La confianza (0-100) es obligatoria cuando la fuente es BALIZA o SONDA.', 1;
    IF @confianza_pct > 100 THROW 50400, N'La confianza debe estar entre 0 y 100.', 1;
    SET @confianza_pct = ISNULL(@confianza_pct, 100);

    DECLARE @clave VARCHAR(40) = NULL, @etiqueta NVARCHAR(100) = @activo_id, @equipo_id UNIQUEIDENTIFIER = NULL;
    IF @tipo_activo = 'EQUIPO'
    BEGIN
        SELECT @equipo_id = equipo_id, @etiqueta = codigo FROM dbo.Equipos WHERE codigo = UPPER(@activo_id) OR equipo_id = TRY_CONVERT(UNIQUEIDENTIFIER, @activo_id);
        IF @equipo_id IS NOT NULL SET @clave = CONVERT(VARCHAR(40), @equipo_id);
    END
    ELSE IF @tipo_activo = 'NODO'
        SELECT @clave = CONVERT(VARCHAR(40), nodo_id), @etiqueta = mac FROM dbo.Nodos
        WHERE mac = UPPER(REPLACE(REPLACE(@activo_id, ':', ''), '-', '')) OR nodo_id = TRY_CONVERT(UNIQUEIDENTIFIER, @activo_id);
    ELSE IF @tipo_activo = 'CAJA'
        SELECT @clave = CONVERT(VARCHAR(40), caja_id), @etiqueta = codigo FROM dbo.CajasInversores WHERE codigo = UPPER(@activo_id) OR caja_id = TRY_CONVERT(UNIQUEIDENTIFIER, @activo_id);
    ELSE
        SELECT @clave = CAST(componente_id AS VARCHAR(40)) FROM dbo.Componentes WHERE componente_id = TRY_CAST(@activo_id AS INT);
    IF @clave IS NULL THROW 50404, N'El activo no existe.', 1;

    DECLARE @lugar_codigo VARCHAR(20), @lugar_activa BIT, @lugar_caja UNIQUEIDENTIFIER;
    SELECT @lugar_codigo = codigo, @lugar_activa = activa, @lugar_caja = caja_id FROM dbo.Lugares WHERE lugar_id = @lugar_id;
    IF @lugar_codigo IS NULL THROW 50404, N'El lugar de destino no existe.', 1;
    IF @lugar_activa = 0 THROW 50400, N'El lugar de destino esta inactivo.', 1;

    BEGIN TRANSACTION;

    DECLARE @ahora DATETIME2(0) = ISNULL(@desde, CAST(SYSUTCDATETIME() AS DATETIME2(0)));
    DECLARE @ub BIGINT, @lug_ant INT, @fuente_ant VARCHAR(7), @desde_ant DATETIME2(0);

    -- Destino = caja: el CERO entra por una toma (delegacion)
    IF @lugar_caja IS NOT NULL AND @tipo_activo = 'EQUIPO'
    BEGIN
        IF @inversor_serie IS NULL OR @toma_numero IS NULL
            THROW 50400, N'El destino es una caja: indique @inversor_serie y @toma_numero para ubicar el CERO en una toma.', 1;
        DECLARE @caja_cod VARCHAR(8) = (SELECT codigo FROM dbo.CajasInversores WHERE caja_id = @lugar_caja);
        DECLARE @mot NVARCHAR(300) = ISNULL(@nota, N'Mover equipo');
        EXEC dbo.sp_vx_inversor_asignar_toma @actor_id, @inversor_serie, @caja_cod, @toma_numero, @etiqueta, @mot, 1, @ip_origen, NULL, 1;
        -- [V039] el movimiento queda como SENAL de ubicacion (fn_vx_ubicacion_cero_en: la mas reciente entre lectura de la sonda, baliza y manual):
        -- se cierra la ubicacion vigente y se abre la del lugar-caja indicado (el CERO figura ahi hasta que otra senal sea mas reciente)
        UPDATE dbo.UbicacionesActivo SET hasta = @ahora WHERE tipo_activo = @tipo_activo AND activo_id = @clave AND hasta IS NULL AND desde < @ahora;
        IF NOT EXISTS (SELECT 1 FROM dbo.UbicacionesActivo WHERE tipo_activo = @tipo_activo AND activo_id = @clave AND hasta IS NULL)
            INSERT INTO dbo.UbicacionesActivo (tipo_activo, activo_id, lugar_id, nota, desde, confianza_pct, fuente, registrado_por)
            VALUES (@tipo_activo, @clave, @lugar_id, @nota, @ahora, @confianza_pct, @fuente, @actor_id);
        COMMIT TRANSACTION;
        SELECT @tipo_activo AS tipo_activo, @clave AS activo_id, @lugar_id AS lugar_id, @lugar_codigo AS lugar, CAST('TOMA' AS VARCHAR(7)) AS fuente,
               @ahora AS desde, CAST(1 AS BIT) AS cambio;
        RETURN;
    END

    SELECT @ub = ubicacion_id, @lug_ant = lugar_id, @fuente_ant = fuente, @desde_ant = desde
    FROM dbo.UbicacionesActivo WITH (UPDLOCK, HOLDLOCK) WHERE tipo_activo = @tipo_activo AND activo_id = @clave AND hasta IS NULL;

    IF @ub IS NOT NULL AND @lug_ant = @lugar_id AND @fuente_ant = @fuente
    BEGIN
        COMMIT TRANSACTION;
        SELECT @tipo_activo AS tipo_activo, @clave AS activo_id, @lugar_id AS lugar_id, @lugar_codigo AS lugar, @fuente AS fuente, @desde_ant AS desde, CAST(0 AS BIT) AS cambio;
        RETURN;
    END
    IF @ub IS NOT NULL AND @ahora <= @desde_ant THROW 50400, N'La fecha de la nueva ubicacion debe ser posterior al inicio de la ubicacion vigente.', 1;

    IF @ub IS NOT NULL UPDATE dbo.UbicacionesActivo SET hasta = @ahora WHERE ubicacion_id = @ub;
    INSERT INTO dbo.UbicacionesActivo (tipo_activo, activo_id, lugar_id, nota, desde, confianza_pct, fuente, registrado_por)
    VALUES (@tipo_activo, @clave, @lugar_id, @nota, @ahora, @confianza_pct, @fuente, @actor_id);

    DECLARE @antes NVARCHAR(MAX) = CASE WHEN @ub IS NULL THEN NULL ELSE
        (SELECT @lug_ant AS lugar_id, @fuente_ant AS fuente, @desde_ant AS desde FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES) END;
    DECLARE @despues NVARCHAR(MAX) = (SELECT @etiqueta AS activo, @lugar_codigo AS lugar, @fuente AS fuente, @confianza_pct AS confianza_pct, @ahora AS desde
                                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @mot2 NVARCHAR(300) = ISNULL(@nota, N'Mover equipo');
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'EQUIPO_MOVER', 'UbicacionesActivo', @clave, @antes, @despues, @mot2, @ip_origen;

    COMMIT TRANSACTION;

    SELECT @tipo_activo AS tipo_activo, @clave AS activo_id, @lugar_id AS lugar_id, @lugar_codigo AS lugar, @fuente AS fuente, @ahora AS desde, CAST(1 AS BIT) AS cambio;
END
GO
