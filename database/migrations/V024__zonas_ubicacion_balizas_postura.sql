SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- V024__zonas_ubicacion_balizas_postura.sql
-- F07 / S2: lugares de la planta, ubicacion de los equipos, balizas y postura (05/12/2026).
-- Papel aprobado: migraciones_en_papel.md (seccion V024, C3-1) y diccionario_de_datos.md (seccion 10 y 14.10).
--
--   dbo.Lugares                   arbol de lugares (Cucuta > Lineas > Linea n; Cucuta > Fuera de linea > Banco 1, Banco 2, Disponibles)
--   dbo.UbicacionesActivo         donde estuvo cada activo (una vigente por activo)
--   dbo.Balizas                   balizas BLE con acelerometro (hardware N, sin instalar)
--   dbo.AsignacionBalizaEquipo    baliza pegada a cada CERO
--   dbo.EventosPostura            ACOSTADO / INCLINADO (regla: acostado y sin conexion = mantenimiento)
--   Nodos.lugar_id                el receptor de banco (Nodos.tipo = 'RECEPTOR_BANCO', V017) vive en un lugar
--   dbo.vw_EquipoLugarVigente     un lugar por CERO: toma vigente > ubicacion MANUAL o BALIZA > Disponibles
--   dbo.ZonasPlanta, dbo.UbicacionesEquipo   vistas de compatibilidad (nombres del papel anterior al C3)
--   Semilla de Lugares (arbol y tipos TIPO_LUGAR que falten en CatalogosValores); SIN coordenadas.
--
-- Depende de V017 (Plantas, Lineas, CajasInversores, Nodos, CatalogosValores) y V018 (Equipos, TiposEquipo).
-- Aditiva y re-ejecutable. NO inserta en schema_migrations. Sin datos minados.
--
-- Procedimientos (etapa siguiente, NO se escriben aqui):
--   sp_vx_lugar_guardar (@planta_id, @lugar_id, @padre, @codigo, @nombre, @tipo, ...): alta/edicion; audita.
--   sp_vx_equipo_mover (@tipo_activo, @activo_id, @lugar_id, @nota, @usuario): cierra la ubicacion vigente
--   y abre otra MANUAL en la misma transaccion que la auditoria; si el destino es caja-toma delega en
--   sp_vx_toma_configurar. activo_id de un CERO = CONVERT(VARCHAR(40), equipo_id).
--
-- [S2] Las coordenadas (x_m, y_m, ancho_m, alto_m) quedan NULL: son supuesto de la demo, de las medidas
--      del dibujo del boceto C3, y las pone el minado (editables en Administracion > Tablas).
-- [S2] TIPO_LUGAR: se insertan, solo si faltan, PLANTA, AREA_LINEAS, LINEA, FUERA_DE_LINEA, BANCO,
--      DISPONIBLES, BODEGA y LAVADO (codigos de V017 en el papel). La reversa NO los borra: son de V017.
-- [S2] BODEGA_RESERVA y LAVADO ("por confirmar") se siembran inactivos (activa = 0) bajo Fuera de linea.
-- [S2] ZonasPlanta / UbicacionesEquipo se crean como vistas de compatibilidad (nunca existieron como tablas);
--      no hay vista para la lista TIPO_ZONA.
-- [S2] Los textos llevan `a `e `i `o `u `n como marcas de tilde y ene, reemplazadas por NCHAR() al insertar.
-- [S2] Planta de la semilla: CI-CUC si existe; si no, la mas antigua. Las lineas se leen de dbo.Lineas
--      (no se supone 1..6).
--
-- Revertir: database/scripts/22_revertir_V024.sql
-- Aplica a: VERTEX_DEMO, VERTEX_REAL y VERTEX_PRUEBA
-- ============================================================

SET NOCOUNT ON;
GO

