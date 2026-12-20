SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__graficas.obtener_tendencia_variable.sql  (F07, esquema v2; version de dbo.sp_vx_tendencia_variable)
-- ESCRITA, SIN APLICAR. Tendencia de una variable de un equipo por intervalos (15 min, 1 h, 4 h o 1 dia), solo con el motor encendido. Solo lectura. Misma logica.
-- "Encendido": CORRIENTE_MOTOR > CORRIENTE_CERO_MAX (sistema.valor_parametro, ambito EQUIPO = equipo_num en texto, en el instante de la lectura); sin corriente, ESTADO_MOTOR <> 0.
-- Periodo: @desde/@hasta, o con @dias los ultimos @dias hasta el ultimo registro del equipo; @hasta se recorta al ultimo registro. Punto automatico: <=2 dias 15 min; <=16 dias 1 h;
--   <=60 dias 4 h; mas 1 dia (alineado a 00:00 UTC). Resultado 1: unidad, fecha_referencia, desde, minutos_punto, umbral_min, umbral_max, umbral_habilitado. Resultado 2: inicio, dia,
--   promedio, minimo, maximo, lecturas, marcas.
-- CAMBIOS DE FIRMA: NUEVO primer parametro @actor_id (el equipo debe estar en las secciones que el usuario puede ver; ADMINISTRADOR todos; sin area: no devuelve nada, como equipo inexistente).
-- ORIGEN: lecturas de red.MedicionesPorVariable (dbo.fn_vx_lecturas_equipo y Mediciones ya no existen); equipos por planta.Equipos del grupo CERO. Umbral: ConfiguracionVariables -> red.Variables.ajustes
--   (JSON UMBRAL_MIN / UMBRAL_MAX / HABILITADO) y, si hay fila vigente en red.Umbrales para el inversor (o su modelo) en el instante de la lectura, esa manda (dbo.fn_vx_umbral ya no existe;
--   misma regla que planta.resumen_estados). El resultado 1 muestra el umbral de la variable (ajustes); las marcas usan el umbral de cada lectura.
--   La corriente y el estado se emparejan con la variable por instante E INVERSOR (el viejo solo por instante: un CERO doble duplicaba filas).
-- V095 (decision 122): la visibilidad usa red.conexiones_en_rango del periodo pedido (antes solo la conexion de hoy, hasta IS NULL). Firma y resultados iguales.
-- Requiere R__red.MedicionesPorVariable.sql, R__sistema.valor_parametro.sql, R__red.conexiones_en_rango.sql. REVERSA: DROP PROCEDURE graficas.obtener_tendencia_variable;
-- ============================================================
CREATE OR ALTER PROCEDURE graficas.obtener_tendencia_variable
    @actor_id        UNIQUEIDENTIFIER,
    @equipo_codigo   VARCHAR(30),
    @variable_codigo VARCHAR(50),
    @dias            INT          = NULL,
    @desde           DATETIME2(3) = NULL,
    @hasta           DATETIME2(3) = NULL,
    @minutos_punto   INT          = NULL
