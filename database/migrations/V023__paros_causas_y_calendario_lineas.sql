SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- V023__paros_causas_y_calendario_lineas.sql
-- F07 / S2: causas de paro, paros con alcance y rol, advertencias, calendario de lineas (05/12/2026).
-- Papel aprobado: migraciones_en_papel.md (seccion V023, C3-11 y C3-16) y diccionario_de_datos.md (seccion 9 y 14.1).
--
--   dbo.CausasParo         catalogo unico de causas (19: 10 del diccionario + 9 de C3-11), con `activo`
--   dbo.Paros              paros PROPUESTO / CONFIRMADO / DESCARTADO, con alcance, rol y causa
--   dbo.CalendarioLineas   periodos ACTIVA / APAGADA_PROGRAMA / PARO_PROGRAMADO por linea (sin turnos, 24/7)
--   CambiosEstado          + causa_id, paro_id, advertencia_valor_id, refuerzos, evento_id
--   SesionesMarcha         + FK_SesMar_paro (paro_id) y FK_SesMarcha_causa (causa_id, C3-11)
--   InterrupcionesEnergiaRed / EventosTension  + FK_IntEnRed_causa / FK_EvTension_causa
--   Equipos                + revisar_antes_uso, revisar_cambio_id, revisar_desde
--   Paros.nota_descarte    motivo al descartar un paro propuesto (B3)
--   dbo.vw_Bandeja         lista unificada de casos (pendiente / resuelto) para la Bandeja
--
-- Depende de V017 (TramosLinea, Lineas, CatalogosValores), V018 (Equipos, TiposEquipo),
-- V021 (SesionesMarcha) y V022 (InterrupcionesEnergiaRed, EventosTension).
-- Aditiva y re-ejecutable. NO inserta en schema_migrations. Sin datos minados.
--
-- Procedimientos (etapa siguiente, NO se escriben aqui):
--   sp_vx_paros_revisar (nuevo: propone paros y causa sugerida; registra las advertencias
--   POSIBLE_SEDIMENTACION / PICO_VOLTAJE / RECALENTAMIENTO / SOBRECORRIENTE y la marca revisar_antes_uso),
--   sp_vx_paro_clasificar (nuevo; retroactivo permitido), sp_vx_calendario_lineas_guardar
--   (nuevo, C3-16: rechaza solapes, parte el periodo vigente, audita) y sp_vx_cambio_estado_clasificar
--   (enlaza causa_id). Parametros SEDIM_* y POSTURA_MANT_MIN: los siembra V019.
--
-- [S2] CambiosEstado.tipo gana el valor 'ADVERTENCIA' (el papel guarda las advertencias como cambios
--      de estado y el CHECK de V013 solo admitia SIN_DATOS / SONDA / REEMPLAZADO). Para que pueda haber
--      varias advertencias abiertas del mismo CERO, UX_CambEst_abierto pasa a
--      (equipo_id, tipo, advertencia_valor_id); con advertencia_valor_id NULL se comporta igual que antes.
-- [S2] CalendarioLineas NO se siembra aqui: las parejas de lineas apagadas son alternativas por periodo
--      (decision 04/12) y las escribe el minado con sp_vx_calendario_lineas_guardar.
-- [S2] Equivalencias de vocabularios viejos: solo se rellena CambiosEstado.causa_id desde motivo
--      (APAGADO->STANDBY_PRODUCCION, MANTENIMIENTO->ORDEN_MANTENIMIENTO, RETIRADO y OTRO->SIN_CLASIFICAR;
--      SONDA_DANADA queda sin causa). IntervalosFuncionamiento.tipo_cierre esta congelada.
-- [S2] vw_Bandeja: tipos ADVERTENCIA, CAMBIO_ESTADO (los de V013 sin advertencia; se omite REEMPLAZADO,
--      que nace CERRADO sin alerta), PARO, NODO_SIN_SENAL (RED_LOCAL / FALLA_NODO / SIN_DATOS),
--      CORTE_ENERGIA (ENERGIA_CAJA / ENERGIA_PLANTA / RED_TOTAL), BAJON_TENSION, SESION_HUERFANA
--      (+ ya resueltas ASOCIADA_A_MANO / DESCARTADA) y REVISAR_ANTES_USO.
-- [S2] Los textos llevan `a `e `i `o `u `n como marcas de tilde y ene; se reemplazan por
--      NCHAR() al insertar (el archivo es ASCII, como los demas de la carpeta).
--
-- Revertir: database/scripts/21_revertir_V023.sql
-- Aplica a: VERTEX_DEMO, VERTEX_REAL y VERTEX_PRUEBA
-- ============================================================

