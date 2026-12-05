SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- 25_revertir_V027.sql
-- Quita V027 (cierre mensual): 7 tablas nuevas (con sus triggers) y las columnas agregadas a
-- CompilacionesMensuales y GraficasMensuales; restaura los CHECK de V016 y el umbral inicial.
-- BORRA resumenes mensuales, registro de archivos y copias y graficas guardadas: respaldar antes.
-- Los meses ya purgados NO vuelven a la base: se recuperan del archivo comprimido.
-- Los meses ARCHIVADO vuelven a COMPILADO; las graficas que solo tenian svg_comprimido recuperan su svg.
-- Los procedimientos R__ nuevos o cambiados se revierten con su version anterior de git.
-- Ejecutar con un login con escritura.
-- ============================================================
SET NOCOUNT ON;
DROP TRIGGER IF EXISTS dbo.TR_CopiaArch_no_borrar;
DROP TRIGGER IF EXISTS dbo.TR_ArchMes_no_borrar;
DROP TABLE IF EXISTS dbo.CopiasArchivoMensual;
DROP TABLE IF EXISTS dbo.ArchivosMensuales;
DROP TABLE IF EXISTS dbo.GraficasGuardadas;
DROP TABLE IF EXISTS dbo.ResumenMensualNodo;
DROP TABLE IF EXISTS dbo.ResumenMensualLinea;
DROP TABLE IF EXISTS dbo.ResumenMensualToma;
DROP TABLE IF EXISTS dbo.ResumenMensualEquipo;
GO

-- GraficasMensuales: svg vuelve a ser obligatorio
IF COL_LENGTH('dbo.GraficasMensuales', 'svg_comprimido') IS NOT NULL
    EXEC (N'UPDATE dbo.GraficasMensuales
            SET svg = ISNULL(CAST(DECOMPRESS(svg_comprimido) AS NVARCHAR(MAX)), N'''')
            WHERE svg IS NULL');
ELSE
    UPDATE dbo.GraficasMensuales SET svg = N'' WHERE svg IS NULL;
GO
IF EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('dbo.GraficasMensuales') AND name = 'svg' AND is_nullable = 1)
    ALTER TABLE dbo.GraficasMensuales ALTER COLUMN svg NVARCHAR(MAX) NOT NULL;
GO
IF COL_LENGTH('dbo.GraficasMensuales', 'svg_comprimido') IS NOT NULL
    ALTER TABLE dbo.GraficasMensuales DROP COLUMN svg_comprimido;
GO

-- CompilacionesMensuales: estado y CHECK de V016
IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_CompMensuales_archivado' AND parent_object_id = OBJECT_ID('dbo.CompilacionesMensuales'))
    ALTER TABLE dbo.CompilacionesMensuales DROP CONSTRAINT CK_CompMensuales_archivado;
IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_CompMensuales_purga' AND parent_object_id = OBJECT_ID('dbo.CompilacionesMensuales'))
    ALTER TABLE dbo.CompilacionesMensuales DROP CONSTRAINT CK_CompMensuales_purga;
IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_CompMensuales_estado' AND parent_object_id = OBJECT_ID('dbo.CompilacionesMensuales'))
    ALTER TABLE dbo.CompilacionesMensuales DROP CONSTRAINT CK_CompMensuales_estado;
UPDATE dbo.CompilacionesMensuales SET estado = 'COMPILADO' WHERE estado = 'ARCHIVADO';
ALTER TABLE dbo.CompilacionesMensuales ADD CONSTRAINT CK_CompMensuales_estado CHECK (estado IN ('COMPILADO', 'PURGADO'));
ALTER TABLE dbo.CompilacionesMensuales ADD CONSTRAINT CK_CompMensuales_purga
    CHECK ((estado = 'PURGADO' AND purgado_utc IS NOT NULL) OR (estado = 'COMPILADO' AND purgado_utc IS NULL));
GO
IF COL_LENGTH('dbo.CompilacionesMensuales', 'parametros_json') IS NOT NULL
    ALTER TABLE dbo.CompilacionesMensuales DROP COLUMN parametros_json, parametros_hash, filas_ancha, filas_nodo, archivado_en;
GO

-- Semilla: umbral inicial de V016 ('' = nunca) y meta
UPDATE dbo.ConfiguracionSistema SET valor = N'' WHERE clave = 'retencion_umbral_pct' AND valor = N'80';
DELETE FROM dbo.ConfiguracionSistema WHERE clave = 'retencion_meta_pct';
IF OBJECT_ID('dbo.ParametrosHistorial', 'U') IS NOT NULL
    EXEC (N'DISABLE TRIGGER dbo.TR_ParamHist_no_borrar ON dbo.ParametrosHistorial;
            DELETE FROM dbo.ParametrosHistorial WHERE clave = ''retencion_meta_pct'' AND ambito = ''GLOBAL'';
            UPDATE dbo.ParametrosHistorial SET valor = N'''' WHERE clave = ''retencion_umbral_pct'' AND ambito = ''GLOBAL''
              AND vigente_hasta IS NULL AND valor = N''80'' AND motivo LIKE N''Copia inicial%'';
            ENABLE TRIGGER dbo.TR_ParamHist_no_borrar ON dbo.ParametrosHistorial;');
GO

-- [S2 etapa 3] parametros y acciones de auditoria agregados por V027
DELETE FROM dbo.AuditoriaAcciones WHERE accion IN ('ARCHIVO_MENSUAL_REGISTRAR', 'COPIA_ARCHIVO_REGISTRAR', 'CIERRE_MES_ARCHIVAR');
DELETE FROM dbo.ConfiguracionSistema WHERE clave IN ('ANOMALIA_IDX_UMBRAL', 'GRAFICA_VARIABLES');
IF OBJECT_ID('dbo.ParametrosHistorial', 'U') IS NOT NULL
    EXEC (N'DISABLE TRIGGER dbo.TR_ParamHist_no_borrar ON dbo.ParametrosHistorial;
            DELETE FROM dbo.ParametrosHistorial WHERE clave IN (''ANOMALIA_IDX_UMBRAL'', ''GRAFICA_VARIABLES'') AND ambito = ''GLOBAL'';
            ENABLE TRIGGER dbo.TR_ParamHist_no_borrar ON dbo.ParametrosHistorial;');
GO

DELETE FROM dbo.schema_migrations WHERE version = 'V027';
PRINT '-- V027 revertida.';
GO
