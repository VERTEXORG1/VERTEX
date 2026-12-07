SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_ordenes_cargar.sql  (F07 / S3, V030, decisiones 107 y 108)
-- Carga de las ordenes de mantenimiento que SAP exporta a Excel. Mismo patron que el programa mensual
-- (sp_vx_produccion_programa_cargar): el backend lee el Excel y envia las filas como JSON; la carga nace en BORRADOR
-- (dbo.CargasOrdenesMant) y pasa a CONFIRMADO con sp_vx_ordenes_confirmar.
--   @filas     JSON con una fila por orden y los ENCABEZADOS ORIGINALES del Excel como claves:
--                [{"fila":2,"Orden":"4000123","Ubic.tecnica":"BANCO-1","Equipo":"CERO-011","Fecha inicio":"15/12/2026",
--                  "Ult. orden":"01/09/2026","Texto":"Cambio de rodamientos","Clase":"Electrico"}, ...]
--              "fila" (opcional) es el numero de fila del Excel para los mensajes; si falta se cuenta desde 1.
--   @mapeo     JSON encabezado_excel -> campo:  {"Orden":"numero_sap","Ubic.tecnica":"ubicacion","Equipo":"equipo",
--                "Fecha inicio":"fecha_programada","Ult. orden":"fecha_ultima_sap","Texto":"descripcion"}
--              Campos: numero_sap, ubicacion, fecha_programada (obligatorios); equipo, fecha_ultima_sap, descripcion
--              (opcionales). Todo lo demas del Excel se ignora.
--   @columna_tipo  encabezado del Excel con el tipo de orden (se indica una vez). Se busca ELECTR o MECAN sin importar
--              mayusculas ni tildes: ELECTR -> ELECTRICA, MECAN -> MECANICA; ninguna de las dos o las dos -> la fila queda
--              SIN especialidad y cuenta en sin_clasificar (el director la clasifica: sp_vx_orden_clasificar).
--   @archivo_hash  huella SHA-256 del archivo (si no llega, se calcula del JSON de @filas).
--   @planta_id (si hay una sola planta activa se toma sola), @instante (default ahora) e @ip_origen.
-- Formatos: fechas dd/mm/aaaa, aaaa-mm-dd o numero de serie de Excel; numero_sap sin ceros de Excel (4000123.0 -> 4000123).
-- Cada orden entra con origen ARCHIVO, clase PREVENTIVO, prioridad NORMAL y estado ABIERTA. fecha_programada llena
-- fecha_programada y fecha_inicio; ubicacion busca en dbo.Lugares de la planta por codigo (o por nombre si es unico);
-- equipo busca en dbo.Equipos por codigo. Sin equipo la orden queda con equipo_id NULL (V030 seccion 8 lo permite).
-- tipo_mantenimiento (obligatorio en la tabla) toma ELECTRICO si la especialidad es ELECTRICA y MECANICO en los demas casos;
-- se corrige al clasificar.
-- Errores: 50400 falta una columna obligatoria (en el mapeo, en el archivo o en una fila; se nombra la columna y la fila),
--   ubicacion o equipo inexistente (se nombra el valor), dato no valido; 50403 sin permiso (solo ADMINISTRADOR o
--   ING_MANTENIMIENTO); 50404 planta inexistente; 50409 numero_sap repetido en el archivo o ya existente (se nombra).
-- Todo o nada. Audita ORDENES_CARGAR. Maximo 2000 filas.
-- Devuelve: 1) la carga (carga_id, planta_id, estado, filas, sin_clasificar, columna_tipo, archivo_hash, cargado_por,
--   cargado_en); 2) sus ordenes (fila, intervencion_id, numero_sap, especialidad, estado, ubicacion, lugar_id,
--   equipo, equipo_id, fecha_programada, fecha_ultima_sap, descripcion, tipo_texto).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_ordenes_cargar
    @actor_id      UNIQUEIDENTIFIER,
    @planta_id     UNIQUEIDENTIFIER = NULL,
    @filas         NVARCHAR(MAX),
    @mapeo         NVARCHAR(MAX),
    @columna_tipo  NVARCHAR(100),
    @archivo_hash  VARBINARY(32) = NULL,
    @instante      DATETIME2(3) = NULL,
    @ip_origen     VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20), @acc VARCHAR(80) = 'ORDENES_CARGAR';
    EXEC dbo.sp_vx_actor_mantenimiento_verificar @actor_id, @acc, 'CargasOrdenesMant', NULL, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    -- Solo el director de mantenimiento (ING_MANTENIMIENTO) o el administrador cargan ordenes
    IF NOT EXISTS (SELECT 1 FROM dbo.UsuarioRoles ur JOIN dbo.Roles r ON r.rol_id = ur.rol_id AND r.activo = 1
                   WHERE ur.usuario_id = @actor_id AND r.codigo IN ('ADMINISTRADOR', 'ING_MANTENIMIENTO'))
    BEGIN
        INSERT INTO dbo.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, ip_origen)
        VALUES (@actor_id, @username, @acc, 'CargasOrdenesMant', NULL, 'DENEGADO', @contexto,
                N'Solo el director de mantenimiento o el administrador cargan ordenes.', @ip_origen);
        THROW 50403, N'No tienes permiso para esta accion.', 1;
    END

    SET @columna_tipo = NULLIF(LTRIM(RTRIM(@columna_tipo)), N'');
    DECLARE @ahora DATETIME2(3) = ISNULL(@instante, SYSUTCDATETIME());
    DECLARE @msg NVARCHAR(400);

    IF @filas IS NULL OR ISJSON(@filas) = 0
        THROW 50400, N'No llegaron filas para cargar.', 1;
    IF @mapeo IS NULL OR ISJSON(@mapeo) = 0
        THROW 50400, N'Falta el mapeo de columnas del Excel.', 1;
    IF @columna_tipo IS NULL
        THROW 50400, N'Indica la columna del tipo de orden.', 1;

    IF @planta_id IS NULL
    BEGIN
        IF (SELECT COUNT(*) FROM dbo.Plantas WHERE activo = 1) = 1
            SELECT @planta_id = planta_id FROM dbo.Plantas WHERE activo = 1;
        ELSE
            THROW 50400, N'Indica la planta de las ordenes.', 1;
    END
    IF NOT EXISTS (SELECT 1 FROM dbo.Plantas WHERE planta_id = @planta_id)
        THROW 50404, N'La planta no existe.', 1;

    -- ---- mapeo: encabezado del Excel -> campo ----
    CREATE TABLE #m (header NVARCHAR(200) COLLATE DATABASE_DEFAULT NOT NULL, campo VARCHAR(20) COLLATE DATABASE_DEFAULT NOT NULL);
    INSERT INTO #m (header, campo)
    SELECT LTRIM(RTRIM(m.[key])) COLLATE DATABASE_DEFAULT, LOWER(LTRIM(RTRIM(CAST(m.value AS NVARCHAR(100)))))
    FROM OPENJSON(@mapeo) m WHERE m.type = 1;

    IF EXISTS (SELECT 1 FROM #m WHERE campo NOT IN ('numero_sap', 'ubicacion', 'equipo', 'fecha_programada', 'fecha_ultima_sap', 'descripcion'))
    BEGIN
        SELECT TOP (1) @msg = CONCAT(N'Campo desconocido en el mapeo: ', campo, N' (columna "', header, N'").')
        FROM #m WHERE campo NOT IN ('numero_sap', 'ubicacion', 'equipo', 'fecha_programada', 'fecha_ultima_sap', 'descripcion') ORDER BY header;
        THROW 50400, @msg, 1;
    END
    IF EXISTS (SELECT 1 FROM #m GROUP BY campo HAVING COUNT(*) > 1)
    BEGIN
        SELECT TOP (1) @msg = CONCAT(N'El campo ', campo, N' esta asignado a mas de una columna del Excel.') FROM #m GROUP BY campo HAVING COUNT(*) > 1 ORDER BY campo;
        THROW 50400, @msg, 1;
    END
    -- Columnas obligatorias en el mapeo
    DECLARE @falta VARCHAR(20) = (SELECT TOP (1) c.campo FROM (VALUES ('numero_sap', 1), ('ubicacion', 2), ('fecha_programada', 3)) c (campo, ord)
                                  WHERE NOT EXISTS (SELECT 1 FROM #m WHERE #m.campo = c.campo) ORDER BY c.ord);
    IF @falta IS NOT NULL
    BEGIN
        SET @msg = CONCAT(N'Falta la columna obligatoria ', @falta, N' en el mapeo del Excel.');
        THROW 50400, @msg, 1;
    END

    -- ---- filas del Excel ----
    CREATE TABLE #r (idx INT NOT NULL PRIMARY KEY, fila INT NOT NULL, json NVARCHAR(MAX) COLLATE DATABASE_DEFAULT NOT NULL);
    INSERT INTO #r (idx, fila, json)
    SELECT CAST(r.[key] AS INT), ISNULL(TRY_CAST(JSON_VALUE(r.value, '$.fila') AS INT), CAST(r.[key] AS INT) + 1), r.value
    FROM OPENJSON(@filas) r WHERE r.type = 5;
    DECLARE @n INT = (SELECT COUNT(*) FROM #r);
    IF @n = 0
        THROW 50400, N'No llegaron filas para cargar.', 1;
    IF @n > 2000
        THROW 50400, N'Maximo 2000 filas por carga.', 1;

    -- Cada columna mapeada (y la del tipo) debe venir en el archivo
    CREATE TABLE #h (header NVARCHAR(200) COLLATE DATABASE_DEFAULT NOT NULL PRIMARY KEY);
    INSERT INTO #h (header) SELECT DISTINCT LTRIM(RTRIM(k.[key])) COLLATE DATABASE_DEFAULT FROM #r r CROSS APPLY OPENJSON(r.json) k;
    IF EXISTS (SELECT 1 FROM #m m WHERE NOT EXISTS (SELECT 1 FROM #h WHERE #h.header = m.header))
    BEGIN
        SELECT TOP (1) @msg = CONCAT(N'La columna "', m.header, N'" (', m.campo, N') no esta en el archivo.')
        FROM #m m WHERE NOT EXISTS (SELECT 1 FROM #h WHERE #h.header = m.header)
        ORDER BY CASE m.campo WHEN 'numero_sap' THEN 1 WHEN 'ubicacion' THEN 2 WHEN 'fecha_programada' THEN 3 ELSE 4 END;
        THROW 50400, @msg, 1;
    END
    IF NOT EXISTS (SELECT 1 FROM #h WHERE header = @columna_tipo)
    BEGIN
        SET @msg = CONCAT(N'La columna del tipo de orden "', @columna_tipo, N'" no esta en el archivo.');
        THROW 50400, @msg, 1;
    END

    -- Una fila por orden con sus campos
    CREATE TABLE #o (
        idx          INT NOT NULL PRIMARY KEY,
        fila         INT NOT NULL,
        numero_txt   NVARCHAR(100) COLLATE DATABASE_DEFAULT NULL,
        ubic_txt     NVARCHAR(200) COLLATE DATABASE_DEFAULT NULL,
        equipo_txt   NVARCHAR(100) COLLATE DATABASE_DEFAULT NULL,
        prog_txt     NVARCHAR(50)  COLLATE DATABASE_DEFAULT NULL,
        ult_txt      NVARCHAR(50)  COLLATE DATABASE_DEFAULT NULL,
        desc_txt     NVARCHAR(1000) COLLATE DATABASE_DEFAULT NULL,
        tipo_txt     NVARCHAR(400) COLLATE DATABASE_DEFAULT NULL,
        numero_sap   VARCHAR(20)   COLLATE DATABASE_DEFAULT NULL,
        lugar_id     INT NULL,
        equipo_id    UNIQUEIDENTIFIER NULL,
        f_prog       DATE NULL,
        f_ult        DATE NULL,
        especialidad VARCHAR(9)    COLLATE DATABASE_DEFAULT NULL,
        intervencion_id UNIQUEIDENTIFIER NOT NULL DEFAULT NEWID()
    );
    INSERT INTO #o (idx, fila, numero_txt, ubic_txt, equipo_txt, prog_txt, ult_txt, desc_txt, tipo_txt)
    SELECT r.idx, r.fila,
           MAX(CASE WHEN m.campo = 'numero_sap' THEN v.val END),
           MAX(CASE WHEN m.campo = 'ubicacion' THEN v.val END),
           MAX(CASE WHEN m.campo = 'equipo' THEN v.val END),
           MAX(CASE WHEN m.campo = 'fecha_programada' THEN v.val END),
           MAX(CASE WHEN m.campo = 'fecha_ultima_sap' THEN v.val END),
           MAX(CASE WHEN m.campo = 'descripcion' THEN v.val END),
           MAX(CASE WHEN LTRIM(RTRIM(k.[key])) COLLATE DATABASE_DEFAULT = @columna_tipo THEN v.val END)
    FROM #r r
    OUTER APPLY OPENJSON(r.json) k
    CROSS APPLY (SELECT NULLIF(LTRIM(RTRIM(REPLACE(CAST(k.value AS NVARCHAR(1000)), NCHAR(160), N' '))), N'') AS val) v
    LEFT JOIN #m m ON m.header = LTRIM(RTRIM(k.[key])) COLLATE DATABASE_DEFAULT
    WHERE k.type IN (1, 2) OR k.[key] IS NULL
    GROUP BY r.idx, r.fila;

    -- ---- columnas obligatorias en cada fila ----
    SELECT TOP (1) @msg = CONCAT(N'Fila ', o.fila, N': falta la columna obligatoria ', x.campo, N' ("', x.header, N'").')
    FROM #o o
    CROSS APPLY (VALUES ('numero_sap', o.numero_txt), ('ubicacion', o.ubic_txt), ('fecha_programada', o.prog_txt)) c (campo, val)
    CROSS APPLY (SELECT c.campo, (SELECT header FROM #m WHERE #m.campo = c.campo) AS header WHERE c.val IS NULL) x
    ORDER BY o.fila, CASE c.campo WHEN 'numero_sap' THEN 1 WHEN 'ubicacion' THEN 2 ELSE 3 END;
    IF @msg IS NOT NULL
        THROW 50400, @msg, 1;

    -- ---- numero SAP ----
    UPDATE #o SET numero_sap = CASE WHEN numero_txt LIKE N'%.0' AND TRY_CAST(LEFT(numero_txt, LEN(numero_txt) - 2) AS BIGINT) IS NOT NULL
                                    THEN LEFT(numero_txt, LEN(numero_txt) - 2) ELSE numero_txt END
    WHERE LEN(numero_txt) <= 22;
    SELECT TOP (1) @msg = CONCAT(N'Fila ', fila, N': numero_sap no valido (maximo 20 caracteres).')
    FROM #o WHERE numero_sap IS NULL OR LEN(numero_sap) > 20 ORDER BY fila;
    IF @msg IS NOT NULL
        THROW 50400, @msg, 1;

    SELECT TOP (1) @msg = CONCAT(N'El numero SAP ', numero_sap, N' esta repetido en el archivo (filas ', MIN(fila), N' y ', MAX(fila), N').')
    FROM #o GROUP BY numero_sap HAVING COUNT(*) > 1 ORDER BY MIN(fila);
    IF @msg IS NOT NULL
        THROW 50409, @msg, 1;
    SELECT TOP (1) @msg = CONCAT(N'El numero SAP ', o.numero_sap, N' ya existe (fila ', o.fila, N').')
    FROM #o o WHERE EXISTS (SELECT 1 FROM dbo.IntervencionesMantenimiento i WHERE i.numero_sap = o.numero_sap) ORDER BY o.fila;
    IF @msg IS NOT NULL
        THROW 50409, @msg, 1;

    -- ---- ubicacion -> Lugares (codigo; si no, nombre unico) ----
    UPDATE o SET lugar_id = l.lugar_id
    FROM #o o JOIN dbo.Lugares l ON l.planta_id = @planta_id AND UPPER(l.codigo) = UPPER(o.ubic_txt);
    UPDATE o SET lugar_id = (SELECT MIN(l.lugar_id) FROM dbo.Lugares l WHERE l.planta_id = @planta_id AND UPPER(l.nombre) = UPPER(o.ubic_txt))
    FROM #o o
    WHERE o.lugar_id IS NULL
      AND (SELECT COUNT(*) FROM dbo.Lugares l WHERE l.planta_id = @planta_id AND UPPER(l.nombre) = UPPER(o.ubic_txt)) = 1;
    SELECT TOP (1) @msg = CONCAT(N'Fila ', fila, N': la ubicacion "', ubic_txt, N'" no existe en Lugares.')
    FROM #o WHERE lugar_id IS NULL ORDER BY fila;
    IF @msg IS NOT NULL
        THROW 50400, @msg, 1;

    -- ---- equipo (si viene) ----
    UPDATE o SET equipo_id = e.equipo_id
    FROM #o o JOIN dbo.Equipos e ON e.planta_id = @planta_id AND UPPER(e.codigo) = UPPER(o.equipo_txt)
    WHERE o.equipo_txt IS NOT NULL;
    SELECT TOP (1) @msg = CONCAT(N'Fila ', fila, N': el equipo "', equipo_txt, N'" no existe en la planta.')
    FROM #o WHERE equipo_txt IS NOT NULL AND equipo_id IS NULL ORDER BY fila;
    IF @msg IS NOT NULL
        THROW 50400, @msg, 1;

    -- ---- fechas: aaaa-mm-dd, dd/mm/aaaa o serie de Excel ----
    UPDATE #o
    SET f_prog = CASE WHEN prog_txt LIKE N'[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]%' THEN TRY_CONVERT(DATE, LEFT(prog_txt, 10), 23)
                      WHEN TRY_CAST(prog_txt AS FLOAT) BETWEEN 20000 AND 80000 THEN DATEADD(DAY, CAST(TRY_CAST(prog_txt AS FLOAT) AS INT), '18991230')
                      ELSE TRY_CONVERT(DATE, LEFT(prog_txt, 10), 103) END,
        f_ult  = CASE WHEN ult_txt IS NULL THEN NULL
                      WHEN ult_txt LIKE N'[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]%' THEN TRY_CONVERT(DATE, LEFT(ult_txt, 10), 23)
                      WHEN TRY_CAST(ult_txt AS FLOAT) BETWEEN 20000 AND 80000 THEN DATEADD(DAY, CAST(TRY_CAST(ult_txt AS FLOAT) AS INT), '18991230')
                      ELSE TRY_CONVERT(DATE, LEFT(ult_txt, 10), 103) END;
    SELECT TOP (1) @msg = CONCAT(N'Fila ', fila, N': fecha_programada "', prog_txt, N'" no valida (dd/mm/aaaa).')
    FROM #o WHERE f_prog IS NULL ORDER BY fila;
    IF @msg IS NOT NULL
        THROW 50400, @msg, 1;
    SELECT TOP (1) @msg = CONCAT(N'Fila ', fila, N': fecha_ultima_sap "', ult_txt, N'" no valida (dd/mm/aaaa).')
    FROM #o WHERE ult_txt IS NOT NULL AND f_ult IS NULL ORDER BY fila;
    IF @msg IS NOT NULL
        THROW 50400, @msg, 1;

    -- ---- especialidad: ELECTR / MECAN sin tildes ni mayusculas; las dos o ninguna -> sin clasificar ----
    UPDATE #o
    SET especialidad = CASE WHEN CHARINDEX(N'ELECTR', tipo_txt COLLATE Latin1_General_100_CI_AI) > 0
                                 AND CHARINDEX(N'MECAN', tipo_txt COLLATE Latin1_General_100_CI_AI) = 0 THEN 'ELECTRICA'
                            WHEN CHARINDEX(N'MECAN', tipo_txt COLLATE Latin1_General_100_CI_AI) > 0
                                 AND CHARINDEX(N'ELECTR', tipo_txt COLLATE Latin1_General_100_CI_AI) = 0 THEN 'MECANICA' END
    WHERE tipo_txt IS NOT NULL;

    DECLARE @sin_clasificar INT = (SELECT COUNT(*) FROM #o WHERE especialidad IS NULL);
    DECLARE @huella VARBINARY(32) = ISNULL(@archivo_hash, HASHBYTES('SHA2_256', @filas));
    DECLARE @carga_id INT;

    BEGIN TRANSACTION;

    INSERT INTO dbo.CargasOrdenesMant (planta_id, estado, filas, sin_clasificar, columna_tipo, archivo_hash, cargado_por, cargado_en)
    VALUES (@planta_id, 'BORRADOR', @n, @sin_clasificar, @columna_tipo, @huella, @actor_id, @ahora);
    SET @carga_id = SCOPE_IDENTITY();

    INSERT INTO dbo.IntervencionesMantenimiento
        (intervencion_id, equipo_id, tipo_mantenimiento, fecha_inicio, registrado_por, motivo, reinicia_ciclo, es_retroactivo, creado_en,
         clase, numero_sap, estado, lugar_zona_id, origen, prioridad, especialidad, carga_id, fecha_programada, fecha_ultima_sap)
    SELECT o.intervencion_id, o.equipo_id, CASE WHEN o.especialidad = 'ELECTRICA' THEN 'ELECTRICO' ELSE 'MECANICO' END,
           CAST(o.f_prog AS DATETIME2(3)), @actor_id, ISNULL(LEFT(o.desc_txt, 1000), CONCAT(N'Orden SAP ', o.numero_sap)), 0, 0, @ahora,
           'PREVENTIVO', o.numero_sap, 'ABIERTA', o.lugar_id, 'ARCHIVO', 'NORMAL', o.especialidad, @carga_id, o.f_prog, o.f_ult
    FROM #o o;

    DECLARE @despues NVARCHAR(MAX) = (SELECT @carga_id AS carga_id, @n AS filas, @sin_clasificar AS sin_clasificar, @columna_tipo AS columna_tipo
                                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @motivo NVARCHAR(300) = CONCAT(@n, N' ordenes cargadas en borrador; ', @sin_clasificar, N' sin clasificar.');
    DECLARE @id_txt NVARCHAR(100) = CAST(@carga_id AS NVARCHAR(100));
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, @acc, 'CargasOrdenesMant', @id_txt, NULL, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT c.carga_id, c.planta_id, c.estado, c.filas, c.sin_clasificar, c.columna_tipo, c.archivo_hash, c.cargado_por, c.cargado_en
    FROM dbo.CargasOrdenesMant c WHERE c.carga_id = @carga_id;

    SELECT o.fila, o.intervencion_id, o.numero_sap, o.especialidad, 'ABIERTA' AS estado, o.ubic_txt AS ubicacion, o.lugar_id,
           o.equipo_txt AS equipo, o.equipo_id, o.f_prog AS fecha_programada, o.f_ult AS fecha_ultima_sap, o.desc_txt AS descripcion,
           o.tipo_txt AS tipo_texto
    FROM #o o ORDER BY o.fila;
END
GO
