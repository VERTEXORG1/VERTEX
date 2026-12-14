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
-- V083__v2_permisos_secuencia_lote.sql   (esquema v2)
-- ESCRITA, SIN APLICAR. Ejecutar solo en VERTEX_V2 con un login con permisos de administracion (-E):
--   sqlcmd -S localhost -E -d VERTEX_V2 -I -i V083__v2_permisos_secuencia_lote.sql
-- PROPOSITO: deshacer V082. V082 dio GRANT UPDATE sobre v2.ProduccionLoteConsecutivo a app_demo_user, pero no sirvio: app_demo_user tiene DENY
--   INSERT/UPDATE/DELETE a nivel de esquema (v2 y dbo) y el DENY gana al GRANT. El diseño es que la app escriba solo via procedimientos (encadenamiento
--   de propiedad). NEXT VALUE FOR dentro de un procedimiento funciona sin permiso propio; lo que fallaba era sys.sp_sequence_get_range, que rompe la cadena.
--   Los procedimientos sp_vx_produccion_programa_cargar_v2 y sp_vx_programa_modificar_v2 ya usan NEXT VALUE FOR (13/12/2026), asi que el GRANT sobra.
--   ADEMAS (decision del usuario, opcion A): app_demo_user ve NULL en sys.default_constraints (DF_v2_ProduccionLotes_umbral) y en sys.sequences por falta
--   de permiso de metadatos; por eso programa_cargar_v2, programa_modificar_v2 y la vista previa leian umbral/siguiente valor NULL y el INSERT se rechazaba.
--   Se concede GRANT VIEW DEFINITION sobre v2.ProduccionLotes y v2.ProduccionLoteConsecutivo (solo metadatos, no da lectura ni escritura de datos).
-- Solo permisos (REVOKE UPDATE + 2 GRANT VIEW DEFINITION): no crea ni altera objetos ni toca datos. Idempotente (revocar un permiso inexistente no falla).
-- Guarda: si falta la SEQUENCE o el usuario app_demo_user en la base, lanza error y no hace nada.
-- REVERSA (manual):
--   REVOKE VIEW DEFINITION ON OBJECT::v2.ProduccionLotes FROM app_demo_user;
--   REVOKE VIEW DEFINITION ON OBJECT::v2.ProduccionLoteConsecutivo FROM app_demo_user;
-- Fecha: 13/12/2026.
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'V083: solo se ejecuta en VERTEX_V2 (base actual: %s).', 16, 1, N'otra');
    SET NOEXEC ON;
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.sequences WHERE object_id = OBJECT_ID(N'v2.ProduccionLoteConsecutivo'))
BEGIN
    RAISERROR(N'V083: no existe la SEQUENCE v2.ProduccionLoteConsecutivo (V058). No se hace nada.', 16, 1);
    SET NOEXEC ON;
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = N'app_demo_user')
BEGIN
    RAISERROR(N'V083: no existe el usuario app_demo_user en esta base. No se hace nada.', 16, 1);
    SET NOEXEC ON;
END;
GO

REVOKE UPDATE ON OBJECT::v2.ProduccionLoteConsecutivo FROM app_demo_user;
GRANT VIEW DEFINITION ON OBJECT::v2.ProduccionLotes TO app_demo_user;
GRANT VIEW DEFINITION ON OBJECT::v2.ProduccionLoteConsecutivo TO app_demo_user;
GO

SET NOEXEC OFF;
GO
-- Comprobacion (solo lectura): debe listar exactamente 2 filas VIEW DEFINITION / GRANT (ProduccionLotes y ProduccionLoteConsecutivo) y ninguna UPDATE
SELECT OBJECT_NAME(p.major_id) AS objeto, p.permission_name, p.state_desc
FROM sys.database_permissions p
WHERE p.class = 1 AND p.major_id IN (OBJECT_ID(N'v2.ProduccionLotes'), OBJECT_ID(N'v2.ProduccionLoteConsecutivo'))
  AND p.grantee_principal_id = USER_ID(N'app_demo_user') AND p.permission_name IN (N'VIEW DEFINITION', N'UPDATE');
GO
PRINT N'V083 lista.';
GO
