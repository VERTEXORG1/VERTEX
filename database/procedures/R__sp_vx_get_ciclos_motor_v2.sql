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
-- R__sp_vx_get_ciclos_motor_v2.sql  (F07, esquema v2; version de dbo.sp_vx_get_ciclos_motor, que vivia en R__sp_vx_get_horas_motor.sql)
-- ESCRITA, SIN APLICAR. Historial de ciclos (contador del ciclo vigente y los cerrados) de un motor, el mas reciente primero. Solo lectura.
-- CAMBIOS DE FIRMA: NUEVO primer parametro @actor_id (solo ciclos de equipos de las secciones que el usuario puede ver; ADMINISTRADOR todos; sin area nada);
--   @motor_id UNIQUEIDENTIFIER -> SMALLINT. ContadoresCicloMotor -> v2.CiclosMotor (clase C). Resultado: contador_id -> ciclo_id; equipo_id -> equipo_num; mismas columnas
--   ciclo_numero, inicio_ciclo, fin_ciclo, horas_acumuladas, motivo_inicio, activo, estado_ciclo, dias_ciclo; NUEVA intervencion_num al final.
-- REVERSA: DROP PROCEDURE dbo.sp_vx_get_ciclos_motor_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_get_ciclos_motor_v2
    @actor_id UNIQUEIDENTIFIER,
    @motor_id SMALLINT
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

    SELECT c.ciclo_id, c.motor_id, mo.codigo AS motor_codigo, c.equipo_num, eq.codigo AS equipo_codigo,
           c.ciclo AS ciclo_numero, c.inicio AS inicio_ciclo, c.fin AS fin_ciclo, c.horas_acumuladas, c.motivo_inicio, c.activo,
           CASE WHEN c.activo = 1 THEN 'EN_CURSO' ELSE 'COMPLETADO' END AS estado_ciclo,
           DATEDIFF(DAY, c.inicio, ISNULL(c.fin, SYSUTCDATETIME())) AS dias_ciclo,
           c.intervencion_num
    FROM v2.CiclosMotor c
    JOIN v2.Motores mo ON mo.motor_id = c.motor_id
    JOIN v2.Equipos eq ON eq.equipo_num = c.equipo_num
    JOIN @eq q ON q.equipo_num = c.equipo_num
    WHERE c.clase = 'C' AND c.motor_id = @motor_id
    ORDER BY c.ciclo DESC;
END
GO
