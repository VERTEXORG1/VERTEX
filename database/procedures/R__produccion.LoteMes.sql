SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- 18/12: cuenta solo los que marcharon (seg_marcha > 0)
-- ============================================================
-- R__produccion.LoteMes.sql   (F07 nombres claros, 18/12/2026; antes v2.vw_ProduccionLoteMes, definida en V058 y V080)
-- Produccion de cada lote por mes: equipos, kWh, horas de marcha y arranques (de produccion.LoteEquipoMes) y m2 del mes
-- (piezas del sensor de fin de linea x area de la corrida, desde planta.ResumenDiarioCaja). Detalle de la regla del m2 y sus limites: V080.
-- La lee apps/backend/src/domains/produccion/c3.repository.ts. Re-ejecutable (CREATE OR ALTER).
-- ============================================================
CREATE OR ALTER VIEW produccion.LoteMes AS
SELECT e.lote_id, e.mes,
       SUM(CASE WHEN e.seg_marcha > 0 THEN 1 ELSE 0 END) AS equipos,
       SUM(e.kwh)                            AS kwh,
       SUM(e.seg_marcha)                     AS seg_marcha,
       CAST(SUM(e.seg_marcha) / 3600.0 AS decimal(12, 2)) AS horas_marcha,
       SUM(e.arranques)                      AS arranques,
       MAX(e.sellado_en)                     AS calculado_en,
       l.estado                              AS estado_lote,
       mm.m2                                 AS m2
FROM produccion.LoteEquipoMes e
JOIN produccion.Lotes l ON l.lote_id = e.lote_id
OUTER APPLY (SELECT CAST(SUM(CAST(p.piezas AS decimal(18, 4)) * p.area_m2) AS decimal(14, 4)) AS m2
             FROM (SELECT t.tramo_id, t.area_m2, SUM(r.piezas) AS piezas
                   FROM produccion.CorridasLote t
                   JOIN red.Cajas c ON c.sistema_id = t.sistema_id AND c.sensor_piezas = 1
                   JOIN planta.ResumenDiarioCaja r ON r.caja_num = c.caja_num
                                              AND r.fecha >= e.mes
                                              AND r.fecha <= EOMONTH(e.mes)
                                              AND r.fecha >= CAST(DATEADD(HOUR, -5, t.inicio_real) AS date)
                                              AND r.fecha <= CAST(DATEADD(HOUR, -5, ISNULL(t.fin_real, SYSUTCDATETIME())) AS date)
                   WHERE t.lote_id = e.lote_id AND t.inicio_real IS NOT NULL
                   GROUP BY t.tramo_id, t.area_m2) p) mm
GROUP BY e.lote_id, e.mes, l.estado, mm.m2;
GO
