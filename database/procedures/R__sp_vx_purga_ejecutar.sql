SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_purga_ejecutar.sql
-- Purga de Mediciones de meses YA COMPILADOS (V016). Solo el backend la llama (tarea diaria).
--   @lote_filas  filas por lote (1000..200000, por defecto 20000); CHECKPOINT entre lotes.
--   @forzar      1 = ignora el umbral y purga los meses compilados (sirve con umbral "nunca").
--   @max_meses   tope de meses por ejecucion (NULL = sin tope).
-- Sin @forzar: umbral NULL ("nunca") o porcentaje < umbral -> 'OMITIDA'. Si no, purga el mes
--   compilado mas antiguo, vuelve a medir y sigue hasta que el porcentaje baje del umbral o no
--   queden meses compilados (se mide al terminar cada mes).
-- Seguridad:
--   * Antes de purgar un mes se cuenta; si hay mas filas que las compiladas (llegaron tarde),
--     se vuelve a compilar el mes. Desde que empieza la purga ya no se recompila
--     (CompilacionesMensuales.purga_iniciada_utc) y solo se borra lo recibido antes de ese instante.
--   * Se conservan las mediciones que referencian MedicionesModificacion o ConflictosAdquisicion
--     (FK a Mediciones): son la huella de una correccion manual o de un conflicto.
--   * El trigger TR_Mediciones_EstadoPendiente marcaria cada CERO como "pendiente desde" el mes
--     borrado: en el mismo lote se restablece su valor anterior (la cache de estados de meses
--     viejos sigue siendo valida).
-- Devuelve 1 fila: resultado ('OK' | 'OMITIDA'), meses_purgados, filas_purgadas,
--   porcentaje_antes, porcentaje_despues (DECIMAL(5,1)), duracion_ms, mensaje.
-- Un error real se registra como ERROR en EjecucionesMantenimiento y se vuelve a lanzar.
-- Audita PURGA_MEDICIONES (origen AUTOMATICO) cuando borra algo.
-- Re-ejecutable. Requiere V016.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_purga_ejecutar
    @lote_filas INT = 20000,
    @forzar     BIT = 0,
    @max_meses  INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @lote_filas IS NULL OR @lote_filas < 1000 OR @lote_filas > 200000
        THROW 50400, N'El lote debe ser de 1000 a 200000 filas.', 1;
    SET @forzar = ISNULL(@forzar, 0);

    DECLARE @inicio DATETIME2(3) = SYSUTCDATETIME();
    DECLARE @pct_antes DECIMAL(5, 1), @pct DECIMAL(5, 1), @umbral INT;
    EXEC dbo.sp_vx_espacio_obtener @porcentaje_out = @pct_antes OUTPUT, @umbral_out = @umbral OUTPUT, @silencioso = 1;
    SET @pct = @pct_antes;

    DECLARE @res VARCHAR(10) = 'OK', @msg NVARCHAR(400) = NULL;
    DECLARE @meses INT = 0;
    DECLARE @filas BIGINT = 0, @conservadas BIGINT = 0;

    IF @forzar = 0 AND @umbral IS NULL
    BEGIN
        SET @res = 'OMITIDA';
        SET @msg = N'El umbral esta en "nunca": no se purga.';
    END
    ELSE IF @forzar = 0 AND @pct < @umbral
    BEGIN
        SET @res = 'OMITIDA';
        SET @msg = CONCAT(N'El espacio (', @pct, N' %) esta por debajo del umbral (', @umbral, N' %).');
    END
    ELSE
    BEGIN
        BEGIN TRY
            DECLARE @mes DATE, @sig DATE, @detalle BIGINT, @ahora BIGINT, @ini_purga DATETIME2(3);
            DECLARE @dia DATE, @dia_sig DATE, @equipo UNIQUEIDENTIFIER, @pend DATETIME2(3), @n INT, @mes_filas BIGINT;

            WHILE (@max_meses IS NULL OR @meses < @max_meses)
            BEGIN
                SET @mes = NULL;
                SELECT TOP (1) @mes = mes, @detalle = filas_detalle, @ini_purga = purga_iniciada_utc
                FROM dbo.CompilacionesMensuales
                WHERE estado = 'COMPILADO' AND filas_resumen > 0
                ORDER BY mes;
                IF @mes IS NULL BREAK;
                SET @sig = DATEADD(MONTH, 1, @mes);

                IF @ini_purga IS NULL
                BEGIN
                    -- Llegaron mediciones tarde? Se vuelve a compilar antes de borrar
                    SELECT @ahora = COUNT_BIG(*)
                    FROM dbo.Mediciones m WITH (INDEX (IX_Mediciones_Equipo_Tiempo))
                    WHERE m.event_time >= @mes AND m.event_time < @sig AND m.equipo_id IS NOT NULL;
                    IF @ahora <> @detalle
                        EXEC dbo.sp_vx_compilacion_mensual @mes = @mes, @silencioso = 1;
                    SET @ini_purga = SYSUTCDATETIME();
                    UPDATE dbo.CompilacionesMensuales SET purga_iniciada_utc = @ini_purga WHERE mes = @mes;
                END

                SET @mes_filas = 0;
                DECLARE ce CURSOR LOCAL FAST_FORWARD FOR
                    SELECT DISTINCT equipo_id FROM dbo.ResumenMedicionHora WHERE hora >= @mes AND hora < @sig;
                OPEN ce;
                FETCH NEXT FROM ce INTO @equipo;
                WHILE @@FETCH_STATUS = 0
                BEGIN
                    -- Por dia: asi cada DELETE solo recorre el rango del dia y no los registros
                    -- "fantasma" de lo ya borrado (con todo el mes cada lote se hacia mas lento)
                    SET @dia = @mes;
                    WHILE @dia < @sig
                    BEGIN
                        SET @dia_sig = DATEADD(DAY, 1, @dia);
                        WHILE 1 = 1
                        BEGIN
                            BEGIN TRANSACTION;
                            SET @pend = NULL;
                            SELECT @pend = pendiente_desde FROM dbo.EstadoCalculo WITH (UPDLOCK) WHERE equipo_id = @equipo;

                            DELETE TOP (@lote_filas) m
                            FROM dbo.Mediciones m WITH (INDEX (IX_Mediciones_Equipo_Tiempo))
                            WHERE m.equipo_id = @equipo
                              AND m.event_time >= @dia AND m.event_time < @dia_sig
                              AND m.received_time <= @ini_purga
                              AND NOT EXISTS (SELECT 1 FROM dbo.MedicionesModificacion x WHERE x.medicion_id = m.medicion_id)
                              AND NOT EXISTS (SELECT 1 FROM dbo.ConflictosAdquisicion x WHERE x.medicion_id = m.medicion_id);
                            SET @n = @@ROWCOUNT;

                            -- El trigger de estados marcaria el CERO pendiente desde el mes borrado: se restablece
                            UPDATE dbo.EstadoCalculo SET pendiente_desde = @pend
                            WHERE equipo_id = @equipo AND pendiente_desde < @sig
                              AND (pendiente_desde <> @pend OR @pend IS NULL);
                            COMMIT TRANSACTION;

                            SET @mes_filas += @n;
                            IF @n < @lote_filas BREAK;
                            BEGIN TRY CHECKPOINT; END TRY BEGIN CATCH END CATCH
                        END
                        SET @dia = @dia_sig;
                    END
                    FETCH NEXT FROM ce INTO @equipo;
                END
                CLOSE ce;
                DEALLOCATE ce;

                -- Lo que sigue en el mes (referenciado por FK o llegado despues de la purga) se cuenta aparte
                SELECT @ahora = COUNT_BIG(*)
                FROM dbo.Mediciones m WITH (INDEX (IX_Mediciones_Equipo_Tiempo))
                WHERE m.event_time >= @mes AND m.event_time < @sig;
                SET @conservadas += @ahora;

                UPDATE dbo.CompilacionesMensuales
                SET estado = 'PURGADO', purgado_utc = SYSUTCDATETIME(), filas_purgadas = @mes_filas
                WHERE mes = @mes;
                SET @meses += 1;
                SET @filas += @mes_filas;

                BEGIN TRY CHECKPOINT; END TRY BEGIN CATCH END CATCH
                EXEC dbo.sp_vx_espacio_obtener @porcentaje_out = @pct OUTPUT, @umbral_out = @umbral OUTPUT, @silencioso = 1;
                IF @forzar = 0 AND @pct < @umbral BREAK;
            END

            IF @meses = 0
            BEGIN
                SET @res = 'OMITIDA';
                SET @msg = N'No hay meses compilados pendientes de purgar.';
            END
            ELSE
            BEGIN
                SET @msg = CONCAT(N'Purgados ', @meses, N' mes(es), ', @filas, N' filas; espacio ', @pct_antes, N' % -> ', @pct, N' %.');
                IF @conservadas > 0
                    SET @msg = LEFT(CONCAT(@msg, N' Se conservan ', @conservadas, N' filas (correcciones o conflictos).'), 400);

                DECLARE @ctx VARCHAR(20) = CASE DB_NAME() WHEN 'VERTEX_DEMO' THEN 'DEMO' ELSE 'REAL' END;
                DECLARE @va NVARCHAR(MAX) = (SELECT @pct_antes AS porcentaje FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
                DECLARE @vn NVARCHAR(MAX) = (SELECT @pct AS porcentaje, @meses AS meses, @filas AS filas FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
                INSERT INTO dbo.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, valor_anterior, valor_nuevo, detalle, motivo)
                VALUES (NULL, NULL, 'PURGA_MEDICIONES', 'Mediciones', N'purga', 'EXITO', @ctx, @va, @vn, @msg, @msg);
            END
        END TRY
        BEGIN CATCH
            IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
            IF CURSOR_STATUS('local', 'ce') >= 0 CLOSE ce;
            IF CURSOR_STATUS('local', 'ce') >= -1 DEALLOCATE ce;
            DECLARE @err NVARCHAR(400) = LEFT(ERROR_MESSAGE(), 400);
            INSERT INTO dbo.EjecucionesMantenimiento (tipo, inicio_utc, fin_utc, filas, resultado, mensaje)
            VALUES ('PURGAR', @inicio, SYSUTCDATETIME(), @filas, 'ERROR', @err);
            THROW;
        END CATCH
    END

    DECLARE @fin DATETIME2(3) = SYSUTCDATETIME();
    INSERT INTO dbo.EjecucionesMantenimiento (tipo, inicio_utc, fin_utc, filas, resultado, mensaje)
    VALUES ('PURGAR', @inicio, @fin, @filas, @res, @msg);

    SELECT @res AS resultado, @meses AS meses_purgados, @filas AS filas_purgadas,
           @pct_antes AS porcentaje_antes, @pct AS porcentaje_despues,
           DATEDIFF(MILLISECOND, @inicio, @fin) AS duracion_ms, @msg AS mensaje;
END
GO
