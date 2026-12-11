-- 00_limpieza.sql (minado L3 lote 2): norma demo = un dato sembrado mal se corrige DIRECTO en la tabla (sin historial ni guardas que detengan la corrida).
-- Borra SIEMPRE los 9 CambiosEstado SIN_DATOS CERRADOS falsos de los CEROS de L3 (004, 008, 023, 025, 046, 055, 059, 065, 070; detectado 21/07 13:00, cerrado 16/07 13:00: los creo el corte de linea de L2).
-- Si el conteo no es 9 solo informa y sigue. La limpieza de agosto de L2 ya esta hecha.
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
--#INCLUDE plan.inc.sql
DECLARE @sd INT = (SELECT COUNT(*) FROM dbo.CambiosEstado ce JOIN dbo.Equipos e ON e.equipo_id = ce.equipo_id WHERE ce.tipo = 'SIN_DATOS' AND ce.estado = 'CERRADO' AND ce.detectado_en = '2026-07-21T13:00:00' AND ce.cerrado_en = '2026-07-16T13:00:00'
                                  AND e.codigo IN ('CERO-004', 'CERO-008', 'CERO-023', 'CERO-025', 'CERO-046', 'CERO-055', 'CERO-059', 'CERO-065', 'CERO-070'));
IF @sd <> 9 PRINT '# 00 AVISO: se esperaban 9 SIN_DATOS falsos de L3 y hay ' + CAST(@sd AS VARCHAR(4)) + '; se borran los que haya';
IF @sd > 0 AND dbo.fn_vx_modo_demo() <> 1 PRINT '# 00 AVISO: modo demo apagado, el disparador impide borrar CambiosEstado';
ELSE IF @sd > 0
BEGIN
    BEGIN TRAN;
    UPDATE dbo.MinadoFila SET Estado = 'ELIMINADA' WHERE Tabla = N'CambiosEstado' AND Estado <> 'ELIMINADA' AND Clave IN (SELECT CONVERT(NVARCHAR(100), ce.cambio_id) FROM dbo.CambiosEstado ce JOIN dbo.Equipos e ON e.equipo_id = ce.equipo_id
        WHERE ce.tipo = 'SIN_DATOS' AND ce.estado = 'CERRADO' AND ce.detectado_en = '2026-07-21T13:00:00' AND ce.cerrado_en = '2026-07-16T13:00:00'
          AND e.codigo IN ('CERO-004', 'CERO-008', 'CERO-023', 'CERO-025', 'CERO-046', 'CERO-055', 'CERO-059', 'CERO-065', 'CERO-070'));
    DELETE ce FROM dbo.CambiosEstado ce JOIN dbo.Equipos e ON e.equipo_id = ce.equipo_id WHERE ce.tipo = 'SIN_DATOS' AND ce.estado = 'CERRADO' AND ce.detectado_en = '2026-07-21T13:00:00' AND ce.cerrado_en = '2026-07-16T13:00:00'
          AND e.codigo IN ('CERO-004', 'CERO-008', 'CERO-023', 'CERO-025', 'CERO-046', 'CERO-055', 'CERO-059', 'CERO-065', 'CERO-070');
    PRINT '# 00 borrados ' + CAST(@@ROWCOUNT AS VARCHAR(4)) + ' SIN_DATOS falsos de los CEROS de L3';
    COMMIT;
END
ELSE PRINT '# 00 los SIN_DATOS falsos de L3 ya no estan';
