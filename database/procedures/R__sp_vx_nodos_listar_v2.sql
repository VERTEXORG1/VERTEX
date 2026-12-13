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
-- R__sp_vx_nodos_listar_v2.sql  (F07, esquema v2; version de R__sp_vx_nodos_listar.sql)
-- ESCRITA, SIN APLICAR. Lista los ESP32 (en v2 son parte de v2.Cajas: una fila por caja). Solo lectura.
-- Salida igual: mac, nombre (= 'NODO <codigo de caja>'), fecha_instalacion (fecha de instalada_en), intervalo_envio_min, firmware_version, dispositivo ('NODO-'+mac), caja, desde (instalada_en), tipo ('CAJA'), ultimo_contacto (ultimo recibido_en de LecturasNodo5min), lugar (NULL: la caja no tiene ubicacion), nodo_num (= caja_num, como MapaLlaves 'Nodo'); + caja_num.
-- CAMBIO: sin RECEPTOR_BANCO ni PILOTO (el receptor de banco no se migro, V050 decision 1). Una caja apagada tambien aparece. REVERSA: DROP PROCEDURE dbo.sp_vx_nodos_listar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_nodos_listar_v2
AS
BEGIN
    SET NOCOUNT ON;
    SELECT c.mac, CAST(CONCAT(N'NODO ', c.codigo) AS NVARCHAR(100)) AS nombre, CAST(c.instalada_en AS DATE) AS fecha_instalacion,
           c.intervalo_envio_min, c.firmware AS firmware_version, CAST(CONCAT('NODO-', c.mac) AS VARCHAR(50)) AS dispositivo,
           c.codigo AS caja, c.instalada_en AS desde, CAST('CAJA' AS VARCHAR(14)) AS tipo,
           (SELECT MAX(l.recibido_en) FROM v2.LecturasNodo5min l WHERE l.caja_num = c.caja_num) AS ultimo_contacto,
           CAST(NULL AS VARCHAR(20)) AS lugar, c.caja_num AS nodo_num, c.caja_num
    FROM v2.Cajas c
    ORDER BY c.mac;
END
GO
SET NOEXEC OFF;
GO
