SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- 19_revertir_V021.sql
-- Quita V021 (sesiones de marcha y eventos del inversor).
-- BORRA SesionesMarcha y EventosInversor (con sus triggers "no borrar"): respaldar antes.
-- IntervalosFuncionamiento vuelve a aceptar filas nuevas.
-- Revertir ANTES V023 (21_revertir_V023.sql): Paros apunta a SesionesMarcha.
-- Ejecutar con un login con escritura (-E).
-- ============================================================
SET NOCOUNT ON;
IF OBJECT_ID('dbo.Paros', 'U') IS NOT NULL
    THROW 50410, N'Revertir antes V023 (21_revertir_V023.sql): Paros referencia SesionesMarcha.', 1;
DROP VIEW IF EXISTS dbo.vw_IntervalosFuncionamiento;
DROP TRIGGER IF EXISTS dbo.TR_IntFun_congelada;
DROP TRIGGER IF EXISTS dbo.TR_SesMar_no_borrar;
DROP TRIGGER IF EXISTS dbo.TR_EvInv_no_borrar;
-- Las columnas causa_id, resuelto_por, resuelto_en, origen_frecuencia y caudal_lh se van con sus tablas
DROP TABLE IF EXISTS dbo.EventosInversor;
DROP TABLE IF EXISTS dbo.SesionesMarcha;
DELETE FROM dbo.ConfiguracionSistema WHERE clave = 'SESION_VENTANA_SONDA_MIN';
IF OBJECT_ID('dbo.ParametrosHistorial', 'U') IS NOT NULL
    EXEC (N'DISABLE TRIGGER dbo.TR_ParamHist_no_borrar ON dbo.ParametrosHistorial; DELETE FROM dbo.ParametrosHistorial WHERE clave = ''SESION_VENTANA_SONDA_MIN'' AND ambito = ''GLOBAL''; ENABLE TRIGGER dbo.TR_ParamHist_no_borrar ON dbo.ParametrosHistorial;');
IF OBJECT_ID('dbo.AuditoriaAcciones', 'U') IS NOT NULL
    DELETE FROM dbo.AuditoriaAcciones WHERE accion IN ('SESION_RESOLVER', 'EVENTO_INVERSOR_CLASIFICAR');
GO
IF OBJECT_ID('dbo.schema_migrations', 'U') IS NOT NULL
    DELETE FROM dbo.schema_migrations WHERE version = 'V021';
PRINT '-- V021 revertida.';
GO
