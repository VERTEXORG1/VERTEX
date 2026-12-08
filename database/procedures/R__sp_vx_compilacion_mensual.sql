SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_compilacion_mensual.sql  (F07 / S2 etapa 3, V027)
-- Compila un mes cerrado, ANTES de archivar y purgar su detalle de 5 min (todo lo que nace del detalle se calcula aqui:
-- despues de la purga solo queda el archivo comprimido):
--   * ResumenMensualEquipo  por CERO, funcion de motor y linea (C3-7): marcha, arranques, kWh, contadores, paros, minutos
--                           de paro, ordenes, horas-hombre, repuestos, temperatura y anomalia maximas, puntos anomalos,
--                           cambios de frecuencia y sesiones huerfanas.
--   * ResumenMensualToma    por toma e inversor (fallas, alarmas, bus DC minimo).
--   * ResumenMensualLinea   por linea (minutos activa, kWh de CEROS y del medidor, m2 del cierre de lotes, kWh/m2, CEROS distintos).
--   * ResumenMensualNodo    calidad de red por nodo (RSSI, ventanas con senal debil, reinicios, ventanas recibidas/esperadas).
--   * ResumenMedicionHora   paso INTERMEDIO de la grafica mensual (hora x CERO x variable): se borra SIEMPRE con la purga.
--   * CompilacionesMensuales: foto de parametros (json + hash SHA-256 de los vigentes al final del mes), filas por tabla.
-- Idempotente: borra y vuelve a escribir el mes en una transaccion. Registra en EjecucionesMantenimiento.
--   @mes: cualquier fecha del mes (se usa el dia 1). El mes en curso y los futuros no se compilan (50400).
--   Un mes sin detalle, o ya ARCHIVADO / PURGADO / con la purga empezada, queda OMITIDA (no se toca nada: el detalle
--   original ya fue archivado o no esta completo).
--   @silencioso = 1: sin conjunto de resultados.
-- Devuelve 1 fila: mes, resultado ('OK' | 'OMITIDA'), filas_detalle, filas_resumen, duracion_ms, mensaje,
--   filas_ancha, filas_nodo, filas_extra, filas_estados, filas_mediciones (las 5 tablas que archiva/purga el cierre).
-- [S2] filas_detalle = suma de LecturasInversor5min + LecturasInversorExtra + LecturasNodo5min + EstadoRegistros +
--   Mediciones (con equipo) del mes: es lo que debe sumar ArchivosMensuales.filas de los archivos DATOS_5MIN.
-- [S2] filas_resumen = filas de ResumenMedicionHora del mes.
-- [S3] (V031, dec. 111) ResumenMensualLinea: kwh_ceros y ceros_distintos solo de equipos tipo CERO (dec. 48; los motores de
--      tramo tambien ocupan puntos de las cajas). El kWh de cada equipo (CERO, tramo, tipo nuevo) esta en ResumenMensualEquipo.
-- [S2] El kWh sale de energia_wh (suma de las ventanas); los contadores del inversor, del maximo del mes (solo suben).
-- [S2] Un CERO sin motor conocido en la toma toma la primera funcion de su tipo (p. ej. BOMBA); paros, ordenes, horas-hombre y
--   repuestos van en la fila principal del CERO (menor funcion y mayor marcha) porque no pertenecen a una toma.
-- Parametros (fn_vx_parametro al cierre del mes): ANOMALIA_IDX_UMBRAL, RSSI_DEBIL_DBM, GRAFICA_VARIABLES.
-- Re-ejecutable. Requiere V016, V017–V028.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_compilacion_mensual
    @mes        DATE,
    @silencioso BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @mes IS NULL
        THROW 50400, N'Indica el mes a compilar.', 1;
    SET @mes = DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1);
    DECLARE @sig DATE = DATEADD(MONTH, 1, @mes);
    DECLARE @hoy_mes DATE = DATEFROMPARTS(YEAR(SYSUTCDATETIME()), MONTH(SYSUTCDATETIME()), 1);
    IF @mes >= @hoy_mes
        THROW 50400, N'El mes en curso (o uno futuro) no se puede compilar todavia.', 1;

    DECLARE @inicio DATETIME2(3) = SYSUTCDATETIME();
    DECLARE @res VARCHAR(10) = 'OK', @msg NVARCHAR(400) = NULL;
    DECLARE @n_med BIGINT = 0, @n_anc BIGINT = 0, @n_ext BIGINT = 0, @n_nod BIGINT = 0, @n_est BIGINT = 0;
    DECLARE @detalle BIGINT = 0, @resumen INT = 0;

    BEGIN TRY
        IF EXISTS (SELECT 1 FROM dbo.CompilacionesMensuales
                   WHERE mes = @mes AND (estado IN ('ARCHIVADO', 'PURGADO') OR purga_iniciada_utc IS NOT NULL))
        BEGIN
            SET @res = 'OMITIDA';
            SET @msg = N'El mes ya se archivo o purgo: no se vuelve a compilar.';
        END
        ELSE
        BEGIN
            SELECT @n_med = COUNT_BIG(*) FROM dbo.Mediciones m WITH (INDEX (IX_Mediciones_Equipo_Tiempo))
            WHERE m.event_time >= @mes AND m.event_time < @sig AND m.equipo_id IS NOT NULL;
            SELECT @n_anc = COUNT_BIG(*) FROM dbo.LecturasInversor5min WHERE instante >= @mes AND instante < @sig;
            SELECT @n_ext = COUNT_BIG(*) FROM dbo.LecturasInversorExtra WHERE instante >= @mes AND instante < @sig;
            SELECT @n_nod = COUNT_BIG(*) FROM dbo.LecturasNodo5min WHERE instante >= @mes AND instante < @sig;
            SELECT @n_est = COUNT_BIG(*) FROM dbo.EstadoRegistros WHERE event_time >= @mes AND event_time < @sig;
            SET @detalle = @n_med + @n_anc + @n_ext + @n_nod + @n_est;

            IF @detalle = 0
            BEGIN
                SET @res = 'OMITIDA';
                SET @msg = N'El mes no tiene detalle de 5 minutos ni mediciones.';
            END
            ELSE
            BEGIN
                -- Parametros vigentes al cierre del mes (nunca constantes fijas)
                DECLARE @fin_mes DATETIME2(3) = DATEADD(SECOND, -1, CAST(@sig AS DATETIME2(3)));
                DECLARE @umbral_anom_m INT = CAST(ROUND(TRY_CAST(dbo.fn_vx_parametro('ANOMALIA_IDX_UMBRAL', 'GLOBAL', NULL, @fin_mes) AS DECIMAL(9, 3)) * 1000, 0) AS INT);
                DECLARE @rssi_debil SMALLINT = TRY_CAST(dbo.fn_vx_parametro('RSSI_DEBIL_DBM', 'GLOBAL', NULL, @fin_mes) AS SMALLINT);
                DECLARE @vars_grafica NVARCHAR(500) = dbo.fn_vx_parametro('GRAFICA_VARIABLES', 'GLOBAL', NULL, @fin_mes);
                IF @umbral_anom_m IS NULL THROW 50400, N'Falta el parametro ANOMALIA_IDX_UMBRAL.', 1;
                IF @rssi_debil IS NULL THROW 50400, N'Falta el parametro RSSI_DEBIL_DBM.', 1;
                IF @vars_grafica IS NULL THROW 50400, N'Falta el parametro GRAFICA_VARIABLES.', 1;

                -- Foto de parametros (todos los vigentes al final del mes) y su huella
                DECLARE @json NVARCHAR(MAX) = (SELECT p.clave, p.ambito, p.ambito_id, p.valor
                                               FROM dbo.ParametrosHistorial p
                                               WHERE p.vigente_desde <= @fin_mes AND (p.vigente_hasta IS NULL OR p.vigente_hasta > @fin_mes)
                                               ORDER BY p.clave, p.ambito, p.ambito_id
                                               FOR JSON PATH);
                IF @json IS NULL SET @json = N'[]';
                DECLARE @hash VARBINARY(32) = HASHBYTES('SHA2_256', @json);

                -- ---- Agregados de la tabla ancha (una sola pasada por conjuntos) ----
                CREATE TABLE #base (toma_num SMALLINT NOT NULL, equipo_num SMALLINT NULL, inversor_num SMALLINT NOT NULL,
                                    seg_marcha INT NOT NULL, arranques INT NOT NULL, wh BIGINT NULL, ventanas INT NOT NULL,
                                    kwh_cont INT NULL, horas_cont INT NULL, bus_min SMALLINT NULL, temp_max SMALLINT NULL,
                                    anom_max SMALLINT NULL, puntos_anom INT NOT NULL);
                INSERT INTO #base (toma_num, equipo_num, inversor_num, seg_marcha, arranques, wh, ventanas, kwh_cont, horas_cont,
                                   bus_min, temp_max, anom_max, puntos_anom)
                SELECT l.toma_num, l.equipo_num, MAX(l.inversor_num), SUM(CAST(l.seg_marcha AS INT)), SUM(CAST(l.arranques AS INT)),
                       SUM(CAST(l.energia_wh AS BIGINT)), COUNT(*), MAX(l.kwh_contador_dkwh), MAX(l.horas_oper_contador),
                       MIN(l.bus_dc_min_v), MAX(l.temp_motor_max_dc), MAX(l.anomalia_idx_m),
                       SUM(CASE WHEN l.anomalia_idx_m >= @umbral_anom_m THEN 1 ELSE 0 END)
                FROM dbo.LecturasInversor5min l
                WHERE l.instante >= @mes AND l.instante < @sig
                GROUP BY l.toma_num, l.equipo_num;

                -- Parejas (toma, CERO) con su funcion de motor y su linea (la de la caja de la toma)
                CREATE TABLE #par (toma_num SMALLINT NOT NULL, equipo_num SMALLINT NOT NULL, funcion_motor_id SMALLINT NULL, linea_id UNIQUEIDENTIFIER NULL);
                INSERT INTO #par (toma_num, equipo_num)
                SELECT toma_num, equipo_num FROM #base WHERE equipo_num IS NOT NULL
                UNION
                SELECT toma_num, equipo_num FROM dbo.EventosInversor
                WHERE instante >= @mes AND instante < @sig AND equipo_num IS NOT NULL;

                -- Sesiones huerfanas del mes: el CERO es el de la sesion o el que ocupaba la toma al iniciar
                CREATE TABLE #huer (toma_num SMALLINT NOT NULL, equipo_num SMALLINT NULL);
                INSERT INTO #huer (toma_num, equipo_num)
                SELECT s.toma_num,
                       COALESCE(s.equipo_num, (SELECT TOP (1) e.equipo_num
                                               FROM dbo.TomaInversorHistorial h
                                               JOIN dbo.Tomas t  ON t.toma_id = h.toma_id
                                               JOIN dbo.Equipos e ON e.equipo_id = h.equipo_id
                                               WHERE t.toma_num = s.toma_num AND h.equipo_id IS NOT NULL
                                                 AND h.desde <= s.inicio AND (h.hasta IS NULL OR h.hasta > s.inicio)
                                               ORDER BY h.desde DESC),
                                -- [S2] sin historial de la toma: el unico CERO que dio lecturas en esa toma durante el mes
                                (SELECT MAX(b.equipo_num) FROM #base b WHERE b.toma_num = s.toma_num AND b.equipo_num IS NOT NULL
                                 HAVING COUNT(DISTINCT b.equipo_num) = 1))
                FROM dbo.SesionesMarcha s
                WHERE s.estado = 'HUERFANA' AND s.inicio >= @mes AND s.inicio < @sig;
                DELETE FROM #huer WHERE equipo_num IS NULL;
                INSERT INTO #par (toma_num, equipo_num)
                SELECT DISTINCT h.toma_num, h.equipo_num FROM #huer h
                WHERE NOT EXISTS (SELECT 1 FROM #par p WHERE p.toma_num = h.toma_num AND p.equipo_num = h.equipo_num);

                UPDATE p SET
                    linea_id = (SELECT TOP (1) cj.linea_id FROM dbo.Tomas t JOIN dbo.CajasInversores cj ON cj.caja_id = t.caja_id WHERE t.toma_num = p.toma_num),
                    funcion_motor_id = COALESCE(
                        (SELECT TOP (1) m.funcion_motor_id
                         FROM dbo.TomaInversorHistorial h
                         JOIN dbo.Tomas t   ON t.toma_id = h.toma_id AND t.toma_num = p.toma_num
                         JOIN dbo.Equipos e ON e.equipo_id = h.equipo_id AND e.equipo_num = p.equipo_num
                         JOIN dbo.Motores m ON m.motor_id = h.motor_id
                         WHERE h.desde < @sig AND (h.hasta IS NULL OR h.hasta >= @mes)
                         ORDER BY h.desde DESC),
                        (SELECT MIN(f.funcion_motor_id) FROM dbo.Equipos e JOIN dbo.FuncionesMotor f ON f.tipo_equipo_id = e.tipo_equipo_num AND f.activo = 1
                         WHERE e.equipo_num = p.equipo_num))
                FROM #par p;
                DELETE FROM #par WHERE funcion_motor_id IS NULL;   -- CERO sin ninguna funcion de motor conocida: no se puede resumir

                -- ---- Acumulador por CERO, funcion y linea ----
                CREATE TABLE #eq (equipo_num SMALLINT NOT NULL, funcion_motor_id SMALLINT NOT NULL, linea_id UNIQUEIDENTIFIER NULL,
                                  ventanas INT NOT NULL DEFAULT 0, seg_marcha INT NOT NULL DEFAULT 0, arranques INT NOT NULL DEFAULT 0,
                                  wh BIGINT NULL, horas_cont INT NULL, kwh_cont INT NULL,
                                  paros INT NOT NULL DEFAULT 0, min_pl INT NOT NULL DEFAULT 0, min_np INT NOT NULL DEFAULT 0,
                                  ordenes INT NOT NULL DEFAULT 0, horas_hombre DECIMAL(8, 2) NOT NULL DEFAULT 0, repuestos DECIMAL(9, 2) NOT NULL DEFAULT 0,
                                  temp_max SMALLINT NULL, anom_max SMALLINT NULL, puntos_anom INT NOT NULL DEFAULT 0,
                                  cambios_frec INT NOT NULL DEFAULT 0, huerfanas INT NOT NULL DEFAULT 0, principal BIT NOT NULL DEFAULT 0);
                CREATE UNIQUE INDEX UX_eq ON #eq (equipo_num, funcion_motor_id, linea_id);
                INSERT INTO #eq (equipo_num, funcion_motor_id, linea_id, ventanas, seg_marcha, arranques, wh, horas_cont, kwh_cont, temp_max, anom_max, puntos_anom)
                SELECT p.equipo_num, p.funcion_motor_id, p.linea_id, ISNULL(SUM(b.ventanas), 0), ISNULL(SUM(b.seg_marcha), 0), ISNULL(SUM(b.arranques), 0),
                       SUM(b.wh), MAX(b.horas_cont), MAX(b.kwh_cont), MAX(b.temp_max), MAX(b.anom_max), ISNULL(SUM(b.puntos_anom), 0)
                FROM #par p
                LEFT JOIN #base b ON b.toma_num = p.toma_num AND b.equipo_num = p.equipo_num
                GROUP BY p.equipo_num, p.funcion_motor_id, p.linea_id;

                -- Cambios de frecuencia (eventos permanentes) y sesiones huerfanas por CERO
                UPDATE q SET cambios_frec = x.n
                FROM #eq q
                JOIN (SELECT p.equipo_num, p.funcion_motor_id, p.linea_id, COUNT(*) AS n
                      FROM dbo.EventosInversor ev
                      JOIN #par p ON p.toma_num = ev.toma_num AND p.equipo_num = ev.equipo_num
                      WHERE ev.tipo = 'CAMBIO_FRECUENCIA' AND ev.instante >= @mes AND ev.instante < @sig
                      GROUP BY p.equipo_num, p.funcion_motor_id, p.linea_id) x
                  ON x.equipo_num = q.equipo_num AND x.funcion_motor_id = q.funcion_motor_id AND ISNULL(x.linea_id, CAST(0x0 AS UNIQUEIDENTIFIER)) = ISNULL(q.linea_id, CAST(0x0 AS UNIQUEIDENTIFIER));
                UPDATE q SET huerfanas = x.n
                FROM #eq q
                JOIN (SELECT p.equipo_num, p.funcion_motor_id, p.linea_id, COUNT(*) AS n
                      FROM #huer h JOIN #par p ON p.toma_num = h.toma_num AND p.equipo_num = h.equipo_num
                      GROUP BY p.equipo_num, p.funcion_motor_id, p.linea_id) x
                  ON x.equipo_num = q.equipo_num AND x.funcion_motor_id = q.funcion_motor_id AND ISNULL(x.linea_id, CAST(0x0 AS UNIQUEIDENTIFIER)) = ISNULL(q.linea_id, CAST(0x0 AS UNIQUEIDENTIFIER));

                -- Paros, ordenes, horas-hombre y repuestos por CERO (no pertenecen a una toma)
                CREATE TABLE #xe (equipo_num SMALLINT NOT NULL PRIMARY KEY, paros INT NOT NULL DEFAULT 0, min_pl INT NOT NULL DEFAULT 0, min_np INT NOT NULL DEFAULT 0,
                                  ordenes INT NOT NULL DEFAULT 0, horas_hombre DECIMAL(8, 2) NOT NULL DEFAULT 0, repuestos DECIMAL(9, 2) NOT NULL DEFAULT 0);
                INSERT INTO #xe (equipo_num, paros, min_pl, min_np)
                SELECT e.equipo_num, COUNT(*),
                       SUM(CASE WHEN ISNULL(c.planificado, 0) = 1 THEN DATEDIFF(MINUTE, GREATEST(p.inicio, @mes), LEAST(ISNULL(p.fin, @sig), @sig)) ELSE 0 END),
                       SUM(CASE WHEN ISNULL(c.planificado, 0) = 0 THEN DATEDIFF(MINUTE, GREATEST(p.inicio, @mes), LEAST(ISNULL(p.fin, @sig), @sig)) ELSE 0 END)
                FROM dbo.Paros p
                JOIN dbo.Equipos e ON e.equipo_id = p.equipo_id
                LEFT JOIN dbo.CausasParo c ON c.causa_id = p.causa_id
                WHERE p.inicio >= @mes AND p.inicio < @sig AND p.estado <> 'DESCARTADO'
                GROUP BY e.equipo_num;
                MERGE #xe AS d
                USING (SELECT e.equipo_num, COUNT(*) AS ordenes, SUM(x.hh) AS hh, SUM(x.rep) AS rep
                       FROM dbo.IntervencionesMantenimiento i
                       JOIN dbo.Equipos e ON e.equipo_id = i.equipo_id
                       CROSS APPLY (SELECT ISNULL((SELECT SUM(ip.horas) FROM dbo.IntervencionPersonal ip WHERE ip.intervencion_id = i.intervencion_id), 0) AS hh,
                                           ISNULL((SELECT SUM(ir.cantidad) FROM dbo.IntervencionRepuestos ir WHERE ir.intervencion_id = i.intervencion_id), 0) AS rep) x
                       WHERE i.fecha_inicio >= @mes AND i.fecha_inicio < @sig AND i.estado <> 'ANULADA'
                       GROUP BY e.equipo_num) s
                ON d.equipo_num = s.equipo_num
                WHEN MATCHED THEN UPDATE SET ordenes = s.ordenes, horas_hombre = s.hh, repuestos = s.rep
                WHEN NOT MATCHED THEN INSERT (equipo_num, ordenes, horas_hombre, repuestos) VALUES (s.equipo_num, s.ordenes, s.hh, s.rep);

                -- CERO con paros u ordenes y sin lecturas: fila en cero con su primera funcion y su linea actual
                INSERT INTO #eq (equipo_num, funcion_motor_id, linea_id)
                SELECT x.equipo_num,
                       COALESCE((SELECT MIN(h.funcion_motor_id) FROM dbo.EquipoMotorHistorial h
                                 WHERE h.equipo_id = e.equipo_id AND h.fecha_inicio < @sig AND (h.fecha_fin IS NULL OR h.fecha_fin >= @mes)),
                                (SELECT MIN(f.funcion_motor_id) FROM dbo.FuncionesMotor f WHERE f.tipo_equipo_id = e.tipo_equipo_num AND f.activo = 1)),
                       e.linea_id
                FROM #xe x
                JOIN dbo.Equipos e ON e.equipo_num = x.equipo_num
                WHERE NOT EXISTS (SELECT 1 FROM #eq q WHERE q.equipo_num = x.equipo_num)
                  AND COALESCE((SELECT MIN(h.funcion_motor_id) FROM dbo.EquipoMotorHistorial h
                                WHERE h.equipo_id = e.equipo_id AND h.fecha_inicio < @sig AND (h.fecha_fin IS NULL OR h.fecha_fin >= @mes)),
                               (SELECT MIN(f.funcion_motor_id) FROM dbo.FuncionesMotor f WHERE f.tipo_equipo_id = e.tipo_equipo_num AND f.activo = 1)) IS NOT NULL;

                -- Fila principal de cada CERO: la de menor funcion y, a igual funcion, la de mayor marcha
                UPDATE q SET principal = 1
                FROM #eq q
                JOIN (SELECT equipo_num, funcion_motor_id, linea_id,
                             rn = ROW_NUMBER() OVER (PARTITION BY equipo_num ORDER BY funcion_motor_id, seg_marcha DESC, linea_id)
                      FROM #eq) r
                  ON r.equipo_num = q.equipo_num AND r.funcion_motor_id = q.funcion_motor_id
                 AND ISNULL(r.linea_id, CAST(0x0 AS UNIQUEIDENTIFIER)) = ISNULL(q.linea_id, CAST(0x0 AS UNIQUEIDENTIFIER))
                WHERE r.rn = 1;
                UPDATE q SET paros = x.paros, min_pl = x.min_pl, min_np = x.min_np, ordenes = x.ordenes, horas_hombre = x.horas_hombre, repuestos = x.repuestos
                FROM #eq q JOIN #xe x ON x.equipo_num = q.equipo_num
                WHERE q.principal = 1;

                -- Minutos de paro que detienen la linea (todos los alcances) y minutos activa, por linea
                CREATE TABLE #lin (linea_id UNIQUEIDENTIFIER NOT NULL PRIMARY KEY, min_activa INT NOT NULL, min_np INT NOT NULL DEFAULT 0);
                INSERT INTO #lin (linea_id, min_activa)
                SELECT l.linea_id,
                       DATEDIFF(MINUTE, @mes, @sig) - ISNULL((SELECT SUM(DATEDIFF(MINUTE, GREATEST(c.desde, @mes), LEAST(ISNULL(c.hasta, @sig), @sig)))
                                                              FROM dbo.CalendarioLineas c
                                                              WHERE c.linea_id = l.linea_id AND c.estado = 'APAGADA_PROGRAMA'
                                                                AND c.desde < @sig AND ISNULL(c.hasta, @sig) > @mes), 0)
                FROM dbo.Lineas l
                WHERE l.activo = 1 OR EXISTS (SELECT 1 FROM #eq q WHERE q.linea_id = l.linea_id);
                UPDATE ln SET min_np = x.m
                FROM #lin ln
                JOIN (SELECT COALESCE(p.linea_id, e.linea_id, cj.linea_id, tc.linea_id, tr.linea_id) AS linea_id,
                             SUM(CASE WHEN ISNULL(c.planificado, 0) = 0
                                      THEN DATEDIFF(MINUTE, GREATEST(p.inicio, @mes), LEAST(ISNULL(p.fin, @sig), @sig)) ELSE 0 END) AS m
                      FROM dbo.Paros p
                      LEFT JOIN dbo.Equipos e ON e.equipo_id = p.equipo_id
                      LEFT JOIN dbo.CajasInversores cj ON cj.caja_id = p.caja_id
                      LEFT JOIN dbo.Tomas t ON t.toma_id = p.toma_id
                      LEFT JOIN dbo.CajasInversores tc ON tc.caja_id = t.caja_id
                      LEFT JOIN dbo.TramosLinea tr ON tr.tramo_id = p.tramo_id
                      LEFT JOIN dbo.CausasParo c ON c.causa_id = p.causa_id
                      WHERE p.detiene_linea = 1 AND p.estado <> 'DESCARTADO' AND p.inicio < @sig AND ISNULL(p.fin, @sig) > @mes
                      GROUP BY COALESCE(p.linea_id, e.linea_id, cj.linea_id, tc.linea_id, tr.linea_id)) x
                  ON x.linea_id = ln.linea_id;

                BEGIN TRANSACTION;

                -- ---- Escritura del mes (borra y reescribe: idempotente) ----
                DELETE FROM dbo.ResumenMensualEquipo WHERE mes = @mes;
                DELETE FROM dbo.ResumenMensualToma   WHERE mes = @mes;
                DELETE FROM dbo.ResumenMensualLinea  WHERE mes = @mes;
                DELETE FROM dbo.ResumenMensualNodo   WHERE mes = @mes;

                INSERT INTO dbo.ResumenMensualEquipo (mes, equipo_num, funcion_motor_id, linea_id, seg_marcha, arranques, kwh, horas_contador_ultimo,
                       kwh_contador_ultimo_dkwh, paros, min_paro_planificado, min_paro_no_planificado, ordenes, horas_hombre, repuestos_cant,
                       temp_max_dc, anomalia_max_m, puntos_anomalos, cambios_frecuencia, sesiones_huerfanas)
                SELECT @mes, q.equipo_num, q.funcion_motor_id, q.linea_id, q.seg_marcha, q.arranques,
                       CASE WHEN q.wh IS NULL THEN NULL ELSE CAST(q.wh / 1000.0 AS DECIMAL(12, 3)) END,
                       q.horas_cont, q.kwh_cont, q.paros, q.min_pl, q.min_np, CAST(q.ordenes AS SMALLINT), q.horas_hombre, q.repuestos,
                       q.temp_max, q.anom_max, q.puntos_anom, q.cambios_frec, CAST(q.huerfanas AS SMALLINT)
                FROM #eq q;

                INSERT INTO dbo.ResumenMensualToma (mes, toma_num, inversor_num, seg_marcha, arranques, kwh, kwh_contador_ultimo_dkwh,
                       horas_contador_ultimo, fallas, alarmas, bus_dc_min_v)
                SELECT @mes, b.toma_num, MAX(b.inversor_num), SUM(b.seg_marcha), SUM(b.arranques),
                       CASE WHEN SUM(b.wh) IS NULL THEN NULL ELSE CAST(SUM(b.wh) / 1000.0 AS DECIMAL(12, 3)) END,
                       MAX(b.kwh_cont), MAX(b.horas_cont),
                       CAST(ISNULL((SELECT COUNT(*) FROM dbo.EventosInversor ev WHERE ev.toma_num = b.toma_num AND ev.tipo = 'FALLA'
                                    AND ev.instante >= @mes AND ev.instante < @sig), 0) AS SMALLINT),
                       CAST(ISNULL((SELECT COUNT(*) FROM dbo.EventosInversor ev WHERE ev.toma_num = b.toma_num AND ev.tipo = 'ALARMA'
                                    AND ev.instante >= @mes AND ev.instante < @sig), 0) AS SMALLINT),
                       MIN(b.bus_min)
                FROM #base b
                GROUP BY b.toma_num;

                INSERT INTO dbo.ResumenMensualNodo (mes, nodo_num, rssi_prom_dbm, rssi_min_dbm, ventanas_rssi_bajo, seg_sin_red, reconexiones,
                       reinicios, modbus_errores, ventanas_recibidas, ventanas_esperadas)
                SELECT @mes, n.nodo_num, CAST(ROUND(AVG(CAST(l.rssi_prom_dbm AS FLOAT)), 0) AS SMALLINT), MIN(l.rssi_min_dbm),
                       SUM(CASE WHEN l.rssi_prom_dbm < @rssi_debil THEN 1 ELSE 0 END),
                       SUM(CAST(l.seg_sin_red AS INT)), SUM(CAST(l.reconexiones AS INT)), CAST(COUNT(l.causa_reinicio) AS SMALLINT),
                       SUM(CAST(l.modbus_errores AS INT)), COUNT(*),
                       GREATEST(COUNT(*),
                                DATEDIFF(MINUTE, CASE WHEN n.fecha_instalacion > @mes THEN CAST(n.fecha_instalacion AS DATETIME2(0)) ELSE CAST(@mes AS DATETIME2(0)) END, @sig)
                                / n.intervalo_envio_min)
                FROM dbo.LecturasNodo5min l
                JOIN dbo.Nodos n ON n.nodo_num = l.nodo_num
                WHERE l.instante >= @mes AND l.instante < @sig
                GROUP BY n.nodo_num, n.fecha_instalacion, n.intervalo_envio_min;

                INSERT INTO dbo.ResumenMensualLinea (mes, linea_id, min_activa, kwh_ceros, kwh_medidor, min_paro_no_planificado,
                       m2_primera, m2_segunda, m2_tercera, m2_rotura, kwh_por_m2, ceros_distintos)
                SELECT @mes, ln.linea_id, ln.min_activa,
                       (SELECT CASE WHEN SUM(q.wh) IS NULL THEN NULL ELSE CAST(SUM(q.wh) / 1000.0 AS DECIMAL(12, 3)) END
                        FROM #eq q JOIN dbo.Equipos e ON e.equipo_num = q.equipo_num
                        JOIN dbo.TiposEquipo te ON te.tipo_equipo_num = e.tipo_equipo_num AND te.codigo = 'CERO'
                        WHERE q.linea_id = ln.linea_id),
                       -- kWh de los medidores de la linea, prorrateados por dias del periodo que caen en el mes
                       (SELECT CAST(SUM(lm.kwh * 1.0 * DATEDIFF(DAY, GREATEST(lm.periodo_desde, @mes), LEAST(lm.periodo_hasta, @sig))
                                        / NULLIF(DATEDIFF(DAY, lm.periodo_desde, lm.periodo_hasta), 0)) AS DECIMAL(12, 1))
                        FROM dbo.MedidoresEnergia me
                        JOIN dbo.LecturasMedidorEnergia lm ON lm.medidor_id = me.medidor_id
                        WHERE me.alcance = 'LINEA' AND me.linea_id = ln.linea_id AND lm.periodo_desde < @sig AND lm.periodo_hasta > @mes),
                       ln.min_np,
                       ep.m2_primera, ep.m2_segunda, ep.m2_tercera, ep.m2_rotura,
                       CAST(ep.kwh / NULLIF(ep.m2_total, 0) AS DECIMAL(9, 4)),
                       CAST((SELECT COUNT(DISTINCT q.equipo_num)
                             FROM #eq q JOIN dbo.Equipos e ON e.equipo_num = q.equipo_num
                             JOIN dbo.TiposEquipo te ON te.tipo_equipo_num = e.tipo_equipo_num AND te.codigo = 'CERO'
                             WHERE q.linea_id = ln.linea_id AND q.ventanas > 0) AS SMALLINT)
                FROM #lin ln
                OUTER APPLY (SELECT SUM(v.m2_primera) AS m2_primera, SUM(v.m2_segunda) AS m2_segunda, SUM(v.m2_tercera) AS m2_tercera,
                                    SUM(v.m2_rotura) AS m2_rotura, SUM(v.kwh) AS kwh,
                                    SUM(v.m2_primera + v.m2_segunda + ISNULL(v.m2_tercera, 0)) AS m2_total
                             FROM dbo.vw_EnergiaProductoLinea v WHERE v.linea_id = ln.linea_id AND v.mes = @mes) ep;

                -- ---- ResumenMedicionHora: paso intermedio de la grafica (Mediciones del piloto + variables de la tabla ancha) ----
                DELETE FROM dbo.ResumenMedicionHora WHERE hora >= @mes AND hora < @sig;

                INSERT INTO dbo.ResumenMedicionHora (equipo_id, variable_id, hora, minimo, promedio, maximo, muestras)
                SELECT m.equipo_id, m.variable_id,
                       DATEADD(HOUR, DATEDIFF(HOUR, CAST('2000-01-01' AS DATETIME2(0)), m.event_time), CAST('2000-01-01' AS DATETIME2(0))),
                       MIN(m.valor), CAST(AVG(m.valor) AS DECIMAL(18, 6)), MAX(m.valor), COUNT(*)
                FROM dbo.Mediciones m WITH (INDEX (IX_Mediciones_Equipo_Tiempo))
                WHERE m.event_time >= @mes AND m.event_time < @sig AND m.equipo_id IS NOT NULL
                GROUP BY m.equipo_id, m.variable_id,
                         DATEADD(HOUR, DATEDIFF(HOUR, CAST('2000-01-01' AS DATETIME2(0)), m.event_time), CAST('2000-01-01' AS DATETIME2(0)))
                OPTION (MAXDOP 1);

                DECLARE @gv TABLE (n INT IDENTITY(1, 1), variable_id UNIQUEIDENTIFIER, columna SYSNAME, escala DECIMAL(18, 6));
                INSERT INTO @gv (variable_id, columna, escala)
                SELECT v.variable_id, v.columna_lectura, v.escala
                FROM STRING_SPLIT(@vars_grafica, ',') s
                JOIN dbo.Variables v ON v.codigo = LTRIM(RTRIM(s.value)) AND v.estado <> 'DESHABILITADA' AND v.columna_lectura IS NOT NULL
                WHERE EXISTS (SELECT 1 FROM sys.columns c WHERE c.object_id = OBJECT_ID('dbo.LecturasInversor5min') AND c.name = v.columna_lectura);
                DECLARE @i INT = 1, @maxi INT = (SELECT COUNT(*) FROM @gv), @vid UNIQUEIDENTIFIER, @esc DECIMAL(18, 6), @sqlh NVARCHAR(MAX);
                WHILE @i <= @maxi
                BEGIN
                    SELECT @vid = variable_id, @esc = escala,
                           @sqlh = N'INSERT INTO dbo.ResumenMedicionHora (equipo_id, variable_id, hora, minimo, promedio, maximo, muestras)
                                     SELECT a.equipo_id, @vid, a.hora, a.mn, a.pr, a.mx, a.n
                                     FROM (SELECT e.equipo_id,
                                                  DATEADD(HOUR, DATEDIFF(HOUR, CAST(''2000-01-01'' AS DATETIME2(0)), l.instante), CAST(''2000-01-01'' AS DATETIME2(0))) AS hora,
                                                  CAST(MIN(l.' + QUOTENAME(columna) + N') * @esc AS DECIMAL(18, 6)) AS mn,
                                                  CAST(AVG(CAST(l.' + QUOTENAME(columna) + N' AS DECIMAL(18, 6))) * @esc AS DECIMAL(18, 6)) AS pr,
                                                  CAST(MAX(l.' + QUOTENAME(columna) + N') * @esc AS DECIMAL(18, 6)) AS mx, COUNT(*) AS n
                                           FROM dbo.LecturasInversor5min l
                                           JOIN dbo.Equipos e ON e.equipo_num = l.equipo_num
                                           WHERE l.instante >= @mes AND l.instante < @sig AND l.equipo_num IS NOT NULL AND l.' + QUOTENAME(columna) + N' IS NOT NULL
                                           GROUP BY e.equipo_id, DATEADD(HOUR, DATEDIFF(HOUR, CAST(''2000-01-01'' AS DATETIME2(0)), l.instante), CAST(''2000-01-01'' AS DATETIME2(0)))) a
                                     WHERE NOT EXISTS (SELECT 1 FROM dbo.ResumenMedicionHora r WHERE r.equipo_id = a.equipo_id AND r.variable_id = @vid AND r.hora = a.hora)'
                    FROM @gv WHERE n = @i;
                    EXEC sys.sp_executesql @sqlh, N'@mes DATE, @sig DATE, @vid UNIQUEIDENTIFIER, @esc DECIMAL(18, 6)', @mes = @mes, @sig = @sig, @vid = @vid, @esc = @esc;
                    SET @i += 1;
                END
                SELECT @resumen = COUNT(*) FROM dbo.ResumenMedicionHora WHERE hora >= @mes AND hora < @sig;

                IF EXISTS (SELECT 1 FROM dbo.CompilacionesMensuales WHERE mes = @mes)
                    UPDATE dbo.CompilacionesMensuales
                    SET estado = 'COMPILADO', filas_detalle = @detalle, filas_resumen = @resumen, compilado_utc = SYSUTCDATETIME(),
                        parametros_json = @json, parametros_hash = @hash, filas_ancha = @n_anc, filas_nodo = @n_nod
                    WHERE mes = @mes;
                ELSE
                    INSERT INTO dbo.CompilacionesMensuales (mes, estado, filas_detalle, filas_resumen, parametros_json, parametros_hash, filas_ancha, filas_nodo)
                    VALUES (@mes, 'COMPILADO', @detalle, @resumen, @json, @hash, @n_anc, @n_nod);

                COMMIT TRANSACTION;
                SET @msg = CONCAT(N'Compilado: ', @detalle, N' filas de detalle (ancha ', @n_anc, N', nodo ', @n_nod, N'), ',
                                  (SELECT COUNT(*) FROM #eq), N' filas por CERO, ', @resumen, N' filas por hora.');
            END
        END
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        DECLARE @err NVARCHAR(400) = LEFT(ERROR_MESSAGE(), 400);
        INSERT INTO dbo.EjecucionesMantenimiento (tipo, inicio_utc, fin_utc, filas, resultado, mensaje)
        VALUES ('COMPILAR', @inicio, SYSUTCDATETIME(), 0, 'ERROR', LEFT(CONCAT(CONVERT(CHAR(7), @mes, 126), N': ', @err), 400));
        THROW;
    END CATCH

    DECLARE @fin DATETIME2(3) = SYSUTCDATETIME();
    DECLARE @msg2 NVARCHAR(400) = LEFT(CONCAT(CONVERT(CHAR(7), @mes, 126), N': ', @msg), 400);
    INSERT INTO dbo.EjecucionesMantenimiento (tipo, inicio_utc, fin_utc, filas, resultado, mensaje)
    VALUES ('COMPILAR', @inicio, @fin, @resumen, @res, @msg2);

    IF @silencioso = 0
        SELECT @mes AS mes, @res AS resultado, @detalle AS filas_detalle, @resumen AS filas_resumen,
               DATEDIFF(MILLISECOND, @inicio, @fin) AS duracion_ms, @msg AS mensaje,
               @n_anc AS filas_ancha, @n_nod AS filas_nodo, @n_ext AS filas_extra, @n_est AS filas_estados, @n_med AS filas_mediciones;
END
GO
