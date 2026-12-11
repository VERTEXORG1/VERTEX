-- 05_preflight.sql (minado L3/L5/L6 jul): SOLO LECTURA. Muestra el plan calculado y comprueba lo imprescindible (CEROS en sus lineas, entrantes en Disponibles, sondas, calendario, nada previo).
SET NOCOUNT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @seed INT = 20260701;
--#INCLUDE plan.inc.sql
SELECT '# plan L' + CAST(p.linea AS VARCHAR(2)) + ' ' + p.producto + ' ' + p.formato + ': ' + CAST(DATEDIFF(HOUR, p.ini, p.fin) AS VARCHAR(6)) + ' h, m2=' + CAST(CAST(p.m2 AS INT) AS VARCHAR(12))
     + ', piezas=' + CAST(p.pz AS VARCHAR(12)) + ' (m2/area=' + CAST(CAST(ROUND(p.m2 / p.area, 0) AS INT) AS VARCHAR(12)) + '), 1a/2a/rotura=' + CAST(CAST(p.pct1 * 100 AS INT) AS VARCHAR(3)) + '/' + CAST(CAST(p.pct2 * 100 AS INT) AS VARCHAR(3))
     + '/' + CAST(CAST(100 - p.pct1 * 100 - p.pct2 * 100 AS INT) AS VARCHAR(3)) + ', CEROS=' + CAST((SELECT COUNT(*) FROM #set s WHERE s.per = p.linea AND NOT EXISTS (SELECT 1 FROM #ingreso g WHERE g.cod = s.cod)) AS VARCHAR(2)) FROM #plan p ORDER BY p.linea;
SELECT '# producto ' + p.producto + CASE WHEN EXISTS (SELECT 1 FROM dbo.ProduccionProductos x WHERE x.nombre = p.producto) THEN ': existe' ELSE ': NO existe (lo crea la carga normal del programa)' END
     + '; formato ' + p.formato + CASE WHEN EXISTS (SELECT 1 FROM dbo.ProduccionFormatos f WHERE f.ancho_cm = p.ancho AND f.largo_cm = p.largo) THEN ': existe' ELSE ': NO existe (lo crea la carga normal)' END FROM #plan p;
IF EXISTS (SELECT 1 FROM #set s WHERE NOT EXISTS (SELECT 1 FROM #ingreso g WHERE g.cod = s.cod)
           AND NOT EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial h JOIN dbo.Tomas t ON t.toma_id = h.toma_id JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id JOIN dbo.Equipos e ON e.equipo_id = h.equipo_id
                           WHERE h.hasta IS NULL AND c.linea = s.per AND e.codigo = s.cod)) THROW 50404, N'Un CERO del plan no esta en una toma vigente de su linea.', 1;
IF EXISTS (SELECT 1 FROM #ingreso g JOIN dbo.TomaInversorHistorial h ON 1 = 1 JOIN dbo.Equipos e ON e.equipo_id = h.equipo_id AND e.codigo = g.cod WHERE h.hasta IS NULL) THROW 50404, N'Un CERO entrante ya esta en una toma (deberia estar en DISPONIBLES).', 1;
IF EXISTS (SELECT 1 FROM #set s JOIN dbo.Equipos e ON e.codigo = s.cod WHERE NOT EXISTS (SELECT 1 FROM dbo.AsignacionSondaCero a WHERE a.equipo_id = e.equipo_id AND a.hasta IS NULL)) THROW 50404, N'Un CERO del plan no tiene sonda.', 1;
IF (SELECT COUNT(*) FROM dbo.Lugares WHERE codigo IN ('BANCO_1', 'BANCO_2', 'DISPONIBLES')) <> 3 THROW 50404, N'Faltan BANCO_1, BANCO_2 o DISPONIBLES.', 1;
IF EXISTS (SELECT 1 FROM #plan p WHERE NOT EXISTS (SELECT 1 FROM dbo.CalendarioLineas c JOIN dbo.Lineas l ON l.linea_id = c.linea_id WHERE l.numero = p.linea AND c.estado = 'ACTIVA' AND c.desde <= p.ini AND (c.hasta IS NULL OR c.hasta >= p.fin)))
    THROW 50003, N'Una de L3, L5 o L6 no esta ACTIVA en el calendario durante su lote.', 1;
IF EXISTS (SELECT 1 FROM dbo.ProduccionLotes WHERE linea IN (3, 5, 6) AND inicio_prog >= @t0 AND inicio_prog < @t1) PRINT '# AVISO: ya hay lotes de L3/L5/L6 en julio (la etapa 10 se detendra)';
IF EXISTS (SELECT 1 FROM dbo.LecturasInversor5min li JOIN dbo.Tomas tm ON tm.toma_num = li.toma_num JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id WHERE cj.linea IN (3, 5, 6) AND li.instante > @t0 AND li.instante <= @t1)
    PRINT '# AVISO: ya hay lecturas de L3/L5/L6 en julio (la etapa 20 se detendra)';
IF EXISTS (SELECT 1 FROM dbo.ProgramasMensuales WHERE mes = '2026-07-01' AND estado = 'CONFIRMADO')
    PRINT '# AVISO BLOQUEO: julio ya tiene programa CONFIRMADO; la carga normal lo rechaza (50409) y programa_modificar no agrega lotes. Ver README, duda 1.';
PRINT '# preflight listo (solo lectura)';
