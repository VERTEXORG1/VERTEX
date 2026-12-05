SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- V026__produccion_programa_mensual_cierre_energia.sql
-- F05 / F07 (S2): programa mensual, cierre de lote y energia real por producto y linea (papel aprobado 05/12/2026).
--
--   dbo.ProgramasMensuales        un programa por planta y mes: BORRADOR -> CONFIRMADO (inmutable)
--   dbo.ProgramaMensualHistorial  bitacora de la edicion reautenticada (C3-2); sin UPDATE ni DELETE
--   dbo.CapacidadLineaFormato     piezas/min por linea y formato, con vigencia
--   dbo.ProduccionLoteCierre      cierre del lote (censado y digitado); inmutable; correccion = version + 1
--   dbo.vw_EnergiaProductoLinea   producto, formato, linea, mes: kWh de CEROS, m2 del cierre, kWh/m2
--   ProduccionLotes (alterada)    programa_id, m2_necesidad, m2_stock, umbral_pct, m2_esperados (calculada),
--                                 duracion_estimada_h, fin_tentativo; codigo pasa a columna real (C3-4)
--   ProduccionTramos.kwh; ProduccionTramoCajas.kwh, seg_marcha, arranques, rol_cero
--   ProgramasMensuales: fecha_lanzamiento, turnos_dia, horas_turno, rendimiento_pct (C3-3)
--   ProduccionProductos: espesor_mm, esmalte_g_m2, absorcion (C3-5; NULL, no se minan)
--   ProduccionTramoM2.m2_tercera (C3-6)
--   Triggers: TR_ProdLotes_plan_inmutable (nuevo), TR_ProdTramos_inalterable (ampliado a kwh),
--             TR_LoteCierre_inmutable, TR_ProgMesHist_inmutable
--
-- Depende de V015 y V017 (Lineas, Plantas, ProduccionLotes.linea_id).
-- Aditiva y re-ejecutable. NO inserta en schema_migrations. Sin semilla ni datos minados.
-- Procedimientos (R__*, etapa siguiente): R__sp_vx_produccion_programa_cargar (vista previa -> resumen -> confirmar ->
--   CONFIRMADO, sin nueva carga para ese mes; llena fin_tentativo y genera el codigo L{linea}-{aamm}-{nn}),
--   R__sp_vx_produccion_lote_cerrar (kWh por lote, producto y linea desde la tabla ancha; correccion = version nueva),
--   R__sp_vx_programa_modificar (edicion reautenticada; fija SESSION_CONTEXT 'vx_programa_modificar' = 1).
-- NOTA: el procedimiento actual de carga (V015) no escribe ProduccionLotes.codigo (era calculada); debe actualizarse
--   junto con esta migracion.
-- Revertir: database/scripts/24_revertir_V026.sql
-- Aplica a: VERTEX_PRUEBA, VERTEX_DEMO y VERTEX_REAL
-- ============================================================

SET NOCOUNT ON;
GO

-- ------------------------------------------------------------
-- 1) Tablas nuevas
-- ------------------------------------------------------------
IF OBJECT_ID('dbo.ProgramasMensuales', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.ProgramasMensuales (
        programa_id    INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_ProgMes PRIMARY KEY,
        planta_id      UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_ProgMes_planta REFERENCES dbo.Plantas (planta_id),
        mes            DATE             NOT NULL CONSTRAINT CK_ProgMes_dia1 CHECK (DAY(mes) = 1),
        estado         VARCHAR(10)      NOT NULL CONSTRAINT DF_ProgMes_estado DEFAULT 'BORRADOR'
                       CONSTRAINT CK_ProgMes_estado CHECK (estado IN ('BORRADOR', 'CONFIRMADO')),
        filas          INT              NOT NULL,
        m2_total       DECIMAL(14, 2)   NULL,
        archivo_hash   VARBINARY(32)    NULL,
        cargado_por    UNIQUEIDENTIFIER NOT NULL,
        cargado_en     DATETIME2(3)     NOT NULL CONSTRAINT DF_ProgMes_cargado DEFAULT SYSUTCDATETIME(),
        confirmado_por UNIQUEIDENTIFIER NULL,
        confirmado_en  DATETIME2(3)     NULL,
        CONSTRAINT CK_ProgMes_conf CHECK (estado = 'BORRADOR' OR (confirmado_en IS NOT NULL AND archivo_hash IS NOT NULL))
    );
    PRINT '++ Tabla ProgramasMensuales creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_ProgMes_confirmado' AND object_id = OBJECT_ID('dbo.ProgramasMensuales'))
    CREATE UNIQUE INDEX UX_ProgMes_confirmado ON dbo.ProgramasMensuales (planta_id, mes) WHERE estado = 'CONFIRMADO';
