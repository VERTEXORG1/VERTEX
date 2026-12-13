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
-- R__vw_EquiposCero_v2.sql  (F07, esquema v2; version de dbo.EquiposCero)  ESCRITA, SIN APLICAR.
-- Los equipos de tipo CERO (v2.TiposEquipo.grupo = 'CERO': CERO_SIMPLE y CERO_DOBLE). Vista dbo.EquiposCero_v2.
-- CAMBIOS: equipo_id guid -> equipo_num; tipo_equipo_id/perfil_id -> tipo_equipo_num (el perfil ES el tipo en v2; se expone tipo_codigo);
--   area_id desaparece (el area sale de sistema_id -> seccion_id, se expone seccion_id); linea_id -> sistema_id; num_serie -> serie;
--   campo con enie de la vieja -> anio_fabricacion; descripcion y creado_en no existen en v2.Equipos (no migrados). REVERSA: DROP VIEW dbo.EquiposCero_v2;
-- ============================================================
CREATE OR ALTER VIEW dbo.EquiposCero_v2
AS
SELECT e.equipo_num, e.codigo, e.nombre, e.tipo_equipo_num, t.codigo AS tipo_codigo, e.sistema_id, s.seccion_id,
       e.serie, e.fabricante, e.modelo, e.anio_fabricacion, e.activo
FROM v2.Equipos e
JOIN v2.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num
LEFT JOIN v2.Sistemas s ON s.sistema_id = e.sistema_id
WHERE t.grupo = 'CERO';
GO
