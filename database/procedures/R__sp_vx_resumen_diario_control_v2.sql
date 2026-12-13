SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- guarda: solo VERTEX_V2
IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'Solo se aplica en VERTEX_V2 (base actual: %s).', 16, 1, N'otra');
    SET NOEXEC ON;
END;
GO

-- ============================================================
-- R__sp_vx_resumen_diario_control_v2.sql   (F07, resumen diario)
-- ESCRITA, SIN APLICAR. Control nocturno: recalcula en memoria los dias UTC [@desde, @hasta] desde el detalle de 5 min y los compara
-- con v2.ResumenDiarioEquipo y v2.ResumenDiarioCaja. Solo se comparan los dias que todavia tienen detalle (un dia purgado no se
-- compara). No modifica nada.
--   @dias    NULL = ConfiguracionSistema RESUMEN_CONTROL_DIAS (7).
--   @hasta   NULL = ayer (UTC); el dia en curso se excluye (cambia cada 5 min).
--   @fallar  1 = si hay diferencias, THROW 50775 (la tarea programada queda en ERROR y el administrador lo ve);
--            0 (por defecto) = solo devuelve las diferencias.
--   @diferencias OUTPUT  numero de diferencias.
-- Tolerancias (ConfiguracionSistema): RESUMEN_CONTROL_TOL_SEG (60 s de marcha), RESUMEN_CONTROL_TOL_KWH (0,05 kWh); las demas
--   cifras (arranques, fallas, alarmas, muestras, piezas, reconexiones, seg_sin_red) deben ser iguales; m2 con 0,01.
-- Devuelve el conjunto de diferencias: tabla (EQUIPO|CAJA), fecha, llave (equipo_num|caja_num), motivo (FALTA_EN_RESUMEN |
--   SOBRA_EN_RESUMEN | DIFIERE), campo, resumen, detalle.
-- BANDEJA: NO se deja aviso en la Bandeja. dbo.vw_Bandeja es una vista sobre tablas viejas con llaves guid (CambiosEstado exige
--   equipo_id y su CHECK de tipo solo admite CRUCE_SAP, ADVERTENCIA, REEMPLAZADO, SONDA, SIN_DATOS); ninguna admite "resumen
--   distinto del detalle". Pendiente para la cuenta A: tipo 'CONTROL_RESUMEN' en la Bandeja del esquema v2. Mientras tanto el aviso
--   es el resultado + @fallar = 1 en la tarea programada (queda en v2.TareasProgramadas).
-- REVERSA: DROP PROCEDURE dbo.sp_vx_resumen_diario_control_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_resumen_diario_control_v2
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
    IF @dias IS NULL SET @dias = ISNULL(TRY_CAST(dbo.fn_vx_parametro_v2('RESUMEN_CONTROL_DIAS', 'GLOBAL', NULL, NULL) AS int), 7);
    IF @dias < 1 OR @dias > 400 THROW 50772, N'Los dias del control deben ser de 1 a 400.', 1;
    DECLARE @desde date = DATEADD(DAY, -(@dias - 1), @hasta);
    DECLARE @tol_seg int = ISNULL(TRY_CAST(dbo.fn_vx_parametro_v2('RESUMEN_CONTROL_TOL_SEG', 'GLOBAL', NULL, NULL) AS int), 60);
    DECLARE @tol_kwh decimal(9, 3) = ISNULL(TRY_CAST(dbo.fn_vx_parametro_v2('RESUMEN_CONTROL_TOL_KWH', 'GLOBAL', NULL, NULL) AS decimal(9, 3)), 0.05);

    CREATE TABLE #dias_eq   (fecha date NOT NULL PRIMARY KEY);
    CREATE TABLE #dias_caja (fecha date NOT NULL PRIMARY KEY);
    DECLARE @dif TABLE (tabla varchar(6) NOT NULL, fecha date NOT NULL, llave smallint NOT NULL, motivo varchar(20) NOT NULL,
                        campo varchar(20) NULL, resumen decimal(18, 3) NULL, detalle decimal(18, 3) NULL);

    INSERT INTO #dias_eq (fecha) SELECT DISTINCT CAST(instante AS date) FROM v2.LecturasInversor5min
    WHERE instante >= @desde AND instante < DATEADD(DAY, 1, @hasta);
    INSERT INTO #dias_caja (fecha)
    SELECT CAST(instante AS date) FROM v2.LecturasNodo5min WHERE instante >= @desde AND instante < DATEADD(DAY, 1, @hasta) GROUP BY CAST(instante AS date)
    UNION
    SELECT CAST(instante AS date) FROM v2.LecturasNodo5min WHERE piezas IS NOT NULL AND instante >= @desde AND instante < DATEADD(DAY, 1, @hasta) GROUP BY CAST(instante AS date);

    -- ---------- Equipos ----------
    SELECT * INTO #ce FROM dbo.fn_vx_resumen_equipo_calc_v2(@desde, @hasta) c WHERE EXISTS (SELECT 1 FROM #dias_eq z WHERE z.fecha = c.fecha);
    SELECT r.* INTO #re FROM v2.ResumenDiarioEquipo r WHERE r.fecha >= @desde AND r.fecha <= @hasta AND EXISTS (SELECT 1 FROM #dias_eq z WHERE z.fecha = r.fecha);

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

    -- ---------- Cajas ----------
    SELECT * INTO #cc FROM dbo.fn_vx_resumen_caja_calc_v2(@desde, @hasta) c WHERE EXISTS (SELECT 1 FROM #dias_caja z WHERE z.fecha = c.fecha);
    SELECT r.* INTO #rc FROM v2.ResumenDiarioCaja r WHERE r.fecha >= @desde AND r.fecha <= @hasta AND EXISTS (SELECT 1 FROM #dias_caja z WHERE z.fecha = r.fecha);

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

    SELECT @diferencias = COUNT(*) FROM @dif;
    SELECT tabla, fecha, llave, motivo, campo, resumen, detalle FROM @dif ORDER BY tabla, fecha, llave, campo;

    IF @fallar = 1 AND @diferencias > 0
        THROW 50775, N'El resumen diario no coincide con el detalle de 5 min (ver las diferencias devueltas).', 1;
END;
GO
SET NOEXEC OFF;
GO
