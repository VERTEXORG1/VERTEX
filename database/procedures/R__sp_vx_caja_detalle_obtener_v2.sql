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
-- R__sp_vx_caja_detalle_obtener_v2.sql  (F07, esquema v2; version de R__sp_vx_caja_detalle_obtener.sql)
-- ESCRITA, SIN APLICAR. Detalle de una caja. Solo lectura. Caja inexistente 50404; codigo repetido en varios sistemas 50409. CUATRO resultados, mismas columnas y orden que el viejo:
--   1) caja: linea, posicion, caja, estado, activa, ubicacion, observaciones, creada_en, activada_en, actualizada_en, linea_codigo, planta_codigo, tramo, guardamotor_riel (+ al final caja_num, sistema_id, instalada_en)
--   2) nodo vigente (1 fila: el ESP32 de la caja): mac, nombre, fecha_instalacion, intervalo_envio_min, firmware_version, dispositivo, desde, tipo, ultimo_contacto
--   3) tomas activas (un inversor por toma): toma, conectada, inversor_serie, inversor_modelo, perfil, cero, sonda_rom, sonda_alias, inversor_desde, motor, motor_funcion, inversor_marca, rol
--   4) historial de ESP32 de la caja, del mas reciente al mas antiguo: mac, nombre, desde, hasta (NULL = vigente), motivo, usuario
-- CAMBIOS: v2.Cajas NO guarda ubicacion (fundida en observaciones), creada_en, activada_en ni actualizada_en: salen NULL (columnas conservadas por compatibilidad). nodo.nombre NULL (el nodo ya no tiene nombre); dispositivo = 'NODO-' + MAC;
--   desde / fecha_instalacion = instalada_en; ultimo_contacto = ultima fila de v2.LecturasNodo5min (recibido_en). Resultado 3: Tomas/TomaPresencia/TomaInversorHistorial -> v2.Inversores (conectada = conectado) y MovimientosEquipo vigente;
--   sonda de v2.AsignacionesEquipo (objeto sonda) -> v2.Sondas (rom = huella_64 en hex de 16); rol de AsignacionesEquipo (objeto rol) vigente; perfil = modelo en mayusculas con _ (v2 no tiene PerfilesRegistros).
--   Resultado 4: el historial de ESP32 vive en v2.Auditoria (accion CAJA_NODO_ASIGNAR, entidad Cajas, entidad_id = codigo de la caja, valor_anterior/valor_nuevo JSON {mac, firmware, instalada_en}); la fila vigente es la de Cajas.
--   NUEVO @usuario_id (opcional, ultimo): con valor, 50403 si la seccion de la caja no la puede ver (dbo.sp_vx_permiso_seccion_verificar_v2). NULL = sin filtro. Usa INSERT ... EXEC: no llamar desde otro INSERT ... EXEC.
-- REVERSA: DROP PROCEDURE dbo.sp_vx_caja_detalle_obtener_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_caja_detalle_obtener_v2
    @caja_codigo VARCHAR(8),
    @usuario_id  UNIQUEIDENTIFIER = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET @caja_codigo = UPPER(LTRIM(RTRIM(@caja_codigo)));
    DECLARE @n INT = (SELECT COUNT(*) FROM v2.Cajas WHERE codigo = @caja_codigo);
    IF @n = 0 THROW 50404, N'La caja no existe.', 1;
    IF @n > 1 THROW 50409, N'El codigo de caja esta repetido en varios sistemas.', 1;
    DECLARE @caja_num SMALLINT, @seccion TINYINT;
    SELECT @caja_num = c.caja_num, @seccion = s.seccion_id FROM v2.Cajas c JOIN v2.Sistemas s ON s.sistema_id = c.sistema_id WHERE c.codigo = @caja_codigo;
    IF @usuario_id IS NOT NULL
    BEGIN
        DECLARE @v TABLE (seccion_id TINYINT, codigo VARCHAR(30), nombre NVARCHAR(200), puede_ver BIT, motivo VARCHAR(30));
        INSERT INTO @v EXEC dbo.sp_vx_permiso_seccion_verificar_v2 @usuario_id;
        IF NOT EXISTS (SELECT 1 FROM @v WHERE seccion_id = @seccion AND puede_ver = 1)
            THROW 50403, N'No tienes permiso para ver esta caja.', 1;
    END

    -- 1) caja
    SELECT s.numero AS linea, c.posicion, c.codigo AS caja,
           CAST(CASE WHEN c.activa = 0 THEN 'APAGADA' ELSE 'ACTIVA_CON_NODO' END AS VARCHAR(20)) AS estado,
           c.activa, CAST(NULL AS NVARCHAR(200)) AS ubicacion, c.observaciones,
           CAST(NULL AS DATETIME2(3)) AS creada_en, CAST(NULL AS DATETIME2(3)) AS activada_en, CAST(NULL AS DATETIME2(3)) AS actualizada_en,
           s.codigo AS linea_codigo, p.codigo AS planta_codigo, tr.codigo AS tramo, c.riel AS guardamotor_riel,
           c.caja_num, c.sistema_id, c.instalada_en
    FROM v2.Cajas c
    JOIN v2.Sistemas s   ON s.sistema_id = c.sistema_id
    JOIN v2.Secciones sc ON sc.seccion_id = s.seccion_id
    JOIN v2.Plantas p    ON p.planta_num = sc.planta_num
    LEFT JOIN v2.Tramos tr ON tr.tramo_id = c.tramo_id
    WHERE c.caja_num = @caja_num;

    -- 2) nodo vigente (el ESP32 de la caja)
    SELECT c.mac, CAST(NULL AS NVARCHAR(100)) AS nombre, c.instalada_en AS fecha_instalacion, c.intervalo_envio_min, c.firmware AS firmware_version,
           CAST(CONCAT('NODO-', c.mac) AS VARCHAR(50)) AS dispositivo, c.instalada_en AS desde, CAST('CAJA' AS VARCHAR(10)) AS tipo,
           (SELECT TOP (1) n.recibido_en FROM v2.LecturasNodo5min n WHERE n.caja_num = c.caja_num ORDER BY n.instante DESC) AS ultimo_contacto
    FROM v2.Cajas c
    WHERE c.caja_num = @caja_num;

    -- 3) tomas activas (un inversor por toma)
    SELECT i.posicion_en_caja AS toma, i.conectado AS conectada,
           i.serie AS inversor_serie, mi.modelo AS inversor_modelo, CAST(UPPER(REPLACE(mi.modelo, N' ', N'_')) AS VARCHAR(30)) AS perfil,
           e.codigo AS cero, s.rom AS sonda_rom, s.alias AS sonda_alias, h.desde AS inversor_desde,
           mo.codigo AS motor, fm.codigo AS motor_funcion, mi.marca AS inversor_marca, rl.rol
    FROM v2.Inversores i
    LEFT JOIN v2.ModelosInversor mi ON mi.modelo_inversor_id = i.modelo_inversor_id
    OUTER APPLY (SELECT TOP (1) m.equipo_num, m.motor_id, m.desde
                 FROM v2.MovimientosEquipo m
                 WHERE m.inversor_num = i.inversor_num AND m.hasta IS NULL
                 ORDER BY m.desde DESC) h
    LEFT JOIN v2.Equipos e          ON e.equipo_num = h.equipo_num
    LEFT JOIN v2.Motores mo         ON mo.motor_id = h.motor_id
    LEFT JOIN v2.FuncionesMotor fm  ON fm.funcion_motor_id = mo.funcion_motor_id AND fm.tipo_equipo_num = e.tipo_equipo_num
    OUTER APPLY (SELECT TOP (1) CONVERT(VARCHAR(16), CONVERT(VARBINARY(8), s1.huella_64), 2) AS rom, s1.alias
                 FROM v2.AsignacionesEquipo asg JOIN v2.Sondas s1 ON s1.sonda_id = asg.sonda_id
                 WHERE asg.equipo_num = h.equipo_num AND asg.objeto = 'sonda' AND asg.hasta IS NULL
                   AND (mo.funcion_motor_id IS NULL OR asg.funcion_motor_id = mo.funcion_motor_id)
                 ORDER BY asg.desde DESC) s
    OUTER APPLY (SELECT TOP (1) ar.rol FROM v2.AsignacionesEquipo ar
                 WHERE ar.equipo_num = h.equipo_num AND ar.objeto = 'rol' AND ar.hasta IS NULL
                 ORDER BY ar.desde DESC) rl
    WHERE i.caja_num = @caja_num AND i.activo = 1
    ORDER BY i.posicion_en_caja;

    -- 4) historial de ESP32 de la caja (vigente + cambios auditados)
    SELECT x.mac, x.nombre, x.desde, x.hasta, x.motivo, x.usuario
    FROM (
        SELECT CAST(c.mac AS VARCHAR(12)) AS mac, CAST(NULL AS NVARCHAR(100)) AS nombre, CAST(c.instalada_en AS DATETIME2(3)) AS desde,
               CAST(NULL AS DATETIME2(3)) AS hasta, CAST(u.motivo AS NVARCHAR(300)) AS motivo, CAST(u.username AS NVARCHAR(200)) AS usuario
        FROM v2.Cajas c
        OUTER APPLY (SELECT TOP (1) a.motivo, a.username FROM v2.Auditoria a
                     WHERE a.accion = 'CAJA_NODO_ASIGNAR' AND a.entidad = 'Cajas' AND a.entidad_id = c.codigo AND a.resultado = 'EXITO'
                     ORDER BY a.fecha DESC) u
        WHERE c.caja_num = @caja_num
        UNION ALL
        SELECT CAST(JSON_VALUE(a.valor_anterior, '$.mac') AS VARCHAR(12)), CAST(NULL AS NVARCHAR(100)),
               CAST(TRY_CAST(JSON_VALUE(a.valor_anterior, '$.instalada_en') AS DATETIME2(3)) AS DATETIME2(3)), CAST(a.fecha AS DATETIME2(3)),
               CAST(a.motivo AS NVARCHAR(300)), CAST(a.username AS NVARCHAR(200))
        FROM v2.Auditoria a
        WHERE a.accion = 'CAJA_NODO_ASIGNAR' AND a.entidad = 'Cajas' AND a.entidad_id = @caja_codigo AND a.resultado = 'EXITO'
          AND JSON_VALUE(a.valor_anterior, '$.mac') IS NOT NULL
    ) x
    ORDER BY x.desde DESC, x.hasta DESC;
END
GO

SET NOEXEC OFF;
GO
