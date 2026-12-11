-- 15_cambio_referencia.sql (minado L3 lote 2): paro de LINEA de L3 del 16/07 13:00 a 13:45 UTC (08:00-08:45 Colombia), causa CAMBIO_REFERENCIA (mismo formato 30x60, de Cervino blanco a Solera), conectado = 1:
-- motores y CEROS en marcha siguen consumiendo (lecturas de la etapa 20, sin piezas). Igual que el paro de cambio de formato de L2 (sp_vx_paro_registrar, origen MINADO). No depende de las lecturas.
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
--#INCLUDE plan.inc.sql
DECLARE @a UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin'), @lid UNIQUEIDENTIFIER = (SELECT linea_id FROM dbo.Lineas WHERE numero = @lin), @c SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'CAMBIO_REFERENCIA');
DECLARE @i DATETIME2(0) = (SELECT l0 FROM #plan), @f DATETIME2(0) = (SELECT ini FROM #plan);
IF @a IS NULL OR @lid IS NULL OR @c IS NULL THROW 50001, N'Falta admin, la linea o la causa CAMBIO_REFERENCIA.', 1;
IF EXISTS (SELECT 1 FROM dbo.Paros WHERE alcance = 'LINEA' AND linea_id = @lid AND causa_id = @c AND inicio = @i AND fin = @f) BEGIN PRINT '# 15 el paro de cambio de referencia ya existe: nada que hacer'; RETURN; END
BEGIN TRAN;
EXEC dbo.sp_vx_paro_registrar @actor_id = @a, @alcance = 'LINEA', @inicio = @i, @fin = @f, @linea_id = @lid, @conectado = 1, @detiene_linea = 1, @causa_id = @c,
     @nota = N'Cambio de referencia en la linea 3 (Cervino blanco a Solera, mismo formato 30x60): motores y CEROS encendidos, sin produccion (consumo sin producir).', @origen = 'MINADO', @instante = @f;
IF (SELECT COUNT(*) FROM dbo.Paros WHERE alcance = 'LINEA' AND linea_id = @lid AND causa_id = @c AND inicio = @i AND fin = @f AND conectado = 1) <> 1 THROW 50006, N'No quedo el paro de cambio de referencia.', 1;
COMMIT;
PRINT '# 15 paro de cambio de referencia registrado: 2026-07-16 13:00 a 13:45 UTC (08:00-08:45 Colombia), conectado = 1';
