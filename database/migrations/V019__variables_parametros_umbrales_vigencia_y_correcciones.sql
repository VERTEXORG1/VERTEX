SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- V019__variables_parametros_umbrales_vigencia_y_correcciones.sql
-- F07 S2 (F05): describir cada variable, retirar la vibracion, historial de parametros, umbrales por modelo e inversor y
-- correcciones de valores incoherentes (06/12/2026). Fuente: migraciones_en_papel.md (V019). Requiere V018.
--
--   NUEVAS     dbo.ParametrosHistorial   valor de cada parametro con vigencia (ambitos GLOBAL..NODO)
--              dbo.UmbralesInversor      umbrales por modelo de inversor o por inversor
--   ALTERADAS  dbo.Variables             variable_num, fuente, alcance, es_acumulador, es_estimada, columna_lectura, escala
--              ConfiguracionSistema / ConfiguracionCalculo / ConfiguracionVariables (valores, ver abajo)
--              dbo.MapaRegistrosInversor (filas del GA500 para las variables nuevas)
--
-- Correcciones: FRECUENCIA_RED -> FRECUENCIA_SALIDA (mismo variable_id); VIBRACION_MOT y RPM_MOTOR -> DESHABILITADA
-- (VIBRACION_MOT HABILITADO = 0); OPCION_CAPTURA A -> B; INTERVALO_REGISTRO_MIN 1 -> 5; HORAS_CICLO_OBJETIVO 720 -> 2160;
-- UMBRAL_ACTUALIDAD_MIN 6 -> 12; claves nuevas del diccionario (14.11) en ConfiguracionSistema.
--
-- Decisiones [S2]:
--   * fuente y alcance llevan DEFAULT ('INVERSOR' / 'TOMA'), que el papel no pide: asi los seeds y migraciones antiguas
--     que insertan variables sin esas columnas (p. ej. 01_reference_data.sql) siguen funcionando.
--   * VOLTAJE_MOTOR.NOMINAL: el papel dice "440 -> NULL", pero ConfiguracionVariables.valor es NOT NULL y la decision 90
--     fija 440 V; se conserva 440 y solo cambia la descripcion (la fuente pasa a ser Motores.voltaje_trabajo_v).
--   * TEMP_MOTOR de la tabla del diccionario no se crea: la columna temp_motor_* la alimenta TEMPERATURA_MOT (se conserva).
--   * Mapa del GA500: no se siembran CORRIENTE_MOTOR_PROGRAMADA (direccion por confirmar) ni VELOCIDAD_ESTIMADA (no se guarda).
--   * Las funciones fn_vx_parametro y fn_vx_umbral son de la etapa R__ (no se escriben aqui).
--   * Los seeds de referencia (01_reference_data.sql) hacen MERGE por variable_id con WHEN MATCHED UPDATE: volverian a poner
--     FRECUENCIA_RED y HABILITADA a VIBRACION_MOT/RPM_MOTOR; hay que alinearlos antes de re-ejecutarlos.
--   * Archivo solo ASCII.
-- Procedimientos afectados (etapa R__): cada sp_vx_*_cambiar cierra la vigencia y abre otra; nuevo sp_vx_umbral_inversor_guardar.
-- Idempotente. Fila de schema_migrations: la inserta el instalador.
-- Revertir: database/scripts/17_revertir_V019.sql
-- Aplica a: VERTEX_DEMO, VERTEX_REAL y VERTEX_PRUEBA
-- ============================================================

SET NOCOUNT ON;
GO

-- ------------------------------------------------------------
-- 1. Variables: columnas nuevas
-- ------------------------------------------------------------
IF COL_LENGTH('dbo.Variables', 'variable_num') IS NULL
    ALTER TABLE dbo.Variables ADD variable_num SMALLINT IDENTITY(1, 1) NOT NULL CONSTRAINT UQ_Var_num UNIQUE;
GO
IF COL_LENGTH('dbo.Variables', 'fuente') IS NULL
    ALTER TABLE dbo.Variables ADD fuente VARCHAR(10) NOT NULL CONSTRAINT DF_Var_fuente DEFAULT 'INVERSOR'
        CONSTRAINT CK_Var_fuente CHECK (fuente IN ('INVERSOR', 'SONDA', 'NODO', 'MANUAL', 'CALCULADO'));
GO
IF COL_LENGTH('dbo.Variables', 'alcance') IS NULL
    ALTER TABLE dbo.Variables ADD alcance VARCHAR(6) NOT NULL CONSTRAINT DF_Var_alcance DEFAULT 'TOMA'
        CONSTRAINT CK_Var_alcance CHECK (alcance IN ('TOMA', 'EQUIPO', 'MOTOR', 'NODO', 'LINEA'));
