#!/bin/bash
# 20_lecturas.sh (F07 / generador jul-ago): lecturas de 5 min de los CEROS, derivado de minado_S3_bloque3.sh (modelo, huecos, eventos y catalogo del bloque 3) con estos cambios:
#  - MARCHA = linea ACTIVA (calendario) y lote EN CURSO segun el PLAN de plan_lotes.inc.sql (las mismas horas que luego registra 40_produccion; sin horario 06-22 ni domingos libres: 24/7).
#  - Ventana julio+agosto (HASTA excluido, dias de Colombia). Huecos, red local, corte de planta, sonda sin retorno y casos de sonda de AGOSTO agregados a los de julio.
#  - sonda_rom por toma (regla de sonda V032) y casos controlados; el lote se parte en dos cuando la sonda vuelve.
#  - CERO en el banco (estancias_banco.inc.sql): su toma NO envia lecturas mientras esta fuera de la linea (el modelo no tiene toma ni nodo de inversor en el banco: ninguna estancia da lecturas).
#  - PIEZAS (Mediciones, variable PIEZAS, SIMULADA) por CERO y ventana en marcha: base de los m2 del corte de produccion por mes (V034).
#  - Eventos a proposito del escenario: doble de los de un mes (10 FALLA, 14 ALARMA, 6 SOBRECARGA, 6 TEMPERATURA, 8 sedimentaciones); 10 huerfanas en total (solo hay 10 CEROS Disponibles).
#  Se conserva abajo la cabecera original del bloque 3 como documentacion del modelo.
#  (original) minado_S3_bloque3.sh# Corre EN EL SERVIDOR (bash + sqlcmd) sobre VERTEX_PRUEBA, despues del bloque 2. Solo procedimientos sp_vx_*:
#   sp_vx_captura_lote_recibir (formato B, provenance 'SIMULADA'), sp_vx_sesiones_revisar, sp_vx_evento_inversor_clasificar.
# Uso:  mkdir -p /root/s3b3 ; copiar este archivo ; sed -i 's/\r$//' *   (el verificador lo corre otro agente, aparte)
#       bash minado_S3_bloque3.sh [desde=2026-07-01] [hasta=2026-08-01 (excluido)]       (dias de Colombia: el dia D va de D 05:00 UTC a D+1 05:00 UTC)
#       nohup bash minado_S3_bloque3.sh > nohup_b3.log 2>&1 &         (mes completo)      IDEMP=1 bash ... 2026-07-01 2026-07-02  (prueba de idempotencia)
# Un lote por nodo y por dia (288 ventanas: instantes D 05:05 ... D+1 05:00 UTC). 60 nodos de caja, 84 tomas con CERO. Semilla fija 20260701 (SHA2-256): reproducible.
# MODELO (todo funcion de la semilla, la toma y la ventana; sorteos H(a,b,c) = SHA2-256 de semilla|a|b|c, bien distribuidos):
#  - Linea ACTIVA (CalendarioLineas) y con lote del programa (ProduccionLotes, inicio/fin vigentes o prog, no cancelado) -> motores en marcha (seg_marcha 300).
#    Linea apagada o sin lote -> seg_marcha 0, corrientes 0; el variador CONSERVA la referencia de frecuencia (frec_ref <> 0 en paro, salida 0).
#  - Referencia: base inicial por toma 44-54 Hz; solo cambia por 0-3 cambios por toma-dia en marcha, sin relacion con lotes (el sistema no infiere
#    causas: solo registra el movimiento; origen DESCONOCIDO, decision 45) (ventanas de marcha al azar, saltos de 0,8-5 Hz hacia arriba o abajo, siempre dentro de 40-58 Hz). Al dia siguiente continua
#    desde la ultima referencia guardada: correr los dias en orden desde el inicio del mes (o sobre datos ya minados hasta el dia anterior).
#  - Motores de 440 V (placa: 440/480 V, 0,55-1,32 kW): tension de salida = 440 V x f/60 (volt_sal en dV); bus DC 602-638 V; corriente = programada x 0,58-0,80
#    segun la frecuencia; potencia = 1,732 x V x I x fp (fp = Motores.factor_potencia del motor de la toma, TomaInversorHistorial.motor_id); pico de arranque 1,10-1,40 x corriente de trabajo (rampa).
#  - Arranque al inicio de cada marcha (y tras un paro). Paro corto de 10-20 min (2-4 ventanas) en ~25 % de los toma-dia (los toma-dia con evento
#    de abajo no llevan paro corto). Temperatura del motor max 40-50 C (umbral TEMPERATURA_MOT 65 C).
#  - CONTADORES (kWh en dkWh, horas de operacion y de ventilador, arranques): valor inicial por toma (distinto) + suma EXACTA de lo enviado: energia_wh/100,
#    seg_marcha/3600 y arranques de las ventanas ENVIADAS (los huecos no suman). Monotonos; no suben en paro; el de arranques sube exactamente en cada arranque.
#  - EVENTOS A PROPOSITO (elegidos de forma determinista entre los toma-dia del mes con 8 ventanas seguidas de linea activa con lote y sin hueco):
#      5 FALLA (3 ventanas, codigos 7/10/11 = oC/oH1/oL1, con REARME), 7 ALARMA (2 ventanas, codigos 4/22 = oH2/CALL), 3 SOBRECARGA (115 % > umbral 100 %),
#      3 episodios de TEMPERATURA del motor > 65 C (6 ventanas, 66-71 C). Con un rango menor de 28 dias solo caen los que correspondan a esos dias.
#  - CATALOGO Y UMBRAL por procedimientos normales (antes de las lecturas): sp_vx_codigo_falla_guardar da valor_registro 7/10/11 a oC/oH1/oL1 (registro 0080) y crea las
#    alarmas oH2 (4) y CALL (22) (registro 007F), valores del GA500 Technical Reference SIEPC71061752B, tablas 6.14 y 6.15; sp_vx_umbral_inversor_guardar fija SOBRECARGA_TERMICA = 100 %
#    (U4-16 en 0,1 % del nivel de deteccion oL1: 100 % = disparo, mismo manual) para el GA500 desde 2026-01-01 si no hay umbral (sin umbral el procedimiento de captura no genera SOBRECARGA).
#  - Nodo: RSSI por nodo (-52..-73 dBm) con ruido por ventana, reconexiones y errores Modbus raros, latencia y heap variables.
#    Red (supuesto de demo): cada nodo se conecta al punto de acceso del lado de su linea: AP-1 (MECANICO, BSSID 02A0B1000001, canal 1)
#    o AP-2 (OPUESTO, 02A0B1000002, canal 6), registrados con sp_vx_punto_acceso_guardar.
#  - HUECOS A PROPOSITO (ventanas no enviadas por el nodo y sus tomas; para el bloque 4). NO se llama a sp_vx_interrupciones_revisar:
#      caja    desde (UTC, exclusivo)   duracion
#      L6-C10  2026-07-01T14:10         20 min        L1-C03  2026-07-08T14:00   45 min
#      L1-C07  2026-07-19T03:30        120 min        L2-C02  2026-07-15T18:20   30 min
#      L2-C09  2026-07-28T09:00         90 min        L3-C05  2026-07-04T22:00   60 min
#      L3-C01  2026-07-29T12:45         15 min        L4-C04  2026-07-12T07:10  105 min
#      L5-C08  2026-07-06T16:00         75 min        L5-C02  2026-07-27T20:30   40 min
#      L6-C06  2026-07-21T10:00        120 min
#    (faltan las ventanas con instante en (desde, desde+duracion]; todos caen en periodos de linea ACTIVA con lote.)
#  - SENALES PARA EL BLOQUE 4 (09/12, «si» del usuario; el bloque 4 solo deriva y resuelve con procedimientos):
#      tipo de cada hueco: S sin evidencia (L6-C10, L2-C02, L3-C01); E corte de energia de la caja, motores parados y el nodo vuelve con
#      causa_reinicio 1 POWERON (L1-C03, L2-C09, L4-C04, L6-C06) o 9 BROWNOUT (L1-C07, L5-C08); N falla del nodo 4 PANIC (L3-C05) o 7 WDT (L5-C02).
#      Corte de PLANTA: las 60 cajas 2026-07-23T15:00 + 35 min, POWERON. Red local con lecturas reenviadas 12 min tarde: L2-C05 07-10T11:00 40 min,
#      L4-C08 07-25T16:30 30 min. Reinicio periodico del nodo (cada 14 dias) con causa 3. Bajones: bus DC minimo al 72 % (umbral 85 %) en 3 tomas,
#      1 caja y 1 linea (2 ventanas). 4 posibles sedimentaciones (pico 3,0 x desde el 12/07, luego 35 min parado). 10 huerfanas: 30 min de marcha
#      en tomas con inversor sin CERO, cada una con el fp de un CERO «Disponible». fp por instante (TomaInversorHistorial desde <= t < hasta).
#  - Motivos: ~60 % de los CAMBIO_FRECUENCIA por sp_vx_evento_inversor_clasificar (por hash de evento_id). Ese procedimiento solo admite al ADMINISTRADOR
#    (sp_vx_actor_admin_verificar): el actor es 'admin', no un tecnico operativo.
# Idempotente: antes de cada nodo-dia se comprueba si ya esta completo; ademas el procedimiento ignora ventanas repetidas y lotes con la misma huella.
source "$(dirname "")/lib.sh"
DESDE=${1:-2026-07-01}; HASTA=${2:-2026-09-01}; FORZAR=${3:-0}      # HASTA excluido; prueba de 1 dia: bash 20_lecturas.sh 2026-07-02 2026-07-03
echo "== $(date -u +%FT%TZ) inicio generador 20_lecturas sobre $DB  rango $DESDE .. $HASTA (excluido)  forzar=$FORZAR"

