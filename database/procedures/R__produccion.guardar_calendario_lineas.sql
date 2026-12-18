SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__produccion.guardar_calendario_lineas.sql  (F07, esquema v2; version de R__sp_vx_calendario_lineas_guardar.sql)
-- ESCRITA, SIN APLICAR. Guarda un periodo de produccion.CalendarioSistemas (antes CalendarioLineas; tambien lo llama el minado). MISMA logica y errores (50400/50403/50404/50409), mismo particionado y recortes de periodos,
-- mismo aviso (LINEAS_APAGADAS_PROGRAMA via sistema.valor_parametro) y rotacion. Pestana PRODUCCION con nivel EDITAR (el ADMINISTRADOR siempre; V088). Audita CALENDARIO_LINEA_GUARDAR (entidad CalendarioSistemas) en seguridad.Auditoria.
-- CAMBIOS DE FIRMA (guid -> numero): @linea_id UNIQUEIDENTIFIER -> @sistema_id SMALLINT. Salida: linea_id -> sistema_id, linea_codigo -> sistema_codigo (resto igual: cal_id, desde, hasta, estado, cambio, apagadas_simultaneas, aviso, rotacion).
--   cal_id sigue INT. Los mensajes dicen «sistema» donde decian «linea». El valor LINEAS_APAGADAS_PROGRAMA cuenta sistemas apagados por programa (igual que antes contaba lineas).
-- Requiere R__seguridad.verificar_actor.sql y R__sistema.valor_parametro.sql. REVERSA: DROP PROCEDURE produccion.guardar_calendario_lineas;
-- ============================================================
CREATE OR ALTER PROCEDURE produccion.guardar_calendario_lineas
    @actor_id  UNIQUEIDENTIFIER,
    @sistema_id SMALLINT,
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
    DECLARE @id_texto NVARCHAR(100) = CAST(@sistema_id AS NVARCHAR(100)), @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC seguridad.verificar_actor @actor_id, NULL, 'CALENDARIO_LINEA_GUARDAR', 'CalendarioSistemas', @id_texto, @ip_origen,
                                      @username OUTPUT, @contexto OUTPUT, @pestanas = 'PRODUCCION';

    DECLARE @sistema_cod VARCHAR(30) = (SELECT codigo FROM planta.Sistemas WHERE sistema_id = @sistema_id);
    IF @sistema_cod IS NULL
        THROW 50404, N'El sistema no existe.', 1;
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
    SELECT @n_solapes = COUNT(*) FROM produccion.CalendarioSistemas WITH (UPDLOCK, HOLDLOCK)
    WHERE sistema_id = @sistema_id AND desde < ISNULL(@hasta, @tope) AND ISNULL(hasta, @tope) > @desde;

    IF @n_solapes > 0
    BEGIN
        SELECT TOP (1) @vig_id = cal_id, @vig_desde = desde, @vig_estado = estado, @vig_motivo = motivo, @vig_origen = origen
        FROM produccion.CalendarioSistemas
        WHERE sistema_id = @sistema_id AND hasta IS NULL AND desde < @desde;

        IF @n_solapes > 1 AND @vig_id IS NOT NULL   -- sin vigente que partir, el solape lo resuelve (o rechaza) el recorte de mas abajo
        BEGIN
            SELECT TOP (1) @otro = CONCAT(CONVERT(VARCHAR(16), desde, 120), N' a ', ISNULL(CONVERT(VARCHAR(16), hasta, 120), N'sin fin'))
            FROM produccion.CalendarioSistemas
            WHERE sistema_id = @sistema_id AND desde < ISNULL(@hasta, @tope) AND ISNULL(hasta, @tope) > @desde
              AND NOT (hasta IS NULL AND desde < @desde)
            ORDER BY desde;
            DECLARE @msg NVARCHAR(300) = CONCAT(N'El periodo se solapa con otro del sistema ', @sistema_cod, N' (', @otro, N').');
            THROW 50409, @msg, 1;
        END
    END

    -- Recorte de periodos cerrados (sin vigente que partir): ver cabecera
    DECLARE @recorta BIT = 0;
    IF @n_solapes > 0 AND @vig_id IS NULL AND NOT EXISTS (
           SELECT 1 FROM produccion.CalendarioSistemas
           WHERE sistema_id = @sistema_id AND desde < ISNULL(@hasta, @tope) AND ISNULL(hasta, @tope) > @desde
             AND (hasta IS NULL OR (desde >= @desde AND hasta <= ISNULL(@hasta, @tope))))
       AND (SELECT COUNT(*) FROM produccion.CalendarioSistemas WHERE sistema_id = @sistema_id AND desde < @desde AND hasta > @desde) <= 1
       AND (SELECT COUNT(*) FROM produccion.CalendarioSistemas WHERE sistema_id = @sistema_id AND desde >= @desde AND desde < ISNULL(@hasta, @tope) AND hasta > ISNULL(@hasta, @tope)) <= 1
        SET @recorta = 1;
    IF @n_solapes > 0 AND @vig_id IS NULL AND @recorta = 0
    BEGIN
        SELECT TOP (1) @otro = CONCAT(CONVERT(VARCHAR(16), desde, 120), N' a ', ISNULL(CONVERT(VARCHAR(16), hasta, 120), N'sin fin'))
        FROM produccion.CalendarioSistemas WHERE sistema_id = @sistema_id AND desde < ISNULL(@hasta, @tope) AND ISNULL(hasta, @tope) > @desde ORDER BY desde;
        DECLARE @msg2 NVARCHAR(300) = CONCAT(N'El periodo se solapa con otro del sistema ', @sistema_cod, N' (', @otro, N').');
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
            UPDATE produccion.CalendarioSistemas SET hasta = @desde WHERE cal_id = @vig_id;

        IF @recorta = 1
        BEGIN
            DECLARE @t_id INT, @t_hasta DATETIME2(0), @t_estado VARCHAR(16), @t_motivo NVARCHAR(300);
            SELECT TOP (1) @t_id = cal_id, @t_hasta = hasta, @t_estado = estado, @t_motivo = motivo
            FROM produccion.CalendarioSistemas WHERE sistema_id = @sistema_id AND desde < @desde AND hasta > @desde;
            IF @t_id IS NOT NULL
            BEGIN
                UPDATE produccion.CalendarioSistemas SET hasta = @desde WHERE cal_id = @t_id;
                IF @hasta IS NOT NULL AND @t_hasta > @hasta
                    INSERT INTO produccion.CalendarioSistemas (sistema_id, desde, hasta, estado, motivo, registrado_por, origen)
                    VALUES (@sistema_id, @hasta, @t_hasta, @t_estado, ISNULL(@t_motivo, N'Continuacion del periodo partido'), @actor_id, @origen);
            END
            IF @hasta IS NOT NULL
                UPDATE produccion.CalendarioSistemas SET desde = @hasta
                WHERE sistema_id = @sistema_id AND desde >= @desde AND desde < @hasta AND hasta > @hasta;
        END

        INSERT INTO produccion.CalendarioSistemas (sistema_id, desde, hasta, estado, motivo, registrado_por, origen)
        VALUES (@sistema_id, @desde, @hasta, @estado, @motivo, @actor_id, @origen);
        SET @cal_id = SCOPE_IDENTITY();

        IF @vig_id IS NOT NULL AND @hasta IS NOT NULL
            INSERT INTO produccion.CalendarioSistemas (sistema_id, desde, hasta, estado, motivo, registrado_por, origen)
            VALUES (@sistema_id, @hasta, NULL, @vig_estado, ISNULL(@vig_motivo, N'Continuacion del periodo partido'), @actor_id, @origen);

        DECLARE @antes NVARCHAR(MAX) = CASE WHEN @vig_id IS NULL THEN NULL
                                            ELSE (SELECT @vig_desde AS desde, @vig_estado AS estado, CAST(NULL AS DATETIME2(0)) AS hasta FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES) END;
        DECLARE @despues NVARCHAR(MAX) = (SELECT @desde AS desde, @hasta AS hasta, @estado AS estado, @origen AS origen FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        DECLARE @motivo_aud NVARCHAR(300) = LEFT(CONCAT(@sistema_cod, N' ', @estado, N' desde ', CONVERT(VARCHAR(16), @desde, 120),
                                                         ISNULL(N' hasta ' + CONVERT(VARCHAR(16), @hasta, 120), N''), ISNULL(N': ' + @motivo, N'')), 300);
        EXEC seguridad.auditar @actor_id, @username, @contexto, 'CALENDARIO_LINEA_GUARDAR', 'CalendarioSistemas', @id_texto,
                                      @antes, @despues, @motivo_aud, @ip_origen;
    END

    -- Aviso y rotacion en el instante de inicio
    DECLARE @max INT = TRY_CAST(sistema.valor_parametro('LINEAS_APAGADAS_PROGRAMA', 'GLOBAL', NULL, @desde) AS INT);
    DECLARE @antes_t DATETIME2(0) = DATEADD(SECOND, -1, @desde);
    DECLARE @apagadas INT = (SELECT COUNT(DISTINCT sistema_id) FROM produccion.CalendarioSistemas
                             WHERE estado = 'APAGADA_PROGRAMA' AND desde <= @desde AND (hasta IS NULL OR hasta > @desde));
    DECLARE @entran INT = (SELECT COUNT(DISTINCT a.sistema_id) FROM produccion.CalendarioSistemas a
                           WHERE a.estado = 'APAGADA_PROGRAMA' AND a.desde <= @desde AND (a.hasta IS NULL OR a.hasta > @desde)
                             AND NOT EXISTS (SELECT 1 FROM produccion.CalendarioSistemas b WHERE b.sistema_id = a.sistema_id AND b.estado = 'APAGADA_PROGRAMA'
                                             AND b.desde <= @antes_t AND (b.hasta IS NULL OR b.hasta > @antes_t)));
    DECLARE @salen INT = (SELECT COUNT(DISTINCT b.sistema_id) FROM produccion.CalendarioSistemas b
                          WHERE b.estado = 'APAGADA_PROGRAMA' AND b.desde <= @antes_t AND (b.hasta IS NULL OR b.hasta > @antes_t)
                            AND NOT EXISTS (SELECT 1 FROM produccion.CalendarioSistemas a WHERE a.sistema_id = b.sistema_id AND a.estado = 'APAGADA_PROGRAMA'
                                            AND a.desde <= @desde AND (a.hasta IS NULL OR a.hasta > @desde)));

    COMMIT TRANSACTION;

    SELECT c.cal_id, c.sistema_id, @sistema_cod AS sistema_codigo, c.desde, c.hasta, c.estado, @cambio AS cambio,
           @apagadas AS apagadas_simultaneas,
           CASE WHEN @max IS NOT NULL AND @apagadas > @max
                THEN CONCAT(N'Hay ', @apagadas, N' lineas apagadas por programa a la vez (lo habitual es ', @max, N').') END AS aviso,
           CAST(CASE WHEN @entran > 0 AND @salen > 0 THEN 1 ELSE 0 END AS BIT) AS rotacion
    FROM produccion.CalendarioSistemas c WHERE c.cal_id = @cal_id;
END
GO

GO
