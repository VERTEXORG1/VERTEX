SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- 12_revertir_V014.sql
-- Quita V014 (clasificacion de la auditoria): procedimiento de listado, trigger,
-- catalogo, CHECKs y columnas.
-- BORRA lo guardado en Auditoria.origen/motivo/area/categoria: respaldar antes.
-- Antes de ejecutarlo, volver a la version anterior de R__sp_vx_planta_auditar.sql
-- (sin motivo), porque deja de existir la columna Auditoria.motivo.
-- Ejecutar con un login con escritura.
-- ============================================================
SET NOCOUNT ON;
GO
DROP PROCEDURE IF EXISTS dbo.sp_vx_auditoria_listar;
DROP TRIGGER IF EXISTS dbo.TR_Auditoria_clasificar;
DROP TABLE IF EXISTS dbo.AuditoriaAcciones;
GO
IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_Audit_origen' AND parent_object_id = OBJECT_ID('dbo.Auditoria'))
    ALTER TABLE dbo.Auditoria DROP CONSTRAINT CK_Audit_origen;
IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_Audit_area' AND parent_object_id = OBJECT_ID('dbo.Auditoria'))
    ALTER TABLE dbo.Auditoria DROP CONSTRAINT CK_Audit_area;
GO
IF COL_LENGTH('dbo.Auditoria', 'origen') IS NOT NULL    ALTER TABLE dbo.Auditoria DROP COLUMN origen;
GO
IF COL_LENGTH('dbo.Auditoria', 'motivo') IS NOT NULL    ALTER TABLE dbo.Auditoria DROP COLUMN motivo;
GO
IF COL_LENGTH('dbo.Auditoria', 'area') IS NOT NULL      ALTER TABLE dbo.Auditoria DROP COLUMN area;
GO
IF COL_LENGTH('dbo.Auditoria', 'categoria') IS NOT NULL ALTER TABLE dbo.Auditoria DROP COLUMN categoria;
GO
PRINT '-- V014 revertida.';
GO
