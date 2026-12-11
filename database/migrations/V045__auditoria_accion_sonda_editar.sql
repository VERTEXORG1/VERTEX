SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- V045__auditoria_accion_sonda_editar.sql   (2c-5)
-- Registra la accion de auditoria SONDA_EDITAR (categoria SONDA, area PLA) en dbo.AuditoriaAcciones, para el
-- procedimiento nuevo sp_vx_sonda_editar (R__, no esta en esta migracion). Idempotente. Reversa: scripts/45_revertir_V045.sql.
-- ============================================================
SET NOCOUNT ON;
SET XACT_ABORT ON;
BEGIN TRANSACTION;

IF OBJECT_ID('dbo.AuditoriaAcciones', 'U') IS NOT NULL
   AND NOT EXISTS (SELECT 1 FROM dbo.AuditoriaAcciones WHERE accion = 'SONDA_EDITAR')
BEGIN
    INSERT INTO dbo.AuditoriaAcciones (accion, categoria, area, origen) VALUES ('SONDA_EDITAR', 'SONDA', 'PLA', 'MANUAL');
    PRINT '++ AuditoriaAcciones: SONDA_EDITAR.';
END

COMMIT TRANSACTION;
GO
PRINT '-- V045 lista.';
GO