GO

-- C3-3: variables de "Pegar programa"
IF COL_LENGTH('dbo.ProgramasMensuales', 'fecha_lanzamiento') IS NULL
    ALTER TABLE dbo.ProgramasMensuales ADD fecha_lanzamiento DATE NULL, turnos_dia TINYINT NULL, horas_turno TINYINT NULL,
        rendimiento_pct DECIMAL(5, 2) NULL;
GO

IF OBJECT_ID('dbo.CapacidadLineaFormato', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.CapacidadLineaFormato (
        cap_id         INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_CapLF PRIMARY KEY,
        linea_id       UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_CapLF_linea REFERENCES dbo.Lineas (linea_id),
        formato_id     INT              NOT NULL CONSTRAINT FK_CapLF_formato REFERENCES dbo.ProduccionFormatos (formato_id),
        piezas_min     DECIMAL(7, 2)    NOT NULL CONSTRAINT CK_CapLF_piezas CHECK (piezas_min > 0),
        vigente_desde  DATE             NOT NULL,
        vigente_hasta  DATE             NULL
    );
    PRINT '++ Tabla CapacidadLineaFormato creada.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_CapLF_vigente' AND object_id = OBJECT_ID('dbo.CapacidadLineaFormato'))
    CREATE UNIQUE INDEX UX_CapLF_vigente ON dbo.CapacidadLineaFormato (linea_id, formato_id) WHERE vigente_hasta IS NULL;
GO

-- ------------------------------------------------------------
-- 2) ProduccionLotes: necesidad, stock, umbral, esperados, duracion y fin tentativo
-- ------------------------------------------------------------
IF COL_LENGTH('dbo.ProduccionLotes', 'programa_id') IS NULL
    ALTER TABLE dbo.ProduccionLotes ADD
        programa_id INT NULL CONSTRAINT FK_ProdLotes_programa REFERENCES dbo.ProgramasMensuales (programa_id),
        m2_necesidad DECIMAL(12, 2) NULL CONSTRAINT CK_ProdLotes_m2nec CHECK (m2_necesidad >= 0),
        m2_stock DECIMAL(12, 2) NOT NULL CONSTRAINT DF_ProdLotes_m2stock DEFAULT 0 CONSTRAINT CK_ProdLotes_m2stock CHECK (m2_stock >= 0),
        umbral_pct DECIMAL(5, 2) NOT NULL CONSTRAINT DF_ProdLotes_umbral DEFAULT 10 CONSTRAINT CK_ProdLotes_umbral CHECK (umbral_pct BETWEEN 0 AND 100),
        duracion_estimada_h DECIMAL(8, 2) NULL,
        fin_tentativo DATETIME2(0) NULL;     -- decision 88: inicio_prog + duracion_estimada_h; la llena sp_vx_produccion_programa_cargar (y sp_vx_programa_modificar)
GO

IF COL_LENGTH('dbo.ProduccionLotes', 'm2_esperados') IS NULL
    ALTER TABLE dbo.ProduccionLotes ADD
        m2_esperados AS CAST((ISNULL(m2_necesidad, 0) + m2_stock) * (1 + umbral_pct / 100.0) AS DECIMAL(12, 2)) PERSISTED;
GO

