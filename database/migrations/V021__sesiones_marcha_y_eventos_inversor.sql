SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- V021__sesiones_marcha_y_eventos_inversor.sql
-- F07 / S2: sesiones de marcha y eventos del inversor (05/12/2026).
-- Papel aprobado: docs/modelo_de_datos_y_plan_del_proyecto/F05_basedatos_diccionario_y_migraciones/
--   migraciones_en_papel.md (seccion V021) y diccionario_de_datos.md (seccion 7).
--
--   dbo.SesionesMarcha            una sola verdad de marcha por toma, con sus totales
--                                 (estado ABIERTA / ASIGNADA / HUERFANA / ASOCIADA_A_MANO / DESCARTADA)
--   dbo.EventosInversor           arranques con pico, cambios de frecuencia, fallas, alarmas
--                                 (origen_frecuencia y caudal_lh; motivo_valor_id corregible en Bandeja)
--   dbo.IntervalosFuncionamiento  queda CONGELADA: trigger INSTEAD OF INSERT que rechaza filas nuevas
--   dbo.vw_IntervalosFuncionamiento  une los intervalos viejos y las sesiones cerradas
--   SesionesMarcha.causa_id / resuelto_por / resuelto_en   (C3-11, alimentan vw_Bandeja de V023)
--   ConfiguracionSistema / ParametrosHistorial: SESION_VENTANA_SONDA_MIN = 30
--
-- Depende de V017-V020: Equipos.equipo_num (V018), CodigosFallaInversor (V018),
-- CatalogosValores (V017), ParametrosHistorial (V019, opcional).
-- Aditiva y re-ejecutable. NO inserta en schema_migrations (lo hace el instalador).
-- Sin datos minados.
--
-- Procedimientos (etapa siguiente, NO se escriben aqui):
--   sp_vx_sesiones_revisar (nuevo: abre, cierra y asigna sesiones; al asociar a mano hace
--   UPDATE LecturasInversor5min SET equipo_num = ... y solo mientras el mes no este purgado).
-- Pendiente del procedimiento de V023: sp_vx_paros_revisar usa SesionesMarcha.paro_id.
--
-- [S2] SesionesMarcha.causa_id se crea aqui SIN llave foranea (CausasParo nace en V023);
--      la FK FK_SesMarcha_causa la agrega V023, como pide el papel.
-- [S2] IntervalosFuncionamiento: se congela con un trigger; los scripts de demo antiguos
--      (database/scripts/11_ceros_001_070_demo.sql, database/seeds/06_demo_mediciones_ceros.sql)
--      ya no pueden insertar en ella.
-- [S2] SESION_VENTANA_SONDA_MIN se escribe tambien en ParametrosHistorial (si existe), porque
--      V019 copio los parametros antes de que existiera esta clave.
--
-- Revertir: database/scripts/19_revertir_V021.sql
-- Aplica a: VERTEX_DEMO, VERTEX_REAL y VERTEX_PRUEBA
-- ============================================================

SET NOCOUNT ON;
GO

