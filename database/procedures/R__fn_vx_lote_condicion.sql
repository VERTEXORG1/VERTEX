SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__fn_vx_lote_condicion.sql  (F07 · lote entre meses, dec. 118: seis estados que se muestran)
-- Condicion CALCULADA de cada lote respecto de un mes (no es un estado nuevo: CK_ProdLotes_estado y ProduccionLotes.estado no cambian):
--   EN_TRANSICION : estado EN_PROCESO o DETENIDO y su PRIMER inicio real es anterior al inicio del mes @mes (el lote nacio en un mes anterior y sigue en curso).
--   NULL          : cualquier otro lote.
-- Devuelve por lote: lote_id, estado (guardado), condicion, mes_origen (primer dia del mes de origen, hora de Colombia; NULL si no aplica),
-- estado_codigo (PROGRAMADO | EN_PROCESO | SUSPENDIDO | EN_TRANSICION | CERRADO | CANCELADO) y estado_mostrado
-- ('Programado' | 'En proceso' | 'Suspendido' | 'En transición' | 'Cerrado' | 'Cancelado'; la ó va con NCHAR(243) para no depender de la codificacion).
-- Un lote abierto al fin de mes en transicion NO es error: lo usa sp_vx_minado_revisar (TRAMO_SIN_CIERRE).
-- @mes = cualquier fecha del mes (se normaliza al primer dia).
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_lote_condicion (@mes DATE)
RETURNS TABLE
AS
RETURN
(
    WITH m AS (SELECT DATEADD(HOUR, 5, CAST(DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1) AS DATETIME2(0))) AS ini),
    b AS (
        SELECT l.lote_id, l.estado,
               COALESCE((SELECT MIN(t.inicio_real) FROM dbo.ProduccionTramos t WHERE t.lote_id = l.lote_id), l.inicio_real) AS primer_inicio
        FROM dbo.ProduccionLotes l),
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
