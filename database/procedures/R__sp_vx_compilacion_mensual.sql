SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_compilacion_mensual.sql
-- Resume Mediciones de un mes por CERO, variable y hora (minimo, promedio, maximo,
-- muestras) en ResumenMedicionHora (V016). Idempotente: borra y vuelve a insertar el mes
-- en una transaccion. Registra en CompilacionesMensuales y EjecucionesMantenimiento.
--   @mes: cualquier fecha del mes (se usa el dia 1). El mes en curso y los futuros
--         no se compilan (50400).
--   Un mes sin mediciones, o ya PURGADO / con la purga empezada, queda OMITIDA
--   (no se toca el resumen: las mediciones originales ya no estan completas).
--   @silencioso = 1: sin conjunto de resultados (uso interno de la purga).
-- Devuelve 1 fila: mes, resultado ('OK' | 'OMITIDA'), filas_detalle, filas_resumen,
--   duracion_ms, mensaje. Un error real se registra como ERROR y se vuelve a lanzar.
-- Re-ejecutable. Requiere V016.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_compilacion_mensual
    @mes        DATE,
    @silencioso BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @mes IS NULL
        THROW 50400, N'Indica el mes a compilar.', 1;
    SET @mes = DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1);
    DECLARE @sig DATE = DATEADD(MONTH, 1, @mes);
    DECLARE @hoy_mes DATE = DATEFROMPARTS(YEAR(SYSUTCDATETIME()), MONTH(SYSUTCDATETIME()), 1);
    IF @mes >= @hoy_mes
        THROW 50400, N'El mes en curso (o uno futuro) no se puede compilar todavia.', 1;

    DECLARE @inicio DATETIME2(3) = SYSUTCDATETIME();
    DECLARE @res VARCHAR(10) = 'OK', @msg NVARCHAR(400) = NULL;
    DECLARE @detalle BIGINT = 0, @resumen INT = 0;

    BEGIN TRY
        IF EXISTS (SELECT 1 FROM dbo.CompilacionesMensuales
                   WHERE mes = @mes AND (estado = 'PURGADO' OR purga_iniciada_utc IS NOT NULL))
        BEGIN
            SET @res = 'OMITIDA';
            SET @msg = N'El mes ya se purgo (o la purga empezo): no se vuelve a compilar.';
        END
        ELSE
        BEGIN
            SELECT @detalle = COUNT_BIG(*)
            FROM dbo.Mediciones m WITH (INDEX (IX_Mediciones_Equipo_Tiempo))
            WHERE m.event_time >= @mes AND m.event_time < @sig AND m.equipo_id IS NOT NULL;

            IF @detalle = 0
            BEGIN
                SET @res = 'OMITIDA';
                SET @msg = N'El mes no tiene mediciones.';
            END
            ELSE
            BEGIN
                BEGIN TRANSACTION;

                DELETE FROM dbo.ResumenMedicionHora WHERE hora >= @mes AND hora < @sig;

                INSERT INTO dbo.ResumenMedicionHora (equipo_id, variable_id, hora, minimo, promedio, maximo, muestras)
                SELECT m.equipo_id, m.variable_id,
                       DATEADD(HOUR, DATEDIFF(HOUR, CAST('2000-01-01' AS DATETIME2(0)), m.event_time), CAST('2000-01-01' AS DATETIME2(0))),
                       MIN(m.valor), CAST(AVG(m.valor) AS DECIMAL(18, 6)), MAX(m.valor), COUNT(*)
                FROM dbo.Mediciones m WITH (INDEX (IX_Mediciones_Equipo_Tiempo))
                WHERE m.event_time >= @mes AND m.event_time < @sig AND m.equipo_id IS NOT NULL
                GROUP BY m.equipo_id, m.variable_id,
                         DATEADD(HOUR, DATEDIFF(HOUR, CAST('2000-01-01' AS DATETIME2(0)), m.event_time), CAST('2000-01-01' AS DATETIME2(0)))
                OPTION (MAXDOP 1);
                SET @resumen = @@ROWCOUNT;

                IF EXISTS (SELECT 1 FROM dbo.CompilacionesMensuales WHERE mes = @mes)
                    UPDATE dbo.CompilacionesMensuales
                    SET estado = 'COMPILADO', filas_detalle = @detalle, filas_resumen = @resumen,
                        compilado_utc = SYSUTCDATETIME()
                    WHERE mes = @mes;
                ELSE
                    INSERT INTO dbo.CompilacionesMensuales (mes, estado, filas_detalle, filas_resumen)
                    VALUES (@mes, 'COMPILADO', @detalle, @resumen);

                COMMIT TRANSACTION;
                SET @msg = CONCAT(N'Compilado: ', @detalle, N' mediciones en ', @resumen, N' filas por hora.');
            END
        END
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        DECLARE @err NVARCHAR(400) = LEFT(ERROR_MESSAGE(), 400);
        INSERT INTO dbo.EjecucionesMantenimiento (tipo, inicio_utc, fin_utc, filas, resultado, mensaje)
        VALUES ('COMPILAR', @inicio, SYSUTCDATETIME(), 0, 'ERROR', LEFT(CONCAT(CONVERT(CHAR(7), @mes, 126), N': ', @err), 400));
        THROW;
    END CATCH

    DECLARE @fin DATETIME2(3) = SYSUTCDATETIME();
    DECLARE @msg2 NVARCHAR(400) = LEFT(CONCAT(CONVERT(CHAR(7), @mes, 126), N': ', @msg), 400);
    INSERT INTO dbo.EjecucionesMantenimiento (tipo, inicio_utc, fin_utc, filas, resultado, mensaje)
    VALUES ('COMPILAR', @inicio, @fin, @resumen, @res, @msg2);

    IF @silencioso = 0
        SELECT @mes AS mes, @res AS resultado, @detalle AS filas_detalle, @resumen AS filas_resumen,
               DATEDIFF(MILLISECOND, @inicio, @fin) AS duracion_ms, @msg AS mensaje;
END
GO
