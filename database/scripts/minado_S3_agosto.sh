#!/bin/bash
# minado_S3_agosto.sh  (F07 / S3 / agosto 2026: lecturas de 5 min de los CEROS + eventos del mes, estilo bloques 3 y 4)
# Corre EN EL SERVIDOR (bash + sqlcmd) sobre VERTEX_PRUEBA, despues de los bloques 3 y 4 (julio) y con la V032 aplicada. Solo sp_vx_*:
#   sp_vx_captura_lote_recibir (formato B, 'SIMULADA'), sp_vx_sesiones_revisar, sp_vx_interrupciones_revisar, sp_vx_cambios_estado_detectar,
#   sp_vx_paros_revisar, sp_vx_sesion_resolver no se usa; resolucion de la Bandeja con sp_vx_interrupcion_resolver y sp_vx_paro_clasificar.
#   Sin INSERT/UPDATE directos, sin compilar el mes (sp_vx_compilacion_mensual no se corre), sin reversa ni compresion. Julio no se toca.
# Mes de Colombia: el dia D va de D 05:00 UTC a D+1 05:00 UTC; agosto = (2026-08-01 05:00, 2026-09-01 05:00] UTC, contiguo con julio
#   (julio llega hasta 08-01 05:00 inclusive; mismo criterio de dias del bloque 3).
# Uso:  mkdir -p /root/s3ago ; copiar ; sed -i 's/\r$//' minado_S3_agosto.sh ; nohup bash minado_S3_agosto.sh > nohup_ago.log 2>&1 &
#       bash minado_S3_agosto.sh [dia_desde=2026-08-01] [dia_hasta=2026-09-01 (excluido)] ; IDEMP=1 repite el mes y compara conteos.
# El verificador lo escribe y corre otro agente, no el minero.
#
# MODELO (semilla 20260701, SHA2-256 como el bloque 3; solo los 84 CEROS en tomas; tramos y otros motores NO se minan en agosto):
#  - Sin calendario de agosto en la base: los CEROS trabajan de 06:00 a 22:00 hora de Colombia, lunes a sabado; cada linea para un dia
#    de cada 9 ((dia + linea) mod 9 = 0); paro corto de 10-20 min en ~25 % de los toma-dia. Mismos valores, contadores y salud del nodo del bloque 3.
#  - REGLA DE SONDA (V032): cada ventana de cada toma lleva el sonda_rom de la sonda asignada al CERO (AsignacionSondaCero vigente con la
#    funcion del motor de la toma). Sin sonda_rom la ventana queda huerfana (equipo NULL).
#  - Una sola hora de recepcion por reenvio: las ventanas de un mismo reenvio llevan todas el mismo recibido.
#  - CASOS CONTROLADOS DE LA REGLA DE SONDA (toma 1 de la caja = menor numero_en_caja; horas UTC, ventanas con instante en (ini, fin]):
#      (a) tramo sin sonda_rom que luego vuelve a traerla (el lote se parte en dos: el aviso nace ACTIVO y pasa a RESUELTO solo):
#          L1-C02  2026-08-10 14:00 a 16:30   L4-C09  2026-08-14 17:00 a 20:00   L6-C05  2026-08-21 13:30 a 15:30
#      (b) sin sonda hasta fin de mes (huerfana, aviso ACTIVO): L3-C07  desde 2026-08-24 15:00 hasta el final del mes
#  - HUECOS A PROPOSITO (ventanas no enviadas): caja, desde (exclusivo), minutos, tipo S sin evidencia / E corte de energia (POWERON 1, BROWNOUT 9)
#      / N falla del nodo (PANIC 4, WDT 7):
#      L2-C04 08-04T15:10 25 S   L1-C05 08-07T13:00 60 E1   L3-C03 08-11T18:30 90 E9   L4-C06 08-13T14:20 45 N4
#      L5-C07 08-17T16:00 30 S   L6-C02 08-20T12:40 75 E1   L2-C08 08-25T20:10 120 N7  y corte de PLANTA (las 60 cajas) 08-19T15:00 40 min POWERON.
#    Red local con reenvio 12 min tarde (un solo recibido): L3-C09 08-06T17:00 40 min, L5-C03 08-22T19:30 30 min.
#  - SENALES: 4 posibles sedimentaciones (08-06, 08-12, 08-18, 08-26: pico 4,0 x y 35 min parado), bajones de bus DC al 72 %: tomas 08-05, 08-13, 08-20,
#    caja entera 08-27 y linea entera 08-28 (2 ventanas).
#  - Eventos del mes (derivar y resolver como el bloque 4, solo lo que empieza desde 08-01 05:00 UTC): interrupciones, bajones, cambios de estado,
#    paros dia a dia (@instante = fin del dia) y resolucion de la Bandeja (~70 %, ultima ENERGIA_CAJA y ultimo bajon sin resolver). Las huerfanas
#    de agosto (toma sin sonda) NO se resuelven: quedan pendientes.
# Idempotente: se comprueba cada nodo-dia; el procedimiento ignora ventanas repetidas; las resoluciones solo actuan sobre lo pendiente.
set -u
D=/root/s3ago; DB=VERTEX_PRUEBA; mkdir -p $D
DIA0=${1:-2026-08-01}; DIA1=${2:-2026-09-01}; FORZAR=${3:-0}
LOG=$D/minado_ago_$(date -u +%Y%m%d_%H%M%S).log; ln -sf $LOG $D/ultimo_ago.log
exec > >(tee -a $LOG) 2>&1
P=$(cat /root/.vertex-sql-sa)
Q(){ /opt/mssql-tools18/bin/sqlcmd -C -S 127.0.0.1 -U sa -P "$P" -b -f 65001 -I -W "$@" < /dev/null; }
echo "== $(date -u +%FT%TZ) inicio minado S3 agosto sobre $DB  dias $DIA0 .. $DIA1 (excluido)"

