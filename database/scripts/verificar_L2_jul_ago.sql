-- verificar_L2_jul_ago.sql  (F07 / S3 / minado de la LINEA 2, julio-agosto 2026, VERTEX_PRUEBA)
-- Uso: sqlcmd -S localhost -E -C -d VERTEX_PRUEBA -i database/scripts/verificar_L2_jul_ago.sql      Solo LEE (SELECT). Imprime OK / FALLO / AVISO por chequeo y un total.
-- Escrito por el verificador independiente (no escribio ni corrigio el guion minado_L2_jul_ago/). Ventana = (2026-07-01 05:00, 2026-09-01 05:00] UTC (Colombia + 5 h).
-- Regla de sonda (V032): el equipo de cada lectura sale SOLO de la sonda que llega (Sondas.rom -> AsignacionSondaCero); TomaInversorHistorial solo da el inversor.
--   La lectura no guarda el rom: se comprueba que equipo_num (resuelto por la sonda al ingerir) coincide con el equipo cuya sonda el guion simula en esa toma, que ese equipo
--   tiene una sonda vigente en el instante y que no quedan lecturas huerfanas (equipo_num NULL).
-- AVISO = observacion que no cuenta como fallo; FALLO = defecto.
SET NOCOUNT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @res TABLE (n INT IDENTITY(1, 1), est VARCHAR(5), txt NVARCHAR(1800));
DECLARE @r INT, @r2 INT, @r3 INT, @txt NVARCHAR(1500);
DECLARE @t0 DATETIME2(0) = '2026-07-01T05:00:00', @t1 DATETIME2(0) = '2026-09-01T05:00:00';

-- ===== base =====
CREATE TABLE #t2 (toma_num SMALLINT PRIMARY KEY, toma_id UNIQUEIDENTIFIER, caja VARCHAR(8) COLLATE DATABASE_DEFAULT, numero TINYINT);
INSERT #t2 SELECT t.toma_num, t.toma_id, c.codigo, t.numero FROM dbo.Tomas t JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id WHERE c.linea = 2;
CREATE TABLE #tn (toma_num SMALLINT PRIMARY KEY, lin TINYINT);   -- tomas de las demas lineas
INSERT #tn SELECT t.toma_num, c.linea FROM dbo.Tomas t JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id WHERE c.linea <> 2;
CREATE TABLE #pl (letra CHAR(1) PRIMARY KEY, producto NVARCHAR(60) COLLATE DATABASE_DEFAULT, area DECIMAL(6, 2), ini DATETIME2(0), fin DATETIME2(0), m2 DECIMAL(14, 2), pz INT, p1 DECIMAL(5, 4), p2 DECIMAL(5, 4));
INSERT #pl VALUES ('A', N'Itria gris', 0.36, '2026-07-01T19:00:00', '2026-07-21T13:00:00', 180000, 500000, 0.90, 0.09),
                  ('B', N'Cervino blanco', 0.18, '2026-07-21T19:00:00', '2026-08-05T22:00:00', 127500, 708333, 0.92, 0.05),
                  ('C', N'Solera', 0.18, '2026-08-05T23:00:00', '2026-08-31T21:00:00', 221000, 1227778, 0.89, 0.09);
CREATE TABLE #set (per CHAR(1), cod VARCHAR(30) COLLATE DATABASE_DEFAULT, PRIMARY KEY (per, cod));   -- conjunto del plan (hechos de simulacion; solo se compara, no se usa para atribuir)
INSERT #set VALUES ('A', 'CERO-060'), ('A', 'CERO-010'), ('A', 'CERO-053'), ('A', 'CERO-033'), ('A', 'CERO-056'),
 ('B', 'CERO-060'), ('B', 'CERO-010'), ('B', 'CERO-053'), ('B', 'CERO-033'),
 ('C', 'CERO-060'), ('C', 'CERO-010'), ('C', 'CERO-053'), ('C', 'CERO-033'), ('C', 'CERO-056'), ('C', 'CERO-069'), ('C', 'CERO-021'), ('C', 'CERO-039');
-- Lecturas de L2 en la ventana con su equipo (por la sonda) y el equipo del historial de la toma en ese instante
CREATE TABLE #L (toma_num SMALLINT, caja VARCHAR(8) COLLATE DATABASE_DEFAULT, numero TINYINT, instante DATETIME2(0), eq_lect VARCHAR(30) COLLATE DATABASE_DEFAULT, eq_hist VARCHAR(30) COLLATE DATABASE_DEFAULT,
                 seg INT, wh INT, sonda_vigente BIT);
INSERT #L
SELECT l.toma_num, t.caja, t.numero, l.instante, e1.codigo, e2.codigo, l.seg_marcha, l.energia_wh,
       CASE WHEN EXISTS (SELECT 1 FROM dbo.AsignacionSondaCero a WHERE a.equipo_id = e1.equipo_id AND a.desde <= l.instante AND (a.hasta IS NULL OR a.hasta > l.instante)) THEN 1 ELSE 0 END
