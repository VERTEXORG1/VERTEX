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
-- R__fn_vx_planta_id_v2.sql  (F07, esquema v2; version de R__fn_vx_planta_id.sql)
-- ESCRITA, SIN APLICAR. Resuelve la planta por su codigo. Si @codigo es NULL y hay UNA sola planta activa, devuelve esa. NULL si el codigo no existe o hay varias y no se indico.
-- CAMBIO DE FIRMA: devuelve planta_num TINYINT (antes planta_id guid); la entrada no cambia. REVERSA: DROP FUNCTION dbo.fn_vx_planta_id_v2;
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_planta_id_v2 (@codigo VARCHAR(20))
RETURNS TINYINT
AS
BEGIN
    DECLARE @id TINYINT = NULL;
    IF @codigo IS NOT NULL
        SELECT @id = planta_num FROM v2.Plantas WHERE codigo = LTRIM(RTRIM(@codigo));
    ELSE IF (SELECT COUNT(*) FROM v2.Plantas WHERE activa = 1) = 1
        SELECT @id = planta_num FROM v2.Plantas WHERE activa = 1;
    RETURN @id;
END
GO

SET NOEXEC OFF;
GO
