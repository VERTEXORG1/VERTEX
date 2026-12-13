SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO
-- ============================================================
-- V074__v2_auditoria_umbrales_fallas.sql   (F07, grupo Seguridad y Configuracion 5/5: v2.Auditoria, v2.Umbrales, v2.CodigosFalla)
-- ESCRITA, SIN APLICAR. Ejecutar solo en VERTEX_V2:
--   sqlcmd -S localhost -E -d VERTEX_V2 -I -i V074__v2_auditoria_umbrales_fallas.sql
-- Requiere V050 (v2.ModelosInversor, v2.Inversores), V051 (v2.Variables), V070 (v2.Catalogos) y V071 (v2.Usuarios).
-- NO borra ni altera nada de dbo. (v2.Catalogos con AuditoriaAcciones y v2.Parametros se crean en V070 y V072.)
--
-- MAPEO VIEJA -> NUEVA
--   Auditoria (6927 hoy) -> v2.Auditoria  conserva TODAS las filas y todos los valores (la columna entidad vieja NO se renombra:
--                           'Equipos', 'Tomas', ... quedan como estan; las filas nuevas usaran el nombre de tabla nuevo).
--                           auditoria_id guid -> auditoria_num bigint IDENTITY (orden fecha, auditoria_id); sin mapa por fila.
--                           FK usuario_id -> v2.Usuarios. El trigger TR_v2_Auditoria_clasificar (rellena categoria/area/origen
--                           desde v2.Catalogos 'AUDITORIA_ACCION', igual que el viejo) se crea DESPUES de copiar, para no tocar datos.
--   UmbralesInversor (3) -> v2.Umbrales   umbral_num = umbral_id VIEJO CONSERVADO; inversor_id guid -> inversor_num (MapaLlaves
--                           'Inversor'); variable_id guid -> variable_num (MapaLlaves 'Variable'); modelo_inversor_id conservado.
--                           UNIQUE filtrado de lo vigente; CHECK ambito/rango/vigencia; trigger no_borrar (modo demo lo deja pasar).
--   CodigosFallaInversor (10) -> v2.CodigosFalla  codigo_falla_id CONSERVADO; FK a v2.ModelosInversor; UNIQUE (modelo, sigla).
--   AuditoriaAcciones ya esta en v2.Catalogos (V070).
--
-- IDEMPOTENTE: si las 3 tablas ya existen solo verifica conteos; estado parcial = THROW. TRY/CATCH + transaccion.
-- REVERSA (en este orden):  DROP TABLE v2.CodigosFalla; DROP TABLE v2.Umbrales; DROP TABLE v2.Auditoria;
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

DECLARE @bd sysname = DB_NAME();
IF @bd <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'V074: solo se ejecuta en VERTEX_V2 (base actual: %s).', 16, 1, @bd);
    SET NOEXEC ON;
END;
GO

CREATE TABLE #det (det nvarchar(400) NULL);
GO

