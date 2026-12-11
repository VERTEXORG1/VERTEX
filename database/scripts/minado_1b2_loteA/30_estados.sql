-- 30_estados.sql (minado 1b2, lote A): estados de los 10 CEROS de L2 con el procedimiento normal sp_vx_estados_recalcular (@completo = 1: EstadoRegistros, EstadoCiclos, EstadoTramos, EstadoCalculo)
-- y relevos con el detector incremental sp_vx_cambios_estado_detectar (hasta el cierre del lote). Va DESPUES de la etapa 20 (las posturas y traslados entran en el algoritmo). Re-ejecutable.
SET NOCOUNT ON; SET XACT_ABORT OFF;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
--#INCLUDE errores_ini.inc.sql
DECLARE @mes CHAR(7) = '2026-07', @A1 DATETIME2(0), @em NVARCHAR(400), @eq UNIQUEIDENTIFIER, @c VARCHAR(30), @n INT = 0;
SELECT @A1 = CAST(fin_real AS DATETIME2(0)) FROM dbo.ProduccionLotes WHERE codigo = 'L2-2607-01' AND estado = 'TERMINADO';
IF @A1 IS NULL THROW 50404, N'No esta el lote A (L2-2607-01 TERMINADO).', 1;
DECLARE ce CURSOR LOCAL FAST_FORWARD FOR
    SELECT e.codigo, e.equipo_id FROM dbo.Equipos e WHERE e.codigo IN ('CERO-060', 'CERO-010', 'CERO-053', 'CERO-033', 'CERO-056', 'CERO-058', 'CERO-039', 'CERO-029', 'CERO-069', 'CERO-021') ORDER BY e.codigo;
OPEN ce; FETCH ce INTO @c, @eq;
WHILE @@FETCH_STATUS = 0
BEGIN
    BEGIN TRY
        EXEC dbo.sp_vx_estados_recalcular @equipo_id = @eq, @completo = 1;
        SET @n += 1;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        SET @em = LEFT(CONCAT(N'sp_vx_estados_recalcular: ', ERROR_MESSAGE()), 400);
        INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle) VALUES (N'EstadoCalculo', @c, @mes, @A1, 'SIEMBRA_1B2_LOTE_A', @em);
    END CATCH
    FETCH ce INTO @c, @eq;
END
CLOSE ce; DEALLOCATE ce;
PRINT '# CEROS con estados recalculados ahora=' + CAST(@n AS VARCHAR(9));
DECLARE @hasta DATETIME2(3) = DATEADD(MINUTE, 5, @A1);
BEGIN TRY
    EXEC dbo.sp_vx_cambios_estado_detectar @completo = 0, @hasta = @hasta;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle) VALUES (N'CambiosEstado', N'detectar', @mes, @A1, 'SIEMBRA_1B2_LOTE_A', LEFT(CONCAT(N'sp_vx_cambios_estado_detectar: ', ERROR_MESSAGE()), 400));
END CATCH
--#INCLUDE errores_fin.inc.sql
