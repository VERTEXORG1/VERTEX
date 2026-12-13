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
-- R__sp_vx_archivo_mensual_listar_v2.sql  (F07, esquema v2; requiere V059 v2.ArchivosDetalle)
-- Version _v2 de sp_vx_archivo_mensual_listar. Solo lectura. @mes NULL = todos; @planta_num NULL = todas.
-- Conjunto 1 (un archivo por fila): archivo_id, planta_num (antes planta_id), mes, linea (Sistemas.numero), linea_codigo, tipo, nombre_archivo, huella_hex, tamano_bytes, filas, tablas_incluidas,
--   version_formato, generado_en, generado_por, copias_requeridas, copias_registradas, copias_verificadas, destinos_faltantes.
-- Conjunto 2 (copias): archivo_id, destino, copiado_en, verificado_en, huella_ok, referencia, nota. Las 4 copias son columnas de la misma fila (USB, CORREO_1, CORREO_2, DRIVE).
-- Solo filas de archivo (tipo GRAFICA / DATOS_5MIN); la fila COMPILACION no es un archivo. Re-ejecutable.
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_archivo_mensual_listar_v2
    @mes        DATE = NULL,
    @planta_num TINYINT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @mes IS NOT NULL SET @mes = DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1);
    DECLARE @dest TABLE (destino VARCHAR(8) PRIMARY KEY);
    INSERT INTO @dest SELECT DISTINCT LTRIM(RTRIM(value)) FROM STRING_SPLIT(ISNULL(dbo.fn_vx_parametro_v2('CIERRE_DESTINOS_REQUERIDOS', 'GLOBAL', NULL, NULL), N''), ',')
    WHERE LTRIM(RTRIM(value)) <> '';
    DECLARE @a TABLE (archivo_id INT, destino VARCHAR(8), copiado_en DATETIME2(3), verificado_en DATETIME2(3), huella_ok BIT, referencia NVARCHAR(200), nota NVARCHAR(300), PRIMARY KEY (archivo_id, destino));
    INSERT INTO @a
    SELECT a.archivo_id, k.destino, k.en, k.ver, k.ok, k.ref, k.nota
    FROM v2.ArchivosDetalle a
    CROSS APPLY (VALUES ('USB', a.copia_usb_en, a.copia_usb_verificado_en, a.copia_usb_huella_ok, a.copia_usb_referencia, a.copia_usb_nota),
                        ('CORREO_1', a.copia_correo1_en, a.copia_correo1_verificado_en, a.copia_correo1_huella_ok, a.copia_correo1_referencia, a.copia_correo1_nota),
                        ('CORREO_2', a.copia_correo2_en, a.copia_correo2_verificado_en, a.copia_correo2_huella_ok, a.copia_correo2_referencia, a.copia_correo2_nota),
                        ('DRIVE', a.copia_drive_en, a.copia_drive_verificado_en, a.copia_drive_huella_ok, a.copia_drive_referencia, a.copia_drive_nota)) k (destino, en, ver, ok, ref, nota)
    WHERE a.tipo IN ('GRAFICA', 'DATOS_5MIN') AND k.en IS NOT NULL AND (@mes IS NULL OR a.mes = @mes) AND (@planta_num IS NULL OR a.planta_num = @planta_num);

    SELECT a.archivo_id, a.planta_num, a.mes, s.numero AS linea, s.codigo AS linea_codigo, a.tipo, a.nombre_archivo,
           CONVERT(VARCHAR(64), a.huella_sha256, 2) AS huella_hex, a.tamano_bytes, a.filas, a.tablas_incluidas, a.version_formato,
           a.generado_en, a.generado_por,
           (SELECT COUNT(*) FROM @dest) AS copias_requeridas,
           (SELECT COUNT(*) FROM @a k WHERE k.archivo_id = a.archivo_id) AS copias_registradas,
           (SELECT COUNT(*) FROM @a k JOIN @dest d ON d.destino = k.destino WHERE k.archivo_id = a.archivo_id AND k.huella_ok = 1) AS copias_verificadas,
           ISNULL(STUFF((SELECT ',' + d.destino FROM @dest d
                         WHERE NOT EXISTS (SELECT 1 FROM @a k WHERE k.archivo_id = a.archivo_id AND k.destino = d.destino AND k.huella_ok = 1)
                         ORDER BY d.destino FOR XML PATH('')), 1, 1, ''), '') AS destinos_faltantes
    FROM v2.ArchivosDetalle a
    LEFT JOIN v2.Sistemas s ON s.sistema_id = a.sistema_id
    WHERE a.tipo IN ('GRAFICA', 'DATOS_5MIN') AND (@mes IS NULL OR a.mes = @mes) AND (@planta_num IS NULL OR a.planta_num = @planta_num)
    ORDER BY a.mes DESC, s.numero, a.tipo;

    SELECT archivo_id, destino, copiado_en, verificado_en, huella_ok, referencia, nota FROM @a ORDER BY archivo_id, destino;
END
GO
