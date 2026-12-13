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
-- R__fn_vx_corrida_ceros_v2.sql  (F07, esquema v2; reemplaza al desglose por CERO de ProduccionTramoCajas)
-- ESCRITA, SIN APLICAR. Por corrida (@tramo_id de v2.CorridasLote): una fila por CERO (equipo_num), caja y rol, EXACTA en la ventana real [inicio_real, fin_real) (fin_real NULL = ahora UTC).
--   Fuente: v2.LecturasInversor5min de los inversores de las cajas del sistema de la corrida, con equipo_num atribuido por sonda y tipo de equipo CERO.
--   Recorte de bordes: la lectura de 5 min con instante = fin de ventana cubre (instante-5 min, instante]; cada valor se multiplica por la fraccion de esa ventana que cae dentro
--   de la corrida (kwh, seg_marcha, ah, arranques). Las ventanas completas pesan 1; no hay prorrateo entre meses ni entre equipos.
--   rol_cero (BOMBA | AGITADOR ...): v2.MovimientosEquipo vigente en el instante (equipo, inversor) -> motor_id -> Motores.funcion_motor_id -> FuncionesMotor.codigo
--   (no usa MovimientosEquipo.rol, que esta NULL). NULL si el movimiento no trae motor.
-- Columnas: tramo_id, equipo_num, cero_codigo, caja_num, caja_codigo, posicion, rol_cero, kwh, seg_marcha, horas, ah (corr_prom_ca/100 x seg / 3600), arranques, ventanas.
-- DIFERENCIA con lo sellado (ProduccionLoteEquipo / fn_vx_energia_linea_v2, que cortan por instante >= desde y < hasta sin fraccion): solo en los bordes de la corrida y del mes (< 1 ventana).
-- REVERSA: DROP FUNCTION dbo.fn_vx_corrida_ceros_v2;
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_corrida_ceros_v2 (@tramo_id INT)
RETURNS TABLE
AS
RETURN
WITH t AS (
    SELECT tr.tramo_id, l.sistema_id, tr.inicio_real AS ini,
           COALESCE(tr.fin_real, CAST(SYSUTCDATETIME() AS DATETIME2(3))) AS fin
    FROM v2.CorridasLote tr
    JOIN v2.ProduccionLotes l ON l.lote_id = tr.lote_id
    WHERE tr.tramo_id = @tramo_id AND tr.inicio_real IS NOT NULL
),
w AS (
    SELECT t.tramo_id, eq.equipo_num, eq.codigo AS cero_codigo, cj.caja_num, cj.codigo AS caja_codigo, cj.posicion,
           fm.codigo AS rol_cero, o.f,
           CAST(ISNULL(li.energia_wh, 0) AS BIGINT) AS wh, CAST(ISNULL(li.seg_marcha, 0) AS BIGINT) AS seg,
           CAST(ISNULL(li.corr_prom_ca, 0) AS BIGINT) AS corr, CAST(ISNULL(li.arranques, 0) AS INT) AS arr
    FROM t
    JOIN v2.Cajas cj ON cj.sistema_id = t.sistema_id
    JOIN v2.Inversores iv ON iv.caja_num = cj.caja_num
    JOIN v2.LecturasInversor5min li ON li.inversor_num = iv.inversor_num AND li.equipo_num IS NOT NULL
                                   AND li.instante > t.ini AND DATEADD(MINUTE, -5, li.instante) < t.fin
    JOIN v2.Equipos eq ON eq.equipo_num = li.equipo_num
    JOIN v2.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num AND te.codigo LIKE 'CERO%'
    CROSS APPLY (SELECT CAST(DATEDIFF_BIG(MILLISECOND,
                        CASE WHEN DATEADD(MINUTE, -5, li.instante) > t.ini THEN DATEADD(MINUTE, -5, li.instante) ELSE t.ini END,
                        CASE WHEN li.instante < t.fin THEN li.instante ELSE t.fin END) / 300000.0 AS DECIMAL(9, 6)) AS f) o
    OUTER APPLY (SELECT TOP (1) mo.funcion_motor_id
                 FROM v2.MovimientosEquipo me
                 JOIN v2.Motores mo ON mo.motor_id = me.motor_id
                 WHERE me.equipo_num = eq.equipo_num AND me.inversor_num = li.inversor_num AND me.motor_id IS NOT NULL
                   AND me.desde <= li.instante AND (me.hasta IS NULL OR me.hasta > li.instante)
                 ORDER BY me.desde DESC) mv
    LEFT JOIN v2.FuncionesMotor fm ON fm.funcion_motor_id = mv.funcion_motor_id AND fm.tipo_equipo_num = eq.tipo_equipo_num
)
SELECT w.tramo_id, w.equipo_num, w.cero_codigo, w.caja_num, w.caja_codigo, w.posicion, w.rol_cero,
       CAST(SUM(w.wh * w.f) / 1000.0 AS DECIMAL(12, 3))               AS kwh,
       CAST(SUM(w.seg * w.f) AS DECIMAL(14, 2))                       AS seg_marcha,
       CAST(SUM(w.seg * w.f) / 3600.0 AS DECIMAL(12, 4))              AS horas,
       CAST(SUM(w.corr * w.seg * w.f) / 100.0 / 3600.0 AS DECIMAL(14, 4)) AS ah,
       CAST(ROUND(SUM(w.arr * w.f), 0) AS INT)                        AS arranques,
       COUNT(*)                                                       AS ventanas
FROM w
GROUP BY w.tramo_id, w.equipo_num, w.cero_codigo, w.caja_num, w.caja_codigo, w.posicion, w.rol_cero;
GO

SET NOEXEC OFF;
GO
