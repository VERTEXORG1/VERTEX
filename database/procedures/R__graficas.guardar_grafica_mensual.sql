SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__graficas.guardar_grafica_mensual.sql  (F07, esquema v2)
-- Guarda (inserta o reemplaza) la grafica mensual de una linea en graficas.GraficasGuardadas tipo 'MENSUAL' (svg_comprimido; svg NULL).
-- @linea: numero de la linea (Sistemas.numero). 50400 dato no valido o linea que no existe; 50404 mes sin compilar; 50409 mes purgado.
-- Devuelve mes, linea, generada_utc, bytes. REVERSA: DROP PROCEDURE graficas.guardar_grafica_mensual;
-- ============================================================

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
    WHERE s.numero = @linea AND s.tipo = 'transporte' AND (@planta_num IS NULL OR sc.planta_num = @planta_num)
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