SET NOCOUNT ON;
GO

IF OBJECT_ID('dbo.CausasParo', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.CausasParo (
        causa_id    SMALLINT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_CausasParo PRIMARY KEY,
        codigo      VARCHAR(30)   NOT NULL CONSTRAINT UQ_CausasParo_codigo UNIQUE,
        nombre      NVARCHAR(100) NOT NULL,
        grupo       VARCHAR(14)   NOT NULL,
        planificado BIT           NOT NULL,
        es_falla    BIT           NOT NULL,
        firma       NVARCHAR(300) NULL,
        activo      BIT           NOT NULL CONSTRAINT DF_CausasParo_activo DEFAULT 1,   -- decision 85: apaga una causa sin borrarla
        CONSTRAINT CK_CausasParo_grupo CHECK (grupo IN ('PRODUCCION', 'CALIDAD', 'MANTENIMIENTO', 'FALLA', 'OPERACION', 'ENERGIA', 'PROGRAMA', 'PENDIENTE'))
    );
    PRINT '++ Tabla CausasParo creada.';
END
GO

IF OBJECT_ID('dbo.Paros', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Paros (
        paro_id           BIGINT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_Paros PRIMARY KEY,
        alcance           VARCHAR(6)       NOT NULL,
        planta_id         UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_Paros_planta REFERENCES dbo.Plantas (planta_id),
        linea_id          UNIQUEIDENTIFIER NULL,
        caja_id           UNIQUEIDENTIFIER NULL,
        tramo_id          INT              NULL CONSTRAINT FK_Paros_tramo REFERENCES dbo.TramosLinea (tramo_id),
        toma_id           UNIQUEIDENTIFIER NULL,
        equipo_id         UNIQUEIDENTIFIER NULL,
        inicio            DATETIME2(0)     NOT NULL,
        fin               DATETIME2(0)     NULL,
        conectado         BIT              NOT NULL CONSTRAINT DF_Paros_conectado DEFAULT 0,
        rol_cero          VARCHAR(9)       NULL,
        detiene_linea     BIT              NOT NULL CONSTRAINT DF_Paros_detiene DEFAULT 0,
        estado            VARCHAR(10)      NOT NULL CONSTRAINT DF_Paros_estado DEFAULT 'PROPUESTO',
        causa_sugerida_id SMALLINT         NULL CONSTRAINT FK_Paros_causa_sug REFERENCES dbo.CausasParo (causa_id),
        puntaje_firma     TINYINT          NULL,
        causa_id          SMALLINT         NULL CONSTRAINT FK_Paros_causa REFERENCES dbo.CausasParo (causa_id),
        desenlace_defecto CHAR(1)          NULL,
        sesion_id         BIGINT           NULL CONSTRAINT FK_Paros_sesion REFERENCES dbo.SesionesMarcha (sesion_id),
        interrupcion_id   BIGINT           NULL CONSTRAINT FK_Paros_interr REFERENCES dbo.InterrupcionesEnergiaRed (interrupcion_id),
        intervencion_id   UNIQUEIDENTIFIER NULL,
        cambio_id         UNIQUEIDENTIFIER NULL,
        nota              NVARCHAR(500)    NULL,
        clasificado_por   UNIQUEIDENTIFIER NULL,
        clasificado_en    DATETIME2(3)     NULL,
        origen            VARCHAR(10)      NOT NULL CONSTRAINT DF_Paros_origen DEFAULT 'SISTEMA',
        CONSTRAINT CK_Paros_alcance_val CHECK (alcance IN ('EQUIPO', 'TOMA', 'CAJA', 'TRAMO', 'LINEA', 'PLANTA')),
        CONSTRAINT CK_Paros_estado CHECK (estado IN ('PROPUESTO', 'CONFIRMADO', 'DESCARTADO')),
        CONSTRAINT CK_Paros_puntaje CHECK (puntaje_firma BETWEEN 0 AND 100),
        CONSTRAINT CK_Paros_desenlace CHECK (desenlace_defecto IN ('A', 'B', 'C')),
        CONSTRAINT CK_Paros_origen CHECK (origen IN ('SISTEMA', 'MANUAL', 'MINADO')),
        CONSTRAINT CK_Paros_alcance CHECK ((alcance = 'EQUIPO' AND equipo_id IS NOT NULL) OR (alcance = 'TRAMO' AND tramo_id IS NOT NULL)
            OR (alcance = 'TOMA' AND toma_id IS NOT NULL) OR (alcance = 'CAJA' AND caja_id IS NOT NULL)
            OR (alcance = 'LINEA' AND linea_id IS NOT NULL) OR alcance = 'PLANTA'),
        CONSTRAINT CK_Paros_conf CHECK (estado <> 'CONFIRMADO' OR causa_id IS NOT NULL),
        CONSTRAINT CK_Paros_fin  CHECK (fin IS NULL OR fin >= inicio)
    );
    CREATE INDEX IX_Paros_equipo ON dbo.Paros (equipo_id, inicio) WHERE equipo_id IS NOT NULL;
    CREATE INDEX IX_Paros_pendientes ON dbo.Paros (estado, inicio DESC) WHERE estado = 'PROPUESTO';
    PRINT '++ Tabla Paros creada.';
END
GO

IF COL_LENGTH('dbo.Paros', 'nota_descarte') IS NULL
    ALTER TABLE dbo.Paros ADD nota_descarte NVARCHAR(300) NULL;   -- motivo al descartar un paro propuesto (B3)
GO

IF OBJECT_ID('dbo.CalendarioLineas', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.CalendarioLineas (
        cal_id         INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_CalLin PRIMARY KEY,
        linea_id       UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_CalLin_linea REFERENCES dbo.Lineas (linea_id),
        desde          DATETIME2(0)     NOT NULL,
        hasta          DATETIME2(0)     NULL,
        estado         VARCHAR(16)      NOT NULL,
        motivo         NVARCHAR(300)    NULL,
        registrado_por UNIQUEIDENTIFIER NULL,
        origen         VARCHAR(10)      NOT NULL CONSTRAINT DF_CalLin_origen DEFAULT 'MANUAL',
        CONSTRAINT CK_CalLin_estado CHECK (estado IN ('ACTIVA', 'APAGADA_PROGRAMA', 'PARO_PROGRAMADO')),
        CONSTRAINT CK_CalLin_fechas CHECK (hasta IS NULL OR hasta > desde)
    );
    CREATE UNIQUE INDEX UX_CalLin_vigente ON dbo.CalendarioLineas (linea_id) WHERE hasta IS NULL;
    PRINT '++ Tabla CalendarioLineas creada.';
END
GO

-- Nada de esto se borra
IF OBJECT_ID('dbo.TR_Paros_no_borrar', 'TR') IS NULL
    EXEC ('CREATE TRIGGER dbo.TR_Paros_no_borrar ON dbo.Paros INSTEAD OF DELETE AS
           BEGIN THROW 50400, N''El historial de paros no se borra.'', 1; END');
GO
IF OBJECT_ID('dbo.TR_CalLin_no_borrar', 'TR') IS NULL
    EXEC ('CREATE TRIGGER dbo.TR_CalLin_no_borrar ON dbo.CalendarioLineas INSTEAD OF DELETE AS
           BEGIN THROW 50400, N''El calendario de lineas no se borra.'', 1; END');
GO

-- ---------- CambiosEstado: causa, paro, advertencia, refuerzos, evento ----------
IF COL_LENGTH('dbo.CambiosEstado', 'causa_id') IS NULL
    ALTER TABLE dbo.CambiosEstado ADD causa_id SMALLINT NULL CONSTRAINT FK_CambEst_causa REFERENCES dbo.CausasParo (causa_id);
GO
IF COL_LENGTH('dbo.CambiosEstado', 'paro_id') IS NULL
    ALTER TABLE dbo.CambiosEstado ADD paro_id BIGINT NULL CONSTRAINT FK_CambEst_paro REFERENCES dbo.Paros (paro_id);
GO
IF COL_LENGTH('dbo.CambiosEstado', 'advertencia_valor_id') IS NULL
    ALTER TABLE dbo.CambiosEstado ADD advertencia_valor_id SMALLINT NULL CONSTRAINT FK_CambEst_advert REFERENCES dbo.CatalogosValores (valor_id);   -- ADVERTENCIA: POSIBLE_SEDIMENTACION, PICO_VOLTAJE...
GO
IF COL_LENGTH('dbo.CambiosEstado', 'refuerzos') IS NULL
    ALTER TABLE dbo.CambiosEstado ADD refuerzos TINYINT NULL CONSTRAINT CK_CambEst_refuerzos CHECK (refuerzos BETWEEN 0 AND 3);
GO
IF COL_LENGTH('dbo.CambiosEstado', 'evento_id') IS NULL
    ALTER TABLE dbo.CambiosEstado ADD evento_id BIGINT NULL;   -- arranque (EventosInversor) que la origino
GO

-- [S2] tipo ADVERTENCIA en el CHECK de V013
IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_CambEst_tipo' AND parent_object_id = OBJECT_ID('dbo.CambiosEstado')
           AND definition NOT LIKE '%ADVERTENCIA%')
    ALTER TABLE dbo.CambiosEstado DROP CONSTRAINT CK_CambEst_tipo;
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_CambEst_tipo' AND parent_object_id = OBJECT_ID('dbo.CambiosEstado'))
    ALTER TABLE dbo.CambiosEstado ADD CONSTRAINT CK_CambEst_tipo
        CHECK (tipo IN ('SIN_DATOS', 'SONDA', 'REEMPLAZADO', 'ADVERTENCIA'));
GO
-- [S2] un aviso abierto por CERO, tipo y advertencia
IF NOT EXISTS (SELECT 1 FROM sys.index_columns ic
               JOIN sys.indexes i ON i.object_id = ic.object_id AND i.index_id = ic.index_id
               WHERE i.object_id = OBJECT_ID('dbo.CambiosEstado') AND i.name = 'UX_CambEst_abierto'
                 AND ic.column_id = COLUMNPROPERTY(OBJECT_ID('dbo.CambiosEstado'), 'advertencia_valor_id', 'ColumnId'))
    CREATE UNIQUE INDEX UX_CambEst_abierto ON dbo.CambiosEstado (equipo_id, tipo, advertencia_valor_id)
        WHERE estado <> 'CERRADO' WITH (DROP_EXISTING = ON);
GO

-- ---------- Semilla de causas (idempotente; no pisa lo que edite el administrador) ----------
MERGE dbo.CausasParo AS t
USING (
    SELECT v.codigo, v.nombre, v.grupo, v.planificado, v.es_falla, v.firma
    FROM (VALUES
     ('STANDBY_PRODUCCION',        N'Stand-by de producci`on',        'PRODUCCION',    1, 0, N'Conectado, sin marcha, l`inea activa; el producto pide menos CEROS'),
     ('SOSPECHA_DEFECTO',          N'Sospecha de defecto',            'CALIDAD',       0, 0, N'Retirado en marcha y reemplazado en la misma toma; lleva desenlace A/B/C'),
     ('ORDEN_MANTENIMIENTO',       N'Orden de mantenimiento',         'MANTENIMIENTO', 1, 0, N'Orden preventiva abierta; se reemplaza por uno en stand-by'),
     ('VIBRACION_OBJETO_ESFUERZO', N'Vibraci`on, objeto o esfuerzo',  'FALLA',         0, 1, N'Anomal`ia o sobrecarga t`ermica antes del paro; objeto ca`ido en el tanque'),
     ('FALLA_MECANICA',            N'Falla mec`anica',                'FALLA',         0, 1, N'Falla del inversor por corriente o sobrecarga, o anomal`ia alta'),
     ('FALLA_ELECTRICA',           N'Falla el`ectrica',               'FALLA',         0, 1, N'Falla el`ectrica del inversor (sobretensi`on, baja tensi`on, p`erdida de fase, temperatura)'),
     ('SEDIMENTACION',             N'Sedimentaci`on',                 'OPERACION',     0, 1, N'Causa que anota el usuario al revisar una advertencia POSIBLE_SEDIMENTACION; el sistema no la asigna solo'),
     ('CORTE_ENERGIA',             N'Corte de energ`ia',              'ENERGIA',       0, 0, N'InterrupcionesEnergiaRed clase ENERGIA_*'),
     ('LINEA_APAGADA_PROGRAMA',    N'L`inea apagada por programa',    'PROGRAMA',      1, 0, N'CalendarioLineas = APAGADA_PROGRAMA; no es falla'),
     ('SIN_CLASIFICAR',            N'Sin clasificar',                 'PENDIENTE',     0, 0, N'Por defecto, hasta que el usuario lo complete'),
     ('ATASCAMIENTO_BOMBA',        N'Atascamiento de bomba',          'FALLA',         0, 1, NULL),
     ('SIN_CONEXION',              N'Sin conexi`on',                  'ENERGIA',       0, 0, NULL),
     ('BAJON_TENSION',             N'Baj`on de tensi`on',             'ENERGIA',       0, 0, NULL),
     ('SIN_SENAL_WIFI',            N'Sin se`nal Wi-Fi',               'ENERGIA',       0, 0, NULL),
     ('FALTA_ESMALTE',             N'Falta de esmalte',               'PRODUCCION',    0, 0, NULL),
     ('CAMBIO_FORMATO',            N'Cambio de formato',              'PROGRAMA',      1, 0, NULL),
     ('LIMPIEZA_PROGRAMADA',       N'Limpieza programada',            'MANTENIMIENTO', 1, 0, NULL),
     ('PRUEBA_PENDIENTE',          N'Prueba pendiente',               'PENDIENTE',     0, 0, NULL),
     ('OTRA',                      N'Otra',                           'PENDIENTE',     0, 0, NULL)
    ) AS v (codigo, nombre, grupo, planificado, es_falla, firma)
) AS s ON t.codigo = s.codigo
WHEN NOT MATCHED THEN
    INSERT (codigo, nombre, grupo, planificado, es_falla, firma, activo)
    VALUES (s.codigo,
            REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(s.nombre, N'`a', NCHAR(225)), N'`e', NCHAR(233)), N'`i', NCHAR(237)), N'`o', NCHAR(243)), N'`u', NCHAR(250)), N'`n', NCHAR(241)),
            s.grupo, s.planificado, s.es_falla,
            REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(s.firma, N'`a', NCHAR(225)), N'`e', NCHAR(233)), N'`i', NCHAR(237)), N'`o', NCHAR(243)), N'`u', NCHAR(250)), N'`n', NCHAR(241)),
            1);
