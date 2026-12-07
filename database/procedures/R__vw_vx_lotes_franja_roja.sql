SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__vw_vx_lotes_franja_roja.sql  (F07 / S3, V030, decision 102)
-- dbo.vw_LotesFranjaRoja: lotes EN_PROCESO que ya pasaron su fin vigente (COALESCE(fin_vigente, fin_prog)) sin cierre.
-- La barra del lote va en franja roja desde franja_desde (= el fin vigente) hasta el cierre real; las lecturas siguen
-- llegando al lote abierto. Una fila por lote:
--   lote_id, codigo, linea_id, linea, producto_id, formato_id, fin_vigente, franja_desde, fin_abierto_en (sello del sistema, NULL
--   si la vuelta de 5 min aun no paso), minutos_vencido (hasta ahora), piezas (suma de piezas_prom de sus tramos, vivos o sellados),
--   area_m2 (del formato) y m2_parciales = piezas x area del formato.
-- "Ahora" = SYSUTCDATETIME(). Requiere V026, V030 y fn_vx_produccion_tramo_resumen. Re-ejecutable.
-- ============================================================

CREATE OR ALTER VIEW dbo.vw_LotesFranjaRoja AS
SELECT l.lote_id, l.codigo, l.linea_id, l.linea, l.producto_id, l.formato_id,
       COALESCE(l.fin_vigente, l.fin_prog)                                        AS fin_vigente,
       COALESCE(l.fin_vigente, l.fin_prog)                                        AS franja_desde,
       l.fin_abierto_en,
       DATEDIFF(MINUTE, COALESCE(l.fin_vigente, l.fin_prog), SYSUTCDATETIME())    AS minutos_vencido,
       p.piezas,
       f.area_m2,
       CAST(p.piezas * f.area_m2 AS DECIMAL(14, 4))                               AS m2_parciales
FROM dbo.ProduccionLotes l
JOIN dbo.ProduccionFormatos f ON f.formato_id = l.formato_id
OUTER APPLY (SELECT CAST(SUM(r.piezas_prom) AS DECIMAL(14, 2)) AS piezas
             FROM dbo.ProduccionTramos t
             CROSS APPLY dbo.fn_vx_produccion_tramo_resumen(t.tramo_id) r
             WHERE t.lote_id = l.lote_id) p
WHERE l.estado = 'EN_PROCESO'
  AND SYSUTCDATETIME() > COALESCE(l.fin_vigente, l.fin_prog);
GO
