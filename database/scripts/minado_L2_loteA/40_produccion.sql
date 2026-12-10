-- 40_produccion.sql (minado L2 lote A): INICIAR a las 19:00 UTC con los procedimientos normales y cierre del lote A el 21/07 13:00 UTC con fin_real digitado: PROGRAMADO -> EN_PROCESO -> TERMINADO (Cerrado). Julio NO se cierra.
-- sp_vx_produccion_lote_accion (INICIAR), sp_vx_produccion_horas_confirmar, sp_vx_produccion_lote_cerrar (con @fin_real), sp_vx_produccion_m2_guardar. Una transaccion; guarda al final.
-- Guardas (cambio 10/12): NO detienen; registran por fila en MinadoError (errores_ini/errores_fin.inc.sql). El inicio real de cada tramo es el PRIMER PAQUETE de la sonda (fuente PAQUETE, llega a +5, +10... min), no la hora del plan.
-- m2: primera/segunda/rotura del plan (A 90/9/1); censado = digitado.
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @seed INT = 20260701;
--#INCLUDE plan_A.inc.sql
--#INCLUDE errores_ini.inc.sql
DECLARE @a UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'director.produccion1');
IF @a IS NULL THROW 50404, N'Falta el director de produccion.', 1;
IF NOT EXISTS (SELECT 1 FROM dbo.LecturasInversor5min WHERE instante > @A0) THROW 50002, N'Faltan las lecturas (etapa 20): el sello de energia del cierre las necesita.', 1;
IF (SELECT COUNT(*) FROM dbo.ProduccionLotes l JOIN #plan p ON p.ini = l.inicio_prog AND p.fin = l.fin_prog WHERE l.linea = 2 AND l.estado = 'PROGRAMADO') <> 1 THROW 50005, N'El lote A de L2 debe estar PROGRAMADO (corre 10 y no repitas 40).', 1;
IF ISNULL(dbo.fn_vx_modo_demo(), 0) <> 1 THROW 50001, N'MODO_DEMO_SIN_SELLO no esta en 1.', 1;
DECLARE @sello TABLE (confirmadas INT, sellados INT, ocupado BIT);
DECLARE @letra CHAR(1), @ini DATETIME2(3), @fin DATETIME2(3), @m2 DECIMAL(14, 2), @p1 DECIMAL(5, 4), @p2 DECIMAL(5, 4), @lid INT, @ci DATETIME2(3), @ahora DATETIME2(3), @tid INT;
DECLARE @prim DECIMAL(12, 2), @seg DECIMAL(12, 2), @rot DECIMAL(12, 2);
BEGIN TRAN;
DECLARE cp CURSOR LOCAL FAST_FORWARD FOR SELECT letra, ini, fin, m2, pct1, pct2 FROM #plan ORDER BY ini;
OPEN cp; FETCH cp INTO @letra, @ini, @fin, @m2, @p1, @p2;
WHILE @@FETCH_STATUS = 0
BEGIN
    SELECT @lid = l.lote_id FROM dbo.ProduccionLotes l WHERE l.linea = 2 AND l.inicio_prog = @ini;
    IF @lid IS NULL THROW 50404, N'No se encontro el lote del plan.', 1;
    EXEC dbo.sp_vx_produccion_lote_accion @actor_id = @a, @lote_id = @lid, @accion = 'INICIAR', @nota = N'Inicio del lote A segun el plan (minado L2 lote A).', @instante = @ini;
    SET @ci = DATEADD(MINUTE, 20, @ini); DELETE @sello; INSERT @sello EXEC dbo.sp_vx_produccion_horas_confirmar @instante = @ci;
    SET @prim = ROUND(@m2 * @p1, 2); SET @seg = ROUND(@m2 * @p2, 2); SET @rot = ROUND(@m2 - @prim - @seg, 2);
    SET @ahora = DATEADD(MINUTE, 5, @fin);
    EXEC dbo.sp_vx_produccion_lote_cerrar @actor_id = @a, @lote_id = @lid, @m2_censado_primera = @prim, @m2_censado_segunda = @seg, @m2_censado_rotura = @rot, @m2_censado_tercera = NULL,
         @nota = N'Cierre del lote con m2 censados (minado L2 lote A).', @m2_digitado_primera = @prim, @m2_digitado_segunda = @seg, @m2_digitado_rotura = @rot, @m2_digitado_tercera = NULL,
         @instante = @ahora, @fin_real = @fin;
    SELECT TOP (1) @tid = tramo_id FROM dbo.ProduccionTramos WHERE lote_id = @lid ORDER BY numero DESC;
    IF NOT EXISTS (SELECT 1 FROM dbo.ProduccionTramoM2 WHERE tramo_id = @tid)
        EXEC dbo.sp_vx_produccion_m2_guardar @actor_id = @a, @tramo_id = @tid, @m2_primera = @prim, @m2_segunda = @seg, @m2_rotura = @rot, @nota = N'm2 del tramo al cerrar el lote (minado L2 lote A).', @m2_tercera = NULL;
    SET @ci = DATEADD(MINUTE, 20, @ahora); DELETE @sello; INSERT @sello EXEC dbo.sp_vx_produccion_horas_confirmar @instante = @ci;
    PRINT '# lote ' + @letra + ' iniciado ' + CONVERT(VARCHAR(16), @ini, 126) + ' y cerrado ' + CONVERT(VARCHAR(16), @fin, 126) + ' (UTC)';
    FETCH cp INTO @letra, @ini, @fin, @m2, @p1, @p2;
END
CLOSE cp; DEALLOCATE cp;
-- Guardas (NO detienen: cada fallo va a #err_minado y de ahi a MinadoError). Se comparan las horas con lo que el sistema registro, no con la hora del plan: el inicio real es el del primer paquete (inicio_real del primer tramo).
INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle)   -- lote que no quedo TERMINADO / detenido / cancelado
SELECT N'ProduccionLotes', CONVERT(NVARCHAR(100), l.lote_id), CONVERT(CHAR(7), DATEADD(HOUR, -5, p.ini), 120), CAST(l.fin_real AS DATETIME2(3)), 'LOTE_SIN_CIERRE',
       LEFT(CONCAT(N'Lote ', l.codigo, N': estado ', l.estado, N' (se esperaba TERMINADO).'), 400)
FROM dbo.ProduccionLotes l JOIN #plan p ON p.ini = l.inicio_prog AND p.fin = l.fin_prog WHERE l.linea = 2 AND l.estado <> 'TERMINADO';
INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle)   -- fin real distinto del plan, o inicio real distinto del primer paquete (inicio_real del primer tramo) / vacio
SELECT N'ProduccionLotes', CONVERT(NVARCHAR(100), l.lote_id), CONVERT(CHAR(7), DATEADD(HOUR, -5, p.ini), 120), CAST(COALESCE(l.inicio_real, p.ini) AS DATETIME2(3)), 'GUARDA_MINADO_L2',
       LEFT(CONCAT(N'Lote ', l.codigo, N': inicio_real ', ISNULL(CONVERT(VARCHAR(19), l.inicio_real, 120), N'VACIO'), N' UTC vs primer paquete (inicio_real del primer tramo) ', ISNULL(CONVERT(VARCHAR(19), f.inicio_real, 120), N'VACIO'),
                   N' UTC; fin_real ', ISNULL(CONVERT(VARCHAR(19), l.fin_real, 120), N'VACIO'), N' UTC vs plan ', CONVERT(VARCHAR(19), p.fin, 120), N' UTC.'), 400)
