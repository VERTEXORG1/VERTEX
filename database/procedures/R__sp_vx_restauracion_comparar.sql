SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_restauracion_comparar.sql  (F07 / S2 etapa 3, V027)
-- Guion de restauracion: compara los totales que se recalculan desde el detalle de 5 min con los ResumenMensual* guardados y con
-- ArchivosMensuales.filas. Solo lectura.
--   @mes
--   @base_temporal NULL = el detalle que hay en ESTA base (antes de purgar). Si no, el nombre de la base temporal donde el
--     backend reimporto el archivo descomprimido (mismas tablas LecturasInversor5min, LecturasInversorExtra, LecturasNodo5min,
--     EstadoRegistros, Mediciones); [S2] debe existir y llamarse VERTEX_TEMP* o VERTEX_RESTAURA* (50400 si no). El backend la borra al terminar.
--   @diferencias OUTPUT: filas con diferencia distinta de 0.
-- Conjunto de resultados (una fila por concepto): concepto ('FILAS_DATOS' | 'SEG_MARCHA_TOMA' | 'ARRANQUES_TOMA' | 'KWH_TOMA' |
--   'VENTANAS_NODO'), clave (texto: toma o nodo; vacio en FILAS_DATOS), esperado (lo guardado), obtenido (lo recalculado desde el
--   detalle), diferencia = obtenido - esperado. Restauracion correcta = ninguna diferencia (@diferencias = 0).
-- [S2] FILAS_DATOS: esperado = Σ ArchivosMensuales.filas DATOS_5MIN del mes; obtenido = filas de las 5 tablas. Con la base ya purgada
--   y @base_temporal NULL todo da diferencia: se compara contra la base temporal.
-- Re-ejecutable. Requiere V027.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_restauracion_comparar
    @mes           DATE,
    @base_temporal SYSNAME = NULL,
    @diferencias   INT = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    IF @mes IS NULL THROW 50400, N'Indica el mes.', 1;
    SET @mes = DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1);
    DECLARE @sig DATE = DATEADD(MONTH, 1, @mes);
    IF NOT EXISTS (SELECT 1 FROM dbo.CompilacionesMensuales WHERE mes = @mes) THROW 50404, N'El mes no esta compilado.', 1;

    DECLARE @pref NVARCHAR(300) = N'';
    IF @base_temporal IS NOT NULL
    BEGIN
        IF NOT (@base_temporal LIKE N'VERTEX[_]TEMP%' OR @base_temporal LIKE N'VERTEX[_]RESTAURA%') OR DB_ID(@base_temporal) IS NULL
            THROW 50400, N'La base temporal debe existir y llamarse VERTEX_TEMP* o VERTEX_RESTAURA*.', 1;
        SET @pref = QUOTENAME(@base_temporal) + N'.dbo.';
    END
    ELSE SET @pref = N'dbo.';

    CREATE TABLE #o (concepto VARCHAR(20) NOT NULL, clave NVARCHAR(40) NOT NULL, obtenido DECIMAL(18, 3) NULL);
    DECLARE @sql NVARCHAR(MAX) = N'
    INSERT INTO #o SELECT ''FILAS_DATOS'', N'''',
        (SELECT COUNT_BIG(*) FROM ' + @pref + N'LecturasInversor5min WHERE instante >= @mes AND instante < @sig)
      + (SELECT COUNT_BIG(*) FROM ' + @pref + N'LecturasInversorExtra WHERE instante >= @mes AND instante < @sig)
      + (SELECT COUNT_BIG(*) FROM ' + @pref + N'LecturasNodo5min WHERE instante >= @mes AND instante < @sig)
      + (SELECT COUNT_BIG(*) FROM ' + @pref + N'EstadoRegistros WHERE event_time >= @mes AND event_time < @sig)
      + (SELECT COUNT_BIG(*) FROM ' + @pref + N'Mediciones WHERE event_time >= @mes AND event_time < @sig AND equipo_id IS NOT NULL);
    INSERT INTO #o SELECT ''SEG_MARCHA_TOMA'', CAST(toma_num AS NVARCHAR(40)), SUM(CAST(seg_marcha AS BIGINT)) FROM ' + @pref + N'LecturasInversor5min WHERE instante >= @mes AND instante < @sig GROUP BY toma_num;
    INSERT INTO #o SELECT ''ARRANQUES_TOMA'', CAST(toma_num AS NVARCHAR(40)), SUM(CAST(arranques AS BIGINT)) FROM ' + @pref + N'LecturasInversor5min WHERE instante >= @mes AND instante < @sig GROUP BY toma_num;
    INSERT INTO #o SELECT ''KWH_TOMA'', CAST(toma_num AS NVARCHAR(40)), CAST(SUM(CAST(energia_wh AS BIGINT)) / 1000.0 AS DECIMAL(12, 3)) FROM ' + @pref + N'LecturasInversor5min WHERE instante >= @mes AND instante < @sig GROUP BY toma_num;
    INSERT INTO #o SELECT ''VENTANAS_NODO'', CAST(nodo_num AS NVARCHAR(40)), COUNT(*) FROM ' + @pref + N'LecturasNodo5min WHERE instante >= @mes AND instante < @sig GROUP BY nodo_num;';
    EXEC sys.sp_executesql @sql, N'@mes DATE, @sig DATE', @mes = @mes, @sig = @sig;

    CREATE TABLE #e (concepto VARCHAR(20) NOT NULL, clave NVARCHAR(40) NOT NULL, esperado DECIMAL(18, 3) NULL);
    INSERT INTO #e SELECT 'FILAS_DATOS', N'', ISNULL(SUM(filas), 0) FROM dbo.ArchivosMensuales WHERE mes = @mes AND tipo = 'DATOS_5MIN';
    INSERT INTO #e SELECT 'SEG_MARCHA_TOMA', CAST(toma_num AS NVARCHAR(40)), seg_marcha FROM dbo.ResumenMensualToma WHERE mes = @mes;
    INSERT INTO #e SELECT 'ARRANQUES_TOMA', CAST(toma_num AS NVARCHAR(40)), arranques FROM dbo.ResumenMensualToma WHERE mes = @mes;
    INSERT INTO #e SELECT 'KWH_TOMA', CAST(toma_num AS NVARCHAR(40)), kwh FROM dbo.ResumenMensualToma WHERE mes = @mes AND kwh IS NOT NULL;
    INSERT INTO #e SELECT 'VENTANAS_NODO', CAST(nodo_num AS NVARCHAR(40)), ventanas_recibidas FROM dbo.ResumenMensualNodo WHERE mes = @mes;

    SELECT x.concepto, x.clave, x.esperado, x.obtenido, diferencia = x.obtenido - x.esperado
    INTO #r
    FROM (SELECT COALESCE(e.concepto, o.concepto) AS concepto, COALESCE(e.clave, o.clave) AS clave,
                 ISNULL(e.esperado, 0) AS esperado, ISNULL(o.obtenido, 0) AS obtenido
          FROM #e e FULL JOIN #o o ON o.concepto = e.concepto AND o.clave = e.clave) x;

    SELECT @diferencias = COUNT(*) FROM #r WHERE diferencia <> 0;
    SELECT concepto, clave, esperado, obtenido, diferencia FROM #r ORDER BY concepto, TRY_CAST(clave AS INT), clave;
END
GO
