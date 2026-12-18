SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__graficas.SerieCorriente.sql  (F07, esquema v2)
-- Serie de corriente del motor (CORRIENTE_MOTOR) con valor vigente. Misma salida base que dbo.vw_SerieCorriente.
-- CAMBIOS: Mediciones y MedicionesModificacion estan ELIMINADAS: la corriente sale de red.LecturasInversor5Min.corr_prom_ca / 100.
--   medicion_id desaparece (la clave de la fila es instante + inversor_num); equipo_id guid -> equipo_num; EquiposCero -> planta.Equipos.
--   motor_id: el motor del MOVIMIENTO vigente del inversor en ese instante (planta.MovimientosEquipo.motor_id, V055). Solo si el movimiento no trae
--   motor (NULL) se cae al motor del equipo con la funcion de la sonda de la lectura (planta.AsignacionesEquipo).
--   Se quitan valor_original / flag_modificacion / motivo_modificacion (no existe modificacion de lecturas); modificada = 0.
--   unidad sale de red.Variables (CORRIENTE_MOTOR).
-- Re-ejecutable (CREATE OR ALTER VIEW).
-- ============================================================
CREATE OR ALTER VIEW graficas.SerieCorriente AS
SELECT mo.motor_id, mo.codigo AS motor_codigo,
       l.equipo_num, eq.codigo AS equipo_codigo,
       l.inversor_num, l.sonda_id,
       CAST(l.instante AS DATETIME2(3)) AS event_time,
       CAST(l.corr_prom_ca / 100.0 AS DECIMAL(18, 6)) AS valor_vigente,
       v.unidad,
       CAST(CASE WHEN l.calidad = 0 THEN 'BUENA' ELSE 'DUDOSA' END AS VARCHAR(20)) AS calidad,
       CAST(0 AS BIT) AS modificada,
       CAST(CASE l.origen WHEN 1 THEN 'REAL' ELSE 'SIMULADA' END AS VARCHAR(20)) AS provenance
FROM red.LecturasInversor5Min l
JOIN red.Variables v ON v.codigo = 'CORRIENTE_MOTOR'
LEFT JOIN planta.Equipos eq ON eq.equipo_num = l.equipo_num
OUTER APPLY (SELECT TOP (1) mv.motor_id
             FROM planta.MovimientosEquipo mv
             WHERE mv.inversor_num = l.inversor_num AND mv.equipo_num = l.equipo_num AND mv.motor_id IS NOT NULL
               AND mv.desde <= l.instante AND (mv.hasta IS NULL OR mv.hasta > l.instante)
             ORDER BY mv.desde DESC) mv
OUTER APPLY (SELECT TOP (1) m.motor_id
             FROM planta.AsignacionesEquipo s
             JOIN planta.AsignacionesEquipo m ON m.equipo_num = s.equipo_num AND m.motor_id IS NOT NULL AND m.funcion_motor_id = s.funcion_motor_id
                                         AND m.desde <= l.instante AND (m.hasta IS NULL OR m.hasta > l.instante)
             WHERE s.sonda_id = l.sonda_id AND s.equipo_num = l.equipo_num
               AND s.desde <= l.instante AND (s.hasta IS NULL OR s.hasta > l.instante)
             ORDER BY s.desde DESC) mm
LEFT JOIN mantenimiento.Motores mo ON mo.motor_id = COALESCE(mv.motor_id, mm.motor_id)
WHERE l.corr_prom_ca IS NOT NULL;
GO
