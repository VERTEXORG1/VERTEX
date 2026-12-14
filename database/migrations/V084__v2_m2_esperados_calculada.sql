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
-- V084__v2_m2_esperados_calculada.sql   (esquema v2)
-- ESCRITA, SIN APLICAR. Ejecutar solo en VERTEX_V2 con un login con permisos de administracion (-E):
--   sqlcmd -S localhost -E -d VERTEX_V2 -I -i V084__v2_m2_esperados_calculada.sql
-- PROPOSITO: en la base vieja dbo.ProduccionLotes.m2_esperados era columna calculada PERSISTED (V026). V058 la creo en v2.ProduccionLotes como
--   columna normal decimal(12,2) NULL y ni sp_vx_produccion_programa_cargar_v2 ni sp_vx_programa_modificar_v2 la llenan: los lotes nuevos quedan en NULL.
--   Se vuelve a la definicion original: (ISNULL(m2_necesidad,0) + m2_stock) * (1 + umbral_pct/100), DECIMAL(12,2), PERSISTED.
-- Guardas (todas sin hacer nada si fallan): base VERTEX_V2; la columna existe; si ya es calculada, aviso y salida; ninguna fila con valor distinto de la formula.
-- Dependencias revisadas (grep en migrations/ y procedures/): sin indices, estadisticas, CHECK, DEFAULT ni vistas SCHEMABINDING sobre m2_esperados;
--   los triggers de v2.ProduccionLotes no la tocan; ningun procedimiento v2 la escribe. Los lee con nombre explicito: fn_vx_produccion_duracion_h_v2 (via
--   sp_vx_programa_modificar_v2), sp_vx_produccion_lotes_listar_v2, sp_vx_produccion_lote_detalle_v2, sp_vx_produccion_programa_cargar_v2 (alias).
-- OJO: la columna pasa al FINAL de la tabla (cambia el orden fisico). Sin SELECT * ni INSERT sin lista de columnas sobre esta tabla en migrations/procedures.
--   Solo V058 (ya aplicada, migracion de una vez) la incluye en su INSERT: no volver a correr V058 despues de V084.
-- Una transaccion: DROP COLUMN + ADD calculada. Si algo falla, rollback y la columna queda como estaba.
-- REVERSA (manual, una transaccion):
--   BEGIN TRAN;
--   ALTER TABLE v2.ProduccionLotes DROP COLUMN m2_esperados;
--   ALTER TABLE v2.ProduccionLotes ADD m2_esperados decimal(12, 2) NULL;
--   EXEC sp_executesql N'UPDATE v2.ProduccionLotes SET m2_esperados = CAST((ISNULL(m2_necesidad, 0) + m2_stock) * (1 + umbral_pct / 100.0) AS DECIMAL(12, 2));';
--   COMMIT;
-- Fecha: 13/12/2026.
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'V084: solo se ejecuta en VERTEX_V2 (base actual: %s).', 16, 1, N'otra');
    SET NOEXEC ON;
END;
GO

IF COL_LENGTH(N'v2.ProduccionLotes', N'm2_esperados') IS NULL
BEGIN
    RAISERROR(N'V084: no existe la columna v2.ProduccionLotes.m2_esperados. No se hace nada.', 16, 1);
    SET NOEXEC ON;
END;
GO

IF EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID(N'v2.ProduccionLotes') AND name = N'm2_esperados' AND is_computed = 1)
BEGIN
    RAISERROR(N'V084: m2_esperados ya es calculada. No se hace nada.', 10, 1);
    SET NOEXEC ON;
END;
GO

-- Valida con SQL dinamico para no depender de la resolucion de la columna al compilar el lote
DECLARE @dif int;
EXEC sp_executesql
    N'SELECT @n = COUNT(*) FROM v2.ProduccionLotes
      WHERE m2_esperados IS NULL
         OR m2_esperados <> CAST((ISNULL(m2_necesidad, 0) + m2_stock) * (1 + umbral_pct / 100.0) AS DECIMAL(12, 2));',
    N'@n int OUTPUT', @n = @dif OUTPUT;
IF @dif > 0
BEGIN
    RAISERROR(N'V084: %d fila(s) de v2.ProduccionLotes con m2_esperados distinto de la formula (o NULL). No se hace nada.', 16, 1, @dif);
    SET NOEXEC ON;
END;
GO

BEGIN TRANSACTION;
    ALTER TABLE v2.ProduccionLotes DROP COLUMN m2_esperados;
    ALTER TABLE v2.ProduccionLotes ADD m2_esperados AS CAST((ISNULL(m2_necesidad, 0) + m2_stock) * (1 + umbral_pct / 100.0) AS DECIMAL(12, 2)) PERSISTED;
COMMIT TRANSACTION;
GO

SET NOEXEC OFF;
GO
-- Comprobacion (solo lectura): is_computed debe ser 1 y filas_null 0
SELECT c.name AS columna, c.is_computed, cc.is_persisted, cc.definition,
       (SELECT COUNT(*) FROM v2.ProduccionLotes) AS filas
FROM sys.columns c
LEFT JOIN sys.computed_columns cc ON cc.object_id = c.object_id AND cc.column_id = c.column_id
WHERE c.object_id = OBJECT_ID(N'v2.ProduccionLotes') AND c.name = N'm2_esperados';
GO
DECLARE @nulos int;
EXEC sp_executesql N'SELECT @n = COUNT(*) FROM v2.ProduccionLotes WHERE m2_esperados IS NULL;', N'@n int OUTPUT', @n = @nulos OUTPUT;
SELECT @nulos AS filas_null;
GO
PRINT N'V084 lista.';
GO
