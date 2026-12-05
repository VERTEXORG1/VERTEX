SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_codigo_falla_guardar.sql  (F07 · S2 · V018)
-- Alta o edicion de un codigo de falla o alarma de un modelo de inversor (oC, ov, Uv, ...). Solo administrador (50403).
-- Clave: (@marca, @modelo, @sigla). Al crear: @descripcion, @grupo (SOBRECORRIENTE, TENSION, TERMICA, SOBRECARGA,
-- COMUNICACION, OTRA) y @es_alarma obligatorios. NULL conserva. @motivo obligatorio. Nada cambia: cambio = 0.
-- Audita CODIGO_FALLA_GUARDAR. Devuelve: codigo_falla_id, marca, modelo, sigla, descripcion, grupo, es_alarma, valor_registro, creado, cambio.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_codigo_falla_guardar
    @actor_id       UNIQUEIDENTIFIER,
    @marca          NVARCHAR(60),
    @modelo         NVARCHAR(60),
    @sigla          VARCHAR(8),
    @descripcion    NVARCHAR(200) = NULL,
    @grupo          VARCHAR(14)   = NULL,
    @es_alarma      BIT           = NULL,
    @valor_registro SMALLINT      = NULL,
    @motivo         NVARCHAR(300),
    @ip_origen      VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @marca = NULLIF(LTRIM(RTRIM(@marca)), N'');
    SET @modelo = NULLIF(LTRIM(RTRIM(@modelo)), N'');
    SET @sigla = NULLIF(LTRIM(RTRIM(@sigla)), '');
    SET @grupo = UPPER(NULLIF(LTRIM(RTRIM(@grupo)), ''));
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20), @clave NVARCHAR(100) = CONCAT(@marca, N' ', @modelo, N'/', @sigla);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'CODIGO_FALLA_GUARDAR', 'CodigosFallaInversor', @clave, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @sigla IS NULL THROW 50400, N'La sigla de la falla es obligatoria.', 1;
    IF @grupo IS NOT NULL AND @grupo NOT IN ('SOBRECORRIENTE', 'TENSION', 'TERMICA', 'SOBRECARGA', 'COMUNICACION', 'OTRA')
        THROW 50400, N'Grupo de falla no valido.', 1;
    DECLARE @modelo_id SMALLINT = (SELECT modelo_inversor_id FROM dbo.ModelosInversor WHERE marca = @marca AND modelo = @modelo);
    IF @modelo_id IS NULL THROW 50404, N'El modelo de inversor no existe.', 1;

    BEGIN TRANSACTION;

    DECLARE @id SMALLINT, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
    SELECT @id = codigo_falla_id FROM dbo.CodigosFallaInversor WITH (UPDLOCK, HOLDLOCK) WHERE modelo_inversor_id = @modelo_id AND sigla = @sigla;

    IF @id IS NULL
    BEGIN
        IF @descripcion IS NULL OR @grupo IS NULL OR @es_alarma IS NULL
            THROW 50400, N'La descripcion, el grupo y si es alarma son obligatorios al crear una falla.', 1;
        SET @creado = 1;
        DECLARE @nuevo TABLE (id SMALLINT);
        INSERT INTO dbo.CodigosFallaInversor (modelo_inversor_id, sigla, descripcion, grupo, es_alarma)
        OUTPUT inserted.codigo_falla_id INTO @nuevo VALUES (@modelo_id, @sigla, @descripcion, @grupo, @es_alarma);
        SELECT @id = id FROM @nuevo;
    END
    ELSE
        SET @antes = (SELECT sigla, descripcion, grupo, es_alarma, valor_registro FROM dbo.CodigosFallaInversor WHERE codigo_falla_id = @id
                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);

    UPDATE dbo.CodigosFallaInversor
    SET descripcion = ISNULL(@descripcion, descripcion), grupo = ISNULL(@grupo, grupo), es_alarma = ISNULL(@es_alarma, es_alarma),
        valor_registro = ISNULL(@valor_registro, valor_registro)
    WHERE codigo_falla_id = @id;

    SET @despues = (SELECT sigla, descripcion, grupo, es_alarma, valor_registro FROM dbo.CodigosFallaInversor WHERE codigo_falla_id = @id
                    FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'CODIGO_FALLA_GUARDAR', 'CodigosFallaInversor', @clave,
                                      @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT f.codigo_falla_id, @marca AS marca, @modelo AS modelo, f.sigla, f.descripcion, f.grupo, f.es_alarma, f.valor_registro, @creado AS creado, @cambio AS cambio
    FROM dbo.CodigosFallaInversor f WHERE f.codigo_falla_id = @id;
END
GO
