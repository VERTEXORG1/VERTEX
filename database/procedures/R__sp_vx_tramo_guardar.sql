SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_tramo_guardar.sql  (F07 · S2 · V017)
-- Alta o edicion de un tramo de una linea (T01, T02, ...; la planta real tiene ~35 por linea). Solo administrador (50403).
-- Clave: (@planta_codigo, @linea_codigo, @codigo). Al crear: @nombre obligatorio; @orden NULL = el siguiente de la linea.
-- @m_min_por_hz NULL y velocidad dada: se calcula velocidad / parametro FRECUENCIA_NOMINAL_HZ (fn_vx_parametro, ambito LINEA);
-- si el parametro no existe queda NULL. NULL conserva el valor actual. @motivo obligatorio. Nada cambia: cambio = 0.
-- Audita TRAMO_GUARDAR. Devuelve: planta_codigo, linea_codigo, tramo_id, tramo_codigo, nombre, orden, proceso, longitud_m,
--   velocidad_nominal_m_min, m_min_por_hz, activo, creado, cambio.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_tramo_guardar
    @actor_id                UNIQUEIDENTIFIER,
    @linea_codigo            VARCHAR(30),
    @codigo                  VARCHAR(20),
    @planta_codigo           VARCHAR(20)   = NULL,
    @nombre                  NVARCHAR(100) = NULL,
    @orden                   SMALLINT      = NULL,
    @proceso                 NVARCHAR(60)  = NULL,
    @longitud_m              DECIMAL(7, 2) = NULL,
    @velocidad_nominal_m_min DECIMAL(6, 2) = NULL,
    @m_min_por_hz            DECIMAL(8, 4) = NULL,
    @activo                  BIT           = NULL,
    @motivo                  NVARCHAR(300),
    @ip_origen               VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @codigo = UPPER(NULLIF(LTRIM(RTRIM(@codigo)), ''));
    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'TRAMO_GUARDAR', 'TramosLinea', @codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @codigo IS NULL THROW 50400, N'El codigo del tramo es obligatorio.', 1;
    IF @orden IS NOT NULL AND @orden < 1 THROW 50400, N'El orden del tramo debe ser mayor que 0.', 1;
    DECLARE @planta_id UNIQUEIDENTIFIER = dbo.fn_vx_planta_id(@planta_codigo);
    IF @planta_id IS NULL THROW 50404, N'La planta no existe o no se pudo resolver.', 1;
    DECLARE @linea_id UNIQUEIDENTIFIER = dbo.fn_vx_linea_id(@planta_id, @linea_codigo);
    IF @linea_id IS NULL THROW 50404, N'La linea no existe.', 1;

    BEGIN TRANSACTION;

    DECLARE @id INT, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
    SELECT @id = tramo_id FROM dbo.TramosLinea WITH (UPDLOCK, HOLDLOCK) WHERE linea_id = @linea_id AND codigo = @codigo;

    IF @m_min_por_hz IS NULL AND @velocidad_nominal_m_min IS NOT NULL
    BEGIN
        DECLARE @hz DECIMAL(9, 3) = TRY_CAST(dbo.fn_vx_parametro('FRECUENCIA_NOMINAL_HZ', 'LINEA', CAST(@linea_id AS VARCHAR(40)), NULL) AS DECIMAL(9, 3));
        IF @hz > 0 SET @m_min_por_hz = CAST(@velocidad_nominal_m_min / @hz AS DECIMAL(8, 4));
    END

    IF @id IS NULL
    BEGIN
        IF @nombre IS NULL THROW 50400, N'El nombre del tramo es obligatorio.', 1;
        IF @orden IS NULL SELECT @orden = ISNULL(MAX(orden), 0) + 1 FROM dbo.TramosLinea WHERE linea_id = @linea_id;
        IF EXISTS (SELECT 1 FROM dbo.TramosLinea WHERE linea_id = @linea_id AND orden = @orden)
            THROW 50409, N'Ya existe un tramo con ese orden en la linea.', 1;
        SET @creado = 1;
        DECLARE @nuevo TABLE (tramo_id INT);
        INSERT INTO dbo.TramosLinea (linea_id, codigo, nombre, orden) OUTPUT inserted.tramo_id INTO @nuevo VALUES (@linea_id, @codigo, @nombre, @orden);
        SELECT @id = tramo_id FROM @nuevo;
    END
    ELSE
    BEGIN
        IF @orden IS NOT NULL AND EXISTS (SELECT 1 FROM dbo.TramosLinea WHERE linea_id = @linea_id AND orden = @orden AND tramo_id <> @id)
            THROW 50409, N'Ya existe otro tramo con ese orden en la linea.', 1;
        SET @antes = (SELECT codigo, nombre, orden, proceso, longitud_m, velocidad_nominal_m_min, m_min_por_hz, activo FROM dbo.TramosLinea WHERE tramo_id = @id
                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    END

    UPDATE dbo.TramosLinea
    SET nombre = ISNULL(@nombre, nombre), orden = ISNULL(@orden, orden), proceso = ISNULL(@proceso, proceso),
        longitud_m = ISNULL(@longitud_m, longitud_m), velocidad_nominal_m_min = ISNULL(@velocidad_nominal_m_min, velocidad_nominal_m_min),
        m_min_por_hz = ISNULL(@m_min_por_hz, m_min_por_hz), activo = ISNULL(@activo, activo)
    WHERE tramo_id = @id;

    SET @despues = (SELECT codigo, nombre, orden, proceso, longitud_m, velocidad_nominal_m_min, m_min_por_hz, activo FROM dbo.TramosLinea WHERE tramo_id = @id
                    FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'TRAMO_GUARDAR', 'TramosLinea',
                                      @codigo, @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT p.codigo AS planta_codigo, l.codigo AS linea_codigo, t.tramo_id, t.codigo AS tramo_codigo, t.nombre, t.orden, t.proceso,
           t.longitud_m, t.velocidad_nominal_m_min, t.m_min_por_hz, t.activo, @creado AS creado, @cambio AS cambio
    FROM dbo.TramosLinea t JOIN dbo.Lineas l ON l.linea_id = t.linea_id JOIN dbo.Plantas p ON p.planta_id = l.planta_id
    WHERE t.tramo_id = @id;
END
GO
