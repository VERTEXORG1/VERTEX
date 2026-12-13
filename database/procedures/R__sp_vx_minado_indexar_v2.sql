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
-- R__sp_vx_minado_indexar_v2.sql  (F07, registro del minado en el esquema v2)
-- ESCRITA, SIN APLICAR. Version v2 de dbo.sp_vx_minado_indexar (la vieja no se toca). Requiere V054 y dbo.fn_vx_minado_filas_v2.
-- Crea una v2.MinadoCorrida (@Bloque, @Mes 'AAAA-MM') y registra en v2.MinadoFila todas las filas de ese mes de las tablas operativas v2 que
-- inyecta el minado (las lista dbo.fn_vx_minado_filas_v2: sesiones, paros, eventos de red, cambios de estado, fallas de inversor, lecturas del
-- medidor) mas el lote de captura (v2.Paquetes, un paquete por caja y dia: su fecha es la primera ventana de las lecturas comprimidas del paquete
-- [JSON $[0].instante de contenido_comprimido, que absorbio a RegistrosOriginales]; sin ella, recibido_en).
-- Las tablas de produccion, calendario, programa y mantenimiento se agregan a la funcion el dia 3; aqui no cambia nada para ellas.
-- Re-ejecutable: no duplica (UX Tabla + Clave); una fila ya indexada en otra corrida no se registra de nuevo.
-- El mes es el mes de Colombia: [AAAA-MM-01 05:00, mes siguiente 05:00) en UTC. Horas en UTC.
-- @IncluirCaptura = 0 omite el lote de captura (descomprimir miles de paquetes pesa; las pruebas lo apagan).
-- Devuelve (si @Silencioso = 0): una fila por tabla con filas nuevas y ya indexadas.
-- Tabla y Clave son varchar (como v2.MinadoFila): los literales van SIN N'' para no convertir la columna a nvarchar al comparar.
-- REVERSA: DROP PROCEDURE dbo.sp_vx_minado_indexar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_minado_indexar_v2
    @Mes            CHAR(7),
    @Bloque         NVARCHAR(40),
    @Guion          NVARCHAR(100) = NULL,
    @IncluirCaptura BIT           = 1,
    @Silencioso     BIT           = 0,
    @CorridaId      SMALLINT      = NULL OUTPUT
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

    INSERT v2.MinadoCorrida (Bloque, Mes, Guion) VALUES (@Bloque, @Mes, @Guion);
    SET @CorridaId = CAST(SCOPE_IDENTITY() AS SMALLINT);

    BEGIN TRY
        CREATE TABLE #n (Tabla VARCHAR(40) COLLATE DATABASE_DEFAULT NOT NULL, Clave VARCHAR(100) COLLATE DATABASE_DEFAULT NOT NULL, FechaDato DATETIME2(3) NULL, PRIMARY KEY (Tabla, Clave));
        CREATE TABLE #ya (Tabla VARCHAR(40) COLLATE DATABASE_DEFAULT NOT NULL PRIMARY KEY, Ya INT NOT NULL);

        -- Filas del mes que aun no estan registradas
        INSERT #n (Tabla, Clave, FechaDato)
        SELECT x.Tabla, x.Clave, x.FechaDato
        FROM dbo.fn_vx_minado_filas_v2() x
        WHERE x.FechaDato >= @ini AND x.FechaDato < @fin
          AND NOT EXISTS (SELECT 1 FROM v2.MinadoFila f WHERE f.Tabla = x.Tabla AND f.Clave = x.Clave);

        INSERT #ya (Tabla, Ya)
        SELECT x.Tabla, COUNT(*)
        FROM dbo.fn_vx_minado_filas_v2() x
        WHERE x.FechaDato >= @ini AND x.FechaDato < @fin
          AND EXISTS (SELECT 1 FROM v2.MinadoFila f WHERE f.Tabla = x.Tabla AND f.Clave = x.Clave)
        GROUP BY x.Tabla;

        -- Lotes de captura: una fila por paquete; la fecha es la primera ventana del paquete (o recibido_en si no hay contenido)
        IF @IncluirCaptura = 1
        BEGIN
            INSERT #n (Tabla, Clave, FechaDato)
            SELECT 'Paquetes', CONVERT(VARCHAR(100), p.paquete_id),
                   CAST(ISNULL(TRY_CONVERT(DATETIME2(3), JSON_VALUE(CAST(DECOMPRESS(p.contenido_comprimido) AS NVARCHAR(MAX)), '$[0].instante'), 126),
                               p.recibido_en) AS DATETIME2(3))
            FROM v2.Paquetes p
            WHERE NOT EXISTS (SELECT 1 FROM v2.MinadoFila f WHERE f.Tabla = 'Paquetes' AND f.Clave = CONVERT(VARCHAR(100), p.paquete_id));
            -- los que caen fuera del mes se quitan (se indexaran con su mes)
            DELETE FROM #n WHERE Tabla = 'Paquetes' AND (FechaDato IS NULL OR FechaDato < @ini OR FechaDato >= @fin);
            INSERT #ya (Tabla, Ya)
            SELECT 'Paquetes', COUNT(*) FROM v2.MinadoFila f JOIN v2.MinadoCorrida c ON c.CorridaId = f.CorridaId
            WHERE f.Tabla = 'Paquetes' AND c.Mes = @Mes AND f.CorridaId <> @CorridaId
            HAVING COUNT(*) > 0;
        END

        BEGIN TRANSACTION;
        INSERT v2.MinadoFila (CorridaId, Tabla, Clave, NumFila, FechaDato, Estado)
        SELECT @CorridaId, n.Tabla, n.Clave,
               ROW_NUMBER() OVER (PARTITION BY n.Tabla ORDER BY n.FechaDato, n.Clave), n.FechaDato, 'OK'
        FROM #n n;
        DECLARE @filas INT = @@ROWCOUNT;
        UPDATE v2.MinadoCorrida SET Fin = SYSUTCDATETIME(), Estado = 'COMPLETA',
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
        UPDATE v2.MinadoCorrida SET Fin = SYSUTCDATETIME(), Estado = 'ERROR', Nota = LEFT(ERROR_MESSAGE(), 400) WHERE CorridaId = @CorridaId;
        THROW;
    END CATCH
END
GO
SET NOEXEC OFF;
GO
