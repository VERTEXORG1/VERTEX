-- pruebas_dec121_enero.sql — QA decision 121 (19/12/2026). Programa 47 (enero 2027), linea 1 (lotes 1279..1282). Todo dentro de BEGIN TRAN ... ROLLBACK (no deja datos).
-- Uso: sqlcmd -S localhost -E -C -d VERTEX_V2 -I -f 65001 -i pruebas_dec121_enero.sql | grep '^R|'
SET NOCOUNT ON; SET QUOTED_IDENTIFIER ON;
IF OBJECT_ID('tempdb..#r') IS NOT NULL DROP TABLE #r;
CREATE TABLE #r (n INT IDENTITY, caso VARCHAR(200), esperado VARCHAR(200), obtenido VARCHAR(300));
GO
-- #sx: INICIAR (clic 02/01 13:55) del lote @l + piezas: 1 pieza a las 14:00 y @p1 piezas en 12 paquetes de 14:05 a 15:00 (caja 10, sensor_piezas)
CREATE PROCEDURE #sx @l INT, @p1 INT AS
BEGIN
  DECLARE @a UNIQUEIDENTIFIER='123B483E-F36B-1410-8D9B-00DC4E3E9560';
  EXEC produccion.cambiar_estado_lote @actor_id=@a,@lote_id=@l,@accion='INICIAR',@nota=N'prueba dec121 inicio',@instante='2027-01-02 13:55';
  IF @p1 > 0 BEGIN
    INSERT red.LecturasNodo5Min(instante,caja_num,recibido_en,reconexiones,seg_sin_red,uptime_s,cola,modbus_errores,origen,piezas) VALUES('2027-01-02 14:00',10,'2027-01-02 14:00',0,0,0,0,0,2,1);
    INSERT red.LecturasNodo5Min(instante,caja_num,recibido_en,reconexiones,seg_sin_red,uptime_s,cola,modbus_errores,origen,piezas)
    SELECT DATEADD(MINUTE,5*k.n,'2027-01-02 14:00'),10,'2027-01-02 14:00',0,0,0,0,0,2,CASE WHEN k.n=12 THEN @p1-(@p1/12)*11 ELSE @p1/12 END FROM (VALUES(1),(2),(3),(4),(5),(6),(7),(8),(9),(10),(11),(12)) k(n);
  END
