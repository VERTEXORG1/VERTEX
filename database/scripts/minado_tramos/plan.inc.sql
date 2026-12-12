-- plan.inc.sql : PARAMETROS DEL MINADO DE LOS MOTORES DE TRAMO (MT-xxx). UNICO lugar editable; lo incluyen todas las etapas. Horas en UTC (Colombia + 5 h).
-- Alcance por variables de sqlcmd (las pone corre.sh): LINEA (1..6 | TODAS), TRAMO (MT-041 | TODOS), DESDE / HASTA (aaaammddhhmm UTC | AUTO = lo del plan), MODO (cuenta | completa).
-- Cada tramo es INDEPENDIENTE: #mt trae una fila por MT con su propio rango (d, h] y las etapas solo tocan SUS filas (toma_num / toma_id / equipo_id del MT). Nada compartido entre tramos.
DROP TABLE IF EXISTS #lin, #sem, #pat, #lv, #mt, #k, #ep, #zR, #zV, #bef, #res, #dia, #zc, #sel, #mtl, #r30, #ex;
DECLARE @seed INT = 20260701, @dn_base DATE = '2026-07-01';
DECLARE @cad INT = 20;   -- CADENCIA de envio de los MT en minutos (usuario 11/12: 20 min para acelerar; multiplo de 5 y < TOLERANCIA_HUECO_MIN 30). Lo ya minado a 5 min se conserva.   -- la semilla de las lecturas de julio (continuidad de contadores y referencias de frecuencia). NO cambiar.
DECLARE @modo VARCHAR(10) = '$(MODO)', @s_lin VARCHAR(10) = '$(LINEA)', @s_mt VARCHAR(20) = '$(TRAMO)', @s_d VARCHAR(30) = '$(DESDE)', @s_h VARCHAR(30) = '$(HASTA)';
DECLARE @pd DATETIME2(0) = CASE WHEN @s_d = 'AUTO' THEN NULL ELSE DATETIMEFROMPARTS(LEFT(@s_d, 4), SUBSTRING(@s_d, 5, 2), SUBSTRING(@s_d, 7, 2), SUBSTRING(@s_d, 9, 2), SUBSTRING(@s_d, 11, 2), 0, 0) END,
        @ph DATETIME2(0) = CASE WHEN @s_h = 'AUTO' THEN NULL ELSE DATETIMEFROMPARTS(LEFT(@s_h, 4), SUBSTRING(@s_h, 5, 2), SUBSTRING(@s_h, 7, 2), SUBSTRING(@s_h, 9, 2), SUBSTRING(@s_h, 11, 2), 0, 0) END;
-- RANGO POR LINEA (descubierto con SELECT el 11/12/2026): desde = donde terminan hoy las lecturas de sus MT; hasta = fin de datos de la linea (ultima lectura de sus CEROS / fin de su ultimo lote).
--  L1, L4: apagadas todo el periodo, sin lecturas ni lotes -> sin rango (los MT quedan sin filas, como en julio).   L2: sus MT NUNCA tuvieron lecturas -> desde el inicio de los datos de la linea (01/07 19:00) hasta 05/08 19:00.
--  L3: MT con lecturas hasta 16/07 13:00 -> hasta 11/08 13:45.   L5 y L6: sus MT ya llegan al fin de datos de la linea (27/07 13:00 y 18/07 13:00): rango vacio, nada que sembrar.
-- med = 1 si la linea necesita recalcular su medidor MED-Lx (etapa 45); med_desde = primera semana a recalcular.
CREATE TABLE #lin (linea INT NOT NULL PRIMARY KEY, desde DATETIME2(0) NULL, hasta DATETIME2(0) NULL, med BIT NOT NULL, med_desde DATE NULL);
INSERT #lin (linea, desde, hasta, med, med_desde) VALUES
 (1, NULL, NULL, 0, NULL), (2, '2026-07-01T19:00:00', '2026-08-05T19:00:00', 1, '2026-07-01'), (3, '2026-07-16T13:00:00', '2026-08-11T13:45:00', 1, '2026-07-15'),
 (4, NULL, NULL, 0, NULL), (5, '2026-07-27T13:00:00', '2026-07-27T13:00:00', 0, NULL), (6, '2026-07-18T13:00:00', '2026-07-18T13:00:00', 0, NULL);
-- Semanas de lectura del contador (las que ya existen en cada MED-Lx; ultima recortada al fin de datos de la linea)
CREATE TABLE #sem (linea INT NOT NULL, d DATE NOT NULL, h DATE NOT NULL, PRIMARY KEY (linea, d));
INSERT #sem (linea, d, h) VALUES
 (2, '2026-07-01', '2026-07-08'), (2, '2026-07-08', '2026-07-15'), (2, '2026-07-15', '2026-07-21'), (2, '2026-07-21', '2026-07-28'), (2, '2026-07-28', '2026-08-04'), (2, '2026-08-04', '2026-08-06'),
 (3, '2026-07-01', '2026-07-08'), (3, '2026-07-08', '2026-07-15'), (3, '2026-07-15', '2026-07-22'), (3, '2026-07-22', '2026-07-29'), (3, '2026-07-29', '2026-08-05'), (3, '2026-08-05', '2026-08-12'),
 (5, '2026-07-01', '2026-07-08'), (5, '2026-07-08', '2026-07-15'), (5, '2026-07-15', '2026-07-22'), (5, '2026-07-22', '2026-07-29'),
 (6, '2026-07-01', '2026-07-08'), (6, '2026-07-08', '2026-07-15'), (6, '2026-07-15', '2026-07-22'), (6, '2026-07-22', '2026-07-29');
