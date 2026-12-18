SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__red.conexion_en_instante.sql   (F07, esquema v2; requiere V050-V053)
-- Foto de la conexion en un instante: cada equipo activo (CERO, motor de tramo o tipo nuevo) en el INVERSOR donde se leyo su sonda por
-- ultima vez (red.LecturasInversor5Min.equipo_num, lectura mas reciente <= @instante). Misma logica que dbo.fn_vx_conexion_en.
-- CAMBIOS DE COLUMNAS (guid -> numero): toma_id/toma_num/toma_numero -> inversor_num / posicion_en_caja (la toma vieja ES el inversor v2);
--   inversor_id e inversor_num fisico viejo desaparecen; caja_id -> caja_num; linea_id/linea_codigo -> sistema_id/sistema_codigo;
--   equipo_id desaparece (equipo_num); nodo_id/nodo_num/nodo_nombre -> desaparecen: el nodo ESP32 es la caja (red.Cajas.mac); la
--   asignacion nodo<->caja ya no existe (la caja lleva su ESP32), asi que nodo = caja_num. historial_id -> movimiento_num.
--   motor_id y funcion_motor_id: el motor del MOVIMIENTO vigente (planta.MovimientosEquipo.motor_id, V055) y su funcion (mantenimiento.Motores.funcion_motor_id);
--   sonda_id = la sonda del MISMO equipo y de ESA funcion en planta.AsignacionesEquipo (vigente en @instante). Solo si el movimiento no trae motor
--   (NULL, sin resolver) se cae a la funcion de la sonda de la ultima lectura (evidencia, no regla sustituta).
--   tipo_equipo = planta.TiposEquipo.grupo (guarda el codigo del tipo viejo, 'CERO'...).
-- DEPENDENCIA DIA 3 / FUERA DE ESTE ENCARGO: planta.ubicacion_cero_vigente_en (version v2 de fn_vx_ubicacion_cero_en; debe devolver
--   equipo_num y conectado). Hasta que exista, la funcion compila (resolucion diferida de funciones: falla al ejecutar, no al crear).
-- Re-ejecutable (CREATE OR ALTER). Solo se crea en VERTEX_V2.
-- ============================================================
CREATE OR ALTER FUNCTION red.conexion_en_instante (@instante DATETIME2(3))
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
FROM planta.Equipos eq
JOIN planta.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num
CROSS APPLY (SELECT TOP (1) li.inversor_num, li.sonda_id
             FROM red.LecturasInversor5Min li
             WHERE li.equipo_num = eq.equipo_num AND li.instante <= @instante
             ORDER BY li.instante DESC) a
JOIN red.Inversores iv ON iv.inversor_num = a.inversor_num
JOIN red.Cajas cj      ON cj.caja_num = iv.caja_num
LEFT JOIN planta.Sistemas sx ON sx.sistema_id = cj.sistema_id
LEFT JOIN planta.Tramos tr   ON tr.tramo_id = eq.tramo_id
OUTER APPLY (SELECT TOP (1) mv.movimiento_num, mv.motor_id
             FROM planta.MovimientosEquipo mv
             WHERE mv.equipo_num = eq.equipo_num AND mv.inversor_num = iv.inversor_num
               AND mv.desde <= @instante AND (mv.hasta IS NULL OR mv.hasta > @instante)
             ORDER BY mv.desde DESC) h                                  -- informativo: no decide donde esta el equipo
OUTER APPLY (SELECT mo.motor_id, mo.funcion_motor_id FROM mantenimiento.Motores mo WHERE mo.motor_id = h.motor_id) fm
OUTER APPLY (SELECT TOP (1) m.motor_id, s.funcion_motor_id           -- solo si el movimiento no trae motor
             FROM planta.AsignacionesEquipo s
             LEFT JOIN planta.AsignacionesEquipo m ON m.equipo_num = s.equipo_num AND m.motor_id IS NOT NULL
                  AND m.funcion_motor_id = s.funcion_motor_id AND m.desde <= @instante AND (m.hasta IS NULL OR m.hasta > @instante)
             WHERE s.sonda_id = a.sonda_id AND s.equipo_num = eq.equipo_num
               AND s.desde <= @instante AND (s.hasta IS NULL OR s.hasta > @instante)
             ORDER BY s.desde DESC) fs
OUTER APPLY (SELECT TOP (1) q.sonda_id
             FROM planta.AsignacionesEquipo q
             WHERE q.equipo_num = eq.equipo_num AND q.sonda_id IS NOT NULL AND q.desde <= @instante AND (q.hasta IS NULL OR q.hasta > @instante)
               AND q.funcion_motor_id = COALESCE(fm.funcion_motor_id, fs.funcion_motor_id)
             ORDER BY q.desde DESC) sx2
OUTER APPLY (SELECT MIN(CAST(x.instante AS DATETIME2(3))) AS conectado_desde
             FROM red.LecturasInversor5Min x
             WHERE x.equipo_num = eq.equipo_num AND x.inversor_num = a.inversor_num AND x.instante <= @instante
               AND x.instante > ISNULL((SELECT MAX(y.instante) FROM red.LecturasInversor5Min y
                                        WHERE y.equipo_num = eq.equipo_num AND y.inversor_num <> a.inversor_num AND y.instante <= @instante),
                                       CAST('0001-01-01' AS DATETIME2(0)))) cd
WHERE eq.activo = 1
  AND (te.grupo <> 'CERO'
       OR EXISTS (SELECT 1 FROM planta.ubicacion_cero_vigente_en(@instante) u WHERE u.equipo_num = eq.equipo_num AND u.conectado = 1));
GO

CREATE OR ALTER VIEW red.NodoEquiposVigente AS
SELECT c.*
FROM red.conexion_en_instante(CAST(SYSUTCDATETIME() AS DATETIME2(3))) c;
GO
