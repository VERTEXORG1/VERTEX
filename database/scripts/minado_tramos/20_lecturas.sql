-- 20_lecturas.sql (minado de tramos): para CADA MT del alcance (#mt, rango (d, h]) borra SUS lecturas/eventos/sesiones nuevas/paros/avisos del rango y los siembra de nuevo, dia a dia (dia de Colombia = D 05:00 .. D+1 05:00 UTC),
-- con sp_vx_captura_lote_recibir (formato B, SIMULADA; el MT lo ubica su SONDA) y sp_vx_sesiones_revisar @toma_num (una toma a la vez). Sin tocar otras tomas, ni la salud de los nodos (el JSON lleva solo "tomas", sin "nodo").
--  * Perfil = el de julio (mismas formulas del 20_lecturas de L3): siempre en marcha (seg_marcha 300), corriente = prog x (0,60 + (ref-4200)/8000 + ruido) ~1,6-1,9 A, temp ~41 C, referencia de frecuencia semanal por toma (misma semilla).
--  * Los tramos NO PARAN: ni en cambio de referencia ni de formato ni entre lotes. Solo no hay fila si el calendario de la linea NO esta ACTIVA (linea apagada = sin filas, como L1/L4 en julio).
--  * CONTINUIDAD: la ventana del propio @desde (ultima de julio) fija el estado de marcha desde la base: sin arranque falso. La sesion de julio (cerrada PARADA/SIN_SENAL a las 13:00) se REABRE (fin/fin_motivo NULL) y sp_vx_sesiones_revisar la prolonga:
--    una sola sesion continua, sin hueco ni paro. Si el MT no tiene lecturas previas (L2) la primera ventana trae un arranque y abre su primera sesion.
--  * Eventos leves (#lv): T temperatura, C corriente, P potencia (ver plan.inc.sql), crecientes, todos muy bajo 30 %.
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
--#INCLUDE plan.inc.sql
IF NOT EXISTS (SELECT 1 FROM #mt) BEGIN PRINT '# 20 sin tramos en el alcance (LINEA/TRAMO/rango): nada que hacer'; RETURN; END
IF EXISTS (SELECT 1 FROM #mt WHERE rom IS NULL OR prog IS NULL OR fp IS NULL OR mac IS NULL) THROW 50010, N'Hay MT sin sonda, corriente, fp o nodo (no se inventa).', 1;
IF EXISTS (SELECT 1 FROM #mt m WHERE NOT EXISTS (SELECT 1 FROM dbo.LecturasInversor5min li JOIN dbo.Tomas tm ON tm.toma_num = li.toma_num JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id JOIN dbo.Equipos q ON q.equipo_num = li.equipo_num AND q.codigo LIKE 'CERO-%'
                                                  WHERE cj.linea = m.linea AND li.instante >= m.h))
    THROW 50012, N'La linea no tiene lecturas de CEROS hasta el fin del rango (el rango pasa del fin de datos de la linea).', 1;
-- Limpieza del rango de CADA MT (DELETE directo, demo). Nada de otros MT.
DECLARE @n INT;
BEGIN TRAN;
DELETE li FROM dbo.LecturasInversor5min li JOIN #mt m ON m.toma_num = li.toma_num WHERE li.instante > m.d AND li.instante <= m.h; SET @n = @@ROWCOUNT; PRINT '# 20 lecturas de MT borradas en el rango: ' + CAST(@n AS VARCHAR(9));
DELETE ev FROM dbo.EventosInversor ev JOIN #mt m ON m.toma_num = ev.toma_num WHERE ev.instante > m.d AND ev.instante <= m.h;
UPDATE s SET paro_id = NULL FROM dbo.SesionesMarcha s JOIN #mt m ON m.toma_num = s.toma_num WHERE s.paro_id IS NOT NULL AND s.inicio >= m.d;
DELETE p FROM dbo.Paros p JOIN #mt m ON m.toma_id = p.toma_id WHERE p.inicio >= m.d;
DELETE s FROM dbo.SesionesMarcha s JOIN #mt m ON m.toma_num = s.toma_num WHERE s.inicio > m.d;
UPDATE s SET fin = NULL, fin_motivo = NULL, estado = 'ABIERTA', paro_id = NULL   -- reabre la sesion que llega hasta el desde (continuidad sin hueco)
FROM dbo.SesionesMarcha s JOIN #mt m ON m.toma_num = s.toma_num
WHERE s.fin IS NOT NULL AND s.inicio <= m.d AND s.fin >= m.d AND s.sesion_id = (SELECT TOP (1) x.sesion_id FROM dbo.SesionesMarcha x WHERE x.toma_num = s.toma_num ORDER BY x.inicio DESC);
PRINT '# 20 sesiones reabiertas (continuidad): ' + CAST(@@ROWCOUNT AS VARCHAR(5));
IF dbo.fn_vx_modo_demo() = 1 DELETE ce FROM dbo.CambiosEstado ce JOIN #mt m ON m.toma_id = ce.toma_id WHERE ce.detectado_en >= m.d;
COMMIT;
CREATE TABLE #k (k INT PRIMARY KEY);
INSERT #k SELECT TOP (289) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 FROM sys.all_objects a CROSS JOIN sys.all_objects b;
-- Episodios leves por MT y dia (dn = dias desde 01/07): 24 casillas de 1 h; p crece linealmente con el avance del rango del MT
CREATE TABLE #ep (cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL, dn INT NOT NULL, kd INT NOT NULL, len INT NOT NULL, tipo CHAR(1) NOT NULL, hh INT NOT NULL, PRIMARY KEY (cod, dn, kd));
;WITH d AS (SELECT TOP (120) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS dn FROM sys.all_objects),
      j AS (SELECT TOP (24) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS j FROM sys.all_objects),
      r AS (SELECT m.cod, d.dn, j.j, l.wt, l.wc,
                   l.p0 + (l.p1 - l.p0) * (d.dn - DATEDIFF(DAY, @dn_base, CAST(DATEADD(HOUR, -5, m.d) AS DATE))) * 1.0
                          / NULLIF(DATEDIFF(DAY, CAST(DATEADD(HOUR, -5, m.d) AS DATE), CAST(DATEADD(HOUR, -5, m.h) AS DATE)), 0) AS p
            FROM #mt m JOIN #lv l ON l.cod = m.cod CROSS JOIN d CROSS JOIN j
            WHERE d.dn BETWEEN DATEDIFF(DAY, @dn_base, CAST(DATEADD(HOUR, -5, m.d) AS DATE)) AND DATEDIFF(DAY, @dn_base, CAST(DATEADD(HOUR, -5, m.h) AS DATE)))
INSERT #ep (cod, dn, kd, len, tipo, hh)
SELECT r.cod, r.dn, 1 + 12 * r.j + H(r.cod, r.dn, r.j, 311) % 8, 4,
       CASE WHEN H(r.cod, r.dn, r.j, 302) % 100 < r.wt THEN 'T' WHEN H(r.cod, r.dn, r.j, 302) % 100 < r.wt + r.wc THEN 'C' ELSE 'P' END, H(r.cod, r.dn, r.j, 303)
FROM r WHERE H(r.cod, r.dn, r.j, 310) % 100000 < r.p * 100000;
SET @n = (SELECT COUNT(*) FROM #ep); PRINT '# 20 episodios leves sembrados (todos los MT del alcance): ' + CAST(@n AS VARCHAR(9));
DECLARE @dia DATE, @dfin DATE, @d0 DATETIME2(0), @ini DATETIME2(0);
SELECT @dia = CAST(DATEADD(SECOND, -1, DATEADD(HOUR, -5, DATEADD(MINUTE, 5, MIN(d)))) AS DATE), @dfin = DATEADD(DAY, 1, CAST(DATEADD(SECOND, -1, DATEADD(HOUR, -5, MAX(h))) AS DATE)) FROM #mt;
DECLARE @caja VARCHAR(8), @disp VARCHAR(50), @mac VARCHAR(12), @j NVARCHAR(MAX), @nl INT, @tot BIGINT = 0, @tev INT = 0;
CREATE TABLE #res (recibidas INT, nuevas INT, duplicadas INT, mediciones INT, ventanas_nodo INT, eventos INT, omitidas INT);
WHILE @dia < @dfin
BEGIN
    SET @d0 = DATEADD(HOUR, 5, CAST(@dia AS DATETIME2(0))); SET @ini = SYSDATETIME(); SET @nl = 0;
    BEGIN TRAN;
    DROP TABLE IF EXISTS #zR; DROP TABLE IF EXISTS #zV; DROP TABLE IF EXISTS #bef;
    SELECT m.toma_num, m.caja, k.k, a.t, x.kk, x.dayno, x.dn, m.cod, m.prog, m.fp, m.rom, m.d AS md,
           CAST(CASE WHEN k.k >= 1 AND k.k % (@cad / 5) = 0 AND a.t > m.d AND a.t <= m.h AND EXISTS (SELECT 1 FROM dbo.CalendarioLineas c JOIN dbo.Lineas l ON l.linea_id = c.linea_id WHERE l.numero = m.linea AND c.estado = 'ACTIVA' AND c.desde <= a.t AND (c.hasta IS NULL OR c.hasta > a.t)) THEN 1 ELSE 0 END AS BIT) AS enviada,
           CAST(NULL AS CHAR(1)) AS ep_tipo, CAST(0 AS INT) AS ep_j, CAST(0 AS INT) AS ep_hh, CAST(0 AS BIT) AS run, CAST(0 AS TINYINT) AS arr, CAST(0 AS INT) AS ref, CAST(0 AS INT) AS ref_ant
    INTO #zR
    FROM #mt m CROSS JOIN #k k CROSS APPLY (SELECT DATEADD(MINUTE, 5 * k.k, @d0) AS t) a
    CROSS APPLY (SELECT DATEDIFF(MINUTE, '2000-01-01', a.t) / 5 AS kk, DATEDIFF(DAY, '2000-01-01', @dia) - CASE WHEN k.k = 0 THEN 1 ELSE 0 END AS dayno, DATEDIFF(DAY, @dn_base, @dia) - CASE WHEN k.k = 0 THEN 1 ELSE 0 END AS dn) x;
    CREATE UNIQUE CLUSTERED INDEX ix_R ON #zR (toma_num, k);
    UPDATE r SET ep_tipo = e.tipo, ep_j = r.k - e.kd, ep_hh = e.hh FROM #zR r JOIN #ep e ON e.cod = r.cod AND e.dn = r.dn AND r.k >= 1 AND r.k >= e.kd AND r.k < e.kd + e.len;
    -- run = la linea ACTIVA en esa ventana (aunque no se envie): los MT no paran entre envios; asi no hay arranque falso en cada envio
    UPDATE r SET run = CASE WHEN r.k >= 1 AND r.t > r.md AND EXISTS (SELECT 1 FROM #mt m JOIN dbo.CalendarioLineas c ON 1 = 1 JOIN dbo.Lineas l ON l.linea_id = c.linea_id WHERE m.toma_num = r.toma_num AND r.t <= m.h AND l.numero = m.linea AND c.estado = 'ACTIVA' AND c.desde <= r.t AND (c.hasta IS NULL OR c.hasta > r.t)) THEN 1 ELSE 0 END FROM #zR r;
    -- continuidad: la ventana anterior (k = 0) y la del propio desde llevan el estado REAL guardado en la base
    UPDATE r SET run = CASE WHEN EXISTS (SELECT 1 FROM dbo.LecturasInversor5min x WHERE x.toma_num = r.toma_num AND x.instante = r.t AND x.seg_marcha > 0) THEN 1 ELSE 0 END FROM #zR r WHERE r.k = 0 OR r.t = r.md;
    ;WITH z AS (SELECT toma_num, k, run, LAG(run) OVER (PARTITION BY toma_num ORDER BY k) AS pr FROM #zR)
    UPDATE r SET arr = CASE WHEN z.run = 1 AND z.pr = 0 THEN 1 ELSE 0 END FROM #zR r JOIN z ON z.toma_num = r.toma_num AND z.k = r.k WHERE r.k >= 1;
    UPDATE r SET ref = 4400 + 10 * (H(r.toma_num, r.dayno / 7, 8) % 101) FROM #zR r;
    ;WITH z AS (SELECT toma_num, k, ref, LAG(ref) OVER (PARTITION BY toma_num ORDER BY k) AS pr FROM #zR)
    UPDATE r SET ref_ant = ISNULL(z.pr, z.ref) FROM #zR r JOIN z ON z.toma_num = r.toma_num AND z.k = r.k;
    SELECT r.toma_num, r.caja, r.k, r.t, r.enviada, r.cod, r.prog, r.fp, CASE WHEN r.k >= 1 THEN r.rom END AS sonda_rom,
        CAST(r.run * (CASE WHEN r.arr = 1 THEN 300 - 5 - H(r.toma_num, r.kk, 41) % 55 ELSE 300 END) AS INT) AS seg_marcha, CAST(r.arr AS INT) AS arranques, CAST(CASE WHEN r.run = 1 THEN 1 ELSE 0 END AS INT) AS estado_bits, CAST(0 AS INT) AS falla_bits,
        CAST(CASE WHEN r.ref <> r.ref_ant AND r.k >= 1 THEN 1 ELSE 0 END AS INT) AS frec_cambios, r.ref AS frec_ref_chz,
        CAST(CASE WHEN r.run = 1 THEN r.ref + ROUND(n.n1 * 3, 0) ELSE 0 END AS INT) AS frec_prom_chz, CAST(CASE WHEN r.run = 1 THEN r.ref - 6 ELSE 0 END AS INT) AS frec_min_chz, CAST(CASE WHEN r.run = 1 THEN r.ref + 6 ELSE 0 END AS INT) AS frec_max_chz,
        CAST(CASE WHEN r.run = 1 THEN ROUND(r.prog * (0.60 + (r.ref - 4200) / 8000.0 + n.n2 * 0.02) * CASE WHEN r.ep_tipo = 'C' THEN 1.75 + 0.25 * (r.ep_hh % 100) / 100.0 WHEN r.ep_tipo = 'P' THEN 1.30 ELSE 1.0 END, 0) ELSE 0 END AS INT) AS corr_prom_ca,
        CAST(CASE WHEN r.run = 1 THEN CASE WHEN r.ep_tipo = 'P' THEN 800 ELSE 550 + ROUND(n.n1 * 30, 0) END ELSE 0 END AS INT) AS par_prom_dpct,
        CAST(CASE WHEN r.run = 1 AND (r.ep_tipo = 'P' OR (r.ep_tipo = 'C' AND r.ep_hh % 2 = 0)) THEN 1150 ELSE 0 END AS INT) AS sobrecarga_max_dpct,
        CAST(602 + (n.n3 + 1) * 18 AS INT) AS bus_dc_prom_v, CAST(CASE WHEN r.run = 1 THEN 40 + ROUND(n.n2 * 3, 0) ELSE 30 END AS INT) AS t_disipador_max_c,
        CAST(CASE WHEN r.run = 1 AND r.ep_tipo = 'T' THEN 660 + 6 * r.ep_j WHEN r.run = 1 THEN 380 + (r.ref - 4000) / 20 + ROUND(n.n1 * 10, 0) ELSE 300 + ROUND(n.n2 * 10, 0) END AS INT) AS temp_motor_prom_dc,
        CAST(0 AS INT) AS falla_codigo, CAST(0 AS INT) AS alarma_codigo, CAST(NULL AS INT) AS anomalia_idx_m,
        CAST(CASE WHEN r.arr = 1 THEN 1.10 + 0.30 * (H(r.toma_num, r.kk, 42) % 1000) / 1000.0 END AS FLOAT) AS f_pico, CAST(CASE WHEN r.run = 1 THEN 25 ELSE 5 END AS INT) AS dtmax
    INTO #zV FROM #zR r CROSS APPLY (SELECT n1 = (H(r.toma_num, r.kk, 31) % 2001 - 1000) / 1000.0, n2 = (H(r.toma_num, r.kk, 32) % 2001 - 1000) / 1000.0, n3 = (H(r.toma_num, r.kk, 33) % 2001 - 1000) / 1000.0) n WHERE r.k >= 0;
    ALTER TABLE #zV ADD corr_min_ca INT NULL, corr_max_ca INT NULL, corr_desv_ca INT NULL, corr_pico_arranque_ca INT NULL, volt_sal_prom_dv INT NULL, bus_dc_min_v INT NULL, pot_prom_w INT NULL, pot_max_w INT NULL,
                       energia_wh INT NULL, temp_motor_max_dc INT NULL, muestras INT NULL, kwh_contador_dkwh INT NULL, horas_oper_contador INT NULL, horas_vent_contador INT NULL, arranques_contador INT NULL;
    UPDATE #zV SET corr_min_ca = ROUND(corr_prom_ca * 0.94, 0), corr_max_ca = ROUND(corr_prom_ca * 1.07, 0), corr_desv_ca = ROUND(corr_prom_ca * 0.02, 0), corr_pico_arranque_ca = CASE WHEN arranques = 1 THEN ROUND(corr_prom_ca * f_pico, 0) END,
                  volt_sal_prom_dv = CASE WHEN seg_marcha > 0 THEN ROUND(4400.0 * frec_prom_chz / 6000.0, 0) ELSE 0 END, bus_dc_min_v = bus_dc_prom_v - CASE WHEN seg_marcha > 0 THEN 6 ELSE 2 END, muestras = seg_marcha, temp_motor_max_dc = temp_motor_prom_dc + dtmax;
    UPDATE #zV SET pot_prom_w = ROUND(1.732 * (volt_sal_prom_dv / 10.0) * (corr_prom_ca / 100.0) * fp, 0);
    UPDATE #zV SET pot_max_w = ROUND(pot_prom_w * 1.08, 0), energia_wh = ROUND(pot_prom_w * seg_marcha * (@cad / 5) / 3600.0, 0);   -- cada envio lleva la energia de sus @cad minutos
    -- Contadores: inicial por toma + todo lo guardado de ESA toma hasta el dia (julio y dias ya sembrados) + suma de las ventanas enviadas de este dia
    SELECT li.toma_num, SUM(CAST(li.energia_wh AS BIGINT)) AS wh, SUM(CAST(li.seg_marcha AS BIGINT)) AS seg, SUM(CAST(li.arranques AS BIGINT)) AS arr INTO #bef
    FROM dbo.LecturasInversor5min li JOIN #mt m ON m.toma_num = li.toma_num WHERE li.instante <= CASE WHEN @d0 > m.d THEN @d0 ELSE m.d END GROUP BY li.toma_num;
    ;WITH c AS (SELECT toma_num, k, SUM(CASE WHEN enviada = 1 AND k >= 1 THEN CAST(energia_wh AS BIGINT) ELSE 0 END) OVER (PARTITION BY toma_num ORDER BY k ROWS UNBOUNDED PRECEDING) AS cw,
                       SUM(CASE WHEN enviada = 1 AND k >= 1 THEN CAST(seg_marcha AS BIGINT) ELSE 0 END) OVER (PARTITION BY toma_num ORDER BY k ROWS UNBOUNDED PRECEDING) AS cs,
                       SUM(CASE WHEN enviada = 1 AND k >= 1 THEN CAST(arranques AS BIGINT) ELSE 0 END) OVER (PARTITION BY toma_num ORDER BY k ROWS UNBOUNDED PRECEDING) AS ca FROM #zV)
    UPDATE v SET kwh_contador_dkwh = CAST(20000 + H(v.toma_num, 50) % 40000 + (ISNULL(b.wh, 0) + c.cw) / 100 AS INT), horas_oper_contador = CAST(1500 + H(v.toma_num, 51) % 3000 + (ISNULL(b.seg, 0) + c.cs) / 3600 AS INT),
                 horas_vent_contador = CAST(1700 + H(v.toma_num, 52) % 3000 + (ISNULL(b.seg, 0) + c.cs) / 3600 AS INT), arranques_contador = CAST(800 + H(v.toma_num, 53) % 800 + ISNULL(b.arr, 0) + c.ca AS INT)
    FROM #zV v JOIN c ON c.toma_num = v.toma_num AND c.k = v.k LEFT JOIN #bef b ON b.toma_num = v.toma_num;
    CREATE UNIQUE CLUSTERED INDEX ix_V ON #zV (caja, k, toma_num);
    DECLARE cn CURSOR LOCAL FAST_FORWARD FOR SELECT DISTINCT m.caja, m.disp, m.mac FROM #mt m WHERE EXISTS (SELECT 1 FROM #zV v WHERE v.caja = m.caja AND v.enviada = 1) ORDER BY m.caja;
    OPEN cn; FETCH cn INTO @caja, @disp, @mac;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @j = (SELECT CONVERT(VARCHAR(19), w.t, 126) AS instante, CONVERT(VARCHAR(19), DATEADD(SECOND, 1 + H(w.k, @caja, 60) % 6, w.t), 126) AS recibido_en,
                         JSON_QUERY((SELECT v.toma_num, v.sonda_rom, v.seg_marcha, v.arranques, v.muestras, v.estado_bits, v.falla_bits, v.frec_ref_chz, v.frec_prom_chz, v.frec_min_chz, v.frec_max_chz, v.frec_cambios,
                                            v.corr_prom_ca, v.corr_min_ca, v.corr_max_ca, v.corr_desv_ca, v.corr_pico_arranque_ca, v.volt_sal_prom_dv, v.bus_dc_prom_v, v.bus_dc_min_v, v.pot_prom_w, v.pot_max_w,
                                            v.par_prom_dpct, v.sobrecarga_max_dpct, v.energia_wh, v.kwh_contador_dkwh, v.horas_oper_contador, v.horas_vent_contador, v.arranques_contador, v.t_disipador_max_c,
                                            v.falla_codigo, v.alarma_codigo, v.temp_motor_prom_dc, v.temp_motor_max_dc, v.anomalia_idx_m, 0 AS calidad
                                     FROM #zV v WHERE v.caja = @caja AND v.k = w.k AND v.enviada = 1 ORDER BY v.toma_num FOR JSON PATH)) AS tomas
                  FROM (SELECT k.k, DATEADD(MINUTE, 5 * k.k, @d0) AS t FROM #k k WHERE k.k BETWEEN 1 AND 288 AND EXISTS (SELECT 1 FROM #zV v WHERE v.caja = @caja AND v.k = k.k AND v.enviada = 1)) w ORDER BY w.k FOR JSON PATH);
        IF @j IS NOT NULL
        BEGIN
            DELETE #res;
            INSERT #res EXEC dbo.sp_vx_captura_lote_recibir @dispositivo_codigo = @disp, @lecturas = @j, @provenance = 'SIMULADA', @nodo_mac = @mac;
            SELECT @nl += nuevas, @tev += eventos FROM #res;
        END
        FETCH cn INTO @caja, @disp, @mac;
    END
    CLOSE cn; DEALLOCATE cn;
    COMMIT;
    SET @tot += @nl;
    PRINT '# ' + CONVERT(VARCHAR(10), @dia) + ' lecturas_nuevas=' + CAST(@nl AS VARCHAR(9)) + ' seg=' + CAST(DATEDIFF(SECOND, @ini, SYSDATETIME()) AS VARCHAR(9));
    SET @dia = DATEADD(DAY, 1, @dia);
END
-- Sesiones: UNA toma a la vez (@toma_num). La sesion reabierta se prolonga; sin parar ni crear hueco. @hasta NULL = ultima lectura de la tabla (como el cron); en cuenta, el fin del rango.
CREATE TABLE #ses (nuevas INT, actualizadas INT, cerradas INT, abiertas INT, huerfanas_nuevas INT, asignadas_por_historial INT);
DECLARE @tn SMALLINT, @td DATETIME2(0), @th DATETIME2(0), @hs DATETIME2(0);
DECLARE cs CURSOR LOCAL FAST_FORWARD FOR SELECT m.toma_num, CASE WHEN l.desde < m.d THEN l.desde ELSE m.d END, m.h FROM #mt m JOIN #lin l ON l.linea = m.linea ORDER BY m.toma_num;   -- sesiones desde el inicio del rango de la linea (cubre lo ya minado si se reanuda con DESDE)
OPEN cs; FETCH cs INTO @tn, @td, @th;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @hs = CASE WHEN '$(MODO)' = 'cuenta' THEN @th ELSE NULL END;
    DELETE #ses; INSERT #ses EXEC dbo.sp_vx_sesiones_revisar @desde = @td, @hasta = @hs, @toma_num = @tn;
    FETCH cs INTO @tn, @td, @th;
END
CLOSE cs; DEALLOCATE cs;
PRINT '# lecturas y sesiones de tramos listas: ' + CAST(@tot AS VARCHAR(12)) + ' lecturas nuevas, ' + CAST(@tev AS VARCHAR(9)) + ' eventos' + CASE WHEN '$(MODO)' = 'cuenta' THEN ' (modo cuenta: lo deshace el ROLLBACK de corre.sh)' ELSE '' END;
