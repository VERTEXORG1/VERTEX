SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- 46_revertir_V046.sql
-- Quita V046: borra de AuditoriaAcciones USUARIO_EDITAR, PROD_PRODUCTO_GUARDAR y PROD_FORMATO_GUARDAR y los procedimientos nuevos
-- sp_vx_usuario_guardar, sp_vx_producto_guardar, sp_vx_formato_guardar. Los 5 procedimientos con @motivo nuevo
-- (personal, repuesto, plan_mantenimiento, causa_paro, capacidad_linea_formato) son compatibles: para volver, aplicar su version anterior de git.
-- ============================================================
SET NOCOUNT ON;
SET XACT_ABORT ON;
BEGIN TRANSACTION;
IF OBJECT_ID('dbo.sp_vx_usuario_guardar', 'P') IS NOT NULL DROP PROCEDURE dbo.sp_vx_usuario_guardar;
IF OBJECT_ID('dbo.sp_vx_producto_guardar', 'P') IS NOT NULL DROP PROCEDURE dbo.sp_vx_producto_guardar;
IF OBJECT_ID('dbo.sp_vx_formato_guardar', 'P') IS NOT NULL DROP PROCEDURE dbo.sp_vx_formato_guardar;
IF OBJECT_ID('dbo.AuditoriaAcciones', 'U') IS NOT NULL
    DELETE FROM dbo.AuditoriaAcciones WHERE accion IN ('USUARIO_EDITAR', 'PROD_PRODUCTO_GUARDAR', 'PROD_FORMATO_GUARDAR');
IF OBJECT_ID('dbo.schema_migrations', 'U') IS NOT NULL DELETE FROM dbo.schema_migrations WHERE version = 'V046';
COMMIT TRANSACTION;
GO
PRINT '-- V046 revertida.';
GO
