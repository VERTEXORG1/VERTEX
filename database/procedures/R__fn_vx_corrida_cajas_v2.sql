SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- guarda: solo VERTEX_V2
IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'Solo se aplica en VERTEX_V2 (base actual: %s).', 16, 1, N'otra');
    SET NOEXEC ON;
END;
GO

-- ============================================================
-- R__fn_vx_corrida_cajas_v2.sql   (F07, reemplaza a dbo.ProduccionTramoCajas)
-- ESCRITA, SIN APLICAR. Detalle de corrida por caja de un tramo de produccion, calculado desde los resumenes diarios:
--   una fila por caja de la linea del tramo (v2.Cajas.sistema_id = CorridasLote.sistema_id).
--   piezas, m2, perdida, obstruido_s (promedio ponderado por piezas) = de v2.ResumenDiarioCaja;
--   seg_marcha, arranques, kwh = suma de v2.ResumenDiarioEquipo de los inversores de la caja (v2.Inversores.caja_num);
--   horas = seg_marcha / 3600.
-- LIMITE (decision a confirmar): el resumen es DIARIO. Se suman los dias UTC que toca el tramo (de inicio_real o inicio_clic hasta
--   fin_real, cierre_clic o ahora). Si el tramo no cubre completos el primer o el ultimo dia, parcial = 1 y las cifras de esos
--   dias incluyen produccion de otros tramos de la misma linea ese dia. Para cifras exactas en los bordes, calcularlas con el
--   detalle de 5 min mientras siga en la base (DETALLE_MESES).
-- Un tramo sellado conserva sus totales en v2.CorridasLote; esta funcion solo da el desglose por caja.
-- REVERSA: DROP FUNCTION dbo.fn_vx_corrida_cajas_v2;
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_corrida_cajas_v2 (@tramo_id int)
RETURNS TABLE
AS
RETURN
WITH t AS (
    SELECT tr.tramo_id, tr.sistema_id,
           ISNULL(tr.inicio_real, tr.inicio_clic) AS ini,
           ISNULL(tr.fin_real, ISNULL(tr.cierre_clic, SYSUTCDATETIME())) AS fin
    FROM v2.CorridasLote tr
    WHERE tr.tramo_id = @tramo_id
),
cj AS (
    SELECT c.caja_num, c.posicion, t.tramo_id, CAST(t.ini AS date) AS d_ini, CAST(t.fin AS date) AS d_fin,
           CASE WHEN t.ini > CAST(CAST(t.ini AS date) AS datetime2(0))
                  OR t.fin < DATEADD(DAY, 1, CAST(CAST(t.fin AS date) AS datetime2(0))) THEN 1 ELSE 0 END AS parcial
    FROM t
    JOIN v2.Cajas c ON c.sistema_id = t.sistema_id
),
rc AS (
    SELECT cj.caja_num, SUM(r.piezas) AS piezas, SUM(r.m2) AS m2, SUM(r.perdida) AS perdida,
           SUM(r.obstruido_s * r.piezas) AS obs_pond, SUM(CASE WHEN r.obstruido_s IS NOT NULL THEN r.piezas END) AS pz_obs,
           COUNT(*) AS dias
    FROM cj
    JOIN v2.ResumenDiarioCaja r ON r.caja_num = cj.caja_num AND r.fecha >= cj.d_ini AND r.fecha <= cj.d_fin
    GROUP BY cj.caja_num
),
re AS (
    SELECT cj.caja_num, SUM(CAST(e.seg_marcha AS bigint)) AS seg_marcha, SUM(CAST(e.arranques AS bigint)) AS arranques, SUM(e.kwh) AS kwh
    FROM cj
    JOIN v2.Inversores i ON i.caja_num = cj.caja_num
    JOIN v2.ResumenDiarioEquipo e ON e.inversor_num = i.inversor_num AND e.fecha >= cj.d_ini AND e.fecha <= cj.d_fin
    GROUP BY cj.caja_num
)
SELECT cj.tramo_id, cj.caja_num, cj.posicion,
       CAST(rc.piezas AS int)                                              AS piezas,
       CAST(rc.m2 AS decimal(14, 3))                                       AS m2,
       CAST(rc.perdida AS int)                                             AS perdida,
       CAST(CASE WHEN rc.pz_obs > 0 THEN rc.obs_pond / rc.pz_obs END AS decimal(9, 3)) AS obstruido_s,
       CAST(ISNULL(re.seg_marcha, 0) AS bigint)                            AS seg_marcha,
       CAST(ISNULL(re.arranques, 0) AS bigint)                             AS arranques,
       CAST(re.kwh AS decimal(14, 3))                                      AS kwh,
       CAST(ISNULL(re.seg_marcha, 0) / 3600.0 AS decimal(12, 4))           AS horas,
       CAST(ISNULL(rc.dias, 0) AS int)                                     AS dias,
       CAST(cj.parcial AS bit)                                             AS parcial
FROM cj
LEFT JOIN rc ON rc.caja_num = cj.caja_num
LEFT JOIN re ON re.caja_num = cj.caja_num;
GO
SET NOEXEC OFF;
GO
