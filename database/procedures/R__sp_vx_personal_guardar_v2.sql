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
-- R__sp_vx_personal_guardar_v2.sql  (F07, esquema v2; version de R__sp_vx_personal_guardar.sql)
-- ESCRITA, SIN APLICAR. Crea o edita un tecnico. El tecnico ya no es una tabla Personal: es una fila de v2.Usuarios con personal_codigo, rol_personal_id y especialidad_id (V071);
-- las que se crean aqui nacen con puede_entrar = 0 y sin clave (no inician sesion), username = codigo en minusculas, nombre = codigo, como las de V071.
--   @usuario_id (edita) o @codigo (busca por personal_codigo; si no existe, crea). @rol y @especialidad son codigos de v2.Catalogos (ROL_PERSONAL, ESPECIALIDAD); el rol es obligatorio al crear.
--   @activo 1/0 (no se borra). NULL = sin cambio al editar. Solo ADMINISTRADOR (50403). Audita PERSONAL_GUARDAR. Errores 50400/50403/50404.
-- CAMBIOS DE FIRMA: @personal_id INT -> @usuario_id UNIQUEIDENTIFIER (la llave del tecnico es el usuario). QUITADO el @usuario_id viejo (enlace tecnico -> usuario): ahora el tecnico ES el usuario.
-- Devuelve: usuario_id, codigo, rol, especialidad, activo, puede_entrar, creado.
-- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_personal_guardar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_personal_guardar_v2
    @actor_id     UNIQUEIDENTIFIER,
    @codigo       VARCHAR(20) = NULL,
    @usuario_id   UNIQUEIDENTIFIER = NULL,
    @rol          VARCHAR(30) = NULL,
    @especialidad VARCHAR(30) = NULL,
    @activo       BIT = NULL,
    @ip_origen    VARCHAR(45) = NULL,
    @motivo       NVARCHAR(300) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    SET @codigo = UPPER(NULLIF(LTRIM(RTRIM(@codigo)), ''));
    DECLARE @id_texto NVARCHAR(400) = ISNULL(@codigo, CAST(@usuario_id AS NVARCHAR(100))), @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'PERSONAL_GUARDAR', 'Usuarios', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @codigo IS NOT NULL AND (@codigo LIKE '%[^A-Z0-9-]%' OR LEN(@codigo) > 20)
        THROW 50400, N'El codigo lleva solo mayusculas, digitos y guion (p. ej. TEC-04).', 1;
    DECLARE @rol_id SMALLINT, @esp_id SMALLINT;
    IF @rol IS NOT NULL
    BEGIN
        SELECT @rol_id = catalogo_id FROM v2.Catalogos WHERE catalogo = 'ROL_PERSONAL' AND codigo = UPPER(@rol) AND activo = 1;
        IF @rol_id IS NULL THROW 50400, N'El rol no existe en el catalogo.', 1;
    END
    IF @especialidad IS NOT NULL
    BEGIN
        SELECT @esp_id = catalogo_id FROM v2.Catalogos WHERE catalogo = 'ESPECIALIDAD' AND codigo = UPPER(@especialidad) AND activo = 1;
        IF @esp_id IS NULL THROW 50400, N'La especialidad no existe en el catalogo.', 1;
    END

    BEGIN TRANSACTION;

    DECLARE @id UNIQUEIDENTIFIER = @usuario_id, @creado BIT = 0, @antes NVARCHAR(MAX);
    IF @id IS NULL AND @codigo IS NOT NULL
        SELECT @id = usuario_id FROM v2.Usuarios WITH (UPDLOCK, HOLDLOCK) WHERE personal_codigo = @codigo;

    IF @id IS NOT NULL
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM v2.Usuarios WHERE usuario_id = @id AND personal_codigo IS NOT NULL) THROW 50404, N'El tecnico no existe.', 1;
        IF @codigo IS NOT NULL AND @codigo <> (SELECT personal_codigo FROM v2.Usuarios WHERE usuario_id = @id)
            THROW 50400, N'El codigo de un tecnico no se cambia.', 1;
        SET @antes = (SELECT personal_codigo AS codigo, rol_personal_id, especialidad_id, activo FROM v2.Usuarios WHERE usuario_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        UPDATE v2.Usuarios SET rol_personal_id = ISNULL(@rol_id, rol_personal_id), especialidad_id = ISNULL(@esp_id, especialidad_id),
               activo = ISNULL(@activo, activo) WHERE usuario_id = @id;
    END
    ELSE
    BEGIN
        IF @codigo IS NULL OR @rol_id IS NULL
            THROW 50400, N'Para crear un tecnico indica el codigo y el rol.', 1;
        SET @id = NEWID();
        INSERT INTO v2.Usuarios (usuario_id, username, nombre, puede_entrar, activo, personal_codigo, rol_personal_id, especialidad_id)
        VALUES (@id, LOWER(@codigo), @codigo, 0, ISNULL(@activo, 1), @codigo, @rol_id, @esp_id);
        SET @creado = 1;
    END

    DECLARE @despues NVARCHAR(MAX) = (SELECT personal_codigo AS codigo, rol_personal_id, especialidad_id, activo FROM v2.Usuarios WHERE usuario_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cod VARCHAR(20) = (SELECT personal_codigo FROM v2.Usuarios WHERE usuario_id = @id);
    SET @motivo = ISNULL(@motivo, @cod);
    EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'PERSONAL_GUARDAR', 'Usuarios', @cod, @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT u.usuario_id, u.personal_codigo AS codigo, r.codigo AS rol, e.codigo AS especialidad, u.activo, u.puede_entrar, @creado AS creado
    FROM v2.Usuarios u JOIN v2.Catalogos r ON r.catalogo_id = u.rol_personal_id LEFT JOIN v2.Catalogos e ON e.catalogo_id = u.especialidad_id
    WHERE u.usuario_id = @id;
END
GO
