SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_precios_producto_sembrar.sql  (F07 / S2 etapa 3, V028)
-- Siembra los precios de PRIMERA, SEGUNDA y TERCERA por cada producto x formato que ya existe en ProduccionLotes y aun no tiene
-- precio vigente general (planta NULL). Es la semilla de V028 hecha procedimiento: V028 no inserta precios en una base vacia
-- (no hay lotes) y no se vuelve a ejecutar; el minado y el programa mensual la llaman cuando aparecen productos o formatos nuevos.
-- Solo ADMINISTRADOR (50403). @desde por defecto 2026-07-01; @motivo obligatorio (10 a 300).
-- Reglas del papel (precio de lista de la tienda oficial, sin IVA, es_estimado = 1): PRIMERA por formato (30x60 46.500; 60x60 48.000;
-- 31x101 65.500; 58x118 70.900; 19 o 29 x118 78.700; otro formato = mediana 55.700), SEGUNDA = PRIMERA -5 %, TERCERA = 0 con fuente
-- 'PENDIENTE' (0 = sin precio: el usuario aun no dio la regla; vw_CostoOportunidad solo usa PRIMERA). Los precios se editan despues
-- con sp_vx_precio_producto_guardar (nunca se borran).
-- Audita PRECIO_PRODUCTO_GUARDAR. Devuelve 1 fila: sembrados (filas nuevas).
-- Re-ejecutable (idempotente). Requiere V028.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_precios_producto_sembrar
    @actor_id  UNIQUEIDENTIFIER,
    @motivo    NVARCHAR(300),
    @desde     DATE = '2026-07-01',
    @ip_origen VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = N'semilla';
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'PRECIO_PRODUCTO_GUARDAR', 'PreciosProducto', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    SET @motivo = LTRIM(RTRIM(ISNULL(@motivo, N'')));
    IF LEN(@motivo) < 10 THROW 50400, N'Escribe el motivo del cambio (al menos 10 caracteres).', 1;
    IF @desde IS NULL THROW 50400, N'Indica desde cuando rigen los precios.', 1;

    BEGIN TRANSACTION;
    ;WITH base (ancho, largo, primera) AS (
        SELECT * FROM (VALUES (30, 60, 46500), (60, 60, 48000), (31, 101, 65500), (58, 118, 70900), (19, 118, 78700), (29, 118, 78700)) v (a, l, p)
    ),
    pares AS (
        SELECT DISTINCT l.producto_id, l.formato_id, f.ancho_cm, f.largo_cm
        FROM dbo.ProduccionLotes l JOIN dbo.ProduccionFormatos f ON f.formato_id = l.formato_id
    ),
    precios AS (
        SELECT pa.producto_id, pa.formato_id, ISNULL(b.primera, 55700) AS primera
        FROM pares pa LEFT JOIN base b ON b.ancho = pa.ancho_cm AND b.largo = pa.largo_cm
    )
    INSERT INTO dbo.PreciosProducto (planta_id, producto_id, formato_id, calidad_valor_id, desde, hasta, cop_m2, fuente, es_estimado)
    SELECT NULL, pr.producto_id, pr.formato_id, cv.valor_id, @desde, NULL,
           CASE cv.codigo WHEN 'PRIMERA' THEN pr.primera WHEN 'SEGUNDA' THEN ROUND(pr.primera * 0.95, 0) ELSE 0 END,
           CASE cv.codigo WHEN 'TERCERA' THEN N'PENDIENTE: la regla de tercera no esta dada; 0 = sin precio'
                ELSE N'sintesis_energia_y_precio_m2 - tienda oficial, leido 03/12/2026 (sin IVA; precio de lista, no de fabrica)' END,
           1
    FROM precios pr
    JOIN dbo.CatalogosValores cv ON cv.catalogo = 'CALIDAD_PRODUCTO' AND cv.codigo IN ('PRIMERA', 'SEGUNDA', 'TERCERA')
    WHERE NOT EXISTS (SELECT 1 FROM dbo.PreciosProducto x
                      WHERE x.planta_id IS NULL AND x.producto_id = pr.producto_id AND x.formato_id = pr.formato_id
                        AND x.calidad_valor_id = cv.valor_id AND x.hasta IS NULL);
    DECLARE @n INT = @@ROWCOUNT;
    IF @n > 0
    BEGIN
        DECLARE @nuevo NVARCHAR(MAX) = (SELECT @n AS sembrados, @desde AS desde FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'PRECIO_PRODUCTO_GUARDAR', 'PreciosProducto', @id_texto, NULL, @nuevo, @motivo, @ip_origen;
    END
    COMMIT TRANSACTION;
    SELECT @n AS sembrados;
END
GO
