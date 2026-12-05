SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- V018__equipos_genericos_inversores_modelos_roles_motores_sondas_componentes.sql
-- F07 S2 (F05): equipo generico, inversores de cualquier marca, roles, motores con placa, sondas y componentes (06/12/2026).
-- Fuente: migraciones_en_papel.md (V018). Requiere V017 (TramosLinea, Lineas).
--
--   NUEVAS     FuncionesMotor, PerfilesEquipoFuncion, ModelosInversor, MapaRegistrosInversor, CodigosFallaInversor,
--              EquipoRolHistorial, TiposComponente, Componentes, EquipoComponenteHistorial
--   RENOMBRADAS EquiposCero -> Equipos (+ vista EquiposCero de compatibilidad, con trigger de insercion)
--              PerfilesRegistros -> PerfilesRegistros_V012 y PerfilRegistroVariables -> PerfilRegistroVariables_V012
--              (congeladas) con vistas de compatibilidad de igual nombre
--   ALTERADAS  TiposEquipo (viene de V002: ALTER, no CREATE), PerfilesEquipo, Equipos, Inversores, Motores,
--              EquipoMotorHistorial, AsignacionSondaCero, TomaInversorHistorial
--
-- Decisiones [S2] (el papel es ambiguo o choca con el esquema real):
--   * TiposEquipo.tipo_equipo_id, PerfilesEquipo.tipo_equipo_id y Equipos.tipo_equipo_id YA existen como GUID desde V002.
--     Se conservan (las vistas y procedimientos actuales los usan). La clave corta SMALLINT que pide el papel se llama
--     tipo_equipo_num en PerfilesEquipo y Equipos (FK a TiposEquipo.tipo_equipo_num); FuncionesMotor y TiposComponente
--     (tablas nuevas) usan tipo_equipo_id SMALLINT como en el papel.
--   * Motores ya tiene modelo, potencia_kw y rpm_nominal (V002): no se vuelven a agregar; solo se agrega marca.
--   * La semilla de placas se aplica con UPDATE a los motores existentes (todos BOMBA); no hay AGITADOR hasta el minado.
--   * El mapa del GA500 de esta migracion cubre las variables que ya existian (corriente, voltaje, potencia, frecuencia);
--     el resto del mapa (variables nuevas) lo completa V019, que crea esas variables. RPM, vibracion, temperatura y
--     ESTADO_MOTOR no salen del inversor y no entran al mapa.
--   * TomaInversorHistorial.motor_id queda NULL-able (una toma con inversor y sin CERO no tiene motor todavia).
--   * Perfil "CERO_ESTANDAR" se renombra CERO_SIMPLE. No se siembra EquipoRolHistorial ni componentes ni tramos (minado).
--   * TiposComponente: la lista del diccionario ya trae POSTDATA entre las 17; con MOTOR_TRACCION y REDUCTOR_TRAMO son 19.
--   * Archivo solo ASCII; la columna con enie se arma con NCHAR(241) en SQL dinamico.
-- Procedimientos afectados (etapa R__): sp_vx_inversor_registrar (modelo; Inversores.perfil_id desaparece),
--   sp_vx_inversor_asignar_toma (motor), sp_vx_sonda_asignar (posicion), sp_vx_toma_configurar, sp_vx_distribucion_obtener y
--   sp_vx_caja_detalle_obtener (leen PerfilesRegistros por Inversores.perfil_id); nuevos sp_vx_tipo_equipo_guardar,
--   sp_vx_funcion_motor_guardar, sp_vx_equipo_guardar, sp_vx_modelo_inversor_guardar, sp_vx_mapa_registros_guardar.
-- Idempotente. Fila de schema_migrations: la inserta el instalador.
-- Revertir: database/scripts/16_revertir_V018.sql
-- Aplica a: VERTEX_DEMO, VERTEX_REAL y VERTEX_PRUEBA
-- ============================================================

SET NOCOUNT ON;
GO

-- ------------------------------------------------------------
-- 1. TiposEquipo (ALTER) y semilla de tipos
-- ------------------------------------------------------------
IF COL_LENGTH('dbo.TiposEquipo', 'tipo_equipo_num') IS NULL
    ALTER TABLE dbo.TiposEquipo ADD tipo_equipo_num SMALLINT IDENTITY(1, 1) NOT NULL CONSTRAINT UQ_TipEq_num UNIQUE;
GO
IF COL_LENGTH('dbo.TiposEquipo', 'es_movil') IS NULL
    ALTER TABLE dbo.TiposEquipo ADD es_movil BIT NOT NULL CONSTRAINT DF_TipEq_movil DEFAULT 1;     -- relleno: CERO = movil
GO
IF COL_LENGTH('dbo.TiposEquipo', 'usa_roles') IS NULL
    ALTER TABLE dbo.TiposEquipo ADD usa_roles BIT NOT NULL CONSTRAINT DF_TipEq_roles DEFAULT 0;
GO
IF COL_LENGTH('dbo.TiposEquipo', 'prefijo_codigo') IS NULL
    ALTER TABLE dbo.TiposEquipo ADD prefijo_codigo VARCHAR(10) NULL;
GO

IF EXISTS (SELECT 1 FROM dbo.TiposEquipo WHERE codigo = 'CERO')
    UPDATE dbo.TiposEquipo SET es_movil = 1, usa_roles = 1, prefijo_codigo = ISNULL(prefijo_codigo, 'CERO-') WHERE codigo = 'CERO';
ELSE
    INSERT INTO dbo.TiposEquipo (tipo_equipo_id, codigo, nombre, descripcion, es_movil, usa_roles, prefijo_codigo)
    VALUES ('33333333-3333-3333-3333-333333333301', 'CERO', N'Equipo CERO', N'Aplicador de esmalte/engobe por cascada o campana', 1, 1, 'CERO-');
GO
IF NOT EXISTS (SELECT 1 FROM dbo.TiposEquipo WHERE codigo = 'MOTOR_TRAMO_CORREA')
    INSERT INTO dbo.TiposEquipo (codigo, nombre, descripcion, es_movil, usa_roles, prefijo_codigo)
    VALUES ('MOTOR_TRAMO_CORREA', N'Motor de tramo de correa', N'Motor de traccion de un tramo de correa de la linea (equipo fijo)', 0, 0, 'MT-');
GO

