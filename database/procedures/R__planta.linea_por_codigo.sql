SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__planta.linea_por_codigo.sql  (F07, esquema v2; version de R__fn_vx_linea_id.sql)
-- ESCRITA, SIN APLICAR. Resuelve un sistema (antes linea) por (planta, codigo). NULL si no existe.
-- CAMBIOS DE FIRMA: @planta_id UNIQUEIDENTIFIER -> @planta_num TINYINT; devuelve sistema_id SMALLINT (antes guid). La planta del sistema sale de Sistemas -> Secciones.
-- Si el codigo se repitiera en dos secciones de la planta, devuelve el de menor sistema_id. REVERSA: DROP FUNCTION planta.linea_por_codigo;
-- ============================================================
CREATE OR ALTER FUNCTION planta.linea_por_codigo (@planta_num TINYINT, @codigo VARCHAR(30))
RETURNS SMALLINT
AS
BEGIN
    DECLARE @id SMALLINT = NULL;
    SELECT TOP (1) @id = s.sistema_id
    FROM planta.Sistemas s JOIN planta.Secciones sc ON sc.seccion_id = s.seccion_id
    WHERE sc.planta_num = @planta_num AND s.codigo = LTRIM(RTRIM(@codigo))
    ORDER BY s.sistema_id;
    RETURN @id;
END
GO

GO
