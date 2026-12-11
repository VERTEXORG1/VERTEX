SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_precio_producto_guardar.sql  (F07 / S2 etapa 3, V028)
-- Guarda el precio de venta del m2 (sin IVA) por producto x formato x calidad con vigencia (Energia > Precios; el minado tambien
-- siembra los precios por aqui o con sp_vx_precios_producto_sembrar). NULL en producto o formato = valor general.
--   @planta_id NULL = general; @producto_id, @formato_id (NULL o existentes, 50400); @calidad 'PRIMERA' | 'SEGUNDA'
--   (catalogo CALIDAD_PRODUCTO; [V044] TERCERA esta desactivada: se rechaza con 50400); @cop_m2 >= 0; @desde, @hasta; @fuente; @es_estimado (1 = estimado, por defecto).
-- Vigencias: la tabla NUNCA se borra ni se sobrescribe. Un valor nuevo con @desde posterior al vigente (hasta NULL) lo cierra el dia
-- anterior (hasta = @desde - 1) y queda abierto; con @hasta se puede cargar un tramo ya cerrado (historia). Un tramo que se traslape
-- con otro de la misma clave da 50409. El valor mas especifico (de la planta) gana al general (planta_id NULL) al consultarlo.
-- Solo ADMINISTRADOR (50403). @motivo obligatorio (10 a 300). Audita PRECIO_PRODUCTO_GUARDAR.
-- Re-ejecutable. Requiere V028.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_precio_producto_guardar
    @actor_id UNIQUEIDENTIFIER,
    @calidad  VARCHAR(30),
    @desde    DATE,
    @cop_m2   DECIMAL(12, 2),
    @fuente   NVARCHAR(300),
    @planta_id UNIQUEIDENTIFIER = NULL,
    @producto_id INT = NULL,
    @formato_id INT = NULL,
    @hasta    DATE = NULL,
    @es_estimado BIT = 1,
    @motivo   NVARCHAR(300),
    @ip_origen VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = N'PreciosProducto';
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'PRECIO_PRODUCTO_GUARDAR', 'PreciosProducto', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    SET @motivo = LTRIM(RTRIM(ISNULL(@motivo, N'')));
    IF LEN(@motivo) < 10 THROW 50400, N'Escribe el motivo del cambio (al menos 10 caracteres).', 1;
    IF @desde IS NULL OR (@hasta IS NOT NULL AND @hasta < @desde) THROW 50400, N'La vigencia no es valida: indica @desde y que @hasta no sea anterior.', 1;
    SET @fuente = LTRIM(RTRIM(ISNULL(@fuente, N'')));
    IF @fuente = N'' THROW 50400, N'Indica la fuente del valor.', 1;
    IF @cop_m2 IS NULL OR @cop_m2 < 0 THROW 50400, N'El precio en COP/m2 debe ser 0 o mas.', 1;
    IF @planta_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.Plantas WHERE planta_id = @planta_id) THROW 50400, N'La planta no existe.', 1;
    IF @producto_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.ProduccionProductos WHERE producto_id = @producto_id) THROW 50400, N'El producto no existe.', 1;
    IF @producto_id IS NOT NULL AND EXISTS (SELECT 1 FROM dbo.ProduccionProductos WHERE producto_id = @producto_id AND activo = 0) THROW 50400, N'Producto desactivado: activalo en Tablas.', 1;
    IF @formato_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.ProduccionFormatos WHERE formato_id = @formato_id) THROW 50400, N'El formato no existe.', 1;
    IF EXISTS (SELECT 1 FROM dbo.CatalogosValores WHERE catalogo = 'CALIDAD_PRODUCTO' AND codigo = @calidad AND activo = 0)
        THROW 50400, N'La calidad esta desactivada: solo existen PRIMERA y SEGUNDA (la rotura no tiene precio).', 1;
    DECLARE @calidad_id SMALLINT = (SELECT valor_id FROM dbo.CatalogosValores WHERE catalogo = 'CALIDAD_PRODUCTO' AND codigo = @calidad AND activo = 1);
    IF @calidad_id IS NULL THROW 50400, N'La calidad no existe en el catalogo CALIDAD_PRODUCTO.', 1;
    SET @es_estimado = ISNULL(@es_estimado, 1);

    BEGIN TRANSACTION;
    DECLARE @ab INT, @ab_desde DATE;
    SELECT @ab = precio_id, @ab_desde = desde FROM dbo.PreciosProducto WITH (UPDLOCK, HOLDLOCK) WHERE (planta_id = @planta_id OR (planta_id IS NULL AND @planta_id IS NULL)) AND (producto_id = @producto_id OR (producto_id IS NULL AND @producto_id IS NULL)) AND (formato_id = @formato_id OR (formato_id IS NULL AND @formato_id IS NULL)) AND calidad_valor_id = @calidad_id AND hasta IS NULL;
    IF EXISTS (SELECT 1 FROM dbo.PreciosProducto x
               WHERE (x.planta_id = @planta_id OR (x.planta_id IS NULL AND @planta_id IS NULL)) AND (x.producto_id = @producto_id OR (x.producto_id IS NULL AND @producto_id IS NULL)) AND (x.formato_id = @formato_id OR (x.formato_id IS NULL AND @formato_id IS NULL)) AND x.calidad_valor_id = @calidad_id AND NOT (x.precio_id = ISNULL(@ab, -1) AND @hasta IS NULL AND @desde > @ab_desde)
                 AND x.desde <= ISNULL(@hasta, '9999-12-31') AND ISNULL(x.hasta, '9999-12-31') >= @desde)
        THROW 50409, N'La vigencia se traslapa con otra del mismo concepto.', 1;
    DECLARE @antes NVARCHAR(MAX) = NULL;
    IF @ab IS NOT NULL AND @hasta IS NULL AND @desde > @ab_desde
    BEGIN
        SELECT @antes = (SELECT precio_id, desde, hasta, cop_m2 FROM dbo.PreciosProducto WHERE precio_id = @ab FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        UPDATE dbo.PreciosProducto SET hasta = DATEADD(DAY, -1, @desde) WHERE precio_id = @ab;
    END
    INSERT INTO dbo.PreciosProducto (planta_id, producto_id, formato_id, calidad_valor_id, desde, hasta, cop_m2, fuente, es_estimado) VALUES (@planta_id, @producto_id, @formato_id, @calidad_id, @desde, @hasta, @cop_m2, @fuente, @es_estimado);
    DECLARE @nuevo_id INT = SCOPE_IDENTITY();
    DECLARE @nuevo NVARCHAR(MAX) = (SELECT @producto_id AS producto_id, @formato_id AS formato_id, @calidad AS calidad, @desde AS desde, @hasta AS hasta, @cop_m2 AS cop_m2, @fuente AS fuente, @es_estimado AS es_estimado FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'PRECIO_PRODUCTO_GUARDAR', 'PreciosProducto', @id_texto, @antes, @nuevo, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT precio_id AS precio_id, planta_id, producto_id, formato_id, calidad_valor_id, desde, hasta, cop_m2, fuente, es_estimado FROM dbo.PreciosProducto WHERE precio_id = @nuevo_id;
END
GO