GO

-- Equivalencia del vocabulario viejo de CambiosEstado.motivo -> causa (solo donde no hay causa)
UPDATE c
SET c.causa_id = k.causa_id
FROM dbo.CambiosEstado c
JOIN (VALUES ('APAGADO', 'STANDBY_PRODUCCION'), ('MANTENIMIENTO', 'ORDEN_MANTENIMIENTO'),
             ('RETIRADO', 'SIN_CLASIFICAR'), ('OTRO', 'SIN_CLASIFICAR')) m (motivo, codigo) ON m.motivo = c.motivo
JOIN dbo.CausasParo k ON k.codigo = m.codigo
WHERE c.causa_id IS NULL;
GO

-- ---------- Llaves foraneas que faltaban por orden de creacion ----------
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_SesMar_paro')
    ALTER TABLE dbo.SesionesMarcha ADD CONSTRAINT FK_SesMar_paro FOREIGN KEY (paro_id) REFERENCES dbo.Paros (paro_id);
GO
IF COL_LENGTH('dbo.SesionesMarcha', 'causa_id') IS NOT NULL AND NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_SesMarcha_causa')
    ALTER TABLE dbo.SesionesMarcha ADD CONSTRAINT FK_SesMarcha_causa FOREIGN KEY (causa_id) REFERENCES dbo.CausasParo (causa_id);
