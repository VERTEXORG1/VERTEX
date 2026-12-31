SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__retencion.listar_compilaciones.sql  (F07, esquema v2; requiere V059)
-- retencion.listar_compilaciones: un mes por fila (la fila tipo COMPILACION de retencion.ArchivosMensuales), el mas reciente primero. Columnas como la vieja + planta_num:
--   mes, estado, filas_detalle (= ArchivosDetalle.filas), filas_resumen, compilado_utc, purgado_utc, filas_purgadas, graficas, lineas_con_grafica (numeros de Sistemas), archivado_en,
--   filas_ancha, filas_nodo, archivos (DATOS_5MIN), copias_verificadas, copias_requeridas.
-- Re-ejecutable.
-- ============================================================
CREATE OR ALTER PROCEDURE retencion.listar_compilaciones
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @dest NVARCHAR(200) = ISNULL(sistema.valor_parametro('CIERRE_DESTINOS_REQUERIDOS', 'GLOBAL', NULL, NULL), N'');
    DECLARE @n_dest INT = (SELECT COUNT(DISTINCT LTRIM(RTRIM(value))) FROM STRING_SPLIT(@dest, ',') WHERE LTRIM(RTRIM(value)) <> '');
    DECLARE @req TABLE (destino VARCHAR(8) PRIMARY KEY);
    INSERT INTO @req SELECT DISTINCT LTRIM(RTRIM(value)) FROM STRING_SPLIT(@dest, ',') WHERE LTRIM(RTRIM(value)) <> '';

    SELECT c.mes, c.planta_num, c.estado, c.filas AS filas_detalle, c.filas_resumen, c.compilado_utc, c.purgado_utc, c.filas_purgadas,
           (SELECT COUNT(*) FROM graficas.GraficasGuardadas g WHERE g.tipo = 'MENSUAL' AND g.mes = c.mes) AS graficas,
           ISNULL(STUFF((SELECT ',' + CAST(s.numero AS VARCHAR(3)) FROM graficas.GraficasGuardadas g JOIN planta.Sistemas s ON s.sistema_id = g.sistema_id
                         WHERE g.tipo = 'MENSUAL' AND g.mes = c.mes ORDER BY s.numero FOR XML PATH('')), 1, 1, ''), '') AS lineas_con_grafica,
           c.archivado_en, c.filas_ancha, c.filas_nodo,
           (SELECT COUNT(*) FROM retencion.ArchivosMensuales a WHERE a.planta_num = c.planta_num AND a.mes = c.mes AND a.tipo = 'DATOS_5MIN') AS archivos,
           (SELECT COUNT(*) FROM retencion.ArchivosMensuales a
            CROSS APPLY (VALUES ('USB', a.copia_usb_huella_ok), ('CORREO_1', a.copia_correo1_huella_ok), ('CORREO_2', a.copia_correo2_huella_ok), ('DRIVE', a.copia_drive_huella_ok)) k (d, ok)
            JOIN @req r ON r.destino = k.d
            WHERE a.planta_num = c.planta_num AND a.mes = c.mes AND a.tipo = 'DATOS_5MIN' AND k.ok = 1) AS copias_verificadas,
           (SELECT COUNT(*) FROM retencion.ArchivosMensuales a WHERE a.planta_num = c.planta_num AND a.mes = c.mes AND a.tipo = 'DATOS_5MIN') * @n_dest AS copias_requeridas
    FROM retencion.ArchivosMensuales c
    WHERE c.tipo = 'COMPILACION'
    ORDER BY c.mes DESC, c.planta_num;
END
GO
