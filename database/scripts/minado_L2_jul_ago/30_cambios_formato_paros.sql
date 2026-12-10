-- 30_cambios_formato_paros.sql (minado L2 jul-ago): derivados normales de las lecturas (interrupciones, cambios de estado, paros dia a dia) y los DOS paros del plan con equipos ENCENDIDOS:
--   cambio de formato A->B (21/07 08:00-14:00 Col, causa CAMBIO_FORMATO) y hueco B->C (05/08 17:00-18:00 Col, causa CAMBIO_REFERENCIA: cambio de producto/esmalte, mismo formato).
-- Los motores y CEROS siguen consumiendo (lecturas de la etapa 20) sin produccion: el paro queda con conectado = 1. Procedimientos normales; sin paros en lineas apagadas (L2 nunca lo esta).
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @seed INT = 20260701;
--#INCLUDE plan_L2.inc.sql
DECLARE @a UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin'), @l2 UNIQUEIDENTIFIER = (SELECT linea_id FROM dbo.Lineas WHERE numero = 2),
        @c_cf SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'CAMBIO_FORMATO'), @c_lim SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'CAMBIO_REFERENCIA');
IF @a IS NULL OR @l2 IS NULL OR @c_cf IS NULL OR @c_lim IS NULL THROW 50001, N'Falta admin, linea 2 o una causa de paro.', 1;
IF NOT EXISTS (SELECT 1 FROM dbo.LecturasInversor5min WHERE instante > @t0) THROW 50002, N'No hay lecturas: corre antes la etapa 20.', 1;
DECLARE @pn INT;
EXEC dbo.sp_vx_interrupciones_revisar @desde = @t0, @hasta = @t1, @planta_nuevas = @pn OUTPUT, @silencioso = 1;
EXEC dbo.sp_vx_cambios_estado_detectar;
PRINT '# interrupciones y cambios de estado revisados';
DECLARE @d DATETIME2(0) = @t0, @h DATETIME2(0), @np INT = 0;
WHILE @d < @t1
BEGIN
    SET @h = DATEADD(DAY, 1, @d);
    EXEC dbo.sp_vx_paros_revisar @desde = @d, @hasta = @h, @instante = @h;
    SET @d = @h; SET @np += 1;
END
PRINT '# paros revisados dia a dia: ' + CAST(@np AS VARCHAR(4)) + ' dias';
BEGIN TRAN;
EXEC dbo.sp_vx_paro_registrar @actor_id = @a, @alcance = 'LINEA', @inicio = @A1, @fin = @B0, @linea_id = @l2, @conectado = 1, @detiene_linea = 1, @causa_id = @c_cf,
     @nota = N'Cambio de formato 60x60 a 30x60 en la linea 2: motores y CEROS encendidos, sin produccion (consumo sin producir).', @origen = 'MINADO', @instante = @B0;
EXEC dbo.sp_vx_paro_registrar @actor_id = @a, @alcance = 'LINEA', @inicio = @B1, @fin = @C0, @linea_id = @l2, @conectado = 1, @detiene_linea = 1, @causa_id = @c_lim,
     @nota = N'Cambio de producto (Cervino blanco a Solera, mismo formato 30x60): limpieza y cambio de esmalte con equipos encendidos.', @origen = 'MINADO', @instante = @C0;
IF (SELECT COUNT(*) FROM dbo.Paros WHERE alcance = 'LINEA' AND linea_id = @l2 AND causa_id IN (@c_cf, @c_lim) AND inicio IN (@A1, @B1) AND fin IN (@B0, @C0)) <> 2 THROW 50006, N'No quedaron los 2 paros de linea del plan.', 1;
IF EXISTS (SELECT 1 FROM dbo.Paros WHERE inicio < @t0 AND inicio > DATEADD(DAY, -1, @t0)) THROW 50006, N'Paro fuera de la ventana.', 1;
COMMIT;
PRINT '# paros del plan registrados (cambio de formato y hueco), conectado = 1';
