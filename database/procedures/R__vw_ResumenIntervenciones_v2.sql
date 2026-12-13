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
-- R__vw_ResumenIntervenciones_v2.sql  (F07, esquema v2; version de dbo.vw_ResumenIntervenciones, que vive solo en la base)
-- ESCRITA, SIN APLICAR. Resumen de intervenciones por CERO y tipo de mantenimiento. «CERO» = v2.TiposEquipo.grupo = 'CERO' (la vista dbo.EquiposCero ya no existe).
-- CAMBIO: equipo_id (guid) -> equipo_num (smallint). Una vista no recibe el actor: no aplica el filtro de area (lo aplican los procedimientos y el backend).
-- REVERSA: DROP VIEW dbo.vw_ResumenIntervenciones_v2;
-- ============================================================
CREATE OR ALTER VIEW dbo.vw_ResumenIntervenciones_v2 AS
SELECT
    e.equipo_num,
    e.codigo                        AS equipo_codigo,
    e.nombre                        AS equipo_nombre,
    im.tipo_mantenimiento,
    COUNT(*)                        AS total_intervenciones,
    MAX(im.fecha_inicio)            AS ultima_intervencion,
    MIN(im.fecha_inicio)            AS primera_intervencion
FROM v2.Intervenciones im
INNER JOIN v2.Equipos e ON e.equipo_num = im.equipo_num
INNER JOIN v2.TiposEquipo te ON te.tipo_equipo_num = e.tipo_equipo_num AND te.grupo = 'CERO'
GROUP BY e.equipo_num, e.codigo, e.nombre, im.tipo_mantenimiento;
GO