-- Ayudante: si #det trae filas, THROW con cuenta y las primeras 8 (el llamador hace DELETE #det antes de llenarla).
CREATE PROCEDURE #vx074_chk @cod int, @etq nvarchar(200)
AS
BEGIN
    -- Solo variables: base Latin1_General_CI_AS y tempdb Modern_Spanish_CI_AS; mezclar literales y variables da "collation conflict".
    SET NOCOUNT ON;
    DECLARE @n int = (SELECT COUNT(*) FROM #det), @m nvarchar(max) = N'', @sep nvarchar(5) = N'; ', @pre nvarchar(10) = N'V074 ',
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

DECLARE @ya bit, @n_exist int, @msg nvarchar(2000);

BEGIN TRY
    IF OBJECT_ID(N'v2.MapaLlaves', N'U') IS NULL OR OBJECT_ID(N'v2.ModelosInversor', N'U') IS NULL OR OBJECT_ID(N'v2.Inversores', N'U') IS NULL
       OR OBJECT_ID(N'v2.Variables', N'U') IS NULL OR OBJECT_ID(N'v2.Catalogos', N'U') IS NULL OR OBJECT_ID(N'v2.Usuarios', N'U') IS NULL
        THROW 51740, N'V074: falta V050/V051/V070/V071 (v2.ModelosInversor, v2.Inversores, v2.Variables, v2.Catalogos o v2.Usuarios no existen).', 1;

    DELETE #det;
    INSERT #det SELECT n FROM (VALUES (N'Auditoria'), (N'UmbralesInversor'), (N'CodigosFallaInversor')) t(n) WHERE OBJECT_ID(N'dbo.' + n, N'U') IS NULL;
    EXEC #vx074_chk 51741, N'faltan tablas viejas en dbo';

    SELECT @n_exist = COUNT(*) FROM (VALUES (N'Auditoria'), (N'Umbrales'), (N'CodigosFalla')) t(n) WHERE OBJECT_ID(N'v2.' + n, N'U') IS NOT NULL;
    IF @n_exist NOT IN (0, 3)
        THROW 51742, N'V074: estado parcial (existen algunas de las 3 tablas v2 pero no todas). Revisar a mano.', 1;
    SET @ya = CASE WHEN @n_exist = 3 THEN 1 ELSE 0 END;

    BEGIN TRAN;

    IF @ya = 0
    BEGIN
        -- ---------- Comprobaciones previas ----------
        DELETE #det;
        INSERT #det SELECT CONCAT(N'auditoria ', a.auditoria_id, N' usuario ', a.usuario_id) FROM dbo.Auditoria a
        WHERE a.usuario_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Usuarios u WHERE u.usuario_id = a.usuario_id);
        EXEC #vx074_chk 51743, N'huerfanos Auditoria.usuario_id';

        DELETE #det;
        INSERT #det SELECT CONCAT(N'umbral ', u.umbral_id, N' inversor ', u.inversor_id) FROM dbo.UmbralesInversor u
        WHERE u.inversor_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m JOIN v2.Inversores i ON i.inversor_num = m.num_nuevo WHERE m.entidad = N'Inversor' AND m.guid_viejo = u.inversor_id);
        EXEC #vx074_chk 51744, N'UmbralesInversor con inversor sin traducir en MapaLlaves/v2.Inversores';

        DELETE #det;
        INSERT #det SELECT CONCAT(N'umbral ', u.umbral_id, N' variable ', u.variable_id) FROM dbo.UmbralesInversor u
        WHERE NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m JOIN v2.Variables v ON v.variable_num = m.num_nuevo WHERE m.entidad = N'Variable' AND m.guid_viejo = u.variable_id);
        EXEC #vx074_chk 51745, N'UmbralesInversor con variable sin traducir en MapaLlaves/v2.Variables';

        DELETE #det;
        INSERT #det SELECT CONCAT(N'umbral ', u.umbral_id, N' modelo ', u.modelo_inversor_id) FROM dbo.UmbralesInversor u
        WHERE u.modelo_inversor_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.ModelosInversor m WHERE m.modelo_inversor_id = u.modelo_inversor_id);
        EXEC #vx074_chk 51746, N'UmbralesInversor con modelo que no esta en v2.ModelosInversor';

        DELETE #det;
        INSERT #det SELECT CONCAT(N'umbral ', umbral_id, N' desde ', CONVERT(varchar(23), vigente_desde, 121)) FROM dbo.UmbralesInversor
        WHERE vigente_hasta IS NOT NULL AND vigente_hasta <= vigente_desde;
        EXEC #vx074_chk 51747, N'UmbralesInversor con vigente_hasta <= vigente_desde';

        DELETE #det;
        INSERT #det SELECT CONCAT(N'falla ', f.codigo_falla_id, N' modelo ', f.modelo_inversor_id) FROM dbo.CodigosFallaInversor f
        WHERE NOT EXISTS (SELECT 1 FROM v2.ModelosInversor m WHERE m.modelo_inversor_id = f.modelo_inversor_id);
        EXEC #vx074_chk 51748, N'CodigosFallaInversor con modelo que no esta en v2.ModelosInversor';

        -- ---------- Tablas ----------
        CREATE TABLE v2.Auditoria (
            auditoria_num  bigint        IDENTITY(1,1) NOT NULL CONSTRAINT PK_v2_Auditoria PRIMARY KEY,
            fecha          datetime2(3)  NOT NULL CONSTRAINT DF_v2_Auditoria_fecha DEFAULT SYSUTCDATETIME(),
            usuario_id     uniqueidentifier NULL,
            username       nvarchar(100) NULL,
            accion         varchar(80)   NOT NULL,
            entidad        varchar(50)   NOT NULL,
            entidad_id     nvarchar(200) NULL,
            resultado      varchar(20)   NOT NULL,
            contexto_bd    varchar(20)   NOT NULL,
            valor_anterior nvarchar(max) NULL,
            valor_nuevo    nvarchar(max) NULL,
            detalle        nvarchar(2000) NULL,
            ip_origen      varchar(45)   NULL,
            origen         varchar(10)   NULL,
            motivo         nvarchar(1000) NULL,
            area           char(3)       NULL,
            categoria      varchar(30)   NULL
        );
        CREATE TABLE v2.Umbrales (
            umbral_num         int           IDENTITY(1,1) NOT NULL CONSTRAINT PK_v2_Umbrales PRIMARY KEY,
            ambito             varchar(8)    NOT NULL,
            modelo_inversor_id smallint      NULL,
            inversor_num       smallint      NULL,
            variable_num       smallint      NOT NULL,
            umbral_min         decimal(18,6) NULL,
            umbral_max         decimal(18,6) NULL,
            habilitado         bit           NOT NULL CONSTRAINT DF_v2_Umbrales_hab DEFAULT 1,
            umbral_paro        decimal(18,6) NULL,
            histeresis         decimal(18,6) NULL,
            vigente_desde      datetime2(3)  NOT NULL,
            vigente_hasta      datetime2(3)  NULL,
            cambiado_por       uniqueidentifier NULL,
            motivo             nvarchar(600) NULL
        );
        CREATE TABLE v2.CodigosFalla (
            codigo_falla_id    smallint      IDENTITY(1,1) NOT NULL CONSTRAINT PK_v2_CodigosFalla PRIMARY KEY,
            modelo_inversor_id smallint      NOT NULL,
            sigla              varchar(8)    NOT NULL,
            descripcion        nvarchar(400) NOT NULL,
            grupo              varchar(14)   NOT NULL,
            es_alarma          bit           NOT NULL,
            valor_registro     smallint      NULL
        );

        -- ---------- Datos ----------
        INSERT v2.Auditoria (fecha, usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, valor_anterior, valor_nuevo,
                             detalle, ip_origen, origen, motivo, area, categoria)
        SELECT fecha, usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, valor_anterior, valor_nuevo,
               detalle, ip_origen, origen, motivo, area, categoria
        FROM dbo.Auditoria ORDER BY fecha, auditoria_id;

        SET IDENTITY_INSERT v2.Umbrales ON;
        INSERT v2.Umbrales (umbral_num, ambito, modelo_inversor_id, inversor_num, variable_num, umbral_min, umbral_max, habilitado, umbral_paro,
                            histeresis, vigente_desde, vigente_hasta, cambiado_por, motivo)
        SELECT u.umbral_id, u.ambito, u.modelo_inversor_id, mi.num_nuevo, mv.num_nuevo, u.umbral_min, u.umbral_max, u.habilitado, u.umbral_paro,
               u.histeresis, u.vigente_desde, u.vigente_hasta, u.cambiado_por, u.motivo
        FROM dbo.UmbralesInversor u
        LEFT JOIN v2.MapaLlaves mi ON mi.entidad = N'Inversor' AND mi.guid_viejo = u.inversor_id
        JOIN v2.MapaLlaves mv ON mv.entidad = N'Variable' AND mv.guid_viejo = u.variable_id
        ORDER BY u.umbral_id;
        SET IDENTITY_INSERT v2.Umbrales OFF;

        SET IDENTITY_INSERT v2.CodigosFalla ON;
        INSERT v2.CodigosFalla (codigo_falla_id, modelo_inversor_id, sigla, descripcion, grupo, es_alarma, valor_registro)
        SELECT codigo_falla_id, modelo_inversor_id, sigla, descripcion, grupo, es_alarma, valor_registro FROM dbo.CodigosFallaInversor ORDER BY codigo_falla_id;
        SET IDENTITY_INSERT v2.CodigosFalla OFF;

        -- ---------- Constraints, FK, indices ----------
        ALTER TABLE v2.Auditoria WITH CHECK ADD CONSTRAINT CK_v2_Auditoria_origen CHECK (origen IS NULL OR origen IN ('AUTOMATICO', 'MANUAL'));
        ALTER TABLE v2.Auditoria WITH CHECK ADD CONSTRAINT CK_v2_Auditoria_area CHECK (area IS NULL OR area IN ('MAN', 'PRO', 'AJU', 'PLA', 'SEG'));
        ALTER TABLE v2.Auditoria WITH CHECK ADD CONSTRAINT CK_v2_Auditoria_resultado CHECK (resultado IN ('EXITO', 'FALLO', 'DENEGADO'));
        ALTER TABLE v2.Auditoria WITH CHECK ADD CONSTRAINT CK_v2_Auditoria_ctx CHECK (contexto_bd IN ('REAL', 'DEMO'));
        ALTER TABLE v2.Auditoria WITH CHECK ADD CONSTRAINT FK_v2_Auditoria_usuario FOREIGN KEY (usuario_id) REFERENCES v2.Usuarios (usuario_id);
        CREATE INDEX IX_v2_Auditoria_fecha ON v2.Auditoria (fecha DESC) INCLUDE (accion, entidad, resultado, contexto_bd);
        CREATE INDEX IX_v2_Auditoria_entidad ON v2.Auditoria (entidad, entidad_id, fecha DESC);

        ALTER TABLE v2.Umbrales WITH CHECK ADD CONSTRAINT CK_v2_Umbrales_ambito CHECK
            ((ambito = 'MODELO' AND modelo_inversor_id IS NOT NULL AND inversor_num IS NULL) OR (ambito = 'INVERSOR' AND inversor_num IS NOT NULL AND modelo_inversor_id IS NULL));
        ALTER TABLE v2.Umbrales WITH CHECK ADD CONSTRAINT CK_v2_Umbrales_rango CHECK (umbral_min IS NULL OR umbral_max IS NULL OR umbral_min <= umbral_max);
        ALTER TABLE v2.Umbrales WITH CHECK ADD CONSTRAINT CK_v2_Umbrales_vigencia CHECK (vigente_hasta IS NULL OR vigente_hasta > vigente_desde);
        ALTER TABLE v2.Umbrales WITH CHECK ADD CONSTRAINT FK_v2_Umbrales_modelo FOREIGN KEY (modelo_inversor_id) REFERENCES v2.ModelosInversor (modelo_inversor_id);
        ALTER TABLE v2.Umbrales WITH CHECK ADD CONSTRAINT FK_v2_Umbrales_inversor FOREIGN KEY (inversor_num) REFERENCES v2.Inversores (inversor_num);
        ALTER TABLE v2.Umbrales WITH CHECK ADD CONSTRAINT FK_v2_Umbrales_variable FOREIGN KEY (variable_num) REFERENCES v2.Variables (variable_num);
        DELETE #det;
        INSERT #det SELECT CONCAT(N'umbral ', umbral_num, N' por ', cambiado_por) FROM v2.Umbrales u
        WHERE u.cambiado_por IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Usuarios x WHERE x.usuario_id = u.cambiado_por);
        EXEC #vx074_chk 51749, N'huerfanos Umbrales.cambiado_por';
        ALTER TABLE v2.Umbrales WITH CHECK ADD CONSTRAINT FK_v2_Umbrales_usuario FOREIGN KEY (cambiado_por) REFERENCES v2.Usuarios (usuario_id);
        DELETE #det;
        INSERT #det SELECT CONCAT(N'ambito ', ambito, N' modelo ', modelo_inversor_id, N' inversor ', inversor_num, N' variable ', variable_num, N' abiertos=', COUNT(*))
        FROM v2.Umbrales WHERE vigente_hasta IS NULL GROUP BY ambito, modelo_inversor_id, inversor_num, variable_num HAVING COUNT(*) > 1;
        EXEC #vx074_chk 51750, N'mas de un umbral abierto por ambito/modelo/inversor/variable';
        CREATE UNIQUE INDEX UX_v2_Umbrales_vigente ON v2.Umbrales (ambito, modelo_inversor_id, inversor_num, variable_num) WHERE vigente_hasta IS NULL;

        ALTER TABLE v2.CodigosFalla WITH CHECK ADD CONSTRAINT CK_v2_CodigosFalla_grupo CHECK
            (grupo IN ('OTRA', 'COMUNICACION', 'SOBRECARGA', 'TERMICA', 'TENSION', 'SOBRECORRIENTE'));
        ALTER TABLE v2.CodigosFalla WITH CHECK ADD CONSTRAINT FK_v2_CodigosFalla_modelo FOREIGN KEY (modelo_inversor_id) REFERENCES v2.ModelosInversor (modelo_inversor_id);
        CREATE UNIQUE INDEX UX_v2_CodigosFalla ON v2.CodigosFalla (modelo_inversor_id, sigla);

        -- ---------- Triggers ----------
        EXEC (N'CREATE TRIGGER v2.TR_v2_Auditoria_clasificar ON v2.Auditoria AFTER INSERT AS
        BEGIN
            SET NOCOUNT ON;
            UPDATE a
               SET categoria = COALESCE(a.categoria, c.categoria, ''OTRO''),
                   area = COALESCE(a.area, c.area),
                   origen = COALESCE(a.origen, c.origen, CASE WHEN a.usuario_id IS NOT NULL OR a.username IS NOT NULL THEN ''MANUAL'' ELSE ''AUTOMATICO'' END)
              FROM v2.Auditoria a
              JOIN inserted i ON i.auditoria_num = a.auditoria_num
              LEFT JOIN v2.Catalogos c ON c.catalogo = ''AUDITORIA_ACCION''
               AND c.codigo = CASE WHEN a.accion LIKE ''REGISTRAR[_]INTERVENCION[_]%'' THEN ''REGISTRAR_INTERVENCION'' ELSE a.accion END
             WHERE a.categoria IS NULL OR a.origen IS NULL OR a.area IS NULL;
        END');
        EXEC (N'CREATE TRIGGER v2.TR_v2_Umbrales_no_borrar ON v2.Umbrales INSTEAD OF DELETE AS
        BEGIN
            SET NOCOUNT ON;
            IF dbo.fn_vx_modo_demo() = 1
            BEGIN DELETE x FROM v2.Umbrales x JOIN deleted d ON x.umbral_num = d.umbral_num; RETURN; END;
            THROW 50400, N''El historial de umbrales no se borra: se cierra su vigencia.'', 1;
        END');
    END;  -- @ya = 0

    -- ---------- Verificacion: conteos viejos vs nuevos (THROW si difieren) ----------
    DELETE #det;
    INSERT #det
    SELECT CONCAT(x.t, N': viejo=', x.v, N' nuevo=', x.n)
    FROM (VALUES
        (N'Auditoria (filas)', (SELECT COUNT(*) FROM dbo.Auditoria), (SELECT COUNT(*) FROM v2.Auditoria)),
        (N'Auditoria (checksum accion/entidad/entidad_id/resultado/fecha)',
            (SELECT CAST(CHECKSUM_AGG(CHECKSUM(accion, entidad, entidad_id, resultado, fecha)) AS bigint) FROM dbo.Auditoria),
            (SELECT CAST(CHECKSUM_AGG(CHECKSUM(accion, entidad, entidad_id, resultado, fecha)) AS bigint) FROM v2.Auditoria)),
        (N'Auditoria con entidad distinta de la vieja', 0, (SELECT COUNT(*) FROM (SELECT entidad, COUNT(*) n FROM dbo.Auditoria GROUP BY entidad) o
            LEFT JOIN (SELECT entidad, COUNT(*) n FROM v2.Auditoria GROUP BY entidad) v ON v.entidad = o.entidad AND v.n = o.n WHERE v.entidad IS NULL)),
        (N'Umbrales', (SELECT COUNT(*) FROM dbo.UmbralesInversor), (SELECT COUNT(*) FROM v2.Umbrales)),
        (N'Umbrales con umbral_num conservado', (SELECT COUNT(*) FROM dbo.UmbralesInversor), (SELECT COUNT(*) FROM v2.Umbrales n JOIN dbo.UmbralesInversor o ON o.umbral_id = n.umbral_num AND o.ambito = n.ambito)),
        (N'CodigosFalla', (SELECT COUNT(*) FROM dbo.CodigosFallaInversor), (SELECT COUNT(*) FROM v2.CodigosFalla))
    ) x(t, v, n)
    WHERE x.v <> x.n;
    EXEC #vx074_chk 51751, N'conteos viejos vs nuevos distintos';

    COMMIT;

    SET @msg = CONCAT(N'V074 OK. v2.Auditoria: ', (SELECT COUNT(*) FROM v2.Auditoria), N' filas; v2.Umbrales: ', (SELECT COUNT(*) FROM v2.Umbrales),
        N'; v2.CodigosFalla: ', (SELECT COUNT(*) FROM v2.CodigosFalla), N'.');
    RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    THROW;
END CATCH;
GO

DROP PROCEDURE #vx074_chk;
DROP TABLE #det;
GO
SET NOEXEC OFF;
GO
