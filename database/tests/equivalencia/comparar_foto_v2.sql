-- comparar_foto_v2.sql : compara la FOTO (foto\*.csv, tomada de VERTEX_PRUEBA antes de migrar) con los mismos indicadores
-- calculados sobre VERTEX_V2 (tablas v2). Solo lee las bases; escribe unicamente en #temporales (los CSV se leen con BULK INSERT).
-- Los CSV deben estar en @ruta (carpeta que lee SQL Server): copiar foto\*.csv a C:\Users\Public\vertex\foto\.
-- Salida: 1) diferencias (hasta 15 por indicador)  2) una linea por dominio: IGUAL / DIFIERE (cifras) / PENDIENTE.
-- Tolerancias: kWh 0,01 ; minutos y conteos exactos. Dominios del dia 3 (Produccion, Mantenimiento, Energia/costo): PENDIENTE.
-- Correr: sqlcmd -S localhost -E -d VERTEX_V2 -I -W -s"|" -f 65001 -i comparar_foto_v2.sql
SET NOCOUNT ON;
IF DB_NAME()<>'VERTEX_V2' BEGIN RAISERROR('Solo VERTEX_V2.',16,1); SET NOEXEC ON; END
GO
DECLARE @ruta nvarchar(200)=N'C:\Users\Public\vertex\foto\', @sql nvarchar(max);
CREATE TABLE #fa (equipo_codigo varchar(20) COLLATE DATABASE_DEFAULT, dia varchar(10) COLLATE DATABASE_DEFAULT, min_enc int, min_apag int, min_evento int, min_otro int, min_sin int);
CREATE TABLE #fb (ambito varchar(40) COLLATE DATABASE_DEFAULT, alcance varchar(20) COLLATE DATABASE_DEFAULT, mes varchar(7) COLLATE DATABASE_DEFAULT, causa varchar(40) COLLATE DATABASE_DEFAULT, estado varchar(20) COLLATE DATABASE_DEFAULT, paros int, abiertos int, minutos bigint);
CREATE TABLE #fe0 (equipo_codigo varchar(20) COLLATE DATABASE_DEFAULT, dia varchar(10) COLLATE DATABASE_DEFAULT, lecturas varchar(20) COLLATE DATABASE_DEFAULT, energia_wh varchar(30) COLLATE DATABASE_DEFAULT, kwh varchar(30) COLLATE DATABASE_DEFAULT, seg_marcha varchar(30) COLLATE DATABASE_DEFAULT, temp_max varchar(20) COLLATE DATABASE_DEFAULT);
SET @sql=N'BULK INSERT #fa FROM '''+@ruta+N'a_minutos_estado_equipo_dia.csv'' WITH (FORMAT=''CSV'',FIRSTROW=2,CODEPAGE=''65001'',FIELDTERMINATOR='','')'; EXEC(@sql);
SET @sql=N'BULK INSERT #fb FROM '''+@ruta+N'b_paros_equipo_mes.csv'' WITH (FORMAT=''CSV'',FIRSTROW=2,CODEPAGE=''65001'',FIELDTERMINATOR='','')'; EXEC(@sql);
SET @sql=N'BULK INSERT #fe0 FROM '''+@ruta+N'e_lecturas5min_equipo_dia.csv'' WITH (FORMAT=''CSV'',FIRSTROW=2,CODEPAGE=''65001'',FIELDTERMINATOR='','')'; EXEC(@sql);

SELECT equipo_codigo, dia, CAST(lecturas AS int) lecturas, CAST(NULLIF(energia_wh,'NULL') AS bigint) energia_wh, CAST(NULLIF(kwh,'NULL') AS decimal(18,3)) kwh,
  CAST(NULLIF(seg_marcha,'NULL') AS bigint) seg_marcha, CAST(NULLIF(REPLACE(temp_max,CHAR(13),''),'NULL') AS int) temp_max INTO #fe FROM #fe0;  -- el CSV trae el texto NULL (y vacio) para energia/temp sin dato
CREATE TABLE #res (orden int, dominio varchar(120), resultado varchar(10), detalle nvarchar(400));
CREATE TABLE #dif (indicador varchar(40), clave nvarchar(200), foto nvarchar(200), v2 nvarchar(200));

