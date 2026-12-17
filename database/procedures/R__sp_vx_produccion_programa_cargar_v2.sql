SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'Solo se aplica en VERTEX_V2.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- ============================================================
-- R__sp_vx_produccion_programa_cargar_v2.sql  (F07, esquema v2; version de R__sp_vx_produccion_programa_cargar.sql)
-- ESCRITA, SIN APLICAR. Carga del programa de produccion pegado desde Excel (@filas JSON). Misma logica, reglas de rechazo/aviso, maximo 500 filas, vista previa (@confirmar = 0) y
-- carga atomica (@confirmar = 1); codigo L{linea}-{aamm}-{nn}; mismos 2 resultados. Pestana PRODUCCION con nivel EDITAR (el ADMINISTRADOR siempre; V088) (50403). Audita PROD_PROGRAMA_CARGAR.
-- CAMBIOS DE FIRMA: @planta_id UNIQUEIDENTIFIER -> @planta_num TINYINT. Resultado 1: planta_id -> planta_num. Resultado 2: linea_id -> sistema_id (linea = Sistemas.numero; linea_codigo = codigo).
--   * Linea = v2.Sistemas de las secciones de la planta (por codigo o numero). Duracion: dbo.fn_vx_produccion_duracion_h_v2.
-- 13/12/2026: la carga ya no usa sys.sp_sequence_get_range (daba "UPDATE permission was denied" con app_demo_user: no hereda permisos por encadenamiento de propiedad y el DENY de esquema gana al GRANT de V082).
--   Ahora obtiene cada numero con NEXT VALUE FOR v2.ProduccionLoteConsecutivo, uno por lote valido en orden de fila (no se supone contiguidad). Firma y resultados sin cambio.
--   * Consecutivo: la tabla ProduccionLoteConsecutivo es ahora la SEQUENCE v2.ProduccionLoteConsecutivo. La vista previa lee el siguiente valor sin consumirlo; la carga reserva el rango
--     con sys.sp_sequence_get_range, serializada con sp_getapplock (antes lo hacia el UPDLOCK de la fila). DUDA DE DISENO: una SEQUENCE no revierte en ROLLBACK, asi que una carga que
--     falle despues de reservar deja un hueco en `numero` (antes no habia huecos). Los codigos por linea y mes se calculan de los lotes existentes: no tienen huecos.
--   * carga_id (guid) desaparecio de ProduccionLotes: la auditoria usa entidad ProgramasMensuales con el programa_id. origen_lote toma su DEFAULT ('PROGRAMA').
--   * Se conserva el nombre de la restriccion del umbral: DF_v2_ProduccionLotes_umbral. Producto/formato nuevos se crean solos como antes.
-- Requiere dbo.fn_vx_produccion_duracion_h_v2. REVERSA: DROP PROCEDURE dbo.sp_vx_produccion_programa_cargar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_produccion_programa_cargar_v2
    @actor_id  UNIQUEIDENTIFIER,
    @filas     NVARCHAR(MAX),
    @confirmar BIT = 0,
    @ip_origen VARCHAR(45) = NULL,
    @planta_num TINYINT = NULL,
    @mes DATE = NULL,
    @fecha_lanzamiento DATE = NULL,
    @turnos_dia TINYINT = NULL,
    @horas_turno TINYINT = NULL,
    @rendimiento_pct DECIMAL(5, 2) = NULL,
    @instante DATETIME2(3) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, NULL, 'PROD_PROGRAMA_CARGAR', 'ProduccionLotes', NULL, @ip_origen, @username OUTPUT, @contexto OUTPUT, @pestanas = 'PRODUCCION';

    IF @filas IS NULL OR ISJSON(@filas) = 0
        THROW 50400, N'No llegaron filas para cargar.', 1;
    IF @rendimiento_pct IS NOT NULL AND (@rendimiento_pct <= 0 OR @rendimiento_pct > 100)
        THROW 50400, N'El rendimiento esperado debe estar entre 0 y 100 %.', 1;
    IF @turnos_dia IS NOT NULL AND @turnos_dia NOT BETWEEN 1 AND 24
        THROW 50400, N'Los turnos por dia deben estar entre 1 y 24.', 1;
    IF @horas_turno IS NOT NULL AND @horas_turno NOT BETWEEN 1 AND 24
        THROW 50400, N'Las horas por turno deben estar entre 1 y 24.', 1;

    DECLARE @ahora DATETIME2(3) = ISNULL(@instante, SYSUTCDATETIME());

    -- Planta del programa: la indicada o la unica activa
    IF @planta_num IS NULL
    BEGIN
        IF (SELECT COUNT(*) FROM v2.Plantas WHERE activa = 1) = 1
            SELECT @planta_num = planta_num FROM v2.Plantas WHERE activa = 1;
        ELSE
            THROW 50400, N'Indica la planta del programa.', 1;
    END
    IF NOT EXISTS (SELECT 1 FROM v2.Plantas WHERE planta_num = @planta_num)
        THROW 50404, N'La planta no existe.', 1;

    -- COLLATE DATABASE_DEFAULT: tempdb tiene otra intercalacion
    CREATE TABLE #f (
        fila        INT           NOT NULL PRIMARY KEY,
        producto    NVARCHAR(400) COLLATE DATABASE_DEFAULT NULL,
        formato_txt NVARCHAR(100) COLLATE DATABASE_DEFAULT NULL,
        linea_txt   NVARCHAR(50) COLLATE DATABASE_DEFAULT NULL,
        inicio_txt  NVARCHAR(50) COLLATE DATABASE_DEFAULT NULL,
        fin_txt     NVARCHAR(50) COLLATE DATABASE_DEFAULT NULL,
        m2_txt      NVARCHAR(50) COLLATE DATABASE_DEFAULT NULL,
        nec_txt     NVARCHAR(50) COLLATE DATABASE_DEFAULT NULL,
        stock_txt   NVARCHAR(50) COLLATE DATABASE_DEFAULT NULL,
        umbral_txt  NVARCHAR(50) COLLATE DATABASE_DEFAULT NULL,
        ancho       SMALLINT      NULL,
        largo       SMALLINT      NULL,
        linea       TINYINT       NULL,        -- Sistemas.numero
        sistema_id  SMALLINT      NULL,
        linea_cod   VARCHAR(30) COLLATE DATABASE_DEFAULT NULL,
        formato_id  INT           NULL,
        inicio      DATETIME2(0)  NULL,     -- UTC
        fin         DATETIME2(0)  NULL,     -- UTC
        m2          DECIMAL(12, 2) NULL,
        m2_nec      DECIMAL(12, 2) NULL,
        m2_stock    DECIMAL(12, 2) NULL,
        umbral      DECIMAL(5, 2) NULL,
        m2_esp      DECIMAL(14, 2) NULL,
        dur_h       DECIMAL(8, 2) NULL,
        fin_tent    DATETIME2(0)  NULL,
        rechazo     NVARCHAR(400) COLLATE DATABASE_DEFAULT NULL,
        aviso       NVARCHAR(400) COLLATE DATABASE_DEFAULT NULL,
        codigo_num  INT           NULL,
        codigo      VARCHAR(20) COLLATE DATABASE_DEFAULT NULL,
        prefijo     VARCHAR(20) COLLATE DATABASE_DEFAULT NULL
    );

    INSERT INTO #f (fila, producto, formato_txt, linea_txt, inicio_txt, fin_txt, m2_txt, nec_txt, stock_txt, umbral_txt)
    SELECT j.fila,
           NULLIF(LTRIM(RTRIM(REPLACE(j.producto, NCHAR(160), N' '))), N''),
           NULLIF(LTRIM(RTRIM(j.formato)), N''),
           NULLIF(LTRIM(RTRIM(j.linea)), N''),
           NULLIF(LTRIM(RTRIM(REPLACE(j.inicio, NCHAR(160), N' '))), N''),
           NULLIF(LTRIM(RTRIM(REPLACE(j.fin, NCHAR(160), N' '))), N''),
           NULLIF(LTRIM(RTRIM(j.m2)), N''),
           NULLIF(LTRIM(RTRIM(j.m2_necesidad)), N''),
           NULLIF(LTRIM(RTRIM(j.m2_stock)), N''),
           NULLIF(LTRIM(RTRIM(j.umbral_pct)), N'')
    FROM OPENJSON(@filas) WITH (
        fila     INT           '$.fila',
        producto NVARCHAR(400) '$.producto',
        formato  NVARCHAR(100) '$.formato',
        linea    NVARCHAR(50)  '$.linea',
        inicio   NVARCHAR(50)  '$.inicio',
        fin      NVARCHAR(50)  '$.fin',
        m2       NVARCHAR(50)  '$.m2',
        m2_necesidad NVARCHAR(50) '$.m2_necesidad',
        m2_stock NVARCHAR(50)  '$.m2_stock',
        umbral_pct NVARCHAR(50) '$.umbral_pct'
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
        inicio = DATEADD(HOUR, 5, TRY_CONVERT(DATETIME2(0), f.inicio_txt, 103)),
        fin    = DATEADD(HOUR, 5, TRY_CONVERT(DATETIME2(0), f.fin_txt, 103)),
        m2 = TRY_CAST(CASE WHEN CHARINDEX(N',', y.num) > 0 THEN REPLACE(REPLACE(y.num, N'.', N''), N',', N'.')
                           ELSE REPLACE(y.num, N'.', N'') END AS DECIMAL(12, 2)),
        m2_nec = TRY_CAST(CASE WHEN CHARINDEX(N',', n.num) > 0 THEN REPLACE(REPLACE(n.num, N'.', N''), N',', N'.')
                               ELSE REPLACE(n.num, N'.', N'') END AS DECIMAL(12, 2)),
        m2_stock = TRY_CAST(CASE WHEN CHARINDEX(N',', s.num) > 0 THEN REPLACE(REPLACE(s.num, N'.', N''), N',', N'.')
                                 ELSE REPLACE(s.num, N'.', N'') END AS DECIMAL(12, 2)),
        umbral = TRY_CAST(REPLACE(REPLACE(ISNULL(f.umbral_txt, N''), N'%', N''), N',', N'.') AS DECIMAL(5, 2))
    FROM #f f
    CROSS APPLY (SELECT REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(UPPER(ISNULL(f.formato_txt, N'')), N' ', N''), NCHAR(215), N'X'), N'*', N'X'), N'CM', N''), N'M2', N'') AS fmt) x0
    CROSS APPLY (SELECT x0.fmt, CHARINDEX(N'X', x0.fmt) AS pos) x
    CROSS APPLY (SELECT REPLACE(REPLACE(ISNULL(f.m2_txt, N''), N' ', N''), NCHAR(160), N'') AS num) y
    CROSS APPLY (SELECT REPLACE(REPLACE(ISNULL(f.nec_txt, N''), N' ', N''), NCHAR(160), N'') AS num) n
    CROSS APPLY (SELECT REPLACE(REPLACE(ISNULL(f.stock_txt, N''), N' ', N''), NCHAR(160), N'') AS num) s;

    -- Linea: por codigo (L3) o por numero (3) entre los sistemas de las secciones de la planta
    UPDATE f
    SET sistema_id = s.sistema_id, linea = s.numero, linea_cod = s.codigo
    FROM #f f
    JOIN v2.Secciones sc ON sc.planta_num = @planta_num
    JOIN v2.Sistemas s   ON s.seccion_id = sc.seccion_id
                        AND (UPPER(s.codigo) = UPPER(f.linea_txt) OR CAST(s.numero AS NVARCHAR(10)) = f.linea_txt);

    -- Rechazos
    UPDATE #f
    SET rechazo = NULLIF(CONCAT_WS(N'; ',
            CASE WHEN producto IS NULL THEN N'falta el producto'
                 WHEN LEN(producto) > 100 THEN N'producto de mas de 100 caracteres'
                 WHEN EXISTS (SELECT 1 FROM v2.ProduccionProductos pp WHERE pp.nombre = producto AND pp.activo = 0)
                     THEN N'Producto desactivado: activalo en Tablas.' END,
            CASE WHEN formato_txt IS NULL THEN N'falta el formato'
                 WHEN ancho IS NULL OR largo IS NULL OR ancho NOT BETWEEN 1 AND 999 OR largo NOT BETWEEN 1 AND 999
                     THEN N'formato "' + formato_txt + N'" no valido (use p. ej. 60x60)' END,
            CASE WHEN linea_txt IS NULL THEN N'falta la linea'
                 WHEN sistema_id IS NULL THEN N'linea "' + linea_txt + N'" no existe en la planta' END,
            CASE WHEN inicio_txt IS NULL THEN N'falta el inicio programado'
                 WHEN inicio IS NULL THEN N'inicio "' + inicio_txt + N'" no valido (dd/mm/aaaa hh:mm)' END,
            CASE WHEN fin_txt IS NULL THEN N'falta el fin programado'
                 WHEN fin IS NULL THEN N'fin "' + fin_txt + N'" no valido (dd/mm/aaaa hh:mm)' END,
            CASE WHEN inicio IS NOT NULL AND fin IS NOT NULL AND fin <= inicio THEN N'el fin debe ser despues del inicio' END,
            CASE WHEN m2_txt IS NULL THEN N'faltan los m2 programados'
                 WHEN m2 IS NULL OR m2 <= 0 THEN N'm2 "' + m2_txt + N'" no validos (mayor que 0)' END,
            CASE WHEN nec_txt IS NOT NULL AND (m2_nec IS NULL OR m2_nec < 0) THEN N'm2 de necesidad no validos' END,
            CASE WHEN stock_txt IS NOT NULL AND (m2_stock IS NULL OR m2_stock < 0) THEN N'm2 de stock no validos' END,
            CASE WHEN umbral_txt IS NOT NULL AND (umbral IS NULL OR umbral < 0 OR umbral > 100) THEN N'umbral no valido (0 a 100 %)' END
        ), N'');

    -- Mes del programa: el indicado o el mes de Colombia del primer inicio
    IF @mes IS NULL
    BEGIN
        DECLARE @primero DATETIME2(0) = (SELECT MIN(inicio) FROM #f WHERE rechazo IS NULL);
        IF @primero IS NOT NULL
            SET @mes = DATEFROMPARTS(YEAR(DATEADD(HOUR, -5, @primero)), MONTH(DATEADD(HOUR, -5, @primero)), 1);
    END
    ELSE
        SET @mes = DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1);

    -- Formato existente, valores por defecto y duracion
    UPDATE f
    SET formato_id = x.formato_id,
        m2_nec = CASE WHEN f.nec_txt IS NULL THEN f.m2 ELSE f.m2_nec END,
        m2_stock = CASE WHEN f.stock_txt IS NULL THEN CAST(0 AS DECIMAL(12, 2)) ELSE f.m2_stock END
    FROM #f f
    LEFT JOIN v2.ProduccionFormatos x ON x.ancho_cm = f.ancho AND x.largo_cm = f.largo
    WHERE f.rechazo IS NULL;

    -- umbral por defecto del lote = el DEFAULT de la columna, para no repetir el numero aqui
    DECLARE @umbral_def DECIMAL(5, 2);
    SELECT @umbral_def = TRY_CAST(REPLACE(REPLACE(dc.definition, N'(', N''), N')', N'') AS DECIMAL(5, 2))
    FROM sys.default_constraints dc WHERE dc.name = 'DF_v2_ProduccionLotes_umbral';
    UPDATE #f SET umbral = ISNULL(umbral, @umbral_def) WHERE rechazo IS NULL;
    UPDATE f
    SET m2_esp = CAST((f.m2_nec + f.m2_stock) * (1 + f.umbral / 100.0) AS DECIMAL(14, 2)),
        dur_h  = dbo.fn_vx_produccion_duracion_h_v2(f.sistema_id, f.formato_id, CAST((f.m2_nec + f.m2_stock) * (1 + f.umbral / 100.0) AS DECIMAL(14, 2)),
                                                    f.inicio, f.fin, @rendimiento_pct)
    FROM #f f
    WHERE f.rechazo IS NULL;
    UPDATE #f SET fin_tent = DATEADD(MINUTE, CAST(ROUND(dur_h * 60, 0) AS INT), inicio) WHERE rechazo IS NULL AND dur_h IS NOT NULL;

    -- Avisos (solo filas no rechazadas)
    UPDATE f
    SET aviso = NULLIF(CONCAT_WS(N'; ',
            CASE WHEN NOT EXISTS (SELECT 1 FROM v2.ProduccionProductos p WHERE p.nombre = f.producto) THEN N'producto nuevo' END,
            CASE WHEN f.formato_id IS NULL THEN N'formato nuevo' END,
            CASE WHEN f.inicio < @ahora THEN N'el inicio ya paso' END,
            (SELECT N'choca con ' + STRING_AGG(l.codigo, ', ') FROM v2.ProduccionLotes l
             WHERE l.sistema_id = f.sistema_id AND l.estado IN ('PROGRAMADO', 'EN_PROCESO', 'DETENIDO')
               AND l.inicio_prog < f.fin AND l.fin_prog > f.inicio),
            (SELECT N'choca con la fila ' + STRING_AGG(CAST(o.fila AS NVARCHAR(10)), N', ') FROM #f o
             WHERE o.fila <> f.fila AND o.rechazo IS NULL AND o.sistema_id = f.sistema_id
               AND o.inicio < f.fin AND o.fin > f.inicio)
        ), N'')
    FROM #f f
    WHERE f.rechazo IS NULL;

    DECLARE @validas INT = (SELECT COUNT(*) FROM #f WHERE rechazo IS NULL);
    UPDATE #f SET prefijo = 'L' + CAST(linea AS VARCHAR(3)) + '-' + RIGHT(CAST(YEAR(@mes) AS VARCHAR(4)), 2) + RIGHT('0' + CAST(MONTH(@mes) AS VARCHAR(2)), 2) + '-'
    WHERE rechazo IS NULL AND @mes IS NOT NULL;
    DECLARE @cargadas INT = 0, @programa_id INT = NULL;
    DECLARE @mes_confirmado BIT = CASE WHEN @mes IS NOT NULL AND EXISTS (SELECT 1 FROM v2.ProgramasMensuales
                                         WHERE planta_num = @planta_num AND mes = @mes AND estado = 'CONFIRMADO') THEN 1 ELSE 0 END;
    DECLARE @aamm VARCHAR(4) = CASE WHEN @mes IS NULL THEN NULL
                                    ELSE RIGHT(CAST(YEAR(@mes) AS VARCHAR(4)), 2) + RIGHT('0' + CAST(MONTH(@mes) AS VARCHAR(2)), 2) END;

    IF @confirmar = 1
    BEGIN
        IF @validas = 0
            THROW 50400, N'No hay filas validas para cargar.', 1;

        BEGIN TRANSACTION;

        -- Serializa las cargas (antes: UPDLOCK sobre el consecutivo): con el, la existencia del programa no cambia bajo nuestros pies
        DECLARE @lk INT;
        EXEC @lk = sp_getapplock @Resource = 'vx_produccion_consecutivo', @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 15000;
        IF @lk < 0
            THROW 50409, N'Hay otra carga de lotes en curso: intenta de nuevo en un momento.', 1;

        IF EXISTS (SELECT 1 FROM v2.ProgramasMensuales WHERE planta_num = @planta_num AND mes = @mes AND estado = 'CONFIRMADO')
            THROW 50409, N'Ese mes ya tiene programa confirmado: no admite otra carga. Edita el programa con la edicion reautenticada.', 1;

        INSERT INTO v2.ProduccionProductos (nombre)
        SELECT DISTINCT f.producto FROM #f f
        WHERE f.rechazo IS NULL AND NOT EXISTS (SELECT 1 FROM v2.ProduccionProductos p WITH (UPDLOCK, HOLDLOCK) WHERE p.nombre = f.producto);

        INSERT INTO v2.ProduccionFormatos (ancho_cm, largo_cm)
        SELECT DISTINCT f.ancho, f.largo FROM #f f
        WHERE f.rechazo IS NULL AND NOT EXISTS (SELECT 1 FROM v2.ProduccionFormatos x WITH (UPDLOCK, HOLDLOCK)
                                                WHERE x.ancho_cm = f.ancho AND x.largo_cm = f.largo);
        UPDATE f SET formato_id = x.formato_id
        FROM #f f JOIN v2.ProduccionFormatos x ON x.ancho_cm = f.ancho AND x.largo_cm = f.largo
        WHERE f.rechazo IS NULL AND f.formato_id IS NULL;

        -- Numeros de la SEQUENCE: uno por lote valido, en orden de fila, con NEXT VALUE FOR (sp_sequence_get_range rompe el encadenamiento de propiedad con app_demo_user). No se supone contiguidad.
        DECLARE @fila_seq INT = (SELECT MIN(fila) FROM #f WHERE rechazo IS NULL), @num_seq INT;
        WHILE @fila_seq IS NOT NULL
        BEGIN
            SELECT @num_seq = NEXT VALUE FOR v2.ProduccionLoteConsecutivo;
            UPDATE #f SET codigo_num = @num_seq WHERE fila = @fila_seq;
            SET @fila_seq = (SELECT MIN(fila) FROM #f WHERE rechazo IS NULL AND fila > @fila_seq);
        END;

        -- Codigo L{linea}-{aamm}-{nn}: consecutivo por linea y mes, a continuacion de los que ya existan
        UPDATE f
        SET codigo = f.prefijo +
                     CASE WHEN r.n + ISNULL(b.ult, 0) < 10 THEN '0' ELSE '' END + CAST(r.n + ISNULL(b.ult, 0) AS VARCHAR(6))
        FROM #f f
        JOIN (SELECT fila, ROW_NUMBER() OVER (PARTITION BY sistema_id ORDER BY inicio, fila) AS n FROM #f WHERE rechazo IS NULL) r ON r.fila = f.fila
        OUTER APPLY (SELECT MAX(z.n) AS ult
                     FROM (SELECT TRY_CAST(SUBSTRING(l.codigo, LEN(f.prefijo) + 1, 10) AS INT) AS n
                           FROM v2.ProduccionLotes l
                           WHERE l.sistema_id = f.sistema_id AND l.codigo LIKE f.prefijo + '%') z) b;

        DECLARE @huella VARBINARY(32) = HASHBYTES('SHA2_256', @filas);

        -- El programa nace BORRADOR y pasa a CONFIRMADO cuando sus lotes estan completos
        INSERT INTO v2.ProgramasMensuales (planta_num, mes, estado, filas, m2_total, cargado_por, cargado_en,
                                           fecha_lanzamiento, turnos_dia, horas_turno, rendimiento_pct)
        SELECT @planta_num, @mes, 'BORRADOR', @validas, SUM(f.m2), @actor_id, @ahora,
               @fecha_lanzamiento, @turnos_dia, @horas_turno, @rendimiento_pct
        FROM #f f WHERE f.rechazo IS NULL;
        SET @programa_id = SCOPE_IDENTITY();

        INSERT INTO v2.ProduccionLotes (numero, codigo, producto_id, formato_id, sistema_id, inicio_prog, fin_prog, m2_programados,
                                        estado, creado_por, creado_en, programa_id, m2_necesidad, m2_stock, umbral_pct,
                                        duracion_estimada_h, fin_tentativo)
        SELECT f.codigo_num, f.codigo, p.producto_id, f.formato_id, f.sistema_id, f.inicio, f.fin, f.m2,
               'PROGRAMADO', @actor_id, @ahora, @programa_id, f.m2_nec, f.m2_stock, f.umbral,
               f.dur_h, f.fin_tent
        FROM #f f
        JOIN v2.ProduccionProductos p ON p.nombre = f.producto
        WHERE f.rechazo IS NULL;
        SET @cargadas = @@ROWCOUNT;

        UPDATE v2.ProgramasMensuales
        SET estado = 'CONFIRMADO', archivo_hash = @huella, confirmado_por = @actor_id, confirmado_en = @ahora
        WHERE programa_id = @programa_id;

        DECLARE @desde VARCHAR(20) = (SELECT TOP (1) codigo FROM #f WHERE rechazo IS NULL ORDER BY fila);
        DECLARE @hasta VARCHAR(20) = (SELECT TOP (1) codigo FROM #f WHERE rechazo IS NULL ORDER BY fila DESC);
        DECLARE @despues NVARCHAR(MAX) = (SELECT @programa_id AS programa_id, @mes AS mes, @cargadas AS lotes, @desde AS desde, @hasta AS hasta
                                          FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        DECLARE @motivo NVARCHAR(300) = CONCAT(@cargadas, N' lotes cargados (', @desde, N' a ', @hasta, N'); ',
                                               @n - @validas, N' filas rechazadas.');
        DECLARE @prog_txt NVARCHAR(100) = CAST(@programa_id AS NVARCHAR(100));
        EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'PROD_PROGRAMA_CARGAR', 'ProgramasMensuales', @prog_txt, NULL, @despues, @motivo, @ip_origen;

        COMMIT TRANSACTION;
    END
    ELSE
    BEGIN
        -- Codigos que recibiran (sin reservarlos): ultimo numero entregado = siguiente - 1
        DECLARE @ultimo INT = (SELECT CAST(CASE WHEN sq.last_used_value IS NULL THEN CAST(sq.start_value AS BIGINT)
                                                 ELSE CAST(sq.current_value AS BIGINT) + CAST(sq.increment AS BIGINT) END AS INT) - 1
                               FROM sys.sequences sq WHERE sq.name = N'ProduccionLoteConsecutivo' AND sq.schema_id = SCHEMA_ID(N'v2'));
        UPDATE f SET codigo_num = @ultimo + r.n
        FROM #f f
        JOIN (SELECT fila, ROW_NUMBER() OVER (ORDER BY fila) AS n FROM #f WHERE rechazo IS NULL) r ON r.fila = f.fila;

        UPDATE f
        SET codigo = f.prefijo +
                     CASE WHEN r.n + ISNULL(b.ult, 0) < 10 THEN '0' ELSE '' END + CAST(r.n + ISNULL(b.ult, 0) AS VARCHAR(6))
        FROM #f f
        JOIN (SELECT fila, ROW_NUMBER() OVER (PARTITION BY sistema_id ORDER BY inicio, fila) AS n FROM #f WHERE rechazo IS NULL) r ON r.fila = f.fila
        OUTER APPLY (SELECT MAX(z.n) AS ult
                     FROM (SELECT TRY_CAST(SUBSTRING(l.codigo, LEN(f.prefijo) + 1, 10) AS INT) AS n
                           FROM v2.ProduccionLotes l
                           WHERE l.sistema_id = f.sistema_id AND l.codigo LIKE f.prefijo + '%') z) b
        WHERE @aamm IS NOT NULL;
    END

    SELECT @n AS filas, @validas AS validas,
           (SELECT COUNT(*) FROM #f WHERE rechazo IS NULL AND aviso IS NOT NULL) AS con_aviso,
           @n - @validas AS rechazadas,
           (SELECT TOP (1) codigo FROM #f WHERE rechazo IS NULL ORDER BY fila) AS codigo_desde,
           (SELECT TOP (1) codigo FROM #f WHERE rechazo IS NULL ORDER BY fila DESC) AS codigo_hasta,
           @cargadas AS cargadas,
           @programa_id AS programa_id, @planta_num AS planta_num, @mes AS mes, @mes_confirmado AS mes_confirmado;

    SELECT f.fila, f.producto,
           CASE WHEN f.ancho IS NOT NULL AND f.largo IS NOT NULL THEN CONCAT(f.ancho, NCHAR(215), f.largo) ELSE f.formato_txt END AS formato,
           f.linea, f.linea_txt, f.inicio, f.fin, f.inicio_txt, f.fin_txt, f.m2, f.m2_txt,
           CASE WHEN f.rechazo IS NOT NULL THEN 'RECHAZADA' WHEN f.aviso IS NOT NULL THEN 'AVISO' ELSE 'VALIDA' END AS estado,
           COALESCE(f.rechazo, f.aviso) AS mensaje,
           f.codigo AS codigo,
           f.sistema_id, f.linea_cod AS linea_codigo, f.m2_nec AS m2_necesidad, f.m2_stock, f.umbral AS umbral_pct, f.m2_esp AS m2_esperados,
           f.dur_h AS duracion_estimada_h, f.fin_tent AS fin_tentativo
    FROM #f f
    ORDER BY f.fila;
END
GO

SET NOEXEC OFF;
GO