GO
IF COL_LENGTH('dbo.Variables', 'es_acumulador') IS NULL
    ALTER TABLE dbo.Variables ADD es_acumulador BIT NOT NULL CONSTRAINT DF_Var_acum DEFAULT 0;
GO
IF COL_LENGTH('dbo.Variables', 'es_estimada') IS NULL
    ALTER TABLE dbo.Variables ADD es_estimada BIT NOT NULL CONSTRAINT DF_Var_estim DEFAULT 0;
GO
IF COL_LENGTH('dbo.Variables', 'columna_lectura') IS NULL
    ALTER TABLE dbo.Variables ADD columna_lectura SYSNAME NULL;
GO
IF COL_LENGTH('dbo.Variables', 'escala') IS NULL
    ALTER TABLE dbo.Variables ADD escala DECIMAL(9, 6) NOT NULL CONSTRAINT DF_Var_escala DEFAULT 1;
GO

-- relleno de las variables que ya existian
UPDATE x SET fuente = v.fuente, alcance = v.alcance, columna_lectura = v.columna, escala = v.escala
FROM dbo.Variables x
JOIN (VALUES
    ('CORRIENTE_MOTOR',  'INVERSOR', 'TOMA',   'corr_prom_ca',        0.01),
    ('RPM_MOTOR',        'INVERSOR', 'TOMA',   NULL,                  1),
    ('TEMPERATURA_MOT',  'SONDA',    'MOTOR',  'temp_motor_prom_dc',  0.1),
    ('VOLTAJE_MOTOR',    'INVERSOR', 'TOMA',   'volt_sal_prom_dv',    0.1),
    ('VIBRACION_MOT',    'MANUAL',   'EQUIPO', NULL,                  1),
    ('FRECUENCIA_RED',   'INVERSOR', 'TOMA',   'frec_prom_chz',       0.01),
    ('FRECUENCIA_SALIDA','INVERSOR', 'TOMA',   'frec_prom_chz',       0.01),
    ('POTENCIA_MOT',     'INVERSOR', 'TOMA',   'pot_prom_w',          0.001),
    ('ESTADO_MOTOR',     'INVERSOR', 'TOMA',   NULL,                  1),
    ('NIVEL_BATERIA',    'NODO',     'NODO',   'bateria_pct',         1),
    ('PIEZAS',           'NODO',     'NODO',   NULL,                  1),
    ('OBS_SUMA_MS',      'NODO',     'NODO',   NULL,                  1),
    ('OBS_MIN_MS',       'NODO',     'NODO',   NULL,                  1),
    ('OBS_MAX_MS',       'NODO',     'NODO',   NULL,                  1),
    ('ACTIVO_MS',        'NODO',     'NODO',   NULL,                  1)
) AS v (codigo, fuente, alcance, columna, escala) ON v.codigo = x.codigo;
GO

-- FRECUENCIA_RED se renombra FRECUENCIA_SALIDA (el inversor no mide la red); mismo variable_id
UPDATE dbo.Variables
SET codigo = 'FRECUENCIA_SALIDA', nombre = N'Frecuencia de salida del inversor',
    descripcion = N'Frecuencia de salida del inversor hacia el motor (Hz); no es la frecuencia de la red.'
WHERE codigo = 'FRECUENCIA_RED' AND NOT EXISTS (SELECT 1 FROM dbo.Variables x WHERE x.codigo = 'FRECUENCIA_SALIDA');
GO
-- se retiran la vibracion (no habra sensor) y las RPM (se estiman de la frecuencia); NIVEL_BATERIA solo para el piloto
UPDATE dbo.Variables SET estado = 'DESHABILITADA' WHERE codigo IN ('VIBRACION_MOT', 'RPM_MOTOR') AND estado <> 'DESHABILITADA';
UPDATE dbo.Variables SET descripcion = N'Carga de la bateria del nodo piloto (0-100 %). Solo Nodos.tipo = PILOTO; en los demas "no aplica". Avisar al bajar de BATERIA_AVISO_PCT.'
WHERE codigo = 'NIVEL_BATERIA';
GO
UPDATE cv SET valor = N'0'
FROM dbo.ConfiguracionVariables cv JOIN dbo.Variables v ON v.variable_id = cv.variable_id
WHERE v.codigo = 'VIBRACION_MOT' AND cv.clave = 'HABILITADO';
INSERT INTO dbo.ConfiguracionVariables (variable_id, clave, valor, descripcion)
SELECT v.variable_id, 'HABILITADO', N'0', N'Deshabilitada: no habra sensor de vibracion (V019).'
FROM dbo.Variables v
WHERE v.codigo = 'VIBRACION_MOT'
  AND NOT EXISTS (SELECT 1 FROM dbo.ConfiguracionVariables cv WHERE cv.variable_id = v.variable_id AND cv.clave = 'HABILITADO');
