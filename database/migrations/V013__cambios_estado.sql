SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- V013__cambios_estado.sql
-- "Cambio de estado" por toma y cortes de energia (F04, punto 2).
--
--   dbo.CambiosEstado   un aviso por CERO y tipo:
--       SIN_DATOS    el CERO de la toma dejo de enviar (inversor y sonda) sin
--                    reemplazo y sin corte de energia -> prioridad ALTA.
--       SONDA        llega el inversor pero no la temperatura (sonda sin
--                    conectar o danada) -> prioridad ALTA.
--       REEMPLAZADO  otro CERO entro en su toma: queda retirado por SISTEMA,
--                    sin alerta (prioridad NORMAL, nace CERRADO).
--     estado PENDIENTE -> CLASIFICADO (el administrador elige el motivo) ->
--     CERRADO (el CERO volvio a enviar: lo cierra el SISTEMA).
--     clasificado_por / cerrado_por = SISTEMA o USUARIO, para automatizar
--     despues sin rehacer nada.
--   dbo.CortesEnergia   la planta entera callo (al menos 2 CEROS enviando
--                       antes) mas de CAMBIO_ESTADO_SIN_DATOS_MIN minutos.
--   ConfiguracionSistema:
--       CAMBIO_ESTADO_SIN_DATOS_MIN = 30   minutos sin datos (ajustable).
--       CORTES_REVISADO_HASTA              hasta donde se revisaron los cortes
--                                          (lo escribe el procedimiento).
--
-- Todas las horas en UTC. "Ahora" = la lectura mas reciente de toda la planta,
-- nunca el reloj del servidor.
-- Aditiva y re-ejecutable. NO toca tablas existentes.
-- Procedimientos: R__sp_vx_cambios_estado_detectar, R__sp_vx_cambios_estado_listar,
-- R__sp_vx_cambio_estado_clasificar.
-- Revertir: database/scripts/10_revertir_V013.sql
-- Aplica a: VERTEX_DEMO y VERTEX_REAL
-- ============================================================

SET NOCOUNT ON;
GO

