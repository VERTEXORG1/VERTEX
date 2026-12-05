SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- V017__plantas_lineas_jerarquia_multiplanta.sql
-- F07 S2 (F05): jerarquia planta -> area -> linea -> (tramo) -> caja -> toma, multiplanta (06/12/2026).
-- Fuente: docs/modelo_de_datos_y_plan_del_proyecto/F05_basedatos_diccionario_y_migraciones/migraciones_en_papel.md (V017).
--
--   NUEVAS     dbo.CatalogosValores   listas cortas ampliables sin migracion (LADO_PLANTA, TIPO_LUGAR, ...)
--              dbo.TramosLinea        tramos de correa por linea (solo estructura; se llenan en el minado)
--              dbo.PuntosAcceso       puntos de acceso Wi-Fi (AP-1, AP-2)
--   ALTERADAS  dbo.Plantas            planta_num, ciudad, zona_horaria, moneda, opera_24_7; codigo CI-BOG -> CI-CUC
--              dbo.Areas              UQ (planta_id, codigo), tiene_totalizador; semilla de las 8 areas (decision 83)
--              dbo.Lineas             planta_id, numero, lado, centro_costo, linea_num; semilla L1..L6
--              dbo.CajasInversores    linea_id, caja_num, guardamotor_riel, tramo_id; sin tope de posicion
--              dbo.Tomas              toma_num; sin tope de numero
--              dbo.Nodos              nodo_num, tipo (CAJA/PILOTO/RECEPTOR_BANCO), ultimo_contacto, dispositivo_id NOT NULL + UQ
--              dbo.Dispositivos       tipo 'NODO'; un Dispositivo NODO por cada nodo sin enlace
--              dbo.ProduccionLotes    linea_id (sin tope 1..6)
--              dbo.GraficasMensuales  linea_id (sin tope 1..6), PK (mes, linea_id)
--
-- Notas:
--   * CajasInversores.linea (TINYINT) y ProduccionLotes.linea / GraficasMensuales.linea se CONSERVAN como copia
--     de Lineas.numero para los procedimientos actuales (diccionario, seccion 2).
--   * Archivo solo ASCII: sqlcmd -i sin -f 65001 estropea los acentos; los pocos nombres con acento se arman con NCHAR().
--   * NO se siembran los 120 tramos (T01..T20 por linea): son datos supuestos de la demo y los llena el minado.
--   * Procedimientos afectados (se adaptan en la etapa de R__): sp_vx_distribucion_obtener, sp_vx_arbol_obtener,
--     sp_vx_equipos_listar, sp_vx_compilacion_datos, sp_vx_compilaciones_listar, sp_vx_produccion_programa_cargar
--     (este inserta ProduccionLotes sin linea_id: queda NOT NULL), sp_vx_nodo_registrar_editar (crea Dispositivo NODO);
--     nuevos sp_vx_planta_guardar, sp_vx_linea_guardar, sp_vx_tramo_guardar, sp_vx_caja_guardar, sp_vx_catalogo_valor_guardar.
-- Idempotente (IF OBJECT_ID / IF COL_LENGTH / WHERE NOT EXISTS). Fila de schema_migrations: la inserta el instalador.
-- Revertir: database/scripts/15_revertir_V017.sql
-- Aplica a: VERTEX_DEMO, VERTEX_REAL y VERTEX_PRUEBA
-- ============================================================

SET NOCOUNT ON;
GO

