SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- V025__mantenimiento_ordenes_personal_repuestos.sql
-- F05 / F07 (S2): la intervencion como orden de mantenimiento (papel aprobado 05/12/2026).
--
--   dbo.IntervencionesMantenimiento  (alterada) clase, numero_sap, estado, lugar_zona_id, tipo_componente_id,
--                                    causa_id, paro_id, retirado_en, regreso_en, trabajo_min, espera_repuesto_min,
--                                    origen, prioridad, llegada_lugar_en; se quita CK_IntMant_retroactivo
--                                    (el retroactivo se permite y se audita)
--   dbo.Personal                     tecnicos sin datos personales (TEC-01..TEC-03)
--   dbo.IntervencionPersonal         horas-hombre por orden
--   dbo.Repuestos                    catalogo sin precio (PreciosRepuesto queda vacia, V028)
--   dbo.IntervencionRepuestos        consumo por orden y si faltaba en almacen
--   dbo.PlanesMantenimiento          CALENDARIO (SAP, 90 dias) o HORAS
--   dbo.vw_CicloEquipo               ciclo de mantenimiento por equipo (C3-31)
--   Semilla: TiposComponente SONDA_DS18B20 (C3-15), Repuestos (un tipo no motor = una fila + rodamientos
--            de las placas), PlanesMantenimiento 90 dias para CERO_SIMPLE y CERO_DOBLE, Personal TEC-01..03.
--
-- Depende de V017 (CatalogosValores ROL_PERSONAL/ESPECIALIDAD), V018 (TiposComponente, TiposEquipo,
-- PerfilesEquipo, Equipos.equipo_num, FuncionesMotor), V021 (SesionesMarcha), V023 (CausasParo, Paros),
-- V024 (Lugares) y de ParametrosHistorial (V019).
-- Aditiva y re-ejecutable. NO inserta en schema_migrations (lo hace el instalador).
-- Procedimientos (R__*, etapa siguiente): R__sp_vx_registrar_intervencion (acepta @es_retroactivo, auditado, ya no
--   exige autorizacion_id), R__sp_vx_intervencion_cerrar (tambien apaga Equipos.revisar_antes_uso de V023),
--   R__sp_vx_intervencion_personal_guardar, R__sp_vx_intervencion_repuestos_guardar,
--   R__sp_vx_revision_confirmar (C3-30; apaga revisar_antes_uso sin abrir orden; audita).
--   Dominio nuevo del backend: apps/backend/src/domains/mantenimiento.
-- Revertir: database/scripts/23_revertir_V025.sql
-- Aplica a: VERTEX_PRUEBA, VERTEX_DEMO y VERTEX_REAL
-- ============================================================

SET NOCOUNT ON;
GO

-- ------------------------------------------------------------
-- 1) IntervencionesMantenimiento: el retroactivo se permite
-- ------------------------------------------------------------
IF EXISTS (SELECT 1 FROM sys.check_constraints
           WHERE name = 'CK_IntMant_retroactivo' AND parent_object_id = OBJECT_ID('dbo.IntervencionesMantenimiento'))
    ALTER TABLE dbo.IntervencionesMantenimiento DROP CONSTRAINT CK_IntMant_retroactivo;
GO

