SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO
-- ============================================================
-- V078__v2_resumen_diario_llenado_inicial.sql   (F07, llenado inicial del resumen diario)
-- ESCRITA, SIN APLICAR. Ejecutar solo en VERTEX_V2, DESPUES de V075, V076, V077 y de aplicar los R__ siguientes (en este orden):
--   R__fn_vx_resumen_equipo_calc_v2, R__fn_vx_resumen_caja_calc_v2, R__sp_vx_resumen_diario_recalcular_v2
--   sqlcmd -S localhost -E -d VERTEX_V2 -I -i V078__v2_resumen_diario_llenado_inicial.sql
-- Llena v2.ResumenDiarioEquipo y v2.ResumenDiarioCaja con TODO el rango que tiene detalle (hoy: 2026-07-01 a 2026-12-12) llamando a
-- dbo.sp_vx_resumen_diario_recalcular_v2 (lotes de 7 dias, una transaccion por lote). Datos: 4,0 M filas de LecturasInversor5min,
-- 1,9 M de LecturasNodo5min, 0,17 M de LecturasPiezasNodo. Tiempo estimado: 1 a 3 minutos (agrupar 4 M filas por dia/equipo; el resto
-- es pequeno). Resultado esperado: ~165 dias x ~110 equipos = ~18 000 filas de equipo y ~165 x 60 = ~9 900 de caja. Es la corrida
-- completa que pide el visto bueno del usuario antes de ejecutarse.
-- IDEMPOTENTE: repetirla reemplaza el resumen de los dias con detalle y deja igual los demas.
-- REVERSA:  TRUNCATE TABLE v2.ResumenDiarioEquipo; TRUNCATE TABLE v2.ResumenDiarioCaja;
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'V078: solo se ejecuta en VERTEX_V2 (base actual: %s).', 16, 1, N'otra');
    SET NOEXEC ON;
END;
GO

BEGIN TRY
    IF OBJECT_ID(N'v2.ResumenDiarioEquipo', N'U') IS NULL OR OBJECT_ID(N'v2.ResumenDiarioCaja', N'U') IS NULL
        THROW 51080, N'V078: faltan v2.ResumenDiarioEquipo / v2.ResumenDiarioCaja (V075, V076).', 1;
    IF OBJECT_ID(N'dbo.sp_vx_resumen_diario_recalcular_v2', N'P') IS NULL
        OR OBJECT_ID(N'dbo.fn_vx_resumen_equipo_calc_v2', N'IF') IS NULL OR OBJECT_ID(N'dbo.fn_vx_resumen_caja_calc_v2', N'IF') IS NULL
        THROW 51081, N'V078: faltan los R__ de resumen diario (fn_vx_resumen_equipo_calc_v2, fn_vx_resumen_caja_calc_v2, sp_vx_resumen_diario_recalcular_v2).', 1;

    DECLARE @d0 date = (SELECT CAST(MIN(m) AS date) FROM (SELECT MIN(instante) AS m FROM dbo.LecturasInversor5min
                                                          UNION ALL SELECT MIN(instante) FROM dbo.LecturasNodo5min
                                                          UNION ALL SELECT MIN(instante) FROM dbo.LecturasPiezasNodo) x);
    IF @d0 IS NULL
        PRINT N'V078: no hay detalle de lecturas; nada que llenar.';
    ELSE
    BEGIN
        DECLARE @t0 datetime2(3) = SYSUTCDATETIME();
        PRINT CONCAT(N'V078: llenando desde ', CONVERT(nvarchar(10), @d0, 23), N' hasta hoy (UTC).');
        EXEC dbo.sp_vx_resumen_diario_recalcular_v2 @desde = @d0, @hasta = NULL, @lote_dias = 7;
        DECLARE @fe int = (SELECT COUNT(*) FROM v2.ResumenDiarioEquipo), @fc int = (SELECT COUNT(*) FROM v2.ResumenDiarioCaja);
        PRINT CONCAT(N'V078: listo en ', DATEDIFF(SECOND, @t0, SYSUTCDATETIME()), N' s; filas equipo = ', @fe, N', filas caja = ', @fc, N'.');
    END
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
SET NOEXEC OFF;
GO
