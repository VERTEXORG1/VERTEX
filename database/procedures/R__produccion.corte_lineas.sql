SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__produccion.corte_lineas.sql  (F07, esquema v2; version de R__fn_vx_corte_lineas.sql)
-- ESCRITA, SIN APLICAR. Misma logica: una fila por sistema (antes linea) con su «corte»: el ultimo instante con lectura minada del sistema
-- (red.LecturasInversor5Min por inversor de las cajas del sistema y red.LecturasNodo5Min por caja). Modo demo (sistema.modo_demo_activo() = 1): corte =
-- ultima lectura, sin lecturas '0001-01-01'; si no es demo: '9999-12-31' (sin recorte).
-- CAMBIOS: linea_id (guid) -> sistema_id (smallint) en la salida. Tomas -> red.Inversores (toma_num -> inversor_num); Nodos/AsignacionNodoCaja ya no existen:
--   el ESP32 es la caja y LecturasNodo5min trae caja_num. dbo.Lineas -> planta.Sistemas.
-- Requiere sistema.modo_demo_activo. REVERSA: DROP FUNCTION produccion.corte_lineas;
-- ============================================================
CREATE OR ALTER FUNCTION produccion.corte_lineas ()
RETURNS TABLE
AS
RETURN
    SELECT s.sistema_id,
           CAST(CASE WHEN sistema.modo_demo_activo() <> 1 THEN '9999-12-31' ELSE ISNULL(m.corte, '0001-01-01') END AS DATETIME2(0)) AS corte
    FROM planta.Sistemas s
    OUTER APPLY (SELECT MAX(z.i) AS corte
                 FROM (SELECT MAX(li.instante) AS i
                       FROM red.LecturasInversor5Min li
                       JOIN red.Inversores iv ON iv.inversor_num = li.inversor_num
                       JOIN red.Cajas c ON c.caja_num = iv.caja_num
                       WHERE c.sistema_id = s.sistema_id
                       UNION ALL
                       SELECT MAX(n.instante)
                       FROM red.LecturasNodo5Min n
                       JOIN red.Cajas c ON c.caja_num = n.caja_num
                       WHERE c.sistema_id = s.sistema_id) z) m;
GO

GO
