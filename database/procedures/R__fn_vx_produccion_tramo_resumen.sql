SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__fn_vx_produccion_tramo_resumen.sql
-- Totales de un tramo (V015, ampliado en V026), una fila:
--   tramo sellado -> los totales grabados en ProduccionTramos;
--   tramo abierto -> calculo en vivo con estas reglas (E6_requisitos 8b):
--     piezas_prom  promedio de las piezas de las cajas (las que tienen datos)
--     m2_prom      piezas_prom x area del formato del tramo
--     obstruido_s  promedio de las cajas de (obs_suma_ms / piezas / 1000)
--     perdida      piezas de la primera caja - piezas de la ultima (por posicion)
--     horas, ah    suma de los CEROS
--     kwh          [S2, V026] suma de los CEROS desde la tabla ancha (energia_wh / 1000), al final
-- Sin datos del sensor: piezas, m2, obstruido y perdida en NULL.
-- Re-ejecutable. Requiere V015, V026 y fn_vx_produccion_tramo_ceros.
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
),
extremos AS (
    SELECT (SELECT TOP (1) pz FROM cajas WHERE pz IS NOT NULL ORDER BY posicion)      AS primera,
           (SELECT TOP (1) pz FROM cajas WHERE pz IS NOT NULL ORDER BY posicion DESC) AS ultima
)
SELECT CAST(AVG(c.pz) AS DECIMAL(14, 2))                                              AS piezas_prom,
       CAST(AVG(c.pz) * MAX(t.area_m2) AS DECIMAL(14, 4))                              AS m2_prom,
       CAST(MAX(x.primera) - MAX(x.ultima) AS DECIMAL(14, 2))                          AS perdida,
       CAST(AVG(CASE WHEN c.pz > 0 THEN c.obs / c.pz / 1000.0 END) AS DECIMAL(12, 4))  AS obstruido_s,
       CAST(SUM(c.horas) AS DECIMAL(12, 4))                                            AS horas,
       CAST(SUM(c.ah) AS DECIMAL(14, 4))                                               AS ah,
       CAST(SUM(c.kwh) AS DECIMAL(12, 3))                                              AS kwh
FROM t
CROSS JOIN extremos x
LEFT JOIN cajas c ON 1 = 1
GROUP BY t.tramo_id               -- sin tramo abierto: ninguna fila (no una fila de NULL)
UNION ALL
SELECT tr.piezas_prom, tr.m2_prom, tr.perdida, tr.obstruido_s, tr.horas, tr.ah, tr.kwh
FROM dbo.ProduccionTramos tr
WHERE tr.tramo_id = @tramo_id AND tr.sellado_en IS NOT NULL;
GO
