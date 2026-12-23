:on error exit
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- V099__indice_piezas_por_caja.sql
-- Ejecutar en la base v2 (VERTEX_V2 / VERTEX_DEMO) con login administrador:
--   sqlcmd -S localhost -E -C -d <BASE> -I -f 65001 -b -i V099__indice_piezas_por_caja.sql
-- QUE HACE (idempotente): IX_LectNodo5_caja_instante (caja_num, instante) de red.LecturasNodo5Min incluye ademas la columna piezas.
--   Produccion suma las piezas de las 6 cajas con sensor por rango de fechas; sin piezas en el indice, SQL Server recorria las 50 cajas.
--   Mismo nombre y misma clave: quien ya lo usa (arbol, detectores) no cambia. No cambia datos. Bloquea la tabla mientras se
--   reconstruye (unos segundos).
-- REVERSA: CREATE NONCLUSTERED INDEX IX_LectNodo5_caja_instante ON red.LecturasNodo5Min (caja_num, instante)
--   WITH (DROP_EXISTING = ON, DATA_COMPRESSION = PAGE); DELETE sistema.MigracionesAplicadas WHERE version = N'V099'.
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
BEGIN TRY
BEGIN TRANSACTION;
DECLARE @idx INT = (SELECT index_id FROM sys.indexes WHERE object_id = OBJECT_ID(N'red.LecturasNodo5Min') AND name = N'IX_LectNodo5_caja_instante');
IF @idx IS NULL
    THROW 50899, N'V099: no existe el indice IX_LectNodo5_caja_instante en red.LecturasNodo5Min.', 1;
IF NOT EXISTS (SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
               WHERE ic.object_id = OBJECT_ID(N'red.LecturasNodo5Min') AND ic.index_id = @idx AND c.name = N'piezas')
    CREATE NONCLUSTERED INDEX IX_LectNodo5_caja_instante ON red.LecturasNodo5Min (caja_num, instante) INCLUDE (piezas)
    WITH (DROP_EXISTING = ON, DATA_COMPRESSION = PAGE);
IF NOT EXISTS (SELECT 1 FROM sistema.MigracionesAplicadas WHERE version = N'V099')
    INSERT INTO sistema.MigracionesAplicadas (version, description, checksum, execution_ms)
    VALUES (N'V099', N'indice_piezas_por_caja', LOWER(CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', N'V099__indice_piezas_por_caja'), 2)), 0);
COMMIT TRANSACTION;
SELECT i.name, SUM(p.used_page_count) * 8 / 1024 AS mb FROM sys.indexes i JOIN sys.dm_db_partition_stats p ON p.object_id = i.object_id AND p.index_id = i.index_id
WHERE i.object_id = OBJECT_ID(N'red.LecturasNodo5Min') GROUP BY i.name;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
