SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__graficas.obtener_grafica_mensual.sql  (F07, esquema v2; version de dbo.sp_vx_grafica_obtener). ESCRITA, SIN APLICAR. Solo lectura.
-- Devuelve la grafica mensual (svg descomprimido) de una linea: mes, linea, svg, generada_utc. @planta_id GUID -> @planta_num TINYINT.
-- Fuente: graficas.GraficasGuardadas tipo 'MENSUAL' (creada_en = generada_utc). REVERSA: DROP PROCEDURE graficas.obtener_grafica_mensual;
-- ============================================================
CREATE OR ALTER PROCEDURE graficas.obtener_grafica_mensual
    @mes        DATE,
    @linea      INT,
    @planta_num TINYINT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT TOP (1) g.mes, s.numero AS linea,
           COALESCE(g.svg, CAST(DECOMPRESS(g.svg_comprimido) AS NVARCHAR(MAX))) AS svg, g.creada_en AS generada_utc
    FROM graficas.GraficasGuardadas g
    JOIN planta.Sistemas s ON s.sistema_id = g.sistema_id
    JOIN planta.Secciones sc ON sc.seccion_id = s.seccion_id
    WHERE g.tipo = 'MENSUAL' AND g.mes = DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1) AND s.numero = @linea
      AND (@planta_num IS NULL OR sc.planta_num = @planta_num)
    ORDER BY sc.planta_num;
END
GO
