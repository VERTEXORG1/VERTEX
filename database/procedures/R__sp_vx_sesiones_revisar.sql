SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_sesiones_revisar.sql  (F07 · S2 · V021)
-- Abre, actualiza, cierra y asigna las sesiones de marcha (SesionesMarcha) a partir de la tabla ancha LecturasInversor5min.
-- Es incremental e idempotente: por toma solo mira las ventanas posteriores a su ultima sesion (o desde el inicio de la sesion
-- abierta), asi que se puede llamar cada 5 min (cron del backend) o por dias (minado) y repetirla sin duplicar.
--
-- Una sesion = racha de ventanas consecutivas con seg_marcha > 0 de una toma (y del mismo CERO).
--   * Inicio = fin de la primera ventana - seg_marcha (si es una sola ventana, el inicio de esa ventana); fin = fin de la ultima
--     ventana - 300 + seg_marcha (si es una sola, inicio + seg_marcha).
--   * La racha se corta con una ventana sin marcha, con un hueco > TOLERANCIA_HUECO_MIN (fn_vx_parametro, vigente en ese
--     instante) o con otro CERO.
--   * Cierre: PARADA (ventana siguiente sin marcha), FALLA (esa ventana o la ultima traen falla), SIN_SENAL (hueco, o la toma
--     calla mas que la tolerancia hasta @hasta), CORTE (SIN_SENAL dentro de una interrupcion de energia de InterrupcionesEnergiaRed),
--     DESCONEXION (cambio de CERO). Sin cierre: la sesion sigue ABIERTA (fin NULL).
--   * Dueno: el CERO de las ventanas (sonda / CERO vigente de la toma, resuelto por la captura). Si la racha no lo trae, se busca
--     en TomaInversorHistorial un CERO de la toma dentro de +- SESION_VENTANA_SONDA_MIN minutos del inicio; si se encuentra, las
--     ventanas se actualizan con ese equipo_num. Cerrada con CERO = ASIGNADA; sin CERO = HUERFANA (a resolver en Bandeja:
--     dbo.sp_vx_sesion_resolver).
--   * Totales: seg_marcha, kwh (energia_wh), arranques, pico de arranque, frecuencia promedio ponderada, cambios de frecuencia,
--     temperatura maxima del motor; motor_id y rol_cero del motor de la toma, sonda_id de la sonda del CERO.
--
-- @desde/@hasta: rango de ventanas (hasta NULL = la ultima ventana de la tabla). @toma_num: solo esa toma.
-- Devuelve una fila: nuevas, actualizadas, cerradas, abiertas, huerfanas_nuevas, asignadas_por_historial.
-- Re-ejecutable. Requiere V020, V021.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_sesiones_revisar
    @desde     DATETIME2(0) = NULL,
    @hasta     DATETIME2(0) = NULL,
    @toma_num  SMALLINT     = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @hasta IS NULL SET @hasta = (SELECT MAX(instante) FROM dbo.LecturasInversor5min);
    IF @hasta IS NULL
    BEGIN
        SELECT 0 AS nuevas, 0 AS actualizadas, 0 AS cerradas, 0 AS abiertas, 0 AS huerfanas_nuevas, 0 AS asignadas_por_historial;
        RETURN;
    END

    DECLARE @nuevas INT = 0, @actualizadas INT = 0, @cerradas INT = 0, @huerfanas INT = 0, @por_historial INT = 0;

    BEGIN TRANSACTION;
    DECLARE @lock INT;
    EXEC @lock = sp_getapplock @Resource = 'vx_sesiones', @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 20000;
    IF @lock < 0
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50409, N'OCUPADO: otra revision de sesiones esta en curso.', 1;
    END

    -- Tolerancia vigente por tramos de tiempo (GLOBAL)
    CREATE TABLE #pb (desde DATETIME2(0) NOT NULL PRIMARY KEY, hasta DATETIME2(0) NULL, tol_seg INT NOT NULL);
    INSERT INTO #pb (desde, hasta, tol_seg)
    SELECT d.desde, LEAD(d.desde) OVER (ORDER BY d.desde),
           CAST(TRY_CAST(dbo.fn_vx_parametro('TOLERANCIA_HUECO_MIN', 'GLOBAL', NULL, d.desde) AS DECIMAL(9, 2)) * 60 AS INT)
    FROM (SELECT CAST('0001-01-01' AS DATETIME2(0)) AS desde
          UNION
          SELECT CAST(p.vigente_desde AS DATETIME2(0)) FROM dbo.ParametrosHistorial p
          WHERE p.clave = 'TOLERANCIA_HUECO_MIN' AND p.ambito = 'GLOBAL' AND p.vigente_desde > '0001-01-01') d;

    -- Desde donde mirar cada toma
    CREATE TABLE #lim (toma_num SMALLINT NOT NULL PRIMARY KEY, lim DATETIME2(0) NOT NULL);
    INSERT INTO #lim (toma_num, lim)
    SELECT t.toma_num,
           COALESCE((SELECT DATEADD(SECOND, -300, s.inicio) FROM dbo.SesionesMarcha s WHERE s.toma_num = t.toma_num AND s.fin IS NULL),
                    (SELECT CASE WHEN MAX(s.ultima_lectura) > ISNULL(@desde, '0001-01-01') THEN MAX(s.ultima_lectura) ELSE ISNULL(@desde, '0001-01-01') END
                     FROM dbo.SesionesMarcha s WHERE s.toma_num = t.toma_num),
                    ISNULL(@desde, '0001-01-01'))
    FROM dbo.Tomas t
    WHERE @toma_num IS NULL OR t.toma_num = @toma_num;
    -- sin sesiones previas (MAX da NULL y COALESCE sigue): el CASE anterior devuelve @desde en ese caso
    UPDATE #lim SET lim = ISNULL(@desde, '0001-01-01')
    WHERE NOT EXISTS (SELECT 1 FROM dbo.SesionesMarcha s WHERE s.toma_num = #lim.toma_num);

    -- Ventanas a revisar
    CREATE TABLE #w (toma_num SMALLINT NOT NULL, instante DATETIME2(0) NOT NULL, inversor_num SMALLINT NOT NULL, equipo_num SMALLINT NULL,
                     seg SMALLINT NOT NULL, arranques TINYINT NOT NULL, falla_bits SMALLINT NULL, falla_codigo SMALLINT NULL,
                     frec_prom SMALLINT NULL, frec_cambios TINYINT NOT NULL, pico SMALLINT NULL, energia_wh SMALLINT NULL,
                     tmax SMALLINT NULL, origen TINYINT NOT NULL, tol_seg INT NOT NULL, PRIMARY KEY (toma_num, instante));
    INSERT INTO #w (toma_num, instante, inversor_num, equipo_num, seg, arranques, falla_bits, falla_codigo, frec_prom, frec_cambios,
                    pico, energia_wh, tmax, origen, tol_seg)
    SELECT l.toma_num, l.instante, l.inversor_num, l.equipo_num, l.seg_marcha, l.arranques, l.falla_bits, l.falla_codigo,
           l.frec_prom_chz, l.frec_cambios, l.corr_pico_arranque_ca, l.energia_wh, l.temp_motor_max_dc, l.origen, p.tol_seg
    FROM #lim m
    JOIN dbo.LecturasInversor5min l ON l.toma_num = m.toma_num AND l.instante > m.lim AND l.instante <= @hasta
    JOIN #pb p ON p.desde <= l.instante AND (p.hasta IS NULL OR l.instante < p.hasta);

    -- Ventanas con marcha y donde empieza cada racha
    CREATE TABLE #m (toma_num SMALLINT NOT NULL, instante DATETIME2(0) NOT NULL, run INT NOT NULL, rn_asc INT NOT NULL, rn_desc INT NOT NULL,
                     inversor_num SMALLINT NOT NULL, equipo_num SMALLINT NULL, seg SMALLINT NOT NULL, arranques TINYINT NOT NULL,
                     falla_codigo SMALLINT NULL, falla_bits SMALLINT NULL, frec_prom SMALLINT NULL, frec_cambios TINYINT NOT NULL,
                     pico SMALLINT NULL, energia_wh SMALLINT NULL, tmax SMALLINT NULL, origen TINYINT NOT NULL,
                     PRIMARY KEY (toma_num, instante));
    ;WITH x AS (
        SELECT w.*,
               LAG(w.seg)        OVER (PARTITION BY w.toma_num ORDER BY w.instante) AS prev_seg,
               LAG(w.instante)   OVER (PARTITION BY w.toma_num ORDER BY w.instante) AS prev_i,
               LAG(w.equipo_num) OVER (PARTITION BY w.toma_num ORDER BY w.instante) AS prev_eq
        FROM #w w
    ), y AS (
        SELECT x.*,
               CASE WHEN x.prev_seg IS NULL OR x.prev_seg = 0 OR DATEDIFF(SECOND, x.prev_i, x.instante) > x.tol_seg
                         OR (x.equipo_num IS NOT NULL AND x.prev_eq IS NOT NULL AND x.equipo_num <> x.prev_eq)
                    THEN 1 ELSE 0 END AS brk
        FROM x WHERE x.seg > 0
    ), z AS (
        SELECT y.*, SUM(y.brk) OVER (PARTITION BY y.toma_num ORDER BY y.instante ROWS UNBOUNDED PRECEDING) AS run
        FROM y
    )
    INSERT INTO #m (toma_num, instante, run, rn_asc, rn_desc, inversor_num, equipo_num, seg, arranques, falla_codigo, falla_bits,
                    frec_prom, frec_cambios, pico, energia_wh, tmax, origen)
    SELECT toma_num, instante, run,
           ROW_NUMBER() OVER (PARTITION BY toma_num, run ORDER BY instante),
           ROW_NUMBER() OVER (PARTITION BY toma_num, run ORDER BY instante DESC),
           inversor_num, equipo_num, seg, arranques, falla_codigo, falla_bits, frec_prom, frec_cambios, pico, energia_wh, tmax, origen
    FROM z;

    -- Rachas
    CREATE TABLE #rr (toma_num SMALLINT NOT NULL, run INT NOT NULL, inversor_num SMALLINT NOT NULL, first_i DATETIME2(0) NOT NULL,
                      last_i DATETIME2(0) NOT NULL, n INT NOT NULL, seg_first SMALLINT NOT NULL, seg_last SMALLINT NOT NULL,
                      seg_total INT NOT NULL, arranques INT NOT NULL, pico SMALLINT NULL, frec_prom SMALLINT NULL, frec_cambios INT NOT NULL,
                      kwh DECIMAL(10, 3) NOT NULL, tmax SMALLINT NULL, equipo_num SMALLINT NULL, equipo_hist BIT NOT NULL DEFAULT 0,
                      origen TINYINT NOT NULL, falla_ult BIT NOT NULL,
                      inicio DATETIME2(0) NULL, fin DATETIME2(0) NULL, cierre VARCHAR(12) NULL, sig_i DATETIME2(0) NULL,
                      sesion_abierta BIGINT NULL, PRIMARY KEY (toma_num, run));
    INSERT INTO #rr (toma_num, run, inversor_num, first_i, last_i, n, seg_first, seg_last, seg_total, arranques, pico, frec_prom,
                     frec_cambios, kwh, tmax, equipo_num, origen, falla_ult)
    SELECT m.toma_num, m.run, MAX(m.inversor_num), MIN(m.instante), MAX(m.instante), COUNT(*),
           MAX(CASE WHEN m.rn_asc = 1 THEN m.seg END), MAX(CASE WHEN m.rn_desc = 1 THEN m.seg END),
           SUM(CAST(m.seg AS INT)), SUM(CAST(m.arranques AS INT)), MAX(m.pico),
           CAST(SUM(CAST(m.frec_prom AS BIGINT) * m.seg) / NULLIF(SUM(CASE WHEN m.frec_prom IS NOT NULL THEN CAST(m.seg AS BIGINT) END), 0) AS SMALLINT),
           SUM(CAST(m.frec_cambios AS INT)), CAST(SUM(CAST(ISNULL(m.energia_wh, 0) AS DECIMAL(18, 3))) / 1000.0 AS DECIMAL(10, 3)),
           MAX(m.tmax), MAX(m.equipo_num), MAX(m.origen),
           MAX(CASE WHEN m.rn_desc = 1 AND (ISNULL(m.falla_codigo, 0) > 0 OR ISNULL(m.falla_bits, 0) > 0) THEN 1 ELSE 0 END)
    FROM #m m
    GROUP BY m.toma_num, m.run;

    UPDATE r SET inicio = CASE WHEN r.n = 1 THEN DATEADD(SECOND, -300, r.first_i) ELSE DATEADD(SECOND, -r.seg_first, r.first_i) END
    FROM #rr r;
    UPDATE r SET fin = CASE WHEN r.n = 1 THEN DATEADD(SECOND, r.seg_first, r.inicio) ELSE DATEADD(SECOND, r.seg_last - 300, r.last_i) END
    FROM #rr r;

    -- Como termina cada racha (la ventana siguiente de la toma decide)
    UPDATE r SET sig_i = nx.instante,
                 cierre = CASE
                     WHEN nx.instante IS NOT NULL AND nx.seg = 0 AND DATEDIFF(SECOND, r.last_i, nx.instante) <= nx.tol_seg
                          THEN CASE WHEN r.falla_ult = 1 OR ISNULL(nx.falla_codigo, 0) > 0 OR ISNULL(nx.falla_bits, 0) > 0 THEN 'FALLA' ELSE 'PARADA' END
                     WHEN nx.instante IS NOT NULL AND DATEDIFF(SECOND, r.last_i, nx.instante) > nx.tol_seg THEN 'SIN_SENAL'
                     WHEN nx.instante IS NOT NULL THEN 'DESCONEXION'
                     WHEN DATEDIFF(SECOND, r.last_i, @hasta) > (SELECT TOP (1) p.tol_seg FROM #pb p WHERE p.desde <= r.last_i ORDER BY p.desde DESC)
                          THEN 'SIN_SENAL'
                     ELSE NULL END
    FROM #rr r
    OUTER APPLY (SELECT TOP (1) w.instante, w.seg, w.falla_codigo, w.falla_bits, w.tol_seg
                 FROM #w w WHERE w.toma_num = r.toma_num AND w.instante > r.last_i ORDER BY w.instante) nx;

    -- Un silencio dentro de una interrupcion de energia es CORTE
    UPDATE r SET cierre = 'CORTE'
    FROM #rr r
    JOIN dbo.Tomas t ON t.toma_num = r.toma_num
    JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
    WHERE r.cierre = 'SIN_SENAL'
      AND EXISTS (SELECT 1 FROM dbo.InterrupcionesEnergiaRed i
                  WHERE i.clase IN ('ENERGIA_PLANTA', 'ENERGIA_CAJA') AND i.inicio <= ISNULL(r.sig_i, @hasta) AND ISNULL(i.fin, '9999-12-31') >= r.last_i
                    AND (i.alcance = 'PLANTA' OR i.caja_id = c.caja_id OR i.linea_id = c.linea_id));

    -- CERO por historial de la toma cuando la racha no lo trae (ventana de SESION_VENTANA_SONDA_MIN minutos)
    UPDATE r SET equipo_num = h.equipo_num, equipo_hist = 1
    FROM #rr r
    JOIN dbo.Tomas t ON t.toma_num = r.toma_num
    CROSS APPLY (SELECT TOP (1) e.equipo_num
                 FROM dbo.TomaInversorHistorial x
                 JOIN dbo.Equipos e ON e.equipo_id = x.equipo_id
                 WHERE x.toma_id = t.toma_id
                   AND x.desde <= DATEADD(MINUTE, ISNULL(TRY_CAST(dbo.fn_vx_parametro('SESION_VENTANA_SONDA_MIN', 'GLOBAL', NULL, r.inicio) AS INT), 30), r.inicio)
                   AND (x.hasta IS NULL OR x.hasta > DATEADD(MINUTE, -ISNULL(TRY_CAST(dbo.fn_vx_parametro('SESION_VENTANA_SONDA_MIN', 'GLOBAL', NULL, r.inicio) AS INT), 30), r.inicio))
                 ORDER BY ABS(DATEDIFF(SECOND, x.desde, r.inicio))) h
    WHERE r.equipo_num IS NULL;
    SET @por_historial = @@ROWCOUNT;
    IF @por_historial > 0
        UPDATE l SET equipo_num = r.equipo_num
        FROM dbo.LecturasInversor5min l
        JOIN #rr r ON r.toma_num = l.toma_num AND r.equipo_hist = 1 AND l.instante >= r.first_i AND l.instante <= r.last_i
        WHERE l.equipo_num IS NULL;

    -- Sesion abierta de la toma que esta racha continua (la primera racha de la toma que contiene su inicio)
    UPDATE r SET sesion_abierta = s.sesion_id
    FROM #rr r
    JOIN dbo.SesionesMarcha s ON s.toma_num = r.toma_num AND s.fin IS NULL
    WHERE r.first_i >= s.inicio AND DATEADD(SECOND, -300, r.first_i) <= s.inicio
      AND r.run = (SELECT MIN(r2.run) FROM #rr r2 WHERE r2.toma_num = r.toma_num);

    -- Sesiones abiertas que ninguna racha continua: se cierran por falta de senal
    UPDATE s SET fin = DATEADD(SECOND, 0, s.ultima_lectura), fin_motivo = 'SIN_SENAL',
                 estado = CASE WHEN s.equipo_num IS NOT NULL THEN 'ASIGNADA' ELSE 'HUERFANA' END
    FROM dbo.SesionesMarcha s
    WHERE s.fin IS NULL AND s.toma_num IN (SELECT toma_num FROM #lim)
      AND NOT EXISTS (SELECT 1 FROM #rr r WHERE r.sesion_abierta = s.sesion_id)
      AND NOT EXISTS (SELECT 1 FROM dbo.LecturasInversor5min l WHERE l.toma_num = s.toma_num AND l.instante > s.ultima_lectura AND l.instante <= @hasta AND l.seg_marcha > 0);
    SET @cerradas += @@ROWCOUNT;

    -- Actualizar las sesiones abiertas que continuan
    UPDATE s SET ultima_lectura = r.last_i, seg_marcha = r.seg_total, kwh = r.kwh, arranques = CAST(CASE WHEN r.arranques > 32767 THEN 32767 ELSE r.arranques END AS SMALLINT),
                 arranque_pico_ca = r.pico, frec_prom_chz = r.frec_prom, frec_cambios = CAST(CASE WHEN r.frec_cambios > 32767 THEN 32767 ELSE r.frec_cambios END AS SMALLINT),
                 temp_motor_max_dc = r.tmax,
                 equipo_num = ISNULL(s.equipo_num, r.equipo_num),
                 fin = CASE WHEN r.cierre IS NULL THEN NULL ELSE r.fin END,
                 fin_motivo = r.cierre,
                 estado = CASE WHEN r.cierre IS NULL THEN 'ABIERTA'
                               WHEN ISNULL(s.equipo_num, r.equipo_num) IS NOT NULL THEN 'ASIGNADA' ELSE 'HUERFANA' END
    FROM dbo.SesionesMarcha s
    JOIN #rr r ON r.sesion_abierta = s.sesion_id;
    SET @actualizadas = @@ROWCOUNT;
    SET @cerradas += (SELECT COUNT(*) FROM #rr WHERE sesion_abierta IS NOT NULL AND cierre IS NOT NULL);

    -- Sesiones nuevas
    INSERT INTO dbo.SesionesMarcha (toma_num, inversor_num, motor_id, inicio, fin, ultima_lectura, estado, equipo_num, sonda_id, seg_marcha, kwh,
                                    arranques, arranque_pico_ca, frec_prom_chz, frec_cambios, temp_motor_max_dc, rol_cero, fin_motivo, origen)
    SELECT r.toma_num, r.inversor_num, tm.motor_id, r.inicio, CASE WHEN r.cierre IS NULL THEN NULL ELSE r.fin END, r.last_i,
           CASE WHEN r.cierre IS NULL THEN 'ABIERTA' WHEN r.equipo_num IS NOT NULL THEN 'ASIGNADA' ELSE 'HUERFANA' END,
           r.equipo_num, sd.sonda_id, r.seg_total, r.kwh,
           CAST(CASE WHEN r.arranques > 32767 THEN 32767 ELSE r.arranques END AS SMALLINT), r.pico, r.frec_prom,
           CAST(CASE WHEN r.frec_cambios > 32767 THEN 32767 ELSE r.frec_cambios END AS SMALLINT), r.tmax,
           CASE fm.codigo WHEN 'BOMBA' THEN 'BOMBA' WHEN 'AGITADOR' THEN 'AGITADOR' END, r.cierre,
           CASE WHEN r.origen = 2 THEN 'MINADO' ELSE 'CAPTURA' END
    FROM #rr r
    JOIN dbo.Tomas t ON t.toma_num = r.toma_num
    OUTER APPLY (SELECT TOP (1) h.motor_id FROM dbo.TomaInversorHistorial h
                 WHERE h.toma_id = t.toma_id AND h.desde <= r.inicio AND (h.hasta IS NULL OR h.hasta > r.inicio)
                 ORDER BY h.desde DESC) tm
    LEFT JOIN dbo.Motores mo ON mo.motor_id = tm.motor_id
    LEFT JOIN dbo.FuncionesMotor fm ON fm.funcion_motor_id = mo.funcion_motor_id
    OUTER APPLY (SELECT TOP (1) a.sonda_id FROM dbo.AsignacionSondaCero a
                 JOIN dbo.Equipos q ON q.equipo_id = a.equipo_id
                 WHERE q.equipo_num = r.equipo_num AND a.desde <= r.inicio AND (a.hasta IS NULL OR a.hasta > r.inicio)
                 ORDER BY a.desde DESC) sd
    WHERE r.sesion_abierta IS NULL
      AND NOT EXISTS (SELECT 1 FROM dbo.SesionesMarcha x WHERE x.toma_num = r.toma_num AND x.inicio = r.inicio);
    SET @nuevas = @@ROWCOUNT;
    SET @huerfanas = (SELECT COUNT(*) FROM #rr r WHERE r.sesion_abierta IS NULL AND r.cierre IS NOT NULL AND r.equipo_num IS NULL
                      AND EXISTS (SELECT 1 FROM dbo.SesionesMarcha x WHERE x.toma_num = r.toma_num AND x.inicio = r.inicio AND x.estado = 'HUERFANA'));
    SET @cerradas += (SELECT COUNT(*) FROM #rr WHERE sesion_abierta IS NULL AND cierre IS NOT NULL);

    COMMIT TRANSACTION;

    SELECT @nuevas AS nuevas, @actualizadas AS actualizadas, @cerradas AS cerradas,
           (SELECT COUNT(*) FROM dbo.SesionesMarcha WHERE fin IS NULL) AS abiertas,
           @huerfanas AS huerfanas_nuevas, @por_historial AS asignadas_por_historial;
END
GO
