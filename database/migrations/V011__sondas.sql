SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- V011__sondas.sql
-- Sondas de temperatura (DS18B20) y su asignacion a los CEROS, mas la
-- opcion de captura A/B (F04, Etapa 1).
--
--   dbo.Sondas               la sonda se identifica por su ROM (16 hex).
--                            Nunca se borra: solo pasa a estado 'baja'.
--   dbo.AsignacionSondaCero  sonda -> CERO con vigencia (desde / hasta;
--                            hasta NULL = asignacion abierta). Una sola
--                            abierta por sonda y una sola por CERO
--                            (indices unicos filtrados), asi las vigencias
--                            no se traslapan.
--   dbo.ConfiguracionSistema OPCION_CAPTURA = 'A' (opcion de captura vigente;
--                            su fecha de cambio es actualizado_en).
--
-- Procedimientos: R__sp_vx_actor_admin_verificar, R__sp_vx_sonda_*.sql y
-- R__sp_vx_opcion_captura_*.sql (se aplican despues de esta migracion).
--
-- Aditiva y re-ejecutable. NO toca tablas existentes.
-- Revertir: database/scripts/08_revertir_V011.sql
-- Aplica a: VERTEX_DEMO, VERTEX_REAL y VERTEX_ENSAYO
-- ============================================================

SET NOCOUNT ON;
GO

IF OBJECT_ID('dbo.Sondas', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Sondas (
        sonda_id    UNIQUEIDENTIFIER NOT NULL
            CONSTRAINT DF_Sondas_id DEFAULT NEWSEQUENTIALID()
            CONSTRAINT PK_Sondas PRIMARY KEY,
        rom         VARCHAR(16)   NOT NULL,                 -- ROM de la DS18B20, 16 hex en mayusculas
        alias       NVARCHAR(100) NULL,
        estado      VARCHAR(10)   NOT NULL CONSTRAINT DF_Sondas_estado DEFAULT 'activa',
        creada_en   DATETIME2(3)  NOT NULL CONSTRAINT DF_Sondas_creada DEFAULT SYSUTCDATETIME(),
        creada_por  UNIQUEIDENTIFIER NULL,
        baja_en     DATETIME2(3)  NULL,
        baja_motivo NVARCHAR(300) NULL,
        baja_por    UNIQUEIDENTIFIER NULL,
        CONSTRAINT UQ_Sondas_rom    UNIQUE (rom),
        CONSTRAINT CK_Sondas_rom    CHECK (LEN(rom) = 16 AND rom NOT LIKE '%[^0-9A-F]%'),
        CONSTRAINT CK_Sondas_estado CHECK (estado IN ('activa', 'baja')),
        CONSTRAINT CK_Sondas_baja   CHECK ((estado = 'baja' AND baja_en IS NOT NULL) OR (estado = 'activa' AND baja_en IS NULL))
    );
    PRINT '++ Tabla Sondas creada.';
END
GO

IF OBJECT_ID('dbo.AsignacionSondaCero', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.AsignacionSondaCero (
        asignacion_id UNIQUEIDENTIFIER NOT NULL
            CONSTRAINT DF_AsigSC_id DEFAULT NEWSEQUENTIALID()
            CONSTRAINT PK_AsigSC PRIMARY KEY,
        sonda_id   UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_AsigSC_sonda  FOREIGN KEY REFERENCES dbo.Sondas (sonda_id),
        equipo_id  UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_AsigSC_equipo FOREIGN KEY REFERENCES dbo.EquiposCero (equipo_id),
        desde      DATETIME2(3)  NOT NULL,
        hasta      DATETIME2(3)  NULL,                      -- NULL = asignacion abierta
        motivo     NVARCHAR(300) NOT NULL,
        usuario_id UNIQUEIDENTIFIER NULL,
        CONSTRAINT CK_AsigSC_vigencia CHECK (hasta IS NULL OR hasta >= desde)
    );
    CREATE UNIQUE INDEX UX_AsigSC_sonda_abierta ON dbo.AsignacionSondaCero (sonda_id)  WHERE hasta IS NULL;
    CREATE UNIQUE INDEX UX_AsigSC_cero_abierta  ON dbo.AsignacionSondaCero (equipo_id) WHERE hasta IS NULL;
    CREATE INDEX IX_AsigSC_sonda_desde  ON dbo.AsignacionSondaCero (sonda_id, desde);
    CREATE INDEX IX_AsigSC_equipo_desde ON dbo.AsignacionSondaCero (equipo_id, desde);
    PRINT '++ Tabla AsignacionSondaCero creada.';
END
GO

-- Una sonda (y su historial de asignaciones) nunca se borra: solo baja.
IF OBJECT_ID('dbo.TR_Sondas_no_borrar', 'TR') IS NULL
    EXEC ('CREATE TRIGGER dbo.TR_Sondas_no_borrar ON dbo.Sondas INSTEAD OF DELETE AS
           BEGIN THROW 50400, N''Una sonda no se borra: se da de baja.'', 1; END');
GO
IF OBJECT_ID('dbo.TR_AsigSC_no_borrar', 'TR') IS NULL
    EXEC ('CREATE TRIGGER dbo.TR_AsigSC_no_borrar ON dbo.AsignacionSondaCero INSTEAD OF DELETE AS
           BEGIN THROW 50400, N''El historial de asignaciones de sondas no se borra.'', 1; END');
GO

-- Solo se inserta: si ya existe, se conserva el valor que haya puesto el usuario
IF NOT EXISTS (SELECT 1 FROM dbo.ConfiguracionSistema WHERE clave = 'OPCION_CAPTURA')
BEGIN
    INSERT INTO dbo.ConfiguracionSistema (clave, valor, descripcion, solo_lectura)
    VALUES ('OPCION_CAPTURA', N'A',
            N'Opcion de captura vigente: A (dispositivo por CERO) o B (nodo por caja de inversores). Se cambia con sp_vx_opcion_captura_cambiar.', 0);
    PRINT '++ ConfiguracionSistema.OPCION_CAPTURA = A.';
END
GO
