SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__planta.calcular_resumen_diario_caja.sql   (F07, resumen diario)
-- ESCRITA, SIN APLICAR. Calculo del resumen diario por caja para los dias UTC [@desde, @hasta].
-- Devuelve las columnas de planta.ResumenDiarioCaja (menos calculado_en). Lee red.LecturasNodo5Min (caja_num; piezas y obs_suma_ms por 5 min, V055),
-- produccion.CorridasLote (area_m2 y ventana del tramo activo por sistema; CorridasLote.sistema_id = red.Cajas.sistema_id) y red.Cajas (sistema_id, posicion, sensor_piezas).
-- m2 = SUM(piezas x area_m2 del tramo activo de la linea en ese instante); sin tramo activo el m2 de ese instante es 0.
-- perdida = piezas de la primera caja con sensor de la linea (menor posicion) - piezas de esta; NULL en la primera.
-- obstruido_s = SUM(obs_suma_ms) / SUM(piezas) / 1000.
-- V100: rssi_suma / rssi_num = suma y cuenta de rssi_prom_dbm; rssi_debiles = lecturas con rssi_prom_dbm < rssi_umbral (-75 = RSSI_DEBIL del
--   backend, red.types.ts); reinicios = lecturas con causa_reinicio; bssid_num = lecturas con bssid; bssid_distintos = bssid distintos;
--   bssid = el unico del dia (NULL si hubo 0 o mas de uno). Dia sin lecturas: contadores 0, rssi_suma y bssid NULL.
-- REVERSA: DROP FUNCTION planta.calcular_resumen_diario_caja;
-- ============================================================
CREATE OR ALTER FUNCTION planta.calcular_resumen_diario_caja (@desde date, @hasta date)
RETURNS TABLE
AS
RETURN
WITH n AS (
    SELECT CAST(x.instante AS date) AS fecha, x.caja_num AS caja_num,
           MIN(x.rssi_min_dbm) AS rssi_min,
           SUM(CAST(x.reconexiones AS int)) AS reconexiones, SUM(CAST(x.seg_sin_red AS int)) AS seg_sin_red,
           COUNT(*) AS muestras,
           SUM(CAST(x.rssi_prom_dbm AS int)) AS rssi_suma, COUNT(x.rssi_prom_dbm) AS rssi_num,
           SUM(CASE WHEN x.rssi_prom_dbm < -75 THEN 1 ELSE 0 END) AS rssi_debiles,   -- -75 = rssi_umbral de la salida
           COUNT(x.causa_reinicio) AS reinicios,
           MAX(x.bssid) AS bssid_max, COUNT(x.bssid) AS bssid_num, COUNT(DISTINCT x.bssid) AS bssid_distintos
    FROM red.LecturasNodo5Min x
    WHERE x.instante >= @desde AND x.instante < DATEADD(DAY, 1, @hasta)
    GROUP BY CAST(x.instante AS date), x.caja_num
),
p AS (
    SELECT CAST(q.instante AS date) AS fecha, q.caja_num AS caja_num,
           SUM(CAST(q.piezas AS bigint)) AS piezas, SUM(CAST(q.obs_suma_ms AS bigint)) AS obs_ms,
           SUM(CAST(q.piezas AS decimal(18, 4)) * ISNULL(t.area_m2, 0)) AS m2
    FROM red.LecturasNodo5Min q
    JOIN red.Cajas c ON c.caja_num = q.caja_num
    OUTER APPLY (SELECT TOP (1) tr.area_m2 FROM produccion.CorridasLote tr
                 WHERE tr.sistema_id = c.sistema_id
                   AND q.instante >= ISNULL(tr.inicio_real, tr.inicio_clic)
                   AND q.instante <  ISNULL(tr.fin_real, ISNULL(tr.cierre_clic, CAST('9999-12-31' AS datetime2(7))))
                 ORDER BY tr.inicio_clic DESC) t
    WHERE q.piezas IS NOT NULL AND q.instante >= @desde AND q.instante < DATEADD(DAY, 1, @hasta)
    GROUP BY CAST(q.instante AS date), q.caja_num
),
k AS (
    SELECT fecha, caja_num FROM n
    UNION
    SELECT fecha, caja_num FROM p
),
j AS (
    SELECT k.fecha, k.caja_num, c.sistema_id, c.posicion, c.sensor_piezas,
           p.piezas, p.obs_ms, p.m2,
           n.rssi_min, n.reconexiones, n.seg_sin_red, n.muestras,
           n.rssi_suma, n.rssi_num, n.rssi_debiles, n.reinicios, n.bssid_max, n.bssid_num, n.bssid_distintos
    FROM k
    LEFT JOIN n ON n.fecha = k.fecha AND n.caja_num = k.caja_num
    LEFT JOIN p ON p.fecha = k.fecha AND p.caja_num = k.caja_num
    LEFT JOIN red.Cajas c ON c.caja_num = k.caja_num
),
f AS (
    SELECT j.*,
           FIRST_VALUE(CASE WHEN j.sensor_piezas = 1 THEN j.piezas END) OVER (PARTITION BY j.fecha, j.sistema_id
                ORDER BY CASE WHEN j.sensor_piezas = 1 AND j.piezas IS NOT NULL THEN 0 ELSE 1 END, j.posicion
                ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING) AS piezas_primera,
           FIRST_VALUE(j.caja_num) OVER (PARTITION BY j.fecha, j.sistema_id
                ORDER BY CASE WHEN j.sensor_piezas = 1 AND j.piezas IS NOT NULL THEN 0 ELSE 1 END, j.posicion
                ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING) AS caja_primera
    FROM j
)
SELECT f.fecha, f.caja_num,
       CAST(f.piezas AS int)                                                          AS piezas,
       CAST(f.m2 AS decimal(14, 3))                                                   AS m2,
       CAST(CASE WHEN f.sensor_piezas = 1 AND f.piezas IS NOT NULL AND f.caja_primera <> f.caja_num
                  AND EXISTS (SELECT 1 FROM red.Cajas c2 WHERE c2.caja_num = f.caja_primera AND c2.sensor_piezas = 1)
                 THEN f.piezas_primera - f.piezas END AS int)                          AS perdida,
       CAST(CASE WHEN f.piezas > 0 THEN f.obs_ms / 1000.0 / f.piezas END AS decimal(9, 3)) AS obstruido_s,
       CAST(f.rssi_min AS smallint)                                                   AS rssi_min,
       CAST(ISNULL(f.reconexiones, 0) AS int)                                         AS reconexiones,
       CAST(ISNULL(f.seg_sin_red, 0) AS int)                                          AS seg_sin_red,
       CAST(ISNULL(f.muestras, 0) AS smallint)                                        AS muestras,
       CAST(f.rssi_suma AS int)                                                       AS rssi_suma,
       CAST(ISNULL(f.rssi_num, 0) AS int)                                             AS rssi_num,
       CAST(ISNULL(f.rssi_debiles, 0) AS int)                                         AS rssi_debiles,
       CAST(-75 AS smallint)                                                          AS rssi_umbral,
       CAST(ISNULL(f.reinicios, 0) AS int)                                            AS reinicios,
       CAST(CASE WHEN f.bssid_distintos = 1 THEN f.bssid_max END AS binary(6))        AS bssid,
       CAST(ISNULL(f.bssid_num, 0) AS int)                                            AS bssid_num,
       CAST(ISNULL(f.bssid_distintos, 0) AS smallint)                                 AS bssid_distintos
FROM f;
GO
GO
