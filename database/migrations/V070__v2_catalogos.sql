SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO
-- ============================================================
-- V070__v2_catalogos.sql   (F07, esquema nuevo, grupo Seguridad y Configuracion 1/5: v2.Catalogos)
-- ESCRITA, SIN APLICAR. Ejecutar solo en VERTEX_V2:
--   sqlcmd -S localhost -E -d VERTEX_V2 -I -i V070__v2_catalogos.sql
-- Requiere V049 (v2.MapaLlaves). Va PRIMERA del grupo porque v2.Usuarios (V071) tiene FK a v2.Catalogos.
-- NO borra ni altera nada de dbo.
--
-- ORDEN DEL GRUPO (distinto del orden del encargo por las FK): V070 Catalogos -> V071 Usuarios/Roles/UsuarioRoles -> V072 Parametros
--   -> V073 Permisos -> V074 Auditoria + Umbrales + CodigosFalla.
--
-- MAPEO VIEJA -> NUEVA
--   CatalogosValores (44) -> v2.Catalogos  catalogo_id = valor_id VIEJO CONSERVADO (IDENTITY con IDENTITY_INSERT)
--   AuditoriaAcciones (112) -> v2.Catalogos catalogo = 'AUDITORIA_ACCION', codigo = nombre = accion, + categoria/area/origen
--   dbo.Permisos (10, el catalogo de acciones) -> v2.Catalogos catalogo = 'PERMISO_ACCION', codigo, nombre = descripcion,
--                                                 categoria = dominio (los permisos otorgados van a v2.Permisos en V073)
--   + 1 accion nueva de auditoria 'PERMISO_GUARDAR' (copia categoria/area/origen de PERMISOS_PESTANA_GUARDAR) que usa
--     sp_vx_permiso_guardar_v2.   Total esperado: 44 + 112 + 10 + 1 = 167.
--   MapaLlaves entidad 'Catalogo' (num_nuevo = catalogo_id; tabla_vieja = tabla de origen; guid_viejo = permiso_id en Permisos).
-- Constraints: UNIQUE (catalogo, codigo); CHECK area/origen; las acciones de auditoria exigen categoria y origen.
--
-- IDEMPOTENTE: si v2.Catalogos ya existe solo verifica conteos. Transaccion con TRY/CATCH. No inserta en schema_migrations.
--
-- REVERSA:
--   DROP TABLE v2.Catalogos;   (solo si V071..V074 no estan aplicadas: tienen FK a ella)
--   DELETE v2.MapaLlaves WHERE entidad = N'Catalogo';
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

DECLARE @bd sysname = DB_NAME();
IF @bd <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'V070: solo se ejecuta en VERTEX_V2 (base actual: %s).', 16, 1, @bd);
    SET NOEXEC ON;
END;
GO

CREATE TABLE #det (det nvarchar(400) NULL);
GO