GO
IF COL_LENGTH('dbo.InterrupcionesEnergiaRed', 'causa_id') IS NOT NULL AND NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_IntEnRed_causa')
    ALTER TABLE dbo.InterrupcionesEnergiaRed ADD CONSTRAINT FK_IntEnRed_causa FOREIGN KEY (causa_id) REFERENCES dbo.CausasParo (causa_id);
GO
IF COL_LENGTH('dbo.EventosTension', 'causa_id') IS NOT NULL AND NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_EvTension_causa')
    ALTER TABLE dbo.EventosTension ADD CONSTRAINT FK_EvTension_causa FOREIGN KEY (causa_id) REFERENCES dbo.CausasParo (causa_id);
GO

-- ---------- Equipos: marca "revisar antes de usar" ----------
IF COL_LENGTH('dbo.Equipos', 'revisar_antes_uso') IS NULL
    ALTER TABLE dbo.Equipos ADD revisar_antes_uso BIT NOT NULL CONSTRAINT DF_Equipos_revisar DEFAULT 0;
GO
IF COL_LENGTH('dbo.Equipos', 'revisar_cambio_id') IS NULL
    ALTER TABLE dbo.Equipos ADD revisar_cambio_id UNIQUEIDENTIFIER NULL;   -- CambiosEstado con la advertencia que la encendio
