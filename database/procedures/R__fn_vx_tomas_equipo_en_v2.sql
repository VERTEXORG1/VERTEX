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
-- R__fn_vx_tomas_equipo_en_v2.sql   (F07, esquema v2)
-- ESCRITA, SIN APLICAR. TODAS las tomas (inversores) donde un equipo esta conectado en un instante, una fila por toma. Un CERO doble tiene dos: dbo.fn_vx_conexion_en_v2 / _equipo_v2
-- devuelven UNA fila por equipo (CROSS APPLY TOP 1 de la ultima lectura) y pierden la segunda toma; esta funcion no las reemplaza ni las cambia.
-- Regla de vigencia (la de fn_vx_conexion_en_v2 sobre v2.MovimientosEquipo): desde <= @instante AND (hasta IS NULL OR hasta > @instante), solo movimientos con inversor_num
-- (los de ubicacion no son tomas). Una fila por movimiento vigente; sin movimientos vigentes: ninguna fila. No filtra por Equipos.activo ni por la regla de CERO conectado
-- (es la foto de las TOMAS registradas; quien necesite esas reglas cruza con fn_vx_conexion_en_v2).
-- Columnas: equipo_num, movimiento_num, desde, inversor_num, inversor_serie, posicion_en_caja, caja_num, caja_codigo, caja_posicion, sistema_id, sistema_codigo, motor_id, funcion_motor_id.
--   motor_id = MovimientosEquipo.motor_id (V055) y funcion_motor_id = v2.Motores.funcion_motor_id de ese motor; NULL si el movimiento no trae motor.
-- Orden de lectura sugerido: ORDER BY caja_num, posicion_en_caja. Re-ejecutable (CREATE OR ALTER). REVERSA: DROP FUNCTION dbo.fn_vx_tomas_equipo_en_v2;
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_tomas_equipo_en_v2 (@instante DATETIME2(3), @equipo_num SMALLINT)
RETURNS TABLE
AS
RETURN
SELECT mv.equipo_num, mv.movimiento_num, mv.desde,
       iv.inversor_num, iv.serie AS inversor_serie, iv.posicion_en_caja,
       cj.caja_num, cj.codigo AS caja_codigo, cj.posicion AS caja_posicion,
       sx.sistema_id, sx.codigo AS sistema_codigo,
       mv.motor_id, mo.funcion_motor_id
FROM v2.MovimientosEquipo mv
JOIN v2.Inversores iv ON iv.inversor_num = mv.inversor_num
JOIN v2.Cajas cj      ON cj.caja_num = iv.caja_num
LEFT JOIN v2.Sistemas sx ON sx.sistema_id = cj.sistema_id
LEFT JOIN v2.Motores mo  ON mo.motor_id = mv.motor_id
WHERE mv.equipo_num = @equipo_num
  AND mv.inversor_num IS NOT NULL
  AND mv.desde <= @instante AND (mv.hasta IS NULL OR mv.hasta > @instante);
GO
SET NOEXEC OFF;
GO
