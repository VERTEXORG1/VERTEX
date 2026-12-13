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
-- R__sp_vx_get_horas_motor_v2.sql  (F07, esquema v2; version de dbo.sp_vx_get_horas_motor)
-- ESCRITA, SIN APLICAR. Horas por motor y por equipo en un periodo. Solo lectura.
-- CAMBIOS DE FIRMA: NUEVO primer parametro @actor_id (solo equipos de las secciones que el usuario puede ver; ADMINISTRADOR todos; sin area nada);
--   @motor_id UNIQUEIDENTIFIER -> SMALLINT; @equipo_id UNIQUEIDENTIFIER -> @equipo_num SMALLINT. Error de falta de ambos: THROW 50400 (antes RAISERROR).
-- ORIGEN DE LOS DATOS: ResultadosIndividuales esta ELIMINADA. Ahora salen dos tipos de resultado (@tipo_resultado NULL = ambos):
--   HORAS_CICLO   = horas_acumuladas de cada ciclo clase C de v2.CiclosMotor contenido en el periodo (fuente CICLO; el ciclo abierto termina en @period_end).
--   HORAS_PERIODO = horas de marcha del periodo: por equipo, SUM(seg_marcha)/3600 de v2.ResumenDiarioEquipo (dias entre las fechas); por motor, SUM(seg_marcha)/3600 de las
--                   sesiones de marcha v2.SesionesMarcha ASIGNADA / ASOCIADA_A_MANO del motor que empiezan en el periodo (fuente RESUMEN_DIARIO / SESIONES).
-- Resultado (ambos): scope, motor_id | equipo_num, codigo, nombre, tipo_resultado, period_start, period_end, valor, unidad ('h'), fuente. Se QUITAN resultado_id, estado_confianza,
--   estado_actualidad, version_number, precargado_demo y creado_en (eran de ResultadosIndividuales).
-- REVERSA: DROP PROCEDURE dbo.sp_vx_get_horas_motor_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_get_horas_motor_v2
    @actor_id       UNIQUEIDENTIFIER,
    @motor_id       SMALLINT     = NULL,
    @equipo_num     SMALLINT     = NULL,
    @period_start   DATETIME2(3) = NULL,
    @period_end     DATETIME2(3) = NULL,
    @tipo_resultado VARCHAR(30)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @motor_id IS NULL AND @equipo_num IS NULL
        THROW 50400, N'Debe especificar motor_id o equipo_num.', 1;
    SET @period_start = ISNULL(@period_start, '2000-01-01T00:00:00');
    SET @period_end   = ISNULL(@period_end,   SYSUTCDATETIME());

    DECLARE @ver TABLE (seccion_id TINYINT PRIMARY KEY, codigo VARCHAR(60) NULL, nombre NVARCHAR(400) NULL, puede_ver BIT NOT NULL, motivo VARCHAR(20) NOT NULL);
    INSERT INTO @ver (seccion_id, codigo, nombre, puede_ver, motivo) EXEC dbo.sp_vx_permiso_seccion_verificar_v2 @actor_id;
    DECLARE @admin BIT = CASE WHEN EXISTS (SELECT 1 FROM @ver WHERE motivo = 'ADMIN') THEN 1 ELSE 0 END;
    -- Equipos que el usuario puede ver: por la seccion del sistema del equipo, de su caja (inversor) o de su ubicacion; ADMINISTRADOR todos; sin area ninguno
    DECLARE @eq TABLE (equipo_num SMALLINT PRIMARY KEY);
    INSERT INTO @eq (equipo_num)
    SELECT e.equipo_num
    FROM v2.Equipos e
    OUTER APPLY (SELECT TOP (1) COALESCE(sy.seccion_id, ub.seccion_id, sc2.seccion_id) AS seccion_id
                 FROM (SELECT 1 AS x) d
                 LEFT JOIN v2.Sistemas sy ON sy.sistema_id = e.sistema_id
                 LEFT JOIN v2.MovimientosEquipo mv ON mv.equipo_num = e.equipo_num AND mv.hasta IS NULL
                 LEFT JOIN v2.Ubicaciones ub ON ub.ubicacion_id = mv.ubicacion_id
                 LEFT JOIN v2.Inversores iv ON iv.inversor_num = mv.inversor_num
                 LEFT JOIN v2.Cajas cj ON cj.caja_num = iv.caja_num
                 LEFT JOIN v2.Sistemas sc2 ON sc2.sistema_id = cj.sistema_id
                 ORDER BY CASE WHEN COALESCE(sy.seccion_id, ub.seccion_id, sc2.seccion_id) IS NULL THEN 1 ELSE 0 END) sec
    WHERE @admin = 1 OR EXISTS (SELECT 1 FROM @ver v WHERE v.puede_ver = 1 AND v.seccion_id = sec.seccion_id);

    IF @motor_id IS NOT NULL
    BEGIN
        SELECT x.scope, x.motor_id, m.codigo AS motor_codigo, m.nombre AS motor_nombre, x.tipo_resultado, x.period_start, x.period_end, x.valor, x.unidad, x.fuente
        FROM (
            SELECT CAST('MOTOR' AS VARCHAR(6)) AS scope, c.motor_id, CAST('HORAS_CICLO' AS VARCHAR(30)) AS tipo_resultado, CAST(c.inicio AS DATETIME2(3)) AS period_start,
                   CAST(ISNULL(c.fin, @period_end) AS DATETIME2(3)) AS period_end, CAST(c.horas_acumuladas AS DECIMAL(18, 4)) AS valor, CAST('h' AS VARCHAR(10)) AS unidad,
                   CAST('CICLO' AS VARCHAR(20)) AS fuente
            FROM v2.CiclosMotor c
            WHERE c.clase = 'C' AND c.motor_id = @motor_id AND c.inicio >= @period_start AND ISNULL(c.fin, @period_end) <= @period_end
              AND c.equipo_num IN (SELECT equipo_num FROM @eq)
            UNION ALL
            SELECT 'MOTOR', s.motor_id, 'HORAS_PERIODO', @period_start, @period_end, CAST(SUM(CAST(s.seg_marcha AS BIGINT)) / 3600.0 AS DECIMAL(18, 4)), 'h', 'SESIONES'
            FROM v2.SesionesMarcha s
            WHERE s.motor_id = @motor_id AND s.estado IN ('ASIGNADA', 'ASOCIADA_A_MANO') AND s.inicio >= @period_start AND s.inicio < @period_end
              AND s.equipo_num IN (SELECT equipo_num FROM @eq)
            GROUP BY s.motor_id
        ) x
        JOIN v2.Motores m ON m.motor_id = x.motor_id
        WHERE @tipo_resultado IS NULL OR x.tipo_resultado = @tipo_resultado
        ORDER BY x.period_start DESC, x.tipo_resultado;
    END

    IF @equipo_num IS NOT NULL
    BEGIN
        SELECT x.scope, x.equipo_num, e.codigo AS equipo_codigo, e.nombre AS equipo_nombre, x.tipo_resultado, x.period_start, x.period_end, x.valor, x.unidad, x.fuente
        FROM (
            SELECT CAST('EQUIPO' AS VARCHAR(6)) AS scope, c.equipo_num, CAST('HORAS_CICLO' AS VARCHAR(30)) AS tipo_resultado, CAST(c.inicio AS DATETIME2(3)) AS period_start,
                   CAST(ISNULL(c.fin, @period_end) AS DATETIME2(3)) AS period_end, CAST(c.horas_acumuladas AS DECIMAL(18, 4)) AS valor, CAST('h' AS VARCHAR(10)) AS unidad,
                   CAST('CICLO' AS VARCHAR(20)) AS fuente
            FROM v2.CiclosMotor c
            WHERE c.clase = 'C' AND c.equipo_num = @equipo_num AND c.inicio >= @period_start AND ISNULL(c.fin, @period_end) <= @period_end
            UNION ALL
            SELECT 'EQUIPO', r.equipo_num, 'HORAS_PERIODO', @period_start, @period_end, CAST(SUM(CAST(r.seg_marcha AS BIGINT)) / 3600.0 AS DECIMAL(18, 4)), 'h', 'RESUMEN_DIARIO'
            FROM v2.ResumenDiarioEquipo r
            WHERE r.equipo_num = @equipo_num AND r.fecha >= CAST(@period_start AS DATE) AND r.fecha <= CAST(@period_end AS DATE)
            GROUP BY r.equipo_num
        ) x
        JOIN v2.Equipos e ON e.equipo_num = x.equipo_num
        JOIN @eq q ON q.equipo_num = x.equipo_num
        WHERE @tipo_resultado IS NULL OR x.tipo_resultado = @tipo_resultado
        ORDER BY x.period_start DESC, x.tipo_resultado;
    END
END
GO
