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
-- R__sp_vx_grafica_obtener_v2.sql  (F07, esquema v2; version de dbo.sp_vx_grafica_obtener). ESCRITA, SIN APLICAR. Solo lectura.
-- Devuelve la grafica mensual (svg descomprimido) de una linea: mes, linea, svg, generada_utc. @planta_id GUID -> @planta_num TINYINT.
-- Fuente: v2.GraficasGuardadas tipo 'MENSUAL' (creada_en = generada_utc). REVERSA: DROP PROCEDURE dbo.sp_vx_grafica_obtener_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_grafica_obtener_v2
    @mes        DATE,
    @linea      INT,
    @planta_num TINYINT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT TOP (1) g.mes, s.numero AS linea,
           COALESCE(g.svg, CAST(DECOMPRESS(g.svg_comprimido) AS NVARCHAR(MAX))) AS svg, g.creada_en AS generada_utc
    FROM v2.GraficasGuardadas g
    JOIN v2.Sistemas s ON s.sistema_id = g.sistema_id
    JOIN v2.Secciones sc ON sc.seccion_id = s.seccion_id
    WHERE g.tipo = 'MENSUAL' AND g.mes = DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1) AND s.numero = @linea
      AND (@planta_num IS NULL OR sc.planta_num = @planta_num)
    ORDER BY sc.planta_num;
END
GO
