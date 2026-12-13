-- verificar_tramos_qa.sql : VERIFICADOR INDEPENDIENTE de los motores de tramo (MT-xxx) de L2 y L3 en VERTEX_PRUEBA.
-- SOLO LECTURA: solo SELECT y tablas #temporales. No llama a sp_vx_*. Escrito desde cero (sin usar 60_comprobacion.sql ni las funciones del minero).
-- Uso:  sqlcmd -S localhost -E -C -b -f 65001 -I -W -h -1 -d VERTEX_PRUEBA -i verificar_tramos_qa.sql
-- Salida: una linea «# <PUNTO> <MT> <detalle> OK|FALLA|N/A» por comprobacion y al final «# TOTAL ok=n falla=m» (N/A no cuenta).
-- Horas en UTC tal como estan en la base.
--
-- RANGOS (tomados de scripts/minado_tramos/plan.inc.sql, tabla #lin):  L2: 01/07/2026 19:00 -> 05/08/2026 19:00 | L3: 16/07/2026 13:00 -> 11/08/2026 13:45
-- CADENCIA: @cad = 20 min. En L2 rige desde la lectura de 14/07 05:00 (hasta ahi, 5 min: es lo ya minado); en L3 rige desde el inicio del rango (antes, 5 min de julio).
-- Cada lectura de un MT en (desde, hasta] es una «ventana».
SET NOCOUNT ON;
USE VERTEX_PRUEBA;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;

DROP TABLE IF EXISTS #alc, #mt, #h, #pt, #res, #cal;

CREATE TABLE #alc (linea INT NOT NULL PRIMARY KEY, d DATETIME2(0) NOT NULL, h DATETIME2(0) NOT NULL, cad_desde DATETIME2(0) NOT NULL);
INSERT #alc VALUES (2, '2026-07-01T19:00:00', '2026-08-05T19:00:00', '2026-07-14T05:00:00'),
                   (3, '2026-07-16T13:00:00', '2026-08-11T13:45:00', '2026-07-16T13:00:00');

CREATE TABLE #res (ord INT IDENTITY PRIMARY KEY, punto VARCHAR(16) NOT NULL, cod VARCHAR(30) NOT NULL, detalle NVARCHAR(500) NOT NULL, ok VARCHAR(5) NOT NULL);

-- MT del alcance (equipo, toma vigente, linea de su caja)
CREATE TABLE #mt (cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL PRIMARY KEY, equipo_id UNIQUEIDENTIFIER NOT NULL, toma_id UNIQUEIDENTIFIER NOT NULL, toma_num SMALLINT NOT NULL,
                  linea INT NOT NULL, d DATETIME2(0) NOT NULL, h DATETIME2(0) NOT NULL, cad DATETIME2(0) NOT NULL);
INSERT #mt
SELECT e.codigo, e.equipo_id, t.toma_id, t.toma_num, c.linea, a.d, a.h, a.cad_desde
FROM dbo.Equipos e
JOIN dbo.TomaInversorHistorial th ON th.equipo_id = e.equipo_id AND th.hasta IS NULL
JOIN dbo.Tomas t ON t.toma_id = th.toma_id
JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
JOIN #alc a ON a.linea = c.linea
WHERE e.codigo LIKE 'MT-%';

-- Historia completa de lecturas de esos MT (hasta el fin de su rango)
CREATE TABLE #h (toma_num SMALLINT NOT NULL, instante DATETIME2(0) NOT NULL, wh INT NULL, tmax INT NULL, cmax INT NULL, PRIMARY KEY (toma_num, instante));
INSERT #h
SELECT l.toma_num, l.instante, l.energia_wh, l.temp_motor_max_dc, l.corr_max_ca
FROM dbo.LecturasInversor5min l JOIN #mt m ON m.toma_num = l.toma_num
WHERE l.instante <= m.h;

