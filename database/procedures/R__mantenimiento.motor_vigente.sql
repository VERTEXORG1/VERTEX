SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__mantenimiento.motor_vigente.sql   (F07, esquema v2; version de R__fn_vx_motor_vigente.sql)  ESCRITA, SIN APLICAR.
-- Motor montado en un equipo para una funcion en un instante: planta.AsignacionesEquipo (objeto motor) es el unico enlace con vigencia. Una fila (motor_id, motor_codigo, fecha_inicio, fecha_fin) o ninguna.
-- CAMBIO DE FIRMA: @equipo_id UNIQUEIDENTIFIER -> @equipo_num SMALLINT. EquipoMotorHistorial -> AsignacionesEquipo (desde/hasta); motor_id SMALLINT (antes guid).
-- Re-ejecutable. REVERSA: DROP FUNCTION mantenimiento.motor_vigente;
-- ============================================================
CREATE OR ALTER FUNCTION mantenimiento.motor_vigente (@equipo_num SMALLINT, @funcion_motor_id SMALLINT, @instante DATETIME2(3))
RETURNS TABLE
AS
RETURN
SELECT TOP (1) a.motor_id, m.codigo AS motor_codigo, a.desde AS fecha_inicio, a.hasta AS fecha_fin
FROM planta.AsignacionesEquipo a
JOIN mantenimiento.Motores m ON m.motor_id = a.motor_id
WHERE a.equipo_num = @equipo_num
  AND a.motor_id IS NOT NULL
  AND a.funcion_motor_id = @funcion_motor_id
  AND a.desde <= @instante
  AND (a.hasta IS NULL OR a.hasta > @instante)
ORDER BY a.desde DESC;
GO
