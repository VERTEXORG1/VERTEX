SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__seguridad.listar_permisos_pestana.sql  (F07, esquema v2; version de sp_vx_permisos_pestana_listar, que vivia en el archivo de guardar). ESCRITA, SIN APLICAR.
-- Matriz usuario x pestana (solo lectura). Misma firma y columnas. seguridad.Permisos (tipo='pestana', por usuario) + sistema.Catalogos PESTANA.
-- Nota: solo permisos directos del usuario (como la vieja); los de rol se resuelven en el backend. REVERSA: DROP PROCEDURE seguridad.listar_permisos_pestana;
-- ============================================================
CREATE OR ALTER PROCEDURE seguridad.listar_permisos_pestana
    @usuario_objetivo_id UNIQUEIDENTIFIER = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT u.usuario_id, u.username,
           es_admin = CAST(CASE WHEN EXISTS (SELECT 1 FROM seguridad.UsuarioRoles ur JOIN seguridad.Roles r ON r.rol_id = ur.rol_id
                                             WHERE ur.usuario_id = u.usuario_id AND r.codigo = 'ADMINISTRADOR') THEN 1 ELSE 0 END AS BIT),
           c.codigo AS pestana, p.nivel, c.orden
    FROM seguridad.Usuarios u
    CROSS JOIN sistema.Catalogos c
    LEFT JOIN seguridad.Permisos p ON p.usuario_id = u.usuario_id AND p.tipo = 'pestana' AND p.pestana = c.codigo
    WHERE c.catalogo = 'PESTANA' AND c.activo = 1 AND u.activo = 1 AND (@usuario_objetivo_id IS NULL OR u.usuario_id = @usuario_objetivo_id)
    ORDER BY u.username, c.orden;
END
GO
