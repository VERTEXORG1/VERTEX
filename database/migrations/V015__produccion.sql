SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- V015__produccion.sql
-- Programa de produccion (F04, diseno E6 aprobado el 02/12/2026).
--
--   dbo.ProduccionProductos        catalogo de productos (se crean solos al cargar el programa)
--   dbo.ProduccionFormatos         ancho x largo en cm; codigo "60x60" y area en m2 calculados
--   dbo.ProduccionLoteConsecutivo  contador unico del codigo de lote (LT-00001), nunca se reinicia
--   dbo.ProduccionLotes            una fila del programa = un lote
--       estado PROGRAMADO -> EN_PROCESO -> DETENIDO -> EN_PROCESO ... -> TERMINADO | CANCELADO
--       un solo lote EN_PROCESO por linea (indice unico filtrado)
--   dbo.ProduccionTramos           cada arranque real del lote (Iniciar / Reanudar), INALTERABLE:
--       cada columna se escribe una sola vez; al confirmar fin_real se SELLA con los
--       totales y un hash SHA2_256. No se borra.
--   dbo.ProduccionTramoCajas       foto por caja y CERO del tramo sellado (solo INSERT)
--   dbo.ProduccionTramoM2          m2 de primera, segunda y rotura del tramo (solo INSERT)
--   AuditoriaAcciones (area PRO), 5 variables del sensor de piezas y 4 umbrales.
--
-- Todas las horas en UTC. Aditiva y re-ejecutable. NO toca tablas existentes.
-- Procedimientos: R__sp_vx_actor_produccion_verificar, R__fn_vx_produccion_*,
--   R__sp_vx_produccion_*.
-- Revertir: database/scripts/13_revertir_V015.sql
-- Aplica a: VERTEX_DEMO y VERTEX_REAL
-- ============================================================

SET NOCOUNT ON;
GO

