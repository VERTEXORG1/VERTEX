-- 50_produccion.sql (minado mensual): arranque y cierre de los lotes de la linea con las horas EXACTAS del plan. PROGRAMADO -> EN_PROCESO (INICIAR en ini) -> TERMINADO (fin <= fin de los datos de la corrida; el ultimo lote abierto queda EN_PROCESO).
-- Mismos procedimientos que L3 lote 2 (lote_accion, horas_confirmar, lote_cerrar, m2_guardar). m2 censado = digitado 92/6/2 %. Una transaccion por lote; el error se registra y sigue.
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
--#INCLUDE plan.inc.sql
--#INCLUDE errores_ini.inc.sql
DECLARE @a UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'director.produccion1');
IF @a IS NULL THROW 50404, N'Falta el director de produccion.', 1;
DECLARE @sello TABLE (confirmadas INT, sellados INT, ocupado BIT);
DECLARE @seq INT, @ini DATETIME2(3), @fin DATETIME2(3), @m2 DECIMAL(14, 2), @p1 DECIMAL(5, 4), @p2 DECIMAL(5, 4), @lid INT, @est VARCHAR(20), @ci DATETIME2(3), @ahora DATETIME2(3), @tid INT, @prim DECIMAL(12, 2), @seg DECIMAL(12, 2), @rot DECIMAL(12, 2), @n INT = 0, @cod VARCHAR(20);
DECLARE cl CURSOR LOCAL FAST_FORWARD FOR SELECT seq, ini, fin, m2, pct1, pct2, cod FROM #lot WHERE ini < @lf ORDER BY ini;
OPEN cl; FETCH cl INTO @seq, @ini, @fin, @m2, @p1, @p2, @cod;
WHILE @@FETCH_STATUS = 0
BEGIN
    BEGIN TRY
        SET @lid = NULL; SET @est = NULL;
        SELECT @lid = l.lote_id, @est = l.estado FROM dbo.ProduccionLotes l WHERE l.linea = @lin AND l.inicio_prog = @ini;
        IF @lid IS NULL THROW 50404, N'No se encontro el lote del plan en la base (corre antes la etapa 05).', 1;
        IF @est = 'PROGRAMADO'
        BEGIN
            BEGIN TRAN;
            EXEC dbo.sp_vx_produccion_lote_accion @actor_id = @a, @lote_id = @lid, @accion = 'INICIAR', @nota = N'Inicio del lote segun el plan (minado mensual).', @instante = @ini;
            SET @ci = DATEADD(MINUTE, 20, @ini); DELETE @sello; INSERT @sello EXEC dbo.sp_vx_produccion_horas_confirmar @instante = @ci;
            COMMIT; SET @est = 'EN_PROCESO';
        END
        IF @est = 'EN_PROCESO' AND @fin <= @lf
        BEGIN
            BEGIN TRAN;
            SET @prim = ROUND(@m2 * @p1, 2); SET @seg = ROUND(@m2 * @p2, 2); SET @rot = ROUND(@m2 - @prim - @seg, 2); SET @ahora = DATEADD(MINUTE, 5, @fin);
            EXEC dbo.sp_vx_produccion_lote_cerrar @actor_id = @a, @lote_id = @lid, @m2_censado_primera = @prim, @m2_censado_segunda = @seg, @m2_censado_rotura = @rot, @m2_censado_tercera = NULL,
                 @nota = N'Cierre del lote con m2 censados (minado mensual).', @m2_digitado_primera = @prim, @m2_digitado_segunda = @seg, @m2_digitado_rotura = @rot, @m2_digitado_tercera = NULL, @instante = @ahora, @fin_real = @fin;
            SET @tid = NULL; SELECT TOP (1) @tid = tramo_id FROM dbo.ProduccionTramos WHERE lote_id = @lid ORDER BY numero DESC;
            IF @tid IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.ProduccionTramoM2 WHERE tramo_id = @tid)
                EXEC dbo.sp_vx_produccion_m2_guardar @actor_id = @a, @tramo_id = @tid, @m2_primera = @prim, @m2_segunda = @seg, @m2_rotura = @rot, @nota = N'm2 del tramo al cerrar el lote (minado mensual).', @m2_tercera = NULL;
            SET @ci = DATEADD(MINUTE, 20, @ahora); DELETE @sello; INSERT @sello EXEC dbo.sp_vx_produccion_horas_confirmar @instante = @ci;
            COMMIT;
        END
        SET @n += 1;
        PRINT '# lote ' + @cod + ' L' + CAST(@lin AS VARCHAR(2)) + ' ' + CONVERT(VARCHAR(16), @ini, 126) + ' -> ' + CONVERT(VARCHAR(16), @fin, 126) + ' (UTC) procesado';
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK;
        PRINT '# ERROR lote ' + @cod + ': ' + ERROR_MESSAGE();
        INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle) VALUES (N'ProduccionLotes', CONCAT(N'L', @lin, N'|', CONVERT(VARCHAR(19), @ini, 126)), CONVERT(CHAR(7), DATEADD(HOUR, -5, @ini), 120), @ini, 'LOTE_SIN_CIERRE', LEFT(CONCAT(N'Lote ', @cod, N': ', ERROR_MESSAGE()), 400));
    END CATCH
    FETCH cl INTO @seq, @ini, @fin, @m2, @p1, @p2, @cod;
