SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- V027__cierre_mensual_totales_archivos_y_copias.sql
-- F05 / F07 (S2): cierre mes a mes (F04 Etapa 5, V016, ampliado). Papel aprobado 05/12/2026.
--
--   dbo.ResumenMensualEquipo   totales del mes por CERO, funcion de motor y linea (C3-7)
--   dbo.ResumenMensualToma     totales del mes por toma e inversor
--   dbo.ResumenMensualLinea    totales del mes por linea (kWh de CEROS, m2, kWh/m2, ceros distintos)
--   dbo.ResumenMensualNodo     calidad de red por nodo (incluye ventanas_rssi_bajo, C3-13)
--   dbo.ArchivosMensuales      un archivo comprimido con huella por linea (o planta) y mes; sin DELETE
--   dbo.CopiasArchivoMensual   las 4 copias de cada archivo (DRIVE, CORREO_1, CORREO_2, USB); sin DELETE
--   dbo.GraficasGuardadas      vistas guardadas de la pestana Graficas (preferencias, la purga no las toca)
--   CompilacionesMensuales     + parametros_json, parametros_hash, filas_ancha, filas_nodo, archivado_en;
--                              estado COMPILADO -> ARCHIVADO -> PURGADO
--   GraficasMensuales          + svg_comprimido (COMPRESS); svg pasa a admitir NULL (solo para ver)
--   ConfiguracionSistema       retencion_umbral_pct = 80 si seguia en '' ; retencion_meta_pct = 50
--
-- ResumenMedicionHora se borra siempre con la purga; NO existe RESUMEN_HORA_EN_BASE.
-- Depende de V016, V017 (Lineas, Plantas, GraficasMensuales.linea_id), V018 (FuncionesMotor).
-- Aditiva y re-ejecutable. NO inserta en schema_migrations. Sin datos minados.
-- Procedimientos (R__*, etapa siguiente): R__sp_vx_compilacion_mensual (ampliada: 4 resumenes, foto de parametros,
--   grafica comprimida por linea), R__sp_vx_compilacion_datos, R__sp_vx_compilaciones_listar,
--   R__sp_vx_grafica_guardar, R__sp_vx_purga_ejecutar (solo ARCHIVADO, filas = ArchivosMensuales.filas; ampliada a
--   LecturasInversor5min, LecturasInversorExtra, LecturasNodo5min, EstadoRegistros, ResumenMedicionHora y Mediciones),
--   R__sp_vx_copia_archivo_registrar; backend domains/retencion (servicio de archivo).
-- Revertir: database/scripts/25_revertir_V027.sql
-- Aplica a: VERTEX_PRUEBA, VERTEX_DEMO y VERTEX_REAL
-- ============================================================

SET NOCOUNT ON;
GO

