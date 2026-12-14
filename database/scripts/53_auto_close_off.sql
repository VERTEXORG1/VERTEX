-- ============================================================
-- 53_auto_close_off.sql  (ESCRITA, SIN APLICAR)
-- Desactiva AUTO_CLOSE en VERTEX_V2 y VERTEX_PRUEBA (hoy ambas lo tienen en 1: la base se cierra al quedar sin conexiones y la primera consulta paga la reapertura).
-- Va en scripts/ y no en migrations/ porque ALTER DATABASE es de instancia, no admite transaccion y no pertenece al esquema versionado de v2.
-- Ejecutar con cuenta administradora, desde master:  sqlcmd -S localhost -E -i 53_auto_close_off.sql
-- Idempotente (guarda por sys.databases.is_auto_close_on; si la base no existe, se omite).
-- REVERSA:  ALTER DATABASE VERTEX_V2 SET AUTO_CLOSE ON;  ALTER DATABASE VERTEX_PRUEBA SET AUTO_CLOSE ON;
-- ============================================================
SET NOCOUNT ON;
GO
IF EXISTS (SELECT 1 FROM sys.databases WHERE name = N'VERTEX_V2' AND is_auto_close_on = 1)
    ALTER DATABASE VERTEX_V2 SET AUTO_CLOSE OFF;
GO
IF EXISTS (SELECT 1 FROM sys.databases WHERE name = N'VERTEX_PRUEBA' AND is_auto_close_on = 1)
    ALTER DATABASE VERTEX_PRUEBA SET AUTO_CLOSE OFF;
GO
SELECT name, is_auto_close_on FROM sys.databases WHERE name IN (N'VERTEX_V2', N'VERTEX_PRUEBA');
GO