-- ------------------------------------------------------------
-- 2. FuncionesMotor
-- ------------------------------------------------------------
IF OBJECT_ID('dbo.FuncionesMotor', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.FuncionesMotor (
        funcion_motor_id SMALLINT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_FunMot PRIMARY KEY,
        tipo_equipo_id   SMALLINT     NOT NULL CONSTRAINT FK_FunMot_tipo REFERENCES dbo.TiposEquipo (tipo_equipo_num),
        codigo           VARCHAR(20)  NOT NULL,
        nombre           NVARCHAR(60) NOT NULL,
        activo           BIT          NOT NULL CONSTRAINT DF_FunMot_activo DEFAULT 1,
        CONSTRAINT UQ_FunMot UNIQUE (tipo_equipo_id, codigo)
    );
    PRINT '++ Tabla FuncionesMotor creada.';
END
GO
INSERT INTO dbo.FuncionesMotor (tipo_equipo_id, codigo, nombre)
SELECT t.tipo_equipo_num, v.codigo, v.nombre
FROM (VALUES
    ('CERO',               'BOMBA',           N'Bomba'),
    ('CERO',               'AGITADOR',        N'Agitador (aspas)'),
    ('MOTOR_TRAMO_CORREA', 'TRACCION_CORREA', N'Traccion de correa')
) AS v (tipo, codigo, nombre)
JOIN dbo.TiposEquipo t ON t.codigo = v.tipo
WHERE NOT EXISTS (SELECT 1 FROM dbo.FuncionesMotor f WHERE f.tipo_equipo_id = t.tipo_equipo_num AND f.codigo = v.codigo);
GO

-- ------------------------------------------------------------
-- 3. PerfilesEquipo: tipo corto, cantidades esperadas, perfiles y funciones
-- ------------------------------------------------------------
IF COL_LENGTH('dbo.PerfilesEquipo', 'tipo_equipo_num') IS NULL
    ALTER TABLE dbo.PerfilesEquipo ADD tipo_equipo_num SMALLINT NULL CONSTRAINT FK_Perfiles_tipo_num REFERENCES dbo.TiposEquipo (tipo_equipo_num);
GO
IF COL_LENGTH('dbo.PerfilesEquipo', 'motores_esperados') IS NULL
    ALTER TABLE dbo.PerfilesEquipo ADD motores_esperados TINYINT NOT NULL CONSTRAINT DF_Perfiles_motores DEFAULT 1;
GO
IF COL_LENGTH('dbo.PerfilesEquipo', 'sondas_esperadas') IS NULL
    ALTER TABLE dbo.PerfilesEquipo ADD sondas_esperadas TINYINT NOT NULL CONSTRAINT DF_Perfiles_sondas DEFAULT 1;
GO
IF COL_LENGTH('dbo.PerfilesEquipo', 'tomas_esperadas') IS NULL
    ALTER TABLE dbo.PerfilesEquipo ADD tomas_esperadas TINYINT NOT NULL CONSTRAINT DF_Perfiles_tomas DEFAULT 1;
GO

IF OBJECT_ID('dbo.PerfilesEquipoFuncion', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.PerfilesEquipoFuncion (
        perfil_id        UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_PerfFun_perfil  REFERENCES dbo.PerfilesEquipo (perfil_id),
        funcion_motor_id SMALLINT         NOT NULL CONSTRAINT FK_PerfFun_funcion REFERENCES dbo.FuncionesMotor (funcion_motor_id),
        CONSTRAINT PK_PerfFun PRIMARY KEY (perfil_id, funcion_motor_id)
    );
    PRINT '++ Tabla PerfilesEquipoFuncion creada.';
END
GO

-- el perfil estandar actual queda como CERO_SIMPLE
UPDATE dbo.PerfilesEquipo SET codigo = 'CERO_SIMPLE', nombre = N'CERO simple (solo bomba)'
WHERE codigo = 'CERO_ESTANDAR' AND NOT EXISTS (SELECT 1 FROM dbo.PerfilesEquipo x WHERE x.codigo = 'CERO_SIMPLE');
GO
UPDATE p SET tipo_equipo_num = t.tipo_equipo_num
FROM dbo.PerfilesEquipo p JOIN dbo.TiposEquipo t ON t.tipo_equipo_id = p.tipo_equipo_id
WHERE p.tipo_equipo_num IS NULL;
GO
IF NOT EXISTS (SELECT 1 FROM dbo.PerfilesEquipo WHERE codigo = 'CERO_SIMPLE')
    INSERT INTO dbo.PerfilesEquipo (perfil_id, tipo_equipo_id, tipo_equipo_num, codigo, nombre, descripcion, motores_esperados, sondas_esperadas, tomas_esperadas)
    SELECT '33333333-3333-3333-3333-333333333302', t.tipo_equipo_id, t.tipo_equipo_num, 'CERO_SIMPLE', N'CERO simple (solo bomba)',
           N'Un motor (bomba), una sonda y una toma', 1, 1, 1
    FROM dbo.TiposEquipo t WHERE t.codigo = 'CERO' AND NOT EXISTS (SELECT 1 FROM dbo.PerfilesEquipo WHERE perfil_id = '33333333-3333-3333-3333-333333333302');
GO
INSERT INTO dbo.PerfilesEquipo (tipo_equipo_id, tipo_equipo_num, codigo, nombre, descripcion, motores_esperados, sondas_esperadas, tomas_esperadas)
SELECT t.tipo_equipo_id, t.tipo_equipo_num, v.codigo, v.nombre, v.descripcion, v.m, v.s, v.tm
FROM (VALUES
    ('CERO',               'CERO_DOBLE',  N'CERO doble (bomba y agitador)', N'Dos motores (bomba y agitador), dos sondas y dos tomas; cada motor con su inversor', 2, 2, 2),
    ('MOTOR_TRAMO_CORREA', 'MOTOR_TRAMO', N'Motor de tramo',                N'Un motor de traccion de correa, una sonda y una toma permanente',                 1, 1, 1)
) AS v (tipo, codigo, nombre, descripcion, m, s, tm)
JOIN dbo.TiposEquipo t ON t.codigo = v.tipo
WHERE NOT EXISTS (SELECT 1 FROM dbo.PerfilesEquipo p WHERE p.codigo = v.codigo);
GO
INSERT INTO dbo.PerfilesEquipoFuncion (perfil_id, funcion_motor_id)
SELECT p.perfil_id, f.funcion_motor_id
FROM (VALUES ('CERO_SIMPLE', 'BOMBA'), ('CERO_DOBLE', 'BOMBA'), ('CERO_DOBLE', 'AGITADOR'), ('MOTOR_TRAMO', 'TRACCION_CORREA')) AS v (perfil, funcion)
JOIN dbo.PerfilesEquipo p ON p.codigo = v.perfil
JOIN dbo.FuncionesMotor f ON f.codigo = v.funcion
WHERE NOT EXISTS (SELECT 1 FROM dbo.PerfilesEquipoFuncion x WHERE x.perfil_id = p.perfil_id AND x.funcion_motor_id = f.funcion_motor_id);
GO
IF EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('dbo.PerfilesEquipo') AND name = 'tipo_equipo_num' AND is_nullable = 1)
   AND NOT EXISTS (SELECT 1 FROM dbo.PerfilesEquipo WHERE tipo_equipo_num IS NULL)
    ALTER TABLE dbo.PerfilesEquipo ALTER COLUMN tipo_equipo_num SMALLINT NOT NULL;
GO

-- ------------------------------------------------------------
-- 4. EquiposCero -> Equipos
-- ------------------------------------------------------------
IF OBJECT_ID('dbo.Equipos', 'U') IS NULL AND OBJECT_ID('dbo.EquiposCero', 'U') IS NOT NULL
    EXEC sp_rename 'dbo.EquiposCero', 'Equipos';       -- la PK equipo_id y todas las FK siguen validas
GO
IF COL_LENGTH('dbo.Equipos', 'tipo_equipo_num') IS NULL
    ALTER TABLE dbo.Equipos ADD tipo_equipo_num SMALLINT NULL CONSTRAINT FK_Equipos_tipo_num REFERENCES dbo.TiposEquipo (tipo_equipo_num);
GO
IF COL_LENGTH('dbo.Equipos', 'planta_id') IS NULL
    ALTER TABLE dbo.Equipos ADD planta_id UNIQUEIDENTIFIER NULL CONSTRAINT FK_Equipos_planta REFERENCES dbo.Plantas (planta_id);
GO
IF COL_LENGTH('dbo.Equipos', 'tramo_id') IS NULL
    ALTER TABLE dbo.Equipos ADD tramo_id INT NULL CONSTRAINT FK_Equipos_tramo REFERENCES dbo.TramosLinea (tramo_id);
GO
IF COL_LENGTH('dbo.Equipos', 'equipo_num') IS NULL
    ALTER TABLE dbo.Equipos ADD equipo_num SMALLINT IDENTITY(1, 1) NOT NULL CONSTRAINT UQ_Equipos_num UNIQUE;
GO
IF COL_LENGTH('dbo.Equipos', 'tiene_postdata') IS NULL
    ALTER TABLE dbo.Equipos ADD tiene_postdata BIT NOT NULL CONSTRAINT DF_EqCero_postdata DEFAULT 0;
GO

-- relleno: tipo corto desde el tipo GUID, planta desde el area, perfil SIMPLE
UPDATE e SET tipo_equipo_num = t.tipo_equipo_num
FROM dbo.Equipos e JOIN dbo.TiposEquipo t ON t.tipo_equipo_id = e.tipo_equipo_id
WHERE e.tipo_equipo_num IS NULL;
UPDATE e SET planta_id = a.planta_id
FROM dbo.Equipos e JOIN dbo.Areas a ON a.area_id = e.area_id
WHERE e.planta_id IS NULL;
UPDATE dbo.Equipos SET perfil_id = (SELECT perfil_id FROM dbo.PerfilesEquipo WHERE codigo = 'CERO_SIMPLE')
WHERE perfil_id IS NULL;
GO
IF EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('dbo.Equipos') AND name = 'tipo_equipo_num' AND is_nullable = 1)
   AND NOT EXISTS (SELECT 1 FROM dbo.Equipos WHERE tipo_equipo_num IS NULL)
    ALTER TABLE dbo.Equipos ALTER COLUMN tipo_equipo_num SMALLINT NOT NULL;
