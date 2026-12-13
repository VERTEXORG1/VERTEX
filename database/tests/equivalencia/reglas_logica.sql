-- reglas_logica.sql (esquema ACTUAL, VERTEX_PRUEBA). Solo lee tablas del sistema; escribe unicamente en #temporales.
-- Cada regla guarda sus filas violadoras en #v; al final: detalle (hasta 50 filas por regla) y resumen (regla, violaciones, OK/FALLO).
-- Horas en UTC. Mes de produccion = mes de (instante - 5 h) (corte 05:00 UTC, V034).
-- Version VERTEX_V2: mismas reglas con las tablas nuevas (se escribira por dominio).
SET NOCOUNT ON;
IF DB_NAME() NOT IN ('VERTEX_PRUEBA','VERTEX_V2') BEGIN RAISERROR('Base no permitida (solo VERTEX_PRUEBA o VERTEX_V2).',16,1); SET NOEXEC ON; END
GO
IF OBJECT_ID('tempdb..#v') IS NOT NULL DROP TABLE #v;
IF OBJECT_ID('tempdb..#reglas') IS NOT NULL DROP TABLE #reglas;
IF OBJECT_ID('tempdb..#lec') IS NOT NULL DROP TABLE #lec;
CREATE TABLE #v (regla varchar(40) NOT NULL, clave nvarchar(300) NULL, valor nvarchar(200) NULL);
CREATE TABLE #reglas (regla varchar(40) PRIMARY KEY, descripcion nvarchar(300));
INSERT #reglas VALUES
 ('R01_minutos_dia','Minutos por estado por equipo y dia UTC no pueden pasar de 1440 (estados + sin_datos = 1440 por construccion; la violacion es solape de tramos o tramo con fin < inicio)'),
 ('R02_negativos','kWh, costo, horas, m2, cantidades o duraciones negativas'),
 ('R03_fuera_de_mes','Registro con fecha fuera de su mes asignado (corte 05:00 UTC)'),
 ('R04a_equipo_dos_tomas','Equipo en dos tomas a la vez repitiendo toma, inversor, motor o funcion de motor (el CERO doble bomba+agitador en dos inversores es valido)'),
 ('R04b_equipo_dos_motores','Equipo con dos motores de la misma funcion a la vez (EquipoMotorHistorial superpuesto)'),
 ('R04c_equipo_dos_sondas','Equipo con dos sondas de la misma funcion a la vez (AsignacionSondaCero superpuesta)'),
 ('R05_horas_enc_vs_lecturas','Horas en marcha del mes > horas cubiertas por lecturas 5 min (ventanas x 5/60), tolerancia 0,1 h; o ventana con seg_marcha > 300'),
 ('R06a_kwh_lote_total','ProduccionLoteMes.kwh_total <> suma de kWh por equipo del lote (tolerancia 0,01; solo meses cerrados)'),
 ('R06b_kwh_lote_ceros','ProduccionLoteMes.kwh <> suma de kWh de los equipos CERO-* del lote (tolerancia 0,01; solo meses cerrados)'),
 ('R07a_m2_lote_vs_corridas','m2 del lote (suma de meses) <> suma de m2 de sus corridas/tramos (tolerancia 0,10 m2); omite lotes con m2 NULL o con mes abierto'),
 ('R07b_m2_cierre_vs_corridas','m2 censado del cierre vigente (ultima version) <> suma de m2 de sus corridas');

-- ---------- R01: solape de tramos / fin<inicio
DECLARE @d0 date=(SELECT CAST(MIN(inicio) AS date) FROM EstadoTramos), @d1 date=(SELECT CAST(MAX(COALESCE(fin,inicio)) AS date) FROM EstadoTramos);
;WITH dias AS (SELECT @d0 AS dia UNION ALL SELECT DATEADD(DAY,1,dia) FROM dias WHERE dia<@d1),
x AS (
  SELECT t.equipo_id, d.dia,
         DATEDIFF(MINUTE,
           CASE WHEN t.inicio>CAST(d.dia AS datetime2) THEN t.inicio ELSE CAST(d.dia AS datetime2) END,
           CASE WHEN COALESCE(t.fin,t.inicio)<DATEADD(DAY,1,CAST(d.dia AS datetime2)) THEN COALESCE(t.fin,t.inicio) ELSE DATEADD(DAY,1,CAST(d.dia AS datetime2)) END) AS min
  FROM EstadoTramos t JOIN dias d ON t.inicio<DATEADD(DAY,1,CAST(d.dia AS datetime2)) AND COALESCE(t.fin,t.inicio)>CAST(d.dia AS datetime2))
