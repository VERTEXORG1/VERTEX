SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_paro_registrar.sql  (F07 / S2, V023)
-- Registra a mano un paro que el sistema no propuso (paro de un tramo, de una linea, de la planta, o uno que se anota
-- despues; el retroactivo se permite). Tambien lo usa el minado (origen MINADO).
--   @alcance EQUIPO | TOMA | CAJA | TRAMO | LINEA | PLANTA y el objeto que corresponde (CK_Paros_alcance): @equipo_id,
--   @toma_id, @caja_id, @tramo_id o @linea_id. La planta, la linea y la caja se completan solas desde el objeto;
--   para PLANTA con mas de una planta activa hay que pasar @planta_id.
--   @inicio, @fin (opcional; fin >= inicio), @conectado, @rol_cero, @detiene_linea, @causa_sugerida_id y @puntaje_firma
--   (0-100), @sesion_id, @interrupcion_id, @intervencion_id, @cambio_id (enlaces), @nota, @origen MANUAL | MINADO.
--   Con @causa_id el paro nace CONFIRMADO (con @desenlace_defecto solo si la causa es SOSPECHA_DEFECTO); sin causa, PROPUESTO.
-- Roles: administrador, ingeniero de mantenimiento, tecnicos o director de produccion (50403). Audita PARO_REGISTRAR.
-- Devuelve la fila de Paros.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_paro_registrar
    @actor_id          UNIQUEIDENTIFIER,
    @alcance           VARCHAR(6),
    @inicio            DATETIME2(0),
    @fin               DATETIME2(0) = NULL,
    @equipo_id         UNIQUEIDENTIFIER = NULL,
    @toma_id           UNIQUEIDENTIFIER = NULL,
    @caja_id           UNIQUEIDENTIFIER = NULL,
    @tramo_id          INT = NULL,
    @linea_id          UNIQUEIDENTIFIER = NULL,
    @planta_id         UNIQUEIDENTIFIER = NULL,
    @conectado         BIT = 0,
    @rol_cero          VARCHAR(9) = NULL,
    @detiene_linea     BIT = 0,
    @causa_id          SMALLINT = NULL,
    @causa_sugerida_id SMALLINT = NULL,
    @puntaje_firma     TINYINT = NULL,
    @desenlace_defecto CHAR(1) = NULL,
    @sesion_id         BIGINT = NULL,
    @interrupcion_id   BIGINT = NULL,
    @intervencion_id   UNIQUEIDENTIFIER = NULL,
    @cambio_id         UNIQUEIDENTIFIER = NULL,
    @nota              NVARCHAR(500) = NULL,
    @origen            VARCHAR(10) = 'MANUAL',
    @ip_origen         VARCHAR(45) = NULL,
    @instante          DATETIME2(3) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @alcance = UPPER(LTRIM(RTRIM(@alcance)));
    SET @origen = UPPER(ISNULL(@origen, 'MANUAL'));
    SET @nota = NULLIF(LTRIM(RTRIM(@nota)), N'');
    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_mantenimiento_verificar @actor_id, 'PARO_REGISTRAR', 'Paros', NULL, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @alcance NOT IN ('EQUIPO', 'TOMA', 'CAJA', 'TRAMO', 'LINEA', 'PLANTA')
        THROW 50400, N'Alcance no valido.', 1;
    IF @origen NOT IN ('MANUAL', 'MINADO')
        THROW 50400, N'Origen no valido.', 1;
    IF @inicio IS NULL OR (@fin IS NOT NULL AND @fin < @inicio)
        THROW 50400, N'El paro necesita inicio y el fin no puede ser anterior.', 1;
    IF @puntaje_firma IS NOT NULL AND @puntaje_firma > 100
        THROW 50400, N'El puntaje va de 0 a 100.', 1;
    IF (@alcance = 'EQUIPO' AND @equipo_id IS NULL) OR (@alcance = 'TOMA' AND @toma_id IS NULL) OR (@alcance = 'CAJA' AND @caja_id IS NULL)
       OR (@alcance = 'TRAMO' AND @tramo_id IS NULL) OR (@alcance = 'LINEA' AND @linea_id IS NULL)
        THROW 50400, N'Falta el objeto del paro segun su alcance.', 1;

    BEGIN TRANSACTION;

    -- Completar planta, linea y caja desde el objeto
    IF @equipo_id IS NOT NULL
    BEGIN
        DECLARE @e_planta UNIQUEIDENTIFIER, @e_linea UNIQUEIDENTIFIER;
        SELECT @e_planta = planta_id, @e_linea = linea_id FROM dbo.Equipos WHERE equipo_id = @equipo_id;
        IF @e_planta IS NULL THROW 50404, N'El equipo no existe.', 1;
        SET @planta_id = ISNULL(@planta_id, @e_planta);
        SET @linea_id = ISNULL(@linea_id, @e_linea);
    END
    IF @toma_id IS NOT NULL
    BEGIN
        DECLARE @t_caja UNIQUEIDENTIFIER = (SELECT caja_id FROM dbo.Tomas WHERE toma_id = @toma_id);
        IF @t_caja IS NULL THROW 50404, N'La toma no existe.', 1;
        SET @caja_id = ISNULL(@caja_id, @t_caja);
    END
    IF @caja_id IS NOT NULL
    BEGIN
        DECLARE @c_linea UNIQUEIDENTIFIER;
        SELECT @c_linea = linea_id FROM dbo.CajasInversores WHERE caja_id = @caja_id;
        IF @c_linea IS NULL THROW 50404, N'La caja no existe.', 1;
        SET @linea_id = ISNULL(@linea_id, @c_linea);
    END
    IF @tramo_id IS NOT NULL
    BEGIN
        DECLARE @tr_linea UNIQUEIDENTIFIER;
        SELECT @tr_linea = linea_id FROM dbo.TramosLinea WHERE tramo_id = @tramo_id;
        IF @tr_linea IS NULL THROW 50404, N'El tramo no existe.', 1;
        SET @linea_id = ISNULL(@linea_id, @tr_linea);
    END
    IF @linea_id IS NOT NULL
    BEGIN
        DECLARE @l_planta UNIQUEIDENTIFIER = (SELECT planta_id FROM dbo.Lineas WHERE linea_id = @linea_id);
        IF @l_planta IS NULL THROW 50404, N'La linea no existe.', 1;
        SET @planta_id = ISNULL(@planta_id, @l_planta);
    END
    IF @planta_id IS NULL AND (SELECT COUNT(*) FROM dbo.Plantas WHERE activo = 1) = 1
        SELECT @planta_id = planta_id FROM dbo.Plantas WHERE activo = 1;
    IF @planta_id IS NULL
        THROW 50400, N'Indica la planta del paro.', 1;

    DECLARE @estado VARCHAR(10) = 'PROPUESTO', @cod_causa VARCHAR(30);
    IF @causa_id IS NOT NULL
    BEGIN
        SELECT @cod_causa = codigo FROM dbo.CausasParo WHERE causa_id = @causa_id AND activo = 1;
        IF @cod_causa IS NULL THROW 50400, N'La causa no existe o esta apagada.', 1;
        SET @estado = 'CONFIRMADO';
    END
    IF @desenlace_defecto IS NOT NULL AND (@desenlace_defecto NOT IN ('A', 'B', 'C') OR ISNULL(@cod_causa, '') <> 'SOSPECHA_DEFECTO')
        THROW 50400, N'El desenlace A, B o C solo va con la causa SOSPECHA_DEFECTO.', 1;

    DECLARE @ahora DATETIME2(3) = ISNULL(@instante, SYSUTCDATETIME());
    INSERT INTO dbo.Paros (alcance, planta_id, linea_id, caja_id, tramo_id, toma_id, equipo_id, inicio, fin, conectado, rol_cero, detiene_linea,
                           estado, causa_sugerida_id, puntaje_firma, causa_id, desenlace_defecto, sesion_id, interrupcion_id, intervencion_id,
                           cambio_id, nota, clasificado_por, clasificado_en, origen)
    VALUES (@alcance, @planta_id, @linea_id, @caja_id, @tramo_id, @toma_id, @equipo_id, @inicio, @fin, @conectado, @rol_cero, @detiene_linea,
            @estado, @causa_sugerida_id, @puntaje_firma, @causa_id, @desenlace_defecto, @sesion_id, @interrupcion_id, @intervencion_id,
            @cambio_id, @nota, CASE WHEN @causa_id IS NOT NULL THEN @actor_id END, CASE WHEN @causa_id IS NOT NULL THEN @ahora END, @origen);
    DECLARE @paro_id BIGINT = SCOPE_IDENTITY();

    IF @sesion_id IS NOT NULL
        UPDATE dbo.SesionesMarcha SET paro_id = @paro_id WHERE sesion_id = @sesion_id AND paro_id IS NULL;

    DECLARE @id_texto NVARCHAR(100) = CAST(@paro_id AS NVARCHAR(100));
    DECLARE @despues NVARCHAR(MAX) = (SELECT @alcance AS alcance, @inicio AS inicio, @fin AS fin, @estado AS estado, @cod_causa AS causa, @origen AS origen
                                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @motivo NVARCHAR(300) = LEFT(CONCAT(N'Paro ', @alcance, N' registrado', ISNULL(N': ' + @nota, N'')), 300);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'PARO_REGISTRAR', 'Paros', @id_texto, NULL, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT * FROM dbo.Paros WHERE paro_id = @paro_id;
END
GO
