SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__bandeja.LotesFranjaRoja.sql  (F07, esquema v2; version de R__vw_vx_lotes_franja_roja.sql)
-- ESCRITA, SIN APLICAR. bandeja.LotesFranjaRoja: lotes EN_PROCESO que pasaron su fin vigente (COALESCE(fin_vigente, fin_prog)) sin cierre. Mismas columnas
-- salvo: linea_id -> sistema_id y linea = planta.Sistemas.numero (la copia `linea` ya no esta en produccion.Lotes). Requiere produccion.totales_corrida.
-- REVERSA: DROP VIEW bandeja.LotesFranjaRoja;
-- ============================================================
CREATE OR ALTER VIEW bandeja.LotesFranjaRoja AS
SELECT l.lote_id, l.codigo, l.sistema_id, s.numero AS linea, l.producto_id, l.formato_id,
       COALESCE(l.fin_vigente, l.fin_prog)                                        AS fin_vigente,
       COALESCE(l.fin_vigente, l.fin_prog)                                        AS franja_desde,
       l.fin_abierto_en,
       DATEDIFF(MINUTE, COALESCE(l.fin_vigente, l.fin_prog), SYSUTCDATETIME())    AS minutos_vencido,
       p.piezas,
       f.area_m2,
       CAST(p.piezas * f.area_m2 AS DECIMAL(14, 4))                               AS m2_parciales
FROM produccion.Lotes l
JOIN produccion.Formatos f ON f.formato_id = l.formato_id
LEFT JOIN planta.Sistemas s ON s.sistema_id = l.sistema_id
OUTER APPLY (SELECT CAST(SUM(r.piezas_prom) AS DECIMAL(14, 2)) AS piezas
             FROM produccion.CorridasLote t
             CROSS APPLY produccion.totales_corrida(t.tramo_id) r
             WHERE t.lote_id = l.lote_id) p
WHERE l.estado = 'EN_PROCESO'
  AND SYSUTCDATETIME() > COALESCE(l.fin_vigente, l.fin_prog);
GO

GO
