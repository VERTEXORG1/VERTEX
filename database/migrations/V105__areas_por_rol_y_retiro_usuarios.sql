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
-- V105__areas_por_rol_y_retiro_usuarios.sql
-- Ejecutar en la base v2 (VERTEX_V2 / VERTEX_DEMO) con login administrador, despues de V104 y ANTES de los procedimientos V105:
--   sqlcmd -S localhost -E -C -d <BASE> -I -f 65001 -b -i V105__areas_por_rol_y_retiro_usuarios.sql
-- QUE HACE (idempotente):
--   1. CK_v2_Permisos_nivel: las filas de seccion (area) admiten EDITAR.
--   2. seguridad.Usuarios.retirado_en (NULL = no retirado).
--   3. SOLO LA PRIMERA VEZ (V105 sin registrar), para que nadie pierda ni gane nada:
--      a) cada usuario no administrador recibe filas propias con su nivel EFECTIVO actual de cada pestana (propia o mayor de sus roles);
--      b) borra las filas de seccion de USUARIOS (ya no cuentan; en VERTEX_V2 eran 3, LINEAS en VER; se listan al correr);
--      c) roles menos ADMINISTRADOR y CONSULTA_GLP: EDITAR en todas las secciones activas; CONSULTA_GLP: solo INSUMOS_GAS en VER.
--      Las filas de pestana de los roles se conservan sin uso.
--   Entre esta migracion y los procedimientos V105 nadie (salvo el administrador) ve areas: aplicar seguidos.
-- REVERSA:
--   DELETE seguridad.Permisos WHERE seccion_id IS NOT NULL AND rol_id IS NOT NULL;
--   Volver a crear las filas de seccion de usuarios que se listaron (usuario_id, seccion LINEAS, nivel VER).
--   Las filas de pestana propias creadas en 3a tienen cambiado_por NULL y un mismo cambiado_en (la hora de la corrida): borrarlas por esa marca.
--   ALTER TABLE seguridad.Permisos DROP CONSTRAINT CK_v2_Permisos_nivel;
--   ALTER TABLE seguridad.Permisos ADD CONSTRAINT CK_v2_Permisos_nivel CHECK (nivel IN ('NO','VER','EDITAR')
--       AND (accion IS NULL OR nivel IN ('EDITAR','NO')) AND (seccion_id IS NULL OR nivel IN ('VER','NO')));
--   ALTER TABLE seguridad.Usuarios DROP COLUMN retirado_en;   (antes, volver atras los procedimientos)
--   DELETE sistema.MigracionesAplicadas WHERE version = N'V105';
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
BEGIN TRY

IF DB_NAME() NOT IN (N'VERTEX_V2', N'VERTEX_DEMO')
    THROW 50899, N'V105: solo se ejecuta en VERTEX_V2 o VERTEX_DEMO.', 1;
IF OBJECT_ID(N'sistema.MigracionesAplicadas', N'U') IS NULL
   OR NOT EXISTS (SELECT 1 FROM sistema.MigracionesAplicadas WHERE version = N'V104')
    THROW 50899, N'V105: falta V104 en sistema.MigracionesAplicadas (aplicar antes V104).', 1;

BEGIN TRANSACTION;

IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE parent_object_id = OBJECT_ID(N'seguridad.Permisos') AND name = N'CK_v2_Permisos_nivel')
    ALTER TABLE seguridad.Permisos DROP CONSTRAINT CK_v2_Permisos_nivel;
ALTER TABLE seguridad.Permisos ADD CONSTRAINT CK_v2_Permisos_nivel
    CHECK (nivel IN ('NO', 'VER', 'EDITAR') AND (accion IS NULL OR nivel IN ('EDITAR', 'NO')));

IF COL_LENGTH(N'seguridad.Usuarios', N'retirado_en') IS NULL
    ALTER TABLE seguridad.Usuarios ADD retirado_en DATETIME2(3) NULL;

