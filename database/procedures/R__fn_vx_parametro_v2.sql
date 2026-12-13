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
-- R__fn_vx_parametro_v2.sql  (F07, esquema v2; requiere V072 v2.Parametros)
-- Valor de un parametro vigente en @instante (NULL = ahora UTC). Misma precedencia que dbo.fn_vx_parametro y sp_vx_parametro_leer_v2:
-- el ambito pedido (@ambito + @ambito_id, si no es GLOBAL) y, si no hay fila, el GLOBAL. NULL = la clave no existe.
-- Auxiliar de los procedimientos _v2 de Energia y Retencion (reemplaza dbo.fn_vx_parametro). Re-ejecutable.
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_parametro_v2 (@clave VARCHAR(80), @ambito VARCHAR(16), @ambito_id VARCHAR(40), @instante DATETIME2(3))
RETURNS NVARCHAR(1000)
AS
BEGIN
    DECLARE @t DATETIME2(3) = ISNULL(@instante, SYSUTCDATETIME()), @v NVARCHAR(1000);
    IF ISNULL(@ambito, 'GLOBAL') <> 'GLOBAL'
        SELECT TOP (1) @v = p.valor FROM v2.Parametros p
        WHERE p.clave = @clave AND p.ambito = @ambito AND p.ambito_id = @ambito_id AND p.vigente_desde <= @t AND (p.vigente_hasta IS NULL OR p.vigente_hasta > @t)
        ORDER BY p.vigente_desde DESC;
    IF @v IS NULL
        SELECT TOP (1) @v = p.valor FROM v2.Parametros p
        WHERE p.clave = @clave AND p.ambito = 'GLOBAL' AND p.ambito_id IS NULL AND p.vigente_desde <= @t AND (p.vigente_hasta IS NULL OR p.vigente_hasta > @t)
        ORDER BY p.vigente_desde DESC;
    RETURN @v;
END
GO
