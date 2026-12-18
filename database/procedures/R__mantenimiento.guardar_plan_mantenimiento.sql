SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__mantenimiento.guardar_plan_mantenimiento.sql  (F07, esquema v2; version de R__sp_vx_plan_mantenimiento_guardar.sql)
-- ESCRITA, SIN APLICAR. Guarda un plan de mantenimiento.PlanesMantenimiento de un tipo de equipo o de un equipo. Misma logica (cierra el plan vigente anterior del mismo dueno y base; 50409 si empezo ese dia o despues;
-- edicion de intervalos y vigencia). Solo ADMINISTRADOR o ING_MANTENIMIENTO (50403). Audita PLAN_MANTENIMIENTO_GUARDAR. Errores 50400/50403/50404/50409.
-- CAMBIOS DE FIRMA: @perfil_id UNIQUEIDENTIFIER -> @tipo_equipo_num SMALLINT (PerfilesEquipo absorbida en planta.TiposEquipo);  @equipo_id -> @equipo_num SMALLINT.
--   NUEVOS (base CONDICION, que la tabla nueva admite): @variable_num SMALLINT, @limite DECIMAL(12,3), @sentido VARCHAR(5) (MAYOR|MENOR), @duracion_min INT. @base: CALENDARIO | HORAS | CONDICION.
--   En edicion tambien se pueden cambiar limite y duracion_min (NULL = sin cambio).
-- Devuelve la fila del plan.
-- Requiere R__seguridad.verificar_actor.sql. REVERSA: DROP PROCEDURE mantenimiento.guardar_plan_mantenimiento;
-- ============================================================
CREATE OR ALTER PROCEDURE mantenimiento.guardar_plan_mantenimiento
    @actor_id        UNIQUEIDENTIFIER,
    @plan_id         INT = NULL,
    @tipo_equipo_num SMALLINT = NULL,
    @equipo_num      SMALLINT = NULL,
    @base            VARCHAR(10) = NULL,
    @cada_dias       SMALLINT = NULL,
    @cada_horas      INT = NULL,
    @variable_num    SMALLINT = NULL,
    @limite          DECIMAL(12, 3) = NULL,
    @sentido         VARCHAR(5) = NULL,
    @duracion_min    INT = NULL,
    @vigente_desde   DATE = NULL,
    @vigente_hasta   DATE = NULL,
    @ip_origen       VARCHAR(45) = NULL,
    @instante        DATETIME2(3) = NULL,
    @motivo          NVARCHAR(300) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    SET @base = UPPER(NULLIF(LTRIM(RTRIM(@base)), ''));
    SET @sentido = UPPER(NULLIF(LTRIM(RTRIM(@sentido)), ''));
    DECLARE @id_texto NVARCHAR(100) = CAST(@plan_id AS NVARCHAR(100)), @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC seguridad.verificar_actor @actor_id, 'ADMINISTRADOR,ING_MANTENIMIENTO', 'PLAN_MANTENIMIENTO_GUARDAR', 'PlanesMantenimiento', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @cada_dias <= 0 OR @cada_horas <= 0 OR @duracion_min <= 0
        THROW 50400, N'Los dias, las horas y la duracion del plan deben ser mayores que cero.', 1;
    IF @sentido IS NOT NULL AND @sentido NOT IN ('MAYOR', 'MENOR')
        THROW 50400, N'El sentido es MAYOR o MENOR.', 1;

    BEGIN TRANSACTION;

    DECLARE @id INT = @plan_id, @antes NVARCHAR(MAX);
    IF @id IS NOT NULL
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM mantenimiento.PlanesMantenimiento WITH (UPDLOCK, HOLDLOCK) WHERE plan_id = @id) THROW 50404, N'El plan no existe.', 1;
        SET @antes = (SELECT base, cada_dias, cada_horas, variable_num, limite, sentido, duracion_min, vigente_desde, vigente_hasta FROM mantenimiento.PlanesMantenimiento WHERE plan_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        IF @vigente_hasta IS NOT NULL AND @vigente_hasta < (SELECT vigente_desde FROM mantenimiento.PlanesMantenimiento WHERE plan_id = @id)
            THROW 50400, N'La vigencia termina antes de empezar.', 1;
        UPDATE mantenimiento.PlanesMantenimiento
        SET cada_dias = CASE WHEN base = 'CALENDARIO' THEN ISNULL(@cada_dias, cada_dias) ELSE cada_dias END,
            cada_horas = CASE WHEN base = 'HORAS' THEN ISNULL(@cada_horas, cada_horas) ELSE cada_horas END,
            limite = CASE WHEN base = 'CONDICION' THEN ISNULL(@limite, limite) ELSE limite END,
            duracion_min = CASE WHEN base = 'CONDICION' THEN ISNULL(@duracion_min, duracion_min) ELSE duracion_min END,
            vigente_hasta = ISNULL(@vigente_hasta, vigente_hasta)
        WHERE plan_id = @id;
    END
    ELSE
    BEGIN
        IF (@tipo_equipo_num IS NULL AND @equipo_num IS NULL) OR (@tipo_equipo_num IS NOT NULL AND @equipo_num IS NOT NULL)
            THROW 50400, N'Indica el tipo de equipo o el equipo (uno solo).', 1;
        IF @base IS NULL OR @base NOT IN ('CALENDARIO', 'HORAS', 'CONDICION')
            THROW 50400, N'La base es CALENDARIO, HORAS o CONDICION.', 1;
        IF (@base = 'CALENDARIO' AND @cada_dias IS NULL) OR (@base = 'HORAS' AND @cada_horas IS NULL)
            THROW 50400, N'Falta el intervalo del plan.', 1;
        IF @base = 'CONDICION' AND (@variable_num IS NULL OR @limite IS NULL OR @sentido IS NULL OR @duracion_min IS NULL)
            THROW 50400, N'Un plan por condicion necesita variable, limite, sentido y duracion.', 1;
        IF @base = 'CONDICION' AND NOT EXISTS (SELECT 1 FROM red.Variables WHERE variable_num = @variable_num)
            THROW 50404, N'La variable no existe.', 1;
        IF @tipo_equipo_num IS NOT NULL AND NOT EXISTS (SELECT 1 FROM planta.TiposEquipo WHERE tipo_equipo_num = @tipo_equipo_num) THROW 50404, N'El tipo de equipo no existe.', 1;
        IF @equipo_num IS NOT NULL AND NOT EXISTS (SELECT 1 FROM planta.Equipos WHERE equipo_num = @equipo_num) THROW 50404, N'El equipo no existe.', 1;
        SET @vigente_desde = ISNULL(@vigente_desde, CAST(ISNULL(@instante, SYSUTCDATETIME()) AS DATE));

        DECLARE @prev INT, @prev_desde DATE;
        SELECT @prev = plan_id, @prev_desde = vigente_desde FROM mantenimiento.PlanesMantenimiento WITH (UPDLOCK, HOLDLOCK)
        WHERE base = @base AND vigente_hasta IS NULL
          AND (@base <> 'CONDICION' OR variable_num = @variable_num)
          AND ((@tipo_equipo_num IS NOT NULL AND tipo_equipo_num = @tipo_equipo_num) OR (@equipo_num IS NOT NULL AND equipo_num = @equipo_num));
        IF @prev IS NOT NULL AND @prev_desde >= @vigente_desde
            THROW 50409, N'Ya hay un plan vigente desde esa fecha o una posterior.', 1;
        IF @prev IS NOT NULL
            UPDATE mantenimiento.PlanesMantenimiento SET vigente_hasta = DATEADD(DAY, -1, @vigente_desde) WHERE plan_id = @prev;

        INSERT INTO mantenimiento.PlanesMantenimiento (tipo_equipo_num, equipo_num, base, cada_dias, cada_horas, variable_num, limite, sentido, duracion_min, vigente_desde, vigente_hasta)
        VALUES (@tipo_equipo_num, @equipo_num, @base, CASE WHEN @base = 'CALENDARIO' THEN @cada_dias END, CASE WHEN @base = 'HORAS' THEN @cada_horas END,
                CASE WHEN @base = 'CONDICION' THEN @variable_num END, CASE WHEN @base = 'CONDICION' THEN @limite END,
                CASE WHEN @base = 'CONDICION' THEN @sentido END, CASE WHEN @base = 'CONDICION' THEN @duracion_min END,
                @vigente_desde, @vigente_hasta);
        SET @id = CAST(SCOPE_IDENTITY() AS INT);
    END

    DECLARE @despues NVARCHAR(MAX) = (SELECT base, cada_dias, cada_horas, variable_num, limite, sentido, duracion_min, vigente_desde, vigente_hasta FROM mantenimiento.PlanesMantenimiento WHERE plan_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @pid NVARCHAR(100) = CAST(@id AS NVARCHAR(100));
    SET @motivo = ISNULL(@motivo, N'Plan de mantenimiento guardado');
    EXEC seguridad.auditar @actor_id, @username, @contexto, 'PLAN_MANTENIMIENTO_GUARDAR', 'PlanesMantenimiento', @pid, @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT * FROM mantenimiento.PlanesMantenimiento WHERE plan_id = @id;
END
GO
