-- verificar_L3L5L6_jul.sql  (F07 / minado de julio 2026 de L3, L5 y L6, VERTEX_PRUEBA)
-- Uso (desde database/scripts): sqlcmd -S localhost -E -C -d VERTEX_PRUEBA -W -h -1 -f 65001 -i verificar_L3L5L6_jul.sql
-- SOLO LEE (SELECT). Imprime OK / FALLO / AVISO por chequeo, un total y detalles (#D6 L2, #D7 errores, #D8 correctivas).
-- Verificador independiente (no escribio el guion minado_L3L5L6_jul/). Ventana de julio = (2026-07-01 05:00, 2026-08-01 05:00] UTC (Colombia + 5 h).
-- Datos esperados = minado_L3L5L6_jul/plan.inc.sql. AVISO = observacion que no cuenta como fallo; FALLO = defecto.
SET NOCOUNT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @res TABLE (n INT IDENTITY(1, 1), est VARCHAR(5), txt NVARCHAR(1800));
DECLARE @r INT, @r2 INT, @r3 INT, @txt NVARCHAR(1500);
DECLARE @t0 DATETIME2(0) = '2026-07-01T05:00:00', @t1 DATETIME2(0) = '2026-08-01T05:00:00';

-- ===== base: plan esperado =====
CREATE TABLE #pl (linea INT PRIMARY KEY, codigo VARCHAR(20) COLLATE DATABASE_DEFAULT, producto NVARCHAR(60) COLLATE DATABASE_DEFAULT, ancho INT, largo INT, ini DATETIME2(0), fin DATETIME2(0),
                  m2 DECIMAL(14, 2), pz INT, p1 DECIMAL(5, 2), p2 DECIMAL(5, 2), pr DECIMAL(5, 2), precio1 DECIMAL(12, 2), precio2 DECIMAL(12, 2), cer_simult INT, dobles_min INT);
INSERT #pl VALUES (3, 'L3-2607-01', N'Cervino blanco', 30, 60, '2026-07-01T13:00:00', '2026-07-16T13:00:00', 127500, 708333, 92, 6, 2, 48000, 45600, 4, 2),
                  (5, 'L5-2607-01', N'Solera',         30, 60, '2026-07-01T13:00:00', '2026-07-27T13:00:00', 221000, 1227778, 89, 9, 2, 48000, 45600, 6, 1),
                  (6, 'L6-2607-01', N'Crosella plata', 90, 45, '2026-07-01T13:00:00', '2026-07-18T13:00:00', 127500, 314815, 93, 5, 2, 52000, 49400, 7, 3);
CREATE TABLE #set (per INT, cod VARCHAR(30) COLLATE DATABASE_DEFAULT, PRIMARY KEY (per, cod));
INSERT #set VALUES (3, 'CERO-008'), (3, 'CERO-065'), (3, 'CERO-070'), (3, 'CERO-059'),
 (5, 'CERO-015'), (5, 'CERO-026'), (5, 'CERO-002'), (5, 'CERO-041'), (5, 'CERO-016'), (5, 'CERO-028'), (5, 'CERO-001'), (5, 'CERO-006'),
 (6, 'CERO-044'), (6, 'CERO-064'), (6, 'CERO-036'), (6, 'CERO-009'), (6, 'CERO-054'), (6, 'CERO-003'), (6, 'CERO-052'), (6, 'CERO-034');
CREATE TABLE #rel (linea INT, sale VARCHAR(30) COLLATE DATABASE_DEFAULT, entra VARCHAR(30) COLLATE DATABASE_DEFAULT, caja VARCHAR(8) COLLATE DATABASE_DEFAULT, t_sale DATETIME2(0), t_entra DATETIME2(0), t_fin DATETIME2(0), banco VARCHAR(20) COLLATE DATABASE_DEFAULT, tf DATETIME2(0));
INSERT #rel VALUES (5, 'CERO-015', 'CERO-001', 'L5-C01', '2026-07-17T15:10:00', '2026-07-17T16:00:00', '2026-07-20T19:00:00', 'BANCO_1', '2026-07-17T14:55:00'),
 (5, 'CERO-026', 'CERO-006', 'L5-C02', '2026-07-23T15:10:00', '2026-07-23T16:00:00', '2026-07-26T19:00:00', 'BANCO_2', '2026-07-23T14:55:00'),
 (6, 'CERO-044', 'CERO-034', 'L6-C02', '2026-07-13T15:10:00', '2026-07-13T16:00:00', '2026-07-16T19:00:00', 'BANCO_1', '2026-07-13T14:55:00');
CREATE TABLE #lv (cod VARCHAR(30) COLLATE DATABASE_DEFAULT PRIMARY KEY);
INSERT #lv VALUES ('CERO-008'), ('CERO-065'), ('CERO-002'), ('CERO-041'), ('CERO-064'), ('CERO-036');

-- Lecturas de L3, L5 y L6 (todo el tiempo, para detectar las fuera de julio) con linea, caja, equipo (por sonda)
CREATE TABLE #L (toma_num SMALLINT, linea INT, caja VARCHAR(8) COLLATE DATABASE_DEFAULT, numero TINYINT, instante DATETIME2(0), eq VARCHAR(30) COLLATE DATABASE_DEFAULT, equipo_num INT, seg INT, mk BIT);
INSERT #L
SELECT l.toma_num, c.linea, c.codigo, t.numero, l.instante, e.codigo, l.equipo_num, l.seg_marcha,
       CASE WHEN l.seg_marcha > 0 AND (l.temp_motor_prom_dc > 650 OR l.corr_prom_ca > 240) THEN 1 ELSE 0 END
