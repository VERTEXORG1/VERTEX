-- 49_corregir_horas_equipo_doble_motor.sql  (PROPUESTO, NO CORRIDO; revisa Opus antes del «sí»)
-- Causa: CERO de doble motor (CERO-053: inversores 171 y 172, sondas ..35 y ..5B, funcion_motor 1 y 2) da DOS lecturas por ventana con el mismo equipo_num.
-- fn_vx_energia_linea sumaba seg_marcha de ambas: horas del EQUIPO = suma de horas de motores (948 h en vez de ~474). kWh si debe sumarse (665,6 = 454,8 + 210,9).
-- Arreglo: la funcion agrupa primero por (equipo, instante): kWh = SUM, seg_marcha = MAX (equipo en marcha = union de motores), arranques = SUM (cada motor arranca),
--          ventanas = instantes distintos. Sin cambiar datos de origen (siembra, sondas y conexiones estan bien). Luego el sello se rehace con el procedimiento normal (paso 2).
-- Solo VERTEX_PRUEBA. Reversa: 49_revertir_horas_equipo_doble_motor.sql. El mismo texto debe pasar a procedures/R__fn_vx_energia_linea.sql al aprobarse.
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
-- Guarda: el estado esperado ANTES del arreglo (si ya cambio, no corre)
IF (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE inversor_num IN (170, 171, 172)) <> 17064
   OR (SELECT COUNT(*) FROM (SELECT equipo_num, instante FROM dbo.LecturasInversor5min WHERE equipo_num IS NOT NULL GROUP BY equipo_num, instante HAVING COUNT(DISTINCT inversor_num) > 1) d) <> 5688
   OR (SELECT seg_marcha FROM dbo.ProduccionLoteEquipo WHERE equipo_num = 205 AND mes = '2026-07-01') <> 3410922
    THROW 50001, N'Estado distinto al esperado (17064 lecturas 170-172, 5688 instantes con 2 inversores, 205 con 3410922 s): no se aplica.', 1;
GO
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
-- Verificacion inmediata (solo lectura): 205 debe dar ~473,9 h y 665,6 kWh; los demas CEROS no cambian
SELECT e.equipo_codigo, e.kwh, e.seg_marcha / 3600.0 AS horas, e.arranques, e.ventanas
FROM dbo.Lineas l CROSS APPLY dbo.fn_vx_energia_linea(l.linea_id, '2026-07-01T05:00:00', '2026-08-01T05:00:00') e WHERE l.numero = 2 ORDER BY e.equipo_codigo;
GO
-- PASO 2 (aparte, con «sí» nuevo; modo demo = 1 rehace las filas CORTE_MES): sello de julio por el procedimiento normal, igual que 34_aplicar_V034.sh
--   EXEC dbo.sp_vx_produccion_corte_mes @mes = '2026-07-01', @instante = NULL, @devolver = 0;
--   Esperado: ProduccionLoteEquipo 205 seg_marcha ~1.705.4xx (no 3.410.922); ProduccionLoteMes lote 158 horas_marcha_ceros ~2368,7 (antes 2842,67).
