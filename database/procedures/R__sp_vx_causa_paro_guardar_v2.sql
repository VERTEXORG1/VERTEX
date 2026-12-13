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
-- R__sp_vx_causa_paro_guardar_v2.sql  (F07, esquema v2; version de R__sp_vx_causa_paro_guardar.sql)
-- ESCRITA, SIN APLICAR. Crea o edita una causa de paro del catalogo unico v2.CausasParo. Misma logica, parametros, errores (50400/50403/50404/50409)
-- y salida (fila de la causa + creada). Solo ADMINISTRADOR. SIN_CLASIFICAR no se apaga. Una causa nunca se borra. Audita CAUSA_PARO_GUARDAR.
-- FIRMA: sin cambios (causa_id sigue siendo smallint). Actor y auditoria: dbo.sp_vx_actor_verificar_v2 / dbo.sp_vx_auditar_v2.
-- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_causa_paro_guardar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_causa_paro_guardar_v2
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
    DECLARE @id_texto NVARCHAR(100) = ISNULL(@codigo, CAST(@causa_id AS NVARCHAR(100))), @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'CAUSA_PARO_GUARDAR', 'CausasParo', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @codigo IS NOT NULL AND (@codigo LIKE '%[^A-Z0-9_]%' OR LEN(@codigo) > 30)
        THROW 50400, N'El codigo lleva solo mayusculas, digitos y guion bajo (hasta 30).', 1;
    IF @grupo IS NOT NULL AND @grupo NOT IN ('PRODUCCION', 'CALIDAD', 'MANTENIMIENTO', 'FALLA', 'OPERACION', 'ENERGIA', 'PROGRAMA', 'PENDIENTE')
        THROW 50400, N'Grupo no valido.', 1;

    BEGIN TRANSACTION;

    DECLARE @id SMALLINT = @causa_id, @cod_actual VARCHAR(30), @antes NVARCHAR(MAX), @creada BIT = 0;
    IF @id IS NULL AND @codigo IS NOT NULL
        SELECT @id = causa_id FROM v2.CausasParo WITH (UPDLOCK, HOLDLOCK) WHERE codigo = @codigo;
    IF @id IS NOT NULL
    BEGIN
        SELECT @cod_actual = codigo,
               @antes = (SELECT c.codigo, c.nombre, c.grupo, c.planificado, c.es_falla, c.firma, c.activo FROM v2.CausasParo c
                         WHERE c.causa_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES)
        FROM v2.CausasParo WITH (UPDLOCK, HOLDLOCK) WHERE causa_id = @id;
        IF @cod_actual IS NULL
            THROW 50404, N'La causa no existe.', 1;
        IF @codigo IS NOT NULL AND @codigo <> @cod_actual
            THROW 50400, N'El codigo de una causa no se cambia.', 1;
        IF @cod_actual = 'SIN_CLASIFICAR' AND @activo = 0
            THROW 50409, N'SIN_CLASIFICAR es la causa por defecto: no se apaga.', 1;

        UPDATE v2.CausasParo
        SET nombre = ISNULL(@nombre, nombre), grupo = ISNULL(@grupo, grupo), planificado = ISNULL(@planificado, planificado),
            es_falla = ISNULL(@es_falla, es_falla), firma = ISNULL(@firma, firma), activo = ISNULL(@activo, activo)
        WHERE causa_id = @id;
    END
    ELSE
    BEGIN
        IF @codigo IS NULL OR @nombre IS NULL OR @grupo IS NULL OR @planificado IS NULL OR @es_falla IS NULL
            THROW 50400, N'Para crear una causa indica codigo, nombre, grupo, si es planificada y si es falla.', 1;
        INSERT INTO v2.CausasParo (codigo, nombre, grupo, planificado, es_falla, firma, activo)
        VALUES (@codigo, @nombre, @grupo, @planificado, @es_falla, @firma, ISNULL(@activo, 1));
        SET @id = SCOPE_IDENTITY();
        SET @creada = 1;
    END

    DECLARE @despues NVARCHAR(MAX) = (SELECT c.codigo, c.nombre, c.grupo, c.planificado, c.es_falla, c.firma, c.activo FROM v2.CausasParo c
                                      WHERE c.causa_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cod VARCHAR(30) = (SELECT codigo FROM v2.CausasParo WHERE causa_id = @id);
    SET @motivo = ISNULL(@motivo, CASE WHEN @creada = 1 THEN CONCAT(N'Causa creada: ', @cod) ELSE CONCAT(N'Causa editada: ', @cod) END);
    EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'CAUSA_PARO_GUARDAR', 'CausasParo', @cod, @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT c.causa_id, c.codigo, c.nombre, c.grupo, c.planificado, c.es_falla, c.firma, c.activo, @creada AS creada
    FROM v2.CausasParo c WHERE c.causa_id = @id;
END
GO
