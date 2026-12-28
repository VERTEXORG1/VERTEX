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
-- V104__rol_consulta_glp.sql
-- Ejecutar en la base v2 (VERTEX_V2 / VERTEX_DEMO) con login administrador, despues de V103:
--   sqlcmd -S localhost -E -C -d <BASE> -I -f 65001 -b -i V104__rol_consulta_glp.sql
-- QUE HACE (idempotente): agrega el rol CONSULTA_GLP (solo mirar la estacion de GLP) si no existe. No crea usuarios ni permisos.
--   El limite lo aplica el backend (src/shared/middleware/soloGas.ts): desplegarlo ANTES de asignar el rol a un usuario.
-- REVERSA (sin usuarios con el rol):
--   DELETE seguridad.Roles WHERE codigo = 'CONSULTA_GLP';
--   DELETE sistema.MigracionesAplicadas WHERE version = N'V104';
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
BEGIN TRY

IF DB_NAME() NOT IN (N'VERTEX_V2', N'VERTEX_DEMO')
    THROW 50899, N'V104: solo se ejecuta en VERTEX_V2 o VERTEX_DEMO.', 1;
IF OBJECT_ID(N'sistema.MigracionesAplicadas', N'U') IS NULL
   OR NOT EXISTS (SELECT 1 FROM sistema.MigracionesAplicadas WHERE version = N'V103')
    THROW 50899, N'V104: falta V103 en sistema.MigracionesAplicadas (aplicar antes V103).', 1;

BEGIN TRANSACTION;
IF NOT EXISTS (SELECT 1 FROM seguridad.Roles WHERE codigo = 'CONSULTA_GLP')
    INSERT INTO seguridad.Roles (codigo, nombre, descripcion, activo)
    VALUES ('CONSULTA_GLP', N'Consulta GLP', N'Solo mira la estación de GLP; el servidor le niega lo demás.', 1);
IF NOT EXISTS (SELECT 1 FROM sistema.MigracionesAplicadas WHERE version = N'V104')
    INSERT INTO sistema.MigracionesAplicadas (version, description, checksum, execution_ms)
    VALUES (N'V104', N'rol_consulta_glp', LOWER(CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', N'V104__rol_consulta_glp'), 2)), 0);
COMMIT TRANSACTION;

SELECT codigo, nombre, descripcion, activo FROM seguridad.Roles WHERE codigo = 'CONSULTA_GLP';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