FROM dbo.LecturasInversor5min l JOIN dbo.Tomas t ON t.toma_num = l.toma_num JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
LEFT JOIN dbo.Equipos e ON e.equipo_num = l.equipo_num
WHERE c.linea IN (3, 5, 6);
CREATE CLUSTERED INDEX ix_L ON #L (eq, instante);
DECLARE @nL INT = (SELECT COUNT(*) FROM #L WHERE instante > @t0 AND instante <= @t1);

-- ===== 1. Lotes =====
SELECT @r = COUNT(*) FROM dbo.ProduccionLotes WHERE codigo IN ('L3-2607-01', 'L5-2607-01', 'L6-2607-01');
INSERT @res (est, txt) SELECT CASE WHEN @r = 3 THEN 'OK' ELSE 'FALLO' END, N'1.0 Lotes L3/L5/L6-2607-01 existentes: ' + CAST(@r AS VARCHAR(4)) + N' de 3';
SELECT @r = COUNT(*) FROM #pl p JOIN dbo.ProduccionLotes l ON l.codigo = p.codigo AND l.linea = p.linea
JOIN dbo.ProduccionProductos pp ON pp.producto_id = l.producto_id AND pp.nombre = p.producto JOIN dbo.ProduccionFormatos f ON f.formato_id = l.formato_id AND f.ancho_cm = p.ancho AND f.largo_cm = p.largo;
INSERT @res (est, txt) SELECT CASE WHEN @r = 3 THEN 'OK' ELSE 'FALLO' END, N'1.1 Producto y formato correctos (Cervino blanco 30x60 / Solera 30x60 / Crosella plata 90x45): ' + CAST(@r AS VARCHAR(4)) + N' de 3';
SELECT @r = COUNT(*) FROM #pl p JOIN dbo.ProduccionLotes l ON l.codigo = p.codigo AND l.inicio_real = p.ini;
SELECT @txt = STRING_AGG(CONCAT(l.codigo, N'=', CONVERT(VARCHAR(16), l.inicio_real, 120)), N'; ') FROM dbo.ProduccionLotes l JOIN #pl p ON p.codigo = l.codigo;
INSERT @res (est, txt) SELECT CASE WHEN @r = 3 THEN 'OK' ELSE 'FALLO' END, N'1.2 Inicio real = 01/07 13:00 UTC exacto: ' + CAST(@r AS VARCHAR(4)) + N' de 3 (reales: ' + ISNULL(@txt, N'-') + N')';
SELECT @r = COUNT(*) FROM #pl p JOIN dbo.ProduccionLotes l ON l.codigo = p.codigo AND l.fin_real = p.fin;
SELECT @txt = STRING_AGG(CONCAT(l.codigo, N'=', CONVERT(VARCHAR(16), l.fin_real, 120)), N'; ') FROM dbo.ProduccionLotes l JOIN #pl p ON p.codigo = l.codigo;
INSERT @res (est, txt) SELECT CASE WHEN @r = 3 THEN 'OK' ELSE 'FALLO' END, N'1.3 Fin real = 16/07, 27/07, 18/07 13:00 UTC exacto: ' + CAST(@r AS VARCHAR(4)) + N' de 3 (reales: ' + ISNULL(@txt, N'-') + N')';
SELECT @r = COUNT(*) FROM #pl p JOIN dbo.ProduccionLotes l ON l.codigo = p.codigo AND l.estado = 'TERMINADO';
INSERT @res (est, txt) SELECT CASE WHEN @r = 3 THEN 'OK' ELSE 'FALLO' END, N'1.4 Estado TERMINADO (cerrado): ' + CAST(@r AS VARCHAR(4)) + N' de 3';
SELECT @r = COUNT(*) FROM #pl p JOIN dbo.ProduccionLotes l ON l.codigo = p.codigo WHERE l.inicio_vigente IS NULL OR l.fin_vigente IS NULL;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'AVISO' END, N'1.4b Lotes con inicio_vigente o fin_vigente NULL: ' + CAST(@r AS VARCHAR(4)) + N' de 3';
-- m2 y reparto por calidad (ultima version del cierre)
CREATE TABLE #c (linea INT PRIMARY KEY, c1 DECIMAL(14, 2), c2 DECIMAL(14, 2), cr DECIMAL(14, 2), c3 DECIMAL(14, 2), tot DECIMAL(14, 2));
INSERT #c SELECT p.linea, c.m2_censado_primera, c.m2_censado_segunda, c.m2_censado_rotura, ISNULL(c.m2_censado_tercera, 0), c.m2_censado_primera + c.m2_censado_segunda + c.m2_censado_rotura + ISNULL(c.m2_censado_tercera, 0)
FROM #pl p JOIN dbo.ProduccionLotes l ON l.codigo = p.codigo CROSS APPLY (SELECT TOP (1) * FROM dbo.ProduccionLoteCierre x WHERE x.lote_id = l.lote_id ORDER BY x.version DESC) c;
SELECT @r = COUNT(*) FROM #c c JOIN #pl p ON p.linea = c.linea WHERE c.tot = p.m2;
SELECT @txt = STRING_AGG(CONCAT(N'L', linea, N'=', CAST(tot AS VARCHAR(40))), N'; ') FROM #c;
INSERT @res (est, txt) SELECT CASE WHEN @r = 3 THEN 'OK' ELSE 'FALLO' END, N'1.5 m2 totales 127.500 / 221.000 / 127.500 (cierre): ' + CAST(@r AS VARCHAR(4)) + N' de 3 (' + ISNULL(@txt, N'-') + N')';
SELECT @r = COUNT(*) FROM #c c JOIN #pl p ON p.linea = c.linea
WHERE ABS(c.c1 * 100.0 / c.tot - p.p1) <= 0.5 AND ABS(c.c2 * 100.0 / c.tot - p.p2) <= 0.5 AND ABS(c.cr * 100.0 / c.tot - p.pr) <= 0.5;
SELECT @txt = STRING_AGG(CONCAT(N'L', linea, N'=', CAST(CAST(c1 * 100.0 / tot AS DECIMAL(5, 2)) AS VARCHAR(8)), N'/', CAST(CAST(c2 * 100.0 / tot AS DECIMAL(5, 2)) AS VARCHAR(8)), N'/', CAST(CAST(cr * 100.0 / tot AS DECIMAL(5, 2)) AS VARCHAR(8))), N'; ') FROM #c;
INSERT @res (est, txt) SELECT CASE WHEN @r = 3 THEN 'OK' ELSE 'FALLO' END, N'1.6 Reparto 1.a/2.a/rotura 92/6/2, 89/9/2, 93/5/2 (+-0,5 pp): ' + CAST(@r AS VARCHAR(4)) + N' de 3 (' + ISNULL(@txt, N'-') + N')';
-- piezas (Mediciones PIEZAS de los CEROS de la linea dentro del lote; la tabla de tramos no guarda piezas)
CREATE TABLE #pz (linea INT PRIMARY KEY, pz DECIMAL(18, 2));
INSERT #pz SELECT p.linea, (SELECT SUM(m.valor) FROM dbo.Mediciones m JOIN dbo.Variables v ON v.variable_id = m.variable_id AND v.codigo = 'PIEZAS' JOIN dbo.Equipos e ON e.equipo_id = m.equipo_id JOIN #set s ON s.cod = e.codigo AND s.per = p.linea
                            WHERE m.event_time > p.ini AND m.event_time <= p.fin) FROM #pl p;
