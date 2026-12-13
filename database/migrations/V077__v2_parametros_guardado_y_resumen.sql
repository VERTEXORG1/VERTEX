SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO
-- ============================================================
-- V077__v2_parametros_guardado_y_resumen.sql   (F07, guardado configurable + parametros del resumen diario)
-- ESCRITA, SIN APLICAR. Ejecutar solo en VERTEX_V2:
--   sqlcmd -S localhost -E -d VERTEX_V2 -I -i V077__v2_parametros_guardado_y_resumen.sql
-- No requiere V075/V076. Siembra en dbo.ConfiguracionSistema (por ahora; pasan a Parametros cuando A cierre ese grupo) las claves,
-- solo si no existen (no pisa valores ya cambiados por el administrador):
--   CRUDO_DIAS             = valor de CRUDO_RETENCION_DIAS si existe, si no 14   dias de JSON crudo (RegistrosOriginales/PaquetesAdquisicion)
--   DETALLE_CORTES         = 15,FIN     cortes del detalle de 5 min por mes: 15,FIN | 10,20,FIN (dias 1..28 y FIN obligatorio)
--   DETALLE_MESES          = 3          meses completos de detalle de 5 min que se conservan ademas del mes en curso
--   RESUMEN_DIAS_RECALCULO = 3          dias que recalcula sp_vx_resumen_diario_recalcular_v2 sin parametros (hoy incluido)
--   RESUMEN_CONTROL_DIAS   = 7          dias (hasta ayer) que revisa sp_vx_resumen_diario_control_v2
--   RESUMEN_CONTROL_TOL_SEG= 60         tolerancia del control en segundos de marcha por equipo y dia
--   RESUMEN_CONTROL_TOL_KWH= 0.05       tolerancia del control en kWh por equipo y dia
-- Los valores por defecto de DETALLE_MESES (3) y DETALLE_CORTES son una propuesta de B: confirmar con el usuario (cuanto detalle
-- cabe en 10 GB: ver EVAL_B_RENDIMIENTO). El procedimiento sp_vx_guardado_aplicar_v2 no borra nada si @simular = 1 (por defecto).
-- IDEMPOTENTE. REVERSA:
--   DELETE dbo.ConfiguracionSistema WHERE clave IN ('CRUDO_DIAS','DETALLE_CORTES','DETALLE_MESES','RESUMEN_DIAS_RECALCULO',
--       'RESUMEN_CONTROL_DIAS','RESUMEN_CONTROL_TOL_SEG','RESUMEN_CONTROL_TOL_KWH');
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'V077: solo se ejecuta en VERTEX_V2 (base actual: %s).', 16, 1, N'otra');
    SET NOEXEC ON;
END;
GO

BEGIN TRY
    IF OBJECT_ID(N'dbo.ConfiguracionSistema', N'U') IS NULL
        THROW 51079, N'V077: falta dbo.ConfiguracionSistema.', 1;

    DECLARE @crudo nvarchar(1000) = ISNULL((SELECT valor FROM dbo.ConfiguracionSistema WHERE clave = 'CRUDO_RETENCION_DIAS'), N'14');
    DECLARE @n int = 0, @k int;

    BEGIN TRANSACTION;
    DECLARE @p TABLE (clave varchar(80) NOT NULL, valor nvarchar(1000) NOT NULL, descripcion nvarchar(600) NOT NULL);
    INSERT INTO @p (clave, valor, descripcion) VALUES
      ('CRUDO_DIAS', @crudo, N'Dias que se guarda el JSON crudo (RegistrosOriginales y PaquetesAdquisicion). Lo aplica sp_vx_guardado_aplicar_v2.'),
      ('DETALLE_CORTES', N'15,FIN', N'Cortes del detalle de 5 min dentro del mes: 15,FIN o 10,20,FIN (dias 1..28; FIN obligatorio).'),
      ('DETALLE_MESES', N'3', N'Meses completos de detalle de 5 min que se conservan en la base ademas del mes en curso.'),
      ('RESUMEN_DIAS_RECALCULO', N'3', N'Dias (hoy incluido) que recalcula el resumen diario cuando no se indica rango.'),
      ('RESUMEN_CONTROL_DIAS', N'7', N'Dias (hasta ayer UTC) que revisa el control nocturno del resumen diario contra el detalle.'),
      ('RESUMEN_CONTROL_TOL_SEG', N'60', N'Tolerancia del control del resumen diario en segundos de marcha por equipo y dia.'),
      ('RESUMEN_CONTROL_TOL_KWH', N'0.05', N'Tolerancia del control del resumen diario en kWh por equipo y dia.');
    INSERT INTO dbo.ConfiguracionSistema (clave, valor, descripcion)
    SELECT p.clave, p.valor, p.descripcion FROM @p p
    WHERE NOT EXISTS (SELECT 1 FROM dbo.ConfiguracionSistema c WHERE c.clave = p.clave);
    SET @k = @@ROWCOUNT;
    COMMIT TRANSACTION;
    PRINT CONCAT(N'V077: parametros sembrados = ', @k, N' (los que ya existian no se tocan).');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
SET NOEXEC OFF;
GO