R=$(Q -d $DB -h -1 -Q "SET NOCOUNT ON; SELECT CAST((SELECT COUNT(*) FROM dbo.CalendarioLineas WHERE origen='MINADO') AS VARCHAR(5)) + '|' + CAST((SELECT COUNT(*) FROM dbo.ProduccionLotes) AS VARCHAR(5)) + '|' + CAST((SELECT COUNT(*) FROM dbo.Usuarios WHERE username='admin') AS VARCHAR(2))" | tr -d '[:space:]')
CAL=${R%%|*}; REST=${R#*|}; LOT=${REST%%|*}; ADM=${R##*|}
{ [ "$CAL" -gt 0 ] && [ "$LOT" -gt 0 ] && [ "$ADM" = "1" ]; } || { echo "ABORTA: falta el bloque 2 o el bloque 1 (calendario=$CAL lotes=$LOT admin=$ADM)."; exit 2; }

cat > tam.sql <<'SQL'
SET NOCOUNT ON;
SELECT 'archivos_MB=' + CAST(SUM(size) * 8 / 1024 AS VARCHAR(12)) + ' usados_MB=' + CAST(SUM(CAST(FILEPROPERTY(name, 'SpaceUsed') AS BIGINT)) * 8 / 1024 AS VARCHAR(12)) FROM sys.database_files;
SELECT 'filas inversor=' + CAST((SELECT COUNT_BIG(*) FROM dbo.LecturasInversor5min) AS VARCHAR(20)) + ' nodo=' + CAST((SELECT COUNT_BIG(*) FROM dbo.LecturasNodo5min) AS VARCHAR(20))
     + ' registros=' + CAST((SELECT COUNT_BIG(*) FROM dbo.RegistrosOriginales) AS VARCHAR(20)) + ' eventos=' + CAST((SELECT COUNT_BIG(*) FROM dbo.EventosInversor) AS VARCHAR(20))
     + ' sesiones=' + CAST((SELECT COUNT_BIG(*) FROM dbo.SesionesMarcha) AS VARCHAR(20));
SQL
echo "-- tamano ANTES"; Q -d $DB -h -1 -i tam.sql

cat > minado_b3.src.sql <<'SQL'
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @seed INT = 20260701;
--#INCLUDE plan_lotes.inc.sql
--#INCLUDE estancias_banco.inc.sql
DECLARE @desde DATE = '$(DESDE)', @hasta DATE = '$(HASTA)', @forzar BIT = $(FORZAR);

-- Huecos a proposito (ver cabecera del guion). tipo: S = sin evidencia (el nodo calla, el inversor sigue); E = corte de energia
-- de la caja (motores parados, el nodo vuelve con causa_reinicio 1 POWERON o 9 BROWNOUT); N = falla del nodo (4 PANIC / 7 WDT,
-- el inversor sigue); P = corte de toda la planta (se agrega abajo, con las cajas).
CREATE TABLE #b3_hu (caja VARCHAR(8) COLLATE DATABASE_DEFAULT NOT NULL, ini DATETIME2(0) NOT NULL, fin DATETIME2(0) NOT NULL, tipo CHAR(1) NOT NULL, causa TINYINT NULL);
INSERT #b3_hu (caja, ini, fin, tipo, causa) SELECT caja, ini, DATEADD(MINUTE, dur, ini), tipo, causa FROM (VALUES
 ('L6-C10', CAST('2026-07-01T14:10:00' AS DATETIME2(0)), 20, 'S', CAST(NULL AS TINYINT)), ('L1-C03', '2026-07-08T14:00:00', 45, 'E', 1), ('L1-C07', '2026-07-19T03:30:00', 120, 'E', 9),
 ('L2-C02', '2026-07-15T18:20:00', 30, 'S', NULL), ('L2-C09', '2026-07-28T09:00:00', 90, 'E', 1), ('L3-C05', '2026-07-04T22:00:00', 60, 'N', 4),
 ('L3-C01', '2026-07-29T12:45:00', 15, 'S', NULL), ('L4-C04', '2026-07-12T07:10:00', 105, 'E', 1), ('L5-C08', '2026-07-06T16:00:00', 75, 'E', 9),
 ('L5-C02', '2026-07-27T20:30:00', 40, 'N', 7), ('L6-C06', '2026-07-21T10:00:00', 120, 'E', 1)) v(caja, ini, dur, tipo, causa);
-- Red local caida con lecturas guardadas y reenviadas al volver (recibido_en = fin + 12 min): no son huecos.
CREATE TABLE #b3_rl (caja VARCHAR(8) COLLATE DATABASE_DEFAULT NOT NULL, ini DATETIME2(0) NOT NULL, fin DATETIME2(0) NOT NULL);
INSERT #b3_rl (caja, ini, fin) SELECT caja, ini, DATEADD(MINUTE, dur, ini) FROM (VALUES
 ('L2-C05', CAST('2026-07-10T11:00:00' AS DATETIME2(0)), 40), ('L4-C08', '2026-07-25T16:30:00', 30)) v(caja, ini, dur);

-- Cajas con nodo, tomas con CERO
CREATE TABLE #b3_cj (caja VARCHAR(8) COLLATE DATABASE_DEFAULT PRIMARY KEY, lnum TINYINT, nodo_num SMALLINT, disp VARCHAR(50) COLLATE DATABASE_DEFAULT, mac VARCHAR(12) COLLATE DATABASE_DEFAULT, bssid VARCHAR(12) COLLATE DATABASE_DEFAULT, ntomas INT);
INSERT #b3_cj (caja, lnum, nodo_num, disp, mac, bssid, ntomas)
SELECT c.codigo, c.linea, n.nodo_num, d.codigo, n.mac,
       -- punto de acceso del lado de la linea de la caja (AP-1 o AP-2)
       (SELECT TOP (1) p.bssid FROM dbo.Lineas l JOIN dbo.PuntosAcceso p ON p.planta_id = l.planta_id AND p.lado_valor_id = l.lado_valor_id AND p.activo = 1
        WHERE l.linea_id = c.linea_id ORDER BY p.nombre),
       (SELECT COUNT(*) FROM dbo.Tomas t JOIN dbo.TomaInversorHistorial h ON h.toma_id = t.toma_id AND h.hasta IS NULL AND h.equipo_id IS NOT NULL WHERE t.caja_id = c.caja_id)
FROM dbo.CajasInversores c
JOIN dbo.AsignacionNodoCaja a ON a.caja_id = c.caja_id AND a.hasta IS NULL
JOIN dbo.Nodos n ON n.nodo_id = a.nodo_id
JOIN dbo.Dispositivos d ON d.dispositivo_id = n.dispositivo_id;
IF EXISTS (SELECT 1 FROM #b3_cj WHERE bssid IS NULL) THROW 50005, N'Hay cajas cuya linea no tiene punto de acceso con BSSID en su lado.', 1;
-- Corte de toda la planta (todas las cajas a la vez, POWERON al volver): ENERGIA_PLANTA para el bloque 4
INSERT #b3_hu (caja, ini, fin, tipo, causa) SELECT caja, '2026-07-23T15:00:00', '2026-07-23T15:35:00', 'P', 1 FROM #b3_cj;
-- Huecos, red local y corte de planta de AGOSTO (los de julio estan arriba)
INSERT #b3_hu (caja, ini, fin, tipo, causa) SELECT caja, ini, DATEADD(MINUTE, dur, ini), tipo, causa FROM (VALUES
 ('L2-C04', CAST('2026-08-04T15:10:00' AS DATETIME2(0)), 25, 'S', CAST(NULL AS TINYINT)), ('L1-C05', '2026-08-07T13:00:00', 60, 'E', 1), ('L3-C03', '2026-08-11T18:30:00', 90, 'E', 9),
 ('L4-C06', '2026-08-13T14:20:00', 45, 'N', 4), ('L5-C07', '2026-08-17T16:00:00', 30, 'S', NULL), ('L6-C02', '2026-08-20T12:40:00', 75, 'E', 1),
 ('L2-C08', '2026-08-25T20:10:00', 120, 'N', 7)) v(caja, ini, dur, tipo, causa);
INSERT #b3_rl (caja, ini, fin) SELECT caja, ini, DATEADD(MINUTE, dur, ini) FROM (VALUES
 ('L3-C09', CAST('2026-08-06T17:00:00' AS DATETIME2(0)), 40), ('L5-C03', '2026-08-22T19:30:00', 30)) v(caja, ini, dur);
INSERT #b3_hu (caja, ini, fin, tipo, causa) SELECT caja, '2026-08-19T15:00:00', '2026-08-19T15:40:00', 'P', 1 FROM #b3_cj;
CREATE TABLE #b3_tm (toma_num SMALLINT PRIMARY KEY, toma_id UNIQUEIDENTIFIER NOT NULL, caja VARCHAR(8) COLLATE DATABASE_DEFAULT NOT NULL, linea_id UNIQUEIDENTIFIER NOT NULL, prog INT NULL, fp FLOAT NULL);
INSERT #b3_tm (toma_num, toma_id, caja, linea_id, prog, fp)
SELECT t.toma_num, t.toma_id, c.codigo, c.linea_id, i.corriente_motor_programada_ca,
       -- fp del motor de ESTA toma (CERO doble: cada toma mueve su propio motor; agente B, 08/12)
       (SELECT m.factor_potencia FROM dbo.Motores m WHERE m.motor_id = h.motor_id)
