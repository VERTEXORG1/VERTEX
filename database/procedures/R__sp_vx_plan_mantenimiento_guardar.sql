SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_plan_mantenimiento_guardar.sql  (F07 / S2, V025)
-- Guarda un plan de mantenimiento (PlanesMantenimiento) de un perfil o de un equipo.
--   Sin @plan_id: crea un plan nuevo (@perfil_id o @equipo_id; @base CALENDARIO con @cada_dias, o HORAS con @cada_horas;
--   @vigente_desde, default la fecha de @instante). Cierra el plan vigente anterior del mismo dueno y base
--   (vigente_hasta = el dia anterior); si el anterior empezo ese dia o despues, 50409.
--   Con @plan_id: edita cada_dias, cada_horas y vigente_hasta (NULL = sin cambio).
--   Valores > 0 (50400). Solo ADMINISTRADOR o ING_MANTENIMIENTO (50403). Audita PLAN_MANTENIMIENTO_GUARDAR.
-- Devuelve la fila del plan.
-- @motivo (opcional, ultimo parametro; mejoras 16/21): lo que escribio la persona viaja a Auditoria.motivo; sin el, el texto automatico de siempre.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_plan_mantenimiento_guardar
    @actor_id      UNIQUEIDENTIFIER,
    @plan_id       INT = NULL,
    @perfil_id     UNIQUEIDENTIFIER = NULL,
    @equipo_id     UNIQUEIDENTIFIER = NULL,
    @base          VARCHAR(10) = NULL,
    @cada_dias     SMALLINT = NULL,
    @cada_horas    INT = NULL,
    @vigente_desde DATE = NULL,
    @vigente_hasta DATE = NULL,
    @ip_origen     VARCHAR(45) = NULL,
    @instante      DATETIME2(3) = NULL,
    @motivo        NVARCHAR(300) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    SET @base = UPPER(NULLIF(LTRIM(RTRIM(@base)), ''));
    DECLARE @id_texto NVARCHAR(100) = CAST(@plan_id AS NVARCHAR(100)), @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_mantenimiento_verificar @actor_id, 'PLAN_MANTENIMIENTO_GUARDAR', 'PlanesMantenimiento', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF NOT EXISTS (SELECT 1 FROM dbo.UsuarioRoles ur JOIN dbo.Roles r ON r.rol_id = ur.rol_id
                   WHERE ur.usuario_id = @actor_id AND r.codigo IN ('ADMINISTRADOR', 'ING_MANTENIMIENTO'))
        THROW 50403, N'No tienes permiso para esta accion.', 1;
    IF @cada_dias <= 0 OR @cada_horas <= 0
        THROW 50400, N'Los dias y las horas del plan deben ser mayores que cero.', 1;

    BEGIN TRANSACTION;
    DECLARE @id INT = @plan_id, @antes NVARCHAR(MAX);
    IF @id IS NOT NULL
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM dbo.PlanesMantenimiento WITH (UPDLOCK, HOLDLOCK) WHERE plan_id = @id) THROW 50404, N'El plan no existe.', 1;
        SET @antes = (SELECT base, cada_dias, cada_horas, vigente_desde, vigente_hasta FROM dbo.PlanesMantenimiento WHERE plan_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        IF @vigente_hasta IS NOT NULL AND @vigente_hasta < (SELECT vigente_desde FROM dbo.PlanesMantenimiento WHERE plan_id = @id)
            THROW 50400, N'La vigencia termina antes de empezar.', 1;
        UPDATE dbo.PlanesMantenimiento
        SET cada_dias = CASE WHEN base = 'CALENDARIO' THEN ISNULL(@cada_dias, cada_dias) ELSE cada_dias END,
            cada_horas = CASE WHEN base = 'HORAS' THEN ISNULL(@cada_horas, cada_horas) ELSE cada_horas END,
            vigente_hasta = ISNULL(@vigente_hasta, vigente_hasta)
        WHERE plan_id = @id;
    END
    ELSE
    BEGIN
        IF (@perfil_id IS NULL AND @equipo_id IS NULL) OR (@perfil_id IS NOT NULL AND @equipo_id IS NOT NULL)
            THROW 50400, N'Indica el perfil o el equipo (uno solo).', 1;
        IF @base IS NULL OR @base NOT IN ('CALENDARIO', 'HORAS')
            THROW 50400, N'La base es CALENDARIO u HORAS.', 1;
        IF (@base = 'CALENDARIO' AND @cada_dias IS NULL) OR (@base = 'HORAS' AND @cada_horas IS NULL)
            THROW 50400, N'Falta el intervalo del plan.', 1;
        IF @perfil_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.PerfilesEquipo WHERE perfil_id = @perfil_id) THROW 50404, N'El perfil no existe.', 1;
        IF @equipo_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.Equipos WHERE equipo_id = @equipo_id) THROW 50404, N'El equipo no existe.', 1;
        SET @vigente_desde = ISNULL(@vigente_desde, CAST(ISNULL(@instante, SYSUTCDATETIME()) AS DATE));

        DECLARE @prev INT, @prev_desde DATE;
        SELECT @prev = plan_id, @prev_desde = vigente_desde FROM dbo.PlanesMantenimiento WITH (UPDLOCK, HOLDLOCK)
        WHERE base = @base AND vigente_hasta IS NULL 
          AND ((@perfil_id IS NOT NULL AND perfil_id = @perfil_id) OR (@equipo_id IS NOT NULL AND equipo_id = @equipo_id));
        IF @prev IS NOT NULL AND @prev_desde >= @vigente_desde
            THROW 50409, N'Ya hay un plan vigente desde esa fecha o una posterior.', 1;
        IF @prev IS NOT NULL
            UPDATE dbo.PlanesMantenimiento SET vigente_hasta = DATEADD(DAY, -1, @vigente_desde) WHERE plan_id = @prev;
        INSERT INTO dbo.PlanesMantenimiento (perfil_id, equipo_id, base, cada_dias, cada_horas, vigente_desde, vigente_hasta)
        VALUES (@perfil_id, @equipo_id, @base, CASE WHEN @base = 'CALENDARIO' THEN @cada_dias END, CASE WHEN @base = 'HORAS' THEN @cada_horas END,
                @vigente_desde, @vigente_hasta);
        SET @id = SCOPE_IDENTITY();
    END
    DECLARE @despues NVARCHAR(MAX) = (SELECT base, cada_dias, cada_horas, vigente_desde, vigente_hasta FROM dbo.PlanesMantenimiento WHERE plan_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @pid NVARCHAR(100) = CAST(@id AS NVARCHAR(100));
    SET @motivo = ISNULL(@motivo, N'Plan de mantenimiento guardado');
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'PLAN_MANTENIMIENTO_GUARDAR', 'PlanesMantenimiento', @pid, @antes, @despues,
                                  @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT * FROM dbo.PlanesMantenimiento WHERE plan_id = @id;
END
GO
