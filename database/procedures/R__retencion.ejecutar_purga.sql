SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__retencion.ejecutar_purga.sql  (F07, esquema v2; requiere V052, V059)
-- Version _v2 de sp_vx_purga_ejecutar: purga el detalle de 5 min de meses ARCHIVADOS (con archivo, copias verificadas y filas que coinciden). Solo la llama el backend.
-- Mismos parametros (@lote_filas 1000..200000, @forzar, @max_meses, @mes) y misma regla de umbral/meta (retencion_umbral_pct y retencion_meta_pct de sistema.Parametros). Mismo resultado:
--   resultado ('OK'|'OMITIDA'), meses_purgados, filas_purgadas, porcentaje_antes, porcentaje_despues, duracion_ms, mensaje, meses_omitidos.
-- CAMBIOS: borra red.LecturasInversor5Min, red.LecturasNodo5Min y planta.BloquesEstado (clase 'R', por inicio): las 3 de retencion.detalle_filas_mes. YA NO EXISTEN Mediciones, LecturasInversorExtra,
--   EstadoRegistros ni ResumenMedicionHora, ni FKs (MedicionesModificacion/ConflictosAdquisicion): no se conserva ninguna fila. El mes es la fila COMPILACION de retencion.ArchivosMensuales; las copias
--   son columnas de cada archivo DATOS_5MIN. v2.ResumenDiario* NO se toca (queda para siempre). El historial va a sistema.TareasProgramadas (tipo PURGAR). Si un trigger de estados marca equipos
--   como "pendientes desde" el mes borrado, en el mismo lote se restablece calculo_pendiente_desde / calculo_version de planta.Equipos (como hacia con EstadoCalculo).
-- Audita PURGA_MEDICIONES (accion conservada, entidad 'Lecturas'). @planta_num NULL = unica planta. Re-ejecutable.
-- ============================================================
CREATE OR ALTER PROCEDURE retencion.ejecutar_purga
    @lote_filas INT  = 20000,
    @forzar     BIT  = 0,
    @max_meses  INT  = NULL,
    @mes        DATE = NULL,
    @planta_num TINYINT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @lote_filas IS NULL OR @lote_filas < 1000 OR @lote_filas > 200000 THROW 50400, N'El lote debe ser de 1000 a 200000 filas.', 1;
    SET @forzar = ISNULL(@forzar, 0);
    IF @mes IS NOT NULL SET @mes = DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1);
    IF @planta_num IS NULL SELECT @planta_num = MIN(planta_num) FROM planta.Plantas;
    DECLARE @inicio DATETIME2(3) = SYSUTCDATETIME();
    DECLARE @pct_antes DECIMAL(5, 1), @pct DECIMAL(5, 1), @umbral INT;
    EXEC retencion.obtener_espacio_disco @porcentaje_out = @pct_antes OUTPUT, @umbral_out = @umbral OUTPUT, @silencioso = 1;
    SET @pct = @pct_antes;
    DECLARE @meta INT = TRY_CAST(NULLIF(sistema.valor_parametro('retencion_meta_pct', 'GLOBAL', NULL, NULL), N'') AS INT);
    IF @meta IS NULL OR @meta >= ISNULL(@umbral, 100) SET @meta = @umbral;
    DECLARE @res VARCHAR(10) = 'OK', @msg NVARCHAR(400) = NULL, @meses INT = 0, @omitidos INT = 0, @filas BIGINT = 0;
    DECLARE @req TABLE (destino VARCHAR(8) PRIMARY KEY);
    INSERT INTO @req SELECT DISTINCT LTRIM(RTRIM(value)) FROM STRING_SPLIT(ISNULL(sistema.valor_parametro('CIERRE_DESTINOS_REQUERIDOS', 'GLOBAL', NULL, NULL), N''), ',') WHERE LTRIM(RTRIM(value)) <> '';
    IF @forzar = 0 AND @umbral IS NULL
    BEGIN
        SET @res = 'OMITIDA'; SET @msg = N'El umbral esta en "nunca": no se purga.';
    END
    ELSE IF @forzar = 0 AND @pct < @umbral
    BEGIN
        SET @res = 'OMITIDA'; SET @msg = CONCAT(N'El espacio (', @pct, N' %) esta por debajo del umbral (', @umbral, N' %).');
    END
    ELSE
    BEGIN
        BEGIN TRY
            DECLARE @m DATE, @sig DATE, @ultimo DATE = '0001-01-01', @dia DATE, @dia_sig DATE, @n INT, @mes_filas BIGINT, @motivo NVARCHAR(300);
            DECLARE @arch INT, @filas_arch BIGINT, @filas_base BIGINT;
            DECLARE @ec TABLE (equipo_num SMALLINT PRIMARY KEY, pendiente_desde DATETIME2(3) NULL, version INT NULL);
            WHILE (@max_meses IS NULL OR @meses < @max_meses)
            BEGIN
                SET @m = NULL;
                SELECT TOP (1) @m = mes FROM retencion.ArchivosMensuales WHERE planta_num = @planta_num AND tipo = 'COMPILACION' AND estado = 'ARCHIVADO' AND mes > @ultimo AND (@mes IS NULL OR mes = @mes) ORDER BY mes;
                IF @m IS NULL BREAK;
                SET @ultimo = @m; SET @sig = DATEADD(MONTH, 1, @m);
                SELECT @arch = COUNT(*), @filas_arch = ISNULL(SUM(filas), 0) FROM retencion.ArchivosMensuales WHERE planta_num = @planta_num AND mes = @m AND tipo = 'DATOS_5MIN';
                SELECT @filas_base = total FROM retencion.detalle_filas_mes(@m);
                SET @motivo = NULL;
                IF @arch = 0 SET @motivo = N'no tiene archivos DATOS_5MIN';
                ELSE IF @filas_arch <> @filas_base SET @motivo = CONCAT(N'las filas del archivo (', @filas_arch, N') no coinciden con la base (', @filas_base, N')');
                ELSE IF EXISTS (SELECT 1 FROM retencion.ArchivosMensuales a CROSS JOIN @req d
                                WHERE a.planta_num = @planta_num AND a.mes = @m AND a.tipo = 'DATOS_5MIN'
                                  AND NOT EXISTS (SELECT 1 FROM retencion.ArchivosMensuales x
                                                  CROSS APPLY (VALUES ('USB', x.copia_usb_huella_ok), ('CORREO_1', x.copia_correo1_huella_ok), ('CORREO_2', x.copia_correo2_huella_ok), ('DRIVE', x.copia_drive_huella_ok)) k (dest, ok)
                                                  WHERE x.archivo_id = a.archivo_id AND k.dest = d.destino AND k.ok = 1))
                    SET @motivo = N'faltan copias con la huella verificada';
                IF @motivo IS NOT NULL
                BEGIN
                    SET @omitidos += 1;
                    SET @msg = LEFT(CONCAT(ISNULL(@msg + N' ', N''), CONVERT(CHAR(7), @m, 126), N' no se purga: ', @motivo, N'.'), 400);
                    CONTINUE;
                END
                UPDATE retencion.ArchivosMensuales SET purga_iniciada_utc = SYSUTCDATETIME() WHERE planta_num = @planta_num AND mes = @m AND tipo = 'COMPILACION';
                SET @mes_filas = 0; SET @dia = @m;
                WHILE @dia < @sig
                BEGIN
                    SET @dia_sig = DATEADD(DAY, 1, @dia);
                    -- Tabla ancha, por dia y en lotes; los equipos conservan su "pendiente desde" (trigger de estados)
                    WHILE 1 = 1
                    BEGIN
                        BEGIN TRANSACTION;
                        DELETE FROM @ec;
                        INSERT INTO @ec SELECT equipo_num, calculo_pendiente_desde, calculo_version FROM planta.Equipos WITH (UPDLOCK);
                        DELETE TOP (@lote_filas) FROM red.LecturasInversor5Min WHERE instante >= @dia AND instante < @dia_sig;
                        SET @n = @@ROWCOUNT;
                        UPDATE e SET calculo_pendiente_desde = s.pendiente_desde, calculo_version = s.version
                        FROM planta.Equipos e JOIN @ec s ON s.equipo_num = e.equipo_num
                        WHERE ISNULL(e.calculo_pendiente_desde, '1900-01-01') <> ISNULL(s.pendiente_desde, '1900-01-01') OR ISNULL(e.calculo_version, 0) <> ISNULL(s.version, 0);
                        COMMIT TRANSACTION;
                        SET @mes_filas += @n;
                        IF @n < @lote_filas BREAK;
                        BEGIN TRY CHECKPOINT; END TRY BEGIN CATCH END CATCH
                    END
                    WHILE 1 = 1
                    BEGIN
                        DELETE TOP (@lote_filas) FROM red.LecturasNodo5Min WHERE instante >= @dia AND instante < @dia_sig;
                        SET @n = @@ROWCOUNT; SET @mes_filas += @n;
                        IF @n < @lote_filas BREAK;
                    END
                    WHILE 1 = 1
                    BEGIN
                        DELETE TOP (@lote_filas) FROM planta.BloquesEstado WHERE clase = 'R' AND inicio >= @dia AND inicio < @dia_sig;
                        SET @n = @@ROWCOUNT; SET @mes_filas += @n;
                        IF @n < @lote_filas BREAK;
                    END
                    SET @dia = @dia_sig;
                END
                UPDATE retencion.ArchivosMensuales SET estado = 'PURGADO', purgado_utc = SYSUTCDATETIME(), filas_purgadas = @mes_filas WHERE planta_num = @planta_num AND mes = @m AND tipo = 'COMPILACION';
                SET @meses += 1; SET @filas += @mes_filas;
                BEGIN TRY CHECKPOINT; END TRY BEGIN CATCH END CATCH
                EXEC retencion.obtener_espacio_disco @porcentaje_out = @pct OUTPUT, @umbral_out = @umbral OUTPUT, @silencioso = 1;
                IF @forzar = 0 AND @pct < ISNULL(@meta, @umbral) BREAK;
            END
            IF @meses = 0
            BEGIN
                SET @res = 'OMITIDA'; SET @msg = ISNULL(@msg, N'No hay meses ARCHIVADOS pendientes de purgar.');
            END
            ELSE
            BEGIN
                SET @msg = CONCAT(N'Purgados ', @meses, N' mes(es), ', @filas, N' filas; espacio ', @pct_antes, N' % -> ', @pct, N' %.');
                IF @omitidos > 0 SET @msg = LEFT(CONCAT(@msg, N' Meses omitidos: ', @omitidos, N'.'), 400);
                DECLARE @ctx VARCHAR(20) = CASE WHEN DB_NAME() LIKE '%[_]DEMO' THEN 'DEMO' ELSE 'REAL' END;
                DECLARE @va NVARCHAR(MAX) = (SELECT @pct_antes AS porcentaje FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
                DECLARE @vn NVARCHAR(MAX) = (SELECT @pct AS porcentaje, @meses AS meses, @filas AS filas FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
                INSERT INTO seguridad.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, valor_anterior, valor_nuevo, detalle, motivo)
                VALUES (NULL, NULL, 'PURGA_MEDICIONES', 'Lecturas', N'purga', 'EXITO', @ctx, @va, @vn, @msg, @msg);
            END
        END TRY
        BEGIN CATCH
            IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
            DECLARE @err NVARCHAR(400) = LEFT(ERROR_MESSAGE(), 400);
            INSERT INTO sistema.TareasProgramadas (tipo, mes, inicio_utc, fin_utc, filas, resultado, mensaje) VALUES ('PURGAR', @mes, @inicio, SYSUTCDATETIME(), @filas, 'ERROR', @err);
            THROW;
        END CATCH
    END
    DECLARE @fin DATETIME2(3) = SYSUTCDATETIME();
    INSERT INTO sistema.TareasProgramadas (tipo, mes, inicio_utc, fin_utc, filas, resultado, mensaje) VALUES ('PURGAR', @mes, @inicio, @fin, @filas, @res, @msg);
    SELECT @res AS resultado, @meses AS meses_purgados, @filas AS filas_purgadas, @pct_antes AS porcentaje_antes, @pct AS porcentaje_despues,
           DATEDIFF(MILLISECOND, @inicio, @fin) AS duracion_ms, @msg AS mensaje, @omitidos AS meses_omitidos;
END
GO
