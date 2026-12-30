SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__planta.EquipoUbicacionVigente.sql  (F07, esquema v2; version de dbo.vw_EquipoLugarVigente)
-- ESCRITA, SIN APLICAR. Donde esta cada CERO (grupo CERO de planta.TiposEquipo) ahora: el punto (inversor) si esta en una, si no la ultima senal manual o de baliza,
-- si no la ubicacion tipo DISPONIBLES de su planta. Misma logica; nombre con _v2.
-- CAMBIOS: equipo_id (guid) -> sale solo equipo_num; planta_id -> planta_num; lugar_id/lugar_codigo/lugar_nombre -> ubicacion_id/ubicacion_codigo/ubicacion_nombre;
--   Lugares -> planta.Ubicaciones; PuntoInversorHistorial/UbicacionesActivo -> planta.MovimientosEquipo (destino inversor / ubicacion). planta.Ubicaciones NO tiene caja_id: la ubicacion
--   de un punto es la de su sistema (planta.Ubicaciones.sistema_id, tipo LINEA primero), como la fila de linea del viejo. Planta: la del sistema del equipo/punto; sin sistema, la unica planta activa.
-- REVERSA: DROP VIEW planta.EquipoUbicacionVigente;
-- ============================================================
CREATE OR ALTER VIEW planta.EquipoUbicacionVigente
AS
SELECT e.equipo_num, e.codigo AS equipo_codigo, pl.planta_num,
       u.ubicacion_id, u.codigo AS ubicacion_codigo, u.nombre AS ubicacion_nombre,
       CAST(CASE WHEN tm.inversor_num IS NOT NULL THEN 'PUNTO'
                 WHEN ub.movimiento_num IS NOT NULL THEN ub.fuente
                 ELSE 'MANUAL' END AS VARCHAR(7))                     AS fuente,
       CASE WHEN tm.inversor_num IS NOT NULL THEN tm.desde
            WHEN ub.movimiento_num IS NOT NULL THEN ub.desde END      AS desde,
       CASE WHEN tm.inversor_num IS NULL AND ub.movimiento_num IS NOT NULL THEN ub.nota END AS nota
FROM planta.Equipos e
JOIN planta.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num AND t.grupo = 'CERO'
OUTER APPLY (SELECT TOP (1) mv.inversor_num, mv.desde, cj.sistema_id
             FROM planta.MovimientosEquipo mv
             JOIN red.Inversores iv ON iv.inversor_num = mv.inversor_num
             JOIN red.Cajas cj ON cj.caja_num = iv.caja_num
             WHERE mv.equipo_num = e.equipo_num AND mv.hasta IS NULL
             ORDER BY mv.desde DESC, mv.inversor_num) tm
OUTER APPLY (SELECT TOP (1) mv.movimiento_num, mv.ubicacion_id, mv.fuente, mv.desde, mv.nota
             FROM planta.MovimientosEquipo mv
             WHERE mv.equipo_num = e.equipo_num AND mv.hasta IS NULL AND mv.ubicacion_id IS NOT NULL AND mv.fuente IN ('MANUAL', 'BALIZA')
             ORDER BY mv.desde DESC) ub
OUTER APPLY (SELECT COALESCE((SELECT TOP (1) sc.planta_num FROM planta.Sistemas s JOIN planta.Secciones sc ON sc.seccion_id = s.seccion_id
                              WHERE s.sistema_id = COALESCE(e.sistema_id, tm.sistema_id)),
                             (SELECT TOP (1) p.planta_num FROM planta.Plantas p WHERE p.activa = 1 ORDER BY p.planta_num)) AS planta_num) pl
LEFT JOIN planta.Ubicaciones u ON u.ubicacion_id = COALESCE(
    (SELECT TOP (1) x.ubicacion_id FROM planta.Ubicaciones x
     WHERE tm.sistema_id IS NOT NULL AND x.sistema_id = tm.sistema_id AND x.activa = 1
     ORDER BY CASE WHEN x.tipo = 'LINEA' THEN 0 ELSE 1 END, x.ubicacion_id),
    ub.ubicacion_id,
    (SELECT TOP (1) d.ubicacion_id FROM planta.Ubicaciones d WHERE d.tipo = 'DISPONIBLES' AND d.planta_num = pl.planta_num AND d.activa = 1 ORDER BY d.ubicacion_id));
GO
