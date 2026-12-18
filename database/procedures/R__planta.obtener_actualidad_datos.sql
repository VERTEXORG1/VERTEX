SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__planta.obtener_actualidad_datos.sql   (F07, esquema nuevo v2)
-- ESCRITA, SIN APLICAR. Version v2 de dbo.sp_vx_get_estado_datos: actualidad de los datos de un motor o equipo. Solo lectura.
-- CAMBIO DE FIRMA: @motor_id UNIQUEIDENTIFIER -> SMALLINT (mantenimiento.Motores.motor_id); @equipo_id UNIQUEIDENTIFIER -> @equipo_num SMALLINT.
-- Mediciones y ResultadosIndividuales ELIMINADAS: la ultima medicion sale solo de red.LecturasInversor5Min (por equipo_num; un motor se busca por sus
--   equipos en planta.AsignacionesEquipo durante la vigencia de cada asignacion). Umbral: UMBRAL_ACTUALIDAD_MIN (sistema.Parametros; 12 si falta).
-- Resultado motor : motor_id, motor_codigo, motor_nombre, ultima_medicion, minutos_desde_ultima, estado_actualidad,
--                   estado_confianza (NULL: ResultadosIndividuales ya no existe), horas_ciclo_vigente (mantenimiento.CiclosMotor clase C activo), period_start (inicio del ciclo), period_end (NULL).
-- Resultado equipo: equipo_num, equipo_codigo, equipo_nombre, ultima_medicion, minutos_desde_ultima, estado_actualidad, estado_confianza (NULL),
--                   horas_equipo_vigente (DUDA: = suma de seg_marcha de planta.ResumenDiarioEquipo / 3600; antes HORAS_EQUIPO_AGREGADO de ResultadosIndividuales),
--                   period_start (primer dia con resumen), period_end (ultimo dia con resumen).
-- ============================================================
CREATE OR ALTER PROCEDURE planta.obtener_actualidad_datos
    @motor_id   SMALLINT = NULL,
    @equipo_num SMALLINT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @t DATETIME2(3) = SYSUTCDATETIME();
    DECLARE @umbral_min INT = ISNULL(TRY_CAST((SELECT TOP (1) p.valor FROM sistema.Parametros p
                                               WHERE p.clave = 'UMBRAL_ACTUALIDAD_MIN' AND p.ambito = 'GLOBAL' AND p.ambito_id IS NULL
                                                 AND p.vigente_desde <= @t AND (p.vigente_hasta IS NULL OR p.vigente_hasta > @t)
                                               ORDER BY p.vigente_desde DESC) AS INT), 12);

    IF @motor_id IS NOT NULL
    BEGIN
        SELECT m.motor_id, m.codigo AS motor_codigo, m.nombre AS motor_nombre,
               u.ultima AS ultima_medicion,
               DATEDIFF(MINUTE, u.ultima, @t) AS minutos_desde_ultima,
               CASE WHEN u.ultima IS NULL THEN 'SIN_DATOS'
                    WHEN DATEDIFF(MINUTE, u.ultima, @t) > @umbral_min THEN 'DESACTUALIZADO'
                    ELSE 'ACTUALIZADO' END AS estado_actualidad,
               CAST(NULL AS VARCHAR(20)) AS estado_confianza,
               ci.horas_acumuladas AS horas_ciclo_vigente,
               ci.inicio AS period_start,
               CAST(NULL AS DATETIME2(3)) AS period_end
        FROM mantenimiento.Motores m
        OUTER APPLY (SELECT MAX(CAST(l.instante AS DATETIME2(3))) AS ultima
                     FROM planta.AsignacionesEquipo a
                     JOIN red.LecturasInversor5Min l ON l.equipo_num = a.equipo_num AND l.instante >= a.desde AND (a.hasta IS NULL OR l.instante < a.hasta)
                     WHERE a.motor_id = m.motor_id) u
        OUTER APPLY (SELECT TOP (1) c.horas_acumuladas, c.inicio FROM mantenimiento.CiclosMotor c
                     WHERE c.clase = 'C' AND c.motor_id = m.motor_id AND c.activo = 1 ORDER BY c.inicio DESC) ci
        WHERE m.motor_id = @motor_id;
    END

    IF @equipo_num IS NOT NULL
    BEGIN
        SELECT e.equipo_num, e.codigo AS equipo_codigo, e.nombre AS equipo_nombre,
               u.ultima AS ultima_medicion,
               DATEDIFF(MINUTE, u.ultima, @t) AS minutos_desde_ultima,
               CASE WHEN u.ultima IS NULL THEN 'SIN_DATOS'
                    WHEN DATEDIFF(MINUTE, u.ultima, @t) > @umbral_min THEN 'DESACTUALIZADO'
                    ELSE 'ACTUALIZADO' END AS estado_actualidad,
               CAST(NULL AS VARCHAR(20)) AS estado_confianza,
               h.horas AS horas_equipo_vigente, h.primero AS period_start, h.ultimo AS period_end
        FROM planta.Equipos e
        JOIN planta.TiposEquipo te ON te.tipo_equipo_num = e.tipo_equipo_num AND te.grupo = 'CERO'
        OUTER APPLY (SELECT MAX(CAST(l.instante AS DATETIME2(3))) AS ultima FROM red.LecturasInversor5Min l WHERE l.equipo_num = e.equipo_num) u
        OUTER APPLY (SELECT CAST(SUM(CAST(r.seg_marcha AS BIGINT)) / 3600.0 AS DECIMAL(18, 4)) AS horas, MIN(r.fecha) AS primero, MAX(r.fecha) AS ultimo
                     FROM planta.ResumenDiarioEquipo r WHERE r.equipo_num = e.equipo_num) h
        WHERE e.equipo_num = @equipo_num;
    END
END
GO
