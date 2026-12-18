SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__mantenimiento.ResumenIntervenciones.sql  (F07, esquema v2; version de dbo.vw_ResumenIntervenciones, que vive solo en la base)
-- ESCRITA, SIN APLICAR. Resumen de intervenciones por CERO y tipo de mantenimiento. «CERO» = planta.TiposEquipo.grupo = 'CERO' (la vista dbo.EquiposCero ya no existe).
-- CAMBIO: equipo_id (guid) -> equipo_num (smallint). Una vista no recibe el actor: no aplica el filtro de area (lo aplican los procedimientos y el backend).
-- REVERSA: DROP VIEW mantenimiento.ResumenIntervenciones;
-- ============================================================
CREATE OR ALTER VIEW mantenimiento.ResumenIntervenciones AS
SELECT
    e.equipo_num,
    e.codigo                        AS equipo_codigo,
    e.nombre                        AS equipo_nombre,
    im.tipo_mantenimiento,
    COUNT(*)                        AS total_intervenciones,
    MAX(im.fecha_inicio)            AS ultima_intervencion,
    MIN(im.fecha_inicio)            AS primera_intervencion
FROM mantenimiento.Intervenciones im
INNER JOIN planta.Equipos e ON e.equipo_num = im.equipo_num
INNER JOIN planta.TiposEquipo te ON te.tipo_equipo_num = e.tipo_equipo_num AND te.grupo = 'CERO'
GROUP BY e.equipo_num, e.codigo, e.nombre, im.tipo_mantenimiento;
GO
