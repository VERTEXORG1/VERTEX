-- 00_vaciar_jul_ago.sql (F07 · generador jul-ago) · VACIA julio y agosto de 2026 en pareja: ventana de Colombia (2026-07-01 05:00, 2026-09-01 05:00] UTC.
-- SIN respaldo ni reversa (decision del usuario 09/12): la unica red es UNA transaccion; si algo falla se deshace todo. Solo VERTEX_PRUEBA.
-- Requiere MODO_DEMO_SIN_SELLO = 1 (fn_vx_modo_demo(); los disparadores «no borrar» dejan pasar). NO apaga ningun disparador.
-- Uso: sqlcmd -d VERTEX_PRUEBA -i 00_vaciar_jul_ago.sql -v SOLO_CUENTA=1  (solo cuenta y deshace)  |  -v SOLO_CUENTA=0 (vacia de verdad)
-- Se conserva: esquema, procedimientos, catalogo/ubicacion (bloques 1 y 1b), capacidades, planes, productos, tarifas, umbrales, codigos de falla, usuarios, MinadoChequeo.
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
IF ISNULL(dbo.fn_vx_modo_demo(), 0) <> 1 THROW 50001, N'MODO_DEMO_SIN_SELLO no esta en 1: no se vacia nada.', 1;
DECLARE @solo BIT = $(SOLO_CUENTA);
DECLARE @t0 DATETIME2(0) = '2026-07-01T05:00:00', @t1 DATETIME2(0) = '2026-09-01T05:00:00';
IF EXISTS (SELECT 1 FROM dbo.ResumenMensualLinea WHERE mes >= '2026-07-01' AND mes < '2026-09-01')
   OR EXISTS (SELECT 1 FROM dbo.CompilacionesMensuales WHERE mes >= '2026-07-01' AND mes < '2026-09-01')
    THROW 50002, N'Julio o agosto ya estan compilados/sellados: el generador no los vacia.', 1;
CREATE TABLE #c (orden INT IDENTITY(1, 1), tabla VARCHAR(40) NOT NULL, filas BIGINT NOT NULL);
DECLARE @n BIGINT, @r BIGINT;
CREATE TABLE #prg (programa_id INT PRIMARY KEY); INSERT #prg SELECT programa_id FROM dbo.ProgramasMensuales WHERE mes IN ('2026-07-01', '2026-08-01');
CREATE TABLE #lot (lote_id INT PRIMARY KEY); INSERT #lot SELECT lote_id FROM dbo.ProduccionLotes WHERE programa_id IN (SELECT programa_id FROM #prg);
BEGIN TRAN;
-- 1) Lecturas crudas y su registro (por lotes de 100 mil filas)
SET @n = 0; WHILE 1 = 1 BEGIN DELETE TOP (100000) FROM dbo.LecturasInversor5min WHERE instante > @t0 AND instante <= @t1; SET @r = @@ROWCOUNT; SET @n += @r; IF @r = 0 BREAK; END
INSERT #c (tabla, filas) VALUES ('LecturasInversor5min', @n);
SET @n = 0; WHILE 1 = 1 BEGIN DELETE TOP (100000) FROM dbo.LecturasNodo5min WHERE instante > @t0 AND instante <= @t1; SET @r = @@ROWCOUNT; SET @n += @r; IF @r = 0 BREAK; END
INSERT #c (tabla, filas) VALUES ('LecturasNodo5min', @n);
DELETE FROM dbo.EventosInversor WHERE instante > @t0 AND instante <= @t1; INSERT #c VALUES ('EventosInversor', @@ROWCOUNT);
DELETE FROM dbo.LecturasInversorExtra WHERE instante > @t0 AND instante <= @t1; INSERT #c VALUES ('LecturasInversorExtra', @@ROWCOUNT);
DELETE FROM dbo.Mediciones WHERE event_time > @t0 AND event_time <= @t1 AND provenance <> 'REAL'; INSERT #c VALUES ('Mediciones (no REAL)', @@ROWCOUNT);
DELETE FROM dbo.RegistrosOriginales WHERE received_time >= @t0 AND received_time < DATEADD(DAY, 1, @t1) AND paquete_id IN (SELECT paquete_id FROM dbo.PaquetesAdquisicion WHERE creado_en >= @t0 AND creado_en < DATEADD(DAY, 1, @t1)); INSERT #c VALUES ('RegistrosOriginales', @@ROWCOUNT);
DELETE FROM dbo.PaquetesAdquisicion WHERE creado_en >= @t0 AND creado_en < DATEADD(DAY, 1, @t1) AND NOT EXISTS (SELECT 1 FROM dbo.RegistrosOriginales r WHERE r.paquete_id = PaquetesAdquisicion.paquete_id); INSERT #c VALUES ('PaquetesAdquisicion', @@ROWCOUNT);
-- 2) Derivados de las lecturas
DELETE FROM dbo.AvisosLecturasSinIdentificar WHERE creado_en >= @t0 AND creado_en < @t1; INSERT #c VALUES ('AvisosLecturasSinIdentificar', @@ROWCOUNT);
DELETE FROM dbo.CambiosEstado WHERE detectado_en >= @t0 AND detectado_en < @t1; INSERT #c VALUES ('CambiosEstado', @@ROWCOUNT);
DELETE FROM dbo.EventosTension WHERE inicio >= @t0 AND inicio < @t1; INSERT #c VALUES ('EventosTension', @@ROWCOUNT);
DELETE FROM dbo.EventosPostura WHERE inicio >= @t0 AND inicio < @t1; INSERT #c VALUES ('EventosPostura', @@ROWCOUNT);
-- 3) Mantenimiento (antes de Paros: IntervencionesMantenimiento.paro_id)
CREATE TABLE #iv (intervencion_id UNIQUEIDENTIFIER PRIMARY KEY);
INSERT #iv SELECT intervencion_id FROM dbo.IntervencionesMantenimiento
 WHERE (fecha_inicio >= @t0 AND fecha_inicio < @t1) OR carga_id IN (SELECT carga_id FROM dbo.CargasOrdenesMant WHERE cargado_en >= @t0 AND cargado_en < @t1);