-- ------------------------------------------------------------
-- 1. CatalogosValores (primero: Lineas y PuntosAcceso apuntan aqui)
-- ------------------------------------------------------------
IF OBJECT_ID('dbo.CatalogosValores', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.CatalogosValores (
        valor_id SMALLINT      IDENTITY(1, 1) NOT NULL CONSTRAINT PK_CatVal PRIMARY KEY,
        catalogo VARCHAR(30)   NOT NULL,
        codigo   VARCHAR(30)   NOT NULL,
        nombre   NVARCHAR(100) NOT NULL,
        orden    SMALLINT      NOT NULL CONSTRAINT DF_CatVal_orden   DEFAULT 0,
        activo   BIT           NOT NULL CONSTRAINT DF_CatVal_activo  DEFAULT 1,
        CONSTRAINT UQ_CatVal UNIQUE (catalogo, codigo)
    );
    PRINT '++ Tabla CatalogosValores creada.';
END
GO

INSERT INTO dbo.CatalogosValores (catalogo, codigo, nombre, orden)
SELECT v.catalogo, v.codigo, v.nombre, v.orden
FROM (VALUES
    ('LADO_PLANTA',      'MECANICO',            N'Lado del banco mecanico',                1),
    ('LADO_PLANTA',      'OPUESTO',             N'Lado opuesto al banco mecanico',         2),
    ('TIPO_LUGAR',       'PLANTA',              N'Planta',                                 1),
    ('TIPO_LUGAR',       'AREA_LINEAS',         N'Area de lineas',                         2),
    ('TIPO_LUGAR',       'LINEA',               N'Linea',                                  3),
    ('TIPO_LUGAR',       'FUERA_DE_LINEA',      N'Fuera de linea',                         4),
    ('TIPO_LUGAR',       'BANCO',               N'Banco mecanico',                         5),
    ('TIPO_LUGAR',       'DISPONIBLES',         N'Disponibles',                            6),
    ('TIPO_LUGAR',       'BODEGA',              N'Bodega',                                 7),
    ('TIPO_LUGAR',       'LAVADO',              N'Lavado',                                 8),
    ('ESPECIALIDAD',     'MECANICO',            N'Mecanico',                               1),
    ('ESPECIALIDAD',     'ELECTRICO',           N'Electrico',                              2),
    ('ROL_PERSONAL',     'TECNICO',             N'Tecnico',                                1),
    ('ROL_PERSONAL',     'SUPERVISOR',          N'Supervisor',                             2),
    ('ROL_PERSONAL',     'INGENIERO',           N'Ingeniero',                              3),
    ('MOTIVO_OPERARIO',  'VISCOSIDAD',          N'Viscosidad (alarma del postdata)',       1),
    ('MOTIVO_OPERARIO',  'GRAMAJE',             N'Gramaje',                                2),
    ('MOTIVO_OPERARIO',  'CAMBIO_PRODUCTO',     N'Cambio de producto',                     3),
    ('MOTIVO_OPERARIO',  'OTRO',                N'Otro',                                   4),
    ('CONCEPTO_COSTO',   'HORA_TECNICO',        N'Hora de tecnico',                        1),
    ('CONCEPTO_COSTO',   'HORA_LINEA_PARADA',   N'Hora de linea parada',                   2),
    ('FRANJA_TARIFA',    'UNICA',               N'Tarifa unica',                           1),
    ('FRANJA_TARIFA',    'PUNTA',               N'Punta',                                  2),
    ('FRANJA_TARIFA',    'FUERA_PUNTA',         N'Fuera de punta',                         3),
    ('CALIDAD_PRODUCTO', 'PRIMERA',             N'Primera',                                1),
    ('CALIDAD_PRODUCTO', 'SEGUNDA',             N'Segunda',                                2),
    ('CALIDAD_PRODUCTO', 'TERCERA',             N'Tercera',                                3),
    ('ADVERTENCIA',      'POSIBLE_SEDIMENTACION', N'Posible sedimentacion',                1),
    ('ADVERTENCIA',      'PICO_VOLTAJE',        N'Pico de voltaje',                        2),
    ('ADVERTENCIA',      'RECALENTAMIENTO',     N'Recalentamiento',                        3),
    ('ADVERTENCIA',      'SOBRECORRIENTE',      N'Sobrecorriente',                         4),
    ('ORIGEN_FRECUENCIA','TECLADO_INVERSOR',    N'Teclado del inversor (operario)',        1),
    ('ORIGEN_FRECUENCIA','PLC_POSTDATA',        N'PLC del postdata',                       2),
    ('ORIGEN_FRECUENCIA','DESCONOCIDO',         N'Desconocido',                            3)
) AS v (catalogo, codigo, nombre, orden)
WHERE NOT EXISTS (SELECT 1 FROM dbo.CatalogosValores c WHERE c.catalogo = v.catalogo AND c.codigo = v.codigo);
GO

-- ------------------------------------------------------------
-- 2. Plantas: columnas nuevas
-- ------------------------------------------------------------
IF COL_LENGTH('dbo.Plantas', 'planta_num') IS NULL
    ALTER TABLE dbo.Plantas ADD planta_num TINYINT IDENTITY(1, 1) NOT NULL CONSTRAINT UQ_Plantas_num UNIQUE;
GO
IF COL_LENGTH('dbo.Plantas', 'ciudad') IS NULL
    ALTER TABLE dbo.Plantas ADD ciudad NVARCHAR(80) NULL;
GO
IF COL_LENGTH('dbo.Plantas', 'zona_horaria') IS NULL
    ALTER TABLE dbo.Plantas ADD zona_horaria VARCHAR(40) NOT NULL CONSTRAINT DF_Plantas_tz DEFAULT 'America/Bogota';
GO
IF COL_LENGTH('dbo.Plantas', 'moneda') IS NULL
    ALTER TABLE dbo.Plantas ADD moneda CHAR(3) NOT NULL CONSTRAINT DF_Plantas_moneda DEFAULT 'COP';
GO
IF COL_LENGTH('dbo.Plantas', 'opera_24_7') IS NULL
    ALTER TABLE dbo.Plantas ADD opera_24_7 BIT NOT NULL CONSTRAINT DF_Plantas_247 DEFAULT 1;
GO

-- Semilla: la planta CI-BOG (Bogota) pasa a CI-CUC (Cucuta), decision 94. Si no hay ninguna planta, se crea con el mismo
-- id del seed de referencia (01_reference_data.sql) para que ese MERGE no la duplique.
DECLARE @pl     UNIQUEIDENTIFIER = (SELECT TOP (1) planta_id FROM dbo.Plantas
                                    WHERE codigo IN ('CI-CUC', 'CI-BOG')
                                    ORDER BY CASE codigo WHEN 'CI-CUC' THEN 0 ELSE 1 END);
DECLARE @nombre NVARCHAR(100)    = N'Cer' + NCHAR(225) + N'mica Italia - C' + NCHAR(250) + N'cuta';
DECLARE @ciudad NVARCHAR(80)     = N'C' + NCHAR(250) + N'cuta';
IF @pl IS NULL
BEGIN
    IF NOT EXISTS (SELECT 1 FROM dbo.Plantas)
    BEGIN
        INSERT INTO dbo.Plantas (planta_id, codigo, nombre, descripcion, ciudad)
        VALUES ('AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA', 'CI-CUC', @nombre, N'Planta principal', @ciudad);
        PRINT '++ Planta CI-CUC creada.';
    END
END
ELSE
BEGIN
    UPDATE dbo.Plantas
    SET nombre = CASE WHEN codigo = 'CI-BOG' THEN @nombre ELSE nombre END,
        ciudad = ISNULL(ciudad, @ciudad),
        codigo = 'CI-CUC'
    WHERE planta_id = @pl;
END
GO

-- ------------------------------------------------------------
-- 3. Areas: UQ por planta, tiene_totalizador, activo
-- ------------------------------------------------------------
IF OBJECT_ID(N'dbo.UQ_Areas_codigo') IS NOT NULL
    ALTER TABLE dbo.Areas DROP CONSTRAINT UQ_Areas_codigo;
GO
IF OBJECT_ID(N'dbo.UQ_Areas_planta_codigo') IS NULL
    ALTER TABLE dbo.Areas ADD CONSTRAINT UQ_Areas_planta_codigo UNIQUE (planta_id, codigo);
GO
IF COL_LENGTH('dbo.Areas', 'tiene_totalizador') IS NULL
    ALTER TABLE dbo.Areas ADD tiene_totalizador BIT NOT NULL CONSTRAINT DF_Areas_totalizador DEFAULT 1;
GO
-- Areas.activo ya existe desde V002 (el papel lo pide "con IF COL_LENGTH"): no se agrega ni se quita.
IF COL_LENGTH('dbo.Areas', 'activo') IS NULL
    ALTER TABLE dbo.Areas ADD activo BIT NOT NULL CONSTRAINT DF_Areas_activo DEFAULT 1;
GO

-- Semilla de areas (decision 83): PASTA, ESMALTE, PRENSAS, LINEAS, HORNOS, SELECCION_EMPAQUE, SEMIELABORADOS, MANTENIMIENTO.
-- Nada se borra (regla 20/80): SEL_AUTO se renombra, EMPACADO y TRANSPORTE se marcan inactivas.
DECLARE @pl UNIQUEIDENTIFIER = (SELECT planta_id FROM dbo.Plantas WHERE codigo = 'CI-CUC');
IF @pl IS NOT NULL
BEGIN
    DECLARE @sel NVARCHAR(100) = N'Selecci' + NCHAR(243) + N'n y Empaque';

    UPDATE dbo.Areas
    SET codigo = 'SELECCION_EMPAQUE', nombre = @sel,
        descripcion = N'Clasificacion automatica, seleccion y empaque (una sola area)'
    WHERE planta_id = @pl AND codigo = 'SEL_AUTO'
      AND NOT EXISTS (SELECT 1 FROM dbo.Areas x WHERE x.planta_id = @pl AND x.codigo = 'SELECCION_EMPAQUE');

    -- Los ids fijos son los del seed de referencia, para que ese MERGE (por area_id) no duplique areas.
    INSERT INTO dbo.Areas (area_id, planta_id, codigo, nombre, descripcion)
    SELECT CAST(v.id AS UNIQUEIDENTIFIER), @pl, v.codigo, v.nombre, v.descripcion
    FROM (VALUES
        ('22222222-2222-2222-2222-222222222201', 'LINEAS',            N'L' + NCHAR(237) + N'neas de Esmaltado',       N'Area de aplicacion de esmalte CERO'),
        ('22222222-2222-2222-2222-222222222202', 'ESMALTE',           N'Preparaci' + NCHAR(243) + N'n de Esmalte',    N'Mezcla y preparacion de esmaltes'),
        ('22222222-2222-2222-2222-222222222203', 'PASTA',             N'Preparaci' + NCHAR(243) + N'n de Pasta',      N'Molienda y preparacion de pasta ceramica'),
        ('22222222-2222-2222-2222-222222222204', 'PRENSAS',           N'Prensas',                                     N'Prensado de piezas'),
        ('22222222-2222-2222-2222-222222222205', 'HORNOS',            N'Hornos',                                      N'Coccion de ceramica'),
        ('22222222-2222-2222-2222-222222222206', 'SELECCION_EMPAQUE', @sel,                                           N'Clasificacion automatica, seleccion y empaque (una sola area)')
    ) AS v (id, codigo, nombre, descripcion)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.Areas a WHERE a.planta_id = @pl AND a.codigo = v.codigo)
      AND NOT EXISTS (SELECT 1 FROM dbo.Areas a WHERE a.area_id = CAST(v.id AS UNIQUEIDENTIFIER));

    IF NOT EXISTS (SELECT 1 FROM dbo.Areas WHERE planta_id = @pl AND codigo = 'SEMIELABORADOS')
        INSERT INTO dbo.Areas (planta_id, codigo, nombre, descripcion)
        VALUES (@pl, 'SEMIELABORADOS', N'Semielaborados', N'Productos semielaborados (nueva, decision 83)');

    IF NOT EXISTS (SELECT 1 FROM dbo.Areas WHERE planta_id = @pl AND codigo = 'MANTENIMIENTO')
        INSERT INTO dbo.Areas (planta_id, codigo, nombre, descripcion)
        VALUES (@pl, 'MANTENIMIENTO', N'Mantenimiento', N'Banco mecanico');

    UPDATE dbo.Areas SET activo = 0 WHERE planta_id = @pl AND codigo IN ('EMPACADO', 'TRANSPORTE') AND activo = 1;
