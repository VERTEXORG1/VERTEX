-- 70_resumen.sql (minado L2 lote A): resumen final. Solo lee.
SET NOCOUNT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
SELECT '# RESUMEN lote ' + l.codigo + ' (' + l.estado + ') inicio_real=' + ISNULL(CONVERT(VARCHAR(19), l.inicio_real, 120), N'NULL') + ' UTC fin_real=' + ISNULL(CONVERT(VARCHAR(19), l.fin_real, 120), N'NULL')
     + ' UTC piezas=' + ISNULL(CONVERT(VARCHAR(20), r.piezas_prom), N'NULL') + ' m2_calculado=' + ISNULL(CONVERT(VARCHAR(20), r.m2_prom), N'NULL')
     + ' m2_cerrado=' + ISNULL(CONVERT(VARCHAR(20), c.m2_digitado_primera + c.m2_digitado_segunda + ISNULL(c.m2_digitado_rotura, 0)), N'NULL')
     + ' kWh=' + ISNULL(CONVERT(VARCHAR(20), r.kwh), N'NULL') + ' horas=' + ISNULL(CONVERT(VARCHAR(20), r.horas), N'NULL')
FROM dbo.ProduccionLotes l
OUTER APPLY (SELECT TOP (1) t.tramo_id FROM dbo.ProduccionTramos t WHERE t.lote_id = l.lote_id ORDER BY t.numero) tt
OUTER APPLY dbo.fn_vx_produccion_tramo_resumen(tt.tramo_id) r
OUTER APPLY (SELECT TOP (1) x.* FROM dbo.ProduccionLoteCierre x WHERE x.lote_id = l.lote_id ORDER BY x.[version] DESC) c
WHERE l.linea = 2;
SELECT '# RESUMEN piezas del nodo L2-C10 guardadas=' + CAST(ISNULL(SUM(CAST(piezas AS BIGINT)), 0) AS VARCHAR(20)) + ' en ' + CAST(COUNT(*) AS VARCHAR(9)) + ' ventanas; CEROS con lecturas=' + CAST((SELECT COUNT(DISTINCT equipo_num) FROM dbo.LecturasInversor5min WHERE equipo_num IS NOT NULL) AS VARCHAR(9))
FROM dbo.LecturasPiezasNodo;
SELECT '# RESUMEN errores registrados en MinadoError (julio): ' + CAST(COUNT(*) AS VARCHAR(9)) + ' (abiertos ' + CAST(SUM(CASE WHEN e.Estado = 'ABIERTO' THEN 1 ELSE 0 END) AS VARCHAR(9)) + ')'
FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId JOIN dbo.MinadoCorrida k ON k.CorridaId = f.CorridaId WHERE CONVERT(VARCHAR(7), k.Mes, 120) = '2026-07';
SELECT '# RESUMEN MODO_DEMO_SIN_SELLO=' + CAST(ISNULL(dbo.fn_vx_modo_demo(), 0) AS VARCHAR(2)) + '; julio sin cierre de mes (ResumenMensualLinea/CompilacionesMensuales de julio: '
     + CAST((SELECT COUNT(*) FROM dbo.ResumenMensualLinea WHERE mes = '2026-07-01') + (SELECT COUNT(*) FROM dbo.CompilacionesMensuales WHERE mes = '2026-07-01') AS VARCHAR(9)) + ' filas)';