-- ------------------------------------------------------------
-- 1) Totales del mes (se quedan en la base, 10 anos)
-- ------------------------------------------------------------
IF OBJECT_ID('dbo.ResumenMensualEquipo', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.ResumenMensualEquipo (
        mes                       DATE          NOT NULL,
        equipo_num                SMALLINT      NOT NULL,
        funcion_motor_id          SMALLINT      NOT NULL CONSTRAINT FK_ResMesEq_funcion REFERENCES dbo.FuncionesMotor (funcion_motor_id),
        linea_id                  UNIQUEIDENTIFIER NULL CONSTRAINT FK_ResMesEq_linea REFERENCES dbo.Lineas (linea_id),   -- C3-7: kWh del CERO por linea; NULL = fuera de linea
        seg_marcha                INT           NOT NULL,
        horas_marcha              AS CAST(seg_marcha / 3600.0 AS DECIMAL(9, 2)) PERSISTED,
        arranques                 INT           NOT NULL,
        kwh                       DECIMAL(12, 3) NULL,
        horas_contador_ultimo     INT           NULL,
        kwh_contador_ultimo_dkwh  INT           NULL,
        paros                     INT           NOT NULL,
        min_paro_planificado      INT           NOT NULL,
        min_paro_no_planificado   INT           NOT NULL,
        ordenes                   SMALLINT      NOT NULL,
        horas_hombre              DECIMAL(8, 2) NOT NULL,
        repuestos_cant            DECIMAL(9, 2) NOT NULL,
        temp_max_dc               SMALLINT      NULL,
        anomalia_max_m            SMALLINT      NULL,
        puntos_anomalos           INT           NOT NULL CONSTRAINT DF_ResMesEq_anom DEFAULT 0,
        cambios_frecuencia        INT           NOT NULL CONSTRAINT DF_ResMesEq_frec DEFAULT 0,
        sesiones_huerfanas        SMALLINT      NOT NULL CONSTRAINT DF_ResMesEq_huerf DEFAULT 0,
        -- clave (mes, equipo, funcion, linea); UNIQUE y no PK porque linea_id admite NULL (una sola fila sin linea por clave)
        CONSTRAINT UQ_ResMesEq UNIQUE CLUSTERED (mes, equipo_num, funcion_motor_id, linea_id)
    );
    PRINT '++ Tabla ResumenMensualEquipo creada.';
END
GO

IF OBJECT_ID('dbo.ResumenMensualToma', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.ResumenMensualToma (
        mes                       DATE     NOT NULL,
        toma_num                  SMALLINT NOT NULL,
        inversor_num              SMALLINT NOT NULL,
        seg_marcha                INT      NOT NULL,
        arranques                 INT      NOT NULL,
        kwh                       DECIMAL(12, 3) NULL,
        kwh_contador_ultimo_dkwh  INT      NULL,
        horas_contador_ultimo     INT      NULL,
        fallas                    SMALLINT NOT NULL,
        alarmas                   SMALLINT NOT NULL,
        bus_dc_min_v              SMALLINT NULL,
        CONSTRAINT PK_ResMesToma PRIMARY KEY (mes, toma_num)
    );
    PRINT '++ Tabla ResumenMensualToma creada.';
END
GO

IF OBJECT_ID('dbo.ResumenMensualLinea', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.ResumenMensualLinea (
        mes                     DATE             NOT NULL,
        linea_id                UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_ResMesLinea_linea REFERENCES dbo.Lineas (linea_id),
        min_activa              INT              NOT NULL,
        kwh_ceros               DECIMAL(12, 3)   NULL,
        kwh_medidor             DECIMAL(12, 1)   NULL,
        min_paro_no_planificado INT              NOT NULL,
        m2_primera              DECIMAL(14, 2)   NULL,
        m2_segunda              DECIMAL(14, 2)   NULL,
        m2_tercera              DECIMAL(14, 2)   NULL,
        m2_rotura               DECIMAL(14, 2)   NULL,
        kwh_por_m2              DECIMAL(9, 4)    NULL,     -- kWh de CEROS por m2 (no "energia de la linea por m2")
        ceros_distintos         SMALLINT         NOT NULL,
        CONSTRAINT PK_ResMesLinea PRIMARY KEY (mes, linea_id)
    );
    PRINT '++ Tabla ResumenMensualLinea creada.';
END
GO

IF OBJECT_ID('dbo.ResumenMensualNodo', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.ResumenMensualNodo (
        mes                 DATE     NOT NULL,
        nodo_num            SMALLINT NOT NULL,
        rssi_prom_dbm       SMALLINT NULL,
        rssi_min_dbm        SMALLINT NULL,
        ventanas_rssi_bajo  INT      NULL,                 -- C3-13: ventanas con RSSI < RSSI_DEBIL_DBM
        seg_sin_red         INT      NOT NULL,
        reconexiones        INT      NOT NULL,
        reinicios           SMALLINT NOT NULL,
        modbus_errores      INT      NOT NULL,
        ventanas_recibidas  INT      NOT NULL,
        ventanas_esperadas  INT      NOT NULL,
        CONSTRAINT PK_ResMesNodo PRIMARY KEY (mes, nodo_num)
    );
    PRINT '++ Tabla ResumenMensualNodo creada.';
END
GO

-- ------------------------------------------------------------
-- 2) Archivos y copias
-- ------------------------------------------------------------
IF OBJECT_ID('dbo.ArchivosMensuales', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.ArchivosMensuales (
        archivo_id       INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_ArchMes PRIMARY KEY,
        planta_id        UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_ArchMes_planta REFERENCES dbo.Plantas (planta_id),
        mes              DATE             NOT NULL CONSTRAINT CK_ArchMes_dia1 CHECK (DAY(mes) = 1),
        linea_id         UNIQUEIDENTIFIER NULL CONSTRAINT FK_ArchMes_linea REFERENCES dbo.Lineas (linea_id),   -- NULL = archivo de planta
        tipo             VARCHAR(12)      NOT NULL CONSTRAINT CK_ArchMes_tipo CHECK (tipo IN ('DATOS_5MIN', 'GRAFICA')),
        nombre_archivo   NVARCHAR(200)    NOT NULL,
        huella_sha256    BINARY(32)       NOT NULL,
        tamano_bytes     BIGINT           NOT NULL CONSTRAINT CK_ArchMes_tamano CHECK (tamano_bytes > 0),
        filas            BIGINT           NOT NULL,
        tablas_incluidas VARCHAR(200)     NOT NULL,
        version_formato  VARCHAR(20)      NOT NULL,
        generado_en      DATETIME2(3)     NOT NULL CONSTRAINT DF_ArchMes_generado DEFAULT SYSUTCDATETIME(),
        generado_por     UNIQUEIDENTIFIER NOT NULL,
        CONSTRAINT UQ_ArchMes UNIQUE (planta_id, mes, linea_id, tipo)
    );
    PRINT '++ Tabla ArchivosMensuales creada.';
END
GO

IF OBJECT_ID('dbo.CopiasArchivoMensual', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.CopiasArchivoMensual (
        copia_id       INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_CopiaArch PRIMARY KEY,
        archivo_id     INT           NOT NULL CONSTRAINT FK_CopiaArch_archivo REFERENCES dbo.ArchivosMensuales (archivo_id),
        destino        VARCHAR(8)    NOT NULL CONSTRAINT CK_CopiaArch_destino CHECK (destino IN ('DRIVE', 'CORREO_1', 'CORREO_2', 'USB')),   -- solo el tipo, nunca la direccion
        copiado_en     DATETIME2(3)  NOT NULL,
        verificado_en  DATETIME2(3)  NULL,
        huella_ok      BIT           NULL,
        referencia     NVARCHAR(200) NULL,
        registrado_por UNIQUEIDENTIFIER NOT NULL,
        nota           NVARCHAR(300) NULL,
        CONSTRAINT UQ_CopiaArch UNIQUE (archivo_id, destino),
        CONSTRAINT CK_CopiaArch_verif CHECK (huella_ok IS NULL OR verificado_en IS NOT NULL)
    );
    PRINT '++ Tabla CopiasArchivoMensual creada.';
END
GO

IF OBJECT_ID('dbo.TR_ArchMes_no_borrar', 'TR') IS NULL
    EXEC ('CREATE TRIGGER dbo.TR_ArchMes_no_borrar ON dbo.ArchivosMensuales INSTEAD OF DELETE AS
           BEGIN THROW 50400, N''Los archivos mensuales no se borran: son la fuente fiel del detalle de 5 minutos.'', 1; END');
GO
IF OBJECT_ID('dbo.TR_CopiaArch_no_borrar', 'TR') IS NULL
    EXEC ('CREATE TRIGGER dbo.TR_CopiaArch_no_borrar ON dbo.CopiasArchivoMensual INSTEAD OF DELETE AS
           BEGIN THROW 50400, N''El registro de copias no se borra: se verifica de nuevo.'', 1; END');
GO

-- Pestana Graficas (solo administrador): preferencias del usuario, la purga no las toca
IF OBJECT_ID('dbo.GraficasGuardadas', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.GraficasGuardadas (
        grafica_id     INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_GrafGuard PRIMARY KEY,
        usuario_id     UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_GrafGuard_usuario REFERENCES dbo.Usuarios (usuario_id),
        nombre         NVARCHAR(100)    NOT NULL,
        variables_json NVARCHAR(400)    NOT NULL CONSTRAINT CK_GrafGuard_vars CHECK (ISJSON(variables_json) = 1),   -- 2 a 4 variables (la app valida el rango)
        rango_desde    DATETIME2(0)     NULL,
        rango_hasta    DATETIME2(0)     NULL,
        creada_en      DATETIME2(0)     NOT NULL CONSTRAINT DF_GrafGuard_creada DEFAULT SYSUTCDATETIME(),
        CONSTRAINT UQ_GrafGuard UNIQUE (usuario_id, nombre)
    );
    PRINT '++ Tabla GraficasGuardadas creada.';
END
GO

-- ------------------------------------------------------------
-- 3) CompilacionesMensuales: foto de parametros, filas y estado ARCHIVADO
-- ------------------------------------------------------------
IF COL_LENGTH('dbo.CompilacionesMensuales', 'parametros_json') IS NULL
    ALTER TABLE dbo.CompilacionesMensuales ADD parametros_json NVARCHAR(MAX) NULL, parametros_hash VARBINARY(32) NULL,
        filas_ancha BIGINT NULL, filas_nodo BIGINT NULL, archivado_en DATETIME2(3) NULL;
GO

IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_CompMensuales_estado'
               AND parent_object_id = OBJECT_ID('dbo.CompilacionesMensuales') AND definition LIKE '%ARCHIVADO%')
BEGIN
    IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_CompMensuales_estado' AND parent_object_id = OBJECT_ID('dbo.CompilacionesMensuales'))
        ALTER TABLE dbo.CompilacionesMensuales DROP CONSTRAINT CK_CompMensuales_estado;
    ALTER TABLE dbo.CompilacionesMensuales ADD CONSTRAINT CK_CompMensuales_estado
        CHECK (estado IN ('COMPILADO', 'ARCHIVADO', 'PURGADO'));
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_CompMensuales_purga'
               AND parent_object_id = OBJECT_ID('dbo.CompilacionesMensuales') AND definition LIKE '%ARCHIVADO%')
BEGIN
    IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_CompMensuales_purga' AND parent_object_id = OBJECT_ID('dbo.CompilacionesMensuales'))
        ALTER TABLE dbo.CompilacionesMensuales DROP CONSTRAINT CK_CompMensuales_purga;
    ALTER TABLE dbo.CompilacionesMensuales ADD CONSTRAINT CK_CompMensuales_purga
        CHECK ((estado = 'PURGADO' AND purgado_utc IS NOT NULL) OR (estado IN ('COMPILADO', 'ARCHIVADO') AND purgado_utc IS NULL));
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_CompMensuales_archivado' AND parent_object_id = OBJECT_ID('dbo.CompilacionesMensuales'))
    ALTER TABLE dbo.CompilacionesMensuales ADD CONSTRAINT CK_CompMensuales_archivado
        CHECK (estado <> 'ARCHIVADO' OR archivado_en IS NOT NULL);
GO

-- ------------------------------------------------------------
-- 4) GraficasMensuales: grafica comprimida, solo para ver (no hay conversion inversa grafica -> datos)
-- ------------------------------------------------------------
IF COL_LENGTH('dbo.GraficasMensuales', 'svg_comprimido') IS NULL
    ALTER TABLE dbo.GraficasMensuales ADD svg_comprimido VARBINARY(MAX) NULL;   -- COMPRESS()
GO
IF EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('dbo.GraficasMensuales') AND name = 'svg' AND is_nullable = 0)
    ALTER TABLE dbo.GraficasMensuales ALTER COLUMN svg NVARCHAR(MAX) NULL;      -- NULL en filas nuevas
GO

-- ------------------------------------------------------------
-- 5) Semilla: umbral de purga 80 % con meta 50 % (solo si el umbral seguia en "nunca"; no pisa un valor del usuario)
-- ------------------------------------------------------------
UPDATE dbo.ConfiguracionSistema SET valor = N'80', actualizado_en = SYSUTCDATETIME()
WHERE clave = 'retencion_umbral_pct' AND valor = N'';
GO
IF NOT EXISTS (SELECT 1 FROM dbo.ConfiguracionSistema WHERE clave = 'retencion_meta_pct')
    INSERT INTO dbo.ConfiguracionSistema (clave, valor, descripcion, solo_lectura)
    VALUES ('retencion_meta_pct', N'50',
            N'Porcentaje de espacio ocupado al que se busca volver tras cerrar y purgar meses (meta de la retencion).', 0);
GO

-- [S2] Historial de parametros (V019): la meta nueva entra con la misma vigencia que la copia inicial, y la copia
-- inicial del umbral ('' = nunca) toma el 80 % si nadie lo habia cambiado. Asi re-ejecutar V019 no agrega filas.
IF OBJECT_ID('dbo.ParametrosHistorial', 'U') IS NOT NULL
BEGIN
    UPDATE p SET valor = c.valor
    FROM dbo.ParametrosHistorial p
    JOIN dbo.ConfiguracionSistema c ON c.clave = p.clave
    WHERE p.clave = 'retencion_umbral_pct' AND p.ambito = 'GLOBAL' AND p.ambito_id IS NULL AND p.vigente_hasta IS NULL
      AND p.valor = N'' AND c.valor = N'80';
    INSERT INTO dbo.ParametrosHistorial (clave, ambito, ambito_id, valor, vigente_desde, motivo)
    SELECT c.clave, 'GLOBAL', NULL, c.valor, '2026-07-01', N'V027: semilla'
    FROM dbo.ConfiguracionSistema c
    WHERE c.clave = 'retencion_meta_pct'
      AND NOT EXISTS (SELECT 1 FROM dbo.ParametrosHistorial p WHERE p.clave = c.clave AND p.ambito = 'GLOBAL' AND p.ambito_id IS NULL AND p.vigente_hasta IS NULL);
END
GO

-- ------------------------------------------------------------
-- 6) [S2 etapa 3] Parametros y acciones de auditoria que usan los procedimientos del cierre (idempotente)
--    ANOMALIA_IDX_UMBRAL: indice de anomalia (adimensional; la lectura lo guarda x1000) desde el que un punto cuenta como
--      anomalo en ResumenMensualEquipo.puntos_anomalos (supuesto a calibrar con la linea base real).
--    GRAFICA_VARIABLES: variables (codigos) que sp_vx_compilacion_mensual resume por hora desde la tabla ancha para la grafica.
-- ------------------------------------------------------------
INSERT INTO dbo.ConfiguracionSistema (clave, valor, descripcion, solo_lectura)
SELECT v.clave, v.valor, v.descripcion, 0
FROM (VALUES
    ('ANOMALIA_IDX_UMBRAL', N'1.0', N'Indice de anomalia desde el cual un punto de 5 min cuenta como anomalo en el cierre mensual (supuesto a calibrar).'),
    ('GRAFICA_VARIABLES',   N'CORRIENTE_MOTOR,TEMPERATURA_MOT,POTENCIA_MOT,FRECUENCIA_SALIDA,VOLTAJE_MOTOR',
                            N'Variables (codigos) que el cierre resume por hora, desde la tabla ancha, para la grafica mensual.')
) AS v (clave, valor, descripcion)
WHERE NOT EXISTS (SELECT 1 FROM dbo.ConfiguracionSistema c WHERE c.clave = v.clave);
GO
IF OBJECT_ID('dbo.ParametrosHistorial', 'U') IS NOT NULL
    INSERT INTO dbo.ParametrosHistorial (clave, ambito, ambito_id, valor, vigente_desde, motivo)
    SELECT c.clave, 'GLOBAL', NULL, c.valor, '2026-07-01', N'V027: semilla'
    FROM dbo.ConfiguracionSistema c
    WHERE c.clave IN ('ANOMALIA_IDX_UMBRAL', 'GRAFICA_VARIABLES')
      AND NOT EXISTS (SELECT 1 FROM dbo.ParametrosHistorial p WHERE p.clave = c.clave AND p.ambito = 'GLOBAL' AND p.ambito_id IS NULL AND p.vigente_hasta IS NULL);
GO
IF OBJECT_ID('dbo.AuditoriaAcciones', 'U') IS NOT NULL
    INSERT INTO dbo.AuditoriaAcciones (accion, categoria, area, origen)
    SELECT v.accion, v.categoria, v.area, v.origen
    FROM (VALUES
        ('ARCHIVO_MENSUAL_REGISTRAR', 'RETENCION', 'AJU', 'MANUAL'),
        ('COPIA_ARCHIVO_REGISTRAR',   'RETENCION', 'AJU', 'MANUAL'),
        ('CIERRE_MES_ARCHIVAR',       'RETENCION', 'AJU', 'MANUAL')
    ) AS v (accion, categoria, area, origen)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.AuditoriaAcciones c WHERE c.accion = v.accion);
GO

PRINT '-- V027 aplicada.';
GO
