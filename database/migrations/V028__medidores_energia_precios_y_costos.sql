SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- V028__medidores_energia_precios_y_costos.sql
-- F05 / F07 (S2): medidores de energia, tarifas, precios y costos; permisos por pestana (papel aprobado 05/12/2026).
--
--   dbo.MedidoresEnergia         contadores de LINEA, AREA o PLANTA (la tabla admite los tres alcances)
--   dbo.LecturasMedidorEnergia   consumo del contador por periodo (cobertura = kWh de inversores / kWh del contador)
--   dbo.TarifasEnergia           COP/kWh por franja y vigencia (semilla: UNICA 650, estimado)
--   dbo.CostosUnitarios          VACIA (HORA_TECNICO y HORA_LINEA_PARADA no se siembran)
--   dbo.PreciosProducto          COP/m2 por producto x formato x calidad, sin IVA (semilla estimada, editable)
--   dbo.PreciosRepuesto          VACIA
--   dbo.PermisosPestana          matriz usuario x pestana (NO / VER / EDITAR) de Administracion > Roles (C3-9)
--   dbo.vw_CostoOportunidad      paros que detienen la linea x m2 perdidos x precio vigente (C3-8)
--   Roles: CONTABILIDAD y TECNICO nuevos (DIR_PRODUCCION solo si no existe DIRECTOR_PRODUCCION; AUDITOR ya existe);
--   Permisos: VER_COSTOS (solo CONTABILIDAD y ADMINISTRADOR); CatalogosValores PESTANA.
--
-- Depende de V015, V017 (CatalogosValores y sus catalogos FRANJA_TARIFA, CALIDAD_PRODUCTO, CONCEPTO_COSTO),
-- V023 (Paros, CalendarioLineas), V025 (Repuestos) y V026 (CapacidadLineaFormato).
-- Aditiva y re-ejecutable. NO inserta en schema_migrations. Sin datos de prueba (el minado carga medidores y lecturas).
-- Procedimientos (R__*, etapa siguiente): listados de costos protegidos con VER_COSTOS; vistas de costo que
--   multiplican los totales del mes por el precio vigente en su fecha.
-- Revertir: database/scripts/26_revertir_V028.sql
-- Aplica a: VERTEX_PRUEBA, VERTEX_DEMO y VERTEX_REAL
-- ============================================================

SET NOCOUNT ON;
GO

-- ------------------------------------------------------------
-- 1) Catalogos que usan las tablas (se completan solo si faltan; los de V017 no los quita la reversa)
-- ------------------------------------------------------------
INSERT INTO dbo.CatalogosValores (catalogo, codigo, nombre, orden)
SELECT v.catalogo, v.codigo, v.nombre, v.orden
FROM (VALUES
    ('FRANJA_TARIFA',    'UNICA',               N'Tarifa unica', 1),
    ('FRANJA_TARIFA',    'PUNTA',               N'Punta', 2),
    ('FRANJA_TARIFA',    'FUERA_PUNTA',         N'Fuera de punta', 3),
    ('CALIDAD_PRODUCTO', 'PRIMERA',             N'Primera', 1),
    ('CALIDAD_PRODUCTO', 'SEGUNDA',             N'Segunda', 2),
    ('CALIDAD_PRODUCTO', 'TERCERA',             N'Tercera', 3),
    ('CONCEPTO_COSTO',   'HORA_TECNICO',        N'Hora de tecnico', 1),
    ('CONCEPTO_COSTO',   'HORA_LINEA_PARADA',   N'Hora de linea parada', 2)
) AS v (catalogo, codigo, nombre, orden)
WHERE NOT EXISTS (SELECT 1 FROM dbo.CatalogosValores c WHERE c.catalogo = v.catalogo AND c.codigo = v.codigo);

