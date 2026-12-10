SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- V034_corte_mes_pruebas.sql
-- Pruebas del corte de produccion por mes (V034, dec. 113). Solo VERTEX_PRUEBA. Todo dentro de BEGIN TRAN ... ROLLBACK.
-- Datos SINTETICOS creados dentro de la transaccion (no dependen de los datos operativos de julio/agosto, que se re-minan):
-- programa 2027-01, dos lotes y sus tramos, lecturas de 5 min y piezas en un CERO real con toma abierta (meses 2027-01 y 2027-02, sin datos reales).
-- Lote A cruza de enero a febrero (48 h + 24 h); lote B es del programa de enero y corre en febrero. No borra filas reales.
-- Chequeos OK/FALLO impresos; termina con error 51000 si algo falla. Al principio, consulta informativa del corte de julio real.
-- Requiere V034 y los procedimientos instalados.
-- ============================================================
SET NOCOUNT ON;
GO
IF DB_NAME() <> 'VERTEX_PRUEBA'
    RAISERROR (N'Estas pruebas solo se ejecutan en VERTEX_PRUEBA.', 20, 1) WITH LOG;
GO
DECLARE @r TABLE (id INT IDENTITY(1, 1), n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @lA INT, @lB INT, @linA UNIQUEIDENTIFIER, @msg NVARCHAR(400), @ok BIT, @n1 INT, @n2 INT, @x1 DECIMAL(18, 4), @x2 DECIMAL(18, 4), @c1 BIGINT, @c2 BIGINT;
DECLARE @tope DATETIME2(3) = '2027-03-01T05:00:00';
BEGIN TRY
    BEGIN TRANSACTION;
    UPDATE dbo.ConfiguracionSistema SET valor = N'1' WHERE clave = 'MODO_DEMO_SIN_SELLO';

    -- 0) Informativa: corte de julio real (lo que hay en la base, por linea y lote)
    PRINT '-- INFORMATIVA: corte de julio 2026 (linea, lote, estado, desde, hasta, horas, m2, kWh, equipos, ceros, costo)';
    EXEC dbo.sp_vx_produccion_corte_mes @mes = '2026-07-01', @instante = @tope, @devolver = 1;
    SELECT @n1 = COUNT(*) FROM dbo.ProduccionLoteMes WHERE mes = '2026-07-01';
    INSERT @r (n, ok, d) VALUES (N'El corte de julio no deja filas con desde >= hasta ni fuera de 05:00 UTC del 01/07 a 05:00 UTC del 01/08',
        CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.ProduccionLoteMes WHERE mes = '2026-07-01'
                              AND (desde >= hasta OR desde < '2026-07-01T05:00:00' OR hasta > '2026-08-01T05:00:00')) THEN 1 ELSE 0 END, CAST(@n1 AS NVARCHAR(20)) + N' filas');

    -- Datos sinteticos: un CERO con toma abierta (su linea), lecturas de 1 kWh por hora y piezas
    DECLARE @tom UNIQUEIDENTIFIER, @eqid UNIQUEIDENTIFIER, @tnum SMALLINT, @inum SMALLINT, @enum SMALLINT, @lnum TINYINT, @pl UNIQUEIDENTIFIER, @usr UNIQUEIDENTIFIER, @pz UNIQUEIDENTIFIER, @prog INT, @carga UNIQUEIDENTIFIER = NEWID();
    DECLARE @pr INT, @fm INT, @ar DECIMAL(9, 4);
    SELECT TOP (1) @tom = h.toma_id, @eqid = h.equipo_id, @tnum = tm.toma_num, @inum = iv.inversor_num, @enum = eq.equipo_num, @linA = cj.linea_id, @lnum = ln.numero, @pl = ln.planta_id
    FROM dbo.TomaInversorHistorial h
    JOIN dbo.Tomas tm ON tm.toma_id = h.toma_id JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id JOIN dbo.Lineas ln ON ln.linea_id = cj.linea_id
    JOIN dbo.Inversores iv ON iv.inversor_id = h.inversor_id
    JOIN dbo.Equipos eq ON eq.equipo_id = h.equipo_id JOIN dbo.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num AND te.codigo = 'CERO'
    WHERE h.hasta IS NULL AND h.desde < '2027-01-01' ORDER BY eq.codigo, tm.toma_num;
    SELECT TOP (1) @usr = usuario_id FROM dbo.Usuarios ORDER BY usuario_id;
    SELECT @pz = variable_id FROM dbo.Variables WHERE codigo = 'PIEZAS';
    SELECT TOP (1) @pr = producto_id FROM dbo.ProduccionProductos ORDER BY producto_id;
    SELECT TOP (1) @fm = formato_id, @ar = 0.36 FROM dbo.ProduccionFormatos ORDER BY formato_id;
    INSERT @r (n, ok, d) VALUES (N'Hay un CERO con toma abierta y datos maestros para fabricar los lotes de prueba',
        CASE WHEN @tom IS NOT NULL AND @usr IS NOT NULL AND @pz IS NOT NULL AND @pr IS NOT NULL AND @fm IS NOT NULL THEN 1 ELSE 0 END, N'');

    -- Lecturas sinteticas: 1 kWh cada hora del 30/01 05:00 al 02/02 04:00 UTC, mas una a las 04:55 del 01/02 (enero)
    INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, energia_wh, atraso_min, calidad, origen)
    SELECT DATEADD(HOUR, n.n, CAST('2027-01-30T05:00:00' AS DATETIME2(3))), @tnum, @inum, @enum, 300, 0, 1, 0, 0, 1000, 0, 0, 2
    FROM (SELECT TOP (72) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS n FROM sys.all_objects) n
    UNION ALL SELECT '2027-02-01T04:55:00', @tnum, @inum, @enum, 300, 0, 1, 0, 0, 1000, 0, 0, 2;
    -- Piezas sinteticas del CERO (variable PIEZAS)
    INSERT dbo.Mediciones (variable_id, equipo_id, valor, unidad, event_time, provenance)
    VALUES (@pz, @eqid, 500, 'pz', '2027-01-31T12:00:00', 'SIMULADA'), (@pz, @eqid, 300, 'pz', '2027-02-01T12:00:00', 'SIMULADA'),
           (@pz, @eqid, 400, 'pz', '2027-02-11T12:00:00', 'SIMULADA');

    -- Programa de enero 2027 (confirmado) y dos lotes de un tramo
    INSERT dbo.ProgramasMensuales (planta_id, mes, estado, filas, cargado_por, cargado_en, confirmado_por, confirmado_en, archivo_hash)
    VALUES (@pl, '2027-01-01', 'CONFIRMADO', 2, @usr, '2026-12-20T00:00:00', @usr, '2026-12-20T00:00:00', 0x5E571034);
    SET @prog = CAST(SCOPE_IDENTITY() AS INT);
    -- A) Lote fabricado que cruza de mes: 30/01 05:00 a 02/02 05:00 UTC (48 h en enero, 24 h en febrero), fuera de programa
    INSERT dbo.ProduccionLotes (numero, producto_id, formato_id, linea, inicio_prog, fin_prog, m2_programados, estado, adelantado, carga_id, creado_por, creado_en,
                                linea_id, m2_stock, umbral_pct, codigo, inicio_real, fin_real, origen_lote)
    VALUES (990001, @pr, @fm, @lnum, '2027-01-30T05:00:00', '2027-02-02T05:00:00', 1000, 'TERMINADO', 0, @carga, @usr, '2026-12-20T00:00:00',
            @linA, 0, 10, 'T034-A', '2027-01-30T05:00:00', '2027-02-02T05:00:00', 'FUERA_PROGRAMA');
    SET @lA = CAST(SCOPE_IDENTITY() AS INT);
    INSERT dbo.ProduccionTramos (lote_id, numero, linea, formato_id, area_m2, inicio_clic, inicio_por, inicio_nota, inicio_real, inicio_fuente,
                                 cierre_tipo, cierre_clic, cierre_por, cierre_nota, fin_real, fin_fuente)
    VALUES (@lA, 1, @lnum, @fm, @ar, '2027-01-30T05:00:00', @usr, N'Tramo sintetico de prueba A', '2027-01-30T05:00:00', 'CLIC',
            'FINALIZAR', '2027-02-02T05:00:00', @usr, N'Cierre sintetico de prueba A', '2027-02-02T05:00:00', 'CLIC');
    -- B) Lote del programa de enero (un tramo) que corre en febrero: 10/02 10:00 a 12/02 10:00 UTC
    INSERT dbo.ProduccionLotes (numero, producto_id, formato_id, linea, inicio_prog, fin_prog, m2_programados, estado, adelantado, carga_id, creado_por, creado_en,
                                linea_id, programa_id, m2_stock, umbral_pct, codigo, inicio_real, fin_real, origen_lote)
    VALUES (990002, @pr, @fm, @lnum, '2027-01-15T05:00:00', '2027-01-18T05:00:00', 1000, 'TERMINADO', 0, @carga, @usr, '2026-12-20T00:00:00',
            @linA, @prog, 0, 10, 'T034-B', '2027-02-10T10:00:00', '2027-02-12T10:00:00', 'PROGRAMA');
    SET @lB = CAST(SCOPE_IDENTITY() AS INT);
    INSERT dbo.ProduccionTramos (lote_id, numero, linea, formato_id, area_m2, inicio_clic, inicio_por, inicio_nota, inicio_real, inicio_fuente,
                                 cierre_tipo, cierre_clic, cierre_por, cierre_nota, fin_real, fin_fuente)
    VALUES (@lB, 1, @lnum, @fm, @ar, '2027-02-10T10:00:00', @usr, N'Tramo sintetico de prueba B', '2027-02-10T10:00:00', 'CLIC',
            'FINALIZAR', '2027-02-12T10:00:00', @usr, N'Cierre sintetico de prueba B', '2027-02-12T10:00:00', 'CLIC');
    INSERT @r (n, ok, d) VALUES (N'Hay un lote de un tramo para fabricar el cruce de mes', CASE WHEN @lA IS NOT NULL AND @lB IS NOT NULL THEN 1 ELSE 0 END, CONCAT(@lA, N' / ', @lB));

    IF @lA IS NOT NULL
    BEGIN
        EXEC dbo.sp_vx_produccion_corte_mes @mes = '2027-01-01', @instante = @tope, @devolver = 0;
        EXEC dbo.sp_vx_produccion_corte_mes @mes = '2027-02-01', @instante = @tope, @devolver = 0;

        INSERT @r (n, ok, d) VALUES (N'Lote que cruza: una fila en enero y una en febrero',
            CASE WHEN (SELECT COUNT(*) FROM dbo.ProduccionLoteMes WHERE lote_id = @lA AND mes IN ('2027-01-01', '2027-02-01')) = 2 THEN 1 ELSE 0 END, N'');
        INSERT @r (n, ok, d) VALUES (N'Enero termina y febrero empieza a las 05:00 UTC del 01/02 (23:59 Colombia del 31/01)',
            CASE WHEN (SELECT hasta FROM dbo.ProduccionLoteMes WHERE lote_id = @lA AND mes = '2027-01-01') = '2027-02-01T05:00:00'
                  AND (SELECT desde FROM dbo.ProduccionLoteMes WHERE lote_id = @lA AND mes = '2027-02-01') = '2027-02-01T05:00:00'
                  AND (SELECT desde FROM dbo.ProduccionLoteMes WHERE lote_id = @lA AND mes = '2027-01-01') = '2027-01-30T05:00:00'
                  AND (SELECT hasta FROM dbo.ProduccionLoteMes WHERE lote_id = @lA AND mes = '2027-02-01') = '2027-02-02T05:00:00' THEN 1 ELSE 0 END, N'');
        INSERT @r (n, ok, d) VALUES (N'Horas: 48 en enero + 24 en febrero = 72 (sin prorrateo)',
            CASE WHEN (SELECT horas FROM dbo.ProduccionLoteMes WHERE lote_id = @lA AND mes = '2027-01-01') = 48.00
                  AND (SELECT horas FROM dbo.ProduccionLoteMes WHERE lote_id = @lA AND mes = '2027-02-01') = 24.00 THEN 1 ELSE 0 END, N'');

        -- kWh de enero = lecturas de 5 min de los CEROS de la linea entre 30/07 05:00 y 01/02 05:00 (corte exacto)
        SELECT @x1 = ISNULL(SUM(e.kwh), 0) FROM dbo.fn_vx_energia_linea(@linA, '2027-01-30T05:00:00', '2027-02-01T05:00:00') e WHERE e.es_cero = 1;
        SELECT @x2 = ISNULL(kwh, 0) FROM dbo.ProduccionLoteMes WHERE lote_id = @lA AND mes = '2027-01-01';
        INSERT @r (n, ok, d) VALUES (N'kWh de enero = suma de las lecturas de 5 min del trozo (corte exacto)',
            CASE WHEN ABS(@x1 - @x2) < 0.01 THEN 1 ELSE 0 END, CONCAT(@x1, N' vs ', @x2));
        -- total = suma de los meses
        SELECT @x1 = ISNULL(SUM(x.kwh), 0) FROM dbo.fn_vx_lote_equipo_mes(@lA, NULL, NULL, @tope) x WHERE x.es_cero = 1;
        SELECT @x2 = ISNULL(SUM(kwh), 0) FROM dbo.ProduccionLoteMes WHERE lote_id = @lA;
        INSERT @r (n, ok, d) VALUES (N'kWh total del lote = suma de sus meses', CASE WHEN ABS(@x1 - @x2) < 0.01 THEN 1 ELSE 0 END, CONCAT(@x1, N' vs ', @x2));
        INSERT @r (n, ok, d) VALUES (N'Costo = kWh x tarifa del mes (o NULL sin tarifa)',
            CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.ProduccionLoteMes WHERE lote_id = @lA AND tarifa_cop_kwh IS NOT NULL AND kwh IS NOT NULL
                                  AND ABS(costo_energia - kwh * tarifa_cop_kwh) > 0.02) THEN 1 ELSE 0 END, N'');
        INSERT @r (n, ok, d) VALUES (N'La vista da lo mismo que el corte en enero (por producto, formato y linea)',
            CASE WHEN NOT EXISTS (
                SELECT 1 FROM dbo.vw_EnergiaProductoLinea v JOIN dbo.ProduccionLotes l ON l.lote_id = @lA
                 AND l.producto_id = v.producto_id AND l.formato_id = v.formato_id AND l.linea_id = v.linea_id
                WHERE v.mes = '2027-01-01'
                  AND ABS(ISNULL(v.kwh, 0) - ISNULL((SELECT SUM(lm.kwh) FROM dbo.ProduccionLoteMes lm JOIN dbo.ProduccionLotes z ON z.lote_id = lm.lote_id
                       WHERE lm.mes = '2027-01-01' AND z.producto_id = v.producto_id AND z.formato_id = v.formato_id AND z.linea_id = v.linea_id), 0)) > 0.01
            ) THEN 1 ELSE 0 END, N'');

        -- Re-ejecucion idempotente
        SELECT @n1 = COUNT(*), @c1 = CHECKSUM_AGG(CHECKSUM(lote_id, mes, horas, kwh, piezas, m2, costo_energia, desde, hasta, equipos, ceros, kwh_total))
        FROM dbo.ProduccionLoteMes WHERE mes IN ('2027-01-01', '2027-02-01');
        EXEC dbo.sp_vx_produccion_corte_mes @mes = '2027-01-01', @instante = @tope, @devolver = 0;
        EXEC dbo.sp_vx_produccion_corte_mes @mes = '2027-02-01', @instante = @tope, @devolver = 0;
        SELECT @n2 = COUNT(*), @c2 = CHECKSUM_AGG(CHECKSUM(lote_id, mes, horas, kwh, piezas, m2, costo_energia, desde, hasta, equipos, ceros, kwh_total))
        FROM dbo.ProduccionLoteMes WHERE mes IN ('2027-01-01', '2027-02-01');
        INSERT @r (n, ok, d) VALUES (N'Re-ejecutar el corte da las mismas filas y valores (idempotente)',
            CASE WHEN @n1 = @n2 AND ISNULL(@c1, 0) = ISNULL(@c2, 0) THEN 1 ELSE 0 END, CONCAT(@n1, N'/', @n2));

        -- Tramo abierto: sin @instante cuenta hasta el corte del mes, no hasta el reloj
        UPDATE dbo.ProduccionTramos SET fin_real = NULL WHERE lote_id = @lA;
        EXEC dbo.sp_vx_produccion_corte_mes @mes = '2027-01-01', @instante = NULL, @devolver = 0;
        INSERT @r (n, ok, d) VALUES (N'Tramo abierto sin @instante: enero llega al corte (05:00 UTC del 01/02), no al reloj',
            CASE WHEN (SELECT hasta FROM dbo.ProduccionLoteMes WHERE lote_id = @lA AND mes = '2027-01-01') = '2027-02-01T05:00:00' THEN 1 ELSE 0 END, N'');
        EXEC dbo.sp_vx_produccion_corte_mes @mes = '2027-02-01', @instante = '2027-02-01T09:00:00', @devolver = 0;
        INSERT @r (n, ok, d) VALUES (N'Tramo abierto con @instante: febrero llega solo hasta @instante (4 h)',
            CASE WHEN (SELECT horas FROM dbo.ProduccionLoteMes WHERE lote_id = @lA AND mes = '2027-02-01') = 4.00 THEN 1 ELSE 0 END, N'');
    END

    -- B) Lote del programa de enero que corre en febrero: cuenta en febrero
    IF @lB IS NOT NULL
    BEGIN
        EXEC dbo.sp_vx_produccion_corte_mes @mes = '2027-01-01', @instante = @tope, @devolver = 0;
        EXEC dbo.sp_vx_produccion_corte_mes @mes = '2027-02-01', @instante = @tope, @devolver = 0;
        INSERT @r (n, ok, d) VALUES (N'Lote del programa de enero que corre en febrero: 0 filas en enero y 1 en febrero',
            CASE WHEN (SELECT COUNT(*) FROM dbo.ProduccionLoteMes WHERE lote_id = @lB AND mes = '2027-01-01') = 0
                  AND (SELECT COUNT(*) FROM dbo.ProduccionLoteMes WHERE lote_id = @lB AND mes = '2027-02-01') = 1 THEN 1 ELSE 0 END, N'');
        INSERT @r (n, ok, d) VALUES (N'La vista lo atribuye a febrero',
            CASE WHEN EXISTS (SELECT 1 FROM dbo.vw_EnergiaProductoLinea v JOIN dbo.ProduccionLotes l ON l.lote_id = @lB
                              AND l.producto_id = v.producto_id AND l.formato_id = v.formato_id AND l.linea_id = v.linea_id
                              WHERE v.mes = '2027-02-01' AND v.lotes >= 1) THEN 1 ELSE 0 END, N'');
    END
    ELSE INSERT @r (n, ok, d) VALUES (N'Lote del programa de enero en febrero', 1, N'omitido: no hay lote de programa de enero con un tramo');

    -- C) Modo demo en los dos disparadores (cortes de energia sinteticos; no se borra ninguna fila real)
    DECLARE @pl2 UNIQUEIDENTIFIER = ISNULL(@pl, (SELECT TOP (1) planta_id FROM dbo.Lineas));
    DECLARE @ic1 BIGINT, @ic2 BIGINT, @idc UNIQUEIDENTIFIER;
    INSERT dbo.InterrupcionesEnergiaRed (alcance, clase, planta_id, inicio, fin) VALUES ('PLANTA', 'ENERGIA_PLANTA', @pl2, '2027-01-10T10:00:00', '2027-01-10T11:00:00');
    SET @ic1 = CAST(SCOPE_IDENTITY() AS BIGINT);
    INSERT dbo.InterrupcionesEnergiaRed (alcance, clase, planta_id, inicio, fin) VALUES ('PLANTA', 'ENERGIA_PLANTA', @pl2, '2027-01-11T10:00:00', '2027-01-11T11:00:00');
    SET @ic2 = CAST(SCOPE_IDENTITY() AS BIGINT);
    SET @idc = CONVERT(UNIQUEIDENTIFIER, CAST(@ic1 AS BINARY(16)));
    DELETE FROM dbo.CortesEnergia WHERE corte_id = @idc;
    INSERT @r (n, ok, d) VALUES (N'Modo demo = 1: TR_CortesVista_no_borrar deja borrar', CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.InterrupcionesEnergiaRed WHERE interrupcion_id = @ic1) THEN 1 ELSE 0 END, N'');
    -- Intervalo sintetico (motor y equipo existentes): el insert pasa con modo demo 1 y se bloquea con 0
    DECLARE @mot UNIQUEIDENTIFIER = (SELECT TOP (1) motor_id FROM dbo.Motores ORDER BY motor_id), @eq2 UNIQUEIDENTIFIER = (SELECT TOP (1) equipo_id FROM dbo.Equipos ORDER BY equipo_id);
    SELECT @n1 = COUNT(*) FROM dbo.IntervalosFuncionamiento;
    INSERT INTO dbo.IntervalosFuncionamiento (intervalo_id, motor_id, equipo_id, inicio, fin, duracion_min, tipo_cierre, provenance, creado_en)
    VALUES (NEWID(), @mot, @eq2, '2027-01-10T10:00:00', '2027-01-10T11:00:00', 60, NULL, 'SIMULADA', '2027-01-10T11:00:00');
    INSERT @r (n, ok, d) VALUES (N'Modo demo = 1: TR_IntFun_congelada deja insertar', CASE WHEN (SELECT COUNT(*) FROM dbo.IntervalosFuncionamiento) = @n1 + 1 THEN 1 ELSE 0 END, N'');
    UPDATE dbo.ConfiguracionSistema SET valor = N'0' WHERE clave = 'MODO_DEMO_SIN_SELLO';
    SET @msg = NULL;
    BEGIN TRY
        INSERT INTO dbo.IntervalosFuncionamiento (intervalo_id, motor_id, equipo_id, inicio, fin, duracion_min, tipo_cierre, provenance, creado_en)
        VALUES (NEWID(), @mot, @eq2, '2027-01-12T10:00:00', '2027-01-12T11:00:00', 60, NULL, 'SIMULADA', '2027-01-12T11:00:00');
    END TRY
    BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
    INSERT @r (n, ok, d) VALUES (N'Modo demo = 0: TR_IntFun_congelada bloquea (50401)', CASE WHEN @msg LIKE N'IntervalosFuncionamiento esta congelada%' THEN 1 ELSE 0 END, ISNULL(@msg, N'sin error'));
    -- El THROW de un disparador deja la transaccion sin poder continuar: se deshace y se prueba el otro disparador en una transaccion nueva
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    BEGIN TRANSACTION;
    UPDATE dbo.ConfiguracionSistema SET valor = N'0' WHERE clave = 'MODO_DEMO_SIN_SELLO';
    INSERT dbo.InterrupcionesEnergiaRed (alcance, clase, planta_id, inicio, fin) SELECT TOP (1) 'PLANTA', 'ENERGIA_PLANTA', planta_id, '2027-01-11T10:00:00', '2027-01-11T11:00:00' FROM dbo.Lineas;
    SET @ic2 = CAST(SCOPE_IDENTITY() AS BIGINT);
    SET @msg = NULL;
    BEGIN TRY DELETE FROM dbo.CortesEnergia WHERE corte_id = CONVERT(UNIQUEIDENTIFIER, CAST(@ic2 AS BINARY(16))); END TRY
    BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
    INSERT @r (n, ok, d) VALUES (N'Modo demo = 0: TR_CortesVista_no_borrar bloquea (50400)', CASE WHEN @msg LIKE N'El historial de cortes%' THEN 1 ELSE 0 END, ISNULL(@msg, N'sin error'));
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @r (n, ok, d) VALUES (N'Error inesperado en las pruebas', 0, LEFT(CONCAT(ERROR_NUMBER(), N' linea ', ERROR_LINE(), N': ', ERROR_MESSAGE()), 500));
END CATCH

SELECT CASE WHEN ok = 1 THEN 'OK   ' ELSE 'FALLO' END AS resultado, n AS prueba, d AS detalle FROM @r ORDER BY id;
SELECT @n1 = SUM(CASE WHEN ok = 1 THEN 1 ELSE 0 END), @n2 = SUM(CASE WHEN ok = 0 THEN 1 ELSE 0 END) FROM @r;
PRINT CONCAT('V034 pruebas: ', @n1, ' OK, ', @n2, ' FALLO');
IF @n2 > 0 THROW 51000, N'V034: hay pruebas que fallan.', 1;
GO
