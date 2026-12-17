SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'Solo se aplica en VERTEX_V2.', 16, 1);
    SET NOEXEC ON;
END;
GO
-- ============================================================
-- R__fn_vx_nivel_pestana_v2.sql  (permisos por pestana, V088). Aplicada en VERTEX_V2 local el 16/12/2026.
-- dbo.fn_vx_nivel_pestana_v2(@usuario_id, @pestana) -> 'NO' | 'VER' | 'EDITAR': nivel EFECTIVO del usuario en una pestana.
--   1. Usuario inexistente o inactivo -> 'NO'.   2. Rol ADMINISTRADOR (activo) -> 'EDITAR' en todo.
--   3. ADMINISTRACION para cualquiera que no sea administrador -> 'NO' (nunca por matriz).
--   4. Fila propia del usuario en v2.Permisos (pestana) -> manda (aunque sea NO).
--   5. Mayor nivel entre sus roles activos (v2.Permisos con rol_id + pestana).   6. Sin fila -> 'NO'.
-- Lee v2.Permisos, v2.Usuarios, v2.UsuarioRoles y v2.Roles; sin escrituras.
-- REVERSA: DROP FUNCTION dbo.fn_vx_nivel_pestana_v2;  (antes, volver a la version anterior de sp_vx_actor_verificar_v2, que la llama)
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_nivel_pestana_v2 (@usuario_id UNIQUEIDENTIFIER, @pestana VARCHAR(20))
RETURNS VARCHAR(6)
AS
BEGIN
    DECLARE @n VARCHAR(6);
    IF @usuario_id IS NULL OR @pestana IS NULL OR NOT EXISTS (SELECT 1 FROM v2.Usuarios WHERE usuario_id = @usuario_id AND activo = 1) RETURN 'NO';

    IF EXISTS (SELECT 1 FROM v2.UsuarioRoles ur JOIN v2.Roles r ON r.rol_id = ur.rol_id AND r.activo = 1
               WHERE ur.usuario_id = @usuario_id AND r.codigo = 'ADMINISTRADOR') RETURN 'EDITAR';
    IF @pestana = 'ADMINISTRACION' RETURN 'NO';

    SELECT @n = p.nivel FROM v2.Permisos p WHERE p.usuario_id = @usuario_id AND p.pestana = @pestana;
    IF @n IS NOT NULL RETURN @n;

    SELECT @n = CASE MAX(CASE p.nivel WHEN 'EDITAR' THEN 2 WHEN 'VER' THEN 1 ELSE 0 END) WHEN 2 THEN 'EDITAR' WHEN 1 THEN 'VER' ELSE NULL END
    FROM v2.Permisos p
    JOIN v2.UsuarioRoles ur ON ur.rol_id = p.rol_id
    JOIN v2.Roles r ON r.rol_id = ur.rol_id AND r.activo = 1
    WHERE ur.usuario_id = @usuario_id AND p.pestana = @pestana;

    RETURN ISNULL(@n, 'NO');
END
GO
SET NOEXEC OFF;
GO
