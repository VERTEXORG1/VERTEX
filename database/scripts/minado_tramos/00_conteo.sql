-- 00_conteo.sql: SOLO LECTURA. Prueba de INDEPENDENCIA: cuenta y suma de control de TODO lo que NO es del alcance (lecturas, eventos, sesiones, paros, cambios de estado de las demas tomas -otros MT, CEROS, otras lineas-
-- y los medidores de las lineas fuera del alcance), mas las lecturas PREVIAS de los MT del alcance (<= su desde: no se tocan). Se corre con ETIQ=antes y ETIQ=despues; corre.sh exige que la linea «CONTEO FUERA» sea igual.
SET NOCOUNT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
--#INCLUDE plan.inc.sql
SELECT '# CONTEO FUERA lecturas=' + CAST((SELECT COUNT(*) FROM dbo.LecturasInversor5min li WHERE li.toma_num NOT IN (SELECT toma_num FROM #mt)) AS VARCHAR(12))
     + ' chk=' + CAST((SELECT CHECKSUM_AGG(CHECKSUM(li.toma_num, li.instante, li.seg_marcha, li.corr_prom_ca, li.temp_motor_prom_dc, li.energia_wh, li.equipo_num)) FROM dbo.LecturasInversor5min li WHERE li.toma_num NOT IN (SELECT toma_num FROM #mt)) AS VARCHAR(20))
     + ' previas_alcance=' + CAST((SELECT COUNT(*) FROM dbo.LecturasInversor5min li JOIN #mt m ON m.toma_num = li.toma_num WHERE li.instante <= m.d) AS VARCHAR(12))
     + ' previas_chk=' + CAST((SELECT CHECKSUM_AGG(CHECKSUM(li.toma_num, li.instante, li.seg_marcha, li.corr_prom_ca, li.energia_wh)) FROM dbo.LecturasInversor5min li JOIN #mt m ON m.toma_num = li.toma_num WHERE li.instante <= m.d) AS VARCHAR(20))
     + ' eventos=' + CAST((SELECT COUNT(*) FROM dbo.EventosInversor e WHERE e.toma_num NOT IN (SELECT toma_num FROM #mt)) AS VARCHAR(12))
     + ' sesiones=' + CAST((SELECT COUNT(*) FROM dbo.SesionesMarcha s WHERE s.toma_num NOT IN (SELECT toma_num FROM #mt)) AS VARCHAR(12))
     + ' sesiones_chk=' + CAST((SELECT CHECKSUM_AGG(CHECKSUM(s.sesion_id, s.fin, s.fin_motivo, s.seg_marcha, s.estado)) FROM dbo.SesionesMarcha s WHERE s.toma_num NOT IN (SELECT toma_num FROM #mt)) AS VARCHAR(20))
     + ' paros=' + CAST((SELECT COUNT(*) FROM dbo.Paros p WHERE p.toma_id IS NULL OR p.toma_id NOT IN (SELECT toma_id FROM #mt)) AS VARCHAR(12))
     + ' cambios_estado=' + CAST((SELECT COUNT(*) FROM dbo.CambiosEstado ce WHERE ce.toma_id IS NULL OR ce.toma_id NOT IN (SELECT toma_id FROM #mt)) AS VARCHAR(12))
     + ' cambios_chk=' + CAST((SELECT CHECKSUM_AGG(CHECKSUM(ce.cambio_id, ce.estado)) FROM dbo.CambiosEstado ce WHERE ce.toma_id IS NULL OR ce.toma_id NOT IN (SELECT toma_id FROM #mt)) AS VARCHAR(20))
     + ' medidor=' + CAST((SELECT COUNT(*) FROM dbo.LecturasMedidorEnergia x JOIN dbo.MedidoresEnergia m ON m.medidor_id = x.medidor_id JOIN dbo.Lineas l ON l.linea_id = m.linea_id WHERE l.numero NOT IN (SELECT DISTINCT linea FROM #mt)) AS VARCHAR(12))
     + ' medidor_kwh=' + CAST((SELECT ISNULL(SUM(x.kwh), 0) FROM dbo.LecturasMedidorEnergia x JOIN dbo.MedidoresEnergia m ON m.medidor_id = x.medidor_id JOIN dbo.Lineas l ON l.linea_id = m.linea_id WHERE l.numero NOT IN (SELECT DISTINCT linea FROM #mt)) AS VARCHAR(30));
