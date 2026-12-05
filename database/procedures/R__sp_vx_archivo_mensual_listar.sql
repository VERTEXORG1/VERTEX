SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_archivo_mensual_listar.sql  (F07 / S2 etapa 3, V027)
-- Archivos mensuales con el estado de sus copias. Solo lectura.
--   @mes NULL = todos los meses; @planta_id NULL = todas las plantas.
-- Conjunto 1 (un archivo por fila, mes y linea): archivo_id, planta_id, mes, linea (numero; NULL = planta), linea_codigo, tipo,
--   nombre_archivo, huella_hex (64 caracteres), tamano_bytes, filas, tablas_incluidas, version_formato, generado_en, generado_por,
--   copias_requeridas (destinos de CIERRE_DESTINOS_REQUERIDOS), copias_registradas, copias_verificadas, destinos_faltantes
--   (texto 'USB,CORREO_2': los que aun no tienen copia con huella verificada).
-- Conjunto 2 (copias): archivo_id, destino, copiado_en, verificado_en, huella_ok, referencia, nota.
-- Re-ejecutable. Requiere V027.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_archivo_mensual_listar
    @mes       DATE = NULL,
    @planta_id UNIQUEIDENTIFIER = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @mes IS NOT NULL SET @mes = DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1);
    DECLARE @dest TABLE (destino VARCHAR(8) PRIMARY KEY);
    INSERT INTO @dest SELECT DISTINCT LTRIM(RTRIM(value)) FROM STRING_SPLIT(ISNULL(dbo.fn_vx_parametro('CIERRE_DESTINOS_REQUERIDOS', 'GLOBAL', NULL, NULL), N''), ',')
    WHERE LTRIM(RTRIM(value)) <> '';

    SELECT a.archivo_id, a.planta_id, a.mes, l.numero AS linea, l.codigo AS linea_codigo, a.tipo, a.nombre_archivo,
           CONVERT(VARCHAR(64), a.huella_sha256, 2) AS huella_hex, a.tamano_bytes, a.filas, a.tablas_incluidas, a.version_formato,
           a.generado_en, a.generado_por,
           (SELECT COUNT(*) FROM @dest) AS copias_requeridas,
           (SELECT COUNT(*) FROM dbo.CopiasArchivoMensual k WHERE k.archivo_id = a.archivo_id) AS copias_registradas,
           (SELECT COUNT(*) FROM dbo.CopiasArchivoMensual k JOIN @dest d ON d.destino = k.destino WHERE k.archivo_id = a.archivo_id AND k.huella_ok = 1) AS copias_verificadas,
           ISNULL(STUFF((SELECT ',' + d.destino FROM @dest d
                         WHERE NOT EXISTS (SELECT 1 FROM dbo.CopiasArchivoMensual k WHERE k.archivo_id = a.archivo_id AND k.destino = d.destino AND k.huella_ok = 1)
                         ORDER BY d.destino FOR XML PATH('')), 1, 1, ''), '') AS destinos_faltantes
    FROM dbo.ArchivosMensuales a
    LEFT JOIN dbo.Lineas l ON l.linea_id = a.linea_id
    WHERE (@mes IS NULL OR a.mes = @mes) AND (@planta_id IS NULL OR a.planta_id = @planta_id)
    ORDER BY a.mes DESC, l.numero, a.tipo;

    SELECT k.archivo_id, k.destino, k.copiado_en, k.verificado_en, k.huella_ok, k.referencia, k.nota
    FROM dbo.CopiasArchivoMensual k
    JOIN dbo.ArchivosMensuales a ON a.archivo_id = k.archivo_id
    WHERE (@mes IS NULL OR a.mes = @mes) AND (@planta_id IS NULL OR a.planta_id = @planta_id)
    ORDER BY k.archivo_id, k.destino;
END
GO
