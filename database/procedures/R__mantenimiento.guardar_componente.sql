SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__mantenimiento.guardar_componente.sql  (F07, esquema v2; version de R__sp_vx_componente_guardar.sql)
-- ESCRITA, SIN APLICAR. Alta o edicion de una pieza (mantenimiento.Componentes) y su instalacion en un equipo. Solo ADMINISTRADOR (50403). @motivo obligatorio. Audita COMPONENTE_GUARDAR.
-- Misma logica y errores (50400/50403/50404): identificacion por @componente_id o (@tipo_componente_codigo, @serie); @estado ACTIVO|BAJA; @equipo_codigo instala (cierra la instalacion vigente y abre la nueva),
--   '' la retira; una pieza de BAJA se retira de su equipo.
-- CAMBIOS DE FIRMA: @componente_id INT -> SMALLINT (mantenimiento.Componentes.componente_id no es IDENTITY: una pieza nueva toma MAX + 1 bajo bloqueo);  @intervencion_id -> @intervencion_num INT.
--   @tipo_componente_codigo se conserva por nombre pero ahora es el codigo de mantenimiento.Repuestos (el tipo es un repuesto; Componentes.repuesto_id).
-- Cambios internos: EquipoComponenteHistorial -> planta.AsignacionesEquipo (objeto y cual son columnas calculadas: no se escriben; equipo_num, desde/hasta, motivo, quien, intervencion_num; asignacion_num no es IDENTITY: MAX + 1).
--   La instalacion se cierra con hasta = @ahora, o desde + 1 s si no fuera posterior (CK_v2_Asig_fechas exige hasta > desde).
-- Devuelve: componente_id, tipo, serie, descripcion, estado, equipo (instalacion vigente), creado, cambio.
-- Requiere R__seguridad.verificar_actor.sql. REVERSA: DROP PROCEDURE mantenimiento.guardar_componente;
-- ============================================================
CREATE OR ALTER PROCEDURE mantenimiento.guardar_componente
    @actor_id               UNIQUEIDENTIFIER,
    @tipo_componente_codigo VARCHAR(30)  = NULL,
    @serie                  VARCHAR(50)  = NULL,
    @componente_id          SMALLINT     = NULL,
    @descripcion            NVARCHAR(200) = NULL,
    @estado                 VARCHAR(6)   = NULL,
    @equipo_codigo          VARCHAR(30)  = NULL,
    @desde                  DATETIME2(3) = NULL,
    @intervencion_num       INT          = NULL,
    @motivo                 NVARCHAR(300),
    @ip_origen              VARCHAR(45)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @tipo_componente_codigo = UPPER(NULLIF(LTRIM(RTRIM(@tipo_componente_codigo)), ''));
    SET @serie = NULLIF(LTRIM(RTRIM(@serie)), '');
    SET @estado = UPPER(NULLIF(LTRIM(RTRIM(@estado)), ''));
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20), @clave NVARCHAR(100) = ISNULL(CAST(@componente_id AS NVARCHAR(20)), CONCAT(@tipo_componente_codigo, N'/', @serie));
    EXEC seguridad.verificar_actor @actor_id, 'ADMINISTRADOR', 'COMPONENTE_GUARDAR', 'Componentes', @clave, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @estado IS NOT NULL AND @estado NOT IN ('ACTIVO', 'BAJA') THROW 50400, N'El estado debe ser ACTIVO o BAJA.', 1;
    IF @intervencion_num IS NOT NULL AND NOT EXISTS (SELECT 1 FROM mantenimiento.Intervenciones WHERE intervencion_num = @intervencion_num)
        THROW 50404, N'La intervencion no existe.', 1;

    DECLARE @tipo_id SMALLINT = NULL, @serializado BIT = 0;
    IF @tipo_componente_codigo IS NOT NULL
    BEGIN
        SELECT @tipo_id = repuesto_id, @serializado = es_serializado FROM mantenimiento.Repuestos WHERE codigo = @tipo_componente_codigo;
        IF @tipo_id IS NULL THROW 50404, N'El tipo de componente no existe.', 1;
    END
    DECLARE @equipo_num SMALLINT = NULL, @retirar BIT = 0;
    IF @equipo_codigo IS NOT NULL
    BEGIN
        IF LTRIM(RTRIM(@equipo_codigo)) = '' SET @retirar = 1;
        ELSE
        BEGIN
            SELECT @equipo_num = equipo_num FROM planta.Equipos WHERE codigo = UPPER(LTRIM(RTRIM(@equipo_codigo)));
            IF @equipo_num IS NULL THROW 50404, N'El equipo no existe.', 1;
        END
    END

    BEGIN TRANSACTION;

    DECLARE @id SMALLINT = @componente_id, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
    IF @id IS NOT NULL
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM mantenimiento.Componentes WITH (UPDLOCK, HOLDLOCK) WHERE componente_id = @id) THROW 50404, N'El componente no existe.', 1;
    END
    ELSE IF @tipo_id IS NOT NULL AND @serie IS NOT NULL
        SELECT @id = componente_id FROM mantenimiento.Componentes WITH (UPDLOCK, HOLDLOCK) WHERE repuesto_id = @tipo_id AND serie = @serie;

    IF @id IS NULL
    BEGIN
        IF @tipo_id IS NULL THROW 50400, N'El tipo de componente es obligatorio al crear una pieza.', 1;
        IF @serializado = 1 AND @serie IS NULL THROW 50400, N'Este tipo de componente es serializado: indique la serie.', 1;
        SET @creado = 1;
        SELECT @id = CAST(ISNULL(MAX(componente_id), 0) + 1 AS SMALLINT) FROM mantenimiento.Componentes WITH (UPDLOCK, HOLDLOCK);
        INSERT INTO mantenimiento.Componentes (componente_id, repuesto_id, serie, estado) VALUES (@id, @tipo_id, @serie, 'ACTIVO');
    END
    ELSE
        SET @antes = (SELECT serie, descripcion, estado, (SELECT TOP (1) h.equipo_num FROM planta.AsignacionesEquipo h WHERE h.componente_id = c.componente_id AND h.hasta IS NULL) AS equipo_num
                      FROM mantenimiento.Componentes c WHERE componente_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);

    UPDATE mantenimiento.Componentes SET descripcion = ISNULL(@descripcion, descripcion), estado = ISNULL(@estado, estado), serie = ISNULL(@serie, serie)
    WHERE componente_id = @id;

    DECLARE @ahora DATETIME2(3) = ISNULL(@desde, SYSUTCDATETIME());
    IF @equipo_num IS NOT NULL
    BEGIN
        IF (SELECT estado FROM mantenimiento.Componentes WHERE componente_id = @id) = 'BAJA' THROW 50400, N'Una pieza de baja no se puede instalar.', 1;
        IF NOT EXISTS (SELECT 1 FROM planta.AsignacionesEquipo WHERE componente_id = @id AND equipo_num = @equipo_num AND hasta IS NULL)
        BEGIN
            UPDATE planta.AsignacionesEquipo SET hasta = CASE WHEN @ahora > desde THEN @ahora ELSE DATEADD(SECOND, 1, desde) END WHERE componente_id = @id AND hasta IS NULL;
            DECLARE @asig INT = (SELECT ISNULL(MAX(asignacion_num), 0) + 1 FROM planta.AsignacionesEquipo WITH (UPDLOCK, HOLDLOCK));
            INSERT INTO planta.AsignacionesEquipo (asignacion_num, equipo_num, componente_id, desde, motivo, quien, intervencion_num)
            VALUES (@asig, @equipo_num, @id, @ahora, @motivo, @actor_id, @intervencion_num);
        END
    END
    ELSE IF @retirar = 1 OR (SELECT estado FROM mantenimiento.Componentes WHERE componente_id = @id) = 'BAJA'
        UPDATE planta.AsignacionesEquipo SET hasta = CASE WHEN @ahora > desde THEN @ahora ELSE DATEADD(SECOND, 1, desde) END WHERE componente_id = @id AND hasta IS NULL;

    SET @despues = (SELECT serie, descripcion, estado, (SELECT TOP (1) h.equipo_num FROM planta.AsignacionesEquipo h WHERE h.componente_id = c.componente_id AND h.hasta IS NULL) AS equipo_num
                    FROM mantenimiento.Componentes c WHERE componente_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC seguridad.auditar @actor_id, @username, @contexto, 'COMPONENTE_GUARDAR', 'Componentes', @clave, @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT c.componente_id, t.codigo AS tipo, c.serie, c.descripcion, c.estado,
           (SELECT TOP (1) e.codigo FROM planta.AsignacionesEquipo h JOIN planta.Equipos e ON e.equipo_num = h.equipo_num
            WHERE h.componente_id = c.componente_id AND h.hasta IS NULL) AS equipo,
           @creado AS creado, @cambio AS cambio
    FROM mantenimiento.Componentes c JOIN mantenimiento.Repuestos t ON t.repuesto_id = c.repuesto_id WHERE c.componente_id = @id;
END
GO
