SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- V020__lecturas_inversor_y_nodo_cada_5min.sql
-- F07 S2 (F05): lecturas por toma y por nodo cada 5 min con magnitudes neutrales a la marca (06/12/2026).
-- Fuente: migraciones_en_papel.md (V020). Requiere V017, V018 y V019 (claves cortas toma_num, inversor_num, equipo_num,
-- nodo_num y variable_num). Reemplaza a RecepcionLotes y LecturasToma (que nunca se crearon).
--
--   NUEVAS     dbo.LecturasInversor5min   tabla ancha por toma y ventana de 5 min (tabla principal del minado)
--              dbo.LecturasInversorExtra  variables sin columna estandar (vacia con el GA500)
--              dbo.LecturasNodo5min       salud del nodo y de la red Wi-Fi; tambien es el latido
--              TR_LectInv_EstadoPendiente (equivalente al de Mediciones, por equipo_num)
--              vw_LecturasInversor        unidades reales y GUID
--              vw_MedicionesUnificadas    Mediciones UNION despivote de la tabla ancha
--   ALTERADA   dbo.RegistrosOriginales    + payload_comprimido VARBINARY(MAX) (COMPRESS(); raw_payload NULL en filas nuevas)
--
-- Decisiones [S2]:
--   * vw_MedicionesUnificadas despivota solo las variables que consumen hoy los calculos (corriente, voltaje, frecuencia de salida,
--     potencia, temperatura del motor y ESTADO_MOTOR = seg_marcha > 0); motor_id y medicion_id salen NULL en las filas de la
--     tabla ancha (el motor de la toma no se resuelve en la vista, por costo). origen 1 = REAL, 2 = SIMULADA.
--   * El trigger solo marca pendiente el calculo de estados de los CEROS ya identificados (equipo_num NOT NULL).
-- Procedimientos afectados (etapa R__): sp_vx_captura_lote_recibir (formato por toma), sp_vx_estados_recalcular,
--   sp_vx_tendencia_variable, sp_vx_get_horas_motor y los de produccion pasan su FROM a vw_MedicionesUnificadas;
--   sp_vx_purga_ejecutar borra el JSON crudo de mas de CRUDO_RETENCION_DIAS (14).
-- Idempotente. Fila de schema_migrations: la inserta el instalador.
-- Revertir: database/scripts/18_revertir_V020.sql
-- Aplica a: VERTEX_DEMO, VERTEX_REAL y VERTEX_PRUEBA
-- ============================================================

SET NOCOUNT ON;
GO

