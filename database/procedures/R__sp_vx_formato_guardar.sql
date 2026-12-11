SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_formato_guardar.sql  (F07, mejora 20; requiere V046)
-- Alta o edicion de un formato (dbo.ProduccionFormatos: ancho_cm x largo_cm; codigo y area_m2 son calculadas).
--   @formato_id NULL = alta; con id = edicion de las medidas.
--   Medidas: @ancho_cm y @largo_cm (1..999), o @formato = "60x60" (misma normalizacion que
--   sp_vx_capacidad_linea_formato_guardar: sin espacios, x, *, signo de multiplicar y "cm"). Si llegan ambas, mandan @ancho_cm/@largo_cm.
--   Unicidad (ancho, largo): 50409. Medidas fuera de 1..999 o ilegibles: 50400. Formato inexistente: 50404.
--   Al editar medidas, el formato no puede estar en uso (ProduccionLotes o CapacidadLineaFormato): 50409.
--   Alta de un formato que ya existe: 50409 (no es idempotente; el alta al vuelo esta en capacidad_linea_formato_guardar).
--   @motivo opcional: si no llega, texto automatico («Formato creado/editado: 60x60»).
-- Solo ADMINISTRADOR o DIRECTOR_PRODUCCION (50403). Audita PROD_FORMATO_GUARDAR con antes/despues.
-- Devuelve: formato_id, formato (codigo), ancho_cm, largo_cm, area_m2, creado (0/1), cambio (0/1).
-- Re-ejecutable (CREATE OR ALTER).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_formato_guardar
    @actor_id    UNIQUEIDENTIFIER,
    @formato_id  INT = NULL,
    @ancho_cm    SMALLINT = NULL,
    @largo_cm    SMALLINT = NULL,
    @formato     NVARCHAR(30) = NULL,
    @ip_origen   VARCHAR(45) = NULL,
    @motivo      NVARCHAR(300) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = ISNULL(CAST(@formato_id AS NVARCHAR(100)), @formato);
    EXEC dbo.sp_vx_actor_produccion_verificar @actor_id, 'PROD_FORMATO_GUARDAR', 'ProduccionFormatos', @id_texto, @ip_origen,
                                              @username OUTPUT, @contexto OUTPUT;

    -- Medidas desde el texto, con la misma normalizacion que capacidad_linea_formato_guardar
    IF @ancho_cm IS NULL AND @largo_cm IS NULL AND @formato IS NOT NULL
    BEGIN
        DECLARE @fmt NVARCHAR(30) = REPLACE(REPLACE(REPLACE(REPLACE(UPPER(@formato), N' ', N''), NCHAR(215), N'X'), N'*', N'X'), N'CM', N'');
        DECLARE @pos INT = CHARINDEX(N'X', @fmt);
        SET @ancho_cm = CASE WHEN @pos > 1 THEN TRY_CAST(LEFT(@fmt, @pos - 1) AS SMALLINT) END;
        SET @largo_cm = CASE WHEN @pos > 1 THEN TRY_CAST(SUBSTRING(@fmt, @pos + 1, 20) AS SMALLINT) END;
        IF @ancho_cm IS NULL OR @largo_cm IS NULL
            THROW 50400, N'Formato no valido (use p. ej. 60x60).', 1;
    END

    IF @formato_id IS NULL AND (@ancho_cm IS NULL OR @largo_cm IS NULL)
        THROW 50400, N'Para crear un formato indica ancho y largo (p. ej. 60x60).', 1;
    IF (@ancho_cm IS NOT NULL AND @ancho_cm NOT BETWEEN 1 AND 999) OR (@largo_cm IS NOT NULL AND @largo_cm NOT BETWEEN 1 AND 999)
        THROW 50400, N'Las medidas deben estar entre 1 y 999 cm.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @id INT = @formato_id, @creado BIT = 0, @cambio BIT = 1, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
        DECLARE @a SMALLINT, @l SMALLINT;

        IF @id IS NOT NULL
        BEGIN
            SELECT @a = ancho_cm, @l = largo_cm FROM dbo.ProduccionFormatos WITH (UPDLOCK, HOLDLOCK) WHERE formato_id = @id;
            IF @a IS NULL
                THROW 50404, N'El formato no existe.', 1;
            SET @ancho_cm = ISNULL(@ancho_cm, @a);
            SET @largo_cm = ISNULL(@largo_cm, @l);
            IF @ancho_cm = @a AND @largo_cm = @l
                SET @cambio = 0;
            ELSE
            BEGIN
                IF EXISTS (SELECT 1 FROM dbo.ProduccionFormatos WHERE ancho_cm = @ancho_cm AND largo_cm = @largo_cm AND formato_id <> @id)
                    THROW 50409, N'Ya existe un formato con esas medidas.', 1;
                IF EXISTS (SELECT 1 FROM dbo.ProduccionLotes WHERE formato_id = @id)
                   OR EXISTS (SELECT 1 FROM dbo.CapacidadLineaFormato WHERE formato_id = @id)
                    THROW 50409, N'El formato esta en uso (lotes o capacidades): no se cambian sus medidas.', 1;
                SET @antes = (SELECT @a AS ancho_cm, @l AS largo_cm FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
                UPDATE dbo.ProduccionFormatos SET ancho_cm = @ancho_cm, largo_cm = @largo_cm WHERE formato_id = @id;
                SET @despues = (SELECT @ancho_cm AS ancho_cm, @largo_cm AS largo_cm FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
            END
        END
        ELSE
        BEGIN
            IF EXISTS (SELECT 1 FROM dbo.ProduccionFormatos WITH (UPDLOCK, HOLDLOCK) WHERE ancho_cm = @ancho_cm AND largo_cm = @largo_cm)
                THROW 50409, N'Ya existe un formato con esas medidas.', 1;
            INSERT INTO dbo.ProduccionFormatos (ancho_cm, largo_cm) VALUES (@ancho_cm, @largo_cm);
            SET @id = SCOPE_IDENTITY(); SET @creado = 1;
            SET @despues = (SELECT @ancho_cm AS ancho_cm, @largo_cm AS largo_cm FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        END

        IF @cambio = 1
        BEGIN
            DECLARE @cod NVARCHAR(12) = (SELECT codigo FROM dbo.ProduccionFormatos WHERE formato_id = @id);
            SET @motivo = ISNULL(@motivo, CASE WHEN @creado = 1 THEN CONCAT(N'Formato creado: ', @cod) ELSE CONCAT(N'Formato editado: ', @cod) END);
            DECLARE @ent NVARCHAR(100) = CAST(@id AS NVARCHAR(100));
            EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'PROD_FORMATO_GUARDAR', 'ProduccionFormatos', @ent,
                                          @antes, @despues, @motivo, @ip_origen;
        END

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH

    SELECT f.formato_id, f.codigo AS formato, f.ancho_cm, f.largo_cm, f.area_m2, @creado AS creado, @cambio AS cambio
    FROM dbo.ProduccionFormatos f WHERE f.formato_id = @id;
END
GO
