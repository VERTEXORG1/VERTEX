SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_actor_mantenimiento_verificar.sql  (F07 / S2, V023 y V025)
-- Auxiliar de los procedimientos de paros, ordenes de mantenimiento, personal y repuestos:
-- comprueba que @actor_id es un usuario activo con rol ADMINISTRADOR, ING_MANTENIMIENTO,
-- TECNICO, TECNICO_ELECTRICO, TECNICO_MECANICO o DIRECTOR_PRODUCCION (este ultimo clasifica paros).
-- Si no, escribe DENEGADO en Auditoria y lanza 50403. Devuelve username y contexto por OUTPUT.
-- [S2] Mismo patron que sp_vx_actor_produccion_verificar. Re-ejecutable.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_actor_mantenimiento_verificar
    @actor_id   UNIQUEIDENTIFIER,
    @accion     VARCHAR(80),
    @entidad    VARCHAR(50),
    @entidad_id NVARCHAR(100),
    @ip_origen  VARCHAR(45) = NULL,
    @username   NVARCHAR(50) OUTPUT,
    @contexto   VARCHAR(20)  OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    SET @contexto = CASE WHEN DB_NAME() LIKE N'%DEMO' THEN 'DEMO' ELSE 'REAL' END;
    SET @username = NULL;
    DECLARE @puede BIT = 0;

    SELECT @username = u.username,
           @puede = MAX(CASE WHEN r.codigo IN ('ADMINISTRADOR', 'ING_MANTENIMIENTO', 'TECNICO', 'TECNICO_ELECTRICO',
                                               'TECNICO_MECANICO', 'DIRECTOR_PRODUCCION') THEN 1 ELSE 0 END)
    FROM dbo.Usuarios u
    LEFT JOIN dbo.UsuarioRoles ur ON ur.usuario_id = u.usuario_id
    LEFT JOIN dbo.Roles r         ON r.rol_id = ur.rol_id AND r.activo = 1
    WHERE u.usuario_id = @actor_id AND u.activo = 1
    GROUP BY u.username;

    IF ISNULL(@puede, 0) = 0
    BEGIN
        INSERT INTO dbo.Auditoria
            (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, ip_origen)
        VALUES
            (CASE WHEN @username IS NULL THEN NULL ELSE @actor_id END, @username,
             @accion, @entidad, @entidad_id, 'DENEGADO', @contexto,
             N'Tu rol no puede hacer este cambio de mantenimiento o de paros.', @ip_origen);
        THROW 50403, N'No tienes permiso para esta accion.', 1;
    END
END
GO
