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
-- R__sp_vx_get_intervenciones_v2.sql  (F07, esquema v2; version de dbo.sp_vx_get_intervenciones, que vive solo en la base: la definia R__sp_vx_registrar_intervencion.sql)
-- ESCRITA, SIN APLICAR. Historial de intervenciones de v2.Intervenciones, mas recientes primero. Misma logica de filtros.
-- CAMBIOS DE FIRMA: NUEVO primer parametro @actor_id UNIQUEIDENTIFIER (regla 12/12: solo se ven las intervenciones de las secciones que el usuario puede ver, por la seccion de la
--   ubicacion o del equipo; ADMINISTRADOR ve todo; sin area no ve nada; sin seccion determinable solo el ADMINISTRADOR);
--   @equipo_id UNIQUEIDENTIFIER -> @equipo_num SMALLINT;  @motor_id UNIQUEIDENTIFIER -> @motor_id SMALLINT.
-- Resultado: intervencion_id -> intervencion_num, equipo_id -> equipo_num, lugar_zona_id -> ubicacion_id, tipo_componente_id -> repuesto_id; al final columnas nuevas
--   especialidad, fecha_programada_sap, fecha_sugerida_vertex, horas_reales_al_ejecutar, condicion.
-- Requiere R__sp_vx_permiso_seccion_verificar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_get_intervenciones_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_get_intervenciones_v2
    @actor_id             UNIQUEIDENTIFIER,
    @equipo_num           SMALLINT     = NULL,
    @motor_id             SMALLINT     = NULL,
    @tipo_mantenimiento   VARCHAR(20)  = NULL,
    @desde                DATETIME2(3) = NULL,
    @hasta                DATETIME2(3) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SET @desde = ISNULL(@desde, '2000-01-01T00:00:00');
    SET @hasta = ISNULL(@hasta, SYSUTCDATETIME());

    DECLARE @ver TABLE (seccion_id TINYINT PRIMARY KEY, codigo VARCHAR(60) NULL, nombre NVARCHAR(400) NULL, puede_ver BIT NOT NULL, motivo VARCHAR(20) NOT NULL);
    INSERT INTO @ver (seccion_id, codigo, nombre, puede_ver, motivo) EXEC dbo.sp_vx_permiso_seccion_verificar_v2 @actor_id;
    DECLARE @admin BIT = CASE WHEN EXISTS (SELECT 1 FROM @ver WHERE motivo = 'ADMIN') THEN 1 ELSE 0 END;

    SELECT
        im.intervencion_num,
        im.equipo_num,
        e.codigo                                                 AS equipo_codigo,
        e.nombre                                                 AS equipo_nombre,
        im.motor_id,
        m.codigo                                                 AS motor_codigo,
        im.tipo_mantenimiento,
        im.subtipo,
        im.fecha_inicio,
        im.fecha_fin,
        im.motivo,
        im.hallazgos,
        im.acciones,
        im.reinicia_ciclo,
        im.fecha_corte_ciclo,
        u.username                                               AS registrado_por,
        im.creado_en,
        im.clase, im.estado, im.prioridad, im.numero_sap, im.causa_id, im.paro_id, im.es_retroactivo, im.ubicacion_id,
        im.repuesto_id, im.retirado_en, im.llegada_lugar_en, im.regreso_en, im.trabajo_min, im.espera_repuesto_min, im.origen,
        im.especialidad, im.fecha_programada_sap, im.fecha_sugerida_vertex, im.horas_reales_al_ejecutar, im.condicion
    FROM v2.Intervenciones im
    INNER JOIN v2.Equipos e   ON e.equipo_num = im.equipo_num
    INNER JOIN v2.Usuarios u  ON u.usuario_id = im.registrado_por
    LEFT  JOIN v2.Motores m   ON m.motor_id = im.motor_id
    LEFT  JOIN v2.Ubicaciones ub ON ub.ubicacion_id = im.ubicacion_id
    LEFT  JOIN v2.Sistemas sy ON sy.sistema_id = e.sistema_id
    WHERE
        (@equipo_num         IS NULL OR im.equipo_num         = @equipo_num)
        AND (@motor_id       IS NULL OR im.motor_id           = @motor_id)
        AND (@tipo_mantenimiento IS NULL OR im.tipo_mantenimiento = @tipo_mantenimiento)
        AND im.fecha_inicio >= @desde
        AND im.fecha_inicio <= @hasta
        AND (@admin = 1 OR EXISTS (SELECT 1 FROM @ver v WHERE v.puede_ver = 1 AND v.seccion_id = COALESCE(ub.seccion_id, sy.seccion_id)))
    ORDER BY im.fecha_inicio DESC;
END
GO