IF OBJECT_ID('dbo.Lugares', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Lugares (
        lugar_id       INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_Lugares PRIMARY KEY,
        planta_id      UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_Lugares_planta REFERENCES dbo.Plantas (planta_id),
        padre_lugar_id INT NULL CONSTRAINT FK_Lugares_padre REFERENCES dbo.Lugares (lugar_id),
        codigo         VARCHAR(20)   NOT NULL,
        nombre         NVARCHAR(100) NOT NULL,
        tipo_valor_id  SMALLINT      NOT NULL CONSTRAINT FK_Lugares_tipo REFERENCES dbo.CatalogosValores (valor_id),   -- TIPO_LUGAR
        linea_id       UNIQUEIDENTIFIER NULL,
        caja_id        UNIQUEIDENTIFIER NULL,
        tramo_id       INT           NULL,
        referencia     NVARCHAR(200) NULL,
        x_m            DECIMAL(7, 2) NULL,
        y_m            DECIMAL(7, 2) NULL,
        ancho_m        DECIMAL(7, 2) NULL,
        alto_m         DECIMAL(7, 2) NULL,
        activa         BIT           NOT NULL CONSTRAINT DF_Lugares_activa DEFAULT 1,
        CONSTRAINT UQ_Lugares UNIQUE (planta_id, codigo)
    );
    PRINT '++ Tabla Lugares creada.';
END
GO

IF OBJECT_ID('dbo.UbicacionesActivo', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.UbicacionesActivo (
        ubicacion_id  BIGINT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_UbicActivo PRIMARY KEY,
        tipo_activo   VARCHAR(10)   NOT NULL,                   -- CERO (EQUIPO), nodo, caja, pieza
        activo_id     VARCHAR(40)   NOT NULL,                   -- GUID o clave del activo, como texto
        lugar_id      INT           NOT NULL CONSTRAINT FK_UbicActivo_lugar REFERENCES dbo.Lugares (lugar_id),
        nota          NVARCHAR(300) NULL,
        desde         DATETIME2(0)  NOT NULL,
        hasta         DATETIME2(0)  NULL,
        confianza_pct TINYINT       NOT NULL,
        fuente        VARCHAR(7)    NOT NULL,
        registrado_por UNIQUEIDENTIFIER NULL,
        CONSTRAINT CK_UbicActivo_tipo   CHECK (tipo_activo IN ('EQUIPO', 'NODO', 'CAJA', 'COMPONENTE')),
        CONSTRAINT CK_UbicActivo_conf   CHECK (confianza_pct BETWEEN 0 AND 100),
        CONSTRAINT CK_UbicActivo_fuente CHECK (fuente IN ('SONDA', 'BALIZA', 'MANUAL')),
        CONSTRAINT CK_UbicActivo_fechas CHECK (hasta IS NULL OR hasta >= desde)
    );
    -- Una ubicacion vigente por activo
    CREATE UNIQUE INDEX UX_UbicActivo_vigente ON dbo.UbicacionesActivo (tipo_activo, activo_id) WHERE hasta IS NULL;
    PRINT '++ Tabla UbicacionesActivo creada.';
END
GO

IF OBJECT_ID('dbo.Balizas', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Balizas (
        baliza_id         INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_Balizas PRIMARY KEY,
        mac               CHAR(12)      NOT NULL CONSTRAINT UQ_Balizas_mac UNIQUE,
        modelo            NVARCHAR(60)  NOT NULL,
        pila_tipo         VARCHAR(10)   NULL,
        pila_instalada_en DATE          NULL,
        estado            VARCHAR(6)    NOT NULL CONSTRAINT DF_Balizas_estado DEFAULT 'ACTIVA',
        pila_pct          TINYINT       NULL,
        ultima_lectura_en DATETIME2(0)  NULL,
        es_referencia     BIT           NOT NULL CONSTRAINT DF_Balizas_ref DEFAULT 0,
        lugar_id          INT           NULL CONSTRAINT FK_Balizas_lugar REFERENCES dbo.Lugares (lugar_id),
        CONSTRAINT CK_Balizas_estado CHECK (estado IN ('ACTIVA', 'BAJA')),
        CONSTRAINT CK_Balizas_pila   CHECK (pila_pct IS NULL OR pila_pct BETWEEN 0 AND 100),
        CONSTRAINT CK_Balizas_fija   CHECK (es_referencia = 0 OR lugar_id IS NOT NULL)
    );
    PRINT '++ Tabla Balizas creada.';
END
GO

IF OBJECT_ID('dbo.AsignacionBalizaEquipo', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.AsignacionBalizaEquipo (
        asig_id    INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_AsigBal PRIMARY KEY,
        baliza_id  INT              NOT NULL CONSTRAINT FK_AsigBal_baliza REFERENCES dbo.Balizas (baliza_id),
        equipo_id  UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_AsigBal_equipo REFERENCES dbo.Equipos (equipo_id),
        desde      DATETIME2(3)     NOT NULL,
        hasta      DATETIME2(3)     NULL
    );
    CREATE UNIQUE INDEX UX_AsigBal_baliza ON dbo.AsignacionBalizaEquipo (baliza_id) WHERE hasta IS NULL;
    CREATE UNIQUE INDEX UX_AsigBal_cero   ON dbo.AsignacionBalizaEquipo (equipo_id) WHERE hasta IS NULL;
    PRINT '++ Tabla AsignacionBalizaEquipo creada.';
END
GO

IF OBJECT_ID('dbo.EventosPostura', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.EventosPostura (
        postura_id    BIGINT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_EvPost PRIMARY KEY,
        equipo_id     UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_EvPost_equipo REFERENCES dbo.Equipos (equipo_id),
        inicio        DATETIME2(0)     NOT NULL,
        fin           DATETIME2(0)     NULL,
        postura       VARCHAR(9)       NOT NULL,
        angulo_max_gr TINYINT          NOT NULL,
        CONSTRAINT CK_EvPost_postura CHECK (postura IN ('ACOSTADO', 'INCLINADO')),
        CONSTRAINT CK_EvPost_fin CHECK (fin IS NULL OR fin >= inicio)
    );
    CREATE INDEX IX_EvPost_equipo ON dbo.EventosPostura (equipo_id, inicio);
    PRINT '++ Tabla EventosPostura creada.';
END
GO

-- 05/12 (N8): el receptor de banco es un nodo sin caja que vive en un lugar (Banco 1)
IF COL_LENGTH('dbo.Nodos', 'lugar_id') IS NULL
    ALTER TABLE dbo.Nodos ADD lugar_id INT NULL CONSTRAINT FK_Nodos_lugar REFERENCES dbo.Lugares (lugar_id);
GO

-- ---------- Catalogo TIPO_LUGAR: solo lo que falte ----------
MERGE dbo.CatalogosValores AS t
USING (VALUES
    ('PLANTA',         N'Planta',           1),
    ('AREA_LINEAS',    N'`Area de l`ineas', 2),
    ('LINEA',          N'L`inea',           3),
    ('FUERA_DE_LINEA', N'Fuera de l`inea',  4),
    ('BANCO',          N'Banco',            5),
    ('DISPONIBLES',    N'Disponibles',      6),
    ('BODEGA',         N'Bodega',           7),
    ('LAVADO',         N'Lavado',           8)
) AS s (codigo, nombre, orden)
ON t.catalogo = 'TIPO_LUGAR' AND t.codigo = s.codigo
WHEN NOT MATCHED THEN
    INSERT (catalogo, codigo, nombre, orden, activo)
    VALUES ('TIPO_LUGAR', s.codigo,
            REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(s.nombre, N'`a', NCHAR(225)), N'`e', NCHAR(233)), N'`i', NCHAR(237)), N'`o', NCHAR(243)), N'`u', NCHAR(250)), N'`n', NCHAR(241)),
            s.orden, 1);
