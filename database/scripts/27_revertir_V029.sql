SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- 27_revertir_V029.sql
-- Quita V029: columna Tomas.guardamotor (pierde sus valores). Las 3 acciones de AuditoriaAcciones se conservan (Auditoria ya las usa).
-- Los procedimientos R__ nuevos o cambiados (toma_configurar, rol_guardar, usuario_area_asignar, nodo_asignar_caja,
-- sonda_asignar, inversor_asignar_toma, caja_activar) se revierten ANTES con su version anterior de git
-- (toma_configurar usa la columna). Ejecutar con un login con escritura.
-- ============================================================
SET NOCOUNT ON;
IF COL_LENGTH('dbo.Tomas', 'guardamotor') IS NOT NULL
    ALTER TABLE dbo.Tomas DROP COLUMN guardamotor;
GO
PRINT '-- V029 revertida.';
GO
