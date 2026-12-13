-- plan.inc.sql (minado mensual ago-dic 2026): UNICO lugar con el plan. Lo incluyen todas las etapas. Horas en UTC (Colombia + 5 h). NO escribe nada: solo crea tablas #temporales.
-- Variables de sqlcmd (las pone corre_mes.sh): MODO (cuenta|completa), LINEA (1..6), MES (aaaa-mm-01), HASTA (AUTO|aaaammddhhmm UTC), L0 (AUTO|aaaammddhhmm UTC = ultimo dato de la linea ANTES de minar este mes).
-- El plan de lotes es ESTATICO (sale de PLAN.md y de los anclajes de abajo): la misma secuencia para todas las corridas; cada corrida toma la parte que cae en el mes. Lo que sale de la base (CEROS en tomas) solo decide quien marcha.
DROP TABLE IF EXISTS #prod, #mm_anc, #lot, #paro, #falla, #lv, #lvfijo, #pri, #set, #cj, #sch, #tm, #mm_k, #fa, #ep, #mm_res, #ses, #w30, #p30, #r30, #zR, #zV, #NV, #bef, #PZ, #pzw, #dia, #sem, #zc, #err_minado;
DECLARE @seed INT = 20260701;   -- la misma semilla de julio y de L3 lote 2: da continuidad a los contadores de cada toma. NO cambiar.
DECLARE @dn_base DATE = '2026-07-01', @lin INT = $(LINEA), @modo VARCHAR(10) = '$(MODO)', @mes DATE = '$(MES)', @shasta VARCHAR(20) = '$(HASTA)', @sl0 VARCHAR(20) = '$(L0)';
DECLARE @tglob DATETIME2(0) = '2026-12-12T05:00:00';   -- cierre de la minada: 12/12/2026 00:00 Colombia
DECLARE @t0 DATETIME2(0) = DATEADD(HOUR, 5, CAST(@mes AS DATETIME2(0)));
DECLARE @t1 DATETIME2(0) = DATEADD(MONTH, 1, @t0);
IF @t1 > @tglob SET @t1 = @tglob;
IF @shasta <> 'AUTO' AND DATETIMEFROMPARTS(LEFT(@shasta, 4), SUBSTRING(@shasta, 5, 2), SUBSTRING(@shasta, 7, 2), SUBSTRING(@shasta, 9, 2), SUBSTRING(@shasta, 11, 2), 0, 0) < @t1
    SET @t1 = DATETIMEFROMPARTS(LEFT(@shasta, 4), SUBSTRING(@shasta, 5, 2), SUBSTRING(@shasta, 7, 2), SUBSTRING(@shasta, 9, 2), SUBSTRING(@shasta, 11, 2), 0, 0);
-- Productos: puestos = CEROS en marcha (de ellos, dobles = CEROS de 2 motores); ritmo = m2/dia de marcha (salido de julio: Itria L2 180.000 m2 en 19,75 d; Cervino 127.500 en 15 d; Solera 221.000 en 26 d; Crosella 127.500 en 17 d); sig = siguiente de la rotacion.
CREATE TABLE #prod (pid INT PRIMARY KEY, nombre NVARCHAR(60) COLLATE DATABASE_DEFAULT NOT NULL, formato NVARCHAR(10) COLLATE DATABASE_DEFAULT NOT NULL, ancho INT NOT NULL, largo INT NOT NULL, area DECIMAL(6, 4) NOT NULL,
                    m2 DECIMAL(14, 2) NOT NULL, ritmo DECIMAL(10, 2) NOT NULL, puestos INT NOT NULL, dobles INT NOT NULL, sig INT NOT NULL);
INSERT #prod VALUES (55, N'Itria gris', N'60x60', 60, 60, 0.36, 72000, 9114, 5, 1, 54), (54, N'Cervino blanco', N'30x60', 30, 60, 0.18, 68000, 8500, 4, 2, 56),
                    (56, N'Solera', N'30x60', 30, 60, 0.18, 68000, 8500, 6, 1, 71), (71, N'Crosella plata', N'90x45', 90, 45, 0.405, 60000, 7500, 7, 4, 55);
