SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_grafica_vista_guardar.sql  (F07 / S4, pestana Graficas; tabla dbo.GraficasGuardadas de V027)
-- Guarda una vista personal de graficas del usuario. Si ya tiene una con ese nombre (sin distinguir mayusculas) la REEMPLAZA
-- (mismo grafica_id, nueva variables_json, rango y creada_en); si no, inserta.
--   @nombre          1-100 caracteres tras recortar espacios (50400 si no).
--   @variables_json  JSON valido con $.v = arreglo de 2 a 4 elementos (50400 si no); maximo 400 caracteres (columna NVARCHAR(400)).
--   @desde, @hasta   rango de la vista (UTC; opcionales).
-- Las vistas son preferencias personales: NO se audita (no hay patron de auditoria para preferencias de interfaz en la base).
-- Devuelve la fila: grafica_id, nombre, variables_json, rango_desde, rango_hasta, creada_en.
-- Re-ejecutable (CREATE OR ALTER).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_grafica_vista_guardar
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
    IF @usuario_id IS NULL
        THROW 50400, N'Falta el usuario.', 1;
    IF @nombre IS NULL OR LEN(@nombre) < 1 OR LEN(@nombre) > 100
        THROW 50400, N'El nombre de la vista debe tener entre 1 y 100 caracteres.', 1;
    IF @variables_json IS NULL OR ISJSON(@variables_json) <> 1
        THROW 50400, N'variables_json no es un JSON valido.', 1;
    DECLARE @v NVARCHAR(400) = JSON_QUERY(@variables_json, '$.v');
    IF @v IS NULL OR ISJSON(@v) <> 1 OR LEFT(LTRIM(@v), 1) <> N'['
        THROW 50400, N'variables_json debe traer $.v como arreglo.', 1;
    DECLARE @n INT = (SELECT COUNT(*) FROM OPENJSON(@v));
    IF @n < 2 OR @n > 4
        THROW 50400, N'Una vista lleva de 2 a 4 variables.', 1;
    IF @desde IS NOT NULL AND @hasta IS NOT NULL AND @hasta < @desde
        THROW 50400, N'El rango de la vista es invalido.', 1;

    DECLARE @id INT;
    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT @id = MIN(g.grafica_id)
        FROM dbo.GraficasGuardadas g WITH (UPDLOCK, HOLDLOCK)
        WHERE g.usuario_id = @usuario_id AND g.nombre COLLATE Latin1_General_100_CI_AS = @nombre COLLATE Latin1_General_100_CI_AS;

        IF @id IS NOT NULL
            UPDATE dbo.GraficasGuardadas
            SET nombre = @nombre, variables_json = @variables_json, rango_desde = @desde, rango_hasta = @hasta,
                creada_en = SYSUTCDATETIME()
            WHERE grafica_id = @id;
        ELSE
        BEGIN
            INSERT INTO dbo.GraficasGuardadas (usuario_id, nombre, variables_json, rango_desde, rango_hasta)
            VALUES (@usuario_id, @nombre, @variables_json, @desde, @hasta);
            SET @id = CAST(SCOPE_IDENTITY() AS INT);
        END

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH

    SELECT g.grafica_id, g.nombre, g.variables_json, g.rango_desde, g.rango_hasta, g.creada_en
    FROM dbo.GraficasGuardadas g WHERE g.grafica_id = @id;
END
GO
