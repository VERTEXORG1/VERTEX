SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- 20_revertir_V022.sql
-- Quita V022 (interrupciones de energia y red, bajones de tension).
-- Los cortes de planta (ENERGIA_PLANTA) que no esten en CortesEnergia_V013 se copian de vuelta antes de
-- borrar; el resto (red local, energia de caja, bajones) se PIERDE: respaldar antes.
-- Revertir ANTES V023 (21_revertir_V023.sql): Paros apunta a InterrupcionesEnergiaRed.
-- procedimientos: devolver sp_vx_cambios_estado_detectar y sp_vx_estados_recalcular a su version de git.
-- Ejecutar con un login con escritura (-E).
-- ============================================================
SET NOCOUNT ON;
IF OBJECT_ID('dbo.Paros', 'U') IS NOT NULL
    THROW 50410, N'Revertir antes V023 (21_revertir_V023.sql): Paros referencia InterrupcionesEnergiaRed.', 1;

IF OBJECT_ID('dbo.CortesEnergia_V013', 'U') IS NOT NULL AND OBJECT_ID('dbo.InterrupcionesEnergiaRed', 'U') IS NOT NULL
BEGIN
    INSERT INTO dbo.CortesEnergia_V013 (inicio, fin, ceros_afectados, ceros)
    SELECT i.inicio, i.fin, i.tomas_en_marcha, i.nota
    FROM dbo.InterrupcionesEnergiaRed i
    WHERE i.clase = 'ENERGIA_PLANTA'
      AND NOT EXISTS (SELECT 1 FROM dbo.CortesEnergia_V013 c WHERE c.inicio = i.inicio);
END

DROP VIEW IF EXISTS dbo.CortesEnergia;      -- sus triggers INSTEAD OF se van con la vista
IF OBJECT_ID('dbo.CortesEnergia_V013', 'U') IS NOT NULL AND OBJECT_ID('dbo.CortesEnergia', 'U') IS NULL
    EXEC sp_rename 'dbo.CortesEnergia_V013', 'CortesEnergia';

DROP TRIGGER IF EXISTS dbo.TR_Interr_no_borrar;
DROP TRIGGER IF EXISTS dbo.TR_EvTens_no_borrar;
-- Las columnas causa_id, resuelto_por y resuelto_en (C3-11) se van con sus tablas
DROP TABLE IF EXISTS dbo.EventosTension;
DROP TABLE IF EXISTS dbo.InterrupcionesEnergiaRed;
IF OBJECT_ID('dbo.AuditoriaAcciones', 'U') IS NOT NULL
    DELETE FROM dbo.AuditoriaAcciones WHERE accion IN ('INTERRUPCION_RESOLVER');
GO
IF OBJECT_ID('dbo.schema_migrations', 'U') IS NOT NULL
    DELETE FROM dbo.schema_migrations WHERE version = 'V022';
PRINT '-- V022 revertida.';
GO
