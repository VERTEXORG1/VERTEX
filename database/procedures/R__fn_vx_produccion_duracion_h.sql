SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__fn_vx_produccion_duracion_h.sql  (F07 / S2, V026)
-- Duracion estimada de un lote en horas (decision 88): fin_tentativo = inicio_prog + duracion_estimada_h.
--   Con capacidad vigente (CapacidadLineaFormato de la linea y el formato a la fecha de inicio):
--     horas = m2_esperados / (piezas_min x 60 x area_m2 del formato) y, si llega rendimiento_pct (> 0),
--     se divide por rendimiento_pct / 100.
--   Sin capacidad: la ventana programada (fin_prog - inicio_prog) en horas.
--   NULL si no hay forma de estimar. La usan sp_vx_produccion_programa_cargar y sp_vx_programa_modificar.
-- Re-ejecutable. Requiere V026.
-- ============================================================

CREATE OR ALTER FUNCTION dbo.fn_vx_produccion_duracion_h
(
    @linea_id        UNIQUEIDENTIFIER,
    @formato_id      INT,
    @m2_esperados    DECIMAL(14, 2),
    @inicio          DATETIME2(0),
    @fin             DATETIME2(0),
    @rendimiento_pct DECIMAL(5, 2)
)
RETURNS DECIMAL(8, 2)
AS
BEGIN
    DECLARE @pm DECIMAL(7, 2), @area DECIMAL(9, 4), @h DECIMAL(18, 4);
    SELECT TOP (1) @pm = c.piezas_min
    FROM dbo.CapacidadLineaFormato c
    WHERE c.linea_id = @linea_id AND c.formato_id = @formato_id
      AND c.vigente_desde <= CAST(@inicio AS DATE) AND (c.vigente_hasta IS NULL OR c.vigente_hasta >= CAST(@inicio AS DATE))
    ORDER BY c.vigente_desde DESC;
    SELECT @area = f.area_m2 FROM dbo.ProduccionFormatos f WHERE f.formato_id = @formato_id;

    IF @pm IS NOT NULL AND @area > 0 AND @m2_esperados > 0
    BEGIN
        SET @h = @m2_esperados / (@pm * 60.0 * @area);
        IF @rendimiento_pct IS NOT NULL AND @rendimiento_pct > 0 SET @h = @h / (@rendimiento_pct / 100.0);
    END
    ELSE IF @inicio IS NOT NULL AND @fin IS NOT NULL AND @fin > @inicio
        SET @h = DATEDIFF(MINUTE, @inicio, @fin) / 60.0;

    IF @h IS NOT NULL AND @h > 999999.99 SET @h = 999999.99;
    RETURN CAST(@h AS DECIMAL(8, 2));
END
GO
