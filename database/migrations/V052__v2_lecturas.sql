:on error exit
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO
-- ============================================================
-- V052__v2_lecturas.sql   (F07, esquema nuevo de 66 tablas, grupo Lecturas: 4 tablas en el esquema v2)
-- ESCRITA, SIN APLICAR. Ejecutar solo en VERTEX_V2:
--   sqlcmd -S localhost -E -d VERTEX_V2 -I -i V052__v2_lecturas.sql
-- Requiere V049 (esquema v2 y v2.MapaLlaves), V050 (v2.Cajas, v2.Inversores) y V051 (v2.Equipos, v2.Sondas,
-- v2.AsignacionesEquipo) aplicadas. La primera linea (:on error exit) es de sqlcmd: si un lote falla, no corre el siguiente
-- (hay 3 etapas separadas por GO y la etapa B no debe correr si la A fallo).
-- NO borra ni altera nada de dbo: copia los datos de las tablas viejas a las nuevas (esquema v2).
--
-- MAPEO VIEJA -> NUEVA
--   PaquetesAdquisicion (16.939) + RegistrosOriginales (16.939) -> v2.Paquetes
--       Relacion comprobada: 1 registro por paquete (RegistrosOriginales.paquete_id -> PaquetesAdquisicion, 16.939 = 16.939,
--       ninguno con 2). payload_comprimido ya trae el crudo comprimido (COMPRESS, DECOMPRESS prueba OK, ~303 MB) y raw_payload esta
--       NULL en todas; contenido_comprimido = COALESCE(payload_comprimido, COMPRESS(raw_payload)). Si un paquete trajera 2 o mas
--       registros la etapa A se detiene (no hay regla de fusion). paquete_id pasa a int NUEVO (orden recibido, packet_id);
--       dispositivo -> caja_num (MapaLlaves 'Dispositivo' = caja_num); packet_id (LOTE-<guid>) -> numero_paquete_esp32 varchar(100)
--       (el ESP32 no manda un numero, manda ese identificador de lote; se conserva tal cual para la deduplicacion);
--       received_time -> recibido_en datetime2(3). NO se migra: provenance (todas SIMULADA), creado_en, record_id (es el instante
--       del RTC, va dentro del contenido), dispositivo_id.
--   LecturasInversor5min (3.999.287) -> v2.LecturasInversor5min   PK (instante, inversor_num)
--       toma_num -> inversor_num via Tomas.toma_id -> MapaLlaves 'Toma' (la toma vieja pasa a ser el inversor nuevo, igual que V051).
--       El inversor_num FISICO de la tabla vieja no se migra (el inversor fisico no existe en el modelo nuevo).
--       equipo_num se conserva (V051 conservo equipo_num). sonda_id es NUEVA: sonda de v2.AsignacionesEquipo asignada al equipo en
--       ese instante: si el equipo tiene una sola sonda vigente, esa; si tiene 2 (CERO doble: bomba funcion_motor_id=1 y agitador
--       =2, cada uno con su inversor y su sonda) se usa la FUNCION DEL MOTOR de la toma en ese instante:
--       toma -> TomaInversorHistorial vigente (si hay varias filas que cubren el instante manda la de desde mas reciente) ->
--       motor_id -> EquipoMotorHistorial.funcion_motor_id -> sonda del mismo equipo y funcion. Todo se prepara antes de los lotes en
--       temporales numericas (#fun: toma_num, ini, fin, funcion).
--       Conexiones con motor_id NULL (hoy 16 conexiones de 8 CEROs en octubre, 950 lecturas) se resuelven por regla general:
--         a) hubo marcha (SUM seg_marcha > 0 en la ventana de las dos tomas): la toma con MAYOR corr_prom_ca medio = BOMBA (1),
--            la otra = AGITADOR (2) (empate o numero de tomas <> 2 = THROW);
--         b) sin marcha (solo llega la sonda; el CERO esta en el banco por preventivo, parado): funcion = la del siguiente tramo
--            de la misma toma con motor (vuelve a su toma tras el preventivo). Hoy 6 CEROs, 704 lecturas.
--       Lo que quede sin resolver o con sonda_id NULL en un equipo con sonda = THROW (etapa B). Las lecturas del caso b pasaran el dia 3
--       al receptor del banco; no hay columna que las marque, se listan con este SELECT de referencia (704 filas):
--         SELECT l.equipo_num, l.inversor_num, h.desde, h.hasta, COUNT(*) AS lecturas
--         FROM dbo.TomaInversorHistorial h JOIN dbo.Tomas t ON t.toma_id = h.toma_id
--         JOIN v2.MapaLlaves m ON m.entidad = N'Toma' AND m.guid_viejo = t.toma_id
--         JOIN v2.LecturasInversor5min l ON l.inversor_num = m.num_nuevo AND l.instante >= h.desde AND l.instante < ISNULL(h.hasta, '9999-12-31')
--         WHERE h.motor_id IS NULL AND h.equipo_id IS NULL
--           AND l.equipo_num IN (SELECT equipo_num FROM v2.AsignacionesEquipo WHERE sonda_id IS NOT NULL GROUP BY equipo_num HAVING COUNT(DISTINCT funcion_motor_id) > 1)
--         GROUP BY l.equipo_num, l.inversor_num, h.desde, h.hasta HAVING SUM(CAST(l.seg_marcha AS int)) = 0;
--       La columna estado de ESQUEMA_67 es estado_bits (no hay otra "estado" en la tabla vieja).
--   LecturasNodo5min (1.857.228) -> v2.LecturasNodo5min   PK (instante, caja_num)
--       nodo_num -> caja_num via Nodos.nodo_id -> MapaLlaves 'Nodo' (num_nuevo = caja_num, comprobado contra v2.Cajas.mac).
--       El nodo 38 (RECEPTOR_BANCO) no es caja y no tiene lecturas.
--   MedidoresEnergia (7) + LecturasMedidorEnergia (105) -> v2.LecturasMedidorEnergia   PK (medidor_codigo, desde, hasta)
--       linea_id -> sistema_id (MapaLlaves 'Sistema'; PLANTA = NULL); periodo_desde/hasta -> desde/hasta. NO se migra planta_id,
--       area_id (todas NULL), activo ni los medidores sin lecturas (MED-L1 y MED-PLANTA no tienen filas): quedan solo en
--       v2.MapaLlaves entidad 'Medidor' (guid NULL, num_nuevo = medidor_id viejo, codigo).
--
-- LLAVES NUEVAS en v2.MapaLlaves: 'Paquete' (guid paquete_id -> num int) y 'Medidor' (guid NULL, codigo = codigo del medidor).
--
-- CARGA (decision): tres etapas separadas por GO.
--   A  (una transaccion) DDL de las 4 tablas, MapaLlaves, medidores. Todas las comprobaciones previas hacen THROW.
--   B  (sin transaccion global) carga por LOTES: paquetes de 2.000 en 2.000 ids y las dos tablas de 5 min por rangos de 10 dias de
--      instante (~17 lotes de ~0,25 M filas). Cada lote tiene su propio BEGIN TRAN y su TRY/CATCH, borra lo que hubiera de ese
--      rango y lo vuelve a insertar (REANUDABLE: si falla, se corrige y se relanza el mismo archivo; los lotes ya completos con el
--      conteo igual se saltan). Un lote que falla detiene todo. Por que lotes: una sola transaccion de 6 M filas con PAGE y la
--      ordenacion por (instante, inversor_num) (el orden de la tabla vieja era por toma) no cabe en los 3 GB de memoria de
--      SQL Server sin desbordar a tempdb, y revertirla costaria mas que repetir un lote. La base esta en recuperacion SIMPLE.
--   C  FK WITH CHECK, UNIQUE de paquetes, IX_LectInv5_toma y conteos finales: filas origen = filas destino + filas excluidas
--      (por tomas/nodos sin traduccion, informadas; hoy 0).
--   Las FK y el UNIQUE se crean DESPUES de cargar (validar una vez es mas barato que fila a fila con 6 M inserciones).
--
-- REGLAS DE INDICES: FK declaradas SIN indice extra (la PK empieza por instante; consultar por inversor/caja usa
--   IX_LectInv5_toma, unico indice extra conservado, con ese nombre y adaptado a (inversor_num, instante), porque
--   sp_vx_huerfanas_reatribuir lo nombra con hint). Tambien IX_LectInv5_equipo (equipo_num, instante) PAGE (decision del usuario: lo usan por nombre
--   R__fn_vx_ubicacion_cero_en y R__sp_vx_huerfanas_reatribuir). NO se crea IX_LectNodo5_recibido (nodo_num, recibido_en).
--   Compresion PAGE en las PK de Paquetes, LecturasInversor5min y LecturasNodo5min y en IX_LectInv5_toma.
--   Columnas de texto sin COLLATE (Latin1_General_CI_AS de la base). Temporales solo con numeros y fechas.
--
-- IDEMPOTENTE: si las 4 tablas existen, la etapa A no hace nada y las etapas B y C solo completan/verifican. Estado parcial = THROW.
-- No inserta en schema_migrations (lo decide A al cerrar el bloque v2). Sin ONLINE=ON.
--
-- REVERSA (en este orden):
--   DROP TABLE v2.LecturasMedidorEnergia; DROP TABLE v2.LecturasNodo5min; DROP TABLE v2.LecturasInversor5min; DROP TABLE v2.Paquetes;
--   DELETE v2.MapaLlaves WHERE entidad IN (N'Paquete', N'Medidor');
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'V052: solo se ejecuta en VERTEX_V2 (base actual: %s).', 16, 1, N'otra');
    SET NOEXEC ON;
