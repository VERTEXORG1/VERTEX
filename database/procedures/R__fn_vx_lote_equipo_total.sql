SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__fn_vx_lote_equipo_total.sql   (F07 / S3, V038, dec. 111)
-- kWh y costo POR EQUIPO y mes de un lote, para elegir uno, varios o todos los equipos de la linea en ese producto y sumar:
--   meses ya sellados -> ProduccionLoteEquipo (origen CIERRE_LOTE / CIERRE_MES / CORTE_MES);
--   meses sin sello   -> calculo en vivo (fn_vx_lote_equipo_mes, origen EN_VIVO), hasta @ahora.
-- cop_kwh = tarifa UNICA vigente de la planta de la linea en el mes (sin tarifa = NULL, no se estima); costo = kwh x cop_kwh.
-- Re-ejecutable. Requiere V028, V031, V038, fn_vx_lote_equipo_mes.
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_lote_equipo_total (@lote_id INT, @ahora DATETIME2(3))
RETURNS TABLE
AS
RETURN
WITH b AS (
    SELECT pe.mes, pe.equipo_id, pe.equipo_num, pe.linea_id, pe.kwh, pe.seg_marcha, pe.arranques, pe.ventanas, CAST(pe.origen AS VARCHAR(11)) AS origen
    FROM dbo.ProduccionLoteEquipo pe WHERE pe.lote_id = @lote_id
    UNION ALL
    SELECT x.mes, x.equipo_id, x.equipo_num, x.linea_id, x.kwh, x.seg_marcha, x.arranques, x.ventanas, CAST('EN_VIVO' AS VARCHAR(11))
    FROM dbo.fn_vx_lote_equipo_mes(@lote_id, NULL, NULL, @ahora) x
    WHERE NOT EXISTS (SELECT 1 FROM dbo.ProduccionLoteEquipo pe WHERE pe.lote_id = @lote_id AND pe.mes = x.mes AND pe.equipo_id = x.equipo_id)
)
SELECT @lote_id AS lote_id, b.mes, b.equipo_id, b.equipo_num, eq.codigo AS equipo_codigo, te.codigo AS tipo_equipo,
       CAST(CASE WHEN te.codigo = 'CERO' THEN 1 ELSE 0 END AS BIT) AS es_cero, b.linea_id,
       b.kwh, b.seg_marcha, b.arranques, b.ventanas, b.origen, tf.cop_kwh,
       CAST(b.kwh * tf.cop_kwh AS DECIMAL(14, 2)) AS costo
FROM b
JOIN dbo.Equipos eq     ON eq.equipo_id = b.equipo_id
JOIN dbo.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num
LEFT JOIN dbo.Lineas ln ON ln.linea_id = b.linea_id
OUTER APPLY (SELECT TOP (1) t.cop_kwh FROM dbo.TarifasEnergia t
             JOIN dbo.CatalogosValores cv ON cv.valor_id = t.franja_valor_id AND cv.catalogo = 'FRANJA_TARIFA' AND cv.codigo = 'UNICA'
             WHERE t.planta_id = ln.planta_id AND t.desde < DATEADD(MONTH, 1, b.mes) AND (t.hasta IS NULL OR t.hasta >= b.mes)
             ORDER BY t.desde DESC) tf;
GO