-- C3-4: codigo del lote L{linea}-{aamm}-{nn} (consecutivo por linea y mes, UNIQUE). La columna calculada 'LT-xxxxx' de V015
-- pasa a columna real: los lotes viejos conservan su codigo LT-xxxxx (se renumeran en el minado).
IF EXISTS (SELECT 1 FROM sys.computed_columns WHERE object_id = OBJECT_ID('dbo.ProduccionLotes') AND name = 'codigo')
BEGIN
    ALTER TABLE dbo.ProduccionLotes ADD codigo_tmp VARCHAR(20) NULL;
    EXEC (N'UPDATE dbo.ProduccionLotes SET codigo_tmp = codigo');
    ALTER TABLE dbo.ProduccionLotes DROP COLUMN codigo;
    EXEC sp_rename 'dbo.ProduccionLotes.codigo_tmp', 'codigo', 'COLUMN';
    EXEC (N'ALTER TABLE dbo.ProduccionLotes ALTER COLUMN codigo VARCHAR(20) NOT NULL');
    PRINT '++ ProduccionLotes.codigo pasa a columna real.';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.key_constraints WHERE name = 'UQ_ProdLotes_codigo' AND parent_object_id = OBJECT_ID('dbo.ProduccionLotes'))
    ALTER TABLE dbo.ProduccionLotes ADD CONSTRAINT UQ_ProdLotes_codigo UNIQUE (codigo);
GO

-- ------------------------------------------------------------
-- 3) Cierre del lote y bitacora de edicion
-- ------------------------------------------------------------
IF OBJECT_ID('dbo.ProduccionLoteCierre', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.ProduccionLoteCierre (
        lote_id              INT           NOT NULL CONSTRAINT FK_LoteCierre_lote REFERENCES dbo.ProduccionLotes (lote_id),
        version              TINYINT       NOT NULL CONSTRAINT DF_LoteCierre_version DEFAULT 1 CONSTRAINT CK_LoteCierre_version CHECK (version > 0),
        corrige_motivo       NVARCHAR(300) NULL,
        m2_censado_primera   DECIMAL(12, 2) NOT NULL,
        m2_censado_segunda   DECIMAL(12, 2) NOT NULL,
        m2_censado_tercera   DECIMAL(12, 2) NULL,
        m2_censado_rotura    DECIMAL(12, 2) NOT NULL,
        m2_digitado_primera  DECIMAL(12, 2) NOT NULL,
        m2_digitado_segunda  DECIMAL(12, 2) NOT NULL,
        m2_digitado_tercera  DECIMAL(12, 2) NULL,
        m2_digitado_rotura   DECIMAL(12, 2) NOT NULL,
        kwh_ceros            DECIMAL(12, 3) NULL,
        horas_marcha_ceros   DECIMAL(10, 2) NULL,
        ceros_usados         SMALLINT      NULL,
        nota                 NVARCHAR(500) NULL,
        cerrado_por          UNIQUEIDENTIFIER NOT NULL,
        cerrado_en           DATETIME2(3)  NOT NULL CONSTRAINT DF_LoteCierre_en DEFAULT SYSUTCDATETIME(),
        CONSTRAINT PK_LoteCierre PRIMARY KEY (lote_id, version),
        CONSTRAINT CK_LoteCierre_correccion CHECK (version = 1 OR corrige_motivo IS NOT NULL)
    );
    PRINT '++ Tabla ProduccionLoteCierre creada.';
END
GO

IF OBJECT_ID('dbo.ProgramaMensualHistorial', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.ProgramaMensualHistorial (          -- C3-2: bitacora de la edicion
        hist_id      BIGINT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_ProgMesHist PRIMARY KEY,
        programa_id  INT              NOT NULL CONSTRAINT FK_ProgMesHist_prog REFERENCES dbo.ProgramasMensuales (programa_id),
        lote_id      INT              NULL     CONSTRAINT FK_ProgMesHist_lote REFERENCES dbo.ProduccionLotes (lote_id),
        cambiado_en  DATETIME2(3)     NOT NULL CONSTRAINT DF_ProgMesHist_en DEFAULT SYSUTCDATETIME(),
        cambiado_por UNIQUEIDENTIFIER NOT NULL,
        motivo       NVARCHAR(300)    NOT NULL,
        antes_json   NVARCHAR(MAX)    NOT NULL,
        despues_json NVARCHAR(MAX)    NOT NULL,
        hash_sha256  CHAR(64)         NOT NULL
    );
    PRINT '++ Tabla ProgramaMensualHistorial creada.';
END
GO

-- ------------------------------------------------------------
-- 4) Columnas de energia y del producto
-- ------------------------------------------------------------
IF COL_LENGTH('dbo.ProduccionTramos', 'kwh') IS NULL
    ALTER TABLE dbo.ProduccionTramos ADD kwh DECIMAL(12, 3) NULL;
GO
IF COL_LENGTH('dbo.ProduccionTramoCajas', 'kwh') IS NULL
    ALTER TABLE dbo.ProduccionTramoCajas ADD kwh DECIMAL(12, 3) NULL, seg_marcha INT NULL, arranques SMALLINT NULL, rol_cero VARCHAR(9) NULL;
GO
-- C3-5: atributos opcionales del producto, editables; NULL, no se minan, no bloquean nada
IF COL_LENGTH('dbo.ProduccionProductos', 'espesor_mm') IS NULL
    ALTER TABLE dbo.ProduccionProductos ADD espesor_mm DECIMAL(4, 1) NULL, esmalte_g_m2 DECIMAL(6, 1) NULL, absorcion VARCHAR(20) NULL;
GO
-- C3-6: la tercera tambien se mide en los lotes en curso
IF COL_LENGTH('dbo.ProduccionTramoM2', 'm2_tercera') IS NULL
    ALTER TABLE dbo.ProduccionTramoM2 ADD m2_tercera DECIMAL(12, 2) NULL;
GO

-- ------------------------------------------------------------
-- 5) Triggers
-- ------------------------------------------------------------
-- Cada columna del tramo se escribe una sola vez (V015) + kwh
CREATE OR ALTER TRIGGER dbo.TR_ProdTramos_inalterable ON dbo.ProduccionTramos AFTER UPDATE AS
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
           OR (d.kwh           IS NOT NULL AND (i.kwh           IS NULL OR i.kwh           <> d.kwh))
           OR (d.hash          IS NOT NULL AND (i.hash          IS NULL OR i.hash          <> d.hash))
    )
        THROW 50400, N'Los tramos de produccion son inalterables: cada dato se escribe una sola vez.', 1;
