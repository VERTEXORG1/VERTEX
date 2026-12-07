SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- 28_revertir_V030.sql
-- Quita V030: tablas ProduccionLoteFechas, ProduccionLoteMes y CargasOrdenesMant (pierden sus filas); columnas nuevas
-- de ProduccionLotes e IntervencionesMantenimiento; CK de fuentes de tramos. Las ordenes con origen ARCHIVO se borran
-- antes de devolver CK_IntMant_origen a ('MANUAL', 'MINADO').
-- Los procedimientos R__ que usen estas columnas se revierten ANTES con su version anterior de git.
-- Ejecutar con un login con escritura.
-- ============================================================
SET NOCOUNT ON;
GO
DELETE FROM dbo.AuditoriaAcciones
WHERE accion IN ('PROD_LOTE_VENCER', 'PROD_LOTE_SIGUIENTE', 'ORDENES_CARGAR', 'ORDEN_CLASIFICAR', 'ORDENES_CONFIRMAR');
GO
IF OBJECT_ID('dbo.CK_ProdTramos_fuentes', 'C') IS NOT NULL
    ALTER TABLE dbo.ProduccionTramos DROP CONSTRAINT CK_ProdTramos_fuentes;
GO
-- Tramos con fuente CIERRE vuelven a CLIC antes de recrear los CHECK de V015
UPDATE dbo.ProduccionTramos SET inicio_fuente = 'CLIC' WHERE inicio_fuente = 'CIERRE';
UPDATE dbo.ProduccionTramos SET fin_fuente = 'CLIC' WHERE fin_fuente = 'CIERRE';
IF OBJECT_ID('dbo.CK_ProdTramos_inicio_fte', 'C') IS NULL
    ALTER TABLE dbo.ProduccionTramos ADD CONSTRAINT CK_ProdTramos_inicio_fte CHECK (inicio_fuente IS NULL OR inicio_fuente IN ('PAQUETE', 'CLIC'));
IF OBJECT_ID('dbo.CK_ProdTramos_fin_fte', 'C') IS NULL
    ALTER TABLE dbo.ProduccionTramos ADD CONSTRAINT CK_ProdTramos_fin_fte CHECK (fin_fuente IS NULL OR fin_fuente IN ('PAQUETE', 'CLIC'));
GO
-- Seccion 8: avisos CRUCE_SAP (el trigger impide borrar: se apaga un momento), CK del tipo y equipo_id
IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_CambEst_tipo' AND definition LIKE '%CRUCE_SAP%')
BEGIN
    DISABLE TRIGGER dbo.TR_CambEst_no_borrar ON dbo.CambiosEstado;
    DELETE FROM dbo.CambiosEstado WHERE tipo = 'CRUCE_SAP';
    ENABLE TRIGGER dbo.TR_CambEst_no_borrar ON dbo.CambiosEstado;
    ALTER TABLE dbo.CambiosEstado DROP CONSTRAINT CK_CambEst_tipo;
    ALTER TABLE dbo.CambiosEstado ADD CONSTRAINT CK_CambEst_tipo CHECK (tipo IN ('SIN_DATOS', 'SONDA', 'REEMPLAZADO', 'ADVERTENCIA'));
END
GO
-- (PREVENTIVO_TOLERANCIA_DIAS es de V019: no se borra)
-- Ordenes
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_IntMant_numero_sap')
    DROP INDEX UX_IntMant_numero_sap ON dbo.IntervencionesMantenimiento;
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_IntMant_pendientes')
    DROP INDEX IX_IntMant_pendientes ON dbo.IntervencionesMantenimiento;
GO
IF COL_LENGTH('dbo.IntervencionesMantenimiento', 'especialidad') IS NOT NULL
BEGIN
    EXEC (N'DELETE p FROM dbo.IntervencionPersonal p JOIN dbo.IntervencionesMantenimiento i ON i.intervencion_id = p.intervencion_id WHERE i.origen = ''ARCHIVO''');
    EXEC (N'DELETE r FROM dbo.IntervencionRepuestos r JOIN dbo.IntervencionesMantenimiento i ON i.intervencion_id = r.intervencion_id WHERE i.origen = ''ARCHIVO''');
    EXEC (N'DELETE FROM dbo.IntervencionesMantenimiento WHERE origen = ''ARCHIVO''');
    EXEC (N'DELETE FROM dbo.IntervencionesMantenimiento WHERE equipo_id IS NULL');
    ALTER TABLE dbo.IntervencionesMantenimiento ALTER COLUMN equipo_id UNIQUEIDENTIFIER NOT NULL;
    ALTER TABLE dbo.IntervencionesMantenimiento DROP CONSTRAINT CK_IntMant_especialidad, FK_IntMant_carga;
    ALTER TABLE dbo.IntervencionesMantenimiento DROP COLUMN especialidad, carga_id, fecha_programada, fecha_ultima_sap;
END
GO
IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_IntMant_origen' AND definition LIKE '%ARCHIVO%')
BEGIN
    ALTER TABLE dbo.IntervencionesMantenimiento DROP CONSTRAINT CK_IntMant_origen;
    ALTER TABLE dbo.IntervencionesMantenimiento ADD CONSTRAINT CK_IntMant_origen CHECK (origen IN ('MANUAL', 'MINADO'));
END
GO
IF OBJECT_ID('dbo.CargasOrdenesMant', 'U') IS NOT NULL DROP TABLE dbo.CargasOrdenesMant;
GO
-- Lotes
IF OBJECT_ID('dbo.ProduccionLoteMes', 'U') IS NOT NULL DROP TABLE dbo.ProduccionLoteMes;
IF OBJECT_ID('dbo.ProduccionLoteFechas', 'U') IS NOT NULL DROP TABLE dbo.ProduccionLoteFechas;   -- el trigger cae con la tabla
GO
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_ProdLotes_linea_real')
    DROP INDEX IX_ProdLotes_linea_real ON dbo.ProduccionLotes;
GO
IF COL_LENGTH('dbo.ProduccionLotes', 'inicio_vigente') IS NOT NULL
BEGIN
    ALTER TABLE dbo.ProduccionLotes DROP CONSTRAINT CK_ProdLotes_vigente, CK_ProdLotes_real, CK_ProdLotes_origen, DF_ProdLotes_origen;
    ALTER TABLE dbo.ProduccionLotes DROP COLUMN inicio_vigente, fin_vigente, inicio_real, fin_real, fin_abierto_en, origen_lote;
END
GO
PRINT '-- V030 revertida.';
GO