-- ------------------------------------------------------------
-- 2) Columnas de la orden
--    clase nace NOT NULL con un default temporal que se quita despues del relleno desde subtipo.
-- ------------------------------------------------------------
IF COL_LENGTH('dbo.IntervencionesMantenimiento', 'clase') IS NULL
BEGIN
    ALTER TABLE dbo.IntervencionesMantenimiento ADD
        clase VARCHAR(12) NOT NULL CONSTRAINT DF_IntMant_clase DEFAULT 'CORRECTIVO'
            CONSTRAINT CK_IntMant_clase CHECK (clase IN ('PREVENTIVO', 'CORRECTIVO', 'INSPECCION')),
        numero_sap VARCHAR(20) NULL,
        estado VARCHAR(16) NOT NULL CONSTRAINT DF_IntMant_estado DEFAULT 'CERRADA'
            CONSTRAINT CK_IntMant_estado CHECK (estado IN ('ABIERTA', 'EN_CURSO', 'ESPERA_REPUESTO', 'CERRADA', 'ANULADA')),
        lugar_zona_id INT NULL CONSTRAINT FK_IntMant_zona REFERENCES dbo.Lugares (lugar_id),   -- C3-1: lugar de la orden (nombre de columna conservado)
        tipo_componente_id SMALLINT NULL CONSTRAINT FK_IntMant_comp REFERENCES dbo.TiposComponente (tipo_componente_id),
        causa_id SMALLINT NULL CONSTRAINT FK_IntMant_causa REFERENCES dbo.CausasParo (causa_id),
        paro_id BIGINT NULL CONSTRAINT FK_IntMant_paro REFERENCES dbo.Paros (paro_id),
        retirado_en DATETIME2(0) NULL,
        regreso_en DATETIME2(0) NULL,
        trabajo_min INT NULL,
        espera_repuesto_min INT NULL,
        origen VARCHAR(10) NOT NULL CONSTRAINT DF_IntMant_origen DEFAULT 'MANUAL'
            CONSTRAINT CK_IntMant_origen CHECK (origen IN ('MANUAL', 'MINADO'));
    PRINT '++ IntervencionesMantenimiento: columnas de la orden agregadas.';
END
GO

