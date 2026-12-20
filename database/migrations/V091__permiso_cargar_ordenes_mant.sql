:on error exit
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO
-- ============================================================
-- V091__permiso_cargar_ordenes_mant.sql   (F07; ESCRITA, SIN EJECUTAR; V090 esta reservada en F07_implementacion/ESTADO.md para borrar objetos sin uso)
-- Ejecutar solo en la base v2 (VERTEX_DEMO / VERTEX_V2) con login administrador:
--   sqlcmd -S localhost -E -C -d <BASE> -I -f 65001 -i V091__permiso_cargar_ordenes_mant.sql
-- QUE HACE (una transaccion, XACT_ABORT, TRY/CATCH con ROLLBACK; idempotente): permiso de accion «Cargar ordenes de mantenimiento» (CARGAR_ORDENES_MANT)
--   en seguridad.Permisos (tipo accion, nivel EDITAR) para los roles ING_MANT_MECANICO, ING_MANT_ELECTRICO e ING_MANTENIMIENTO, si no lo tienen ya. Sin tablas nuevas.
-- Despues: aplicar_funciones_vistas_y_procedimientos.ps1 (seguridad.tiene_accion, seguridad.guardar_permiso_accion, mantenimiento.cargar_ordenes_sap).
-- REVERSA: DELETE FROM seguridad.Permisos WHERE accion = 'CARGAR_ORDENES_MANT'; y borrar la fila V091 de sistema.MigracionesAplicadas.
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
BEGIN TRY
BEGIN TRANSACTION;

IF OBJECT_ID(N'seguridad.Permisos', N'U') IS NULL OR OBJECT_ID(N'sistema.MigracionesAplicadas', N'U') IS NULL
    THROW 50898, N'V091: faltan seguridad.Permisos o sistema.MigracionesAplicadas (aplicar antes V089).', 1;
IF (SELECT COUNT(*) FROM seguridad.Roles WHERE codigo IN ('ING_MANT_MECANICO', 'ING_MANT_ELECTRICO', 'ING_MANTENIMIENTO')) <> 3
    THROW 50898, N'V091: falta alguno de los roles ING_MANT_MECANICO, ING_MANT_ELECTRICO, ING_MANTENIMIENTO.', 1;

INSERT INTO seguridad.Permisos (rol_id, accion, nivel, cambiado_por, cambiado_en)
SELECT r.rol_id, 'CARGAR_ORDENES_MANT', 'EDITAR', NULL, SYSUTCDATETIME()
  FROM seguridad.Roles r
 WHERE r.codigo IN ('ING_MANT_MECANICO', 'ING_MANT_ELECTRICO', 'ING_MANTENIMIENTO')
   AND NOT EXISTS (SELECT 1 FROM seguridad.Permisos p WHERE p.rol_id = r.rol_id AND p.accion = 'CARGAR_ORDENES_MANT');

IF NOT EXISTS (SELECT 1 FROM sistema.MigracionesAplicadas WHERE version = N'V091')
    INSERT INTO sistema.MigracionesAplicadas (version, description, checksum, execution_ms)
    VALUES (N'V091', N'permiso_cargar_ordenes_mant (accion CARGAR_ORDENES_MANT para los tres roles de ingenieria de mantenimiento)', LOWER(CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', N'V091__permiso_cargar_ordenes_mant'), 2)), 0);

COMMIT TRANSACTION;

SELECT r.codigo AS rol, p.accion, p.nivel FROM seguridad.Permisos p JOIN seguridad.Roles r ON r.rol_id = p.rol_id WHERE p.accion = 'CARGAR_ORDENES_MANT' ORDER BY r.codigo;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
