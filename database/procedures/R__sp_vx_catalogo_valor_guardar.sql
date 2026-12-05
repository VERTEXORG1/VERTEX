SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_catalogo_valor_guardar.sql  (F07 · S2 · V017)
-- Alta o edicion de un valor de una lista corta (CatalogosValores: LADO_PLANTA, TIPO_LUGAR, ESPECIALIDAD, ...).
-- Solo administrador (50403). Clave: (@catalogo, @codigo). Un catalogo nuevo nace al guardar su primer valor.
-- Al crear: @nombre obligatorio; @orden NULL = el siguiente del catalogo. NULL conserva el valor actual.
-- @motivo obligatorio. Nada cambia: cambio = 0. Audita CATALOGO_VALOR_GUARDAR.
-- Devuelve: valor_id, catalogo, codigo, nombre, orden, activo, creado, cambio.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_catalogo_valor_guardar
    @actor_id  UNIQUEIDENTIFIER,
    @catalogo  VARCHAR(30),
    @codigo    VARCHAR(30),
    @nombre    NVARCHAR(100) = NULL,
    @orden     SMALLINT      = NULL,
    @activo    BIT           = NULL,
    @motivo    NVARCHAR(300),
    @ip_origen VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @catalogo = UPPER(NULLIF(LTRIM(RTRIM(@catalogo)), ''));
    SET @codigo   = UPPER(NULLIF(LTRIM(RTRIM(@codigo)), ''));
    SET @nombre   = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @motivo   = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20), @clave NVARCHAR(100) = CONCAT(@catalogo, N'/', @codigo);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'CATALOGO_VALOR_GUARDAR', 'CatalogosValores', @clave, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @catalogo IS NULL OR @codigo IS NULL THROW 50400, N'El catalogo y el codigo del valor son obligatorios.', 1;

    BEGIN TRANSACTION;

    DECLARE @id SMALLINT, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
    SELECT @id = valor_id FROM dbo.CatalogosValores WITH (UPDLOCK, HOLDLOCK) WHERE catalogo = @catalogo AND codigo = @codigo;

    IF @id IS NULL
    BEGIN
        IF @nombre IS NULL THROW 50400, N'El nombre del valor es obligatorio.', 1;
        IF @orden IS NULL SELECT @orden = ISNULL(MAX(orden), 0) + 1 FROM dbo.CatalogosValores WHERE catalogo = @catalogo;
        SET @creado = 1;
        DECLARE @nuevo TABLE (valor_id SMALLINT);
        INSERT INTO dbo.CatalogosValores (catalogo, codigo, nombre, orden) OUTPUT inserted.valor_id INTO @nuevo VALUES (@catalogo, @codigo, @nombre, @orden);
        SELECT @id = valor_id FROM @nuevo;
    END
    ELSE
        SET @antes = (SELECT catalogo, codigo, nombre, orden, activo FROM dbo.CatalogosValores WHERE valor_id = @id
                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);

    UPDATE dbo.CatalogosValores
    SET nombre = ISNULL(@nombre, nombre), orden = ISNULL(@orden, orden), activo = ISNULL(@activo, activo)
    WHERE valor_id = @id;

    SET @despues = (SELECT catalogo, codigo, nombre, orden, activo FROM dbo.CatalogosValores WHERE valor_id = @id
                    FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'CATALOGO_VALOR_GUARDAR', 'CatalogosValores',
                                      @clave, @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT valor_id, catalogo, codigo, nombre, orden, activo, @creado AS creado, @cambio AS cambio
    FROM dbo.CatalogosValores WHERE valor_id = @id;
END
GO
