SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- 45_revertir_V045.sql
-- Quita V045: borra SONDA_EDITAR de AuditoriaAcciones. Antes: DROP PROCEDURE dbo.sp_vx_sonda_editar (y, si se quiere,
-- volver sp_vx_sonda_registrar a su version sin @motivo, sp_vx_umbral_inversor_guardar a @usuario_id y sp_vx_inversor_registrar a la anterior).
-- ============================================================
SET NOCOUNT ON;
SET XACT_ABORT ON;
BEGIN TRANSACTION;
IF OBJECT_ID('dbo.sp_vx_sonda_editar', 'P') IS NOT NULL DROP PROCEDURE dbo.sp_vx_sonda_editar;
IF OBJECT_ID('dbo.AuditoriaAcciones', 'U') IS NOT NULL DELETE FROM dbo.AuditoriaAcciones WHERE accion = 'SONDA_EDITAR';
IF OBJECT_ID('dbo.schema_migrations', 'U') IS NOT NULL DELETE FROM dbo.schema_migrations WHERE version = 'V045';
COMMIT TRANSACTION;
GO
PRINT '-- V045 revertida.';