GO

-- ------------------------------------------------------------
-- 2. Variables nuevas (diccionario, seccion 5)
-- ------------------------------------------------------------
INSERT INTO dbo.Variables (codigo, nombre, descripcion, unidad, tipo_dato, estado, es_diagnostico,
                           fuente, alcance, es_acumulador, es_estimada, columna_lectura, escala)
SELECT v.codigo, v.nombre, v.descripcion, v.unidad, v.tipo_dato, 'HABILITADA', v.diag,
       v.fuente, v.alcance, v.acum, v.estim, v.columna, v.escala
FROM (VALUES
    ('ESTADO_BITS',        N'Bits de estado del inversor',      N'Bit 0 marcha, 1 reversa, 2 listo, 3 falla.',                    N'bits',  'INTEGER', 0, 'INVERSOR',  'TOMA', 0, 0, 'estado_bits',          1),
    ('FALLA_GRUPOS',       N'Grupos de falla activos',          N'Bits de grupo de falla del inversor en la ventana.',            N'bits',  'INTEGER', 0, 'INVERSOR',  'TOMA', 0, 0, 'falla_bits',           1),
    ('FRECUENCIA_REF',     N'Referencia de frecuencia',         N'Frecuencia ajustada por el operario o por el PLC del postdata.', N'Hz',   'DECIMAL', 0, 'INVERSOR',  'TOMA', 0, 0, 'frec_ref_chz',         0.01),
    ('BUS_DC',             N'Tension del bus DC',               N'Tension del bus DC del inversor; el minimo revela bajones de la red.', N'V', 'DECIMAL', 0, 'INVERSOR',  'TOMA', 0, 0, 'bus_dc_prom_v',        1),
    ('PAR_PCT',            N'Par del motor',                    N'Par de salida, con signo.',                                     N'%',     'DECIMAL', 0, 'INVERSOR',  'TOMA', 0, 0, 'par_prom_dpct',        0.1),
    ('T_DISIPADOR',        N'Temperatura del disipador',        N'Temperatura del disipador del inversor.',                       NCHAR(176) + N'C', 'INTEGER', 0, 'INVERSOR', 'TOMA', 0, 0, 't_disipador_max_c', 1),
    ('ARRANQUES',          N'Arranques',                        N'Contador de arranques del inversor (solo sube).',               N'n',     'INTEGER', 0, 'INVERSOR',  'TOMA', 1, 0, 'arranques',           1),
    ('KWH_CONTADOR',       N'Energia acumulada del inversor',   N'Contador de kWh del inversor (solo sube).',                     N'kWh',   'DECIMAL', 0, 'INVERSOR',  'TOMA', 1, 0, 'kwh_contador_dkwh',   0.1),
    ('HORAS_INVERSOR',     N'Horas de operacion del inversor',  N'Contador de horas de operacion (solo sube).',                   N'h',     'INTEGER', 0, 'INVERSOR',  'TOMA', 1, 0, 'horas_oper_contador', 1),
    ('HORAS_VENTILADOR',   N'Horas del ventilador',             N'Contador de horas del ventilador del inversor (solo sube).',    N'h',     'INTEGER', 0, 'INVERSOR',  'TOMA', 1, 0, 'horas_vent_contador', 1),
    ('FALLA_CODIGO',       N'Codigo de falla',                  N'Primer codigo de falla de la ventana (catalogo del modelo; 0 = ninguno).', N'codigo', 'INTEGER', 0, 'INVERSOR', 'TOMA', 0, 0, 'falla_codigo', 1),
    ('ALARMA_CODIGO',      N'Codigo de alarma',                 N'Primer codigo de alarma de la ventana (0 = ninguno).',          N'codigo','INTEGER', 0, 'INVERSOR',  'TOMA', 0, 0, 'alarma_codigo',       1),
    ('SOBRECARGA_TERMICA', N'Sobrecarga termica del motor',     N'Sobrecarga termica calculada por el inversor.',                 N'%',     'DECIMAL', 0, 'INVERSOR',  'TOMA', 0, 0, 'sobrecarga_max_dpct', 0.1),
    ('PICO_CORRIENTE',     N'Pico de corriente al arrancar',    N'Pico de corriente del arranque (advertencia de posible sedimentacion).', N'A', 'DECIMAL', 0, 'INVERSOR', 'TOMA', 0, 0, 'corr_pico_arranque_ca', 0.01),
    ('CORRIENTE_NOM_INVERSOR',       N'Corriente nominal del inversor',       N'Se guarda en Inversores.corriente_nominal_ca.',        N'A', 'DECIMAL', 0, 'INVERSOR', 'TOMA', 0, 0, NULL, 1),
    ('CORRIENTE_MOTOR_PROGRAMADA',   N'Corriente del motor programada',       N'Parametro E2-01 del GA500; se guarda en Inversores.corriente_motor_programada_ca (direccion por confirmar).', N'A', 'DECIMAL', 0, 'INVERSOR', 'TOMA', 0, 0, NULL, 1),
    ('VELOCIDAD_ESTIMADA', N'Velocidad estimada',               N'f x 120 / polos; no se guarda en las lecturas.',                N'rpm',   'DECIMAL', 0, 'INVERSOR',  'TOMA', 0, 1, NULL,                  1),
    ('ENERGIA_INTERVALO',  N'Energia de la ventana',            N'Energia integrada P x t en el nodo durante la ventana de 5 min.', N'Wh',  'DECIMAL', 0, 'NODO',      'TOMA', 0, 0, 'energia_wh',          1),
    ('SEG_MARCHA',         N'Segundos en marcha',               N'Segundos con bit de marcha en la ventana: base de las horas reales.', N's', 'INTEGER', 0, 'INVERSOR',  'TOMA', 0, 0, 'seg_marcha',          1),
    ('CARGA_PCT',          N'Carga del motor',                  N'Corriente / corriente nominal de placa (o programada).',        N'%',     'DECIMAL', 0, 'CALCULADO', 'TOMA', 0, 1, NULL,                  1),
    ('ANOMALIA_IDX',       N'Indice de anomalia',               N'Indice estimado (x1000); reemplaza a la vibracion.',            N'adim',  'DECIMAL', 0, 'CALCULADO', 'TOMA', 0, 1, 'anomalia_idx_m',      0.001),
    ('RSSI',               N'Senal Wi-Fi',                      N'Senal Wi-Fi promedio del nodo.',                                N'dBm',   'INTEGER', 1, 'NODO',      'NODO', 0, 0, 'rssi_prom_dbm',       1),
    ('REINICIO_CAUSA',     N'Causa de reinicio del nodo',       N'esp_reset_reason() del ultimo arranque.',                       N'codigo','INTEGER', 1, 'NODO',      'NODO', 0, 0, 'causa_reinicio',      1),
    ('COLA_LECTURAS',      N'Lecturas en cola',                 N'Lecturas guardadas sin enviar.',                                N'n',     'INTEGER', 1, 'NODO',      'NODO', 0, 0, 'cola',                1),
    ('ERRORES_MODBUS',     N'Errores Modbus',                   N'Errores o tiempos agotados al leer el inversor.',               N'n',     'INTEGER', 1, 'NODO',      'NODO', 0, 0, 'modbus_errores',      1),
    ('T_NODO',             N'Temperatura del nodo',             N'Temperatura interna del ESP32.',                                NCHAR(176) + N'C', 'INTEGER', 1, 'NODO', 'NODO', 0, 0, 't_nodo_c',       1),
    ('V_ALIM_NODO',        N'Tension de alimentacion del nodo', N'Tension de la fuente 110 a 5 V (solo con divisor; supuesto en la demo).', N'V', 'DECIMAL', 1, 'NODO', 'NODO', 0, 0, 'v_alim_mv',        0.001)
) AS v (codigo, nombre, descripcion, unidad, tipo_dato, diag, fuente, alcance, acum, estim, columna, escala)
WHERE NOT EXISTS (SELECT 1 FROM dbo.Variables x WHERE x.codigo = v.codigo);
GO

