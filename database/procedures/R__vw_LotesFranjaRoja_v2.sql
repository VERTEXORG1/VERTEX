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
-- R__vw_LotesFranjaRoja_v2.sql  (F07, esquema v2; version de R__vw_vx_lotes_franja_roja.sql)
-- ESCRITA, SIN APLICAR. dbo.vw_LotesFranjaRoja_v2: lotes EN_PROCESO que pasaron su fin vigente (COALESCE(fin_vigente, fin_prog)) sin cierre. Mismas columnas
-- salvo: linea_id -> sistema_id y linea = v2.Sistemas.numero (la copia `linea` ya no esta en v2.ProduccionLotes). Requiere dbo.fn_vx_produccion_tramo_resumen_v2.
-- REVERSA: DROP VIEW dbo.vw_LotesFranjaRoja_v2;
-- ============================================================
CREATE OR ALTER VIEW dbo.vw_LotesFranjaRoja_v2 AS
SELECT l.lote_id, l.codigo, l.sistema_id, s.numero AS linea, l.producto_id, l.formato_id,
       COALESCE(l.fin_vigente, l.fin_prog)                                        AS fin_vigente,
       COALESCE(l.fin_vigente, l.fin_prog)                                        AS franja_desde,
       l.fin_abierto_en,
       DATEDIFF(MINUTE, COALESCE(l.fin_vigente, l.fin_prog), SYSUTCDATETIME())    AS minutos_vencido,
       p.piezas,
       f.area_m2,
       CAST(p.piezas * f.area_m2 AS DECIMAL(14, 4))                               AS m2_parciales
FROM v2.ProduccionLotes l
JOIN v2.ProduccionFormatos f ON f.formato_id = l.formato_id
LEFT JOIN v2.Sistemas s ON s.sistema_id = l.sistema_id
OUTER APPLY (SELECT CAST(SUM(r.piezas_prom) AS DECIMAL(14, 2)) AS piezas
             FROM v2.CorridasLote t
             CROSS APPLY dbo.fn_vx_produccion_tramo_resumen_v2(t.tramo_id) r
             WHERE t.lote_id = l.lote_id) p
WHERE l.estado = 'EN_PROCESO'
  AND SYSUTCDATETIME() > COALESCE(l.fin_vigente, l.fin_prog);
GO

SET NOEXEC OFF;
GO
