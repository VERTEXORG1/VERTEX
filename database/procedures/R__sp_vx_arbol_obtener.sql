SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_arbol_obtener.sql
-- Arbol de planta: linea -> caja -> nodo -> toma -> CERO (V012, V017, V018). Solo lectura.
-- @linea NULL = todas las lineas de la planta (las que haya en Lineas: 2, 6 o 10; sin suponer 1..6). @solo_activas = 1 omite las
-- cajas apagadas. [S2] @planta_codigo NULL = todas las plantas (con varias, @linea sola es ambigua: se filtra por numero en cada planta).
-- Devuelve UN resultado plano (una fila por toma activa; una caja sin tomas aparece con toma NULL), ordenado por linea, posicion y toma:
--   linea, posicion, caja, estado ('ACTIVA_CON_NODO' | 'ACTIVA_SIN_NODO' | 'APAGADA'),
--   nodo_mac, nodo_nombre, toma, inversor_serie, inversor_modelo, cero
--   y, al final (agregadas en V018): linea_codigo, planta_codigo, tramo, motor, motor_funcion, inversor_marca
-- El backend arma los niveles agrupando por linea, caja y toma.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_arbol_obtener
    @linea         TINYINT = NULL,
    @solo_activas  BIT = 0,
    @planta_codigo VARCHAR(20) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SELECT c.linea, c.posicion, c.codigo AS caja,
           CAST(CASE WHEN c.activa = 0 THEN 'APAGADA'
                     WHEN n.nodo_id IS NOT NULL THEN 'ACTIVA_CON_NODO'
                     ELSE 'ACTIVA_SIN_NODO' END AS VARCHAR(20)) AS estado,
           n.mac AS nodo_mac, n.nombre AS nodo_nombre,
           t.numero AS toma, i.serie AS inversor_serie, i.modelo AS inversor_modelo, e.codigo AS cero,
           l.codigo AS linea_codigo, p.codigo AS planta_codigo, tr.codigo AS tramo,
           mo.codigo AS motor, fm.codigo AS motor_funcion, mi.marca AS inversor_marca
    FROM dbo.CajasInversores c
    JOIN dbo.Lineas l                     ON l.linea_id = c.linea_id
    JOIN dbo.Plantas p                    ON p.planta_id = l.planta_id
    LEFT JOIN dbo.TramosLinea tr          ON tr.tramo_id = c.tramo_id
    LEFT JOIN dbo.AsignacionNodoCaja a    ON a.caja_id = c.caja_id AND a.hasta IS NULL
    LEFT JOIN dbo.Nodos n                 ON n.nodo_id = a.nodo_id
    LEFT JOIN dbo.Tomas t                 ON t.caja_id = c.caja_id AND t.activa = 1
    LEFT JOIN dbo.TomaInversorHistorial h ON h.toma_id = t.toma_id AND h.hasta IS NULL
    LEFT JOIN dbo.Inversores i            ON i.inversor_id = h.inversor_id
    LEFT JOIN dbo.ModelosInversor mi      ON mi.modelo_inversor_id = i.modelo_inversor_id
    LEFT JOIN dbo.Equipos e               ON e.equipo_id = h.equipo_id
    LEFT JOIN dbo.Motores mo              ON mo.motor_id = h.motor_id
    LEFT JOIN dbo.FuncionesMotor fm       ON fm.funcion_motor_id = mo.funcion_motor_id
    WHERE (@linea IS NULL OR c.linea = @linea)
      AND (@planta_codigo IS NULL OR p.codigo = @planta_codigo)
      AND (@solo_activas = 0 OR c.activa = 1)
    ORDER BY p.codigo, c.linea, c.posicion, t.numero;
END
GO
