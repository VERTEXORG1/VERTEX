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
-- V082__v2_grant_secuencia_lote.sql   (esquema v2)
-- ESCRITA, SIN APLICAR. Ejecutar solo en VERTEX_V2 con un login con permisos de administracion (-E):
--   sqlcmd -S localhost -E -d VERTEX_V2 -I -i V082__v2_grant_secuencia_lote.sql
-- PROPOSITO: POST /api/produccion/programa daba 500 porque el usuario de la app (app_demo_user) no tenia UPDATE sobre la SEQUENCE
--   v2.ProduccionLoteConsecutivo (creada en V058). La usan sp_vx_lote_siguiente_elegir_v2 (NEXT VALUE FOR), sp_vx_produccion_programa_cargar_v2 y
--   sp_vx_programa_modificar_v2 (sys.sp_sequence_get_range, que NO hereda permisos por encadenamiento de propiedad).
--   Esta migracion da GRANT UPDATE sobre esa SEQUENCE (unica SEQUENCE del esquema v2: CREATE SEQUENCE solo aparece en V058).
-- Solo permisos: no crea ni altera objetos ni toca datos. Idempotente (repetir un GRANT ya concedido no falla).
-- Guarda: si falta la SEQUENCE o el usuario app_demo_user en la base, lanza error y no hace nada.
-- REVERSA (manual):
--   REVOKE UPDATE ON OBJECT::v2.ProduccionLoteConsecutivo FROM app_demo_user;
-- Fecha: 13/12/2026.
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'V082: solo se ejecuta en VERTEX_V2 (base actual: %s).', 16, 1, N'otra');
    SET NOEXEC ON;
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.sequences WHERE object_id = OBJECT_ID(N'v2.ProduccionLoteConsecutivo'))
BEGIN
    RAISERROR(N'V082: no existe la SEQUENCE v2.ProduccionLoteConsecutivo (V058). No se hace nada.', 16, 1);
    SET NOEXEC ON;
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = N'app_demo_user')
BEGIN
    RAISERROR(N'V082: no existe el usuario app_demo_user en esta base. No se hace nada.', 16, 1);
    SET NOEXEC ON;
END;
GO

GRANT UPDATE ON OBJECT::v2.ProduccionLoteConsecutivo TO app_demo_user;
GO

SET NOEXEC OFF;
GO
-- Comprobacion (solo lectura): debe listar UPDATE / GRANT
SELECT p.permission_name, p.state_desc
FROM sys.database_permissions p
WHERE p.major_id = OBJECT_ID(N'v2.ProduccionLoteConsecutivo') AND p.grantee_principal_id = USER_ID(N'app_demo_user');
GO
PRINT N'V082 lista.';
GO
