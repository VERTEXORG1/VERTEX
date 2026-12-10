SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__fn_vx_produccion_tramo_resumen.sql
-- Totales de un tramo (V015, ampliado en V026), una fila:
--   tramo sellado -> los totales grabados en ProduccionTramos;
--   tramo abierto -> calculo en vivo con estas reglas (E6_requisitos 8b):
--     piezas_prom  [V037] piezas del NODO del final de la linea (unica caja con sensor, CajasInversores.es_sensor_piezas; LecturasPiezasNodo, aunque su CERO este apagado); NULL sin datos
--     m2_prom      piezas_prom x area del formato del tramo
--     obstruido_s  obs_suma_ms / piezas / 1000 de esa misma caja
--     perdida      [V036] NULL (sin sensor en la primera caja no hay diferencia primera - ultima)
--     horas, ah    suma de los CEROS
--     kwh          [S2, V026] suma de los CEROS desde la tabla ancha (energia_wh / 1000), al final
-- Sin datos del sensor: piezas, m2, obstruido y perdida en NULL.
-- Re-ejecutable. Requiere V015, V026, V037 y fn_vx_produccion_tramo_ceros.
-- ============================================================

CREATE OR ALTER FUNCTION dbo.fn_vx_produccion_tramo_resumen (@tramo_id INT)
RETURNS TABLE
AS
RETURN
WITH t AS (
    SELECT tr.tramo_id, tr.area_m2
    FROM dbo.ProduccionTramos tr
    WHERE tr.tramo_id = @tramo_id AND tr.sellado_en IS NULL
),
cajas AS (
    SELECT f.caja_id, f.posicion,
           SUM(f.piezas) AS pz, SUM(f.obs_suma_ms) AS obs, SUM(f.horas) AS horas, SUM(f.ah) AS ah, SUM(f.kwh) AS kwh
    FROM t
    CROSS APPLY dbo.fn_vx_produccion_tramo_ceros(t.tramo_id) f
    GROUP BY f.caja_id, f.posicion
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
GROUP BY t.tramo_id               -- sin tramo abierto: ninguna fila (no una fila de NULL)
UNION ALL
SELECT tr.piezas_prom, tr.m2_prom, tr.perdida, tr.obstruido_s, tr.horas, tr.ah, tr.kwh
FROM dbo.ProduccionTramos tr
WHERE tr.tramo_id = @tramo_id AND tr.sellado_en IS NOT NULL;
GO
