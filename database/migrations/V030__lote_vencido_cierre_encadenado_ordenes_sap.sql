SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- V030__lote_vencido_cierre_encadenado_ordenes_sap.sql
-- F07 / S3: requisitos del 07/12/2026 (decisiones 101-110 de DECISIONES_CERRADAS.md).
--   dbo.ProduccionLotes            + inicio_vigente, fin_vigente, inicio_real, fin_real, fin_abierto_en, origen_lote
--                                  (inicio_prog / fin_prog quedan como plan original, dec. 17 y 104)
--   dbo.ProduccionLoteFechas       NUEVA, inmutable: cada cambio de fecha del lote (SISTEMA, PERSONA, MINADO;
--                                  fuente DIGITADO hoy, DETECTADO reservado) (dec. 101, 105)
--   dbo.ProduccionLoteMes          NUEVA: horas, kWh, piezas, m2 y costo energetico del lote por mes calendario (dec. 106)
--   dbo.CargasOrdenesMant          NUEVA: carga del Excel de SAP, BORRADOR -> CONFIRMADO con huella (dec. 107)
--   dbo.IntervencionesMantenimiento + especialidad, carga_id, fecha_programada, fecha_ultima_sap; origen admite ARCHIVO
--                                  (dec. 107-109)
--   dbo.ProduccionTramos           inicio_fuente / fin_fuente admiten CIERRE (tramo abierto por el cierre encadenado, dec. 103)
-- Aditiva y re-ejecutable. NO inserta en schema_migrations. Solo ASCII.
-- Revertir: database/scripts/28_revertir_V030.sql (sin ciclo de reversa)
-- Aplica a: VERTEX_PRUEBA (VERTEX_DEMO y VERTEX_REAL en S11)
-- ============================================================
SET NOCOUNT ON;
GO

-- ------------------------------------------------------------
-- 1) ProduccionLotes: fechas vigentes, reales, sello de vencido y origen
-- ------------------------------------------------------------
IF COL_LENGTH('dbo.ProduccionLotes', 'inicio_vigente') IS NULL
BEGIN
    ALTER TABLE dbo.ProduccionLotes ADD
        inicio_vigente DATETIME2(0) NULL,     -- NULL = rige inicio_prog
        fin_vigente    DATETIME2(0) NULL,     -- NULL = rige fin_prog
        inicio_real    DATETIME2(3) NULL,     -- arranque real; = fin_real del lote anterior de la linea (dec. 103)
        fin_real       DATETIME2(3) NULL,     -- hora real digitada (o detectada) en el cierre
        fin_abierto_en DATETIME2(3) NULL,     -- el SISTEMA lo sella una sola vez al vencer (dec. 102)
        origen_lote    VARCHAR(14)  NOT NULL CONSTRAINT DF_ProdLotes_origen DEFAULT 'PROGRAMA'
                       CONSTRAINT CK_ProdLotes_origen CHECK (origen_lote IN ('PROGRAMA', 'FUERA_PROGRAMA'));
    PRINT '++ ProduccionLotes: fechas vigentes y reales, fin_abierto_en, origen_lote.';
END
GO
IF OBJECT_ID('dbo.CK_ProdLotes_vigente', 'C') IS NULL
    ALTER TABLE dbo.ProduccionLotes ADD
        CONSTRAINT CK_ProdLotes_vigente CHECK (fin_vigente IS NULL OR fin_vigente > COALESCE(inicio_vigente, inicio_prog)),
        CONSTRAINT CK_ProdLotes_real    CHECK (fin_real IS NULL OR (inicio_real IS NOT NULL AND fin_real > inicio_real));
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_ProdLotes_linea_real' AND object_id = OBJECT_ID('dbo.ProduccionLotes'))
    CREATE INDEX IX_ProdLotes_linea_real ON dbo.ProduccionLotes (linea, inicio_real) INCLUDE (fin_real, estado);
GO

