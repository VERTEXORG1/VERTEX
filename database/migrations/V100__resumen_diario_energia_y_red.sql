:on error exit
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- V100__resumen_diario_energia_y_red.sql
-- Ejecutar en la base v2 (VERTEX_V2 / VERTEX_DEMO) con login administrador, despues de V098:
--   sqlcmd -S localhost -E -C -d <BASE> -I -f 65001 -b -i V100__resumen_diario_energia_y_red.sql
-- QUE HACE (idempotente): agrega columnas NULL, sin cambiar las existentes, para que Energia y Red den en dias completos las
--   mismas cifras que las lecturas.
--   planta.ResumenDiarioEquipo:
--     instantes       int       instantes distintos del equipo en el dia.
--     pot_seg         bigint    SUM(pot_prom_w x seg_marcha), NULL cuenta 0.
--   planta.ResumenDiarioCaja (de red.LecturasNodo5Min):
--     rssi_suma       int       SUM(rssi_prom_dbm); NULL si no hay valores.
--     rssi_num        int       lecturas con rssi_prom_dbm.
--     rssi_debiles    int       lecturas con rssi_prom_dbm < rssi_umbral.
--     rssi_umbral     smallint  umbral usado (-75 = RSSI_DEBIL del backend).
--     reinicios       int       lecturas con causa_reinicio.
--     bssid           binary(6) el unico bssid del dia; NULL si hubo 0 o mas de uno.
--     bssid_num       int       lecturas con bssid.
--     bssid_distintos smallint  bssid distintos.
-- NO RELLENA: las filas existentes quedan en NULL (NULL = "no disponible": el backend lee el detalle).
-- ORDEN: 1) esta migracion; 2) funciones R__planta.calcular_resumen_diario_equipo y R__planta.calcular_resumen_diario_caja;
--   3) procedimientos R__planta.recalcular_resumen_diario y R__planta.controlar_resumen_diario; 4) rellenado aparte con
--   EXEC planta.recalcular_resumen_diario @desde = <primer dia con detalle>, @hasta = <hoy>. Un dia con el detalle ya purgado no se
--   puede rellenar: queda en NULL.
-- REVERSA: restaurar antes las versiones anteriores de las dos funciones y los dos procedimientos; luego
--   ALTER TABLE planta.ResumenDiarioEquipo DROP COLUMN instantes, pot_seg;
--   ALTER TABLE planta.ResumenDiarioCaja DROP COLUMN rssi_suma, rssi_num, rssi_debiles, rssi_umbral, reinicios, bssid, bssid_num, bssid_distintos;
--   DELETE sistema.MigracionesAplicadas WHERE version = N'V100';
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
BEGIN TRY
BEGIN TRANSACTION;
IF OBJECT_ID(N'planta.ResumenDiarioEquipo', N'U') IS NULL OR OBJECT_ID(N'planta.ResumenDiarioCaja', N'U') IS NULL
    THROW 50900, N'V100: no existe planta.ResumenDiarioEquipo o planta.ResumenDiarioCaja.', 1;
IF COL_LENGTH(N'planta.ResumenDiarioEquipo', N'instantes') IS NULL
    ALTER TABLE planta.ResumenDiarioEquipo ADD instantes int NULL;
IF COL_LENGTH(N'planta.ResumenDiarioEquipo', N'pot_seg') IS NULL
    ALTER TABLE planta.ResumenDiarioEquipo ADD pot_seg bigint NULL;
IF COL_LENGTH(N'planta.ResumenDiarioCaja', N'rssi_suma') IS NULL
    ALTER TABLE planta.ResumenDiarioCaja ADD rssi_suma int NULL;
IF COL_LENGTH(N'planta.ResumenDiarioCaja', N'rssi_num') IS NULL
    ALTER TABLE planta.ResumenDiarioCaja ADD rssi_num int NULL;
IF COL_LENGTH(N'planta.ResumenDiarioCaja', N'rssi_debiles') IS NULL
    ALTER TABLE planta.ResumenDiarioCaja ADD rssi_debiles int NULL;
IF COL_LENGTH(N'planta.ResumenDiarioCaja', N'rssi_umbral') IS NULL
    ALTER TABLE planta.ResumenDiarioCaja ADD rssi_umbral smallint NULL;
IF COL_LENGTH(N'planta.ResumenDiarioCaja', N'reinicios') IS NULL
    ALTER TABLE planta.ResumenDiarioCaja ADD reinicios int NULL;
IF COL_LENGTH(N'planta.ResumenDiarioCaja', N'bssid') IS NULL
    ALTER TABLE planta.ResumenDiarioCaja ADD bssid binary(6) NULL;
IF COL_LENGTH(N'planta.ResumenDiarioCaja', N'bssid_num') IS NULL
    ALTER TABLE planta.ResumenDiarioCaja ADD bssid_num int NULL;
IF COL_LENGTH(N'planta.ResumenDiarioCaja', N'bssid_distintos') IS NULL
    ALTER TABLE planta.ResumenDiarioCaja ADD bssid_distintos smallint NULL;
IF NOT EXISTS (SELECT 1 FROM sistema.MigracionesAplicadas WHERE version = N'V100')
    INSERT INTO sistema.MigracionesAplicadas (version, description, checksum, execution_ms)
    VALUES (N'V100', N'resumen_diario_energia_y_red', LOWER(CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', N'V100__resumen_diario_energia_y_red'), 2)), 0);
COMMIT TRANSACTION;
SELECT OBJECT_NAME(object_id) AS tabla, name, TYPE_NAME(user_type_id) AS tipo, is_nullable FROM sys.columns
WHERE (object_id = OBJECT_ID(N'planta.ResumenDiarioEquipo') AND name IN (N'instantes', N'pot_seg'))
   OR (object_id = OBJECT_ID(N'planta.ResumenDiarioCaja') AND name IN (N'rssi_suma', N'rssi_num', N'rssi_debiles', N'rssi_umbral', N'reinicios', N'bssid', N'bssid_num', N'bssid_distintos'))
ORDER BY tabla, column_id;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
