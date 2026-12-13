SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'Solo se aplica en VERTEX_V2.', 16, 1);
    SET NOEXEC ON;
END;
GO


-- ============================================================
-- R__sp_vx_espacio_obtener_v2.sql
-- Espacio de la base y del disco (V016). Devuelve UNA fila:
--   datos_usados_mb, datos_archivo_mb, log_usados_mb, log_archivo_mb,
--   disco_total_mb (NULL sin permiso), disco_libre_mb (NULL sin permiso),
--   reserva_mb, capacidad_mb, porcentaje (DECIMAL(5,1)), limite ('DISCO' | 'LIMITE_10GB'),
--   umbral_pct (NULL = nunca), ultima_compilacion (DATE), ultima_purga_utc.
--   [S2 etapa 3] Agregadas al final: meta_pct (retencion_meta_pct, NULL si no esta) y meses_con_detalle (meses
--   COMPILADO o ARCHIVADO: su detalle de 5 min sigue en la base). umbral y meta se leen con fn_vx_parametro.
-- reserva = datos_usados + 2048 (un respaldo + 2 GB de log).
-- capacidad = MIN(10240, datos_usados + disco_libre - reserva); sin permiso para
--   sys.dm_os_volume_stats: 10240 y limite 'LIMITE_10GB'.
--   LIMITE_10GB: limite operativo de 10 GB por base, fijado por el servidor (decision del usuario del 03/12/2026),
--   no es un tope del producto.
-- Parametros opcionales (uso interno de sp_vx_purga_ejecutar): @porcentaje_out,
--   @umbral_out y @silencioso = 1 (no devuelve el conjunto de resultados).
-- Re-ejecutable. Requiere V016.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_espacio_obtener_v2
    @porcentaje_out DECIMAL(5, 1) = NULL OUTPUT,
    @umbral_out     INT           = NULL OUTPUT,
    @silencioso     BIT           = 0
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @datos_usados DECIMAL(14, 1), @datos_archivo DECIMAL(14, 1),
            @log_usados DECIMAL(14, 1), @log_archivo DECIMAL(14, 1),
            @disco_total DECIMAL(14, 1) = NULL, @disco_libre DECIMAL(14, 1) = NULL;

    SELECT @datos_usados  = SUM(CAST(FILEPROPERTY(name, 'SpaceUsed') AS BIGINT)) / 128.0,
           @datos_archivo = SUM(CAST(size AS BIGINT)) / 128.0
    FROM sys.database_files WHERE type = 0;
    SELECT @log_archivo = SUM(CAST(size AS BIGINT)) / 128.0 FROM sys.database_files WHERE type = 1;
    SET @log_usados = @log_archivo;

    -- Log usado real (necesita VIEW DATABASE STATE): sin permiso se muestra el tamano del archivo
    BEGIN TRY
        DECLARE @sqllog NVARCHAR(400) = N'SELECT @u = used_log_space_in_bytes / 1048576.0 FROM sys.dm_db_log_space_usage';
        DECLARE @u DECIMAL(14, 1);
        EXEC sys.sp_executesql @sqllog, N'@u DECIMAL(14,1) OUTPUT', @u = @u OUTPUT;
        IF @u IS NOT NULL SET @log_usados = @u;
    END TRY
    BEGIN CATCH
    END CATCH

    -- Disco del archivo de datos principal (necesita VIEW SERVER PERFORMANCE STATE)
    BEGIN TRY
        DECLARE @sqldisco NVARCHAR(600) =
            N'SELECT TOP (1) @t = v.total_bytes / 1048576.0, @l = v.available_bytes / 1048576.0
              FROM sys.database_files f CROSS APPLY sys.dm_os_volume_stats(DB_ID(), f.file_id) v
              WHERE f.type = 0 ORDER BY f.file_id';
        DECLARE @t DECIMAL(14, 1), @l DECIMAL(14, 1);
        EXEC sys.sp_executesql @sqldisco, N'@t DECIMAL(14,1) OUTPUT, @l DECIMAL(14,1) OUTPUT', @t = @t OUTPUT, @l = @l OUTPUT;
        SET @disco_total = @t;
        SET @disco_libre = @l;
    END TRY
    BEGIN CATCH
        SET @disco_total = NULL;
        SET @disco_libre = NULL;
    END CATCH

    DECLARE @reserva DECIMAL(14, 1) = @datos_usados + 2048;
    DECLARE @capacidad DECIMAL(14, 1), @limite VARCHAR(12);
    IF @disco_libre IS NULL
    BEGIN
        SET @capacidad = 10240;
        SET @limite = 'LIMITE_10GB';
    END
    ELSE
    BEGIN
        SET @capacidad = @datos_usados + @disco_libre - @reserva;
        IF @capacidad >= 10240 BEGIN SET @capacidad = 10240; SET @limite = 'LIMITE_10GB'; END
        ELSE SET @limite = 'DISCO';
        IF @capacidad < 1 SET @capacidad = 1;
    END

    DECLARE @pct DECIMAL(5, 1) = CASE WHEN @datos_usados * 100.0 / @capacidad > 999.9 THEN 999.9
                                      ELSE CAST(@datos_usados * 100.0 / @capacidad AS DECIMAL(5, 1)) END;

    DECLARE @umbral INT = TRY_CAST(NULLIF(dbo.fn_vx_parametro_v2('retencion_umbral_pct', 'GLOBAL', NULL, NULL), N'') AS INT);
    IF @umbral IS NOT NULL AND @umbral NOT BETWEEN 50 AND 95 SET @umbral = NULL;
    DECLARE @meta INT = TRY_CAST(NULLIF(dbo.fn_vx_parametro_v2('retencion_meta_pct', 'GLOBAL', NULL, NULL), N'') AS INT);

    SET @porcentaje_out = @pct;
    SET @umbral_out = @umbral;

    IF @silencioso = 1 RETURN;

    SELECT @datos_usados  AS datos_usados_mb,
           @datos_archivo AS datos_archivo_mb,
           @log_usados    AS log_usados_mb,
           @log_archivo   AS log_archivo_mb,
           @disco_total   AS disco_total_mb,
           @disco_libre   AS disco_libre_mb,
           @reserva       AS reserva_mb,
           @capacidad     AS capacidad_mb,
           @pct           AS porcentaje,
           @limite        AS limite,
           @umbral        AS umbral_pct,
           (SELECT MAX(mes) FROM v2.ArchivosDetalle WHERE tipo = 'COMPILACION')         AS ultima_compilacion,
           (SELECT MAX(purgado_utc) FROM v2.ArchivosDetalle WHERE tipo = 'COMPILACION') AS ultima_purga_utc,
           @meta          AS meta_pct,
           (SELECT COUNT(*) FROM v2.ArchivosDetalle WHERE tipo = 'COMPILACION' AND estado IN ('COMPILADO', 'ARCHIVADO')) AS meses_con_detalle;
END
GO
