SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- V012__cajas_nodos_tomas.sql
-- Cajas de inversores, nodos (ESP32), tomas, inversores y perfiles de
-- registros (F04, Etapa 2). Solo se usa con la Opcion B de captura.
--
--   dbo.CajasInversores        60 cajas fijas (6 lineas x 10 posiciones). El codigo
--                              se genera solo (L2-C04). activa = 0 por defecto.
--   dbo.Nodos                  el ESP32: huella unica (MAC), nombre, fecha de
--                              instalacion, intervalo de envio (5 min), version del
--                              programa (la informa el ESP32) y enlace opcional a
--                              dbo.Dispositivos (D3: el ESP32 pertenece a la caja;
--                              Dispositivos.equipo_id ya admite NULL desde V010).
--   dbo.AsignacionNodoCaja     nodo -> caja con vigencia. Una abierta por nodo y una
--                              por caja (indices unicos filtrados).
--   dbo.Tomas                  tomas de cada caja (2 por defecto, editables).
--                              Quitar una toma la marca activa = 0 (no se borra).
--   dbo.PerfilesRegistros      perfil por modelo de inversor (+ dbo.PerfilRegistroVariables
--                              con las variables que envia). Perfil inicial GA500.
--   dbo.Inversores             modelo, serie (unica) y perfil.
--   dbo.TomaInversorHistorial  toma -> inversor (+ CERO que mueve) con vigencia.
--   dbo.TomaPresencia          si la toma tiene algo conectado (estado actual).
--
-- Sin datos de ejemplo: solo las 60 cajas (apagadas), sus 2 tomas y el perfil GA500.
-- La semilla de prueba esta en database/seeds/04_prueba_cajas_ensayo.sql.
-- Aditiva y re-ejecutable. NO toca tablas existentes.
-- Requiere V010 (Dispositivos) y V011 (los procedimientos usan sp_vx_actor_admin_verificar).
-- Revertir: database/scripts/09_revertir_V012.sql
-- Aplica a: VERTEX_DEMO, VERTEX_REAL y VERTEX_ENSAYO
-- ============================================================

SET NOCOUNT ON;
GO

