:on error exit
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO
-- ============================================================
-- V111__descargues_clima_y_calculo_glp.sql
-- Ejecutar en la base v2 (VERTEX_V2 / VERTEX_DEMO) con login administrador, despues de V110 y ANTES de los R__gas.*.sql:
--   sqlcmd -S localhost -C -d <BASE> -I -f 65001 -b -i V111__descargues_clima_y_calculo_glp.sql
-- QUE HACE (una sola transaccion): tablas gas.Descargues, gas.ClimaHoras, gas.AjustesCalculo y gas.CalculosTanque (vacias), y
--   planta.EstadosEquipo.descargue_id con su FK. Los permisos ya van por esquema (V109).
-- gas.AjustesCalculo.punto_partida: estado exacto del motor justo despues de esa lectura (JSON), para seguir sin rehacer el historial.
--   Factores y diferencias van en FLOAT: el calculo se retoma desde aqui y el redondeo lo desviaria.
-- Las horas de inicio y fin de un descargue no se repiten: salen de sus filas en planta.EstadosEquipo.
-- REVERSA: DROP PROCEDURE/VIEW de los R__gas.* nuevos; DROP INDEX IX_EstadosEquipo_descargue ON planta.EstadosEquipo;
--   ALTER TABLE planta.EstadosEquipo DROP CONSTRAINT FK_EstadosEquipo_descargue; ALTER TABLE planta.EstadosEquipo DROP COLUMN descargue_id;
--   DROP TABLE gas.CalculosTanque, gas.AjustesCalculo, gas.ClimaHoras, gas.Descargues;
--   DELETE sistema.MigracionesAplicadas WHERE version = N'V111';
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
BEGIN TRY

IF DB_NAME() NOT IN (N'VERTEX_V2', N'VERTEX_DEMO')
    THROW 50899, N'V111: solo se ejecuta en VERTEX_V2 o VERTEX_DEMO.', 1;
IF NOT EXISTS (SELECT 1 FROM sistema.MigracionesAplicadas WHERE version = N'V110')
    THROW 50899, N'V111: falta V110 en sistema.MigracionesAplicadas (aplicar antes V110).', 1;
IF OBJECT_ID(N'gas.Descargues') IS NOT NULL OR OBJECT_ID(N'gas.ClimaHoras') IS NOT NULL
   OR OBJECT_ID(N'gas.AjustesCalculo') IS NOT NULL OR OBJECT_ID(N'gas.CalculosTanque') IS NOT NULL
    THROW 50409, N'V111: alguna tabla ya existe; no se cambio nada.', 1;

BEGIN TRANSACTION;

CREATE TABLE gas.Descargues (
    descargue_id   INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_Descargues PRIMARY KEY,
    galones        DECIMAL(7, 1)    NULL CONSTRAINT CK_Descargues_galones CHECK (galones > 0 AND galones <= 20000),
    propano_pct    DECIMAL(4, 1)    NULL CONSTRAINT CK_Descargues_propano CHECK (propano_pct BETWEEN 0 AND 100),
    registrado_por UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_Descargues_usuario REFERENCES seguridad.Usuarios (usuario_id),
    registrado_en  DATETIME2(3)     NOT NULL CONSTRAINT DF_Descargues_registrado_en DEFAULT SYSUTCDATETIME(),
    clave          UNIQUEIDENTIFIER NOT NULL CONSTRAINT UQ_Descargues_clave UNIQUE,
    reemplaza_a    INT              NULL CONSTRAINT FK_Descargues_reemplaza REFERENCES gas.Descargues (descargue_id),
    anulada_en     DATETIME2(3)     NULL,
    anulada_por    UNIQUEIDENTIFIER NULL CONSTRAINT FK_Descargues_anulador REFERENCES seguridad.Usuarios (usuario_id),
    CONSTRAINT CK_Descargues_anulada CHECK ((anulada_en IS NULL AND anulada_por IS NULL) OR (anulada_en IS NOT NULL AND anulada_por IS NOT NULL)));
CREATE UNIQUE INDEX UX_Descargues_reemplaza ON gas.Descargues (reemplaza_a) WHERE reemplaza_a IS NOT NULL;

