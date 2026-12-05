SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__fn_vx_produccion_tramo_cajas.sql
-- Tabla de CEROS de un tramo (V015, ampliada en V026), una fila por caja y CERO:
--   tramo sellado -> la foto grabada en ProduccionTramoCajas (inalterable);
--   tramo abierto -> calculo en vivo (fn_vx_produccion_tramo_ceros).
--   m2          = piezas x area del formato del tramo
--   perdida     = piezas de la primera caja de la linea (menor posicion con datos
--                 del sensor) - piezas de la caja de esa fila
--   obstruido_s = obs_suma_ms / piezas / 1000 (segundos por pieza)
-- Columnas nuevas al final (V026, [S2]): kwh, seg_marcha, arranques, rol_cero del CERO en el tramo.
-- La usan sp_vx_produccion_lote_detalle y el sello (sp_vx_produccion_horas_confirmar).
-- Re-ejecutable. Requiere V015, V026 y fn_vx_produccion_tramo_ceros.
-- ============================================================

CREATE OR ALTER FUNCTION dbo.fn_vx_produccion_tramo_cajas (@tramo_id INT)
RETURNS TABLE
AS
RETURN
WITH t AS (
    SELECT tr.tramo_id, tr.area_m2
    FROM dbo.ProduccionTramos tr
    WHERE tr.tramo_id = @tramo_id AND tr.sellado_en IS NULL
),
v AS (
    SELECT f.*, SUM(f.piezas) OVER (PARTITION BY f.caja_id) AS caja_piezas, t.area_m2
    FROM t
    CROSS APPLY dbo.fn_vx_produccion_tramo_ceros(t.tramo_id) f
),
primera AS (
    SELECT TOP (1) v.caja_piezas FROM v WHERE v.caja_piezas IS NOT NULL ORDER BY v.posicion
)
SELECT v.caja_id, v.caja_codigo, v.posicion, v.equipo_id, v.cero_codigo,
       v.piezas,
       CAST(v.piezas * v.area_m2 AS DECIMAL(14, 4))                                   AS m2,
       CAST((SELECT caja_piezas FROM primera) - v.caja_piezas AS DECIMAL(14, 2))      AS perdida,
       CAST(CASE WHEN v.piezas > 0 THEN v.obs_suma_ms / v.piezas / 1000.0 END AS DECIMAL(12, 4)) AS obstruido_s,
       v.horas, v.ah,
       v.kwh, v.seg_marcha, v.arranques, v.rol_cero
FROM v
UNION ALL
SELECT c.caja_id, c.caja_codigo, c.posicion, c.equipo_id, c.cero_codigo,
       c.piezas, c.m2, c.perdida, c.obstruido_s, c.horas, c.ah,
       c.kwh, c.seg_marcha, c.arranques, c.rol_cero
FROM dbo.ProduccionTramoCajas c
JOIN dbo.ProduccionTramos tr ON tr.tramo_id = c.tramo_id AND tr.sellado_en IS NOT NULL
WHERE c.tramo_id = @tramo_id;
GO
