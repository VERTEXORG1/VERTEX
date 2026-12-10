-- plan_lotes.inc.sql : PLAN DE EJECUCION DE LOTES (escenario E2/E3), determinista (semilla @seed, SHA2-256 de H()). Se incluye en 20_lecturas y 40_produccion
-- para que las horas de marcha de las lecturas sean EXACTAMENTE las que luego se registran con sp_vx_produccion_lote_accion / _cerrar. Requiere DECLARE @seed INT.
-- Reglas (las mismas de 40_produccion): inicio = inicio vigente + 0..45 min, o el cierre (+5 min) del lote anterior si ese cierre fue SIGUE (~70 %, siguiente a <= 12 h);
-- parada (lotes >= 60 h, ~25 %): DETENER a 28 h + 0..6 h del inicio real, REANUDAR 4..8 h despues; fin = fin vigente - 8 h ... + 5 h (minimo: hora 1..20 del mes);
-- lote cuyo fin cae en la ultima hora del mes (de su propio mes) queda EN_PROCESO («arrastrado») y se cierra en la pasada del mes siguiente.
CREATE TABLE #pl (lote_id INT NOT NULL PRIMARY KEY, linea_id UNIQUEIDENTIFIER NOT NULL, codigo VARCHAR(20) NOT NULL, ipg DATETIME2(0) NOT NULL, hh INT NOT NULL,
                  ireal DATETIME2(3) NULL, tp DATETIME2(3) NULL, trp DATETIME2(3) NULL, fin DATETIME2(3) NULL, arrastrado BIT NOT NULL);
;WITH b AS (
    SELECT l.lote_id, l.linea_id, l.codigo, l.inicio_prog AS ipg, l.fin_prog AS fpg, ISNULL(l.inicio_vigente, l.inicio_prog) AS ivig, COALESCE(l.fin_vigente, l.fin_prog) AS fvig,
           ISNULL(l.duracion_estimada_h, DATEDIFF(HOUR, l.inicio_prog, l.fin_prog)) AS dur, H(l.codigo, 1) AS hh,
           DATEADD(HOUR, 5, CAST(DATEFROMPARTS(YEAR(DATEADD(HOUR, -5, l.inicio_prog)), MONTH(DATEADD(HOUR, -5, l.inicio_prog)), 1) AS DATETIME2(0))) AS own0
    FROM dbo.ProduccionLotes l WHERE l.cancelado_en IS NULL AND l.linea_id IS NOT NULL),
c AS (SELECT b.*, DATEADD(MONTH, 1, b.own0) AS own1, DATEADD(MINUTE, ((b.hh / 17) % 14 - 8) * 60 + (b.hh / 5) % 60, b.fvig) AS fin_raw FROM b),
d AS (SELECT c.*, CASE WHEN c.fin_raw < DATEADD(HOUR, 1 + c.hh % 20, c.own0) THEN DATEADD(HOUR, 1 + c.hh % 20, c.own0) ELSE c.fin_raw END AS fin_a FROM c),
e AS (SELECT d.*, CASE WHEN d.fin_a > DATEADD(HOUR, -1, d.own1) THEN 1 ELSE 0 END AS arr,
             CASE WHEN d.fin_a > DATEADD(HOUR, -1, d.own1) AND d.fin_a < DATEADD(HOUR, 1 + d.hh % 20, d.own1) THEN DATEADD(HOUR, 1 + d.hh % 20, d.own1) ELSE d.fin_a END AS fin_b,
             LEAD(d.ipg) OVER (PARTITION BY d.linea_id ORDER BY d.ipg) AS nxt, LEAD(d.own0) OVER (PARTITION BY d.linea_id ORDER BY d.ipg) AS nxt0 FROM d),
f AS (SELECT e.*, CASE WHEN e.nxt IS NOT NULL AND (e.arr = 1 OR e.nxt0 = e.own0) AND DATEDIFF(HOUR, e.fpg, e.nxt) <= 12 AND (e.hh / 3) % 10 < 7 THEN 1 ELSE 0 END AS sigue FROM e),
g AS (SELECT f.*, LAG(f.sigue) OVER (PARTITION BY f.linea_id ORDER BY f.ipg) AS ps, LAG(f.fin_b) OVER (PARTITION BY f.linea_id ORDER BY f.ipg) AS pf FROM f),
h AS (SELECT g.*, CASE WHEN g.ps = 1 THEN DATEADD(MINUTE, 5, g.pf) ELSE DATEADD(MINUTE, H(g.codigo, 2) % 46, g.ivig) END AS ireal FROM g)
INSERT #pl (lote_id, linea_id, codigo, ipg, hh, ireal, tp, trp, fin, arrastrado)
SELECT h.lote_id, h.linea_id, h.codigo, h.ipg, h.hh, h.ireal,
       CASE WHEN x.tp IS NOT NULL AND h.hh % 4 = 0 AND h.dur >= 60 AND DATEADD(HOUR, 12, x.tp) < h.own1 THEN x.tp END,
       CASE WHEN x.tp IS NOT NULL AND h.hh % 4 = 0 AND h.dur >= 60 AND DATEADD(HOUR, 12, x.tp) < h.own1
            THEN DATEADD(MINUTE, 240 + ((h.hh / 11) % 5) * 60 + (h.hh / 5) % 60, x.tp) END,
       h.fin_b, h.arr
FROM h CROSS APPLY (SELECT DATEADD(MINUTE, ((h.hh / 7) % 7) * 60 + (h.hh / 3) % 60, DATEADD(HOUR, 28, h.ireal)) AS tp) x;
IF EXISTS (SELECT 1 FROM #pl WHERE ireal IS NULL OR fin IS NULL OR fin <= ireal) THROW 50006, N'Plan de lotes: hay una hora NULL o un fin anterior al inicio.', 1;
