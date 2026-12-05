SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- 18_revertir_V020.sql
-- Deja la base como estaba antes de V020 (lecturas por toma y por nodo cada 5 min).
-- BORRA LecturasInversor5min, LecturasInversorExtra y LecturasNodo5min con todo su contenido (el minado): respaldar antes.
-- Quita RegistrosOriginales.payload_comprimido (el JSON comprimido se pierde). Los procedimientos que lean estas
-- tablas o vw_MedicionesUnificadas vuelven a su version de git. Re-ejecutable.
-- ============================================================
SET NOCOUNT ON;
GO

DROP VIEW IF EXISTS dbo.vw_MedicionesUnificadas;
DROP VIEW IF EXISTS dbo.vw_LecturasInversor;
GO
DROP TRIGGER IF EXISTS dbo.TR_LectInv_EstadoPendiente;
GO
DROP TABLE IF EXISTS dbo.LecturasInversorExtra;
DROP TABLE IF EXISTS dbo.LecturasNodo5min;
DROP TABLE IF EXISTS dbo.LecturasInversor5min;
GO
IF COL_LENGTH('dbo.RegistrosOriginales', 'payload_comprimido') IS NOT NULL
    ALTER TABLE dbo.RegistrosOriginales DROP COLUMN payload_comprimido;
GO

DELETE FROM dbo.schema_migrations WHERE version = 'V020';
PRINT '-- V020 revertida.';
GO
