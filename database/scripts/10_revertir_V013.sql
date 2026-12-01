SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- 10_revertir_V013.sql
-- Quita V013 (cambios de estado y cortes de energia) y sus procedimientos.
-- BORRA el historial de avisos: respaldar antes. Ejecutar con un login con escritura.
-- ============================================================
SET NOCOUNT ON;
DROP PROCEDURE IF EXISTS dbo.sp_vx_cambios_estado_detectar;
DROP PROCEDURE IF EXISTS dbo.sp_vx_cambios_estado_listar;
DROP PROCEDURE IF EXISTS dbo.sp_vx_cambio_estado_clasificar;
DROP TRIGGER IF EXISTS dbo.TR_CambEst_no_borrar;
DROP TRIGGER IF EXISTS dbo.TR_Cortes_no_borrar;
DROP TABLE IF EXISTS dbo.CambiosEstado;
DROP TABLE IF EXISTS dbo.CortesEnergia;
DELETE FROM dbo.ConfiguracionSistema WHERE clave IN ('CAMBIO_ESTADO_SIN_DATOS_MIN', 'CORTES_REVISADO_HASTA');
PRINT '-- V013 revertida.';
GO
