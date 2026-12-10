SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- 36_revertir_V036.sql
-- Quita V036: borra el indice UQ_Cajas_sensor_piezas, la restriccion DF_Cajas_sensor_piezas y la columna CajasInversores.es_sensor_piezas.
-- Despues hay que reinstalar las versiones ANTERIORES (git checkout) de R__fn_vx_produccion_tramo_ceros, R__fn_vx_produccion_tramo_resumen,
-- R__fn_vx_produccion_tramo_cajas, R__sp_vx_produccion_corte_mes y R__sp_vx_produccion_horas_confirmar (las nuevas leen la columna).
-- Ejecutar con un login con escritura. Idempotente.
-- ============================================================
SET NOCOUNT ON;
GO
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UQ_Cajas_sensor_piezas' AND object_id = OBJECT_ID('dbo.CajasInversores'))
    DROP INDEX UQ_Cajas_sensor_piezas ON dbo.CajasInversores;
GO
IF EXISTS (SELECT 1 FROM sys.default_constraints WHERE name = 'DF_Cajas_sensor_piezas')
    ALTER TABLE dbo.CajasInversores DROP CONSTRAINT DF_Cajas_sensor_piezas;
GO
IF COL_LENGTH('dbo.CajasInversores', 'es_sensor_piezas') IS NOT NULL
    ALTER TABLE dbo.CajasInversores DROP COLUMN es_sensor_piezas;
GO
PRINT '++ V036 revertida.';
GO