-- Pestanas de Administracion > Roles (catalogo propio de V028: la reversa lo quita)
INSERT INTO dbo.CatalogosValores (catalogo, codigo, nombre, orden)
SELECT 'PESTANA', v.codigo, v.nombre, v.orden
FROM (VALUES
    ('DASHBOARD',      N'Dashboard', 1),
    ('PLANTA',         N'Planta', 2),
    ('EQUIPOS',        N'Equipos', 3),
    ('BANDEJA',        N'Bandeja', 4),
    ('MANTENIMIENTO',  N'Mantenimiento', 5),
    ('PRODUCCION',     N'Produccion', 6),
    ('ENERGIA',        N'Energia', 7),
    ('RED',            N'Red', 8),
    ('ADMINISTRACION', N'Administracion', 9),
    ('GRAFICAS',       N'Graficas', 10)
) AS v (codigo, nombre, orden)
WHERE NOT EXISTS (SELECT 1 FROM dbo.CatalogosValores c WHERE c.catalogo = 'PESTANA' AND c.codigo = v.codigo);
GO

-- ------------------------------------------------------------
-- 2) Medidores y lecturas
-- ------------------------------------------------------------
IF OBJECT_ID('dbo.MedidoresEnergia', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.MedidoresEnergia (
        medidor_id INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_Medidores PRIMARY KEY,
        planta_id  UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_Medidores_planta REFERENCES dbo.Plantas (planta_id),
        codigo     VARCHAR(20)      NOT NULL,
        alcance    VARCHAR(6)       NOT NULL CONSTRAINT CK_Medidores_alcance CHECK (alcance IN ('LINEA', 'AREA', 'PLANTA')),
        linea_id   UNIQUEIDENTIFIER NULL CONSTRAINT FK_Medidores_linea REFERENCES dbo.Lineas (linea_id),
        area_id    UNIQUEIDENTIFIER NULL CONSTRAINT FK_Medidores_area REFERENCES dbo.Areas (area_id),
        activo     BIT              NOT NULL CONSTRAINT DF_Medidores_activo DEFAULT 1,
        CONSTRAINT UQ_Medidores UNIQUE (planta_id, codigo),
        CONSTRAINT CK_Medidores_alcance_ref CHECK ((alcance = 'LINEA' AND linea_id IS NOT NULL)
                                                OR (alcance = 'AREA' AND area_id IS NOT NULL) OR alcance = 'PLANTA')
    );
    PRINT '++ Tabla MedidoresEnergia creada.';
END
GO

IF OBJECT_ID('dbo.LecturasMedidorEnergia', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.LecturasMedidorEnergia (
        medidor_id     INT           NOT NULL CONSTRAINT FK_LectMed_medidor REFERENCES dbo.MedidoresEnergia (medidor_id),
        periodo_desde  DATE          NOT NULL,
        periodo_hasta  DATE          NOT NULL,
        kwh            DECIMAL(12, 1) NOT NULL CONSTRAINT CK_LectMed_kwh CHECK (kwh >= 0),
        fuente         VARCHAR(10)   NOT NULL CONSTRAINT CK_LectMed_fuente CHECK (fuente IN ('CONTADOR', 'FACTURA', 'MINADO')),
        registrado_por UNIQUEIDENTIFIER NOT NULL,
        CONSTRAINT PK_LectMed PRIMARY KEY (medidor_id, periodo_desde),
        CONSTRAINT CK_LectMed_periodo CHECK (periodo_hasta > periodo_desde)
    );
    PRINT '++ Tabla LecturasMedidorEnergia creada.';
END
GO

-- ------------------------------------------------------------
-- 3) Tarifas, costos y precios (multiplanta: planta_id NULL = vale para todas; el valor de la planta gana al general)
-- ------------------------------------------------------------
IF OBJECT_ID('dbo.TarifasEnergia', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.TarifasEnergia (
        tarifa_id       INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_Tarifas PRIMARY KEY,
        planta_id       UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_Tarifas_planta REFERENCES dbo.Plantas (planta_id),
        franja_valor_id SMALLINT         NOT NULL CONSTRAINT FK_Tarifas_franja REFERENCES dbo.CatalogosValores (valor_id),   -- FRANJA_TARIFA
        desde           DATE             NOT NULL,
        hasta           DATE             NULL,
        cop_kwh         DECIMAL(10, 2)   NOT NULL CONSTRAINT CK_Tarifas_cop CHECK (cop_kwh >= 0),
        fuente          NVARCHAR(300)    NOT NULL,
        es_estimado     BIT              NOT NULL CONSTRAINT DF_Tarifas_estimado DEFAULT 1
    );
    PRINT '++ Tabla TarifasEnergia creada.';
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_Tarifas_vigente' AND object_id = OBJECT_ID('dbo.TarifasEnergia'))
    CREATE UNIQUE INDEX UX_Tarifas_vigente ON dbo.TarifasEnergia (planta_id, franja_valor_id) WHERE hasta IS NULL;
GO

IF OBJECT_ID('dbo.CostosUnitarios', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.CostosUnitarios (
        costo_id          INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_Costos PRIMARY KEY,
        planta_id         UNIQUEIDENTIFIER NULL CONSTRAINT FK_Costos_planta REFERENCES dbo.Plantas (planta_id),
        concepto_valor_id SMALLINT         NOT NULL CONSTRAINT FK_Costos_concepto REFERENCES dbo.CatalogosValores (valor_id),   -- CONCEPTO_COSTO
        desde             DATE             NOT NULL,
        hasta             DATE             NULL,
        valor_cop         DECIMAL(12, 2)   NULL,
        valor_min_cop     DECIMAL(12, 2)   NULL,
        valor_max_cop     DECIMAL(12, 2)   NULL,
        fuente            NVARCHAR(300)    NOT NULL,
        es_estimado       BIT              NOT NULL CONSTRAINT DF_Costos_estimado DEFAULT 1,
        CONSTRAINT CK_Costos_valor CHECK (valor_cop IS NOT NULL OR (valor_min_cop IS NOT NULL AND valor_max_cop IS NOT NULL))
    );
    PRINT '++ Tabla CostosUnitarios creada (vacia).';
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_Costos_vigente' AND object_id = OBJECT_ID('dbo.CostosUnitarios'))
    CREATE UNIQUE INDEX UX_Costos_vigente ON dbo.CostosUnitarios (planta_id, concepto_valor_id) WHERE hasta IS NULL;
GO

IF OBJECT_ID('dbo.PreciosProducto', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.PreciosProducto (
        precio_id        INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_PrecProd PRIMARY KEY,
        planta_id        UNIQUEIDENTIFIER NULL CONSTRAINT FK_PrecProd_planta REFERENCES dbo.Plantas (planta_id),
        producto_id      INT              NULL CONSTRAINT FK_PrecProd_producto REFERENCES dbo.ProduccionProductos (producto_id),
        formato_id       INT              NULL CONSTRAINT FK_PrecProd_formato REFERENCES dbo.ProduccionFormatos (formato_id),
        calidad_valor_id SMALLINT         NOT NULL CONSTRAINT FK_PrecProd_calidad REFERENCES dbo.CatalogosValores (valor_id),   -- CALIDAD_PRODUCTO
        desde            DATE             NOT NULL,
        hasta            DATE             NULL,
        cop_m2           DECIMAL(12, 2)   NOT NULL CONSTRAINT CK_PrecProd_cop CHECK (cop_m2 >= 0),
        fuente           NVARCHAR(300)    NOT NULL,
        es_estimado      BIT              NOT NULL CONSTRAINT DF_PrecProd_estimado DEFAULT 1
    );
    PRINT '++ Tabla PreciosProducto creada.';
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_PrecProd_vigente' AND object_id = OBJECT_ID('dbo.PreciosProducto'))
    CREATE UNIQUE INDEX UX_PrecProd_vigente ON dbo.PreciosProducto (planta_id, producto_id, formato_id, calidad_valor_id) WHERE hasta IS NULL;
GO

IF OBJECT_ID('dbo.PreciosRepuesto', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.PreciosRepuesto (
        precio_id   INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_PrecRep PRIMARY KEY,
        repuesto_id INT              NOT NULL CONSTRAINT FK_PrecRep_repuesto REFERENCES dbo.Repuestos (repuesto_id),
        planta_id   UNIQUEIDENTIFIER NULL CONSTRAINT FK_PrecRep_planta REFERENCES dbo.Plantas (planta_id),
        desde       DATE             NOT NULL,
        hasta       DATE             NULL,
        cop_unidad  DECIMAL(12, 2)   NOT NULL CONSTRAINT CK_PrecRep_cop CHECK (cop_unidad >= 0),
        fuente      NVARCHAR(300)    NOT NULL
    );
    PRINT '++ Tabla PreciosRepuesto creada (vacia).';
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_PrecRep_vigente' AND object_id = OBJECT_ID('dbo.PreciosRepuesto'))
    CREATE UNIQUE INDEX UX_PrecRep_vigente ON dbo.PreciosRepuesto (planta_id, repuesto_id) WHERE hasta IS NULL;
GO

-- C3-9: matriz usuario x pestana de Administracion > Roles. El administrador ve todo y no depende de esta tabla.
IF OBJECT_ID('dbo.PermisosPestana', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.PermisosPestana (
        usuario_id  UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_PermPestana_usuario REFERENCES dbo.Usuarios (usuario_id),
        pestana     VARCHAR(20)      NOT NULL,       -- codigos del catalogo PESTANA
        nivel       VARCHAR(6)       NOT NULL CONSTRAINT CK_PermPestana_nivel CHECK (nivel IN ('NO', 'VER', 'EDITAR')),
        cambiado_por UNIQUEIDENTIFIER NULL,
        cambiado_en DATETIME2(0)     NOT NULL CONSTRAINT DF_PermPestana_en DEFAULT SYSUTCDATETIME(),
        CONSTRAINT PK_PermPestana PRIMARY KEY (usuario_id, pestana)
    );
    PRINT '++ Tabla PermisosPestana creada.';
END
GO

-- ------------------------------------------------------------
-- 4) Semilla de tarifa y precios (estimados, desde 2026-07-01; editables con vigencia desde Energia > Precios)
-- ------------------------------------------------------------
-- Tarifa UNICA 650 COP/kWh (nivel de tension 2; confianza media; estimado) para cada planta que no tenga una vigente
INSERT INTO dbo.TarifasEnergia (planta_id, franja_valor_id, desde, hasta, cop_kwh, fuente, es_estimado)
SELECT p.planta_id, cv.valor_id, '2026-07-01', NULL, 650,
       N'sintesis_energia_y_precio_m2 - pliego de un comercializador del mercado (sep 2025), NT2; estimado, leido 03/12/2026', 1
FROM dbo.Plantas p
JOIN dbo.CatalogosValores cv ON cv.catalogo = 'FRANJA_TARIFA' AND cv.codigo = 'UNICA'
WHERE NOT EXISTS (SELECT 1 FROM dbo.TarifasEnergia t WHERE t.planta_id = p.planta_id AND t.franja_valor_id = cv.valor_id AND t.hasta IS NULL);
GO

-- IVA_PCT = 19 y los demas parametros son de V019. CostosUnitarios y PreciosRepuesto quedan VACIAS (decision 04/12).
-- Precios por producto x formato x calidad. Los productos y formatos nacen al cargar el programa (V015), asi que esta
-- semilla cubre las combinaciones que ya existen en ProduccionLotes y se completa re-ejecutando esta migracion
-- (idempotente) cuando el minado cree lotes. Precio de PRIMERA sin IVA segun sintesis_energia_y_precio_m2; SEGUNDA = -5 %;
-- TERCERA queda en 0 con fuente "PENDIENTE" (el usuario aun no dio la regla; vw_CostoOportunidad solo usa PRIMERA).
-- Formato sin precio conocido: mediana 55.700. Los decimales del papel se aproximan a cm enteros (ProduccionFormatos.ancho_cm es SMALLINT).
;WITH base (ancho, largo, primera) AS (
    SELECT * FROM (VALUES (30, 60, 46500), (60, 60, 48000), (31, 101, 65500), (58, 118, 70900), (19, 118, 78700), (29, 118, 78700)) v (a, l, p)
),
pares AS (
    SELECT DISTINCT l.producto_id, l.formato_id, f.ancho_cm, f.largo_cm
    FROM dbo.ProduccionLotes l JOIN dbo.ProduccionFormatos f ON f.formato_id = l.formato_id
),
precios AS (
    SELECT pa.producto_id, pa.formato_id, ISNULL(b.primera, 55700) AS primera
    FROM pares pa LEFT JOIN base b ON b.ancho = pa.ancho_cm AND b.largo = pa.largo_cm
)
INSERT INTO dbo.PreciosProducto (planta_id, producto_id, formato_id, calidad_valor_id, desde, hasta, cop_m2, fuente, es_estimado)
SELECT NULL, pr.producto_id, pr.formato_id, cv.valor_id, '2026-07-01', NULL,
       CASE cv.codigo WHEN 'PRIMERA' THEN pr.primera WHEN 'SEGUNDA' THEN ROUND(pr.primera * 0.95, 0) ELSE 0 END,
       CASE cv.codigo WHEN 'TERCERA' THEN N'PENDIENTE: la regla de tercera no esta dada; 0 = sin precio'
            ELSE N'sintesis_energia_y_precio_m2 - tienda oficial, leido 03/12/2026 (sin IVA; precio de lista, no de fabrica)' END,
       1
FROM precios pr
JOIN dbo.CatalogosValores cv ON cv.catalogo = 'CALIDAD_PRODUCTO' AND cv.codigo IN ('PRIMERA', 'SEGUNDA', 'TERCERA')
WHERE NOT EXISTS (SELECT 1 FROM dbo.PreciosProducto x
                  WHERE x.planta_id IS NULL AND x.producto_id = pr.producto_id AND x.formato_id = pr.formato_id
                    AND x.calidad_valor_id = cv.valor_id AND x.hasta IS NULL);
GO

-- ------------------------------------------------------------
-- 5) Roles y permiso VER_COSTOS
--    Ids fijos para que la reversa sepa que filas son suyas. DIRECTOR_PRODUCCION y AUDITOR ya vienen de 01_reference_data
--    (el papel los llama DIR_PRODUCCION y AUDITOR): no se duplican.
-- ------------------------------------------------------------
IF NOT EXISTS (SELECT 1 FROM dbo.Roles WHERE codigo = 'TECNICO')
    INSERT INTO dbo.Roles (rol_id, codigo, nombre, descripcion)
    VALUES ('11111111-1111-1111-1111-111111111108', 'TECNICO', N'Tecnico', N'Tecnico de mantenimiento: pestanas segun la matriz por pestana');
IF NOT EXISTS (SELECT 1 FROM dbo.Roles WHERE codigo = 'CONTABILIDAD')
    INSERT INTO dbo.Roles (rol_id, codigo, nombre, descripcion)
    VALUES ('11111111-1111-1111-1111-111111111109', 'CONTABILIDAD', N'Contabilidad', N'Ve cifras en pesos (permiso VER_COSTOS): tarifas, precios y costos');
IF NOT EXISTS (SELECT 1 FROM dbo.Roles WHERE codigo IN ('DIR_PRODUCCION', 'DIRECTOR_PRODUCCION'))
    INSERT INTO dbo.Roles (rol_id, codigo, nombre, descripcion)
    VALUES ('11111111-1111-1111-1111-11111111110A', 'DIR_PRODUCCION', N'Director de produccion', N'Programa del mes y cierre de lotes');
IF NOT EXISTS (SELECT 1 FROM dbo.Roles WHERE codigo = 'AUDITOR')
    INSERT INTO dbo.Roles (rol_id, codigo, nombre, descripcion)
    VALUES ('11111111-1111-1111-1111-111111111107', 'AUDITOR', N'Auditor', N'Acceso completo al registro de auditoria');
GO

IF NOT EXISTS (SELECT 1 FROM dbo.Permisos WHERE codigo = 'VER_COSTOS')
    INSERT INTO dbo.Permisos (permiso_id, codigo, descripcion, dominio)
    VALUES ('BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBB10', 'VER_COSTOS', N'Ver cifras en pesos (tarifas, precios, costos y costo de oportunidad)', 'CONFIG');
GO

INSERT INTO dbo.RolPermisos (rol_id, permiso_id)
SELECT r.rol_id, p.permiso_id
FROM dbo.Roles r CROSS JOIN dbo.Permisos p
WHERE p.codigo = 'VER_COSTOS' AND r.codigo IN ('ADMINISTRADOR', 'CONTABILIDAD')
  AND NOT EXISTS (SELECT 1 FROM dbo.RolPermisos rp WHERE rp.rol_id = r.rol_id AND rp.permiso_id = p.permiso_id);
GO

-- ------------------------------------------------------------
-- 6) vw_CostoOportunidad (C3-8)
--    Paros que detienen la linea (detiene_linea = 1, con fin, no descartados): minutos x piezas/min
--    (CapacidadLineaFormato vigente) x area del formato = m2 perdidos; x precio de PRIMERA vigente a la fecha del paro
--    (supuesto: calidad PRIMERA) = COP, sin IVA. El lote es el que estaba en proceso en la linea al iniciar el paro
--    (tramo abierto) o, si no, el programado para esa hora. Linea APAGADA_PROGRAMA no suma. Sin precio vigente (o sin
--    capacidad), cop queda NULL: nunca se estima. El precio de la planta gana al general (planta_id NULL).
--    Solo con VER_COSTOS (lo aplican los procedimientos).
-- ------------------------------------------------------------
CREATE OR ALTER VIEW dbo.vw_CostoOportunidad AS
SELECT
    p.paro_id,
    p.planta_id,
    ln.linea_id,
    ln.codigo                                                AS linea_codigo,
    mes          = DATEFROMPARTS(YEAR(p.inicio), MONTH(p.inicio), 1),
    p.inicio,
    p.fin,
    minutos      = DATEDIFF(MINUTE, p.inicio, p.fin),
    lt.lote_id,
    lt.producto_id,
    lt.formato_id,
    cap.piezas_min,
    f.area_m2,
    m2_perdidos  = CAST(DATEDIFF(MINUTE, p.inicio, p.fin) * cap.piezas_min * f.area_m2 AS DECIMAL(14, 2)),
    pre.cop_m2,
    cop          = CAST(DATEDIFF(MINUTE, p.inicio, p.fin) * cap.piezas_min * f.area_m2 * pre.cop_m2 AS DECIMAL(16, 2)),
    pre.es_estimado AS precio_es_estimado
FROM dbo.Paros p
LEFT JOIN dbo.Equipos e ON e.equipo_id = p.equipo_id
JOIN dbo.Lineas ln ON ln.linea_id = COALESCE(p.linea_id, e.linea_id)
OUTER APPLY (
    SELECT TOP (1) l.lote_id, l.producto_id, l.formato_id
    FROM dbo.ProduccionLotes l
    LEFT JOIN dbo.ProduccionTramos t ON t.lote_id = l.lote_id
         AND t.inicio_real <= p.inicio AND (t.fin_real IS NULL OR t.fin_real > p.inicio)
    WHERE l.linea_id = ln.linea_id
      AND l.estado <> 'CANCELADO'
      AND (t.tramo_id IS NOT NULL OR (l.inicio_prog <= p.inicio AND l.fin_prog > p.inicio))
    ORDER BY CASE WHEN t.tramo_id IS NOT NULL THEN 0 ELSE 1 END, l.inicio_prog DESC
) lt
LEFT JOIN dbo.ProduccionFormatos f ON f.formato_id = lt.formato_id
OUTER APPLY (
    SELECT TOP (1) c.piezas_min
    FROM dbo.CapacidadLineaFormato c
    WHERE c.linea_id = ln.linea_id AND c.formato_id = lt.formato_id
      AND c.vigente_desde <= CAST(p.inicio AS DATE) AND (c.vigente_hasta IS NULL OR c.vigente_hasta >= CAST(p.inicio AS DATE))
    ORDER BY c.vigente_desde DESC
) cap
OUTER APPLY (
    SELECT TOP (1) pp.cop_m2, pp.es_estimado
    FROM dbo.PreciosProducto pp
    JOIN dbo.CatalogosValores cv ON cv.valor_id = pp.calidad_valor_id AND cv.catalogo = 'CALIDAD_PRODUCTO' AND cv.codigo = 'PRIMERA'
    WHERE pp.producto_id = lt.producto_id AND pp.formato_id = lt.formato_id
      AND (pp.planta_id = p.planta_id OR pp.planta_id IS NULL)
      AND pp.desde <= CAST(p.inicio AS DATE) AND (pp.hasta IS NULL OR pp.hasta >= CAST(p.inicio AS DATE))
    ORDER BY CASE WHEN pp.planta_id IS NOT NULL THEN 0 ELSE 1 END, pp.desde DESC
) pre
WHERE p.detiene_linea = 1
  AND p.fin IS NOT NULL
  AND p.estado <> 'DESCARTADO'
  AND NOT EXISTS (SELECT 1 FROM dbo.CalendarioLineas cl
                  WHERE cl.linea_id = ln.linea_id AND cl.estado = 'APAGADA_PROGRAMA'
                    AND cl.desde <= p.inicio AND (cl.hasta IS NULL OR cl.hasta > p.inicio));
GO

-- ------------------------------------------------------------
-- 7) [S2 etapa 3] Acciones de auditoria de los procedimientos de medidores, tarifas, precios, costos y permisos (idempotente)
-- ------------------------------------------------------------
IF OBJECT_ID('dbo.AuditoriaAcciones', 'U') IS NOT NULL
    INSERT INTO dbo.AuditoriaAcciones (accion, categoria, area, origen)
    SELECT v.accion, v.categoria, v.area, v.origen
    FROM (VALUES
        ('MEDIDOR_GUARDAR',           'ENERGIA', 'AJU', 'MANUAL'),
        ('MEDIDOR_LECTURA_REGISTRAR', 'ENERGIA', 'AJU', 'MANUAL'),
        ('TARIFA_ENERGIA_GUARDAR',    'COSTOS',  'AJU', 'MANUAL'),
        ('PRECIO_PRODUCTO_GUARDAR',   'COSTOS',  'AJU', 'MANUAL'),
        ('PRECIO_REPUESTO_GUARDAR',   'COSTOS',  'AJU', 'MANUAL'),
        ('COSTO_UNITARIO_GUARDAR',    'COSTOS',  'AJU', 'MANUAL'),
        ('PERMISOS_PESTANA_GUARDAR',  'USUARIO', 'SEG', 'MANUAL')
    ) AS v (accion, categoria, area, origen)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.AuditoriaAcciones c WHERE c.accion = v.accion);
GO

PRINT '-- V028 aplicada.';
GO
