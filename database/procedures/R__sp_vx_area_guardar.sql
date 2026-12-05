SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_area_guardar.sql  (F07 · S2 · V017)
-- Alta o edicion de un area de la planta (PASTA, ESMALTE, LINEAS, ...). Solo administrador (50403).
-- Clave: (@planta_codigo, @codigo). @planta_codigo NULL = la unica planta activa (50404 si no se puede resolver).
-- Al crear, @nombre obligatorio. NULL conserva el valor actual. @motivo obligatorio. Nada cambia: cambio = 0.
-- Audita AREA_GUARDAR. Devuelve: planta_codigo, area_codigo, nombre, activo, tiene_totalizador, creado, cambio.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_area_guardar
    @actor_id          UNIQUEIDENTIFIER,
    @codigo            VARCHAR(30),
    @planta_codigo     VARCHAR(20)   = NULL,
    @nombre            NVARCHAR(100) = NULL,
    @descripcion       NVARCHAR(300) = NULL,
    @activo            BIT           = NULL,
    @tiene_totalizador BIT           = NULL,
    @motivo            NVARCHAR(300),
    @ip_origen         VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @codigo = UPPER(NULLIF(LTRIM(RTRIM(@codigo)), ''));
    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'AREA_GUARDAR', 'Areas', @codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @codigo IS NULL THROW 50400, N'El codigo del area es obligatorio.', 1;
    DECLARE @planta_id UNIQUEIDENTIFIER = dbo.fn_vx_planta_id(@planta_codigo);
    IF @planta_id IS NULL THROW 50404, N'La planta no existe o no se pudo resolver.', 1;

    BEGIN TRANSACTION;

    DECLARE @id UNIQUEIDENTIFIER, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
    SELECT @id = area_id FROM dbo.Areas WITH (UPDLOCK, HOLDLOCK) WHERE planta_id = @planta_id AND codigo = @codigo;

    IF @id IS NULL
    BEGIN
        IF @nombre IS NULL THROW 50400, N'El nombre del area es obligatorio.', 1;
        SET @creado = 1;
        DECLARE @nueva TABLE (area_id UNIQUEIDENTIFIER);
        INSERT INTO dbo.Areas (planta_id, codigo, nombre) OUTPUT inserted.area_id INTO @nueva VALUES (@planta_id, @codigo, @nombre);
        SELECT @id = area_id FROM @nueva;
    END
    ELSE
        SET @antes = (SELECT codigo, nombre, descripcion, activo, tiene_totalizador FROM dbo.Areas WHERE area_id = @id
                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);

    UPDATE dbo.Areas
    SET nombre = ISNULL(@nombre, nombre), descripcion = ISNULL(@descripcion, descripcion),
        activo = ISNULL(@activo, activo), tiene_totalizador = ISNULL(@tiene_totalizador, tiene_totalizador)
    WHERE area_id = @id;

    SET @despues = (SELECT codigo, nombre, descripcion, activo, tiene_totalizador FROM dbo.Areas WHERE area_id = @id
                    FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'AREA_GUARDAR', 'Areas', @codigo,
                                      @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT p.codigo AS planta_codigo, a.codigo AS area_codigo, a.nombre, a.activo, a.tiene_totalizador, @creado AS creado, @cambio AS cambio
    FROM dbo.Areas a JOIN dbo.Plantas p ON p.planta_id = a.planta_id WHERE a.area_id = @id;
END
GO
