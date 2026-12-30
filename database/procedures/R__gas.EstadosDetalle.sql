SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__gas.EstadosDetalle.sql  (V110/V111)
-- Vista comun de planta.EstadosEquipo con los codigos de equipo, evento y contraparte. REVERSA: DROP VIEW gas.EstadosDetalle;
-- ============================================================
CREATE OR ALTER VIEW gas.EstadosDetalle
AS
SELECT s.estado_id, s.equipo_num, e.codigo AS equipo_codigo, s.estado, c.codigo AS tipo_evento, k.codigo AS contraparte_codigo, s.inicio, s.fin,
       s.consumo_m3h, s.porcentaje, s.caudal_gal_h, s.descargue_id, s.registrado_por, s.registrado_en, s.reemplaza_a, s.anulada_en, s.anulada_por
FROM planta.EstadosEquipo s
JOIN planta.Equipos e ON e.equipo_num = s.equipo_num
LEFT JOIN planta.Equipos k ON k.equipo_num = s.contraparte_num
LEFT JOIN sistema.Catalogos c ON c.catalogo_id = s.tipo_evento;
GO
