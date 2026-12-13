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
-- R__vw_EnergiaProductoLinea_v2.sql  (F07, esquema v2; version de dbo.vw_EnergiaProductoLinea de V034)
-- ESCRITA, SIN APLICAR. Por producto, formato, sistema (antes linea) y MES DEL CORTE: lotes, lotes corregidos (cierre version > 1), kWh de los CEROS, horas de marcha de los CEROS,
-- m2 por calidad (lo censado del cierre repartido por la parte de m2 que cayo en el mes), m2_total, kwh_por_m2 y ceros_usados. Mismas columnas; linea_id -> sistema_id.
-- CAMBIO: ProduccionLoteMes ya no es tabla. kwh, horas_marcha y ceros salen de v2.ProduccionLoteEquipo (solo equipos CERO; hay fila por lote x mes x equipo con lecturas);
--   m2 del mes = piezas del nodo con sensor (v2.LecturasNodo5min, instante > inicio y <= fin del trozo de cada corrida dentro del mes 05:00 UTC a 05:00 UTC) x area_m2, igual que sp_vx_produccion_corte_mes_v2.
--   El m2 se calcula al consultar (puede ser pesado en meses largos). Incluye lotes aun abiertos. REVERSA: DROP VIEW dbo.vw_EnergiaProductoLinea_v2;
-- ============================================================
CREATE OR ALTER VIEW dbo.vw_EnergiaProductoLinea_v2 AS
WITH base AS (
    SELECT pe.lote_id, pe.mes,
           SUM(pe.kwh)                                                        AS kwh,
           CAST(SUM(CAST(pe.seg_marcha AS BIGINT)) / 3600.0 AS DECIMAL(10, 2)) AS horas_marcha,
           COUNT(*)                                                           AS ceros
    FROM v2.ProduccionLoteEquipo pe
    JOIN v2.Equipos eq ON eq.equipo_num = pe.equipo_num
    JOIN v2.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num AND te.codigo LIKE 'CERO%'
    GROUP BY pe.lote_id, pe.mes
),
lm AS (
    SELECT b.*, m.m2, SUM(m.m2) OVER (PARTITION BY b.lote_id) AS m2_lote
    FROM base b
    CROSS APPLY (SELECT DATEADD(HOUR, 5, CAST(b.mes AS DATETIME2(3))) AS ms,
                        DATEADD(HOUR, 5, CAST(DATEADD(MONTH, 1, b.mes) AS DATETIME2(3))) AS me) k
    OUTER APPLY (SELECT SUM(z.pz * z.area_m2) AS m2
                 FROM (SELECT t.area_m2,
                              (SELECT SUM(CAST(pn.piezas AS BIGINT))
                               FROM v2.Cajas cj JOIN v2.LecturasNodo5min pn ON pn.caja_num = cj.caja_num
                               WHERE cj.sistema_id = t.sistema_id AND cj.sensor_piezas = 1
                                 AND pn.instante > CASE WHEN t.inicio_real > k.ms THEN t.inicio_real ELSE k.ms END
                                 AND pn.instante <= CASE WHEN COALESCE(t.fin_real, SYSUTCDATETIME()) < k.me THEN COALESCE(t.fin_real, SYSUTCDATETIME()) ELSE k.me END) AS pz
                       FROM v2.CorridasLote t
                       WHERE t.lote_id = b.lote_id AND t.inicio_real IS NOT NULL
                         AND t.inicio_real < k.me AND COALESCE(t.fin_real, SYSUTCDATETIME()) > k.ms) z) m
)
SELECT l.producto_id, pr.nombre AS producto, l.formato_id, f.codigo AS formato, l.sistema_id, sx.codigo AS linea_codigo,
       lm.mes,
       lotes            = COUNT(*),
       lotes_corregidos = SUM(CASE WHEN c.version > 1 THEN 1 ELSE 0 END),
       kwh              = SUM(lm.kwh),
       horas_marcha     = SUM(lm.horas_marcha),
       m2_primera       = SUM(c.m2_censado_primera * s.parte),
       m2_segunda       = SUM(c.m2_censado_segunda * s.parte),
       m2_tercera       = SUM(c.m2_censado_tercera * s.parte),
       m2_rotura        = SUM(c.m2_censado_rotura * s.parte),
       m2_total         = SUM(lm.m2),
       kwh_por_m2       = CAST(SUM(lm.kwh) / NULLIF(SUM(lm.m2), 0) AS DECIMAL(12, 4)),
       ceros_usados     = SUM(CAST(lm.ceros AS INT))
FROM lm
JOIN v2.ProduccionLotes l       ON l.lote_id = lm.lote_id
JOIN v2.ProduccionProductos pr  ON pr.producto_id = l.producto_id
JOIN v2.ProduccionFormatos f    ON f.formato_id = l.formato_id
LEFT JOIN v2.Sistemas sx        ON sx.sistema_id = l.sistema_id
LEFT JOIN (SELECT x.*, rn = ROW_NUMBER() OVER (PARTITION BY x.lote_id ORDER BY x.version DESC)
           FROM v2.ProduccionLoteCierre x) c ON c.lote_id = l.lote_id AND c.rn = 1
CROSS APPLY (SELECT parte = CASE WHEN lm.m2_lote > 0 THEN lm.m2 / lm.m2_lote END) s
GROUP BY l.producto_id, pr.nombre, l.formato_id, f.codigo, l.sistema_id, sx.codigo, lm.mes;


GO
SET NOEXEC OFF;
GO