INSERT #v SELECT 'R01_minutos_dia', e.codigo+' '+CONVERT(char(10),x.dia,23), 'suma_min='+CAST(SUM(x.min) AS varchar(20))
FROM x JOIN Equipos e ON e.equipo_id=x.equipo_id GROUP BY e.codigo, x.dia HAVING SUM(x.min)>1440
OPTION (MAXRECURSION 0);
INSERT #v SELECT 'R01_minutos_dia', e.codigo+' tramo '+CONVERT(varchar(19),t.inicio,120), 'fin<inicio'
FROM EstadoTramos t JOIN Equipos e ON e.equipo_id=t.equipo_id WHERE t.fin<t.inicio;

-- ---------- R02: negativos
INSERT #v SELECT 'R02_negativos', 'ProduccionLoteEquipo '+CAST(lote_id AS varchar(12))+' '+CONVERT(char(7),mes,23)+' eq='+CAST(equipo_num AS varchar(8)), 'kwh='+CAST(kwh AS varchar(30))+' seg='+CAST(seg_marcha AS varchar(20))
 FROM ProduccionLoteEquipo WHERE kwh<0 OR seg_marcha<0 OR arranques<0;
INSERT #v SELECT 'R02_negativos', 'ProduccionLoteMes '+CAST(lote_id AS varchar(12))+' '+CONVERT(char(7),mes,23), 'kwh='+COALESCE(CAST(kwh AS varchar(30)),'-')+' costo='+COALESCE(CAST(costo_energia AS varchar(30)),'-')+' horas='+COALESCE(CAST(horas AS varchar(30)),'-')+' m2='+COALESCE(CAST(m2 AS varchar(30)),'-')
 FROM ProduccionLoteMes WHERE kwh<0 OR kwh_total<0 OR costo_energia<0 OR horas<0 OR m2<0 OR piezas<0 OR horas_marcha_ceros<0;
INSERT #v SELECT 'R02_negativos', 'ProduccionTramoM2 tramo='+CAST(tramo_id AS varchar(12)), 'm2 negativo'
 FROM ProduccionTramoM2 WHERE m2_primera<0 OR m2_segunda<0 OR m2_rotura<0 OR m2_tercera<0;
INSERT #v SELECT 'R02_negativos', 'ResumenMensualEquipo eq='+CAST(equipo_num AS varchar(8))+' '+CONVERT(char(7),mes,23), 'kwh='+CAST(kwh AS varchar(30))+' horas='+CAST(horas_marcha AS varchar(30))
 FROM ResumenMensualEquipo WHERE kwh<0 OR horas_marcha<0 OR seg_marcha<0 OR horas_hombre<0 OR repuestos_cant<0 OR min_paro_planificado<0 OR min_paro_no_planificado<0;
INSERT #v SELECT 'R02_negativos', 'ProduccionLoteCierre lote='+CAST(lote_id AS varchar(12))+' v'+CAST(version AS varchar(4)), 'm2/kwh/horas negativos'
 FROM ProduccionLoteCierre WHERE kwh_ceros<0 OR horas_marcha_ceros<0 OR m2_censado_primera<0 OR m2_censado_segunda<0 OR m2_censado_tercera<0 OR m2_censado_rotura<0 OR m2_digitado_primera<0 OR m2_digitado_segunda<0 OR m2_digitado_tercera<0 OR m2_digitado_rotura<0;
