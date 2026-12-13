SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- V049__v2_esquema_y_mapa_llaves.sql   (F07, esquema saneado de 66 tablas)
-- ESCRITA, SIN EJECUTAR. Se ejecuta SOLO en VERTEX_V2:
--   sqlcmd -S localhost -E -d VERTEX_V2 -I -i V049__v2_esquema_y_mapa_llaves.sql
--
-- PROPOSITO
--   Crea el esquema SQL v2 (las tablas nuevas conviven con las viejas de dbo, que NO se tocan; al final del
--   proyecto se pasan a dbo) y la tabla v2.MapaLlaves, PERMANENTE: traduce cada llave vieja (guid o numero de
--   tabla absorbida) a la llave corta nueva. La usan los archivos mensuales sellados (para restaurar sin romper
--   su huella) y la lectura de Auditoria.entidad_id vieja.
-- MAPEO
--   entidad (varchar 40, p. ej. 'Planta','Seccion','Sistema','Caja','Nodo','Dispositivo','Toma','Inversor')
--   + guid_viejo (NULL si la llave vieja ya era numerica y se conserva) -> num_nuevo; tabla_vieja = nombre de la
--   tabla de dbo de donde viene; codigo = codigo legible o dato de apoyo (p. ej. 'toma_num=17').
--   PK (entidad, num_nuevo); UNIQUE filtrado (entidad, guid_viejo) WHERE guid_viejo IS NOT NULL.
-- IDEMPOTENTE: IF OBJECT_ID(...) IS NULL. UNA transaccion con TRY/CATCH. Sin ONLINE=ON. No toca schema_migrations
--   (igual que V045-V048).
-- REVERSA (solo si v2 queda sin otras tablas): DROP TABLE v2.MapaLlaves; DROP SCHEMA v2;
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'V049: solo se ejecuta en VERTEX_V2 (se detiene).', 16, 1);
    SET NOEXEC ON;
END
GO

BEGIN TRY
    BEGIN TRANSACTION;

    IF SCHEMA_ID(N'v2') IS NULL
        EXEC (N'CREATE SCHEMA v2 AUTHORIZATION dbo');

    IF OBJECT_ID(N'v2.MapaLlaves', N'U') IS NULL
    BEGIN
        CREATE TABLE v2.MapaLlaves (
            entidad     varchar(40)   NOT NULL,
            guid_viejo  uniqueidentifier NULL,
            num_nuevo   int           NOT NULL,
            tabla_vieja sysname       NOT NULL,
            codigo      nvarchar(60)  NULL,
            creado_en   datetime2(0)  NOT NULL CONSTRAINT DF_v2_MapaLlaves_creado DEFAULT SYSUTCDATETIME(),
            CONSTRAINT PK_v2_MapaLlaves PRIMARY KEY (entidad, num_nuevo)
        );
        CREATE UNIQUE INDEX UX_v2_MapaLlaves_guid ON v2.MapaLlaves (entidad, guid_viejo)
            WHERE guid_viejo IS NOT NULL;
    END

    COMMIT TRANSACTION;
    PRINT N'V049 terminada: esquema v2 y v2.MapaLlaves listos.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH
GO
SET NOEXEC OFF;
GO
