SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__seguridad.nivel_pestana.sql  (V105)
-- seguridad.nivel_pestana(@usuario_id, @pestana) -> 'NO' | 'VER' | 'EDITAR': nivel GUARDADO del usuario en una pestana (sin herencia del rol).
--   1. Usuario inexistente o inactivo -> 'NO'.   2. Rol ADMINISTRADOR (activo) -> 'EDITAR' en todo.
--   3. ADMINISTRACION para cualquiera que no sea administrador -> 'NO'.   4. Fila propia del usuario; sin fila -> 'NO'.
-- Para AUTORIZAR usar seguridad.nivel_efectivo (tope del area del rol). Sin escrituras.
-- REVERSA: volver a la version V088 de este archivo.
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
    RETURN ISNULL(@n, 'NO');
END
GO
