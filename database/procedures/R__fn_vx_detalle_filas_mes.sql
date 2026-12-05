SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__fn_vx_detalle_filas_mes.sql  (F07 / S2 etapa 3, V027)
-- Filas de detalle de 5 min que hoy hay en la base para un mes (las que archiva y purga el cierre):
--   ancha (LecturasInversor5min), extra (LecturasInversorExtra), nodo (LecturasNodo5min), estados (EstadoRegistros) y
--   mediciones (Mediciones con equipo_id), mas el total. ResumenMedicionHora NO cuenta: es un paso intermedio.
-- Una fila. Lo usan sp_vx_cierre_mes_archivar y sp_vx_purga_ejecutar para comparar con ArchivosMensuales.filas.
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_detalle_filas_mes (@mes DATE)
RETURNS TABLE
AS
RETURN
    SELECT x.ancha, x.extra, x.nodo, x.estados, x.mediciones, total = x.ancha + x.extra + x.nodo + x.estados + x.mediciones
    FROM (SELECT
            ancha      = (SELECT COUNT_BIG(*) FROM dbo.LecturasInversor5min WHERE instante >= DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1) AND instante < DATEADD(MONTH, 1, DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1))),
            extra      = (SELECT COUNT_BIG(*) FROM dbo.LecturasInversorExtra WHERE instante >= DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1) AND instante < DATEADD(MONTH, 1, DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1))),
            nodo       = (SELECT COUNT_BIG(*) FROM dbo.LecturasNodo5min WHERE instante >= DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1) AND instante < DATEADD(MONTH, 1, DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1))),
            estados    = (SELECT COUNT_BIG(*) FROM dbo.EstadoRegistros WHERE event_time >= DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1) AND event_time < DATEADD(MONTH, 1, DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1))),
            mediciones = (SELECT COUNT_BIG(*) FROM dbo.Mediciones m WITH (INDEX (IX_Mediciones_Equipo_Tiempo))
                          WHERE m.event_time >= DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1) AND m.event_time < DATEADD(MONTH, 1, DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1)) AND m.equipo_id IS NOT NULL)
         ) x;
GO