END
CLOSE cl; DEALLOCATE cl;
INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle)   -- lote que debia cerrar y no cerro
SELECT N'ProduccionLotes', CONVERT(NVARCHAR(100), l.lote_id), CONVERT(CHAR(7), DATEADD(HOUR, -5, p.ini), 120), CAST(p.ini AS DATETIME2(3)), 'LOTE_SIN_CIERRE', LEFT(CONCAT(N'Lote ', l.codigo, N': estado ', l.estado, N' (se esperaba TERMINADO el ', CONVERT(VARCHAR(19), p.fin, 120), N' UTC).'), 400)
FROM #lot p JOIN dbo.ProduccionLotes l ON l.linea = p.linea AND l.inicio_prog = p.ini WHERE p.fin <= @lf AND l.estado <> 'TERMINADO';
INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle)   -- inicio/fin real distintos del plan (inicio = primer paquete)
SELECT N'ProduccionLotes', CONVERT(NVARCHAR(100), l.lote_id), CONVERT(CHAR(7), DATEADD(HOUR, -5, p.ini), 120), CAST(COALESCE(l.inicio_real, p.ini) AS DATETIME2(3)), 'GUARDA_MINADO_L2',
       LEFT(CONCAT(N'Lote ', l.codigo, N': inicio_real ', ISNULL(CONVERT(VARCHAR(19), l.inicio_real, 120), N'VACIO'), N' vs primer paquete ', ISNULL(CONVERT(VARCHAR(19), f.inicio_real, 120), N'VACIO'), N'; fin_real ', ISNULL(CONVERT(VARCHAR(19), l.fin_real, 120), N'VACIO'), N' vs plan ', CONVERT(VARCHAR(19), p.fin, 120), N' UTC.'), 400)
FROM #lot p JOIN dbo.ProduccionLotes l ON l.linea = p.linea AND l.inicio_prog = p.ini OUTER APPLY (SELECT TOP (1) t.inicio_real FROM dbo.ProduccionTramos t WHERE t.lote_id = l.lote_id ORDER BY t.numero) f
WHERE p.fin <= @lf AND l.estado = 'TERMINADO' AND (l.inicio_real IS NULL OR f.inicio_real IS NULL OR l.inicio_real <> f.inicio_real OR l.fin_real IS NULL OR l.fin_real <> p.fin);
INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle)   -- horas vacias del tramo
SELECT N'ProduccionTramos', CONVERT(NVARCHAR(100), t.tramo_id), CONVERT(CHAR(7), DATEADD(HOUR, -5, COALESCE(t.inicio_real, t.inicio_clic, @t0)), 120), CAST(COALESCE(t.inicio_real, t.inicio_clic) AS DATETIME2(3)), 'FECHA_NULA', LEFT(CONCAT(N'Tramo ', t.tramo_id, N' del lote ', l.codigo, N': hora vacia.'), 400)
FROM dbo.ProduccionTramos t JOIN dbo.ProduccionLotes l ON l.lote_id = t.lote_id JOIN #lot p ON p.linea = l.linea AND p.ini = l.inicio_prog WHERE t.inicio_real IS NULL OR t.inicio_clic IS NULL OR (l.estado = 'TERMINADO' AND (t.fin_real IS NULL OR t.cierre_clic IS NULL));
--#INCLUDE errores_fin.inc.sql
PRINT '# 50 produccion lista: lotes procesados=' + CAST(@n AS VARCHAR(3));