-- Mapa del GA500 para las variables nuevas (registros del estudio F03; confirmado = 0 hasta la prueba de banco).
-- U1-01 (0040) lo propone solo A1 y no esta en F03.
INSERT INTO dbo.MapaRegistrosInversor (modelo_inversor_id, variable_id, registro, registro_alto, tipo_dato, escala, columna_lectura, confirmado, vigente_desde)
SELECT m.modelo_inversor_id, x.variable_id, v.registro, v.alto, v.tipo_dato, v.escala, v.columna, 0, '2026-07-01'
FROM (VALUES
    ('ESTADO_BITS',        '0020', NULL,   'BITS',   1.0,   'estado_bits'),
    ('FALLA_GRUPOS',       '0021', NULL,   'BITS',   1.0,   'falla_bits'),
    ('FRECUENCIA_REF',     '0040', NULL,   'UINT16', 0.01,  'frec_ref_chz'),
    ('BUS_DC',             '0046', NULL,   'UINT16', 1.0,   'bus_dc_prom_v'),
    ('PAR_PCT',            '0048', NULL,   'INT16',  0.1,   'par_prom_dpct'),
    ('T_DISIPADOR',        '0068', NULL,   'INT16',  1.0,   't_disipador_max_c'),
    ('ARRANQUES',          '0075', NULL,   'UINT16', 1.0,   'arranques_contador'),
    ('KWH_CONTADOR',       '005C', '005D', 'UINT32', 0.1,   'kwh_contador_dkwh'),
    ('HORAS_INVERSOR',     '0098', '0099', 'UINT32', 1.0,   'horas_oper_contador'),
    ('HORAS_VENTILADOR',   '009A', '009B', 'UINT32', 1.0,   'horas_vent_contador'),
    ('FALLA_CODIGO',       '0080', NULL,   'UINT16', 1.0,   'falla_codigo'),
    ('ALARMA_CODIGO',      '007F', NULL,   'UINT16', 1.0,   'alarma_codigo'),
    ('SOBRECARGA_TERMICA', '07D8', NULL,   'UINT16', 0.1,   'sobrecarga_max_dpct'),
    ('PICO_CORRIENTE',     '07CF', NULL,   'UINT16', 1.0,   'corr_pico_arranque_ca'),
    ('CORRIENTE_NOM_INVERSOR', '00AB', NULL, 'UINT16', 1.0, NULL)
) AS v (codigo, registro, alto, tipo_dato, escala, columna)
JOIN dbo.Variables x ON x.codigo = v.codigo
JOIN dbo.ModelosInversor m ON m.marca = N'Yaskawa' AND m.modelo = N'GA500'
WHERE NOT EXISTS (SELECT 1 FROM dbo.MapaRegistrosInversor r
                  WHERE r.modelo_inversor_id = m.modelo_inversor_id AND r.variable_id = x.variable_id AND r.vigente_hasta IS NULL);
