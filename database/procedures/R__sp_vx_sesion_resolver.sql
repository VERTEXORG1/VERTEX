SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_sesion_resolver.sql  (F07 · S2 · V021)
-- Resuelve una sesion de marcha (Bandeja). Solo ADMINISTRADOR (50403). @accion:
--   ASOCIAR   (@equipo_codigo) la sesion pasa a ASOCIADA_A_MANO con ese CERO; las ventanas de la toma dentro de la sesion
--             reciben su equipo_num (no se traslada ninguna fila). 50409 si la sesion sigue abierta o su mes ya esta purgado.
--   DESCARTAR la sesion HUERFANA pasa a DESCARTADA (nota obligatoria).
--   CAUSA     (@causa_id de CausasParo) anota la causa y marca resuelto_por / resuelto_en.
-- Audita SESION_RESOLVER. Devuelve la sesion: sesion_id, toma_num, inicio, fin, estado, equipo_num, causa_id, resuelto_en.
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_sesion_resolver
    @sesion_id     BIGINT,
    @accion        VARCHAR(10),
    @usuario_id    UNIQUEIDENTIFIER,
    @equipo_codigo VARCHAR(30)   = NULL,
    @causa_id      SMALLINT      = NULL,
    @nota          NVARCHAR(300) = NULL,
    @ip_origen     VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @accion = UPPER(LTRIM(RTRIM(ISNULL(@accion, ''))));
    SET @nota = NULLIF(LTRIM(RTRIM(@nota)), N'');
    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = CAST(@sesion_id AS NVARCHAR(30));
    EXEC dbo.sp_vx_actor_admin_verificar @usuario_id, 'SESION_RESOLVER', 'SesionesMarcha', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @accion NOT IN ('ASOCIAR', 'DESCARTAR', 'CAUSA') THROW 50400, N'Accion invalida: ASOCIAR, DESCARTAR o CAUSA.', 1;

    BEGIN TRANSACTION;
    DECLARE @toma SMALLINT, @inicio DATETIME2(0), @fin DATETIME2(0), @ult DATETIME2(0), @estado VARCHAR(16), @eq_ant SMALLINT;
    SELECT @toma = toma_num, @inicio = inicio, @fin = fin, @ult = ultima_lectura, @estado = estado, @eq_ant = equipo_num
    FROM dbo.SesionesMarcha WITH (UPDLOCK) WHERE sesion_id = @sesion_id;
    IF @toma IS NULL THROW 50404, N'La sesion no existe.', 1;

    DECLARE @ahora DATETIME2(0) = SYSUTCDATETIME();
    IF @accion = 'ASOCIAR'
    BEGIN
        IF @fin IS NULL THROW 50409, N'La sesion sigue abierta.', 1;
        IF EXISTS (SELECT 1 FROM dbo.CompilacionesMensuales c WHERE c.purgado_utc IS NOT NULL
                   AND c.mes = DATEFROMPARTS(YEAR(@inicio), MONTH(@inicio), 1))
            THROW 50409, N'El mes de la sesion ya fue purgado: no se puede asociar a mano.', 1;
        DECLARE @eq_num SMALLINT, @eq_id UNIQUEIDENTIFIER;
        SELECT @eq_num = e.equipo_num, @eq_id = e.equipo_id FROM dbo.EquiposCero c JOIN dbo.Equipos e ON e.equipo_id = c.equipo_id WHERE c.codigo = @equipo_codigo;
        IF @eq_num IS NULL THROW 50404, N'El CERO no existe.', 1;
        UPDATE dbo.SesionesMarcha
        SET equipo_num = @eq_num, estado = 'ASOCIADA_A_MANO', asociada_por = @usuario_id, asociada_nota = @nota,
            sonda_id = (SELECT TOP (1) a.sonda_id FROM dbo.AsignacionSondaCero a WHERE a.equipo_id = @eq_id AND a.desde <= @inicio AND (a.hasta IS NULL OR a.hasta > @inicio) ORDER BY a.desde DESC)
        WHERE sesion_id = @sesion_id;
        UPDATE dbo.LecturasInversor5min SET equipo_num = @eq_num
        WHERE toma_num = @toma AND instante >= @inicio AND instante <= @ult AND seg_marcha > 0;
    END
    ELSE IF @accion = 'DESCARTAR'
    BEGIN
        IF @estado <> 'HUERFANA' THROW 50409, N'Solo se descarta una sesion huerfana.', 1;
        IF @nota IS NULL THROW 50400, N'La nota es obligatoria.', 1;
        UPDATE dbo.SesionesMarcha SET estado = 'DESCARTADA', asociada_por = @usuario_id, asociada_nota = @nota WHERE sesion_id = @sesion_id;
    END
    ELSE
    BEGIN
        IF @causa_id IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.CausasParo WHERE causa_id = @causa_id)
            THROW 50404, N'La causa no existe.', 1;
        UPDATE dbo.SesionesMarcha SET causa_id = @causa_id, resuelto_por = @usuario_id, resuelto_en = @ahora WHERE sesion_id = @sesion_id;
    END

    DECLARE @d NVARCHAR(MAX) = (SELECT @accion AS accion, @equipo_codigo AS equipo, @causa_id AS causa_id, @estado AS estado_anterior FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC dbo.sp_vx_planta_auditar @usuario_id, @username, @contexto, 'SESION_RESOLVER', 'SesionesMarcha', @id_texto, NULL, @d, @nota, @ip_origen;
    COMMIT TRANSACTION;

    SELECT sesion_id, toma_num, inicio, fin, estado, equipo_num, causa_id, resuelto_en FROM dbo.SesionesMarcha WHERE sesion_id = @sesion_id;
END
GO
