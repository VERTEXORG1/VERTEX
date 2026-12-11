SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_causa_paro_guardar.sql  (F07 / S2, V023)
-- Crea o edita una causa de paro del catalogo unico (CausasParo). Administracion › Tablas › Mecanico y mantenimiento.
--   @causa_id  si llega, se edita esa causa; si no, se busca por @codigo y, si no existe, se crea.
--   @codigo    MAYUSCULAS, digitos y guion bajo (hasta 30); no se cambia en una causa existente (50400).
--   @nombre, @grupo, @planificado, @es_falla  obligatorios al crear; al editar, NULL = sin cambio.
--   @grupo     PRODUCCION, CALIDAD, MANTENIMIENTO, FALLA, OPERACION, ENERGIA, PROGRAMA o PENDIENTE.
--   @firma     texto de la regla que la sugiere (NULL = sin cambio).   @activo  1/0 (decision 85: apagar sin borrar).
-- La causa SIN_CLASIFICAR no se apaga (50409): es la de por defecto. Una causa nunca se borra.
-- Solo ADMINISTRADOR (50403). Audita CAUSA_PARO_GUARDAR con antes/despues.
-- Devuelve la fila de CausasParo guardada y `creada` (1 si se creo).
-- @motivo (opcional, ultimo parametro; mejoras 16/21): lo que escribio la persona viaja a Auditoria.motivo; sin el, el texto automatico de siempre.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_causa_paro_guardar
    @actor_id    UNIQUEIDENTIFIER,
    @codigo      VARCHAR(30) = NULL,
    @causa_id    SMALLINT = NULL,
    @nombre      NVARCHAR(100) = NULL,
    @grupo       VARCHAR(14) = NULL,
    @planificado BIT = NULL,
    @es_falla    BIT = NULL,
    @firma       NVARCHAR(300) = NULL,
    @activo      BIT = NULL,
    @ip_origen   VARCHAR(45) = NULL,
    @motivo      NVARCHAR(300) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    SET @codigo = UPPER(NULLIF(LTRIM(RTRIM(@codigo)), ''));
    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @grupo = UPPER(NULLIF(LTRIM(RTRIM(@grupo)), ''));
    DECLARE @id_texto NVARCHAR(100) = ISNULL(@codigo, CAST(@causa_id AS NVARCHAR(100))), @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'CAUSA_PARO_GUARDAR', 'CausasParo', @id_texto, @ip_origen,
                                         @username OUTPUT, @contexto OUTPUT;

    IF @codigo IS NOT NULL AND (@codigo LIKE '%[^A-Z0-9_]%' OR LEN(@codigo) > 30)
        THROW 50400, N'El codigo lleva solo mayusculas, digitos y guion bajo (hasta 30).', 1;
    IF @grupo IS NOT NULL AND @grupo NOT IN ('PRODUCCION', 'CALIDAD', 'MANTENIMIENTO', 'FALLA', 'OPERACION', 'ENERGIA', 'PROGRAMA', 'PENDIENTE')
        THROW 50400, N'Grupo no valido.', 1;

    BEGIN TRANSACTION;

    DECLARE @id SMALLINT = @causa_id, @cod_actual VARCHAR(30), @antes NVARCHAR(MAX), @creada BIT = 0;
    IF @id IS NULL AND @codigo IS NOT NULL
        SELECT @id = causa_id FROM dbo.CausasParo WITH (UPDLOCK, HOLDLOCK) WHERE codigo = @codigo;
    IF @id IS NOT NULL
    BEGIN
        SELECT @cod_actual = codigo,
               @antes = (SELECT c.codigo, c.nombre, c.grupo, c.planificado, c.es_falla, c.firma, c.activo FROM dbo.CausasParo c
                         WHERE c.causa_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES)
        FROM dbo.CausasParo WITH (UPDLOCK, HOLDLOCK) WHERE causa_id = @id;
        IF @cod_actual IS NULL
            THROW 50404, N'La causa no existe.', 1;
        IF @codigo IS NOT NULL AND @codigo <> @cod_actual
            THROW 50400, N'El codigo de una causa no se cambia.', 1;
        IF @cod_actual = 'SIN_CLASIFICAR' AND @activo = 0
            THROW 50409, N'SIN_CLASIFICAR es la causa por defecto: no se apaga.', 1;

        UPDATE dbo.CausasParo
        SET nombre = ISNULL(@nombre, nombre), grupo = ISNULL(@grupo, grupo), planificado = ISNULL(@planificado, planificado),
            es_falla = ISNULL(@es_falla, es_falla), firma = ISNULL(@firma, firma), activo = ISNULL(@activo, activo)
        WHERE causa_id = @id;
    END
    ELSE
    BEGIN
        IF @codigo IS NULL OR @nombre IS NULL OR @grupo IS NULL OR @planificado IS NULL OR @es_falla IS NULL
            THROW 50400, N'Para crear una causa indica codigo, nombre, grupo, si es planificada y si es falla.', 1;
        INSERT INTO dbo.CausasParo (codigo, nombre, grupo, planificado, es_falla, firma, activo)
        VALUES (@codigo, @nombre, @grupo, @planificado, @es_falla, @firma, ISNULL(@activo, 1));
        SET @id = SCOPE_IDENTITY();
        SET @creada = 1;
    END

    DECLARE @despues NVARCHAR(MAX) = (SELECT c.codigo, c.nombre, c.grupo, c.planificado, c.es_falla, c.firma, c.activo FROM dbo.CausasParo c
                                      WHERE c.causa_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cod VARCHAR(30) = (SELECT codigo FROM dbo.CausasParo WHERE causa_id = @id);
    SET @motivo = ISNULL(@motivo, CASE WHEN @creada = 1 THEN CONCAT(N'Causa creada: ', @cod) ELSE CONCAT(N'Causa editada: ', @cod) END);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'CAUSA_PARO_GUARDAR', 'CausasParo', @cod,
                                  @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT c.causa_id, c.codigo, c.nombre, c.grupo, c.planificado, c.es_falla, c.firma, c.activo, @creada AS creada
    FROM dbo.CausasParo c WHERE c.causa_id = @id;
END
GO