END;
GO

IF OBJECT_ID('dbo.TR_LoteCierre_inmutable', 'TR') IS NULL
    EXEC ('CREATE TRIGGER dbo.TR_LoteCierre_inmutable ON dbo.ProduccionLoteCierre INSTEAD OF UPDATE, DELETE AS
           BEGIN THROW 50400, N''El cierre del lote es inmutable: una correccion es una version nueva con su motivo.'', 1; END');
GO
IF OBJECT_ID('dbo.TR_ProgMesHist_inmutable', 'TR') IS NULL
    EXEC ('CREATE TRIGGER dbo.TR_ProgMesHist_inmutable ON dbo.ProgramaMensualHistorial INSTEAD OF UPDATE, DELETE AS
           BEGIN THROW 50400, N''La bitacora de ediciones del programa no se cambia ni se borra.'', 1; END');
GO

-- TR_ProdLotes_plan_inmutable (necesita ProduccionLoteCierre y las columnas nuevas, ya creadas)
DECLARE @cmp NVARCHAR(MAX) = N'i.producto_id, i.formato_id, i.inicio_prog, i.m2_necesidad, i.m2_stock, i.umbral_pct';
DECLARE @cmpd NVARCHAR(MAX) = N'd.producto_id, d.formato_id, d.inicio_prog, d.m2_necesidad, d.m2_stock, d.umbral_pct';
DECLARE @upd NVARCHAR(MAX) = N'UPDATE(producto_id) OR UPDATE(formato_id) OR UPDATE(inicio_prog) OR UPDATE(m2_necesidad) OR UPDATE(m2_stock) OR UPDATE(umbral_pct)';
IF COL_LENGTH('dbo.ProduccionLotes', 'linea') IS NOT NULL
    SELECT @cmp += N', i.linea', @cmpd += N', d.linea', @upd += N' OR UPDATE(linea)';
IF COL_LENGTH('dbo.ProduccionLotes', 'linea_id') IS NOT NULL
    SELECT @cmp += N', i.linea_id', @cmpd += N', d.linea_id', @upd += N' OR UPDATE(linea_id)';
DECLARE @sql NVARCHAR(MAX) = N'CREATE OR ALTER TRIGGER dbo.TR_ProdLotes_plan_inmutable ON dbo.ProduccionLotes AFTER UPDATE AS
BEGIN
    SET NOCOUNT ON;
    IF NOT (' + @upd + N') RETURN;
    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN deleted d ON d.lote_id = i.lote_id
        JOIN dbo.ProgramasMensuales p ON p.programa_id = d.programa_id AND p.estado = ''CONFIRMADO''
        WHERE EXISTS (SELECT ' + @cmp + N' EXCEPT SELECT ' + @cmpd + N')
          AND NOT (CAST(ISNULL(SESSION_CONTEXT(N''vx_programa_modificar''), 0) AS INT) = 1
                   AND NOT EXISTS (SELECT 1 FROM dbo.ProduccionLoteCierre c WHERE c.lote_id = d.lote_id))
    )
        THROW 50400, N''El programa del mes esta confirmado: producto, formato, linea, inicio, necesidad, stock y umbral solo se cambian con la edicion reautenticada.'', 1;
END';
EXEC (@sql);
GO

-- ------------------------------------------------------------
-- 6) vw_EnergiaProductoLinea
--    Por producto, formato, linea y mes: kWh de los CEROS del lote (cierre, version mas alta), m2 del cierre
--    (censado; el total no incluye rotura), kWh por m2 y CEROS usados (suma de los lotes). Mes = mes del programa
--    del lote o, si no tiene, el de inicio_prog.
-- ------------------------------------------------------------
CREATE OR ALTER VIEW dbo.vw_EnergiaProductoLinea AS
SELECT
    l.producto_id,
    pr.nombre                                        AS producto,
    l.formato_id,
    f.codigo                                         AS formato,
    l.linea_id,
    ln.codigo                                        AS linea_codigo,
    mes = COALESCE(pm.mes, DATEFROMPARTS(YEAR(l.inicio_prog), MONTH(l.inicio_prog), 1)),
    lotes            = COUNT(*),
    lotes_corregidos = SUM(CASE WHEN c.version > 1 THEN 1 ELSE 0 END),
    kwh              = SUM(c.kwh_ceros),
    horas_marcha     = SUM(c.horas_marcha_ceros),
    m2_primera       = SUM(c.m2_censado_primera),
    m2_segunda       = SUM(c.m2_censado_segunda),
    m2_tercera       = SUM(c.m2_censado_tercera),
    m2_rotura        = SUM(c.m2_censado_rotura),
    m2_total         = SUM(c.m2_censado_primera + c.m2_censado_segunda + ISNULL(c.m2_censado_tercera, 0)),
    kwh_por_m2       = CAST(SUM(c.kwh_ceros) / NULLIF(SUM(c.m2_censado_primera + c.m2_censado_segunda + ISNULL(c.m2_censado_tercera, 0)), 0) AS DECIMAL(12, 4)),
    ceros_usados     = SUM(CAST(c.ceros_usados AS INT))