END
GO
DECLARE @rv TABLE(caso VARCHAR(200), esperado VARCHAR(200), obtenido VARCHAR(300));
-- ===== CASOS 1, 2, 7, 4 (lote 1279 = 10.500 piezas: necesidad 1890, umbral 0, area 0.18) =====
DECLARE @a UNIQUEIDENTIFIER='123B483E-F36B-1410-8D9B-00DC4E3E9560', @f VARCHAR(40), @x VARCHAR(200);
DECLARE @t TABLE(lote_id INT,codigo VARCHAR(20),sistema_id SMALLINT,tipo VARCHAR(8),inicio DATETIME2(0),fin DATETIME2(0),pt DECIMAL(14,0),ph DECIMAL(14,0),phr DECIMAL(14,0));
BEGIN TRY
  BEGIN TRAN;
  EXEC produccion.modificar_programa @actor_id=@a,@programa_id=47,@motivo=N'prueba dec121 piezas',@cambios=N'[{"lote_id":1279,"m2_necesidad":1890,"umbral_pct":0}]';
  EXEC #sx 1279, 1199;
  -- horas posteriores: 15-16h: 2400; 17-18h: 1800; 18-19h: 600 (hora mala)
  INSERT red.LecturasNodo5Min(instante,caja_num,recibido_en,reconexiones,seg_sin_red,uptime_s,cola,modbus_errores,origen,piezas)
  SELECT DATEADD(MINUTE,5*k.n,s.h),10,s.h,0,0,0,0,0,2,s.p/12 FROM (VALUES(1),(2),(3),(4),(5),(6),(7),(8),(9),(10),(11),(12)) k(n)
  CROSS JOIN (VALUES(CAST('2027-01-02 15:00' AS DATETIME2),2400),(CAST('2027-01-02 17:00' AS DATETIME2),1800),(CAST('2027-01-02 18:00' AS DATETIME2),600)) s(h,p);
  INSERT @rv(caso,esperado,obtenido) SELECT 'piezas_total lote 1279','10500',CAST(CEILING(m2_esperados/0.18) AS VARCHAR(20)) FROM produccion.Lotes WHERE lote_id=1279;
  DECLARE @i INT=1; DECLARE @c TABLE(i INT,ahora DATETIME2(3),esp VARCHAR(16),nom VARCHAR(70));
  INSERT @c VALUES(1,'2027-01-02 15:00','2027-01-02 22:45','1 ejemplo 15:00 (1.200)'),(2,'2027-01-02 16:00','2027-01-02 18:52','1 ejemplo 16:00 (+2.400)'),
    (3,'2027-01-02 17:00','2027-01-02 19:52','1 ejemplo 17:00 (sin piezas)'),(4,'2027-01-02 18:00','2027-01-02 20:50','1 ejemplo 18:00 (+1.800)'),
    (5,'2027-01-02 19:00','2027-01-03 02:30','2 hora mala 19:00 (+600, tasa 600)'),(6,'2027-01-02 20:00','2027-01-03 03:30','2 hora sin piezas 20:00 (se corre 1 h)');
  WHILE @i<=6 BEGIN
    DELETE @t; DECLARE @ah DATETIME2(3), @e VARCHAR(16), @nm VARCHAR(70);
    SELECT @ah=ahora,@e=esp,@nm=nom FROM @c WHERE i=@i;
    INSERT @t EXEC produccion.recalcular_fin_tentativo @ahora=@ah,@sistema_id=1;
    SELECT @f=CONVERT(VARCHAR(16),fin,120) FROM @t WHERE lote_id=1279;
    IF @i=1 INSERT @rv(caso,esperado,obtenido) SELECT '1 inicio_real = primer paquete con piezas (14:00), tras recalcular','2027-01-02 14:00',ISNULL(CONVERT(VARCHAR(16),inicio_real,120),'NULL') FROM produccion.Lotes WHERE lote_id=1279;
    INSERT @rv(caso,esperado,obtenido) VALUES('caso '+@nm,@e,@f);
    IF @i=4 BEGIN -- caso 4: cadena de los otros 3 lotes (duraciones 3667, 11520, 8640 min)
      INSERT @rv(caso,esperado,obtenido)
      SELECT '4 cadena a las 18:00 (inicio=fin anterior, duracion conservada)','1280:'+CONVERT(VARCHAR(16),a.fin_tentativo,120)+'+3667|1281=fin1280+11520|1282=fin1281+8640',
        '1280:'+CONVERT(VARCHAR(16),b.inicio_vigente,120)+'+'+CAST(DATEDIFF(MINUTE,b.inicio_vigente,b.fin_vigente) AS VARCHAR(8))+'|1281='+CASE WHEN c.inicio_vigente=b.fin_vigente THEN 'fin1280' ELSE 'MAL' END+'+'+CAST(DATEDIFF(MINUTE,c.inicio_vigente,c.fin_vigente) AS VARCHAR(8))
        +'|1282='+CASE WHEN d.inicio_vigente=c.fin_vigente THEN 'fin1281' ELSE 'MAL' END+'+'+CAST(DATEDIFF(MINUTE,d.inicio_vigente,d.fin_vigente) AS VARCHAR(8))
      FROM produccion.Lotes a, produccion.Lotes b, produccion.Lotes c, produccion.Lotes d WHERE a.lote_id=1279 AND b.lote_id=1280 AND c.lote_id=1281 AND d.lote_id=1282;
      -- el inicio de 1280 = fin de 1279
      INSERT @rv(caso,esperado,obtenido) SELECT '4 inicio 1280 = fin_tentativo 1279','SI',CASE WHEN b.inicio_vigente=a.fin_tentativo THEN 'SI' ELSE 'NO' END FROM produccion.Lotes a,produccion.Lotes b WHERE a.lote_id=1279 AND b.lote_id=1280;
    END
    SET @i+=1;
  END
  -- caso 7: inicio real inmutable: llega un paquete mas temprano (13:58) y se recalcula de nuevo
  INSERT red.LecturasNodo5Min(instante,caja_num,recibido_en,reconexiones,seg_sin_red,uptime_s,cola,modbus_errores,origen,piezas) VALUES('2027-01-02 13:58',10,'2027-01-02 13:58',0,0,0,0,0,2,50);
  DELETE @t; INSERT @t EXEC produccion.recalcular_fin_tentativo @ahora='2027-01-02 18:00',@sistema_id=1;
  INSERT @rv(caso,esperado,obtenido) SELECT '7 inicio_real inmutable (2da corrida con paquete 13:58)','2027-01-02 14:00 | fin 20:50',CONVERT(VARCHAR(16),l.inicio_real,120)+' | fin '+CONVERT(VARCHAR(5),l.fin_tentativo,108) FROM produccion.Lotes l WHERE lote_id=1279;
  -- caso 4b: cadena que pasa de mes (1281 dura 600 h)
  UPDATE produccion.Lotes SET duracion_estimada_h=600 WHERE lote_id=1281;
  DELETE @t; INSERT @t EXEC produccion.recalcular_fin_tentativo @ahora='2027-01-02 18:00',@sistema_id=1;
  INSERT @rv(caso,esperado,obtenido) SELECT '4b cadena pasa de mes: fin 1282 >= 2027-02-01 y 1282 inicia en fin 1281','SI | SI',CASE WHEN d.fin_vigente>='2027-02-01' THEN 'SI' ELSE 'NO '+CONVERT(VARCHAR(16),d.fin_vigente,120) END+' | '+CASE WHEN d.inicio_vigente=c.fin_vigente THEN 'SI' ELSE 'NO' END FROM produccion.Lotes c,produccion.Lotes d WHERE c.lote_id=1281 AND d.lote_id=1282;
  ROLLBACK;
