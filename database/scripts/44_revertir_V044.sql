SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- 44_revertir_V044.sql
-- Quita V044: reactiva CALIDAD_PRODUCTO/TERCERA y reabre (hasta = NULL) los precios de TERCERA que V044 cerro (fuente marcada ' [V044]').
-- Procedimientos: volver a las versiones anteriores de sp_vx_precios_producto_sembrar, sp_vx_precio_producto_guardar,
-- sp_vx_produccion_m2_guardar, sp_vx_produccion_lote_accion, sp_vx_produccion_lote_cerrar (copia previa antes de aplicar).
-- Ejecutar con un login con escritura (-E).
-- ============================================================
SET NOCOUNT ON;
SET XACT_ABORT ON;
BEGIN TRANSACTION;
UPDATE p SET hasta = NULL, fuente = LEFT(p.fuente, LEN(p.fuente) - 7)
FROM dbo.PreciosProducto p JOIN dbo.CatalogosValores c ON c.valor_id = p.calidad_valor_id
WHERE c.catalogo = 'CALIDAD_PRODUCTO' AND c.codigo = 'TERCERA' AND p.fuente LIKE N'% [[]V044]';
UPDATE dbo.CatalogosValores SET activo = 1 WHERE catalogo = 'CALIDAD_PRODUCTO' AND codigo = 'TERCERA';
IF OBJECT_ID('dbo.schema_migrations', 'U') IS NOT NULL
    DELETE FROM dbo.schema_migrations WHERE version = 'V044';
COMMIT TRANSACTION;
GO
PRINT '-- V044 revertida.';