R=$(Q -d $DB -h -1 -Q "SET NOCOUNT ON; SELECT CAST((SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE instante > '2026-07-31T05:00:00' AND instante <= '2026-08-01T05:00:00') AS VARCHAR(9)) + '|' + CAST((SELECT COUNT(*) FROM dbo.Usuarios WHERE username = 'admin') AS VARCHAR(2)) + '|' + CAST(ISNULL(OBJECT_ID('dbo.AvisosLecturasSinIdentificar'), 0) AS VARCHAR(20))" | tr -d '[:space:]')
LEC=${R%%|*}; REST=${R#*|}; ADM=${REST%%|*}; AVI=${R##*|}
{ [ "$LEC" -gt 0 ] && [ "$ADM" = "1" ] && [ "$AVI" != "0" ]; } || { echo "ABORTA: falta julio (lecturas del 31/07=$LEC), el admin ($ADM) o la V032 (aviso=$AVI)."; exit 2; }

# Expansor de sorteos H(a, b, c) (igual al del bloque 3)
cat > $D/h.pl <<'PL'
while (<>) { s/(?<![A-Za-z0-9_.])H\(([^()]*)\)/hx($1)/ge; print; }
sub hx { my $a = shift; $a =~ s/\s*,\s*/,'|',/g; return "(CAST(HASHBYTES('SHA2_256',CONCAT(\@seed,'|',$a)) AS INT)&0x7FFFFFFF)"; }
PL

cat > $D/cuenta.sql <<'SQL'
SET NOCOUNT ON;
SELECT 'ventanas inversor ago=' + CAST((SELECT COUNT_BIG(*) FROM dbo.LecturasInversor5min WHERE instante > '2026-08-01T05:00:00') AS VARCHAR(12))
     + ' equipo_NULL=' + CAST((SELECT COUNT_BIG(*) FROM dbo.LecturasInversor5min WHERE instante > '2026-08-01T05:00:00' AND equipo_num IS NULL) AS VARCHAR(12))
     + ' nodo=' + CAST((SELECT COUNT_BIG(*) FROM dbo.LecturasNodo5min WHERE instante > '2026-08-01T05:00:00') AS VARCHAR(12));
SELECT 'sesiones ago por estado: ' + ISNULL(STRING_AGG(estado + '=' + CAST(n AS VARCHAR(6)), ' '), '-') FROM (SELECT estado, COUNT(*) n FROM dbo.SesionesMarcha WHERE inicio > '2026-08-01T05:00:00' GROUP BY estado) q;
SELECT 'avisos: ' + ISNULL(STRING_AGG(estado + '=' + CAST(n AS VARCHAR(6)), ' '), '-') FROM (SELECT estado, COUNT(*) n FROM dbo.AvisosLecturasSinIdentificar GROUP BY estado) q;
SELECT 'interrupciones ago=' + CAST((SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed WHERE inicio >= '2026-08-01T05:00:00') AS VARCHAR(9))
     + ' (resueltas ' + CAST((SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed WHERE inicio >= '2026-08-01T05:00:00' AND resuelto_en IS NOT NULL) AS VARCHAR(9)) + ')'
     + ' bajones=' + CAST((SELECT COUNT(*) FROM dbo.EventosTension WHERE inicio >= '2026-08-01T05:00:00') AS VARCHAR(9))
     + ' (resueltos ' + CAST((SELECT COUNT(*) FROM dbo.EventosTension WHERE inicio >= '2026-08-01T05:00:00' AND resuelto_en IS NOT NULL) AS VARCHAR(9)) + ')'
     + ' paros=' + CAST((SELECT COUNT(*) FROM dbo.Paros WHERE inicio >= '2026-08-01T05:00:00') AS VARCHAR(9))
     + ' (confirmados ' + CAST((SELECT COUNT(*) FROM dbo.Paros WHERE inicio >= '2026-08-01T05:00:00' AND estado = 'CONFIRMADO') AS VARCHAR(9))
     + ', descartados ' + CAST((SELECT COUNT(*) FROM dbo.Paros WHERE inicio >= '2026-08-01T05:00:00' AND estado = 'DESCARTADO') AS VARCHAR(9)) + ')'
     + ' cambios_estado=' + CAST((SELECT COUNT(*) FROM dbo.CambiosEstado) AS VARCHAR(9));
SELECT 'interrupciones ago por clase: ' + ISNULL(STRING_AGG(clase + '=' + CAST(n AS VARCHAR(5)), ' '), '-') FROM (SELECT clase, COUNT(*) n FROM dbo.InterrupcionesEnergiaRed WHERE inicio >= '2026-08-01T05:00:00' GROUP BY clase) q;
SELECT 'bajones ago por alcance: ' + ISNULL(STRING_AGG(alcance + '=' + CAST(n AS VARCHAR(5)), ' '), '-') FROM (SELECT alcance, COUNT(*) n FROM dbo.EventosTension WHERE inicio >= '2026-08-01T05:00:00' GROUP BY alcance) q;
SELECT 'huerfanas ago pendientes=' + CAST((SELECT COUNT(*) FROM dbo.SesionesMarcha WHERE estado = 'HUERFANA' AND resuelto_en IS NULL AND inicio > '2026-08-01T05:00:00') AS VARCHAR(9));
SQL

cat > $D/dia.src.sql <<'SQL'
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @seed INT = 20260701;
DECLARE @dia DATE = '$(DIA)', @forzar BIT = $(FORZAR);
DECLARE @t0 DATETIME2(0) = DATEADD(HOUR, 5, CAST(@dia AS DATETIME2(0))), @t1 DATETIME2(0) = DATEADD(DAY, 1, DATEADD(HOUR, 5, CAST(@dia AS DATETIME2(0))));
DECLARE @dn INT = DATEDIFF(DAY, '2000-01-01', @dia), @ini DATETIME2(0) = SYSDATETIME();

-- Huecos a proposito (tipo S sin evidencia, E corte de energia de la caja, N falla del nodo, P corte de planta)
CREATE TABLE #ag_hu (caja VARCHAR(8) COLLATE DATABASE_DEFAULT NOT NULL, ini DATETIME2(0) NOT NULL, fin DATETIME2(0) NOT NULL, tipo CHAR(1) NOT NULL, causa TINYINT NULL);
INSERT #ag_hu (caja, ini, fin, tipo, causa) SELECT caja, ini, DATEADD(MINUTE, dur, ini), tipo, causa FROM (VALUES
 ('L2-C04', CAST('2026-08-04T15:10:00' AS DATETIME2(0)), 25, 'S', CAST(NULL AS TINYINT)), ('L1-C05', '2026-08-07T13:00:00', 60, 'E', 1), ('L3-C03', '2026-08-11T18:30:00', 90, 'E', 9),
 ('L4-C06', '2026-08-13T14:20:00', 45, 'N', 4), ('L5-C07', '2026-08-17T16:00:00', 30, 'S', NULL), ('L6-C02', '2026-08-20T12:40:00', 75, 'E', 1),
 ('L2-C08', '2026-08-25T20:10:00', 120, 'N', 7)) v(caja, ini, dur, tipo, causa);
-- Red local: lecturas guardadas y reenviadas 12 min despues de volver la red, TODAS con la misma hora de recepcion
CREATE TABLE #ag_rl (caja VARCHAR(8) COLLATE DATABASE_DEFAULT NOT NULL, ini DATETIME2(0) NOT NULL, fin DATETIME2(0) NOT NULL);
INSERT #ag_rl (caja, ini, fin) SELECT caja, ini, DATEADD(MINUTE, dur, ini) FROM (VALUES
 ('L3-C09', CAST('2026-08-06T17:00:00' AS DATETIME2(0)), 40), ('L5-C03', '2026-08-22T19:30:00', 30)) v(caja, ini, dur);

CREATE TABLE #ag_cj (caja VARCHAR(8) COLLATE DATABASE_DEFAULT PRIMARY KEY, lnum TINYINT, nodo_num SMALLINT, disp VARCHAR(50) COLLATE DATABASE_DEFAULT, mac VARCHAR(12) COLLATE DATABASE_DEFAULT, bssid VARCHAR(12) COLLATE DATABASE_DEFAULT, ntomas INT);
INSERT #ag_cj (caja, lnum, nodo_num, disp, mac, bssid, ntomas)
SELECT c.codigo, c.linea, n.nodo_num, d.codigo, n.mac,
       (SELECT TOP (1) p.bssid FROM dbo.Lineas l JOIN dbo.PuntosAcceso p ON p.planta_id = l.planta_id AND p.lado_valor_id = l.lado_valor_id AND p.activo = 1 WHERE l.linea_id = c.linea_id ORDER BY p.nombre),
       (SELECT COUNT(*) FROM dbo.Tomas t JOIN dbo.TomaInversorHistorial h ON h.toma_id = t.toma_id AND h.hasta IS NULL JOIN dbo.EquiposCero e ON e.equipo_id = h.equipo_id AND e.activo = 1 WHERE t.caja_id = c.caja_id)
