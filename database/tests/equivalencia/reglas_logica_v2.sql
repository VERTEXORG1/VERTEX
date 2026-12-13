-- reglas_logica_v2.sql (esquema NUEVO v2, VERTEX_V2). Mismas reglas que reglas_logica.sql sobre las tablas v2 de los dominios YA migrados.
-- Solo lee; escribe unicamente en #temporales. Reglas de dominios del dia 3 (Produccion/Mantenimiento/Energia/Retencion): marcadas
-- "DIA3" y saltadas con IF OBJECT_ID (cuando exista la tabla v2 se evaluan sin tocar este guion).
-- Horas UTC. R05 agrupa por mes calendario UTC en ambos lados (ResumenDiarioEquipo es por dia UTC); el mes de produccion (corte 05:00 UTC, V034) aplica a las reglas de dia 3.
-- Correr: sqlcmd -S localhost -E -d VERTEX_V2 -I -W -s"|" -f 65001 -i reglas_logica_v2.sql
SET NOCOUNT ON;
IF DB_NAME() NOT IN ('VERTEX_V2') BEGIN RAISERROR('Base no permitida (solo VERTEX_V2).',16,1); SET NOEXEC ON; END
GO
IF OBJECT_ID('tempdb..#v') IS NOT NULL DROP TABLE #v;
IF OBJECT_ID('tempdb..#reglas') IS NOT NULL DROP TABLE #reglas;
IF OBJECT_ID('tempdb..#lec') IS NOT NULL DROP TABLE #lec;
CREATE TABLE #v (regla varchar(40) NOT NULL, clave nvarchar(300) NULL, valor nvarchar(200) NULL);
CREATE TABLE #reglas (regla varchar(40) PRIMARY KEY, dia3 bit NOT NULL DEFAULT 0, descripcion nvarchar(300));
INSERT #reglas(regla,descripcion) VALUES
 ('R01_minutos_dia','Minutos por estado por equipo y dia UTC (BloquesEstado clase T) no pasan de 1440; tramo con fin < inicio; en ResumenDiarioEquipo min_encendido+apagado+evento+sin_datos suman 1440 (min_mantenimiento es informativo)'),
 ('R02_negativos','kWh, horas, seg, piezas, m2 o duraciones negativas en las tablas v2 migradas (parte Produccion/Mantenimiento: dia 3)'),
 ('R03_fuera_de_mes','DIA3: fechas de ProduccionLoteMes/ProduccionLoteEquipo/ResumenMensualEquipo dentro de su mes (corte 05:00 UTC)'),
 ('R04a_equipo_dos_tomas','Equipo en dos inversores a la vez repitiendo inversor, motor o funcion de motor, o sin motor (MovimientosEquipo); el CERO doble bomba+agitador es valido'),
 ('R04b_equipo_dos_motores','Equipo con dos motores de la misma funcion a la vez (AsignacionesEquipo objeto motor)'),
 ('R04c_equipo_dos_sondas','Equipo con dos sondas de la misma funcion a la vez (AsignacionesEquipo objeto sonda)'),
 ('R05_horas_enc_vs_lecturas','Horas en marcha del mes (ResumenDiarioEquipo) > horas cubiertas por lecturas 5 min (ventanas x 5/60), tolerancia 0,1 h; o ventana con seg_marcha > 300'),
 ('R06a_kwh_lote_total','DIA3: ProduccionLoteMes.kwh_total = suma de kWh por equipo del lote (solo meses cerrados)'),
 ('R06b_kwh_lote_ceros','DIA3: ProduccionLoteMes.kwh = suma de kWh de los equipos CERO-* del lote (solo meses cerrados)'),
 ('R07a_m2_lote_vs_corridas','DIA3: m2 del lote = suma de m2 de sus corridas (tolerancia 0,10; omite lotes con mes abierto)'),
 ('R07b_m2_cierre_vs_corridas','DIA3: m2 censado del cierre vigente = suma de m2 de sus corridas');
