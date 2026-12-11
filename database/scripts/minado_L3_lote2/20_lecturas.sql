-- 20_lecturas.sql (minado L3 lote 2): lecturas de 5 min y sesiones de L3, dia a dia (dia de Colombia = D 05:00 .. D+1 05:00 UTC), con sp_vx_captura_lote_recibir (formato B, SIMULADA; el CERO lo ubica la SONDA)
-- y sp_vx_sesiones_revisar. Basado en minado_L2_lote2/20_lecturas.sql. Todo parametro sale de plan.inc.sql.
--  * Lecturas desde @l0 (16/07 13:00 UTC, fin del lote L3-2607-01) hasta el fin del lote (11/08 13:45 UTC). 13:00-13:45 = cambio de REFERENCIA: los CEROS en marcha consumen y NO hay piezas; desde 13:45 corre el lote.
--  * CEROS EN MARCHA (059D, 008, 065, 004, 023, 025): lectura completa del inversor + sonda. 059, 008 y 065 siguen sus contadores de julio; 004, 023 y 025 (apagados en julio) arrancan a las 13:05 con un arranque normal.
--  * CEROS CONECTADOS Y APAGADOS (070D, 040, 046, 055; tabla #off): NO envian lecturas del inversor ni del motor. Su UNICA senal es la sonda: cada ventana de 5 min llega con sonda_rom + temperatura del motor (ambiente), seg_marcha = 0 y el resto
--    de columnas del inversor NULL (el procedimiento exige seg_marcha 0..300; lo demas es opcional). Asi la sonda informa al nodo de la caja que CERO esta conectado en esa toma (equipo_num por la regla de sonda V032).
--  * Los 10 nodos de L3 (L3-C01..C10, nodos 59..68) envian SALUD TODO el rango @l0 -> fin del lote (aunque la caja no tenga CERO en marcha). Solo el nodo del sensor de piezas (es_sensor_piezas, L3-C10) envia piezas.
--  * Motores de tramo (MT): no se simulan (como en el lote 2 de L2); en julio si se simularon.
--  * PIEZAS: 1.227.778 repartidas en las ventanas (inicio del lote, fin], suma exacta. Antes del inicio (cambio de referencia), 0.
--  * Anomalias leves (#lv): 008 (temperatura) y 065 (corriente) con ritmo calibrado con julio y creciente, sin llegar al 30 %. Sin fallas mayores ni episodios fijos. La regla del 30 % se comprueba al final.
--  * MODO = cuenta: solo 2 dias (16 y 17/07); corre dentro de la transaccion externa de corre.sh (que hace ROLLBACK). MODO = completa: todo; una transaccion POR DIA.
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
--#INCLUDE plan.inc.sql
DECLARE @modo VARCHAR(10) = '$(MODO)';
--#INCLUDE errores_ini.inc.sql
IF (SELECT COUNT(*) FROM dbo.ProduccionLotes l JOIN #plan p ON p.linea = l.linea AND p.ini = l.inicio_prog AND p.fin = l.fin_prog) <> 1 OR (SELECT COUNT(*) FROM dbo.Usuarios WHERE username = 'admin') <> 1
    THROW 50002, N'Falta el lote del plan (etapa 10) o el admin.', 1;
IF EXISTS (SELECT 1 FROM dbo.LecturasInversor5min li JOIN dbo.Tomas tm ON tm.toma_num = li.toma_num JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id WHERE cj.linea = @lin AND li.instante > @l0 AND li.instante <= @t1)
    THROW 50005, N'Ya hay lecturas de la linea despues de @l0.', 1;
IF NOT EXISTS (SELECT 1 FROM dbo.LecturasInversor5min li JOIN dbo.Tomas tm ON tm.toma_num = li.toma_num JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id WHERE cj.linea = @lin AND li.instante = @l0)
    THROW 50002, N'No hay lectura de la linea en @l0 (fin del lote anterior).', 1;
-- Cajas con nodo: TODAS las de la linea (las 10 envian salud todo el rango; una caja sin CERO solo envia salud; la del sensor de piezas, ademas piezas)
CREATE TABLE #cj (caja VARCHAR(8) COLLATE DATABASE_DEFAULT PRIMARY KEY, nodo_num SMALLINT, disp VARCHAR(50) COLLATE DATABASE_DEFAULT, mac VARCHAR(12) COLLATE DATABASE_DEFAULT, bssid VARCHAR(12) COLLATE DATABASE_DEFAULT, linea INT NOT NULL, l_ini DATETIME2(0) NOT NULL, l_fin DATETIME2(0) NOT NULL, sensor BIT NOT NULL);
INSERT #cj (caja, nodo_num, disp, mac, bssid, linea, l_ini, l_fin, sensor)
SELECT c.codigo, n.nodo_num, d.codigo, n.mac,
       (SELECT TOP (1) p.bssid FROM dbo.Lineas l JOIN dbo.PuntosAcceso p ON p.planta_id = l.planta_id AND p.lado_valor_id = l.lado_valor_id AND p.activo = 1 WHERE l.linea_id = c.linea_id ORDER BY p.nombre), c.linea, pl.l0, pl.fin, c.es_sensor_piezas
FROM dbo.CajasInversores c JOIN #plan pl ON pl.linea = c.linea JOIN dbo.AsignacionNodoCaja a ON a.caja_id = c.caja_id AND a.hasta IS NULL JOIN dbo.Nodos n ON n.nodo_id = a.nodo_id JOIN dbo.Dispositivos d ON d.dispositivo_id = n.dispositivo_id
WHERE c.linea = @lin;
IF (SELECT COUNT(*) FROM #cj) <> @ncajas OR EXISTS (SELECT 1 FROM #cj WHERE bssid IS NULL) OR (SELECT COUNT(*) FROM #cj WHERE sensor = 1) <> 1 THROW 50001, N'Se esperaban 10 cajas con nodo y punto de acceso (todas las de L3) y una sola con sensor de piezas.', 1;
-- Calendario de la linea: debe estar ACTIVA todo el periodo (nada de lecturas en linea apagada)
IF EXISTS (SELECT 1 FROM #plan p WHERE NOT EXISTS (SELECT 1 FROM dbo.CalendarioLineas c JOIN dbo.Lineas l ON l.linea_id = c.linea_id WHERE l.numero = p.linea AND c.estado = 'ACTIVA' AND c.desde <= p.l0 AND (c.hasta IS NULL OR c.hasta >= p.fin)))
    THROW 50003, N'La linea no esta ACTIVA durante el periodo en el calendario.', 1;
-- Horario de tomas: que CERO/motor lee cada toma en cada momento (historial, tras la etapa 15)
CREATE TABLE #sch (toma_num SMALLINT NOT NULL, caja VARCHAR(8) COLLATE DATABASE_DEFAULT NOT NULL, desde DATETIME2(0) NOT NULL, hasta DATETIME2(0) NOT NULL, cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL,
                   tipo VARCHAR(4) NOT NULL, prog INT NOT NULL, fp FLOAT NOT NULL, rom VARCHAR(16) COLLATE DATABASE_DEFAULT NULL, linea INT NOT NULL);
INSERT #sch (toma_num, caja, desde, hasta, cod, tipo, prog, fp, rom, linea)
SELECT t.toma_num, c.codigo, h.desde, ISNULL(h.hasta, '9999-12-31'), e.codigo, CASE WHEN e.codigo LIKE 'MT-%' THEN 'MT' ELSE 'CERO' END,
       -- corriente programada del inversor; el de los motores de tramo no la tiene cargada: se usa la nominal de su placa (supuesto, no se escribe en la base)
       ISNULL(i.corriente_motor_programada_ca, CAST(ROUND(mo.corriente_nominal_a * 100, 0) AS INT)), mo.factor_potencia, r.rom, c.linea
FROM dbo.TomaInversorHistorial h JOIN dbo.Tomas t ON t.toma_id = h.toma_id JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id AND c.linea = @lin
JOIN dbo.Inversores i ON i.inversor_id = h.inversor_id JOIN dbo.Motores mo ON mo.motor_id = h.motor_id JOIN dbo.Equipos e ON e.equipo_id = h.equipo_id
OUTER APPLY (SELECT TOP (1) s.rom FROM dbo.EquipoMotorHistorial mh JOIN dbo.AsignacionSondaCero a ON a.equipo_id = mh.equipo_id AND a.hasta IS NULL AND a.funcion_motor_id = mh.funcion_motor_id
             JOIN dbo.Sondas s ON s.sonda_id = a.sonda_id WHERE mh.equipo_id = h.equipo_id AND mh.motor_id = h.motor_id AND mh.fecha_fin IS NULL) r
WHERE h.equipo_id IS NOT NULL AND h.desde < @t1 AND ISNULL(h.hasta, '9999-12-31') > @l0 AND e.codigo IN (SELECT cod FROM #set UNION SELECT cod FROM #off);
IF EXISTS (SELECT 1 FROM #sch WHERE rom IS NULL OR prog IS NULL OR fp IS NULL) THROW 50010, N'Hay tomas con equipo sin sonda, sin corriente o sin fp (no se inventa).', 1;
IF (SELECT COUNT(DISTINCT cod) FROM #sch WHERE tipo = 'CERO') <> @nceros + @napag OR (SELECT COUNT(DISTINCT toma_num) FROM #sch) <> @ntomas THROW 50011, N'Se esperaban 10 CEROS en 12 tomas (6 en marcha: 059D, 008, 065, 004, 023, 025; 4 apagados: 070D, 040, 046, 055).', 1;
CREATE TABLE #tm (toma_num SMALLINT PRIMARY KEY, caja VARCHAR(8) COLLATE DATABASE_DEFAULT NOT NULL, linea INT NOT NULL, l_ini DATETIME2(0) NOT NULL, l_fin DATETIME2(0) NOT NULL);
INSERT #tm SELECT DISTINCT s.toma_num, s.caja, s.linea, p.l0, p.fin FROM #sch s JOIN #plan p ON p.linea = s.linea;
CREATE TABLE #k (k INT PRIMARY KEY);
INSERT #k SELECT TOP (289) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 FROM sys.all_objects a CROSS JOIN sys.all_objects b;
-- Episodios de anomalias por CERO y dia de Colombia (dn = dias desde 01/07). Cada dia tiene 24 casillas de 1 h (12 ventanas) para los CERO que fallan y de 4 ventanas para el resto.
CREATE TABLE #fa (cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL PRIMARY KEY, tf DATETIME2(0) NOT NULL, codigo INT NOT NULL, bits INT NOT NULL, pmax FLOAT NOT NULL, pc INT NOT NULL, dnf INT NOT NULL, kf INT NOT NULL);
INSERT #fa SELECT f.cod, f.tf, f.codigo, f.bits, f.pmax, f.pc, DATEDIFF(DAY, '2026-07-01', CAST(DATEADD(HOUR, -5, f.tf) AS DATE)),
       DATEDIFF(MINUTE, DATEADD(HOUR, 5, CAST(CAST(DATEADD(HOUR, -5, f.tf) AS DATE) AS DATETIME2(0))), f.tf) / 5 FROM #falla f;
CREATE TABLE #ep (cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL, dn INT NOT NULL, kd INT NOT NULL, len INT NOT NULL, tipo CHAR(1) NOT NULL, hh INT NOT NULL, PRIMARY KEY (cod, dn, kd));
;WITH d AS (SELECT TOP (70) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS dn FROM sys.all_objects),
      c AS (SELECT DISTINCT cod FROM #sch WHERE tipo = 'CERO' AND cod IN (SELECT cod FROM #set)),   -- solo los CEROS en marcha tienen episodios
      j AS (SELECT TOP (24) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS j FROM sys.all_objects),
      r AS (SELECT c.cod, d.dn, j.j, f.dnf, f.pc, l.tipo AS ltipo,
                   CASE WHEN f.cod IS NOT NULL THEN CASE WHEN d.dn <= f.dnf THEN f.pmax * POWER((d.dn + 1.0) / (f.dnf + 1), 1.6) ELSE 0 END
                        WHEN l.cod IS NOT NULL THEN l.p0 + (l.p1 - l.p0) * (d.dn - l.dn0) / (DATEDIFF(DAY, @dia0, @dia_fin) * 1.0) ELSE 0.0004 END AS p
            FROM c CROSS JOIN d CROSS JOIN j LEFT JOIN #fa f ON f.cod = c.cod LEFT JOIN #lv l ON l.cod = c.cod)
INSERT #ep (cod, dn, kd, len, tipo, hh)
SELECT r.cod, r.dn, CASE WHEN r.dnf IS NOT NULL THEN 1 + 12 * r.j ELSE 1 + 12 * r.j + H(r.cod, r.dn, r.j, 311) % 8 END, CASE WHEN r.dnf IS NOT NULL THEN 12 ELSE 4 END,
       CASE WHEN r.dnf IS NOT NULL THEN CASE WHEN H(r.cod, r.dn, r.j, 302) % 100 < r.pc THEN 'C' ELSE 'T' END WHEN r.ltipo = 'M' THEN CASE WHEN H(r.cod, r.dn, r.j, 302) % 100 < 15 THEN 'C' ELSE 'T' END WHEN r.ltipo IS NOT NULL THEN r.ltipo ELSE CASE WHEN H(r.cod, r.dn, r.j, 302) % 2 = 0 THEN 'C' ELSE 'T' END END,
       H(r.cod, r.dn, r.j, 303)
FROM r WHERE H(r.cod, r.dn, r.j, 310) % 100000 < r.p * 100000 AND r.dn BETWEEN DATEDIFF(DAY, @dn_base, @dia0) AND DATEDIFF(DAY, @dn_base, @dia1);
-- Episodios fijos (leve nueva): dia y ventana de Colombia a partir de la hora UTC
INSERT #ep (cod, dn, kd, len, tipo, hh)
SELECT x.cod, DATEDIFF(DAY, @dn_base, CAST(DATEADD(HOUR, -5, x.ini) AS DATE)), DATEDIFF(MINUTE, DATEADD(HOUR, 5, CAST(CAST(DATEADD(HOUR, -5, x.ini) AS DATE) AS DATETIME2(0))), x.ini) / 5 + 1, x.len, x.tipo, 2
FROM #lvfijo x WHERE x.cod IN (SELECT cod FROM #sch WHERE tipo = 'CERO')
  AND NOT EXISTS (SELECT 1 FROM #ep e WHERE e.cod = x.cod AND e.dn = DATEDIFF(DAY, @dn_base, CAST(DATEADD(HOUR, -5, x.ini) AS DATE)) AND e.kd = DATEDIFF(MINUTE, DATEADD(HOUR, 5, CAST(CAST(DATEADD(HOUR, -5, x.ini) AS DATE) AS DATETIME2(0))), x.ini) / 5 + 1);
-- Falla: ventanas F (oC / oH1) en kf..kf+2; se limpian los episodios de despues y los cercanos, y se agrega el precursor
INSERT #ep (cod, dn, kd, len, tipo, hh) SELECT f.cod, f.dnf, f.kf, 3, 'F', 0 FROM #fa f;
DELETE e FROM #ep e JOIN #fa f ON f.cod = e.cod WHERE e.tipo <> 'F' AND (e.dn > f.dnf OR (e.dn = f.dnf AND e.kd < f.kf + 7 AND e.kd + e.len > f.kf - 12));
INSERT #ep (cod, dn, kd, len, tipo, hh) SELECT f.cod, f.dnf, f.kf - 3, 2, 'C', 2 FROM #fa f;
DECLARE @nep INT = (SELECT COUNT(*) FROM #ep), @nfa INT = (SELECT COUNT(*) FROM #fa), @nlv INT = (SELECT COUNT(*) FROM #lv);
PRINT '# episodios de anomalias: total=' + CAST(@nep AS VARCHAR(8)) + ' (CEROS con falla=' + CAST(@nfa AS VARCHAR(2)) + ', leves=' + CAST(@nlv AS VARCHAR(2)) + ')';
CREATE TABLE #res (recibidas INT, nuevas INT, duplicadas INT, mediciones INT, ventanas_nodo INT, eventos INT, omitidas INT);
CREATE TABLE #ses (nuevas INT, actualizadas INT, cerradas INT, abiertas INT, huerfanas_nuevas INT, asignadas_por_historial INT);
DECLARE @dia DATE = @dia0, @dfin DATE = @dia1, @d0 DATETIME2(0), @d1 DATETIME2(0), @ini DATETIME2(0);
DECLARE @li DATETIME2(0), @lf DATETIME2(0), @caja VARCHAR(8), @nn SMALLINT, @disp VARCHAR(50), @mac VARCHAR(12), @j NVARCHAR(MAX), @nl INT, @tot BIGINT = 0, @tev INT = 0;
WHILE @dia < @dfin
BEGIN
    SET @d0 = DATEADD(HOUR, 5, CAST(@dia AS DATETIME2(0))); SET @d1 = DATEADD(DAY, 1, @d0); SET @ini = SYSDATETIME(); SET @nl = 0;
    BEGIN TRAN;
    DROP TABLE IF EXISTS #zR; DROP TABLE IF EXISTS #zV; DROP TABLE IF EXISTS #NV; DROP TABLE IF EXISTS #bef; DROP TABLE IF EXISTS #zE; DROP TABLE IF EXISTS #PZ;
    -- Rejilla toma x ventana (k = 0 es la ventana anterior, solo para detectar el arranque y el cambio de referencia)
    SELECT m.toma_num, m.caja, k.k, a.t, x.kk, x.dayno, x.dn, s.cod, s.tipo, s.prog, s.fp, s.rom,
           CASE WHEN s.cod IS NULL THEN 0 ELSE 1 END AS enviada,
           m.linea AS per,
           CAST(NULL AS CHAR(1)) AS ep_tipo, CAST(0 AS INT) AS ep_j, CAST(0 AS INT) AS ep_hh,
           CAST(0 AS BIT) AS run, CAST(0 AS FLOAT) AS cf, CAST(0 AS TINYINT) AS arr, CAST(0 AS INT) AS ref, CAST(0 AS INT) AS ref_ant
    INTO #zR
    FROM #tm m CROSS JOIN #k k
    CROSS APPLY (SELECT DATEADD(MINUTE, 5 * k.k, @d0) AS t) a
    CROSS APPLY (SELECT DATEDIFF(MINUTE, '2000-01-01', a.t) / 5 AS kk,
                        DATEDIFF(DAY, '2000-01-01', @dia) - CASE WHEN k.k = 0 THEN 1 ELSE 0 END AS dayno,
                        DATEDIFF(DAY, '2026-07-01', @dia) - CASE WHEN k.k = 0 THEN 1 ELSE 0 END AS dn) x
    OUTER APPLY (SELECT TOP (1) q.cod, q.tipo, q.prog, q.fp, q.rom FROM #sch q WHERE q.toma_num = m.toma_num AND q.desde <= a.t AND q.hasta > a.t AND a.t > m.l_ini AND a.t <= m.l_fin ORDER BY q.desde DESC) s;
    CREATE UNIQUE CLUSTERED INDEX ix_R ON #zR (toma_num, k);
    UPDATE r SET ep_tipo = e.tipo, ep_j = r.k - e.kd, ep_hh = e.hh FROM #zR r JOIN #ep e ON e.cod = r.cod AND e.dn = r.dn AND r.k >= 1 AND r.k >= e.kd AND r.k < e.kd + e.len;
    -- consumo creciente (hasta +12 %, sin llegar al umbral de 2,40 A) en el CERO que va a fallar: fraccion del tiempo transcurrido desde el arranque del lote hasta la falla, al cuadrado
    UPDATE r SET cf = 0.12 * POWER(CASE WHEN r.t <= m.l_ini THEN 0.0 ELSE DATEDIFF(MINUTE, m.l_ini, r.t) * 1.0 / DATEDIFF(MINUTE, m.l_ini, f.tf) END, 2)
    FROM #zR r JOIN #tm m ON m.toma_num = r.toma_num JOIN #fa f ON f.cod = r.cod WHERE r.t < f.tf;
    -- marcha: linea encendida (per no NULL) y (motor de tramo, o CERO del conjunto del periodo), sin falla ni paro corto (5 % de los CERO-dia sin anomalias: 2-3 ventanas)
    UPDATE r SET run = CASE WHEN r.enviada = 1 AND r.per IS NOT NULL
                            AND (r.tipo = 'MT' OR EXISTS (SELECT 1 FROM #set z WHERE z.per = r.per AND z.cod = r.cod))
                            AND ISNULL(r.ep_tipo, 'x') <> 'F'
                            AND NOT (r.tipo = 'CERO' AND H(r.toma_num, r.dayno, 5) % 100 < 5 AND r.k >= 30 + H(r.toma_num, r.dayno, 6) % 240 AND r.k < 30 + H(r.toma_num, r.dayno, 6) % 240 + 2 + H(r.toma_num, r.dayno, 7) % 2
                                    AND NOT EXISTS (SELECT 1 FROM #ep e WHERE e.cod = r.cod AND e.dn = r.dn))
                       THEN 1 ELSE 0 END
    FROM #zR r;
    -- continuidad: en la ventana de @l0 (ya guardada, del lote anterior) el estado de marcha es el real de la base, para que no haya un arranque falso a las 13:05
    UPDATE r SET run = CASE WHEN EXISTS (SELECT 1 FROM dbo.LecturasInversor5min x WHERE x.toma_num = r.toma_num AND x.instante = r.t AND x.seg_marcha > 0) THEN 1 ELSE 0 END FROM #zR r JOIN #tm m ON m.toma_num = r.toma_num WHERE r.t = m.l_ini;
    ;WITH z AS (SELECT toma_num, k, run, LAG(run) OVER (PARTITION BY toma_num ORDER BY k) AS pr FROM #zR)
    UPDATE r SET arr = CASE WHEN z.run = 1 AND z.pr = 0 THEN 1 ELSE 0 END FROM #zR r JOIN z ON z.toma_num = r.toma_num AND z.k = r.k;
    -- Referencia de frecuencia: cambia una vez por semana por toma (sin relacion con lotes; origen DESCONOCIDO)
    UPDATE r SET ref = 4400 + 10 * (H(r.toma_num, r.dayno / 7, 8) % 101) FROM #zR r;
    ;WITH z AS (SELECT toma_num, k, ref, LAG(ref) OVER (PARTITION BY toma_num ORDER BY k) AS pr FROM #zR)
    UPDATE r SET ref_ant = ISNULL(z.pr, z.ref) FROM #zR r JOIN z ON z.toma_num = r.toma_num AND z.k = r.k;
    -- Valores
    SELECT r.toma_num, r.caja, r.k, r.t, r.enviada, r.cod, r.tipo, r.prog, r.fp, r.per, r.cf, CASE WHEN r.k >= 1 THEN r.rom END AS sonda_rom,
        CAST(r.run * (CASE WHEN r.arr = 1 THEN 300 - 5 - H(r.toma_num, r.kk, 41) % 55 ELSE 300 END) AS INT) AS seg_marcha,
        CAST(r.arr AS INT) AS arranques,
        CAST(CASE WHEN r.ep_tipo = 'F' THEN 4 WHEN r.run = 1 THEN 1 ELSE 0 END AS INT) AS estado_bits,
        CAST(CASE WHEN r.ep_tipo = 'F' THEN ISNULL((SELECT TOP (1) f.bits FROM #fa f WHERE f.cod = r.cod), 8) ELSE 0 END AS INT) AS falla_bits,   -- registro 0021 del GA500: oC bit 0, oH1 bit 3
        CAST(CASE WHEN r.ref <> r.ref_ant AND r.k >= 1 THEN 1 ELSE 0 END AS INT) AS frec_cambios,
        r.ref AS frec_ref_chz,
        CAST(CASE WHEN r.run = 1 THEN r.ref + ROUND(n.n1 * 3, 0) ELSE 0 END AS INT) AS frec_prom_chz,
        CAST(CASE WHEN r.run = 1 THEN r.ref - 6 ELSE 0 END AS INT) AS frec_min_chz,
        CAST(CASE WHEN r.run = 1 THEN r.ref + 6 ELSE 0 END AS INT) AS frec_max_chz,
        CAST(CASE WHEN r.run = 1 THEN ROUND(r.prog * (0.60 + (r.ref - 4200) / 8000.0 + n.n2 * 0.02) * (1 + r.cf) * CASE WHEN r.ep_tipo = 'C' THEN 1.5 + 0.2 * (r.ep_hh % 100) / 100.0 ELSE 1.0 END, 0) ELSE 0 END AS INT) AS corr_prom_ca,
        CAST(CASE WHEN r.run = 1 THEN 550 + ROUND(n.n1 * 30, 0) ELSE 0 END AS INT) AS par_prom_dpct,
        CAST(CASE WHEN r.ep_tipo = 'C' AND r.run = 1 AND r.ep_hh % 2 = 0 THEN 1150 ELSE 0 END AS INT) AS sobrecarga_max_dpct,
        CAST(602 + (n.n3 + 1) * 18 AS INT) AS bus_dc_prom_v,
        CAST(CASE WHEN r.run = 1 THEN 40 + ROUND(n.n2 * 3, 0) ELSE 30 END AS INT) AS t_disipador_max_c,
        CAST(CASE WHEN r.ep_tipo = 'F' THEN 720 WHEN r.run = 1 AND r.ep_tipo = 'T' THEN 660 + 6 * r.ep_j
                  WHEN r.run = 1 THEN 380 + (r.ref - 4000) / 20 + ROUND(n.n1 * 10, 0) ELSE 300 + ROUND(n.n2 * 10, 0) END AS INT) AS temp_motor_prom_dc,
        CAST(NULL AS INT) AS anomalia_idx_m,
        CAST(CASE WHEN r.ep_tipo = 'F' THEN ISNULL((SELECT TOP (1) f.codigo FROM #fa f WHERE f.cod = r.cod), 10) ELSE 0 END AS INT) AS falla_codigo,
        CAST(CASE WHEN r.run = 1 AND r.ep_tipo = 'T' AND r.ep_j = 1 AND r.ep_hh % 4 = 0 THEN 4 ELSE 0 END AS INT) AS alarma_codigo,   -- oH2
        CAST(CASE WHEN r.arr = 1 THEN 1.10 + 0.30 * (H(r.toma_num, r.kk, 42) % 1000) / 1000.0 END AS FLOAT) AS f_pico,
        CAST(CASE WHEN r.run = 1 THEN 25 ELSE 5 END AS INT) AS dtmax
    INTO #zV
    FROM #zR r CROSS APPLY (SELECT n1 = (H(r.toma_num, r.kk, 31) % 2001 - 1000) / 1000.0, n2 = (H(r.toma_num, r.kk, 32) % 2001 - 1000) / 1000.0, n3 = (H(r.toma_num, r.kk, 33) % 2001 - 1000) / 1000.0) n
    WHERE r.k >= 0;
    ALTER TABLE #zV ADD corr_min_ca INT NULL, corr_max_ca INT NULL, corr_desv_ca INT NULL, corr_pico_arranque_ca INT NULL, volt_sal_prom_dv INT NULL, bus_dc_min_v INT NULL, pot_prom_w INT NULL, pot_max_w INT NULL,
                       energia_wh INT NULL, temp_motor_max_dc INT NULL, muestras INT NULL, kwh_contador_dkwh INT NULL, horas_oper_contador INT NULL, horas_vent_contador INT NULL, arranques_contador INT NULL;
    UPDATE #zV SET corr_min_ca = ROUND(corr_prom_ca * 0.94, 0), corr_max_ca = ROUND(corr_prom_ca * 1.07, 0), corr_desv_ca = ROUND(corr_prom_ca * (0.02 + 0.5 * cf), 0),
                  corr_pico_arranque_ca = CASE WHEN arranques = 1 THEN ROUND(corr_prom_ca * f_pico, 0) END,
                  volt_sal_prom_dv = CASE WHEN seg_marcha > 0 THEN ROUND(4400.0 * frec_prom_chz / 6000.0, 0) ELSE 0 END,
                  bus_dc_min_v = bus_dc_prom_v - CASE WHEN seg_marcha > 0 THEN 6 ELSE 2 END, muestras = seg_marcha, temp_motor_max_dc = temp_motor_prom_dc + dtmax;
    UPDATE #zV SET pot_prom_w = ROUND(1.732 * (volt_sal_prom_dv / 10.0) * (corr_prom_ca / 100.0) * fp, 0);
    UPDATE #zV SET pot_max_w = ROUND(pot_prom_w * 1.08, 0), energia_wh = ROUND(pot_prom_w * seg_marcha / 3600.0, 0);
    -- Contadores: inicial por toma + todo lo guardado antes de este dia + suma de las ventanas ENVIADAS de este dia
    SELECT toma_num, SUM(CAST(energia_wh AS BIGINT)) AS wh, SUM(CAST(seg_marcha AS BIGINT)) AS seg, SUM(CAST(arranques AS BIGINT)) AS arr INTO #bef FROM dbo.LecturasInversor5min WHERE instante <= CASE WHEN @d0 > @l0 THEN @d0 ELSE @l0 END GROUP BY toma_num;
    ;WITH c AS (SELECT toma_num, k, SUM(CASE WHEN enviada = 1 AND k >= 1 THEN CAST(energia_wh AS BIGINT) ELSE 0 END) OVER (PARTITION BY toma_num ORDER BY k ROWS UNBOUNDED PRECEDING) AS cw,
                       SUM(CASE WHEN enviada = 1 AND k >= 1 THEN CAST(seg_marcha AS BIGINT) ELSE 0 END) OVER (PARTITION BY toma_num ORDER BY k ROWS UNBOUNDED PRECEDING) AS cs,
                       SUM(CASE WHEN enviada = 1 AND k >= 1 THEN CAST(arranques AS BIGINT) ELSE 0 END) OVER (PARTITION BY toma_num ORDER BY k ROWS UNBOUNDED PRECEDING) AS ca FROM #zV)
    UPDATE v SET kwh_contador_dkwh = CAST(20000 + H(v.toma_num, 50) % 40000 + (ISNULL(b.wh, 0) + c.cw) / 100 AS INT), horas_oper_contador = CAST(1500 + H(v.toma_num, 51) % 3000 + (ISNULL(b.seg, 0) + c.cs) / 3600 AS INT),
                 horas_vent_contador = CAST(1700 + H(v.toma_num, 52) % 3000 + (ISNULL(b.seg, 0) + c.cs) / 3600 AS INT), arranques_contador = CAST(800 + H(v.toma_num, 53) % 800 + ISNULL(b.arr, 0) + c.ca AS INT)
    FROM #zV v JOIN c ON c.toma_num = v.toma_num AND c.k = v.k LEFT JOIN #bef b ON b.toma_num = v.toma_num;
    -- CEROS APAGADOS (#off): solo la sonda. Se anulan todas las columnas del inversor/motor; quedan seg_marcha = 0, arranques = 0, muestras = 0, estado_bits = 0 y la temperatura del motor (sonda).
    UPDATE v SET frec_cambios = 0, frec_ref_chz = NULL, frec_prom_chz = NULL, frec_min_chz = NULL, frec_max_chz = NULL, corr_prom_ca = NULL, corr_min_ca = NULL, corr_max_ca = NULL, corr_desv_ca = NULL, corr_pico_arranque_ca = NULL,
                 volt_sal_prom_dv = NULL, bus_dc_prom_v = NULL, bus_dc_min_v = NULL, pot_prom_w = NULL, pot_max_w = NULL, par_prom_dpct = NULL, sobrecarga_max_dpct = NULL, energia_wh = NULL,
                 kwh_contador_dkwh = NULL, horas_oper_contador = NULL, horas_vent_contador = NULL, arranques_contador = NULL, t_disipador_max_c = NULL, falla_codigo = NULL, alarma_codigo = NULL, falla_bits = NULL
    FROM #zV v WHERE v.cod IN (SELECT cod FROM #off);
    CREATE UNIQUE CLUSTERED INDEX ix_V ON #zV (caja, k, toma_num);
    -- Salud del nodo
    SELECT c.caja, k.k, x.kk, CAST(-(52 + H(c.nodo_num, 60) % 22) - H(c.nodo_num, x.kk, 61) % 9 + 4 AS INT) AS rssi_prom_dbm,
           CAST(-(52 + H(c.nodo_num, 60) % 22) - H(c.nodo_num, x.kk, 61) % 9 + 4 - 3 - H(c.nodo_num, x.kk, 62) % 8 AS INT) AS rssi_min_dbm,
           CAST(CASE WHEN H(c.nodo_num, x.kk, 63) % 3000 = 1 THEN 1 ELSE 0 END AS INT) AS reconexiones, CAST(8 + H(c.nodo_num, x.kk, 69) % 50 AS INT) AS seg_red,
           CAST((x.kk - p.kp) * 300 + 5 AS INT) AS uptime_s, CAST(CASE WHEN x.kk = p.kp THEN 3 END AS INT) AS causa_reinicio,
           CAST(8 + H(c.nodo_num, x.kk, 64) % 30 AS INT) AS latencia_ms, CAST(160 + H(c.nodo_num, x.kk, 65) % 25 AS INT) AS heap_libre_kb, CAST(38 + H(c.nodo_num, x.kk, 66) % 10 AS INT) AS t_nodo_c,
           CAST(5000 + H(c.nodo_num, x.kk, 67) % 60 AS INT) AS v_alim_mv, CAST(CASE WHEN H(c.nodo_num, x.kk, 68) % 1500 = 1 THEN 1 + H(c.nodo_num, x.kk, 71) % 3 ELSE 0 END AS INT) AS modbus_errores
    INTO #NV FROM #cj c CROSS JOIN #k k CROSS APPLY (SELECT DATEDIFF(MINUTE, '2000-01-01', DATEADD(MINUTE, 5 * k.k, @d0)) / 5 AS kk) x
    CROSS APPLY (SELECT x.kk - (x.kk + c.nodo_num * 37) % 4032 AS kp) p WHERE k.k >= 1;
    CREATE UNIQUE CLUSTERED INDEX ix_NV ON #NV (caja, k);
    -- Piezas del nodo del sensor: piezas del lote repartidas con suma exacta en las ventanas (inicio, fin]; antes del inicio (cambio de formato), 0
    SELECT k.k, CAST(CASE WHEN x.t > pl.ini AND x.t <= pl.fin THEN (CAST(pl.pz AS BIGINT) * ((DATEDIFF(MINUTE, pl.ini, x.t) / 5))) / (DATEDIFF(MINUTE, pl.ini, pl.fin) / 5) - (CAST(pl.pz AS BIGINT) * ((DATEDIFF(MINUTE, pl.ini, x.t) / 5) - 1)) / (DATEDIFF(MINUTE, pl.ini, pl.fin) / 5) ELSE 0 END AS INT) AS piezas
    INTO #PZ FROM #k k CROSS APPLY (SELECT DATEADD(MINUTE, 5 * k.k, @d0) AS t) x CROSS JOIN #plan pl WHERE k.k BETWEEN 1 AND 288;
    ALTER TABLE #PZ ADD obs_suma_ms INT NULL;
    UPDATE #PZ SET obs_suma_ms = piezas * (1800 + ABS(CHECKSUM(k, @dia)) % 800);
    DECLARE cn CURSOR LOCAL FAST_FORWARD FOR SELECT caja, nodo_num, disp, mac, l_ini, l_fin FROM #cj WHERE l_ini < @d1 AND l_fin > @d0 ORDER BY caja;
    OPEN cn; FETCH cn INTO @caja, @nn, @disp, @mac, @li, @lf;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @j = (
            SELECT CONVERT(VARCHAR(19), w.t, 126) AS instante, CONVERT(VARCHAR(19), DATEADD(SECOND, 1 + H(w.k, @nn, 60) % 6, w.t), 126) AS recibido_en,
                   JSON_QUERY((SELECT n.rssi_prom_dbm, n.rssi_min_dbm, c.bssid, CASE c.bssid WHEN '02A0B1000001' THEN 1 ELSE 6 END AS canal, n.reconexiones, CASE WHEN n.reconexiones > 0 THEN n.seg_red ELSE 0 END AS seg_sin_red,
                                      n.causa_reinicio, n.uptime_s, 0 AS cola, n.modbus_errores, n.latencia_ms, n.heap_libre_kb, n.t_nodo_c, n.v_alim_mv, CASE WHEN c.sensor = 1 THEN pz.piezas END AS piezas, CASE WHEN c.sensor = 1 THEN pz.obs_suma_ms END AS obs_suma_ms
                               FROM #NV n JOIN #cj c ON c.caja = n.caja JOIN #PZ pz ON pz.k = n.k WHERE n.caja = @caja AND n.k = w.k FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)) AS nodo,
                   JSON_QUERY((SELECT v.toma_num, v.sonda_rom, v.seg_marcha, v.arranques, v.muestras, v.estado_bits, v.falla_bits, v.frec_ref_chz, v.frec_prom_chz, v.frec_min_chz, v.frec_max_chz, v.frec_cambios,
                                      v.corr_prom_ca, v.corr_min_ca, v.corr_max_ca, v.corr_desv_ca, v.corr_pico_arranque_ca, v.volt_sal_prom_dv, v.bus_dc_prom_v, v.bus_dc_min_v, v.pot_prom_w, v.pot_max_w,
                                      v.par_prom_dpct, v.sobrecarga_max_dpct, v.energia_wh, v.kwh_contador_dkwh, v.horas_oper_contador, v.horas_vent_contador, v.arranques_contador, v.t_disipador_max_c,
                                      v.falla_codigo, v.alarma_codigo, v.temp_motor_prom_dc, v.temp_motor_max_dc, v.anomalia_idx_m, 0 AS calidad
                               FROM #zV v WHERE v.caja = @caja AND v.k = w.k AND v.enviada = 1 ORDER BY v.toma_num FOR JSON PATH)) AS tomas
            FROM (SELECT k.k, DATEADD(MINUTE, 5 * k.k, @d0) AS t FROM #k k WHERE k.k BETWEEN 1 AND 288 AND DATEADD(MINUTE, 5 * k.k, @d0) > @li AND DATEADD(MINUTE, 5 * k.k, @d0) <= @lf) w ORDER BY w.k FOR JSON PATH);
        DELETE #res;
        INSERT #res EXEC dbo.sp_vx_captura_lote_recibir @dispositivo_codigo = @disp, @lecturas = @j, @provenance = 'SIMULADA', @nodo_mac = @mac;
        SELECT @nl += nuevas, @tev += eventos FROM #res;
        FETCH cn INTO @caja, @nn, @disp, @mac, @li, @lf;
    END
    CLOSE cn; DEALLOCATE cn;
    DELETE #ses; INSERT #ses EXEC dbo.sp_vx_sesiones_revisar @desde = @d0, @hasta = @d1;
    COMMIT;
    SET @tot += @nl;
    PRINT '# ' + CONVERT(VARCHAR(10), @dia) + ' lecturas_nuevas=' + CAST(@nl AS VARCHAR(9)) + ' seg=' + CAST(DATEDIFF(SECOND, @ini, SYSDATETIME()) AS VARCHAR(9));
    SET @dia = DATEADD(DAY, 1, @dia);
END
-- Comprobaciones (NO detienen: van a #err_minado y de ahi a MinadoError). Solo en modo completa.
IF @modo = 'completa'
BEGIN
    INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle)   -- lecturas fuera de [arranque, fin] del lote de su linea
    SELECT N'ProduccionLotes', CONVERT(NVARCHAR(100), l.lote_id), '2026-07', CAST(p.ini AS DATETIME2(3)), 'GUARDA_MINADO_L2', LEFT(CONCAT(N'L', p.linea, N': ', COUNT(*), N' lecturas fuera de la ventana del lote.'), 400)
    FROM dbo.LecturasInversor5min li JOIN dbo.Tomas tm ON tm.toma_num = li.toma_num JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id JOIN #plan p ON p.linea = cj.linea
    JOIN dbo.ProduccionLotes l ON l.linea = p.linea AND l.inicio_prog = p.ini WHERE li.instante > p.l0 AND li.instante <= @t1 AND li.instante > p.fin GROUP BY l.lote_id, p.linea, p.ini;
    INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle)   -- las piezas del nodo del sensor no suman las del lote
    SELECT N'ProduccionLotes', CONVERT(NVARCHAR(100), l.lote_id), CONVERT(CHAR(7), DATEADD(HOUR, -5, p.ini), 120), CAST(p.ini AS DATETIME2(3)), 'GUARDA_MINADO_L2',
           LEFT(CONCAT(N'L', p.linea, N': piezas del nodo ', CAST(z.s AS VARCHAR(12)), N' vs ', CAST(p.pz AS VARCHAR(12)), N' del plan.'), 400)
    FROM #plan p JOIN dbo.ProduccionLotes l ON l.linea = p.linea AND l.inicio_prog = p.ini
    CROSS APPLY (SELECT ISNULL(SUM(CAST(pn.piezas AS BIGINT)), 0) AS s FROM dbo.LecturasPiezasNodo pn JOIN dbo.CajasInversores c ON c.caja_id = pn.caja_id WHERE c.linea = p.linea AND pn.instante > p.ini AND pn.instante <= p.fin) z WHERE z.s <> p.pz;
    -- Regla del 30 % (PORCENTAJE_EVENTO, sp_vx_estados_recalcular): ventanas en marcha con marca (temp > 65,0 C o corriente > 2,40 A) / ventanas en marcha, acumulado desde el arranque (ciclo)
    SELECT eq.codigo AS cod, li.instante, CASE WHEN li.seg_marcha > 0 THEN 1 ELSE 0 END AS enc, CASE WHEN li.seg_marcha > 0 AND (li.temp_motor_prom_dc > 650 OR li.corr_prom_ca > 240) THEN 1 ELSE 0 END AS mk
    INTO #w30 FROM dbo.LecturasInversor5min li JOIN dbo.Equipos eq ON eq.equipo_num = li.equipo_num WHERE li.instante > @t0 AND li.instante <= @t1 AND eq.codigo IN (SELECT cod FROM #falla UNION SELECT cod FROM #lv UNION SELECT cod FROM #lvfijo);
    SELECT cod, instante, SUM(mk) OVER (PARTITION BY cod ORDER BY instante ROWS UNBOUNDED PRECEDING) * 100.0 / NULLIF(SUM(enc) OVER (PARTITION BY cod ORDER BY instante ROWS UNBOUNDED PRECEDING), 0) AS pct INTO #p30 FROM #w30 WHERE enc = 1;
    SELECT cod, MIN(CASE WHEN pct >= 30 THEN instante END) AS cruza, MAX(pct) AS maxpct INTO #r30 FROM #p30 GROUP BY cod;
    INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle)
    SELECT N'Equipos', r.cod, '2026-07', CAST(f.tf AS DATETIME2(3)), 'GUARDA_MINADO_L2', LEFT(CONCAT(r.cod, N': los eventos no pasan del 30 % antes de la falla (maximo ', CAST(CAST(r.maxpct AS DECIMAL(5, 1)) AS VARCHAR(8)), N' %).'), 400)
    FROM #r30 r JOIN #falla f ON f.cod = r.cod WHERE r.cruza IS NULL OR r.cruza >= f.tf;
    INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle)
    SELECT N'Equipos', r.cod, '2026-07', NULL, 'GUARDA_MINADO_L2', LEFT(CONCAT(r.cod, N': falla leve que llega al ', CAST(CAST(r.maxpct AS DECIMAL(5, 1)) AS VARCHAR(8)), N' % (debe quedar bajo 30 %).'), 400)
    FROM #r30 r JOIN #lv l ON l.cod = r.cod WHERE r.maxpct >= 30;
    SELECT '# regla30 ' + r.cod + ': cruza 30 % el ' + ISNULL(CONVERT(VARCHAR(16), r.cruza, 120), 'NUNCA') + ' UTC, maximo ' + CAST(CAST(r.maxpct AS DECIMAL(5, 1)) AS VARCHAR(8)) + ' %' + ISNULL(', falla ' + CONVERT(VARCHAR(16), f.tf, 120), ', leve') FROM #r30 r LEFT JOIN #falla f ON f.cod = r.cod;
END
--#INCLUDE errores_fin.inc.sql
PRINT '# lecturas y sesiones listas: ' + CAST(@tot AS VARCHAR(12)) + ' lecturas de toma nuevas, ' + CAST(@tev AS VARCHAR(9)) + ' eventos' + CASE WHEN @modo = 'cuenta' THEN ' (modo cuenta: lo deshace el ROLLBACK de corre.sh)' ELSE '' END;