-- ===== a) minutos por estado por equipo y dia (BloquesEstado clase T)
DECLARE @d0 date=(SELECT CAST(MIN(inicio) AS date) FROM v2.BloquesEstado WHERE clase='T'), @d1 date=(SELECT CAST(MAX(COALESCE(fin,inicio)) AS date) FROM v2.BloquesEstado WHERE clase='T');
;WITH dias AS (SELECT @d0 AS dia UNION ALL SELECT DATEADD(DAY,1,dia) FROM dias WHERE dia<@d1),
x AS (SELECT e.codigo AS equipo, d.dia, t.segmento,
  DATEDIFF(MINUTE, CASE WHEN t.inicio>CAST(d.dia AS datetime2) THEN t.inicio ELSE CAST(d.dia AS datetime2) END,
                   CASE WHEN COALESCE(t.fin,t.inicio)<DATEADD(DAY,1,CAST(d.dia AS datetime2)) THEN COALESCE(t.fin,t.inicio) ELSE DATEADD(DAY,1,CAST(d.dia AS datetime2)) END) AS min
  FROM v2.BloquesEstado t JOIN v2.Equipos e ON e.equipo_num=t.equipo_num
  JOIN dias d ON t.clase='T' AND t.inicio<DATEADD(DAY,1,CAST(d.dia AS datetime2)) AND COALESCE(t.fin,t.inicio)>CAST(d.dia AS datetime2))
SELECT equipo AS equipo_codigo, CONVERT(char(10),dia,23) AS dia,
  SUM(CASE WHEN segmento='ENCENDIDO' THEN min ELSE 0 END) AS min_enc, SUM(CASE WHEN segmento='APAGADO' THEN min ELSE 0 END) AS min_apag,
  SUM(CASE WHEN segmento='EVENTO' THEN min ELSE 0 END) AS min_evento, SUM(CASE WHEN segmento NOT IN ('ENCENDIDO','APAGADO','EVENTO') THEN min ELSE 0 END) AS min_otro,
  1440-SUM(min) AS min_sin
INTO #va FROM x GROUP BY equipo, dia OPTION (MAXRECURSION 0);
INSERT #dif SELECT TOP 15 'a_minutos', COALESCE(f.equipo_codigo,v.equipo_codigo)+' '+COALESCE(f.dia,v.dia),
  COALESCE(CONCAT(f.min_enc,'/',f.min_apag,'/',f.min_evento,'/',f.min_otro,'/',f.min_sin),'(sin fila)'), COALESCE(CONCAT(v.min_enc,'/',v.min_apag,'/',v.min_evento,'/',v.min_otro,'/',v.min_sin),'(sin fila)')