GO
IF COL_LENGTH('dbo.Equipos', 'revisar_desde') IS NULL
    ALTER TABLE dbo.Equipos ADD revisar_desde DATETIME2(0) NULL;
GO

-- ---------- vw_Bandeja: una fila por caso ----------
CREATE OR ALTER VIEW dbo.vw_Bandeja
AS
-- CambiosEstado (advertencias y avisos de V013)
SELECT CAST(CASE WHEN c.advertencia_valor_id IS NOT NULL THEN 'ADVERTENCIA' ELSE 'CAMBIO_ESTADO' END AS VARCHAR(20)) AS tipo,
       CAST(c.cambio_id AS VARCHAR(40))           AS caso_id,
       e.planta_id, cj.linea_id, cj.caja_id, c.equipo_id,
       CAST(c.detectado_en AS DATETIME2(3))       AS instante,
       CAST(NULL AS DATETIME2(3))                 AS fin,
       c.causa_id,
       CAST(NULL AS SMALLINT)                     AS causa_sugerida_id,
       CAST(CASE WHEN c.estado = 'PENDIENTE' THEN 'PENDIENTE' ELSE 'RESUELTO' END AS VARCHAR(10)) AS estado,
       c.clasificado_usuario_id                   AS resuelto_por,
       CAST(c.clasificado_en AS DATETIME2(3))     AS resuelto_en,
       CAST(ISNULL(c.detalle, c.tipo) AS NVARCHAR(300)) AS detalle
