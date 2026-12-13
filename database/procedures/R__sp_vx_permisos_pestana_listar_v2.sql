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
-- R__sp_vx_permisos_pestana_listar_v2.sql  (F07, esquema v2; version de sp_vx_permisos_pestana_listar, que vivia en el archivo de guardar). ESCRITA, SIN APLICAR.
-- Matriz usuario x pestana (solo lectura). Misma firma y columnas. v2.Permisos (tipo='pestana', por usuario) + v2.Catalogos PESTANA.
-- Nota: solo permisos directos del usuario (como la vieja); los de rol se resuelven en el backend. REVERSA: DROP PROCEDURE dbo.sp_vx_permisos_pestana_listar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_permisos_pestana_listar_v2
    @usuario_objetivo_id UNIQUEIDENTIFIER = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT u.usuario_id, u.username,
           es_admin = CAST(CASE WHEN EXISTS (SELECT 1 FROM v2.UsuarioRoles ur JOIN v2.Roles r ON r.rol_id = ur.rol_id
                                             WHERE ur.usuario_id = u.usuario_id AND r.codigo = 'ADMINISTRADOR') THEN 1 ELSE 0 END AS BIT),
           c.codigo AS pestana, p.nivel, c.orden
    FROM v2.Usuarios u
    CROSS JOIN v2.Catalogos c
    LEFT JOIN v2.Permisos p ON p.usuario_id = u.usuario_id AND p.tipo = 'pestana' AND p.pestana = c.codigo
    WHERE c.catalogo = 'PESTANA' AND c.activo = 1 AND u.activo = 1 AND (@usuario_objetivo_id IS NULL OR u.usuario_id = @usuario_objetivo_id)
    ORDER BY u.username, c.orden;
END
GO
