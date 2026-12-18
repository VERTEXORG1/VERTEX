SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__mantenimiento.cambiar_estado_intervencion.sql  (F07, esquema v2; version de R__sp_vx_intervencion_cerrar.sql)
-- ESCRITA, SIN APLICAR. Avanza, cierra o anula una orden de mantenimiento. Misma logica y errores (50400/50403/50404/50409).
-- CAMBIOS DE FIRMA (guid -> numero):
--   @intervencion_id UNIQUEIDENTIFIER -> @intervencion_num INT (mantenimiento.Intervenciones)      @lugar_id INT -> @ubicacion_id SMALLINT (planta.Ubicaciones; Lugares -> Ubicaciones, mismos ids)
-- Cambios internos: Equipos/Motores por numero; el contador de ciclo del motor es mantenimiento.CiclosMotor clase 'C' (ciclo_numero -> ciclo, inicio_ciclo -> inicio, fin_ciclo -> fin;
--   reiniciado_por -> intervencion_num, que se pone en el ciclo cerrado y en el nuevo como hacia la vieja); se apaga planta.Equipos.revisar_antes_uso (revisar_cambio_id ya no existe).
-- Roles: ADMINISTRADOR, ING_MANTENIMIENTO, TECNICO, TECNICO_ELECTRICO, TECNICO_MECANICO, DIRECTOR_PRODUCCION (seguridad.verificar_actor). Audita INTERVENCION_CERRAR / INTERVENCION_ESTADO.
-- Devuelve: intervencion_num, estado, fecha_inicio, fecha_fin, clase, prioridad, trabajo_min, espera_repuesto_min, marca_revisar_apagada.
-- Requiere R__seguridad.verificar_actor.sql. REVERSA: DROP PROCEDURE mantenimiento.cambiar_estado_intervencion;
-- ============================================================
CREATE OR ALTER PROCEDURE mantenimiento.cambiar_estado_intervencion
    @actor_id            UNIQUEIDENTIFIER,
    @intervencion_num    INT,
    @accion              VARCHAR(16) = 'CERRAR',
    @fecha_fin           DATETIME2(3) = NULL,
    @hallazgos           NVARCHAR(2000) = NULL,
    @acciones            NVARCHAR(2000) = NULL,
    @retirado_en         DATETIME2(0) = NULL,
    @llegada_lugar_en    DATETIME2(0) = NULL,
    @regreso_en          DATETIME2(0) = NULL,
    @trabajo_min         INT = NULL,
    @espera_repuesto_min INT = NULL,
    @causa_id            SMALLINT = NULL,
    @ubicacion_id        SMALLINT = NULL,
    @reinicia_ciclo      BIT = NULL,
    @nota                NVARCHAR(500) = NULL,
    @ip_origen           VARCHAR(45) = NULL,
    @instante            DATETIME2(3) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @accion = UPPER(LTRIM(RTRIM(ISNULL(@accion, 'CERRAR'))));
    SET @nota = NULLIF(LTRIM(RTRIM(@nota)), N'');
    DECLARE @accion_audit VARCHAR(80) = CASE WHEN @accion IN ('CERRAR', 'ANULAR') THEN 'INTERVENCION_CERRAR' ELSE 'INTERVENCION_ESTADO' END;
    DECLARE @id_texto NVARCHAR(100) = CAST(@intervencion_num AS NVARCHAR(100)), @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC seguridad.verificar_actor @actor_id, 'ADMINISTRADOR,ING_MANTENIMIENTO,TECNICO,TECNICO_ELECTRICO,TECNICO_MECANICO,DIRECTOR_PRODUCCION',
                                      @accion_audit, 'Intervenciones', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @accion NOT IN ('CERRAR', 'ANULAR', 'EN_CURSO', 'ESPERA_REPUESTO')
        THROW 50400, N'Accion no valida: cerrar, anular, en curso o espera de repuesto.', 1;
    IF @accion = 'ANULAR' AND (@nota IS NULL OR LEN(@nota) < 10)
        THROW 50400, N'Para anular una orden escribe el motivo (minimo 10 caracteres).', 1;
    IF @trabajo_min < 0 OR @espera_repuesto_min < 0
        THROW 50400, N'Los minutos de trabajo y de espera no pueden ser negativos.', 1;
    IF @causa_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM bandeja.CausasParo WHERE causa_id = @causa_id AND activo = 1)
        THROW 50400, N'La causa no existe o esta apagada.', 1;
    IF @ubicacion_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM planta.Ubicaciones WHERE ubicacion_id = @ubicacion_id)
        THROW 50404, N'La ubicacion no existe.', 1;

    BEGIN TRANSACTION;

    DECLARE @estado VARCHAR(16), @equipo SMALLINT, @motor SMALLINT, @inicio DATETIME2(3), @fin_prev DATETIME2(3),
            @ret DATETIME2(0), @reg DATETIME2(0), @lle DATETIME2(0), @reinicia BIT, @motivo_orden NVARCHAR(1000);
    SELECT @estado = estado, @equipo = equipo_num, @motor = motor_id, @inicio = fecha_inicio, @fin_prev = fecha_fin,
           @ret = retirado_en, @reg = regreso_en, @lle = llegada_lugar_en, @reinicia = reinicia_ciclo, @motivo_orden = motivo
    FROM mantenimiento.Intervenciones WITH (UPDLOCK, HOLDLOCK) WHERE intervencion_num = @intervencion_num;
    IF @estado IS NULL
        THROW 50404, N'La orden no existe.', 1;
    IF @estado IN ('CERRADA', 'ANULADA')
        THROW 50409, N'La orden ya esta cerrada o anulada.', 1;
    IF (@accion = 'EN_CURSO' AND @estado = 'EN_CURSO') OR (@accion = 'ESPERA_REPUESTO' AND @estado = 'ESPERA_REPUESTO')
        THROW 50409, N'La orden ya esta en ese estado.', 1;
    IF @accion = 'ESPERA_REPUESTO' AND @estado = 'ABIERTA'
        THROW 50409, N'Una orden abierta pasa primero a EN_CURSO.', 1;

    SET @ret = ISNULL(@retirado_en, @ret);
    SET @reg = ISNULL(@regreso_en, @reg);
    SET @lle = ISNULL(@llegada_lugar_en, @lle);
    IF (@reg IS NOT NULL AND @ret IS NOT NULL AND @reg < @ret) OR (@lle IS NOT NULL AND @ret IS NOT NULL AND @lle < @ret)
        THROW 50400, N'El regreso y la llegada al lugar no pueden ser anteriores al retiro.', 1;

    DECLARE @ahora DATETIME2(3) = ISNULL(@instante, SYSUTCDATETIME());
    DECLARE @nuevo VARCHAR(16) = CASE @accion WHEN 'CERRAR' THEN 'CERRADA' WHEN 'ANULAR' THEN 'ANULADA' ELSE @accion END;
    DECLARE @fin DATETIME2(3) = CASE WHEN @accion = 'CERRAR' THEN ISNULL(@fecha_fin, ISNULL(@fin_prev, @ahora)) ELSE ISNULL(@fecha_fin, @fin_prev) END;
    IF @fin IS NOT NULL AND @fin < @inicio
        THROW 50400, N'La fecha de fin no puede ser anterior al inicio.', 1;
    DECLARE @reinicia_final BIT = ISNULL(@reinicia_ciclo, @reinicia);

    UPDATE mantenimiento.Intervenciones
    SET estado = @nuevo, fecha_fin = @fin,
        hallazgos = ISNULL(@hallazgos, hallazgos),
        acciones = CASE WHEN @accion = 'ANULAR' THEN LEFT(CONCAT(ISNULL(ISNULL(@acciones, acciones) + N' | ', N''), N'Anulada: ', @nota), 2000)
                        ELSE ISNULL(@acciones, acciones) END,
        retirado_en = @ret, regreso_en = @reg, llegada_lugar_en = @lle,
        trabajo_min = ISNULL(@trabajo_min, trabajo_min), espera_repuesto_min = ISNULL(@espera_repuesto_min, espera_repuesto_min),
        causa_id = ISNULL(@causa_id, causa_id), ubicacion_id = ISNULL(@ubicacion_id, ubicacion_id),
        reinicia_ciclo = CASE WHEN @accion = 'CERRAR' THEN @reinicia_final ELSE reinicia_ciclo END,
        fecha_corte_ciclo = CASE WHEN @accion = 'CERRAR' AND @reinicia_final = 1 THEN @fin ELSE fecha_corte_ciclo END
    WHERE intervencion_num = @intervencion_num;

    DECLARE @marca BIT = 0;
    IF @accion = 'CERRAR'
    BEGIN
        IF @reinicia_final = 1 AND @motor IS NOT NULL
        BEGIN
            DECLARE @ciclo_id INT, @ciclo INT;
            SELECT @ciclo_id = ciclo_id, @ciclo = ciclo FROM mantenimiento.CiclosMotor WHERE clase = 'C' AND motor_id = @motor AND activo = 1;
            IF @ciclo_id IS NOT NULL
                UPDATE mantenimiento.CiclosMotor SET fin = @fin, activo = 0, intervencion_num = @intervencion_num WHERE ciclo_id = @ciclo_id;
            INSERT INTO mantenimiento.CiclosMotor (clase, equipo_num, motor_id, ciclo, inicio, horas_acumuladas, motivo_inicio, intervencion_num, activo, creado_en)
            VALUES ('C', @equipo, @motor, ISNULL(@ciclo, 0) + 1, @fin, 0, LEFT(N'Reinicio por intervencion: ' + @motivo_orden, 400), @intervencion_num, 1, SYSUTCDATETIME());
        END
        UPDATE planta.Equipos SET revisar_antes_uso = 0, revisar_desde = NULL WHERE equipo_num = @equipo AND revisar_antes_uso = 1;
        SET @marca = CASE WHEN @@ROWCOUNT > 0 THEN 1 ELSE 0 END;
    END

    DECLARE @antes NVARCHAR(MAX) = (SELECT @estado AS estado FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @despues NVARCHAR(MAX) = (SELECT @nuevo AS estado, @fin AS fecha_fin, @reinicia_final AS reinicia_ciclo FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @motivo NVARCHAR(300) = LEFT(CONCAT(@estado, N' -> ', @nuevo, CASE WHEN @marca = 1 THEN N' | apaga revisar antes de usar' ELSE N'' END, ISNULL(N' | ' + @nota, N'')), 300);
    EXEC seguridad.auditar @actor_id, @username, @contexto, @accion_audit, 'Intervenciones', @id_texto, @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT i.intervencion_num, i.estado, i.fecha_inicio, i.fecha_fin, i.clase, i.prioridad, i.trabajo_min, i.espera_repuesto_min, @marca AS marca_revisar_apagada
    FROM mantenimiento.Intervenciones i WHERE i.intervencion_num = @intervencion_num;
END
GO
