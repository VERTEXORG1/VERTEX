-- correccion_preventivos_oct.sql (orquestador, 12/12/2026; norma demo: correccion directa). Quita el preventivo de octubre a los 8 CEROS que siguieron en marcha
-- durante el (010, 053, 002, 041, 003, 036, 064, 008): 6 con leves/falla quedan con preventivo VENCIDO (plan) y su ciclo del 30 % vuelve a contar desde julio.
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @c TABLE (cod VARCHAR(30) PRIMARY KEY, eq UNIQUEIDENTIFIER, im UNIQUEIDENTIFIER, ini DATETIME2(0), fin DATETIME2(0));
INSERT @c SELECT e.codigo, e.equipo_id, im.intervencion_id, im.fecha_inicio, im.fecha_fin FROM IntervencionesMantenimiento im JOIN Equipos e ON e.equipo_id = im.equipo_id
WHERE im.clase = 'PREVENTIVO' AND im.fecha_inicio >= '20261001' AND im.fecha_inicio < '20261101' AND e.codigo IN ('CERO-010','CERO-053','CERO-002','CERO-041','CERO-003','CERO-036','CERO-064','CERO-008');
IF (SELECT COUNT(*) FROM @c) <> 8 THROW 50001, N'Se esperaban 8 preventivos.', 1;
BEGIN TRAN;
DELETE x FROM ContadoresCicloMotor x JOIN @c c ON c.im = x.reiniciado_por;
DELETE x FROM IntervencionPersonal x JOIN @c c ON c.im = x.intervencion_id;
DELETE x FROM IntervencionRepuestos x JOIN @c c ON c.im = x.intervencion_id;
DELETE x FROM IntervencionesMantenimiento x JOIN @c c ON c.im = x.intervencion_id;
PRINT '# intervenciones borradas: ' + CAST(@@ROWCOUNT AS VARCHAR(5));
DELETE h FROM TomaInversorHistorial h JOIN @c c ON c.eq = h.equipo_id WHERE h.motivo LIKE N'MINADO MENSUAL: vuelve a su toma tras el preventivo%';
PRINT '# tomas de vuelta borradas: ' + CAST(@@ROWCOUNT AS VARCHAR(5));
UPDATE h SET hasta = NULL FROM TomaInversorHistorial h JOIN @c c ON c.eq = h.equipo_id WHERE h.hasta BETWEEN DATEADD(HOUR, -2, c.ini) AND c.fin;
PRINT '# tomas reabiertas: ' + CAST(@@ROWCOUNT AS VARCHAR(5));
DECLARE @u TABLE (eq UNIQUEIDENTIFIER, desde DATETIME2(3));
DELETE u OUTPUT deleted.activo_id, deleted.desde INTO @u FROM UbicacionesActivo u JOIN @c c ON c.eq = u.activo_id WHERE u.nota LIKE N'MINADO MENSUAL: llega al banco para el preventivo%';
PRINT '# ubicaciones de banco borradas: ' + CAST(@@ROWCOUNT AS VARCHAR(5));
UPDATE u SET hasta = NULL FROM UbicacionesActivo u JOIN @u d ON d.eq = u.activo_id AND u.hasta = d.desde;
PRINT '# ubicaciones previas reabiertas: ' + CAST(@@ROWCOUNT AS VARCHAR(5));
IF EXISTS (SELECT eq FROM (SELECT h.equipo_id eq, h.toma_id FROM TomaInversorHistorial h JOIN @c c ON c.eq = h.equipo_id WHERE h.hasta IS NULL) z GROUP BY eq HAVING COUNT(*) > 2) THROW 50002, N'Toma abierta duplicada.', 1;
COMMIT;
DECLARE @e UNIQUEIDENTIFIER, @n INT = 0;
DECLARE k CURSOR LOCAL FAST_FORWARD FOR SELECT eq FROM @c;
OPEN k; FETCH k INTO @e;
WHILE @@FETCH_STATUS = 0 BEGIN BEGIN TRY EXEC dbo.sp_vx_estados_recalcular @equipo_id = @e, @desde_cambio = '2026-07-01'; SET @n += 1; END TRY BEGIN CATCH PRINT '# ERROR estados: ' + ERROR_MESSAGE(); END CATCH FETCH k INTO @e; END
CLOSE k; DEALLOCATE k;
PRINT '# estados recalculados: ' + CAST(@n AS VARCHAR(3));
