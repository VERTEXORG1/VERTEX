SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__mantenimiento.cargar_ordenes_sap.sql  (F07, esquema v2; version de R__sp_vx_ordenes_cargar.sql)
-- ESCRITA, SIN APLICAR. Carga de las ordenes que SAP exporta a Excel: nace en BORRADOR (mantenimiento.CargasOrdenesMantenimiento) y se confirma con mantenimiento.confirmar_carga_ordenes.
-- Misma logica, mapeo, formatos y errores (50400/50403/50404/50409) que la vieja (ver su cabecera). Pestana MANTENIMIENTO con nivel EDITAR (el ADMINISTRADOR siempre; V088). Audita ORDENES_CARGAR.
-- CAMBIOS DE FIRMA (guid -> numero): @planta_id UNIQUEIDENTIFIER -> @planta_num TINYINT. Resto igual (@filas, @mapeo, @columna_tipo, @archivo_hash, @instante, @ip_origen).
-- Cambios internos: ubicacion -> planta.Ubicaciones (planta_num, codigo o nombre unico; Lugares -> Ubicaciones); equipo -> planta.Equipos por codigo, de la planta por sistema -> seccion
--   (un equipo sin sistema se acepta); fecha_programada -> fecha_programada_sap y fecha_inicio; las ordenes entran en mantenimiento.Intervenciones (intervencion_num IDENTITY, no se
--   genera guid). Tablas temporales -> variables de tabla (collation de tempdb).
-- Devuelve: 1) la carga (carga_id, planta_num, estado, filas, sin_clasificar, columna_tipo, archivo_hash, cargado_por, cargado_en);
--   2) sus ordenes (fila, intervencion_num, numero_sap, especialidad, estado, ubicacion, ubicacion_id, equipo, equipo_num, fecha_programada, fecha_ultima_sap, descripcion, tipo_texto).
-- CAMBIOS 16/12/2026 (ESCRITO, SIN APLICAR): obligatorias numero_sap, equipo, fecha_programada y fecha_ultima_sap, mas la columna del tipo (@columna_tipo); si faltan varias, el mensaje
--   las nombra TODAS. `ubicacion` ya no se pide: si viene en el mapeo se busca como antes, pero una ubicacion vacia o inexistente queda NULL sin error. El equipo debe ser un CERO
--   (planta.TiposEquipo.grupo = 'CERO'). fecha_ultima_sap no puede ser posterior a fecha_programada. Firma, salidas, permisos, auditoria y codigos de error no cambian.
-- CAMBIO 18/12/2026 (ESCRITO, SIN APLICAR): tambien puede quien tenga la accion CARGAR_ORDENES_MANT (seguridad.tiene_accion). Requiere R__seguridad.tiene_accion.sql.
-- Requiere R__seguridad.verificar_actor.sql. REVERSA: DROP PROCEDURE mantenimiento.cargar_ordenes_sap;
-- ============================================================
CREATE OR ALTER PROCEDURE mantenimiento.cargar_ordenes_sap
    @actor_id      UNIQUEIDENTIFIER,
    @planta_num    TINYINT = NULL,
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

    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20), @acc VARCHAR(80) = 'ORDENES_CARGAR';
    -- Permiso: EDITAR en MANTENIMIENTO, o la accion CARGAR_ORDENES_MANT (seguridad.tiene_accion). Con la accion se valida contra los roles activos del usuario
    -- (verificar_actor no cambia); si no tiene ninguno de los dos caminos, verificar_actor por pestana deja DENEGADO auditado y lanza 50403.
    DECLARE @roles_actor VARCHAR(400) = NULL;
    IF seguridad.tiene_accion(@actor_id, 'CARGAR_ORDENES_MANT') = 1 AND seguridad.nivel_area(@actor_id, 'MANTENIMIENTO') <> 'NO'  -- V105
        SELECT @roles_actor = STRING_AGG(CAST(r.codigo AS VARCHAR(50)), ',')
          FROM seguridad.UsuarioRoles ur JOIN seguridad.Roles r ON r.rol_id = ur.rol_id AND r.activo = 1 WHERE ur.usuario_id = @actor_id;
    IF @roles_actor IS NOT NULL
        EXEC seguridad.verificar_actor @actor_id, @roles_actor, @acc, 'CargasOrdenesMant', NULL, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    ELSE
        EXEC seguridad.verificar_actor @actor_id, NULL, @acc, 'CargasOrdenesMant', NULL, @ip_origen, @username OUTPUT, @contexto OUTPUT, @pestanas = 'MANTENIMIENTO';

    SET @columna_tipo = NULLIF(LTRIM(RTRIM(@columna_tipo)), N'');
    DECLARE @ahora DATETIME2(3) = ISNULL(@instante, SYSUTCDATETIME());
    DECLARE @msg NVARCHAR(400);

    IF @filas IS NULL OR ISJSON(@filas) = 0
        THROW 50400, N'No llegaron filas para cargar.', 1;
    IF @mapeo IS NULL OR ISJSON(@mapeo) = 0
        THROW 50400, N'Falta el mapeo de columnas del Excel.', 1;
    IF @columna_tipo IS NULL
        THROW 50400, N'Indica la columna del tipo de orden.', 1;

    IF @planta_num IS NULL
    BEGIN
        IF (SELECT COUNT(*) FROM planta.Plantas WHERE activa = 1) = 1
            SELECT @planta_num = planta_num FROM planta.Plantas WHERE activa = 1;
        ELSE
            THROW 50400, N'Indica la planta de las ordenes.', 1;
    END
    IF NOT EXISTS (SELECT 1 FROM planta.Plantas WHERE planta_num = @planta_num)
        THROW 50404, N'La planta no existe.', 1;

    -- ---- mapeo: encabezado del Excel -> campo ----
    DECLARE @m TABLE (header NVARCHAR(200) NOT NULL, campo VARCHAR(20) NOT NULL);
    INSERT INTO @m (header, campo)
    SELECT LTRIM(RTRIM(m.[key])), LOWER(LTRIM(RTRIM(CAST(m.value AS NVARCHAR(100)))))
    FROM OPENJSON(@mapeo) m WHERE m.type = 1;
    IF EXISTS (SELECT 1 FROM @m WHERE campo NOT IN ('numero_sap', 'ubicacion', 'equipo', 'fecha_programada', 'fecha_ultima_sap', 'descripcion'))
    BEGIN
        SELECT TOP (1) @msg = CONCAT(N'Campo desconocido en el mapeo: ', campo, N' (columna "', header, N'").')
        FROM @m WHERE campo NOT IN ('numero_sap', 'ubicacion', 'equipo', 'fecha_programada', 'fecha_ultima_sap', 'descripcion') ORDER BY header;
        THROW 50400, @msg, 1;
    END
    IF EXISTS (SELECT 1 FROM @m GROUP BY campo HAVING COUNT(*) > 1)
    BEGIN
        SELECT TOP (1) @msg = CONCAT(N'El campo ', campo, N' esta asignado a mas de una columna del Excel.') FROM @m GROUP BY campo HAVING COUNT(*) > 1 ORDER BY campo;
        THROW 50400, @msg, 1;
    END
    DECLARE @faltan NVARCHAR(300) = (SELECT STRING_AGG(CAST(c.campo AS NVARCHAR(50)), N', ') WITHIN GROUP (ORDER BY c.ord)
                                     FROM (VALUES ('numero_sap', 1), ('equipo', 2), ('fecha_programada', 3), ('fecha_ultima_sap', 4)) c (campo, ord)
                                     WHERE NOT EXISTS (SELECT 1 FROM @m m WHERE m.campo = c.campo));
    IF @faltan IS NOT NULL
    BEGIN
        SET @msg = CONCAT(N'Faltan columnas obligatorias en el mapeo del Excel: ', @faltan, N'.');
        THROW 50400, @msg, 1;
    END

    -- ---- filas del Excel ----
    DECLARE @r TABLE (idx INT NOT NULL PRIMARY KEY, fila INT NOT NULL, json NVARCHAR(MAX) NOT NULL);
    INSERT INTO @r (idx, fila, json)
    SELECT CAST(r.[key] AS INT), ISNULL(TRY_CAST(JSON_VALUE(r.value, '$.fila') AS INT), CAST(r.[key] AS INT) + 1), r.value
    FROM OPENJSON(@filas) r WHERE r.type = 5;
    DECLARE @n INT = (SELECT COUNT(*) FROM @r);
    IF @n = 0
        THROW 50400, N'No llegaron filas para cargar.', 1;
    IF @n > 2000
        THROW 50400, N'Maximo 2000 filas por carga.', 1;

    DECLARE @h TABLE (header NVARCHAR(200) NOT NULL PRIMARY KEY);
    INSERT INTO @h (header) SELECT DISTINCT LTRIM(RTRIM(k.[key])) FROM @r r CROSS APPLY OPENJSON(r.json) k;
    DECLARE @ausentes NVARCHAR(1000) = (SELECT STRING_AGG(CONCAT(N'"', x.header, N'" (', x.campo, N')'), N', ')
                                        FROM (SELECT m.header, m.campo FROM @m m WHERE NOT EXISTS (SELECT 1 FROM @h h WHERE h.header = m.header)
                                              UNION ALL
                                              SELECT @columna_tipo, 'tipo' WHERE NOT EXISTS (SELECT 1 FROM @h WHERE header = @columna_tipo)) x);
    IF @ausentes IS NOT NULL
    BEGIN
        SET @msg = CONCAT(N'Faltan columnas en el archivo: ', @ausentes, N'.');
        THROW 50400, @msg, 1;
    END

    -- Una fila por orden con sus campos
    DECLARE @o TABLE (
        idx          INT NOT NULL PRIMARY KEY,
        fila         INT NOT NULL,
        numero_txt   NVARCHAR(100) NULL,
        ubic_txt     NVARCHAR(200) NULL,
        equipo_txt   NVARCHAR(100) NULL,
        prog_txt     NVARCHAR(50)  NULL,
        ult_txt      NVARCHAR(50)  NULL,
        desc_txt     NVARCHAR(1000) NULL,
        tipo_txt     NVARCHAR(400) NULL,
        numero_sap   VARCHAR(20)   NULL,
        ubicacion_id SMALLINT NULL,
        equipo_num   SMALLINT NULL,
        f_prog       DATE NULL,
        f_ult        DATE NULL,
        especialidad VARCHAR(9)    NULL,
        intervencion_num INT NULL
    );
    INSERT INTO @o (idx, fila, numero_txt, ubic_txt, equipo_txt, prog_txt, ult_txt, desc_txt, tipo_txt)
    SELECT r.idx, r.fila,
           MAX(CASE WHEN m.campo = 'numero_sap' THEN v.val END),
           MAX(CASE WHEN m.campo = 'ubicacion' THEN v.val END),
           MAX(CASE WHEN m.campo = 'equipo' THEN v.val END),
           MAX(CASE WHEN m.campo = 'fecha_programada' THEN v.val END),
           MAX(CASE WHEN m.campo = 'fecha_ultima_sap' THEN v.val END),
           MAX(CASE WHEN m.campo = 'descripcion' THEN v.val END),
           MAX(CASE WHEN LTRIM(RTRIM(k.[key])) COLLATE DATABASE_DEFAULT = @columna_tipo THEN v.val END)
    FROM @r r
    OUTER APPLY OPENJSON(r.json) k
    CROSS APPLY (SELECT NULLIF(LTRIM(RTRIM(REPLACE(CAST(k.value AS NVARCHAR(1000)), NCHAR(160), N' '))), N'') AS val) v
    LEFT JOIN @m m ON m.header = LTRIM(RTRIM(k.[key])) COLLATE DATABASE_DEFAULT
    WHERE k.type IN (1, 2) OR k.[key] IS NULL
    GROUP BY r.idx, r.fila;

    -- ---- columnas obligatorias en cada fila ----
    SELECT TOP (1) @msg = CONCAT(N'Fila ', o.fila, N': falta la columna obligatoria ', x.campo, N' ("', x.header, N'").')
    FROM @o o
    CROSS APPLY (VALUES ('numero_sap', o.numero_txt), ('equipo', o.equipo_txt), ('fecha_programada', o.prog_txt), ('fecha_ultima_sap', o.ult_txt)) c (campo, val)
    CROSS APPLY (SELECT c.campo, (SELECT header FROM @m m WHERE m.campo = c.campo) AS header WHERE c.val IS NULL) x
    ORDER BY o.fila, CASE c.campo WHEN 'numero_sap' THEN 1 WHEN 'equipo' THEN 2 WHEN 'fecha_programada' THEN 3 ELSE 4 END;
    IF @msg IS NOT NULL
        THROW 50400, @msg, 1;

    -- ---- numero SAP ----
    UPDATE @o SET numero_sap = CASE WHEN numero_txt LIKE N'%.0' AND TRY_CAST(LEFT(numero_txt, LEN(numero_txt) - 2) AS BIGINT) IS NOT NULL
                                    THEN LEFT(numero_txt, LEN(numero_txt) - 2) ELSE numero_txt END
    WHERE LEN(numero_txt) <= 22;
    SELECT TOP (1) @msg = CONCAT(N'Fila ', fila, N': numero_sap no valido (maximo 20 caracteres).')
    FROM @o WHERE numero_sap IS NULL OR LEN(numero_sap) > 20 ORDER BY fila;
    IF @msg IS NOT NULL
        THROW 50400, @msg, 1;
    SELECT TOP (1) @msg = CONCAT(N'El numero SAP ', numero_sap, N' esta repetido en el archivo (filas ', MIN(fila), N' y ', MAX(fila), N').')
    FROM @o GROUP BY numero_sap HAVING COUNT(*) > 1 ORDER BY MIN(fila);
    IF @msg IS NOT NULL
        THROW 50409, @msg, 1;
    SELECT TOP (1) @msg = CONCAT(N'El numero SAP ', o.numero_sap, N' ya existe (fila ', o.fila, N').')
    FROM @o o WHERE EXISTS (SELECT 1 FROM mantenimiento.Intervenciones i WHERE i.numero_sap = o.numero_sap) ORDER BY o.fila;
    IF @msg IS NOT NULL
        THROW 50409, @msg, 1;

    -- ---- ubicacion (opcional) -> planta.Ubicaciones (codigo; si no, nombre unico) ----
    UPDATE o SET ubicacion_id = l.ubicacion_id
    FROM @o o JOIN planta.Ubicaciones l ON l.planta_num = @planta_num AND UPPER(l.codigo) = UPPER(o.ubic_txt);
    UPDATE o SET ubicacion_id = (SELECT MIN(l.ubicacion_id) FROM planta.Ubicaciones l WHERE l.planta_num = @planta_num AND UPPER(l.nombre) = UPPER(o.ubic_txt))
    FROM @o o
    WHERE o.ubicacion_id IS NULL
      AND (SELECT COUNT(*) FROM planta.Ubicaciones l WHERE l.planta_num = @planta_num AND UPPER(l.nombre) = UPPER(o.ubic_txt)) = 1;
    -- Una ubicacion vacia o inexistente queda NULL, sin error.

    -- ---- equipo (obligatorio): de la planta por sistema -> seccion (un equipo sin sistema se acepta) y debe ser un CERO ----
    UPDATE o SET equipo_num = e.equipo_num
    FROM @o o
    JOIN planta.Equipos e ON UPPER(e.codigo) = UPPER(o.equipo_txt)
    LEFT JOIN planta.Sistemas sy ON sy.sistema_id = e.sistema_id
    LEFT JOIN planta.Secciones sc ON sc.seccion_id = sy.seccion_id
    WHERE o.equipo_txt IS NOT NULL AND (sc.planta_num = @planta_num OR sc.planta_num IS NULL);
    SELECT TOP (1) @msg = CONCAT(N'Fila ', fila, N': el equipo "', equipo_txt, N'" no existe en la planta.')
    FROM @o WHERE equipo_txt IS NOT NULL AND equipo_num IS NULL ORDER BY fila;
    IF @msg IS NOT NULL
        THROW 50400, @msg, 1;
    SELECT TOP (1) @msg = CONCAT(N'Fila ', o.fila, N': el equipo "', o.equipo_txt, N'" no es un CERO.')
    FROM @o o
    WHERE o.equipo_num IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM planta.Equipos e JOIN planta.TiposEquipo te ON te.tipo_equipo_num = e.tipo_equipo_num
                      WHERE e.equipo_num = o.equipo_num AND te.grupo = 'CERO')
    ORDER BY o.fila;
    IF @msg IS NOT NULL
        THROW 50400, @msg, 1;

    -- ---- fechas: aaaa-mm-dd, dd/mm/aaaa o serie de Excel ----
    UPDATE @o
    SET f_prog = CASE WHEN prog_txt LIKE N'[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]%' THEN TRY_CONVERT(DATE, LEFT(prog_txt, 10), 23)
                      WHEN TRY_CAST(prog_txt AS FLOAT) BETWEEN 20000 AND 80000 THEN DATEADD(DAY, CAST(TRY_CAST(prog_txt AS FLOAT) AS INT), '18991230')
                      ELSE TRY_CONVERT(DATE, LEFT(prog_txt, 10), 103) END,
        f_ult  = CASE WHEN ult_txt IS NULL THEN NULL
                      WHEN ult_txt LIKE N'[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]%' THEN TRY_CONVERT(DATE, LEFT(ult_txt, 10), 23)
                      WHEN TRY_CAST(ult_txt AS FLOAT) BETWEEN 20000 AND 80000 THEN DATEADD(DAY, CAST(TRY_CAST(ult_txt AS FLOAT) AS INT), '18991230')
                      ELSE TRY_CONVERT(DATE, LEFT(ult_txt, 10), 103) END;
    SELECT TOP (1) @msg = CONCAT(N'Fila ', fila, N': fecha_programada "', prog_txt, N'" no valida (dd/mm/aaaa).')
    FROM @o WHERE f_prog IS NULL ORDER BY fila;
    IF @msg IS NOT NULL
        THROW 50400, @msg, 1;
    SELECT TOP (1) @msg = CONCAT(N'Fila ', fila, N': fecha_ultima_sap "', ult_txt, N'" no valida (dd/mm/aaaa).')
    FROM @o WHERE ult_txt IS NOT NULL AND f_ult IS NULL ORDER BY fila;
    IF @msg IS NOT NULL
        THROW 50400, @msg, 1;

    SELECT TOP (1) @msg = CONCAT(N'Fila ', fila, N': fecha_ultima_sap (', CONVERT(NVARCHAR(10), f_ult, 23), N') no puede ser posterior a fecha_programada (', CONVERT(NVARCHAR(10), f_prog, 23), N').')
    FROM @o WHERE f_ult > f_prog ORDER BY fila;
    IF @msg IS NOT NULL
        THROW 50400, @msg, 1;

    -- ---- especialidad: ELECTR / MECAN sin tildes ni mayusculas; las dos o ninguna -> sin clasificar ----
    UPDATE @o
    SET especialidad = CASE WHEN CHARINDEX(N'ELECTR', tipo_txt COLLATE Latin1_General_100_CI_AI) > 0
                                 AND CHARINDEX(N'MECAN', tipo_txt COLLATE Latin1_General_100_CI_AI) = 0 THEN 'ELECTRICA'
                            WHEN CHARINDEX(N'MECAN', tipo_txt COLLATE Latin1_General_100_CI_AI) > 0
                                 AND CHARINDEX(N'ELECTR', tipo_txt COLLATE Latin1_General_100_CI_AI) = 0 THEN 'MECANICA' END
    WHERE tipo_txt IS NOT NULL;
    DECLARE @sin_clasificar INT = (SELECT COUNT(*) FROM @o WHERE especialidad IS NULL);

    DECLARE @huella VARBINARY(32) = ISNULL(@archivo_hash, HASHBYTES('SHA2_256', @filas));
    DECLARE @carga_id INT;

    BEGIN TRANSACTION;

    INSERT INTO mantenimiento.CargasOrdenesMantenimiento (planta_num, estado, filas, sin_clasificar, columna_tipo, archivo_hash, cargado_por, cargado_en)
    VALUES (@planta_num, 'BORRADOR', @n, @sin_clasificar, @columna_tipo, @huella, @actor_id, @ahora);
    SET @carga_id = SCOPE_IDENTITY();

    DECLARE @nuevas TABLE (intervencion_num INT NOT NULL, numero_sap VARCHAR(20) NOT NULL);
    INSERT INTO mantenimiento.Intervenciones
        (equipo_num, tipo_mantenimiento, fecha_inicio, registrado_por, motivo, reinicia_ciclo, es_retroactivo, creado_en,
         clase, numero_sap, estado, ubicacion_id, origen, prioridad, especialidad, carga_id, fecha_programada_sap, fecha_ultima_sap)
    OUTPUT inserted.intervencion_num, inserted.numero_sap INTO @nuevas (intervencion_num, numero_sap)
    SELECT o.equipo_num, CASE WHEN o.especialidad = 'ELECTRICA' THEN 'ELECTRICO' ELSE 'MECANICO' END,
           CAST(o.f_prog AS DATETIME2(3)), @actor_id, ISNULL(LEFT(o.desc_txt, 500), CONCAT(N'Orden SAP ', o.numero_sap)), 0, 0, @ahora,
           'PREVENTIVO', o.numero_sap, 'ABIERTA', o.ubicacion_id, 'ARCHIVO', 'NORMAL', o.especialidad, @carga_id, o.f_prog, o.f_ult
    FROM @o o ORDER BY o.fila;
    UPDATE o SET intervencion_num = n.intervencion_num FROM @o o JOIN @nuevas n ON n.numero_sap = o.numero_sap;

    DECLARE @despues NVARCHAR(MAX) = (SELECT @carga_id AS carga_id, @n AS filas, @sin_clasificar AS sin_clasificar, @columna_tipo AS columna_tipo
                                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @motivo NVARCHAR(300) = CONCAT(@n, N' ordenes cargadas en borrador; ', @sin_clasificar, N' sin clasificar.');
    DECLARE @id_txt NVARCHAR(100) = CAST(@carga_id AS NVARCHAR(100));
    EXEC seguridad.auditar @actor_id, @username, @contexto, @acc, 'CargasOrdenesMant', @id_txt, NULL, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT c.carga_id, c.planta_num, c.estado, c.filas, c.sin_clasificar, c.columna_tipo, c.archivo_hash, c.cargado_por, c.cargado_en
    FROM mantenimiento.CargasOrdenesMantenimiento c WHERE c.carga_id = @carga_id;
    SELECT o.fila, o.intervencion_num, o.numero_sap, o.especialidad, 'ABIERTA' AS estado, o.ubic_txt AS ubicacion, o.ubicacion_id,
           o.equipo_txt AS equipo, o.equipo_num, o.f_prog AS fecha_programada, o.f_ult AS fecha_ultima_sap, o.desc_txt AS descripcion,
           o.tipo_txt AS tipo_texto
    FROM @o o ORDER BY o.fila;
END
GO
