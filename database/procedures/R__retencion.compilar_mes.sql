SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__retencion.compilar_mes.sql  (F07, esquema v2; requiere V052, V059, V075-V077)
-- Version _v2 de sp_vx_compilacion_mensual: compila un mes cerrado ANTES de archivar y purgar su detalle de 5 min. Misma intencion, otra mecanica:
--   * ResumenMensualEquipo/Punto/Nodo/Linea NO se escriben: ahora son consultas (planta.ResumenMensualEquipo / _Caja_v2 sobre los resumenes DIARIOS). Aqui solo se asegura que cada dia
--     del mes tenga su resumen diario (EXEC planta.recalcular_resumen_diario: solo toca dias que aun tienen detalle; el dia ya purgado conserva el suyo).
--   * ResumenMedicionHora desaparece (no hay Mediciones): la grafica/CSV leen el detalle (retencion.obtener_datos_compilacion) y el svg queda en graficas.GraficasGuardadas tipo MENSUAL.
--   * La fila del mes (antes CompilacionesMensuales) es la fila tipo COMPILACION de retencion.ArchivosMensuales: estado, filas (= detalle total), filas_resumen (= filas diarias equipo + caja del mes),
--     compilado_utc, parametros_json/hash (foto de sistema.Parametros vigentes al final del mes), filas_ancha, filas_nodo. Idempotente. El historial (antes EjecucionesMantenimiento) va a sistema.TareasProgramadas.
--   * ResumenMensualLinea (m2, kWh/m2, minutos activa) NO se guarda: se consulta con vw_ProduccionLoteMes (V058) y produccion.LoteEquipoMes; ya no hace falta rehacer el corte (ProduccionLoteMes es vista).
-- @mes: cualquier fecha del mes; el mes en curso o futuro no se compila (50400). Mes sin detalle, o ARCHIVADO / PURGADO / purga iniciada: OMITIDA (en modo demo el ARCHIVADO si se recompila).
-- @planta_num NULL = la unica planta (50400 si hay varias). @silencioso = 1: sin conjunto de resultados.
-- Devuelve 1 fila: mes, resultado, filas_detalle, filas_resumen, duracion_ms, mensaje, filas_ancha, filas_nodo, filas_estados (se quitan filas_extra y filas_mediciones: esas tablas ya no existen).
-- Parametros (al cierre del mes): ANOMALIA_IDX_UMBRAL, RSSI_DEBIL_DBM, GRAFICA_VARIABLES deben existir (50400 si no). Re-ejecutable.
-- ============================================================
CREATE OR ALTER PROCEDURE retencion.compilar_mes
    @mes        DATE,
    @silencioso BIT = 0,
    @planta_num TINYINT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @mes IS NULL THROW 50400, N'Indica el mes a compilar.', 1;
    SET @mes = DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1);
    DECLARE @sig DATE = DATEADD(MONTH, 1, @mes);
    IF @mes >= DATEFROMPARTS(YEAR(SYSUTCDATETIME()), MONTH(SYSUTCDATETIME()), 1)
        THROW 50400, N'El mes en curso (o uno futuro) no se puede compilar todavia.', 1;
    IF @planta_num IS NULL
    BEGIN
        IF (SELECT COUNT(*) FROM planta.Plantas) <> 1 THROW 50400, N'Hay varias plantas: indica @planta_num.', 1;
        SELECT @planta_num = planta_num FROM planta.Plantas;
    END
    ELSE IF NOT EXISTS (SELECT 1 FROM planta.Plantas WHERE planta_num = @planta_num) THROW 50400, N'La planta no existe.', 1;

    DECLARE @inicio DATETIME2(3) = SYSUTCDATETIME();
    DECLARE @res VARCHAR(10) = 'OK', @msg NVARCHAR(400) = NULL, @n_anc BIGINT = 0, @n_nod BIGINT = 0, @n_est BIGINT = 0, @detalle BIGINT = 0, @resumen INT = 0;
    BEGIN TRY
        IF EXISTS (SELECT 1 FROM retencion.ArchivosMensuales WHERE planta_num = @planta_num AND mes = @mes AND tipo = 'COMPILACION'
                   AND (estado = 'PURGADO' OR purga_iniciada_utc IS NOT NULL OR (estado = 'ARCHIVADO' AND sistema.modo_demo_activo() = 0)))
        BEGIN
            SET @res = 'OMITIDA'; SET @msg = N'El mes ya se archivo o purgo: no se vuelve a compilar.';
        END
        ELSE
        BEGIN
            SELECT @n_anc = ancha, @n_nod = nodo, @n_est = estados, @detalle = total FROM retencion.detalle_filas_mes(@mes);
            IF @detalle = 0
            BEGIN
                SET @res = 'OMITIDA'; SET @msg = N'El mes no tiene detalle de 5 minutos.';
            END
            ELSE
            BEGIN
                DECLARE @fin_mes DATETIME2(3) = DATEADD(SECOND, -1, CAST(@sig AS DATETIME2(3)));
                IF TRY_CAST(sistema.valor_parametro('ANOMALIA_IDX_UMBRAL', 'GLOBAL', NULL, @fin_mes) AS DECIMAL(9, 3)) IS NULL THROW 50400, N'Falta el parametro ANOMALIA_IDX_UMBRAL.', 1;
                IF TRY_CAST(sistema.valor_parametro('RSSI_DEBIL_DBM', 'GLOBAL', NULL, @fin_mes) AS SMALLINT) IS NULL THROW 50400, N'Falta el parametro RSSI_DEBIL_DBM.', 1;
                IF sistema.valor_parametro('GRAFICA_VARIABLES', 'GLOBAL', NULL, @fin_mes) IS NULL THROW 50400, N'Falta el parametro GRAFICA_VARIABLES.', 1;
                -- Foto de parametros vigentes al final del mes y su huella
                DECLARE @json NVARCHAR(MAX) = (SELECT p.clave, p.ambito, p.ambito_id, p.valor FROM sistema.Parametros p
                                               WHERE p.vigente_desde <= @fin_mes AND (p.vigente_hasta IS NULL OR p.vigente_hasta > @fin_mes)
                                               ORDER BY p.clave, p.ambito, p.ambito_id FOR JSON PATH);
                IF @json IS NULL SET @json = N'[]';
                DECLARE @hash VARBINARY(32) = HASHBYTES('SHA2_256', @json);
                -- Resumen diario del mes completo (solo recalcula dias con detalle)
                DECLARE @ult DATE = DATEADD(DAY, -1, @sig);
                EXEC planta.recalcular_resumen_diario @desde = @mes, @hasta = @ult;
                SELECT @resumen = (SELECT COUNT(*) FROM planta.ResumenDiarioEquipo WHERE fecha >= @mes AND fecha < @sig) + (SELECT COUNT(*) FROM planta.ResumenDiarioCaja WHERE fecha >= @mes AND fecha < @sig);
                BEGIN TRANSACTION;
                UPDATE retencion.ArchivosMensuales WITH (UPDLOCK, HOLDLOCK)
                SET estado = 'COMPILADO', filas = @detalle, filas_resumen = @resumen, compilado_utc = SYSUTCDATETIME(), parametros_json = @json, parametros_hash = @hash,
                    filas_ancha = @n_anc, filas_nodo = @n_nod, archivado_en = NULL
                WHERE planta_num = @planta_num AND mes = @mes AND tipo = 'COMPILACION';
                IF @@ROWCOUNT = 0
                    INSERT INTO retencion.ArchivosMensuales (planta_num, mes, sistema_id, tipo, filas, estado, filas_resumen, compilado_utc, parametros_json, parametros_hash, filas_ancha, filas_nodo)
                    VALUES (@planta_num, @mes, NULL, 'COMPILACION', @detalle, 'COMPILADO', @resumen, SYSUTCDATETIME(), @json, @hash, @n_anc, @n_nod);
                COMMIT TRANSACTION;
                SET @msg = CONCAT(N'Compilado: ', @detalle, N' filas de detalle (ancha ', @n_anc, N', nodo ', @n_nod, N', estados ', @n_est, N'), ', @resumen, N' filas de resumen diario.');
            END
        END
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        DECLARE @err NVARCHAR(400) = LEFT(ERROR_MESSAGE(), 400);
        INSERT INTO sistema.TareasProgramadas (tipo, mes, inicio_utc, fin_utc, filas, resultado, mensaje) VALUES ('COMPILAR', @mes, @inicio, SYSUTCDATETIME(), 0, 'ERROR', LEFT(CONCAT(CONVERT(CHAR(7), @mes, 126), N': ', @err), 400));
        THROW;
    END CATCH
    DECLARE @fin DATETIME2(3) = SYSUTCDATETIME();
    INSERT INTO sistema.TareasProgramadas (tipo, mes, inicio_utc, fin_utc, filas, resultado, mensaje) VALUES ('COMPILAR', @mes, @inicio, @fin, @resumen, @res, LEFT(CONCAT(CONVERT(CHAR(7), @mes, 126), N': ', @msg), 400));
    IF @silencioso = 0
        SELECT @mes AS mes, @res AS resultado, @detalle AS filas_detalle, @resumen AS filas_resumen, DATEDIFF(MILLISECOND, @inicio, @fin) AS duracion_ms, @msg AS mensaje,
               @n_anc AS filas_ancha, @n_nod AS filas_nodo, @n_est AS filas_estados;
END
GO
