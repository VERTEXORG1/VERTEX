-- verificar_S3_bloque4.sql  (F07 / S3 / bloque 4: interrupciones, bajones, huerfanas, paros, sedimentacion y revisar_antes_uso de julio 2026)
-- Uso: sqlcmd -d VERTEX_PRUEBA -i verificar_S3_bloque4.sql      Solo LEE. Imprime OK / FALLO / AVISO por chequeo y un total.
-- Lo escribe y corre un verificador APARTE del minero (minado_S3_bloque4.sh). Decision del usuario (09/12, opcion A): se acepta lo que da el procedimiento si es coherente.
-- Valores esperados: interrupciones 21 (18 resueltas; ENERGIA_CAJA 6, ENERGIA_PLANTA 1, FALLA_NODO 2, RED_LOCAL 9, SIN_DATOS 3); bajones 5 (4 resueltos; LINEA 1, TOMA 4);
-- paros 803 (476 confirmados, 19 descartados, 308 propuestos); desenlaces A/B/C 1/1/1; huerfanas 5 asociadas, 1 descartada, 4 sin asociar (3 pendientes y 1 PRUEBA_PENDIENTE);
-- cambios POSIBLE_SEDIMENTACION 4 y RECALENTAMIENTO 3; revisar_antes_uso 3.
-- Ademas de los conteos, TODO se contrasta con una derivacion independiente desde las lecturas (huecos del nodo, ventanas reenviadas tarde, bus DC bajo, arranques a 4,00 x,
-- temperatura del motor, huecos entre sesiones), sin usar los guiones de minado ni los procedimientos.
-- AVISO = observacion de coherencia que no se cuenta como fallo (decision del usuario: se acepta lo que da el procedimiento); FALLO = defecto.
SET NOCOUNT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @res TABLE (n INT, est VARCHAR(5), txt NVARCHAR(1800));
DECLARE @r INT, @r2 INT, @r3 INT, @txt NVARCHAR(1500);

-- ===== base: nodo -> caja, tomas con CERO (equipo vigente en dbo.EquiposCero), lecturas =====
CREATE TABLE #cj (caja VARCHAR(8) COLLATE DATABASE_DEFAULT PRIMARY KEY, lnum TINYINT, nodo_num SMALLINT);
INSERT #cj SELECT c.codigo, c.linea, n.nodo_num FROM dbo.CajasInversores c JOIN dbo.AsignacionNodoCaja a ON a.caja_id = c.caja_id AND a.hasta IS NULL JOIN dbo.Nodos n ON n.nodo_id = a.nodo_id;
CREATE TABLE #tc (toma_num SMALLINT PRIMARY KEY, caja VARCHAR(8) COLLATE DATABASE_DEFAULT, lnum TINYINT);
INSERT #tc SELECT DISTINCT t.toma_num, c.codigo, c.linea FROM dbo.Tomas t JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id JOIN #cj j ON j.caja = c.codigo
WHERE EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial h WHERE h.toma_id = t.toma_id AND h.hasta IS NULL AND h.equipo_id IN (SELECT equipo_id FROM dbo.EquiposCero));
DECLARE @t0 DATETIME2(0) = '2026-07-01T05:00:00', @t1 DATETIME2(0) = '2026-08-01T05:00:00';

-- =========================================================================================================
-- A. INTERRUPCIONES DE ENERGIA / RED
-- =========================================================================================================
-- 1. Conteos
DECLARE @ni INT = (SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed), @nir INT = (SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed WHERE resuelto_en IS NOT NULL);
SET @txt = (SELECT STRING_AGG(clase + '=' + CAST(n AS VARCHAR(4)), ' ') WITHIN GROUP (ORDER BY clase) FROM (SELECT clase, COUNT(*) n FROM dbo.InterrupcionesEnergiaRed GROUP BY clase) q);
IF @ni = 21 AND @nir = 18 AND @txt = 'ENERGIA_CAJA=6 ENERGIA_PLANTA=1 FALLA_NODO=2 RED_LOCAL=9 SIN_DATOS=3'
    INSERT @res VALUES (1, 'OK', N'interrupciones 21 (18 resueltas): ' + @txt);
ELSE INSERT @res VALUES (1, 'FALLO', N'interrupciones=' + CAST(@ni AS VARCHAR(5)) + ' (esperado 21) resueltas=' + CAST(@nir AS VARCHAR(5)) + ' (18) por clase: ' + ISNULL(@txt, '-'));

-- 2. Cada interrupcion de hueco (no RED_LOCAL) = un hueco REAL del nodo en LecturasNodo5min (derivado aqui de los datos): inicio = ultima ventana enviada, fin = primera de vuelta,
--    clase por la causa de reinicio de la ventana de vuelta (1 POWERON / 9 BROWNOUT -> ENERGIA_CAJA, 4 PANIC / 7 WDT -> FALLA_NODO, otra -> SIN_DATOS) y ENERGIA_PLANTA si el mismo
--    hueco lo tiene la mitad o mas de los nodos; causa_reinicio, nodos_afectados y tomas_en_marcha (tomas con CERO en marcha en la ultima ventana antes del hueco) tambien deben coincidir.
CREATE TABLE #g (nodo_num SMALLINT, ini DATETIME2(0), fin DATETIME2(0), cr TINYINT);
INSERT #g SELECT nodo_num, p, instante, causa_reinicio FROM (SELECT nodo_num, instante, causa_reinicio, LAG(instante) OVER (PARTITION BY nodo_num ORDER BY instante) AS p FROM dbo.LecturasNodo5min) q
WHERE DATEDIFF(MINUTE, p, instante) > 5;
CREATE TABLE #gc (ini DATETIME2(0), fin DATETIME2(0), nn INT);
INSERT #gc SELECT ini, fin, COUNT(*) FROM #g GROUP BY ini, fin;
CREATE TABLE #ge (nodo_num SMALLINT NULL, ini DATETIME2(0), fin DATETIME2(0), clase VARCHAR(14) COLLATE DATABASE_DEFAULT, cr TINYINT, nn INT, tm INT);
INSERT #ge SELECT CASE WHEN c.nn >= 30 THEN NULL ELSE g.nodo_num END, g.ini, g.fin,
       CASE WHEN c.nn >= 30 THEN 'ENERGIA_PLANTA' WHEN g.cr IN (1, 9) THEN 'ENERGIA_CAJA' WHEN g.cr IN (4, 7) THEN 'FALLA_NODO' ELSE 'SIN_DATOS' END,
       CASE WHEN c.nn >= 30 THEN 1 ELSE g.cr END, c.nn, 0
