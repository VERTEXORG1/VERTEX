SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- guarda: solo VERTEX_V2
IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'Solo se aplica en VERTEX_V2 (base actual: %s).', 16, 1, N'otra');
    SET NOEXEC ON;
END;
GO

-- ============================================================
-- R__sp_vx_restauracion_comparar_v2.sql  (F07, esquema v2)
-- ESCRITA, SIN APLICAR. Version v2 de dbo.sp_vx_restauracion_comparar (la vieja no se toca). Solo lectura.
-- Guion de restauracion: compara los totales que se recalculan desde el detalle de 5 min con lo guardado en el resumen diario
-- (v2.ResumenDiarioEquipo / v2.ResumenDiarioCaja, que absorbieron a ResumenMensualToma / ResumenMensualNodo) y con la cuenta de filas del archivo.
--   @mes
--   @base_temporal NULL = el detalle que hay en ESTA base (antes de purgar). Si no, el nombre de la base temporal donde el backend reimporto
--     el archivo descomprimido (mismas tablas en su esquema v2: LecturasInversor5min, LecturasNodo5min, BloquesEstado); debe existir y llamarse
--     VERTEX_TEMP* o VERTEX_RESTAURA* (50400 si no). El backend la borra al terminar.
--   @diferencias OUTPUT: filas con diferencia distinta de 0.
-- Conjunto de resultados (una fila por concepto): concepto ('FILAS_DATOS' | 'SEG_MARCHA_EQUIPO' | 'ARRANQUES_EQUIPO' | 'KWH_EQUIPO' |
--   'VENTANAS_CAJA'), clave (texto: inversor_num o caja_num; vacio en FILAS_DATOS), esperado (lo guardado), obtenido (lo recalculado desde el detalle),
--   diferencia = obtenido - esperado. Restauracion correcta = ninguna diferencia (@diferencias = 0).
-- CAMBIOS RESPECTO DEL VIEJO (nada mas):
--   * toma_num -> inversor_num y nodo_num -> caja_num (los conceptos *_TOMA y VENTANAS_NODO pasan a *_INVERSOR y VENTANAS_CAJA).
--   * LecturasInversorExtra y Mediciones fueron ELIMINADAS: salen de FILAS_DATOS (son 3 tablas de detalle: inversor 5 min, caja 5 min y BloquesEstado).
--   * EstadoRegistros -> v2.BloquesEstado clase 'R' (columna de tiempo: inicio, antes event_time).
--   * Lo «esperado» sale del resumen DIARIO del mes (suma de dias UTC: v2.ResumenDiarioEquipo por inversor_num: seg_marcha, arranques, kwh; v2.ResumenDiarioCaja:
--     muestras = ventanas recibidas por caja) en vez del mensual. Como los dias son UTC y el filtro del detalle tambien, los totales son comparables.
--   * «El mes no esta compilado» (CompilacionesMensuales no tiene destino en v2) pasa a «el mes no tiene resumen diario» (50404).
--   * FILAS_DATOS: esperado = suma de filas DATOS_5MIN del mes en v2.ArchivosDetalle. Esa tabla se crea el dia 3: mientras no exista, FILAS_DATOS se omite
--     (ni esperado ni obtenido). SUPUESTO a confirmar al crearla: columnas mes, tipo ('DATOS_5MIN') y filas, como ArchivosMensuales.
-- Re-ejecutable.
-- REVERSA: DROP PROCEDURE dbo.sp_vx_restauracion_comparar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_restauracion_comparar_v2
    @mes           DATE,
    @base_temporal SYSNAME = NULL,
    @diferencias   INT = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    IF @mes IS NULL THROW 50400, N'Indica el mes.', 1;
    SET @mes = DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1);
    DECLARE @sig DATE = DATEADD(MONTH, 1, @mes);
    IF NOT EXISTS (SELECT 1 FROM v2.ResumenDiarioEquipo WHERE fecha >= @mes AND fecha < @sig) THROW 50404, N'El mes no tiene resumen diario.', 1;

    DECLARE @pref NVARCHAR(300) = N'';
    IF @base_temporal IS NOT NULL
    BEGIN
        IF NOT (@base_temporal LIKE N'VERTEX[_]TEMP%' OR @base_temporal LIKE N'VERTEX[_]RESTAURA%') OR DB_ID(@base_temporal) IS NULL
            THROW 50400, N'La base temporal debe existir y llamarse VERTEX_TEMP* o VERTEX_RESTAURA*.', 1;
        SET @pref = QUOTENAME(@base_temporal) + N'.v2.';
    END
    ELSE SET @pref = N'v2.';

    DECLARE @conArchivos BIT = CASE WHEN OBJECT_ID(N'v2.ArchivosDetalle', N'U') IS NOT NULL THEN 1 ELSE 0 END;

    CREATE TABLE #o (concepto VARCHAR(20) NOT NULL, clave NVARCHAR(40) NOT NULL, obtenido DECIMAL(18, 3) NULL);
    DECLARE @sql NVARCHAR(MAX) = N'';
    IF @conArchivos = 1
        SET @sql = N'
    INSERT INTO #o SELECT ''FILAS_DATOS'', N'''',
        (SELECT COUNT_BIG(*) FROM ' + @pref + N'LecturasInversor5min WHERE instante >= @mes AND instante < @sig)
      + (SELECT COUNT_BIG(*) FROM ' + @pref + N'LecturasNodo5min WHERE instante >= @mes AND instante < @sig)
      + (SELECT COUNT_BIG(*) FROM ' + @pref + N'BloquesEstado WHERE clase = ''R'' AND inicio >= @mes AND inicio < @sig);';
    SET @sql = @sql + N'
    INSERT INTO #o SELECT ''SEG_MARCHA_EQUIPO'', CAST(equipo_num AS NVARCHAR(40)), SUM(CAST(seg_marcha AS BIGINT)) FROM ' + @pref + N'LecturasInversor5min WHERE instante >= @mes AND instante < @sig AND equipo_num IS NOT NULL GROUP BY equipo_num;
    INSERT INTO #o SELECT ''ARRANQUES_EQUIPO'', CAST(equipo_num AS NVARCHAR(40)), SUM(CAST(arranques AS BIGINT)) FROM ' + @pref + N'LecturasInversor5min WHERE instante >= @mes AND instante < @sig AND equipo_num IS NOT NULL GROUP BY equipo_num;
    INSERT INTO #o SELECT ''KWH_EQUIPO'', CAST(equipo_num AS NVARCHAR(40)), CAST(SUM(CAST(energia_wh AS BIGINT)) / 1000.0 AS DECIMAL(12, 3)) FROM ' + @pref + N'LecturasInversor5min WHERE instante >= @mes AND instante < @sig AND equipo_num IS NOT NULL GROUP BY equipo_num;
    INSERT INTO #o SELECT ''VENTANAS_CAJA'', CAST(caja_num AS NVARCHAR(40)), COUNT(*) FROM ' + @pref + N'LecturasNodo5min WHERE instante >= @mes AND instante < @sig GROUP BY caja_num;';
    EXEC sys.sp_executesql @sql, N'@mes DATE, @sig DATE', @mes = @mes, @sig = @sig;

    CREATE TABLE #e (concepto VARCHAR(20) NOT NULL, clave NVARCHAR(40) NOT NULL, esperado DECIMAL(18, 3) NULL);
    IF @conArchivos = 1
        EXEC sys.sp_executesql N'INSERT INTO #e SELECT ''FILAS_DATOS'', N'''', ISNULL(SUM(filas), 0) FROM v2.ArchivosDetalle WHERE mes = @mes AND tipo = ''DATOS_5MIN'';',
             N'@mes DATE', @mes = @mes;
    -- 17/12/2026: por equipo, no por inversor. Un equipo de 2 motores (1M/2M) tiene dos inversores y el resumen diario
    -- guarda una fila por equipo (con un solo inversor_num): comparar por inversor daba diferencias falsas.
    INSERT INTO #e SELECT 'SEG_MARCHA_EQUIPO', CAST(equipo_num AS NVARCHAR(40)), SUM(CAST(seg_marcha AS BIGINT)) FROM v2.ResumenDiarioEquipo
        WHERE fecha >= @mes AND fecha < @sig AND inversor_num IS NOT NULL GROUP BY equipo_num;
    INSERT INTO #e SELECT 'ARRANQUES_EQUIPO', CAST(equipo_num AS NVARCHAR(40)), SUM(CAST(arranques AS BIGINT)) FROM v2.ResumenDiarioEquipo
        WHERE fecha >= @mes AND fecha < @sig AND inversor_num IS NOT NULL GROUP BY equipo_num;
    INSERT INTO #e SELECT 'KWH_EQUIPO', CAST(equipo_num AS NVARCHAR(40)), SUM(kwh) FROM v2.ResumenDiarioEquipo
        WHERE fecha >= @mes AND fecha < @sig AND inversor_num IS NOT NULL AND kwh IS NOT NULL GROUP BY equipo_num;
    INSERT INTO #e SELECT 'VENTANAS_CAJA', CAST(caja_num AS NVARCHAR(40)), SUM(CAST(muestras AS BIGINT)) FROM v2.ResumenDiarioCaja
        WHERE fecha >= @mes AND fecha < @sig GROUP BY caja_num;

    SELECT x.concepto, x.clave, x.esperado, x.obtenido, diferencia = x.obtenido - x.esperado
    INTO #r
    FROM (SELECT COALESCE(e.concepto, o.concepto) AS concepto, COALESCE(e.clave, o.clave) AS clave,
                 ISNULL(e.esperado, 0) AS esperado, ISNULL(o.obtenido, 0) AS obtenido
          FROM #e e FULL JOIN #o o ON o.concepto = e.concepto AND o.clave = e.clave) x;

    SELECT @diferencias = COUNT(*) FROM #r WHERE diferencia <> 0;
    SELECT concepto, clave, esperado, obtenido, diferencia FROM #r ORDER BY concepto, TRY_CAST(clave AS INT), clave;
END
GO
SET NOEXEC OFF;
GO