GO

-- ---------- Semilla de Lugares (idempotente, editable) ----------
DECLARE @planta UNIQUEIDENTIFIER =
    ISNULL((SELECT planta_id FROM dbo.Plantas WHERE codigo = 'CI-CUC'),
           (SELECT TOP (1) planta_id FROM dbo.Plantas ORDER BY creado_en, codigo));

IF @planta IS NULL
    PRINT '-- Sin planta: no se siembra Lugares.';
ELSE
BEGIN
    DECLARE @sem TABLE (codigo VARCHAR(20), padre VARCHAR(20) NULL, tipo VARCHAR(30), nombre NVARCHAR(100), referencia NVARCHAR(200) NULL,
                        linea_id UNIQUEIDENTIFIER NULL, activa BIT, ord INT);

    INSERT @sem VALUES
        ('CUCUTA',      NULL,          'PLANTA',         N'C`ucuta',          N'Planta de C`ucuta', NULL, 1, 1),
        ('LINEAS',      'CUCUTA',      'AREA_LINEAS',    N'L`ineas',          NULL, NULL, 1, 2),
        ('FUERA_LINEA', 'CUCUTA',      'FUERA_DE_LINEA', N'Fuera de l`inea',  N'Padre de Banco 1, Banco 2 y Disponibles', NULL, 1, 3),
        ('BANCO_1',     'FUERA_LINEA', 'BANCO',          N'Banco 1',          N'Banco mec`anico, arriba a la derecha; ~10 m de la L`inea 6 y ~20 m de la L`inea 1, del lado de L1, L2 y L6', NULL, 1, 4),
        ('BANCO_2',     'FUERA_LINEA', 'BANCO',          N'Banco 2',          N'Entre la L`inea 3 y la L`inea 4, unos 20-25 m abajo del Banco 1', NULL, 1, 5),
        ('DISPONIBLES', 'FUERA_LINEA', 'DISPONIBLES',    N'Disponibles',      N'CEROS sin toma y sin mantenimiento', NULL, 1, 6),
        ('BODEGA_RESERVA', 'FUERA_LINEA', 'BODEGA',      N'Bodega de reserva', N'Por confirmar', NULL, 0, 7),
        ('LAVADO',      'FUERA_LINEA', 'LAVADO',         N'Lavado',           N'Por confirmar', NULL, 0, 8);

    -- Una linea por cada fila de dbo.Lineas
    INSERT @sem
    SELECT 'LINEA_' + CAST(l.numero AS VARCHAR(5)), 'LINEAS', 'LINEA', N'L`inea ' + CAST(l.numero AS NVARCHAR(5)),
           CAST(NULL AS NVARCHAR(200)), l.linea_id, 1, 100 + l.numero
    FROM dbo.Lineas l
    WHERE l.planta_id = @planta;

    -- Raiz, luego hijos por niveles (el arbol tiene 3 niveles)
    DECLARE @nivel INT = 0;
    WHILE @nivel < 3
    BEGIN
        INSERT INTO dbo.Lugares (planta_id, padre_lugar_id, codigo, nombre, tipo_valor_id, linea_id, referencia, activa)
        SELECT @planta, p.lugar_id, s.codigo,
               REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(s.nombre, N'`a', NCHAR(225)), N'`e', NCHAR(233)), N'`i', NCHAR(237)), N'`o', NCHAR(243)), N'`u', NCHAR(250)), N'`n', NCHAR(241)),
               cv.valor_id, s.linea_id,
               REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(s.referencia, N'`a', NCHAR(225)), N'`e', NCHAR(233)), N'`i', NCHAR(237)), N'`o', NCHAR(243)), N'`u', NCHAR(250)), N'`n', NCHAR(241)),
               s.activa
        FROM @sem s
        JOIN dbo.CatalogosValores cv ON cv.catalogo = 'TIPO_LUGAR' AND cv.codigo = s.tipo
        LEFT JOIN dbo.Lugares p ON p.planta_id = @planta AND p.codigo = s.padre
        WHERE (s.padre IS NULL OR p.lugar_id IS NOT NULL)
          AND NOT EXISTS (SELECT 1 FROM dbo.Lugares x WHERE x.planta_id = @planta AND x.codigo = s.codigo);
        SET @nivel += 1;
    END
    PRINT '++ Lugares sembrados.';
