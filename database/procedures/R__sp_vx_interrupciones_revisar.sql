SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_interrupciones_revisar.sql  (F07 · S2 · V022)
-- Deriva de LecturasNodo5min (y de LecturasInversor5min) las interrupciones de energia y de red (InterrupcionesEnergiaRed) y
-- los bajones de tension (EventosTension). Incremental e idempotente: revisa desde CORTES_REVISADO_HASTA menos 1 dia (o desde
-- el inicio de la interrupcion abierta mas antigua) hasta la ultima ventana; se puede repetir sin duplicar.
--
-- Hueco de un nodo: dos ventanas consecutivas separadas por mas de SENAL_HUECO_INTERVALOS x INTERVALO_REGISTRO_MIN (5), o un nodo que
-- calla hasta la ultima ventana de la planta por mas de SENAL_HUECO_INTERVALOS x (intervalo de envio del nodo); el intervalo de envio
-- sale de dbo.fn_vx_parametro('INTERVALO_ENVIO_MIN', 'NODO', nodo_num, instante) (cambia por nodo con sp_vx_parametro_guardar).
-- Lectura recuperada: ventana cuyo recibido_en llego mas tarde que SENAL_HUECO_INTERVALOS x max(intervalo de envio, 5) minutos
-- despues de su instante (el nodo guardo y reenvio al volver la red). Todos los parametros se leen en el instante de la ventana.
--   * Si >= SENAL_TOTAL_PCT % de los nodos activos callan a la vez -> alcance PLANTA: ENERGIA_PLANTA (huecos) o RED_TOTAL
--     (con lecturas recuperadas). Sus huecos por nodo no se repiten.
--   * Un nodo solo, con lecturas recuperadas -> NODO / RED_LOCAL (inicio = primera ventana recuperada, fin = llegada del lote).
--   * Un nodo solo, sin lecturas: causa_reinicio POWERON (1) o BROWNOUT (9) y algun vecino con ventanas en el hueco -> CAJA /
--     ENERGIA_CAJA (varias cajas del mismo guardamotor_riel a la vez: una fila por caja con causa GUARDAMOTOR_RIEL sugerida);
--     PANIC / WDT (4 a 7) -> NODO / FALLA_NODO; sin evidencia -> NODO / SIN_DATOS.
--   * EventosTension: bus DC minimo < TENSION_BUS_DC_MIN_PCT % del tipico (promedio del bus de la toma), alarma/falla de baja
--     tension (Uv) del modelo; los simultaneos en varias tomas/cajas se agrupan (TOMA, CAJA,
--     LINEA o PLANTA).
-- Parametros de salida: @planta_nuevas = cortes de planta (ENERGIA_PLANTA) nuevos; @silencioso = 1 no devuelve el resumen.
-- Devuelve: interrupciones_nuevas, interrupciones_cerradas, planta_nuevas, bajones_nuevos.
-- Re-ejecutable. Requiere V020, V022.
-- [11/12/2026] Modo demo (dbo.fn_vx_modo_demo() = 1): cada linea se evalua solo hasta su corte de linea (dbo.fn_vx_corte_lineas): lo posterior no genera alarmas. Modo 0: sin cambios.
--   Hueco abierto de un nodo: se mide hasta el corte de su linea; nodos activos de una caida de planta: solo los de lineas cuyo corte no ha pasado.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_interrupciones_revisar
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

    IF @hasta IS NULL SET @hasta = (SELECT MAX(instante) FROM dbo.LecturasNodo5min);
    IF @hasta IS NULL
    BEGIN
        IF @silencioso = 0 SELECT 0 AS interrupciones_nuevas, 0 AS interrupciones_cerradas, 0 AS planta_nuevas, 0 AS bajones_nuevos;
        RETURN;
    END

    -- Desde donde revisar: la marca de la ultima revision menos 1 dia; nunca despues de una interrupcion abierta
    DECLARE @marca DATETIME2(0) = (SELECT TRY_CAST(valor AS DATETIME2(0)) FROM dbo.ConfiguracionSistema WHERE clave = 'INTERRUPCIONES_REVISADO_HASTA');
    DECLARE @ini DATETIME2(0) = COALESCE(@desde, DATEADD(DAY, -1, @marca), '0001-01-02');  -- (no '0001-01-01': luego se le resta 1 dia)
    DECLARE @abierta DATETIME2(0) = (SELECT MIN(CAST(inicio AS DATETIME2(0))) FROM dbo.InterrupcionesEnergiaRed WHERE fin IS NULL);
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

    DECLARE @pct_total DECIMAL(9, 2) = ISNULL(TRY_CAST(dbo.fn_vx_parametro('SENAL_TOTAL_PCT', 'GLOBAL', NULL, @hasta) AS DECIMAL(9, 2)), 90);
    DECLARE @planta_def UNIQUEIDENTIFIER = (SELECT TOP (1) planta_id FROM dbo.Plantas ORDER BY creado_en, codigo);
    -- Corte por linea (modo demo = 1; con modo 0 todos '9999-12-31' = sin recorte)
    CREATE TABLE #corte (linea_id UNIQUEIDENTIFIER NOT NULL PRIMARY KEY, corte DATETIME2(0) NOT NULL);
    INSERT INTO #corte (linea_id, corte) SELECT linea_id, corte FROM dbo.fn_vx_corte_lineas();

    -- ---------- Ventanas de nodo del rango, con la anterior ----------
    CREATE TABLE #nw (nodo_num SMALLINT NOT NULL, instante DATETIME2(0) NOT NULL, recibido DATETIME2(0) NOT NULL, causa_reinicio TINYINT NULL,
                      uptime_s INT NOT NULL, prev_i DATETIME2(0) NULL, PRIMARY KEY (nodo_num, instante));
    INSERT INTO #nw (nodo_num, instante, recibido, causa_reinicio, uptime_s, prev_i)
    SELECT nodo_num, instante, recibido_en, causa_reinicio, uptime_s, LAG(instante) OVER (PARTITION BY nodo_num ORDER BY instante)
    FROM dbo.LecturasNodo5min
    WHERE instante >= DATEADD(DAY, -1, @ini) AND instante <= @hasta;
    DELETE FROM #nw WHERE instante < @ini AND 1 = 1 AND prev_i IS NULL AND 0 = 1;  -- (se conserva el dia previo para la ventana anterior)
    -- Corte de cada nodo = el de la linea de su caja vigente (sin caja: sin recorte)
    CREATE TABLE #nc (nodo_num SMALLINT NOT NULL PRIMARY KEY, corte DATETIME2(0) NOT NULL);
    INSERT INTO #nc (nodo_num, corte)
    SELECT w.nodo_num, ISNULL(MAX(k.corte), '9999-12-31')
    FROM (SELECT DISTINCT nodo_num FROM #nw) w
    LEFT JOIN dbo.Nodos nd ON nd.nodo_num = w.nodo_num
    LEFT JOIN dbo.AsignacionNodoCaja a ON a.nodo_id = nd.nodo_id AND a.hasta IS NULL
    LEFT JOIN dbo.CajasInversores cj ON cj.caja_id = a.caja_id
    LEFT JOIN #corte k ON k.linea_id = cj.linea_id
    GROUP BY w.nodo_num;

    -- ---------- Huecos y lecturas recuperadas ----------
    CREATE TABLE #h (id INT IDENTITY(1, 1) PRIMARY KEY, tipo CHAR(4) COLLATE DATABASE_DEFAULT NOT NULL, nodo_num SMALLINT NOT NULL, inicio DATETIME2(0) NOT NULL,
                     fin DATETIME2(0) NULL, causa_reinicio TINYINT NULL, recuperadas INT NOT NULL DEFAULT 0, en_planta BIT NOT NULL DEFAULT 0);
    -- huecos entre ventanas (el fin es la primera ventana despues del hueco)
    INSERT INTO #h (tipo, nodo_num, inicio, fin, causa_reinicio)
    SELECT 'GAP ', w.nodo_num, w.prev_i, w.instante, w.causa_reinicio
    FROM #nw w
    WHERE w.prev_i IS NOT NULL AND w.instante >= @ini AND DATEDIFF(MINUTE, w.prev_i, w.instante) > 5
      AND DATEDIFF(MINUTE, w.prev_i, w.instante) >
          ISNULL(TRY_CAST(dbo.fn_vx_parametro('SENAL_HUECO_INTERVALOS', 'GLOBAL', NULL, w.prev_i) AS INT), 2)
          * ISNULL(TRY_CAST(dbo.fn_vx_parametro('INTERVALO_REGISTRO_MIN', 'GLOBAL', NULL, w.prev_i) AS INT), 5);
    -- nodos que callan hasta la ultima ventana (hueco abierto)
    INSERT INTO #h (tipo, nodo_num, inicio, fin, causa_reinicio)
    SELECT 'GAP ', u.nodo_num, u.instante, NULL, NULL
    FROM (SELECT nodo_num, MAX(instante) AS instante FROM #nw GROUP BY nodo_num) u
    JOIN #nc nc ON nc.nodo_num = u.nodo_num
    WHERE DATEDIFF(MINUTE, u.instante, CASE WHEN nc.corte < @hasta THEN nc.corte ELSE @hasta END) >
          ISNULL(TRY_CAST(dbo.fn_vx_parametro('SENAL_HUECO_INTERVALOS', 'GLOBAL', NULL, u.instante) AS INT), 2)
          * ISNULL(TRY_CAST(dbo.fn_vx_parametro('INTERVALO_ENVIO_MIN', 'NODO', CAST(u.nodo_num AS VARCHAR(40)), u.instante) AS INT),
                   ISNULL(TRY_CAST(dbo.fn_vx_parametro('INTERVALO_REGISTRO_MIN', 'GLOBAL', NULL, u.instante) AS INT), 5));
    -- ventanas recuperadas (llegaron tarde), agrupadas por lote (nodo, recibido_en)
    INSERT INTO #h (tipo, nodo_num, inicio, fin, recuperadas)
    SELECT 'LATE', t.nodo_num, MIN(t.instante), t.recibido, COUNT(*)
    FROM (SELECT w.* FROM #nw w
          WHERE w.instante >= @ini AND DATEDIFF(MINUTE, w.instante, w.recibido) > 10
            AND DATEDIFF(MINUTE, w.instante, w.recibido) >
                ISNULL(TRY_CAST(dbo.fn_vx_parametro('SENAL_HUECO_INTERVALOS', 'GLOBAL', NULL, w.instante) AS INT), 2)
                * (CASE WHEN ISNULL(TRY_CAST(dbo.fn_vx_parametro('INTERVALO_ENVIO_MIN', 'NODO', CAST(w.nodo_num AS VARCHAR(40)), w.instante) AS INT), 5) > 5
                        THEN ISNULL(TRY_CAST(dbo.fn_vx_parametro('INTERVALO_ENVIO_MIN', 'NODO', CAST(w.nodo_num AS VARCHAR(40)), w.instante) AS INT), 5)
                        ELSE 5 END)) t
    GROUP BY t.nodo_num, t.recibido;

    -- ---------- Caida de toda la planta: islas de huecos que se solapan ----------
    DECLARE @activos INT = (SELECT COUNT(DISTINCT nodo_num) FROM #nw);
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
                      recuperadas INT NOT NULL, causa_reinicio TINYINT NULL, planta_id UNIQUEIDENTIFIER NOT NULL, activos INT NULL, PRIMARY KEY (tipo, isla));
    INSERT INTO #pl (tipo, isla, inicio, fin, nodos, recuperadas, causa_reinicio, planta_id)
    SELECT i.tipo, i.isla, MIN(h.inicio), CASE WHEN COUNT(h.fin) = COUNT(*) THEN MAX(h.fin) END, COUNT(DISTINCT h.nodo_num), SUM(h.recuperadas),
           MIN(h.causa_reinicio), ISNULL(MIN(pl.planta_id), @planta_def)
    FROM #isla i
    JOIN #h h ON h.id = i.id
    OUTER APPLY (SELECT TOP (1) l.planta_id
                 FROM dbo.Nodos n
                 JOIN dbo.AsignacionNodoCaja a ON a.nodo_id = n.nodo_id AND a.hasta IS NULL
                 JOIN dbo.CajasInversores c ON c.caja_id = a.caja_id
                 JOIN dbo.Lineas l ON l.linea_id = c.linea_id
                 WHERE n.nodo_num = h.nodo_num) pl
    GROUP BY i.tipo, i.isla;
    -- Nodos activos de cada isla: solo los de lineas cuyo corte no ha pasado (con modo 0 son todos: igual que antes)
    UPDATE p SET activos = (SELECT COUNT(DISTINCT w.nodo_num) FROM #nw w JOIN #nc c ON c.nodo_num = w.nodo_num WHERE c.corte >= p.inicio) FROM #pl p;
    DELETE FROM #pl WHERE NOT (activos >= 2 AND nodos * 100.0 / NULLIF(activos, 0) >= @pct_total);
    UPDATE h SET en_planta = 1 FROM #h h JOIN #isla i ON i.id = h.id JOIN #pl p ON p.tipo = i.tipo AND p.isla = i.isla;

    -- ---------- Escritura: planta ----------
    DECLARE @n INT, @antes_planta INT = (SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed WHERE clase = 'ENERGIA_PLANTA');
    INSERT INTO dbo.InterrupcionesEnergiaRed (alcance, clase, planta_id, inicio, fin, nodos_afectados, tomas_en_marcha, lecturas_recuperadas, causa_reinicio, origen)
    SELECT 'PLANTA', CASE WHEN p.tipo = 'LATE' THEN 'RED_TOTAL' ELSE 'ENERGIA_PLANTA' END, p.planta_id, p.inicio, p.fin, p.nodos,
           (SELECT COUNT(DISTINCT l.toma_num) FROM dbo.LecturasInversor5min l WHERE l.instante = p.inicio AND l.seg_marcha > 0),
           p.recuperadas, p.causa_reinicio, ISNULL((SELECT MAX(CASE WHEN l.origen = 2 THEN 'MINADO' ELSE 'SISTEMA' END) FROM dbo.LecturasNodo5min l WHERE l.instante = p.inicio), 'SISTEMA')
    FROM #pl p
    WHERE NOT EXISTS (SELECT 1 FROM dbo.InterrupcionesEnergiaRed x WHERE x.alcance = 'PLANTA' AND x.planta_id = p.planta_id AND x.inicio = p.inicio);
    SET @n = @@ROWCOUNT; SET @nuevas += @n;
    SET @planta_nuevas = (SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed WHERE clase = 'ENERGIA_PLANTA') - @antes_planta;
    UPDATE x SET fin = p.fin, nodos_afectados = p.nodos, lecturas_recuperadas = p.recuperadas
    FROM dbo.InterrupcionesEnergiaRed x
    JOIN #pl p ON x.alcance = 'PLANTA' AND x.planta_id = p.planta_id AND x.inicio = p.inicio
    WHERE x.fin IS NULL AND p.fin IS NOT NULL;
    SET @cerradas += @@ROWCOUNT;

    -- ---------- Escritura: por nodo / caja ----------
    CREATE TABLE #nd (id INT NOT NULL PRIMARY KEY, alcance VARCHAR(6) COLLATE DATABASE_DEFAULT NOT NULL, clase VARCHAR(14) COLLATE DATABASE_DEFAULT NOT NULL, planta_id UNIQUEIDENTIFIER NOT NULL,
                      linea_id UNIQUEIDENTIFIER NULL, caja_id UNIQUEIDENTIFIER NULL, nodo_num SMALLINT NOT NULL, inicio DATETIME2(0) NOT NULL,
                      fin DATETIME2(0) NULL, recuperadas INT NOT NULL, causa_reinicio TINYINT NULL);
    INSERT INTO #nd (id, alcance, clase, planta_id, linea_id, caja_id, nodo_num, inicio, fin, recuperadas, causa_reinicio)
    SELECT h.id,
           CASE WHEN h.tipo = 'LATE' THEN 'NODO'
                WHEN h.causa_reinicio IN (1, 9) AND vec.hay = 1 AND cj.caja_id IS NOT NULL THEN 'CAJA'
                ELSE 'NODO' END,
           CASE WHEN h.tipo = 'LATE' THEN 'RED_LOCAL'
                WHEN h.causa_reinicio IN (1, 9) AND vec.hay = 1 AND cj.caja_id IS NOT NULL THEN 'ENERGIA_CAJA'
                WHEN h.causa_reinicio IN (4, 5, 6, 7) THEN 'FALLA_NODO'
                ELSE 'SIN_DATOS' END,
           ISNULL(cj.planta_id, @planta_def), cj.linea_id, CASE WHEN h.tipo = 'GAP ' AND h.causa_reinicio IN (1, 9) AND vec.hay = 1 THEN cj.caja_id END,
           h.nodo_num, h.inicio, h.fin, h.recuperadas, h.causa_reinicio
    FROM #h h
    OUTER APPLY (SELECT TOP (1) c.caja_id, c.linea_id, l.planta_id
                 FROM dbo.Nodos n
                 JOIN dbo.AsignacionNodoCaja a ON a.nodo_id = n.nodo_id AND a.desde <= h.inicio AND (a.hasta IS NULL OR a.hasta > h.inicio)
                 JOIN dbo.CajasInversores c ON c.caja_id = a.caja_id
                 JOIN dbo.Lineas l ON l.linea_id = c.linea_id
                 WHERE n.nodo_num = h.nodo_num ORDER BY a.desde DESC) cj
    OUTER APPLY (SELECT CASE WHEN EXISTS (SELECT 1 FROM dbo.LecturasNodo5min v
                                          WHERE v.nodo_num <> h.nodo_num AND v.instante > h.inicio AND (h.fin IS NULL OR v.instante < h.fin))
                             THEN 1 ELSE 0 END AS hay) vec
    WHERE h.en_planta = 0;

    -- una fila CAJA no lleva linea de otro nivel: se deja la linea de la caja (CK permite linea_id con alcance CAJA)
    INSERT INTO dbo.InterrupcionesEnergiaRed (alcance, clase, planta_id, linea_id, caja_id, nodo_num, inicio, fin, nodos_afectados, tomas_en_marcha,
                                              lecturas_recuperadas, causa_reinicio, origen)
    SELECT d.alcance, d.clase, d.planta_id, d.linea_id, d.caja_id, d.nodo_num, d.inicio, d.fin, 1,
           (SELECT COUNT(DISTINCT l.toma_num) FROM dbo.LecturasInversor5min l WHERE l.instante = d.inicio AND l.seg_marcha > 0
              AND l.toma_num IN (SELECT t.toma_num FROM dbo.Tomas t JOIN dbo.AsignacionNodoCaja a ON a.caja_id = t.caja_id
                                 JOIN dbo.Nodos n ON n.nodo_id = a.nodo_id AND n.nodo_num = d.nodo_num)),
           d.recuperadas, d.causa_reinicio,
           ISNULL((SELECT MAX(CASE WHEN l.origen = 2 THEN 'MINADO' ELSE 'SISTEMA' END) FROM dbo.LecturasNodo5min l WHERE l.nodo_num = d.nodo_num AND l.instante = d.inicio), 'SISTEMA')
    FROM #nd d
    WHERE NOT EXISTS (SELECT 1 FROM dbo.InterrupcionesEnergiaRed x
                      WHERE x.inicio = d.inicio AND x.alcance = d.alcance
                        AND ((d.alcance = 'NODO' AND x.nodo_num = d.nodo_num) OR (d.alcance = 'CAJA' AND x.caja_id = d.caja_id)));
    SET @nuevas += @@ROWCOUNT;
    UPDATE x SET fin = d.fin, lecturas_recuperadas = d.recuperadas
    FROM dbo.InterrupcionesEnergiaRed x
    JOIN #nd d ON x.inicio = d.inicio AND x.alcance = d.alcance
              AND ((d.alcance = 'NODO' AND x.nodo_num = d.nodo_num) OR (d.alcance = 'CAJA' AND x.caja_id = d.caja_id))
    WHERE x.fin IS NULL AND d.fin IS NOT NULL;
    SET @cerradas += @@ROWCOUNT;

    -- varias cajas del mismo guardamotor_riel a la vez: causa sugerida GUARDAMOTOR_RIEL
    UPDATE x SET causa = 'GUARDAMOTOR_RIEL'
    FROM dbo.InterrupcionesEnergiaRed x
    JOIN dbo.CajasInversores c ON c.caja_id = x.caja_id
    WHERE x.alcance = 'CAJA' AND x.clase = 'ENERGIA_CAJA' AND x.causa IS NULL AND x.clasificado_por IS NULL AND x.inicio >= @ini
      AND c.guardamotor_riel IS NOT NULL
      AND EXISTS (SELECT 1 FROM dbo.InterrupcionesEnergiaRed y JOIN dbo.CajasInversores c2 ON c2.caja_id = y.caja_id
                  WHERE y.alcance = 'CAJA' AND y.clase = 'ENERGIA_CAJA' AND y.interrupcion_id <> x.interrupcion_id
                    AND c2.guardamotor_riel = c.guardamotor_riel AND c2.caja_id <> c.caja_id
                    AND y.inicio <= ISNULL(x.fin, '9999-12-31') AND ISNULL(y.fin, '9999-12-31') >= x.inicio);

    -- ---------- Bajones de tension ----------
    CREATE TABLE #pt (desde DATETIME2(0) NOT NULL PRIMARY KEY, hasta DATETIME2(0) NULL, pct DECIMAL(9, 2) NOT NULL);
    INSERT INTO #pt (desde, hasta, pct)
    SELECT d.desde, LEAD(d.desde) OVER (ORDER BY d.desde),
           ISNULL(TRY_CAST(dbo.fn_vx_parametro('TENSION_BUS_DC_MIN_PCT', 'GLOBAL', NULL, d.desde) AS DECIMAL(9, 2)), 85)
    FROM (SELECT CAST('0001-01-01' AS DATETIME2(0)) AS desde
          UNION SELECT CAST(p.vigente_desde AS DATETIME2(0)) FROM dbo.ParametrosHistorial p
          WHERE p.clave = 'TENSION_BUS_DC_MIN_PCT' AND p.ambito = 'GLOBAL' AND p.vigente_desde > '0001-01-01') d;

    CREATE TABLE #tz (toma_num SMALLINT NOT NULL, instante DATETIME2(0) NOT NULL, caja_id UNIQUEIDENTIFIER NOT NULL, linea_id UNIQUEIDENTIFIER NOT NULL,
                      planta_id UNIQUEIDENTIFIER NOT NULL, bus_min SMALLINT NOT NULL, tipico SMALLINT NOT NULL, deteccion VARCHAR(12) COLLATE DATABASE_DEFAULT NOT NULL,
                      PRIMARY KEY (toma_num, instante));
    ;WITH tip AS (
        SELECT l.toma_num, CAST(AVG(CAST(l.bus_dc_prom_v AS FLOAT)) AS INT) AS tipico
        FROM dbo.LecturasInversor5min l
        WHERE l.instante >= DATEADD(DAY, -1, @ini) AND l.instante <= @hasta AND l.bus_dc_prom_v IS NOT NULL
        GROUP BY l.toma_num
    )
    INSERT INTO #tz (toma_num, instante, caja_id, linea_id, planta_id, bus_min, tipico, deteccion)
    SELECT l.toma_num, l.instante, c.caja_id, c.linea_id, ln.planta_id, ISNULL(l.bus_dc_min_v, 0), tip.tipico,
           CASE WHEN uv.n > 0 THEN 'ALARMA_UV' ELSE 'BUS_DC_BAJO' END
    FROM dbo.LecturasInversor5min l
    JOIN tip ON tip.toma_num = l.toma_num
    JOIN #pt pt ON pt.desde <= l.instante AND (pt.hasta IS NULL OR l.instante < pt.hasta)
    JOIN dbo.Tomas t ON t.toma_num = l.toma_num
    JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
    JOIN dbo.Lineas ln ON ln.linea_id = c.linea_id
    JOIN dbo.Inversores i ON i.inversor_num = l.inversor_num
    OUTER APPLY (SELECT COUNT(*) AS n FROM dbo.CodigosFallaInversor f
                 WHERE f.modelo_inversor_id = i.modelo_inversor_id AND f.sigla LIKE 'Uv%' AND f.valor_registro IS NOT NULL
                   AND f.valor_registro IN (l.alarma_codigo, l.falla_codigo)) uv
    WHERE l.instante >= @ini AND l.instante <= @hasta
      AND ((l.bus_dc_min_v IS NOT NULL AND tip.tipico > 0 AND l.bus_dc_min_v < tip.tipico * pt.pct / 100.0) OR uv.n > 0);

    -- Rachas por toma (ventanas consecutivas) y luego grupos que se solapan entre tomas
    CREATE TABLE #te (id INT IDENTITY(1, 1) PRIMARY KEY, toma_num SMALLINT NOT NULL, caja_id UNIQUEIDENTIFIER NOT NULL, linea_id UNIQUEIDENTIFIER NOT NULL,
                      planta_id UNIQUEIDENTIFIER NOT NULL, inicio DATETIME2(0) NOT NULL, fin DATETIME2(0) NOT NULL, bus_min SMALLINT NOT NULL,
                      tipico SMALLINT NOT NULL, prio TINYINT NOT NULL);
    ;WITH x AS (
        SELECT z.*, LAG(z.instante) OVER (PARTITION BY z.toma_num ORDER BY z.instante) AS prev_i FROM #tz z
    ), y AS (
        SELECT x.*, SUM(CASE WHEN x.prev_i IS NULL OR DATEDIFF(MINUTE, x.prev_i, x.instante) > 5 THEN 1 ELSE 0 END)
                    OVER (PARTITION BY x.toma_num ORDER BY x.instante ROWS UNBOUNDED PRECEDING) AS racha
        FROM x
    )
    INSERT INTO #te (toma_num, caja_id, linea_id, planta_id, inicio, fin, bus_min, tipico, prio)
    SELECT toma_num, MAX(caja_id), MAX(CAST(linea_id AS CHAR(36))), MAX(CAST(planta_id AS CHAR(36))), MIN(instante), MAX(instante), MIN(bus_min), MAX(tipico),
           MIN(CASE deteccion WHEN 'ALARMA_UV' THEN 1 WHEN 'BUS_DC_BAJO' THEN 2 ELSE 3 END)
    FROM y GROUP BY toma_num, racha;

    CREATE TABLE #tg (id INT NOT NULL PRIMARY KEY, grupo INT NOT NULL);
    ;WITH o AS (
        SELECT id, inicio, fin, MAX(fin) OVER (ORDER BY inicio, id ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING) AS tope FROM #te
    ), b AS (SELECT *, CASE WHEN tope IS NULL OR DATEDIFF(MINUTE, tope, inicio) > 5 THEN 1 ELSE 0 END AS nueva FROM o)
    INSERT INTO #tg (id, grupo) SELECT id, SUM(nueva) OVER (ORDER BY inicio, id ROWS UNBOUNDED PRECEDING) FROM b;

    CREATE TABLE #tr (grupo INT NOT NULL PRIMARY KEY, alcance VARCHAR(6) COLLATE DATABASE_DEFAULT NOT NULL, planta_id UNIQUEIDENTIFIER NOT NULL, linea_id UNIQUEIDENTIFIER NULL,
                      caja_id UNIQUEIDENTIFIER NULL, toma_num SMALLINT NULL, inicio DATETIME2(0) NOT NULL, fin DATETIME2(0) NOT NULL,
                      bus_min SMALLINT NOT NULL, tipico SMALLINT NOT NULL, tomas INT NOT NULL, deteccion VARCHAR(12) COLLATE DATABASE_DEFAULT NOT NULL);
    INSERT INTO #tr (grupo, alcance, planta_id, linea_id, caja_id, toma_num, inicio, fin, bus_min, tipico, tomas, deteccion)
    SELECT g.grupo,
           CASE WHEN COUNT(DISTINCT e.caja_id) >= 2 AND COUNT(DISTINCT e.linea_id) >= 2 THEN 'PLANTA'
                WHEN COUNT(DISTINCT e.caja_id) >= 2 THEN 'LINEA'
                WHEN COUNT(DISTINCT e.toma_num) >= 2 THEN 'CAJA' ELSE 'TOMA' END,
           MAX(e.planta_id),
           CASE WHEN COUNT(DISTINCT e.caja_id) >= 2 AND COUNT(DISTINCT e.linea_id) >= 2 THEN NULL ELSE MAX(e.linea_id) END,
           CASE WHEN COUNT(DISTINCT e.caja_id) = 1 AND COUNT(DISTINCT e.toma_num) >= 2 THEN MAX(e.caja_id) END,
           CASE WHEN COUNT(DISTINCT e.toma_num) = 1 THEN MAX(e.toma_num) END,
           MIN(e.inicio), MAX(e.fin), MIN(e.bus_min), MAX(e.tipico), COUNT(DISTINCT e.toma_num),
           CASE MIN(e.prio) WHEN 1 THEN 'ALARMA_UV' WHEN 2 THEN 'BUS_DC_BAJO' ELSE 'BROWNOUT_NODO' END
    FROM #tg g JOIN #te e ON e.id = g.id
    GROUP BY g.grupo;
    -- TOMA y CAJA llevan su linea / caja; un grupo de una sola toma conserva la caja para el alcance CAJA
    UPDATE r SET caja_id = (SELECT MAX(e.caja_id) FROM #tg g JOIN #te e ON e.id = g.id WHERE g.grupo = r.grupo)
    FROM #tr r WHERE r.alcance IN ('TOMA') AND r.caja_id IS NULL;

    INSERT INTO dbo.EventosTension (alcance, planta_id, linea_id, caja_id, toma_num, inicio, fin, bus_dc_min_v, bus_dc_tipico_v, tomas_afectadas, origen_deteccion, origen)
    SELECT r.alcance, r.planta_id, r.linea_id, r.caja_id, r.toma_num, r.inicio, r.fin, r.bus_min, r.tipico, r.tomas, r.deteccion,
           ISNULL((SELECT MAX(CASE WHEN l.origen = 2 THEN 'MINADO' ELSE 'SISTEMA' END) FROM dbo.LecturasInversor5min l WHERE l.instante = r.inicio), 'SISTEMA')
    FROM #tr r
    WHERE NOT EXISTS (SELECT 1 FROM dbo.EventosTension x
                      WHERE x.alcance = r.alcance AND x.inicio = r.inicio AND ISNULL(x.toma_num, -1) = ISNULL(r.toma_num, -1)
                        AND ISNULL(x.caja_id, '00000000-0000-0000-0000-000000000000') = ISNULL(r.caja_id, '00000000-0000-0000-0000-000000000000')
                        AND ISNULL(x.linea_id, '00000000-0000-0000-0000-000000000000') = ISNULL(r.linea_id, '00000000-0000-0000-0000-000000000000'));
    SET @bajones = @@ROWCOUNT;

    -- Marca de la revision
    IF EXISTS (SELECT 1 FROM dbo.ConfiguracionSistema WHERE clave = 'INTERRUPCIONES_REVISADO_HASTA')
        UPDATE dbo.ConfiguracionSistema SET valor = CONVERT(NVARCHAR(30), @hasta, 126), actualizado_en = SYSUTCDATETIME()
        WHERE clave = 'INTERRUPCIONES_REVISADO_HASTA';
    ELSE
        INSERT INTO dbo.ConfiguracionSistema (clave, valor, descripcion, solo_lectura)
        VALUES ('INTERRUPCIONES_REVISADO_HASTA', CONVERT(NVARCHAR(30), @hasta, 126),
                N'Hasta donde se revisaron las interrupciones de energia y red (lo escribe sp_vx_interrupciones_revisar).', 1);

    COMMIT TRANSACTION;

    IF @silencioso = 0
        SELECT @nuevas AS interrupciones_nuevas, @cerradas AS interrupciones_cerradas, @planta_nuevas AS planta_nuevas, @bajones AS bajones_nuevos;
END
GO
