SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- V047__producto_activo.sql   (F07, mejora 22)
-- Baja logica de productos: dbo.ProduccionProductos.activo BIT NOT NULL DEFAULT 1 (CONSTRAINT DF_ProdProductos_activo).
-- Los productos existentes quedan activos. Lo usa sp_vx_producto_guardar (@activo, R__, no esta en esta migracion).
-- Idempotente. Como V045/V046, NO inserta en schema_migrations (solo la reversa borra su fila, por si existe).
-- Reversa: scripts/47_revertir_V047.sql (antes, aplicar la version anterior de R__sp_vx_producto_guardar.sql desde git).
-- ============================================================
SET NOCOUNT ON;
SET XACT_ABORT ON;
BEGIN TRANSACTION;

IF OBJECT_ID('dbo.ProduccionProductos', 'U') IS NOT NULL
   AND COL_LENGTH('dbo.ProduccionProductos', 'activo') IS NULL
BEGIN
    EXEC (N'ALTER TABLE dbo.ProduccionProductos ADD activo BIT NOT NULL CONSTRAINT DF_ProdProductos_activo DEFAULT 1;');
    PRINT '++ ProduccionProductos.activo (DEFAULT 1).';
END

COMMIT TRANSACTION;
GO
PRINT '-- V047 lista.';
GO