FROM #g g JOIN #gc c ON c.ini = g.ini AND c.fin = g.fin
WHERE c.nn < 30 OR g.nodo_num = (SELECT MIN(nodo_num) FROM #g x WHERE x.ini = g.ini AND x.fin = g.fin);     -- una fila por hueco de planta
UPDATE e SET tm = (SELECT COUNT(*) FROM #tc t JOIN dbo.LecturasInversor5min l ON l.toma_num = t.toma_num AND l.instante = e.ini AND l.seg_marcha > 0
                   WHERE e.nodo_num IS NULL OR t.caja = (SELECT caja FROM #cj WHERE nodo_num = e.nodo_num))
FROM #ge e;
SET @r = (SELECT COUNT(*) FROM #ge);
SET @r2 = (SELECT COUNT(*) FROM #ge e WHERE NOT EXISTS (SELECT 1 FROM dbo.InterrupcionesEnergiaRed i WHERE i.clase = e.clase AND ISNULL(i.nodo_num, -1) = ISNULL(e.nodo_num, -1)
              AND i.inicio = e.ini AND i.fin = e.fin AND DATEDIFF(MINUTE, i.inicio, i.fin) = i.duracion_min AND ISNULL(i.causa_reinicio, 0) = ISNULL(e.cr, 0)
              AND i.nodos_afectados = CASE WHEN e.nodo_num IS NULL THEN e.nn ELSE 1 END AND i.tomas_en_marcha = e.tm));                              -- huecos sin su interrupcion exacta
SET @r3 = (SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed i WHERE i.clase <> 'RED_LOCAL' AND NOT EXISTS (SELECT 1 FROM #ge e WHERE e.clase = i.clase AND ISNULL(i.nodo_num, -1) = ISNULL(e.nodo_num, -1)
              AND i.inicio = e.ini AND i.fin = e.fin));                                                                                                 -- interrupciones sin hueco real
IF @r = 12 AND @r2 = 0 AND @r3 = 0
    INSERT @res VALUES (2, 'OK', N'12 huecos reales del nodo (6 energia de caja, 1 corte de planta de ' + CAST((SELECT nn FROM #ge WHERE clase = 'ENERGIA_PLANTA') AS VARCHAR(3)) + N' nodos, 2 falla de nodo, 3 sin datos) = 12 interrupciones: clase por causa de reinicio, inicio, fin, duracion, nodos afectados y tomas en marcha (planta ' + CAST((SELECT tm FROM #ge WHERE clase = 'ENERGIA_PLANTA') AS VARCHAR(4)) + N') coinciden');
ELSE INSERT @res VALUES (2, 'FALLO', N'huecos derivados=' + CAST(@r AS VARCHAR(5)) + ' (esperado 12) sin interrupcion exacta=' + CAST(@r2 AS VARCHAR(5)) + ' interrupciones sin hueco=' + CAST(@r3 AS VARCHAR(5)));

-- 3. RED_LOCAL = ventanas que el nodo guardo y reenvio tarde (recibido_en > 10 min despues de su instante), agrupadas por lote (nodo, recibido_en) como hace el procedimiento:
--    inicio = primera ventana del grupo, fin = recibido_en, lecturas_recuperadas = ventanas del grupo.
CREATE TABLE #lt (nodo_num SMALLINT, recibido DATETIME2(0), ini DATETIME2(0), nrec INT);
INSERT #lt SELECT nodo_num, recibido_en, MIN(instante), COUNT(*) FROM dbo.LecturasNodo5min WHERE DATEDIFF(MINUTE, instante, recibido_en) > 10 GROUP BY nodo_num, recibido_en;
SET @r = (SELECT COUNT(*) FROM #lt);
SET @r2 = (SELECT COUNT(*) FROM #lt l WHERE NOT EXISTS (SELECT 1 FROM dbo.InterrupcionesEnergiaRed i WHERE i.clase = 'RED_LOCAL' AND i.nodo_num = l.nodo_num AND i.inicio = l.ini AND i.fin = l.recibido AND i.lecturas_recuperadas = l.nrec));
SET @r3 = (SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed i WHERE i.clase = 'RED_LOCAL' AND NOT EXISTS (SELECT 1 FROM #lt l WHERE i.nodo_num = l.nodo_num AND i.inicio = l.ini AND i.fin = l.recibido AND i.lecturas_recuperadas = l.nrec));
IF @r = 9 AND @r2 = 0 AND @r3 = 0 AND (SELECT SUM(nrec) FROM #lt) = 14
    INSERT @res VALUES (3, 'OK', N'RED_LOCAL 9 = 9 lotes reenviados tarde (nodo, recibido_en) que suman las 14 ventanas sembradas: inicio, fin y lecturas recuperadas coinciden');
ELSE INSERT @res VALUES (3, 'FALLO', N'lotes tardios=' + CAST(@r AS VARCHAR(5)) + ' (esperado 9) sin interrupcion=' + CAST(@r2 AS VARCHAR(5)) + ' interrupciones RED_LOCAL sin lote=' + CAST(@r3 AS VARCHAR(5)));
-- 3b. Por que son 9 y no 2: la siembra del bloque 3 pone a cada ventana reenviada un recibido_en distinto (fin del tramo + 12 min + 1-6 s de latencia, distinta por ventana); el procedimiento agrupa
--     por lote = (nodo, recibido_en al segundo) y las 14 ventanas de 2 reenvios caen en 4 + 5 lotes. Un reenvio real llega en un solo lote con un solo recibido_en.
SET @txt = (SELECT STRING_AGG(c.caja + ' ' + CONVERT(VARCHAR(16), q.ini0, 126) + ' -> ' + CONVERT(VARCHAR(16), q.rec0, 126) + ': ' + CAST(q.lotes AS VARCHAR(2)) + ' lotes de ' + CAST(q.vent AS VARCHAR(2)) + ' ventanas (ids '
            + q.ids + ')', '; ') FROM (SELECT l.nodo_num, MIN(l.ini) ini0, MIN(l.recibido) rec0, COUNT(*) lotes, SUM(l.nrec) vent,
                                              STRING_AGG(CAST(i.interrupcion_id AS VARCHAR(4)), ',') AS ids
                                       FROM #lt l JOIN dbo.InterrupcionesEnergiaRed i ON i.clase = 'RED_LOCAL' AND i.nodo_num = l.nodo_num AND i.inicio = l.ini AND i.fin = l.recibido
                                       GROUP BY l.nodo_num, DATEDIFF(MINUTE, '2000-01-01', l.recibido) / 30) q JOIN #cj c ON c.nodo_num = q.nodo_num);
SET @r = (SELECT COUNT(*) FROM (SELECT nodo_num, DATEADD(MINUTE, DATEDIFF(MINUTE, '2000-01-01', recibido), '2000-01-01') m FROM #lt GROUP BY nodo_num, DATEADD(MINUTE, DATEDIFF(MINUTE, '2000-01-01', recibido), '2000-01-01')) x);
INSERT @res VALUES (4, CASE WHEN @r = 2 THEN 'AVISO' ELSE 'FALLO' END,
    N'los 9 RED_LOCAL son ' + CAST(@r AS VARCHAR(3)) + N' episodios reales (L2-C05 10/07 y L4-C08 25/07; reenviados 12 min tarde) partidos por el procedimiento en lotes de recibido_en distinto (jitter de 1-6 s por ventana de la siembra): ' + ISNULL(@txt, '-')
    + N'. Los lotes de un mismo reenvio se solapan en el tiempo (misma hora de fin). Se acepta (opcion A) pero un reenvio real seria 1 fila por episodio.');

-- 5. Resolucion: nada resuelto sin clasificado_por/clasificado_en/causa; la causa por clase; pendientes = las 3 SIN_DATOS (la ultima ENERGIA_CAJA debia quedar pendiente por el guion)
SET @txt = (SELECT STRING_AGG(CAST(interrupcion_id AS VARCHAR(4)) + ' ' + clase + ' (resuelto_por=' + CASE WHEN resuelto_por IS NULL THEN 'NULL' ELSE 'si' END + ', clasificado_por=' + CASE WHEN clasificado_por IS NULL THEN 'NULL' ELSE 'si' END
            + ', causa=' + ISNULL(causa, 'NULL') + ', resuelto_en=' + CONVERT(VARCHAR(16), resuelto_en, 126) + ')', '; ')
            FROM dbo.InterrupcionesEnergiaRed WHERE resuelto_en IS NOT NULL AND (clasificado_por IS NULL OR clasificado_en IS NULL OR causa IS NULL OR resuelto_por IS NULL OR causa_id IS NULL));
SET @r = (SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed WHERE resuelto_en IS NOT NULL AND (clasificado_por IS NULL OR clasificado_en IS NULL OR causa IS NULL OR resuelto_por IS NULL OR causa_id IS NULL));
SET @r2 = (SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed WHERE resuelto_en IS NULL AND (clasificado_por IS NOT NULL OR causa_id IS NOT NULL OR resuelto_por IS NOT NULL));
IF @r = 0 AND @r2 = 0 INSERT @res VALUES (5, 'OK', N'toda interrupcion resuelta tiene clasificado_por, clasificado_en, causa y causa_id; las pendientes no tienen nada anotado');
ELSE INSERT @res VALUES (5, 'FALLO', N'resueltas sin clasificar=' + CAST(@r AS VARCHAR(4)) + N' pendientes con anotacion=' + CAST(@r2 AS VARCHAR(4)) + N': ' + ISNULL(@txt, '-'));
-- 5b. Causa anotada coherente con la clase (CausasParo: CORTE_ENERGIA / SIN_CONEXION / SIN_SENAL_WIFI; texto RED_EXTERNA / GUARDAMOTOR_CAJA o INTERNA (BROWNOUT) / INTERNA / WIFI_PLANTA)
SET @r = (SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed i LEFT JOIN dbo.CausasParo cp ON cp.causa_id = i.causa_id
          WHERE i.clasificado_por IS NOT NULL AND NOT (
                (i.clase IN ('ENERGIA_PLANTA', 'ENERGIA_CAJA') AND cp.codigo = 'CORTE_ENERGIA'
                  AND i.causa = CASE WHEN i.clase = 'ENERGIA_PLANTA' THEN 'RED_EXTERNA' WHEN i.causa_reinicio = 9 THEN 'INTERNA' ELSE 'GUARDAMOTOR_CAJA' END)
             OR (i.clase = 'FALLA_NODO' AND cp.codigo = 'SIN_CONEXION' AND i.causa = 'INTERNA')
             OR (i.clase = 'RED_LOCAL' AND cp.codigo = 'SIN_SENAL_WIFI' AND i.causa = 'WIFI_PLANTA')));
IF @r = 0 INSERT @res VALUES (6, 'OK', N'las ' + CAST((SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed WHERE clasificado_por IS NOT NULL) AS VARCHAR(3)) + N' interrupciones clasificadas llevan la causa del catalogo y el texto que corresponde a su clase y a su causa de reinicio');
ELSE INSERT @res VALUES (6, 'FALLO', N'interrupciones con causa incoherente con la clase=' + CAST(@r AS VARCHAR(4)));
-- 5c. Cuando una interrupcion queda resuelta sin pasar por la Bandeja de interrupciones, como se resuelve? (informativo): paro enlazado clasificado con la misma causa
SET @txt = (SELECT STRING_AGG(CAST(i.interrupcion_id AS VARCHAR(4)) + ' (paros enlazados ' + CAST(x.np AS VARCHAR(3)) + ', clasificados ' + CAST(x.nc AS VARCHAR(3)) + ')', '; ')
            FROM dbo.InterrupcionesEnergiaRed i CROSS APPLY (SELECT COUNT(*) np, SUM(CASE WHEN p.estado = 'CONFIRMADO' THEN 1 ELSE 0 END) nc FROM dbo.Paros p WHERE p.interrupcion_id = i.interrupcion_id) x
            WHERE i.resuelto_en IS NOT NULL AND i.clasificado_por IS NULL);
IF @txt IS NOT NULL INSERT @res VALUES (7, 'AVISO', N'interrupcion resuelta SIN pasar por sp_vx_interrupcion_resolver (el guion dejaba pendiente la ultima ENERGIA_CAJA, pero su paro enlazado se clasifico y la resolvio por arrastre, con causa_id y resuelto_en retroactivo y sin clasificado_por/causa/nota): ' + @txt);

-- =========================================================================================================
-- B. BAJONES DE TENSION
-- =========================================================================================================
-- 8. Derivacion independiente desde las lecturas: ventana-toma con bus DC minimo < 85 % del promedio (el umbral TENSION_BUS_DC_MIN_PCT) -> grupos por tiempo (ventanas a <= 5 min).
--    Regla del procedimiento: >= 2 cajas distintas -> LINEA, >= 2 tomas -> CAJA, si no TOMA. tomas_afectadas, inicio, fin y bus minimo deben salir de las lecturas.
CREATE TABLE #bw (toma_num SMALLINT, instante DATETIME2(0), caja VARCHAR(8) COLLATE DATABASE_DEFAULT, bmin INT, grp INT);
INSERT #bw SELECT l.toma_num, l.instante, t.caja, l.bus_dc_min_v, 0 FROM dbo.LecturasInversor5min l JOIN #tc t ON t.toma_num = l.toma_num WHERE l.bus_dc_min_v < 0.85 * l.bus_dc_prom_v;
CREATE TABLE #bg (grp INT, ini DATETIME2(0), fin DATETIME2(0), ntomas INT, ncajas INT, bmin INT, alcance VARCHAR(5) COLLATE DATABASE_DEFAULT);
CREATE TABLE #bi (instante DATETIME2(0), isla INT);
INSERT #bi SELECT instante, DENSE_RANK() OVER (ORDER BY g) FROM (SELECT instante, DATEADD(MINUTE, -5 * ROW_NUMBER() OVER (ORDER BY instante), instante) AS g FROM (SELECT DISTINCT instante FROM #bw) d) q;
INSERT #bg SELECT i.isla, MIN(b.instante), MAX(b.instante), COUNT(DISTINCT b.toma_num), COUNT(DISTINCT b.caja), MIN(b.bmin),
       CASE WHEN COUNT(DISTINCT b.caja) >= 2 THEN 'LINEA' WHEN COUNT(DISTINCT b.toma_num) >= 2 THEN 'CAJA' ELSE 'TOMA' END
FROM #bw b JOIN #bi i ON i.instante = b.instante GROUP BY i.isla;
SET @r = (SELECT COUNT(*) FROM #bg);
SET @r2 = (SELECT COUNT(*) FROM #bg g WHERE NOT EXISTS (SELECT 1 FROM dbo.EventosTension e WHERE e.alcance = g.alcance AND e.inicio = g.ini AND e.fin = g.fin AND e.tomas_afectadas = g.ntomas AND e.bus_dc_min_v = g.bmin));
SET @r3 = (SELECT COUNT(*) FROM dbo.EventosTension e WHERE NOT EXISTS (SELECT 1 FROM #bg g WHERE e.alcance = g.alcance AND e.inicio = g.ini AND e.fin = g.fin AND e.tomas_afectadas = g.ntomas AND e.bus_dc_min_v = g.bmin));
SET @txt = (SELECT STRING_AGG(alcance + '=' + CAST(n AS VARCHAR(3)), ' ') WITHIN GROUP (ORDER BY alcance) FROM (SELECT alcance, COUNT(*) n FROM dbo.EventosTension GROUP BY alcance) q);
IF @r = 5 AND @r2 = 0 AND @r3 = 0 AND (SELECT COUNT(*) FROM dbo.EventosTension) = 5 AND @txt = 'LINEA=1 TOMA=4' AND (SELECT COUNT(*) FROM #bw) = 32
    INSERT @res VALUES (8, 'OK', N'bajones 5 (' + @txt + N') = 5 grupos de ventanas con bus DC < 85 % (32 ventana-toma); alcance por la regla (>= 2 cajas LINEA, >= 2 tomas CAJA, si no TOMA), tomas afectadas, inicio, fin y bus minimo coinciden con las lecturas');
ELSE INSERT @res VALUES (8, 'FALLO', N'grupos derivados=' + CAST(@r AS VARCHAR(4)) + N' (5) sin evento exacto=' + CAST(@r2 AS VARCHAR(4)) + N' eventos sin grupo=' + CAST(@r3 AS VARCHAR(4)) + N' por alcance: ' + ISNULL(@txt, '-') + N' ventana-toma=' + CAST((SELECT COUNT(*) FROM #bw) AS VARCHAR(5)));
-- 8b. El bajon que el bloque 3 sembro como «caja entera»: la caja elegida solo tiene 1 toma con CERO, asi que por la regla del procedimiento es TOMA (no es un defecto del procedimiento)
SET @txt = (SELECT STRING_AGG(g.caja + ' (' + CAST(n.nt AS VARCHAR(3)) + ' toma con CERO)', ', ') FROM (SELECT DISTINCT b.caja FROM #bw b JOIN #bg g ON g.ini = b.instante WHERE g.alcance = 'TOMA') g
            CROSS APPLY (SELECT COUNT(*) nt FROM #tc t WHERE t.caja = g.caja) n WHERE n.nt = 1);
INSERT @res VALUES (9, CASE WHEN @txt IS NOT NULL THEN 'OK' ELSE 'AVISO' END,
    CASE WHEN @txt IS NOT NULL THEN N'el bajon sembrado como CAJA salio TOMA porque su caja tiene una sola toma con CERO: ' + @txt + N' (regla >= 2 tomas -> CAJA); no hay bajon CAJA y el conteo 4 TOMA + 1 LINEA es el que da la regla'
         ELSE N'no se encontro una caja con una sola toma entre los bajones TOMA: el bajon sembrado como CAJA no se explica por la regla' END);
-- 10. Resolucion: todos menos el ultimo (por inicio) con causa BAJON_TENSION y resuelto_por/en; el ultimo pendiente
SET @r = (SELECT COUNT(*) FROM dbo.EventosTension e LEFT JOIN dbo.CausasParo cp ON cp.causa_id = e.causa_id WHERE e.resuelto_en IS NOT NULL AND (cp.codigo <> 'BAJON_TENSION' OR e.resuelto_por IS NULL OR e.causa_id IS NULL));
SET @r2 = (SELECT COUNT(*) FROM dbo.EventosTension e WHERE e.resuelto_en IS NULL AND (e.causa_id IS NOT NULL OR e.resuelto_por IS NOT NULL));
IF @r = 0 AND @r2 = 0 AND (SELECT COUNT(*) FROM dbo.EventosTension WHERE resuelto_en IS NOT NULL) = 4
   AND (SELECT TOP (1) resuelto_en FROM dbo.EventosTension ORDER BY inicio DESC) IS NULL
    INSERT @res VALUES (10, 'OK', N'bajones: 4 resueltos con BAJON_TENSION y usuario, el ultimo (por inicio) pendiente sin anotacion');
ELSE INSERT @res VALUES (10, 'FALLO', N'bajones resueltos incoherentes=' + CAST(@r AS VARCHAR(4)) + N' pendientes con anotacion=' + CAST(@r2 AS VARCHAR(4)) + N' resueltos=' + CAST((SELECT COUNT(*) FROM dbo.EventosTension WHERE resuelto_en IS NOT NULL) AS VARCHAR(4)));

-- =========================================================================================================
-- C. PAROS
-- =========================================================================================================
-- 11. Conteos y estados
SET @r = (SELECT COUNT(*) FROM dbo.Paros);
SET @txt = (SELECT STRING_AGG(estado + '=' + CAST(n AS VARCHAR(4)), ' ') WITHIN GROUP (ORDER BY estado) FROM (SELECT estado, COUNT(*) n FROM dbo.Paros GROUP BY estado) q);
IF @r = 803 AND @txt = 'CONFIRMADO=476 DESCARTADO=19 PROPUESTO=308' INSERT @res VALUES (11, 'OK', N'paros 803: ' + @txt);
ELSE INSERT @res VALUES (11, 'FALLO', N'paros=' + CAST(@r AS VARCHAR(5)) + N' (803) ' + ISNULL(@txt, '-') + N' (esperado CONFIRMADO=476 DESCARTADO=19 PROPUESTO=308)');
-- 12. Sin duplicados (mismo alcance, toma/caja/tramo/equipo e inicio), con inicio dentro de julio y fin >= inicio
SET @r = (SELECT COUNT(*) FROM (SELECT 1 x FROM dbo.Paros GROUP BY CONCAT(alcance, '|', toma_id, '|', caja_id, '|', tramo_id, '|', equipo_id, '|', inicio) HAVING COUNT(*) > 1) q);
SET @r2 = (SELECT COUNT(*) FROM dbo.Paros WHERE inicio < @t0 OR inicio > @t1 OR (fin IS NOT NULL AND (fin < inicio OR fin > DATEADD(HOUR, 1, @t1))));
SET @r3 = (SELECT COUNT(*) FROM dbo.Paros p WHERE p.alcance = 'EQUIPO' AND NOT EXISTS (SELECT 1 FROM dbo.Tomas t WHERE t.toma_id = p.toma_id));
IF @r = 0 AND @r2 = 0 AND @r3 = 0 INSERT @res VALUES (12, 'OK', N'0 paros duplicados (mismo equipo/toma/caja e inicio), todos con inicio en julio y fin >= inicio; los de alcance EQUIPO tienen toma');
ELSE INSERT @res VALUES (12, 'FALLO', N'grupos duplicados=' + CAST(@r AS VARCHAR(5)) + N' fuera de julio o con fin raro=' + CAST(@r2 AS VARCHAR(5)) + N' EQUIPO sin toma=' + CAST(@r3 AS VARCHAR(5)));
-- 13. Estados consistentes: CONFIRMADO con causa, clasificado_por y clasificado_en >= fin; DESCARTADO con nota y clasificado; PROPUESTO sin nada clasificado; ningun abierto confirmado antes de cerrar
SET @r = (SELECT COUNT(*) FROM dbo.Paros WHERE estado = 'CONFIRMADO' AND (causa_id IS NULL OR clasificado_por IS NULL OR clasificado_en IS NULL));
SET @r2 = (SELECT COUNT(*) FROM dbo.Paros WHERE estado = 'DESCARTADO' AND (nota_descarte IS NULL OR clasificado_por IS NULL OR clasificado_en IS NULL));
SET @r3 = (SELECT COUNT(*) FROM dbo.Paros WHERE estado = 'PROPUESTO' AND (clasificado_por IS NOT NULL OR clasificado_en IS NOT NULL OR causa_id IS NOT NULL OR desenlace_defecto IS NOT NULL))
        + (SELECT COUNT(*) FROM dbo.Paros WHERE clasificado_en IS NOT NULL AND clasificado_en < COALESCE(fin, inicio))
        + (SELECT COUNT(*) FROM dbo.Paros WHERE estado NOT IN ('PROPUESTO', 'CONFIRMADO', 'DESCARTADO'));
IF @r = 0 AND @r2 = 0 AND @r3 = 0 INSERT @res VALUES (13, 'OK', N'estados de los paros consistentes (confirmados con causa y clasificador, descartados con nota, propuestos sin anotacion, clasificado_en >= fin)');
ELSE INSERT @res VALUES (13, 'FALLO', N'confirmados incompletos=' + CAST(@r AS VARCHAR(5)) + N' descartados incompletos=' + CAST(@r2 AS VARCHAR(5)) + N' propuestos con anotacion/clasificado antes del fin/estado raro=' + CAST(@r3 AS VARCHAR(5)));
-- 14. Derivacion independiente: un paro de EQUIPO = hueco de >= 15 min entre dos sesiones de marcha consecutivas de la misma toma (inicio = fin de la anterior, fin = inicio de la siguiente, +-60 s);
--     los de menos de 15 min (5 y 10) no dan paro, y los huecos largos con la linea apagada tampoco. Abiertos (fin NULL) = toma parada al terminar julio.
CREATE TABLE #pr (paro_id BIGINT, toma_num SMALLINT, inicio DATETIME2(3), fin DATETIME2(3), estado VARCHAR(12) COLLATE DATABASE_DEFAULT);
INSERT #pr SELECT p.paro_id, t.toma_num, p.inicio, p.fin, p.estado FROM dbo.Paros p JOIN dbo.Tomas t ON t.toma_id = p.toma_id WHERE p.alcance = 'EQUIPO';
CREATE TABLE #sg (toma_num SMALLINT, fin DATETIME2(3), sig DATETIME2(3));
INSERT #sg SELECT toma_num, fin, sig FROM (SELECT toma_num, fin, LEAD(inicio) OVER (PARTITION BY toma_num ORDER BY inicio) AS sig FROM dbo.SesionesMarcha) q WHERE fin IS NOT NULL;
SET @r = (SELECT COUNT(*) FROM #pr p WHERE NOT EXISTS (SELECT 1 FROM #sg g WHERE g.toma_num = p.toma_num AND ABS(DATEDIFF(SECOND, g.fin, p.inicio)) <= 60
                                                       AND ((g.sig IS NULL AND p.fin IS NULL) OR ABS(DATEDIFF(SECOND, g.sig, p.fin)) <= 60)));       -- paros sin hueco de sesiones
SET @r2 = (SELECT COUNT(*) FROM #sg g WHERE g.sig IS NOT NULL AND DATEDIFF(MINUTE, g.fin, g.sig) >= 15 AND DATEDIFF(MINUTE, g.fin, g.sig) < 120
           AND NOT EXISTS (SELECT 1 FROM #pr p WHERE p.toma_num = g.toma_num AND ABS(DATEDIFF(SECOND, g.fin, p.inicio)) <= 60));                  -- huecos 15-119 min sin paro
SET @r3 = (SELECT COUNT(*) FROM #pr WHERE fin IS NOT NULL AND DATEDIFF(MINUTE, inicio, fin) < 15);
SET @txt = (SELECT STRING_AGG(CAST(p.paro_id AS VARCHAR(5)) + ' toma ' + CAST(p.toma_num AS VARCHAR(4)) + ' ' + CONVERT(VARCHAR(16), p.inicio, 126) + ' -> ' + CONVERT(VARCHAR(16), p.fin, 126), '; ')
            FROM #pr p WHERE NOT EXISTS (SELECT 1 FROM #sg g WHERE g.toma_num = p.toma_num AND ABS(DATEDIFF(SECOND, g.fin, p.inicio)) <= 60
                                         AND ((g.sig IS NULL AND p.fin IS NULL) OR ABS(DATEDIFF(SECOND, g.sig, p.fin)) <= 60)));
IF @r2 = 0 AND @r3 = 0 AND @r <= 2
    INSERT @res VALUES (14, 'OK', N'paros de equipo = huecos >= 15 min entre sesiones consecutivas de la toma: ' + CAST((SELECT COUNT(*) FROM #pr) - @r AS VARCHAR(4)) + N' de ' + CAST((SELECT COUNT(*) FROM #pr) AS VARCHAR(4)) + N' coinciden (+-60 s), 0 huecos de 15-119 min sin paro, 0 paros de menos de 15 min');
ELSE INSERT @res VALUES (14, 'FALLO', N'paros sin hueco de sesiones=' + CAST(@r AS VARCHAR(4)) + N' huecos 15-119 min sin paro=' + CAST(@r2 AS VARCHAR(4)) + N' paros < 15 min=' + CAST(@r3 AS VARCHAR(4)) + N': ' + ISNULL(@txt, '-'));
IF @r > 0 INSERT @res VALUES (15, 'AVISO', N'paros de equipo que no calzan con el hueco de sesiones (+-60 s): ' + ISNULL(@txt, '-') + N'. Son tomas que siguen paradas despues del fin del paro (el paro de planta termina con el corte y la toma arranca despues por un paro corto sorteado, o el inicio de la sesion es de la ventana parcial).');
-- 16. Los paros con interrupcion enlazada: ENERGIA_PLANTA -> las tomas en marcha al cortarse (todas las cajas), ENERGIA_CAJA/FALLA_NODO -> las de su caja; causa sugerida CORTE_ENERGIA (planta/caja) o SIN_SENAL_WIFI (red local)
SET @r = (SELECT COUNT(*) FROM dbo.Paros p JOIN dbo.InterrupcionesEnergiaRed i ON i.interrupcion_id = p.interrupcion_id LEFT JOIN dbo.CausasParo cs ON cs.causa_id = p.causa_sugerida_id
          WHERE NOT ((i.clase IN ('ENERGIA_PLANTA', 'ENERGIA_CAJA') AND cs.codigo = 'CORTE_ENERGIA') OR (i.clase = 'RED_LOCAL' AND cs.codigo = 'SIN_SENAL_WIFI') OR (i.clase IN ('FALLA_NODO', 'SIN_DATOS'))));
SET @r2 = (SELECT COUNT(*) FROM dbo.Paros p JOIN dbo.InterrupcionesEnergiaRed i ON i.interrupcion_id = p.interrupcion_id WHERE i.clase = 'ENERGIA_PLANTA');
SET @r3 = (SELECT SUM(tomas_en_marcha) FROM dbo.InterrupcionesEnergiaRed WHERE clase = 'ENERGIA_PLANTA');
SET @txt = (SELECT STRING_AGG(i.clase + '=' + CAST(n AS VARCHAR(3)), ' ') WITHIN GROUP (ORDER BY i.clase) FROM (SELECT i.clase, COUNT(*) n FROM dbo.Paros p JOIN dbo.InterrupcionesEnergiaRed i ON i.interrupcion_id = p.interrupcion_id GROUP BY i.clase) i);
IF @r = 0 AND @r2 >= 1 INSERT @res VALUES (16, 'OK', N'paros enlazados a interrupcion (' + ISNULL(@txt, '-') + N'): la causa sugerida concuerda con la clase; paros de planta=' + CAST(@r2 AS VARCHAR(4)) + N' (alcance PLANTA 1 + equipos; tomas en marcha al corte=' + CAST(@r3 AS VARCHAR(4)) + N')');
ELSE INSERT @res VALUES (16, 'FALLO', N'paros con sugerida incoherente con su interrupcion=' + CAST(@r AS VARCHAR(5)) + N' paros de planta=' + CAST(@r2 AS VARCHAR(5)));
-- 17. Confirmaciones: con la sugerida salvo 6 anotaciones a mano (SEDIMENTACION 2, FALLA_MECANICA 1, SOSPECHA_DEFECTO 3); desenlaces A/B/C solo en SOSPECHA_DEFECTO (1/1/1) y esa causa solo en
--     paros cuya sugerida es FALLA_ELECTRICA; SEDIMENTACION/FALLA_MECANICA solo en paros enlazados a un cambio POSIBLE_SEDIMENTACION.
DECLARE @a_sed SMALLINT = (SELECT valor_id FROM dbo.CatalogosValores WHERE catalogo = 'ADVERTENCIA' AND codigo = 'POSIBLE_SEDIMENTACION');
SET @r = (SELECT COUNT(*) FROM dbo.Paros WHERE estado = 'CONFIRMADO' AND causa_id <> causa_sugerida_id);
SET @txt = (SELECT STRING_AGG(codigo + '=' + CAST(n AS VARCHAR(3)), ' ') WITHIN GROUP (ORDER BY codigo) FROM (SELECT cp.codigo, COUNT(*) n FROM dbo.Paros p JOIN dbo.CausasParo cp ON cp.causa_id = p.causa_id
                                                                                                          WHERE p.estado = 'CONFIRMADO' AND p.causa_id <> p.causa_sugerida_id GROUP BY cp.codigo) q);
SET @r2 = (SELECT COUNT(*) FROM dbo.Paros p JOIN dbo.CausasParo cp ON cp.causa_id = p.causa_id JOIN dbo.CausasParo cs ON cs.causa_id = p.causa_sugerida_id
           WHERE p.estado = 'CONFIRMADO' AND ((cp.codigo = 'SOSPECHA_DEFECTO' AND cs.codigo <> 'FALLA_ELECTRICA')
              OR (cp.codigo IN ('SEDIMENTACION', 'FALLA_MECANICA') AND NOT EXISTS (SELECT 1 FROM dbo.CambiosEstado c WHERE c.advertencia_valor_id = @a_sed AND (c.paro_id = p.paro_id OR c.cambio_id = p.cambio_id)))));
SET @r3 = (SELECT COUNT(*) FROM dbo.Paros WHERE desenlace_defecto IS NOT NULL AND (causa_id <> (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'SOSPECHA_DEFECTO') OR estado <> 'CONFIRMADO'))
        + (SELECT COUNT(*) FROM dbo.Paros WHERE causa_id = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'SOSPECHA_DEFECTO') AND desenlace_defecto IS NULL);
DECLARE @abc VARCHAR(20) = (SELECT STRING_AGG(desenlace_defecto + '=' + CAST(n AS VARCHAR(2)), ' ') WITHIN GROUP (ORDER BY desenlace_defecto) FROM (SELECT desenlace_defecto, COUNT(*) n FROM dbo.Paros WHERE desenlace_defecto IS NOT NULL GROUP BY desenlace_defecto) q);
IF @r = 6 AND @txt = 'FALLA_MECANICA=1 SEDIMENTACION=2 SOSPECHA_DEFECTO=3' AND @r2 = 0 AND @r3 = 0 AND @abc = 'A=1 B=1 C=1'
   AND (SELECT COUNT(*) FROM dbo.Paros p JOIN dbo.CausasParo cp ON cp.causa_id = p.causa_id WHERE p.estado = 'CONFIRMADO' AND cp.codigo = 'FALLA_ELECTRICA') = 2
    INSERT @res VALUES (17, 'OK', N'confirmados con la sugerida salvo 6 anotados (' + @txt + N'); desenlaces ' + @abc + N' solo en SOSPECHA_DEFECTO (sugerida FALLA_ELECTRICA; los otros 2 FALLA_ELECTRICA); SEDIMENTACION/FALLA_MECANICA solo en paros de un cambio POSIBLE_SEDIMENTACION');
ELSE INSERT @res VALUES (17, 'FALLO', N'confirmados con causa distinta de la sugerida=' + CAST(@r AS VARCHAR(4)) + N' (6: ' + ISNULL(@txt, '-') + N') anotaciones sin su requisito=' + CAST(@r2 AS VARCHAR(4)) + N' desenlaces mal=' + CAST(@r3 AS VARCHAR(4)) + N' A/B/C=' + ISNULL(@abc, '-'));

-- =========================================================================================================
-- D. CAMBIOS DE ESTADO, SEDIMENTACION, RECALENTAMIENTO, revisar_antes_uso
-- =========================================================================================================
-- 18. Conteos y estados
SET @txt = (SELECT STRING_AGG(t + ' ' + estado + '=' + CAST(n AS VARCHAR(3)), '; ') WITHIN GROUP (ORDER BY t, estado)
            FROM (SELECT ISNULL(v.codigo, c.tipo) t, c.estado, COUNT(*) n FROM dbo.CambiosEstado c LEFT JOIN dbo.CatalogosValores v ON v.valor_id = c.advertencia_valor_id GROUP BY ISNULL(v.codigo, c.tipo), c.estado) q);
IF (SELECT COUNT(*) FROM dbo.CambiosEstado) = 7 AND @txt = 'POSIBLE_SEDIMENTACION CLASIFICADO=3; POSIBLE_SEDIMENTACION PENDIENTE=1; RECALENTAMIENTO PENDIENTE=3'
    INSERT @res VALUES (18, 'OK', N'cambios de estado 7: ' + @txt);
ELSE INSERT @res VALUES (18, 'FALLO', N'cambios=' + CAST((SELECT COUNT(*) FROM dbo.CambiosEstado) AS VARCHAR(4)) + N': ' + ISNULL(@txt, '-') + N' (esperado POSIBLE_SEDIMENTACION 3 clasificados + 1 pendiente, RECALENTAMIENTO 3 pendientes)');
-- 19. POSIBLE_SEDIMENTACION = los 4 arranques con pico > 1,5 x la corriente de trabajo (4,00 x) de las lecturas: mismo equipo y misma ventana (detectado_en = instante del arranque),
--     y su paro (inicio = ultima ventana en marcha = instante + 10 min, fin = instante + 45 min) enlazado.
CREATE TABLE #pk (toma_num SMALLINT, instante DATETIME2(0), equipo_id UNIQUEIDENTIFIER);
INSERT #pk SELECT l.toma_num, l.instante, h.equipo_id FROM dbo.LecturasInversor5min l JOIN dbo.Tomas t ON t.toma_num = l.toma_num
JOIN dbo.TomaInversorHistorial h ON h.toma_id = t.toma_id AND h.hasta IS NULL WHERE l.arranques > 0 AND l.corr_pico_arranque_ca > 1.5 * l.corr_prom_ca;
SET @r = (SELECT COUNT(*) FROM #pk);
SET @r2 = (SELECT COUNT(*) FROM #pk k WHERE NOT EXISTS (SELECT 1 FROM dbo.CambiosEstado c WHERE c.advertencia_valor_id = @a_sed AND c.equipo_id = k.equipo_id AND c.detectado_en = k.instante));
SET @r3 = (SELECT COUNT(*) FROM dbo.CambiosEstado c WHERE c.advertencia_valor_id = @a_sed AND NOT EXISTS (SELECT 1 FROM #pk k WHERE k.equipo_id = c.equipo_id AND k.instante = c.detectado_en))
        + (SELECT COUNT(*) FROM #pk k JOIN dbo.Tomas t ON t.toma_num = k.toma_num JOIN dbo.CambiosEstado c ON c.advertencia_valor_id = @a_sed AND c.equipo_id = k.equipo_id AND c.detectado_en = k.instante
           WHERE NOT EXISTS (SELECT 1 FROM dbo.Paros p WHERE p.paro_id = c.paro_id AND p.toma_id = t.toma_id AND p.inicio = DATEADD(MINUTE, 10, k.instante) AND p.fin IS NOT NULL
                             AND ABS(DATEDIFF(SECOND, DATEADD(MINUTE, 45, k.instante), p.fin)) <= 60));
IF @r = 4 AND @r2 = 0 AND @r3 = 0 INSERT @res VALUES (19, 'OK', N'4 POSIBLE_SEDIMENTACION = los 4 arranques a 4,00 x de las lecturas (mismo equipo y ventana), cada uno con su paro de 35 min enlazado');
ELSE INSERT @res VALUES (19, 'FALLO', N'arranques a 4,00 x=' + CAST(@r AS VARCHAR(4)) + N' sin cambio=' + CAST(@r2 AS VARCHAR(4)) + N' cambios o paros sin pareja=' + CAST(@r3 AS VARCHAR(4)));
-- 20. RECALENTAMIENTO = los 3 episodios de temperatura del motor > 65 C (6 ventanas): cada cambio cae dentro de un episodio de una toma de su equipo
CREATE TABLE #te (toma_num SMALLINT, equipo_id UNIQUEIDENTIFIER, a DATETIME2(0), b DATETIME2(0), n INT);
INSERT #te SELECT l.toma_num, h.equipo_id, MIN(l.instante), MAX(l.instante), COUNT(*)
FROM dbo.LecturasInversor5min l JOIN dbo.Tomas t ON t.toma_num = l.toma_num JOIN dbo.TomaInversorHistorial h ON h.toma_id = t.toma_id AND h.hasta IS NULL
WHERE l.temp_motor_max_dc > 650 GROUP BY l.toma_num, h.equipo_id, CAST(DATEADD(SECOND, -1, DATEADD(HOUR, -5, l.instante)) AS DATE);
SET @r = (SELECT COUNT(*) FROM #te);
SET @r2 = (SELECT COUNT(*) FROM #te e WHERE NOT EXISTS (SELECT 1 FROM dbo.CambiosEstado c JOIN dbo.CatalogosValores v ON v.valor_id = c.advertencia_valor_id AND v.codigo = 'RECALENTAMIENTO'
                                                         WHERE c.equipo_id = e.equipo_id AND c.detectado_en >= e.a AND c.detectado_en <= DATEADD(MINUTE, 5, e.b)));
SET @r3 = (SELECT COUNT(*) FROM dbo.CambiosEstado c JOIN dbo.CatalogosValores v ON v.valor_id = c.advertencia_valor_id AND v.codigo = 'RECALENTAMIENTO'
           WHERE NOT EXISTS (SELECT 1 FROM #te e WHERE e.equipo_id = c.equipo_id AND c.detectado_en >= e.a AND c.detectado_en <= DATEADD(MINUTE, 5, e.b)));
IF @r = 3 AND @r2 = 0 AND @r3 = 0 INSERT @res VALUES (20, 'OK', N'3 RECALENTAMIENTO = los 3 episodios de temperatura del motor > 65 C de las lecturas (cada cambio cae en su episodio y equipo)');
ELSE INSERT @res VALUES (20, 'FALLO', N'episodios=' + CAST(@r AS VARCHAR(4)) + N' sin cambio=' + CAST(@r2 AS VARCHAR(4)) + N' cambios sin episodio=' + CAST(@r3 AS VARCHAR(4)));
-- 21. Coherencia del estado de cada cambio: CLASIFICADO con causa, clasificado_en y su paro confirmado con esa causa; PENDIENTE sin anotacion
SET @r = (SELECT COUNT(*) FROM dbo.CambiosEstado c WHERE (c.estado = 'CLASIFICADO' AND (c.causa_id IS NULL OR c.clasificado_en IS NULL OR c.clasificado_usuario_id IS NULL
          OR NOT EXISTS (SELECT 1 FROM dbo.Paros p WHERE p.paro_id = c.paro_id AND p.estado = 'CONFIRMADO' AND p.causa_id = c.causa_id)))
          OR (c.estado = 'PENDIENTE' AND (c.causa_id IS NOT NULL OR c.clasificado_en IS NOT NULL OR c.cerrado_en IS NOT NULL)));
IF @r = 0 INSERT @res VALUES (21, 'OK', N'cambios de estado: los 3 CLASIFICADO llevan causa, usuario, fecha y su paro confirmado con la misma causa; los 4 PENDIENTE no tienen nada anotado');
ELSE INSERT @res VALUES (21, 'FALLO', N'cambios con estado incoherente=' + CAST(@r AS VARCHAR(4)));
-- 22. revisar_antes_uso = equipos con un POSIBLE_SEDIMENTACION cuyo paro NO se descarto como FALLA_MECANICA (la falla mecanica lo apaga): 3 (2 SEDIMENTACION + 1 sin anotar); ninguno mas
CREATE TABLE #rv (equipo_id UNIQUEIDENTIFIER PRIMARY KEY);
INSERT #rv SELECT DISTINCT c.equipo_id FROM dbo.CambiosEstado c JOIN dbo.Paros p ON p.paro_id = c.paro_id
WHERE c.advertencia_valor_id = @a_sed AND NOT EXISTS (SELECT 1 FROM dbo.CausasParo cp WHERE cp.causa_id = p.causa_id AND cp.codigo = 'FALLA_MECANICA');
SET @r = (SELECT COUNT(*) FROM dbo.Equipos WHERE revisar_antes_uso = 1);
SET @r2 = (SELECT COUNT(*) FROM #rv r WHERE NOT EXISTS (SELECT 1 FROM dbo.Equipos e WHERE e.equipo_id = r.equipo_id AND e.revisar_antes_uso = 1));
SET @r3 = (SELECT COUNT(*) FROM dbo.Equipos e WHERE e.revisar_antes_uso = 1 AND NOT EXISTS (SELECT 1 FROM #rv r WHERE r.equipo_id = e.equipo_id));
SET @txt = (SELECT STRING_AGG(e.codigo, ', ') FROM dbo.Equipos e WHERE e.revisar_antes_uso = 1);
IF @r = 3 AND @r2 = 0 AND @r3 = 0 INSERT @res VALUES (22, 'OK', N'revisar_antes_uso = 3 (' + @txt + N') = los equipos con sedimentacion posible o confirmada; el de FALLA_MECANICA quedo apagado');
ELSE INSERT @res VALUES (22, 'FALLO', N'revisar_antes_uso=' + CAST(@r AS VARCHAR(4)) + N' (3) equipos esperados sin la marca=' + CAST(@r2 AS VARCHAR(4)) + N' marcados de mas=' + CAST(@r3 AS VARCHAR(4)));

-- =========================================================================================================
-- E. HUERFANAS
-- =========================================================================================================
-- 23. Las 10 sesiones de las tomas sin CERO (derivadas de las lecturas): 5 ASOCIADA_A_MANO (con el equipo de las lecturas), 1 DESCARTADA, 1 HUERFANA con PRUEBA_PENDIENTE y 3 HUERFANA pendientes
CREATE TABLE #ho (toma_num SMALLINT PRIMARY KEY);
INSERT #ho SELECT DISTINCT l.toma_num FROM dbo.LecturasInversor5min l
WHERE NOT EXISTS (SELECT 1 FROM dbo.Tomas t JOIN dbo.TomaInversorHistorial h ON h.toma_id = t.toma_id AND h.hasta IS NULL AND h.equipo_id IN (SELECT equipo_id FROM dbo.EquiposCero) WHERE t.toma_num = l.toma_num);
SET @r = (SELECT COUNT(*) FROM dbo.SesionesMarcha s JOIN #ho h ON h.toma_num = s.toma_num);
SET @r2 = (SELECT COUNT(*) FROM #ho h WHERE (SELECT COUNT(*) FROM dbo.SesionesMarcha s WHERE s.toma_num = h.toma_num) <> 1);
SET @txt = (SELECT STRING_AGG(estado + '=' + CAST(n AS VARCHAR(3)), ' ') WITHIN GROUP (ORDER BY estado) FROM (SELECT s.estado, COUNT(*) n FROM dbo.SesionesMarcha s JOIN #ho h ON h.toma_num = s.toma_num GROUP BY s.estado) q);
SET @r3 = (SELECT COUNT(*) FROM dbo.SesionesMarcha s WHERE s.estado IN ('HUERFANA', 'ASOCIADA_A_MANO', 'DESCARTADA') AND s.toma_num NOT IN (SELECT toma_num FROM #ho));
IF (SELECT COUNT(*) FROM #ho) = 10 AND @r = 10 AND @r2 = 0 AND @r3 = 0 AND @txt = 'ASOCIADA_A_MANO=5 DESCARTADA=1 HUERFANA=4'
   AND (SELECT COUNT(*) FROM dbo.SesionesMarcha WHERE estado = 'HUERFANA' AND resuelto_en IS NULL) = 3
   AND (SELECT COUNT(*) FROM dbo.SesionesMarcha s JOIN dbo.CausasParo cp ON cp.causa_id = s.causa_id WHERE s.estado = 'HUERFANA' AND cp.codigo = 'PRUEBA_PENDIENTE' AND s.resuelto_en IS NOT NULL) = 1
    INSERT @res VALUES (23, 'OK', N'10 tomas sin CERO con lecturas = 10 sesiones (1 cada una): ' + @txt + N' (3 sin resolver + 1 PRUEBA_PENDIENTE); ninguna sesion huerfana fuera de ellas');
ELSE INSERT @res VALUES (23, 'FALLO', N'tomas sin CERO=' + CAST((SELECT COUNT(*) FROM #ho) AS VARCHAR(4)) + N' sesiones=' + CAST(@r AS VARCHAR(4)) + N' tomas sin exactamente 1 sesion=' + CAST(@r2 AS VARCHAR(4)) + N' huerfanas fuera=' + CAST(@r3 AS VARCHAR(4)) + N' estados: ' + ISNULL(@txt, '-'));
-- 24. Las 5 asociadas: equipo = un CERO sin toma vigente («Disponible»), distinto por sesion, y su motor reproduce la potencia de las 6 ventanas en marcha (fp de ESE CERO); las lecturas llevan su equipo_num
SET @r = (SELECT COUNT(*) FROM dbo.SesionesMarcha s WHERE s.estado = 'ASOCIADA_A_MANO'
          AND (s.equipo_num IS NULL OR s.asociada_por IS NULL
               OR NOT EXISTS (SELECT 1 FROM dbo.Equipos e JOIN dbo.EquiposCero z ON z.equipo_id = e.equipo_id WHERE e.equipo_num = s.equipo_num
                              AND NOT EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial h WHERE h.equipo_id = e.equipo_id AND h.hasta IS NULL))
               OR (SELECT COUNT(*) FROM dbo.LecturasInversor5min l JOIN dbo.Equipos e ON e.equipo_num = l.equipo_num JOIN dbo.EquipoMotorHistorial mh ON mh.equipo_id = e.equipo_id AND mh.fecha_fin IS NULL
                   JOIN dbo.Motores m ON m.motor_id = mh.motor_id
                   WHERE l.toma_num = s.toma_num AND l.equipo_num = s.equipo_num AND l.seg_marcha > 0
                     AND ABS(l.pot_prom_w - ROUND(1.732 * (l.volt_sal_prom_dv / 10.0) * (l.corr_prom_ca / 100.0) * CAST(m.factor_potencia AS FLOAT), 0)) <= 1) <> 6));
SET @r2 = (SELECT COUNT(*) - COUNT(DISTINCT equipo_num) FROM dbo.SesionesMarcha WHERE estado = 'ASOCIADA_A_MANO');
IF @r = 0 AND @r2 = 0 INSERT @res VALUES (24, 'OK', N'5 sesiones asociadas: CERO sin toma, distinto en cada una, con quien asocio, y la potencia de sus 6 ventanas en marcha sale del factor de potencia del motor de ESE CERO');
ELSE INSERT @res VALUES (24, 'FALLO', N'asociadas incoherentes=' + CAST(@r AS VARCHAR(4)) + N' equipos repetidos=' + CAST(@r2 AS VARCHAR(4)));

-- =========================================================================================================
-- F. NADA FUERA DE JULIO NI DE LAS TABLAS DEL BLOQUE
-- =========================================================================================================
SET @r = (SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed WHERE inicio < @t0 OR inicio >= @t1) + (SELECT COUNT(*) FROM dbo.EventosTension WHERE inicio < @t0 OR inicio >= @t1)
       + (SELECT COUNT(*) FROM dbo.CambiosEstado WHERE detectado_en < @t0 OR detectado_en > @t1);
SET @r2 = (SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed WHERE origen <> 'MINADO') + (SELECT COUNT(*) FROM dbo.EventosTension WHERE origen <> 'MINADO');
IF @r = 0 AND @r2 = 0 INSERT @res VALUES (25, 'OK', N'interrupciones, bajones y cambios de estado solo de julio; origen MINADO en todas las interrupciones y bajones');
ELSE INSERT @res VALUES (25, 'FALLO', N'fuera de julio=' + CAST(@r AS VARCHAR(5)) + N' origen distinto de MINADO=' + CAST(@r2 AS VARCHAR(5)));

-- ===== resultado =====
SELECT CASE est WHEN 'OK' THEN 'OK   ' WHEN 'AVISO' THEN 'AVISO ' ELSE 'FALLO ' END + RIGHT('  ' + CAST(n AS VARCHAR(3)), 3) + ' ' + txt FROM @res ORDER BY n;
SELECT 'TOTAL OK=' + CAST(SUM(CASE WHEN est = 'OK' THEN 1 ELSE 0 END) AS VARCHAR(3)) + ' FALLO=' + CAST(SUM(CASE WHEN est = 'FALLO' THEN 1 ELSE 0 END) AS VARCHAR(3))
     + ' AVISO=' + CAST(SUM(CASE WHEN est = 'AVISO' THEN 1 ELSE 0 END) AS VARCHAR(3)) FROM @res;