INSERT #v SELECT 'R02_negativos', 'IntervencionPersonal '+CAST(intervencion_id AS varchar(40)), 'horas='+CAST(horas AS varchar(20)) FROM IntervencionPersonal WHERE horas<0;
INSERT #v SELECT 'R02_negativos', 'IntervencionRepuestos '+CAST(intervencion_id AS varchar(40)), 'cantidad='+CAST(cantidad AS varchar(20)) FROM IntervencionRepuestos WHERE cantidad<0;
INSERT #v SELECT 'R02_negativos', 'Paros '+CAST(paro_id AS varchar(20)), 'fin<inicio' FROM Paros WHERE fin<inicio;
INSERT #v SELECT 'R02_negativos', 'Intervencion '+CAST(intervencion_id AS varchar(40)), 'fecha_fin<fecha_inicio o minutos negativos' FROM IntervencionesMantenimiento WHERE fecha_fin<fecha_inicio OR trabajo_min<0 OR espera_repuesto_min<0;
-- (energia_wh < 0 de LecturasInversor5min se revisa abajo en el barrido unico de lecturas)

-- ---------- R03: fechas fuera de su mes (mes de produccion = [dia 1 05:00 UTC, dia 1 del mes siguiente 05:00 UTC])
INSERT #v SELECT 'R03_fuera_de_mes', 'ProduccionLoteMes '+CAST(lote_id AS varchar(12))+' '+CONVERT(char(10),mes,23), 'mes no es dia 1' FROM ProduccionLoteMes WHERE DAY(mes)<>1;
INSERT #v SELECT 'R03_fuera_de_mes', 'ProduccionLoteEquipo '+CAST(lote_id AS varchar(12))+' eq='+CAST(equipo_num AS varchar(8)), 'mes '+CONVERT(char(10),mes,23)+' no es dia 1' FROM ProduccionLoteEquipo WHERE DAY(mes)<>1;
INSERT #v SELECT 'R03_fuera_de_mes', 'ProduccionLoteMes '+CAST(lote_id AS varchar(12))+' '+CONVERT(char(7),mes,23), 'desde='+CONVERT(varchar(19),desde,120)+' hasta='+CONVERT(varchar(19),hasta,120)
 FROM ProduccionLoteMes
 WHERE desde<DATEADD(HOUR,5,CAST(mes AS datetime2)) OR hasta>DATEADD(HOUR,5,CAST(DATEADD(MONTH,1,mes) AS datetime2)) OR hasta<desde;
INSERT #v SELECT 'R03_fuera_de_mes', 'ResumenMensualEquipo eq='+CAST(equipo_num AS varchar(8)), 'mes '+CONVERT(char(10),mes,23)+' no es dia 1' FROM ResumenMensualEquipo WHERE DAY(mes)<>1;
-- mes del lote sin cobertura en las fechas vigentes del lote
INSERT #v SELECT 'R03_fuera_de_mes', 'ProduccionLoteMes '+CAST(m.lote_id AS varchar(12))+' '+CONVERT(char(7),m.mes,23), 'lote vigente '+CONVERT(varchar(19),l.inicio_vigente,120)+' a '+COALESCE(CONVERT(varchar(19),l.fin_vigente,120),'abierto')
 FROM ProduccionLoteMes m JOIN ProduccionLotes l ON l.lote_id=m.lote_id
 WHERE l.inicio_vigente IS NOT NULL
   AND (DATEADD(HOUR,5,CAST(DATEADD(MONTH,1,m.mes) AS datetime2))<=l.inicio_vigente
        OR (l.fin_vigente IS NOT NULL AND DATEADD(HOUR,5,CAST(m.mes AS datetime2))>l.fin_vigente));

-- ---------- R04: equipo en dos cajas/lineas a la vez
-- El modelo actual no guarda la caja en el equipo: la ubicacion es toma (caja) via TomaInversorHistorial.
INSERT #v SELECT 'R04a_equipo_dos_tomas', e.codigo+' '+c1.codigo+'/T'+CAST(t1.numero AS varchar(3))+' vs '+c2.codigo+'/T'+CAST(t2.numero AS varchar(3)),
  'solape desde '+CONVERT(varchar(19),CASE WHEN a.desde>b.desde THEN a.desde ELSE b.desde END,120)
