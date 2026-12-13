SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO
-- ============================================================
-- V075__v2_resumen_diario_equipo.sql   (F07, dia 1: resumen diario, tabla de equipo)
-- ESCRITA, SIN APLICAR. Ejecutar solo en VERTEX_V2:
--   sqlcmd -S localhost -E -d VERTEX_V2 -I -i V075__v2_resumen_diario_equipo.sql
-- Requiere V049-V051 (v2.Equipos). No toca dbo.
--
-- PROPOSITO
--   Crear v2.ResumenDiarioEquipo: una fila por (fecha UTC, equipo_num), para siempre (~5 MB/ano). El mes = suma de dias.
--   REEMPLAZA a dbo.ResumenMensualToma (que queda sin tocar y vacia; su baja la decide la cuenta A al cerrar el bloque v2).
--   La llenan sp_vx_resumen_diario_recalcular_v2 (R__) y la migracion V078 (llenado inicial). Sin FK (regla de rendimiento B:
--   los resumenes los valida el procedimiento, no una FK).
--
-- COLUMNAS
--   fecha date, equipo_num smallint            PK clustered, DATA_COMPRESSION = PAGE
--   inversor_num smallint NULL                 inversor del equipo ese dia (MAX si cambio de toma; foto del dia)
--   seg_marcha int, arranques int              sumas de LecturasInversor5min
--   kwh decimal(12,3) NULL                     SUM(energia_wh)/1000
--   kwh_contador_ult int NULL                  ultimo contador de kWh del dia (deci-kWh, MAX: es creciente)
--   horas_oper_ult int NULL                    ultimo contador de horas de operacion del dia
--   fallas, alarmas smallint                   conteo de EventosInversor (tipo FALLA / ALARMA) del dia
--   bus_dc_min smallint NULL                   MIN(bus_dc_min_v) ;  temp_motor_max smallint NULL = MAX(temp_motor_max_dc) (deci-C)
--   min_encendido, min_apagado, min_evento     minutos del dia en cada bloque de EstadoTramos (ENCENDIDO/APAGADO/EVENTO), 0..1440
--   min_mantenimiento                          minutos del dia dentro de IntervencionesMantenimiento (informativo: se puede
--                                              solapar con apagado/evento; tope 1440)
--   min_sin_datos                              minutos sin lectura = minutos del dia (hasta ahora si es hoy) - 5 x instantes con lectura
--   muestras smallint                          filas de 5 min del dia (control contra el detalle)
--   calculado_en datetime2(0)                  momento del ultimo calculo (UTC)
--   Dia = fecha UTC (CAST(instante AS date)). Los minutos por estado NO suman 1440 por definicion (ver arriba).
--
-- IDEMPOTENTE: si la tabla existe con la forma esperada solo informa; si existe distinta, THROW.
-- REVERSA:  DROP TABLE v2.ResumenDiarioEquipo;
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'V075: solo se ejecuta en VERTEX_V2 (base actual: %s).', 16, 1, N'otra');
    SET NOEXEC ON;
END;
GO

BEGIN TRY
    IF OBJECT_ID(N'v2.Equipos', N'U') IS NULL
        THROW 51075, N'V075: falta v2.Equipos (V051).', 1;

    IF OBJECT_ID(N'v2.ResumenDiarioEquipo', N'U') IS NOT NULL
    BEGIN
        IF COL_LENGTH(N'v2.ResumenDiarioEquipo', N'min_sin_datos') IS NULL OR COL_LENGTH(N'v2.ResumenDiarioEquipo', N'temp_motor_max') IS NULL
            THROW 51076, N'V075: v2.ResumenDiarioEquipo existe pero con otra forma; revisar a mano.', 1;
        PRINT N'V075: v2.ResumenDiarioEquipo ya existe; nada que hacer.';
    END
    ELSE
    BEGIN
        BEGIN TRANSACTION;
        CREATE TABLE v2.ResumenDiarioEquipo (
            fecha             date           NOT NULL,
            equipo_num        smallint       NOT NULL,
            inversor_num      smallint       NULL,
            seg_marcha        int            NOT NULL,
            arranques         int            NOT NULL,
            kwh               decimal(12, 3) NULL,
            kwh_contador_ult  int            NULL,
            horas_oper_ult    int            NULL,
            fallas            smallint       NOT NULL,
            alarmas           smallint       NOT NULL,
            bus_dc_min        smallint       NULL,
            temp_motor_max    smallint       NULL,
            min_encendido     smallint       NOT NULL,
            min_apagado       smallint       NOT NULL,
            min_evento        smallint       NOT NULL,
            min_mantenimiento smallint       NOT NULL,
            min_sin_datos     smallint       NOT NULL,
            muestras          smallint       NOT NULL,
            calculado_en      datetime2(0)   NOT NULL CONSTRAINT DF_ResDiaEq_calc DEFAULT SYSUTCDATETIME(),
            CONSTRAINT PK_ResDiaEq PRIMARY KEY CLUSTERED (fecha, equipo_num) WITH (DATA_COMPRESSION = PAGE),
            CONSTRAINT CK_ResDiaEq_valores CHECK (seg_marcha >= 0 AND arranques >= 0 AND fallas >= 0 AND alarmas >= 0 AND muestras >= 0
                AND min_encendido BETWEEN 0 AND 1440 AND min_apagado BETWEEN 0 AND 1440 AND min_evento BETWEEN 0 AND 1440
                AND min_mantenimiento BETWEEN 0 AND 1440 AND min_sin_datos BETWEEN 0 AND 1440)
        );
        COMMIT TRANSACTION;
        PRINT N'V075: v2.ResumenDiarioEquipo creada.';
    END
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
SET NOEXEC OFF;
GO
