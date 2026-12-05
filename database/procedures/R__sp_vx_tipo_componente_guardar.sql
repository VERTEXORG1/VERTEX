SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_tipo_componente_guardar.sql  (F07 · S2 · V018)
-- Alta o edicion de un tipo de componente (rodamiento, POSTDATA, MOTOR_TRACCION, ...). Solo administrador (50403).
-- Clave: @codigo. Al crear: @nombre obligatorio. @tipo_equipo_codigo / @perfil_codigo limitan a que equipos aplica
-- ('' los quita = aplica a todos). NULL conserva. @motivo obligatorio. Nada cambia: cambio = 0. Audita TIPO_COMPONENTE_GUARDAR.
-- Devuelve: tipo_componente_id, codigo, nombre, es_serializado, tipo_equipo, perfil, creado, cambio.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_tipo_componente_guardar
    @actor_id           UNIQUEIDENTIFIER,
    @codigo             VARCHAR(30),
    @nombre             NVARCHAR(100) = NULL,
    @es_serializado     BIT           = NULL,
    @tipo_equipo_codigo VARCHAR(30)   = NULL,
    @perfil_codigo      VARCHAR(30)   = NULL,
    @motivo             NVARCHAR(300),
    @ip_origen          VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @codigo = UPPER(NULLIF(LTRIM(RTRIM(@codigo)), ''));
    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'TIPO_COMPONENTE_GUARDAR', 'TiposComponente', @codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @codigo IS NULL THROW 50400, N'El codigo del tipo de componente es obligatorio.', 1;

    DECLARE @tipo SMALLINT = NULL, @perfil UNIQUEIDENTIFIER = NULL, @quita_tipo BIT = 0, @quita_perfil BIT = 0;
    IF @tipo_equipo_codigo IS NOT NULL
    BEGIN
        IF LTRIM(RTRIM(@tipo_equipo_codigo)) = '' SET @quita_tipo = 1;
        ELSE
        BEGIN
            SELECT @tipo = tipo_equipo_num FROM dbo.TiposEquipo WHERE codigo = UPPER(LTRIM(RTRIM(@tipo_equipo_codigo)));
            IF @tipo IS NULL THROW 50404, N'El tipo de equipo no existe.', 1;
        END
    END
    IF @perfil_codigo IS NOT NULL
    BEGIN
        IF LTRIM(RTRIM(@perfil_codigo)) = '' SET @quita_perfil = 1;
        ELSE
        BEGIN
            SELECT @perfil = perfil_id FROM dbo.PerfilesEquipo WHERE codigo = UPPER(LTRIM(RTRIM(@perfil_codigo)));
            IF @perfil IS NULL THROW 50404, N'El perfil no existe.', 1;
        END
    END

    BEGIN TRANSACTION;

    DECLARE @id SMALLINT, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
    SELECT @id = tipo_componente_id FROM dbo.TiposComponente WITH (UPDLOCK, HOLDLOCK) WHERE codigo = @codigo;

    IF @id IS NULL
    BEGIN
        IF @nombre IS NULL THROW 50400, N'El nombre del tipo de componente es obligatorio.', 1;
        SET @creado = 1;
        DECLARE @nuevo TABLE (id SMALLINT);
        INSERT INTO dbo.TiposComponente (codigo, nombre) OUTPUT inserted.tipo_componente_id INTO @nuevo VALUES (@codigo, @nombre);
        SELECT @id = id FROM @nuevo;
    END
    ELSE
        SET @antes = (SELECT codigo, nombre, es_serializado, tipo_equipo_id, perfil_id FROM dbo.TiposComponente WHERE tipo_componente_id = @id
                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);

    UPDATE dbo.TiposComponente
    SET nombre = ISNULL(@nombre, nombre), es_serializado = ISNULL(@es_serializado, es_serializado),
        tipo_equipo_id = CASE WHEN @quita_tipo = 1 THEN NULL ELSE ISNULL(@tipo, tipo_equipo_id) END,
        perfil_id = CASE WHEN @quita_perfil = 1 THEN NULL ELSE ISNULL(@perfil, perfil_id) END
    WHERE tipo_componente_id = @id;

    SET @despues = (SELECT codigo, nombre, es_serializado, tipo_equipo_id, perfil_id FROM dbo.TiposComponente WHERE tipo_componente_id = @id
                    FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'TIPO_COMPONENTE_GUARDAR', 'TiposComponente', @codigo,
                                      @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT c.tipo_componente_id, c.codigo, c.nombre, c.es_serializado, t.codigo AS tipo_equipo, p.codigo AS perfil, @creado AS creado, @cambio AS cambio
    FROM dbo.TiposComponente c
    LEFT JOIN dbo.TiposEquipo t ON t.tipo_equipo_num = c.tipo_equipo_id
    LEFT JOIN dbo.PerfilesEquipo p ON p.perfil_id = c.perfil_id
    WHERE c.tipo_componente_id = @id;
END
GO
