SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__seguridad.nivel_efectivo.sql  (V105)
-- seguridad.nivel_efectivo(@usuario_id, @pestana) -> 'NO' | 'VER' | 'EDITAR': el menor entre nivel_pestana (guardado) y nivel_area de su area
-- (pestana MANTENIMIENTO -> area MANTENIMIENTO; las demas -> area LINEAS). Es el que autoriza.
-- Requiere R__seguridad.nivel_pestana.sql y R__seguridad.nivel_area.sql. Sin escrituras. REVERSA: DROP FUNCTION seguridad.nivel_efectivo;
-- ============================================================
CREATE OR ALTER FUNCTION seguridad.nivel_efectivo (@usuario_id UNIQUEIDENTIFIER, @pestana VARCHAR(20))
RETURNS VARCHAR(6)
AS
BEGIN
    DECLARE @p VARCHAR(6) = seguridad.nivel_pestana(@usuario_id, @pestana);
    DECLARE @a VARCHAR(6) = seguridad.nivel_area(@usuario_id, CASE WHEN @pestana = 'MANTENIMIENTO' THEN 'MANTENIMIENTO' ELSE 'LINEAS' END);
    RETURN CASE WHEN @p = 'NO' OR @a = 'NO' THEN 'NO' WHEN @p = 'VER' OR @a = 'VER' THEN 'VER' ELSE 'EDITAR' END;
END
GO
