SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_distribucion_obtener.sql
-- Esquema de planta (V012). Solo lectura. @linea NULL = las 6 lineas; 1..6 = una.
-- Devuelve DOS resultados:
--   1) cajas (una fila por caja, ordenadas por linea y posicion):
--      linea, posicion, caja, estado ('ACTIVA_CON_NODO' | 'ACTIVA_SIN_NODO' | 'APAGADA'),
--      activa, ubicacion, observaciones, nodo_mac, nodo_nombre, nodo_desde,
--      firmware_version, intervalo_envio_min, tomas_activas
--   2) tomas (una fila por toma activa de esas cajas, ordenadas por caja y numero):
--      caja, toma, conectada, inversor_serie, inversor_modelo, perfil, cero,
--      sonda_rom, sonda_alias, inversor_desde
--      (la sonda es la vigente del CERO, de V011; NULL si no hay CERO o sonda)
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_distribucion_obtener
    @linea TINYINT = NULL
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
           (SELECT COUNT(*) FROM dbo.Tomas t WHERE t.caja_id = c.caja_id AND t.activa = 1) AS tomas_activas
    FROM dbo.CajasInversores c
    LEFT JOIN dbo.AsignacionNodoCaja a ON a.caja_id = c.caja_id AND a.hasta IS NULL
    LEFT JOIN dbo.Nodos n              ON n.nodo_id = a.nodo_id
    WHERE @linea IS NULL OR c.linea = @linea
    ORDER BY c.linea, c.posicion;

    SELECT c.codigo AS caja, t.numero AS toma, tp.conectada,
           i.serie AS inversor_serie, i.modelo AS inversor_modelo, p.codigo AS perfil,
           e.codigo AS cero, s.rom AS sonda_rom, s.alias AS sonda_alias, h.desde AS inversor_desde
    FROM dbo.CajasInversores c
    JOIN dbo.Tomas t                       ON t.caja_id = c.caja_id AND t.activa = 1
    LEFT JOIN dbo.TomaPresencia tp         ON tp.toma_id = t.toma_id
    LEFT JOIN dbo.TomaInversorHistorial h  ON h.toma_id = t.toma_id AND h.hasta IS NULL
    LEFT JOIN dbo.Inversores i             ON i.inversor_id = h.inversor_id
    LEFT JOIN dbo.PerfilesRegistros p      ON p.perfil_id = i.perfil_id
    LEFT JOIN dbo.EquiposCero e            ON e.equipo_id = h.equipo_id
    LEFT JOIN dbo.AsignacionSondaCero asg  ON asg.equipo_id = h.equipo_id AND asg.hasta IS NULL
    LEFT JOIN dbo.Sondas s                 ON s.sonda_id = asg.sonda_id
    WHERE @linea IS NULL OR c.linea = @linea
    ORDER BY c.linea, c.posicion, t.numero;
END
GO