-- EVENTOS LEVES por posicion del MT dentro de su linea (1..20; MT-041 = pos 1 de L3, MT-021 = pos 1 de L2). Episodios de 4 ventanas (20 min) por casilla de 1 h con probabilidad p = p0 + (p1 - p0) x avance del rango (crecen con el tiempo).
-- wt / wc / wp = peso (%) del tipo: T temperatura (66-68 C, > 65), C sobrecorriente (x1,75-2,0 -> > 2,5 A), P potencia (corriente x1,30 sin pasar el umbral + sobrecarga termica 115 %: evento SOBRECARGA, NO marca de la regla del 30 %).
-- % esperado de la regla del 30 % (solo T + C marcan) = p x (wt + wc)/100 / 3 de las ventanas: fuertes (p .20 -> .40) ~ 3-9 % acumulado; suaves (p .10 -> .20) ~ 2-5 %. Todos MUY por debajo de 30 %. 8 MT por linea (los otros 12 sin eventos).
CREATE TABLE #pat (pos INT NOT NULL PRIMARY KEY, p0 FLOAT NOT NULL, p1 FLOAT NOT NULL, wt INT NOT NULL, wc INT NOT NULL, wp INT NOT NULL);
INSERT #pat (pos, p0, p1, wt, wc, wp) VALUES (2, .20, .40, 50, 30, 20), (5, .20, .40, 20, 50, 30), (9, .20, .40, 30, 20, 50), (13, .20, .40, 34, 33, 33),
                                              (4, .10, .20, 60, 20, 20), (8, .10, .20, 20, 60, 20), (16, .10, .20, 20, 20, 60), (19, .10, .20, 40, 40, 20);
-- Tramos en el alcance: una fila por MT, con su toma, su caja/nodo, su corriente (nominal de placa x 100; el MT no tiene corriente programada), su fp y su sonda
CREATE TABLE #mt (cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL PRIMARY KEY, equipo_id UNIQUEIDENTIFIER NOT NULL, toma_id UNIQUEIDENTIFIER NOT NULL, toma_num SMALLINT NOT NULL, caja VARCHAR(8) COLLATE DATABASE_DEFAULT NOT NULL,
                  disp VARCHAR(50) COLLATE DATABASE_DEFAULT NOT NULL, mac VARCHAR(12) COLLATE DATABASE_DEFAULT NULL, linea INT NOT NULL, pos INT NOT NULL, prog INT NULL, fp FLOAT NULL, rom VARCHAR(16) COLLATE DATABASE_DEFAULT NULL,
                  d DATETIME2(0) NOT NULL, h DATETIME2(0) NOT NULL);
INSERT #mt (cod, equipo_id, toma_id, toma_num, caja, disp, mac, linea, pos, prog, fp, rom, d, h)
SELECT e.codigo, e.equipo_id, t.toma_id, t.toma_num, c.codigo, dv.codigo, nd.mac, c.linea, TRY_CAST(RIGHT(e.codigo, 3) AS INT) - (c.linea - 1) * 20,
       ISNULL(i.corriente_motor_programada_ca, CAST(ROUND(mo.corriente_nominal_a * 100, 0) AS INT)), mo.factor_potencia,
       (SELECT TOP (1) s.rom FROM dbo.AsignacionSondaCero a JOIN dbo.Sondas s ON s.sonda_id = a.sonda_id WHERE a.equipo_id = e.equipo_id AND a.hasta IS NULL ORDER BY a.desde DESC),
       COALESCE(q.pd, l.desde), COALESCE(q.ph, l.hasta)
FROM dbo.TomaInversorHistorial th JOIN dbo.Tomas t ON t.toma_id = th.toma_id JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
JOIN dbo.Equipos e ON e.equipo_id = th.equipo_id AND e.codigo LIKE 'MT-%' JOIN dbo.Inversores i ON i.inversor_id = th.inversor_id JOIN dbo.Motores mo ON mo.motor_id = th.motor_id
JOIN dbo.AsignacionNodoCaja an ON an.caja_id = c.caja_id AND an.hasta IS NULL JOIN dbo.Nodos nd ON nd.nodo_id = an.nodo_id JOIN dbo.Dispositivos dv ON dv.dispositivo_id = nd.dispositivo_id
JOIN #lin l ON l.linea = c.linea CROSS JOIN (SELECT @pd AS pd, @ph AS ph) q
WHERE th.hasta IS NULL AND COALESCE(q.pd, l.desde) IS NOT NULL AND COALESCE(q.ph, l.hasta) IS NOT NULL AND (@s_lin = 'TODAS' OR c.linea = TRY_CAST(@s_lin AS INT)) AND (@s_mt = 'TODOS' OR e.codigo = @s_mt);
DELETE FROM #mt WHERE d IS NULL OR h IS NULL OR h <= d;   -- L1, L4 (sin datos) y L5, L6 (rango vacio): sin filas
IF @modo = 'cuenta' UPDATE #mt SET h = DATEADD(DAY, 2, d) WHERE DATEADD(DAY, 2, d) < h;   -- cuenta: 2 dias
CREATE TABLE #lv (cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL PRIMARY KEY, p0 FLOAT NOT NULL, p1 FLOAT NOT NULL, wt INT NOT NULL, wc INT NOT NULL, wp INT NOT NULL);
INSERT #lv SELECT m.cod, p.p0, p.p1, p.wt, p.wc, p.wp FROM #mt m JOIN #pat p ON p.pos = m.pos;
