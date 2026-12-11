SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__fn_vx_lecturas_equipo_conexion.sql   (F07 / S3, V031; antes fn_vx_lecturas_cero, dec. 111. Distinta de fn_vx_lecturas_equipo de S2)
-- [V038] La caja y la linea de cada fila salen de la TOMA donde se leyo (li.toma_num: la caja donde el nodo detecto la sonda), no del listado.
-- Filas de la tabla ancha (LecturasInversor5min) de cualquier equipo (CERO, motor de tramo o tipo nuevo) en [@desde, @hasta), cada una con
-- la conexion vigente EN SU INSTANTE: punto (toma), caja, linea, inversor, motor_id y funcion_motor_id
-- (TomaInversorHistorial) y nodo (AsignacionNodoCaja). Un CERO movido de caja a mitad del dia sale con la caja de cada
-- ventana; un equipo movido de linea sale con la linea de cada ventana. Base del contrato de series de S4 (Dashboard T1/T2, Equipos, Graficas).
-- Re-ejecutable. Requiere V012, V017, V018, V020 y V031.
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_lecturas_equipo_conexion (@equipo_num SMALLINT, @desde DATETIME2(0), @hasta DATETIME2(0))
RETURNS TABLE
AS
RETURN
SELECT li.*,
       x.historial_id, x.toma_numero, x.caja_id, x.caja_codigo, x.linea_id, x.linea_codigo, x.inversor_serie,
       x.motor_id, x.funcion_motor_id, x.nodo_id, x.nodo_num
FROM dbo.LecturasInversor5min li
JOIN dbo.Equipos eq ON eq.equipo_num = li.equipo_num
OUTER APPLY (
    SELECT TOP (1) h.historial_id, tm.numero AS toma_numero, cj.caja_id, cj.codigo AS caja_codigo, ln.linea_id, ln.codigo AS linea_codigo,
           iv.serie AS inversor_serie, h.motor_id, mo.funcion_motor_id, n.nodo_id, n.nodo_num
    FROM dbo.Tomas tm
    JOIN dbo.CajasInversores cj      ON cj.caja_id = tm.caja_id
    LEFT JOIN dbo.Inversores iv      ON iv.inversor_num = li.inversor_num
    LEFT JOIN dbo.TomaInversorHistorial h ON h.toma_id = tm.toma_id AND h.inversor_id = iv.inversor_id       -- [V038] solo informa motor_id/historial_id; no decide la caja
                                    AND h.desde <= li.instante AND (h.hasta IS NULL OR h.hasta > li.instante)
    LEFT JOIN dbo.Lineas ln          ON ln.linea_id = cj.linea_id
    LEFT JOIN dbo.Motores mo         ON mo.motor_id = h.motor_id
    LEFT JOIN dbo.AsignacionNodoCaja a ON a.caja_id = cj.caja_id
                                      AND a.desde <= li.instante AND (a.hasta IS NULL OR a.hasta > li.instante)
    LEFT JOIN dbo.Nodos n            ON n.nodo_id = a.nodo_id
    WHERE tm.toma_num = li.toma_num
    ORDER BY h.desde DESC
) x
WHERE li.equipo_num = @equipo_num AND li.instante >= @desde AND li.instante < @hasta;
GO
