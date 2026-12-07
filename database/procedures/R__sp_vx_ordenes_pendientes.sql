SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_ordenes_pendientes.sql  (F07 / S3, V030, decision 108)
-- Ordenes de mantenimiento pendientes: estado ABIERTA, EN_CURSO o ESPERA_REPUESTO, ordenadas por fecha_programada
-- (las que no tienen fecha, al final) y numero SAP. Las que vienen de una carga de SAP solo cuentan cuando la carga esta
-- CONFIRMADA.
-- Especialidad del usuario: no hay una columna de especialidad por usuario; se deduce de los ROLES (V018, V028):
--   ADMINISTRADOR e ING_MANTENIMIENTO (director de mantenimiento)  -> ven todas; @especialidad filtra (ELECTRICA | MECANICA).
--   TECNICO_ELECTRICO / ING_MANT_ELECTRICO                          -> solo las ELECTRICA.
--   TECNICO_MECANICO  / ING_MANT_MECANICO                           -> solo las MECANICA.
--   Con los dos tipos de rol ven las dos. TECNICO y TECNICO_OPERATIVO (sin especialidad) y DIRECTOR_PRODUCCION no ven ninguna.
-- Para quien tiene una sola especialidad, un @especialidad distinta devuelve vacio.
--   @planta_id opcional: solo las de esa planta (por el lugar o por el equipo).
-- Errores: 50403 (rol sin permiso de mantenimiento). Es una consulta: no audita.
-- Devuelve: intervencion_id, numero_sap, especialidad, estado, clase, prioridad, fecha_programada, fecha_ultima_sap,
--   equipo_id, equipo_codigo, lugar_id, lugar_codigo, lugar_nombre, motivo, carga_id, origen.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_ordenes_pendientes
    @actor_id      UNIQUEIDENTIFIER,
    @especialidad  VARCHAR(12) = NULL,
    @planta_id     UNIQUEIDENTIFIER = NULL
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
    FROM dbo.Usuarios u
    JOIN dbo.UsuarioRoles ur ON ur.usuario_id = u.usuario_id
    JOIN dbo.Roles r ON r.rol_id = ur.rol_id AND r.activo = 1
    WHERE u.usuario_id = @actor_id AND u.activo = 1;
    IF ISNULL(@valido, 0) = 0
        THROW 50403, N'No tienes permiso para esta accion.', 1;

    SELECT i.intervencion_id, i.numero_sap, i.especialidad, i.estado, i.clase, i.prioridad, i.fecha_programada, i.fecha_ultima_sap,
           i.equipo_id, e.codigo AS equipo_codigo, i.lugar_zona_id AS lugar_id, l.codigo AS lugar_codigo, l.nombre AS lugar_nombre,
           i.motivo, i.carga_id, i.origen
    FROM dbo.IntervencionesMantenimiento i
    LEFT JOIN dbo.Equipos e ON e.equipo_id = i.equipo_id
    LEFT JOIN dbo.Lugares l ON l.lugar_id = i.lugar_zona_id
    LEFT JOIN dbo.CargasOrdenesMant c ON c.carga_id = i.carga_id
    WHERE i.estado IN ('ABIERTA', 'EN_CURSO', 'ESPERA_REPUESTO')
      AND (i.carga_id IS NULL OR c.estado = 'CONFIRMADO')
      AND (@esp IS NULL OR i.especialidad = @esp)
      AND (@todas = 1 OR (i.especialidad = 'ELECTRICA' AND @elec = 1) OR (i.especialidad = 'MECANICA' AND @meca = 1))
      AND (@planta_id IS NULL OR COALESCE(l.planta_id, e.planta_id) = @planta_id)
    ORDER BY CASE WHEN i.fecha_programada IS NULL THEN 1 ELSE 0 END, i.fecha_programada, i.numero_sap;
END
GO
