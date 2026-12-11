SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__fn_vx_conexion_en.sql   (F07 / S3, V031; reescrita por SONDA en V039, reglas del usuario 10/12/2026)
-- Foto de la conexion en un instante: cada equipo (CERO, motor de tramo o tipo nuevo) en la TOMA donde se leyo su sonda por ultima vez
-- (LecturasInversor5min.equipo_num, la lectura mas reciente <= @instante), con su caja, linea, inversor leido y el nodo de esa caja (AsignacionNodoCaja vigente).
-- El listado TomaInversorHistorial NO decide: solo informa motor_id / historial_id del punto, si lo hay. Sin ventanas ni tiempos fijos.
-- Un CERO cuya senal mas reciente es la baliza o un movimiento manual (fn_vx_ubicacion_cero_en) esta desconectado: no sale aqui.
-- conectado_desde = primera lectura de la racha actual del equipo en esa toma (desde que no se leyo en otra).
-- vw_NodoEquiposVigente = la misma foto ahora. Alimentan las casillas CERO/Tramo («En el nodo de...» primero), Red y nodos,
-- las graficas y los empalmes de mes. Un punto sin nodo asignado sale con nodo NULL. Un punto sin ninguna sonda leida no sale.
-- Re-ejecutable. Requiere V012, V017, V018, V024, V031 y V039.
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_conexion_en (@instante DATETIME2(3))
RETURNS TABLE
AS
RETURN
SELECT n.nodo_id, n.nodo_num, n.nombre AS nodo_nombre,
       cj.caja_id, cj.codigo AS caja_codigo, cj.posicion AS caja_posicion,
       ln.linea_id, ln.codigo AS linea_codigo,
       tm.toma_id, tm.toma_num, tm.numero AS toma_numero,
       iv.inversor_id, iv.inversor_num, iv.serie AS inversor_serie,
       h.historial_id, cd.conectado_desde,
       eq.equipo_id, eq.equipo_num, eq.codigo AS equipo_codigo,
       te.codigo AS tipo_equipo,
       CAST(CASE WHEN te.codigo = 'CERO' THEN 1 ELSE 0 END AS BIT) AS es_cero,
       h.motor_id, mo.funcion_motor_id,
       eq.tramo_id, tr.codigo AS tramo_codigo, tr.orden AS tramo_orden, tr.activo AS tramo_activo
FROM dbo.Equipos eq
JOIN dbo.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num
CROSS APPLY (SELECT TOP (1) li.toma_num, li.inversor_num
             FROM dbo.LecturasInversor5min li
             WHERE li.equipo_num = eq.equipo_num AND li.instante <= @instante
             ORDER BY li.instante DESC) a
JOIN dbo.Tomas tm            ON tm.toma_num = a.toma_num
JOIN dbo.CajasInversores cj  ON cj.caja_id = tm.caja_id
LEFT JOIN dbo.Inversores iv  ON iv.inversor_num = a.inversor_num
LEFT JOIN dbo.Lineas ln      ON ln.linea_id = cj.linea_id
LEFT JOIN dbo.TramosLinea tr ON tr.tramo_id = eq.tramo_id
OUTER APPLY (SELECT TOP (1) hh.historial_id, hh.motor_id
             FROM dbo.TomaInversorHistorial hh
             WHERE hh.toma_id = tm.toma_id AND hh.inversor_id = iv.inversor_id
               AND hh.desde <= @instante AND (hh.hasta IS NULL OR hh.hasta > @instante)
             ORDER BY hh.desde DESC) h                                  -- informativo (siembra): no decide donde esta el equipo
LEFT JOIN dbo.Motores mo     ON mo.motor_id = h.motor_id
OUTER APPLY (SELECT MIN(CAST(x.instante AS DATETIME2(3))) AS conectado_desde
             FROM dbo.LecturasInversor5min x
             WHERE x.equipo_num = eq.equipo_num AND x.toma_num = a.toma_num AND x.instante <= @instante
               AND x.instante > ISNULL((SELECT MAX(y.instante) FROM dbo.LecturasInversor5min y
                                        WHERE y.equipo_num = eq.equipo_num AND y.toma_num <> a.toma_num AND y.instante <= @instante),
                                       CAST('0001-01-01' AS DATETIME2(0)))) cd
LEFT JOIN dbo.AsignacionNodoCaja an ON an.caja_id = cj.caja_id
                                   AND an.desde <= @instante AND (an.hasta IS NULL OR an.hasta > @instante)
LEFT JOIN dbo.Nodos n        ON n.nodo_id = an.nodo_id
WHERE eq.activo = 1
  AND (te.codigo <> 'CERO'
       OR EXISTS (SELECT 1 FROM dbo.fn_vx_ubicacion_cero_en(@instante) u WHERE u.equipo_id = eq.equipo_id AND u.conectado = 1));
GO

CREATE OR ALTER VIEW dbo.vw_NodoEquiposVigente AS
SELECT c.*
FROM dbo.fn_vx_conexion_en(CAST(SYSUTCDATETIME() AS DATETIME2(3))) c;
GO
