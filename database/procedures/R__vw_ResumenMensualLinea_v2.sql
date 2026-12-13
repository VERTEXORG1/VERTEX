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
-- R__vw_ResumenMensualLinea_v2.sql  (F07, esquema v2). ESCRITA, SIN APLICAR.
-- ResumenMensualLinea ya no es tabla (V059): es CONSULTA mensual por linea (sistema). Misma salida que la tabla vieja, linea_id -> sistema_id (SMALLINT):
--   mes, sistema_id, min_activa, kwh_ceros, kwh_medidor, min_paro_no_planificado, m2_primera, m2_segunda, m2_tercera, m2_rotura, kwh_por_m2, ceros_distintos.
-- Fuentes: min_activa = minutos del mes - APAGADA_PROGRAMA (v2.CalendarioSistemas); kwh_ceros = SUM(v2.ResumenDiarioEquipo.kwh) de equipos con TiposEquipo.grupo='CERO';
--   kwh_medidor = LecturasMedidorEnergia (alcance LINEA) prorrateado por dias del mes; min_paro_no_planificado = v2.Paros con detiene_sistema=1, no descartados y
--   causa no planificada; m2_* y kwh_por_m2 = vw_EnergiaProductoLinea_v2 (suma de productos); ceros_distintos = CEROS con kwh>0 ese mes.
-- Meses: los que tienen datos diarios de energia o m2 (sin filas vacias). Solo sistemas activos. Mes actual: min_activa llega al fin de mes (igual que la vieja).
-- REVERSA: DROP VIEW dbo.vw_ResumenMensualLinea_v2;
-- ============================================================
CREATE OR ALTER VIEW dbo.vw_ResumenMensualLinea_v2
AS
WITH meses AS (
    SELECT DISTINCT DATEFROMPARTS(YEAR(r.fecha), MONTH(r.fecha), 1) AS mes, e.sistema_id
    FROM v2.ResumenDiarioEquipo r JOIN v2.Inversores i ON i.inversor_num = r.inversor_num
    JOIN v2.Cajas e ON e.caja_num = i.caja_num
    WHERE e.sistema_id IS NOT NULL
    UNION
    SELECT v.mes, v.sistema_id FROM dbo.vw_EnergiaProductoLinea_v2 v
)
SELECT m.mes, m.sistema_id,
       CAST(DATEDIFF(MINUTE, m.mes, DATEADD(MONTH, 1, m.mes)) - ISNULL(cal.min_apagada, 0) AS INT) AS min_activa,
       ce.kwh_ceros,
       med.kwh_medidor,
       CAST(ISNULL(np.min_np, 0) AS INT) AS min_paro_no_planificado,
       ep.m2_primera, ep.m2_segunda, ep.m2_tercera, ep.m2_rotura,
       CAST(ep.kwh / NULLIF(ep.m2_total, 0) AS DECIMAL(9, 4)) AS kwh_por_m2,
       CAST(ISNULL(ce.ceros_distintos, 0) AS SMALLINT) AS ceros_distintos
FROM meses m
JOIN v2.Sistemas s ON s.sistema_id = m.sistema_id AND s.activo = 1
OUTER APPLY (SELECT SUM(x.mi) AS min_apagada
             FROM (SELECT DATEDIFF(MINUTE, CASE WHEN c.desde > m.mes THEN c.desde ELSE m.mes END,
                                           CASE WHEN ISNULL(c.hasta, DATEADD(MONTH, 1, m.mes)) < DATEADD(MONTH, 1, m.mes) THEN ISNULL(c.hasta, DATEADD(MONTH, 1, m.mes)) ELSE DATEADD(MONTH, 1, m.mes) END) AS mi
                   FROM v2.CalendarioSistemas c
                   WHERE c.sistema_id = m.sistema_id AND c.estado = 'APAGADA_PROGRAMA'
                     AND c.desde < DATEADD(MONTH, 1, m.mes) AND ISNULL(c.hasta, DATEADD(MONTH, 1, m.mes)) > m.mes) x) cal
OUTER APPLY (SELECT CAST(SUM(r.kwh) AS DECIMAL(12, 3)) AS kwh_ceros,
                    COUNT(DISTINCT CASE WHEN r.kwh > 0 THEN r.equipo_num END) AS ceros_distintos
             FROM v2.ResumenDiarioEquipo r
             JOIN v2.Inversores i ON i.inversor_num = r.inversor_num   -- el CERO no tiene linea fija: la da su inversor
             JOIN v2.Cajas cj ON cj.caja_num = i.caja_num AND cj.sistema_id = m.sistema_id
             JOIN v2.Equipos e ON e.equipo_num = r.equipo_num
             JOIN v2.TiposEquipo te ON te.tipo_equipo_num = e.tipo_equipo_num AND te.grupo = 'CERO'
             WHERE r.fecha >= m.mes AND r.fecha < DATEADD(MONTH, 1, m.mes)) ce
OUTER APPLY (SELECT CAST(SUM(x.kwh * 1.0 * x.dias_mes / NULLIF(x.dias_tot, 0)) AS DECIMAL(12, 1)) AS kwh_medidor
             FROM (SELECT lm.kwh, DATEDIFF(DAY, lm.desde, lm.hasta) AS dias_tot,
                          DATEDIFF(DAY, CASE WHEN lm.desde > m.mes THEN lm.desde ELSE m.mes END,
                                        CASE WHEN lm.hasta < DATEADD(MONTH, 1, m.mes) THEN lm.hasta ELSE DATEADD(MONTH, 1, m.mes) END) AS dias_mes
                   FROM v2.LecturasMedidorEnergia lm
                   WHERE lm.alcance = 'LINEA' AND lm.sistema_id = m.sistema_id
                     AND lm.desde < DATEADD(MONTH, 1, m.mes) AND lm.hasta > m.mes) x) med
OUTER APPLY (SELECT SUM(x.mi) AS min_np
             FROM (SELECT DATEDIFF(MINUTE, CASE WHEN p.inicio > m.mes THEN p.inicio ELSE m.mes END,
                                           CASE WHEN ISNULL(p.fin, DATEADD(MONTH, 1, m.mes)) < DATEADD(MONTH, 1, m.mes) THEN ISNULL(p.fin, DATEADD(MONTH, 1, m.mes)) ELSE DATEADD(MONTH, 1, m.mes) END) AS mi
                   FROM v2.Paros p LEFT JOIN v2.CausasParo cp ON cp.causa_id = p.causa_id
                   WHERE p.sistema_id = m.sistema_id AND p.detiene_sistema = 1 AND p.estado <> 'DESCARTADO' AND ISNULL(cp.planificado, 0) = 0
                     AND p.inicio < DATEADD(MONTH, 1, m.mes) AND ISNULL(p.fin, DATEADD(MONTH, 1, m.mes)) > m.mes) x) np
OUTER APPLY (SELECT SUM(v.m2_primera) AS m2_primera, SUM(v.m2_segunda) AS m2_segunda, SUM(v.m2_tercera) AS m2_tercera,
                    SUM(v.m2_rotura) AS m2_rotura, SUM(v.kwh) AS kwh, SUM(v.m2_total) AS m2_total
             FROM dbo.vw_EnergiaProductoLinea_v2 v WHERE v.sistema_id = m.sistema_id AND v.mes = m.mes) ep;
GO