END
GO

-- ---------- vw_EquipoLugarVigente ----------
CREATE OR ALTER VIEW dbo.vw_EquipoLugarVigente
AS
SELECT e.equipo_id, e.equipo_num, e.codigo AS equipo_codigo, e.planta_id,
       l.lugar_id, l.codigo AS lugar_codigo, l.nombre AS lugar_nombre,
       CAST(CASE WHEN tm.toma_id IS NOT NULL THEN 'TOMA'
                 WHEN ub.ubicacion_id IS NOT NULL THEN ub.fuente
                 ELSE 'MANUAL' END AS VARCHAR(7))                     AS fuente,
       CASE WHEN tm.toma_id IS NOT NULL THEN tm.desde
            WHEN ub.ubicacion_id IS NOT NULL THEN ub.desde END        AS desde,
       CASE WHEN tm.toma_id IS NULL AND ub.ubicacion_id IS NOT NULL THEN ub.nota END AS nota
FROM dbo.Equipos e
JOIN dbo.TiposEquipo t ON t.tipo_equipo_id = e.tipo_equipo_id AND t.codigo = 'CERO'
OUTER APPLY (
    SELECT TOP (1) th.toma_id, th.desde,
           ISNULL((SELECT TOP (1) lc.lugar_id FROM dbo.Lugares lc WHERE lc.caja_id = cj.caja_id AND lc.activa = 1),
                  (SELECT TOP (1) ll.lugar_id FROM dbo.Lugares ll WHERE ll.linea_id = cj.linea_id AND ll.caja_id IS NULL AND ll.activa = 1)) AS lugar_id
    FROM dbo.TomaInversorHistorial th
    JOIN dbo.Tomas tt ON tt.toma_id = th.toma_id
    JOIN dbo.CajasInversores cj ON cj.caja_id = tt.caja_id
    WHERE th.equipo_id = e.equipo_id AND th.hasta IS NULL
    ORDER BY th.desde DESC
) tm
OUTER APPLY (
    SELECT TOP (1) u.ubicacion_id, u.lugar_id, u.fuente, u.desde, u.nota
    FROM dbo.UbicacionesActivo u
    WHERE u.tipo_activo = 'EQUIPO' AND u.activo_id = CONVERT(VARCHAR(40), e.equipo_id)
      AND u.hasta IS NULL AND u.fuente IN ('MANUAL', 'BALIZA')
) ub
LEFT JOIN dbo.Lugares l ON l.lugar_id = COALESCE(
    tm.lugar_id,
    ub.lugar_id,
    (SELECT TOP (1) d.lugar_id
     FROM dbo.Lugares d
     JOIN dbo.CatalogosValores cv ON cv.valor_id = d.tipo_valor_id AND cv.catalogo = 'TIPO_LUGAR' AND cv.codigo = 'DISPONIBLES'
     WHERE d.planta_id = e.planta_id AND d.activa = 1));
