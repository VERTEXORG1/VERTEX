:on error exit
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- V098__resumen_diario_marcha_unica.sql
-- Ejecutar en la base v2 (VERTEX_V2 / VERTEX_DEMO) con login administrador:
--   sqlcmd -S localhost -E -C -d <BASE> -I -f 65001 -b -i V098__resumen_diario_marcha_unica.sql
-- QUE HACE (idempotente): agrega a planta.ResumenDiarioEquipo tres columnas NULL, sin cambiar las existentes, para que en dias
--   completos el resumen de las mismas cifras que red.LecturasInversor5Min:
--   seg_marcha_unica  int      suma por instante del MAX de seg_marcha del equipo (dos inversores a la vez cuentan una sola vez).
--   inversor_min_num  smallint MIN(inversor_num) del dia (inversor_num es el MAX). Iguales = un inversor; distintos = dos;
--                              NULL con inversor_num lleno = mas de dos (leer el detalle).
--   lecturas_tarde    int      lecturas del dia con atraso_min <> 0.
--   Dias sin lecturas (solo bloques): 0 / NULL / 0.
-- NO RELLENA: las filas existentes quedan en NULL. Orden: 1) esta migracion; 2) procedures R__planta.calcular_resumen_diario_equipo,
--   R__planta.recalcular_resumen_diario y R__planta.controlar_resumen_diario; 3) rellenado aparte con
--   EXEC planta.recalcular_resumen_diario @desde = <primer dia con detalle>, @hasta = <hoy>. Un dia con el detalle ya purgado no se
--   puede rellenar: queda en NULL (= "no disponible").
-- REVERSA: restaurar antes las versiones anteriores de los tres procedimientos; luego
--   ALTER TABLE planta.ResumenDiarioEquipo DROP COLUMN seg_marcha_unica, inversor_min_num, lecturas_tarde;
--   DELETE sistema.MigracionesAplicadas WHERE version = N'V098'.
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
BEGIN TRY
BEGIN TRANSACTION;
IF OBJECT_ID(N'planta.ResumenDiarioEquipo', N'U') IS NULL
    THROW 50898, N'V098: no existe planta.ResumenDiarioEquipo.', 1;
IF COL_LENGTH(N'planta.ResumenDiarioEquipo', N'seg_marcha_unica') IS NULL
    ALTER TABLE planta.ResumenDiarioEquipo ADD seg_marcha_unica int NULL;
IF COL_LENGTH(N'planta.ResumenDiarioEquipo', N'inversor_min_num') IS NULL
    ALTER TABLE planta.ResumenDiarioEquipo ADD inversor_min_num smallint NULL;
IF COL_LENGTH(N'planta.ResumenDiarioEquipo', N'lecturas_tarde') IS NULL
    ALTER TABLE planta.ResumenDiarioEquipo ADD lecturas_tarde int NULL;
IF NOT EXISTS (SELECT 1 FROM sistema.MigracionesAplicadas WHERE version = N'V098')
    INSERT INTO sistema.MigracionesAplicadas (version, description, checksum, execution_ms)
    VALUES (N'V098', N'resumen_diario_marcha_unica', LOWER(CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', N'V098__resumen_diario_marcha_unica'), 2)), 0);
COMMIT TRANSACTION;
SELECT name, TYPE_NAME(user_type_id) AS tipo, is_nullable FROM sys.columns
WHERE object_id = OBJECT_ID(N'planta.ResumenDiarioEquipo') AND name IN (N'seg_marcha_unica', N'inversor_min_num', N'lecturas_tarde');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
