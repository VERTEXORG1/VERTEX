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
-- R__sp_vx_copia_archivo_registrar_v2.sql  (F07, esquema v2; requiere V059 v2.ArchivosDetalle)
-- Version _v2 de sp_vx_copia_archivo_registrar: registra o actualiza la copia de un archivo en un destino ('DRIVE','CORREO_1','CORREO_2','USB') y su verificacion de huella.
-- Solo ADMINISTRADOR (50403). La copia ya no es una fila de CopiasArchivoMensual: son 6 columnas de v2.ArchivosDetalle por destino (copia_<usb|correo1|correo2|drive>_en / _verificado_en /
-- _huella_ok / _referencia / _por / _nota; el prefijo sale de una lista fija, no del texto del usuario). Firma igual (@archivo_id int se conserva). @simulada solo en VERTEX_PRUEBA (aqui nunca: la base es VERTEX_V2, 50400).
-- Solo aplica a filas de archivo (GRAFICA / DATOS_5MIN). Devuelve 1 fila: archivo_id, destino, copiado_en, verificado_en, huella_ok, copias_verificadas, copias_requeridas. Audita COPIA_ARCHIVO_REGISTRAR.
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_copia_archivo_registrar_v2
    @actor_id      UNIQUEIDENTIFIER,
    @archivo_id    INT,
    @destino       VARCHAR(8),
    @copiado_en    DATETIME2(3) = NULL,
    @huella_ok     BIT = NULL,
    @verificado_en DATETIME2(3) = NULL,
    @referencia    NVARCHAR(200) = NULL,
    @nota          NVARCHAR(300) = NULL,
    @simulada      BIT = 0,
    @ip_origen     VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = CONCAT(@archivo_id, N' ', @destino);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'COPIA_ARCHIVO_REGISTRAR', 'ArchivosDetalle', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @destino IS NULL OR @destino NOT IN ('DRIVE', 'CORREO_1', 'CORREO_2', 'USB')
        THROW 50400, N'El destino debe ser DRIVE, CORREO_1, CORREO_2 o USB.', 1;
    IF NOT EXISTS (SELECT 1 FROM v2.ArchivosDetalle WHERE archivo_id = @archivo_id AND tipo IN ('GRAFICA', 'DATOS_5MIN'))
        THROW 50404, N'El archivo mensual no existe.', 1;
    IF ISNULL(@simulada, 0) = 1 AND DB_NAME() <> 'VERTEX_PRUEBA'
        THROW 50400, N'Las copias simuladas solo se permiten en VERTEX_PRUEBA.', 1;
    SET @copiado_en = ISNULL(@copiado_en, SYSUTCDATETIME());
    IF @huella_ok IS NOT NULL SET @verificado_en = ISNULL(@verificado_en, SYSUTCDATETIME());
    ELSE SET @verificado_en = NULL;
    IF @referencia LIKE N'%@%' OR @nota LIKE N'%@%'
        THROW 50400, N'No se guardan direcciones de correo ni cuentas: solo el tipo de destino.', 1;
    IF @simulada = 1
    BEGIN
        SET @referencia = N'SIMULADA';
        SET @nota = LEFT(CONCAT(N'SIMULADA. ', ISNULL(@nota, N'')), 300);
    END
    DECLARE @p VARCHAR(8) = CASE @destino WHEN 'USB' THEN 'usb' WHEN 'CORREO_1' THEN 'correo1' WHEN 'CORREO_2' THEN 'correo2' ELSE 'drive' END;
    -- 17/12/2026: sin SQL dinamico. sp_executesql rompia el encadenamiento de propiedad y app_demo_user (DENY UPDATE)
    -- no podia registrar ninguna copia. Una columna por destino con CASE; mismo resultado y misma auditoria.
    BEGIN TRANSACTION;
    DECLARE @antes NVARCHAR(MAX) = (
        SELECT CASE @p WHEN 'usb' THEN k.copia_usb_en WHEN 'correo1' THEN k.copia_correo1_en WHEN 'correo2' THEN k.copia_correo2_en WHEN 'drive' THEN k.copia_drive_en END AS copiado_en, CASE @p WHEN 'usb' THEN k.copia_usb_verificado_en WHEN 'correo1' THEN k.copia_correo1_verificado_en WHEN 'correo2' THEN k.copia_correo2_verificado_en WHEN 'drive' THEN k.copia_drive_verificado_en END AS verificado_en, CASE @p WHEN 'usb' THEN k.copia_usb_huella_ok WHEN 'correo1' THEN k.copia_correo1_huella_ok WHEN 'correo2' THEN k.copia_correo2_huella_ok WHEN 'drive' THEN k.copia_drive_huella_ok END AS huella_ok
        FROM v2.ArchivosDetalle k WITH (UPDLOCK, HOLDLOCK)
        WHERE k.archivo_id = @archivo_id AND CASE @p WHEN 'usb' THEN k.copia_usb_en WHEN 'correo1' THEN k.copia_correo1_en WHEN 'correo2' THEN k.copia_correo2_en WHEN 'drive' THEN k.copia_drive_en END IS NOT NULL
        FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    UPDATE v2.ArchivosDetalle SET
        copia_usb_en = CASE WHEN @p = 'usb' THEN @copiado_en ELSE copia_usb_en END,
        copia_usb_verificado_en = CASE WHEN @p = 'usb' THEN @verificado_en ELSE copia_usb_verificado_en END,
        copia_usb_huella_ok = CASE WHEN @p = 'usb' THEN @huella_ok ELSE copia_usb_huella_ok END,
        copia_usb_referencia = CASE WHEN @p = 'usb' THEN ISNULL(@referencia, copia_usb_referencia) ELSE copia_usb_referencia END,
        copia_usb_nota = CASE WHEN @p = 'usb' THEN ISNULL(@nota, copia_usb_nota) ELSE copia_usb_nota END,
        copia_usb_por = CASE WHEN @p = 'usb' THEN @actor_id ELSE copia_usb_por END,
        copia_correo1_en = CASE WHEN @p = 'correo1' THEN @copiado_en ELSE copia_correo1_en END,
        copia_correo1_verificado_en = CASE WHEN @p = 'correo1' THEN @verificado_en ELSE copia_correo1_verificado_en END,
        copia_correo1_huella_ok = CASE WHEN @p = 'correo1' THEN @huella_ok ELSE copia_correo1_huella_ok END,
        copia_correo1_referencia = CASE WHEN @p = 'correo1' THEN ISNULL(@referencia, copia_correo1_referencia) ELSE copia_correo1_referencia END,
        copia_correo1_nota = CASE WHEN @p = 'correo1' THEN ISNULL(@nota, copia_correo1_nota) ELSE copia_correo1_nota END,
        copia_correo1_por = CASE WHEN @p = 'correo1' THEN @actor_id ELSE copia_correo1_por END,
        copia_correo2_en = CASE WHEN @p = 'correo2' THEN @copiado_en ELSE copia_correo2_en END,
        copia_correo2_verificado_en = CASE WHEN @p = 'correo2' THEN @verificado_en ELSE copia_correo2_verificado_en END,
        copia_correo2_huella_ok = CASE WHEN @p = 'correo2' THEN @huella_ok ELSE copia_correo2_huella_ok END,
        copia_correo2_referencia = CASE WHEN @p = 'correo2' THEN ISNULL(@referencia, copia_correo2_referencia) ELSE copia_correo2_referencia END,
        copia_correo2_nota = CASE WHEN @p = 'correo2' THEN ISNULL(@nota, copia_correo2_nota) ELSE copia_correo2_nota END,
        copia_correo2_por = CASE WHEN @p = 'correo2' THEN @actor_id ELSE copia_correo2_por END,
        copia_drive_en = CASE WHEN @p = 'drive' THEN @copiado_en ELSE copia_drive_en END,
        copia_drive_verificado_en = CASE WHEN @p = 'drive' THEN @verificado_en ELSE copia_drive_verificado_en END,
        copia_drive_huella_ok = CASE WHEN @p = 'drive' THEN @huella_ok ELSE copia_drive_huella_ok END,
        copia_drive_referencia = CASE WHEN @p = 'drive' THEN ISNULL(@referencia, copia_drive_referencia) ELSE copia_drive_referencia END,
        copia_drive_nota = CASE WHEN @p = 'drive' THEN ISNULL(@nota, copia_drive_nota) ELSE copia_drive_nota END,
        copia_drive_por = CASE WHEN @p = 'drive' THEN @actor_id ELSE copia_drive_por END
    WHERE archivo_id = @archivo_id;

    DECLARE @nuevo NVARCHAR(MAX) = (SELECT @copiado_en AS copiado_en, @verificado_en AS verificado_en, @huella_ok AS huella_ok FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @motivo NVARCHAR(300) = LEFT(CONCAT(N'Copia ', @destino, N' del archivo ', @archivo_id, CASE WHEN @simulada = 1 THEN N' (simulada)' ELSE N'' END,
                                                CASE WHEN @huella_ok = 1 THEN N', huella verificada' WHEN @huella_ok = 0 THEN N', la huella NO coincide' ELSE N', sin verificar' END), 300);
    EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'COPIA_ARCHIVO_REGISTRAR', 'ArchivosDetalle', @id_texto, @antes, @nuevo, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    DECLARE @req TABLE (destino VARCHAR(8) PRIMARY KEY);
    INSERT INTO @req SELECT DISTINCT LTRIM(RTRIM(value)) FROM STRING_SPLIT(ISNULL(dbo.fn_vx_parametro_v2('CIERRE_DESTINOS_REQUERIDOS', 'GLOBAL', NULL, NULL), N''), ',') WHERE LTRIM(RTRIM(value)) <> '';
    SELECT @archivo_id AS archivo_id, @destino AS destino, @copiado_en AS copiado_en, @verificado_en AS verificado_en, @huella_ok AS huella_ok,
           (SELECT COUNT(*) FROM v2.ArchivosDetalle a CROSS APPLY (VALUES ('USB', a.copia_usb_huella_ok), ('CORREO_1', a.copia_correo1_huella_ok), ('CORREO_2', a.copia_correo2_huella_ok), ('DRIVE', a.copia_drive_huella_ok)) k (d, ok)
            JOIN @req r ON r.destino = k.d WHERE a.archivo_id = @archivo_id AND k.ok = 1) AS copias_verificadas,
           (SELECT COUNT(*) FROM @req) AS copias_requeridas;
END
GO
