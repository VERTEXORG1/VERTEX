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
-- R__fn_vx_lote_equipo_mes_v2.sql  (F07, esquema v2; requiere V058 y fn_vx_energia_linea_v2)
-- Version _v2 de fn_vx_lote_equipo_mes: energia y marcha de un lote POR EQUIPO y por mes calendario (corte exacto, mes de 05:00 UTC del dia 1 a 05:00 UTC del dia 1 siguiente).
-- Cada corrida del lote (v2.CorridasLote.inicio_real a fin_real; abierta, hasta @ahora) se corta por mes y cada trozo se lee con fn_vx_energia_linea_v2 en el sistema del lote.
-- CAMBIOS: ProduccionTramos -> CorridasLote; ProduccionLotes.linea_id -> sistema_id; sin equipo_id; columna linea_id -> sistema_id. @mes_desde/@mes_hasta (dia 1; NULL = sin limite).
-- Columnas: mes, equipo_num, equipo_codigo, tipo_equipo, es_cero, sistema_id, kwh, seg_marcha, arranques, ventanas. La usa el sello de sp_vx_cierre_mes_archivar_v2. Re-ejecutable.
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_lote_equipo_mes_v2 (@lote_id INT, @mes_desde DATE, @mes_hasta DATE, @ahora DATETIME2(3))
RETURNS TABLE
AS
RETURN
WITH t AS (
    SELECT pl.sistema_id, CAST(t.inicio_real AS DATETIME2(3)) AS ini, CAST(COALESCE(t.fin_real, @ahora) AS DATETIME2(3)) AS fin,
           DATEFROMPARTS(YEAR(DATEADD(HOUR, -5, t.inicio_real)), MONTH(DATEADD(HOUR, -5, t.inicio_real)), 1) AS mes0
    FROM v2.CorridasLote t JOIN v2.ProduccionLotes pl ON pl.lote_id = t.lote_id
    WHERE t.lote_id = @lote_id AND t.inicio_real IS NOT NULL
),
m AS (
    SELECT t.sistema_id, t.ini, t.fin, DATEADD(MONTH, n.n, t.mes0) AS mes
    FROM t
    CROSS JOIN (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9),(10),(11),(12),(13),(14),(15),(16),(17),(18),(19),(20),(21),(22),(23)) n (n)
    WHERE DATEADD(HOUR, 5, CAST(DATEADD(MONTH, n.n, t.mes0) AS DATETIME2(3))) < t.fin
),
s AS (
    SELECT m.sistema_id, m.mes,
           CASE WHEN m.ini > DATEADD(HOUR, 5, CAST(m.mes AS DATETIME2(3))) THEN m.ini ELSE DATEADD(HOUR, 5, CAST(m.mes AS DATETIME2(3))) END AS seg_ini,
           CASE WHEN m.fin < DATEADD(HOUR, 5, CAST(DATEADD(MONTH, 1, m.mes) AS DATETIME2(3))) THEN m.fin
                ELSE DATEADD(HOUR, 5, CAST(DATEADD(MONTH, 1, m.mes) AS DATETIME2(3))) END AS seg_fin
    FROM m
    WHERE (@mes_desde IS NULL OR m.mes >= @mes_desde) AND (@mes_hasta IS NULL OR m.mes <= @mes_hasta)
)
SELECT s.mes, e.equipo_num, e.equipo_codigo, e.tipo_equipo, e.es_cero, s.sistema_id,
       CAST(SUM(e.kwh) AS DECIMAL(12, 3)) AS kwh, SUM(e.seg_marcha) AS seg_marcha, SUM(e.arranques) AS arranques, SUM(e.ventanas) AS ventanas
FROM s
CROSS APPLY dbo.fn_vx_energia_linea_v2(s.sistema_id, s.seg_ini, s.seg_fin) e
WHERE s.seg_fin > s.seg_ini
GROUP BY s.mes, e.equipo_num, e.equipo_codigo, e.tipo_equipo, e.es_cero, s.sistema_id;
GO
