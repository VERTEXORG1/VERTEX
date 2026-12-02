SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_compilaciones_listar.sql (y R__sp_vx_grafica_guardar.sql, abajo)
-- sp_vx_compilaciones_listar: un conjunto de resultados, un mes por fila, el mas reciente primero:
--   mes, estado ('COMPILADO' | 'PURGADO'), filas_detalle, filas_resumen, compilado_utc,
--   purgado_utc, filas_purgadas, graficas (cuantas lineas tienen grafica), lineas_con_grafica
--   (texto "1,2,3", vacio si ninguna).
-- sp_vx_grafica_obtener (al final): lee una grafica.
-- sp_vx_grafica_guardar @mes, @linea (1..6), @svg: inserta o reemplaza la grafica de ese mes y
--   linea (50400 si faltan datos o el SVG esta vacio; 50404 si el mes no esta compilado).
--   Devuelve 1 fila: mes, linea, generada_utc, bytes.
-- Re-ejecutable. Requiere V016.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_compilaciones_listar
AS
BEGIN
    SET NOCOUNT ON;
    SELECT c.mes, c.estado, c.filas_detalle, c.filas_resumen, c.compilado_utc, c.purgado_utc, c.filas_purgadas,
           (SELECT COUNT(*) FROM dbo.GraficasMensuales g WHERE g.mes = c.mes) AS graficas,
           ISNULL(STUFF((SELECT ',' + CAST(g.linea AS VARCHAR(2)) FROM dbo.GraficasMensuales g
                         WHERE g.mes = c.mes ORDER BY g.linea FOR XML PATH('')), 1, 1, ''), '') AS lineas_con_grafica
    FROM dbo.CompilacionesMensuales c
    ORDER BY c.mes DESC;
END
GO

CREATE OR ALTER PROCEDURE dbo.sp_vx_grafica_guardar
    @mes   DATE,
    @linea INT,
    @svg   NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @mes IS NULL OR @linea IS NULL OR @linea NOT BETWEEN 1 AND 6 OR @svg IS NULL OR LEN(@svg) = 0
        THROW 50400, N'Mes, linea o grafica no validos.', 1;
    SET @mes = DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1);
    IF NOT EXISTS (SELECT 1 FROM dbo.CompilacionesMensuales WHERE mes = @mes)
        THROW 50404, N'El mes no esta compilado.', 1;

    DECLARE @ahora DATETIME2(3) = SYSUTCDATETIME();
    BEGIN TRANSACTION;
    UPDATE dbo.GraficasMensuales WITH (UPDLOCK, HOLDLOCK) SET svg = @svg, generada_utc = @ahora WHERE mes = @mes AND linea = @linea;
    IF @@ROWCOUNT = 0
        INSERT INTO dbo.GraficasMensuales (mes, linea, svg, generada_utc) VALUES (@mes, @linea, @svg, @ahora);
    COMMIT TRANSACTION;

    SELECT @mes AS mes, @linea AS linea, @ahora AS generada_utc, DATALENGTH(@svg) AS bytes;
END
GO

-- sp_vx_grafica_obtener @mes, @linea: 1 fila (mes, linea, svg, generada_utc); sin fila si no existe.
CREATE OR ALTER PROCEDURE dbo.sp_vx_grafica_obtener
    @mes   DATE,
    @linea INT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT g.mes, g.linea, g.svg, g.generada_utc
    FROM dbo.GraficasMensuales g
    WHERE g.mes = DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1) AND g.linea = @linea;
END
GO
