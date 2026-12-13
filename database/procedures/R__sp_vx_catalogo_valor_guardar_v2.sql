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
-- R__sp_vx_catalogo_valor_guardar_v2.sql  (F07, esquema v2; version de R__sp_vx_catalogo_valor_guardar.sql). ESCRITA, SIN APLICAR.
-- Crea o edita un valor de v2.Catalogos (catalogo+codigo). Misma firma y errores (50400/50403/50404). Solo ADMINISTRADOR.
-- CAMBIOS: CatalogosValores -> v2.Catalogos (valor_id -> catalogo_id; el resultado devuelve catalogo_id Y valor_id como alias);
--   actor: sp_vx_actor_verificar_v2; auditoria: sp_vx_auditar_v2. Codigo hasta 80 y nombre hasta 300 (ampliados en v2).
-- REVERSA: DROP PROCEDURE dbo.sp_vx_catalogo_valor_guardar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_catalogo_valor_guardar_v2
    @actor_id  UNIQUEIDENTIFIER,
    @catalogo  VARCHAR(30),
    @codigo    VARCHAR(80),
    @nombre    NVARCHAR(300) = NULL,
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

    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20), @clave NVARCHAR(200) = CONCAT(@catalogo, N'/', @codigo);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'CATALOGO_VALOR_GUARDAR', 'Catalogos', @clave, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @catalogo IS NULL OR @codigo IS NULL THROW 50400, N'El catalogo y el codigo del valor son obligatorios.', 1;

    BEGIN TRANSACTION;

    DECLARE @id SMALLINT, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
    SELECT @id = catalogo_id FROM v2.Catalogos WITH (UPDLOCK, HOLDLOCK) WHERE catalogo = @catalogo AND codigo = @codigo;

    IF @id IS NULL
    BEGIN
        IF @nombre IS NULL THROW 50400, N'El nombre del valor es obligatorio.', 1;
        IF @orden IS NULL SELECT @orden = ISNULL(MAX(orden), 0) + 1 FROM v2.Catalogos WHERE catalogo = @catalogo;
        SET @creado = 1;
        DECLARE @nuevo TABLE (catalogo_id SMALLINT);
        INSERT INTO v2.Catalogos (catalogo, codigo, nombre, orden) OUTPUT inserted.catalogo_id INTO @nuevo VALUES (@catalogo, @codigo, @nombre, @orden);
        SELECT @id = catalogo_id FROM @nuevo;
    END
    ELSE
        SET @antes = (SELECT catalogo, codigo, nombre, orden, activo FROM v2.Catalogos WHERE catalogo_id = @id
                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);

    UPDATE v2.Catalogos
    SET nombre = ISNULL(@nombre, nombre), orden = ISNULL(@orden, orden), activo = ISNULL(@activo, activo)
    WHERE catalogo_id = @id;

    SET @despues = (SELECT catalogo, codigo, nombre, orden, activo FROM v2.Catalogos WHERE catalogo_id = @id
                    FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'CATALOGO_VALOR_GUARDAR', 'Catalogos', @clave, @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT catalogo_id, catalogo_id AS valor_id, catalogo, codigo, nombre, orden, activo, @creado AS creado, @cambio AS cambio
    FROM v2.Catalogos WHERE catalogo_id = @id;
END
GO
