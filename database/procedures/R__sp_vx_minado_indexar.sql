SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_minado_indexar.sql  (F07 / S3 · V033, registro del minado)
-- Crea una MinadoCorrida (@Bloque, @Mes 'AAAA-MM') y registra en MinadoFila todas las filas de ese mes de las tablas operativas
-- que inyecta el minado (las lista dbo.fn_vx_minado_filas: lotes de produccion, tramos, fechas y cierre de lote, programa, calendario,
-- sesiones, paros, interrupciones, bajones, cambios de estado, fallas de inversor, ordenes de mantenimiento, cargas SAP,
-- lecturas del medidor y avisos de huerfanas de V032) mas el lote de captura (PaquetesAdquisicion, uno por nodo y dia: su
-- fecha es la primera ventana de las lecturas comprimidas; sin ellas, received_time).
-- Re-ejecutable: no duplica (UX Tabla + Clave); una fila ya indexada en otra corrida no se registra de nuevo.
-- El mes es el mes de Colombia: [AAAA-MM-01 05:00, mes siguiente 05:00) en UTC. Horas en UTC.
-- Fuera (ver cabecera de fn_vx_minado_filas): catalogos del bloque 1 sin fecha, historial de tomas, auditoria, lecturas de 5 min.
-- @IncluirCaptura = 0 omite el lote de captura (descomprimir miles de lotes pesa; las pruebas lo apagan).
-- Devuelve (si @Silencioso = 0): una fila por tabla con filas nuevas y ya indexadas.
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_minado_indexar
    @Mes            CHAR(7),
    @Bloque         NVARCHAR(40),
    @Guion          NVARCHAR(100) = NULL,
    @IncluirCaptura BIT           = 1,
    @Silencioso     BIT           = 0,
    @CorridaId      INT           = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @d DATE = TRY_CONVERT(DATE, @Mes + '-01', 23);
    IF @d IS NULL OR @Mes NOT LIKE '[0-9][0-9][0-9][0-9]-[01][0-9]'
        THROW 50433, N'El mes debe ser AAAA-MM (por ejemplo 2026-07).', 1;
    IF @Bloque IS NULL OR LEN(LTRIM(RTRIM(@Bloque))) = 0
        THROW 50433, N'Falta el bloque.', 1;
    DECLARE @ini DATETIME2(3) = DATEADD(HOUR, 5, CAST(@d AS DATETIME2(3)));
    DECLARE @fin DATETIME2(3) = DATEADD(HOUR, 5, CAST(DATEADD(MONTH, 1, @d) AS DATETIME2(3)));

    INSERT dbo.MinadoCorrida (Bloque, Mes, Guion) VALUES (@Bloque, @Mes, @Guion);
    SET @CorridaId = SCOPE_IDENTITY();

    BEGIN TRY
        CREATE TABLE #n (Tabla SYSNAME COLLATE DATABASE_DEFAULT NOT NULL, Clave NVARCHAR(100) COLLATE DATABASE_DEFAULT NOT NULL, FechaDato DATETIME2(3) NULL, PRIMARY KEY (Tabla, Clave));
        CREATE TABLE #ya (Tabla SYSNAME COLLATE DATABASE_DEFAULT NOT NULL PRIMARY KEY, Ya INT NOT NULL);

        -- Filas del mes que aun no estan registradas
        INSERT #n (Tabla, Clave, FechaDato)
        SELECT x.Tabla, x.Clave, x.FechaDato
        FROM dbo.fn_vx_minado_filas() x
        WHERE x.FechaDato >= @ini AND x.FechaDato < @fin
          AND NOT EXISTS (SELECT 1 FROM dbo.MinadoFila f WHERE f.Tabla = x.Tabla AND f.Clave = x.Clave);

        INSERT #ya (Tabla, Ya)
        SELECT x.Tabla, COUNT(*)
        FROM dbo.fn_vx_minado_filas() x
        WHERE x.FechaDato >= @ini AND x.FechaDato < @fin
          AND EXISTS (SELECT 1 FROM dbo.MinadoFila f WHERE f.Tabla = x.Tabla AND f.Clave = x.Clave)
        GROUP BY x.Tabla;

        -- Lotes de captura: una fila por lote; la fecha es la primera ventana del lote (o received_time si no hay payload)
        IF @IncluirCaptura = 1
        BEGIN
            INSERT #n (Tabla, Clave, FechaDato)
            SELECT N'PaquetesAdquisicion', CONVERT(NVARCHAR(100), p.paquete_id),
                   CAST(ISNULL(TRY_CONVERT(DATETIME2(3), JSON_VALUE(CAST(DECOMPRESS(r.payload_comprimido) AS NVARCHAR(MAX)), '$[0].instante'), 126),
                               p.received_time) AS DATETIME2(3))
            FROM dbo.PaquetesAdquisicion p
            OUTER APPLY (SELECT TOP (1) o.payload_comprimido FROM dbo.RegistrosOriginales o
                         WHERE o.paquete_id = p.paquete_id AND o.payload_comprimido IS NOT NULL) r
            WHERE NOT EXISTS (SELECT 1 FROM dbo.MinadoFila f WHERE f.Tabla = N'PaquetesAdquisicion' AND f.Clave = CONVERT(NVARCHAR(100), p.paquete_id));
            -- los que caen fuera del mes se quitan (se indexaran con su mes)
            DELETE FROM #n WHERE Tabla = N'PaquetesAdquisicion' AND (FechaDato IS NULL OR FechaDato < @ini OR FechaDato >= @fin);
            INSERT #ya (Tabla, Ya)
            SELECT N'PaquetesAdquisicion', COUNT(*) FROM dbo.MinadoFila f JOIN dbo.MinadoCorrida c ON c.CorridaId = f.CorridaId
            WHERE f.Tabla = N'PaquetesAdquisicion' AND c.Mes = @Mes AND f.CorridaId <> @CorridaId
            HAVING COUNT(*) > 0;
        END

        BEGIN TRANSACTION;
        INSERT dbo.MinadoFila (CorridaId, Tabla, Clave, NumFila, FechaDato, Estado)
        SELECT @CorridaId, n.Tabla, n.Clave,
               ROW_NUMBER() OVER (PARTITION BY n.Tabla ORDER BY n.FechaDato, n.Clave), n.FechaDato, 'OK'
        FROM #n n;
        DECLARE @filas INT = @@ROWCOUNT;
        UPDATE dbo.MinadoCorrida SET Fin = SYSUTCDATETIME(), Estado = 'COMPLETA',
               Nota = LEFT(CONCAT(N'Filas nuevas: ', @filas, N'. Captura ', CASE WHEN @IncluirCaptura = 1 THEN N'incluida.' ELSE N'omitida.' END), 400)
        WHERE CorridaId = @CorridaId;
        COMMIT TRANSACTION;

        IF @Silencioso = 0
            SELECT ISNULL(a.Tabla, b.Tabla) AS Tabla, ISNULL(a.Nuevas, 0) AS Nuevas, ISNULL(b.Ya, 0) AS YaIndexadas, @CorridaId AS CorridaId
            FROM (SELECT Tabla, COUNT(*) AS Nuevas FROM #n GROUP BY Tabla) a
            FULL JOIN #ya b ON b.Tabla = a.Tabla
            ORDER BY 1;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        UPDATE dbo.MinadoCorrida SET Fin = SYSUTCDATETIME(), Estado = 'ERROR', Nota = LEFT(ERROR_MESSAGE(), 400) WHERE CorridaId = @CorridaId;
        THROW;
    END CATCH
END
GO
