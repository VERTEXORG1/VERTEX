-- 20_lecturas.sql (minado L2 jul-ago): lecturas de 5 min de los CEROS y los tramos (motores MT) de las 10 cajas de L2, dia a dia (dia de Colombia = D 05:00 .. D+1 05:00 UTC),
-- con sp_vx_captura_lote_recibir (formato B, SIMULADA) y sp_vx_sesiones_revisar. Modelo de lecturas = generador/20_lecturas.sh (corriente, potencia, contadores, nodo), reescrito para L2:
--  * MARCHA: la linea esta ENCENDIDA desde el arranque de A hasta el cierre de C (incluye cambio de formato y hueco: motores y CEROS encendidos, consumo SIN produccion). Antes de A y despues de C: motores parados.
--  * Cada toma lee solo mientras tiene equipo en TomaInversorHistorial (desde <= t < hasta): el CERO que sale deja de leer y empieza el que entra (falla 5). MT: siempre en marcha con la linea.
--  * CEROS en marcha por periodo: #set (plan_L2.inc.sql). Los que no estan en el periodo envian lecturas en paro (corriente 0).
--  * ANOMALIAS (#ep): episodios 'C' sobrecorriente (2 ventanas, 1,5-1,7x), 'T' temperatura alta (4 ventanas, 66-69 C, a veces alarma oH2) y 'F' falla (3 ventanas, oC=7 en 053, oH1=10 en 010);
--    frecuencia por CERO: 053 y 010 crecen con el cuadrado del dia hasta su falla; 060 (T) y 069 (C) crecen leve; los demas, eventos aislados.
-- Una transaccion POR DIA (cada dia es idempotente por los lotes con huella y por NOT EXISTS de las piezas).
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @seed INT = 20260701;
--#INCLUDE plan_L2.inc.sql
IF NOT EXISTS (SELECT 1 FROM dbo.ProduccionLotes WHERE linea = 2) OR (SELECT COUNT(*) FROM dbo.Usuarios WHERE username = 'admin') <> 1 THROW 50002, N'Falta el programa de L2 (etapa 10) o el admin.', 1;
IF EXISTS (SELECT 1 FROM dbo.LecturasInversor5min WHERE instante > @t0 AND instante <= @t1) THROW 50005, N'Ya hay lecturas en jul-ago: corre antes 00_vaciar.', 1;
-- Cajas de L2 con nodo
CREATE TABLE #cj (caja VARCHAR(8) COLLATE DATABASE_DEFAULT PRIMARY KEY, nodo_num SMALLINT, disp VARCHAR(50) COLLATE DATABASE_DEFAULT, mac VARCHAR(12) COLLATE DATABASE_DEFAULT, bssid VARCHAR(12) COLLATE DATABASE_DEFAULT);
INSERT #cj (caja, nodo_num, disp, mac, bssid)
SELECT c.codigo, n.nodo_num, d.codigo, n.mac,
       (SELECT TOP (1) p.bssid FROM dbo.Lineas l JOIN dbo.PuntosAcceso p ON p.planta_id = l.planta_id AND p.lado_valor_id = l.lado_valor_id AND p.activo = 1 WHERE l.linea_id = c.linea_id ORDER BY p.nombre)
FROM dbo.CajasInversores c JOIN dbo.AsignacionNodoCaja a ON a.caja_id = c.caja_id AND a.hasta IS NULL JOIN dbo.Nodos n ON n.nodo_id = a.nodo_id JOIN dbo.Dispositivos d ON d.dispositivo_id = n.dispositivo_id
WHERE c.linea = 2;
IF (SELECT COUNT(*) FROM #cj) <> 10 OR EXISTS (SELECT 1 FROM #cj WHERE bssid IS NULL) THROW 50001, N'Se esperaban 10 cajas con nodo y punto de acceso en L2.', 1;
-- Calendario de la linea: debe estar ACTIVA todo el periodo (nada de lecturas en linea apagada)
IF NOT EXISTS (SELECT 1 FROM dbo.CalendarioLineas c JOIN dbo.Lineas l ON l.linea_id = c.linea_id WHERE l.numero = 2 AND c.estado = 'ACTIVA' AND c.desde <= @t0 AND (c.hasta IS NULL OR c.hasta >= @t1))
    THROW 50003, N'L2 no esta ACTIVA todo jul-ago en el calendario.', 1;
-- Horario de tomas: que CERO/motor lee cada toma en cada momento (historial, tras la etapa 15)
CREATE TABLE #sch (toma_num SMALLINT NOT NULL, caja VARCHAR(8) COLLATE DATABASE_DEFAULT NOT NULL, desde DATETIME2(0) NOT NULL, hasta DATETIME2(0) NOT NULL, cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL,
                   tipo VARCHAR(4) NOT NULL, prog INT NOT NULL, fp FLOAT NOT NULL, rom VARCHAR(16) COLLATE DATABASE_DEFAULT NULL);
INSERT #sch (toma_num, caja, desde, hasta, cod, tipo, prog, fp, rom)
SELECT t.toma_num, c.codigo, h.desde, ISNULL(h.hasta, '9999-12-31'), e.codigo, CASE WHEN e.codigo LIKE 'MT-%' THEN 'MT' ELSE 'CERO' END,
       -- corriente programada del inversor; el de los motores de tramo no la tiene cargada: se usa la nominal de su placa (supuesto, no se escribe en la base)
       ISNULL(i.corriente_motor_programada_ca, CAST(ROUND(mo.corriente_nominal_a * 100, 0) AS INT)), mo.factor_potencia, r.rom
FROM dbo.TomaInversorHistorial h JOIN dbo.Tomas t ON t.toma_id = h.toma_id JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id AND c.linea = 2
JOIN dbo.Inversores i ON i.inversor_id = h.inversor_id JOIN dbo.Motores mo ON mo.motor_id = h.motor_id JOIN dbo.Equipos e ON e.equipo_id = h.equipo_id
OUTER APPLY (SELECT TOP (1) s.rom FROM dbo.EquipoMotorHistorial mh JOIN dbo.AsignacionSondaCero a ON a.equipo_id = mh.equipo_id AND a.hasta IS NULL AND a.funcion_motor_id = mh.funcion_motor_id
             JOIN dbo.Sondas s ON s.sonda_id = a.sonda_id WHERE mh.equipo_id = h.equipo_id AND mh.motor_id = h.motor_id AND mh.fecha_fin IS NULL) r
WHERE h.equipo_id IS NOT NULL AND h.desde < @t1 AND ISNULL(h.hasta, '9999-12-31') > @t0
  -- 021 y 039 estaban sembrados en C10 y C05 desde el 01/07: antes de su relevo (#ingreso) NO pertenecen a L2 (ni leen ni cuentan en el lote C)
  AND NOT EXISTS (SELECT 1 FROM #ingreso g WHERE g.cod = e.codigo AND ISNULL(h.hasta, '9999-12-31') <= g.desde);
IF EXISTS (SELECT 1 FROM #sch WHERE rom IS NULL OR prog IS NULL OR fp IS NULL) THROW 50010, N'Hay tomas con equipo sin sonda, sin corriente o sin fp (no se inventa).', 1;
IF (SELECT COUNT(DISTINCT cod) FROM #sch WHERE tipo = 'CERO') < 10 THROW 50011, N'Faltan CEROS en las tomas de L2.', 1;
CREATE TABLE #tm (toma_num SMALLINT PRIMARY KEY, caja VARCHAR(8) COLLATE DATABASE_DEFAULT NOT NULL);
INSERT #tm SELECT DISTINCT toma_num, caja FROM #sch;
CREATE TABLE #k (k INT PRIMARY KEY);
INSERT #k SELECT TOP (289) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 FROM sys.all_objects a CROSS JOIN sys.all_objects b;
-- Episodios de anomalias por CERO y dia de Colombia (dn = dias desde 01/07); kd = ventana del dia donde empieza
CREATE TABLE #ep (cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL, dn INT NOT NULL, kd INT NOT NULL, len INT NOT NULL, tipo CHAR(1) NOT NULL, hh INT NOT NULL, PRIMARY KEY (cod, dn, kd));
;WITH d AS (SELECT TOP (62) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS dn FROM sys.all_objects),
      c AS (SELECT DISTINCT cod FROM #sch WHERE tipo = 'CERO'),
      j AS (SELECT j FROM (VALUES (0), (1), (2), (3), (4), (5)) v(j)),
      r AS (SELECT c.cod, d.dn, CASE c.cod WHEN 'CERO-053' THEN 0.15 + 5.8 * POWER(d.dn / 48.0, 2) WHEN 'CERO-010' THEN 0.12 + 5.0 * POWER(d.dn / 52.0, 2)
                                        WHEN 'CERO-060' THEN 0.02 + 0.22 * (d.dn / 61.0) WHEN 'CERO-069' THEN 0.02 + 0.22 * (d.dn / 61.0) ELSE 0.01 END AS rate
            FROM c CROSS JOIN d)
INSERT #ep (cod, dn, kd, len, tipo, hh)
SELECT x.cod, x.dn, x.kd, CASE x.tipo WHEN 'C' THEN 2 ELSE 4 END, x.tipo, H(x.cod, x.dn, x.kd, 303)
FROM (SELECT r.cod, r.dn, 10 + j.j * 45 + H(r.cod, r.dn, j.j, 301) % 40 AS kd,
             CASE r.cod WHEN 'CERO-060' THEN 'T' WHEN 'CERO-069' THEN 'C'
                  WHEN 'CERO-053' THEN CASE WHEN H(r.cod, r.dn, j.j, 302) % 100 < 60 THEN 'C' ELSE 'T' END
                  WHEN 'CERO-010' THEN CASE WHEN H(r.cod, r.dn, j.j, 302) % 100 < 30 THEN 'C' ELSE 'T' END
                  ELSE CASE WHEN H(r.cod, r.dn, j.j, 302) % 2 = 0 THEN 'C' ELSE 'T' END END AS tipo
      FROM r CROSS JOIN j WHERE j.j < FLOOR(r.rate + (H(r.cod, r.dn, 300) % 1000) / 1000.0)) x;
-- Fallas: 053 el 18/08 (dn 48) a las 14:55-15:05 UTC (k 119-121), codigo oC; 010 el 22/08 (dn 52), codigo oH1. Se limpian los episodios cercanos y se agrega el precursor.
INSERT #ep (cod, dn, kd, len, tipo, hh) VALUES ('CERO-053', 48, 119, 3, 'F', 0), ('CERO-010', 52, 119, 3, 'F', 0);
DELETE e FROM #ep e WHERE e.tipo <> 'F' AND EXISTS (SELECT 1 FROM #ep f WHERE f.tipo = 'F' AND f.cod = e.cod AND f.dn = e.dn AND e.kd < f.kd + f.len + 4 AND e.kd + e.len > f.kd - 12);
INSERT #ep (cod, dn, kd, len, tipo, hh) VALUES ('CERO-053', 48, 116, 2, 'C', 2), ('CERO-010', 52, 114, 4, 'T', 1);
DELETE FROM #ep WHERE dn > 48 AND cod = 'CERO-053' AND tipo <> 'F';   -- ya esta en el banco (el 021 que entra no hereda sus anomalias)
DELETE FROM #ep WHERE dn > 52 AND cod = 'CERO-010' AND tipo <> 'F';
DECLARE @nep INT = (SELECT COUNT(*) FROM #ep), @n53 INT = (SELECT COUNT(*) FROM #ep WHERE cod = 'CERO-053'), @n10 INT = (SELECT COUNT(*) FROM #ep WHERE cod = 'CERO-010');
PRINT '# episodios de anomalias: total=' + CAST(@nep AS VARCHAR(6)) + ' (053=' + CAST(@n53 AS VARCHAR(6)) + ', 010=' + CAST(@n10 AS VARCHAR(6)) + ')';
CREATE TABLE #res (recibidas INT, nuevas INT, duplicadas INT, mediciones INT, ventanas_nodo INT, eventos INT, omitidas INT);
CREATE TABLE #ses (nuevas INT, actualizadas INT, cerradas INT, abiertas INT, huerfanas_nuevas INT, asignadas_por_historial INT);
DECLARE @dia DATE = '2026-07-01', @dfin DATE = '2026-09-01', @d0 DATETIME2(0), @d1 DATETIME2(0), @ini DATETIME2(0);
DECLARE @caja VARCHAR(8), @nn SMALLINT, @disp VARCHAR(50), @mac VARCHAR(12), @j NVARCHAR(MAX), @nl INT, @tot BIGINT = 0, @tev INT = 0;
WHILE @dia < @dfin
BEGIN
    SET @d0 = DATEADD(HOUR, 5, CAST(@dia AS DATETIME2(0))); SET @d1 = DATEADD(DAY, 1, @d0); SET @ini = SYSDATETIME(); SET @nl = 0;
    BEGIN TRAN;
    DROP TABLE IF EXISTS #zR; DROP TABLE IF EXISTS #zV; DROP TABLE IF EXISTS #NV; DROP TABLE IF EXISTS #bef; DROP TABLE IF EXISTS #zE;
    -- Rejilla toma x ventana (k = 0 es la ventana anterior, solo para detectar el arranque y el cambio de referencia)
    SELECT m.toma_num, m.caja, k.k, a.t, x.kk, x.dayno, x.dn, s.cod, s.tipo, s.prog, s.fp, s.rom,
           CASE WHEN s.cod IS NULL THEN 0 ELSE 1 END AS enviada,
           CASE WHEN a.t <= @A0 OR a.t > @C1 THEN NULL WHEN a.t <= @B0 THEN 'A' WHEN a.t <= @C0 THEN 'B' ELSE 'C' END AS per,
           CAST(NULL AS CHAR(1)) AS ep_tipo, CAST(0 AS INT) AS ep_j, CAST(0 AS INT) AS ep_hh,
           CAST(0 AS BIT) AS run, CAST(0 AS TINYINT) AS arr, CAST(0 AS INT) AS ref, CAST(0 AS INT) AS ref_ant
    INTO #zR
    FROM #tm m CROSS JOIN #k k
    CROSS APPLY (SELECT DATEADD(MINUTE, 5 * k.k, @d0) AS t) a
    CROSS APPLY (SELECT DATEDIFF(MINUTE, '2000-01-01', a.t) / 5 AS kk,
                        DATEDIFF(DAY, '2000-01-01', @dia) - CASE WHEN k.k = 0 THEN 1 ELSE 0 END AS dayno,
                        DATEDIFF(DAY, '2026-07-01', @dia) - CASE WHEN k.k = 0 THEN 1 ELSE 0 END AS dn) x
    OUTER APPLY (SELECT TOP (1) q.cod, q.tipo, q.prog, q.fp, q.rom FROM #sch q WHERE q.toma_num = m.toma_num AND q.desde <= a.t AND q.hasta > a.t ORDER BY q.desde DESC) s;
    CREATE UNIQUE CLUSTERED INDEX ix_R ON #zR (toma_num, k);
    UPDATE r SET ep_tipo = e.tipo, ep_j = r.k - e.kd, ep_hh = e.hh FROM #zR r JOIN #ep e ON e.cod = r.cod AND e.dn = r.dn AND r.k >= 1 AND r.k >= e.kd AND r.k < e.kd + e.len;
    -- marcha: linea encendida (per no NULL) y (motor de tramo, o CERO del conjunto del periodo), sin falla ni paro corto (5 % de los CERO-dia sin anomalias: 2-3 ventanas)
    UPDATE r SET run = CASE WHEN r.enviada = 1 AND r.per IS NOT NULL
                            AND (r.tipo = 'MT' OR EXISTS (SELECT 1 FROM #set z WHERE z.per = r.per AND z.cod = r.cod))
                            AND ISNULL(r.ep_tipo, 'x') <> 'F'
                            AND NOT (r.tipo = 'CERO' AND H(r.toma_num, r.dayno, 5) % 100 < 5 AND r.k >= 30 + H(r.toma_num, r.dayno, 6) % 240 AND r.k < 30 + H(r.toma_num, r.dayno, 6) % 240 + 2 + H(r.toma_num, r.dayno, 7) % 2
                                    AND NOT EXISTS (SELECT 1 FROM #ep e WHERE e.cod = r.cod AND e.dn = r.dn))
                       THEN 1 ELSE 0 END
    FROM #zR r;
    ;WITH z AS (SELECT toma_num, k, run, LAG(run) OVER (PARTITION BY toma_num ORDER BY k) AS pr FROM #zR)
    UPDATE r SET arr = CASE WHEN z.run = 1 AND z.pr = 0 THEN 1 ELSE 0 END FROM #zR r JOIN z ON z.toma_num = r.toma_num AND z.k = r.k;
    -- Referencia de frecuencia: cambia una vez por semana por toma (sin relacion con lotes; origen DESCONOCIDO)
    UPDATE r SET ref = 4400 + 10 * (H(r.toma_num, r.dayno / 7, 8) % 101) FROM #zR r;
    ;WITH z AS (SELECT toma_num, k, ref, LAG(ref) OVER (PARTITION BY toma_num ORDER BY k) AS pr FROM #zR)
    UPDATE r SET ref_ant = ISNULL(z.pr, z.ref) FROM #zR r JOIN z ON z.toma_num = r.toma_num AND z.k = r.k;
    -- Valores
    SELECT r.toma_num, r.caja, r.k, r.t, r.enviada, r.cod, r.tipo, r.prog, r.fp, r.per, CASE WHEN r.k >= 1 THEN r.rom END AS sonda_rom,
        CAST(r.run * (CASE WHEN r.arr = 1 THEN 300 - 5 - H(r.toma_num, r.kk, 41) % 55 ELSE 300 END) AS INT) AS seg_marcha,
        CAST(r.arr AS INT) AS arranques,
        CAST(CASE WHEN r.ep_tipo = 'F' THEN 4 WHEN r.run = 1 THEN 1 ELSE 0 END AS INT) AS estado_bits,
        CAST(CASE WHEN r.ep_tipo = 'F' THEN CASE r.cod WHEN 'CERO-053' THEN 1 ELSE 8 END ELSE 0 END AS INT) AS falla_bits,   -- registro 0021 del GA500: oC bit 0, oH1 bit 3
        CAST(CASE WHEN r.ref <> r.ref_ant AND r.k >= 1 THEN 1 ELSE 0 END AS INT) AS frec_cambios,
        r.ref AS frec_ref_chz,
        CAST(CASE WHEN r.run = 1 THEN r.ref + ROUND(n.n1 * 3, 0) ELSE 0 END AS INT) AS frec_prom_chz,
        CAST(CASE WHEN r.run = 1 THEN r.ref - 6 ELSE 0 END AS INT) AS frec_min_chz,
        CAST(CASE WHEN r.run = 1 THEN r.ref + 6 ELSE 0 END AS INT) AS frec_max_chz,
        CAST(CASE WHEN r.run = 1 THEN ROUND(r.prog * (0.60 + (r.ref - 4200) / 8000.0 + n.n2 * 0.02) * CASE WHEN r.ep_tipo = 'C' THEN 1.5 + 0.2 * (r.ep_hh % 100) / 100.0 ELSE 1.0 END, 0) ELSE 0 END AS INT) AS corr_prom_ca,
        CAST(CASE WHEN r.run = 1 THEN 550 + ROUND(n.n1 * 30, 0) ELSE 0 END AS INT) AS par_prom_dpct,
        CAST(CASE WHEN r.ep_tipo = 'C' AND r.run = 1 AND r.ep_hh % 2 = 0 THEN 1150 ELSE 0 END AS INT) AS sobrecarga_max_dpct,
        CAST(602 + (n.n3 + 1) * 18 AS INT) AS bus_dc_prom_v,
        CAST(CASE WHEN r.run = 1 THEN 40 + ROUND(n.n2 * 3, 0) ELSE 30 END AS INT) AS t_disipador_max_c,
        CAST(CASE WHEN r.ep_tipo = 'F' THEN 720 WHEN r.run = 1 AND r.ep_tipo = 'T' THEN 650 + 8 * r.ep_j
                  WHEN r.run = 1 THEN 380 + (r.ref - 4000) / 20 + ROUND(n.n1 * 10, 0) ELSE 300 + ROUND(n.n2 * 10, 0) END AS INT) AS temp_motor_prom_dc,
        CAST(NULL AS INT) AS anomalia_idx_m,
        CAST(CASE WHEN r.ep_tipo = 'F' THEN CASE r.cod WHEN 'CERO-053' THEN 7 ELSE 10 END ELSE 0 END AS INT) AS falla_codigo,
        CAST(CASE WHEN r.run = 1 AND r.ep_tipo = 'T' AND r.ep_j = 1 AND r.ep_hh % 4 = 0 THEN 4 ELSE 0 END AS INT) AS alarma_codigo,   -- oH2
        CAST(CASE WHEN r.arr = 1 THEN 1.10 + 0.30 * (H(r.toma_num, r.kk, 42) % 1000) / 1000.0 END AS FLOAT) AS f_pico,
        CAST(CASE WHEN r.run = 1 THEN 25 ELSE 5 END AS INT) AS dtmax
    INTO #zV
    FROM #zR r CROSS APPLY (SELECT n1 = (H(r.toma_num, r.kk, 31) % 2001 - 1000) / 1000.0, n2 = (H(r.toma_num, r.kk, 32) % 2001 - 1000) / 1000.0, n3 = (H(r.toma_num, r.kk, 33) % 2001 - 1000) / 1000.0) n
    WHERE r.k >= 0;
    ALTER TABLE #zV ADD corr_min_ca INT NULL, corr_max_ca INT NULL, corr_desv_ca INT NULL, corr_pico_arranque_ca INT NULL, volt_sal_prom_dv INT NULL, bus_dc_min_v INT NULL, pot_prom_w INT NULL, pot_max_w INT NULL,
                       energia_wh INT NULL, temp_motor_max_dc INT NULL, muestras INT NULL, kwh_contador_dkwh INT NULL, horas_oper_contador INT NULL, horas_vent_contador INT NULL, arranques_contador INT NULL;
    UPDATE #zV SET corr_min_ca = ROUND(corr_prom_ca * 0.94, 0), corr_max_ca = ROUND(corr_prom_ca * 1.07, 0), corr_desv_ca = ROUND(corr_prom_ca * 0.02, 0),
                  corr_pico_arranque_ca = CASE WHEN arranques = 1 THEN ROUND(corr_prom_ca * f_pico, 0) END,
                  volt_sal_prom_dv = CASE WHEN seg_marcha > 0 THEN ROUND(4400.0 * frec_prom_chz / 6000.0, 0) ELSE 0 END,
                  bus_dc_min_v = bus_dc_prom_v - CASE WHEN seg_marcha > 0 THEN 6 ELSE 2 END, muestras = seg_marcha, temp_motor_max_dc = temp_motor_prom_dc + dtmax;
    UPDATE #zV SET pot_prom_w = ROUND(1.732 * (volt_sal_prom_dv / 10.0) * (corr_prom_ca / 100.0) * fp, 0);
    UPDATE #zV SET pot_max_w = ROUND(pot_prom_w * 1.08, 0), energia_wh = ROUND(pot_prom_w * seg_marcha / 3600.0, 0);
    -- Contadores: inicial por toma + todo lo guardado antes de este dia + suma de las ventanas ENVIADAS de este dia
    SELECT toma_num, SUM(CAST(energia_wh AS BIGINT)) AS wh, SUM(CAST(seg_marcha AS BIGINT)) AS seg, SUM(CAST(arranques AS BIGINT)) AS arr INTO #bef FROM dbo.LecturasInversor5min WHERE instante <= @d0 GROUP BY toma_num;
    ;WITH c AS (SELECT toma_num, k, SUM(CASE WHEN enviada = 1 AND k >= 1 THEN CAST(energia_wh AS BIGINT) ELSE 0 END) OVER (PARTITION BY toma_num ORDER BY k ROWS UNBOUNDED PRECEDING) AS cw,
                       SUM(CASE WHEN enviada = 1 AND k >= 1 THEN CAST(seg_marcha AS BIGINT) ELSE 0 END) OVER (PARTITION BY toma_num ORDER BY k ROWS UNBOUNDED PRECEDING) AS cs,
                       SUM(CASE WHEN enviada = 1 AND k >= 1 THEN CAST(arranques AS BIGINT) ELSE 0 END) OVER (PARTITION BY toma_num ORDER BY k ROWS UNBOUNDED PRECEDING) AS ca FROM #zV)
    UPDATE v SET kwh_contador_dkwh = CAST(20000 + H(v.toma_num, 50) % 40000 + (ISNULL(b.wh, 0) + c.cw) / 100 AS INT), horas_oper_contador = CAST(1500 + H(v.toma_num, 51) % 3000 + (ISNULL(b.seg, 0) + c.cs) / 3600 AS INT),
                 horas_vent_contador = CAST(1700 + H(v.toma_num, 52) % 3000 + (ISNULL(b.seg, 0) + c.cs) / 3600 AS INT), arranques_contador = CAST(800 + H(v.toma_num, 53) % 800 + ISNULL(b.arr, 0) + c.ca AS INT)
    FROM #zV v JOIN c ON c.toma_num = v.toma_num AND c.k = v.k LEFT JOIN #bef b ON b.toma_num = v.toma_num;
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
    DECLARE cn CURSOR LOCAL FAST_FORWARD FOR SELECT caja, nodo_num, disp, mac FROM #cj ORDER BY caja;
    OPEN cn; FETCH cn INTO @caja, @nn, @disp, @mac;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @j = (
            SELECT CONVERT(VARCHAR(19), w.t, 126) AS instante, CONVERT(VARCHAR(19), DATEADD(SECOND, 1 + H(w.k, @nn, 60) % 6, w.t), 126) AS recibido_en,
                   JSON_QUERY((SELECT n.rssi_prom_dbm, n.rssi_min_dbm, c.bssid, CASE c.bssid WHEN '02A0B1000001' THEN 1 ELSE 6 END AS canal, n.reconexiones, CASE WHEN n.reconexiones > 0 THEN n.seg_red ELSE 0 END AS seg_sin_red,
                                      n.causa_reinicio, n.uptime_s, 0 AS cola, n.modbus_errores, n.latencia_ms, n.heap_libre_kb, n.t_nodo_c, n.v_alim_mv
                               FROM #NV n JOIN #cj c ON c.caja = n.caja WHERE n.caja = @caja AND n.k = w.k FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)) AS nodo,
                   JSON_QUERY((SELECT v.toma_num, v.sonda_rom, v.seg_marcha, v.arranques, v.muestras, v.estado_bits, v.falla_bits, v.frec_ref_chz, v.frec_prom_chz, v.frec_min_chz, v.frec_max_chz, v.frec_cambios,
                                      v.corr_prom_ca, v.corr_min_ca, v.corr_max_ca, v.corr_desv_ca, v.corr_pico_arranque_ca, v.volt_sal_prom_dv, v.bus_dc_prom_v, v.bus_dc_min_v, v.pot_prom_w, v.pot_max_w,
                                      v.par_prom_dpct, v.sobrecarga_max_dpct, v.energia_wh, v.kwh_contador_dkwh, v.horas_oper_contador, v.horas_vent_contador, v.arranques_contador, v.t_disipador_max_c,
                                      v.falla_codigo, v.alarma_codigo, v.temp_motor_prom_dc, v.temp_motor_max_dc, v.anomalia_idx_m, 0 AS calidad
                               FROM #zV v WHERE v.caja = @caja AND v.k = w.k AND v.enviada = 1 ORDER BY v.toma_num FOR JSON PATH)) AS tomas
            FROM (SELECT k.k, DATEADD(MINUTE, 5 * k.k, @d0) AS t FROM #k k WHERE k.k BETWEEN 1 AND 288) w ORDER BY w.k FOR JSON PATH);
        DELETE #res;
        INSERT #res EXEC dbo.sp_vx_captura_lote_recibir @dispositivo_codigo = @disp, @lecturas = @j, @provenance = 'SIMULADA', @nodo_mac = @mac;
        SELECT @nl += nuevas, @tev += eventos FROM #res;
        FETCH cn INTO @caja, @nn, @disp, @mac;
    END
    CLOSE cn; DEALLOCATE cn;
    -- PIEZAS (Mediciones SIMULADA, variable PIEZAS): piezas del lote repartidas parejo en sus ventanas y entre los CEROS en marcha (un CERO doble cuenta una vez). Cambio de formato y hueco: 0 piezas.
    -- El CERO de cada ventana es el DETECTADO POR SONDA: el equipo_num que quedo en la lectura guardada por sp_vx_captura_lote_recibir (no el CERO de la toma segun TomaInversorHistorial).
    SELECT v.t, li.equipo_num INTO #zE
    FROM #zV v JOIN dbo.LecturasInversor5min li ON li.toma_num = v.toma_num AND li.instante = v.t
    WHERE v.tipo = 'CERO' AND v.seg_marcha > 0 AND v.enviada = 1 AND v.k >= 1 AND li.equipo_num IS NOT NULL;
    INSERT dbo.Mediciones (variable_id, equipo_id, motor_id, sensor_id, registro_id, valor, unidad, event_time, received_time, provenance)
    SELECT vp.variable_id, q.equipo_id, NULL, NULL, NULL, q.pz, vp.unidad, q.t, DATEADD(SECOND, 3, q.t), 'SIMULADA'
    FROM (SELECT eq.equipo_id, z.t, CAST(ROUND(1.0 * MAX(pl.pz) / (DATEDIFF(MINUTE, MAX(pl.ini), MAX(pl.fin)) / 5) / MAX(nr.n), 6) AS DECIMAL(18, 6)) AS pz
          FROM #zE z JOIN dbo.Equipos eq ON eq.equipo_num = z.equipo_num JOIN #plan pl ON z.t > pl.ini AND z.t <= pl.fin
          CROSS APPLY (SELECT COUNT(DISTINCT z2.equipo_num) AS n FROM #zE z2 WHERE z2.t = z.t) nr
          GROUP BY eq.equipo_id, z.t) q
    CROSS JOIN (SELECT variable_id, unidad FROM dbo.Variables WHERE codigo = 'PIEZAS') vp
    WHERE q.pz > 0 AND NOT EXISTS (SELECT 1 FROM dbo.Mediciones x WHERE x.equipo_id = q.equipo_id AND x.variable_id = vp.variable_id AND x.event_time = q.t);
    DELETE #ses; INSERT #ses EXEC dbo.sp_vx_sesiones_revisar @desde = @d0, @hasta = @d1;
    COMMIT;
    SET @tot += @nl;
    PRINT '# ' + CONVERT(VARCHAR(10), @dia) + ' lecturas_nuevas=' + CAST(@nl AS VARCHAR(9)) + ' seg=' + CAST(DATEDIFF(SECOND, @ini, SYSDATETIME()) AS VARCHAR(9));
    SET @dia = DATEADD(DAY, 1, @dia);
END
-- Guarda: ninguna lectura fuera de la ventana; el CERO que salio no lee despues de su salida; lo que entra lee desde su entrada
IF EXISTS (SELECT 1 FROM dbo.LecturasInversor5min WHERE instante <= @t0 AND instante > DATEADD(DAY, -1, @t0)) THROW 50006, N'Lecturas antes de la ventana.', 1;
IF NOT EXISTS (SELECT 1 FROM dbo.LecturasInversor5min WHERE toma_num = (SELECT toma_num FROM dbo.Tomas t JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id WHERE c.codigo = 'L2-C04' AND t.numero = 1) AND instante > '2026-08-18T16:00:00')
    THROW 50006, N'021 no tiene lecturas en la toma de C04 despues de entrar.', 1;
PRINT '# lecturas y sesiones listas: ' + CAST(@tot AS VARCHAR(12)) + ' lecturas de toma nuevas, ' + CAST(@tev AS VARCHAR(9)) + ' eventos';
