SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_produccion_programa_cargar.sql
-- Carga del programa de produccion pegado desde Excel (V015). No se sube ningun
-- archivo: el backend parte el texto pegado en celdas y lo envia en @filas:
--   [{"fila":1,"producto":"Diamante","formato":"60x60","linea":"3",
--     "inicio":"02/12/2026 06:00","fin":"03/12/2026 18:00","m2":"3.200,5"}, ...]
--   inicio/fin: dd/mm/aaaa hh:mm en hora de Colombia (UTC-5) -> se guardan en UTC.
--   m2: coma decimal; los puntos son separadores de miles.
--   formato: ancho x largo en cm ("60x60", "60 X 60", "60*60" o con el signo x).
-- @confirmar = 0: vista previa, no graba nada.
-- @confirmar = 1: graba en una transaccion todas las filas no rechazadas (todo o
--   nada); los productos y formatos nuevos se crean solos; cada lote recibe su
--   codigo LT-00001 del consecutivo (UPDLOCK, sin huecos) y entra como PROGRAMADO.
-- Rechazo: dato faltante o invalido, fin <= inicio, linea fuera de 1..6, m2 <= 0.
-- Aviso (se carga igual): producto nuevo, formato nuevo, inicio pasado, choque
--   con otro lote de la linea (programado, en proceso o detenido) o del mismo pegado.
-- Maximo 500 filas. Solo ADMINISTRADOR o DIRECTOR_PRODUCCION (50403).
-- Audita PROD_PROGRAMA_CARGAR al confirmar.
-- Devuelve: 1) resumen (filas, validas, con_aviso, rechazadas, codigo_desde,
--   codigo_hasta, cargadas); 2) filas con estado VALIDA | AVISO | RECHAZADA,
--   mensaje y el codigo (que recibira o que recibio).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_produccion_programa_cargar
    @actor_id  UNIQUEIDENTIFIER,
    @filas     NVARCHAR(MAX),
    @confirmar BIT = 0,
    @ip_origen VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_produccion_verificar @actor_id, 'PROD_PROGRAMA_CARGAR', 'ProduccionLotes', NULL, @ip_origen,
                                              @username OUTPUT, @contexto OUTPUT;

    IF @filas IS NULL OR ISJSON(@filas) = 0
        THROW 50400, N'No llegaron filas para cargar.', 1;

    -- COLLATE DATABASE_DEFAULT: tempdb tiene otra intercalacion
    CREATE TABLE #f (
        fila        INT           NOT NULL PRIMARY KEY,
        producto    NVARCHAR(400) COLLATE DATABASE_DEFAULT NULL,
        formato_txt NVARCHAR(100) COLLATE DATABASE_DEFAULT NULL,
        linea_txt   NVARCHAR(50) COLLATE DATABASE_DEFAULT NULL,
        inicio_txt  NVARCHAR(50) COLLATE DATABASE_DEFAULT NULL,
        fin_txt     NVARCHAR(50) COLLATE DATABASE_DEFAULT NULL,
        m2_txt      NVARCHAR(50) COLLATE DATABASE_DEFAULT NULL,
        ancho       SMALLINT      NULL,
        largo       SMALLINT      NULL,
        linea       TINYINT       NULL,
        inicio      DATETIME2(0)  NULL,     -- UTC
        fin         DATETIME2(0)  NULL,     -- UTC
        m2          DECIMAL(12, 2) NULL,
        rechazo     NVARCHAR(400) COLLATE DATABASE_DEFAULT NULL,
        aviso       NVARCHAR(400) COLLATE DATABASE_DEFAULT NULL,
        codigo_num  INT           NULL
    );

    INSERT INTO #f (fila, producto, formato_txt, linea_txt, inicio_txt, fin_txt, m2_txt)
    SELECT j.fila,
           NULLIF(LTRIM(RTRIM(REPLACE(j.producto, NCHAR(160), N' '))), N''),
           NULLIF(LTRIM(RTRIM(j.formato)), N''),
           NULLIF(LTRIM(RTRIM(j.linea)), N''),
           NULLIF(LTRIM(RTRIM(REPLACE(j.inicio, NCHAR(160), N' '))), N''),
           NULLIF(LTRIM(RTRIM(REPLACE(j.fin, NCHAR(160), N' '))), N''),
           NULLIF(LTRIM(RTRIM(j.m2)), N'')
    FROM OPENJSON(@filas) WITH (
        fila     INT           '$.fila',
        producto NVARCHAR(400) '$.producto',
        formato  NVARCHAR(100) '$.formato',
        linea    NVARCHAR(50)  '$.linea',
        inicio   NVARCHAR(50)  '$.inicio',
        fin      NVARCHAR(50)  '$.fin',
        m2       NVARCHAR(50)  '$.m2'
    ) j
    WHERE j.fila IS NOT NULL;

    DECLARE @n INT = (SELECT COUNT(*) FROM #f);
    IF @n = 0
        THROW 50400, N'No llegaron filas para cargar.', 1;
    IF @n > 500
        THROW 50400, N'Maximo 500 filas por carga.', 1;

    -- Conversion de cada dato
    UPDATE f
    SET ancho = CASE WHEN x.pos > 1 THEN TRY_CAST(LEFT(x.fmt, x.pos - 1) AS SMALLINT) END,
        largo = CASE WHEN x.pos > 1 THEN TRY_CAST(SUBSTRING(x.fmt, x.pos + 1, 20) AS SMALLINT) END,
        linea = TRY_CAST(f.linea_txt AS TINYINT),
        inicio = DATEADD(HOUR, 5, TRY_CONVERT(DATETIME2(0), f.inicio_txt, 103)),
        fin    = DATEADD(HOUR, 5, TRY_CONVERT(DATETIME2(0), f.fin_txt, 103)),
        m2 = TRY_CAST(CASE WHEN CHARINDEX(N',', y.num) > 0 THEN REPLACE(REPLACE(y.num, N'.', N''), N',', N'.')
                           ELSE REPLACE(y.num, N'.', N'') END AS DECIMAL(12, 2))
    FROM #f f
    CROSS APPLY (SELECT REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(UPPER(ISNULL(f.formato_txt, N'')), N' ', N''), NCHAR(215), N'X'), N'*', N'X'), N'CM', N''), N'M2', N'') AS fmt) x0
    CROSS APPLY (SELECT x0.fmt, CHARINDEX(N'X', x0.fmt) AS pos) x
    CROSS APPLY (SELECT REPLACE(REPLACE(ISNULL(f.m2_txt, N''), N' ', N''), NCHAR(160), N'') AS num) y;

    -- Rechazos
    UPDATE #f
    SET rechazo = NULLIF(CONCAT_WS(N'; ',
            CASE WHEN producto IS NULL THEN N'falta el producto'
                 WHEN LEN(producto) > 100 THEN N'producto de mas de 100 caracteres' END,
            CASE WHEN formato_txt IS NULL THEN N'falta el formato'
                 WHEN ancho IS NULL OR largo IS NULL OR ancho NOT BETWEEN 1 AND 999 OR largo NOT BETWEEN 1 AND 999
                     THEN N'formato "' + formato_txt + N'" no valido (use p. ej. 60x60)' END,
            CASE WHEN linea_txt IS NULL THEN N'falta la linea'
                 WHEN linea IS NULL OR linea NOT BETWEEN 1 AND 6 THEN N'linea "' + linea_txt + N'" no valida (1 a 6)' END,
            CASE WHEN inicio_txt IS NULL THEN N'falta el inicio programado'
                 WHEN inicio IS NULL THEN N'inicio "' + inicio_txt + N'" no valido (dd/mm/aaaa hh:mm)' END,
            CASE WHEN fin_txt IS NULL THEN N'falta el fin programado'
                 WHEN fin IS NULL THEN N'fin "' + fin_txt + N'" no valido (dd/mm/aaaa hh:mm)' END,
            CASE WHEN inicio IS NOT NULL AND fin IS NOT NULL AND fin <= inicio THEN N'el fin debe ser despues del inicio' END,
            CASE WHEN m2_txt IS NULL THEN N'faltan los m2 programados'
                 WHEN m2 IS NULL OR m2 <= 0 THEN N'm2 "' + m2_txt + N'" no validos (mayor que 0)' END
        ), N'');

    -- Avisos (solo filas no rechazadas)
    UPDATE f
    SET aviso = NULLIF(CONCAT_WS(N'; ',
            CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.ProduccionProductos p WHERE p.nombre = f.producto) THEN N'producto nuevo' END,
            CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.ProduccionFormatos x WHERE x.ancho_cm = f.ancho AND x.largo_cm = f.largo) THEN N'formato nuevo' END,
            CASE WHEN f.inicio < SYSUTCDATETIME() THEN N'el inicio ya paso' END,
            (SELECT N'choca con ' + STRING_AGG(l.codigo, ', ') FROM dbo.ProduccionLotes l
             WHERE l.linea = f.linea AND l.estado IN ('PROGRAMADO', 'EN_PROCESO', 'DETENIDO')
               AND l.inicio_prog < f.fin AND l.fin_prog > f.inicio),
            (SELECT N'choca con la fila ' + STRING_AGG(CAST(o.fila AS NVARCHAR(10)), N', ') FROM #f o
             WHERE o.fila <> f.fila AND o.rechazo IS NULL AND o.linea = f.linea
               AND o.inicio < f.fin AND o.fin > f.inicio)
        ), N'')
    FROM #f f
    WHERE f.rechazo IS NULL;

    DECLARE @validas INT = (SELECT COUNT(*) FROM #f WHERE rechazo IS NULL);
    DECLARE @cargadas INT = 0;

    IF @confirmar = 1
    BEGIN
        IF @validas = 0
            THROW 50400, N'No hay filas validas para cargar.', 1;

        BEGIN TRANSACTION;

        INSERT INTO dbo.ProduccionProductos (nombre)
        SELECT DISTINCT f.producto FROM #f f
        WHERE f.rechazo IS NULL AND NOT EXISTS (SELECT 1 FROM dbo.ProduccionProductos p WITH (UPDLOCK, HOLDLOCK) WHERE p.nombre = f.producto);

        INSERT INTO dbo.ProduccionFormatos (ancho_cm, largo_cm)
        SELECT DISTINCT f.ancho, f.largo FROM #f f
        WHERE f.rechazo IS NULL AND NOT EXISTS (SELECT 1 FROM dbo.ProduccionFormatos x WITH (UPDLOCK, HOLDLOCK)
                                                WHERE x.ancho_cm = f.ancho AND x.largo_cm = f.largo);

        DECLARE @base INT;
        SELECT @base = ultimo FROM dbo.ProduccionLoteConsecutivo WITH (UPDLOCK, HOLDLOCK) WHERE id = 1;
        UPDATE dbo.ProduccionLoteConsecutivo SET ultimo = @base + @validas WHERE id = 1;

        UPDATE f SET codigo_num = @base + r.n
        FROM #f f
        JOIN (SELECT fila, ROW_NUMBER() OVER (ORDER BY fila) AS n FROM #f WHERE rechazo IS NULL) r ON r.fila = f.fila;

        DECLARE @carga UNIQUEIDENTIFIER = NEWID();
        INSERT INTO dbo.ProduccionLotes (numero, producto_id, formato_id, linea, inicio_prog, fin_prog, m2_programados, estado, carga_id, creado_por)
        SELECT f.codigo_num, p.producto_id, x.formato_id, f.linea, f.inicio, f.fin, f.m2, 'PROGRAMADO', @carga, @actor_id
        FROM #f f
        JOIN dbo.ProduccionProductos p ON p.nombre = f.producto
        JOIN dbo.ProduccionFormatos x  ON x.ancho_cm = f.ancho AND x.largo_cm = f.largo
        WHERE f.rechazo IS NULL;
        SET @cargadas = @@ROWCOUNT;

        DECLARE @desde VARCHAR(13) = (SELECT codigo FROM dbo.ProduccionLotes WHERE numero = @base + 1);
        DECLARE @hasta VARCHAR(13) = (SELECT codigo FROM dbo.ProduccionLotes WHERE numero = @base + @validas);
        DECLARE @despues NVARCHAR(MAX) = (SELECT @carga AS carga_id, @cargadas AS lotes, @desde AS desde, @hasta AS hasta
                                          FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        DECLARE @motivo NVARCHAR(300) = CONCAT(@cargadas, N' lotes cargados (', @desde, N' a ', @hasta, N'); ',
                                               @n - @validas, N' filas rechazadas.');
        DECLARE @carga_txt NVARCHAR(100) = CAST(@carga AS NVARCHAR(100));
        EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'PROD_PROGRAMA_CARGAR', 'ProduccionLotes', @carga_txt,
                                      NULL, @despues, @motivo, @ip_origen;

        COMMIT TRANSACTION;
    END
    ELSE
    BEGIN
        -- Codigos que recibiran (sin reservarlos)
        DECLARE @ultimo INT = (SELECT ultimo FROM dbo.ProduccionLoteConsecutivo WHERE id = 1);
        UPDATE f SET codigo_num = @ultimo + r.n
        FROM #f f
        JOIN (SELECT fila, ROW_NUMBER() OVER (ORDER BY fila) AS n FROM #f WHERE rechazo IS NULL) r ON r.fila = f.fila;
    END

    DECLARE @cod_desde INT = (SELECT MIN(codigo_num) FROM #f), @cod_hasta INT = (SELECT MAX(codigo_num) FROM #f);
    SELECT @n AS filas, @validas AS validas,
           (SELECT COUNT(*) FROM #f WHERE rechazo IS NULL AND aviso IS NOT NULL) AS con_aviso,
           @n - @validas AS rechazadas,
           CASE WHEN @cod_desde IS NOT NULL THEN 'LT-' + RIGHT('0000' + CAST(@cod_desde AS VARCHAR(10)), 5) END AS codigo_desde,
           CASE WHEN @cod_hasta IS NOT NULL THEN 'LT-' + RIGHT('0000' + CAST(@cod_hasta AS VARCHAR(10)), 5) END AS codigo_hasta,
           @cargadas AS cargadas;

    SELECT f.fila, f.producto,
           CASE WHEN f.ancho IS NOT NULL AND f.largo IS NOT NULL THEN CONCAT(f.ancho, NCHAR(215), f.largo) ELSE f.formato_txt END AS formato,
           f.linea, f.linea_txt, f.inicio, f.fin, f.inicio_txt, f.fin_txt, f.m2, f.m2_txt,
           CASE WHEN f.rechazo IS NOT NULL THEN 'RECHAZADA' WHEN f.aviso IS NOT NULL THEN 'AVISO' ELSE 'VALIDA' END AS estado,
           COALESCE(f.rechazo, f.aviso) AS mensaje,
           CASE WHEN f.codigo_num IS NOT NULL THEN 'LT-' + RIGHT('0000' + CAST(f.codigo_num AS VARCHAR(10)), 5) END AS codigo
    FROM #f f
    ORDER BY f.fila;
END
GO
