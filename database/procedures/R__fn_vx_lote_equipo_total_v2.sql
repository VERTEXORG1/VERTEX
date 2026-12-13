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
-- R__fn_vx_lote_equipo_total_v2.sql   (F07, esquema v2; version de R__fn_vx_lote_equipo_total.sql)  ESCRITA, SIN APLICAR.
-- kWh y costo POR EQUIPO y mes de un lote: meses sellados -> v2.ProduccionLoteEquipo (origen CIERRE_LOTE / CIERRE_MES / CORTE_MES); sin sello -> calculo en vivo
-- (dbo.fn_vx_lote_equipo_mes_v2, origen EN_VIVO) hasta @ahora. cop_kwh = tarifa UNICA vigente de la planta del sistema en el mes (sin tarifa = NULL; no se estima); costo = kwh x cop_kwh.
-- CAMBIOS: equipo_id desaparece (equipo_num); linea_id -> sistema_id; Lineas -> Sistemas -> Secciones (planta_num); TarifasEnergia -> v2.CostosUnitarios (franja_catalogo_id -> v2.Catalogos
--   catalogo FRANJA_TARIFA, codigo UNICA); tipo_equipo = TiposEquipo.grupo. Firma sin cambio. Requiere R__fn_vx_lote_equipo_mes_v2.sql. Re-ejecutable. REVERSA: DROP FUNCTION dbo.fn_vx_lote_equipo_total_v2;
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_lote_equipo_total_v2 (@lote_id INT, @ahora DATETIME2(3))
RETURNS TABLE
AS
RETURN
WITH b AS (
    SELECT pe.mes, pe.equipo_num, pe.sistema_id, pe.kwh, pe.seg_marcha, pe.arranques, pe.ventanas, CAST(pe.origen AS VARCHAR(11)) AS origen
    FROM v2.ProduccionLoteEquipo pe WHERE pe.lote_id = @lote_id
    UNION ALL
    SELECT x.mes, x.equipo_num, x.sistema_id, x.kwh, x.seg_marcha, x.arranques, x.ventanas, CAST('EN_VIVO' AS VARCHAR(11))
    FROM dbo.fn_vx_lote_equipo_mes_v2(@lote_id, NULL, NULL, @ahora) x
    WHERE NOT EXISTS (SELECT 1 FROM v2.ProduccionLoteEquipo pe WHERE pe.lote_id = @lote_id AND pe.mes = x.mes AND pe.equipo_num = x.equipo_num)
)
SELECT @lote_id AS lote_id, b.mes, b.equipo_num, eq.codigo AS equipo_codigo, te.grupo AS tipo_equipo,
       CAST(CASE WHEN te.grupo = 'CERO' THEN 1 ELSE 0 END AS BIT) AS es_cero, b.sistema_id,
       b.kwh, b.seg_marcha, b.arranques, b.ventanas, b.origen, tf.cop_kwh,
       CAST(b.kwh * tf.cop_kwh AS DECIMAL(14, 2)) AS costo
FROM b
JOIN v2.Equipos eq     ON eq.equipo_num = b.equipo_num
JOIN v2.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num
LEFT JOIN v2.Sistemas sx ON sx.sistema_id = b.sistema_id
LEFT JOIN v2.Secciones se ON se.seccion_id = sx.seccion_id
OUTER APPLY (SELECT TOP (1) t.cop_kwh FROM v2.CostosUnitarios t
             JOIN v2.Catalogos cv ON cv.catalogo_id = t.franja_catalogo_id AND cv.catalogo = 'FRANJA_TARIFA' AND cv.codigo = 'UNICA'
             WHERE t.planta_num = se.planta_num AND t.desde < DATEADD(MONTH, 1, b.mes) AND (t.hasta IS NULL OR t.hasta >= b.mes)
             ORDER BY t.desde DESC) tf;
GO
