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
-- R__sp_vx_baliza_guardar_v2.sql  (F07, esquema v2; version de R__sp_vx_baliza_guardar.sql)  ESCRITA, SIN APLICAR.
-- Alta o edicion de una baliza BLE con acelerometro (movil pegada a un CERO, o fija de referencia en una ubicacion). Solo administrador (50403). Misma logica y errores (50400/50404/50409).
-- CAMBIOS DE FIRMA: @lugar_id INT -> @ubicacion_id SMALLINT (v2.Ubicaciones, antes Lugares); @pila_instalada_en -> @pila_fecha (columna pila_fecha); @ultima_lectura_en -> @ultima_senal (columna ultima_senal);
--   @modelo NVARCHAR(60) -> NVARCHAR(120). Devuelve baliza_id (SMALLINT), mac, modelo, estado, pila_pct, ultima_senal (era ultima_lectura_en), es_referencia, ubicacion_id (era lugar_id), creado, cambio.
--   baliza_id SMALLINT; la asignacion vigente sale de v2.AsignacionesEquipo (objeto baliza): la baja la cierra. Alta con estado ACTIVA explicito (v2.Balizas no tiene valor por defecto).
-- Actor: sp_vx_actor_verificar_v2 (ADMINISTRADOR); auditoria sp_vx_auditar_v2 (BALIZA_GUARDAR). Re-ejecutable. REVERSA: DROP PROCEDURE dbo.sp_vx_baliza_guardar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_baliza_guardar_v2
    @actor_id      UNIQUEIDENTIFIER,
    @mac           VARCHAR(17),
    @modelo        NVARCHAR(120) = NULL,
    @pila_tipo     VARCHAR(10)   = NULL,
    @pila_fecha    DATE          = NULL,
    @estado        VARCHAR(6)    = NULL,
    @pila_pct      TINYINT       = NULL,
    @ultima_senal  DATETIME2(0)  = NULL,
    @es_referencia BIT           = NULL,
    @ubicacion_id  SMALLINT      = NULL,
    @motivo        NVARCHAR(300),
    @ip_origen     VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @mac = UPPER(REPLACE(REPLACE(LTRIM(RTRIM(@mac)), ':', ''), '-', ''));
    SET @modelo = NULLIF(LTRIM(RTRIM(@modelo)), N'');
    SET @estado = UPPER(NULLIF(LTRIM(RTRIM(@estado)), ''));
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'BALIZA_GUARDAR', 'Balizas', @mac, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @mac IS NULL OR LEN(@mac) <> 12 OR @mac LIKE '%[^0-9A-F]%' THROW 50400, N'La MAC de la baliza debe tener 12 caracteres hexadecimales (0-9, A-F).', 1;
    IF @estado IS NOT NULL AND @estado NOT IN ('ACTIVA', 'BAJA') THROW 50400, N'El estado debe ser ACTIVA o BAJA.', 1;
    IF @pila_pct > 100 THROW 50400, N'El porcentaje de pila debe estar entre 0 y 100.', 1;
    IF @ubicacion_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Ubicaciones WHERE ubicacion_id = @ubicacion_id) THROW 50404, N'La ubicacion no existe.', 1;

    BEGIN TRANSACTION;

    DECLARE @id SMALLINT, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
    SELECT @id = baliza_id FROM v2.Balizas WITH (UPDLOCK, HOLDLOCK) WHERE mac = @mac;

    IF @id IS NULL
    BEGIN
        IF @modelo IS NULL THROW 50400, N'El modelo de la baliza es obligatorio al crearla.', 1;
        SET @creado = 1;
        DECLARE @nueva TABLE (id SMALLINT);
        INSERT INTO v2.Balizas (mac, modelo, estado) OUTPUT inserted.baliza_id INTO @nueva VALUES (@mac, @modelo, 'ACTIVA');
        SELECT @id = id FROM @nueva;
    END
    ELSE
        SET @antes = (SELECT mac, modelo, pila_tipo, pila_fecha, estado, pila_pct, ultima_senal, es_referencia, ubicacion_id FROM v2.Balizas WHERE baliza_id = @id
                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);

    IF @es_referencia = 1 AND EXISTS (SELECT 1 FROM v2.AsignacionesEquipo WHERE baliza_id = @id AND hasta IS NULL)
        THROW 50409, N'BALIZA_ASIGNADA: la baliza esta asignada a un CERO; retire la asignacion antes de hacerla de referencia.', 1;

    UPDATE v2.Balizas
    SET modelo = ISNULL(@modelo, modelo), pila_tipo = ISNULL(@pila_tipo, pila_tipo), pila_fecha = ISNULL(@pila_fecha, pila_fecha),
        estado = ISNULL(@estado, estado), pila_pct = ISNULL(@pila_pct, pila_pct), ultima_senal = ISNULL(@ultima_senal, ultima_senal),
        es_referencia = ISNULL(@es_referencia, es_referencia), ubicacion_id = ISNULL(@ubicacion_id, ubicacion_id)
    WHERE baliza_id = @id;

    IF @estado = 'BAJA'
    BEGIN
        DECLARE @t DATETIME2(7) = SYSUTCDATETIME();
        UPDATE v2.AsignacionesEquipo SET hasta = CASE WHEN @t > desde THEN @t ELSE DATEADD(NANOSECOND, 100, desde) END    -- CK_v2_Asig_fechas: hasta > desde
        WHERE baliza_id = @id AND hasta IS NULL;
    END

    SET @despues = (SELECT mac, modelo, pila_tipo, pila_fecha, estado, pila_pct, ultima_senal, es_referencia, ubicacion_id FROM v2.Balizas WHERE baliza_id = @id
                    FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'BALIZA_GUARDAR', 'Balizas', @mac, @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT baliza_id, mac, modelo, estado, pila_pct, ultima_senal, es_referencia, ubicacion_id, @creado AS creado, @cambio AS cambio
    FROM v2.Balizas WHERE baliza_id = @id;
END
GO
