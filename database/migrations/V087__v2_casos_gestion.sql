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
-- V087__v2_casos_gestion.sql   (esquema v2)
-- Aplicada en VERTEX_V2 local el 16/12/2026. Ejecutar solo en VERTEX_V2 con un login con permisos de administracion (-E):
--   sqlcmd -S localhost -E -C -d VERTEX_V2 -I -f 65001 -i V087__v2_casos_gestion.sql
-- (V086 esta reservado; no se usa aqui.)
-- PROPOSITO: tabla v2.CasosGestion = la gestion que el usuario hace sobre cada caso de la pestana Bandeja (cerrar, descartar,
--   corregir, asignar CERO a un caso sin equipo, pasar a revision). Una fila por caso, identificado por origen + clave (el id de la Bandeja «PREFIJO:clave»):
--   EV = v2.Eventos.evento_id, PA = v2.Paros.paro_id, CE y AV = v2.CambiosEstado.cambio_num.
--   NUNCA modifica v2.Eventos: los datos medidos no se tocan; el estado del caso vive aqui. La escribe dbo.sp_vx_caso_gestionar_v2.
-- estado: PENDIENTE (solo con CERO asignado), REVISION (orden de mantenimiento creada; sigue pendiente), CERRADO (exige causa), DESCARTADO (exige nota de 10+).
-- Sin FK a Eventos/Paros/CambiosEstado: la clave apunta a tres tablas segun el prefijo (la validacion la hace el procedimiento).
-- Permisos: GRANT SELECT al usuario de la app (app_demo_user) si existe en la base; la escritura va por el procedimiento (cadena de propiedad dbo -> v2).
-- Re-ejecutable: si la tabla ya existe, no la toca.
-- REVERSA: DROP TABLE v2.CasosGestion;   (los permisos caen con la tabla)
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'V087: solo se ejecuta en VERTEX_V2.', 16, 1);
    SET NOEXEC ON;
END;
GO

IF OBJECT_ID(N'v2.Usuarios') IS NULL OR OBJECT_ID(N'v2.CausasParo') IS NULL OR OBJECT_ID(N'v2.Equipos') IS NULL OR OBJECT_ID(N'v2.Intervenciones') IS NULL
BEGIN
    RAISERROR(N'V087: faltan v2.Usuarios, v2.CausasParo, v2.Equipos o v2.Intervenciones. No se hace nada.', 16, 1);
    SET NOEXEC ON;
END;
GO

BEGIN TRANSACTION;

IF OBJECT_ID(N'v2.CasosGestion') IS NULL
BEGIN
    CREATE TABLE v2.CasosGestion (
        origen              char(2)       NOT NULL,
        clave               bigint        NOT NULL,
        estado              varchar(10)   NOT NULL CONSTRAINT DF_v2_CasosGest_estado DEFAULT ('PENDIENTE'),
        causa_id            smallint      NULL CONSTRAINT FK_v2_CasosGest_causa REFERENCES v2.CausasParo (causa_id),
        nota                nvarchar(500) NULL,
        equipo_num_asignado   smallint      NULL CONSTRAINT FK_v2_CasosGest_equipo REFERENCES v2.Equipos (equipo_num),
        intervencion_num    int           NULL CONSTRAINT FK_v2_CasosGest_interv REFERENCES v2.Intervenciones (intervencion_num),
        usuario_id          uniqueidentifier NOT NULL CONSTRAINT FK_v2_CasosGest_usuario REFERENCES v2.Usuarios (usuario_id),
        gestionado_en       datetime2(3)  NOT NULL CONSTRAINT DF_v2_CasosGest_en DEFAULT (SYSUTCDATETIME()),
        CONSTRAINT PK_v2_CasosGestion PRIMARY KEY CLUSTERED (origen, clave),
        CONSTRAINT CK_v2_CasosGest_origen  CHECK (origen IN ('EV', 'PA', 'CE', 'AV')),
        CONSTRAINT CK_v2_CasosGest_clave   CHECK (clave > 0),
        CONSTRAINT CK_v2_CasosGest_estado  CHECK (estado IN ('PENDIENTE', 'REVISION', 'CERRADO', 'DESCARTADO')),
        CONSTRAINT CK_v2_CasosGest_cerrado CHECK (estado <> 'CERRADO' OR causa_id IS NOT NULL),
        CONSTRAINT CK_v2_CasosGest_descart CHECK (estado <> 'DESCARTADO' OR (nota IS NOT NULL AND LEN(LTRIM(RTRIM(nota))) >= 10))
    );
    CREATE INDEX IX_v2_CasosGest_estado ON v2.CasosGestion (estado, gestionado_en);
    CREATE INDEX IX_v2_CasosGest_interv ON v2.CasosGestion (intervencion_num) WHERE intervencion_num IS NOT NULL;
END;

COMMIT TRANSACTION;
GO

IF OBJECT_ID(N'v2.CasosGestion') IS NOT NULL AND EXISTS (SELECT 1 FROM sys.database_principals WHERE name = N'app_demo_user')
    GRANT SELECT ON OBJECT::v2.CasosGestion TO app_demo_user;
GO

SELECT name AS tabla, create_date FROM sys.tables WHERE object_id = OBJECT_ID(N'v2.CasosGestion');
GO
SET NOEXEC OFF;
GO
