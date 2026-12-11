SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- V046__auditoria_acciones_usuario_producto_formato.sql   (F07, mejoras 19 y 20)
-- Registra en dbo.AuditoriaAcciones las acciones de los procedimientos nuevos (R__, no estan en esta migracion):
--   USUARIO_EDITAR        (USUARIO, SEG)   sp_vx_usuario_guardar
--   PROD_PRODUCTO_GUARDAR (PROGRAMA, PRO)  sp_vx_producto_guardar   (misma categoria/area que PROD_CAPACIDAD_GUARDAR)
--   PROD_FORMATO_GUARDAR  (PROGRAMA, PRO)  sp_vx_formato_guardar
-- Idempotente. Reversa: scripts/46_revertir_V046.sql.
-- ============================================================
SET NOCOUNT ON;
SET XACT_ABORT ON;
BEGIN TRANSACTION;

IF OBJECT_ID('dbo.AuditoriaAcciones', 'U') IS NOT NULL
BEGIN
    INSERT INTO dbo.AuditoriaAcciones (accion, categoria, area, origen)
    SELECT v.accion, v.categoria, v.area, v.origen
    FROM (VALUES
        ('USUARIO_EDITAR',        'USUARIO',  'SEG', 'MANUAL'),
        ('PROD_PRODUCTO_GUARDAR', 'PROGRAMA', 'PRO', 'MANUAL'),
        ('PROD_FORMATO_GUARDAR',  'PROGRAMA', 'PRO', 'MANUAL')
    ) v (accion, categoria, area, origen)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.AuditoriaAcciones a WHERE a.accion = v.accion);
    PRINT '++ AuditoriaAcciones: USUARIO_EDITAR, PROD_PRODUCTO_GUARDAR, PROD_FORMATO_GUARDAR.';
END

COMMIT TRANSACTION;
GO
PRINT '-- V046 lista.';
GO
