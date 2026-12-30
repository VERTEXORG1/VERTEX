SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__bandeja.actualizar_sesiones_marcha.sql  (F07, esquema v2; version de R__sp_vx_sesiones_revisar.sql)
-- Aplicada en VERTEX_V2 local el 14/12/2026. Abre, actualiza, cierra y asigna las sesiones de marcha (bandeja.SesionesMarcha) desde red.LecturasInversor5Min. Misma logica
-- (rachas con seg_marcha > 0, corte por ventana sin marcha, hueco > TOLERANCIA_HUECO_MIN o cambio de CERO; cierres PARADA/FALLA/SIN_SENAL/CORTE/DESCONEXION;
-- dueno = equipo_num de las ventanas, que viene de la sonda; cerrada con equipo = ASIGNADA, sin equipo = HUERFANA). Incremental e idempotente.
-- CAMBIOS: llave punto_num -> inversor_num (el inversor_num FISICO viejo ya no existe; red.LecturasInversor5Min y bandeja.SesionesMarcha usan inversor_num);
--   FIRMA: @punto_num -> @inversor_num SMALLINT. Parametro TOLERANCIA_HUECO_MIN (GLOBAL) y su historia salen de sistema.Parametros (vigente_desde / vigente_hasta).
--   CORTE: dbo.InterrupcionesEnergiaRed -> red.EventosRed (tipo ENERGIA, clase ENERGIA_PLANTA / ENERGIA_CAJA; alcance PLANTA, o caja_num / sistema_id de la caja).
--   REGLA DEL USUARIO (V055): motor_id = el del movimiento vigente del inversor al inicio (planta.MovimientosEquipo.motor_id; sirve tambien en CERO doble);
--   rol_cero = codigo de la funcion de ese motor (BOMBA / AGITADOR, mantenimiento.Motores -> mantenimiento.FuncionesMotor); sonda_id = sonda del MISMO equipo y de ESA funcion en
--   planta.AsignacionesEquipo (objeto = 'sonda') vigente al inicio, o la sonda_id de las ventanas si no se pudo resolver. Sin motor en el movimiento: NULL.
-- 14/12/2026 RENDIMIENTO (mismo resultado, 12 s -> 4,2 s): una sesion ABIERTA ya confirmada [inicio, ultima_lectura] es UNA racha continua; antes se releia
--   desde su inicio (1,4 M ventanas por #w -> LAG / SUM OVER / ROW_NUMBER). Ahora ese tramo se agrega directo (#agg: un GROUP BY por inversor, sin LAG) y por
--   las ventanas (#w) solo van las lecturas desde la ultima_lectura (inclusive, ancla del LAG); la racha que contiene el ancla se combina con #agg.
--   Camino completo (el de siempre, lim = inicio - 300 s) SOLO para el inversor cuyo tramo ya no es una racha continua: sin ventana con marcha en el inicio
--   del tramo, @hasta < ultima_lectura, ventana con seg_marcha = 0 dentro del tramo (lectura tardia), mas de un equipo_num, hueco > tolerancia, o mas de una
--   vigencia de TOLERANCIA_HUECO_MIN que toque el tramo. Sin columnas, tablas ni indices nuevos; MAXDOP 2 en las sentencias pesadas.
-- 14/12/2026 CORRECCION (aplicada en VERTEX_V2 local): (1) PURGA: la sesion abierta cuyo inicio es anterior a la primera lectura que queda (retencion.ejecutar_purga borra
--   detalle viejo) se enlaza con la racha que empieza en esa primera lectura, conserva su inicio y suma la parte borrada P = guardado - detalle disponible (exacto,
--   idempotente; frec_prom solo del detalle disponible, para no congelarlo; la regla n = 1 no se aplica). (2) Enlace de respaldo: si ninguna racha cumple la regla
--   de inicio (lectura tardia al comienzo del tramo), se enlaza la primera racha que se solape con la sesion y esta toma su inicio. (3) La abierta sin racha
--   se cierra tambien si hay una racha posterior a su ultima_lectura (antes chocaba con UX_v2_SesMar_inversor_abierta, 2601).
-- Devuelve una fila: nuevas, actualizadas, cerradas, abiertas, huerfanas_nuevas, asignadas_por_historial (siempre 0). Re-ejecutable.
-- REVERSA: DROP PROCEDURE bandeja.actualizar_sesiones_marcha;
-- ============================================================
CREATE OR ALTER PROCEDURE bandeja.actualizar_sesiones_marcha
    @desde        DATETIME2(0) = NULL,
    @hasta        DATETIME2(0) = NULL,
    @inversor_num SMALLINT     = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @hasta IS NULL SET @hasta = (SELECT MAX(instante) FROM red.LecturasInversor5Min);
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

    -- Tolerancia vigente por tramos de tiempo (GLOBAL), de sistema.Parametros
    CREATE TABLE #pb (desde DATETIME2(0) NOT NULL PRIMARY KEY, hasta DATETIME2(0) NULL, tol_seg INT NOT NULL);
    INSERT INTO #pb (desde, hasta, tol_seg)
    SELECT d.desde, LEAD(d.desde) OVER (ORDER BY d.desde),
           CAST(ISNULL(TRY_CAST((SELECT TOP (1) q.valor FROM sistema.Parametros q
                                 WHERE q.clave = 'TOLERANCIA_HUECO_MIN' AND q.ambito = 'GLOBAL' AND q.vigente_desde <= d.desde
                                   AND (q.vigente_hasta IS NULL OR q.vigente_hasta > d.desde) ORDER BY q.vigente_desde DESC) AS DECIMAL(9, 2)), 30) * 60 AS INT)
    FROM (SELECT CAST('0001-01-01' AS DATETIME2(0)) AS desde
          UNION
          SELECT CAST(p.vigente_desde AS DATETIME2(0)) FROM sistema.Parametros p
          WHERE p.clave = 'TOLERANCIA_HUECO_MIN' AND p.ambito = 'GLOBAL' AND p.vigente_desde > '0001-01-01') d;

    -- Desde donde mirar cada inversor
    CREATE TABLE #lim (inversor_num SMALLINT NOT NULL PRIMARY KEY, lim DATETIME2(0) NOT NULL);
    INSERT INTO #lim (inversor_num, lim)
    SELECT t.inversor_num,
           COALESCE((SELECT DATEADD(SECOND, -300, s.inicio) FROM bandeja.SesionesMarcha s WHERE s.inversor_num = t.inversor_num AND s.fin IS NULL),
                    (SELECT CASE WHEN MAX(s.ultima_lectura) > ISNULL(@desde, '0001-01-01') THEN MAX(s.ultima_lectura) ELSE ISNULL(@desde, '0001-01-01') END
                     FROM bandeja.SesionesMarcha s WHERE s.inversor_num = t.inversor_num),
                    ISNULL(@desde, '0001-01-01'))
    FROM red.Inversores t
    WHERE @inversor_num IS NULL OR t.inversor_num = @inversor_num;
    UPDATE #lim SET lim = ISNULL(@desde, '0001-01-01')
    WHERE NOT EXISTS (SELECT 1 FROM bandeja.SesionesMarcha s WHERE s.inversor_num = #lim.inversor_num);

    -- Camino rapido: tramo ya confirmado de cada sesion abierta (f = primera ventana con marcha desde inicio - 300 s, la que abre la racha)
    CREATE TABLE #conf (inversor_num SMALLINT NOT NULL PRIMARY KEY, inicio DATETIME2(0) NOT NULL, ult DATETIME2(0) NOT NULL,
                        f DATETIME2(0) NULL, tol_seg INT NULL, ok BIT NOT NULL DEFAULT 0,
                        sesion_id BIGINT NOT NULL, purgado BIT NOT NULL DEFAULT 0,
                        s_seg BIGINT NULL, s_kwh DECIMAL(10, 3) NULL, s_arr BIGINT NULL, s_pico SMALLINT NULL, s_fcamb BIGINT NULL, s_tmax SMALLINT NULL,
                        pseg BIGINT NOT NULL DEFAULT 0, parr BIGINT NOT NULL DEFAULT 0, pfcamb BIGINT NOT NULL DEFAULT 0, pwh BIGINT NOT NULL DEFAULT 0);
    INSERT INTO #conf (inversor_num, inicio, ult, f, sesion_id, s_seg, s_kwh, s_arr, s_pico, s_fcamb, s_tmax)
    SELECT s.inversor_num, s.inicio, s.ultima_lectura, fp.f, s.sesion_id, s.seg_marcha, s.kwh, s.arranques, s.arranque_pico_ca, s.frec_cambios,
           s.temp_motor_max_dc
    FROM bandeja.SesionesMarcha s
    JOIN #lim m ON m.inversor_num = s.inversor_num
    OUTER APPLY (SELECT TOP (1) l.instante AS f FROM red.LecturasInversor5Min l
                 WHERE l.inversor_num = s.inversor_num AND l.instante > DATEADD(SECOND, -300, s.inicio) AND l.seg_marcha > 0
                 ORDER BY l.instante) fp
    WHERE s.fin IS NULL AND s.ultima_lectura IS NOT NULL AND s.ultima_lectura <= @hasta;

    -- Sesion purgada: su inicio es anterior a la primera lectura que existe (la purga borro el detalle viejo); solo se mira donde las fechas lo permiten
    UPDATE c SET purgado = 1
    FROM #conf c
    WHERE c.f IS NOT NULL AND c.f <= c.ult AND DATEADD(SECOND, -300, c.f) > c.inicio
      AND NOT EXISTS (SELECT 1 FROM red.LecturasInversor5Min l WHERE l.inversor_num = c.inversor_num AND l.instante < c.f);

    -- Candidatos: f abre la racha de esa sesion (misma regla de enlace de mas abajo) o la sesion esta purgada, y una sola vigencia de tolerancia toca el tramo
    UPDATE c SET tol_seg = (SELECT TOP (1) p.tol_seg FROM #pb p WHERE p.desde <= c.ult AND (p.hasta IS NULL OR p.hasta > c.f))
    FROM #conf c
    WHERE c.f IS NOT NULL AND c.f <= c.ult
      AND ((c.f >= c.inicio AND DATEADD(SECOND, -300, c.f) <= c.inicio) OR c.purgado = 1)
      AND (SELECT COUNT(*) FROM #pb p WHERE p.desde <= c.ult AND (p.hasta IS NULL OR p.hasta > c.f)) = 1;

    -- Agregado del tramo [f, ult]. Lo aditivo excluye la ultima ventana (ancla): esa entra por #w. Los MAX la repiten sin dano.
    CREATE TABLE #agg (inversor_num SMALLINT NOT NULL PRIMARY KEY, n_all INT NOT NULL, n_pos INT NOT NULL, ult_visto DATETIME2(0) NOT NULL,
                       n_ex INT NOT NULL, seg_ex BIGINT NOT NULL, arr_ex BIGINT NOT NULL, num_ex BIGINT NULL, den_ex BIGINT NULL,
                       fcamb_ex BIGINT NOT NULL, wh_ex BIGINT NOT NULL, pico SMALLINT NULL, tmax SMALLINT NULL, eq_min SMALLINT NULL,
                       eq_max SMALLINT NULL, sonda_id SMALLINT NULL, origen TINYINT NOT NULL, seg_f SMALLINT NULL,
                       seg_all BIGINT NOT NULL, arr_all BIGINT NOT NULL, fcamb_all BIGINT NOT NULL, wh_all BIGINT NOT NULL);
    -- Con muchos inversores una pasada por la PK (hash) gana a miles de busquedas por la clave; con pocos, la busqueda
    IF (SELECT COUNT(*) FROM #conf WHERE tol_seg IS NOT NULL OR purgado = 1) >= 12
        INSERT INTO #agg
        SELECT c.inversor_num, COUNT(*), SUM(CASE WHEN l.seg_marcha > 0 THEN 1 ELSE 0 END), MAX(l.instante),
               SUM(CASE WHEN l.instante < c.ult THEN 1 ELSE 0 END), SUM(CASE WHEN l.instante < c.ult THEN CAST(l.seg_marcha AS BIGINT) ELSE 0 END),
               SUM(CASE WHEN l.instante < c.ult THEN CAST(l.arranques AS BIGINT) ELSE 0 END),
               SUM(CASE WHEN l.instante < c.ult THEN CAST(l.frec_prom_chz AS BIGINT) * l.seg_marcha END),
               SUM(CASE WHEN l.instante < c.ult AND l.frec_prom_chz IS NOT NULL THEN CAST(l.seg_marcha AS BIGINT) END),
               SUM(CASE WHEN l.instante < c.ult THEN CAST(l.frec_cambios AS BIGINT) ELSE 0 END),
               SUM(CASE WHEN l.instante < c.ult THEN CAST(ISNULL(l.energia_wh, 0) AS BIGINT) ELSE 0 END),
               MAX(l.corr_pico_arranque_ca), MAX(l.temp_motor_max_dc), MIN(l.equipo_num), MAX(l.equipo_num), MAX(l.sonda_id), MAX(l.origen),
               MAX(CASE WHEN l.instante = c.f THEN l.seg_marcha END),
               -- tramo completo (ancla incluida), solo ventanas con marcha: base de la parte purgada P
               SUM(CASE WHEN l.seg_marcha > 0 THEN CAST(l.seg_marcha AS BIGINT) ELSE 0 END), SUM(CASE WHEN l.seg_marcha > 0 THEN CAST(l.arranques AS BIGINT) ELSE 0 END),
               SUM(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_cambios AS BIGINT) ELSE 0 END), SUM(CASE WHEN l.seg_marcha > 0 THEN CAST(ISNULL(l.energia_wh, 0) AS BIGINT) ELSE 0 END)
        FROM #conf c
        JOIN red.LecturasInversor5Min l ON l.inversor_num = c.inversor_num AND l.instante >= c.f AND l.instante <= c.ult
        WHERE c.tol_seg IS NOT NULL OR c.purgado = 1
        GROUP BY c.inversor_num
        OPTION (HASH JOIN, MAXDOP 2);
    ELSE
        INSERT INTO #agg
        SELECT c.inversor_num, COUNT(*), SUM(CASE WHEN l.seg_marcha > 0 THEN 1 ELSE 0 END), MAX(l.instante),
               SUM(CASE WHEN l.instante < c.ult THEN 1 ELSE 0 END), SUM(CASE WHEN l.instante < c.ult THEN CAST(l.seg_marcha AS BIGINT) ELSE 0 END),
               SUM(CASE WHEN l.instante < c.ult THEN CAST(l.arranques AS BIGINT) ELSE 0 END),
               SUM(CASE WHEN l.instante < c.ult THEN CAST(l.frec_prom_chz AS BIGINT) * l.seg_marcha END),
               SUM(CASE WHEN l.instante < c.ult AND l.frec_prom_chz IS NOT NULL THEN CAST(l.seg_marcha AS BIGINT) END),
               SUM(CASE WHEN l.instante < c.ult THEN CAST(l.frec_cambios AS BIGINT) ELSE 0 END),
               SUM(CASE WHEN l.instante < c.ult THEN CAST(ISNULL(l.energia_wh, 0) AS BIGINT) ELSE 0 END),
               MAX(l.corr_pico_arranque_ca), MAX(l.temp_motor_max_dc), MIN(l.equipo_num), MAX(l.equipo_num), MAX(l.sonda_id), MAX(l.origen),
               MAX(CASE WHEN l.instante = c.f THEN l.seg_marcha END),
               -- tramo completo (ancla incluida), solo ventanas con marcha: base de la parte purgada P
               SUM(CASE WHEN l.seg_marcha > 0 THEN CAST(l.seg_marcha AS BIGINT) ELSE 0 END), SUM(CASE WHEN l.seg_marcha > 0 THEN CAST(l.arranques AS BIGINT) ELSE 0 END),
               SUM(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_cambios AS BIGINT) ELSE 0 END), SUM(CASE WHEN l.seg_marcha > 0 THEN CAST(ISNULL(l.energia_wh, 0) AS BIGINT) ELSE 0 END)
        FROM #conf c
        JOIN red.LecturasInversor5Min l ON l.inversor_num = c.inversor_num AND l.instante >= c.f AND l.instante <= c.ult
        WHERE c.tol_seg IS NOT NULL OR c.purgado = 1
        GROUP BY c.inversor_num
        OPTION (MAXDOP 2);

    -- Parte borrada P de la sesion purgada = acumulado guardado - detalle disponible del tramo (nunca negativo). Guardado = P + disponible en cada corrida.
    UPDATE c SET pseg = CASE WHEN ISNULL(c.s_seg, 0) > a.seg_all THEN ISNULL(c.s_seg, 0) - a.seg_all ELSE 0 END,
                 parr = CASE WHEN ISNULL(c.s_arr, 0) > a.arr_all THEN ISNULL(c.s_arr, 0) - a.arr_all ELSE 0 END,
                 pfcamb = CASE WHEN ISNULL(c.s_fcamb, 0) > a.fcamb_all THEN ISNULL(c.s_fcamb, 0) - a.fcamb_all ELSE 0 END,
                 pwh = CASE WHEN CAST(ISNULL(c.s_kwh, 0) * 1000 AS BIGINT) > a.wh_all THEN CAST(ISNULL(c.s_kwh, 0) * 1000 AS BIGINT) - a.wh_all ELSE 0 END
    FROM #conf c JOIN #agg a ON a.inversor_num = c.inversor_num
    WHERE c.purgado = 1;

    -- Mayor hueco entre ventanas del tramo (solo la columna instante, por el indice del punto; el unico LAG que queda)
    CREATE TABLE #gap (inversor_num SMALLINT NOT NULL PRIMARY KEY, maxgap INT NULL);
    INSERT INTO #gap (inversor_num, maxgap)
    SELECT q.inversor_num, MAX(DATEDIFF(SECOND, q.prev_i, q.instante))
    FROM (SELECT c.inversor_num, l.instante, LAG(l.instante) OVER (PARTITION BY c.inversor_num ORDER BY l.instante) AS prev_i
          FROM #conf c
          JOIN red.LecturasInversor5Min l ON l.inversor_num = c.inversor_num AND l.instante >= c.f AND l.instante <= c.ult
          WHERE c.tol_seg IS NOT NULL) q
    GROUP BY q.inversor_num
    OPTION (MAXDOP 2);

    -- Racha continua: todas con marcha, la ultima existe, un solo equipo, sin hueco mayor que la tolerancia (si no, camino completo)
    UPDATE c SET ok = 1
    FROM #conf c
    JOIN #agg a ON a.inversor_num = c.inversor_num
    JOIN #gap g ON g.inversor_num = c.inversor_num
    WHERE c.tol_seg IS NOT NULL AND a.n_all = a.n_pos AND a.ult_visto = c.ult AND a.seg_f IS NOT NULL
      AND ISNULL(a.eq_min, 0) = ISNULL(a.eq_max, 0)
      AND (g.maxgap IS NULL OR g.maxgap <= c.tol_seg);
    -- Por las ventanas solo van las lecturas desde la ultima (inclusive: ancla del LAG)
    UPDATE m SET lim = DATEADD(SECOND, -1, c.ult)
    FROM #lim m JOIN #conf c ON c.inversor_num = m.inversor_num AND c.ok = 1;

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
    JOIN red.LecturasInversor5Min l ON l.inversor_num = m.inversor_num AND l.instante > m.lim AND l.instante <= @hasta
    JOIN #pb p ON p.desde <= l.instante AND (p.hasta IS NULL OR l.instante < p.hasta)
    OPTION (MAXDOP 2);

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
    FROM z
    OPTION (MAXDOP 2);

    -- Rachas
    CREATE TABLE #rr (inversor_num SMALLINT NOT NULL, run INT NOT NULL, first_i DATETIME2(0) NOT NULL,
                      last_i DATETIME2(0) NOT NULL, n INT NOT NULL, seg_first SMALLINT NOT NULL, seg_last SMALLINT NOT NULL,
                      seg_total INT NOT NULL, arranques INT NOT NULL, pico SMALLINT NULL, frec_prom SMALLINT NULL, frec_cambios INT NOT NULL,
                      kwh DECIMAL(10, 3) NOT NULL, tmax SMALLINT NULL, equipo_num SMALLINT NULL, sonda_id SMALLINT NULL,
                      origen TINYINT NOT NULL, falla_ult BIT NOT NULL,
                      inicio DATETIME2(0) NULL, fin DATETIME2(0) NULL, cierre VARCHAR(12) NULL, sig_i DATETIME2(0) NULL,
                      sesion_abierta BIGINT NULL, num BIGINT NULL, den BIGINT NULL, wh BIGINT NOT NULL DEFAULT 0,
                      purg BIT NOT NULL DEFAULT 0, ini_ses DATETIME2(0) NULL, reinicio BIT NOT NULL DEFAULT 0, PRIMARY KEY (inversor_num, run));
    INSERT INTO #rr (inversor_num, run, first_i, last_i, n, seg_first, seg_last, seg_total, arranques, pico, frec_prom,
                     frec_cambios, kwh, tmax, equipo_num, sonda_id, origen, falla_ult, num, den, wh)
    SELECT m.inversor_num, m.run, MIN(m.instante), MAX(m.instante), COUNT(*),
           MAX(CASE WHEN m.rn_asc = 1 THEN m.seg END), MAX(CASE WHEN m.rn_desc = 1 THEN m.seg END),
           SUM(CAST(m.seg AS INT)), SUM(CAST(m.arranques AS INT)), MAX(m.pico),
           CAST(SUM(CAST(m.frec_prom AS BIGINT) * m.seg) / NULLIF(SUM(CASE WHEN m.frec_prom IS NOT NULL THEN CAST(m.seg AS BIGINT) END), 0) AS SMALLINT),
           SUM(CAST(m.frec_cambios AS INT)), CAST(SUM(CAST(ISNULL(m.energia_wh, 0) AS DECIMAL(18, 3))) / 1000.0 AS DECIMAL(10, 3)),
           MAX(m.tmax), MAX(m.equipo_num), MAX(m.sonda_id), MAX(m.origen),
           MAX(CASE WHEN m.rn_desc = 1 AND (ISNULL(m.falla_codigo, 0) > 0 OR ISNULL(m.falla_bits, 0) > 0) THEN 1 ELSE 0 END),
           SUM(CAST(m.frec_prom AS BIGINT) * m.seg), SUM(CASE WHEN m.frec_prom IS NOT NULL THEN CAST(m.seg AS BIGINT) END),
           SUM(CAST(ISNULL(m.energia_wh, 0) AS BIGINT))
    FROM #m m
    GROUP BY m.inversor_num, m.run
    OPTION (MAXDOP 2);

    -- Racha que contiene el ancla (su primera ventana = ultima_lectura confirmada) + tramo confirmado agregado: n, primera ventana y su seg son los
    -- de la racha completa (la regla n = 1 depende de eso); ultima ventana y falla_ult salen de la ultima lectura real
    UPDATE r SET first_i = c.f, n = r.n + a.n_ex, seg_first = a.seg_f, seg_total = r.seg_total + CAST(a.seg_ex AS INT),
                 arranques = r.arranques + CAST(a.arr_ex AS INT), frec_cambios = r.frec_cambios + CAST(a.fcamb_ex AS INT),
                 num = CASE WHEN r.num IS NULL AND a.num_ex IS NULL THEN NULL ELSE ISNULL(r.num, 0) + ISNULL(a.num_ex, 0) END,
                 den = CASE WHEN r.den IS NULL AND a.den_ex IS NULL THEN NULL ELSE ISNULL(r.den, 0) + ISNULL(a.den_ex, 0) END,
                 wh = r.wh + a.wh_ex,
                 pico = (SELECT MAX(v) FROM (VALUES (r.pico), (a.pico)) t(v)),
                 tmax = (SELECT MAX(v) FROM (VALUES (r.tmax), (a.tmax)) t(v)),
                 equipo_num = (SELECT MAX(v) FROM (VALUES (r.equipo_num), (a.eq_max)) t(v)),
                 sonda_id = (SELECT MAX(v) FROM (VALUES (r.sonda_id), (a.sonda_id)) t(v)),
                 origen = CASE WHEN a.origen > r.origen THEN a.origen ELSE r.origen END
    FROM #rr r
    JOIN #conf c ON c.inversor_num = r.inversor_num AND c.ok = 1
    JOIN #agg a ON a.inversor_num = r.inversor_num
    WHERE r.run = 1 AND r.first_i = c.ult;
    UPDATE r SET frec_prom = CAST(r.num / NULLIF(r.den, 0) AS SMALLINT),
                 kwh = CAST(CAST(r.wh AS DECIMAL(18, 3)) / 1000.0 AS DECIMAL(10, 3))
    FROM #rr r
    JOIN #conf c ON c.inversor_num = r.inversor_num AND c.ok = 1
    WHERE r.run = 1 AND r.first_i = c.f;

    -- Sesion purgada (camino rapido o completo): la racha que empieza en la primera lectura que queda suma la parte borrada P y conserva el inicio de la sesion.
    -- frec_prom sale solo del detalle disponible (num/den): mezclar lo guardado lo dejaria congelado al truncar.
    UPDATE r SET purg = 1, ini_ses = c.inicio, seg_total = r.seg_total + CAST(c.pseg AS INT), arranques = r.arranques + CAST(c.parr AS INT),
                 frec_cambios = r.frec_cambios + CAST(c.pfcamb AS INT), wh = r.wh + c.pwh,
                 kwh = CAST(CAST(r.wh + c.pwh AS DECIMAL(18, 3)) / 1000.0 AS DECIMAL(10, 3)),
                 pico = (SELECT MAX(v) FROM (VALUES (r.pico), (c.s_pico)) t(v)),
                 tmax = (SELECT MAX(v) FROM (VALUES (r.tmax), (c.s_tmax)) t(v))
    FROM #rr r
    JOIN #conf c ON c.inversor_num = r.inversor_num AND c.purgado = 1
    WHERE r.first_i = c.f AND r.run = (SELECT MIN(r2.run) FROM #rr r2 WHERE r2.inversor_num = r.inversor_num);

    -- La regla n = 1 no vale para la sesion purgada: n = 1 en lo disponible no es un encendido de una ventana
    UPDATE r SET inicio = CASE WHEN r.purg = 1 THEN r.ini_ses
                               WHEN r.n = 1 THEN DATEADD(SECOND, -300, r.first_i) ELSE DATEADD(SECOND, -r.seg_first, r.first_i) END
    FROM #rr r;
    UPDATE r SET fin = CASE WHEN r.purg = 1 THEN DATEADD(SECOND, r.seg_last - 300, r.last_i)
                            WHEN r.n = 1 THEN DATEADD(SECOND, r.seg_first, r.inicio) ELSE DATEADD(SECOND, r.seg_last - 300, r.last_i) END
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

    -- Un silencio dentro de una interrupcion de energia es CORTE (red.EventosRed tipo ENERGIA)
    UPDATE r SET cierre = 'CORTE'
    FROM #rr r
    JOIN red.Inversores t ON t.inversor_num = r.inversor_num
    JOIN red.Cajas c ON c.caja_num = t.caja_num
    WHERE r.cierre = 'SIN_SENAL'
      AND EXISTS (SELECT 1 FROM red.EventosRed i
                  WHERE i.tipo = 'ENERGIA' AND i.clase IN ('ENERGIA_PLANTA', 'ENERGIA_CAJA')
                    AND i.inicio <= ISNULL(r.sig_i, @hasta) AND ISNULL(i.fin, '9999-12-31') >= r.last_i
                    AND (i.alcance = 'PLANTA' OR i.caja_num = c.caja_num OR i.sistema_id = c.sistema_id));

    -- Sesion abierta del inversor que esta racha continua (la primera racha que contiene su inicio)
    UPDATE r SET sesion_abierta = s.sesion_id
    FROM #rr r
    JOIN bandeja.SesionesMarcha s ON s.inversor_num = r.inversor_num AND s.fin IS NULL
    WHERE r.first_i >= s.inicio AND DATEADD(SECOND, -300, r.first_i) <= s.inicio
      AND r.run = (SELECT MIN(r2.run) FROM #rr r2 WHERE r2.inversor_num = r.inversor_num);

    -- Sesion purgada: la continua la racha que empieza en la primera lectura que queda
    UPDATE r SET sesion_abierta = c.sesion_id
    FROM #rr r
    JOIN #conf c ON c.inversor_num = r.inversor_num AND c.purgado = 1 AND r.first_i = c.f
    WHERE r.sesion_abierta IS NULL AND NOT EXISTS (SELECT 1 FROM #rr q WHERE q.sesion_abierta = c.sesion_id);

    -- Respaldo (p. ej. lectura tardia al comienzo del tramo): la primera racha que se solape con la sesion la continua y la sesion toma su inicio
    UPDATE r SET sesion_abierta = s.sesion_id, reinicio = 1
    FROM #rr r
    JOIN bandeja.SesionesMarcha s ON s.inversor_num = r.inversor_num AND s.fin IS NULL
    WHERE r.sesion_abierta IS NULL AND NOT EXISTS (SELECT 1 FROM #rr q WHERE q.sesion_abierta = s.sesion_id)
      AND r.first_i <= s.ultima_lectura AND r.last_i >= s.inicio
      AND NOT EXISTS (SELECT 1 FROM bandeja.SesionesMarcha x WHERE x.inversor_num = s.inversor_num AND x.sesion_id <> s.sesion_id AND x.inicio = r.inicio)
      AND r.run = (SELECT MIN(r2.run) FROM #rr r2 WHERE r2.inversor_num = r.inversor_num AND r2.sesion_abierta IS NULL
                   AND r2.first_i <= s.ultima_lectura AND r2.last_i >= s.inicio);

    -- Sesiones abiertas que ninguna racha continua: se cierran por falta de senal
    UPDATE s SET fin = DATEADD(SECOND, 0, s.ultima_lectura), fin_motivo = 'SIN_SENAL',
                 estado = CASE WHEN s.equipo_num IS NOT NULL THEN 'ASIGNADA' ELSE 'HUERFANA' END
    FROM bandeja.SesionesMarcha s
    WHERE s.fin IS NULL AND s.inversor_num IN (SELECT inversor_num FROM #lim)
      AND NOT EXISTS (SELECT 1 FROM #rr r WHERE r.sesion_abierta = s.sesion_id)
      AND (NOT EXISTS (SELECT 1 FROM red.LecturasInversor5Min l WHERE l.inversor_num = s.inversor_num AND l.instante > s.ultima_lectura AND l.instante <= @hasta AND l.seg_marcha > 0)
           OR EXISTS (SELECT 1 FROM #rr r WHERE r.inversor_num = s.inversor_num AND r.first_i > s.ultima_lectura));
    SET @cerradas += @@ROWCOUNT;

    -- Actualizar las sesiones abiertas que continuan
    UPDATE s SET inicio = CASE WHEN r.reinicio = 1 THEN r.inicio ELSE s.inicio END,
                 ultima_lectura = r.last_i, seg_marcha = r.seg_total, kwh = r.kwh, arranques = CAST(CASE WHEN r.arranques > 32767 THEN 32767 ELSE r.arranques END AS SMALLINT),
                 arranque_pico_ca = r.pico, frec_prom_chz = r.frec_prom, frec_cambios = CAST(CASE WHEN r.frec_cambios > 32767 THEN 32767 ELSE r.frec_cambios END AS SMALLINT),
                 temp_motor_max_dc = r.tmax,
                 equipo_num = ISNULL(s.equipo_num, r.equipo_num),
                 fin = CASE WHEN r.cierre IS NULL THEN NULL ELSE r.fin END,
                 fin_motivo = r.cierre,
                 estado = CASE WHEN r.cierre IS NULL THEN 'ABIERTA'
                               WHEN ISNULL(s.equipo_num, r.equipo_num) IS NOT NULL THEN 'ASIGNADA' ELSE 'HUERFANA' END
    FROM bandeja.SesionesMarcha s
    JOIN #rr r ON r.sesion_abierta = s.sesion_id;
    SET @actualizadas = @@ROWCOUNT;
    SET @cerradas += (SELECT COUNT(*) FROM #rr WHERE sesion_abierta IS NOT NULL AND cierre IS NOT NULL);

    -- Sesiones nuevas
    INSERT INTO bandeja.SesionesMarcha (inversor_num, motor_id, inicio, fin, ultima_lectura, estado, equipo_num, sonda_id, seg_marcha, kwh,
                                   arranques, arranque_pico_ca, frec_prom_chz, frec_cambios, temp_motor_max_dc, rol_cero, fin_motivo, origen)
    SELECT r.inversor_num, mo.motor_id, r.inicio, CASE WHEN r.cierre IS NULL THEN NULL ELSE r.fin END, r.last_i,
           CASE WHEN r.cierre IS NULL THEN 'ABIERTA' WHEN r.equipo_num IS NOT NULL THEN 'ASIGNADA' ELSE 'HUERFANA' END,
           r.equipo_num, COALESCE(sd.sonda_id, r.sonda_id), r.seg_total, r.kwh,
           CAST(CASE WHEN r.arranques > 32767 THEN 32767 ELSE r.arranques END AS SMALLINT), r.pico, r.frec_prom,
           CAST(CASE WHEN r.frec_cambios > 32767 THEN 32767 ELSE r.frec_cambios END AS SMALLINT), r.tmax,
           CASE fm.codigo WHEN 'BOMBA' THEN 'BOMBA' WHEN 'AGITADOR' THEN 'AGITADOR' END, r.cierre,
           CASE WHEN r.origen = 2 THEN 'MINADO' ELSE 'CAPTURA' END
    FROM #rr r
    OUTER APPLY (SELECT TOP (1) m.motor_id FROM planta.MovimientosEquipo m
                 WHERE m.inversor_num = r.inversor_num AND m.equipo_num = r.equipo_num AND m.motor_id IS NOT NULL
                   AND m.desde <= r.inicio AND (m.hasta IS NULL OR m.hasta > r.inicio)
                 ORDER BY m.desde DESC) mv
    LEFT JOIN mantenimiento.Motores mo ON mo.motor_id = mv.motor_id
    LEFT JOIN planta.Equipos eqm ON eqm.equipo_num = r.equipo_num
    LEFT JOIN mantenimiento.FuncionesMotor fm ON fm.tipo_equipo_num = eqm.tipo_equipo_num AND fm.funcion_motor_id = mo.funcion_motor_id
    OUTER APPLY (SELECT TOP (1) a.sonda_id FROM planta.AsignacionesEquipo a
                 WHERE a.objeto = 'sonda' AND a.equipo_num = r.equipo_num AND a.funcion_motor_id = mo.funcion_motor_id
                   AND a.desde <= r.inicio AND (a.hasta IS NULL OR a.hasta > r.inicio)
                 ORDER BY a.desde DESC) sd
    WHERE r.sesion_abierta IS NULL
      AND NOT EXISTS (SELECT 1 FROM bandeja.SesionesMarcha x WHERE x.inversor_num = r.inversor_num AND x.inicio = r.inicio);
    SET @nuevas = @@ROWCOUNT;
    SET @huerfanas = (SELECT COUNT(*) FROM #rr r WHERE r.sesion_abierta IS NULL AND r.cierre IS NOT NULL AND r.equipo_num IS NULL
                      AND EXISTS (SELECT 1 FROM bandeja.SesionesMarcha x WHERE x.inversor_num = r.inversor_num AND x.inicio = r.inicio AND x.estado = 'HUERFANA'));
    SET @cerradas += (SELECT COUNT(*) FROM #rr WHERE sesion_abierta IS NULL AND cierre IS NOT NULL);

    COMMIT TRANSACTION;

    SELECT @nuevas AS nuevas, @actualizadas AS actualizadas, @cerradas AS cerradas,
           (SELECT COUNT(*) FROM bandeja.SesionesMarcha WHERE fin IS NULL) AS abiertas,
           @huerfanas AS huerfanas_nuevas, @por_historial AS asignadas_por_historial;
END
GO
