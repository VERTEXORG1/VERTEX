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
-- V092__censado_unico_cierre_lote.sql   (F07; ESCRITA, SIN EJECUTAR)
-- Ejecutar solo en la base v2 (VERTEX_DEMO / VERTEX_V2) con login administrador:
--   sqlcmd -S localhost -E -C -d <BASE> -I -f 65001 -i V092__censado_unico_cierre_lote.sql
-- QUE HACE (una transaccion, XACT_ABORT, TRY/CATCH con ROLLBACK; idempotente): produccion.CierresLote deja UN SOLO total censado.
--   1. Agrega m2_censado DECIMAL(12,2) NULL.
--   2. La llena con m2_censado_primera + _segunda + _rotura + _tercera (ISNULL a 0; NULL si las cuatro son NULL).
--   3. Quita m2_censado_primera, _segunda, _tercera y _rotura (antes, defaults, checks, indices y estadisticas que las usen, por SQL dinamico).
--   El disparador INSTEAD OF UPDATE/DELETE de la tabla (inmutabilidad; en modo demo deja pasar) se guarda, se quita para el UPDATE y se recrea al final
--   con el mismo nombre y m2_censado en lugar de las cuatro columnas. Los m2_digitado_* no se tocan.
--   Los m2_censado por calidad eran inventados por el minado: el sensor solo cuenta piezas. Despues del cierre el total sale del conteo (produccion.cerrar_lote).
-- Despues: aplicar_funciones_vistas_y_procedimientos.ps1 con R__produccion.cerrar_lote, R__produccion.obtener_detalle_lote y R__energia.EnergiaProductoLinea
--   (la vista energia.EnergiaProductoLinea ya no puede leer las columnas viejas: aplicarla justo despues de V092).
-- REVERSA: sin reversa limpia (los valores por calidad se pierden); restaurar el respaldo previo de la base.
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
BEGIN TRY
BEGIN TRANSACTION;

-- Guarda de base: modelo v2 con planta.Sistemas y sin esquema v2 (igual que scripts/aplicar_funciones_vistas_y_procedimientos.ps1)
IF OBJECT_ID(N'planta.Sistemas', N'U') IS NULL OR EXISTS (SELECT 1 FROM sys.objects WHERE schema_id = SCHEMA_ID(N'v2'))
    THROW 50898, N'V092: esta base no es el modelo v2 con V089 aplicada (planta.Sistemas y v2 vacio). No se aplica nada.', 1;
IF OBJECT_ID(N'produccion.CierresLote', N'U') IS NULL OR OBJECT_ID(N'sistema.MigracionesAplicadas', N'U') IS NULL
    THROW 50898, N'V092: faltan produccion.CierresLote o sistema.MigracionesAplicadas (aplicar antes V089).', 1;

IF COL_LENGTH(N'produccion.CierresLote', N'm2_censado_primera') IS NULL AND COL_LENGTH(N'produccion.CierresLote', N'm2_censado') IS NOT NULL
    PRINT N'V092: ya aplicada (no hay columnas censadas por calidad); no se hace nada.';
