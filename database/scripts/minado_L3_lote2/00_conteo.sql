-- 00_conteo.sql: SOLO LECTURA. Cuenta TODAS las filas de L2, L5 y L6 (no se tocan en este minado de L3) para compararlas antes y despues, incluido el SELLO por mes del lote 2 de L2 y de L5/L6
-- (ProduccionLoteMes y ProduccionLoteEquipo: filas y sumas de horas/kwh/m2). Se corre con ETIQ=antes y ETIQ=despues. corre.sh exige que las dos lineas «CONTEO L256» sean iguales.
SET NOCOUNT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @tomas TABLE (toma_id UNIQUEIDENTIFIER PRIMARY KEY, toma_num SMALLINT);
DECLARE @lineas TABLE (linea_id UNIQUEIDENTIFIER PRIMARY KEY);
DECLARE @lotes TABLE (lote_id INT PRIMARY KEY);
INSERT @lineas SELECT linea_id FROM dbo.Lineas WHERE numero IN (2, 5, 6);
INSERT @tomas SELECT tm.toma_id, tm.toma_num FROM dbo.Tomas tm JOIN dbo.CajasInversores c ON c.caja_id = tm.caja_id WHERE c.linea IN (2, 5, 6);
INSERT @lotes SELECT lote_id FROM dbo.ProduccionLotes WHERE linea IN (2, 5, 6);
SELECT '# CONTEO L256 $(ETIQ) lecturas=' + CAST((SELECT COUNT(*) FROM dbo.LecturasInversor5min li JOIN @tomas t ON t.toma_num = li.toma_num) AS VARCHAR(12))
     + ' eventos=' + CAST((SELECT COUNT(*) FROM dbo.EventosInversor e JOIN @tomas t ON t.toma_num = e.toma_num) AS VARCHAR(12))
     + ' sesiones=' + CAST((SELECT COUNT(*) FROM dbo.SesionesMarcha s JOIN @tomas t ON t.toma_num = s.toma_num) AS VARCHAR(12))
     + ' paros=' + CAST((SELECT COUNT(*) FROM dbo.Paros p WHERE p.linea_id IN (SELECT linea_id FROM @lineas) OR p.toma_id IN (SELECT toma_id FROM @tomas)) AS VARCHAR(12))
     + ' cambios_estado=' + CAST((SELECT COUNT(*) FROM dbo.CambiosEstado ce WHERE ce.toma_id IN (SELECT toma_id FROM @tomas)) AS VARCHAR(12))
     + ' lotes=' + CAST((SELECT COUNT(*) FROM @lotes) AS VARCHAR(12))
     + ' medidor=' + CAST((SELECT COUNT(*) FROM dbo.LecturasMedidorEnergia x JOIN dbo.MedidoresEnergia m ON m.medidor_id = x.medidor_id WHERE m.linea_id IN (SELECT linea_id FROM @lineas)) AS VARCHAR(12))
     + ' medidor_kwh=' + CAST((SELECT ISNULL(SUM(x.kwh), 0) FROM dbo.LecturasMedidorEnergia x JOIN dbo.MedidoresEnergia m ON m.medidor_id = x.medidor_id WHERE m.linea_id IN (SELECT linea_id FROM @lineas)) AS VARCHAR(20))
     + ' lote_mes=' + CAST((SELECT COUNT(*) FROM dbo.ProduccionLoteMes lm JOIN @lotes l ON l.lote_id = lm.lote_id) AS VARCHAR(12))
     + ' lote_mes_sumas=' + CAST((SELECT ISNULL(SUM(lm.horas), 0) + ISNULL(SUM(lm.kwh), 0) + ISNULL(SUM(lm.piezas), 0) + ISNULL(SUM(lm.m2), 0) FROM dbo.ProduccionLoteMes lm JOIN @lotes l ON l.lote_id = lm.lote_id) AS VARCHAR(30))
     + ' lote_equipo=' + CAST((SELECT COUNT(*) FROM dbo.ProduccionLoteEquipo le JOIN @lotes l ON l.lote_id = le.lote_id) AS VARCHAR(12))
     + ' lote_equipo_kwh=' + CAST((SELECT ISNULL(SUM(le.kwh), 0) FROM dbo.ProduccionLoteEquipo le JOIN @lotes l ON l.lote_id = le.lote_id) AS VARCHAR(30));
