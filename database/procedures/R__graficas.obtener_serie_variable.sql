SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__graficas.obtener_serie_variable.sql  (F07, esquema v2; version de dbo.sp_vx_get_serie_variable)
-- ESCRITA, SIN APLICAR. Serie temporal de una variable por motor o equipo (valor, calidad, procedencia), submuestreada a @max_puntos. Solo lectura.
-- CAMBIOS DE FIRMA: NUEVO primer parametro @actor_id (solo equipos de las secciones que el usuario puede ver; ADMINISTRADOR todos; sin area nada);
--   @motor_id UNIQUEIDENTIFIER -> SMALLINT; @equipo_id UNIQUEIDENTIFIER -> @equipo_num SMALLINT. Errores: THROW 50400 (faltan motor y equipo) y 50404 (variable no existe) en vez de RAISERROR.
-- ORIGEN: red.MedicionesPorVariable (red.LecturasInversor5Min despivotada; MedicionesModificacion y Mediciones estan eliminadas: no hay valores modificados).
-- El motor de cada lectura sale de planta.MovimientosEquipo.motor_id del inversor de esa lectura vigente en el instante (regla: la funcion/motor conectado a su inversor); sin motor, NULL.
-- Resultado: medicion_id (siempre NULL), motor_id, equipo_num (era equipo_id), inversor_num (NUEVA), event_time, valor_vigente, unidad, calidad, modificada (0), provenance,
--   valor_original / flag_modificacion / motivo_modificacion (siempre NULL, se conservan por contrato), total_puntos, variable_codigo.
-- V095 (decision 122): la visibilidad usa red.conexiones_en_rango del periodo pedido (antes solo la conexion de hoy, hasta IS NULL). Firma y columnas de salida iguales.
-- Requiere R__red.MedicionesPorVariable.sql, R__red.conexiones_en_rango.sql. REVERSA: DROP PROCEDURE graficas.obtener_serie_variable;
-- ============================================================
CREATE OR ALTER PROCEDURE graficas.obtener_serie_variable
    @actor_id        UNIQUEIDENTIFIER,
    @variable_codigo VARCHAR(50),
    @motor_id        SMALLINT     = NULL,
    @equipo_num      SMALLINT     = NULL,
    @desde           DATETIME2(3) = NULL,
    @hasta           DATETIME2(3) = NULL,
    @solo_calidad    VARCHAR(20)  = NULL,
    @max_puntos      INT          = 500
AS
BEGIN
    SET NOCOUNT ON;
    IF @motor_id IS NULL AND @equipo_num IS NULL
        THROW 50400, N'Debe especificar motor_id o equipo_num.', 1;
    IF @max_puntos IS NULL OR @max_puntos < 1
        THROW 50400, N'max_puntos debe ser 1 o mas.', 1;
    DECLARE @var SMALLINT = (SELECT variable_num FROM red.Variables WHERE codigo = @variable_codigo);
    IF @var IS NULL
        THROW 50404, N'La variable no existe.', 1;
    SET @desde = ISNULL(@desde, DATEADD(DAY, -30, SYSUTCDATETIME()));
    SET @hasta = ISNULL(@hasta, SYSUTCDATETIME());

    DECLARE @ver TABLE (seccion_id TINYINT PRIMARY KEY, codigo VARCHAR(60) NULL, nombre NVARCHAR(400) NULL, puede_ver BIT NOT NULL, motivo VARCHAR(20) NOT NULL);
    INSERT INTO @ver (seccion_id, codigo, nombre, puede_ver, motivo) EXEC seguridad.listar_secciones_permitidas @actor_id;
    DECLARE @admin BIT = CASE WHEN EXISTS (SELECT 1 FROM @ver WHERE motivo = 'ADMIN') THEN 1 ELSE 0 END;
    -- Equipos que el usuario puede ver: por la seccion del sistema del equipo o, si no tiene, las de donde estuvo conectado en [@desde, @hasta] (red.conexiones_en_rango: inversor->caja->sistema o ubicacion); ADMINISTRADOR todos; sin area ninguno
    DECLARE @eq TABLE (equipo_num SMALLINT PRIMARY KEY);
    INSERT INTO @eq (equipo_num)
    SELECT e.equipo_num
    FROM planta.Equipos e
    LEFT JOIN planta.Sistemas sy ON sy.sistema_id = e.sistema_id
    WHERE (@equipo_num IS NULL OR e.equipo_num = @equipo_num)
      AND (@admin = 1
       OR EXISTS (SELECT 1 FROM @ver v
                  WHERE v.puede_ver = 1
                    AND (v.seccion_id = sy.seccion_id
                         OR (sy.seccion_id IS NULL        -- sin seccion propia: las de donde estuvo conectado en el periodo (decision 122: movimientos)
                             AND EXISTS (SELECT 1 FROM red.conexiones_en_rango(@desde, @hasta, e.equipo_num) c
                                         LEFT JOIN planta.Ubicaciones ub ON ub.ubicacion_id = c.ubicacion_id
                                         LEFT JOIN planta.Sistemas sc ON sc.sistema_id = c.sistema_id
                                         WHERE v.seccion_id IN (ub.seccion_id, sc.seccion_id))))));

    WITH SerieConRanking AS (
        SELECT mv.motor_id, med.equipo_num, med.inversor_num, med.event_time, med.valor AS valor_vigente, med.unidad, med.calidad, med.modificada, med.provenance,
               ROW_NUMBER() OVER (ORDER BY med.event_time, med.inversor_num) AS rn_asc,
               COUNT(*) OVER () AS total_puntos
        FROM red.MedicionesPorVariable med
        JOIN @eq q ON q.equipo_num = med.equipo_num
        LEFT JOIN planta.MovimientosEquipo mv ON mv.equipo_num = med.equipo_num AND mv.inversor_num = med.inversor_num
                                         AND mv.desde <= med.event_time AND (mv.hasta IS NULL OR mv.hasta > med.event_time)
        WHERE med.variable_num = @var
          AND (@equipo_num IS NULL OR med.equipo_num = @equipo_num)
          AND (@motor_id IS NULL OR mv.motor_id = @motor_id)
          AND med.event_time >= @desde AND med.event_time <= @hasta
          AND (@solo_calidad IS NULL OR med.calidad = @solo_calidad)
    )
    SELECT TOP (@max_puntos)
        CAST(NULL AS BIGINT) AS medicion_id, motor_id, equipo_num, inversor_num, event_time, valor_vigente, unidad, calidad, modificada, provenance,
        CAST(NULL AS DECIMAL(18, 6)) AS valor_original, CAST(NULL AS VARCHAR(20)) AS flag_modificacion, CAST(NULL AS NVARCHAR(400)) AS motivo_modificacion,
        total_puntos, @variable_codigo AS variable_codigo
    FROM SerieConRanking
    WHERE @max_puntos >= total_puntos
       OR (rn_asc % (total_puntos / @max_puntos + 1)) = 0
    ORDER BY event_time ASC, inversor_num;
END
GO
