SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'Solo se aplica en VERTEX_V2.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- ============================================================
-- R__sp_vx_sesiones_revisar_v2.sql  (F07, esquema v2; version de R__sp_vx_sesiones_revisar.sql)
-- ESCRITA, SIN APLICAR. Abre, actualiza, cierra y asigna las sesiones de marcha (v2.SesionesMarcha) desde v2.LecturasInversor5min. Misma logica
-- (rachas con seg_marcha > 0, corte por ventana sin marcha, hueco > TOLERANCIA_HUECO_MIN o cambio de CERO; cierres PARADA/FALLA/SIN_SENAL/CORTE/DESCONEXION;
-- dueno = equipo_num de las ventanas, que viene de la sonda; cerrada con equipo = ASIGNADA, sin equipo = HUERFANA). Incremental e idempotente.
-- CAMBIOS: llave toma_num -> inversor_num (el inversor_num FISICO viejo ya no existe; v2.LecturasInversor5min y v2.SesionesMarcha usan inversor_num);
--   FIRMA: @toma_num -> @inversor_num SMALLINT. Parametro TOLERANCIA_HUECO_MIN (GLOBAL) y su historia salen de v2.Parametros (vigente_desde / vigente_hasta).
--   CORTE: dbo.InterrupcionesEnergiaRed -> v2.EventosRed (tipo ENERGIA, clase ENERGIA_PLANTA / ENERGIA_CAJA; alcance PLANTA, o caja_num / sistema_id de la caja).
--   REGLA DEL USUARIO (V055): motor_id = el del movimiento vigente del inversor al inicio (v2.MovimientosEquipo.motor_id; sirve tambien en CERO doble);
--   rol_cero = codigo de la funcion de ese motor (BOMBA / AGITADOR, v2.Motores -> v2.FuncionesMotor); sonda_id = sonda del MISMO equipo y de ESA funcion en
--   v2.AsignacionesEquipo (objeto = 'sonda') vigente al inicio, o la sonda_id de las ventanas si no se pudo resolver. Sin motor en el movimiento: NULL.
-- Devuelve una fila: nuevas, actualizadas, cerradas, abiertas, huerfanas_nuevas, asignadas_por_historial (siempre 0). Re-ejecutable.
-- REVERSA: DROP PROCEDURE dbo.sp_vx_sesiones_revisar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_sesiones_revisar_v2
    @desde        DATETIME2(0) = NULL,
    @hasta        DATETIME2(0) = NULL,
    @inversor_num SMALLINT     = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @hasta IS NULL SET @hasta = (SELECT MAX(instante) FROM v2.LecturasInversor5min);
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

    -- Tolerancia vigente por tramos de tiempo (GLOBAL), de v2.Parametros
    CREATE TABLE #pb (desde DATETIME2(0) NOT NULL PRIMARY KEY, hasta DATETIME2(0) NULL, tol_seg INT NOT NULL);
    INSERT INTO #pb (desde, hasta, tol_seg)
    SELECT d.desde, LEAD(d.desde) OVER (ORDER BY d.desde),
           CAST(ISNULL(TRY_CAST((SELECT TOP (1) q.valor FROM v2.Parametros q
                                 WHERE q.clave = 'TOLERANCIA_HUECO_MIN' AND q.ambito = 'GLOBAL' AND q.vigente_desde <= d.desde
                                   AND (q.vigente_hasta IS NULL OR q.vigente_hasta > d.desde) ORDER BY q.vigente_desde DESC) AS DECIMAL(9, 2)), 30) * 60 AS INT)
    FROM (SELECT CAST('0001-01-01' AS DATETIME2(0)) AS desde
          UNION
          SELECT CAST(p.vigente_desde AS DATETIME2(0)) FROM v2.Parametros p
          WHERE p.clave = 'TOLERANCIA_HUECO_MIN' AND p.ambito = 'GLOBAL' AND p.vigente_desde > '0001-01-01') d;

    -- Desde donde mirar cada inversor
    CREATE TABLE #lim (inversor_num SMALLINT NOT NULL PRIMARY KEY, lim DATETIME2(0) NOT NULL);
    INSERT INTO #lim (inversor_num, lim)
    SELECT t.inversor_num,
           COALESCE((SELECT DATEADD(SECOND, -300, s.inicio) FROM v2.SesionesMarcha s WHERE s.inversor_num = t.inversor_num AND s.fin IS NULL),
                    (SELECT CASE WHEN MAX(s.ultima_lectura) > ISNULL(@desde, '0001-01-01') THEN MAX(s.ultima_lectura) ELSE ISNULL(@desde, '0001-01-01') END
                     FROM v2.SesionesMarcha s WHERE s.inversor_num = t.inversor_num),
                    ISNULL(@desde, '0001-01-01'))
    FROM v2.Inversores t
    WHERE @inversor_num IS NULL OR t.inversor_num = @inversor_num;
    UPDATE #lim SET lim = ISNULL(@desde, '0001-01-01')
    WHERE NOT EXISTS (SELECT 1 FROM v2.SesionesMarcha s WHERE s.inversor_num = #lim.inversor_num);

    -- Ventanas a revisar
    CREATE TABLE #w (inversor_num SMALLINT NOT NULL, instante DATETIME2(0) NOT NULL, equipo_num SMALLINT NULL, sonda_id SMALLINT NULL,
                     seg SMALLINT NOT NULL, arranques TINYINT NOT NULL, falla_bits SMALLINT NULL, falla_codigo SMALLINT NULL,
                     frec_prom SMALLINT NULL, frec_cambios TINYINT NOT NULL, pico SMALLINT NULL, energia_wh SMALLINT NULL,
                     tmax SMALLINT NULL, origen TINYINT NOT NULL, tol_seg INT NOT NULL, PRIMARY KEY (inversor_num, instante));
    INSERT INTO #w (inversor_num, instante, equipo_num, sonda_id, seg, arranques, falla_bits, falla_codigo, frec_prom, frec_cambios,
                    pico, energia_wh, tmax, origen, tol_seg)
    SELECT l.inversor_num, l.instante, l.equipo_num, l.sonda_id, l.seg_marcha, l.arranques, l.falla_bits, l.falla_codigo,
           l.frec_prom_chz, l.frec_cambios, l.corr_pico_arranque_ca, l.energia_wh, l.temp_motor_max_dc, l.origen, p.tol_seg
    FROM #lim m
    JOIN v2.LecturasInversor5min l ON l.inversor_num = m.inversor_num AND l.instante > m.lim AND l.instante <= @hasta
    JOIN #pb p ON p.desde <= l.instante AND (p.hasta IS NULL OR l.instante < p.hasta);

    -- Ventanas con marcha y donde empieza cada racha
    CREATE TABLE #m (inversor_num SMALLINT NOT NULL, instante DATETIME2(0) NOT NULL, run INT NOT NULL, rn_asc INT NOT NULL, rn_desc INT NOT NULL,
                     equipo_num SMALLINT NULL, sonda_id SMALLINT NULL, seg SMALLINT NOT NULL, arranques TINYINT NOT NULL,
                     falla_codigo SMALLINT NULL, falla_bits SMALLINT NULL, frec_prom SMALLINT NULL, frec_cambios TINYINT NOT NULL,
                     pico SMALLINT NULL, energia_wh SMALLINT NULL, tmax SMALLINT NULL, origen TINYINT NOT NULL,
                     PRIMARY KEY (inversor_num, instante));
    ;WITH x AS (
        SELECT w.*,
               LAG(w.seg)        OVER (PARTITION BY w.inversor_num ORDER BY w.instante) AS prev_seg,
               LAG(w.instante)   OVER (PARTITION BY w.inversor_num ORDER BY w.instante) AS prev_i,
               LAG(w.equipo_num) OVER (PARTITION BY w.inversor_num ORDER BY w.instante) AS prev_eq
        FROM #w w
    ), y AS (
        SELECT x.*,
               CASE WHEN x.prev_seg IS NULL OR x.prev_seg = 0 OR DATEDIFF(SECOND, x.prev_i, x.instante) > x.tol_seg
                         OR (x.equipo_num IS NOT NULL AND x.prev_eq IS NOT NULL AND x.equipo_num <> x.prev_eq)
                    THEN 1 ELSE 0 END AS brk
        FROM x WHERE x.seg > 0
    ), z AS (
        SELECT y.*, SUM(y.brk) OVER (PARTITION BY y.inversor_num ORDER BY y.instante ROWS UNBOUNDED PRECEDING) AS run
        FROM y
    )
    INSERT INTO #m (inversor_num, instante, run, rn_asc, rn_desc, equipo_num, sonda_id, seg, arranques, falla_codigo, falla_bits,
                    frec_prom, frec_cambios, pico, energia_wh, tmax, origen)
    SELECT inversor_num, instante, run,
           ROW_NUMBER() OVER (PARTITION BY inversor_num, run ORDER BY instante),
           ROW_NUMBER() OVER (PARTITION BY inversor_num, run ORDER BY instante DESC),
           equipo_num, sonda_id, seg, arranques, falla_codigo, falla_bits, frec_prom, frec_cambios, pico, energia_wh, tmax, origen
    FROM z;

    -- Rachas
    CREATE TABLE #rr (inversor_num SMALLINT NOT NULL, run INT NOT NULL, first_i DATETIME2(0) NOT NULL,
                      last_i DATETIME2(0) NOT NULL, n INT NOT NULL, seg_first SMALLINT NOT NULL, seg_last SMALLINT NOT NULL,
                      seg_total INT NOT NULL, arranques INT NOT NULL, pico SMALLINT NULL, frec_prom SMALLINT NULL, frec_cambios INT NOT NULL,
                      kwh DECIMAL(10, 3) NOT NULL, tmax SMALLINT NULL, equipo_num SMALLINT NULL, sonda_id SMALLINT NULL,
                      origen TINYINT NOT NULL, falla_ult BIT NOT NULL,
                      inicio DATETIME2(0) NULL, fin DATETIME2(0) NULL, cierre VARCHAR(12) NULL, sig_i DATETIME2(0) NULL,
                      sesion_abierta BIGINT NULL, PRIMARY KEY (inversor_num, run));
    INSERT INTO #rr (inversor_num, run, first_i, last_i, n, seg_first, seg_last, seg_total, arranques, pico, frec_prom,
                     frec_cambios, kwh, tmax, equipo_num, sonda_id, origen, falla_ult)
    SELECT m.inversor_num, m.run, MIN(m.instante), MAX(m.instante), COUNT(*),
           MAX(CASE WHEN m.rn_asc = 1 THEN m.seg END), MAX(CASE WHEN m.rn_desc = 1 THEN m.seg END),
           SUM(CAST(m.seg AS INT)), SUM(CAST(m.arranques AS INT)), MAX(m.pico),
           CAST(SUM(CAST(m.frec_prom AS BIGINT) * m.seg) / NULLIF(SUM(CASE WHEN m.frec_prom IS NOT NULL THEN CAST(m.seg AS BIGINT) END), 0) AS SMALLINT),
           SUM(CAST(m.frec_cambios AS INT)), CAST(SUM(CAST(ISNULL(m.energia_wh, 0) AS DECIMAL(18, 3))) / 1000.0 AS DECIMAL(10, 3)),
           MAX(m.tmax), MAX(m.equipo_num), MAX(m.sonda_id), MAX(m.origen),
           MAX(CASE WHEN m.rn_desc = 1 AND (ISNULL(m.falla_codigo, 0) > 0 OR ISNULL(m.falla_bits, 0) > 0) THEN 1 ELSE 0 END)
    FROM #m m
    GROUP BY m.inversor_num, m.run;

    UPDATE r SET inicio = CASE WHEN r.n = 1 THEN DATEADD(SECOND, -300, r.first_i) ELSE DATEADD(SECOND, -r.seg_first, r.first_i) END
    FROM #rr r;
    UPDATE r SET fin = CASE WHEN r.n = 1 THEN DATEADD(SECOND, r.seg_first, r.inicio) ELSE DATEADD(SECOND, r.seg_last - 300, r.last_i) END
    FROM #rr r;

    -- Como termina cada racha (la ventana siguiente del inversor decide)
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
                 FROM #w w WHERE w.inversor_num = r.inversor_num AND w.instante > r.last_i ORDER BY w.instante) nx;

    -- Un silencio dentro de una interrupcion de energia es CORTE (v2.EventosRed tipo ENERGIA)
    UPDATE r SET cierre = 'CORTE'
    FROM #rr r
    JOIN v2.Inversores t ON t.inversor_num = r.inversor_num
    JOIN v2.Cajas c ON c.caja_num = t.caja_num
    WHERE r.cierre = 'SIN_SENAL'
      AND EXISTS (SELECT 1 FROM v2.EventosRed i
                  WHERE i.tipo = 'ENERGIA' AND i.clase IN ('ENERGIA_PLANTA', 'ENERGIA_CAJA')
                    AND i.inicio <= ISNULL(r.sig_i, @hasta) AND ISNULL(i.fin, '9999-12-31') >= r.last_i
                    AND (i.alcance = 'PLANTA' OR i.caja_num = c.caja_num OR i.sistema_id = c.sistema_id));

    -- Sesion abierta del inversor que esta racha continua (la primera racha que contiene su inicio)
    UPDATE r SET sesion_abierta = s.sesion_id
    FROM #rr r
    JOIN v2.SesionesMarcha s ON s.inversor_num = r.inversor_num AND s.fin IS NULL
    WHERE r.first_i >= s.inicio AND DATEADD(SECOND, -300, r.first_i) <= s.inicio
      AND r.run = (SELECT MIN(r2.run) FROM #rr r2 WHERE r2.inversor_num = r.inversor_num);

    -- Sesiones abiertas que ninguna racha continua: se cierran por falta de senal
    UPDATE s SET fin = DATEADD(SECOND, 0, s.ultima_lectura), fin_motivo = 'SIN_SENAL',
                 estado = CASE WHEN s.equipo_num IS NOT NULL THEN 'ASIGNADA' ELSE 'HUERFANA' END
    FROM v2.SesionesMarcha s
    WHERE s.fin IS NULL AND s.inversor_num IN (SELECT inversor_num FROM #lim)
      AND NOT EXISTS (SELECT 1 FROM #rr r WHERE r.sesion_abierta = s.sesion_id)
      AND NOT EXISTS (SELECT 1 FROM v2.LecturasInversor5min l WHERE l.inversor_num = s.inversor_num AND l.instante > s.ultima_lectura AND l.instante <= @hasta AND l.seg_marcha > 0);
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
    FROM v2.SesionesMarcha s
    JOIN #rr r ON r.sesion_abierta = s.sesion_id;
    SET @actualizadas = @@ROWCOUNT;
    SET @cerradas += (SELECT COUNT(*) FROM #rr WHERE sesion_abierta IS NOT NULL AND cierre IS NOT NULL);

    -- Sesiones nuevas
    INSERT INTO v2.SesionesMarcha (inversor_num, motor_id, inicio, fin, ultima_lectura, estado, equipo_num, sonda_id, seg_marcha, kwh,
                                   arranques, arranque_pico_ca, frec_prom_chz, frec_cambios, temp_motor_max_dc, rol_cero, fin_motivo, origen)
    SELECT r.inversor_num, mo.motor_id, r.inicio, CASE WHEN r.cierre IS NULL THEN NULL ELSE r.fin END, r.last_i,
           CASE WHEN r.cierre IS NULL THEN 'ABIERTA' WHEN r.equipo_num IS NOT NULL THEN 'ASIGNADA' ELSE 'HUERFANA' END,
           r.equipo_num, COALESCE(sd.sonda_id, r.sonda_id), r.seg_total, r.kwh,
           CAST(CASE WHEN r.arranques > 32767 THEN 32767 ELSE r.arranques END AS SMALLINT), r.pico, r.frec_prom,
           CAST(CASE WHEN r.frec_cambios > 32767 THEN 32767 ELSE r.frec_cambios END AS SMALLINT), r.tmax,
           CASE fm.codigo WHEN 'BOMBA' THEN 'BOMBA' WHEN 'AGITADOR' THEN 'AGITADOR' END, r.cierre,
           CASE WHEN r.origen = 2 THEN 'MINADO' ELSE 'CAPTURA' END
    FROM #rr r
    OUTER APPLY (SELECT TOP (1) m.motor_id FROM v2.MovimientosEquipo m
                 WHERE m.inversor_num = r.inversor_num AND m.equipo_num = r.equipo_num AND m.motor_id IS NOT NULL
                   AND m.desde <= r.inicio AND (m.hasta IS NULL OR m.hasta > r.inicio)
                 ORDER BY m.desde DESC) mv
    LEFT JOIN v2.Motores mo ON mo.motor_id = mv.motor_id
    LEFT JOIN v2.Equipos eqm ON eqm.equipo_num = r.equipo_num
    LEFT JOIN v2.FuncionesMotor fm ON fm.tipo_equipo_num = eqm.tipo_equipo_num AND fm.funcion_motor_id = mo.funcion_motor_id
    OUTER APPLY (SELECT TOP (1) a.sonda_id FROM v2.AsignacionesEquipo a
                 WHERE a.objeto = 'sonda' AND a.equipo_num = r.equipo_num AND a.funcion_motor_id = mo.funcion_motor_id
                   AND a.desde <= r.inicio AND (a.hasta IS NULL OR a.hasta > r.inicio)
                 ORDER BY a.desde DESC) sd
    WHERE r.sesion_abierta IS NULL
      AND NOT EXISTS (SELECT 1 FROM v2.SesionesMarcha x WHERE x.inversor_num = r.inversor_num AND x.inicio = r.inicio);
    SET @nuevas = @@ROWCOUNT;
    SET @huerfanas = (SELECT COUNT(*) FROM #rr r WHERE r.sesion_abierta IS NULL AND r.cierre IS NOT NULL AND r.equipo_num IS NULL
                      AND EXISTS (SELECT 1 FROM v2.SesionesMarcha x WHERE x.inversor_num = r.inversor_num AND x.inicio = r.inicio AND x.estado = 'HUERFANA'));
    SET @cerradas += (SELECT COUNT(*) FROM #rr WHERE sesion_abierta IS NULL AND cierre IS NOT NULL);

    COMMIT TRANSACTION;

    SELECT @nuevas AS nuevas, @actualizadas AS actualizadas, @cerradas AS cerradas,
           (SELECT COUNT(*) FROM v2.SesionesMarcha WHERE fin IS NULL) AS abiertas,
           @huerfanas AS huerfanas_nuevas, @por_historial AS asignadas_por_historial;
END
GO
