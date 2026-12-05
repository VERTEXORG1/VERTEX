SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_compilaciones_listar.sql (y sp_vx_grafica_guardar / sp_vx_grafica_obtener, abajo)  (F07 / S2 etapa 3, V027)
-- sp_vx_compilaciones_listar: un conjunto de resultados, un mes por fila, el mas reciente primero:
--   mes, estado ('COMPILADO' | 'ARCHIVADO' | 'PURGADO'), filas_detalle, filas_resumen, compilado_utc,
--   purgado_utc, filas_purgadas, graficas (cuantas lineas tienen grafica), lineas_con_grafica
--   (texto "1,2,3" con el numero de linea, vacio si ninguna).
--   Agregadas al final (S2): archivado_en, filas_ancha, filas_nodo, archivos (DATOS_5MIN registrados),
--   copias_verificadas y copias_requeridas (archivos x destinos de CIERRE_DESTINOS_REQUERIDOS).
-- sp_vx_grafica_guardar @mes, @linea (numero de linea), @svg [, @planta_id]: inserta o reemplaza la grafica de ese mes y
--   linea. [S2] Se guarda COMPRIMIDA (svg_comprimido = COMPRESS) y svg queda NULL: es solo para ver, no hay conversion
--   inversa grafica -> datos. 50400 si faltan datos o el SVG esta vacio o la linea no existe; 50404 si el mes no esta
--   compilado; 50409 si el mes ya esta PURGADO (los datos de la grafica ya no estan).
--   Devuelve 1 fila: mes, linea, generada_utc, bytes.
-- sp_vx_grafica_obtener @mes, @linea [, @planta_id]: 1 fila (mes, linea, svg, generada_utc); svg se descomprime.
-- Re-ejecutable. Requiere V016 y V027.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_compilaciones_listar
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @dest NVARCHAR(200) = ISNULL(dbo.fn_vx_parametro('CIERRE_DESTINOS_REQUERIDOS', 'GLOBAL', NULL, NULL), N'');
    DECLARE @n_dest INT = (SELECT COUNT(*) FROM STRING_SPLIT(@dest, ',') WHERE LTRIM(RTRIM(value)) <> '');

    SELECT c.mes, c.estado, c.filas_detalle, c.filas_resumen, c.compilado_utc, c.purgado_utc, c.filas_purgadas,
           (SELECT COUNT(*) FROM dbo.GraficasMensuales g WHERE g.mes = c.mes) AS graficas,
           ISNULL(STUFF((SELECT ',' + CAST(g.linea AS VARCHAR(3)) FROM dbo.GraficasMensuales g
                         WHERE g.mes = c.mes ORDER BY g.linea FOR XML PATH('')), 1, 1, ''), '') AS lineas_con_grafica,
           c.archivado_en, c.filas_ancha, c.filas_nodo,
           (SELECT COUNT(*) FROM dbo.ArchivosMensuales a WHERE a.mes = c.mes AND a.tipo = 'DATOS_5MIN') AS archivos,
           (SELECT COUNT(*) FROM dbo.CopiasArchivoMensual k JOIN dbo.ArchivosMensuales a ON a.archivo_id = k.archivo_id
            WHERE a.mes = c.mes AND a.tipo = 'DATOS_5MIN' AND k.huella_ok = 1
              AND k.destino IN (SELECT LTRIM(RTRIM(value)) FROM STRING_SPLIT(@dest, ','))) AS copias_verificadas,
           (SELECT COUNT(*) FROM dbo.ArchivosMensuales a WHERE a.mes = c.mes AND a.tipo = 'DATOS_5MIN') * @n_dest AS copias_requeridas
    FROM dbo.CompilacionesMensuales c
    ORDER BY c.mes DESC;
END
GO

CREATE OR ALTER PROCEDURE dbo.sp_vx_grafica_guardar
    @mes   DATE,
    @linea INT,
    @svg   NVARCHAR(MAX),
    @planta_id UNIQUEIDENTIFIER = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @mes IS NULL OR @linea IS NULL OR @svg IS NULL OR LEN(@svg) = 0
        THROW 50400, N'Mes, linea o grafica no validos.', 1;
    SET @mes = DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1);
    DECLARE @linea_id UNIQUEIDENTIFIER;
    SELECT TOP (1) @linea_id = l.linea_id
    FROM dbo.Lineas l JOIN dbo.Plantas p ON p.planta_id = l.planta_id
    WHERE l.numero = @linea AND (@planta_id IS NULL OR l.planta_id = @planta_id)
    ORDER BY p.planta_num;
    IF @linea_id IS NULL
        THROW 50400, N'La linea no existe.', 1;
    DECLARE @estado VARCHAR(10) = (SELECT estado FROM dbo.CompilacionesMensuales WHERE mes = @mes);
    IF @estado IS NULL
        THROW 50404, N'El mes no esta compilado.', 1;
    IF @estado = 'PURGADO'
        THROW 50409, N'El mes ya se purgo: la grafica no se puede regenerar.', 1;

    DECLARE @ahora DATETIME2(3) = SYSUTCDATETIME();
    DECLARE @zip VARBINARY(MAX) = COMPRESS(@svg);
    BEGIN TRANSACTION;
    UPDATE dbo.GraficasMensuales WITH (UPDLOCK, HOLDLOCK) SET svg = NULL, svg_comprimido = @zip, generada_utc = @ahora, linea = @linea
    WHERE mes = @mes AND linea_id = @linea_id;
    IF @@ROWCOUNT = 0
        INSERT INTO dbo.GraficasMensuales (mes, linea, linea_id, svg, svg_comprimido, generada_utc) VALUES (@mes, @linea, @linea_id, NULL, @zip, @ahora);
    COMMIT TRANSACTION;

    SELECT @mes AS mes, @linea AS linea, @ahora AS generada_utc, DATALENGTH(@svg) AS bytes;
END
GO

CREATE OR ALTER PROCEDURE dbo.sp_vx_grafica_obtener
    @mes   DATE,
    @linea INT,
    @planta_id UNIQUEIDENTIFIER = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT TOP (1) g.mes, g.linea,
           COALESCE(g.svg, CAST(DECOMPRESS(g.svg_comprimido) AS NVARCHAR(MAX))) AS svg, g.generada_utc
    FROM dbo.GraficasMensuales g
    JOIN dbo.Lineas l ON l.linea_id = g.linea_id
    WHERE g.mes = DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1) AND l.numero = @linea AND (@planta_id IS NULL OR l.planta_id = @planta_id)
    ORDER BY l.planta_id;
END
GO
