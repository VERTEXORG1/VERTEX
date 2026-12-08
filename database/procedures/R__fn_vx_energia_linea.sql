SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__fn_vx_energia_linea.sql   (F07 / S3, V031)
-- Energia y marcha de TODO equipo con inversor de una linea en [@desde, @hasta): una fila por equipo.
-- Camino: lectura (tabla ancha LecturasInversor5min, por punto/toma) -> TomaInversorHistorial vigente en el instante
-- -> caja -> linea. Una fila POR EQUIPO (dec. 111): CEROS, motores de tramo y cualquier tipo nuevo con inversor; es_cero
-- solo informa (para «kWh de CEROS por m2», dec. 48). Nunca totales por tipo. Equipos conectados sin lecturas salen con
-- ventanas = 0. Misma ventana que fn_vx_produccion_tramo_ceros: instante >= inicio y < fin de la estancia.
-- La usan fn_vx_lote_equipo_mes (sello lote x mes x equipo) y la pantalla Energia y costos.
-- Re-ejecutable. Requiere V012, V018, V020 y V031.
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_energia_linea (@linea_id UNIQUEIDENTIFIER, @desde DATETIME2(3), @hasta DATETIME2(3))
RETURNS TABLE
AS
RETURN
WITH e AS (
    SELECT h.historial_id, eq.equipo_id, eq.equipo_num, eq.codigo AS equipo_codigo, te.codigo AS tipo_equipo,
           CASE WHEN te.codigo = 'CERO' THEN 1 ELSE 0 END AS es_cero, tm.toma_num,
           CASE WHEN h.desde > @desde THEN CAST(h.desde AS DATETIME2(3)) ELSE @desde END AS e_ini,
           CASE WHEN h.hasta IS NULL OR h.hasta > @hasta THEN @hasta ELSE CAST(h.hasta AS DATETIME2(3)) END AS e_fin
    FROM dbo.CajasInversores cj
    JOIN dbo.Tomas tm                ON tm.caja_id = cj.caja_id
    JOIN dbo.TomaInversorHistorial h ON h.toma_id = tm.toma_id AND h.equipo_id IS NOT NULL
                                    AND h.desde < @hasta AND (h.hasta IS NULL OR h.hasta > @desde)
    JOIN dbo.Equipos eq              ON eq.equipo_id = h.equipo_id
    JOIN dbo.TiposEquipo te          ON te.tipo_equipo_num = eq.tipo_equipo_num
    WHERE cj.linea_id = @linea_id
)
SELECT e.equipo_id, e.equipo_num, e.equipo_codigo, e.tipo_equipo, CAST(e.es_cero AS BIT) AS es_cero, @linea_id AS linea_id,
       CAST(ISNULL(SUM(CAST(li.energia_wh AS BIGINT)), 0) / 1000.0 AS DECIMAL(12, 3)) AS kwh,
       CAST(ISNULL(SUM(CAST(li.seg_marcha AS BIGINT)), 0) AS INT)                   AS seg_marcha,
       CAST(ISNULL(SUM(CAST(li.arranques AS INT)), 0) AS INT)                       AS arranques,
       COUNT(li.instante)                                                           AS ventanas
FROM e
LEFT JOIN dbo.LecturasInversor5min li ON li.toma_num = e.toma_num AND li.equipo_num = e.equipo_num
                                     AND li.instante >= e.e_ini AND li.instante < e.e_fin
WHERE e.e_fin > e.e_ini
GROUP BY e.equipo_id, e.equipo_num, e.equipo_codigo, e.tipo_equipo, e.es_cero;
GO
