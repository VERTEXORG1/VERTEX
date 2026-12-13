-- foto_tomar.sql : "foto" de resultados clave de VERTEX_PRUEBA (solo SELECT, sin EXEC de sp_vx_*).
-- Claves de negocio (codigo de equipo, caja, linea, lote, mes/dia), nunca guid ni numero interno.
-- Horas en UTC. Mes de produccion: corta a las 05:00 UTC del dia 1 (V034): mes = mes de (instante - 5 h).
-- Cada indicador empieza con la marca "-- ##INDICADOR <nombre>"; foto_tomar.ps1 lo corre y guarda <nombre>.csv.
-- Tambien se puede correr entero en SSMS/sqlcmd (un result set por indicador).
SET NOCOUNT ON;
IF DB_NAME() NOT IN ('VERTEX_PRUEBA','VERTEX_V2') BEGIN RAISERROR('Base no permitida (solo VERTEX_PRUEBA o VERTEX_V2).',16,1); SET NOEXEC ON; END
GO

-- ##INDICADOR a_minutos_estado_equipo_dia
-- Minutos por estado por equipo y dia UTC (EstadoTramos recortado al dia). sin_datos = 1440 - estados.
DECLARE @d0 date=(SELECT CAST(MIN(inicio) AS date) FROM EstadoTramos), @d1 date=(SELECT CAST(MAX(COALESCE(fin,inicio)) AS date) FROM EstadoTramos);
;WITH dias AS (SELECT @d0 AS dia UNION ALL SELECT DATEADD(DAY,1,dia) FROM dias WHERE dia<@d1),
x AS (
  SELECT e.codigo AS equipo, d.dia, t.segmento,
         DATEDIFF(MINUTE,
           CASE WHEN t.inicio>CAST(d.dia AS datetime2) THEN t.inicio ELSE CAST(d.dia AS datetime2) END,
           CASE WHEN COALESCE(t.fin,t.inicio)<DATEADD(DAY,1,CAST(d.dia AS datetime2)) THEN COALESCE(t.fin,t.inicio) ELSE DATEADD(DAY,1,CAST(d.dia AS datetime2)) END) AS min
  FROM EstadoTramos t JOIN Equipos e ON e.equipo_id=t.equipo_id
  JOIN dias d ON t.inicio<DATEADD(DAY,1,CAST(d.dia AS datetime2)) AND COALESCE(t.fin,t.inicio)>CAST(d.dia AS datetime2))
SELECT equipo AS equipo_codigo, CONVERT(char(10),dia,23) AS dia,
       SUM(CASE WHEN segmento='ENCENDIDO' THEN min ELSE 0 END) AS min_encendido,
       SUM(CASE WHEN segmento='APAGADO'   THEN min ELSE 0 END) AS min_apagado,
       SUM(CASE WHEN segmento='EVENTO'    THEN min ELSE 0 END) AS min_evento,
       SUM(CASE WHEN segmento NOT IN ('ENCENDIDO','APAGADO','EVENTO') THEN min ELSE 0 END) AS min_otro,
       1440-SUM(min) AS min_sin_datos
FROM x GROUP BY equipo, dia ORDER BY equipo, dia
OPTION (MAXRECURSION 0);
GO

-- ##INDICADOR b_paros_equipo_mes
-- Paros por equipo (o caja/linea/PLANTA si el paro no es de un equipo), mes de produccion, causa y estado.
SELECT COALESCE(e.codigo, c.codigo, l.codigo, 'PLANTA') AS ambito_codigo, p.alcance,
       CONVERT(char(7), DATEADD(HOUR,-5,p.inicio), 23) AS mes,
       COALESCE(ca.codigo,'SIN_CAUSA') AS causa_codigo, p.estado,
       COUNT(*) AS paros,
       SUM(CASE WHEN p.fin IS NULL THEN 1 ELSE 0 END) AS abiertos,
       CAST(SUM(CASE WHEN p.fin IS NULL THEN 0 ELSE DATEDIFF(MINUTE,p.inicio,p.fin) END) AS bigint) AS minutos
FROM Paros p
LEFT JOIN Equipos e ON e.equipo_id=p.equipo_id
LEFT JOIN CajasInversores c ON c.caja_id=p.caja_id
LEFT JOIN Lineas l ON l.linea_id=p.linea_id
LEFT JOIN CausasParo ca ON ca.causa_id=p.causa_id
GROUP BY COALESCE(e.codigo, c.codigo, l.codigo, 'PLANTA'), p.alcance, CONVERT(char(7), DATEADD(HOUR,-5,p.inicio), 23), COALESCE(ca.codigo,'SIN_CAUSA'), p.estado
ORDER BY 1,2,3,4,5;
GO

-- ##INDICADOR c_kwh_costo_equipo_lote_mes
-- kWh y costo (kWh x tarifa del lote-mes) por equipo x lote x mes de produccion.
SELECT e.codigo AS equipo_codigo, lo.codigo AS lote_codigo, CONVERT(char(7), le.mes, 23) AS mes,
       CAST(le.kwh AS decimal(18,3)) AS kwh,
       CAST(le.seg_marcha AS bigint) AS seg_marcha, le.arranques,
       CAST(ROUND(le.kwh*COALESCE(m.tarifa_cop_kwh,0),2) AS decimal(18,2)) AS costo_cop,
       CAST(COALESCE(m.tarifa_cop_kwh,0) AS decimal(18,4)) AS tarifa_cop_kwh
FROM ProduccionLoteEquipo le
JOIN Equipos e ON e.equipo_id=le.equipo_id
JOIN ProduccionLotes lo ON lo.lote_id=le.lote_id
LEFT JOIN ProduccionLoteMes m ON m.lote_id=le.lote_id AND m.mes=le.mes
ORDER BY lo.codigo, mes, e.codigo;
GO

