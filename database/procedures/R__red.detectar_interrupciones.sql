SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- CAMBIOS 14/12 rendimiento: el corte por sistema (modo demo) busca la ultima lectura por inversor y por caja con TOP (1) sobre los indices (antes MAX sobre todo el rango, ~1 s); mismo valor.
-- ============================================================
-- R__red.detectar_interrupciones.sql   (F07, esquema nuevo v2; requiere V050, V052, V053, red.LecturasNodo5Min)
-- ESCRITA, SIN APLICAR. Version v2 de dbo.sp_vx_interrupciones_revisar: deriva de red.LecturasNodo5Min (y red.LecturasInversor5Min) las interrupciones de
-- energia y red y los bajones de tension, ahora filas de red.EventosRed (tipo ENERGIA y tipo TENSION). Incremental e idempotente.
-- FIRMA: igual (@desde, @hasta, @planta_nuevas OUTPUT, @silencioso). Devuelve: interrupciones_nuevas, interrupciones_cerradas, planta_nuevas, bajones_nuevos.
-- Misma logica (huecos de nodo, lecturas recuperadas, caida de planta por islas, CAJA/NODO, GUARDAMOTOR_RIEL, bajones agrupados). Cambios de esquema:
--   nodo = caja (nodo_num -> caja_num; AsignacionNodoCaja y Nodos ya no existen); Lineas -> Sistemas; Puntos -> Inversores (inversor_num);
--   InterrupcionesEnergiaRed -> red.EventosRed tipo ENERGIA (alcance PLANTA / SISTEMA / CAJA / NODO; el CHECK exige caja_num en CAJA y NODO);
--   EventosTension -> red.EventosRed tipo TENSION (alcance INVERSOR / CAJA / SISTEMA / PLANTA; antes PUNTO / CAJA / LINEA / PLANTA);
--   guardamotor_riel -> red.Cajas.riel (SUPUESTO por el nombre; comprobar); CodigosFallaInversor -> red.CodigosFallaInversor;
--   planta por defecto = la de menor planta_num (planta.Plantas no tiene creado_en); duracion_min NO es calculada en v2: se escribe aqui (y al cerrar).
--   Parametros: sistema.Parametros con la misma precedencia (NODO > GLOBAL) y en el instante de cada ventana; si no hay fila vigente se usa la mas reciente.
-- Modo demo (parametro MODO_DEMO_SIN_SELLO = 1): cada sistema se evalua solo hasta su corte; modo 0: sin recorte.
-- DUDA DE DISENO: la marca INTERRUPCIONES_REVISADO_HASTA se escribe con UPDATE directo de la fila abierta de sistema.Parametros (el trigger
--   TR_v2_Parametros_no_alterar lo permite solo en modo demo). Ver la misma duda en bandeja.detectar_cambios_estado.
-- ============================================================
CREATE OR ALTER PROCEDURE red.detectar_interrupciones
    @desde         DATETIME2(0) = NULL,
    @hasta         DATETIME2(0) = NULL,
    @planta_nuevas INT          = NULL OUTPUT,
    @silencioso    BIT          = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @nuevas INT = 0, @cerradas INT = 0, @bajones INT = 0;
    SET @planta_nuevas = 0;

    IF @hasta IS NULL SET @hasta = (SELECT MAX(instante) FROM red.LecturasNodo5Min);
    IF @hasta IS NULL
    BEGIN
        IF @silencioso = 0 SELECT 0 AS interrupciones_nuevas, 0 AS interrupciones_cerradas, 0 AS planta_nuevas, 0 AS bajones_nuevos;
        RETURN;
    END

    -- Parametros (variables de tabla: sin problema de intercalacion de tempdb)
    DECLARE @t0 DATETIME2(3) = SYSUTCDATETIME();
    DECLARE @pp TABLE (clave VARCHAR(80) NOT NULL, ambito VARCHAR(16) NOT NULL, ambito_id VARCHAR(40) NULL, valor NVARCHAR(2000) NOT NULL,
                       desde DATETIME2(3) NOT NULL, hasta DATETIME2(3) NULL);
    INSERT INTO @pp (clave, ambito, ambito_id, valor, desde, hasta)
    SELECT p.clave, p.ambito, p.ambito_id, p.valor, p.vigente_desde, p.vigente_hasta
    FROM sistema.Parametros p
    WHERE p.clave IN ('SENAL_HUECO_INTERVALOS', 'INTERVALO_REGISTRO_MIN', 'INTERVALO_ENVIO_MIN', 'SENAL_TOTAL_PCT', 'TENSION_BUS_DC_MIN_PCT')
      AND p.ambito IN ('GLOBAL', 'NODO');
    DECLARE @marca DATETIME2(0) = TRY_CAST((SELECT TOP (1) p.valor FROM sistema.Parametros p
                                            WHERE p.clave = 'INTERRUPCIONES_REVISADO_HASTA' AND p.ambito = 'GLOBAL' AND p.ambito_id IS NULL
                                              AND p.vigente_desde <= @t0 AND (p.vigente_hasta IS NULL OR p.vigente_hasta > @t0) ORDER BY p.vigente_desde DESC) AS DATETIME2(0));
    DECLARE @demo BIT = CASE WHEN EXISTS (SELECT 1 FROM sistema.Parametros p WHERE p.clave = 'MODO_DEMO_SIN_SELLO' AND p.ambito = 'GLOBAL' AND p.ambito_id IS NULL
                                          AND p.valor = N'1' AND p.vigente_desde <= @t0 AND (p.vigente_hasta IS NULL OR p.vigente_hasta > @t0)) THEN 1 ELSE 0 END;

    -- Desde donde revisar: la marca de la ultima revision menos 1 dia; nunca despues de una interrupcion abierta
    DECLARE @ini DATETIME2(0) = COALESCE(@desde, DATEADD(DAY, -1, @marca), '0001-01-02');  -- (no '0001-01-01': luego se le resta 1 dia)
    DECLARE @abierta DATETIME2(0) = (SELECT MIN(CAST(inicio AS DATETIME2(0))) FROM red.EventosRed WHERE tipo = 'ENERGIA' AND fin IS NULL);
    IF @desde IS NULL AND @abierta IS NOT NULL AND @abierta < @ini SET @ini = DATEADD(DAY, -1, @abierta);
    IF @ini > @hasta SET @ini = @hasta;

    BEGIN TRANSACTION;
    DECLARE @lock INT;
    EXEC @lock = sp_getapplock @Resource = 'vx_interrupciones', @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 20000;
    IF @lock < 0
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50409, N'OCUPADO: otra revision de interrupciones esta en curso.', 1;
    END

    DECLARE @pct_total DECIMAL(9, 2) = ISNULL(TRY_CAST((SELECT TOP (1) q.valor FROM @pp q WHERE q.clave = 'SENAL_TOTAL_PCT' AND q.ambito = 'GLOBAL'
                                                        ORDER BY CASE WHEN q.desde <= @hasta AND (q.hasta IS NULL OR q.hasta > @hasta) THEN 0 ELSE 1 END, q.desde DESC) AS DECIMAL(9, 2)), 90);
    DECLARE @planta_def TINYINT = (SELECT TOP (1) planta_num FROM planta.Plantas ORDER BY planta_num);

    -- Corte por sistema (modo demo = 1: ultima lectura de sus inversores o cajas; con modo 0 todos '9999-12-31' = sin recorte)
    DECLARE @corte TABLE (sistema_id SMALLINT NOT NULL PRIMARY KEY, corte DATETIME2(0) NOT NULL);
    IF @demo = 1
        INSERT INTO @corte (sistema_id, corte)
        SELECT s.sistema_id,
               ISNULL((SELECT MAX(z.i) FROM (SELECT MAX(m.i) AS i      -- ultima lectura por inversor / por caja con busqueda en IX_LectInv5_inversor / IX_LectNodo5_caja_instante
                                             FROM red.Inversores iv
                                             JOIN red.Cajas c ON c.caja_num = iv.caja_num
                                             CROSS APPLY (SELECT TOP (1) li.instante AS i FROM red.LecturasInversor5Min li
                                                          WHERE li.inversor_num = iv.inversor_num ORDER BY li.instante DESC) m
                                             WHERE c.sistema_id = s.sistema_id
                                             UNION ALL
                                             SELECT MAX(m.i)
                                             FROM red.Cajas c
                                             CROSS APPLY (SELECT TOP (1) n.instante AS i FROM red.LecturasNodo5Min n
                                                          WHERE n.caja_num = c.caja_num ORDER BY n.instante DESC) m
                                             WHERE c.sistema_id = s.sistema_id) z), '0001-01-01')
        FROM planta.Sistemas s;
    ELSE
        INSERT INTO @corte (sistema_id, corte) SELECT s.sistema_id, '9999-12-31' FROM planta.Sistemas s;

    -- ---------- Ventanas de nodo (= caja) del rango, con la anterior ----------
    CREATE TABLE #nw (caja_num SMALLINT NOT NULL, instante DATETIME2(0) NOT NULL, recibido DATETIME2(0) NULL, causa_reinicio TINYINT NULL,
                      uptime_s INT NULL, prev_i DATETIME2(0) NULL, PRIMARY KEY (caja_num, instante));
    INSERT INTO #nw (caja_num, instante, recibido, causa_reinicio, uptime_s, prev_i)
    SELECT caja_num, instante, recibido_en, causa_reinicio, uptime_s, LAG(instante) OVER (PARTITION BY caja_num ORDER BY instante)
    FROM red.LecturasNodo5Min
    WHERE instante >= DATEADD(DAY, -1, @ini) AND instante <= @hasta;   -- se conserva el dia previo para la ventana anterior
    -- Corte de cada nodo = el del sistema de su caja (sin sistema: sin recorte)
    CREATE TABLE #nc (caja_num SMALLINT NOT NULL PRIMARY KEY, corte DATETIME2(0) NOT NULL);
    INSERT INTO #nc (caja_num, corte)
    SELECT w.caja_num, ISNULL(MAX(k.corte), '9999-12-31')
    FROM (SELECT DISTINCT caja_num FROM #nw) w
    LEFT JOIN red.Cajas cj ON cj.caja_num = w.caja_num
    LEFT JOIN @corte k ON k.sistema_id = cj.sistema_id
    GROUP BY w.caja_num;

    -- ---------- Huecos y lecturas recuperadas ----------
    CREATE TABLE #h (id INT IDENTITY(1, 1) PRIMARY KEY, tipo CHAR(4) COLLATE DATABASE_DEFAULT NOT NULL, caja_num SMALLINT NOT NULL, inicio DATETIME2(0) NOT NULL,
                     fin DATETIME2(0) NULL, causa_reinicio TINYINT NULL, recuperadas INT NOT NULL DEFAULT 0, en_planta BIT NOT NULL DEFAULT 0);
    -- huecos entre ventanas (el fin es la primera ventana despues del hueco)
    INSERT INTO #h (tipo, caja_num, inicio, fin, causa_reinicio)
    SELECT 'GAP ', w.caja_num, w.prev_i, w.instante, w.causa_reinicio
    FROM #nw w
    OUTER APPLY (SELECT TOP (1) TRY_CAST(q.valor AS INT) AS v FROM @pp q WHERE q.clave = 'SENAL_HUECO_INTERVALOS' AND q.ambito = 'GLOBAL'
                 ORDER BY CASE WHEN q.desde <= w.prev_i AND (q.hasta IS NULL OR q.hasta > w.prev_i) THEN 0 ELSE 1 END, q.desde DESC) sh
    OUTER APPLY (SELECT TOP (1) TRY_CAST(q.valor AS INT) AS v FROM @pp q WHERE q.clave = 'INTERVALO_REGISTRO_MIN' AND q.ambito = 'GLOBAL'
                 ORDER BY CASE WHEN q.desde <= w.prev_i AND (q.hasta IS NULL OR q.hasta > w.prev_i) THEN 0 ELSE 1 END, q.desde DESC) ir
    WHERE w.prev_i IS NOT NULL AND w.instante >= @ini AND DATEDIFF(MINUTE, w.prev_i, w.instante) > 5
      AND DATEDIFF(MINUTE, w.prev_i, w.instante) > ISNULL(sh.v, 2) * ISNULL(ir.v, 5);
    -- nodos que callan hasta la ultima ventana (hueco abierto)
    INSERT INTO #h (tipo, caja_num, inicio, fin, causa_reinicio)
    SELECT 'GAP ', u.caja_num, u.instante, NULL, NULL
    FROM (SELECT caja_num, MAX(instante) AS instante FROM #nw GROUP BY caja_num) u
    JOIN #nc nc ON nc.caja_num = u.caja_num
    OUTER APPLY (SELECT TOP (1) TRY_CAST(q.valor AS INT) AS v FROM @pp q WHERE q.clave = 'SENAL_HUECO_INTERVALOS' AND q.ambito = 'GLOBAL'
                 ORDER BY CASE WHEN q.desde <= u.instante AND (q.hasta IS NULL OR q.hasta > u.instante) THEN 0 ELSE 1 END, q.desde DESC) sh
    OUTER APPLY (SELECT TOP (1) TRY_CAST(q.valor AS INT) AS v FROM @pp q WHERE q.clave = 'INTERVALO_REGISTRO_MIN' AND q.ambito = 'GLOBAL'
                 ORDER BY CASE WHEN q.desde <= u.instante AND (q.hasta IS NULL OR q.hasta > u.instante) THEN 0 ELSE 1 END, q.desde DESC) ir
    OUTER APPLY (SELECT TOP (1) TRY_CAST(q.valor AS INT) AS v FROM @pp q
                 WHERE q.clave = 'INTERVALO_ENVIO_MIN' AND ((q.ambito = 'NODO' AND q.ambito_id = CAST(u.caja_num AS VARCHAR(40))) OR q.ambito = 'GLOBAL')
                 ORDER BY CASE WHEN q.desde <= u.instante AND (q.hasta IS NULL OR q.hasta > u.instante) THEN 0 ELSE 1 END,
                          CASE WHEN q.ambito = 'NODO' THEN 0 ELSE 1 END, q.desde DESC) ie
    WHERE DATEDIFF(MINUTE, u.instante, CASE WHEN nc.corte < @hasta THEN nc.corte ELSE @hasta END) >
          ISNULL(sh.v, 2) * ISNULL(ie.v, ISNULL(ir.v, 5));
    -- ventanas recuperadas (llegaron tarde), agrupadas por lote (nodo, recibido_en)
    INSERT INTO #h (tipo, caja_num, inicio, fin, recuperadas)
    SELECT 'LATE', t.caja_num, MIN(t.instante), t.recibido, COUNT(*)
    FROM (SELECT w.caja_num, w.instante, w.recibido
          FROM #nw w
          OUTER APPLY (SELECT TOP (1) TRY_CAST(q.valor AS INT) AS v FROM @pp q WHERE q.clave = 'SENAL_HUECO_INTERVALOS' AND q.ambito = 'GLOBAL'
                       ORDER BY CASE WHEN q.desde <= w.instante AND (q.hasta IS NULL OR q.hasta > w.instante) THEN 0 ELSE 1 END, q.desde DESC) sh
          OUTER APPLY (SELECT TOP (1) TRY_CAST(q.valor AS INT) AS v FROM @pp q
                       WHERE q.clave = 'INTERVALO_ENVIO_MIN' AND ((q.ambito = 'NODO' AND q.ambito_id = CAST(w.caja_num AS VARCHAR(40))) OR q.ambito = 'GLOBAL')
                       ORDER BY CASE WHEN q.desde <= w.instante AND (q.hasta IS NULL OR q.hasta > w.instante) THEN 0 ELSE 1 END,
                                CASE WHEN q.ambito = 'NODO' THEN 0 ELSE 1 END, q.desde DESC) ie
          WHERE w.instante >= @ini AND DATEDIFF(MINUTE, w.instante, w.recibido) > 10
            AND DATEDIFF(MINUTE, w.instante, w.recibido) >
                ISNULL(sh.v, 2) * (CASE WHEN ISNULL(ie.v, 5) > 5 THEN ISNULL(ie.v, 5) ELSE 5 END)) t
    GROUP BY t.caja_num, t.recibido;

    -- ---------- Caida de toda la planta: islas de huecos que se solapan ----------
    CREATE TABLE #isla (id INT NOT NULL PRIMARY KEY, tipo CHAR(4) COLLATE DATABASE_DEFAULT NOT NULL, isla INT NOT NULL);
    ;WITH o AS (
        SELECT id, tipo, inicio, ISNULL(fin, '9999-12-31') AS fin,
               MAX(ISNULL(fin, '9999-12-31')) OVER (PARTITION BY tipo ORDER BY inicio, id ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING) AS tope
        FROM #h
    ), b AS (
        SELECT *, CASE WHEN tope IS NULL OR inicio > tope THEN 1 ELSE 0 END AS nueva FROM o
    )
    INSERT INTO #isla (id, tipo, isla)
    SELECT id, tipo, SUM(nueva) OVER (PARTITION BY tipo ORDER BY inicio, id ROWS UNBOUNDED PRECEDING) FROM b;

    CREATE TABLE #pl (tipo CHAR(4) COLLATE DATABASE_DEFAULT NOT NULL, isla INT NOT NULL, inicio DATETIME2(0) NOT NULL, fin DATETIME2(0) NULL, nodos INT NOT NULL,
                      recuperadas INT NOT NULL, causa_reinicio TINYINT NULL, planta_num TINYINT NOT NULL, activos INT NULL, PRIMARY KEY (tipo, isla));
    INSERT INTO #pl (tipo, isla, inicio, fin, nodos, recuperadas, causa_reinicio, planta_num)
    SELECT i.tipo, i.isla, MIN(h.inicio), CASE WHEN COUNT(h.fin) = COUNT(*) THEN MAX(h.fin) END, COUNT(DISTINCT h.caja_num), SUM(h.recuperadas),
           MIN(h.causa_reinicio), ISNULL(MIN(pl.planta_num), @planta_def)
    FROM #isla i
    JOIN #h h ON h.id = i.id
    OUTER APPLY (SELECT TOP (1) se.planta_num
                 FROM red.Cajas c
                 JOIN planta.Sistemas s ON s.sistema_id = c.sistema_id
                 JOIN planta.Secciones se ON se.seccion_id = s.seccion_id
                 WHERE c.caja_num = h.caja_num) pl
    GROUP BY i.tipo, i.isla;
    -- Nodos activos de cada isla: solo los de sistemas cuyo corte no ha pasado (con modo 0 son todos)
    UPDATE p SET activos = (SELECT COUNT(DISTINCT w.caja_num) FROM #nw w JOIN #nc c ON c.caja_num = w.caja_num WHERE c.corte >= p.inicio) FROM #pl p;
    DELETE FROM #pl WHERE NOT (activos >= 2 AND nodos * 100.0 / NULLIF(activos, 0) >= @pct_total);
    UPDATE h SET en_planta = 1 FROM #h h JOIN #isla i ON i.id = h.id JOIN #pl p ON p.tipo = i.tipo AND p.isla = i.isla;

    -- ---------- Escritura: planta ----------
    DECLARE @n INT, @antes_planta INT = (SELECT COUNT(*) FROM red.EventosRed WHERE tipo = 'ENERGIA' AND clase = 'ENERGIA_PLANTA');
    INSERT INTO red.EventosRed (tipo, alcance, clase, planta_num, inicio, fin, duracion_min, cajas_afectadas, inversores_en_marcha, lecturas_recuperadas, causa_reinicio, origen)
    SELECT 'ENERGIA', 'PLANTA', CASE WHEN p.tipo = 'LATE' THEN 'RED_TOTAL' ELSE 'ENERGIA_PLANTA' END, p.planta_num, p.inicio, p.fin,
           CASE WHEN p.fin IS NOT NULL THEN CAST(DATEDIFF(SECOND, p.inicio, p.fin) / 60.0 AS DECIMAL(10, 1)) END, p.nodos,
           (SELECT COUNT(DISTINCT l.inversor_num) FROM red.LecturasInversor5Min l WHERE l.instante = p.inicio AND l.seg_marcha > 0),
           p.recuperadas, p.causa_reinicio,
           ISNULL((SELECT MAX(CASE WHEN l.origen = 2 THEN 'MINADO' ELSE 'SISTEMA' END) FROM red.LecturasNodo5Min l WHERE l.instante = p.inicio), 'SISTEMA')
    FROM #pl p
    WHERE NOT EXISTS (SELECT 1 FROM red.EventosRed x WHERE x.tipo = 'ENERGIA' AND x.alcance = 'PLANTA' AND x.planta_num = p.planta_num AND x.inicio = p.inicio);
    SET @n = @@ROWCOUNT; SET @nuevas += @n;
    SET @planta_nuevas = (SELECT COUNT(*) FROM red.EventosRed WHERE tipo = 'ENERGIA' AND clase = 'ENERGIA_PLANTA') - @antes_planta;
    UPDATE x SET fin = p.fin, duracion_min = CAST(DATEDIFF(SECOND, x.inicio, p.fin) / 60.0 AS DECIMAL(10, 1)), cajas_afectadas = p.nodos, lecturas_recuperadas = p.recuperadas
    FROM red.EventosRed x
    JOIN #pl p ON x.tipo = 'ENERGIA' AND x.alcance = 'PLANTA' AND x.planta_num = p.planta_num AND x.inicio = p.inicio
    WHERE x.fin IS NULL AND p.fin IS NOT NULL;
    SET @cerradas += @@ROWCOUNT;

    -- ---------- Escritura: por nodo / caja (nodo = caja: las dos filas llevan caja_num) ----------
    CREATE TABLE #nd (id INT NOT NULL PRIMARY KEY, alcance VARCHAR(8) COLLATE DATABASE_DEFAULT NOT NULL, clase VARCHAR(14) COLLATE DATABASE_DEFAULT NOT NULL, planta_num TINYINT NOT NULL,
                      sistema_id SMALLINT NULL, caja_num SMALLINT NOT NULL, inicio DATETIME2(0) NOT NULL,
                      fin DATETIME2(0) NULL, recuperadas INT NOT NULL, causa_reinicio TINYINT NULL);
    INSERT INTO #nd (id, alcance, clase, planta_num, sistema_id, caja_num, inicio, fin, recuperadas, causa_reinicio)
    SELECT h.id,
           CASE WHEN h.tipo = 'LATE' THEN 'NODO'
                WHEN h.causa_reinicio IN (1, 9) AND vec.hay = 1 AND cj.caja_num IS NOT NULL THEN 'CAJA'
                ELSE 'NODO' END,
           CASE WHEN h.tipo = 'LATE' THEN 'RED_LOCAL'
                WHEN h.causa_reinicio IN (1, 9) AND vec.hay = 1 AND cj.caja_num IS NOT NULL THEN 'ENERGIA_CAJA'
                WHEN h.causa_reinicio IN (4, 5, 6, 7) THEN 'FALLA_NODO'
                ELSE 'SIN_DATOS' END,
           ISNULL(cj.planta_num, @planta_def), cj.sistema_id, h.caja_num, h.inicio, h.fin, h.recuperadas, h.causa_reinicio
    FROM #h h
    OUTER APPLY (SELECT TOP (1) c.caja_num, c.sistema_id, se.planta_num
                 FROM red.Cajas c
                 JOIN planta.Sistemas s ON s.sistema_id = c.sistema_id
                 JOIN planta.Secciones se ON se.seccion_id = s.seccion_id
                 WHERE c.caja_num = h.caja_num) cj
    OUTER APPLY (SELECT CASE WHEN EXISTS (SELECT 1 FROM red.LecturasNodo5Min v
                                          WHERE v.caja_num <> h.caja_num AND v.instante > h.inicio AND (h.fin IS NULL OR v.instante < h.fin))
                             THEN 1 ELSE 0 END AS hay) vec
    WHERE h.en_planta = 0;

    INSERT INTO red.EventosRed (tipo, alcance, clase, planta_num, sistema_id, caja_num, inicio, fin, duracion_min, cajas_afectadas, inversores_en_marcha,
                               lecturas_recuperadas, causa_reinicio, origen)
    SELECT 'ENERGIA', d.alcance, d.clase, d.planta_num, d.sistema_id, d.caja_num, d.inicio, d.fin,
           CASE WHEN d.fin IS NOT NULL THEN CAST(DATEDIFF(SECOND, d.inicio, d.fin) / 60.0 AS DECIMAL(10, 1)) END, 1,
           (SELECT COUNT(DISTINCT l.inversor_num) FROM red.LecturasInversor5Min l JOIN red.Inversores iv ON iv.inversor_num = l.inversor_num
            WHERE l.instante = d.inicio AND l.seg_marcha > 0 AND iv.caja_num = d.caja_num),
           d.recuperadas, d.causa_reinicio,
           ISNULL((SELECT MAX(CASE WHEN l.origen = 2 THEN 'MINADO' ELSE 'SISTEMA' END) FROM red.LecturasNodo5Min l WHERE l.caja_num = d.caja_num AND l.instante = d.inicio), 'SISTEMA')
    FROM #nd d
    WHERE NOT EXISTS (SELECT 1 FROM red.EventosRed x
                      WHERE x.tipo = 'ENERGIA' AND x.inicio = d.inicio AND x.alcance = d.alcance AND x.caja_num = d.caja_num);
    SET @nuevas += @@ROWCOUNT;
    UPDATE x SET fin = d.fin, duracion_min = CAST(DATEDIFF(SECOND, x.inicio, d.fin) / 60.0 AS DECIMAL(10, 1)), lecturas_recuperadas = d.recuperadas
    FROM red.EventosRed x
    JOIN #nd d ON x.tipo = 'ENERGIA' AND x.inicio = d.inicio AND x.alcance = d.alcance AND x.caja_num = d.caja_num
    WHERE x.fin IS NULL AND d.fin IS NOT NULL;
    SET @cerradas += @@ROWCOUNT;

    -- varias cajas del mismo riel (guardamotor) a la vez: causa sugerida GUARDAMOTOR_RIEL
    UPDATE x SET causa = 'GUARDAMOTOR_RIEL'
    FROM red.EventosRed x
    JOIN red.Cajas c ON c.caja_num = x.caja_num
    WHERE x.tipo = 'ENERGIA' AND x.alcance = 'CAJA' AND x.clase = 'ENERGIA_CAJA' AND x.causa IS NULL AND x.clasificado_por IS NULL AND x.inicio >= @ini
      AND c.riel IS NOT NULL
      AND EXISTS (SELECT 1 FROM red.EventosRed y JOIN red.Cajas c2 ON c2.caja_num = y.caja_num
                  WHERE y.tipo = 'ENERGIA' AND y.alcance = 'CAJA' AND y.clase = 'ENERGIA_CAJA' AND y.evento_red_id <> x.evento_red_id
                    AND c2.riel = c.riel AND c2.caja_num <> c.caja_num
                    AND y.inicio <= ISNULL(x.fin, '9999-12-31') AND ISNULL(y.fin, '9999-12-31') >= x.inicio);

    -- ---------- Bajones de tension (red.EventosRed tipo TENSION) ----------
    DECLARE @pt TABLE (desde DATETIME2(0) NOT NULL PRIMARY KEY, hasta DATETIME2(0) NULL, pct DECIMAL(9, 2) NOT NULL);
    INSERT INTO @pt (desde, hasta, pct)
    SELECT d.desde, LEAD(d.desde) OVER (ORDER BY d.desde), ISNULL(TRY_CAST(v.valor AS DECIMAL(9, 2)), 85)
    FROM (SELECT CAST('0001-01-01' AS DATETIME2(0)) AS desde
          UNION SELECT CAST(q.desde AS DATETIME2(0)) FROM @pp q WHERE q.clave = 'TENSION_BUS_DC_MIN_PCT' AND q.ambito = 'GLOBAL' AND q.desde > '0001-01-01') d
    OUTER APPLY (SELECT TOP (1) q.valor FROM @pp q WHERE q.clave = 'TENSION_BUS_DC_MIN_PCT' AND q.ambito = 'GLOBAL'
                 ORDER BY CASE WHEN q.desde <= d.desde AND (q.hasta IS NULL OR q.hasta > d.desde) THEN 0 ELSE 1 END, q.desde DESC) v;

    CREATE TABLE #tz (inversor_num SMALLINT NOT NULL, instante DATETIME2(0) NOT NULL, caja_num SMALLINT NOT NULL, sistema_id SMALLINT NOT NULL,
                      planta_num TINYINT NOT NULL, bus_min SMALLINT NOT NULL, tipico SMALLINT NOT NULL, deteccion VARCHAR(16) COLLATE DATABASE_DEFAULT NOT NULL,
                      PRIMARY KEY (inversor_num, instante));
    ;WITH tip AS (
        SELECT l.inversor_num, CAST(AVG(CAST(l.bus_dc_prom_v AS FLOAT)) AS INT) AS tipico
        FROM red.LecturasInversor5Min l
        WHERE l.instante >= DATEADD(DAY, -1, @ini) AND l.instante <= @hasta AND l.bus_dc_prom_v IS NOT NULL
        GROUP BY l.inversor_num
    )
    INSERT INTO #tz (inversor_num, instante, caja_num, sistema_id, planta_num, bus_min, tipico, deteccion)
    SELECT l.inversor_num, l.instante, c.caja_num, c.sistema_id, se.planta_num, ISNULL(l.bus_dc_min_v, 0), tip.tipico,
           CASE WHEN uv.n > 0 THEN 'ALARMA_UV' ELSE 'BUS_DC_BAJO' END
    FROM red.LecturasInversor5Min l
    JOIN tip ON tip.inversor_num = l.inversor_num
    JOIN @pt pt ON pt.desde <= l.instante AND (pt.hasta IS NULL OR l.instante < pt.hasta)
    JOIN red.Inversores iv ON iv.inversor_num = l.inversor_num
    JOIN red.Cajas c ON c.caja_num = iv.caja_num
    JOIN planta.Sistemas s ON s.sistema_id = c.sistema_id
    JOIN planta.Secciones se ON se.seccion_id = s.seccion_id
    OUTER APPLY (SELECT COUNT(*) AS n FROM red.CodigosFallaInversor f
                 WHERE f.modelo_inversor_id = iv.modelo_inversor_id AND f.sigla LIKE 'Uv%' AND f.valor_registro IS NOT NULL
                   AND f.valor_registro IN (l.alarma_codigo, l.falla_codigo)) uv
    WHERE l.instante >= @ini AND l.instante <= @hasta
      AND ((l.bus_dc_min_v IS NOT NULL AND tip.tipico > 0 AND l.bus_dc_min_v < tip.tipico * pt.pct / 100.0) OR uv.n > 0);

    -- Rachas por inversor (ventanas consecutivas) y luego grupos que se solapan entre inversores
    CREATE TABLE #te (id INT IDENTITY(1, 1) PRIMARY KEY, inversor_num SMALLINT NOT NULL, caja_num SMALLINT NOT NULL, sistema_id SMALLINT NOT NULL,
                      planta_num TINYINT NOT NULL, inicio DATETIME2(0) NOT NULL, fin DATETIME2(0) NOT NULL, bus_min SMALLINT NOT NULL,
                      tipico SMALLINT NOT NULL, prio TINYINT NOT NULL);
    ;WITH x AS (
        SELECT z.*, LAG(z.instante) OVER (PARTITION BY z.inversor_num ORDER BY z.instante) AS prev_i FROM #tz z
    ), y AS (
        SELECT x.*, SUM(CASE WHEN x.prev_i IS NULL OR DATEDIFF(MINUTE, x.prev_i, x.instante) > 5 THEN 1 ELSE 0 END)
                    OVER (PARTITION BY x.inversor_num ORDER BY x.instante ROWS UNBOUNDED PRECEDING) AS racha
        FROM x
    )
    INSERT INTO #te (inversor_num, caja_num, sistema_id, planta_num, inicio, fin, bus_min, tipico, prio)
    SELECT inversor_num, MAX(caja_num), MAX(sistema_id), MAX(planta_num), MIN(instante), MAX(instante), MIN(bus_min), MAX(tipico),
           MIN(CASE deteccion WHEN 'ALARMA_UV' THEN 1 WHEN 'BUS_DC_BAJO' THEN 2 ELSE 3 END)
    FROM y GROUP BY inversor_num, racha;

    CREATE TABLE #tg (id INT NOT NULL PRIMARY KEY, grupo INT NOT NULL);
    ;WITH o AS (
        SELECT id, inicio, fin, MAX(fin) OVER (ORDER BY inicio, id ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING) AS tope FROM #te
    ), b AS (SELECT *, CASE WHEN tope IS NULL OR DATEDIFF(MINUTE, tope, inicio) > 5 THEN 1 ELSE 0 END AS nueva FROM o)
    INSERT INTO #tg (id, grupo) SELECT id, SUM(nueva) OVER (ORDER BY inicio, id ROWS UNBOUNDED PRECEDING) FROM b;

    -- Alcance: PLANTA (2+ cajas de 2+ sistemas), SISTEMA (2+ cajas), CAJA (2+ inversores de una caja), INVERSOR (uno solo)
    CREATE TABLE #tr (grupo INT NOT NULL PRIMARY KEY, alcance VARCHAR(8) COLLATE DATABASE_DEFAULT NOT NULL, planta_num TINYINT NOT NULL, sistema_id SMALLINT NULL,
                      caja_num SMALLINT NULL, inversor_num SMALLINT NULL, inicio DATETIME2(0) NOT NULL, fin DATETIME2(0) NOT NULL,
                      bus_min SMALLINT NOT NULL, tipico SMALLINT NOT NULL, inversores INT NOT NULL, deteccion VARCHAR(16) COLLATE DATABASE_DEFAULT NOT NULL);
    INSERT INTO #tr (grupo, alcance, planta_num, sistema_id, caja_num, inversor_num, inicio, fin, bus_min, tipico, inversores, deteccion)
    SELECT g.grupo,
           CASE WHEN COUNT(DISTINCT e.caja_num) >= 2 AND COUNT(DISTINCT e.sistema_id) >= 2 THEN 'PLANTA'
                WHEN COUNT(DISTINCT e.caja_num) >= 2 THEN 'SISTEMA'
                WHEN COUNT(DISTINCT e.inversor_num) >= 2 THEN 'CAJA' ELSE 'INVERSOR' END,
           MAX(e.planta_num),
           CASE WHEN COUNT(DISTINCT e.caja_num) >= 2 AND COUNT(DISTINCT e.sistema_id) >= 2 THEN NULL ELSE MAX(e.sistema_id) END,
           CASE WHEN COUNT(DISTINCT e.caja_num) = 1 THEN MAX(e.caja_num) END,
           CASE WHEN COUNT(DISTINCT e.inversor_num) = 1 THEN MAX(e.inversor_num) END,
           MIN(e.inicio), MAX(e.fin), MIN(e.bus_min), MAX(e.tipico), COUNT(DISTINCT e.inversor_num),
           CASE MIN(e.prio) WHEN 1 THEN 'ALARMA_UV' WHEN 2 THEN 'BUS_DC_BAJO' ELSE 'BROWNOUT_NODO' END
    FROM #tg g JOIN #te e ON e.id = g.id
    GROUP BY g.grupo;

    INSERT INTO red.EventosRed (tipo, alcance, planta_num, sistema_id, caja_num, inversor_num, inicio, fin, duracion_min, inversores_afectados,
                               bus_dc_min_v, bus_dc_tipico_v, origen_deteccion, origen)
    SELECT 'TENSION', r.alcance, r.planta_num, r.sistema_id, r.caja_num, r.inversor_num, r.inicio, r.fin,
           CAST(DATEDIFF(SECOND, r.inicio, r.fin) / 60.0 AS DECIMAL(10, 1)), r.inversores, r.bus_min, r.tipico, r.deteccion,
           ISNULL((SELECT MAX(CASE WHEN l.origen = 2 THEN 'MINADO' ELSE 'SISTEMA' END) FROM red.LecturasInversor5Min l WHERE l.instante = r.inicio), 'SISTEMA')
    FROM #tr r
    WHERE NOT EXISTS (SELECT 1 FROM red.EventosRed x
                      WHERE x.tipo = 'TENSION' AND x.alcance = r.alcance AND x.inicio = r.inicio
                        AND ISNULL(x.inversor_num, -1) = ISNULL(r.inversor_num, -1)
                        AND ISNULL(x.caja_num, -1) = ISNULL(r.caja_num, -1)
                        AND ISNULL(x.sistema_id, -1) = ISNULL(r.sistema_id, -1));
    SET @bajones = @@ROWCOUNT;

    -- Marca de la revision (DUDA: ver cabecera)
    UPDATE sistema.Parametros SET valor = CONVERT(NVARCHAR(30), @hasta, 126)
    WHERE clave = 'INTERRUPCIONES_REVISADO_HASTA' AND ambito = 'GLOBAL' AND ambito_id IS NULL AND vigente_hasta IS NULL;
    IF @@ROWCOUNT = 0
        INSERT INTO sistema.Parametros (clave, ambito, valor, vigente_desde, descripcion, solo_lectura)
        VALUES ('INTERRUPCIONES_REVISADO_HASTA', 'GLOBAL', CONVERT(NVARCHAR(30), @hasta, 126), SYSUTCDATETIME(),
                N'Hasta donde se revisaron las interrupciones de energia y red (lo escribe red.detectar_interrupciones).', 1);

    COMMIT TRANSACTION;

    IF @silencioso = 0
        SELECT @nuevas AS interrupciones_nuevas, @cerradas AS interrupciones_cerradas, @planta_nuevas AS planta_nuevas, @bajones AS bajones_nuevos;
END
GO
