SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- 21_revertir_V023.sql
-- Quita V023 (paros, causas y calendario de lineas).
-- BORRA Paros, CalendarioLineas y CausasParo, las advertencias de CambiosEstado (tipo ADVERTENCIA) y las
-- columnas nuevas de CambiosEstado y Equipos: respaldar antes.
-- Si V025 ya apunta a CausasParo, revertir V025 primero.
-- Procedimientos: devolver sp_vx_cambio_estado_clasificar a su version de git.
-- Ejecutar con un login con escritura (-E).
-- ============================================================
SET NOCOUNT ON;
DROP VIEW IF EXISTS dbo.vw_Bandeja;

-- Llaves hacia CausasParo / Paros desde V021 y V022
IF EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_SesMar_paro')       ALTER TABLE dbo.SesionesMarcha DROP CONSTRAINT FK_SesMar_paro;
IF EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_SesMarcha_causa')   ALTER TABLE dbo.SesionesMarcha DROP CONSTRAINT FK_SesMarcha_causa;
IF EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_IntEnRed_causa')    ALTER TABLE dbo.InterrupcionesEnergiaRed DROP CONSTRAINT FK_IntEnRed_causa;
IF EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_EvTension_causa')   ALTER TABLE dbo.EventosTension DROP CONSTRAINT FK_EvTension_causa;

-- CambiosEstado: las advertencias nacen en V023; se quitan para devolver el CHECK original
IF COL_LENGTH('dbo.CambiosEstado', 'advertencia_valor_id') IS NOT NULL
BEGIN
    DISABLE TRIGGER dbo.TR_CambEst_no_borrar ON dbo.CambiosEstado;
    EXEC (N'DELETE FROM dbo.CambiosEstado WHERE tipo = ''ADVERTENCIA'';');
    ENABLE TRIGGER dbo.TR_CambEst_no_borrar ON dbo.CambiosEstado;
END
IF EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID('dbo.CambiosEstado') AND name = 'UX_CambEst_abierto')
    CREATE UNIQUE INDEX UX_CambEst_abierto ON dbo.CambiosEstado (equipo_id, tipo) WHERE estado <> 'CERRADO' WITH (DROP_EXISTING = ON);
IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_CambEst_tipo' AND parent_object_id = OBJECT_ID('dbo.CambiosEstado'))
    ALTER TABLE dbo.CambiosEstado DROP CONSTRAINT CK_CambEst_tipo;
ALTER TABLE dbo.CambiosEstado ADD CONSTRAINT CK_CambEst_tipo CHECK (tipo IN ('SIN_DATOS', 'SONDA', 'REEMPLAZADO'));

IF EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_CambEst_causa')  ALTER TABLE dbo.CambiosEstado DROP CONSTRAINT FK_CambEst_causa;
IF EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_CambEst_paro')   ALTER TABLE dbo.CambiosEstado DROP CONSTRAINT FK_CambEst_paro;
IF EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_CambEst_advert') ALTER TABLE dbo.CambiosEstado DROP CONSTRAINT FK_CambEst_advert;
IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_CambEst_refuerzos') ALTER TABLE dbo.CambiosEstado DROP CONSTRAINT CK_CambEst_refuerzos;
IF COL_LENGTH('dbo.CambiosEstado', 'causa_id') IS NOT NULL              ALTER TABLE dbo.CambiosEstado DROP COLUMN causa_id;
IF COL_LENGTH('dbo.CambiosEstado', 'paro_id') IS NOT NULL               ALTER TABLE dbo.CambiosEstado DROP COLUMN paro_id;
IF COL_LENGTH('dbo.CambiosEstado', 'advertencia_valor_id') IS NOT NULL  ALTER TABLE dbo.CambiosEstado DROP COLUMN advertencia_valor_id;
IF COL_LENGTH('dbo.CambiosEstado', 'refuerzos') IS NOT NULL             ALTER TABLE dbo.CambiosEstado DROP COLUMN refuerzos;
IF COL_LENGTH('dbo.CambiosEstado', 'evento_id') IS NOT NULL             ALTER TABLE dbo.CambiosEstado DROP COLUMN evento_id;

-- Equipos: marca "revisar antes de usar"
IF EXISTS (SELECT 1 FROM sys.default_constraints WHERE name = 'DF_Equipos_revisar') ALTER TABLE dbo.Equipos DROP CONSTRAINT DF_Equipos_revisar;
IF COL_LENGTH('dbo.Equipos', 'revisar_antes_uso') IS NOT NULL  ALTER TABLE dbo.Equipos DROP COLUMN revisar_antes_uso;
IF COL_LENGTH('dbo.Equipos', 'revisar_cambio_id') IS NOT NULL  ALTER TABLE dbo.Equipos DROP COLUMN revisar_cambio_id;
IF COL_LENGTH('dbo.Equipos', 'revisar_desde') IS NOT NULL      ALTER TABLE dbo.Equipos DROP COLUMN revisar_desde;

DROP TRIGGER IF EXISTS dbo.TR_Paros_no_borrar;
DROP TRIGGER IF EXISTS dbo.TR_CalLin_no_borrar;
DROP TABLE IF EXISTS dbo.CalendarioLineas;
DROP TABLE IF EXISTS dbo.Paros;           -- incluye nota_descarte
DROP TABLE IF EXISTS dbo.CausasParo;      -- incluye las 19 causas
-- [S2] Etapa 3: acciones de auditoria y parametros sembrados por V023
DELETE FROM dbo.AuditoriaAcciones WHERE accion IN ('PARO_REVISAR', 'PARO_REGISTRAR', 'PARO_CLASIFICAR', 'CAUSA_PARO_GUARDAR', 'CALENDARIO_LINEA_GUARDAR');
DELETE FROM dbo.ConfiguracionSistema WHERE clave IN ('PARO_MIN_MIN', 'PAROS_VENTANA_H', 'PARO_REEMPLAZO_MIN', 'SOBRECARGA_PREVIA_MIN', 'SEDIM_HISTORIA_DIAS', 'SEDIM_MUESTRAS_MIN', 'LINEAS_APAGADAS_PROGRAMA');
IF OBJECT_ID('dbo.schema_migrations', 'U') IS NOT NULL
    DELETE FROM dbo.schema_migrations WHERE version = 'V023';
PRINT '-- V023 revertida.';
GO