GO
IF EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('dbo.Equipos') AND name = 'planta_id' AND is_nullable = 1)
   AND NOT EXISTS (SELECT 1 FROM dbo.Equipos WHERE planta_id IS NULL)
    ALTER TABLE dbo.Equipos ALTER COLUMN planta_id UNIQUEIDENTIFIER NOT NULL;
GO
IF EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('dbo.Equipos') AND name = 'perfil_id' AND is_nullable = 1)
   AND NOT EXISTS (SELECT 1 FROM dbo.Equipos WHERE perfil_id IS NULL)
    ALTER TABLE dbo.Equipos ALTER COLUMN perfil_id UNIQUEIDENTIFIER NOT NULL;
GO

-- Vista de compatibilidad EquiposCero (solo tipo CERO, mismas columnas de V002) y trigger de insercion: los seeds y
-- scripts actuales insertan en dbo.EquiposCero con el tipo GUID; el trigger completa tipo corto y planta.
DECLARE @n NVARCHAR(40) = N'a' + NCHAR(241) + N'o_fabricacion';
DECLARE @sql NVARCHAR(MAX) = N'CREATE OR ALTER VIEW dbo.EquiposCero AS
SELECT e.equipo_id, e.codigo, e.nombre, e.descripcion, e.tipo_equipo_id, e.perfil_id, e.area_id, e.linea_id,
       e.num_serie, e.fabricante, e.modelo, e.' + QUOTENAME(@n) + N', e.activo, e.creado_en
