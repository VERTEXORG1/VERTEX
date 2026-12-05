SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_lugar_guardar.sql  (F07 · S2 · V024, C3-1)
-- Alta o edicion de un lugar de la planta (arbol Cucuta > Lineas > Linea n; Fuera de linea > Banco 1, Banco 2, Disponibles ...).
-- Boton «+ Lugar». Solo administrador (50403).
--   - Identificacion: @lugar_id (edita ese lugar y permite cambiar su @codigo) o (@planta_codigo, @codigo).
--   - @padre_codigo: codigo del lugar padre en la misma planta ('' = sin padre); no puede ser el mismo lugar ni un descendiente (50400).
--   - @tipo_codigo: valor de CatalogosValores TIPO_LUGAR (50404 si no existe); obligatorio al crear, junto con @nombre.
--   - @linea_codigo, @caja_codigo y @tramo_codigo ligan el lugar a esos objetos ('' los desliga). El tramo pide linea (la indicada o la ya ligada).
--   - x_m, y_m, ancho_m, alto_m: medidas del plano (metros). NULL conserva el valor actual. @activa = 0 desactiva el lugar.
--   - @motivo obligatorio (50400). Nada cambia: cambio = 0. Audita LUGAR_GUARDAR.
-- Devuelve: lugar_id, planta_codigo, codigo, nombre, padre, tipo, linea, caja, tramo, activa, creado (0/1), cambio (0/1).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_lugar_guardar
    @actor_id      UNIQUEIDENTIFIER,
    @codigo        VARCHAR(20)   = NULL,
    @lugar_id      INT           = NULL,
    @planta_codigo VARCHAR(20)   = NULL,
    @padre_codigo  VARCHAR(20)   = NULL,
    @nombre        NVARCHAR(100) = NULL,
    @tipo_codigo   VARCHAR(30)   = NULL,
    @linea_codigo  VARCHAR(30)   = NULL,
    @caja_codigo   VARCHAR(8)    = NULL,
    @tramo_codigo  VARCHAR(20)   = NULL,
    @referencia    NVARCHAR(200) = NULL,
    @x_m           DECIMAL(7, 2) = NULL,
    @y_m           DECIMAL(7, 2) = NULL,
    @ancho_m       DECIMAL(7, 2) = NULL,
    @alto_m        DECIMAL(7, 2) = NULL,
    @activa        BIT           = NULL,
    @motivo        NVARCHAR(300),
    @ip_origen     VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @codigo = UPPER(NULLIF(LTRIM(RTRIM(@codigo)), ''));
    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20), @clave NVARCHAR(100) = ISNULL(@codigo, CAST(@lugar_id AS NVARCHAR(20)));
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'LUGAR_GUARDAR', 'Lugares', @clave, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @codigo IS NULL AND @lugar_id IS NULL THROW 50400, N'Indique el codigo o el id del lugar.', 1;

    BEGIN TRANSACTION;

    DECLARE @id INT = NULL, @planta_id UNIQUEIDENTIFIER, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX), @linea_ant UNIQUEIDENTIFIER;
    IF @lugar_id IS NOT NULL
    BEGIN
        SELECT @id = lugar_id, @planta_id = planta_id, @linea_ant = linea_id FROM dbo.Lugares WITH (UPDLOCK, HOLDLOCK) WHERE lugar_id = @lugar_id;
        IF @id IS NULL THROW 50404, N'El lugar no existe.', 1;
    END
    ELSE
    BEGIN
        SET @planta_id = dbo.fn_vx_planta_id(@planta_codigo);
        IF @planta_id IS NULL THROW 50404, N'La planta no existe o no se pudo resolver.', 1;
        SELECT @id = lugar_id, @linea_ant = linea_id FROM dbo.Lugares WITH (UPDLOCK, HOLDLOCK) WHERE planta_id = @planta_id AND codigo = @codigo;
    END

    -- Referencias
    DECLARE @padre_id INT = NULL, @quita_padre BIT = 0, @tipo_id SMALLINT = NULL, @linea_id UNIQUEIDENTIFIER = NULL, @quita_linea BIT = 0,
            @caja_id UNIQUEIDENTIFIER = NULL, @quita_caja BIT = 0, @tramo_id INT = NULL, @quita_tramo BIT = 0;
    IF @padre_codigo IS NOT NULL
    BEGIN
        IF LTRIM(RTRIM(@padre_codigo)) = '' SET @quita_padre = 1;
        ELSE
        BEGIN
            SELECT @padre_id = lugar_id FROM dbo.Lugares WHERE planta_id = @planta_id AND codigo = UPPER(LTRIM(RTRIM(@padre_codigo)));
            IF @padre_id IS NULL THROW 50404, N'El lugar padre no existe en la planta.', 1;
            IF @id IS NOT NULL
            BEGIN
                DECLARE @sube INT = @padre_id, @vueltas INT = 0;
                WHILE @sube IS NOT NULL AND @vueltas < 100
                BEGIN
                    IF @sube = @id THROW 50400, N'Un lugar no puede quedar dentro de si mismo ni de uno de sus descendientes.', 1;
                    SELECT @sube = padre_lugar_id FROM dbo.Lugares WHERE lugar_id = @sube;
                    SET @vueltas += 1;
                END
            END
        END
    END
    IF @tipo_codigo IS NOT NULL
    BEGIN
        SELECT @tipo_id = valor_id FROM dbo.CatalogosValores WHERE catalogo = 'TIPO_LUGAR' AND codigo = UPPER(LTRIM(RTRIM(@tipo_codigo)));
        IF @tipo_id IS NULL THROW 50404, N'El tipo de lugar no existe en el catalogo TIPO_LUGAR.', 1;
    END
    IF @linea_codigo IS NOT NULL
    BEGIN
        IF LTRIM(RTRIM(@linea_codigo)) = '' SET @quita_linea = 1;
        ELSE
        BEGIN
            SET @linea_id = dbo.fn_vx_linea_id(@planta_id, @linea_codigo);
            IF @linea_id IS NULL THROW 50404, N'La linea no existe en la planta.', 1;
        END
    END
    IF @caja_codigo IS NOT NULL
    BEGIN
        IF LTRIM(RTRIM(@caja_codigo)) = '' SET @quita_caja = 1;
        ELSE
        BEGIN
            SELECT @caja_id = c.caja_id FROM dbo.CajasInversores c JOIN dbo.Lineas l ON l.linea_id = c.linea_id
            WHERE l.planta_id = @planta_id AND c.codigo = UPPER(LTRIM(RTRIM(@caja_codigo)));
            IF @caja_id IS NULL THROW 50404, N'La caja no existe en la planta.', 1;
        END
    END
    IF @tramo_codigo IS NOT NULL
    BEGIN
        IF LTRIM(RTRIM(@tramo_codigo)) = '' SET @quita_tramo = 1;
        ELSE
        BEGIN
            DECLARE @linea_tramo UNIQUEIDENTIFIER = CASE WHEN @quita_linea = 1 THEN NULL ELSE ISNULL(@linea_id, @linea_ant) END;
            IF @linea_tramo IS NULL THROW 50400, N'Para ligar un tramo indique la linea del tramo.', 1;
            SELECT @tramo_id = tramo_id FROM dbo.TramosLinea WHERE linea_id = @linea_tramo AND codigo = UPPER(LTRIM(RTRIM(@tramo_codigo)));
            IF @tramo_id IS NULL THROW 50404, N'El tramo no existe en esa linea.', 1;
        END
    END

    IF @id IS NULL
    BEGIN
        IF @codigo IS NULL OR @nombre IS NULL OR @tipo_id IS NULL
            THROW 50400, N'El codigo, el nombre y el tipo del lugar son obligatorios al crearlo.', 1;
        SET @creado = 1;
        DECLARE @nuevo TABLE (id INT);
        INSERT INTO dbo.Lugares (planta_id, codigo, nombre, tipo_valor_id) OUTPUT inserted.lugar_id INTO @nuevo VALUES (@planta_id, @codigo, @nombre, @tipo_id);
        SELECT @id = id FROM @nuevo;
    END
    ELSE
    BEGIN
        IF @codigo IS NOT NULL AND EXISTS (SELECT 1 FROM dbo.Lugares WHERE planta_id = @planta_id AND codigo = @codigo AND lugar_id <> @id)
            THROW 50409, N'Ya existe un lugar con ese codigo en la planta.', 1;
        SET @antes = (SELECT codigo, nombre, padre_lugar_id, tipo_valor_id, linea_id, caja_id, tramo_id, referencia, x_m, y_m, ancho_m, alto_m, activa
                      FROM dbo.Lugares WHERE lugar_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    END

    UPDATE dbo.Lugares
    SET codigo = ISNULL(@codigo, codigo), nombre = ISNULL(@nombre, nombre),
        padre_lugar_id = CASE WHEN @quita_padre = 1 THEN NULL ELSE ISNULL(@padre_id, padre_lugar_id) END,
        tipo_valor_id = ISNULL(@tipo_id, tipo_valor_id),
        linea_id = CASE WHEN @quita_linea = 1 THEN NULL ELSE ISNULL(@linea_id, linea_id) END,
        caja_id = CASE WHEN @quita_caja = 1 THEN NULL ELSE ISNULL(@caja_id, caja_id) END,
        tramo_id = CASE WHEN @quita_tramo = 1 THEN NULL ELSE ISNULL(@tramo_id, tramo_id) END,
        referencia = ISNULL(@referencia, referencia), x_m = ISNULL(@x_m, x_m), y_m = ISNULL(@y_m, y_m),
        ancho_m = ISNULL(@ancho_m, ancho_m), alto_m = ISNULL(@alto_m, alto_m), activa = ISNULL(@activa, activa)
    WHERE lugar_id = @id;

    SET @despues = (SELECT codigo, nombre, padre_lugar_id, tipo_valor_id, linea_id, caja_id, tramo_id, referencia, x_m, y_m, ancho_m, alto_m, activa
                    FROM dbo.Lugares WHERE lugar_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'LUGAR_GUARDAR', 'Lugares', @clave,
                                      @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT l.lugar_id, p.codigo AS planta_codigo, l.codigo, l.nombre, pa.codigo AS padre, v.codigo AS tipo, li.codigo AS linea,
           c.codigo AS caja, t.codigo AS tramo, l.activa, @creado AS creado, @cambio AS cambio
    FROM dbo.Lugares l
    JOIN dbo.Plantas p ON p.planta_id = l.planta_id
    JOIN dbo.CatalogosValores v ON v.valor_id = l.tipo_valor_id
    LEFT JOIN dbo.Lugares pa ON pa.lugar_id = l.padre_lugar_id
    LEFT JOIN dbo.Lineas li ON li.linea_id = l.linea_id
    LEFT JOIN dbo.CajasInversores c ON c.caja_id = l.caja_id
    LEFT JOIN dbo.TramosLinea t ON t.tramo_id = l.tramo_id
    WHERE l.lugar_id = @id;
END
GO
