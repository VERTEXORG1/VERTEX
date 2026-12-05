SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__fn_vx_linea_id.sql  (F07 · S2 · grupo A)
-- Resuelve una linea por (planta, codigo). Devuelve NULL si no existe.
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_linea_id (@planta_id UNIQUEIDENTIFIER, @codigo VARCHAR(30))
RETURNS UNIQUEIDENTIFIER
AS
BEGIN
    DECLARE @id UNIQUEIDENTIFIER = NULL;
    SELECT @id = linea_id FROM dbo.Lineas WHERE planta_id = @planta_id AND codigo = LTRIM(RTRIM(@codigo));
    RETURN @id;
END
GO
