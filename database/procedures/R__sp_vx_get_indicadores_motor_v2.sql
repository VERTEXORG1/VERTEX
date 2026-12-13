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
-- R__sp_vx_get_indicadores_motor_v2.sql  (F07, esquema v2; version de dbo.sp_vx_get_indicadores_motor, que vivia en R__sp_vx_get_horas_motor.sql)
-- ESCRITA, SIN APLICAR. Indicadores PROVISIONALES (utilizacion y dias sin funcionamiento) de un motor; formulas pendientes de aprobacion de Mantenimiento. Solo lectura.
-- CAMBIOS DE FIRMA: NUEVO primer parametro @actor_id (solo sesiones de equipos de las secciones que el usuario puede ver; ADMINISTRADOR todas; sin area nada); @motor_id -> SMALLINT.
-- ORIGEN: dbo.vw_IntervalosFuncionamiento (legado) se cambia por las sesiones de marcha CERRADAS del motor en v2.SesionesMarcha (ASIGNADA / ASOCIADA_A_MANO). Mismas columnas.
-- (El inventario lo lista sin cambio; se reescribe porque la vista del legado ya no cubre los datos v2.)
-- REVERSA: DROP PROCEDURE dbo.sp_vx_get_indicadores_motor_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_get_indicadores_motor_v2
    @actor_id     UNIQUEIDENTIFIER,
    @motor_id     SMALLINT,
    @period_start DATETIME2(3) = NULL,
    @period_end   DATETIME2(3) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET @period_start = ISNULL(@period_start, DATEADD(DAY, -90, SYSUTCDATETIME()));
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

    DECLARE @dias_periodo DECIMAL(12, 4) = DATEDIFF(MINUTE, @period_start, @period_end) / 60.0 / 24.0;
    DECLARE @horas_operativas DECIMAL(12, 4) = (
        SELECT ISNULL(SUM(DATEDIFF(MINUTE,
                   CASE WHEN s.inicio < @period_start THEN @period_start ELSE s.inicio END,
                   CASE WHEN s.fin > @period_end THEN @period_end ELSE s.fin END) / 60.0), 0)
        FROM v2.SesionesMarcha s
        WHERE s.motor_id = @motor_id AND s.estado IN ('ASIGNADA', 'ASOCIADA_A_MANO') AND s.fin IS NOT NULL
          AND s.inicio < @period_end AND s.fin > @period_start
          AND s.equipo_num IN (SELECT equipo_num FROM @eq));
    DECLARE @horas_periodo DECIMAL(12, 4) = @dias_periodo * 24.0;

    SELECT
        @motor_id                                           AS motor_id,
        @period_start                                       AS period_start,
        @period_end                                         AS period_end,
        @horas_operativas                                   AS horas_operativas,
        @horas_periodo                                      AS horas_periodo_total,
        CASE WHEN @horas_periodo > 0
             THEN CAST(@horas_operativas / @horas_periodo * 100 AS DECIMAL(8, 2))
             ELSE NULL
        END                                                 AS utilizacion_pct_PROVISIONAL,
        @dias_periodo - (
            SELECT COUNT(DISTINCT CAST(s.inicio AS DATE))
            FROM v2.SesionesMarcha s
            WHERE s.motor_id = @motor_id AND s.estado IN ('ASIGNADA', 'ASOCIADA_A_MANO') AND s.fin IS NOT NULL
              AND s.inicio < @period_end AND s.fin > @period_start
              AND s.equipo_num IN (SELECT equipo_num FROM @eq)
        )                                                   AS dias_sin_funcionamiento_PROVISIONAL,
        'PROVISIONAL - Pendiente aprobacion Mantenimiento'  AS nota_formulas;
END
GO
