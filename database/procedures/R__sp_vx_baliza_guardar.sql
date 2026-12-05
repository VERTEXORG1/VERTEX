SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_baliza_guardar.sql  (F07 · S2 · V024, hardware N)
-- Alta o edicion de una baliza BLE con acelerometro (movil pegada a un CERO, o fija de referencia en un lugar).
-- Solo administrador (50403). Clave: @mac (12 hex con o sin separadores; 50400 si no).
--   - Al crear: @modelo obligatorio. @estado ACTIVA o BAJA (la baja cierra su asignacion vigente). @pila_pct 0-100.
--   - @es_referencia = 1 exige @lugar_id (50400, regla de la tabla) y no admite asignacion vigente a un CERO (50409).
--   - @lugar_id: lugar de la baliza fija (50404 si no existe). NULL conserva el valor actual.
--   - @motivo obligatorio. Nada cambia: cambio = 0. Audita BALIZA_GUARDAR.
-- Devuelve: baliza_id, mac, modelo, estado, pila_pct, ultima_lectura_en, es_referencia, lugar_id, creado (0/1), cambio (0/1).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_baliza_guardar
    @actor_id          UNIQUEIDENTIFIER,
    @mac               VARCHAR(17),
    @modelo            NVARCHAR(60)  = NULL,
    @pila_tipo         VARCHAR(10)   = NULL,
    @pila_instalada_en DATE          = NULL,
    @estado            VARCHAR(6)    = NULL,
    @pila_pct          TINYINT       = NULL,
    @ultima_lectura_en DATETIME2(0)  = NULL,
    @es_referencia     BIT           = NULL,
    @lugar_id          INT           = NULL,
    @motivo            NVARCHAR(300),
    @ip_origen         VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @mac = UPPER(REPLACE(REPLACE(LTRIM(RTRIM(@mac)), ':', ''), '-', ''));
    SET @modelo = NULLIF(LTRIM(RTRIM(@modelo)), N'');
    SET @estado = UPPER(NULLIF(LTRIM(RTRIM(@estado)), ''));
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'BALIZA_GUARDAR', 'Balizas', @mac, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @mac IS NULL OR LEN(@mac) <> 12 OR @mac LIKE '%[^0-9A-F]%' THROW 50400, N'La MAC de la baliza debe tener 12 caracteres hexadecimales (0-9, A-F).', 1;
    IF @estado IS NOT NULL AND @estado NOT IN ('ACTIVA', 'BAJA') THROW 50400, N'El estado debe ser ACTIVA o BAJA.', 1;
    IF @pila_pct > 100 THROW 50400, N'El porcentaje de pila debe estar entre 0 y 100.', 1;
    IF @lugar_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.Lugares WHERE lugar_id = @lugar_id) THROW 50404, N'El lugar no existe.', 1;

    BEGIN TRANSACTION;

    DECLARE @id INT, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
    SELECT @id = baliza_id FROM dbo.Balizas WITH (UPDLOCK, HOLDLOCK) WHERE mac = @mac;

    IF @id IS NULL
    BEGIN
        IF @modelo IS NULL THROW 50400, N'El modelo de la baliza es obligatorio al crearla.', 1;
        SET @creado = 1;
        DECLARE @nueva TABLE (id INT);
        INSERT INTO dbo.Balizas (mac, modelo) OUTPUT inserted.baliza_id INTO @nueva VALUES (@mac, @modelo);
        SELECT @id = id FROM @nueva;
    END
    ELSE
        SET @antes = (SELECT mac, modelo, pila_tipo, pila_instalada_en, estado, pila_pct, ultima_lectura_en, es_referencia, lugar_id FROM dbo.Balizas WHERE baliza_id = @id
                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);

    IF @es_referencia = 1 AND EXISTS (SELECT 1 FROM dbo.AsignacionBalizaEquipo WHERE baliza_id = @id AND hasta IS NULL)
        THROW 50409, N'BALIZA_ASIGNADA: la baliza esta asignada a un CERO; retire la asignacion antes de hacerla de referencia.', 1;

    UPDATE dbo.Balizas
    SET modelo = ISNULL(@modelo, modelo), pila_tipo = ISNULL(@pila_tipo, pila_tipo), pila_instalada_en = ISNULL(@pila_instalada_en, pila_instalada_en),
        estado = ISNULL(@estado, estado), pila_pct = ISNULL(@pila_pct, pila_pct), ultima_lectura_en = ISNULL(@ultima_lectura_en, ultima_lectura_en),
        es_referencia = ISNULL(@es_referencia, es_referencia), lugar_id = ISNULL(@lugar_id, lugar_id)
    WHERE baliza_id = @id;

    IF @estado = 'BAJA'
        UPDATE dbo.AsignacionBalizaEquipo SET hasta = SYSUTCDATETIME() WHERE baliza_id = @id AND hasta IS NULL;

    SET @despues = (SELECT mac, modelo, pila_tipo, pila_instalada_en, estado, pila_pct, ultima_lectura_en, es_referencia, lugar_id FROM dbo.Balizas WHERE baliza_id = @id
                    FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'BALIZA_GUARDAR', 'Balizas', @mac,
                                      @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT baliza_id, mac, modelo, estado, pila_pct, ultima_lectura_en, es_referencia, lugar_id, @creado AS creado, @cambio AS cambio
    FROM dbo.Balizas WHERE baliza_id = @id;
END
GO
