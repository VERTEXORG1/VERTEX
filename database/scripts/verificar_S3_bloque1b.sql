/* verificar_S3_bloque1b.sql (F07 / S3 / bloque 1b). Solo LEE. Solo ASCII.
   Salida: OK|FALLO n descripcion y total. Uso: sqlcmd ... -d VERTEX_PRUEBA -b -f 65001 -I -W -i verificar_S3_bloque1b.sql */
SET NOCOUNT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo se verifica VERTEX_PRUEBA.', 1;
CREATE TABLE #r (n INT IDENTITY(1,1), d VARCHAR(160), esperado INT, real INT);
DECLARE @act TABLE (l INT PRIMARY KEY, n INT);
INSERT @act VALUES (1,20),(2,18),(3,16),(4,20),(5,14),(6,18);
-- tramos esperados (120) con linea, numero, activo esperado, caja, numero de punto, serie, equipo, motor
SELECT li.linea_id, tl.tramo_id, CAST(RIGHT(li.codigo,1) AS INT) AS l, CAST(RIGHT(tl.codigo,2) AS INT) AS t, tl.activo,
       CAST(li.codigo AS VARCHAR(4)) COLLATE DATABASE_DEFAULT AS lc, CAST(tl.codigo AS VARCHAR(4)) COLLATE DATABASE_DEFAULT AS tc
INTO #tr FROM dbo.TramosLinea tl JOIN dbo.Lineas li ON li.linea_id = tl.linea_id;
ALTER TABLE #tr ADD esp_activo BIT, caja VARCHAR(8) COLLATE DATABASE_DEFAULT, pnum TINYINT, serie VARCHAR(50) COLLATE DATABASE_DEFAULT, eq VARCHAR(30) COLLATE DATABASE_DEFAULT, mot VARCHAR(30) COLLATE DATABASE_DEFAULT;
UPDATE x SET esp_activo = CASE WHEN x.t <= a.n THEN 1 ELSE 0 END,
  caja = x.lc + '-C' + RIGHT('00' + CAST((x.t+1)/2 AS VARCHAR(2)),2), pnum = CASE WHEN x.t%2=1 THEN 3 ELSE 4 END,
  serie = 'GA500-' + x.lc + x.tc, eq = 'MT-' + RIGHT('000'+CAST((x.l-1)*20+x.t AS VARCHAR(3)),3), mot = 'M-MT-' + RIGHT('000'+CAST((x.l-1)*20+x.t AS VARCHAR(3)),3)
FROM #tr x JOIN @act a ON a.l = x.l;
INSERT #r SELECT 'tramos en total', 120, COUNT(*) FROM #tr;
INSERT #r SELECT 'tramos activos (106)', 106, COUNT(*) FROM dbo.TramosLinea WHERE activo = 1;
INSERT #r SELECT 'tramos inactivos (14)', 14, COUNT(*) FROM dbo.TramosLinea WHERE activo = 0;
INSERT #r SELECT 'tramos con activo distinto del esperado por linea', 0, COUNT(*) FROM #tr WHERE activo <> esp_activo;
INSERT #r SELECT 'activos por linea ' + lc + ' = ' + CAST(a.n AS VARCHAR(2)), a.n, (SELECT COUNT(*) FROM #tr y WHERE y.l = x.l AND y.activo = 1) FROM (SELECT DISTINCT l, lc FROM #tr) x JOIN @act a ON a.l = x.l;
INSERT #r SELECT 'cada tramo con punto activo en su caja y numero esperado (120)', 120, COUNT(*) FROM #tr x
  WHERE EXISTS (SELECT 1 FROM dbo.Tomas tm JOIN dbo.CajasInversores c ON c.caja_id = tm.caja_id WHERE c.codigo = x.caja AND tm.numero = x.pnum AND tm.activa = 1);
