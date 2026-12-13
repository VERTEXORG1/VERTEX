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
-- R__sp_vx_grafica_guardar_v2.sql  (F07, esquema v2; version de dbo.sp_vx_grafica_guardar). ESCRITA, SIN APLICAR.
-- Guarda (inserta o reemplaza) la grafica mensual de una linea en v2.GraficasGuardadas tipo 'MENSUAL' (svg_comprimido; svg NULL).
-- CAMBIOS: @linea INT sigue siendo el numero de la linea (Sistemas.numero); @planta_id GUID -> @planta_num TINYINT (via Secciones). GraficasMensuales -> v2.GraficasGuardadas.
--   Ya no hay CompilacionesMensuales en v2: se quitan los errores 50404 (mes no compilado) y 50409 (mes purgado); el backend decide si el mes admite grafica.
-- Devuelve mes, linea, sistema_id, generada_utc, bytes. REVERSA: DROP PROCEDURE dbo.sp_vx_grafica_guardar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_grafica_guardar_v2
    @mes        DATE,
    @linea      INT,
    @svg        NVARCHAR(MAX),
    @planta_num TINYINT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @mes IS NULL OR @linea IS NULL OR @svg IS NULL OR LEN(@svg) = 0
        THROW 50400, N'Mes, linea o grafica no validos.', 1;
    SET @mes = DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1);
    DECLARE @sistema_id SMALLINT;
    SELECT TOP (1) @sistema_id = s.sistema_id
    FROM v2.Sistemas s JOIN v2.Secciones sc ON sc.seccion_id = s.seccion_id
    WHERE s.numero = @linea AND (@planta_num IS NULL OR sc.planta_num = @planta_num)
    ORDER BY sc.planta_num, s.sistema_id;
    IF @sistema_id IS NULL
        THROW 50400, N'La linea no existe.', 1;
    -- Estado del mes (antes CompilacionesMensuales): fila tipo COMPILACION de v2.ArchivosDetalle (V059).
    IF NOT EXISTS (SELECT 1 FROM v2.ArchivosDetalle WHERE tipo = 'COMPILACION' AND mes = @mes)
        THROW 50404, N'El mes no esta compilado.', 1;
    IF EXISTS (SELECT 1 FROM v2.ArchivosDetalle WHERE tipo = 'COMPILACION' AND mes = @mes AND estado = 'PURGADO')
        THROW 50409, N'El mes ya fue purgado: la grafica se genera antes de purgar.', 1;

    DECLARE @ahora DATETIME2(7) = SYSUTCDATETIME();
    DECLARE @zip VARBINARY(MAX) = COMPRESS(@svg);
    BEGIN TRANSACTION;
    UPDATE v2.GraficasGuardadas WITH (UPDLOCK, HOLDLOCK) SET svg = NULL, svg_comprimido = @zip, creada_en = @ahora
    WHERE tipo = 'MENSUAL' AND mes = @mes AND sistema_id = @sistema_id;
    IF @@ROWCOUNT = 0
        INSERT INTO v2.GraficasGuardadas (tipo, mes, sistema_id, svg, svg_comprimido, creada_en) VALUES ('MENSUAL', @mes, @sistema_id, NULL, @zip, @ahora);
    COMMIT TRANSACTION;

    SELECT @mes AS mes, @linea AS linea, @sistema_id AS sistema_id, @ahora AS generada_utc, DATALENGTH(@svg) AS bytes;
END
GO