FROM dbo.ProduccionLotes l
JOIN (SELECT x.*, rn = ROW_NUMBER() OVER (PARTITION BY x.lote_id ORDER BY x.version DESC)
      FROM dbo.ProduccionLoteCierre x) c ON c.lote_id = l.lote_id AND c.rn = 1
JOIN dbo.ProduccionProductos pr ON pr.producto_id = l.producto_id
JOIN dbo.ProduccionFormatos f   ON f.formato_id = l.formato_id
LEFT JOIN dbo.Lineas ln         ON ln.linea_id = l.linea_id
LEFT JOIN dbo.ProgramasMensuales pm ON pm.programa_id = l.programa_id
GROUP BY l.producto_id, pr.nombre, l.formato_id, f.codigo, l.linea_id, ln.codigo,
         COALESCE(pm.mes, DATEFROMPARTS(YEAR(l.inicio_prog), MONTH(l.inicio_prog), 1));
GO

-- [S2] Etapa 3: acciones de auditoria y parametros que usan los procedimientos de V026 (produccion) (idempotente).
INSERT INTO dbo.AuditoriaAcciones (accion, categoria, area, origen)
SELECT v.accion, v.categoria, v.area, v.origen
FROM (VALUES
    ('PROD_PROGRAMA_MODIFICAR', 'PROGRAMA', 'PRO', 'MANUAL'),
    ('PROD_LOTE_CERRAR',        'LOTE',     'PRO', 'MANUAL'),
    ('PROD_CAPACIDAD_GUARDAR',  'PROGRAMA', 'PRO', 'MANUAL')
) AS v (accion, categoria, area, origen)
WHERE NOT EXISTS (SELECT 1 FROM dbo.AuditoriaAcciones a WHERE a.accion = v.accion);
GO

PRINT '-- V026 aplicada.';
GO