ALTER TABLE planta.EstadosEquipo ADD descargue_id INT NULL CONSTRAINT FK_EstadosEquipo_descargue REFERENCES gas.Descargues (descargue_id);
EXEC (N'CREATE INDEX IX_EstadosEquipo_descargue ON planta.EstadosEquipo (descargue_id) WHERE descargue_id IS NOT NULL;');

CREATE TABLE gas.ClimaHoras (
    instante    DATETIME2(0)  NOT NULL CONSTRAINT PK_ClimaHoras PRIMARY KEY,   -- UTC, hora en punto
    aire_c      DECIMAL(4, 1) NULL,
    rocio_c     DECIMAL(4, 1) NULL,
    viento_ms   DECIMAL(5, 2) NULL,
    sol_wm2     DECIMAL(6, 1) NULL,
    lluvia_mm   DECIMAL(5, 2) NULL,
    presion_hpa DECIMAL(6, 1) NULL,
    traido_en   DATETIME2(0)  NOT NULL CONSTRAINT DF_ClimaHoras_traido_en DEFAULT SYSUTCDATETIME(),
    CONSTRAINT CK_ClimaHoras_hora CHECK (DATEPART(MINUTE, instante) = 0 AND DATEPART(SECOND, instante) = 0));

CREATE TABLE gas.AjustesCalculo (
    ajuste_id      BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_AjustesCalculo PRIMARY KEY,
    instante       DATETIME2(0)   NOT NULL CONSTRAINT UQ_AjustesCalculo_instante UNIQUE,   -- la lectura asentada
    desde          DATETIME2(0)   NULL,
    factor_consumo FLOAT          NULL,
    factor_calor   FLOAT          NULL,
    var_consumo    FLOAT          NULL,
    var_cruzada    FLOAT          NULL,
    var_calor      FLOAT          NULL,
    dif_nivel      FLOAT          NULL,
    dif_psi        FLOAT          NULL,
    estado         VARCHAR(20)    NULL,
    motivo         NVARCHAR(400)  NULL,
    motor_version  VARCHAR(80)    NOT NULL,
    punto_partida  NVARCHAR(MAX)  NOT NULL CONSTRAINT CK_AjustesCalculo_punto_partida CHECK (ISJSON(punto_partida) = 1),
    calculado_en   DATETIME2(0)   NOT NULL CONSTRAINT DF_AjustesCalculo_calculado_en DEFAULT SYSUTCDATETIME());

CREATE TABLE gas.CalculosTanque (
    equipo_num     SMALLINT      NOT NULL CONSTRAINT FK_CalculosTanque_equipo REFERENCES planta.Equipos (equipo_num),
    instante       DATETIME2(0)  NOT NULL,
    nivel          DECIMAL(5, 2) NULL,
    nivel_bajo     DECIMAL(5, 2) NULL,
    nivel_alto     DECIMAL(5, 2) NULL,
    presion_psi    DECIMAL(5, 1) NULL,
    presion_baja   DECIMAL(5, 1) NULL,
    presion_alta   DECIMAL(5, 1) NULL,
    capa_psi       DECIMAL(5, 1) NULL,
    temperatura_c  DECIMAL(4, 1) NULL,
    mezcla_propano DECIMAL(4, 1) NULL,
    caudal_gal_h   DECIMAL(7, 1) NULL,
    ajuste_id      BIGINT        NULL CONSTRAINT FK_CalculosTanque_ajuste REFERENCES gas.AjustesCalculo (ajuste_id),
    CONSTRAINT PK_CalculosTanque PRIMARY KEY (equipo_num, instante));
CREATE INDEX IX_CalculosTanque_instante ON gas.CalculosTanque (instante);
CREATE INDEX IX_CalculosTanque_ajuste ON gas.CalculosTanque (ajuste_id);

INSERT INTO sistema.MigracionesAplicadas (version, description, checksum, execution_ms)
VALUES (N'V111', N'descargues_clima_y_calculo_glp', LOWER(CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', N'V111__descargues_clima_y_calculo_glp'), 2)), 0);

COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
