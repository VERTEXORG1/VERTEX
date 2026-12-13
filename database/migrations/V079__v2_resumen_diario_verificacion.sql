SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO
-- ============================================================
-- V079__v2_resumen_diario_verificacion.sql   (F07, verificacion del llenado inicial; solo lee)
-- ESCRITA, SIN APLICAR. Ejecutar solo en VERTEX_V2 despues de V078:
--   sqlcmd -S localhost -E -d VERTEX_V2 -I -i V079__v2_resumen_diario_verificacion.sql
-- No escribe nada. Comprueba, para todo el rango con detalle hasta ayer (UTC):
--   1) el resumen coincide con el detalle (sp_vx_resumen_diario_control_v2 con @fallar = 1: THROW 50775 si difiere);
--   2) kWh y segundos de marcha totales del resumen = suma del detalle (control independiente de la funcion de calculo);
--   3) una fila por (fecha, equipo) de LecturasInversor5min con equipo_num (conteo de pares distintos).
-- Tarda lo mismo que el llenado (recalcula en memoria). Si falla, ver las diferencias devueltas.
-- REVERSA: no aplica (no escribe).
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'V079: solo se ejecuta en VERTEX_V2 (base actual: %s).', 16, 1, N'otra');
    SET NOEXEC ON;
END;
GO

BEGIN TRY
    IF OBJECT_ID(N'dbo.sp_vx_resumen_diario_control_v2', N'P') IS NULL
        THROW 51082, N'V079: falta R__sp_vx_resumen_diario_control_v2.', 1;

    DECLARE @ayer date = DATEADD(DAY, -1, CAST(SYSUTCDATETIME() AS date));
    DECLARE @d0 date = (SELECT CAST(MIN(instante) AS date) FROM dbo.LecturasInversor5min);
    IF @d0 IS NOT NULL AND @d0 <= @ayer
    BEGIN
        DECLARE @dias int = DATEDIFF(DAY, @d0, @ayer) + 1, @dif int;
        DECLARE @seg_r bigint, @seg_d bigint, @wh_d bigint, @kwh_r decimal(18, 3), @pares_d int, @pares_r int;

        SELECT @seg_d = SUM(CAST(seg_marcha AS bigint)), @wh_d = SUM(CAST(energia_wh AS bigint))
        FROM dbo.LecturasInversor5min WHERE instante >= @d0 AND instante < DATEADD(DAY, 1, @ayer) AND equipo_num IS NOT NULL;
        SELECT @pares_d = COUNT(*) FROM (SELECT DISTINCT CAST(instante AS date) AS f, equipo_num AS e FROM dbo.LecturasInversor5min
                                          WHERE instante >= @d0 AND instante < DATEADD(DAY, 1, @ayer) AND equipo_num IS NOT NULL) z;
        SELECT @seg_r = SUM(CAST(seg_marcha AS bigint)), @kwh_r = SUM(kwh), @pares_r = SUM(CASE WHEN muestras > 0 THEN 1 ELSE 0 END)
        FROM v2.ResumenDiarioEquipo WHERE fecha >= @d0 AND fecha <= @ayer;

        IF @seg_r <> @seg_d OR ABS(@kwh_r - @wh_d / 1000.0) > 0.5 OR @pares_r <> @pares_d
        BEGIN
            DECLARE @m nvarchar(400) = CONCAT(N'V079: totales distintos. seg resumen=', @seg_r, N' detalle=', @seg_d, N'; kWh resumen=', @kwh_r,
                                              N' detalle=', @wh_d / 1000.0, N'; pares resumen=', @pares_r, N' detalle=', @pares_d, N'.');
            THROW 51083, @m, 1;
        END

        EXEC dbo.sp_vx_resumen_diario_control_v2 @dias = @dias, @hasta = @ayer, @fallar = 1, @diferencias = @dif OUTPUT;
        PRINT CONCAT(N'V079: OK. Dias ', @dias, N', pares fecha-equipo ', @pares_r, N', diferencias ', @dif, N'.');
    END
    ELSE PRINT N'V079: no hay dias cerrados con detalle que verificar.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
SET NOEXEC OFF;
GO
