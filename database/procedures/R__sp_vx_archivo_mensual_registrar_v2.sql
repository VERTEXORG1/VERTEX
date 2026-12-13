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
-- R__sp_vx_archivo_mensual_registrar_v2.sql  (F07, esquema v2; requiere V059 v2.ArchivosDetalle)
-- Version _v2 de sp_vx_archivo_mensual_registrar: registra el archivo comprimido de un mes (DATOS_5MIN por linea/planta y mes, o GRAFICA). Solo ADMINISTRADOR (50403).
-- CAMBIOS DE FIRMA: @planta_id (guid) -> @planta_num (tinyint, NULL = la de la linea o la unica planta). @linea sigue siendo el NUMERO de linea (Sistemas.numero; NULL = archivo de planta).
--   El mes debe tener su fila COMPILACION en v2.ArchivosDetalle (antes CompilacionesMensuales): COMPILADO; 50404 si no existe; 50409 si ARCHIVADO o PURGADO (en modo demo el ARCHIVADO se puede volver a registrar).
-- HUELLAS: la huella de un archivo ya registrado solo cambia por re-exportacion mientras el mes sigue COMPILADO (igual que antes); registrar de nuevo REEMPLAZA la fila y las
--   copias pierden su verificacion (copia_*_huella_ok y copia_*_verificado_en NULL, con nota). Nada se borra (trigger TR_v2_ArchivosDetalle_no_borrar).
-- Devuelve 1 fila: archivo_id, planta_num, mes, linea, tipo, reemplazado. Audita ARCHIVO_MENSUAL_REGISTRAR (entidad 'ArchivosDetalle'). Re-ejecutable.
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_archivo_mensual_registrar_v2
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
    @planta_num       TINYINT = NULL,
    @ip_origen        VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = CONCAT(CONVERT(CHAR(7), @mes, 126), N' ', @tipo);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'ARCHIVO_MENSUAL_REGISTRAR', 'ArchivosDetalle', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @mes IS NULL OR @tipo IS NULL OR @tipo NOT IN ('DATOS_5MIN', 'GRAFICA')
        THROW 50400, N'Indica el mes y el tipo de archivo (DATOS_5MIN o GRAFICA).', 1;
    SET @mes = DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1);
    SET @nombre_archivo = LTRIM(RTRIM(ISNULL(@nombre_archivo, N'')));
    IF @nombre_archivo = N'' OR @huella_sha256 IS NULL OR ISNULL(@tamano_bytes, 0) <= 0 OR ISNULL(@filas, -1) < 0
       OR ISNULL(LTRIM(RTRIM(@tablas_incluidas)), '') = '' OR ISNULL(LTRIM(RTRIM(@version_formato)), '') = ''
        THROW 50400, N'Faltan datos del archivo: nombre, huella, tamano, filas, tablas o version.', 1;

    DECLARE @sistema_id SMALLINT, @planta TINYINT = @planta_num;
    IF @linea IS NOT NULL
    BEGIN
        SELECT TOP (1) @sistema_id = s.sistema_id, @planta = sc.planta_num
        FROM v2.Sistemas s JOIN v2.Secciones sc ON sc.seccion_id = s.seccion_id
        WHERE s.numero = @linea AND (@planta_num IS NULL OR sc.planta_num = @planta_num)
        ORDER BY sc.planta_num;
        IF @sistema_id IS NULL THROW 50400, N'La linea no existe.', 1;
    END
    ELSE IF @planta IS NULL
    BEGIN
        IF (SELECT COUNT(*) FROM v2.Plantas) = 1 SELECT @planta = planta_num FROM v2.Plantas;
        ELSE THROW 50400, N'Indica la planta del archivo.', 1;
    END
    IF NOT EXISTS (SELECT 1 FROM v2.Plantas WHERE planta_num = @planta) THROW 50400, N'La planta no existe.', 1;

    DECLARE @estado VARCHAR(10) = (SELECT estado FROM v2.ArchivosDetalle WHERE planta_num = @planta AND mes = @mes AND tipo = 'COMPILACION');
    IF @estado IS NULL THROW 50404, N'El mes no esta compilado.', 1;
    IF @estado <> 'COMPILADO' AND (@estado = 'PURGADO' OR dbo.fn_vx_modo_demo_v2() = 0) THROW 50409,
         N'El mes ya esta archivado o purgado: sus archivos no se cambian.', 1;

    BEGIN TRANSACTION;
    DECLARE @archivo_id INT, @reemplazado BIT = 0, @antes NVARCHAR(MAX);
    SELECT @archivo_id = archivo_id,
           @antes = (SELECT a.nombre_archivo, CONVERT(VARCHAR(64), a.huella_sha256, 2) AS huella, a.tamano_bytes, a.filas FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)
    FROM v2.ArchivosDetalle a WITH (UPDLOCK, HOLDLOCK)
    WHERE a.planta_num = @planta AND a.mes = @mes AND a.tipo = @tipo AND (a.sistema_id = @sistema_id OR (a.sistema_id IS NULL AND @sistema_id IS NULL));

    IF @archivo_id IS NULL
    BEGIN
        INSERT INTO v2.ArchivosDetalle (planta_num, mes, sistema_id, tipo, nombre_archivo, huella_sha256, tamano_bytes, filas, tablas_incluidas, version_formato, generado_por)
        VALUES (@planta, @mes, @sistema_id, @tipo, @nombre_archivo, @huella_sha256, @tamano_bytes, @filas, @tablas_incluidas, @version_formato, @actor_id);
        SET @archivo_id = SCOPE_IDENTITY();
    END
    ELSE
    BEGIN
        SET @reemplazado = 1;
        DECLARE @aviso NVARCHAR(100) = CONCAT(N'Archivo regenerado el ', CONVERT(CHAR(16), SYSUTCDATETIME(), 120), N' UTC: verificar de nuevo. ');
        UPDATE v2.ArchivosDetalle
        SET nombre_archivo = @nombre_archivo, huella_sha256 = @huella_sha256, tamano_bytes = @tamano_bytes, filas = @filas,
            tablas_incluidas = @tablas_incluidas, version_formato = @version_formato, generado_en = SYSUTCDATETIME(), generado_por = @actor_id,
            copia_usb_huella_ok = NULL,     copia_usb_verificado_en = NULL,     copia_usb_nota = CASE WHEN copia_usb_en IS NULL THEN NULL ELSE LEFT(CONCAT(@aviso, ISNULL(copia_usb_nota, N'')), 300) END,
            copia_correo1_huella_ok = NULL, copia_correo1_verificado_en = NULL, copia_correo1_nota = CASE WHEN copia_correo1_en IS NULL THEN NULL ELSE LEFT(CONCAT(@aviso, ISNULL(copia_correo1_nota, N'')), 300) END,
            copia_correo2_huella_ok = NULL, copia_correo2_verificado_en = NULL, copia_correo2_nota = CASE WHEN copia_correo2_en IS NULL THEN NULL ELSE LEFT(CONCAT(@aviso, ISNULL(copia_correo2_nota, N'')), 300) END,
            copia_drive_huella_ok = NULL,   copia_drive_verificado_en = NULL,   copia_drive_nota = CASE WHEN copia_drive_en IS NULL THEN NULL ELSE LEFT(CONCAT(@aviso, ISNULL(copia_drive_nota, N'')), 300) END
        WHERE archivo_id = @archivo_id;
    END

    DECLARE @nuevo NVARCHAR(MAX) = (SELECT @nombre_archivo AS nombre_archivo, CONVERT(VARCHAR(64), @huella_sha256, 2) AS huella, @tamano_bytes AS tamano_bytes, @filas AS filas, @tipo AS tipo FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @motivo NVARCHAR(300) = LEFT(CONCAT(N'Archivo ', @tipo, N' del mes ', CONVERT(CHAR(7), @mes, 126), CASE WHEN @linea IS NULL THEN N' (planta)' ELSE CONCAT(N', linea ', @linea) END,
                                                CASE WHEN @reemplazado = 1 THEN N' (reemplazo)' ELSE N'' END), 300);
    EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'ARCHIVO_MENSUAL_REGISTRAR', 'ArchivosDetalle', @id_texto, @antes, @nuevo, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT @archivo_id AS archivo_id, @planta AS planta_num, @mes AS mes, @linea AS linea, @tipo AS tipo, @reemplazado AS reemplazado;
END
GO
