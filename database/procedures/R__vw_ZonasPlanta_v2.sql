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
-- R__vw_ZonasPlanta_v2.sql   (F07, esquema v2; version de la vista dbo.ZonasPlanta)
-- ESCRITA, SIN APLICAR. Vista de compatibilidad con el nombre «zona» sobre v2.Ubicaciones (antes dbo.Lugares). Solo lectura.
-- CAMBIOS: lugar_id -> zona_id = ubicacion_id (smallint); padre_lugar_id -> padre_zona_id = padre_id; planta_id (guid) -> planta_num (tinyint);
--   tipo_valor_id -> tipo (texto: codigo de TIPO_LUGAR); linea_id (guid) -> sistema_id (smallint); x_m, y_m, ancho_m, alto_m = plano_x, plano_y, plano_ancho, plano_largo.
--   caja_id y tramo_id YA NO EXISTEN en Ubicaciones (la caja y el tramo apuntan a la ubicacion, no al reves): salen de la vista. Se agrega seccion_id.
-- REVERSA: DROP VIEW dbo.ZonasPlanta_v2;
-- ============================================================
CREATE OR ALTER VIEW dbo.ZonasPlanta_v2
AS
SELECT u.ubicacion_id AS zona_id, u.planta_num, u.padre_id AS padre_zona_id, u.codigo, u.nombre, u.tipo,
       u.sistema_id, u.seccion_id, u.referencia,
       u.plano_x AS x_m, u.plano_y AS y_m, u.plano_ancho AS ancho_m, u.plano_largo AS alto_m, u.activa
FROM v2.Ubicaciones u;
GO

SET NOEXEC OFF;
GO
