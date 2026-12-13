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
-- R__fn_vx_umbral_v2.sql  (F07, esquema v2; version de R__fn_vx_umbral.sql). ESCRITA, SIN APLICAR.
-- Umbral vigente de una variable para un inversor: INVERSOR > MODELO > GENERAL.
-- CAMBIOS DE FIRMA: @inversor_id GUID -> @inversor_num SMALLINT; @variable_id GUID -> @variable_num SMALLINT.
-- GENERAL ya no sale de ConfiguracionVariables: sale de v2.Variables.ajustes (JSON UMBRAL_MIN / UMBRAL_MAX / HABILITADO).
-- Umbrales.ambito 'INVERSOR' | 'MODELO' (v2.Umbrales). REVERSA: DROP FUNCTION dbo.fn_vx_umbral_v2;
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_umbral_v2
(
    @inversor_num SMALLINT,
    @variable_num SMALLINT,
    @instante     DATETIME2(3)
)
RETURNS TABLE
AS
RETURN
    SELECT TOP (1) x.fuente, x.umbral_min, x.umbral_max, x.umbral_paro, x.histeresis, x.habilitado
    FROM (
        SELECT 1 AS orden, CAST('INVERSOR' AS VARCHAR(8)) AS fuente, u.umbral_min, u.umbral_max, u.umbral_paro, u.histeresis, u.habilitado
        FROM v2.Umbrales u
        WHERE u.ambito = 'INVERSOR' AND u.inversor_num = @inversor_num AND u.variable_num = @variable_num
          AND u.vigente_desde <= ISNULL(@instante, SYSUTCDATETIME())
          AND (u.vigente_hasta IS NULL OR u.vigente_hasta > ISNULL(@instante, SYSUTCDATETIME()))
        UNION ALL
        SELECT 2, 'MODELO', u.umbral_min, u.umbral_max, u.umbral_paro, u.histeresis, u.habilitado
        FROM v2.Inversores i
        JOIN v2.Umbrales u ON u.ambito = 'MODELO' AND u.modelo_inversor_id = i.modelo_inversor_id
        WHERE i.inversor_num = @inversor_num AND u.variable_num = @variable_num
          AND u.vigente_desde <= ISNULL(@instante, SYSUTCDATETIME())
          AND (u.vigente_hasta IS NULL OR u.vigente_hasta > ISNULL(@instante, SYSUTCDATETIME()))
        UNION ALL
        SELECT 3, 'GENERAL',
               TRY_CAST(JSON_VALUE(v.ajustes, '$.UMBRAL_MIN') AS DECIMAL(18, 6)),
               TRY_CAST(JSON_VALUE(v.ajustes, '$.UMBRAL_MAX') AS DECIMAL(18, 6)),
               CAST(NULL AS DECIMAL(18, 6)), CAST(NULL AS DECIMAL(18, 6)),
               CAST(ISNULL(TRY_CAST(JSON_VALUE(v.ajustes, '$.HABILITADO') AS INT), 0) AS BIT)
        FROM v2.Variables v
        WHERE v.variable_num = @variable_num AND ISJSON(v.ajustes) = 1
    ) x
    ORDER BY x.orden;
GO