INSERT #res (punto, cod, detalle, ok)
SELECT 'ALCANCE', 'TODOS', CONCAT('MT en alcance=', COUNT(*), ' (L2=', SUM(CASE WHEN linea = 2 THEN 1 ELSE 0 END), ' L3=', SUM(CASE WHEN linea = 3 THEN 1 ELSE 0 END), ') esperado 20+20'),
       CASE WHEN COUNT(*) = 40 AND SUM(CASE WHEN linea = 2 THEN 1 ELSE 0 END) = 20 THEN 'OK' ELSE 'FALLA' END
FROM #mt;

-- ========== 1. SESION: una sola sesion cubre el rango; ninguna SIN_SENAL ==========
-- Sesiones que tocan el rango: inicio <= hasta y (fin nulo o fin > desde). Cubre = inicio <= desde + 5 min (la sesion de un MT sin lecturas previas nace con su primera lectura, segundos despues de «desde»; «nuevas» = inicio posterior a desde + 5 min) y (abierta o fin >= ultima lectura del rango).
INSERT #res (punto, cod, detalle, ok)
SELECT 'SESION', m.cod,
       CONCAT('n=', x.n, ' nuevas_dentro=', x.nuevas, ' inicio=', CONVERT(VARCHAR(19), x.ini, 120), ' fin=', ISNULL(CONVERT(VARCHAR(19), x.fin_, 120), 'abierta'), ' ult_lectura_rango=', CONVERT(VARCHAR(19), lm.mx, 120)),
       CASE WHEN x.n = 1 AND x.nuevas = 0 AND x.ini <= DATEADD(MINUTE, 5, m.d) AND (x.fin_ IS NULL OR x.fin_ >= lm.mx) THEN 'OK' ELSE 'FALLA' END
FROM #mt m
CROSS APPLY (SELECT COUNT(*) n, SUM(q.nv) nuevas, MIN(q.inicio) ini, MAX(q.fin) fin_
             FROM (SELECT s.inicio, s.fin, CASE WHEN s.inicio > DATEADD(MINUTE, 5, m.d) THEN 1 ELSE 0 END nv FROM dbo.SesionesMarcha s
                   WHERE s.toma_num = m.toma_num AND s.inicio <= m.h AND (s.fin IS NULL OR s.fin > m.d)) q) x