END
GO

-- ------------------------------------------------------------
-- 4. Lineas: columnas nuevas
-- ------------------------------------------------------------
IF COL_LENGTH('dbo.Lineas', 'planta_id') IS NULL
    ALTER TABLE dbo.Lineas ADD planta_id UNIQUEIDENTIFIER NULL CONSTRAINT FK_Lineas_planta REFERENCES dbo.Plantas (planta_id);
GO
IF COL_LENGTH('dbo.Lineas', 'numero') IS NULL
    ALTER TABLE dbo.Lineas ADD numero TINYINT NULL;
GO
IF COL_LENGTH('dbo.Lineas', 'lado_valor_id') IS NULL
    ALTER TABLE dbo.Lineas ADD lado_valor_id SMALLINT NULL CONSTRAINT FK_Lineas_lado REFERENCES dbo.CatalogosValores (valor_id);
GO
IF COL_LENGTH('dbo.Lineas', 'centro_costo') IS NULL
    ALTER TABLE dbo.Lineas ADD centro_costo VARCHAR(20) NULL;
GO
IF COL_LENGTH('dbo.Lineas', 'linea_num') IS NULL
    ALTER TABLE dbo.Lineas ADD linea_num SMALLINT IDENTITY(1, 1) NOT NULL CONSTRAINT UQ_Lineas_num UNIQUE;
