:on error exit
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- V102__recalculo_por_evento_y_orden.sql
-- Ejecutar en la base v2 (VERTEX_V2 / VERTEX_DEMO) con login administrador, ANTES de R__planta.recalcular_estados_equipo.sql:
--   sqlcmd -S localhost -E -C -d <BASE> -I -f 65001 -b -i V102__recalculo_por_evento_y_orden.sql
-- QUE HACE (idempotente): dos triggers que marcan el recalculo de estados (planta.Equipos.calculo_pendiente_desde / calculo_version),
--   igual que red.TR_LecturasInversor5min_estado_pendiente:
--     bandeja.TR_EventosInversor_estado_pendiente     eventos FALLA / SOBRECARGA / ALARMA, desde su instante.
--     mantenimiento.TR_Intervenciones_estado_pendiente intervenciones, desde la menor de retirado_en, fecha_inicio y fecha_corte_ciclo.
--   No cambia tablas ni datos.
-- REVERSA: DROP TRIGGER bandeja.TR_EventosInversor_estado_pendiente; DROP TRIGGER mantenimiento.TR_Intervenciones_estado_pendiente;
--   DELETE sistema.MigracionesAplicadas WHERE version = N'V102';
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
BEGIN TRY
BEGIN TRANSACTION;
EXEC (N'
CREATE OR ALTER TRIGGER bandeja.TR_EventosInversor_estado_pendiente ON bandeja.EventosInversor AFTER INSERT, UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;
    WITH cambios AS (
        SELECT equipo_num, MIN(instante) AS desde
        FROM (SELECT equipo_num, instante, tipo FROM inserted
              UNION ALL
              SELECT equipo_num, instante, tipo FROM deleted) x
        WHERE equipo_num IS NOT NULL AND tipo IN (''FALLA'', ''SOBRECARGA'', ''ALARMA'')
        GROUP BY equipo_num
    )
    UPDATE e
       SET calculo_pendiente_desde = CASE WHEN e.calculo_pendiente_desde IS NULL OR c.desde < e.calculo_pendiente_desde
                                          THEN c.desde ELSE e.calculo_pendiente_desde END,
           calculo_version = ISNULL(e.calculo_version, 0) + 1
      FROM planta.Equipos e
      JOIN cambios c ON c.equipo_num = e.equipo_num
     WHERE e.calculo_ultimo IS NOT NULL;
END;');
EXEC (N'
CREATE OR ALTER TRIGGER mantenimiento.TR_Intervenciones_estado_pendiente ON mantenimiento.Intervenciones AFTER INSERT, UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;
    WITH cambios AS (
        SELECT equipo_num, MIN(f.fecha) AS desde
        FROM (SELECT equipo_num, retirado_en, fecha_inicio, fecha_corte_ciclo FROM inserted
              UNION ALL
              SELECT equipo_num, retirado_en, fecha_inicio, fecha_corte_ciclo FROM deleted) x
        CROSS APPLY (VALUES (retirado_en), (fecha_inicio), (fecha_corte_ciclo)) f (fecha)
        WHERE equipo_num IS NOT NULL
        GROUP BY equipo_num
    )
    UPDATE e
       SET calculo_pendiente_desde = CASE WHEN e.calculo_pendiente_desde IS NULL OR c.desde < e.calculo_pendiente_desde
                                          THEN c.desde ELSE e.calculo_pendiente_desde END,
           calculo_version = ISNULL(e.calculo_version, 0) + 1
      FROM planta.Equipos e
      JOIN cambios c ON c.equipo_num = e.equipo_num
     WHERE e.calculo_ultimo IS NOT NULL;
END;');
IF NOT EXISTS (SELECT 1 FROM sistema.MigracionesAplicadas WHERE version = N'V102')
    INSERT INTO sistema.MigracionesAplicadas (version, description, checksum, execution_ms)
    VALUES (N'V102', N'recalculo_por_evento_y_orden', LOWER(CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', N'V102__recalculo_por_evento_y_orden'), 2)), 0);
COMMIT TRANSACTION;
SELECT OBJECT_SCHEMA_NAME(parent_id) AS esquema, OBJECT_NAME(parent_id) AS tabla, name, is_disabled FROM sys.triggers
WHERE name IN (N'TR_EventosInversor_estado_pendiente', N'TR_Intervenciones_estado_pendiente');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