FROM TomaInversorHistorial a JOIN TomaInversorHistorial b ON b.equipo_id=a.equipo_id AND b.historial_id>a.historial_id
 AND a.desde<COALESCE(b.hasta,'9999-12-31') AND b.desde<COALESCE(a.hasta,'9999-12-31')
JOIN Equipos e ON e.equipo_id=a.equipo_id
JOIN Tomas t1 ON t1.toma_id=a.toma_id JOIN CajasInversores c1 ON c1.caja_id=t1.caja_id
JOIN Tomas t2 ON t2.toma_id=b.toma_id JOIN CajasInversores c2 ON c2.caja_id=t2.caja_id
LEFT JOIN Motores ma ON ma.motor_id=a.motor_id LEFT JOIN Motores mb ON mb.motor_id=b.motor_id
-- Ajuste 13/12/2026: el CERO doble legitimo (bomba y agitador del mismo equipo en dos inversores/tomas a la vez) NO es error.
-- Es error solo si el solape repite toma, inversor, motor o funcion de motor, o si falta el motor (no se puede probar que son distintos).
WHERE a.toma_id=b.toma_id OR a.inversor_id=b.inversor_id OR a.motor_id IS NULL OR b.motor_id IS NULL OR a.motor_id=b.motor_id
   OR COALESCE(ma.funcion_motor_id,-1)=COALESCE(mb.funcion_motor_id,-2);
INSERT #v SELECT 'R04b_equipo_dos_motores', e.codigo+' funcion='+COALESCE(CAST(a.funcion_motor_id AS varchar(6)),'-'), 'solape desde '+CONVERT(varchar(19),CASE WHEN a.fecha_inicio>b.fecha_inicio THEN a.fecha_inicio ELSE b.fecha_inicio END,120)
FROM EquipoMotorHistorial a JOIN EquipoMotorHistorial b ON b.equipo_id=a.equipo_id AND b.historial_id>a.historial_id AND COALESCE(b.funcion_motor_id,0)=COALESCE(a.funcion_motor_id,0)
 AND a.fecha_inicio<COALESCE(b.fecha_fin,'9999-12-31') AND b.fecha_inicio<COALESCE(a.fecha_fin,'9999-12-31')
JOIN Equipos e ON e.equipo_id=a.equipo_id;
INSERT #v SELECT 'R04c_equipo_dos_sondas', e.codigo+' funcion='+COALESCE(CAST(a.funcion_motor_id AS varchar(6)),'-'), 'solape desde '+CONVERT(varchar(19),CASE WHEN a.desde>b.desde THEN a.desde ELSE b.desde END,120)
FROM AsignacionSondaCero a JOIN AsignacionSondaCero b ON b.equipo_id=a.equipo_id AND b.asignacion_id>a.asignacion_id AND COALESCE(b.funcion_motor_id,0)=COALESCE(a.funcion_motor_id,0)
 AND a.desde<COALESCE(b.hasta,'9999-12-31') AND b.desde<COALESCE(a.hasta,'9999-12-31')
JOIN Equipos e ON e.equipo_id=a.equipo_id;
-- Nota: "equipo en dos lineas" no aplica como regla propia: Equipos.linea_id es un solo valor (o NULL); la linea se deduce de la caja (R04a).

-- ---------- Barrido unico de LecturasInversor5min (4 M filas): ventanas, seg_marcha>300, energia negativa
SELECT l.equipo_num, DATEFROMPARTS(YEAR(DATEADD(HOUR,-5,l.instante)),MONTH(DATEADD(HOUR,-5,l.instante)),1) AS mes,
       COUNT(*) AS ventanas, SUM(CASE WHEN l.seg_marcha>300 THEN 1 ELSE 0 END) AS seg_altos, SUM(CASE WHEN l.energia_wh<0 THEN 1 ELSE 0 END) AS energia_neg
