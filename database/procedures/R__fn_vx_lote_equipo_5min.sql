SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__fn_vx_lote_equipo_5min.sql   (F07 / S3, V038, dec. 111 + reglas del usuario 10/12/2026)
-- Consumo EN VIVO por equipo de un lote: una fila por ventana de 5 min y equipo, desde LecturasInversor5min (energia_wh), mientras el lote esta en
-- produccion (tramos de inicio_real a fin_real; abierto, hasta @ahora). El equipo sale de la SONDA (equipo_num de la lectura) y la caja/linea de la TOMA
-- donde se leyo; solo cuentan lecturas en cajas de la linea del lote. No usa TomaInversorHistorial.
-- kwh = energia_wh / 1000 (NULL = 0). trabajando = seg_marcha > 0 en la ventana. instante = fin de ventana (UTC).
-- Re-ejecutable. Requiere V012, V020, V032.
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_lote_equipo_5min (@lote_id INT, @ahora DATETIME2(3))
RETURNS TABLE
AS
RETURN
SELECT li.instante, eq.equipo_id, eq.equipo_num, eq.codigo AS equipo_codigo, te.codigo AS tipo_equipo,
       CAST(CASE WHEN te.codigo = 'CERO' THEN 1 ELSE 0 END AS BIT) AS es_cero,
       cj.caja_id, cj.codigo AS caja_codigo, tm.numero AS toma_numero,
       CAST(ISNULL(li.energia_wh, 0) / 1000.0 AS DECIMAL(12, 3)) AS kwh,
       CAST(ISNULL(li.seg_marcha, 0) AS INT) AS seg_marcha,
       CAST(CASE WHEN ISNULL(li.seg_marcha, 0) > 0 THEN 1 ELSE 0 END AS BIT) AS trabajando
FROM dbo.ProduccionLotes pl
JOIN dbo.CajasInversores cj      ON cj.linea_id = pl.linea_id
JOIN dbo.Tomas tm                ON tm.caja_id = cj.caja_id
JOIN dbo.LecturasInversor5min li ON li.toma_num = tm.toma_num AND li.equipo_num IS NOT NULL
JOIN dbo.Equipos eq              ON eq.equipo_num = li.equipo_num
JOIN dbo.TiposEquipo te          ON te.tipo_equipo_num = eq.tipo_equipo_num
WHERE pl.lote_id = @lote_id
  AND EXISTS (SELECT 1 FROM dbo.ProduccionTramos t
              WHERE t.lote_id = pl.lote_id AND t.inicio_real IS NOT NULL
                AND li.instante >= t.inicio_real AND li.instante < COALESCE(t.fin_real, @ahora));
GO
