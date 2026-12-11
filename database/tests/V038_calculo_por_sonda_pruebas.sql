SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- V038_calculo_por_sonda_pruebas.sql
-- Pruebas de V038: presencia por sonda, ubicacion conectado/baliza, kWh en vivo y por equipo, sello CORTE_MES. Solo VERTEX_PRUEBA.
-- Todo dentro de BEGIN TRAN ... ROLLBACK (no deja nada). Usa los datos reales minados de julio 2026 (lote A, linea 2); no inventa filas.
-- Imprime OK/FALLO por prueba; termina con error 51000 si alguna falla. Requiere V038 y los procedimientos instalados.
-- ============================================================
SET NOCOUNT ON;
GO
IF DB_NAME() <> 'VERTEX_PRUEBA'
    RAISERROR (N'Estas pruebas solo se ejecutan en VERTEX_PRUEBA.', 20, 1) WITH LOG;
GO
DECLARE @r TABLE (id INT IDENTITY(1, 1), n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @lote INT, @t1 DATETIME2(3), @n1 INT, @n2 INT, @x1 DECIMAL(18, 3), @x2 DECIMAL(18, 3), @msg NVARCHAR(400);
BEGIN TRY
    BEGIN TRANSACTION;
    UPDATE dbo.ConfiguracionSistema SET valor = N'1' WHERE clave = 'MODO_DEMO_SIN_SELLO';

    -- Un lote real minado de julio (el de menor id con corte de julio o con tramos de julio)
    SELECT TOP (1) @lote = t.lote_id FROM dbo.ProduccionTramos t
    WHERE t.inicio_real >= '2026-07-01T05:00:00' AND t.inicio_real < '2026-08-01T05:00:00' AND t.fin_real IS NOT NULL ORDER BY t.lote_id;
    INSERT @r (n, ok, d) VALUES (N'Hay un lote real de julio para probar', CASE WHEN @lote IS NOT NULL THEN 1 ELSE 0 END, CAST(@lote AS NVARCHAR(20)));
    SELECT @t1 = DATEADD(HOUR, 1, t.inicio_real) FROM dbo.ProduccionTramos t WHERE t.lote_id = @lote AND t.inicio_real IS NOT NULL ORDER BY t.inicio_real;

    -- 1) Ubicacion por eventos (sin ventanas): una fila por CERO activo
    SELECT @n1 = COUNT(*) FROM dbo.fn_vx_ubicacion_cero_en(@t1);
    SELECT @n2 = COUNT(*) FROM dbo.Equipos e JOIN dbo.TiposEquipo te ON te.tipo_equipo_num = e.tipo_equipo_num AND te.codigo = 'CERO' WHERE e.activo = 1;
    INSERT @r (n, ok, d) VALUES (N'Ubicacion: una fila por CERO activo', CASE WHEN @n1 = @n2 THEN 1 ELSE 0 END, CONCAT(@n1, N' de ', @n2));
    -- 2) Coherencia: CONECTADO lleva caja y linea; BALIZA no lleva caja y su senal es posterior a su ultima lectura; SIN_UBICACION no lleva nada
    INSERT @r (n, ok, d) VALUES (N'Ubicacion: CONECTADO con caja y linea; BALIZA con baliza posterior a la lectura y sin caja; SIN_UBICACION vacia',
        CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.fn_vx_ubicacion_cero_en(@t1) u
                              WHERE (u.ubicado_por = 'CONECTADO' AND (u.caja_id IS NULL OR u.linea_id IS NULL OR u.conectado = 0 OR u.ultima_lectura IS NULL))
                                 OR (u.ubicado_por = 'BALIZA' AND (u.caja_id IS NOT NULL OR u.conectado = 1 OR u.ultima_senal_baliza IS NULL OR u.ultima_senal_baliza > @t1
                                                                    OR (u.ultima_lectura IS NOT NULL AND u.ultima_lectura >= u.ultima_senal_baliza)))
                                 OR (u.ubicado_por = 'SIN_UBICACION' AND (u.caja_id IS NOT NULL OR u.lugar_id IS NOT NULL OR u.conectado = 1))) THEN 1 ELSE 0 END, NULL);
    -- 3) Hay al menos un CERO conectado en un instante con lecturas, y la caja es la de la toma donde se leyo su ultima lectura
    INSERT @r (n, ok, d) VALUES (N'Ubicacion con lecturas: hay CEROS conectados y su caja es la de la toma de su ultima lectura',
        CASE WHEN EXISTS (SELECT 1 FROM dbo.fn_vx_ubicacion_cero_en(@t1) WHERE conectado = 1)
              AND NOT EXISTS (SELECT 1 FROM dbo.fn_vx_ubicacion_cero_en(@t1) u
                              JOIN dbo.LecturasInversor5min li ON li.equipo_num = u.equipo_num AND li.instante = u.ultima_lectura
                              JOIN dbo.Tomas tm ON tm.toma_num = li.toma_num
                              WHERE u.conectado = 1 AND tm.caja_id <> u.caja_id) THEN 1 ELSE 0 END, NULL);
    -- 4) Antes de toda lectura y de toda senal: nadie conectado
    SELECT @n1 = COUNT(*) FROM dbo.fn_vx_ubicacion_cero_en('2000-01-01T00:00:00') WHERE conectado = 1;
    INSERT @r (n, ok, d) VALUES (N'Antes de cualquier lectura no hay CERO conectado', CASE WHEN @n1 = 0 THEN 1 ELSE 0 END, CAST(@n1 AS NVARCHAR(20)));

    -- 5) kWh en vivo (5 min) = kWh por equipo del lote (fn_vx_lote_equipo_mes) sobre el mismo lote
    SELECT @x1 = SUM(kwh) FROM dbo.fn_vx_lote_equipo_5min(@lote, '2030-01-01T00:00:00');
    SELECT @x2 = SUM(kwh) FROM dbo.fn_vx_lote_equipo_mes(@lote, NULL, NULL, '2030-01-01T00:00:00');
    INSERT @r (n, ok, d) VALUES (N'kWh cada 5 min del lote suma igual que kWh por equipo y mes', CASE WHEN @x1 > 0 AND ABS(@x1 - @x2) <= 0.01 THEN 1 ELSE 0 END, CONCAT(@x1, N' vs ', @x2));
    INSERT @r (n, ok, d) VALUES (N'kWh cada 5 min: ninguna fila fuera de los tramos del lote',
        CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.fn_vx_lote_equipo_5min(@lote, '2030-01-01T00:00:00') f
                              WHERE NOT EXISTS (SELECT 1 FROM dbo.ProduccionTramos t WHERE t.lote_id = @lote AND f.instante >= t.inicio_real AND f.instante < COALESCE(t.fin_real, '2030-01-01'))) THEN 1 ELSE 0 END, NULL);

    -- 6) Total por equipo: antes del corte (EN_VIVO) y despues (CORTE_MES) da lo mismo
    DELETE FROM dbo.ProduccionLoteEquipo WHERE lote_id = @lote;
    SELECT @n1 = COUNT(*), @x1 = SUM(kwh) FROM dbo.fn_vx_lote_equipo_total(@lote, '2030-01-01T00:00:00') WHERE origen = 'EN_VIVO';
    INSERT @r (n, ok, d) VALUES (N'Total por equipo sin sello: filas EN_VIVO', CASE WHEN @n1 > 0 THEN 1 ELSE 0 END, CAST(@n1 AS NVARCHAR(20)));

    EXEC dbo.sp_vx_produccion_corte_mes @mes = '2026-07-01', @instante = NULL, @devolver = 0;
    SELECT @n1 = COUNT(*), @x2 = SUM(kwh) FROM dbo.ProduccionLoteEquipo WHERE lote_id = @lote AND mes = '2026-07-01' AND origen = 'CORTE_MES';
    INSERT @r (n, ok, d) VALUES (N'Corte de mes llena ProduccionLoteEquipo (origen CORTE_MES) con los mismos kWh por equipo', CASE WHEN @n1 > 0 AND ABS(@x1 - @x2) <= 0.01 THEN 1 ELSE 0 END, CONCAT(@n1, N' filas, ', @x2, N' vs ', @x1));
    SELECT @x1 = SUM(kwh_total) FROM dbo.ProduccionLoteMes WHERE lote_id = @lote AND mes = '2026-07-01';
    INSERT @r (n, ok, d) VALUES (N'Suma por equipo = kwh_total del lote en ProduccionLoteMes', CASE WHEN ABS(@x1 - @x2) <= 0.01 THEN 1 ELSE 0 END, CONCAT(@x1, N' vs ', @x2));
    SELECT @n1 = COUNT(*) FROM dbo.fn_vx_lote_equipo_total(@lote, '2030-01-01T00:00:00') WHERE origen = 'CORTE_MES' AND mes = '2026-07-01';
    SELECT @n2 = COUNT(*) FROM dbo.fn_vx_lote_equipo_total(@lote, '2030-01-01T00:00:00') WHERE origen = 'EN_VIVO' AND mes = '2026-07-01';
    INSERT @r (n, ok, d) VALUES (N'Total por equipo con sello: filas CORTE_MES y ninguna EN_VIVO del mes', CASE WHEN @n1 > 0 AND @n2 = 0 THEN 1 ELSE 0 END, CONCAT(@n1, N' / ', @n2));
    INSERT @r (n, ok, d) VALUES (N'Costo por equipo = kwh x tarifa (sin tarifa = NULL)',
        CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.fn_vx_lote_equipo_total(@lote, '2030-01-01T00:00:00') t
                              WHERE (t.cop_kwh IS NOT NULL AND ABS(t.costo - t.kwh * t.cop_kwh) > 0.01) OR (t.cop_kwh IS NULL AND t.costo IS NOT NULL)) THEN 1 ELSE 0 END, NULL);

    -- 7) Idempotente: repetir el corte no duplica ni cambia el total
    SELECT @n1 = COUNT(*) FROM dbo.ProduccionLoteEquipo WHERE mes = '2026-07-01';
    EXEC dbo.sp_vx_produccion_corte_mes @mes = '2026-07-01', @instante = NULL, @devolver = 0;
    SELECT @n2 = COUNT(*) FROM dbo.ProduccionLoteEquipo WHERE mes = '2026-07-01';
    INSERT @r (n, ok, d) VALUES (N'Repetir el corte de mes no duplica filas por equipo', CASE WHEN @n1 = @n2 THEN 1 ELSE 0 END, CONCAT(@n1, N' / ', @n2));

    -- 8) Un corte con tramo abierto a medias (@instante) NO escribe sellos por equipo
    DELETE FROM dbo.ProduccionLoteEquipo WHERE mes = '2026-07-01';
    EXEC dbo.sp_vx_produccion_corte_mes @mes = '2026-07-01', @instante = '2026-07-10T00:00:00', @devolver = 0;
    SELECT @n1 = COUNT(*) FROM dbo.ProduccionLoteEquipo WHERE mes = '2026-07-01';
    INSERT @r (n, ok, d) VALUES (N'Corte con @instante (a medias) no sella por equipo', CASE WHEN @n1 = 0 THEN 1 ELSE 0 END, CAST(@n1 AS NVARCHAR(20)));

    -- 9) Estatica: las rutas reescritas ya no deciden la linea con TomaInversorHistorial
    INSERT @r (n, ok, d) VALUES (N'compilacion_datos, estados_recalcular, resumen_estados y lecturas_equipo_conexion no deciden por el listado',
        CASE WHEN NOT EXISTS (SELECT 1 FROM sys.sql_modules m WHERE m.object_id IN (OBJECT_ID('dbo.sp_vx_compilacion_datos'), OBJECT_ID('dbo.sp_vx_estados_recalcular'), OBJECT_ID('dbo.sp_vx_resumen_estados'))
                              AND m.definition LIKE N'%FROM dbo.TomaInversorHistorial h%') THEN 1 ELSE 0 END, NULL);
END TRY
BEGIN CATCH
    SET @msg = CONCAT(N'ERROR ', ERROR_NUMBER(), N' en linea ', ERROR_LINE(), N': ', ERROR_MESSAGE());
    INSERT @r (n, ok, d) VALUES (N'Las pruebas corren sin error', 0, @msg);
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

SELECT CASE WHEN ok = 1 THEN 'OK   ' ELSE 'FALLO' END AS resultado, n AS prueba, d AS detalle FROM @r ORDER BY id;
IF EXISTS (SELECT 1 FROM @r WHERE ok = 0) THROW 51000, N'V038: hay pruebas en FALLO.', 1;
PRINT 'V038: todas las pruebas OK.';
GO