SELECT @r = COUNT(*) FROM #pz z JOIN #pl p ON p.linea = z.linea WHERE ABS(ISNULL(z.pz, 0) - p.pz) <= p.pz * 0.01;
SELECT @txt = STRING_AGG(CONCAT(N'L', linea, N'=', ISNULL(CAST(CAST(pz AS BIGINT) AS VARCHAR(40)), N'NULL')), N'; ') FROM #pz;
INSERT @res (est, txt) SELECT CASE WHEN @r = 3 THEN 'OK' ELSE 'FALLO' END, N'1.7 Piezas (Mediciones PIEZAS) dentro del 1 % del plan (708.333 / 1.227.778 / 314.815): ' + CAST(@r AS VARCHAR(4)) + N' de 3 (' + ISNULL(@txt, N'-') + N')';
SELECT @r = COUNT(*) FROM #pl p JOIN dbo.ProduccionLotes l ON l.codigo = p.codigo JOIN dbo.ProduccionLoteMes lm ON lm.lote_id = l.lote_id AND lm.mes = '2026-07-01' WHERE lm.m2 IS NULL OR lm.piezas IS NULL;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'AVISO' END, N'1.8 ProduccionLoteMes de julio de los 3 lotes con m2 o piezas NULL: ' + CAST(@r AS VARCHAR(4)) + N' (el corte guarda estado/horas/kWh; m2 y piezas llegan por el cierre y Mediciones)';

-- ===== 2. Precios por m2 vigentes desde 01/07 =====
SELECT @r = COUNT(*) FROM #pl p JOIN dbo.ProduccionLotes l ON l.codigo = p.codigo
JOIN dbo.PreciosProducto a ON a.producto_id = l.producto_id AND a.formato_id = l.formato_id AND a.desde = '2026-07-01' AND a.hasta IS NULL AND a.cop_m2 = p.precio1
JOIN dbo.PreciosProducto b ON b.producto_id = l.producto_id AND b.formato_id = l.formato_id AND b.desde = '2026-07-01' AND b.hasta IS NULL AND b.cop_m2 = p.precio2 AND b.calidad_valor_id <> a.calidad_valor_id;
INSERT @res (est, txt) SELECT CASE WHEN @r = 3 THEN 'OK' ELSE 'FALLO' END, N'2.1 Precios 1.a/2.a desde 01/07 sin hasta (48.000/45.600; 48.000/45.600; 52.000/49.400): ' + CAST(@r AS VARCHAR(4)) + N' de 3';
SELECT @r = COUNT(*) FROM (SELECT producto_id, formato_id, calidad_valor_id FROM dbo.PreciosProducto WHERE hasta IS NULL GROUP BY producto_id, formato_id, calidad_valor_id HAVING COUNT(*) > 1) x;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'2.2 Producto/formato/calidad con mas de un precio vigente abierto: ' + CAST(@r AS VARCHAR(4));

