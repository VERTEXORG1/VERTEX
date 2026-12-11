-- 15_cambio_formato.sql (minado L2 lote 2): paro de LINEA de L2 del 21/07 13:00 a 19:00 UTC (08:00-14:00 Colombia), causa CAMBIO_FORMATO (60x60 -> 30x60), conectado = 1: motores y CEROS siguen consumiendo (lecturas de la etapa 20, sin piezas).
-- Igual que el paro del cambio de formato del minado L2 de julio-agosto (sp_vx_paro_registrar, origen MINADO). No depende de las lecturas.
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
--#INCLUDE plan.inc.sql
DECLARE @a UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin'), @lid UNIQUEIDENTIFIER = (SELECT linea_id FROM dbo.Lineas WHERE numero = @lin), @c SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'CAMBIO_FORMATO');
DECLARE @i DATETIME2(0) = (SELECT l0 FROM #plan), @f DATETIME2(0) = (SELECT ini FROM #plan);
IF @a IS NULL OR @lid IS NULL OR @c IS NULL THROW 50001, N'Falta admin, la linea o la causa CAMBIO_FORMATO.', 1;
IF EXISTS (SELECT 1 FROM dbo.Paros WHERE alcance = 'LINEA' AND linea_id = @lid AND causa_id = @c AND inicio = @i AND fin = @f) BEGIN PRINT '# 15 el paro de cambio de formato ya existe: nada que hacer'; RETURN; END
BEGIN TRAN;
EXEC dbo.sp_vx_paro_registrar @actor_id = @a, @alcance = 'LINEA', @inicio = @i, @fin = @f, @linea_id = @lid, @conectado = 1, @detiene_linea = 1, @causa_id = @c,
     @nota = N'Cambio de formato 60x60 a 30x60 en la linea 2: motores y CEROS encendidos, sin produccion (consumo sin producir).', @origen = 'MINADO', @instante = @f;
IF (SELECT COUNT(*) FROM dbo.Paros WHERE alcance = 'LINEA' AND linea_id = @lid AND causa_id = @c AND inicio = @i AND fin = @f AND conectado = 1) <> 1 THROW 50006, N'No quedo el paro de cambio de formato.', 1;
COMMIT;
PRINT '# 15 paro de cambio de formato registrado: 2026-07-21 13:00 a 19:00 UTC (08:00-14:00 Colombia), conectado = 1';
