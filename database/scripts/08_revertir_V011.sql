SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- 08_revertir_V011.sql
-- Deshace V011 (sondas, asignaciones y OPCION_CAPTURA) y sus procedimientos.
-- Borra los datos de esas tablas: hacer respaldo antes si ya hay sondas.
-- No toca nada mas. Re-ejecutable. Despues se puede volver a aplicar V011.
-- Ejecutar con una cuenta con escritura (no app_demo_user).
-- ============================================================

SET NOCOUNT ON;
GO

DROP PROCEDURE IF EXISTS dbo.sp_vx_sonda_registrar;
DROP PROCEDURE IF EXISTS dbo.sp_vx_sonda_asignar;
DROP PROCEDURE IF EXISTS dbo.sp_vx_sonda_desasignar;
DROP PROCEDURE IF EXISTS dbo.sp_vx_sonda_baja;
DROP PROCEDURE IF EXISTS dbo.sp_vx_sondas_listar;
DROP PROCEDURE IF EXISTS dbo.sp_vx_sonda_historial;
DROP PROCEDURE IF EXISTS dbo.sp_vx_opcion_captura_cambiar;
DROP PROCEDURE IF EXISTS dbo.sp_vx_opcion_captura_leer;
DROP PROCEDURE IF EXISTS dbo.sp_vx_actor_admin_verificar;
GO

-- Los triggers y los indices se van con las tablas
DROP TABLE IF EXISTS dbo.AsignacionSondaCero;
DROP TABLE IF EXISTS dbo.Sondas;
GO

DELETE FROM dbo.ConfiguracionSistema WHERE clave = 'OPCION_CAPTURA';
GO

PRINT '-- V011 revertida.';
GO