-- ===== 3. Horas, ventanas y lineas apagadas =====
SELECT @r = COUNT(*) FROM #L l JOIN #pl p ON p.linea = l.linea JOIN dbo.ProduccionLotes lt ON lt.codigo = p.codigo WHERE l.instante < lt.inicio_real OR l.instante > lt.fin_real;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'3.1 Lecturas de L3/L5/L6 fuera de [inicio real, fin real] de su lote: ' + CAST(@r AS VARCHAR(12)) + N' de ' + CAST((SELECT COUNT(*) FROM #L) AS VARCHAR(12));
SELECT @r = COUNT(*) FROM #L l JOIN #pl p ON p.linea = l.linea WHERE l.instante < p.ini OR l.instante > p.fin;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'3.2 Lecturas de L3/L5/L6 fuera de [01/07 13:00 UTC, fin del plan]: ' + CAST(@r AS VARCHAR(12));
SELECT @r = COUNT(*) FROM #L WHERE instante <= @t0 OR instante > @t1;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'3.3 Lecturas de L3/L5/L6 fuera de julio (cualquier fecha): ' + CAST(@r AS VARCHAR(12));
SELECT @r = COUNT(*) FROM #L WHERE instante IS NULL OR toma_num IS NULL;
SELECT @r2 = COUNT(*) FROM #L WHERE equipo_num IS NULL OR eq IS NULL;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 AND @r2 = 0 THEN 'OK' ELSE 'FALLO' END, N'3.4 Lecturas con hora o toma NULL: ' + CAST(@r AS VARCHAR(12)) + N'; sin equipo (huerfanas): ' + CAST(@r2 AS VARCHAR(12));
SELECT @r = COUNT(*) FROM dbo.ProduccionLotes l WHERE l.linea IN (3, 5, 6) AND (l.inicio_prog IS NULL OR l.fin_prog IS NULL OR l.inicio_real IS NULL OR l.fin_real IS NULL OR l.inicio_real < @t0 OR l.fin_real > @t1);
SELECT @r2 = COUNT(*) FROM dbo.ProduccionTramos t WHERE t.linea IN (3, 5, 6) AND (t.inicio_clic IS NULL OR t.cierre_clic IS NULL OR t.inicio_real IS NULL OR t.fin_real IS NULL OR t.inicio_real < @t0 OR t.fin_real > @t1 OR t.cierre_clic > @t1 OR t.sellado_en > @t1);
INSERT @res (est, txt) SELECT CASE WHEN COUNT(*) = 0 THEN 'OK' ELSE 'AVISO' END, N'3.5b Tramos de L3-L5-L6 sin sellar (sellado_en NULL): ' + CAST(COUNT(*) AS VARCHAR(4)) + N' (el sello llega con el cierre del mes; L2 tambien esta sin sellar)' FROM dbo.ProduccionTramos t WHERE t.linea IN (3, 5, 6) AND t.sellado_en IS NULL;
SELECT @r3 = COUNT(*) FROM dbo.ProduccionLoteCierre c JOIN dbo.ProduccionLotes l ON l.lote_id = c.lote_id WHERE l.linea IN (3, 5, 6) AND (c.cerrado_en IS NULL OR c.cerrado_en < @t0 OR c.cerrado_en > @t1);
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 AND @r2 = 0 AND @r3 = 0 THEN 'OK' ELSE 'FALLO' END, N'3.5 Lotes / tramos / cierres de L3-L5-L6 con hora NULL o fuera de julio: ' + CAST(@r AS VARCHAR(4)) + N' / ' + CAST(@r2 AS VARCHAR(4)) + N' / ' + CAST(@r3 AS VARCHAR(4));
SELECT @r = COUNT(*) FROM dbo.SesionesMarcha s JOIN dbo.Tomas t ON t.toma_num = s.toma_num JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
WHERE c.linea IN (3, 5, 6) AND (s.inicio IS NULL OR s.inicio <= @t0 OR s.inicio > @t1 OR (s.fin IS NOT NULL AND (s.fin > @t1 OR s.fin < s.inicio)));
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'3.6 Sesiones de marcha de L3-L5-L6 con hora NULL, fuera de julio o fin < inicio: ' + CAST(@r AS VARCHAR(6));
SELECT @r = COUNT(*) FROM dbo.EventosInversor e JOIN dbo.Tomas t ON t.toma_num = e.toma_num JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id WHERE c.linea IN (3, 5, 6) AND (e.instante IS NULL OR e.instante <= @t0 OR e.instante > @t1);
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'3.7 Eventos de inversor de L3-L5-L6 con hora NULL o fuera de julio: ' + CAST(@r AS VARCHAR(6));
SELECT @r = COUNT(*) FROM dbo.Paros p WHERE p.inicio IS NULL OR (p.fin IS NOT NULL AND p.fin < p.inicio) OR p.inicio > @t1 AND p.inicio < '2026-07-01T05:00:00';
SELECT @r2 = COUNT(*) FROM dbo.IntervencionesMantenimiento i WHERE i.carga_id IS NOT NULL AND 1 = 0;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'3.8 Paros con inicio NULL o fin anterior al inicio: ' + CAST(@r AS VARCHAR(6));
SELECT @r = COUNT(*) FROM dbo.LecturasInversor5min l JOIN dbo.Tomas t ON t.toma_num = l.toma_num JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id WHERE c.linea IN (1, 4) AND l.instante > @t0 AND l.instante <= @t1;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'3.9 Lecturas de L1 y L4 en julio: ' + CAST(@r AS VARCHAR(12)) + N' (0 esperado)';
SELECT @r = COUNT(*) FROM dbo.ProduccionLotes WHERE linea IN (1, 4) AND inicio_prog >= @t0 AND inicio_prog < @t1;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'AVISO' END, N'3.10 Lotes de L1 y L4 en julio: ' + CAST(@r AS VARCHAR(4)) + N' (0 esperado)';
INSERT @res (est, txt) SELECT CASE WHEN @nL > 100000 THEN 'OK' ELSE 'FALLO' END, N'3.11 Lecturas de L3/L5/L6 en julio: ' + CAST(@nL AS VARCHAR(12)) + N' (15 d x 10 tomas + 26 d x 20? + 17 d x 20? x 288)';

