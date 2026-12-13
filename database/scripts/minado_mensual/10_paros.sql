-- 10_paros.sql (minado mensual): paros de LINEA conectados de la linea en el rango minado: (a) parada de cambio (CAMBIO_REFERENCIA / CAMBIO_FORMATO) de cada lote nuevo y (b) 1-2 paros no programados por lote (30-150 min; FALTA_ESMALTE, FALLA_MECANICA, FALLA_ELECTRICA).
-- sp_vx_paro_registrar (origen MINADO). Idempotente (no repite un paro con la misma linea, causa e inicio/fin). Una transaccion por paro; el error se registra y sigue.
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
--#INCLUDE plan.inc.sql
--#INCLUDE errores_ini.inc.sql
DECLARE @a UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin'), @lid UNIQUEIDENTIFIER = (SELECT linea_id FROM dbo.Lineas WHERE numero = @lin);
IF @a IS NULL OR @lid IS NULL THROW 50001, N'Falta admin o la linea.', 1;
CREATE TABLE #pp (ini DATETIME2(0) NOT NULL, fin DATETIME2(0) NOT NULL, causa VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL, nota NVARCHAR(300) NOT NULL);
INSERT #pp SELECT l.l0, l.ini, CASE WHEN l.cambio = 'REFERENCIA' THEN 'CAMBIO_REFERENCIA' ELSE 'CAMBIO_FORMATO' END,
       CONCAT(N'Cambio de ', LOWER(l.cambio), N' en la linea ', l.linea, N' hacia ', l.producto, N' ', l.formato, N': motores y CEROS encendidos, sin produccion (consumo sin producir).')
FROM #lot l WHERE l.cambio_min > 0 AND l.l0 >= @l0run AND l.l0 < @lf;
INSERT #pp SELECT q.ini, q.fin, q.causa, CONCAT(N'Paro no programado de la linea ', q.linea, N' (lote ', l.cod, N'): conectado, sin produccion.')
FROM #paro q JOIN #lot l ON l.linea = q.linea AND l.seq = q.seq WHERE q.ini >= @l0run AND q.ini < @lf AND q.fin <= @lf;
DECLARE @i DATETIME2(0), @f DATETIME2(0), @cz VARCHAR(30), @nota NVARCHAR(300), @c SMALLINT, @n INT = 0;
DECLARE cp CURSOR LOCAL FAST_FORWARD FOR SELECT ini, fin, causa, nota FROM #pp ORDER BY ini;
OPEN cp; FETCH cp INTO @i, @f, @cz, @nota;
WHILE @@FETCH_STATUS = 0
BEGIN
    BEGIN TRY
        SET @c = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = @cz);
        IF @c IS NULL THROW 50001, N'Falta la causa del paro.', 1;
        IF NOT EXISTS (SELECT 1 FROM dbo.Paros WHERE alcance = 'LINEA' AND linea_id = @lid AND causa_id = @c AND inicio = @i AND fin = @f)
        BEGIN
            BEGIN TRAN;
            EXEC dbo.sp_vx_paro_registrar @actor_id = @a, @alcance = 'LINEA', @inicio = @i, @fin = @f, @linea_id = @lid, @conectado = 1, @detiene_linea = 1, @causa_id = @c, @nota = @nota, @origen = 'MINADO', @instante = @f;
            COMMIT; SET @n += 1;
        END
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK;
        PRINT '# ERROR paro ' + @cz + ' ' + CONVERT(VARCHAR(19), @i, 126) + ': ' + ERROR_MESSAGE();
        INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle) VALUES (N'Paros', CONCAT(N'L', @lin, N'|', @cz, N'|', CONVERT(VARCHAR(19), @i, 126)), CONVERT(CHAR(7), DATEADD(HOUR, -5, @i), 120), CAST(@i AS DATETIME2(3)), 'GUARDA_MINADO_L2', LEFT(CONCAT(N'Paro ', @cz, N': ', ERROR_MESSAGE()), 400));
    END CATCH
    FETCH cp INTO @i, @f, @cz, @nota;
END
CLOSE cp; DEALLOCATE cp;
--#INCLUDE errores_fin.inc.sql
PRINT '# 10 paros de linea registrados: ' + CAST(@n AS VARCHAR(4)) + ' (cambios + no programados)';
