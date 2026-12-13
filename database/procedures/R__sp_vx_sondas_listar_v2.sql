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
-- R__sp_vx_sondas_listar_v2.sql  (F07, esquema v2; version de R__sp_vx_sondas_listar.sql)
-- ESCRITA, SIN APLICAR. Lista las sondas con su asignacion abierta (v2.AsignacionesEquipo, objeto sonda). Solo lectura. @incluir_baja = 0 oculta las de baja.
-- CAMBIOS DE FIRMA: NUEVO primer parametro @actor_id (las sondas asignadas, solo si su equipo esta en las secciones que el usuario puede ver; las SIN asignar solo las ve el ADMINISTRADOR;
--   sin area nada). rom: ahora se calcula de v2.Sondas.huella_64 (16 hex, mayusculas); NUEVA columna sonda_id (smallint) al final.
-- Resultado: rom, alias, estado, cero, desde, funcion, sonda_id.
-- Requiere R__sp_vx_permiso_seccion_verificar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_sondas_listar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_sondas_listar_v2
    @actor_id     UNIQUEIDENTIFIER,
    @incluir_baja BIT = 1
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @ver TABLE (seccion_id TINYINT PRIMARY KEY, codigo VARCHAR(60) NULL, nombre NVARCHAR(400) NULL, puede_ver BIT NOT NULL, motivo VARCHAR(20) NOT NULL);
    INSERT INTO @ver (seccion_id, codigo, nombre, puede_ver, motivo) EXEC dbo.sp_vx_permiso_seccion_verificar_v2 @actor_id;
    DECLARE @admin BIT = CASE WHEN EXISTS (SELECT 1 FROM @ver WHERE motivo = 'ADMIN') THEN 1 ELSE 0 END;
    -- Equipos que el usuario puede ver: por la seccion del sistema del equipo, de su caja (inversor) o de su ubicacion; ADMINISTRADOR todos; sin area ninguno
    DECLARE @eq TABLE (equipo_num SMALLINT PRIMARY KEY);
    INSERT INTO @eq (equipo_num)
    SELECT e.equipo_num
    FROM v2.Equipos e
    OUTER APPLY (SELECT TOP (1) COALESCE(sy.seccion_id, ub.seccion_id, sc2.seccion_id) AS seccion_id
                 FROM (SELECT 1 AS x) d
                 LEFT JOIN v2.Sistemas sy ON sy.sistema_id = e.sistema_id
                 LEFT JOIN v2.MovimientosEquipo mv ON mv.equipo_num = e.equipo_num AND mv.hasta IS NULL
                 LEFT JOIN v2.Ubicaciones ub ON ub.ubicacion_id = mv.ubicacion_id
                 LEFT JOIN v2.Inversores iv ON iv.inversor_num = mv.inversor_num
                 LEFT JOIN v2.Cajas cj ON cj.caja_num = iv.caja_num
                 LEFT JOIN v2.Sistemas sc2 ON sc2.sistema_id = cj.sistema_id
                 ORDER BY CASE WHEN COALESCE(sy.seccion_id, ub.seccion_id, sc2.seccion_id) IS NULL THEN 1 ELSE 0 END) sec
    WHERE @admin = 1 OR EXISTS (SELECT 1 FROM @ver v WHERE v.puede_ver = 1 AND v.seccion_id = sec.seccion_id);

    SELECT CONVERT(VARCHAR(16), CONVERT(VARBINARY(8), s.huella_64), 2) AS rom, s.alias, s.estado, e.codigo AS cero, a.desde, fm.codigo AS funcion, s.sonda_id
    FROM v2.Sondas s
    LEFT JOIN v2.AsignacionesEquipo a ON a.sonda_id = s.sonda_id AND a.hasta IS NULL
    LEFT JOIN v2.Equipos e ON e.equipo_num = a.equipo_num
    LEFT JOIN v2.FuncionesMotor fm ON fm.funcion_motor_id = a.funcion_motor_id AND fm.tipo_equipo_num = e.tipo_equipo_num
    WHERE (@incluir_baja = 1 OR s.estado = 'activa')
      AND ((@admin = 1) OR (a.equipo_num IS NOT NULL AND a.equipo_num IN (SELECT equipo_num FROM @eq)))
    ORDER BY CONVERT(VARCHAR(16), CONVERT(VARBINARY(8), s.huella_64), 2);
END
GO
