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
-- R__sp_vx_password_cambiar_v2.sql  (F07, esquema v2; version de R__sp_vx_password_cambiar.sql)
-- ESCRITA, SIN APLICAR. El usuario cambia su propia clave. Node ya comprobo la clave actual y la politica y envia solo el hash bcrypt nuevo
-- (v2.Usuarios exige $2a$, $2b$ o $argon2: CK_v2_Usuarios_hash). Guarda el hash, quita el cambio obligatorio y el bloqueo, registra password_cambiada_en.
-- Audita CAMBIAR_PASSWORD (sin el hash). Errores: 50404 (usuario no activo o sin acceso).
-- SIN CAMBIO DE FIRMA (@usuario_id, @password_hash, @ip_origen).
-- CAMBIOS: dbo.Usuarios/Auditoria -> v2.*. Solo cambia la clave quien puede entrar (puede_entrar = 1): quien no tiene cuenta (tecnico sin clave) -> 50404.
-- REVERSA: DROP PROCEDURE dbo.sp_vx_password_cambiar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_password_cambiar_v2
    @usuario_id    UNIQUEIDENTIFIER,
    @password_hash NVARCHAR(255),
    @ip_origen     VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @contexto VARCHAR(20)  = CASE WHEN DB_NAME() LIKE N'%DEMO' THEN 'DEMO' ELSE 'REAL' END;
    DECLARE @ahora    DATETIME2(3) = SYSUTCDATETIME();
    DECLARE @username NVARCHAR(100);

    SELECT @username = username FROM v2.Usuarios WHERE usuario_id = @usuario_id AND activo = 1 AND puede_entrar = 1;
    IF @username IS NULL
        THROW 50404, N'Usuario no encontrado.', 1;

    BEGIN TRANSACTION;

    UPDATE v2.Usuarios
    SET password_hash         = @password_hash,
        debe_cambiar_password = 0,
        password_cambiada_en  = @ahora,
        intentos_fallidos     = 0,
        bloqueado_hasta       = NULL
    WHERE usuario_id = @usuario_id;

    INSERT INTO v2.Auditoria
        (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, ip_origen)
    VALUES
        (@usuario_id, @username, 'CAMBIAR_PASSWORD', 'Usuarios', CAST(@usuario_id AS NVARCHAR(100)),
         'EXITO', @contexto, N'El usuario cambio su contrasena.', @ip_origen);

    COMMIT TRANSACTION;
END
GO
SET NOEXEC OFF;
GO