END;
GO

CREATE TABLE #det (det nvarchar(400) NULL);
GO

-- Ayudante: si #det trae filas, THROW con cuenta y las primeras 8 (el llamador hace DELETE #det antes de llenarla).
CREATE PROCEDURE #vx052_chk @cod int, @etq nvarchar(200)
AS
BEGIN
    -- Solo variables: la base es Latin1_General_CI_AS y tempdb Modern_Spanish_CI_AS (ver V051).
    SET NOCOUNT ON;
    DECLARE @n int = (SELECT COUNT(*) FROM #det), @m nvarchar(max) = N'', @sep nvarchar(5) = N'; ', @pre nvarchar(10) = N'V052 ',
            @dos nvarchar(5) = N': ', @fil nvarchar(20) = N' fila(s): ', @d nvarchar(400);
    IF @n > 0
    BEGIN
        DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT TOP (8) det FROM #det ORDER BY det;
        OPEN c; FETCH NEXT FROM c INTO @d;
        WHILE @@FETCH_STATUS = 0 BEGIN SET @m = CONCAT(@m, @d, @sep); FETCH NEXT FROM c INTO @d; END;
        CLOSE c; DEALLOCATE c;
        SET @m = LEFT(CONCAT(@pre, @etq, @dos, @n, @fil, @m), 2040);
        THROW @cod, @m, 1;
    END;
END;
GO

-- ====================================================================
-- ETAPA A: comprobaciones, DDL, MapaLlaves y medidores (una transaccion)
-- ====================================================================
DECLARE @ya bit, @n_exist int, @msg nvarchar(2000);

BEGIN TRY
    IF OBJECT_ID(N'v2.MapaLlaves', N'U') IS NULL OR OBJECT_ID(N'v2.Cajas', N'U') IS NULL OR OBJECT_ID(N'v2.Inversores', N'U') IS NULL
       OR OBJECT_ID(N'v2.Equipos', N'U') IS NULL OR OBJECT_ID(N'v2.Sondas', N'U') IS NULL OR OBJECT_ID(N'v2.AsignacionesEquipo', N'U') IS NULL
       OR OBJECT_ID(N'v2.Sistemas', N'U') IS NULL
        THROW 52050, N'V052: falta V049/V050/V051 (MapaLlaves, Cajas, Inversores, Equipos, Sondas, AsignacionesEquipo o Sistemas no existen).', 1;

    DELETE #det;
    INSERT #det
    SELECT CONCAT(x.t, N' no existe en dbo')
    FROM (VALUES (N'PaquetesAdquisicion'), (N'RegistrosOriginales'), (N'LecturasInversor5min'), (N'LecturasNodo5min'),
                 (N'MedidoresEnergia'), (N'LecturasMedidorEnergia'), (N'Tomas'), (N'Nodos'), (N'Dispositivos'), (N'Lineas')) x(t)
    WHERE OBJECT_ID(N'dbo.' + x.t, N'U') IS NULL;
    EXEC #vx052_chk 52051, N'faltan tablas viejas en dbo';

    SELECT @n_exist = COUNT(*) FROM (VALUES (N'Paquetes'), (N'LecturasInversor5min'), (N'LecturasNodo5min'), (N'LecturasMedidorEnergia')) t(n)
    WHERE OBJECT_ID(N'v2.' + n, N'U') IS NOT NULL;
    IF @n_exist NOT IN (0, 4)
        THROW 52052, N'V052: estado parcial (existen algunas de las 4 tablas v2 de Lecturas pero no todas). Revisar a mano.', 1;
    SET @ya = CASE WHEN @n_exist = 4 THEN 1 ELSE 0 END;

    IF @ya = 0
    BEGIN
        -- ---------- Comprobaciones previas sobre los datos viejos (no se corrige nada) ----------
        DELETE #det;
        INSERT #det SELECT CONCAT(N'paquete ', r.paquete_id, N' con ', COUNT(*), N' registros') FROM dbo.RegistrosOriginales r
        GROUP BY r.paquete_id HAVING COUNT(*) > 1;
        EXEC #vx052_chk 52053, N'paquetes con 2 o mas registros: no hay regla de fusion de contenido_comprimido';

        DELETE #det;
        INSERT #det SELECT CONCAT(N'registro ', r.registro_id) FROM dbo.RegistrosOriginales r
        WHERE NOT EXISTS (SELECT 1 FROM dbo.PaquetesAdquisicion p WHERE p.paquete_id = r.paquete_id);
        EXEC #vx052_chk 52054, N'RegistrosOriginales sin paquete';

        DELETE #det;
        INSERT #det SELECT CONCAT(N'paquete ', p.paquete_id, N' dispositivo ', p.dispositivo_id) FROM dbo.PaquetesAdquisicion p
        WHERE NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m JOIN v2.Cajas c ON c.caja_num = m.num_nuevo
                          WHERE m.entidad = N'Dispositivo' AND m.guid_viejo = p.dispositivo_id);
        EXEC #vx052_chk 52055, N'paquetes cuyo dispositivo no tiene caja en MapaLlaves/v2.Cajas';

        DELETE #det;
        INSERT #det SELECT CONCAT(N'caja ', m.num_nuevo, N' packet_id ', p.packet_id) FROM dbo.PaquetesAdquisicion p
        JOIN v2.MapaLlaves m ON m.entidad = N'Dispositivo' AND m.guid_viejo = p.dispositivo_id
        GROUP BY m.num_nuevo, p.packet_id HAVING COUNT(*) > 1;
        EXEC #vx052_chk 52056, N'(caja_num, numero_paquete_esp32) repetido: choca con el UNIQUE de v2.Paquetes';

        DELETE #det;
        INSERT #det SELECT CONCAT(N'medidor ', m.codigo, N' linea sin v2.Sistemas') FROM dbo.MedidoresEnergia m
        WHERE m.alcance = N'LINEA' AND NOT EXISTS (SELECT 1 FROM v2.MapaLlaves s WHERE s.entidad = N'Sistema' AND s.guid_viejo = m.linea_id)
        UNION ALL
        SELECT CONCAT(N'medidor ', m.codigo, N' alcance ', m.alcance, N' con linea_id') FROM dbo.MedidoresEnergia m
        WHERE m.alcance <> N'LINEA' AND m.linea_id IS NOT NULL
        UNION ALL
        SELECT CONCAT(N'medidor ', m.codigo, N' con area_id (no cabe)') FROM dbo.MedidoresEnergia m WHERE m.area_id IS NOT NULL
        UNION ALL
        SELECT CONCAT(N'lectura de medidor_id ', l.medidor_id, N' sin medidor') FROM dbo.LecturasMedidorEnergia l
        WHERE NOT EXISTS (SELECT 1 FROM dbo.MedidoresEnergia m WHERE m.medidor_id = l.medidor_id);
        EXEC #vx052_chk 52057, N'medidores con alcance/linea/area sin traduccion o lecturas huerfanas';

        DELETE #det;
        INSERT #det SELECT CONCAT(N'medidor ', codigo) FROM dbo.MedidoresEnergia GROUP BY codigo HAVING COUNT(*) > 1;
        EXEC #vx052_chk 52058, N'codigo de medidor repetido (v2 usa medidor_codigo como llave)';

        DELETE #det;
        INSERT #det SELECT CONCAT(N'entidad ', entidad, N' ya tiene ', COUNT(*), N' filas') FROM v2.MapaLlaves
        WHERE entidad IN (N'Paquete', N'Medidor') GROUP BY entidad;
        EXEC #vx052_chk 52059, N'MapaLlaves ya trae Paquete/Medidor pero las tablas v2 no existen';

        BEGIN TRAN;

        -- ---------- Tablas (sin FK ni UNIQUE ni IX_LectInv5_toma: se crean en la etapa C tras cargar) ----------
        CREATE TABLE v2.Paquetes (
            paquete_id           int           NOT NULL,
            caja_num             smallint      NOT NULL,
            numero_paquete_esp32 varchar(100)  NOT NULL,
            recibido_en          datetime2(3)  NOT NULL,
            num_registros        int           NOT NULL,
            estado               varchar(20)   NOT NULL,
            contenido_comprimido varbinary(max) NULL,
            CONSTRAINT PK_v2_Paquetes PRIMARY KEY CLUSTERED (paquete_id) WITH (DATA_COMPRESSION = PAGE)
        );
        CREATE TABLE v2.LecturasInversor5min (
            instante              datetime2(0) NOT NULL,
            inversor_num          smallint     NOT NULL,
            sonda_id              smallint     NULL,
            equipo_num            smallint     NULL,
            seg_marcha            smallint     NOT NULL,
            arranques             tinyint      NOT NULL,
            muestras              smallint     NOT NULL,
            estado_bits           tinyint      NOT NULL,
            falla_bits            smallint     NULL,
            frec_ref_chz          smallint     NULL,
            frec_prom_chz         smallint     NULL,
            frec_min_chz          smallint     NULL,
            frec_max_chz          smallint     NULL,
            frec_cambios          tinyint      NOT NULL,
            corr_prom_ca          smallint     NULL,
            corr_min_ca           smallint     NULL,
            corr_max_ca           smallint     NULL,
            corr_desv_ca          smallint     NULL,
            corr_pico_arranque_ca smallint     NULL,
            volt_sal_prom_dv      smallint     NULL,
            bus_dc_prom_v         smallint     NULL,
            bus_dc_min_v          smallint     NULL,
            pot_prom_w            smallint     NULL,
            pot_max_w             smallint     NULL,
            par_prom_dpct         smallint     NULL,
            sobrecarga_max_dpct   smallint     NULL,
            energia_wh            smallint     NULL,
            kwh_contador_dkwh     int          NULL,
            horas_oper_contador   int          NULL,
            horas_vent_contador   int          NULL,
            arranques_contador    int          NULL,
            t_disipador_max_c     tinyint      NULL,
            falla_codigo          smallint     NULL,
            alarma_codigo         smallint     NULL,
            temp_motor_prom_dc    smallint     NULL,
            temp_motor_max_dc     smallint     NULL,
            anomalia_idx_m        smallint     NULL,
            atraso_min            smallint     NOT NULL,
            calidad               tinyint      NOT NULL,
            origen                tinyint      NOT NULL,
            CONSTRAINT PK_v2_LectInv5 PRIMARY KEY CLUSTERED (instante, inversor_num) WITH (DATA_COMPRESSION = PAGE),
            CONSTRAINT CK_v2_LectInv5_seg    CHECK (seg_marcha >= 0 AND seg_marcha <= 300),
            CONSTRAINT CK_v2_LectInv5_5min   CHECK (DATEPART(SECOND, instante) = 0 AND DATEPART(MINUTE, instante) % 5 = 0),
            CONSTRAINT CK_v2_LectInv5_origen CHECK (origen IN (1, 2))
        );
        CREATE TABLE v2.LecturasNodo5min (
            instante         datetime2(0) NOT NULL,
            caja_num         smallint     NOT NULL,
            recibido_en      datetime2(0) NOT NULL,
            rssi_prom_dbm    smallint     NULL,
            rssi_min_dbm     smallint     NULL,
            bssid            binary(6)    NULL,
            canal            tinyint      NULL,
            reconexiones     tinyint      NOT NULL,
            seg_sin_red      smallint     NOT NULL,
            causa_reinicio   tinyint      NULL,
            uptime_s         int          NOT NULL,
            cola             smallint     NOT NULL,
            modbus_errores   smallint     NOT NULL,
            latencia_ms      smallint     NULL,
            heap_libre_kb    smallint     NULL,
            t_nodo_c         tinyint      NULL,
            v_alim_mv        smallint     NULL,
            origen           tinyint      NOT NULL,
            bateria_pct      tinyint      NULL,
            CONSTRAINT PK_v2_LectNodo5 PRIMARY KEY CLUSTERED (instante, caja_num) WITH (DATA_COMPRESSION = PAGE),
            CONSTRAINT CK_v2_LectNodo5_rssi   CHECK (rssi_prom_dbm IS NULL OR (rssi_prom_dbm >= -120 AND rssi_prom_dbm <= 0)),
            CONSTRAINT CK_v2_LectNodo5_origen CHECK (origen IN (1, 2)),
            CONSTRAINT CK_v2_LectNodo5_bat    CHECK (bateria_pct >= 0 AND bateria_pct <= 100)
        );
        CREATE TABLE v2.LecturasMedidorEnergia (
            medidor_codigo varchar(20)    NOT NULL,
            alcance        varchar(6)     NOT NULL,
            sistema_id     smallint       NULL,
            desde          date           NOT NULL,
            hasta          date           NOT NULL,
            kwh            decimal(12,1)  NOT NULL,
            fuente         varchar(10)    NOT NULL,
            registrado_por uniqueidentifier NOT NULL,
            CONSTRAINT PK_v2_LectMedidor PRIMARY KEY (medidor_codigo, desde, hasta),
            CONSTRAINT CK_v2_LectMedidor_kwh     CHECK (kwh >= 0),
            CONSTRAINT CK_v2_LectMedidor_fuente  CHECK (fuente IN (N'MINADO', N'FACTURA', N'CONTADOR')),
            CONSTRAINT CK_v2_LectMedidor_periodo CHECK (hasta > desde),
            CONSTRAINT CK_v2_LectMedidor_alcance CHECK ((alcance = N'LINEA' AND sistema_id IS NOT NULL) OR (alcance <> N'LINEA' AND sistema_id IS NULL))
        );

        -- ---------- MapaLlaves: Paquete (guid -> int) y Medidor ----------
        INSERT v2.MapaLlaves (entidad, guid_viejo, num_nuevo, tabla_vieja, codigo)
        SELECT N'Paquete', p.paquete_id, ROW_NUMBER() OVER (ORDER BY p.received_time, p.packet_id, p.paquete_id), N'PaquetesAdquisicion', NULL
        FROM dbo.PaquetesAdquisicion p;

        INSERT v2.MapaLlaves (entidad, guid_viejo, num_nuevo, tabla_vieja, codigo)
        SELECT N'Medidor', NULL, m.medidor_id, N'MedidoresEnergia', m.codigo FROM dbo.MedidoresEnergia m;

        -- ---------- Medidores (105 filas, una sola vez) ----------
        INSERT v2.LecturasMedidorEnergia (medidor_codigo, alcance, sistema_id, desde, hasta, kwh, fuente, registrado_por)
        SELECT m.codigo, m.alcance, s.num_nuevo, l.periodo_desde, l.periodo_hasta, l.kwh, l.fuente, l.registrado_por
        FROM dbo.LecturasMedidorEnergia l
        JOIN dbo.MedidoresEnergia m ON m.medidor_id = l.medidor_id
        LEFT JOIN v2.MapaLlaves s ON s.entidad = N'Sistema' AND s.guid_viejo = m.linea_id;

        DELETE #det;
        INSERT #det
        SELECT CONCAT(x.t, N': viejo=', x.v, N' nuevo=', x.n)
        FROM (VALUES
            (N'LecturasMedidorEnergia', (SELECT COUNT(*) FROM dbo.LecturasMedidorEnergia), (SELECT COUNT(*) FROM v2.LecturasMedidorEnergia)),
            (N'MapaLlaves Paquete',     (SELECT COUNT(*) FROM dbo.PaquetesAdquisicion),    (SELECT COUNT(*) FROM v2.MapaLlaves WHERE entidad = N'Paquete')),
            (N'MapaLlaves Medidor',     (SELECT COUNT(*) FROM dbo.MedidoresEnergia),       (SELECT COUNT(*) FROM v2.MapaLlaves WHERE entidad = N'Medidor'))
        ) x(t, v, n) WHERE x.v <> x.n;
        EXEC #vx052_chk 52060, N'conteos de medidores/MapaLlaves distintos';

        COMMIT;
        RAISERROR(N'V052 etapa A OK: 4 tablas creadas, 105 lecturas de medidor, MapaLlaves Paquete/Medidor.', 0, 1) WITH NOWAIT;
    END
    ELSE
        RAISERROR(N'V052 etapa A: las 4 tablas ya existen, se salta.', 0, 1) WITH NOWAIT;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    THROW;
