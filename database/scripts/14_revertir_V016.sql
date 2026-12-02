SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- 14_revertir_V016.sql
-- Quita V016 (retencion y espacio) y sus procedimientos.
-- BORRA los resumenes por hora y las graficas: respaldar antes.
-- Las mediciones ya purgadas NO se recuperan (solo con un respaldo).
-- Ejecutar con un login con escritura.
-- ============================================================
SET NOCOUNT ON;
DROP PROCEDURE IF EXISTS dbo.sp_vx_espacio_obtener;
DROP PROCEDURE IF EXISTS dbo.sp_vx_retencion_umbral_guardar;
DROP PROCEDURE IF EXISTS dbo.sp_vx_compilacion_mensual;
DROP PROCEDURE IF EXISTS dbo.sp_vx_compilacion_datos;
DROP PROCEDURE IF EXISTS dbo.sp_vx_compilaciones_listar;
DROP PROCEDURE IF EXISTS dbo.sp_vx_grafica_guardar;
DROP PROCEDURE IF EXISTS dbo.sp_vx_grafica_obtener;
DROP PROCEDURE IF EXISTS dbo.sp_vx_purga_ejecutar;
DROP TABLE IF EXISTS dbo.GraficasMensuales;
DROP TABLE IF EXISTS dbo.EjecucionesMantenimiento;
DROP TABLE IF EXISTS dbo.CompilacionesMensuales;
DROP TABLE IF EXISTS dbo.ResumenMedicionHora;
DELETE FROM dbo.ConfiguracionSistema WHERE clave = 'retencion_umbral_pct';
DELETE FROM dbo.AuditoriaAcciones WHERE accion IN ('RETENCION_UMBRAL_CAMBIAR', 'COMPILACION_MENSUAL', 'PURGA_MEDICIONES');
PRINT '-- V016 revertida.';
GO