-- ------------------------------------------------------------
-- 2) ProduccionLoteFechas: bitacora inmutable de fechas del lote
-- ------------------------------------------------------------
IF OBJECT_ID('dbo.ProduccionLoteFechas', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.ProduccionLoteFechas (
        fecha_id     BIGINT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_ProdLoteFechas PRIMARY KEY,
        lote_id      INT              NOT NULL CONSTRAINT FK_ProdLoteFechas_lote REFERENCES dbo.ProduccionLotes (lote_id),
        campo        VARCHAR(14)      NOT NULL CONSTRAINT CK_ProdLoteFechas_campo
                     CHECK (campo IN ('INICIO_VIGENTE', 'FIN_VIGENTE', 'INICIO_REAL', 'FIN_REAL', 'FIN_ABIERTO')),
        antes        DATETIME2(3)     NULL,
        despues      DATETIME2(3)     NULL,
        origen       VARCHAR(7)       NOT NULL CONSTRAINT CK_ProdLoteFechas_origen CHECK (origen IN ('SISTEMA', 'PERSONA', 'MINADO')),
        fuente       VARCHAR(9)       NULL     CONSTRAINT CK_ProdLoteFechas_fuente CHECK (fuente IN ('DIGITADO', 'DETECTADO')),
        cambiado_por UNIQUEIDENTIFIER NULL     CONSTRAINT FK_ProdLoteFechas_por REFERENCES dbo.Usuarios (usuario_id),
        motivo       NVARCHAR(300)    NULL,
        cambiado_en  DATETIME2(3)     NOT NULL CONSTRAINT DF_ProdLoteFechas_en DEFAULT SYSUTCDATETIME(),  -- el minado pasa el instante simulado
        CONSTRAINT CK_ProdLoteFechas_quien CHECK (origen = 'SISTEMA' OR cambiado_por IS NOT NULL),
        CONSTRAINT CK_ProdLoteFechas_fuente_real CHECK (fuente IS NULL OR campo = 'FIN_REAL')
    );
    CREATE INDEX IX_ProdLoteFechas_lote ON dbo.ProduccionLoteFechas (lote_id, cambiado_en);
    PRINT '++ Tabla ProduccionLoteFechas creada.';
END
GO
IF OBJECT_ID('dbo.TR_ProdLoteFechas_inmutable', 'TR') IS NULL
    EXEC ('CREATE TRIGGER dbo.TR_ProdLoteFechas_inmutable ON dbo.ProduccionLoteFechas INSTEAD OF UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    THROW 50400, N''La bitacora de fechas del lote es inmutable.'', 1;
END');
GO

-- ------------------------------------------------------------
-- 3) ProduccionLoteMes: el lote por mes calendario (lote que pasa de mes, dec. 106)
-- ------------------------------------------------------------
IF OBJECT_ID('dbo.ProduccionLoteMes', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.ProduccionLoteMes (
        lote_id        INT            NOT NULL CONSTRAINT FK_ProdLoteMes_lote REFERENCES dbo.ProduccionLotes (lote_id),
        mes            DATE           NOT NULL CONSTRAINT CK_ProdLoteMes_dia1 CHECK (DAY(mes) = 1),
        horas          DECIMAL(10, 2) NOT NULL CONSTRAINT CK_ProdLoteMes_horas CHECK (horas >= 0),
        kwh            DECIMAL(12, 3) NULL,
        piezas         DECIMAL(14, 2) NULL,
        m2             DECIMAL(14, 4) NULL,
        costo_energia  DECIMAL(14, 2) NULL,   -- NULL = sin tarifa vigente (no se estima, dec. 33)
        calculado_en   DATETIME2(3)   NOT NULL CONSTRAINT DF_ProdLoteMes_en DEFAULT SYSUTCDATETIME(),
        CONSTRAINT PK_ProdLoteMes PRIMARY KEY (lote_id, mes)
    );
    PRINT '++ Tabla ProduccionLoteMes creada.';
END
GO

-- ------------------------------------------------------------
-- 4) CargasOrdenesMant: Excel de SAP (como ProgramasMensuales)
-- ------------------------------------------------------------
IF OBJECT_ID('dbo.CargasOrdenesMant', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.CargasOrdenesMant (
        carga_id       INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_CargasOrdMant PRIMARY KEY,
        planta_id      UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_CargasOrdMant_planta REFERENCES dbo.Plantas (planta_id),
        estado         VARCHAR(10)      NOT NULL CONSTRAINT DF_CargasOrdMant_estado DEFAULT 'BORRADOR'
                       CONSTRAINT CK_CargasOrdMant_estado CHECK (estado IN ('BORRADOR', 'CONFIRMADO')),
        filas          INT              NOT NULL CONSTRAINT CK_CargasOrdMant_filas CHECK (filas >= 0),
        sin_clasificar INT              NOT NULL CONSTRAINT DF_CargasOrdMant_sincl DEFAULT 0,   -- filas sin ELECTR/MECAN (dec. 108)
        columna_tipo   NVARCHAR(100)    NULL,     -- encabezado del Excel que trae el tipo de orden
        archivo_hash   VARBINARY(32)    NULL,
        cargado_por    UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_CargasOrdMant_cargado REFERENCES dbo.Usuarios (usuario_id),
        cargado_en     DATETIME2(3)     NOT NULL CONSTRAINT DF_CargasOrdMant_cargado DEFAULT SYSUTCDATETIME(),
        confirmado_por UNIQUEIDENTIFIER NULL     CONSTRAINT FK_CargasOrdMant_conf REFERENCES dbo.Usuarios (usuario_id),
        confirmado_en  DATETIME2(3)     NULL,
        CONSTRAINT CK_CargasOrdMant_conf CHECK (estado = 'BORRADOR'
            OR (confirmado_en IS NOT NULL AND archivo_hash IS NOT NULL AND sin_clasificar = 0))
    );
    PRINT '++ Tabla CargasOrdenesMant creada.';
END
GO

-- ------------------------------------------------------------
-- 5) IntervencionesMantenimiento: especialidad, carga, fechas de SAP; origen ARCHIVO
-- ------------------------------------------------------------
IF COL_LENGTH('dbo.IntervencionesMantenimiento', 'especialidad') IS NULL
BEGIN
    ALTER TABLE dbo.IntervencionesMantenimiento ADD
        especialidad     VARCHAR(9) NULL CONSTRAINT CK_IntMant_especialidad CHECK (especialidad IN ('ELECTRICA', 'MECANICA')),
        carga_id         INT        NULL CONSTRAINT FK_IntMant_carga REFERENCES dbo.CargasOrdenesMant (carga_id),
        fecha_programada DATE       NULL,   -- fecha propuesta de ejecucion (tolerancia PREVENTIVO_TOLERANCIA_DIAS)
        fecha_ultima_sap DATE       NULL;   -- solo cruce de control con la ultima orden cerrada (dec. 109)
    PRINT '++ IntervencionesMantenimiento: especialidad, carga_id, fecha_programada, fecha_ultima_sap.';
END
GO
IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_IntMant_origen'
           AND definition NOT LIKE '%ARCHIVO%')