IF OBJECT_ID('dbo.CambiosEstado', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.CambiosEstado (
        cambio_id        UNIQUEIDENTIFIER NOT NULL
            CONSTRAINT DF_CambEst_id DEFAULT NEWSEQUENTIALID()
            CONSTRAINT PK_CambiosEstado PRIMARY KEY,
        equipo_id        UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_CambEst_equipo FOREIGN KEY REFERENCES dbo.EquiposCero (equipo_id),
        toma_id          UNIQUEIDENTIFIER NULL     CONSTRAINT FK_CambEst_toma   FOREIGN KEY REFERENCES dbo.Tomas (toma_id),
        tipo             VARCHAR(12)   NOT NULL,
        detectado_en     DATETIME2(3)  NOT NULL,                 -- "ahora" de la planta al detectarlo (UTC)
        ultima_lectura   DATETIME2(3)  NULL,                     -- ultima lectura que si llego (UTC)
        prioridad        VARCHAR(6)    NOT NULL,
        estado           VARCHAR(12)   NOT NULL CONSTRAINT DF_CambEst_estado DEFAULT 'PENDIENTE',
        motivo           VARCHAR(15)   NULL,
        nota             NVARCHAR(500) NULL,
        detalle          NVARCHAR(300) NULL,                     -- texto del sistema (p. ej. "Reemplazado por CERO-001")
        clasificado_por  VARCHAR(8)    NULL,
        clasificado_usuario_id UNIQUEIDENTIFIER NULL,
        clasificado_en   DATETIME2(3)  NULL,
        cerrado_por      VARCHAR(8)    NULL,
        cerrado_en       DATETIME2(3)  NULL,
        historial_id     UNIQUEIDENTIFIER NULL,                  -- REEMPLAZADO: fila de TomaInversorHistorial que se cerro
        registrado_en    DATETIME2(3)  NOT NULL CONSTRAINT DF_CambEst_registrado DEFAULT SYSUTCDATETIME(),
        CONSTRAINT CK_CambEst_tipo      CHECK (tipo IN ('SIN_DATOS', 'SONDA', 'REEMPLAZADO')),
        CONSTRAINT CK_CambEst_prioridad CHECK (prioridad IN ('ALTA', 'NORMAL')),
        CONSTRAINT CK_CambEst_estado    CHECK (estado IN ('PENDIENTE', 'CLASIFICADO', 'CERRADO')),
        CONSTRAINT CK_CambEst_motivo    CHECK (motivo IS NULL OR motivo IN ('RETIRADO', 'SONDA_DANADA', 'MANTENIMIENTO', 'APAGADO', 'OTRO')),
        CONSTRAINT CK_CambEst_clasif    CHECK (clasificado_por IS NULL OR clasificado_por IN ('SISTEMA', 'USUARIO')),
        CONSTRAINT CK_CambEst_cierre    CHECK (cerrado_por IS NULL OR cerrado_por IN ('SISTEMA', 'USUARIO'))
    );
    -- Un solo aviso abierto por CERO y tipo
    CREATE UNIQUE INDEX UX_CambEst_abierto ON dbo.CambiosEstado (equipo_id, tipo) WHERE estado <> 'CERRADO';
    CREATE UNIQUE INDEX UX_CambEst_historial ON dbo.CambiosEstado (historial_id) WHERE historial_id IS NOT NULL;
    CREATE INDEX IX_CambEst_estado ON dbo.CambiosEstado (estado, detectado_en DESC);
    PRINT '++ Tabla CambiosEstado creada.';
END
GO

IF OBJECT_ID('dbo.CortesEnergia', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.CortesEnergia (
        corte_id        UNIQUEIDENTIFIER NOT NULL
            CONSTRAINT DF_Cortes_id DEFAULT NEWSEQUENTIALID()
            CONSTRAINT PK_CortesEnergia PRIMARY KEY,
        inicio          DATETIME2(3)  NOT NULL,                  -- ultima lectura de la planta antes del corte
        fin             DATETIME2(3)  NULL,                      -- primera lectura despues
        duracion_min    AS CAST(DATEDIFF(SECOND, inicio, fin) / 60.0 AS DECIMAL(10, 1)),
        ceros_afectados INT           NOT NULL,
        ceros           NVARCHAR(MAX) NULL,                      -- "CERO-012, CERO-013, ..."
        registrado_en   DATETIME2(3)  NOT NULL CONSTRAINT DF_Cortes_registrado DEFAULT SYSUTCDATETIME(),
        CONSTRAINT UQ_Cortes_inicio UNIQUE (inicio),
        CONSTRAINT CK_Cortes_fin    CHECK (fin IS NULL OR fin >= inicio)
    );
    PRINT '++ Tabla CortesEnergia creada.';
END
GO

-- Nada de esto se borra: queda como historial
IF OBJECT_ID('dbo.TR_CambEst_no_borrar', 'TR') IS NULL
    EXEC ('CREATE TRIGGER dbo.TR_CambEst_no_borrar ON dbo.CambiosEstado INSTEAD OF DELETE AS
           BEGIN THROW 50400, N''El historial de cambios de estado no se borra.'', 1; END');
GO
IF OBJECT_ID('dbo.TR_Cortes_no_borrar', 'TR') IS NULL
    EXEC ('CREATE TRIGGER dbo.TR_Cortes_no_borrar ON dbo.CortesEnergia INSTEAD OF DELETE AS
           BEGIN THROW 50400, N''El historial de cortes de energia no se borra.'', 1; END');
GO

-- Solo se inserta: si ya existe, se conserva el valor que haya puesto el usuario
IF NOT EXISTS (SELECT 1 FROM dbo.ConfiguracionSistema WHERE clave = 'CAMBIO_ESTADO_SIN_DATOS_MIN')
BEGIN
    INSERT INTO dbo.ConfiguracionSistema (clave, valor, descripcion, solo_lectura)
    VALUES ('CAMBIO_ESTADO_SIN_DATOS_MIN', N'30',
            N'Minutos sin datos de una toma para registrar "Cambio de estado" (y para un corte de energia de toda la planta).', 0);
    PRINT '++ ConfiguracionSistema.CAMBIO_ESTADO_SIN_DATOS_MIN = 30.';
END
GO
