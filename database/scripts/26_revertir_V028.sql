SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- 26_revertir_V028.sql
-- Quita V028 (medidores, tarifas, precios y costos): vista, 7 tablas, catalogo PESTANA, roles TECNICO, CONTABILIDAD
-- y DIR_PRODUCCION (solo los creados por V028, por id fijo) y el permiso VER_COSTOS con sus RolPermisos.
-- No toca AUDITOR (ya venia de 01_reference_data) ni los valores de FRANJA_TARIFA, CALIDAD_PRODUCTO y CONCEPTO_COSTO (V017).
-- BORRA medidores, lecturas, tarifas, precios y la matriz por pestana; quita a los usuarios las asignaciones de los
-- roles borrados. Respaldar antes.
-- Los procedimientos R__ nuevos o cambiados se revierten con su version anterior de git.
-- Ejecutar con un login con escritura.
-- ============================================================
SET NOCOUNT ON;
DROP VIEW IF EXISTS dbo.vw_CostoOportunidad;
DROP TABLE IF EXISTS dbo.PermisosPestana;
DROP TABLE IF EXISTS dbo.PreciosRepuesto;
DROP TABLE IF EXISTS dbo.PreciosProducto;
DROP TABLE IF EXISTS dbo.CostosUnitarios;
DROP TABLE IF EXISTS dbo.TarifasEnergia;
DROP TABLE IF EXISTS dbo.LecturasMedidorEnergia;
DROP TABLE IF EXISTS dbo.MedidoresEnergia;
GO

DELETE FROM dbo.RolPermisos
WHERE permiso_id IN (SELECT permiso_id FROM dbo.Permisos WHERE codigo = 'VER_COSTOS');
DELETE FROM dbo.Permisos WHERE codigo = 'VER_COSTOS';

DECLARE @roles TABLE (rol_id UNIQUEIDENTIFIER);
INSERT INTO @roles (rol_id)
SELECT rol_id FROM dbo.Roles
WHERE (codigo = 'TECNICO'        AND rol_id = '11111111-1111-1111-1111-111111111108')
   OR (codigo = 'CONTABILIDAD'   AND rol_id = '11111111-1111-1111-1111-111111111109')
   OR (codigo = 'DIR_PRODUCCION' AND rol_id = '11111111-1111-1111-1111-11111111110A');
DELETE FROM dbo.UsuarioRoles WHERE rol_id IN (SELECT rol_id FROM @roles);
DELETE FROM dbo.RolPermisos  WHERE rol_id IN (SELECT rol_id FROM @roles);
DELETE FROM dbo.Roles        WHERE rol_id IN (SELECT rol_id FROM @roles);

DELETE FROM dbo.AuditoriaAcciones WHERE accion IN ('MEDIDOR_GUARDAR', 'MEDIDOR_LECTURA_REGISTRAR', 'TARIFA_ENERGIA_GUARDAR', 'PRECIO_PRODUCTO_GUARDAR',
                                                    'PRECIO_REPUESTO_GUARDAR', 'COSTO_UNITARIO_GUARDAR', 'PERMISOS_PESTANA_GUARDAR');
DELETE FROM dbo.CatalogosValores WHERE catalogo = 'PESTANA';
GO

DELETE FROM dbo.schema_migrations WHERE version = 'V028';
PRINT '-- V028 revertida.';
GO