END CATCH;
GO

-- ====================================================================
-- ETAPA B: carga por lotes (cada lote con su transaccion y su TRY/CATCH; reanudable)
-- ====================================================================
DECLARE @a datetime2(0), @b datetime2(0), @pa int, @pb int, @ex int, @ya_n int, @rc int, @msg nvarchar(2000), @err nvarchar(2000);
DECLARE @tot_inv int, @map_inv int, @tot_nodo int, @map_nodo int, @desc_inv int, @desc_nodo int, @n_lotes int, @i int, @sin_sonda int, @n_banco int;
DECLARE @permitir_filas_de_tomas_excluidas bit = 0;   -- 0 = THROW si hay lecturas de tomas/nodos sin traduccion; 1 = se excluyen y se informan

IF OBJECT_ID(N'v2.Paquetes', N'U') IS NULL OR OBJECT_ID(N'v2.LecturasInversor5min', N'U') IS NULL OR OBJECT_ID(N'v2.LecturasNodo5min', N'U') IS NULL
    THROW 52061, N'V052: la etapa B necesita las tablas de la etapa A (no existen).', 1;

-- Traducciones (solo numeros)
SELECT t.toma_num, m.num_nuevo AS inversor_num INTO #mTom
FROM dbo.Tomas t JOIN v2.MapaLlaves m ON m.entidad = N'Toma' AND m.guid_viejo = t.toma_id;
SELECT n.nodo_num, m.num_nuevo AS caja_num INTO #mNodo
FROM dbo.Nodos n JOIN v2.MapaLlaves m ON m.entidad = N'Nodo' AND m.guid_viejo = n.nodo_id;
CREATE UNIQUE CLUSTERED INDEX ix_mTom ON #mTom (toma_num);
CREATE UNIQUE CLUSTERED INDEX ix_mNodo ON #mNodo (nodo_num);

