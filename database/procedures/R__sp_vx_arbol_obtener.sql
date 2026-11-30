SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_arbol_obtener.sql
-- Arbol de planta: linea -> caja -> nodo -> toma -> CERO (V012). Solo lectura.
-- @linea NULL = las 6 lineas. @solo_activas = 1 omite las cajas apagadas.
-- Devuelve UN resultado plano (una fila por toma activa; una caja sin tomas
-- aparece con toma NULL), ordenado por linea, posicion y toma:
--   linea, posicion, caja, estado ('ACTIVA_CON_NODO' | 'ACTIVA_SIN_NODO' | 'APAGADA'),
--   nodo_mac, nodo_nombre, toma, inversor_serie, inversor_modelo, cero
-- El backend arma los niveles agrupando por linea, caja y toma.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_arbol_obtener
    @linea         TINYINT = NULL,
    @solo_activas  BIT = 0
AS
BEGIN
    SET NOCOUNT ON;

    SELECT c.linea, c.posicion, c.codigo AS caja,
           CAST(CASE WHEN c.activa = 0 THEN 'APAGADA'
                     WHEN n.nodo_id IS NOT NULL THEN 'ACTIVA_CON_NODO'
                     ELSE 'ACTIVA_SIN_NODO' END AS VARCHAR(20)) AS estado,
           n.mac AS nodo_mac, n.nombre AS nodo_nombre,
           t.numero AS toma, i.serie AS inversor_serie, i.modelo AS inversor_modelo, e.codigo AS cero
    FROM dbo.CajasInversores c
    LEFT JOIN dbo.AsignacionNodoCaja a    ON a.caja_id = c.caja_id AND a.hasta IS NULL
    LEFT JOIN dbo.Nodos n                 ON n.nodo_id = a.nodo_id
    LEFT JOIN dbo.Tomas t                 ON t.caja_id = c.caja_id AND t.activa = 1
    LEFT JOIN dbo.TomaInversorHistorial h ON h.toma_id = t.toma_id AND h.hasta IS NULL
    LEFT JOIN dbo.Inversores i            ON i.inversor_id = h.inversor_id
    LEFT JOIN dbo.EquiposCero e           ON e.equipo_id = h.equipo_id
    WHERE (@linea IS NULL OR c.linea = @linea)
      AND (@solo_activas = 0 OR c.activa = 1)
    ORDER BY c.linea, c.posicion, t.numero;
END
GO
