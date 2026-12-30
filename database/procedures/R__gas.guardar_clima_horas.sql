SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__gas.guardar_clima_horas.sql  (V111)
-- Guarda el clima por hora (inserta o actualiza). Lo llama solo el servidor. @horas: [{"instante":"...","aire_c":0,"rocio_c":0,"viento_ms":0,
-- "sol_wm2":0,"lluvia_mm":0,"presion_hpa":0}], horas en punto UTC sin repetir. 50400 dato no valido. REVERSA: DROP PROCEDURE gas.guardar_clima_horas;
-- ============================================================
CREATE OR ALTER PROCEDURE gas.guardar_clima_horas
    @horas NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @horas IS NULL OR ISJSON(@horas) <> 1 THROW 50400, N'La lista de horas no es valida.', 1;
    SELECT * INTO #h
    FROM OPENJSON(@horas) WITH (instante DATETIME2(0), aire_c DECIMAL(4, 1), rocio_c DECIMAL(4, 1), viento_ms DECIMAL(5, 2),
                                sol_wm2 DECIMAL(6, 1), lluvia_mm DECIMAL(5, 2), presion_hpa DECIMAL(6, 1));
    IF EXISTS (SELECT 1 FROM #h WHERE instante IS NULL OR DATEPART(MINUTE, instante) <> 0 OR DATEPART(SECOND, instante) <> 0)
       OR EXISTS (SELECT instante FROM #h GROUP BY instante HAVING COUNT(*) > 1)
        THROW 50400, N'Cada hora debe ir en punto y una sola vez.', 1;

    BEGIN TRANSACTION;
    UPDATE c SET aire_c = h.aire_c, rocio_c = h.rocio_c, viento_ms = h.viento_ms, sol_wm2 = h.sol_wm2, lluvia_mm = h.lluvia_mm,
                 presion_hpa = h.presion_hpa, traido_en = SYSUTCDATETIME()
    FROM gas.ClimaHoras c WITH (UPDLOCK, HOLDLOCK) JOIN #h h ON h.instante = c.instante;
    INSERT INTO gas.ClimaHoras (instante, aire_c, rocio_c, viento_ms, sol_wm2, lluvia_mm, presion_hpa)
    SELECT h.instante, h.aire_c, h.rocio_c, h.viento_ms, h.sol_wm2, h.lluvia_mm, h.presion_hpa
    FROM #h h WHERE NOT EXISTS (SELECT 1 FROM gas.ClimaHoras c WITH (UPDLOCK, HOLDLOCK) WHERE c.instante = h.instante);
    COMMIT TRANSACTION;
    SELECT COUNT(*) AS horas FROM #h;
END
GO