ELSE
BEGIN
    IF COL_LENGTH(N'produccion.CierresLote', N'm2_censado_primera') IS NULL
        THROW 50898, N'V092: estado inesperado de produccion.CierresLote (sin m2_censado ni m2_censado_primera).', 1;

    -- Disparador(es) de la tabla: guardar nombre y quitar (el UPDATE de abajo seria interceptado)
    DECLARE @trg SYSNAME = (SELECT TOP (1) tr.name FROM sys.triggers tr WHERE tr.parent_id = OBJECT_ID(N'produccion.CierresLote'));
    DECLARE @trg_n INT = (SELECT COUNT(*) FROM sys.triggers tr WHERE tr.parent_id = OBJECT_ID(N'produccion.CierresLote'));
    IF @trg_n > 1 THROW 50898, N'V092: CierresLote tiene mas de un disparador; revisar antes de aplicar.', 1;
    DECLARE @sql NVARCHAR(MAX);
    IF @trg IS NOT NULL
    BEGIN
        SET @sql = N'DROP TRIGGER produccion.' + QUOTENAME(@trg);
        EXEC (@sql);
    END;

    -- 1) columna nueva y 2) relleno (en lotes dinamicos distintos: ADD y UPDATE de la misma columna no caben en un mismo lote)
    IF COL_LENGTH(N'produccion.CierresLote', N'm2_censado') IS NULL
        EXEC (N'ALTER TABLE produccion.CierresLote ADD m2_censado DECIMAL(12, 2) NULL;');
    EXEC (N'UPDATE produccion.CierresLote
            SET m2_censado = CASE WHEN m2_censado_primera IS NULL AND m2_censado_segunda IS NULL AND m2_censado_tercera IS NULL AND m2_censado_rotura IS NULL
                                  THEN NULL
                                  ELSE CAST(ISNULL(m2_censado_primera, 0) + ISNULL(m2_censado_segunda, 0) + ISNULL(m2_censado_tercera, 0) + ISNULL(m2_censado_rotura, 0) AS DECIMAL(12, 2)) END
            WHERE m2_censado IS NULL;');

    -- 3) quitar dependientes y columnas
    CREATE TABLE #cols (nombre SYSNAME COLLATE DATABASE_DEFAULT NOT NULL PRIMARY KEY);
    INSERT INTO #cols VALUES (N'm2_censado_primera'), (N'm2_censado_segunda'), (N'm2_censado_tercera'), (N'm2_censado_rotura');
    DECLARE @obj INT = OBJECT_ID(N'produccion.CierresLote');

    SET @sql = N'';
    -- defaults
    SELECT @sql += N'ALTER TABLE produccion.CierresLote DROP CONSTRAINT ' + QUOTENAME(dc.name) + N';' + CHAR(10)
    FROM sys.default_constraints dc JOIN sys.columns c ON c.object_id = dc.parent_object_id AND c.column_id = dc.parent_column_id
    WHERE dc.parent_object_id = @obj AND c.name IN (SELECT nombre FROM #cols);
    -- checks que mencionen alguna de las columnas (de columna o de tabla)
    SELECT @sql += N'ALTER TABLE produccion.CierresLote DROP CONSTRAINT ' + QUOTENAME(cc.name) + N';' + CHAR(10)
    FROM sys.check_constraints cc
    WHERE cc.parent_object_id = @obj AND EXISTS (SELECT 1 FROM #cols k WHERE cc.definition LIKE N'%' + k.nombre + N'%');
    -- indices (no la clave primaria; la PK es lote_id, version) que usen las columnas
    SELECT @sql += N'DROP INDEX ' + QUOTENAME(i.name) + N' ON produccion.CierresLote;' + CHAR(10)
    FROM sys.indexes i
    WHERE i.object_id = @obj AND i.is_primary_key = 0 AND i.is_unique_constraint = 0 AND i.type > 0
      AND EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                  WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND c.name IN (SELECT nombre FROM #cols));
    -- restricciones UNIQUE que las usen
    SELECT @sql += N'ALTER TABLE produccion.CierresLote DROP CONSTRAINT ' + QUOTENAME(i.name) + N';' + CHAR(10)
    FROM sys.indexes i
    WHERE i.object_id = @obj AND i.is_unique_constraint = 1
      AND EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                  WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND c.name IN (SELECT nombre FROM #cols));
    -- estadisticas creadas a mano o automaticas sobre ellas (las de indices se van con el indice)
    SELECT @sql += N'DROP STATISTICS produccion.CierresLote.' + QUOTENAME(s.name) + N';' + CHAR(10)
    FROM sys.stats s
    WHERE s.object_id = @obj AND NOT EXISTS (SELECT 1 FROM sys.indexes i WHERE i.object_id = s.object_id AND i.name = s.name)
      AND EXISTS (SELECT 1 FROM sys.stats_columns sc JOIN sys.columns c ON c.object_id = sc.object_id AND c.column_id = sc.column_id
                  WHERE sc.object_id = s.object_id AND sc.stats_id = s.stats_id AND c.name IN (SELECT nombre FROM #cols));
    IF LEN(@sql) > 0 EXEC (@sql);

    -- columnas calculadas u otros objetos que dependan de ellas: parar con aviso claro en vez de fallar a medias
    IF EXISTS (SELECT 1 FROM sys.computed_columns cc WHERE cc.object_id = @obj AND EXISTS (SELECT 1 FROM #cols k WHERE cc.definition LIKE N'%' + k.nombre + N'%'))
        THROW 50898, N'V092: hay una columna calculada que usa las columnas censadas; revisar antes de aplicar.', 1;

    SET @sql = N'';
    SELECT @sql += N'ALTER TABLE produccion.CierresLote DROP COLUMN ' + QUOTENAME(c.name) + N';' + CHAR(10)
    FROM sys.columns c WHERE c.object_id = @obj AND c.name IN (SELECT nombre FROM #cols);
    EXEC (@sql);

    -- Disparador de inmutabilidad (mismo nombre; en modo demo deja corregir y borrar, como V058/V089)
    IF @trg IS NOT NULL
    BEGIN
        SET @sql = N'CREATE TRIGGER produccion.' + QUOTENAME(@trg) + N' ON produccion.CierresLote INSTEAD OF UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF sistema.modo_demo_activo() = 1
    BEGIN
        IF EXISTS (SELECT 1 FROM inserted)
            UPDATE x SET corrige_motivo = i.corrige_motivo, m2_censado = i.m2_censado,
                m2_digitado_primera = i.m2_digitado_primera, m2_digitado_segunda = i.m2_digitado_segunda, m2_digitado_tercera = i.m2_digitado_tercera, m2_digitado_rotura = i.m2_digitado_rotura,
                kwh_ceros = i.kwh_ceros, horas_marcha_ceros = i.horas_marcha_ceros, ceros_usados = i.ceros_usados, nota = i.nota, cerrado_por = i.cerrado_por, cerrado_en = i.cerrado_en
            FROM produccion.CierresLote x JOIN inserted i ON x.lote_id = i.lote_id AND x.version = i.version;
        ELSE
            DELETE x FROM produccion.CierresLote x JOIN deleted d ON x.lote_id = d.lote_id AND x.version = d.version;
        RETURN;
    END;
    THROW 50400, N''El cierre del lote es inmutable: una correccion es una version nueva con su motivo.'', 1;
END;';
        EXEC (@sql);
    END;
END;

IF NOT EXISTS (SELECT 1 FROM sistema.MigracionesAplicadas WHERE version = N'V092')
    INSERT INTO sistema.MigracionesAplicadas (version, description, checksum, execution_ms)
    VALUES (N'V092', N'censado_unico_cierre_lote (CierresLote.m2_censado reemplaza m2_censado_primera/segunda/tercera/rotura)', LOWER(CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', N'V092__censado_unico_cierre_lote'), 2)), 0);

COMMIT TRANSACTION;

EXEC (N'SELECT COUNT(*) AS cierres, SUM(CASE WHEN m2_censado IS NULL THEN 1 ELSE 0 END) AS sin_censado, SUM(m2_censado) AS m2_censado_total FROM produccion.CierresLote;');
SELECT tr.name AS disparador FROM sys.triggers tr WHERE tr.parent_id = OBJECT_ID(N'produccion.CierresLote');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
