SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_graficas_listar.sql  (F07 / S4, pestana Graficas)
-- Vistas guardadas del usuario (solo las suyas), la mas reciente primero.
-- Devuelve: grafica_id, nombre, variables_json, rango_desde, rango_hasta, creada_en (UTC).
-- Re-ejecutable (CREATE OR ALTER).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_graficas_listar
    @usuario_id UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    SELECT g.grafica_id, g.nombre, g.variables_json, g.rango_desde, g.rango_hasta, g.creada_en
    FROM dbo.GraficasGuardadas g
    WHERE g.usuario_id = @usuario_id
    ORDER BY g.creada_en DESC, g.grafica_id DESC;
END
GO
