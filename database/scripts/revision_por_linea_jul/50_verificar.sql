-- 50_verificar.sql: SOLO LECTURA. Comprueba que julio ya no tiene alarmas de lo no minado. Imprime «# RESULTADO: OK» o «# RESULTADO: FALLAS=n».
SET NOCOUNT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @f INT = 0, @n INT;
SELECT @n = COUNT(*) FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId JOIN dbo.MinadoCorrida k ON k.CorridaId = f.CorridaId
WHERE e.Estado = 'ABIERTO' AND e.Codigo IN ('INTERRUPCION_FIN_INVALIDO', 'INTERRUPCION_SIN_RESOLVER', 'PARO_SIN_FIN') AND CONVERT(VARCHAR(7), k.Mes, 120) = '2026-07';
PRINT '# verifica errores ABIERTOS de huecos / paros sin fin en julio = ' + CAST(@n AS VARCHAR(9)) + CASE WHEN @n = 0 THEN ' OK' ELSE ' FALLA' END; IF @n > 0 SET @f += 1;
SELECT @n = COUNT(*) FROM dbo.InterrupcionesEnergiaRed WHERE clase = 'ENERGIA_PLANTA' AND fin IS NULL;
PRINT '# verifica cortes de planta abiertos = ' + CAST(@n AS VARCHAR(9)) + CASE WHEN @n = 0 THEN ' OK' ELSE ' FALLA' END; IF @n > 0 SET @f += 1;
SELECT @n = COUNT(*) FROM dbo.InterrupcionesEnergiaRed WHERE clase = 'SIN_DATOS' AND inicio >= '2026-07-01T05:00:00' AND inicio < '2026-08-01T05:00:00' AND fin IS NULL;
PRINT '# verifica SIN_DATOS abiertas en julio = ' + CAST(@n AS VARCHAR(9)) + CASE WHEN @n = 0 THEN ' OK' ELSE ' FALLA' END; IF @n > 0 SET @f += 1;
SELECT @n = COUNT(*) FROM dbo.Paros p JOIN dbo.fn_vx_corte_lineas() k ON k.linea_id = p.linea_id WHERE p.inicio >= k.corte AND p.inicio >= '2026-07-01T05:00:00' AND p.inicio < '2026-08-01T05:00:00';
PRINT '# verifica paros que empiezan en o despues del corte de su linea (fin de lote recreados) = ' + CAST(@n AS VARCHAR(9)) + CASE WHEN @n = 0 THEN ' OK' ELSE ' FALLA' END; IF @n > 0 SET @f += 1;
SELECT '# info paro abierto ' + ISNULL(eq.codigo, p.alcance) + ' linea ' + CAST(l.numero AS VARCHAR(3)) + ' inicio ' + CONVERT(VARCHAR(19), p.inicio, 120) + ' (corte ' + CONVERT(VARCHAR(19), k.corte, 120) + ') estado ' + p.estado
FROM dbo.Paros p LEFT JOIN dbo.Equipos eq ON eq.equipo_id = p.equipo_id LEFT JOIN dbo.Lineas l ON l.linea_id = p.linea_id LEFT JOIN dbo.fn_vx_corte_lineas() k ON k.linea_id = p.linea_id
WHERE p.fin IS NULL AND p.inicio >= '2026-07-01T05:00:00' AND p.inicio < '2026-08-01T05:00:00' ORDER BY p.inicio;
PRINT CASE WHEN @f = 0 THEN '# RESULTADO: OK' ELSE '# RESULTADO: FALLAS=' + CAST(@f AS VARCHAR(4)) END;
