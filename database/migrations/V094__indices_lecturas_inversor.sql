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
-- V094__indices_lecturas_inversor.sql   (ESCRITA, SIN EJECUTAR)
-- Ejecutar solo en la base v2 (VERTEX_V2 / VERTEX_DEMO) con login administrador:
--   sqlcmd -S localhost -E -C -d <BASE> -I -f 65001 -i V094__indices_lecturas_inversor.sql
-- QUE HACE (idempotente):
--   1. Renombra IX_LectInv5_toma -> IX_LectInv5_inversor en red.LecturasInversor5Min (sp_rename, solo si existe el viejo y no el nuevo).
--   2. ALTER INDEX ALL ... REBUILD WITH (FILLFACTOR = 90, DATA_COMPRESSION = PAGE): corrige la fragmentacion (PK 53 %, nonclustered 28-33 %) y deja
--      holgura para las rafagas atrasadas del ESP32. ONLINE = ON solo si la edicion lo admite (Enterprise/Developer: SERVERPROPERTY('EngineEdition') = 3).
--   3. Registra V094 en sistema.MigracionesAplicadas.
-- IMPORTANTE: despues de aplicar, REAPLICAR los 3 procedimientos que nombraban el indice en WITH (INDEX(...)) (ya editados a IX_LectInv5_inversor):
--   R__bandeja.reatribuir_lecturas_huerfanas.sql, R__bandeja.detectar_cambios_estado.sql, R__red.detectar_interrupciones.sql  (aplicar_funciones_vistas_y_procedimientos.ps1).
--   Entre el rename y la reaplicacion esos 3 fallarian por el hint; aplicar ambos pasos seguidos.
-- REVERSA: EXEC sp_rename N'red.LecturasInversor5Min.IX_LectInv5_inversor', N'IX_LectInv5_toma', N'INDEX'; (y volver a aplicar los R__ anteriores).
--          El rebuild no necesita reversa (sin cambio de datos).
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
BEGIN TRY

IF OBJECT_ID(N'red.LecturasInversor5Min', N'U') IS NULL OR OBJECT_ID(N'sistema.MigracionesAplicadas', N'U') IS NULL
    THROW 50899, N'V094: faltan red.LecturasInversor5Min o sistema.MigracionesAplicadas (aplicar antes V089).', 1;

-- 1) rename
IF EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'red.LecturasInversor5Min') AND name = N'IX_LectInv5_toma')
   AND NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'red.LecturasInversor5Min') AND name = N'IX_LectInv5_inversor')
    EXEC sp_rename N'red.LecturasInversor5Min.IX_LectInv5_toma', N'IX_LectInv5_inversor', N'INDEX';
ELSE
    PRINT N'V094: rename ya aplicado o indice origen ausente.';

-- 2) rebuild (ONLINE solo en Enterprise/Developer)
DECLARE @online NVARCHAR(10) = CASE WHEN CAST(SERVERPROPERTY('EngineEdition') AS INT) = 3 THEN N'ON' ELSE N'OFF' END;
DECLARE @sql NVARCHAR(MAX) = N'ALTER INDEX ALL ON red.LecturasInversor5Min REBUILD WITH (FILLFACTOR = 90, DATA_COMPRESSION = PAGE, SORT_IN_TEMPDB = ON, ONLINE = ' + @online + N');';
EXEC (@sql);

-- 3) registro
IF NOT EXISTS (SELECT 1 FROM sistema.MigracionesAplicadas WHERE version = N'V094')
    INSERT INTO sistema.MigracionesAplicadas (version, description, checksum, execution_ms)
    VALUES (N'V094', N'indices_lecturas_inversor (rename IX_LectInv5_toma -> IX_LectInv5_inversor; rebuild fillfactor 90 PAGE)', LOWER(CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', N'V094__indices_lecturas_inversor'), 2)), 0);

SELECT i.name, i.fill_factor, p.data_compression_desc
FROM sys.indexes i JOIN sys.partitions p ON p.object_id = i.object_id AND p.index_id = i.index_id
WHERE i.object_id = OBJECT_ID(N'red.LecturasInversor5Min');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
