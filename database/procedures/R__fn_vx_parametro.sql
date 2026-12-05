SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__fn_vx_parametro.sql  (F07 · S2, V019)
-- Valor vigente de un parametro en un instante.
--   Precedencia: ambito pedido (LINEA, EQUIPO, NODO, ...) > GLOBAL en ParametrosHistorial
--                > ConfiguracionSistema > ConfiguracionCalculo (vigente).
--   @instante NULL = ahora (UTC). Devuelve NULL si la clave no existe.
-- Todos los procedimientos leen parametros con esta funcion (nunca constantes fijas).
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_parametro
(
    @clave     VARCHAR(80),
    @ambito    VARCHAR(16),
    @ambito_id VARCHAR(40),
    @instante  DATETIME2(3)
)
RETURNS NVARCHAR(500)
AS
BEGIN
    DECLARE @t DATETIME2(3) = ISNULL(@instante, SYSUTCDATETIME());
    DECLARE @v NVARCHAR(500);

    IF @ambito IS NOT NULL AND @ambito <> 'GLOBAL' AND @ambito_id IS NOT NULL
        SELECT TOP (1) @v = p.valor
        FROM dbo.ParametrosHistorial p
        WHERE p.clave = @clave AND p.ambito = @ambito AND p.ambito_id = @ambito_id
          AND p.vigente_desde <= @t AND (p.vigente_hasta IS NULL OR p.vigente_hasta > @t)
        ORDER BY p.vigente_desde DESC;

    IF @v IS NULL
        SELECT TOP (1) @v = p.valor
        FROM dbo.ParametrosHistorial p
        WHERE p.clave = @clave AND p.ambito = 'GLOBAL' AND p.ambito_id IS NULL
          AND p.vigente_desde <= @t AND (p.vigente_hasta IS NULL OR p.vigente_hasta > @t)
        ORDER BY p.vigente_desde DESC;

    IF @v IS NULL
        SELECT @v = c.valor FROM dbo.ConfiguracionSistema c WHERE c.clave = @clave;

    IF @v IS NULL
        SELECT TOP (1) @v = c.valor FROM dbo.ConfiguracionCalculo c WHERE c.clave = @clave AND c.vigente = 1;

    RETURN @v;
END
GO
