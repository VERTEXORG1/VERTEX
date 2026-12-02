SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- V016__retencion_espacio.sql
-- Etapa 5 de F04: retencion y espacio en disco (02/12/2026).
--
--   dbo.ResumenMedicionHora       minimo / promedio / maximo por CERO, variable y hora
--   dbo.CompilacionesMensuales    un mes compilado (COMPILADO) o ya purgado (PURGADO)
--   dbo.GraficasMensuales         una grafica SVG por linea y mes (la genera el backend)
--   dbo.EjecucionesMantenimiento  bitacora de compilaciones y purgas
--   ConfiguracionSistema          retencion_umbral_pct ('' = nunca; 50..95)
--   AuditoriaAcciones             RETENCION_UMBRAL_CAMBIAR, COMPILACION_MENSUAL, PURGA_MEDICIONES
--
-- Aditiva y re-ejecutable. NO toca tablas existentes ni borra datos: la purga
-- solo la hace sp_vx_purga_ejecutar, y solo de meses ya compilados.
-- Las horas van en UTC (misma zona que Mediciones.event_time).
-- Procedimientos: R__sp_vx_espacio_obtener, R__sp_vx_retencion_umbral_guardar,
--   R__sp_vx_compilacion_mensual, R__sp_vx_compilacion_datos,
--   R__sp_vx_compilaciones_listar, R__sp_vx_grafica_guardar, R__sp_vx_purga_ejecutar.
-- Revertir: database/scripts/14_revertir_V016.sql
-- Aplica a: VERTEX_DEMO y VERTEX_REAL
-- ============================================================

SET NOCOUNT ON;
GO