CROSS APPLY (SELECT MAX(hh.instante) mx FROM #h hh WHERE hh.toma_num = m.toma_num AND hh.instante > m.d) lm;

INSERT #res (punto, cod, detalle, ok)
SELECT 'SESION_SINSENAL', m.cod,
       CONCAT('sesiones_SIN_SENAL_en_rango=', x.n, ' fin_motivo=', ISNULL(x.mot, '-')),
       CASE WHEN x.n = 0 THEN 'OK' ELSE 'FALLA' END
FROM #mt m
CROSS APPLY (SELECT COUNT(*) n, MAX(s.fin_motivo) mot FROM dbo.SesionesMarcha s
             WHERE s.toma_num = m.toma_num AND s.inicio <= m.h AND (s.fin IS NULL OR s.fin > m.d) AND s.fin_motivo = 'SIN_SENAL') x;

-- ========== 2. PAROS: 0 paros del equipo/toma del MT (o de sus sesiones) que toquen el rango ==========
INSERT #res (punto, cod, detalle, ok)
SELECT 'PAROS', m.cod, CONCAT('paros_que_tocan_rango=', x.n), CASE WHEN x.n = 0 THEN 'OK' ELSE 'FALLA' END
FROM #mt m
CROSS APPLY (SELECT COUNT(*) n FROM dbo.Paros p
             WHERE (p.equipo_id = m.equipo_id OR p.toma_id = m.toma_id OR p.sesion_id IN (SELECT s.sesion_id FROM dbo.SesionesMarcha s WHERE s.toma_num = m.toma_num))
               AND p.inicio <= m.h AND (p.fin IS NULL OR p.fin >= m.d)) x;

-- ========== 3. HUECO / CADENCIA / CALENDARIO ==========
-- Puntos = lecturas del rango + ancla en «desde» y en «hasta» (el hueco se mide entre puntos consecutivos).
-- Limite del hueco que TERMINA en el punto e: 20 min si e > cad_desde (rige la cadencia de 20 min); 5 min antes.
CREATE TABLE #pt (cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL, instante DATETIME2(0) NOT NULL, cad DATETIME2(0) NOT NULL, PRIMARY KEY (cod, instante));
INSERT #pt SELECT m.cod, hh.instante, m.cad FROM #mt m JOIN #h hh ON hh.toma_num = m.toma_num AND hh.instante > m.d AND hh.instante <= m.h;
INSERT #pt SELECT m.cod, m.d, m.cad FROM #mt m WHERE NOT EXISTS (SELECT 1 FROM #pt p WHERE p.cod = m.cod AND p.instante = m.d);
INSERT #pt SELECT m.cod, m.h, m.cad FROM #mt m WHERE NOT EXISTS (SELECT 1 FROM #pt p WHERE p.cod = m.cod AND p.instante = m.h);

;WITH g AS (SELECT cod, instante, cad, DATEDIFF(MINUTE, LAG(instante) OVER (PARTITION BY cod ORDER BY instante), instante) gap FROM #pt)
INSERT #res (punto, cod, detalle, ok)
SELECT 'HUECO', cod,
       CONCAT('max_hueco_5min=', ISNULL(MAX(CASE WHEN instante <= cad THEN gap END), 0), ' (lim 5)  max_hueco_20min=', ISNULL(MAX(CASE WHEN instante > cad THEN gap END), 0), ' (lim 20)'),
       CASE WHEN ISNULL(MAX(CASE WHEN instante <= cad THEN gap END), 0) <= 5 AND ISNULL(MAX(CASE WHEN instante > cad THEN gap END), 0) <= 20 THEN 'OK' ELSE 'FALLA' END
FROM g GROUP BY cod;

-- CADENCIA: lecturas reales = esperadas (5 min en (desde, cad_desde], 20 min en (cad_desde, hasta]) y todas sobre la rejilla
INSERT #res (punto, cod, detalle, ok)
SELECT 'CADENCIA', m.cod,
       CONCAT('lecturas=', x.n, ' esperadas=', ex.n, ' fuera_de_rejilla=', x.fuera),
       CASE WHEN x.n = ex.n AND x.fuera = 0 THEN 'OK' ELSE 'FALLA' END
FROM #mt m
CROSS APPLY (SELECT COUNT(*) n, SUM(q.f) fuera
             FROM (SELECT CASE WHEN (hh.instante <= m.cad AND DATEDIFF(MINUTE, m.d, hh.instante) % 5 <> 0) OR (hh.instante > m.cad AND DATEDIFF(MINUTE, m.cad, hh.instante) % 20 <> 0) THEN 1 ELSE 0 END f
                   FROM #h hh WHERE hh.toma_num = m.toma_num AND hh.instante > m.d AND hh.instante <= m.h) q) x
CROSS APPLY (SELECT DATEDIFF(MINUTE, m.d, m.cad) / 5 + DATEDIFF(MINUTE, m.cad, m.h) / 20 AS n) ex;

-- CALENDARIO: 0 lecturas en instantes en que la linea no esta ACTIVA (fila de calendario vigente con mayor «desde»; se evalua 1 s antes del instante: la ventana termina en el)
INSERT #res (punto, cod, detalle, ok)
SELECT 'CALENDARIO', m.cod, CONCAT('lecturas_con_linea_no_ACTIVA=', x.n), CASE WHEN x.n = 0 THEN 'OK' ELSE 'FALLA' END
FROM #mt m
CROSS APPLY (SELECT COUNT(*) n FROM #h hh
             OUTER APPLY (SELECT TOP (1) c.estado FROM dbo.CalendarioLineas c JOIN dbo.Lineas ln ON ln.linea_id = c.linea_id
                          WHERE ln.numero = m.linea AND c.desde <= DATEADD(SECOND, -1, hh.instante) AND (c.hasta IS NULL OR c.hasta > DATEADD(SECOND, -1, hh.instante))
                          ORDER BY c.desde DESC, c.cal_id DESC) cc
             WHERE hh.toma_num = m.toma_num AND hh.instante > m.d AND hh.instante <= m.h AND ISNULL(cc.estado, 'SIN_FILA') <> 'ACTIVA') x;

-- ========== 4. REGLA30 ==========
-- Como se calcula: ventana = lectura del MT; ventana MARCADA = lectura con temp_motor_max > umbral UMBRAL_MAX de TEMPERATURA_MOT (65 C = 650 dC) o corr_max > umbral UMBRAL_MAX de
-- CORRIENTE_MOTOR (2,5 A = 250 cA), umbrales leidos de ConfiguracionVariables. Las sobrecargas de potencia (SOBRECARGA) no marcan. % acumulado = marcadas / ventanas desde la primera
-- lectura del MT (el ciclo) hasta el fin de su rango. Tambien se informa el maximo del % corrido tras 288 ventanas (la regla del 30 % se dispara y se queda si el corrido llega a 30 %),
-- el valor que guarda la aplicacion (EstadoRegistros, ultimo registro) y si el ciclo ya tiene evento_desde (disparo).
DECLARE @umb_t INT = (SELECT CAST(CAST(c.valor AS FLOAT) * 10 AS INT) FROM dbo.ConfiguracionVariables c JOIN dbo.Variables v ON v.variable_id = c.variable_id WHERE c.clave = 'UMBRAL_MAX' AND v.codigo = 'TEMPERATURA_MOT'),
        @umb_c INT = (SELECT CAST(CAST(c.valor AS FLOAT) * 100 AS INT) FROM dbo.ConfiguracionVariables c JOIN dbo.Variables v ON v.variable_id = c.variable_id WHERE c.clave = 'UMBRAL_MAX' AND v.codigo = 'CORRIENTE_MOTOR');
INSERT #res (punto, cod, detalle, ok)
SELECT 'UMBRALES', 'TODOS', CONCAT('temp_umbral_dC=', @umb_t, ' corr_umbral_cA=', @umb_c), CASE WHEN @umb_t = 650 AND @umb_c = 250 THEN 'OK' ELSE 'FALLA' END;

;WITH r AS (
    SELECT m.cod, hh.instante, CASE WHEN hh.tmax > @umb_t OR hh.cmax > @umb_c THEN 1 ELSE 0 END mk,
           ROW_NUMBER() OVER (PARTITION BY m.cod ORDER BY hh.instante) rn
    FROM #mt m JOIN #h hh ON hh.toma_num = m.toma_num
), c AS (
    SELECT cod, instante, mk, rn, SUM(mk) OVER (PARTITION BY cod ORDER BY instante ROWS UNBOUNDED PRECEDING) acum FROM r
), s AS (
    SELECT cod, COUNT(*) n, SUM(mk) k, MAX(CASE WHEN rn >= 288 THEN acum * 100.0 / rn END) maxcorr FROM c GROUP BY cod
)
INSERT #res (punto, cod, detalle, ok)
SELECT 'REGLA30', s.cod,
       CONCAT('acumulado=', CAST(s.k * 100.0 / s.n AS DECIMAL(6, 2)), ' % (', s.k, ' marcadas de ', s.n, ')  max_corrido(>=288)=', CAST(ISNULL(s.maxcorr, 0) AS DECIMAL(6, 2)),
              ' % ; app: ', ISNULL(CONCAT(CAST(a.marc * 100.0 / NULLIF(a.enc, 0) AS DECIMAL(6, 2)), ' % (', a.marc, ' de ', a.enc, ')'), 'sin dato'),
              ' ; evento_desde=', ISNULL(CONVERT(VARCHAR(19), ec.evento_desde, 120), 'NULL')),
       CASE WHEN s.k * 100.0 / s.n < 30 AND ISNULL(s.maxcorr, 0) < 30 AND ISNULL(a.marc * 100.0 / NULLIF(a.enc, 0), 0) < 30 THEN 'OK' ELSE 'FALLA' END
FROM s JOIN #mt m ON m.cod = s.cod
OUTER APPLY (SELECT TOP (1) er.reg_enc enc, er.reg_enc_marca marc FROM dbo.EstadoRegistros er WHERE er.equipo_id = m.equipo_id ORDER BY er.event_time DESC) a
OUTER APPLY (SELECT TOP (1) x.evento_desde FROM dbo.EstadoCiclos x WHERE x.equipo_id = m.equipo_id ORDER BY x.ciclo DESC) ec;

-- REGLA30_LATCH: la aplicacion no debe tener disparado el evento (evento_desde NULL) en el ciclo del MT
INSERT #res (punto, cod, detalle, ok)
SELECT 'REGLA30_LATCH', m.cod,
       CONCAT('evento_desde=', ISNULL(CONVERT(VARCHAR(19), ec.evento_desde, 120), 'NULL'), ' primera_marca=', ISNULL(CONVERT(VARCHAR(19), ec.primera_marca, 120), 'NULL')),
       CASE WHEN ec.evento_desde IS NULL THEN 'OK' ELSE 'FALLA' END
FROM #mt m OUTER APPLY (SELECT TOP (1) x.evento_desde, x.primera_marca FROM dbo.EstadoCiclos x WHERE x.equipo_id = m.equipo_id ORDER BY x.ciclo DESC) ec;

-- ========== 5. ENERGIA: kWh medio por lectura de 20 min ~ 4 x el de 5 min (+-15 %) ==========
-- Medio = promedio de energia_wh (NULL cuenta 0) / 1000. «5 min» = lecturas en (desde, cad_desde] del rango; si no hay, las de 5 min anteriores a «desde» (julio). «20 min» = lecturas en (cad_desde, hasta].
INSERT #res (punto, cod, detalle, ok)
SELECT 'ENERGIA', m.cod,
       CASE WHEN a5.n IS NULL OR a5.n = 0 OR a5.m IS NULL OR a5.m = 0 THEN CONCAT('sin lecturas de 5 min de referencia (n20=', a20.n, ')')
            ELSE CONCAT('kWh/lect 5min=', CAST(a5.m AS DECIMAL(9, 4)), ' (n=', a5.n, ', ', CASE WHEN a5.enrango = 1 THEN 'en rango' ELSE 'julio previo' END, ')  20min=', CAST(a20.m AS DECIMAL(9, 4)), ' (n=', a20.n, ')  razon=', CAST(a20.m / a5.m AS DECIMAL(6, 3)), ' (esperada 4 +-15 %)') END,
       CASE WHEN a5.n IS NULL OR a5.n = 0 OR a5.m IS NULL OR a5.m = 0 THEN 'N/A'
            WHEN a20.m / a5.m BETWEEN 4 * 0.85 AND 4 * 1.15 THEN 'OK' ELSE 'FALLA' END
FROM #mt m
CROSS APPLY (SELECT COUNT(*) n, AVG(CAST(ISNULL(hh.wh, 0) AS FLOAT)) / 1000.0 m FROM #h hh WHERE hh.toma_num = m.toma_num AND hh.instante > m.cad AND hh.instante <= m.h) a20
CROSS APPLY (SELECT COUNT(*) n, AVG(CAST(ISNULL(q.wh, 0) AS FLOAT)) / 1000.0 m, MAX(q.er) enrango
             FROM (SELECT hh.wh, CASE WHEN hh.instante > m.d THEN 1 ELSE 0 END er FROM #h hh WHERE hh.toma_num = m.toma_num AND hh.instante <= m.cad
                     AND (hh.instante > m.d OR NOT EXISTS (SELECT 1 FROM #h z WHERE z.toma_num = m.toma_num AND z.instante > m.d AND z.instante <= m.cad))) q) a5;

-- ========== 6. MEDIDOR ==========
-- El medidor MED-Lx de linea totaliza TODAS las tomas de la linea (CEROS + MT: se comprobo contra los datos) por semana de dias COLOMBIA (instante - 5 h; la ventana termina en el instante,
-- se resta 1 s). MEDIDOR = comparacion literal pedida (+-1 % de la suma de kWh de las lecturas). MEDIDOR_FACTOR = la razon registrado/suma debe ser estable entre semanas
-- (+-6 % de la mediana del medidor), porque el medidor mide mas que los inversores (consumo no inversor) con un factor propio del medidor.
CREATE TABLE #cal (medidor VARCHAR(20) COLLATE DATABASE_DEFAULT NOT NULL, d DATE NOT NULL, h DATE NOT NULL, reg DECIMAL(12, 1) NOT NULL, suma DECIMAL(14, 3) NOT NULL, ratio FLOAT NULL, med FLOAT NULL);
INSERT #cal (medidor, d, h, reg, suma)
SELECT me.codigo, x.periodo_desde, x.periodo_hasta, x.kwh,
       ISNULL((SELECT SUM(CAST(l.energia_wh AS BIGINT)) FROM dbo.LecturasInversor5min l JOIN dbo.Tomas t ON t.toma_num = l.toma_num JOIN dbo.CajasInversores cj ON cj.caja_id = t.caja_id
               WHERE cj.linea = ln.numero AND CAST(DATEADD(SECOND, -1, DATEADD(HOUR, -5, l.instante)) AS DATE) >= x.periodo_desde AND CAST(DATEADD(SECOND, -1, DATEADD(HOUR, -5, l.instante)) AS DATE) < x.periodo_hasta), 0) / 1000.0
FROM dbo.LecturasMedidorEnergia x JOIN dbo.MedidoresEnergia me ON me.medidor_id = x.medidor_id JOIN dbo.Lineas ln ON ln.linea_id = me.linea_id
WHERE me.codigo IN ('MED-L2', 'MED-L3');
UPDATE #cal SET ratio = CASE WHEN suma > 0 THEN reg / suma END;
UPDATE c SET med = q.m FROM #cal c CROSS APPLY (SELECT DISTINCT PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY z.ratio) OVER () m FROM #cal z WHERE z.medidor = c.medidor) q;

INSERT #res (punto, cod, detalle, ok)
SELECT 'MEDIDOR', medidor, CONCAT('sem ', CONVERT(VARCHAR(10), d, 120), '..', CONVERT(VARCHAR(10), h, 120), ' registrado=', reg, ' suma_lecturas=', CAST(suma AS DECIMAL(12, 1)), ' dif=', CAST(CASE WHEN suma > 0 THEN (reg - suma) * 100.0 / suma END AS DECIMAL(8, 2)), ' %'),
       CASE WHEN suma > 0 AND ABS(reg - suma) <= 0.01 * suma THEN 'OK' ELSE 'FALLA' END
FROM #cal ORDER BY medidor, d;
INSERT #res (punto, cod, detalle, ok)
SELECT 'MEDIDOR_FACTOR', medidor, CONCAT('sem ', CONVERT(VARCHAR(10), d, 120), ' razon reg/suma=', CAST(ratio AS DECIMAL(8, 4)), ' mediana=', CAST(med AS DECIMAL(8, 4)), ' desv=', CAST((ratio / med - 1) * 100 AS DECIMAL(8, 2)), ' %'),
       CASE WHEN ratio IS NOT NULL AND med > 0 AND ABS(ratio / med - 1) <= 0.06 THEN 'OK' ELSE 'FALLA' END
FROM #cal ORDER BY medidor, d;

-- ========== 7. FUERA: lo que NO es del alcance, con la definicion del contador de 00_conteo.sql (aqui reescrita) ==========
DECLARE @lec BIGINT, @lec_chk VARCHAR(30), @prev BIGINT, @prev_chk VARCHAR(30), @ev BIGINT, @ses BIGINT, @ses_chk VARCHAR(30), @par BIGINT, @cam BIGINT, @cam_chk VARCHAR(30), @med BIGINT, @med_kwh VARCHAR(30);
SELECT @lec = COUNT(*), @lec_chk = CAST(CHECKSUM_AGG(CHECKSUM(li.toma_num, li.instante, li.seg_marcha, li.corr_prom_ca, li.temp_motor_prom_dc, li.energia_wh, li.equipo_num)) AS VARCHAR(20))
FROM dbo.LecturasInversor5min li WHERE li.toma_num NOT IN (SELECT toma_num FROM #mt);
SELECT @prev = COUNT(*), @prev_chk = CAST(CHECKSUM_AGG(CHECKSUM(li.toma_num, li.instante, li.seg_marcha, li.corr_prom_ca, li.energia_wh)) AS VARCHAR(20))
FROM dbo.LecturasInversor5min li JOIN #mt m ON m.toma_num = li.toma_num WHERE li.instante <= m.d;
SET @ev = (SELECT COUNT(*) FROM dbo.EventosInversor e WHERE e.toma_num NOT IN (SELECT toma_num FROM #mt));
SELECT @ses = COUNT(*), @ses_chk = CAST(CHECKSUM_AGG(CHECKSUM(s.sesion_id, s.fin, s.fin_motivo, s.seg_marcha, s.estado)) AS VARCHAR(20)) FROM dbo.SesionesMarcha s WHERE s.toma_num NOT IN (SELECT toma_num FROM #mt);
SET @par = (SELECT COUNT(*) FROM dbo.Paros p WHERE p.toma_id IS NULL OR p.toma_id NOT IN (SELECT toma_id FROM #mt));
SELECT @cam = COUNT(*), @cam_chk = CAST(CHECKSUM_AGG(CHECKSUM(ce.cambio_id, ce.estado)) AS VARCHAR(20)) FROM dbo.CambiosEstado ce WHERE ce.toma_id IS NULL OR ce.toma_id NOT IN (SELECT toma_id FROM #mt);
SELECT @med = COUNT(*), @med_kwh = CAST(ISNULL(SUM(x.kwh), 0) AS VARCHAR(30))
FROM dbo.LecturasMedidorEnergia x JOIN dbo.MedidoresEnergia me ON me.medidor_id = x.medidor_id JOIN dbo.Lineas ln ON ln.linea_id = me.linea_id WHERE ln.numero NOT IN (SELECT DISTINCT linea FROM #mt);

-- Referencia de scripts/minado_tramos/completa_salida.txt:
-- CONTEO FUERA lecturas=615534 chk=1963231637 previas_alcance=86400 previas_chk=8211 eventos=2067 sesiones=122 sesiones_chk=447734926 paros=32 cambios_estado=69 cambios_chk=-401198060 medidor=8 medidor_kwh=38330.2
CREATE TABLE #ref (k VARCHAR(20) NOT NULL, ref_ VARCHAR(30) NOT NULL, act VARCHAR(30) NULL);
INSERT #ref VALUES ('lecturas', '615534', CAST(@lec AS VARCHAR(30))), ('lecturas_chk', '1963231637', @lec_chk), ('previas_alcance', '86400', CAST(@prev AS VARCHAR(30))), ('previas_chk', '8211', @prev_chk),
                   ('eventos', '2067', CAST(@ev AS VARCHAR(30))), ('sesiones', '122', CAST(@ses AS VARCHAR(30))), ('sesiones_chk', '447734926', @ses_chk), ('paros', '32', CAST(@par AS VARCHAR(30))),
                   ('cambios_estado', '69', CAST(@cam AS VARCHAR(30))), ('cambios_chk', '-401198060', @cam_chk), ('medidor', '8', CAST(@med AS VARCHAR(30))), ('medidor_kwh', '38330.2', @med_kwh);
INSERT #res (punto, cod, detalle, ok)
SELECT 'FUERA', k, CONCAT('actual=', ISNULL(act, 'NULL'), ' referencia=', ref_), CASE WHEN act = ref_ THEN 'OK' ELSE 'FALLA' END FROM #ref;

-- ========== SALIDA ==========
SELECT CONCAT('# ', punto, ' ', cod, ' ', detalle, ' ', ok) FROM #res ORDER BY ord;
SELECT CONCAT('# TOTAL ok=', SUM(CASE WHEN ok = 'OK' THEN 1 ELSE 0 END), ' falla=', SUM(CASE WHEN ok = 'FALLA' THEN 1 ELSE 0 END), ' na=', SUM(CASE WHEN ok = 'N/A' THEN 1 ELSE 0 END)) FROM #res;
