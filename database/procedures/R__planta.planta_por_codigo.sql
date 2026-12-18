SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__planta.planta_por_codigo.sql  (F07, esquema v2; version de R__fn_vx_planta_id.sql)
-- ESCRITA, SIN APLICAR. Resuelve la planta por su codigo. Si @codigo es NULL y hay UNA sola planta activa, devuelve esa. NULL si el codigo no existe o hay varias y no se indico.
-- CAMBIO DE FIRMA: devuelve planta_num TINYINT (antes planta_id guid); la entrada no cambia. REVERSA: DROP FUNCTION planta.planta_por_codigo;
-- ============================================================
CREATE OR ALTER FUNCTION planta.planta_por_codigo (@codigo VARCHAR(20))
RETURNS TINYINT
AS
BEGIN
    DECLARE @id TINYINT = NULL;
    IF @codigo IS NOT NULL
        SELECT @id = planta_num FROM planta.Plantas WHERE codigo = LTRIM(RTRIM(@codigo));
    ELSE IF (SELECT COUNT(*) FROM planta.Plantas WHERE activa = 1) = 1
        SELECT @id = planta_num FROM planta.Plantas WHERE activa = 1;
    RETURN @id;
END
GO

GO
