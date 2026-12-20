:on error exit
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO
-- ============================================================
-- V093__lote_en_curso.sql   (F07, decision 121 del 19/12/2026; ESCRITA, SIN EJECUTAR; V090 sigue reservada)
-- Ejecutar solo en la base v2 (VERTEX_DEMO / VERTEX_V2) con login administrador:
--   sqlcmd -S localhost -E -C -d <BASE> -I -f 65001 -i V093__lote_en_curso.sql
-- QUE HACE (una transaccion, XACT_ABORT, TRY/CATCH con ROLLBACK; idempotente):
--   1. produccion.Lotes.aplazado BIT NOT NULL DEFAULT 0: el lote B que se aplaza al cerrar un lote y elegir otro C (C toma la fecha de inicio de B;
--      B arranca al terminar C). Sigue en estado PROGRAMADO. Se apaga al iniciarse.
--   2. produccion.Lotes.m2_esperados (columna calculada PERSISTED) pasa a  necesidad x (1 + umbral/100), SIN stock (dec. 121). m2_stock queda en la tabla
--      sin uso (todos los lotes cargados lo tienen en 0). Se recrea la columna (DROP + ADD) solo si su definicion aun incluye m2_stock.
--   inicio_real, fin_tentativo, inicio_vigente, fin_vigente, fin_real y CorridasLote.inicio_clic/inicio_real YA existen (V058): no se agregan columnas para ellos.
--   El orden de la cadena de lotes no iniciados usa COALESCE(inicio_vigente, inicio_prog).
-- Despues: aplicar_funciones_vistas_y_procedimientos.ps1 (cargar_programa, modificar_programa, cambiar_estado_lote, recalcular_fin_tentativo).
-- REVERSA: ALTER TABLE produccion.Lotes DROP CONSTRAINT DF_ProduccionLotes_aplazado; ALTER TABLE produccion.Lotes DROP COLUMN aplazado;
--          m2_esperados: DROP COLUMN y ADD con la formula anterior (ISNULL(m2_necesidad,0)+m2_stock)*(1+umbral_pct/100.0). Sin datos que se pierdan.
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
BEGIN TRY
BEGIN TRANSACTION;

IF OBJECT_ID(N'produccion.Lotes', N'U') IS NULL OR OBJECT_ID(N'sistema.MigracionesAplicadas', N'U') IS NULL
    THROW 50898, N'V093: faltan produccion.Lotes o sistema.MigracionesAplicadas (aplicar antes V089).', 1;
IF COL_LENGTH(N'produccion.Lotes', N'inicio_real') IS NULL OR COL_LENGTH(N'produccion.Lotes', N'fin_tentativo') IS NULL
    THROW 50898, N'V093: produccion.Lotes no tiene inicio_real o fin_tentativo (estado inesperado).', 1;

-- 1) aplazado
IF COL_LENGTH(N'produccion.Lotes', N'aplazado') IS NULL
    EXEC (N'ALTER TABLE produccion.Lotes ADD aplazado BIT NOT NULL CONSTRAINT DF_ProduccionLotes_aplazado DEFAULT 0;');

-- 2) m2_esperados sin stock
DECLARE @def NVARCHAR(MAX) = (SELECT cc.definition FROM sys.computed_columns cc
                              WHERE cc.object_id = OBJECT_ID(N'produccion.Lotes') AND cc.name = N'm2_esperados');
IF @def IS NULL
    THROW 50898, N'V093: produccion.Lotes.m2_esperados no es una columna calculada (estado inesperado).', 1;
IF @def LIKE N'%m2_stock%'
BEGIN
    EXEC (N'ALTER TABLE produccion.Lotes DROP COLUMN m2_esperados;');
    EXEC (N'ALTER TABLE produccion.Lotes ADD m2_esperados AS CAST(ISNULL(m2_necesidad, 0) * (1 + umbral_pct / 100.0) AS DECIMAL(12, 2)) PERSISTED;');
END
ELSE
    PRINT N'V093: m2_esperados ya no usa m2_stock; no se recrea.';

IF NOT EXISTS (SELECT 1 FROM sistema.MigracionesAplicadas WHERE version = N'V093')
    INSERT INTO sistema.MigracionesAplicadas (version, description, checksum, execution_ms)
    VALUES (N'V093', N'lote_en_curso (produccion.Lotes.aplazado; m2_esperados sin stock)', LOWER(CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', N'V093__lote_en_curso'), 2)), 0);

COMMIT TRANSACTION;

SELECT c.name AS columna, c.is_computed, cc.definition
FROM sys.columns c LEFT JOIN sys.computed_columns cc ON cc.object_id = c.object_id AND cc.column_id = c.column_id
WHERE c.object_id = OBJECT_ID(N'produccion.Lotes') AND c.name IN (N'aplazado', N'm2_esperados');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
