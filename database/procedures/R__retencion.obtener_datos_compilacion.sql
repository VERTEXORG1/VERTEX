SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__retencion.obtener_datos_compilacion.sql  (F07, esquema v2; requiere V052, V058, V059)
-- Version _v2 de sp_vx_compilacion_datos: datos de una linea y un mes compilado para la grafica y el CSV. 4 conjuntos (siempre): 1) por hora y variable (hora, variable, unidad,
--   minimo, promedio, maximo, ceros, muestras); 2) tramos de produccion que tocan el mes (tramo_id, lote, producto, formato, desde, hasta, cierre); 3) detalle por CERO y hora; 4) puntos anomalos (cero, instante, indice).
-- CAMBIOS: @linea sigue siendo el NUMERO (Sistemas.numero), @planta_id -> @planta_num. v2 NO tiene ResumenMedicionHora ni Mediciones: las horas se calculan al vuelo sobre red.LecturasInversor5Min
--   (SQL dinamico por Variables.columna_lectura, igual que antes al compilar); mes PURGADO = detalle vacio (igual que el viejo, que purgaba ResumenMedicionHora). Un CERO cuenta en la linea por SONDA
--   (lecturas con equipo_num en un inversor de una caja del sistema). punto_num -> inversor_num; ProduccionTramos -> CorridasLote (depende de V058). Mes sin compilar: 50404; linea inexistente: 50400.
-- ============================================================
CREATE OR ALTER PROCEDURE retencion.obtener_datos_compilacion
    @mes   DATE,
    @linea INT,
    @planta_num TINYINT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @sistema_id SMALLINT, @planta TINYINT;
    IF @mes IS NOT NULL AND @linea IS NOT NULL
        SELECT TOP (1) @sistema_id = s.sistema_id, @planta = sc.planta_num
        FROM planta.Sistemas s JOIN planta.Secciones sc ON sc.seccion_id = s.seccion_id
        WHERE s.numero = @linea AND s.tipo = 'transporte' AND (@planta_num IS NULL OR sc.planta_num = @planta_num)
        ORDER BY sc.planta_num;
    IF @sistema_id IS NULL THROW 50400, N'Mes o linea no validos.', 1;
    SET @mes = DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1);
    DECLARE @sig DATE = DATEADD(MONTH, 1, @mes);
    IF NOT EXISTS (SELECT 1 FROM retencion.ArchivosMensuales WHERE planta_num = @planta AND mes = @mes AND tipo = 'COMPILACION')
        THROW 50404, N'El mes no esta compilado.', 1;
    CREATE TABLE #r (equipo_num SMALLINT NOT NULL, variable_num SMALLINT NOT NULL, hora DATETIME2(0) NOT NULL,
                     minimo DECIMAL(18, 6) NOT NULL, promedio DECIMAL(18, 6) NOT NULL, maximo DECIMAL(18, 6) NOT NULL, muestras INT NOT NULL,
                     PRIMARY KEY (equipo_num, variable_num, hora));
    DECLARE @vars NVARCHAR(500) = sistema.valor_parametro('GRAFICA_VARIABLES', 'GLOBAL', NULL, DATEADD(SECOND, -1, CAST(@sig AS DATETIME2(3))));
    DECLARE @gv TABLE (n INT IDENTITY(1, 1), variable_num SMALLINT, columna SYSNAME, escala DECIMAL(18, 6));
    INSERT INTO @gv (variable_num, columna, escala)
    SELECT v.variable_num, v.columna_lectura, v.escala
    FROM STRING_SPLIT(ISNULL(@vars, N''), ',') s
    JOIN red.Variables v ON v.codigo = LTRIM(RTRIM(s.value)) AND v.estado <> 'DESHABILITADA' AND v.columna_lectura IS NOT NULL
    WHERE EXISTS (SELECT 1 FROM sys.columns c WHERE c.object_id = OBJECT_ID('red.LecturasInversor5Min') AND c.name = v.columna_lectura);
    DECLARE @i INT = 1, @maxi INT = (SELECT COUNT(*) FROM @gv), @vn SMALLINT, @esc DECIMAL(18, 6), @sql NVARCHAR(MAX);
    WHILE @i <= @maxi
    BEGIN
        SELECT @vn = variable_num, @esc = escala,
               @sql = N'INSERT INTO #r (equipo_num, variable_num, hora, minimo, promedio, maximo, muestras)
                        SELECT l.equipo_num, @vn,
                               DATEADD(HOUR, DATEDIFF(HOUR, CAST(''2000-01-01'' AS DATETIME2(0)), l.instante), CAST(''2000-01-01'' AS DATETIME2(0))),
                               CAST(MIN(l.' + QUOTENAME(columna) + N') * @esc AS DECIMAL(18, 6)),
                               CAST(AVG(CAST(l.' + QUOTENAME(columna) + N' AS DECIMAL(18, 6))) * @esc AS DECIMAL(18, 6)),
                               CAST(MAX(l.' + QUOTENAME(columna) + N') * @esc AS DECIMAL(18, 6)), COUNT(*)
                        FROM red.LecturasInversor5Min l
                        JOIN red.Inversores iv ON iv.inversor_num = l.inversor_num
                        JOIN red.Cajas c ON c.caja_num = iv.caja_num AND c.sistema_id = @sis
                        WHERE l.instante >= @mes AND l.instante < @sig AND l.equipo_num IS NOT NULL AND l.' + QUOTENAME(columna) + N' IS NOT NULL
                        GROUP BY l.equipo_num, DATEADD(HOUR, DATEDIFF(HOUR, CAST(''2000-01-01'' AS DATETIME2(0)), l.instante), CAST(''2000-01-01'' AS DATETIME2(0)))'
        FROM @gv WHERE n = @i;
        EXEC sys.sp_executesql @sql, N'@mes DATE, @sig DATE, @vn SMALLINT, @esc DECIMAL(18, 6), @sis SMALLINT', @mes = @mes, @sig = @sig, @vn = @vn, @esc = @esc, @sis = @sistema_id;
        SET @i += 1;
    END
    -- 1) por hora y variable
    SELECT r.hora, v.codigo AS variable, v.unidad, MIN(r.minimo) AS minimo, CAST(AVG(r.promedio) AS DECIMAL(18, 6)) AS promedio, MAX(r.maximo) AS maximo,
           COUNT(DISTINCT r.equipo_num) AS ceros, SUM(CAST(r.muestras AS BIGINT)) AS muestras
    FROM #r r JOIN red.Variables v ON v.variable_num = r.variable_num
    GROUP BY r.hora, v.codigo, v.unidad ORDER BY v.codigo, r.hora;
    -- 2) tramos (corridas) de produccion del sistema que tocan el mes
    SELECT t.tramo_id, l.codigo AS lote, p.nombre AS producto, f.codigo AS formato,
           COALESCE(t.inicio_real, t.inicio_clic) AS desde, COALESCE(t.fin_real, t.cierre_clic) AS hasta, t.cierre_tipo AS cierre
    FROM produccion.CorridasLote t
    JOIN produccion.Lotes l ON l.lote_id = t.lote_id
    JOIN produccion.Productos p ON p.producto_id = l.producto_id
    JOIN produccion.Formatos f ON f.formato_id = t.formato_id
    WHERE t.sistema_id = @sistema_id AND COALESCE(t.inicio_real, t.inicio_clic) < @sig
      AND COALESCE(t.fin_real, t.cierre_clic, CAST('9999-12-31' AS DATETIME2(3))) >= @mes
    ORDER BY COALESCE(t.inicio_real, t.inicio_clic), t.tramo_id;
    -- 3) detalle por CERO y hora
    SELECT e.codigo AS cero, v.codigo AS variable, r.hora, r.minimo, r.promedio, r.maximo, r.muestras
    FROM #r r JOIN planta.Equipos e ON e.equipo_num = r.equipo_num JOIN red.Variables v ON v.variable_num = r.variable_num
    ORDER BY e.codigo, v.codigo, r.hora;
    -- 4) puntos anomalos (umbral ANOMALIA_IDX_UMBRAL al cierre del mes)
    DECLARE @umbral_m INT = CAST(ROUND(TRY_CAST(sistema.valor_parametro('ANOMALIA_IDX_UMBRAL', 'GLOBAL', NULL, DATEADD(SECOND, -1, CAST(@sig AS DATETIME2(3)))) AS DECIMAL(9, 3)) * 1000, 0) AS INT);
    SELECT e.codigo AS cero, a.instante, CAST(a.anomalia_idx_m / 1000.0 AS DECIMAL(9, 3)) AS indice
    FROM red.LecturasInversor5Min a
    JOIN red.Inversores iv ON iv.inversor_num = a.inversor_num
    JOIN red.Cajas c ON c.caja_num = iv.caja_num AND c.sistema_id = @sistema_id
    JOIN planta.Equipos e ON e.equipo_num = a.equipo_num
    WHERE a.instante >= @mes AND a.instante < @sig AND a.anomalia_idx_m >= @umbral_m
    ORDER BY e.codigo, a.instante;
END
GO
