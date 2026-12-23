SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__planta.recalcular_resumen_diario.sql   (F07, resumen diario)
-- ESCRITA, SIN APLICAR. Recalcula planta.ResumenDiarioEquipo y planta.ResumenDiarioCaja para los dias UTC [@desde, @hasta].
--   @desde  NULL = ultimos N dias terminando en @hasta (N = ConfiguracionSistema RESUMEN_DIAS_RECALCULO, por defecto 3, hoy incluido).
--   @hasta  NULL = hoy (UTC). Nunca pasa de hoy.
--   @lote_dias  dias por transaccion (1..60, por defecto 7): el llenado inicial no deja un registro de transacciones enorme.
-- Idempotente: por lote DELETE + INSERT dentro de una transaccion, SOLO de los dias que todavia tienen detalle de 5 min
--   (un dia cuyo detalle ya se purgo conserva su resumen intacto: no se borra nada que no se pueda recalcular).
-- Lo llama la tarea programada (cada 5 min el dia en curso; de noche los ultimos 3 dias) y V078 (llenado inicial).
-- Devuelve 1 fila: desde, hasta, dias_con_detalle, filas_equipo, filas_caja, duracion_ms.
-- Errores: 50770 rango invalido; 50771 lote invalido. Un error real hace ROLLBACK del lote y se vuelve a lanzar.
-- REVERSA: DROP PROCEDURE planta.recalcular_resumen_diario;
-- ============================================================
CREATE OR ALTER PROCEDURE planta.recalcular_resumen_diario
    @desde     date = NULL,
    @hasta     date = NULL,
    @lote_dias int  = 7
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @ini datetime2(3) = SYSUTCDATETIME();
    DECLARE @hoy date = CAST(SYSUTCDATETIME() AS date);
    DECLARE @n int = ISNULL(TRY_CAST(sistema.valor_parametro('RESUMEN_DIAS_RECALCULO', 'GLOBAL', NULL, NULL) AS int), 3);
    IF @n < 1 OR @n > 400 SET @n = 3;
    IF @hasta IS NULL OR @hasta > @hoy SET @hasta = @hoy;
    IF @desde IS NULL SET @desde = DATEADD(DAY, -(@n - 1), @hasta);
    IF @desde > @hasta THROW 50770, N'El rango de dias es invalido (@desde posterior a @hasta).', 1;
    IF @lote_dias IS NULL OR @lote_dias < 1 OR @lote_dias > 60 THROW 50771, N'El lote debe ser de 1 a 60 dias.', 1;

    CREATE TABLE #dias_eq   (fecha date NOT NULL PRIMARY KEY);
    CREATE TABLE #dias_caja (fecha date NOT NULL PRIMARY KEY);

    DECLARE @d date = @desde, @h date, @fe int = 0, @fc int = 0, @dd int = 0, @x int;

    WHILE @d <= @hasta
    BEGIN
        SET @h = DATEADD(DAY, @lote_dias - 1, @d);
        IF @h > @hasta SET @h = @hasta;

        BEGIN TRY
            BEGIN TRANSACTION;

            DELETE FROM #dias_eq;
            DELETE FROM #dias_caja;
            INSERT INTO #dias_eq (fecha)
            SELECT DISTINCT CAST(instante AS date) FROM red.LecturasInversor5Min
            WHERE instante >= @d AND instante < DATEADD(DAY, 1, @h);
            INSERT INTO #dias_caja (fecha)
            SELECT CAST(instante AS date) FROM red.LecturasNodo5Min WHERE instante >= @d AND instante < DATEADD(DAY, 1, @h)
            GROUP BY CAST(instante AS date)
            UNION
            SELECT CAST(instante AS date) FROM red.LecturasNodo5Min WHERE piezas IS NOT NULL AND instante >= @d AND instante < DATEADD(DAY, 1, @h)
            GROUP BY CAST(instante AS date);

            DELETE r FROM planta.ResumenDiarioEquipo r
            WHERE r.fecha >= @d AND r.fecha <= @h AND EXISTS (SELECT 1 FROM #dias_eq z WHERE z.fecha = r.fecha);
            INSERT INTO planta.ResumenDiarioEquipo (fecha, equipo_num, inversor_num, seg_marcha, arranques, kwh, kwh_contador_ult, horas_oper_ult,
                   fallas, alarmas, bus_dc_min, temp_motor_max, min_encendido, min_apagado, min_evento, min_mantenimiento, min_sin_datos, muestras,
                   seg_marcha_unica, inversor_min_num, lecturas_tarde, instantes, pot_seg)
            SELECT c.fecha, c.equipo_num, c.inversor_num, c.seg_marcha, c.arranques, c.kwh, c.kwh_contador_ult, c.horas_oper_ult,
                   c.fallas, c.alarmas, c.bus_dc_min, c.temp_motor_max, c.min_encendido, c.min_apagado, c.min_evento, c.min_mantenimiento,
                   c.min_sin_datos, c.muestras, c.seg_marcha_unica, c.inversor_min_num, c.lecturas_tarde, c.instantes, c.pot_seg
            FROM planta.calcular_resumen_diario_equipo(@d, @h) c
            WHERE EXISTS (SELECT 1 FROM #dias_eq z WHERE z.fecha = c.fecha);
            SET @x = @@ROWCOUNT; SET @fe += @x;

            DELETE r FROM planta.ResumenDiarioCaja r
            WHERE r.fecha >= @d AND r.fecha <= @h AND EXISTS (SELECT 1 FROM #dias_caja z WHERE z.fecha = r.fecha);
            INSERT INTO planta.ResumenDiarioCaja (fecha, caja_num, piezas, m2, perdida, obstruido_s, rssi_min, reconexiones, seg_sin_red, muestras,
                   rssi_suma, rssi_num, rssi_debiles, rssi_umbral, reinicios, bssid, bssid_num, bssid_distintos)
            SELECT c.fecha, c.caja_num, c.piezas, c.m2, c.perdida, c.obstruido_s, c.rssi_min, c.reconexiones, c.seg_sin_red, c.muestras,
                   c.rssi_suma, c.rssi_num, c.rssi_debiles, c.rssi_umbral, c.reinicios, c.bssid, c.bssid_num, c.bssid_distintos
            FROM planta.calcular_resumen_diario_caja(@d, @h) c
            WHERE EXISTS (SELECT 1 FROM #dias_caja z WHERE z.fecha = c.fecha);
            SET @x = @@ROWCOUNT; SET @fc += @x;

            SELECT @dd += COUNT(*) FROM #dias_eq;
            COMMIT TRANSACTION;
        END TRY
        BEGIN CATCH
            IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
            THROW;
        END CATCH;

        SET @d = DATEADD(DAY, 1, @h);
    END

    SELECT @desde AS desde, @hasta AS hasta, @dd AS dias_con_detalle, @fe AS filas_equipo, @fc AS filas_caja,
           DATEDIFF(MILLISECOND, @ini, SYSUTCDATETIME()) AS duracion_ms;
END;
GO
GO
