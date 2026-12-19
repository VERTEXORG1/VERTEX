SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__seguridad.tiene_accion.sql  (F07; ESCRITA, SIN APLICAR)
-- seguridad.tiene_accion(@usuario_id, @accion) -> 1 | 0: ¿puede el usuario hacer esa accion (seguridad.Permisos, tipo accion)?
--   1. Usuario inexistente/inactivo -> 0.   2. Rol ADMINISTRADOR activo -> 1.
--   3. Fila propia del usuario con la accion: manda (EDITAR -> 1, NO -> 0).
--   4. Sin fila propia: 1 si algun rol activo suyo tiene la accion en EDITAR.   5. Si no -> 0.
-- Solo lectura. REVERSA: DROP FUNCTION seguridad.tiene_accion;  (antes, volver a la version anterior de mantenimiento.cargar_ordenes_sap)
-- ============================================================
CREATE OR ALTER FUNCTION seguridad.tiene_accion (@usuario_id UNIQUEIDENTIFIER, @accion VARCHAR(50))
RETURNS BIT
AS
BEGIN
    DECLARE @n VARCHAR(6);
    IF @usuario_id IS NULL OR @accion IS NULL OR NOT EXISTS (SELECT 1 FROM seguridad.Usuarios WHERE usuario_id = @usuario_id AND activo = 1) RETURN 0;

    IF EXISTS (SELECT 1 FROM seguridad.UsuarioRoles ur JOIN seguridad.Roles r ON r.rol_id = ur.rol_id AND r.activo = 1
               WHERE ur.usuario_id = @usuario_id AND r.codigo = 'ADMINISTRADOR') RETURN 1;

    SELECT @n = p.nivel FROM seguridad.Permisos p WHERE p.usuario_id = @usuario_id AND p.accion = @accion;
    IF @n IS NOT NULL RETURN CASE WHEN @n = 'EDITAR' THEN 1 ELSE 0 END;

    IF EXISTS (SELECT 1 FROM seguridad.Permisos p
               JOIN seguridad.UsuarioRoles ur ON ur.rol_id = p.rol_id
               JOIN seguridad.Roles r ON r.rol_id = ur.rol_id AND r.activo = 1
               WHERE ur.usuario_id = @usuario_id AND p.accion = @accion AND p.nivel = 'EDITAR') RETURN 1;
    RETURN 0;
END
GO