INSERT #r SELECT 'puntos 3/4 con guardamotor 1,6-2,5 A (120)', 120, COUNT(*) FROM dbo.Tomas WHERE numero IN (3,4) AND activa = 1 AND guardamotor = N'Guardamotor 1,6-2,5 A';
INSERT #r SELECT 'puntos 3/4 en total (sin duplicados ni sobrantes)', 120, COUNT(*) FROM dbo.Tomas WHERE numero IN (3,4);
INSERT #r SELECT 'puntos con numero fuera de 1-4', 0, COUNT(*) FROM dbo.Tomas WHERE numero NOT IN (1,2,3,4);
INSERT #r SELECT 'puntos 1 y 2 (CEROS, bloque 1) siguen: 120, activos', 120, COUNT(*) FROM dbo.Tomas WHERE numero IN (1,2) AND activa = 1;
INSERT #r SELECT 'puntos activos totales (240)', 240, COUNT(*) FROM dbo.Tomas WHERE activa = 1;
INSERT #r SELECT 'cajas con mas de 8 puntos', 0, COUNT(*) FROM (SELECT caja_id FROM dbo.Tomas GROUP BY caja_id HAVING COUNT(*) > 8) z;
INSERT #r SELECT 'cajas (60) con 4 puntos', 60, COUNT(*) FROM (SELECT caja_id FROM dbo.Tomas WHERE activa=1 GROUP BY caja_id HAVING COUNT(*) = 4) z;
-- inversores de tramo
INSERT #r SELECT 'inversores GA500 de tramo con vigente (120)', 120, COUNT(*) FROM #tr x JOIN dbo.Inversores v ON v.serie = x.serie
  JOIN dbo.TomaInversorHistorial h ON h.inversor_id = v.inversor_id AND h.hasta IS NULL;
INSERT #r SELECT 'inversores de tramo con mas de un vigente', 0, COUNT(*) FROM (SELECT h.inversor_id FROM dbo.TomaInversorHistorial h JOIN dbo.Inversores v ON v.inversor_id=h.inversor_id WHERE v.serie LIKE 'GA500-L_T__' AND h.hasta IS NULL GROUP BY h.inversor_id HAVING COUNT(*)>1) z;
INSERT #r SELECT 'vigente en el punto/caja esperado', 120, COUNT(*) FROM #tr x JOIN dbo.Inversores v ON v.serie = x.serie
  JOIN dbo.TomaInversorHistorial h ON h.inversor_id = v.inversor_id AND h.hasta IS NULL
  JOIN dbo.Tomas tm ON tm.toma_id = h.toma_id JOIN dbo.CajasInversores c ON c.caja_id = tm.caja_id AND c.codigo = x.caja AND tm.numero = x.pnum;
INSERT #r SELECT 'vigente con desde = 2026-07-01 00:00:00', 120, COUNT(*) FROM #tr x JOIN dbo.Inversores v ON v.serie = x.serie
  JOIN dbo.TomaInversorHistorial h ON h.inversor_id = v.inversor_id AND h.hasta IS NULL WHERE h.desde = '2026-07-01T00:00:00';
INSERT #r SELECT 'vigente con equipo MT-nnn esperado', 120, COUNT(*) FROM #tr x JOIN dbo.Inversores v ON v.serie = x.serie
  JOIN dbo.TomaInversorHistorial h ON h.inversor_id = v.inversor_id AND h.hasta IS NULL JOIN dbo.Equipos e ON e.equipo_id = h.equipo_id AND e.codigo = x.eq;
INSERT #r SELECT 'vigente con motor M-MT-nnn montado vigente en ese equipo', 120, COUNT(*) FROM #tr x JOIN dbo.Inversores v ON v.serie = x.serie
  JOIN dbo.TomaInversorHistorial h ON h.inversor_id = v.inversor_id AND h.hasta IS NULL JOIN dbo.Motores m ON m.motor_id = h.motor_id AND m.codigo = x.mot
  WHERE EXISTS (SELECT 1 FROM dbo.EquipoMotorHistorial emh WHERE emh.equipo_id = h.equipo_id AND emh.motor_id = h.motor_id AND emh.fecha_fin IS NULL);
INSERT #r SELECT 'un inversor vigente por punto (puntos con >1)', 0, COUNT(*) FROM (SELECT toma_id FROM dbo.TomaInversorHistorial WHERE hasta IS NULL GROUP BY toma_id HAVING COUNT(*)>1) z;
INSERT #r SELECT 'solapes de vigencia en un mismo punto', 0, COUNT(*) FROM dbo.TomaInversorHistorial a JOIN dbo.TomaInversorHistorial b ON a.toma_id = b.toma_id AND a.historial_id < b.historial_id
  AND a.desde < ISNULL(b.hasta,'9999-12-31') AND b.desde < ISNULL(a.hasta,'9999-12-31');