END TRY BEGIN CATCH
  IF @@TRANCOUNT>0 ROLLBACK; INSERT @rv(caso,esperado,obtenido) VALUES('ERROR seccion 1/2/4/7','sin error',CAST(ERROR_NUMBER() AS VARCHAR(10))+' '+ERROR_MESSAGE()+' L'+CAST(ERROR_LINE() AS VARCHAR(8)));
END CATCH;
INSERT #r(caso,esperado,obtenido) SELECT caso,esperado,obtenido FROM @rv;
GO
DECLARE @rv TABLE(caso VARCHAR(200), esperado VARCHAR(200), obtenido VARCHAR(300));
-- ===== CASO 3: antes de la primera pieza (lote 1280, formato 52, 60 piezas/min en linea 1) =====
DECLARE @a UNIQUEIDENTIFIER='123B483E-F36B-1410-8D9B-00DC4E3E9560', @f VARCHAR(40);
DECLARE @t TABLE(lote_id INT,codigo VARCHAR(20),sistema_id SMALLINT,tipo VARCHAR(8),inicio DATETIME2(0),fin DATETIME2(0),pt DECIMAL(14,0),ph DECIMAL(14,0),phr DECIMAL(14,0));
BEGIN TRY
  BEGIN TRAN;
  EXEC #sx 1280, 0;
  DELETE @t; INSERT @t EXEC produccion.recalcular_fin_tentativo @ahora='2027-01-02 14:00',@sistema_id=1;
  INSERT @rv(caso,esperado,obtenido) SELECT '3 antes de 1a pieza: ahora + 220000/60 min (=3666)',CONVERT(VARCHAR(16),DATEADD(MINUTE,3666,'2027-01-02 14:00'),120),ISNULL(CONVERT(VARCHAR(16),fin,120),'NULL') FROM @t WHERE lote_id=1280;
  ROLLBACK;
END TRY BEGIN CATCH
  IF @@TRANCOUNT>0 ROLLBACK; INSERT @rv(caso,esperado,obtenido) VALUES('ERROR caso 3','sin error',CAST(ERROR_NUMBER() AS VARCHAR(10))+' '+ERROR_MESSAGE());