GO

-- Semilla: 6 lineas (L1..L6) en el area LINEAS; lado MECANICO para L1, L2 y L6, OPUESTO para L3, L4 y L5.
DECLARE @pl    UNIQUEIDENTIFIER = (SELECT planta_id FROM dbo.Plantas WHERE codigo = 'CI-CUC');
DECLARE @area  UNIQUEIDENTIFIER = (SELECT area_id FROM dbo.Areas WHERE planta_id = @pl AND codigo = 'LINEAS');
DECLARE @lin   NVARCHAR(10)     = N'L' + NCHAR(237) + N'nea ';
IF @pl IS NOT NULL AND @area IS NOT NULL
BEGIN
    -- filas que ya existieran sin planta, numero o area
    UPDATE dbo.Lineas SET planta_id = @pl WHERE planta_id IS NULL;
    UPDATE dbo.Lineas SET area_id = @area WHERE area_id IS NULL;
    WITH sin_numero AS (
        SELECT linea_id, ROW_NUMBER() OVER (PARTITION BY planta_id ORDER BY codigo) AS rn
        FROM dbo.Lineas WHERE numero IS NULL
    )
    UPDATE l SET numero = s.rn FROM dbo.Lineas l JOIN sin_numero s ON s.linea_id = l.linea_id;

    INSERT INTO dbo.Lineas (area_id, planta_id, codigo, nombre, numero, lado_valor_id)
    SELECT @area, @pl, 'L' + CAST(v.n AS VARCHAR(2)), @lin + CAST(v.n AS NVARCHAR(2)), v.n, c.valor_id
    FROM (VALUES (1, 'MECANICO'), (2, 'MECANICO'), (3, 'OPUESTO'), (4, 'OPUESTO'), (5, 'OPUESTO'), (6, 'MECANICO')) AS v (n, lado)
    JOIN dbo.CatalogosValores c ON c.catalogo = 'LADO_PLANTA' AND c.codigo = v.lado
    WHERE NOT EXISTS (SELECT 1 FROM dbo.Lineas l WHERE l.planta_id = @pl AND l.numero = v.n);
END
GO

IF EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('dbo.Lineas') AND name = 'planta_id' AND is_nullable = 1)
   AND NOT EXISTS (SELECT 1 FROM dbo.Lineas WHERE planta_id IS NULL)
    ALTER TABLE dbo.Lineas ALTER COLUMN planta_id UNIQUEIDENTIFIER NOT NULL;
GO
IF EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('dbo.Lineas') AND name = 'numero' AND is_nullable = 1)
   AND NOT EXISTS (SELECT 1 FROM dbo.Lineas WHERE numero IS NULL)
    ALTER TABLE dbo.Lineas ALTER COLUMN numero TINYINT NOT NULL;
