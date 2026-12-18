SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__red.obtener_credencial_dispositivo.sql  (F07, esquema v2; version de R__sp_vx_dispositivo_credencial.sql)
-- ESCRITA, SIN APLICAR. Datos para autenticar un dispositivo de captura: el backend compara el SHA-256 de la clave recibida con clave_hash. Sin filas si no existe o no tiene clave.
-- CAMBIOS: Dispositivos y Nodos se fundieron en red.Cajas (mac, clave_hash). El codigo del dispositivo es 'NODO-' + MAC (12 hex, como en dbo.Dispositivos): se busca por Cajas.mac (indice unico).
--   Los dispositivos de CERO (equipo_id) no existen (0 filas en el viejo): equipo_codigo sale siempre NULL. Una caja apagada SIGUE autenticando (el viejo solo miraba Dispositivos.activo; el ESP32 de una caja apagada no se bloquea).
--   Firma sin cambios. Salida igual: codigo, clave_hash, equipo_codigo, tipo ('NODO'), nodo_mac (+ caja_num al final).
-- REVERSA: DROP PROCEDURE red.obtener_credencial_dispositivo;
-- ============================================================
CREATE OR ALTER PROCEDURE red.obtener_credencial_dispositivo
    @codigo VARCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;
    SET @codigo = LTRIM(RTRIM(@codigo));
    SELECT CAST(CONCAT('NODO-', c.mac) AS VARCHAR(50)) AS codigo, c.clave_hash, CAST(NULL AS VARCHAR(30)) AS equipo_codigo,
           CAST('NODO' AS VARCHAR(10)) AS tipo, c.mac AS nodo_mac, c.caja_num
    FROM red.Cajas c
    WHERE LEN(@codigo) = 17 AND @codigo LIKE 'NODO-%'
      AND c.mac = UPPER(SUBSTRING(@codigo, 6, 12))
      AND c.clave_hash IS NOT NULL;
END
GO

GO
