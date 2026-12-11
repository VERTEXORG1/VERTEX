-- verificar_L2_lote2.sql  (minado del lote 2 de la linea 2 [L2-2607-02], VERTEX_PRUEBA)
-- Uso: sqlcmd -S localhost -E -d VERTEX_PRUEBA -W -Q "$(cat verificar_L2_lote2.sql)"   (todo ASCII)
-- SOLO LEE (SELECT). Una linea por chequeo: OK / FALLO / AVISO codigo: detalle, y al final el resumen.
-- Verificador independiente: se escribio contra el pedido del usuario, sin mirar los guiones del minero.
-- Horas: Colombia = UTC-5; la base esta en UTC. Lote 2: 21/07 14:00 Col = 19:00 UTC -> 05/08 14:00 Col = 19:00 UTC.
-- Paro de cambio de formato: 21/07 08:00-14:00 Col = 13:00-19:00 UTC. Residuos: fecha >= 2026-07-28 y < 2026-12-01
-- (diciembre = marcas reales de auditoria, no cuentan). Regla del 30 %: ventana en marcha con marca (temp motor > 65 C
-- o corriente > 24 A, umbrales del verificador de L3L5L6) / ventanas en marcha, acumulado por CERO desde el 01/07.
SET NOCOUNT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @res TABLE (n INT IDENTITY(1, 1), est VARCHAR(5), txt NVARCHAR(2000));
DECLARE @r INT, @r2 INT, @r3 INT, @txt NVARCHAR(1800);
DECLARE @res0 DATETIME2(0) = '2026-07-28', @resf DATETIME2(0) = '2026-12-01';
DECLARE @pi DATETIME2(0) = '2026-07-21T13:00:00', @pf DATETIME2(0) = '2026-07-21T19:00:00';   -- paro (UTC)
DECLARE @li DATETIME2(0) = '2026-07-21T19:00:00', @lf DATETIME2(0) = '2026-08-05T19:00:00';   -- lote 2 (UTC)
DECLARE @l2 UNIQUEIDENTIFIER = (SELECT linea_id FROM dbo.Lineas WHERE numero = 2);
DECLARE @lote2 INT = (SELECT lote_id FROM dbo.ProduccionLotes WHERE codigo = 'L2-2607-02');
DECLARE @lote1 INT = (SELECT lote_id FROM dbo.ProduccionLotes WHERE codigo = 'L2-2607-01');

-- ===== base: lecturas con linea, caja, CERO (por equipo_num) =====
CREATE TABLE #L (toma_num SMALLINT, inv SMALLINT, linea INT, caja VARCHAR(8) COLLATE DATABASE_DEFAULT, instante DATETIME2(0), eq VARCHAR(30) COLLATE DATABASE_DEFAULT, seg INT, mk BIT);
INSERT #L SELECT l.toma_num, l.inversor_num, c.linea, c.codigo, l.instante, e.codigo, l.seg_marcha,
       CASE WHEN l.seg_marcha > 0 AND (l.temp_motor_prom_dc > 650 OR l.corr_prom_ca > 240) THEN 1 ELSE 0 END
FROM dbo.LecturasInversor5min l JOIN dbo.Tomas t ON t.toma_num = l.toma_num JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
LEFT JOIN dbo.Equipos e ON e.equipo_num = l.equipo_num;
CREATE CLUSTERED INDEX ix_L ON #L (linea, eq, instante);

-- ===== 1. Residuos del agosto viejo (fecha >= 28/07 que no sea de L2 lote 2) =====
SELECT @r = COUNT(*) FROM #L WHERE instante >= @res0 AND instante < @resf AND linea <> 2;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'1.1 Lecturas de inversor >= 28/07 fuera de L2: ' + CAST(@r AS VARCHAR(12)) + N' (L1,L3,L4,L5,L6 = 0 esperado)';
SELECT @r = COUNT(*) FROM #L WHERE linea = 2 AND instante >= @res0 AND instante < @resf AND (instante < @li OR instante > @lf);
SELECT @r2 = COUNT(*) FROM #L WHERE linea = 2 AND instante >= @res0 AND instante < @resf;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 AND @r2 > 0 THEN 'OK' ELSE 'FALLO' END, N'1.2 Lecturas de L2 >= 28/07: ' + CAST(@r2 AS VARCHAR(12)) + N'; fuera del lote 2 [21/07 19:00, 05/08 19:00 UTC]: ' + CAST(@r AS VARCHAR(12));
SELECT @r = COUNT(*) FROM dbo.LecturasNodo5min ln WHERE ln.instante >= @res0 AND ln.instante < @resf
  AND NOT EXISTS (SELECT 1 FROM dbo.Nodos n JOIN dbo.AsignacionNodoCaja a ON a.nodo_id = n.nodo_id AND a.desde <= ln.instante AND (a.hasta IS NULL OR a.hasta > ln.instante) JOIN dbo.CajasInversores c ON c.caja_id = a.caja_id AND c.linea = 2 WHERE n.nodo_num = ln.nodo_num);
SELECT @r2 = COUNT(*) FROM dbo.LecturasNodo5min ln WHERE ln.instante >= @res0 AND ln.instante < @resf AND (ln.instante > @lf);
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 AND @r2 = 0 THEN 'OK' ELSE 'FALLO' END, N'1.3 Lecturas de nodo >= 28/07 de nodos que no son de L2: ' + CAST(@r AS VARCHAR(12)) + N'; despues del fin del lote 2: ' + CAST(@r2 AS VARCHAR(12));
SELECT @r = COUNT(*) FROM dbo.LecturasPiezasNodo p JOIN dbo.CajasInversores c ON c.caja_id = p.caja_id WHERE p.instante >= @res0 AND p.instante < @resf AND (c.linea <> 2 OR p.instante > @lf);
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'1.4 Lecturas de piezas >= 28/07 fuera de L2 o despues del fin del lote 2: ' + CAST(@r AS VARCHAR(12));
SELECT @r = COUNT(*) FROM dbo.EventosInversor e JOIN dbo.Tomas t ON t.toma_num = e.toma_num JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
 WHERE (e.instante >= @res0 AND e.instante < @resf AND (c.linea <> 2 OR e.instante > @lf)) OR (e.fin >= @res0 AND e.fin < @resf AND (c.linea <> 2 OR e.fin > @lf));
SELECT @r2 = COUNT(*) FROM dbo.SesionesMarcha s JOIN dbo.Tomas t ON t.toma_num = s.toma_num JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
 WHERE ((s.inicio >= @res0 AND s.inicio < @resf) OR (s.fin >= @res0 AND s.fin < @resf) OR (s.ultima_lectura >= @res0 AND s.ultima_lectura < @resf)) AND (c.linea <> 2 OR s.inicio > @lf OR s.fin > @lf OR s.ultima_lectura > @lf);
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 AND @r2 = 0 THEN 'OK' ELSE 'FALLO' END, N'1.5 Eventos / sesiones de marcha >= 28/07 fuera de L2 o despues del lote 2: ' + CAST(@r AS VARCHAR(8)) + N' / ' + CAST(@r2 AS VARCHAR(8));
SELECT @r = COUNT(*) FROM dbo.Paros p LEFT JOIN dbo.Equipos e ON e.equipo_id = p.equipo_id
 WHERE ((p.inicio >= @res0 AND p.inicio < @resf) OR (p.fin >= @res0 AND p.fin < @resf))
   AND NOT (p.inicio <= @lf AND ISNULL(p.fin, @lf) <= @lf AND (p.linea_id = @l2 OR e.codigo IN ('CERO-010','CERO-021','CERO-029','CERO-033','CERO-039','CERO-053','CERO-056','CERO-058','CERO-060','CERO-069')));
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'1.6 Paros >= 28/07 que no son de L2 lote 2: ' + CAST(@r AS VARCHAR(8));
SELECT @r = COUNT(*) FROM dbo.ProduccionLotes l WHERE l.lote_id NOT IN (@lote2) AND (
   (l.inicio_prog >= @res0 AND l.inicio_prog < @resf) OR (l.fin_prog >= @res0 AND l.fin_prog < @resf) OR (l.inicio_real >= @res0 AND l.inicio_real < @resf) OR (l.fin_real >= @res0 AND l.fin_real < @resf)
   OR (l.fin_tentativo >= @res0 AND l.fin_tentativo < @resf) OR (l.fin_abierto_en >= @res0 AND l.fin_abierto_en < @resf) OR (l.inicio_vigente >= @res0 AND l.inicio_vigente < @resf) OR (l.fin_vigente >= @res0 AND l.fin_vigente < @resf));
