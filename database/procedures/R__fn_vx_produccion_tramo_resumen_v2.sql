SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'Solo se aplica en VERTEX_V2.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- ============================================================
-- R__fn_vx_produccion_tramo_resumen_v2.sql  (F07, esquema v2; version de R__fn_vx_produccion_tramo_resumen.sql)
-- ESCRITA, SIN APLICAR. Totales de una corrida (antes tramo), una fila: sellada -> los totales grabados en v2.CorridasLote;
-- abierta -> calculo en vivo con dbo.fn_vx_produccion_tramo_ceros_v2 (piezas del nodo con sensor, m2 = piezas x area, obstruido por pieza,
-- perdida NULL, horas/ah/kwh de los CEROS). Sin cambio de firma (@tramo_id INT) ni de columnas de salida.
-- Requiere R__fn_vx_produccion_tramo_ceros_v2.sql. REVERSA: DROP FUNCTION dbo.fn_vx_produccion_tramo_resumen_v2;
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_produccion_tramo_resumen_v2 (@tramo_id INT)
RETURNS TABLE
AS
RETURN
WITH t AS (
    SELECT tr.tramo_id, tr.area_m2
    FROM v2.CorridasLote tr
    WHERE tr.tramo_id = @tramo_id AND tr.sellado_en IS NULL
),
cajas AS (
    SELECT f.caja_num, f.posicion,
           SUM(f.piezas) AS pz, SUM(f.obs_suma_ms) AS obs, SUM(f.horas) AS horas, SUM(f.ah) AS ah, SUM(f.kwh) AS kwh
    FROM t
    CROSS APPLY dbo.fn_vx_produccion_tramo_ceros_v2(t.tramo_id) f
    GROUP BY f.caja_num, f.posicion
)
SELECT CAST(SUM(c.pz) AS DECIMAL(14, 2))                                              AS piezas_prom,
       CAST(SUM(c.pz) * MAX(t.area_m2) AS DECIMAL(14, 4))                              AS m2_prom,
       CAST(NULL AS DECIMAL(14, 2))                                                    AS perdida,
       CAST(MAX(CASE WHEN c.pz > 0 THEN c.obs / c.pz / 1000.0 END) AS DECIMAL(12, 4))  AS obstruido_s,
       CAST(SUM(c.horas) AS DECIMAL(12, 4))                                            AS horas,
       CAST(SUM(c.ah) AS DECIMAL(14, 4))                                               AS ah,
       CAST(SUM(c.kwh) AS DECIMAL(12, 3))                                              AS kwh
FROM t
LEFT JOIN cajas c ON 1 = 1
GROUP BY t.tramo_id               -- sin corrida abierta: ninguna fila (no una fila de NULL)
UNION ALL
SELECT tr.piezas_prom, tr.m2_prom, tr.perdida, tr.obstruido_s, tr.horas, tr.ah, tr.kwh
FROM v2.CorridasLote tr
WHERE tr.tramo_id = @tramo_id AND tr.sellado_en IS NOT NULL;
GO
SET NOEXEC OFF;
GO
