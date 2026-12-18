SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__retencion.detalle_filas_mes.sql  (F07, esquema v2)
-- Filas de detalle de 5 min que hay en la base para un mes (las que archiva y purga el cierre). Misma logica que dbo.fn_vx_detalle_filas_mes.
-- CAMBIOS: LecturasInversorExtra (columna 'extra') y Mediciones (columna 'mediciones') ELIMINADAS en v2: las columnas se quitan
--   (el tipo de salida cambia: ancha, nodo, estados, total). EstadoRegistros -> planta.BloquesEstado clase 'R' (columna inicio, antes event_time).
--   LecturasNodo5min -> red.LecturasNodo5Min. Los llamadores (cierre de mes / purga) deben dejar de leer extra y mediciones.
-- Re-ejecutable (CREATE OR ALTER).
-- ============================================================
CREATE OR ALTER FUNCTION retencion.detalle_filas_mes (@mes DATE)
RETURNS TABLE
AS
RETURN
    SELECT x.ancha, x.nodo, x.estados, total = x.ancha + x.nodo + x.estados
    FROM (SELECT
            ancha   = (SELECT COUNT_BIG(*) FROM red.LecturasInversor5Min WHERE instante >= DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1) AND instante < DATEADD(MONTH, 1, DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1))),
            nodo    = (SELECT COUNT_BIG(*) FROM red.LecturasNodo5Min WHERE instante >= DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1) AND instante < DATEADD(MONTH, 1, DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1))),
            estados = (SELECT COUNT_BIG(*) FROM planta.BloquesEstado WHERE clase = 'R' AND inicio >= DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1) AND inicio < DATEADD(MONTH, 1, DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1)))
         ) x;
GO
