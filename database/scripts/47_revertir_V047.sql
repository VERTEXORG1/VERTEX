SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- 47_revertir_V047.sql
-- Quita V047: borra el DEFAULT DF_ProdProductos_activo y la columna dbo.ProduccionProductos.activo (se pierde la baja logica).
-- ORDEN OBLIGATORIO: antes de correr este guion hay que aplicar la version anterior (sin @activo) de
-- procedures/R__sp_vx_producto_guardar.sql (git); si no, el procedimiento queda apuntando a una columna que ya no existe.
-- ============================================================
SET NOCOUNT ON;
SET XACT_ABORT ON;
BEGIN TRANSACTION;
IF COL_LENGTH('dbo.ProduccionProductos', 'activo') IS NOT NULL
BEGIN
    IF EXISTS (SELECT 1 FROM sys.default_constraints WHERE name = 'DF_ProdProductos_activo' AND parent_object_id = OBJECT_ID('dbo.ProduccionProductos'))
        ALTER TABLE dbo.ProduccionProductos DROP CONSTRAINT DF_ProdProductos_activo;
    EXEC (N'ALTER TABLE dbo.ProduccionProductos DROP COLUMN activo;');
END
IF OBJECT_ID('dbo.schema_migrations', 'U') IS NOT NULL DELETE FROM dbo.schema_migrations WHERE version = 'V047';
COMMIT TRANSACTION;
GO
PRINT '-- V047 revertida.';
GO
