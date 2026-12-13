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
-- R__vw_CostoOportunidad_v2.sql  (F07, esquema v2; requiere V058 Produccion y V053 Paros)
-- Version _v2 de vw_CostoOportunidad: paros que detienen el sistema (linea) con fin y no descartados x piezas/min (CapacidadFormato vigente) x area del
-- formato = m2 perdidos; x precio de PRIMERA vigente a la fecha del paro = COP sin IVA. Sin precio o sin capacidad: cop NULL (nunca se estima).
-- Lote = el que estaba en proceso en el sistema al iniciar el paro (corrida abierta) o, si no, el programado para esa hora.
-- CAMBIOS: dbo.Paros -> v2.Paros (detiene_linea -> detiene_sistema; linea por sistema_id o por equipo/caja/tramo); Lineas -> Sistemas (columna linea_id -> sistema_id,
--   linea_codigo se conserva); ProduccionTramos -> CorridasLote; CapacidadLineaFormato -> CapacidadFormato (sistema_id); CatalogosValores -> Catalogos;
--   planta_id -> planta_num (el precio de la planta gana al general = planta_num NULL). ProduccionLotes.estado 'CANCELADO' -> cancelado_en IS NULL.
-- La vista NO aplica VER_COSTOS: lo hace sp_vx_costos_listar_v2. Re-ejecutable.
-- ============================================================
CREATE OR ALTER VIEW dbo.vw_CostoOportunidad_v2 AS
SELECT
    p.paro_id,
    p.planta_num,
    ln.sistema_id,
    ln.codigo                                                AS linea_codigo,
    mes          = DATEFROMPARTS(YEAR(p.inicio), MONTH(p.inicio), 1),
    p.inicio,
    p.fin,
    minutos      = DATEDIFF(MINUTE, p.inicio, p.fin),
    lt.lote_id,
    lt.producto_id,
    lt.formato_id,
    cap.piezas_min,
    f.area_m2,
    m2_perdidos  = CAST(DATEDIFF(MINUTE, p.inicio, p.fin) * cap.piezas_min * f.area_m2 AS DECIMAL(14, 2)),
    pre.cop_m2,
    cop          = CAST(DATEDIFF(MINUTE, p.inicio, p.fin) * cap.piezas_min * f.area_m2 * pre.cop_m2 AS DECIMAL(16, 2)),
    pre.es_estimado AS precio_es_estimado
FROM v2.Paros p
LEFT JOIN v2.Equipos e ON e.equipo_num = p.equipo_num
LEFT JOIN v2.Cajas cj ON cj.caja_num = p.caja_num
LEFT JOIN v2.Tramos tr ON tr.tramo_id = p.tramo_id
JOIN v2.Sistemas ln ON ln.sistema_id = COALESCE(p.sistema_id, e.sistema_id, cj.sistema_id, tr.sistema_id)
OUTER APPLY (
    SELECT TOP (1) l.lote_id, l.producto_id, l.formato_id
    FROM v2.ProduccionLotes l
    LEFT JOIN v2.CorridasLote t ON t.lote_id = l.lote_id
         AND t.inicio_real <= p.inicio AND (t.fin_real IS NULL OR t.fin_real > p.inicio)
    WHERE l.sistema_id = ln.sistema_id
      AND l.cancelado_en IS NULL
      AND (t.tramo_id IS NOT NULL OR (l.inicio_prog <= p.inicio AND l.fin_prog > p.inicio))
    ORDER BY CASE WHEN t.tramo_id IS NOT NULL THEN 0 ELSE 1 END, l.inicio_prog DESC
) lt
LEFT JOIN v2.ProduccionFormatos f ON f.formato_id = lt.formato_id
OUTER APPLY (
    SELECT TOP (1) c.piezas_min
    FROM v2.CapacidadFormato c
    WHERE c.sistema_id = ln.sistema_id AND c.formato_id = lt.formato_id
      AND c.vigente_desde <= CAST(p.inicio AS DATE) AND (c.vigente_hasta IS NULL OR c.vigente_hasta >= CAST(p.inicio AS DATE))
    ORDER BY c.vigente_desde DESC
) cap
OUTER APPLY (
    SELECT TOP (1) pp.cop_m2, pp.es_estimado
    FROM v2.PreciosProducto pp
    JOIN v2.Catalogos cv ON cv.catalogo_id = pp.calidad_catalogo_id AND cv.catalogo = 'CALIDAD_PRODUCTO' AND cv.codigo = 'PRIMERA'
    WHERE pp.producto_id = lt.producto_id AND pp.formato_id = lt.formato_id
      AND (pp.planta_num = p.planta_num OR pp.planta_num IS NULL)
      AND pp.desde <= CAST(p.inicio AS DATE) AND (pp.hasta IS NULL OR pp.hasta >= CAST(p.inicio AS DATE))
    ORDER BY CASE WHEN pp.planta_num IS NULL THEN 1 ELSE 0 END, pp.desde DESC
) pre
WHERE p.detiene_sistema = 1 AND p.fin IS NOT NULL AND p.estado <> 'DESCARTADO'
  AND NOT EXISTS (SELECT 1 FROM v2.CalendarioSistemas c WHERE c.sistema_id = ln.sistema_id AND c.estado = 'APAGADA_PROGRAMA' AND c.desde <= p.inicio AND (c.hasta IS NULL OR c.hasta > p.inicio));
GO