DELETE #det;
INSERT #det SELECT CONCAT(N'inversor_num ', inversor_num, N' desde ', COUNT(*), N' tomas') FROM #mTom GROUP BY inversor_num HAVING COUNT(*) > 1
UNION ALL SELECT CONCAT(N'caja_num ', caja_num, N' desde ', COUNT(*), N' nodos') FROM #mNodo GROUP BY caja_num HAVING COUNT(*) > 1;
EXEC #vx052_chk 52062, N'dos tomas (o dos nodos) caen en el mismo inversor_num (caja_num): la PK nueva duplicaria filas';

DELETE #det;
INSERT #det SELECT CONCAT(N'inversor_num ', t.inversor_num, N' no esta en v2.Inversores') FROM #mTom t
WHERE NOT EXISTS (SELECT 1 FROM v2.Inversores i WHERE i.inversor_num = t.inversor_num)
UNION ALL SELECT CONCAT(N'caja_num ', n.caja_num, N' no esta en v2.Cajas') FROM #mNodo n
WHERE NOT EXISTS (SELECT 1 FROM v2.Cajas c WHERE c.caja_num = n.caja_num);
EXEC #vx052_chk 52063, N'llaves traducidas que no existen en v2';

-- Filas sin traduccion: toma/nodo inexistente en dbo = error; toma/nodo existente pero excluido (sin MapaLlaves) = informada
SELECT @tot_inv = COUNT(*) FROM dbo.LecturasInversor5min;
SELECT @map_inv = COUNT(*) FROM dbo.LecturasInversor5min l JOIN #mTom t ON t.toma_num = l.toma_num;
SELECT @tot_nodo = COUNT(*) FROM dbo.LecturasNodo5min;
SELECT @map_nodo = COUNT(*) FROM dbo.LecturasNodo5min l JOIN #mNodo n ON n.nodo_num = l.nodo_num;
SET @desc_inv = @tot_inv - @map_inv;
SET @desc_nodo = @tot_nodo - @map_nodo;

