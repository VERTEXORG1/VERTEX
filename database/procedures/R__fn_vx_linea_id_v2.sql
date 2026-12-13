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
-- R__fn_vx_linea_id_v2.sql  (F07, esquema v2; version de R__fn_vx_linea_id.sql)
-- ESCRITA, SIN APLICAR. Resuelve un sistema (antes linea) por (planta, codigo). NULL si no existe.
-- CAMBIOS DE FIRMA: @planta_id UNIQUEIDENTIFIER -> @planta_num TINYINT; devuelve sistema_id SMALLINT (antes guid). La planta del sistema sale de Sistemas -> Secciones.
-- Si el codigo se repitiera en dos secciones de la planta, devuelve el de menor sistema_id. REVERSA: DROP FUNCTION dbo.fn_vx_linea_id_v2;
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_linea_id_v2 (@planta_num TINYINT, @codigo VARCHAR(30))
RETURNS SMALLINT
AS
BEGIN
    DECLARE @id SMALLINT = NULL;
    SELECT TOP (1) @id = s.sistema_id
    FROM v2.Sistemas s JOIN v2.Secciones sc ON sc.seccion_id = s.seccion_id
    WHERE sc.planta_num = @planta_num AND s.codigo = LTRIM(RTRIM(@codigo))
    ORDER BY s.sistema_id;
    RETURN @id;
END
GO

SET NOEXEC OFF;
GO