IF NOT EXISTS (SELECT 1 FROM sistema.MigracionesAplicadas WHERE version = N'V105')
BEGIN
    DECLARE @ahora DATETIME2(3) = SYSUTCDATETIME();

    -- a) Pestanas propias = nivel efectivo actual (se calcula aqui, sin depender de la version de seguridad.nivel_pestana; incluye suspendidos)
    INSERT INTO seguridad.Permisos (usuario_id, pestana, nivel, cambiado_en)
    SELECT u.usuario_id, c.codigo,
           CASE (SELECT MAX(CASE p.nivel WHEN 'EDITAR' THEN 2 WHEN 'VER' THEN 1 ELSE 0 END)
                 FROM seguridad.Permisos p
                 JOIN seguridad.UsuarioRoles ur ON ur.rol_id = p.rol_id
                 JOIN seguridad.Roles r ON r.rol_id = ur.rol_id AND r.activo = 1
                 WHERE ur.usuario_id = u.usuario_id AND p.pestana = c.codigo)
                WHEN 2 THEN 'EDITAR' WHEN 1 THEN 'VER' ELSE 'NO' END,
           @ahora
    FROM seguridad.Usuarios u
    CROSS JOIN sistema.Catalogos c
    WHERE c.catalogo = 'PESTANA' AND c.activo = 1 AND c.codigo <> 'ADMINISTRACION'
      AND NOT EXISTS (SELECT 1 FROM seguridad.UsuarioRoles ur JOIN seguridad.Roles r ON r.rol_id = ur.rol_id AND r.activo = 1
                      WHERE ur.usuario_id = u.usuario_id AND r.codigo = 'ADMINISTRADOR')
      AND NOT EXISTS (SELECT 1 FROM seguridad.Permisos p WHERE p.usuario_id = u.usuario_id AND p.pestana = c.codigo);

    -- b) Las areas ya no son del usuario
    SELECT p.usuario_id, s.codigo AS seccion_borrada, p.nivel
    FROM seguridad.Permisos p JOIN planta.Secciones s ON s.seccion_id = p.seccion_id
    WHERE p.usuario_id IS NOT NULL;
    DELETE FROM seguridad.Permisos WHERE usuario_id IS NOT NULL AND seccion_id IS NOT NULL;

    -- c) Areas por rol
    MERGE seguridad.Permisos AS d
    USING (SELECT r.rol_id, s.seccion_id, CASE WHEN r.codigo = 'CONSULTA_GLP' THEN 'VER' ELSE 'EDITAR' END AS nivel
           FROM seguridad.Roles r CROSS JOIN planta.Secciones s
           WHERE s.activa = 1 AND r.codigo <> 'ADMINISTRADOR' AND (r.codigo <> 'CONSULTA_GLP' OR s.codigo = 'INSUMOS_GAS')) AS o
       ON d.rol_id = o.rol_id AND d.seccion_id = o.seccion_id
    WHEN MATCHED AND d.nivel <> o.nivel THEN UPDATE SET nivel = o.nivel, cambiado_en = @ahora
    WHEN NOT MATCHED THEN INSERT (rol_id, seccion_id, nivel, cambiado_en) VALUES (o.rol_id, o.seccion_id, o.nivel, @ahora);
    DELETE d FROM seguridad.Permisos d JOIN seguridad.Roles r ON r.rol_id = d.rol_id
    JOIN planta.Secciones s ON s.seccion_id = d.seccion_id
    WHERE r.codigo = 'CONSULTA_GLP' AND s.codigo <> 'INSUMOS_GAS';

    INSERT INTO sistema.MigracionesAplicadas (version, description, checksum, execution_ms)
    VALUES (N'V105', N'areas_por_rol_y_retiro_usuarios', LOWER(CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', N'V105__areas_por_rol_y_retiro_usuarios'), 2)), 0);
END
COMMIT TRANSACTION;

SELECT r.codigo AS rol, p.nivel, COUNT(*) AS secciones
FROM seguridad.Permisos p JOIN seguridad.Roles r ON r.rol_id = p.rol_id
WHERE p.seccion_id IS NOT NULL GROUP BY r.codigo, p.nivel ORDER BY r.codigo;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