-- dia 3: se marcan solo si falta la tabla v2 de produccion (cuando migre, se quita la marca y se escriben las consultas aqui)
IF OBJECT_ID('v2.ProduccionLoteMes') IS NULL UPDATE #reglas SET dia3=1 WHERE regla IN ('R03_fuera_de_mes','R06a_kwh_lote_total','R06b_kwh_lote_ceros','R07a_m2_lote_vs_corridas','R07b_m2_cierre_vs_corridas');

-- ---------- R01
DECLARE @d0 date=(SELECT CAST(MIN(inicio) AS date) FROM v2.BloquesEstado WHERE clase='T'), @d1 date=(SELECT CAST(MAX(COALESCE(fin,inicio)) AS date) FROM v2.BloquesEstado WHERE clase='T');
;WITH dias AS (SELECT @d0 AS dia UNION ALL SELECT DATEADD(DAY,1,dia) FROM dias WHERE dia<@d1),
x AS (
  SELECT t.equipo_num, d.dia,
         DATEDIFF(MINUTE,
           CASE WHEN t.inicio>CAST(d.dia AS datetime2) THEN t.inicio ELSE CAST(d.dia AS datetime2) END,
           CASE WHEN COALESCE(t.fin,t.inicio)<DATEADD(DAY,1,CAST(d.dia AS datetime2)) THEN COALESCE(t.fin,t.inicio) ELSE DATEADD(DAY,1,CAST(d.dia AS datetime2)) END) AS min
  FROM v2.BloquesEstado t JOIN dias d ON t.clase='T' AND t.inicio<DATEADD(DAY,1,CAST(d.dia AS datetime2)) AND COALESCE(t.fin,t.inicio)>CAST(d.dia AS datetime2))
INSERT #v SELECT 'R01_minutos_dia', e.codigo+' '+CONVERT(char(10),x.dia,23), 'suma_min='+CAST(SUM(x.min) AS varchar(20))
FROM x JOIN v2.Equipos e ON e.equipo_num=x.equipo_num GROUP BY e.codigo, x.dia HAVING SUM(x.min)>1440
OPTION (MAXRECURSION 0);
INSERT #v SELECT 'R01_minutos_dia', e.codigo+' tramo '+CONVERT(varchar(19),t.inicio,120), 'fin<inicio'
FROM v2.BloquesEstado t JOIN v2.Equipos e ON e.equipo_num=t.equipo_num WHERE t.clase='T' AND t.fin<t.inicio;
INSERT #v SELECT 'R01_minutos_dia', e.codigo+' resumen '+CONVERT(char(10),r.fecha,23), 'min_total='+CAST(r.min_encendido+r.min_apagado+r.min_evento+r.min_sin_datos AS varchar(10))
FROM v2.ResumenDiarioEquipo r JOIN v2.Equipos e ON e.equipo_num=r.equipo_num
WHERE r.min_encendido+r.min_apagado+r.min_evento+r.min_sin_datos<>1440;  -- min_mantenimiento es informativo (se solapa con los estados, V075)

-- ---------- R02 (lo de Produccion/Mantenimiento/Energia: dia 3)
INSERT #v SELECT 'R02_negativos', 'ResumenDiarioEquipo eq='+CAST(equipo_num AS varchar(8))+' '+CONVERT(char(10),fecha,23), 'kwh='+COALESCE(CAST(kwh AS varchar(30)),'-')+' seg='+CAST(seg_marcha AS varchar(20))
 FROM v2.ResumenDiarioEquipo WHERE kwh<0 OR seg_marcha<0 OR arranques<0 OR min_encendido<0 OR min_apagado<0 OR min_evento<0 OR min_mantenimiento<0 OR min_sin_datos<0;
INSERT #v SELECT 'R02_negativos', 'ResumenDiarioCaja caja='+CAST(caja_num AS varchar(8))+' '+CONVERT(char(10),fecha,23), 'piezas/m2/seg negativos'
 FROM v2.ResumenDiarioCaja WHERE piezas<0 OR m2<0 OR perdida<0 OR obstruido_s<0 OR seg_sin_red<0 OR reconexiones<0;
