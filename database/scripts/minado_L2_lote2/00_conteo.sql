-- 00_conteo.sql: SOLO LECTURA. Cuenta TODAS las filas de L3, L5 y L6 (no se tocan en este minado) para compararlas antes y despues. Se corre con ETIQ=antes y ETIQ=despues.
SET NOCOUNT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @tomas TABLE (toma_id UNIQUEIDENTIFIER PRIMARY KEY, toma_num SMALLINT);
DECLARE @lineas TABLE (linea_id UNIQUEIDENTIFIER PRIMARY KEY);
INSERT @lineas SELECT linea_id FROM dbo.Lineas WHERE numero IN (3, 5, 6);
INSERT @tomas SELECT tm.toma_id, tm.toma_num FROM dbo.Tomas tm JOIN dbo.CajasInversores c ON c.caja_id = tm.caja_id WHERE c.linea IN (3, 5, 6);
SELECT '# CONTEO L356 $(ETIQ) lecturas=' + CAST((SELECT COUNT(*) FROM dbo.LecturasInversor5min li JOIN @tomas t ON t.toma_num = li.toma_num) AS VARCHAR(12))
     + ' eventos=' + CAST((SELECT COUNT(*) FROM dbo.EventosInversor e JOIN @tomas t ON t.toma_num = e.toma_num) AS VARCHAR(12))
     + ' sesiones=' + CAST((SELECT COUNT(*) FROM dbo.SesionesMarcha s JOIN @tomas t ON t.toma_num = s.toma_num) AS VARCHAR(12))
     + ' paros=' + CAST((SELECT COUNT(*) FROM dbo.Paros p WHERE p.linea_id IN (SELECT linea_id FROM @lineas) OR p.toma_id IN (SELECT toma_id FROM @tomas)) AS VARCHAR(12))
     + ' cambios_estado=' + CAST((SELECT COUNT(*) FROM dbo.CambiosEstado ce WHERE ce.toma_id IN (SELECT toma_id FROM @tomas)) AS VARCHAR(12))
     + ' lotes=' + CAST((SELECT COUNT(*) FROM dbo.ProduccionLotes WHERE linea IN (3, 5, 6)) AS VARCHAR(12))
     + ' medidor=' + CAST((SELECT COUNT(*) FROM dbo.LecturasMedidorEnergia x JOIN dbo.MedidoresEnergia m ON m.medidor_id = x.medidor_id WHERE m.linea_id IN (SELECT linea_id FROM @lineas)) AS VARCHAR(12));