BEGIN
    ALTER TABLE dbo.IntervencionesMantenimiento DROP CONSTRAINT CK_IntMant_origen;
    ALTER TABLE dbo.IntervencionesMantenimiento ADD CONSTRAINT CK_IntMant_origen CHECK (origen IN ('MANUAL', 'MINADO', 'ARCHIVO'));
    PRINT '++ CK_IntMant_origen admite ARCHIVO.';
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_IntMant_pendientes' AND object_id = OBJECT_ID('dbo.IntervencionesMantenimiento'))
    CREATE INDEX IX_IntMant_pendientes ON dbo.IntervencionesMantenimiento (especialidad, estado, fecha_programada)
        WHERE estado IN ('ABIERTA', 'EN_CURSO', 'ESPERA_REPUESTO');
GO
-- Numero SAP unico: si ya hay repetidos (datos demo anteriores) no se crea y se avisa
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_IntMant_numero_sap' AND object_id = OBJECT_ID('dbo.IntervencionesMantenimiento'))
BEGIN
    IF EXISTS (SELECT numero_sap FROM dbo.IntervencionesMantenimiento WHERE numero_sap IS NOT NULL GROUP BY numero_sap HAVING COUNT(*) > 1)
        PRINT '!! UX_IntMant_numero_sap NO creado: hay numero_sap repetidos.';
    ELSE
        EXEC (N'CREATE UNIQUE INDEX UX_IntMant_numero_sap ON dbo.IntervencionesMantenimiento (numero_sap) WHERE numero_sap IS NOT NULL');