INSERT #v SELECT 'R02_negativos', 'SesionesMarcha '+CAST(sesion_id AS varchar(20)), 'seg/kwh/arranques negativos o fin<inicio'
 FROM v2.SesionesMarcha WHERE seg_marcha<0 OR kwh<0 OR arranques<0 OR fin<inicio;
INSERT #v SELECT 'R02_negativos', 'Paros '+CAST(paro_id AS varchar(20)), 'fin<inicio' FROM v2.Paros WHERE fin<inicio;
INSERT #v SELECT 'R02_negativos', 'Eventos '+CAST(evento_id AS varchar(20)), 'fin<instante' FROM v2.Eventos WHERE fin<instante;
INSERT #v SELECT 'R02_negativos', 'LecturasMedidorEnergia fila', 'kwh negativo' FROM v2.LecturasMedidorEnergia WHERE 1=0; -- (sin columna comparable: se deja el hueco explicito)
-- DIA 3: ProduccionLoteEquipo/ProduccionLoteMes/ProduccionTramoM2/ResumenMensualEquipo/Intervenciones* negativos
IF OBJECT_ID('v2.ProduccionLoteMes') IS NOT NULL RAISERROR('R02 dia 3: agregar las consultas de Produccion/Mantenimiento (tablas v2 ya existen).',16,1);

-- ---------- R04 (llaves nuevas: inversor_num, motor_id, funcion por v2.Motores)
INSERT #v SELECT 'R04a_equipo_dos_tomas', e.codigo+' inv'+CAST(a.inversor_num AS varchar(6))+' vs inv'+CAST(b.inversor_num AS varchar(6)),
  'solape desde '+CONVERT(varchar(19),CASE WHEN a.desde>b.desde THEN a.desde ELSE b.desde END,120)
FROM v2.MovimientosEquipo a JOIN v2.MovimientosEquipo b ON b.equipo_num=a.equipo_num AND b.movimiento_num>a.movimiento_num
 AND a.inversor_num IS NOT NULL AND b.inversor_num IS NOT NULL
 AND a.desde<COALESCE(b.hasta,'9999-12-31') AND b.desde<COALESCE(a.hasta,'9999-12-31')
JOIN v2.Equipos e ON e.equipo_num=a.equipo_num
LEFT JOIN v2.Motores ma ON ma.motor_id=a.motor_id LEFT JOIN v2.Motores mb ON mb.motor_id=b.motor_id
WHERE a.inversor_num=b.inversor_num OR a.motor_id IS NULL OR b.motor_id IS NULL OR a.motor_id=b.motor_id
   OR COALESCE(ma.funcion_motor_id,-1)=COALESCE(mb.funcion_motor_id,-2);
INSERT #v SELECT 'R04b_equipo_dos_motores', e.codigo+' funcion='+COALESCE(CAST(a.funcion_motor_id AS varchar(6)),'-'), 'solape desde '+CONVERT(varchar(19),CASE WHEN a.desde>b.desde THEN a.desde ELSE b.desde END,120)
FROM v2.AsignacionesEquipo a JOIN v2.AsignacionesEquipo b ON b.equipo_num=a.equipo_num AND b.asignacion_num>a.asignacion_num AND a.objeto='motor' AND b.objeto='motor'
 AND COALESCE(b.funcion_motor_id,0)=COALESCE(a.funcion_motor_id,0) AND a.desde<COALESCE(b.hasta,'9999-12-31') AND b.desde<COALESCE(a.hasta,'9999-12-31')
