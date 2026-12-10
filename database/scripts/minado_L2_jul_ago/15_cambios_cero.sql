-- 15_cambios_cero.sql (minado L2 jul-ago): los dos relevos de CERO por falla, en el historial de tomas (antes de las lecturas, para que cada toma lea al CERO correcto en cada momento).
--  053 (caja L2-C04) sale 18/08 15:10 UTC (10:10 Col); entra 021 a las 16:00 UTC (11:00 Col) en la toma 1. 010 (caja L2-C03) sale 22/08 15:10 UTC; entra 039 a las 16:00 UTC en la toma 2 (solo su motor 1: la toma 1 de esa caja no tiene corriente programada).
-- Procedimiento normal sp_vx_inversor_asignar_toma; el motivo lleva la marca «MINADO L2 jul-ago» (00_vaciar la usa para deshacerlo).
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @a UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin');
IF @a IS NULL THROW 50404, N'Falta admin.', 1;
IF EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial WHERE motivo LIKE N'MINADO L2 jul-ago%') THROW 50005, N'Ya hay cambios de CERO: corre antes 00_vaciar.', 1;
DECLARE @m039 VARCHAR(30) = (SELECT mo.codigo FROM dbo.EquipoMotorHistorial mh JOIN dbo.Equipos e ON e.equipo_id = mh.equipo_id JOIN dbo.Motores mo ON mo.motor_id = mh.motor_id
                             WHERE e.codigo = 'CERO-039' AND mh.fecha_fin IS NULL AND mh.funcion_motor_id = 1);
IF @m039 IS NULL THROW 50404, N'CERO-039 no tiene motor de funcion 1.', 1;
BEGIN TRAN;
-- Falla 1: 053 sale de la linea (sus dos tomas), entra 021
EXEC dbo.sp_vx_inversor_asignar_toma @actor_id = @a, @serie = 'GA500-L2C04T1', @caja_codigo = 'L2-C04', @toma_numero = 1, @cero_codigo = NULL, @motivo = N'MINADO L2 jul-ago: CERO-053 falla (sobrecorriente) y sale al banco', @desde = '2026-08-18T15:10:00', @silencioso = 1;
EXEC dbo.sp_vx_inversor_asignar_toma @actor_id = @a, @serie = 'GA500-L2C04T2', @caja_codigo = 'L2-C04', @toma_numero = 2, @cero_codigo = NULL, @motivo = N'MINADO L2 jul-ago: CERO-053 falla (sobrecorriente) y sale al banco', @desde = '2026-08-18T15:10:00', @silencioso = 1;
EXEC dbo.sp_vx_inversor_asignar_toma @actor_id = @a, @serie = 'GA500-L2C04T1', @caja_codigo = 'L2-C04', @toma_numero = 1, @cero_codigo = 'CERO-021', @motivo = N'MINADO L2 jul-ago: entra CERO-021 en lugar del 053', @confirmar_traslado = 1, @desde = '2026-08-18T16:00:00', @silencioso = 1;
-- Falla 2: 010 sale, entra 039 (un motor)
EXEC dbo.sp_vx_inversor_asignar_toma @actor_id = @a, @serie = 'GA500-L2C03T2', @caja_codigo = 'L2-C03', @toma_numero = 2, @cero_codigo = NULL, @motivo = N'MINADO L2 jul-ago: CERO-010 falla (temperatura alta) y sale al banco', @desde = '2026-08-22T15:10:00', @silencioso = 1;
EXEC dbo.sp_vx_inversor_asignar_toma @actor_id = @a, @serie = 'GA500-L2C03T2', @caja_codigo = 'L2-C03', @toma_numero = 2, @cero_codigo = 'CERO-039', @motor_codigo = @m039, @motivo = N'MINADO L2 jul-ago: entra CERO-039 en lugar del 010', @confirmar_traslado = 1, @desde = '2026-08-22T16:00:00', @silencioso = 1;
EXEC dbo.sp_vx_inversor_asignar_toma @actor_id = @a, @serie = 'GA500-L2C05T2', @caja_codigo = 'L2-C05', @toma_numero = 2, @cero_codigo = NULL, @motivo = N'MINADO L2 jul-ago: CERO-039 sale de la caja L2-C05 (el segundo motor no se traslada)', @desde = '2026-08-22T16:00:00', @silencioso = 1;
-- Guarda: cada CERO vigente en una sola toma al final y sin horas NULL
IF EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial h JOIN dbo.Equipos e ON e.equipo_id = h.equipo_id WHERE h.hasta IS NULL AND e.codigo IN ('CERO-053', 'CERO-010'))
    THROW 50006, N'053 o 010 siguen en una toma.', 1;
IF (SELECT COUNT(DISTINCT h.toma_id) FROM dbo.TomaInversorHistorial h JOIN dbo.Equipos e ON e.equipo_id = h.equipo_id WHERE h.hasta IS NULL AND e.codigo IN ('CERO-021', 'CERO-039')) <> 2
    THROW 50006, N'021 y 039 deben quedar cada uno en una toma.', 1;
IF EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial WHERE motivo LIKE N'MINADO L2 jul-ago%' AND (desde IS NULL OR desde < '2026-07-01T05:00:00' OR desde > '2026-09-01T05:00:00'))
    THROW 50006, N'Una hora de relevo es NULL o esta fuera de la ventana.', 1;
COMMIT;
PRINT '# relevos de CERO hechos (053->021 el 18/08, 010->039 el 22/08)';
