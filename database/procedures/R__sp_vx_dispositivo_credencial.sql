SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_dispositivo_credencial.sql
-- Datos para autenticar un dispositivo de captura (V010, V017): el backend compara
-- el SHA-256 de la clave recibida con clave_hash. Sin filas si el dispositivo
-- no existe, esta inactivo o no tiene clave.
-- [S2] V017: cada nodo tiene su Dispositivo tipo NODO (una sola identidad). Se devuelve la fila si el dispositivo es de un CERO
-- activo (equipo_codigo) o de un nodo (equipo_codigo NULL y nodo_mac). Un dispositivo de CERO inactivo no autentica.
-- Devuelve: codigo, clave_hash, equipo_codigo; al final: tipo, nodo_mac.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_dispositivo_credencial
    @codigo VARCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT d.codigo, d.clave_hash, e.codigo AS equipo_codigo, d.tipo, n.mac AS nodo_mac
    FROM dbo.Dispositivos d
    LEFT JOIN dbo.Equipos e ON e.equipo_id = d.equipo_id
    LEFT JOIN dbo.Nodos n   ON n.dispositivo_id = d.dispositivo_id
    WHERE d.codigo = @codigo
      AND d.activo = 1
      AND d.clave_hash IS NOT NULL
      AND ((d.equipo_id IS NOT NULL AND e.activo = 1) OR n.nodo_id IS NOT NULL);
END
GO
