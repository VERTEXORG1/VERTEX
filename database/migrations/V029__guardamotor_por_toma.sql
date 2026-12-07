SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- V029__guardamotor_por_toma.sql
-- F07 / S3 bloque 1: cada toma lleva su guardamotor (texto libre, p. ej. 'Guardamotor 1,6-2,5 A') y acciones de
-- auditoria de los procedimientos nuevos (rol_guardar, usuario_area_asignar, guardamotor de toma).
--   dbo.Tomas  + guardamotor NVARCHAR(100) NULL
-- Aditiva y re-ejecutable. NO inserta en schema_migrations. Solo ASCII.
-- Revertir: database/scripts/27_revertir_V029.sql (sin ciclo de reversa)
-- Aplica a: VERTEX_PRUEBA (VERTEX_DEMO y VERTEX_REAL en S11)
-- ============================================================
SET NOCOUNT ON;
GO

IF COL_LENGTH('dbo.Tomas', 'guardamotor') IS NULL
BEGIN
    ALTER TABLE dbo.Tomas ADD guardamotor NVARCHAR(100) NULL;
    PRINT '++ Tomas.guardamotor agregada.';
END
GO

IF OBJECT_ID('dbo.AuditoriaAcciones', 'U') IS NOT NULL
    INSERT INTO dbo.AuditoriaAcciones (accion, categoria, area, origen)
    SELECT v.accion, v.categoria, v.area, v.origen
    FROM (VALUES
        ('ROL_GUARDAR',            'USUARIO', 'SEG', 'MANUAL'),
        ('USUARIO_AREA_ASIGNAR',   'USUARIO', 'SEG', 'MANUAL'),
        ('TOMA_GUARDAMOTOR',       'TOMA',    'PLA', 'MANUAL')
    ) AS v (accion, categoria, area, origen)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.AuditoriaAcciones c WHERE c.accion = v.accion);
GO

PRINT '-- V029 aplicada.';
GO