IF OBJECT_ID('dbo.ProduccionProductos', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.ProduccionProductos (
        producto_id INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_ProduccionProductos PRIMARY KEY,
        nombre      NVARCHAR(100) NOT NULL CONSTRAINT UQ_ProdProductos_nombre UNIQUE,
        creado_en   DATETIME2(3)  NOT NULL CONSTRAINT DF_ProdProductos_creado DEFAULT SYSUTCDATETIME(),
        CONSTRAINT CK_ProdProductos_nombre CHECK (LEN(nombre) >= 1)
    );
    PRINT '++ Tabla ProduccionProductos creada.';
END
GO

IF OBJECT_ID('dbo.ProduccionFormatos', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.ProduccionFormatos (
        formato_id INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_ProduccionFormatos PRIMARY KEY,
        ancho_cm   SMALLINT NOT NULL,
        largo_cm   SMALLINT NOT NULL,
        -- NCHAR(215) = signo de multiplicar
        codigo     AS (CAST(CAST(ancho_cm AS VARCHAR(5)) + NCHAR(215) + CAST(largo_cm AS VARCHAR(5)) AS NVARCHAR(12))) PERSISTED,
        area_m2    AS (CAST(ancho_cm * largo_cm / 10000.0 AS DECIMAL(9, 4))) PERSISTED,
        creado_en  DATETIME2(3) NOT NULL CONSTRAINT DF_ProdFormatos_creado DEFAULT SYSUTCDATETIME(),
        CONSTRAINT UQ_ProdFormatos_medidas UNIQUE (ancho_cm, largo_cm),
        CONSTRAINT CK_ProdFormatos_medidas CHECK (ancho_cm BETWEEN 1 AND 999 AND largo_cm BETWEEN 1 AND 999)
    );
    PRINT '++ Tabla ProduccionFormatos creada.';
END
GO

IF OBJECT_ID('dbo.ProduccionLoteConsecutivo', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.ProduccionLoteConsecutivo (
        id     TINYINT NOT NULL CONSTRAINT PK_ProdLoteConsecutivo PRIMARY KEY,
        ultimo INT     NOT NULL,
        CONSTRAINT CK_ProdLoteConsecutivo_id CHECK (id = 1),
        CONSTRAINT CK_ProdLoteConsecutivo_ultimo CHECK (ultimo >= 0)
    );
    PRINT '++ Tabla ProduccionLoteConsecutivo creada.';
END
GO
IF NOT EXISTS (SELECT 1 FROM dbo.ProduccionLoteConsecutivo)
    INSERT INTO dbo.ProduccionLoteConsecutivo (id, ultimo) VALUES (1, 0);
GO

IF OBJECT_ID('dbo.ProduccionLotes', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.ProduccionLotes (
        lote_id         INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_ProduccionLotes PRIMARY KEY,
        numero          INT           NOT NULL CONSTRAINT UQ_ProdLotes_numero UNIQUE,
        codigo          AS (CAST('LT-' + CASE WHEN numero < 100000 THEN RIGHT('0000' + CAST(numero AS VARCHAR(10)), 5)
                                                ELSE CAST(numero AS VARCHAR(10)) END AS VARCHAR(13))) PERSISTED,
        producto_id     INT           NOT NULL CONSTRAINT FK_ProdLotes_producto FOREIGN KEY REFERENCES dbo.ProduccionProductos (producto_id),
        formato_id      INT           NOT NULL CONSTRAINT FK_ProdLotes_formato  FOREIGN KEY REFERENCES dbo.ProduccionFormatos (formato_id),
        linea           TINYINT       NOT NULL,
        inicio_prog     DATETIME2(0)  NOT NULL,                       -- UTC
        fin_prog        DATETIME2(0)  NOT NULL,                       -- UTC
        m2_programados  DECIMAL(12, 2) NOT NULL,
        estado          VARCHAR(12)   NOT NULL CONSTRAINT DF_ProdLotes_estado DEFAULT 'PROGRAMADO',
        adelantado      BIT           NOT NULL CONSTRAINT DF_ProdLotes_adelantado DEFAULT 0, -- se inicio antes que otro programado antes en la linea
        carga_id        UNIQUEIDENTIFIER NOT NULL,                    -- la carga (pegado del Excel) que lo creo
        creado_por      UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_ProdLotes_creado_por FOREIGN KEY REFERENCES dbo.Usuarios (usuario_id),
        creado_en       DATETIME2(3)  NOT NULL CONSTRAINT DF_ProdLotes_creado DEFAULT SYSUTCDATETIME(),
        cancelado_por   UNIQUEIDENTIFIER NULL CONSTRAINT FK_ProdLotes_cancelado_por FOREIGN KEY REFERENCES dbo.Usuarios (usuario_id),
        cancelado_en    DATETIME2(3)  NULL,
        cancelado_nota  NVARCHAR(500) NULL,
        CONSTRAINT CK_ProdLotes_linea  CHECK (linea BETWEEN 1 AND 6),
        CONSTRAINT CK_ProdLotes_fechas CHECK (fin_prog > inicio_prog),
        CONSTRAINT CK_ProdLotes_m2     CHECK (m2_programados > 0),
        CONSTRAINT CK_ProdLotes_estado CHECK (estado IN ('PROGRAMADO', 'EN_PROCESO', 'DETENIDO', 'TERMINADO', 'CANCELADO'))
    );
    -- Un solo lote EN PROCESO por linea
    CREATE UNIQUE INDEX UX_ProdLotes_en_proceso ON dbo.ProduccionLotes (linea) WHERE estado = 'EN_PROCESO';
    CREATE INDEX IX_ProdLotes_linea_estado ON dbo.ProduccionLotes (linea, estado, inicio_prog);
    PRINT '++ Tabla ProduccionLotes creada.';
END
GO

IF OBJECT_ID('dbo.ProduccionTramos', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.ProduccionTramos (
        tramo_id      INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_ProduccionTramos PRIMARY KEY,
        lote_id       INT          NOT NULL CONSTRAINT FK_ProdTramos_lote FOREIGN KEY REFERENCES dbo.ProduccionLotes (lote_id),
        numero        SMALLINT     NOT NULL,
        linea         TINYINT      NOT NULL,
        formato_id    INT          NOT NULL CONSTRAINT FK_ProdTramos_formato FOREIGN KEY REFERENCES dbo.ProduccionFormatos (formato_id),
        area_m2       DECIMAL(9, 4) NOT NULL,                         -- area del formato al iniciar
        -- Inicio (Iniciar o Reanudar)
        inicio_clic   DATETIME2(3) NOT NULL,
        inicio_por    UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_ProdTramos_inicio_por FOREIGN KEY REFERENCES dbo.Usuarios (usuario_id),
        inicio_nota   NVARCHAR(500) NOT NULL,
        inicio_real   DATETIME2(3) NULL,                              -- NULL = pendiente de confirmar
        inicio_fuente VARCHAR(7)   NULL,                              -- PAQUETE | CLIC
        -- Cierre (Detener, Finalizar o Cancelar)
        cierre_tipo   VARCHAR(9)   NULL,
        cierre_clic   DATETIME2(3) NULL,
        cierre_por    UNIQUEIDENTIFIER NULL CONSTRAINT FK_ProdTramos_cierre_por FOREIGN KEY REFERENCES dbo.Usuarios (usuario_id),
        cierre_nota   NVARCHAR(500) NULL,
        fin_real      DATETIME2(3) NULL,
        fin_fuente    VARCHAR(7)   NULL,
        -- Sello (al confirmar fin_real)
        piezas_prom   DECIMAL(14, 2) NULL,
        m2_prom       DECIMAL(14, 4) NULL,
        perdida       DECIMAL(14, 2) NULL,
        obstruido_s   DECIMAL(12, 4) NULL,
        horas         DECIMAL(12, 4) NULL,
        ah            DECIMAL(14, 4) NULL,
        sellado_en    DATETIME2(3) NULL,
        hash          VARBINARY(32) NULL,
        CONSTRAINT UQ_ProdTramos_lote_numero UNIQUE (lote_id, numero),
        CONSTRAINT CK_ProdTramos_inicio_nota CHECK (LEN(inicio_nota) >= 10),
        CONSTRAINT CK_ProdTramos_cierre_nota CHECK (cierre_nota IS NULL OR LEN(cierre_nota) >= 10),
        CONSTRAINT CK_ProdTramos_inicio_fte  CHECK (inicio_fuente IS NULL OR inicio_fuente IN ('PAQUETE', 'CLIC')),
        CONSTRAINT CK_ProdTramos_fin_fte     CHECK (fin_fuente IS NULL OR fin_fuente IN ('PAQUETE', 'CLIC')),
        CONSTRAINT CK_ProdTramos_cierre_tipo CHECK (cierre_tipo IS NULL OR cierre_tipo IN ('DETENER', 'FINALIZAR', 'CANCELAR')),
        CONSTRAINT CK_ProdTramos_cierre      CHECK ((cierre_clic IS NULL AND cierre_tipo IS NULL AND cierre_por IS NULL AND cierre_nota IS NULL)
                                                 OR (cierre_clic IS NOT NULL AND cierre_tipo IS NOT NULL AND cierre_por IS NOT NULL AND cierre_nota IS NOT NULL)),
        CONSTRAINT CK_ProdTramos_fin         CHECK (fin_real IS NULL OR (cierre_clic IS NOT NULL AND inicio_real IS NOT NULL AND fin_real >= inicio_real)),
        CONSTRAINT CK_ProdTramos_sello       CHECK (sellado_en IS NULL OR (fin_real IS NOT NULL AND hash IS NOT NULL))
    );
    -- Un solo tramo abierto por lote
    CREATE UNIQUE INDEX UX_ProdTramos_abierto ON dbo.ProduccionTramos (lote_id) WHERE cierre_clic IS NULL;
    -- Tramos con hora pendiente de confirmar o sin sellar
    CREATE INDEX IX_ProdTramos_sin_sellar ON dbo.ProduccionTramos (tramo_id) WHERE sellado_en IS NULL;
    PRINT '++ Tabla ProduccionTramos creada.';
END
GO

IF OBJECT_ID('dbo.ProduccionTramoCajas', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.ProduccionTramoCajas (
        id          INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_ProduccionTramoCajas PRIMARY KEY,
        tramo_id    INT              NOT NULL CONSTRAINT FK_ProdTrCajas_tramo FOREIGN KEY REFERENCES dbo.ProduccionTramos (tramo_id),
        caja_id     UNIQUEIDENTIFIER NOT NULL,
        caja_codigo VARCHAR(8)       NOT NULL,
        posicion    TINYINT          NOT NULL,
        equipo_id   UNIQUEIDENTIFIER NOT NULL,
        cero_codigo VARCHAR(30)      NOT NULL,
        piezas      DECIMAL(14, 2)   NULL,                            -- NULL = el sensor no envio datos
        m2          DECIMAL(14, 4)   NULL,
        perdida     DECIMAL(14, 2)   NULL,
        obstruido_s DECIMAL(12, 4)   NULL,
        horas       DECIMAL(12, 4)   NOT NULL,
        ah          DECIMAL(14, 4)   NOT NULL
    );
    CREATE INDEX IX_ProdTrCajas_tramo ON dbo.ProduccionTramoCajas (tramo_id);
    PRINT '++ Tabla ProduccionTramoCajas creada.';
END
GO

IF OBJECT_ID('dbo.ProduccionTramoM2', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.ProduccionTramoM2 (
        tramo_id     INT            NOT NULL CONSTRAINT PK_ProduccionTramoM2 PRIMARY KEY
                                    CONSTRAINT FK_ProdTrM2_tramo FOREIGN KEY REFERENCES dbo.ProduccionTramos (tramo_id),
        m2_primera   DECIMAL(12, 2) NOT NULL,
        m2_segunda   DECIMAL(12, 2) NOT NULL,
        m2_rotura    DECIMAL(12, 2) NOT NULL,
        nota         NVARCHAR(500)  NOT NULL,
        guardado_por UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_ProdTrM2_por FOREIGN KEY REFERENCES dbo.Usuarios (usuario_id),
        guardado_en  DATETIME2(3)   NOT NULL CONSTRAINT DF_ProdTrM2_en DEFAULT SYSUTCDATETIME(),
        CONSTRAINT CK_ProdTrM2_valores CHECK (m2_primera >= 0 AND m2_segunda >= 0 AND m2_rotura >= 0),
        CONSTRAINT CK_ProdTrM2_nota    CHECK (LEN(nota) >= 10)
    );
    PRINT '++ Tabla ProduccionTramoM2 creada.';
END
GO

-- ------------------------------------------------------------
-- Inalterabilidad (los THROW 50400 llegan al usuario como 400)
-- ------------------------------------------------------------
IF OBJECT_ID('dbo.TR_ProdLotes_no_borrar', 'TR') IS NULL
    EXEC ('CREATE TRIGGER dbo.TR_ProdLotes_no_borrar ON dbo.ProduccionLotes INSTEAD OF DELETE AS
           BEGIN THROW 50400, N''Los lotes de produccion no se borran: se cancelan.'', 1; END');
GO
IF OBJECT_ID('dbo.TR_ProdTramos_no_borrar', 'TR') IS NULL
    EXEC ('CREATE TRIGGER dbo.TR_ProdTramos_no_borrar ON dbo.ProduccionTramos INSTEAD OF DELETE AS
           BEGIN THROW 50400, N''Los tramos de produccion son inalterables: no se borran.'', 1; END');
GO
-- Cada columna se escribe una sola vez; un tramo sellado ya no cambia
IF OBJECT_ID('dbo.TR_ProdTramos_inalterable', 'TR') IS NULL
    EXEC ('CREATE TRIGGER dbo.TR_ProdTramos_inalterable ON dbo.ProduccionTramos AFTER UPDATE AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (
        SELECT 1
        FROM deleted d
        JOIN inserted i ON i.tramo_id = d.tramo_id
        WHERE d.sellado_en IS NOT NULL
           OR i.lote_id <> d.lote_id OR i.numero <> d.numero OR i.linea <> d.linea
           OR i.formato_id <> d.formato_id OR i.area_m2 <> d.area_m2
           OR i.inicio_clic <> d.inicio_clic OR i.inicio_por <> d.inicio_por OR i.inicio_nota <> d.inicio_nota
           OR (d.inicio_real   IS NOT NULL AND (i.inicio_real   IS NULL OR i.inicio_real   <> d.inicio_real))
           OR (d.inicio_fuente IS NOT NULL AND (i.inicio_fuente IS NULL OR i.inicio_fuente <> d.inicio_fuente))
           OR (d.cierre_tipo   IS NOT NULL AND (i.cierre_tipo   IS NULL OR i.cierre_tipo   <> d.cierre_tipo))
           OR (d.cierre_clic   IS NOT NULL AND (i.cierre_clic   IS NULL OR i.cierre_clic   <> d.cierre_clic))
           OR (d.cierre_por    IS NOT NULL AND (i.cierre_por    IS NULL OR i.cierre_por    <> d.cierre_por))
           OR (d.cierre_nota   IS NOT NULL AND (i.cierre_nota   IS NULL OR i.cierre_nota   <> d.cierre_nota))
           OR (d.fin_real      IS NOT NULL AND (i.fin_real      IS NULL OR i.fin_real      <> d.fin_real))
           OR (d.fin_fuente    IS NOT NULL AND (i.fin_fuente    IS NULL OR i.fin_fuente    <> d.fin_fuente))
           OR (d.piezas_prom   IS NOT NULL AND (i.piezas_prom   IS NULL OR i.piezas_prom   <> d.piezas_prom))
           OR (d.m2_prom       IS NOT NULL AND (i.m2_prom       IS NULL OR i.m2_prom       <> d.m2_prom))
           OR (d.perdida       IS NOT NULL AND (i.perdida       IS NULL OR i.perdida       <> d.perdida))
           OR (d.obstruido_s   IS NOT NULL AND (i.obstruido_s   IS NULL OR i.obstruido_s   <> d.obstruido_s))
           OR (d.horas         IS NOT NULL AND (i.horas         IS NULL OR i.horas         <> d.horas))
           OR (d.ah            IS NOT NULL AND (i.ah            IS NULL OR i.ah            <> d.ah))
           OR (d.hash          IS NOT NULL AND (i.hash          IS NULL OR i.hash          <> d.hash))
    )
        THROW 50400, N''Los tramos de produccion son inalterables: cada dato se escribe una sola vez.'', 1;
END');
GO
IF OBJECT_ID('dbo.TR_ProdTrCajas_solo_insertar', 'TR') IS NULL
    EXEC ('CREATE TRIGGER dbo.TR_ProdTrCajas_solo_insertar ON dbo.ProduccionTramoCajas INSTEAD OF UPDATE, DELETE AS
           BEGIN THROW 50400, N''La foto de cajas del tramo es inalterable.'', 1; END');
GO
IF OBJECT_ID('dbo.TR_ProdTrM2_solo_insertar', 'TR') IS NULL
    EXEC ('CREATE TRIGGER dbo.TR_ProdTrM2_solo_insertar ON dbo.ProduccionTramoM2 INSTEAD OF UPDATE, DELETE AS
           BEGIN THROW 50400, N''Los m2 del tramo ya se guardaron: solo el administrador los corrige.'', 1; END');
GO

-- ------------------------------------------------------------
-- Catalogo de auditoria (area PRO)
-- ------------------------------------------------------------
INSERT INTO dbo.AuditoriaAcciones (accion, categoria, area, origen)
SELECT v.accion, v.categoria, 'PRO', v.origen
FROM (VALUES
    ('PROD_PROGRAMA_CARGAR', 'PROGRAMA', 'MANUAL'),
    ('PROD_INICIAR',         'LOTE',     'MANUAL'),
    ('PROD_DETENER',         'LOTE',     'MANUAL'),
    ('PROD_REANUDAR',        'LOTE',     'MANUAL'),
    ('PROD_FINALIZAR',       'LOTE',     'MANUAL'),
    ('PROD_CANCELAR',        'LOTE',     'MANUAL'),
    ('PROD_M2_GUARDAR',      'M2',       'MANUAL'),
    ('PROD_HORA_CONFIRMAR',  'HORA',     'AUTOMATICO'),
    ('PROD_UMBRAL_CAMBIAR',  'UMBRAL',   'MANUAL')
) AS v (accion, categoria, origen)
WHERE NOT EXISTS (SELECT 1 FROM dbo.AuditoriaAcciones c WHERE c.accion = v.accion);
GO

-- ------------------------------------------------------------
-- Variables del sensor de piezas (una por caja; el ESP32 las envia cada paquete)
-- ------------------------------------------------------------
INSERT INTO dbo.Variables (variable_id, codigo, nombre, descripcion, unidad, tipo_dato, estado, es_diagnostico)
SELECT v.id, v.codigo, v.nombre, v.descripcion, v.unidad, 'INTEGER', 'HABILITADA', 0
FROM (VALUES
    ('77777777-7777-7777-7777-777777777701', 'PIEZAS',      N'Piezas del sensor',          N'Piezas contadas por el sensor de la caja en el paquete.', 'pz'),
    ('77777777-7777-7777-7777-777777777702', 'OBS_SUMA_MS', N'Obstruido total',            N'Suma del tiempo que cada pieza tapo el sensor en el paquete (ms).', 'ms'),
    ('77777777-7777-7777-7777-777777777703', 'OBS_MIN_MS',  N'Obstruido minimo por pieza', N'Menor tiempo que una pieza tapo el sensor en el paquete (ms).', 'ms'),
    ('77777777-7777-7777-7777-777777777704', 'OBS_MAX_MS',  N'Obstruido maximo por pieza', N'Mayor tiempo que una pieza tapo el sensor en el paquete (ms).', 'ms'),
    ('77777777-7777-7777-7777-777777777705', 'ACTIVO_MS',   N'Sensor activo',              N'Tiempo total con el sensor tapado en el paquete (ms).', 'ms')
) AS v (id, codigo, nombre, descripcion, unidad)
WHERE NOT EXISTS (SELECT 1 FROM dbo.Variables x WHERE x.codigo = v.codigo);
GO

-- ------------------------------------------------------------
-- Umbrales (solo se inserta: si existen, se conserva el valor del usuario)
-- ------------------------------------------------------------
INSERT INTO dbo.ConfiguracionSistema (clave, valor, descripcion, solo_lectura)
SELECT v.clave, v.valor, v.descripcion, 0
FROM (VALUES
    ('PROD_ESPERA_PAQUETE_MIN',     N'15', N'Minutos que se espera el primer paquete de la linea despues del clic; luego se usa la hora del clic.'),
    ('PROD_FORMATO_TOLERANCIA_PCT', N'15', N'Porcentaje por encima y por debajo de la huella del formato (obstruido por pieza) para avisar un posible cambio de formato.'),
    ('PROD_FORMATO_PAQUETES',       N'3',  N'Paquetes seguidos fuera del rango de la huella para avisar un posible cambio de formato.'),
    ('PROD_HUECO_MAX_MIN',          N'15', N'Tope en minutos del tiempo entre dos lecturas al sumar horas encendido y A·h de un tramo.')
) AS v (clave, valor, descripcion)
WHERE NOT EXISTS (SELECT 1 FROM dbo.ConfiguracionSistema c WHERE c.clave = v.clave);
GO

PRINT '-- V015 aplicada.';
GO