GO
IF EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('dbo.Lineas') AND name = 'area_id' AND is_nullable = 1)
   AND NOT EXISTS (SELECT 1 FROM dbo.Lineas WHERE area_id IS NULL)
    ALTER TABLE dbo.Lineas ALTER COLUMN area_id UNIQUEIDENTIFIER NOT NULL;
GO

IF OBJECT_ID(N'dbo.UQ_Lineas_codigo') IS NOT NULL
    ALTER TABLE dbo.Lineas DROP CONSTRAINT UQ_Lineas_codigo;
GO
IF OBJECT_ID(N'dbo.UQ_Lineas_planta_numero') IS NULL
    ALTER TABLE dbo.Lineas ADD CONSTRAINT UQ_Lineas_planta_numero UNIQUE (planta_id, numero);
GO
IF OBJECT_ID(N'dbo.UQ_Lineas_planta_codigo') IS NULL
    ALTER TABLE dbo.Lineas ADD CONSTRAINT UQ_Lineas_planta_codigo UNIQUE (planta_id, codigo);
GO
IF OBJECT_ID(N'dbo.CK_Lineas_numero') IS NULL
    ALTER TABLE dbo.Lineas ADD CONSTRAINT CK_Lineas_numero CHECK (numero > 0);
GO

-- ------------------------------------------------------------
-- 5. TramosLinea (solo estructura: los 120 tramos de la demo los llena el minado)
-- ------------------------------------------------------------
IF OBJECT_ID('dbo.TramosLinea', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.TramosLinea (
        tramo_id  INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_Tramos PRIMARY KEY,
        linea_id  UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_Tramos_linea REFERENCES dbo.Lineas (linea_id),
        codigo    VARCHAR(20)   NOT NULL,
        nombre    NVARCHAR(100) NOT NULL,
        orden     SMALLINT      NOT NULL CONSTRAINT CK_Tramos_orden CHECK (orden > 0),
        proceso   NVARCHAR(60)  NULL,
        longitud_m DECIMAL(7, 2) NULL,
        activo    BIT           NOT NULL CONSTRAINT DF_Tramos_activo DEFAULT 1,
        velocidad_nominal_m_min DECIMAL(6, 2) NULL,   -- velocidad fija del tramo (sin lecturas hasta que haya captura de tramos)
        m_min_por_hz            DECIMAL(8, 4) NULL,   -- m/min por cada Hz del inversor = velocidad_nominal_m_min / 60
        CONSTRAINT UQ_Tramos_codigo UNIQUE (linea_id, codigo),
        CONSTRAINT UQ_Tramos_orden  UNIQUE (linea_id, orden)
    );
    PRINT '++ Tabla TramosLinea creada.';
END
GO

-- ------------------------------------------------------------
-- 6. PuntosAcceso (C3-13)
-- [S2] El papel (ap_id SMALLINT, bssid CHAR(12)) y el diccionario (punto_id INT, bssid BINARY(6)) difieren; se sigue el SQL del papel.
-- ------------------------------------------------------------
IF OBJECT_ID('dbo.PuntosAcceso', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.PuntosAcceso (
        ap_id        SMALLINT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_PuntosAcceso PRIMARY KEY,
        planta_id    UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_PuntosAcceso_planta REFERENCES dbo.Plantas (planta_id),
        nombre       VARCHAR(20)   NOT NULL,                                   -- AP-1, AP-2
        bssid        CHAR(12)      NULL,
        lado_valor_id SMALLINT     NULL CONSTRAINT FK_PuntosAcceso_lado REFERENCES dbo.CatalogosValores (valor_id),   -- LADO_PLANTA
        referencia   NVARCHAR(200) NULL,
        activo       BIT           NOT NULL CONSTRAINT DF_PuntosAcceso_activo DEFAULT 1,
        CONSTRAINT UQ_PuntosAcceso UNIQUE (planta_id, nombre)
    );
    PRINT '++ Tabla PuntosAcceso creada.';
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_PuntosAcceso_bssid' AND object_id = OBJECT_ID('dbo.PuntosAcceso'))
    CREATE UNIQUE INDEX UX_PuntosAcceso_bssid ON dbo.PuntosAcceso (bssid) WHERE bssid IS NOT NULL;
GO

-- Semilla: AP-1 (lado de L1, L2 y L6) y AP-2 (lado de L3, L4 y L5); el bssid real lo informa el nodo despues.
DECLARE @pl UNIQUEIDENTIFIER = (SELECT planta_id FROM dbo.Plantas WHERE codigo = 'CI-CUC');
IF @pl IS NOT NULL
    INSERT INTO dbo.PuntosAcceso (planta_id, nombre, lado_valor_id, referencia)
    SELECT @pl, v.nombre, c.valor_id, v.referencia
    FROM (VALUES
        ('AP-1', 'MECANICO', N'Lado de las lineas L1, L2 y L6'),
        ('AP-2', 'OPUESTO',  N'Lado de las lineas L3, L4 y L5')
    ) AS v (nombre, lado, referencia)
    JOIN dbo.CatalogosValores c ON c.catalogo = 'LADO_PLANTA' AND c.codigo = v.lado
    WHERE NOT EXISTS (SELECT 1 FROM dbo.PuntosAcceso p WHERE p.planta_id = @pl AND p.nombre = v.nombre);
GO

-- ------------------------------------------------------------
-- 7. CajasInversores: linea_id, caja_num, guardamotor_riel, tramo_id; sin tope de posicion
-- ------------------------------------------------------------
IF COL_LENGTH('dbo.CajasInversores', 'linea_id') IS NULL
    ALTER TABLE dbo.CajasInversores ADD linea_id UNIQUEIDENTIFIER NULL CONSTRAINT FK_Cajas_linea REFERENCES dbo.Lineas (linea_id);
GO
IF COL_LENGTH('dbo.CajasInversores', 'caja_num') IS NULL
    ALTER TABLE dbo.CajasInversores ADD caja_num SMALLINT IDENTITY(1, 1) NOT NULL CONSTRAINT UQ_Cajas_num UNIQUE;
GO
IF COL_LENGTH('dbo.CajasInversores', 'guardamotor_riel') IS NULL
    ALTER TABLE dbo.CajasInversores ADD guardamotor_riel NVARCHAR(40) NULL;
GO
IF COL_LENGTH('dbo.CajasInversores', 'tramo_id') IS NULL
    ALTER TABLE dbo.CajasInversores ADD tramo_id INT NULL CONSTRAINT FK_Cajas_tramo REFERENCES dbo.TramosLinea (tramo_id);
GO

-- relleno de linea_id desde linea (TINYINT = Lineas.numero)
UPDATE c SET linea_id = l.linea_id
FROM dbo.CajasInversores c
JOIN dbo.Lineas l  ON l.numero = c.linea
JOIN dbo.Plantas p ON p.planta_id = l.planta_id AND p.codigo = 'CI-CUC'
WHERE c.linea_id IS NULL;
GO
IF EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('dbo.CajasInversores') AND name = 'linea_id' AND is_nullable = 1)
   AND NOT EXISTS (SELECT 1 FROM dbo.CajasInversores WHERE linea_id IS NULL)
    ALTER TABLE dbo.CajasInversores ALTER COLUMN linea_id UNIQUEIDENTIFIER NOT NULL;
GO

-- V012 fijaba 1..6 lineas y 1..10 posiciones: se quitan los topes (el CK de posicion se recrea sin tope).
IF OBJECT_ID(N'dbo.CK_Cajas_linea') IS NOT NULL
    ALTER TABLE dbo.CajasInversores DROP CONSTRAINT CK_Cajas_linea;
GO
IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_Cajas_posicion' AND parent_object_id = OBJECT_ID('dbo.CajasInversores')
           AND definition LIKE '%(10)%')
    ALTER TABLE dbo.CajasInversores DROP CONSTRAINT CK_Cajas_posicion;