FROM dbo.ProduccionLotes l JOIN #plan p ON p.ini = l.inicio_prog AND p.fin = l.fin_prog
OUTER APPLY (SELECT TOP (1) t.inicio_real FROM dbo.ProduccionTramos t WHERE t.lote_id = l.lote_id ORDER BY t.numero) f
WHERE l.linea = 2 AND l.estado = 'TERMINADO' AND (l.inicio_real IS NULL OR f.inicio_real IS NULL OR l.inicio_real <> f.inicio_real OR l.fin_real IS NULL OR l.fin_real <> p.fin);
INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle)   -- el inicio real no vino de un paquete de un CERO en marcha (fuente CLIC = respaldo por espera)
SELECT N'ProduccionTramos', CONVERT(NVARCHAR(100), t.tramo_id), CONVERT(CHAR(7), DATEADD(HOUR, -5, COALESCE(t.inicio_real, t.inicio_clic, @t0)), 120), CAST(COALESCE(t.inicio_real, t.inicio_clic) AS DATETIME2(3)), 'GUARDA_MINADO_L2',
       LEFT(CONCAT(N'Tramo ', t.tramo_id, N' del lote ', l.codigo, N': inicio_fuente ', ISNULL(t.inicio_fuente, N'VACIO'), N' (se esperaba PAQUETE de un CERO en marcha).'), 400)
