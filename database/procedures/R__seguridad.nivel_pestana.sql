SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__seguridad.nivel_pestana.sql  (permisos por pestana, V088). Aplicada en VERTEX_V2 local el 16/12/2026.
-- seguridad.nivel_pestana(@usuario_id, @pestana) -> 'NO' | 'VER' | 'EDITAR': nivel EFECTIVO del usuario en una pestana.
--   1. Usuario inexistente o inactivo -> 'NO'.   2. Rol ADMINISTRADOR (activo) -> 'EDITAR' en todo.
--   3. ADMINISTRACION para cualquiera que no sea administrador -> 'NO' (nunca por matriz).
--   4. Fila propia del usuario en seguridad.Permisos (pestana) -> manda (aunque sea NO).
--   5. Mayor nivel entre sus roles activos (seguridad.Permisos con rol_id + pestana).   6. Sin fila -> 'NO'.
-- Lee seguridad.Permisos, seguridad.Usuarios, seguridad.UsuarioRoles y seguridad.Roles; sin escrituras.
-- REVERSA: DROP FUNCTION seguridad.nivel_pestana;  (antes, volver a la version anterior de seguridad.verificar_actor, que la llama)
-- ============================================================
CREATE OR ALTER FUNCTION seguridad.nivel_pestana (@usuario_id UNIQUEIDENTIFIER, @pestana VARCHAR(20))
RETURNS VARCHAR(6)
AS
BEGIN
    DECLARE @n VARCHAR(6);
    IF @usuario_id IS NULL OR @pestana IS NULL OR NOT EXISTS (SELECT 1 FROM seguridad.Usuarios WHERE usuario_id = @usuario_id AND activo = 1) RETURN 'NO';

    IF EXISTS (SELECT 1 FROM seguridad.UsuarioRoles ur JOIN seguridad.Roles r ON r.rol_id = ur.rol_id AND r.activo = 1
               WHERE ur.usuario_id = @usuario_id AND r.codigo = 'ADMINISTRADOR') RETURN 'EDITAR';
    IF @pestana = 'ADMINISTRACION' RETURN 'NO';

    SELECT @n = p.nivel FROM seguridad.Permisos p WHERE p.usuario_id = @usuario_id AND p.pestana = @pestana;
    IF @n IS NOT NULL RETURN @n;

    SELECT @n = CASE MAX(CASE p.nivel WHEN 'EDITAR' THEN 2 WHEN 'VER' THEN 1 ELSE 0 END) WHEN 2 THEN 'EDITAR' WHEN 1 THEN 'VER' ELSE NULL END
    FROM seguridad.Permisos p
    JOIN seguridad.UsuarioRoles ur ON ur.rol_id = p.rol_id
    JOIN seguridad.Roles r ON r.rol_id = ur.rol_id AND r.activo = 1
    WHERE ur.usuario_id = @usuario_id AND p.pestana = @pestana;

    RETURN ISNULL(@n, 'NO');
END
GO
GO
