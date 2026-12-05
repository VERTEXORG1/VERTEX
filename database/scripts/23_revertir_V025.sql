SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- 23_revertir_V025.sql
-- Quita V025 (mantenimiento como orden): vista vw_CicloEquipo, las 5 tablas nuevas, la semilla
-- (TiposComponente SONDA_DS18B20) y las columnas de IntervencionesMantenimiento.
-- BORRA personal, repuestos, planes y los datos de las columnas nuevas (clase, estado, lugar, tiempos...):
-- respaldar antes. Los procedimientos R__ nuevos o cambiados se revierten con su version anterior de git.
-- El CHECK CK_IntMant_retroactivo se recrea solo si no hay ordenes retroactivas (si las hay, restaurar el respaldo).
-- Ejecutar con un login con escritura.
-- ============================================================
SET NOCOUNT ON;
DROP VIEW IF EXISTS dbo.vw_CicloEquipo;
DROP TABLE IF EXISTS dbo.IntervencionRepuestos;
DROP TABLE IF EXISTS dbo.IntervencionPersonal;
DROP TABLE IF EXISTS dbo.PlanesMantenimiento;
DROP TABLE IF EXISTS dbo.Repuestos;
DROP TABLE IF EXISTS dbo.Personal;
GO

-- Semilla de V025 en TiposComponente
IF OBJECT_ID('dbo.TiposComponente', 'U') IS NOT NULL
    DELETE FROM dbo.TiposComponente
    WHERE codigo = 'SONDA_DS18B20'
      AND NOT EXISTS (SELECT 1 FROM dbo.Componentes c WHERE c.tipo_componente_id = dbo.TiposComponente.tipo_componente_id);
GO

-- Columnas de IntervencionesMantenimiento: primero sus defaults, checks y FK
DECLARE @sql NVARCHAR(MAX) = N'';
DECLARE @cols TABLE (c SYSNAME);
INSERT INTO @cols VALUES ('clase'), ('numero_sap'), ('estado'), ('lugar_zona_id'), ('tipo_componente_id'), ('causa_id'), ('paro_id'),
    ('retirado_en'), ('regreso_en'), ('trabajo_min'), ('espera_repuesto_min'), ('origen'), ('prioridad'), ('llegada_lugar_en');
DECLARE @t INT = OBJECT_ID('dbo.IntervencionesMantenimiento');

SELECT @sql += N'ALTER TABLE dbo.IntervencionesMantenimiento DROP CONSTRAINT ' + QUOTENAME(x.name) + N';' + CHAR(10)
FROM (
    SELECT cc.name FROM sys.check_constraints cc
    WHERE cc.parent_object_id = @t
      AND EXISTS (SELECT 1 FROM @cols k WHERE cc.definition LIKE N'%[[]' + k.c + N']%')
    UNION
    SELECT dc.name FROM sys.default_constraints dc JOIN sys.columns col ON col.object_id = dc.parent_object_id AND col.column_id = dc.parent_column_id
    WHERE dc.parent_object_id = @t AND col.name IN (SELECT c FROM @cols)
    UNION
    SELECT fk.name FROM sys.foreign_keys fk JOIN sys.foreign_key_columns fkc ON fkc.constraint_object_id = fk.object_id
    JOIN sys.columns col ON col.object_id = fkc.parent_object_id AND col.column_id = fkc.parent_column_id
    WHERE fk.parent_object_id = @t AND col.name IN (SELECT c FROM @cols)
) x;
IF @sql <> N'' EXEC (@sql);

SET @sql = N'';
SELECT @sql += N'ALTER TABLE dbo.IntervencionesMantenimiento DROP COLUMN ' + QUOTENAME(c) + N';' + CHAR(10)
FROM @cols WHERE COL_LENGTH('dbo.IntervencionesMantenimiento', c) IS NOT NULL;
IF @sql <> N'' EXEC (@sql);
GO

-- Recrear el CHECK de V004 solo si no hay retroactivos
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_IntMant_retroactivo' AND parent_object_id = OBJECT_ID('dbo.IntervencionesMantenimiento'))
BEGIN
    IF NOT EXISTS (SELECT 1 FROM dbo.IntervencionesMantenimiento WHERE es_retroactivo = 1)
        ALTER TABLE dbo.IntervencionesMantenimiento ADD CONSTRAINT CK_IntMant_retroactivo CHECK (es_retroactivo = 0);
    ELSE
        PRINT '!! Hay ordenes retroactivas: CK_IntMant_retroactivo NO se recreo (restaurar el respaldo si hace falta).';
END
GO

-- [S2] Etapa 3: acciones de auditoria sembradas por V025
DELETE FROM dbo.AuditoriaAcciones WHERE accion IN ('INTERVENCION_ESTADO', 'INTERVENCION_CERRAR', 'INTERVENCION_PERSONAL_GUARDAR', 'INTERVENCION_REPUESTOS_GUARDAR',
    'REVISION_CONFIRMAR', 'PERSONAL_GUARDAR', 'REPUESTO_GUARDAR', 'PLAN_MANTENIMIENTO_GUARDAR');
GO

DELETE FROM dbo.schema_migrations WHERE version = 'V025';
PRINT '-- V025 revertida.';
GO