AS
BEGIN
    SET NOCOUNT ON;

    -- Equipo por codigo (la visibilidad se decide mas abajo, con el periodo ya resuelto)
    DECLARE @equipo_num SMALLINT =
        (SELECT e.equipo_num FROM planta.Equipos e JOIN planta.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num AND t.grupo = 'CERO'
         WHERE e.codigo = @equipo_codigo AND e.activo = 1);
    IF @equipo_num IS NULL
        RETURN;
    DECLARE @eq_txt VARCHAR(40) = CAST(@equipo_num AS VARCHAR(40));
    DECLARE @variable_num SMALLINT, @unidad VARCHAR(20), @ajustes NVARCHAR(MAX);
    SELECT @variable_num = variable_num, @unidad = unidad, @ajustes = ajustes FROM red.Variables WHERE codigo = @variable_codigo;
    IF @variable_num IS NULL
        RETURN;
    IF TRY_CAST(sistema.valor_parametro('CORRIENTE_CERO_MAX', 'EQUIPO', @eq_txt, NULL) AS DECIMAL(18, 6)) IS NULL
        RETURN;
    DECLARE @var_corriente SMALLINT = (SELECT variable_num FROM red.Variables WHERE codigo = 'CORRIENTE_MOTOR');
    DECLARE @var_estado    SMALLINT = (SELECT variable_num FROM red.Variables WHERE codigo = 'ESTADO_MOTOR');

    -- El periodo nunca sale del rango con registros del equipo
    DECLARE @primero DATETIME2(3), @ultimo DATETIME2(3);
    SELECT @primero = MIN(event_time), @ultimo = MAX(event_time)
    FROM red.MedicionesPorVariable
    WHERE equipo_num = @equipo_num AND variable_num IN (@var_corriente, @var_estado);

    DECLARE @fin DATETIME2(3) = CASE WHEN @hasta IS NULL OR @hasta > @ultimo THEN @ultimo ELSE @hasta END;
    DECLARE @inicio DATETIME2(3) =
        CASE WHEN @desde IS NOT NULL THEN @desde
             WHEN @dias  IS NOT NULL THEN DATEADD(MILLISECOND, 1, DATEADD(DAY, -@dias, @fin))
             ELSE CAST('0001-01-01' AS DATETIME2(3)) END;
    DECLARE @desde_efectivo DATETIME2(3) = CASE WHEN @inicio < @primero THEN @primero ELSE @inicio END;
    DECLARE @duracion_min INT = DATEDIFF(MINUTE, @desde_efectivo, @fin);
    DECLARE @punto INT = ISNULL(@minutos_punto,
        CASE WHEN @duracion_min <= 2 * 1440  THEN 15
             WHEN @duracion_min <= 16 * 1440 THEN 60
             WHEN @duracion_min <= 60 * 1440 THEN 240
             ELSE 1440 END);
    DECLARE @origen DATETIME2(3) = '2000-01-01';

    -- Visibilidad: ADMINISTRADOR todos; si no, el equipo debe estar en una seccion del usuario por su sistema propio o, si no tiene, por donde estuvo conectado
    -- durante el periodo pedido (red.conexiones_en_rango; decision 122, antes solo la conexion de hoy). Sin area: no devuelve nada, como equipo inexistente.
    DECLARE @ver TABLE (seccion_id TINYINT PRIMARY KEY, codigo VARCHAR(60) NULL, nombre NVARCHAR(400) NULL, puede_ver BIT NOT NULL, motivo VARCHAR(20) NOT NULL);
    INSERT INTO @ver (seccion_id, codigo, nombre, puede_ver, motivo) EXEC seguridad.listar_secciones_permitidas @actor_id;
    DECLARE @r_hasta DATETIME2(3) = ISNULL(@fin, SYSUTCDATETIME());
    DECLARE @r_desde DATETIME2(3) = CASE WHEN @desde_efectivo IS NULL OR @desde_efectivo > @r_hasta THEN @r_hasta ELSE @desde_efectivo END;
    IF NOT EXISTS (SELECT 1 FROM @ver WHERE motivo = 'ADMIN')
       AND NOT EXISTS (SELECT 1
                       FROM planta.Equipos e
                       LEFT JOIN planta.Sistemas sy ON sy.sistema_id = e.sistema_id
                       JOIN @ver v ON v.puede_ver = 1
                       WHERE e.equipo_num = @equipo_num
                         AND (v.seccion_id = sy.seccion_id
                              OR (sy.seccion_id IS NULL
                                  AND EXISTS (SELECT 1 FROM red.conexiones_en_rango(@r_desde, @r_hasta, e.equipo_num) c
                                              LEFT JOIN planta.Ubicaciones ub ON ub.ubicacion_id = c.ubicacion_id
                                              LEFT JOIN planta.Sistemas sc ON sc.sistema_id = c.sistema_id
                                              WHERE v.seccion_id IN (ub.seccion_id, sc.seccion_id)))))
        RETURN;

    DECLARE @umbral_min DECIMAL(18, 6) = TRY_CAST(JSON_VALUE(@ajustes, '$.UMBRAL_MIN') AS DECIMAL(18, 6)),
            @umbral_max DECIMAL(18, 6) = TRY_CAST(JSON_VALUE(@ajustes, '$.UMBRAL_MAX') AS DECIMAL(18, 6)),
            @umbral_habilitado BIT = CASE WHEN JSON_VALUE(@ajustes, '$.HABILITADO') IS NULL THEN NULL
                                          WHEN JSON_VALUE(@ajustes, '$.HABILITADO') = N'1' THEN 1 ELSE 0 END;

    SELECT @unidad AS unidad, @fin AS fecha_referencia, @desde_efectivo AS desde, @punto AS minutos_punto,
           @umbral_min AS umbral_min, @umbral_max AS umbral_max, @umbral_habilitado AS umbral_habilitado;

    -- Lecturas del periodo (una sola lectura de la vista)
    CREATE TABLE #l (variable_num SMALLINT NOT NULL, valor DECIMAL(18, 6) NOT NULL, event_time DATETIME2(3) NOT NULL, inversor_num SMALLINT NOT NULL);
    INSERT INTO #l (variable_num, valor, event_time, inversor_num)
    SELECT variable_num, valor, event_time, inversor_num
    FROM red.MedicionesPorVariable
    WHERE equipo_num = @equipo_num AND event_time >= @inicio AND event_time <= @fin
      AND variable_num IN (@variable_num, @var_corriente, @var_estado);
    CREATE CLUSTERED INDEX cx_l ON #l (event_time, variable_num, inversor_num);

    SELECT p.inicio, CONVERT(CHAR(10), p.inicio, 23) AS dia,
           AVG(m.valor) AS promedio, MIN(m.valor) AS minimo, MAX(m.valor) AS maximo,
           COUNT(*) AS lecturas,
           SUM(CASE WHEN u.habilitado = 1 AND ((u.umbral_max IS NOT NULL AND m.valor > u.umbral_max) OR (u.umbral_min IS NOT NULL AND m.valor < u.umbral_min))
                    THEN 1 ELSE 0 END) AS marcas
    FROM #l m
    CROSS APPLY (SELECT DATEADD(MINUTE, DATEDIFF(MINUTE, @origen, m.event_time) / @punto * @punto, @origen) AS inicio) p
    LEFT JOIN #l c ON c.event_time = m.event_time AND c.inversor_num = m.inversor_num AND c.variable_num = @var_corriente
    LEFT JOIN #l e ON e.event_time = m.event_time AND e.inversor_num = m.inversor_num AND e.variable_num = @var_estado
    OUTER APPLY (SELECT TOP (1) uu.umbral_min, uu.umbral_max, uu.habilitado
                 FROM red.Umbrales uu
                 JOIN red.Inversores iv ON iv.inversor_num = m.inversor_num
                 WHERE uu.variable_num = @variable_num AND uu.vigente_desde <= m.event_time AND (uu.vigente_hasta IS NULL OR uu.vigente_hasta > m.event_time)
                   AND ((uu.ambito = 'INVERSOR' AND uu.inversor_num = m.inversor_num) OR (uu.ambito = 'MODELO' AND uu.modelo_inversor_id = iv.modelo_inversor_id))
                 ORDER BY CASE uu.ambito WHEN 'INVERSOR' THEN 0 ELSE 1 END, uu.vigente_desde DESC) uo
    CROSS APPLY (SELECT CASE WHEN uo.umbral_max IS NOT NULL OR uo.umbral_min IS NOT NULL OR uo.habilitado IS NOT NULL THEN uo.umbral_max ELSE @umbral_max END AS umbral_max,
                        CASE WHEN uo.umbral_max IS NOT NULL OR uo.umbral_min IS NOT NULL OR uo.habilitado IS NOT NULL THEN uo.umbral_min ELSE @umbral_min END AS umbral_min,
                        CASE WHEN uo.umbral_max IS NOT NULL OR uo.umbral_min IS NOT NULL OR uo.habilitado IS NOT NULL THEN uo.habilitado ELSE ISNULL(@umbral_habilitado, 0) END AS habilitado) u
    WHERE m.variable_num = @variable_num
      AND (c.valor > TRY_CAST(sistema.valor_parametro('CORRIENTE_CERO_MAX', 'EQUIPO', @eq_txt, m.event_time) AS DECIMAL(18, 6))
           OR (c.valor IS NULL AND e.valor <> 0))
    GROUP BY p.inicio
    ORDER BY p.inicio
    OPTION (RECOMPILE);
END
GO
