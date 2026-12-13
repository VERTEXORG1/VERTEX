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
-- R__vw_EquipoLugarVigente_v2.sql  (F07, esquema v2; version de dbo.vw_EquipoLugarVigente)
-- ESCRITA, SIN APLICAR. Donde esta cada CERO (grupo CERO de v2.TiposEquipo) ahora: la toma (inversor) si esta en una, si no la ultima senal manual o de baliza,
-- si no la ubicacion tipo DISPONIBLES de su planta. Misma logica; nombre con _v2.
-- CAMBIOS: equipo_id (guid) -> sale solo equipo_num; planta_id -> planta_num; lugar_id/lugar_codigo/lugar_nombre -> ubicacion_id/ubicacion_codigo/ubicacion_nombre;
--   Lugares -> v2.Ubicaciones; TomaInversorHistorial/UbicacionesActivo -> v2.MovimientosEquipo (destino inversor / ubicacion). v2.Ubicaciones NO tiene caja_id: la ubicacion
--   de una toma es la de su sistema (v2.Ubicaciones.sistema_id, tipo LINEA primero), como la fila de linea del viejo. Planta: la del sistema del equipo/toma; sin sistema, la unica planta activa.
-- REVERSA: DROP VIEW dbo.vw_EquipoLugarVigente_v2;
-- ============================================================
CREATE OR ALTER VIEW dbo.vw_EquipoLugarVigente_v2
AS
SELECT e.equipo_num, e.codigo AS equipo_codigo, pl.planta_num,
       u.ubicacion_id, u.codigo AS ubicacion_codigo, u.nombre AS ubicacion_nombre,
       CAST(CASE WHEN tm.inversor_num IS NOT NULL THEN 'TOMA'
                 WHEN ub.movimiento_num IS NOT NULL THEN ub.fuente
                 ELSE 'MANUAL' END AS VARCHAR(7))                     AS fuente,
       CASE WHEN tm.inversor_num IS NOT NULL THEN tm.desde
            WHEN ub.movimiento_num IS NOT NULL THEN ub.desde END      AS desde,
       CASE WHEN tm.inversor_num IS NULL AND ub.movimiento_num IS NOT NULL THEN ub.nota END AS nota
FROM v2.Equipos e
JOIN v2.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num AND t.grupo = 'CERO'
OUTER APPLY (SELECT TOP (1) mv.inversor_num, mv.desde, cj.sistema_id
             FROM v2.MovimientosEquipo mv
             JOIN v2.Inversores iv ON iv.inversor_num = mv.inversor_num
             JOIN v2.Cajas cj ON cj.caja_num = iv.caja_num
             WHERE mv.equipo_num = e.equipo_num AND mv.hasta IS NULL
             ORDER BY mv.desde DESC, mv.inversor_num) tm
OUTER APPLY (SELECT TOP (1) mv.movimiento_num, mv.ubicacion_id, mv.fuente, mv.desde, mv.nota
             FROM v2.MovimientosEquipo mv
             WHERE mv.equipo_num = e.equipo_num AND mv.hasta IS NULL AND mv.ubicacion_id IS NOT NULL AND mv.fuente IN ('MANUAL', 'BALIZA')
             ORDER BY mv.desde DESC) ub
OUTER APPLY (SELECT COALESCE((SELECT TOP (1) sc.planta_num FROM v2.Sistemas s JOIN v2.Secciones sc ON sc.seccion_id = s.seccion_id
                              WHERE s.sistema_id = COALESCE(e.sistema_id, tm.sistema_id)),
                             (SELECT TOP (1) p.planta_num FROM v2.Plantas p WHERE p.activa = 1 ORDER BY p.planta_num)) AS planta_num) pl
LEFT JOIN v2.Ubicaciones u ON u.ubicacion_id = COALESCE(
    (SELECT TOP (1) x.ubicacion_id FROM v2.Ubicaciones x
     WHERE tm.sistema_id IS NOT NULL AND x.sistema_id = tm.sistema_id AND x.activa = 1
     ORDER BY CASE WHEN x.tipo = 'LINEA' THEN 0 ELSE 1 END, x.ubicacion_id),
    ub.ubicacion_id,
    (SELECT TOP (1) d.ubicacion_id FROM v2.Ubicaciones d WHERE d.tipo = 'DISPONIBLES' AND d.planta_num = pl.planta_num AND d.activa = 1 ORDER BY d.ubicacion_id));
GO