FROM dbo.Tomas t
JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
JOIN dbo.TomaInversorHistorial h ON h.toma_id = t.toma_id AND h.hasta IS NULL AND h.equipo_id IS NOT NULL
JOIN dbo.Inversores i ON i.inversor_id = h.inversor_id
WHERE EXISTS (SELECT 1 FROM #b3_cj j WHERE j.caja = c.codigo);
-- Sin dato de placa no se inventa: se aborta (decision 93)
IF EXISTS (SELECT 1 FROM #b3_tm WHERE prog IS NULL OR fp IS NULL)
    THROW 50002, N'Hay tomas sin corriente programada (E2-01) o sin factor de potencia del motor vigente.', 1;
-- REGLA DE SONDA (V032): sonda_rom de la sonda asignada al CERO con la funcion del motor de la toma; sin sonda la ventana queda huerfana
ALTER TABLE #b3_tm ADD nump SMALLINT NULL, rom VARCHAR(16) COLLATE DATABASE_DEFAULT NULL, equipo_id UNIQUEIDENTIFIER NULL;
UPDATE m SET nump = h.numero_en_caja, equipo_id = h.equipo_id,
       rom = (SELECT TOP (1) s.rom FROM dbo.EquipoMotorHistorial mh JOIN dbo.AsignacionSondaCero a ON a.equipo_id = mh.equipo_id AND a.hasta IS NULL AND a.funcion_motor_id = mh.funcion_motor_id
              JOIN dbo.Sondas s ON s.sonda_id = a.sonda_id WHERE mh.equipo_id = h.equipo_id AND mh.motor_id = h.motor_id AND mh.fecha_fin IS NULL)
FROM #b3_tm m JOIN dbo.TomaInversorHistorial h ON h.toma_id = m.toma_id AND h.hasta IS NULL AND h.equipo_id IS NOT NULL;
IF EXISTS (SELECT 1 FROM #b3_tm WHERE rom IS NULL OR equipo_id IS NULL) THROW 50010, N'Hay tomas CERO sin sonda asignada a la funcion de su motor o sin equipo.', 1;
-- Casos controlados (toma 1 de la caja = menor numero_en_caja; ventanas con instante en (ini, fin] sin sonda_rom): 3 de julio y 3+1 de agosto (el ultimo no vuelve: aviso ACTIVO al cierre)
CREATE TABLE #b3_sin (toma_num SMALLINT NOT NULL, ini DATETIME2(0) NOT NULL, fin DATETIME2(0) NOT NULL);
INSERT #b3_sin (toma_num, ini, fin)
SELECT x.toma_num, v.ini, v.fin FROM (VALUES
 ('L2-C03', CAST('2026-07-14T14:00:00' AS DATETIME2(0)), CAST('2026-07-14T16:30:00' AS DATETIME2(0))), ('L5-C09', '2026-07-18T17:00:00', '2026-07-18T20:00:00'), ('L1-C06', '2026-07-30T13:30:00', '2026-07-30T15:30:00'),
 ('L1-C02', '2026-08-10T14:00:00', '2026-08-10T16:30:00'), ('L4-C09', '2026-08-14T17:00:00', '2026-08-14T20:00:00'), ('L6-C05', '2026-08-21T13:30:00', '2026-08-21T15:30:00'),
 ('L3-C07', '2026-08-24T15:00:00', '2026-09-01T06:00:00')) v(caja, ini, fin)
CROSS APPLY (SELECT TOP (1) m.toma_num FROM #b3_tm m WHERE m.caja = v.caja ORDER BY m.nump, m.toma_num) x;
IF (SELECT COUNT(*) FROM #b3_sin) <> 7 THROW 50003, N'No se encontraron las 7 cajas de los casos controlados de sonda.', 1;
DECLARE @nc INT = (SELECT COUNT(*) FROM #b3_cj), @nt INT = (SELECT COUNT(*) FROM #b3_tm);
PRINT 'cajas con nodo=' + CAST(@nc AS VARCHAR(5)) + ' tomas con CERO=' + CAST(@nt AS VARCHAR(5));
IF @nc <> 60 OR @nt <> 84 THROW 50001, N'Se esperaban 60 nodos y 84 tomas con CERO.', 1;

CREATE TABLE #b3_k (k INT PRIMARY KEY);
INSERT #b3_k SELECT TOP (289) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 FROM sys.all_objects a CROSS JOIN sys.all_objects b;
CREATE TABLE #b3_res (recibidas INT, nuevas INT, duplicadas INT, mediciones INT, ventanas_nodo INT, eventos INT, omitidas INT);
CREATE TABLE #b3_ses (nuevas INT, actualizadas INT, cerradas INT, abiertas INT, huerfanas_nuevas INT, asignadas_por_historial INT);

-- Eventos a proposito del mes (siempre los de todo julio, para que un rango parcial sea coherente con el mes completo).
-- Candidato = toma-dia con 8 ventanas seguidas (kd-1 .. kd+6) de linea ACTIVA con lote y sin hueco. Se eligen por orden de hash, sin repetir toma-dia.
CREATE TABLE #b3_cd (toma_num SMALLINT NOT NULL, dn INT NOT NULL, kd INT NOT NULL, ok INT NOT NULL);
INSERT #b3_cd (toma_num, dn, kd, ok)
SELECT m.toma_num, x.dn, x.kd,
       (SELECT COUNT(*) FROM (VALUES (-1), (0), (1), (2), (3), (4), (5), (6)) o(o)
        CROSS APPLY (SELECT DATEADD(MINUTE, 5 * (x.kd + o.o), DATEADD(HOUR, 5, CAST(d.d AS DATETIME2(0)))) AS t) w
        WHERE EXISTS (SELECT 1 FROM dbo.CalendarioLineas c WHERE c.linea_id = m.linea_id AND c.estado = 'ACTIVA'
                      AND c.desde <= DATEADD(MINUTE, -5, w.t) AND (c.hasta IS NULL OR c.hasta >= w.t))
          AND EXISTS (SELECT 1 FROM #pl pl WHERE pl.linea_id = m.linea_id AND pl.ireal <= DATEADD(MINUTE, -5, w.t) AND pl.fin >= w.t AND NOT (pl.tp IS NOT NULL AND w.t > pl.tp AND DATEADD(MINUTE, -5, w.t) < pl.trp))
          AND NOT EXISTS (SELECT 1 FROM #b3_hu h WHERE h.caja = m.caja AND w.t > h.ini AND w.t <= h.fin))
FROM #b3_tm m
CROSS JOIN (SELECT TOP (62) DATEADD(DAY, ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1, CAST('2026-07-01' AS DATE)) AS d FROM sys.all_objects) d
CROSS APPLY (SELECT DATEDIFF(DAY, '2000-01-01', d.d) AS dn) q
CROSS APPLY (SELECT dn = q.dn, kd = 40 + H(m.toma_num, q.dn, 80) % 190) x;
CREATE TABLE #b3_esc (tipo CHAR(1) NOT NULL, toma_num SMALLINT NOT NULL, dn INT NOT NULL, kd INT NOT NULL, len INT NOT NULL, code INT NOT NULL);
INSERT #b3_esc SELECT TOP (10) 'F', toma_num, dn, kd, 3, CHOOSE(H(toma_num, dn, 85) % 3 + 1, 7, 10, 11) FROM #b3_cd WHERE ok = 8 ORDER BY H(toma_num, dn, 81);
INSERT #b3_esc SELECT TOP (14) 'A', toma_num, dn, kd, 2, CHOOSE(H(toma_num, dn, 86) % 2 + 1, 4, 22) FROM #b3_cd c WHERE ok = 8
    AND NOT EXISTS (SELECT 1 FROM #b3_esc e WHERE e.toma_num = c.toma_num AND e.dn = c.dn) ORDER BY H(toma_num, dn, 82);
INSERT #b3_esc SELECT TOP (6) 'S', toma_num, dn, kd, 1, 0 FROM #b3_cd c WHERE ok = 8
    AND NOT EXISTS (SELECT 1 FROM #b3_esc e WHERE e.toma_num = c.toma_num AND e.dn = c.dn) ORDER BY H(toma_num, dn, 83);
INSERT #b3_esc SELECT TOP (6) 'T', toma_num, dn, kd, 6, 0 FROM #b3_cd c WHERE ok = 8
    AND NOT EXISTS (SELECT 1 FROM #b3_esc e WHERE e.toma_num = c.toma_num AND e.dn = c.dn) ORDER BY H(toma_num, dn, 84);
-- D = posible sedimentacion (4, desde el 12/07 para que el CERO tenga historia de arranques, una por caja): ventana j=0 parado,
-- j=1 arranque con pico 3,0 x la corriente de trabajo (el tipico es 1,10-1,40), j=2-3 marcha, j=4-10 parado 35 min, luego sigue.
INSERT #b3_esc SELECT TOP (8) 'D', toma_num, dn, kd - 1, 11, 0 FROM (
    SELECT c.toma_num, c.dn, c.kd, ROW_NUMBER() OVER (PARTITION BY m.caja ORDER BY H(c.toma_num, c.dn, 88)) AS rc
    FROM #b3_cd c JOIN #b3_tm m ON m.toma_num = c.toma_num
    WHERE c.ok = 8 AND c.dn >= DATEDIFF(DAY, '2000-01-01', '2026-07-12')
      AND NOT EXISTS (SELECT 1 FROM #b3_esc e WHERE e.toma_num = c.toma_num AND e.dn = c.dn)) q
WHERE rc = 1 ORDER BY H(toma_num, dn, 87);
-- Bajones de tension (bus DC minimo al 72 % del promedio; el umbral es TENSION_BUS_DC_MIN_PCT = 85 %): 3 de una toma, 1 de una caja
-- entera y 1 de una linea entera (2 ventanas). En ventanas de linea activa, enviadas y sin otro evento ese toma-dia.
CREATE TABLE #b3_bj (t DATETIME2(0) NOT NULL, toma_num SMALLINT NOT NULL, alcance VARCHAR(5) NOT NULL, PRIMARY KEY (t, toma_num));
;WITH c AS (SELECT c.toma_num, c.dn, c.kd, m.caja, m.linea_id, ROW_NUMBER() OVER (ORDER BY H(c.toma_num, c.dn, 89)) AS rn
            FROM #b3_cd c JOIN #b3_tm m ON m.toma_num = c.toma_num
            WHERE c.ok = 8 AND NOT EXISTS (SELECT 1 FROM #b3_esc e WHERE e.toma_num = c.toma_num AND e.dn = c.dn)),
      b AS (SELECT rn, toma_num, caja, linea_id, DATEADD(MINUTE, 5 * (kd + 2), DATEADD(HOUR, 5, DATEADD(DAY, dn, CAST('2000-01-01' AS DATETIME2(0))))) AS t
            FROM c WHERE rn <= 5),
      u AS (SELECT b.t, b.toma_num, 'TOMA' AS alcance FROM b WHERE b.rn <= 3
            UNION ALL SELECT b.t, m.toma_num, 'CAJA' FROM b JOIN #b3_tm m ON m.caja = b.caja WHERE b.rn = 4
            UNION ALL SELECT DATEADD(MINUTE, 5 * w.w, b.t), m.toma_num, 'LINEA' FROM b JOIN #b3_tm m ON m.linea_id = b.linea_id CROSS JOIN (VALUES (0), (1)) w(w) WHERE b.rn = 5)
INSERT #b3_bj (t, toma_num, alcance) SELECT t, toma_num, MIN(alcance) FROM u GROUP BY t, toma_num;
-- Huerfanas: 10 marchas de 30 min en tomas con inversor y SIN CERO registrado (alguien conecto uno de los 10 CEROS «Disponibles»;
-- el bloque 4 asocia algunas). Una toma distinta y un CERO disponible por huerfana; ventanas j=-1 parado, j=0 arranque, j=1-5 marcha,
-- j=6 parado. fp = el del motor vigente del CERO disponible (no se inventa); corriente = programada del inversor de la toma o, si el
-- inversor de la toma vacia no la tiene (E2-01 sin cargar), la nominal de la placa de ese motor (lo que se programa en E2-01).
CREATE TABLE #b3_ho (n INT PRIMARY KEY, toma_num SMALLINT NOT NULL, caja VARCHAR(8) COLLATE DATABASE_DEFAULT NOT NULL, linea_id UNIQUEIDENTIFIER NOT NULL,
                     prog INT NULL, cero VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL, fp FLOAT NULL, dn INT NULL, kd INT NULL);
;WITH tv AS (SELECT t.toma_num, c.codigo AS caja, c.linea_id, i.corriente_motor_programada_ca AS prog, ROW_NUMBER() OVER (ORDER BY H(t.toma_num, 90)) AS n
             FROM dbo.Tomas t JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
             JOIN dbo.TomaInversorHistorial h ON h.toma_id = t.toma_id AND h.hasta IS NULL AND h.equipo_id IS NULL
             JOIN dbo.Inversores i ON i.inversor_id = h.inversor_id
             WHERE EXISTS (SELECT 1 FROM #b3_cj j WHERE j.caja = c.codigo)),
      cv AS (SELECT e.codigo, mo.fp, mo.pc, ROW_NUMBER() OVER (ORDER BY e.codigo) AS n
             FROM dbo.EquiposCero e
             OUTER APPLY (SELECT TOP (1) m.factor_potencia AS fp, CAST(ROUND(m.corriente_nominal_a * 100, 0) AS INT) AS pc
                          FROM dbo.EquipoMotorHistorial mh JOIN dbo.Motores m ON m.motor_id = mh.motor_id
                          WHERE mh.equipo_id = e.equipo_id AND mh.fecha_fin IS NULL ORDER BY mh.funcion_motor_id) mo
             WHERE e.activo = 1 AND NOT EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial h WHERE h.equipo_id = e.equipo_id AND h.hasta IS NULL))
INSERT #b3_ho (n, toma_num, caja, linea_id, prog, cero, fp)
SELECT tv.n, tv.toma_num, tv.caja, tv.linea_id, ISNULL(tv.prog, cv.pc), cv.codigo, cv.fp FROM tv JOIN cv ON cv.n = tv.n WHERE tv.n <= 10;
IF (SELECT COUNT(*) FROM #b3_ho) <> 10 THROW 50006, N'Se esperaban 10 tomas con inversor sin CERO y 10 CEROS disponibles.', 1;
IF EXISTS (SELECT 1 FROM #b3_ho WHERE prog IS NULL OR fp IS NULL)
    THROW 50007, N'Hay una toma sin corriente programada o un CERO disponible sin factor de potencia de su motor.', 1;
-- dia objetivo 02/07 + 3 (n-1); se toma el toma-dia mas cercano con 8 ventanas de linea activa con lote y sin hueco
;WITH hc AS (
    SELECT o.n, x.dn, x.kd,
           (SELECT COUNT(*) FROM (VALUES (-1), (0), (1), (2), (3), (4), (5), (6)) p(p)
            CROSS APPLY (SELECT DATEADD(MINUTE, 5 * (x.kd + p.p), DATEADD(HOUR, 5, CAST(d.d AS DATETIME2(0)))) AS t) w
            WHERE EXISTS (SELECT 1 FROM dbo.CalendarioLineas c WHERE c.linea_id = o.linea_id AND c.estado = 'ACTIVA'
                          AND c.desde <= DATEADD(MINUTE, -5, w.t) AND (c.hasta IS NULL OR c.hasta >= w.t))
              AND EXISTS (SELECT 1 FROM #pl pl WHERE pl.linea_id = o.linea_id AND pl.ireal <= DATEADD(MINUTE, -5, w.t) AND pl.fin >= w.t AND NOT (pl.tp IS NOT NULL AND w.t > pl.tp AND DATEADD(MINUTE, -5, w.t) < pl.trp))
              AND NOT EXISTS (SELECT 1 FROM #b3_hu h WHERE h.caja = o.caja AND w.t > h.ini AND w.t <= h.fin)) AS ok
    FROM #b3_ho o
    CROSS JOIN (SELECT TOP (62) DATEADD(DAY, ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1, CAST('2026-07-01' AS DATE)) AS d FROM sys.all_objects) d
    CROSS APPLY (SELECT DATEDIFF(DAY, '2000-01-01', d.d) AS dn0) q
    CROSS APPLY (SELECT dn = q.dn0, kd = 40 + H(o.toma_num, q.dn0, 91) % 190) x),
      best AS (SELECT n, dn, kd, ROW_NUMBER() OVER (PARTITION BY n ORDER BY ABS(dn - (DATEDIFF(DAY, '2000-01-01', '2026-07-02') + 3 * (n - 1))), dn) AS r
               FROM hc WHERE ok = 8)
UPDATE o SET dn = b.dn, kd = b.kd FROM #b3_ho o JOIN best b ON b.n = o.n AND b.r = 1;
IF EXISTS (SELECT 1 FROM #b3_ho WHERE dn IS NULL) THROW 50008, N'Una huerfana no encontro dia con linea activa.', 1;
CREATE TABLE #b3_hw (toma_num SMALLINT NOT NULL, t DATETIME2(0) NOT NULL, j INT NOT NULL, caja VARCHAR(8) COLLATE DATABASE_DEFAULT NOT NULL, prog INT NOT NULL, fp FLOAT NOT NULL,
                     PRIMARY KEY (toma_num, t));
INSERT #b3_hw (toma_num, t, j, caja, prog, fp)
SELECT o.toma_num, DATEADD(MINUTE, 5 * (o.kd + j.j), DATEADD(HOUR, 5, DATEADD(DAY, o.dn, CAST('2000-01-01' AS DATETIME2(0))))), j.j, o.caja, o.prog, o.fp
FROM #b3_ho o CROSS JOIN (VALUES (-1), (0), (1), (2), (3), (4), (5), (6)) j(j);
DECLARE @sn NVARCHAR(300) = 'senales para el bloque 4: huecos=' + CAST((SELECT COUNT(*) FROM #b3_hu WHERE tipo <> 'P') AS VARCHAR(5)) + ' planta(cajas)=' + CAST((SELECT COUNT(*) FROM #b3_hu WHERE tipo = 'P') AS VARCHAR(5))
    + ' red_local=' + CAST((SELECT COUNT(*) FROM #b3_rl) AS VARCHAR(5)) + ' bajones(toma-ventana)=' + CAST((SELECT COUNT(*) FROM #b3_bj) AS VARCHAR(5))
    + ' huerfanas=' + CAST((SELECT COUNT(*) FROM #b3_ho) AS VARCHAR(5));
PRINT @sn;
DECLARE @pe NVARCHAR(200) = (SELECT STRING_AGG(tipo + '=' + CAST(n AS VARCHAR(3)), ' ') FROM (SELECT tipo, COUNT(*) n FROM #b3_esc GROUP BY tipo) q);
PRINT 'eventos a proposito del mes: ' + ISNULL(@pe, 'ninguno');

DECLARE @dia DATE = @desde, @t0 DATETIME2(0), @t1 DATETIME2(0), @ini DATETIME2(0) = SYSDATETIME();
DECLARE @caja VARCHAR(8), @nn SMALLINT, @disp VARCHAR(50), @mac VARCHAR(12), @nto INT, @esp INT, @hay INT, @hayi INT, @j NVARCHAR(MAX);
DECLARE @lotes INT, @vn INT, @ev INT, @nu INT, @om INT, @o INT, @mx INT;
DECLARE @kcut INT, @c INT, @klo INT, @khi INT, @nch INT;

WHILE @dia < @hasta
BEGIN
    SET @t0 = DATEADD(HOUR, 5, CAST(@dia AS DATETIME2(0))); SET @t1 = DATEADD(DAY, 1, @t0);
    SET @ini = SYSDATETIME(); SET @lotes = 0; SET @vn = 0; SET @ev = 0; SET @nu = 0; SET @om = 0;

    -- Estado de cada toma y ventana (k = 0 es la ventana anterior, solo para detectar el arranque y arrastrar la referencia)
    DROP TABLE IF EXISTS #b3_R;
    SELECT m.toma_num, m.caja, k.k, m.prog, m.rom, x.t, x.kk, x.dayno, x.kd,
           CASE WHEN EXISTS (SELECT 1 FROM #b3_sin s WHERE s.toma_num = m.toma_num AND x.t > s.ini AND x.t <= s.fin) THEN 0 ELSE 1 END AS con_sonda,
           CASE WHEN EXISTS (SELECT 1 FROM dbo.CalendarioLineas c WHERE c.linea_id = m.linea_id AND c.estado = 'ACTIVA'
                             AND c.desde <= DATEADD(MINUTE, -5, x.t) AND (c.hasta IS NULL OR c.hasta >= x.t)) THEN 1 ELSE 0 END AS activa,
           lo.lk,
           CASE WHEN NOT EXISTS (SELECT 1 FROM #b3_hu h WHERE h.caja = m.caja AND x.t > h.ini AND x.t <= h.fin)
                 AND NOT EXISTS (SELECT 1 FROM #est e WHERE e.equipo_id = m.equipo_id AND e.ret < x.t AND (e.reg IS NULL OR x.t <= e.reg)) THEN 1 ELSE 0 END AS enviada,   -- CERO en el banco: la toma no envia
           -- corte de energia (caja o planta): los motores se paran y arrancan al volver
           CASE WHEN EXISTS (SELECT 1 FROM #b3_hu h WHERE h.caja = m.caja AND h.tipo IN ('E', 'P') AND x.t > h.ini AND x.t <= h.fin) THEN 1 ELSE 0 END AS corte,
           CAST(NULL AS CHAR(1)) AS esc_tipo, CAST(0 AS INT) AS esc_code, CAST(0 AS INT) AS esc_j,
           CAST(0 AS BIT) AS run, CAST(0 AS INT) AS falla, CAST(0 AS INT) AS alarma, CAST(0 AS TINYINT) AS arr, CAST(0 AS INT) AS ref
    INTO #b3_R
    FROM #b3_tm m CROSS JOIN #b3_k k
    CROSS APPLY (SELECT DATEADD(MINUTE, 5 * k.k, @t0) AS t) a
    CROSS APPLY (SELECT a.t AS t, DATEDIFF(MINUTE, '2000-01-01', a.t) / 5 AS kk,
                        DATEDIFF(DAY, '2000-01-01', @dia) - CASE WHEN k.k = 0 THEN 1 ELSE 0 END AS dayno,
                        CASE WHEN k.k = 0 THEN 288 ELSE k.k END AS kd) x
    OUTER APPLY (SELECT TOP (1) pl.lote_id AS lk FROM #pl pl WHERE pl.linea_id = m.linea_id AND pl.ireal <= DATEADD(MINUTE, -5, x.t) AND pl.fin >= x.t
                 AND NOT (pl.tp IS NOT NULL AND x.t > pl.tp AND DATEADD(MINUTE, -5, x.t) < pl.trp)) lo;
    CREATE UNIQUE CLUSTERED INDEX ix_R ON #b3_R (toma_num, k);

    UPDATE r SET esc_tipo = e.tipo, esc_code = e.code, esc_j = r.kd - e.kd
    FROM #b3_R r JOIN #b3_esc e ON e.toma_num = r.toma_num AND e.dn = r.dayno AND r.kd >= e.kd AND r.kd < e.kd + e.len;

    UPDATE r SET
        falla  = CASE WHEN r.esc_tipo = 'F' AND r.lk IS NOT NULL AND r.activa = 1 THEN r.esc_code ELSE 0 END,
        alarma = CASE WHEN r.esc_tipo = 'A' AND r.lk IS NOT NULL AND r.activa = 1 THEN r.esc_code ELSE 0 END,
        run    = CASE WHEN r.lk IS NOT NULL AND r.activa = 1 AND r.corte = 0 AND ISNULL(r.esc_tipo, 'x') <> 'F'
                       AND NOT (ISNULL(r.esc_tipo, 'x') = 'D' AND r.esc_j NOT IN (1, 2, 3))
                       AND NOT (h.hp % 4 = 0 AND r.kd >= h.sm AND r.kd < h.sm + h.lm
                                AND NOT EXISTS (SELECT 1 FROM #b3_esc e WHERE e.toma_num = r.toma_num AND e.dn = r.dayno)) THEN 1 ELSE 0 END
    FROM #b3_R r CROSS APPLY (SELECT hp = H(r.toma_num, r.dayno, 5), sm = 20 + H(r.toma_num, r.dayno, 6) % 250, lm = 2 + H(r.toma_num, r.dayno, 7) % 3) h;

    ;WITH z AS (SELECT toma_num, k, run, LAG(run) OVER (PARTITION BY toma_num ORDER BY k) AS pr FROM #b3_R)
    UPDATE r SET arr = CASE WHEN z.run = 1 AND z.pr = 0 THEN 1 ELSE 0 END FROM #b3_R r JOIN z ON z.toma_num = r.toma_num AND z.k = r.k;

    -- Referencia de frecuencia: se conserva al parar. Cambios = 0-3 en ventanas de marcha al azar (sin relacion con lotes).
    DROP TABLE IF EXISTS #b3_ch; DROP TABLE IF EXISTS #b3_r0;
    CREATE TABLE #b3_ch (toma_num SMALLINT NOT NULL, k INT NOT NULL, tipo CHAR(1) NOT NULL, ord INT NULL, v INT NULL, PRIMARY KEY (toma_num, k));
    ;WITH rr AS (SELECT toma_num, k, dayno, ROW_NUMBER() OVER (PARTITION BY toma_num ORDER BY k) AS rn, COUNT(*) OVER (PARTITION BY toma_num) AS tot
                 FROM #b3_R WHERE run = 1 AND k >= 1)
    INSERT #b3_ch (toma_num, k, tipo)
    SELECT DISTINCT rr.toma_num, rr.k, 'R' FROM rr
    CROSS JOIN (VALUES (1), (2), (3)) j(j)
    WHERE j.j <= CASE H(rr.toma_num, rr.dayno, 10) % 8 WHEN 0 THEN 0 WHEN 1 THEN 0 WHEN 2 THEN 1 WHEN 3 THEN 1 WHEN 4 THEN 1 WHEN 5 THEN 2 WHEN 6 THEN 2 ELSE 3 END
      AND rr.rn = 1 + H(rr.toma_num, rr.dayno, 20 + j.j) % rr.tot
      AND NOT EXISTS (SELECT 1 FROM #b3_ch c WHERE c.toma_num = rr.toma_num AND c.k = rr.k);
    UPDATE c SET ord = x.rn FROM #b3_ch c JOIN (SELECT toma_num, k, ROW_NUMBER() OVER (PARTITION BY toma_num ORDER BY k) AS rn FROM #b3_ch) x ON x.toma_num = c.toma_num AND x.k = c.k;
    -- referencia al empezar el dia: la ultima guardada; sin datos, la base inicial de la toma
    SELECT r.toma_num,
           ISNULL((SELECT TOP (1) l.frec_ref_chz FROM dbo.LecturasInversor5min l WHERE l.toma_num = r.toma_num AND l.instante <= @t0 AND l.frec_ref_chz IS NOT NULL
                   ORDER BY l.instante DESC), 4400 + 10 * (H(r.toma_num, 0, 8) % 101)) AS ref0
    INTO #b3_r0 FROM #b3_R r WHERE r.k = 0;
    CREATE UNIQUE CLUSTERED INDEX ix_r0 ON #b3_r0 (toma_num);
    SET @o = 1; SET @mx = ISNULL((SELECT MAX(ord) FROM #b3_ch), 0);
    WHILE @o <= @mx
    BEGIN
        UPDATE c SET v = pv.p + dr.d * s.s
        FROM #b3_ch c JOIN #b3_R r ON r.toma_num = c.toma_num AND r.k = c.k JOIN #b3_r0 r0 ON r0.toma_num = c.toma_num
        CROSS APPLY (SELECT p = ISNULL((SELECT p2.v FROM #b3_ch p2 WHERE p2.toma_num = c.toma_num AND p2.ord = c.ord - 1), r0.ref0)) pv
        CROSS APPLY (SELECT s = 80 + H(c.toma_num, r.dayno, 30 + c.ord) % 421) s
        CROSS APPLY (SELECT d = CASE WHEN pv.p + s.s > 5800 THEN -1 WHEN pv.p - s.s < 4000 THEN 1 WHEN H(c.toma_num, r.dayno, 40 + c.ord) % 2 = 0 THEN 1 ELSE -1 END) dr
        WHERE c.ord = @o;
        SET @o += 1;
    END
    UPDATE r SET ref = ISNULL((SELECT TOP (1) c.v FROM #b3_ch c WHERE c.toma_num = r.toma_num AND c.k <= r.k ORDER BY c.k DESC), r0.ref0)
    FROM #b3_R r JOIN #b3_r0 r0 ON r0.toma_num = r.toma_num;

    -- Valores de la tabla ancha
    DROP TABLE IF EXISTS #b3_V;
    SELECT r.toma_num, r.caja, r.k, r.t, r.enviada, r.prog, CASE WHEN r.con_sonda = 1 THEN r.rom END AS sonda_rom,
        CAST(r.run * (CASE WHEN r.arr = 1 THEN 300 - 5 - H(r.toma_num, r.kk, 41) % 55 ELSE 300 END) AS INT) AS seg_marcha,
        CAST(r.arr AS INT) AS arranques,
        CAST(CASE WHEN r.falla > 0 THEN 4 WHEN r.run = 1 THEN 1 ELSE 0 END AS INT) AS estado_bits,
        -- registro 0021 del GA500 (manual SIEPC71061752B, tabla 6.12): oC bit 0, oH1 bit 3, oL1 bit 9
        CAST(CASE r.falla WHEN 7 THEN 1 WHEN 10 THEN 8 WHEN 11 THEN 512 ELSE 0 END AS INT) AS falla_bits,
        CAST(CASE WHEN EXISTS (SELECT 1 FROM #b3_ch c WHERE c.toma_num = r.toma_num AND c.k = r.k) THEN 1 ELSE 0 END AS INT) AS frec_cambios,
        r.ref AS frec_ref_chz,
        CAST(CASE WHEN r.run = 1 THEN r.ref + ROUND(n.n1 * 3, 0) ELSE 0 END AS INT) AS frec_prom_chz,
        CAST(CASE WHEN r.run = 1 THEN r.ref - 6 ELSE 0 END AS INT) AS frec_min_chz,
        CAST(CASE WHEN r.run = 1 THEN r.ref + 6 ELSE 0 END AS INT) AS frec_max_chz,
        CAST(CASE WHEN r.run = 1 THEN ROUND(r.prog * (0.60 + (r.ref - 4200) / 8000.0 + n.n2 * 0.02) * CASE WHEN r.esc_tipo = 'S' THEN 1.15 ELSE 1.0 END, 0) ELSE 0 END AS INT) AS corr_prom_ca,
        CAST(CASE WHEN r.run = 1 THEN 550 + ROUND(n.n1 * 30, 0) ELSE 0 END AS INT) AS par_prom_dpct,
        CAST(CASE WHEN r.esc_tipo = 'S' AND r.run = 1 THEN 1150 ELSE 0 END AS INT) AS sobrecarga_max_dpct,
        CAST(602 + (n.n3 + 1) * 18 AS INT) AS bus_dc_prom_v,
        CAST(CASE WHEN r.run = 1 THEN 40 + ROUND(n.n2 * 3, 0) ELSE 30 END AS INT) AS t_disipador_max_c,
        CAST(CASE WHEN r.run = 1 AND r.esc_tipo = 'T' THEN 600 + 10 * r.esc_j
                  WHEN r.run = 1 THEN 380 + (r.ref - 4000) / 20 + ROUND(n.n1 * 10, 0)
                  ELSE 300 + ROUND(n.n2 * 10, 0) END AS INT) AS temp_motor_prom_dc,
        CAST(NULL AS INT) AS anomalia_idx_m,   -- NULL hasta tener linea base (diccionario)
        CAST(r.falla AS INT) AS falla_codigo, CAST(r.alarma AS INT) AS alarma_codigo,
        CAST(CASE WHEN r.arr = 1 AND r.esc_tipo = 'D' AND r.esc_j = 1 THEN 4.00
                  WHEN r.arr = 1 THEN 1.10 + 0.30 * (H(r.toma_num, r.kk, 42) % 1000) / 1000.0 END AS FLOAT) AS f_pico,
        CAST(CASE WHEN r.esc_tipo = 'T' THEN 60 WHEN r.run = 1 THEN 25 ELSE 5 END AS INT) AS dtmax,
        -- fp del motor vigente de la toma EN ESE INSTANTE (desde <= t < hasta; agente B, 08/12), no el de la fila abierta
        (SELECT TOP (1) mo.factor_potencia FROM dbo.TomaInversorHistorial h JOIN dbo.Motores mo ON mo.motor_id = h.motor_id
         WHERE h.toma_id = tm.toma_id AND h.equipo_id IS NOT NULL AND h.desde <= r.t AND (h.hasta IS NULL OR h.hasta > r.t) ORDER BY h.desde DESC) AS fp
    INTO #b3_V
    FROM #b3_R r
    JOIN #b3_tm tm ON tm.toma_num = r.toma_num
    CROSS APPLY (SELECT n1 = (H(r.toma_num, r.kk, 31) % 2001 - 1000) / 1000.0,
                        n2 = (H(r.toma_num, r.kk, 32) % 2001 - 1000) / 1000.0,
                        n3 = (H(r.toma_num, r.kk, 33) % 2001 - 1000) / 1000.0) n
    WHERE r.k >= 1;
    IF EXISTS (SELECT 1 FROM #b3_V WHERE fp IS NULL)
        THROW 50009, N'Hay ventanas sin motor vigente en la toma en ese instante (TomaInversorHistorial.desde/hasta).', 1;
    -- Huerfanas del dia (tomas sin CERO registrado): solo sus 8 ventanas
    INSERT #b3_V (toma_num, caja, k, t, enviada, prog, seg_marcha, arranques, estado_bits, falla_bits, frec_cambios, frec_ref_chz, frec_prom_chz,
                  frec_min_chz, frec_max_chz, corr_prom_ca, par_prom_dpct, sobrecarga_max_dpct, bus_dc_prom_v, t_disipador_max_c, temp_motor_prom_dc,
                  anomalia_idx_m, falla_codigo, alarma_codigo, f_pico, dtmax, fp)
    SELECT w.toma_num, w.caja, DATEDIFF(MINUTE, @t0, w.t) / 5, w.t, 1, w.prog,
           CASE WHEN w.j = 0 THEN 300 - 5 - H(w.toma_num, kk.kk, 41) % 55 WHEN w.j BETWEEN 1 AND 5 THEN 300 ELSE 0 END,
           CASE WHEN w.j = 0 THEN 1 ELSE 0 END, CASE WHEN w.j BETWEEN 0 AND 5 THEN 1 ELSE 0 END, 0, 0, 5000,
           CASE WHEN w.j BETWEEN 0 AND 5 THEN 5000 + ROUND(n.n1 * 3, 0) ELSE 0 END,
           CASE WHEN w.j BETWEEN 0 AND 5 THEN 4994 ELSE 0 END, CASE WHEN w.j BETWEEN 0 AND 5 THEN 5006 ELSE 0 END,
           CASE WHEN w.j BETWEEN 0 AND 5 THEN ROUND(w.prog * (0.70 + n.n2 * 0.02), 0) ELSE 0 END,
           CASE WHEN w.j BETWEEN 0 AND 5 THEN 550 + ROUND(n.n1 * 30, 0) ELSE 0 END, 0, CAST(602 + (n.n3 + 1) * 18 AS INT),
           CASE WHEN w.j BETWEEN 0 AND 5 THEN 40 + ROUND(n.n2 * 3, 0) ELSE 30 END,
           CASE WHEN w.j BETWEEN 0 AND 5 THEN 430 + ROUND(n.n1 * 10, 0) ELSE 300 + ROUND(n.n2 * 10, 0) END,
           NULL, 0, 0, CASE WHEN w.j = 0 THEN 1.10 + 0.30 * (H(w.toma_num, kk.kk, 42) % 1000) / 1000.0 END,
           CASE WHEN w.j BETWEEN 0 AND 5 THEN 25 ELSE 5 END, w.fp
    FROM #b3_hw w
    CROSS APPLY (SELECT DATEDIFF(MINUTE, '2000-01-01', w.t) / 5 AS kk) kk
    CROSS APPLY (SELECT n1 = (H(w.toma_num, kk.kk, 31) % 2001 - 1000) / 1000.0,
                        n2 = (H(w.toma_num, kk.kk, 32) % 2001 - 1000) / 1000.0,
                        n3 = (H(w.toma_num, kk.kk, 33) % 2001 - 1000) / 1000.0) n
    WHERE w.t > @t0 AND w.t <= @t1;
    ALTER TABLE #b3_V ADD corr_min_ca INT NULL, corr_max_ca INT NULL, corr_desv_ca INT NULL, corr_pico_arranque_ca INT NULL, volt_sal_prom_dv INT NULL,
                       bus_dc_min_v INT NULL, pot_prom_w INT NULL, pot_max_w INT NULL, energia_wh INT NULL, temp_motor_max_dc INT NULL, muestras INT NULL,
                       kwh_contador_dkwh INT NULL, horas_oper_contador INT NULL, horas_vent_contador INT NULL, arranques_contador INT NULL;
    UPDATE #b3_V SET corr_min_ca = ROUND(corr_prom_ca * 0.94, 0), corr_max_ca = ROUND(corr_prom_ca * 1.07, 0), corr_desv_ca = ROUND(corr_prom_ca * 0.02, 0),
                  corr_pico_arranque_ca = CASE WHEN arranques = 1 THEN ROUND(corr_prom_ca * f_pico, 0) END,
                  volt_sal_prom_dv = CASE WHEN seg_marcha > 0 THEN ROUND(4400.0 * frec_prom_chz / 6000.0, 0) ELSE 0 END,
                  bus_dc_min_v = bus_dc_prom_v - CASE WHEN seg_marcha > 0 THEN 6 ELSE 2 END, muestras = seg_marcha,
                  temp_motor_max_dc = temp_motor_prom_dc + dtmax;
    -- bajones de tension a proposito: el minimo del bus DC cae al 72 % del promedio (el promedio baja 8 V) -- (solo en ventanas con seg_marcha > 0; pocos, deterministas: 3 de toma, 1 de caja, 1 de linea por mes)
    UPDATE v SET bus_dc_min_v = ROUND((v.bus_dc_prom_v - 8) * 0.72, 0), bus_dc_prom_v = v.bus_dc_prom_v - 8
    FROM #b3_V v JOIN #b3_bj b ON b.t = v.t AND b.toma_num = v.toma_num AND v.seg_marcha > 0;  -- solo CEROS en marcha (el bajon no para ni arranca nada: solo baja el minimo del bus)
    UPDATE #b3_V SET pot_prom_w = ROUND(1.732 * (volt_sal_prom_dv / 10.0) * (corr_prom_ca / 100.0) * fp, 0);
    UPDATE #b3_V SET pot_max_w = ROUND(pot_prom_w * 1.08, 0), energia_wh = ROUND(pot_prom_w * seg_marcha / 3600.0, 0);

    -- Contadores: inicial por toma + todo lo guardado antes de este dia + suma de las ventanas ENVIADAS de este dia (acumulado exacto)
    DROP TABLE IF EXISTS #b3_bef;
    SELECT toma_num, SUM(CAST(energia_wh AS BIGINT)) AS wh, SUM(CAST(seg_marcha AS BIGINT)) AS seg, SUM(CAST(arranques AS BIGINT)) AS arr
    INTO #b3_bef FROM dbo.LecturasInversor5min WHERE instante <= @t0 GROUP BY toma_num;
    ;WITH c AS (SELECT toma_num, k,
                       SUM(CASE WHEN enviada = 1 THEN CAST(energia_wh AS BIGINT) ELSE 0 END) OVER (PARTITION BY toma_num ORDER BY k ROWS UNBOUNDED PRECEDING) AS cw,
                       SUM(CASE WHEN enviada = 1 THEN CAST(seg_marcha AS BIGINT) ELSE 0 END) OVER (PARTITION BY toma_num ORDER BY k ROWS UNBOUNDED PRECEDING) AS cs,
                       SUM(CASE WHEN enviada = 1 THEN CAST(arranques AS BIGINT) ELSE 0 END) OVER (PARTITION BY toma_num ORDER BY k ROWS UNBOUNDED PRECEDING) AS ca
                FROM #b3_V)
    UPDATE v SET kwh_contador_dkwh = CAST(20000 + H(v.toma_num, 50) % 40000 + (ISNULL(b.wh, 0) + c.cw) / 100 AS INT),
                 horas_oper_contador = CAST(1500 + H(v.toma_num, 51) % 3000 + (ISNULL(b.seg, 0) + c.cs) / 3600 AS INT),
                 horas_vent_contador = CAST(1700 + H(v.toma_num, 52) % 3000 + (ISNULL(b.seg, 0) + c.cs) / 3600 AS INT),
                 arranques_contador = CAST(800 + H(v.toma_num, 53) % 800 + ISNULL(b.arr, 0) + c.ca AS INT)
    FROM #b3_V v JOIN c ON c.toma_num = v.toma_num AND c.k = v.k LEFT JOIN #b3_bef b ON b.toma_num = v.toma_num;
    CREATE UNIQUE CLUSTERED INDEX ix_V ON #b3_V (caja, k, toma_num);

    -- Salud del nodo
    DROP TABLE IF EXISTS #b3_NV;
    SELECT c.caja, k.k, x.kk,
        CAST(-(52 + H(c.nodo_num, 60) % 22) - H(c.nodo_num, x.kk, 61) % 9 + 4 AS INT) AS rssi_prom_dbm,
        CAST(-(52 + H(c.nodo_num, 60) % 22) - H(c.nodo_num, x.kk, 61) % 9 + 4 - 3 - H(c.nodo_num, x.kk, 62) % 8 AS INT) AS rssi_min_dbm,
        CAST(CASE WHEN H(c.nodo_num, x.kk, 63) % 3000 = 1 THEN 1 ELSE 0 END AS INT) AS reconexiones,
        CAST(8 + H(c.nodo_num, x.kk, 69) % 50 AS INT) AS seg_red,
        -- uptime desde el ultimo reinicio: el periodico (cada 14 dias, causa 3 = reinicio por software) o el de la vuelta de un
        -- corte de energia / falla del nodo (causa del hueco: 1 POWERON, 9 BROWNOUT, 4 PANIC, 7 WDT), el que sea mas reciente
        CAST((x.kk - rs.kr) * 300 + 5 AS INT) AS uptime_s,
        CAST(CASE WHEN x.kk = rs.kr AND rs.ch IS NULL THEN 3 WHEN x.kk = rs.kr + 1 AND rs.ch IS NOT NULL THEN rs.ch END AS INT) AS causa_reinicio,
        CAST(8 + H(c.nodo_num, x.kk, 64) % 30 AS INT) AS latencia_ms,
        CAST(160 + H(c.nodo_num, x.kk, 65) % 25 AS INT) AS heap_libre_kb,
        CAST(38 + H(c.nodo_num, x.kk, 66) % 10 AS INT) AS t_nodo_c,
        CAST(5000 + H(c.nodo_num, x.kk, 67) % 60 AS INT) AS v_alim_mv,
        CAST(CASE WHEN H(c.nodo_num, x.kk, 68) % 1500 = 1 THEN 1 + H(c.nodo_num, x.kk, 71) % 3 ELSE 0 END AS INT) AS modbus_errores
    INTO #b3_NV FROM #b3_cj c CROSS JOIN #b3_k k CROSS APPLY (SELECT DATEDIFF(MINUTE, '2000-01-01', DATEADD(MINUTE, 5 * k.k, @t0)) / 5 AS kk) x
    CROSS APPLY (SELECT x.kk - (x.kk + c.nodo_num * 37) % 4032 AS kp) p
    OUTER APPLY (SELECT TOP (1) DATEDIFF(MINUTE, '2000-01-01', h.fin) / 5 AS kh, h.causa FROM #b3_hu h
                 WHERE h.caja = c.caja AND h.causa IS NOT NULL AND DATEDIFF(MINUTE, '2000-01-01', h.fin) / 5 < x.kk ORDER BY h.fin DESC) hz
    CROSS APPLY (SELECT CASE WHEN hz.kh IS NOT NULL AND hz.kh >= p.kp THEN hz.kh ELSE p.kp END AS kr,
                        CASE WHEN hz.kh IS NOT NULL AND hz.kh >= p.kp THEN hz.causa END AS ch) rs
    WHERE k.k >= 1;
    CREATE UNIQUE CLUSTERED INDEX ix_NV ON #b3_NV (caja, k);

    DECLARE cn CURSOR LOCAL FAST_FORWARD FOR SELECT caja, nodo_num, disp, mac, ntomas FROM #b3_cj ORDER BY caja;
    OPEN cn; FETCH cn INTO @caja, @nn, @disp, @mac, @nto;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @esp = 288 - ISNULL((SELECT SUM(DATEDIFF(MINUTE, CASE WHEN h.ini > @t0 THEN h.ini ELSE @t0 END, CASE WHEN h.fin < @t1 THEN h.fin ELSE @t1 END) / 5)
                                 FROM #b3_hu h WHERE h.caja = @caja AND h.ini < @t1 AND h.fin > @t0), 0);
        SET @hay  = (SELECT COUNT(*) FROM dbo.LecturasNodo5min WHERE nodo_num = @nn AND instante > @t0 AND instante <= @t1);
        SET @hayi = (SELECT COUNT(*) FROM dbo.LecturasInversor5min l JOIN #b3_tm m ON m.toma_num = l.toma_num AND m.caja = @caja WHERE l.instante > @t0 AND l.instante <= @t1);
        IF @forzar = 0 AND @hay = @esp AND @hayi = @esp * @nto
        BEGIN FETCH cn INTO @caja, @nn, @disp, @mac, @nto; CONTINUE; END

        -- Si la sonda vuelve este dia (caso a), el lote se parte en dos: primero lo que acaba con la ventana sin sonda (nace el aviso), luego el resto
        SET @kcut = (SELECT MAX(DATEDIFF(MINUTE, @t0, s.fin) / 5) FROM #b3_sin s JOIN #b3_tm m ON m.toma_num = s.toma_num WHERE m.caja = @caja AND s.fin > @t0 AND s.fin <= @t1);
        SET @nch = CASE WHEN @kcut IS NULL THEN 1 ELSE 2 END; SET @c = 1;
        WHILE @c <= @nch
        BEGIN
        SELECT @klo = CASE WHEN @c = 1 THEN 1 ELSE @kcut + 1 END, @khi = CASE WHEN @nch = 1 THEN 288 WHEN @c = 1 THEN @kcut ELSE 288 END;
        SET @j = (
            SELECT CONVERT(VARCHAR(19), w.t, 126) AS instante,
                   -- red local caida: el nodo guardo las ventanas y las reenvio 12 min despues de volver la red
                   CONVERT(VARCHAR(19), DATEADD(SECOND, 1 + H(w.k, @nn, 60) % 6,
                       ISNULL((SELECT TOP (1) DATEADD(MINUTE, 12, rl.fin) FROM #b3_rl rl WHERE rl.caja = @caja AND w.t > rl.ini AND w.t <= rl.fin), w.t)), 126) AS recibido_en,
                   JSON_QUERY((SELECT n.rssi_prom_dbm, n.rssi_min_dbm, c.bssid, CASE c.bssid WHEN '02A0B1000001' THEN 1 ELSE 6 END AS canal, n.reconexiones, CASE WHEN n.reconexiones > 0 THEN n.seg_red ELSE 0 END AS seg_sin_red,
                                      n.causa_reinicio, n.uptime_s, 0 AS cola, n.modbus_errores, n.latencia_ms, n.heap_libre_kb, n.t_nodo_c, n.v_alim_mv
                               FROM #b3_NV n JOIN #b3_cj c ON c.caja = n.caja WHERE n.caja = @caja AND n.k = w.k FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)) AS nodo,
                   JSON_QUERY((SELECT v.toma_num, v.sonda_rom, v.seg_marcha, v.arranques, v.muestras, v.estado_bits, v.falla_bits, v.frec_ref_chz, v.frec_prom_chz, v.frec_min_chz,
                                      v.frec_max_chz, v.frec_cambios, v.corr_prom_ca, v.corr_min_ca, v.corr_max_ca, v.corr_desv_ca, v.corr_pico_arranque_ca,
                                      v.volt_sal_prom_dv, v.bus_dc_prom_v, v.bus_dc_min_v, v.pot_prom_w, v.pot_max_w, v.par_prom_dpct, v.sobrecarga_max_dpct, v.energia_wh,
                                      v.kwh_contador_dkwh, v.horas_oper_contador, v.horas_vent_contador, v.arranques_contador, v.t_disipador_max_c, v.falla_codigo,
                                      v.alarma_codigo, v.temp_motor_prom_dc, v.temp_motor_max_dc, v.anomalia_idx_m, 0 AS calidad
                               FROM #b3_V v WHERE v.caja = @caja AND v.k = w.k AND v.enviada = 1 ORDER BY v.toma_num FOR JSON PATH)) AS tomas
            FROM (SELECT k.k, DATEADD(MINUTE, 5 * k.k, @t0) AS t FROM #b3_k k WHERE k.k BETWEEN @klo AND @khi) w
            WHERE NOT EXISTS (SELECT 1 FROM #b3_hu h WHERE h.caja = @caja AND w.t > h.ini AND w.t <= h.fin)
            ORDER BY w.k FOR JSON PATH);
        DELETE #b3_res;
        INSERT #b3_res EXEC dbo.sp_vx_captura_lote_recibir @dispositivo_codigo = @disp, @lecturas = @j, @provenance = 'SIMULADA', @nodo_mac = @mac;
        SELECT @lotes += 1, @vn += ventanas_nodo, @ev += eventos, @nu += nuevas, @om += omitidas FROM #b3_res;
        SET @c += 1;
        END
        FETCH cn INTO @caja, @nn, @disp, @mac, @nto;
    END
    CLOSE cn; DEALLOCATE cn;

    -- PIEZAS (variable PIEZAS de los CEROS, Mediciones SIMULADA): piezas de la ventana = capacidad de la linea (pz/min) x 5 min x rendimiento 0,85 x marcha / CEROS de la caja.
    -- Un CERO doble (dos tomas) cuenta una vez. Es la unica insercion directa del generador: los CEROS del modelo de nodo por caja no tienen dispositivo propio para la captura formato A.
    INSERT dbo.Mediciones (variable_id, equipo_id, motor_id, sensor_id, registro_id, valor, unidad, event_time, received_time, provenance)
    SELECT vp.variable_id, q.equipo_id, NULL, NULL, NULL, q.pz, vp.unidad, q.t, DATEADD(SECOND, 3, q.t), 'SIMULADA'
    FROM (SELECT m.equipo_id, v.t, CAST(ROUND(MAX(cp.piezas_min) * 5 * 0.85 * (MAX(v.seg_marcha) / 300.0) / NULLIF(MAX(nc.n), 0), 0) AS DECIMAL(18, 6)) AS pz
          FROM #b3_V v JOIN #b3_tm m ON m.toma_num = v.toma_num
          CROSS APPLY (SELECT TOP (1) c.piezas_min FROM dbo.CapacidadLineaFormato c WHERE c.linea_id = m.linea_id AND c.vigente_desde <= CAST(@dia AS DATE) ORDER BY c.vigente_desde DESC) cp
          CROSS APPLY (SELECT COUNT(DISTINCT m2.equipo_id) AS n FROM #b3_tm m2 WHERE m2.caja = m.caja) nc
          WHERE v.enviada = 1 AND v.seg_marcha > 0 AND m.equipo_id IS NOT NULL GROUP BY m.equipo_id, v.t) q
    CROSS JOIN (SELECT variable_id, unidad FROM dbo.Variables WHERE codigo = 'PIEZAS') vp
    WHERE q.pz > 0 AND NOT EXISTS (SELECT 1 FROM dbo.Mediciones x WHERE x.equipo_id = q.equipo_id AND x.variable_id = vp.variable_id AND x.event_time = q.t);

    -- Sesiones de marcha del dia (con 2 h de solape hacia atras para cerrar/continuar la sesion abierta)
    DELETE #b3_ses;
    INSERT #b3_ses EXEC dbo.sp_vx_sesiones_revisar @desde = @t0, @hasta = @t1;
    DECLARE @s NVARCHAR(200) = (SELECT 'ses nuevas=' + CAST(nuevas AS VARCHAR(9)) + ' act=' + CAST(actualizadas AS VARCHAR(9)) + ' cerr=' + CAST(cerradas AS VARCHAR(9)) + ' abiertas=' + CAST(abiertas AS VARCHAR(9)) FROM #b3_ses);
    PRINT CONVERT(VARCHAR(10), @dia) + ' lotes=' + CAST(@lotes AS VARCHAR(4)) + ' ventanas_nodo=' + CAST(@vn AS VARCHAR(9)) + ' lecturas_toma=' + CAST(@nu AS VARCHAR(9))
        + ' eventos=' + CAST(@ev AS VARCHAR(9)) + ' omitidas=' + CAST(@om AS VARCHAR(9)) + ' ' + ISNULL(@s, '') + ' seg=' + CAST(DATEDIFF(SECOND, @ini, SYSDATETIME()) AS VARCHAR(9));
    SET @dia = DATEADD(DAY, 1, @dia);
END
PRINT 'lecturas y sesiones listas';
SQL
cat > catalogo_b3.sql <<'SQL'
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @a UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin');
DECLARE @mot NVARCHAR(300) = N'Minado S3 bloque 3: valor de registro del GA500 Technical Reference SIEPC71061752B (tabla 6.14 fallas 0080, tabla 6.15 alarmas 007F)';
-- codigos de falla (existen sin valor_registro) y alarmas nuevas; sin valor_registro el procedimiento de captura no enlaza el codigo
EXEC dbo.sp_vx_codigo_falla_guardar @actor_id = @a, @marca = N'Yaskawa', @modelo = N'GA500', @sigla = 'oC',  @valor_registro = 7,  @motivo = @mot;
EXEC dbo.sp_vx_codigo_falla_guardar @actor_id = @a, @marca = N'Yaskawa', @modelo = N'GA500', @sigla = 'oH1', @valor_registro = 10, @motivo = @mot;
EXEC dbo.sp_vx_codigo_falla_guardar @actor_id = @a, @marca = N'Yaskawa', @modelo = N'GA500', @sigla = 'oL1', @valor_registro = 11, @motivo = @mot;
EXEC dbo.sp_vx_codigo_falla_guardar @actor_id = @a, @marca = N'Yaskawa', @modelo = N'GA500', @sigla = 'oH2', @descripcion = N'Alarma de sobretemperatura externa', @grupo = 'TERMICA', @es_alarma = 1, @valor_registro = 4, @motivo = @mot;
EXEC dbo.sp_vx_codigo_falla_guardar @actor_id = @a, @marca = N'Yaskawa', @modelo = N'GA500', @sigla = 'CALL', @descripcion = N'Alarma de comunicacion Modbus', @grupo = 'COMUNICACION', @es_alarma = 1, @valor_registro = 22, @motivo = @mot;
-- puntos de acceso Wi-Fi: los de V017 (AP-1 lado MECANICO: L1, L2, L6; AP-2 lado OPUESTO: L3, L4, L5) reciben un BSSID de demo
-- (direcciones administradas localmente 02:..., supuesto de demo, decision del usuario 07/12); el real lo informara el nodo
DECLARE @pc VARCHAR(20) = (SELECT TOP (1) pl.codigo FROM dbo.PuntosAcceso p JOIN dbo.Plantas pl ON pl.planta_id = p.planta_id WHERE p.nombre = 'AP-1');
IF @pc IS NULL OR (SELECT COUNT(*) FROM dbo.PuntosAcceso WHERE nombre IN ('AP-1', 'AP-2') AND lado_valor_id IS NOT NULL) <> 2
    THROW 50004, N'Faltan los puntos de acceso AP-1 y AP-2 con su lado (V017).', 1;
DECLARE @mota NVARCHAR(300) = N'Minado S3 bloque 3: BSSID de demo (supuesto), un punto de acceso por lado de planta';
EXEC dbo.sp_vx_punto_acceso_guardar @actor_id = @a, @nombre = 'AP-1', @planta_codigo = @pc, @bssid = '02A0B1000001', @motivo = @mota;
EXEC dbo.sp_vx_punto_acceso_guardar @actor_id = @a, @nombre = 'AP-2', @planta_codigo = @pc, @bssid = '02A0B1000002', @motivo = @mota;
-- umbral de sobrecarga termica del modelo (sin umbral no hay eventos SOBRECARGA)
DECLARE @mid SMALLINT = (SELECT modelo_inversor_id FROM dbo.ModelosInversor WHERE marca = N'Yaskawa' AND modelo = N'GA500');
IF @mid IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.UmbralesInversor u JOIN dbo.Variables v ON v.variable_id = u.variable_id WHERE v.codigo = 'SOBRECARGA_TERMICA' AND u.ambito = 'MODELO' AND u.modelo_inversor_id = @mid)
    EXEC dbo.sp_vx_umbral_inversor_guardar @ambito = 'MODELO', @variable_codigo = 'SOBRECARGA_TERMICA', @modelo_inversor_id = @mid, @umbral_max = 100, @habilitado = 1,
         @motivo = N'Minado S3 bloque 3: umbral de sobrecarga termica 100 % (disparo oL1, GA500)', @usuario_id = @a, @vigente_desde = '2026-01-01';
DECLARE @nco INT = (SELECT COUNT(*) FROM dbo.CodigosFallaInversor WHERE valor_registro IS NOT NULL);
PRINT 'catalogo: ' + CAST(@nco AS VARCHAR(5)) + ' codigos con valor_registro';
SQL
armar minado_b3.src.sql minado_b3.sql

cat > motivos_b3.src.sql <<'SQL'
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @seed INT = 20260701, @a UNIQUEIDENTIFIER = 'A3B10000-0000-4000-8000-000000000001';
DECLARE @d DATETIME2(0) = DATEADD(HOUR, 5, CAST(CAST('$(DESDE)' AS DATE) AS DATETIME2(0))), @h DATETIME2(0) = DATEADD(HOUR, 5, CAST(CAST('$(HASTA)' AS DATE) AS DATETIME2(0)));
DECLARE @id BIGINT, @hh INT, @m VARCHAR(30), @o VARCHAR(16), @n INT = 0, @r INT;
SELECT codigo, ROW_NUMBER() OVER (ORDER BY orden, codigo) AS rn INTO #b3_mv FROM dbo.CatalogosValores WHERE catalogo = 'MOTIVO_OPERARIO' AND activo = 1;
DECLARE @nmo INT = (SELECT COUNT(*) FROM #b3_mv);
IF @nmo = 0 THROW 50003, N'El catalogo MOTIVO_OPERARIO no tiene valores activos.', 1;
DECLARE ce CURSOR LOCAL FAST_FORWARD FOR
    -- Motivo = supuesto de demo (decision 28): ~60 % de los cambios, al azar del catalogo MOTIVO_OPERARIO, sin relacion con lotes ni tiempos.
    SELECT evento_id, h FROM (SELECT e.evento_id, H(e.evento_id, 70) AS h
        FROM dbo.EventosInversor e
        WHERE e.tipo = 'CAMBIO_FRECUENCIA' AND e.instante > @d AND e.instante <= @h AND e.motivo_valor_id IS NULL) q WHERE h % 100 < 60 ORDER BY evento_id;
OPEN ce; FETCH ce INTO @id, @hh;
WHILE @@FETCH_STATUS = 0
BEGIN
    -- uniforme entre los valores activos del catalogo (ampliable por el administrador); origen DESCONOCIDO (decision 45)
    SET @r = (@hh / 100) % @nmo;
    SET @m = (SELECT codigo FROM #b3_mv WHERE rn = @r + 1);
    SET @o = 'DESCONOCIDO';
    CREATE TABLE #x (evento_id BIGINT, tipo VARCHAR(30), motivo VARCHAR(30), origen_frecuencia VARCHAR(16));
    INSERT #x EXEC dbo.sp_vx_evento_inversor_clasificar @evento_id = @id, @motivo_codigo = @m, @usuario_id = @a, @origen_frecuencia = @o;
    DROP TABLE #x; SET @n += 1;
    FETCH ce INTO @id, @hh;
END
CLOSE ce; DEALLOCATE ce;
PRINT 'motivos clasificados ahora=' + CAST(@n AS VARCHAR(9));
SQL
armar motivos_b3.src.sql motivos_b3.sql

echo "== $(date -u +%FT%TZ) catalogo (codigos de falla/alarma y umbral de sobrecarga, por procedimientos)"
Q -d $DB -h -1 -s"|" -i catalogo_b3.sql | grep -v -E '^\s*$' | cut -c1-200
RC=${PIPESTATUS[0]}
[ "$RC" != "0" ] && { echo "FALLO en el catalogo (ver arriba)"; exit 1; }
echo "== $(date -u +%FT%TZ) lecturas"
Q -d $DB -h -1 -s"|" -v DESDE=$DESDE HASTA=$HASTA FORZAR=$FORZAR -i minado_b3.sql | grep -v -E '^\s*$'
RC=${PIPESTATUS[0]}
echo "== $(date -u +%FT%TZ) fin lecturas RC=$RC"
[ "$RC" != "0" ] && { echo "FALLO en las lecturas (ver arriba)"; exit 1; }

echo "== $(date -u +%FT%TZ) motivos"
Q -d $DB -h -1 -s"|" -v DESDE=$DESDE HASTA=$HASTA -i motivos_b3.sql | grep -v -E '^\s*$'
RC=${PIPESTATUS[0]}
[ "$RC" != "0" ] && { echo "FALLO en los motivos (ver arriba)"; exit 1; }

echo "-- tamano DESPUES"; Q -d $DB -h -1 -i tam.sql

# Sin verificacion aqui: verificar_S3_bloque3.sql lo corre otro agente, no el minero (regla de separacion, 08/12).
echo "== $(date -u +%FT%TZ) fin minado (la verificacion se corre aparte)"

if [ "${IDEMP:-0}" = "1" ]; then
  A=$(Q -d $DB -h -1 -i tam.sql | sed -n 2p)
  echo "== idempotencia: se reenvia el rango forzando (sin comprobacion previa)"
  Q -d $DB -h -1 -s"|" -v DESDE=$DESDE HASTA=$HASTA FORZAR=1 -i minado_b3.sql | grep -v -E '^\s*$' | tail -3
  B=$(Q -d $DB -h -1 -i tam.sql | sed -n 2p)
  [ "$A" = "$B" ] && echo "OK idempotencia: $B" || echo "FALLO idempotencia: antes [$A] despues [$B]"
fi
