SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__fn_vx_corte_lineas.sql  (decision 11/12/2026: base demo «por tramos, como un muro»)
-- Una fila por linea con su «corte de linea»: el ultimo instante con lectura minada de esa linea (LecturasInversor5min por caja/toma y
-- LecturasNodo5min por nodo asignado a una caja de la linea). Se deriva de los datos: no hay tabla ni parametro nuevos.
--   dbo.fn_vx_modo_demo() = 1 -> corte = ultima lectura de la linea; linea sin ninguna lectura -> '0001-01-01' (nada que evaluar).
--   dbo.fn_vx_modo_demo() = 0 -> corte = '9999-12-31' para todas (sin recorte: el comportamiento de siempre).
-- Los revisores (sp_vx_interrupciones_revisar, sp_vx_paros_revisar, sp_vx_cambios_estado_detectar, sp_vx_minado_revisar) solo evaluan cada
-- linea hasta su corte: lo posterior a la ultima lectura minada aun no existe y no debe generar alarmas.
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_corte_lineas ()
RETURNS TABLE
AS
RETURN
    SELECT l.linea_id,
           CAST(CASE WHEN dbo.fn_vx_modo_demo() <> 1 THEN '9999-12-31' ELSE ISNULL(m.corte, '0001-01-01') END AS DATETIME2(0)) AS corte
    FROM dbo.Lineas l
    OUTER APPLY (SELECT MAX(z.i) AS corte
                 FROM (SELECT MAX(li.instante) AS i
                       FROM dbo.LecturasInversor5min li
                       JOIN dbo.Tomas t ON t.toma_num = li.toma_num
                       JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
                       WHERE c.linea_id = l.linea_id
                       UNION ALL
                       SELECT MAX(n.instante)
                       FROM dbo.LecturasNodo5min n
                       JOIN dbo.Nodos nd ON nd.nodo_num = n.nodo_num
                       JOIN dbo.AsignacionNodoCaja a ON a.nodo_id = nd.nodo_id AND a.hasta IS NULL
                       JOIN dbo.CajasInversores c ON c.caja_id = a.caja_id
                       WHERE c.linea_id = l.linea_id) z) m;
GO