FROM dbo.ProduccionTramos t JOIN dbo.ProduccionLotes l ON l.lote_id = t.lote_id WHERE l.linea = 2 AND ISNULL(t.inicio_fuente, '') <> 'PAQUETE';
INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle)   -- piezas del lote distintas de las del plan (500.000, las del nodo de la caja con sensor)
SELECT N'ProduccionLotes', CONVERT(NVARCHAR(100), l.lote_id), CONVERT(CHAR(7), DATEADD(HOUR, -5, p.ini), 120), CAST(l.fin_real AS DATETIME2(3)), 'GUARDA_MINADO_L2',
       LEFT(CONCAT(N'Lote ', l.codigo, N': piezas del nodo en el tramo = ', ISNULL(CONVERT(VARCHAR(20), r.piezas_prom), N'NULL'), N' vs plan ', p.pz, N'.'), 400)
FROM dbo.ProduccionLotes l JOIN #plan p ON p.ini = l.inicio_prog AND p.fin = l.fin_prog
CROSS APPLY (SELECT TOP (1) t.tramo_id FROM dbo.ProduccionTramos t WHERE t.lote_id = l.lote_id ORDER BY t.numero) tt
OUTER APPLY dbo.fn_vx_produccion_tramo_resumen(tt.tramo_id) r
WHERE l.linea = 2 AND (r.piezas_prom IS NULL OR r.piezas_prom <> p.pz);
INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle)   -- lote DETENIDO o CANCELADO de L2 (el plan fijo no los tiene)
SELECT N'ProduccionLotes', CONVERT(NVARCHAR(100), l.lote_id), CONVERT(CHAR(7), DATEADD(HOUR, -5, COALESCE(l.inicio_prog, @t0)), 120), CAST(l.inicio_prog AS DATETIME2(3)), 'GUARDA_MINADO_L2',
       LEFT(CONCAT(N'Lote ', l.codigo, N' en estado ', l.estado, N': el plan fijo de L2 no tiene lotes DETENIDO ni CANCELADO.'), 400)
FROM dbo.ProduccionLotes l WHERE l.linea = 2 AND l.estado IN ('DETENIDO', 'CANCELADO');
INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle)   -- tramo: hora vacia
SELECT N'ProduccionTramos', CONVERT(NVARCHAR(100), t.tramo_id), CONVERT(CHAR(7), DATEADD(HOUR, -5, COALESCE(t.inicio_real, t.inicio_clic, @t0)), 120), CAST(COALESCE(t.inicio_real, t.inicio_clic) AS DATETIME2(3)), 'FECHA_NULA',
       LEFT(CONCAT(N'Tramo ', t.tramo_id, N' del lote ', l.codigo, N': vacio ', CASE WHEN t.inicio_real IS NULL THEN N'inicio_real ' ELSE N'' END, CASE WHEN t.fin_real IS NULL THEN N'fin_real ' ELSE N'' END,
                   CASE WHEN t.inicio_clic IS NULL THEN N'inicio_clic ' ELSE N'' END, CASE WHEN t.cierre_clic IS NULL THEN N'cierre_clic' ELSE N'' END), 400)
FROM dbo.ProduccionTramos t JOIN dbo.ProduccionLotes l ON l.lote_id = t.lote_id
WHERE l.linea = 2 AND (t.inicio_real IS NULL OR t.fin_real IS NULL OR t.inicio_clic IS NULL OR t.cierre_clic IS NULL);
INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle)   -- tramo: inicio real anterior al clic (el primer paquete no puede llegar antes del clic)
SELECT N'ProduccionTramos', CONVERT(NVARCHAR(100), t.tramo_id), CONVERT(CHAR(7), DATEADD(HOUR, -5, t.inicio_real), 120), CAST(t.inicio_real AS DATETIME2(3)), 'TRAMO_FECHAS_INVERTIDAS',
       LEFT(CONCAT(N'Tramo ', t.tramo_id, N' del lote ', l.codigo, N': inicio_real ', CONVERT(VARCHAR(19), t.inicio_real, 120), N' UTC anterior al clic ', CONVERT(VARCHAR(19), t.inicio_clic, 120), N' UTC.'), 400)