SELECT @txt = STRING_AGG(CONCAT(l.codigo, N' fin_tentativo=', CONVERT(VARCHAR(16), l.fin_tentativo, 120)), N'; ') FROM dbo.ProduccionLotes l WHERE l.lote_id <> @lote2 AND l.fin_tentativo >= @res0 AND l.fin_tentativo < @resf;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'1.7 Lotes distintos del L2-2607-02 con fechas >= 28/07: ' + CAST(@r AS VARCHAR(8)) + N' (' + ISNULL(@txt, N'-') + N')';
SELECT @r = COUNT(*) FROM dbo.ProduccionLoteMes WHERE lote_id <> @lote2 AND (mes >= @res0 OR desde >= @res0 OR hasta >= @res0) AND mes < @resf;
SELECT @r2 = COUNT(*) FROM dbo.ProduccionLoteFechas WHERE lote_id <> @lote2 AND ((antes >= @res0 AND antes < @resf) OR (despues >= @res0 AND despues < @resf) OR (cambiado_en >= @res0 AND cambiado_en < @resf));
SELECT @r3 = COUNT(*) FROM dbo.ProduccionLoteCierre WHERE lote_id <> @lote2 AND cerrado_en >= @res0 AND cerrado_en < @resf;
SELECT @r3 = @r3 + COUNT(*) FROM dbo.ProduccionTramos WHERE lote_id <> @lote2 AND ((inicio_real >= @res0 AND inicio_real < @resf) OR (fin_real >= @res0 AND fin_real < @resf) OR (cierre_clic >= @res0 AND cierre_clic < @resf) OR (inicio_clic >= @res0 AND inicio_clic < @resf));
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 AND @r2 = 0 AND @r3 = 0 THEN 'OK' ELSE 'FALLO' END, N'1.8 LoteMes / LoteFechas / (Cierre+Tramos) >= 28/07 de otros lotes: ' + CAST(@r AS VARCHAR(8)) + N' / ' + CAST(@r2 AS VARCHAR(8)) + N' / ' + CAST(@r3 AS VARCHAR(8));
SELECT @r = COUNT(*) FROM dbo.CambiosEstado ce LEFT JOIN dbo.Equipos e ON e.equipo_id = ce.equipo_id
 WHERE ((ce.detectado_en >= @res0 AND ce.detectado_en < @resf) OR (ce.cerrado_en >= @res0 AND ce.cerrado_en < @resf) OR (ce.ultima_lectura >= @res0 AND ce.ultima_lectura < @resf))
   AND (e.codigo IS NULL OR e.codigo NOT IN ('CERO-010','CERO-021','CERO-029','CERO-033','CERO-039','CERO-053','CERO-056','CERO-058','CERO-060','CERO-069') OR ce.detectado_en > @lf OR ce.cerrado_en > @lf);
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'1.9 CambiosEstado >= 28/07 de CEROS que no son de L2 o despues del fin del lote 2: ' + CAST(@r AS VARCHAR(8));
SELECT @r = COUNT(*), @txt = CONCAT(CONVERT(VARCHAR(16), MIN(ultimo_contacto), 120), N' a ', CONVERT(VARCHAR(16), MAX(ultimo_contacto), 120)) FROM dbo.Nodos WHERE ultimo_contacto >= @res0 AND ultimo_contacto < @resf;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'1.10 Nodos.ultimo_contacto >= 28/07 (todos los nodos; el lote termino el 05/08): ' + CAST(@r AS VARCHAR(8)) + N' filas (' + ISNULL(@txt, N'-') + N')';
SELECT @r = COUNT(*) FROM dbo.TomaPresencia WHERE actualizada_en >= @res0 AND actualizada_en < @resf AND actualizada_en > @lf;
SELECT @r2 = COUNT(*) FROM dbo.CajasInversores WHERE actualizada_en >= @res0 AND actualizada_en < @resf AND actualizada_en > @lf;
SELECT @txt = STRING_AGG(CONCAT(codigo, N'=', CONVERT(VARCHAR(16), actualizada_en, 120)), N'; ') FROM dbo.CajasInversores WHERE actualizada_en >= @res0 AND actualizada_en < @resf AND actualizada_en > @lf;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 AND @r2 = 0 THEN 'OK' ELSE 'FALLO' END, N'1.11 TomaPresencia / CajasInversores con actualizada_en posterior al 05/08 (origen CONSOLA, 18-22/08): ' + CAST(@r AS VARCHAR(8)) + N' / ' + CAST(@r2 AS VARCHAR(8)) + N' (' + ISNULL(@txt, N'-') + N')';
SELECT @r = COUNT(*) FROM dbo.LecturasMedidorEnergia m WHERE (m.periodo_desde >= @res0 OR m.periodo_hasta >= @res0) AND m.periodo_desde < @resf AND m.medidor_id <> 3;
SELECT @txt = STRING_AGG(CONCAT(N'med', m.medidor_id, N' ', CONVERT(VARCHAR(10), m.periodo_desde, 120), N'->', CONVERT(VARCHAR(10), m.periodo_hasta, 120), N' ', CAST(m.kwh AS VARCHAR(20)), N'kWh'), N'; ') FROM dbo.LecturasMedidorEnergia m WHERE (m.periodo_desde >= @res0 OR m.periodo_hasta >= @res0) AND m.periodo_desde < @resf AND m.medidor_id <> 3;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'AVISO' END, N'1.12 Lecturas de medidor con periodo que llega a >= 28/07 de medidores que no son MED-L2 (id 3): ' + CAST(@r AS VARCHAR(8)) + N' (periodo 22-29/07 de julio L3/L5/L6; ' + ISNULL(@txt, N'-') + N')';
SELECT @r = COUNT(*) FROM dbo.Auditoria WHERE fecha >= @res0 AND fecha < @resf;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'1.13 Auditoria entre 28/07 y 30/11: ' + CAST(@r AS VARCHAR(8));
-- barrido generico: cualquier otra tabla con una fecha entre 28/07 y 30/11 que no este cubierta arriba
CREATE TABLE #sc (tbl SYSNAME COLLATE DATABASE_DEFAULT, col SYSNAME COLLATE DATABASE_DEFAULT, n INT);
DECLARE @s NVARCHAR(MAX) = N'';
SELECT @s += N'INSERT #sc SELECT ''' + t.name + N''', ''' + c.name + N''', COUNT(*) FROM dbo.[' + t.name + N'] WHERE [' + c.name + N'] >= ''2026-07-28'' AND [' + c.name + N'] < ''2026-12-01'' HAVING COUNT(*) > 0;' + CHAR(10)
FROM sys.columns c JOIN sys.tables t ON t.object_id = c.object_id JOIN sys.types ty ON ty.user_type_id = c.user_type_id
WHERE ty.name IN ('datetime2', 'datetime', 'date', 'smalldatetime') AND t.name NOT LIKE 'Minado%' AND t.name NOT IN ('Auditoria', 'schema_migrations');
EXEC (@s);
SELECT @r = COALESCE(SUM(n), 0), @txt = STRING_AGG(CONCAT(tbl, N'.', col, N'=', n), N'; ') FROM #sc
 WHERE tbl NOT IN ('TomaPresencia','LecturasMedidorEnergia','CambiosEstado','Paros','LecturasPiezasNodo','LecturasInversor5min','LecturasNodo5min','ProduccionLoteFechas','CajasInversores','ProduccionLoteCierre','ProduccionLoteMes','Nodos','SesionesMarcha','ProduccionLotes','EventosInversor','ProduccionTramos');
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'1.14 Barrido de todas las tablas (fechas 28/07-30/11) fuera de las ya revisadas: ' + CAST(@r AS VARCHAR(12)) + N' filas (' + ISNULL(@txt, N'-') + N')';

-- ===== 2. CEROS de L2 y tomas =====
CREATE TABLE #as (caja VARCHAR(8) COLLATE DATABASE_DEFAULT, toma TINYINT, cero VARCHAR(30) COLLATE DATABASE_DEFAULT, desde DATETIME2(0), hasta DATETIME2(0));
INSERT #as SELECT c.codigo, t.numero, e.codigo, h.desde, h.hasta FROM dbo.TomaInversorHistorial h JOIN dbo.Tomas t ON t.toma_id = h.toma_id JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id JOIN dbo.Equipos e ON e.equipo_id = h.equipo_id WHERE c.linea = 2 AND e.codigo LIKE 'CERO-%';
CREATE TABLE #ex (cero VARCHAR(30) COLLATE DATABASE_DEFAULT PRIMARY KEY, tomas INT);
INSERT #ex VALUES ('CERO-010',1),('CERO-021',1),('CERO-033',1),('CERO-056',1),('CERO-060',1),('CERO-069',1),('CERO-029',2),('CERO-039',2),('CERO-053',2),('CERO-058',2);
SELECT @r = COUNT(DISTINCT cero) FROM #as WHERE hasta IS NULL;
SELECT @r2 = COUNT(*) FROM #ex x WHERE (SELECT COUNT(*) FROM #as a WHERE a.cero = x.cero AND a.hasta IS NULL) = x.tomas;
SELECT @r3 = COUNT(DISTINCT cero) FROM #as WHERE hasta IS NULL AND cero NOT IN (SELECT cero FROM #ex);
INSERT @res (est, txt) SELECT CASE WHEN @r = 10 AND @r2 = 10 AND @r3 = 0 THEN 'OK' ELSE 'FALLO' END, N'2.1 L2 con 10 CEROS vigentes, 6 sencillos (010,021,033,056,060,069) y 4 dobles (029,039,053,058): CEROS=' + CAST(@r AS VARCHAR(4)) + N', con las tomas esperadas=' + CAST(@r2 AS VARCHAR(4)) + N' de 10, sobrantes=' + CAST(@r3 AS VARCHAR(4));
SELECT @r = COUNT(*) FROM #as WHERE cero = 'CERO-039' AND hasta IS NULL AND desde <= '2026-07-21T13:00:00';
SELECT @r2 = COUNT(DISTINCT toma) FROM #as WHERE cero = 'CERO-039' AND hasta IS NULL;
INSERT @res (est, txt) SELECT CASE WHEN @r = 2 AND @r2 = 2 THEN 'OK' ELSE 'FALLO' END, N'2.2 CERO-039 doble con 2 tomas vigentes distintas: filas=' + CAST(@r AS VARCHAR(4)) + N', tomas=' + CAST(@r2 AS VARCHAR(4));
SELECT @r = COUNT(*) FROM #as WHERE cero = 'CERO-021' AND caja = 'L2-C10' AND toma = 1 AND desde = '2026-07-21T13:00:00' AND hasta IS NULL;
SELECT @r2 = COUNT(*) FROM #as WHERE cero = 'CERO-021';
INSERT @res (est, txt) SELECT CASE WHEN @r = 1 AND @r2 = 1 THEN 'OK' ELSE 'FALLO' END, N'2.3 CERO-021 en L2-C10 toma 1 desde 21/07 08:00 Col (13:00 UTC), vigente: ' + CAST(@r AS VARCHAR(4)) + N' (filas de 021 en L2: ' + CAST(@r2 AS VARCHAR(4)) + N')';
SELECT @r = COUNT(*) FROM dbo.TomaInversorHistorial h JOIN dbo.Tomas t ON t.toma_id = h.toma_id JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id WHERE c.codigo = 'L2-C10' AND t.numero = 1 AND h.equipo_id IS NULL AND h.hasta = '2026-07-21T13:00:00';
INSERT @res (est, txt) SELECT CASE WHEN @r = 1 THEN 'OK' ELSE 'AVISO' END, N'2.4 La toma L2-C10/1 vacia se cierra el 21/07 13:00 UTC al entrar CERO-021: ' + CAST(@r AS VARCHAR(4));
SELECT @r = COUNT(DISTINCT a.cero) FROM #as a WHERE a.hasta IS NULL AND EXISTS (SELECT 1 FROM dbo.Equipos e WHERE e.codigo = a.cero AND e.activo = 1);
INSERT @res (est, txt) SELECT CASE WHEN @r = 10 THEN 'OK' ELSE 'AVISO' END, N'2.5 Los 10 CEROS de L2 estan activos (Equipos.activo): ' + CAST(@r AS VARCHAR(4));

-- ===== 3. Cambio de formato =====
SELECT @r = COUNT(*) FROM dbo.Paros p JOIN dbo.CausasParo cp ON cp.causa_id = p.causa_id WHERE p.alcance = 'LINEA' AND p.linea_id = @l2 AND p.inicio = @pi AND p.fin = @pf AND cp.codigo = 'CAMBIO_FORMATO';
SELECT @r2 = COUNT(*) FROM dbo.Paros p WHERE p.alcance = 'LINEA' AND p.linea_id = @l2 AND p.inicio >= '2026-07-01' AND p.inicio < '2026-08-10';
SELECT @txt = STRING_AGG(CONCAT(p.estado, N' det=', p.detiene_linea), N';') FROM dbo.Paros p WHERE p.alcance = 'LINEA' AND p.linea_id = @l2 AND p.inicio = @pi;
INSERT @res (est, txt) SELECT CASE WHEN @r = 1 AND @r2 = 1 THEN 'OK' ELSE 'FALLO' END, N'3.1 Paro de linea L2 21/07 08:00-14:00 Col, causa CAMBIO_FORMATO: ' + CAST(@r AS VARCHAR(4)) + N' (paros de linea L2 jul-ago en total: ' + CAST(@r2 AS VARCHAR(4)) + N'; ' + ISNULL(@txt, N'-') + N')';
SELECT @r = COUNT(*), @r2 = COUNT(DISTINCT CONCAT(toma_num, '/', inv)) FROM #L WHERE linea = 2 AND instante > @pi AND instante < @pf AND seg > 0;
SELECT @txt = STRING_AGG(CONCAT(eq, N'=', k), N'; ') FROM (SELECT eq, COUNT(*) k FROM #L WHERE linea = 2 AND instante > @pi AND instante < @pf AND seg > 0 GROUP BY eq) q;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'3.2 Lecturas en marcha de L2 dentro del paro (13:00-19:00 UTC, sin producir): ' + CAST(@r AS VARCHAR(8)) + N' de ' + CAST(@r2 AS VARCHAR(4)) + N' inversores (' + ISNULL(@txt, N'-') + N')';
SELECT @r = COUNT(*) FROM dbo.EventosInversor e JOIN dbo.Tomas t ON t.toma_num = e.toma_num JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id WHERE c.linea = 2 AND e.instante > @pi AND e.instante < @pf;
SELECT @r2 = COUNT(*) FROM dbo.SesionesMarcha s JOIN dbo.Tomas t ON t.toma_num = s.toma_num JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id WHERE c.linea = 2 AND s.inicio < @pf AND ISNULL(s.fin, '9999-12-31') > @pi;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 AND @r2 = 0 THEN 'OK' ELSE 'FALLO' END, N'3.3 Eventos de inversor y sesiones de marcha de L2 dentro del paro: ' + CAST(@r AS VARCHAR(8)) + N' / ' + CAST(@r2 AS VARCHAR(8));
SELECT @r = COUNT(*) FROM dbo.ProduccionTramos WHERE linea = 2 AND inicio_real < @pf AND ISNULL(fin_real, '9999-12-31') > @pi;
SELECT @r2 = COUNT(*) FROM dbo.ProduccionLotes WHERE linea = 2 AND inicio_real < @pf AND ISNULL(fin_real, '9999-12-31') > @pi;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 AND @r2 = 0 THEN 'OK' ELSE 'FALLO' END, N'3.4 Tramos y lotes de L2 que cubren el lapso del paro: ' + CAST(@r AS VARCHAR(4)) + N' / ' + CAST(@r2 AS VARCHAR(4));

-- ===== 4. Lote L2-2607-02 y lote 1 =====
SELECT @r = COUNT(*) FROM dbo.ProduccionLotes l JOIN dbo.ProduccionProductos pp ON pp.producto_id = l.producto_id AND pp.nombre = N'Cervino blanco' JOIN dbo.ProduccionFormatos f ON f.formato_id = l.formato_id AND f.ancho_cm = 30 AND f.largo_cm = 60 WHERE l.codigo = 'L2-2607-02' AND l.linea = 2;
INSERT @res (est, txt) SELECT CASE WHEN @r = 1 THEN 'OK' ELSE 'FALLO' END, N'4.1 L2-2607-02 existe, linea 2, Cervino blanco 30x60: ' + CAST(@r AS VARCHAR(4));
SELECT @r = COUNT(*) FROM dbo.ProduccionLotes l JOIN dbo.ProgramasMensuales pm ON pm.programa_id = l.programa_id AND pm.mes = '2026-07-01' WHERE l.lote_id = @lote2;
INSERT @res (est, txt) SELECT CASE WHEN @r = 1 THEN 'OK' ELSE 'FALLO' END, N'4.2 Lote 2 en el programa de julio (programa mes 2026-07-01): ' + CAST(@r AS VARCHAR(4));
SELECT @r = COUNT(*) FROM dbo.ProduccionLotes WHERE lote_id = @lote2 AND inicio_real = @li AND fin_real = @lf;
SELECT @txt = CONCAT(CONVERT(VARCHAR(16), inicio_real, 120), N' -> ', CONVERT(VARCHAR(16), fin_real, 120), N' ', estado) FROM dbo.ProduccionLotes WHERE lote_id = @lote2;
INSERT @res (est, txt) SELECT CASE WHEN @r = 1 THEN 'OK' ELSE 'FALLO' END, N'4.3 Inicio real 21/07 14:00 Col (19:00 UTC) y fin real 05/08 14:00 Col (19:00 UTC): ' + CAST(@r AS VARCHAR(4)) + N' (' + ISNULL(@txt, N'-') + N')';
SELECT @r = COUNT(*) FROM dbo.ProduccionLotes WHERE lote_id = @lote2 AND estado = 'TERMINADO';
INSERT @res (est, txt) SELECT CASE WHEN @r = 1 THEN 'OK' ELSE 'FALLO' END, N'4.4 Estado TERMINADO: ' + CAST(@r AS VARCHAR(4));
SELECT @r = COUNT(*) FROM dbo.ProduccionTramos WHERE lote_id = @lote2 AND inicio_real = @li AND fin_real = @lf;
INSERT @res (est, txt) SELECT CASE WHEN @r >= 1 THEN 'OK' ELSE 'FALLO' END, N'4.5 Tramos del lote 2 con inicio/fin reales del lote: ' + CAST(@r AS VARCHAR(4));
SELECT @r = SUM(m2), @r2 = SUM(piezas) FROM dbo.ProduccionLoteMes WHERE lote_id = @lote2;
SELECT @r3 = COUNT(*) FROM dbo.ProduccionLoteMes WHERE lote_id = @lote2;
SELECT @txt = STRING_AGG(CONCAT(CONVERT(VARCHAR(7), mes, 120), N' m2=', CAST(m2 AS VARCHAR(20)), N' pz=', CAST(piezas AS VARCHAR(20)), N' h=', CAST(horas AS VARCHAR(12)), N' kwh=', CAST(kwh AS VARCHAR(20))), N'; ') FROM dbo.ProduccionLoteMes WHERE lote_id = @lote2;
INSERT @res (est, txt) SELECT CASE WHEN ABS(@r - 127500) <= 1 AND ABS(@r2 - 708333) <= 1 AND @r3 = 2 THEN 'OK' ELSE 'FALLO' END, N'4.6 ProduccionLoteMes julio+agosto = 127.500 m2 y 708.333 piezas (+-1): m2=' + ISNULL(CAST(@r AS VARCHAR(20)), N'NULL') + N', piezas=' + ISNULL(CAST(@r2 AS VARCHAR(20)), N'NULL') + N', filas=' + CAST(@r3 AS VARCHAR(4)) + N' (' + ISNULL(@txt, N'-') + N')';
SELECT @r = COUNT(*) FROM dbo.ProduccionLoteMes WHERE lote_id = @lote2 AND ((mes = '2026-07-01' AND desde = @li AND hasta = '2026-08-01T05:00:00') OR (mes = '2026-08-01' AND desde = '2026-08-01T05:00:00' AND hasta = @lf));
INSERT @res (est, txt) SELECT CASE WHEN @r = 2 THEN 'OK' ELSE 'FALLO' END, N'4.7 Cortes por mes del lote 2 (jul 19:00 UTC 21/07 -> 01/08 05:00; ago 01/08 05:00 -> 05/08 19:00): ' + CAST(@r AS VARCHAR(4)) + N' de 2';
SELECT @r = SUM(horas), @r2 = DATEDIFF(HOUR, @li, @lf) FROM dbo.ProduccionLoteMes WHERE lote_id = @lote2;
INSERT @res (est, txt) SELECT CASE WHEN ABS(ISNULL(@r, 0) - @r2) <= 1 THEN 'OK' ELSE 'AVISO' END, N'4.8 Horas del lote 2 en LoteMes = horas del lapso (360 h): ' + ISNULL(CAST(@r AS VARCHAR(20)), N'NULL') + N' vs ' + CAST(@r2 AS VARCHAR(20));
SELECT @r = COUNT(*) FROM dbo.ProduccionLoteEquipo WHERE lote_id = @lote2;
SELECT @r2 = COUNT(*) FROM dbo.ProduccionLoteEquipo WHERE lote_id = @lote1;
INSERT @res (est, txt) SELECT CASE WHEN @r > 0 THEN 'OK' ELSE 'AVISO' END, N'4.9 ProduccionLoteEquipo del lote 2: ' + CAST(@r AS VARCHAR(6)) + N' filas (sin sello por equipo; el lote 1 tiene ' + CAST(@r2 AS VARCHAR(6)) + N')';
SELECT @r = COUNT(*), @r2 = SUM(CASE WHEN ABS(ISNULL(c.m2_censado_primera, 0) + ISNULL(c.m2_censado_segunda, 0) + ISNULL(c.m2_censado_tercera, 0) + ISNULL(c.m2_censado_rotura, 0) - 127500) <= 1 THEN 1 ELSE 0 END)
FROM dbo.ProduccionLoteCierre c WHERE c.lote_id = @lote2;
INSERT @res (est, txt) SELECT CASE WHEN @r >= 1 AND @r2 = @r THEN 'OK' ELSE 'FALLO' END, N'4.10 Cierre del lote 2 con 127.500 m2 censados: versiones=' + CAST(@r AS VARCHAR(4)) + N', con 127.500=' + ISNULL(CAST(@r2 AS VARCHAR(4)), N'0');
-- lote 1 intacto
SELECT @r = COUNT(*) FROM dbo.ProduccionLotes WHERE lote_id = @lote1 AND estado = 'TERMINADO' AND m2_programados = 180000 AND fin_real = '2026-07-21T13:00:00';
SELECT @r2 = COUNT(*) FROM dbo.ProduccionLoteMes WHERE lote_id = @lote1 AND mes = '2026-07-01' AND m2 = 180000 AND piezas = 500000;
SELECT @r3 = COUNT(*) FROM (SELECT TOP (1) * FROM dbo.ProduccionLoteCierre WHERE lote_id = @lote1 ORDER BY version DESC) c WHERE ABS(ISNULL(c.m2_censado_primera, 0) + ISNULL(c.m2_censado_segunda, 0) + ISNULL(c.m2_censado_tercera, 0) + ISNULL(c.m2_censado_rotura, 0) - 180000) <= 1;
INSERT @res (est, txt) SELECT CASE WHEN @r = 1 AND @r2 = 1 AND @r3 = 1 THEN 'OK' ELSE 'FALLO' END, N'4.11 Lote L2-2607-01 intacto (TERMINADO, 180.000 m2, 500.000 piezas, fin 21/07 13:00 UTC, cierre 180.000): ' + CAST(@r AS VARCHAR(4)) + N'/' + CAST(@r2 AS VARCHAR(4)) + N'/' + CAST(@r3 AS VARCHAR(4));
SELECT @r = COUNT(*) FROM dbo.ProduccionLotes WHERE linea = 2 AND inicio_real < @lf AND ISNULL(fin_real, '9999-12-31') > @li AND lote_id <> @lote2;
SELECT @r2 = COUNT(*) FROM dbo.ProduccionLotes WHERE linea = 2;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 AND @r2 = 2 THEN 'OK' ELSE 'FALLO' END, N'4.12 L2 tiene solo 2 lotes y ninguno se solapa con el lote 2: lotes=' + CAST(@r2 AS VARCHAR(4)) + N', solapados=' + CAST(@r AS VARCHAR(4));

-- ===== 5. En marcha, lecturas =====
SELECT @r = COUNT(DISTINCT CONCAT(toma_num, '/', inv)), @r2 = COUNT(DISTINCT eq) FROM #L WHERE linea = 2 AND instante > @pf AND instante <= @lf AND seg > 0;
SELECT @txt = STRING_AGG(CAST(eq AS NVARCHAR(30)), N',') WITHIN GROUP (ORDER BY eq) FROM (SELECT DISTINCT eq FROM #L WHERE linea = 2 AND instante > @pf AND instante <= @lf AND seg > 0) q;
INSERT @res (est, txt) SELECT CASE WHEN @r = 6 AND @r2 = 4 AND @txt = N'CERO-010,CERO-053,CERO-058,CERO-060' THEN 'OK' ELSE 'FALLO' END, N'5.1 En marcha del lote 2: 4 CEROS (053D, 058D, 060, 010) con 6 inversores/motores: inversores=' + CAST(@r AS VARCHAR(4)) + N', CEROS=' + CAST(@r2 AS VARCHAR(4)) + N' (' + ISNULL(@txt, N'-') + N')';
SELECT @r = COUNT(*) FROM #L WHERE linea = 2 AND instante > @pi AND seg > 0 AND (eq IS NULL OR eq IN ('CERO-033','CERO-056','CERO-069','CERO-029','CERO-039','CERO-021'));
SELECT @txt = STRING_AGG(CONCAT(eq, N'=', k), N'; ') FROM (SELECT ISNULL(eq, N'(sin equipo)') eq, COUNT(*) k FROM #L WHERE linea = 2 AND instante > @pi AND seg > 0 AND (eq IS NULL OR eq IN ('CERO-033','CERO-056','CERO-069','CERO-029','CERO-039','CERO-021')) GROUP BY eq) q;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'5.2 033, 056, 069, 029, 039, 021 (y lecturas sin equipo) sin lecturas en marcha tras 21/07 08:00 Col: ' + CAST(@r AS VARCHAR(8)) + N' (' + ISNULL(@txt, N'-') + N')';
SELECT @r = COUNT(*) FROM #L l WHERE l.linea = 2 AND l.instante > @pi AND l.eq IN ('CERO-053','CERO-058') AND l.seg > 0;
SELECT @r2 = COUNT(DISTINCT CASE WHEN eq IN ('CERO-053','CERO-058') THEN CONCAT(toma_num, '/', inv) END) FROM #L WHERE linea = 2 AND instante > @pf AND seg > 0;
INSERT @res (est, txt) SELECT CASE WHEN @r2 = 4 THEN 'OK' ELSE 'FALLO' END, N'5.3 053 y 058 son dobles en marcha (2 inversores cada uno = 4): ' + CAST(@r2 AS VARCHAR(4));
SELECT @r = COUNT(*), @txt = CONVERT(VARCHAR(16), MAX(instante), 120) FROM #L WHERE linea = 2 AND instante > @lf;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'5.4 Lecturas de L2 despues del fin del lote (05/08 19:00 UTC): ' + CAST(@r AS VARCHAR(8)) + N' (ultima: ' + ISNULL((SELECT CONVERT(VARCHAR(16), MAX(instante), 120) FROM #L WHERE linea = 2), N'-') + N' UTC)';
SELECT @r = COUNT(*) FROM #L WHERE instante IS NULL OR toma_num IS NULL;
SELECT @r2 = COUNT(*) FROM #L WHERE linea = 2 AND eq IS NULL;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 AND @r2 = 0 THEN 'OK' ELSE 'FALLO' END, N'5.5 Lecturas con instante o toma NULL: ' + CAST(@r AS VARCHAR(8)) + N'; lecturas de L2 sin equipo: ' + CAST(@r2 AS VARCHAR(8));
SELECT @r = COUNT(*) FROM dbo.LecturasNodo5min WHERE instante IS NULL;
SELECT @r2 = COUNT(*) FROM dbo.LecturasPiezasNodo WHERE instante IS NULL;
SELECT @r3 = COUNT(*) FROM dbo.EventosInversor WHERE instante IS NULL;
SELECT @r3 = @r3 + COUNT(*) FROM dbo.SesionesMarcha WHERE inicio IS NULL;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 AND @r2 = 0 AND @r3 = 0 THEN 'OK' ELSE 'FALLO' END, N'5.6 Instante NULL en lecturas de nodo / piezas / eventos+sesiones: ' + CAST(@r AS VARCHAR(8)) + N' / ' + CAST(@r2 AS VARCHAR(8)) + N' / ' + CAST(@r3 AS VARCHAR(8));
SELECT @r = COUNT(*) FROM dbo.ProduccionLotes l WHERE l.linea = 2 AND (l.inicio_prog IS NULL OR l.fin_prog IS NULL OR l.inicio_real IS NULL OR l.fin_real IS NULL);
SELECT @r2 = COUNT(*) FROM dbo.ProduccionTramos t WHERE t.linea = 2 AND (t.inicio_real IS NULL OR t.fin_real IS NULL OR t.inicio_clic IS NULL OR t.cierre_clic IS NULL);
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 AND @r2 = 0 THEN 'OK' ELSE 'FALLO' END, N'5.7 Lotes / tramos de L2 con horas NULL: ' + CAST(@r AS VARCHAR(4)) + N' / ' + CAST(@r2 AS VARCHAR(4));
SELECT @r = COUNT(*) FROM #L WHERE linea = 2 AND instante >= '2026-07-21T19:00:00' AND instante <= @lf AND seg > 0 AND DATEPART(MINUTE, instante) % 5 <> 0;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'AVISO' END, N'5.8 Lecturas de L2 fuera de la rejilla de 5 minutos: ' + CAST(@r AS VARCHAR(8));

-- ===== 6. Regla del 30 % y anomalias leves =====
CREATE TABLE #p30 (eq VARCHAR(30) COLLATE DATABASE_DEFAULT, instante DATETIME2(0), pct FLOAT);
INSERT #p30 SELECT eq, instante, SUM(CAST(mk AS INT)) OVER (PARTITION BY eq ORDER BY instante ROWS UNBOUNDED PRECEDING) * 100.0 / ROW_NUMBER() OVER (PARTITION BY eq ORDER BY instante)
FROM (SELECT eq, instante, MAX(CAST(mk AS INT)) mk FROM #L WHERE linea = 2 AND seg > 0 AND eq IS NOT NULL GROUP BY eq, instante) q;
SELECT @r = COUNT(DISTINCT eq) FROM #p30 WHERE pct >= 30;
SELECT @txt = STRING_AGG(CONCAT(eq, N'=', CAST(CAST(mx AS DECIMAL(5, 2)) AS VARCHAR(8)), N'%'), N'; ') FROM (SELECT eq, MAX(pct) mx FROM #p30 GROUP BY eq) q;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'6.1 Ningun CERO de L2 cruza el 30 % (acumulado desde el 01/07, maximo por CERO): cruzan=' + CAST(@r AS VARCHAR(4)) + N' (' + ISNULL(@txt, N'-') + N')';
SELECT @r = COUNT(*) FROM #L WHERE linea = 2 AND mk = 1 AND eq = 'CERO-053' AND instante > @li;
SELECT @r2 = COUNT(*) FROM #L WHERE linea = 2 AND mk = 1 AND eq = 'CERO-060' AND instante > @li;
INSERT @res (est, txt) SELECT CASE WHEN @r > 0 AND @r2 > 0 THEN 'OK' ELSE 'FALLO' END, N'6.2 Anomalias leves en el lote 2: 053 con marcas=' + CAST(@r AS VARCHAR(8)) + N', 060 con marcas=' + CAST(@r2 AS VARCHAR(8));
-- 058: sobrecorriente 25/07, 30/07 y 03/08 (fechas Colombia)
SELECT @r = COUNT(DISTINCT CAST(DATEADD(HOUR, -5, instante) AS DATE)) FROM #L WHERE linea = 2 AND eq = 'CERO-058' AND mk = 1 AND CAST(DATEADD(HOUR, -5, instante) AS DATE) IN ('2026-07-25', '2026-07-30', '2026-08-03');
SELECT @r2 = COUNT(DISTINCT CAST(DATEADD(HOUR, -5, instante) AS DATE)) FROM #L WHERE linea = 2 AND eq = 'CERO-058' AND mk = 1 AND instante > @li;
SELECT @txt = STRING_AGG(CAST(d AS NVARCHAR(10)), N',') FROM (SELECT DISTINCT CAST(DATEADD(HOUR, -5, instante) AS DATE) d FROM #L WHERE linea = 2 AND eq = 'CERO-058' AND mk = 1 AND instante > @li) q;
INSERT @res (est, txt) SELECT CASE WHEN @r = 3 AND @r2 = 3 THEN 'OK' WHEN @r = 3 THEN 'AVISO' ELSE 'FALLO' END, N'6.3 058 con sobrecorriente (corr > 24 A) el 25/07, 30/07 y 03/08 Col: dias esperados presentes=' + CAST(@r AS VARCHAR(4)) + N' de 3; dias con marca en el lote 2: ' + ISNULL(@txt, N'-');
SELECT @r = COUNT(*) FROM #L l WHERE l.linea = 2 AND l.eq = 'CERO-058' AND l.mk = 1 AND l.instante > @li AND l.instante <= @lf;
SELECT @r2 = COUNT(*) FROM dbo.LecturasInversor5min x JOIN dbo.Equipos e ON e.equipo_num = x.equipo_num AND e.codigo = 'CERO-058' WHERE x.instante > @li AND x.instante <= @lf AND x.corr_prom_ca > 240;
INSERT @res (est, txt) SELECT CASE WHEN @r2 > 0 THEN 'OK' ELSE 'FALLO' END, N'6.4 058 ventanas con corriente > 24 A en el lote 2: ' + CAST(@r2 AS VARCHAR(6)) + N' (ventanas con marca=' + CAST(@r AS VARCHAR(6)) + N')';
SELECT @r = COUNT(*) FROM dbo.CambiosEstado ce JOIN dbo.Equipos e ON e.equipo_id = ce.equipo_id WHERE ce.tipo = 'ADVERTENCIA' AND e.codigo IN ('CERO-053', 'CERO-060', 'CERO-058') AND ce.detectado_en >= '2026-07-15';
SELECT @txt = STRING_AGG(CONCAT(e.codigo, N' ', CONVERT(VARCHAR(16), ce.detectado_en, 120), N' ', ce.estado), N'; ') FROM dbo.CambiosEstado ce JOIN dbo.Equipos e ON e.equipo_id = ce.equipo_id WHERE ce.tipo = 'ADVERTENCIA' AND e.codigo IN ('CERO-053', 'CERO-060', 'CERO-058') AND ce.detectado_en >= '2026-07-15';
INSERT @res (est, txt) SELECT CASE WHEN @r >= 3 THEN 'OK' ELSE 'AVISO' END, N'6.5 Advertencias en CambiosEstado de 053/060/058 desde el 15/07: ' + CAST(@r AS VARCHAR(4)) + N' (' + ISNULL(@txt, N'sin filas') + N')';
SELECT @r = COUNT(*) FROM dbo.EventosInversor e JOIN dbo.Tomas t ON t.toma_num = e.toma_num JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id WHERE c.linea = 2 AND e.tipo = 'SOBRECARGA' AND e.instante > @li AND e.instante <= @lf;
INSERT @res (est, txt) SELECT CASE WHEN @r > 0 THEN 'OK' ELSE 'AVISO' END, N'6.6 Eventos SOBRECARGA de L2 dentro del lote 2: ' + CAST(@r AS VARCHAR(6));

-- ===== 7. L3, L5, L6 sin cambios =====
CREATE TABLE #pl (linea INT PRIMARY KEY, codigo VARCHAR(20) COLLATE DATABASE_DEFAULT, ini DATETIME2(0), fin DATETIME2(0), m2 DECIMAL(14, 2));
INSERT #pl VALUES (3, 'L3-2607-01', '2026-07-01T13:00:00', '2026-07-16T13:00:00', 127500), (5, 'L5-2607-01', '2026-07-01T13:00:00', '2026-07-27T13:00:00', 221000), (6, 'L6-2607-01', '2026-07-01T13:00:00', '2026-07-18T13:00:00', 127500);
SELECT @r = COUNT(*) FROM #pl p JOIN dbo.ProduccionLotes l ON l.codigo = p.codigo AND l.linea = p.linea AND l.inicio_real >= p.ini AND l.inicio_real <= DATEADD(MINUTE, 5, p.ini) AND l.fin_real = p.fin AND l.estado = 'TERMINADO';
SELECT @r2 = COUNT(*) FROM dbo.ProduccionLotes WHERE linea IN (3, 5, 6);
SELECT @r3 = COUNT(*) FROM #pl p JOIN dbo.ProduccionLotes l ON l.codigo = p.codigo CROSS APPLY (SELECT TOP (1) * FROM dbo.ProduccionLoteCierre x WHERE x.lote_id = l.lote_id ORDER BY x.version DESC) c
 WHERE ABS(ISNULL(c.m2_censado_primera, 0) + ISNULL(c.m2_censado_segunda, 0) + ISNULL(c.m2_censado_tercera, 0) + ISNULL(c.m2_censado_rotura, 0) - p.m2) <= 1;
INSERT @res (est, txt) SELECT CASE WHEN @r = 3 AND @r2 = 3 AND @r3 = 3 THEN 'OK' ELSE 'FALLO' END, N'7.1 Lotes L3/L5/L6 de julio intactos (inicio real 13:00-13:05 UTC, fin real, TERMINADO, cierre 127.500/221.000/127.500): ' + CAST(@r AS VARCHAR(4)) + N'/3, lotes totales=' + CAST(@r2 AS VARCHAR(4)) + N', cierres=' + CAST(@r3 AS VARCHAR(4));
SELECT @r = COUNT(*) FROM #L l JOIN #pl p ON p.linea = l.linea WHERE l.instante < p.ini OR l.instante > p.fin;
SELECT @r2 = COUNT(*) FROM #L WHERE linea IN (3, 5, 6) AND instante <= '2026-07-01T05:00:00';
SELECT @r3 = COUNT(*) FROM #L WHERE linea IN (3, 5, 6);
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 AND @r2 = 0 AND @r3 > 100000 THEN 'OK' ELSE 'FALLO' END, N'7.2 Lecturas de L3/L5/L6 solo dentro de su lote: fuera=' + CAST(@r AS VARCHAR(8)) + N', antes de julio=' + CAST(@r2 AS VARCHAR(8)) + N', total=' + CAST(@r3 AS VARCHAR(10));
SELECT @r = COUNT(*) FROM dbo.EventosInversor e JOIN dbo.Tomas t ON t.toma_num = e.toma_num JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id WHERE c.linea IN (3, 5, 6) AND (e.instante IS NULL OR e.instante >= '2026-08-01T05:00:00');
SELECT @r2 = COUNT(*) FROM dbo.SesionesMarcha s JOIN dbo.Tomas t ON t.toma_num = s.toma_num JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id WHERE c.linea IN (3, 5, 6) AND (s.inicio IS NULL OR s.inicio >= '2026-08-01T05:00:00' OR s.fin >= '2026-08-01T05:00:00');
SELECT @r3 = COUNT(*) FROM dbo.CambiosEstado ce JOIN dbo.Equipos e ON e.equipo_id = ce.equipo_id JOIN dbo.TomaInversorHistorial h ON h.equipo_id = e.equipo_id JOIN dbo.Tomas t ON t.toma_id = h.toma_id JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id WHERE c.linea IN (3, 5, 6) AND ce.detectado_en >= '2026-08-01T05:00:00';
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 AND @r2 = 0 AND @r3 = 0 THEN 'OK' ELSE 'FALLO' END, N'7.3 Eventos / sesiones / cambios de estado de L3-L5-L6 despues de julio: ' + CAST(@r AS VARCHAR(6)) + N' / ' + CAST(@r2 AS VARCHAR(6)) + N' / ' + CAST(@r3 AS VARCHAR(6));
SELECT @r = COUNT(*) FROM dbo.CambiosEstado ce JOIN dbo.Equipos e ON e.equipo_id = ce.equipo_id WHERE e.codigo = 'CERO-040' AND ce.tipo = 'SIN_DATOS';
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'7.4 Aviso SIN_DATOS residuo de CERO-040 borrado: avisos que quedan=' + CAST(@r AS VARCHAR(4));
SELECT @r = COUNT(*) FROM dbo.ProduccionLoteMes lm JOIN dbo.ProduccionLotes l ON l.lote_id = lm.lote_id WHERE l.linea IN (3, 5, 6) AND lm.mes >= '2026-08-01';
SELECT @r2 = COUNT(*) FROM dbo.ProduccionLoteEquipo le JOIN dbo.ProduccionLotes l ON l.lote_id = le.lote_id WHERE l.linea IN (3, 5, 6) AND le.mes >= '2026-08-01';
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 AND @r2 = 0 THEN 'OK' ELSE 'FALLO' END, N'7.5 Cortes de agosto en lotes de L3/L5/L6 (LoteMes / LoteEquipo): ' + CAST(@r AS VARCHAR(4)) + N' / ' + CAST(@r2 AS VARCHAR(4));
SELECT @r = COUNT(*) FROM #L WHERE linea IN (1, 4);
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'AVISO' END, N'7.6 Lecturas de L1 y L4 (apagadas) en toda la base: ' + CAST(@r AS VARCHAR(8));

-- ===== 8. Errores ABIERTOS del registro del minado =====
SELECT @r = COUNT(*) FROM dbo.MinadoError WHERE Estado = 'ABIERTO';
SELECT @r2 = COUNT(*) FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId JOIN dbo.InterrupcionesEnergiaRed i ON CAST(i.interrupcion_id AS VARCHAR(40)) = CAST(f.Clave AS VARCHAR(40)) AND f.Tabla = N'InterrupcionesEnergiaRed'
 WHERE e.Estado = 'ABIERTO' AND e.Codigo IN ('INTERRUPCION_FIN_INVALIDO', 'INTERRUPCION_SIN_RESOLVER') AND i.clase = 'SIN_DATOS' AND i.inicio = '2026-07-21T13:00:00' AND i.nodo_num IN (54, 55) AND EXISTS (SELECT 1 FROM dbo.Nodos n JOIN dbo.AsignacionNodoCaja a ON a.nodo_id = n.nodo_id AND a.hasta IS NULL JOIN dbo.CajasInversores c ON c.caja_id = a.caja_id WHERE n.nodo_num = i.nodo_num AND c.codigo = CASE i.nodo_num WHEN 54 THEN 'L2-C06' ELSE 'L2-C07' END);
SELECT @txt = STRING_AGG(CONCAT(e.Codigo, N' int=', f.Clave, N' nodo=', ISNULL(CAST(i.nodo_num AS VARCHAR(4)), N'?'), N' caja=', ISNULL(c.codigo, N'?'), N' clase=', ISNULL(i.clase, N'?'), N' inicio=', ISNULL(CONVERT(VARCHAR(16), i.inicio, 120), N'?')), N' | ')
FROM dbo.MinadoError e LEFT JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId LEFT JOIN dbo.InterrupcionesEnergiaRed i ON f.Tabla = N'InterrupcionesEnergiaRed' AND CAST(i.interrupcion_id AS VARCHAR(40)) = CAST(f.Clave AS VARCHAR(40)) LEFT JOIN dbo.Nodos nn ON nn.nodo_num = i.nodo_num LEFT JOIN dbo.AsignacionNodoCaja an ON an.nodo_id = nn.nodo_id AND an.hasta IS NULL LEFT JOIN dbo.CajasInversores c ON c.caja_id = an.caja_id WHERE e.Estado = 'ABIERTO';
INSERT @res (est, txt) SELECT CASE WHEN @r = 4 AND @r2 = 4 THEN 'AVISO' ELSE 'FALLO' END, N'8.1 Errores ABIERTOS en MinadoError: ' + CAST(@r AS VARCHAR(4)) + N' (esperados 4, conocidos: interrupciones SIN_DATOS de nodos 54/55, cajas L2-C06/C07, desde 21/07 13:00 UTC; coinciden=' + CAST(@r2 AS VARCHAR(4)) + N') ' + ISNULL(@txt, N'-');
SELECT @r = COUNT(*) FROM dbo.MinadoError WHERE Estado = 'ABIERTO' AND Codigo NOT IN ('INTERRUPCION_FIN_INVALIDO', 'INTERRUPCION_SIN_RESOLVER');
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'8.2 Errores ABIERTOS de otros codigos (paros sin fin, correctivas sin causa, etc.): ' + CAST(@r AS VARCHAR(4));

-- ===== 9. Avisos SIN_DATOS =====
SELECT @r = COUNT(*) FROM dbo.CambiosEstado ce JOIN dbo.Equipos e ON e.equipo_id = ce.equipo_id WHERE ce.tipo = 'SIN_DATOS' AND e.codigo IN ('CERO-010', 'CERO-053', 'CERO-060') AND ce.detectado_en >= '2026-07-21' AND ce.detectado_en < '2026-07-22';
SELECT @r2 = COUNT(*) FROM dbo.CambiosEstado ce JOIN dbo.Equipos e ON e.equipo_id = ce.equipo_id WHERE ce.tipo = 'SIN_DATOS' AND e.codigo IN ('CERO-010', 'CERO-053', 'CERO-060') AND ce.detectado_en >= '2026-07-21';
SELECT @txt = STRING_AGG(CONCAT(e.codigo, N' ', CONVERT(VARCHAR(16), ce.detectado_en, 120), N' ', ce.estado), N'; ') FROM dbo.CambiosEstado ce JOIN dbo.Equipos e ON e.equipo_id = ce.equipo_id WHERE ce.tipo = 'SIN_DATOS' AND e.codigo IN ('CERO-010', 'CERO-053', 'CERO-060') AND ce.detectado_en >= '2026-07-21';
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, N'9.1 SIN_DATOS de 010/053/060 del 21/07 ya no existen: ' + CAST(@r AS VARCHAR(4)) + N' (posteriores al 21/07: ' + CAST(@r2 AS VARCHAR(4)) + N': ' + ISNULL(@txt, N'-') + N')';
SELECT @r2 = COUNT(*) FROM dbo.CambiosEstado ce JOIN dbo.Equipos e ON e.equipo_id = ce.equipo_id WHERE ce.tipo = 'SIN_DATOS' AND e.codigo IN ('CERO-010', 'CERO-053', 'CERO-060') AND ce.detectado_en >= '2026-07-22';
INSERT @res (est, txt) SELECT CASE WHEN @r2 = 0 THEN 'OK' ELSE 'AVISO' END, N'9.2 SIN_DATOS de 010/053/060 detectados despues del 21/07 (todos cerrados por SISTEMA el 05/08 19:00 UTC si existen): ' + CAST(@r2 AS VARCHAR(4)) + N' (abiertos: ' + CAST((SELECT COUNT(*) FROM dbo.CambiosEstado ce JOIN dbo.Equipos e ON e.equipo_id = ce.equipo_id WHERE ce.tipo = 'SIN_DATOS' AND e.codigo IN ('CERO-010', 'CERO-053', 'CERO-060') AND ce.detectado_en >= '2026-07-22' AND ce.cerrado_en IS NULL) AS VARCHAR(4)) + N')';
SELECT @r = COUNT(DISTINCT e.codigo) FROM dbo.CambiosEstado ce JOIN dbo.Equipos e ON e.equipo_id = ce.equipo_id WHERE ce.tipo = 'SIN_DATOS' AND e.codigo IN ('CERO-033', 'CERO-056') AND ce.detectado_en >= '2026-07-21';
INSERT @res (est, txt) SELECT CASE WHEN @r = 2 THEN 'OK' ELSE 'FALLO' END, N'9.3 SIN_DATOS de 033 y 056 presentes: CEROS con aviso=' + CAST(@r AS VARCHAR(4)) + N' de 2';
SELECT @r = COUNT(*) FROM dbo.CambiosEstado ce WHERE ce.cerrado_en IS NOT NULL AND ce.cerrado_en < ce.detectado_en;
SELECT @txt = STRING_AGG(CONCAT(e.codigo, N' detectado=', CONVERT(VARCHAR(16), ce.detectado_en, 120), N' cerrado=', CONVERT(VARCHAR(16), ce.cerrado_en, 120)), N'; ') FROM dbo.CambiosEstado ce JOIN dbo.Equipos e ON e.equipo_id = ce.equipo_id WHERE ce.cerrado_en IS NOT NULL AND ce.cerrado_en < ce.detectado_en AND e.codigo IN ('CERO-010','CERO-021','CERO-029','CERO-033','CERO-039','CERO-053','CERO-056','CERO-058','CERO-060','CERO-069');
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'AVISO' END, N'9.4 CambiosEstado cerrados antes de detectarse (todas las lineas; detalle solo CEROS de L2): ' + CAST(@r AS VARCHAR(4)) + N' (' + ISNULL(@txt, N'-') + N')';
SELECT @r = COUNT(*) FROM dbo.CambiosEstado ce JOIN dbo.Equipos e ON e.equipo_id = ce.equipo_id WHERE ce.tipo = 'SIN_DATOS' AND e.codigo = 'CERO-058' AND ce.detectado_en >= @pi AND ce.detectado_en < @li;
INSERT @res (est, txt) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'AVISO' END, N'9.5 SIN_DATOS de CERO-058 desde el 21/07 13:00 UTC aunque 058 marcha en el lote 2 (cerrado 05/08): ' + CAST(@r AS VARCHAR(4));

-- ===== salida =====
SELECT est + N' ' + txt FROM @res ORDER BY n;
SELECT N'TOTAL OK=' + CAST(SUM(CASE WHEN est = 'OK' THEN 1 ELSE 0 END) AS VARCHAR(4)) + N' FALLO=' + CAST(SUM(CASE WHEN est = 'FALLO' THEN 1 ELSE 0 END) AS VARCHAR(4)) + N' AVISO=' + CAST(SUM(CASE WHEN est = 'AVISO' THEN 1 ELSE 0 END) AS VARCHAR(4)) FROM @res;
DROP TABLE #L, #sc, #as, #ex, #p30, #pl;
