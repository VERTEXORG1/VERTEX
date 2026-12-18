SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__red.listar_sondas.sql  (F07, esquema v2; version de R__sp_vx_sondas_listar.sql)
-- ESCRITA, SIN APLICAR. Lista las sondas con su asignacion abierta (planta.AsignacionesEquipo, objeto sonda). Solo lectura. @incluir_baja = 0 oculta las de baja.
-- CAMBIOS DE FIRMA: NUEVO primer parametro @actor_id (las sondas asignadas, solo si su equipo esta en las secciones que el usuario puede ver; las SIN asignar solo las ve el ADMINISTRADOR;
--   sin area nada). rom: ahora se calcula de red.Sondas.huella_64 (16 hex, mayusculas); NUEVA columna sonda_id (smallint) al final.
-- Resultado: rom, alias, estado, cero, desde, funcion, sonda_id.
-- Requiere R__seguridad.listar_secciones_permitidas.sql. REVERSA: DROP PROCEDURE red.listar_sondas;
-- ============================================================
CREATE OR ALTER PROCEDURE red.listar_sondas
    @actor_id     UNIQUEIDENTIFIER,
    @incluir_baja BIT = 1
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @ver TABLE (seccion_id TINYINT PRIMARY KEY, codigo VARCHAR(60) NULL, nombre NVARCHAR(400) NULL, puede_ver BIT NOT NULL, motivo VARCHAR(20) NOT NULL);
    INSERT INTO @ver (seccion_id, codigo, nombre, puede_ver, motivo) EXEC seguridad.listar_secciones_permitidas @actor_id;
    DECLARE @admin BIT = CASE WHEN EXISTS (SELECT 1 FROM @ver WHERE motivo = 'ADMIN') THEN 1 ELSE 0 END;
    -- Equipos que el usuario puede ver: por la seccion del sistema del equipo, de su caja (inversor) o de su ubicacion; ADMINISTRADOR todos; sin area ninguno
    DECLARE @eq TABLE (equipo_num SMALLINT PRIMARY KEY);
    INSERT INTO @eq (equipo_num)
    SELECT e.equipo_num
    FROM planta.Equipos e
    OUTER APPLY (SELECT TOP (1) COALESCE(sy.seccion_id, ub.seccion_id, sc2.seccion_id) AS seccion_id
                 FROM (SELECT 1 AS x) d
                 LEFT JOIN planta.Sistemas sy ON sy.sistema_id = e.sistema_id
                 LEFT JOIN planta.MovimientosEquipo mv ON mv.equipo_num = e.equipo_num AND mv.hasta IS NULL
                 LEFT JOIN planta.Ubicaciones ub ON ub.ubicacion_id = mv.ubicacion_id
                 LEFT JOIN red.Inversores iv ON iv.inversor_num = mv.inversor_num
                 LEFT JOIN red.Cajas cj ON cj.caja_num = iv.caja_num
                 LEFT JOIN planta.Sistemas sc2 ON sc2.sistema_id = cj.sistema_id
                 ORDER BY CASE WHEN COALESCE(sy.seccion_id, ub.seccion_id, sc2.seccion_id) IS NULL THEN 1 ELSE 0 END) sec
    WHERE @admin = 1 OR EXISTS (SELECT 1 FROM @ver v WHERE v.puede_ver = 1 AND v.seccion_id = sec.seccion_id);

    SELECT CONVERT(VARCHAR(16), CONVERT(VARBINARY(8), s.huella_64), 2) AS rom, s.alias, s.estado, e.codigo AS cero, a.desde, fm.codigo AS funcion, s.sonda_id
    FROM red.Sondas s
    LEFT JOIN planta.AsignacionesEquipo a ON a.sonda_id = s.sonda_id AND a.hasta IS NULL
    LEFT JOIN planta.Equipos e ON e.equipo_num = a.equipo_num
    LEFT JOIN mantenimiento.FuncionesMotor fm ON fm.funcion_motor_id = a.funcion_motor_id AND fm.tipo_equipo_num = e.tipo_equipo_num
    WHERE (@incluir_baja = 1 OR s.estado = 'activa')
      AND ((@admin = 1) OR (a.equipo_num IS NOT NULL AND a.equipo_num IN (SELECT equipo_num FROM @eq)))
    ORDER BY CONVERT(VARCHAR(16), CONVERT(VARBINARY(8), s.huella_64), 2);
END
GO
