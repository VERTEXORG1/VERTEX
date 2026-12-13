-- calendario_dic.sql (orquestador, 12/12/2026): L4 ACTIVA desde 01/12 08:00 Colombia; L5 APAGADA_PROGRAMA desde el fin de su lote L5-2611-04.
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @a UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'director.produccion1');
DECLARE @l4 UNIQUEIDENTIFIER = (SELECT linea_id FROM dbo.Lineas WHERE numero = 4), @l5 UNIQUEIDENTIFIER = (SELECT linea_id FROM dbo.Lineas WHERE numero = 5);
DECLARE @f5 DATETIME2(0) = (SELECT fin_prog FROM dbo.ProduccionLotes WHERE codigo = 'L5-2611-04');
IF @a IS NULL OR @l4 IS NULL OR @l5 IS NULL OR @f5 IS NULL THROW 50001, N'Faltan datos.', 1;
EXEC dbo.sp_vx_calendario_lineas_guardar @actor_id = @a, @linea_id = @l4, @desde = '2026-12-01T13:00:00', @hasta = NULL, @estado = 'ACTIVA', @motivo = N'Minado mensual: L4 arranca en diciembre (rota con L5)', @origen = 'MINADO';
EXEC dbo.sp_vx_calendario_lineas_guardar @actor_id = @a, @linea_id = @l5, @desde = @f5, @hasta = NULL, @estado = 'APAGADA_PROGRAMA', @motivo = N'Minado mensual: L5 se apaga al terminar L5-2611-04', @origen = 'MINADO';
SELECT l.numero, k.estado, CONVERT(varchar(16),k.desde,120) d, CONVERT(varchar(16),k.hasta,120) h FROM dbo.CalendarioLineas k JOIN dbo.Lineas l ON l.linea_id=k.linea_id WHERE l.numero IN (4,5) AND (k.hasta IS NULL OR k.hasta > '20261101') ORDER BY 1, k.desde;
