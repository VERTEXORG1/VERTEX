SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_distribucion_obtener.sql
-- Esquema de planta (V012, V017, V018). Solo lectura. @linea NULL = todas las lineas de Lineas (sin suponer 1..6); un numero = una.
-- [S2] @planta_codigo NULL = todas las plantas. Devuelve DOS resultados:
--   1) cajas (una fila por caja, ordenadas por linea y posicion):
--      linea, posicion, caja, estado ('ACTIVA_CON_NODO' | 'ACTIVA_SIN_NODO' | 'APAGADA'),
--      activa, ubicacion, observaciones, nodo_mac, nodo_nombre, nodo_desde,
--      firmware_version, intervalo_envio_min, tomas_activas
--      y, al final: linea_codigo, linea_nombre, lado, planta_codigo, tramo, guardamotor_riel, nodo_ultimo_contacto
--   2) tomas (una fila por toma activa de esas cajas, ordenadas por caja y numero):
--      caja, toma, conectada, inversor_serie, inversor_modelo, perfil, cero,
--      sonda_rom, sonda_alias, inversor_desde
--      (la sonda es la vigente del CERO para la funcion del motor de esa toma, de V011/V018; NULL si no hay CERO o sonda)
--      y, al final: motor, motor_funcion, inversor_marca, rol
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_distribucion_obtener
    @linea         TINYINT = NULL,
    @planta_codigo VARCHAR(20) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SELECT c.linea, c.posicion, c.codigo AS caja,
           CAST(CASE WHEN c.activa = 0 THEN 'APAGADA'
                     WHEN n.nodo_id IS NOT NULL THEN 'ACTIVA_CON_NODO'
                     ELSE 'ACTIVA_SIN_NODO' END AS VARCHAR(20)) AS estado,
           c.activa, c.ubicacion, c.observaciones,
           n.mac AS nodo_mac, n.nombre AS nodo_nombre, a.desde AS nodo_desde,
           n.firmware_version, n.intervalo_envio_min,
           (SELECT COUNT(*) FROM dbo.Tomas t WHERE t.caja_id = c.caja_id AND t.activa = 1) AS tomas_activas,
           l.codigo AS linea_codigo, l.nombre AS linea_nombre, lv.codigo AS lado, p.codigo AS planta_codigo, tr.codigo AS tramo,
           c.guardamotor_riel, n.ultimo_contacto AS nodo_ultimo_contacto
    FROM dbo.CajasInversores c
    JOIN dbo.Lineas l                  ON l.linea_id = c.linea_id
    JOIN dbo.Plantas p                 ON p.planta_id = l.planta_id
    LEFT JOIN dbo.CatalogosValores lv  ON lv.valor_id = l.lado_valor_id
    LEFT JOIN dbo.TramosLinea tr       ON tr.tramo_id = c.tramo_id
    LEFT JOIN dbo.AsignacionNodoCaja a ON a.caja_id = c.caja_id AND a.hasta IS NULL
    LEFT JOIN dbo.Nodos n              ON n.nodo_id = a.nodo_id
    WHERE (@linea IS NULL OR c.linea = @linea) AND (@planta_codigo IS NULL OR p.codigo = @planta_codigo)
    ORDER BY p.codigo, c.linea, c.posicion;

    SELECT c.codigo AS caja, t.numero AS toma, tp.conectada,
           i.serie AS inversor_serie, i.modelo AS inversor_modelo, pr.codigo AS perfil,
           e.codigo AS cero, s.rom AS sonda_rom, s.alias AS sonda_alias, h.desde AS inversor_desde,
           mo.codigo AS motor, fm.codigo AS motor_funcion, mi.marca AS inversor_marca, rl.rol
    FROM dbo.CajasInversores c
    JOIN dbo.Lineas l                      ON l.linea_id = c.linea_id
    JOIN dbo.Plantas p                     ON p.planta_id = l.planta_id
    JOIN dbo.Tomas t                       ON t.caja_id = c.caja_id AND t.activa = 1
    LEFT JOIN dbo.TomaPresencia tp         ON tp.toma_id = t.toma_id
    LEFT JOIN dbo.TomaInversorHistorial h  ON h.toma_id = t.toma_id AND h.hasta IS NULL
    LEFT JOIN dbo.Inversores i             ON i.inversor_id = h.inversor_id
    LEFT JOIN dbo.ModelosInversor mi       ON mi.modelo_inversor_id = i.modelo_inversor_id
    OUTER APPLY (SELECT TOP (1) pf.codigo FROM dbo.PerfilesRegistros pf WHERE pf.modelo_inversor = mi.modelo) pr
    LEFT JOIN dbo.Equipos e                ON e.equipo_id = h.equipo_id
    LEFT JOIN dbo.Motores mo               ON mo.motor_id = h.motor_id
    LEFT JOIN dbo.FuncionesMotor fm        ON fm.funcion_motor_id = mo.funcion_motor_id
    OUTER APPLY (SELECT TOP (1) s1.rom, s1.alias
                 FROM dbo.AsignacionSondaCero asg JOIN dbo.Sondas s1 ON s1.sonda_id = asg.sonda_id
                 WHERE asg.equipo_id = h.equipo_id AND asg.hasta IS NULL AND (mo.funcion_motor_id IS NULL OR asg.funcion_motor_id = mo.funcion_motor_id)
                 ORDER BY asg.desde DESC) s
    LEFT JOIN dbo.EquipoRolHistorial rl    ON rl.equipo_id = h.equipo_id AND rl.hasta IS NULL
    WHERE (@linea IS NULL OR c.linea = @linea) AND (@planta_codigo IS NULL OR p.codigo = @planta_codigo)
    ORDER BY p.codigo, c.linea, c.posicion, t.numero;
END
GO
