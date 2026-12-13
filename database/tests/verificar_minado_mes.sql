-- verificar_minado_mes.sql : VERIFICADOR DE ACEPTACION del minado mensual ago-dic 2026 en VERTEX_PRUEBA (agente 13, escrito desde PLAN.md).
-- SOLO LECTURA: solo SELECT y tablas #temporales. No llama a sp_vx_*. No mira los guiones del minero.
-- Uso:  sqlcmd -S localhost -E -C -b -f 65001 -I -W -h -1 -w 4000 -d VERTEX_PRUEBA -i verificar_minado_mes.sql
--       (cambiar MES y LINEAS en las dos lineas :setvar de abajo, o pasar -v MES="2026-09" LINEAS="2,3,5,6" y borrar los :setvar).
-- Salida: una linea «OK|FALLO|AVISO · codigo · detalle» por chequeo y al final «TOTAL OK=n FALLO=m AVISO=k».
-- Horas en UTC como en la base. Rango del mes = dia 1 05:00 UTC -> dia 1 del mes siguiente 05:00 UTC (diciembre: hasta 2026-12-12 05:00 UTC, mes abierto, sin corte).
-- Lectura = ventana que TERMINA en `instante`; pertenece al tramo de calendario (desde, hasta].
:setvar MES "2026-08"
:setvar LINEAS "2,3,5,6"
SET NOCOUNT ON;
SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;

DECLARE @t0 DATETIME2 = SYSDATETIME();
DECLARE @mes DATE = CONVERT(DATE, '$(MES)-01');
DECLARE @ini DATETIME2(0) = DATEADD(HOUR, 5, CAST(@mes AS DATETIME2(0)));
DECLARE @abierto BIT = CASE WHEN @mes = '2026-12-01' THEN 1 ELSE 0 END;
DECLARE @corte DATETIME2(0) = '2026-12-12T05:00:00';
DECLARE @fin DATETIME2(0) = CASE WHEN @abierto = 1 THEN @corte ELSE DATEADD(HOUR, 5, CAST(DATEADD(MONTH, 1, @mes) AS DATETIME2(0))) END;
DECLARE @finloc DATE = CAST(DATEADD(HOUR, -5, @fin) AS DATE);          -- dia (Colombia) del corte del rango
DECLARE @desdesep BIT = CASE WHEN @mes >= '2026-09-01' THEN 1 ELSE 0 END;
DECLARE @r INT, @r2 INT, @r3 INT, @txt NVARCHAR(1800);

CREATE TABLE #res (ord INT IDENTITY PRIMARY KEY, est VARCHAR(5) NOT NULL, cod VARCHAR(60) NOT NULL, det NVARCHAR(2000) NOT NULL);

-- ===================== 0. ALCANCE, CALENDARIO Y LECTURAS DEL MES =====================
CREATE TABLE #ln (num INT PRIMARY KEY, linea_id UNIQUEIDENTIFIER NOT NULL);
INSERT #ln SELECT l.numero, l.linea_id FROM dbo.Lineas l WHERE l.numero IN (SELECT TRY_CONVERT(INT, LTRIM(RTRIM(value))) FROM STRING_SPLIT('$(LINEAS)', ','));
SELECT @r = COUNT(*) FROM #ln; SELECT @r2 = COUNT(*) FROM STRING_SPLIT('$(LINEAS)', ',');
INSERT #res (est, cod, det) SELECT CASE WHEN @r = @r2 THEN 'OK' ELSE 'FALLO' END, '0.1_ALCANCE',
  CONCAT('MES=$(MES) rango UTC ', CONVERT(VARCHAR(16), @ini, 120), ' -> ', CONVERT(VARCHAR(16), @fin, 120), CASE WHEN @abierto = 1 THEN ' (mes abierto, sin corte)' ELSE '' END, '; lineas pedidas=', @r2, ' encontradas=', @r);

-- tramos de calendario por linea dentro del rango
CREATE TABLE #b (num INT NOT NULL, t DATETIME2(0) NOT NULL);
INSERT #b SELECT n.num, @ini FROM #ln n UNION SELECT n.num, @fin FROM #ln n
 UNION SELECT n.num, CAST(c.desde AS DATETIME2(0)) FROM #ln n JOIN dbo.CalendarioLineas c ON c.linea_id = n.linea_id WHERE c.desde > @ini AND c.desde < @fin
 UNION SELECT n.num, CAST(c.hasta AS DATETIME2(0)) FROM #ln n JOIN dbo.CalendarioLineas c ON c.linea_id = n.linea_id WHERE c.hasta > @ini AND c.hasta < @fin;
CREATE TABLE #seg (seg_id INT IDENTITY PRIMARY KEY, num INT NOT NULL, d DATETIME2(0) NOT NULL, h DATETIME2(0) NOT NULL, estado VARCHAR(30) NOT NULL);
;WITH o AS (SELECT num, t, LEAD(t) OVER (PARTITION BY num ORDER BY t) h FROM #b)
INSERT #seg (num, d, h, estado)
SELECT o.num, o.t, o.h, ISNULL((SELECT TOP (1) c.estado FROM dbo.CalendarioLineas c JOIN #ln n ON n.linea_id = c.linea_id AND n.num = o.num
                               WHERE c.desde <= o.t AND (c.hasta IS NULL OR c.hasta > o.t) ORDER BY c.desde DESC, c.cal_id DESC), 'SIN_FILA')
FROM o WHERE o.h IS NOT NULL;

-- lecturas del mes de las lineas pedidas (tipo 1 = CERO, 2 = MT)
CREATE TABLE #lec (num INT NOT NULL, toma_num SMALLINT NOT NULL, inv SMALLINT NOT NULL, equipo_num SMALLINT NULL, tipo SMALLINT NULL, instante DATETIME2(0) NOT NULL,
                   seg INT NULL, wh INT NULL, seg_id INT NULL);
INSERT #lec (num, toma_num, inv, equipo_num, tipo, instante, seg, wh)
SELECT n.num, l.toma_num, l.inversor_num, l.equipo_num, e.tipo_equipo_num, l.instante, l.seg_marcha, l.energia_wh
FROM dbo.LecturasInversor5min l JOIN dbo.Tomas t ON t.toma_num = l.toma_num JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
JOIN #ln n ON n.num = c.linea LEFT JOIN dbo.Equipos e ON e.equipo_num = l.equipo_num
WHERE l.instante > @ini AND l.instante <= @fin;
UPDATE x SET seg_id = s.seg_id FROM #lec x JOIN #seg s ON s.num = x.num AND x.instante > s.d AND x.instante <= s.h;
CREATE CLUSTERED INDEX ix_lec ON #lec (num, tipo, toma_num, inv, instante);

-- paros del mes con su linea
CREATE TABLE #par (paro_id BIGINT PRIMARY KEY, num INT NULL, alcance VARCHAR(20) NULL, inicio DATETIME2(0) NOT NULL, fin DATETIME2(0) NULL, detiene BIT NULL, causa_id SMALLINT NULL, equipo_id UNIQUEIDENTIFIER NULL);
INSERT #par
SELECT p.paro_id, COALESCE(ln.numero, cl.linea, tl.linea), p.alcance, p.inicio, p.fin, p.detiene_linea, p.causa_id, p.equipo_id
FROM dbo.Paros p LEFT JOIN dbo.Lineas ln ON ln.linea_id = p.linea_id LEFT JOIN dbo.CajasInversores cl ON cl.caja_id = p.caja_id
LEFT JOIN dbo.Tomas tt ON tt.toma_id = p.toma_id LEFT JOIN dbo.CajasInversores tl ON tl.caja_id = tt.caja_id
WHERE p.inicio < @fin AND ISNULL(p.fin, '9999-12-31') > @ini;