GO
IF OBJECT_ID(N'dbo.UQ_Cajas_linea_posicion') IS NOT NULL
    ALTER TABLE dbo.CajasInversores DROP CONSTRAINT UQ_Cajas_linea_posicion;
GO
IF OBJECT_ID(N'dbo.UQ_Cajas_codigo') IS NOT NULL
    ALTER TABLE dbo.CajasInversores DROP CONSTRAINT UQ_Cajas_codigo;
GO
IF OBJECT_ID(N'dbo.UQ_Cajas_linea_pos') IS NULL
    ALTER TABLE dbo.CajasInversores ADD CONSTRAINT UQ_Cajas_linea_pos UNIQUE (linea_id, posicion);
GO
IF OBJECT_ID(N'dbo.UQ_Cajas_linea_codigo') IS NULL
    ALTER TABLE dbo.CajasInversores ADD CONSTRAINT UQ_Cajas_linea_codigo UNIQUE (linea_id, codigo);
GO
IF OBJECT_ID(N'dbo.CK_Cajas_posicion') IS NULL
    ALTER TABLE dbo.CajasInversores ADD CONSTRAINT CK_Cajas_posicion CHECK (posicion > 0);
GO

-- ------------------------------------------------------------
-- 8. Tomas: toma_num; sin tope de numero
-- ------------------------------------------------------------
IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_Tomas_numero' AND parent_object_id = OBJECT_ID('dbo.Tomas')
           AND definition LIKE '%(8)%')
    ALTER TABLE dbo.Tomas DROP CONSTRAINT CK_Tomas_numero;
GO
IF OBJECT_ID(N'dbo.CK_Tomas_numero') IS NULL
    ALTER TABLE dbo.Tomas ADD CONSTRAINT CK_Tomas_numero CHECK (numero > 0);
GO
IF COL_LENGTH('dbo.Tomas', 'toma_num') IS NULL
    ALTER TABLE dbo.Tomas ADD toma_num SMALLINT IDENTITY(1, 1) NOT NULL CONSTRAINT UQ_Tomas_num UNIQUE;