DELETE #det;
INSERT #det SELECT CONCAT(N'toma_num ', l.toma_num, N' (', COUNT(*), N' lecturas) no existe en dbo.Tomas') FROM dbo.LecturasInversor5min l
WHERE NOT EXISTS (SELECT 1 FROM dbo.Tomas t WHERE t.toma_num = l.toma_num) GROUP BY l.toma_num
UNION ALL SELECT CONCAT(N'nodo_num ', l.nodo_num, N' (', COUNT(*), N' lecturas) no existe en dbo.Nodos') FROM dbo.LecturasNodo5min l
WHERE NOT EXISTS (SELECT 1 FROM dbo.Nodos n WHERE n.nodo_num = l.nodo_num) GROUP BY l.nodo_num;
EXEC #vx052_chk 52064, N'lecturas con toma/nodo que ni existe en dbo (no es toma vacia excluida)';

IF (@desc_inv > 0 OR @desc_nodo > 0) AND @permitir_filas_de_tomas_excluidas = 0
BEGIN
    DELETE #det;
    INSERT #det SELECT CONCAT(N'toma_num ', l.toma_num, N': ', COUNT(*), N' lecturas') FROM dbo.LecturasInversor5min l
    WHERE NOT EXISTS (SELECT 1 FROM #mTom t WHERE t.toma_num = l.toma_num) GROUP BY l.toma_num
    UNION ALL SELECT CONCAT(N'nodo_num ', l.nodo_num, N': ', COUNT(*), N' lecturas') FROM dbo.LecturasNodo5min l
    WHERE NOT EXISTS (SELECT 1 FROM #mNodo n WHERE n.nodo_num = l.nodo_num) GROUP BY l.nodo_num;
    EXEC #vx052_chk 52065, N'lecturas de tomas/nodos excluidos sin traduccion (A decide: @permitir_filas_de_tomas_excluidas = 1 las excluye e informa)';
END;

-- Sondas vigentes por equipo (para sonda_id: solo si es unica)
SELECT a.equipo_num, a.sonda_id, a.funcion_motor_id, a.desde, a.hasta INTO #sonda FROM v2.AsignacionesEquipo a WHERE a.sonda_id IS NOT NULL;
CREATE CLUSTERED INDEX ix_sonda ON #sonda (equipo_num, desde);

-- Funcion del motor por toma e instante (segmentos entre cambios del historial; solo numeros y fechas)
DELETE #det;
INSERT #det SELECT CONCAT(N'motor_id ', m.motor_id, N' con ', COUNT(DISTINCT m.funcion_motor_id), N' funciones') FROM dbo.EquipoMotorHistorial m
GROUP BY m.motor_id, m.equipo_id HAVING COUNT(DISTINCT m.funcion_motor_id) > 1
UNION ALL SELECT CONCAT(N'EquipoMotorHistorial ', m.historial_id, N' cerrado (fecha_fin): la funcion cambiaria en el tiempo') FROM dbo.EquipoMotorHistorial m WHERE m.fecha_fin IS NOT NULL;
EXEC #vx052_chk 52076, N'EquipoMotorHistorial con funcion ambigua o cambiante (la regla de sonda por funcion no la contempla)';

SELECT DISTINCT t.toma_num, x.t INTO #bp FROM dbo.TomaInversorHistorial h JOIN dbo.Tomas t ON t.toma_id = h.toma_id
CROSS APPLY (VALUES (h.desde), (h.hasta)) x(t) WHERE x.t IS NOT NULL;
INSERT #bp SELECT toma_num, CAST('2000-01-01' AS datetime2(7)) FROM dbo.Tomas;
SELECT toma_num, t AS ini, ISNULL(LEAD(t) OVER (PARTITION BY toma_num ORDER BY t), CAST('9999-12-31' AS datetime2(7))) AS fin INTO #seg FROM #bp;
SELECT s.toma_num, s.ini, s.fin, f.funcion INTO #fun FROM #seg s
OUTER APPLY (SELECT TOP (1) h.motor_id, h.equipo_id FROM dbo.TomaInversorHistorial h JOIN dbo.Tomas t ON t.toma_id = h.toma_id
             WHERE t.toma_num = s.toma_num AND h.desde <= s.ini AND (h.hasta IS NULL OR s.ini < h.hasta) ORDER BY h.desde DESC) h
OUTER APPLY (SELECT TOP (1) m.funcion_motor_id AS funcion FROM dbo.EquipoMotorHistorial m WHERE m.motor_id = h.motor_id AND m.equipo_id = h.equipo_id) f;
CREATE UNIQUE CLUSTERED INDEX ix_fun ON #fun (toma_num, ini);

-- Conexiones sin motor en equipos de 2 funciones (CERO doble): regla a/b
SELECT equipo_num INTO #eq2 FROM #sonda GROUP BY equipo_num HAVING COUNT(DISTINCT funcion_motor_id) > 1;
SELECT f.toma_num, f.ini, f.fin, l.equipo_num, COUNT(*) AS n, SUM(CAST(l.seg_marcha AS int)) AS marcha,
       AVG(CAST(l.corr_prom_ca AS float)) AS corr, CAST(NULL AS smallint) AS funcion
INTO #pend
FROM #fun f JOIN dbo.LecturasInversor5min l ON l.toma_num = f.toma_num AND l.instante >= f.ini AND l.instante < f.fin
WHERE f.funcion IS NULL AND l.equipo_num IN (SELECT equipo_num FROM #eq2)
GROUP BY f.toma_num, f.ini, f.fin, l.equipo_num;

-- a) con marcha en la ventana del par: mayor corriente media = bomba (1), menor = agitador (2)
UPDATE p SET funcion = CASE WHEN p.corr > o.corr THEN 1 ELSE 2 END
FROM #pend p
JOIN (SELECT equipo_num, ini, fin, SUM(marcha) AS marcha, COUNT(*) AS tomas FROM #pend GROUP BY equipo_num, ini, fin) g
     ON g.equipo_num = p.equipo_num AND g.ini = p.ini AND g.fin = p.fin AND g.tomas = 2 AND g.marcha > 0
JOIN #pend o ON o.equipo_num = p.equipo_num AND o.ini = p.ini AND o.fin = p.fin AND o.toma_num <> p.toma_num
WHERE p.corr IS NOT NULL AND o.corr IS NOT NULL AND p.corr <> o.corr;
-- b) sin marcha: la funcion del siguiente tramo de la misma toma que tenga motor
UPDATE p SET funcion = (SELECT TOP (1) f2.funcion FROM #fun f2 WHERE f2.toma_num = p.toma_num AND f2.ini >= p.fin AND f2.funcion IS NOT NULL ORDER BY f2.ini)
FROM #pend p
JOIN (SELECT equipo_num, ini, fin, SUM(marcha) AS marcha FROM #pend GROUP BY equipo_num, ini, fin) g
     ON g.equipo_num = p.equipo_num AND g.ini = p.ini AND g.fin = p.fin AND g.marcha = 0;
SELECT @n_banco = ISNULL(SUM(p.n), 0) FROM #pend p
JOIN (SELECT equipo_num, ini, fin, SUM(marcha) AS marcha FROM #pend GROUP BY equipo_num, ini, fin) g
     ON g.equipo_num = p.equipo_num AND g.ini = p.ini AND g.fin = p.fin AND g.marcha = 0;

DELETE #det;
INSERT #det SELECT CONCAT(N'equipo ', equipo_num, N' toma ', toma_num, N' ', CONVERT(varchar(16), ini, 120), N' a ', CONVERT(varchar(16), fin, 120), N' (', n, N' lecturas)')
FROM #pend WHERE funcion IS NULL;
EXEC #vx052_chk 52077, N'conexiones sin motor que la regla a/b no resuelve (empate de corriente, par distinto de 2 tomas o sin tramo siguiente)';
UPDATE f SET funcion = p.funcion FROM #fun f JOIN #pend p ON p.toma_num = f.toma_num AND p.ini = f.ini;

-- ---------- Paquetes: lotes de 2.000 ids ----------
SELECT @pa = 1, @pb = ISNULL(MAX(num_nuevo), 0) FROM v2.MapaLlaves WHERE entidad = N'Paquete';
WHILE @pa <= @pb
BEGIN
    BEGIN TRY
        SELECT @ex = COUNT(*) FROM v2.MapaLlaves WHERE entidad = N'Paquete' AND num_nuevo BETWEEN @pa AND @pa + 1999;
        SELECT @ya_n = COUNT(*) FROM v2.Paquetes WHERE paquete_id BETWEEN @pa AND @pa + 1999;
        IF @ya_n <> @ex
        BEGIN
            BEGIN TRAN;
            DELETE v2.Paquetes WHERE paquete_id BETWEEN @pa AND @pa + 1999;
            INSERT v2.Paquetes (paquete_id, caja_num, numero_paquete_esp32, recibido_en, num_registros, estado, contenido_comprimido)
            SELECT mp.num_nuevo, mc.num_nuevo, p.packet_id, p.received_time, p.num_registros, p.estado,
                   COALESCE(r.payload_comprimido, COMPRESS(r.raw_payload))
            FROM dbo.PaquetesAdquisicion p
            JOIN v2.MapaLlaves mp ON mp.entidad = N'Paquete' AND mp.guid_viejo = p.paquete_id
            JOIN v2.MapaLlaves mc ON mc.entidad = N'Dispositivo' AND mc.guid_viejo = p.dispositivo_id
            LEFT JOIN dbo.RegistrosOriginales r ON r.paquete_id = p.paquete_id
            WHERE mp.num_nuevo BETWEEN @pa AND @pa + 1999;
            SET @rc = @@ROWCOUNT;
            IF @rc <> @ex THROW 52066, N'V052: lote de paquetes con menos filas que el origen.', 1;
            COMMIT;
        END;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        SET @err = CONCAT(N'V052 lote de paquetes ', @pa, N'..', @pa + 1999, N': ', ERROR_MESSAGE());
        THROW 52067, @err, 1;
    END CATCH;
    SET @pa = @pa + 2000;
END;
RAISERROR(N'V052 etapa B: Paquetes cargados.', 0, 1) WITH NOWAIT;

-- ---------- Lotes de instante (10 dias) para las dos tablas de 5 min ----------
SELECT @a = CAST(CAST(MIN(instante) AS date) AS datetime2(0)), @b = DATEADD(DAY, 1, CAST(CAST(MAX(instante) AS date) AS datetime2(0)))
FROM (SELECT MIN(instante) AS instante FROM dbo.LecturasInversor5min UNION ALL SELECT MIN(instante) FROM dbo.LecturasNodo5min
      UNION ALL SELECT MAX(instante) FROM dbo.LecturasInversor5min UNION ALL SELECT MAX(instante) FROM dbo.LecturasNodo5min) z;
IF @a IS NULL THROW 52068, N'V052: no hay lecturas de 5 min en el origen.', 1;

CREATE TABLE #lote (n int NOT NULL PRIMARY KEY, ini datetime2(0) NOT NULL, fin datetime2(0) NOT NULL);
;WITH k AS (SELECT 0 AS i UNION ALL SELECT i + 1 FROM k WHERE DATEADD(DAY, (i + 1) * 10, @a) < @b)
INSERT #lote SELECT i + 1, DATEADD(DAY, i * 10, @a), CASE WHEN DATEADD(DAY, (i + 1) * 10, @a) > @b THEN @b ELSE DATEADD(DAY, (i + 1) * 10, @a) END
FROM k OPTION (MAXRECURSION 1000);
SELECT @n_lotes = COUNT(*) FROM #lote;

SET @i = 1;
WHILE @i <= @n_lotes
BEGIN
    SELECT @a = ini, @b = fin FROM #lote WHERE n = @i;

    -- LecturasInversor5min
    BEGIN TRY
        SELECT @ex = COUNT(*) FROM dbo.LecturasInversor5min l JOIN #mTom t ON t.toma_num = l.toma_num WHERE l.instante >= @a AND l.instante < @b;
        SELECT @ya_n = COUNT(*) FROM v2.LecturasInversor5min WHERE instante >= @a AND instante < @b;
        IF @ya_n <> @ex
        BEGIN
            BEGIN TRAN;
            DELETE v2.LecturasInversor5min WHERE instante >= @a AND instante < @b;
            INSERT v2.LecturasInversor5min (instante, inversor_num, sonda_id, equipo_num, seg_marcha, arranques, muestras, estado_bits, falla_bits,
                frec_ref_chz, frec_prom_chz, frec_min_chz, frec_max_chz, frec_cambios, corr_prom_ca, corr_min_ca, corr_max_ca, corr_desv_ca,
                corr_pico_arranque_ca, volt_sal_prom_dv, bus_dc_prom_v, bus_dc_min_v, pot_prom_w, pot_max_w, par_prom_dpct, sobrecarga_max_dpct,
                energia_wh, kwh_contador_dkwh, horas_oper_contador, horas_vent_contador, arranques_contador, t_disipador_max_c, falla_codigo,
                alarma_codigo, temp_motor_prom_dc, temp_motor_max_dc, anomalia_idx_m, atraso_min, calidad, origen)
            SELECT l.instante, t.inversor_num, s.sonda_id, l.equipo_num, l.seg_marcha, l.arranques, l.muestras, l.estado_bits, l.falla_bits,
                l.frec_ref_chz, l.frec_prom_chz, l.frec_min_chz, l.frec_max_chz, l.frec_cambios, l.corr_prom_ca, l.corr_min_ca, l.corr_max_ca, l.corr_desv_ca,
                l.corr_pico_arranque_ca, l.volt_sal_prom_dv, l.bus_dc_prom_v, l.bus_dc_min_v, l.pot_prom_w, l.pot_max_w, l.par_prom_dpct, l.sobrecarga_max_dpct,
                l.energia_wh, l.kwh_contador_dkwh, l.horas_oper_contador, l.horas_vent_contador, l.arranques_contador, l.t_disipador_max_c, l.falla_codigo,
                l.alarma_codigo, l.temp_motor_prom_dc, l.temp_motor_max_dc, l.anomalia_idx_m, l.atraso_min, l.calidad, l.origen
            FROM dbo.LecturasInversor5min l
            JOIN #mTom t ON t.toma_num = l.toma_num
            OUTER APPLY (SELECT TOP (1) f.funcion FROM #fun f WHERE f.toma_num = l.toma_num AND f.ini <= l.instante AND l.instante < f.fin) fu
            OUTER APPLY (SELECT CASE WHEN COUNT(*) = 1 THEN MIN(x.sonda_id)
                                     WHEN SUM(x.es) = 1 THEN MIN(CASE WHEN x.es = 1 THEN x.sonda_id END) END AS sonda_id
                         FROM (SELECT a.sonda_id, CASE WHEN a.funcion_motor_id = fu.funcion THEN 1 ELSE 0 END AS es
                               FROM #sonda a
                               WHERE a.equipo_num = l.equipo_num AND a.desde <= l.instante AND (a.hasta IS NULL OR l.instante < a.hasta)) x) s
            WHERE l.instante >= @a AND l.instante < @b;
            SET @rc = @@ROWCOUNT;
            IF @rc <> @ex THROW 52069, N'V052: lote de LecturasInversor5min con filas distintas del origen.', 1;
            COMMIT;
        END;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        SET @err = CONCAT(N'V052 lote inversor ', CONVERT(varchar(19), @a, 120), N' a ', CONVERT(varchar(19), @b, 120), N': ', ERROR_MESSAGE());
        THROW 52070, @err, 1;
    END CATCH;

    -- LecturasNodo5min
    BEGIN TRY
        SELECT @ex = COUNT(*) FROM dbo.LecturasNodo5min l JOIN #mNodo n ON n.nodo_num = l.nodo_num WHERE l.instante >= @a AND l.instante < @b;
        SELECT @ya_n = COUNT(*) FROM v2.LecturasNodo5min WHERE instante >= @a AND instante < @b;
        IF @ya_n <> @ex
        BEGIN
            BEGIN TRAN;
            DELETE v2.LecturasNodo5min WHERE instante >= @a AND instante < @b;
            INSERT v2.LecturasNodo5min (instante, caja_num, recibido_en, rssi_prom_dbm, rssi_min_dbm, bssid, canal, reconexiones, seg_sin_red,
                causa_reinicio, uptime_s, cola, modbus_errores, latencia_ms, heap_libre_kb, t_nodo_c, v_alim_mv, origen, bateria_pct)
            SELECT l.instante, n.caja_num, l.recibido_en, l.rssi_prom_dbm, l.rssi_min_dbm, l.bssid, l.canal, l.reconexiones, l.seg_sin_red,
                l.causa_reinicio, l.uptime_s, l.cola, l.modbus_errores, l.latencia_ms, l.heap_libre_kb, l.t_nodo_c, l.v_alim_mv, l.origen, l.bateria_pct
            FROM dbo.LecturasNodo5min l
            JOIN #mNodo n ON n.nodo_num = l.nodo_num
            WHERE l.instante >= @a AND l.instante < @b;
            SET @rc = @@ROWCOUNT;
            IF @rc <> @ex THROW 52071, N'V052: lote de LecturasNodo5min con filas distintas del origen.', 1;
            COMMIT;
        END;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        SET @err = CONCAT(N'V052 lote nodo ', CONVERT(varchar(19), @a, 120), N' a ', CONVERT(varchar(19), @b, 120), N': ', ERROR_MESSAGE());
        THROW 52072, @err, 1;
    END CATCH;

    SET @msg = CONCAT(N'V052 etapa B: lote ', @i, N' de ', @n_lotes, N' (', CONVERT(varchar(10), @a, 120), N' a ', CONVERT(varchar(10), @b, 120), N') listo.');
    RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;
    SET @i = @i + 1;
END;

SELECT @sin_sonda = COUNT(*) FROM v2.LecturasInversor5min WHERE equipo_num IS NOT NULL AND sonda_id IS NULL;
IF @sin_sonda > 0
BEGIN
    DELETE #det;
    INSERT #det SELECT TOP (8) CONCAT(N'equipo ', equipo_num, N': ', COUNT(*), N' lecturas ', CONVERT(varchar(16), MIN(instante), 120), N' a ', CONVERT(varchar(16), MAX(instante), 120))
    FROM v2.LecturasInversor5min WHERE equipo_num IS NOT NULL AND sonda_id IS NULL GROUP BY equipo_num;
    EXEC #vx052_chk 52078, N'lecturas con equipo y sonda_id NULL (no se aceptan)';
END;
SET @msg = CONCAT(N'V052 etapa B OK. Excluidas por toma sin traduccion: inversor ', @desc_inv, N', nodo ', @desc_nodo,
                  N'. Lecturas con equipo y sonda_id NULL: ', @sin_sonda, N'. Lecturas del caso b (CERO en banco por preventivo, pasan al receptor el dia 3): ', @n_banco, N' (esperadas 704).');
RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;
GO

-- ====================================================================
-- ETAPA C: FK WITH CHECK, UNIQUE, IX_LectInv5_toma y conteos finales
-- ====================================================================
DECLARE @msg nvarchar(2000), @tot_inv int, @map_inv int, @tot_nodo int, @map_nodo int;

BEGIN TRY
    IF OBJECT_ID(N'v2.Paquetes', N'U') IS NULL OR OBJECT_ID(N'v2.LecturasInversor5min', N'U') IS NULL
        THROW 52073, N'V052: la etapa C necesita las tablas de las etapas A y B.', 1;

    -- Huerfanos antes de cada FK
    DELETE #det;
    INSERT #det SELECT CONCAT(N'paquete ', p.paquete_id, N' caja ', p.caja_num) FROM v2.Paquetes p WHERE NOT EXISTS (SELECT 1 FROM v2.Cajas c WHERE c.caja_num = p.caja_num)
    UNION ALL SELECT TOP (8) CONCAT(N'nodo ', l.caja_num) FROM v2.LecturasNodo5min l WHERE NOT EXISTS (SELECT 1 FROM v2.Cajas c WHERE c.caja_num = l.caja_num)
    UNION ALL SELECT TOP (8) CONCAT(N'inversor ', l.inversor_num) FROM v2.LecturasInversor5min l WHERE NOT EXISTS (SELECT 1 FROM v2.Inversores i WHERE i.inversor_num = l.inversor_num)
    UNION ALL SELECT TOP (8) CONCAT(N'equipo ', l.equipo_num) FROM v2.LecturasInversor5min l WHERE l.equipo_num IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Equipos e WHERE e.equipo_num = l.equipo_num)
    UNION ALL SELECT TOP (8) CONCAT(N'sonda ', l.sonda_id) FROM v2.LecturasInversor5min l WHERE l.sonda_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Sondas s WHERE s.sonda_id = l.sonda_id)
    UNION ALL SELECT CONCAT(N'medidor ', l.medidor_codigo, N' sistema ', l.sistema_id) FROM v2.LecturasMedidorEnergia l WHERE l.sistema_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Sistemas s WHERE s.sistema_id = l.sistema_id);
    EXEC #vx052_chk 52074, N'huerfanos antes de las FK de lecturas';

    DELETE #det;
    INSERT #det SELECT CONCAT(N'caja ', caja_num, N' paquete ', numero_paquete_esp32) FROM v2.Paquetes GROUP BY caja_num, numero_paquete_esp32 HAVING COUNT(*) > 1;
    EXEC #vx052_chk 52075, N'duplicados antes del UNIQUE de Paquetes';

    IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_v2_Paquetes_caja')
        ALTER TABLE v2.Paquetes WITH CHECK ADD CONSTRAINT FK_v2_Paquetes_caja FOREIGN KEY (caja_num) REFERENCES v2.Cajas (caja_num);
    IF NOT EXISTS (SELECT 1 FROM sys.key_constraints WHERE name = N'UQ_v2_Paquetes_caja_numero')
        ALTER TABLE v2.Paquetes ADD CONSTRAINT UQ_v2_Paquetes_caja_numero UNIQUE (caja_num, numero_paquete_esp32);
    IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_v2_LectInv5_inversor')
        ALTER TABLE v2.LecturasInversor5min WITH CHECK ADD CONSTRAINT FK_v2_LectInv5_inversor FOREIGN KEY (inversor_num) REFERENCES v2.Inversores (inversor_num);
    IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_v2_LectInv5_equipo')
        ALTER TABLE v2.LecturasInversor5min WITH CHECK ADD CONSTRAINT FK_v2_LectInv5_equipo FOREIGN KEY (equipo_num) REFERENCES v2.Equipos (equipo_num);
    IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_v2_LectInv5_sonda')
        ALTER TABLE v2.LecturasInversor5min WITH CHECK ADD CONSTRAINT FK_v2_LectInv5_sonda FOREIGN KEY (sonda_id) REFERENCES v2.Sondas (sonda_id);
    IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_v2_LectNodo5_caja')
        ALTER TABLE v2.LecturasNodo5min WITH CHECK ADD CONSTRAINT FK_v2_LectNodo5_caja FOREIGN KEY (caja_num) REFERENCES v2.Cajas (caja_num);
    IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_v2_LectMedidor_sistema')
        ALTER TABLE v2.LecturasMedidorEnergia WITH CHECK ADD CONSTRAINT FK_v2_LectMedidor_sistema FOREIGN KEY (sistema_id) REFERENCES v2.Sistemas (sistema_id);

    -- Unico indice extra conservado: nombre fijo porque sp_vx_huerfanas_reatribuir lo usa con hint
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'v2.LecturasInversor5min') AND name = N'IX_LectInv5_toma')
        CREATE NONCLUSTERED INDEX IX_LectInv5_toma ON v2.LecturasInversor5min (inversor_num, instante) WITH (DATA_COMPRESSION = PAGE);

    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'v2.LecturasInversor5min') AND name = N'IX_LectInv5_equipo')
        CREATE NONCLUSTERED INDEX IX_LectInv5_equipo ON v2.LecturasInversor5min (equipo_num, instante) WITH (DATA_COMPRESSION = PAGE);

    -- Verificacion: origen = destino + excluidas (excluidas = filas de tomas/nodos sin traduccion, informadas)
    SELECT @tot_inv = COUNT(*) FROM dbo.LecturasInversor5min;
    SELECT @map_inv = COUNT(*) FROM dbo.LecturasInversor5min l JOIN dbo.Tomas t ON t.toma_num = l.toma_num
        JOIN v2.MapaLlaves m ON m.entidad = N'Toma' AND m.guid_viejo = t.toma_id;
    SELECT @tot_nodo = COUNT(*) FROM dbo.LecturasNodo5min;
    SELECT @map_nodo = COUNT(*) FROM dbo.LecturasNodo5min l JOIN dbo.Nodos n ON n.nodo_num = l.nodo_num
        JOIN v2.MapaLlaves m ON m.entidad = N'Nodo' AND m.guid_viejo = n.nodo_id;

    DELETE #det;
    INSERT #det
    SELECT CONCAT(x.t, N': origen-excluidas=', x.v, N' destino=', x.n)
    FROM (VALUES
        (N'Paquetes (PaquetesAdquisicion)',   (SELECT COUNT(*) FROM dbo.PaquetesAdquisicion), (SELECT COUNT(*) FROM v2.Paquetes)),
        (N'Paquetes con contenido',           (SELECT COUNT(*) FROM dbo.RegistrosOriginales WHERE payload_comprimido IS NOT NULL OR raw_payload IS NOT NULL),
                                              (SELECT COUNT(*) FROM v2.Paquetes WHERE contenido_comprimido IS NOT NULL)),
        (N'LecturasInversor5min',             @map_inv,  (SELECT COUNT(*) FROM v2.LecturasInversor5min)),
        (N'LecturasNodo5min',                 @map_nodo, (SELECT COUNT(*) FROM v2.LecturasNodo5min)),
        (N'LecturasMedidorEnergia',           (SELECT COUNT(*) FROM dbo.LecturasMedidorEnergia), (SELECT COUNT(*) FROM v2.LecturasMedidorEnergia)),
        (N'inversor sin equipo distinto',     (SELECT COUNT(*) FROM dbo.LecturasInversor5min l JOIN dbo.Tomas t ON t.toma_num = l.toma_num
                                               JOIN v2.MapaLlaves m ON m.entidad = N'Toma' AND m.guid_viejo = t.toma_id WHERE l.equipo_num IS NULL),
                                              (SELECT COUNT(*) FROM v2.LecturasInversor5min WHERE equipo_num IS NULL))
    ) x(t, v, n) WHERE x.v <> x.n;
    EXEC #vx052_chk 52100, N'conteos origen vs destino distintos';

    SET @msg = CONCAT(N'V052 OK. v2: ', (SELECT COUNT(*) FROM v2.Paquetes), N' paquetes, ', (SELECT COUNT(*) FROM v2.LecturasInversor5min),
        N' lecturas de inversor (excluidas ', @tot_inv - @map_inv, N'), ', (SELECT COUNT(*) FROM v2.LecturasNodo5min), N' lecturas de nodo (excluidas ',
        @tot_nodo - @map_nodo, N'), ', (SELECT COUNT(*) FROM v2.LecturasMedidorEnergia), N' lecturas de medidor. Lecturas del caso b (banco, pasan al receptor el dia 3): ',
        (SELECT ISNULL(SUM(x.c), 0) FROM (SELECT COUNT(*) AS c FROM dbo.TomaInversorHistorial h JOIN dbo.Tomas t ON t.toma_id = h.toma_id
         JOIN v2.MapaLlaves m ON m.entidad = N'Toma' AND m.guid_viejo = t.toma_id
         JOIN v2.LecturasInversor5min l ON l.inversor_num = m.num_nuevo AND l.instante >= h.desde AND l.instante < ISNULL(h.hasta, CAST('9999-12-31' AS datetime2(7)))
         WHERE h.motor_id IS NULL AND h.equipo_id IS NULL
           AND l.equipo_num IN (SELECT equipo_num FROM v2.AsignacionesEquipo WHERE sonda_id IS NOT NULL GROUP BY equipo_num HAVING COUNT(DISTINCT funcion_motor_id) > 1)
         GROUP BY l.equipo_num, l.inversor_num, h.desde, h.hasta HAVING SUM(CAST(l.seg_marcha AS int)) = 0) x), N'.');
    RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    THROW;
END CATCH;
GO

DROP PROCEDURE #vx052_chk;
DROP TABLE #det;
GO
SET NOEXEC OFF;
GO
