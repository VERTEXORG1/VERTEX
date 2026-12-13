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
-- R__sp_vx_distribucion_obtener_v2.sql  (F07, esquema v2; version de R__sp_vx_distribucion_obtener.sql)
-- ESCRITA, SIN APLICAR. Solo lectura. @linea NULL = todos los sistemas (Sistemas.numero); @planta_codigo NULL = todas las plantas. DOS resultados:
--  1) cajas: linea, posicion, caja, estado ('ACTIVA_CON_NODO' | 'APAGADA'; toda caja trae ESP32), activa, observaciones, nodo_mac, nodo_nombre, nodo_desde (instalada_en), firmware_version, intervalo_envio_min, tomas_activas (inversores activos), linea_codigo, linea_nombre, lado, planta_codigo, tramo, guardamotor_riel (= Cajas.riel), nodo_ultimo_contacto + caja_num. Se QUITA la columna ubicacion (la caja no tiene ubicacion propia).
--  2) tomas (un inversor activo por fila): caja, toma (= posicion_en_caja), conectada, inversor_serie, inversor_modelo, perfil (= modelo, V050), cero, sonda_rom (huella_64 en hexadecimal), sonda_alias, inversor_desde, motor, motor_funcion, inversor_marca, rol + inversor_num. El CERO, motor y desde salen del movimiento vigente en MovimientosEquipo; la sonda es la vigente del CERO para la funcion del motor (AsignacionesEquipo); el rol, el vigente de AsignacionesEquipo.
-- Sin parametro de actor (como el viejo): el filtro «cada usuario ve su area» lo aplica el backend con sp_vx_permiso_seccion_verificar_v2. REVERSA: DROP PROCEDURE dbo.sp_vx_distribucion_obtener_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_distribucion_obtener_v2
    @linea         TINYINT = NULL,
    @planta_codigo VARCHAR(20) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT s.numero AS linea, c.posicion, c.codigo AS caja,
           CAST(CASE WHEN c.activa = 0 THEN 'APAGADA' ELSE 'ACTIVA_CON_NODO' END AS VARCHAR(20)) AS estado,
           c.activa, c.observaciones, c.mac AS nodo_mac, CAST(CONCAT('NODO-', c.mac) AS VARCHAR(50)) AS nodo_nombre, c.instalada_en AS nodo_desde,
           c.firmware AS firmware_version, c.intervalo_envio_min,
           (SELECT COUNT(*) FROM v2.Inversores i WHERE i.caja_num = c.caja_num AND i.activo = 1) AS tomas_activas,
           s.codigo AS linea_codigo, s.nombre AS linea_nombre, s.lado, p.codigo AS planta_codigo, tr.codigo AS tramo,
           c.riel AS guardamotor_riel, (SELECT MAX(l.recibido_en) FROM v2.LecturasNodo5min l WHERE l.caja_num = c.caja_num) AS nodo_ultimo_contacto, c.caja_num
    FROM v2.Cajas c
    JOIN v2.Sistemas s ON s.sistema_id = c.sistema_id
    JOIN v2.Secciones sc ON sc.seccion_id = s.seccion_id
    JOIN v2.Plantas p ON p.planta_num = sc.planta_num
    LEFT JOIN v2.Tramos tr ON tr.tramo_id = c.tramo_id
    WHERE (@linea IS NULL OR s.numero = @linea) AND (@planta_codigo IS NULL OR p.codigo = @planta_codigo)
    ORDER BY p.codigo, s.numero, c.posicion;
    SELECT c.codigo AS caja, i.posicion_en_caja AS toma, i.conectado AS conectada,
           i.serie AS inversor_serie, mi.modelo AS inversor_modelo, mi.modelo AS perfil,
           e.codigo AS cero, CONVERT(VARCHAR(16), CONVERT(BINARY(8), sd.huella_64), 2) AS sonda_rom, sd.alias AS sonda_alias, mv.desde AS inversor_desde,
           mo.codigo AS motor, fm.codigo AS motor_funcion, mi.marca AS inversor_marca, rl.rol, i.inversor_num
    FROM v2.Cajas c
    JOIN v2.Sistemas s ON s.sistema_id = c.sistema_id
    JOIN v2.Secciones sc ON sc.seccion_id = s.seccion_id
    JOIN v2.Plantas p ON p.planta_num = sc.planta_num
    JOIN v2.Inversores i ON i.caja_num = c.caja_num AND i.activo = 1
    JOIN v2.ModelosInversor mi ON mi.modelo_inversor_id = i.modelo_inversor_id
    OUTER APPLY (SELECT TOP (1) x.equipo_num, x.motor_id, x.desde FROM v2.MovimientosEquipo x WHERE x.inversor_num = i.inversor_num AND x.hasta IS NULL ORDER BY x.desde DESC) mv
    LEFT JOIN v2.Equipos e ON e.equipo_num = mv.equipo_num
    LEFT JOIN v2.Motores mo ON mo.motor_id = mv.motor_id
    LEFT JOIN v2.FuncionesMotor fm ON fm.funcion_motor_id = mo.funcion_motor_id AND fm.tipo_equipo_num = e.tipo_equipo_num
    OUTER APPLY (SELECT TOP (1) s1.huella_64, s1.alias FROM v2.AsignacionesEquipo asg JOIN v2.Sondas s1 ON s1.sonda_id = asg.sonda_id
                 WHERE asg.equipo_num = mv.equipo_num AND asg.hasta IS NULL AND (mo.funcion_motor_id IS NULL OR asg.funcion_motor_id = mo.funcion_motor_id)
                 ORDER BY asg.desde DESC) sd
    OUTER APPLY (SELECT TOP (1) a2.rol FROM v2.AsignacionesEquipo a2 WHERE a2.equipo_num = mv.equipo_num AND a2.hasta IS NULL AND a2.rol IS NOT NULL ORDER BY a2.desde DESC) rl
    WHERE (@linea IS NULL OR s.numero = @linea) AND (@planta_codigo IS NULL OR p.codigo = @planta_codigo)
    ORDER BY p.codigo, s.numero, c.posicion, i.posicion_en_caja;
END
GO
SET NOEXEC OFF;
GO
