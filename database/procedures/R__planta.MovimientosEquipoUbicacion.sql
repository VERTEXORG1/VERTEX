SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__planta.MovimientosEquipoUbicacion.sql  (F07, esquema v2; version de dbo.UbicacionesEquipo)  ESCRITA, SIN APLICAR.
-- Movimientos de ubicacion de los equipos: filas de planta.MovimientosEquipo con ubicacion_id (destino ubicacion; las de inversor no entran). Vista planta.MovimientosEquipoUbicacion.
-- CAMBIOS: ubicacion_id (llave del movimiento) -> movimiento_num INT; equipo_id guid -> equipo_num; zona_id = ubicacion_id (planta.Ubicaciones, era Lugares);
--   confianza_pct = confianza; registrado_por = quien. REVERSA: DROP VIEW planta.MovimientosEquipoUbicacion;
-- ============================================================
CREATE OR ALTER VIEW planta.MovimientosEquipoUbicacion
AS
SELECT m.movimiento_num, m.equipo_num, m.ubicacion_id AS zona_id, m.nota, m.desde, m.hasta,
       m.confianza AS confianza_pct, m.fuente, m.quien AS registrado_por
FROM planta.MovimientosEquipo m
WHERE m.ubicacion_id IS NOT NULL;
GO