JOIN v2.Equipos e ON e.equipo_num=a.equipo_num;
INSERT #v SELECT 'R04c_equipo_dos_sondas', e.codigo+' funcion='+COALESCE(CAST(a.funcion_motor_id AS varchar(6)),'-'), 'solape desde '+CONVERT(varchar(19),CASE WHEN a.desde>b.desde THEN a.desde ELSE b.desde END,120)
FROM v2.AsignacionesEquipo a JOIN v2.AsignacionesEquipo b ON b.equipo_num=a.equipo_num AND b.asignacion_num>a.asignacion_num AND a.objeto='sonda' AND b.objeto='sonda'
 AND COALESCE(b.funcion_motor_id,0)=COALESCE(a.funcion_motor_id,0) AND a.desde<COALESCE(b.hasta,'9999-12-31') AND b.desde<COALESCE(a.hasta,'9999-12-31')
JOIN v2.Equipos e ON e.equipo_num=a.equipo_num;

-- ---------- Barrido unico de v2.LecturasInversor5min (~4 M filas)
SELECT l.equipo_num, DATEFROMPARTS(YEAR(l.instante),MONTH(l.instante),1) AS mes,
       COUNT(*) AS ventanas, SUM(CASE WHEN l.seg_marcha>300 THEN 1 ELSE 0 END) AS seg_altos, SUM(CASE WHEN l.energia_wh<0 THEN 1 ELSE 0 END) AS energia_neg
INTO #lec FROM v2.LecturasInversor5min l WHERE l.equipo_num IS NOT NULL
GROUP BY l.equipo_num, DATEFROMPARTS(YEAR(l.instante),MONTH(l.instante),1);
INSERT #v SELECT 'R02_negativos', 'LecturasInversor5min eq='+CAST(equipo_num AS varchar(8))+' '+CONVERT(char(7),mes,23), 'ventanas con energia_wh<0: '+CAST(energia_neg AS varchar(12)) FROM #lec WHERE energia_neg>0;
;WITH r AS (SELECT equipo_num, DATEFROMPARTS(YEAR(fecha),MONTH(fecha),1) mes, SUM(seg_marcha)/3600.0 horas FROM v2.ResumenDiarioEquipo GROUP BY equipo_num, DATEFROMPARTS(YEAR(fecha),MONTH(fecha),1))
INSERT #v SELECT 'R05_horas_enc_vs_lecturas', COALESCE(e.codigo,'eq='+CAST(r.equipo_num AS varchar(8)))+' '+CONVERT(char(7),r.mes,23),
  'horas_marcha='+CAST(CAST(r.horas AS decimal(18,2)) AS varchar(20))+' horas_lecturas='+CAST(CAST(COALESCE(g.ventanas,0)*5/60.0 AS decimal(18,2)) AS varchar(20))
FROM r LEFT JOIN #lec g ON g.equipo_num=r.equipo_num AND g.mes=r.mes LEFT JOIN v2.Equipos e ON e.equipo_num=r.equipo_num
WHERE r.horas > COALESCE(g.ventanas,0)*5/60.0 + 0.1;
INSERT #v SELECT 'R05_horas_enc_vs_lecturas', COALESCE(e.codigo,'eq='+CAST(g.equipo_num AS varchar(8)))+' '+CONVERT(char(7),g.mes,23), 'ventanas con seg_marcha>300: '+CAST(g.seg_altos AS varchar(12))
FROM #lec g LEFT JOIN v2.Equipos e ON e.equipo_num=g.equipo_num WHERE g.seg_altos>0;

-- ---------- Resultado
SELECT regla, clave, valor FROM (SELECT *, ROW_NUMBER() OVER (PARTITION BY regla ORDER BY clave) rn FROM #v) q WHERE rn<=50 ORDER BY regla, clave;
SELECT r.regla, COUNT(v.regla) AS violaciones, CASE WHEN r.dia3=1 THEN 'DIA3' WHEN COUNT(v.regla)=0 THEN 'OK' ELSE 'FALLO' END AS resultado, r.descripcion
FROM #reglas r LEFT JOIN #v v ON v.regla=r.regla GROUP BY r.regla, r.dia3, r.descripcion ORDER BY r.regla;
DROP TABLE #v; DROP TABLE #reglas; DROP TABLE #lec;
SET NOEXEC OFF;
