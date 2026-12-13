SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- V048__espacio_lecturas_nodo_y_crudo.sql   (F07, espacio)
-- ESCRITA, SIN APLICAR. Ejecutar con: sqlcmd -S localhost -E -d VERTEX_PRUEBA -I -i V048__espacio_lecturas_nodo_y_crudo.sql
-- Solo mantenimiento fisico: NO hace UPDATE/INSERT/DELETE de datos, NO cambia columnas ni procedimientos,
-- NO dispara los triggers de inalterable. Resultados de los procedimientos identicos.
--
-- CIFRAS MEDIDAS ANTES (VERTEX_PRUEBA, 12/12/2026):
--   LecturasNodo5min (1.857.228 filas): reservado 476 MB, usado 112 MB (reserva muerta ~364 MB).
--     PK_LectNodo5 y IX_LectNodo5_recibido ya figuran en PAGE; el DMV de estimacion da ~-23 MB mas al reconstruir.
--   RegistrosOriginales (16.939 filas): 48 MB en fila + 312 MB LOB. payload_comprimido ya es varbinary(max)
--     con gzip (media 18,8 KB; 303 MB) y raw_payload es NULL en las 16.939 filas: el LOB NO se puede comprimir
--     mas (PAGE no toca LOB; gzip sobre gzip no gana). Fragmentacion LOB 0 %; en fila 98,6 %.
--   LecturasInversor5min: IX_LectInv5_toma (44 MB) NO SE QUITA: R__sp_vx_huerfanas_reatribuir lo usa por nombre
--     (WITH (INDEX (IX_LectInv5_toma)), lineas 56 y 58) para el seek por toma sin equipo. Esta migracion no toca esa tabla.
--
-- QUE HACE
--   Parte 1: LecturasNodo5min -> ALTER INDEX ALL REBUILD WITH (DATA_COMPRESSION = PAGE) si hay reserva muerta
--            (> 20 MB) o algun indice sin PAGE. Ahorro esperado ~-340 a -365 MB de reservado.
--   Parte 2: RegistrosOriginales -> REORGANIZE (LOB_COMPACTION = ON) de sus indices (en linea, sin rehacer los 312 MB
--            de LOB). Ahorro esperado ~0 a -5 MB (la ganancia real exige quitar gzip o purgar crudo: ver propuesta).
--   Parte 3: verificacion: conteos de filas de TODAS las tablas de usuario antes = despues (THROW si difieren)
--            y DBCC CHECKTABLE (solo las 3 tablas).
--
-- PROPUESTA APARTE (NO incluida): purgar o archivar RegistrosOriginales.payload_comprimido pasada la ventana de
--   retencion del crudo (hoy 362 MB, 16.939 paquetes) y quitar la columna raw_payload (nvarchar(max), todo NULL,
--   no ocupa espacio). Cambia datos/columnas y procedimientos (captura_lote_recibir, minado_*), va en otra migracion.
--
-- REQUISITOS: respaldo .bak reciente antes (ver respaldos/). Espacio libre en disco ~ 150 MB (el REBUILD escribe una copia
--   de ~112 MB antes de liberar). Modelo de recuperacion SIMPLE (comprobado), log pequeno. Sin ONLINE=ON (Express no lo admite);
--   el REBUILD bloquea la tabla: ejecutar sin captura activa ni minado en curso.
-- IDEMPOTENTE: una segunda ejecucion no reconstruye (reserva muerta < 20 MB y todo en PAGE).
-- REVERSA: no hay cambio logico. Para quitar la compresion: ALTER INDEX ALL ON dbo.LecturasNodo5min REBUILD
--   WITH (DATA_COMPRESSION = NONE) (no recomendado, +~60 MB). El espacio liberado no se "devuelve".
-- Como V045/V046/V047, NO inserta en schema_migrations.
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

IF DB_NAME() <> N'VERTEX_PRUEBA'
BEGIN
    RAISERROR(N'V048: solo se ejecuta en VERTEX_PRUEBA (base actual: %s).', 16, 1, N'otra');
    SET NOEXEC ON;
END
GO

-- Conteos de filas antes (metadatos exactos para tablas con indice agrupado o heap)
IF OBJECT_ID(N'tempdb..#cnt_antes') IS NOT NULL DROP TABLE #cnt_antes;
SELECT s.object_id, QUOTENAME(OBJECT_SCHEMA_NAME(s.object_id)) + N'.' + QUOTENAME(OBJECT_NAME(s.object_id)) AS tabla,
       SUM(s.row_count) AS filas
INTO #cnt_antes
FROM sys.dm_db_partition_stats s
JOIN sys.tables t ON t.object_id = s.object_id
WHERE s.index_id IN (0, 1)
GROUP BY s.object_id;

-- Tamano antes
IF OBJECT_ID(N'tempdb..#tam') IS NOT NULL DROP TABLE #tam;
CREATE TABLE #tam (momento varchar(8), tabla sysname, reservado_mb decimal(12,1), usado_mb decimal(12,1));
INSERT INTO #tam
SELECT 'ANTES', OBJECT_NAME(p.object_id), SUM(a.total_pages) * 8 / 1024.0, SUM(a.used_pages) * 8 / 1024.0
FROM sys.partitions p
JOIN sys.allocation_units a ON a.container_id = CASE WHEN a.type = 2 THEN p.partition_id ELSE p.hobt_id END
WHERE p.object_id IN (OBJECT_ID(N'dbo.LecturasNodo5min'), OBJECT_ID(N'dbo.RegistrosOriginales'), OBJECT_ID(N'dbo.LecturasInversor5min'))
GROUP BY p.object_id;
SELECT * FROM #tam WHERE momento = 'ANTES' ORDER BY tabla;
GO

