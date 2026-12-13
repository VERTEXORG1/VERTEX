-- errores_fin.inc.sql : vuelca #err_minado en dbo.MinadoCorrida/MinadoFila/MinadoError (transaccion propia, DESPUES del COMMIT de la etapa: la etapa sigue y sus datos quedan).
-- Requiere errores_ini.inc.sql y V033. Un error ABIERTO por fila y codigo (idempotente: no repite el que ya esta abierto ni reabre uno CANCELADO).
DECLARE @nerr INT = (SELECT COUNT(*) FROM #err_minado);
IF '$(MODO)' = 'cuenta' AND @nerr > 0 BEGIN SELECT DISTINCT '# (cuenta, no se escribe) error ' + e.codigo + ' ' + e.tabla + ' ' + e.clave + ': ' + e.detalle FROM #err_minado e; SET @nerr = 0; END
IF @nerr > 0
BEGIN
    BEGIN TRAN;
    IF NOT EXISTS (SELECT 1 FROM dbo.MinadoChequeo WHERE Codigo = 'GUARDA_MINADO_L2')
        INSERT dbo.MinadoChequeo (Codigo, Tabla, Descripcion, Explicacion, AccionSugerida)
        VALUES ('GUARDA_MINADO_L2', N'*', N'Una comprobacion de una etapa del minado L2 no se cumplio',
                N'Las etapas 40 y 50 del minado L2 comprueban al terminar que el lote, el tramo o la orden quedaron como el plan (hora del primer paquete, fin del lote, equipo DISPONIBLE). Si no se cumple, la etapa no se detiene: anota la fila aqui y sigue. El detalle dice que se esperaba y que hay; se corrige la fecha o se vuelve a correr desde la pestaña Errores del minado.', 'CORRER');
    INSERT dbo.MinadoCorrida (Bloque, Mes, Guion, Fin, Estado, Nota)
    SELECT N'L2_JUL_AGO', m.mes, N'corre_L2.sh', SYSUTCDATETIME(), 'COMPLETA', N'Corrida creada por las guardas del minado L2 (errores registrados sin detener).'
    FROM (SELECT DISTINCT mes FROM #err_minado) m WHERE NOT EXISTS (SELECT 1 FROM dbo.MinadoCorrida c WHERE c.Mes = m.mes);
    INSERT dbo.MinadoFila (CorridaId, Tabla, Clave, NumFila, FechaDato, Estado)
    SELECT (SELECT MAX(c.CorridaId) FROM dbo.MinadoCorrida c WHERE c.Mes = g.mes), g.tabla, g.clave, ROW_NUMBER() OVER (PARTITION BY g.tabla ORDER BY g.clave), g.fecha, 'ERROR'
    FROM (SELECT tabla, clave, MIN(mes) AS mes, MIN(fecha) AS fecha FROM #err_minado GROUP BY tabla, clave) g
    WHERE NOT EXISTS (SELECT 1 FROM dbo.MinadoFila f WHERE f.Tabla = g.tabla AND f.Clave = g.clave);
    INSERT dbo.MinadoError (FilaId, Codigo, Detalle, Estado, Creado)
    SELECT f.FilaId, e.codigo, MIN(e.detalle), 'ABIERTO', SYSUTCDATETIME()
    FROM #err_minado e JOIN dbo.MinadoFila f ON f.Tabla = e.tabla AND f.Clave = e.clave
    WHERE NOT EXISTS (SELECT 1 FROM dbo.MinadoError x WHERE x.FilaId = f.FilaId AND x.Codigo = e.codigo AND x.Estado IN ('ABIERTO', 'CANCELADO'))
    GROUP BY f.FilaId, e.codigo;
    UPDATE f SET Estado = 'ERROR' FROM dbo.MinadoFila f WHERE f.Estado IN ('OK', 'CORREGIDA') AND EXISTS (SELECT 1 FROM dbo.MinadoError x WHERE x.FilaId = f.FilaId AND x.Estado = 'ABIERTO')
        AND EXISTS (SELECT 1 FROM #err_minado e WHERE e.tabla = f.Tabla AND e.clave = f.Clave);
    COMMIT;
    PRINT '# guardas: ' + CAST(@nerr AS VARCHAR(9)) + ' comprobaciones fallidas registradas en MinadoError (la etapa NO se detuvo; corrigelas en la pestaña Errores del minado)';
    SELECT DISTINCT '# error ' + e.codigo + ' ' + e.tabla + ' ' + e.clave + ': ' + e.detalle FROM #err_minado e;
END
ELSE PRINT '# guardas: todas las comprobaciones se cumplieron (0 errores registrados)';
