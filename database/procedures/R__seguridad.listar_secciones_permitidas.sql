SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__seguridad.listar_secciones_permitidas.sql  (F07, esquema nuevo v2; requiere V073 seguridad.Permisos)
-- Dice que secciones puede ver un usuario ("cada usuario ve solo su area"). Solo lectura.
--   @usuario_id obligatorio; @seccion_codigo NULL = devuelve todas las secciones activas, o una sola.
--   Reglas (en este orden):
--     1. Usuario inexistente o inactivo: puede_ver = 0 (motivo USUARIO_NO_VALIDO).
--     2. Rol ADMINISTRADOR activo: ve todo (ADMIN).
--     3. (Usuario 12/12) Sin NINGUNA fila de seccion en seguridad.Permisos (propia ni por sus roles): NO ve nada (SIN_AREA).
--        Cada operador ve solo su area; solo el ADMINISTRADOR ve todo.
--     4. Con filas de seccion: manda la fila del propio usuario (VER = si, NO = no; USUARIO); si no la hay, ve si algun rol suyo
--        tiene VER en esa seccion (ROL); en cualquier otro caso no la ve (SIN_PERMISO).
-- Devuelve por seccion: seccion_id, codigo, nombre, puede_ver (bit), motivo.
-- Re-ejecutable (CREATE OR ALTER). Solo se crea en VERTEX_V2.
-- ============================================================
CREATE OR ALTER PROCEDURE seguridad.listar_secciones_permitidas
    @usuario_id     UNIQUEIDENTIFIER,
    @seccion_codigo VARCHAR(30) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET @seccion_codigo = NULLIF(UPPER(LTRIM(RTRIM(@seccion_codigo))), '');

    DECLARE @activo BIT = (SELECT activo FROM seguridad.Usuarios WHERE usuario_id = @usuario_id);
    DECLARE @es_admin BIT = CASE WHEN EXISTS (SELECT 1 FROM seguridad.UsuarioRoles ur JOIN seguridad.Roles r ON r.rol_id = ur.rol_id AND r.activo = 1
                                              WHERE ur.usuario_id = @usuario_id AND r.codigo = 'ADMINISTRADOR') THEN 1 ELSE 0 END;
    DECLARE @restringido BIT = CASE WHEN EXISTS (SELECT 1 FROM seguridad.Permisos p
                                                 WHERE p.seccion_id IS NOT NULL
                                                   AND (p.usuario_id = @usuario_id OR p.rol_id IN (SELECT ur.rol_id FROM seguridad.UsuarioRoles ur WHERE ur.usuario_id = @usuario_id)))
                                    THEN 1 ELSE 0 END;

    SELECT x.seccion_id, x.codigo, x.nombre,
           CAST(CASE x.motivo WHEN 'USUARIO_NO_VALIDO' THEN 0 WHEN 'SIN_PERMISO' THEN 0 WHEN 'SIN_AREA' THEN 0 ELSE 1 END AS BIT) AS puede_ver,
           x.motivo
    FROM (
        SELECT s.seccion_id, s.codigo, s.nombre, s.orden,
               CAST(CASE WHEN ISNULL(@activo, 0) = 0 THEN 'USUARIO_NO_VALIDO'
                         WHEN @es_admin = 1 THEN 'ADMIN'
                         WHEN @restringido = 0 THEN 'SIN_AREA'
                         WHEN uu.nivel IS NOT NULL THEN CASE WHEN uu.nivel = 'VER' THEN 'USUARIO' ELSE 'SIN_PERMISO' END
                         WHEN rr.ver = 1 THEN 'ROL'
                         ELSE 'SIN_PERMISO' END AS VARCHAR(20)) AS motivo
        FROM planta.Secciones s
        OUTER APPLY (SELECT TOP (1) p.nivel FROM seguridad.Permisos p WHERE p.usuario_id = @usuario_id AND p.seccion_id = s.seccion_id) uu
        OUTER APPLY (SELECT MAX(CASE WHEN p.nivel = 'VER' THEN 1 ELSE 0 END) AS ver
                     FROM seguridad.Permisos p JOIN seguridad.UsuarioRoles ur ON ur.rol_id = p.rol_id AND ur.usuario_id = @usuario_id
                     WHERE p.seccion_id = s.seccion_id) rr
        WHERE s.activa = 1 AND (@seccion_codigo IS NULL OR s.codigo = @seccion_codigo)
    ) x
    ORDER BY x.orden, x.seccion_id;
END
GO
