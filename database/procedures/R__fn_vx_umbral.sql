SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__fn_vx_umbral.sql  (F07 · S2, V019)
-- Umbral vigente de una variable para un inversor en un instante (una fila).
--   Precedencia: UmbralesInversor ambito INVERSOR > ambito MODELO (Inversores.modelo_inversor_id)
--                > ConfiguracionVariables (UMBRAL_MIN, UMBRAL_MAX, HABILITADO).
--   @inversor_id NULL = solo el valor general de ConfiguracionVariables. @instante NULL = ahora (UTC).
--   fuente = 'INVERSOR' | 'MODELO' | 'GENERAL'.
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_umbral
(
    @inversor_id UNIQUEIDENTIFIER,
    @variable_id UNIQUEIDENTIFIER,
    @instante    DATETIME2(3)
)
RETURNS TABLE
AS
RETURN
    SELECT TOP (1) x.fuente, x.umbral_min, x.umbral_max, x.umbral_paro, x.histeresis, x.habilitado
    FROM (
        SELECT 1 AS orden, CAST('INVERSOR' AS VARCHAR(8)) AS fuente, u.umbral_min, u.umbral_max, u.umbral_paro, u.histeresis, u.habilitado
        FROM dbo.UmbralesInversor u
        WHERE u.ambito = 'INVERSOR' AND u.inversor_id = @inversor_id AND u.variable_id = @variable_id
          AND u.vigente_desde <= ISNULL(@instante, SYSUTCDATETIME())
          AND (u.vigente_hasta IS NULL OR u.vigente_hasta > ISNULL(@instante, SYSUTCDATETIME()))
        UNION ALL
        SELECT 2, 'MODELO', u.umbral_min, u.umbral_max, u.umbral_paro, u.histeresis, u.habilitado
        FROM dbo.Inversores i
        JOIN dbo.UmbralesInversor u ON u.ambito = 'MODELO' AND u.modelo_inversor_id = i.modelo_inversor_id
        WHERE i.inversor_id = @inversor_id AND u.variable_id = @variable_id
          AND u.vigente_desde <= ISNULL(@instante, SYSUTCDATETIME())
          AND (u.vigente_hasta IS NULL OR u.vigente_hasta > ISNULL(@instante, SYSUTCDATETIME()))
        UNION ALL
        SELECT 3, 'GENERAL',
               TRY_CAST(MAX(CASE WHEN cv.clave = 'UMBRAL_MIN' THEN cv.valor END) AS DECIMAL(18, 6)),
               TRY_CAST(MAX(CASE WHEN cv.clave = 'UMBRAL_MAX' THEN cv.valor END) AS DECIMAL(18, 6)),
               CAST(NULL AS DECIMAL(18, 6)), CAST(NULL AS DECIMAL(18, 6)),
               CAST(ISNULL(TRY_CAST(MAX(CASE WHEN cv.clave = 'HABILITADO' THEN cv.valor END) AS INT), 0) AS BIT)
        FROM dbo.ConfiguracionVariables cv
        WHERE cv.variable_id = @variable_id
        HAVING COUNT(*) > 0
    ) x
    ORDER BY x.orden;
GO
