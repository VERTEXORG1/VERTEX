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
-- R__sp_vx_grafica_vista_v2.sql  (F07, esquema v2; pestana Graficas; V059 v2.GraficasGuardadas tipo VISTA)
-- Versiones _v2 de sp_vx_grafica_borrar, sp_vx_grafica_vista_guardar y sp_vx_graficas_listar: las vistas personales viven en v2.GraficasGuardadas con tipo = 'VISTA'
-- (grafica_id conservado). Misma firma y mismas columnas y errores que las viejas (preferencia personal: no se audita). Solo cambia la tabla y el filtro de tipo.
-- V088 (16/12/2026): guardar y borrar vista exigen nivel EDITAR en la pestana GRAFICAS (dbo.sp_vx_actor_verificar_v2 @pestanas; ADMINISTRADOR siempre);
--   sin permiso: DENEGADO en v2.Auditoria y 50403. Requiere antes fn_vx_nivel_pestana_v2 y la nueva sp_vx_actor_verificar_v2. Listar no exige rol (no se toca).
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_grafica_borrar_v2
    @usuario_id UNIQUEIDENTIFIER,
    @grafica_id INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20), @id_texto NVARCHAR(400) = CAST(@grafica_id AS NVARCHAR(20));
    EXEC dbo.sp_vx_actor_verificar_v2 @usuario_id, NULL, 'GRAFICA_VISTA_BORRAR', 'GraficasGuardadas', @id_texto, NULL, @username OUTPUT, @contexto OUTPUT, @pestanas = 'GRAFICAS';
    DELETE FROM v2.GraficasGuardadas WHERE tipo = 'VISTA' AND grafica_id = @grafica_id AND usuario_id = @usuario_id;
    IF @@ROWCOUNT = 0 THROW 50404, N'La vista no existe.', 1;
END
GO

CREATE OR ALTER PROCEDURE dbo.sp_vx_grafica_vista_guardar_v2
    @usuario_id     UNIQUEIDENTIFIER,
    @nombre         NVARCHAR(100),
    @variables_json NVARCHAR(400),
    @desde          DATETIME2(0) = NULL,
    @hasta          DATETIME2(0) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @nombre = LTRIM(RTRIM(@nombre));
    IF @usuario_id IS NULL THROW 50400, N'Falta el usuario.', 1;
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @usuario_id, NULL, 'GRAFICA_VISTA_GUARDAR', 'GraficasGuardadas', NULL, NULL, @username OUTPUT, @contexto OUTPUT, @pestanas = 'GRAFICAS';
    IF @nombre IS NULL OR LEN(@nombre) < 1 OR LEN(@nombre) > 100 THROW 50400, N'El nombre de la vista debe tener entre 1 y 100 caracteres.', 1;
    IF @variables_json IS NULL OR ISJSON(@variables_json) <> 1 THROW 50400, N'variables_json no es un JSON valido.', 1;
    DECLARE @v NVARCHAR(400) = JSON_QUERY(@variables_json, '$.v');
    IF @v IS NULL OR ISJSON(@v) <> 1 OR LEFT(LTRIM(@v), 1) <> N'[' THROW 50400, N'variables_json debe traer $.v como arreglo.', 1;
    DECLARE @n INT = (SELECT COUNT(*) FROM OPENJSON(@v));
    IF @n < 2 OR @n > 4 THROW 50400, N'Una vista lleva de 2 a 4 variables.', 1;
    IF @desde IS NOT NULL AND @hasta IS NOT NULL AND @hasta < @desde THROW 50400, N'El rango de la vista es invalido.', 1;
    DECLARE @id INT;
    BEGIN TRY
        BEGIN TRANSACTION;
        SELECT @id = MIN(g.grafica_id) FROM v2.GraficasGuardadas g WITH (UPDLOCK, HOLDLOCK)
        WHERE g.tipo = 'VISTA' AND g.usuario_id = @usuario_id AND g.nombre COLLATE Latin1_General_100_CI_AS = @nombre COLLATE Latin1_General_100_CI_AS;
        IF @id IS NOT NULL
            UPDATE v2.GraficasGuardadas SET nombre = @nombre, variables_json = @variables_json, rango_desde = @desde, rango_hasta = @hasta, creada_en = SYSUTCDATETIME() WHERE grafica_id = @id;
        ELSE
        BEGIN
            INSERT INTO v2.GraficasGuardadas (tipo, usuario_id, nombre, variables_json, rango_desde, rango_hasta) VALUES ('VISTA', @usuario_id, @nombre, @variables_json, @desde, @hasta);
            SET @id = CAST(SCOPE_IDENTITY() AS INT);
        END
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
    SELECT g.grafica_id, g.nombre, g.variables_json, g.rango_desde, g.rango_hasta, g.creada_en FROM v2.GraficasGuardadas g WHERE g.grafica_id = @id;
END
GO

CREATE OR ALTER PROCEDURE dbo.sp_vx_graficas_listar_v2
    @usuario_id UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    SELECT g.grafica_id, g.nombre, g.variables_json, g.rango_desde, g.rango_hasta, g.creada_en
    FROM v2.GraficasGuardadas g WHERE g.tipo = 'VISTA' AND g.usuario_id = @usuario_id
    ORDER BY g.creada_en DESC, g.grafica_id DESC;
END
GO
