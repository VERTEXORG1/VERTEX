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
-- R__sp_vx_tramo_guardar_v2.sql  (F07, esquema v2; version de R__sp_vx_tramo_guardar.sql)
-- ESCRITA, SIN APLICAR. Alta o edicion de un tramo de un sistema (v2.Tramos). Solo ADMINISTRADOR (50403). Clave (@planta_codigo, @linea_codigo, @codigo). Al crear: @nombre obligatorio; @orden NULL = el siguiente del sistema.
-- @m_min_por_hz NULL y velocidad dada: velocidad / parametro FRECUENCIA_NOMINAL_HZ (fn_vx_parametro_v2, ambito LINEA, ambito_id = sistema_id como texto); sin parametro queda NULL. NULL conserva. Sin cambio: cambio = 0. Audita TRAMO_GUARDAR (entidad Tramos).
-- CAMBIOS DE FIRMA: se QUITA @proceso (Tramos.tipo es lista cerrada: tramo_linea, mesa, surtidor, ducto, banda); NUEVO al final @tipo (NULL = 'tramo_linea' al crear). @velocidad_nominal_m_min mapea a Tramos.velocidad_nominal. tramo_id INT -> SMALLINT.
--   Salida: planta_codigo, linea_codigo, tramo_id, tramo_codigo, nombre, orden, tipo (en lugar de proceso), longitud_m, velocidad_nominal_m_min, m_min_por_hz, activo, creado, cambio.
-- Requiere R__fn_vx_planta_id_v2, R__fn_vx_linea_id_v2, R__fn_vx_parametro_v2. REVERSA: DROP PROCEDURE dbo.sp_vx_tramo_guardar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_tramo_guardar_v2
    @actor_id                UNIQUEIDENTIFIER,
    @linea_codigo            VARCHAR(30),
    @codigo                  VARCHAR(20),
    @planta_codigo           VARCHAR(20)   = NULL,
    @nombre                  NVARCHAR(100) = NULL,
    @orden                   SMALLINT      = NULL,
    @longitud_m              DECIMAL(7, 2) = NULL,
    @velocidad_nominal_m_min DECIMAL(6, 2) = NULL,
    @m_min_por_hz            DECIMAL(8, 4) = NULL,
    @activo                  BIT           = NULL,
    @motivo                  NVARCHAR(300),
    @ip_origen               VARCHAR(45)   = NULL,
    @tipo                    VARCHAR(14)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @codigo = UPPER(NULLIF(LTRIM(RTRIM(@codigo)), ''));
    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    SET @tipo   = LOWER(NULLIF(LTRIM(RTRIM(@tipo)), ''));
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'TRAMO_GUARDAR', 'Tramos', @codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @codigo IS NULL THROW 50400, N'El codigo del tramo es obligatorio.', 1;
    IF @orden IS NOT NULL AND @orden < 1 THROW 50400, N'El orden del tramo debe ser mayor que 0.', 1;
    IF @tipo IS NOT NULL AND @tipo NOT IN ('tramo_linea', 'mesa', 'surtidor', 'ducto', 'banda') THROW 50400, N'El tipo de tramo debe ser tramo_linea, mesa, surtidor, ducto o banda.', 1;
    DECLARE @planta_num TINYINT = dbo.fn_vx_planta_id_v2(@planta_codigo);
    IF @planta_num IS NULL THROW 50404, N'La planta no existe o no se pudo resolver.', 1;
    DECLARE @sistema_id SMALLINT = dbo.fn_vx_linea_id_v2(@planta_num, @linea_codigo);
    IF @sistema_id IS NULL THROW 50404, N'La linea (sistema) no existe.', 1;
    BEGIN TRANSACTION;
    DECLARE @id SMALLINT, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
    SELECT @id = tramo_id FROM v2.Tramos WITH (UPDLOCK, HOLDLOCK) WHERE sistema_id = @sistema_id AND codigo = @codigo;
    IF @m_min_por_hz IS NULL AND @velocidad_nominal_m_min IS NOT NULL
    BEGIN
        DECLARE @hz DECIMAL(9, 3) = TRY_CAST(dbo.fn_vx_parametro_v2('FRECUENCIA_NOMINAL_HZ', 'LINEA', CAST(@sistema_id AS VARCHAR(40)), NULL) AS DECIMAL(9, 3));
        IF @hz > 0 SET @m_min_por_hz = CAST(@velocidad_nominal_m_min / @hz AS DECIMAL(8, 4));
    END
    IF @id IS NULL
    BEGIN
        IF @nombre IS NULL THROW 50400, N'El nombre del tramo es obligatorio.', 1;
        IF @orden IS NULL SELECT @orden = ISNULL(MAX(orden), 0) + 1 FROM v2.Tramos WHERE sistema_id = @sistema_id;
        IF EXISTS (SELECT 1 FROM v2.Tramos WHERE sistema_id = @sistema_id AND orden = @orden)
            THROW 50409, N'Ya existe un tramo con ese orden en la linea.', 1;
        SET @creado = 1;
        DECLARE @nuevo TABLE (tramo_id SMALLINT);
        INSERT INTO v2.Tramos (sistema_id, orden, tipo, codigo, nombre) OUTPUT inserted.tramo_id INTO @nuevo VALUES (@sistema_id, @orden, ISNULL(@tipo, 'tramo_linea'), @codigo, @nombre);
        SELECT @id = tramo_id FROM @nuevo;
    END
    ELSE
    BEGIN
        IF @orden IS NOT NULL AND EXISTS (SELECT 1 FROM v2.Tramos WHERE sistema_id = @sistema_id AND orden = @orden AND tramo_id <> @id)
            THROW 50409, N'Ya existe otro tramo con ese orden en la linea.', 1;
        SET @antes = (SELECT codigo, nombre, orden, tipo, longitud_m, velocidad_nominal, m_min_por_hz, activo FROM v2.Tramos WHERE tramo_id = @id
                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    END
    UPDATE v2.Tramos
    SET nombre = ISNULL(@nombre, nombre), orden = ISNULL(@orden, orden), tipo = ISNULL(@tipo, tipo),
        longitud_m = ISNULL(@longitud_m, longitud_m), velocidad_nominal = ISNULL(@velocidad_nominal_m_min, velocidad_nominal),
        m_min_por_hz = ISNULL(@m_min_por_hz, m_min_por_hz), activo = ISNULL(@activo, activo)
    WHERE tramo_id = @id;
    SET @despues = (SELECT codigo, nombre, orden, tipo, longitud_m, velocidad_nominal, m_min_por_hz, activo FROM v2.Tramos WHERE tramo_id = @id
                    FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'TRAMO_GUARDAR', 'Tramos', @codigo, @antes, @despues, @motivo, @ip_origen;
    COMMIT TRANSACTION;
    SELECT p.codigo AS planta_codigo, s.codigo AS linea_codigo, t.tramo_id, t.codigo AS tramo_codigo, t.nombre, t.orden, t.tipo,
           t.longitud_m, t.velocidad_nominal AS velocidad_nominal_m_min, t.m_min_por_hz, t.activo, @creado AS creado, @cambio AS cambio
    FROM v2.Tramos t JOIN v2.Sistemas s ON s.sistema_id = t.sistema_id
    JOIN v2.Secciones sc ON sc.seccion_id = s.seccion_id JOIN v2.Plantas p ON p.planta_num = sc.planta_num
    WHERE t.tramo_id = @id;
END
GO
SET NOEXEC OFF;
GO
