SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- 22_revertir_V024.sql
-- Quita V024 (lugares, ubicacion de activos, balizas y postura).
-- BORRA Lugares, UbicacionesActivo, Balizas, AsignacionBalizaEquipo, EventosPostura y Nodos.lugar_id: respaldar antes.
-- NO borra los valores TIPO_LUGAR de CatalogosValores (pertenecen a V017).
-- Si V025 ya apunta a Lugares, revertir V025 primero.
-- Procedimientos sp_vx_lugar_guardar y sp_vx_equipo_mover: quitarlos si ya existen.
-- Ejecutar con un login con escritura (-E).
-- ============================================================
SET NOCOUNT ON;
DROP PROCEDURE IF EXISTS dbo.sp_vx_lugar_guardar;
DROP PROCEDURE IF EXISTS dbo.sp_vx_equipo_mover;
DROP VIEW IF EXISTS dbo.vw_EquipoLugarVigente;
DROP VIEW IF EXISTS dbo.ZonasPlanta;
DROP VIEW IF EXISTS dbo.UbicacionesEquipo;

IF EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_Nodos_lugar') ALTER TABLE dbo.Nodos DROP CONSTRAINT FK_Nodos_lugar;
IF COL_LENGTH('dbo.Nodos', 'lugar_id') IS NOT NULL ALTER TABLE dbo.Nodos DROP COLUMN lugar_id;

DROP TABLE IF EXISTS dbo.EventosPostura;
DROP TABLE IF EXISTS dbo.AsignacionBalizaEquipo;
DROP TABLE IF EXISTS dbo.Balizas;
DROP TABLE IF EXISTS dbo.UbicacionesActivo;
DROP TABLE IF EXISTS dbo.Lugares;
IF OBJECT_ID('dbo.schema_migrations', 'U') IS NOT NULL
    -- [S2] etapa 3: quita las acciones de auditoria agregadas por esta migracion
IF OBJECT_ID('dbo.AuditoriaAcciones', 'U') IS NOT NULL DELETE FROM dbo.AuditoriaAcciones WHERE accion IN ('LUGAR_GUARDAR','EQUIPO_MOVER','BALIZA_GUARDAR','BALIZA_ASIGNAR','POSTURA_REGISTRAR');
GO

DELETE FROM dbo.schema_migrations WHERE version = 'V024';
PRINT '-- V024 revertida.';
GO
