-- 49_revertir_horas_equipo_doble_motor.sql (NO CORRIDO): restaura fn_vx_energia_linea a la version V031/V038 (SUM simple por equipo) y, si se corrio el paso 2, vuelve a sellar julio.
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
GO
CREATE OR ALTER FUNCTION dbo.fn_vx_energia_linea (@linea_id UNIQUEIDENTIFIER, @desde DATETIME2(3), @hasta DATETIME2(3))
RETURNS TABLE
AS
RETURN
SELECT eq.equipo_id, eq.equipo_num, eq.codigo AS equipo_codigo, te.codigo AS tipo_equipo,
       CAST(CASE WHEN te.codigo = 'CERO' THEN 1 ELSE 0 END AS BIT) AS es_cero, @linea_id AS linea_id,
       CAST(ISNULL(SUM(CAST(li.energia_wh AS BIGINT)), 0) / 1000.0 AS DECIMAL(12, 3)) AS kwh,
       CAST(ISNULL(SUM(CAST(li.seg_marcha AS BIGINT)), 0) AS INT)                   AS seg_marcha,
       CAST(ISNULL(SUM(CAST(li.arranques AS INT)), 0) AS INT)                       AS arranques,
       COUNT(li.instante)                                                           AS ventanas
FROM dbo.CajasInversores cj
JOIN dbo.Tomas tm                  ON tm.caja_id = cj.caja_id
JOIN dbo.LecturasInversor5min li   ON li.toma_num = tm.toma_num AND li.equipo_num IS NOT NULL
                                  AND li.instante >= @desde AND li.instante < @hasta
JOIN dbo.Equipos eq                ON eq.equipo_num = li.equipo_num
JOIN dbo.TiposEquipo te            ON te.tipo_equipo_num = eq.tipo_equipo_num
WHERE cj.linea_id = @linea_id
GROUP BY eq.equipo_id, eq.equipo_num, eq.codigo, te.codigo;
GO
-- Si se hizo el paso 2: EXEC dbo.sp_vx_produccion_corte_mes @mes = '2026-07-01', @instante = NULL, @devolver = 0;