IF OBJECT_ID('dbo.ResumenMedicionHora', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.ResumenMedicionHora (
        equipo_id   UNIQUEIDENTIFIER NOT NULL,
        variable_id UNIQUEIDENTIFIER NOT NULL,
        hora        DATETIME2(0)     NOT NULL,           -- inicio de la hora (UTC)
        minimo      DECIMAL(18, 6)   NOT NULL,
        promedio    DECIMAL(18, 6)   NOT NULL,
        maximo      DECIMAL(18, 6)   NOT NULL,
        muestras    INT              NOT NULL,
        CONSTRAINT PK_ResumenMedicionHora PRIMARY KEY CLUSTERED (equipo_id, variable_id, hora),
        CONSTRAINT FK_ResumenMedHora_equipo   FOREIGN KEY (equipo_id)   REFERENCES dbo.EquiposCero (equipo_id),
        CONSTRAINT FK_ResumenMedHora_variable FOREIGN KEY (variable_id) REFERENCES dbo.Variables (variable_id),
        CONSTRAINT CK_ResumenMedHora_muestras CHECK (muestras > 0)
    );
    -- Para leer un mes o recompilarlo: por hora
    CREATE INDEX IX_ResumenMedHora_hora ON dbo.ResumenMedicionHora (hora) INCLUDE (equipo_id, variable_id);
    PRINT '++ Tabla ResumenMedicionHora creada.';
END
GO

IF OBJECT_ID('dbo.CompilacionesMensuales', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.CompilacionesMensuales (
        compilacion_id     INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_CompilacionesMensuales PRIMARY KEY,
        mes                DATE         NOT NULL CONSTRAINT UQ_CompMensuales_mes UNIQUE,      -- dia 1
        estado             VARCHAR(10)  NOT NULL CONSTRAINT DF_CompMensuales_estado DEFAULT 'COMPILADO',
        filas_detalle      BIGINT       NOT NULL,        -- filas de Mediciones del mes al compilar
        filas_resumen      INT          NOT NULL,
        compilado_utc      DATETIME2(3) NOT NULL CONSTRAINT DF_CompMensuales_compilado DEFAULT SYSUTCDATETIME(),
        purga_iniciada_utc DATETIME2(3) NULL,            -- la purga empezo (ya no se puede recompilar)
        purgado_utc        DATETIME2(3) NULL,
        filas_purgadas     BIGINT       NULL,
        CONSTRAINT CK_CompMensuales_estado CHECK (estado IN ('COMPILADO', 'PURGADO')),
        CONSTRAINT CK_CompMensuales_dia1   CHECK (DAY(mes) = 1),
        CONSTRAINT CK_CompMensuales_purga  CHECK ((estado = 'PURGADO' AND purgado_utc IS NOT NULL) OR (estado = 'COMPILADO' AND purgado_utc IS NULL))
    );
    PRINT '++ Tabla CompilacionesMensuales creada.';
END
GO

IF OBJECT_ID('dbo.GraficasMensuales', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.GraficasMensuales (
        mes          DATE          NOT NULL,
        linea        INT           NOT NULL,
        svg          NVARCHAR(MAX) NOT NULL,
        generada_utc DATETIME2(3)  NOT NULL CONSTRAINT DF_GrafMensuales_generada DEFAULT SYSUTCDATETIME(),
        CONSTRAINT PK_GraficasMensuales PRIMARY KEY (mes, linea),
        CONSTRAINT CK_GrafMensuales_linea CHECK (linea BETWEEN 1 AND 6)
    );
    PRINT '++ Tabla GraficasMensuales creada.';
END
GO

IF OBJECT_ID('dbo.EjecucionesMantenimiento', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.EjecucionesMantenimiento (
        ejecucion_id INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_EjecucionesMantenimiento PRIMARY KEY,
        tipo         VARCHAR(10)   NOT NULL,
        inicio_utc   DATETIME2(3)  NOT NULL,
        fin_utc      DATETIME2(3)  NULL,
        filas        BIGINT        NOT NULL CONSTRAINT DF_EjecMant_filas DEFAULT 0,
        resultado    VARCHAR(10)   NOT NULL,
        mensaje      NVARCHAR(400) NULL,
        CONSTRAINT CK_EjecMant_tipo      CHECK (tipo IN ('COMPILAR', 'PURGAR')),
        CONSTRAINT CK_EjecMant_resultado CHECK (resultado IN ('OK', 'ERROR', 'OMITIDA'))
    );
    CREATE INDEX IX_EjecMant_tipo_inicio ON dbo.EjecucionesMantenimiento (tipo, inicio_utc DESC);
    PRINT '++ Tabla EjecucionesMantenimiento creada.';
END
GO

-- Umbral de purga: '' = "nunca" (valor inicial). Solo se inserta: si existe, se conserva.
IF NOT EXISTS (SELECT 1 FROM dbo.ConfiguracionSistema WHERE clave = 'retencion_umbral_pct')
BEGIN
    INSERT INTO dbo.ConfiguracionSistema (clave, valor, descripcion, solo_lectura)
    VALUES ('retencion_umbral_pct', N'',
            N'Porcentaje de espacio ocupado (50 a 95) desde el cual se purgan las mediciones de meses ya compilados. Vacio = nunca.', 0);
    PRINT '++ ConfiguracionSistema.retencion_umbral_pct = nunca.';
END
GO

-- Catalogo de acciones de Auditoria (V014)
IF OBJECT_ID('dbo.AuditoriaAcciones', 'U') IS NOT NULL
    INSERT INTO dbo.AuditoriaAcciones (accion, categoria, area, origen)
    SELECT v.accion, v.categoria, v.area, v.origen
    FROM (VALUES
        ('RETENCION_UMBRAL_CAMBIAR', 'RETENCION', 'AJU', 'MANUAL'),
        ('COMPILACION_MENSUAL',      'RETENCION', 'AJU', 'AUTOMATICO'),
        ('PURGA_MEDICIONES',         'RETENCION', 'AJU', 'AUTOMATICO')
    ) AS v (accion, categoria, area, origen)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.AuditoriaAcciones c WHERE c.accion = v.accion);
GO

PRINT '-- V016 aplicada.';
GO