-- ##INDICADOR c2_kwh_costo_lote_mes
-- Totales del lote por mes (ProduccionLoteMes): kwh (CEROS), kwh_total (todos los equipos), costo, horas, m2.
SELECT lo.codigo AS lote_codigo, CONVERT(char(7), m.mes, 23) AS mes,
       CAST(m.kwh AS decimal(18,3)) AS kwh_ceros, CAST(m.kwh_total AS decimal(18,3)) AS kwh_total,
       CAST(m.costo_energia AS decimal(18,2)) AS costo_cop, CAST(m.horas AS decimal(18,2)) AS horas,
       CAST(m.m2 AS decimal(18,2)) AS m2, m.tramos, m.equipos, m.ceros, m.estado_lote
FROM ProduccionLoteMes m JOIN ProduccionLotes lo ON lo.lote_id=m.lote_id
ORDER BY lo.codigo, mes;
GO

-- ##INDICADOR d_mantenimiento_equipo_mes
-- Mantenimiento por equipo y mes de produccion (fecha_inicio): ordenes, horas-hombre, repuestos.
SELECT e.codigo AS equipo_codigo, CONVERT(char(7), DATEADD(HOUR,-5,i.fecha_inicio), 23) AS mes,
       i.tipo_mantenimiento, COUNT(*) AS ordenes,
       CAST(SUM(COALESCE(hh.horas,0)) AS decimal(18,2)) AS horas_hombre,
       CAST(SUM(COALESCE(rp.cant,0)) AS decimal(18,2)) AS repuestos_cant,
       SUM(COALESCE(rp.lineas,0)) AS repuestos_lineas,
       SUM(COALESCE(i.trabajo_min,0)) AS trabajo_min
FROM IntervencionesMantenimiento i
JOIN Equipos e ON e.equipo_id=i.equipo_id
LEFT JOIN (SELECT intervencion_id, SUM(horas) horas FROM IntervencionPersonal GROUP BY intervencion_id) hh ON hh.intervencion_id=i.intervencion_id
LEFT JOIN (SELECT intervencion_id, SUM(cantidad) cant, COUNT(*) lineas FROM IntervencionRepuestos GROUP BY intervencion_id) rp ON rp.intervencion_id=i.intervencion_id
GROUP BY e.codigo, CONVERT(char(7), DATEADD(HOUR,-5,i.fecha_inicio), 23), i.tipo_mantenimiento
ORDER BY 1,2,3;
GO

-- ##INDICADOR e_lecturas5min_equipo_dia
-- Lecturas 5 min por equipo y dia UTC (tabla grande, ~4 M filas): conteo, suma energia_wh, max temp motor.
SELECT COALESCE(e.codigo,'SIN_EQUIPO') AS equipo_codigo, CONVERT(char(10), CAST(l.instante AS date), 23) AS dia,
       COUNT(*) AS lecturas,
       SUM(CAST(l.energia_wh AS bigint)) AS energia_wh,
       CAST(SUM(CAST(l.energia_wh AS bigint))/1000.0 AS decimal(18,3)) AS kwh,
       SUM(CAST(l.seg_marcha AS bigint)) AS seg_marcha,
       MAX(l.temp_motor_max_dc) AS temp_motor_max_dc
FROM LecturasInversor5min l
LEFT JOIN Equipos e ON e.equipo_num=l.equipo_num
GROUP BY COALESCE(e.codigo,'SIN_EQUIPO'), CAST(l.instante AS date)
ORDER BY 1,2;
GO

-- ##INDICADOR f_produccion_lote
-- Produccion por lote: m2 primera/segunda/tercera/rotura sumados de sus tramos (corridas).
SELECT lo.codigo AS lote_codigo, lo.linea AS linea_numero, lo.estado,
       COUNT(t.tramo_id) AS tramos,
       CAST(SUM(COALESCE(x.m2_primera,0)) AS decimal(18,2)) AS m2_primera,
       CAST(SUM(COALESCE(x.m2_segunda,0)) AS decimal(18,2)) AS m2_segunda,
       CAST(SUM(COALESCE(x.m2_tercera,0)) AS decimal(18,2)) AS m2_tercera,
       CAST(SUM(COALESCE(x.m2_rotura,0))  AS decimal(18,2)) AS m2_rotura
FROM ProduccionLotes lo
LEFT JOIN ProduccionTramos t ON t.lote_id=lo.lote_id
LEFT JOIN ProduccionTramoM2 x ON x.tramo_id=t.tramo_id
GROUP BY lo.codigo, lo.linea, lo.estado
ORDER BY lo.codigo;
GO

-- ##INDICADOR g_resumen_mensual_equipo
-- Cache mensual por equipo (ResumenMensualEquipo): sirve de contraste con lo recalculado en (a)-(e).
SELECT e.codigo AS equipo_codigo, CONVERT(char(7), r.mes, 23) AS mes,
       CAST(r.seg_marcha AS bigint) AS seg_marcha, CAST(r.horas_marcha AS decimal(18,2)) AS horas_marcha,
       r.arranques, CAST(r.kwh AS decimal(18,3)) AS kwh, r.paros, r.min_paro_planificado, r.min_paro_no_planificado,
       r.ordenes, CAST(r.horas_hombre AS decimal(18,2)) AS horas_hombre, CAST(r.repuestos_cant AS decimal(18,2)) AS repuestos_cant,
       r.temp_max_dc
FROM ResumenMensualEquipo r JOIN Equipos e ON e.equipo_num=r.equipo_num
ORDER BY 1,2;
GO
SET NOEXEC OFF;
