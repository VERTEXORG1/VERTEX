SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- V036__sensor_piezas_fin_de_linea.sql   (F07 / S3, regla del usuario 10/12/2026)
-- Solo el nodo del FINAL de la linea (el de su ultima caja) tiene sensor de piezas. Esta migracion lo marca en la caja:
--   1) CajasInversores.es_sensor_piezas BIT NOT NULL DEFAULT 0 (la caja cuyo nodo lleva el sensor de piezas y de obstruido).
--   2) Indice unico filtrado UQ_Cajas_sensor_piezas (linea_id) WHERE es_sensor_piezas = 1: a lo sumo UNA por linea.
--   3) Marca la ULTIMA caja de cada linea que aun no tenga ninguna marcada: la de mayor posicion (orden de la caja dentro de la linea)
--      entre las activas. Idempotente: no toca una linea que ya tiene su sensor marcado.
-- Los procedimientos de produccion (fn_vx_produccion_tramo_ceros, sp_vx_produccion_corte_mes, resumen) se instalan despues con
-- CREATE OR ALTER: piezas y obstruido salen SOLO de la caja marcada, para la linea/lote, no repartidas por CERO.
-- Reversa: scripts/36_revertir_V036.sql. Requiere V012 (CajasInversores) y V017 (linea_id).
-- ============================================================

IF COL_LENGTH('dbo.CajasInversores', 'es_sensor_piezas') IS NULL
    ALTER TABLE dbo.CajasInversores ADD es_sensor_piezas BIT NOT NULL
        CONSTRAINT DF_Cajas_sensor_piezas DEFAULT (0) WITH VALUES;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UQ_Cajas_sensor_piezas' AND object_id = OBJECT_ID('dbo.CajasInversores'))
    EXEC (N'CREATE UNIQUE NONCLUSTERED INDEX UQ_Cajas_sensor_piezas ON dbo.CajasInversores (linea_id) WHERE es_sensor_piezas = 1;');
GO

-- Ultima caja (mayor posicion, activa) de cada linea sin sensor marcado
;WITH ult AS (
    SELECT c.caja_id, c.linea_id,
           ROW_NUMBER() OVER (PARTITION BY c.linea_id ORDER BY c.posicion DESC, c.caja_num DESC) AS rn
    FROM dbo.CajasInversores c
    WHERE c.linea_id IS NOT NULL AND c.activa = 1
      AND NOT EXISTS (SELECT 1 FROM dbo.CajasInversores s WHERE s.linea_id = c.linea_id AND s.es_sensor_piezas = 1)
)
UPDATE c SET es_sensor_piezas = 1, actualizada_en = SYSUTCDATETIME()
FROM dbo.CajasInversores c
JOIN ult ON ult.caja_id = c.caja_id AND ult.rn = 1;
PRINT CONCAT('++ V036: cajas con sensor de piezas marcadas ahora: ', @@ROWCOUNT);
GO
