SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- V036_piezas_arranque_pruebas.sql
-- Pruebas de V036 (sensor de piezas solo en el nodo del final de la linea), de la regla de ARRANQUE (CERO en marcha) y de MODO_DEMO_SIN_SELLO.
-- Solo VERTEX_PRUEBA. Todo dentro de BEGIN TRAN ... ROLLBACK. Datos SINTETICOS de 2027 (no tocan datos reales):
--   * Lote 990101 (TERMINADO) en una linea con 2 CEROS reales, uno en la caja con sensor y otro en otra caja de la misma linea, cada uno con piezas.
--   * Lote 990102 (EN PROCESO, tramo con solo el clic de inicio): un CERO conectado y parado, y despues en marcha.
-- Chequeos OK/FALLO impresos; termina con error 51000 si algo falla. Requiere V036 y los procedimientos instalados.
-- ============================================================
SET NOCOUNT ON;
GO
IF DB_NAME() <> 'VERTEX_PRUEBA'
    RAISERROR (N'Estas pruebas solo se ejecutan en VERTEX_PRUEBA.', 20, 1) WITH LOG;
GO
DECLARE @r TABLE (id INT IDENTITY(1, 1), n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @n1 INT, @n2 INT, @x1 DECIMAL(18, 4), @x2 DECIMAL(18, 4), @msg NVARCHAR(400);
DECLARE @h TABLE (confirmadas INT, sellados INT, ocupado BIT);
BEGIN TRY
    BEGIN TRANSACTION;

    -- 0) La marca: una caja con sensor por linea y la columna filtrada unica
    INSERT @r (n, ok, d) VALUES (N'Cada linea con cajas activas tiene exactamente UNA caja con sensor de piezas',
        CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.CajasInversores c WHERE c.linea_id IS NOT NULL AND c.activa = 1
                              GROUP BY c.linea_id HAVING SUM(CASE WHEN c.es_sensor_piezas = 1 THEN 1 ELSE 0 END) <> 1) THEN 1 ELSE 0 END, N'');
    INSERT @r (n, ok, d) VALUES (N'La caja con sensor es la de mayor posicion de su linea',
        CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.CajasInversores s WHERE s.es_sensor_piezas = 1
                              AND EXISTS (SELECT 1 FROM dbo.CajasInversores o WHERE o.linea_id = s.linea_id AND o.activa = 1 AND o.posicion > s.posicion)) THEN 1 ELSE 0 END, N'');
    SET @msg = NULL;
    BEGIN TRY
        UPDATE c SET es_sensor_piezas = 1 FROM dbo.CajasInversores c
        WHERE c.es_sensor_piezas = 0 AND c.linea_id = (SELECT TOP (1) linea_id FROM dbo.CajasInversores WHERE es_sensor_piezas = 1) ;
    END TRY
    BEGIN CATCH SET @msg = ERROR_MESSAGE(); END CATCH
    INSERT @r (n, ok, d) VALUES (N'No se puede marcar una segunda caja con sensor en la misma linea (indice unico filtrado)',
        CASE WHEN @msg LIKE N'%UQ_Cajas_sensor_piezas%' THEN 1 ELSE 0 END, ISNULL(LEFT(@msg, 200), N'sin error'));
    IF XACT_STATE() = -1 ROLLBACK TRANSACTION;
    IF @@TRANCOUNT = 0 BEGIN TRANSACTION;

    -- Datos maestros: linea con sensor, caja S (con sensor), caja N (otra de la linea), un CERO en cada una
    DECLARE @linea UNIQUEIDENTIFIER, @lnum TINYINT, @cS UNIQUEIDENTIFIER, @cN UNIQUEIDENTIFIER, @tS SMALLINT, @tN SMALLINT,
            @eqS UNIQUEIDENTIFIER, @eqN UNIQUEIDENTIFIER, @enS SMALLINT, @enN SMALLINT, @inum SMALLINT, @usr UNIQUEIDENTIFIER,
            @vPz UNIQUEIDENTIFIER, @vCo UNIQUEIDENTIFIER, @pr INT, @fm INT, @carga UNIQUEIDENTIFIER = NEWID();
    SELECT TOP (1) @linea = s.linea_id, @cS = s.caja_id, @cN = o.caja_id, @lnum = ln.numero
    FROM dbo.CajasInversores s
    JOIN dbo.CajasInversores o ON o.linea_id = s.linea_id AND o.caja_id <> s.caja_id AND o.activa = 1 AND o.es_sensor_piezas = 0
    JOIN dbo.Lineas ln ON ln.linea_id = s.linea_id
    WHERE s.es_sensor_piezas = 1 AND s.activa = 1
    ORDER BY ln.numero, o.posicion;
    SELECT @tS = MIN(toma_num) FROM dbo.Tomas WHERE caja_id = @cS;
    SELECT @tN = MIN(toma_num) FROM dbo.Tomas WHERE caja_id = @cN;
    SELECT TOP (1) @eqS = eq.equipo_id, @enS = eq.equipo_num FROM dbo.Equipos eq JOIN dbo.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num AND te.codigo = 'CERO' ORDER BY eq.codigo;
    SELECT TOP (1) @eqN = eq.equipo_id, @enN = eq.equipo_num FROM dbo.Equipos eq JOIN dbo.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num AND te.codigo = 'CERO' WHERE eq.equipo_id <> @eqS ORDER BY eq.codigo;
    SELECT TOP (1) @inum = inversor_num FROM dbo.Inversores ORDER BY inversor_num;
    SELECT TOP (1) @usr = usuario_id FROM dbo.Usuarios ORDER BY usuario_id;
    SELECT @vPz = variable_id FROM dbo.Variables WHERE codigo = 'PIEZAS';
    SELECT @vCo = variable_id FROM dbo.Variables WHERE codigo = 'CORRIENTE_MOTOR';
    SELECT TOP (1) @pr = producto_id FROM dbo.ProduccionProductos ORDER BY producto_id;
    SELECT TOP (1) @fm = formato_id FROM dbo.ProduccionFormatos ORDER BY formato_id;
    INSERT @r (n, ok, d) VALUES (N'Hay linea con caja de sensor y otra caja, dos CEROS, inversor y datos maestros para las pruebas',
        CASE WHEN @linea IS NOT NULL AND @cN IS NOT NULL AND @tS IS NOT NULL AND @tN IS NOT NULL AND @eqS IS NOT NULL AND @eqN IS NOT NULL
                  AND @inum IS NOT NULL AND @usr IS NOT NULL AND @vPz IS NOT NULL AND @vCo IS NOT NULL AND @pr IS NOT NULL AND @fm IS NOT NULL THEN 1 ELSE 0 END, N'');

    -- ===== A) Piezas solo del nodo marcado =====
    -- Lecturas 5 min (10:00 y 10:05 del 05/04/2027) de cada CERO en su toma; piezas 500 (CERO de la caja con sensor) y 700 (CERO de la otra caja)
    INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, energia_wh, atraso_min, calidad, origen)
    SELECT t.i, t.tn, @inum, t.en, 300, 0, 1, 0, 0, 1000, 0, 0, 2
    FROM (VALUES ('2027-04-05T10:00:00', @tS, @enS), ('2027-04-05T10:05:00', @tS, @enS), ('2027-04-05T10:00:00', @tN, @enN), ('2027-04-05T10:05:00', @tN, @enN)) t (i, tn, en);
    INSERT dbo.Mediciones (variable_id, equipo_id, valor, unidad, event_time, provenance)
    VALUES (@vPz, @eqS, 500, 'pz', '2027-04-05T10:07:00', 'SIMULADA'), (@vPz, @eqN, 700, 'pz', '2027-04-05T10:07:00', 'SIMULADA'),
           (@vCo, @eqS, 5, 'A', '2027-04-05T10:07:00', 'SIMULADA'), (@vCo, @eqN, 5, 'A', '2027-04-05T10:07:00', 'SIMULADA');
    DECLARE @lA INT, @trA INT;
    INSERT dbo.ProduccionLotes (numero, producto_id, formato_id, linea, inicio_prog, fin_prog, m2_programados, estado, adelantado, carga_id, creado_por, creado_en,
                                linea_id, m2_stock, umbral_pct, codigo, inicio_real, fin_real, origen_lote)
    VALUES (990101, @pr, @fm, @lnum, '2027-04-05T10:00:00', '2027-04-05T12:00:00', 1000, 'TERMINADO', 0, @carga, @usr, '2026-12-20T00:00:00',
            @linea, 0, 10, 'T036-A', '2027-04-05T10:00:00', '2027-04-05T12:00:00', 'FUERA_PROGRAMA');
    SET @lA = CAST(SCOPE_IDENTITY() AS INT);
    INSERT dbo.ProduccionTramos (lote_id, numero, linea, formato_id, area_m2, inicio_clic, inicio_por, inicio_nota, inicio_real, inicio_fuente,
                                 cierre_tipo, cierre_clic, cierre_por, cierre_nota, fin_real, fin_fuente)
    VALUES (@lA, 1, @lnum, @fm, 0.36, '2027-04-05T10:00:00', @usr, N'Tramo sintetico T036-A', '2027-04-05T10:00:00', 'CLIC',
            'FINALIZAR', '2027-04-05T12:00:00', @usr, N'Cierre sintetico T036-A', '2027-04-05T12:00:00', 'CLIC');
    SET @trA = CAST(SCOPE_IDENTITY() AS INT);

    SELECT @x1 = SUM(f.piezas) FROM dbo.fn_vx_produccion_tramo_ceros(@trA) f;
    INSERT @r (n, ok, d) VALUES (N'Piezas del tramo = solo las del CERO de la caja con sensor (500), no 500 + 700', CASE WHEN @x1 = 500 THEN 1 ELSE 0 END, CONCAT(N'suma = ', @x1));
    SELECT @n1 = COUNT(*) FROM dbo.fn_vx_produccion_tramo_ceros(@trA) f WHERE f.caja_id = @cN AND (f.piezas IS NOT NULL OR f.obs_suma_ms IS NOT NULL);
    SELECT @n2 = COUNT(*) FROM dbo.fn_vx_produccion_tramo_ceros(@trA) f WHERE f.caja_id = @cN;
    INSERT @r (n, ok, d) VALUES (N'La fila del CERO de la otra caja existe (horas, kWh) pero con piezas y obstruido NULL', CASE WHEN @n2 >= 1 AND @n1 = 0 THEN 1 ELSE 0 END, CONCAT(@n2, N' filas, ', @n1, N' con piezas'));
    SELECT @x1 = r.piezas_prom FROM dbo.fn_vx_produccion_tramo_resumen(@trA) r;
    INSERT @r (n, ok, d) VALUES (N'Resumen del tramo: piezas_prom = 500 y perdida NULL',
        CASE WHEN @x1 = 500 AND NOT EXISTS (SELECT 1 FROM dbo.fn_vx_produccion_tramo_resumen(@trA) r WHERE r.perdida IS NOT NULL) THEN 1 ELSE 0 END, CONCAT(N'piezas_prom = ', @x1));
    EXEC dbo.sp_vx_produccion_corte_mes @mes = '2027-04-01', @instante = '2027-05-01T05:00:00', @devolver = 0;
    SELECT @x1 = piezas, @x2 = m2 FROM dbo.ProduccionLoteMes WHERE lote_id = @lA AND mes = '2027-04-01';
    INSERT @r (n, ok, d) VALUES (N'Corte del mes: piezas del lote = 500 y m2 = 500 x 0,36 = 180', CASE WHEN @x1 = 500 AND ABS(@x2 - 180) < 0.01 THEN 1 ELSE 0 END, CONCAT(@x1, N' / ', @x2));

    -- ===== B) Arranque: solo un CERO EN MARCHA arranca el lote =====
    DECLARE @lB INT, @trB INT, @ini DATETIME2(3), @fte VARCHAR(7);
    INSERT dbo.ProduccionLotes (numero, producto_id, formato_id, linea, inicio_prog, fin_prog, m2_programados, estado, adelantado, carga_id, creado_por, creado_en,
                                linea_id, m2_stock, umbral_pct, codigo, origen_lote)
    VALUES (990102, @pr, @fm, @lnum, '2027-05-10T10:00:00', '2027-05-10T20:00:00', 1000, 'EN_PROCESO', 0, @carga, @usr, '2026-12-20T00:00:00',
            @linea, 0, 10, 'T036-B', 'FUERA_PROGRAMA');
    SET @lB = CAST(SCOPE_IDENTITY() AS INT);
    INSERT dbo.ProduccionTramos (lote_id, numero, linea, formato_id, area_m2, inicio_clic, inicio_por, inicio_nota)
    VALUES (@lB, 1, @lnum, @fm, 0.36, '2027-05-10T10:00:00', @usr, N'Tramo sintetico T036-B');
    SET @trB = CAST(SCOPE_IDENTITY() AS INT);
    -- El CERO esta conectado a la linea (lectura de 5 min en su toma a las 10:00) y manda paquetes de corriente 0 (parado)
    INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, energia_wh, atraso_min, calidad, origen)
    VALUES ('2027-05-10T10:00:00', @tN, @inum, @enN, 0, 0, 1, 0, 0, 0, 0, 0, 2);
    INSERT dbo.Mediciones (variable_id, equipo_id, valor, unidad, event_time, received_time, provenance)
    VALUES (@vCo, @eqN, 0, 'A', '2027-05-10T09:50:00', '2027-05-10T09:50:00', 'SIMULADA'),    -- antes del clic: el CERO ya enviaba datos (evita el respaldo por silencio)
           (@vCo, @eqN, 0, 'A', '2027-05-10T10:03:00', '2027-05-10T10:03:00', 'SIMULADA');   -- conectado pero parado
    UPDATE dbo.ConfiguracionSistema SET valor = N'1' WHERE clave = 'MODO_DEMO_SIN_SELLO';
    DELETE FROM @h; INSERT @h EXEC dbo.sp_vx_produccion_horas_confirmar @instante = '2027-05-10T10:08:00';
    SELECT @ini = inicio_real FROM dbo.ProduccionTramos WHERE tramo_id = @trB;
    INSERT @r (n, ok, d) VALUES (N'CERO conectado pero con corriente 0: NO da la hora de arranque (inicio_real sigue NULL)', CASE WHEN @ini IS NULL THEN 1 ELSE 0 END, ISNULL(CONVERT(VARCHAR(23), @ini, 126), N'NULL'));
    INSERT dbo.Mediciones (variable_id, equipo_id, valor, unidad, event_time, received_time, provenance)
    VALUES (@vCo, @eqN, 4.5, 'A', '2027-05-10T10:10:00', '2027-05-10T10:10:00', 'SIMULADA');   -- ahora en marcha
    DELETE FROM @h; INSERT @h EXEC dbo.sp_vx_produccion_horas_confirmar @instante = '2027-05-10T10:12:00';
    SELECT @ini = inicio_real, @fte = inicio_fuente FROM dbo.ProduccionTramos WHERE tramo_id = @trB;
    INSERT @r (n, ok, d) VALUES (N'CERO en marcha: inicio_real = hora de su primer paquete con corriente (10:10, fuente PAQUETE)',
        CASE WHEN @ini = '2027-05-10T10:10:00' AND @fte = 'PAQUETE' THEN 1 ELSE 0 END, CONCAT(CONVERT(VARCHAR(23), @ini, 126), N' ', @fte));

    -- ===== C) Sin sellos con MODO_DEMO_SIN_SELLO = 1 =====
    INSERT @r (n, ok, d) VALUES (N'Modo demo = 1: confirmar horas NO sella el tramo cerrado (sellado_en NULL, sin foto por caja)',
        CASE WHEN (SELECT sellado_en FROM dbo.ProduccionTramos WHERE tramo_id = @trA) IS NULL
              AND NOT EXISTS (SELECT 1 FROM dbo.ProduccionTramoCajas WHERE tramo_id = @trA) THEN 1 ELSE 0 END, N'');
    INSERT @r (n, ok, d) VALUES (N'Modo demo = 1: ningun sello lote x mes x equipo del lote de prueba',
        CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.ProduccionLoteEquipo WHERE lote_id IN (@lA, @lB)) THEN 1 ELSE 0 END, N'');
    -- Con modo demo = 0 el mismo procedimiento sella como siempre
    UPDATE dbo.ConfiguracionSistema SET valor = N'0' WHERE clave = 'MODO_DEMO_SIN_SELLO';
    DELETE FROM @h; INSERT @h EXEC dbo.sp_vx_produccion_horas_confirmar @instante = '2027-05-10T10:12:00';
    INSERT @r (n, ok, d) VALUES (N'Modo demo = 0: el mismo tramo cerrado SI se sella',
        CASE WHEN (SELECT sellado_en FROM dbo.ProduccionTramos WHERE tramo_id = @trA) IS NOT NULL THEN 1 ELSE 0 END, N'');
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @r (n, ok, d) VALUES (N'Error inesperado en las pruebas', 0, LEFT(CONCAT(ERROR_NUMBER(), N' linea ', ERROR_LINE(), N': ', ERROR_MESSAGE()), 500));
END CATCH

SELECT CASE WHEN ok = 1 THEN 'OK   ' ELSE 'FALLO' END AS resultado, n AS prueba, d AS detalle FROM @r ORDER BY id;
SELECT @n1 = SUM(CASE WHEN ok = 1 THEN 1 ELSE 0 END), @n2 = SUM(CASE WHEN ok = 0 THEN 1 ELSE 0 END) FROM @r;
PRINT CONCAT('V036 pruebas: ', @n1, ' OK, ', @n2, ' FALLO');
IF @n2 > 0 THROW 51000, N'V036: hay pruebas que fallan.', 1;
GO