FROM dbo.CambiosEstado c
JOIN dbo.Equipos e ON e.equipo_id = c.equipo_id
LEFT JOIN dbo.Tomas tm ON tm.toma_id = c.toma_id
LEFT JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id
WHERE c.tipo <> 'REEMPLAZADO'
UNION ALL
-- Paros
SELECT 'PARO', CAST(p.paro_id AS VARCHAR(40)),
       p.planta_id, p.linea_id, p.caja_id, p.equipo_id,
       CAST(p.inicio AS DATETIME2(3)), CAST(p.fin AS DATETIME2(3)),
       p.causa_id, p.causa_sugerida_id,
       CASE WHEN p.estado = 'PROPUESTO' THEN 'PENDIENTE' ELSE 'RESUELTO' END,
       p.clasificado_por, CAST(p.clasificado_en AS DATETIME2(3)),
       CAST(ISNULL(p.nota, p.alcance) AS NVARCHAR(300))
FROM dbo.Paros p
UNION ALL
-- Interrupciones de energia y red
SELECT CASE WHEN i.clase IN ('RED_LOCAL', 'FALLA_NODO', 'SIN_DATOS') THEN 'NODO_SIN_SENAL' ELSE 'CORTE_ENERGIA' END,
       CAST(i.interrupcion_id AS VARCHAR(40)),
       i.planta_id, i.linea_id, i.caja_id, CAST(NULL AS UNIQUEIDENTIFIER),
       i.inicio, i.fin,
       i.causa_id, CAST(NULL AS SMALLINT),
       CASE WHEN i.causa_id IS NULL THEN 'PENDIENTE' ELSE 'RESUELTO' END,
       i.resuelto_por, CAST(i.resuelto_en AS DATETIME2(3)),
       CAST(i.clase + ' / ' + i.alcance AS NVARCHAR(300))
