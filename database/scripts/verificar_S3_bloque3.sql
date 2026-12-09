-- verificar_S3_bloque3.sql  (F07 / S3 / bloque 3). Uso: sqlcmd -d VERTEX_PRUEBA -v DESDE=2026-07-01 HASTA=2026-08-01 -i verificar_S3_bloque3.sql   (HASTA excluido; dias de Colombia, 05:00 UTC)
-- Imprime OK / FALLO por chequeo y un total. Solo lee. Los conteos exactos del mes (chequeos 3, 6, 10, 14, 27) se exigen solo si el rango cubre todo julio;
-- con rangos parciales se exigen coherencia lectura <-> evento y rangos estadisticos (3 sigma de la binomial que sortea el guion); el 27 queda OMITIDO.
-- Decisiones que se verifican (07/12): origen_frecuencia siempre DESCONOCIDO (dec. 45); motivo en ~60 % de los CAMBIO_FRECUENCIA, uniforme entre los
-- valores activos de MOTIVO_OPERARIO, sin relacion con lotes ni horas (dec. 28, 43); frec_cambios = cambios de referencia de la ventana; anomalia_idx_m
-- NULL hasta tener linea base; codigos del GA500 del manual SIEPC71061752B (0080: oC=7, oH1=10, oL1=11; 007F: oH2=4, CALL=22; 0021: bits 1/8/512);
-- umbral SOBRECARGA_TERMICA del GA500 = 100 %. Red Wi-Fi (supuesto de demo, 07/12): AP-1 02A0B1000001 canal 1 lado MECANICO (L1, L2, L6);
-- AP-2 02A0B1000002 canal 6 lado OPUESTO (L3, L4, L5).
-- Senales del bloque 4 (09/12): huecos con tipo S sin evidencia (3: el nodo calla, el inversor sigue), E corte de energia de la caja (6: motores parados, el nodo
-- vuelve con causa 1 POWERON o 9 BROWNOUT), N falla del nodo (2: 4 PANIC / 7 WDT, el inversor sigue) y P corte de PLANTA (60 cajas 23/07 15:00-15:35, POWERON);
-- red local con lecturas reenviadas 12 min tarde (L2-C05 y L4-C08, NO son huecos); 4 escenarios de sedimentacion (pico 4,00 x); 5 bajones (bus DC 72 %);
-- 10 huerfanas (tomas con inversor y sin CERO); fp por instante (TomaInversorHistorial desde <= t < hasta).
-- Revision del auditor (08/12): ningun chequeo compara algo consigo mismo; la unica lista copiada del guion son los huecos (#hu), que se contrastan
-- con los huecos DETECTADOS en los datos (chequeo 3).
SET NOCOUNT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @d DATETIME2(0) = DATEADD(HOUR, 5, CAST(CAST('$(DESDE)' AS DATE) AS DATETIME2(0))), @h DATETIME2(0) = DATEADD(HOUR, 5, CAST(CAST('$(HASTA)' AS DATE) AS DATETIME2(0)));
DECLARE @dias INT = DATEDIFF(DAY, @d, @h), @ok INT = 0, @fa INT = 0, @om INT = 0, @r INT, @r2 INT, @r3 INT, @txt NVARCHAR(600);
DECLARE @mes BIT = CASE WHEN @d <= '2026-07-01T05:00:00' AND @h >= '2026-08-01T05:00:00' THEN 1 ELSE 0 END;   -- rango = todo julio
DECLARE @j0 DATETIME2(0) = '2026-07-01T05:05:00', @j1 DATETIME2(0) = '2026-08-01T05:00:00';                     -- primera y ultima ventana de julio

CREATE TABLE #hu (caja VARCHAR(8) COLLATE DATABASE_DEFAULT NOT NULL, ini DATETIME2(0) NOT NULL, fin DATETIME2(0) NOT NULL, tipo CHAR(1) NOT NULL, causa TINYINT NULL);   -- los huecos de la cabecera de minado_S3_bloque3.sh
INSERT #hu (caja, ini, fin, tipo, causa) SELECT caja, ini, DATEADD(MINUTE, dur, ini), tipo, causa FROM (VALUES
 ('L6-C10', CAST('2026-07-01T14:10:00' AS DATETIME2(0)), 20, 'S', CAST(NULL AS TINYINT)), ('L1-C03', '2026-07-08T14:00:00', 45, 'E', 1), ('L1-C07', '2026-07-19T03:30:00', 120, 'E', 9),
 ('L2-C02', '2026-07-15T18:20:00', 30, 'S', NULL), ('L2-C09', '2026-07-28T09:00:00', 90, 'E', 1), ('L3-C05', '2026-07-04T22:00:00', 60, 'N', 4),
 ('L3-C01', '2026-07-29T12:45:00', 15, 'S', NULL), ('L4-C04', '2026-07-12T07:10:00', 105, 'E', 1), ('L5-C08', '2026-07-06T16:00:00', 75, 'E', 9),
 ('L5-C02', '2026-07-27T20:30:00', 40, 'N', 7), ('L6-C06', '2026-07-21T10:00:00', 120, 'E', 1)) v(caja, ini, dur, tipo, causa);
CREATE TABLE #rl (caja VARCHAR(8) COLLATE DATABASE_DEFAULT NOT NULL, ini DATETIME2(0) NOT NULL, fin DATETIME2(0) NOT NULL);   -- red local: lecturas reenviadas fin + 12 min (no son huecos)
INSERT #rl (caja, ini, fin) VALUES ('L2-C05', '2026-07-10T11:00:00', '2026-07-10T11:40:00'), ('L4-C08', '2026-07-25T16:30:00', '2026-07-25T17:00:00');
CREATE TABLE #cj (caja VARCHAR(8) COLLATE DATABASE_DEFAULT PRIMARY KEY, lnum TINYINT, nodo_num SMALLINT, ntomas INT);
INSERT #cj SELECT c.codigo, c.linea, n.nodo_num,
       (SELECT COUNT(*) FROM dbo.Tomas t JOIN dbo.TomaInversorHistorial h ON h.toma_id = t.toma_id AND h.hasta IS NULL AND h.equipo_id IN (SELECT equipo_id FROM dbo.EquiposCero) WHERE t.caja_id = c.caja_id)
