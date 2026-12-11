SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_resumen_estados_sin_lecturas.sql   (V044 / 10/12/2026)
-- Auxiliar de sp_vx_resumen_estados y sp_vx_resumen_estados_cache: el equipo NO tiene ninguna lectura de CORRIENTE_MOTOR / ESTADO_MOTOR
-- pero se pidio un periodo [@desde, @hasta]. Los estados de cada CERO son independientes: no necesita estar funcionando.
-- Precedencia por intervalo: lecturas (no hay) -> mantenimiento registrado (IntervencionesMantenimiento, recortado al periodo, traslapes
-- fusionados) -> APAGADO (sin lecturas) el resto del periodo. Solo lectura. Devuelve los MISMOS conjuntos y columnas que el procedimiento
-- principal (1 resumen, 2 ciclos, 3 mantenimientos, 4 bloques si @detalle, 5 y 6 ciclos completos si @ciclos).
-- Ciclo: sin lecturas no hay contadores de evento; cada intervencion con reinicia_ciclo = 1 abre un ciclo nuevo (contadores en cero).
-- Reglas rotuladas: '1a mantenimiento registrado' y '4d sin lecturas: apagado'.
-- Re-ejecutable (CREATE OR ALTER).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_resumen_estados_sin_lecturas
    @equipo_id     UNIQUEIDENTIFIER,
    @equipo_codigo VARCHAR(30),
    @desde         DATETIME2(3),
    @hasta         DATETIME2(3),
    @detalle       BIT = 0,
    @ciclos        BIT = 0
