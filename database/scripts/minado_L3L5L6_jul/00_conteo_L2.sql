-- 00_conteo_L2.sql: SOLO LECTURA. Cuenta las filas de julio de la linea 2 (para comprobar que el minado de L3/L5/L6 no las cambio). Se corre con ETIQ=antes y ETIQ=despues y se comparan.
SET NOCOUNT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @t0 DATETIME2(0) = '2026-07-01T05:00:00', @t1 DATETIME2(0) = '2026-08-01T05:00:00', @l2 UNIQUEIDENTIFIER = (SELECT linea_id FROM dbo.Lineas WHERE numero = 2);
SELECT '# L2 $(ETIQ) lecturas=' + CAST((SELECT COUNT(*) FROM dbo.LecturasInversor5min li JOIN dbo.Tomas tm ON tm.toma_num = li.toma_num JOIN dbo.CajasInversores c ON c.caja_id = tm.caja_id WHERE c.linea = 2 AND li.instante > @t0 AND li.instante <= @t1) AS VARCHAR(12))
     + ' eventos=' + CAST((SELECT COUNT(*) FROM dbo.EventosInversor e JOIN dbo.Tomas tm ON tm.toma_num = e.toma_num JOIN dbo.CajasInversores c ON c.caja_id = tm.caja_id WHERE c.linea = 2 AND e.instante > @t0 AND e.instante <= @t1) AS VARCHAR(12))
     + ' sesiones=' + CAST((SELECT COUNT(*) FROM dbo.SesionesMarcha s JOIN dbo.Tomas tm ON tm.toma_num = s.toma_num JOIN dbo.CajasInversores c ON c.caja_id = tm.caja_id WHERE c.linea = 2 AND s.inicio >= @t0 AND s.inicio < @t1) AS VARCHAR(12))
     + ' paros=' + CAST((SELECT COUNT(*) FROM dbo.Paros p WHERE p.inicio >= @t0 AND p.inicio < @t1 AND (p.linea_id = @l2 OR p.toma_id IN (SELECT tm.toma_id FROM dbo.Tomas tm JOIN dbo.CajasInversores c ON c.caja_id = tm.caja_id WHERE c.linea = 2))) AS VARCHAR(12))
     + ' cambios_estado=' + CAST((SELECT COUNT(*) FROM dbo.CambiosEstado ce WHERE ce.detectado_en >= @t0 AND ce.detectado_en < @t1 AND ce.toma_id IN (SELECT tm.toma_id FROM dbo.Tomas tm JOIN dbo.CajasInversores c ON c.caja_id = tm.caja_id WHERE c.linea = 2)) AS VARCHAR(12))
     + ' lotes=' + CAST((SELECT COUNT(*) FROM dbo.ProduccionLotes WHERE linea = 2 AND inicio_prog >= @t0 AND inicio_prog < @t1) AS VARCHAR(12));
