SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__fn_vx_conexion_en.sql   (F07 / S3, V031)
-- Foto de la conexion en un instante: por nodo (AsignacionNodoCaja vigente) su caja, cada punto (toma) con inversor
-- (TomaInversorHistorial vigente) y el equipo que mueve: CEROS y motores de tramo por igual (un tipo nuevo entra solo).
-- vw_NodoEquiposVigente = la misma foto ahora. Alimentan las casillas CERO/Tramo («En el nodo de...» primero), Red y
-- nodos, las graficas y los empalmes de mes.
-- Vigencia: desde <= @instante < hasta (hasta NULL = abierta). Un punto sin nodo asignado sale con nodo NULL.
-- Re-ejecutable. Requiere V012, V017, V018 y V031.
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
       h.historial_id, h.desde AS conectado_desde,
       eq.equipo_id, eq.equipo_num, eq.codigo AS equipo_codigo,
       te.codigo AS tipo_equipo,
       CAST(CASE WHEN te.codigo = 'CERO' THEN 1 ELSE 0 END AS BIT) AS es_cero,
       h.motor_id, mo.funcion_motor_id,
       eq.tramo_id, tr.codigo AS tramo_codigo, tr.orden AS tramo_orden, tr.activo AS tramo_activo
FROM dbo.TomaInversorHistorial h
JOIN dbo.Tomas tm            ON tm.toma_id = h.toma_id
JOIN dbo.CajasInversores cj  ON cj.caja_id = tm.caja_id
JOIN dbo.Inversores iv       ON iv.inversor_id = h.inversor_id
LEFT JOIN dbo.Lineas ln      ON ln.linea_id = cj.linea_id
LEFT JOIN dbo.Equipos eq     ON eq.equipo_id = h.equipo_id
LEFT JOIN dbo.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num
LEFT JOIN dbo.Motores mo     ON mo.motor_id = h.motor_id
LEFT JOIN dbo.TramosLinea tr ON tr.tramo_id = eq.tramo_id
LEFT JOIN dbo.AsignacionNodoCaja a ON a.caja_id = cj.caja_id
                                  AND a.desde <= @instante AND (a.hasta IS NULL OR a.hasta > @instante)
LEFT JOIN dbo.Nodos n        ON n.nodo_id = a.nodo_id
WHERE h.desde <= @instante AND (h.hasta IS NULL OR h.hasta > @instante);
GO

CREATE OR ALTER VIEW dbo.vw_NodoEquiposVigente AS
SELECT c.*
FROM dbo.fn_vx_conexion_en(CAST(SYSUTCDATETIME() AS DATETIME2(3))) c;
GO