FROM dbo.CajasInversores c
JOIN dbo.AsignacionNodoCaja a ON a.caja_id = c.caja_id AND a.hasta IS NULL
JOIN dbo.Nodos n ON n.nodo_id = a.nodo_id
JOIN dbo.Dispositivos d ON d.dispositivo_id = n.dispositivo_id;
IF EXISTS (SELECT 1 FROM #ag_cj WHERE bssid IS NULL) THROW 50005, N'Hay cajas sin punto de acceso con BSSID.', 1;
INSERT #ag_hu (caja, ini, fin, tipo, causa) SELECT caja, '2026-08-19T15:00:00', '2026-08-19T15:40:00', 'P', 1 FROM #ag_cj;

-- Tomas con CERO: sonda de la funcion del motor de la toma (regla de sonda V032)
CREATE TABLE #ag_tm (toma_num SMALLINT PRIMARY KEY, toma_id UNIQUEIDENTIFIER NOT NULL, caja VARCHAR(8) COLLATE DATABASE_DEFAULT NOT NULL, lnum TINYINT NOT NULL,
                  nump SMALLINT NULL, prog INT NULL, rom VARCHAR(16) COLLATE DATABASE_DEFAULT NULL);
INSERT #ag_tm (toma_num, toma_id, caja, lnum, nump, prog, rom)
SELECT t.toma_num, t.toma_id, c.codigo, c.linea, h.numero_en_caja, i.corriente_motor_programada_ca,
       (SELECT TOP (1) s.rom FROM dbo.EquipoMotorHistorial m
        JOIN dbo.AsignacionSondaCero a ON a.equipo_id = m.equipo_id AND a.hasta IS NULL AND a.funcion_motor_id = m.funcion_motor_id
        JOIN dbo.Sondas s ON s.sonda_id = a.sonda_id
        WHERE m.equipo_id = h.equipo_id AND m.motor_id = h.motor_id AND m.fecha_fin IS NULL)
