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
-- R__sp_vx_ordenes_pendientes_v2.sql  (F07, esquema v2; version de R__sp_vx_ordenes_pendientes.sql)
-- ESCRITA, SIN APLICAR. Ordenes pendientes (ABIERTA, EN_CURSO, ESPERA_REPUESTO) ordenadas por fecha programada y numero SAP; las de una carga de SAP solo cuentan si la carga esta CONFIRMADA.
-- Misma logica de especialidad por ROL que la vieja (ADMINISTRADOR e ING_MANTENIMIENTO ven todas; TECNICO_ELECTRICO / ING_MANT_ELECTRICO las ELECTRICA; TECNICO_MECANICO / ING_MANT_MECANICO las MECANICA).
-- CAMBIOS DE FIRMA: @planta_id UNIQUEIDENTIFIER -> @planta_num TINYINT. Resultado: intervencion_id -> intervencion_num, equipo_id -> equipo_num, lugar_id/lugar_codigo/lugar_nombre ->
--   ubicacion_id/ubicacion_codigo/ubicacion_nombre, fecha_programada -> fecha_programada_sap (columna nueva; se devuelve tambien con el alias fecha_programada).
-- NUEVO (regla 12/12): ademas del rol, solo se ven las ordenes cuya seccion (la de la ubicacion o, si no, la del equipo) el usuario puede ver (sp_vx_permiso_seccion_verificar_v2:
--   ADMINISTRADOR ve todo; usuario sin area no ve nada). Una orden sin seccion determinable solo la ve el ADMINISTRADOR.
-- Errores: 50403 (rol sin permiso de mantenimiento). Es una consulta: no audita.
-- Requiere R__sp_vx_permiso_seccion_verificar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_ordenes_pendientes_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_ordenes_pendientes_v2
    @actor_id      UNIQUEIDENTIFIER,
    @especialidad  VARCHAR(12) = NULL,
    @planta_num    TINYINT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @esp VARCHAR(9) = CASE WHEN UPPER(LTRIM(RTRIM(@especialidad))) COLLATE Latin1_General_100_CI_AI IN ('ELECTRICA', 'ELECTRICO') THEN 'ELECTRICA'
                                   WHEN UPPER(LTRIM(RTRIM(@especialidad))) COLLATE Latin1_General_100_CI_AI IN ('MECANICA', 'MECANICO') THEN 'MECANICA' END;
    IF NULLIF(LTRIM(RTRIM(@especialidad)), '') IS NOT NULL AND @esp IS NULL
        THROW 50400, N'La especialidad es ELECTRICA o MECANICA.', 1;

    DECLARE @todas BIT = 0, @elec BIT = 0, @meca BIT = 0, @valido BIT = 0;
    SELECT @valido = MAX(CASE WHEN r.codigo IN ('ADMINISTRADOR', 'ING_MANTENIMIENTO', 'TECNICO', 'TECNICO_ELECTRICO', 'TECNICO_MECANICO',
                                                'DIRECTOR_PRODUCCION', 'ING_MANT_ELECTRICO', 'ING_MANT_MECANICO', 'TECNICO_OPERATIVO') THEN 1 ELSE 0 END),
           @todas  = MAX(CASE WHEN r.codigo IN ('ADMINISTRADOR', 'ING_MANTENIMIENTO') THEN 1 ELSE 0 END),
           @elec   = MAX(CASE WHEN r.codigo IN ('TECNICO_ELECTRICO', 'ING_MANT_ELECTRICO') THEN 1 ELSE 0 END),
           @meca   = MAX(CASE WHEN r.codigo IN ('TECNICO_MECANICO', 'ING_MANT_MECANICO') THEN 1 ELSE 0 END)
    FROM v2.Usuarios u
    JOIN v2.UsuarioRoles ur ON ur.usuario_id = u.usuario_id
    JOIN v2.Roles r ON r.rol_id = ur.rol_id AND r.activo = 1
    WHERE u.usuario_id = @actor_id AND u.activo = 1;
    IF ISNULL(@valido, 0) = 0
        THROW 50403, N'No tienes permiso para esta accion.', 1;

    -- Secciones que el usuario puede ver (regla 12/12)
    DECLARE @ver TABLE (seccion_id TINYINT PRIMARY KEY, codigo VARCHAR(60) NULL, nombre NVARCHAR(400) NULL, puede_ver BIT NOT NULL, motivo VARCHAR(20) NOT NULL);
    INSERT INTO @ver (seccion_id, codigo, nombre, puede_ver, motivo) EXEC dbo.sp_vx_permiso_seccion_verificar_v2 @actor_id;
    DECLARE @admin BIT = CASE WHEN EXISTS (SELECT 1 FROM @ver WHERE motivo = 'ADMIN') THEN 1 ELSE 0 END;

    SELECT i.intervencion_num, i.numero_sap, i.especialidad, i.estado, i.clase, i.prioridad, i.fecha_programada_sap AS fecha_programada, i.fecha_programada_sap, i.fecha_ultima_sap,
           i.equipo_num, e.codigo AS equipo_codigo, i.ubicacion_id, l.codigo AS ubicacion_codigo, l.nombre AS ubicacion_nombre,
           i.motivo, i.carga_id, i.origen
    FROM v2.Intervenciones i
    LEFT JOIN v2.Equipos e ON e.equipo_num = i.equipo_num
    LEFT JOIN v2.Ubicaciones l ON l.ubicacion_id = i.ubicacion_id
    LEFT JOIN v2.Sistemas sy ON sy.sistema_id = e.sistema_id
    LEFT JOIN v2.Secciones sc ON sc.seccion_id = sy.seccion_id
    LEFT JOIN v2.CargasOrdenesMant c ON c.carga_id = i.carga_id
    WHERE i.estado IN ('ABIERTA', 'EN_CURSO', 'ESPERA_REPUESTO')
      AND (i.carga_id IS NULL OR c.estado = 'CONFIRMADO')
      AND (@esp IS NULL OR i.especialidad = @esp)
      AND (@todas = 1 OR (i.especialidad = 'ELECTRICA' AND @elec = 1) OR (i.especialidad = 'MECANICA' AND @meca = 1))
      AND (@planta_num IS NULL OR COALESCE(l.planta_num, sc.planta_num) = @planta_num)
      AND (@admin = 1 OR EXISTS (SELECT 1 FROM @ver v WHERE v.puede_ver = 1 AND v.seccion_id = COALESCE(l.seccion_id, sy.seccion_id)))
    ORDER BY CASE WHEN i.fecha_programada_sap IS NULL THEN 1 ELSE 0 END, i.fecha_programada_sap, i.numero_sap;
END
GO