INTO #lec FROM LecturasInversor5min l WHERE l.equipo_num IS NOT NULL
GROUP BY l.equipo_num, DATEFROMPARTS(YEAR(DATEADD(HOUR,-5,l.instante)),MONTH(DATEADD(HOUR,-5,l.instante)),1);
INSERT #v SELECT 'R02_negativos', 'LecturasInversor5min eq='+CAST(equipo_num AS varchar(8))+' '+CONVERT(char(7),mes,23), 'ventanas con energia_wh<0: '+CAST(energia_neg AS varchar(12)) FROM #lec WHERE energia_neg>0;
INSERT #v SELECT 'R05_horas_enc_vs_lecturas', COALESCE(e.codigo,'eq='+CAST(r.equipo_num AS varchar(8)))+' '+CONVERT(char(7),r.mes,23),
  'horas_marcha='+CAST(r.horas_marcha AS varchar(20))+' horas_lecturas='+CAST(CAST(COALESCE(g.ventanas,0)*5/60.0 AS decimal(18,2)) AS varchar(20))
FROM ResumenMensualEquipo r LEFT JOIN #lec g ON g.equipo_num=r.equipo_num AND g.mes=r.mes LEFT JOIN Equipos e ON e.equipo_num=r.equipo_num
WHERE r.horas_marcha > COALESCE(g.ventanas,0)*5/60.0 + 0.1;
INSERT #v SELECT 'R05_horas_enc_vs_lecturas', COALESCE(e.codigo,'eq='+CAST(g.equipo_num AS varchar(8)))+' '+CONVERT(char(7),g.mes,23), 'ventanas con seg_marcha>300: '+CAST(g.seg_altos AS varchar(12))
FROM #lec g LEFT JOIN Equipos e ON e.equipo_num=g.equipo_num WHERE g.seg_altos>0;

-- ---------- R06: kWh del lote = suma por equipo
INSERT #v SELECT 'R06a_kwh_lote_total', lo.codigo+' '+CONVERT(char(7),m.mes,23), 'kwh_total='+CAST(m.kwh_total AS varchar(30))+' suma_equipos='+COALESCE(CAST(s.k AS varchar(30)),'sin filas')
FROM ProduccionLoteMes m JOIN ProduccionLotes lo ON lo.lote_id=m.lote_id
LEFT JOIN (SELECT lote_id, mes, SUM(kwh) k FROM ProduccionLoteEquipo GROUP BY lote_id, mes) s ON s.lote_id=m.lote_id AND s.mes=m.mes
WHERE ABS(COALESCE(m.kwh_total,0)-COALESCE(s.k,0))>0.01
  AND m.mes < DATEFROMPARTS(YEAR(DATEADD(HOUR,-5,SYSUTCDATETIME())),MONTH(DATEADD(HOUR,-5,SYSUTCDATETIME())),1); -- mes abierto (en curso) no se evalua
INSERT #v SELECT 'R06b_kwh_lote_ceros', lo.codigo+' '+CONVERT(char(7),m.mes,23), 'kwh='+CAST(m.kwh AS varchar(30))+' suma_ceros='+COALESCE(CAST(s.k AS varchar(30)),'sin filas')
FROM ProduccionLoteMes m JOIN ProduccionLotes lo ON lo.lote_id=m.lote_id
LEFT JOIN (SELECT le.lote_id, le.mes, SUM(le.kwh) k FROM ProduccionLoteEquipo le JOIN Equipos e ON e.equipo_id=le.equipo_id WHERE e.codigo LIKE 'CERO-%' GROUP BY le.lote_id, le.mes) s ON s.lote_id=m.lote_id AND s.mes=m.mes
WHERE ABS(COALESCE(m.kwh,0)-COALESCE(s.k,0))>0.01
  AND m.mes < DATEFROMPARTS(YEAR(DATEADD(HOUR,-5,SYSUTCDATETIME())),MONTH(DATEADD(HOUR,-5,SYSUTCDATETIME())),1); -- mes abierto (en curso) no se evalua