-- Ayudante: si #det trae filas, THROW con cuenta y las primeras 8 (el llamador hace DELETE #det antes de llenarla).
CREATE PROCEDURE #vx070_chk @cod int, @etq nvarchar(200)
AS
BEGIN
    -- Solo variables: base Latin1_General_CI_AS y tempdb Modern_Spanish_CI_AS; mezclar literales y variables da "collation conflict".
    SET NOCOUNT ON;
    DECLARE @n int = (SELECT COUNT(*) FROM #det), @m nvarchar(max) = N'', @sep nvarchar(5) = N'; ', @pre nvarchar(10) = N'V070 ',
            @dos nvarchar(5) = N': ', @fil nvarchar(20) = N' fila(s): ', @d nvarchar(400);
    IF @n > 0
    BEGIN
        DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT TOP (8) det FROM #det ORDER BY det;
        OPEN c; FETCH NEXT FROM c INTO @d;
        WHILE @@FETCH_STATUS = 0 BEGIN SET @m = CONCAT(@m, @d, @sep); FETCH NEXT FROM c INTO @d; END;
        CLOSE c; DEALLOCATE c;
        SET @m = LEFT(CONCAT(@pre, @etq, @dos, @n, @fil, @m), 2040);
        THROW @cod, @m, 1;
    END;
END;
GO

DECLARE @ya bit, @msg nvarchar(2000);

BEGIN TRY
    IF OBJECT_ID(N'v2.MapaLlaves', N'U') IS NULL
        THROW 51700, N'V070: falta V049 (v2.MapaLlaves no existe).', 1;

    DELETE #det;
    INSERT #det
    SELECT n FROM (VALUES (N'CatalogosValores'), (N'AuditoriaAcciones'), (N'Permisos')) t(n) WHERE OBJECT_ID(N'dbo.' + n, N'U') IS NULL;
    EXEC #vx070_chk 51701, N'faltan tablas viejas en dbo';

    SET @ya = CASE WHEN OBJECT_ID(N'v2.Catalogos', N'U') IS NOT NULL THEN 1 ELSE 0 END;

    BEGIN TRAN;

    IF @ya = 0
    BEGIN
        DELETE #det;
        INSERT #det SELECT CONCAT(N'catalogo ', c.catalogo, N' / ', c.codigo) FROM dbo.CatalogosValores c
        WHERE c.catalogo IN ('AUDITORIA_ACCION', 'PERMISO_ACCION');
        EXEC #vx070_chk 51702, N'CatalogosValores ya usa un nombre de catalogo reservado';

        DELETE #det;
        INSERT #det SELECT N'PERMISOS_PESTANA_GUARDAR' WHERE NOT EXISTS (SELECT 1 FROM dbo.AuditoriaAcciones WHERE accion = 'PERMISOS_PESTANA_GUARDAR');
        EXEC #vx070_chk 51703, N'falta la accion modelo PERMISOS_PESTANA_GUARDAR en AuditoriaAcciones';

        CREATE TABLE v2.Catalogos (
            catalogo_id smallint      IDENTITY(1,1) NOT NULL CONSTRAINT PK_v2_Catalogos PRIMARY KEY,
            catalogo    varchar(30)   NOT NULL,
            codigo      varchar(80)   NOT NULL,
            nombre      nvarchar(600) NOT NULL,
            orden       smallint      NOT NULL CONSTRAINT DF_v2_Catalogos_orden DEFAULT 0,
            activo      bit           NOT NULL CONSTRAINT DF_v2_Catalogos_activo DEFAULT 1,
            categoria   varchar(30)   NULL,
            area        char(3)       NULL,
            origen      varchar(10)   NULL
        );
        ALTER TABLE v2.Catalogos ADD CONSTRAINT UQ_v2_Catalogos UNIQUE (catalogo, codigo);
        ALTER TABLE v2.Catalogos ADD CONSTRAINT CK_v2_Catalogos_area CHECK (area IS NULL OR area IN ('MAN', 'PRO', 'AJU', 'PLA', 'SEG'));
        ALTER TABLE v2.Catalogos ADD CONSTRAINT CK_v2_Catalogos_origen CHECK (origen IS NULL OR origen IN ('AUTOMATICO', 'MANUAL'));
        ALTER TABLE v2.Catalogos ADD CONSTRAINT CK_v2_Catalogos_accion
            CHECK (catalogo <> 'AUDITORIA_ACCION' OR (categoria IS NOT NULL AND origen IS NOT NULL));

        SET IDENTITY_INSERT v2.Catalogos ON;
        INSERT v2.Catalogos (catalogo_id, catalogo, codigo, nombre, orden, activo)
        SELECT valor_id, catalogo, codigo, nombre, orden, activo FROM dbo.CatalogosValores ORDER BY valor_id;
        SET IDENTITY_INSERT v2.Catalogos OFF;

        INSERT v2.Catalogos (catalogo, codigo, nombre, orden, activo, categoria, area, origen)
        SELECT 'AUDITORIA_ACCION', a.accion, a.accion, CAST(ROW_NUMBER() OVER (ORDER BY a.accion) AS smallint), 1, a.categoria, a.area, a.origen
        FROM dbo.AuditoriaAcciones a ORDER BY a.accion;

        INSERT v2.Catalogos (catalogo, codigo, nombre, orden, activo, categoria, area, origen)
        SELECT 'PERMISO_ACCION', p.codigo, p.descripcion, CAST(ROW_NUMBER() OVER (ORDER BY p.dominio, p.codigo) AS smallint), p.activo, p.dominio, NULL, NULL
        FROM dbo.Permisos p ORDER BY p.dominio, p.codigo;

        INSERT v2.Catalogos (catalogo, codigo, nombre, orden, activo, categoria, area, origen)
        SELECT 'AUDITORIA_ACCION', 'PERMISO_GUARDAR', 'PERMISO_GUARDAR',
               CAST((SELECT COUNT(*) FROM dbo.AuditoriaAcciones) + 1 AS smallint), 1, a.categoria, a.area, a.origen
        FROM dbo.AuditoriaAcciones a
        WHERE a.accion = 'PERMISOS_PESTANA_GUARDAR' AND NOT EXISTS (SELECT 1 FROM v2.Catalogos x WHERE x.catalogo = 'AUDITORIA_ACCION' AND x.codigo = 'PERMISO_GUARDAR');

        -- MapaLlaves (PK entidad + num_nuevo)
        INSERT v2.MapaLlaves (entidad, guid_viejo, num_nuevo, tabla_vieja, codigo)
        SELECT N'Catalogo', NULL, c.valor_id, N'CatalogosValores', LEFT(CONCAT(c.catalogo, N'/', c.codigo), 120) FROM dbo.CatalogosValores c;
        INSERT v2.MapaLlaves (entidad, guid_viejo, num_nuevo, tabla_vieja, codigo)
        SELECT N'Catalogo', NULL, n.catalogo_id, N'AuditoriaAcciones', n.codigo
        FROM dbo.AuditoriaAcciones a JOIN v2.Catalogos n ON n.catalogo = 'AUDITORIA_ACCION' AND n.codigo = a.accion;
        INSERT v2.MapaLlaves (entidad, guid_viejo, num_nuevo, tabla_vieja, codigo)
        SELECT N'Catalogo', p.permiso_id, n.catalogo_id, N'Permisos', n.codigo
        FROM dbo.Permisos p JOIN v2.Catalogos n ON n.catalogo = 'PERMISO_ACCION' AND n.codigo = p.codigo;
    END;  -- @ya = 0

    -- ---------- Verificacion: conteos viejos vs nuevos (THROW si difieren) ----------
    DELETE #det;
    INSERT #det
    SELECT CONCAT(x.t, N': viejo=', x.v, N' nuevo=', x.n)
    FROM (VALUES
        (N'Catalogos (CatalogosValores + AuditoriaAcciones + Permisos + 1 accion nueva)',
            (SELECT (SELECT COUNT(*) FROM dbo.CatalogosValores) + (SELECT COUNT(*) FROM dbo.AuditoriaAcciones) + (SELECT COUNT(*) FROM dbo.Permisos) + 1),
            (SELECT COUNT(*) FROM v2.Catalogos)),
        (N'Catalogos de CatalogosValores', (SELECT COUNT(*) FROM dbo.CatalogosValores),
            (SELECT COUNT(*) FROM v2.Catalogos WHERE catalogo NOT IN ('AUDITORIA_ACCION', 'PERMISO_ACCION'))),
        (N'Catalogos AUDITORIA_ACCION', (SELECT COUNT(*) FROM dbo.AuditoriaAcciones) + 1, (SELECT COUNT(*) FROM v2.Catalogos WHERE catalogo = 'AUDITORIA_ACCION')),
        (N'Catalogos PERMISO_ACCION', (SELECT COUNT(*) FROM dbo.Permisos), (SELECT COUNT(*) FROM v2.Catalogos WHERE catalogo = 'PERMISO_ACCION')),
        (N'valor_id conservado (filas con id y codigo distintos)', 0,
            (SELECT COUNT(*) FROM dbo.CatalogosValores o LEFT JOIN v2.Catalogos n ON n.catalogo_id = o.valor_id AND n.catalogo = o.catalogo AND n.codigo = o.codigo WHERE n.catalogo_id IS NULL)),
        (N'MapaLlaves Catalogo', (SELECT COUNT(*) FROM dbo.CatalogosValores) + (SELECT COUNT(*) FROM dbo.AuditoriaAcciones) + (SELECT COUNT(*) FROM dbo.Permisos),
            (SELECT COUNT(*) FROM v2.MapaLlaves WHERE entidad = N'Catalogo'))
    ) x(t, v, n)
    WHERE x.v <> x.n;
    EXEC #vx070_chk 51710, N'conteos viejos vs nuevos distintos';

    COMMIT;

    SET @msg = CONCAT(N'V070 OK. v2.Catalogos: ', (SELECT COUNT(*) FROM v2.Catalogos), N' filas (',
        (SELECT COUNT(*) FROM v2.Catalogos WHERE catalogo = 'AUDITORIA_ACCION'), N' acciones de auditoria, ',
        (SELECT COUNT(*) FROM v2.Catalogos WHERE catalogo = 'PERMISO_ACCION'), N' acciones de permiso).');
    RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    THROW;
END CATCH;
GO

DROP PROCEDURE #vx070_chk;
DROP TABLE #det;
GO
SET NOEXEC OFF;
GO
