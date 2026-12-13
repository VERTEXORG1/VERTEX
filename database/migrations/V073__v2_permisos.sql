SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO
-- ============================================================
-- V073__v2_permisos.sql   (F07, grupo Seguridad y Configuracion 4/5: v2.Permisos)
-- ESCRITA, SIN APLICAR. Ejecutar solo en VERTEX_V2:
--   sqlcmd -S localhost -E -d VERTEX_V2 -I -i V073__v2_permisos.sql
-- Requiere V070 (v2.Catalogos), V071 (v2.Usuarios, v2.Roles) y V050 (v2.Secciones). NO borra ni altera nada de dbo.
--
-- MODELO: v2.Permisos(permiso_num int IDENTITY, rol_id | usuario_id (CHECK XOR), pestana | accion | seccion_id (CHECK exactamente uno),
--   nivel, cambiado_por, cambiado_en). Columna calculada tipo = 'pestana' | 'accion' | 'seccion'.
--   nivel: pestana NO/VER/EDITAR; accion NO/EDITAR (EDITAR = otorgado); seccion NO/VER (VER = ve esa seccion).
--   UNIQUE (rol_id, usuario_id, pestana, accion, seccion_id) (los NULL cuentan como iguales en un UNIQUE de SQL Server).
--   pestana y accion son texto del catalogo (PESTANA / PERMISO_ACCION de v2.Catalogos), validado por los procedimientos
--   (un FK por catalogo no es posible con una tabla de catalogos compartida).
--
-- MAPEO VIEJA -> NUEVA
--   PermisosPestana (100)  -> filas de USUARIO tipo pestana (nivel, cambiado_por, cambiado_en conservados)
--   RolPermisos (34)       -> filas de ROL tipo accion, accion = Permisos.codigo, nivel EDITAR (otorgado), cambiado_en = otorgado_en
--   UsuarioAreas (3)       -> filas de USUARIO tipo seccion (area -> seccion por MapaLlaves 'Seccion'), nivel VER
--                             ("cada usuario ve solo su area"; ver sp_vx_permiso_seccion_verificar_v2)
--   dbo.Permisos (10)      -> ya fue a v2.Catalogos 'PERMISO_ACCION' en V070 (aqui solo se usa para traducir RolPermisos)
--   AutorizacionesOperacion -> SE ELIMINA, no se migra (decision cerrada: VERTEX mide, no autoriza ni frena operaciones).
--   Total esperado: 100 + 34 + 3 = 137 filas.
--
-- IDEMPOTENTE: si v2.Permisos ya existe solo verifica conteos. TRY/CATCH + transaccion.
-- REVERSA:  DROP TABLE v2.Permisos;
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

DECLARE @bd sysname = DB_NAME();
IF @bd <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'V073: solo se ejecuta en VERTEX_V2 (base actual: %s).', 16, 1, @bd);
    SET NOEXEC ON;
END;
GO

CREATE TABLE #det (det nvarchar(400) NULL);
GO

