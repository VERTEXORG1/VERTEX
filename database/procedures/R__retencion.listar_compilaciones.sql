SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__retencion.listar_compilaciones.sql  (y graficas.guardar_grafica_mensual / graficas.obtener_grafica_mensual)  (F07, esquema v2; requiere V059)
-- retencion.listar_compilaciones: un mes por fila (la fila tipo COMPILACION de retencion.ArchivosMensuales), el mas reciente primero. Columnas como la vieja + planta_num:
--   mes, estado, filas_detalle (= ArchivosDetalle.filas), filas_resumen, compilado_utc, purgado_utc, filas_purgadas, graficas, lineas_con_grafica (numeros de Sistemas), archivado_en,
--   filas_ancha, filas_nodo, archivos (DATOS_5MIN), copias_verificadas, copias_requeridas.
-- graficas.guardar_grafica_mensual @mes, @linea (Sistemas.numero), @svg [, @planta_num]: inserta/reemplaza la grafica MENSUAL (graficas.GraficasGuardadas tipo MENSUAL), comprimida (svg NULL).
--   50400 datos invalidos / linea inexistente; 50404 mes no compilado; 50409 mes PURGADO. Devuelve mes, linea, generada_utc (= creada_en), bytes. @planta_id -> @planta_num.
-- graficas.obtener_grafica_mensual @mes, @linea [, @planta_num]: mes, linea, svg (descomprimido), generada_utc. Re-ejecutable.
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

CREATE OR ALTER PROCEDURE graficas.guardar_grafica_mensual
    @mes   DATE,
    @linea INT,
    @svg   NVARCHAR(MAX),
    @planta_num TINYINT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @mes IS NULL OR @linea IS NULL OR @svg IS NULL OR LEN(@svg) = 0
        THROW 50400, N'Mes, linea o grafica no validos.', 1;
    SET @mes = DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1);
    DECLARE @sistema_id SMALLINT, @planta TINYINT;
    SELECT TOP (1) @sistema_id = s.sistema_id, @planta = sc.planta_num
    FROM planta.Sistemas s JOIN planta.Secciones sc ON sc.seccion_id = s.seccion_id
    WHERE s.numero = @linea AND (@planta_num IS NULL OR sc.planta_num = @planta_num)
    ORDER BY sc.planta_num;
    IF @sistema_id IS NULL THROW 50400, N'La linea no existe.', 1;
    DECLARE @estado VARCHAR(10) = (SELECT estado FROM retencion.ArchivosMensuales WHERE planta_num = @planta AND mes = @mes AND tipo = 'COMPILACION');
    IF @estado IS NULL THROW 50404, N'El mes no esta compilado.', 1;
    IF @estado = 'PURGADO' THROW 50409, N'El mes ya se purgo: la grafica no se puede regenerar.', 1;

    DECLARE @ahora DATETIME2(3) = SYSUTCDATETIME();
    DECLARE @zip VARBINARY(MAX) = COMPRESS(@svg);
    BEGIN TRANSACTION;
    UPDATE graficas.GraficasGuardadas WITH (UPDLOCK, HOLDLOCK) SET svg = NULL, svg_comprimido = @zip, creada_en = @ahora
    WHERE tipo = 'MENSUAL' AND mes = @mes AND sistema_id = @sistema_id;
    IF @@ROWCOUNT = 0
        INSERT INTO graficas.GraficasGuardadas (tipo, mes, sistema_id, svg, svg_comprimido, creada_en) VALUES ('MENSUAL', @mes, @sistema_id, NULL, @zip, @ahora);
    COMMIT TRANSACTION;
    SELECT @mes AS mes, @linea AS linea, @ahora AS generada_utc, DATALENGTH(@svg) AS bytes;
END
GO

CREATE OR ALTER PROCEDURE graficas.obtener_grafica_mensual
    @mes   DATE,
    @linea INT,
    @planta_num TINYINT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT TOP (1) g.mes, s.numero AS linea,
           COALESCE(g.svg, CAST(DECOMPRESS(g.svg_comprimido) AS NVARCHAR(MAX))) AS svg, g.creada_en AS generada_utc
    FROM graficas.GraficasGuardadas g
    JOIN planta.Sistemas s ON s.sistema_id = g.sistema_id
    JOIN planta.Secciones sc ON sc.seccion_id = s.seccion_id
    WHERE g.tipo = 'MENSUAL' AND g.mes = DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1) AND s.numero = @linea AND (@planta_num IS NULL OR sc.planta_num = @planta_num)
    ORDER BY sc.planta_num;
END
GO