GO

-- ------------------------------------------------------------
-- 9. Nodos y Dispositivos: una sola identidad para el ESP32
-- ------------------------------------------------------------
IF COL_LENGTH('dbo.Nodos', 'nodo_num') IS NULL
    ALTER TABLE dbo.Nodos ADD nodo_num SMALLINT IDENTITY(1, 1) NOT NULL CONSTRAINT UQ_Nodos_num UNIQUE;
GO
IF COL_LENGTH('dbo.Nodos', 'tipo') IS NULL
    ALTER TABLE dbo.Nodos ADD tipo VARCHAR(14) NOT NULL CONSTRAINT DF_Nodos_tipo DEFAULT 'CAJA'
        CONSTRAINT CK_Nodos_tipo CHECK (tipo IN ('CAJA', 'PILOTO', 'RECEPTOR_BANCO'));   -- RECEPTOR_BANCO: receptor del banco mecanico, sin caja (05/12)
GO
IF COL_LENGTH('dbo.Nodos', 'ultimo_contacto') IS NULL
    ALTER TABLE dbo.Nodos ADD ultimo_contacto DATETIME2(3) NULL;
GO

IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_Disp_tipo' AND parent_object_id = OBJECT_ID('dbo.Dispositivos')
           AND definition NOT LIKE '%NODO%')
    ALTER TABLE dbo.Dispositivos DROP CONSTRAINT CK_Disp_tipo;
GO
IF OBJECT_ID(N'dbo.CK_Disp_tipo') IS NULL
    ALTER TABLE dbo.Dispositivos ADD CONSTRAINT CK_Disp_tipo CHECK (tipo IN ('SIMULADOR', 'GATEWAY', 'PLC', 'SENSOR_STANDALONE', 'NODO'));
GO

-- Un Dispositivo NODO por cada nodo sin enlace (codigo NODO-<mac>), y luego dispositivo_id NOT NULL + UNIQUE.
INSERT INTO dbo.Dispositivos (codigo, nombre, descripcion, tipo)
SELECT 'NODO-' + n.mac, n.nombre, N'Nodo ESP32 de caja (identidad unica, V017)', 'NODO'
FROM dbo.Nodos n
WHERE n.dispositivo_id IS NULL
  AND NOT EXISTS (SELECT 1 FROM dbo.Dispositivos d WHERE d.codigo = 'NODO-' + n.mac);
GO
UPDATE n SET dispositivo_id = d.dispositivo_id
FROM dbo.Nodos n
JOIN dbo.Dispositivos d ON d.codigo = 'NODO-' + n.mac
WHERE n.dispositivo_id IS NULL;
GO
IF EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('dbo.Nodos') AND name = 'dispositivo_id' AND is_nullable = 1)
   AND NOT EXISTS (SELECT 1 FROM dbo.Nodos WHERE dispositivo_id IS NULL)
    ALTER TABLE dbo.Nodos ALTER COLUMN dispositivo_id UNIQUEIDENTIFIER NOT NULL;
GO
IF OBJECT_ID(N'dbo.UQ_Nodos_dispositivo') IS NULL
    ALTER TABLE dbo.Nodos ADD CONSTRAINT UQ_Nodos_dispositivo UNIQUE (dispositivo_id);
GO

-- ------------------------------------------------------------
-- 10. ProduccionLotes y GraficasMensuales: linea_id, sin tope 1..6
-- ------------------------------------------------------------
IF COL_LENGTH('dbo.ProduccionLotes', 'linea_id') IS NULL
    ALTER TABLE dbo.ProduccionLotes ADD linea_id UNIQUEIDENTIFIER NULL CONSTRAINT FK_ProdLotes_linea REFERENCES dbo.Lineas (linea_id);
GO
IF COL_LENGTH('dbo.GraficasMensuales', 'linea_id') IS NULL
    ALTER TABLE dbo.GraficasMensuales ADD linea_id UNIQUEIDENTIFIER NULL CONSTRAINT FK_GrafMens_linea REFERENCES dbo.Lineas (linea_id);
GO

UPDATE x SET linea_id = l.linea_id
FROM dbo.ProduccionLotes x
JOIN dbo.Lineas l  ON l.numero = x.linea
JOIN dbo.Plantas p ON p.planta_id = l.planta_id AND p.codigo = 'CI-CUC'
WHERE x.linea_id IS NULL;
GO
UPDATE x SET linea_id = l.linea_id
FROM dbo.GraficasMensuales x
JOIN dbo.Lineas l  ON l.numero = x.linea
JOIN dbo.Plantas p ON p.planta_id = l.planta_id AND p.codigo = 'CI-CUC'
WHERE x.linea_id IS NULL;
GO

IF EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('dbo.ProduccionLotes') AND name = 'linea_id' AND is_nullable = 1)
   AND NOT EXISTS (SELECT 1 FROM dbo.ProduccionLotes WHERE linea_id IS NULL)
    ALTER TABLE dbo.ProduccionLotes ALTER COLUMN linea_id UNIQUEIDENTIFIER NOT NULL;