FROM dbo.Equipos e
JOIN dbo.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num
WHERE t.codigo = ''CERO''';
EXEC (@sql);
SET @sql = N'CREATE OR ALTER TRIGGER dbo.TR_EquiposCero_insertar ON dbo.EquiposCero INSTEAD OF INSERT AS
BEGIN
    SET NOCOUNT ON;
    INSERT INTO dbo.Equipos (equipo_id, codigo, nombre, descripcion, tipo_equipo_id, tipo_equipo_num, perfil_id, area_id, linea_id,
                             planta_id, num_serie, fabricante, modelo, ' + QUOTENAME(@n) + N', activo, creado_en)
    SELECT COALESCE(i.equipo_id, NEWID()), i.codigo, i.nombre, i.descripcion, i.tipo_equipo_id, t.tipo_equipo_num,
           COALESCE(i.perfil_id, (SELECT perfil_id FROM dbo.PerfilesEquipo WHERE codigo = ''CERO_SIMPLE'')),
           i.area_id, i.linea_id, a.planta_id, i.num_serie, i.fabricante, i.modelo, i.' + QUOTENAME(@n) + N',
           COALESCE(i.activo, 1), COALESCE(i.creado_en, SYSUTCDATETIME())
    FROM inserted i
    JOIN dbo.TiposEquipo t ON t.tipo_equipo_id = i.tipo_equipo_id
    JOIN dbo.Areas a       ON a.area_id = i.area_id;
END';
EXEC (@sql);
GO

-- ------------------------------------------------------------
-- 5. Modelos de inversor, mapa de registros, catalogo de fallas
-- ------------------------------------------------------------
IF OBJECT_ID('dbo.ModelosInversor', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.ModelosInversor (
        modelo_inversor_id SMALLINT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_ModInv PRIMARY KEY,
        marca     NVARCHAR(60) NOT NULL,
        modelo    NVARCHAR(60) NOT NULL,
        protocolo VARCHAR(12)  NOT NULL CONSTRAINT CK_ModInv_protocolo CHECK (protocolo IN ('MODBUS_RTU', 'MODBUS_TCP', 'OTRO')),
        funciones_modbus VARCHAR(20) NULL,
        baudios   INT          NULL,
        paridad   CHAR(1)      NULL,
        notas     NVARCHAR(300) NULL,
        activo    BIT          NOT NULL CONSTRAINT DF_ModInv_activo DEFAULT 1,
        CONSTRAINT UQ_ModInv UNIQUE (marca, modelo)
    );
    PRINT '++ Tabla ModelosInversor creada.';
END
GO
IF OBJECT_ID('dbo.MapaRegistrosInversor', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.MapaRegistrosInversor (
        mapa_id            INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_MapaReg PRIMARY KEY,
        modelo_inversor_id SMALLINT         NOT NULL CONSTRAINT FK_MapaReg_modelo   REFERENCES dbo.ModelosInversor (modelo_inversor_id),
        variable_id        UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_MapaReg_variable REFERENCES dbo.Variables (variable_id),
        registro           VARCHAR(12)      NOT NULL,
        registro_alto      VARCHAR(12)      NULL,
        tipo_dato          VARCHAR(6)       NOT NULL CONSTRAINT CK_MapaReg_tipo CHECK (tipo_dato IN ('UINT16', 'INT16', 'UINT32', 'BITS')),
        escala             DECIMAL(12, 6)   NOT NULL CONSTRAINT DF_MapaReg_escala DEFAULT 1,
        columna_lectura    SYSNAME          NULL,
        confirmado         BIT              NOT NULL CONSTRAINT DF_MapaReg_confirmado DEFAULT 0,
        vigente_desde      DATETIME2(0)     NOT NULL,
        vigente_hasta      DATETIME2(0)     NULL
    );
    PRINT '++ Tabla MapaRegistrosInversor creada.';
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_MapaReg_vigente' AND object_id = OBJECT_ID('dbo.MapaRegistrosInversor'))
    CREATE UNIQUE INDEX UX_MapaReg_vigente ON dbo.MapaRegistrosInversor (modelo_inversor_id, variable_id) WHERE vigente_hasta IS NULL;
GO
IF OBJECT_ID('dbo.CodigosFallaInversor', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.CodigosFallaInversor (
        codigo_falla_id    SMALLINT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_CodFalla PRIMARY KEY,
        modelo_inversor_id SMALLINT     NOT NULL CONSTRAINT FK_CodFalla_modelo REFERENCES dbo.ModelosInversor (modelo_inversor_id),
        sigla              VARCHAR(8)   NOT NULL,
        descripcion        NVARCHAR(200) NOT NULL,
        grupo              VARCHAR(14)  NOT NULL CONSTRAINT CK_CodFalla_grupo
                           CHECK (grupo IN ('SOBRECORRIENTE', 'TENSION', 'TERMICA', 'SOBRECARGA', 'COMUNICACION', 'OTRA')),
        es_alarma          BIT          NOT NULL,
        valor_registro     SMALLINT     NULL,        -- numero del registro de falla: se llena desde el manual
        CONSTRAINT UQ_CodFalla UNIQUE (modelo_inversor_id, sigla)
    );
    PRINT '++ Tabla CodigosFallaInversor creada.';
END
GO

-- Semilla de modelos: Yaskawa GA500 y "Por confirmar" (inversor del agitador mientras no se sepa el modelo)
INSERT INTO dbo.ModelosInversor (marca, modelo, protocolo, funciones_modbus, notas)
SELECT v.marca, v.modelo, v.protocolo, v.funciones, v.notas
FROM (VALUES
    (N'Yaskawa',       N'GA500',        'MODBUS_RTU', '03,08,10', N'Funciones 03, 08 y 10 (hex); no admite la 04. Mapa del estudio de F03.'),
    (N'Por confirmar', N'Por confirmar', 'OTRO',      NULL,       N'Inversor del agitador: modelo por confirmar; mapa vacio, sus lecturas electricas llegan NULL.')
) AS v (marca, modelo, protocolo, funciones, notas)
WHERE NOT EXISTS (SELECT 1 FROM dbo.ModelosInversor m WHERE m.marca = v.marca AND m.modelo = v.modelo);
GO

-- Fallas del GA500 (siglas del estudio F03; valor_registro NULL hasta leerlo del manual)
INSERT INTO dbo.CodigosFallaInversor (modelo_inversor_id, sigla, descripcion, grupo, es_alarma)
SELECT m.modelo_inversor_id, v.sigla, v.descripcion, v.grupo, 0
FROM (VALUES
    ('oC',  N'Sobrecorriente',                    'SOBRECORRIENTE'),
    ('ov',  N'Sobretension del bus DC',           'TENSION'),
    ('Uv',  N'Baja tension del bus DC',           'TENSION'),
    ('oH1', N'Sobrecalentamiento del disipador',  'TERMICA'),
    ('oL1', N'Sobrecarga del motor',              'SOBRECARGA'),
    ('oL2', N'Sobrecarga del inversor',           'SOBRECARGA'),
    ('LF',  N'Perdida de fase de salida',         'OTRA'),
    ('PF',  N'Perdida de fase de entrada',        'TENSION')
) AS v (sigla, descripcion, grupo)
JOIN dbo.ModelosInversor m ON m.marca = N'Yaskawa' AND m.modelo = N'GA500'
WHERE NOT EXISTS (SELECT 1 FROM dbo.CodigosFallaInversor c WHERE c.modelo_inversor_id = m.modelo_inversor_id AND c.sigla = v.sigla);
GO

-- Mapa del GA500 para las variables que ya existian (U1-xx del estudio F03); confirmado = 0 hasta la prueba de banco.
-- La escala de corriente (0042: 8192 = nominal) y de potencia queda por fijar en banco.
INSERT INTO dbo.MapaRegistrosInversor (modelo_inversor_id, variable_id, registro, tipo_dato, escala, columna_lectura, confirmado, vigente_desde)
SELECT m.modelo_inversor_id, x.variable_id, v.registro, v.tipo_dato, v.escala, v.columna, 0, '2026-07-01'
FROM (VALUES
    ('CORRIENTE_MOTOR',  '0042', 'UINT16', 1.0,  'corr_prom_ca'),
    ('VOLTAJE_MOTOR',    '0045', 'UINT16', 0.1,  'volt_sal_prom_dv'),
    ('POTENCIA_MOT',     '0047', 'INT16',  1.0,  'pot_prom_w'),
    ('FRECUENCIA_RED',   '0041', 'UINT16', 0.01, 'frec_prom_chz'),
    ('FRECUENCIA_SALIDA','0041', 'UINT16', 0.01, 'frec_prom_chz')
) AS v (codigo, registro, tipo_dato, escala, columna)
JOIN dbo.Variables x ON x.codigo = v.codigo
JOIN dbo.ModelosInversor m ON m.marca = N'Yaskawa' AND m.modelo = N'GA500'
WHERE NOT EXISTS (SELECT 1 FROM dbo.MapaRegistrosInversor r WHERE r.modelo_inversor_id = m.modelo_inversor_id AND r.variable_id = x.variable_id AND r.vigente_hasta IS NULL);
GO

-- ------------------------------------------------------------
-- 6. Inversores
-- ------------------------------------------------------------
IF COL_LENGTH('dbo.Inversores', 'inversor_num') IS NULL
    ALTER TABLE dbo.Inversores ADD inversor_num SMALLINT IDENTITY(1, 1) NOT NULL CONSTRAINT UQ_Inv_num UNIQUE;
GO
IF COL_LENGTH('dbo.Inversores', 'modelo_inversor_id') IS NULL
    ALTER TABLE dbo.Inversores ADD modelo_inversor_id SMALLINT NULL CONSTRAINT FK_Inv_modelo REFERENCES dbo.ModelosInversor (modelo_inversor_id);
GO
IF COL_LENGTH('dbo.Inversores', 'corriente_nominal_ca') IS NULL
    ALTER TABLE dbo.Inversores ADD corriente_nominal_ca SMALLINT NULL;
GO
IF COL_LENGTH('dbo.Inversores', 'corriente_motor_programada_ca') IS NULL
    ALTER TABLE dbo.Inversores ADD corriente_motor_programada_ca SMALLINT NULL;
GO
IF COL_LENGTH('dbo.Inversores', 'direccion_modbus') IS NULL
    ALTER TABLE dbo.Inversores ADD direccion_modbus TINYINT NULL CONSTRAINT CK_Inv_modbus CHECK (direccion_modbus BETWEEN 1 AND 247);
GO
IF COL_LENGTH('dbo.Inversores', 'potencia_kw') IS NULL
    ALTER TABLE dbo.Inversores ADD potencia_kw DECIMAL(6, 2) NULL;
GO
IF COL_LENGTH('dbo.Inversores', 'firmware') IS NULL
    ALTER TABLE dbo.Inversores ADD firmware VARCHAR(20) NULL;
GO
IF COL_LENGTH('dbo.Inversores', 'motor_id') IS NULL
    ALTER TABLE dbo.Inversores ADD motor_id UNIQUEIDENTIFIER NULL CONSTRAINT FK_Inv_motor REFERENCES dbo.Motores (motor_id);   -- inversor propio de un motor de tramo, sin toma
GO

-- relleno: todos los inversores existentes son GA500
UPDATE i SET modelo_inversor_id = m.modelo_inversor_id
FROM dbo.Inversores i
JOIN dbo.ModelosInversor m ON m.marca = N'Yaskawa' AND m.modelo = N'GA500'
WHERE i.modelo_inversor_id IS NULL;
GO
IF EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('dbo.Inversores') AND name = 'modelo_inversor_id' AND is_nullable = 1)
   AND NOT EXISTS (SELECT 1 FROM dbo.Inversores WHERE modelo_inversor_id IS NULL)
    ALTER TABLE dbo.Inversores ALTER COLUMN modelo_inversor_id SMALLINT NOT NULL;
GO

-- Una sola verdad del mapa: se quita Inversores.perfil_id y las dos tablas de V012 se congelan como *_V012
IF OBJECT_ID(N'dbo.FK_Inv_perfil') IS NOT NULL
    ALTER TABLE dbo.Inversores DROP CONSTRAINT FK_Inv_perfil;
GO
IF COL_LENGTH('dbo.Inversores', 'perfil_id') IS NOT NULL
    ALTER TABLE dbo.Inversores DROP COLUMN perfil_id;
GO
IF OBJECT_ID('dbo.PerfilesRegistros', 'U') IS NOT NULL AND OBJECT_ID('dbo.PerfilesRegistros_V012', 'U') IS NULL
    EXEC sp_rename 'dbo.PerfilesRegistros', 'PerfilesRegistros_V012';
GO
IF OBJECT_ID('dbo.PerfilRegistroVariables', 'U') IS NOT NULL AND OBJECT_ID('dbo.PerfilRegistroVariables_V012', 'U') IS NULL
    EXEC sp_rename 'dbo.PerfilRegistroVariables', 'PerfilRegistroVariables_V012';
GO
CREATE OR ALTER VIEW dbo.PerfilesRegistros AS
SELECT COALESCE(v.perfil_id, CAST(CAST(m.modelo_inversor_id AS BINARY(16)) AS UNIQUEIDENTIFIER)) AS perfil_id,
       CAST(COALESCE(v.codigo, UPPER(REPLACE(m.modelo, N' ', N'_'))) AS VARCHAR(30))              AS codigo,
       CAST(m.modelo AS NVARCHAR(100))                                                            AS modelo_inversor,
       COALESCE(v.descripcion, m.notas)                                                           AS descripcion,
       COALESCE(v.creado_en, CAST('20260101' AS DATETIME2(3)))                                    AS creado_en
FROM dbo.ModelosInversor m
LEFT JOIN dbo.PerfilesRegistros_V012 v ON v.modelo_inversor = m.modelo;
GO
CREATE OR ALTER VIEW dbo.PerfilRegistroVariables AS
SELECT p.perfil_id, r.variable_id
FROM dbo.MapaRegistrosInversor r
JOIN dbo.ModelosInversor m ON m.modelo_inversor_id = r.modelo_inversor_id
JOIN dbo.PerfilesRegistros p ON p.modelo_inversor = m.modelo
WHERE r.vigente_hasta IS NULL;
GO

-- ------------------------------------------------------------
-- 7. Roles de equipo (historial)
-- ------------------------------------------------------------
IF OBJECT_ID('dbo.EquipoRolHistorial', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.EquipoRolHistorial (
        rol_hist_id INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_EqRol PRIMARY KEY,
        equipo_id   UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_EqRol_equipo REFERENCES dbo.Equipos (equipo_id),
        rol         VARCHAR(9)       NOT NULL CONSTRAINT CK_EqRol_rol CHECK (rol IN ('PRINCIPAL', 'AUXILIAR', 'RESERVA')),
        principal_equipo_id UNIQUEIDENTIFIER NULL CONSTRAINT FK_EqRol_principal REFERENCES dbo.Equipos (equipo_id),
        linea_id    UNIQUEIDENTIFIER NULL CONSTRAINT FK_EqRol_linea REFERENCES dbo.Lineas (linea_id),
        desde       DATETIME2(3)     NOT NULL,
        hasta       DATETIME2(3)     NULL,
        motivo      NVARCHAR(300)    NULL,
        usuario_id  UNIQUEIDENTIFIER NULL,
        origen      VARCHAR(10)      NOT NULL CONSTRAINT DF_EqRol_origen DEFAULT 'MANUAL',
        CONSTRAINT CK_EqRol_aux    CHECK ((rol = 'AUXILIAR' AND principal_equipo_id IS NOT NULL) OR (rol <> 'AUXILIAR' AND principal_equipo_id IS NULL)),
        CONSTRAINT CK_EqRol_fechas CHECK (hasta IS NULL OR hasta > desde)
    );
    PRINT '++ Tabla EquipoRolHistorial creada.';
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_EqRol_vigente' AND object_id = OBJECT_ID('dbo.EquipoRolHistorial'))
    CREATE UNIQUE INDEX UX_EqRol_vigente ON dbo.EquipoRolHistorial (equipo_id) WHERE hasta IS NULL;
GO

-- ------------------------------------------------------------
-- 8. Motores: funcion y placa
-- ------------------------------------------------------------
IF COL_LENGTH('dbo.Motores', 'funcion_motor_id') IS NULL
    ALTER TABLE dbo.Motores ADD funcion_motor_id SMALLINT NULL CONSTRAINT FK_Motores_funcion REFERENCES dbo.FuncionesMotor (funcion_motor_id);
GO
IF COL_LENGTH('dbo.Motores', 'tiene_reductor') IS NULL
    ALTER TABLE dbo.Motores ADD tiene_reductor BIT NOT NULL CONSTRAINT DF_Motores_reductor DEFAULT 0;
GO
IF COL_LENGTH('dbo.Motores', 'corriente_nominal_a') IS NULL ALTER TABLE dbo.Motores ADD corriente_nominal_a DECIMAL(6, 2) NULL;
GO
IF COL_LENGTH('dbo.Motores', 'voltaje_nominal_v') IS NULL ALTER TABLE dbo.Motores ADD voltaje_nominal_v SMALLINT NULL;
GO
IF COL_LENGTH('dbo.Motores', 'frecuencia_nominal_hz') IS NULL ALTER TABLE dbo.Motores ADD frecuencia_nominal_hz DECIMAL(4, 1) NULL;
GO
IF COL_LENGTH('dbo.Motores', 'polos') IS NULL ALTER TABLE dbo.Motores ADD polos TINYINT NULL;
GO
IF COL_LENGTH('dbo.Motores', 'factor_potencia') IS NULL ALTER TABLE dbo.Motores ADD factor_potencia DECIMAL(3, 2) NULL;
GO
IF COL_LENGTH('dbo.Motores', 'eficiencia_pct') IS NULL ALTER TABLE dbo.Motores ADD eficiencia_pct DECIMAL(4, 1) NULL;
GO
IF COL_LENGTH('dbo.Motores', 'factor_servicio') IS NULL ALTER TABLE dbo.Motores ADD factor_servicio DECIMAL(3, 2) NULL;
GO
IF COL_LENGTH('dbo.Motores', 'placa_verificada') IS NULL
    ALTER TABLE dbo.Motores ADD placa_verificada BIT NOT NULL CONSTRAINT DF_Motores_placa DEFAULT 0;
GO
-- C3-14 y placa completa
IF COL_LENGTH('dbo.Motores', 'conexion') IS NULL
    ALTER TABLE dbo.Motores ADD conexion VARCHAR(4) NULL CONSTRAINT CK_Motores_conexion CHECK (conexion IN ('Y', 'D', 'D_Y'));   -- Y estrella, D triangulo
GO
IF COL_LENGTH('dbo.Motores', 'regimen_alterno_json') IS NULL ALTER TABLE dbo.Motores ADD regimen_alterno_json NVARCHAR(600) NULL;
GO
IF COL_LENGTH('dbo.Motores', 'marca') IS NULL ALTER TABLE dbo.Motores ADD marca NVARCHAR(40) NULL;
GO
IF COL_LENGTH('dbo.Motores', 'corriente_nominal_alt_a') IS NULL ALTER TABLE dbo.Motores ADD corriente_nominal_alt_a DECIMAL(6, 2) NULL;
GO
IF COL_LENGTH('dbo.Motores', 'voltaje_trabajo_v') IS NULL ALTER TABLE dbo.Motores ADD voltaje_trabajo_v SMALLINT NULL;
GO
IF COL_LENGTH('dbo.Motores', 'clase_eficiencia') IS NULL ALTER TABLE dbo.Motores ADD clase_eficiencia VARCHAR(4) NULL;
GO
IF COL_LENGTH('dbo.Motores', 'montaje') IS NULL ALTER TABLE dbo.Motores ADD montaje VARCHAR(12) NULL;
GO
IF COL_LENGTH('dbo.Motores', 'ip') IS NULL ALTER TABLE dbo.Motores ADD ip VARCHAR(4) NULL;
GO
IF COL_LENGTH('dbo.Motores', 'clase_aislamiento') IS NULL ALTER TABLE dbo.Motores ADD clase_aislamiento CHAR(1) NULL;
GO
IF COL_LENGTH('dbo.Motores', 'servicio') IS NULL ALTER TABLE dbo.Motores ADD servicio VARCHAR(8) NULL;
GO
IF COL_LENGTH('dbo.Motores', 'rodamiento_de') IS NULL ALTER TABLE dbo.Motores ADD rodamiento_de VARCHAR(20) NULL;
GO
IF COL_LENGTH('dbo.Motores', 'rodamiento_nde') IS NULL ALTER TABLE dbo.Motores ADD rodamiento_nde VARCHAR(20) NULL;
GO
IF COL_LENGTH('dbo.Motores', 'peso_kg') IS NULL ALTER TABLE dbo.Motores ADD peso_kg DECIMAL(5, 1) NULL;
GO
IF COL_LENGTH('dbo.Motores', 'fabricado') IS NULL ALTER TABLE dbo.Motores ADD fabricado VARCHAR(7) NULL;      -- 'aaaa-mm'
GO
IF OBJECT_ID(N'dbo.CK_Motores_placa') IS NULL
    ALTER TABLE dbo.Motores ADD CONSTRAINT CK_Motores_placa CHECK (placa_verificada = 0 OR corriente_nominal_a IS NOT NULL);
GO

-- relleno: los motores actuales son BOMBA
UPDATE m SET funcion_motor_id = f.funcion_motor_id
FROM dbo.Motores m
JOIN dbo.FuncionesMotor f ON f.codigo = 'BOMBA'
JOIN dbo.TiposEquipo t ON t.tipo_equipo_num = f.tipo_equipo_id AND t.codigo = 'CERO'
WHERE m.funcion_motor_id IS NULL;
GO
IF EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('dbo.Motores') AND name = 'funcion_motor_id' AND is_nullable = 1)
   AND NOT EXISTS (SELECT 1 FROM dbo.Motores WHERE funcion_motor_id IS NULL)
    ALTER TABLE dbo.Motores ALTER COLUMN funcion_motor_id SMALLINT NOT NULL;
GO

-- Placas leidas de las fotos (04/12; placa_verificada = 1). Todo motor BOMBA = Cemer IE1-MSE90S-4, todo AGITADOR = Techtop T713-4.
-- Cemer: placa 480 V estrella 2,5 A; trabaja a 440 V (decision 90) y 60 Hz.
UPDATE m SET
    marca = N'Cemer', modelo = N'IE1-MSE90S-4', potencia_kw = 1.32, conexion = 'Y',
    voltaje_nominal_v = 480, voltaje_trabajo_v = 440, corriente_nominal_a = 2.5, corriente_nominal_alt_a = 4.3,
    frecuencia_nominal_hz = 60, rpm_nominal = 1680, polos = 4, factor_potencia = 0.79, eficiencia_pct = 81.5, factor_servicio = NULL,
    clase_eficiencia = 'IE1', montaje = 'VERTICAL', ip = 'IP55', clase_aislamiento = 'F', servicio = 'S3-75%',
    rodamiento_de = '6205 2RS C3', rodamiento_nde = '6205 2RS C3', tiene_reductor = 0,
    regimen_alterno_json = N'{"D":{"v":275,"a":4.3},"50":{"kw":1.1,"v":[230,400],"a":[4.6,2.7],"rpm":1400,"ef":75}}',
    placa_verificada = 1
FROM dbo.Motores m
JOIN dbo.FuncionesMotor f ON f.funcion_motor_id = m.funcion_motor_id
WHERE f.codigo = 'BOMBA';
-- Techtop: trabaja en estrella a 440 V, 1,49 A (decision 90); horizontal con reductor, brida IM B5
UPDATE m SET
    marca = N'Techtop', modelo = N'T713-4', potencia_kw = 0.55, conexion = 'Y', tiene_reductor = 1,
    voltaje_nominal_v = 440, voltaje_trabajo_v = 440, corriente_nominal_a = 1.49, corriente_nominal_alt_a = 2.71,
    frecuencia_nominal_hz = 60, rpm_nominal = 1715, polos = 4, factor_potencia = 0.66, eficiencia_pct = 81.1, factor_servicio = 1.00,
    clase_eficiencia = 'IE3', montaje = 'IM_B5', ip = 'IP55', clase_aislamiento = 'F', servicio = 'S1',
    rodamiento_de = '6202 2RZ C3', rodamiento_nde = '6202 2RZ C3', peso_kg = 8.2, fabricado = '2023-03',
    regimen_alterno_json = N'{"D":{"v":220,"a":2.71},"230_400":{"v":[230,400],"a":[2.58,1.49]},"260_440":{"v":[260,440],"a":[2.58,1.49]}}',
    placa_verificada = 1
FROM dbo.Motores m
JOIN dbo.FuncionesMotor f ON f.funcion_motor_id = m.funcion_motor_id
WHERE f.codigo = 'AGITADOR';
GO

-- ------------------------------------------------------------
-- 9. EquipoMotorHistorial, AsignacionSondaCero, TomaInversorHistorial: funcion / motor
-- ------------------------------------------------------------
IF COL_LENGTH('dbo.EquipoMotorHistorial', 'funcion_motor_id') IS NULL
    ALTER TABLE dbo.EquipoMotorHistorial ADD funcion_motor_id SMALLINT NULL CONSTRAINT FK_EMHist_funcion REFERENCES dbo.FuncionesMotor (funcion_motor_id);
GO
IF COL_LENGTH('dbo.AsignacionSondaCero', 'funcion_motor_id') IS NULL
    ALTER TABLE dbo.AsignacionSondaCero ADD funcion_motor_id SMALLINT NULL CONSTRAINT FK_AsigSC_funcion REFERENCES dbo.FuncionesMotor (funcion_motor_id);
GO
IF COL_LENGTH('dbo.TomaInversorHistorial', 'motor_id') IS NULL
    ALTER TABLE dbo.TomaInversorHistorial ADD motor_id UNIQUEIDENTIFIER NULL CONSTRAINT FK_TomaInv_motor REFERENCES dbo.Motores (motor_id);
GO

DECLARE @bomba SMALLINT = (SELECT f.funcion_motor_id FROM dbo.FuncionesMotor f JOIN dbo.TiposEquipo t ON t.tipo_equipo_num = f.tipo_equipo_id
                           WHERE t.codigo = 'CERO' AND f.codigo = 'BOMBA');
UPDATE dbo.EquipoMotorHistorial SET funcion_motor_id = @bomba WHERE funcion_motor_id IS NULL;
UPDATE dbo.AsignacionSondaCero  SET funcion_motor_id = @bomba WHERE funcion_motor_id IS NULL;
-- motor de la toma: el motor del CERO conectado (vigente, o el ultimo)
UPDATE t SET motor_id = (SELECT TOP (1) h.motor_id FROM dbo.EquipoMotorHistorial h WHERE h.equipo_id = t.equipo_id
                         ORDER BY CASE WHEN h.fecha_fin IS NULL THEN 0 ELSE 1 END, h.fecha_inicio DESC)
FROM dbo.TomaInversorHistorial t
WHERE t.motor_id IS NULL AND t.equipo_id IS NOT NULL;
GO
IF EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('dbo.EquipoMotorHistorial') AND name = 'funcion_motor_id' AND is_nullable = 1)
   AND NOT EXISTS (SELECT 1 FROM dbo.EquipoMotorHistorial WHERE funcion_motor_id IS NULL)
    ALTER TABLE dbo.EquipoMotorHistorial ALTER COLUMN funcion_motor_id SMALLINT NOT NULL;
GO
IF EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('dbo.AsignacionSondaCero') AND name = 'funcion_motor_id' AND is_nullable = 1)
   AND NOT EXISTS (SELECT 1 FROM dbo.AsignacionSondaCero WHERE funcion_motor_id IS NULL)
    ALTER TABLE dbo.AsignacionSondaCero ALTER COLUMN funcion_motor_id SMALLINT NOT NULL;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_EMHist_equipo_funcion' AND object_id = OBJECT_ID('dbo.EquipoMotorHistorial'))
    CREATE UNIQUE INDEX UX_EMHist_equipo_funcion ON dbo.EquipoMotorHistorial (equipo_id, funcion_motor_id) WHERE fecha_fin IS NULL;
GO
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_AsigSC_cero_abierta' AND object_id = OBJECT_ID('dbo.AsignacionSondaCero'))
    DROP INDEX UX_AsigSC_cero_abierta ON dbo.AsignacionSondaCero;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_AsigSC_equipo_funcion_abierta' AND object_id = OBJECT_ID('dbo.AsignacionSondaCero'))
    CREATE UNIQUE INDEX UX_AsigSC_equipo_funcion_abierta ON dbo.AsignacionSondaCero (equipo_id, funcion_motor_id) WHERE hasta IS NULL;
GO
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_TomaInv_cero_abierto' AND object_id = OBJECT_ID('dbo.TomaInversorHistorial'))
    DROP INDEX UX_TomaInv_cero_abierto ON dbo.TomaInversorHistorial;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_TomaInv_equipo_motor_abierto' AND object_id = OBJECT_ID('dbo.TomaInversorHistorial'))
    CREATE UNIQUE INDEX UX_TomaInv_equipo_motor_abierto ON dbo.TomaInversorHistorial (equipo_id, motor_id)
        WHERE hasta IS NULL AND equipo_id IS NOT NULL;      -- un CERO doble ocupa dos tomas; un fijo, la suya para siempre
GO

-- ------------------------------------------------------------
-- 10. Componentes serializados
-- ------------------------------------------------------------
IF OBJECT_ID('dbo.TiposComponente', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.TiposComponente (
        tipo_componente_id SMALLINT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_TipComp PRIMARY KEY,
        codigo        VARCHAR(30)   NOT NULL CONSTRAINT UQ_TipComp_codigo UNIQUE,
        nombre        NVARCHAR(100) NOT NULL,
        es_serializado BIT          NOT NULL CONSTRAINT DF_TipComp_serial DEFAULT 0,
        tipo_equipo_id SMALLINT     NULL CONSTRAINT FK_TipComp_tipo   REFERENCES dbo.TiposEquipo (tipo_equipo_num),
        perfil_id      UNIQUEIDENTIFIER NULL CONSTRAINT FK_TipComp_perfil REFERENCES dbo.PerfilesEquipo (perfil_id)     -- NULL = aplica a todos
    );
    PRINT '++ Tabla TiposComponente creada.';
END
GO
IF OBJECT_ID('dbo.Componentes', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Componentes (
        componente_id      INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_Componentes PRIMARY KEY,
        tipo_componente_id SMALLINT     NOT NULL CONSTRAINT FK_Comp_tipo REFERENCES dbo.TiposComponente (tipo_componente_id),
        serie              VARCHAR(50)  NULL,
        descripcion        NVARCHAR(200) NULL,
        estado             VARCHAR(6)   NOT NULL CONSTRAINT DF_Comp_estado DEFAULT 'ACTIVO' CONSTRAINT CK_Comp_estado CHECK (estado IN ('ACTIVO', 'BAJA')),
        creado_en          DATETIME2(3) NOT NULL CONSTRAINT DF_Comp_creado DEFAULT SYSUTCDATETIME()
    );
    PRINT '++ Tabla Componentes creada.';
END
GO
IF OBJECT_ID('dbo.EquipoComponenteHistorial', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.EquipoComponenteHistorial (
        hist_id        INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_EqComp PRIMARY KEY,
        equipo_id      UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_EqComp_equipo     REFERENCES dbo.Equipos (equipo_id),
        componente_id  INT              NOT NULL CONSTRAINT FK_EqComp_componente REFERENCES dbo.Componentes (componente_id),
        desde          DATETIME2(3)     NOT NULL,
        hasta          DATETIME2(3)     NULL,
        motivo         NVARCHAR(300)    NULL,
        intervencion_id UNIQUEIDENTIFIER NULL,
        CONSTRAINT CK_EqComp_fechas CHECK (hasta IS NULL OR hasta > desde)
    );
    PRINT '++ Tabla EquipoComponenteHistorial creada.';
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_EqComp_vigente' AND object_id = OBJECT_ID('dbo.EquipoComponenteHistorial'))
    CREATE UNIQUE INDEX UX_EqComp_vigente ON dbo.EquipoComponenteHistorial (componente_id) WHERE hasta IS NULL;
GO

-- 17 tipos del CERO (POSTDATA incluido) + MOTOR_TRACCION y REDUCTOR_TRAMO del tramo = 19
INSERT INTO dbo.TiposComponente (codigo, nombre, es_serializado, tipo_equipo_id, perfil_id)
SELECT v.codigo, v.nombre, v.serial, t.tipo_equipo_num,
       CASE WHEN v.perfil IS NULL THEN NULL ELSE (SELECT perfil_id FROM dbo.PerfilesEquipo WHERE codigo = v.perfil) END
FROM (VALUES
    ('MOTOR_BOMBA',         N'Motor de la bomba',          1, 'CERO', NULL),
    ('MOTOR_AGITADOR',      N'Motor del agitador (aspas)', 1, 'CERO', 'CERO_DOBLE'),
    ('CUERPO_BOMBA',        N'Cuerpo de bomba',            1, 'CERO', NULL),
    ('REDUCTOR_2K',         N'Reductor 2K',                1, 'CERO', NULL),
    ('POSTDATA',            N'Filtro + sensor de volumen (postdata)', 1, 'CERO', NULL),
    ('IMPELLER',            N'Impeller',                   0, 'CERO', NULL),
    ('RODAMIENTO',          N'Rodamientos',                0, 'CERO', NULL),
    ('SELLO',               N'Sellos',                     0, 'CERO', NULL),
    ('EJE',                 N'Eje',                        0, 'CERO', NULL),
    ('CAMPANA',             N'Campana',                    0, 'CERO', NULL),
    ('PIN_ELASTICO',        N'Pin elastico',               0, 'CERO', NULL),
    ('ACOPLE_ARANA',        N'Arana / acople de goma',     0, 'CERO', NULL),
    ('VALVULA_SAUDER_3_4',  N'Valvula Sauder 3/4"',        0, 'CERO', NULL),
    ('VALVULA_SAUDER_1',    N'Valvula Sauder 1"',          0, 'CERO', NULL),
    ('VALVULA_PALANCA_3_4', N'Valvula de palanca 3/4"',    0, 'CERO', NULL),
    ('MANGUERA_APLICACION', N'Manguera de aplicacion',     0, 'CERO', NULL),
    ('CODO_RETORNO',        N'Codos de retorno',           0, 'CERO', NULL),
    ('MOTOR_TRACCION',      N'Motor de traccion del tramo', 1, 'MOTOR_TRAMO_CORREA', NULL),
    ('REDUCTOR_TRAMO',      N'Reductor del tramo',          1, 'MOTOR_TRAMO_CORREA', NULL)
) AS v (codigo, nombre, serial, tipo, perfil)
JOIN dbo.TiposEquipo t ON t.codigo = v.tipo
WHERE NOT EXISTS (SELECT 1 FROM dbo.TiposComponente c WHERE c.codigo = v.codigo);
GO

-- ------------------------------------------------------------
-- 11. Triggers "no borrar" (historiales y mapa)
-- ------------------------------------------------------------
IF OBJECT_ID('dbo.TR_EqRol_no_borrar', 'TR') IS NULL
    EXEC ('CREATE TRIGGER dbo.TR_EqRol_no_borrar ON dbo.EquipoRolHistorial INSTEAD OF DELETE AS
           BEGIN THROW 50400, N''El historial de roles de equipo no se borra.'', 1; END');
GO
IF OBJECT_ID('dbo.TR_EqComp_no_borrar', 'TR') IS NULL
    EXEC ('CREATE TRIGGER dbo.TR_EqComp_no_borrar ON dbo.EquipoComponenteHistorial INSTEAD OF DELETE AS
           BEGIN THROW 50400, N''El historial de componentes por equipo no se borra.'', 1; END');
GO
IF OBJECT_ID('dbo.TR_MapaReg_no_borrar', 'TR') IS NULL
    EXEC ('CREATE TRIGGER dbo.TR_MapaReg_no_borrar ON dbo.MapaRegistrosInversor INSTEAD OF DELETE AS
           BEGIN THROW 50400, N''El mapa de registros no se borra: se cierra su vigencia.'', 1; END');
GO

-- [S2] etapa 3: acciones de auditoria de los procedimientos de la consola de este grupo
IF OBJECT_ID('dbo.AuditoriaAcciones', 'U') IS NOT NULL
    INSERT INTO dbo.AuditoriaAcciones (accion, categoria, area, origen)
    SELECT v.accion, v.categoria, v.area, v.origen
    FROM (VALUES
    ('TIPO_EQUIPO_GUARDAR', 'EQUIPO', 'PLA', 'MANUAL'),
    ('FUNCION_MOTOR_GUARDAR', 'EQUIPO', 'PLA', 'MANUAL'),
    ('PERFIL_EQUIPO_GUARDAR', 'EQUIPO', 'PLA', 'MANUAL'),
    ('MODELO_INVERSOR_GUARDAR', 'INVERSOR', 'PLA', 'MANUAL'),
    ('MAPA_REGISTROS_GUARDAR', 'INVERSOR', 'PLA', 'MANUAL'),
    ('CODIGO_FALLA_GUARDAR', 'INVERSOR', 'PLA', 'MANUAL'),
    ('TIPO_COMPONENTE_GUARDAR', 'EQUIPO', 'PLA', 'MANUAL'),
    ('COMPONENTE_GUARDAR', 'EQUIPO', 'PLA', 'MANUAL'),
    ('EQUIPO_GUARDAR', 'EQUIPO', 'PLA', 'MANUAL'),
    ('MOTOR_GUARDAR', 'EQUIPO', 'PLA', 'MANUAL'),
    ('EQUIPO_ROL_CAMBIAR', 'EQUIPO', 'PLA', 'MANUAL')
    ) AS v (accion, categoria, area, origen)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.AuditoriaAcciones c WHERE c.accion = v.accion);
GO

PRINT '-- V018 aplicada.';
GO
