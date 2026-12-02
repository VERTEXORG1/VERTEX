SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- 13_revertir_V015.sql
-- Quita V015 (programa de produccion) y sus procedimientos y funciones.
-- BORRA los lotes, tramos y m2 grabados: respaldar antes.
-- Las variables del sensor solo se quitan si no tienen mediciones.
-- Ejecutar con un login con escritura.
-- ============================================================
SET NOCOUNT ON;
DROP PROCEDURE IF EXISTS dbo.sp_vx_actor_produccion_verificar;
DROP PROCEDURE IF EXISTS dbo.sp_vx_produccion_lotes_listar;
DROP PROCEDURE IF EXISTS dbo.sp_vx_produccion_lote_detalle;
DROP PROCEDURE IF EXISTS dbo.sp_vx_produccion_lote_accion;
DROP PROCEDURE IF EXISTS dbo.sp_vx_produccion_horas_confirmar;
DROP PROCEDURE IF EXISTS dbo.sp_vx_produccion_m2_guardar;
DROP PROCEDURE IF EXISTS dbo.sp_vx_produccion_programa_cargar;
DROP PROCEDURE IF EXISTS dbo.sp_vx_produccion_config_leer;
DROP PROCEDURE IF EXISTS dbo.sp_vx_produccion_config_cambiar;
DROP FUNCTION IF EXISTS dbo.fn_vx_produccion_tramo_resumen;
DROP FUNCTION IF EXISTS dbo.fn_vx_produccion_tramo_cajas;
DROP FUNCTION IF EXISTS dbo.fn_vx_produccion_tramo_ceros;
DROP TRIGGER IF EXISTS dbo.TR_ProdTrM2_solo_insertar;
DROP TRIGGER IF EXISTS dbo.TR_ProdTrCajas_solo_insertar;
DROP TRIGGER IF EXISTS dbo.TR_ProdTramos_inalterable;
DROP TRIGGER IF EXISTS dbo.TR_ProdTramos_no_borrar;
DROP TRIGGER IF EXISTS dbo.TR_ProdLotes_no_borrar;
DROP TABLE IF EXISTS dbo.ProduccionTramoM2;
DROP TABLE IF EXISTS dbo.ProduccionTramoCajas;
DROP TABLE IF EXISTS dbo.ProduccionTramos;
DROP TABLE IF EXISTS dbo.ProduccionLotes;
DROP TABLE IF EXISTS dbo.ProduccionLoteConsecutivo;
DROP TABLE IF EXISTS dbo.ProduccionFormatos;
DROP TABLE IF EXISTS dbo.ProduccionProductos;
DELETE FROM dbo.ConfiguracionSistema
WHERE clave IN ('PROD_ESPERA_PAQUETE_MIN', 'PROD_FORMATO_TOLERANCIA_PCT', 'PROD_FORMATO_PAQUETES', 'PROD_HUECO_MAX_MIN');
DELETE v FROM dbo.Variables v
WHERE v.codigo IN ('PIEZAS', 'OBS_SUMA_MS', 'OBS_MIN_MS', 'OBS_MAX_MS', 'ACTIVO_MS')
  AND NOT EXISTS (SELECT 1 FROM dbo.Mediciones m WHERE m.variable_id = v.variable_id)
  AND NOT EXISTS (SELECT 1 FROM dbo.Sensores s WHERE s.variable_id = v.variable_id);
-- Las filas de Auditoria con estas acciones se conservan (historial); solo se quita el catalogo
DELETE FROM dbo.AuditoriaAcciones WHERE accion LIKE 'PROD[_]%';
PRINT '-- V015 revertida.';
GO
