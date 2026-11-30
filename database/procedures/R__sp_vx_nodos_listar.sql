SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_nodos_listar.sql
-- Lista los nodos con su caja vigente (V012). Solo lectura.
-- Devuelve: mac, nombre, fecha_instalacion, intervalo_envio_min, firmware_version,
-- dispositivo, caja (NULL si no esta en ninguna), desde (de la asignacion vigente).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_nodos_listar
AS
BEGIN
    SET NOCOUNT ON;

    SELECT n.mac, n.nombre, n.fecha_instalacion, n.intervalo_envio_min, n.firmware_version,
           d.codigo AS dispositivo, c.codigo AS caja, a.desde
    FROM dbo.Nodos n
    LEFT JOIN dbo.Dispositivos d       ON d.dispositivo_id = n.dispositivo_id
    LEFT JOIN dbo.AsignacionNodoCaja a ON a.nodo_id = n.nodo_id AND a.hasta IS NULL
    LEFT JOIN dbo.CajasInversores c    ON c.caja_id = a.caja_id
    ORDER BY n.mac;
END
GO
