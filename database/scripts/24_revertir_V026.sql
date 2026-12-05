SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- 24_revertir_V026.sql
-- Quita V026 (programa mensual, cierre de lote y energia por producto y linea): vista, triggers, 4 tablas y las
-- columnas agregadas a ProduccionLotes, ProduccionTramos, ProduccionTramoCajas, ProduccionProductos y
-- ProduccionTramoM2. Restaura el trigger TR_ProdTramos_inalterable de V015 y la columna calculada
-- ProduccionLotes.codigo ('LT-xxxxx', desde numero).
-- BORRA programas, cierres de lote, historial de ediciones y los kWh de tramos: respaldar antes.
-- Los procedimientos R__ nuevos o cambiados se revierten con su version anterior de git.
-- Ejecutar con un login con escritura.
-- ============================================================
SET NOCOUNT ON;
DROP VIEW IF EXISTS dbo.vw_EnergiaProductoLinea;
DROP TRIGGER IF EXISTS dbo.TR_ProdLotes_plan_inmutable;
DROP TRIGGER IF EXISTS dbo.TR_LoteCierre_inmutable;
DROP TRIGGER IF EXISTS dbo.TR_ProgMesHist_inmutable;
GO

-- Trigger de V015 (sin kwh), con el mismo texto que V015
DROP TRIGGER IF EXISTS dbo.TR_ProdTramos_inalterable;
GO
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

-- Tablas nuevas (primero las que referencian a otras)
DROP TABLE IF EXISTS dbo.ProgramaMensualHistorial;
DROP TABLE IF EXISTS dbo.ProduccionLoteCierre;
DROP TABLE IF EXISTS dbo.CapacidadLineaFormato;
GO

-- Columnas: se quitan primero los defaults, checks y FK de cada columna
DECLARE @sql NVARCHAR(MAX);
DECLARE @def TABLE (tabla SYSNAME, col SYSNAME);
INSERT INTO @def VALUES
    ('ProduccionLotes', 'm2_esperados'),
    ('ProduccionLotes', 'programa_id'), ('ProduccionLotes', 'm2_necesidad'), ('ProduccionLotes', 'm2_stock'),
    ('ProduccionLotes', 'umbral_pct'), ('ProduccionLotes', 'duracion_estimada_h'), ('ProduccionLotes', 'fin_tentativo'),
    ('ProduccionTramos', 'kwh'),
    ('ProduccionTramoCajas', 'kwh'), ('ProduccionTramoCajas', 'seg_marcha'), ('ProduccionTramoCajas', 'arranques'), ('ProduccionTramoCajas', 'rol_cero'),
    ('ProduccionProductos', 'espesor_mm'), ('ProduccionProductos', 'esmalte_g_m2'), ('ProduccionProductos', 'absorcion'),
    ('ProduccionTramoM2', 'm2_tercera');

-- computada primero
IF COL_LENGTH('dbo.ProduccionLotes', 'm2_esperados') IS NOT NULL
    ALTER TABLE dbo.ProduccionLotes DROP COLUMN m2_esperados;

SET @sql = N'';
SELECT @sql += N'ALTER TABLE dbo.' + QUOTENAME(OBJECT_NAME(x.parent_object_id)) + N' DROP CONSTRAINT ' + QUOTENAME(x.name) + N';' + CHAR(10)
FROM (
    SELECT dc.name, dc.parent_object_id FROM sys.default_constraints dc
    JOIN sys.columns col ON col.object_id = dc.parent_object_id AND col.column_id = dc.parent_column_id
    JOIN @def d ON d.col = col.name AND OBJECT_ID('dbo.' + d.tabla) = dc.parent_object_id
    UNION
    SELECT cc.name, cc.parent_object_id FROM sys.check_constraints cc
    JOIN @def d ON OBJECT_ID('dbo.' + d.tabla) = cc.parent_object_id AND cc.definition LIKE N'%[[]' + d.col + N']%'
    UNION
    SELECT fk.name, fk.parent_object_id FROM sys.foreign_keys fk
    JOIN sys.foreign_key_columns fkc ON fkc.constraint_object_id = fk.object_id
    JOIN sys.columns col ON col.object_id = fkc.parent_object_id AND col.column_id = fkc.parent_column_id
    JOIN @def d ON d.col = col.name AND OBJECT_ID('dbo.' + d.tabla) = fk.parent_object_id
) x;
IF @sql <> N'' EXEC (@sql);

SET @sql = N'';
SELECT @sql += N'ALTER TABLE dbo.' + QUOTENAME(d.tabla) + N' DROP COLUMN ' + QUOTENAME(d.col) + N';' + CHAR(10)
FROM @def d WHERE COL_LENGTH('dbo.' + d.tabla, d.col) IS NOT NULL;
IF @sql <> N'' EXEC (@sql);
GO

DROP TABLE IF EXISTS dbo.ProgramasMensuales;
GO

-- ProduccionLotes.codigo vuelve a ser la columna calculada de V015
IF EXISTS (SELECT 1 FROM sys.key_constraints WHERE name = 'UQ_ProdLotes_codigo' AND parent_object_id = OBJECT_ID('dbo.ProduccionLotes'))
    ALTER TABLE dbo.ProduccionLotes DROP CONSTRAINT UQ_ProdLotes_codigo;
GO
IF COL_LENGTH('dbo.ProduccionLotes', 'codigo') IS NOT NULL
   AND NOT EXISTS (SELECT 1 FROM sys.computed_columns WHERE object_id = OBJECT_ID('dbo.ProduccionLotes') AND name = 'codigo')
BEGIN
    ALTER TABLE dbo.ProduccionLotes DROP COLUMN codigo;
    ALTER TABLE dbo.ProduccionLotes ADD codigo AS (CAST('LT-' + CASE WHEN numero < 100000 THEN RIGHT('0000' + CAST(numero AS VARCHAR(10)), 5)
                                                                    ELSE CAST(numero AS VARCHAR(10)) END AS VARCHAR(13))) PERSISTED;
END
GO

-- [S2] Etapa 3: acciones de auditoria sembradas por V026
DELETE FROM dbo.AuditoriaAcciones WHERE accion IN ('PROD_PROGRAMA_MODIFICAR', 'PROD_LOTE_CERRAR', 'PROD_CAPACIDAD_GUARDAR');
GO

DELETE FROM dbo.schema_migrations WHERE version = 'V026';
PRINT '-- V026 revertida.';
GO
