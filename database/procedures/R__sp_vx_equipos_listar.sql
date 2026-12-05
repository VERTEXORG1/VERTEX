SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_equipos_listar.sql
-- CEROS activos con al menos una lectura y la linea, caja y toma donde estan
-- conectados hoy (TomaInversorHistorial vigente -> Tomas -> CajasInversores) (V012, V018, V024).
-- Alimenta el arbol del dashboard (GET /api/equipos). Solo lectura.
-- EXISTS usa IX_Mediciones_Equipo_Tiempo: no recorre las mediciones.
-- Devuelve: codigo, nombre, linea, caja, toma (las tres NULL si el CERO no
-- esta en ninguna toma) y disponible (1 = sin toma vigente: banco de
-- mecanicos). Los disponibles se incluyen aunque aun no tengan lecturas.
-- [S2] Una fila por CERO (contrato del backend): un CERO DOBLE ocupa dos tomas y muestra la de menor caja/numero;
-- las dos tomas salen en sp_vx_arbol_obtener y sp_vx_distribucion_obtener.
-- Columnas agregadas al final: equipo_num, perfil, rol (vigente), lugar (vw_EquipoLugarVigente), tiene_postdata.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_equipos_listar
AS
BEGIN
    SET NOCOUNT ON;

    SELECT e.codigo, e.nombre, c.linea, c.codigo AS caja, t.numero AS toma,
           CAST(CASE WHEN t.toma_id IS NULL THEN 1 ELSE 0 END AS bit) AS disponible,
           q.equipo_num, p.codigo AS perfil, rl.rol, lv.lugar_codigo AS lugar, q.tiene_postdata
    FROM dbo.EquiposCero e
    JOIN dbo.Equipos q ON q.equipo_id = e.equipo_id
    JOIN dbo.PerfilesEquipo p ON p.perfil_id = q.perfil_id
    OUTER APPLY (SELECT TOP (1) t1.toma_id, t1.numero, t1.caja_id
                 FROM dbo.TomaInversorHistorial h1 JOIN dbo.Tomas t1 ON t1.toma_id = h1.toma_id
                 JOIN dbo.CajasInversores c1 ON c1.caja_id = t1.caja_id
                 WHERE h1.equipo_id = e.equipo_id AND h1.hasta IS NULL
                 ORDER BY c1.linea, c1.posicion, t1.numero) t
    LEFT JOIN dbo.CajasInversores c       ON c.caja_id = t.caja_id
    LEFT JOIN dbo.EquipoRolHistorial rl   ON rl.equipo_id = e.equipo_id AND rl.hasta IS NULL
    LEFT JOIN dbo.vw_EquipoLugarVigente lv ON lv.equipo_id = e.equipo_id
    WHERE e.activo = 1
      AND (t.toma_id IS NULL
           OR EXISTS (SELECT 1 FROM dbo.Mediciones m WHERE m.equipo_id = e.equipo_id))
    ORDER BY e.codigo, c.codigo, t.numero;
END
GO
