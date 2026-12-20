SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__red.conexiones_en_rango.sql   (F07, V095; decision 122)   ESCRITA, SIN APLICAR.
-- FUENTE UNICA de "donde estuvo conectado un equipo": los movimientos (planta.MovimientosEquipo). Una fila por movimiento que toca el rango y por inversor/punto
-- (un CERO doble trae dos movimientos de inversor = dos filas). Tambien salen los movimientos de ubicacion (inversor_num NULL, ubicacion_id con valor: banco/fuera de linea);
-- quien solo quiera tomas filtra inversor_num IS NOT NULL. Misma semantica que LUGAR_EN de arbol.repository.ts y que red.tomas_de_equipo_en_instante.
-- Solape: mv.desde < @hasta AND (mv.hasta IS NULL OR mv.hasta > @desde). INSTANTE (@desde >= @hasta): mv.desde <= @hasta AND (mv.hasta IS NULL OR mv.hasta > @hasta)
--   (igual que red.conexion_en_instante: el movimiento que empieza justo en @hasta ya esta vigente, el que termina justo ahi no).
-- Columnas recortadas al rango: desde_efectivo = max(mv.desde, @desde); hasta_efectivo = min(ISNULL(mv.hasta, @hasta), @hasta).
-- RESPALDO: si el equipo no tiene NINGUN movimiento en el rango, una fila (origen = 'RESPALDO') con el inversor de su ultima lectura DENTRO del rango
--   (red.LecturasInversor5Min, como red.conexion_en_instante pero acotada al rango); desde_efectivo/hasta_efectivo = el rango completo; sin movimiento, motor ni ubicacion.
-- @equipo_num NULL = todos los equipos. Columnas: origen, movimiento_num, equipo_num, equipo_codigo, desde_efectivo, hasta_efectivo, inversor_num, posicion_en_caja (punto),
--   caja_num, caja_codigo, sistema_id, sistema_codigo (linea), ubicacion_id, ubicacion_codigo, ubicacion_tipo (banco...), fuente, motor_id.
-- Indice de apoyo: IX_v2_Mov_equipo_desde (V095). Re-ejecutable (CREATE OR ALTER). REVERSA: DROP FUNCTION red.conexiones_en_rango;
-- ============================================================
CREATE OR ALTER FUNCTION red.conexiones_en_rango (@desde DATETIME2(3), @hasta DATETIME2(3), @equipo_num SMALLINT)
RETURNS TABLE
AS
RETURN
SELECT CAST('MOVIMIENTO' AS VARCHAR(10)) AS origen, mv.movimiento_num, mv.equipo_num, eq.codigo AS equipo_codigo,
       CASE WHEN mv.desde > @desde THEN mv.desde ELSE CAST(@desde AS DATETIME2(7)) END AS desde_efectivo,
       CASE WHEN ISNULL(mv.hasta, @hasta) < @hasta THEN mv.hasta ELSE CAST(@hasta AS DATETIME2(7)) END AS hasta_efectivo,
       mv.inversor_num, iv.posicion_en_caja, cj.caja_num, cj.codigo AS caja_codigo,
       sx.sistema_id, sx.codigo AS sistema_codigo,
       mv.ubicacion_id, ub.codigo AS ubicacion_codigo, ub.tipo AS ubicacion_tipo,
       mv.fuente, mv.motor_id
FROM planta.MovimientosEquipo mv
JOIN planta.Equipos eq ON eq.equipo_num = mv.equipo_num
LEFT JOIN red.Inversores iv   ON iv.inversor_num = mv.inversor_num
LEFT JOIN red.Cajas cj        ON cj.caja_num = iv.caja_num
LEFT JOIN planta.Sistemas sx  ON sx.sistema_id = cj.sistema_id
LEFT JOIN planta.Ubicaciones ub ON ub.ubicacion_id = mv.ubicacion_id
WHERE (@equipo_num IS NULL OR mv.equipo_num = @equipo_num)
  AND mv.desde <= @hasta
  AND (mv.desde < @hasta OR @desde >= @hasta)
  AND (mv.hasta IS NULL OR mv.hasta > @desde)
UNION ALL
SELECT 'RESPALDO', CAST(NULL AS INT), eq.equipo_num, eq.codigo,
       CAST(@desde AS DATETIME2(7)), CAST(@hasta AS DATETIME2(7)),
       a.inversor_num, iv.posicion_en_caja, cj.caja_num, cj.codigo,
       sx.sistema_id, sx.codigo,
       CAST(NULL AS SMALLINT), CAST(NULL AS VARCHAR(30)), CAST(NULL AS VARCHAR(30)),
       CAST(NULL AS VARCHAR(10)), CAST(NULL AS SMALLINT)
FROM planta.Equipos eq
CROSS APPLY (SELECT TOP (1) li.inversor_num
             FROM red.LecturasInversor5Min li
             WHERE li.equipo_num = eq.equipo_num AND li.instante >= @desde AND li.instante <= @hasta
             ORDER BY li.instante DESC) a
JOIN red.Inversores iv ON iv.inversor_num = a.inversor_num
JOIN red.Cajas cj      ON cj.caja_num = iv.caja_num
LEFT JOIN planta.Sistemas sx ON sx.sistema_id = cj.sistema_id
WHERE (@equipo_num IS NULL OR eq.equipo_num = @equipo_num)
  AND NOT EXISTS (SELECT 1 FROM planta.MovimientosEquipo m2
                  WHERE m2.equipo_num = eq.equipo_num
                    AND m2.desde <= @hasta AND (m2.desde < @hasta OR @desde >= @hasta)
                    AND (m2.hasta IS NULL OR m2.hasta > @desde));
GO