END CATCH;
INSERT #r(caso,esperado,obtenido) SELECT caso,esperado,obtenido FROM @rv;
GO
DECLARE @rv TABLE(caso VARCHAR(200), esperado VARCHAR(200), obtenido VARCHAR(300));
-- ===== CASO 5: FINALIZAR (lote 1279, 1200 piezas = 216 m2 censados al 15:30) =====
DECLARE @a UNIQUEIDENTIFIER='123B483E-F36B-1410-8D9B-00DC4E3E9560', @prod INT=(SELECT producto_id FROM produccion.Lotes WHERE lote_id=1279);
-- 5a PROGRAMADO + rotura calculada (150+30 -> 36)
BEGIN TRY
  BEGIN TRAN; EXEC #sx 1279,1199;
  EXEC produccion.cambiar_estado_lote @actor_id=@a,@lote_id=1279,@accion='FINALIZAR',@nota=N'prueba dec121 cierre',@instante='2027-01-02 15:30',@m2_primera=150,@m2_segunda=30,@siguiente_modo='PROGRAMADO';
  INSERT @rv(caso,esperado,obtenido) SELECT '5a FINALIZAR PROGRAMADO: 1279 TERMINADO, 1280 EN_PROCESO, rotura 36, tercera 0','TERMINADO|EN_PROCESO|36.00|0.00',
    a.estado+'|'+b.estado+'|'+CAST(k.m2_rotura AS VARCHAR(12))+'|'+CAST(k.m2_tercera AS VARCHAR(12)) FROM produccion.Lotes a,produccion.Lotes b,produccion.CorridasLote k WHERE a.lote_id=1279 AND b.lote_id=1280 AND k.lote_id=1279;
  INSERT @rv(caso,esperado,obtenido) SELECT '5a cadena sigue: 1281 inicio = fin_tentativo 1280','SI',CASE WHEN c.inicio_vigente=b.fin_tentativo THEN 'SI' ELSE 'NO '+ISNULL(CONVERT(VARCHAR(16),c.inicio_vigente,120),'NULL')+' vs '+ISNULL(CONVERT(VARCHAR(16),b.fin_tentativo,120),'NULL') END FROM produccion.Lotes b,produccion.Lotes c WHERE b.lote_id=1280 AND c.lote_id=1281;
  ROLLBACK;
END TRY BEGIN CATCH IF @@TRANCOUNT>0 ROLLBACK; INSERT @rv(caso,esperado,obtenido) VALUES('ERROR 5a','sin error',CAST(ERROR_NUMBER() AS VARCHAR(10))+' '+ERROR_MESSAGE()); END CATCH;
-- 5b OTRO sin accion_b: se salta 1280 (aplazado), arranca 1281
BEGIN TRY
  BEGIN TRAN; EXEC #sx 1279,1199;
  EXEC produccion.cambiar_estado_lote @actor_id=@a,@lote_id=1279,@accion='FINALIZAR',@nota=N'prueba dec121 cierre',@instante='2027-01-02 15:30',@m2_primera=150,@m2_segunda=30,@siguiente_modo='OTRO',@siguiente_lote_id=1281;
  INSERT @rv(caso,esperado,obtenido) SELECT '5b OTRO sin accion_b: 1281 EN_PROCESO; 1280 PROGRAMADO aplazado=1 y va despues de 1281','EN_PROCESO|PROGRAMADO|1|SI',
    c.estado+'|'+b.estado+'|'+CAST(b.aplazado AS VARCHAR(2))+'|'+CASE WHEN COALESCE(b.inicio_vigente,b.inicio_prog)>COALESCE(c.inicio_vigente,c.inicio_prog) THEN 'SI' ELSE 'NO' END FROM produccion.Lotes b,produccion.Lotes c WHERE b.lote_id=1280 AND c.lote_id=1281;
  ROLLBACK;
