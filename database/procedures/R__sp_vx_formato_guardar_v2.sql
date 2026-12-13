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
-- R__sp_vx_formato_guardar_v2.sql  (F07, esquema v2; version de R__sp_vx_formato_guardar.sql)
-- ESCRITA, SIN APLICAR. Alta o edicion de un formato (v2.ProduccionFormatos). Misma logica y errores (50400 / 50403 / 50404 / 50409).
-- SIN CAMBIO DE FIRMA (formato_id ya era INT; actor_id sigue guid de v2.Usuarios). Misma salida.
-- CAMBIOS: en v2 codigo y area_m2 son columnas normales (en dbo eran calculadas): el procedimiento las escribe
--   (codigo = ancho + NCHAR(215) + largo; area_m2 = ancho x largo / 10000). Uso: v2.ProduccionLotes y v2.CapacidadFormato.
--   Roles: dbo.sp_vx_actor_verificar_v2 (ADMINISTRADOR, DIRECTOR_PRODUCCION); auditoria: dbo.sp_vx_auditar_v2 (PROD_FORMATO_GUARDAR).
-- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_formato_guardar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_formato_guardar_v2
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

    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20), @id_texto NVARCHAR(400) = ISNULL(CAST(@formato_id AS NVARCHAR(100)), @formato);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR,DIRECTOR_PRODUCCION', 'PROD_FORMATO_GUARDAR', 'ProduccionFormatos', @id_texto, @ip_origen,
                                      @username OUTPUT, @contexto OUTPUT;

    -- Medidas desde el texto (60x60; acepta x, *, signo de multiplicar y "cm")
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
            SELECT @a = ancho_cm, @l = largo_cm FROM v2.ProduccionFormatos WITH (UPDLOCK, HOLDLOCK) WHERE formato_id = @id;
            IF @a IS NULL
                THROW 50404, N'El formato no existe.', 1;
            SET @ancho_cm = ISNULL(@ancho_cm, @a);
            SET @largo_cm = ISNULL(@largo_cm, @l);
            IF @ancho_cm = @a AND @largo_cm = @l
                SET @cambio = 0;
            ELSE
            BEGIN
                IF EXISTS (SELECT 1 FROM v2.ProduccionFormatos WHERE ancho_cm = @ancho_cm AND largo_cm = @largo_cm AND formato_id <> @id)
                    THROW 50409, N'Ya existe un formato con esas medidas.', 1;
                IF EXISTS (SELECT 1 FROM v2.ProduccionLotes WHERE formato_id = @id)
                   OR EXISTS (SELECT 1 FROM v2.CapacidadFormato WHERE formato_id = @id)
                    THROW 50409, N'El formato esta en uso (lotes o capacidades): no se cambian sus medidas.', 1;
                SET @antes = (SELECT @a AS ancho_cm, @l AS largo_cm FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
                UPDATE v2.ProduccionFormatos
                SET ancho_cm = @ancho_cm, largo_cm = @largo_cm,
                    codigo   = CAST(CAST(@ancho_cm AS VARCHAR(5)) + NCHAR(215) + CAST(@largo_cm AS VARCHAR(5)) AS NVARCHAR(24)),
                    area_m2  = CAST(@ancho_cm * @largo_cm / 10000.0 AS DECIMAL(9, 4))
                WHERE formato_id = @id;
                SET @despues = (SELECT @ancho_cm AS ancho_cm, @largo_cm AS largo_cm FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
            END
        END
        ELSE
        BEGIN
            IF EXISTS (SELECT 1 FROM v2.ProduccionFormatos WITH (UPDLOCK, HOLDLOCK) WHERE ancho_cm = @ancho_cm AND largo_cm = @largo_cm)
                THROW 50409, N'Ya existe un formato con esas medidas.', 1;
            INSERT INTO v2.ProduccionFormatos (ancho_cm, largo_cm, codigo, area_m2)
            VALUES (@ancho_cm, @largo_cm,
                    CAST(CAST(@ancho_cm AS VARCHAR(5)) + NCHAR(215) + CAST(@largo_cm AS VARCHAR(5)) AS NVARCHAR(24)),
                    CAST(@ancho_cm * @largo_cm / 10000.0 AS DECIMAL(9, 4)));
            SET @id = SCOPE_IDENTITY(); SET @creado = 1;
            SET @despues = (SELECT @ancho_cm AS ancho_cm, @largo_cm AS largo_cm FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        END

        IF @cambio = 1
        BEGIN
            DECLARE @cod NVARCHAR(24) = (SELECT codigo FROM v2.ProduccionFormatos WHERE formato_id = @id);
            SET @motivo = ISNULL(@motivo, CASE WHEN @creado = 1 THEN CONCAT(N'Formato creado: ', @cod) ELSE CONCAT(N'Formato editado: ', @cod) END);
            DECLARE @ent NVARCHAR(400) = CAST(@id AS NVARCHAR(100));
            EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'PROD_FORMATO_GUARDAR', 'ProduccionFormatos', @ent,
                                      @antes, @despues, @motivo, @ip_origen;
        END

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH

    SELECT f.formato_id, f.codigo AS formato, f.ancho_cm, f.largo_cm, f.area_m2, @creado AS creado, @cambio AS cambio
    FROM v2.ProduccionFormatos f WHERE f.formato_id = @id;
END
GO
SET NOEXEC OFF;
GO
