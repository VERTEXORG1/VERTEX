SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- 48_revertir_graficas.sql (11/12/2026)
-- Quita los 6 procedimientos de la pestana Graficas. No toca la tabla GraficasGuardadas (es de V027).
-- Ejecutar con un login con escritura: sqlcmd -S localhost -E -C -I -d VERTEX_PRUEBA -i scripts/48_revertir_graficas.sql
-- ============================================================
DROP PROCEDURE IF EXISTS dbo.sp_vx_graficas_objetos;
DROP PROCEDURE IF EXISTS dbo.sp_vx_graficas_series;
DROP PROCEDURE IF EXISTS dbo.sp_vx_graficas_bandas;
DROP PROCEDURE IF EXISTS dbo.sp_vx_grafica_vista_guardar;
DROP PROCEDURE IF EXISTS dbo.sp_vx_graficas_listar;
DROP PROCEDURE IF EXISTS dbo.sp_vx_grafica_borrar;
GO
