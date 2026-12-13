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
-- R__sp_vx_sonda_historial_v2.sql  (F07, esquema v2; version de R__sp_vx_sonda_historial.sql)
-- ESCRITA, SIN APLICAR. Historial de asignaciones de una sonda (v2.AsignacionesEquipo, objeto sonda), de la mas reciente a la mas antigua. Solo lectura. Sonda inexistente: 50404; rom no valido: 50400.
-- CAMBIOS DE FIRMA: NUEVO primer parametro @actor_id (solo tramos de equipos de las secciones que el usuario puede ver; ADMINISTRADOR todos; sin area nada).
--   @rom (16 hex) se busca en v2.Sondas.huella_64. Usuarios -> v2.Usuarios. Resultado igual: rom, cero, desde, hasta, motivo, usuario, funcion.
-- REVERSA: DROP PROCEDURE dbo.sp_vx_sonda_historial_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_sonda_historial_v2
    @actor_id UNIQUEIDENTIFIER,
    @rom      VARCHAR(16)
AS
BEGIN
    SET NOCOUNT ON;
    SET @rom = UPPER(LTRIM(RTRIM(@rom)));
    DECLARE @huella BIGINT = CASE WHEN LEN(@rom) = 16 AND @rom NOT LIKE '%[^0-9A-F]%' THEN TRY_CONVERT(BIGINT, TRY_CONVERT(VARBINARY(8), '0x' + @rom, 1)) END;
    IF @huella IS NULL
        THROW 50400, N'El identificador de la sonda debe tener 16 caracteres hexadecimales (0-9, A-F).', 1;
    DECLARE @sonda_id SMALLINT = (SELECT sonda_id FROM v2.Sondas WHERE huella_64 = @huella);
    IF @sonda_id IS NULL
        THROW 50404, N'La sonda no esta registrada.', 1;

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

    SELECT @rom AS rom, e.codigo AS cero, a.desde, a.hasta, a.motivo, u.username AS usuario, fm.codigo AS funcion
    FROM v2.AsignacionesEquipo a
    JOIN v2.Equipos e ON e.equipo_num = a.equipo_num
    JOIN @eq q ON q.equipo_num = a.equipo_num
    LEFT JOIN v2.Usuarios u ON u.usuario_id = a.quien
    LEFT JOIN v2.FuncionesMotor fm ON fm.funcion_motor_id = a.funcion_motor_id AND fm.tipo_equipo_num = e.tipo_equipo_num
    WHERE a.sonda_id = @sonda_id
    ORDER BY a.desde DESC, a.hasta DESC;
END
GO
