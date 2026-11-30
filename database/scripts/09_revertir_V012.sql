SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- 09_revertir_V012.sql
-- Deshace V012 (cajas, nodos, tomas, inversores y perfiles) y sus procedimientos.
-- Borra los datos de esas tablas: hacer respaldo antes si ya hay nodos o inversores.
-- No toca V011 (sondas, sp_vx_actor_admin_verificar) ni nada mas. Re-ejecutable.
-- Despues se puede volver a aplicar V012 y sus procedimientos.
-- Ejecutar con una cuenta con escritura (no app_demo_user).
-- ============================================================

SET NOCOUNT ON;
GO

DROP PROCEDURE IF EXISTS dbo.sp_vx_caja_activar;
DROP PROCEDURE IF EXISTS dbo.sp_vx_caja_desactivar;
DROP PROCEDURE IF EXISTS dbo.sp_vx_caja_editar;
DROP PROCEDURE IF EXISTS dbo.sp_vx_nodo_registrar_editar;
DROP PROCEDURE IF EXISTS dbo.sp_vx_nodo_asignar_caja;
DROP PROCEDURE IF EXISTS dbo.sp_vx_nodo_retirar_caja;
DROP PROCEDURE IF EXISTS dbo.sp_vx_toma_configurar;
DROP PROCEDURE IF EXISTS dbo.sp_vx_inversor_registrar;
DROP PROCEDURE IF EXISTS dbo.sp_vx_inversor_asignar_toma;
DROP PROCEDURE IF EXISTS dbo.sp_vx_distribucion_obtener;
DROP PROCEDURE IF EXISTS dbo.sp_vx_arbol_obtener;
DROP PROCEDURE IF EXISTS dbo.sp_vx_caja_detalle_obtener;
DROP PROCEDURE IF EXISTS dbo.sp_vx_nodo_historial;
DROP PROCEDURE IF EXISTS dbo.sp_vx_nodos_listar;
DROP PROCEDURE IF EXISTS dbo.sp_vx_planta_auditar;
GO

-- Los triggers y los indices se van con las tablas (de las hijas a las padres)
DROP TABLE IF EXISTS dbo.TomaPresencia;
DROP TABLE IF EXISTS dbo.TomaInversorHistorial;
DROP TABLE IF EXISTS dbo.AsignacionNodoCaja;
DROP TABLE IF EXISTS dbo.Tomas;
DROP TABLE IF EXISTS dbo.Inversores;
DROP TABLE IF EXISTS dbo.PerfilRegistroVariables;
DROP TABLE IF EXISTS dbo.PerfilesRegistros;
DROP TABLE IF EXISTS dbo.Nodos;
DROP TABLE IF EXISTS dbo.CajasInversores;
GO

PRINT '-- V012 revertida.';
GO
