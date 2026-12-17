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
-- R__sp_vx_actor_auditar_v2.sql  (F07, esquema v2; auxiliares de los procedimientos _v2 de paros, sesiones y causas)
-- ESCRITA, SIN APLICAR. Dos auxiliares (los procedimientos viejos sp_vx_actor_*_verificar y sp_vx_planta_auditar leen dbo.Usuarios / dbo.Auditoria):
--   dbo.sp_vx_actor_verificar_v2  @roles = codigos de v2.Roles separados por coma (o @pestanas, ver V088 abajo). Usuario activo (v2.Usuarios) con alguno de esos roles activos; si no,
--                                 escribe DENEGADO en v2.Auditoria y lanza 50403. Devuelve username y contexto por OUTPUT.
--   dbo.sp_vx_auditar_v2          escribe una fila EXITO en v2.Auditoria (valor_anterior / valor_nuevo / detalle / motivo).
-- V088 (16/12/2026): parametro nuevo al final @pestanas VARCHAR(200) = NULL (lista de pestanas por comas). NULL = como siempre (lista de roles). Con valor:
--   puede quien tenga nivel EDITAR (dbo.fn_vx_nivel_pestana_v2) en ALGUNA de esas pestanas (el ADMINISTRADOR siempre); @roles se ignora. Denegado igual: DENEGADO + 50403.
--   Los demas llamadores no cambian. Requiere antes R__fn_vx_nivel_pestana_v2.sql.
-- Re-ejecutable. REVERSA: DROP PROCEDURE dbo.sp_vx_actor_verificar_v2; DROP PROCEDURE dbo.sp_vx_auditar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_actor_verificar_v2
    @actor_id   UNIQUEIDENTIFIER,
    @roles      VARCHAR(400),
    @accion     VARCHAR(80),
    @entidad    VARCHAR(50),
    @entidad_id NVARCHAR(400) = NULL,
    @ip_origen  VARCHAR(45)   = NULL,
    @username   NVARCHAR(200) OUTPUT,
    @contexto   VARCHAR(20)   OUTPUT,
    @pestanas   VARCHAR(200)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET @contexto = CASE WHEN DB_NAME() LIKE N'%DEMO' THEN 'DEMO' ELSE 'REAL' END;
    SET @username = NULL;
    DECLARE @puede BIT = 0;
    IF @pestanas IS NULL
    BEGIN
        DECLARE @r TABLE (codigo VARCHAR(50) PRIMARY KEY);
        INSERT INTO @r (codigo) SELECT DISTINCT LTRIM(RTRIM(value)) FROM STRING_SPLIT(@roles, ',') WHERE LTRIM(RTRIM(value)) <> '';

        SELECT @username = u.username, @puede = MAX(CASE WHEN x.codigo IS NOT NULL THEN 1 ELSE 0 END)
        FROM v2.Usuarios u
        LEFT JOIN v2.UsuarioRoles ur ON ur.usuario_id = u.usuario_id
        LEFT JOIN v2.Roles r ON r.rol_id = ur.rol_id AND r.activo = 1
        LEFT JOIN @r x ON x.codigo = r.codigo
        WHERE u.usuario_id = @actor_id AND u.activo = 1
        GROUP BY u.username;
    END
    ELSE
    BEGIN
        SELECT @username = u.username FROM v2.Usuarios u WHERE u.usuario_id = @actor_id AND u.activo = 1;
        IF @username IS NOT NULL AND EXISTS (SELECT 1 FROM STRING_SPLIT(@pestanas, ',') s
                                             WHERE LTRIM(RTRIM(s.value)) <> '' AND dbo.fn_vx_nivel_pestana_v2(@actor_id, UPPER(LTRIM(RTRIM(s.value)))) = 'EDITAR')
            SET @puede = 1;
    END

    IF ISNULL(@puede, 0) = 0
    BEGIN
        INSERT INTO v2.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, ip_origen)
        VALUES (CASE WHEN @username IS NULL THEN NULL ELSE @actor_id END, @username, @accion, @entidad, @entidad_id, 'DENEGADO', @contexto,
                N'Tu rol no puede hacer este cambio.', @ip_origen);
        THROW 50403, N'No tienes permiso para esta accion.', 1;
    END
END
GO

CREATE OR ALTER PROCEDURE dbo.sp_vx_auditar_v2
    @actor_id   UNIQUEIDENTIFIER,
    @username   NVARCHAR(200),
    @contexto   VARCHAR(20),
    @accion     VARCHAR(80),
    @entidad    VARCHAR(50),
    @entidad_id NVARCHAR(400),
    @anterior   NVARCHAR(MAX),
    @nuevo      NVARCHAR(MAX),
    @motivo     NVARCHAR(300),
    @ip_origen  VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    INSERT INTO v2.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, valor_anterior, valor_nuevo, detalle, motivo, ip_origen)
    VALUES (@actor_id, @username, @accion, @entidad, @entidad_id, 'EXITO', @contexto, @anterior, @nuevo, @motivo, @motivo, @ip_origen);
END
GO
