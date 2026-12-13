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
-- R__sp_vx_precio_producto_guardar_v2.sql  (F07, esquema v2; version de R__sp_vx_precio_producto_guardar.sql)
-- ESCRITA, SIN APLICAR. Guarda el precio de venta del m2 (sin IVA) por producto x formato x calidad con vigencia. Misma logica y errores (50400 / 50403 / 50409).
-- CAMBIO DE FIRMA (guid -> numero): @planta_id UNIQUEIDENTIFIER = NULL -> @planta_num TINYINT = NULL.
--   DECISION: v2.PreciosProducto.planta_num es NOT NULL (ya no existe el precio «general» sin planta). @planta_num NULL = la planta activa unica;
--   si hay mas de una planta activa y no llega @planta_num -> 50400. Producto y formato NULL siguen significando «todos».
-- CAMBIOS: dbo.CatalogosValores (valor_id) -> v2.Catalogos (catalogo_id, catalogo = 'CALIDAD_PRODUCTO'); calidad_valor_id -> calidad_catalogo_id;
--   Plantas/ProduccionProductos/ProduccionFormatos -> v2.*. Solo ADMINISTRADOR (dbo.sp_vx_actor_verificar_v2). Auditoria: dbo.sp_vx_auditar_v2 (PRECIO_PRODUCTO_GUARDAR).
-- Salida: precio_id, planta_num, producto_id, formato_id, calidad_catalogo_id, desde, hasta, cop_m2, fuente, es_estimado.
-- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_precio_producto_guardar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_precio_producto_guardar_v2
    @actor_id    UNIQUEIDENTIFIER,
    @calidad     VARCHAR(30),
    @desde       DATE,
    @cop_m2      DECIMAL(12, 2),
    @fuente      NVARCHAR(300),
    @planta_num  TINYINT = NULL,
    @producto_id INT = NULL,
    @formato_id  INT = NULL,
    @hasta       DATE = NULL,
    @es_estimado BIT = 1,
    @motivo      NVARCHAR(300),
    @ip_origen   VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20), @id_texto NVARCHAR(400) = N'PreciosProducto';
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'PRECIO_PRODUCTO_GUARDAR', 'PreciosProducto', @id_texto, @ip_origen,
                                      @username OUTPUT, @contexto OUTPUT;

    SET @motivo = LTRIM(RTRIM(ISNULL(@motivo, N'')));
    IF LEN(@motivo) < 10 THROW 50400, N'Escribe el motivo del cambio (al menos 10 caracteres).', 1;
    IF @desde IS NULL OR (@hasta IS NOT NULL AND @hasta < @desde) THROW 50400, N'La vigencia no es valida: indica @desde y que @hasta no sea anterior.', 1;
    SET @fuente = LTRIM(RTRIM(ISNULL(@fuente, N'')));
    IF @fuente = N'' THROW 50400, N'Indica la fuente del valor.', 1;
    IF @cop_m2 IS NULL OR @cop_m2 < 0 THROW 50400, N'El precio en COP/m2 debe ser 0 o mas.', 1;
    IF @planta_num IS NULL
    BEGIN
        IF (SELECT COUNT(*) FROM v2.Plantas WHERE activa = 1) = 1
            SELECT @planta_num = planta_num FROM v2.Plantas WHERE activa = 1;
        ELSE
            THROW 50400, N'Indica la planta: hay mas de una planta activa.', 1;
    END
    ELSE IF NOT EXISTS (SELECT 1 FROM v2.Plantas WHERE planta_num = @planta_num)
        THROW 50400, N'La planta no existe.', 1;
    IF @producto_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.ProduccionProductos WHERE producto_id = @producto_id) THROW 50400, N'El producto no existe.', 1;
    IF @producto_id IS NOT NULL AND EXISTS (SELECT 1 FROM v2.ProduccionProductos WHERE producto_id = @producto_id AND activo = 0) THROW 50400, N'Producto desactivado: activalo en Tablas.', 1;
    IF @formato_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.ProduccionFormatos WHERE formato_id = @formato_id) THROW 50400, N'El formato no existe.', 1;
    IF EXISTS (SELECT 1 FROM v2.Catalogos WHERE catalogo = 'CALIDAD_PRODUCTO' AND codigo = @calidad AND activo = 0)
        THROW 50400, N'La calidad esta desactivada: solo existen PRIMERA y SEGUNDA (la rotura no tiene precio).', 1;
    DECLARE @calidad_id SMALLINT = (SELECT catalogo_id FROM v2.Catalogos WHERE catalogo = 'CALIDAD_PRODUCTO' AND codigo = @calidad AND activo = 1);
    IF @calidad_id IS NULL THROW 50400, N'La calidad no existe en el catalogo CALIDAD_PRODUCTO.', 1;
    SET @es_estimado = ISNULL(@es_estimado, 1);

    BEGIN TRANSACTION;
    DECLARE @ab INT, @ab_desde DATE;
    SELECT @ab = precio_id, @ab_desde = desde FROM v2.PreciosProducto WITH (UPDLOCK, HOLDLOCK)
    WHERE planta_num = @planta_num AND (producto_id = @producto_id OR (producto_id IS NULL AND @producto_id IS NULL))
      AND (formato_id = @formato_id OR (formato_id IS NULL AND @formato_id IS NULL)) AND calidad_catalogo_id = @calidad_id AND hasta IS NULL;
    IF EXISTS (SELECT 1 FROM v2.PreciosProducto x
               WHERE x.planta_num = @planta_num AND (x.producto_id = @producto_id OR (x.producto_id IS NULL AND @producto_id IS NULL))
                 AND (x.formato_id = @formato_id OR (x.formato_id IS NULL AND @formato_id IS NULL)) AND x.calidad_catalogo_id = @calidad_id
                 AND NOT (x.precio_id = ISNULL(@ab, -1) AND @hasta IS NULL AND @desde > @ab_desde)
                 AND x.desde <= ISNULL(@hasta, '9999-12-31') AND ISNULL(x.hasta, '9999-12-31') >= @desde)
        THROW 50409, N'La vigencia se traslapa con otra del mismo concepto.', 1;
    DECLARE @antes NVARCHAR(MAX) = NULL;
    IF @ab IS NOT NULL AND @hasta IS NULL AND @desde > @ab_desde
    BEGIN
        SELECT @antes = (SELECT precio_id, desde, hasta, cop_m2 FROM v2.PreciosProducto WHERE precio_id = @ab FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        UPDATE v2.PreciosProducto SET hasta = DATEADD(DAY, -1, @desde) WHERE precio_id = @ab;
    END
    INSERT INTO v2.PreciosProducto (planta_num, producto_id, formato_id, calidad_catalogo_id, desde, hasta, cop_m2, fuente, es_estimado)
    VALUES (@planta_num, @producto_id, @formato_id, @calidad_id, @desde, @hasta, @cop_m2, @fuente, @es_estimado);
    DECLARE @nuevo_id INT = SCOPE_IDENTITY();
    DECLARE @nuevo NVARCHAR(MAX) = (SELECT @producto_id AS producto_id, @formato_id AS formato_id, @calidad AS calidad, @desde AS desde, @hasta AS hasta, @cop_m2 AS cop_m2,
                                           @fuente AS fuente, @es_estimado AS es_estimado FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'PRECIO_PRODUCTO_GUARDAR', 'PreciosProducto', @id_texto, @antes, @nuevo, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT precio_id, planta_num, producto_id, formato_id, calidad_catalogo_id, desde, hasta, cop_m2, fuente, es_estimado FROM v2.PreciosProducto WHERE precio_id = @nuevo_id;
END
GO
SET NOEXEC OFF;
GO