END TRY BEGIN CATCH IF @@TRANCOUNT>0 ROLLBACK; INSERT @rv(caso,esperado,obtenido) VALUES('ERROR 5b','sin error',CAST(ERROR_NUMBER() AS VARCHAR(10))+' '+ERROR_MESSAGE()); END CATCH;
-- 5b' OTRO con formato sin capacidad (1281, formato 54, linea 1): la cadena se recalcula con base COALESCE(fin_tentativo, fin_vigente, fin_prog) del lote en curso
BEGIN TRY
  BEGIN TRAN; EXEC #sx 1279,1199;
  EXEC produccion.cambiar_estado_lote @actor_id=@a,@lote_id=1279,@accion='FINALIZAR',@nota=N'prueba dec121 cierre',@instante='2027-01-02 15:30',@m2_primera=150,@m2_segunda=30,@siguiente_modo='OTRO',@siguiente_lote_id=1281;
  INSERT @rv(caso,esperado,obtenido) SELECT '5b'' formato sin capacidad: 1280 inicia en COALESCE(fin_tent,fin_vig,fin_prog) de 1281 y 1282 en fin de 1280',
    CONVERT(VARCHAR(16),COALESCE(c.fin_tentativo,c.fin_vigente,c.fin_prog),120)+' | SI',
    ISNULL(CONVERT(VARCHAR(16),b.inicio_vigente,120),'NULL')+' | '+CASE WHEN d.inicio_vigente=b.fin_vigente THEN 'SI' ELSE 'NO' END
    FROM produccion.Lotes b,produccion.Lotes c,produccion.Lotes d WHERE b.lote_id=1280 AND c.lote_id=1281 AND d.lote_id=1282;
  ROLLBACK;
END TRY BEGIN CATCH IF @@TRANCOUNT>0 ROLLBACK; INSERT @rv(caso,esperado,obtenido) VALUES('ERROR 5b''','sin error',CAST(ERROR_NUMBER() AS VARCHAR(10))+' '+ERROR_MESSAGE()); END CATCH;
-- 5c NUEVO (formato 52): lote nuevo EN_PROCESO, los demas siguen y corren en cadena
BEGIN TRY
  BEGIN TRAN; EXEC #sx 1279,1199;
  EXEC produccion.cambiar_estado_lote @actor_id=@a,@lote_id=1279,@accion='FINALIZAR',@nota=N'prueba dec121 cierre',@instante='2027-01-02 15:30',@m2_primera=150,@m2_segunda=30,@siguiente_modo='NUEVO',@nuevo_producto_id=@prod,@nuevo_m2=1000,@nuevo_formato_id=52;
  INSERT @rv(caso,esperado,obtenido) SELECT '5c NUEVO: lote FUERA_PROGRAMA EN_PROCESO; 3 PROGRAMADO siguen; 1280 inicia en fin del nuevo','FUERA_PROGRAMA|EN_PROCESO|3|SI',
    n.origen_lote+'|'+n.estado+'|'+CAST((SELECT COUNT(*) FROM produccion.Lotes WHERE sistema_id=1 AND programa_id=47 AND estado='PROGRAMADO') AS VARCHAR(3))+'|'+CASE WHEN b.inicio_vigente=n.fin_tentativo THEN 'SI' ELSE 'NO '+ISNULL(CONVERT(VARCHAR(16),b.inicio_vigente,120),'NULL')+' vs '+ISNULL(CONVERT(VARCHAR(16),n.fin_tentativo,120),'NULL') END
    FROM produccion.Lotes n,produccion.Lotes b WHERE n.sistema_id=1 AND n.estado='EN_PROCESO' AND b.lote_id=1280;
  ROLLBACK;
END TRY BEGIN CATCH IF @@TRANCOUNT>0 ROLLBACK; INSERT @rv(caso,esperado,obtenido) VALUES('ERROR 5c','sin error',CAST(ERROR_NUMBER() AS VARCHAR(10))+' '+ERROR_MESSAGE()); END CATCH;
-- 5d FINALIZAR sin piezas
BEGIN TRY
  BEGIN TRAN; EXEC #sx 1279,0;
  EXEC produccion.cambiar_estado_lote @actor_id=@a,@lote_id=1279,@accion='FINALIZAR',@nota=N'prueba dec121 cierre',@instante='2027-01-02 15:30',@m2_primera=0,@m2_segunda=0;
  INSERT @rv(caso,esperado,obtenido) SELECT '5d FINALIZAR sin piezas: TERMINADO, inicio_real NULL, rotura 0','TERMINADO|NULL|0.00',a.estado+'|'+ISNULL(CONVERT(VARCHAR(16),a.inicio_real,120),'NULL')+'|'+CAST(k.m2_rotura AS VARCHAR(12)) FROM produccion.Lotes a,produccion.CorridasLote k WHERE a.lote_id=1279 AND k.lote_id=1279;
  ROLLBACK;
