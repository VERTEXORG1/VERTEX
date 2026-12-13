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
-- R__fn_vx_energia_linea_v2.sql  (F07, esquema v2; requiere V051, V052)
-- Version _v2 de fn_vx_energia_linea: energia y marcha de TODO equipo con inversor de un sistema (linea) en [@desde, @hasta): una fila por equipo, por SONDA (regla V032):
-- lectura (v2.LecturasInversor5min con equipo_num) -> inversor -> caja del sistema. Lecturas huerfanas (equipo_num NULL) no cuentan.
-- CAMBIOS: @linea_id guid -> @sistema_id smallint; CajasInversores/Tomas -> Cajas/Inversores (toma_num -> inversor_num); sin equipo_id (se usa equipo_num); columna linea_id -> sistema_id.
-- Columnas: equipo_num, equipo_codigo, tipo_equipo, es_cero, sistema_id, kwh, seg_marcha, arranques, ventanas. Re-ejecutable.
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_energia_linea_v2 (@sistema_id SMALLINT, @desde DATETIME2(3), @hasta DATETIME2(3))
RETURNS TABLE
AS
RETURN
SELECT x.equipo_num, x.equipo_codigo, x.tipo_equipo,
       CAST(CASE WHEN x.tipo_grupo = 'CERO' THEN 1 ELSE 0 END AS BIT) AS es_cero, @sistema_id AS sistema_id,
       CAST(ISNULL(SUM(x.wh), 0) / 1000.0 AS DECIMAL(12, 3)) AS kwh,
       CAST(ISNULL(SUM(x.seg), 0) AS INT)                     AS seg_marcha,
       CAST(ISNULL(SUM(x.arr), 0) AS INT)                     AS arranques,
       COUNT(x.instante)                                      AS ventanas
FROM (SELECT eq.equipo_num, eq.codigo AS equipo_codigo, te.codigo AS tipo_equipo, te.grupo AS tipo_grupo, li.instante,
             SUM(CAST(ISNULL(li.energia_wh, 0) AS BIGINT)) AS wh,
             MAX(CAST(ISNULL(li.seg_marcha, 0) AS BIGINT)) AS seg,
             SUM(CAST(ISNULL(li.arranques, 0) AS INT))     AS arr
      FROM v2.Cajas cj
      JOIN v2.Inversores iv ON iv.caja_num = cj.caja_num
      JOIN v2.LecturasInversor5min li ON li.inversor_num = iv.inversor_num AND li.equipo_num IS NOT NULL AND li.instante >= @desde AND li.instante < @hasta
      JOIN v2.Equipos eq ON eq.equipo_num = li.equipo_num
      JOIN v2.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num
      WHERE cj.sistema_id = @sistema_id
      GROUP BY eq.equipo_num, eq.codigo, te.codigo, te.grupo, li.instante) x
GROUP BY x.equipo_num, x.equipo_codigo, x.tipo_equipo, x.tipo_grupo;
GO
