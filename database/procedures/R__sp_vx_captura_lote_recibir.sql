SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_captura_lote_recibir.sql
-- Guarda un lote de lecturas de un dispositivo de captura. Dos formatos (se pueden mandar juntos):
--
-- A) Piloto (V010, sin cambios): @registros, arreglo JSON que arma el backend (ya validado):
--      [{ "record_id": "2026-11-24T14:37:00Z", "event_time": "2026-11-24T14:37:00.000",
--         "registro": { "equipo": "CERO-011", "seq": 5, "event_time": "...Z",
--                       "lecturas": { "TEMPERATURA_MOT": 31.5, "CORRIENTE_MOTOR": 0 } } }]
--    Una fila en RegistrosOriginales y una en Mediciones por cada variable con valor (null = sin lectura). Duplicados: si el
--    dispositivo ya envio ese event_time la lectura se ignora. equipo_id = CERO del dispositivo.
--
-- B) [S2] Por toma (V020), formato del nodo: @lecturas, arreglo JSON de ventanas de 5 minutos del NODO del dispositivo
--    (Nodos.dispositivo_id; @nodo_mac, si se manda, debe coincidir):
--      [{ "instante": "2026-07-01T00:05:00",              -- fin de la ventana, UTC, minuto multiplo de 5 y segundo 0 (50400 si no)
--         "recibido_en": "...",                           -- solo con @provenance <> 'REAL' (reenvio/minado); si no, la hora del servidor
--         "nodo":  { "rssi_prom_dbm": -61, "rssi_min_dbm": -70, "bssid": "AABBCCDDEEFF", "canal": 6, "reconexiones": 0,
--                    "seg_sin_red": 0, "causa_reinicio": 1, "uptime_s": 3600, "cola": 0, "modbus_errores": 0,
--                    "latencia_ms": 12, "heap_libre_kb": 180, "t_nodo_c": 41, "v_alim_mv": 5030, "bateria_pct": null,
--                    "piezas": 110, "obs_suma_ms": 4200 },   -- [V037] solo el nodo de la caja con sensor de piezas (opcional)
--         "tomas": [{ "toma_num": 1, "sonda_rom": "28FF...",  -- sonda_rom opcional: identifica el CERO
--                     "seg_marcha": 300, "arranques": 0, "muestras": 300, "estado_bits": 1, "falla_bits": 0,
--                     "frec_ref_chz": 4500, ... }] }]      -- demas columnas = las de LecturasInversor5min, ya en enteros
--    Escribe, en lote y por conjuntos (sin filas sueltas): LecturasNodo5min (salud del nodo y latido), LecturasInversor5min
--    (tabla ancha; equipo_num por la sonda o por el CERO vigente de la toma, NULL si no se conoce; inversor_num por el inversor
--    vigente de la toma), RegistrosOriginales (el lote entero en payload_comprimido = COMPRESS; raw_payload NULL; idempotente
--    por huella SHA-256) y los EventosInversor de las ventanas nuevas:
--      CAMBIO_FRECUENCIA  referencia distinta de la ventana anterior en >= FREC_CAMBIO_MIN_HZ (en marcha)  [antes, despues = chz]
--      ARRANQUE           arranques > 0                                    [arranques, pico de corriente en cA]
--      FALLA / REARME     falla_codigo > 0 que empieza / vuelve a 0 (FALLA.fin = REARME)   [codigo]
--      ALARMA             alarma_codigo > 0 que empieza                                      [codigo]
--      SOBRECARGA         sobrecarga termica sobre el umbral vigente (dbo.fn_vx_umbral, SOBRECARGA_TERMICA)
--    Los parametros se leen con dbo.fn_vx_parametro en el instante de la ventana. Una ventana repetida (mismo instante y
--    toma / nodo) se ignora. Una toma que no existe, o que no es de la caja del nodo, es 50400; una toma sin inversor vigente se
--    omite (cuenta en omitidas). Las sesiones de marcha y las interrupciones se derivan despues con dbo.sp_vx_sesiones_revisar y
--    dbo.sp_vx_interrupciones_revisar (las llama el cron del backend / el minado).
--
-- [V032] REGLA DE SONDA: equipo_num sale SOLO de la sonda (Sondas.rom -> AsignacionSondaCero -> Equipos, cualquier equipo). El historial
--    de la toma (TomaInversorHistorial) solo da el inversor. Sin sonda que identifique el equipo la ventana queda huerfana (equipo_num NULL),
--    se abre/actualiza el aviso por caja e inversor (dbo.AvisosLecturasSinIdentificar) y, cuando una sonda identifica el equipo, el lote llama
--    a dbo.sp_vx_huerfanas_reatribuir y las huerfanas anteriores pasan solas al equipo y el aviso se apaga. Con @con_alarma = 1 se devuelve
--    ademas un segundo conjunto: caja_num, caja_codigo, inversor_num, toma_en_caja, desde, ventanas de los avisos ACTIVOS de las cajas del nodo.
-- Devuelve: recibidas, nuevas, duplicadas, mediciones (como siempre; en B recibidas/nuevas cuentan lecturas de toma y mediciones = 0)
--           y al final, [S2]: ventanas_nodo (filas nuevas de LecturasNodo5min), eventos (EventosInversor nuevos), omitidas.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_captura_lote_recibir
    @dispositivo_codigo VARCHAR(50),
    @registros          NVARCHAR(MAX) = NULL,
    @provenance         VARCHAR(20)   = 'REAL',
    @lecturas           NVARCHAR(MAX) = NULL,
    @nodo_mac           VARCHAR(12)   = NULL,
    @con_alarma         BIT           = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @dispositivo_id UNIQUEIDENTIFIER, @equipo_id UNIQUEIDENTIFIER;
    SELECT @dispositivo_id = dispositivo_id, @equipo_id = equipo_id
    FROM dbo.Dispositivos
    WHERE codigo = @dispositivo_codigo AND activo = 1;

    IF @dispositivo_id IS NULL
        THROW 50404, 'Dispositivo no registrado.', 1;
    IF @registros IS NULL AND @lecturas IS NULL
        THROW 50400, 'Lote invalido.', 1;
    IF @registros IS NOT NULL AND @equipo_id IS NULL
        THROW 50404, 'Dispositivo no registrado.', 1;
    IF @registros IS NOT NULL AND ISJSON(@registros) = 0
        THROW 50400, 'Lote invalido.', 1;
    IF @lecturas IS NOT NULL AND ISJSON(@lecturas) = 0
        THROW 50400, 'Lote invalido.', 1;

    DECLARE @recibidas INT = 0, @nuevas INT = 0, @mediciones INT = 0, @ventanas_nodo INT = 0, @eventos INT = 0, @omitidas INT = 0;
    DECLARE @paquete_id UNIQUEIDENTIFIER, @ahora DATETIME2(3) = SYSUTCDATETIME();

    -- ================= A) Formato del piloto (sin cambios) =================
    IF @registros IS NOT NULL
    BEGIN
        SET @recibidas = (SELECT COUNT(*) FROM OPENJSON(@registros));

        CREATE TABLE #r (
            record_id   VARCHAR(100)     COLLATE DATABASE_DEFAULT NOT NULL PRIMARY KEY,
            event_time  DATETIME2(3)     NOT NULL,
            registro    NVARCHAR(MAX)    NOT NULL,
            nuevo       BIT              NOT NULL DEFAULT 0,
            registro_id UNIQUEIDENTIFIER NULL
        );

        -- Un mismo event_time repetido dentro del lote cuenta una sola vez
        INSERT INTO #r (record_id, event_time, registro)
        SELECT record_id, event_time, registro
        FROM (
            SELECT j.record_id, j.event_time, j.registro,
                   ROW_NUMBER() OVER (PARTITION BY j.record_id ORDER BY (SELECT NULL)) AS n
            FROM OPENJSON(@registros) WITH (
                record_id  VARCHAR(100)  '$.record_id',
                event_time DATETIME2(3)  '$.event_time',
                registro   NVARCHAR(MAX) '$.registro' AS JSON
            ) j
            WHERE j.record_id IS NOT NULL AND j.event_time IS NOT NULL AND j.registro IS NOT NULL
        ) x
        WHERE x.n = 1;

        SET @paquete_id = NEWID();

        BEGIN TRANSACTION;

        INSERT INTO dbo.PaquetesAdquisicion
            (paquete_id, dispositivo_id, packet_id, received_time, num_registros, estado, provenance)
        VALUES
            (@paquete_id, @dispositivo_id, 'LOTE-' + CONVERT(VARCHAR(36), @paquete_id), @ahora,
             @recibidas, 'PROCESADO', @provenance);

        -- UPDLOCK + HOLDLOCK: dos envios simultaneos del mismo lote no chocan
        UPDATE r SET nuevo = 1, registro_id = NEWID()
        FROM #r r
        WHERE NOT EXISTS (SELECT 1 FROM dbo.RegistrosOriginales o WITH (UPDLOCK, HOLDLOCK)
                          WHERE o.dispositivo_id = @dispositivo_id AND o.record_id = r.record_id);

        INSERT INTO dbo.RegistrosOriginales
            (registro_id, paquete_id, dispositivo_id, record_id, raw_payload, received_time)
        SELECT registro_id, @paquete_id, @dispositivo_id, record_id, registro, @ahora
        FROM #r
        WHERE nuevo = 1;

        INSERT INTO dbo.Mediciones
            (variable_id, equipo_id, motor_id, sensor_id, registro_id, valor, unidad,
             event_time, received_time, provenance)
        SELECT v.variable_id, @equipo_id, h.motor_id, s.sensor_id, r.registro_id,
               CAST(CAST(l.[value] AS FLOAT) AS DECIMAL(18,6)), v.unidad,
               r.event_time, @ahora, @provenance
        FROM #r r
        CROSS APPLY OPENJSON(r.registro, '$.lecturas') l
        JOIN dbo.Variables v ON v.codigo = l.[key] COLLATE DATABASE_DEFAULT
        OUTER APPLY (SELECT TOP 1 eh.motor_id
                     FROM dbo.EquipoMotorHistorial eh
                     WHERE eh.equipo_id = @equipo_id
                       AND eh.fecha_inicio <= r.event_time
                       AND (eh.fecha_fin IS NULL OR eh.fecha_fin > r.event_time)
                     ORDER BY eh.fecha_inicio DESC) h
        OUTER APPLY (SELECT TOP 1 se.sensor_id
                     FROM dbo.Sensores se
                     WHERE se.dispositivo_id = @dispositivo_id AND se.variable_id = v.variable_id AND se.activo = 1) s
        WHERE r.nuevo = 1
          AND l.[type] = 2   -- numero; null (tipo 0) = sin lectura
          AND NOT EXISTS (SELECT 1 FROM dbo.Mediciones m
                          WHERE m.equipo_id = @equipo_id AND m.variable_id = v.variable_id
                            AND m.event_time = r.event_time);
        SET @mediciones = @@ROWCOUNT;

        UPDATE dbo.Dispositivos SET ultimo_contacto = @ahora WHERE dispositivo_id = @dispositivo_id;

        COMMIT TRANSACTION;


        SET @nuevas = (SELECT COUNT(*) FROM #r WHERE nuevo = 1);
        DROP TABLE #r;
    END


    -- ================= B) [S2] Formato por toma (V020) =================
    IF @lecturas IS NOT NULL
    BEGIN
        DECLARE @nodo_id UNIQUEIDENTIFIER, @nodo_num SMALLINT, @nodo_mac_real VARCHAR(12);
        SELECT @nodo_id = nodo_id, @nodo_num = nodo_num, @nodo_mac_real = mac
        FROM dbo.Nodos WHERE dispositivo_id = @dispositivo_id;
        IF @nodo_num IS NULL
            THROW 50404, N'El dispositivo no es un nodo registrado.', 1;
        IF @nodo_mac IS NOT NULL AND UPPER(@nodo_mac) <> @nodo_mac_real
            THROW 50400, N'La MAC del lote no coincide con la del nodo.', 1;

        DECLARE @origen TINYINT = CASE WHEN @provenance = 'REAL' THEN 1 ELSE 2 END;
        DECLARE @usa_recibido BIT = CASE WHEN @provenance = 'REAL' THEN 0 ELSE 1 END;

        -- Ventanas del lote (una por instante)
        CREATE TABLE #v (instante DATETIME2(0) NOT NULL PRIMARY KEY, recibido DATETIME2(0) NOT NULL,
                         nodo NVARCHAR(MAX) NULL, tomas NVARCHAR(MAX) NULL);
        INSERT INTO #v (instante, recibido, nodo, tomas)
        SELECT instante, CASE WHEN @usa_recibido = 1 AND recibido_en IS NOT NULL THEN recibido_en ELSE CAST(@ahora AS DATETIME2(0)) END,
               nodo, tomas
        FROM (SELECT j.instante, j.recibido_en, j.nodo, j.tomas,
                     ROW_NUMBER() OVER (PARTITION BY j.instante ORDER BY (SELECT NULL)) AS n
              FROM OPENJSON(@lecturas) WITH (
                  instante    DATETIME2(0)  '$.instante',
                  recibido_en DATETIME2(0)  '$.recibido_en',
                  nodo        NVARCHAR(MAX) '$.nodo'  AS JSON,
                  tomas       NVARCHAR(MAX) '$.tomas' AS JSON) j
              WHERE j.instante IS NOT NULL) x
        WHERE x.n = 1;
        IF EXISTS (SELECT 1 FROM #v WHERE DATEPART(SECOND, instante) <> 0 OR DATEPART(MINUTE, instante) % 5 <> 0)
            THROW 50400, N'El instante de cada ventana debe ser un multiplo de 5 minutos, con segundo 0.', 1;

        -- Lecturas por toma, tal como llegan
        CREATE TABLE #lt (
            instante DATETIME2(0) NOT NULL, recibido DATETIME2(0) NOT NULL, toma_num SMALLINT NOT NULL, sonda_rom VARCHAR(16) COLLATE DATABASE_DEFAULT NULL,
            seg_marcha SMALLINT NULL, arranques TINYINT NULL, muestras SMALLINT NULL, estado_bits TINYINT NULL, falla_bits SMALLINT NULL,
            frec_ref_chz SMALLINT NULL, frec_prom_chz SMALLINT NULL, frec_min_chz SMALLINT NULL, frec_max_chz SMALLINT NULL, frec_cambios TINYINT NULL,
            corr_prom_ca SMALLINT NULL, corr_min_ca SMALLINT NULL, corr_max_ca SMALLINT NULL, corr_desv_ca SMALLINT NULL,
            corr_pico_arranque_ca SMALLINT NULL, volt_sal_prom_dv SMALLINT NULL, bus_dc_prom_v SMALLINT NULL, bus_dc_min_v SMALLINT NULL,
            pot_prom_w SMALLINT NULL, pot_max_w SMALLINT NULL, par_prom_dpct SMALLINT NULL, sobrecarga_max_dpct SMALLINT NULL,
            energia_wh SMALLINT NULL, kwh_contador_dkwh INT NULL, horas_oper_contador INT NULL, horas_vent_contador INT NULL,
            arranques_contador INT NULL, t_disipador_max_c TINYINT NULL, falla_codigo SMALLINT NULL, alarma_codigo SMALLINT NULL,
            temp_motor_prom_dc SMALLINT NULL, temp_motor_max_dc SMALLINT NULL, anomalia_idx_m SMALLINT NULL, calidad TINYINT NULL,
            PRIMARY KEY (instante, toma_num));
        INSERT INTO #lt
        SELECT v.instante, v.recibido, j.toma_num, j.sonda_rom,
               j.seg_marcha, j.arranques, j.muestras, j.estado_bits, j.falla_bits,
               j.frec_ref_chz, j.frec_prom_chz, j.frec_min_chz, j.frec_max_chz, j.frec_cambios,
               j.corr_prom_ca, j.corr_min_ca, j.corr_max_ca, j.corr_desv_ca,
               j.corr_pico_arranque_ca, j.volt_sal_prom_dv, j.bus_dc_prom_v, j.bus_dc_min_v,
               j.pot_prom_w, j.pot_max_w, j.par_prom_dpct, j.sobrecarga_max_dpct,
               j.energia_wh, j.kwh_contador_dkwh, j.horas_oper_contador, j.horas_vent_contador,
               j.arranques_contador, j.t_disipador_max_c, j.falla_codigo, j.alarma_codigo,
               j.temp_motor_prom_dc, j.temp_motor_max_dc, j.anomalia_idx_m, j.calidad
        FROM (SELECT * FROM #v WHERE tomas IS NOT NULL) v
        CROSS APPLY OPENJSON(v.tomas) WITH (
            toma_num SMALLINT '$.toma_num', sonda_rom VARCHAR(16) '$.sonda_rom',
            seg_marcha SMALLINT '$.seg_marcha', arranques TINYINT '$.arranques', muestras SMALLINT '$.muestras',
            estado_bits TINYINT '$.estado_bits', falla_bits SMALLINT '$.falla_bits',
            frec_ref_chz SMALLINT '$.frec_ref_chz', frec_prom_chz SMALLINT '$.frec_prom_chz', frec_min_chz SMALLINT '$.frec_min_chz',
            frec_max_chz SMALLINT '$.frec_max_chz', frec_cambios TINYINT '$.frec_cambios',
            corr_prom_ca SMALLINT '$.corr_prom_ca', corr_min_ca SMALLINT '$.corr_min_ca', corr_max_ca SMALLINT '$.corr_max_ca',
            corr_desv_ca SMALLINT '$.corr_desv_ca', corr_pico_arranque_ca SMALLINT '$.corr_pico_arranque_ca',
            volt_sal_prom_dv SMALLINT '$.volt_sal_prom_dv', bus_dc_prom_v SMALLINT '$.bus_dc_prom_v', bus_dc_min_v SMALLINT '$.bus_dc_min_v',
            pot_prom_w SMALLINT '$.pot_prom_w', pot_max_w SMALLINT '$.pot_max_w', par_prom_dpct SMALLINT '$.par_prom_dpct',
            sobrecarga_max_dpct SMALLINT '$.sobrecarga_max_dpct', energia_wh SMALLINT '$.energia_wh',
            kwh_contador_dkwh INT '$.kwh_contador_dkwh', horas_oper_contador INT '$.horas_oper_contador',
            horas_vent_contador INT '$.horas_vent_contador', arranques_contador INT '$.arranques_contador',
            t_disipador_max_c TINYINT '$.t_disipador_max_c', falla_codigo SMALLINT '$.falla_codigo', alarma_codigo SMALLINT '$.alarma_codigo',
            temp_motor_prom_dc SMALLINT '$.temp_motor_prom_dc', temp_motor_max_dc SMALLINT '$.temp_motor_max_dc',
            anomalia_idx_m SMALLINT '$.anomalia_idx_m', calidad TINYINT '$.calidad') j
        WHERE j.toma_num IS NOT NULL;
        SET @recibidas += (SELECT COUNT(*) FROM #lt);

        IF EXISTS (SELECT 1 FROM #lt WHERE seg_marcha IS NULL OR seg_marcha NOT BETWEEN 0 AND 300)
            THROW 50400, N'seg_marcha es obligatorio y va de 0 a 300 en cada toma.', 1;
        DECLARE @toma_mala SMALLINT = (SELECT TOP (1) l.toma_num FROM #lt l WHERE NOT EXISTS (SELECT 1 FROM dbo.Tomas t WHERE t.toma_num = l.toma_num));
        IF @toma_mala IS NOT NULL
            THROW 50400, N'El lote trae una toma que no existe.', 1;

        -- Cada toma se resuelve en el instante de su ventana: inversor vigente (historial de la toma) y equipo SOLO por la sonda (regla de sonda, V032)
        CREATE TABLE #rs (instante DATETIME2(0) NOT NULL, toma_num SMALLINT NOT NULL, caja_id UNIQUEIDENTIFIER NOT NULL,
                          inversor_num SMALLINT NULL, inversor_id UNIQUEIDENTIFIER NULL, modelo_inversor_id SMALLINT NULL,
                          equipo_num SMALLINT NULL, PRIMARY KEY (instante, toma_num));
        INSERT INTO #rs (instante, toma_num, caja_id, inversor_num, inversor_id, modelo_inversor_id, equipo_num)
        SELECT l.instante, l.toma_num, t.caja_id, i.inversor_num, i.inversor_id, i.modelo_inversor_id,
               es.equipo_num
        FROM #lt l
        JOIN dbo.Tomas t ON t.toma_num = l.toma_num
        OUTER APPLY (SELECT TOP (1) h.inversor_id
                     FROM dbo.TomaInversorHistorial h
                     WHERE h.toma_id = t.toma_id AND h.desde <= l.instante AND (h.hasta IS NULL OR h.hasta > l.instante)
                     ORDER BY h.desde DESC) tih
        LEFT JOIN dbo.Inversores i ON i.inversor_id = tih.inversor_id
        OUTER APPLY (SELECT TOP (1) q.equipo_num
                     FROM dbo.Sondas s
                     JOIN dbo.AsignacionSondaCero a ON a.sonda_id = s.sonda_id AND a.desde <= l.instante AND (a.hasta IS NULL OR a.hasta > l.instante)
                     JOIN dbo.Equipos q ON q.equipo_id = a.equipo_id
                     WHERE l.sonda_rom IS NOT NULL AND s.rom = l.sonda_rom
                     ORDER BY a.desde DESC) es;

        -- La toma debe ser de la caja del nodo en ese instante (si el nodo tiene caja asignada)
        IF EXISTS (SELECT 1 FROM #rs r
                   WHERE EXISTS (SELECT 1 FROM dbo.AsignacionNodoCaja a WHERE a.nodo_id = @nodo_id AND a.desde <= r.instante AND (a.hasta IS NULL OR a.hasta > r.instante))
                     AND NOT EXISTS (SELECT 1 FROM dbo.AsignacionNodoCaja a WHERE a.nodo_id = @nodo_id AND a.caja_id = r.caja_id
                                     AND a.desde <= r.instante AND (a.hasta IS NULL OR a.hasta > r.instante)))
            THROW 50400, N'El lote trae una toma que no es de la caja del nodo.', 1;

        SET @omitidas = (SELECT COUNT(*) FROM #rs WHERE inversor_num IS NULL);

        -- Solo las ventanas que aun no estan (el reenvio de un lote no duplica)
        CREATE TABLE #nu (instante DATETIME2(0) NOT NULL, toma_num SMALLINT NOT NULL, PRIMARY KEY (instante, toma_num));

        BEGIN TRANSACTION;

        -- Lote entero, comprimido (idempotente por huella)
        DECLARE @huella VARCHAR(64) = CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', @lecturas), 2);
        DECLARE @record_id VARCHAR(100) = CONCAT('N', @nodo_num, '-', @huella);
        IF NOT EXISTS (SELECT 1 FROM dbo.RegistrosOriginales WITH (UPDLOCK, HOLDLOCK) WHERE dispositivo_id = @dispositivo_id AND record_id = @record_id)
        BEGIN
            SET @paquete_id = NEWID();
            INSERT INTO dbo.PaquetesAdquisicion (paquete_id, dispositivo_id, packet_id, received_time, num_registros, estado, provenance)
            VALUES (@paquete_id, @dispositivo_id, 'LOTE-' + CONVERT(VARCHAR(36), @paquete_id), @ahora, (SELECT COUNT(*) FROM #v), 'PROCESADO', @provenance);
            INSERT INTO dbo.RegistrosOriginales (registro_id, paquete_id, dispositivo_id, record_id, raw_payload, received_time, payload_comprimido)
            VALUES (NEWID(), @paquete_id, @dispositivo_id, @record_id, NULL, @ahora, COMPRESS(@lecturas));
        END

        -- Salud del nodo (y latido)
        INSERT INTO dbo.LecturasNodo5min (instante, nodo_num, recibido_en, rssi_prom_dbm, rssi_min_dbm, bssid, canal, reconexiones, seg_sin_red,
                                          causa_reinicio, uptime_s, cola, modbus_errores, latencia_ms, heap_libre_kb, t_nodo_c, v_alim_mv,
                                          origen, bateria_pct)
        SELECT v.instante, @nodo_num, v.recibido, j.rssi_prom_dbm, j.rssi_min_dbm,
               CASE WHEN j.bssid IS NOT NULL AND LEN(j.bssid) = 12 THEN TRY_CONVERT(BINARY(6), '0x' + j.bssid, 1) END,
               j.canal, ISNULL(j.reconexiones, 0), ISNULL(j.seg_sin_red, 0), j.causa_reinicio, ISNULL(j.uptime_s, 0), ISNULL(j.cola, 0),
               ISNULL(j.modbus_errores, 0), j.latencia_ms, j.heap_libre_kb, j.t_nodo_c, j.v_alim_mv, @origen, j.bateria_pct
        FROM (SELECT * FROM #v WHERE nodo IS NOT NULL) v
        CROSS APPLY OPENJSON(v.nodo) WITH (
            rssi_prom_dbm SMALLINT '$.rssi_prom_dbm', rssi_min_dbm SMALLINT '$.rssi_min_dbm', bssid VARCHAR(12) '$.bssid',
            canal TINYINT '$.canal', reconexiones TINYINT '$.reconexiones', seg_sin_red SMALLINT '$.seg_sin_red',
            causa_reinicio TINYINT '$.causa_reinicio', uptime_s INT '$.uptime_s', cola SMALLINT '$.cola',
            modbus_errores SMALLINT '$.modbus_errores', latencia_ms SMALLINT '$.latencia_ms', heap_libre_kb SMALLINT '$.heap_libre_kb',
            t_nodo_c TINYINT '$.t_nodo_c', v_alim_mv SMALLINT '$.v_alim_mv', bateria_pct TINYINT '$.bateria_pct') j
        WHERE NOT EXISTS (SELECT 1 FROM dbo.LecturasNodo5min n WITH (UPDLOCK, HOLDLOCK) WHERE n.instante = v.instante AND n.nodo_num = @nodo_num);
        SET @ventanas_nodo = @@ROWCOUNT;

        -- [V037] Piezas del NODO (sensor de piezas de la caja de fin de linea): se guardan por caja y ventana, haya o no CERO, sonda o lectura de inversor.
        -- No cuentan para el arranque de un lote ni para las sesiones de marcha (eso lo dan solo las lecturas de un CERO en marcha). La caja es la que tenia el nodo
        -- en ese instante; si no tenia caja, no se guarda. Una ventana repetida se ignora.
        INSERT INTO dbo.LecturasPiezasNodo (caja_id, instante, nodo_num, piezas, obs_suma_ms, paquete_id, origen)
        SELECT ac.caja_id, v.instante, @nodo_num, j.piezas, j.obs_suma_ms, @paquete_id, @origen
        FROM (SELECT * FROM #v WHERE nodo IS NOT NULL) v
        CROSS APPLY OPENJSON(v.nodo) WITH (piezas INT '$.piezas', obs_suma_ms INT '$.obs_suma_ms') j
        CROSS APPLY (SELECT TOP (1) a.caja_id FROM dbo.AsignacionNodoCaja a
                     WHERE a.nodo_id = @nodo_id AND a.desde <= v.instante AND (a.hasta IS NULL OR a.hasta > v.instante)
                     ORDER BY a.desde DESC) ac
        WHERE j.piezas IS NOT NULL AND j.piezas >= 0 AND (j.obs_suma_ms IS NULL OR j.obs_suma_ms >= 0)
          AND NOT EXISTS (SELECT 1 FROM dbo.LecturasPiezasNodo p WITH (UPDLOCK, HOLDLOCK) WHERE p.caja_id = ac.caja_id AND p.instante = v.instante);

        -- Tabla ancha (sin las tomas sin inversor)
        INSERT INTO #nu (instante, toma_num)
        SELECT l.instante, l.toma_num
        FROM #lt l
        JOIN #rs r ON r.instante = l.instante AND r.toma_num = l.toma_num AND r.inversor_num IS NOT NULL
        WHERE NOT EXISTS (SELECT 1 FROM dbo.LecturasInversor5min x WITH (UPDLOCK, HOLDLOCK) WHERE x.instante = l.instante AND x.toma_num = l.toma_num);

        INSERT INTO dbo.LecturasInversor5min
            (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, falla_bits,
             frec_ref_chz, frec_prom_chz, frec_min_chz, frec_max_chz, frec_cambios,
             corr_prom_ca, corr_min_ca, corr_max_ca, corr_desv_ca, corr_pico_arranque_ca, volt_sal_prom_dv, bus_dc_prom_v, bus_dc_min_v,
             pot_prom_w, pot_max_w, par_prom_dpct, sobrecarga_max_dpct, energia_wh, kwh_contador_dkwh, horas_oper_contador, horas_vent_contador,
             arranques_contador, t_disipador_max_c, falla_codigo, alarma_codigo, temp_motor_prom_dc, temp_motor_max_dc, anomalia_idx_m,
             atraso_min, calidad, origen)
        SELECT l.instante, l.toma_num, r.inversor_num, r.equipo_num, l.seg_marcha, ISNULL(l.arranques, 0), ISNULL(l.muestras, 0),
               ISNULL(l.estado_bits, CASE WHEN l.seg_marcha > 0 THEN 1 ELSE 0 END), l.falla_bits,
               l.frec_ref_chz, l.frec_prom_chz, l.frec_min_chz, l.frec_max_chz, ISNULL(l.frec_cambios, 0),
               l.corr_prom_ca, l.corr_min_ca, l.corr_max_ca, l.corr_desv_ca, l.corr_pico_arranque_ca, l.volt_sal_prom_dv, l.bus_dc_prom_v, l.bus_dc_min_v,
               l.pot_prom_w, l.pot_max_w, l.par_prom_dpct, l.sobrecarga_max_dpct, l.energia_wh, l.kwh_contador_dkwh, l.horas_oper_contador, l.horas_vent_contador,
               l.arranques_contador, l.t_disipador_max_c, l.falla_codigo, l.alarma_codigo, l.temp_motor_prom_dc, l.temp_motor_max_dc, l.anomalia_idx_m,
               CAST(CASE WHEN DATEDIFF(MINUTE, l.instante, l.recibido) < 0 THEN 0
                         WHEN DATEDIFF(MINUTE, l.instante, l.recibido) > 32000 THEN 32000
                         ELSE DATEDIFF(MINUTE, l.instante, l.recibido) END AS SMALLINT),
               ISNULL(l.calidad, 0), @origen
        FROM #nu n
        JOIN #lt l ON l.instante = n.instante AND l.toma_num = n.toma_num
        JOIN #rs r ON r.instante = n.instante AND r.toma_num = n.toma_num;
        SET @nuevas += @@ROWCOUNT;

        -- ---------- Eventos del inversor (solo de las ventanas nuevas) ----------
        -- Ventana anterior de cada toma: la ultima ya guardada antes del lote
        CREATE TABLE #w (instante DATETIME2(0) NOT NULL, toma_num SMALLINT NOT NULL, es_prev BIT NOT NULL,
                         inversor_num SMALLINT NOT NULL, equipo_num SMALLINT NULL, inversor_id UNIQUEIDENTIFIER NULL, modelo_inversor_id SMALLINT NULL,
                         seg_marcha SMALLINT, arranques TINYINT, frec_ref_chz SMALLINT, corr_pico_arranque_ca SMALLINT,
                         falla_codigo SMALLINT, alarma_codigo SMALLINT, sobrecarga_max_dpct SMALLINT, origen TINYINT,
                         PRIMARY KEY (toma_num, instante));
        INSERT INTO #w (instante, toma_num, es_prev, inversor_num, equipo_num, inversor_id, modelo_inversor_id, seg_marcha, arranques,
                        frec_ref_chz, corr_pico_arranque_ca, falla_codigo, alarma_codigo, sobrecarga_max_dpct, origen)
        SELECT l.instante, l.toma_num, 0, r.inversor_num, r.equipo_num, r.inversor_id, r.modelo_inversor_id, l.seg_marcha, ISNULL(l.arranques, 0),
               l.frec_ref_chz, l.corr_pico_arranque_ca, l.falla_codigo, l.alarma_codigo, l.sobrecarga_max_dpct, @origen
        FROM #nu n
        JOIN #lt l ON l.instante = n.instante AND l.toma_num = n.toma_num
        JOIN #rs r ON r.instante = n.instante AND r.toma_num = n.toma_num;
        INSERT INTO #w (instante, toma_num, es_prev, inversor_num, equipo_num, inversor_id, modelo_inversor_id, seg_marcha, arranques,
                        frec_ref_chz, corr_pico_arranque_ca, falla_codigo, alarma_codigo, sobrecarga_max_dpct, origen)
        SELECT p.instante, m.toma_num, 1, p.inversor_num, p.equipo_num, NULL, NULL, p.seg_marcha, p.arranques,
               p.frec_ref_chz, p.corr_pico_arranque_ca, p.falla_codigo, p.alarma_codigo, p.sobrecarga_max_dpct, p.origen
        FROM (SELECT toma_num, MIN(instante) AS ini FROM #w GROUP BY toma_num) m
        CROSS APPLY (SELECT TOP (1) x.* FROM dbo.LecturasInversor5min x
                     WHERE x.toma_num = m.toma_num AND x.instante < m.ini ORDER BY x.instante DESC) p;

        CREATE TABLE #ev (toma_num SMALLINT NOT NULL, inversor_num SMALLINT NOT NULL, equipo_num SMALLINT NULL, instante DATETIME2(1) NOT NULL,
                          tipo VARCHAR(17) COLLATE DATABASE_DEFAULT NOT NULL, valor_antes INT NULL, valor_despues INT NULL, codigo_falla_id SMALLINT NULL, origen TINYINT NOT NULL);
        ;WITH a AS (
            SELECT w.*,
                   LAG(w.frec_ref_chz)  OVER (PARTITION BY w.toma_num ORDER BY w.instante) AS prev_ref,
                   LAG(w.falla_codigo)  OVER (PARTITION BY w.toma_num ORDER BY w.instante) AS prev_falla,
                   LAG(w.alarma_codigo) OVER (PARTITION BY w.toma_num ORDER BY w.instante) AS prev_alarma
            FROM #w w
        )
        INSERT INTO #ev (toma_num, inversor_num, equipo_num, instante, tipo, valor_antes, valor_despues, codigo_falla_id, origen)
        -- cambio de frecuencia del operario (en marcha, >= FREC_CAMBIO_MIN_HZ del parametro vigente en ese instante)
        SELECT a.toma_num, a.inversor_num, a.equipo_num, a.instante, 'CAMBIO_FRECUENCIA', a.prev_ref, a.frec_ref_chz, NULL, a.origen
        FROM a
        WHERE a.es_prev = 0 AND a.seg_marcha > 0 AND a.frec_ref_chz IS NOT NULL AND a.prev_ref IS NOT NULL AND a.frec_ref_chz <> a.prev_ref
          AND ABS(a.frec_ref_chz - a.prev_ref) >= 100.0 * ISNULL(TRY_CAST(dbo.fn_vx_parametro('FREC_CAMBIO_MIN_HZ', 'GLOBAL', NULL, a.instante) AS DECIMAL(9, 2)), 0.5)
        UNION ALL
        SELECT a.toma_num, a.inversor_num, a.equipo_num, a.instante, 'ARRANQUE', a.arranques, a.corr_pico_arranque_ca, NULL, a.origen
        FROM a WHERE a.es_prev = 0 AND a.arranques > 0
        UNION ALL
        SELECT a.toma_num, a.inversor_num, a.equipo_num, a.instante, 'FALLA', NULL, a.falla_codigo,
               (SELECT TOP (1) c.codigo_falla_id FROM dbo.CodigosFallaInversor c
                WHERE c.modelo_inversor_id = a.modelo_inversor_id AND c.valor_registro = a.falla_codigo AND c.es_alarma = 0), a.origen
        FROM a WHERE a.es_prev = 0 AND a.falla_codigo > 0 AND ISNULL(a.prev_falla, 0) <> a.falla_codigo
        UNION ALL
        SELECT a.toma_num, a.inversor_num, a.equipo_num, a.instante, 'REARME', a.prev_falla, 0, NULL, a.origen
        FROM a WHERE a.es_prev = 0 AND ISNULL(a.falla_codigo, 0) = 0 AND ISNULL(a.prev_falla, 0) > 0
        UNION ALL
        SELECT a.toma_num, a.inversor_num, a.equipo_num, a.instante, 'ALARMA', NULL, a.alarma_codigo,
               (SELECT TOP (1) c.codigo_falla_id FROM dbo.CodigosFallaInversor c
                WHERE c.modelo_inversor_id = a.modelo_inversor_id AND c.valor_registro = a.alarma_codigo AND c.es_alarma = 1), a.origen
        FROM a WHERE a.es_prev = 0 AND a.alarma_codigo > 0 AND ISNULL(a.prev_alarma, 0) <> a.alarma_codigo
        UNION ALL
        -- sobrecarga termica sobre el umbral vigente del inversor (por inversor > modelo > general)
        SELECT a.toma_num, a.inversor_num, a.equipo_num, a.instante, 'SOBRECARGA', NULL, a.sobrecarga_max_dpct, NULL, a.origen
        FROM a
        CROSS APPLY (SELECT x.habilitado, x.umbral_max FROM dbo.fn_vx_umbral(a.inversor_id, (SELECT variable_id FROM dbo.Variables WHERE codigo = 'SOBRECARGA_TERMICA'), a.instante) x) u
        WHERE a.es_prev = 0 AND a.sobrecarga_max_dpct > 0 AND u.habilitado = 1 AND u.umbral_max IS NOT NULL AND a.sobrecarga_max_dpct / 10.0 > u.umbral_max;

        -- Falla que termina: la fila FALLA abierta de la toma se cierra con el rearme
        UPDATE f SET fin = e.instante
        FROM dbo.EventosInversor f
        JOIN #ev e ON e.toma_num = f.toma_num AND e.tipo = 'REARME'
        WHERE f.tipo = 'FALLA' AND f.fin IS NULL AND f.instante < e.instante;

        INSERT INTO dbo.EventosInversor (toma_num, inversor_num, equipo_num, instante, tipo, valor_antes, valor_despues, codigo_falla_id, origen)
        SELECT e.toma_num, e.inversor_num, e.equipo_num, e.instante, e.tipo, e.valor_antes, e.valor_despues, e.codigo_falla_id, e.origen
        FROM #ev e
        WHERE NOT EXISTS (SELECT 1 FROM dbo.EventosInversor x WITH (UPDLOCK, HOLDLOCK) WHERE x.toma_num = e.toma_num AND x.instante = e.instante AND x.tipo = e.tipo);
        SET @eventos = @@ROWCOUNT;

        -- Una falla que llega y se rearma en el mismo lote: cerrar tambien las recien creadas
        UPDATE f SET fin = e.instante
        FROM dbo.EventosInversor f
        JOIN #ev e ON e.toma_num = f.toma_num AND e.tipo = 'REARME'
        WHERE f.tipo = 'FALLA' AND f.fin IS NULL AND f.instante < e.instante;

        -- ---------- Regla de sonda (V032) ----------
        -- (a) Las tomas del lote que traen sonda con equipo identificado pasan a ese equipo sus ventanas huerfanas anteriores
        --     (y sesiones, eventos y avisos); (b) por caja e inversor se abre o actualiza el aviso de lecturas sin identificar.
        CREATE TABLE #ct (toma_num SMALLINT NOT NULL PRIMARY KEY, ini DATETIME2(0) NOT NULL, fin DATETIME2(0) NOT NULL);
        INSERT INTO #ct (toma_num, ini, fin)
        SELECT r.toma_num, MIN(r.instante), MAX(r.instante)
        FROM #rs r WHERE r.equipo_num IS NOT NULL AND r.inversor_num IS NOT NULL GROUP BY r.toma_num;
        DECLARE @ct_toma SMALLINT, @ct_ini DATETIME2(0), @ct_fin DATETIME2(0);
        WHILE EXISTS (SELECT 1 FROM #ct)
        BEGIN
            SELECT TOP (1) @ct_toma = toma_num, @ct_ini = ini, @ct_fin = fin FROM #ct ORDER BY toma_num;
            DELETE FROM #ct WHERE toma_num = @ct_toma;
            EXEC dbo.sp_vx_huerfanas_reatribuir @toma_num = @ct_toma, @instante = @ct_ini, @hasta = @ct_fin, @silencioso = 1;
        END

        CREATE TABLE #orf (caja_id UNIQUEIDENTIFIER NOT NULL, inversor_num SMALLINT NOT NULL, mn DATETIME2(0) NOT NULL, mx DATETIME2(0) NOT NULL,
                           toma_num SMALLINT NOT NULL, PRIMARY KEY (caja_id, inversor_num));
        INSERT INTO #orf (caja_id, inversor_num, mn, mx, toma_num)
        SELECT r.caja_id, r.inversor_num, MIN(n.instante), MAX(n.instante), MAX(n.toma_num)
        FROM #nu n
        JOIN #rs r ON r.instante = n.instante AND r.toma_num = n.toma_num AND r.inversor_num IS NOT NULL
        JOIN dbo.LecturasInversor5min l ON l.instante = n.instante AND l.toma_num = n.toma_num AND l.equipo_num IS NULL
        GROUP BY r.caja_id, r.inversor_num;

        UPDATE a SET desde = CASE WHEN o.mn < a.desde THEN o.mn ELSE a.desde END, hasta = CASE WHEN o.mx > a.hasta THEN o.mx ELSE a.hasta END,
                     toma_num = o.toma_num
        FROM dbo.AvisosLecturasSinIdentificar a
        JOIN #orf o ON o.caja_id = a.caja_id AND o.inversor_num = a.inversor_num
        WHERE a.estado = 'ACTIVO';
        INSERT INTO dbo.AvisosLecturasSinIdentificar (caja_id, toma_num, inversor_num, desde, hasta, ventanas, estado)
        SELECT o.caja_id, o.toma_num, o.inversor_num, o.mn, o.mx, 0, 'ACTIVO'
        FROM #orf o
        WHERE NOT EXISTS (SELECT 1 FROM dbo.AvisosLecturasSinIdentificar a WHERE a.caja_id = o.caja_id AND a.inversor_num = o.inversor_num AND a.estado = 'ACTIVO');
        UPDATE a SET ventanas = (SELECT COUNT(*) FROM dbo.LecturasInversor5min l JOIN dbo.Tomas t ON t.toma_num = l.toma_num
                                 WHERE t.caja_id = a.caja_id AND l.inversor_num = a.inversor_num AND l.equipo_num IS NULL AND l.instante BETWEEN a.desde AND a.hasta)
        FROM dbo.AvisosLecturasSinIdentificar a
        JOIN #orf o ON o.caja_id = a.caja_id AND o.inversor_num = a.inversor_num
        WHERE a.estado = 'ACTIVO';

        UPDATE dbo.Dispositivos SET ultimo_contacto = CASE WHEN ultimo_contacto IS NULL OR ultimo_contacto < @ahora THEN @ahora ELSE ultimo_contacto END
        WHERE dispositivo_id = @dispositivo_id;
        UPDATE dbo.Nodos SET ultimo_contacto = (SELECT MAX(recibido) FROM #v)
        WHERE nodo_num = @nodo_num AND (ultimo_contacto IS NULL OR ultimo_contacto < (SELECT MAX(recibido) FROM #v));

        COMMIT TRANSACTION;
    END

    SELECT @recibidas                 AS recibidas,
           @nuevas                    AS nuevas,
           @recibidas - @nuevas - @omitidas AS duplicadas,
           @mediciones                AS mediciones,
           @ventanas_nodo             AS ventanas_nodo,
           @eventos                   AS eventos,
           @omitidas                  AS omitidas;

    -- [V032] Con @con_alarma = 1, segundo conjunto de resultados para la baliza/alarma de las cajas del nodo: una fila por
    -- caja e inversor con lecturas sin identificar (sin sonda). Sin filas = alarma apagada. El primero queda igual (INSERT ... EXEC).
    IF @con_alarma = 1
        SELECT caja_num, caja_codigo, inversor_num, toma_en_caja, desde, ventanas, inversor_en_caja
        FROM dbo.vw_AlarmaLecturasSinIdentificar WHERE nodo_id = @nodo_id
        ORDER BY caja_num, inversor_num;
END
GO
