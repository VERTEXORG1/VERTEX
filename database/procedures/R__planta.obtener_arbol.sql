SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__planta.obtener_arbol.sql  (F07, esquema v2; version de R__sp_vx_arbol_obtener.sql)
-- ESCRITA, SIN APLICAR. Arbol de planta: sistema -> caja -> inversor (punto) -> CERO. Solo lectura. UN resultado plano (una fila por inversor activo; caja sin inversores con punto NULL),
-- mismas columnas y orden que el viejo: linea, posicion, caja, estado, nodo_mac, nodo_nombre, punto, inversor_serie, inversor_modelo, cero, linea_codigo, planta_codigo, tramo, motor, motor_funcion, inversor_marca.
-- CAMBIOS: @linea TINYINT = Sistemas.numero (igual). Nodos/AsignacionNodoCaja/Puntos/PuntoInversorHistorial ya no existen: el ESP32 es la caja (nodo_mac = Cajas.mac; nodo_nombre = NULL, ya no hay nombre de nodo);
--   punto = Inversores.posicion_en_caja; el CERO y el motor vigentes salen de planta.MovimientosEquipo (hasta IS NULL). estado: APAGADA o ACTIVA_CON_NODO (toda caja trae mac; ACTIVA_SIN_NODO ya no ocurre).
--   NUEVO @usuario_id (ultimo, opcional): con valor, solo las secciones que puede ver (seguridad.listar_secciones_permitidas: sin area no ve nada; ADMINISTRADOR ve todo). NULL = sin filtro (como antes).
--   El filtro usa INSERT ... EXEC: no llamar este procedimiento desde otro INSERT ... EXEC.
-- REVERSA: DROP PROCEDURE planta.obtener_arbol;
-- ============================================================
CREATE OR ALTER PROCEDURE planta.obtener_arbol
    @linea         TINYINT = NULL,
    @solo_activas  BIT = 0,
    @planta_codigo VARCHAR(20) = NULL,
    @usuario_id    UNIQUEIDENTIFIER = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @v TABLE (seccion_id TINYINT, codigo VARCHAR(30), nombre NVARCHAR(200), puede_ver BIT, motivo VARCHAR(30));
    IF @usuario_id IS NOT NULL
        INSERT INTO @v EXEC seguridad.listar_secciones_permitidas @usuario_id;

    SELECT l.numero AS linea, c.posicion, c.codigo AS caja,
           CAST(CASE WHEN c.activa = 0 THEN 'APAGADA' ELSE 'ACTIVA_CON_NODO' END AS VARCHAR(20)) AS estado,
           c.mac AS nodo_mac, CAST(NULL AS NVARCHAR(100)) AS nodo_nombre,
           i.posicion_en_caja AS punto, i.serie AS inversor_serie, mi.modelo AS inversor_modelo, e.codigo AS cero,
           l.codigo AS linea_codigo, p.codigo AS planta_codigo, tr.codigo AS tramo,
           mo.codigo AS motor, fm.codigo AS motor_funcion, mi.marca AS inversor_marca
    FROM red.Cajas c
    JOIN planta.Sistemas l                    ON l.sistema_id = c.sistema_id
    JOIN planta.Secciones sc                  ON sc.seccion_id = l.seccion_id
    JOIN planta.Plantas p                     ON p.planta_num = sc.planta_num
    LEFT JOIN planta.Tramos tr                ON tr.tramo_id = c.tramo_id
    LEFT JOIN red.Inversores i             ON i.caja_num = c.caja_num AND i.activo = 1
    LEFT JOIN red.ModelosInversor mi       ON mi.modelo_inversor_id = i.modelo_inversor_id
    OUTER APPLY (SELECT TOP (1) m.equipo_num, m.motor_id
                 FROM planta.MovimientosEquipo m
                 WHERE m.inversor_num = i.inversor_num AND m.hasta IS NULL
                 ORDER BY m.desde DESC) h
    LEFT JOIN planta.Equipos e                ON e.equipo_num = h.equipo_num
    LEFT JOIN mantenimiento.Motores mo               ON mo.motor_id = h.motor_id
    LEFT JOIN mantenimiento.FuncionesMotor fm        ON fm.funcion_motor_id = mo.funcion_motor_id AND fm.tipo_equipo_num = e.tipo_equipo_num
    WHERE (@linea IS NULL OR l.numero = @linea)
      AND (@planta_codigo IS NULL OR p.codigo = @planta_codigo)
      AND (@solo_activas = 0 OR c.activa = 1)
      AND (@usuario_id IS NULL OR sc.seccion_id IN (SELECT seccion_id FROM @v WHERE puede_ver = 1))
    ORDER BY p.codigo, l.numero, c.posicion, i.posicion_en_caja;
END
GO

GO
