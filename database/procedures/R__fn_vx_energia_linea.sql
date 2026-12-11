SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__fn_vx_energia_linea.sql   (F07 / S3, V031)
-- Energia y marcha de TODO equipo con inversor de una linea en [@desde, @hasta): una fila por equipo.
-- Camino (regla de sonda, V032): lectura (tabla ancha LecturasInversor5min) -> equipo_num atribuido POR SONDA a la lectura -> toma -> caja
-- -> linea. NO se usa TomaInversorHistorial: pertenece a la linea el equipo cuya sonda dio lecturas en una toma de la linea en el lapso
-- (lecturas huerfanas, equipo_num NULL, no cuentan). Una fila POR EQUIPO (dec. 111): CEROS, motores de tramo y cualquier tipo nuevo
-- con inversor; es_cero solo informa (para «kWh de CEROS por m2», dec. 48). Nunca totales por tipo. Un equipo sin lecturas en el
-- lapso no sale (antes salia con ventanas = 0). Ventana: instante >= @desde y < @hasta, igual que fn_vx_produccion_tramo_ceros.
-- La usan fn_vx_lote_equipo_mes (sello lote x mes x equipo) y la pantalla Energia y costos.
-- Re-ejecutable. Requiere V012, V018, V020 y V031.
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_energia_linea (@linea_id UNIQUEIDENTIFIER, @desde DATETIME2(3), @hasta DATETIME2(3))
RETURNS TABLE
AS
RETURN
SELECT x.equipo_id, x.equipo_num, x.equipo_codigo, x.tipo_equipo,
       CAST(CASE WHEN x.tipo_equipo = 'CERO' THEN 1 ELSE 0 END AS BIT) AS es_cero, @linea_id AS linea_id,
       CAST(ISNULL(SUM(x.wh), 0) / 1000.0 AS DECIMAL(12, 3))   AS kwh,
       CAST(ISNULL(SUM(x.seg), 0) AS INT)                       AS seg_marcha,
       CAST(ISNULL(SUM(x.arr), 0) AS INT)                       AS arranques,
       COUNT(x.instante)                                        AS ventanas
FROM (SELECT eq.equipo_id, eq.equipo_num, eq.codigo AS equipo_codigo, te.codigo AS tipo_equipo, li.instante,
             SUM(CAST(ISNULL(li.energia_wh, 0) AS BIGINT)) AS wh,          -- kWh: se suman los motores del equipo
             MAX(CAST(ISNULL(li.seg_marcha, 0) AS BIGINT)) AS seg,        -- marcha del equipo = union de sus motores (no suma)
             SUM(CAST(ISNULL(li.arranques, 0) AS INT))     AS arr
      FROM dbo.CajasInversores cj
      JOIN dbo.Tomas tm                ON tm.caja_id = cj.caja_id
      JOIN dbo.LecturasInversor5min li ON li.toma_num = tm.toma_num AND li.equipo_num IS NOT NULL
                                      AND li.instante >= @desde AND li.instante < @hasta
      JOIN dbo.Equipos eq              ON eq.equipo_num = li.equipo_num
      JOIN dbo.TiposEquipo te          ON te.tipo_equipo_num = eq.tipo_equipo_num
      WHERE cj.linea_id = @linea_id
      GROUP BY eq.equipo_id, eq.equipo_num, eq.codigo, te.codigo, li.instante) x
GROUP BY x.equipo_id, x.equipo_num, x.equipo_codigo, x.tipo_equipo;
GO
