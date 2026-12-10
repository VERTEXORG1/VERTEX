SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- lote_condicion_pruebas.sql
-- Pruebas de la condicion de lote entre meses (fn_vx_lote_condicion + parche de sp_vx_minado_revisar + columnas condicion /
-- estado_mostrado de sp_vx_produccion_lotes_listar y sp_vx_produccion_lote_detalle). Solo VERTEX_PRUEBA.
-- Todo dentro de BEGIN TRAN ... ROLLBACK, con datos SINTETICOS de julio-agosto de 2027 (no tocan los datos reales de 2026).
-- Imprime OK / FALLO por caso y el total; termina con error 51000 si algo falla.
-- Lotes de prueba: T (EN_PROCESO, 28/07 a 03/08, tramo abierto: cruza de julio a agosto), V (PROGRAMADO con fin 20/07: vencido de verdad),
--                  W (EN_PROCESO con fin 15/07 y tramo abierto desde el 10/07: tramo sin cierre de verdad), S (DETENIDO), C (TERMINADO), X (CANCELADO).
-- Dec. 118: seis estados mostrados (Programado, En proceso, Suspendido, En transición, Cerrado, Cancelado) con su estado_codigo.
-- ============================================================
SET NOCOUNT ON;
GO
IF DB_NAME() <> 'VERTEX_PRUEBA'
    RAISERROR (N'Estas pruebas solo se ejecutan en VERTEX_PRUEBA.', 20, 1) WITH LOG;