INSERT #r SELECT 'solapes de vigencia en un mismo inversor', 0, COUNT(*) FROM dbo.TomaInversorHistorial a JOIN dbo.TomaInversorHistorial b ON a.inversor_id = b.inversor_id AND a.historial_id < b.historial_id
  AND a.desde < ISNULL(b.hasta,'9999-12-31') AND b.desde < ISNULL(a.hasta,'9999-12-31');
INSERT #r SELECT 'TIH vigentes totales (120 CERO/sin CERO + 120 tramo)', 240, COUNT(*) FROM dbo.TomaInversorHistorial WHERE hasta IS NULL;
INSERT #r SELECT 'TIH vigentes de inversores de toma (no GA500-LxTnn) sin cambio: 120, desde 01/07', 120, COUNT(*) FROM dbo.TomaInversorHistorial h JOIN dbo.Inversores v ON v.inversor_id = h.inversor_id
  WHERE h.hasta IS NULL AND v.serie NOT LIKE 'GA500-L_T__' AND h.desde >= '2026-07-01' AND h.desde < '2026-08-01';
INSERT #r SELECT 'filas TIH totales (sin cierres ni reasignaciones: 240)', 240, COUNT(*) FROM dbo.TomaInversorHistorial;
INSERT #r SELECT 'inversores de toma de CERO ocupadas por CERO (84) siguen', 84, COUNT(*) FROM dbo.TomaInversorHistorial h JOIN dbo.Inversores v ON v.inversor_id=h.inversor_id WHERE h.hasta IS NULL AND v.serie NOT LIKE 'GA500-L_T__' AND h.equipo_id IS NOT NULL;
-- auditoria
DECLARE @m NVARCHAR(300) = N'Minado S3 bloque 1b tras la V031 (demo supuesto)';
INSERT #r SELECT 'auditoria TRAMO_GUARDAR con el motivo (14)', 14, COUNT(*) FROM dbo.Auditoria WHERE accion = 'TRAMO_GUARDAR' AND motivo = @m;
INSERT #r SELECT 'auditoria TOMA_AGREGAR con el motivo (120)', 120, COUNT(*) FROM dbo.Auditoria WHERE accion = 'TOMA_AGREGAR' AND motivo = @m;
INSERT #r SELECT 'auditoria INVERSOR_ASIGNAR_TOMA con el motivo (120)', 120, COUNT(*) FROM dbo.Auditoria WHERE accion = 'INVERSOR_ASIGNAR_TOMA' AND motivo = @m;
INSERT #r SELECT 'auditoria con el motivo, acciones distintas de las 3', 0, COUNT(*) FROM dbo.Auditoria WHERE motivo = @m AND accion NOT IN ('TRAMO_GUARDAR','TOMA_AGREGAR','INVERSOR_ASIGNAR_TOMA');
-- nada fuera
INSERT #r SELECT 'ProduccionLoteEquipo vacia', 0, COUNT(*) FROM dbo.ProduccionLoteEquipo;
INSERT #r SELECT 'lotes PROGRAMADO (38 de 38)', 38, COUNT(*) FROM dbo.ProduccionLotes WHERE estado = 'PROGRAMADO';
INSERT #r SELECT 'lotes en total', 38, COUNT(*) FROM dbo.ProduccionLotes;
INSERT #r SELECT 'LecturasInversor5min filas (749245: las del bloque 3 con las senales del bloque 4; 1b no agrega ni quita)', 749245, COUNT(*) FROM dbo.LecturasInversor5min;
SELECT CASE WHEN esperado = real THEN 'OK' ELSE 'FALLO' END + ' ' + CAST(n AS VARCHAR(3)) + ' ' + d + CASE WHEN esperado = real THEN '' ELSE ' (esperado=' + CAST(esperado AS VARCHAR(12)) + ' real=' + CAST(real AS VARCHAR(12)) + ')' END FROM #r ORDER BY n;
SELECT 'TOTAL OK=' + CAST(SUM(CASE WHEN esperado=real THEN 1 ELSE 0 END) AS VARCHAR(4)) + ' FALLO=' + CAST(SUM(CASE WHEN esperado<>real THEN 1 ELSE 0 END) AS VARCHAR(4)) FROM #r;