IF OBJECT_ID('dbo.LecturasInversor5min', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.LecturasInversor5min (
        instante     DATETIME2(0) NOT NULL,                       -- fin de la ventana (RTC, UTC)
        toma_num     SMALLINT NOT NULL CONSTRAINT FK_LectInv5_toma    REFERENCES dbo.Tomas (toma_num),
        inversor_num SMALLINT NOT NULL CONSTRAINT FK_LectInv5_inversor REFERENCES dbo.Inversores (inversor_num),
        equipo_num   SMALLINT NULL     CONSTRAINT FK_LectInv5_equipo   REFERENCES dbo.Equipos (equipo_num),     -- NULL = sesion abierta o huerfana
        seg_marcha   SMALLINT NOT NULL,
        arranques    TINYINT  NOT NULL,
        muestras     SMALLINT NOT NULL,
        estado_bits  TINYINT  NOT NULL,
        falla_bits   SMALLINT NULL,
        frec_ref_chz SMALLINT NULL, frec_prom_chz SMALLINT NULL, frec_min_chz SMALLINT NULL, frec_max_chz SMALLINT NULL,
        frec_cambios TINYINT  NOT NULL CONSTRAINT DF_LectInv5_frec_cambios DEFAULT 0,
        corr_prom_ca SMALLINT NULL, corr_min_ca SMALLINT NULL, corr_max_ca SMALLINT NULL, corr_desv_ca SMALLINT NULL,
        corr_pico_arranque_ca SMALLINT NULL, volt_sal_prom_dv SMALLINT NULL, bus_dc_prom_v SMALLINT NULL, bus_dc_min_v SMALLINT NULL,
        pot_prom_w SMALLINT NULL, pot_max_w SMALLINT NULL, par_prom_dpct SMALLINT NULL, sobrecarga_max_dpct SMALLINT NULL,
        energia_wh SMALLINT NULL, kwh_contador_dkwh INT NULL, horas_oper_contador INT NULL, horas_vent_contador INT NULL,
        arranques_contador INT NULL, t_disipador_max_c TINYINT NULL, falla_codigo SMALLINT NULL, alarma_codigo SMALLINT NULL,
        temp_motor_prom_dc SMALLINT NULL, temp_motor_max_dc SMALLINT NULL,
        anomalia_idx_m SMALLINT NULL,
        atraso_min   SMALLINT NOT NULL,
        calidad      TINYINT  NOT NULL,
        origen       TINYINT  NOT NULL,                           -- 1 CAPTURA, 2 MINADO
        CONSTRAINT PK_LectInv5 PRIMARY KEY CLUSTERED (instante, toma_num) WITH (DATA_COMPRESSION = PAGE),
        CONSTRAINT CK_LectInv5_seg    CHECK (seg_marcha BETWEEN 0 AND 300),
        CONSTRAINT CK_LectInv5_5min   CHECK (DATEPART(SECOND, instante) = 0 AND DATEPART(MINUTE, instante) % 5 = 0),
        CONSTRAINT CK_LectInv5_origen CHECK (origen IN (1, 2))
    );
    PRINT '++ Tabla LecturasInversor5min creada.';
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_LectInv5_toma' AND object_id = OBJECT_ID('dbo.LecturasInversor5min'))
    CREATE INDEX IX_LectInv5_toma ON dbo.LecturasInversor5min (toma_num, instante) WITH (DATA_COMPRESSION = PAGE);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_LectInv5_equipo' AND object_id = OBJECT_ID('dbo.LecturasInversor5min'))
    CREATE INDEX IX_LectInv5_equipo ON dbo.LecturasInversor5min (equipo_num, instante) INCLUDE (seg_marcha, energia_wh)
        WHERE equipo_num IS NOT NULL WITH (DATA_COMPRESSION = PAGE);
GO

IF OBJECT_ID('dbo.LecturasInversorExtra', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.LecturasInversorExtra (
        instante     DATETIME2(0) NOT NULL,
        toma_num     SMALLINT     NOT NULL,
        variable_num SMALLINT     NOT NULL CONSTRAINT FK_LectInvExtra_variable REFERENCES dbo.Variables (variable_num),
        valor_prom   REAL NULL,
        valor_min    REAL NULL,
        valor_max    REAL NULL,
        origen       TINYINT NOT NULL CONSTRAINT CK_LectInvExtra_origen CHECK (origen IN (1, 2)),
        CONSTRAINT PK_LectInvExtra PRIMARY KEY CLUSTERED (instante, toma_num, variable_num) WITH (DATA_COMPRESSION = PAGE)
    );
    PRINT '++ Tabla LecturasInversorExtra creada.';
END
GO

IF OBJECT_ID('dbo.LecturasNodo5min', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.LecturasNodo5min (
        instante      DATETIME2(0) NOT NULL,
        nodo_num      SMALLINT     NOT NULL CONSTRAINT FK_LectNodo5_nodo REFERENCES dbo.Nodos (nodo_num),
        recibido_en   DATETIME2(0) NOT NULL,                      -- llegada del lote al servidor (un lote = mismo nodo_num y recibido_en)
        rssi_prom_dbm SMALLINT NULL,
        rssi_min_dbm  SMALLINT NULL,
        bssid         BINARY(6) NULL,
        canal         TINYINT   NULL,
        reconexiones  TINYINT   NOT NULL CONSTRAINT DF_LectNodo5_reconex DEFAULT 0,
        seg_sin_red   SMALLINT  NOT NULL CONSTRAINT DF_LectNodo5_segsinred DEFAULT 0,
        causa_reinicio TINYINT  NULL,
        uptime_s      INT       NOT NULL,
        cola          SMALLINT  NOT NULL CONSTRAINT DF_LectNodo5_cola DEFAULT 0,
        modbus_errores SMALLINT NOT NULL CONSTRAINT DF_LectNodo5_modbus DEFAULT 0,
        latencia_ms   SMALLINT  NULL,
        heap_libre_kb SMALLINT  NULL,
        t_nodo_c      TINYINT   NULL,
        v_alim_mv     SMALLINT  NULL,
        origen        TINYINT   NOT NULL,
        CONSTRAINT PK_LectNodo5 PRIMARY KEY CLUSTERED (instante, nodo_num) WITH (DATA_COMPRESSION = PAGE),
        CONSTRAINT CK_LectNodo5_rssi   CHECK (rssi_prom_dbm IS NULL OR rssi_prom_dbm BETWEEN -120 AND 0),
        CONSTRAINT CK_LectNodo5_origen CHECK (origen IN (1, 2))
    );
    PRINT '++ Tabla LecturasNodo5min creada.';
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_LectNodo5_recibido' AND object_id = OBJECT_ID('dbo.LecturasNodo5min'))
    CREATE INDEX IX_LectNodo5_recibido ON dbo.LecturasNodo5min (nodo_num, recibido_en) WITH (DATA_COMPRESSION = PAGE);
GO

-- C3-12: bateria del prototipo (solo la llena el nodo piloto L1-C01)
IF COL_LENGTH('dbo.LecturasNodo5min', 'bateria_pct') IS NULL
    ALTER TABLE dbo.LecturasNodo5min ADD bateria_pct TINYINT NULL CONSTRAINT CK_LectNodo5_bat CHECK (bateria_pct BETWEEN 0 AND 100);
GO

-- JSON crudo comprimido (14 dias)
IF COL_LENGTH('dbo.RegistrosOriginales', 'payload_comprimido') IS NULL
    ALTER TABLE dbo.RegistrosOriginales ADD payload_comprimido VARBINARY(MAX) NULL;
GO

-- ------------------------------------------------------------
-- Trigger: una lectura nueva o corregida marca pendiente el calculo de estados del CERO (equivalente al de Mediciones)
-- ------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.TR_LectInv_EstadoPendiente
ON dbo.LecturasInversor5min
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;
    WITH cambios AS (
        SELECT equipo_num, MIN(instante) AS desde
        FROM (SELECT equipo_num, instante FROM inserted
              UNION ALL
              SELECT equipo_num, instante FROM deleted) x
        WHERE equipo_num IS NOT NULL
        GROUP BY equipo_num
    )
    UPDATE ec
    SET pendiente_desde = CASE WHEN ec.pendiente_desde IS NULL OR c.desde < ec.pendiente_desde
                               THEN c.desde ELSE ec.pendiente_desde END,
        version = ec.version + 1
    FROM dbo.EstadoCalculo ec
    JOIN dbo.Equipos e ON e.equipo_id = ec.equipo_id
    JOIN cambios c     ON c.equipo_num = e.equipo_num;
END
GO

-- ------------------------------------------------------------
-- Vistas
-- ------------------------------------------------------------
CREATE OR ALTER VIEW dbo.vw_LecturasInversor AS
SELECT l.instante,
       t.toma_id, i.inversor_id, e.equipo_id,
       l.toma_num, l.inversor_num, l.equipo_num,
       l.seg_marcha, l.arranques, l.muestras, l.estado_bits, l.falla_bits,
       CAST(l.frec_ref_chz  / 100.0 AS DECIMAL(9, 2)) AS frec_ref_hz,
       CAST(l.frec_prom_chz / 100.0 AS DECIMAL(9, 2)) AS frec_prom_hz,
       CAST(l.frec_min_chz  / 100.0 AS DECIMAL(9, 2)) AS frec_min_hz,
       CAST(l.frec_max_chz  / 100.0 AS DECIMAL(9, 2)) AS frec_max_hz,
       l.frec_cambios,
       CAST(l.corr_prom_ca / 100.0 AS DECIMAL(9, 2)) AS corr_prom_a,
       CAST(l.corr_min_ca  / 100.0 AS DECIMAL(9, 2)) AS corr_min_a,
       CAST(l.corr_max_ca  / 100.0 AS DECIMAL(9, 2)) AS corr_max_a,
       CAST(l.corr_desv_ca / 100.0 AS DECIMAL(9, 2)) AS corr_desv_a,
       CAST(l.corr_pico_arranque_ca / 100.0 AS DECIMAL(9, 2)) AS corr_pico_arranque_a,
       CAST(l.volt_sal_prom_dv / 10.0 AS DECIMAL(9, 1)) AS volt_sal_prom_v,
       l.bus_dc_prom_v, l.bus_dc_min_v,
       CAST(l.pot_prom_w / 1000.0 AS DECIMAL(9, 3)) AS pot_prom_kw,
       CAST(l.pot_max_w  / 1000.0 AS DECIMAL(9, 3)) AS pot_max_kw,
       CAST(l.par_prom_dpct / 10.0 AS DECIMAL(9, 1)) AS par_prom_pct,
       CAST(l.sobrecarga_max_dpct / 10.0 AS DECIMAL(9, 1)) AS sobrecarga_max_pct,
       l.energia_wh,
       CAST(l.kwh_contador_dkwh / 10.0 AS DECIMAL(12, 1)) AS kwh_contador,
       l.horas_oper_contador, l.horas_vent_contador, l.arranques_contador,
       l.t_disipador_max_c, l.falla_codigo, l.alarma_codigo,
       CAST(l.temp_motor_prom_dc / 10.0 AS DECIMAL(9, 1)) AS temp_motor_prom_c,
       CAST(l.temp_motor_max_dc  / 10.0 AS DECIMAL(9, 1)) AS temp_motor_max_c,
       CAST(l.anomalia_idx_m / 1000.0 AS DECIMAL(9, 3)) AS anomalia_idx,
       l.atraso_min, l.calidad, l.origen
FROM dbo.LecturasInversor5min l
LEFT JOIN dbo.Tomas t       ON t.toma_num = l.toma_num
LEFT JOIN dbo.Inversores i  ON i.inversor_num = l.inversor_num
LEFT JOIN dbo.Equipos e     ON e.equipo_num = l.equipo_num;
GO

CREATE OR ALTER VIEW dbo.vw_MedicionesUnificadas AS
SELECT m.medicion_id, m.variable_id, m.equipo_id, m.motor_id, m.valor, m.unidad, m.event_time, m.received_time,
       m.provenance, m.calidad, m.modificada
FROM dbo.Mediciones m
UNION ALL
SELECT CAST(NULL AS UNIQUEIDENTIFIER) AS medicion_id,
       v.variable_id, e.equipo_id, CAST(NULL AS UNIQUEIDENTIFIER) AS motor_id,
       CAST(u.valor AS DECIMAL(18, 6)) AS valor, v.unidad,
       CAST(l.instante AS DATETIME2(3)) AS event_time,
       CAST(l.instante AS DATETIME2(3)) AS received_time,
       CAST(CASE l.origen WHEN 1 THEN 'REAL' ELSE 'SIMULADA' END AS VARCHAR(20)) AS provenance,
       CAST(CASE WHEN l.calidad = 0 THEN 'BUENA' ELSE 'DUDOSA' END AS VARCHAR(20)) AS calidad,
       CAST(0 AS BIT) AS modificada
FROM dbo.LecturasInversor5min l
LEFT JOIN dbo.Equipos e ON e.equipo_num = l.equipo_num
CROSS APPLY (VALUES
    ('CORRIENTE_MOTOR',   l.corr_prom_ca / 100.0),
    ('VOLTAJE_MOTOR',     l.volt_sal_prom_dv / 10.0),
    ('FRECUENCIA_SALIDA', l.frec_prom_chz / 100.0),
    ('POTENCIA_MOT',      l.pot_prom_w / 1000.0),
    ('TEMPERATURA_MOT',   l.temp_motor_prom_dc / 10.0),
    ('ESTADO_MOTOR',      CASE WHEN l.seg_marcha > 0 THEN 1.0 ELSE 0.0 END)
) AS u (codigo, valor)
JOIN dbo.Variables v ON v.codigo = u.codigo
WHERE u.valor IS NOT NULL;
GO

PRINT '-- V020 aplicada.';
GO
