SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__fn_vx_lote_equipo_mes.sql   (F07 / S3, V031, dec. 111)
-- Energia y marcha de un lote POR EQUIPO y por mes calendario: cada tramo del lote (inicio_real a fin_real; abierto,
-- hasta @ahora) se corta en los limites de mes y cada trozo se lee con fn_vx_energia_linea en la linea del lote.
-- Corte exacto (cada lectura de 5 min cae en su mes), sin prorrateo.
-- [V034] El mes de corte va de las 05:00 UTC del dia 1 a las 05:00 UTC del dia 1 siguiente (23:59 Colombia del ultimo dia). @mes_desde / @mes_hasta (dia 1) acotan los meses;
-- NULL = sin limite. Una fila por (mes, equipo) con lecturas atribuidas por sonda a la linea (regla V032; ver fn_vx_energia_linea: ya no sale el conectado sin lecturas).
-- La usan sp_vx_cierre_mes_archivar y sp_vx_produccion_lote_cerrar para llenar ProduccionLoteEquipo.
-- Re-ejecutable. Requiere V015, V026 y R__fn_vx_energia_linea.
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_lote_equipo_mes (@lote_id INT, @mes_desde DATE, @mes_hasta DATE, @ahora DATETIME2(3))
RETURNS TABLE
AS
RETURN
WITH t AS (
    SELECT pl.linea_id,
           CAST(t.inicio_real AS DATETIME2(3))                  AS ini,
           CAST(COALESCE(t.fin_real, @ahora) AS DATETIME2(3))   AS fin,
           DATEFROMPARTS(YEAR(DATEADD(HOUR, -5, t.inicio_real)), MONTH(DATEADD(HOUR, -5, t.inicio_real)), 1) AS mes0
    FROM dbo.ProduccionTramos t
    JOIN dbo.ProduccionLotes pl ON pl.lote_id = t.lote_id
    WHERE t.lote_id = @lote_id AND t.inicio_real IS NOT NULL AND pl.linea_id IS NOT NULL
),
m AS (   -- meses calendario que toca cada tramo (hasta 24)
    SELECT t.linea_id, t.ini, t.fin, DATEADD(MONTH, n.n, t.mes0) AS mes
    FROM t
    CROSS JOIN (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9),(10),(11),
                       (12),(13),(14),(15),(16),(17),(18),(19),(20),(21),(22),(23)) n (n)
    WHERE DATEADD(HOUR, 5, CAST(DATEADD(MONTH, n.n, t.mes0) AS DATETIME2(3))) < t.fin
),
s AS (
    SELECT m.linea_id, m.mes,
           CASE WHEN m.ini > DATEADD(HOUR, 5, CAST(m.mes AS DATETIME2(3))) THEN m.ini ELSE DATEADD(HOUR, 5, CAST(m.mes AS DATETIME2(3))) END AS seg_ini,
           CASE WHEN m.fin < DATEADD(HOUR, 5, CAST(DATEADD(MONTH, 1, m.mes) AS DATETIME2(3))) THEN m.fin
                ELSE DATEADD(HOUR, 5, CAST(DATEADD(MONTH, 1, m.mes) AS DATETIME2(3))) END              AS seg_fin
    FROM m
    WHERE (@mes_desde IS NULL OR m.mes >= @mes_desde) AND (@mes_hasta IS NULL OR m.mes <= @mes_hasta)
)
SELECT s.mes, e.equipo_id, e.equipo_num, e.equipo_codigo, e.tipo_equipo, e.es_cero, s.linea_id,
       CAST(SUM(e.kwh) AS DECIMAL(12, 3)) AS kwh,
       SUM(e.seg_marcha)                  AS seg_marcha,
       SUM(e.arranques)                   AS arranques,
       SUM(e.ventanas)                    AS ventanas
FROM s
CROSS APPLY dbo.fn_vx_energia_linea(s.linea_id, s.seg_ini, s.seg_fin) e
WHERE s.seg_fin > s.seg_ini
GROUP BY s.mes, e.equipo_id, e.equipo_num, e.equipo_codigo, e.tipo_equipo, e.es_cero, s.linea_id;
GO