GO
DECLARE @r TABLE (id INT IDENTITY(1, 1), n NVARCHAR(250), ok BIT, d NVARCHAR(500));
DECLARE @usr UNIQUEIDENTIFIER, @pr INT, @fm INT, @ar DECIMAL(9, 4), @carga UNIQUEIDENTIFIER = NEWID();
DECLARE @l1 UNIQUEIDENTIFIER, @l2 UNIQUEIDENTIFIER, @l3 UNIQUEIDENTIFIER, @n1 TINYINT, @n2 TINYINT, @n3 TINYINT;
DECLARE @lT INT, @lV INT, @lW INT, @lS INT, @lC INT, @lX INT, @tT INT, @tW INT, @cJul INT, @cAgo INT;
DECLARE @trans NVARCHAR(100) = CONCAT(N'En transici', NCHAR(243), N'n');
DECLARE @cond VARCHAR(20), @cod VARCHAR(20), @mostrado NVARCHAR(100), @origen DATE, @k INT, @msg NVARCHAR(400), @nfalla INT, @ntot INT;
BEGIN TRY
    BEGIN TRANSACTION;
    UPDATE dbo.ConfiguracionSistema SET valor = N'1' WHERE clave = 'MODO_DEMO_SIN_SELLO';

    SELECT TOP (1) @usr = usuario_id FROM dbo.Usuarios ORDER BY usuario_id;
    SELECT TOP (1) @pr = producto_id FROM dbo.ProduccionProductos ORDER BY producto_id;
    SELECT TOP (1) @fm = formato_id, @ar = 0.36 FROM dbo.ProduccionFormatos ORDER BY formato_id;
    -- Tres lineas distintas (hay un unico lote EN_PROCESO por linea) sin lote en proceso
    SELECT @l1 = x.linea_id, @n1 = x.numero FROM (SELECT linea_id, numero, ROW_NUMBER() OVER (ORDER BY numero) rn FROM dbo.Lineas
        WHERE NOT EXISTS (SELECT 1 FROM dbo.ProduccionLotes o WHERE o.linea_id = Lineas.linea_id AND o.estado = 'EN_PROCESO')) x WHERE x.rn = 1;
    SELECT @l2 = x.linea_id, @n2 = x.numero FROM (SELECT linea_id, numero, ROW_NUMBER() OVER (ORDER BY numero) rn FROM dbo.Lineas
        WHERE NOT EXISTS (SELECT 1 FROM dbo.ProduccionLotes o WHERE o.linea_id = Lineas.linea_id AND o.estado = 'EN_PROCESO')) x WHERE x.rn = 2;
    SELECT @l3 = x.linea_id, @n3 = x.numero FROM (SELECT linea_id, numero, ROW_NUMBER() OVER (ORDER BY numero) rn FROM dbo.Lineas
        WHERE NOT EXISTS (SELECT 1 FROM dbo.ProduccionLotes o WHERE o.linea_id = Lineas.linea_id AND o.estado = 'EN_PROCESO')) x WHERE x.rn = 3;
    INSERT @r (n, ok, d) VALUES (N'Hay usuario, producto, formato y tres lineas libres para fabricar los lotes de prueba',
        CASE WHEN @usr IS NOT NULL AND @pr IS NOT NULL AND @fm IS NOT NULL AND @l1 IS NOT NULL AND @l2 IS NOT NULL AND @l3 IS NOT NULL THEN 1 ELSE 0 END, N'');

    -- T) cruza de julio a agosto, en proceso, tramo abierto
    INSERT dbo.ProduccionLotes (numero, producto_id, formato_id, linea, inicio_prog, fin_prog, m2_programados, estado, adelantado, carga_id, creado_por, creado_en,
                                linea_id, m2_stock, umbral_pct, codigo, inicio_real, origen_lote)
    VALUES (990101, @pr, @fm, @n1, '2027-07-28T05:00:00', '2027-08-03T05:00:00', 1000, 'EN_PROCESO', 0, @carga, @usr, '2027-07-01T00:00:00',
            @l1, 0, 10, 'T035-T', '2027-07-28T05:00:00', 'FUERA_PROGRAMA');
    SET @lT = CAST(SCOPE_IDENTITY() AS INT);
    INSERT dbo.ProduccionTramos (lote_id, numero, linea, formato_id, area_m2, inicio_clic, inicio_por, inicio_nota, inicio_real, inicio_fuente)
    VALUES (@lT, 1, @n1, @fm, @ar, '2027-07-28T05:00:00', @usr, N'Tramo sintetico de prueba T', '2027-07-28T05:00:00', 'CLIC');
    SET @tT = CAST(SCOPE_IDENTITY() AS INT);
    -- V) vencido de verdad: sigue PROGRAMADO con fin el 20/07
    INSERT dbo.ProduccionLotes (numero, producto_id, formato_id, linea, inicio_prog, fin_prog, m2_programados, estado, adelantado, carga_id, creado_por, creado_en,
                                linea_id, m2_stock, umbral_pct, codigo, origen_lote)
    VALUES (990102, @pr, @fm, @n2, '2027-07-18T05:00:00', '2027-07-20T05:00:00', 1000, 'PROGRAMADO', 0, @carga, @usr, '2027-07-01T00:00:00',
            @l2, 0, 10, 'T035-V', 'FUERA_PROGRAMA');
    SET @lV = CAST(SCOPE_IDENTITY() AS INT);
    -- W) tramo sin cierre de verdad: EN_PROCESO con fin el 15/07 y tramo abierto desde el 10/07
    INSERT dbo.ProduccionLotes (numero, producto_id, formato_id, linea, inicio_prog, fin_prog, m2_programados, estado, adelantado, carga_id, creado_por, creado_en,
                                linea_id, m2_stock, umbral_pct, codigo, inicio_real, origen_lote)
    VALUES (990103, @pr, @fm, @n3, '2027-07-08T05:00:00', '2027-07-15T05:00:00', 1000, 'EN_PROCESO', 0, @carga, @usr, '2027-07-01T00:00:00',
            @l3, 0, 10, 'T035-W', '2027-07-10T05:00:00', 'FUERA_PROGRAMA');
    SET @lW = CAST(SCOPE_IDENTITY() AS INT);
    INSERT dbo.ProduccionTramos (lote_id, numero, linea, formato_id, area_m2, inicio_clic, inicio_por, inicio_nota, inicio_real, inicio_fuente)
    VALUES (@lW, 1, @n3, @fm, @ar, '2027-07-10T05:00:00', @usr, N'Tramo sintetico de prueba W', '2027-07-10T05:00:00', 'CLIC');
    SET @tW = CAST(SCOPE_IDENTITY() AS INT);
    -- S) DETENIDO (suspendido) desde julio; C) TERMINADO (cerrado) en julio; X) CANCELADO
    INSERT dbo.ProduccionLotes (numero, producto_id, formato_id, linea, inicio_prog, fin_prog, m2_programados, estado, adelantado, carga_id, creado_por, creado_en,
                                linea_id, m2_stock, umbral_pct, codigo, inicio_real, origen_lote)
    VALUES (990104, @pr, @fm, @n2, '2027-07-05T05:00:00', '2027-08-05T05:00:00', 1000, 'DETENIDO', 0, @carga, @usr, '2027-07-01T00:00:00',
            @l2, 0, 10, 'T035-S', '2027-07-05T05:00:00', 'FUERA_PROGRAMA');
    SET @lS = CAST(SCOPE_IDENTITY() AS INT);
    INSERT dbo.ProduccionLotes (numero, producto_id, formato_id, linea, inicio_prog, fin_prog, m2_programados, estado, adelantado, carga_id, creado_por, creado_en,
                                linea_id, m2_stock, umbral_pct, codigo, inicio_real, fin_real, origen_lote)
    VALUES (990105, @pr, @fm, @n2, '2027-07-01T05:00:00', '2027-07-03T05:00:00', 1000, 'TERMINADO', 0, @carga, @usr, '2027-07-01T00:00:00',
            @l2, 0, 10, 'T035-C', '2027-07-01T05:00:00', '2027-07-03T05:00:00', 'FUERA_PROGRAMA');
    SET @lC = CAST(SCOPE_IDENTITY() AS INT);
    INSERT dbo.ProduccionLotes (numero, producto_id, formato_id, linea, inicio_prog, fin_prog, m2_programados, estado, adelantado, carga_id, creado_por, creado_en,
                                linea_id, m2_stock, umbral_pct, codigo, origen_lote)
    VALUES (990106, @pr, @fm, @n2, '2027-07-22T05:00:00', '2027-07-24T05:00:00', 1000, 'CANCELADO', 0, @carga, @usr, '2027-07-01T00:00:00',
            @l2, 0, 10, 'T035-X', 'FUERA_PROGRAMA');
    SET @lX = CAST(SCOPE_IDENTITY() AS INT);

    -- 1) fn_vx_lote_condicion: los seis estados mostrados (julio = mes de inicio; agosto = mes siguiente)
    SELECT @cond = condicion, @mostrado = estado_mostrado, @origen = mes_origen, @cod = estado_codigo FROM dbo.fn_vx_lote_condicion('2027-08-15') WHERE lote_id = @lT;
    INSERT @r (n, ok, d) VALUES (N'Lote T en agosto: condicion EN_TRANSICION (no es un error)', CASE WHEN @cond = 'EN_TRANSICION' THEN 1 ELSE 0 END, ISNULL(@cond, N'NULL'));
    INSERT @r (n, ok, d) VALUES (N'Lote T en agosto: mes de origen = julio', CASE WHEN @origen = '2027-07-01' THEN 1 ELSE 0 END, ISNULL(CONVERT(VARCHAR(10), @origen, 23), N'NULL'));
    INSERT @r (n, ok, d) VALUES (N'Lote T en agosto: estado_mostrado = «En transición» (sin «desde mes») y estado_codigo EN_TRANSICION',
        CASE WHEN @mostrado = @trans AND @cod = 'EN_TRANSICION' THEN 1 ELSE 0 END, CONCAT(ISNULL(@mostrado, N'NULL'), N' / ', ISNULL(@cod, N'NULL')));
    SELECT @cond = condicion, @mostrado = estado_mostrado, @cod = estado_codigo FROM dbo.fn_vx_lote_condicion('2027-07-10') WHERE lote_id = @lT;
    INSERT @r (n, ok, d) VALUES (N'Lote T en julio (su mes de inicio): sin condicion, «En proceso», EN_PROCESO', CASE WHEN @cond IS NULL AND @mostrado = N'En proceso' AND @cod = 'EN_PROCESO' THEN 1 ELSE 0 END, ISNULL(@mostrado, N'NULL'));
    SELECT @cond = condicion, @mostrado = estado_mostrado, @cod = estado_codigo FROM dbo.fn_vx_lote_condicion('2027-07-10') WHERE lote_id = @lV;
    INSERT @r (n, ok, d) VALUES (N'Lote V: «Programado», PROGRAMADO, sin condicion', CASE WHEN @cond IS NULL AND @mostrado = N'Programado' AND @cod = 'PROGRAMADO' THEN 1 ELSE 0 END, ISNULL(@mostrado, N'NULL'));
    SELECT @cond = condicion, @mostrado = estado_mostrado, @cod = estado_codigo FROM dbo.fn_vx_lote_condicion('2027-07-10') WHERE lote_id = @lS;
    INSERT @r (n, ok, d) VALUES (N'Lote S DETENIDO en su mes: «Suspendido», SUSPENDIDO', CASE WHEN @cond IS NULL AND @mostrado = N'Suspendido' AND @cod = 'SUSPENDIDO' THEN 1 ELSE 0 END, ISNULL(@mostrado, N'NULL'));
    SELECT @cond = condicion, @mostrado = estado_mostrado, @cod = estado_codigo FROM dbo.fn_vx_lote_condicion('2027-08-15') WHERE lote_id = @lS;
    INSERT @r (n, ok, d) VALUES (N'Lote S DETENIDO que viene de julio, visto en agosto: «En transición», EN_TRANSICION', CASE WHEN @cond = 'EN_TRANSICION' AND @mostrado = @trans AND @cod = 'EN_TRANSICION' THEN 1 ELSE 0 END, ISNULL(@mostrado, N'NULL'));
    SELECT @cond = condicion, @mostrado = estado_mostrado, @cod = estado_codigo FROM dbo.fn_vx_lote_condicion('2027-08-15') WHERE lote_id = @lC;
    INSERT @r (n, ok, d) VALUES (N'Lote C TERMINADO (aunque sea de julio): «Cerrado», CERRADO, sin condicion', CASE WHEN @cond IS NULL AND @mostrado = N'Cerrado' AND @cod = 'CERRADO' THEN 1 ELSE 0 END, ISNULL(@mostrado, N'NULL'));
    SELECT @cond = condicion, @mostrado = estado_mostrado, @cod = estado_codigo FROM dbo.fn_vx_lote_condicion('2027-08-15') WHERE lote_id = @lX;
    INSERT @r (n, ok, d) VALUES (N'Lote X CANCELADO: «Cancelado», CANCELADO, sin condicion', CASE WHEN @cond IS NULL AND @mostrado = N'Cancelado' AND @cod = 'CANCELADO' THEN 1 ELSE 0 END, ISNULL(@mostrado, N'NULL'));
    INSERT @r (n, ok, d) VALUES (N'La funcion devuelve una fila por lote (T, V, W, S, C, X) y tolera @mes NULL',
        CASE WHEN (SELECT COUNT(*) FROM dbo.fn_vx_lote_condicion('2027-08-01') WHERE lote_id IN (@lT, @lV, @lW, @lS, @lC, @lX)) = 6
              AND (SELECT COUNT(*) FROM dbo.fn_vx_lote_condicion(NULL) WHERE lote_id = @lT AND condicion IS NULL) = 1 THEN 1 ELSE 0 END, N'');

    -- 2) sp_vx_minado_revisar sobre julio 2027: filas indexadas de los cuatro lotes y los dos tramos
    INSERT dbo.MinadoCorrida (Bloque, Mes, Guion, Inicio, Fin, Estado, Nota) VALUES (N'PRUEBA_035', '2027-07', NULL, SYSUTCDATETIME(), SYSUTCDATETIME(), 'COMPLETA', N'Pruebas de condicion de lote');
    SET @cJul = CAST(SCOPE_IDENTITY() AS INT);
    INSERT dbo.MinadoFila (CorridaId, Tabla, Clave, NumFila, FechaDato, Estado)
    SELECT @cJul, N'ProduccionLotes', CONVERT(NVARCHAR(100), v.id), v.n, '2027-07-01T05:00:00', 'OK' FROM (VALUES (@lT, 1), (@lV, 2), (@lW, 3), (@lS, 4)) v(id, n)
    UNION ALL SELECT @cJul, N'ProduccionTramos', CONVERT(NVARCHAR(100), v.id), v.n, '2027-07-01T05:00:00', 'OK' FROM (VALUES (@tT, 5), (@tW, 6)) v(id, n);
    EXEC dbo.sp_vx_minado_revisar @Mes = '2027-07', @Silencioso = 1;

    SELECT @k = COUNT(*) FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId
        WHERE f.CorridaId = @cJul AND f.Tabla = N'ProduccionLotes' AND f.Clave IN (CONVERT(NVARCHAR(100), @lT), CONVERT(NVARCHAR(100), @lS)) AND e.Codigo = 'LOTE_VENCIDO_SIN_CERRAR';
    INSERT @r (n, ok, d) VALUES (N'Revisar julio: el lote T (cruza a agosto) y el lote S (DETENIDO) NO se marcan LOTE_VENCIDO_SIN_CERRAR', CASE WHEN @k = 0 THEN 1 ELSE 0 END, CONCAT(@k, N' errores'));
    SELECT @k = COUNT(*) FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId
        WHERE f.CorridaId = @cJul AND f.Tabla = N'ProduccionTramos' AND f.Clave = CONVERT(NVARCHAR(100), @tT) AND e.Codigo = 'TRAMO_SIN_CIERRE';
    INSERT @r (n, ok, d) VALUES (N'Revisar julio: el tramo abierto del lote T (en transicion) NO se marca TRAMO_SIN_CIERRE', CASE WHEN @k = 0 THEN 1 ELSE 0 END, CONCAT(@k, N' errores'));
    SELECT @k = COUNT(*) FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId
        WHERE f.CorridaId = @cJul AND f.Tabla = N'ProduccionLotes' AND f.Clave = CONVERT(NVARCHAR(100), @lV) AND e.Codigo = 'LOTE_VENCIDO_SIN_CERRAR' AND e.Estado = 'ABIERTO';
    INSERT @r (n, ok, d) VALUES (N'Revisar julio: el lote V (PROGRAMADO con fin 20/07) SI se marca LOTE_VENCIDO_SIN_CERRAR', CASE WHEN @k = 1 THEN 1 ELSE 0 END, CONCAT(@k, N' errores'));
    SELECT @k = COUNT(*) FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId
        WHERE f.CorridaId = @cJul AND f.Tabla = N'ProduccionTramos' AND f.Clave = CONVERT(NVARCHAR(100), @tW) AND e.Codigo = 'TRAMO_SIN_CIERRE' AND e.Estado = 'ABIERTO';
    INSERT @r (n, ok, d) VALUES (N'Revisar julio: el tramo abierto del lote W (fin 15/07 ya pasado) SI se marca TRAMO_SIN_CIERRE', CASE WHEN @k = 1 THEN 1 ELSE 0 END, CONCAT(@k, N' errores'));
    INSERT @r (n, ok, d) VALUES (N'Revisar julio: ningun chequeo fallo al correr (sin REVISION_FALLIDA)',
        CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.MinadoError e WHERE e.Codigo = 'REVISION_FALLIDA' AND e.Estado = 'ABIERTO'
                              AND EXISTS (SELECT 1 FROM dbo.MinadoFila f WHERE f.FilaId = e.FilaId AND f.CorridaId = @cJul)) THEN 1 ELSE 0 END, N'');

    -- 3) Revisar agosto: el lote T sigue abierto despues de su fin (03/08) y de fin de mes: ahi SI es un tramo sin cierre
    INSERT dbo.MinadoCorrida (Bloque, Mes, Guion, Inicio, Fin, Estado, Nota) VALUES (N'PRUEBA_035', '2027-08', NULL, SYSUTCDATETIME(), SYSUTCDATETIME(), 'COMPLETA', N'Pruebas de condicion de lote');
    SET @cAgo = CAST(SCOPE_IDENTITY() AS INT);
    UPDATE dbo.MinadoFila SET CorridaId = @cAgo, NumFila = 1, FechaDato = '2027-08-01T05:00:00' WHERE Tabla = N'ProduccionTramos' AND Clave = CONVERT(NVARCHAR(100), @tT);   -- una fila por dato (UX_MinadoFila_tabla_clave): se pasa a la corrida de agosto
    EXEC dbo.sp_vx_minado_revisar @Mes = '2027-08', @Silencioso = 1;
    SELECT @k = COUNT(*) FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId
        WHERE f.CorridaId = @cAgo AND f.Clave = CONVERT(NVARCHAR(100), @tT) AND e.Codigo = 'TRAMO_SIN_CIERRE' AND e.Estado = 'ABIERTO';
    INSERT @r (n, ok, d) VALUES (N'Revisar agosto: el tramo de T abierto mas alla de su fin (03/08) y del fin de agosto SI se marca TRAMO_SIN_CIERRE', CASE WHEN @k = 1 THEN 1 ELSE 0 END, CONCAT(@k, N' errores'));

    -- 4) Columnas condicion y estado_mostrado en el listado y el detalle (por catalogo: ambos usan tablas temporales y no se pueden describir)
    INSERT @r (n, ok, d) VALUES (N'sp_vx_produccion_lotes_listar y sp_vx_produccion_lote_detalle tienen el parametro @mes',
        CASE WHEN EXISTS (SELECT 1 FROM sys.parameters WHERE object_id = OBJECT_ID('dbo.sp_vx_produccion_lotes_listar') AND name = '@mes')
              AND EXISTS (SELECT 1 FROM sys.parameters WHERE object_id = OBJECT_ID('dbo.sp_vx_produccion_lote_detalle') AND name = '@mes') THEN 1 ELSE 0 END, N'');
    INSERT @r (n, ok, d) VALUES (N'El listado y el detalle devuelven las columnas condicion, estado_codigo y estado_mostrado',
        CASE WHEN OBJECT_DEFINITION(OBJECT_ID('dbo.sp_vx_produccion_lotes_listar')) LIKE N'%lc.condicion, lc.estado_codigo, lc.estado_mostrado%'
              AND OBJECT_DEFINITION(OBJECT_ID('dbo.sp_vx_produccion_lote_detalle')) LIKE N'%lc.condicion, lc.estado_codigo, lc.estado_mostrado%' THEN 1 ELSE 0 END, N'');
    -- Ejecucion real: ambos corren con @mes = agosto y el lote T aparece como en transicion
    EXEC dbo.sp_vx_produccion_lote_detalle @lote_id = @lT, @mes = '2027-08-01';
    EXEC dbo.sp_vx_produccion_lotes_listar @linea_id = @l1, @mes = '2027-08-01';

    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    SET @msg = CONCAT(N'Error en la prueba: ', ERROR_MESSAGE(), N' (linea ', ERROR_LINE(), N')');
    INSERT @r (n, ok, d) VALUES (N'La prueba corrio sin errores de ejecucion', 0, @msg);
END CATCH;

SELECT @ntot = COUNT(*), @nfalla = SUM(CASE WHEN ok = 0 THEN 1 ELSE 0 END) FROM @r;
DECLARE @i INT = 1, @line NVARCHAR(900);
WHILE @i <= (SELECT MAX(id) FROM @r)
BEGIN
    SELECT @line = CONCAT(CASE WHEN ok = 1 THEN N'OK    ' ELSE N'FALLO ' END, n, CASE WHEN d <> N'' THEN CONCAT(N'  [', d, N']') ELSE N'' END) FROM @r WHERE id = @i;
    PRINT @line;
    SET @i += 1;
END
PRINT CONCAT(N'lote_condicion pruebas: ', @ntot - @nfalla, N' OK / ', @nfalla, N' FALLO de ', @ntot);
IF @nfalla > 0 RAISERROR (N'lote_condicion_pruebas: hay casos que fallan.', 16, 1);
GO
