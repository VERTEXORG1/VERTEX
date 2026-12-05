SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_linea_guardar.sql  (F07 · S2 · V017)
-- Alta o edicion de una linea de produccion (2, 6 o 10 por planta: sin tope). Solo administrador (50403).
-- Clave: (@planta_codigo, @codigo). @planta_codigo NULL = la unica planta activa.
-- Al crear: @nombre obligatorio; @numero NULL = el siguiente de la planta (MAX + 1); @area_codigo NULL = el area de
-- otra linea de la planta (50400 si no hay). @lado_codigo = valor de CatalogosValores LADO_PLANTA (50404 si no existe).
-- NULL conserva el valor actual. @motivo obligatorio. Nada cambia: cambio = 0 y no audita.
-- Audita LINEA_GUARDAR. Devuelve: planta_codigo, linea_codigo, linea_id, numero, nombre, area_codigo, lado, centro_costo, activo, creado, cambio.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_linea_guardar
    @actor_id      UNIQUEIDENTIFIER,
    @codigo        VARCHAR(30),
    @planta_codigo VARCHAR(20)   = NULL,
    @numero        TINYINT       = NULL,
    @nombre        NVARCHAR(100) = NULL,
    @area_codigo   VARCHAR(30)   = NULL,
    @lado_codigo   VARCHAR(30)   = NULL,
    @centro_costo  VARCHAR(20)   = NULL,
    @descripcion   NVARCHAR(300) = NULL,
    @activo        BIT           = NULL,
    @motivo        NVARCHAR(300),
    @ip_origen     VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @codigo = UPPER(NULLIF(LTRIM(RTRIM(@codigo)), ''));
    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'LINEA_GUARDAR', 'Lineas', @codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @codigo IS NULL THROW 50400, N'El codigo de la linea es obligatorio.', 1;
    IF @numero IS NOT NULL AND @numero < 1 THROW 50400, N'El numero de la linea debe ser mayor que 0.', 1;
    DECLARE @planta_id UNIQUEIDENTIFIER = dbo.fn_vx_planta_id(@planta_codigo);
    IF @planta_id IS NULL THROW 50404, N'La planta no existe o no se pudo resolver.', 1;

    DECLARE @lado_id SMALLINT = NULL;
    IF @lado_codigo IS NOT NULL
    BEGIN
        SELECT @lado_id = valor_id FROM dbo.CatalogosValores WHERE catalogo = 'LADO_PLANTA' AND codigo = UPPER(LTRIM(RTRIM(@lado_codigo)));
        IF @lado_id IS NULL THROW 50404, N'El lado de planta no existe en el catalogo LADO_PLANTA.', 1;
    END
    DECLARE @area_id UNIQUEIDENTIFIER = NULL;
    IF @area_codigo IS NOT NULL
    BEGIN
        SELECT @area_id = area_id FROM dbo.Areas WHERE planta_id = @planta_id AND codigo = UPPER(LTRIM(RTRIM(@area_codigo)));
        IF @area_id IS NULL THROW 50404, N'El area no existe en la planta.', 1;
    END

    BEGIN TRANSACTION;

    DECLARE @id UNIQUEIDENTIFIER, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
    SELECT @id = linea_id FROM dbo.Lineas WITH (UPDLOCK, HOLDLOCK) WHERE planta_id = @planta_id AND codigo = @codigo;

    IF @id IS NULL
    BEGIN
        IF @nombre IS NULL THROW 50400, N'El nombre de la linea es obligatorio.', 1;
        IF @area_id IS NULL
            SELECT TOP (1) @area_id = area_id FROM dbo.Lineas WHERE planta_id = @planta_id ORDER BY numero;
        IF @area_id IS NULL THROW 50400, N'Indique el area de la linea: la planta no tiene otra linea de la que tomarla.', 1;
        IF @numero IS NULL
            SELECT @numero = ISNULL(MAX(numero), 0) + 1 FROM dbo.Lineas WHERE planta_id = @planta_id;
        IF EXISTS (SELECT 1 FROM dbo.Lineas WHERE planta_id = @planta_id AND numero = @numero)
            THROW 50409, N'Ya existe una linea con ese numero en la planta.', 1;
        SET @creado = 1;
        DECLARE @nueva TABLE (linea_id UNIQUEIDENTIFIER);
        INSERT INTO dbo.Lineas (planta_id, area_id, codigo, nombre, numero)
        OUTPUT inserted.linea_id INTO @nueva VALUES (@planta_id, @area_id, @codigo, @nombre, @numero);
        SELECT @id = linea_id FROM @nueva;
    END
    ELSE
    BEGIN
        IF @numero IS NOT NULL AND EXISTS (SELECT 1 FROM dbo.Lineas WHERE planta_id = @planta_id AND numero = @numero AND linea_id <> @id)
            THROW 50409, N'Ya existe otra linea con ese numero en la planta.', 1;
        SET @antes = (SELECT codigo, numero, nombre, area_id, lado_valor_id, centro_costo, descripcion, activo FROM dbo.Lineas WHERE linea_id = @id
                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    END

    UPDATE dbo.Lineas
    SET nombre = ISNULL(@nombre, nombre), numero = ISNULL(@numero, numero), area_id = ISNULL(@area_id, area_id),
        lado_valor_id = ISNULL(@lado_id, lado_valor_id), centro_costo = ISNULL(@centro_costo, centro_costo),
        descripcion = ISNULL(@descripcion, descripcion), activo = ISNULL(@activo, activo)
    WHERE linea_id = @id;

    SET @despues = (SELECT codigo, numero, nombre, area_id, lado_valor_id, centro_costo, descripcion, activo FROM dbo.Lineas WHERE linea_id = @id
                    FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'LINEA_GUARDAR', 'Lineas', @codigo,
                                      @antes, @despues, @motivo, @ip_origen;

    -- El numero de la linea se copia en CajasInversores.linea (el codigo de la caja se calcula con el): se mantiene al dia
    UPDATE c SET linea = l.numero FROM dbo.CajasInversores c JOIN dbo.Lineas l ON l.linea_id = c.linea_id
    WHERE c.linea_id = @id AND c.linea <> l.numero;

    COMMIT TRANSACTION;

    SELECT p.codigo AS planta_codigo, l.codigo AS linea_codigo, l.linea_id, l.numero, l.nombre, a.codigo AS area_codigo,
           v.codigo AS lado, l.centro_costo, l.activo, @creado AS creado, @cambio AS cambio
    FROM dbo.Lineas l
    JOIN dbo.Plantas p ON p.planta_id = l.planta_id
    JOIN dbo.Areas a ON a.area_id = l.area_id
    LEFT JOIN dbo.CatalogosValores v ON v.valor_id = l.lado_valor_id
    WHERE l.linea_id = @id;
END
GO
