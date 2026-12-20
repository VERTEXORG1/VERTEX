SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__red.energia_cero_por_instante.sql   (F07, V095)   ESCRITA, SIN APLICAR.
-- UNICA definicion de kWh y segundos de marcha por equipo e instante (reemplaza las copias dispersas). Reproduce EXACTAMENTE el calculo interno de
-- energia.energia_equipos_sistema (por instante) y produccion.lote_equipo_5min, sin cambiarlo:
--   por (equipo_num = sonda de la lectura, instante) sobre todas las lecturas con equipo_num NOT NULL:  wh = SUM(ISNULL(energia_wh,0)) (BIGINT, suma los dos inversores de un CERO doble),
--   seg_marcha = MAX(ISNULL(seg_marcha,0)) (los dos inversores corren a la vez: no se suman), arranques = SUM(ISNULL(arranques,0)); kwh = wh / 1000.0 (DECIMAL(12,3), exacto).
--   Lecturas huerfanas (equipo_num NULL) no cuentan. Ventana [@desde, @hasta). Sargable: instante >= @desde AND instante < @hasta (sin DATEADD sobre la columna).
-- @equipo_num NULL = todos. Incluye cualquier tipo de equipo (es_cero lo distingue; filtrar con es_cero = 1 para CEROS). sistema_id = linea de la caja donde se leyo
--   (para filtrar por linea como hace energia_equipos_sistema: WHERE sistema_id = n). Sumar kwh por equipo da lo mismo que energia_equipos_sistema.kwh.
-- Columnas: instante, equipo_num, equipo_codigo, tipo_equipo, es_cero, sistema_id, wh, kwh, seg_marcha, arranques, trabajando (seg_marcha > 0).
-- Re-ejecutable. REVERSA: DROP FUNCTION red.energia_cero_por_instante;
-- ============================================================
CREATE OR ALTER FUNCTION red.energia_cero_por_instante (@desde DATETIME2(3), @hasta DATETIME2(3), @equipo_num SMALLINT)
RETURNS TABLE
AS
RETURN
SELECT x.instante, x.equipo_num, x.equipo_codigo, x.tipo_equipo,
       CAST(CASE WHEN x.tipo_grupo = 'CERO' THEN 1 ELSE 0 END AS BIT) AS es_cero,
       x.sistema_id, x.wh,
       CAST(x.wh / 1000.0 AS DECIMAL(12, 3)) AS kwh,
       CAST(x.seg AS INT) AS seg_marcha,
       CAST(x.arr AS INT) AS arranques,
       CAST(CASE WHEN x.seg > 0 THEN 1 ELSE 0 END AS BIT) AS trabajando
FROM (SELECT li.instante, eq.equipo_num, eq.codigo AS equipo_codigo, te.codigo AS tipo_equipo, te.grupo AS tipo_grupo, cj.sistema_id,
             SUM(CAST(ISNULL(li.energia_wh, 0) AS BIGINT)) AS wh,
             MAX(CAST(ISNULL(li.seg_marcha, 0) AS BIGINT)) AS seg,
             SUM(CAST(ISNULL(li.arranques, 0) AS INT))     AS arr
      FROM red.LecturasInversor5Min li
      JOIN red.Inversores iv ON iv.inversor_num = li.inversor_num
      JOIN red.Cajas cj      ON cj.caja_num = iv.caja_num
      JOIN planta.Equipos eq ON eq.equipo_num = li.equipo_num
      JOIN planta.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num
      WHERE li.equipo_num IS NOT NULL
        AND li.instante >= @desde AND li.instante < @hasta
        AND (@equipo_num IS NULL OR li.equipo_num = @equipo_num)
      GROUP BY li.instante, eq.equipo_num, eq.codigo, te.codigo, te.grupo, cj.sistema_id) x;
GO
