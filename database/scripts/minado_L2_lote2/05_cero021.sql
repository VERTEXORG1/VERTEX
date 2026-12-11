-- 05_cero021.sql (minado L2 lote 2): CERO-021 (sencillo, RESERVA de L2 sin toma) entra a la toma libre L2-C10 toma 1 como el 10.o CERO de L2, conectado y APAGADO (sin lecturas), desde @l0 = 21/07 13:00 UTC (dentro del cambio de formato).
-- Procedimiento normal sp_vx_inversor_asignar_toma (cierra la vigencia vacia de la toma y abre la nueva a esa hora). Requiere la etapa 00 (la toma 39 queda vacia y 021 sin historial).
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
--#INCLUDE plan.inc.sql
DECLARE @a UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin'), @e021 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE codigo = 'CERO-021'), @ser VARCHAR(50);
IF @a IS NULL OR @e021 IS NULL THROW 50404, N'Falta admin o CERO-021.', 1;
IF EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial WHERE equipo_id = @e021 AND desde = @l0 AND hasta IS NULL) BEGIN PRINT '# 05 CERO-021 ya esta en su toma desde el 21/07 13:00: nada que hacer'; RETURN; END
IF EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial WHERE equipo_id = @e021) THROW 50006, N'CERO-021 tiene historial de toma: corre antes la etapa 00.', 1;
SELECT @ser = i.serie FROM dbo.TomaInversorHistorial h JOIN dbo.Tomas t ON t.toma_id = h.toma_id JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id JOIN dbo.Inversores i ON i.inversor_id = h.inversor_id
WHERE c.codigo = 'L2-C10' AND t.numero = 1 AND h.hasta IS NULL AND h.equipo_id IS NULL AND h.desde <= @l0;
IF @ser IS NULL THROW 50404, N'La toma 1 de L2-C10 no esta libre (vacia y vigente) a esa hora.', 1;
EXEC dbo.sp_vx_inversor_asignar_toma @actor_id = @a, @serie = @ser, @caja_codigo = 'L2-C10', @toma_numero = 1, @cero_codigo = 'CERO-021',
     @motivo = N'MINADO L2 lote 2: entra CERO-021 (reserva de L2) como 10.o CERO, conectado y apagado', @desde = @l0, @silencioso = 1;
IF NOT EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial WHERE equipo_id = @e021 AND desde = @l0 AND hasta IS NULL) THROW 50006, N'CERO-021 no quedo en su toma.', 1;
IF (SELECT COUNT(DISTINCT e.codigo) FROM dbo.TomaInversorHistorial h JOIN dbo.Tomas t ON t.toma_id = h.toma_id JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id JOIN dbo.Equipos e ON e.equipo_id = h.equipo_id
    WHERE c.linea = @lin AND h.hasta IS NULL AND e.codigo LIKE 'CERO-%') <> 10 THROW 50006, N'L2 debe quedar con 10 CEROS en tomas vigentes.', 1;
PRINT '# 05 CERO-021 asignado a L2-C10 toma 1 desde 2026-07-21 13:00 UTC (10 CEROS en L2)';
