-- 40_estado.sql: SOLO LECTURA. Conteos de julio (ETIQ = antes / despues): interrupciones, paros, avisos de estado y errores del minado por codigo y estado.
SET NOCOUNT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
SELECT '# estado $(ETIQ) interrupciones ' + i.alcance + '/' + i.clase + ' total=' + CAST(COUNT(*) AS VARCHAR(9)) + ' abiertas=' + CAST(SUM(CASE WHEN i.fin IS NULL THEN 1 ELSE 0 END) AS VARCHAR(9))
FROM dbo.InterrupcionesEnergiaRed i GROUP BY i.alcance, i.clase ORDER BY i.alcance, i.clase;
SELECT '# estado $(ETIQ) paros total=' + CAST(COUNT(*) AS VARCHAR(9)) + ' abiertos=' + CAST(SUM(CASE WHEN fin IS NULL THEN 1 ELSE 0 END) AS VARCHAR(9))
     + ' enlazados_a_interrupcion=' + CAST(SUM(CASE WHEN interrupcion_id IS NOT NULL THEN 1 ELSE 0 END) AS VARCHAR(9)) + ' sesiones_sin_paro=' + CAST((SELECT COUNT(*) FROM dbo.SesionesMarcha WHERE paro_id IS NULL AND fin IS NOT NULL) AS VARCHAR(9))
FROM dbo.Paros;
SELECT '# estado $(ETIQ) cambios_estado ' + tipo + ' ' + estado + ' = ' + CAST(COUNT(*) AS VARCHAR(9)) FROM dbo.CambiosEstado WHERE tipo IN ('SIN_DATOS', 'SONDA') GROUP BY tipo, estado ORDER BY tipo, estado;
SELECT '# estado $(ETIQ) errores 2026-07 ' + e.Codigo + ' (' + e.Estado + ') = ' + CAST(COUNT(*) AS VARCHAR(9))
FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId JOIN dbo.MinadoCorrida k ON k.CorridaId = f.CorridaId
WHERE CONVERT(VARCHAR(7), k.Mes, 120) = '2026-07' GROUP BY e.Codigo, e.Estado ORDER BY e.Codigo, e.Estado;
SELECT '# estado $(ETIQ) corte de linea ' + CAST(l.numero AS VARCHAR(3)) + ' = ' + CONVERT(VARCHAR(19), k.corte, 120) FROM dbo.fn_vx_corte_lineas() k JOIN dbo.Lineas l ON l.linea_id = k.linea_id ORDER BY l.numero;
