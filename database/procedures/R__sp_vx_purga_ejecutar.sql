SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_purga_ejecutar.sql  (F07 / S2 etapa 3, V016 + V027)
-- Purga el detalle de 5 min de meses ARCHIVADOS (con archivo comprimido, copias verificadas y filas que coinciden).
-- Solo el backend la llama (tarea diaria y cierre del mes).
--   @lote_filas  filas por lote (1000..200000, por defecto 20000); CHECKPOINT entre lotes.
--   @forzar      1 = ignora el umbral y purga los meses ARCHIVADOS (el cierre de un mes la llama asi).
--   @max_meses   tope de meses por ejecucion (NULL = sin tope).
--   @mes         [S2] NULL = el mas antiguo ARCHIVADO primero; una fecha = solo ese mes (OMITIDA si no esta ARCHIVADO).
-- Sin @forzar: umbral NULL ("nunca") o porcentaje < umbral -> 'OMITIDA'. Si no, purga meses ARCHIVADOS del mas antiguo al mas
--   nuevo hasta que el porcentaje baje de la meta (retencion_meta_pct; si no hay, del umbral).
-- Seguridad (todo se verifica ANTES de borrar un mes; si algo falla el mes se salta y se cuenta en meses_omitidos):
--   * estado ARCHIVADO; al menos un archivo DATOS_5MIN; Σ filas de los archivos = filas de detalle que hay en la base
--     (fn_vx_detalle_filas_mes); cada archivo con copia huella_ok = 1 en todos los CIERRE_DESTINOS_REQUERIDOS.
--   * Se conservan las mediciones que referencian MedicionesModificacion o ConflictosAdquisicion (FK a Mediciones).
--   * Los triggers de estados (lecturas y mediciones) marcarian cada CERO como "pendiente desde" el mes borrado: en el mismo
--     lote se restablece su valor anterior (la cache de estados de meses viejos sigue siendo valida).
-- Borra en lotes: Mediciones (con equipo), LecturasInversor5min, LecturasInversorExtra, LecturasNodo5min, EstadoRegistros y,
-- SIEMPRE y sin parametro, ResumenMedicionHora del mes (paso intermedio de la grafica; no cuenta en filas_purgadas).
-- No toca GraficasMensuales, ResumenMensual*, eventos, sesiones, paros ni GraficasGuardadas.
-- Devuelve 1 fila: resultado ('OK' | 'OMITIDA'), meses_purgados, filas_purgadas, porcentaje_antes, porcentaje_despues,
--   duracion_ms, mensaje; [S2] al final meses_omitidos.
-- Un error real se registra como ERROR en EjecucionesMantenimiento y se vuelve a lanzar.
-- Audita PURGA_MEDICIONES (origen AUTOMATICO) cuando borra algo.
-- Re-ejecutable. Requiere V016 y V027.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_purga_ejecutar
    @lote_filas INT  = 20000,
    @forzar     BIT  = 0,
    @max_meses  INT  = NULL,
    @mes        DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @lote_filas IS NULL OR @lote_filas < 1000 OR @lote_filas > 200000
        THROW 50400, N'El lote debe ser de 1000 a 200000 filas.', 1;
    SET @forzar = ISNULL(@forzar, 0);
    IF @mes IS NOT NULL SET @mes = DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1);

    DECLARE @inicio DATETIME2(3) = SYSUTCDATETIME();
    DECLARE @pct_antes DECIMAL(5, 1), @pct DECIMAL(5, 1), @umbral INT;
    EXEC dbo.sp_vx_espacio_obtener @porcentaje_out = @pct_antes OUTPUT, @umbral_out = @umbral OUTPUT, @silencioso = 1;
    SET @pct = @pct_antes;
    DECLARE @meta INT = TRY_CAST(NULLIF(dbo.fn_vx_parametro('retencion_meta_pct', 'GLOBAL', NULL, NULL), N'') AS INT);
    IF @meta IS NULL OR @meta >= ISNULL(@umbral, 100) SET @meta = @umbral;

    DECLARE @res VARCHAR(10) = 'OK', @msg NVARCHAR(400) = NULL;
    DECLARE @meses INT = 0, @omitidos INT = 0;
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
            DECLARE @m DATE, @sig DATE, @ultimo DATE = '0001-01-01', @dia DATE, @dia_sig DATE, @eq UNIQUEIDENTIFIER;
            DECLARE @n INT, @mes_filas BIGINT, @ini_purga DATETIME2(3), @motivo NVARCHAR(300);
            DECLARE @arch INT, @filas_arch BIGINT, @filas_base BIGINT, @cons_mes BIGINT;
            CREATE TABLE #ec (equipo_id UNIQUEIDENTIFIER NOT NULL PRIMARY KEY, pendiente_desde DATETIME2(3) NULL, version INT NULL);
            CREATE TABLE #eqs (equipo_id UNIQUEIDENTIFIER NOT NULL PRIMARY KEY, hecho BIT NOT NULL DEFAULT 0);

            WHILE (@max_meses IS NULL OR @meses < @max_meses)
            BEGIN
                SET @m = NULL;
                SELECT TOP (1) @m = mes FROM dbo.CompilacionesMensuales
                WHERE estado = 'ARCHIVADO' AND mes > @ultimo AND (@mes IS NULL OR mes = @mes)
                ORDER BY mes;
                IF @m IS NULL BREAK;
                SET @ultimo = @m;
                SET @sig = DATEADD(MONTH, 1, @m);

                -- Verificaciones antes de borrar
                SELECT @arch = COUNT(*), @filas_arch = ISNULL(SUM(filas), 0) FROM dbo.ArchivosMensuales WHERE mes = @m AND tipo = 'DATOS_5MIN';
                SELECT @filas_base = total FROM dbo.fn_vx_detalle_filas_mes(@m);
                SET @motivo = NULL;
                IF @arch = 0 SET @motivo = N'no tiene archivos DATOS_5MIN';
                ELSE IF @filas_arch <> @filas_base SET @motivo = CONCAT(N'las filas del archivo (', @filas_arch, N') no coinciden con la base (', @filas_base, N')');
                ELSE IF EXISTS (SELECT 1 FROM dbo.ArchivosMensuales a
                                CROSS JOIN (SELECT DISTINCT LTRIM(RTRIM(value)) AS destino FROM STRING_SPLIT(ISNULL(dbo.fn_vx_parametro('CIERRE_DESTINOS_REQUERIDOS', 'GLOBAL', NULL, NULL), N''), ',')
                                            WHERE LTRIM(RTRIM(value)) <> '') d
                                WHERE a.mes = @m AND a.tipo = 'DATOS_5MIN'
                                  AND NOT EXISTS (SELECT 1 FROM dbo.CopiasArchivoMensual k WHERE k.archivo_id = a.archivo_id AND k.destino = d.destino AND k.huella_ok = 1))
                    SET @motivo = N'faltan copias con la huella verificada';
                IF @motivo IS NOT NULL
                BEGIN
                    SET @omitidos += 1;
                    SET @msg = LEFT(CONCAT(ISNULL(@msg + N' ', N''), CONVERT(CHAR(7), @m, 126), N' no se purga: ', @motivo, N'.'), 400);
                    CONTINUE;
                END

                SET @ini_purga = SYSUTCDATETIME();
                UPDATE dbo.CompilacionesMensuales SET purga_iniciada_utc = @ini_purga WHERE mes = @m;
                SET @mes_filas = 0;

                -- 1) Mediciones (con equipo): por CERO y dia; se conservan las que tienen FK
                DELETE FROM #eqs;
                INSERT INTO #eqs (equipo_id)
                SELECT e.equipo_id FROM dbo.Equipos e
                WHERE EXISTS (SELECT 1 FROM dbo.Mediciones x WITH (INDEX (IX_Mediciones_Equipo_Tiempo)) WHERE x.equipo_id = e.equipo_id AND x.event_time >= @m AND x.event_time < @sig);
                WHILE EXISTS (SELECT 1 FROM #eqs WHERE hecho = 0)
                BEGIN
                    SELECT TOP (1) @eq = equipo_id FROM #eqs WHERE hecho = 0;
                    SET @dia = @m;
                    WHILE @dia < @sig
                    BEGIN
                        SET @dia_sig = DATEADD(DAY, 1, @dia);
                        WHILE 1 = 1
                        BEGIN
                            BEGIN TRANSACTION;
                            DELETE FROM #ec;
                            INSERT INTO #ec SELECT equipo_id, pendiente_desde, version FROM dbo.EstadoCalculo WITH (UPDLOCK);
                            DELETE TOP (@lote_filas) x
                            FROM dbo.Mediciones x WITH (INDEX (IX_Mediciones_Equipo_Tiempo))
                            WHERE x.equipo_id = @eq AND x.event_time >= @dia AND x.event_time < @dia_sig
                              AND NOT EXISTS (SELECT 1 FROM dbo.MedicionesModificacion y WHERE y.medicion_id = x.medicion_id)
                              AND NOT EXISTS (SELECT 1 FROM dbo.ConflictosAdquisicion y WHERE y.medicion_id = x.medicion_id);
                            SET @n = @@ROWCOUNT;
                            UPDATE c SET pendiente_desde = s.pendiente_desde, version = s.version
                            FROM dbo.EstadoCalculo c JOIN #ec s ON s.equipo_id = c.equipo_id
                            WHERE ISNULL(c.pendiente_desde, '1900-01-01') <> ISNULL(s.pendiente_desde, '1900-01-01') OR ISNULL(c.version, 0) <> ISNULL(s.version, 0);
                            COMMIT TRANSACTION;
                            SET @mes_filas += @n;
                            IF @n < @lote_filas BREAK;
                            BEGIN TRY CHECKPOINT; END TRY BEGIN CATCH END CATCH
                        END
                        SET @dia = @dia_sig;
                    END
                    UPDATE #eqs SET hecho = 1 WHERE equipo_id = @eq;
                END

                -- 2) Tabla ancha por dia (el trigger de estados se restablece igual que en Mediciones)
                SET @dia = @m;
                WHILE @dia < @sig
                BEGIN
                    SET @dia_sig = DATEADD(DAY, 1, @dia);
                    WHILE 1 = 1
                    BEGIN
                        BEGIN TRANSACTION;
                        DELETE FROM #ec;
                        INSERT INTO #ec SELECT equipo_id, pendiente_desde, version FROM dbo.EstadoCalculo WITH (UPDLOCK);
                        DELETE TOP (@lote_filas) FROM dbo.LecturasInversor5min WHERE instante >= @dia AND instante < @dia_sig;
                        SET @n = @@ROWCOUNT;
                        UPDATE c SET pendiente_desde = s.pendiente_desde, version = s.version
                        FROM dbo.EstadoCalculo c JOIN #ec s ON s.equipo_id = c.equipo_id
                        WHERE ISNULL(c.pendiente_desde, '1900-01-01') <> ISNULL(s.pendiente_desde, '1900-01-01') OR ISNULL(c.version, 0) <> ISNULL(s.version, 0);
                        COMMIT TRANSACTION;
                        SET @mes_filas += @n;
                        IF @n < @lote_filas BREAK;
                        BEGIN TRY CHECKPOINT; END TRY BEGIN CATCH END CATCH
                    END
                    -- 3) Extra y nodo, el mismo dia
                    WHILE 1 = 1
                    BEGIN
                        DELETE TOP (@lote_filas) FROM dbo.LecturasInversorExtra WHERE instante >= @dia AND instante < @dia_sig;
                        SET @n = @@ROWCOUNT; SET @mes_filas += @n;
                        IF @n < @lote_filas BREAK;
                    END
                    WHILE 1 = 1
                    BEGIN
                        DELETE TOP (@lote_filas) FROM dbo.LecturasNodo5min WHERE instante >= @dia AND instante < @dia_sig;
                        SET @n = @@ROWCOUNT; SET @mes_filas += @n;
                        IF @n < @lote_filas BREAK;
                    END
                    SET @dia = @dia_sig;
                END

                -- 4) EstadoRegistros por CERO
                DELETE FROM #eqs;
                INSERT INTO #eqs (equipo_id)
                SELECT e.equipo_id FROM dbo.Equipos e
                WHERE EXISTS (SELECT 1 FROM dbo.EstadoRegistros x WHERE x.equipo_id = e.equipo_id AND x.event_time >= @m AND x.event_time < @sig);
                WHILE EXISTS (SELECT 1 FROM #eqs WHERE hecho = 0)
                BEGIN
                    SELECT TOP (1) @eq = equipo_id FROM #eqs WHERE hecho = 0;
                    WHILE 1 = 1
                    BEGIN
                        DELETE TOP (@lote_filas) FROM dbo.EstadoRegistros WHERE equipo_id = @eq AND event_time >= @m AND event_time < @sig;
                        SET @n = @@ROWCOUNT; SET @mes_filas += @n;
                        IF @n < @lote_filas BREAK;
                    END
                    UPDATE #eqs SET hecho = 1 WHERE equipo_id = @eq;
                END

                -- 5) ResumenMedicionHora: SIEMPRE (paso intermedio de la grafica), sin parametro
                WHILE 1 = 1
                BEGIN
                    DELETE TOP (@lote_filas) FROM dbo.ResumenMedicionHora WHERE hora >= @m AND hora < @sig;
                    IF @@ROWCOUNT < @lote_filas BREAK;
                END

                -- Lo que sigue (Mediciones con FK) se cuenta aparte
                SELECT @cons_mes = total FROM dbo.fn_vx_detalle_filas_mes(@m);
                SET @conservadas += @cons_mes;

                UPDATE dbo.CompilacionesMensuales
                SET estado = 'PURGADO', purgado_utc = SYSUTCDATETIME(), filas_purgadas = @mes_filas
                WHERE mes = @m;
                SET @meses += 1;
                SET @filas += @mes_filas;

                BEGIN TRY CHECKPOINT; END TRY BEGIN CATCH END CATCH
                EXEC dbo.sp_vx_espacio_obtener @porcentaje_out = @pct OUTPUT, @umbral_out = @umbral OUTPUT, @silencioso = 1;
                IF @forzar = 0 AND @pct < ISNULL(@meta, @umbral) BREAK;
            END

            IF @meses = 0
            BEGIN
                SET @res = 'OMITIDA';
                SET @msg = ISNULL(@msg, N'No hay meses ARCHIVADOS pendientes de purgar.');
            END
            ELSE
            BEGIN
                SET @msg = CONCAT(N'Purgados ', @meses, N' mes(es), ', @filas, N' filas; espacio ', @pct_antes, N' % -> ', @pct, N' %.');
                IF @conservadas > 0
                    SET @msg = LEFT(CONCAT(@msg, N' Se conservan ', @conservadas, N' filas (correcciones o conflictos).'), 400);
                IF @omitidos > 0
                    SET @msg = LEFT(CONCAT(@msg, N' Meses omitidos: ', @omitidos, N'.'), 400);

                DECLARE @ctx VARCHAR(20) = CASE WHEN DB_NAME() LIKE '%[_]DEMO' THEN 'DEMO' ELSE 'REAL' END;
                DECLARE @va NVARCHAR(MAX) = (SELECT @pct_antes AS porcentaje FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
                DECLARE @vn NVARCHAR(MAX) = (SELECT @pct AS porcentaje, @meses AS meses, @filas AS filas FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
                INSERT INTO dbo.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, valor_anterior, valor_nuevo, detalle, motivo)
                VALUES (NULL, NULL, 'PURGA_MEDICIONES', 'Mediciones', N'purga', 'EXITO', @ctx, @va, @vn, @msg, @msg);
            END
        END TRY
        BEGIN CATCH
            IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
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
           DATEDIFF(MILLISECOND, @inicio, @fin) AS duracion_ms, @msg AS mensaje, @omitidos AS meses_omitidos;
END
GO