-- ---------- R07: produccion del lote = suma de sus corridas
;WITH c AS (SELECT t.lote_id, SUM(COALESCE(x.m2_primera,0)+COALESCE(x.m2_segunda,0)+COALESCE(x.m2_tercera,0)+COALESCE(x.m2_rotura,0)) m2
            FROM ProduccionTramos t LEFT JOIN ProduccionTramoM2 x ON x.tramo_id=t.tramo_id GROUP BY t.lote_id),
     m AS (SELECT lote_id, SUM(m2) m2, SUM(CASE WHEN m2 IS NULL THEN 1 ELSE 0 END) nulos FROM ProduccionLoteMes GROUP BY lote_id)
INSERT #v SELECT 'R07a_m2_lote_vs_corridas', lo.codigo, 'm2_lote='+CAST(m.m2 AS varchar(30))+' m2_corridas='+CAST(COALESCE(c.m2,0) AS varchar(30))
FROM m JOIN ProduccionLotes lo ON lo.lote_id=m.lote_id LEFT JOIN c ON c.lote_id=m.lote_id
WHERE m.nulos=0 AND m.m2 IS NOT NULL AND ABS(m.m2-COALESCE(c.m2,0))>0.10  -- tolerancia de redondeo 0,10 m2 (el ultimo mes absorbe el residuo; visto max 0,075)
  AND NOT EXISTS (SELECT 1 FROM ProduccionLoteMes o WHERE o.lote_id=m.lote_id AND o.mes>=DATEFROMPARTS(YEAR(DATEADD(HOUR,-5,SYSUTCDATETIME())),MONTH(DATEADD(HOUR,-5,SYSUTCDATETIME())),1)); -- lote con mes abierto: m2 aun prorrateado
;WITH c AS (SELECT t.lote_id, SUM(COALESCE(x.m2_primera,0)+COALESCE(x.m2_segunda,0)+COALESCE(x.m2_tercera,0)+COALESCE(x.m2_rotura,0)) m2
            FROM ProduccionTramos t LEFT JOIN ProduccionTramoM2 x ON x.tramo_id=t.tramo_id GROUP BY t.lote_id),
     v AS (SELECT lote_id, MAX(version) ver FROM ProduccionLoteCierre GROUP BY lote_id)
INSERT #v SELECT 'R07b_m2_cierre_vs_corridas', lo.codigo,
  'm2_cierre='+CAST(COALESCE(ci.m2_censado_primera,0)+COALESCE(ci.m2_censado_segunda,0)+COALESCE(ci.m2_censado_tercera,0)+COALESCE(ci.m2_censado_rotura,0) AS varchar(30))+' m2_corridas='+CAST(COALESCE(c.m2,0) AS varchar(30))
FROM v JOIN ProduccionLoteCierre ci ON ci.lote_id=v.lote_id AND ci.version=v.ver JOIN ProduccionLotes lo ON lo.lote_id=v.lote_id LEFT JOIN c ON c.lote_id=v.lote_id
WHERE ABS(COALESCE(ci.m2_censado_primera,0)+COALESCE(ci.m2_censado_segunda,0)+COALESCE(ci.m2_censado_tercera,0)+COALESCE(ci.m2_censado_rotura,0)-COALESCE(c.m2,0))>0.01;

-- ---------- Resultado: detalle (50 filas por regla) y resumen
SELECT regla, clave, valor FROM (SELECT *, ROW_NUMBER() OVER (PARTITION BY regla ORDER BY clave) rn FROM #v) q WHERE rn<=50 ORDER BY regla, clave;
SELECT r.regla, COUNT(v.regla) AS violaciones, CASE WHEN COUNT(v.regla)=0 THEN 'OK' ELSE 'FALLO' END AS resultado, r.descripcion
FROM #reglas r LEFT JOIN #v v ON v.regla=r.regla GROUP BY r.regla, r.descripcion ORDER BY r.regla;
DROP TABLE #v; DROP TABLE #reglas; DROP TABLE #lec;
SET NOEXEC OFF;