-- Anclajes por linea: ultimo lote cerrado (producto y fin) + codigo (aamm y cuantos hay ya ese mes) + primer lote forzado (producto, m2, parada de cambio en min) + parar la secuencia tras el lote en curso a la fecha stop.
CREATE TABLE #mm_anc (linea INT PRIMARY KEY, prev_pid INT NULL, prev_fin DATETIME2(0) NOT NULL, ym CHAR(4) NOT NULL, nn0 INT NOT NULL, forz_pid INT NULL, forz_m2 DECIMAL(14, 2) NULL, forz_cambio INT NULL, stop_t DATETIME2(0) NULL);
INSERT #mm_anc VALUES (2, 54, '2026-08-05T19:00:00', '2608', 0, NULL, NULL, NULL, NULL), (3, 56, '2026-08-11T13:45:00', '2608', 0, NULL, NULL, NULL, NULL),
                   (5, 56, '2026-07-27T13:00:00', '2607', 1, 71, 127500, 480, '2026-12-01T05:00:00'), (6, 71, '2026-07-18T13:00:00', '2607', 1, 55, 180000, 360, NULL),
                   (4, NULL, '2026-12-01T13:00:00', '2612', 0, 55, NULL, 0, NULL);   -- L4 arranca el 01/12 08:00 Colombia con Itria; L1 queda apagada (sin fila)
CREATE TABLE #lot (linea INT NOT NULL, seq INT NOT NULL, cod VARCHAR(20) COLLATE DATABASE_DEFAULT NOT NULL, pid INT NOT NULL, producto NVARCHAR(60) COLLATE DATABASE_DEFAULT NOT NULL, formato NVARCHAR(10) COLLATE DATABASE_DEFAULT NOT NULL,
                   ancho INT NOT NULL, largo INT NOT NULL, area DECIMAL(6, 4) NOT NULL, m2 DECIMAL(14, 2) NOT NULL, pz INT NOT NULL, cambio VARCHAR(10) COLLATE DATABASE_DEFAULT NOT NULL, cambio_min INT NOT NULL, prev BIT NOT NULL,
                   l0 DATETIME2(0) NOT NULL, ini DATETIME2(0) NOT NULL, fin DATETIME2(0) NOT NULL, pct1 DECIMAL(5, 4) NOT NULL, pct2 DECIMAL(5, 4) NOT NULL, PRIMARY KEY (linea, seq));