FROM dbo.InterrupcionesEnergiaRed i
UNION ALL
-- Bajones de tension
SELECT 'BAJON_TENSION', CAST(t.evento_id AS VARCHAR(40)),
       t.planta_id, t.linea_id, t.caja_id, CAST(NULL AS UNIQUEIDENTIFIER),
       CAST(t.inicio AS DATETIME2(3)), CAST(t.fin AS DATETIME2(3)),
       t.causa_id, CAST(NULL AS SMALLINT),
       CASE WHEN t.causa_id IS NULL THEN 'PENDIENTE' ELSE 'RESUELTO' END,
       t.resuelto_por, CAST(t.resuelto_en AS DATETIME2(3)),
       CAST(t.origen_deteccion + ' / ' + t.alcance AS NVARCHAR(300))
FROM dbo.EventosTension t
UNION ALL
-- Sesiones de marcha sin dueno (y las ya resueltas a mano)
SELECT 'SESION_HUERFANA', CAST(s.sesion_id AS VARCHAR(40)),
       COALESCE(eq.planta_id, ln.planta_id), cj.linea_id, cj.caja_id, eq.equipo_id,
       CAST(s.inicio AS DATETIME2(3)), CAST(s.fin AS DATETIME2(3)),
       s.causa_id, CAST(NULL AS SMALLINT),
       CASE WHEN s.estado = 'HUERFANA' AND s.causa_id IS NULL THEN 'PENDIENTE' ELSE 'RESUELTO' END,
       ISNULL(s.resuelto_por, s.asociada_por), CAST(s.resuelto_en AS DATETIME2(3)),
       CAST(ISNULL(s.asociada_nota, s.estado) AS NVARCHAR(300))
