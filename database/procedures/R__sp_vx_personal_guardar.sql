SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_personal_guardar.sql  (F07 / S2, V025)
-- Crea o edita un tecnico de Personal (sin datos personales: solo codigo TEC-nn, rol y especialidad).
--   @personal_id (edita) o @codigo (busca; si no existe, crea). @rol y @especialidad son codigos de los catalogos
--   ROL_PERSONAL y ESPECIALIDAD de CatalogosValores (obligatorio el rol al crear). @usuario_id enlaza un usuario.
--   @activo 1/0 (no se borra). NULL = sin cambio al editar. Solo ADMINISTRADOR (50403). Audita PERSONAL_GUARDAR.
-- Devuelve la fila de Personal con rol y especialidad, y `creado`.
-- @motivo (opcional, ultimo parametro; mejoras 16/21): lo que escribio la persona viaja a Auditoria.motivo; sin el, el texto automatico de siempre.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_personal_guardar
    @actor_id     UNIQUEIDENTIFIER,
    @codigo       VARCHAR(20) = NULL,
    @personal_id  INT = NULL,
    @rol          VARCHAR(30) = NULL,
    @especialidad VARCHAR(30) = NULL,
    @usuario_id   UNIQUEIDENTIFIER = NULL,
    @activo       BIT = NULL,
    @ip_origen    VARCHAR(45) = NULL,
    @motivo       NVARCHAR(300) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    SET @codigo = UPPER(NULLIF(LTRIM(RTRIM(@codigo)), ''));
    DECLARE @id_texto NVARCHAR(100) = ISNULL(@codigo, CAST(@personal_id AS NVARCHAR(100))), @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'PERSONAL_GUARDAR', 'Personal', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @codigo IS NOT NULL AND (@codigo LIKE '%[^A-Z0-9-]%' OR LEN(@codigo) > 20)
        THROW 50400, N'El codigo lleva solo mayusculas, digitos y guion (p. ej. TEC-04).', 1;
    DECLARE @rol_id SMALLINT, @esp_id SMALLINT;
    IF @rol IS NOT NULL
    BEGIN
        SELECT @rol_id = valor_id FROM dbo.CatalogosValores WHERE catalogo = 'ROL_PERSONAL' AND codigo = UPPER(@rol) AND activo = 1;
        IF @rol_id IS NULL THROW 50400, N'El rol no existe en el catalogo.', 1;
    END
    IF @especialidad IS NOT NULL
    BEGIN
        SELECT @esp_id = valor_id FROM dbo.CatalogosValores WHERE catalogo = 'ESPECIALIDAD' AND codigo = UPPER(@especialidad) AND activo = 1;
        IF @esp_id IS NULL THROW 50400, N'La especialidad no existe en el catalogo.', 1;
    END
    IF @usuario_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.Usuarios WHERE usuario_id = @usuario_id)
        THROW 50404, N'El usuario no existe.', 1;

    BEGIN TRANSACTION;
    DECLARE @id INT = @personal_id, @creado BIT = 0, @antes NVARCHAR(MAX);
    IF @id IS NULL AND @codigo IS NOT NULL
        SELECT @id = personal_id FROM dbo.Personal WITH (UPDLOCK, HOLDLOCK) WHERE codigo = @codigo;
    IF @id IS NOT NULL
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM dbo.Personal WHERE personal_id = @id) THROW 50404, N'El tecnico no existe.', 1;
        IF @codigo IS NOT NULL AND @codigo <> (SELECT codigo FROM dbo.Personal WHERE personal_id = @id)
            THROW 50400, N'El codigo de un tecnico no se cambia.', 1;
        SET @antes = (SELECT codigo, rol_valor_id, especialidad_valor_id, usuario_id, activo FROM dbo.Personal WHERE personal_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        UPDATE dbo.Personal SET rol_valor_id = ISNULL(@rol_id, rol_valor_id), especialidad_valor_id = ISNULL(@esp_id, especialidad_valor_id),
               usuario_id = ISNULL(@usuario_id, usuario_id), activo = ISNULL(@activo, activo) WHERE personal_id = @id;
    END
    ELSE
    BEGIN
        IF @codigo IS NULL OR @rol_id IS NULL
            THROW 50400, N'Para crear un tecnico indica el codigo y el rol.', 1;
        INSERT INTO dbo.Personal (codigo, rol_valor_id, especialidad_valor_id, usuario_id, activo) VALUES (@codigo, @rol_id, @esp_id, @usuario_id, ISNULL(@activo, 1));
        SET @id = SCOPE_IDENTITY(); SET @creado = 1;
    END
    DECLARE @despues NVARCHAR(MAX) = (SELECT codigo, rol_valor_id, especialidad_valor_id, usuario_id, activo FROM dbo.Personal WHERE personal_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cod VARCHAR(20) = (SELECT codigo FROM dbo.Personal WHERE personal_id = @id);
    SET @motivo = ISNULL(@motivo, @cod);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'PERSONAL_GUARDAR', 'Personal', @cod, @antes, @despues,
                                  @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT p.personal_id, p.codigo, r.codigo AS rol, e.codigo AS especialidad, p.usuario_id, p.activo, @creado AS creado
    FROM dbo.Personal p JOIN dbo.CatalogosValores r ON r.valor_id = p.rol_valor_id LEFT JOIN dbo.CatalogosValores e ON e.valor_id = p.especialidad_valor_id
    WHERE p.personal_id = @id;
END
GO