GO

-- ------------------------------------------------------------
-- 3. Correcciones de valores (solo si todavia tienen el valor anterior) y claves nuevas
-- ------------------------------------------------------------
UPDATE dbo.ConfiguracionSistema SET valor = N'B', actualizado_en = SYSUTCDATETIME() WHERE clave = 'OPCION_CAPTURA' AND valor = N'A';
GO
UPDATE dbo.ConfiguracionSistema SET valor = N'12', actualizado_en = SYSUTCDATETIME(),
       descripcion = N'Minutos sin dato para considerar estado DESACTUALIZADO (con envio cada 5 min).'
WHERE clave = 'UMBRAL_ACTUALIDAD_MIN' AND valor = N'6';
UPDATE dbo.ConfiguracionSistema SET valor = N'2160', actualizado_en = SYSUTCDATETIME(),
       descripcion = N'Horas objetivo por ciclo: 90 dias x 24 h = plan SAP de 3 meses calendario.'
WHERE clave = 'HORAS_CICLO_OBJETIVO' AND valor = N'720';
GO
UPDATE dbo.ConfiguracionCalculo SET valor = N'5',
       descripcion = N'Intervalo normal entre registros, en minutos. Igual a Nodos.intervalo_envio_min (captura B: 5 minutos).'
WHERE clave = 'INTERVALO_REGISTRO_MIN' AND valor = N'1';
UPDATE dbo.ConfiguracionCalculo SET
       descripcion = N'Diferencia maxima de event_time entre registros consecutivos, en minutos, que se acepta como paquetes perdidos. Un hueco MAYOR a 30 min es SIN_SENAL; uno de 30 min o menos conserva el estado del registro anterior.'
WHERE clave = 'TOLERANCIA_HUECO_MIN';
UPDATE dbo.ConfiguracionCalculo SET
       descripcion = N'Corriente (A) igual o menor se trata como corriente 0 (motor apagado). Solo para el piloto: la marcha del resto sale del bit de marcha del inversor.'
