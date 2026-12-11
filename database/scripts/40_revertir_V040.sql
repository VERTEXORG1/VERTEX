SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- 40_revertir_V040.sql
-- Quita V040 (detector de relevos incremental): borra la marca de agua y el margen de ConfiguracionSistema.
-- procedimiento: devolver sp_vx_cambios_estado_detectar a su version de git (V039, sin @completo/@hasta); sin la marca el nuevo ya recorre todo.
-- Ejecutar con un login con escritura (-E).
-- ============================================================
SET NOCOUNT ON;
DELETE FROM dbo.ConfiguracionSistema WHERE clave IN ('DETECTOR_RELEVOS_HASTA', 'DETECTOR_RELEVOS_MARGEN_MIN');
GO
IF OBJECT_ID('dbo.schema_migrations', 'U') IS NOT NULL
    DELETE FROM dbo.schema_migrations WHERE version = 'V040';
PRINT '-- V040 revertida.';
