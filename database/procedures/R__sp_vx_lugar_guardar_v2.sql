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
-- R__sp_vx_lugar_guardar_v2.sql  (F07, esquema v2; version de R__sp_vx_lugar_guardar.sql)
-- ESCRITA, SIN APLICAR. Alta o edicion de una ubicacion de planta (antes Lugar; v2.Ubicaciones). Solo ADMINISTRADOR (50403).
--   Identificacion: @lugar_id (edita ese y permite cambiar su @codigo) o (@planta_codigo, @codigo). @padre_codigo ('' = sin padre; no el mismo ni un descendiente, 50400). @tipo_codigo = Catalogos TIPO_LUGAR (50404; obligatorio al crear con @nombre).
--   @linea_codigo liga a un sistema ('' lo desliga). @x_m,@y_m,@ancho_m,@alto_m = plano_x,plano_y,plano_ancho,plano_largo. @motivo obligatorio. Sin cambio: cambio = 0. Audita LUGAR_GUARDAR (entidad Ubicaciones).
-- CAMBIOS DE FIRMA: @lugar_id INT -> SMALLINT (= ubicacion_id). Se QUITAN @caja_codigo y @tramo_codigo (v2.Ubicaciones no tiene caja ni tramo; la caja ya no tiene ubicacion propia). Salida: lugar_id, planta_codigo, codigo, nombre, padre, tipo, linea, activa, creado, cambio (sin caja ni tramo).
-- Requiere R__fn_vx_planta_id_v2 y R__fn_vx_linea_id_v2. REVERSA: DROP PROCEDURE dbo.sp_vx_lugar_guardar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_lugar_guardar_v2
    @actor_id      UNIQUEIDENTIFIER,
    @codigo        VARCHAR(20)   = NULL,
    @lugar_id      SMALLINT      = NULL,
    @planta_codigo VARCHAR(20)   = NULL,
    @padre_codigo  VARCHAR(20)   = NULL,
    @nombre        NVARCHAR(100) = NULL,
    @tipo_codigo   VARCHAR(30)   = NULL,
    @linea_codigo  VARCHAR(30)   = NULL,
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
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20), @clave NVARCHAR(100) = ISNULL(@codigo, CAST(@lugar_id AS NVARCHAR(20)));
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'LUGAR_GUARDAR', 'Ubicaciones', @clave, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @codigo IS NULL AND @lugar_id IS NULL THROW 50400, N'Indique el codigo o el id del lugar.', 1;
    BEGIN TRANSACTION;
    DECLARE @id SMALLINT = NULL, @planta_num TINYINT, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
    IF @lugar_id IS NOT NULL
    BEGIN
        SELECT @id = ubicacion_id, @planta_num = planta_num FROM v2.Ubicaciones WITH (UPDLOCK, HOLDLOCK) WHERE ubicacion_id = @lugar_id;
        IF @id IS NULL THROW 50404, N'El lugar no existe.', 1;
    END
    ELSE
    BEGIN
        SET @planta_num = dbo.fn_vx_planta_id_v2(@planta_codigo);
        IF @planta_num IS NULL THROW 50404, N'La planta no existe o no se pudo resolver.', 1;
        SELECT @id = ubicacion_id FROM v2.Ubicaciones WITH (UPDLOCK, HOLDLOCK) WHERE planta_num = @planta_num AND codigo = @codigo;
    END
    DECLARE @padre_id SMALLINT = NULL, @quita_padre BIT = 0, @tipo VARCHAR(20) = NULL, @sistema_id SMALLINT = NULL, @quita_sistema BIT = 0;
    IF @padre_codigo IS NOT NULL
    BEGIN
        IF LTRIM(RTRIM(@padre_codigo)) = '' SET @quita_padre = 1;
        ELSE
        BEGIN
            SELECT @padre_id = ubicacion_id FROM v2.Ubicaciones WHERE planta_num = @planta_num AND codigo = UPPER(LTRIM(RTRIM(@padre_codigo)));
            IF @padre_id IS NULL THROW 50404, N'El lugar padre no existe en la planta.', 1;
            IF @id IS NOT NULL
            BEGIN
                DECLARE @sube SMALLINT = @padre_id, @vueltas INT = 0;
                WHILE @sube IS NOT NULL AND @vueltas < 100
                BEGIN
                    IF @sube = @id THROW 50400, N'Un lugar no puede quedar dentro de si mismo ni de uno de sus descendientes.', 1;
                    SELECT @sube = padre_id FROM v2.Ubicaciones WHERE ubicacion_id = @sube;
                    SET @vueltas += 1;
                END
            END
        END
    END
    IF @tipo_codigo IS NOT NULL
    BEGIN
        SELECT @tipo = codigo FROM v2.Catalogos WHERE catalogo = 'TIPO_LUGAR' AND codigo = UPPER(LTRIM(RTRIM(@tipo_codigo)));
        IF @tipo IS NULL THROW 50404, N'El tipo de lugar no existe en el catalogo TIPO_LUGAR.', 1;
    END
    IF @linea_codigo IS NOT NULL
    BEGIN
        IF LTRIM(RTRIM(@linea_codigo)) = '' SET @quita_sistema = 1;
        ELSE
        BEGIN
            SET @sistema_id = dbo.fn_vx_linea_id_v2(@planta_num, @linea_codigo);
            IF @sistema_id IS NULL THROW 50404, N'La linea (sistema) no existe en la planta.', 1;
        END
    END
    IF @id IS NULL
    BEGIN
        IF @codigo IS NULL OR @nombre IS NULL OR @tipo IS NULL
            THROW 50400, N'El codigo, el nombre y el tipo del lugar son obligatorios al crearlo.', 1;
        SET @creado = 1;
        DECLARE @nuevo TABLE (id SMALLINT);
        INSERT INTO v2.Ubicaciones (planta_num, codigo, nombre, tipo) OUTPUT inserted.ubicacion_id INTO @nuevo VALUES (@planta_num, @codigo, @nombre, @tipo);
        SELECT @id = id FROM @nuevo;
    END
    ELSE
    BEGIN
        IF @codigo IS NOT NULL AND EXISTS (SELECT 1 FROM v2.Ubicaciones WHERE planta_num = @planta_num AND codigo = @codigo AND ubicacion_id <> @id)
            THROW 50409, N'Ya existe un lugar con ese codigo en la planta.', 1;
        SET @antes = (SELECT codigo, nombre, padre_id, tipo, sistema_id, referencia, plano_x, plano_y, plano_ancho, plano_largo, activa
                      FROM v2.Ubicaciones WHERE ubicacion_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    END
    UPDATE v2.Ubicaciones
    SET codigo = ISNULL(@codigo, codigo), nombre = ISNULL(@nombre, nombre),
        padre_id = CASE WHEN @quita_padre = 1 THEN NULL ELSE ISNULL(@padre_id, padre_id) END,
        tipo = ISNULL(@tipo, tipo),
        sistema_id = CASE WHEN @quita_sistema = 1 THEN NULL ELSE ISNULL(@sistema_id, sistema_id) END,
        referencia = ISNULL(@referencia, referencia), plano_x = ISNULL(@x_m, plano_x), plano_y = ISNULL(@y_m, plano_y),
        plano_ancho = ISNULL(@ancho_m, plano_ancho), plano_largo = ISNULL(@alto_m, plano_largo), activa = ISNULL(@activa, activa)
    WHERE ubicacion_id = @id;
    SET @despues = (SELECT codigo, nombre, padre_id, tipo, sistema_id, referencia, plano_x, plano_y, plano_ancho, plano_largo, activa
                    FROM v2.Ubicaciones WHERE ubicacion_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'LUGAR_GUARDAR', 'Ubicaciones', @clave, @antes, @despues, @motivo, @ip_origen;
    COMMIT TRANSACTION;
    SELECT l.ubicacion_id AS lugar_id, p.codigo AS planta_codigo, l.codigo, l.nombre, pa.codigo AS padre, l.tipo, s.codigo AS linea,
           l.activa, @creado AS creado, @cambio AS cambio
    FROM v2.Ubicaciones l
    JOIN v2.Plantas p ON p.planta_num = l.planta_num
    LEFT JOIN v2.Ubicaciones pa ON pa.ubicacion_id = l.padre_id
    LEFT JOIN v2.Sistemas s ON s.sistema_id = l.sistema_id
    WHERE l.ubicacion_id = @id;
END
GO
SET NOEXEC OFF;
GO