FROM #fa f FULL JOIN #va v ON v.equipo_codigo=f.equipo_codigo AND v.dia=f.dia
WHERE f.dia IS NULL OR v.dia IS NULL OR f.min_enc<>v.min_enc OR f.min_apag<>v.min_apag OR f.min_evento<>v.min_evento OR f.min_otro<>v.min_otro OR f.min_sin<>v.min_sin;
INSERT #res SELECT 1,'a Estados: minutos por equipo/dia (BloquesEstado T)', CASE WHEN n=0 THEN 'IGUAL' ELSE 'DIFIERE' END,
  CONCAT('filas foto=',(SELECT COUNT(*) FROM #fa),' v2=',(SELECT COUNT(*) FROM #va),' filas distintas=',n)
FROM (SELECT COUNT(*) n FROM #fa f FULL JOIN #va v ON v.equipo_codigo=f.equipo_codigo AND v.dia=f.dia
 WHERE f.dia IS NULL OR v.dia IS NULL OR f.min_enc<>v.min_enc OR f.min_apag<>v.min_apag OR f.min_evento<>v.min_evento OR f.min_otro<>v.min_otro OR f.min_sin<>v.min_sin) z;

-- ===== b) paros por ambito/mes/causa/estado (alcance nuevo: INVERSOR=TOMA, SISTEMA=LINEA)
SELECT COALESCE(e.codigo, c.codigo, s.codigo, 'PLANTA') AS ambito,
  CASE p.alcance WHEN 'INVERSOR' THEN 'TOMA' WHEN 'SISTEMA' THEN 'LINEA' ELSE p.alcance END AS alcance,
  CONVERT(char(7),DATEADD(HOUR,-5,p.inicio),23) AS mes, COALESCE(ca.codigo,'SIN_CAUSA') AS causa, p.estado,
  COUNT(*) AS paros, SUM(CASE WHEN p.fin IS NULL THEN 1 ELSE 0 END) AS abiertos,
  CAST(SUM(CASE WHEN p.fin IS NULL THEN 0 ELSE DATEDIFF(MINUTE,p.inicio,p.fin) END) AS bigint) AS minutos
INTO #vb FROM v2.Paros p LEFT JOIN v2.Equipos e ON e.equipo_num=p.equipo_num LEFT JOIN v2.Cajas c ON c.caja_num=p.caja_num
 LEFT JOIN v2.Sistemas s ON s.sistema_id=p.sistema_id LEFT JOIN v2.CausasParo ca ON ca.causa_id=p.causa_id
GROUP BY COALESCE(e.codigo, c.codigo, s.codigo, 'PLANTA'), CASE p.alcance WHEN 'INVERSOR' THEN 'TOMA' WHEN 'SISTEMA' THEN 'LINEA' ELSE p.alcance END,
  CONVERT(char(7),DATEADD(HOUR,-5,p.inicio),23), COALESCE(ca.codigo,'SIN_CAUSA'), p.estado;
INSERT #dif SELECT TOP 15 'b_paros', CONCAT(COALESCE(f.ambito,v.ambito),' ',COALESCE(f.alcance,v.alcance),' ',COALESCE(f.mes,v.mes),' ',COALESCE(f.causa,v.causa),' ',COALESCE(f.estado,v.estado)),
  COALESCE(CONCAT(f.paros,'/',f.abiertos,'/',f.minutos),'(sin fila)'), COALESCE(CONCAT(v.paros,'/',v.abiertos,'/',v.minutos),'(sin fila)')
FROM #fb f FULL JOIN #vb v ON v.ambito=f.ambito AND v.alcance=f.alcance AND v.mes=f.mes AND v.causa=f.causa AND v.estado=f.estado
WHERE f.mes IS NULL OR v.mes IS NULL OR f.paros<>v.paros OR f.abiertos<>v.abiertos OR f.minutos<>v.minutos;
INSERT #res SELECT 2,'b Paros por ambito/mes/causa/estado', CASE WHEN n=0 THEN 'IGUAL' ELSE 'DIFIERE' END,
  CONCAT('grupos foto=',(SELECT COUNT(*) FROM #fb),' v2=',(SELECT COUNT(*) FROM #vb),' paros foto=',(SELECT SUM(paros) FROM #fb),' v2=',(SELECT SUM(paros) FROM #vb),' grupos distintos=',n)
FROM (SELECT COUNT(*) n FROM #fb f FULL JOIN #vb v ON v.ambito=f.ambito AND v.alcance=f.alcance AND v.mes=f.mes AND v.causa=f.causa AND v.estado=f.estado
 WHERE f.mes IS NULL OR v.mes IS NULL OR f.paros<>v.paros OR f.abiertos<>v.abiertos OR f.minutos<>v.minutos) z;

-- ===== e) lecturas 5 min por equipo y dia UTC
SELECT COALESCE(e.codigo,'SIN_EQUIPO') AS equipo_codigo, CONVERT(char(10),CAST(l.instante AS date),23) AS dia, COUNT(*) AS lecturas,
  SUM(CAST(l.energia_wh AS bigint)) AS energia_wh, CAST(SUM(CAST(l.energia_wh AS bigint))/1000.0 AS decimal(18,3)) AS kwh,
  SUM(CAST(l.seg_marcha AS bigint)) AS seg_marcha, MAX(l.temp_motor_max_dc) AS temp_max
INTO #ve FROM v2.LecturasInversor5min l LEFT JOIN v2.Equipos e ON e.equipo_num=l.equipo_num
GROUP BY COALESCE(e.codigo,'SIN_EQUIPO'), CAST(l.instante AS date);
INSERT #dif SELECT TOP 15 'e_lecturas', COALESCE(f.equipo_codigo,v.equipo_codigo)+' '+COALESCE(f.dia,v.dia),
  COALESCE(CONCAT(f.lecturas,'/',f.energia_wh,'/',f.seg_marcha,'/',f.temp_max),'(sin fila)'), COALESCE(CONCAT(v.lecturas,'/',v.energia_wh,'/',v.seg_marcha,'/',v.temp_max),'(sin fila)')
FROM #fe f FULL JOIN #ve v ON v.equipo_codigo=f.equipo_codigo AND v.dia=f.dia
WHERE f.dia IS NULL OR v.dia IS NULL OR f.lecturas<>v.lecturas OR COALESCE(f.energia_wh,-1)<>COALESCE(v.energia_wh,-1) OR f.seg_marcha<>v.seg_marcha OR COALESCE(f.temp_max,-1)<>COALESCE(v.temp_max,-1);
INSERT #res SELECT 3,'e Lecturas 5 min por equipo/dia (LecturasInversor5min)', CASE WHEN n=0 THEN 'IGUAL' ELSE 'DIFIERE' END,
  CONCAT('lecturas foto=',(SELECT SUM(lecturas) FROM #fe),' v2=',(SELECT SUM(lecturas) FROM #ve),' energia_wh foto=',(SELECT SUM(energia_wh) FROM #fe),' v2=',(SELECT SUM(energia_wh) FROM #ve),' dias distintos=',n)
FROM (SELECT COUNT(*) n FROM #fe f FULL JOIN #ve v ON v.equipo_codigo=f.equipo_codigo AND v.dia=f.dia
 WHERE f.dia IS NULL OR v.dia IS NULL OR f.lecturas<>v.lecturas OR COALESCE(f.energia_wh,-1)<>COALESCE(v.energia_wh,-1) OR f.seg_marcha<>v.seg_marcha OR COALESCE(f.temp_max,-1)<>COALESCE(v.temp_max,-1)) z;

-- ===== j) ResumenDiarioEquipo vs foto (kWh y seg_marcha vs e; minutos vs a; dia sin tramos en a = 1440 sin datos)
INSERT #dif SELECT TOP 15 'j_resumen_diario', e.codigo+' '+CONVERT(char(10),r.fecha,23),
  CONCAT(COALESCE(CAST(f.seg_marcha AS varchar(20)),'-'),'/',COALESCE(CAST(f.kwh AS varchar(20)),'-'),'/',COALESCE(CONCAT(a.min_enc,'-',a.min_apag,'-',a.min_evento,'-',a.min_sin),'0-0-0-1440')),
  CONCAT(r.seg_marcha,'/',COALESCE(CAST(CAST(r.kwh AS decimal(18,3)) AS varchar(20)),'NULL'),'/',r.min_encendido,'-',r.min_apagado,'-',r.min_evento,'-',r.min_sin_datos)
FROM v2.ResumenDiarioEquipo r JOIN v2.Equipos e ON e.equipo_num=r.equipo_num
LEFT JOIN #fe f ON f.equipo_codigo=e.codigo AND f.dia=CONVERT(char(10),r.fecha,23) LEFT JOIN #fa a ON a.equipo_codigo=e.codigo AND a.dia=CONVERT(char(10),r.fecha,23)
WHERE r.seg_marcha<>COALESCE(f.seg_marcha,0) OR ABS(COALESCE(r.kwh,0)-COALESCE(f.kwh,0))>0.01
   OR r.min_encendido<>COALESCE(a.min_enc,0) OR r.min_apagado<>COALESCE(a.min_apag,0) OR r.min_evento<>COALESCE(a.min_evento,0) OR r.min_sin_datos<>COALESCE(a.min_sin,1440) OPTION (MAXDOP 1);
INSERT #res SELECT 4,'j Resumen diario (ResumenDiarioEquipo) vs foto a+e', CASE WHEN n=0 THEN 'IGUAL' ELSE 'DIFIERE' END,
  CONCAT('filas v2=',(SELECT COUNT(*) FROM v2.ResumenDiarioEquipo),' filas foto e=',(SELECT COUNT(*) FROM #fe),' filas distintas=',n,' | kWh v2=',(SELECT CAST(SUM(kwh) AS decimal(18,3)) FROM v2.ResumenDiarioEquipo),' foto=',(SELECT SUM(kwh) FROM #fe))
FROM (SELECT COUNT(*) n FROM v2.ResumenDiarioEquipo r JOIN v2.Equipos e ON e.equipo_num=r.equipo_num
 LEFT JOIN #fe f ON f.equipo_codigo=e.codigo AND f.dia=CONVERT(char(10),r.fecha,23) LEFT JOIN #fa a ON a.equipo_codigo=e.codigo AND a.dia=CONVERT(char(10),r.fecha,23)
 WHERE r.seg_marcha<>COALESCE(f.seg_marcha,0) OR ABS(COALESCE(r.kwh,0)-COALESCE(f.kwh,0))>0.01
   OR r.min_encendido<>COALESCE(a.min_enc,0) OR r.min_apagado<>COALESCE(a.min_apag,0) OR r.min_evento<>COALESCE(a.min_evento,0) OR r.min_sin_datos<>COALESCE(a.min_sin,1440)) z OPTION (MAXDOP 1);

-- ===== kWh por equipo desde lecturas (v2) vs foto e (misma fuente que c: suma de lecturas; el cuadro por lote es dia 3)
INSERT #res SELECT 5,'k kWh por equipo (suma lecturas 5 min) vs foto e', CASE WHEN ABS(a.v-a.f)<0.01 AND a.dif=0 THEN 'IGUAL' ELSE 'DIFIERE' END,
  CONCAT('kWh total foto=',a.f,' v2=',a.v,' equipos con diferencia>0,01=',a.dif)
FROM (SELECT (SELECT SUM(kwh) FROM #fe) f, (SELECT SUM(kwh) FROM #ve) v,
  (SELECT COUNT(*) FROM (SELECT equipo_codigo, SUM(kwh) k FROM #fe GROUP BY equipo_codigo) x FULL JOIN (SELECT equipo_codigo, SUM(kwh) k FROM #ve GROUP BY equipo_codigo) y ON y.equipo_codigo=x.equipo_codigo WHERE ABS(COALESCE(x.k,0)-COALESCE(y.k,0))>0.01) dif) a;

-- ===== Contra VERTEX_PRUEBA vivo (solo lectura, la foto no cubre estos): sesiones, eventos, bandeja, paquetes, nodo, medidor
DECLARE @p TABLE (n int, nombre varchar(60), viejo nvarchar(300), nuevo nvarchar(300));
INSERT @p SELECT 6,'h Sesiones de marcha (n, seg, kWh, arranques)',
  (SELECT CONCAT(COUNT(*),'/',SUM(CAST(seg_marcha AS bigint)),'/',CAST(SUM(kwh) AS decimal(18,3)),'/',SUM(CAST(arranques AS bigint))) FROM VERTEX_PRUEBA.dbo.SesionesMarcha),
  (SELECT CONCAT(COUNT(*),'/',SUM(CAST(seg_marcha AS bigint)),'/',CAST(SUM(kwh) AS decimal(18,3)),'/',SUM(CAST(arranques AS bigint))) FROM v2.SesionesMarcha);
INSERT @p SELECT 7,'i Eventos (inversor + postura)',
  (SELECT CONCAT((SELECT COUNT(*) FROM VERTEX_PRUEBA.dbo.EventosInversor),'+',(SELECT COUNT(*) FROM VERTEX_PRUEBA.dbo.EventosPostura),'/falla=',(SELECT COUNT(*) FROM VERTEX_PRUEBA.dbo.EventosInversor WHERE tipo='FALLA'))),
  (SELECT CONCAT((SELECT COUNT(*) FROM v2.Eventos WHERE tipo<>'POSTURA'),'+',(SELECT COUNT(*) FROM v2.Eventos WHERE tipo='POSTURA'),'/falla=',(SELECT COUNT(*) FROM v2.Eventos WHERE tipo='FALLA')));
INSERT @p SELECT 8,'l Bandeja de cambios de estado',
  (SELECT CONCAT((SELECT COUNT(*) FROM VERTEX_PRUEBA.dbo.CambiosEstado),' (+',(SELECT COUNT(*) FROM VERTEX_PRUEBA.dbo.AvisosLecturasSinIdentificar),' avisos)')),
  (SELECT CONCAT((SELECT COUNT(*) FROM v2.CambiosEstado WHERE tipo NOT IN ('LECT_SIN_IDENT','CONTROL_RESUMEN')),' (+',(SELECT COUNT(*) FROM v2.CambiosEstado WHERE tipo IN ('LECT_SIN_IDENT','CONTROL_RESUMEN')),' LECT_SIN_IDENT/CONTROL_RESUMEN: semilla demo de V053, tipos nuevos)')); -- los tipos nuevos no existian en PRUEBA
INSERT @p SELECT 9,'m Paquetes de adquisicion', (SELECT CAST(COUNT(*) AS varchar(20)) FROM VERTEX_PRUEBA.dbo.PaquetesAdquisicion), (SELECT CAST(COUNT(*) AS varchar(20)) FROM v2.Paquetes);
INSERT @p SELECT 10,'n Lecturas de nodo/caja 5 min (n, reconexiones, seg_sin_red)',
  (SELECT CONCAT(COUNT(*),'/',SUM(CAST(reconexiones AS bigint)),'/',SUM(CAST(seg_sin_red AS bigint))) FROM VERTEX_PRUEBA.dbo.LecturasNodo5min),
  (SELECT CONCAT(COUNT(*),'/',SUM(CAST(reconexiones AS bigint)),'/',SUM(CAST(seg_sin_red AS bigint))) FROM v2.LecturasNodo5min);
INSERT @p SELECT 11,'o Piezas por caja (suma piezas)',
  (SELECT CAST(SUM(CAST(piezas AS bigint)) AS varchar(30)) FROM VERTEX_PRUEBA.dbo.LecturasPiezasNodo), (SELECT CAST(SUM(CAST(piezas AS bigint)) AS varchar(30)) FROM v2.LecturasNodo5min);
INSERT @p SELECT 12,'p Minado (filas, errores)',
  (SELECT CONCAT((SELECT COUNT(*) FROM VERTEX_PRUEBA.dbo.MinadoFila),'/',(SELECT COUNT(*) FROM VERTEX_PRUEBA.dbo.MinadoError))),
  (SELECT CONCAT((SELECT COUNT(*) FROM v2.MinadoFila),'/',(SELECT COUNT(*) FROM v2.MinadoError)));
INSERT @p SELECT 13,'q Medidor de energia (lecturas)', (SELECT CAST(COUNT(*) AS varchar(20)) FROM VERTEX_PRUEBA.dbo.LecturasMedidorEnergia), (SELECT CAST(COUNT(*) AS varchar(20)) FROM v2.LecturasMedidorEnergia);
INSERT #res SELECT n, nombre, CASE WHEN viejo=nuevo OR (n=8 AND LEFT(nuevo,CHARINDEX(' ',nuevo)-1)=LEFT(viejo,CHARINDEX(' ',viejo)-1)) THEN 'IGUAL' ELSE 'DIFIERE' END, CONCAT('PRUEBA=',viejo,' v2=',nuevo) FROM @p;

-- ===== Dominios del dia 3 (la foto los tiene; v2 aun no)
IF OBJECT_ID('v2.ProduccionLoteMes') IS NULL INSERT #res VALUES
 (20,'c/c2 kWh y costo por equipo-lote-mes y por lote-mes (Produccion/Energia)','PENDIENTE','dia 3'),
 (21,'f Produccion por lote (m2 por calidad)','PENDIENTE','dia 3');
IF OBJECT_ID('v2.IntervencionesMantenimiento') IS NULL INSERT #res VALUES (22,'d Mantenimiento por equipo/mes (ordenes, horas-hombre, repuestos)','PENDIENTE','dia 3');
INSERT #res VALUES (23,'g Resumen mensual por equipo (cache)','PENDIENTE','dia 3; ademas g_resumen_mensual_equipo.csv de la foto esta vacio (solo cabecera)');

SELECT indicador, clave, foto, v2 FROM #dif ORDER BY indicador, clave;
SELECT dominio, resultado, detalle FROM #res ORDER BY orden;
SET NOEXEC OFF;
