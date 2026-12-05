SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_nodos_listar.sql
-- Lista los nodos con su caja vigente (V012, V017, V024). Solo lectura.
-- Devuelve: mac, nombre, fecha_instalacion, intervalo_envio_min, firmware_version,
-- dispositivo, caja (NULL si no esta en ninguna), desde (de la asignacion vigente).
-- Columnas agregadas al final: tipo (CAJA, PILOTO, RECEPTOR_BANCO), ultimo_contacto, lugar (codigo del lugar donde vive, p. ej. BANCO_1), nodo_num.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_nodos_listar
AS
BEGIN
    SET NOCOUNT ON;

    SELECT n.mac, n.nombre, n.fecha_instalacion, n.intervalo_envio_min, n.firmware_version,
           d.codigo AS dispositivo, c.codigo AS caja, a.desde,
           n.tipo, n.ultimo_contacto, lu.codigo AS lugar, n.nodo_num
    FROM dbo.Nodos n
    LEFT JOIN dbo.Dispositivos d       ON d.dispositivo_id = n.dispositivo_id
    LEFT JOIN dbo.AsignacionNodoCaja a ON a.nodo_id = n.nodo_id AND a.hasta IS NULL
    LEFT JOIN dbo.CajasInversores c    ON c.caja_id = a.caja_id
    LEFT JOIN dbo.Lugares lu           ON lu.lugar_id = n.lugar_id
    ORDER BY n.mac;
END
GO