-- Relleno: clase desde subtipo; las ordenes sin fecha_fin quedan EN_CURSO (para poder exigir cerrada => fecha_fin)
IF EXISTS (SELECT 1 FROM sys.default_constraints WHERE name = 'DF_IntMant_clase')
BEGIN
    EXEC (N'UPDATE dbo.IntervencionesMantenimiento
            SET clase = CASE WHEN UPPER(ISNULL(subtipo, '''')) LIKE ''PREVENT%'' THEN ''PREVENTIVO''
                             WHEN UPPER(ISNULL(subtipo, '''')) LIKE ''PREDICT%'' OR UPPER(ISNULL(subtipo, '''')) LIKE ''INSPEC%'' THEN ''INSPECCION''
                             ELSE ''CORRECTIVO'' END');
    ALTER TABLE dbo.IntervencionesMantenimiento DROP CONSTRAINT DF_IntMant_clase;   -- la clase se elige siempre; sin default
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.check_constraints
               WHERE name = 'CK_IntMant_cerrada_fin' AND parent_object_id = OBJECT_ID('dbo.IntervencionesMantenimiento'))
BEGIN
    EXEC (N'UPDATE dbo.IntervencionesMantenimiento SET estado = ''EN_CURSO'' WHERE fecha_fin IS NULL AND estado = ''CERRADA''');
    ALTER TABLE dbo.IntervencionesMantenimiento
        ADD CONSTRAINT CK_IntMant_cerrada_fin CHECK (estado <> 'CERRADA' OR fecha_fin IS NOT NULL);
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.check_constraints
               WHERE name = 'CK_IntMant_regreso' AND parent_object_id = OBJECT_ID('dbo.IntervencionesMantenimiento'))
    ALTER TABLE dbo.IntervencionesMantenimiento
        ADD CONSTRAINT CK_IntMant_regreso CHECK (regreso_en IS NULL OR regreso_en >= retirado_en);
GO

-- C3-25, C3-26: prioridad y llegada al lugar (recorrido de la orden)
IF COL_LENGTH('dbo.IntervencionesMantenimiento', 'prioridad') IS NULL
    ALTER TABLE dbo.IntervencionesMantenimiento ADD
        prioridad VARCHAR(6) NOT NULL CONSTRAINT DF_IntMant_prio DEFAULT 'NORMAL'
            CONSTRAINT CK_IntMant_prio CHECK (prioridad IN ('NORMAL', 'ALTA')),
        llegada_lugar_en DATETIME2(0) NULL;       -- "llega al banco" del recorrido de la orden
GO

IF NOT EXISTS (SELECT 1 FROM sys.check_constraints
               WHERE name = 'CK_IntMant_llegada' AND parent_object_id = OBJECT_ID('dbo.IntervencionesMantenimiento'))
    ALTER TABLE dbo.IntervencionesMantenimiento
        ADD CONSTRAINT CK_IntMant_llegada CHECK (llegada_lugar_en IS NULL OR retirado_en IS NULL OR llegada_lugar_en >= retirado_en);
GO

-- ------------------------------------------------------------
-- 3) Personal, repuestos y planes
-- ------------------------------------------------------------
IF OBJECT_ID('dbo.Personal', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Personal (
        personal_id           INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_Personal PRIMARY KEY,
        codigo                VARCHAR(20)      NOT NULL CONSTRAINT UQ_Personal_codigo UNIQUE,     -- TEC-01...: sin datos personales
        rol_valor_id          SMALLINT         NOT NULL CONSTRAINT FK_Personal_rol REFERENCES dbo.CatalogosValores (valor_id),          -- ROL_PERSONAL
        especialidad_valor_id SMALLINT         NULL     CONSTRAINT FK_Personal_esp REFERENCES dbo.CatalogosValores (valor_id),          -- ESPECIALIDAD
        usuario_id            UNIQUEIDENTIFIER NULL     CONSTRAINT FK_Personal_usuario REFERENCES dbo.Usuarios (usuario_id),
        activo                BIT              NOT NULL CONSTRAINT DF_Personal_activo DEFAULT 1
    );
    PRINT '++ Tabla Personal creada.';
END
GO

IF OBJECT_ID('dbo.IntervencionPersonal', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.IntervencionPersonal (
        intervencion_id UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_IntPers_interv REFERENCES dbo.IntervencionesMantenimiento (intervencion_id),
        personal_id     INT              NOT NULL CONSTRAINT FK_IntPers_personal REFERENCES dbo.Personal (personal_id),
        horas           DECIMAL(6, 2)    NOT NULL CONSTRAINT CK_IntPers_horas CHECK (horas > 0 AND horas <= 200),
        CONSTRAINT PK_IntPers PRIMARY KEY (intervencion_id, personal_id)
    );
    PRINT '++ Tabla IntervencionPersonal creada.';
END
GO

IF OBJECT_ID('dbo.Repuestos', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Repuestos (
        repuesto_id        INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_Repuestos PRIMARY KEY,
        codigo             VARCHAR(30)      NOT NULL CONSTRAINT UQ_Repuestos_codigo UNIQUE,
        nombre             NVARCHAR(150)    NOT NULL,
        tipo_componente_id SMALLINT         NULL CONSTRAINT FK_Repuestos_comp REFERENCES dbo.TiposComponente (tipo_componente_id),
        unidad             VARCHAR(6)       NOT NULL CONSTRAINT DF_Repuestos_unidad DEFAULT 'UND',
        tipo_equipo_id     SMALLINT         NULL CONSTRAINT FK_Repuestos_tipo REFERENCES dbo.TiposEquipo (tipo_equipo_num),
        perfil_id          UNIQUEIDENTIFIER NULL CONSTRAINT FK_Repuestos_perfil REFERENCES dbo.PerfilesEquipo (perfil_id),
        codigo_sap         VARCHAR(20)      NULL,
        activo             BIT              NOT NULL CONSTRAINT DF_Repuestos_activo DEFAULT 1
    );
    PRINT '++ Tabla Repuestos creada.';
END
GO

IF OBJECT_ID('dbo.IntervencionRepuestos', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.IntervencionRepuestos (
        intervencion_id UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_IntRep_interv REFERENCES dbo.IntervencionesMantenimiento (intervencion_id),
        repuesto_id     INT              NOT NULL CONSTRAINT FK_IntRep_repuesto REFERENCES dbo.Repuestos (repuesto_id),
        cantidad        DECIMAL(9, 2)    NOT NULL CONSTRAINT CK_IntRep_cantidad CHECK (cantidad > 0),
        sin_existencia  BIT              NOT NULL CONSTRAINT DF_IntRep_sinexist DEFAULT 0,
        CONSTRAINT PK_IntRep PRIMARY KEY (intervencion_id, repuesto_id)
    );
    PRINT '++ Tabla IntervencionRepuestos creada.';
END
GO

IF OBJECT_ID('dbo.PlanesMantenimiento', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.PlanesMantenimiento (
        plan_id        INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_PlanMant PRIMARY KEY,
        perfil_id      UNIQUEIDENTIFIER NULL CONSTRAINT FK_PlanMant_perfil REFERENCES dbo.PerfilesEquipo (perfil_id),
        equipo_id      UNIQUEIDENTIFIER NULL CONSTRAINT FK_PlanMant_equipo REFERENCES dbo.Equipos (equipo_id),
        base           VARCHAR(10)      NOT NULL CONSTRAINT CK_PlanMant_base CHECK (base IN ('CALENDARIO', 'HORAS')),
        cada_dias      SMALLINT         NULL,
        cada_horas     INT              NULL,
        vigente_desde  DATE             NOT NULL,
        vigente_hasta  DATE             NULL,
        CONSTRAINT CK_PlanMant_dueno CHECK (perfil_id IS NOT NULL OR equipo_id IS NOT NULL),
        CONSTRAINT CK_PlanMant_base_valor CHECK ((base = 'CALENDARIO' AND cada_dias IS NOT NULL) OR (base = 'HORAS' AND cada_horas IS NOT NULL))
    );
    PRINT '++ Tabla PlanesMantenimiento creada.';
END
GO

-- ------------------------------------------------------------
-- 4) Semilla
-- ------------------------------------------------------------
-- C3-15: la sonda DS18B20 (el C3 la muestra como "DS-18") es un tipo de componente
IF NOT EXISTS (SELECT 1 FROM dbo.TiposComponente WHERE codigo = 'SONDA_DS18B20')
    INSERT INTO dbo.TiposComponente (codigo, nombre, es_serializado)
    VALUES ('SONDA_DS18B20', N'Sonda DS18B20', 0);
GO

-- Repuestos: una fila por cada tipo de componente que no es motor (los motores salen de Motores), sin precio
INSERT INTO dbo.Repuestos (codigo, nombre, tipo_componente_id, unidad, tipo_equipo_id, perfil_id)
SELECT tc.codigo, tc.nombre, tc.tipo_componente_id, 'UND', tc.tipo_equipo_id, tc.perfil_id
FROM dbo.TiposComponente tc
WHERE tc.codigo NOT IN ('MOTOR_BOMBA', 'MOTOR_AGITADOR', 'MOTOR_TRACCION')
  AND NOT EXISTS (SELECT 1 FROM dbo.Repuestos r WHERE r.codigo = tc.codigo);

-- Rodamientos de las placas leidas de las fotos (N21, 05/12): bomba Cemer y agitador Techtop
INSERT INTO dbo.Repuestos (codigo, nombre, tipo_componente_id, unidad)
SELECT v.codigo, v.nombre, (SELECT tc.tipo_componente_id FROM dbo.TiposComponente tc WHERE tc.codigo = 'RODAMIENTO'), 'UND'
FROM (VALUES
    ('RODAMIENTO_6205_2RS_C3', N'Rodamiento 6205-2RS C3 (bomba Cemer, lado accionamiento)'),
    ('RODAMIENTO_6202_2RZ_C3', N'Rodamiento 6202-2RZ C3 (agitador Techtop)')
) AS v (codigo, nombre)
WHERE NOT EXISTS (SELECT 1 FROM dbo.Repuestos r WHERE r.codigo = v.codigo);
GO

-- Plan CALENDARIO de 90 dias (supuesto de SAP) para los dos perfiles del CERO; el del tramo queda sin plan hasta capturarlo
INSERT INTO dbo.PlanesMantenimiento (perfil_id, base, cada_dias, vigente_desde)
SELECT p.perfil_id, 'CALENDARIO', 90, '2026-07-01'
FROM dbo.PerfilesEquipo p
WHERE p.codigo IN ('CERO_SIMPLE', 'CERO_DOBLE')
  AND NOT EXISTS (SELECT 1 FROM dbo.PlanesMantenimiento x WHERE x.perfil_id = p.perfil_id AND x.base = 'CALENDARIO');
GO

-- Personal TEC-01..TEC-03, sin nombres. El rol sale del catalogo ROL_PERSONAL (V017): se toma el primer valor activo.
DECLARE @rol SMALLINT = (SELECT TOP 1 valor_id FROM dbo.CatalogosValores
                         WHERE catalogo = 'ROL_PERSONAL' AND activo = 1 ORDER BY orden, valor_id);
IF @rol IS NULL
    PRINT '!! CatalogosValores ROL_PERSONAL vacio: Personal TEC-01..03 no se sembro (aplicar V017 primero).';
ELSE
    INSERT INTO dbo.Personal (codigo, rol_valor_id)
    SELECT v.codigo, @rol
    FROM (VALUES ('TEC-01'), ('TEC-02'), ('TEC-03')) AS v (codigo)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.Personal p WHERE p.codigo = v.codigo);
GO

-- ------------------------------------------------------------
-- 5) vw_CicloEquipo (C3-31)
--    Inicio del ciclo = fin de la ultima orden CERRADA con reinicia_ciclo = 1 (si no hay, el alta del equipo).
--    Un ciclo nunca nace de un hueco de datos. Dias de ciclo (dia SAP) frente a PlanesMantenimiento.cada_dias;
--    horas de marcha del ciclo (suma de seg_marcha de SesionesMarcha / 3600) frente a cada_horas, o
--    HORAS_CICLO_OBJETIVO (2160) si no hay plan por horas. Numero de ciclo I, II, III...
--    El plan del equipo manda sobre el del perfil.
-- ------------------------------------------------------------
CREATE OR ALTER VIEW dbo.vw_CicloEquipo AS
SELECT
    e.equipo_id,
    e.equipo_num,
    e.codigo                                         AS equipo_codigo,
    e.perfil_id,
    e.linea_id,
    e.activo,
    c.ciclo_numero,
    ciclo_romano = CASE c.ciclo_numero
                       WHEN 1 THEN 'I'   WHEN 2 THEN 'II'  WHEN 3 THEN 'III' WHEN 4 THEN 'IV'  WHEN 5 THEN 'V'
                       WHEN 6 THEN 'VI'  WHEN 7 THEN 'VII' WHEN 8 THEN 'VIII' WHEN 9 THEN 'IX' WHEN 10 THEN 'X'
                       ELSE CAST(c.ciclo_numero AS VARCHAR(10)) END,
    c.ciclo_inicio,
    dias_ciclo      = DATEDIFF(DAY, c.ciclo_inicio, SYSUTCDATETIME()),
    dia_sap         = DATEDIFF(DAY, c.ciclo_inicio, SYSUTCDATETIME()) + 1,
    pc.cada_dias,
    pct_calendario  = CASE WHEN pc.cada_dias > 0
                           THEN CAST(100.0 * DATEDIFF(DAY, c.ciclo_inicio, SYSUTCDATETIME()) / pc.cada_dias AS DECIMAL(7, 2)) END,
    horas_ciclo     = CAST(ISNULL(h.seg, 0) / 3600.0 AS DECIMAL(10, 2)),
    cada_horas      = ISNULL(ph.cada_horas, obj.horas_objetivo),
    pct_horas       = CASE WHEN ISNULL(ph.cada_horas, obj.horas_objetivo) > 0
                           THEN CAST(100.0 * (ISNULL(h.seg, 0) / 3600.0) / ISNULL(ph.cada_horas, obj.horas_objetivo) AS DECIMAL(7, 2)) END
FROM dbo.Equipos e
CROSS APPLY (
    SELECT ciclo_numero = COUNT(*) + 1,
           ciclo_inicio = ISNULL(MAX(COALESCE(im.fecha_fin, im.fecha_inicio)), CAST(e.creado_en AS DATETIME2(3)))
    FROM dbo.IntervencionesMantenimiento im
    WHERE im.equipo_id = e.equipo_id AND im.reinicia_ciclo = 1 AND im.estado = 'CERRADA'
) c
OUTER APPLY (
    SELECT TOP (1) p.cada_dias
    FROM dbo.PlanesMantenimiento p
    WHERE p.base = 'CALENDARIO'
      AND (p.equipo_id = e.equipo_id OR (p.equipo_id IS NULL AND p.perfil_id = e.perfil_id))
      AND p.vigente_desde <= CAST(SYSUTCDATETIME() AS DATE)
      AND (p.vigente_hasta IS NULL OR p.vigente_hasta >= CAST(SYSUTCDATETIME() AS DATE))
    ORDER BY CASE WHEN p.equipo_id IS NOT NULL THEN 0 ELSE 1 END, p.vigente_desde DESC
) pc
OUTER APPLY (
    SELECT TOP (1) p.cada_horas
    FROM dbo.PlanesMantenimiento p
    WHERE p.base = 'HORAS'
      AND (p.equipo_id = e.equipo_id OR (p.equipo_id IS NULL AND p.perfil_id = e.perfil_id))
      AND p.vigente_desde <= CAST(SYSUTCDATETIME() AS DATE)
      AND (p.vigente_hasta IS NULL OR p.vigente_hasta >= CAST(SYSUTCDATETIME() AS DATE))
    ORDER BY CASE WHEN p.equipo_id IS NOT NULL THEN 0 ELSE 1 END, p.vigente_desde DESC
) ph
OUTER APPLY (
    SELECT horas_objetivo = ISNULL((SELECT TOP (1) TRY_CONVERT(INT, ph2.valor)
                                    FROM dbo.ParametrosHistorial ph2
                                    WHERE ph2.clave = 'HORAS_CICLO_OBJETIVO' AND ph2.ambito = 'GLOBAL' AND ph2.vigente_hasta IS NULL), 2160)
) obj
OUTER APPLY (
    SELECT seg = SUM(CAST(s.seg_marcha AS BIGINT))
    FROM dbo.SesionesMarcha s
    WHERE s.equipo_num = e.equipo_num
      AND s.estado IN ('ASIGNADA', 'ASOCIADA_A_MANO')
      AND s.inicio >= c.ciclo_inicio
) h;
GO

-- [S2] Etapa 3: acciones de auditoria y parametros que usan los procedimientos de V025 (mantenimiento) (idempotente).
INSERT INTO dbo.AuditoriaAcciones (accion, categoria, area, origen)
SELECT v.accion, v.categoria, v.area, v.origen
FROM (VALUES
    ('INTERVENCION_ESTADO',          'MANTENIMIENTO', 'MAN', 'MANUAL'),
    ('INTERVENCION_CERRAR',          'MANTENIMIENTO', 'MAN', 'MANUAL'),
    ('INTERVENCION_PERSONAL_GUARDAR', 'MANTENIMIENTO', 'MAN', 'MANUAL'),
    ('INTERVENCION_REPUESTOS_GUARDAR', 'MANTENIMIENTO', 'MAN', 'MANUAL'),
    ('REVISION_CONFIRMAR',           'MANTENIMIENTO', 'MAN', 'MANUAL'),
    ('PERSONAL_GUARDAR',             'CATALOGO',      'MAN', 'MANUAL'),
    ('REPUESTO_GUARDAR',             'CATALOGO',      'MAN', 'MANUAL'),
    ('PLAN_MANTENIMIENTO_GUARDAR',   'MANTENIMIENTO', 'MAN', 'MANUAL')
) AS v (accion, categoria, area, origen)
WHERE NOT EXISTS (SELECT 1 FROM dbo.AuditoriaAcciones a WHERE a.accion = v.accion);
GO

PRINT '-- V025 aplicada.';
GO
