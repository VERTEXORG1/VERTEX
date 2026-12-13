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
-- R__sp_vx_paro_registrar_v2.sql  (F07, esquema v2; version de R__sp_vx_paro_registrar.sql)
-- ESCRITA, SIN APLICAR. Registra a mano un paro que el sistema no propuso (y el minado, origen MINADO). Misma logica y errores (50400/50403/50404).
-- CAMBIOS DE FIRMA (guid -> numero, V053):
--   @equipo_id -> @equipo_num SMALLINT        @toma_id -> @inversor_num SMALLINT       @caja_id -> @caja_num SMALLINT
--   @linea_id  -> @sistema_id SMALLINT        @planta_id -> @planta_num TINYINT        @tramo_id INT -> SMALLINT
--   @intervencion_id -> @intervencion_num INT (v2.Intervenciones, tabla del dia 3)     @cambio_id -> @cambio_num INT (v2.CambiosEstado)
--   @detiene_linea -> @detiene_sistema.  @alcance: EQUIPO | INVERSOR | CAJA | TRAMO | SISTEMA | PLANTA (se aceptan los viejos TOMA -> INVERSOR y LINEA -> SISTEMA).
-- La planta, el sistema y la caja se completan desde el objeto: equipo -> sistema, inversor -> caja, caja -> sistema, tramo -> sistema,
--   sistema -> seccion -> planta. Sin planta y con una sola planta activa, esa. Roles: como paro_clasificar. Audita PARO_REGISTRAR. Devuelve la fila de v2.Paros.
-- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_paro_registrar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_paro_registrar_v2
    @actor_id          UNIQUEIDENTIFIER,
    @alcance           VARCHAR(8),
    @inicio            DATETIME2(0),
    @fin               DATETIME2(0) = NULL,
    @equipo_num        SMALLINT = NULL,
    @inversor_num      SMALLINT = NULL,
    @caja_num          SMALLINT = NULL,
    @tramo_id          SMALLINT = NULL,
    @sistema_id        SMALLINT = NULL,
    @planta_num        TINYINT  = NULL,
    @conectado         BIT = 0,
    @rol_cero          VARCHAR(9) = NULL,
    @detiene_sistema   BIT = 0,
    @causa_id          SMALLINT = NULL,
    @causa_sugerida_id SMALLINT = NULL,
    @puntaje_firma     TINYINT = NULL,
    @desenlace_defecto CHAR(1) = NULL,
    @sesion_id         BIGINT = NULL,
    @interrupcion_id   BIGINT = NULL,
    @intervencion_num  INT = NULL,
    @cambio_num        INT = NULL,
    @nota              NVARCHAR(500) = NULL,
    @origen            VARCHAR(10) = 'MANUAL',
    @ip_origen         VARCHAR(45) = NULL,
    @instante          DATETIME2(3) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @alcance = UPPER(LTRIM(RTRIM(@alcance)));
    SET @alcance = CASE @alcance WHEN 'TOMA' THEN 'INVERSOR' WHEN 'LINEA' THEN 'SISTEMA' ELSE @alcance END;
    SET @origen = UPPER(ISNULL(@origen, 'MANUAL'));
    SET @nota = NULLIF(LTRIM(RTRIM(@nota)), N'');
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR,ING_MANTENIMIENTO,TECNICO,TECNICO_ELECTRICO,TECNICO_MECANICO,DIRECTOR_PRODUCCION',
                                      'PARO_REGISTRAR', 'Paros', NULL, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @alcance NOT IN ('EQUIPO', 'INVERSOR', 'CAJA', 'TRAMO', 'SISTEMA', 'PLANTA')
        THROW 50400, N'Alcance no valido.', 1;
    IF @origen NOT IN ('MANUAL', 'MINADO')
        THROW 50400, N'Origen no valido.', 1;
    IF @inicio IS NULL OR (@fin IS NOT NULL AND @fin < @inicio)
        THROW 50400, N'El paro necesita inicio y el fin no puede ser anterior.', 1;
    IF @puntaje_firma IS NOT NULL AND @puntaje_firma > 100
        THROW 50400, N'El puntaje va de 0 a 100.', 1;
    IF (@alcance = 'EQUIPO' AND @equipo_num IS NULL) OR (@alcance = 'INVERSOR' AND @inversor_num IS NULL) OR (@alcance = 'CAJA' AND @caja_num IS NULL)
       OR (@alcance = 'TRAMO' AND @tramo_id IS NULL) OR (@alcance = 'SISTEMA' AND @sistema_id IS NULL)
        THROW 50400, N'Falta el objeto del paro segun su alcance.', 1;

    BEGIN TRANSACTION;

    -- Completar planta, sistema y caja desde el objeto
    IF @equipo_num IS NOT NULL
    BEGIN
        DECLARE @e_sis SMALLINT, @e_existe BIT = 0;
        SELECT @e_sis = sistema_id, @e_existe = 1 FROM v2.Equipos WHERE equipo_num = @equipo_num;
        IF @e_existe = 0 THROW 50404, N'El equipo no existe.', 1;
        SET @sistema_id = ISNULL(@sistema_id, @e_sis);
    END
    IF @inversor_num IS NOT NULL
    BEGIN
        DECLARE @i_caja SMALLINT = (SELECT caja_num FROM v2.Inversores WHERE inversor_num = @inversor_num);
        IF @i_caja IS NULL THROW 50404, N'El inversor no existe.', 1;
        SET @caja_num = ISNULL(@caja_num, @i_caja);
    END
    IF @caja_num IS NOT NULL
    BEGIN
        DECLARE @c_sis SMALLINT = (SELECT sistema_id FROM v2.Cajas WHERE caja_num = @caja_num);
        IF @c_sis IS NULL THROW 50404, N'La caja no existe.', 1;
        SET @sistema_id = ISNULL(@sistema_id, @c_sis);
    END
    IF @tramo_id IS NOT NULL
    BEGIN
        DECLARE @tr_sis SMALLINT = (SELECT sistema_id FROM v2.Tramos WHERE tramo_id = @tramo_id);
        IF @tr_sis IS NULL THROW 50404, N'El tramo no existe.', 1;
        SET @sistema_id = ISNULL(@sistema_id, @tr_sis);
    END
    IF @sistema_id IS NOT NULL
    BEGIN
        DECLARE @s_planta TINYINT = (SELECT sc.planta_num FROM v2.Sistemas s JOIN v2.Secciones sc ON sc.seccion_id = s.seccion_id WHERE s.sistema_id = @sistema_id);
        IF @s_planta IS NULL THROW 50404, N'El sistema no existe.', 1;
        SET @planta_num = ISNULL(@planta_num, @s_planta);
    END
    IF @planta_num IS NULL AND (SELECT COUNT(*) FROM v2.Plantas WHERE activa = 1) = 1
        SELECT @planta_num = planta_num FROM v2.Plantas WHERE activa = 1;
    IF @planta_num IS NULL
        THROW 50400, N'Indica la planta del paro.', 1;

    DECLARE @estado VARCHAR(10) = 'PROPUESTO', @cod_causa VARCHAR(30);
    IF @causa_id IS NOT NULL
    BEGIN
        SELECT @cod_causa = codigo FROM v2.CausasParo WHERE causa_id = @causa_id AND activo = 1;
        IF @cod_causa IS NULL THROW 50400, N'La causa no existe o esta apagada.', 1;
        SET @estado = 'CONFIRMADO';
    END
    IF @desenlace_defecto IS NOT NULL AND (@desenlace_defecto NOT IN ('A', 'B', 'C') OR ISNULL(@cod_causa, '') <> 'SOSPECHA_DEFECTO')
        THROW 50400, N'El desenlace A, B o C solo va con la causa SOSPECHA_DEFECTO.', 1;

    DECLARE @ahora DATETIME2(3) = ISNULL(@instante, SYSUTCDATETIME());
    INSERT INTO v2.Paros (alcance, planta_num, sistema_id, caja_num, tramo_id, inversor_num, equipo_num, inicio, fin, conectado, rol_cero, detiene_sistema,
                          estado, causa_sugerida_id, puntaje_firma, causa_id, desenlace_defecto, sesion_id, interrupcion_id, intervencion_num,
                          cambio_num, nota, clasificado_por, clasificado_en, origen)
    VALUES (@alcance, @planta_num, @sistema_id, @caja_num, @tramo_id, @inversor_num, @equipo_num, @inicio, @fin, @conectado, @rol_cero, @detiene_sistema,
            @estado, @causa_sugerida_id, @puntaje_firma, @causa_id, @desenlace_defecto, @sesion_id, @interrupcion_id, @intervencion_num,
            @cambio_num, @nota, CASE WHEN @causa_id IS NOT NULL THEN @actor_id END, CASE WHEN @causa_id IS NOT NULL THEN @ahora END, @origen);
    DECLARE @paro_id BIGINT = SCOPE_IDENTITY();

    IF @sesion_id IS NOT NULL
        UPDATE v2.SesionesMarcha SET paro_id = @paro_id WHERE sesion_id = @sesion_id AND paro_id IS NULL;

    DECLARE @id_texto NVARCHAR(100) = CAST(@paro_id AS NVARCHAR(100));
    DECLARE @despues NVARCHAR(MAX) = (SELECT @alcance AS alcance, @inicio AS inicio, @fin AS fin, @estado AS estado, @cod_causa AS causa, @origen AS origen
                                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @motivo NVARCHAR(300) = LEFT(CONCAT(N'Paro ', @alcance, N' registrado', ISNULL(N': ' + @nota, N'')), 300);
    EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'PARO_REGISTRAR', 'Paros', @id_texto, NULL, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT * FROM v2.Paros WHERE paro_id = @paro_id;
END
GO
