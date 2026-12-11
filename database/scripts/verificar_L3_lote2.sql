-- verificar_L3_lote2.sql  (minado del lote 2 de la linea 3 [L3-2607-02], VERTEX_PRUEBA)
-- Uso: sqlcmd -S localhost -E -C -b -f 65001 -I -W -d VERTEX_PRUEBA -i verificar_L3_lote2.sql   (todo ASCII)
-- SOLO LEE (SELECT). Una linea por chequeo: OK / FALLO / AVISO codigo: detalle, y al final el resumen.
-- Horas en UTC. Lote 2: 16/07 13:45 -> 11/08 13:45. Paro CAMBIO_REFERENCIA 16/07 13:00-13:45 (conectado).
-- Temperaturas en decimas de C (650 = 65,0 C), corriente en decimas de A (240 = 24,0 A).
-- Regla del 30 %: ventana en marcha con marca (temp motor > 65 C o corriente > 24 A) / ventanas en marcha, acumulado desde el 01/07.
SET NOCOUNT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @res TABLE (n INT IDENTITY(1, 1), est VARCHAR(5), txt NVARCHAR(2000));
DECLARE @r INT, @r2 INT, @r3 INT, @txt NVARCHAR(1800);
DECLARE @l0 DATETIME2(0) = '2026-07-16T13:00:00', @pf DATETIME2(0) = '2026-07-16T13:45:00';   -- paro (UTC)
DECLARE @li DATETIME2(0) = '2026-07-16T13:45:00', @lf DATETIME2(0) = '2026-08-11T13:45:00';   -- lote 2 (UTC)
DECLARE @l3 UNIQUEIDENTIFIER = (SELECT linea_id FROM dbo.Lineas WHERE numero = 3);
DECLARE @lote2 INT = (SELECT lote_id FROM dbo.ProduccionLotes WHERE codigo = 'L3-2607-02');
DECLARE @lote1 INT = (SELECT lote_id FROM dbo.ProduccionLotes WHERE codigo = 'L3-2607-01');

CREATE TABLE #L (toma_num SMALLINT, inv SMALLINT, linea INT, caja VARCHAR(8) COLLATE DATABASE_DEFAULT, instante DATETIME2(0), eq VARCHAR(30) COLLATE DATABASE_DEFAULT, seg INT, mk BIT, mkt BIT, mkc BIT, corr INT, temp INT, arr INT);
INSERT #L SELECT l.toma_num, l.inversor_num, c.linea, c.codigo, l.instante, e.codigo, l.seg_marcha,
       CASE WHEN l.seg_marcha > 0 AND (l.temp_motor_prom_dc > 650 OR l.corr_prom_ca > 240) THEN 1 ELSE 0 END,
       CASE WHEN l.seg_marcha > 0 AND l.temp_motor_prom_dc > 650 THEN 1 ELSE 0 END,
       CASE WHEN l.seg_marcha > 0 AND l.corr_prom_ca > 240 THEN 1 ELSE 0 END, l.corr_prom_ca, l.temp_motor_prom_dc, l.arranques
FROM dbo.LecturasInversor5min l JOIN dbo.Tomas t ON t.toma_num = l.toma_num JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
LEFT JOIN dbo.Equipos e ON e.equipo_num = l.equipo_num;
CREATE CLUSTERED INDEX ix_L ON #L (linea, eq, instante);
CREATE TABLE #c3 (cero VARCHAR(30) COLLATE DATABASE_DEFAULT PRIMARY KEY, marcha BIT);
INSERT #c3 VALUES ('CERO-059',1),('CERO-008',1),('CERO-065',1),('CERO-004',1),('CERO-023',1),('CERO-025',1),('CERO-070',0),('CERO-040',0),('CERO-046',0),('CERO-055',0);

-- ===== 1. Lecturas de L3 desde 16/07 13:00 =====
SELECT @r = COUNT(*), @txt = CONCAT(CONVERT(VARCHAR(16), MIN(instante), 120), N' a ', CONVERT(VARCHAR(16), MAX(instante), 120)) FROM #L WHERE linea = 3 AND instante > @l0;
SELECT @r2 = COUNT(*) FROM #L WHERE linea = 3 AND instante > @lf;
SELECT @r3 = COUNT(*) FROM #L WHERE linea = 3 AND instante > @l0 AND instante <= DATEADD(MINUTE, 5, @l0);
INSERT @res (est, txt) SELECT CASE WHEN @r > 0 AND @r2 = 0 AND @r3 > 0 THEN 'OK' ELSE 'FALLO' END, N'1.1 Lecturas de inversor/sonda de L3 desde 16/07 13:00: ' + CAST(@r AS VARCHAR(10)) + N' (' + ISNULL(@txt, N'-') + N'); despues del fin del lote (11/08 13:45): ' + CAST(@r2 AS VARCHAR(8)) + N'; primeras a las 13:05: ' + CAST(@r3 AS VARCHAR(8));
SELECT @r = COUNT(*) FROM #L WHERE linea = 3 AND instante > @l0 AND (eq IS NULL OR eq NOT IN (SELECT cero FROM #c3));
SELECT @r2 = COUNT(*) FROM #L WHERE instante IS NULL OR toma_num IS NULL;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 AND @r2 = 0 THEN 'OK' ELSE 'FALLO' END, N'1.2 Lecturas de L3 sin equipo o de CEROS fuera de los 10 esperados: ' + CAST(@r AS VARCHAR(8)) + N'; instante/toma NULL: ' + CAST(@r2 AS VARCHAR(8));
SELECT @r = COUNT(*) FROM #L WHERE linea = 3 AND instante > @l0 AND DATEPART(MINUTE, instante) % 5 <> 0;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'AVISO' END, N'1.3 Lecturas de L3 fuera de la rejilla de 5 minutos: ' + CAST(@r AS VARCHAR(8));

