SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_calendario_lineas_guardar.sql  (F07 / S2, V023, C3-16)
-- Guarda un periodo de CalendarioLineas (Produccion › Calendario › «Guardar periodo»; tambien lo llama el minado).
--   @linea_id, @desde (incluido), @hasta (excluido; NULL = sin fin, queda como el periodo vigente),
--   @estado ACTIVA | APAGADA_PROGRAMA | PARO_PROGRAMADO, @motivo (opcional), @origen MANUAL | MINADO.
-- Reglas:
--   * Rechaza (50409) el solape con cualquier periodo de la misma linea, salvo el periodo vigente (hasta NULL) que
--     empieza antes de @desde: ese se PARTE (su hasta pasa a @desde) y, si el periodo nuevo tiene fin, se abre una
--     continuacion con el estado anterior desde @hasta, de modo que siga habiendo un solo periodo vigente.
--   * [09/12/2026] Tambien se acepta el solape con periodos YA CERRADOS (hasta no NULL) si el periodo nuevo solo les muerde la cola o
--     la cabeza: el que empieza antes de @desde se recorta (hasta = @desde; si termina despues de @hasta, queda una continuacion con
--     su mismo estado desde @hasta) y el que termina despues de @hasta se recorta (desde = @hasta). Un periodo cerrado contenido por
--     completo, o el vigente cuando el nuevo empieza antes que el, se rechazan (50409): el calendario nunca se borra.
--   * hasta > desde (50400); linea inexistente (50404); estado no valido (50400). Se permite el retroactivo.
--   * Si el mismo estado ya cubre ese rango en el periodo vigente, no cambia nada (cambio = 0).
--   * Aviso (no rechazo): si al inicio del periodo hay mas lineas APAGADA_PROGRAMA que LINEAS_APAGADAS_PROGRAMA
--     (fn_vx_parametro, 2 hoy), devuelve el aviso. `rotacion` = 1 si una linea que estaba apagada paso a activa y otra
--     paso a apagada en ese instante.
-- Solo ADMINISTRADOR o DIRECTOR_PRODUCCION (50403). Audita CALENDARIO_LINEA_GUARDAR (el calendario nunca se borra).
-- Devuelve: cal_id, linea_id, linea_codigo, desde, hasta, estado, cambio, apagadas_simultaneas, aviso, rotacion.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_calendario_lineas_guardar
    @actor_id  UNIQUEIDENTIFIER,
    @linea_id  UNIQUEIDENTIFIER,
    @desde     DATETIME2(0),
    @hasta     DATETIME2(0) = NULL,
    @estado    VARCHAR(16),
    @motivo    NVARCHAR(300) = NULL,
    @origen    VARCHAR(10) = 'MANUAL',
    @ip_origen VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @estado = UPPER(LTRIM(RTRIM(@estado)));
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    SET @origen = UPPER(ISNULL(@origen, 'MANUAL'));
    DECLARE @id_texto NVARCHAR(100) = CAST(@linea_id AS NVARCHAR(100)), @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_produccion_verificar @actor_id, 'CALENDARIO_LINEA_GUARDAR', 'CalendarioLineas', @id_texto, @ip_origen,
                                              @username OUTPUT, @contexto OUTPUT;

    DECLARE @linea_cod VARCHAR(30) = (SELECT codigo FROM dbo.Lineas WHERE linea_id = @linea_id);
    IF @linea_cod IS NULL
        THROW 50404, N'La linea no existe.', 1;
    IF @estado IS NULL OR @estado NOT IN ('ACTIVA', 'APAGADA_PROGRAMA', 'PARO_PROGRAMADO')
        THROW 50400, N'Estado no valido: activa, apagada por programa o paro programado.', 1;
    IF @origen NOT IN ('MANUAL', 'MINADO')
        THROW 50400, N'Origen no valido.', 1;
    IF @desde IS NULL
        THROW 50400, N'Indica desde cuando.', 1;
    IF @hasta IS NOT NULL AND @hasta <= @desde
        THROW 50400, N'El fin del periodo debe ser despues del inicio.', 1;

    BEGIN TRANSACTION;

    DECLARE @tope DATETIME2(0) = '9999-12-31';
    DECLARE @vig_id INT, @vig_desde DATETIME2(0), @vig_estado VARCHAR(16), @vig_motivo NVARCHAR(300), @vig_origen VARCHAR(10);
    DECLARE @n_solapes INT = 0, @otro NVARCHAR(200);

    -- Periodos que se tocan (con bloqueo, para que dos guardados a la vez no se pisen)
    SELECT @n_solapes = COUNT(*) FROM dbo.CalendarioLineas WITH (UPDLOCK, HOLDLOCK)
    WHERE linea_id = @linea_id AND desde < ISNULL(@hasta, @tope) AND ISNULL(hasta, @tope) > @desde;

    IF @n_solapes > 0
    BEGIN
        SELECT TOP (1) @vig_id = cal_id, @vig_desde = desde, @vig_estado = estado, @vig_motivo = motivo, @vig_origen = origen
        FROM dbo.CalendarioLineas
        WHERE linea_id = @linea_id AND hasta IS NULL AND desde < @desde;

        IF @n_solapes > 1 AND @vig_id IS NOT NULL   -- sin vigente que partir, el solape lo resuelve (o rechaza) el recorte de mas abajo
        BEGIN
            SELECT TOP (1) @otro = CONCAT(CONVERT(VARCHAR(16), desde, 120), N' a ', ISNULL(CONVERT(VARCHAR(16), hasta, 120), N'sin fin'))
            FROM dbo.CalendarioLineas
            WHERE linea_id = @linea_id AND desde < ISNULL(@hasta, @tope) AND ISNULL(hasta, @tope) > @desde
              AND NOT (hasta IS NULL AND desde < @desde)
            ORDER BY desde;
            DECLARE @msg NVARCHAR(300) = CONCAT(N'El periodo se solapa con otro de la linea ', @linea_cod, N' (', @otro, N').');
            THROW 50409, @msg, 1;
        END
    END

    -- Recorte de periodos cerrados (sin vigente que partir): ver cabecera
    DECLARE @recorta BIT = 0;
    IF @n_solapes > 0 AND @vig_id IS NULL AND NOT EXISTS (
           SELECT 1 FROM dbo.CalendarioLineas
           WHERE linea_id = @linea_id AND desde < ISNULL(@hasta, @tope) AND ISNULL(hasta, @tope) > @desde
             AND (hasta IS NULL OR (desde >= @desde AND hasta <= ISNULL(@hasta, @tope))))
       AND (SELECT COUNT(*) FROM dbo.CalendarioLineas WHERE linea_id = @linea_id AND desde < @desde AND hasta > @desde) <= 1
       AND (SELECT COUNT(*) FROM dbo.CalendarioLineas WHERE linea_id = @linea_id AND desde >= @desde AND desde < ISNULL(@hasta, @tope) AND hasta > ISNULL(@hasta, @tope)) <= 1
        SET @recorta = 1;
    IF @n_solapes > 0 AND @vig_id IS NULL AND @recorta = 0
    BEGIN
        SELECT TOP (1) @otro = CONCAT(CONVERT(VARCHAR(16), desde, 120), N' a ', ISNULL(CONVERT(VARCHAR(16), hasta, 120), N'sin fin'))
        FROM dbo.CalendarioLineas WHERE linea_id = @linea_id AND desde < ISNULL(@hasta, @tope) AND ISNULL(hasta, @tope) > @desde ORDER BY desde;
        DECLARE @msg2 NVARCHAR(300) = CONCAT(N'El periodo se solapa con otro de la linea ', @linea_cod, N' (', @otro, N').');
        THROW 50409, @msg2, 1;
    END

    DECLARE @cambio BIT = 1, @cal_id INT;
    IF @vig_id IS NOT NULL AND @vig_estado = @estado AND @hasta IS NULL
    BEGIN
        -- el vigente ya dice lo mismo desde antes: nada que partir
        SET @cambio = 0;
        SET @cal_id = @vig_id;
    END
    ELSE
    BEGIN
        IF @vig_id IS NOT NULL
            UPDATE dbo.CalendarioLineas SET hasta = @desde WHERE cal_id = @vig_id;

        IF @recorta = 1
        BEGIN
            DECLARE @t_id INT, @t_hasta DATETIME2(0), @t_estado VARCHAR(16), @t_motivo NVARCHAR(300);
            SELECT TOP (1) @t_id = cal_id, @t_hasta = hasta, @t_estado = estado, @t_motivo = motivo
            FROM dbo.CalendarioLineas WHERE linea_id = @linea_id AND desde < @desde AND hasta > @desde;
            IF @t_id IS NOT NULL
            BEGIN
                UPDATE dbo.CalendarioLineas SET hasta = @desde WHERE cal_id = @t_id;
                IF @hasta IS NOT NULL AND @t_hasta > @hasta
                    INSERT INTO dbo.CalendarioLineas (linea_id, desde, hasta, estado, motivo, registrado_por, origen)
                    VALUES (@linea_id, @hasta, @t_hasta, @t_estado, ISNULL(@t_motivo, N'Continuacion del periodo partido'), @actor_id, @origen);
            END
            IF @hasta IS NOT NULL
                UPDATE dbo.CalendarioLineas SET desde = @hasta
                WHERE linea_id = @linea_id AND desde >= @desde AND desde < @hasta AND hasta > @hasta;
        END

        INSERT INTO dbo.CalendarioLineas (linea_id, desde, hasta, estado, motivo, registrado_por, origen)
        VALUES (@linea_id, @desde, @hasta, @estado, @motivo, @actor_id, @origen);
        SET @cal_id = SCOPE_IDENTITY();

        IF @vig_id IS NOT NULL AND @hasta IS NOT NULL
            INSERT INTO dbo.CalendarioLineas (linea_id, desde, hasta, estado, motivo, registrado_por, origen)
            VALUES (@linea_id, @hasta, NULL, @vig_estado, ISNULL(@vig_motivo, N'Continuacion del periodo partido'), @actor_id, @origen);

        DECLARE @antes NVARCHAR(MAX) = CASE WHEN @vig_id IS NULL THEN NULL
                                            ELSE (SELECT @vig_desde AS desde, @vig_estado AS estado, CAST(NULL AS DATETIME2(0)) AS hasta FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES) END;
        DECLARE @despues NVARCHAR(MAX) = (SELECT @desde AS desde, @hasta AS hasta, @estado AS estado, @origen AS origen FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        DECLARE @motivo_aud NVARCHAR(300) = LEFT(CONCAT(@linea_cod, N' ', @estado, N' desde ', CONVERT(VARCHAR(16), @desde, 120),
                                                         ISNULL(N' hasta ' + CONVERT(VARCHAR(16), @hasta, 120), N''), ISNULL(N': ' + @motivo, N'')), 300);
        EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'CALENDARIO_LINEA_GUARDAR', 'CalendarioLineas', @id_texto,
                                      @antes, @despues, @motivo_aud, @ip_origen;
    END

    -- Aviso y rotacion en el instante de inicio
    DECLARE @max INT = TRY_CAST(dbo.fn_vx_parametro('LINEAS_APAGADAS_PROGRAMA', 'GLOBAL', NULL, @desde) AS INT);
    DECLARE @antes_t DATETIME2(0) = DATEADD(SECOND, -1, @desde);
    DECLARE @apagadas INT = (SELECT COUNT(DISTINCT linea_id) FROM dbo.CalendarioLineas
                             WHERE estado = 'APAGADA_PROGRAMA' AND desde <= @desde AND (hasta IS NULL OR hasta > @desde));
    DECLARE @entran INT = (SELECT COUNT(DISTINCT a.linea_id) FROM dbo.CalendarioLineas a
                           WHERE a.estado = 'APAGADA_PROGRAMA' AND a.desde <= @desde AND (a.hasta IS NULL OR a.hasta > @desde)
                             AND NOT EXISTS (SELECT 1 FROM dbo.CalendarioLineas b WHERE b.linea_id = a.linea_id AND b.estado = 'APAGADA_PROGRAMA'
                                             AND b.desde <= @antes_t AND (b.hasta IS NULL OR b.hasta > @antes_t)));
    DECLARE @salen INT = (SELECT COUNT(DISTINCT b.linea_id) FROM dbo.CalendarioLineas b
                          WHERE b.estado = 'APAGADA_PROGRAMA' AND b.desde <= @antes_t AND (b.hasta IS NULL OR b.hasta > @antes_t)
                            AND NOT EXISTS (SELECT 1 FROM dbo.CalendarioLineas a WHERE a.linea_id = b.linea_id AND a.estado = 'APAGADA_PROGRAMA'
                                            AND a.desde <= @desde AND (a.hasta IS NULL OR a.hasta > @desde)));

    COMMIT TRANSACTION;

    SELECT c.cal_id, c.linea_id, @linea_cod AS linea_codigo, c.desde, c.hasta, c.estado, @cambio AS cambio,
           @apagadas AS apagadas_simultaneas,
           CASE WHEN @max IS NOT NULL AND @apagadas > @max
                THEN CONCAT(N'Hay ', @apagadas, N' lineas apagadas por programa a la vez (lo habitual es ', @max, N').') END AS aviso,
           CAST(CASE WHEN @entran > 0 AND @salen > 0 THEN 1 ELSE 0 END AS BIT) AS rotacion
    FROM dbo.CalendarioLineas c WHERE c.cal_id = @cal_id;
END
GO
