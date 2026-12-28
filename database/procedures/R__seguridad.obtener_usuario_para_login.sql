SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__seguridad.obtener_usuario_para_login.sql  (F07, esquema v2; version de R__sp_vx_login_obtener_usuario.sql)
-- ESCRITA, SIN APLICAR. Usuario para el login (por correo o nombre de usuario) o para confirmar su clave (por usuario_id), con su estado de bloqueo.
-- Node compara la clave con bcrypt. Dos resultados, iguales a los del viejo: 1) ip_bloqueada (5 o mas fallos LOGIN/REAUTENTICAR/CAMBIAR_PASSWORD desde @ip_origen en 15 min);
-- 2) 0 o 1 fila (2 si un correo coincide con el usuario de otro: Node la rechaza): usuario_id, username, nombre, email, password_hash, debe_cambiar_password, bloqueado, roles.
-- SIN CAMBIO DE FIRMA (@credencial, @usuario_id, @ip_origen).
-- CAMBIOS: dbo.Usuarios/UsuarioRoles/Roles/Auditoria -> v2.*. El personal esta fusionado en seguridad.Usuarios: solo entra quien tiene puede_entrar = 1 Y password_hash
--   (el tecnico sin cuenta no inicia sesion); el viejo solo pedia activo = 1. contexto/aud: seguridad.Auditoria.
-- REVERSA: DROP PROCEDURE seguridad.obtener_usuario_para_login;
-- ============================================================
CREATE OR ALTER PROCEDURE seguridad.obtener_usuario_para_login
    @credencial NVARCHAR(150)       = NULL,    -- correo o nombre de usuario
    @usuario_id UNIQUEIDENTIFIER    = NULL,    -- en lugar de @credencial
    @ip_origen  VARCHAR(45)         = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @ahora            DATETIME2(3) = SYSUTCDATETIME();
    DECLARE @max_intentos     INT = 5;
    DECLARE @minutos_bloqueo  INT = 15;
    DECLARE @fallos_ip        INT = 0;

    IF @ip_origen IS NOT NULL
        SELECT @fallos_ip = COUNT(*)
        FROM seguridad.Auditoria
        WHERE fecha > DATEADD(MINUTE, -@minutos_bloqueo, @ahora)
          AND accion IN ('LOGIN', 'REAUTENTICAR', 'CAMBIAR_PASSWORD')
          AND resultado = 'FALLO'
          AND ip_origen = @ip_origen;

    SELECT CAST(CASE WHEN @fallos_ip >= @max_intentos THEN 1 ELSE 0 END AS BIT) AS ip_bloqueada;

    SELECT u.usuario_id,
           u.username,
           u.nombre,
           u.email,
           u.password_hash,
           u.debe_cambiar_password,
           CAST(CASE WHEN u.bloqueado_hasta > @ahora THEN 1 ELSE 0 END AS BIT) AS bloqueado,
           STRING_AGG(r.codigo, ',') AS roles
    FROM seguridad.Usuarios u
    LEFT JOIN seguridad.UsuarioRoles ur ON ur.usuario_id = u.usuario_id
    LEFT JOIN seguridad.Roles r         ON r.rol_id = ur.rol_id AND r.activo = 1
    WHERE u.activo = 1
      AND u.retirado_en IS NULL          -- V105
      AND u.puede_entrar = 1
      AND u.password_hash IS NOT NULL
      AND (    (@usuario_id IS NOT NULL AND u.usuario_id = @usuario_id)
            OR (@usuario_id IS NULL AND (u.email = @credencial OR u.username = @credencial)))
    GROUP BY u.usuario_id, u.username, u.nombre, u.email, u.password_hash,
             u.debe_cambiar_password, u.bloqueado_hasta;
END
GO
GO