FROM dbo.ProduccionTramos t JOIN dbo.ProduccionLotes l ON l.lote_id = t.lote_id
WHERE l.linea = 2 AND t.inicio_real IS NOT NULL AND t.inicio_clic IS NOT NULL AND t.inicio_real < t.inicio_clic;
INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle)   -- tramo: hora fuera de la ventana jul-ago
SELECT N'ProduccionTramos', CONVERT(NVARCHAR(100), t.tramo_id), CONVERT(CHAR(7), DATEADD(HOUR, -5, COALESCE(t.inicio_real, t.inicio_clic, @t0)), 120), CAST(COALESCE(t.inicio_real, t.inicio_clic) AS DATETIME2(3)), 'FECHA_FUERA_MES',
       LEFT(CONCAT(N'Tramo ', t.tramo_id, N' del lote ', l.codigo, N': hora fuera de ', CONVERT(VARCHAR(19), @t0, 120), N'..', CONVERT(VARCHAR(19), @t1, 120), N' UTC (inicio_real ', ISNULL(CONVERT(VARCHAR(19), t.inicio_real, 120), N'-'),
                   N', fin_real ', ISNULL(CONVERT(VARCHAR(19), t.fin_real, 120), N'-'), N', cierre_clic ', ISNULL(CONVERT(VARCHAR(19), t.cierre_clic, 120), N'-'), N', sellado_en ', ISNULL(CONVERT(VARCHAR(19), t.sellado_en, 120), N'-'), N').'), 400)
FROM dbo.ProduccionTramos t JOIN dbo.ProduccionLotes l ON l.lote_id = t.lote_id
WHERE l.linea = 2 AND (t.inicio_real < @t0 OR t.fin_real > @t1 OR t.cierre_clic > @t1 OR t.sellado_en > @t1);
INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle)   -- cierre del lote
SELECT N'ProduccionLoteCierre', CONVERT(NVARCHAR(100), CONCAT_WS(N'|', c.lote_id, c.[version])), CONVERT(CHAR(7), DATEADD(HOUR, -5, COALESCE(c.cerrado_en, @t0)), 120), CAST(c.cerrado_en AS DATETIME2(3)),
       CASE WHEN c.cerrado_en IS NULL THEN 'FECHA_NULA' ELSE 'FECHA_FUERA_MES' END, LEFT(CONCAT(N'Cierre del lote ', l.codigo, N': cerrado_en ', ISNULL(CONVERT(VARCHAR(19), c.cerrado_en, 120), N'VACIO'), N' UTC (ventana hasta ', CONVERT(VARCHAR(19), @t1, 120), N').'), 400)
FROM dbo.ProduccionLoteCierre c JOIN dbo.ProduccionLotes l ON l.lote_id = c.lote_id WHERE l.linea = 2 AND (c.cerrado_en IS NULL OR c.cerrado_en > @t1);
INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle)   -- cambios de fecha del lote
SELECT N'ProduccionLoteFechas', CONVERT(NVARCHAR(100), f.fecha_id), CONVERT(CHAR(7), DATEADD(HOUR, -5, COALESCE(f.cambiado_en, @t0)), 120), CAST(f.cambiado_en AS DATETIME2(3)),
       CASE WHEN f.cambiado_en IS NULL THEN 'FECHA_NULA' ELSE 'FECHA_FUERA_MES' END, LEFT(CONCAT(N'Cambio de fecha del lote ', l.codigo, N': cambiado_en ', ISNULL(CONVERT(VARCHAR(19), f.cambiado_en, 120), N'VACIO'), N' UTC (ventana hasta ', CONVERT(VARCHAR(19), @t1, 120), N').'), 400)
FROM dbo.ProduccionLoteFechas f JOIN dbo.ProduccionLotes l ON l.lote_id = f.lote_id WHERE l.linea = 2 AND (f.cambiado_en IS NULL OR f.cambiado_en > @t1);
COMMIT;
--#INCLUDE errores_fin.inc.sql
PRINT '# produccion lista (arranque = primer paquete de la sonda; las comprobaciones fallidas, si hubo, quedaron en MinadoError)';
