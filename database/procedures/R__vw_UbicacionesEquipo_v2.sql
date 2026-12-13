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
-- R__vw_UbicacionesEquipo_v2.sql  (F07, esquema v2; version de dbo.UbicacionesEquipo)  ESCRITA, SIN APLICAR.
-- Movimientos de ubicacion de los equipos: filas de v2.MovimientosEquipo con ubicacion_id (destino ubicacion; las de inversor no entran). Vista dbo.UbicacionesEquipo_v2.
-- CAMBIOS: ubicacion_id (llave del movimiento) -> movimiento_num INT; equipo_id guid -> equipo_num; zona_id = ubicacion_id (v2.Ubicaciones, era Lugares);
--   confianza_pct = confianza; registrado_por = quien. REVERSA: DROP VIEW dbo.UbicacionesEquipo_v2;
-- ============================================================
CREATE OR ALTER VIEW dbo.UbicacionesEquipo_v2
AS
SELECT m.movimiento_num, m.equipo_num, m.ubicacion_id AS zona_id, m.nota, m.desde, m.hasta,
       m.confianza AS confianza_pct, m.fuente, m.quien AS registrado_por
FROM v2.MovimientosEquipo m
WHERE m.ubicacion_id IS NOT NULL;
GO
