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
-- R__fn_vx_corte_lineas_v2.sql  (F07, esquema v2; version de R__fn_vx_corte_lineas.sql)
-- ESCRITA, SIN APLICAR. Misma logica: una fila por sistema (antes linea) con su «corte»: el ultimo instante con lectura minada del sistema
-- (v2.LecturasInversor5min por inversor de las cajas del sistema y v2.LecturasNodo5min por caja). Modo demo (dbo.fn_vx_modo_demo_v2() = 1): corte =
-- ultima lectura, sin lecturas '0001-01-01'; si no es demo: '9999-12-31' (sin recorte).
-- CAMBIOS: linea_id (guid) -> sistema_id (smallint) en la salida. Tomas -> v2.Inversores (toma_num -> inversor_num); Nodos/AsignacionNodoCaja ya no existen:
--   el ESP32 es la caja y LecturasNodo5min trae caja_num. dbo.Lineas -> v2.Sistemas.
-- Requiere dbo.fn_vx_modo_demo_v2. REVERSA: DROP FUNCTION dbo.fn_vx_corte_lineas_v2;
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_corte_lineas_v2 ()
RETURNS TABLE
AS
RETURN
    SELECT s.sistema_id,
           CAST(CASE WHEN dbo.fn_vx_modo_demo_v2() <> 1 THEN '9999-12-31' ELSE ISNULL(m.corte, '0001-01-01') END AS DATETIME2(0)) AS corte
    FROM v2.Sistemas s
    OUTER APPLY (SELECT MAX(z.i) AS corte
                 FROM (SELECT MAX(li.instante) AS i
                       FROM v2.LecturasInversor5min li
                       JOIN v2.Inversores iv ON iv.inversor_num = li.inversor_num
                       JOIN v2.Cajas c ON c.caja_num = iv.caja_num
                       WHERE c.sistema_id = s.sistema_id
                       UNION ALL
                       SELECT MAX(n.instante)
                       FROM v2.LecturasNodo5min n
                       JOIN v2.Cajas c ON c.caja_num = n.caja_num
                       WHERE c.sistema_id = s.sistema_id) z) m;
GO

SET NOEXEC OFF;
GO
