SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__mantenimiento.registrar_intervencion.sql  (F07, esquema v2; version de R__sp_vx_registrar_intervencion.sql)
-- ESCRITA, SIN APLICAR. Registra una intervencion como ORDEN en mantenimiento.Intervenciones. Misma logica (retroactivo permitido y auditado, clase/estado deducidos, ciclo del motor, apagar
-- «revisar antes de usar») y errores (50400/50403/50404/50409). Audita REGISTRAR_INTERVENCION.
-- CAMBIOS DE FIRMA: @equipo_id -> @equipo_num SMALLINT;  @motor_id UNIQUEIDENTIFIER -> SMALLINT;  @lugar_id INT -> @ubicacion_id SMALLINT (Lugares -> Ubicaciones);
--   @tipo_componente_id -> @repuesto_id SMALLINT (TiposComponente -> Repuestos);  QUITADO @autorizacion_id (VERTEX mide, no autoriza: AutorizacionesOperacion eliminada).
--   @paro_id BIGINT igual; se enlaza bandeja.Paros.intervencion_num.
-- Cambios internos: el ultimo dato del equipo sale solo de red.LecturasInversor5Min (dbo.Mediciones no existe en v2; el filtro por motor de la vieja se pierde);
--   el ciclo del motor es mantenimiento.CiclosMotor clase 'C' (ciclo, inicio, fin; intervencion_num en vez de reiniciado_por). Columnas nuevas de mantenimiento.Intervenciones que aqui quedan NULL:
--   especialidad, fecha_sugerida_vertex, horas_reales_al_ejecutar, condicion.
-- Si la orden empieza en o antes de la ultima lectura, marca planta.Equipos.calculo_pendiente_desde / calculo_version (recalculo de estados).
-- Devuelve: intervencion_num, equipo_num, motor_id, tipo_mantenimiento, fecha_inicio, fecha_fin, reinicia_ciclo, creado_en, clase, estado, prioridad, es_retroactivo, causa_id, paro_id, marca_revisar_apagada.
-- Requiere R__seguridad.verificar_actor.sql. REVERSA: DROP PROCEDURE mantenimiento.registrar_intervencion;
-- ============================================================
CREATE OR ALTER PROCEDURE mantenimiento.registrar_intervencion
    @equipo_num           SMALLINT,
    @motor_id             SMALLINT         = NULL,
    @tipo_mantenimiento   VARCHAR(20),
    @subtipo              VARCHAR(50)      = NULL,
    @fecha_inicio         DATETIME2(3),
    @fecha_fin            DATETIME2(3)     = NULL,
    @registrado_por       UNIQUEIDENTIFIER,
    @motivo               NVARCHAR(500),
    @hallazgos            NVARCHAR(2000)   = NULL,
    @acciones             NVARCHAR(2000)   = NULL,
    @reinicia_ciclo       BIT              = 0,
    @clase                VARCHAR(12)      = NULL,
    @prioridad            VARCHAR(6)       = 'NORMAL',
    @numero_sap           VARCHAR(20)      = NULL,
    @estado               VARCHAR(16)      = NULL,
    @ubicacion_id         SMALLINT         = NULL,
    @repuesto_id          SMALLINT         = NULL,
    @causa_id             SMALLINT         = NULL,
    @paro_id              BIGINT           = NULL,
    @retirado_en          DATETIME2(0)     = NULL,
    @llegada_lugar_en     DATETIME2(0)     = NULL,
    @regreso_en           DATETIME2(0)     = NULL,
    @trabajo_min          INT              = NULL,
    @espera_repuesto_min  INT              = NULL,
    @es_retroactivo       BIT              = NULL,
    @origen               VARCHAR(10)      = 'MANUAL',
    @ip_origen            VARCHAR(45)      = NULL,
    @instante             DATETIME2(3)     = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @tipo_mantenimiento = UPPER(LTRIM(RTRIM(@tipo_mantenimiento)));
    SET @motivo = LTRIM(RTRIM(@motivo));
    SET @prioridad = UPPER(ISNULL(@prioridad, 'NORMAL'));
    SET @origen = UPPER(ISNULL(@origen, 'MANUAL'));
    SET @estado = UPPER(NULLIF(LTRIM(RTRIM(@estado)), ''));
    SET @clase = UPPER(NULLIF(LTRIM(RTRIM(@clase)), ''));

    DECLARE @id_texto NVARCHAR(100) = CAST(@equipo_num AS NVARCHAR(100)), @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC seguridad.verificar_actor @registrado_por, NULL,
                                      'REGISTRAR_INTERVENCION', 'Intervenciones', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT, @pestanas = 'BANDEJA,MANTENIMIENTO';

    -- ---- validaciones ----
    IF @tipo_mantenimiento IS NULL OR @tipo_mantenimiento NOT IN ('MECANICO', 'ELECTRICO')
        THROW 50400, N'El tipo de mantenimiento debe ser MECANICO o ELECTRICO.', 1;
    IF @motivo IS NULL OR LEN(@motivo) < 1
        THROW 50400, N'El motivo es obligatorio.', 1;
    IF @fecha_inicio IS NULL OR (@fecha_fin IS NOT NULL AND @fecha_fin < @fecha_inicio)
        THROW 50400, N'La fecha de inicio es obligatoria y la de fin no puede ser anterior.', 1;
    IF @prioridad NOT IN ('NORMAL', 'ALTA')
        THROW 50400, N'La prioridad es NORMAL o ALTA.', 1;
    IF @origen NOT IN ('MANUAL', 'MINADO')
        THROW 50400, N'Origen no valido.', 1;
    IF @clase IS NULL
        SET @clase = CASE WHEN UPPER(ISNULL(@subtipo, '')) LIKE 'PREVENT%' THEN 'PREVENTIVO'
                          WHEN UPPER(ISNULL(@subtipo, '')) LIKE 'PREDICT%' OR UPPER(ISNULL(@subtipo, '')) LIKE 'INSPEC%' THEN 'INSPECCION'
                          ELSE 'CORRECTIVO' END;
    IF @clase NOT IN ('PREVENTIVO', 'CORRECTIVO', 'INSPECCION')
        THROW 50400, N'La clase es PREVENTIVO, CORRECTIVO o INSPECCION.', 1;
    IF @estado IS NULL
        SET @estado = CASE WHEN @fecha_fin IS NOT NULL THEN 'CERRADA'
                           WHEN @retirado_en IS NOT NULL OR @llegada_lugar_en IS NOT NULL THEN 'EN_CURSO'
                           ELSE 'ABIERTA' END;
    IF @estado NOT IN ('ABIERTA', 'EN_CURSO', 'ESPERA_REPUESTO', 'CERRADA')
        THROW 50400, N'El estado al registrar es ABIERTA, EN_CURSO, ESPERA_REPUESTO o CERRADA.', 1;
    IF @estado = 'CERRADA' AND @fecha_fin IS NULL
        THROW 50400, N'Una orden cerrada necesita fecha de fin.', 1;
    IF (@regreso_en IS NOT NULL AND @retirado_en IS NOT NULL AND @regreso_en < @retirado_en)
       OR (@llegada_lugar_en IS NOT NULL AND @retirado_en IS NOT NULL AND @llegada_lugar_en < @retirado_en)
        THROW 50400, N'El regreso y la llegada al lugar no pueden ser anteriores al retiro.', 1;
    IF @trabajo_min < 0 OR @espera_repuesto_min < 0
        THROW 50400, N'Los minutos de trabajo y de espera no pueden ser negativos.', 1;
    IF NOT EXISTS (SELECT 1 FROM planta.Equipos WHERE equipo_num = @equipo_num)
        THROW 50404, N'Equipo no encontrado.', 1;
    IF @motor_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM mantenimiento.Motores WHERE motor_id = @motor_id)
        THROW 50404, N'Motor no encontrado.', 1;
    IF @ubicacion_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM planta.Ubicaciones WHERE ubicacion_id = @ubicacion_id)
        THROW 50404, N'La ubicacion no existe.', 1;
    IF @repuesto_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM mantenimiento.Repuestos WHERE repuesto_id = @repuesto_id)
        THROW 50404, N'El repuesto o tipo de componente no existe.', 1;
    IF @causa_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM bandeja.CausasParo WHERE causa_id = @causa_id AND activo = 1)
        THROW 50400, N'La causa no existe o esta apagada.', 1;
    IF @paro_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM bandeja.Paros WHERE paro_id = @paro_id)
        THROW 50404, N'El paro no existe.', 1;

    DECLARE @ahora DATETIME2(3) = ISNULL(@instante, SYSUTCDATETIME());

    -- ---- retroactivo: se permite y se audita ----
    DECLARE @ultima DATETIME2(3) = (SELECT MAX(instante) FROM red.LecturasInversor5Min WHERE equipo_num = @equipo_num);
    DECLARE @retro BIT = CASE WHEN @es_retroactivo = 1 OR (@ultima IS NOT NULL AND @fecha_inicio < @ultima) THEN 1 ELSE 0 END;

    BEGIN TRANSACTION;

    DECLARE @intervencion_num INT;
    INSERT INTO mantenimiento.Intervenciones
        (equipo_num, motor_id, tipo_mantenimiento, subtipo, fecha_inicio, fecha_fin, registrado_por,
         motivo, hallazgos, acciones, reinicia_ciclo, fecha_corte_ciclo, es_retroactivo, creado_en,
         clase, numero_sap, estado, ubicacion_id, repuesto_id, causa_id, paro_id, retirado_en, regreso_en,
         trabajo_min, espera_repuesto_min, origen, prioridad, llegada_lugar_en)
    VALUES
        (@equipo_num, @motor_id, @tipo_mantenimiento, @subtipo, @fecha_inicio, @fecha_fin, @registrado_por,
         @motivo, @hallazgos, @acciones, ISNULL(@reinicia_ciclo, 0), CASE WHEN @reinicia_ciclo = 1 THEN @fecha_inicio END, @retro, @ahora,
         @clase, @numero_sap, @estado, @ubicacion_id, @repuesto_id, @causa_id, @paro_id, @retirado_en, @regreso_en,
         @trabajo_min, @espera_repuesto_min, @origen, @prioridad, @llegada_lugar_en);
    SET @intervencion_num = CAST(SCOPE_IDENTITY() AS INT);

    -- La orden cubre lecturas ya recibidas: los estados se recalculan desde su inicio
    IF @fecha_inicio <= @ultima
        UPDATE planta.Equipos
        SET calculo_pendiente_desde = CASE WHEN calculo_pendiente_desde < @fecha_inicio THEN calculo_pendiente_desde ELSE @fecha_inicio END,
            calculo_version = ISNULL(calculo_version, 0) + 1
        WHERE equipo_num = @equipo_num;

    IF @paro_id IS NOT NULL
        UPDATE bandeja.Paros SET intervencion_num = @intervencion_num WHERE paro_id = @paro_id AND intervencion_num IS NULL;

    -- Cierre del ciclo del motor: solo con la orden CERRADA
    IF @estado = 'CERRADA' AND @reinicia_ciclo = 1 AND @motor_id IS NOT NULL
    BEGIN
        DECLARE @ciclo_id INT, @ciclo INT;
        SELECT @ciclo_id = ciclo_id, @ciclo = ciclo FROM mantenimiento.CiclosMotor WHERE clase = 'C' AND motor_id = @motor_id AND activo = 1;
        IF @ciclo_id IS NOT NULL
            UPDATE mantenimiento.CiclosMotor SET fin = @fecha_inicio, activo = 0, intervencion_num = @intervencion_num WHERE ciclo_id = @ciclo_id;
        INSERT INTO mantenimiento.CiclosMotor (clase, equipo_num, motor_id, ciclo, inicio, horas_acumuladas, motivo_inicio, intervencion_num, activo, creado_en)
        VALUES ('C', @equipo_num, @motor_id, ISNULL(@ciclo, 0) + 1, @fecha_inicio, 0, LEFT(N'Reinicio por intervencion: ' + @motivo, 400), @intervencion_num, 1, SYSUTCDATETIME());
    END

    -- Al CERRAR una orden se apaga la marca "revisar antes de usar" del CERO
    DECLARE @marca BIT = 0;
    IF @estado = 'CERRADA'
    BEGIN
        UPDATE planta.Equipos SET revisar_antes_uso = 0, revisar_desde = NULL WHERE equipo_num = @equipo_num AND revisar_antes_uso = 1;
        SET @marca = CASE WHEN @@ROWCOUNT > 0 THEN 1 ELSE 0 END;
    END

    DECLARE @id_orden NVARCHAR(100) = CAST(@intervencion_num AS NVARCHAR(100));
    DECLARE @despues NVARCHAR(MAX) = (SELECT @clase AS clase, @estado AS estado, @prioridad AS prioridad, @tipo_mantenimiento AS tipo, @retro AS retroactiva,
                                             @reinicia_ciclo AS reinicia_ciclo, @origen AS origen FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @motivo_aud NVARCHAR(300) = LEFT(CONCAT(CASE WHEN @retro = 1 THEN N'[RETROACTIVA] ' ELSE N'' END, @clase, N' ', @tipo_mantenimiento,
                                                    N' | reinicia ciclo: ', ISNULL(@reinicia_ciclo, 0),
                                                    CASE WHEN @marca = 1 THEN N' | apaga revisar antes de usar' ELSE N'' END, N' | ', @motivo), 300);
    EXEC seguridad.auditar @registrado_por, @username, @contexto, 'REGISTRAR_INTERVENCION', 'Intervenciones', @id_orden, NULL, @despues, @motivo_aud, @ip_origen;

    COMMIT TRANSACTION;

    SELECT i.intervencion_num, i.equipo_num, i.motor_id, i.tipo_mantenimiento, i.fecha_inicio, i.fecha_fin, i.reinicia_ciclo, i.creado_en,
           i.clase, i.estado, i.prioridad, i.es_retroactivo, i.causa_id, i.paro_id, @marca AS marca_revisar_apagada
    FROM mantenimiento.Intervenciones i WHERE i.intervencion_num = @intervencion_num;
END
GO