AS
BEGIN
    SET NOCOUNT ON;

    -- Intervenciones recortadas al periodo
    CREATE TABLE #m (ini DATETIME2(3) NOT NULL, fin DATETIME2(3) NOT NULL);
    INSERT INTO #m (ini, fin)
    SELECT x.ini, x.fin
    FROM dbo.IntervencionesMantenimiento i
    CROSS APPLY (SELECT CASE WHEN i.fecha_inicio < @desde THEN @desde ELSE CAST(i.fecha_inicio AS DATETIME2(3)) END AS ini,
                        CASE WHEN ISNULL(i.fecha_fin, i.fecha_inicio) > @hasta THEN @hasta ELSE CAST(ISNULL(i.fecha_fin, i.fecha_inicio) AS DATETIME2(3)) END AS fin) x
    WHERE i.equipo_id = @equipo_id AND x.fin > x.ini;

    -- Fusion de traslapes
    CREATE TABLE #mm (ini DATETIME2(3) NOT NULL, fin DATETIME2(3) NOT NULL);
    WITH o AS (
        SELECT ini, fin, MAX(fin) OVER (ORDER BY ini, fin ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING) AS prev_max FROM #m
    ), g AS (
        SELECT *, SUM(CASE WHEN prev_max IS NULL OR ini > prev_max THEN 1 ELSE 0 END) OVER (ORDER BY ini, fin ROWS UNBOUNDED PRECEDING) AS grp FROM o
    )
    INSERT INTO #mm (ini, fin) SELECT MIN(ini), MAX(fin) FROM g GROUP BY grp;

    -- Cortes de ciclo (intervenciones que reinician el ciclo) dentro del periodo
    CREATE TABLE #k (corte DATETIME2(3) NOT NULL);
    INSERT INTO #k (corte)
    -- El ciclo nuevo empieza al TERMINAR el mantenimiento: el mantenimiento que cierra un ciclo pertenece a ese ciclo (database/CLAUDE.md).
    -- Numeracion relativa al periodo, como el principal: ciclo 1 = el que contiene @desde.
    SELECT DISTINCT CAST(ISNULL(i.fecha_fin, i.fecha_inicio) AS DATETIME2(3))
    FROM dbo.IntervencionesMantenimiento i
    WHERE i.equipo_id = @equipo_id AND i.reinicia_ciclo = 1
      AND ISNULL(i.fecha_fin, i.fecha_inicio) > @desde
      AND ISNULL(i.fecha_fin, i.fecha_inicio) <= @hasta;

    -- Tramos: mantenimiento y los huecos entre ellos (APAGADO)
    CREATE TABLE #b (inicio DATETIME2(3) NOT NULL PRIMARY KEY, fin DATETIME2(3) NOT NULL, segmento VARCHAR(15) NOT NULL, regla VARCHAR(60) NOT NULL, ciclo INT NOT NULL);
    INSERT INTO #b (inicio, fin, segmento, regla, ciclo)
    SELECT t.inicio, t.fin, t.segmento, t.regla,
           1 + (SELECT COUNT(*) FROM #k k WHERE k.corte <= t.inicio)
    FROM (
        SELECT ini AS inicio, fin, CAST('MANTENIMIENTO' AS VARCHAR(15)) AS segmento, CAST('1a mantenimiento registrado' AS VARCHAR(60)) AS regla FROM #mm
        UNION ALL
        SELECT ISNULL(LAG(fin) OVER (ORDER BY ini), @desde), ini, 'APAGADO', '4d sin lecturas: apagado' FROM #mm
        UNION ALL
        SELECT ISNULL((SELECT MAX(fin) FROM #mm), @desde), @hasta, 'APAGADO', '4d sin lecturas: apagado'
    ) t
    WHERE t.fin > t.inicio;

    -- 1) Resumen
    SELECT @equipo_codigo AS equipo_codigo, @desde AS desde, @hasta AS hasta, @desde AS historia_desde,
           CAST(NULL AS DATETIME2(3)) AS primer_registro, CAST(NULL AS DATETIME2(3)) AS ultimo_registro,
           0.0 AS min_encendido,
           ISNULL(SUM(CASE WHEN segmento = 'APAGADO'       THEN DATEDIFF_BIG(SECOND, inicio, fin) END), 0) / 60.0 AS min_apagado,
           0.0 AS min_evento,
           ISNULL(SUM(CASE WHEN segmento = 'MANTENIMIENTO' THEN DATEDIFF_BIG(SECOND, inicio, fin) END), 0) / 60.0 AS min_mantenimiento,
           (SELECT TOP (1) segmento FROM #b ORDER BY inicio DESC) AS estado_actual,
           0 AS registros_sin_corriente_ni_estado, 0.0 AS min_sin_senal
    FROM #b;

    -- 2) Ciclos que tocan el periodo (sin lecturas: contadores en cero)
    SELECT ciclo, MIN(inicio) AS inicio, MAX(inicio) AS ultimo_registro, 0 AS registros_encendido, 0 AS registros_encendido_con_evento,
           CAST(NULL AS DECIMAL(9,4)) AS porcentaje, CAST(0 AS BIT) AS estado_evento,
           CAST(NULL AS DATETIME2(3)) AS estado_evento_desde, CAST(NULL AS DATETIME2(3)) AS primera_marca
    FROM #b GROUP BY ciclo ORDER BY ciclo;

    -- 3) Mantenimientos del periodo
    SELECT inicio, fin, DATEDIFF_BIG(SECOND, inicio, fin) / 60.0 AS duracion_min
    FROM #b WHERE segmento = 'MANTENIMIENTO' ORDER BY inicio;

    -- 4) Bloques
    IF @detalle = 1
        SELECT inicio, fin, segmento, regla, DATEDIFF_BIG(SECOND, inicio, fin) / 60.0 AS minutos, 0 AS marcas, ciclo
        FROM #b ORDER BY inicio;

    -- 5) y 6) Ciclos completos
    IF @ciclos = 1
    BEGIN
        SELECT ciclo, MIN(inicio) AS inicio, MAX(fin) AS fin,
               CAST(CASE WHEN ciclo < (SELECT MAX(ciclo) FROM #b) THEN 1 ELSE 0 END AS BIT) AS completo,
               0.0 AS min_encendido,
               ISNULL(SUM(CASE WHEN segmento = 'APAGADO'       THEN DATEDIFF_BIG(SECOND, inicio, fin) END), 0) / 60.0 AS min_apagado,
               0.0 AS min_evento,
               ISNULL(SUM(CASE WHEN segmento = 'MANTENIMIENTO' THEN DATEDIFF_BIG(SECOND, inicio, fin) END), 0) / 60.0 AS min_mantenimiento,
               0.0 AS min_sin_senal
        FROM #b GROUP BY ciclo ORDER BY ciclo;

        SELECT inicio, fin, segmento, ciclo, regla, 0 AS marcas FROM #b ORDER BY inicio;
    END
END
GO
