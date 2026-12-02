SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_compilacion_datos.sql
-- Datos de una linea y un mes ya compilados, para la grafica y el CSV (V016).
-- Lee ResumenMedicionHora; un CERO cuenta en la linea mientras estuvo en una toma de
-- una caja de esa linea (TomaInversorHistorial -> Tomas -> CajasInversores).
-- Conjuntos de resultados (siempre los tres, aunque esten vacios):
--   1) por hora y variable de la linea: hora, variable, unidad, minimo (MIN de los minimos),
--      promedio (AVG de los promedios de los CEROS), maximo (MAX de los maximos), ceros, muestras
--   2) tramos de produccion de la linea que tocan el mes: tramo_id, lote, producto, formato,
--      desde, hasta (NULL = abierto), cierre (DETENER | FINALIZAR | CANCELAR | NULL)
--   3) detalle por CERO y hora: cero, variable, hora, minimo, promedio, maximo, muestras
-- Mes sin compilar o linea fuera de 1..6: 50400.
-- Re-ejecutable. Requiere V016 y V015.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_compilacion_datos
    @mes   DATE,
    @linea INT
AS
BEGIN
    SET NOCOUNT ON;

    IF @mes IS NULL OR @linea IS NULL OR @linea NOT BETWEEN 1 AND 6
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
      AND EXISTS (SELECT 1
                  FROM dbo.TomaInversorHistorial h
                  JOIN dbo.Tomas tm            ON tm.toma_id = h.toma_id
                  JOIN dbo.CajasInversores c   ON c.caja_id = tm.caja_id AND c.linea = @linea
                  WHERE h.equipo_id = r.equipo_id
                    AND h.desde < DATEADD(HOUR, 1, r.hora)
                    AND (h.hasta IS NULL OR h.hasta > r.hora));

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
    WHERE t.linea = @linea
      AND COALESCE(t.inicio_real, t.inicio_clic) < @sig
      AND COALESCE(t.fin_real, t.cierre_clic, CAST('9999-12-31' AS DATETIME2(3))) >= @mes
    ORDER BY COALESCE(t.inicio_real, t.inicio_clic), t.tramo_id;

    -- 3) detalle por CERO y hora
    SELECT e.codigo AS cero, v.codigo AS variable, r.hora, r.minimo, r.promedio, r.maximo, r.muestras
    FROM #r r
    JOIN dbo.EquiposCero e ON e.equipo_id = r.equipo_id
    JOIN dbo.Variables v   ON v.variable_id = r.variable_id
    ORDER BY e.codigo, v.codigo, r.hora;
END
GO
