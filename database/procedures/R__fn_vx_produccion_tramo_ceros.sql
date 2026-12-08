SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__fn_vx_produccion_tramo_ceros.sql
-- Calculo en vivo de un tramo de produccion (V015, ampliado en V026), una fila por caja y CERO.
-- CEROS = los que estuvieron en una toma de una caja de la linea del lote (linea_id) del tramo
-- (TomaInversorHistorial -> Tomas -> CajasInversores), con su estancia
-- recortada al lapso [inicio_real, fin_real). Tramo abierto: hasta ahora.
-- Tramo sin inicio_real (pendiente de confirmar): sin filas.
--   horas        tiempo con CORRIENTE_MOTOR > CORRIENTE_CERO_MAX. Cada lectura vale
--                hasta la siguiente (o el fin de la estancia), con tope PROD_HUECO_MAX_MIN.
--   ah           suma de corriente x ese mismo tiempo (A·h).
--   piezas       suma de PIEZAS (NULL = el sensor no envio datos).
--   obs_suma_ms  suma de OBS_SUMA_MS (obstruido por pieza = obs_suma_ms / piezas / 1000).
-- Columnas nuevas al final (V026, [S2]): desde la tabla ancha LecturasInversor5min del CERO en el lapso:
--   kwh (suma de energia_wh / 1000), seg_marcha, arranques; rol_cero = rol de la ultima sesion de marcha del lapso.
-- [S2] Los parametros salen de dbo.fn_vx_parametro (PROD_HUECO_MAX_MIN, CORRIENTE_CERO_MAX); la linea se une por
--      linea_id (sin «1..6»). Piezas y obstruido siguen en Mediciones (variables del sensor, no estan en la tabla ancha).
-- [S3] (V031) Solo equipos de tipo CERO: desde la V031 los motores de tramo tambien ocupan puntos de las cajas y su
--      energia va por equipo (dec. 111: ProduccionLoteEquipo, fn_vx_energia_linea), no en el sello de cajas.
-- Re-ejecutable. Requiere V015, V020, V021 y fn_vx_parametro.
-- ============================================================

