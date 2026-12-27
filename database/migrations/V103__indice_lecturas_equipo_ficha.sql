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
-- V103__indice_lecturas_equipo_ficha.sql   (aplicada en VERTEX_V2 el 27/12/2026)
-- Ejecutar en la base v2 (VERTEX_V2 / VERTEX_DEMO) con login administrador, despues de V102:
--   sqlcmd -S localhost -E -C -d <BASE> -I -f 65001 -b -i V103__indice_lecturas_equipo_ficha.sql
-- QUE HACE (idempotente): reconstruye red.LecturasInversor5Min.IX_LectInv5_equipo (equipo_num, instante) agregando al INCLUDE
--   frec_prom_chz, pot_prom_w y bus_dc_prom_v, para que la Ficha de un equipo no tenga que ir a la tabla.
--   Si las tres columnas ya estan incluidas no reconstruye; solo registra V103 si falta. Se conservan PAGE, FILLFACTOR 90 (V094) y PRIMARY.
--   No cambia datos ni tablas; el nombre del indice no cambia (los WITH (INDEX(...)) siguen validos).
-- EFECTO: ONLINE = ON solo en Enterprise/Developer (SERVERPROPERTY('EngineEdition') = 3). Sin ONLINE (Express) la reconstruccion
--   BLOQUEA las escrituras en la tabla (y las lecturas que usen este indice) hasta que termina. SORT_IN_TEMPDB = ON: tempdb necesita holgura.
-- REVERSA (manual; recrea la lista anterior y borra el registro; en Enterprise/Developer puede agregarse ONLINE = ON):
--   CREATE NONCLUSTERED INDEX IX_LectInv5_equipo ON red.LecturasInversor5Min (equipo_num, instante)
--       INCLUDE (seg_marcha, atraso_min, energia_wh, corr_prom_ca, arranques, temp_motor_prom_dc, sonda_id)
--       WITH (DROP_EXISTING = ON, FILLFACTOR = 90, DATA_COMPRESSION = PAGE, SORT_IN_TEMPDB = ON) ON [PRIMARY];
--   DELETE sistema.MigracionesAplicadas WHERE version = N'V103';
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
BEGIN TRY

IF OBJECT_ID(N'sistema.MigracionesAplicadas', N'U') IS NULL
   OR NOT EXISTS (SELECT 1 FROM sistema.MigracionesAplicadas WHERE version = N'V102')
    THROW 50899, N'V103: falta V102 en sistema.MigracionesAplicadas (aplicar antes V102).', 1;

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'red.LecturasInversor5Min') AND name = N'IX_LectInv5_equipo')
    THROW 50899, N'V103: no existe el indice IX_LectInv5_equipo en red.LecturasInversor5Min.', 1;

BEGIN TRANSACTION;

IF (SELECT COUNT(*)
      FROM sys.indexes i
      JOIN sys.index_columns ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id
      JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
     WHERE i.object_id = OBJECT_ID(N'red.LecturasInversor5Min') AND i.name = N'IX_LectInv5_equipo'
       AND ic.is_included_column = 1
       AND c.name IN (N'frec_prom_chz', N'pot_prom_w', N'bus_dc_prom_v')) < 3
BEGIN
    DECLARE @online NVARCHAR(3) = CASE WHEN CAST(SERVERPROPERTY('EngineEdition') AS INT) = 3 THEN N'ON' ELSE N'OFF' END;
    DECLARE @sql NVARCHAR(MAX) = N'CREATE NONCLUSTERED INDEX IX_LectInv5_equipo ON red.LecturasInversor5Min (equipo_num, instante)
        INCLUDE (seg_marcha, atraso_min, energia_wh, corr_prom_ca, arranques, temp_motor_prom_dc, sonda_id, frec_prom_chz, pot_prom_w, bus_dc_prom_v)
        WITH (DROP_EXISTING = ON, FILLFACTOR = 90, DATA_COMPRESSION = PAGE, SORT_IN_TEMPDB = ON, ONLINE = ' + @online + N') ON [PRIMARY];';
    EXEC (@sql);
END
ELSE
    PRINT N'V103: el indice ya incluye las tres columnas; no se reconstruye.';

IF NOT EXISTS (SELECT 1 FROM sistema.MigracionesAplicadas WHERE version = N'V103')
    INSERT INTO sistema.MigracionesAplicadas (version, description, checksum, execution_ms)
    VALUES (N'V103', N'indice_lecturas_equipo_ficha', LOWER(CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', N'V103__indice_lecturas_equipo_ficha'), 2)), 0);
COMMIT TRANSACTION;

-- Comprobacion: columnas (clave e incluidas), compresion y tamano
SELECT c.name AS columna, ic.key_ordinal AS orden_clave, ic.is_included_column AS incluida
FROM sys.indexes i
JOIN sys.index_columns ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id
JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
WHERE i.object_id = OBJECT_ID(N'red.LecturasInversor5Min') AND i.name = N'IX_LectInv5_equipo'
ORDER BY ic.is_included_column, ic.key_ordinal, ic.index_column_id;

SELECT i.name, i.fill_factor, p.data_compression_desc AS compresion,
       CAST(SUM(s.used_page_count) * 8 / 1024.0 AS DECIMAL(12, 1)) AS tamano_mb
FROM sys.indexes i
JOIN sys.partitions p ON p.object_id = i.object_id AND p.index_id = i.index_id
JOIN sys.dm_db_partition_stats s ON s.partition_id = p.partition_id
WHERE i.object_id = OBJECT_ID(N'red.LecturasInversor5Min') AND i.name = N'IX_LectInv5_equipo'
GROUP BY i.name, i.fill_factor, p.data_compression_desc;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