FROM dbo.CajasInversores c JOIN dbo.AsignacionNodoCaja a ON a.caja_id = c.caja_id AND a.hasta IS NULL JOIN dbo.Nodos n ON n.nodo_id = a.nodo_id;
INSERT #hu (caja, ini, fin, tipo, causa) SELECT caja, '2026-07-23T15:00:00', '2026-07-23T15:35:00', 'P', 1 FROM #cj;   -- corte de planta: todas las cajas
CREATE TABLE #dias (d0 DATETIME2(0) PRIMARY KEY);
INSERT #dias SELECT TOP (@dias) DATEADD(DAY, ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1, @d) FROM sys.all_objects;
-- esperado por caja y dia
CREATE TABLE #ex (caja VARCHAR(8) COLLATE DATABASE_DEFAULT, lnum TINYINT, d0 DATETIME2(0), vn INT, vi INT);
--   faltan las ventanas de TODOS los huecos (S, E, N, P), en el nodo y en las tomas de la caja: las lecturas del inversor solo llegan al servidor por el nodo, asi que
--   aunque en S y N el inversor siga moviendo el motor no queda lectura (comprobado con los datos, 09/12) ni salto en los contadores (el 12 suma solo ventanas enviadas).
INSERT #ex SELECT c.caja, c.lnum, d.d0, 288 - ISNULL(o.m, 0), 288 - ISNULL(o.mi, 0)
FROM #cj c CROSS JOIN #dias d
OUTER APPLY (SELECT SUM(x.mm / 5) AS m, SUM(x.mm / 5) AS mi
             FROM (SELECT h.tipo, DATEDIFF(MINUTE, CASE WHEN h.ini > d.d0 THEN h.ini ELSE d.d0 END, CASE WHEN h.fin < DATEADD(DAY, 1, d.d0) THEN h.fin ELSE DATEADD(DAY, 1, d.d0) END) AS mm
                   FROM #hu h WHERE h.caja = c.caja AND h.ini < DATEADD(DAY, 1, d.d0) AND h.fin > d.d0) x) o;
UPDATE e SET vi = e.vi * c.ntomas FROM #ex e JOIN #cj c ON c.caja = e.caja;
-- toma -> linea (para lotes y calendario)
CREATE TABLE #tl (toma_num SMALLINT PRIMARY KEY, linea_id UNIQUEIDENTIFIER NOT NULL, caja VARCHAR(8) COLLATE DATABASE_DEFAULT NOT NULL);
INSERT #tl SELECT t.toma_num, c.linea_id, c.codigo FROM dbo.Tomas t JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id;
-- tomas con CERO vigente en cajas con nodo (las que deben enviar)
CREATE TABLE #tc (toma_num SMALLINT PRIMARY KEY, caja VARCHAR(8) COLLATE DATABASE_DEFAULT NOT NULL);
INSERT #tc SELECT DISTINCT t.toma_num, c.codigo FROM dbo.Tomas t JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id JOIN #cj j ON j.caja = c.codigo
WHERE EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial h WHERE h.toma_id = t.toma_id AND h.hasta IS NULL AND h.equipo_id IN (SELECT equipo_id FROM dbo.EquiposCero));
-- (b1b dejo en TomaInversorHistorial 120 tomas de punto 3-4 con el equipo MT-nnn de cada tramo de correa: no son CEROS y no tienen lecturas; todo «toma con CERO»
--  de este archivo es una toma cuyo equipo vigente esta en dbo.EquiposCero)
-- eventos CAMBIO_FRECUENCIA del rango (se usan en varios chequeos)
CREATE TABLE #cf (evento_id BIGINT PRIMARY KEY, toma_num SMALLINT, instante DATETIME2(1), antes INT, despues INT, motivo SMALLINT, origen_frecuencia VARCHAR(16));
INSERT #cf SELECT evento_id, toma_num, instante, valor_antes, valor_despues, motivo_valor_id, origen_frecuencia
FROM dbo.EventosInversor WHERE tipo = 'CAMBIO_FRECUENCIA' AND instante > @d AND instante <= @h;
DECLARE @ef INT = (SELECT COUNT(*) FROM #cf), @ec INT = (SELECT COUNT(*) FROM #cf WHERE motivo IS NOT NULL);

-- 1. LecturasNodo5min por linea y dia
CREATE TABLE #an (lnum TINYINT, d0 DATETIME2(0), n INT);
INSERT #an SELECT c.lnum, DATEADD(HOUR, 5, CAST(CAST(DATEADD(HOUR, -5, DATEADD(SECOND, -1, l.instante)) AS DATE) AS DATETIME2(0))), COUNT(*)
FROM dbo.LecturasNodo5min l JOIN #cj c ON c.nodo_num = l.nodo_num WHERE l.instante > @d AND l.instante <= @h
GROUP BY c.lnum, DATEADD(HOUR, 5, CAST(CAST(DATEADD(HOUR, -5, DATEADD(SECOND, -1, l.instante)) AS DATE) AS DATETIME2(0)));
SET @r = (SELECT COUNT(*) FROM (SELECT lnum, d0, SUM(vn) AS e FROM #ex GROUP BY lnum, d0) x LEFT JOIN #an a ON a.lnum = x.lnum AND a.d0 = x.d0 WHERE ISNULL(a.n, 0) <> x.e);
SET @r2 = (SELECT COUNT(*) FROM #an);
IF @r = 0 BEGIN PRINT 'OK    1 LecturasNodo5min por linea y dia = esperado (' + CAST(@r2 AS VARCHAR(9)) + ' pares linea-dia)'; SET @ok += 1; END
ELSE BEGIN PRINT 'FALLO 1 LecturasNodo5min: ' + CAST(@r AS VARCHAR(9)) + ' pares linea-dia distintos de lo esperado'; SET @fa += 1; END

-- 2. LecturasInversor5min por linea y dia
CREATE TABLE #ai (lnum TINYINT, d0 DATETIME2(0), n INT);
INSERT #ai SELECT c.lnum, DATEADD(HOUR, 5, CAST(CAST(DATEADD(HOUR, -5, DATEADD(SECOND, -1, l.instante)) AS DATE) AS DATETIME2(0))), COUNT(*)
FROM dbo.LecturasInversor5min l JOIN #tc tc ON tc.toma_num = l.toma_num JOIN #cj c ON c.caja = tc.caja   -- solo tomas con CERO (las 80 de las huerfanas se cuentan en el 4)
WHERE l.instante > @d AND l.instante <= @h
GROUP BY c.lnum, DATEADD(HOUR, 5, CAST(CAST(DATEADD(HOUR, -5, DATEADD(SECOND, -1, l.instante)) AS DATE) AS DATETIME2(0)));
SET @r = (SELECT COUNT(*) FROM (SELECT lnum, d0, SUM(vi) AS e FROM #ex GROUP BY lnum, d0) x LEFT JOIN #ai a ON a.lnum = x.lnum AND a.d0 = x.d0 WHERE ISNULL(a.n, 0) <> x.e);
SET @r2 = (SELECT SUM(n) FROM #ai);
IF @r = 0 BEGIN PRINT 'OK    2 LecturasInversor5min por linea y dia = esperado (' + CAST(@r2 AS VARCHAR(12)) + ' filas)'; SET @ok += 1; END
ELSE BEGIN PRINT 'FALLO 2 LecturasInversor5min: ' + CAST(@r AS VARCHAR(9)) + ' pares linea-dia distintos de lo esperado'; SET @fa += 1; END

-- 3. Huecos REALES: se detectan en los datos las ventanas faltantes de cada nodo y de cada toma con CERO dentro del rango (los bordes del rango
--    hacen de centinela, asi un nodo o toma sin nada tambien aparece). El conjunto detectado (caja, inicio, fin) debe ser exactamente el de la
--    cabecera del guion recortado al rango: ni uno de mas (hueco no previsto) ni uno de menos (en el nodo y en cada toma de la caja). Julio: 11.
CREATE TABLE #hx (caja VARCHAR(8) COLLATE DATABASE_DEFAULT, ini DATETIME2(0), fin DATETIME2(0), tipo CHAR(1));   -- esperado: (ini = ultima ventana enviada, fin = ultima faltante]
INSERT #hx SELECT caja, CASE WHEN ini > @d THEN ini ELSE @d END, CASE WHEN fin < @h THEN fin ELSE @h END, tipo FROM #hu WHERE ini < @h AND fin > @d;
CREATE TABLE #hd (fuente CHAR(1) COLLATE DATABASE_DEFAULT, num SMALLINT, caja VARCHAR(8) COLLATE DATABASE_DEFAULT, ini DATETIME2(0), fin DATETIME2(0));
;WITH s AS (SELECT c.caja, c.nodo_num AS num, l.instante FROM #cj c JOIN dbo.LecturasNodo5min l ON l.nodo_num = c.nodo_num WHERE l.instante > @d AND l.instante <= @h
            UNION ALL SELECT caja, nodo_num, @d FROM #cj UNION ALL SELECT caja, nodo_num, DATEADD(MINUTE, 5, @h) FROM #cj),
      g AS (SELECT caja, num, instante, LAG(instante) OVER (PARTITION BY num ORDER BY instante) AS p FROM s)
INSERT #hd SELECT 'N', num, caja, p, DATEADD(MINUTE, -5, instante) FROM g WHERE DATEDIFF(MINUTE, p, instante) > 5;
;WITH s AS (SELECT t.caja, t.toma_num AS num, l.instante FROM #tc t JOIN dbo.LecturasInversor5min l ON l.toma_num = t.toma_num WHERE l.instante > @d AND l.instante <= @h
            UNION ALL SELECT caja, toma_num, @d FROM #tc UNION ALL SELECT caja, toma_num, DATEADD(MINUTE, 5, @h) FROM #tc),
      g AS (SELECT caja, num, instante, LAG(instante) OVER (PARTITION BY num ORDER BY instante) AS p FROM s)
INSERT #hd SELECT 'T', num, caja, p, DATEADD(MINUTE, -5, instante) FROM g WHERE DATEDIFF(MINUTE, p, instante) > 5;
SET @r = (SELECT COUNT(*) FROM #hd d WHERE NOT EXISTS (SELECT 1 FROM #hx x WHERE x.caja = d.caja AND x.ini = d.ini AND x.fin = d.fin));   -- huecos no previstos
SET @r2 = (SELECT COUNT(*) FROM #hx x JOIN #cj c ON c.caja = x.caja
           WHERE NOT EXISTS (SELECT 1 FROM #hd d WHERE d.fuente = 'N' AND d.num = c.nodo_num AND d.ini = x.ini AND d.fin = x.fin))
        + (SELECT COUNT(*) FROM #hx x JOIN #tc t ON t.caja = x.caja
           WHERE NOT EXISTS (SELECT 1 FROM #hd d WHERE d.fuente = 'T' AND d.num = t.toma_num AND d.ini = x.ini AND d.fin = x.fin))
        + (SELECT COUNT(*) FROM #hx x WHERE NOT EXISTS (SELECT 1 FROM #cj c WHERE c.caja = x.caja));                                    -- previstos y no encontrados
SET @r3 = (SELECT COUNT(*) FROM #hd WHERE fuente = 'N');
SET @txt = (SELECT STRING_AGG(q.fuente + CAST(q.num AS VARCHAR(5)) + ' ' + q.caja + ' ' + CONVERT(VARCHAR(16), q.ini, 126) + ' +' + CAST(DATEDIFF(MINUTE, q.ini, q.fin) AS VARCHAR(6)) + 'min', '; ')
            FROM (SELECT TOP (5) d.* FROM #hd d WHERE NOT EXISTS (SELECT 1 FROM #hx x WHERE x.caja = d.caja AND x.ini = d.ini AND x.fin = d.fin) ORDER BY d.ini) q);
DECLARE @ht INT = (SELECT COUNT(*) FROM #hd WHERE fuente = 'T');
DECLARE @hs INT = (SELECT COUNT(*) FROM #hd d JOIN #hx x ON x.caja = d.caja AND x.ini = d.ini AND x.fin = d.fin WHERE d.fuente = 'N' AND x.tipo = 'S'),
        @he INT = (SELECT COUNT(*) FROM #hd d JOIN #hx x ON x.caja = d.caja AND x.ini = d.ini AND x.fin = d.fin WHERE d.fuente = 'N' AND x.tipo = 'E'),
        @hn INT = (SELECT COUNT(*) FROM #hd d JOIN #hx x ON x.caja = d.caja AND x.ini = d.ini AND x.fin = d.fin WHERE d.fuente = 'N' AND x.tipo = 'N'),
        @hp INT = (SELECT COUNT(*) FROM #hd d JOIN #hx x ON x.caja = d.caja AND x.ini = d.ini AND x.fin = d.fin WHERE d.fuente = 'N' AND x.tipo = 'P');
IF @r = 0 AND @r2 = 0 AND (@mes = 0 OR (@r3 = 71 AND (SELECT COUNT(DISTINCT caja) FROM #hd WHERE fuente = 'N') = 60 AND @hs = 3 AND @he = 6 AND @hn = 2 AND @hp = 60
                                        AND (SELECT SUM(DATEDIFF(MINUTE, ini, fin)) FROM #hd WHERE fuente = 'N') = 720 + 60 * 35))
BEGIN PRINT 'OK    3 huecos detectados en los datos = los de la cabecera del guion (' + CAST(@r3 AS VARCHAR(5)) + ' de nodo: S ' + CAST(@hs AS VARCHAR(3)) + ', E ' + CAST(@he AS VARCHAR(3)) + ', N '
            + CAST(@hn AS VARCHAR(3)) + ', corte de planta ' + CAST(@hp AS VARCHAR(3)) + ' cajas; ' + CAST(@ht AS VARCHAR(5)) + ' de toma), ningun otro'; SET @ok += 1; END
ELSE BEGIN PRINT 'FALLO 3 huecos: no previstos=' + CAST(@r AS VARCHAR(9)) + ' previstos sin detectar=' + CAST(@r2 AS VARCHAR(9)) + ' huecos de nodo=' + CAST(@r3 AS VARCHAR(5))
             + CASE WHEN @mes = 1 THEN ' (julio: 71 = S 3 + E 6 + N 2 + planta 60; ' + CAST(720 + 60 * 35 AS VARCHAR(6)) + ' min; obtenido S ' + CAST(@hs AS VARCHAR(3)) + ' E ' + CAST(@he AS VARCHAR(3)) + ' N ' + CAST(@hn AS VARCHAR(3)) + ' P ' + CAST(@hp AS VARCHAR(3)) + ')' ELSE '' END + ' ' + ISNULL(@txt, ''); SET @fa += 1; END

-- 4. Lecturas ajenas. Las unicas lecturas fuera de una toma con CERO son las de las 10 HUERFANAS (tomas con inversor y sin CERO: alguien conecto un CERO
--    «Disponible»): 10 tomas distintas x 8 ventanas (j = -1 parado, 0-5 marcha, 6 parado), sin tramos de correa ni receptores. Una huerfana asociada en la Bandeja
--    (bloque 4) lleva equipo_num en sus 6 ventanas de marcha; ese equipo debe ser el de su sesion ASOCIADA_A_MANO. Ninguna otra lectura con equipo sin toma.
CREATE TABLE #ho (toma_num SMALLINT, n INT, nmar INT, neq INT, eqmin INT, eqmax INT);
INSERT #ho SELECT l.toma_num, COUNT(*), SUM(CASE WHEN l.seg_marcha > 0 THEN 1 ELSE 0 END), COUNT(l.equipo_num), MIN(l.equipo_num), MAX(l.equipo_num)
FROM dbo.LecturasInversor5min l WHERE l.instante > @d AND l.instante <= @h
  AND NOT EXISTS (SELECT 1 FROM dbo.Tomas t JOIN dbo.TomaInversorHistorial h ON h.toma_id = t.toma_id AND h.hasta IS NULL AND h.equipo_id IN (SELECT equipo_id FROM dbo.EquiposCero) WHERE t.toma_num = l.toma_num)
GROUP BY l.toma_num;
DECLARE @nho INT = (SELECT COUNT(*) FROM #ho), @lho INT = (SELECT ISNULL(SUM(n), 0) FROM #ho),
        @hoq INT = (SELECT COUNT(*) FROM #ho WHERE neq > 0 AND (neq <> nmar OR eqmin <> eqmax
                    OR NOT EXISTS (SELECT 1 FROM dbo.SesionesMarcha s WHERE s.toma_num = #ho.toma_num AND s.estado = 'ASOCIADA_A_MANO' AND s.equipo_num = #ho.eqmin)));
SET @r = (SELECT COUNT(*) FROM dbo.LecturasInversor5min l WHERE l.instante > @d AND l.instante <= @h AND l.toma_num IN (SELECT toma_num FROM #ho) AND l.equipo_num IS NULL AND l.seg_marcha > 0)
       - (SELECT COUNT(*) FROM #ho WHERE neq = 0) * 6;    -- marcha sin equipo: solo las huerfanas sin asociar (6 ventanas cada una)
SET @r2 = (SELECT COUNT(*) FROM dbo.LecturasInversor5min l JOIN dbo.Equipos e ON e.equipo_num = l.equipo_num
           WHERE l.instante > @d AND l.instante <= @h AND NOT EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial h WHERE h.equipo_id = e.equipo_id AND h.hasta IS NULL)
             AND l.toma_num NOT IN (SELECT toma_num FROM #ho));
DECLARE @nasoc INT = (SELECT COUNT(*) FROM #ho WHERE neq > 0);
IF @hoq = 0 AND @r = 0 AND @r2 = 0 AND (SELECT COUNT(*) FROM #ho WHERE n <> 8 OR nmar <> 6) = 0 AND (@mes = 0 OR (@nho = 10 AND @lho = 80))
   AND (SELECT COUNT(DISTINCT nodo_num) FROM dbo.LecturasNodo5min WHERE instante > @d AND instante <= @h AND nodo_num NOT IN (SELECT nodo_num FROM #cj)) = 0
BEGIN PRINT 'OK    4 lecturas fuera de toma con CERO = ' + CAST(@nho AS VARCHAR(4)) + ' huerfanas x 8 ventanas (' + CAST(@lho AS VARCHAR(5)) + '; 6 en marcha); ' + CAST(@nasoc AS VARCHAR(3))
            + ' asociadas a mano con su equipo; 0 en tramos de correa ni receptores'; SET @ok += 1; END
ELSE BEGIN PRINT 'FALLO 4 lecturas ajenas: huerfanas=' + CAST(@nho AS VARCHAR(5)) + ' (esperado 10) lecturas=' + CAST(@lho AS VARCHAR(5)) + ' (80) asociacion incoherente=' + CAST(@hoq AS VARCHAR(5))
             + ' marcha sin equipo de mas=' + CAST(@r AS VARCHAR(9)) + ' equipo sin toma=' + CAST(@r2 AS VARCHAR(9)); SET @fa += 1; END

-- 5. 0 marcha con la linea apagada y 0 marcha sin lote vigente
SET @r = (SELECT COUNT(*) FROM dbo.LecturasInversor5min l JOIN dbo.Tomas t ON t.toma_num = l.toma_num JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
          JOIN dbo.CalendarioLineas cl ON cl.linea_id = c.linea_id AND cl.estado <> 'ACTIVA' AND l.instante > cl.desde AND (cl.hasta IS NULL OR l.instante <= cl.hasta)
          WHERE l.instante > @d AND l.instante <= @h AND l.seg_marcha > 0);
SET @r2 = (SELECT COUNT(*) FROM dbo.LecturasInversor5min l JOIN dbo.Tomas t ON t.toma_num = l.toma_num JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
          WHERE l.instante > @d AND l.instante <= @h AND l.seg_marcha > 0
            AND NOT EXISTS (SELECT 1 FROM dbo.ProduccionLotes pl WHERE pl.linea_id = c.linea_id AND pl.cancelado_en IS NULL
                            AND COALESCE(pl.inicio_vigente, pl.inicio_prog) <= DATEADD(MINUTE, -5, l.instante) AND COALESCE(pl.fin_vigente, pl.fin_prog) >= l.instante));
IF @r = 0 AND @r2 = 0 BEGIN PRINT 'OK    5 0 marcha en periodos APAGADA y 0 marcha sin lote'; SET @ok += 1; END
ELSE BEGIN PRINT 'FALLO 5 marcha en APAGADA=' + CAST(@r AS VARCHAR(9)) + ' sin lote=' + CAST(@r2 AS VARCHAR(9)); SET @fa += 1; END
SET @r = (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE instante > @d AND instante <= @h AND seg_marcha > 0);
SET @r2 = (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE instante > @d AND instante <= @h);
PRINT 'INFO   ventanas en marcha=' + CAST(@r AS VARCHAR(12)) + ' de ' + CAST(@r2 AS VARCHAR(12));

-- 6. % de CAMBIO_FRECUENCIA con motivo: el guion clasifica cada evento con H(evento_id) % 100 < 60, una binomial de p = 0,6.
--    Se exige |con motivo - 0,6 n| <= 3 sigma (sigma = raiz(0,24 n)), al menos uno con y uno sin motivo; con todo julio, exacto: 1.335 de 2.221 (era 1.339 de 2.222 antes de las senales del bloque 4: el corte de planta quita ventanas y los evento_id cambian la clasificacion por hash).
DECLARE @pc DECIMAL(5, 1) = CASE WHEN @ef = 0 THEN 0 ELSE 100.0 * @ec / @ef END;
IF @ef > 0 AND @ec > 0 AND @ec < @ef AND ABS(@ec - 0.6 * @ef) <= 3 * SQRT(0.24 * @ef) AND (@mes = 0 OR (@ef = 2221 AND @ec = 1335))
BEGIN PRINT 'OK    6 CAMBIO_FRECUENCIA=' + CAST(@ef AS VARCHAR(9)) + ' con motivo=' + CAST(@ec AS VARCHAR(9)) + ' (' + CAST(@pc AS VARCHAR(8)) + ' %, dentro de 60 % +- 3 sigma)'; SET @ok += 1; END
ELSE BEGIN PRINT 'FALLO 6 CAMBIO_FRECUENCIA=' + CAST(@ef AS VARCHAR(9)) + ' con motivo=' + CAST(@ec AS VARCHAR(9)) + ' (' + CAST(@pc AS VARCHAR(8)) + ' %, esperado 60 % +- '
             + CAST(CAST(CASE WHEN @ef = 0 THEN 0 ELSE 300 * SQRT(0.24 * @ef) / @ef END AS DECIMAL(5, 1)) AS VARCHAR(8)) + ' puntos' + CASE WHEN @mes = 1 THEN '; julio: 1335 de 2221' ELSE '' END + ')'; SET @fa += 1; END
SET @txt = (SELECT STRING_AGG(tipo + '=' + CAST(n AS VARCHAR(9)), ' ') FROM (SELECT tipo, COUNT(*) n FROM dbo.EventosInversor WHERE instante > @d AND instante <= @h GROUP BY tipo) q);
PRINT 'INFO   eventos del rango: ' + ISNULL(@txt, 'ninguno');

-- 7. Sesiones: toda ventana en marcha cae en una sesion de su toma; sin solapes por toma
SET @r2 = (SELECT COUNT(*) FROM dbo.SesionesMarcha WHERE inicio > @d AND inicio <= @h);
SET @r = (SELECT COUNT(*) FROM dbo.SesionesMarcha a JOIN dbo.SesionesMarcha b ON b.toma_num = a.toma_num AND b.sesion_id > a.sesion_id
          AND a.inicio < ISNULL(b.fin, '9999-12-31') AND b.inicio < ISNULL(a.fin, '9999-12-31') WHERE a.inicio > DATEADD(DAY, -1, @d) AND a.inicio <= @h);
SET @r3 = (SELECT COUNT(*) FROM dbo.LecturasInversor5min l WHERE l.instante > @d AND l.instante <= @h AND l.seg_marcha > 0
           AND NOT EXISTS (SELECT 1 FROM dbo.SesionesMarcha s WHERE s.toma_num = l.toma_num AND s.inicio < l.instante
                           AND l.instante <= DATEADD(SECOND, 300, ISNULL(s.fin, s.ultima_lectura))));
IF @r2 > 0 AND @r = 0 AND @r3 = 0 BEGIN PRINT 'OK    7 sesiones creadas=' + CAST(@r2 AS VARCHAR(9)) + ', 0 solapes por toma, 0 ventanas en marcha fuera de sesion'; SET @ok += 1; END
ELSE BEGIN PRINT 'FALLO 7 sesiones=' + CAST(@r2 AS VARCHAR(9)) + ' solapes=' + CAST(@r AS VARCHAR(9)) + ' ventanas en marcha sin sesion=' + CAST(@r3 AS VARCHAR(9)); SET @fa += 1; END

-- 8. RegistrosOriginales del rango: un lote (huella SHA-256 en record_id) por nodo y dia = 60 x dias, sin duplicados
CREATE TABLE #ro (dispositivo_id UNIQUEIDENTIFIER, record_id VARCHAR(100), nodo_num SMALLINT, primera DATETIME2(0));   -- received_time es la hora del servidor: el rango se toma de la primera ventana del lote
INSERT #ro SELECT r.dispositivo_id, r.record_id, n.nodo_num, TRY_CAST(JSON_VALUE(CAST(DECOMPRESS(r.payload_comprimido) AS NVARCHAR(MAX)), '$[0].instante') AS DATETIME2(0))
FROM dbo.RegistrosOriginales r JOIN dbo.Nodos n ON n.dispositivo_id = r.dispositivo_id JOIN #cj c ON c.nodo_num = n.nodo_num WHERE r.payload_comprimido IS NOT NULL AND r.record_id IS NOT NULL;
SET @r = (SELECT COUNT(*) FROM (SELECT dispositivo_id, record_id FROM #ro WHERE primera > @d AND primera <= @h GROUP BY dispositivo_id, record_id HAVING COUNT(*) > 1) x);
SET @r2 = (SELECT COUNT(*) FROM #ro WHERE primera > @d AND primera <= @h);
IF @r = 0 AND @r2 = 60 * @dias BEGIN PRINT 'OK    8 RegistrosOriginales del rango con huella sin duplicados (' + CAST(@r2 AS VARCHAR(9)) + ' lotes = 60 x ' + CAST(@dias AS VARCHAR(5)) + ' dias)'; SET @ok += 1; END
ELSE BEGIN PRINT 'FALLO 8 registros duplicados=' + CAST(@r AS VARCHAR(9)) + ' lotes del rango=' + CAST(@r2 AS VARCHAR(9)) + ' esperado ' + CAST(60 * @dias AS VARCHAR(9)); SET @fa += 1; END

-- 9. Sin duplicados por (instante, toma) ni (instante, nodo); provenance de los paquetes de minado
SET @r = (SELECT COUNT(*) FROM (SELECT instante, toma_num FROM dbo.LecturasInversor5min WHERE instante > @d AND instante <= @h GROUP BY instante, toma_num HAVING COUNT(*) > 1) x)
       + (SELECT COUNT(*) FROM (SELECT instante, nodo_num FROM dbo.LecturasNodo5min WHERE instante > @d AND instante <= @h GROUP BY instante, nodo_num HAVING COUNT(*) > 1) x)
       + (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE instante > @d AND instante <= @h AND origen <> 2);
IF @r = 0 BEGIN PRINT 'OK    9 sin ventanas duplicadas y origen = 2 (simulada) en todas las lecturas'; SET @ok += 1; END
ELSE BEGIN PRINT 'FALLO 9 duplicadas u origen distinto de 2: ' + CAST(@r AS VARCHAR(9)); SET @fa += 1; END

-- 10. Eventos FALLA / ALARMA / SOBRECARGA = lo que dicen las lecturas (inicios de falla y de alarma; ventanas sobre 100 %); REARME = FALLA cerradas;
--     codigo enlazado al catalogo. Con todo julio: exactamente lo que siembra el guion (5 FALLA, 5 REARME, 7 ALARMA, 3 SOBRECARGA).
DECLARE @nF INT, @nFc INT, @nR INT, @nA INT, @nS INT, @nSc INT, @lF INT, @lA INT, @lS INT, @sSin INT, @eSin INT;
SELECT @nF = ISNULL(SUM(CASE WHEN tipo = 'FALLA' THEN 1 END), 0), @nFc = ISNULL(SUM(CASE WHEN tipo = 'FALLA' AND fin IS NOT NULL THEN 1 END), 0),
       @nR = ISNULL(SUM(CASE WHEN tipo = 'REARME' THEN 1 END), 0), @nA = ISNULL(SUM(CASE WHEN tipo = 'ALARMA' THEN 1 END), 0),
       @nS = ISNULL(SUM(CASE WHEN tipo = 'SOBRECARGA' THEN 1 END), 0),
       @nSc = ISNULL(SUM(CASE WHEN tipo IN ('FALLA', 'ALARMA') AND codigo_falla_id IS NULL THEN 1 END), 0)
FROM dbo.EventosInversor WHERE instante > @d AND instante <= @h;
;WITH w AS (SELECT toma_num, instante, ISNULL(falla_codigo, 0) AS fc, ISNULL(alarma_codigo, 0) AS ac,
                   ISNULL(LAG(falla_codigo) OVER (PARTITION BY toma_num ORDER BY instante), 0) AS pfc,
                   ISNULL(LAG(alarma_codigo) OVER (PARTITION BY toma_num ORDER BY instante), 0) AS pac
            FROM dbo.LecturasInversor5min WHERE instante > DATEADD(HOUR, -2, @d) AND instante <= @h)
SELECT @lF = ISNULL(SUM(CASE WHEN fc > 0 AND pfc <> fc THEN 1 ELSE 0 END), 0), @lA = ISNULL(SUM(CASE WHEN ac > 0 AND pac <> ac THEN 1 ELSE 0 END), 0)
FROM w WHERE instante > @d;
SET @lS = (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE instante > @d AND instante <= @h AND sobrecarga_max_dpct > 1000);
SET @sSin = (SELECT COUNT(*) FROM dbo.LecturasInversor5min l WHERE l.instante > @d AND l.instante <= @h AND l.sobrecarga_max_dpct > 1000
             AND NOT EXISTS (SELECT 1 FROM dbo.EventosInversor e WHERE e.toma_num = l.toma_num AND e.instante = l.instante AND e.tipo = 'SOBRECARGA'));
SET @eSin = (SELECT COUNT(*) FROM dbo.EventosInversor e WHERE e.tipo = 'SOBRECARGA' AND e.instante > @d AND e.instante <= @h
             AND NOT EXISTS (SELECT 1 FROM dbo.LecturasInversor5min l WHERE l.toma_num = e.toma_num AND l.instante = e.instante AND l.sobrecarga_max_dpct > 1000));
IF @nR = @nFc AND @nF = @nFc AND @nSc = 0 AND @nF = @lF AND @nA = @lA AND @nS = @lS AND @sSin = 0 AND @eSin = 0
   AND (@mes = 0 OR (@nF = 5 AND @nR = 5 AND @nA = 7 AND @nS = 3))
BEGIN PRINT 'OK   10 FALLA=' + CAST(@nF AS VARCHAR(5)) + ' (cerradas ' + CAST(@nFc AS VARCHAR(5)) + ') REARME=' + CAST(@nR AS VARCHAR(5)) + ' ALARMA=' + CAST(@nA AS VARCHAR(5)) + ' SOBRECARGA=' + CAST(@nS AS VARCHAR(5))
            + ' = lecturas; 0 sin codigo del catalogo' + CASE WHEN @mes = 0 THEN ' [rango parcial: sin conteo exacto del mes]' ELSE '' END; SET @ok += 1; END
ELSE BEGIN PRINT 'FALLO 10 FALLA=' + CAST(@nF AS VARCHAR(5)) + '/lect ' + CAST(@lF AS VARCHAR(5)) + ' cerradas=' + CAST(@nFc AS VARCHAR(5)) + ' REARME=' + CAST(@nR AS VARCHAR(5))
             + ' ALARMA=' + CAST(@nA AS VARCHAR(5)) + '/lect ' + CAST(@lA AS VARCHAR(5)) + ' SOBRECARGA=' + CAST(@nS AS VARCHAR(5)) + '/lect ' + CAST(@lS AS VARCHAR(5))
             + ' sin evento=' + CAST(@sSin AS VARCHAR(5)) + ' sin lectura=' + CAST(@eSin AS VARCHAR(5)) + ' sin codigo=' + CAST(@nSc AS VARCHAR(5))
             + CASE WHEN @mes = 1 THEN ' (julio: 5 / 5 / 7 / 3)' ELSE '' END; SET @fa += 1; END

-- 11. Paros cortos. Se miden en los toma-dia "plenos": linea ACTIVA con lote vigente en las 288 ventanas (CalendarioLineas y ProduccionLotes del
--     bloque 2), 288 lecturas (sin hueco) y sin falla, alarma, sobrecarga ni temperatura > 65 C. Ahi el guion siempre deja ver el paro que sortea
--     (inicio en la ventana 20-269, 2-4 ventanas), asi que cada toma-dia pleno tiene 0 ventanas paradas o un solo bloque de 2-4 seguidas, y la
--     fraccion con paro es una binomial de p = 1/4 (H % 4 = 0): |fraccion - 0,25| <= 3 sigma, sigma = raiz(0,1875 / n), con n >= 30.
CREATE TABLE #w (t DATETIME2(0) PRIMARY KEY);
INSERT #w SELECT TOP (288 * @dias) DATEADD(MINUTE, 5 * ROW_NUMBER() OVER (ORDER BY (SELECT NULL)), @d) FROM sys.all_objects a CROSS JOIN sys.all_objects b;
CREATE TABLE #lw (linea_id UNIQUEIDENTIFIER, dia DATE, ok INT, PRIMARY KEY (linea_id, dia));
INSERT #lw SELECT x.linea_id, x.dia, SUM(x.ok)
FROM (SELECT l.linea_id, CAST(DATEADD(SECOND, -1, DATEADD(HOUR, -5, w.t)) AS DATE) AS dia,
             CASE WHEN EXISTS (SELECT 1 FROM dbo.CalendarioLineas c WHERE c.linea_id = l.linea_id AND c.estado = 'ACTIVA'
                               AND c.desde <= DATEADD(MINUTE, -5, w.t) AND (c.hasta IS NULL OR c.hasta >= w.t))
                   AND EXISTS (SELECT 1 FROM dbo.ProduccionLotes pl WHERE pl.linea_id = l.linea_id AND pl.cancelado_en IS NULL
                               AND COALESCE(pl.inicio_vigente, pl.inicio_prog) <= DATEADD(MINUTE, -5, w.t) AND COALESCE(pl.fin_vigente, pl.fin_prog) >= w.t) THEN 1 ELSE 0 END AS ok
      FROM (SELECT DISTINCT linea_id FROM #tl) l CROSS JOIN #w w) x
GROUP BY x.linea_id, x.dia;
CREATE TABLE #tp (toma_num SMALLINT, dia DATE, n INT, z INT, zmin DATETIME2(0), zmax DATETIME2(0), fc INT);
INSERT #tp SELECT l.toma_num, x.dia, COUNT(*), SUM(CASE WHEN l.seg_marcha = 0 THEN 1 ELSE 0 END),
       MIN(CASE WHEN l.seg_marcha = 0 THEN l.instante END), MAX(CASE WHEN l.seg_marcha = 0 THEN l.instante END),
       SUM(CASE WHEN ISNULL(l.falla_codigo, 0) > 0 OR ISNULL(l.alarma_codigo, 0) > 0 OR ISNULL(l.sobrecarga_max_dpct, 0) > 0 OR ISNULL(l.temp_motor_max_dc, 0) > 650 THEN 1 ELSE 0 END)
FROM dbo.LecturasInversor5min l JOIN #tc tc ON tc.toma_num = l.toma_num JOIN #tl tl ON tl.toma_num = l.toma_num
CROSS APPLY (SELECT CAST(DATEADD(SECOND, -1, DATEADD(HOUR, -5, l.instante)) AS DATE) AS dia) x
JOIN #lw lw ON lw.linea_id = tl.linea_id AND lw.dia = x.dia AND lw.ok = 288
WHERE l.instante > @d AND l.instante <= @h
GROUP BY l.toma_num, x.dia;
-- toma-dia de los escenarios de sedimentacion (arranque con pico > 1,5 x la corriente: 4,00 x): su paro de 35 min no es un paro corto y se prueba en el 30
CREATE TABLE #sd (toma_num SMALLINT, dia DATE, instante DATETIME2(0), prom INT, pico INT);
INSERT #sd SELECT l.toma_num, CAST(DATEADD(SECOND, -1, DATEADD(HOUR, -5, l.instante)) AS DATE), l.instante, l.corr_prom_ca, l.corr_pico_arranque_ca
FROM dbo.LecturasInversor5min l WHERE l.instante > @d AND l.instante <= @h AND l.arranques > 0 AND l.corr_pico_arranque_ca > 1.5 * l.corr_prom_ca;
DELETE #tp WHERE n <> 288 OR fc > 0 OR EXISTS (SELECT 1 FROM #sd s WHERE s.toma_num = #tp.toma_num AND s.dia = #tp.dia);
SET @r = (SELECT COUNT(*) FROM #tp);
SET @r2 = (SELECT COUNT(*) FROM #tp WHERE z > 0);
SET @r3 = (SELECT COUNT(*) FROM #tp WHERE z > 0 AND (z NOT BETWEEN 2 AND 4 OR DATEDIFF(MINUTE, zmin, zmax) <> 5 * (z - 1)));
DECLARE @pp DECIMAL(5, 1) = CASE WHEN @r = 0 THEN 0 ELSE 100.0 * @r2 / @r END,
        @pt DECIMAL(5, 1) = CASE WHEN @r = 0 THEN 0 ELSE 300 * SQRT(0.1875 / @r) END;
IF @r3 = 0 AND (@r < 30 OR ABS(1.0 * @r2 / NULLIF(@r, 0) - 0.25) <= 3 * SQRT(0.1875 / NULLIF(@r, 0)))
BEGIN PRINT 'OK   11 paros cortos en ' + CAST(@r2 AS VARCHAR(9)) + ' de ' + CAST(@r AS VARCHAR(9)) + ' toma-dia plenos (' + CAST(@pp AS VARCHAR(8)) + ' %, 25 +- ' + CAST(@pt AS VARCHAR(8))
            + '), todos de 2-4 ventanas seguidas' + CASE WHEN @r < 30 THEN ' [menos de 30 toma-dia plenos: sin prueba de proporcion]' ELSE '' END; SET @ok += 1; END
ELSE BEGIN PRINT 'FALLO 11 paros cortos en ' + CAST(@r2 AS VARCHAR(9)) + ' de ' + CAST(@r AS VARCHAR(9)) + ' toma-dia plenos (' + CAST(@pp AS VARCHAR(8)) + ' %, esperado 25 +- ' + CAST(@pt AS VARCHAR(8))
             + ') paradas que no son un bloque de 2-4 ventanas=' + CAST(@r3 AS VARCHAR(9)); SET @fa += 1; END

-- 12. Contadores = valor inicial + suma de las ventanas (kWh/100 Wh, horas/3600 s con redondeo < 1; arranques exactos); 0 incrementos en paro; monotonos
CREATE TABLE #ct (n INT, suma INT, paro INT, bajan INT, arr_mal INT);
;WITH w AS (SELECT toma_num, instante, seg_marcha, arranques, energia_wh, kwh_contador_dkwh AS k1, horas_oper_contador AS k2, horas_vent_contador AS k4, arranques_contador AS k3,
                   SUM(CAST(ISNULL(energia_wh, 0) AS BIGINT)) OVER (PARTITION BY toma_num ORDER BY instante ROWS UNBOUNDED PRECEDING) AS cw,
                   SUM(CAST(seg_marcha AS BIGINT)) OVER (PARTITION BY toma_num ORDER BY instante ROWS UNBOUNDED PRECEDING) AS cs,
                   SUM(CAST(arranques AS BIGINT)) OVER (PARTITION BY toma_num ORDER BY instante ROWS UNBOUNDED PRECEDING) AS ca,
                   FIRST_VALUE(kwh_contador_dkwh) OVER (PARTITION BY toma_num ORDER BY instante) AS f1, FIRST_VALUE(horas_oper_contador) OVER (PARTITION BY toma_num ORDER BY instante) AS f2,
                   FIRST_VALUE(horas_vent_contador) OVER (PARTITION BY toma_num ORDER BY instante) AS f4, FIRST_VALUE(arranques_contador) OVER (PARTITION BY toma_num ORDER BY instante) AS f3,
                   FIRST_VALUE(CAST(ISNULL(energia_wh, 0) AS BIGINT)) OVER (PARTITION BY toma_num ORDER BY instante) AS fe,
                   FIRST_VALUE(CAST(seg_marcha AS BIGINT)) OVER (PARTITION BY toma_num ORDER BY instante) AS fs,
                   FIRST_VALUE(CAST(arranques AS BIGINT)) OVER (PARTITION BY toma_num ORDER BY instante) AS fa,
                   LAG(kwh_contador_dkwh) OVER (PARTITION BY toma_num ORDER BY instante) AS q1, LAG(horas_oper_contador) OVER (PARTITION BY toma_num ORDER BY instante) AS q2,
                   LAG(horas_vent_contador) OVER (PARTITION BY toma_num ORDER BY instante) AS q4, LAG(arranques_contador) OVER (PARTITION BY toma_num ORDER BY instante) AS q3
            FROM dbo.LecturasInversor5min WHERE instante > @d AND instante <= @h)
INSERT #ct SELECT COUNT(*),
    SUM(CASE WHEN ABS((k1 - f1) - (cw - fe) / 100.0) >= 1 OR ABS((k2 - f2) - (cs - fs) / 3600.0) >= 1 OR ABS((k4 - f4) - (cs - fs) / 3600.0) >= 1 OR (k3 - f3) <> (ca - fa) THEN 1 ELSE 0 END),
    SUM(CASE WHEN seg_marcha = 0 AND (k1 <> q1 OR k2 <> q2 OR k4 <> q4 OR k3 <> q3) THEN 1 ELSE 0 END),
    SUM(CASE WHEN k1 < q1 OR k2 < q2 OR k4 < q4 OR k3 < q3 THEN 1 ELSE 0 END),
    SUM(CASE WHEN q3 IS NOT NULL AND (k3 - q3) <> arranques THEN 1 ELSE 0 END)
FROM w;
DECLARE @nfil INT = (SELECT n FROM #ct);
SELECT @r = suma, @r2 = paro FROM #ct; SET @r = ISNULL(@r, 0) + ISNULL((SELECT bajan FROM #ct), 0) + ISNULL((SELECT arr_mal FROM #ct), 0);
IF @nfil > 0 AND @r = 0 AND @r2 = 0
BEGIN PRINT 'OK   12 contadores = suma de ventanas en ' + CAST(@nfil AS VARCHAR(12)) + ' filas; 0 incrementos en paro; 0 bajadas; arranques exactos'; SET @ok += 1; END
ELSE BEGIN PRINT 'FALLO 12 contadores: fuera de suma/bajadas/arranques=' + CAST(@r AS VARCHAR(12)) + ' incrementos en paro=' + CAST(ISNULL(@r2, -1) AS VARCHAR(12)); SET @fa += 1; END

-- 13. Referencia de frecuencia: siempre 40-58 Hz; entre dos lecturas seguidas de una toma (tambien a traves de huecos y de dias) solo cambia en una
--     ventana EN MARCHA y cada cambio tiene su CAMBIO_FRECUENCIA con antes = referencia anterior y despues = nueva (y al reves: todo evento es un cambio
--     visto en marcha); saltos de 0,8-5 Hz; 0-3 cambios por toma-dia. Proporcion: el guion sortea 0/1/2/3 cambios con probabilidad 2/8, 3/8, 2/8, 1/8
--     (media 1,25, desviacion 0,968). En los toma-dia sin hueco con >= 96 ventanas en marcha (colisiones de ventana < 0,01) se exige media 1,25 +- 3 sigma/raiz(n)
--     (+0,01), fraccion sin cambios 0,25 +- 3 sigma y con 3 cambios 0,125 +- 3 sigma (+0,005), con n >= 100.
CREATE TABLE #fw (toma_num SMALLINT, instante DATETIME2(0), seg INT, r INT, pr INT, PRIMARY KEY (toma_num, instante));
INSERT #fw SELECT toma_num, instante, seg_marcha, frec_ref_chz, pr
FROM (SELECT toma_num, instante, seg_marcha, frec_ref_chz, LAG(frec_ref_chz) OVER (PARTITION BY toma_num ORDER BY instante) AS pr
      FROM dbo.LecturasInversor5min WHERE instante > DATEADD(DAY, -1, @d) AND instante <= @h) q
WHERE instante > @d;
DECLARE @f1 INT = (SELECT COUNT(*) FROM #fw WHERE r IS NULL OR r NOT BETWEEN 4000 AND 5800),
        @f2 INT = (SELECT COUNT(*) FROM #fw WHERE pr IS NOT NULL AND r <> pr AND seg = 0),
        @f3 INT = (SELECT COUNT(*) FROM #fw f WHERE f.pr IS NOT NULL AND f.r <> f.pr
                   AND NOT EXISTS (SELECT 1 FROM #cf c WHERE c.toma_num = f.toma_num AND c.instante = f.instante AND c.antes = f.pr AND c.despues = f.r)),
        @f4 INT = (SELECT COUNT(*) FROM #cf c
                   WHERE NOT EXISTS (SELECT 1 FROM #fw f WHERE f.toma_num = c.toma_num AND f.instante = c.instante AND f.seg > 0 AND f.pr = c.antes AND f.r = c.despues)),
        @f5 INT = (SELECT COUNT(*) FROM #cf WHERE ISNULL(antes, 0) = 0 OR ISNULL(despues, 0) = 0 OR ABS(despues - antes) NOT BETWEEN 80 AND 500),
        @mas3 INT = (SELECT COUNT(*) FROM (SELECT toma_num FROM #cf GROUP BY toma_num, CAST(DATEADD(SECOND, -1, DATEADD(HOUR, -5, CAST(instante AS DATETIME2(0)))) AS DATE) HAVING COUNT(*) > 3) x),
        @sube INT = (SELECT COUNT(*) FROM #cf WHERE despues > antes);
CREATE TABLE #cfd (toma_num SMALLINT, dia DATE, n INT, PRIMARY KEY (toma_num, dia));
INSERT #cfd SELECT toma_num, CAST(DATEADD(SECOND, -1, DATEADD(HOUR, -5, CAST(instante AS DATETIME2(0)))) AS DATE), COUNT(*) FROM #cf
GROUP BY toma_num, CAST(DATEADD(SECOND, -1, DATEADD(HOUR, -5, CAST(instante AS DATETIME2(0)))) AS DATE);
CREATE TABLE #cdist (toma_num SMALLINT, dia DATE, nc INT);
INSERT #cdist SELECT q.toma_num, q.dia, ISNULL(c.n, 0)
FROM (SELECT toma_num, CAST(DATEADD(SECOND, -1, DATEADD(HOUR, -5, instante)) AS DATE) AS dia FROM #fw
      GROUP BY toma_num, CAST(DATEADD(SECOND, -1, DATEADD(HOUR, -5, instante)) AS DATE)
      HAVING COUNT(*) = 288 AND SUM(CASE WHEN seg > 0 THEN 1 ELSE 0 END) >= 96) q
LEFT JOIN #cfd c ON c.toma_num = q.toma_num AND c.dia = q.dia;
DECLARE @cn INT = (SELECT COUNT(*) FROM #cdist), @cm FLOAT = (SELECT AVG(1.0 * nc) FROM #cdist),
        @c0 FLOAT = (SELECT AVG(CASE WHEN nc = 0 THEN 1.0 ELSE 0.0 END) FROM #cdist), @c3 FLOAT = (SELECT AVG(CASE WHEN nc = 3 THEN 1.0 ELSE 0.0 END) FROM #cdist);
DECLARE @dok BIT = CASE WHEN @cn < 100 THEN 1
                        WHEN ABS(@cm - 1.25) <= 3 * 0.968 / SQRT(@cn) + 0.01 AND ABS(@c0 - 0.25) <= 3 * SQRT(0.1875 / @cn)
                             AND ABS(@c3 - 0.125) <= 3 * SQRT(0.109375 / @cn) + 0.005 THEN 1 ELSE 0 END;
SET @txt = 'n=' + CAST(@cn AS VARCHAR(9)) + ' media=' + ISNULL(CAST(CAST(@cm AS DECIMAL(6, 3)) AS VARCHAR(9)), '-') + ' sin cambios=' + ISNULL(CAST(CAST(@c0 AS DECIMAL(6, 3)) AS VARCHAR(9)), '-')
         + ' con 3=' + ISNULL(CAST(CAST(@c3 AS DECIMAL(6, 3)) AS VARCHAR(9)), '-');
IF @f1 = 0 AND @f2 = 0 AND @f3 = 0 AND @f4 = 0 AND @f5 = 0 AND @mas3 = 0 AND @ef > 0 AND @sube BETWEEN 0.25 * @ef AND 0.75 * @ef AND @dok = 1
BEGIN PRINT 'OK   13 frecuencia: ref 40-58 Hz, conservada en paro, ' + CAST(@ef AS VARCHAR(9)) + ' cambios todos en marcha y = lecturas, saltos 0,8-5 Hz, <= 3 por toma-dia; reparto ' + @txt
            + CASE WHEN @cn < 100 THEN ' [n < 100: sin prueba de reparto]' ELSE '' END; SET @ok += 1; END
ELSE BEGIN PRINT 'FALLO 13 frecuencia: fuera de 40-58 Hz=' + CAST(@f1 AS VARCHAR(9)) + ' cambia en paro=' + CAST(@f2 AS VARCHAR(9)) + ' cambio sin evento=' + CAST(@f3 AS VARCHAR(9))
             + ' evento sin cambio en marcha=' + CAST(@f4 AS VARCHAR(9)) + ' saltos fuera de 0,8-5 Hz o con 0=' + CAST(@f5 AS VARCHAR(9)) + ' toma-dia con > 3=' + CAST(@mas3 AS VARCHAR(9))
             + ' suben=' + CAST(@sube AS VARCHAR(9)) + ' de ' + CAST(@ef AS VARCHAR(9)) + '; reparto ' + @txt + ' (esperado media 1,25, 0,25 sin cambios, 0,125 con 3)'; SET @fa += 1; END

-- 14. Electricas, con el motor de SU toma (TomaInversorHistorial vigente -> Motores; un CERO doble tiene dos tomas y dos motores):
--     motor de 440 V con fp y corriente de placa; en marcha: tension de salida = ROUND(440 x f/60) (+-1 dV), f prom = ref +-0,03 Hz,
--     potencia = ROUND(1,732 x V x I x fp del motor) (+-1 W), corriente <= nominal de placa; pot_max = 1,08 x pot y energia = pot x seg/3600 (+-1);
--     bus DC 602-638 V con minimo = prom - 6 (marcha) o - 2 (paro); en paro corriente, tension, potencia, energia y frecuencia 0;
--     pico de arranque entre 1,10 y 1,40 x corriente de trabajo (+-1 cA) y siempre mayor que ella; solo en ventanas con arranque;
--     ARRANQUE = ventanas con arranque, uno a uno (valor_despues = pico); temperatura > 65 C en episodios de 6 ventanas seguidas de 66-71 C (julio: 3).
--     CEROS dobles: 24 equipos con dos tomas vigentes y dos motores distintos (bloque 1), y sus lecturas pasan la misma prueba de potencia.
DECLARE @n_bj INT, @e_v INT, @e_bus INT, @e_pot INT, @e_en INT, @e_paro INT, @e_in INT, @e_pico INT, @n14 INT;
SELECT @n14 = COUNT(*),
       @e_v = SUM(CASE WHEN l.seg_marcha > 0 AND (ABS(ISNULL(l.volt_sal_prom_dv, -9) - ROUND(4400.0 * l.frec_prom_chz / 6000.0, 0)) > 1
                                                  OR ABS(ISNULL(l.frec_prom_chz, -9) - l.frec_ref_chz) > 3) THEN 1 ELSE 0 END),
       -- bus DC: normal 602-638 con minimo = prom - 6 (marcha) o - 2 (paro); bajon (minimo < 85 % del promedio, el umbral): promedio 594-630 y minimo = 72 % del promedio
       @e_bus = SUM(CASE WHEN l.bus_dc_min_v < 0.85 * l.bus_dc_prom_v THEN CASE WHEN l.bus_dc_prom_v BETWEEN 594 AND 630 AND ABS(l.bus_dc_min_v - ROUND(0.72 * l.bus_dc_prom_v, 0)) <= 1 THEN 0 ELSE 1 END
                         WHEN ISNULL(l.bus_dc_prom_v, 0) NOT BETWEEN 602 AND 638
                           OR ISNULL(l.bus_dc_min_v, 0) <> l.bus_dc_prom_v - CASE WHEN l.seg_marcha > 0 THEN 6 ELSE 2 END THEN 1 ELSE 0 END),
       @n_bj = SUM(CASE WHEN l.bus_dc_min_v < 0.85 * l.bus_dc_prom_v THEN 1 ELSE 0 END),
       @e_pot = SUM(CASE WHEN l.seg_marcha > 0 AND (m.factor_potencia IS NULL
                           OR ABS(ISNULL(l.pot_prom_w, -9) - ROUND(1.732 * (l.volt_sal_prom_dv / 10.0) * (l.corr_prom_ca / 100.0) * CAST(m.factor_potencia AS FLOAT), 0)) > 1) THEN 1 ELSE 0 END),
       @e_en = SUM(CASE WHEN ABS(ISNULL(l.pot_max_w, -9) - ROUND(CAST(l.pot_prom_w AS INT) * 1.08, 0)) > 1
                          OR ABS(ISNULL(l.energia_wh, -9) - ROUND(CAST(l.pot_prom_w AS INT) * l.seg_marcha / 3600.0, 0)) > 1 THEN 1 ELSE 0 END),
       @e_paro = SUM(CASE WHEN l.seg_marcha = 0 AND (ISNULL(l.corr_prom_ca, -1) <> 0 OR ISNULL(l.volt_sal_prom_dv, -1) <> 0 OR ISNULL(l.pot_prom_w, -1) <> 0
                                                     OR ISNULL(l.energia_wh, -1) <> 0 OR ISNULL(l.frec_prom_chz, -1) <> 0) THEN 1 ELSE 0 END),
       @e_in = SUM(CASE WHEN l.seg_marcha > 0 AND (m.corriente_nominal_a IS NULL OR ISNULL(l.corr_prom_ca, 0) <= 0 OR l.corr_prom_ca > 100 * m.corriente_nominal_a) THEN 1 ELSE 0 END),
       -- pico tipico 1,10-1,40 x; el de un escenario de sedimentacion es 4,00 x (los 4 de #sd, probados en el 30)
       @e_pico = SUM(CASE WHEN l.arranques > 0 AND (l.corr_pico_arranque_ca IS NULL OR ISNULL(l.corr_prom_ca, 0) <= 0 OR l.corr_pico_arranque_ca <= l.corr_prom_ca
                                                   OR (l.corr_pico_arranque_ca < ROUND(1.10 * l.corr_prom_ca, 0) - 1
                                                    OR l.corr_pico_arranque_ca > ROUND(1.40 * l.corr_prom_ca, 0) + 1)
                                                   AND sd.toma_num IS NULL) THEN 1
                          WHEN l.arranques = 0 AND l.corr_pico_arranque_ca IS NOT NULL THEN 1 ELSE 0 END)
FROM dbo.LecturasInversor5min l
JOIN dbo.Tomas t ON t.toma_num = l.toma_num
LEFT JOIN dbo.TomaInversorHistorial h ON h.toma_id = t.toma_id AND h.equipo_id IN (SELECT equipo_id FROM dbo.EquiposCero) AND h.desde <= l.instante AND (h.hasta IS NULL OR h.hasta > l.instante)   -- motor vigente en el instante
LEFT JOIN dbo.Motores m ON m.motor_id = h.motor_id
LEFT JOIN #sd sd ON sd.toma_num = l.toma_num AND sd.instante = l.instante AND ABS(sd.pico - ROUND(4.0 * sd.prom, 0)) <= 1
WHERE l.instante > @d AND l.instante <= @h
  AND h.historial_id IS NOT NULL;   -- las huerfanas (sin CERO) se prueban aparte
-- Huerfanas (tomas sin CERO): fp y corriente de placa de un CERO sin toma (el «Disponible» que se conecto): en marcha, potencia = ROUND(1,732 x V x I x fp) con el
-- motor de algun CERO sin toma vigente y corriente <= su placa; tension = ROUND(440 x f/60); bus DC normal; en paro todo 0.
DECLARE @ho_pot INT = (SELECT COUNT(*) FROM dbo.LecturasInversor5min l
        WHERE l.instante > @d AND l.instante <= @h AND l.seg_marcha > 0
          AND NOT EXISTS (SELECT 1 FROM dbo.Tomas t JOIN dbo.TomaInversorHistorial h ON h.toma_id = t.toma_id AND h.equipo_id IN (SELECT equipo_id FROM dbo.EquiposCero) AND h.desde <= l.instante AND (h.hasta IS NULL OR h.hasta > l.instante) WHERE t.toma_num = l.toma_num)
          AND (ABS(ISNULL(l.volt_sal_prom_dv, -9) - ROUND(4400.0 * l.frec_prom_chz / 6000.0, 0)) > 1
               OR NOT EXISTS (SELECT 1 FROM dbo.EquiposCero e JOIN dbo.EquipoMotorHistorial mh ON mh.equipo_id = e.equipo_id AND mh.fecha_fin IS NULL JOIN dbo.Motores m ON m.motor_id = mh.motor_id
                              WHERE NOT EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial h2 WHERE h2.equipo_id = e.equipo_id AND h2.hasta IS NULL)
                                AND ABS(ISNULL(l.pot_prom_w, -9) - ROUND(1.732 * (l.volt_sal_prom_dv / 10.0) * (l.corr_prom_ca / 100.0) * CAST(m.factor_potencia AS FLOAT), 0)) <= 1
                                AND l.corr_prom_ca <= 100 * m.corriente_nominal_a))),
        @ho_paro INT = (SELECT COUNT(*) FROM dbo.LecturasInversor5min l
        WHERE l.instante > @d AND l.instante <= @h AND l.seg_marcha = 0
          AND NOT EXISTS (SELECT 1 FROM dbo.Tomas t JOIN dbo.TomaInversorHistorial h ON h.toma_id = t.toma_id AND h.equipo_id IN (SELECT equipo_id FROM dbo.EquiposCero) AND h.desde <= l.instante AND (h.hasta IS NULL OR h.hasta > l.instante) WHERE t.toma_num = l.toma_num)
          AND (ISNULL(l.corr_prom_ca, -1) <> 0 OR ISNULL(l.pot_prom_w, -1) <> 0 OR ISNULL(l.energia_wh, -1) <> 0 OR ISNULL(l.bus_dc_prom_v, 0) NOT BETWEEN 602 AND 638));
DECLARE @e_mot INT = (SELECT COUNT(*) FROM #tc tc JOIN dbo.Tomas t ON t.toma_num = tc.toma_num
                      JOIN dbo.TomaInversorHistorial h ON h.toma_id = t.toma_id AND h.hasta IS NULL AND h.equipo_id IN (SELECT equipo_id FROM dbo.EquiposCero)
                      LEFT JOIN dbo.Motores m ON m.motor_id = h.motor_id
                      WHERE m.motor_id IS NULL OR m.factor_potencia IS NULL OR m.factor_potencia NOT BETWEEN 0.50 AND 1.00
                         OR ISNULL(m.voltaje_trabajo_v, m.voltaje_nominal_v) <> 440 OR m.corriente_nominal_a IS NULL);
CREATE TABLE #dob (equipo_id UNIQUEIDENTIFIER, ntomas INT, nmot INT, nfp INT);
INSERT #dob SELECT h.equipo_id, COUNT(*), COUNT(DISTINCT h.motor_id), COUNT(DISTINCT m.factor_potencia)
FROM dbo.TomaInversorHistorial h JOIN dbo.Tomas t ON t.toma_id = h.toma_id JOIN #tc tc ON tc.toma_num = t.toma_num LEFT JOIN dbo.Motores m ON m.motor_id = h.motor_id
WHERE h.hasta IS NULL AND h.equipo_id IN (SELECT equipo_id FROM dbo.EquiposCero) GROUP BY h.equipo_id;
DECLARE @ndob INT = (SELECT COUNT(*) FROM #dob WHERE ntomas = 2 AND nmot = 2), @dmal INT = (SELECT COUNT(*) FROM #dob WHERE ntomas > 2 OR (ntomas = 2 AND nmot <> 2)),
        @dfp INT = (SELECT COUNT(*) FROM #dob WHERE ntomas = 2 AND nfp = 2);
DECLARE @ldob INT = (SELECT COUNT(*) FROM dbo.LecturasInversor5min l JOIN dbo.Tomas t ON t.toma_num = l.toma_num
                     JOIN dbo.TomaInversorHistorial h ON h.toma_id = t.toma_id AND h.hasta IS NULL AND h.equipo_id IN (SELECT equipo_id FROM dbo.EquiposCero)
                     JOIN #dob b ON b.equipo_id = h.equipo_id AND b.ntomas = 2
                     WHERE l.instante > @d AND l.instante <= @h AND l.seg_marcha > 0);
DECLARE @nar INT = (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE instante > @d AND instante <= @h AND arranques > 0);
DECLARE @nae INT = (SELECT COUNT(*) FROM dbo.EventosInversor WHERE tipo = 'ARRANQUE' AND instante > @d AND instante <= @h);
DECLARE @ae1 INT = (SELECT COUNT(*) FROM dbo.LecturasInversor5min l WHERE l.instante > @d AND l.instante <= @h AND l.arranques > 0
                    AND NOT EXISTS (SELECT 1 FROM dbo.EventosInversor e WHERE e.tipo = 'ARRANQUE' AND e.toma_num = l.toma_num AND e.instante = l.instante
                                    AND e.valor_despues = l.corr_pico_arranque_ca)),
        @ae2 INT = (SELECT COUNT(*) FROM dbo.EventosInversor e WHERE e.tipo = 'ARRANQUE' AND e.instante > @d AND e.instante <= @h
                    AND NOT EXISTS (SELECT 1 FROM dbo.LecturasInversor5min l WHERE l.toma_num = e.toma_num AND l.instante = e.instante AND l.arranques > 0));
CREATE TABLE #tep (toma_num SMALLINT, dia DATE, n INT, mn DATETIME2(0), mx DATETIME2(0), fuera INT);
INSERT #tep SELECT toma_num, CAST(DATEADD(SECOND, -1, DATEADD(HOUR, -5, instante)) AS DATE), COUNT(*), MIN(instante), MAX(instante),
       SUM(CASE WHEN temp_motor_max_dc NOT BETWEEN 660 AND 710 THEN 1 ELSE 0 END)
FROM dbo.LecturasInversor5min WHERE instante > @d AND instante <= @h AND temp_motor_max_dc > 650
GROUP BY toma_num, CAST(DATEADD(SECOND, -1, DATEADD(HOUR, -5, instante)) AS DATE);
DECLARE @te INT = (SELECT COUNT(*) FROM #tep), @teb INT = (SELECT COUNT(*) FROM #tep WHERE n <> 6 OR DATEDIFF(MINUTE, mn, mx) <> 25 OR fuera > 0);
DECLARE @rt INT = (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE instante > @d AND instante <= @h AND (temp_motor_max_dc IS NULL OR temp_motor_max_dc < 0 OR temp_motor_max_dc > 800));
DECLARE @nsd INT = (SELECT COUNT(*) FROM #sd);
IF @n14 > 0 AND @e_v = 0 AND @e_bus = 0 AND @e_pot = 0 AND @e_en = 0 AND @e_paro = 0 AND @e_in = 0 AND @e_pico = 0 AND @e_mot = 0 AND @ho_pot = 0 AND @ho_paro = 0
   AND @dfp = 24 AND (@mes = 0 OR (SELECT COUNT(*) FROM #sd) = 4) AND @ndob = 24 AND @dmal = 0 AND @ldob > 0 AND @nar > 0 AND @nae = @nar AND @ae1 = 0 AND @ae2 = 0 AND @rt = 0 AND @teb = 0 AND (@mes = 0 OR @te = 3)
BEGIN PRINT 'OK   14 440 V: tension, bus DC, potencia con el fp del motor de cada toma (CEROS dobles=' + CAST(@ndob AS VARCHAR(4)) + ', ' + CAST(@dfp AS VARCHAR(4)) + ' con fp distinto por motor; '
            + CAST(@ldob AS VARCHAR(9)) + ' ventanas), bajones de bus DC al 72 % en ' + CAST(@n_bj AS VARCHAR(5)) + ' ventanas-toma, huerfanas con el fp de un CERO sin toma, corriente <= placa, pico 1,10-1,40x (' + CAST(@nsd AS VARCHAR(3)) + ' de sedimentacion a 4,00x; ' + CAST(@nar AS VARCHAR(9)) + ' arranques = eventos ARRANQUE); temp. motor > 65 C en '
            + CAST(@te AS VARCHAR(4)) + ' episodios de 6 ventanas'; SET @ok += 1; END
ELSE BEGIN PRINT 'FALLO 14 electricas: tension/frec=' + CAST(ISNULL(@e_v, -1) AS VARCHAR(9)) + ' bus DC=' + CAST(ISNULL(@e_bus, -1) AS VARCHAR(9)) + ' potencia=' + CAST(ISNULL(@e_pot, -1) AS VARCHAR(9))
             + ' pot_max/energia=' + CAST(ISNULL(@e_en, -1) AS VARCHAR(9)) + ' paro no nulo=' + CAST(ISNULL(@e_paro, -1) AS VARCHAR(9)) + ' corriente > placa=' + CAST(ISNULL(@e_in, -1) AS VARCHAR(9))
             + ' pico=' + CAST(ISNULL(@e_pico, -1) AS VARCHAR(9)) + ' huerfanas potencia=' + CAST(ISNULL(@ho_pot, -1) AS VARCHAR(9)) + ' huerfanas paro=' + CAST(ISNULL(@ho_paro, -1) AS VARCHAR(9)) + ' picos 4,00x=' + CAST(@nsd AS VARCHAR(5)) + ' (4) CEROS con fp distinto=' + CAST(@dfp AS VARCHAR(5)) + ' (24)' + ' tomas con motor sin placa o no 440 V=' + CAST(@e_mot AS VARCHAR(5)) + ' CEROS dobles=' + CAST(@ndob AS VARCHAR(4))
             + ' (esperado 24, mal formados=' + CAST(@dmal AS VARCHAR(4)) + ', ventanas=' + CAST(@ldob AS VARCHAR(9)) + ') arranques=' + CAST(@nar AS VARCHAR(9)) + ' eventos ARRANQUE=' + CAST(@nae AS VARCHAR(9))
             + ' (sin evento=' + CAST(@ae1 AS VARCHAR(9)) + ' sin lectura=' + CAST(@ae2 AS VARCHAR(9)) + ') temp fuera de 0-80 C=' + CAST(@rt AS VARCHAR(9))
             + ' episodios > 65 C=' + CAST(@te AS VARCHAR(4)) + ' mal formados=' + CAST(@teb AS VARCHAR(4)) + CASE WHEN @mes = 1 THEN ' (julio: 3)' ELSE '' END; SET @fa += 1; END

-- 15. Nodo: RSSI prom -90..-30 dBm y minimo <= promedio; seg_sin_red 0-300 y > 0 solo (y siempre) con reconexion; reconexiones 0-1, errores Modbus 0-3, cola 0.
--     Tasas (sorteo del guion por ventana): reconexion p = 1/3000 y errores Modbus p = 1/1500, cada una dentro de n p +- (3 raiz(n p) + 1).
--     Por nodo (>= 288 ventanas): RSSI = base del nodo +-4 dB, asi que max - min del promedio = 8 y la media del nodo cae en -74..-51.
DECLARE @nn INT, @n1 INT, @n2 INT, @n3 INT, @rc INT, @me INT;
SELECT @nn = COUNT(*),
       @n1 = ISNULL(SUM(CASE WHEN rssi_prom_dbm IS NULL OR rssi_min_dbm IS NULL OR rssi_prom_dbm NOT BETWEEN -90 AND -30 OR rssi_min_dbm > rssi_prom_dbm THEN 1 ELSE 0 END), 0),
       @n2 = ISNULL(SUM(CASE WHEN seg_sin_red < 0 OR seg_sin_red > 300 OR (seg_sin_red > 0 AND reconexiones = 0) OR (reconexiones > 0 AND seg_sin_red = 0) THEN 1 ELSE 0 END), 0),
       @n3 = ISNULL(SUM(CASE WHEN reconexiones > 1 OR modbus_errores NOT BETWEEN 0 AND 3 OR cola <> 0 THEN 1 ELSE 0 END), 0),
       @rc = ISNULL(SUM(CASE WHEN reconexiones > 0 THEN 1 ELSE 0 END), 0), @me = ISNULL(SUM(CASE WHEN modbus_errores > 0 THEN 1 ELSE 0 END), 0)
FROM dbo.LecturasNodo5min WHERE instante > @d AND instante <= @h;
DECLARE @n4 INT = (SELECT COUNT(*) FROM (SELECT nodo_num FROM dbo.LecturasNodo5min WHERE instante > @d AND instante <= @h GROUP BY nodo_num
                                        HAVING COUNT(*) >= 288 AND (MAX(rssi_prom_dbm) - MIN(rssi_prom_dbm) <> 8 OR AVG(1.0 * rssi_prom_dbm) NOT BETWEEN -74 AND -51)) x);
IF @nn > 0 AND @n1 = 0 AND @n2 = 0 AND @n3 = 0 AND @n4 = 0
   AND ABS(@rc - @nn / 3000.0) <= 3 * SQRT(@nn / 3000.0) + 1 AND ABS(@me - @nn / 1500.0) <= 3 * SQRT(@nn / 1500.0) + 1
BEGIN PRINT 'OK   15 nodo: RSSI y seg_sin_red en rango; reconexiones=' + CAST(@rc AS VARCHAR(9)) + ' (esperado ' + CAST(CAST(@nn / 3000.0 AS DECIMAL(9, 1)) AS VARCHAR(12)) + ') ventanas con errores Modbus='
            + CAST(@me AS VARCHAR(9)) + ' (esperado ' + CAST(CAST(@nn / 1500.0 AS DECIMAL(9, 1)) AS VARCHAR(12)) + ') de ' + CAST(@nn AS VARCHAR(9)); SET @ok += 1; END
ELSE BEGIN PRINT 'FALLO 15 nodo: RSSI fuera o min > prom=' + CAST(ISNULL(@n1, -1) AS VARCHAR(9)) + ' seg_sin_red incoherente=' + CAST(ISNULL(@n2, -1) AS VARCHAR(9)) + ' reconex/Modbus/cola fuera=' + CAST(ISNULL(@n3, -1) AS VARCHAR(9))
             + ' nodos con RSSI anomalo=' + CAST(@n4 AS VARCHAR(5)) + ' reconexiones=' + CAST(ISNULL(@rc, -1) AS VARCHAR(9)) + '/' + CAST(CAST(ISNULL(@nn, 0) / 3000.0 AS DECIMAL(9, 1)) AS VARCHAR(12))
             + ' Modbus=' + CAST(ISNULL(@me, -1) AS VARCHAR(9)) + '/' + CAST(CAST(ISNULL(@nn, 0) / 1500.0 AS DECIMAL(9, 1)) AS VARCHAR(12)); SET @fa += 1; END

-- 16. origen_frecuencia = DESCONOCIDO en TODOS los eventos de la tabla, sin filtrar por fecha (dec. 45: hoy no hay registro del GA500 que diga la fuente)
SET @r = (SELECT COUNT(*) FROM dbo.EventosInversor WHERE origen_frecuencia <> 'DESCONOCIDO');
SET @r2 = (SELECT COUNT(*) FROM dbo.EventosInversor);
IF @r = 0 AND @r2 > 0 BEGIN PRINT 'OK   16 origen_frecuencia = DESCONOCIDO en los ' + CAST(@r2 AS VARCHAR(9)) + ' eventos de la tabla'; SET @ok += 1; END
ELSE BEGIN PRINT 'FALLO 16 eventos con origen_frecuencia distinto de DESCONOCIDO=' + CAST(@r AS VARCHAR(9)) + ' de ' + CAST(@r2 AS VARCHAR(9)); SET @fa += 1; END

-- 17. frec_cambios de la lectura = CAMBIO_FRECUENCIA de esa toma y ventana (en las dos direcciones); toda sesion con un cambio tiene frec_cambios > 0.
--     Se excluye la primera ventana tras un hueco a proposito (un cambio sorteado dentro del hueco aparece al volver; se informa aparte).
CREATE TABLE #trh (toma_num SMALLINT, t DATETIME2(0));
INSERT #trh SELECT tl.toma_num, DATEADD(MINUTE, 5, h.fin) FROM #hu h JOIN #tl tl ON tl.caja = h.caja;
SET @r = (SELECT COUNT(*) FROM dbo.LecturasInversor5min l WHERE l.instante > @d AND l.instante <= @h AND ISNULL(l.frec_cambios, 0) > 0
          AND NOT EXISTS (SELECT 1 FROM #cf c WHERE c.toma_num = l.toma_num AND c.instante = l.instante)
          AND NOT EXISTS (SELECT 1 FROM #trh x WHERE x.toma_num = l.toma_num AND x.t = l.instante));
SET @r2 = (SELECT COUNT(*) FROM #cf c
           WHERE NOT EXISTS (SELECT 1 FROM dbo.LecturasInversor5min l WHERE l.toma_num = c.toma_num AND l.instante = c.instante AND ISNULL(l.frec_cambios, 0) > 0)
             AND NOT EXISTS (SELECT 1 FROM #trh x WHERE x.toma_num = c.toma_num AND x.t = c.instante));
SET @r3 = (SELECT COUNT(*) FROM #cf c
           WHERE NOT EXISTS (SELECT 1 FROM #trh x WHERE x.toma_num = c.toma_num AND x.t = c.instante)
             AND NOT EXISTS (SELECT 1 FROM dbo.SesionesMarcha s WHERE s.toma_num = c.toma_num AND s.inicio < c.instante
                             AND c.instante <= DATEADD(SECOND, 300, ISNULL(s.fin, s.ultima_lectura)) AND s.frec_cambios > 0));
DECLARE @fcl INT = (SELECT ISNULL(SUM(CAST(frec_cambios AS INT)), 0) FROM dbo.LecturasInversor5min WHERE instante > @d AND instante <= @h),
        @trh INT = (SELECT COUNT(*) FROM #cf c JOIN #trh x ON x.toma_num = c.toma_num AND x.t = c.instante);
IF @r = 0 AND @r2 = 0 AND @r3 = 0 AND @fcl > 0
BEGIN PRINT 'OK   17 frec_cambios: ' + CAST(@fcl AS VARCHAR(9)) + ' en lecturas, coherente con ' + CAST(@ef AS VARCHAR(9)) + ' CAMBIO_FRECUENCIA; 0 cambios en sesion con frec_cambios = 0 (tras hueco: ' + CAST(@trh AS VARCHAR(5)) + ')'; SET @ok += 1; END
ELSE BEGIN PRINT 'FALLO 17 frec_cambios: lecturas sin evento=' + CAST(@r AS VARCHAR(9)) + ' eventos sin frec_cambios=' + CAST(@r2 AS VARCHAR(9)) + ' eventos sin sesion con frec_cambios > 0=' + CAST(@r3 AS VARCHAR(9))
             + ' suma en lecturas=' + CAST(@fcl AS VARCHAR(9)); SET @fa += 1; END

-- 18. anomalia_idx_m NULL en TODAS las lecturas de la tabla, sin filtrar por fecha (indice estimado: NULL hasta tener linea base)
SET @r = (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE anomalia_idx_m IS NOT NULL);
SET @r2 = (SELECT COUNT(*) FROM dbo.LecturasInversor5min);
IF @r = 0 AND @r2 > 0 BEGIN PRINT 'OK   18 anomalia_idx_m NULL en las ' + CAST(@r2 AS VARCHAR(12)) + ' lecturas de la tabla'; SET @ok += 1; END
ELSE BEGIN PRINT 'FALLO 18 lecturas con anomalia_idx_m=' + CAST(@r AS VARCHAR(9)) + ' de ' + CAST(@r2 AS VARCHAR(12)); SET @fa += 1; END

-- 19. Motivos: solo valores activos de MOTIVO_OPERARIO; con >= 10 por valor, todos usados y cada uno dentro de la media +- 3 sigma de la
--     multinomial uniforme que sortea el guion ((H / 100) % valores activos): sigma = raiz(n x (1/k) x (1 - 1/k)).
DECLARE @nact INT = (SELECT COUNT(*) FROM dbo.CatalogosValores WHERE catalogo = 'MOTIVO_OPERARIO' AND activo = 1);
DECLARE @fuera INT = (SELECT COUNT(*) FROM #cf c WHERE c.motivo IS NOT NULL
                      AND NOT EXISTS (SELECT 1 FROM dbo.CatalogosValores v WHERE v.valor_id = c.motivo AND v.catalogo = 'MOTIVO_OPERARIO' AND v.activo = 1));
DECLARE @usados INT, @minm INT, @maxm INT;
SELECT @usados = SUM(CASE WHEN n > 0 THEN 1 ELSE 0 END), @minm = MIN(n), @maxm = MAX(n)
FROM (SELECT v.valor_id, (SELECT COUNT(*) FROM #cf c WHERE c.motivo = v.valor_id) AS n FROM dbo.CatalogosValores v WHERE v.catalogo = 'MOTIVO_OPERARIO' AND v.activo = 1) q;
SET @txt = (SELECT STRING_AGG(q.codigo + '=' + CAST(q.n AS VARCHAR(9)), ' ')
            FROM (SELECT v.codigo, (SELECT COUNT(*) FROM #cf c WHERE c.motivo = v.valor_id) AS n FROM dbo.CatalogosValores v WHERE v.catalogo = 'MOTIVO_OPERARIO' AND v.activo = 1) q);
DECLARE @tol FLOAT = CASE WHEN @nact > 0 THEN 3 * SQRT(@ec * (1.0 / @nact) * (1 - 1.0 / @nact)) ELSE 0 END;
IF @nact > 0 AND @fuera = 0 AND (@ec < 10 * @nact OR (@usados = @nact AND @minm >= 1.0 * @ec / @nact - @tol AND @maxm <= 1.0 * @ec / @nact + @tol))
BEGIN PRINT 'OK   19 motivos del catalogo (' + CAST(@nact AS VARCHAR(3)) + ' activos): ' + ISNULL(@txt, '') + CASE WHEN @ec < 10 * @nact THEN ' [muestra chica: solo se exige que esten en el catalogo]' ELSE '' END; SET @ok += 1; END
ELSE BEGIN PRINT 'FALLO 19 motivos: fuera del catalogo activo=' + CAST(@fuera AS VARCHAR(9)) + ' usados=' + CAST(ISNULL(@usados, 0) AS VARCHAR(3)) + ' de ' + CAST(@nact AS VARCHAR(3)) + ' reparto: ' + ISNULL(@txt, '')
             + ' (esperado ' + CAST(CAST(CASE WHEN @nact > 0 THEN 1.0 * @ec / @nact ELSE 0 END AS DECIMAL(9, 1)) AS VARCHAR(12)) + ' +- ' + CAST(CAST(@tol AS DECIMAL(9, 1)) AS VARCHAR(12)) + ')'; SET @fa += 1; END

-- 20. Sin amarre del cambio de frecuencia al lote: la fraccion de cambios en las 2 primeras ventanas de un lote no supera 3 veces la fraccion
--     de ventanas en marcha que caen ahi (con al menos 5 cambios en esas ventanas; si son menos, no hay concentracion posible)
DECLARE @evl INT = (SELECT COUNT(*) FROM #cf c JOIN #tl tl ON tl.toma_num = c.toma_num
                    WHERE EXISTS (SELECT 1 FROM dbo.ProduccionLotes pl WHERE pl.linea_id = tl.linea_id AND pl.cancelado_en IS NULL
                                  AND COALESCE(pl.inicio_vigente, pl.inicio_prog) <= DATEADD(MINUTE, -5, c.instante)
                                  AND COALESCE(pl.inicio_vigente, pl.inicio_prog) > DATEADD(MINUTE, -15, c.instante)));
DECLARE @wm INT = (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE instante > @d AND instante <= @h AND seg_marcha > 0);
DECLARE @wml INT = (SELECT COUNT(*) FROM dbo.LecturasInversor5min l JOIN #tl tl ON tl.toma_num = l.toma_num
                    WHERE l.instante > @d AND l.instante <= @h AND l.seg_marcha > 0
                      AND EXISTS (SELECT 1 FROM dbo.ProduccionLotes pl WHERE pl.linea_id = tl.linea_id AND pl.cancelado_en IS NULL
                                  AND COALESCE(pl.inicio_vigente, pl.inicio_prog) <= DATEADD(MINUTE, -5, l.instante)
                                  AND COALESCE(pl.inicio_vigente, pl.inicio_prog) > DATEADD(MINUTE, -15, l.instante)));
DECLARE @fev DECIMAL(9, 3) = CASE WHEN @ef = 0 THEN 0 ELSE 100.0 * @evl / @ef END, @fwm DECIMAL(9, 3) = CASE WHEN @wm = 0 THEN 0 ELSE 100.0 * @wml / @wm END;
IF @ef > 0 AND (@evl < 5 OR @fev <= 3 * @fwm)
BEGIN PRINT 'OK   20 sin amarre a lotes: ' + CAST(@evl AS VARCHAR(9)) + ' cambios (' + CAST(@fev AS VARCHAR(10)) + ' %) en las 2 primeras ventanas de un lote; ventanas en marcha ahi ' + CAST(@fwm AS VARCHAR(10)) + ' %'; SET @ok += 1; END
ELSE BEGIN PRINT 'FALLO 20 cambios concentrados al inicio de lote: ' + CAST(@evl AS VARCHAR(9)) + ' de ' + CAST(@ef AS VARCHAR(9)) + ' (' + CAST(@fev AS VARCHAR(10)) + ' %) frente a ' + CAST(@fwm AS VARCHAR(10)) + ' % de ventanas en marcha'; SET @fa += 1; END

-- 21. Catalogo del GA500 (manual SIEPC71061752B): valor_registro y tipo de los 5 codigos; TODA FALLA/ALARMA del rango enlazada a un codigo con ese valor
--     (oC 7, oH1 10, oL1 11; alarmas oH2 4, CALL 22); en las lecturas solo esos codigos; bits de falla del 0021 coherentes
CREATE TABLE #man (sigla VARCHAR(8) COLLATE DATABASE_DEFAULT, valor SMALLINT, es_alarma BIT, bits INT);
INSERT #man VALUES ('oC', 7, 0, 1), ('oH1', 10, 0, 8), ('oL1', 11, 0, 512), ('oH2', 4, 1, NULL), ('CALL', 22, 1, NULL);
DECLARE @mid SMALLINT = (SELECT modelo_inversor_id FROM dbo.ModelosInversor WHERE marca = N'Yaskawa' AND modelo = N'GA500');
SET @r = (SELECT COUNT(*) FROM #man m JOIN dbo.CodigosFallaInversor c ON c.modelo_inversor_id = @mid AND c.sigla = m.sigla AND c.valor_registro = m.valor AND c.es_alarma = m.es_alarma);
SET @r2 = (SELECT COUNT(*) FROM dbo.EventosInversor e LEFT JOIN dbo.CodigosFallaInversor c ON c.codigo_falla_id = e.codigo_falla_id
           WHERE e.tipo IN ('FALLA', 'ALARMA') AND e.instante > @d AND e.instante <= @h
             AND (c.codigo_falla_id IS NULL OR c.modelo_inversor_id <> @mid OR c.valor_registro <> e.valor_despues
                  OR c.es_alarma <> CASE WHEN e.tipo = 'ALARMA' THEN 1 ELSE 0 END
                  OR NOT EXISTS (SELECT 1 FROM #man m WHERE m.sigla = c.sigla AND m.valor = c.valor_registro AND m.es_alarma = c.es_alarma)));
SET @r3 = (SELECT COUNT(*) FROM dbo.LecturasInversor5min l WHERE l.instante > @d AND l.instante <= @h AND ISNULL(l.falla_codigo, 0) > 0
           AND ISNULL(l.falla_bits, 0) <> ISNULL((SELECT m.bits FROM #man m WHERE m.es_alarma = 0 AND m.valor = l.falla_codigo), -1));
DECLARE @r4 INT = (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE instante > @d AND instante <= @h
                   AND (ISNULL(falla_codigo, 0) NOT IN (0, 7, 10, 11) OR ISNULL(alarma_codigo, 0) NOT IN (0, 4, 22) OR (ISNULL(falla_codigo, 0) = 0 AND ISNULL(falla_bits, 0) <> 0)));
IF @r = 5 AND @r2 = 0 AND @r3 = 0 AND @r4 = 0 BEGIN PRINT 'OK   21 catalogo GA500: oC=7 oH1=10 oL1=11 (fallas), oH2=4 CALL=22 (alarmas); toda FALLA/ALARMA enlazada, solo esos codigos en lecturas y bits del 0021 coherentes'; SET @ok += 1; END
ELSE BEGIN PRINT 'FALLO 21 catalogo GA500: codigos conformes=' + CAST(@r AS VARCHAR(3)) + ' de 5, eventos sin enlace o mal enlazados=' + CAST(@r2 AS VARCHAR(9)) + ' lecturas con bits de falla incoherentes=' + CAST(@r3 AS VARCHAR(9))
             + ' lecturas con codigo fuera de 7/10/11 o 4/22=' + CAST(@r4 AS VARCHAR(9)); SET @fa += 1; END

-- 22. Umbral SOBRECARGA_TERMICA del modelo GA500: exactamente UN umbral de modelo que toca el rango, y es 100 %, habilitado y vigente en todo el rango
SET @r = (SELECT COUNT(*) FROM dbo.UmbralesInversor u JOIN dbo.Variables v ON v.variable_id = u.variable_id
          WHERE v.codigo = 'SOBRECARGA_TERMICA' AND u.ambito = 'MODELO' AND u.modelo_inversor_id = @mid
            AND u.vigente_desde < @h AND (u.vigente_hasta IS NULL OR u.vigente_hasta > @d));
SET @r2 = (SELECT COUNT(*) FROM dbo.UmbralesInversor u JOIN dbo.Variables v ON v.variable_id = u.variable_id
           WHERE v.codigo = 'SOBRECARGA_TERMICA' AND u.ambito = 'MODELO' AND u.modelo_inversor_id = @mid AND u.habilitado = 1 AND u.umbral_max = 100
             AND u.vigente_desde <= @d AND (u.vigente_hasta IS NULL OR u.vigente_hasta >= @h));
IF @mid IS NOT NULL AND @r = 1 AND @r2 = 1 BEGIN PRINT 'OK   22 umbral SOBRECARGA_TERMICA del GA500 = 100 %, unico y vigente en todo el rango'; SET @ok += 1; END
ELSE BEGIN PRINT 'FALLO 22 umbrales SOBRECARGA_TERMICA del GA500 que tocan el rango=' + CAST(@r AS VARCHAR(5)) + ' (esperado 1), de 100 % habilitado en todo el rango=' + CAST(@r2 AS VARCHAR(5)); SET @fa += 1; END

-- 23. Huecos a proposito S/E/N en linea ACTIVA con lote vigente (como dice la cabecera del guion): cada ventana faltante dentro del rango
CREATE TABLE #hw (caja VARCHAR(8) COLLATE DATABASE_DEFAULT, linea_id UNIQUEIDENTIFIER, t DATETIME2(0));
INSERT #hw SELECT h.caja, c.linea_id, w.t
FROM #hu h JOIN dbo.CajasInversores c ON c.codigo = h.caja
CROSS APPLY (SELECT TOP (DATEDIFF(MINUTE, h.ini, h.fin) / 5) DATEADD(MINUTE, 5 * ROW_NUMBER() OVER (ORDER BY (SELECT NULL)), h.ini) AS t FROM sys.all_objects) w
WHERE w.t > @d AND w.t <= @h AND h.tipo <> 'P';   -- el corte de PLANTA (tipo P) alcanza a las 60 cajas de todas las lineas, este activa o no (se prueba en el 3)
SET @r2 = (SELECT COUNT(*) FROM #hw);
SET @r = (SELECT COUNT(*) FROM #hw w
          WHERE NOT EXISTS (SELECT 1 FROM dbo.CalendarioLineas cl WHERE cl.linea_id = w.linea_id AND cl.estado = 'ACTIVA'
                            AND cl.desde <= DATEADD(MINUTE, -5, w.t) AND (cl.hasta IS NULL OR cl.hasta >= w.t))
             OR NOT EXISTS (SELECT 1 FROM dbo.ProduccionLotes pl WHERE pl.linea_id = w.linea_id AND pl.cancelado_en IS NULL
                            AND COALESCE(pl.inicio_vigente, pl.inicio_prog) <= DATEADD(MINUTE, -5, w.t) AND COALESCE(pl.fin_vigente, pl.fin_prog) >= w.t));
IF @r = 0 BEGIN PRINT 'OK   23 huecos en linea ACTIVA con lote (' + CAST(@r2 AS VARCHAR(5)) + ' ventanas faltantes en el rango)'; SET @ok += 1; END
ELSE BEGIN PRINT 'FALLO 23 ventanas de hueco con la linea apagada o sin lote=' + CAST(@r AS VARCHAR(5)) + ' de ' + CAST(@r2 AS VARCHAR(5)); SET @fa += 1; END

-- 24. Red Wi-Fi: PuntosAcceso AP-1 = 02A0B1000001 lado MECANICO y AP-2 = 02A0B1000002 lado OPUESTO, activos; lineas L1/L2/L6 lado MECANICO y L3/L4/L5
--     lado OPUESTO; cada lectura de nodo con el BSSID y el canal del AP de SU lado (AP-1 canal 1, AP-2 canal 6), y cada nodo con un solo BSSID.
CREATE TABLE #nl (nodo_num SMALLINT PRIMARY KEY, lnum TINYINT, lado VARCHAR(30) COLLATE DATABASE_DEFAULT, lado_id SMALLINT);
INSERT #nl SELECT c.nodo_num, li.numero, cv.codigo, li.lado_valor_id
FROM #cj c JOIN dbo.CajasInversores cj ON cj.codigo = c.caja JOIN dbo.Lineas li ON li.linea_id = cj.linea_id LEFT JOIN dbo.CatalogosValores cv ON cv.valor_id = li.lado_valor_id;
DECLARE @a1 INT = (SELECT COUNT(*) FROM dbo.PuntosAcceso p JOIN dbo.CatalogosValores v ON v.valor_id = p.lado_valor_id
                   WHERE p.activo = 1 AND ((p.nombre = 'AP-1' AND p.bssid = '02A0B1000001' AND v.codigo = 'MECANICO') OR (p.nombre = 'AP-2' AND p.bssid = '02A0B1000002' AND v.codigo = 'OPUESTO'))),
        @a2 INT = (SELECT COUNT(*) FROM #nl WHERE lnum IS NULL OR ISNULL(lado, '') <> CASE WHEN lnum IN (1, 2, 6) THEN 'MECANICO' WHEN lnum IN (3, 4, 5) THEN 'OPUESTO' ELSE '?' END),
        @a3 INT = (SELECT COUNT(*) FROM dbo.LecturasNodo5min l JOIN #nl n ON n.nodo_num = l.nodo_num
                   WHERE l.instante > @d AND l.instante <= @h
                     AND (l.bssid IS NULL OR l.canal IS NULL
                          OR l.bssid <> CASE WHEN n.lnum IN (1, 2, 6) THEN 0x02A0B1000001 ELSE 0x02A0B1000002 END
                          OR l.canal <> CASE WHEN n.lnum IN (1, 2, 6) THEN 1 ELSE 6 END
                          OR NOT EXISTS (SELECT 1 FROM dbo.PuntosAcceso p WHERE p.activo = 1 AND p.bssid IS NOT NULL AND LEN(p.bssid) = 12
                                         AND CONVERT(BINARY(6), '0x' + p.bssid, 1) = l.bssid AND p.lado_valor_id = n.lado_id))),
        @a4 INT = (SELECT COUNT(*) FROM (SELECT nodo_num FROM dbo.LecturasNodo5min WHERE instante > @d AND instante <= @h GROUP BY nodo_num HAVING COUNT(DISTINCT bssid) > 1) x);
SET @txt = (SELECT STRING_AGG(CONVERT(VARCHAR(14), bssid, 1) + ' canal ' + CAST(canal AS VARCHAR(3)) + ' L' + CAST(lnum AS VARCHAR(2)) + '=' + CAST(n AS VARCHAR(9)), ' ')
            FROM (SELECT l.bssid, l.canal, nl.lnum, COUNT(*) AS n FROM dbo.LecturasNodo5min l JOIN #nl nl ON nl.nodo_num = l.nodo_num
                  WHERE l.instante > @d AND l.instante <= @h GROUP BY l.bssid, l.canal, nl.lnum) q);
IF @a1 = 2 AND @a2 = 0 AND @a3 = 0 AND @a4 = 0 AND (SELECT COUNT(*) FROM #nl) > 0
BEGIN PRINT 'OK   24 red: AP-1 02A0B1000001 canal 1 MECANICO (L1 L2 L6), AP-2 02A0B1000002 canal 6 OPUESTO (L3 L4 L5); cada nodo con el AP de su lado'; SET @ok += 1; END
ELSE BEGIN PRINT 'FALLO 24 red: AP conformes=' + CAST(@a1 AS VARCHAR(3)) + ' de 2, lineas con lado errado=' + CAST(@a2 AS VARCHAR(5)) + ' lecturas con BSSID/canal/lado errado=' + CAST(@a3 AS VARCHAR(9))
             + ' nodos con mas de un BSSID=' + CAST(@a4 AS VARCHAR(5)) + ' [' + ISNULL(@txt, '') + ']'; SET @fa += 1; END

-- 25. uptime del nodo: siempre 300 k + 5 s y entre dos lecturas seguidas crece 300 s por ventana (tambien a traves de huecos: el reloj sigue);
--     un reinicio solo baja a lo que cabe en el intervalo (uptime <= 60 x minutos - 295). Reinicios por nodo: el contador da la vuelta cada
--     4032 ventanas (14 dias), asi que en 288 x dias ventanas hay entre FLOOR(288 dias / 4032) y uno mas.
--     Causa de cada reinicio (nuevo, 09/12): la de los huecos E y N (1 POWERON / 9 BROWNOUT / 4 PANIC / 7 WDT) y 1 POWERON en TODOS los nodos al volver el corte de
--     planta, en la primera ventana despues del hueco; cualquier otro reinicio es el periodico con causa 3; el hueco S (sin evidencia) NO reinicia el nodo.
CREATE TABLE #up (nodo_num SMALLINT, instante DATETIME2(0), u INT, pu INT, pt DATETIME2(0), c TINYINT);
INSERT #up SELECT nodo_num, instante, u, pu, pt, c
FROM (SELECT nodo_num, instante, uptime_s AS u, LAG(uptime_s) OVER (PARTITION BY nodo_num ORDER BY instante) AS pu, LAG(instante) OVER (PARTITION BY nodo_num ORDER BY instante) AS pt, causa_reinicio AS c
      FROM dbo.LecturasNodo5min WHERE instante > DATEADD(DAY, -1, @d) AND instante <= @h) q
WHERE instante > @d;
DECLARE @u1 INT = (SELECT COUNT(*) FROM #up WHERE u <= 0 OR u % 300 <> 5),
        @u2 INT = (SELECT COUNT(*) FROM #up WHERE pu IS NOT NULL AND u <> pu + 60 * DATEDIFF(MINUTE, pt, instante)
                   AND NOT (u < pu AND u <= 60 * DATEDIFF(MINUTE, pt, instante) - 295)),
        @u3 INT = (SELECT COUNT(*) FROM (SELECT c.nodo_num, (SELECT COUNT(*) FROM #up x WHERE x.nodo_num = c.nodo_num AND x.u < x.pu AND ISNULL(x.c, 0) = 3) AS rb FROM #cj c) q
                   WHERE rb NOT BETWEEN (288 * @dias) / 4032 - (SELECT COUNT(*) FROM #hx x JOIN #cj c2 ON c2.caja = x.caja WHERE c2.nodo_num = q.nodo_num AND x.tipo IN ('E', 'N')) AND (288 * @dias) / 4032 + 1),
       -- reinicios periodicos (causa 3); un hueco E/N puede tragarse uno (si el contador da la vuelta dentro del hueco, el reinicio sale con la causa del hueco)
        @u4 INT = (SELECT COUNT(*) FROM #up WHERE u < pu),
        -- reinicios con causa de hueco: esperados exactamente uno por nodo y hueco E/N/P del rango (en la primera ventana tras el hueco), con la causa del hueco
        @u5 INT = (SELECT COUNT(*) FROM #hx x JOIN #cj c ON c.caja = x.caja WHERE x.tipo IN ('E', 'N', 'P') AND x.fin < @h
                   AND NOT EXISTS (SELECT 1 FROM #up u WHERE u.nodo_num = c.nodo_num AND u.instante = DATEADD(MINUTE, 5, x.fin) AND u.u < u.pu
                                   AND u.c = (SELECT TOP (1) h.causa FROM #hu h WHERE h.caja = x.caja AND h.ini = x.ini))),
        @u6 INT = (SELECT COUNT(*) FROM #up u WHERE u.u < u.pu AND ISNULL(u.c, 0) <> 3
                   AND NOT EXISTS (SELECT 1 FROM #hx x JOIN #cj c ON c.caja = x.caja WHERE c.nodo_num = u.nodo_num AND x.tipo IN ('E', 'N', 'P') AND DATEADD(MINUTE, 5, x.fin) = u.instante)),
        @u7 INT = (SELECT COUNT(*) FROM #up u WHERE ISNULL(u.c, 0) <> 0 AND NOT (u.u < u.pu)),                          -- causa sin reinicio
        @u8 INT = (SELECT COUNT(*) FROM #hx x JOIN #cj c ON c.caja = x.caja JOIN #up u ON u.nodo_num = c.nodo_num AND u.instante = DATEADD(MINUTE, 5, x.fin)
                   WHERE x.tipo = 'S' AND u.u < u.pu);                                                                     -- hueco S que reinicia (no debe)
DECLARE @u9 INT = (SELECT COUNT(*) FROM #up WHERE u < pu AND ISNULL(c, 0) <> 3);
IF @u1 = 0 AND @u2 = 0 AND @u3 = 0 AND @u5 = 0 AND @u6 = 0 AND @u7 = 0 AND @u8 = 0 AND (SELECT COUNT(*) FROM #up) > 0
BEGIN PRINT 'OK   25 uptime: +300 s por ventana salvo reinicios (' + CAST(@u4 AS VARCHAR(5)) + ' reinicios: periodicos con causa 3, ' + CAST((288 * @dias) / 4032 AS VARCHAR(3)) + '-' + CAST((288 * @dias) / 4032 + 1 AS VARCHAR(3))
            + ' por nodo, y uno con la causa del hueco tras cada hueco E/N/P: ' + CAST(@u9 AS VARCHAR(4)) + ')'; SET @ok += 1; END
ELSE BEGIN PRINT 'FALLO 25 uptime: fuera de 300 k + 5=' + CAST(@u1 AS VARCHAR(9)) + ' saltos que no son +300 s por ventana ni reinicio=' + CAST(@u2 AS VARCHAR(9)) + ' nodos con reinicios fuera de '
             + CAST((288 * @dias) / 4032 AS VARCHAR(3)) + '-' + CAST((288 * @dias) / 4032 + 1 AS VARCHAR(3)) + ' (periodicos)=' + CAST(@u3 AS VARCHAR(5))
             + ' huecos E/N/P sin reinicio con su causa=' + CAST(@u5 AS VARCHAR(5)) + ' reinicios sin explicacion=' + CAST(@u6 AS VARCHAR(5)) + ' causa sin reinicio=' + CAST(@u7 AS VARCHAR(5)) + ' hueco S que reinicia=' + CAST(@u8 AS VARCHAR(5)); SET @fa += 1; END

-- 26. Ningun dato fuera de julio (01/07 05:05 - 01/08 05:00 UTC), buscando en las tablas ENTERAS sin filtrar por fecha: lecturas de toma y de nodo,
--     eventos, sesiones (inicio desde 01/07 05:00, inicio de la primera ventana; ultima lectura hasta 01/08 05:00) y lotes crudos de los nodos de caja.
DECLARE @o1 INT = (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE instante < @j0 OR instante > @j1),
        @o2 INT = (SELECT COUNT(*) FROM dbo.LecturasNodo5min WHERE instante < @j0 OR instante > @j1),
        @o3 INT = (SELECT COUNT(*) FROM dbo.EventosInversor WHERE instante < @j0 OR instante > @j1),
        @o4 INT = (SELECT COUNT(*) FROM dbo.SesionesMarcha WHERE inicio < DATEADD(MINUTE, -5, @j0) OR ultima_lectura > @j1 OR ultima_lectura < @j0),
        @o5 INT = (SELECT COUNT(*) FROM #ro WHERE primera IS NULL OR primera < @j0 OR primera > @j1);
IF @o1 + @o2 + @o3 + @o4 + @o5 = 0 BEGIN PRINT 'OK   26 0 lecturas, eventos, sesiones y lotes crudos fuera de 01/07 05:05 - 01/08 05:00 UTC (tablas enteras)'; SET @ok += 1; END
ELSE BEGIN PRINT 'FALLO 26 fuera de julio: lecturas toma=' + CAST(@o1 AS VARCHAR(9)) + ' nodo=' + CAST(@o2 AS VARCHAR(9)) + ' eventos=' + CAST(@o3 AS VARCHAR(9)) + ' sesiones=' + CAST(@o4 AS VARCHAR(9))
             + ' lotes crudos=' + CAST(@o5 AS VARCHAR(9)); SET @fa += 1; END

-- 27. Conteos exactos del mes (solo con todo julio; tablas enteras, que el 26 deja sin nada fuera de julio). Dependen de la semilla, no del fp.
--     Cambios frente a los del 08/12 (antes de las senales del bloque 4), cada uno explicado por el diseno: lecturas de nodo 535.536 - 420 = 535.116 (corte de planta:
--     60 cajas x 7 ventanas; los huecos S/N/E/L no cambian el nodo respecto del diseno anterior); lecturas de inversor 749.753 - 508 = 749.245 (planta 7 ventanas x tomas con CERO
--     y E, menos las ventanas que ahora si existen en los huecos S/N, mas 80 de las 10 huerfanas: lo prueba el 2 por linea y dia); ARRANQUE 923 -> 1.009 y sesiones 936 -> 1.014
--     (+ un rearranque por toma que marchaba antes de cada corte E/P, + las 10 huerfanas, + los 4 escenarios de sedimentacion con su nuevo arranque; el 29 prueba los rearranques);
--     CAMBIO_FRECUENCIA 2.222 -> 2.221 y motivos 335/313/359/332 -> 331/327/353/324 (menos ventanas y otros evento_id: el motivo se sortea por hash del evento_id).
IF @mes = 1
BEGIN
    DECLARE @k1 INT = (SELECT COUNT(*) FROM dbo.LecturasInversor5min), @k2 INT = (SELECT COUNT(*) FROM dbo.LecturasNodo5min), @k3 INT = (SELECT COUNT(*) FROM #ro),
            @k4 INT = (SELECT COUNT(*) FROM dbo.EventosInversor WHERE tipo = 'ARRANQUE'), @k5 INT = (SELECT COUNT(*) FROM dbo.EventosInversor WHERE tipo = 'CAMBIO_FRECUENCIA'),
            @k6 INT = (SELECT COUNT(*) FROM dbo.EventosInversor WHERE tipo = 'CAMBIO_FRECUENCIA' AND motivo_valor_id IS NOT NULL),
            @k7 INT = (SELECT COUNT(*) FROM dbo.SesionesMarcha), @k8 INT = (SELECT COUNT(*) FROM dbo.EventosInversor WHERE tipo = 'FALLA'),
            @k9 INT = (SELECT COUNT(*) FROM dbo.EventosInversor WHERE tipo = 'REARME'), @k10 INT = (SELECT COUNT(*) FROM dbo.EventosInversor WHERE tipo = 'ALARMA'),
            @k11 INT = (SELECT COUNT(*) FROM dbo.EventosInversor WHERE tipo = 'SOBRECARGA'),
            @k12 INT = (SELECT COUNT(*) FROM dbo.EventosInversor WHERE tipo = 'SOBRECARGA' AND ISNULL(valor_despues, 0) <> 1150)
                     + (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE ISNULL(sobrecarga_max_dpct, 0) NOT IN (0, 1150)),
            @k13 INT = (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE sobrecarga_max_dpct = 1150);
    DECLARE @mv TABLE (codigo VARCHAR(30), n INT);
    INSERT @mv SELECT v.codigo, (SELECT COUNT(*) FROM dbo.EventosInversor e WHERE e.tipo = 'CAMBIO_FRECUENCIA' AND e.motivo_valor_id = v.valor_id)
    FROM dbo.CatalogosValores v WHERE v.catalogo = 'MOTIVO_OPERARIO' AND v.codigo IN ('VISCOSIDAD', 'GRAMAJE', 'CAMBIO_PRODUCTO', 'OTRO');
    DECLARE @m1 INT = (SELECT n FROM @mv WHERE codigo = 'VISCOSIDAD'), @m2 INT = (SELECT n FROM @mv WHERE codigo = 'GRAMAJE'),
            @m3 INT = (SELECT n FROM @mv WHERE codigo = 'CAMBIO_PRODUCTO'), @m4 INT = (SELECT n FROM @mv WHERE codigo = 'OTRO');
    SET @txt = (SELECT STRING_AGG(q.n + '=' + CAST(q.o AS VARCHAR(12)) + '/' + CAST(q.e AS VARCHAR(12)), ' ')
                FROM (SELECT * FROM (VALUES ('lect_inversor', @k1, 749245), ('lect_nodo', @k2, 535116), ('lotes_crudos', @k3, 1860), ('ARRANQUE', @k4, 1009),
                                            ('CAMBIO_FRECUENCIA', @k5, 2221), ('con_motivo', @k6, 1335), ('sesiones', @k7, 1014), ('FALLA', @k8, 5), ('REARME', @k9, 5),
                                            ('ALARMA', @k10, 7), ('SOBRECARGA', @k11, 3), ('sobrecarga_no_1150', @k12, 0), ('ventanas_1150', @k13, 3), ('episodios_temp', @te, 3),
                                            ('VISCOSIDAD', @m1, 331), ('GRAMAJE', @m2, 327), ('CAMBIO_PRODUCTO', @m3, 353), ('OTRO', @m4, 324)) v(n, o, e)
                      WHERE v.o IS NULL OR v.o <> v.e) q);
    IF @txt IS NULL BEGIN PRINT 'OK   27 conteos de julio exactos: 749245 lect. inversor, 535116 nodo, 1860 lotes, 1009 ARRANQUE, 2221 CAMBIO_FRECUENCIA (1335 con motivo: 331/327/353/324), 1014 sesiones, 5 FALLA, 5 REARME, 7 ALARMA, 3 SOBRECARGA de 1150, 3 episodios de temperatura'; SET @ok += 1; END
    ELSE BEGIN PRINT 'FALLO 27 conteos de julio (obtenido/esperado): ' + @txt; SET @fa += 1; END
END
ELSE BEGIN PRINT 'OMITIDO 27 conteos exactos del mes: el rango no cubre todo julio'; SET @om += 1; END

-- 28. Red local (L2-C05 10/07 11:00 +40 min y L4-C08 25/07 16:30 +30 min): las ventanas de esos tramos NO faltan; el nodo las guardo y las reenvio 12 min despues de
--     la ultima (recibido_en = fin + 12 min, mas 1-6 s de latencia de envio). En todo el resto del rango recibido_en llega a los 1-6 s de su instante.
CREATE TABLE #tard (nodo_num SMALLINT, instante DATETIME2(0), seg INT, caja VARCHAR(8) COLLATE DATABASE_DEFAULT);
INSERT #tard SELECT l.nodo_num, l.instante, DATEDIFF(SECOND, l.instante, l.recibido_en), c.caja
FROM dbo.LecturasNodo5min l LEFT JOIN #cj c ON c.nodo_num = l.nodo_num WHERE l.instante > @d AND l.instante <= @h AND DATEDIFF(SECOND, l.instante, l.recibido_en) > 10;
DECLARE @q1 INT = (SELECT COUNT(*) FROM #tard t WHERE NOT EXISTS (SELECT 1 FROM #rl r WHERE r.caja = t.caja AND t.instante > r.ini AND t.instante <= r.fin
                    AND t.seg BETWEEN DATEDIFF(SECOND, t.instante, DATEADD(MINUTE, 12, r.fin)) + 1 AND DATEDIFF(SECOND, t.instante, DATEADD(MINUTE, 12, r.fin)) + 6)),   -- tardias que no son de la siembra
        @q2 INT = (SELECT COUNT(*) FROM #rl r JOIN #cj c ON c.caja = r.caja CROSS APPLY (SELECT TOP (DATEDIFF(MINUTE, r.ini, r.fin) / 5) DATEADD(MINUTE, 5 * ROW_NUMBER() OVER (ORDER BY (SELECT NULL)), r.ini) AS t FROM sys.all_objects) w
                    WHERE r.ini < @h AND r.fin > @d AND w.t > @d AND w.t <= @h AND NOT EXISTS (SELECT 1 FROM #tard x WHERE x.nodo_num = c.nodo_num AND x.instante = w.t)),   -- ventanas sembradas sin llegar tarde
        @q3 INT = (SELECT COUNT(*) FROM #tard);
IF @q1 = 0 AND @q2 = 0 AND (@mes = 0 OR @q3 = 14)
BEGIN PRINT 'OK   28 red local: ' + CAST(@q3 AS VARCHAR(4)) + ' ventanas reenviadas 12 min tarde (L2-C05 8 + L4-C08 6), todas dentro de sus tramos; el resto llega a los 1-6 s'; SET @ok += 1; END
ELSE BEGIN PRINT 'FALLO 28 red local: tardias ajenas a la siembra=' + CAST(@q1 AS VARCHAR(5)) + ' ventanas sembradas que no llegan tarde=' + CAST(@q2 AS VARCHAR(5)) + ' tardias=' + CAST(@q3 AS VARCHAR(5)) + CASE WHEN @mes = 1 THEN ' (esperado 14)' ELSE '' END; SET @fa += 1; END

-- 29. Tras un corte de energia de la caja (E) o de la planta (P) los motores arrancan solos al volver la luz: toda toma que marchaba en la ultima ventana antes del hueco
--     tiene un arranque en la primera ventana despues (salvo que su linea se apague o termine el lote en ese lapso, o que justo ahi caiga un paro corto sorteado de 2-4 ventanas), y no hay marcha dentro del hueco (check 3: sin lecturas).
CREATE TABLE #rea (toma_num SMALLINT, tipo CHAR(1), tras DATETIME2(0), ok BIT);
INSERT #rea SELECT t.toma_num, x.tipo, DATEADD(MINUTE, 5, x.fin),
       CASE WHEN EXISTS (SELECT 1 FROM dbo.LecturasInversor5min b WHERE b.toma_num = t.toma_num AND b.instante = DATEADD(MINUTE, 5, x.fin) AND b.arranques > 0) THEN 1
            -- o cae justo ahi un paro corto sorteado (2-4 ventanas paradas desde la primera ventana de vuelta) y arranca al terminar
            WHEN EXISTS (SELECT 1 FROM dbo.LecturasInversor5min b WHERE b.toma_num = t.toma_num AND b.instante = DATEADD(MINUTE, 5, x.fin) AND b.seg_marcha = 0)
             AND EXISTS (SELECT 1 FROM dbo.LecturasInversor5min b WHERE b.toma_num = t.toma_num AND b.instante > DATEADD(MINUTE, 5, x.fin) AND b.instante <= DATEADD(MINUTE, 25, x.fin) AND b.arranques > 0) THEN 1 ELSE 0 END
FROM #hx x JOIN #tc t ON t.caja = x.caja JOIN #tl tl ON tl.toma_num = t.toma_num
WHERE x.tipo IN ('E', 'P') AND x.ini > @d AND x.fin < @h
  AND EXISTS (SELECT 1 FROM dbo.LecturasInversor5min a WHERE a.toma_num = t.toma_num AND a.instante = x.ini AND a.seg_marcha > 0)
  AND EXISTS (SELECT 1 FROM dbo.CalendarioLineas c WHERE c.linea_id = tl.linea_id AND c.estado = 'ACTIVA' AND c.desde <= x.ini AND (c.hasta IS NULL OR c.hasta >= DATEADD(MINUTE, 5, x.fin)))
  AND EXISTS (SELECT 1 FROM dbo.ProduccionLotes pl WHERE pl.linea_id = tl.linea_id AND pl.cancelado_en IS NULL AND COALESCE(pl.inicio_vigente, pl.inicio_prog) <= x.ini AND COALESCE(pl.fin_vigente, pl.fin_prog) >= DATEADD(MINUTE, 5, x.fin));
DECLARE @z1 INT = (SELECT COUNT(*) FROM #rea), @z2 INT = (SELECT COUNT(*) FROM #rea WHERE ok = 0), @z3 INT = (SELECT COUNT(*) FROM #rea WHERE tipo = 'P'), @z4 INT = (SELECT COUNT(*) FROM #rea WHERE tipo = 'P' AND ok = 1);
IF @z2 = 0 AND (@mes = 0 OR (@z1 > 0 AND @z3 > 0))
BEGIN PRINT 'OK   29 tras cada corte E/P todas las tomas que marchaban arrancan al volver (' + CAST(@z1 AS VARCHAR(5)) + ' tomas, ' + CAST(@z3 AS VARCHAR(5)) + ' del corte de planta)'; SET @ok += 1; END
ELSE BEGIN PRINT 'FALLO 29 corte E/P: tomas que marchaban y no arrancan al volver=' + CAST(@z2 AS VARCHAR(5)) + ' de ' + CAST(@z1 AS VARCHAR(5)) + ' (planta: ' + CAST(@z3 - @z4 AS VARCHAR(5)) + ' de ' + CAST(@z3 AS VARCHAR(5)) + ')'; SET @fa += 1; END

-- 30. Posibles sedimentaciones (pico 4,00 x): ventana previa parada, arranque con pico = 4,00 x la corriente de trabajo, 2 ventanas de marcha y luego 35 min (7 ventanas) parado;
--     una por caja y desde el 12/07 (el CERO necesita historia de arranques para que el pico destaque). Julio: 4.
DECLARE @y1 INT = (SELECT COUNT(*) FROM #sd s WHERE NOT (
                   EXISTS (SELECT 1 FROM dbo.LecturasInversor5min p WHERE p.toma_num = s.toma_num AND p.instante = DATEADD(MINUTE, -5, s.instante) AND p.seg_marcha = 0)
               AND (SELECT COUNT(*) FROM dbo.LecturasInversor5min m WHERE m.toma_num = s.toma_num AND m.instante IN (DATEADD(MINUTE, 5, s.instante), DATEADD(MINUTE, 10, s.instante)) AND m.seg_marcha > 0) = 2
               AND (SELECT COUNT(*) FROM dbo.LecturasInversor5min z WHERE z.toma_num = s.toma_num AND z.instante > DATEADD(MINUTE, 10, s.instante) AND z.instante <= DATEADD(MINUTE, 45, s.instante) AND z.seg_marcha = 0) = 7)),
        @y2 INT = (SELECT COUNT(DISTINCT tl.caja) FROM #sd s JOIN #tl tl ON tl.toma_num = s.toma_num),
        @y3 INT = (SELECT COUNT(*) FROM #sd WHERE dia < '2026-07-12'),
        @y4 INT = (SELECT COUNT(*) FROM #sd);
IF @y1 = 0 AND @y3 = 0 AND (@mes = 0 OR (@y4 = 4 AND @y2 = 4))
BEGIN PRINT 'OK   30 sedimentacion: ' + CAST(@y4 AS VARCHAR(3)) + ' arranques a 4,00 x en ' + CAST(@y2 AS VARCHAR(3)) + ' cajas distintas, desde el 12/07, cada uno con marcha de 2 ventanas y 35 min parado'; SET @ok += 1; END
ELSE BEGIN PRINT 'FALLO 30 sedimentacion: escenarios mal formados=' + CAST(@y1 AS VARCHAR(3)) + ' antes del 12/07=' + CAST(@y3 AS VARCHAR(3)) + ' escenarios=' + CAST(@y4 AS VARCHAR(3)) + ' cajas=' + CAST(@y2 AS VARCHAR(3)) + ' (esperado 4 y 4)'; SET @fa += 1; END

PRINT 'TOTAL OK=' + CAST(@ok AS VARCHAR(3)) + ' FALLO=' + CAST(@fa AS VARCHAR(3)) + CASE WHEN @om > 0 THEN ' OMITIDOS=' + CAST(@om AS VARCHAR(3)) ELSE '' END;