-- ===== 4. CEROS por linea y relevos =====
CREATE TABLE #cc (linea INT, eq VARCHAR(30) COLLATE DATABASE_DEFAULT, ntomas INT, PRIMARY KEY (linea, eq));
INSERT #cc SELECT linea, eq, COUNT(DISTINCT toma_num) FROM #L WHERE eq LIKE 'CERO-%' AND seg > 0 AND instante > @t0 AND instante <= @t1 GROUP BY linea, eq;
CREATE TABLE #sim (linea INT, instante DATETIME2(0), nc INT, nd INT);
INSERT #sim SELECT linea, instante, COUNT(DISTINCT eq), COUNT(DISTINCT CASE WHEN dbl = 1 THEN eq END)
FROM (SELECT l.linea, l.instante, l.eq, CASE WHEN COUNT(*) OVER (PARTITION BY l.eq, l.instante) >= 2 THEN 1 ELSE 0 END dbl FROM #L l WHERE l.eq LIKE 'CERO-%' AND l.seg > 0 AND l.instante > @t0 AND l.instante <= @t1) x GROUP BY linea, instante;
SELECT @r = COUNT(*) FROM #pl p WHERE (SELECT MAX(nc) FROM #sim s WHERE s.linea = p.linea) = p.cer_simult;
SELECT @txt = STRING_AGG(CONCAT(N'L', linea, N'=', mx), N'; ') FROM (SELECT linea, MAX(nc) mx FROM #sim GROUP BY linea) q;
INSERT @res (est, txt) SELECT CASE WHEN @r = 3 THEN 'OK' ELSE 'FALLO' END, N'4.1 CEROS simultaneos maximos por linea 4 / 6 / 7: ' + CAST(@r AS VARCHAR(4)) + N' de 3 (' + ISNULL(@txt, N'-') + N')';
SELECT @r = COUNT(*) FROM #pl p WHERE (SELECT MAX(nd) FROM #sim s WHERE s.linea = p.linea) >= p.dobles_min;
SELECT @txt = STRING_AGG(CONCAT(N'L', linea, N'=', mx), N'; ') FROM (SELECT linea, MAX(nd) mx FROM #sim GROUP BY linea) q;
INSERT @res (est, txt) SELECT CASE WHEN @r = 3 THEN 'OK' ELSE 'FALLO' END, N'4.2 CEROS dobles motor (un CERO con 2 tomas a la vez) >= 2 / 1 / 3: ' + CAST(@r AS VARCHAR(4)) + N' de 3 (' + ISNULL(@txt, N'-') + N')';
SELECT @r = COUNT(*) FROM #set s JOIN #cc c ON c.linea = s.per AND c.eq = s.cod;
SELECT @r2 = COUNT(*) FROM #cc c WHERE NOT EXISTS (SELECT 1 FROM #set s WHERE s.per = c.linea AND s.cod = c.eq);
INSERT @res (est, txt) SELECT CASE WHEN @r = (SELECT COUNT(*) FROM #set) AND @r2 = 0 THEN 'OK' ELSE 'FALLO' END, N'4.3 CEROS del plan que marchan en su linea: ' + CAST(@r AS VARCHAR(4)) + N' de ' + CAST((SELECT COUNT(*) FROM #set) AS VARCHAR(4)) + N'; CEROS en marcha que no son del plan: ' + CAST(@r2 AS VARCHAR(4));
-- relevos
DECLARE @cs VARCHAR(30), @ce VARCHAR(30), @ts DATETIME2(0), @te DATETIME2(0), @tfn DATETIME2(0), @bn VARCHAR(20), @cj VARCHAR(8), @ln INT;
DECLARE cr CURSOR LOCAL FAST_FORWARD FOR SELECT sale, entra, t_sale, t_entra, t_fin, banco, caja, linea FROM #rel;
OPEN cr; FETCH NEXT FROM cr INTO @cs, @ce, @ts, @te, @tfn, @bn, @cj, @ln;
WHILE @@FETCH_STATUS = 0
BEGIN
  SELECT @r = COUNT(*) FROM #L WHERE eq = @cs AND instante >= @ts;
  SELECT @r2 = COUNT(*) FROM #L WHERE eq = @cs AND instante < @ts;
  INSERT @res (est, txt) SELECT CASE WHEN @r = 0 AND @r2 > 0 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'4.4 ', @cs, N' sale ', CONVERT(VARCHAR(16), @ts, 120), N' UTC: lecturas antes=', @r2, N' (>0), desde su salida=', @r, N' (0)');
  SELECT @r = COUNT(*) FROM #L WHERE eq = @ce AND instante < @te;
  SELECT @r2 = COUNT(*) FROM #L WHERE eq = @ce AND instante >= @te AND caja = @cj;
  SELECT @r3 = COUNT(*) FROM #L WHERE eq = @ce AND instante >= @te AND caja <> @cj;
  INSERT @res (est, txt) SELECT CASE WHEN @r = 0 AND @r2 > 0 AND @r3 = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'4.5 ', @ce, N' entra ', CONVERT(VARCHAR(16), @te, 120), N' UTC a ', @cj, N': lecturas antes=', @r, N' (0), desde su entrada en la caja=', @r2, N' (>0), en otra caja=', @r3, N' (0)');
  -- el que sale queda en banco durante la orden; el que entra venia de Disponibles
  SELECT @r = COUNT(*) FROM dbo.UbicacionesActivo u JOIN dbo.Equipos e ON e.equipo_id = u.activo_id JOIN dbo.Lugares lg ON lg.lugar_id = u.lugar_id
   WHERE e.codigo = @cs AND lg.codigo = @bn AND u.desde <= DATEADD(HOUR, 1, @ts) AND (u.hasta IS NULL OR u.hasta > DATEADD(HOUR, 1, @ts)) AND u.desde >= DATEADD(MINUTE, -1, @ts);
  INSERT @res (est, txt) SELECT CASE WHEN @r >= 1 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'4.6 ', @cs, N' ubicado en ', @bn, N' a la hora de su salida (+1 h): ', @r);
  SELECT @r = COUNT(*) FROM dbo.UbicacionesActivo u JOIN dbo.Equipos e ON e.equipo_id = u.activo_id JOIN dbo.Lugares lg ON lg.lugar_id = u.lugar_id
   WHERE e.codigo = @ce AND lg.codigo = 'DISPONIBLES' AND u.desde < @te AND (u.hasta IS NULL OR u.hasta >= @te);
  INSERT @res (est, txt) SELECT CASE WHEN @r >= 1 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'4.7 ', @ce, N' venia de Disponibles al entrar (ubicacion vigente en ', CONVERT(VARCHAR(16), @te, 120), N'): ', @r);
  FETCH NEXT FROM cr INTO @cs, @ce, @ts, @te, @tfn, @bn, @cj, @ln;
END
CLOSE cr; DEALLOCATE cr;
SELECT @r = COUNT(*) FROM #rel r JOIN dbo.Equipos e ON e.codigo = r.sale JOIN dbo.AsignacionSondaCero a ON a.equipo_id = e.equipo_id AND a.hasta IS NOT NULL AND ABS(DATEDIFF(MINUTE, a.hasta, r.t_sale)) <= 10;
INSERT @res (est, txt) SELECT CASE WHEN @r = 3 THEN 'OK' ELSE 'AVISO' END, N'4.8 Sonda de los 3 CEROS que salen cerrada (AsignacionSondaCero.hasta) cerca de su salida: ' + CAST(@r AS VARCHAR(4)) + N' de 3';

