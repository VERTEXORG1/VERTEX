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
-- R__sp_vx_usuario_area_asignar_v2.sql  (F07, esquema v2; version de R__sp_vx_usuario_area_asignar.sql). ESCRITA, SIN APLICAR.
-- Asigna / quita una SECCION (antes "area") a un usuario: fila v2.Permisos (tipo es columna calculada: 'seccion'), nivel 'VER' (quitar = borrar la fila; quedar sin ninguna = no ve nada, salvo ADMINISTRADOR).
-- CAMBIOS: Areas -> v2.Secciones (@area_codigo = Secciones.codigo); UsuarioAreas -> v2.Permisos. NUEVO @planta_num TINYINT = NULL (solo si el codigo se repite en varias plantas).
-- Solo ADMINISTRADOR. Auditoria entidad Permisos. REVERSA: DROP PROCEDURE dbo.sp_vx_usuario_area_asignar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_usuario_area_asignar_v2
    @actor_id    UNIQUEIDENTIFIER,
    @username    NVARCHAR(50),
    @area_codigo VARCHAR(30),
    @motivo      NVARCHAR(300),
    @quitar      BIT         = 0,
    @ip_origen   VARCHAR(45) = NULL,
    @planta_num  TINYINT     = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @username    = LTRIM(RTRIM(@username));
    SET @area_codigo = UPPER(LTRIM(RTRIM(@area_codigo)));
    SET @motivo      = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @actor_nombre NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'USUARIO_AREA_ASIGNAR', 'Permisos', @username, @ip_origen, @actor_nombre OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    DECLARE @usuario_id UNIQUEIDENTIFIER = (SELECT usuario_id FROM v2.Usuarios WHERE username = @username);
    IF @usuario_id IS NULL THROW 50404, N'El usuario no existe.', 1;
    DECLARE @n INT = (SELECT COUNT(*) FROM v2.Secciones WHERE codigo = @area_codigo AND (@planta_num IS NULL OR planta_num = @planta_num));
    IF @n = 0 THROW 50404, N'La seccion no existe.', 1;
    IF @n > 1 THROW 50400, N'El codigo de seccion existe en varias plantas: indica la planta.', 1;
    DECLARE @seccion_id TINYINT = (SELECT seccion_id FROM v2.Secciones WHERE codigo = @area_codigo AND (@planta_num IS NULL OR planta_num = @planta_num));

    BEGIN TRANSACTION;
    DECLARE @ya BIT = CASE WHEN EXISTS (SELECT 1 FROM v2.Permisos WITH (UPDLOCK, HOLDLOCK)
                                        WHERE usuario_id = @usuario_id AND tipo = 'seccion' AND seccion_id = @seccion_id AND nivel = 'VER') THEN 1 ELSE 0 END;
    IF @ya = (CASE WHEN @quitar = 1 THEN 0 ELSE 1 END)
    BEGIN
        COMMIT TRANSACTION;
        SELECT @username AS username, @area_codigo AS area, @ya AS asignada, CAST(0 AS BIT) AS cambio;
        RETURN;
    END

    IF @quitar = 1
        DELETE FROM v2.Permisos WHERE usuario_id = @usuario_id AND tipo = 'seccion' AND seccion_id = @seccion_id;
    ELSE
    BEGIN
        -- una fila NO previa de la misma seccion pasa a VER; si no hay, se inserta
        UPDATE v2.Permisos SET nivel = 'VER', cambiado_por = @actor_id, cambiado_en = SYSUTCDATETIME()
        WHERE usuario_id = @usuario_id AND tipo = 'seccion' AND seccion_id = @seccion_id;
        IF @@ROWCOUNT = 0
            INSERT INTO v2.Permisos (usuario_id, seccion_id, nivel, cambiado_por, cambiado_en)
            VALUES (@usuario_id, @seccion_id, 'VER', @actor_id, SYSUTCDATETIME());
    END

    DECLARE @antes NVARCHAR(MAX) = (SELECT @username AS username, @area_codigo AS area, @ya AS asignada FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @despues NVARCHAR(MAX) = (SELECT @username AS username, @area_codigo AS area, CAST(CASE WHEN @quitar = 1 THEN 0 ELSE 1 END AS BIT) AS asignada FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @ent NVARCHAR(200) = @username + N'/' + @area_codigo;
    EXEC dbo.sp_vx_auditar_v2 @actor_id, @actor_nombre, @contexto, 'USUARIO_AREA_ASIGNAR', 'Permisos', @ent, @antes, @despues, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT @username AS username, @area_codigo AS area, CAST(CASE WHEN @quitar = 1 THEN 0 ELSE 1 END AS BIT) AS asignada, CAST(1 AS BIT) AS cambio;
END
GO
