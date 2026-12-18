SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__produccion.lote_condicion.sql  (F07, esquema v2; version de R__fn_vx_lote_condicion.sql)
-- ESCRITA, SIN APLICAR. Misma logica y mismas columnas de salida (lote_id, estado, condicion, mes_origen, estado_codigo, estado_mostrado).
-- CAMBIOS: dbo.ProduccionLotes -> produccion.Lotes; dbo.ProduccionTramos -> produccion.CorridasLote. Sin cambio de firma (@mes DATE).
-- Condicion EN_TRANSICION: lote EN_PROCESO o DETENIDO cuyo PRIMER inicio real es anterior al inicio del mes (hora de Colombia, UTC-5).
-- REVERSA: DROP FUNCTION produccion.lote_condicion;
-- ============================================================
CREATE OR ALTER FUNCTION produccion.lote_condicion (@mes DATE)
RETURNS TABLE
AS
RETURN
(
    WITH m AS (SELECT DATEADD(HOUR, 5, CAST(DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1) AS DATETIME2(0))) AS ini),
    b AS (
        SELECT l.lote_id, l.estado,
               COALESCE((SELECT MIN(t.inicio_real) FROM produccion.CorridasLote t WHERE t.lote_id = l.lote_id), l.inicio_real) AS primer_inicio
        FROM produccion.Lotes l),
    c AS (
        SELECT b.lote_id, b.estado,
               CASE WHEN b.estado IN ('EN_PROCESO', 'DETENIDO') AND b.primer_inicio IS NOT NULL AND b.primer_inicio < m.ini THEN 'EN_TRANSICION' END AS condicion,
               CASE WHEN b.estado IN ('EN_PROCESO', 'DETENIDO') AND b.primer_inicio IS NOT NULL AND b.primer_inicio < m.ini THEN DATEADD(HOUR, -5, b.primer_inicio) END AS ref_col
        FROM b CROSS JOIN m)
    SELECT c.lote_id, c.estado, c.condicion,
           CASE WHEN c.ref_col IS NOT NULL THEN DATEFROMPARTS(YEAR(c.ref_col), MONTH(c.ref_col), 1) END AS mes_origen,
           CAST(CASE WHEN c.condicion = 'EN_TRANSICION' THEN 'EN_TRANSICION'
                     ELSE CASE c.estado WHEN 'DETENIDO' THEN 'SUSPENDIDO' WHEN 'TERMINADO' THEN 'CERRADO' ELSE c.estado END END AS VARCHAR(14)) AS estado_codigo,
           CAST(CASE WHEN c.condicion = 'EN_TRANSICION' THEN CONCAT(N'En transici', NCHAR(243), N'n')
                     WHEN c.estado = 'PROGRAMADO' THEN N'Programado' WHEN c.estado = 'EN_PROCESO' THEN N'En proceso' WHEN c.estado = 'DETENIDO' THEN N'Suspendido'
                     WHEN c.estado = 'TERMINADO' THEN N'Cerrado' WHEN c.estado = 'CANCELADO' THEN N'Cancelado' ELSE c.estado END AS NVARCHAR(20)) AS estado_mostrado
    FROM c
);
GO
GO
