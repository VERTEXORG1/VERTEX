SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- V022__interrupciones_energia_red_y_bajones_tension.sql
-- F07 / S2: un solo dueno para cortes y falta de red, y bajones de tension (05/12/2026).
-- Papel aprobado: migraciones_en_papel.md (seccion V022) y diccionario_de_datos.md (seccion 8).
--
--   dbo.InterrupcionesEnergiaRed  cortes de energia y falta de red (alcance NODO/CAJA/LINEA/PLANTA)
--   dbo.EventosTension            bajones de tension vistos por el bus DC
--   dbo.CortesEnergia             la tabla de V013 se renombra CortesEnergia_V013 (sus filas se
--                                 copian como PLANTA / ENERGIA_PLANTA) y CortesEnergia pasa a ser
--                                 una VISTA con las columnas de V013
--   C3-11: causa_id, resuelto_por, resuelto_en en InterrupcionesEnergiaRed y EventosTension
--          (la FK a CausasParo la agrega V023)
--
-- Depende de V017 (Plantas, Lineas, CajasInversores). Aditiva y re-ejecutable.
-- NO inserta en schema_migrations. Sin datos minados.
--
-- Procedimientos (etapa siguiente, NO se escriben aqui):
--   sp_vx_interrupciones_revisar (nuevo); sp_vx_cambios_estado_detectar deja de escribir cortes;
--   R__sp_vx_estados_recalcular.sql: un hueco > TOLERANCIA_HUECO_MIN ya no es MANTENIMIENTO,
--   pasa a SIN_SENAL ('sin senal'); MANTENIMIENTO solo con una IntervencionesMantenimiento que
--   cubra el periodo o un EventosPostura ACOSTADO > POSTURA_MANT_MIN confirmado.
--   Parametros que usan (los siembra V019): SENAL_HUECO_INTERVALOS, SENAL_TOTAL_PCT,
--   TENSION_BUS_DC_MIN_PCT, POSTURA_MANT_MIN.
--
-- Compatibilidad: sp_vx_cambios_estado_detectar (INSERT ... NOT EXISTS) y
--   sp_vx_cambios_estado_listar (SELECT corte_id, inicio, fin, duracion_min, ceros_afectados, ceros)
--   siguen funcionando con la vista: INSTEAD OF INSERT la convierte en una interrupcion de PLANTA y
--   INSTEAD OF DELETE conserva el "no se borra" de V013.
--
-- [S2] La vista asigna: ceros_afectados = tomas_en_marcha; ceros = nota; registrado_en = inicio;
--      corte_id = el interrupcion_id convertido a GUID. Al copiar, nodos_afectados = ceros_afectados.
-- [S2] Planta de las filas copiadas / insertadas por la vista: la mas antigua de dbo.Plantas.
-- [S2] Se agregan triggers "no se borra" a las dos tablas nuevas (el papel no los menciona, pero
--      CortesEnergia los tenia y la retencion es de 10 anos).
--
-- Revertir: database/scripts/20_revertir_V022.sql (antes: 21_revertir_V023.sql)
-- Aplica a: VERTEX_DEMO, VERTEX_REAL y VERTEX_PRUEBA
-- ============================================================

SET NOCOUNT ON;
GO

