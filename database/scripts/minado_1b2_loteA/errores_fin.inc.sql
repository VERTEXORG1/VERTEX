-- errores_fin.inc.sql : vuelca #err_minado en dbo.MinadoCorrida/MinadoFila/MinadoError (mismo registro que usa el minado L2; se corrige desde la pestana Errores del minado).
-- Un error ABIERTO por fila y codigo (idempotente: no repite el abierto ni reabre uno CANCELADO).
DECLARE @nerr INT = (SELECT COUNT(*) FROM #err_minado);
IF @nerr > 0
BEGIN
    BEGIN TRAN;
    IF NOT EXISTS (SELECT 1 FROM dbo.MinadoChequeo WHERE Codigo = 'SIEMBRA_1B2_LOTE_A')
        INSERT dbo.MinadoChequeo (Codigo, Tabla, Descripcion, Explicacion, AccionSugerida)
        VALUES ('SIEMBRA_1B2_LOTE_A', N'*', N'Un paso de la siembra 1b2 del lote A fallo en una fila',
                N'El minado 1b2 del lote A llena las tablas vacias con los procedimientos normales (sp_vx_*). Si el procedimiento rechaza una fila, el guion no se detiene: anota la fila aqui y sigue. El detalle trae el procedimiento y su mensaje. Se corrige la fecha o se vuelve a correr desde la pestana Errores del minado.', 'CORRER');
    INSERT dbo.MinadoCorrida (Bloque, Mes, Guion, Fin, Estado, Nota)
    SELECT N'L2_LOTE_A_1B2', m.mes, N'41_minado_1b2_loteA.sh', SYSUTCDATETIME(), 'COMPLETA', N'Corrida creada por la siembra 1b2 del lote A (errores registrados sin detener).'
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
    PRINT '# errores de siembra registrados en MinadoError (no detuvieron): ' + CAST(@nerr AS VARCHAR(9));
    SELECT DISTINCT '# error ' + e.tabla + ' ' + e.clave + ': ' + e.detalle FROM #err_minado e;
END
ELSE PRINT '# errores de siembra: ninguno';
