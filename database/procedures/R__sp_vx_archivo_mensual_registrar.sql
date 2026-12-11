SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_archivo_mensual_registrar.sql  (F07 / S2 etapa 3, V027)
-- Registra el archivo comprimido de un mes (lo exporta el backend, domains/retencion): un DATOS_5MIN por linea (o por planta
-- con @linea NULL) y mes con todo el detalle de 5 min, y la GRAFICA si se archiva. Solo ADMINISTRADOR (50403).
--   @mes, @tipo ('DATOS_5MIN' | 'GRAFICA'), @nombre_archivo, @huella_sha256 (BINARY(32), SHA-256 del archivo comprimido),
--   @tamano_bytes (> 0), @filas (filas de detalle que contiene; Σ de DATOS_5MIN debe igualar a filas_detalle del mes),
--   @tablas_incluidas (p. ej. 'LecturasInversor5min,LecturasNodo5min,EstadoRegistros'), @version_formato (encabezado con escalas).
--   @linea: numero de linea (NULL = archivo de planta); @planta_id: NULL = la de la linea o la unica planta.
-- El mes debe estar COMPILADO (50404 si no existe; 50409 si ya esta ARCHIVADO o PURGADO).
-- [S2] Registrar de nuevo el mismo (planta, mes, linea, tipo) REEMPLAZA la fila (re-exportacion mientras el mes sigue
--   COMPILADO): las copias ya registradas pierden su verificacion (huella_ok y verificado_en NULL) porque el archivo cambio.
--   ArchivosMensuales y CopiasArchivoMensual nunca se borran.
-- Audita ARCHIVO_MENSUAL_REGISTRAR. Devuelve 1 fila: archivo_id, planta_id, mes, linea, tipo, reemplazado (0/1).
-- Re-ejecutable. Requiere V027.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_archivo_mensual_registrar
    @actor_id         UNIQUEIDENTIFIER,
    @mes              DATE,
    @tipo             VARCHAR(12),
    @nombre_archivo   NVARCHAR(200),
    @huella_sha256    BINARY(32),
    @tamano_bytes     BIGINT,
    @filas            BIGINT,
    @tablas_incluidas VARCHAR(200),
    @version_formato  VARCHAR(20),
    @linea            INT = NULL,
    @planta_id        UNIQUEIDENTIFIER = NULL,
    @ip_origen        VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = CONCAT(CONVERT(CHAR(7), @mes, 126), N' ', @tipo);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'ARCHIVO_MENSUAL_REGISTRAR', 'ArchivosMensuales', @id_texto, @ip_origen,
                                         @username OUTPUT, @contexto OUTPUT;

    IF @mes IS NULL OR @tipo IS NULL OR @tipo NOT IN ('DATOS_5MIN', 'GRAFICA')
        THROW 50400, N'Indica el mes y el tipo de archivo (DATOS_5MIN o GRAFICA).', 1;
    SET @mes = DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1);
    SET @nombre_archivo = LTRIM(RTRIM(ISNULL(@nombre_archivo, N'')));
    IF @nombre_archivo = N'' OR @huella_sha256 IS NULL OR ISNULL(@tamano_bytes, 0) <= 0 OR ISNULL(@filas, -1) < 0
       OR ISNULL(LTRIM(RTRIM(@tablas_incluidas)), '') = '' OR ISNULL(LTRIM(RTRIM(@version_formato)), '') = ''
        THROW 50400, N'Faltan datos del archivo: nombre, huella, tamano, filas, tablas o version.', 1;

    DECLARE @linea_id UNIQUEIDENTIFIER, @planta UNIQUEIDENTIFIER = @planta_id;
    IF @linea IS NOT NULL
    BEGIN
        SELECT TOP (1) @linea_id = l.linea_id, @planta = l.planta_id
        FROM dbo.Lineas l JOIN dbo.Plantas p ON p.planta_id = l.planta_id
        WHERE l.numero = @linea AND (@planta_id IS NULL OR l.planta_id = @planta_id)
        ORDER BY p.planta_num;
        IF @linea_id IS NULL THROW 50400, N'La linea no existe.', 1;
    END
    ELSE IF @planta IS NULL
    BEGIN
        IF (SELECT COUNT(*) FROM dbo.Plantas) = 1 SELECT @planta = planta_id FROM dbo.Plantas;
        ELSE THROW 50400, N'Indica la planta del archivo.', 1;
    END
    IF NOT EXISTS (SELECT 1 FROM dbo.Plantas WHERE planta_id = @planta)
        THROW 50400, N'La planta no existe.', 1;

    DECLARE @estado VARCHAR(10) = (SELECT estado FROM dbo.CompilacionesMensuales WHERE mes = @mes);
    IF @estado IS NULL THROW 50404, N'El mes no esta compilado.', 1;
    IF @estado <> 'COMPILADO' AND (@estado = 'PURGADO' OR dbo.fn_vx_modo_demo() = 0) THROW 50409,   -- [V039] modo demo (dec. 115): un mes ARCHIVADO se puede volver a registrar; el PURGADO no
         N'El mes ya esta archivado o purgado: sus archivos no se cambian.', 1;

    BEGIN TRANSACTION;
    DECLARE @archivo_id INT, @reemplazado BIT = 0, @antes NVARCHAR(MAX);
    SELECT @archivo_id = archivo_id,
           @antes = (SELECT a.nombre_archivo, CONVERT(VARCHAR(64), a.huella_sha256, 2) AS huella, a.tamano_bytes, a.filas FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)
    FROM dbo.ArchivosMensuales a WITH (UPDLOCK, HOLDLOCK)
    WHERE a.planta_id = @planta AND a.mes = @mes AND a.tipo = @tipo AND (a.linea_id = @linea_id OR (a.linea_id IS NULL AND @linea_id IS NULL));

    IF @archivo_id IS NULL
    BEGIN
        INSERT INTO dbo.ArchivosMensuales (planta_id, mes, linea_id, tipo, nombre_archivo, huella_sha256, tamano_bytes, filas, tablas_incluidas, version_formato, generado_por)
        VALUES (@planta, @mes, @linea_id, @tipo, @nombre_archivo, @huella_sha256, @tamano_bytes, @filas, @tablas_incluidas, @version_formato, @actor_id);
        SET @archivo_id = SCOPE_IDENTITY();
    END
    ELSE
    BEGIN
        SET @reemplazado = 1;
        UPDATE dbo.ArchivosMensuales
        SET nombre_archivo = @nombre_archivo, huella_sha256 = @huella_sha256, tamano_bytes = @tamano_bytes, filas = @filas,
            tablas_incluidas = @tablas_incluidas, version_formato = @version_formato, generado_en = SYSUTCDATETIME(), generado_por = @actor_id
        WHERE archivo_id = @archivo_id;
        UPDATE dbo.CopiasArchivoMensual
        SET huella_ok = NULL, verificado_en = NULL,
            nota = LEFT(CONCAT(N'Archivo regenerado el ', CONVERT(CHAR(16), SYSUTCDATETIME(), 120), N' UTC: verificar de nuevo. ', ISNULL(nota, N'')), 300)
        WHERE archivo_id = @archivo_id;
    END

    DECLARE @nuevo NVARCHAR(MAX) = (SELECT @nombre_archivo AS nombre_archivo, CONVERT(VARCHAR(64), @huella_sha256, 2) AS huella, @tamano_bytes AS tamano_bytes, @filas AS filas, @tipo AS tipo FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @motivo NVARCHAR(300) = LEFT(CONCAT(N'Archivo ', @tipo, N' del mes ', CONVERT(CHAR(7), @mes, 126), CASE WHEN @linea IS NULL THEN N' (planta)' ELSE CONCAT(N', linea ', @linea) END,
                                                CASE WHEN @reemplazado = 1 THEN N' (reemplazo)' ELSE N'' END), 300);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'ARCHIVO_MENSUAL_REGISTRAR', 'ArchivosMensuales', @id_texto, @antes, @nuevo, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT @archivo_id AS archivo_id, @planta AS planta_id, @mes AS mes, @linea AS linea, @tipo AS tipo, @reemplazado AS reemplazado;
END
GO
