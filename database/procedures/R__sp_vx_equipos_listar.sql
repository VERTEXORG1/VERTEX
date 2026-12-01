SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_equipos_listar.sql
-- CEROS activos con al menos una lectura y la linea, caja y toma donde estan
-- conectados hoy (TomaInversorHistorial vigente -> Tomas -> CajasInversores).
-- Alimenta el arbol del dashboard (GET /api/equipos). Solo lectura.
-- EXISTS usa IX_Mediciones_Equipo_Tiempo: no recorre las mediciones.
-- Devuelve: codigo, nombre, linea, caja, toma (las tres NULL si el CERO no
-- esta en ninguna toma) y disponible (1 = sin toma vigente: banco de
-- mecanicos). Los disponibles se incluyen aunque aun no tengan lecturas.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_equipos_listar
AS
BEGIN
    SET NOCOUNT ON;

    SELECT e.codigo, e.nombre, c.linea, c.codigo AS caja, t.numero AS toma,
           CAST(CASE WHEN t.toma_id IS NULL THEN 1 ELSE 0 END AS bit) AS disponible
    FROM dbo.EquiposCero e
    LEFT JOIN dbo.TomaInversorHistorial h ON h.equipo_id = e.equipo_id AND h.hasta IS NULL
    LEFT JOIN dbo.Tomas t                 ON t.toma_id = h.toma_id
    LEFT JOIN dbo.CajasInversores c       ON c.caja_id = t.caja_id
    WHERE e.activo = 1
      AND (t.toma_id IS NULL
           OR EXISTS (SELECT 1 FROM dbo.Mediciones m WHERE m.equipo_id = e.equipo_id))
    ORDER BY e.codigo;
END
GO