END
GO

-- ------------------------------------------------------------
-- 6) ProduccionTramos: fuente CIERRE (tramo abierto o cerrado por el cierre encadenado)
--    Reemplaza los CHECK de V015 (solo PAQUETE / CLIC), que impedirian CIERRE.
-- ------------------------------------------------------------
IF OBJECT_ID('dbo.CK_ProdTramos_inicio_fte', 'C') IS NOT NULL
    ALTER TABLE dbo.ProduccionTramos DROP CONSTRAINT CK_ProdTramos_inicio_fte;
IF OBJECT_ID('dbo.CK_ProdTramos_fin_fte', 'C') IS NOT NULL
    ALTER TABLE dbo.ProduccionTramos DROP CONSTRAINT CK_ProdTramos_fin_fte;
GO
IF OBJECT_ID('dbo.CK_ProdTramos_fuentes', 'C') IS NULL
    ALTER TABLE dbo.ProduccionTramos ADD CONSTRAINT CK_ProdTramos_fuentes CHECK (
        (inicio_fuente IS NULL OR inicio_fuente IN ('PAQUETE', 'CLIC', 'CIERRE'))
        AND (fin_fuente IS NULL OR fin_fuente IN ('PAQUETE', 'CLIC', 'CIERRE')));
GO

-- ------------------------------------------------------------
-- 7) Acciones de auditoria de los procedimientos de V030 (idempotente)
-- ------------------------------------------------------------
INSERT INTO dbo.AuditoriaAcciones (accion, categoria, area, origen)
SELECT v.accion, v.categoria, v.area, v.origen
FROM (VALUES
    ('PROD_LOTE_VENCER',    'LOTE',  'PRO', 'AUTOMATICO'),
    ('PROD_LOTE_SIGUIENTE', 'LOTE',  'PRO', 'MANUAL'),
    ('ORDENES_CARGAR',      'ORDEN', 'MAN', 'MANUAL'),
    ('ORDEN_CLASIFICAR',    'ORDEN', 'MAN', 'MANUAL'),
    ('ORDENES_CONFIRMAR',   'ORDEN', 'MAN', 'MANUAL')
) AS v (accion, categoria, area, origen)
WHERE NOT EXISTS (SELECT 1 FROM dbo.AuditoriaAcciones a WHERE a.accion = v.accion);
GO

-- ------------------------------------------------------------
-- 8) Ordenes SAP (dec. 107-109): parametro, equipo opcional y aviso CRUCE_SAP en la Bandeja
-- ------------------------------------------------------------
INSERT INTO dbo.ConfiguracionSistema (clave, valor, descripcion, solo_lectura)
SELECT 'PREVENTIVO_TOLERANCIA_DIAS', N'7', N'Dias de tolerancia para contar un preventivo a tiempo y para el cruce con la ultima orden de SAP.', 0
WHERE NOT EXISTS (SELECT 1 FROM dbo.ConfiguracionSistema WHERE clave = 'PREVENTIVO_TOLERANCIA_DIAS');
GO
-- La orden de SAP puede venir sin equipo (solo ubicacion)
IF EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('dbo.IntervencionesMantenimiento') AND name = 'equipo_id' AND is_nullable = 0)
    ALTER TABLE dbo.IntervencionesMantenimiento ALTER COLUMN equipo_id UNIQUEIDENTIFIER NULL;
GO
-- CambiosEstado (origen de vw_Bandeja) admite el aviso CRUCE_SAP
IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_CambEst_tipo' AND parent_object_id = OBJECT_ID('dbo.CambiosEstado')
           AND definition NOT LIKE '%CRUCE_SAP%')
    ALTER TABLE dbo.CambiosEstado DROP CONSTRAINT CK_CambEst_tipo;
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_CambEst_tipo' AND parent_object_id = OBJECT_ID('dbo.CambiosEstado'))
    ALTER TABLE dbo.CambiosEstado ADD CONSTRAINT CK_CambEst_tipo
        CHECK (tipo IN ('SIN_DATOS', 'SONDA', 'REEMPLAZADO', 'ADVERTENCIA', 'CRUCE_SAP'));
GO

PRINT '-- V030 aplicada.';
GO