FROM dbo.SesionesMarcha s
LEFT JOIN dbo.Equipos eq ON eq.equipo_num = s.equipo_num
LEFT JOIN dbo.Tomas tm ON tm.toma_num = s.toma_num
LEFT JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id
LEFT JOIN dbo.Lineas ln ON ln.linea_id = cj.linea_id
WHERE s.estado IN ('HUERFANA', 'ASOCIADA_A_MANO', 'DESCARTADA')
UNION ALL
-- CEROS marcados "revisar antes de usar"
SELECT 'REVISAR_ANTES_USO', CAST(q.equipo_id AS VARCHAR(40)),
       q.planta_id, q.linea_id, CAST(NULL AS UNIQUEIDENTIFIER), q.equipo_id,
       CAST(q.revisar_desde AS DATETIME2(3)), CAST(NULL AS DATETIME2(3)),
       CAST(NULL AS SMALLINT), CAST(NULL AS SMALLINT),
       'PENDIENTE', CAST(NULL AS UNIQUEIDENTIFIER), CAST(NULL AS DATETIME2(3)),
       CAST(N'Revisar antes de usar' AS NVARCHAR(300))
FROM dbo.Equipos q
WHERE q.revisar_antes_uso = 1;
GO

-- [S2] Etapa 3: acciones de auditoria y parametros que usan los procedimientos de V023 (paros, causas y calendario) (idempotente).
INSERT INTO dbo.AuditoriaAcciones (accion, categoria, area, origen)
SELECT v.accion, v.categoria, v.area, v.origen
FROM (VALUES
    ('PARO_REVISAR',          'PARO',       'MAN', 'AUTOMATICO'),
    ('PARO_REGISTRAR',        'PARO',       'MAN', 'MANUAL'),
    ('PARO_CLASIFICAR',       'PARO',       'MAN', 'MANUAL'),
    ('CAUSA_PARO_GUARDAR',    'CATALOGO',   'AJU', 'MANUAL'),
    ('CALENDARIO_LINEA_GUARDAR', 'CALENDARIO', 'PRO', 'MANUAL')
) AS v (accion, categoria, area, origen)
WHERE NOT EXISTS (SELECT 1 FROM dbo.AuditoriaAcciones a WHERE a.accion = v.accion);
GO
INSERT INTO dbo.ConfiguracionSistema (clave, valor, descripcion, solo_lectura)
SELECT v.clave, v.valor, v.descripcion, 0
FROM (VALUES
    ('PARO_MIN_MIN',            N'15',  N'Minutos sin marcha de un CERO para proponer un paro (sp_vx_paros_revisar).'),
    ('PAROS_VENTANA_H',         N'48',  N'Horas hacia atras que revisa sp_vx_paros_revisar cuando no recibe fechas.'),
    ('PARO_REEMPLAZO_MIN',      N'30',  N'Minutos para considerar que otro CERO reemplazo al retirado en la misma toma (SOSPECHA_DEFECTO).'),
    ('SOBRECARGA_PREVIA_MIN',   N'30',  N'Minutos antes del paro en que una sobrecarga o temperatura alta sugiere VIBRACION_OBJETO_ESFUERZO.'),
    ('SEDIM_HISTORIA_DIAS',     N'30',  N'Dias de arranques previos con que se calcula el pico tipico de un CERO (posible sedimentacion).'),
    ('SEDIM_MUESTRAS_MIN',      N'3',   N'Arranques previos minimos para calcular el pico tipico; con menos no se avisa.'),
    ('LINEAS_APAGADAS_PROGRAMA', N'2',  N'Lineas apagadas por programa a la vez; si el calendario supera el valor, se avisa (no se rechaza).')
) AS v (clave, valor, descripcion)
WHERE NOT EXISTS (SELECT 1 FROM dbo.ConfiguracionSistema c WHERE c.clave = v.clave);
GO

PRINT '-- V023 lista (paros, causas y calendario de lineas).';
GO
