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
-- R__sp_vx_login_registrar_resultado_v2.sql  (F07, esquema v2; version de R__sp_vx_login_registrar_resultado.sql)
-- ESCRITA, SIN APLICAR. Registra el resultado de comprobar una clave (login, confirmacion de administrador o cambio de clave) y aplica el bloqueo temporal.
-- Reglas (iguales al viejo): EXITO = intentos 0 y sin bloqueo (en LOGIN, ultimo_acceso); FALLO = intentos + 1, al llegar a 5 bloquea 15 min y vuelve a 0 (un usuario ya
-- bloqueado no alarga su bloqueo); DENEGADO no cambia contadores. Audita siempre en v2.Auditoria con la IP; nunca guarda la clave; un id desconocido se audita como credencial sin usuario.
-- SIN CAMBIO DE FIRMA. Errores: 50400 (resultado o accion no validos).
-- CAMBIOS: dbo.Usuarios/Auditoria -> v2.Usuarios/v2.Auditoria; contexto_bd = 'DEMO' si la base termina en DEMO, si no 'REAL' (igual que sp_vx_actor_verificar_v2).
-- REVERSA: DROP PROCEDURE dbo.sp_vx_login_registrar_resultado_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_login_registrar_resultado_v2
    @usuario_id UNIQUEIDENTIFIER = NULL,          -- NULL: la credencial no es de ningun usuario
    @resultado  VARCHAR(20),                      -- EXITO | FALLO | DENEGADO
    @accion     VARCHAR(80)      = 'LOGIN',       -- LOGIN | REAUTENTICAR | CAMBIAR_PASSWORD
    @ip_origen  VARCHAR(45)      = NULL,
    @motivo     NVARCHAR(200)    = NULL           -- sin datos sensibles
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @resultado NOT IN ('EXITO', 'FALLO', 'DENEGADO')
        THROW 50400, N'Resultado no valido.', 1;
    IF @accion NOT IN ('LOGIN', 'REAUTENTICAR', 'CAMBIAR_PASSWORD')
        THROW 50400, N'Accion no valida.', 1;

    DECLARE @contexto         VARCHAR(20)  = CASE WHEN DB_NAME() LIKE N'%DEMO' THEN 'DEMO' ELSE 'REAL' END;
    DECLARE @ahora            DATETIME2(3) = SYSUTCDATETIME();
    DECLARE @max_intentos     INT = 5;
    DECLARE @minutos_bloqueo  INT = 15;
    DECLARE @username         NVARCHAR(100);
    DECLARE @bloqueado_ahora  BIT = 0;

    BEGIN TRANSACTION;

    IF @usuario_id IS NOT NULL
    BEGIN
        SELECT @username = username
        FROM v2.Usuarios WITH (UPDLOCK, HOLDLOCK)
        WHERE usuario_id = @usuario_id;

        -- Id desconocido: se audita como credencial sin usuario
        IF @username IS NULL SET @usuario_id = NULL;
    END

    IF @usuario_id IS NOT NULL AND @resultado = 'EXITO'
        UPDATE v2.Usuarios
        SET intentos_fallidos = 0,
            bloqueado_hasta   = NULL,
            ultimo_acceso     = CASE WHEN @accion = 'LOGIN' THEN @ahora ELSE ultimo_acceso END
        WHERE usuario_id = @usuario_id;

    IF @usuario_id IS NOT NULL AND @resultado = 'FALLO'
    BEGIN
        UPDATE v2.Usuarios
        SET intentos_fallidos = intentos_fallidos + 1
        WHERE usuario_id = @usuario_id
          AND (bloqueado_hasta IS NULL OR bloqueado_hasta <= @ahora);

        UPDATE v2.Usuarios
        SET @bloqueado_ahora  = 1,
            bloqueado_hasta   = DATEADD(MINUTE, @minutos_bloqueo, @ahora),
            intentos_fallidos = 0
        WHERE usuario_id = @usuario_id
          AND intentos_fallidos >= @max_intentos;
    END

    INSERT INTO v2.Auditoria
        (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, ip_origen)
    VALUES
        (@usuario_id, @username, @accion, 'Usuarios', CAST(@usuario_id AS NVARCHAR(100)), @resultado, @contexto,
         CONCAT(@motivo,
                CASE WHEN @bloqueado_ahora = 1
                     THEN CONCAT(N' Usuario bloqueado ', @minutos_bloqueo, N' minutos.') END),
         @ip_origen);

    COMMIT TRANSACTION;
END
GO
SET NOEXEC OFF;
GO
