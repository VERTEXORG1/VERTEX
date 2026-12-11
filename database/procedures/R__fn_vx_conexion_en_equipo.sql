SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__fn_vx_conexion_en_equipo.sql   (F07 / rendimiento de la Bandeja; copia de R__fn_vx_conexion_en.sql para UN equipo)
-- Misma foto y mismas columnas que dbo.fn_vx_conexion_en(@instante), pero solo la fila del equipo @equipo_id (Equipos.equipo_id es UNIQUEIDENTIFIER).
-- Motivo: la Bandeja llama a la funcion por cada caso; cada llamada calculaba la foto de los 190 equipos (~1,6 s, 55.160 lecturas) y con un solo equipo cuesta ~1 ms.
-- Filtro empujado: el equipo se resuelve por la PK de Equipos (equipo_id) y de ahi en adelante todo el cuerpo trabaja con ESE eq.equipo_num
-- (ultima lectura <= @instante, conectado_desde, racha) y ese eq.equipo_id (ubicacion CERO), sin recorrer los demas equipos ni sus lecturas.
-- Diferencia con la original (unica): la condicion «un CERO solo sale si esta conectado» ya no llama a fn_vx_ubicacion_cero_en(@instante) (que calcula todos los CEROS).
-- Se inlino la misma regla para este equipo: fn_vx_ubicacion_cero_en da gana='S' (conectado) cuando la ultima lectura con sonda (a.instante) es >= la ultima senal de
-- BALIZA y >= el ultimo movimiento MANUAL (UbicacionesActivo con fuente distinta de BALIZA, ambos <= @instante; empate gana la sonda). Equivale a que NO exista
-- ninguna fila de UbicacionesActivo (tipo EQUIPO, este equipo, fuente no nula) con desde en (a.instante, @instante]. Si esa regla cambia en fn_vx_ubicacion_cero_en, cambiarla aqui tambien.
-- Ramas que NO se dejan fuera: todas las de la original aplican a un equipo; las huerfanas (toma + inversor sin equipo) no estan en esta funcion ni en la original
-- (la original parte de Equipos), por eso el llamador que busca por toma_id/inversor_num (casos sin equipo) sigue usando fn_vx_conexion_en.
-- Un punto sin nodo asignado sale con nodo NULL; un equipo inactivo, sin sonda leida o (CERO) desconectado no devuelve fila.
-- Re-ejecutable. Requiere V012, V017, V018, V024, V031 y V039 y la funcion fn_vx_conexion_en como referencia.
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_conexion_en_equipo (@instante DATETIME2(3), @equipo_id UNIQUEIDENTIFIER)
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
FROM dbo.Equipos eq                                                       -- filtro empujado: PK equipo_id, una sola fila
JOIN dbo.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num
CROSS APPLY (SELECT TOP (1) li.toma_num, li.inversor_num, li.instante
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
WHERE eq.equipo_id = @equipo_id
  AND eq.activo = 1
  AND (te.codigo <> 'CERO'
       OR NOT EXISTS (SELECT 1 FROM dbo.UbicacionesActivo u             -- CERO conectado = la sonda es la senal mas reciente (ver cabecera)
                      WHERE u.tipo_activo = 'EQUIPO' AND u.fuente IS NOT NULL
                        AND u.activo_id = CAST(eq.equipo_id AS VARCHAR(40))
                        AND u.desde > a.instante AND u.desde <= @instante));
GO
