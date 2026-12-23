SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__planta.controlar_resumen_diario.sql   (F07, resumen diario)
-- ESCRITA, SIN APLICAR. Control nocturno: recalcula en memoria los dias UTC [@desde, @hasta] desde el detalle de 5 min y los compara
-- con planta.ResumenDiarioEquipo y planta.ResumenDiarioCaja. Solo se comparan los dias que todavia tienen detalle (un dia purgado no se
-- compara). No modifica nada.
--   @dias    NULL = ConfiguracionSistema RESUMEN_CONTROL_DIAS (7).
--   @hasta   NULL = ayer (UTC); el dia en curso se excluye (cambia cada 5 min).
--   @fallar  1 = si hay diferencias, THROW 50775 (la tarea programada queda en ERROR y el administrador lo ve);
--            0 (por defecto) = solo devuelve las diferencias.
--   @diferencias OUTPUT  numero de diferencias.
-- Tolerancias (ConfiguracionSistema): RESUMEN_CONTROL_TOL_SEG (60 s de marcha), RESUMEN_CONTROL_TOL_KWH (0,05 kWh); las demas
--   cifras (arranques, fallas, alarmas, muestras, piezas, reconexiones, seg_sin_red) deben ser iguales; m2 con 0,01.
--   seg_marcha_unica, inversor_min_num y lecturas_tarde (V098): igualdad exacta, sin tolerancia; NULL solo es igual a NULL
--   (un dia anterior a V098 sin rellenar aparece como DIFIERE).
--   V100 (equipo: instantes, pot_seg; caja: rssi_*, reinicios, bssid*): misma regla exacta; bssid se muestra como su valor entero.
-- Devuelve el conjunto de diferencias: tabla (EQUIPO|CAJA), fecha, llave (equipo_num|caja_num), motivo (FALTA_EN_RESUMEN |
--   SOBRA_EN_RESUMEN | DIFIERE), campo, resumen, detalle.
-- BANDEJA: NO se deja aviso en la Bandeja. dbo.vw_Bandeja es una vista sobre tablas viejas con llaves guid (CambiosEstado exige
--   equipo_id y su CHECK de tipo solo admite CRUCE_SAP, ADVERTENCIA, REEMPLAZADO, SONDA, SIN_DATOS); ninguna admite "resumen
--   distinto del detalle". Pendiente para la cuenta A: tipo 'CONTROL_RESUMEN' en la Bandeja del esquema v2. Mientras tanto el aviso
--   es el resultado + @fallar = 1 en la tarea programada (queda en sistema.TareasProgramadas).
-- REVERSA: DROP PROCEDURE planta.controlar_resumen_diario;
-- ============================================================
CREATE OR ALTER PROCEDURE planta.controlar_resumen_diario
    @dias        int  = NULL,
    @hasta       date = NULL,
    @fallar      bit  = 0,
    @diferencias int  = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @hoy date = CAST(SYSUTCDATETIME() AS date);
    IF @hasta IS NULL SET @hasta = DATEADD(DAY, -1, @hoy);
    IF @hasta >= @hoy SET @hasta = DATEADD(DAY, -1, @hoy);
    IF @dias IS NULL SET @dias = ISNULL(TRY_CAST(sistema.valor_parametro('RESUMEN_CONTROL_DIAS', 'GLOBAL', NULL, NULL) AS int), 7);
    IF @dias < 1 OR @dias > 400 THROW 50772, N'Los dias del control deben ser de 1 a 400.', 1;
    DECLARE @desde date = DATEADD(DAY, -(@dias - 1), @hasta);
    DECLARE @tol_seg int = ISNULL(TRY_CAST(sistema.valor_parametro('RESUMEN_CONTROL_TOL_SEG', 'GLOBAL', NULL, NULL) AS int), 60);
    DECLARE @tol_kwh decimal(9, 3) = ISNULL(TRY_CAST(sistema.valor_parametro('RESUMEN_CONTROL_TOL_KWH', 'GLOBAL', NULL, NULL) AS decimal(9, 3)), 0.05);

    CREATE TABLE #dias_eq   (fecha date NOT NULL PRIMARY KEY);
    CREATE TABLE #dias_caja (fecha date NOT NULL PRIMARY KEY);
    DECLARE @dif TABLE (tabla varchar(6) NOT NULL, fecha date NOT NULL, llave smallint NOT NULL, motivo varchar(20) NOT NULL,
                        campo varchar(20) NULL, resumen decimal(18, 3) NULL, detalle decimal(18, 3) NULL);

    INSERT INTO #dias_eq (fecha) SELECT DISTINCT CAST(instante AS date) FROM red.LecturasInversor5Min
    WHERE instante >= @desde AND instante < DATEADD(DAY, 1, @hasta);
    INSERT INTO #dias_caja (fecha)
    SELECT CAST(instante AS date) FROM red.LecturasNodo5Min WHERE instante >= @desde AND instante < DATEADD(DAY, 1, @hasta) GROUP BY CAST(instante AS date)
    UNION
    SELECT CAST(instante AS date) FROM red.LecturasNodo5Min WHERE piezas IS NOT NULL AND instante >= @desde AND instante < DATEADD(DAY, 1, @hasta) GROUP BY CAST(instante AS date);

    -- ---------- Equipos ----------
    SELECT * INTO #ce FROM planta.calcular_resumen_diario_equipo(@desde, @hasta) c WHERE EXISTS (SELECT 1 FROM #dias_eq z WHERE z.fecha = c.fecha);
    SELECT r.* INTO #re FROM planta.ResumenDiarioEquipo r WHERE r.fecha >= @desde AND r.fecha <= @hasta AND EXISTS (SELECT 1 FROM #dias_eq z WHERE z.fecha = r.fecha);

    INSERT INTO @dif (tabla, fecha, llave, motivo)
    SELECT 'EQUIPO', c.fecha, c.equipo_num, 'FALTA_EN_RESUMEN' FROM #ce c
    WHERE NOT EXISTS (SELECT 1 FROM #re r WHERE r.fecha = c.fecha AND r.equipo_num = c.equipo_num);
    INSERT INTO @dif (tabla, fecha, llave, motivo)
    SELECT 'EQUIPO', r.fecha, r.equipo_num, 'SOBRA_EN_RESUMEN' FROM #re r
    WHERE NOT EXISTS (SELECT 1 FROM #ce c WHERE r.fecha = c.fecha AND r.equipo_num = c.equipo_num);
    INSERT INTO @dif (tabla, fecha, llave, motivo, campo, resumen, detalle)
    SELECT 'EQUIPO', c.fecha, c.equipo_num, 'DIFIERE', v.campo, v.resumen, v.detalle
    FROM #ce c JOIN #re r ON r.fecha = c.fecha AND r.equipo_num = c.equipo_num
    CROSS APPLY (VALUES
        ('seg_marcha', CAST(r.seg_marcha AS decimal(18, 3)), CAST(c.seg_marcha AS decimal(18, 3)), CAST(@tol_seg AS decimal(18, 3))),
        ('arranques',  CAST(r.arranques AS decimal(18, 3)),  CAST(c.arranques AS decimal(18, 3)),  CAST(0 AS decimal(18, 3))),
        ('kwh',        CAST(ISNULL(r.kwh, 0) AS decimal(18, 3)), CAST(ISNULL(c.kwh, 0) AS decimal(18, 3)), CAST(@tol_kwh AS decimal(18, 3))),
        ('fallas',     CAST(r.fallas AS decimal(18, 3)),     CAST(c.fallas AS decimal(18, 3)),     CAST(0 AS decimal(18, 3))),
        ('alarmas',    CAST(r.alarmas AS decimal(18, 3)),    CAST(c.alarmas AS decimal(18, 3)),    CAST(0 AS decimal(18, 3))),
        ('muestras',   CAST(r.muestras AS decimal(18, 3)),   CAST(c.muestras AS decimal(18, 3)),   CAST(0 AS decimal(18, 3)))
    ) v (campo, resumen, detalle, tol)
    WHERE ABS(v.resumen - v.detalle) > v.tol;
    -- V098: igualdad exacta y NULL-segura (EXCEPT trata NULL = NULL)
    INSERT INTO @dif (tabla, fecha, llave, motivo, campo, resumen, detalle)
    SELECT 'EQUIPO', c.fecha, c.equipo_num, 'DIFIERE', v.campo, v.resumen, v.detalle
    FROM #ce c JOIN #re r ON r.fecha = c.fecha AND r.equipo_num = c.equipo_num
    CROSS APPLY (VALUES
        ('seg_marcha_unica', CAST(r.seg_marcha_unica AS decimal(18, 3)), CAST(c.seg_marcha_unica AS decimal(18, 3))),
        ('inversor_min_num', CAST(r.inversor_min_num AS decimal(18, 3)), CAST(c.inversor_min_num AS decimal(18, 3))),
        ('lecturas_tarde',   CAST(r.lecturas_tarde AS decimal(18, 3)),   CAST(c.lecturas_tarde AS decimal(18, 3))),
        ('instantes',        CAST(r.instantes AS decimal(18, 3)),        CAST(c.instantes AS decimal(18, 3))),
        ('pot_seg',          CAST(r.pot_seg AS decimal(18, 3)),          CAST(c.pot_seg AS decimal(18, 3)))
    ) v (campo, resumen, detalle)
    WHERE EXISTS (SELECT v.resumen EXCEPT SELECT v.detalle);

    -- ---------- Cajas ----------
    SELECT * INTO #cc FROM planta.calcular_resumen_diario_caja(@desde, @hasta) c WHERE EXISTS (SELECT 1 FROM #dias_caja z WHERE z.fecha = c.fecha);
    SELECT r.* INTO #rc FROM planta.ResumenDiarioCaja r WHERE r.fecha >= @desde AND r.fecha <= @hasta AND EXISTS (SELECT 1 FROM #dias_caja z WHERE z.fecha = r.fecha);

    INSERT INTO @dif (tabla, fecha, llave, motivo)
    SELECT 'CAJA', c.fecha, c.caja_num, 'FALTA_EN_RESUMEN' FROM #cc c
    WHERE NOT EXISTS (SELECT 1 FROM #rc r WHERE r.fecha = c.fecha AND r.caja_num = c.caja_num);
    INSERT INTO @dif (tabla, fecha, llave, motivo)
    SELECT 'CAJA', r.fecha, r.caja_num, 'SOBRA_EN_RESUMEN' FROM #rc r
    WHERE NOT EXISTS (SELECT 1 FROM #cc c WHERE r.fecha = c.fecha AND r.caja_num = c.caja_num);
    INSERT INTO @dif (tabla, fecha, llave, motivo, campo, resumen, detalle)
    SELECT 'CAJA', c.fecha, c.caja_num, 'DIFIERE', v.campo, v.resumen, v.detalle
    FROM #cc c JOIN #rc r ON r.fecha = c.fecha AND r.caja_num = c.caja_num
    CROSS APPLY (VALUES
        ('piezas',       CAST(ISNULL(r.piezas, 0) AS decimal(18, 3)), CAST(ISNULL(c.piezas, 0) AS decimal(18, 3)), CAST(0 AS decimal(18, 3))),
        ('m2',           CAST(ISNULL(r.m2, 0) AS decimal(18, 3)),     CAST(ISNULL(c.m2, 0) AS decimal(18, 3)),     CAST(0.01 AS decimal(18, 3))),
        ('reconexiones', CAST(r.reconexiones AS decimal(18, 3)),      CAST(c.reconexiones AS decimal(18, 3)),      CAST(0 AS decimal(18, 3))),
        ('seg_sin_red',  CAST(r.seg_sin_red AS decimal(18, 3)),       CAST(c.seg_sin_red AS decimal(18, 3)),       CAST(0 AS decimal(18, 3))),
        ('muestras',     CAST(r.muestras AS decimal(18, 3)),          CAST(c.muestras AS decimal(18, 3)),          CAST(0 AS decimal(18, 3)))
    ) v (campo, resumen, detalle, tol)
    WHERE ABS(v.resumen - v.detalle) > v.tol;
    -- V100: igualdad exacta y NULL-segura; bssid binary(6) cabe en bigint y en decimal(18,3)
    INSERT INTO @dif (tabla, fecha, llave, motivo, campo, resumen, detalle)
    SELECT 'CAJA', c.fecha, c.caja_num, 'DIFIERE', v.campo, v.resumen, v.detalle
    FROM #cc c JOIN #rc r ON r.fecha = c.fecha AND r.caja_num = c.caja_num
    CROSS APPLY (VALUES
        ('rssi_suma',       CAST(r.rssi_suma AS decimal(18, 3)),             CAST(c.rssi_suma AS decimal(18, 3))),
        ('rssi_num',        CAST(r.rssi_num AS decimal(18, 3)),              CAST(c.rssi_num AS decimal(18, 3))),
        ('rssi_debiles',    CAST(r.rssi_debiles AS decimal(18, 3)),          CAST(c.rssi_debiles AS decimal(18, 3))),
        ('rssi_umbral',     CAST(r.rssi_umbral AS decimal(18, 3)),           CAST(c.rssi_umbral AS decimal(18, 3))),
        ('reinicios',       CAST(r.reinicios AS decimal(18, 3)),             CAST(c.reinicios AS decimal(18, 3))),
        ('bssid',           CAST(CAST(r.bssid AS bigint) AS decimal(18, 3)), CAST(CAST(c.bssid AS bigint) AS decimal(18, 3))),
        ('bssid_num',       CAST(r.bssid_num AS decimal(18, 3)),             CAST(c.bssid_num AS decimal(18, 3))),
        ('bssid_distintos', CAST(r.bssid_distintos AS decimal(18, 3)),       CAST(c.bssid_distintos AS decimal(18, 3)))
    ) v (campo, resumen, detalle)
    WHERE EXISTS (SELECT v.resumen EXCEPT SELECT v.detalle);

    SELECT @diferencias = COUNT(*) FROM @dif;
    SELECT tabla, fecha, llave, motivo, campo, resumen, detalle FROM @dif ORDER BY tabla, fecha, llave, campo;

    IF @fallar = 1 AND @diferencias > 0
        THROW 50775, N'El resumen diario no coincide con el detalle de 5 min (ver las diferencias devueltas).', 1;
END;
GO
GO