FROM dbo.LecturasInversor5min l JOIN #t2 t ON t.toma_num = l.toma_num
LEFT JOIN dbo.Equipos e1 ON e1.equipo_num = l.equipo_num
OUTER APPLY (SELECT TOP (1) h.equipo_id FROM dbo.TomaInversorHistorial h WHERE h.toma_id = t.toma_id AND h.desde <= l.instante AND (h.hasta IS NULL OR h.hasta > l.instante) ORDER BY h.desde DESC) hh
LEFT JOIN dbo.Equipos e2 ON e2.equipo_id = hh.equipo_id
WHERE l.instante > @t0 AND l.instante <= @t1;
CREATE CLUSTERED INDEX ix_L ON #L (eq_lect, instante);
DECLARE @nL INT = (SELECT COUNT(*) FROM #L);

-- ===== 1. Sonda: la lectura se atribuye al equipo de la sonda que leyo =====
INSERT @res (est, txt) SELECT CASE WHEN @nL > 100000 THEN 'OK' ELSE 'FALLO' END, N'1.0 Lecturas de L2 en la ventana: ' + CAST(@nL AS VARCHAR(12)) + N' (se esperan > 100 mil: 62 dias x 20 tomas x 288)';
SELECT @r = COUNT(*) FROM #L WHERE eq_lect IS NULL;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'1.1 Lecturas de L2 sin equipo (huerfanas, la sonda no identifico): ' + CAST(@r AS VARCHAR(12));
SELECT @r = COUNT(*) FROM #L WHERE eq_lect IS NOT NULL AND (eq_hist IS NULL OR eq_lect <> eq_hist);
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'1.2 Lecturas con equipo distinto al de la sonda simulada en esa toma (o toma sin equipo en el historial): ' + CAST(@r AS VARCHAR(12));
SELECT @r = COUNT(*) FROM #L WHERE eq_lect IS NOT NULL AND sonda_vigente = 0;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'1.3 Lecturas cuyo equipo no tenia sonda vigente (AsignacionSondaCero) en el instante: ' + CAST(@r AS VARCHAR(12));
-- 053 / 021 (falla 18/08: sale 15:10 UTC, entra 021 a las 16:00 en C04 toma 1)
SELECT @r = COUNT(*) FROM #L WHERE eq_lect = 'CERO-053' AND instante >= '2026-08-18T15:10:00';
SELECT @r2 = COUNT(*) FROM #L WHERE eq_lect = 'CERO-053' AND instante < '2026-08-18T15:10:00';
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 AND @r2 > 0 THEN 'OK' ELSE 'FALLO' END, N'1.4 CERO-053: lecturas antes de salir=' + CAST(@r2 AS VARCHAR(12)) + N' (>0), desde su salida al banco 18/08 15:10 UTC=' + CAST(@r AS VARCHAR(12)) + N' (0)';
SELECT @r = COUNT(*) FROM #L WHERE caja = 'L2-C04' AND instante >= '2026-08-18T15:10:00' AND instante < '2026-08-18T16:00:00';
SELECT @r2 = COUNT(*) FROM #L WHERE caja = 'L2-C04' AND numero = 2 AND instante >= '2026-08-18T15:10:00';
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 AND @r2 = 0 THEN 'OK' ELSE 'FALLO' END, N'1.5 L2-C04 sin lecturas entre la salida del 053 y la entrada del 021 (' + CAST(@r AS VARCHAR(9)) + N') ni en su toma 2 despues de la falla (' + CAST(@r2 AS VARCHAR(9)) + N')';
SELECT @r = COUNT(*) FROM #L WHERE eq_lect = 'CERO-021' AND caja = 'L2-C04' AND instante < '2026-08-18T16:00:00';
SELECT @r2 = COUNT(*) FROM #L WHERE eq_lect = 'CERO-021' AND caja = 'L2-C04' AND numero = 1 AND instante >= '2026-08-18T16:00:00';
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 AND @r2 > 0 THEN 'OK' ELSE 'FALLO' END, N'1.6 CERO-021 en L2-C04: antes de su entrada 18/08 16:00 UTC=' + CAST(@r AS VARCHAR(12)) + N' (0), desde su entrada=' + CAST(@r2 AS VARCHAR(12)) + N' (>0)';
SELECT @r = COUNT(*) FROM #L WHERE eq_lect = 'CERO-021' AND caja <> 'L2-C04' AND instante >= '2026-08-18T16:00:00';
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'1.7 CERO-021 no lee en otra caja de L2 despues de entrar a C04 (un CERO no esta en dos sitios): ' + CAST(@r AS VARCHAR(12));
SELECT @r = COUNT(*) FROM #L WHERE eq_lect = 'CERO-021' AND caja <> 'L2-C04' AND instante < '2026-08-18T16:00:00';
INSERT @res (est, txt) SELECT 'AVISO', N'1.7b CERO-021 lecturas ANTES de entrar a C04 (en su caja original de la siembra, L2-C10): ' + CAST(@r AS VARCHAR(12)) + N' (el plan lo pone en marcha desde el 05/08; el README dice que «entra» el 18/08)';
-- 010 / 039 (falla 22/08: sale 15:10, entra 039 a las 16:00 en C03 toma 2)
SELECT @r = COUNT(*) FROM #L WHERE eq_lect = 'CERO-010' AND instante >= '2026-08-22T15:10:00';
SELECT @r2 = COUNT(*) FROM #L WHERE eq_lect = 'CERO-010' AND instante < '2026-08-22T15:10:00';
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 AND @r2 > 0 THEN 'OK' ELSE 'FALLO' END, N'1.8 CERO-010: lecturas antes de salir=' + CAST(@r2 AS VARCHAR(12)) + N' (>0), desde su salida 22/08 15:10 UTC=' + CAST(@r AS VARCHAR(12)) + N' (0)';
SELECT @r = COUNT(*) FROM #L WHERE eq_lect = 'CERO-039' AND caja = 'L2-C03' AND instante < '2026-08-22T16:00:00';
SELECT @r2 = COUNT(*) FROM #L WHERE eq_lect = 'CERO-039' AND caja = 'L2-C03' AND numero = 2 AND instante >= '2026-08-22T16:00:00';
SELECT @r3 = COUNT(*) FROM #L WHERE eq_lect = 'CERO-039' AND caja <> 'L2-C03' AND instante >= '2026-08-22T16:00:00';
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 AND @r2 > 0 AND @r3 = 0 THEN 'OK' ELSE 'FALLO' END, N'1.9 CERO-039 en L2-C03: antes de entrar=' + CAST(@r AS VARCHAR(12)) + N' (0), desde 22/08 16:00=' + CAST(@r2 AS VARCHAR(12)) + N' (>0), en otra caja despues=' + CAST(@r3 AS VARCHAR(12)) + N' (0)';
SELECT @r = COUNT(*) FROM #L WHERE eq_lect = 'CERO-039' AND caja <> 'L2-C03' AND instante < '2026-08-22T16:00:00';
INSERT @res (est, txt) SELECT 'AVISO', N'1.9b CERO-039 lecturas ANTES de entrar a C03 (en su caja original L2-C05): ' + CAST(@r AS VARCHAR(12)) + N' (idem 1.7b)';
-- Cada toma lee solo mientras tiene equipo en el historial (sin lecturas fuera de sus estancias)
SELECT @r = COUNT(*) FROM #L WHERE eq_hist IS NULL;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'1.10 Lecturas de L2 en una toma sin equipo en el historial en ese instante: ' + CAST(@r AS VARCHAR(12));
-- Sesiones de marcha: ninguna huerfana y la sesion de 053/010 no sobrevive a su salida
SELECT @r = COUNT(*) FROM dbo.SesionesMarcha s JOIN #t2 t ON t.toma_num = s.toma_num WHERE s.inicio > @t0 AND s.inicio <= @t1 AND (s.equipo_num IS NULL OR s.estado = 'HUERFANA');
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'1.11 Sesiones de marcha de L2 sin equipo / HUERFANA: ' + CAST(@r AS VARCHAR(12));
SELECT @r = COUNT(*) FROM dbo.SesionesMarcha s JOIN dbo.Equipos e ON e.equipo_num = s.equipo_num
WHERE (e.codigo = 'CERO-053' AND s.fin > '2026-08-18T15:15:00') OR (e.codigo = 'CERO-010' AND s.fin > '2026-08-22T15:15:00') OR (e.codigo = 'CERO-053' AND s.inicio >= '2026-08-18T15:10:00') OR (e.codigo = 'CERO-010' AND s.inicio >= '2026-08-22T15:10:00');
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'1.12 Sesiones de 053/010 posteriores a su salida al banco: ' + CAST(@r AS VARCHAR(12));
SELECT @r = COUNT(*) FROM dbo.SesionesMarcha s JOIN #L l ON l.toma_num = s.toma_num AND l.instante > s.inicio AND l.instante <= ISNULL(s.fin, @t1) AND l.seg > 0
JOIN dbo.Equipos e ON e.equipo_num = s.equipo_num WHERE s.inicio > @t0 AND s.inicio <= @t1 AND e.codigo <> l.eq_lect;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'1.13 Lecturas en marcha dentro de una sesion cuyo equipo es otro (sesion atribuida a equipo distinto del de la sonda): ' + CAST(@r AS VARCHAR(12));
-- Energia y marcha por lote: la funcion de la base (fn_vx_lote_equipo_mes) contra la suma directa de lecturas por equipo_num (sonda) de L2 en las horas reales del lote
;WITH lt AS (SELECT l.lote_id, l.inicio_real, l.fin_real FROM dbo.ProduccionLotes l WHERE l.linea = 2 AND l.estado = 'TERMINADO' AND l.inicio_real IS NOT NULL AND l.fin_real IS NOT NULL),
      f AS (SELECT lt.lote_id, SUM(x.kwh) AS kwh FROM lt CROSS APPLY dbo.fn_vx_lote_equipo_mes(lt.lote_id, NULL, NULL, '2026-09-02T00:00:00') x WHERE x.es_cero = 1 GROUP BY lt.lote_id),
      d AS (SELECT lt.lote_id, SUM(CAST(l.wh AS BIGINT)) / 1000.0 AS kwh FROM lt JOIN #L l ON l.instante >= lt.inicio_real AND l.instante < lt.fin_real AND l.eq_lect LIKE 'CERO-%' GROUP BY lt.lote_id)
SELECT @r = COUNT(*), @r2 = SUM(CASE WHEN ABS(ISNULL(f.kwh, 0) - ISNULL(d.kwh, 0)) > 0.01 THEN 1 ELSE 0 END) FROM lt LEFT JOIN f ON f.lote_id = lt.lote_id LEFT JOIN d ON d.lote_id = lt.lote_id;
INSERT @res (est, txt) SELECT CASE WHEN @r = 3 AND @r2 = 0 THEN 'OK' ELSE 'FALLO' END, N'1.14 kWh de CEROS por lote: funcion de la base = suma de lecturas por equipo_num (sonda), lotes comparados=' + CAST(@r AS VARCHAR(4)) + N', con diferencia=' + CAST(ISNULL(@r2, -1) AS VARCHAR(4));

-- ===== 2. Lotes de L2 =====
SELECT @r = COUNT(*) FROM dbo.ProduccionLotes WHERE linea = 2;
INSERT @res (est, txt) SELECT CASE WHEN @r = 3 THEN 'OK' ELSE 'FALLO' END, N'2.1 Lotes de L2: ' + CAST(@r AS VARCHAR(6)) + N' (se esperan 3)';
SELECT @r = COUNT(*) FROM #pl p JOIN dbo.ProduccionLotes l ON l.linea = 2 AND l.inicio_real = p.ini AND l.fin_real = p.fin AND l.inicio_prog = p.ini AND l.fin_prog = p.fin AND l.estado = 'TERMINADO'
JOIN dbo.ProduccionProductos pp ON pp.producto_id = l.producto_id AND pp.nombre = p.producto JOIN dbo.ProduccionFormatos f ON f.formato_id = l.formato_id AND f.area_m2 = p.area;
INSERT @res (est, txt) SELECT CASE WHEN @r = 3 THEN 'OK' ELSE 'FALLO' END, N'2.2 Lotes con producto, formato (area), horas programadas y reales EXACTAS del plan y TERMINADO: ' + CAST(@r AS VARCHAR(6)) + N' de 3';
SELECT @r = COUNT(*) FROM dbo.ProduccionLotes WHERE linea = 2 AND estado IN ('DETENIDO', 'CANCELADO');
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'2.3 Lotes DETENIDO o CANCELADO en L2: ' + CAST(@r AS VARCHAR(6));
SELECT @r = COUNT(*) FROM #pl p JOIN dbo.ProduccionLotes l ON l.linea = 2 AND l.inicio_real = p.ini
CROSS APPLY (SELECT TOP (1) c.* FROM dbo.ProduccionLoteCierre c WHERE c.lote_id = l.lote_id ORDER BY c.version DESC) c
WHERE c.m2_censado_primera = ROUND(p.m2 * p.p1, 2) AND c.m2_censado_segunda = ROUND(p.m2 * p.p2, 2) AND c.m2_censado_rotura = ROUND(p.m2 - ROUND(p.m2 * p.p1, 2) - ROUND(p.m2 * p.p2, 2), 2)
  AND c.m2_censado_primera + c.m2_censado_segunda + c.m2_censado_rotura = p.m2;
INSERT @res (est, txt) SELECT CASE WHEN @r = 3 THEN 'OK' ELSE 'FALLO' END, N'2.4 m2 por calidad (A 90/9/1, B 92/5/3, C 89/9/2; suman el total del plan): ' + CAST(@r AS VARCHAR(6)) + N' de 3';
SELECT @r = COUNT(*) FROM #pl p JOIN dbo.ProduccionLotes l ON l.linea = 2 AND l.inicio_real = p.ini
JOIN dbo.ProduccionTramos t ON t.lote_id = l.lote_id JOIN dbo.ProduccionTramoM2 m ON m.tramo_id = t.tramo_id WHERE m.m2_primera = ROUND(p.m2 * p.p1, 2);
INSERT @res (est, txt) SELECT CASE WHEN @r >= 3 THEN 'OK' ELSE 'FALLO' END, N'2.5 m2 de primera guardado en los tramos de los 3 lotes: ' + CAST(@r AS VARCHAR(6)) + N' tramos coinciden';
SELECT @r = COUNT(*) FROM dbo.ProduccionLotes l JOIN dbo.fn_vx_lote_condicion('2026-08-01') c ON c.lote_id = l.lote_id WHERE l.linea = 2 AND c.condicion = 'EN_TRANSICION';
SELECT @r2 = COUNT(*) FROM dbo.ProduccionLotes l JOIN dbo.fn_vx_lote_condicion('2026-08-01') c ON c.lote_id = l.lote_id JOIN dbo.ProduccionProductos pp ON pp.producto_id = l.producto_id
WHERE l.linea = 2 AND c.condicion = 'EN_TRANSICION' AND pp.nombre = N'Cervino blanco';
INSERT @res (est, txt) SELECT CASE WHEN @r = 1 AND @r2 = 1 THEN 'OK' ELSE 'FALLO' END,
  N'2.6 fn_vx_lote_condicion(2026-08-01): lotes EN_TRANSICION=' + CAST(@r AS VARCHAR(4)) + N' (solo B, Cervino=' + CAST(@r2 AS VARCHAR(4)) + N'). Nota: la funcion mira el estado ACTUAL (EN_PROCESO/DETENIDO); con B ya TERMINADO por la etapa 40 no puede dar EN_TRANSICION';
-- Equivalente historico: B cruza el 01/08 05:00 UTC y A, C no
SELECT @r = COUNT(*) FROM dbo.ProduccionLotes l WHERE l.linea = 2 AND l.inicio_real < '2026-08-01T05:00:00' AND l.fin_real > '2026-08-01T05:00:00';
SELECT @r2 = COUNT(*) FROM dbo.ProduccionLotes l JOIN dbo.ProduccionProductos pp ON pp.producto_id = l.producto_id WHERE l.linea = 2 AND l.inicio_real < '2026-08-01T05:00:00' AND l.fin_real > '2026-08-01T05:00:00' AND pp.nombre = N'Cervino blanco';
INSERT @res (est, txt) SELECT CASE WHEN @r = 1 AND @r2 = 1 THEN 'OK' ELSE 'FALLO' END, N'2.7 Historico: solo B (Cervino blanco) esta abierto al cruzar el 01/08 (lotes que cruzan=' + CAST(@r AS VARCHAR(4)) + N')';
SELECT @r = COUNT(*) FROM dbo.ProduccionLoteMes lm JOIN dbo.ProduccionLotes l ON l.lote_id = lm.lote_id JOIN dbo.ProduccionProductos pp ON pp.producto_id = l.producto_id
WHERE l.linea = 2 AND pp.nombre = N'Cervino blanco' AND lm.mes = '2026-07-01' AND lm.estado_lote LIKE '%TRANSICION%';
INSERT @res (est, txt) SELECT CASE WHEN @r >= 1 THEN 'OK' ELSE 'AVISO' END, N'2.8 ProduccionLoteMes de julio de B marcado En transicion (corte 60_corte): ' + CAST(@r AS VARCHAR(4));
-- piezas del plan repartidas
SELECT @r = COUNT(*) FROM #pl p JOIN dbo.ProduccionLotes l ON l.linea = 2 AND l.inicio_real = p.ini
CROSS APPLY (SELECT SUM(m.valor) AS pz FROM dbo.Mediciones m JOIN dbo.Variables v ON v.variable_id = m.variable_id AND v.codigo = 'PIEZAS' WHERE m.event_time > p.ini AND m.event_time <= p.fin) s
WHERE ABS(ISNULL(s.pz, 0) - p.pz) <= p.pz * 0.01;
INSERT @res (est, txt) SELECT CASE WHEN @r = 3 THEN 'OK' ELSE 'FALLO' END, N'2.9 Piezas (Mediciones PIEZAS) dentro del 1 % de las del plan (500.000 / 708.333 / 1.227.778): ' + CAST(@r AS VARCHAR(4)) + N' de 3';

-- ===== 3. Horas NULL o fuera de la ventana =====
SELECT @r = COUNT(*) FROM dbo.ProduccionLotes l WHERE l.linea = 2 AND (l.inicio_prog IS NULL OR l.fin_prog IS NULL OR l.inicio_real IS NULL OR l.fin_real IS NULL OR l.inicio_prog < @t0 OR l.fin_prog > @t1 OR l.inicio_real < @t0 OR l.fin_real > @t1);
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'3.1 Lotes con hora NULL o fuera de la ventana: ' + CAST(@r AS VARCHAR(6));
SELECT @r = COUNT(*) FROM dbo.ProduccionTramos t JOIN dbo.ProduccionLotes l ON l.lote_id = t.lote_id WHERE l.linea = 2
 AND (t.inicio_clic IS NULL OR t.cierre_clic IS NULL OR t.inicio_real IS NULL OR t.fin_real IS NULL OR t.sellado_en IS NULL OR t.inicio_real < @t0 OR t.fin_real > @t1 OR t.cierre_clic > @t1 OR t.sellado_en > @t1);
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'3.2 Tramos de produccion con hora NULL o fuera de la ventana: ' + CAST(@r AS VARCHAR(6));
SELECT @r = COUNT(*) FROM dbo.ProduccionLoteCierre c JOIN dbo.ProduccionLotes l ON l.lote_id = c.lote_id WHERE l.linea = 2 AND (c.cerrado_en IS NULL OR c.cerrado_en < @t0 OR c.cerrado_en > @t1);
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'3.3 Cierres de lote con hora NULL o fuera de la ventana: ' + CAST(@r AS VARCHAR(6));
SELECT @r = COUNT(*) FROM dbo.Paros p WHERE p.inicio >= @t0 AND p.inicio < @t1 AND (p.inicio IS NULL OR (p.fin IS NOT NULL AND (p.fin > @t1 OR p.fin < p.inicio)));
SELECT @r2 = COUNT(*) FROM dbo.Paros p WHERE p.inicio >= @t0 AND p.inicio < @t1 AND p.fin IS NULL;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'3.4 Paros con hora fuera de la ventana o fin < inicio: ' + CAST(@r AS VARCHAR(6)) + N' (paros sin fin, solo informativo: ' + CAST(@r2 AS VARCHAR(6)) + N')';
SELECT @r = COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE motivo LIKE N'MINADO L2/%' AND (fecha_inicio IS NULL OR fecha_fin IS NULL OR retirado_en IS NULL OR llegada_lugar_en IS NULL OR fecha_inicio < @t0 OR fecha_fin > @t1);
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'3.5 Ordenes de mantenimiento con hora NULL o fuera de la ventana: ' + CAST(@r AS VARCHAR(6));
SELECT @r = COUNT(*) FROM dbo.TomaInversorHistorial WHERE motivo LIKE N'MINADO L2 jul-ago%' AND (desde IS NULL OR desde < @t0 OR desde > @t1);
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'3.6 Relevos de CERO con hora NULL o fuera de la ventana: ' + CAST(@r AS VARCHAR(6));
SELECT @r = COUNT(*) FROM dbo.LecturasInversor5min WHERE instante <= @t0 AND instante > DATEADD(DAY, -1, @t0) AND toma_num IN (SELECT toma_num FROM #t2);
SELECT @r2 = COUNT(*) FROM dbo.LecturasInversor5min WHERE instante > @t1;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 AND @r2 = 0 THEN 'OK' ELSE 'FALLO' END, N'3.7 Lecturas en el dia anterior a la ventana (' + CAST(@r AS VARCHAR(9)) + N') o despues de ella (' + CAST(@r2 AS VARCHAR(9)) + N')';
SELECT @r = COUNT(*) FROM dbo.EventosInversor e JOIN #t2 t ON t.toma_num = e.toma_num WHERE e.instante > @t1 OR (e.instante > DATEADD(DAY, -1, @t0) AND e.instante <= @t0);
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'3.8 Eventos de inversor de L2 fuera de la ventana: ' + CAST(@r AS VARCHAR(9));
SELECT @r = COUNT(*) FROM dbo.SesionesMarcha s JOIN #t2 t ON t.toma_num = s.toma_num WHERE s.inicio IS NULL OR s.inicio > @t1 OR (s.inicio > DATEADD(DAY, -1, @t0) AND s.inicio < DATEADD(MINUTE, -5, @t0));
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'3.9 Sesiones de L2 con inicio NULL o fuera de la ventana: ' + CAST(@r AS VARCHAR(9));

-- ===== 4. L1 y L4 (y todo lo que no es L2) sin datos; calendario =====
SELECT @r = COUNT(*) FROM dbo.LecturasInversor5min l JOIN #tn t ON t.toma_num = l.toma_num WHERE l.instante > @t0 AND l.instante <= @t1 AND t.lin IN (1, 4);
SELECT @r2 = COUNT(*) FROM dbo.LecturasInversor5min l JOIN #tn t ON t.toma_num = l.toma_num WHERE l.instante > @t0 AND l.instante <= @t1 AND t.lin NOT IN (1, 4);
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'4.1 Lecturas de L1 y L4 en jul-ago: ' + CAST(@r AS VARCHAR(12)) + N' (las demas lineas no L2, informativo: ' + CAST(@r2 AS VARCHAR(12)) + N')';
SELECT @r = COUNT(*) FROM dbo.Paros p LEFT JOIN dbo.Lineas ln ON ln.linea_id = p.linea_id LEFT JOIN dbo.CajasInversores cj ON cj.caja_id = p.caja_id
LEFT JOIN dbo.Tomas tm ON tm.toma_id = p.toma_id LEFT JOIN dbo.CajasInversores cj2 ON cj2.caja_id = tm.caja_id
WHERE p.inicio >= @t0 AND p.inicio < @t1 AND (ln.numero IN (1, 4) OR cj.linea IN (1, 4) OR cj2.linea IN (1, 4));
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'4.2 Paros en L1 o L4 (por linea, caja o toma): ' + CAST(@r AS VARCHAR(6));
SELECT @r = COUNT(*) FROM dbo.ProduccionLotes WHERE linea IN (1, 4);
SELECT @r2 = COUNT(*) FROM dbo.ProduccionLotes WHERE linea <> 2 AND inicio_prog >= @t0 AND inicio_prog < @t1;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 AND @r2 = 0 THEN 'OK' ELSE 'FALLO' END, N'4.3 Lotes de L1/L4 (' + CAST(@r AS VARCHAR(6)) + N') y de cualquier linea distinta de L2 en jul-ago (' + CAST(@r2 AS VARCHAR(6)) + N')';
SELECT @r = COUNT(*) FROM dbo.SesionesMarcha s JOIN #tn t ON t.toma_num = s.toma_num WHERE s.inicio > @t0 AND s.inicio <= @t1;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'4.4 Sesiones de marcha fuera de L2 en jul-ago: ' + CAST(@r AS VARCHAR(9));
-- calendario: una sola fila por linea que cubre toda la ventana (sin rotacion)
CREATE TABLE #cal (numero TINYINT, esperado VARCHAR(20), filas INT, cubre INT, ok_estado INT);
INSERT #cal SELECT ln.numero, CASE WHEN ln.numero IN (1, 4) THEN 'APAGADA_PROGRAMA' ELSE 'ACTIVA' END,
  (SELECT COUNT(*) FROM dbo.CalendarioLineas c WHERE c.linea_id = ln.linea_id AND c.desde < @t1 AND ISNULL(c.hasta, '9999-12-31') > @t0),
  (SELECT COUNT(*) FROM dbo.CalendarioLineas c WHERE c.linea_id = ln.linea_id AND c.desde <= @t0 AND (c.hasta IS NULL OR c.hasta >= @t1)),
  (SELECT COUNT(*) FROM dbo.CalendarioLineas c WHERE c.linea_id = ln.linea_id AND c.desde <= @t0 AND (c.hasta IS NULL OR c.hasta >= @t1)
      AND c.estado = CASE WHEN ln.numero IN (1, 4) THEN 'APAGADA_PROGRAMA' ELSE 'ACTIVA' END)
FROM dbo.Lineas ln WHERE ln.numero BETWEEN 1 AND 6;
SELECT @r = COUNT(*) FROM #cal WHERE filas = 1 AND cubre = 1 AND ok_estado = 1;
SELECT @txt = STRING_AGG(CONCAT('L', numero, '=', filas, '/', cubre, '/', ok_estado), ' ') FROM #cal;
INSERT @res (est, txt) SELECT CASE WHEN @r = 6 THEN 'OK' ELSE 'FALLO' END, N'4.5 Calendario: L1 y L4 APAGADA_PROGRAMA, L2 L3 L5 L6 ACTIVA, una fila por linea que cubre jul-ago (sin rotacion): ' + CAST(@r AS VARCHAR(2)) + N' de 6 (linea=filas/cubre/estado_ok: ' + ISNULL(@txt, N'') + N')';
SELECT @r = COUNT(*) FROM dbo.CalendarioLineas c JOIN dbo.Lineas ln ON ln.linea_id = c.linea_id WHERE ln.numero = 2 AND c.estado <> 'ACTIVA' AND c.desde < @t1 AND ISNULL(c.hasta, '9999-12-31') > @t0;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'4.6 L2 con algun tramo del calendario no ACTIVO en jul-ago: ' + CAST(@r AS VARCHAR(6));

-- ===== 5. Paros del plan con equipos encendidos =====
CREATE TABLE #pp (cod VARCHAR(30) COLLATE DATABASE_DEFAULT, ini DATETIME2(0), fin DATETIME2(0), causa VARCHAR(30) COLLATE DATABASE_DEFAULT);
INSERT #pp VALUES ('CF', '2026-07-21T13:00:00', '2026-07-21T19:00:00', 'CAMBIO_FORMATO'), ('HU', '2026-08-05T22:00:00', '2026-08-05T23:00:00', 'CAMBIO_REFERENCIA');
DECLARE @cod VARCHAR(30), @pi DATETIME2(0), @pf DATETIME2(0), @pc VARCHAR(30), @ven INT, @run INT, @mint INT, @kwh DECIMAL(14, 3), @pz DECIMAL(18, 4), @np INT, @con INT;
DECLARE cpp CURSOR LOCAL FAST_FORWARD FOR SELECT cod, ini, fin, causa FROM #pp ORDER BY ini;
OPEN cpp; FETCH cpp INTO @cod, @pi, @pf, @pc;
WHILE @@FETCH_STATUS = 0
BEGIN
    SELECT @np = COUNT(*), @con = SUM(CASE WHEN p.conectado = 1 AND p.detiene_linea = 1 THEN 1 ELSE 0 END)
    FROM dbo.Paros p JOIN dbo.CausasParo c ON c.causa_id = p.causa_id JOIN dbo.Lineas ln ON ln.linea_id = p.linea_id AND ln.numero = 2
    WHERE p.alcance = 'LINEA' AND p.inicio = @pi AND p.fin = @pf AND c.codigo = @pc;
    INSERT @res (est, txt) SELECT CASE WHEN @np = 1 AND @con = 1 THEN 'OK' ELSE 'FALLO' END, N'5.' + @cod + N'a Paro de linea L2 ' + CONVERT(VARCHAR(16), @pi, 126) + N' a ' + CONVERT(VARCHAR(16), @pf, 126) + N' UTC, causa ' + @pc + N', conectado=1 y detiene la linea: paros=' + CAST(@np AS VARCHAR(4)) + N', con conectado/detiene=' + CAST(ISNULL(@con, 0) AS VARCHAR(4));
    SELECT @ven = COUNT(DISTINCT instante), @kwh = SUM(CAST(wh AS BIGINT)) / 1000.0 FROM #L WHERE instante > @pi AND instante <= @pf AND seg > 0;
    SELECT @mint = MIN(c) FROM (SELECT COUNT(DISTINCT toma_num) AS c FROM #L WHERE instante > @pi AND instante <= @pf AND seg > 0 GROUP BY instante) q;
    SELECT @pz = SUM(m.valor) FROM dbo.Mediciones m JOIN dbo.Variables v ON v.variable_id = m.variable_id AND v.codigo = 'PIEZAS' WHERE m.event_time > @pi AND m.event_time <= @pf;
    SELECT @run = DATEDIFF(MINUTE, @pi, @pf) / 5;
    INSERT @res (est, txt) SELECT CASE WHEN @ven = @run AND ISNULL(@mint, 0) >= 5 AND ISNULL(@kwh, 0) > 0 AND ISNULL(@pz, 0) = 0 THEN 'OK' ELSE 'FALLO' END,
        N'5.' + @cod + N'b Durante el paro: ventanas con equipos en marcha=' + CAST(@ven AS VARCHAR(6)) + N' de ' + CAST(@run AS VARCHAR(6)) + N', minimo de tomas en marcha por ventana=' + CAST(ISNULL(@mint, 0) AS VARCHAR(6)) + N' (>=5), kWh=' + CAST(ISNULL(@kwh, 0) AS VARCHAR(20)) + N' (>0), piezas=' + CAST(ISNULL(@pz, 0) AS VARCHAR(20)) + N' (0)';
    FETCH cpp INTO @cod, @pi, @pf, @pc;
END
CLOSE cpp; DEALLOCATE cpp;

-- ===== 6. Mantenimiento y anomalias =====
CREATE TABLE #mt (cod VARCHAR(30) COLLATE DATABASE_DEFAULT, ret DATETIME2(0), fin DATETIME2(0));
INSERT #mt VALUES ('CERO-053', '2026-08-18T15:10:00', '2026-08-22T19:00:00'), ('CERO-010', '2026-08-22T15:10:00', '2026-08-26T19:00:00');
SELECT @r = COUNT(*) FROM #mt m JOIN dbo.Equipos e ON e.codigo = m.cod
JOIN dbo.IntervencionesMantenimiento i ON i.equipo_id = e.equipo_id AND i.clase = 'CORRECTIVO' AND i.estado = 'CERRADA' AND i.retirado_en = m.ret AND i.fecha_fin = m.fin AND i.llegada_lugar_en IS NOT NULL AND i.motivo LIKE N'MINADO L2/%'
WHERE DATEDIFF(HOUR, m.ret, m.fin) BETWEEN 96 AND 100;
INSERT @res (est, txt) SELECT CASE WHEN @r = 2 THEN 'OK' ELSE 'FALLO' END, N'6.1 Correctivas CERRADAS de 053 (18/08) y 010 (22/08), retirado y fin exactos, ~4 dias hasta DISPONIBLE: ' + CAST(@r AS VARCHAR(4)) + N' de 2';
SELECT @r = COUNT(*) FROM dbo.vw_EquipoLugarVigente WHERE equipo_codigo IN ('CERO-053', 'CERO-010') AND lugar_codigo = 'DISPONIBLES';
SELECT @r2 = COUNT(*) FROM dbo.vw_EquipoLugarVigente v JOIN #mt m ON m.cod = v.equipo_codigo WHERE v.lugar_codigo = 'DISPONIBLES' AND v.desde = m.fin;
INSERT @res (est, txt) SELECT CASE WHEN @r = 2 AND @r2 = 2 THEN 'OK' ELSE 'FALLO' END, N'6.2 053 y 010 DISPONIBLES (banco) desde la hora de fin de la reparacion: ' + CAST(@r AS VARCHAR(4)) + N' disponibles, ' + CAST(@r2 AS VARCHAR(4)) + N' con la hora exacta';
SELECT @r = COUNT(*) FROM dbo.IntervencionesMantenimiento i WHERE i.motivo LIKE N'MINADO L2/%' AND (SELECT COUNT(*) FROM dbo.IntervencionRepuestos x WHERE x.intervencion_id = i.intervencion_id) > 0;
INSERT @res (est, txt) SELECT CASE WHEN @r = 2 THEN 'OK' ELSE 'AVISO' END, N'6.3 Correctivas con repuestos cargados: ' + CAST(@r AS VARCHAR(4)) + N' de 2';
-- anomalias en las lecturas (corriente > 2,4 A = 240 cA, o temperatura de motor >= 65 C = 650 dC) por CERO y por periodo
CREATE TABLE #an (cod VARCHAR(30) COLLATE DATABASE_DEFAULT, sem INT, n INT);
INSERT #an SELECT e.codigo, DATEDIFF(DAY, '2026-07-01', DATEADD(HOUR, -5, l.instante)) / 7, COUNT(*)
FROM dbo.LecturasInversor5min l JOIN #t2 t ON t.toma_num = l.toma_num JOIN dbo.Equipos e ON e.equipo_num = l.equipo_num
WHERE l.instante > @t0 AND l.instante <= @t1 AND e.codigo LIKE 'CERO-%' AND (l.corr_prom_ca > 240 OR l.temp_motor_prom_dc >= 650) GROUP BY e.codigo, DATEDIFF(DAY, '2026-07-01', DATEADD(HOUR, -5, l.instante)) / 7;
DECLARE @a1 INT, @a2 INT, @a3 INT;
SELECT @a1 = ISNULL(SUM(CASE WHEN sem BETWEEN 0 AND 1 THEN n END), 0), @a2 = ISNULL(SUM(CASE WHEN sem BETWEEN 3 AND 4 THEN n END), 0), @a3 = ISNULL(SUM(CASE WHEN sem BETWEEN 5 AND 6 THEN n END), 0) FROM #an WHERE cod = 'CERO-053';
INSERT @res (est, txt) SELECT CASE WHEN @a1 > 0 AND @a2 > @a1 AND @a3 > @a2 THEN 'OK' ELSE 'FALLO' END, N'6.4 Anomalias (ventanas > 2,4 A o >= 65 C) de CERO-053 crecientes: sem 1-2=' + CAST(@a1 AS VARCHAR(6)) + N', sem 4-5=' + CAST(@a2 AS VARCHAR(6)) + N', sem 6-7=' + CAST(@a3 AS VARCHAR(6)) + N' (desde julio, hasta la falla del 18/08)';
SELECT @a1 = ISNULL(SUM(CASE WHEN sem BETWEEN 0 AND 1 THEN n END), 0), @a2 = ISNULL(SUM(CASE WHEN sem BETWEEN 3 AND 4 THEN n END), 0), @a3 = ISNULL(SUM(CASE WHEN sem BETWEEN 6 AND 7 THEN n END), 0) FROM #an WHERE cod = 'CERO-010';
INSERT @res (est, txt) SELECT CASE WHEN @a1 > 0 AND @a2 > @a1 AND @a3 > @a2 THEN 'OK' ELSE 'FALLO' END, N'6.5 Anomalias de CERO-010 crecientes: sem 1-2=' + CAST(@a1 AS VARCHAR(6)) + N', sem 4-5=' + CAST(@a2 AS VARCHAR(6)) + N', sem 7-8=' + CAST(@a3 AS VARCHAR(6)) + N' (hasta la falla del 22/08)';
SELECT @a1 = ISNULL(SUM(n), 0) FROM #an WHERE cod = 'CERO-060';
SELECT @a2 = ISNULL(SUM(n), 0) FROM #an WHERE cod = 'CERO-069';
SELECT @a3 = ISNULL(SUM(n), 0) FROM #an WHERE cod = 'CERO-053';
INSERT @res (est, txt) SELECT CASE WHEN @a1 > 0 AND @a2 > 0 AND @a1 < @a3 AND @a2 < @a3 THEN 'OK' ELSE 'FALLO' END, N'6.6 CERO-060 (' + CAST(@a1 AS VARCHAR(6)) + N') y CERO-069 (' + CAST(@a2 AS VARCHAR(6)) + N') con anomalias leves (>0 y menos que el 053 = ' + CAST(@a3 AS VARCHAR(6)) + N')';
-- advertencias derivadas por el sistema (RECALENTAMIENTO / SOBRECORRIENTE) por equipo
SELECT @r = COUNT(DISTINCT e.codigo) FROM dbo.CambiosEstado c JOIN dbo.Equipos e ON e.equipo_id = c.equipo_id JOIN dbo.CatalogosValores v ON v.valor_id = c.advertencia_valor_id AND v.codigo IN ('RECALENTAMIENTO', 'SOBRECORRIENTE')
WHERE c.tipo = 'ADVERTENCIA' AND e.codigo IN ('CERO-053', 'CERO-010', 'CERO-060', 'CERO-069');
INSERT @res (est, txt) SELECT CASE WHEN @r = 4 THEN 'OK' ELSE 'FALLO' END, N'6.7 Advertencias RECALENTAMIENTO/SOBRECORRIENTE derivadas para 053, 010, 060 y 069: ' + CAST(@r AS VARCHAR(4)) + N' de 4 equipos';
SELECT @r = COUNT(*) FROM dbo.CambiosEstado c JOIN dbo.Equipos e ON e.equipo_id = c.equipo_id WHERE c.tipo = 'ADVERTENCIA' AND e.codigo IN ('CERO-060', 'CERO-069') AND c.estado = 'PENDIENTE';
INSERT @res (est, txt) SELECT CASE WHEN @r >= 1 THEN 'OK' ELSE 'AVISO' END, N'6.8 Advertencias PENDIENTES de 060/069 en la Bandeja (candidatos sep-oct; el resolutor puede haberlas cerrado): ' + CAST(@r AS VARCHAR(6));
SELECT @r = COUNT(*) FROM dbo.EventosInversor e JOIN dbo.Equipos q ON q.equipo_num = e.equipo_num WHERE e.instante > @t0 AND e.instante <= @t1 AND q.codigo IN ('CERO-053', 'CERO-010') AND e.tipo LIKE '%FALLA%';
INSERT @res (est, txt) SELECT CASE WHEN @r >= 2 THEN 'OK' ELSE 'FALLO' END, N'6.9 Eventos de falla (oC en 053, oH1 en 010) registrados: ' + CAST(@r AS VARCHAR(6));

-- ===== 7. Produccion solo con lote EN_PROCESO y CERO del conjunto =====
CREATE TABLE #pz (equipo VARCHAR(30) COLLATE DATABASE_DEFAULT, t DATETIME2(0), valor DECIMAL(18, 6));
INSERT #pz SELECT e.codigo, m.event_time, m.valor FROM dbo.Mediciones m JOIN dbo.Variables v ON v.variable_id = m.variable_id AND v.codigo = 'PIEZAS' JOIN dbo.Equipos e ON e.equipo_id = m.equipo_id
WHERE m.event_time > @t0 AND m.event_time <= @t1 AND m.provenance = 'SIMULADA';
SELECT @r = COUNT(*) FROM #pz;
INSERT @res (est, txt) SELECT CASE WHEN @r > 0 THEN 'OK' ELSE 'FALLO' END, N'7.0 Mediciones de PIEZAS en la ventana: ' + CAST(@r AS VARCHAR(12));
SELECT @r = COUNT(*) FROM #pz z WHERE NOT EXISTS (SELECT 1 FROM dbo.ProduccionLotes l WHERE l.linea = 2 AND l.estado = 'TERMINADO' AND z.t > l.inicio_real AND z.t <= l.fin_real);
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'7.1 Piezas fuera de las horas de un lote (cambio de formato, hueco, antes o despues): ' + CAST(@r AS VARCHAR(12));
SELECT @r = COUNT(*) FROM #pz z JOIN #pl p ON z.t > p.ini AND z.t <= p.fin WHERE NOT EXISTS (SELECT 1 FROM #set s WHERE s.per = p.letra AND s.cod = z.equipo);
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'7.2 Piezas de un CERO que no esta en el conjunto del lote (A: 060,010,053,033,056; B: sin 056; C: +069,021,039): ' + CAST(@r AS VARCHAR(12));
-- cada CERO en marcha en el lote produce: ventanas (equipo, instante) con seg>0 vs mediciones de piezas
SELECT @r = COUNT(*) FROM (SELECT DISTINCT l.eq_lect, l.instante FROM #L l JOIN #pl p ON l.instante > p.ini AND l.instante <= p.fin WHERE l.eq_lect LIKE 'CERO-%' AND l.seg > 0) q;
SELECT @r2 = COUNT(*) FROM #pz;
SELECT @r3 = COUNT(*) FROM (SELECT DISTINCT l.eq_lect, l.instante FROM #L l JOIN #pl p ON l.instante > p.ini AND l.instante <= p.fin WHERE l.eq_lect LIKE 'CERO-%' AND l.seg > 0) q
  WHERE NOT EXISTS (SELECT 1 FROM #pz z WHERE z.equipo = q.eq_lect AND z.t = q.instante);
INSERT @res (est, txt) SELECT CASE WHEN @r3 = 0 AND @r = @r2 THEN 'OK' ELSE 'FALLO' END, N'7.3 CEROS en marcha dentro de un lote (' + CAST(@r AS VARCHAR(12)) + N') = mediciones de piezas (' + CAST(@r2 AS VARCHAR(12)) + N'); CEROS en marcha sin pieza: ' + CAST(@r3 AS VARCHAR(12));
SELECT @r = COUNT(*) FROM #L l JOIN #pl p ON l.instante > p.ini AND l.instante <= p.fin WHERE l.eq_lect LIKE 'CERO-%' AND l.seg > 0 AND NOT EXISTS (SELECT 1 FROM #set s WHERE s.per = p.letra AND s.cod = l.eq_lect);
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'7.4 Lecturas en marcha de un CERO que no es del conjunto del lote: ' + CAST(@r AS VARCHAR(12));
-- la produccion de la base (corte por mes) usa el historial de tomas: piezas por lote del corte vs piezas medidas
SELECT @r = COUNT(*) FROM dbo.ProduccionLoteMes lm JOIN dbo.ProduccionLotes l ON l.lote_id = lm.lote_id WHERE l.linea = 2 AND lm.mes IN ('2026-07-01', '2026-08-01');
INSERT @res (est, txt) SELECT CASE WHEN @r >= 4 THEN 'OK' ELSE 'AVISO' END, N'7.5 Filas lote x mes del corte (60_corte): ' + CAST(@r AS VARCHAR(4)) + N' (se esperan 4: A jul, B jul, B ago, C ago)';
SELECT @r = COUNT(*) FROM dbo.ProduccionLoteMes lm JOIN dbo.ProduccionLotes l ON l.lote_id = lm.lote_id JOIN #pl p ON p.ini = l.inicio_real
WHERE l.linea = 2 AND lm.mes IN ('2026-07-01', '2026-08-01') AND lm.piezas IS NOT NULL AND lm.kwh > 0 AND lm.horas > 0;
INSERT @res (est, txt) SELECT CASE WHEN @r >= 4 THEN 'OK' ELSE 'AVISO' END, N'7.6 Filas del corte con piezas, kWh y horas > 0: ' + CAST(@r AS VARCHAR(4)) + N' de 4';

-- ===== 8. Errores del minado (resumen por codigo; AVISO = se listan y siguen) =====
SELECT @r = COUNT(*) FROM dbo.MinadoCorrida WHERE Bloque = N'L2_JUL_AGO' AND CONVERT(VARCHAR(7), Mes, 120) IN ('2026-07', '2026-08');
INSERT @res (est, txt) SELECT CASE WHEN @r >= 2 THEN 'OK' ELSE 'FALLO' END, N'8.0 Corridas de revision del minado L2 (julio y agosto): ' + CAST(@r AS VARCHAR(4)) + N' (se esperan 2)';
INSERT @res (est, txt)
SELECT 'AVISO', N'8.1 MinadoError ' + CONVERT(VARCHAR(7), k.Mes, 120) + N' ' + e.Codigo + N' (' + e.Estado + N') = ' + CAST(COUNT(*) AS VARCHAR(9))
FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId JOIN dbo.MinadoCorrida k ON k.CorridaId = f.CorridaId
WHERE CONVERT(VARCHAR(7), k.Mes, 120) IN ('2026-07', '2026-08') AND k.Bloque = N'L2_JUL_AGO' GROUP BY CONVERT(VARCHAR(7), k.Mes, 120), e.Codigo, e.Estado ORDER BY 2;
SELECT @r = COUNT(*) FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId JOIN dbo.MinadoCorrida k ON k.CorridaId = f.CorridaId WHERE CONVERT(VARCHAR(7), k.Mes, 120) IN ('2026-07', '2026-08') AND k.Bloque = N'L2_JUL_AGO';
INSERT @res (est, txt) SELECT 'AVISO', N'8.2 Total de errores del minado L2 jul-ago: ' + CAST(@r AS VARCHAR(9)) + N' (por norma del minado se listan y no detienen)';

-- ===== Salida =====
SELECT est + ' | ' + txt AS resultado FROM @res ORDER BY n;
SELECT 'TOTAL: OK=' + CAST(SUM(CASE WHEN est = 'OK' THEN 1 ELSE 0 END) AS VARCHAR(4)) + ' FALLO=' + CAST(SUM(CASE WHEN est = 'FALLO' THEN 1 ELSE 0 END) AS VARCHAR(4)) + ' AVISO=' + CAST(SUM(CASE WHEN est = 'AVISO' THEN 1 ELSE 0 END) AS VARCHAR(4)) AS total FROM @res;
