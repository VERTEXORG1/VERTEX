SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_compilacion_datos.sql
-- Datos de una linea y un mes ya compilados, para la grafica y el CSV (V016).
-- Lee ResumenMedicionHora; un CERO cuenta en la linea mientras estuvo en una toma de
-- una caja de esa linea, POR SONDA [V038]: LecturasInversor5min.equipo_num -> Tomas -> CajasInversores (no el listado TomaInversorHistorial).
-- Conjuntos de resultados (siempre los tres, aunque esten vacios):
--   1) por hora y variable de la linea: hora, variable, unidad, minimo (MIN de los minimos),
--      promedio (AVG de los promedios de los CEROS), maximo (MAX de los maximos), ceros, muestras
--   2) tramos de produccion de la linea que tocan el mes: tramo_id, lote, producto, formato,
--      desde, hasta (NULL = abierto), cierre (DETENER | FINALIZAR | CANCELAR | NULL)
--   3) detalle por CERO y hora: cero, variable, hora, minimo, promedio, maximo, muestras
--   4) [S2] puntos anomalos de 5 min de la linea (cero, instante, indice): vacio si el detalle ya se purgo
-- Mes sin compilar: 50404; linea que no existe en Lineas (se lee, no es "1..6"): 50400.
-- [S2] @planta_id opcional (varias plantas repiten el numero de linea); NULL = la planta con menor planta_num que tenga esa linea.
-- Re-ejecutable. Requiere V016, V015 y V017–V027.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_compilacion_datos
    @mes   DATE,
    @linea INT,
    @planta_id UNIQUEIDENTIFIER = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @linea_id UNIQUEIDENTIFIER;
    IF @mes IS NOT NULL AND @linea IS NOT NULL
        SELECT TOP (1) @linea_id = l.linea_id
        FROM dbo.Lineas l JOIN dbo.Plantas p ON p.planta_id = l.planta_id
        WHERE l.numero = @linea AND (@planta_id IS NULL OR l.planta_id = @planta_id)
        ORDER BY p.planta_num;
    IF @linea_id IS NULL
        THROW 50400, N'Mes o linea no validos.', 1;
    SET @mes = DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1);
    DECLARE @sig DATE = DATEADD(MONTH, 1, @mes);
    IF NOT EXISTS (SELECT 1 FROM dbo.CompilacionesMensuales WHERE mes = @mes)
        THROW 50404, N'El mes no esta compilado.', 1;

    CREATE TABLE #r (
        equipo_id   UNIQUEIDENTIFIER NOT NULL,
        variable_id UNIQUEIDENTIFIER NOT NULL,
        hora        DATETIME2(0)     NOT NULL,
        minimo      DECIMAL(18, 6)   NOT NULL,
        promedio    DECIMAL(18, 6)   NOT NULL,
        maximo      DECIMAL(18, 6)   NOT NULL,
        muestras    INT              NOT NULL,
        PRIMARY KEY (equipo_id, variable_id, hora)
    );

    INSERT INTO #r (equipo_id, variable_id, hora, minimo, promedio, maximo, muestras)
    SELECT r.equipo_id, r.variable_id, r.hora, r.minimo, r.promedio, r.maximo, r.muestras
    FROM dbo.ResumenMedicionHora r
    WHERE r.hora >= @mes AND r.hora < @sig
      -- [V038] por SONDA: el equipo cuenta en la linea si en esa hora tuvo lecturas atribuidas (equipo_num) en una toma de una caja de la linea
      AND EXISTS (SELECT 1
                  FROM dbo.Equipos q
                  JOIN dbo.LecturasInversor5min li ON li.equipo_num = q.equipo_num
                                                  AND li.instante > r.hora AND li.instante <= DATEADD(HOUR, 1, r.hora)
                  JOIN dbo.Tomas tm            ON tm.toma_num = li.toma_num
                  JOIN dbo.CajasInversores c   ON c.caja_id = tm.caja_id AND c.linea_id = @linea_id
                  WHERE q.equipo_id = r.equipo_id);

    -- 1) por hora y variable
    SELECT r.hora, v.codigo AS variable, v.unidad,
           MIN(r.minimo) AS minimo,
           CAST(AVG(r.promedio) AS DECIMAL(18, 6)) AS promedio,
           MAX(r.maximo) AS maximo,
           COUNT(DISTINCT r.equipo_id) AS ceros,
           SUM(CAST(r.muestras AS BIGINT)) AS muestras
    FROM #r r
    JOIN dbo.Variables v ON v.variable_id = r.variable_id
    GROUP BY r.hora, v.codigo, v.unidad
    ORDER BY v.codigo, r.hora;

    -- 2) tramos de produccion de la linea que tocan el mes
    SELECT t.tramo_id, l.codigo AS lote, p.nombre AS producto, f.codigo AS formato,
           COALESCE(t.inicio_real, t.inicio_clic) AS desde,
           COALESCE(t.fin_real, t.cierre_clic)    AS hasta,
           t.cierre_tipo AS cierre
    FROM dbo.ProduccionTramos t
    JOIN dbo.ProduccionLotes l     ON l.lote_id = t.lote_id
    JOIN dbo.ProduccionProductos p ON p.producto_id = l.producto_id
    JOIN dbo.ProduccionFormatos f  ON f.formato_id = t.formato_id
    WHERE l.linea_id = @linea_id
      AND COALESCE(t.inicio_real, t.inicio_clic) < @sig
      AND COALESCE(t.fin_real, t.cierre_clic, CAST('9999-12-31' AS DATETIME2(3))) >= @mes
    ORDER BY COALESCE(t.inicio_real, t.inicio_clic), t.tramo_id;

    -- 3) detalle por CERO y hora
    SELECT e.codigo AS cero, v.codigo AS variable, r.hora, r.minimo, r.promedio, r.maximo, r.muestras
    FROM #r r
    JOIN dbo.Equipos e ON e.equipo_id = r.equipo_id
    JOIN dbo.Variables v   ON v.variable_id = r.variable_id
    ORDER BY e.codigo, v.codigo, r.hora;

    -- 4) puntos anomalos de la linea (umbral del parametro ANOMALIA_IDX_UMBRAL al cierre del mes)
    DECLARE @umbral_m INT = CAST(ROUND(TRY_CAST(dbo.fn_vx_parametro('ANOMALIA_IDX_UMBRAL', 'GLOBAL', NULL, DATEADD(SECOND, -1, CAST(@sig AS DATETIME2(3)))) AS DECIMAL(9, 3)) * 1000, 0) AS INT);
    SELECT e.codigo AS cero, a.instante, CAST(a.anomalia_idx_m / 1000.0 AS DECIMAL(9, 3)) AS indice
    FROM dbo.LecturasInversor5min a
    JOIN dbo.Tomas tm          ON tm.toma_num = a.toma_num
    JOIN dbo.CajasInversores c ON c.caja_id = tm.caja_id AND c.linea_id = @linea_id
    JOIN dbo.Equipos e         ON e.equipo_num = a.equipo_num
    WHERE a.instante >= @mes AND a.instante < @sig AND a.anomalia_idx_m >= @umbral_m
    ORDER BY e.codigo, a.instante;
END
GO