WHERE clave = 'CORRIENTE_CERO_MAX';
GO
UPDATE cv SET descripcion = N'Voltaje de trabajo de los motores (V): 440 V (decision 90); se toma de Motores.voltaje_trabajo_v.'
FROM dbo.ConfiguracionVariables cv JOIN dbo.Variables v ON v.variable_id = cv.variable_id
WHERE v.codigo = 'VOLTAJE_MOTOR' AND cv.clave = 'NOMINAL';
GO

-- claves que faltan (si la base no las tenia, nacen con el valor corregido)
INSERT INTO dbo.ConfiguracionCalculo (clave, valor, descripcion, vigente)
SELECT v.clave, v.valor, v.descripcion, 1
FROM (VALUES
    ('INTERVALO_REGISTRO_MIN', N'5',  N'Intervalo normal entre registros, en minutos. Igual a Nodos.intervalo_envio_min (captura B: 5 minutos).'),
    ('TOLERANCIA_HUECO_MIN',   N'30', N'Hueco mayor a 30 minutos entre registros = SIN_SENAL; uno menor conserva el estado anterior.')
) AS v (clave, valor, descripcion)
WHERE NOT EXISTS (SELECT 1 FROM dbo.ConfiguracionCalculo c WHERE c.clave = v.clave);
GO
INSERT INTO dbo.ConfiguracionSistema (clave, valor, descripcion, solo_lectura)
SELECT v.clave, v.valor, v.descripcion, 0
FROM (VALUES
    ('UMBRAL_ACTUALIDAD_MIN',       N'12',   N'Minutos sin dato para considerar estado DESACTUALIZADO (con envio cada 5 min).'),
    ('HORAS_CICLO_OBJETIVO',        N'2160', N'Horas objetivo por ciclo: 90 dias x 24 h = plan SAP de 3 meses calendario.'),
    ('BATERIA_AVISO_PCT',           N'30',   N'Aviso de bateria del nodo piloto (%).'),
    ('BALIZA_PILA_AVISO_PCT',       N'30',   N'Aviso de pila de la baliza (%).'),
    ('RSSI_DEBIL_DBM',              N'-75',  N'Senal debil (dBm) en Red y nodos.'),
    ('RSSI_META_DBM',               N'-67',  N'Meta de senal (dBm); sugerencia Repotenciar.'),
    ('PREVENTIVO_TOLERANCIA_DIAS',  N'7',    N'Dias de tolerancia para contar un preventivo a tiempo.'),
    ('IVA_PCT',                     N'19',   N'IVA en Colombia (%); los precios van sin IVA.'),
    ('PROD_UMBRAL_PERDIDA_PCT',     N'10',   N'Umbral inicial de segunda, tercera y rotura (%).'),
    ('SEDIM_PICO_FACTOR',           N'2.0',  N'Pico / corriente tipica de arranque que dispara la advertencia POSIBLE_SEDIMENTACION (supuesto a calibrar).'),
    ('SEDIM_DESCONEXION_MIN',       N'30',   N'Minutos tras el arranque desde los que una desconexion refuerza la advertencia.'),
    ('SEDIM_DESCONEXION_MAX',       N'40',   N'Minutos tras el arranque hasta los que una desconexion refuerza la advertencia.'),
    ('POSTURA_MANT_MIN',            N'30',   N'Minutos acostado a partir de los cuales se cuenta como mantenimiento.'),
    ('FREC_CAMBIO_MIN_HZ',          N'0.5',  N'Cambio minimo de frecuencia (Hz) que cuenta como ajuste del operario.'),
    ('TENSION_BUS_DC_MIN_PCT',      N'85',   N'Bajon de tension si el bus DC baja de este % del tipico.'),
    ('SENAL_HUECO_INTERVALOS',      N'2',    N'Intervalos de 5 min sin senal que cuentan como hueco.'),
    ('SENAL_TOTAL_PCT',             N'90',   N'% de nodos callados que convierte el hueco en caida de toda la planta.'),
    ('SESION_VENTANA_SONDA_MIN',    N'30',   N'Ventana (min) para asignar una sesion de marcha a una sonda.'),
    ('RETENCION_DETALLE',           N'MES',  N'El detalle de 5 min sale de la base al cerrar el mes.'),
    ('CIERRE_DESTINOS_REQUERIDOS',  N'DRIVE,CORREO_1,CORREO_2,USB', N'Copias verificadas antes de purgar.'),
    ('CRUDO_RETENCION_DIAS',        N'14',   N'Dias que se conserva el JSON crudo comprimido.'),
    ('RETENCION_TOTALES_ANOS',      N'10',   N'Anos que se conservan los totales del mes, estados, eventos, paros, mantenimiento y produccion.')
) AS v (clave, valor, descripcion)
WHERE NOT EXISTS (SELECT 1 FROM dbo.ConfiguracionSistema c WHERE c.clave = v.clave);
GO

