SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_actor_produccion_verificar.sql
-- Auxiliar de los procedimientos de la consola: comprueba que quien hace
-- el cambio (@actor_id) es un usuario activo con rol ADMINISTRADOR o DIRECTOR_PRODUCCION
-- (programa de produccion, V015; calendario de lineas y capacidades, V023/V026).
-- Si no, escribe DENEGADO en Auditoria y lanza 50403.
-- Devuelve por OUTPUT el username y el contexto ('DEMO' / 'REAL').
-- [S2] El contexto sale del nombre de la base (termina en DEMO = DEMO; cualquier otra, incluida la de
--      pruebas, = REAL), igual que el resto de los auxiliares.
-- Requiere V007 y V015. Re-ejecutable.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_actor_produccion_verificar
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
           @puede = MAX(CASE WHEN r.codigo IN ('ADMINISTRADOR', 'DIRECTOR_PRODUCCION') THEN 1 ELSE 0 END)
    FROM dbo.Usuarios u
    LEFT JOIN dbo.UsuarioRoles ur ON ur.usuario_id = u.usuario_id
    LEFT JOIN dbo.Roles r         ON r.rol_id = ur.rol_id AND r.activo = 1
    WHERE u.usuario_id = @actor_id AND u.activo = 1
    GROUP BY u.username;

    IF @puede = 0
    BEGIN
        INSERT INTO dbo.Auditoria
            (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, ip_origen)
        VALUES
            (CASE WHEN @username IS NULL THEN NULL ELSE @actor_id END, @username,
             @accion, @entidad, @entidad_id, 'DENEGADO', @contexto,
             N'Solo un administrador o el director de produccion puede hacer este cambio.', @ip_origen);
        THROW 50403, N'No tienes permiso para esta accion.', 1;
    END
END
GO
