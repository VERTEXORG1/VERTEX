SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__planta.listar_estados_pendientes.sql  (F07, esquema v2)
-- ESCRITA, SIN APLICAR. Re-ejecutable. Solo lectura.
-- QUE HACE: lista los equipos activos que necesitan planta.recalcular_estados_equipo, los mas atrasados primero (corre cada 5 min):
--   con calculo_pendiente_desde, o con lecturas del mes abierto posteriores al fin de su ultimo tramo 'T' (sin ningun tramo: cualquier lectura
--   del mes abierto, si tiene al menos dos instantes en su historia; con uno solo no hay tramo que calcular).
-- MES ABIERTO: mismo @piso que planta.recalcular_estados_equipo (mes siguiente a la ultima COMPILACION de su planta).
-- REQUISITOS: planta.Equipos, planta.BloquesEstado (PK), red.LecturasInversor5Min (IX_LectInv5_equipo), retencion.ArchivosMensuales.
-- REVERSA: DROP PROCEDURE planta.listar_estados_pendientes;
-- ============================================================
CREATE OR ALTER PROCEDURE planta.listar_estados_pendientes
    @max INT = 200
AS
BEGIN
    SET NOCOUNT ON;

    SELECT TOP (@max) e.equipo_num,
           CASE WHEN e.calculo_pendiente_desde IS NULL OR (n.desde IS NOT NULL AND n.desde < e.calculo_pendiente_desde)
                THEN n.desde ELSE e.calculo_pendiente_desde END AS pendiente_desde
    FROM planta.Equipos e
    LEFT JOIN planta.Sistemas s ON s.sistema_id = e.sistema_id
    LEFT JOIN planta.Secciones sc ON sc.seccion_id = s.seccion_id
    -- Equipo sin sistema: compilacion mas reciente de cualquier planta
    OUTER APPLY (SELECT CAST(DATEADD(MONTH, 1, MAX(a.mes)) AS DATETIME2(3)) AS piso
                 FROM retencion.ArchivosMensuales a
                 WHERE a.tipo = 'COMPILACION' AND (sc.planta_num IS NULL OR a.planta_num = sc.planta_num)) p
    OUTER APPLY (SELECT TOP (1) b.fin FROM planta.BloquesEstado b
                 WHERE b.equipo_num = e.equipo_num AND b.clase = 'T' ORDER BY b.inicio DESC) t
    -- Primera lectura del mes abierto aun sin calcular
    OUTER APPLY (SELECT TOP (1) l.instante AS desde FROM red.LecturasInversor5Min l
                 WHERE l.equipo_num = e.equipo_num
                   AND l.instante >= ISNULL(p.piso, '0001-01-01')
                   AND l.instante > ISNULL(t.fin, '0001-01-01')
                   AND (t.fin IS NOT NULL
                        OR EXISTS (SELECT 1 FROM red.LecturasInversor5Min a WHERE a.equipo_num = e.equipo_num AND a.instante < l.instante)
                        OR EXISTS (SELECT 1 FROM red.LecturasInversor5Min d WHERE d.equipo_num = e.equipo_num AND d.instante > l.instante))
                 ORDER BY l.instante) n
    WHERE e.activo = 1
      AND (e.calculo_pendiente_desde IS NOT NULL OR n.desde IS NOT NULL)
    ORDER BY pendiente_desde, e.equipo_num
    OPTION (RECOMPILE);
END
GO