IF OBJECT_ID('dbo.CajasInversores', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.CajasInversores (
        caja_id        UNIQUEIDENTIFIER NOT NULL
            CONSTRAINT DF_Cajas_id DEFAULT NEWSEQUENTIALID()
            CONSTRAINT PK_Cajas PRIMARY KEY,
        linea          TINYINT       NOT NULL,                  -- 1..6 (linea de la planta)
        posicion       TINYINT       NOT NULL,                  -- 1..10
        codigo         AS CAST('L' + CAST(linea AS VARCHAR(2)) + '-C' + RIGHT('0' + CAST(posicion AS VARCHAR(2)), 2) AS VARCHAR(8)) PERSISTED NOT NULL,
        activa         BIT           NOT NULL CONSTRAINT DF_Cajas_activa DEFAULT 0,
        ubicacion      NVARCHAR(200) NULL,
        observaciones  NVARCHAR(500) NULL,
        creada_en      DATETIME2(3)  NOT NULL CONSTRAINT DF_Cajas_creada DEFAULT SYSUTCDATETIME(),
        activada_en    DATETIME2(3)  NULL,
        actualizada_en DATETIME2(3)  NOT NULL CONSTRAINT DF_Cajas_actualizada DEFAULT SYSUTCDATETIME(),
        CONSTRAINT UQ_Cajas_linea_posicion UNIQUE (linea, posicion),
        CONSTRAINT UQ_Cajas_codigo         UNIQUE (codigo),
        CONSTRAINT CK_Cajas_linea          CHECK (linea BETWEEN 1 AND 6),
        CONSTRAINT CK_Cajas_posicion       CHECK (posicion BETWEEN 1 AND 10)
    );
    PRINT '++ Tabla CajasInversores creada.';
END
GO

IF OBJECT_ID('dbo.Nodos', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Nodos (
        nodo_id             UNIQUEIDENTIFIER NOT NULL
            CONSTRAINT DF_Nodos_id DEFAULT NEWSEQUENTIALID()
            CONSTRAINT PK_Nodos PRIMARY KEY,
        mac                 VARCHAR(12)   NOT NULL,             -- 12 hex en mayusculas, sin separadores
        nombre              NVARCHAR(100) NOT NULL,
        fecha_instalacion   DATE          NULL,
        intervalo_envio_min INT           NOT NULL CONSTRAINT DF_Nodos_intervalo DEFAULT 5,
        firmware_version    VARCHAR(40)   NULL,                 -- la informa el ESP32
        dispositivo_id      UNIQUEIDENTIFIER NULL CONSTRAINT FK_Nodos_disp FOREIGN KEY REFERENCES dbo.Dispositivos (dispositivo_id),
        creado_en           DATETIME2(3)  NOT NULL CONSTRAINT DF_Nodos_creado DEFAULT SYSUTCDATETIME(),
        actualizado_en      DATETIME2(3)  NOT NULL CONSTRAINT DF_Nodos_actualizado DEFAULT SYSUTCDATETIME(),
        CONSTRAINT UQ_Nodos_mac        UNIQUE (mac),
        CONSTRAINT CK_Nodos_mac        CHECK (LEN(mac) = 12 AND mac NOT LIKE '%[^0-9A-F]%'),
        CONSTRAINT CK_Nodos_intervalo  CHECK (intervalo_envio_min BETWEEN 1 AND 1440)
    );
    PRINT '++ Tabla Nodos creada.';
END
GO

IF OBJECT_ID('dbo.AsignacionNodoCaja', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.AsignacionNodoCaja (
        asignacion_id UNIQUEIDENTIFIER NOT NULL
            CONSTRAINT DF_AsigNC_id DEFAULT NEWSEQUENTIALID()
            CONSTRAINT PK_AsigNC PRIMARY KEY,
        nodo_id    UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_AsigNC_nodo FOREIGN KEY REFERENCES dbo.Nodos (nodo_id),
        caja_id    UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_AsigNC_caja FOREIGN KEY REFERENCES dbo.CajasInversores (caja_id),
        desde      DATETIME2(3)  NOT NULL,
        hasta      DATETIME2(3)  NULL,                          -- NULL = asignacion abierta
        motivo     NVARCHAR(300) NOT NULL,
        usuario_id UNIQUEIDENTIFIER NULL,
        CONSTRAINT CK_AsigNC_vigencia CHECK (hasta IS NULL OR hasta >= desde)
    );
    CREATE UNIQUE INDEX UX_AsigNC_nodo_abierta ON dbo.AsignacionNodoCaja (nodo_id) WHERE hasta IS NULL;
    CREATE UNIQUE INDEX UX_AsigNC_caja_abierta ON dbo.AsignacionNodoCaja (caja_id) WHERE hasta IS NULL;
    CREATE INDEX IX_AsigNC_nodo_desde ON dbo.AsignacionNodoCaja (nodo_id, desde);
    CREATE INDEX IX_AsigNC_caja_desde ON dbo.AsignacionNodoCaja (caja_id, desde);
    PRINT '++ Tabla AsignacionNodoCaja creada.';
END
GO

IF OBJECT_ID('dbo.Tomas', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Tomas (
        toma_id   UNIQUEIDENTIFIER NOT NULL
            CONSTRAINT DF_Tomas_id DEFAULT NEWSEQUENTIALID()
            CONSTRAINT PK_Tomas PRIMARY KEY,
        caja_id   UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_Tomas_caja FOREIGN KEY REFERENCES dbo.CajasInversores (caja_id),
        numero    TINYINT      NOT NULL,
        activa    BIT          NOT NULL CONSTRAINT DF_Tomas_activa DEFAULT 1,   -- quitar una toma = activa 0
        creada_en DATETIME2(3) NOT NULL CONSTRAINT DF_Tomas_creada DEFAULT SYSUTCDATETIME(),
        CONSTRAINT UQ_Tomas_caja_numero UNIQUE (caja_id, numero),
        CONSTRAINT CK_Tomas_numero      CHECK (numero BETWEEN 1 AND 8)
    );
    PRINT '++ Tabla Tomas creada.';
END
GO

IF OBJECT_ID('dbo.PerfilesRegistros', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.PerfilesRegistros (
        perfil_id       UNIQUEIDENTIFIER NOT NULL
            CONSTRAINT DF_PerfReg_id DEFAULT NEWSEQUENTIALID()
            CONSTRAINT PK_PerfReg PRIMARY KEY,
        codigo          VARCHAR(30)   NOT NULL,
        modelo_inversor NVARCHAR(100) NOT NULL,
        descripcion     NVARCHAR(300) NULL,
        creado_en       DATETIME2(3)  NOT NULL CONSTRAINT DF_PerfReg_creado DEFAULT SYSUTCDATETIME(),
        CONSTRAINT UQ_PerfReg_codigo UNIQUE (codigo)
    );
    PRINT '++ Tabla PerfilesRegistros creada.';
END
GO

IF OBJECT_ID('dbo.PerfilRegistroVariables', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.PerfilRegistroVariables (
        perfil_id   UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_PerfRegVar_perfil FOREIGN KEY REFERENCES dbo.PerfilesRegistros (perfil_id),
        variable_id UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_PerfRegVar_var    FOREIGN KEY REFERENCES dbo.Variables (variable_id),
        CONSTRAINT PK_PerfRegVar PRIMARY KEY (perfil_id, variable_id)
    );
    PRINT '++ Tabla PerfilRegistroVariables creada.';
END
GO

IF OBJECT_ID('dbo.Inversores', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Inversores (
        inversor_id UNIQUEIDENTIFIER NOT NULL
            CONSTRAINT DF_Inv_id DEFAULT NEWSEQUENTIALID()
            CONSTRAINT PK_Inversores PRIMARY KEY,
        modelo      NVARCHAR(100) NOT NULL,
        serie       VARCHAR(50)   NOT NULL,
        perfil_id   UNIQUEIDENTIFIER NULL CONSTRAINT FK_Inv_perfil FOREIGN KEY REFERENCES dbo.PerfilesRegistros (perfil_id),
        creado_en   DATETIME2(3)  NOT NULL CONSTRAINT DF_Inv_creado DEFAULT SYSUTCDATETIME(),
        CONSTRAINT UQ_Inversores_serie UNIQUE (serie)
    );
    PRINT '++ Tabla Inversores creada.';
END
GO

IF OBJECT_ID('dbo.TomaInversorHistorial', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.TomaInversorHistorial (
        historial_id UNIQUEIDENTIFIER NOT NULL
            CONSTRAINT DF_TomaInv_id DEFAULT NEWSEQUENTIALID()
            CONSTRAINT PK_TomaInv PRIMARY KEY,
        toma_id     UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_TomaInv_toma     FOREIGN KEY REFERENCES dbo.Tomas (toma_id),
        inversor_id UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_TomaInv_inversor FOREIGN KEY REFERENCES dbo.Inversores (inversor_id),
        equipo_id   UNIQUEIDENTIFIER NULL     CONSTRAINT FK_TomaInv_equipo   FOREIGN KEY REFERENCES dbo.EquiposCero (equipo_id),
        desde       DATETIME2(3)  NOT NULL,
        hasta       DATETIME2(3)  NULL,                         -- NULL = vigente
        motivo      NVARCHAR(300) NOT NULL,
        usuario_id  UNIQUEIDENTIFIER NULL,
        CONSTRAINT CK_TomaInv_vigencia CHECK (hasta IS NULL OR hasta >= desde)
    );
    CREATE UNIQUE INDEX UX_TomaInv_toma_abierta     ON dbo.TomaInversorHistorial (toma_id)     WHERE hasta IS NULL;
    CREATE UNIQUE INDEX UX_TomaInv_inversor_abierto ON dbo.TomaInversorHistorial (inversor_id) WHERE hasta IS NULL;
    CREATE UNIQUE INDEX UX_TomaInv_cero_abierto     ON dbo.TomaInversorHistorial (equipo_id)   WHERE hasta IS NULL AND equipo_id IS NOT NULL;
    CREATE INDEX IX_TomaInv_toma_desde ON dbo.TomaInversorHistorial (toma_id, desde);
    PRINT '++ Tabla TomaInversorHistorial creada.';
END
GO

IF OBJECT_ID('dbo.TomaPresencia', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.TomaPresencia (
        toma_id        UNIQUEIDENTIFIER NOT NULL CONSTRAINT PK_TomaPresencia PRIMARY KEY
            CONSTRAINT FK_TomaPres_toma FOREIGN KEY REFERENCES dbo.Tomas (toma_id),
        conectada      BIT          NOT NULL CONSTRAINT DF_TomaPres_conectada DEFAULT 0,
        actualizada_en DATETIME2(3) NOT NULL CONSTRAINT DF_TomaPres_act DEFAULT SYSUTCDATETIME(),
        origen         VARCHAR(20)  NOT NULL CONSTRAINT DF_TomaPres_origen DEFAULT 'CONSOLA',   -- CONSOLA o NODO
        CONSTRAINT CK_TomaPres_origen CHECK (origen IN ('CONSOLA', 'NODO'))
    );
    PRINT '++ Tabla TomaPresencia creada.';
END
GO

-- Nada de esto se borra: las cajas se apagan, los nodos se retiran y las tomas se quitan (activa = 0).
IF OBJECT_ID('dbo.TR_Cajas_no_borrar', 'TR') IS NULL
    EXEC ('CREATE TRIGGER dbo.TR_Cajas_no_borrar ON dbo.CajasInversores INSTEAD OF DELETE AS
           BEGIN THROW 50400, N''Una caja no se borra: se apaga.'', 1; END');
GO
IF OBJECT_ID('dbo.TR_Nodos_no_borrar', 'TR') IS NULL
    EXEC ('CREATE TRIGGER dbo.TR_Nodos_no_borrar ON dbo.Nodos INSTEAD OF DELETE AS
           BEGIN THROW 50400, N''Un nodo no se borra: se retira de su caja.'', 1; END');
GO
IF OBJECT_ID('dbo.TR_AsigNC_no_borrar', 'TR') IS NULL
    EXEC ('CREATE TRIGGER dbo.TR_AsigNC_no_borrar ON dbo.AsignacionNodoCaja INSTEAD OF DELETE AS
           BEGIN THROW 50400, N''El historial de nodos por caja no se borra.'', 1; END');
GO
IF OBJECT_ID('dbo.TR_Inversores_no_borrar', 'TR') IS NULL
    EXEC ('CREATE TRIGGER dbo.TR_Inversores_no_borrar ON dbo.Inversores INSTEAD OF DELETE AS
           BEGIN THROW 50400, N''Un inversor no se borra.'', 1; END');
GO
IF OBJECT_ID('dbo.TR_TomaInv_no_borrar', 'TR') IS NULL
    EXEC ('CREATE TRIGGER dbo.TR_TomaInv_no_borrar ON dbo.TomaInversorHistorial INSTEAD OF DELETE AS
           BEGIN THROW 50400, N''El historial de inversores por toma no se borra.'', 1; END');
GO

-- Perfil inicial GA500: las variables que hoy existen en el catalogo
-- (las 14 variables nuevas del GA500 se agregan en la Etapa 7).
IF NOT EXISTS (SELECT 1 FROM dbo.PerfilesRegistros WHERE codigo = 'GA500')
BEGIN
    INSERT INTO dbo.PerfilesRegistros (codigo, modelo_inversor, descripcion)
    VALUES ('GA500', N'GA500', N'Inversor Yaskawa GA500: variables actuales del catalogo (las 14 nuevas llegan en la Etapa 7).');
    PRINT '++ Perfil GA500 creado.';
END
GO
INSERT INTO dbo.PerfilRegistroVariables (perfil_id, variable_id)
SELECT p.perfil_id, v.variable_id
FROM dbo.PerfilesRegistros p
JOIN dbo.Variables v ON v.codigo IN ('CORRIENTE_MOTOR', 'RPM_MOTOR', 'TEMPERATURA_MOT', 'VOLTAJE_MOTOR',
                                     'VIBRACION_MOT', 'FRECUENCIA_RED', 'POTENCIA_MOT', 'ESTADO_MOTOR')
WHERE p.codigo = 'GA500'
  AND NOT EXISTS (SELECT 1 FROM dbo.PerfilRegistroVariables x WHERE x.perfil_id = p.perfil_id AND x.variable_id = v.variable_id);
GO

-- 60 cajas fijas, apagadas
INSERT INTO dbo.CajasInversores (linea, posicion)
SELECT l.n, p.n
FROM (VALUES (1),(2),(3),(4),(5),(6)) l(n)
CROSS JOIN (VALUES (1),(2),(3),(4),(5),(6),(7),(8),(9),(10)) p(n)
WHERE NOT EXISTS (SELECT 1 FROM dbo.CajasInversores c WHERE c.linea = l.n AND c.posicion = p.n);
GO

-- 2 tomas por caja (solo a cajas que aun no tienen ninguna: no recrea las quitadas) y su fila de presencia
INSERT INTO dbo.Tomas (caja_id, numero)
SELECT c.caja_id, t.n
FROM dbo.CajasInversores c
CROSS JOIN (VALUES (1),(2)) t(n)
WHERE NOT EXISTS (SELECT 1 FROM dbo.Tomas x WHERE x.caja_id = c.caja_id);
GO
INSERT INTO dbo.TomaPresencia (toma_id)
SELECT t.toma_id FROM dbo.Tomas t
WHERE NOT EXISTS (SELECT 1 FROM dbo.TomaPresencia p WHERE p.toma_id = t.toma_id);
GO
