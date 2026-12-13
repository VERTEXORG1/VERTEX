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
-- R__sp_vx_codigo_falla_guardar_v2.sql  (F07, esquema v2; version de R__sp_vx_codigo_falla_guardar.sql). ESCRITA, SIN APLICAR.
-- Crea o edita un codigo de falla de inversor (v2.CodigosFalla) por marca+modelo+sigla. Misma firma y errores. Solo ADMINISTRADOR.
-- CAMBIOS: CodigosFallaInversor -> v2.CodigosFalla; ModelosInversor -> v2.ModelosInversor; descripcion hasta 400.
--   actor: sp_vx_actor_verificar_v2; auditoria: sp_vx_auditar_v2 (entidad CodigosFalla). Devuelve codigo_falla_id como antes.
-- REVERSA: DROP PROCEDURE dbo.sp_vx_codigo_falla_guardar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_codigo_falla_guardar_v2
    @actor_id       UNIQUEIDENTIFIER,
    @marca          NVARCHAR(60),
    @modelo         NVARCHAR(60),
    @sigla          VARCHAR(8),
    @descripcion    NVARCHAR(400) = NULL,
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

    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20), @clave NVARCHAR(200) = CONCAT(@marca, N' ', @modelo, N'/', @sigla);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'CODIGO_FALLA_GUARDAR', 'CodigosFalla', @clave, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @sigla IS NULL THROW 50400, N'La sigla de la falla es obligatoria.', 1;
    IF @grupo IS NOT NULL AND @grupo NOT IN ('SOBRECORRIENTE', 'TENSION', 'TERMICA', 'SOBRECARGA', 'COMUNICACION', 'OTRA')
        THROW 50400, N'Grupo de falla no valido.', 1;
    DECLARE @modelo_id SMALLINT = (SELECT modelo_inversor_id FROM v2.ModelosInversor WHERE marca = @marca AND modelo = @modelo);
    IF @modelo_id IS NULL THROW 50404, N'El modelo de inversor no existe.', 1;

    BEGIN TRANSACTION;

    DECLARE @id SMALLINT, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
    SELECT @id = codigo_falla_id FROM v2.CodigosFalla WITH (UPDLOCK, HOLDLOCK) WHERE modelo_inversor_id = @modelo_id AND sigla = @sigla;

    IF @id IS NULL
    BEGIN
        IF @descripcion IS NULL OR @grupo IS NULL OR @es_alarma IS NULL
            THROW 50400, N'La descripcion, el grupo y si es alarma son obligatorios al crear una falla.', 1;
        SET @creado = 1;
        DECLARE @nuevo TABLE (id SMALLINT);
        INSERT INTO v2.CodigosFalla (modelo_inversor_id, sigla, descripcion, grupo, es_alarma)
        OUTPUT inserted.codigo_falla_id INTO @nuevo VALUES (@modelo_id, @sigla, @descripcion, @grupo, @es_alarma);
        SELECT @id = id FROM @nuevo;
    END
    ELSE
        SET @antes = (SELECT sigla, descripcion, grupo, es_alarma, valor_registro FROM v2.CodigosFalla WHERE codigo_falla_id = @id
                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);

    UPDATE v2.CodigosFalla
    SET descripcion = ISNULL(@descripcion, descripcion), grupo = ISNULL(@grupo, grupo), es_alarma = ISNULL(@es_alarma, es_alarma),
        valor_registro = ISNULL(@valor_registro, valor_registro)
    WHERE codigo_falla_id = @id;

    SET @despues = (SELECT sigla, descripcion, grupo, es_alarma, valor_registro FROM v2.CodigosFalla WHERE codigo_falla_id = @id
                    FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'CODIGO_FALLA_GUARDAR', 'CodigosFalla', @clave, @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT f.codigo_falla_id, @marca AS marca, @modelo AS modelo, f.sigla, f.descripcion, f.grupo, f.es_alarma, f.valor_registro, @creado AS creado, @cambio AS cambio
    FROM v2.CodigosFalla f WHERE f.codigo_falla_id = @id;
END
GO