FROM dbo.Tomas t JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
JOIN dbo.TomaInversorHistorial h ON h.toma_id = t.toma_id AND h.hasta IS NULL
JOIN dbo.EquiposCero e ON e.equipo_id = h.equipo_id AND e.activo = 1
JOIN dbo.Inversores i ON i.inversor_id = h.inversor_id
WHERE EXISTS (SELECT 1 FROM #ag_cj j WHERE j.caja = c.codigo);
IF (SELECT COUNT(*) FROM #ag_tm) <> 84 THROW 50001, N'Se esperaban 84 tomas con CERO.', 1;
IF EXISTS (SELECT 1 FROM #ag_tm WHERE prog IS NULL OR rom IS NULL) THROW 50002, N'Hay tomas CERO sin corriente programada o sin sonda asignada a la funcion de su motor.', 1;
CREATE TABLE #ag_k (k INT PRIMARY KEY);
INSERT #ag_k SELECT TOP (288) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) FROM sys.all_objects a CROSS JOIN sys.all_objects b;
CREATE TABLE #ag_res (recibidas INT, nuevas INT, duplicadas INT, mediciones INT, ventanas_nodo INT, eventos INT, omitidas INT);
CREATE TABLE #ag_ses (nuevas INT, actualizadas INT, cerradas INT, abiertas INT, huerfanas_nuevas INT, asignadas_por_historial INT);

-- Casos controlados de la regla de sonda: ventanas con instante en (ini, fin] sin sonda_rom
CREATE TABLE #ag_sin (toma_num SMALLINT NOT NULL, ini DATETIME2(0) NOT NULL, fin DATETIME2(0) NOT NULL);
INSERT #ag_sin (toma_num, ini, fin)
SELECT x.toma_num, v.ini, v.fin FROM (VALUES
 ('L1-C02', CAST('2026-08-10T14:00:00' AS DATETIME2(0)), CAST('2026-08-10T16:30:00' AS DATETIME2(0))),
 ('L4-C09', '2026-08-14T17:00:00', '2026-08-14T20:00:00'),
 ('L6-C05', '2026-08-21T13:30:00', '2026-08-21T15:30:00'),
 ('L3-C07', '2026-08-24T15:00:00', '2026-09-01T06:00:00')) v(caja, ini, fin)
CROSS APPLY (SELECT TOP (1) m.toma_num FROM #ag_tm m WHERE m.caja = v.caja ORDER BY m.nump, m.toma_num) x;
IF (SELECT COUNT(*) FROM #ag_sin) <> 4 THROW 50003, N'No se encontraron las 4 cajas de los casos controlados de sonda.', 1;

-- Posible sedimentacion (D): j = k - kd; j=0 parado, j=1 arranque con pico 4,0 x, j=2-3 marcha, j=4-10 parado (35 min)
CREATE TABLE #ag_esc (toma_num SMALLINT NOT NULL PRIMARY KEY, kd INT NOT NULL);
INSERT #ag_esc (toma_num, kd)
SELECT TOP (1) m.toma_num, 140 + H(m.toma_num, @dn, 92) % 30 FROM #ag_tm m
WHERE @dia IN ('2026-08-06', '2026-08-12', '2026-08-18', '2026-08-26') AND (@dn + m.lnum) % 9 <> 0
  AND NOT EXISTS (SELECT 1 FROM #ag_hu h WHERE h.caja = m.caja AND h.ini < @t1 AND h.fin > @t0)
  AND NOT EXISTS (SELECT 1 FROM #ag_rl h WHERE h.caja = m.caja AND h.ini < @t1 AND h.fin > @t0)
  AND NOT EXISTS (SELECT 1 FROM #ag_sin s WHERE s.toma_num = m.toma_num)
ORDER BY H(m.toma_num, @dn, 87);
-- Bajones de bus DC (minimo al 72 %): toma (3 dias), caja entera (27/08), linea entera (28/08, 2 ventanas)
CREATE TABLE #ag_bj (t DATETIME2(0) NOT NULL, toma_num SMALLINT NOT NULL, alcance VARCHAR(5) NOT NULL, PRIMARY KEY (t, toma_num));
;WITH c AS (SELECT TOP (1) m.toma_num, m.caja, m.lnum, 160 + H(m.toma_num, @dn, 89) % 30 AS kd,
                   CASE WHEN @dia = '2026-08-27' THEN 'CAJA' WHEN @dia = '2026-08-28' THEN 'LINEA' ELSE 'TOMA' END AS al
            FROM #ag_tm m
            WHERE @dia IN ('2026-08-05', '2026-08-13', '2026-08-20', '2026-08-27', '2026-08-28') AND (@dn + m.lnum) % 9 <> 0
              AND NOT EXISTS (SELECT 1 FROM #ag_hu h WHERE h.caja = m.caja AND h.ini < @t1 AND h.fin > @t0)
              AND NOT EXISTS (SELECT 1 FROM #ag_rl h WHERE h.caja = m.caja AND h.ini < @t1 AND h.fin > @t0)
              AND NOT EXISTS (SELECT 1 FROM #ag_sin s WHERE s.toma_num = m.toma_num)
              AND NOT EXISTS (SELECT 1 FROM #ag_esc e WHERE e.toma_num = m.toma_num)
            ORDER BY H(m.toma_num, @dn, 89))
INSERT #ag_bj (t, toma_num, alcance)
SELECT DATEADD(MINUTE, 5 * (c.kd + w.w), @t0), m.toma_num, c.al
FROM c CROSS JOIN (VALUES (2), (3)) w(w)
JOIN #ag_tm m ON (c.al = 'TOMA' AND m.toma_num = c.toma_num AND w.w = 2) OR (c.al = 'CAJA' AND m.caja = c.caja AND w.w = 2) OR (c.al = 'LINEA' AND m.lnum = c.lnum);

-- Estado de cada toma y ventana k = 1..288 (instante t0 + 5 k min). Marcha: 06:00-22:00 hora Colombia (k 73..264), lunes a sabado
DROP TABLE IF EXISTS #ag_R;
SELECT m.toma_num, m.caja, k.k, x.t, x.kk, m.prog, m.rom, m.lnum,
       CASE WHEN EXISTS (SELECT 1 FROM #ag_hu h WHERE h.caja = m.caja AND x.t > h.ini AND x.t <= h.fin) THEN 0 ELSE 1 END AS enviada,
       CASE WHEN EXISTS (SELECT 1 FROM #ag_hu h WHERE h.caja = m.caja AND h.tipo IN ('E', 'P') AND x.t > h.ini AND x.t <= h.fin) THEN 1 ELSE 0 END AS corte,
       CASE WHEN EXISTS (SELECT 1 FROM #ag_sin s WHERE s.toma_num = m.toma_num AND x.t > s.ini AND x.t <= s.fin) THEN 0 ELSE 1 END AS con_sonda,
       CASE WHEN e.toma_num IS NOT NULL THEN k.k - e.kd END AS dj,
       CAST(CASE WHEN @dn % 7 <> 1 AND (@dn + m.lnum) % 9 <> 0 AND k.k BETWEEN 73 AND 264 THEN 1 ELSE 0 END AS INT) AS base,
       CAST(0 AS INT) AS run, CAST(0 AS INT) AS arr, CAST(0 AS INT) AS ref
INTO #ag_R
FROM #ag_tm m CROSS JOIN #ag_k k
CROSS APPLY (SELECT DATEADD(MINUTE, 5 * k.k, @t0) AS t, DATEDIFF(MINUTE, '2000-01-01', DATEADD(MINUTE, 5 * k.k, @t0)) / 5 AS kk) x
LEFT JOIN #ag_esc e ON e.toma_num = m.toma_num;
CREATE UNIQUE CLUSTERED INDEX ix_R ON #ag_R (toma_num, k);
UPDATE r SET run = CASE WHEN r.base = 1 AND r.corte = 0
                         AND NOT (r.dj IS NOT NULL AND r.dj BETWEEN 0 AND 10 AND r.dj NOT IN (1, 2, 3))
                         AND NOT (h.hp % 4 = 0 AND r.k >= h.sm AND r.k < h.sm + h.lm AND r.dj IS NULL) THEN 1 ELSE 0 END
FROM #ag_R r CROSS APPLY (SELECT hp = H(r.toma_num, @dn, 5), sm = 80 + H(r.toma_num, @dn, 6) % 170, lm = 2 + H(r.toma_num, @dn, 7) % 3) h;
;WITH z AS (SELECT toma_num, k, run, LAG(run, 1, 0) OVER (PARTITION BY toma_num ORDER BY k) AS pr FROM #ag_R)
UPDATE r SET arr = CASE WHEN z.run = 1 AND z.pr = 0 THEN 1 ELSE 0 END FROM #ag_R r JOIN z ON z.toma_num = r.toma_num AND z.k = r.k;

-- Referencia de frecuencia: continua desde la ultima guardada; hasta 1 cambio por toma-dia en una ventana de marcha
DROP TABLE IF EXISTS #ag_ch; DROP TABLE IF EXISTS #ag_r0;
SELECT toma_num, k, CAST(NULL AS INT) AS v INTO #ag_ch FROM (
    SELECT toma_num, k, ROW_NUMBER() OVER (PARTITION BY toma_num ORDER BY k) AS rn, COUNT(*) OVER (PARTITION BY toma_num) AS tot FROM #ag_R WHERE run = 1) rr
WHERE H(rr.toma_num, @dn, 10) % 8 >= 3 AND rr.rn = 1 + H(rr.toma_num, @dn, 21) % rr.tot;
SELECT m.toma_num,
       ISNULL((SELECT TOP (1) l.frec_ref_chz FROM dbo.LecturasInversor5min l WHERE l.toma_num = m.toma_num AND l.instante <= @t0 AND l.frec_ref_chz IS NOT NULL ORDER BY l.instante DESC),
              4400 + 10 * (H(m.toma_num, 0, 8) % 101)) AS ref0
INTO #ag_r0 FROM #ag_tm m;
UPDATE c SET v = r0.ref0 + CASE WHEN r0.ref0 + s.s > 5800 THEN -1 WHEN r0.ref0 - s.s < 4000 THEN 1 WHEN H(c.toma_num, @dn, 41) % 2 = 0 THEN 1 ELSE -1 END * s.s
FROM #ag_ch c JOIN #ag_r0 r0 ON r0.toma_num = c.toma_num CROSS APPLY (SELECT s = 80 + H(c.toma_num, @dn, 31) % 421) s;
UPDATE r SET ref = ISNULL((SELECT TOP (1) c.v FROM #ag_ch c WHERE c.toma_num = r.toma_num AND c.k <= r.k ORDER BY c.k DESC), r0.ref0)
FROM #ag_R r JOIN #ag_r0 r0 ON r0.toma_num = r.toma_num;

-- Valores de la tabla ancha
DROP TABLE IF EXISTS #ag_V;
SELECT r.toma_num, r.caja, r.k, r.t, r.enviada, r.prog,
    CASE WHEN r.con_sonda = 1 THEN r.rom END AS sonda_rom,
    CAST(r.run * (CASE WHEN r.arr = 1 THEN 300 - 5 - H(r.toma_num, r.kk, 41) % 55 ELSE 300 END) AS INT) AS seg_marcha,
    CAST(r.arr AS INT) AS arranques,
    CAST(r.run AS INT) AS estado_bits,
    CAST(0 AS INT) AS falla_bits,
    CAST(CASE WHEN EXISTS (SELECT 1 FROM #ag_ch c WHERE c.toma_num = r.toma_num AND c.k = r.k) THEN 1 ELSE 0 END AS INT) AS frec_cambios,
    r.ref AS frec_ref_chz,
    CAST(CASE WHEN r.run = 1 THEN r.ref + ROUND(n.n1 * 3, 0) ELSE 0 END AS INT) AS frec_prom_chz,
    CAST(CASE WHEN r.run = 1 THEN r.ref - 6 ELSE 0 END AS INT) AS frec_min_chz,
    CAST(CASE WHEN r.run = 1 THEN r.ref + 6 ELSE 0 END AS INT) AS frec_max_chz,
    CAST(CASE WHEN r.run = 1 THEN ROUND(r.prog * (0.60 + (r.ref - 4200) / 8000.0 + n.n2 * 0.02), 0) ELSE 0 END AS INT) AS corr_prom_ca,
    CAST(CASE WHEN r.run = 1 THEN 550 + ROUND(n.n1 * 30, 0) ELSE 0 END AS INT) AS par_prom_dpct,
    CAST(0 AS INT) AS sobrecarga_max_dpct,
    CAST(602 + (n.n3 + 1) * 18 AS INT) AS bus_dc_prom_v,
    CAST(CASE WHEN r.run = 1 THEN 40 + ROUND(n.n2 * 3, 0) ELSE 30 END AS INT) AS t_disipador_max_c,
    CAST(CASE WHEN r.run = 1 THEN 380 + (r.ref - 4000) / 20 + ROUND(n.n1 * 10, 0) ELSE 300 + ROUND(n.n2 * 10, 0) END AS INT) AS temp_motor_prom_dc,
    CAST(NULL AS INT) AS anomalia_idx_m,
    CAST(0 AS INT) AS falla_codigo, CAST(0 AS INT) AS alarma_codigo,
    CAST(CASE WHEN r.arr = 1 AND r.dj = 1 THEN 4.00 WHEN r.arr = 1 THEN 1.10 + 0.30 * (H(r.toma_num, r.kk, 42) % 1000) / 1000.0 END AS FLOAT) AS f_pico,
    CAST(CASE WHEN r.run = 1 THEN 25 ELSE 5 END AS INT) AS dtmax,
    (SELECT TOP (1) mo.factor_potencia FROM dbo.TomaInversorHistorial h JOIN dbo.Motores mo ON mo.motor_id = h.motor_id
     WHERE h.toma_id = tm.toma_id AND h.equipo_id IS NOT NULL AND h.desde <= r.t AND (h.hasta IS NULL OR h.hasta > r.t) ORDER BY h.desde DESC) AS fp
INTO #ag_V
FROM #ag_R r JOIN #ag_tm tm ON tm.toma_num = r.toma_num
CROSS APPLY (SELECT n1 = (H(r.toma_num, r.kk, 31) % 2001 - 1000) / 1000.0, n2 = (H(r.toma_num, r.kk, 32) % 2001 - 1000) / 1000.0, n3 = (H(r.toma_num, r.kk, 33) % 2001 - 1000) / 1000.0) n;
IF EXISTS (SELECT 1 FROM #ag_V WHERE fp IS NULL) THROW 50009, N'Hay ventanas sin motor vigente en la toma en ese instante.', 1;
ALTER TABLE #ag_V ADD corr_min_ca INT NULL, corr_max_ca INT NULL, corr_desv_ca INT NULL, corr_pico_arranque_ca INT NULL, volt_sal_prom_dv INT NULL,
                   bus_dc_min_v INT NULL, pot_prom_w INT NULL, pot_max_w INT NULL, energia_wh INT NULL, temp_motor_max_dc INT NULL, muestras INT NULL,
                   kwh_contador_dkwh INT NULL, horas_oper_contador INT NULL, horas_vent_contador INT NULL, arranques_contador INT NULL;
UPDATE #ag_V SET corr_min_ca = ROUND(corr_prom_ca * 0.94, 0), corr_max_ca = ROUND(corr_prom_ca * 1.07, 0), corr_desv_ca = ROUND(corr_prom_ca * 0.02, 0),
              corr_pico_arranque_ca = CASE WHEN arranques = 1 THEN ROUND(corr_prom_ca * f_pico, 0) END,
              volt_sal_prom_dv = CASE WHEN seg_marcha > 0 THEN ROUND(4400.0 * frec_prom_chz / 6000.0, 0) ELSE 0 END,
              bus_dc_min_v = bus_dc_prom_v - CASE WHEN seg_marcha > 0 THEN 6 ELSE 2 END, muestras = seg_marcha, temp_motor_max_dc = temp_motor_prom_dc + dtmax;
UPDATE v SET bus_dc_min_v = ROUND((v.bus_dc_prom_v - 8) * 0.72, 0), bus_dc_prom_v = v.bus_dc_prom_v - 8
FROM #ag_V v JOIN #ag_bj b ON b.t = v.t AND b.toma_num = v.toma_num;
UPDATE #ag_V SET pot_prom_w = ROUND(1.732 * (volt_sal_prom_dv / 10.0) * (corr_prom_ca / 100.0) * fp, 0);
UPDATE #ag_V SET pot_max_w = ROUND(pot_prom_w * 1.08, 0), energia_wh = ROUND(pot_prom_w * seg_marcha / 3600.0, 0);

-- Contadores: inicial por toma + todo lo guardado hasta t0 + suma de lo ENVIADO este dia
DROP TABLE IF EXISTS #ag_bef;
SELECT toma_num, SUM(CAST(energia_wh AS BIGINT)) AS wh, SUM(CAST(seg_marcha AS BIGINT)) AS seg, SUM(CAST(arranques AS BIGINT)) AS arr
INTO #ag_bef FROM dbo.LecturasInversor5min WHERE instante <= @t0 GROUP BY toma_num;
;WITH c AS (SELECT toma_num, k,
                   SUM(CASE WHEN enviada = 1 THEN CAST(energia_wh AS BIGINT) ELSE 0 END) OVER (PARTITION BY toma_num ORDER BY k ROWS UNBOUNDED PRECEDING) AS cw,
                   SUM(CASE WHEN enviada = 1 THEN CAST(seg_marcha AS BIGINT) ELSE 0 END) OVER (PARTITION BY toma_num ORDER BY k ROWS UNBOUNDED PRECEDING) AS cs,
                   SUM(CASE WHEN enviada = 1 THEN CAST(arranques AS BIGINT) ELSE 0 END) OVER (PARTITION BY toma_num ORDER BY k ROWS UNBOUNDED PRECEDING) AS ca
            FROM #ag_V)
UPDATE v SET kwh_contador_dkwh = CAST(20000 + H(v.toma_num, 50) % 40000 + (ISNULL(b.wh, 0) + c.cw) / 100 AS INT),
             horas_oper_contador = CAST(1500 + H(v.toma_num, 51) % 3000 + (ISNULL(b.seg, 0) + c.cs) / 3600 AS INT),
             horas_vent_contador = CAST(1700 + H(v.toma_num, 52) % 3000 + (ISNULL(b.seg, 0) + c.cs) / 3600 AS INT),
             arranques_contador = CAST(800 + H(v.toma_num, 53) % 800 + ISNULL(b.arr, 0) + c.ca AS INT)
FROM #ag_V v JOIN c ON c.toma_num = v.toma_num AND c.k = v.k LEFT JOIN #ag_bef b ON b.toma_num = v.toma_num;
CREATE UNIQUE CLUSTERED INDEX ix_V ON #ag_V (caja, k, toma_num);

-- Salud del nodo (igual al bloque 3: reinicio periodico cada 14 dias o el de la vuelta de un corte / falla)
DROP TABLE IF EXISTS #ag_NV;
SELECT c.caja, k.k, x.kk,
    CAST(-(52 + H(c.nodo_num, 60) % 22) - H(c.nodo_num, x.kk, 61) % 9 + 4 AS INT) AS rssi_prom_dbm,
    CAST(-(52 + H(c.nodo_num, 60) % 22) - H(c.nodo_num, x.kk, 61) % 9 + 4 - 3 - H(c.nodo_num, x.kk, 62) % 8 AS INT) AS rssi_min_dbm,
    CAST(CASE WHEN H(c.nodo_num, x.kk, 63) % 3000 = 1 THEN 1 ELSE 0 END AS INT) AS reconexiones,
    CAST(8 + H(c.nodo_num, x.kk, 69) % 50 AS INT) AS seg_red,
    CAST((x.kk - rs.kr) * 300 + 5 AS INT) AS uptime_s,
    CAST(CASE WHEN x.kk = rs.kr AND rs.ch IS NULL THEN 3 WHEN x.kk = rs.kr + 1 AND rs.ch IS NOT NULL THEN rs.ch END AS INT) AS causa_reinicio,
    CAST(8 + H(c.nodo_num, x.kk, 64) % 30 AS INT) AS latencia_ms,
    CAST(160 + H(c.nodo_num, x.kk, 65) % 25 AS INT) AS heap_libre_kb,
    CAST(38 + H(c.nodo_num, x.kk, 66) % 10 AS INT) AS t_nodo_c,
    CAST(5000 + H(c.nodo_num, x.kk, 67) % 60 AS INT) AS v_alim_mv,
    CAST(CASE WHEN H(c.nodo_num, x.kk, 68) % 1500 = 1 THEN 1 + H(c.nodo_num, x.kk, 71) % 3 ELSE 0 END AS INT) AS modbus_errores
INTO #ag_NV FROM #ag_cj c CROSS JOIN #ag_k k CROSS APPLY (SELECT DATEDIFF(MINUTE, '2000-01-01', DATEADD(MINUTE, 5 * k.k, @t0)) / 5 AS kk) x
CROSS APPLY (SELECT x.kk - (x.kk + c.nodo_num * 37) % 4032 AS kp) p
OUTER APPLY (SELECT TOP (1) DATEDIFF(MINUTE, '2000-01-01', h.fin) / 5 AS kh, h.causa FROM #ag_hu h
             WHERE h.caja = c.caja AND h.causa IS NOT NULL AND DATEDIFF(MINUTE, '2000-01-01', h.fin) / 5 < x.kk ORDER BY h.fin DESC) hz
CROSS APPLY (SELECT CASE WHEN hz.kh IS NOT NULL AND hz.kh >= p.kp THEN hz.kh ELSE p.kp END AS kr,
                    CASE WHEN hz.kh IS NOT NULL AND hz.kh >= p.kp THEN hz.causa END AS ch) rs;
CREATE UNIQUE CLUSTERED INDEX ix_NV ON #ag_NV (caja, k);

DECLARE @caja VARCHAR(8), @nn SMALLINT, @disp VARCHAR(50), @mac VARCHAR(12), @nto INT, @esp INT, @hay INT, @hayi INT, @j NVARCHAR(MAX);
DECLARE @lotes INT = 0, @vn INT = 0, @ev INT = 0, @nu INT = 0, @om INT = 0, @kcut INT, @c INT, @klo INT, @khi INT, @nch INT;
DECLARE cn CURSOR LOCAL FAST_FORWARD FOR SELECT caja, nodo_num, disp, mac, ntomas FROM #ag_cj ORDER BY caja;
OPEN cn; FETCH cn INTO @caja, @nn, @disp, @mac, @nto;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @esp = 288 - ISNULL((SELECT SUM(DATEDIFF(MINUTE, CASE WHEN h.ini > @t0 THEN h.ini ELSE @t0 END, CASE WHEN h.fin < @t1 THEN h.fin ELSE @t1 END) / 5)
                             FROM #ag_hu h WHERE h.caja = @caja AND h.ini < @t1 AND h.fin > @t0), 0);
    SET @hay  = (SELECT COUNT(*) FROM dbo.LecturasNodo5min WHERE nodo_num = @nn AND instante > @t0 AND instante <= @t1);
    SET @hayi = (SELECT COUNT(*) FROM dbo.LecturasInversor5min l JOIN #ag_tm m ON m.toma_num = l.toma_num AND m.caja = @caja WHERE l.instante > @t0 AND l.instante <= @t1);
    IF @forzar = 0 AND @hay = @esp AND @hayi = @esp * @nto
    BEGIN FETCH cn INTO @caja, @nn, @disp, @mac, @nto; CONTINUE; END
    -- Si la sonda vuelve este dia (caso a), el lote se parte en dos: primero lo que acaba con la ventana sin sonda (nace el aviso), luego el resto
    SET @kcut = (SELECT MAX(DATEDIFF(MINUTE, @t0, s.fin) / 5) FROM #ag_sin s JOIN #ag_tm m ON m.toma_num = s.toma_num WHERE m.caja = @caja AND s.fin > @t0 AND s.fin <= @t1);
    SET @nch = CASE WHEN @kcut IS NULL THEN 1 ELSE 2 END; SET @c = 1;
    WHILE @c <= @nch
    BEGIN
        SELECT @klo = CASE WHEN @c = 1 THEN 1 ELSE @kcut + 1 END, @khi = CASE WHEN @nch = 1 THEN 288 WHEN @c = 1 THEN @kcut ELSE 288 END;
        SET @j = NULL;
        SET @j = (
            SELECT CONVERT(VARCHAR(19), w.t, 126) AS instante,
                   -- una sola hora de recepcion por reenvio (red local: fin + 12 min + segundos fijos del reenvio); el resto, 1-6 s tras la ventana
                   CONVERT(VARCHAR(19), ISNULL((SELECT TOP (1) DATEADD(SECOND, 1 + H(@nn, 61) % 6, DATEADD(MINUTE, 12, rl.fin)) FROM #ag_rl rl WHERE rl.caja = @caja AND w.t > rl.ini AND w.t <= rl.fin),
                                               DATEADD(SECOND, 1 + H(w.k, @nn, 60) % 6, w.t)), 126) AS recibido_en,
                   JSON_QUERY((SELECT n.rssi_prom_dbm, n.rssi_min_dbm, c.bssid, CASE c.bssid WHEN '02A0B1000001' THEN 1 ELSE 6 END AS canal, n.reconexiones, CASE WHEN n.reconexiones > 0 THEN n.seg_red ELSE 0 END AS seg_sin_red,
                                      n.causa_reinicio, n.uptime_s, 0 AS cola, n.modbus_errores, n.latencia_ms, n.heap_libre_kb, n.t_nodo_c, n.v_alim_mv
                               FROM #ag_NV n JOIN #ag_cj c ON c.caja = n.caja WHERE n.caja = @caja AND n.k = w.k FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)) AS nodo,
                   JSON_QUERY((SELECT v.toma_num, v.sonda_rom, v.seg_marcha, v.arranques, v.muestras, v.estado_bits, v.falla_bits, v.frec_ref_chz, v.frec_prom_chz, v.frec_min_chz,
                                      v.frec_max_chz, v.frec_cambios, v.corr_prom_ca, v.corr_min_ca, v.corr_max_ca, v.corr_desv_ca, v.corr_pico_arranque_ca,
                                      v.volt_sal_prom_dv, v.bus_dc_prom_v, v.bus_dc_min_v, v.pot_prom_w, v.pot_max_w, v.par_prom_dpct, v.sobrecarga_max_dpct, v.energia_wh,
                                      v.kwh_contador_dkwh, v.horas_oper_contador, v.horas_vent_contador, v.arranques_contador, v.t_disipador_max_c, v.falla_codigo,
                                      v.alarma_codigo, v.temp_motor_prom_dc, v.temp_motor_max_dc, v.anomalia_idx_m, 0 AS calidad
                               FROM #ag_V v WHERE v.caja = @caja AND v.k = w.k ORDER BY v.toma_num FOR JSON PATH)) AS tomas
            FROM (SELECT k.k, DATEADD(MINUTE, 5 * k.k, @t0) AS t FROM #ag_k k WHERE k.k BETWEEN @klo AND @khi) w
            WHERE NOT EXISTS (SELECT 1 FROM #ag_hu h WHERE h.caja = @caja AND w.t > h.ini AND w.t <= h.fin)
            ORDER BY w.k FOR JSON PATH);
        IF @j IS NOT NULL
        BEGIN
            DELETE #ag_res;
            INSERT #ag_res EXEC dbo.sp_vx_captura_lote_recibir @dispositivo_codigo = @disp, @lecturas = @j, @provenance = 'SIMULADA', @nodo_mac = @mac;
            SELECT @lotes += 1, @vn += ventanas_nodo, @ev += eventos, @nu += nuevas, @om += omitidas FROM #ag_res;
        END
        SET @c += 1;
    END
    FETCH cn INTO @caja, @nn, @disp, @mac, @nto;
END
CLOSE cn; DEALLOCATE cn;

DELETE #ag_ses;
INSERT #ag_ses EXEC dbo.sp_vx_sesiones_revisar @desde = @t0, @hasta = @t1;
DECLARE @s NVARCHAR(200) = (SELECT 'ses nuevas=' + CAST(nuevas AS VARCHAR(9)) + ' act=' + CAST(actualizadas AS VARCHAR(9)) + ' cerr=' + CAST(cerradas AS VARCHAR(9)) + ' abiertas=' + CAST(abiertas AS VARCHAR(9)) + ' huerf=' + CAST(huerfanas_nuevas AS VARCHAR(9)) FROM #ag_ses);
PRINT CONVERT(VARCHAR(10), @dia) + ' lotes=' + CAST(@lotes AS VARCHAR(4)) + ' ventanas_nodo=' + CAST(@vn AS VARCHAR(9)) + ' lecturas_toma=' + CAST(@nu AS VARCHAR(9))
    + ' eventos=' + CAST(@ev AS VARCHAR(9)) + ' omitidas=' + CAST(@om AS VARCHAR(9)) + ' ' + ISNULL(@s, '') + ' seg=' + CAST(DATEDIFF(SECOND, @ini, SYSDATETIME()) AS VARCHAR(9));
SQL
perl $D/h.pl < $D/dia.src.sql > $D/dia.sql

cat > $D/derivar.sql <<'SQL'
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @ini DATETIME2(0) = '2026-08-01T05:00:00', @fin DATETIME2(0) = '2026-09-01T05:00:00', @pn INT;
EXEC dbo.sp_vx_interrupciones_revisar @desde = @ini, @hasta = @fin, @planta_nuevas = @pn OUTPUT, @silencioso = 1;
PRINT 'interrupciones revisadas; cortes de planta nuevos=' + CAST(ISNULL(@pn, 0) AS VARCHAR(5));
EXEC dbo.sp_vx_cambios_estado_detectar;
PRINT 'cambios de estado detectados';
SQL
cat > $D/paros_dia.sql <<'SQL'
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @d DATETIME2(0) = '$(T0)', @h DATETIME2(0) = '$(T1)';
EXEC dbo.sp_vx_paros_revisar @desde = @d, @hasta = @h, @instante = @h;
SQL
# Resolucion de la Bandeja (como el bloque 4, B-D) pero SOLO lo de agosto (inicio >= 08-01 05:00 UTC): lo pendiente de julio no se toca
cat > $D/resolver.sql <<'SQL'
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @seed INT = 20260701, @mes DATETIME2(0) = '2026-08-01T05:00:00';
DECLARE @a UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin');
DECLARE @c_corte SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'CORTE_ENERGIA'),
        @c_sincon SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'SIN_CONEXION'),
        @c_wifi SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'SIN_SENAL_WIFI'),
        @c_bajon SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'BAJON_TENSION'),
        @c_sedim SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'SEDIMENTACION'),
        @c_mec SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'FALLA_MECANICA'),
        @c_elec SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'FALLA_ELECTRICA'),
        @c_defecto SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'SOSPECHA_DEFECTO');
IF @a IS NULL OR @c_corte IS NULL OR @c_sincon IS NULL OR @c_wifi IS NULL OR @c_bajon IS NULL OR @c_sedim IS NULL OR @c_mec IS NULL OR @c_elec IS NULL OR @c_defecto IS NULL
    THROW 50001, N'Falta el admin o una causa del catalogo.', 1;
DECLARE @id BIGINT, @n INT, @k INT, @cz SMALLINT, @cs VARCHAR(16), @ins DATETIME2(3), @des CHAR(1), @nota NVARCHAR(500);
-- B) Interrupciones de agosto (la ultima ENERGIA_CAJA y las SIN_DATOS quedan pendientes)
DECLARE @ult_caja BIGINT = (SELECT TOP (1) interrupcion_id FROM dbo.InterrupcionesEnergiaRed WHERE clase = 'ENERGIA_CAJA' AND inicio >= @mes ORDER BY inicio DESC);
DECLARE ci CURSOR LOCAL FAST_FORWARD FOR
    SELECT interrupcion_id,
           CASE clase WHEN 'ENERGIA_PLANTA' THEN @c_corte WHEN 'ENERGIA_CAJA' THEN @c_corte WHEN 'FALLA_NODO' THEN @c_sincon WHEN 'RED_LOCAL' THEN @c_wifi END,
           CASE WHEN clase = 'ENERGIA_PLANTA' THEN 'RED_EXTERNA' WHEN clase = 'ENERGIA_CAJA' AND causa_reinicio = 9 THEN 'INTERNA'
                WHEN clase = 'ENERGIA_CAJA' THEN 'GUARDAMOTOR_CAJA' WHEN clase = 'FALLA_NODO' THEN 'INTERNA' WHEN clase = 'RED_LOCAL' THEN 'WIFI_PLANTA' END
    FROM dbo.InterrupcionesEnergiaRed
    WHERE resuelto_en IS NULL AND inicio >= @mes AND clase IN ('ENERGIA_PLANTA', 'ENERGIA_CAJA', 'FALLA_NODO', 'RED_LOCAL') AND interrupcion_id <> ISNULL(@ult_caja, -1)
    ORDER BY inicio;
OPEN ci; FETCH ci INTO @id, @cz, @cs; SET @n = 0;
WHILE @@FETCH_STATUS = 0
BEGIN
    EXEC dbo.sp_vx_interrupcion_resolver @tipo = 'INTERRUPCION', @id = @id, @causa_id = @cz, @usuario_id = @a, @causa = @cs,
         @nota = N'Minado S3 agosto: causa anotada en la Bandeja (supuesto de demo).';
    SET @n += 1; FETCH ci INTO @id, @cz, @cs;
END
CLOSE ci; DEALLOCATE ci;
PRINT 'interrupciones resueltas ahora=' + CAST(@n AS VARCHAR(5));
-- C) Bajones de agosto (todos menos el ultimo)
DECLARE @ult_baj BIGINT = (SELECT TOP (1) evento_id FROM dbo.EventosTension WHERE inicio >= @mes ORDER BY inicio DESC);
DECLARE cb CURSOR LOCAL FAST_FORWARD FOR SELECT evento_id FROM dbo.EventosTension WHERE resuelto_en IS NULL AND inicio >= @mes AND evento_id <> ISNULL(@ult_baj, -1) ORDER BY inicio;
OPEN cb; FETCH cb INTO @id; SET @n = 0;
WHILE @@FETCH_STATUS = 0
BEGIN
    EXEC dbo.sp_vx_interrupcion_resolver @tipo = 'TENSION', @id = @id, @causa_id = @c_bajon, @usuario_id = @a,
         @nota = N'Minado S3 agosto: bajon de la red de la planta (supuesto de demo).';
    SET @n += 1; FETCH cb INTO @id;
END
CLOSE cb; DEALLOCATE cb;
PRINT 'bajones resueltos ahora=' + CAST(@n AS VARCHAR(5));
-- D) Paros de agosto
DECLARE @a_sed SMALLINT = (SELECT valor_id FROM dbo.CatalogosValores WHERE catalogo = 'ADVERTENCIA' AND codigo = 'POSIBLE_SEDIMENTACION');
SELECT p.paro_id, p.estado, p.causa_sugerida_id, p.inicio, p.fin,
       CASE WHEN EXISTS (SELECT 1 FROM dbo.CambiosEstado c WHERE c.advertencia_valor_id = @a_sed AND (c.paro_id = p.paro_id OR c.cambio_id = p.cambio_id)) THEN 'SED'
            WHEN p.causa_sugerida_id = @c_elec THEN 'ELE' ELSE 'OTR' END AS grupo,
       CAST(HASHBYTES('SHA2_256', CONCAT(@seed, '|', CONVERT(VARCHAR(19), p.inicio, 126), '|', COALESCE(CAST(p.toma_id AS VARCHAR(36)), CAST(p.caja_id AS VARCHAR(36)), ''), '|', p.alcance)) AS INT) & 0x7FFFFFFF AS hh
INTO #pa FROM dbo.Paros p WHERE p.inicio >= @mes;
SELECT paro_id, estado, causa_sugerida_id, inicio, fin, grupo, hh, ROW_NUMBER() OVER (PARTITION BY grupo ORDER BY inicio, hh) AS k INTO #pk FROM #pa;
DECLARE cp CURSOR LOCAL FAST_FORWARD FOR SELECT paro_id, grupo, k, causa_sugerida_id, hh, DATEADD(HOUR, 2 + hh % 20, COALESCE(fin, inicio)) FROM #pk WHERE estado = 'PROPUESTO' ORDER BY inicio, paro_id;
DECLARE @g CHAR(3), @sug SMALLINT, @hh INT, @acc VARCHAR(10);
OPEN cp; FETCH cp INTO @id, @g, @k, @sug, @hh, @ins; SET @n = 0;
WHILE @@FETCH_STATUS = 0
BEGIN
    SELECT @acc = NULL, @cz = NULL, @des = NULL, @nota = NULL;
    IF @g = 'SED'
        SELECT @acc = CASE WHEN @k <= 3 THEN 'CONFIRMAR' END, @cz = CASE WHEN @k <= 2 THEN @c_sedim WHEN @k = 3 THEN @c_mec END,
               @nota = CASE WHEN @k <= 2 THEN N'Se encontro sedimento en el tanque al revisar (supuesto de demo).' ELSE N'Rodamiento de la bomba duro; no era sedimento (supuesto de demo).' END;
    ELSE IF @g = 'ELE'
        SELECT @acc = 'CONFIRMAR', @cz = CASE WHEN @k <= 3 THEN @c_defecto ELSE @c_elec END, @des = CASE @k WHEN 1 THEN 'A' WHEN 2 THEN 'B' WHEN 3 THEN 'C' END,
               @nota = CASE WHEN @k <= 3 THEN N'Sospecha de defecto tras la falla del inversor (supuesto de demo).' END;
    ELSE IF @sug IS NOT NULL AND @hh % 100 < 60
        SELECT @acc = 'CONFIRMAR', @cz = @sug;
    ELSE IF @hh % 100 >= 97
        SELECT @acc = 'DESCARTAR', @nota = N'Minado S3 agosto: paro de prueba del operario, no corresponde a la produccion.';
    IF @acc IS NOT NULL
    BEGIN
        EXEC dbo.sp_vx_paro_clasificar @actor_id = @a, @paro_id = @id, @accion = @acc, @causa_id = @cz, @nota = @nota, @desenlace_defecto = @des, @instante = @ins;
        SET @n += 1;
    END
    FETCH cp INTO @id, @g, @k, @sug, @hh, @ins;
END
CLOSE cp; DEALLOCATE cp;
PRINT 'paros clasificados ahora=' + CAST(@n AS VARCHAR(6));
SQL

corre(){
  echo "== $(date -u +%FT%TZ) lecturas por dia (CEROS, con sonda_rom)"
  d=$DIA0
  while [ "$d" != "$DIA1" ]; do
    Q -d $DB -h -1 -s"|" -v DIA=$d FORZAR=$FORZAR -i $D/dia.sql > $D/dia_$d.out 2>&1; rc=$?
    grep -v -E '^\s*$' $D/dia_$d.out | cut -c1-260
    [ "$rc" != "0" ] && { echo "FALLO procedimiento/SQL en $d (rc=$rc)"; tail -6 $D/dia_$d.out | cut -c1-300; exit 1; }
    d=$(date -u -d "$d + 1 day" +%F)
  done
  echo "== $(date -u +%FT%TZ) derivar (interrupciones, bajones, cambios de estado)"
  Q -d $DB -h -1 -i $D/derivar.sql | grep -v -E '^\s*$' | cut -c1-200
  [ "${PIPESTATUS[0]}" != "0" ] && { echo "FALLO al derivar"; exit 1; }
  echo "== $(date -u +%FT%TZ) paros y advertencias dia a dia"
  d=$DIA0
  while [ "$d" != "$DIA1" ]; do
    n=$(date -u -d "$d + 1 day" +%F)
    Q -d $DB -h -1 -s"|" -v T0="${d}T05:00:00" T1="${n}T05:00:00" -i $D/paros_dia.sql > $D/paros_$d.out 2>&1
    rc=$?; [ "$rc" != "0" ] && { echo "FALLO paros $d"; tail -5 $D/paros_$d.out; exit 1; }
    d=$n
  done
  echo "== $(date -u +%FT%TZ) resolver interrupciones, bajones y paros (Bandeja)"
  Q -d $DB -h -1 -i $D/resolver.sql > $D/resolver.out 2>&1; rc=$?
  grep -E "ahora=|Msg |Error" $D/resolver.out | cut -c1-200
  [ "$rc" != "0" ] && { echo "FALLO al resolver"; tail -8 $D/resolver.out; exit 1; }
}
corre
echo "-- conteos"; Q -d $DB -h -1 -i $D/cuenta.sql | grep -v -E '^\s*$'
if [ "${IDEMP:-0}" = "1" ]; then
  A=$(Q -d $DB -h -1 -i $D/cuenta.sql | sed -n 1,5p | tr '\n' ' ')
  echo "== idempotencia: segunda corrida completa"
  corre > $D/idemp.out 2>&1
  B=$(Q -d $DB -h -1 -i $D/cuenta.sql | sed -n 1,5p | tr '\n' ' ')
  [ "$A" = "$B" ] && echo "OK idempotencia" || echo "FALLO idempotencia: antes [$A] despues [$B]"
fi
echo "== $(date -u +%FT%TZ) fin minado agosto (la verificacion se corre aparte)"