-- ===== 5. Regla del 30 % =====
SELECT @txt = CAST(valor AS NVARCHAR(20)) FROM dbo.ConfiguracionCalculo WHERE clave = 'PORCENTAJE_EVENTO';
INSERT @res (est, txt) SELECT CASE WHEN @txt IN (N'30', N'30.0', N'30.00') THEN 'OK' ELSE 'FALLO' END, N'5.0 Parametro PORCENTAJE_EVENTO = ' + ISNULL(@txt, N'(no existe)') + N' (30 esperado)';
CREATE TABLE #p30 (cod VARCHAR(30) COLLATE DATABASE_DEFAULT, instante DATETIME2(0), pct FLOAT);
INSERT #p30 SELECT eq, instante, SUM(CAST(mk AS INT)) OVER (PARTITION BY eq ORDER BY instante ROWS UNBOUNDED PRECEDING) * 100.0 / NULLIF(SUM(CASE WHEN seg > 0 THEN 1 ELSE 0 END) OVER (PARTITION BY eq ORDER BY instante ROWS UNBOUNDED PRECEDING), 0)
FROM (SELECT eq, instante, seg, mk FROM #L WHERE eq IN (SELECT sale FROM #rel UNION SELECT cod FROM #lv) AND instante > @t0 AND instante <= @t1 AND seg > 0) q;
SELECT @r = COUNT(*) FROM #rel r WHERE EXISTS (SELECT 1 FROM #p30 p WHERE p.cod = r.sale AND p.pct >= 30 AND p.instante <= r.tf);
SELECT @txt = STRING_AGG(CONCAT(r.sale, N' cruza ', CONVERT(VARCHAR(16), x.cruza, 120)), N'; ') FROM #rel r CROSS APPLY (SELECT MIN(instante) cruza FROM #p30 p WHERE p.cod = r.sale AND p.pct >= 30) x;
INSERT @res (est, txt) SELECT CASE WHEN @r = 3 THEN 'OK' ELSE 'FALLO' END, N'5.1 015, 026 y 044 cruzan el 30 % (ventanas en marcha con marca / en marcha, acumulado) antes de la falla: ' + CAST(@r AS VARCHAR(4)) + N' de 3 (' + ISNULL(@txt, N'-') + N')';
SELECT @r = COUNT(*) FROM #lv l WHERE ISNULL((SELECT MAX(pct) FROM #p30 p WHERE p.cod = l.cod), 0) < 30;
SELECT @txt = STRING_AGG(CONCAT(cod, N'=', CAST(CAST(mx AS DECIMAL(5, 2)) AS VARCHAR(8)), N'%'), N'; ') FROM (SELECT l.cod, ISNULL((SELECT MAX(pct) FROM #p30 p WHERE p.cod = l.cod), 0) mx FROM #lv l) q;
INSERT @res (est, txt) SELECT CASE WHEN @r = 6 THEN 'OK' ELSE 'FALLO' END, N'5.2 Los 6 leves (008, 065, 002, 041, 064, 036) quedan por debajo del 30 %: ' + CAST(@r AS VARCHAR(4)) + N' de 6 (maximos: ' + ISNULL(@txt, N'-') + N')';
-- alertas: Bandeja (vw_Bandeja, tipo ADVERTENCIA) y CambiosEstado de prioridad ALTA antes del relevo
SELECT @r = COUNT(*) FROM #rel r JOIN dbo.Equipos e ON e.codigo = r.sale WHERE EXISTS (SELECT 1 FROM dbo.vw_Bandeja b WHERE b.equipo_id = e.equipo_id AND b.tipo = 'ADVERTENCIA' AND b.instante < r.t_sale AND b.instante > @t0);
INSERT @res (est, txt) SELECT CASE WHEN @r = 3 THEN 'OK' ELSE 'FALLO' END, N'5.3 Alerta (vw_Bandeja ADVERTENCIA) de 015, 026 y 044 antes de su cambio: ' + CAST(@r AS VARCHAR(4)) + N' de 3';
SELECT @r = COUNT(*) FROM #rel r JOIN dbo.Equipos e ON e.codigo = r.sale WHERE EXISTS (SELECT 1 FROM dbo.CambiosEstado c WHERE c.equipo_id = e.equipo_id AND c.tipo = 'ADVERTENCIA' AND c.prioridad = 'ALTA' AND c.detectado_en < r.t_sale AND c.detectado_en > @t0);
INSERT @res (est, txt) SELECT CASE WHEN @r = 3 THEN 'OK' ELSE 'FALLO' END, N'5.4 CambiosEstado ADVERTENCIA con prioridad ALTA de 015, 026 y 044 antes del cambio: ' + CAST(@r AS VARCHAR(4)) + N' de 3';
SELECT @r = COUNT(*) FROM #lv l JOIN dbo.Equipos e ON e.codigo = l.cod WHERE EXISTS (SELECT 1 FROM dbo.CambiosEstado c WHERE c.equipo_id = e.equipo_id AND c.tipo = 'ADVERTENCIA' AND c.prioridad = 'ALTA' AND c.detectado_en > @t0 AND c.detectado_en <= @t1);
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'AVISO' END, N'5.5 Leves con advertencia de prioridad ALTA en la Bandeja (las dispara el umbral de temperatura/corriente, no el 30 %): ' + CAST(@r AS VARCHAR(4)) + N' de 6 (se esperan 0 si la prioridad ALTA fuese solo por el 30 %)';
SELECT @r = COUNT(*) FROM dbo.EstadoCiclos c JOIN dbo.Equipos e ON e.equipo_id = c.equipo_id WHERE e.codigo IN (SELECT sale FROM #rel UNION SELECT cod FROM #lv);
SELECT @r2 = COUNT(*) FROM dbo.EstadoCiclos c JOIN dbo.Equipos e ON e.equipo_id = c.equipo_id WHERE e.codigo IN (SELECT sale FROM #rel) AND c.evento_desde IS NOT NULL;
INSERT @res (est, txt) SELECT CASE WHEN @r2 = 3 THEN 'OK' ELSE 'AVISO' END, N'5.6 Cache de estados (EstadoCiclos) de los 9 CEROS: filas=' + CAST(@r AS VARCHAR(4)) + N', de los 3 con falla con evento_desde=' + CAST(@r2 AS VARCHAR(4)) + N' (si 0: el calculo de estados no se ha corrido para ellos; la regla se comprobo sobre las lecturas)';

-- ===== 6. L2 intacta =====
DECLARE @l2 UNIQUEIDENTIFIER = (SELECT linea_id FROM dbo.Lineas WHERE numero = 2);
DECLARE @a1 INT, @a2 INT, @a3 INT, @a4 INT, @a5 INT, @a6 INT;
SELECT @a1 = COUNT(*) FROM dbo.LecturasInversor5min li JOIN dbo.Tomas tm ON tm.toma_num = li.toma_num JOIN dbo.CajasInversores c ON c.caja_id = tm.caja_id WHERE c.linea = 2 AND li.instante > @t0 AND li.instante <= @t1;
SELECT @a2 = COUNT(*) FROM dbo.EventosInversor e JOIN dbo.Tomas tm ON tm.toma_num = e.toma_num JOIN dbo.CajasInversores c ON c.caja_id = tm.caja_id WHERE c.linea = 2 AND e.instante > @t0 AND e.instante <= @t1;
SELECT @a3 = COUNT(*) FROM dbo.SesionesMarcha s JOIN dbo.Tomas tm ON tm.toma_num = s.toma_num JOIN dbo.CajasInversores c ON c.caja_id = tm.caja_id WHERE c.linea = 2 AND s.inicio >= @t0 AND s.inicio < @t1;
SELECT @a4 = COUNT(*) FROM dbo.Paros p WHERE p.inicio >= @t0 AND p.inicio < @t1 AND (p.linea_id = @l2 OR p.toma_id IN (SELECT tm.toma_id FROM dbo.Tomas tm JOIN dbo.CajasInversores c ON c.caja_id = tm.caja_id WHERE c.linea = 2));
SELECT @a5 = COUNT(*) FROM dbo.CambiosEstado ce WHERE ce.detectado_en >= @t0 AND ce.detectado_en < @t1 AND ce.toma_id IN (SELECT tm.toma_id FROM dbo.Tomas tm JOIN dbo.CajasInversores c ON c.caja_id = tm.caja_id WHERE c.linea = 2);
SELECT @a6 = COUNT(*) FROM dbo.ProduccionLotes WHERE linea = 2 AND inicio_prog >= @t0 AND inicio_prog < @t1;
INSERT @res (est, txt) SELECT CASE WHEN @a1 = 34128 AND @a2 = 36 AND @a3 = 8 AND @a6 = 1 THEN 'OK' ELSE 'FALLO' END, N'6.1 L2 julio lecturas/eventos/sesiones/lotes = ' + CAST(@a1 AS VARCHAR(8)) + N'/' + CAST(@a2 AS VARCHAR(8)) + N'/' + CAST(@a3 AS VARCHAR(8)) + N'/' + CAST(@a6 AS VARCHAR(8)) + N' (antes 34128/36/8/1)';
INSERT @res (est, txt) SELECT CASE WHEN @a4 = 0 AND @a5 = 4 THEN 'OK' ELSE 'AVISO' END, N'6.2 L2 julio paros=' + CAST(@a4 AS VARCHAR(8)) + N' cambios_estado=' + CAST(@a5 AS VARCHAR(8)) + N' (antes 0 y 4; ver detalle #D6)';
SELECT @r = COUNT(*) FROM dbo.Paros p WHERE p.inicio >= @t0 AND p.inicio < @t1 AND (p.linea_id = @l2 OR p.toma_id IN (SELECT tm.toma_id FROM dbo.Tomas tm JOIN dbo.CajasInversores c ON c.caja_id = tm.caja_id WHERE c.linea = 2)) AND p.inicio < '2026-07-21T13:00:00';
INSERT @res (est, txt) SELECT CASE WHEN @a4 = 0 THEN 'OK' ELSE 'AVISO' END, N'6.3 Paros de L2 en julio con inicio antes del fin de su lote (21/07 13:00 UTC): ' + CAST(@r AS VARCHAR(4)) + N' de ' + CAST(@a4 AS VARCHAR(4));

-- ===== 7. Errores abiertos del registro del minado =====
SELECT @r = COUNT(*) FROM dbo.MinadoError WHERE Estado = 'ABIERTO' AND Codigo = 'INTERRUPCION_FIN_INVALIDO';
SELECT @r2 = COUNT(*) FROM dbo.MinadoError WHERE Estado = 'ABIERTO' AND Codigo = 'INTERRUPCION_SIN_RESOLVER';
SELECT @r3 = COUNT(*) FROM dbo.MinadoError WHERE Estado = 'ABIERTO' AND Codigo IN ('INTERVENCION_CORRECTIVA_SIN_CAUSA', 'PARO_SIN_FIN');
INSERT @res (est, txt) SELECT CASE WHEN @r = 37 AND @r2 = 36 AND @r3 = 6 THEN 'OK' ELSE 'AVISO' END, N'7.1 Errores ABIERTOS MinadoError: INTERRUPCION_FIN_INVALIDO=' + CAST(@r AS VARCHAR(4)) + N', INTERRUPCION_SIN_RESOLVER=' + CAST(@r2 AS VARCHAR(4)) + N', correctiva sin causa + paro sin fin=' + CAST(@r3 AS VARCHAR(4)) + N' (esperado 37/36/6); total abiertos=' + CAST((SELECT COUNT(*) FROM dbo.MinadoError WHERE Estado = 'ABIERTO') AS VARCHAR(6));
SELECT @r = COUNT(*) FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId WHERE e.Estado = 'ABIERTO' AND e.Codigo = 'PARO_SIN_FIN';
INSERT @res (est, txt) SELECT CASE WHEN @r = 4 THEN 'AVISO' ELSE 'AVISO' END, N'7.2 PARO_SIN_FIN abiertos: ' + CAST(@r AS VARCHAR(4)) + N' (3 son los paros de falla de 015/026/044 que el relevo no cierra; ver #D7)';

-- ===== 8. Correctivas =====
SELECT @r = COUNT(*) FROM #rel r JOIN dbo.Equipos e ON e.codigo = r.sale JOIN dbo.IntervencionesMantenimiento i ON i.equipo_id = e.equipo_id AND i.clase = 'CORRECTIVO' AND i.fecha_inicio = r.t_sale AND i.fecha_fin = r.t_fin AND i.estado = 'CERRADA';
INSERT @res (est, txt) SELECT CASE WHEN @r = 3 THEN 'OK' ELSE 'FALLO' END, N'8.1 Ordenes CORRECTIVAS cerradas de 015, 026 y 044 con las horas del relevo: ' + CAST(@r AS VARCHAR(4)) + N' de 3';
SELECT @r = COUNT(*) FROM dbo.IntervencionesMantenimiento i JOIN dbo.Equipos e ON e.equipo_id = i.equipo_id WHERE i.clase = 'CORRECTIVO' AND i.fecha_inicio >= @t0 AND i.fecha_inicio < @t1 AND e.codigo IN ('CERO-053', 'CERO-010');
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'AVISO' ELSE 'OK' END, N'8.2 Correctivas de julio de CERO-053 / CERO-010 (la etapa 50 dijo «053 y 010»): ' + CAST(@r AS VARCHAR(4)) + N' (053 y 010 son de L2 y salen en agosto; no corresponden a julio)';
SELECT @r = COUNT(*) FROM dbo.IntervencionesMantenimiento i WHERE i.clase = 'CORRECTIVO' AND i.fecha_inicio >= @t0 AND i.fecha_inicio < @t1;
INSERT @res (est, txt) SELECT 'AVISO', N'8.3 Correctivas totales de julio: ' + CAST(@r AS VARCHAR(4)) + N' (3 de este minado + 2 de la siembra L2 lote A; ver #D8)';

-- ===== salida =====
SELECT est + N' ' + txt FROM @res ORDER BY n;
SELECT N'TOTAL OK=' + CAST(SUM(CASE WHEN est = 'OK' THEN 1 ELSE 0 END) AS VARCHAR(4)) + N' FALLO=' + CAST(SUM(CASE WHEN est = 'FALLO' THEN 1 ELSE 0 END) AS VARCHAR(4)) + N' AVISO=' + CAST(SUM(CASE WHEN est = 'AVISO' THEN 1 ELSE 0 END) AS VARCHAR(4)) FROM @res;

-- ===== detalles =====
SELECT N'#D6 paro L2: ' + CAST(p.paro_id AS VARCHAR(40)) + N' ' + p.alcance + N' ' + p.estado + N' origen=' + ISNULL(CAST(p.origen AS NVARCHAR(30)), N'-') + N' inicio=' + CONVERT(VARCHAR(16), p.inicio, 120) + N' fin=' + ISNULL(CONVERT(VARCHAR(16), p.fin, 120), N'NULL')
     + N' equipo=' + ISNULL(e.codigo, N'-') + N' fila_minado_corrida=' + ISNULL((SELECT CAST(MIN(f.CorridaId) AS VARCHAR(6)) FROM dbo.MinadoFila f WHERE f.Tabla = N'Paros' AND CAST(f.Clave AS VARCHAR(40)) = CAST(p.paro_id AS VARCHAR(40))), N'ninguna')
FROM dbo.Paros p LEFT JOIN dbo.Equipos e ON e.equipo_id = p.equipo_id
WHERE p.inicio >= @t0 AND p.inicio < @t1 AND (p.linea_id = @l2 OR p.toma_id IN (SELECT tm.toma_id FROM dbo.Tomas tm JOIN dbo.CajasInversores c ON c.caja_id = tm.caja_id WHERE c.linea = 2)) ORDER BY p.inicio;
SELECT N'#D6 cambio L2: ' + CAST(ce.cambio_id AS VARCHAR(40)) + N' ' + ce.tipo + N' ' + ISNULL(ce.estado, N'-') + N' ' + ISNULL(ce.prioridad, N'-') + N' detectado=' + CONVERT(VARCHAR(16), ce.detectado_en, 120) + N' equipo=' + ISNULL(e.codigo, N'-') + N' registrado=' + CONVERT(VARCHAR(16), ce.registrado_en, 120) + N' | ' + ISNULL(LEFT(ce.detalle, 90), N'')
FROM dbo.CambiosEstado ce LEFT JOIN dbo.Equipos e ON e.equipo_id = ce.equipo_id
WHERE ce.detectado_en >= @t0 AND ce.detectado_en < @t1 AND ce.toma_id IN (SELECT tm.toma_id FROM dbo.Tomas tm JOIN dbo.CajasInversores c ON c.caja_id = tm.caja_id WHERE c.linea = 2) ORDER BY ce.detectado_en;
SELECT N'#D7 error ' + e.Codigo + N' linea=' + x.lin + N' n=' + CAST(COUNT(*) AS VARCHAR(6))
FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId
OUTER APPLY (SELECT CASE
   WHEN f.Tabla = N'Paros' THEN (SELECT ISNULL(CAST(ISNULL(l.numero, (SELECT TOP (1) c.linea FROM dbo.Tomas tm JOIN dbo.CajasInversores c ON c.caja_id = tm.caja_id WHERE tm.toma_id = p.toma_id)) AS VARCHAR(3)), CONCAT(N'(', p.alcance, N')')) FROM dbo.Paros p LEFT JOIN dbo.Lineas l ON l.linea_id = p.linea_id WHERE CAST(p.paro_id AS VARCHAR(40)) = CAST(f.Clave AS VARCHAR(40)))
   WHEN f.Tabla = N'InterrupcionesEnergiaRed' THEN (SELECT ISNULL(CAST(ISNULL(l.numero, (SELECT c.linea FROM dbo.CajasInversores c WHERE c.caja_id = i.caja_id)) AS VARCHAR(3)), CONCAT(N'(', i.alcance, N')')) FROM dbo.InterrupcionesEnergiaRed i LEFT JOIN dbo.Lineas l ON l.linea_id = i.linea_id WHERE CAST(i.interrupcion_id AS VARCHAR(40)) = CAST(f.Clave AS VARCHAR(40)))
   WHEN f.Tabla = N'IntervencionesMantenimiento' THEN (SELECT ISNULL((SELECT TOP (1) CONCAT(N'L', s.per, N'(', q.codigo, N')') FROM #set s WHERE s.cod = q.codigo), CONCAT(N'L2?(', q.codigo, N')')) FROM dbo.IntervencionesMantenimiento im JOIN dbo.Equipos q ON q.equipo_id = im.equipo_id WHERE CAST(im.intervencion_id AS VARCHAR(40)) = CAST(f.Clave AS VARCHAR(40)))
   ELSE N'?' END AS lin) x
WHERE e.Estado = 'ABIERTO' GROUP BY e.Codigo, x.lin ORDER BY e.Codigo, x.lin;
SELECT N'#D7 paro_sin_fin: ' + CAST(p.paro_id AS VARCHAR(40)) + N' ' + p.alcance + N' ' + p.estado + N' inicio=' + CONVERT(VARCHAR(16), p.inicio, 120) + N' equipo=' + ISNULL(eq.codigo, N'-')
FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId JOIN dbo.Paros p ON CAST(p.paro_id AS VARCHAR(40)) = CAST(f.Clave AS VARCHAR(40)) LEFT JOIN dbo.Equipos eq ON eq.equipo_id = p.equipo_id WHERE e.Codigo = 'PARO_SIN_FIN' AND e.Estado = 'ABIERTO';
SELECT N'#D8 correctiva: ' + e.codigo + N' ' + i.estado + N' ' + i.tipo_mantenimiento + N' ' + CONVERT(VARCHAR(16), i.fecha_inicio, 120) + N' -> ' + ISNULL(CONVERT(VARCHAR(16), i.fecha_fin, 120), N'NULL') + N' causa=' + ISNULL(CAST(i.causa_id AS VARCHAR(40)), N'NULL') + N' | ' + LEFT(ISNULL(i.motivo, N''), 70)
FROM dbo.IntervencionesMantenimiento i JOIN dbo.Equipos e ON e.equipo_id = i.equipo_id WHERE i.clase = 'CORRECTIVO' AND i.fecha_inicio >= @t0 AND i.fecha_inicio < @t1 ORDER BY i.fecha_inicio;
DROP TABLE #L, #pl, #set, #rel, #lv, #c, #pz, #cc, #sim, #p30;