-- ===== 2. CEROS en marcha / apagados (solo sonda) =====
SELECT @r = COUNT(DISTINCT CONCAT(toma_num, '/', inv)), @r2 = COUNT(DISTINCT eq) FROM #L WHERE linea = 3 AND instante > @pf AND instante <= @lf AND seg > 0;
SELECT @txt = STRING_AGG(CAST(eq AS NVARCHAR(30)), N',') WITHIN GROUP (ORDER BY eq) FROM (SELECT DISTINCT eq FROM #L WHERE linea = 3 AND instante > @pf AND instante <= @lf AND seg > 0) q;
INSERT @res (est, txt) SELECT CASE WHEN @r = 7 AND @r2 = 6 AND @txt = N'CERO-004,CERO-008,CERO-023,CERO-025,CERO-059,CERO-065' THEN 'OK' ELSE 'FALLO' END, N'2.1 En marcha en el lote 2: 6 CEROS (059D, 008, 065, 004, 023, 025) con 7 inversores/motores: inversores=' + CAST(@r AS VARCHAR(4)) + N', CEROS=' + CAST(@r2 AS VARCHAR(4)) + N' (' + ISNULL(@txt, N'-') + N')';
SELECT @r = COUNT(DISTINCT CONCAT(toma_num, '/', inv)) FROM #L WHERE linea = 3 AND instante > @pf AND instante <= @lf AND seg > 0 AND eq = 'CERO-059';
INSERT @res (est, txt) SELECT CASE WHEN @r = 2 THEN 'OK' ELSE 'FALLO' END, N'2.2 CERO-059 doble en marcha (2 inversores): ' + CAST(@r AS VARCHAR(4));
SELECT @r = COUNT(*) FROM #L WHERE linea = 3 AND instante > @l0 AND eq IN ('CERO-070','CERO-040','CERO-046','CERO-055') AND (seg <> 0 OR ISNULL(arr, 0) <> 0);
SELECT @r2 = COUNT(*) FROM #L WHERE linea = 3 AND instante > @l0 AND eq IN ('CERO-070','CERO-040','CERO-046','CERO-055') AND corr IS NOT NULL;
SELECT @r3 = COUNT(*) FROM #L WHERE linea = 3 AND instante > @l0 AND eq IN ('CERO-070','CERO-040','CERO-046','CERO-055') AND temp IS NULL;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 AND @r2 = 0 AND @r3 = 0 THEN 'OK' ELSE 'FALLO' END, N'2.3 Apagados 070D, 040, 046, 055 solo sonda: lecturas con marcha/arranques=' + CAST(@r AS VARCHAR(8)) + N', con datos de inversor (corriente)=' + CAST(@r2 AS VARCHAR(8)) + N', sin temperatura de sonda=' + CAST(@r3 AS VARCHAR(8));
SELECT @r = COUNT(DISTINCT eq), @r2 = COUNT(DISTINCT CONCAT(toma_num, '/', inv)) FROM #L WHERE linea = 3 AND instante > @l0 AND eq IN ('CERO-070','CERO-040','CERO-046','CERO-055');
INSERT @res (est, txt) SELECT CASE WHEN @r = 4 AND @r2 = 5 THEN 'OK' ELSE 'FALLO' END, N'2.4 Los 4 apagados envian sonda en todo el rango (070D con 2 tomas = 5 tomas): CEROS=' + CAST(@r AS VARCHAR(4)) + N', tomas=' + CAST(@r2 AS VARCHAR(4));
SELECT @r = COUNT(*) FROM (SELECT eq, toma_num, inv, COUNT(*) k, MIN(instante) mn, MAX(instante) mx FROM #L WHERE linea = 3 AND instante > @l0 GROUP BY eq, toma_num, inv) q WHERE k <> 7497 OR mn <> '2026-07-16T13:05:00' OR mx <> @lf;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'2.5 Cada toma/inversor de L3 con 7.497 lecturas continuas 16/07 13:05 -> 11/08 13:45 (sin huecos): tomas que no cumplen=' + CAST(@r AS VARCHAR(4));
CREATE TABLE #as (caja VARCHAR(8) COLLATE DATABASE_DEFAULT, toma TINYINT, cero VARCHAR(30) COLLATE DATABASE_DEFAULT, desde DATETIME2(0), hasta DATETIME2(0));
INSERT #as SELECT c.codigo, t.numero, e.codigo, h.desde, h.hasta FROM dbo.TomaInversorHistorial h JOIN dbo.Tomas t ON t.toma_id = h.toma_id JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id JOIN dbo.Equipos e ON e.equipo_id = h.equipo_id WHERE c.linea = 3 AND e.codigo LIKE 'CERO-%';
SELECT @r = COUNT(DISTINCT cero) FROM #as WHERE hasta IS NULL AND cero IN (SELECT cero FROM #c3);
SELECT @r2 = COUNT(DISTINCT cero) FROM #as WHERE hasta IS NULL AND cero NOT IN (SELECT cero FROM #c3);
SELECT @r3 = COUNT(DISTINCT toma) FROM #as WHERE hasta IS NULL AND cero IN ('CERO-059', 'CERO-070');
INSERT @res (est, txt) SELECT CASE WHEN @r = 10 AND @r2 = 0 AND @r3 >= 2 THEN 'OK' ELSE 'AVISO' END, N'2.6 L3 con los 10 CEROS vigentes en TomaInversorHistorial: ' + CAST(@r AS VARCHAR(4)) + N' de 10, sobrantes=' + CAST(@r2 AS VARCHAR(4)) + N', tomas distintas de 059/070=' + CAST(@r3 AS VARCHAR(4));

-- ===== 3. Salud de las 10 cajas y piezas =====
CREATE TABLE #sa (nodo INT, k INT, mn DATETIME2(0), mx DATETIME2(0), huecos INT);
INSERT #sa SELECT nodo_num, COUNT(*), MIN(instante), MAX(instante), SUM(CASE WHEN d IS NOT NULL AND d <> 5 THEN 1 ELSE 0 END)
FROM (SELECT nodo_num, instante, DATEDIFF(MINUTE, LAG(instante) OVER (PARTITION BY nodo_num ORDER BY instante), instante) d FROM dbo.LecturasNodo5min WHERE nodo_num BETWEEN 59 AND 68 AND instante > @l0) q GROUP BY nodo_num;
SELECT @r = COUNT(*) FROM #sa; SELECT @r2 = COUNT(*) FROM #sa WHERE k = 7497 AND mn = '2026-07-16T13:05:00' AND mx = @lf AND huecos = 0;
SELECT @txt = STRING_AGG(CONCAT(nodo, N':', k, N'/', huecos), N'; ') FROM #sa WHERE NOT (k = 7497 AND mn = '2026-07-16T13:05:00' AND mx = @lf AND huecos = 0);
INSERT @res (est, txt) SELECT CASE WHEN @r = 10 AND @r2 = 10 THEN 'OK' ELSE 'FALLO' END, N'3.1 Las 10 cajas L3-C01..C10 (nodos 59-68) envian salud sin huecos 16/07 13:05 -> 11/08 13:45 (7.497 lecturas): nodos=' + CAST(@r AS VARCHAR(4)) + N', completos=' + CAST(@r2 AS VARCHAR(4)) + N' (' + ISNULL(@txt, N'-') + N')';
SELECT @r = COUNT(*) FROM dbo.Nodos n JOIN dbo.AsignacionNodoCaja a ON a.nodo_id = n.nodo_id AND a.hasta IS NULL JOIN dbo.CajasInversores c ON c.caja_id = a.caja_id WHERE c.linea = 3 AND n.nodo_num BETWEEN 59 AND 68 AND c.codigo = CONCAT('L3-C', RIGHT(CONCAT('0', n.nodo_num - 58), 2));
INSERT @res (est, txt) SELECT CASE WHEN @r = 10 THEN 'OK' ELSE 'FALLO' END, N'3.2 Nodos 59..68 asignados a L3-C01..C10: ' + CAST(@r AS VARCHAR(4)) + N' de 10';
SELECT @r = COUNT(*), @r2 = COUNT(DISTINCT p.caja_id), @r3 = COUNT(DISTINCT CASE WHEN c.codigo = 'L3-C10' AND c.es_sensor_piezas = 1 THEN p.caja_id END) FROM dbo.LecturasPiezasNodo p JOIN dbo.CajasInversores c ON c.caja_id = p.caja_id WHERE c.linea = 3 AND p.instante > @l0;
INSERT @res (est, txt) SELECT CASE WHEN @r = 7497 AND @r2 = 1 AND @r3 = 1 THEN 'OK' ELSE 'FALLO' END, N'3.3 Piezas desde 16/07 13:00 solo del nodo sensor L3-C10 (7.497 lecturas): filas=' + CAST(@r AS VARCHAR(8)) + N', cajas=' + CAST(@r2 AS VARCHAR(4)) + N', cajas que son C10/sensor=' + CAST(@r3 AS VARCHAR(4));
SELECT @r = SUM(CASE WHEN d IS NOT NULL AND d <> 5 THEN 1 ELSE 0 END) FROM (SELECT DATEDIFF(MINUTE, LAG(p.instante) OVER (ORDER BY p.instante), p.instante) d FROM dbo.LecturasPiezasNodo p JOIN dbo.CajasInversores c ON c.caja_id = p.caja_id WHERE c.linea = 3 AND p.instante > @l0) q;
SELECT @r2 = SUM(p.piezas) FROM dbo.LecturasPiezasNodo p JOIN dbo.CajasInversores c ON c.caja_id = p.caja_id WHERE c.linea = 3 AND p.instante > @li AND p.instante <= @lf;
SELECT @r3 = SUM(piezas) FROM dbo.ProduccionLoteMes WHERE lote_id = @lote2;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 AND ABS(ISNULL(@r2, 0) - 1227778) <= 1 AND ABS(ISNULL(@r3, 0) - 1227778) <= 1 THEN 'OK' ELSE 'FALLO' END, N'3.4 Piezas del sensor sin huecos y suma del lote = 1.227.778 (+-1): huecos=' + CAST(ISNULL(@r, -1) AS VARCHAR(8)) + N', suma lecturas (13:45, 11/08 13:45]=' + ISNULL(CAST(@r2 AS VARCHAR(12)), N'NULL') + N', suma LoteMes=' + ISNULL(CAST(@r3 AS VARCHAR(12)), N'NULL');
SELECT @r = COUNT(*) FROM dbo.LecturasPiezasNodo p JOIN dbo.CajasInversores c ON c.caja_id = p.caja_id WHERE c.linea = 3 AND p.instante > @l0 AND (p.instante IS NULL OR p.piezas IS NULL);
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'3.5 Piezas con NULL: ' + CAST(@r AS VARCHAR(8));

-- ===== 4. Paro de cambio de referencia =====
SELECT @r = COUNT(*) FROM dbo.Paros p JOIN dbo.CausasParo cp ON cp.causa_id = p.causa_id WHERE p.alcance = 'LINEA' AND p.linea_id = @l3 AND p.inicio = @l0 AND p.fin = @pf AND cp.codigo = 'CAMBIO_REFERENCIA' AND p.detiene_linea = 1;
SELECT @r2 = COUNT(*) FROM dbo.Paros p WHERE p.alcance = 'LINEA' AND p.linea_id = @l3 AND p.inicio >= '2026-07-01' AND p.inicio < '2026-08-15';
SELECT @txt = STRING_AGG(CONCAT(p.estado, N' det=', p.detiene_linea), N';') FROM dbo.Paros p WHERE p.alcance = 'LINEA' AND p.linea_id = @l3 AND p.inicio = @l0;
INSERT @res (est, txt) SELECT CASE WHEN @r = 1 AND @r2 = 1 THEN 'OK' ELSE 'FALLO' END, N'4.1 Paro de linea L3 16/07 13:00-13:45 UTC, causa CAMBIO_REFERENCIA, detiene linea: ' + CAST(@r AS VARCHAR(4)) + N' (paros de linea L3 jul-ago: ' + CAST(@r2 AS VARCHAR(4)) + N'; ' + ISNULL(@txt, N'-') + N')';
SELECT @r = COUNT(*), @r2 = COUNT(DISTINCT CONCAT(toma_num, '/', inv)) FROM #L WHERE linea = 3 AND instante > @l0 AND instante < @pf AND seg > 0;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'4.2 Lecturas en marcha de L3 dentro del paro (13:00-13:45 UTC, conectado y sin producir): ' + CAST(@r AS VARCHAR(8)) + N' de ' + CAST(@r2 AS VARCHAR(4)) + N' inversores';
SELECT @r = COUNT(*) FROM dbo.EventosInversor e JOIN dbo.Tomas t ON t.toma_num = e.toma_num JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id WHERE c.linea = 3 AND e.instante > @l0 AND e.instante < @pf;
SELECT @r2 = COUNT(*) FROM dbo.SesionesMarcha s JOIN dbo.Tomas t ON t.toma_num = s.toma_num JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id WHERE c.linea = 3 AND s.inicio > @l0 AND s.inicio < @pf;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 AND @r2 = 0 THEN 'OK' ELSE 'FALLO' END, N'4.3 Eventos de inversor y sesiones de marcha de L3 iniciados dentro del paro: ' + CAST(@r AS VARCHAR(8)) + N' / ' + CAST(@r2 AS VARCHAR(8));
SELECT @r = COUNT(*) FROM dbo.Paros p JOIN dbo.CausasParo cp ON cp.causa_id = p.causa_id WHERE p.linea_id = @l3 AND p.inicio >= @l0 AND cp.codigo = 'SIN_SENAL_WIFI' AND p.fin IS NULL;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'AVISO' END, N'4.4 Paros de equipo SIN_SENAL_WIFI abiertos (fin NULL) de L3 con inicio >= 16/07 13:00 (informativo): ' + CAST(@r AS VARCHAR(4));

-- ===== 5. Lote L3-2607-02 y lote 1 =====
SELECT @r = COUNT(*) FROM dbo.ProduccionLotes l JOIN dbo.ProduccionProductos pp ON pp.producto_id = l.producto_id AND pp.producto_id = 56 AND pp.nombre LIKE N'Solera%' JOIN dbo.ProduccionFormatos f ON f.formato_id = l.formato_id AND f.ancho_cm = 30 AND f.largo_cm = 60 WHERE l.codigo = 'L3-2607-02' AND l.linea = 3;
INSERT @res (est, txt) SELECT CASE WHEN @r = 1 THEN 'OK' ELSE 'FALLO' END, N'5.1 L3-2607-02 existe, linea 3, producto 56 Solera 30x60: ' + CAST(@r AS VARCHAR(4));
SELECT @r = COUNT(*) FROM dbo.ProduccionLotes l JOIN dbo.ProgramasMensuales pm ON pm.programa_id = l.programa_id AND pm.mes = '2026-07-01' WHERE l.lote_id = @lote2;
INSERT @res (est, txt) SELECT CASE WHEN @r = 1 THEN 'OK' ELSE 'FALLO' END, N'5.2 Lote 2 en el programa de julio: ' + CAST(@r AS VARCHAR(4));
SELECT @r = COUNT(*) FROM dbo.ProduccionLotes WHERE lote_id = @lote2 AND inicio_real = @li AND fin_real = @lf AND estado = 'TERMINADO';
SELECT @txt = CONCAT(CONVERT(VARCHAR(16), inicio_real, 120), N' -> ', CONVERT(VARCHAR(16), fin_real, 120), N' ', estado, N' m2prog=', CAST(m2_programados AS VARCHAR(20))) FROM dbo.ProduccionLotes WHERE lote_id = @lote2;
INSERT @res (est, txt) SELECT CASE WHEN @r = 1 THEN 'OK' ELSE 'FALLO' END, N'5.3 Inicio real 16/07 13:45 UTC, fin real 11/08 13:45 UTC, TERMINADO: ' + CAST(@r AS VARCHAR(4)) + N' (' + ISNULL(@txt, N'-') + N')';
SELECT @r = COUNT(*) FROM dbo.ProduccionLotes WHERE lote_id = @lote2 AND m2_programados = 221000;
SELECT @r2 = COUNT(*) FROM dbo.ProduccionTramos WHERE lote_id = @lote2 AND inicio_real = @li AND fin_real = @lf;
INSERT @res (est, txt) SELECT CASE WHEN @r = 1 AND @r2 >= 1 THEN 'OK' ELSE 'FALLO' END, N'5.4 m2 programados 221.000: ' + CAST(@r AS VARCHAR(4)) + N'; tramos del lote con inicio/fin reales del lote: ' + CAST(@r2 AS VARCHAR(4));
SELECT @r = SUM(m2), @r2 = SUM(piezas), @r3 = COUNT(*) FROM dbo.ProduccionLoteMes WHERE lote_id = @lote2;
SELECT @txt = STRING_AGG(CONCAT(CONVERT(VARCHAR(7), mes, 120), N' m2=', CAST(m2 AS VARCHAR(20)), N' pz=', CAST(piezas AS VARCHAR(20)), N' h=', CAST(horas AS VARCHAR(12)), N' kwh=', CAST(kwh AS VARCHAR(20))), N'; ') FROM dbo.ProduccionLoteMes WHERE lote_id = @lote2;
INSERT @res (est, txt) SELECT CASE WHEN ABS(@r - 221000) <= 1 AND ABS(@r2 - 1227778) <= 1 AND @r3 = 2 THEN 'OK' ELSE 'FALLO' END, N'5.5 ProduccionLoteMes jul+ago = 221.000 m2 y 1.227.778 piezas (+-1): m2=' + ISNULL(CAST(@r AS VARCHAR(20)), N'NULL') + N', piezas=' + ISNULL(CAST(@r2 AS VARCHAR(20)), N'NULL') + N', filas=' + CAST(@r3 AS VARCHAR(4)) + N' (' + ISNULL(@txt, N'-') + N')';
SELECT @r = COUNT(*) FROM dbo.ProduccionLoteMes WHERE lote_id = @lote2 AND ((mes = '2026-07-01' AND desde = @li AND hasta = '2026-08-01T05:00:00') OR (mes = '2026-08-01' AND desde = '2026-08-01T05:00:00' AND hasta = @lf));
INSERT @res (est, txt) SELECT CASE WHEN @r = 2 THEN 'OK' ELSE 'FALLO' END, N'5.6 Cortes por mes (jul 16/07 13:45 -> 01/08 05:00; ago 01/08 05:00 -> 11/08 13:45): ' + CAST(@r AS VARCHAR(4)) + N' de 2';
SELECT @r = SUM(horas), @r2 = DATEDIFF(HOUR, @li, @lf) FROM dbo.ProduccionLoteMes WHERE lote_id = @lote2;
INSERT @res (est, txt) SELECT CASE WHEN ABS(ISNULL(@r, 0) - @r2) <= 1 THEN 'OK' ELSE 'AVISO' END, N'5.7 Horas del lote 2 en LoteMes = horas del lapso (624 h): ' + ISNULL(CAST(@r AS VARCHAR(20)), N'NULL') + N' vs ' + CAST(@r2 AS VARCHAR(20));
SELECT @r = COUNT(*), @r2 = COUNT(DISTINCT mes), @r3 = COUNT(DISTINCT equipo_id) FROM dbo.ProduccionLoteEquipo WHERE lote_id = @lote2;
SELECT @txt = STRING_AGG(CONCAT(CONVERT(VARCHAR(7), mes, 120), N'=', k), N'; ') FROM (SELECT mes, COUNT(*) k FROM dbo.ProduccionLoteEquipo WHERE lote_id = @lote2 GROUP BY mes) q;
INSERT @res (est, txt) SELECT CASE WHEN @r = 20 AND @r2 = 2 AND @r3 = 10 THEN 'OK' ELSE 'FALLO' END, N'5.8 ProduccionLoteEquipo del lote 2: 10 equipos x jul/ago = 20 filas: filas=' + CAST(@r AS VARCHAR(4)) + N', meses=' + CAST(@r2 AS VARCHAR(4)) + N', equipos=' + CAST(@r3 AS VARCHAR(4)) + N' (' + ISNULL(@txt, N'-') + N')';
SELECT @r = COUNT(*), @r2 = SUM(CASE WHEN ABS(ISNULL(c.m2_censado_primera, 0) + ISNULL(c.m2_censado_segunda, 0) + ISNULL(c.m2_censado_tercera, 0) + ISNULL(c.m2_censado_rotura, 0) - 221000) <= 1 THEN 1 ELSE 0 END),
       @r3 = SUM(CASE WHEN ABS(c.m2_censado_primera * 100.0 / 221000 - 92) < 0.01 AND ABS(c.m2_censado_segunda * 100.0 / 221000 - 6) < 0.01 AND ABS(c.m2_censado_rotura * 100.0 / 221000 - 2) < 0.01 THEN 1 ELSE 0 END)
FROM dbo.ProduccionLoteCierre c WHERE c.lote_id = @lote2;
INSERT @res (est, txt) SELECT CASE WHEN @r >= 1 AND @r2 = @r AND @r3 = @r THEN 'OK' ELSE 'FALLO' END, N'5.9 Cierre del lote 2 con 221.000 m2 censados, 92/6/2 %: versiones=' + CAST(@r AS VARCHAR(4)) + N', con 221.000=' + ISNULL(CAST(@r2 AS VARCHAR(4)), N'0') + N', con 92/6/2=' + ISNULL(CAST(@r3 AS VARCHAR(4)), N'0');
SELECT @r = COUNT(*) FROM dbo.ProduccionLotes WHERE lote_id = @lote1 AND estado = 'TERMINADO' AND fin_real = @l0 AND m2_programados = 127500;
SELECT @r3 = COUNT(*) FROM (SELECT TOP (1) * FROM dbo.ProduccionLoteCierre WHERE lote_id = @lote1 ORDER BY version DESC) c WHERE ABS(ISNULL(c.m2_censado_primera, 0) + ISNULL(c.m2_censado_segunda, 0) + ISNULL(c.m2_censado_tercera, 0) + ISNULL(c.m2_censado_rotura, 0) - 127500) <= 1;
INSERT @res (est, txt) SELECT CASE WHEN @r = 1 AND @r3 = 1 THEN 'OK' ELSE 'FALLO' END, N'5.10 Lote L3-2607-01 intacto (TERMINADO, 127.500 m2, fin 16/07 13:00 UTC, cierre 127.500): ' + CAST(@r AS VARCHAR(4)) + N'/' + CAST(@r3 AS VARCHAR(4));
SELECT @r = COUNT(*) FROM dbo.ProduccionLotes WHERE linea = 3 AND lote_id <> @lote2 AND inicio_real < @lf AND ISNULL(fin_real, '9999-12-31') > @li;
SELECT @r2 = COUNT(*) FROM dbo.ProduccionLotes WHERE linea = 3;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 AND @r2 = 2 THEN 'OK' ELSE 'FALLO' END, N'5.11 L3 tiene solo 2 lotes y ninguno se solapa con el lote 2: lotes=' + CAST(@r2 AS VARCHAR(4)) + N', solapados=' + CAST(@r AS VARCHAR(4));
SELECT @r = COUNT(*) FROM dbo.ProduccionLotes l WHERE l.linea = 3 AND (l.inicio_prog IS NULL OR l.fin_prog IS NULL OR l.inicio_real IS NULL OR l.fin_real IS NULL);
SELECT @r2 = COUNT(*) FROM dbo.ProduccionTramos t WHERE t.linea = 3 AND (t.inicio_real IS NULL OR t.fin_real IS NULL OR t.inicio_clic IS NULL OR t.cierre_clic IS NULL);
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 AND @r2 = 0 THEN 'OK' ELSE 'FALLO' END, N'5.12 Lotes / tramos de L3 con horas NULL: ' + CAST(@r AS VARCHAR(4)) + N' / ' + CAST(@r2 AS VARCHAR(4));

-- ===== 6. Regla del 30 % y anomalias leves =====
CREATE TABLE #p30 (eq VARCHAR(30) COLLATE DATABASE_DEFAULT, instante DATETIME2(0), pct FLOAT);
INSERT #p30 SELECT eq, instante, SUM(CAST(mk AS INT)) OVER (PARTITION BY eq ORDER BY instante ROWS UNBOUNDED PRECEDING) * 100.0 / ROW_NUMBER() OVER (PARTITION BY eq ORDER BY instante)
FROM (SELECT eq, instante, MAX(CAST(mk AS INT)) mk FROM #L WHERE linea = 3 AND seg > 0 AND eq IS NOT NULL GROUP BY eq, instante) q;
SELECT @r = COUNT(DISTINCT eq) FROM #p30 WHERE pct >= 30;
SELECT @txt = STRING_AGG(CONCAT(eq, N'=', CAST(CAST(mx AS DECIMAL(5, 2)) AS VARCHAR(8)), N'%'), N'; ') FROM (SELECT eq, MAX(pct) mx FROM #p30 GROUP BY eq) q;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'6.1 Ningun CERO de L3 cruza el 30 % (acumulado desde el 01/07, maximo por CERO): cruzan=' + CAST(@r AS VARCHAR(4)) + N' (' + ISNULL(@txt, N'-') + N')';
SELECT @r = COUNT(*) FROM #L WHERE linea = 3 AND mkt = 1 AND eq = 'CERO-008' AND instante > @li;
SELECT @r2 = COUNT(*) FROM #L WHERE linea = 3 AND mkc = 1 AND eq = 'CERO-065' AND instante > @li;
SELECT @r3 = COUNT(*) FROM #L WHERE linea = 3 AND mk = 1 AND instante > @li AND eq NOT IN ('CERO-008', 'CERO-065');
SELECT @txt = STRING_AGG(CONCAT(eq, N'=', k), N'; ') FROM (SELECT eq, COUNT(*) k FROM #L WHERE linea = 3 AND mk = 1 AND instante > @li AND eq NOT IN ('CERO-008', 'CERO-065') GROUP BY eq) q;
INSERT @res (est, txt) SELECT CASE WHEN @r > 0 AND @r2 > 0 THEN 'OK' ELSE 'FALLO' END, N'6.2 Leves en el lote 2: 008 con marcas de temperatura=' + CAST(@r AS VARCHAR(8)) + N', 065 con marcas de corriente=' + CAST(@r2 AS VARCHAR(8)) + N' (marcas en otros CEROS: ' + CAST(@r3 AS VARCHAR(8)) + N' ' + ISNULL(@txt, N'-') + N')';
SELECT @txt = STRING_AGG(CONCAT(eq, N'=', CAST(CAST(mx AS DECIMAL(5, 2)) AS VARCHAR(8)), N'%'), N'; ') FROM (SELECT eq, MAX(pct) mx FROM #p30 WHERE eq IN ('CERO-008', 'CERO-065') GROUP BY eq) q;
SELECT @r = COUNT(DISTINCT eq) FROM #p30 WHERE eq IN ('CERO-008', 'CERO-065') AND pct >= 30;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'6.3 Leves 008 (temperatura) y 065 (corriente) por debajo del 30 %: ' + ISNULL(@txt, N'-');
SELECT @r = COUNT(*) FROM dbo.CambiosEstado ce JOIN dbo.Equipos e ON e.equipo_id = ce.equipo_id WHERE ce.tipo = 'ADVERTENCIA' AND e.codigo IN ('CERO-008', 'CERO-065') AND ce.detectado_en >= @l0;
SELECT @txt = STRING_AGG(CONCAT(e.codigo, N' ', CONVERT(VARCHAR(16), ce.detectado_en, 120), N' ', ce.estado), N'; ') FROM dbo.CambiosEstado ce JOIN dbo.Equipos e ON e.equipo_id = ce.equipo_id WHERE ce.tipo = 'ADVERTENCIA' AND e.codigo IN ('CERO-008', 'CERO-065') AND ce.detectado_en >= @l0;
INSERT @res (est, txt) SELECT CASE WHEN @r >= 1 THEN 'OK' ELSE 'AVISO' END, N'6.4 Advertencias en CambiosEstado de 008/065 desde 16/07 (informativo): ' + CAST(@r AS VARCHAR(4)) + N' (' + ISNULL(@txt, N'sin filas') + N')';

-- ===== 7. Contador MED-L3 =====
CREATE TABLE #m (d DATE, h DATE, kwh DECIMAL(12, 1));
INSERT #m SELECT periodo_desde, periodo_hasta, kwh FROM dbo.LecturasMedidorEnergia WHERE medidor_id = (SELECT medidor_id FROM dbo.MedidoresEnergia WHERE codigo = 'MED-L3');
SELECT @r = COUNT(*), @txt = CONCAT(CONVERT(VARCHAR(10), MIN(d), 120), N' -> ', CONVERT(VARCHAR(10), MAX(h), 120)) FROM #m;
SELECT @r2 = COUNT(*) FROM (SELECT d, h, LEAD(d) OVER (ORDER BY d) nd FROM #m) q WHERE nd IS NOT NULL AND nd <> h;
SELECT @r3 = COUNT(*) FROM #m a JOIN #m b ON a.d < b.d AND b.d < a.h;
INSERT @res (est, txt) SELECT CASE WHEN (SELECT MIN(d) FROM #m) = '2026-07-01' AND (SELECT MAX(h) FROM #m) >= '2026-08-12' AND @r2 = 0 AND @r3 = 0 THEN 'OK' ELSE 'FALLO' END, N'7.1 MED-L3 continuo 01/07 -> 12/08 sin huecos ni traslapes: filas=' + CAST(@r AS VARCHAR(4)) + N' (' + ISNULL(@txt, N'-') + N'), huecos=' + CAST(@r2 AS VARCHAR(4)) + N', traslapes=' + CAST(@r3 AS VARCHAR(4));
SELECT @r = COUNT(*) FROM #m WHERE kwh IS NULL OR kwh <= 0;
SELECT @txt = STRING_AGG(CONCAT(CONVERT(VARCHAR(5), d, 110), N'=', CAST(kwh AS VARCHAR(12))), N'; ') WITHIN GROUP (ORDER BY d) FROM #m;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'7.2 MED-L3 sin kWh nulos ni cero: ' + CAST(@r AS VARCHAR(4)) + N' (' + ISNULL(@txt, N'-') + N')';
SELECT @r = SUM(kwh) FROM #m WHERE d >= '2026-07-15';
SELECT @r2 = SUM(CAST(kwh AS DECIMAL(14, 3))) FROM dbo.ProduccionLoteMes WHERE lote_id = @lote2;
INSERT @res (est, txt) SELECT CASE WHEN @r2 > 0 AND @r > 0 AND @r2 < @r THEN 'OK' ELSE 'AVISO' END, N'7.3 kWh de CEROS del lote 2 (LoteMes) menores que el contador de la linea 15/07-12/08 (informativo): ' + ISNULL(CAST(@r2 AS VARCHAR(20)), N'NULL') + N' vs ' + ISNULL(CAST(@r AS VARCHAR(20)), N'NULL');

-- ===== 8. Avisos de CambiosEstado =====
SELECT @r = COUNT(*) FROM dbo.CambiosEstado ce JOIN dbo.Equipos e ON e.equipo_id = ce.equipo_id JOIN #c3 c ON c.cero = e.codigo WHERE ce.tipo IN ('SIN_DATOS', 'SONDA') AND ce.detectado_en >= @l0;
SELECT @txt = STRING_AGG(CONCAT(e.codigo, N' ', ce.tipo, N' ', CONVERT(VARCHAR(16), ce.detectado_en, 120), N' ', ce.estado), N'; ') FROM dbo.CambiosEstado ce JOIN dbo.Equipos e ON e.equipo_id = ce.equipo_id JOIN #c3 c ON c.cero = e.codigo WHERE ce.tipo IN ('SIN_DATOS', 'SONDA') AND ce.detectado_en >= @l0;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'8.1 SIN_DATOS / SONDA de los 10 CEROS de L3 detectados desde 16/07: ' + CAST(@r AS VARCHAR(4)) + N' (' + ISNULL(@txt, N'-') + N')';
SELECT @r = COUNT(*), @r2 = COUNT(DISTINCT e.codigo) FROM dbo.CambiosEstado ce JOIN dbo.Equipos e ON e.equipo_id = ce.equipo_id WHERE ce.tipo = 'SIN_DATOS' AND e.codigo IN ('CERO-033', 'CERO-056') AND ce.detectado_en >= '2026-07-27' AND ce.detectado_en < '2026-07-28' AND ce.estado = 'PENDIENTE';
INSERT @res (est, txt) SELECT CASE WHEN @r2 = 2 THEN 'OK' ELSE 'FALLO' END, N'8.2 SIN_DATOS de CERO-033 y CERO-056 (L2, detectados 27/07) PENDIENTES: filas=' + CAST(@r AS VARCHAR(4)) + N', CEROS=' + CAST(@r2 AS VARCHAR(4)) + N' de 2';
SELECT @r = COUNT(*) FROM dbo.CambiosEstado ce WHERE ce.cerrado_en IS NOT NULL AND ce.cerrado_en < ce.detectado_en;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'AVISO' END, N'8.3 CambiosEstado cerrados antes de detectarse (toda la base): ' + CAST(@r AS VARCHAR(4));
SELECT @r = COUNT(*) FROM dbo.CambiosEstado ce JOIN dbo.Equipos e ON e.equipo_id = ce.equipo_id JOIN #c3 c ON c.cero = e.codigo WHERE ce.detectado_en >= @l0 AND (ce.detectado_en > @lf OR ce.cerrado_en > @lf);
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'8.4 CambiosEstado de CEROS de L3 posteriores al fin del lote (11/08 13:45): ' + CAST(@r AS VARCHAR(4));

-- ===== 9. Otras lineas intactas =====
SELECT @r = COUNT(*) FROM dbo.ProduccionLotes WHERE (codigo = 'L2-2607-02' AND estado = 'TERMINADO' AND inicio_real = '2026-07-21T19:00:00' AND fin_real = '2026-08-05T19:00:00')
   OR (codigo = 'L5-2607-01' AND estado = 'TERMINADO' AND fin_real = '2026-07-27T13:00:00') OR (codigo = 'L6-2607-01' AND estado = 'TERMINADO' AND fin_real = '2026-07-18T13:00:00');
SELECT @r2 = COUNT(*) FROM dbo.ProduccionLoteMes lm JOIN dbo.ProduccionLotes l ON l.lote_id = lm.lote_id WHERE l.codigo = 'L2-2607-02';
SELECT @r3 = SUM(lm.m2) FROM dbo.ProduccionLoteMes lm JOIN dbo.ProduccionLotes l ON l.lote_id = lm.lote_id WHERE l.codigo = 'L2-2607-02';
INSERT @res (est, txt) SELECT CASE WHEN @r = 3 AND @r2 = 2 AND ABS(ISNULL(@r3, 0) - 127500) <= 1 THEN 'OK' ELSE 'FALLO' END, N'9.1 Lotes L2-2607-02, L5-2607-01 y L6-2607-01 intactos (TERMINADO, fechas; L2 lote 2 con 127.500 m2 en 2 cortes): ' + CAST(@r AS VARCHAR(4)) + N'/3, cortes=' + CAST(@r2 AS VARCHAR(4)) + N', m2=' + ISNULL(CAST(@r3 AS VARCHAR(20)), N'NULL');
SELECT @r = COUNT(*) FROM #L WHERE linea IN (1, 4);
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'AVISO' END, N'9.2 Lecturas de L1 y L4 (apagadas) en toda la base: ' + CAST(@r AS VARCHAR(8));
SELECT @r = COUNT(*) FROM dbo.ProduccionLoteMes lm JOIN dbo.ProduccionLotes l ON l.lote_id = lm.lote_id WHERE l.linea IN (5, 6) AND lm.mes >= '2026-08-01';
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'9.3 Cortes de agosto en lotes de L5/L6 (no deben existir): ' + CAST(@r AS VARCHAR(4));

-- ===== 10. Registro del minado =====
SELECT @r = COUNT(*) FROM dbo.MinadoError WHERE Estado = 'ABIERTO';
SELECT @txt = STRING_AGG(CONCAT(Codigo, N'=', k), N'; ') FROM (SELECT Codigo, COUNT(*) k FROM dbo.MinadoError WHERE Estado = 'ABIERTO' GROUP BY Codigo) q;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'AVISO' END, N'10.1 Errores ABIERTOS en MinadoError (toda la base, informativo): ' + CAST(@r AS VARCHAR(6)) + N' (' + ISNULL(@txt, N'-') + N')';

-- ===== salida =====
SELECT est + N' ' + txt FROM @res ORDER BY n;
SELECT N'TOTAL OK=' + CAST(SUM(CASE WHEN est = 'OK' THEN 1 ELSE 0 END) AS VARCHAR(4)) + N' FALLO=' + CAST(SUM(CASE WHEN est = 'FALLO' THEN 1 ELSE 0 END) AS VARCHAR(4)) + N' AVISO=' + CAST(SUM(CASE WHEN est = 'AVISO' THEN 1 ELSE 0 END) AS VARCHAR(4)) FROM @res;
DROP TABLE #L, #as, #c3, #p30, #sa, #m;