GO
IF EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('dbo.GraficasMensuales') AND name = 'linea_id' AND is_nullable = 1)
   AND NOT EXISTS (SELECT 1 FROM dbo.GraficasMensuales WHERE linea_id IS NULL)
    ALTER TABLE dbo.GraficasMensuales ALTER COLUMN linea_id UNIQUEIDENTIFIER NOT NULL;
GO

IF OBJECT_ID(N'dbo.CK_ProdLotes_linea') IS NOT NULL
    ALTER TABLE dbo.ProduccionLotes DROP CONSTRAINT CK_ProdLotes_linea;
GO
IF OBJECT_ID(N'dbo.CK_GrafMensuales_linea') IS NOT NULL
    ALTER TABLE dbo.GraficasMensuales DROP CONSTRAINT CK_GrafMensuales_linea;
GO

-- indices por linea pasan a linea_id (se recrean solo si todavia estan sobre la columna "linea")
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_ProdLotes_en_proceso' AND object_id = OBJECT_ID('dbo.ProduccionLotes'))
   AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic
                   WHERE ic.object_id = OBJECT_ID('dbo.ProduccionLotes')
                     AND ic.index_id = (SELECT index_id FROM sys.indexes WHERE name = 'UX_ProdLotes_en_proceso' AND object_id = OBJECT_ID('dbo.ProduccionLotes'))
                     AND COL_NAME(ic.object_id, ic.column_id) = 'linea_id')
    DROP INDEX UX_ProdLotes_en_proceso ON dbo.ProduccionLotes;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_ProdLotes_en_proceso' AND object_id = OBJECT_ID('dbo.ProduccionLotes'))
    CREATE UNIQUE INDEX UX_ProdLotes_en_proceso ON dbo.ProduccionLotes (linea_id) WHERE estado = 'EN_PROCESO';
GO
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_ProdLotes_linea_estado' AND object_id = OBJECT_ID('dbo.ProduccionLotes'))
   AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic
                   WHERE ic.object_id = OBJECT_ID('dbo.ProduccionLotes')
                     AND ic.index_id = (SELECT index_id FROM sys.indexes WHERE name = 'IX_ProdLotes_linea_estado' AND object_id = OBJECT_ID('dbo.ProduccionLotes'))
                     AND COL_NAME(ic.object_id, ic.column_id) = 'linea_id')
    DROP INDEX IX_ProdLotes_linea_estado ON dbo.ProduccionLotes;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_ProdLotes_linea_estado' AND object_id = OBJECT_ID('dbo.ProduccionLotes'))
    CREATE INDEX IX_ProdLotes_linea_estado ON dbo.ProduccionLotes (linea_id, estado, inicio_prog);
GO

-- PK de GraficasMensuales: (mes, linea) -> (mes, linea_id)
IF EXISTS (SELECT 1 FROM sys.key_constraints WHERE name = 'PK_GraficasMensuales' AND parent_object_id = OBJECT_ID('dbo.GraficasMensuales'))
   AND NOT EXISTS (SELECT 1 FROM sys.index_columns ic
                   JOIN sys.key_constraints k ON k.parent_object_id = ic.object_id AND k.unique_index_id = ic.index_id
                   WHERE k.name = 'PK_GraficasMensuales' AND k.parent_object_id = OBJECT_ID('dbo.GraficasMensuales')
                     AND COL_NAME(ic.object_id, ic.column_id) = 'linea_id')
    ALTER TABLE dbo.GraficasMensuales DROP CONSTRAINT PK_GraficasMensuales;
GO
IF OBJECT_ID(N'dbo.PK_GraficasMensuales') IS NULL
    ALTER TABLE dbo.GraficasMensuales ADD CONSTRAINT PK_GraficasMensuales PRIMARY KEY (mes, linea_id);
GO

-- [S2] etapa 3: acciones de auditoria de los procedimientos de la consola de este grupo
IF OBJECT_ID('dbo.AuditoriaAcciones', 'U') IS NOT NULL
    INSERT INTO dbo.AuditoriaAcciones (accion, categoria, area, origen)
    SELECT v.accion, v.categoria, v.area, v.origen
    FROM (VALUES
    ('PLANTA_GUARDAR', 'PLANTA', 'PLA', 'MANUAL'),
    ('AREA_GUARDAR', 'PLANTA', 'PLA', 'MANUAL'),
    ('LINEA_GUARDAR', 'PLANTA', 'PLA', 'MANUAL'),
    ('TRAMO_GUARDAR', 'PLANTA', 'PLA', 'MANUAL'),
    ('CAJA_GUARDAR', 'CAJA', 'PLA', 'MANUAL'),
    ('CATALOGO_VALOR_GUARDAR', 'CATALOGO', 'PLA', 'MANUAL'),
    ('PUNTO_ACCESO_GUARDAR', 'RED', 'PLA', 'MANUAL')
    ) AS v (accion, categoria, area, origen)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.AuditoriaAcciones c WHERE c.accion = v.accion);
GO

PRINT '-- V017 aplicada.';
GO