END TRY BEGIN CATCH IF @@TRANCOUNT>0 ROLLBACK; INSERT @rv(caso,esperado,obtenido) VALUES('ERROR 5d','sin error',CAST(ERROR_NUMBER() AS VARCHAR(10))+' '+ERROR_MESSAGE()); END CATCH;
-- 5e rotura minima 0 (primera 300 > censado 216)
BEGIN TRY
  BEGIN TRAN; EXEC #sx 1279,1199;
  EXEC produccion.cambiar_estado_lote @actor_id=@a,@lote_id=1279,@accion='FINALIZAR',@nota=N'prueba dec121 cierre',@instante='2027-01-02 15:30',@m2_primera=300,@m2_segunda=0;
  INSERT @rv(caso,esperado,obtenido) SELECT '5e rotura minima 0 (primera 300 > censado 216)','0.00',CAST(m2_rotura AS VARCHAR(12)) FROM produccion.CorridasLote WHERE lote_id=1279;
  ROLLBACK;
END TRY BEGIN CATCH IF @@TRANCOUNT>0 ROLLBACK; INSERT @rv(caso,esperado,obtenido) VALUES('ERROR 5e','sin error',CAST(ERROR_NUMBER() AS VARCHAR(10))+' '+ERROR_MESSAGE()); END CATCH;
-- 5f tercera > 0 -> 50400
BEGIN TRY
  BEGIN TRAN; EXEC #sx 1279,1199;
  EXEC produccion.cambiar_estado_lote @actor_id=@a,@lote_id=1279,@accion='FINALIZAR',@nota=N'prueba dec121 cierre',@instante='2027-01-02 15:30',@m2_primera=100,@m2_segunda=0,@m2_tercera=5;
  INSERT @rv(caso,esperado,obtenido) VALUES('5f tercera>0','error 50400','SIN ERROR');
  ROLLBACK;
END TRY BEGIN CATCH IF @@TRANCOUNT>0 ROLLBACK; INSERT @rv(caso,esperado,obtenido) VALUES('5f tercera>0','error 50400','error '+CAST(ERROR_NUMBER() AS VARCHAR(10))); END CATCH;
INSERT #r(caso,esperado,obtenido) SELECT caso,esperado,obtenido FROM @rv;
GO
DECLARE @rv TABLE(caso VARCHAR(200), esperado VARCHAR(200), obtenido VARCHAR(300));
-- ===== CASO 6: modificar_programa / cargar_programa =====
DECLARE @a UNIQUEIDENTIFIER='123B483E-F36B-1410-8D9B-00DC4E3E9560';
BEGIN TRY
  BEGIN TRAN;
  EXEC produccion.modificar_programa @actor_id=@a,@programa_id=47,@motivo=N'prueba dec121 acepta',@cambios=N'[{"lote_id":1279,"m2_necesidad":1000,"umbral_pct":5}]';
  INSERT @rv(caso,esperado,obtenido) SELECT '6 modificar acepta m2_necesidad+umbral (1000, 5% -> 1050)','1000.00|5.00|1050.00',CAST(m2_necesidad AS VARCHAR(12))+'|'+CAST(umbral_pct AS VARCHAR(12))+'|'+CAST(m2_esperados AS VARCHAR(12)) FROM produccion.Lotes WHERE lote_id=1279;
  ROLLBACK;
END TRY BEGIN CATCH IF @@TRANCOUNT>0 ROLLBACK; INSERT @rv(caso,esperado,obtenido) VALUES('6 modificar acepta','ok','error '+CAST(ERROR_NUMBER() AS VARCHAR(10))+' '+ERROR_MESSAGE()); END CATCH;
BEGIN TRY BEGIN TRAN;
  EXEC produccion.modificar_programa @actor_id=@a,@programa_id=47,@motivo=N'prueba dec121 rechaza',@cambios=N'[{"lote_id":1279,"m2_stock":100}]';
  INSERT @rv(caso,esperado,obtenido) VALUES('6 modificar rechaza m2_stock','error 50400','SIN ERROR'); ROLLBACK;