-- ------------------------------------------------------------
-- 4. ParametrosHistorial
-- ------------------------------------------------------------
IF OBJECT_ID('dbo.ParametrosHistorial', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.ParametrosHistorial (
        param_hist_id INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_ParamHist PRIMARY KEY,
        clave         VARCHAR(80)   NOT NULL,
        ambito        VARCHAR(16)   NOT NULL CONSTRAINT CK_ParamHist_ambito
                      CHECK (ambito IN ('GLOBAL', 'PLANTA', 'LINEA', 'TIPO_EQUIPO', 'EQUIPO', 'MODELO_INVERSOR', 'INVERSOR', 'VARIABLE', 'NODO')),
        ambito_id     VARCHAR(40)   NULL,
        valor         NVARCHAR(500) NOT NULL,
        vigente_desde DATETIME2(3)  NOT NULL,
        vigente_hasta DATETIME2(3)  NULL,
        cambiado_por  UNIQUEIDENTIFIER NULL,
        motivo        NVARCHAR(300) NULL,
        CONSTRAINT CK_ParamHist_vigencia CHECK (vigente_hasta IS NULL OR vigente_hasta > vigente_desde)
    );
    PRINT '++ Tabla ParametrosHistorial creada.';
END
GO
-- el CHECK de ambito admite NODO (programar un ESP32 desde la consola); se recrea si existia sin NODO
IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_ParamHist_ambito' AND parent_object_id = OBJECT_ID('dbo.ParametrosHistorial')
           AND definition NOT LIKE '%NODO%')
    ALTER TABLE dbo.ParametrosHistorial DROP CONSTRAINT CK_ParamHist_ambito;