-- Ayudante: si #det trae filas, THROW con cuenta y las primeras 8 (el llamador hace DELETE #det antes de llenarla).
CREATE PROCEDURE #vx073_chk @cod int, @etq nvarchar(200)
AS
BEGIN
    -- Solo variables: base Latin1_General_CI_AS y tempdb Modern_Spanish_CI_AS; mezclar literales y variables da "collation conflict".
    SET NOCOUNT ON;
    DECLARE @n int = (SELECT COUNT(*) FROM #det), @m nvarchar(max) = N'', @sep nvarchar(5) = N'; ', @pre nvarchar(10) = N'V073 ',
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
    IF OBJECT_ID(N'v2.MapaLlaves', N'U') IS NULL OR OBJECT_ID(N'v2.Catalogos', N'U') IS NULL OR OBJECT_ID(N'v2.Usuarios', N'U') IS NULL
       OR OBJECT_ID(N'v2.Roles', N'U') IS NULL OR OBJECT_ID(N'v2.Secciones', N'U') IS NULL
        THROW 51730, N'V073: falta V050/V070/V071 (v2.MapaLlaves, v2.Catalogos, v2.Usuarios, v2.Roles o v2.Secciones no existen).', 1;

    DELETE #det;
    INSERT #det SELECT n FROM (VALUES (N'PermisosPestana'), (N'RolPermisos'), (N'Permisos'), (N'UsuarioAreas')) t(n) WHERE OBJECT_ID(N'dbo.' + n, N'U') IS NULL;
    EXEC #vx073_chk 51731, N'faltan tablas viejas en dbo';

    SET @ya = CASE WHEN OBJECT_ID(N'v2.Permisos', N'U') IS NOT NULL THEN 1 ELSE 0 END;

    BEGIN TRAN;

    IF @ya = 0
    BEGIN
        -- ---------- Comprobaciones previas ----------
        DELETE #det;
        INSERT #det SELECT CONCAT(N'usuario ', pp.usuario_id, N' pestana ', pp.pestana) FROM dbo.PermisosPestana pp
        WHERE NOT EXISTS (SELECT 1 FROM v2.Catalogos c WHERE c.catalogo = 'PESTANA' AND c.codigo = pp.pestana);
        EXEC #vx073_chk 51732, N'PermisosPestana con pestana fuera del catalogo PESTANA de v2.Catalogos';

        DELETE #det;
        INSERT #det SELECT CONCAT(N'rol ', rp.rol_id, N' permiso ', rp.permiso_id) FROM dbo.RolPermisos rp
        WHERE NOT EXISTS (SELECT 1 FROM dbo.Permisos p JOIN v2.Catalogos c ON c.catalogo = 'PERMISO_ACCION' AND c.codigo = p.codigo WHERE p.permiso_id = rp.permiso_id);
        EXEC #vx073_chk 51733, N'RolPermisos con permiso sin PERMISO_ACCION en v2.Catalogos';

        DELETE #det;
        INSERT #det SELECT CONCAT(N'usuario ', ua.usuario_id, N' area ', ua.area_id) FROM dbo.UsuarioAreas ua
        WHERE NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m JOIN v2.Secciones s ON s.seccion_id = m.num_nuevo WHERE m.entidad = N'Seccion' AND m.guid_viejo = ua.area_id);
        EXEC #vx073_chk 51734, N'UsuarioAreas con area sin seccion en MapaLlaves/v2.Secciones';

        DELETE #det;
        INSERT #det SELECT CONCAT(N'usuario ', x.usuario_id) FROM (SELECT usuario_id FROM dbo.PermisosPestana UNION SELECT usuario_id FROM dbo.UsuarioAreas) x
        WHERE NOT EXISTS (SELECT 1 FROM v2.Usuarios u WHERE u.usuario_id = x.usuario_id);
        EXEC #vx073_chk 51735, N'permisos de usuarios que no existen en v2.Usuarios';

        DELETE #det;
        INSERT #det SELECT CONCAT(N'rol ', rp.rol_id) FROM dbo.RolPermisos rp WHERE NOT EXISTS (SELECT 1 FROM v2.Roles r WHERE r.rol_id = rp.rol_id);
        EXEC #vx073_chk 51736, N'permisos de roles que no existen en v2.Roles';

        DELETE #det;
        INSERT #det SELECT CONCAT(N'cambiado_por ', pp.cambiado_por) FROM dbo.PermisosPestana pp
        WHERE pp.cambiado_por IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Usuarios u WHERE u.usuario_id = pp.cambiado_por);
        EXEC #vx073_chk 51737, N'huerfanos PermisosPestana.cambiado_por';

        -- ---------- Tabla ----------
        CREATE TABLE v2.Permisos (
            permiso_num  int           IDENTITY(1,1) NOT NULL CONSTRAINT PK_v2_Permisos PRIMARY KEY,
            rol_id       uniqueidentifier NULL,
            usuario_id   uniqueidentifier NULL,
            pestana      varchar(20)   NULL,
            accion       varchar(100)  NULL,
            seccion_id   tinyint       NULL,
            tipo         AS CAST(CASE WHEN pestana IS NOT NULL THEN 'pestana' WHEN accion IS NOT NULL THEN 'accion' ELSE 'seccion' END AS varchar(7)) PERSISTED,
            nivel        varchar(6)    NOT NULL,
            cambiado_por uniqueidentifier NULL,
            cambiado_en  datetime2(3)  NOT NULL CONSTRAINT DF_v2_Permisos_en DEFAULT SYSUTCDATETIME()
        );
        ALTER TABLE v2.Permisos ADD CONSTRAINT CK_v2_Permisos_sujeto CHECK
            ((rol_id IS NOT NULL AND usuario_id IS NULL) OR (rol_id IS NULL AND usuario_id IS NOT NULL));
        ALTER TABLE v2.Permisos ADD CONSTRAINT CK_v2_Permisos_objeto CHECK
            ((CASE WHEN pestana IS NULL THEN 0 ELSE 1 END + CASE WHEN accion IS NULL THEN 0 ELSE 1 END + CASE WHEN seccion_id IS NULL THEN 0 ELSE 1 END) = 1);
        ALTER TABLE v2.Permisos ADD CONSTRAINT CK_v2_Permisos_nivel CHECK
            (nivel IN ('NO', 'VER', 'EDITAR') AND (accion IS NULL OR nivel IN ('NO', 'EDITAR')) AND (seccion_id IS NULL OR nivel IN ('NO', 'VER')));
        CREATE UNIQUE INDEX UX_v2_Permisos_objeto ON v2.Permisos (rol_id, usuario_id, pestana, accion, seccion_id);

        -- ---------- Datos ----------
        INSERT v2.Permisos (usuario_id, pestana, nivel, cambiado_por, cambiado_en)
        SELECT usuario_id, pestana, nivel, cambiado_por, cambiado_en FROM dbo.PermisosPestana ORDER BY usuario_id, pestana;

        INSERT v2.Permisos (rol_id, accion, nivel, cambiado_en)
        SELECT rp.rol_id, p.codigo, 'EDITAR', rp.otorgado_en FROM dbo.RolPermisos rp JOIN dbo.Permisos p ON p.permiso_id = rp.permiso_id ORDER BY rp.rol_id, p.codigo;

        INSERT v2.Permisos (usuario_id, seccion_id, nivel, cambiado_en)
        SELECT ua.usuario_id, CAST(m.num_nuevo AS tinyint), 'VER', ua.asignado_en
        FROM dbo.UsuarioAreas ua JOIN v2.MapaLlaves m ON m.entidad = N'Seccion' AND m.guid_viejo = ua.area_id ORDER BY ua.usuario_id, m.num_nuevo;

        -- ---------- FK WITH CHECK (consulta previa de huerfanos) ----------
        DELETE #det;
        INSERT #det SELECT CONCAT(N'permiso ', permiso_num) FROM v2.Permisos p
        WHERE (p.rol_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Roles r WHERE r.rol_id = p.rol_id))
           OR (p.usuario_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Usuarios u WHERE u.usuario_id = p.usuario_id))
           OR (p.seccion_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Secciones s WHERE s.seccion_id = p.seccion_id))
           OR (p.cambiado_por IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Usuarios u WHERE u.usuario_id = p.cambiado_por));
        EXEC #vx073_chk 51738, N'huerfanos en v2.Permisos (rol, usuario, seccion o cambiado_por)';
        ALTER TABLE v2.Permisos WITH CHECK ADD CONSTRAINT FK_v2_Permisos_rol FOREIGN KEY (rol_id) REFERENCES v2.Roles (rol_id);
        ALTER TABLE v2.Permisos WITH CHECK ADD CONSTRAINT FK_v2_Permisos_usuario FOREIGN KEY (usuario_id) REFERENCES v2.Usuarios (usuario_id);
        ALTER TABLE v2.Permisos WITH CHECK ADD CONSTRAINT FK_v2_Permisos_seccion FOREIGN KEY (seccion_id) REFERENCES v2.Secciones (seccion_id);
        ALTER TABLE v2.Permisos WITH CHECK ADD CONSTRAINT FK_v2_Permisos_por FOREIGN KEY (cambiado_por) REFERENCES v2.Usuarios (usuario_id);
        CREATE INDEX IX_v2_Permisos_usuario ON v2.Permisos (usuario_id) WHERE usuario_id IS NOT NULL;
        CREATE INDEX IX_v2_Permisos_rol ON v2.Permisos (rol_id) WHERE rol_id IS NOT NULL;
    END;  -- @ya = 0

    -- ---------- Verificacion: conteos viejos vs nuevos (THROW si difieren) ----------
    DELETE #det;
    INSERT #det
    SELECT CONCAT(x.t, N': viejo=', x.v, N' nuevo=', x.n)
    FROM (VALUES
        (N'Permisos (PermisosPestana + RolPermisos + UsuarioAreas)',
            (SELECT (SELECT COUNT(*) FROM dbo.PermisosPestana) + (SELECT COUNT(*) FROM dbo.RolPermisos) + (SELECT COUNT(*) FROM dbo.UsuarioAreas)),
            (SELECT COUNT(*) FROM v2.Permisos)),
        (N'Permisos tipo pestana (PermisosPestana)', (SELECT COUNT(*) FROM dbo.PermisosPestana), (SELECT COUNT(*) FROM v2.Permisos WHERE tipo = 'pestana')),
        (N'Permisos tipo accion (RolPermisos)',      (SELECT COUNT(*) FROM dbo.RolPermisos),      (SELECT COUNT(*) FROM v2.Permisos WHERE tipo = 'accion')),
        (N'Permisos tipo seccion (UsuarioAreas)',    (SELECT COUNT(*) FROM dbo.UsuarioAreas),     (SELECT COUNT(*) FROM v2.Permisos WHERE tipo = 'seccion')),
        (N'pestanas con nivel distinto', 0, (SELECT COUNT(*) FROM dbo.PermisosPestana pp LEFT JOIN v2.Permisos n ON n.usuario_id = pp.usuario_id AND n.pestana = pp.pestana AND n.nivel = pp.nivel WHERE n.permiso_num IS NULL))
    ) x(t, v, n)
    WHERE x.v <> x.n;
    EXEC #vx073_chk 51739, N'conteos viejos vs nuevos distintos';

    COMMIT;

    SET @msg = CONCAT(N'V073 OK. v2.Permisos: ', (SELECT COUNT(*) FROM v2.Permisos), N' filas (',
        (SELECT COUNT(*) FROM v2.Permisos WHERE tipo = 'pestana'), N' pestana, ', (SELECT COUNT(*) FROM v2.Permisos WHERE tipo = 'accion'), N' accion, ',
        (SELECT COUNT(*) FROM v2.Permisos WHERE tipo = 'seccion'), N' seccion).');
    RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    THROW;
END CATCH;
GO

DROP PROCEDURE #vx073_chk;
DROP TABLE #det;
GO
SET NOEXEC OFF;
GO
