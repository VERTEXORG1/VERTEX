SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- V044__calidad_tercera_desactivada.sql   (10/12/2026)
-- Decision del usuario: la calidad TERCERA no existe; solo PRIMERA, SEGUNDA y ROTURA (perdida).
--   * CatalogosValores CALIDAD_PRODUCTO / TERCERA -> activo = 0 (no se borra: hay FK desde PreciosProducto).
--   * El precio vigente de TERCERA en PreciosProducto se cierra (hasta = 10/12/2026, fecha de la decision; fuente marcada ' [V044]'; no se borran filas).
--   * Las columnas m2_tercera de las tablas se quedan (sin uso).
-- Procedimientos ajustados (R__, no estan en esta migracion): sp_vx_precios_producto_sembrar (ya no siembra TERCERA),
--   sp_vx_precio_producto_guardar (rechaza calidad inactiva), sp_vx_produccion_m2_guardar, sp_vx_produccion_lote_accion y
--   sp_vx_produccion_lote_cerrar (rechazan m2 tercera > 0 con 50400).
-- Idempotente y en transaccion. Reversa: scripts/44_revertir_V044.sql.
-- ============================================================
SET NOCOUNT ON;
SET XACT_ABORT ON;
BEGIN TRANSACTION;

IF EXISTS (SELECT 1 FROM dbo.CatalogosValores WHERE catalogo = 'CALIDAD_PRODUCTO' AND codigo = 'TERCERA' AND activo = 1)
BEGIN
    UPDATE dbo.CatalogosValores SET activo = 0 WHERE catalogo = 'CALIDAD_PRODUCTO' AND codigo = 'TERCERA';
    PRINT '++ CALIDAD_PRODUCTO/TERCERA desactivada.';
END

IF EXISTS (SELECT 1 FROM dbo.PreciosProducto p JOIN dbo.CatalogosValores c ON c.valor_id = p.calidad_valor_id
           WHERE c.catalogo = 'CALIDAD_PRODUCTO' AND c.codigo = 'TERCERA' AND p.hasta IS NULL)
BEGIN
    -- Se cierra en la fecha de la decision (10/12/2026); hasta debe ser > desde (los verificadores exigen rango estricto).
    -- La marca ' [V044]' en fuente permite a la reversa reabrir solo estas filas.
    UPDATE p SET hasta = CASE WHEN p.desde < '2026-12-10' THEN CAST('2026-12-10' AS DATE) ELSE DATEADD(DAY, 1, p.desde) END,
                 fuente = LEFT(p.fuente, 293) + N' [V044]'
    FROM dbo.PreciosProducto p JOIN dbo.CatalogosValores c ON c.valor_id = p.calidad_valor_id
    WHERE c.catalogo = 'CALIDAD_PRODUCTO' AND c.codigo = 'TERCERA' AND p.hasta IS NULL;
    PRINT '++ Precios vigentes de TERCERA cerrados (hasta = 10/12/2026).';
END

COMMIT TRANSACTION;
GO
PRINT '-- V044 lista.';
GO
