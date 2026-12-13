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
-- R__vw_EstadoMotores_v2.sql  (F07, esquema v2; version de dbo.vw_EstadoMotores)
-- ESCRITA, SIN APLICAR. Por motor: equipo CERO donde esta montado (asignacion abierta), seccion, ciclo vigente (v2.CiclosMotor clase C activo), horas del ciclo y
-- horas historicas del motor (suma de sus ciclos clase C), y desde cuando esta asignado.
-- CAMBIOS: motor_id guid -> smallint; equipo_id (guid) sale (equipo_num); area_nombre -> seccion_nombre (v2.Secciones); ContadoresCicloMotor -> v2.CiclosMotor (clase C);
--   EquipoMotorHistorial -> v2.AsignacionesEquipo (motor_id, hasta IS NULL; asignado_desde = desde). ELIMINADAS horas_ciclo_calculadas, estado_confianza y estado_actualidad:
--   venian de ResultadosIndividuales (tabla eliminada); la hora del ciclo es horas_ciclo_vigente (v2.CiclosMotor.horas_acumuladas).
-- REVERSA: DROP VIEW dbo.vw_EstadoMotores_v2;
-- ============================================================
CREATE OR ALTER VIEW dbo.vw_EstadoMotores_v2 AS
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
    ISNULL((SELECT SUM(cc.horas_acumuladas) FROM v2.CiclosMotor cc WHERE cc.clase = 'C' AND cc.motor_id = m.motor_id), 0) AS horas_historicas_motor,
    a.desde                                     AS asignado_desde,
    m.activo
FROM v2.Motores m
LEFT JOIN v2.AsignacionesEquipo a ON a.motor_id = m.motor_id AND a.hasta IS NULL
LEFT JOIN (v2.Equipos e INNER JOIN v2.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num AND t.grupo = 'CERO') ON e.equipo_num = a.equipo_num
LEFT JOIN v2.Sistemas sy ON sy.sistema_id = e.sistema_id
LEFT JOIN v2.Secciones sc ON sc.seccion_id = sy.seccion_id
LEFT JOIN v2.CiclosMotor c ON c.motor_id = m.motor_id AND c.clase = 'C' AND c.activo = 1;
GO
