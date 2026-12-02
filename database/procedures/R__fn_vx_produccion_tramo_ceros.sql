SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__fn_vx_produccion_tramo_ceros.sql
-- Calculo en vivo de un tramo de produccion (V015), una fila por caja y CERO.
-- CEROS = los que estuvieron en una toma de una caja de la linea del tramo
-- (TomaInversorHistorial -> Tomas -> CajasInversores), con su estancia
-- recortada al lapso [inicio_real, fin_real). Tramo abierto: hasta ahora.
-- Tramo sin inicio_real (pendiente de confirmar): sin filas.
--   horas        tiempo con CORRIENTE_MOTOR > CORRIENTE_CERO_MAX. Cada lectura vale
--                hasta la siguiente (o el fin de la estancia), con tope PROD_HUECO_MAX_MIN.
--   ah           suma de corriente x ese mismo tiempo (A·h).
--   piezas       suma de PIEZAS (NULL = el sensor no envio datos).
--   obs_suma_ms  suma de OBS_SUMA_MS (obstruido por pieza = obs_suma_ms / piezas / 1000).
-- Usa IX_Mediciones_Equipo_Tiempo (equipo_id, event_time) INCLUDE (variable_id, valor).
-- Re-ejecutable. Requiere V015.
-- ============================================================

CREATE OR ALTER FUNCTION dbo.fn_vx_produccion_tramo_ceros (@tramo_id INT)
RETURNS TABLE
AS
RETURN
WITH t AS (
    SELECT tr.linea,
           tr.inicio_real AS ini,
           COALESCE(tr.fin_real,
                    CASE WHEN CAST(SYSUTCDATETIME() AS DATETIME2(3)) > tr.inicio_real
                         THEN CAST(SYSUTCDATETIME() AS DATETIME2(3)) ELSE tr.inicio_real END) AS fin
    FROM dbo.ProduccionTramos tr
    WHERE tr.tramo_id = @tramo_id AND tr.inicio_real IS NOT NULL
),
p AS (
    SELECT CAST(ISNULL(TRY_CAST((SELECT valor FROM dbo.ConfiguracionSistema WHERE clave = 'PROD_HUECO_MAX_MIN') AS INT), 15) AS BIGINT) * 60000 AS hueco_ms,
           ISNULL(TRY_CAST((SELECT TOP (1) valor FROM dbo.ConfiguracionCalculo WHERE clave = 'CORRIENTE_CERO_MAX' AND vigente = 1) AS DECIMAL(18, 6)), 0.1) AS cero_max,
           (SELECT variable_id FROM dbo.Variables WHERE codigo = 'CORRIENTE_MOTOR') AS v_corr,
           (SELECT variable_id FROM dbo.Variables WHERE codigo = 'PIEZAS')          AS v_pz,
           (SELECT variable_id FROM dbo.Variables WHERE codigo = 'OBS_SUMA_MS')     AS v_obs
),
-- Estancias de cada CERO en una caja de la linea, recortadas al tramo
e AS (
    SELECT h.historial_id, h.equipo_id, eq.codigo AS cero_codigo,
           c.caja_id, c.codigo AS caja_codigo, c.posicion,
           CASE WHEN h.desde > t.ini THEN CAST(h.desde AS DATETIME2(3)) ELSE t.ini END AS e_ini,
           CASE WHEN h.hasta IS NULL OR h.hasta > t.fin THEN t.fin ELSE CAST(h.hasta AS DATETIME2(3)) END AS e_fin
    FROM t
    JOIN dbo.CajasInversores c        ON c.linea = t.linea
    JOIN dbo.Tomas tm                 ON tm.caja_id = c.caja_id
    JOIN dbo.TomaInversorHistorial h  ON h.toma_id = tm.toma_id
                                     AND h.equipo_id IS NOT NULL
                                     AND h.desde < t.fin
                                     AND (h.hasta IS NULL OR h.hasta > t.ini)
    JOIN dbo.EquiposCero eq           ON eq.equipo_id = h.equipo_id
),
cor0 AS (
    SELECT e.historial_id, m.valor, m.event_time,
           LEAD(CAST(m.event_time AS DATETIME2(3)), 1, e.e_fin) OVER (PARTITION BY e.historial_id ORDER BY m.event_time) AS siguiente
    FROM e
    CROSS JOIN p
    JOIN dbo.Mediciones m ON m.equipo_id = e.equipo_id
                         AND m.event_time >= e.e_ini AND m.event_time < e.e_fin
                         AND m.variable_id = p.v_corr
),
cor AS (
    SELECT c0.historial_id,
           SUM(CASE WHEN c0.valor > p.cero_max THEN d.dt END) / 3600000.0 AS horas,
           SUM(c0.valor * d.dt) / 3600000.0                              AS ah
    FROM cor0 c0
    CROSS JOIN p
    CROSS APPLY (SELECT CASE WHEN DATEDIFF_BIG(MILLISECOND, c0.event_time, c0.siguiente) > p.hueco_ms THEN p.hueco_ms
                             ELSE DATEDIFF_BIG(MILLISECOND, c0.event_time, c0.siguiente) END AS dt) d
    GROUP BY c0.historial_id
),
pz AS (
    SELECT e.historial_id,
           SUM(CASE WHEN m.variable_id = p.v_pz  THEN m.valor END) AS piezas,
           SUM(CASE WHEN m.variable_id = p.v_obs THEN m.valor END) AS obs_suma_ms
    FROM e
    CROSS JOIN p
    JOIN dbo.Mediciones m ON m.equipo_id = e.equipo_id
                         AND m.event_time >= e.e_ini AND m.event_time < e.e_fin
                         AND m.variable_id IN (p.v_pz, p.v_obs)
    GROUP BY e.historial_id
)
SELECT e.caja_id, e.caja_codigo, e.posicion, e.equipo_id, e.cero_codigo,
       CAST(SUM(pz.piezas) AS DECIMAL(14, 2))                AS piezas,
       CAST(SUM(pz.obs_suma_ms) AS DECIMAL(18, 2))           AS obs_suma_ms,
       CAST(ISNULL(SUM(cor.horas), 0) AS DECIMAL(12, 4))     AS horas,
       CAST(ISNULL(SUM(cor.ah), 0) AS DECIMAL(14, 4))        AS ah
FROM e
LEFT JOIN cor ON cor.historial_id = e.historial_id
LEFT JOIN pz  ON pz.historial_id  = e.historial_id
WHERE e.e_fin > e.e_ini
GROUP BY e.caja_id, e.caja_codigo, e.posicion, e.equipo_id, e.cero_codigo;
GO
