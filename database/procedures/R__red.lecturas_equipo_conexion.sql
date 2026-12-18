SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__red.lecturas_equipo_conexion.sql   (F07, esquema v2; version de R__fn_vx_lecturas_equipo_conexion.sql)  ESCRITA, SIN APLICAR.
-- Filas de la tabla ancha red.LecturasInversor5Min de un equipo en [@desde, @hasta), cada una con la conexion vigente EN SU INSTANTE: inversor (la toma vieja), caja, sistema,
-- movimiento, motor y funcion. Un CERO movido de caja a mitad del dia sale con la caja de cada ventana.
-- CAMBIOS: li.* ya trae sonda_id e inversor_num; toma_numero -> posicion_en_caja; caja_id -> caja_num; linea_* -> sistema_*; historial_id -> movimiento_num; nodo_id/nodo_num desaparecen
--   (el nodo ESP32 es la caja). Sin Tomas/TomaInversorHistorial/AsignacionNodoCaja. @equipo_num ya era SMALLINT.
-- Regla del motor/sonda (usuario): motor = MovimientosEquipo.motor_id del inversor del equipo en ese instante -> su funcion -> sonda_funcion_id = sonda del MISMO equipo y de ESA funcion
--   (AsignacionesEquipo vigente; columna NUEVA, distinta de li.sonda_id que es la sonda que envio la lectura). Sin motor en el movimiento: funcion de la sonda de la lectura (evidencia).
--   Diferencia con la vieja: el movimiento se busca por (equipo, inversor), antes por (toma, inversor).
-- Re-ejecutable. REVERSA: DROP FUNCTION red.lecturas_equipo_conexion;
-- ============================================================
CREATE OR ALTER FUNCTION red.lecturas_equipo_conexion (@equipo_num SMALLINT, @desde DATETIME2(0), @hasta DATETIME2(0))
RETURNS TABLE
AS
RETURN
SELECT li.*,
       iv.posicion_en_caja, cj.caja_num AS caja_num, cj.codigo AS caja_codigo, sx.sistema_id, sx.codigo AS sistema_codigo, iv.serie AS inversor_serie,
       h.movimiento_num,
       COALESCE(fm.motor_id, fs.motor_id) AS motor_id, COALESCE(fm.funcion_motor_id, fs.funcion_motor_id) AS funcion_motor_id,
       sf.sonda_id AS sonda_funcion_id
FROM red.LecturasInversor5Min li
JOIN red.Inversores iv ON iv.inversor_num = li.inversor_num
JOIN red.Cajas cj      ON cj.caja_num = iv.caja_num
LEFT JOIN planta.Sistemas sx ON sx.sistema_id = cj.sistema_id
OUTER APPLY (SELECT TOP (1) mv.movimiento_num, mv.motor_id
             FROM planta.MovimientosEquipo mv
             WHERE mv.equipo_num = li.equipo_num AND mv.inversor_num = li.inversor_num
               AND mv.desde <= li.instante AND (mv.hasta IS NULL OR mv.hasta > li.instante)
             ORDER BY mv.desde DESC) h
OUTER APPLY (SELECT mo.motor_id, mo.funcion_motor_id FROM mantenimiento.Motores mo WHERE mo.motor_id = h.motor_id) fm
OUTER APPLY (SELECT TOP (1) m.motor_id, s.funcion_motor_id           -- solo si el movimiento no trae motor
             FROM planta.AsignacionesEquipo s
             LEFT JOIN planta.AsignacionesEquipo m ON m.equipo_num = s.equipo_num AND m.motor_id IS NOT NULL
                  AND m.funcion_motor_id = s.funcion_motor_id AND m.desde <= li.instante AND (m.hasta IS NULL OR m.hasta > li.instante)
             WHERE s.sonda_id = li.sonda_id AND s.equipo_num = li.equipo_num
               AND s.desde <= li.instante AND (s.hasta IS NULL OR s.hasta > li.instante)
             ORDER BY s.desde DESC) fs
OUTER APPLY (SELECT TOP (1) q.sonda_id
             FROM planta.AsignacionesEquipo q
             WHERE q.equipo_num = li.equipo_num AND q.sonda_id IS NOT NULL AND q.desde <= li.instante AND (q.hasta IS NULL OR q.hasta > li.instante)
               AND q.funcion_motor_id = COALESCE(fm.funcion_motor_id, fs.funcion_motor_id)
             ORDER BY q.desde DESC) sf
WHERE li.equipo_num = @equipo_num AND li.instante >= @desde AND li.instante < @hasta;
GO
