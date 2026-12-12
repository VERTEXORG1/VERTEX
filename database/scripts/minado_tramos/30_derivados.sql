-- 30_derivados.sql (minado de tramos): estados de CADA MT con el procedimiento normal sp_vx_estados_recalcular (por equipo: no toca otros equipos). Un fallo de un MT se informa y NO detiene a los demas.
-- No se llaman los derivados GLOBALES (detector de cambios de estado, paros, interrupciones, resolver_mes, corte_mes): recorren todas las lineas. Si hacen falta, etapa 35 (GLOBALES=SI) con foto y devolucion de CambiosEstado.
SET NOCOUNT ON; SET XACT_ABORT OFF;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
--#INCLUDE plan.inc.sql
IF NOT EXISTS (SELECT 1 FROM #mt) BEGIN PRINT '# 30 sin tramos en el alcance'; RETURN; END
DECLARE @e UNIQUEIDENTIFIER, @c VARCHAR(30), @d DATETIME2(0), @ok INT = 0, @mal INT = 0;
DECLARE cm CURSOR LOCAL FAST_FORWARD FOR SELECT equipo_id, cod, d FROM #mt ORDER BY cod;
OPEN cm; FETCH cm INTO @e, @c, @d;
WHILE @@FETCH_STATUS = 0
BEGIN
    BEGIN TRY
        EXEC dbo.sp_vx_estados_recalcular @equipo_id = @e, @desde_cambio = @d; SET @ok += 1;
    END TRY
    BEGIN CATCH
        SET @mal += 1; PRINT '# 30 AVISO ' + @c + ': ' + LEFT(ERROR_MESSAGE(), 200);
    END CATCH
    FETCH cm INTO @e, @c, @d;
END
CLOSE cm; DEALLOCATE cm;
PRINT '# 30 estados recalculados: ' + CAST(@ok AS VARCHAR(5)) + ' MT ok, ' + CAST(@mal AS VARCHAR(5)) + ' con aviso';
