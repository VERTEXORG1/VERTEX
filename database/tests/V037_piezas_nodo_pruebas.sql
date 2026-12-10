SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- V037_piezas_nodo_pruebas.sql
-- Pruebas de V037 (piezas por NODO): el nodo de la caja con sensor envia PIEZAS aunque su CERO este apagado; un paquete solo de nodo NO arranca un lote;
-- las piezas de otra caja no cuentan. Solo VERTEX_PRUEBA. Todo dentro de BEGIN TRAN ... ROLLBACK. Datos SINTETICOS de 2027.
--   * Caja S (con sensor): SIN CERO con lecturas (apagado). Su nodo manda piezas por sp_vx_captura_lote_recibir (formato B, nodo.piezas).
--   * Caja N (otra de la linea): un CERO con lecturas (en marcha); su nodo tambien manda piezas (999), que no deben contar.
-- Chequeos OK/FALLO impresos; termina con error 51000 si algo falla. Requiere V036, V037 y los procedimientos instalados.
-- ============================================================
SET NOCOUNT ON;
GO
IF DB_NAME() <> 'VERTEX_PRUEBA'
    RAISERROR (N'Estas pruebas solo se ejecutan en VERTEX_PRUEBA.', 20, 1) WITH LOG;
GO
DECLARE @r TABLE (id INT IDENTITY(1, 1), n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @n1 INT, @n2 INT, @x1 DECIMAL(18, 4), @x2 DECIMAL(18, 4), @msg NVARCHAR(400);
DECLARE @h TABLE (confirmadas INT, sellados INT, ocupado BIT);
CREATE TABLE #res (recibidas INT, nuevas INT, duplicadas INT, mediciones INT, ventanas_nodo INT, eventos INT, omitidas INT);
BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE @linea UNIQUEIDENTIFIER, @lnum TINYINT, @cS UNIQUEIDENTIFIER, @cN UNIQUEIDENTIFIER, @tN SMALLINT, @eqN UNIQUEIDENTIFIER, @enN SMALLINT,
            @inum SMALLINT, @usr UNIQUEIDENTIFIER, @vCo UNIQUEIDENTIFIER, @pr INT, @fm INT, @carga UNIQUEIDENTIFIER = NEWID(),
            @dS VARCHAR(50), @dN VARCHAR(50), @j NVARCHAR(MAX);
    SELECT TOP (1) @linea = s.linea_id, @cS = s.caja_id, @cN = o.caja_id, @lnum = ln.numero
    FROM dbo.CajasInversores s
    JOIN dbo.CajasInversores o ON o.linea_id = s.linea_id AND o.caja_id <> s.caja_id AND o.activa = 1 AND o.es_sensor_piezas = 0
    JOIN dbo.Lineas ln ON ln.linea_id = s.linea_id
    WHERE s.es_sensor_piezas = 1 AND s.activa = 1
      AND EXISTS (SELECT 1 FROM dbo.AsignacionNodoCaja a WHERE a.caja_id = s.caja_id AND a.hasta IS NULL)
      AND EXISTS (SELECT 1 FROM dbo.AsignacionNodoCaja a WHERE a.caja_id = o.caja_id AND a.hasta IS NULL)
    ORDER BY ln.numero, o.posicion;
    SELECT @dS = d.codigo FROM dbo.AsignacionNodoCaja a JOIN dbo.Nodos nn ON nn.nodo_id = a.nodo_id JOIN dbo.Dispositivos d ON d.dispositivo_id = nn.dispositivo_id WHERE a.caja_id = @cS AND a.hasta IS NULL;
    SELECT @dN = d.codigo FROM dbo.AsignacionNodoCaja a JOIN dbo.Nodos nn ON nn.nodo_id = a.nodo_id JOIN dbo.Dispositivos d ON d.dispositivo_id = nn.dispositivo_id WHERE a.caja_id = @cN AND a.hasta IS NULL;
    SELECT @tN = MIN(toma_num) FROM dbo.Tomas WHERE caja_id = @cN;
    SELECT TOP (1) @eqN = eq.equipo_id, @enN = eq.equipo_num FROM dbo.Equipos eq JOIN dbo.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num AND te.codigo = 'CERO' ORDER BY eq.codigo;
    SELECT TOP (1) @inum = inversor_num FROM dbo.Inversores ORDER BY inversor_num;
    SELECT TOP (1) @usr = usuario_id FROM dbo.Usuarios ORDER BY usuario_id;
    SELECT @vCo = variable_id FROM dbo.Variables WHERE codigo = 'CORRIENTE_MOTOR';
    SELECT TOP (1) @pr = producto_id FROM dbo.ProduccionProductos ORDER BY producto_id;
    SELECT TOP (1) @fm = formato_id FROM dbo.ProduccionFormatos ORDER BY formato_id;
    INSERT @r (n, ok, d) VALUES (N'Existe LecturasPiezasNodo y hay linea con caja de sensor, otra caja, sus nodos, un CERO y datos maestros',
        CASE WHEN OBJECT_ID(N'dbo.LecturasPiezasNodo', N'U') IS NOT NULL AND @linea IS NOT NULL AND @cN IS NOT NULL AND @dS IS NOT NULL AND @dN IS NOT NULL AND @tN IS NOT NULL
                  AND @eqN IS NOT NULL AND @inum IS NOT NULL AND @usr IS NOT NULL AND @vCo IS NOT NULL AND @pr IS NOT NULL AND @fm IS NOT NULL THEN 1 ELSE 0 END, N'');

    -- ===== A) Captura: el nodo guarda piezas por caja sin CERO, sin sonda y sin tomas =====
    -- Ventanas del nodo S: 10:00 (= inicio, no cuenta: ventana anterior), 10:05 (100), 10:10 (150), 12:05 (77, despues del fin: no cuenta); obs_suma_ms 1000/1500
    SET @j = N'[{"instante":"2027-04-05T10:00:00","nodo":{"piezas":33,"obs_suma_ms":300}},{"instante":"2027-04-05T10:05:00","nodo":{"piezas":100,"obs_suma_ms":1000}},'
           + N'{"instante":"2027-04-05T10:10:00","nodo":{"piezas":150,"obs_suma_ms":1500}},{"instante":"2027-04-05T12:05:00","nodo":{"piezas":77,"obs_suma_ms":770}}]';
    DELETE #res; INSERT #res EXEC dbo.sp_vx_captura_lote_recibir @dispositivo_codigo = @dS, @lecturas = @j, @provenance = 'SIMULADA';
    SELECT @n1 = COUNT(*) FROM dbo.LecturasPiezasNodo WHERE caja_id = @cS AND instante >= '2027-04-05T10:00:00' AND instante <= '2027-04-05T12:05:00';
    INSERT @r (n, ok, d) VALUES (N'El nodo de la caja con sensor guarda sus 4 ventanas de piezas sin CERO ni sonda ni tomas', CASE WHEN @n1 = 4 THEN 1 ELSE 0 END, CONCAT(@n1, N' filas'));
    DELETE #res; INSERT #res EXEC dbo.sp_vx_captura_lote_recibir @dispositivo_codigo = @dS, @lecturas = @j, @provenance = 'SIMULADA';
    SELECT @n1 = COUNT(*) FROM dbo.LecturasPiezasNodo WHERE caja_id = @cS AND instante >= '2027-04-05T10:00:00' AND instante <= '2027-04-05T12:05:00';
    INSERT @r (n, ok, d) VALUES (N'Reenviar el mismo lote no duplica las piezas', CASE WHEN @n1 = 4 THEN 1 ELSE 0 END, CONCAT(@n1, N' filas'));
    -- El nodo de la OTRA caja tambien manda piezas (999 por ventana): se guardan en su caja pero no deben contar en el tramo
    SET @j = N'[{"instante":"2027-04-05T10:05:00","nodo":{"piezas":999,"obs_suma_ms":9990}},{"instante":"2027-04-05T10:10:00","nodo":{"piezas":999,"obs_suma_ms":9990}}]';
    DELETE #res; INSERT #res EXEC dbo.sp_vx_captura_lote_recibir @dispositivo_codigo = @dN, @lecturas = @j, @provenance = 'SIMULADA';
    SELECT @n1 = COUNT(*) FROM dbo.LecturasPiezasNodo WHERE caja_id = @cN AND instante IN ('2027-04-05T10:05:00', '2027-04-05T10:10:00');
    INSERT @r (n, ok, d) VALUES (N'Las piezas del nodo de otra caja se guardan en SU caja', CASE WHEN @n1 = 2 THEN 1 ELSE 0 END, CONCAT(@n1, N' filas'));

    -- ===== B) Tramo: piezas = las del nodo de la caja con sensor, aunque su CERO este apagado =====
    -- El unico CERO con lecturas esta en la otra caja (N); la caja con sensor no tiene CERO con lecturas
    INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, energia_wh, atraso_min, calidad, origen)
    VALUES ('2027-04-05T10:05:00', @tN, @inum, @enN, 300, 0, 1, 0, 0, 1000, 0, 0, 2), ('2027-04-05T10:10:00', @tN, @inum, @enN, 300, 0, 1, 0, 0, 1000, 0, 0, 2);
    DECLARE @lA INT, @trA INT;
    INSERT dbo.ProduccionLotes (numero, producto_id, formato_id, linea, inicio_prog, fin_prog, m2_programados, estado, adelantado, carga_id, creado_por, creado_en,
                                linea_id, m2_stock, umbral_pct, codigo, inicio_real, fin_real, origen_lote)
    VALUES (990201, @pr, @fm, @lnum, '2027-04-05T10:00:00', '2027-04-05T12:00:00', 1000, 'TERMINADO', 0, @carga, @usr, '2026-12-20T00:00:00',
            @linea, 0, 10, 'T037-A', '2027-04-05T10:00:00', '2027-04-05T12:00:00', 'FUERA_PROGRAMA');
    SET @lA = CAST(SCOPE_IDENTITY() AS INT);
    INSERT dbo.ProduccionTramos (lote_id, numero, linea, formato_id, area_m2, inicio_clic, inicio_por, inicio_nota, inicio_real, inicio_fuente,
                                 cierre_tipo, cierre_clic, cierre_por, cierre_nota, fin_real, fin_fuente)
    VALUES (@lA, 1, @lnum, @fm, 0.36, '2027-04-05T10:00:00', @usr, N'Tramo sintetico T037-A', '2027-04-05T10:00:00', 'CLIC',
            'FINALIZAR', '2027-04-05T12:00:00', @usr, N'Cierre sintetico T037-A', '2027-04-05T12:00:00', 'CLIC');
    SET @trA = CAST(SCOPE_IDENTITY() AS INT);
    SELECT @x1 = SUM(f.piezas), @x2 = SUM(f.obs_suma_ms) FROM dbo.fn_vx_produccion_tramo_ceros(@trA) f;
    INSERT @r (n, ok, d) VALUES (N'Piezas del tramo = 250 (100 + 150 del nodo de la caja con sensor); no cuentan 10:00, 12:05 ni las 999 de otra caja', CASE WHEN @x1 = 250 AND @x2 = 2500 THEN 1 ELSE 0 END, CONCAT(N'piezas ', @x1, N' obs ', @x2));
    SELECT @n1 = COUNT(*) FROM dbo.fn_vx_produccion_tramo_ceros(@trA) f WHERE f.equipo_id IS NULL AND f.caja_id = @cS AND f.piezas = 250;
    SELECT @n2 = COUNT(*) FROM dbo.fn_vx_produccion_tramo_ceros(@trA) f WHERE f.equipo_id IS NOT NULL AND (f.piezas IS NOT NULL OR f.obs_suma_ms IS NOT NULL);
    INSERT @r (n, ok, d) VALUES (N'Una fila de nodo (sin CERO) lleva las piezas y las filas de CERO salen con piezas NULL', CASE WHEN @n1 = 1 AND @n2 = 0 THEN 1 ELSE 0 END, CONCAT(@n1, N' fila de nodo, ', @n2, N' CEROS con piezas'));
    SELECT @n1 = COUNT(*) FROM dbo.fn_vx_produccion_tramo_ceros(@trA) f WHERE f.equipo_id = @eqN AND f.caja_id = @cN;
    INSERT @r (n, ok, d) VALUES (N'El CERO en marcha de la otra caja sigue con su fila (horas, kWh)', CASE WHEN @n1 = 1 THEN 1 ELSE 0 END, CONCAT(@n1, N' filas'));
    SELECT @x1 = f.horas FROM dbo.fn_vx_produccion_tramo_ceros(@trA) f WHERE f.equipo_id = @eqN AND f.caja_id = @cN;
    INSERT @r (n, ok, d) VALUES (N'Horas del CERO desde la tabla ancha (2 lecturas de 300 s = 0,1667 h)', CASE WHEN ABS(@x1 - 0.1667) < 0.001 THEN 1 ELSE 0 END, CONCAT(N'horas ', @x1));
    SELECT @x1 = r.piezas_prom, @x2 = r.m2_prom FROM dbo.fn_vx_produccion_tramo_resumen(@trA) r;
    INSERT @r (n, ok, d) VALUES (N'Resumen: piezas_prom = 250 y m2 = 90, obstruido 0,01 s/pieza',
        CASE WHEN @x1 = 250 AND ABS(@x2 - 90) < 0.01 AND EXISTS (SELECT 1 FROM dbo.fn_vx_produccion_tramo_resumen(@trA) r WHERE ABS(r.obstruido_s - 0.01) < 0.0001) THEN 1 ELSE 0 END, CONCAT(@x1, N' / ', @x2));
    SELECT @x1 = SUM(c.piezas), @x2 = SUM(c.m2) FROM dbo.fn_vx_produccion_tramo_cajas(@trA) c;
    INSERT @r (n, ok, d) VALUES (N'Tabla de cajas: piezas = 250 y m2 = 90', CASE WHEN @x1 = 250 AND ABS(@x2 - 90) < 0.01 THEN 1 ELSE 0 END, CONCAT(@x1, N' / ', @x2));
    EXEC dbo.sp_vx_produccion_corte_mes @mes = '2027-04-01', @instante = '2027-05-01T05:00:00', @devolver = 0;
    SELECT @x1 = piezas, @x2 = m2 FROM dbo.ProduccionLoteMes WHERE lote_id = @lA AND mes = '2027-04-01';
    INSERT @r (n, ok, d) VALUES (N'Corte del mes: piezas del lote = 250 y m2 = 90 (aunque el CERO de la caja con sensor este apagado)', CASE WHEN @x1 = 250 AND ABS(@x2 - 90) < 0.01 THEN 1 ELSE 0 END, CONCAT(@x1, N' / ', @x2));

    -- ===== C) Un paquete solo de nodo NO da hora de arranque =====
    DECLARE @lB INT, @trB INT, @ini DATETIME2(3);
    INSERT dbo.ProduccionLotes (numero, producto_id, formato_id, linea, inicio_prog, fin_prog, m2_programados, estado, adelantado, carga_id, creado_por, creado_en,
                                linea_id, m2_stock, umbral_pct, codigo, origen_lote)
    VALUES (990202, @pr, @fm, @lnum, '2027-05-10T10:00:00', '2027-05-10T20:00:00', 1000, 'EN_PROCESO', 0, @carga, @usr, '2026-12-20T00:00:00',
            @linea, 0, 10, 'T037-B', 'FUERA_PROGRAMA');
    SET @lB = CAST(SCOPE_IDENTITY() AS INT);
    INSERT dbo.ProduccionTramos (lote_id, numero, linea, formato_id, area_m2, inicio_clic, inicio_por, inicio_nota)
    VALUES (@lB, 1, @lnum, @fm, 0.36, '2027-05-10T10:00:00', @usr, N'Tramo sintetico T037-B');
    SET @trB = CAST(SCOPE_IDENTITY() AS INT);
    -- El CERO de la caja N esta conectado (lectura a las 10:00, paquete previo al clic: evita el respaldo por silencio) pero parado; el nodo S manda piezas
    INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, corr_prom_ca, energia_wh, atraso_min, calidad, origen)
    VALUES ('2027-05-10T09:55:00', @tN, @inum, @enN, 0, 0, 1, 0, 0, 0, 0, 0, 0, 2),    -- antes del clic: el CERO ya enviaba datos (evita el respaldo por silencio)
           ('2027-05-10T10:00:00', @tN, @inum, @enN, 0, 0, 1, 0, 0, 0, 0, 0, 0, 2);    -- conectado pero parado (corriente 0)
    SET @j = N'[{"instante":"2027-05-10T10:05:00","nodo":{"piezas":120,"obs_suma_ms":1200}}]';
    DELETE #res; INSERT #res EXEC dbo.sp_vx_captura_lote_recibir @dispositivo_codigo = @dS, @lecturas = @j, @provenance = 'SIMULADA';
    UPDATE dbo.ConfiguracionSistema SET valor = N'1' WHERE clave = 'MODO_DEMO_SIN_SELLO';
    DELETE FROM @h; INSERT @h EXEC dbo.sp_vx_produccion_horas_confirmar @instante = '2027-05-10T10:08:00';
    SELECT @ini = inicio_real FROM dbo.ProduccionTramos WHERE tramo_id = @trB;
    INSERT @r (n, ok, d) VALUES (N'Un paquete solo del nodo (piezas) y un CERO conectado con corriente 0 NO dan la hora de arranque (inicio_real sigue NULL)', CASE WHEN @ini IS NULL THEN 1 ELSE 0 END, ISNULL(CONVERT(VARCHAR(23), @ini, 126), N'NULL'));
    INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, corr_prom_ca, energia_wh, atraso_min, calidad, origen)
    VALUES ('2027-05-10T10:10:00', @tN, @inum, @enN, 300, 1, 1, 1, 0, 450, 1000, 0, 0, 2);   -- ahora en marcha
    DELETE FROM @h; INSERT @h EXEC dbo.sp_vx_produccion_horas_confirmar @instante = '2027-05-10T10:12:00';
    SELECT @ini = inicio_real FROM dbo.ProduccionTramos WHERE tramo_id = @trB;
    INSERT @r (n, ok, d) VALUES (N'Con una lectura de 5 min de un CERO en marcha (sonda + corriente) el lote arranca en esa hora (10:10)', CASE WHEN @ini = '2027-05-10T10:10:00' THEN 1 ELSE 0 END, ISNULL(CONVERT(VARCHAR(23), @ini, 126), N'NULL'));

    -- ===== D) Con modo demo = 0 el sello acepta la fila de nodo (equipo_id y cero_codigo NULL) =====
    UPDATE dbo.ConfiguracionSistema SET valor = N'0' WHERE clave = 'MODO_DEMO_SIN_SELLO';
    DELETE FROM @h; INSERT @h EXEC dbo.sp_vx_produccion_horas_confirmar @instante = '2027-05-10T10:12:00';
    SELECT @n1 = COUNT(*) FROM dbo.ProduccionTramoCajas WHERE tramo_id = @trA AND equipo_id IS NULL AND cero_codigo IS NULL AND piezas = 250;
    INSERT @r (n, ok, d) VALUES (N'Sello: la foto del tramo guarda la fila de nodo con las 250 piezas', CASE WHEN @n1 = 1 THEN 1 ELSE 0 END, CONCAT(@n1, N' fila'));
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @r (n, ok, d) VALUES (N'Error inesperado en las pruebas', 0, LEFT(CONCAT(ERROR_NUMBER(), N' linea ', ERROR_LINE(), N': ', ERROR_MESSAGE()), 500));
END CATCH

SELECT CASE WHEN ok = 1 THEN 'OK   ' ELSE 'FALLO' END AS resultado, n AS prueba, d AS detalle FROM @r ORDER BY id;
SELECT @n1 = SUM(CASE WHEN ok = 1 THEN 1 ELSE 0 END), @n2 = SUM(CASE WHEN ok = 0 THEN 1 ELSE 0 END) FROM @r;
PRINT CONCAT('V037 pruebas: ', @n1, ' OK, ', @n2, ' FALLO');
IF @n2 > 0 THROW 51000, N'V037: hay pruebas que fallan.', 1;
GO