-- resumen informativo por linea
INSERT #res (est, cod, det)
SELECT 'OK', CONCAT('0.2_RESUMEN_L', n.num),
  CONCAT('horas ACTIVA=', CAST(ISNULL((SELECT SUM(DATEDIFF(MINUTE, s.d, s.h)) FROM #seg s WHERE s.num = n.num AND s.estado = 'ACTIVA'), 0) / 60.0 AS DECIMAL(8, 1)),
         ' de ', CAST(DATEDIFF(MINUTE, @ini, @fin) / 60.0 AS DECIMAL(8, 1)), ' h; lecturas CEROS=', (SELECT COUNT(*) FROM #lec x WHERE x.num = n.num AND x.tipo = 1),
         ' (en marcha ', (SELECT COUNT(*) FROM #lec x WHERE x.num = n.num AND x.tipo = 1 AND x.seg > 0), '); lecturas MT=', (SELECT COUNT(*) FROM #lec x WHERE x.num = n.num AND x.tipo = 2))
FROM #ln n;

-- ===================== 1. LECTURAS POR LINEA =====================
-- 1.1 CEROS cada 5 min: sin huecos > 30 min (a nivel de linea) mientras la linea esta ACTIVA
CREATE TABLE #g (num INT NOT NULL, seg_id INT NOT NULL, t DATETIME2(0) NOT NULL);
INSERT #g
SELECT s.num, s.seg_id, s.d FROM #seg s WHERE s.estado = 'ACTIVA'
UNION SELECT s.num, s.seg_id, s.h FROM #seg s WHERE s.estado = 'ACTIVA'
UNION SELECT x.num, x.seg_id, x.instante FROM #lec x JOIN #seg s ON s.seg_id = x.seg_id AND s.estado = 'ACTIVA' WHERE x.tipo = 1;
;WITH q AS (SELECT num, t, DATEDIFF(MINUTE, LAG(t) OVER (PARTITION BY seg_id ORDER BY t), t) gap FROM #g)
INSERT #res (est, cod, det)
SELECT CASE WHEN COUNT(q.t) = 0 THEN 'AVISO' WHEN SUM(CASE WHEN q.gap > 30 THEN 1 ELSE 0 END) > 0 THEN 'FALLO' ELSE 'OK' END, CONCAT('1.1_CEROS_5MIN_L', n.num),
  CASE WHEN COUNT(q.t) = 0 THEN N'la linea no tiene tramos ACTIVA en el mes'
       ELSE CONCAT('hueco maximo=', ISNULL(MAX(q.gap), 0), ' min (limite 30); huecos>30=', SUM(CASE WHEN q.gap > 30 THEN 1 ELSE 0 END),
                   ISNULL('; primero en ' + CONVERT(VARCHAR(16), MIN(CASE WHEN q.gap > 30 THEN q.t END), 120), '')) END
FROM #ln n LEFT JOIN q ON q.num = n.num GROUP BY n.num;

-- 1.2 CEROS por toma/inversor: huecos > 30 min sin justificar (se justifican por mantenimiento del CERO o relevo = cambio de equipo en la toma)
CREATE TABLE #tg (num INT, toma SMALLINT, inv SMALLINT, t DATETIME2(0), tp DATETIME2(0), gap INT, just BIT);
;WITH x AS (SELECT l.num, l.toma_num, l.inv, l.instante t, l.equipo_num e1,
                   LAG(l.instante) OVER (PARTITION BY l.toma_num, l.inv, l.seg_id ORDER BY l.instante) tp,
                   LAG(l.equipo_num) OVER (PARTITION BY l.toma_num, l.inv, l.seg_id ORDER BY l.instante) e0
            FROM #lec l JOIN #seg s ON s.seg_id = l.seg_id AND s.estado = 'ACTIVA' WHERE l.tipo = 1)
INSERT #tg
SELECT x.num, x.toma_num, x.inv, x.t, x.tp, DATEDIFF(MINUTE, x.tp, x.t),
       CASE WHEN x.e0 <> x.e1 OR EXISTS (SELECT 1 FROM dbo.IntervencionesMantenimiento i JOIN dbo.Equipos e ON e.equipo_id = i.equipo_id
                                         WHERE e.equipo_num IN (x.e0, x.e1) AND i.fecha_inicio <= DATEADD(HOUR, 1, x.t) AND ISNULL(i.fecha_fin, '9999-12-31') >= DATEADD(HOUR, -1, x.tp)) THEN 1 ELSE 0 END
FROM x WHERE x.tp IS NOT NULL AND DATEDIFF(MINUTE, x.tp, x.t) > 30;
INSERT #res (est, cod, det)
SELECT CASE WHEN SUM(CASE WHEN g.just = 0 THEN 1 ELSE 0 END) > 0 THEN 'FALLO' ELSE 'OK' END, CONCAT('1.2_CEROS_HUECOS_TOMA_L', n.num),
  CONCAT('huecos>30 min por toma: sin justificar=', ISNULL(SUM(CASE WHEN g.just = 0 THEN 1 ELSE 0 END), 0), ' justificados (mantenimiento/relevo)=', ISNULL(SUM(CASE WHEN g.just = 1 THEN 1 ELSE 0 END), 0),
         ISNULL('; max=' + CAST(MAX(CASE WHEN g.just = 0 THEN g.gap END) AS VARCHAR(10)) + ' min', ''),
         ISNULL('; ej. toma ' + MIN(CASE WHEN g.just = 0 THEN CONCAT(g.toma, '/', g.inv, ' ', CONVERT(VARCHAR(16), g.t, 120)) END), ''))
FROM #ln n LEFT JOIN #tg g ON g.num = n.num GROUP BY n.num;

-- 1.3 MT cada 20 min (por toma, dentro de tramos ACTIVA)
CREATE TABLE #mt (num INT, toma SMALLINT, t DATETIME2(0), gap INT);
INSERT #mt
SELECT l.num, l.toma_num, l.instante, DATEDIFF(MINUTE, LAG(l.instante) OVER (PARTITION BY l.toma_num, l.seg_id ORDER BY l.instante), l.instante)
FROM #lec l JOIN #seg s ON s.seg_id = l.seg_id AND s.estado = 'ACTIVA' WHERE l.tipo = 2;
INSERT #res (est, cod, det)
SELECT CASE WHEN EXISTS (SELECT 1 FROM #seg s WHERE s.num = n.num AND s.estado = 'ACTIVA') AND COUNT(m.t) = 0 THEN 'FALLO'
            WHEN SUM(CASE WHEN m.gap > 20 THEN 1 ELSE 0 END) > 0 THEN 'FALLO'
            WHEN SUM(CASE WHEN m.gap < 20 THEN 1 ELSE 0 END) > 0 OR SUM(CASE WHEN DATEDIFF(MINUTE, @ini, m.t) % 20 <> 0 THEN 1 ELSE 0 END) > 0 THEN 'AVISO' ELSE 'OK' END,
  CONCAT('1.3_MT_20MIN_L', n.num),
  CONCAT('lecturas MT=', COUNT(m.t), ' tomas=', COUNT(DISTINCT m.toma), '; huecos>20 min=', ISNULL(SUM(CASE WHEN m.gap > 20 THEN 1 ELSE 0 END), 0), ' (max ', ISNULL(MAX(m.gap), 0), ' min); pasos<20 min=',
         ISNULL(SUM(CASE WHEN m.gap < 20 THEN 1 ELSE 0 END), 0), '; fuera de rejilla de 20=', ISNULL(SUM(CASE WHEN DATEDIFF(MINUTE, @ini, m.t) % 20 <> 0 THEN 1 ELSE 0 END), 0))
FROM #ln n LEFT JOIN #mt m ON m.num = n.num GROUP BY n.num;

-- 1.4 linea apagada (tramo no ACTIVA): sin lecturas de marcha ni consumo; linea ACTIVA con CEROS: debe haber marcha
INSERT #res (est, cod, det)
SELECT CASE WHEN a.malas > 0 THEN 'FALLO' WHEN a.horas_act > 0 AND a.marcha = 0 THEN 'AVISO' ELSE 'OK' END, CONCAT('1.4_APAGADA_SIN_MARCHA_L', n.num),
  CONCAT('lecturas con marcha o consumo en tramos no ACTIVA=', a.malas, ' (horas no ACTIVA=', CAST(a.horas_no / 60.0 AS DECIMAL(8, 1)), '); lecturas de CEROS en marcha en tramos ACTIVA=', a.marcha)
FROM #ln n CROSS APPLY (SELECT
   (SELECT COUNT(*) FROM #lec x JOIN #seg s ON s.seg_id = x.seg_id WHERE x.num = n.num AND s.estado <> 'ACTIVA' AND (x.seg > 0 OR ISNULL(x.wh, 0) > 0)) malas,
   (SELECT ISNULL(SUM(DATEDIFF(MINUTE, s.d, s.h)), 0) FROM #seg s WHERE s.num = n.num AND s.estado <> 'ACTIVA') horas_no,
   (SELECT ISNULL(SUM(DATEDIFF(MINUTE, s.d, s.h)), 0) FROM #seg s WHERE s.num = n.num AND s.estado = 'ACTIVA') horas_act,
   (SELECT COUNT(*) FROM #lec x JOIN #seg s ON s.seg_id = x.seg_id WHERE x.num = n.num AND s.estado = 'ACTIVA' AND x.tipo = 1 AND x.seg > 0) marcha) a;

-- 1.5 CEROS sin marcha dentro de paros que detienen la linea (siguen conectados: lecturas si, seg_marcha 0)
INSERT #res (est, cod, det)
SELECT CASE WHEN x.k > 0 THEN 'FALLO' ELSE 'OK' END, CONCAT('1.5_CEROS_PARADOS_EN_PARO_L', n.num),
  CONCAT('lecturas de CEROS con marcha dentro de paros de linea que detienen=', x.k, '; paros de linea que detienen=', x.p)
FROM #ln n CROSS APPLY (SELECT
   (SELECT COUNT(*) FROM #lec l JOIN #par p ON p.num = l.num AND p.alcance = 'LINEA' AND p.detiene = 1 AND l.instante > p.inicio AND l.instante <= ISNULL(p.fin, @fin) WHERE l.num = n.num AND l.tipo = 1 AND l.seg > 0) k,
   (SELECT COUNT(*) FROM #par p WHERE p.num = n.num AND p.alcance = 'LINEA' AND p.detiene = 1) p) x;

-- 1.6 MT sin paros ni mantenimiento
SELECT @r = COUNT(*) FROM dbo.Paros p JOIN dbo.Equipos e ON e.equipo_id = p.equipo_id WHERE e.codigo LIKE 'MT-%' AND p.inicio < @fin AND ISNULL(p.fin, '9999-12-31') > @ini;
SELECT @r2 = COUNT(*) FROM dbo.IntervencionesMantenimiento i JOIN dbo.Equipos e ON e.equipo_id = i.equipo_id WHERE e.codigo LIKE 'MT-%' AND i.fecha_inicio < @fin AND ISNULL(i.fecha_fin, '9999-12-31') > @ini;
INSERT #res (est, cod, det) SELECT CASE WHEN @r = 0 AND @r2 = 0 THEN 'OK' ELSE 'FALLO' END, '1.6_MT_SIN_PAROS_NI_MANTENIMIENTO', CONCAT('paros de MT=', @r, '; intervenciones de MT=', @r2);

-- ===================== 2. LOTES =====================
CREATE TABLE #la (lote_id INT PRIMARY KEY, cod VARCHAR(40), num INT, prod INT, ini DATETIME2(0) NULL, fin DATETIME2(0) NULL, ip DATETIME2(0) NULL, fp DATETIME2(0) NULL,
                  m2 DECIMAL(14, 2) NULL, est VARCHAR(20), area DECIMAL(14, 6) NULL);
INSERT #la SELECT l.lote_id, l.codigo, l.linea, l.producto_id, l.inicio_real, l.fin_real, l.inicio_prog, l.fin_prog, l.m2_programados, l.estado, f.area_m2
FROM dbo.ProduccionLotes l JOIN #ln n ON n.num = l.linea LEFT JOIN dbo.ProduccionFormatos f ON f.formato_id = l.formato_id WHERE l.estado <> 'CANCELADO';
CREATE TABLE #lot (lote_id INT PRIMARY KEY, cod VARCHAR(40), num INT, prod INT, ini DATETIME2(0) NULL, fin DATETIME2(0) NULL, ip DATETIME2(0) NULL, fp DATETIME2(0) NULL,
                   m2 DECIMAL(14, 2) NULL, est VARCHAR(20), area DECIMAL(14, 6) NULL, ov_i DATETIME2(0), ov_f DATETIME2(0));
INSERT #lot
SELECT la.lote_id, la.cod, la.num, la.prod, la.ini, la.fin, la.ip, la.fp, la.m2, la.est, la.area,
       CASE WHEN ISNULL(la.ini, la.ip) > @ini THEN ISNULL(la.ini, la.ip) ELSE @ini END,
       CASE WHEN ISNULL(la.fin, @fin) < @fin THEN ISNULL(la.fin, @fin) ELSE @fin END
FROM #la la
WHERE ISNULL(la.ini, la.ip) < @fin AND ISNULL(la.fin, CASE WHEN la.ini IS NULL THEN ISNULL(la.fp, '9999-12-31') ELSE '9999-12-31' END) > @ini;
SELECT @r = COUNT(*) FROM #lot;
INSERT #res (est, cod, det) SELECT CASE WHEN @r > 0 THEN 'OK' ELSE 'AVISO' END, '2.0_LOTES_DEL_MES',
  CONCAT('lotes que tocan el mes en las lineas pedidas=', @r, ISNULL(CONCAT(' (', (SELECT STRING_AGG(CAST(cod AS NVARCHAR(MAX)), ', ') WITHIN GROUP (ORDER BY num, ini) FROM #lot), ')'), ''));

-- 2.1 sin horas NULL (lote y tramos)
SELECT @r = COUNT(*), @txt = LEFT(STRING_AGG(CAST(cod AS NVARCHAR(MAX)), ', '), 300) FROM #lot WHERE ini IS NULL OR ip IS NULL OR fp IS NULL OR (fin IS NULL AND est = 'TERMINADO') OR (fin IS NOT NULL AND est <> 'TERMINADO');
SELECT @r2 = COUNT(*) FROM dbo.ProduccionTramos t JOIN #lot l ON l.lote_id = t.lote_id WHERE t.inicio_real IS NULL OR t.inicio_clic IS NULL OR (l.fin IS NOT NULL AND (t.fin_real IS NULL OR t.cierre_clic IS NULL));
INSERT #res (est, cod, det) SELECT CASE WHEN @r = 0 AND @r2 = 0 THEN 'OK' ELSE 'FALLO' END, '2.1_LOTES_SIN_HORAS_NULL',
  CONCAT('lotes con horas NULL o estado incoherente con fin_real=', @r, ISNULL(' (' + @txt + ')', ''), '; tramos con horas NULL=', @r2);

-- 2.2 inicio/fin dentro de rango y coherentes; corte mensual del lote presente
SELECT @r = COUNT(*), @txt = LEFT(STRING_AGG(CAST(cod AS NVARCHAR(MAX)), ', '), 300) FROM #lot
 WHERE ini > @fin OR ini < '2026-07-01T13:05:00' OR (fin IS NOT NULL AND (fin <= ini OR fin > @corte)) OR (ini IS NOT NULL AND ini > @corte);
INSERT #res (est, cod, det) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, '2.2_LOTES_FECHAS_EN_RANGO', CONCAT('lotes con fechas fuera de rango o fin<=inicio=', @r, ISNULL(' (' + @txt + ')', ''));
SELECT @r = COUNT(*), @txt = LEFT(STRING_AGG(CAST(l.cod AS NVARCHAR(MAX)), ', '), 300)
FROM #lot l WHERE DATEDIFF(MINUTE, l.ov_i, l.ov_f) > 0 AND NOT EXISTS (SELECT 1 FROM dbo.ProduccionLoteMes m WHERE m.lote_id = l.lote_id AND m.mes = @mes);
SELECT @r2 = COUNT(*) FROM #lot l JOIN dbo.ProduccionLoteMes m ON m.lote_id = l.lote_id AND m.mes = @mes WHERE m.desde < @ini OR m.hasta > @fin OR m.desde >= m.hasta;
INSERT #res (est, cod, det) SELECT CASE WHEN @r2 > 0 THEN 'FALLO' WHEN @r > 0 AND @abierto = 1 THEN 'AVISO' WHEN @r > 0 THEN 'FALLO' ELSE 'OK' END, '2.3_LOTES_CORTE_DEL_MES',
  CONCAT('lotes sin fila ProduccionLoteMes del mes=', @r, ISNULL(' (' + @txt + ')', ''), '; filas con desde/hasta fuera del rango=', @r2, CASE WHEN @abierto = 1 THEN ' (mes abierto: sin corte esperado)' ELSE '' END);

-- 2.4 sin solaparse en la misma linea
SELECT @r = COUNT(*), @txt = LEFT(STRING_AGG(CONCAT(a.cod, '/', b.cod), ', '), 300)
FROM #la a JOIN #la b ON a.num = b.num AND a.lote_id < b.lote_id AND ISNULL(a.ini, a.ip) < ISNULL(b.fin, '9999-12-31') AND ISNULL(b.ini, b.ip) < ISNULL(a.fin, '9999-12-31');
INSERT #res (est, cod, det) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, '2.4_LOTES_SIN_SOLAPE', CONCAT('pares de lotes solapados en la misma linea=', @r, ISNULL(' (' + @txt + ')', ''));

-- 2.5 entre lotes consecutivos: paro de cambio (referencia ~45 min entre Cervino 54 y Solera 56; formato 6-8 h el resto)
CREATE TABLE #par2 (num INT, prev_cod VARCHAR(40), next_cod VARCHAR(40), gap INT NULL, esperado VARCHAR(20), hay_paro INT, causa_ok INT, dur_paro INT NULL, prev_fin DATETIME2(0), prev_prod INT, next_prod INT);
;WITH s AS (SELECT a.*, LEAD(a.cod) OVER (PARTITION BY a.num ORDER BY a.ini) nxt, LEAD(a.ini) OVER (PARTITION BY a.num ORDER BY a.ini) nini, LEAD(a.prod) OVER (PARTITION BY a.num ORDER BY a.ini) nprod
            FROM #la a WHERE a.ini IS NOT NULL)
INSERT #par2
SELECT s.num, s.cod, s.nxt, CASE WHEN s.fin IS NULL THEN NULL ELSE DATEDIFF(MINUTE, s.fin, s.nini) END,
       CASE WHEN s.prod IN (54, 56) AND s.nprod IN (54, 56) AND s.prod <> s.nprod THEN 'CAMBIO_REFERENCIA' ELSE 'CAMBIO_FORMATO' END,
       (SELECT COUNT(*) FROM dbo.Paros p JOIN dbo.CausasParo cp ON cp.causa_id = p.causa_id JOIN #ln n ON n.linea_id = p.linea_id AND n.num = s.num
         WHERE p.alcance = 'LINEA' AND cp.codigo LIKE 'CAMBIO_%' AND p.inicio < s.nini AND ISNULL(p.fin, '9999-12-31') > s.fin),
       (SELECT COUNT(*) FROM dbo.Paros p JOIN dbo.CausasParo cp ON cp.causa_id = p.causa_id JOIN #ln n ON n.linea_id = p.linea_id AND n.num = s.num
         WHERE p.alcance = 'LINEA' AND cp.codigo = CASE WHEN s.prod IN (54, 56) AND s.nprod IN (54, 56) AND s.prod <> s.nprod THEN 'CAMBIO_REFERENCIA' ELSE 'CAMBIO_FORMATO' END
           AND p.inicio < s.nini AND ISNULL(p.fin, '9999-12-31') > s.fin),
       (SELECT MAX(DATEDIFF(MINUTE, p.inicio, p.fin)) FROM dbo.Paros p JOIN dbo.CausasParo cp ON cp.causa_id = p.causa_id JOIN #ln n ON n.linea_id = p.linea_id AND n.num = s.num
         WHERE p.alcance = 'LINEA' AND cp.codigo LIKE 'CAMBIO_%' AND p.inicio < s.nini AND ISNULL(p.fin, '9999-12-31') > s.fin),
       s.fin, s.prod, s.nprod
FROM s WHERE s.nxt IS NOT NULL AND s.nini >= @ini AND s.nini < @fin;
INSERT #res (est, cod, det)
SELECT CASE WHEN p.gap IS NULL OR p.gap < 0 OR p.hay_paro = 0 THEN 'FALLO'
            WHEN p.causa_ok = 0 THEN 'AVISO'
            WHEN p.esperado = 'CAMBIO_REFERENCIA' AND p.gap NOT BETWEEN 30 AND 90 THEN 'AVISO'
            WHEN p.esperado = 'CAMBIO_FORMATO' AND p.gap NOT BETWEEN 330 AND 510 THEN 'AVISO' ELSE 'OK' END,
       CONCAT('2.5_CAMBIO_ENTRE_LOTES_L', p.num, '_', p.next_cod),
       CONCAT(p.prev_cod, ' -> ', p.next_cod, ' (producto ', p.prev_prod, '->', p.next_prod, ', esperado ', p.esperado, '): parada=', ISNULL(CAST(p.gap AS VARCHAR(10)), 'lote anterior abierto'), ' min; paros de cambio=', p.hay_paro,
              ' de la causa esperada=', p.causa_ok, '; duracion del paro=', ISNULL(CAST(p.dur_paro AS VARCHAR(10)), '-'), ' min')
FROM #par2 p;
SELECT @r = COUNT(*) FROM #par2;
INSERT #res (est, cod, det) SELECT 'OK', '2.5_CAMBIOS_REVISADOS', CONCAT('transiciones entre lotes que empiezan en el mes=', @r);

-- 2.6 de 3 a 4 lotes por mes y linea desde septiembre (AVISO si fuera de rango; lote puede cruzar de mes)
INSERT #res (est, cod, det)
SELECT CASE WHEN @desdesep = 0 THEN 'OK' WHEN NOT EXISTS (SELECT 1 FROM #seg s WHERE s.num = n.num AND s.estado = 'ACTIVA') THEN 'OK'
            WHEN k.inicia BETWEEN 3 AND 4 OR k.toca BETWEEN 3 AND 4 THEN 'OK' ELSE 'AVISO' END,
       CONCAT('2.6_LOTES_POR_MES_L', n.num),
       CONCAT('lotes que inician en el mes=', k.inicia, '; lotes que tocan el mes=', k.toca, CASE WHEN @desdesep = 0 THEN ' (regla de 3-4 desde septiembre; informativo)' ELSE ' (esperado 3-4)' END,
              CASE WHEN @abierto = 1 THEN ' (diciembre: mes parcial)' ELSE '' END)
FROM #ln n CROSS APPLY (SELECT (SELECT COUNT(*) FROM #lot l WHERE l.num = n.num AND l.ini >= @ini AND l.ini < @fin) inicia, (SELECT COUNT(*) FROM #lot l WHERE l.num = n.num) toca) k;

-- 2.7 CEROS en marcha = puestos / dobles del producto (maximo simultaneo dentro del lote en el mes)
CREATE TABLE #pr (prod INT PRIMARY KEY, nom VARCHAR(20), pue INT, dob INT, m2 DECIMAL(12, 0));
INSERT #pr VALUES (55, 'Itria gris', 5, 1, 72000), (54, 'Cervino blanco', 4, 2, 68000), (56, 'Solera', 6, 1, 68000), (71, 'Crosella plata', 7, 4, 60000);
CREATE TABLE #inst (num INT NOT NULL, instante DATETIME2(0) NOT NULL, nc INT, ni INT, PRIMARY KEY (num, instante));
INSERT #inst SELECT num, instante, COUNT(DISTINCT equipo_num), COUNT(DISTINCT CONCAT(toma_num, '/', inv)) FROM #lec WHERE tipo = 1 AND seg > 0 GROUP BY num, instante;
INSERT #res (est, cod, det)
SELECT CASE WHEN p.prod IS NULL THEN 'AVISO' WHEN DATEDIFF(MINUTE, l.ov_i, l.ov_f) < 180 THEN 'OK'
            WHEN m.mc = p.pue AND m.md = p.dob THEN 'OK' ELSE 'FALLO' END,
       CONCAT('2.7_CEROS_EN_MARCHA_', l.cod),
       CASE WHEN p.prod IS NULL THEN CONCAT('producto ', l.prod, ' sin regla de puestos/dobles en el plan')
            WHEN DATEDIFF(MINUTE, l.ov_i, l.ov_f) < 180 THEN CONCAT('tramo del lote en el mes < 3 h (', DATEDIFF(MINUTE, l.ov_i, l.ov_f), ' min): no se evalua')
            ELSE CONCAT(p.nom, ': esperado ', p.pue, ' CEROS / ', p.dob, ' dobles (', p.pue + p.dob, ' motores); maximo simultaneo en marcha=', ISNULL(m.mc, 0), ' CEROS / ', ISNULL(m.md, 0), ' dobles (', ISNULL(m.mi, 0), ' motores)') END
FROM #lot l LEFT JOIN #pr p ON p.prod = l.prod
OUTER APPLY (SELECT MAX(i.nc) mc, MAX(i.ni) mi, MAX(i.ni - i.nc) md FROM #inst i WHERE i.num = l.num AND i.instante > l.ov_i AND i.instante <= l.ov_f) m;

-- 2.8 piezas / m2 del lote cerrado en el mes coherentes con los m2 programados (+-5 %), cierre censado y m2 del plan
CREATE TABLE #cie (lote_id INT PRIMARY KEY, sm2 DECIMAL(16, 2), sp DECIMAL(16, 2), n INT, cens DECIMAL(16, 2));
INSERT #cie
SELECT l.lote_id, SUM(m.m2), SUM(m.piezas), COUNT(m.mes),
       (SELECT TOP (1) ISNULL(c.m2_censado_primera, 0) + ISNULL(c.m2_censado_segunda, 0) + ISNULL(c.m2_censado_tercera, 0) + ISNULL(c.m2_censado_rotura, 0) FROM dbo.ProduccionLoteCierre c WHERE c.lote_id = l.lote_id ORDER BY c.version DESC)
FROM #lot l LEFT JOIN dbo.ProduccionLoteMes m ON m.lote_id = l.lote_id WHERE l.fin IS NOT NULL AND l.fin >= @ini AND l.fin < @fin GROUP BY l.lote_id;
INSERT #res (est, cod, det)
SELECT CASE WHEN c.n = 0 OR c.sm2 IS NULL OR l.m2 IS NULL OR l.m2 = 0 THEN 'FALLO'
            WHEN ABS(c.sm2 - l.m2) > 0.05 * l.m2 THEN 'FALLO'
            WHEN l.area IS NOT NULL AND c.sm2 > 0 AND ABS(c.sp * l.area - c.sm2) > 0.05 * c.sm2 THEN 'FALLO'
            WHEN c.cens IS NOT NULL AND ABS(c.cens - l.m2) > 0.05 * l.m2 THEN 'FALLO'
            WHEN c.cens IS NULL THEN 'AVISO' ELSE 'OK' END,
       CONCAT('2.8_PIEZAS_M2_', l.cod),
       CONCAT('programados=', l.m2, ' m2; suma ProduccionLoteMes=', ISNULL(CAST(c.sm2 AS VARCHAR(20)), 'NULL'), ' m2 en ', c.n, ' mes(es); piezas=', ISNULL(CAST(c.sp AS VARCHAR(20)), 'NULL'), ' x ', ISNULL(CAST(l.area AS VARCHAR(12)), '?'), ' m2/pieza = ',
              ISNULL(CAST(CAST(c.sp * l.area AS DECIMAL(16, 0)) AS VARCHAR(20)), 'NULL'), ' m2; cierre censado=', ISNULL(CAST(c.cens AS VARCHAR(20)), 'sin cierre'))
FROM #lot l JOIN #cie c ON c.lote_id = l.lote_id;
SELECT @r = COUNT(*) FROM #cie;
INSERT #res (est, cod, det) SELECT 'OK', '2.8_LOTES_CERRADOS_EN_EL_MES', CONCAT('lotes con fin_real dentro del mes=', @r);
-- m2 del plan desde septiembre (AVISO si difiere de la tabla de productos)
INSERT #res (est, cod, det)
SELECT 'AVISO', CONCAT('2.9_M2_DEL_PLAN_', l.cod), CONCAT('m2 programados=', l.m2, ' vs plan ', p.nom, '=', p.m2, ' (lote que inicia en el mes)')
FROM #lot l JOIN #pr p ON p.prod = l.prod WHERE @desdesep = 1 AND l.ini >= @ini AND l.ini < @fin AND l.m2 <> p.m2;

-- 2.10 al corte (diciembre) cada linea ACTIVA al final tiene su lote EN_PROCESO (fin_real NULL); en otros meses informativo
INSERT #res (est, cod, det)
SELECT CASE WHEN @abierto = 0 THEN 'OK' WHEN s.estado <> 'ACTIVA' THEN 'OK' WHEN (SELECT COUNT(*) FROM #la a WHERE a.num = n.num AND a.fin IS NULL AND a.ini IS NOT NULL) = 1 THEN 'OK' ELSE 'AVISO' END,
       CONCAT('2.10_LOTE_EN_PROCESO_AL_CORTE_L', n.num),
       CONCAT('estado de la linea al fin del rango=', s.estado, '; lotes abiertos (fin_real NULL)=', (SELECT COUNT(*) FROM #la a WHERE a.num = n.num AND a.fin IS NULL AND a.ini IS NOT NULL), CASE WHEN @abierto = 0 THEN ' (solo se exige en el corte de diciembre)' ELSE ' (esperado 1 si la linea esta ACTIVA)' END)
FROM #ln n CROSS APPLY (SELECT TOP (1) s0.estado FROM #seg s0 WHERE s0.num = n.num ORDER BY s0.h DESC) s;

-- ===================== 3. PAROS =====================
-- 3.1 ningun paro abierto salvo los del lote EN_PROCESO al corte
SELECT @r = COUNT(*), @txt = LEFT(STRING_AGG(CONCAT('L', p.num, ' ', CONVERT(VARCHAR(16), p.inicio, 120)), '; '), 300)
FROM #par p WHERE p.fin IS NULL AND p.num IN (SELECT num FROM #ln) AND NOT EXISTS (SELECT 1 FROM #la a WHERE a.num = p.num AND a.fin IS NULL AND a.ini IS NOT NULL AND a.ini <= p.inicio);
SELECT @r2 = COUNT(*) FROM #par p WHERE p.fin IS NULL AND p.num IN (SELECT num FROM #ln);
SELECT @r3 = COUNT(*) FROM #par p WHERE p.fin IS NOT NULL AND p.fin < p.inicio;
INSERT #res (est, cod, det) SELECT CASE WHEN @r > 0 OR @r3 > 0 THEN 'FALLO' ELSE 'OK' END, '3.1_PAROS_ABIERTOS',
  CONCAT('paros abiertos del mes=', @r2, ' de los cuales sin lote EN_PROCESO que los respalde=', @r, ISNULL(' (' + @txt + ')', ''), '; paros con fin < inicio=', @r3);

-- 3.2 cada lote tiene >= 1 paro no programado (AVISO si no); duraciones 30-150 min (AVISO fuera de 25-160)
INSERT #res (est, cod, det)
SELECT CASE WHEN DATEDIFF(DAY, l.ov_i, l.ov_f) < 3 THEN 'OK' WHEN u.k = 0 THEN 'AVISO' WHEN u.fuera > 0 THEN 'AVISO' ELSE 'OK' END,
       CONCAT('3.2_PAROS_NO_PROGRAMADOS_', l.cod),
       CASE WHEN DATEDIFF(DAY, l.ov_i, l.ov_f) < 3 THEN CONCAT('tramo del lote en el mes < 3 dias: no se evalua (paros no programados=', u.k, ')')
            ELSE CONCAT('paros no programados del lote en el mes=', u.k, '; con duracion fuera de 25-160 min=', u.fuera, '; abiertos=', u.ab) END
FROM #lot l CROSS APPLY (SELECT COUNT(*) k, ISNULL(SUM(CASE WHEN p.fin IS NOT NULL AND DATEDIFF(MINUTE, p.inicio, p.fin) NOT BETWEEN 25 AND 160 THEN 1 ELSE 0 END), 0) fuera, ISNULL(SUM(CASE WHEN p.fin IS NULL THEN 1 ELSE 0 END), 0) ab
                         FROM #par p JOIN dbo.CausasParo cp ON cp.causa_id = p.causa_id AND cp.planificado = 0
                         WHERE p.num = l.num AND p.inicio >= l.ov_i AND p.inicio < l.ov_f) u;

-- ===================== 4. REGLA DEL 30 % =====================
-- Ventana = (CERO, instante) en marcha; marcada = temp motor prom > 65 C o corriente prom > 24 A (como verificar_L3_lote2). % = marcadas / ventanas del ciclo desde el 01/07 o desde el ultimo mantenimiento que reinicia ciclo.
CREATE TABLE #ci (equipo_num SMALLINT NOT NULL, cini DATETIME2(0) NOT NULL, PRIMARY KEY (equipo_num, cini));
INSERT #ci SELECT e.equipo_num, '2026-07-01T00:00:00' FROM dbo.Equipos e WHERE e.tipo_equipo_num = 1 AND e.equipo_num IS NOT NULL;
INSERT #ci SELECT DISTINCT e.equipo_num, CAST(i.fecha_fin AS DATETIME2(0)) FROM dbo.IntervencionesMantenimiento i JOIN dbo.Equipos e ON e.equipo_id = i.equipo_id
 WHERE e.tipo_equipo_num = 1 AND e.equipo_num IS NOT NULL AND i.reinicia_ciclo = 1 AND i.fecha_fin IS NOT NULL AND i.fecha_fin > '2026-07-01' AND i.fecha_fin < @fin;
CREATE TABLE #d (equipo_num SMALLINT NOT NULL, cini DATETIME2(0) NOT NULL, dia DATE NOT NULL, v INT NOT NULL, k INT NOT NULL, PRIMARY KEY (equipo_num, cini, dia));
INSERT #d
SELECT w.equipo_num, c.cini, CAST(DATEADD(HOUR, -5, w.instante) AS DATE), COUNT(*), SUM(w.mk)
FROM (SELECT l.equipo_num, l.instante, MAX(CASE WHEN l.temp_motor_prom_dc > 650 OR l.corr_prom_ca > 240 THEN 1 ELSE 0 END) mk
      FROM dbo.LecturasInversor5min l WHERE l.instante > '2026-07-01' AND l.instante <= @fin AND l.seg_marcha > 0 AND l.equipo_num IN (SELECT equipo_num FROM #ci)
      GROUP BY l.equipo_num, l.instante) w
CROSS APPLY (SELECT TOP (1) c.cini FROM #ci c WHERE c.equipo_num = w.equipo_num AND c.cini < w.instante ORDER BY c.cini DESC) c
GROUP BY w.equipo_num, c.cini, CAST(DATEADD(HOUR, -5, w.instante) AS DATE);
CREATE TABLE #pct (equipo_num SMALLINT NOT NULL, cini DATETIME2(0) NOT NULL, dia DATE NOT NULL, v INT NOT NULL, k INT NOT NULL, pct FLOAT NOT NULL, PRIMARY KEY (equipo_num, cini, dia));
;WITH c AS (SELECT equipo_num, cini, dia, SUM(v) OVER (PARTITION BY equipo_num, cini ORDER BY dia ROWS UNBOUNDED PRECEDING) V, SUM(k) OVER (PARTITION BY equipo_num, cini ORDER BY dia ROWS UNBOUNDED PRECEDING) K FROM #d)
INSERT #pct SELECT equipo_num, cini, dia, V, K, K * 100.0 / V FROM c;
CREATE TABLE #cru (equipo_num SMALLINT, cini DATETIME2(0), dia DATE, atendida INT, abierto INT);
INSERT #cru
SELECT p.equipo_num, p.cini, MIN(p.dia), 0, CASE WHEN EXISTS (SELECT 1 FROM #ci c2 WHERE c2.equipo_num = p.equipo_num AND c2.cini > p.cini) THEN 0 ELSE 1 END
FROM #pct p WHERE p.v >= 288 AND p.pct >= 30 GROUP BY p.equipo_num, p.cini;
UPDATE c SET atendida = (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento i JOIN dbo.Equipos e ON e.equipo_id = i.equipo_id
                          WHERE e.equipo_num = c.equipo_num AND i.clase = 'CORRECTIVO' AND i.fecha_inicio >= DATEADD(DAY, -1, CAST(c.dia AS DATETIME2(0))) AND i.fecha_inicio <= @fin
                            AND (NOT EXISTS (SELECT 1 FROM #ci c2 WHERE c2.equipo_num = c.equipo_num AND c2.cini > c.cini) OR i.fecha_inicio < (SELECT MIN(c2.cini) FROM #ci c2 WHERE c2.equipo_num = c.equipo_num AND c2.cini > c.cini)))
FROM #cru c;
-- 4.1 todo CERO que cruza el 30 % (cruce del mes o ciclo aun abierto) pasa luego a mantenimiento correctivo; pendientes de los ultimos 10 dias = AVISO
INSERT #res (est, cod, det)
SELECT CASE WHEN c.atendida > 0 THEN 'OK' WHEN c.dia >= DATEADD(DAY, -10, @finloc) THEN 'AVISO' ELSE 'FALLO' END,
       CONCAT('4.1_CRUCE_30_', e.codigo),
       CONCAT('cruza 30 % el ', CONVERT(VARCHAR(10), c.dia, 120), ' (ciclo desde ', CONVERT(VARCHAR(10), c.cini, 120), ', % al fin del rango=', CAST(f.pct AS DECIMAL(5, 1)), '); mantenimientos correctivos posteriores=', c.atendida,
              CASE WHEN c.atendida = 0 AND c.dia >= DATEADD(DAY, -10, @finloc) THEN ' (pendiente: cruzo hace < 10 dias)' ELSE '' END)
FROM #cru c JOIN dbo.Equipos e ON e.equipo_num = c.equipo_num
CROSS APPLY (SELECT TOP (1) p.pct FROM #pct p WHERE p.equipo_num = c.equipo_num AND p.cini = c.cini ORDER BY p.dia DESC) f
WHERE c.dia <= @finloc AND (c.dia >= @mes OR c.abierto = 1);
SELECT @r = COUNT(*) FROM #cru c WHERE c.dia <= @finloc AND (c.dia >= @mes OR c.abierto = 1);
INSERT #res (est, cod, det) SELECT 'OK', '4.1_CRUCES_REVISADOS', CONCAT('CEROS con ciclo que cruza 30 % (en el mes o aun abiertos)=', @r);
-- 4.2 cada mantenimiento correctivo de un CERO iniciado en el mes llega con el ciclo ya en >= 30 %
CREATE TABLE #corr (i_id UNIQUEIDENTIFIER PRIMARY KEY, cod VARCHAR(30), enum SMALLINT, equipo_id UNIQUEIDENTIFIER, ini DATETIME2(0), fin DATETIME2(0), pct FLOAT NULL, relevo INT NULL, banco INT NULL, marcha INT NULL);
INSERT #corr (i_id, cod, enum, equipo_id, ini, fin)
SELECT i.intervencion_id, e.codigo, e.equipo_num, e.equipo_id, CAST(i.fecha_inicio AS DATETIME2(0)), CAST(i.fecha_fin AS DATETIME2(0))
FROM dbo.IntervencionesMantenimiento i JOIN dbo.Equipos e ON e.equipo_id = i.equipo_id WHERE i.clase = 'CORRECTIVO' AND e.tipo_equipo_num = 1 AND i.fecha_inicio >= @ini AND i.fecha_inicio < @fin;
UPDATE c SET pct = x.pct FROM #corr c OUTER APPLY (SELECT TOP (1) p.pct FROM #pct p WHERE p.equipo_num = c.enum AND p.cini = (SELECT MAX(c2.cini) FROM #ci c2 WHERE c2.equipo_num = c.enum AND c2.cini < c.ini)
                                                  AND p.dia <= CAST(DATEADD(HOUR, -5, c.ini) AS DATE) ORDER BY p.dia DESC) x;
INSERT #res (est, cod, det)
SELECT CASE WHEN c.pct IS NULL OR c.pct < 30 THEN 'FALLO' ELSE 'OK' END, CONCAT('4.2_CORRECTIVO_CRUZO_30_', c.cod),
       CONCAT('correctivo iniciado ', CONVERT(VARCHAR(16), c.ini, 120), '; % del ciclo al iniciar=', ISNULL(CAST(CAST(c.pct AS DECIMAL(5, 1)) AS VARCHAR(10)), 'sin ventanas'), ' (debe ser >= 30)')
FROM #corr c;
SELECT @r = COUNT(*) FROM #corr;
INSERT #res (est, cod, det) SELECT 'OK', '4.2_CORRECTIVOS_REVISADOS', CONCAT('mantenimientos correctivos de CEROS iniciados en el mes=', @r);
-- 4.3 CEROS >= 20 % al fin del rango (informativo; los leves deben quedar < 30 %, lo exige 4.1)
SELECT @r = COUNT(*), @txt = LEFT(STRING_AGG(CAST(CONCAT(e.codigo, '=', CAST(f.pct AS DECIMAL(5, 1)), '%') AS NVARCHAR(MAX)), ', ') WITHIN GROUP (ORDER BY f.pct DESC), 700)
FROM dbo.Equipos e CROSS APPLY (SELECT TOP (1) p.pct, p.dia FROM #pct p WHERE p.equipo_num = e.equipo_num ORDER BY p.cini DESC, p.dia DESC) f
WHERE e.tipo_equipo_num = 1 AND f.pct >= 20 AND f.dia >= DATEADD(DAY, -3, @finloc);
INSERT #res (est, cod, det) SELECT 'OK', '4.3_CEROS_20_PCT_INFORMATIVO', CONCAT('CEROS en marcha con ciclo >= 20 % al fin del rango=', @r, ISNULL(': ' + @txt, ''));

-- ===================== 5. MANTENIMIENTO =====================
-- 5.1 relevo de cada correctivo (otro CERO toma las tomas del averiado en 3 dias) y marcha durante el mantenimiento
UPDATE c SET relevo = (SELECT COUNT(DISTINCT r.equipo_num) FROM dbo.LecturasInversor5min r
                       WHERE r.instante > c.ini AND r.instante <= DATEADD(DAY, 3, c.ini) AND r.seg_marcha > 0 AND r.equipo_num IS NOT NULL AND r.equipo_num <> c.enum
                         AND EXISTS (SELECT 1 FROM dbo.LecturasInversor5min p WHERE p.toma_num = r.toma_num AND p.inversor_num = r.inversor_num AND p.equipo_num = c.enum
                                       AND p.instante > DATEADD(DAY, -3, c.ini) AND p.instante <= c.ini AND p.seg_marcha > 0)),
             marcha = (SELECT COUNT(*) FROM dbo.LecturasInversor5min m WHERE m.equipo_num = c.enum AND m.seg_marcha > 0 AND m.instante > DATEADD(MINUTE, 10, c.ini) AND m.instante <= ISNULL(c.fin, @fin))
FROM #corr c;
INSERT #res (est, cod, det)
SELECT CASE WHEN c.marcha > 0 THEN 'FALLO' WHEN c.relevo > 0 THEN 'OK' WHEN c.ini > DATEADD(DAY, -3, @fin) THEN 'AVISO' ELSE 'FALLO' END, CONCAT('5.1_RELEVO_', c.cod),
       CONCAT('correctivo ', CONVERT(VARCHAR(16), c.ini, 120), ' -> ', ISNULL(CONVERT(VARCHAR(16), c.fin, 120), 'abierto'), '; CEROS de relevo en las tomas del averiado en 3 dias=', c.relevo, '; lecturas en marcha del averiado durante su mantenimiento=', c.marcha)
FROM #corr c;
-- 5.2 reparado vuelve al banco (Banco 1/2 o Disponibles) hasta 14 dias despues de fin del mantenimiento
UPDATE c SET banco = (SELECT COUNT(*) FROM dbo.UbicacionesActivo u JOIN dbo.Lugares lg ON lg.lugar_id = u.lugar_id
                      WHERE u.tipo_activo = 'EQUIPO' AND u.activo_id = c.equipo_id AND lg.codigo IN ('BANCO_1', 'BANCO_2', 'DISPONIBLES')
                        AND u.desde >= DATEADD(HOUR, -1, c.fin) AND u.desde <= DATEADD(DAY, 14, c.fin))
FROM #corr c WHERE c.fin IS NOT NULL;
INSERT #res (est, cod, det)
SELECT CASE WHEN c.fin IS NULL THEN 'AVISO' WHEN c.banco > 0 THEN 'OK' WHEN DATEADD(DAY, 14, c.fin) > @fin THEN 'AVISO' ELSE 'FALLO' END, CONCAT('5.2_VUELVE_AL_BANCO_', c.cod),
       CASE WHEN c.fin IS NULL THEN 'mantenimiento sin fecha de fin' ELSE CONCAT('fin del mantenimiento ', CONVERT(VARCHAR(16), c.fin, 120), '; ubicaciones de banco/disponibles registradas dentro de 14 dias=', ISNULL(c.banco, 0),
                                                                              CASE WHEN c.banco = 0 AND DATEADD(DAY, 14, c.fin) > @fin THEN ' (aun dentro del plazo al fin del rango)' ELSE '' END) END
FROM #corr c;
-- 5.3 ningun CERO en marcha mientras esta en cualquier intervencion del mes (preventivo o correctivo)
SELECT @r = COUNT(*), @txt = LEFT(STRING_AGG(CONCAT(e.codigo, ' ', CONVERT(VARCHAR(16), i.fecha_inicio, 120)), '; '), 300)
FROM dbo.IntervencionesMantenimiento i JOIN dbo.Equipos e ON e.equipo_id = i.equipo_id
WHERE e.tipo_equipo_num = 1 AND i.fecha_inicio < @fin AND ISNULL(i.fecha_fin, @fin) > @ini
  AND EXISTS (SELECT 1 FROM #lec l WHERE l.equipo_num = e.equipo_num AND l.seg > 0 AND l.instante > DATEADD(MINUTE, 10, i.fecha_inicio) AND l.instante <= ISNULL(i.fecha_fin, @fin));
INSERT #res (est, cod, det) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, '5.3_SIN_MARCHA_EN_MANTENIMIENTO', CONCAT('intervenciones del mes con el CERO en marcha mientras dura=', @r, ISNULL(' (' + @txt + ')', ''));
-- 5.4 octubre: preventivos trimestrales (CERO con >= 85 dias desde el 01/07, su primer dia de marcha o su ultimo mantenimiento)
IF @mes = '2026-10-01'
BEGIN
  CREATE TABLE #pv (cod VARCHAR(30), enum SMALLINT, base DATE, debe BIT, tiene INT, en_cambio INT, dur_h DECIMAL(8, 1));
  INSERT #pv
  SELECT e.codigo, e.equipo_num,
         (SELECT MAX(b) FROM (VALUES (CAST('2026-07-01' AS DATE)), ((SELECT MIN(d.dia) FROM #d d WHERE d.equipo_num = e.equipo_num)),
                                     ((SELECT MAX(CAST(DATEADD(HOUR, -5, i.fecha_fin) AS DATE)) FROM dbo.IntervencionesMantenimiento i WHERE i.equipo_id = e.equipo_id AND i.fecha_fin < @ini))) v(b)),
         0, 0, 0, 0
  FROM dbo.Equipos e WHERE e.tipo_equipo_num = 1 AND EXISTS (SELECT 1 FROM #lec l WHERE l.equipo_num = e.equipo_num AND l.seg > 0);
  UPDATE #pv SET debe = CASE WHEN DATEDIFF(DAY, base, @mes) >= 85 THEN 1 ELSE 0 END;
  UPDATE p SET tiene = (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento i JOIN dbo.Equipos e ON e.equipo_id = i.equipo_id WHERE e.equipo_num = p.enum AND i.clase = 'PREVENTIVO' AND i.fecha_inicio >= @ini AND i.fecha_inicio < @fin),
               en_cambio = (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento i JOIN dbo.Equipos e ON e.equipo_id = i.equipo_id JOIN #par pp ON pp.alcance = 'LINEA' AND pp.inicio <= i.fecha_inicio AND ISNULL(pp.fin, @fin) >= i.fecha_inicio
                              JOIN dbo.CausasParo cp ON cp.causa_id = pp.causa_id AND cp.codigo LIKE 'CAMBIO_%' WHERE e.equipo_num = p.enum AND i.clase = 'PREVENTIVO' AND i.fecha_inicio >= @ini AND i.fecha_inicio < @fin),
               dur_h = (SELECT MIN(DATEDIFF(MINUTE, i.fecha_inicio, i.fecha_fin) / 60.0) FROM dbo.IntervencionesMantenimiento i JOIN dbo.Equipos e ON e.equipo_id = i.equipo_id WHERE e.equipo_num = p.enum AND i.clase = 'PREVENTIVO' AND i.fecha_inicio >= @ini AND i.fecha_inicio < @fin)
  FROM #pv p;
  SELECT @r = COUNT(*), @txt = LEFT(STRING_AGG(cod, ', '), 400) FROM #pv WHERE debe = 1 AND tiene = 0;
  SELECT @r2 = COUNT(*) FROM #pv WHERE debe = 1;
  INSERT #res (est, cod, det) SELECT CASE WHEN @r = 0 AND @r2 > 0 THEN 'OK' ELSE 'FALLO' END, '5.4_PREVENTIVO_TRIMESTRAL_OCTUBRE',
    CONCAT('CEROS en marcha en octubre con >= 85 dias desde su base=', @r2, '; sin preventivo en octubre=', @r, ISNULL(' (' + @txt + ')', ''));
  SELECT @r = COUNT(*) FROM #pv WHERE tiene > 0 AND en_cambio = 0;
  SELECT @r2 = COUNT(*) FROM #pv WHERE tiene > 0 AND dur_h < 6;
  INSERT #res (est, cod, det) SELECT CASE WHEN @r > 0 OR @r2 > 0 THEN 'AVISO' ELSE 'OK' END, '5.4_PREVENTIVO_EN_PARADA_DE_CAMBIO',
    CONCAT('CEROS con preventivo de octubre fuera de una parada de cambio de linea=', @r, '; con duracion < 6 h=', @r2);
END
ELSE INSERT #res (est, cod, det) VALUES ('OK', '5.4_PREVENTIVO_TRIMESTRAL_OCTUBRE', N'no aplica: solo se evalua con MES=2026-10');
-- 5.5 noviembre/diciembre: preventivos vencidos (>= 90 dias) o por vencer (75-89) entre los CEROS en marcha (informativo)
IF @mes >= '2026-11-01'
BEGIN
  SELECT @r = COUNT(*), @txt = LEFT(STRING_AGG(CAST(CONCAT(x.cod, ' ', x.dias, 'd') AS NVARCHAR(MAX)), ', ') WITHIN GROUP (ORDER BY x.dias DESC), 700)
  FROM (SELECT e.codigo cod,
               DATEDIFF(DAY, (SELECT MAX(b) FROM (VALUES (CAST('2026-07-01' AS DATE)), ((SELECT MIN(d.dia) FROM #d d WHERE d.equipo_num = e.equipo_num)),
                                                          ((SELECT MAX(CAST(DATEADD(HOUR, -5, i.fecha_fin) AS DATE)) FROM dbo.IntervencionesMantenimiento i WHERE i.equipo_id = e.equipo_id AND i.fecha_fin < @fin))) v(b)), @finloc) dias
        FROM dbo.Equipos e WHERE e.tipo_equipo_num = 1 AND EXISTS (SELECT 1 FROM #lec l WHERE l.equipo_num = e.equipo_num AND l.seg > 0)) x WHERE x.dias >= 75;
  INSERT #res (est, cod, det) SELECT CASE WHEN @r > 0 THEN 'OK' ELSE 'AVISO' END, '5.5_PREVENTIVOS_VENCIDOS_O_POR_VENCER',
    CONCAT('CEROS en marcha con >= 75 dias desde su ultimo mantenimiento/inicio=', @r, ISNULL(': ' + @txt, ' (el plan espera pendientes visibles en nov-dic)'), ' [informativo]');
END
ELSE INSERT #res (est, cod, det) VALUES ('OK', '5.5_PREVENTIVOS_VENCIDOS_O_POR_VENCER', N'no aplica: solo se evalua con MES >= 2026-11');

-- ===================== 6. ENERGIA =====================
-- 6.1 kWh por equipo en ProduccionLoteEquipo del mes > 0 para cada CERO con consumo en lineas activas
INSERT #res (est, cod, det)
SELECT CASE WHEN a.malos = 0 THEN 'OK' WHEN @abierto = 1 THEN 'AVISO' ELSE 'FALLO' END, CONCAT('6.1_KWH_POR_EQUIPO_L', n.num),
       CONCAT('CEROS con consumo en lecturas del mes=', a.con, '; con kWh > 0 en ProduccionLoteEquipo del mes=', a.con - a.malos, '; sin fila o kWh <= 0=', a.malos, ISNULL(' (' + a.lista + ')', ''),
              CASE WHEN @abierto = 1 THEN ' (mes abierto: el sello llega con el corte)' ELSE '' END)
FROM #ln n CROSS APPLY (SELECT COUNT(*) con, ISNULL(SUM(CASE WHEN ISNULL(k.kwh, 0) > 0 THEN 0 ELSE 1 END), 0) malos,
                               LEFT(STRING_AGG(CASE WHEN ISNULL(k.kwh, 0) > 0 THEN NULL ELSE e.codigo END, ','), 200) lista
                        FROM (SELECT DISTINCT l.equipo_num FROM #lec l WHERE l.num = n.num AND l.tipo = 1 AND ISNULL(l.wh, 0) > 0) q JOIN dbo.Equipos e ON e.equipo_num = q.equipo_num
                        OUTER APPLY (SELECT SUM(p.kwh) kwh FROM dbo.ProduccionLoteEquipo p WHERE p.equipo_id = e.equipo_id AND p.mes = @mes) k) a;
INSERT #res (est, cod, det)
SELECT CASE WHEN a.malos = 0 THEN 'OK' WHEN @abierto = 1 THEN 'AVISO' ELSE 'FALLO' END, CONCAT('6.2_KWH_LOTE_MES_L', n.num),
       CONCAT('lotes de la linea con marcha en el mes=', a.k, '; con kWh del mes <= 0 o sin fila=', a.malos, ISNULL(' (' + a.lista + ')', ''))
FROM #ln n CROSS APPLY (SELECT COUNT(*) k, ISNULL(SUM(CASE WHEN ISNULL(m.kwh, 0) > 0 THEN 0 ELSE 1 END), 0) malos, LEFT(STRING_AGG(CASE WHEN ISNULL(m.kwh, 0) > 0 THEN NULL ELSE l.cod END, ','), 200) lista
                        FROM #lot l LEFT JOIN dbo.ProduccionLoteMes m ON m.lote_id = l.lote_id AND m.mes = @mes
                        WHERE l.num = n.num AND EXISTS (SELECT 1 FROM #lec x WHERE x.num = n.num AND x.tipo = 1 AND x.seg > 0 AND x.instante > l.ov_i AND x.instante <= l.ov_f)) a;
-- 6.3 MED-Lx: lecturas semanales continuas hasta el fin del rango (kWh > 0 si hubo marcha en la semana)
CREATE TABLE #md (num INT, d DATE, h DATE, kwh DECIMAL(12, 1), marcha INT);
INSERT #md
SELECT n.num, x.periodo_desde, x.periodo_hasta, x.kwh,
       (SELECT COUNT(*) FROM #lec l WHERE l.num = n.num AND l.tipo = 1 AND l.seg > 0 AND CAST(DATEADD(HOUR, -5, DATEADD(SECOND, -1, l.instante)) AS DATE) >= x.periodo_desde AND CAST(DATEADD(HOUR, -5, DATEADD(SECOND, -1, l.instante)) AS DATE) < x.periodo_hasta)
FROM #ln n JOIN dbo.MedidoresEnergia me ON me.codigo = CONCAT('MED-L', n.num) JOIN dbo.LecturasMedidorEnergia x ON x.medidor_id = me.medidor_id
WHERE x.periodo_hasta > CAST(DATEADD(HOUR, -5, @ini) AS DATE) AND x.periodo_desde < @finloc;
;WITH q AS (SELECT num, d, h, kwh, marcha, LAG(h) OVER (PARTITION BY num ORDER BY d) hp FROM #md)
INSERT #res (est, cod, det)
SELECT CASE WHEN COUNT(q.d) = 0 THEN 'FALLO'
            WHEN SUM(CASE WHEN q.hp IS NOT NULL AND q.hp <> q.d THEN 1 ELSE 0 END) > 0 OR MIN(q.d) > CAST(DATEADD(HOUR, -5, @ini) AS DATE) OR MAX(q.h) < DATEADD(DAY, -6, @finloc) THEN 'FALLO'
            WHEN SUM(CASE WHEN q.d IS NOT NULL AND (q.kwh IS NULL OR (q.kwh <= 0 AND q.marcha > 0)) THEN 1 ELSE 0 END) > 0 THEN 'FALLO'
            WHEN SUM(CASE WHEN q.d IS NOT NULL AND DATEDIFF(DAY, q.d, q.h) <> 7 THEN 1 ELSE 0 END) > 0 THEN 'AVISO' ELSE 'OK' END,
       CONCAT('6.3_MEDIDOR_SEMANAL_MED-L', n.num),
       CONCAT('semanas que tocan el mes=', COUNT(q.d), ISNULL(CONCAT(' (', CONVERT(VARCHAR(10), MIN(q.d), 120), ' -> ', CONVERT(VARCHAR(10), MAX(q.h), 120), ')'), ''), '; huecos entre semanas=', ISNULL(SUM(CASE WHEN q.hp IS NOT NULL AND q.hp <> q.d THEN 1 ELSE 0 END), 0),
              '; kWh nulos o <= 0 con marcha=', ISNULL(SUM(CASE WHEN q.d IS NOT NULL AND (q.kwh IS NULL OR (q.kwh <= 0 AND q.marcha > 0)) THEN 1 ELSE 0 END), 0), '; periodos distintos de 7 dias=', ISNULL(SUM(CASE WHEN q.d IS NOT NULL AND DATEDIFF(DAY, q.d, q.h) <> 7 THEN 1 ELSE 0 END), 0))
FROM #ln n LEFT JOIN q ON q.num = n.num GROUP BY n.num;

-- ===================== 7. INTEGRIDAD =====================
-- 7.1 CambiosEstado (SIN_DATOS / SONDA) del mes en lineas NO pedidas (por la toma): no debe haber cambios espurios
SELECT @r = COUNT(*), @txt = LEFT(STRING_AGG(CONCAT('L', c.linea, ' ', ce.tipo, ' ', CONVERT(VARCHAR(16), ce.detectado_en, 120)), '; '), 300)
FROM dbo.CambiosEstado ce JOIN dbo.Tomas t ON t.toma_id = ce.toma_id JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
WHERE ce.tipo IN ('SIN_DATOS', 'SONDA') AND ce.detectado_en >= @ini AND ce.detectado_en < @fin AND c.linea NOT IN (SELECT num FROM #ln);
INSERT #res (est, cod, det) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, '7.1_CAMBIOSESTADO_OTRAS_LINEAS', CONCAT('SIN_DATOS/SONDA detectados en el mes en lineas no pedidas=', @r, ISNULL(' (' + @txt + ')', ''));
-- 7.2 SIN_DATOS/SONDA nuevos de CEROS conectados (con lectura en los 25 min previos a la deteccion) = 0
SELECT @r = COUNT(*), @txt = LEFT(STRING_AGG(CONCAT(e.codigo, ' ', ce.tipo, ' ', CONVERT(VARCHAR(16), ce.detectado_en, 120)), '; '), 300)
FROM dbo.CambiosEstado ce JOIN dbo.Equipos e ON e.equipo_id = ce.equipo_id
WHERE ce.tipo IN ('SIN_DATOS', 'SONDA') AND e.tipo_equipo_num = 1 AND ce.detectado_en >= @ini AND ce.detectado_en < @fin
  AND EXISTS (SELECT 1 FROM dbo.LecturasInversor5min l WHERE l.equipo_num = e.equipo_num AND l.instante > DATEADD(MINUTE, -25, ce.detectado_en) AND l.instante <= ce.detectado_en);
SELECT @r2 = COUNT(*) FROM dbo.CambiosEstado ce WHERE ce.tipo IN ('SIN_DATOS', 'SONDA') AND ce.detectado_en >= @ini AND ce.detectado_en < @fin;
INSERT #res (est, cod, det) SELECT CASE WHEN @r = 0 THEN 'OK' ELSE 'FALLO' END, '7.2_SIN_DATOS_SONDA_ESPURIOS', CONCAT('SIN_DATOS/SONDA del mes (todas las lineas)=', @r2, '; de CEROS conectados (con lectura en los 25 min previos)=', @r, ISNULL(' (' + @txt + ')', ''));
-- 7.3 MinadoError abiertos del mes = 0
SELECT @r = COUNT(*), @txt = LEFT(STRING_AGG(CONCAT(e.Codigo, '=', e.k), '; '), 300)
FROM (SELECT me.Codigo, COUNT(*) k FROM dbo.MinadoError me JOIN dbo.MinadoFila f ON f.FilaId = me.FilaId JOIN dbo.MinadoCorrida c ON c.CorridaId = f.CorridaId
      WHERE me.Estado = 'ABIERTO' AND ((f.FechaDato >= @ini AND f.FechaDato < @fin) OR c.Mes LIKE '$(MES)%') GROUP BY me.Codigo) e;
SELECT @r2 = ISNULL(SUM(e.k), 0) FROM (SELECT COUNT(*) k FROM dbo.MinadoError me JOIN dbo.MinadoFila f ON f.FilaId = me.FilaId JOIN dbo.MinadoCorrida c ON c.CorridaId = f.CorridaId
      WHERE me.Estado = 'ABIERTO' AND ((f.FechaDato >= @ini AND f.FechaDato < @fin) OR c.Mes LIKE '$(MES)%')) e;
INSERT #res (est, cod, det) SELECT CASE WHEN @r2 = 0 THEN 'OK' ELSE 'FALLO' END, '7.3_MINADOERROR_ABIERTOS', CONCAT('errores ABIERTOS del mes=', @r2, ISNULL(' (' + @txt + ')', ''));

-- ===================== SALIDA =====================
SELECT CONCAT(est, N' ', NCHAR(183), N' ', cod, N' ', NCHAR(183), N' ', det) FROM #res ORDER BY ord;
SELECT CONCAT(N'TOTAL OK=', SUM(CASE WHEN est = 'OK' THEN 1 ELSE 0 END), N' FALLO=', SUM(CASE WHEN est = 'FALLO' THEN 1 ELSE 0 END), N' AVISO=', SUM(CASE WHEN est = 'AVISO' THEN 1 ELSE 0 END),
              N' (MES=$(MES) LINEAS=$(LINEAS); tiempo ', DATEDIFF(SECOND, @t0, SYSDATETIME()), N' s)') FROM #res;