DELETE FROM dbo.ContadoresCicloMotor WHERE reiniciado_por IN (SELECT intervencion_id FROM #iv); INSERT #c VALUES ('ContadoresCicloMotor', @@ROWCOUNT);
UPDATE dbo.ContadoresCicloMotor SET fin_ciclo = NULL, activo = 1 WHERE fin_ciclo >= @t0 AND fin_ciclo < @t1 AND NOT EXISTS (SELECT 1 FROM dbo.ContadoresCicloMotor n WHERE n.motor_id = ContadoresCicloMotor.motor_id AND n.activo = 1);   -- reabre el ciclo que cerro una orden borrada
DELETE FROM dbo.IntervencionPersonal WHERE intervencion_id IN (SELECT intervencion_id FROM #iv); INSERT #c VALUES ('IntervencionPersonal', @@ROWCOUNT);
DELETE FROM dbo.IntervencionRepuestos WHERE intervencion_id IN (SELECT intervencion_id FROM #iv); INSERT #c VALUES ('IntervencionRepuestos', @@ROWCOUNT);
DELETE FROM dbo.IntervencionesMantenimiento WHERE intervencion_id IN (SELECT intervencion_id FROM #iv); INSERT #c VALUES ('IntervencionesMantenimiento', @@ROWCOUNT);
DELETE FROM dbo.CargasOrdenesMant WHERE cargado_en >= @t0 AND cargado_en < @t1; INSERT #c VALUES ('CargasOrdenesMant', @@ROWCOUNT);
DELETE FROM dbo.EjecucionesMantenimiento WHERE inicio_utc >= @t0 AND inicio_utc < @t1; INSERT #c VALUES ('EjecucionesMantenimiento', @@ROWCOUNT);
-- 4) Ciclo Sesiones <-> Paros: se corta y se borra
UPDATE dbo.SesionesMarcha SET paro_id = NULL WHERE inicio >= @t0 AND inicio < @t1 AND paro_id IS NOT NULL;
UPDATE dbo.Paros SET sesion_id = NULL WHERE inicio >= @t0 AND inicio < @t1 AND sesion_id IS NOT NULL;
DELETE FROM dbo.SesionesMarcha WHERE inicio >= @t0 AND inicio < @t1; INSERT #c VALUES ('SesionesMarcha', @@ROWCOUNT);
DELETE FROM dbo.Paros WHERE inicio >= @t0 AND inicio < @t1; INSERT #c VALUES ('Paros', @@ROWCOUNT);
DELETE FROM dbo.InterrupcionesEnergiaRed WHERE inicio >= @t0 AND inicio < @t1; INSERT #c VALUES ('InterrupcionesEnergiaRed', @@ROWCOUNT);
-- 5) Produccion (hijos primero)
DELETE FROM dbo.ProduccionTramoCajas WHERE tramo_id IN (SELECT tramo_id FROM dbo.ProduccionTramos WHERE lote_id IN (SELECT lote_id FROM #lot)); INSERT #c VALUES ('ProduccionTramoCajas', @@ROWCOUNT);
DELETE FROM dbo.ProduccionTramoM2 WHERE tramo_id IN (SELECT tramo_id FROM dbo.ProduccionTramos WHERE lote_id IN (SELECT lote_id FROM #lot)); INSERT #c VALUES ('ProduccionTramoM2', @@ROWCOUNT);
DELETE FROM dbo.ProduccionTramos WHERE lote_id IN (SELECT lote_id FROM #lot); INSERT #c VALUES ('ProduccionTramos', @@ROWCOUNT);
DELETE FROM dbo.ProduccionLoteCierre WHERE lote_id IN (SELECT lote_id FROM #lot); INSERT #c VALUES ('ProduccionLoteCierre', @@ROWCOUNT);
DELETE FROM dbo.ProduccionLoteEquipo WHERE lote_id IN (SELECT lote_id FROM #lot); INSERT #c VALUES ('ProduccionLoteEquipo', @@ROWCOUNT);
DELETE FROM dbo.ProduccionLoteFechas WHERE lote_id IN (SELECT lote_id FROM #lot); INSERT #c VALUES ('ProduccionLoteFechas', @@ROWCOUNT);
DELETE FROM dbo.ProduccionLoteMes WHERE lote_id IN (SELECT lote_id FROM #lot) OR mes IN ('2026-07-01', '2026-08-01'); INSERT #c VALUES ('ProduccionLoteMes', @@ROWCOUNT);
DELETE FROM dbo.ProgramaMensualHistorial WHERE programa_id IN (SELECT programa_id FROM #prg); INSERT #c VALUES ('ProgramaMensualHistorial', @@ROWCOUNT);
DELETE FROM dbo.ProduccionLotes WHERE lote_id IN (SELECT lote_id FROM #lot); INSERT #c VALUES ('ProduccionLotes', @@ROWCOUNT);
DELETE FROM dbo.ProgramasMensuales WHERE programa_id IN (SELECT programa_id FROM #prg); INSERT #c VALUES ('ProgramasMensuales', @@ROWCOUNT);
DELETE FROM dbo.LecturasMedidorEnergia WHERE periodo_desde >= '2026-07-01' AND periodo_desde < '2026-09-01'; INSERT #c VALUES ('LecturasMedidorEnergia', @@ROWCOUNT);
-- 6) Calendario y registro del minado de esos meses
DELETE FROM dbo.CalendarioLineas WHERE desde < @t1 AND ISNULL(hasta, '9999-12-31') > @t0; INSERT #c VALUES ('CalendarioLineas', @@ROWCOUNT);
DELETE FROM dbo.MinadoError WHERE FilaId IN (SELECT f.FilaId FROM dbo.MinadoFila f JOIN dbo.MinadoCorrida k ON k.CorridaId = f.CorridaId WHERE CONVERT(VARCHAR(7), k.Mes, 120) IN ('2026-07', '2026-08')); INSERT #c VALUES ('MinadoError', @@ROWCOUNT);
DELETE FROM dbo.MinadoFila WHERE CorridaId IN (SELECT CorridaId FROM dbo.MinadoCorrida WHERE CONVERT(VARCHAR(7), Mes, 120) IN ('2026-07', '2026-08')); INSERT #c VALUES ('MinadoFila', @@ROWCOUNT);
DELETE FROM dbo.MinadoCorrida WHERE CONVERT(VARCHAR(7), Mes, 120) IN ('2026-07', '2026-08'); INSERT #c VALUES ('MinadoCorrida', @@ROWCOUNT);
SELECT orden, tabla, filas FROM #c ORDER BY orden;
-- Guarda: nada de la ventana debe quedar
IF EXISTS (SELECT 1 FROM dbo.LecturasInversor5min WHERE instante > @t0 AND instante <= @t1) OR EXISTS (SELECT 1 FROM dbo.ProduccionLotes WHERE lote_id IN (SELECT lote_id FROM #lot))
    THROW 50003, N'Quedaron filas en la ventana: se deshace todo.', 1;
IF @solo = 1 BEGIN ROLLBACK; PRINT 'SOLO_CUENTA=1: se deshizo todo (nada borrado).'; END
ELSE BEGIN COMMIT; PRINT 'Julio y agosto vaciados (ventana 2026-07-01 05:00 a 2026-09-01 05:00 UTC).'; END
