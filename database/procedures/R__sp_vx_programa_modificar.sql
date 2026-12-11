SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_programa_modificar.sql  (F07 / S2, V026, C3-2)
-- Edicion reautenticada de un programa mensual CONFIRMADO. La clave la pide el backend (reauthenticate) antes de llamar;
-- aqui se exige el motivo y se deja la bitacora (ProgramaMensualHistorial, sin UPDATE ni DELETE).
--   @programa_id  programa CONFIRMADO (50404 si no existe; 50409 si no esta confirmado)
--   @cambios      JSON con un objeto por lote; cada uno trae lote_id o codigo (L1-2607-03) y los campos que cambian:
--                 [{"codigo":"L1-2607-03","producto":"Diamante","formato":"60x60","linea":"L2",
--                   "inicio":"2026-07-02T11:00:00","fin":"2026-07-03T23:00:00",
--                   "m2_programados":3200.5,"m2_necesidad":3000,"m2_stock":200,"umbral_pct":10}]
--                 inicio y fin en UTC (ISO 8601); decimales con punto. El codigo del lote no cambia aunque cambie la linea.
--   @motivo       obligatorio (10 a 300 caracteres)
--   @fecha_lanzamiento, @turnos_dia, @horas_turno, @rendimiento_pct  variables del programa (NULL = no cambian)
-- Reglas: solo lotes del programa; solo PROGRAMADO, EN_PROCESO o DETENIDO y sin cierre (50409); un lote EN_PROCESO no
-- cambia de linea (50409); fin > inicio (50400). Fija SESSION_CONTEXT 'vx_programa_modificar' = 1 solo durante la
-- edicion (la unica puerta que deja pasar TR_ProdLotes_plan_inmutable) y lo apaga siempre, con o sin error.
-- Un lote PROGRAMADO puede cambiar de mes (aplazarlo, desmontarlo y retomarlo dias despues): conserva su programa y su codigo; si tenia
-- fechas vigentes (inicio_vigente / fin_vigente) se limpian y queda constancia en ProduccionLoteFechas.
-- Recalcula duracion_estimada_h y fin_tentativo (fn_vx_produccion_duracion_h) y m2_total del programa.
-- [11/12/2026] @agregar (JSON, opcional): AGREGA lotes nuevos al programa CONFIRMADO (mes no archivado), sin tocar los existentes. Un objeto por lote:
--                 [{"producto":"Solera","formato":"30x60","linea":"5","inicio":"2026-07-01T13:00:00","fin":"2026-07-27T13:00:00",
--                   "m2_programados":221000,"m2_necesidad":221000,"m2_stock":0,"umbral_pct":10}]   (inicio/fin UTC ISO; los 3 ultimos opcionales)
--               Mismas reglas que la carga: producto/formato nuevos se crean (producto desactivado = 50409), linea de la planta (50404), m2 > 0, fin > inicio,
--               necesidad por defecto = m2, stock 0, umbral = default de la columna, numero del consecutivo, codigo L{linea}-{aamm}-{nn}, estado PROGRAMADO,
--               duracion y fin tentativo. Ademas (mas estricto que la carga): el inicio debe caer en el mes del programa (el fin puede ser posterior) y el lote
--               no puede solaparse con otro lote vivo de la misma linea ni con otro agregado (50409). No crea precios. Una fila de historial por lote agregado.
-- Solo ADMINISTRADOR o DIRECTOR_PRODUCCION (50403). Una fila de historial por lote cambiado (y una del programa si
-- cambian sus variables). Audita PROD_PROGRAMA_MODIFICAR.
-- Devuelve: lote_id, codigo, cambiados (los campos), hist_id.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_programa_modificar
    @actor_id          UNIQUEIDENTIFIER,
    @programa_id       INT,
    @motivo            NVARCHAR(300),
    @cambios           NVARCHAR(MAX) = NULL,
    @ip_origen         VARCHAR(45) = NULL,
    @fecha_lanzamiento DATE = NULL,
    @turnos_dia        TINYINT = NULL,
    @horas_turno       TINYINT = NULL,
    @rendimiento_pct   DECIMAL(5, 2) = NULL,
    @instante          DATETIME2(3) = NULL,
    @agregar           NVARCHAR(MAX) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @motivo = LTRIM(RTRIM(@motivo));
    DECLARE @id_texto NVARCHAR(100) = CAST(@programa_id AS NVARCHAR(100)), @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_produccion_verificar @actor_id, 'PROD_PROGRAMA_MODIFICAR', 'ProgramasMensuales', @id_texto, @ip_origen,
                                              @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL OR LEN(@motivo) < 10
        THROW 50400, N'El motivo es obligatorio (minimo 10 caracteres).', 1;
    IF @cambios IS NOT NULL AND ISJSON(@cambios) = 0
        THROW 50400, N'Los cambios no tienen el formato esperado.', 1;
    IF @agregar IS NOT NULL AND ISJSON(@agregar) = 0
        THROW 50400, N'Los lotes a agregar no tienen el formato esperado.', 1;
    IF @rendimiento_pct IS NOT NULL AND (@rendimiento_pct <= 0 OR @rendimiento_pct > 100)
        THROW 50400, N'El rendimiento esperado debe estar entre 0 y 100 %.', 1;
    DECLARE @hay_prog BIT = CASE WHEN @fecha_lanzamiento IS NOT NULL OR @turnos_dia IS NOT NULL OR @horas_turno IS NOT NULL
                                      OR @rendimiento_pct IS NOT NULL THEN 1 ELSE 0 END;
    IF (@cambios IS NULL OR NOT EXISTS (SELECT 1 FROM OPENJSON(@cambios))) AND (@agregar IS NULL OR NOT EXISTS (SELECT 1 FROM OPENJSON(@agregar))) AND @hay_prog = 0
        THROW 50400, N'No llego ningun cambio.', 1;

    DECLARE @ahora DATETIME2(3) = ISNULL(@instante, SYSUTCDATETIME());
    DECLARE @estado VARCHAR(10), @planta_id UNIQUEIDENTIFIER, @rend_actual DECIMAL(5, 2);

    CREATE TABLE #c (
        n INT IDENTITY(1, 1) PRIMARY KEY,
        lote_id INT NULL,
        codigo VARCHAR(20) COLLATE DATABASE_DEFAULT NULL,
        producto NVARCHAR(100) COLLATE DATABASE_DEFAULT NULL,
        formato NVARCHAR(30) COLLATE DATABASE_DEFAULT NULL,
        linea NVARCHAR(30) COLLATE DATABASE_DEFAULT NULL,
        inicio DATETIME2(0) NULL, fin DATETIME2(0) NULL,
        m2_prog DECIMAL(12, 2) NULL, m2_nec DECIMAL(12, 2) NULL, m2_stock DECIMAL(12, 2) NULL, umbral DECIMAL(5, 2) NULL,
        campos NVARCHAR(300) COLLATE DATABASE_DEFAULT NULL,
        hist_id BIGINT NULL
    );
    IF @cambios IS NOT NULL
        INSERT INTO #c (lote_id, codigo, producto, formato, linea, inicio, fin, m2_prog, m2_nec, m2_stock, umbral)
        SELECT j.lote_id, j.codigo, NULLIF(LTRIM(RTRIM(j.producto)), N''), NULLIF(LTRIM(RTRIM(j.formato)), N''), NULLIF(LTRIM(RTRIM(j.linea)), N''),
               TRY_CAST(j.inicio AS DATETIME2(0)), TRY_CAST(j.fin AS DATETIME2(0)),
               TRY_CAST(j.m2_programados AS DECIMAL(12, 2)), TRY_CAST(j.m2_necesidad AS DECIMAL(12, 2)),
               TRY_CAST(j.m2_stock AS DECIMAL(12, 2)), TRY_CAST(j.umbral_pct AS DECIMAL(5, 2))
        FROM OPENJSON(@cambios) WITH (
            lote_id INT '$.lote_id', codigo VARCHAR(20) '$.codigo', producto NVARCHAR(100) '$.producto', formato NVARCHAR(30) '$.formato',
            linea NVARCHAR(30) '$.linea', inicio NVARCHAR(40) '$.inicio', fin NVARCHAR(40) '$.fin',
            m2_programados NVARCHAR(30) '$.m2_programados', m2_necesidad NVARCHAR(30) '$.m2_necesidad',
            m2_stock NVARCHAR(30) '$.m2_stock', umbral_pct NVARCHAR(30) '$.umbral_pct') j;

    BEGIN TRANSACTION;

    SELECT @estado = estado, @planta_id = planta_id, @rend_actual = rendimiento_pct
    FROM dbo.ProgramasMensuales WITH (UPDLOCK, HOLDLOCK) WHERE programa_id = @programa_id;
    IF @estado IS NULL
        THROW 50404, N'El programa no existe.', 1;
    IF @estado <> 'CONFIRMADO'
        THROW 50409, N'Solo se edita un programa confirmado.', 1;

    -- Resolver el lote de cada cambio (por id o por codigo) y validar
    UPDATE c SET lote_id = l.lote_id
    FROM #c c JOIN dbo.ProduccionLotes l ON l.programa_id = @programa_id AND (l.lote_id = c.lote_id OR (c.lote_id IS NULL AND l.codigo = c.codigo));
    IF EXISTS (SELECT 1 FROM #c c WHERE NOT EXISTS (SELECT 1 FROM dbo.ProduccionLotes l WHERE l.programa_id = @programa_id AND l.lote_id = c.lote_id))
        THROW 50404, N'Un lote de los cambios no pertenece a este programa.', 1;
    IF EXISTS (SELECT lote_id FROM #c GROUP BY lote_id HAVING COUNT(*) > 1)
        THROW 50400, N'Un lote aparece mas de una vez en los cambios.', 1;
    IF EXISTS (SELECT 1 FROM #c c JOIN dbo.ProduccionLotes l ON l.lote_id = c.lote_id
               WHERE l.estado IN ('TERMINADO', 'CANCELADO') OR EXISTS (SELECT 1 FROM dbo.ProduccionLoteCierre k WHERE k.lote_id = l.lote_id))
        THROW 50409, N'Un lote ya esta terminado, cancelado o cerrado: no se edita.', 1;
    IF EXISTS (SELECT 1 FROM #c WHERE m2_prog <= 0 OR m2_nec < 0 OR m2_stock < 0 OR umbral < 0 OR umbral > 100)
        THROW 50400, N'Hay m2 o umbrales no validos en los cambios.', 1;

    DECLARE @cuenta INT = 0;
    BEGIN TRY
        EXEC sp_set_session_context @key = N'vx_programa_modificar', @value = 1;

        DECLARE @n INT, @lote_id INT, @codigo VARCHAR(20), @estado_lote VARCHAR(12), @antes NVARCHAR(MAX), @despues NVARCHAR(MAX), @campos NVARCHAR(300);
        DECLARE @producto NVARCHAR(100), @formato NVARCHAR(30), @linea NVARCHAR(30), @producto_id INT, @formato_id INT;
        DECLARE @linea_id UNIQUEIDENTIFIER, @linea_num TINYINT, @ini DATETIME2(0), @fi DATETIME2(0);
        DECLARE @fmt NVARCHAR(30), @pos INT, @ancho SMALLINT, @largo SMALLINT;

        DECLARE cur CURSOR LOCAL FAST_FORWARD FOR SELECT n FROM #c ORDER BY n;
        OPEN cur; FETCH NEXT FROM cur INTO @n;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            SELECT @lote_id = c.lote_id, @producto = c.producto, @formato = c.formato, @linea = c.linea FROM #c c WHERE c.n = @n;
            SELECT @codigo = l.codigo, @estado_lote = l.estado FROM dbo.ProduccionLotes l WHERE l.lote_id = @lote_id;
            SET @antes = (SELECT l.codigo, p.nombre AS producto, f.codigo AS formato, ln.codigo AS linea, l.inicio_prog, l.fin_prog, l.m2_programados,
                                 l.m2_necesidad, l.m2_stock, l.umbral_pct, l.duracion_estimada_h, l.fin_tentativo
                          FROM dbo.ProduccionLotes l
                          JOIN dbo.ProduccionProductos p ON p.producto_id = l.producto_id
                          JOIN dbo.ProduccionFormatos f ON f.formato_id = l.formato_id
                          LEFT JOIN dbo.Lineas ln ON ln.linea_id = l.linea_id
                          WHERE l.lote_id = @lote_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);

            SELECT @producto_id = NULL, @formato_id = NULL, @linea_id = NULL, @linea_num = NULL;
            IF @producto IS NOT NULL
            BEGIN
                SELECT @producto_id = producto_id FROM dbo.ProduccionProductos WHERE nombre = @producto;
                IF @producto_id IS NOT NULL AND EXISTS (SELECT 1 FROM dbo.ProduccionProductos WHERE producto_id = @producto_id AND activo = 0)
                    THROW 50409, N'Producto desactivado: activalo en Tablas.', 1;
                IF @producto_id IS NULL
                BEGIN
                    INSERT INTO dbo.ProduccionProductos (nombre) VALUES (@producto);
                    SET @producto_id = SCOPE_IDENTITY();
                END
            END
            IF @formato IS NOT NULL
            BEGIN
                SET @fmt = REPLACE(REPLACE(REPLACE(REPLACE(UPPER(@formato), N' ', N''), NCHAR(215), N'X'), N'*', N'X'), N'CM', N'');
                SET @pos = CHARINDEX(N'X', @fmt);
                SELECT @ancho = CASE WHEN @pos > 1 THEN TRY_CAST(LEFT(@fmt, @pos - 1) AS SMALLINT) END,
                       @largo = CASE WHEN @pos > 1 THEN TRY_CAST(SUBSTRING(@fmt, @pos + 1, 20) AS SMALLINT) END;
                IF @ancho IS NULL OR @largo IS NULL OR @ancho NOT BETWEEN 1 AND 999 OR @largo NOT BETWEEN 1 AND 999
                    THROW 50400, N'Formato no valido (use p. ej. 60x60).', 1;
                SELECT @formato_id = formato_id FROM dbo.ProduccionFormatos WHERE ancho_cm = @ancho AND largo_cm = @largo;
                IF @formato_id IS NULL
                BEGIN
                    INSERT INTO dbo.ProduccionFormatos (ancho_cm, largo_cm) VALUES (@ancho, @largo);
                    SET @formato_id = SCOPE_IDENTITY();
                END
            END
            IF @linea IS NOT NULL
            BEGIN
                SELECT @linea_id = l.linea_id, @linea_num = l.numero
                FROM dbo.Lineas l
                WHERE l.planta_id = @planta_id AND (UPPER(l.codigo) = UPPER(@linea) OR CAST(l.numero AS NVARCHAR(10)) = @linea);
                IF @linea_id IS NULL
                    THROW 50404, N'La linea de un cambio no existe en la planta.', 1;
                IF @estado_lote = 'EN_PROCESO' AND @linea_id <> (SELECT linea_id FROM dbo.ProduccionLotes WHERE lote_id = @lote_id)
                    THROW 50409, N'Un lote en proceso no cambia de linea: detenlo antes.', 1;
            END

            SELECT @ini = ISNULL(c.inicio, l.inicio_prog), @fi = ISNULL(c.fin, l.fin_prog)
            FROM #c c JOIN dbo.ProduccionLotes l ON l.lote_id = c.lote_id WHERE c.n = @n;
            IF @fi <= @ini
                THROW 50400, N'El fin debe ser despues del inicio.', 1;

            -- [09/12/2026] Un lote PROGRAMADO que se reprograma (cancelar, suspender, aplazar, desmontar y retomar dias despues, tambien
            -- de un mes a otro) pierde sus fechas vigentes viejas (cierres encadenados que lo movieron): rige el plan nuevo. Queda en la
            -- bitacora inmutable de fechas (origen PERSONA, con el instante y el motivo del cambio). EN_PROCESO y DETENIDO no se tocan.
            IF @estado_lote = 'PROGRAMADO' AND EXISTS (SELECT 1 FROM dbo.ProduccionLotes WHERE lote_id = @lote_id AND (inicio_vigente IS NOT NULL OR fin_vigente IS NOT NULL))
            BEGIN
                INSERT INTO dbo.ProduccionLoteFechas (lote_id, campo, antes, despues, origen, cambiado_por, motivo, cambiado_en)
                SELECT l.lote_id, 'INICIO_VIGENTE', l.inicio_vigente, NULL, 'PERSONA', @actor_id, LEFT(@motivo, 300), @ahora
                FROM dbo.ProduccionLotes l WHERE l.lote_id = @lote_id AND l.inicio_vigente IS NOT NULL;
                INSERT INTO dbo.ProduccionLoteFechas (lote_id, campo, antes, despues, origen, cambiado_por, motivo, cambiado_en)
                SELECT l.lote_id, 'FIN_VIGENTE', l.fin_vigente, NULL, 'PERSONA', @actor_id, LEFT(@motivo, 300), @ahora
                FROM dbo.ProduccionLotes l WHERE l.lote_id = @lote_id AND l.fin_vigente IS NOT NULL;
                UPDATE dbo.ProduccionLotes SET inicio_vigente = NULL, fin_vigente = NULL WHERE lote_id = @lote_id;
            END

            UPDATE l
            SET producto_id = ISNULL(@producto_id, l.producto_id),
                formato_id = ISNULL(@formato_id, l.formato_id),
                linea_id = ISNULL(@linea_id, l.linea_id),
                linea = ISNULL(@linea_num, l.linea),
                inicio_prog = @ini, fin_prog = @fi,
                m2_programados = ISNULL(c.m2_prog, l.m2_programados),
                m2_necesidad = ISNULL(c.m2_nec, l.m2_necesidad),
                m2_stock = ISNULL(c.m2_stock, l.m2_stock),
                umbral_pct = ISNULL(c.umbral, l.umbral_pct)
            FROM dbo.ProduccionLotes l JOIN #c c ON c.lote_id = l.lote_id
            WHERE c.n = @n;

            UPDATE l
            SET duracion_estimada_h = dbo.fn_vx_produccion_duracion_h(l.linea_id, l.formato_id, l.m2_esperados, l.inicio_prog, l.fin_prog,
                                                                      ISNULL(@rendimiento_pct, @rend_actual)),
                fin_tentativo = DATEADD(MINUTE, CAST(ROUND(ISNULL(dbo.fn_vx_produccion_duracion_h(l.linea_id, l.formato_id, l.m2_esperados, l.inicio_prog,
                                                                                                  l.fin_prog, ISNULL(@rendimiento_pct, @rend_actual)), 0) * 60, 0) AS INT), l.inicio_prog)
            FROM dbo.ProduccionLotes l WHERE l.lote_id = @lote_id;

            SET @despues = (SELECT l.codigo, p.nombre AS producto, f.codigo AS formato, ln.codigo AS linea, l.inicio_prog, l.fin_prog, l.m2_programados,
                                   l.m2_necesidad, l.m2_stock, l.umbral_pct, l.duracion_estimada_h, l.fin_tentativo
                            FROM dbo.ProduccionLotes l
                            JOIN dbo.ProduccionProductos p ON p.producto_id = l.producto_id
                            JOIN dbo.ProduccionFormatos f ON f.formato_id = l.formato_id
                            LEFT JOIN dbo.Lineas ln ON ln.linea_id = l.linea_id
                            WHERE l.lote_id = @lote_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
            SET @campos = (SELECT STRING_AGG(a.[key], N', ') FROM OPENJSON(@antes) a JOIN OPENJSON(@despues) d ON d.[key] = a.[key]
                           WHERE ISNULL(a.value, N'~') <> ISNULL(d.value, N'~') AND a.[key] NOT IN ('duracion_estimada_h', 'fin_tentativo'));
            UPDATE #c SET campos = ISNULL(@campos, N'(sin diferencias)') WHERE n = @n;

            INSERT INTO dbo.ProgramaMensualHistorial (programa_id, lote_id, cambiado_en, cambiado_por, motivo, antes_json, despues_json, hash_sha256)
            VALUES (@programa_id, @lote_id, @ahora, @actor_id, @motivo, @antes, @despues,
                    LOWER(CONVERT(CHAR(64), HASHBYTES('SHA2_256', CONCAT(@programa_id, N'|', @lote_id, N'|', @actor_id, N'|',
                                                                          CONVERT(NVARCHAR(30), @ahora, 126), N'|', @motivo, N'|', @antes, N'|', @despues)), 2)));
            UPDATE #c SET hist_id = SCOPE_IDENTITY() WHERE n = @n;
            SET @cuenta += 1;
            FETCH NEXT FROM cur INTO @n;
        END
        CLOSE cur; DEALLOCATE cur;

        EXEC sp_set_session_context @key = N'vx_programa_modificar', @value = 0;
    END TRY
    BEGIN CATCH
        EXEC sp_set_session_context @key = N'vx_programa_modificar', @value = 0;
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH

    -- [11/12/2026] Lotes nuevos en el programa confirmado (ver @agregar en la cabecera)
    CREATE TABLE #nv (n INT IDENTITY(1, 1) PRIMARY KEY, producto NVARCHAR(100) COLLATE DATABASE_DEFAULT NULL, formato NVARCHAR(30) COLLATE DATABASE_DEFAULT NULL, linea NVARCHAR(30) COLLATE DATABASE_DEFAULT NULL,
                      inicio DATETIME2(0) NULL, fin DATETIME2(0) NULL, m2 DECIMAL(12, 2) NULL, nec DECIMAL(12, 2) NULL, stock DECIMAL(12, 2) NULL, umbral DECIMAL(5, 2) NULL,
                      producto_id INT NULL, formato_id INT NULL, linea_id UNIQUEIDENTIFIER NULL, linea_num TINYINT NULL, numero INT NULL, codigo VARCHAR(20) COLLATE DATABASE_DEFAULT NULL, lote_id INT NULL, hist_id BIGINT NULL);
    IF @agregar IS NOT NULL AND EXISTS (SELECT 1 FROM OPENJSON(@agregar))
    BEGIN
        INSERT INTO #nv (producto, formato, linea, inicio, fin, m2, nec, stock, umbral)
        SELECT NULLIF(LTRIM(RTRIM(j.producto)), N''), NULLIF(LTRIM(RTRIM(j.formato)), N''), NULLIF(LTRIM(RTRIM(j.linea)), N''), TRY_CAST(j.inicio AS DATETIME2(0)), TRY_CAST(j.fin AS DATETIME2(0)),
               TRY_CAST(j.m2_programados AS DECIMAL(12, 2)), TRY_CAST(j.m2_necesidad AS DECIMAL(12, 2)), TRY_CAST(j.m2_stock AS DECIMAL(12, 2)), TRY_CAST(j.umbral_pct AS DECIMAL(5, 2))
        FROM OPENJSON(@agregar) WITH (producto NVARCHAR(100) '$.producto', formato NVARCHAR(30) '$.formato', linea NVARCHAR(30) '$.linea', inicio NVARCHAR(40) '$.inicio', fin NVARCHAR(40) '$.fin',
                                      m2_programados NVARCHAR(30) '$.m2_programados', m2_necesidad NVARCHAR(30) '$.m2_necesidad', m2_stock NVARCHAR(30) '$.m2_stock', umbral_pct NVARCHAR(30) '$.umbral_pct') j;
        DECLARE @mes_prog DATE = (SELECT mes FROM dbo.ProgramasMensuales WHERE programa_id = @programa_id);
        DECLARE @mes_ini DATETIME2(0) = DATEADD(HOUR, 5, CAST(@mes_prog AS DATETIME2(0)));
        IF EXISTS (SELECT 1 FROM dbo.ArchivosMensuales WHERE planta_id = @planta_id AND mes = @mes_prog)
            THROW 50409, N'El mes del programa ya esta archivado: no admite lotes nuevos.', 1;
        IF EXISTS (SELECT 1 FROM #nv WHERE producto IS NULL OR formato IS NULL OR linea IS NULL OR inicio IS NULL OR fin IS NULL OR m2 IS NULL)
            THROW 50400, N'Cada lote nuevo necesita producto, formato, linea, inicio, fin y m2.', 1;
        IF EXISTS (SELECT 1 FROM #nv WHERE m2 <= 0 OR nec < 0 OR stock < 0 OR umbral < 0 OR umbral > 100)
            THROW 50400, N'Hay m2 o umbrales no validos en los lotes nuevos.', 1;
        IF EXISTS (SELECT 1 FROM #nv WHERE fin <= inicio)
            THROW 50400, N'El fin debe ser despues del inicio.', 1;
        IF EXISTS (SELECT 1 FROM #nv WHERE inicio < @mes_ini OR inicio >= DATEADD(MONTH, 1, @mes_ini))
            THROW 50400, N'El inicio de un lote nuevo debe caer dentro del mes del programa.', 1;
        DECLARE @umbral_def DECIMAL(5, 2);
        SELECT @umbral_def = TRY_CAST(REPLACE(REPLACE(dc.definition, N'(', N''), N')', N'') AS DECIMAL(5, 2)) FROM sys.default_constraints dc WHERE dc.name = 'DF_ProdLotes_umbral';
        UPDATE #nv SET nec = ISNULL(nec, m2), stock = ISNULL(stock, 0), umbral = ISNULL(umbral, @umbral_def);
        DECLARE @k INT = 1, @kmax INT = (SELECT MAX(n) FROM #nv), @np NVARCHAR(100), @nf NVARCHAR(30), @nl NVARCHAR(30), @nfmt NVARCHAR(30), @npos INT, @nanc SMALLINT, @nlar SMALLINT, @npid INT, @nfid INT;
        WHILE @k <= @kmax
        BEGIN
            SELECT @np = producto, @nf = formato, @nl = linea FROM #nv WHERE n = @k;
            SET @npid = (SELECT producto_id FROM dbo.ProduccionProductos WHERE nombre = @np);
            IF @npid IS NOT NULL AND EXISTS (SELECT 1 FROM dbo.ProduccionProductos WHERE producto_id = @npid AND activo = 0)
                THROW 50409, N'Producto desactivado: activalo en Tablas.', 1;
            IF @npid IS NULL
            BEGIN
                INSERT INTO dbo.ProduccionProductos (nombre) VALUES (@np);
                SET @npid = SCOPE_IDENTITY();
            END
            SET @nfmt = REPLACE(REPLACE(REPLACE(REPLACE(UPPER(@nf), N' ', N''), NCHAR(215), N'X'), N'*', N'X'), N'CM', N'');
            SET @npos = CHARINDEX(N'X', @nfmt);
            SELECT @nanc = CASE WHEN @npos > 1 THEN TRY_CAST(LEFT(@nfmt, @npos - 1) AS SMALLINT) END, @nlar = CASE WHEN @npos > 1 THEN TRY_CAST(SUBSTRING(@nfmt, @npos + 1, 20) AS SMALLINT) END;
            IF @nanc IS NULL OR @nlar IS NULL OR @nanc NOT BETWEEN 1 AND 999 OR @nlar NOT BETWEEN 1 AND 999
                THROW 50400, N'Formato no valido (use p. ej. 60x60).', 1;
            SET @nfid = (SELECT formato_id FROM dbo.ProduccionFormatos WHERE ancho_cm = @nanc AND largo_cm = @nlar);
            IF @nfid IS NULL
            BEGIN
                INSERT INTO dbo.ProduccionFormatos (ancho_cm, largo_cm) VALUES (@nanc, @nlar);
                SET @nfid = SCOPE_IDENTITY();
            END
            UPDATE #nv SET producto_id = @npid, formato_id = @nfid,
                   linea_id = (SELECT l.linea_id FROM dbo.Lineas l WHERE l.planta_id = @planta_id AND (UPPER(l.codigo) = UPPER(@nl) OR CAST(l.numero AS NVARCHAR(10)) = @nl)),
                   linea_num = (SELECT l.numero FROM dbo.Lineas l WHERE l.planta_id = @planta_id AND (UPPER(l.codigo) = UPPER(@nl) OR CAST(l.numero AS NVARCHAR(10)) = @nl))
            WHERE n = @k;
            SET @k += 1;
        END
        IF EXISTS (SELECT 1 FROM #nv WHERE linea_id IS NULL)
            THROW 50404, N'La linea de un lote nuevo no existe en la planta.', 1;
        IF EXISTS (SELECT 1 FROM #nv a JOIN #nv b ON b.n > a.n AND b.linea_id = a.linea_id AND b.inicio < a.fin AND a.inicio < b.fin)
            THROW 50409, N'Dos lotes nuevos se solapan en la misma linea.', 1;
        IF EXISTS (SELECT 1 FROM #nv a JOIN dbo.ProduccionLotes l ON l.linea_id = a.linea_id AND l.estado IN ('PROGRAMADO', 'EN_PROCESO', 'DETENIDO')
                   AND ISNULL(l.fin_vigente, l.fin_prog) > a.inicio AND ISNULL(l.inicio_vigente, l.inicio_prog) < a.fin)
            THROW 50409, N'Un lote nuevo se solapa con otro lote vivo de la misma linea.', 1;
        -- Numero (consecutivo global, serializado) y codigo L{linea}-{aamm}-{nn} (consecutivo por linea y mes, a continuacion de los existentes)
        DECLARE @base INT;
        SELECT @base = ultimo FROM dbo.ProduccionLoteConsecutivo WITH (UPDLOCK, HOLDLOCK) WHERE id = 1;
        UPDATE v SET numero = @base + r.rn
        FROM #nv v JOIN (SELECT n, ROW_NUMBER() OVER (ORDER BY n) AS rn FROM #nv) r ON r.n = v.n;
        UPDATE dbo.ProduccionLoteConsecutivo SET ultimo = @base + (SELECT COUNT(*) FROM #nv) WHERE id = 1;
        UPDATE v SET codigo = pf.prefijo + CASE WHEN r.rn + ISNULL(b.ult, 0) < 10 THEN '0' ELSE '' END + CAST(r.rn + ISNULL(b.ult, 0) AS VARCHAR(6))
        FROM #nv v
        CROSS APPLY (SELECT 'L' + CAST(v.linea_num AS VARCHAR(3)) + '-' + RIGHT(CAST(YEAR(@mes_prog) AS VARCHAR(4)), 2) + RIGHT('0' + CAST(MONTH(@mes_prog) AS VARCHAR(2)), 2) + '-' AS prefijo) pf
        JOIN (SELECT n, ROW_NUMBER() OVER (PARTITION BY linea_id ORDER BY inicio, n) AS rn FROM #nv) r ON r.n = v.n
        OUTER APPLY (SELECT MAX(z.n) AS ult FROM (SELECT TRY_CAST(SUBSTRING(l.codigo, LEN(pf.prefijo) + 1, 10) AS INT) AS n FROM dbo.ProduccionLotes l
                                                   WHERE l.linea_id = v.linea_id AND l.codigo LIKE pf.prefijo + '%') z) b;
        IF EXISTS (SELECT 1 FROM #nv v JOIN dbo.ProduccionLotes l ON l.codigo = v.codigo)
            THROW 50409, N'El codigo de un lote nuevo ya existe.', 1;
        DECLARE @carga UNIQUEIDENTIFIER = NEWID();
        INSERT INTO dbo.ProduccionLotes (numero, codigo, producto_id, formato_id, linea, linea_id, inicio_prog, fin_prog, m2_programados, estado, carga_id, creado_por, creado_en,
                                         programa_id, m2_necesidad, m2_stock, umbral_pct, duracion_estimada_h, fin_tentativo)
        SELECT v.numero, v.codigo, v.producto_id, v.formato_id, v.linea_num, v.linea_id, v.inicio, v.fin, v.m2, 'PROGRAMADO', @carga, @actor_id, @ahora, @programa_id, v.nec, v.stock, v.umbral,
               d.dur, DATEADD(MINUTE, CAST(ROUND(d.dur * 60, 0) AS INT), v.inicio)
        FROM #nv v CROSS APPLY (SELECT dbo.fn_vx_produccion_duracion_h(v.linea_id, v.formato_id, CAST((v.nec + v.stock) * (1 + v.umbral / 100.0) AS DECIMAL(14, 2)), v.inicio, v.fin,
                                                                       ISNULL(@rendimiento_pct, @rend_actual)) AS dur) d;
        UPDATE v SET lote_id = l.lote_id FROM #nv v JOIN dbo.ProduccionLotes l ON l.numero = v.numero AND l.codigo = v.codigo;
        INSERT INTO dbo.ProgramaMensualHistorial (programa_id, lote_id, cambiado_en, cambiado_por, motivo, antes_json, despues_json, hash_sha256)
        SELECT @programa_id, v.lote_id, @ahora, @actor_id, @motivo, N'{}', dj.j,
               LOWER(CONVERT(CHAR(64), HASHBYTES('SHA2_256', CONCAT(@programa_id, N'|', v.lote_id, N'|', @actor_id, N'|', CONVERT(NVARCHAR(30), @ahora, 126), N'|', @motivo, N'|', N'{}', N'|', dj.j)), 2))
        FROM #nv v CROSS APPLY (SELECT (SELECT l.codigo, p.nombre AS producto, f.codigo AS formato, ln.codigo AS linea, l.inicio_prog, l.fin_prog, l.m2_programados, l.m2_necesidad, l.m2_stock,
                                               l.umbral_pct, l.duracion_estimada_h, l.fin_tentativo
                                        FROM dbo.ProduccionLotes l JOIN dbo.ProduccionProductos p ON p.producto_id = l.producto_id JOIN dbo.ProduccionFormatos f ON f.formato_id = l.formato_id
                                        LEFT JOIN dbo.Lineas ln ON ln.linea_id = l.linea_id WHERE l.lote_id = v.lote_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES) AS j) dj;
        UPDATE v SET hist_id = (SELECT MAX(h.hist_id) FROM dbo.ProgramaMensualHistorial h WHERE h.lote_id = v.lote_id AND h.programa_id = @programa_id) FROM #nv v;
        SET @cuenta += (SELECT COUNT(*) FROM #nv);
    END

    -- Variables del programa y total de m2
    DECLARE @antes_p NVARCHAR(MAX) = (SELECT fecha_lanzamiento, turnos_dia, horas_turno, rendimiento_pct, m2_total
                                      FROM dbo.ProgramasMensuales WHERE programa_id = @programa_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    UPDATE dbo.ProgramasMensuales
    SET fecha_lanzamiento = ISNULL(@fecha_lanzamiento, fecha_lanzamiento), turnos_dia = ISNULL(@turnos_dia, turnos_dia),
        horas_turno = ISNULL(@horas_turno, horas_turno), rendimiento_pct = ISNULL(@rendimiento_pct, rendimiento_pct),
        m2_total = (SELECT SUM(m2_programados) FROM dbo.ProduccionLotes WHERE programa_id = @programa_id AND estado <> 'CANCELADO')
    WHERE programa_id = @programa_id;
    DECLARE @despues_p NVARCHAR(MAX) = (SELECT fecha_lanzamiento, turnos_dia, horas_turno, rendimiento_pct, m2_total
                                        FROM dbo.ProgramasMensuales WHERE programa_id = @programa_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    IF @hay_prog = 1
        INSERT INTO dbo.ProgramaMensualHistorial (programa_id, lote_id, cambiado_en, cambiado_por, motivo, antes_json, despues_json, hash_sha256)
        VALUES (@programa_id, NULL, @ahora, @actor_id, @motivo, @antes_p, @despues_p,
                LOWER(CONVERT(CHAR(64), HASHBYTES('SHA2_256', CONCAT(@programa_id, N'|', @actor_id, N'|', CONVERT(NVARCHAR(30), @ahora, 126),
                                                                      N'|', @motivo, N'|', @antes_p, N'|', @despues_p)), 2)));

    DECLARE @motivo_aud NVARCHAR(300) = LEFT(CONCAT(@cuenta, N' lotes editados: ', @motivo), 300);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'PROD_PROGRAMA_MODIFICAR', 'ProgramasMensuales', @id_texto,
                                  @antes_p, @despues_p, @motivo_aud, @ip_origen;

    COMMIT TRANSACTION;

    SELECT q.lote_id, q.codigo, q.cambiados, q.hist_id
    FROM (SELECT 0 AS k, c.n AS o, c.lote_id, l.codigo, c.campos AS cambiados, c.hist_id FROM #c c JOIN dbo.ProduccionLotes l ON l.lote_id = c.lote_id
          UNION ALL SELECT 1, v.n, v.lote_id, v.codigo, N'(lote agregado)', v.hist_id FROM #nv v) q
    ORDER BY q.k, q.o;
END
GO