END TRY BEGIN CATCH IF @@TRANCOUNT>0 ROLLBACK; INSERT @rv(caso,esperado,obtenido) VALUES('6 modificar rechaza m2_stock','error 50400','error '+CAST(ERROR_NUMBER() AS VARCHAR(10))); END CATCH;
BEGIN TRY BEGIN TRAN;
  EXEC produccion.modificar_programa @actor_id=@a,@programa_id=47,@motivo=N'prueba dec121 rechaza',@cambios=N'[{"lote_id":1279,"m2_programados":999}]';
  INSERT @rv(caso,esperado,obtenido) VALUES('6 modificar rechaza m2_programados','error 50400','SIN ERROR'); ROLLBACK;
END TRY BEGIN CATCH IF @@TRANCOUNT>0 ROLLBACK; INSERT @rv(caso,esperado,obtenido) VALUES('6 modificar rechaza m2_programados','error 50400','error '+CAST(ERROR_NUMBER() AS VARCHAR(10))); END CATCH;
BEGIN TRY BEGIN TRAN;
  EXEC produccion.modificar_programa @actor_id=@a,@programa_id=47,@motivo=N'prueba dec121 rechaza',@cambios=N'[{"lote_id":1279,"linea":"2"}]';
  INSERT @rv(caso,esperado,obtenido) VALUES('6 modificar rechaza linea','error 50400','SIN ERROR'); ROLLBACK;
END TRY BEGIN CATCH IF @@TRANCOUNT>0 ROLLBACK; INSERT @rv(caso,esperado,obtenido) VALUES('6 modificar rechaza linea','error 50400','error '+CAST(ERROR_NUMBER() AS VARCHAR(10))); END CATCH;
-- cargar_programa: fila con stock; m2_esperados = necesidad x (1+umbral) (sin restar stock)
BEGIN TRY BEGIN TRAN;
  DECLARE @pn NVARCHAR(100)=(SELECT TOP 1 p.nombre FROM produccion.Productos p JOIN produccion.Lotes l ON l.producto_id=p.producto_id WHERE l.lote_id=1279);
  DECLARE @js NVARCHAR(MAX)=(SELECT 1 AS fila,@pn AS producto,'60x60' AS formato,'1' AS linea,'01/03/2027 06:00' AS inicio,'05/03/2027 06:00' AS fin,'20000' AS m2,'20000' AS m2_necesidad,'5000' AS m2_stock,'10' AS umbral_pct FOR JSON PATH);
  EXEC produccion.cargar_programa @actor_id=@a,@filas=@js,@confirmar=1,@mes='2027-03-01';
  INSERT @rv(caso,esperado,obtenido) SELECT '6 cargar_programa m2 sin stock (nec 20000, stock 5000, 10% -> 22000)','22000.00',CAST(m2_esperados AS VARCHAR(14)) FROM produccion.Lotes WHERE creado_en>=DATEADD(MINUTE,-5,SYSUTCDATETIME()) AND m2_necesidad=20000 AND sistema_id=1;
  ROLLBACK;
END TRY BEGIN CATCH IF @@TRANCOUNT>0 ROLLBACK; INSERT @rv(caso,esperado,obtenido) VALUES('6 cargar_programa','22000.00','error '+CAST(ERROR_NUMBER() AS VARCHAR(10))+' '+ERROR_MESSAGE()); END CATCH;
INSERT #r(caso,esperado,obtenido) SELECT caso,esperado,obtenido FROM @rv;
GO
SELECT 'R|'+CAST(n AS VARCHAR(3))+'|'+caso+'|'+esperado+'|'+obtenido+'|'+CASE WHEN esperado=obtenido OR (esperado LIKE 'error 5%' AND obtenido=esperado) THEN 'OK' ELSE 'FALLO' END FROM #r ORDER BY n;
DROP PROCEDURE #sx;

GO