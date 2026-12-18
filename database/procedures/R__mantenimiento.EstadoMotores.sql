SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__mantenimiento.EstadoMotores.sql  (F07, esquema v2; version de dbo.vw_EstadoMotores)
-- ESCRITA, SIN APLICAR. Por motor: equipo CERO donde esta montado (asignacion abierta), seccion, ciclo vigente (mantenimiento.CiclosMotor clase C activo), horas del ciclo y
-- horas historicas del motor (suma de sus ciclos clase C), y desde cuando esta asignado.
-- CAMBIOS: motor_id guid -> smallint; equipo_id (guid) sale (equipo_num); area_nombre -> seccion_nombre (planta.Secciones); ContadoresCicloMotor -> mantenimiento.CiclosMotor (clase C);
--   EquipoMotorHistorial -> planta.AsignacionesEquipo (motor_id, hasta IS NULL; asignado_desde = desde). ELIMINADAS horas_ciclo_calculadas, estado_confianza y estado_actualidad:
--   venian de ResultadosIndividuales (tabla eliminada); la hora del ciclo es horas_ciclo_vigente (mantenimiento.CiclosMotor.horas_acumuladas).
-- REVERSA: DROP VIEW mantenimiento.EstadoMotores;
-- ============================================================
CREATE OR ALTER VIEW mantenimiento.EstadoMotores AS
SELECT
    m.motor_id,
    m.codigo                                    AS motor_codigo,
    m.nombre                                    AS motor_nombre,
    e.equipo_num,
    e.codigo                                    AS equipo_codigo,
    e.nombre                                    AS equipo_nombre,
    sc.nombre                                   AS seccion_nombre,
    c.ciclo                                     AS ciclo_numero,
    c.inicio                                    AS inicio_ciclo,
    c.horas_acumuladas                          AS horas_ciclo_vigente,
    ISNULL((SELECT SUM(cc.horas_acumuladas) FROM mantenimiento.CiclosMotor cc WHERE cc.clase = 'C' AND cc.motor_id = m.motor_id), 0) AS horas_historicas_motor,
    a.desde                                     AS asignado_desde,
    m.activo
FROM mantenimiento.Motores m
LEFT JOIN planta.AsignacionesEquipo a ON a.motor_id = m.motor_id AND a.hasta IS NULL
LEFT JOIN (planta.Equipos e INNER JOIN planta.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num AND t.grupo = 'CERO') ON e.equipo_num = a.equipo_num
LEFT JOIN planta.Sistemas sy ON sy.sistema_id = e.sistema_id
LEFT JOIN planta.Secciones sc ON sc.seccion_id = sy.seccion_id
LEFT JOIN mantenimiento.CiclosMotor c ON c.motor_id = m.motor_id AND c.clase = 'C' AND c.activo = 1;
GO
