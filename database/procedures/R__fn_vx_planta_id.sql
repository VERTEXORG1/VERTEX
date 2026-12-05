SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__fn_vx_planta_id.sql  (F07 · S2 · grupo A)
-- Resuelve la planta por su codigo. Si @codigo es NULL y existe UNA sola planta activa, devuelve esa
-- (los procedimientos de la consola no obligan a repetir la planta cuando solo hay una).
-- Devuelve NULL si el codigo no existe o si hay varias plantas y no se indico ninguna.
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_planta_id (@codigo VARCHAR(20))
RETURNS UNIQUEIDENTIFIER
AS
BEGIN
    DECLARE @id UNIQUEIDENTIFIER = NULL;
    IF @codigo IS NOT NULL
        SELECT @id = planta_id FROM dbo.Plantas WHERE codigo = LTRIM(RTRIM(@codigo));
    ELSE IF (SELECT COUNT(*) FROM dbo.Plantas WHERE activo = 1) = 1
        SELECT @id = planta_id FROM dbo.Plantas WHERE activo = 1;
    RETURN @id;
END
GO
