SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__fn_vx_motor_vigente.sql   (F07 / S3, V031)
-- Motor montado en un equipo para una funcion en un instante: EquipoMotorHistorial es el unico enlace con vigencia
-- (Motores no lleva equipo_id). Una fila (motor_id, motor_codigo, fecha_inicio, fecha_fin) o ninguna.
-- La usan el bloque 4 (motor por instante en sesiones y eventos), fn_vx_lecturas_equipo_conexion y el verificador.
-- Re-ejecutable. Requiere V018.
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_motor_vigente (@equipo_id UNIQUEIDENTIFIER, @funcion_motor_id SMALLINT, @instante DATETIME2(3))
RETURNS TABLE
AS
RETURN
SELECT TOP (1) h.motor_id, m.codigo AS motor_codigo, h.fecha_inicio, h.fecha_fin
FROM dbo.EquipoMotorHistorial h
JOIN dbo.Motores m ON m.motor_id = h.motor_id
WHERE h.equipo_id = @equipo_id
  AND h.funcion_motor_id = @funcion_motor_id
  AND h.fecha_inicio <= @instante
  AND (h.fecha_fin IS NULL OR h.fecha_fin > @instante)
ORDER BY h.fecha_inicio DESC;
GO