CREATE OR ALTER FUNCTION dbo.fn_vx_produccion_tramo_ceros (@tramo_id INT)
RETURNS TABLE
AS
RETURN
WITH t AS (
    SELECT l.linea_id,
           tr.inicio_real AS ini,
           COALESCE(tr.fin_real,
                    CASE WHEN CAST(SYSUTCDATETIME() AS DATETIME2(3)) > tr.inicio_real
                         THEN CAST(SYSUTCDATETIME() AS DATETIME2(3)) ELSE tr.inicio_real END) AS fin
    FROM dbo.ProduccionTramos tr
    JOIN dbo.ProduccionLotes l ON l.lote_id = tr.lote_id
    WHERE tr.tramo_id = @tramo_id AND tr.inicio_real IS NOT NULL
),
p AS (
    SELECT CAST(ISNULL(TRY_CAST(dbo.fn_vx_parametro('PROD_HUECO_MAX_MIN', 'GLOBAL', NULL, NULL) AS INT), 15) AS BIGINT) * 60000 AS hueco_ms,
           ISNULL(TRY_CAST(dbo.fn_vx_parametro('CORRIENTE_CERO_MAX', 'GLOBAL', NULL, NULL) AS DECIMAL(18, 6)), 0.1) AS cero_max,
           (SELECT variable_id FROM dbo.Variables WHERE codigo = 'CORRIENTE_MOTOR') AS v_corr,
           (SELECT variable_id FROM dbo.Variables WHERE codigo = 'PIEZAS')          AS v_pz,
           (SELECT variable_id FROM dbo.Variables WHERE codigo = 'OBS_SUMA_MS')     AS v_obs
),
-- Estancias de cada CERO en una caja de la linea, recortadas al tramo
-- [S3] Un CERO doble ocupa dos tomas de la caja: la energia se lee por toma y la corriente y las piezas (que son del
-- equipo) solo en la primera toma (rep = 1), para no contarlas dos veces.
e0 AS (
    SELECT h.historial_id, h.equipo_id, eq.equipo_num, eq.codigo AS cero_codigo, tm.toma_num, tm.numero AS toma_numero,
           c.caja_id, c.codigo AS caja_codigo, c.posicion,
           CASE WHEN h.desde > t.ini THEN CAST(h.desde AS DATETIME2(3)) ELSE t.ini END AS e_ini,
           CASE WHEN h.hasta IS NULL OR h.hasta > t.fin THEN t.fin ELSE CAST(h.hasta AS DATETIME2(3)) END AS e_fin
    FROM t
    JOIN dbo.CajasInversores c        ON c.linea_id = t.linea_id
    JOIN dbo.Tomas tm                 ON tm.caja_id = c.caja_id
    JOIN dbo.TomaInversorHistorial h  ON h.toma_id = tm.toma_id
                                     AND h.equipo_id IS NOT NULL
                                     AND h.desde < t.fin
                                     AND (h.hasta IS NULL OR h.hasta > t.ini)
    JOIN dbo.Equipos eq               ON eq.equipo_id = h.equipo_id
    JOIN dbo.TiposEquipo te           ON te.tipo_equipo_num = eq.tipo_equipo_num AND te.codigo = 'CERO'
),
e AS (
    SELECT e0.*, ROW_NUMBER() OVER (PARTITION BY e0.equipo_id, e0.caja_id, e0.e_ini, e0.e_fin ORDER BY e0.toma_numero) AS rep
    FROM e0
),
cor0 AS (
    SELECT e.historial_id, m.valor, m.event_time,
           LEAD(CAST(m.event_time AS DATETIME2(3)), 1, e.e_fin) OVER (PARTITION BY e.historial_id ORDER BY m.event_time) AS siguiente
    FROM e
    CROSS JOIN p
    JOIN dbo.Mediciones m ON m.equipo_id = e.equipo_id
                         AND m.event_time >= e.e_ini AND m.event_time < e.e_fin
                         AND m.variable_id = p.v_corr
    WHERE e.rep = 1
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
    WHERE e.rep = 1
    GROUP BY e.historial_id
),
-- [S2] energia y marcha desde la tabla ancha de 5 minutos
w AS (
    SELECT e.historial_id,
           SUM(CAST(li.energia_wh AS BIGINT)) / 1000.0 AS kwh,
           SUM(CAST(li.seg_marcha AS BIGINT))          AS seg_marcha,
           SUM(CAST(li.arranques AS INT))              AS arranques
    FROM e
    JOIN dbo.LecturasInversor5min li ON li.equipo_num = e.equipo_num AND li.toma_num = e.toma_num
                                    AND li.instante >= e.e_ini AND li.instante < e.e_fin
    GROUP BY e.historial_id
),
rol AS (
    SELECT e.historial_id,
           (SELECT TOP (1) s.rol_cero FROM dbo.SesionesMarcha s
            WHERE s.equipo_num = e.equipo_num AND s.inicio < e.e_fin AND (s.fin IS NULL OR s.fin >= e.e_ini)
            ORDER BY s.inicio DESC) AS rol_cero
    FROM e
)
SELECT e.caja_id, e.caja_codigo, e.posicion, e.equipo_id, e.cero_codigo,
       CAST(SUM(pz.piezas) AS DECIMAL(14, 2))                AS piezas,
       CAST(SUM(pz.obs_suma_ms) AS DECIMAL(18, 2))           AS obs_suma_ms,
       CAST(ISNULL(SUM(cor.horas), 0) AS DECIMAL(12, 4))     AS horas,
       CAST(ISNULL(SUM(cor.ah), 0) AS DECIMAL(14, 4))        AS ah,
       CAST(SUM(w.kwh) AS DECIMAL(12, 3))                    AS kwh,
       CAST(SUM(w.seg_marcha) AS INT)                        AS seg_marcha,
       CAST(SUM(w.arranques) AS SMALLINT)                    AS arranques,
       CAST(MAX(rol.rol_cero) AS VARCHAR(9))                 AS rol_cero
FROM e
LEFT JOIN cor ON cor.historial_id = e.historial_id
LEFT JOIN pz  ON pz.historial_id  = e.historial_id
LEFT JOIN w   ON w.historial_id   = e.historial_id
LEFT JOIN rol ON rol.historial_id = e.historial_id
WHERE e.e_fin > e.e_ini
GROUP BY e.caja_id, e.caja_codigo, e.posicion, e.equipo_id, e.cero_codigo;
GO
