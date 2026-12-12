-- 60_comprobacion.sql (minado de tramos): SOLO LECTURA. Por MT del alcance: lecturas del rango vs esperadas, hueco maximo (debe ser 5 min, tambien en la union con lo previo), sesiones, paros, y % de la regla del 30 % acumulado desde el 01/07
-- (marca = temp > 65,0 C o corriente > 2,40 A, conservador frente al umbral 2,5 A), mas ventanas por tipo de evento (T temperatura, C corriente, P sobrecarga/potencia). El conteo de independencia lo compara corre.sh (00_conteo).
SET NOCOUNT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
--#INCLUDE plan.inc.sql
IF NOT EXISTS (SELECT 1 FROM #mt) BEGIN PRINT '# 60 sin tramos en el alcance'; RETURN; END
SELECT m.cod, m.linea, m.toma_num, m.d, m.h, m.equipo_id,
       (SELECT COUNT(*) FROM dbo.LecturasInversor5min li WHERE li.toma_num = m.toma_num AND li.instante > m.d AND li.instante <= m.h) AS n,
       DATEDIFF(MINUTE, m.d, m.h) / @cad AS esperadas
INTO #r30 FROM #mt m;
SELECT '# TRAMO ' + r.cod + ' L' + CAST(r.linea AS VARCHAR(2)) + ': lecturas=' + CAST(r.n AS VARCHAR(9)) + '/' + CAST(r.esperadas AS VARCHAR(9)) + CASE WHEN r.n = r.esperadas THEN '' ELSE ' (distinto: linea no ACTIVA parte del rango o FALLA)' END
     + ' hueco_max_min=' + CAST((SELECT MAX(g) FROM (SELECT DATEDIFF(MINUTE, LAG(li.instante) OVER (ORDER BY li.instante), li.instante) AS g FROM dbo.LecturasInversor5min li WHERE li.toma_num = r.toma_num AND li.instante >= r.d AND li.instante <= r.h) q) AS VARCHAR(9))
     + ' sesiones_total=' + CAST((SELECT COUNT(*) FROM dbo.SesionesMarcha s WHERE s.toma_num = r.toma_num) AS VARCHAR(5))
     + ' sesiones_abiertas=' + CAST((SELECT COUNT(*) FROM dbo.SesionesMarcha s WHERE s.toma_num = r.toma_num AND s.fin IS NULL) AS VARCHAR(5))
     + ' sesiones_iniciadas_en_rango=' + CAST((SELECT COUNT(*) FROM dbo.SesionesMarcha s WHERE s.toma_num = r.toma_num AND s.inicio > r.d) AS VARCHAR(5))
     + ' paros=' + CAST((SELECT COUNT(*) FROM dbo.Paros p WHERE p.toma_id = (SELECT toma_id FROM #mt x WHERE x.cod = r.cod) AND p.inicio >= r.d) AS VARCHAR(5))
FROM #r30 r ORDER BY r.cod;
SELECT '# REGLA30 ' + q.cod + ' acumulado ' + CAST(CAST(q.mk * 100.0 / NULLIF(q.enc, 0) AS DECIMAL(6, 2)) AS VARCHAR(10)) + ' % (' + CAST(q.mk AS VARCHAR(9)) + ' de ' + CAST(q.enc AS VARCHAR(9)) + ')  T=' + CAST(q.t AS VARCHAR(9)) + ' C=' + CAST(q.c AS VARCHAR(9)) + ' P=' + CAST(q.p AS VARCHAR(9))
       + CASE WHEN q.mk * 100.0 / NULLIF(q.enc, 0) >= 30 THEN '  FALLA: pasa de 30 %' ELSE '  OK' END
FROM (SELECT r.cod, SUM(CASE WHEN li.seg_marcha > 0 THEN 1 ELSE 0 END) AS enc,
             SUM(CASE WHEN li.seg_marcha > 0 AND (li.temp_motor_prom_dc > 650 OR li.corr_prom_ca > 240) THEN 1 ELSE 0 END) AS mk,
             SUM(CASE WHEN li.seg_marcha > 0 AND li.temp_motor_prom_dc > 650 THEN 1 ELSE 0 END) AS t,
             SUM(CASE WHEN li.seg_marcha > 0 AND li.corr_prom_ca > 240 THEN 1 ELSE 0 END) AS c,
             SUM(CASE WHEN li.seg_marcha > 0 AND li.sobrecarga_max_dpct > 0 THEN 1 ELSE 0 END) AS p
      FROM #r30 r JOIN dbo.LecturasInversor5min li ON li.toma_num = r.toma_num AND li.instante > '2026-07-01T05:00:00' AND li.instante <= r.h GROUP BY r.cod) q ORDER BY q.cod;