GO

-- ---------- Vistas de compatibilidad con los nombres anteriores al C3 ----------
CREATE OR ALTER VIEW dbo.ZonasPlanta
AS
SELECT lugar_id AS zona_id, planta_id, padre_lugar_id AS padre_zona_id, codigo, nombre, tipo_valor_id,
       linea_id, caja_id, tramo_id, referencia, x_m, y_m, ancho_m, alto_m, activa
FROM dbo.Lugares;
GO
CREATE OR ALTER VIEW dbo.UbicacionesEquipo
AS
SELECT ubicacion_id, TRY_CONVERT(UNIQUEIDENTIFIER, activo_id) AS equipo_id, lugar_id AS zona_id,
       nota, desde, hasta, confianza_pct, fuente, registrado_por
FROM dbo.UbicacionesActivo
WHERE tipo_activo = 'EQUIPO';
GO

-- [S2] etapa 3: acciones de auditoria de los procedimientos de la consola de este grupo
IF OBJECT_ID('dbo.AuditoriaAcciones', 'U') IS NOT NULL
    INSERT INTO dbo.AuditoriaAcciones (accion, categoria, area, origen)
    SELECT v.accion, v.categoria, v.area, v.origen
    FROM (VALUES
    ('LUGAR_GUARDAR', 'UBICACION', 'PLA', 'MANUAL'),
    ('EQUIPO_MOVER', 'UBICACION', 'PLA', 'MANUAL'),
    ('BALIZA_GUARDAR', 'UBICACION', 'PLA', 'MANUAL'),
    ('BALIZA_ASIGNAR', 'UBICACION', 'PLA', 'MANUAL'),
    ('POSTURA_REGISTRAR', 'UBICACION', 'PLA', 'MANUAL')
    ) AS v (accion, categoria, area, origen)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.AuditoriaAcciones c WHERE c.accion = v.accion);
GO

PRINT '-- V024 lista (lugares, ubicacion, balizas y postura).';
GO