DECLARE @pl_pid INT, @pl_pfin DATETIME2(0), @pl_seq INT = 0, @pl_ym CHAR(4), @pl_nn0 INT, @pl_fpid INT, @pl_fm2 DECIMAL(14, 2), @pl_fcam INT, @pl_stop DATETIME2(0), @pl_prevdone BIT = 0;
SELECT @pl_pid = prev_pid, @pl_pfin = prev_fin, @pl_ym = ym, @pl_nn0 = nn0, @pl_fpid = forz_pid, @pl_fm2 = forz_m2, @pl_fcam = forz_cambio, @pl_stop = stop_t FROM #mm_anc WHERE linea = @lin;
IF @pl_pfin IS NOT NULL
WHILE @pl_pfin < @tglob AND (@pl_stop IS NULL OR @pl_pfin < @pl_stop) AND @pl_seq < 20
BEGIN
    DECLARE @pl_np INT = CASE WHEN @pl_seq = 0 AND @pl_fpid IS NOT NULL THEN @pl_fpid ELSE (SELECT sig FROM #prod WHERE pid = @pl_pid) END;
    DECLARE @pl_cm INT = CASE WHEN @pl_seq = 0 AND @pl_fcam IS NOT NULL THEN @pl_fcam WHEN @pl_pid IN (54, 56) AND @pl_np IN (54, 56) THEN 45 WHEN @lin = 5 THEN 480 ELSE 360 END;
    DECLARE @pl_cmx VARCHAR(10) = CASE WHEN @pl_cm = 45 THEN 'REFERENCIA' WHEN @pl_cm = 0 THEN 'NINGUNO' ELSE 'FORMATO' END;
    DECLARE @pl_pv BIT = 0;
    IF @pl_pfin >= '2026-10-01T05:00:00' AND @pl_prevdone = 0 AND @pl_cm > 0 BEGIN SET @pl_pv = 1; SET @pl_prevdone = 1; IF @pl_cm < 360 SET @pl_cm = 360; END   -- preventivo trimestral en la primera parada desde el 01/10 (>= 6 h)
    DECLARE @pl_m2 DECIMAL(14, 2) = CASE WHEN @pl_seq = 0 AND @pl_fm2 IS NOT NULL THEN @pl_fm2 ELSE (SELECT m2 FROM #prod WHERE pid = @pl_np) END;
    DECLARE @pl_ini DATETIME2(0) = DATEADD(MINUTE, @pl_cm, @pl_pfin), @pl_dur INT = CAST(CEILING(@pl_m2 / (SELECT ritmo FROM #prod WHERE pid = @pl_np) * 24.0) AS INT) * 60;   -- horas completas de marcha
    DECLARE @pl_fin DATETIME2(0) = DATEADD(MINUTE, @pl_dur, @pl_ini), @pl_ymn CHAR(4) = FORMAT(DATEADD(HOUR, -5, @pl_ini), 'yyMM');
    SET @pl_seq += 1;
    INSERT #lot (linea, seq, cod, pid, producto, formato, ancho, largo, area, m2, pz, cambio, cambio_min, prev, l0, ini, fin, pct1, pct2)
    SELECT @lin, @pl_seq, CONCAT('L', @lin, '-', @pl_ymn, '-', RIGHT(CONCAT('0', (SELECT COUNT(*) FROM #lot x WHERE x.linea = @lin AND LEFT(x.cod, 7) = CONCAT('L', @lin, '-', @pl_ymn)) + 1 + CASE WHEN @pl_ymn = @pl_ym THEN @pl_nn0 ELSE 0 END), 2)),
           p.pid, p.nombre, p.formato, p.ancho, p.largo, p.area, @pl_m2, CAST(ROUND(@pl_m2 / p.area, 0) AS INT), @pl_cmx, @pl_cm, @pl_pv, @pl_pfin, @pl_ini, @pl_fin, 0.92, 0.06
    FROM #prod p WHERE p.pid = @pl_np;
    SET @pl_pid = @pl_np; SET @pl_pfin = @pl_fin;
END
-- Fin de datos de la linea en esta corrida y rango de dias de Colombia a minar
DECLARE @l0run DATETIME2(0) = CASE WHEN @sl0 = 'AUTO' THEN COALESCE((SELECT MAX(li.instante) FROM dbo.LecturasInversor5min li JOIN dbo.Tomas tm ON tm.toma_num = li.toma_num JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id WHERE cj.linea = @lin), (SELECT MIN(l0) FROM #lot))
                                   ELSE DATETIMEFROMPARTS(LEFT(@sl0, 4), SUBSTRING(@sl0, 5, 2), SUBSTRING(@sl0, 7, 2), SUBSTRING(@sl0, 9, 2), SUBSTRING(@sl0, 11, 2), 0, 0) END;
DECLARE @lf DATETIME2(0) = (SELECT MAX(fin) FROM #lot);
IF @lf IS NULL OR @lf > @t1 SET @lf = @t1;
IF @modo = 'cuenta' AND DATEADD(HOUR, 5, CAST(DATEADD(DAY, 2, CAST(DATEADD(HOUR, -5, @l0run) AS DATE)) AS DATETIME2(0))) < @lf SET @lf = DATEADD(HOUR, 5, CAST(DATEADD(DAY, 2, CAST(DATEADD(HOUR, -5, @l0run) AS DATE)) AS DATETIME2(0)));   -- cuenta: 2 dias
DECLARE @dia0 DATE = CAST(DATEADD(HOUR, -5, @l0run) AS DATE), @dia1 DATE = DATEADD(DAY, 1, CAST(DATEADD(HOUR, -5, DATEADD(SECOND, -1, CASE WHEN @lf > @l0run THEN @lf ELSE DATEADD(MINUTE, 5, @l0run) END)) AS DATE));
DECLARE @dia_fin DATE = @dia1, @ncajas INT = 10;
DECLARE @rev_desde DATETIME2(0) = DATEADD(HOUR, 5, CAST(@dia0 AS DATETIME2(0))), @rev_hasta DATETIME2(0) = DATEADD(HOUR, 5, CAST(@dia1 AS DATETIME2(0)));   -- rango de la revision (derivados)
-- Paros NO programados (1 o 2 por lote, 30-150 min, causas FALTA_ESMALTE / FALLA_MECANICA / FALLA_ELECTRICA): la linea para conectada (los CEROS siguen enviando con seg_marcha 0) y no hay piezas.
CREATE TABLE #paro (linea INT NOT NULL, seq INT NOT NULL, n INT NOT NULL, ini DATETIME2(0) NOT NULL, fin DATETIME2(0) NOT NULL, causa VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL, PRIMARY KEY (linea, seq, n));
INSERT #paro (linea, seq, n, ini, fin, causa)
SELECT l.linea, l.seq, v.i, DATEADD(MINUTE, x.st, l.ini), DATEADD(MINUTE, x.st + x.du, l.ini), CHOOSE(1 + H(l.linea, l.seq, v.i, 4) % 3, 'FALTA_ESMALTE', 'FALLA_MECANICA', 'FALLA_ELECTRICA')
FROM #lot l JOIN (VALUES (1), (2)) v(i) ON v.i <= 1 + H(l.linea, l.seq, 1) % 2
CROSS APPLY (SELECT du = 30 + 5 * (H(l.linea, l.seq, v.i, 2) % 25), dm = DATEDIFF(MINUTE, l.ini, l.fin)) d
CROSS APPLY (SELECT st = 5 * ((d.dm * v.i / 3 + H(l.linea, l.seq, v.i, 3) % 600 - 300) / 5), du = d.du) x;
-- Fallas mayores = correctivo (falla que cruza el 30 % -> MANTENIMIENTO -> relevo desde el banco). tf = hora de la falla (el CERO sale +15 min, entra otro a +65 min). tf calculado para que la regla del 30 % cruce ~ en la fecha de PLAN.md
-- (cruza ~9 dias antes de tf con la rampa de 20_lecturas): CERO-060 L2 (temp.) ~15/09, CERO-069 L2 (corriente) ~05/10, CERO-064 L6 (temp.) ~25/10, CERO-002 L5 (temp.) ~08/11. codigo/bits: oC = 7/1, oH1 = 10/8. ESTIMADO: la comprobacion regla30 imprime el cruce real.
CREATE TABLE #falla (cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL PRIMARY KEY, tf DATETIME2(0) NOT NULL, codigo INT NOT NULL, bits INT NOT NULL, pmax FLOAT NOT NULL, pc INT NOT NULL, linea INT NOT NULL);
INSERT #falla (cod, tf, codigo, bits, pmax, pc, linea) VALUES ('CERO-060', '2026-09-19T14:55:00', 10, 8, 0.92, 10, 2), ('CERO-069', '2026-10-01T14:55:00', 7, 1, 0.92, 90, 2),
                                                           ('CERO-064', '2026-11-04T14:55:00', 10, 8, 0.92, 10, 6), ('CERO-002', '2026-11-20T14:55:00', 10, 8, 0.92, 10, 5);
DELETE FROM #falla WHERE linea <> @lin;
-- Leves: episodios de len ventanas por casilla de 1 h con prob. p = p0 + (p1 - p0) x min(1, (dia - dnA) / rampa) entre los dias dnA..dnZ (dn = dias desde 01/07). Fraccion marcada ~ p x len / 12.
-- pri = 1: CERO que no debe quedar fuera de marcha (se elige primero). Las 4 «cerca del 30 %» (053D L2 ~27, 008 L3 ~25, 041 L5 ~26, 036 L6 ~24 al 30/11, posible mantenimiento): fraccion ~0,27-0,30 (p x 5 / 12) desde agosto sobre el ~3 % de julio. ESTIMADO.
CREATE TABLE #lv (cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL, tipo CHAR(1) NOT NULL, p0 FLOAT NOT NULL, p1 FLOAT NOT NULL, len INT NOT NULL, dnA INT NOT NULL, dnZ INT NOT NULL, rampa INT NOT NULL, pri BIT NOT NULL, PRIMARY KEY (cod, dnA));
INSERT #lv (cod, tipo, p0, p1, len, dnA, dnZ, rampa, pri) SELECT v.cod, v.tipo, v.p0, v.p1, 5, v.dnA, 200, v.rampa, 1 FROM (VALUES
    ('CERO-053', 'T', 0.15, 0.74, 31, 30), ('CERO-008', 'T', 0.13, 0.70, 42, 34), ('CERO-041', 'C', 0.10, 0.72, 27, 33), ('CERO-036', 'C', 0.10, 0.65, 11, 49)) v(cod, tipo, p0, p1, dnA, rampa)
    WHERE v.cod IN (SELECT e.codigo FROM dbo.TomaInversorHistorial h JOIN dbo.Tomas t ON t.toma_id = h.toma_id JOIN dbo.CajasInversores cj ON cj.caja_id = t.caja_id JOIN dbo.Equipos e ON e.equipo_id = h.equipo_id WHERE cj.linea = @lin);
CREATE TABLE #lvfijo (cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL, ini DATETIME2(0) NOT NULL, len INT NOT NULL, tipo CHAR(1) NOT NULL, PRIMARY KEY (cod, ini));
CREATE TABLE #pri (cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL PRIMARY KEY);
INSERT #pri SELECT cod FROM #falla UNION SELECT cod FROM #lv WHERE pri = 1;
-- CEROS EN MARCHA por lote: de los CEROS en las tomas de la linea al inicio del lote, los 'dobles' dobles y (puestos - dobles) sencillos, primero los de #pri y los que entraron por relevo; el resto queda conectado y APAGADO (solo sonda).
-- Los que entran por falla (motivo «MINADO MENSUAL: falla entra») marchan desde su entrada hasta el fin de su fila de historial.
CREATE TABLE #set (cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL, desde DATETIME2(0) NOT NULL, hasta DATETIME2(0) NOT NULL);
INSERT #set (cod, desde, hasta)
SELECT q.cod, q.l0, q.fin FROM (
    SELECT l.l0, l.fin, e.codigo AS cod, c.n, p.dobles AS nd, p.puestos - p.dobles AS ns,
           ROW_NUMBER() OVER (PARTITION BY l.seq, c.n ORDER BY ISNULL(pr.pri, 1), CASE WHEN c.ent = 1 THEN 0 ELSE 1 END, e.codigo) AS rk
    FROM #lot l JOIN #prod p ON p.pid = l.pid
    CROSS APPLY (SELECT h.equipo_id, COUNT(*) AS n, MAX(CASE WHEN h.motivo LIKE N'MINADO MENSUAL: cambio entra%' THEN 1 ELSE 0 END) AS ent
                 FROM dbo.TomaInversorHistorial h JOIN dbo.Tomas t ON t.toma_id = h.toma_id JOIN dbo.CajasInversores cj ON cj.caja_id = t.caja_id
                 WHERE cj.linea = @lin AND h.equipo_id IS NOT NULL AND h.desde <= l.ini AND ISNULL(h.hasta, '9999-12-31') > l.ini GROUP BY h.equipo_id) c
    JOIN dbo.Equipos e ON e.equipo_id = c.equipo_id AND e.codigo LIKE 'CERO-%' LEFT JOIN (SELECT cod, CAST(0 AS INT) AS pri FROM #pri) pr ON pr.cod = e.codigo) q
WHERE (q.n = 2 AND q.rk <= q.nd) OR (q.n = 1 AND q.rk <= q.ns);
INSERT #set (cod, desde, hasta)
SELECT e.codigo, h.desde, ISNULL(h.hasta, '9999-12-31') FROM dbo.TomaInversorHistorial h JOIN dbo.Tomas t ON t.toma_id = h.toma_id JOIN dbo.CajasInversores cj ON cj.caja_id = t.caja_id JOIN dbo.Equipos e ON e.equipo_id = h.equipo_id
WHERE cj.linea = @lin AND h.motivo LIKE N'MINADO MENSUAL: falla entra%';
-- Leves suaves (<= 8 %): 2 CEROS en marcha por lote (que no sean #pri) con p .06 -> .10 de 4 ventanas durante el lote
INSERT #lv (cod, tipo, p0, p1, len, dnA, dnZ, rampa, pri)
SELECT s.cod, CASE WHEN H(s.cod, s.seq) % 2 = 0 THEN 'T' ELSE 'C' END, 0.06, 0.10, 4, DATEDIFF(DAY, @dn_base, CAST(DATEADD(HOUR, -5, s.ini) AS DATE)), DATEDIFF(DAY, @dn_base, CAST(DATEADD(HOUR, -5, s.fin) AS DATE)), 40, 0
FROM (SELECT z.cod, l.seq, l.ini, l.fin, ROW_NUMBER() OVER (PARTITION BY l.seq ORDER BY H(z.cod, l.seq, 9)) AS o FROM #lot l JOIN #set z ON z.desde = l.l0 AND z.hasta = l.fin WHERE z.cod NOT IN (SELECT cod FROM #pri)) s
WHERE s.o <= 2 AND NOT EXISTS (SELECT 1 FROM #lv x WHERE x.cod = s.cod AND x.dnA = DATEDIFF(DAY, @dn_base, CAST(DATEADD(HOUR, -5, s.ini) AS DATE)));