GO
IF OBJECT_ID(N'dbo.CK_ParamHist_ambito') IS NULL
    ALTER TABLE dbo.ParametrosHistorial ADD CONSTRAINT CK_ParamHist_ambito
        CHECK (ambito IN ('GLOBAL', 'PLANTA', 'LINEA', 'TIPO_EQUIPO', 'EQUIPO', 'MODELO_INVERSOR', 'INVERSOR', 'VARIABLE', 'NODO'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_ParamHist_vigente' AND object_id = OBJECT_ID('dbo.ParametrosHistorial'))
    CREATE UNIQUE INDEX UX_ParamHist_vigente ON dbo.ParametrosHistorial (clave, ambito, ambito_id) WHERE vigente_hasta IS NULL;
GO

-- copia de todos los parametros vigentes, con vigente_desde = 2026-07-01 (inicio del minado)
-- [S2] La copia inicial corre solo la primera vez (historial vacio): al re-ejecutar V019 despues de V020+ no copia
-- claves que crearon migraciones posteriores.
IF NOT EXISTS (SELECT 1 FROM dbo.ParametrosHistorial)
BEGIN
INSERT INTO dbo.ParametrosHistorial (clave, ambito, ambito_id, valor, vigente_desde, motivo)
SELECT c.clave, 'GLOBAL', NULL, c.valor, '2026-07-01', N'Copia inicial de ConfiguracionSistema (V019)'
FROM dbo.ConfiguracionSistema c
WHERE NOT EXISTS (SELECT 1 FROM dbo.ParametrosHistorial p WHERE p.clave = c.clave AND p.ambito = 'GLOBAL' AND p.ambito_id IS NULL AND p.vigente_hasta IS NULL);
INSERT INTO dbo.ParametrosHistorial (clave, ambito, ambito_id, valor, vigente_desde, motivo)
SELECT c.clave, 'GLOBAL', NULL, c.valor, '2026-07-01', N'Copia inicial de ConfiguracionCalculo (V019)'
FROM dbo.ConfiguracionCalculo c
WHERE c.vigente = 1
  AND NOT EXISTS (SELECT 1 FROM dbo.ParametrosHistorial p WHERE p.clave = c.clave AND p.ambito = 'GLOBAL' AND p.ambito_id IS NULL AND p.vigente_hasta IS NULL);
INSERT INTO dbo.ParametrosHistorial (clave, ambito, ambito_id, valor, vigente_desde, motivo)
SELECT cv.clave, 'VARIABLE', CONVERT(VARCHAR(40), cv.variable_id), cv.valor, '2026-07-01', N'Copia inicial de ConfiguracionVariables (V019)'
FROM dbo.ConfiguracionVariables cv
WHERE NOT EXISTS (SELECT 1 FROM dbo.ParametrosHistorial p WHERE p.clave = cv.clave AND p.ambito = 'VARIABLE'
                  AND p.ambito_id = CONVERT(VARCHAR(40), cv.variable_id) AND p.vigente_hasta IS NULL);
END
GO

-- ------------------------------------------------------------
-- 5. UmbralesInversor (vacia: los umbrales actuales siguen en ConfiguracionVariables)
-- ------------------------------------------------------------
IF OBJECT_ID('dbo.UmbralesInversor', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.UmbralesInversor (
        umbral_id          INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_UmbInv PRIMARY KEY,
        ambito             VARCHAR(8)  NOT NULL CONSTRAINT CK_UmbInv_ambito_val CHECK (ambito IN ('MODELO', 'INVERSOR')),
        modelo_inversor_id SMALLINT         NULL CONSTRAINT FK_UmbInv_modelo   REFERENCES dbo.ModelosInversor (modelo_inversor_id),
        inversor_id        UNIQUEIDENTIFIER NULL CONSTRAINT FK_UmbInv_inversor REFERENCES dbo.Inversores (inversor_id),
        variable_id        UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_UmbInv_variable REFERENCES dbo.Variables (variable_id),
        umbral_min         DECIMAL(18, 6) NULL,
        umbral_max         DECIMAL(18, 6) NULL,
        habilitado         BIT         NOT NULL CONSTRAINT DF_UmbInv_habilitado DEFAULT 1,
        umbral_paro        DECIMAL(18, 6) NULL,       -- C3: valor que propone paro (NULL = solo aviso)
        histeresis         DECIMAL(18, 6) NULL,       -- C3: banda para no rebotar al volver
        vigente_desde      DATETIME2(3) NOT NULL,
        vigente_hasta      DATETIME2(3) NULL,
        cambiado_por       UNIQUEIDENTIFIER NULL,
        motivo             NVARCHAR(300) NULL,
        CONSTRAINT CK_UmbInv_ambito CHECK ((ambito = 'MODELO' AND modelo_inversor_id IS NOT NULL AND inversor_id IS NULL)
                                        OR (ambito = 'INVERSOR' AND inversor_id IS NOT NULL AND modelo_inversor_id IS NULL)),
        CONSTRAINT CK_UmbInv_rango CHECK (umbral_min IS NULL OR umbral_max IS NULL OR umbral_min <= umbral_max)
    );
    PRINT '++ Tabla UmbralesInversor creada.';
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_UmbInv_vigente' AND object_id = OBJECT_ID('dbo.UmbralesInversor'))
    CREATE UNIQUE INDEX UX_UmbInv_vigente ON dbo.UmbralesInversor (ambito, modelo_inversor_id, inversor_id, variable_id) WHERE vigente_hasta IS NULL;
GO

IF OBJECT_ID('dbo.TR_ParamHist_no_borrar', 'TR') IS NULL
    EXEC ('CREATE TRIGGER dbo.TR_ParamHist_no_borrar ON dbo.ParametrosHistorial INSTEAD OF DELETE AS
           BEGIN THROW 50400, N''El historial de parametros no se borra: se cierra su vigencia.'', 1; END');
GO
IF OBJECT_ID('dbo.TR_UmbInv_no_borrar', 'TR') IS NULL
    EXEC ('CREATE TRIGGER dbo.TR_UmbInv_no_borrar ON dbo.UmbralesInversor INSTEAD OF DELETE AS
           BEGIN THROW 50400, N''El historial de umbrales no se borra: se cierra su vigencia.'', 1; END');
GO

-- [S2] Acciones de auditoria de los procedimientos del grupo B
IF OBJECT_ID('dbo.AuditoriaAcciones', 'U') IS NOT NULL
    INSERT INTO dbo.AuditoriaAcciones (accion, categoria, area, origen)
    SELECT v.accion, v.categoria, v.area, v.origen
    FROM (VALUES
        ('PARAMETRO_GUARDAR', 'PARAMETRO', 'PLA', 'MANUAL'),
        ('UMBRAL_INVERSOR_GUARDAR', 'PARAMETRO', 'PLA', 'MANUAL')
    ) AS v (accion, categoria, area, origen)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.AuditoriaAcciones c WHERE c.accion = v.accion);
GO

PRINT '-- V019 aplicada.';
GO