-- ============================================================
-- Parte 1: LecturasNodo5min (reserva muerta + PAGE)
-- ============================================================
BEGIN TRY
    DECLARE @res_mb decimal(12,1), @uso_mb decimal(12,1), @sin_page int;
    SELECT @res_mb = SUM(a.total_pages) * 8 / 1024.0, @uso_mb = SUM(a.used_pages) * 8 / 1024.0
    FROM sys.partitions p
    JOIN sys.allocation_units a ON a.container_id = CASE WHEN a.type = 2 THEN p.partition_id ELSE p.hobt_id END
    WHERE p.object_id = OBJECT_ID(N'dbo.LecturasNodo5min');
    SELECT @sin_page = COUNT(*) FROM sys.partitions
    WHERE object_id = OBJECT_ID(N'dbo.LecturasNodo5min') AND data_compression_desc <> N'PAGE';

    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.LecturasNodo5min') AND index_id = 1)
        THROW 50480, N'V048: LecturasNodo5min sin indice agrupado; no se toca.', 1;

    IF (@res_mb - @uso_mb) > 20 OR @sin_page > 0
    BEGIN
        PRINT N'V048 parte 1: reconstruyendo LecturasNodo5min (reservado ' + CAST(@res_mb AS nvarchar(20))
              + N' MB, usado ' + CAST(@uso_mb AS nvarchar(20)) + N' MB, particiones sin PAGE ' + CAST(@sin_page AS nvarchar(10)) + N').';
        ALTER INDEX ALL ON dbo.LecturasNodo5min REBUILD WITH (DATA_COMPRESSION = PAGE, ONLINE = OFF, SORT_IN_TEMPDB = OFF);
    END
    ELSE PRINT N'V048 parte 1: ya compacta y en PAGE; sin cambios.';
END TRY
BEGIN CATCH
    DECLARE @m1 nvarchar(2000) = N'V048 parte 1 fallo: ' + ERROR_MESSAGE();
    THROW 50481, @m1, 1;
END CATCH
GO

-- ============================================================
-- Parte 2: RegistrosOriginales (solo lo que no rompe nada: compactar LOB y pagina en fila)
-- No se cambia payload_comprimido ni raw_payload. REORGANIZE no bloquea la tabla y no necesita ONLINE.
-- ============================================================
BEGIN TRY
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.RegistrosOriginales') AND index_id = 1)
        THROW 50482, N'V048: RegistrosOriginales sin indice agrupado; no se toca.', 1;
    ALTER INDEX ALL ON dbo.RegistrosOriginales REORGANIZE WITH (LOB_COMPACTION = ON);
    PRINT N'V048 parte 2: REORGANIZE con LOB_COMPACTION hecho en RegistrosOriginales.';
END TRY
BEGIN CATCH
    DECLARE @m2 nvarchar(2000) = N'V048 parte 2 fallo: ' + ERROR_MESSAGE();
    THROW 50483, @m2, 1;
END CATCH
GO

-- ============================================================
-- Parte 3: verificacion
-- ============================================================
INSERT INTO #tam
SELECT 'DESPUES', OBJECT_NAME(p.object_id), SUM(a.total_pages) * 8 / 1024.0, SUM(a.used_pages) * 8 / 1024.0
FROM sys.partitions p
JOIN sys.allocation_units a ON a.container_id = CASE WHEN a.type = 2 THEN p.partition_id ELSE p.hobt_id END
WHERE p.object_id IN (OBJECT_ID(N'dbo.LecturasNodo5min'), OBJECT_ID(N'dbo.RegistrosOriginales'), OBJECT_ID(N'dbo.LecturasInversor5min'))
GROUP BY p.object_id;
SELECT d.tabla, a.reservado_mb AS reservado_antes_mb, d.reservado_mb AS reservado_despues_mb,
       d.reservado_mb - a.reservado_mb AS diferencia_mb, d.usado_mb AS usado_despues_mb
FROM #tam d JOIN #tam a ON a.tabla = d.tabla AND a.momento = 'ANTES'
WHERE d.momento = 'DESPUES' ORDER BY d.tabla;

EXEC sp_spaceused N'dbo.LecturasNodo5min';
EXEC sp_spaceused N'dbo.RegistrosOriginales';

-- Conteos: deben ser identicos
DECLARE @dif int;
SELECT @dif = COUNT(*)
FROM #cnt_antes a
JOIN (SELECT s.object_id, SUM(s.row_count) AS filas FROM sys.dm_db_partition_stats s
      WHERE s.index_id IN (0, 1) GROUP BY s.object_id) d ON d.object_id = a.object_id
WHERE d.filas <> a.filas;
IF @dif > 0
    THROW 50484, N'V048: los conteos de filas cambiaron en alguna tabla. REVISAR.', 1;
PRINT N'V048 parte 3: conteos de filas de todas las tablas de usuario iguales a los de antes.';

DBCC CHECKTABLE (N'dbo.LecturasNodo5min') WITH NO_INFOMSGS;
DBCC CHECKTABLE (N'dbo.RegistrosOriginales') WITH NO_INFOMSGS;
PRINT N'V048 terminada.';
GO
SET NOEXEC OFF;
GO