IF OBJECT_ID('dbo.SesionesMarcha', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.SesionesMarcha (
        sesion_id        BIGINT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_SesMar PRIMARY KEY,
        toma_num         SMALLINT         NOT NULL,
        inversor_num     SMALLINT         NOT NULL,
        motor_id         UNIQUEIDENTIFIER NULL,
        inicio           DATETIME2(0)     NOT NULL,
        fin              DATETIME2(0)     NULL,
        ultima_lectura   DATETIME2(0)     NOT NULL,
        estado           VARCHAR(16)      NOT NULL,
        equipo_num       SMALLINT         NULL,
        sonda_id         UNIQUEIDENTIFIER NULL,
        seg_marcha       INT              NOT NULL CONSTRAINT DF_SesMar_seg      DEFAULT 0,
        kwh              DECIMAL(10, 3)   NOT NULL CONSTRAINT DF_SesMar_kwh      DEFAULT 0,
        arranques        SMALLINT         NOT NULL CONSTRAINT DF_SesMar_arr      DEFAULT 0,
        arranque_pico_ca SMALLINT         NULL,
        frec_prom_chz    SMALLINT         NULL,
        frec_cambios     SMALLINT         NOT NULL CONSTRAINT DF_SesMar_fcamb    DEFAULT 0,
        temp_motor_max_dc SMALLINT        NULL,
        rol_cero         VARCHAR(9)       NULL,
        fin_motivo       VARCHAR(12)      NULL,
        paro_id          BIGINT           NULL,                -- FK_SesMar_paro la agrega V023
        asociada_por     UNIQUEIDENTIFIER NULL,
        asociada_nota    NVARCHAR(300)    NULL,
        origen           VARCHAR(10)      NOT NULL CONSTRAINT DF_SesMar_origen   DEFAULT 'CAPTURA',
        CONSTRAINT CK_SesMar_estado CHECK (estado IN ('ABIERTA', 'ASIGNADA', 'HUERFANA', 'ASOCIADA_A_MANO', 'DESCARTADA')),
        CONSTRAINT CK_SesMar_finmotivo CHECK (fin_motivo IS NULL OR fin_motivo IN ('PARADA', 'FALLA', 'CORTE', 'SIN_SENAL', 'DESCONEXION')),
        CONSTRAINT CK_SesMar_dueno CHECK (estado NOT IN ('ASIGNADA', 'ASOCIADA_A_MANO') OR equipo_num IS NOT NULL),
        CONSTRAINT CK_SesMar_fin   CHECK (fin IS NULL OR fin >= inicio)
    );
    -- Una sola sesion abierta por toma
    CREATE UNIQUE INDEX UX_SesMar_toma_abierta ON dbo.SesionesMarcha (toma_num) WHERE fin IS NULL;
    CREATE INDEX IX_SesMar_estado ON dbo.SesionesMarcha (estado, inicio DESC);
    CREATE INDEX IX_SesMar_equipo ON dbo.SesionesMarcha (equipo_num, inicio) WHERE equipo_num IS NOT NULL;
    PRINT '++ Tabla SesionesMarcha creada.';
END
GO

-- C3-11: resuelto de sesiones huerfanas (causa_id sin FK hasta V023)
IF COL_LENGTH('dbo.SesionesMarcha', 'causa_id') IS NULL
    ALTER TABLE dbo.SesionesMarcha ADD causa_id SMALLINT NULL;
GO
IF COL_LENGTH('dbo.SesionesMarcha', 'resuelto_por') IS NULL
    ALTER TABLE dbo.SesionesMarcha ADD resuelto_por UNIQUEIDENTIFIER NULL;
GO
IF COL_LENGTH('dbo.SesionesMarcha', 'resuelto_en') IS NULL
    ALTER TABLE dbo.SesionesMarcha ADD resuelto_en DATETIME2(0) NULL;
GO

IF OBJECT_ID('dbo.EventosInversor', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.EventosInversor (
        evento_id        BIGINT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_EvInv PRIMARY KEY NONCLUSTERED,
        toma_num         SMALLINT      NOT NULL,
        inversor_num     SMALLINT      NOT NULL,
        equipo_num       SMALLINT      NULL,
        instante         DATETIME2(1)  NOT NULL,
        tipo             VARCHAR(17)   NOT NULL,
        valor_antes      INT           NULL,
        valor_despues    INT           NULL,
        codigo_falla_id  SMALLINT      NULL CONSTRAINT FK_EvInv_falla  FOREIGN KEY REFERENCES dbo.CodigosFallaInversor (codigo_falla_id),
        fin              DATETIME2(0)  NULL,
        motivo_valor_id  SMALLINT      NULL CONSTRAINT FK_EvInv_motivo FOREIGN KEY REFERENCES dbo.CatalogosValores (valor_id),   -- MOTIVO_OPERARIO (VISCOSIDAD, GRAMAJE, OTRO...); corregible en Bandeja
        origen_frecuencia VARCHAR(16)  NOT NULL CONSTRAINT DF_EvInv_origfrec DEFAULT 'DESCONOCIDO',   -- 05/12: quien cambio la frecuencia
        caudal_lh        DECIMAL(7, 2) NULL,                  -- 05/12: caudal del flujometro (L/h); siempre NULL por ahora
        origen           TINYINT       NOT NULL,              -- ojo: `origen` ya es 1 CAPTURA / 2 MINADO; por eso la columna nueva es origen_frecuencia
        CONSTRAINT CK_EvInv_tipo CHECK (tipo IN ('CAMBIO_FRECUENCIA', 'ARRANQUE', 'FALLA', 'ALARMA', 'REARME', 'SOBRECARGA')),
        CONSTRAINT CK_EvInv_origfrec CHECK (origen_frecuencia IN ('TECLADO_INVERSOR', 'PLC_POSTDATA', 'DESCONOCIDO')),
        CONSTRAINT CK_EvInv_origen CHECK (origen IN (1, 2)),
        CONSTRAINT UQ_EvInv UNIQUE CLUSTERED (toma_num, instante, tipo)
    );
    CREATE INDEX IX_EvInv_equipo ON dbo.EventosInversor (equipo_num, instante) WHERE equipo_num IS NOT NULL;
    PRINT '++ Tabla EventosInversor creada.';
END
GO

-- Por si la tabla vino de un contrato anterior sin las dos columnas del 05/12
IF COL_LENGTH('dbo.EventosInversor', 'origen_frecuencia') IS NULL
    ALTER TABLE dbo.EventosInversor ADD origen_frecuencia VARCHAR(16) NOT NULL CONSTRAINT DF_EvInv_origfrec DEFAULT 'DESCONOCIDO';
GO
IF COL_LENGTH('dbo.EventosInversor', 'caudal_lh') IS NULL
    ALTER TABLE dbo.EventosInversor ADD caudal_lh DECIMAL(7, 2) NULL;
GO

-- Nada de esto se borra: sobreviven al cierre mensual
IF OBJECT_ID('dbo.TR_SesMar_no_borrar', 'TR') IS NULL
    EXEC ('CREATE TRIGGER dbo.TR_SesMar_no_borrar ON dbo.SesionesMarcha INSTEAD OF DELETE AS
           BEGIN THROW 50400, N''Las sesiones de marcha no se borran.'', 1; END');
GO
IF OBJECT_ID('dbo.TR_EvInv_no_borrar', 'TR') IS NULL
    EXEC ('CREATE TRIGGER dbo.TR_EvInv_no_borrar ON dbo.EventosInversor INSTEAD OF DELETE AS
           BEGIN THROW 50400, N''Los eventos del inversor no se borran.'', 1; END');
GO

-- IntervalosFuncionamiento queda congelada: se conserva lo que hay y no entran filas nuevas
IF OBJECT_ID('dbo.TR_IntFun_congelada', 'TR') IS NULL
    EXEC ('CREATE TRIGGER dbo.TR_IntFun_congelada ON dbo.IntervalosFuncionamiento INSTEAD OF INSERT AS
           BEGIN THROW 50401, N''IntervalosFuncionamiento esta congelada (V021): la marcha sale de SesionesMarcha.'', 1; END');
GO

-- Vista: intervalos viejos (congelados) + sesiones cerradas con dueno, con las columnas de la tabla de V003
CREATE OR ALTER VIEW dbo.vw_IntervalosFuncionamiento
AS
SELECT CAST('LEGADO' AS VARCHAR(8)) AS fuente,
       i.motor_id, i.equipo_id, i.inicio, i.fin, i.duracion_min, i.tipo_cierre, i.provenance
FROM dbo.IntervalosFuncionamiento i
UNION ALL
SELECT CAST('SESION' AS VARCHAR(8)),
       s.motor_id, e.equipo_id,
       CAST(s.inicio AS DATETIME2(3)), CAST(s.fin AS DATETIME2(3)),
       CAST(DATEDIFF(SECOND, s.inicio, s.fin) / 60.0 AS DECIMAL(12, 4)),
       CAST(CASE s.fin_motivo WHEN 'PARADA' THEN 'PARADA_NORMAL' WHEN 'FALLA' THEN 'FALLA' ELSE 'DESCONOCIDO' END AS VARCHAR(30)),
       CAST(CASE WHEN s.origen = 'CAPTURA' THEN 'REAL' ELSE 'SIMULADA' END AS VARCHAR(20))
FROM dbo.SesionesMarcha s
JOIN dbo.Equipos e ON e.equipo_num = s.equipo_num
WHERE s.estado IN ('ASIGNADA', 'ASOCIADA_A_MANO') AND s.fin IS NOT NULL;
GO

-- Semilla: SESION_VENTANA_SONDA_MIN = 30 (minutos para asignar una sesion a la sonda)
IF NOT EXISTS (SELECT 1 FROM dbo.ConfiguracionSistema WHERE clave = 'SESION_VENTANA_SONDA_MIN')
BEGIN
    INSERT INTO dbo.ConfiguracionSistema (clave, valor, descripcion, solo_lectura)
    VALUES ('SESION_VENTANA_SONDA_MIN', N'30',
            N'Ventana en minutos para asignar una sesion de marcha a la sonda de un CERO.', 0);
    PRINT '++ ConfiguracionSistema.SESION_VENTANA_SONDA_MIN = 30.';
END
GO
IF OBJECT_ID('dbo.ParametrosHistorial', 'U') IS NOT NULL
    EXEC (N'IF NOT EXISTS (SELECT 1 FROM dbo.ParametrosHistorial
                           WHERE clave = ''SESION_VENTANA_SONDA_MIN'' AND ambito = ''GLOBAL'' AND ambito_id IS NULL AND vigente_hasta IS NULL)
                INSERT INTO dbo.ParametrosHistorial (clave, ambito, ambito_id, valor, vigente_desde, motivo)
                VALUES (''SESION_VENTANA_SONDA_MIN'', ''GLOBAL'', NULL, N''30'', ''2026-07-01'', N''V021: semilla'');');
GO

-- [S2] Acciones de auditoria de los procedimientos del grupo B
IF OBJECT_ID('dbo.AuditoriaAcciones', 'U') IS NOT NULL
    INSERT INTO dbo.AuditoriaAcciones (accion, categoria, area, origen)
    SELECT v.accion, v.categoria, v.area, v.origen
    FROM (VALUES
        ('SESION_RESOLVER', 'SESION', 'PLA', 'MANUAL'),
        ('EVENTO_INVERSOR_CLASIFICAR', 'SESION', 'PLA', 'MANUAL')
    ) AS v (accion, categoria, area, origen)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.AuditoriaAcciones c WHERE c.accion = v.accion);
GO

PRINT '-- V021 lista (sesiones de marcha y eventos del inversor).';
GO