IF OBJECT_ID('dbo.InterrupcionesEnergiaRed', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.InterrupcionesEnergiaRed (
        interrupcion_id    BIGINT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_Interr PRIMARY KEY,
        alcance            VARCHAR(6)       NOT NULL,
        clase              VARCHAR(14)      NOT NULL,
        planta_id          UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_Interr_planta REFERENCES dbo.Plantas (planta_id),
        linea_id           UNIQUEIDENTIFIER NULL     CONSTRAINT FK_Interr_linea  REFERENCES dbo.Lineas (linea_id),
        caja_id            UNIQUEIDENTIFIER NULL     CONSTRAINT FK_Interr_caja   REFERENCES dbo.CajasInversores (caja_id),
        nodo_num           SMALLINT         NULL,
        inicio             DATETIME2(3)     NOT NULL,
        fin                DATETIME2(3)     NULL,
        duracion_min       AS CAST(DATEDIFF(SECOND, inicio, fin) / 60.0 AS DECIMAL(10, 1)) PERSISTED,
        nodos_afectados    INT              NOT NULL CONSTRAINT DF_Interr_nodos DEFAULT 1,
        tomas_en_marcha    INT              NOT NULL CONSTRAINT DF_Interr_tomas DEFAULT 0,
        lecturas_recuperadas INT            NOT NULL CONSTRAINT DF_Interr_recup DEFAULT 0,
        causa_reinicio     TINYINT          NULL,
        causa              VARCHAR(16)      NULL,
        clasificado_por    UNIQUEIDENTIFIER NULL,
        clasificado_en     DATETIME2(3)     NULL,
        nota               NVARCHAR(500)    NULL,
        origen             VARCHAR(10)      NOT NULL CONSTRAINT DF_Interr_origen DEFAULT 'SISTEMA',
        CONSTRAINT CK_Interr_alcance CHECK (alcance IN ('NODO', 'CAJA', 'LINEA', 'PLANTA')),
        CONSTRAINT CK_Interr_clase   CHECK (clase IN ('RED_LOCAL', 'RED_TOTAL', 'ENERGIA_CAJA', 'ENERGIA_PLANTA', 'FALLA_NODO', 'SIN_DATOS')),
        CONSTRAINT CK_Interr_causa   CHECK (causa IS NULL OR causa IN ('RED_EXTERNA', 'INTERNA', 'GUARDAMOTOR_RIEL', 'GUARDAMOTOR_CAJA', 'WIFI_PLANTA', 'PROGRAMADA', 'DESCONOCIDA')),
        CONSTRAINT CK_Interr_origen  CHECK (origen IN ('SISTEMA', 'MANUAL', 'MINADO')),
        CONSTRAINT CK_Interr_fin     CHECK (fin IS NULL OR fin >= inicio),
        CONSTRAINT CK_Interr_coherencia CHECK (
               (alcance = 'PLANTA' AND clase IN ('ENERGIA_PLANTA', 'RED_TOTAL'))
            OR (alcance = 'CAJA'   AND caja_id IS NOT NULL AND clase IN ('ENERGIA_CAJA', 'SIN_DATOS'))
            OR (alcance = 'LINEA'  AND linea_id IS NOT NULL AND clase IN ('ENERGIA_CAJA', 'RED_LOCAL', 'SIN_DATOS'))
            OR (alcance = 'NODO'   AND nodo_num IS NOT NULL AND clase IN ('RED_LOCAL', 'FALLA_NODO', 'SIN_DATOS')))
    );
    CREATE UNIQUE INDEX UX_Interr_nodo   ON dbo.InterrupcionesEnergiaRed (nodo_num, inicio) WHERE alcance = 'NODO';
    CREATE UNIQUE INDEX UX_Interr_planta ON dbo.InterrupcionesEnergiaRed (planta_id, inicio) WHERE alcance = 'PLANTA';
    CREATE INDEX IX_Interr_inicio ON dbo.InterrupcionesEnergiaRed (inicio, fin) INCLUDE (alcance, clase, caja_id);
    PRINT '++ Tabla InterrupcionesEnergiaRed creada.';
END
GO

IF OBJECT_ID('dbo.EventosTension', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.EventosTension (
        evento_id        BIGINT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_EvTens PRIMARY KEY,
        alcance          VARCHAR(6)       NOT NULL,
        planta_id        UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_EvTens_planta REFERENCES dbo.Plantas (planta_id),
        linea_id         UNIQUEIDENTIFIER NULL     CONSTRAINT FK_EvTens_linea  REFERENCES dbo.Lineas (linea_id),
        caja_id          UNIQUEIDENTIFIER NULL     CONSTRAINT FK_EvTens_caja   REFERENCES dbo.CajasInversores (caja_id),
        toma_num         SMALLINT         NULL,
        inicio           DATETIME2(0)     NOT NULL,
        fin              DATETIME2(0)     NULL,
        bus_dc_min_v     SMALLINT         NOT NULL,
        bus_dc_tipico_v  SMALLINT         NOT NULL,
        tomas_afectadas  INT              NOT NULL,
        origen_deteccion VARCHAR(16)      NOT NULL,
        origen           VARCHAR(10)      NOT NULL CONSTRAINT DF_EvTens_origen DEFAULT 'SISTEMA',
        CONSTRAINT CK_EvTens_alcance CHECK (alcance IN ('TOMA', 'CAJA', 'LINEA', 'PLANTA')),
        CONSTRAINT CK_EvTens_deteccion CHECK (origen_deteccion IN ('ALARMA_UV', 'BUS_DC_BAJO', 'BROWNOUT_NODO')),
        CONSTRAINT CK_EvTens_fin CHECK (fin IS NULL OR fin >= inicio)
    );
    CREATE INDEX IX_EvTens_inicio ON dbo.EventosTension (inicio) INCLUDE (alcance, caja_id);
    PRINT '++ Tabla EventosTension creada.';
END
GO

-- C3-11: causa y "resuelto" (la FK de causa_id a CausasParo la agrega V023)
IF COL_LENGTH('dbo.InterrupcionesEnergiaRed', 'causa_id') IS NULL
    ALTER TABLE dbo.InterrupcionesEnergiaRed ADD causa_id SMALLINT NULL;
GO
IF COL_LENGTH('dbo.InterrupcionesEnergiaRed', 'resuelto_por') IS NULL
    ALTER TABLE dbo.InterrupcionesEnergiaRed ADD resuelto_por UNIQUEIDENTIFIER NULL;
GO
IF COL_LENGTH('dbo.InterrupcionesEnergiaRed', 'resuelto_en') IS NULL
    ALTER TABLE dbo.InterrupcionesEnergiaRed ADD resuelto_en DATETIME2(0) NULL;
GO
IF COL_LENGTH('dbo.EventosTension', 'causa_id') IS NULL
    ALTER TABLE dbo.EventosTension ADD causa_id SMALLINT NULL;
GO
IF COL_LENGTH('dbo.EventosTension', 'resuelto_por') IS NULL
    ALTER TABLE dbo.EventosTension ADD resuelto_por UNIQUEIDENTIFIER NULL;
GO
IF COL_LENGTH('dbo.EventosTension', 'resuelto_en') IS NULL
    ALTER TABLE dbo.EventosTension ADD resuelto_en DATETIME2(0) NULL;
GO

-- Nada de esto se borra
IF OBJECT_ID('dbo.TR_Interr_no_borrar', 'TR') IS NULL
    EXEC ('CREATE TRIGGER dbo.TR_Interr_no_borrar ON dbo.InterrupcionesEnergiaRed INSTEAD OF DELETE AS
           BEGIN THROW 50400, N''El historial de interrupciones de energia y red no se borra.'', 1; END');
GO
IF OBJECT_ID('dbo.TR_EvTens_no_borrar', 'TR') IS NULL
    EXEC ('CREATE TRIGGER dbo.TR_EvTens_no_borrar ON dbo.EventosTension INSTEAD OF DELETE AS
           BEGIN THROW 50400, N''El historial de bajones de tension no se borra.'', 1; END');
GO

-- CortesEnergia (tabla de V013) -> CortesEnergia_V013; luego CortesEnergia es una vista
IF OBJECT_ID('dbo.CortesEnergia', 'U') IS NOT NULL AND OBJECT_ID('dbo.CortesEnergia_V013', 'U') IS NULL
BEGIN
    EXEC sp_rename 'dbo.CortesEnergia', 'CortesEnergia_V013';
    PRINT '++ CortesEnergia renombrada a CortesEnergia_V013.';
END
GO

-- Sus filas pasan a InterrupcionesEnergiaRed como PLANTA / ENERGIA_PLANTA
IF OBJECT_ID('dbo.CortesEnergia_V013', 'U') IS NOT NULL
BEGIN
    INSERT INTO dbo.InterrupcionesEnergiaRed
        (alcance, clase, planta_id, inicio, fin, nodos_afectados, tomas_en_marcha, nota, origen)
    SELECT 'PLANTA', 'ENERGIA_PLANTA', p.planta_id, c.inicio, c.fin,
           c.ceros_afectados, c.ceros_afectados, LEFT(c.ceros, 500), 'SISTEMA'
    FROM dbo.CortesEnergia_V013 c
    CROSS JOIN (SELECT TOP (1) planta_id FROM dbo.Plantas ORDER BY creado_en, codigo) p
    WHERE NOT EXISTS (SELECT 1 FROM dbo.InterrupcionesEnergiaRed i
                      WHERE i.alcance = 'PLANTA' AND i.planta_id = p.planta_id AND i.inicio = c.inicio);
    PRINT '++ Cortes de V013 copiados: ' + CAST(@@ROWCOUNT AS VARCHAR(10));
END
GO

IF OBJECT_ID('dbo.CortesEnergia', 'U') IS NULL
    EXEC (N'CREATE OR ALTER VIEW dbo.CortesEnergia AS
        SELECT CONVERT(UNIQUEIDENTIFIER, CAST(i.interrupcion_id AS BINARY(16))) AS corte_id,
               i.inicio,
               i.fin,
               i.duracion_min,
               CAST(i.tomas_en_marcha AS INT)  AS ceros_afectados,
               CAST(i.nota AS NVARCHAR(MAX))   AS ceros,
               i.inicio                        AS registrado_en
        FROM dbo.InterrupcionesEnergiaRed i
        WHERE i.clase = ''ENERGIA_PLANTA'';');
GO

IF OBJECT_ID('dbo.CortesEnergia', 'V') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_CortesVista_insert ON dbo.CortesEnergia INSTEAD OF INSERT AS
    BEGIN
        SET NOCOUNT ON;
        INSERT INTO dbo.InterrupcionesEnergiaRed
            (alcance, clase, planta_id, inicio, fin, nodos_afectados, tomas_en_marcha, nota, origen)
        SELECT ''PLANTA'', ''ENERGIA_PLANTA'', p.planta_id, i.inicio, i.fin,
               i.ceros_afectados, i.ceros_afectados, LEFT(i.ceros, 500), ''SISTEMA''
        FROM inserted i
        CROSS JOIN (SELECT TOP (1) planta_id FROM dbo.Plantas ORDER BY creado_en, codigo) p
        WHERE NOT EXISTS (SELECT 1 FROM dbo.InterrupcionesEnergiaRed x
                          WHERE x.alcance = ''PLANTA'' AND x.planta_id = p.planta_id AND x.inicio = i.inicio);
    END');
GO

IF OBJECT_ID('dbo.CortesEnergia', 'V') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_CortesVista_no_borrar ON dbo.CortesEnergia INSTEAD OF DELETE AS
    BEGIN THROW 50400, N''El historial de cortes de energia no se borra.'', 1; END');
GO

-- [S2] Acciones de auditoria de los procedimientos del grupo B
IF OBJECT_ID('dbo.AuditoriaAcciones', 'U') IS NOT NULL
    INSERT INTO dbo.AuditoriaAcciones (accion, categoria, area, origen)
    SELECT v.accion, v.categoria, v.area, v.origen
    FROM (VALUES
        ('INTERRUPCION_RESOLVER', 'ENERGIA', 'PLA', 'MANUAL')
    ) AS v (accion, categoria, area, origen)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.AuditoriaAcciones c WHERE c.accion = v.accion);
GO

PRINT '-- V022 lista (interrupciones de energia y red, bajones de tension).';
GO
