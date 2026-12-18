SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__red.recibir_lote_ventanas_5min.sql  (F07, esquema nuevo v2; requiere V049-V053 y V070-V079; vista bandeja.AlarmaLecturasSinIdentificar)
-- Version _v2 de sp_vx_captura_lote_recibir: camino de ingreso del ESP32. Guarda un lote de ventanas de 5 minutos de la CAJA del
-- dispositivo (el nodo y la caja son una sola fila: red.Cajas). Misma firma de entrada que la vieja. La logica es la misma salvo lo que cambia el modelo:
--   Dispositivos / Nodos / AsignacionNodoCaja -> red.Cajas (la caja se halla por sistema.EquivalenciasLlaves 'Dispositivo' (codigo) o por 'NODO-' + mac)
--   Tomas / TomaInversorHistorial             -> red.Inversores (inversor_num; la toma vieja es el inversor nuevo)
--   RegistrosOriginales + PaquetesAdquisicion -> red.PaquetesRecibidos (lote entero COMPRESS; idempotente por caja + numero_paquete_esp32 = 'N<caja>-<huella SHA-256>')
--   Sondas.rom -> red.Sondas.huella_64 (ROM de 16 hex); AsignacionSondaCero -> planta.AsignacionesEquipo (objeto sonda)
--   EventosInversor -> bandeja.EventosInversor; CodigosFallaInversor -> red.CodigosFallaInversor; fn_vx_parametro -> sistema.Parametros; fn_vx_umbral -> red.Umbrales
--   AvisosLecturasSinIdentificar -> bandeja.AvisosBandeja tipo LECT_SIN_IDENT; sp_vx_huerfanas_reatribuir -> bloque 6 de este procedimiento
--
-- ENTRADAS (cambios de firma):
--   @dispositivo_codigo VARCHAR(50)  igual (codigo del dispositivo, p. ej. 'NODO-A4CF12000001'; el backend no cambia).
--   @lecturas  JSON  igual, con un cambio: cada toma puede traer "inversor_num" (numero nuevo, preferido) o el "toma_num" de siempre; si trae
--              solo toma_num se traduce por sistema.EquivalenciasLlaves ('Toma', codigo 'toma_num=<n>'). Las tomas posteriores a la migracion deben mandar inversor_num.
--   @registros (formato del piloto): RETIRADO. Mediciones, Sensores y RegistrosOriginales estan eliminadas; con @registros el procedimiento
--              responde 50400 'formato piloto retirado en v2: usar @lecturas'.
--   @nodo_mac, @provenance, @con_alarma  igual.
-- Salida: recibidas, nuevas, duplicadas, mediciones (siempre 0), ventanas_nodo, eventos, omitidas; con @con_alarma = 1 un segundo conjunto
--   (bandeja.AlarmaLecturasSinIdentificar de la caja): caja_num, caja_codigo, inversor_num, toma_en_caja, desde, ventanas, inversor_en_caja,
--   inversor2_num, inversor2_en_caja, modo_detectado, cambio_num.
-- Errores: 50404 dispositivo no registrado; 50400 lote invalido / MAC distinta / ventana fuera de multiplo de 5 min / toma o inversor inexistente o de otra caja / seg_marcha fuera de 0-300.
--
-- REGLA DE SONDA (usuario, cerrada):
--   * El equipo medido es el motor. La sonda de cada lectura es la que manda el ESP32 (sonda_rom) en esa toma: red.Sondas.huella_64 -> sonda_id y
--     planta.AsignacionesEquipo (sonda vigente en el instante) -> equipo_num. NUNCA por la conexion del inversor. Sin sonda que identifique el equipo la
--     ventana queda huerfana (equipo_num y sonda_id NULL).
--   * CERO doble: bomba (funcion_motor_id 1) y agitador (2), cada uno con su inversor y su sonda. Cuando una lectura huerfana se re-atribuye, su sonda es
--     la del mismo equipo y de la FUNCION DEL MOTOR conectado a su inversor: planta.MovimientosEquipo.motor_id (V055) -> mantenimiento.Motores.funcion_motor_id ->
--     sonda de esa funcion en planta.AsignacionesEquipo. Sin motor en el movimiento: solo si el equipo tiene una unica sonda vigente, esa; si no, queda sin sonda
--     (no hay regla sustituta por numero de inversor).
--   * Sin sonda en un CERO doble: cada inversor se reconoce por su corriente (corr_prom_ca) frente a la nominal del motor (mantenimiento.Motores.corriente_nominal_a y _alt_a):
--     solo agitador en marcha = AUXILIAR, solo bomba = DESOCUPANDO, ambos = OPERACION. Aviso LECT_SIN_IDENT en bandeja.AvisosBandeja (uno por caja y par; inversor_num = el
--     menor del par, inversor2_num = el otro). Esta regla de corriente es SOLO para el aviso y su modo_detectado; sin nominal conocida se usa la funcion del
--     motor del movimiento (MovimientosEquipo.motor_id) y, si tampoco la hay, la lectura no cuenta para el modo.
--   * Solo sonda (sin senal del inversor) = CERO parado: el equipo lo identifica la sonda, la ventana no es huerfana y NO hay aviso.
--   * Al volver la sonda, las huerfanas anteriores del inversor se re-atribuyen (equipo_num, sonda_id; tambien Eventos y SesionesMarcha) y el aviso se cierra
--     (estado CERRADO, resuelto_en, cerrado_por SISTEMA) cuando no queda ninguna huerfana en su rango. La baliza/sirena la lee la vista de alarma, no la tabla Balizas (ubicacion BLE).
--
-- Escribe: Paquetes, LecturasNodo5min, LecturasInversor5min, Eventos (CAMBIO_FRECUENCIA, ARRANQUE, FALLA/REARME, ALARMA, SOBRECARGA) y CambiosEstado.
-- Las piezas del nodo ($.piezas, $.obs_suma_ms de la ventana) se guardan en red.LecturasNodo5Min.piezas / obs_suma_ms (V055; NULL si la caja no trae sensor). Ni ultimo_contacto
-- (Dispositivos y Nodos se absorbieron y la caja no lo trae; el latido es LecturasNodo5min.recibido_en). Variables de tabla en lugar de #temporales
-- (base Latin1_General_CI_AS, tempdb Modern_Spanish_CI_AS). Re-ejecutable (CREATE OR ALTER). Solo se crea en VERTEX_V2.
-- ============================================================
CREATE OR ALTER PROCEDURE red.recibir_lote_ventanas_5min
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

    -- ---------- 1. Caja del dispositivo ----------
    DECLARE @caja_num SMALLINT, @mac CHAR(12);
    SELECT TOP (1) @caja_num = c.caja_num, @mac = c.mac
    FROM sistema.EquivalenciasLlaves m
    JOIN red.Cajas c ON c.caja_num = m.num_nuevo
    WHERE m.entidad = 'Dispositivo' AND m.codigo = @dispositivo_codigo;
    IF @caja_num IS NULL
        SELECT TOP (1) @caja_num = c.caja_num, @mac = c.mac FROM red.Cajas c WHERE 'NODO-' + c.mac = @dispositivo_codigo;

    IF @caja_num IS NULL
        THROW 50404, N'Dispositivo no registrado.', 1;
    IF @registros IS NULL AND @lecturas IS NULL
        THROW 50400, N'Lote invalido.', 1;
    IF @registros IS NOT NULL
        THROW 50400, N'formato piloto retirado en v2: usar @lecturas', 1;
    IF ISJSON(@lecturas) = 0
        THROW 50400, N'Lote invalido.', 1;
    IF @nodo_mac IS NOT NULL AND UPPER(@nodo_mac) <> UPPER(@mac)
        THROW 50400, N'La MAC del lote no coincide con la de la caja.', 1;

    DECLARE @recibidas INT = 0, @nuevas INT = 0, @ventanas_nodo INT = 0, @eventos INT = 0, @omitidas INT = 0;
    DECLARE @ahora DATETIME2(3) = SYSUTCDATETIME();
    DECLARE @origen TINYINT = CASE WHEN @provenance = 'REAL' THEN 1 ELSE 2 END;
    DECLARE @usa_recibido BIT = CASE WHEN @provenance = 'REAL' THEN 0 ELSE 1 END;

    -- ---------- 2. Ventanas del lote (una por instante) ----------
    DECLARE @v TABLE (instante DATETIME2(0) NOT NULL PRIMARY KEY, recibido DATETIME2(0) NOT NULL, nodo NVARCHAR(MAX) NULL, tomas NVARCHAR(MAX) NULL);
    INSERT INTO @v (instante, recibido, nodo, tomas)
    SELECT instante, CASE WHEN @usa_recibido = 1 AND recibido_en IS NOT NULL THEN recibido_en ELSE CAST(@ahora AS DATETIME2(0)) END, nodo, tomas
    FROM (SELECT j.instante, j.recibido_en, j.nodo, j.tomas,
                 ROW_NUMBER() OVER (PARTITION BY j.instante ORDER BY (SELECT NULL)) AS n
          FROM OPENJSON(@lecturas) WITH (
              instante    DATETIME2(0)  '$.instante',
              recibido_en DATETIME2(0)  '$.recibido_en',
              nodo        NVARCHAR(MAX) '$.nodo'  AS JSON,
              tomas       NVARCHAR(MAX) '$.tomas' AS JSON) j
          WHERE j.instante IS NOT NULL) x
    WHERE x.n = 1;
    IF EXISTS (SELECT 1 FROM @v WHERE DATEPART(SECOND, instante) <> 0 OR DATEPART(MINUTE, instante) % 5 <> 0)
        THROW 50400, N'El instante de cada ventana debe ser un multiplo de 5 minutos, con segundo 0.', 1;

    -- ---------- 3. Lecturas por inversor, tal como llegan ----------
    DECLARE @lt TABLE (
        instante DATETIME2(0) NOT NULL, recibido DATETIME2(0) NOT NULL, inversor_num SMALLINT NOT NULL, sonda_rom VARCHAR(16) NULL,
        seg_marcha SMALLINT NULL, arranques TINYINT NULL, muestras SMALLINT NULL, estado_bits TINYINT NULL, falla_bits SMALLINT NULL,
        frec_ref_chz SMALLINT NULL, frec_prom_chz SMALLINT NULL, frec_min_chz SMALLINT NULL, frec_max_chz SMALLINT NULL, frec_cambios TINYINT NULL,
        corr_prom_ca SMALLINT NULL, corr_min_ca SMALLINT NULL, corr_max_ca SMALLINT NULL, corr_desv_ca SMALLINT NULL,
        corr_pico_arranque_ca SMALLINT NULL, volt_sal_prom_dv SMALLINT NULL, bus_dc_prom_v SMALLINT NULL, bus_dc_min_v SMALLINT NULL,
        pot_prom_w SMALLINT NULL, pot_max_w SMALLINT NULL, par_prom_dpct SMALLINT NULL, sobrecarga_max_dpct SMALLINT NULL,
        energia_wh SMALLINT NULL, kwh_contador_dkwh INT NULL, horas_oper_contador INT NULL, horas_vent_contador INT NULL,
        arranques_contador INT NULL, t_disipador_max_c TINYINT NULL, falla_codigo SMALLINT NULL, alarma_codigo SMALLINT NULL,
        temp_motor_prom_dc SMALLINT NULL, temp_motor_max_dc SMALLINT NULL, anomalia_idx_m SMALLINT NULL, calidad TINYINT NULL,
        PRIMARY KEY (instante, inversor_num));
    INSERT INTO @lt
    SELECT v.instante, v.recibido, ISNULL(j.inversor_num, mt.num_nuevo), j.sonda_rom,
           j.seg_marcha, j.arranques, j.muestras, j.estado_bits, j.falla_bits,
           j.frec_ref_chz, j.frec_prom_chz, j.frec_min_chz, j.frec_max_chz, j.frec_cambios,
           j.corr_prom_ca, j.corr_min_ca, j.corr_max_ca, j.corr_desv_ca,
           j.corr_pico_arranque_ca, j.volt_sal_prom_dv, j.bus_dc_prom_v, j.bus_dc_min_v,
           j.pot_prom_w, j.pot_max_w, j.par_prom_dpct, j.sobrecarga_max_dpct,
           j.energia_wh, j.kwh_contador_dkwh, j.horas_oper_contador, j.horas_vent_contador,
           j.arranques_contador, j.t_disipador_max_c, j.falla_codigo, j.alarma_codigo,
           j.temp_motor_prom_dc, j.temp_motor_max_dc, j.anomalia_idx_m, j.calidad
    FROM (SELECT instante, recibido, tomas FROM @v WHERE tomas IS NOT NULL) v
    CROSS APPLY OPENJSON(v.tomas) WITH (
        inversor_num SMALLINT '$.inversor_num', toma_num SMALLINT '$.toma_num', sonda_rom VARCHAR(16) '$.sonda_rom',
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
    LEFT JOIN sistema.EquivalenciasLlaves mt ON mt.entidad = 'Toma' AND mt.codigo = CONCAT(N'toma_num=', j.toma_num)
    WHERE j.inversor_num IS NOT NULL OR j.toma_num IS NOT NULL;
    SET @recibidas = (SELECT COUNT(*) FROM @lt);

    IF EXISTS (SELECT 1 FROM @lt WHERE seg_marcha IS NULL OR seg_marcha NOT BETWEEN 0 AND 300)
        THROW 50400, N'seg_marcha es obligatorio y va de 0 a 300 en cada toma.', 1;
    IF EXISTS (SELECT 1 FROM @lt l WHERE NOT EXISTS (SELECT 1 FROM red.Inversores i WHERE i.inversor_num = l.inversor_num))
        THROW 50400, N'El lote trae una toma que no existe.', 1;
    IF EXISTS (SELECT 1 FROM @lt l JOIN red.Inversores i ON i.inversor_num = l.inversor_num WHERE i.caja_num <> @caja_num)
        THROW 50400, N'El lote trae una toma que no es de la caja del nodo.', 1;

    -- ---------- 4. Sonda y equipo de cada lectura: SOLO por la sonda ----------
    DECLARE @rs TABLE (instante DATETIME2(0) NOT NULL, inversor_num SMALLINT NOT NULL, modelo_inversor_id SMALLINT NULL, activo BIT NOT NULL,
                       sonda_id SMALLINT NULL, equipo_num SMALLINT NULL, PRIMARY KEY (instante, inversor_num));
    INSERT INTO @rs (instante, inversor_num, modelo_inversor_id, activo, sonda_id, equipo_num)
    SELECT l.instante, l.inversor_num, i.modelo_inversor_id, i.activo, s.sonda_id, a.equipo_num
    FROM @lt l
    JOIN red.Inversores i ON i.inversor_num = l.inversor_num
    OUTER APPLY (SELECT TOP (1) x.sonda_id FROM red.Sondas x
                 WHERE l.sonda_rom IS NOT NULL AND LEN(l.sonda_rom) = 16
                   AND x.huella_64 = CAST(TRY_CONVERT(BINARY(8), l.sonda_rom, 2) AS BIGINT)) s
    OUTER APPLY (SELECT TOP (1) q.equipo_num FROM planta.AsignacionesEquipo q
                 WHERE q.sonda_id = s.sonda_id AND q.desde <= l.instante AND (q.hasta IS NULL OR q.hasta > l.instante)
                 ORDER BY q.desde DESC) a;

    -- Inversor inactivo: se omite (equivale a la toma sin inversor vigente de la version vieja)
    SET @omitidas = (SELECT COUNT(*) FROM @rs WHERE activo = 0);

    -- Solo las ventanas que aun no estan (el reenvio de un lote no duplica)
    DECLARE @nu TABLE (instante DATETIME2(0) NOT NULL, inversor_num SMALLINT NOT NULL, PRIMARY KEY (instante, inversor_num));

    BEGIN TRANSACTION;

    -- ---------- 5. Lote entero, comprimido (idempotente por huella) ----------
    DECLARE @huella VARCHAR(64) = CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', @lecturas), 2);
    DECLARE @numero_paquete VARCHAR(100) = CONCAT('N', @caja_num, '-', @huella);
    IF NOT EXISTS (SELECT 1 FROM red.PaquetesRecibidos WITH (UPDLOCK, HOLDLOCK) WHERE caja_num = @caja_num AND numero_paquete_esp32 = @numero_paquete)
        INSERT INTO red.PaquetesRecibidos (paquete_id, caja_num, numero_paquete_esp32, recibido_en, num_registros, estado, contenido_comprimido)
        SELECT ISNULL((SELECT MAX(paquete_id) FROM red.PaquetesRecibidos WITH (UPDLOCK, HOLDLOCK)), 0) + 1, @caja_num, @numero_paquete, @ahora,
               (SELECT COUNT(*) FROM @v), 'PROCESADO', COMPRESS(@lecturas);

    -- ---------- 6. Salud de la caja (y latido) ----------
    INSERT INTO red.LecturasNodo5Min (instante, caja_num, recibido_en, rssi_prom_dbm, rssi_min_dbm, bssid, canal, reconexiones, seg_sin_red,
                                     causa_reinicio, uptime_s, cola, modbus_errores, latencia_ms, heap_libre_kb, t_nodo_c, v_alim_mv,
                                     origen, bateria_pct, piezas, obs_suma_ms)
    SELECT v.instante, @caja_num, v.recibido, j.rssi_prom_dbm, j.rssi_min_dbm,
           CASE WHEN j.bssid IS NOT NULL AND LEN(j.bssid) = 12 THEN TRY_CONVERT(BINARY(6), '0x' + j.bssid, 1) END,
           j.canal, ISNULL(j.reconexiones, 0), ISNULL(j.seg_sin_red, 0), j.causa_reinicio, ISNULL(j.uptime_s, 0), ISNULL(j.cola, 0),
           ISNULL(j.modbus_errores, 0), j.latencia_ms, j.heap_libre_kb, j.t_nodo_c, j.v_alim_mv, @origen, j.bateria_pct,
           CASE WHEN j.piezas >= 0 THEN j.piezas END, CASE WHEN j.piezas >= 0 AND j.obs_suma_ms >= 0 THEN j.obs_suma_ms END
    FROM (SELECT instante, recibido, nodo FROM @v WHERE nodo IS NOT NULL) v
    CROSS APPLY OPENJSON(v.nodo) WITH (
        rssi_prom_dbm SMALLINT '$.rssi_prom_dbm', rssi_min_dbm SMALLINT '$.rssi_min_dbm', bssid VARCHAR(12) '$.bssid',
        canal TINYINT '$.canal', reconexiones TINYINT '$.reconexiones', seg_sin_red SMALLINT '$.seg_sin_red',
        causa_reinicio TINYINT '$.causa_reinicio', uptime_s INT '$.uptime_s', cola SMALLINT '$.cola',
        modbus_errores SMALLINT '$.modbus_errores', latencia_ms SMALLINT '$.latencia_ms', heap_libre_kb SMALLINT '$.heap_libre_kb',
        t_nodo_c TINYINT '$.t_nodo_c', v_alim_mv SMALLINT '$.v_alim_mv', bateria_pct TINYINT '$.bateria_pct',
        piezas INT '$.piezas', obs_suma_ms INT '$.obs_suma_ms') j
    WHERE NOT EXISTS (SELECT 1 FROM red.LecturasNodo5Min n WITH (UPDLOCK, HOLDLOCK) WHERE n.instante = v.instante AND n.caja_num = @caja_num);
    SET @ventanas_nodo = @@ROWCOUNT;

    -- ---------- 7. Tabla ancha (sin los inversores inactivos) ----------
    INSERT INTO @nu (instante, inversor_num)
    SELECT l.instante, l.inversor_num
    FROM @lt l
    JOIN @rs r ON r.instante = l.instante AND r.inversor_num = l.inversor_num AND r.activo = 1
    WHERE NOT EXISTS (SELECT 1 FROM red.LecturasInversor5Min x WITH (UPDLOCK, HOLDLOCK) WHERE x.instante = l.instante AND x.inversor_num = l.inversor_num);

    INSERT INTO red.LecturasInversor5Min
        (instante, inversor_num, sonda_id, equipo_num, seg_marcha, arranques, muestras, estado_bits, falla_bits,
         frec_ref_chz, frec_prom_chz, frec_min_chz, frec_max_chz, frec_cambios,
         corr_prom_ca, corr_min_ca, corr_max_ca, corr_desv_ca, corr_pico_arranque_ca, volt_sal_prom_dv, bus_dc_prom_v, bus_dc_min_v,
         pot_prom_w, pot_max_w, par_prom_dpct, sobrecarga_max_dpct, energia_wh, kwh_contador_dkwh, horas_oper_contador, horas_vent_contador,
         arranques_contador, t_disipador_max_c, falla_codigo, alarma_codigo, temp_motor_prom_dc, temp_motor_max_dc, anomalia_idx_m,
         atraso_min, calidad, origen)
    SELECT l.instante, l.inversor_num, r.sonda_id, r.equipo_num, l.seg_marcha, ISNULL(l.arranques, 0), ISNULL(l.muestras, 0),
           ISNULL(l.estado_bits, CASE WHEN l.seg_marcha > 0 THEN 1 ELSE 0 END), l.falla_bits,
           l.frec_ref_chz, l.frec_prom_chz, l.frec_min_chz, l.frec_max_chz, ISNULL(l.frec_cambios, 0),
           l.corr_prom_ca, l.corr_min_ca, l.corr_max_ca, l.corr_desv_ca, l.corr_pico_arranque_ca, l.volt_sal_prom_dv, l.bus_dc_prom_v, l.bus_dc_min_v,
           l.pot_prom_w, l.pot_max_w, l.par_prom_dpct, l.sobrecarga_max_dpct, l.energia_wh, l.kwh_contador_dkwh, l.horas_oper_contador, l.horas_vent_contador,
           l.arranques_contador, l.t_disipador_max_c, l.falla_codigo, l.alarma_codigo, l.temp_motor_prom_dc, l.temp_motor_max_dc, l.anomalia_idx_m,
           CAST(CASE WHEN DATEDIFF(MINUTE, l.instante, l.recibido) < 0 THEN 0
                     WHEN DATEDIFF(MINUTE, l.instante, l.recibido) > 32000 THEN 32000
                     ELSE DATEDIFF(MINUTE, l.instante, l.recibido) END AS SMALLINT),
           ISNULL(l.calidad, 0), @origen
    FROM @nu n
    JOIN @lt l ON l.instante = n.instante AND l.inversor_num = n.inversor_num
    JOIN @rs r ON r.instante = n.instante AND r.inversor_num = n.inversor_num;
    SET @nuevas = @@ROWCOUNT;

    -- ---------- 8. Eventos del inversor (solo de las ventanas nuevas) ----------
    -- Ventana anterior de cada inversor: la ultima ya guardada antes del lote
    DECLARE @w TABLE (instante DATETIME2(0) NOT NULL, inversor_num SMALLINT NOT NULL, es_prev BIT NOT NULL,
                      equipo_num SMALLINT NULL, modelo_inversor_id SMALLINT NULL,
                      seg_marcha SMALLINT NULL, arranques TINYINT NULL, frec_ref_chz SMALLINT NULL, corr_pico_arranque_ca SMALLINT NULL,
                      falla_codigo SMALLINT NULL, alarma_codigo SMALLINT NULL, sobrecarga_max_dpct SMALLINT NULL, origen TINYINT NULL,
                      PRIMARY KEY (inversor_num, instante));
    INSERT INTO @w (instante, inversor_num, es_prev, equipo_num, modelo_inversor_id, seg_marcha, arranques,
                    frec_ref_chz, corr_pico_arranque_ca, falla_codigo, alarma_codigo, sobrecarga_max_dpct, origen)
    SELECT l.instante, l.inversor_num, 0, r.equipo_num, r.modelo_inversor_id, l.seg_marcha, ISNULL(l.arranques, 0),
           l.frec_ref_chz, l.corr_pico_arranque_ca, l.falla_codigo, l.alarma_codigo, l.sobrecarga_max_dpct, @origen
    FROM @nu n
    JOIN @lt l ON l.instante = n.instante AND l.inversor_num = n.inversor_num
    JOIN @rs r ON r.instante = n.instante AND r.inversor_num = n.inversor_num;
    INSERT INTO @w (instante, inversor_num, es_prev, equipo_num, modelo_inversor_id, seg_marcha, arranques,
                    frec_ref_chz, corr_pico_arranque_ca, falla_codigo, alarma_codigo, sobrecarga_max_dpct, origen)
    SELECT p.instante, m.inversor_num, 1, p.equipo_num, NULL, p.seg_marcha, p.arranques,
           p.frec_ref_chz, p.corr_pico_arranque_ca, p.falla_codigo, p.alarma_codigo, p.sobrecarga_max_dpct, p.origen
    FROM (SELECT inversor_num, MIN(instante) AS ini FROM @w GROUP BY inversor_num) m
    CROSS APPLY (SELECT TOP (1) x.instante, x.equipo_num, x.seg_marcha, x.arranques, x.frec_ref_chz, x.corr_pico_arranque_ca,
                                x.falla_codigo, x.alarma_codigo, x.sobrecarga_max_dpct, x.origen
                 FROM red.LecturasInversor5Min x
                 WHERE x.inversor_num = m.inversor_num AND x.instante < m.ini ORDER BY x.instante DESC) p;

    DECLARE @var_sobrecarga SMALLINT = (SELECT variable_num FROM red.Variables WHERE codigo = 'SOBRECARGA_TERMICA');
    DECLARE @ev TABLE (inversor_num SMALLINT NOT NULL, equipo_num SMALLINT NULL, instante DATETIME2(1) NOT NULL, tipo VARCHAR(17) NOT NULL,
                       valor_antes INT NULL, valor_despues INT NULL, codigo_falla_id SMALLINT NULL, origen TINYINT NOT NULL);
    ;WITH a AS (
        SELECT w.*,
               LAG(w.frec_ref_chz)  OVER (PARTITION BY w.inversor_num ORDER BY w.instante) AS prev_ref,
               LAG(w.falla_codigo)  OVER (PARTITION BY w.inversor_num ORDER BY w.instante) AS prev_falla,
               LAG(w.alarma_codigo) OVER (PARTITION BY w.inversor_num ORDER BY w.instante) AS prev_alarma
        FROM @w w
    )
    INSERT INTO @ev (inversor_num, equipo_num, instante, tipo, valor_antes, valor_despues, codigo_falla_id, origen)
    -- cambio de frecuencia del operario (en marcha, >= FREC_CAMBIO_MIN_HZ del parametro GLOBAL vigente en ese instante)
    SELECT a.inversor_num, a.equipo_num, a.instante, 'CAMBIO_FRECUENCIA', a.prev_ref, a.frec_ref_chz, NULL, a.origen
    FROM a
    OUTER APPLY (SELECT TOP (1) TRY_CAST(p.valor AS DECIMAL(9, 2)) AS hz FROM sistema.Parametros p
                 WHERE p.clave = 'FREC_CAMBIO_MIN_HZ' AND p.ambito = 'GLOBAL' AND p.vigente_desde <= a.instante
                   AND (p.vigente_hasta IS NULL OR p.vigente_hasta > a.instante) ORDER BY p.vigente_desde DESC) fp
    WHERE a.es_prev = 0 AND a.seg_marcha > 0 AND a.frec_ref_chz IS NOT NULL AND a.prev_ref IS NOT NULL AND a.frec_ref_chz <> a.prev_ref
      AND ABS(a.frec_ref_chz - a.prev_ref) >= 100.0 * ISNULL(fp.hz, 0.5)
    UNION ALL
    SELECT a.inversor_num, a.equipo_num, a.instante, 'ARRANQUE', a.arranques, a.corr_pico_arranque_ca, NULL, a.origen
    FROM a WHERE a.es_prev = 0 AND a.arranques > 0
    UNION ALL
    SELECT a.inversor_num, a.equipo_num, a.instante, 'FALLA', NULL, a.falla_codigo,
           (SELECT TOP (1) c.codigo_falla_id FROM red.CodigosFallaInversor c
            WHERE c.modelo_inversor_id = a.modelo_inversor_id AND c.valor_registro = a.falla_codigo AND c.es_alarma = 0), a.origen
    FROM a WHERE a.es_prev = 0 AND a.falla_codigo > 0 AND ISNULL(a.prev_falla, 0) <> a.falla_codigo
    UNION ALL
    SELECT a.inversor_num, a.equipo_num, a.instante, 'REARME', a.prev_falla, 0, NULL, a.origen
    FROM a WHERE a.es_prev = 0 AND ISNULL(a.falla_codigo, 0) = 0 AND ISNULL(a.prev_falla, 0) > 0
    UNION ALL
    SELECT a.inversor_num, a.equipo_num, a.instante, 'ALARMA', NULL, a.alarma_codigo,
           (SELECT TOP (1) c.codigo_falla_id FROM red.CodigosFallaInversor c
            WHERE c.modelo_inversor_id = a.modelo_inversor_id AND c.valor_registro = a.alarma_codigo AND c.es_alarma = 1), a.origen
    FROM a WHERE a.es_prev = 0 AND a.alarma_codigo > 0 AND ISNULL(a.prev_alarma, 0) <> a.alarma_codigo
    UNION ALL
    -- sobrecarga termica sobre el umbral vigente (por inversor > modelo)
    SELECT a.inversor_num, a.equipo_num, a.instante, 'SOBRECARGA', NULL, a.sobrecarga_max_dpct, NULL, a.origen
    FROM a
    CROSS APPLY (SELECT TOP (1) u.habilitado, u.umbral_max
                 FROM red.Umbrales u
                 WHERE u.variable_num = @var_sobrecarga AND u.vigente_desde <= a.instante AND (u.vigente_hasta IS NULL OR u.vigente_hasta > a.instante)
                   AND ((u.ambito = 'INVERSOR' AND u.inversor_num = a.inversor_num) OR (u.ambito = 'MODELO' AND u.modelo_inversor_id = a.modelo_inversor_id))
                 ORDER BY CASE u.ambito WHEN 'INVERSOR' THEN 1 ELSE 2 END, u.vigente_desde DESC) u
    WHERE a.es_prev = 0 AND a.sobrecarga_max_dpct > 0 AND u.habilitado = 1 AND u.umbral_max IS NOT NULL AND a.sobrecarga_max_dpct / 10.0 > u.umbral_max;

    -- Falla que termina: la fila FALLA abierta del inversor se cierra con el rearme
    UPDATE f SET fin = e.instante
    FROM bandeja.EventosInversor f
    JOIN @ev e ON e.inversor_num = f.inversor_num AND e.tipo = 'REARME'
    WHERE f.tipo = 'FALLA' AND f.fin IS NULL AND f.instante < e.instante;

    INSERT INTO bandeja.EventosInversor (tipo, inversor_num, equipo_num, instante, valor_antes, valor_despues, codigo_falla_id, origen)
    SELECT e.tipo, e.inversor_num, e.equipo_num, e.instante, e.valor_antes, e.valor_despues, e.codigo_falla_id, e.origen
    FROM @ev e
    WHERE NOT EXISTS (SELECT 1 FROM bandeja.EventosInversor x WITH (UPDLOCK, HOLDLOCK) WHERE x.inversor_num = e.inversor_num AND x.instante = e.instante AND x.tipo = e.tipo);
    SET @eventos = @@ROWCOUNT;

    -- Una falla que llega y se rearma en el mismo lote: cerrar tambien las recien creadas
    UPDATE f SET fin = e.instante
    FROM bandeja.EventosInversor f
    JOIN @ev e ON e.inversor_num = f.inversor_num AND e.tipo = 'REARME'
    WHERE f.tipo = 'FALLA' AND f.fin IS NULL AND f.instante < e.instante;

    -- ---------- 9. Regla de sonda: re-atribuir huerfanas cuando una sonda identifica el equipo ----------
    -- Por inversor y equipo identificado en el lote: las huerfanas desde la ultima ventana identificada anterior (o desde siempre) hasta
    -- la primera ventana identificada del lote pasan a ese equipo, con la sonda de la funcion del motor de su inversor.
    DECLARE @id TABLE (inversor_num SMALLINT NOT NULL, equipo_num SMALLINT NOT NULL, ini DATETIME2(0) NOT NULL, prev_id DATETIME2(0) NULL,
                       PRIMARY KEY (inversor_num, equipo_num));
    INSERT INTO @id (inversor_num, equipo_num, ini, prev_id)
    SELECT r.inversor_num, r.equipo_num, MIN(r.instante), NULL
    FROM @rs r WHERE r.equipo_num IS NOT NULL AND r.activo = 1 GROUP BY r.inversor_num, r.equipo_num;
    UPDATE d SET prev_id = (SELECT MAX(x.instante) FROM red.LecturasInversor5Min x
                            WHERE x.inversor_num = d.inversor_num AND x.equipo_num IS NOT NULL AND x.instante < d.ini)
    FROM @id d;

    UPDATE l SET equipo_num = d.equipo_num,
                 sonda_id = sd.sonda_id
    FROM red.LecturasInversor5Min l
    JOIN @id d ON d.inversor_num = l.inversor_num
    OUTER APPLY (SELECT TOP (1) mo.funcion_motor_id AS funcion        -- funcion del motor conectado a ESTE inversor en ese instante
                 FROM planta.MovimientosEquipo m
                 JOIN mantenimiento.Motores mo ON mo.motor_id = m.motor_id
                 WHERE m.equipo_num = d.equipo_num AND m.inversor_num = l.inversor_num AND m.motor_id IS NOT NULL
                   AND m.desde <= l.instante AND (m.hasta IS NULL OR m.hasta > l.instante)
                 ORDER BY m.desde DESC) cx
    OUTER APPLY (SELECT TOP (1) a.sonda_id
                 FROM planta.AsignacionesEquipo a
                 WHERE a.equipo_num = d.equipo_num AND a.sonda_id IS NOT NULL AND a.desde <= l.instante AND (a.hasta IS NULL OR a.hasta > l.instante)
                   AND (a.funcion_motor_id = cx.funcion
                        OR (SELECT COUNT(*) FROM planta.AsignacionesEquipo b
                            WHERE b.equipo_num = d.equipo_num AND b.sonda_id IS NOT NULL AND b.desde <= l.instante AND (b.hasta IS NULL OR b.hasta > l.instante)) = 1)
                 ORDER BY a.desde DESC) sd
    WHERE l.equipo_num IS NULL AND l.instante < d.ini AND (d.prev_id IS NULL OR l.instante > d.prev_id);

    -- Eventos y sesiones huerfanos del mismo rango pasan al equipo
    UPDATE e SET equipo_num = d.equipo_num
    FROM bandeja.EventosInversor e
    JOIN @id d ON d.inversor_num = e.inversor_num
    WHERE e.equipo_num IS NULL AND e.instante < d.ini AND (d.prev_id IS NULL OR e.instante > d.prev_id);
    UPDATE s SET equipo_num = d.equipo_num, sonda_id = ISNULL(s.sonda_id, (SELECT TOP (1) l.sonda_id FROM red.LecturasInversor5Min l
                                                                           WHERE l.inversor_num = s.inversor_num AND l.equipo_num = d.equipo_num AND l.sonda_id IS NOT NULL
                                                                             AND l.instante >= s.inicio ORDER BY l.instante))
    FROM bandeja.SesionesMarcha s
    JOIN @id d ON d.inversor_num = s.inversor_num
    WHERE s.equipo_num IS NULL AND s.inicio < d.ini AND (d.prev_id IS NULL OR s.inicio > d.prev_id);

    -- ---------- 10. Aviso LECT_SIN_IDENT por caja y par de inversores ----------
    -- Huerfanas de las ventanas nuevas (tras la re-atribucion), por inversor
    DECLARE @orf TABLE (inversor_num SMALLINT NOT NULL PRIMARY KEY, mn DATETIME2(0) NOT NULL, mx DATETIME2(0) NOT NULL, par SMALLINT NULL);
    INSERT INTO @orf (inversor_num, mn, mx)
    SELECT n.inversor_num, MIN(n.instante), MAX(n.instante)
    FROM @nu n
    JOIN red.LecturasInversor5Min l ON l.instante = n.instante AND l.inversor_num = n.inversor_num AND l.equipo_num IS NULL
    GROUP BY n.inversor_num;

    -- Par del CERO doble: el otro inversor de la misma caja conectado al mismo equipo en ese instante
    UPDATE o SET par = (SELECT TOP (1) m2.inversor_num
                        FROM planta.MovimientosEquipo m1
                        JOIN planta.MovimientosEquipo m2 ON m2.equipo_num = m1.equipo_num AND m2.inversor_num IS NOT NULL AND m2.inversor_num <> m1.inversor_num
                                                    AND m2.desde <= o.mx AND (m2.hasta IS NULL OR m2.hasta > o.mx)
                        JOIN red.Inversores i2 ON i2.inversor_num = m2.inversor_num AND i2.caja_num = @caja_num AND i2.activo = 1
                        WHERE m1.inversor_num = o.inversor_num AND m1.desde <= o.mx AND (m1.hasta IS NULL OR m1.hasta > o.mx)
                        ORDER BY m2.inversor_num)
    FROM @orf o;

    -- Un aviso por par (inversor_num = el menor, inversor2_num = el otro) o por inversor suelto
    DECLARE @av TABLE (clave SMALLINT NOT NULL PRIMARY KEY, inv2 SMALLINT NULL, mn DATETIME2(0) NOT NULL, mx DATETIME2(0) NOT NULL);
    INSERT INTO @av (clave, inv2, mn, mx)
    SELECT CASE WHEN o.par IS NOT NULL AND o.par < o.inversor_num THEN o.par ELSE o.inversor_num END,
           MAX(CASE WHEN o.par IS NULL THEN NULL WHEN o.par < o.inversor_num THEN o.inversor_num ELSE o.par END),
           MIN(o.mn), MAX(o.mx)
    FROM @orf o
    GROUP BY CASE WHEN o.par IS NOT NULL AND o.par < o.inversor_num THEN o.par ELSE o.inversor_num END;

    -- Modo (solo pares): por corriente frente a la nominal del motor de cada inversor
    DECLARE @cl TABLE (instante DATETIME2(0) NOT NULL, inversor_num SMALLINT NOT NULL, clave SMALLINT NOT NULL, marcha BIT NOT NULL, corr INT NULL,
                       funcion SMALLINT NULL, PRIMARY KEY (instante, inversor_num));
    INSERT INTO @cl (instante, inversor_num, clave, marcha, corr)
    SELECT l.instante, l.inversor_num, a.clave, CASE WHEN l.seg_marcha > 0 THEN 1 ELSE 0 END, l.corr_prom_ca
    FROM @av a
    JOIN @lt l ON l.inversor_num IN (a.clave, a.inv2)
    WHERE a.inv2 IS NOT NULL
      AND EXISTS (SELECT 1 FROM @nu n JOIN red.LecturasInversor5Min x ON x.instante = n.instante AND x.inversor_num = n.inversor_num AND x.equipo_num IS NULL
                  WHERE n.instante = l.instante AND n.inversor_num IN (a.clave, a.inv2));
    -- Funcion del motor del inversor en marcha: la nominal (o la alterna) mas cercana a su corriente, entre los motores del equipo conectado
    UPDATE c SET funcion = f.funcion_motor_id
    FROM @cl c
    OUTER APPLY (SELECT TOP (1) mo.funcion_motor_id
                 FROM planta.MovimientosEquipo mv
                 JOIN planta.AsignacionesEquipo a ON a.equipo_num = mv.equipo_num AND a.motor_id IS NOT NULL AND a.desde <= c.instante AND (a.hasta IS NULL OR a.hasta > c.instante)
                 JOIN mantenimiento.Motores mo ON mo.motor_id = a.motor_id AND mo.corriente_nominal_a IS NOT NULL
                 WHERE mv.inversor_num = c.inversor_num AND mv.desde <= c.instante AND (mv.hasta IS NULL OR mv.hasta > c.instante)
                 ORDER BY CASE WHEN mo.corriente_nominal_alt_a IS NOT NULL AND ABS(c.corr - 100.0 * mo.corriente_nominal_alt_a) < ABS(c.corr - 100.0 * mo.corriente_nominal_a)
                               THEN ABS(c.corr - 100.0 * mo.corriente_nominal_alt_a) ELSE ABS(c.corr - 100.0 * mo.corriente_nominal_a) END) f
    WHERE c.marcha = 1 AND c.corr IS NOT NULL;
    -- Sin nominal conocida: la funcion del motor del movimiento (MovimientosEquipo.motor_id); si tampoco, la lectura no cuenta para el modo
    UPDATE c SET funcion = (SELECT TOP (1) mo.funcion_motor_id
                            FROM planta.MovimientosEquipo mv
                            JOIN mantenimiento.Motores mo ON mo.motor_id = mv.motor_id
                            WHERE mv.inversor_num = c.inversor_num AND mv.motor_id IS NOT NULL
                              AND mv.desde <= c.instante AND (mv.hasta IS NULL OR mv.hasta > c.instante)
                            ORDER BY mv.desde DESC)
    FROM @cl c WHERE c.marcha = 1 AND c.funcion IS NULL;

    DECLARE @modo TABLE (clave SMALLINT NOT NULL PRIMARY KEY, agit BIT NOT NULL, bomba BIT NOT NULL);
    INSERT INTO @modo (clave, agit, bomba)
    SELECT w.clave,
           MAX(CASE WHEN w.n_marcha >= 2 OR w.f2 = 1 THEN 1 ELSE 0 END),
           MAX(CASE WHEN w.n_marcha >= 2 OR w.f1 = 1 THEN 1 ELSE 0 END)
    FROM (SELECT c.clave, c.instante, SUM(CAST(c.marcha AS INT)) AS n_marcha,
                 MAX(CASE WHEN c.marcha = 1 AND c.funcion = 1 THEN 1 ELSE 0 END) AS f1,
                 MAX(CASE WHEN c.marcha = 1 AND c.funcion = 2 THEN 1 ELSE 0 END) AS f2
          FROM @cl c GROUP BY c.clave, c.instante) w
    GROUP BY w.clave;

    -- Avisos ya abiertos del par: se amplian (desde, hasta, modo acumulado)
    UPDATE c SET desde = CASE WHEN a.mn < c.desde THEN a.mn ELSE c.desde END,
                 hasta = CASE WHEN a.mx > c.hasta THEN a.mx ELSE c.hasta END,
                 ultima_lectura = CASE WHEN c.ultima_lectura IS NULL OR a.mx > c.ultima_lectura THEN a.mx ELSE c.ultima_lectura END,
                 inversor2_num = ISNULL(c.inversor2_num, a.inv2),
                 modo_detectado = CASE
                     WHEN (ISNULL(mo.agit, 0) = 1 OR c.modo_detectado IN ('AUXILIAR', 'OPERACION'))
                      AND (ISNULL(mo.bomba, 0) = 1 OR c.modo_detectado IN ('DESOCUPANDO', 'OPERACION')) THEN 'OPERACION'
                     WHEN ISNULL(mo.bomba, 0) = 1 OR c.modo_detectado = 'DESOCUPANDO' THEN 'DESOCUPANDO'
                     WHEN ISNULL(mo.agit, 0) = 1 OR c.modo_detectado = 'AUXILIAR' THEN 'AUXILIAR'
                     ELSE c.modo_detectado END
    FROM bandeja.AvisosBandeja c
    JOIN @av a ON a.clave = c.inversor_num
    LEFT JOIN @modo mo ON mo.clave = a.clave
    WHERE c.tipo = 'LECT_SIN_IDENT' AND c.caja_num = @caja_num AND c.estado <> 'CERRADO';

    INSERT INTO bandeja.AvisosBandeja (tipo, caja_num, inversor_num, inversor2_num, detectado_en, ultima_lectura, prioridad, estado,
                                  desde, hasta, ventanas, modo_detectado)
    SELECT 'LECT_SIN_IDENT', @caja_num, a.clave, a.inv2, @ahora, a.mx, 'ALTA', 'PENDIENTE', a.mn, a.mx, 0,
           CASE WHEN mo.agit = 1 AND mo.bomba = 1 THEN 'OPERACION' WHEN mo.bomba = 1 THEN 'DESOCUPANDO' WHEN mo.agit = 1 THEN 'AUXILIAR' END
    FROM @av a
    LEFT JOIN @modo mo ON mo.clave = a.clave
    WHERE NOT EXISTS (SELECT 1 FROM bandeja.AvisosBandeja c WITH (UPDLOCK, HOLDLOCK)
                      WHERE c.tipo = 'LECT_SIN_IDENT' AND c.caja_num = @caja_num AND c.inversor_num = a.clave AND c.estado <> 'CERRADO');

    -- Ventanas huerfanas aun sin equipo en el rango del aviso (cada instante una vez, cuente el inversor o su par)
    UPDATE c SET ventanas = (SELECT COUNT(DISTINCT l.instante) FROM red.LecturasInversor5Min l
                             WHERE l.inversor_num IN (c.inversor_num, c.inversor2_num) AND l.equipo_num IS NULL AND l.instante BETWEEN c.desde AND c.hasta)
    FROM bandeja.AvisosBandeja c
    WHERE c.tipo = 'LECT_SIN_IDENT' AND c.caja_num = @caja_num AND c.estado <> 'CERRADO';

    -- Avisos de la caja que ya no tienen ninguna huerfana (volvio la sonda): resueltos por el sistema
    UPDATE c SET estado = 'CERRADO', resuelto_en = @ahora, cerrado_por = 'SISTEMA', cerrado_en = @ahora
    FROM bandeja.AvisosBandeja c
    WHERE c.tipo = 'LECT_SIN_IDENT' AND c.caja_num = @caja_num AND c.estado <> 'CERRADO' AND c.ventanas = 0;

    COMMIT TRANSACTION;

    SELECT @recibidas                        AS recibidas,
           @nuevas                           AS nuevas,
           @recibidas - @nuevas - @omitidas  AS duplicadas,
           CAST(0 AS INT)                    AS mediciones,
           @ventanas_nodo                    AS ventanas_nodo,
           @eventos                          AS eventos,
           @omitidas                         AS omitidas;

    -- Con @con_alarma = 1, segundo conjunto de resultados para la baliza/alarma de la caja: una fila por caja e inversor con lecturas sin identificar.
    -- Sin filas = alarma apagada. El primero queda igual (INSERT ... EXEC).
    IF @con_alarma = 1
        SELECT caja_num, caja_codigo, inversor_num, toma_en_caja, desde, ventanas, inversor_en_caja, inversor2_num, inversor2_en_caja, modo_detectado, cambio_num
        FROM bandeja.AlarmaLecturasSinIdentificar WHERE caja_num = @caja_num
        ORDER BY caja_num, inversor_num;
END
GO
