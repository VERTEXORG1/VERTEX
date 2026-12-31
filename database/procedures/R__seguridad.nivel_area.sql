SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__seguridad.nivel_area.sql  (V105)
-- seguridad.nivel_area(@usuario_id, @codigo) -> 'NO' | 'VER' | 'EDITAR': nivel del usuario en un area (planta.Secciones activa), dado por sus ROLES.
--   Excepcion INSUMOS_GAS: si el rol da VER o EDITAR y hay fila del usuario para el area (rol_id NULL), manda la fila (NO, VER o EDITAR).
--   Si el rol no da el area sigue 'NO' aunque haya fila de usuario. La fila se guarda con seguridad.guardar_permiso_area_usuario.
--   Usuario inexistente o inactivo -> 'NO'. ADMINISTRADOR -> 'EDITAR'. Varios roles: el mayor. Sin fila -> 'NO'. En las demas areas las filas de usuario no cuentan.
-- Sin escrituras. REVERSA: DROP FUNCTION seguridad.nivel_area;  (antes, volver atras listar_secciones_permitidas y nivel_efectivo)
-- ============================================================
CREATE OR ALTER FUNCTION seguridad.nivel_area (@usuario_id UNIQUEIDENTIFIER, @codigo VARCHAR(30))
RETURNS VARCHAR(6)
AS
BEGIN
    DECLARE @n INT, @propio VARCHAR(6);
    IF @usuario_id IS NULL OR @codigo IS NULL OR NOT EXISTS (SELECT 1 FROM seguridad.Usuarios WHERE usuario_id = @usuario_id AND activo = 1) RETURN 'NO';

    IF EXISTS (SELECT 1 FROM seguridad.UsuarioRoles ur JOIN seguridad.Roles r ON r.rol_id = ur.rol_id AND r.activo = 1
               WHERE ur.usuario_id = @usuario_id AND r.codigo = 'ADMINISTRADOR') RETURN 'EDITAR';

    SELECT @n = MAX(CASE p.nivel WHEN 'EDITAR' THEN 2 WHEN 'VER' THEN 1 ELSE 0 END)
    FROM seguridad.Permisos p
    JOIN planta.Secciones s ON s.seccion_id = p.seccion_id AND s.activa = 1 AND s.codigo = @codigo
    JOIN seguridad.UsuarioRoles ur ON ur.rol_id = p.rol_id
    JOIN seguridad.Roles r ON r.rol_id = ur.rol_id AND r.activo = 1
    WHERE ur.usuario_id = @usuario_id;

    IF @codigo = 'INSUMOS_GAS' AND @n >= 1
    BEGIN
        SELECT @propio = p.nivel
        FROM seguridad.Permisos p
        JOIN planta.Secciones s ON s.seccion_id = p.seccion_id AND s.activa = 1 AND s.codigo = @codigo
        WHERE p.usuario_id = @usuario_id AND p.rol_id IS NULL;
        IF @propio IS NOT NULL RETURN @propio;
    END

    RETURN CASE @n WHEN 2 THEN 'EDITAR' WHEN 1 THEN 'VER' ELSE 'NO' END;
END
GO
