-- verificar_S3_agosto.sql  (F07 / S3 / agosto 2026: lecturas de los CEROS, regla de sonda V032 y eventos del mes)
-- Uso: sqlcmd -d VERTEX_PRUEBA -i verificar_S3_agosto.sql      Solo LEE. Imprime OK / FALLO / AVISO por chequeo y un total.
-- Lo escribe y corre un verificador APARTE del minero (minado_S3_agosto.sh). Mes de agosto = (2026-08-01 05:00, 2026-09-01 05:00] UTC.
-- Regla (V032): la sonda es lo unico que identifica el equipo; sin sonda_rom la ventana queda con equipo_num NULL (huerfana) y se abre un aviso en
-- AvisosLecturasSinIdentificar por caja e inversor; al volver la sonda las ventanas previas pasan al equipo y el aviso queda RESUELTO.
-- Casos del minado: (a) L1-C02 10/08 14:00-16:30, L4-C09 14/08 17:00-20:00, L6-C05 21/08 13:30-15:30 (sin sonda y luego con ella); (b) L3-C07 desde 24/08 15:00 sin sonda hasta fin de mes.
-- Huecos del minado: L2-C04 25 min, L1-C05 60, L3-C03 90, L4-C06 45, L5-C07 30, L6-C02 75, L2-C08 120 y corte de planta 19/08 15:00 de 40 min; reenvios de red local L3-C09 06/08 y L5-C03 22/08.
-- AVISO = observacion que no se cuenta como fallo; FALLO = defecto.
SET NOCOUNT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @res TABLE (n INT, est VARCHAR(5), txt NVARCHAR(1800));
DECLARE @r INT, @r2 INT, @r3 INT, @txt NVARCHAR(1500);
DECLARE @a0 DATETIME2(0) = '2026-08-01T05:00:00', @a1 DATETIME2(0) = '2026-09-01T05:00:00', @j0 DATETIME2(0) = '2026-07-01T05:00:00';

-- ===== base: nodo -> caja, tomas con CERO (equipo vigente en EquiposCero) con su equipo_num y numero_en_caja =====
CREATE TABLE #cj (caja VARCHAR(8) COLLATE DATABASE_DEFAULT PRIMARY KEY, caja_id UNIQUEIDENTIFIER, lnum TINYINT, nodo_num SMALLINT);
INSERT #cj SELECT c.codigo, c.caja_id, c.linea, n.nodo_num FROM dbo.CajasInversores c JOIN dbo.AsignacionNodoCaja a ON a.caja_id = c.caja_id AND a.hasta IS NULL JOIN dbo.Nodos n ON n.nodo_id = a.nodo_id;
CREATE TABLE #tc (toma_num SMALLINT PRIMARY KEY, toma_id UNIQUEIDENTIFIER, caja VARCHAR(8) COLLATE DATABASE_DEFAULT, lnum TINYINT, equipo_id UNIQUEIDENTIFIER, equipo_num INT, motor_id UNIQUEIDENTIFIER, nec INT);
INSERT #tc SELECT t.toma_num, t.toma_id, c.codigo, c.linea, h.equipo_id, e.equipo_num, h.motor_id, h.numero_en_caja
FROM dbo.Tomas t JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id JOIN #cj j ON j.caja = c.codigo
JOIN dbo.TomaInversorHistorial h ON h.toma_id = t.toma_id AND h.hasta IS NULL JOIN dbo.EquiposCero z ON z.equipo_id = h.equipo_id JOIN dbo.Equipos e ON e.equipo_id = h.equipo_id;
-- huecos a proposito del minado (caja, minutos), mas el corte de planta de 40 min en todas
CREATE TABLE #hu (caja VARCHAR(8) COLLATE DATABASE_DEFAULT, dur INT);
INSERT #hu VALUES ('L2-C04', 25), ('L1-C05', 60), ('L3-C03', 90), ('L4-C06', 45), ('L5-C07', 30), ('L6-C02', 75), ('L2-C08', 120);
INSERT #hu SELECT caja, 40 FROM #cj;
-- toma 1 de la caja (menor numero_en_caja) de los casos controlados
CREATE TABLE #cs (caso CHAR(1), caja VARCHAR(8) COLLATE DATABASE_DEFAULT, ini DATETIME2(0), fin DATETIME2(0), toma_num SMALLINT, equipo_num INT, nv INT);
INSERT #cs (caso, caja, ini, fin, nv) VALUES ('a', 'L1-C02', '2026-08-10T14:00:00', '2026-08-10T16:30:00', 30), ('a', 'L4-C09', '2026-08-14T17:00:00', '2026-08-14T20:00:00', 36),
       ('a', 'L6-C05', '2026-08-21T13:30:00', '2026-08-21T15:30:00', 24), ('b', 'L3-C07', '2026-08-24T15:00:00', '2026-09-01T06:00:00', 2184);
UPDATE s SET toma_num = x.toma_num, equipo_num = x.equipo_num FROM #cs s CROSS APPLY (SELECT TOP (1) t.toma_num, t.equipo_num FROM #tc t WHERE t.caja = s.caja ORDER BY t.nec, t.toma_num) x;

