SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__produccion.duracion_estimada_horas.sql  (F07, esquema v2; version de R__fn_vx_produccion_duracion_h.sql)
-- ESCRITA, SIN APLICAR. Misma logica: con capacidad vigente, horas = m2_esperados / (piezas_min x 60 x area_m2) (/ rendimiento_pct/100 si > 0);
-- sin capacidad, la ventana programada (fin - inicio) en horas; NULL si no hay forma de estimar.
-- CAMBIOS DE FIRMA (guid -> numero): @linea_id UNIQUEIDENTIFIER -> @sistema_id SMALLINT. Resto igual.
-- Tablas: dbo.CapacidadLineaFormato -> produccion.CapacidadFormato (sistema_id); dbo.ProduccionFormatos -> produccion.Formatos.
-- REVERSA: DROP FUNCTION produccion.duracion_estimada_horas;
-- ============================================================
CREATE OR ALTER FUNCTION produccion.duracion_estimada_horas
(
    @sistema_id      SMALLINT,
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
    FROM produccion.CapacidadFormato c
    WHERE c.sistema_id = @sistema_id AND c.formato_id = @formato_id
      AND c.vigente_desde <= CAST(@inicio AS DATE) AND (c.vigente_hasta IS NULL OR c.vigente_hasta >= CAST(@inicio AS DATE))
    ORDER BY c.vigente_desde DESC;
    SELECT @area = f.area_m2 FROM produccion.Formatos f WHERE f.formato_id = @formato_id;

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
GO
