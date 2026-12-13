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
-- R__fn_vx_conexion_en_equipo_v2.sql   (F07, esquema v2; version de R__fn_vx_conexion_en_equipo.sql)  ESCRITA, SIN APLICAR.
-- Misma foto y columnas que dbo.fn_vx_conexion_en_v2(@instante) pero solo la fila del equipo @equipo_num (la Bandeja la llama por caso; con un equipo cuesta ~1 ms).
-- CAMBIO DE FIRMA: @equipo_id UNIQUEIDENTIFIER -> @equipo_num SMALLINT. Columnas: las de fn_vx_conexion_en_v2 (caja_num, sistema_id, inversor_num, posicion_en_caja, movimiento_num, equipo_num ...; sin nodo).
-- Regla del motor/sonda (usuario): motor = MovimientosEquipo.motor_id del inversor donde esta el equipo -> su funcion -> sonda_id = sonda del MISMO equipo y de ESA funcion (AsignacionesEquipo vigente).
--   Solo si el movimiento no trae motor se cae a la funcion de la sonda de la ultima lectura.
-- Un CERO solo sale si esta conectado: se inlina la regla de fn_vx_ubicacion_cero_en_v2 (la sonda es la senal mas reciente) = no hay movimiento de UBICACION del equipo con desde en (ultima lectura, @instante].
--   Si esa regla cambia en fn_vx_ubicacion_cero_en_v2, cambiarla aqui. Sin sonda leida o equipo inactivo: sin fila. Re-ejecutable. REVERSA: DROP FUNCTION dbo.fn_vx_conexion_en_equipo_v2;
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_conexion_en_equipo_v2 (@instante DATETIME2(3), @equipo_num SMALLINT)
RETURNS TABLE
AS
RETURN
SELECT cj.caja_num, cj.codigo AS caja_codigo, cj.posicion AS caja_posicion,
       sx.sistema_id, sx.codigo AS sistema_codigo,
       iv.inversor_num, iv.serie AS inversor_serie, iv.posicion_en_caja,
       h.movimiento_num, cd.conectado_desde,
       eq.equipo_num, eq.codigo AS equipo_codigo,
       te.grupo AS tipo_equipo,
       CAST(CASE WHEN te.grupo = 'CERO' THEN 1 ELSE 0 END AS BIT) AS es_cero,
       COALESCE(fm.motor_id, fs.motor_id) AS motor_id, COALESCE(fm.funcion_motor_id, fs.funcion_motor_id) AS funcion_motor_id,
       sx2.sonda_id,
       eq.tramo_id, tr.codigo AS tramo_codigo, tr.orden AS tramo_orden, tr.activo AS tramo_activo
FROM v2.Equipos eq                                                       -- filtro empujado: PK equipo_num, una sola fila
JOIN v2.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num
CROSS APPLY (SELECT TOP (1) li.inversor_num, li.sonda_id, li.instante
             FROM v2.LecturasInversor5min li
             WHERE li.equipo_num = eq.equipo_num AND li.instante <= @instante
             ORDER BY li.instante DESC) a
JOIN v2.Inversores iv ON iv.inversor_num = a.inversor_num
JOIN v2.Cajas cj      ON cj.caja_num = iv.caja_num
LEFT JOIN v2.Sistemas sx ON sx.sistema_id = cj.sistema_id
LEFT JOIN v2.Tramos tr   ON tr.tramo_id = eq.tramo_id
OUTER APPLY (SELECT TOP (1) mv.movimiento_num, mv.motor_id
             FROM v2.MovimientosEquipo mv
             WHERE mv.equipo_num = eq.equipo_num AND mv.inversor_num = iv.inversor_num
               AND mv.desde <= @instante AND (mv.hasta IS NULL OR mv.hasta > @instante)
             ORDER BY mv.desde DESC) h                                  -- informativo: no decide donde esta el equipo
OUTER APPLY (SELECT mo.motor_id, mo.funcion_motor_id FROM v2.Motores mo WHERE mo.motor_id = h.motor_id) fm
OUTER APPLY (SELECT TOP (1) m.motor_id, s.funcion_motor_id           -- solo si el movimiento no trae motor
             FROM v2.AsignacionesEquipo s
             LEFT JOIN v2.AsignacionesEquipo m ON m.equipo_num = s.equipo_num AND m.motor_id IS NOT NULL
                  AND m.funcion_motor_id = s.funcion_motor_id AND m.desde <= @instante AND (m.hasta IS NULL OR m.hasta > @instante)
             WHERE s.sonda_id = a.sonda_id AND s.equipo_num = eq.equipo_num
               AND s.desde <= @instante AND (s.hasta IS NULL OR s.hasta > @instante)
             ORDER BY s.desde DESC) fs
OUTER APPLY (SELECT TOP (1) q.sonda_id
             FROM v2.AsignacionesEquipo q
             WHERE q.equipo_num = eq.equipo_num AND q.sonda_id IS NOT NULL AND q.desde <= @instante AND (q.hasta IS NULL OR q.hasta > @instante)
               AND q.funcion_motor_id = COALESCE(fm.funcion_motor_id, fs.funcion_motor_id)
             ORDER BY q.desde DESC) sx2
OUTER APPLY (SELECT MIN(CAST(x.instante AS DATETIME2(3))) AS conectado_desde
             FROM v2.LecturasInversor5min x
             WHERE x.equipo_num = eq.equipo_num AND x.inversor_num = a.inversor_num AND x.instante <= @instante
               AND x.instante > ISNULL((SELECT MAX(y.instante) FROM v2.LecturasInversor5min y
                                        WHERE y.equipo_num = eq.equipo_num AND y.inversor_num <> a.inversor_num AND y.instante <= @instante),
                                       CAST('0001-01-01' AS DATETIME2(0)))) cd
WHERE eq.equipo_num = @equipo_num
  AND eq.activo = 1
  AND (te.grupo <> 'CERO'
       OR NOT EXISTS (SELECT 1 FROM v2.MovimientosEquipo u             -- CERO conectado = la sonda es la senal mas reciente (ver cabecera)
                      WHERE u.equipo_num = eq.equipo_num AND u.ubicacion_id IS NOT NULL
                        AND u.desde > a.instante AND u.desde <= @instante));
GO