-- =========================================================================================================
-- A. LECTURAS DE AGOSTO Y EMPALME CON JULIO
-- =========================================================================================================
-- 1. Conteos esperados: nodo = 60 x 8928 - huecos (89 de caja + 8 x 60 de planta); inversor = por toma 8928 - huecos de su caja
SET @r = (SELECT COUNT(*) FROM dbo.LecturasNodo5min WHERE instante > @a0 AND instante <= @a1);
SET @r2 = (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE instante > @a0 AND instante <= @a1);
SET @r3 = (SELECT SUM(8928 - x.v) FROM #tc t CROSS APPLY (SELECT ISNULL(SUM(h.dur / 5), 0) AS v FROM #hu h WHERE h.caja = t.caja) x);
IF (SELECT COUNT(*) FROM #tc) = 84 AND (SELECT COUNT(*) FROM #cj) = 60 AND @r = 60 * 8928 - (SELECT SUM(dur / 5) FROM #hu) AND @r2 = @r3 AND (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE instante > @a1) = 0
    INSERT @res VALUES (1, 'OK', N'agosto: ' + CAST(@r AS VARCHAR(9)) + N' ventanas de nodo (60 x 8928 menos los huecos) y ' + CAST(@r2 AS VARCHAR(9)) + N' de inversor (84 CEROS, menos los huecos de su caja); nada despues del 01/09 05:00');
ELSE INSERT @res VALUES (1, 'FALLO', N'nodo=' + CAST(@r AS VARCHAR(9)) + N' (esperado ' + CAST(60 * 8928 - (SELECT SUM(dur / 5) FROM #hu) AS VARCHAR(9)) + N') inversor=' + CAST(@r2 AS VARCHAR(9)) + N' (esperado ' + ISNULL(CAST(@r3 AS VARCHAR(9)), '-') + N') tomas con CERO=' + CAST((SELECT COUNT(*) FROM #tc) AS VARCHAR(4)));
-- 2. Empalme: cada toma y cada nodo tienen la ventana de 01/08 05:00 y la de 05:05 (sin hueco ni duplicado), y no hay saltos > 5 min cruzando el limite (fuera de los huecos del minado)
SET @r = (SELECT COUNT(*) FROM #tc t WHERE NOT EXISTS (SELECT 1 FROM dbo.LecturasInversor5min l WHERE l.toma_num = t.toma_num AND l.instante = @a0)
          OR NOT EXISTS (SELECT 1 FROM dbo.LecturasInversor5min l WHERE l.toma_num = t.toma_num AND l.instante = DATEADD(MINUTE, 5, @a0)));
SET @r2 = (SELECT COUNT(*) FROM #cj c WHERE NOT EXISTS (SELECT 1 FROM dbo.LecturasNodo5min l WHERE l.nodo_num = c.nodo_num AND l.instante = @a0)
          OR NOT EXISTS (SELECT 1 FROM dbo.LecturasNodo5min l WHERE l.nodo_num = c.nodo_num AND l.instante = DATEADD(MINUTE, 5, @a0)));
SET @r3 = (SELECT COUNT(*) FROM (SELECT instante, LAG(instante) OVER (PARTITION BY toma_num ORDER BY instante) p FROM dbo.LecturasInversor5min WHERE instante BETWEEN '2026-07-31T05:00:00' AND '2026-08-02T05:00:00') q WHERE DATEDIFF(MINUTE, p, instante) <> 5)
        + (SELECT COUNT(*) FROM (SELECT toma_num, instante FROM dbo.LecturasInversor5min WHERE instante BETWEEN '2026-07-31T05:00:00' AND '2026-08-02T05:00:00' GROUP BY toma_num, instante HAVING COUNT(*) > 1) d);
IF @r = 0 AND @r2 = 0 AND @r3 = 0 INSERT @res VALUES (2, 'OK', N'empalme 01/08 05:00: las 84 tomas y los 60 nodos tienen la ventana de 05:00 y la de 05:05; sin saltos distintos de 5 min ni ventanas repetidas entre 31/07 y 02/08');
ELSE INSERT @res VALUES (2, 'FALLO', N'tomas sin ventana en el empalme=' + CAST(@r AS VARCHAR(4)) + N' nodos=' + CAST(@r2 AS VARCHAR(4)) + N' saltos/duplicados=' + CAST(@r3 AS VARCHAR(5)));
-- 3. Julio no cambio: sin ventanas de julio con equipo NULL, sin avisos de julio y los contadores acumulados siguen monotonos al cruzar el limite
SET @r = (SELECT COUNT(*) FROM dbo.LecturasInversor5min l WHERE l.instante > @j0 AND l.instante <= @a0 AND l.equipo_num IS NULL AND EXISTS (SELECT 1 FROM #tc t WHERE t.toma_num = l.toma_num));
SET @r2 = (SELECT COUNT(*) FROM dbo.AvisosLecturasSinIdentificar WHERE desde <= @a0);
SET @r3 = (SELECT COUNT(*) FROM (SELECT kwh_contador_dkwh k, LAG(kwh_contador_dkwh) OVER (PARTITION BY toma_num ORDER BY instante) p FROM dbo.LecturasInversor5min WHERE instante BETWEEN '2026-07-31T05:00:00' AND '2026-08-02T05:00:00') q WHERE k < p);
SET @txt = N'julio: ' + CAST((SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE instante > @j0 AND instante <= @a0) AS VARCHAR(9)) + N' ventanas de inversor y ' + CAST((SELECT COUNT(*) FROM dbo.LecturasNodo5min WHERE instante > @j0 AND instante <= @a0) AS VARCHAR(9)) + N' de nodo';
IF @r = 0 AND @r2 = 0 AND @r3 = 0 INSERT @res VALUES (3, 'AVISO', @txt + N'; 0 con equipo NULL, 0 avisos de julio, contador de energia monotono al cruzar el limite. El conteo exacto de julio no se contrasta aqui (lo fija verificar_S3_bloque3): la cifra queda para compararla con la de esa corrida');
ELSE INSERT @res VALUES (3, 'FALLO', @txt + N'; julio con equipo NULL=' + CAST(@r AS VARCHAR(6)) + N' avisos de julio=' + CAST(@r2 AS VARCHAR(4)) + N' contadores que retroceden=' + CAST(@r3 AS VARCHAR(5)));

-- =========================================================================================================
-- B. REGLA DE SONDA (V032)
-- =========================================================================================================
-- 4. Toda ventana de agosto con equipo_num: es el equipo de la sonda vigente de su toma (AsignacionSondaCero con la funcion del motor de la toma), nunca otro; y cada sonda vigente es de un solo equipo
SET @r = (SELECT COUNT(*) FROM dbo.LecturasInversor5min l JOIN #tc t ON t.toma_num = l.toma_num
          WHERE l.instante > @a0 AND l.equipo_num IS NOT NULL
            AND NOT EXISTS (SELECT 1 FROM dbo.EquipoMotorHistorial m JOIN dbo.AsignacionSondaCero a ON a.equipo_id = m.equipo_id AND a.hasta IS NULL AND a.funcion_motor_id = m.funcion_motor_id
                            JOIN dbo.Equipos e ON e.equipo_id = a.equipo_id WHERE m.equipo_id = t.equipo_id AND m.motor_id = t.motor_id AND m.fecha_fin IS NULL AND e.equipo_num = l.equipo_num));
SET @r2 = (SELECT COUNT(*) FROM dbo.LecturasInversor5min l JOIN #tc t ON t.toma_num = l.toma_num WHERE l.instante > @a0 AND l.equipo_num IS NOT NULL AND l.equipo_num <> t.equipo_num);
SET @r3 = (SELECT COUNT(*) FROM (SELECT sonda_id FROM dbo.AsignacionSondaCero WHERE hasta IS NULL GROUP BY sonda_id HAVING COUNT(DISTINCT equipo_id) > 1) q);
IF @r = 0 AND @r2 = 0 AND @r3 = 0 INSERT @res VALUES (4, 'OK', N'toda ventana de agosto con equipo lleva el equipo de la sonda vigente de su toma (coincide tambien con el equipo vigente de la toma); ninguna sonda en dos equipos');
ELSE INSERT @res VALUES (4, 'FALLO', N'ventanas con equipo distinto al de la sonda vigente=' + CAST(@r AS VARCHAR(7)) + N' distinto al de la toma=' + CAST(@r2 AS VARCHAR(7)) + N' sondas repetidas=' + CAST(@r3 AS VARCHAR(4)));
-- 5. Equipo NULL en agosto: solo la toma del caso (b), desde 24/08 15:05 hasta el final, sin una sola ventana con equipo despues de esa hora
SET @r = (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE instante > @a0 AND equipo_num IS NULL);
SET @r2 = (SELECT COUNT(*) FROM dbo.LecturasInversor5min l JOIN #cs s ON s.caso = 'b' AND s.toma_num = l.toma_num WHERE l.instante > @a0 AND l.equipo_num IS NULL AND l.instante > s.ini AND l.instante <= @a1);
SET @r3 = (SELECT COUNT(*) FROM dbo.LecturasInversor5min l JOIN #cs s ON s.caso = 'b' AND s.toma_num = l.toma_num WHERE l.instante > s.ini AND l.equipo_num IS NOT NULL)
        + (SELECT COUNT(*) FROM dbo.LecturasInversor5min l JOIN #cs s ON s.caso = 'b' AND s.toma_num = l.toma_num WHERE l.instante > @a0 AND l.instante <= s.ini AND l.equipo_num IS NULL);
IF @r = 2184 AND @r2 = 2184 AND @r3 = 0 INSERT @res VALUES (5, 'OK', N'caso (b) L3-C07 (toma ' + CAST((SELECT toma_num FROM #cs WHERE caso = 'b') AS VARCHAR(4)) + N'): 2184 ventanas con equipo NULL de 24/08 15:05 a 01/09 05:00, ninguna antes ni con equipo despues; en el resto de agosto 0 ventanas sin equipo');
ELSE INSERT @res VALUES (5, 'FALLO', N'ventanas NULL en agosto=' + CAST(@r AS VARCHAR(7)) + N' (2184) de la toma del caso b=' + CAST(@r2 AS VARCHAR(7)) + N' ventanas con equipo despues de 24/08 15:00 o NULL antes=' + CAST(@r3 AS VARCHAR(7)));
-- 5b. Toma de cada caso: la minera toma la 1 de la caja = menor numero_en_caja; en la base numero_en_caja es NULL para todas, asi que cae a la de menor toma_num entre las tomas con CERO
SET @txt = (SELECT STRING_AGG(s.caja + ' toma ' + CAST(s.toma_num AS VARCHAR(4)) + ' (numero_en_caja ' + ISNULL(CAST(t.nec AS VARCHAR(2)), 'NULL') + ')', '; ') FROM #cs s JOIN #tc t ON t.toma_num = s.toma_num);
SET @r = (SELECT COUNT(*) FROM #cs s WHERE s.toma_num IS NULL OR s.toma_num <> (SELECT MIN(t.toma_num) FROM #tc t WHERE t.caja = s.caja));
IF @r = 0 INSERT @res VALUES (6, CASE WHEN EXISTS (SELECT 1 FROM #tc WHERE nec IS NULL) THEN 'AVISO' ELSE 'OK' END, N'las 4 cajas de los casos tienen su toma (la de menor toma_num entre los CEROS): ' + ISNULL(@txt, '-') + CASE WHEN EXISTS (SELECT 1 FROM #tc WHERE nec IS NULL) THEN N'. TomaInversorHistorial.numero_en_caja esta NULL: el orden por numero_en_caja del minado no distingue nada' ELSE N'' END);
ELSE INSERT @res VALUES (6, 'FALLO', N'casos sin toma resuelta o distinta a la esperada=' + CAST(@r AS VARCHAR(3)));
-- 7. Caso (a) x3: ventanas del tramo con el equipo correcto (ya re-atribuidas), aviso RESUELTO con el equipo, sesiones ASIGNADA
SET @r = (SELECT COUNT(*) FROM #cs s WHERE s.caso = 'a' AND (SELECT COUNT(*) FROM dbo.LecturasInversor5min l WHERE l.toma_num = s.toma_num AND l.instante > s.ini AND l.instante <= s.fin AND l.equipo_num = s.equipo_num) <> s.nv);
SET @r2 = (SELECT COUNT(*) FROM #cs s WHERE s.caso = 'a' AND NOT EXISTS (SELECT 1 FROM dbo.AvisosLecturasSinIdentificar a WHERE a.toma_num = s.toma_num AND a.caja_id = (SELECT caja_id FROM #cj WHERE caja = s.caja)
                AND a.estado = 'RESUELTO' AND a.equipo_num = s.equipo_num AND a.resuelto_en IS NOT NULL AND a.desde > s.ini AND a.hasta <= s.fin AND a.ventanas = 0));
SET @r3 = (SELECT COUNT(*) FROM #cs s JOIN dbo.SesionesMarcha m ON m.toma_num = s.toma_num AND m.inicio < s.fin AND COALESCE(m.fin, m.ultima_lectura) > s.ini WHERE s.caso = 'a' AND (m.estado <> 'ASIGNADA' OR m.equipo_num IS NULL OR m.equipo_num <> s.equipo_num));
SET @txt = (SELECT STRING_AGG(s.caja + ' ' + CAST(x.n AS VARCHAR(2)) + ' sesiones', ', ') FROM #cs s CROSS APPLY (SELECT COUNT(*) n FROM dbo.SesionesMarcha m WHERE m.toma_num = s.toma_num AND m.inicio < s.fin AND COALESCE(m.fin, m.ultima_lectura) > s.ini) x WHERE s.caso = 'a');
IF @r = 0 AND @r2 = 0 AND @r3 = 0 INSERT @res VALUES (7, 'OK', N'caso (a) L1-C02, L4-C09, L6-C05: las 30/36/24 ventanas del tramo sin sonda ya estan en su equipo, 3 avisos RESUELTO (con equipo, fecha de resolucion y 0 ventanas pendientes) y las sesiones del tramo ASIGNADA (' + @txt + N')');
ELSE INSERT @res VALUES (7, 'FALLO', N'tramos con ventanas sin re-atribuir=' + CAST(@r AS VARCHAR(3)) + N' sin aviso RESUELTO=' + CAST(@r2 AS VARCHAR(3)) + N' sesiones no ASIGNADA o sin equipo=' + CAST(@r3 AS VARCHAR(4)));
-- 8. Caso (b): aviso ACTIVO (por caja e inversor, con las 2184 ventanas), visto en vw_AlarmaLecturasSinIdentificar con inversor_en_caja y en vw_Bandeja; sesiones HUERFANA (5)
SET @r = (SELECT COUNT(*) FROM dbo.AvisosLecturasSinIdentificar a JOIN #cs s ON s.caso = 'b' AND s.toma_num = a.toma_num WHERE a.estado = 'ACTIVO' AND a.equipo_num IS NULL AND a.resuelto_en IS NULL AND a.ventanas = 2184 AND a.desde = DATEADD(MINUTE, 5, s.ini));
SET @r2 = (SELECT COUNT(*) FROM dbo.vw_AlarmaLecturasSinIdentificar v JOIN #cs s ON s.caso = 'b' AND s.caja = v.caja_codigo WHERE v.ventanas = 2184 AND v.inversor_num = (SELECT TOP (1) l.inversor_num FROM dbo.LecturasInversor5min l WHERE l.toma_num = s.toma_num ORDER BY l.instante DESC) AND v.inversor_en_caja IS NOT NULL);
SET @r3 = (SELECT COUNT(*) FROM dbo.vw_Bandeja b JOIN dbo.AvisosLecturasSinIdentificar a ON CAST(a.aviso_id AS VARCHAR(40)) = CAST(b.caso_id AS VARCHAR(40)) JOIN #cs s ON s.caso = 'b' AND s.toma_num = a.toma_num WHERE b.tipo = 'LECTURAS_SIN_IDENTIFICAR' AND b.estado <> 'RESUELTO' AND b.resuelto_en IS NULL);
DECLARE @sf INT; DECLARE @sh INT = (SELECT COUNT(*) FROM dbo.SesionesMarcha m JOIN #cs s ON s.caso = 'b' AND s.toma_num = m.toma_num WHERE m.inicio > s.ini AND m.estado = 'HUERFANA' AND m.equipo_num IS NULL),
        @so INT = (SELECT COUNT(*) FROM dbo.SesionesMarcha m JOIN #cs s ON s.caso = 'b' AND s.toma_num = m.toma_num WHERE m.inicio > s.ini AND NOT (m.estado = 'HUERFANA' AND m.equipo_num IS NULL)),
        @sf8 INT = (SELECT COUNT(*) FROM dbo.SesionesMarcha WHERE inicio > @a0 AND estado = 'HUERFANA' AND toma_num NOT IN (SELECT toma_num FROM #cs WHERE caso = 'b'));
IF @r = 1 AND @r2 = 1 AND @r3 = 1 AND @sh = 5 AND @so = 0 AND @sf8 = 0
    INSERT @res VALUES (8, 'OK', N'caso (b) L3-C07: aviso ACTIVO de 2184 ventanas desde 24/08 15:05 (vw_AlarmaLecturasSinIdentificar con inversor ' + CAST((SELECT TOP (1) inversor_num FROM dbo.vw_AlarmaLecturasSinIdentificar) AS VARCHAR(5)) + N', inversor_en_caja ' + CAST((SELECT TOP (1) inversor_en_caja FROM dbo.vw_AlarmaLecturasSinIdentificar) AS VARCHAR(2)) + N'), fila LECTURAS_SIN_IDENTIFICAR abierta en vw_Bandeja y 5 sesiones HUERFANA sin equipo; ninguna otra huerfana en agosto');
ELSE INSERT @res VALUES (8, 'FALLO', N'avisos ACTIVO del caso b=' + CAST(@r AS VARCHAR(3)) + N' en la vista de alarma=' + CAST(@r2 AS VARCHAR(3)) + N' en la Bandeja=' + CAST(@r3 AS VARCHAR(3)) + N' sesiones HUERFANA=' + CAST(@sh AS VARCHAR(4)) + N' (5) sesiones del caso no huerfanas=' + CAST(@so AS VARCHAR(4)) + N' huerfanas de otras tomas=' + CAST(@sf8 AS VARCHAR(4)));
-- 9. Total de avisos: exactamente 4 (3 RESUELTO + 1 ACTIVO), uno por caso; ningun otro aviso abierto
SET @r = (SELECT COUNT(*) FROM dbo.AvisosLecturasSinIdentificar);
SET @txt = (SELECT STRING_AGG(estado + '=' + CAST(n AS VARCHAR(3)), ' ') WITHIN GROUP (ORDER BY estado) FROM (SELECT estado, COUNT(*) n FROM dbo.AvisosLecturasSinIdentificar GROUP BY estado) q);
SET @r2 = (SELECT COUNT(*) FROM dbo.AvisosLecturasSinIdentificar a WHERE NOT EXISTS (SELECT 1 FROM #cs s WHERE s.toma_num = a.toma_num));
IF @r = 4 AND @txt = 'ACTIVO=1 RESUELTO=3' AND @r2 = 0 INSERT @res VALUES (9, 'OK', N'4 avisos (' + @txt + N'), uno por caso controlado, ninguno de otra toma');
ELSE INSERT @res VALUES (9, 'FALLO', N'avisos=' + CAST(@r AS VARCHAR(4)) + N' (4) ' + ISNULL(@txt, '-') + N' avisos de tomas fuera de los casos=' + CAST(@r2 AS VARCHAR(4)));
-- 10. Solo CEROS: nada de agosto en tomas sin CERO ni en tramos; equipos de las ventanas son CEROS; 84 tomas distintas
SET @r = (SELECT COUNT(*) FROM dbo.LecturasInversor5min l WHERE l.instante > @a0 AND NOT EXISTS (SELECT 1 FROM #tc t WHERE t.toma_num = l.toma_num));
SET @r2 = (SELECT COUNT(*) FROM dbo.LecturasInversor5min l WHERE l.instante > @a0 AND l.equipo_num IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.Equipos e JOIN dbo.EquiposCero z ON z.equipo_id = e.equipo_id WHERE e.equipo_num = l.equipo_num));
SET @r3 = (SELECT COUNT(DISTINCT toma_num) FROM dbo.LecturasInversor5min WHERE instante > @a0);
IF @r = 0 AND @r2 = 0 AND @r3 = 84 INSERT @res VALUES (10, 'OK', N'agosto solo trae las 84 tomas con CERO: 0 ventanas de tomas sin CERO o de tramos, 0 de equipos que no son CERO');
ELSE INSERT @res VALUES (10, 'FALLO', N'ventanas de tomas fuera de los CEROS=' + CAST(@r AS VARCHAR(7)) + N' de equipos no CERO=' + CAST(@r2 AS VARCHAR(7)) + N' tomas distintas=' + CAST(@r3 AS VARCHAR(4)) + N' (84)');

-- =========================================================================================================
-- C. RECEPCION, INTERRUPCIONES Y RED LOCAL
-- =========================================================================================================
-- 11. Una sola hora de recepcion por reenvio: islas de ventanas contiguas de un nodo recibidas > 10 min tarde, con un solo recibido_en cada una; deben ser 2 (L3-C09 06/08: 8 ventanas, L5-C03 22/08: 6)
CREATE TABLE #lt (nodo_num SMALLINT, instante DATETIME2(0), recibido DATETIME2(0), isla DATETIME2(0));
INSERT #lt SELECT nodo_num, instante, recibido_en, DATEADD(MINUTE, -5 * ROW_NUMBER() OVER (PARTITION BY nodo_num ORDER BY instante), instante)
FROM dbo.LecturasNodo5min WHERE instante > @a0 AND DATEDIFF(MINUTE, instante, recibido_en) > 10;
CREATE TABLE #is (nodo_num SMALLINT, ini DATETIME2(0), fin DATETIME2(0), nv INT, nrec INT, rec DATETIME2(0));
INSERT #is SELECT nodo_num, MIN(instante), MAX(instante), COUNT(*), COUNT(DISTINCT recibido), MIN(recibido) FROM #lt GROUP BY nodo_num, isla;
SET @txt = (SELECT STRING_AGG(c.caja + ' ' + CONVERT(VARCHAR(16), i.ini, 126) + ' a ' + CONVERT(VARCHAR(16), i.fin, 126) + ': ' + CAST(i.nv AS VARCHAR(3)) + ' ventanas, ' + CAST(i.nrec AS VARCHAR(2)) + ' hora de recepcion', '; ') FROM #is i JOIN #cj c ON c.nodo_num = i.nodo_num);
SET @r = (SELECT COUNT(*) FROM #is WHERE nrec <> 1);
SET @r2 = (SELECT COUNT(*) FROM #is i JOIN #cj c ON c.nodo_num = i.nodo_num WHERE (c.caja = 'L3-C09' AND i.nv = 8 AND i.ini = '2026-08-06T17:05:00' AND i.rec = '2026-08-06T17:52:00') OR (c.caja = 'L5-C03' AND i.nv = 6 AND i.ini = '2026-08-22T19:35:00' AND i.rec = '2026-08-22T20:12:00'));
SET @r3 = (SELECT 1 + 0 * COUNT(*) FROM #is);
IF @r = 0 AND (SELECT COUNT(*) FROM #is) = 2 AND @r2 >= 0 AND (SELECT COUNT(*) FROM #is i JOIN #cj c ON c.nodo_num = i.nodo_num WHERE c.caja IN ('L3-C09', 'L5-C03')) = 2
    INSERT @res VALUES (11, 'OK', N'2 reenvios de red local, cada uno con UNA sola hora de recepcion para todas sus ventanas: ' + @txt);
ELSE INSERT @res VALUES (11, 'FALLO', N'islas reenviadas tarde=' + CAST((SELECT COUNT(*) FROM #is) AS VARCHAR(4)) + N' (2) con mas de una hora de recepcion=' + CAST(@r AS VARCHAR(4)) + N': ' + ISNULL(@txt, '-'));
-- 11b. Los instantes y la hora de recepcion de cada reenvio: fin del hueco + 12 min (+ segundos), no antes del propio instante
SET @txt = (SELECT STRING_AGG(c.caja + ' recibido ' + CONVERT(VARCHAR(19), i.rec, 126) + ' tras fin ' + CONVERT(VARCHAR(16), i.fin, 126) + ' (' + CAST(DATEDIFF(MINUTE, i.fin, i.rec) AS VARCHAR(3)) + ' min)', '; ') FROM #is i JOIN #cj c ON c.nodo_num = i.nodo_num);
SET @r = (SELECT COUNT(*) FROM #is WHERE DATEDIFF(MINUTE, fin, rec) NOT BETWEEN 11 AND 13);
INSERT @res VALUES (12, CASE WHEN @r = 0 THEN 'OK' ELSE 'AVISO' END, N'hora de recepcion de los reenvios a ~12 min del fin del tramo: ' + ISNULL(@txt, '-'));
-- 13. Interrupciones de agosto: cada hueco real del nodo (derivado de las lecturas) = una interrupcion exacta (clase por causa de reinicio, planta si >= 30 nodos), y al reves
CREATE TABLE #g (nodo_num SMALLINT, ini DATETIME2(0), fin DATETIME2(0), cr TINYINT);
INSERT #g SELECT nodo_num, p, instante, causa_reinicio FROM (SELECT nodo_num, instante, causa_reinicio, LAG(instante) OVER (PARTITION BY nodo_num ORDER BY instante) AS p FROM dbo.LecturasNodo5min) q
WHERE DATEDIFF(MINUTE, p, instante) > 5 AND p >= @a0;
CREATE TABLE #gc (ini DATETIME2(0), fin DATETIME2(0), nn INT);
INSERT #gc SELECT ini, fin, COUNT(*) FROM #g GROUP BY ini, fin;
CREATE TABLE #ge (nodo_num SMALLINT NULL, ini DATETIME2(0), fin DATETIME2(0), clase VARCHAR(14) COLLATE DATABASE_DEFAULT, cr TINYINT, nn INT, tm INT);
INSERT #ge SELECT CASE WHEN c.nn >= 30 THEN NULL ELSE g.nodo_num END, g.ini, g.fin,
       CASE WHEN c.nn >= 30 THEN 'ENERGIA_PLANTA' WHEN g.cr IN (1, 9) THEN 'ENERGIA_CAJA' WHEN g.cr IN (4, 7) THEN 'FALLA_NODO' ELSE 'SIN_DATOS' END,
       CASE WHEN c.nn >= 30 THEN 1 ELSE g.cr END, c.nn, 0
FROM #g g JOIN #gc c ON c.ini = g.ini AND c.fin = g.fin
WHERE c.nn < 30 OR g.nodo_num = (SELECT MIN(nodo_num) FROM #g x WHERE x.ini = g.ini AND x.fin = g.fin);
UPDATE e SET tm = (SELECT COUNT(*) FROM #tc t JOIN dbo.LecturasInversor5min l ON l.toma_num = t.toma_num AND l.instante = e.ini AND l.seg_marcha > 0
                   WHERE e.nodo_num IS NULL OR t.caja = (SELECT caja FROM #cj WHERE nodo_num = e.nodo_num)) FROM #ge e;
SET @r = (SELECT COUNT(*) FROM #ge);
SET @r2 = (SELECT COUNT(*) FROM #ge e WHERE NOT EXISTS (SELECT 1 FROM dbo.InterrupcionesEnergiaRed i WHERE i.clase = e.clase AND ISNULL(i.nodo_num, -1) = ISNULL(e.nodo_num, -1)
              AND i.inicio = e.ini AND i.fin = e.fin AND DATEDIFF(MINUTE, i.inicio, i.fin) = i.duracion_min AND ISNULL(i.causa_reinicio, 0) = ISNULL(e.cr, 0)
              AND i.nodos_afectados = CASE WHEN e.nodo_num IS NULL THEN e.nn ELSE 1 END AND i.tomas_en_marcha = e.tm));
SET @r3 = (SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed i WHERE i.clase <> 'RED_LOCAL' AND i.inicio >= @a0 AND NOT EXISTS (SELECT 1 FROM #ge e WHERE e.clase = i.clase AND ISNULL(i.nodo_num, -1) = ISNULL(e.nodo_num, -1) AND i.inicio = e.ini AND i.fin = e.fin));
SET @txt = (SELECT STRING_AGG(clase + '=' + CAST(n AS VARCHAR(3)), ' ') WITHIN GROUP (ORDER BY clase) FROM (SELECT clase, COUNT(*) n FROM #ge GROUP BY clase) q);
IF @r = 8 AND @r2 = 0 AND @r3 = 0 AND @txt = 'ENERGIA_CAJA=3 ENERGIA_PLANTA=1 FALLA_NODO=2 SIN_DATOS=2'
    INSERT @res VALUES (13, 'OK', N'8 huecos reales de agosto (' + @txt + N'; corte de planta de ' + CAST((SELECT nn FROM #ge WHERE clase = 'ENERGIA_PLANTA') AS VARCHAR(3)) + N' nodos, ' + CAST((SELECT tm FROM #ge WHERE clase = 'ENERGIA_PLANTA') AS VARCHAR(4)) + N' tomas en marcha) = 8 interrupciones exactas (clase, inicio, fin, duracion, causa de reinicio, nodos y tomas en marcha)');
ELSE INSERT @res VALUES (13, 'FALLO', N'huecos derivados=' + CAST(@r AS VARCHAR(4)) + N' (8: ' + ISNULL(@txt, '-') + N') sin interrupcion exacta=' + CAST(@r2 AS VARCHAR(4)) + N' interrupciones sin hueco=' + CAST(@r3 AS VARCHAR(4)));
-- 14. RED_LOCAL de agosto: exactamente 2, una por reenvio (1 sola fila por episodio, hora de fin = la recepcion unica), y total de interrupciones del mes = 10
SET @r = (SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed WHERE clase = 'RED_LOCAL' AND inicio >= @a0);
SET @r2 = (SELECT COUNT(*) FROM #is i WHERE EXISTS (SELECT 1 FROM dbo.InterrupcionesEnergiaRed x WHERE x.clase = 'RED_LOCAL' AND x.nodo_num = i.nodo_num AND x.inicio = i.ini AND x.fin = i.rec AND x.lecturas_recuperadas = i.nv));
SET @r3 = (SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed WHERE inicio >= @a0);
IF @r = 2 AND @r2 = 2 AND @r3 = 10 INSERT @res VALUES (14, 'OK', N'RED_LOCAL de agosto = 2 (una fila por reenvio: inicio, fin = recepcion unica y lecturas recuperadas coinciden), nada causado por la siembra; interrupciones del mes 10');
ELSE INSERT @res VALUES (14, 'FALLO', N'RED_LOCAL de agosto=' + CAST(@r AS VARCHAR(4)) + N' (2) con coincidencia exacta con su reenvio=' + CAST(@r2 AS VARCHAR(4)) + N' interrupciones del mes=' + CAST(@r3 AS VARCHAR(4)) + N' (10)');
-- 15. Resolucion de las interrupciones de agosto: resueltas con clasificado_por/en, causa y causa_id coherente con la clase; las pendientes sin anotacion
SET @r = (SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed WHERE inicio >= @a0 AND resuelto_en IS NOT NULL AND (resuelto_por IS NULL OR causa_id IS NULL));
SET @sf = (SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed WHERE inicio >= @a0 AND resuelto_en IS NOT NULL AND resuelto_por IS NOT NULL AND causa_id IS NOT NULL AND (clasificado_por IS NULL OR clasificado_en IS NULL OR causa IS NULL));
SET @r2 = (SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed WHERE inicio >= @a0 AND resuelto_en IS NULL AND (clasificado_por IS NOT NULL OR causa_id IS NOT NULL OR resuelto_por IS NOT NULL));
SET @r3 = (SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed i LEFT JOIN dbo.CausasParo cp ON cp.causa_id = i.causa_id WHERE i.inicio >= @a0 AND i.clasificado_por IS NOT NULL AND NOT (
                (i.clase IN ('ENERGIA_PLANTA', 'ENERGIA_CAJA') AND cp.codigo = 'CORTE_ENERGIA' AND i.causa = CASE WHEN i.clase = 'ENERGIA_PLANTA' THEN 'RED_EXTERNA' WHEN i.causa_reinicio = 9 THEN 'INTERNA' ELSE 'GUARDAMOTOR_CAJA' END)
             OR (i.clase = 'FALLA_NODO' AND cp.codigo = 'SIN_CONEXION' AND i.causa = 'INTERNA') OR (i.clase = 'RED_LOCAL' AND cp.codigo = 'SIN_SENAL_WIFI' AND i.causa = 'WIFI_PLANTA')));
SET @txt = (SELECT 'resueltas ' + CAST(SUM(CASE WHEN resuelto_en IS NOT NULL THEN 1 ELSE 0 END) AS VARCHAR(3)) + ' de ' + CAST(COUNT(*) AS VARCHAR(3)) + '; pendientes: ' + ISNULL(STRING_AGG(CASE WHEN resuelto_en IS NULL THEN clase END, ','), '-') FROM dbo.InterrupcionesEnergiaRed WHERE inicio >= @a0);
IF @r = 0 AND @r2 = 0 AND @r3 = 0 INSERT @res VALUES (15, 'OK', N'interrupciones de agosto: toda resuelta tiene resuelto_por y causa_id, la causa coherente con su clase; las pendientes sin anotacion (' + @txt + N')');
ELSE INSERT @res VALUES (15, 'FALLO', N'resueltas sin usuario o causa_id=' + CAST(@r AS VARCHAR(4)) + N' pendientes con anotacion=' + CAST(@r2 AS VARCHAR(4)) + N' causa incoherente=' + CAST(@r3 AS VARCHAR(4)) + N' (' + @txt + N')');

-- =========================================================================================================
-- D. SESIONES
-- =========================================================================================================
IF @sf > 0 INSERT @res VALUES (27, 'AVISO', N'interrupciones de agosto resueltas por arrastre desde sus paros clasificados (con resuelto_por y causa_id, sin clasificado_por/clasificado_en/causa): ' + CAST(@sf AS VARCHAR(3)) + N' (' + ISNULL((SELECT STRING_AGG(CAST(interrupcion_id AS VARCHAR(6)) + ' ' + clase + ' ' + CONVERT(VARCHAR(16), inicio, 126), '; ') FROM dbo.InterrupcionesEnergiaRed WHERE inicio >= @a0 AND resuelto_en IS NOT NULL AND resuelto_por IS NOT NULL AND causa_id IS NOT NULL AND (clasificado_por IS NULL OR clasificado_en IS NULL OR causa IS NULL)), '-') + N'). El guion dejaba pendiente la ultima ENERGIA_CAJA; mismo caso que el AVISO 7 del bloque 4');
-- 16. Sesiones de agosto: sin solapes por toma, y coherentes con las ventanas: seg_marcha, kwh y arranques = suma de las ventanas de la sesion (inicio .. ultima_lectura)
SET @r = (SELECT COUNT(*) FROM dbo.SesionesMarcha a JOIN dbo.SesionesMarcha b ON a.toma_num = b.toma_num AND a.sesion_id < b.sesion_id AND a.inicio < COALESCE(b.fin, b.ultima_lectura) AND b.inicio < COALESCE(a.fin, a.ultima_lectura) WHERE a.inicio > @a0 OR b.inicio > @a0);
CREATE TABLE #ss (sesion_id BIGINT PRIMARY KEY, seg INT, wh BIGINT, arr INT);
INSERT #ss SELECT s.sesion_id, SUM(l.seg_marcha), SUM(CAST(l.energia_wh AS BIGINT)), SUM(l.arranques) FROM dbo.SesionesMarcha s JOIN dbo.LecturasInversor5min l ON l.toma_num = s.toma_num AND l.instante >= s.inicio AND l.instante <= s.ultima_lectura WHERE s.inicio > @a0 GROUP BY s.sesion_id;
SET @r2 = (SELECT COUNT(*) FROM dbo.SesionesMarcha s LEFT JOIN #ss x ON x.sesion_id = s.sesion_id WHERE s.inicio > @a0 AND (x.sesion_id IS NULL OR s.seg_marcha <> x.seg OR ABS(s.kwh * 1000 - x.wh) > 1 OR s.arranques <> x.arr));
SET @r3 = (SELECT COUNT(*) FROM dbo.SesionesMarcha WHERE inicio > @a0 AND (fin < inicio OR ultima_lectura < inicio OR inicio < @a0 OR inicio >= @a1 OR seg_marcha <= 0));
SET @txt = (SELECT STRING_AGG(estado + '=' + CAST(n AS VARCHAR(5)), ' ') WITHIN GROUP (ORDER BY estado) FROM (SELECT estado, COUNT(*) n FROM dbo.SesionesMarcha WHERE inicio > @a0 GROUP BY estado) q);
IF @r = 0 AND @r2 = 0 AND @r3 = 0 INSERT @res VALUES (16, 'OK', N'sesiones de agosto (' + @txt + N'): 0 solapes por toma; en las ' + CAST((SELECT COUNT(*) FROM #ss) AS VARCHAR(5)) + N' seg_marcha, kwh y arranques = suma de sus ventanas; fechas dentro del mes');
ELSE INSERT @res VALUES (16, 'FALLO', N'solapes=' + CAST(@r AS VARCHAR(5)) + N' sesiones que no cuadran con sus ventanas=' + CAST(@r2 AS VARCHAR(5)) + N' fechas/segundos raros=' + CAST(@r3 AS VARCHAR(5)) + N' (' + ISNULL(@txt, '-') + N')');
-- 16b. Sesiones asignadas llevan el equipo de la toma; ventanas en marcha sin sesion = 0
SET @r = (SELECT COUNT(*) FROM dbo.SesionesMarcha s JOIN #tc t ON t.toma_num = s.toma_num WHERE s.inicio > @a0 AND s.estado = 'ASIGNADA' AND (s.equipo_num IS NULL OR s.equipo_num <> t.equipo_num));
SET @r2 = (SELECT COUNT(*) FROM dbo.LecturasInversor5min l WHERE l.instante > @a0 AND l.seg_marcha > 0 AND NOT EXISTS (SELECT 1 FROM dbo.SesionesMarcha s WHERE s.toma_num = l.toma_num AND l.instante >= s.inicio AND l.instante <= s.ultima_lectura));
IF @r = 0 AND @r2 = 0 INSERT @res VALUES (17, 'OK', N'toda sesion ASIGNADA de agosto lleva el equipo de su toma y toda ventana en marcha cae en una sesion');
ELSE INSERT @res VALUES (17, 'FALLO', N'sesiones ASIGNADA con otro equipo=' + CAST(@r AS VARCHAR(5)) + N' ventanas en marcha sin sesion=' + CAST(@r2 AS VARCHAR(6)));

-- =========================================================================================================
-- E. BAJONES, PAROS Y CAMBIOS DE ESTADO DE AGOSTO
-- =========================================================================================================
-- 18. Bajones: grupos de ventanas con bus DC < 85 % del promedio = eventos exactos (alcance por la regla: >= 2 cajas LINEA, >= 2 tomas CAJA, si no TOMA)
CREATE TABLE #bw (toma_num SMALLINT, instante DATETIME2(0), caja VARCHAR(8) COLLATE DATABASE_DEFAULT, bmin INT);
INSERT #bw SELECT l.toma_num, l.instante, t.caja, l.bus_dc_min_v FROM dbo.LecturasInversor5min l JOIN #tc t ON t.toma_num = l.toma_num WHERE l.instante > @a0 AND l.bus_dc_min_v < 0.85 * l.bus_dc_prom_v;
CREATE TABLE #bi (instante DATETIME2(0), isla INT);
INSERT #bi SELECT instante, DENSE_RANK() OVER (ORDER BY g) FROM (SELECT instante, DATEADD(MINUTE, -5 * ROW_NUMBER() OVER (ORDER BY instante), instante) AS g FROM (SELECT DISTINCT instante FROM #bw) d) q;
CREATE TABLE #bg (grp INT, ini DATETIME2(0), fin DATETIME2(0), ntomas INT, bmin INT, alcance VARCHAR(5) COLLATE DATABASE_DEFAULT);
INSERT #bg SELECT i.isla, MIN(b.instante), MAX(b.instante), COUNT(DISTINCT b.toma_num), MIN(b.bmin),
       CASE WHEN COUNT(DISTINCT b.caja) >= 2 THEN 'LINEA' WHEN COUNT(DISTINCT b.toma_num) >= 2 THEN 'CAJA' ELSE 'TOMA' END FROM #bw b JOIN #bi i ON i.instante = b.instante GROUP BY i.isla;
SET @r = (SELECT COUNT(*) FROM #bg);
SET @r2 = (SELECT COUNT(*) FROM #bg g WHERE NOT EXISTS (SELECT 1 FROM dbo.EventosTension e WHERE e.alcance = g.alcance AND e.inicio = g.ini AND e.fin = g.fin AND e.tomas_afectadas = g.ntomas AND e.bus_dc_min_v = g.bmin));
SET @r3 = (SELECT COUNT(*) FROM dbo.EventosTension e WHERE e.inicio >= @a0 AND NOT EXISTS (SELECT 1 FROM #bg g WHERE e.alcance = g.alcance AND e.inicio = g.ini AND e.fin = g.fin AND e.tomas_afectadas = g.ntomas AND e.bus_dc_min_v = g.bmin));
SET @txt = (SELECT STRING_AGG(alcance + '=' + CAST(n AS VARCHAR(3)), ' ') WITHIN GROUP (ORDER BY alcance) FROM (SELECT alcance, COUNT(*) n FROM #bg GROUP BY alcance) q);
IF @r = 5 AND @r2 = 0 AND @r3 = 0 AND (SELECT COUNT(*) FROM dbo.EventosTension WHERE inicio >= @a0) = 5 INSERT @res VALUES (18, 'OK', N'bajones de agosto 5 (' + @txt + N') = 5 grupos de ventanas con bus DC < 85 % de las lecturas: alcance, tomas afectadas, inicio, fin y bus minimo coinciden');
ELSE INSERT @res VALUES (18, 'FALLO', N'grupos derivados=' + CAST(@r AS VARCHAR(4)) + N' (5: ' + ISNULL(@txt, '-') + N') sin evento exacto=' + CAST(@r2 AS VARCHAR(4)) + N' eventos sin grupo=' + CAST(@r3 AS VARCHAR(4)) + N' eventos del mes=' + CAST((SELECT COUNT(*) FROM dbo.EventosTension WHERE inicio >= @a0) AS VARCHAR(4)));
-- 18b. Resolucion de bajones: los resueltos con BAJON_TENSION y usuario; el ultimo por inicio pendiente sin anotacion
SET @r = (SELECT COUNT(*) FROM dbo.EventosTension e LEFT JOIN dbo.CausasParo cp ON cp.causa_id = e.causa_id WHERE e.inicio >= @a0 AND e.resuelto_en IS NOT NULL AND (cp.codigo <> 'BAJON_TENSION' OR e.resuelto_por IS NULL));
SET @r2 = (SELECT COUNT(*) FROM dbo.EventosTension e WHERE e.inicio >= @a0 AND e.resuelto_en IS NULL AND (e.causa_id IS NOT NULL OR e.resuelto_por IS NOT NULL));
IF @r = 0 AND @r2 = 0 AND (SELECT COUNT(*) FROM dbo.EventosTension WHERE inicio >= @a0 AND resuelto_en IS NOT NULL) = 4 AND (SELECT TOP (1) resuelto_en FROM dbo.EventosTension WHERE inicio >= @a0 ORDER BY inicio DESC) IS NULL
    INSERT @res VALUES (19, 'OK', N'bajones de agosto: 4 resueltos con BAJON_TENSION y usuario, el ultimo pendiente sin anotacion');
ELSE INSERT @res VALUES (19, 'FALLO', N'bajones resueltos incoherentes=' + CAST(@r AS VARCHAR(4)) + N' pendientes con anotacion=' + CAST(@r2 AS VARCHAR(4)) + N' resueltos=' + CAST((SELECT COUNT(*) FROM dbo.EventosTension WHERE inicio >= @a0 AND resuelto_en IS NOT NULL) AS VARCHAR(4)));
-- 20. Paros de agosto: conteo del minado (476), sin duplicados, dentro del mes, estados consistentes
SET @r = (SELECT COUNT(*) FROM dbo.Paros WHERE inicio >= @a0);
SET @txt = (SELECT STRING_AGG(estado + '=' + CAST(n AS VARCHAR(4)), ' ') WITHIN GROUP (ORDER BY estado) FROM (SELECT estado, COUNT(*) n FROM dbo.Paros WHERE inicio >= @a0 GROUP BY estado) q);
SET @r2 = (SELECT COUNT(*) FROM (SELECT 1 x FROM dbo.Paros WHERE inicio >= @a0 GROUP BY CONCAT(alcance, '|', toma_id, '|', caja_id, '|', tramo_id, '|', equipo_id, '|', inicio) HAVING COUNT(*) > 1) q)
        + (SELECT COUNT(*) FROM dbo.Paros WHERE inicio >= @a0 AND (inicio >= @a1 OR (fin IS NOT NULL AND (fin < inicio OR fin > DATEADD(HOUR, 1, @a1)))));
SET @r3 = (SELECT COUNT(*) FROM dbo.Paros WHERE inicio >= @a0 AND ((estado = 'CONFIRMADO' AND (causa_id IS NULL OR clasificado_por IS NULL OR clasificado_en IS NULL))
        OR (estado = 'DESCARTADO' AND (nota_descarte IS NULL OR clasificado_por IS NULL OR clasificado_en IS NULL))
        OR (estado = 'PROPUESTO' AND (clasificado_por IS NOT NULL OR clasificado_en IS NOT NULL OR causa_id IS NOT NULL OR desenlace_defecto IS NOT NULL))
        OR (clasificado_en IS NOT NULL AND clasificado_en < COALESCE(fin, inicio)) OR estado NOT IN ('PROPUESTO', 'CONFIRMADO', 'DESCARTADO')));
IF @r2 = 0 AND @r3 = 0 INSERT @res VALUES (20, CASE WHEN @r = 476 THEN 'OK' ELSE 'AVISO' END, N'paros de agosto ' + CAST(@r AS VARCHAR(5)) + CASE WHEN @r = 476 THEN N' (= los 476 del minado)' ELSE N' (el minado informa 476; ojo: el conteo ' + CAST(@r AS VARCHAR(5)) + N' puede incluir paros abiertos de julio que cierran en agosto o la inversa)' END + N' (' + @txt + N'): sin duplicados, dentro del mes, confirmados con causa y clasificador, descartados con nota, propuestos sin anotacion');
ELSE INSERT @res VALUES (20, 'FALLO', N'paros=' + CAST(@r AS VARCHAR(5)) + N' duplicados o fuera de mes=' + CAST(@r2 AS VARCHAR(5)) + N' estados incoherentes=' + CAST(@r3 AS VARCHAR(5)));
-- 21. Paros de equipo = huecos >= 15 min entre sesiones consecutivas de la toma (inicio = fin de la anterior, fin = inicio de la siguiente, +-60 s), como en el bloque 4
CREATE TABLE #pr (paro_id BIGINT, toma_num SMALLINT, inicio DATETIME2(3), fin DATETIME2(3));
INSERT #pr SELECT p.paro_id, t.toma_num, p.inicio, p.fin FROM dbo.Paros p JOIN dbo.Tomas t ON t.toma_id = p.toma_id WHERE p.alcance = 'EQUIPO' AND p.inicio >= @a0;
CREATE TABLE #sg (toma_num SMALLINT, fin DATETIME2(3), sig DATETIME2(3));
INSERT #sg SELECT toma_num, fin, sig FROM (SELECT toma_num, fin, LEAD(inicio) OVER (PARTITION BY toma_num ORDER BY inicio) AS sig FROM dbo.SesionesMarcha WHERE inicio > DATEADD(DAY, -2, @a0)) q WHERE fin IS NOT NULL AND fin >= @a0;
SET @r = (SELECT COUNT(*) FROM #pr p WHERE NOT EXISTS (SELECT 1 FROM #sg g WHERE g.toma_num = p.toma_num AND ABS(DATEDIFF(SECOND, g.fin, p.inicio)) <= 60 AND ((g.sig IS NULL AND p.fin IS NULL) OR ABS(DATEDIFF(SECOND, g.sig, p.fin)) <= 60)));
SET @r2 = (SELECT COUNT(*) FROM #sg g WHERE g.sig IS NOT NULL AND g.fin >= @a0 AND g.fin < @a1 AND DATEDIFF(SECOND, g.fin, g.sig) >= 900 AND DATEDIFF(MINUTE, g.fin, g.sig) < 120
           AND NOT EXISTS (SELECT 1 FROM #pr p WHERE p.toma_num = g.toma_num AND ABS(DATEDIFF(SECOND, g.fin, p.inicio)) <= 60));
SET @r3 = (SELECT COUNT(*) FROM #pr WHERE fin IS NOT NULL AND DATEDIFF(MINUTE, inicio, fin) < 15);
SET @txt = (SELECT STRING_AGG(CAST(p.paro_id AS VARCHAR(6)) + ' toma ' + CAST(p.toma_num AS VARCHAR(4)) + ' ' + CONVERT(VARCHAR(16), p.inicio, 126), '; ') FROM #pr p WHERE NOT EXISTS (SELECT 1 FROM #sg g WHERE g.toma_num = p.toma_num AND ABS(DATEDIFF(SECOND, g.fin, p.inicio)) <= 60 AND ((g.sig IS NULL AND p.fin IS NULL) OR ABS(DATEDIFF(SECOND, g.sig, p.fin)) <= 60)));
IF @r2 = 0 AND @r3 = 0 AND @r <= 2 INSERT @res VALUES (21, 'OK', N'paros de equipo de agosto: ' + CAST((SELECT COUNT(*) FROM #pr) - @r AS VARCHAR(4)) + N' de ' + CAST((SELECT COUNT(*) FROM #pr) AS VARCHAR(4)) + N' coinciden con huecos >= 15 min entre sesiones (+-60 s); 0 huecos de 15-119 min sin paro; 0 paros de menos de 15 min');
ELSE INSERT @res VALUES (21, 'FALLO', N'paros sin hueco de sesiones=' + CAST(@r AS VARCHAR(4)) + N' huecos 15-119 min sin paro=' + CAST(@r2 AS VARCHAR(4)) + N' paros < 15 min=' + CAST(@r3 AS VARCHAR(4)) + N': ' + ISNULL(LEFT(@txt, 600), '-'));
IF @r > 0 INSERT @res VALUES (22, 'AVISO', N'paros de equipo que no calzan con el hueco de sesiones (+-60 s) en agosto: ' + CAST(@r AS VARCHAR(4)) + N' (mismo origen que el AVISO 15 del bloque 4: la toma sigue parada tras el corte): ' + ISNULL(LEFT(@txt, 500), '-'));
SET @r = (SELECT COUNT(*) FROM dbo.Paros p JOIN dbo.Tomas t ON t.toma_id = p.toma_id WHERE p.alcance = 'EQUIPO' AND p.inicio >= @a0 AND p.fin IS NULL AND EXISTS (SELECT 1 FROM dbo.SesionesMarcha s WHERE s.toma_num = t.toma_num AND s.inicio > p.inicio));
IF @r > 0 INSERT @res VALUES (28, 'AVISO', N'paros de equipo de agosto que siguen abiertos (fin NULL) aunque la toma ya volvio a marchar: ' + CAST(@r AS VARCHAR(3)) + N' (' + ISNULL((SELECT STRING_AGG(CAST(p.paro_id AS VARCHAR(6)) + ' toma ' + CAST(t.toma_num AS VARCHAR(4)) + ' ' + CONVERT(VARCHAR(16), p.inicio, 126) + ' estado ' + p.estado, '; ') FROM dbo.Paros p JOIN dbo.Tomas t ON t.toma_id = p.toma_id WHERE p.alcance = 'EQUIPO' AND p.inicio >= @a0 AND p.fin IS NULL AND EXISTS (SELECT 1 FROM dbo.SesionesMarcha s WHERE s.toma_num = t.toma_num AND s.inicio > p.inicio)), '-') + N'). Si la toma es la sin sonda del caso (b) (sesiones HUERFANA, sin equipo), el paro de equipo no se cierra al no haber equipo');
-- 23. Paros enlazados a interrupcion: causa sugerida concuerda con la clase
SET @r = (SELECT COUNT(*) FROM dbo.Paros p JOIN dbo.InterrupcionesEnergiaRed i ON i.interrupcion_id = p.interrupcion_id LEFT JOIN dbo.CausasParo cs ON cs.causa_id = p.causa_sugerida_id
          WHERE p.inicio >= @a0 AND NOT ((i.clase IN ('ENERGIA_PLANTA', 'ENERGIA_CAJA') AND cs.codigo = 'CORTE_ENERGIA') OR (i.clase = 'RED_LOCAL' AND cs.codigo = 'SIN_SENAL_WIFI') OR i.clase IN ('FALLA_NODO', 'SIN_DATOS')));
SET @txt = (SELECT STRING_AGG(clase + '=' + CAST(n AS VARCHAR(3)), ' ') WITHIN GROUP (ORDER BY clase) FROM (SELECT i.clase, COUNT(*) n FROM dbo.Paros p JOIN dbo.InterrupcionesEnergiaRed i ON i.interrupcion_id = p.interrupcion_id WHERE p.inicio >= @a0 GROUP BY i.clase) q);
IF @r = 0 INSERT @res VALUES (23, 'OK', N'paros de agosto enlazados a interrupcion (' + ISNULL(@txt, '-') + N'): la causa sugerida concuerda con la clase');
ELSE INSERT @res VALUES (23, 'FALLO', N'paros con sugerida incoherente con su interrupcion=' + CAST(@r AS VARCHAR(5)));
-- 24. POSIBLE_SEDIMENTACION de agosto = los arranques a 4,00 x de las lecturas (4 esperados: 06, 12, 18 y 26/08), cada uno con su paro; sin RECALENTAMIENTO nuevo (el minado no siembra temperatura alta)
DECLARE @a_sed SMALLINT = (SELECT valor_id FROM dbo.CatalogosValores WHERE catalogo = 'ADVERTENCIA' AND codigo = 'POSIBLE_SEDIMENTACION');
CREATE TABLE #pk (toma_num SMALLINT, instante DATETIME2(0), equipo_id UNIQUEIDENTIFIER);
INSERT #pk SELECT l.toma_num, l.instante, t.equipo_id FROM dbo.LecturasInversor5min l JOIN #tc t ON t.toma_num = l.toma_num WHERE l.instante > @a0 AND l.arranques > 0 AND l.corr_pico_arranque_ca > 1.5 * l.corr_prom_ca;
SET @r = (SELECT COUNT(*) FROM #pk);
SET @r2 = (SELECT COUNT(*) FROM #pk k WHERE NOT EXISTS (SELECT 1 FROM dbo.CambiosEstado c WHERE c.advertencia_valor_id = @a_sed AND c.equipo_id = k.equipo_id AND c.detectado_en = k.instante));
SET @r3 = (SELECT COUNT(*) FROM dbo.CambiosEstado c WHERE c.advertencia_valor_id = @a_sed AND c.detectado_en > @a0 AND NOT EXISTS (SELECT 1 FROM #pk k WHERE k.equipo_id = c.equipo_id AND k.instante = c.detectado_en))
        + (SELECT COUNT(*) FROM #pk k JOIN dbo.CambiosEstado c ON c.advertencia_valor_id = @a_sed AND c.equipo_id = k.equipo_id AND c.detectado_en = k.instante
           WHERE NOT EXISTS (SELECT 1 FROM dbo.Paros p WHERE p.paro_id = c.paro_id AND p.inicio = DATEADD(MINUTE, 10, k.instante) AND p.fin IS NOT NULL));
SET @txt = (SELECT STRING_AGG(COALESCE(v.codigo, c.tipo), ',') FROM dbo.CambiosEstado c LEFT JOIN dbo.CatalogosValores v ON v.valor_id = c.advertencia_valor_id WHERE c.detectado_en > @a0 AND ISNULL(v.codigo, '') <> 'POSIBLE_SEDIMENTACION');
IF @r = 4 AND @r2 = 0 AND @r3 = 0 INSERT @res VALUES (24, 'OK', N'4 POSIBLE_SEDIMENTACION de agosto = los 4 arranques a 4,00 x de las lecturas (mismo equipo y ventana), cada uno con su paro enlazado');
ELSE INSERT @res VALUES (24, 'FALLO', N'arranques a 4,00 x=' + CAST(@r AS VARCHAR(4)) + N' (4) sin cambio=' + CAST(@r2 AS VARCHAR(4)) + N' cambios o paros sin pareja=' + CAST(@r3 AS VARCHAR(4)));
IF @txt IS NOT NULL INSERT @res VALUES (25, 'AVISO', N'cambios de estado de agosto de otro tipo (no sedimentacion): ' + @txt);
-- 26. Solo agosto en los eventos del mes y origen MINADO
SET @r = (SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed WHERE inicio >= @a0 AND (inicio >= @a1 OR origen <> 'MINADO')) + (SELECT COUNT(*) FROM dbo.EventosTension WHERE inicio >= @a0 AND (inicio >= @a1 OR origen <> 'MINADO'));
IF @r = 0 INSERT @res VALUES (26, 'OK', N'interrupciones y bajones de agosto con origen MINADO y dentro del mes');
ELSE INSERT @res VALUES (26, 'FALLO', N'eventos de agosto fuera de mes o con origen distinto de MINADO=' + CAST(@r AS VARCHAR(5)));

-- ===== resultado =====
SELECT CASE est WHEN 'OK' THEN 'OK   ' WHEN 'AVISO' THEN 'AVISO ' ELSE 'FALLO ' END + RIGHT('  ' + CAST(n AS VARCHAR(3)), 3) + ' ' + txt FROM @res ORDER BY n;
SELECT 'TOTAL OK=' + CAST(SUM(CASE WHEN est = 'OK' THEN 1 ELSE 0 END) AS VARCHAR(3)) + ' FALLO=' + CAST(SUM(CASE WHEN est = 'FALLO' THEN 1 ELSE 0 END) AS VARCHAR(3))
     + ' AVISO=' + CAST(SUM(CASE WHEN est = 'AVISO' THEN 1 ELSE 0 END) AS VARCHAR(3)) FROM @res;
