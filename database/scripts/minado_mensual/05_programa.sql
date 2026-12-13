-- 05_programa.sql (minado mensual): carga al programa mensual los lotes del plan que aun no existen (inicio antes del fin del mes minado). Si el mes del inicio tiene programa CONFIRMADO: sp_vx_programa_modificar @agregar (como L3 lote 2);
-- si no lo tiene: sp_vx_produccion_programa_cargar con las mismas filas y @confirmar = 1 (DUDA: forma de @filas sin verificar con una corrida; si falla queda en MinadoError y el minado sigue).
-- Una transaccion por mes de programa. En «cuenta» la deshace el ROLLBACK externo.
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
--#INCLUDE plan.inc.sql
--#INCLUDE errores_ini.inc.sql
DECLARE @dp UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'director.produccion1'), @pl UNIQUEIDENTIFIER = (SELECT TOP (1) planta_id FROM dbo.Lineas ORDER BY numero);
IF @dp IS NULL THROW 50404, N'Falta director.produccion1.', 1;
SELECT l.*, DATEFROMPARTS(YEAR(DATEADD(HOUR, -5, l.ini)), MONTH(DATEADD(HOUR, -5, l.ini)), 1) AS pmes INTO #pend
FROM #lot l WHERE l.ini < @lf AND NOT EXISTS (SELECT 1 FROM dbo.ProduccionLotes x WHERE x.linea = l.linea AND x.inicio_prog = l.ini);
DECLARE @np2 INT, @m DATE, @agr NVARCHAR(MAX), @prog INT, @n INT = 0, @mot NVARCHAR(200), @ins DATETIME2(0);
DECLARE cm CURSOR LOCAL FAST_FORWARD FOR SELECT DISTINCT pmes FROM #pend ORDER BY pmes;
OPEN cm; FETCH cm INTO @m;
WHILE @@FETCH_STATUS = 0
BEGIN
    BEGIN TRY
        BEGIN TRAN;
        SET @agr = (SELECT p.producto AS producto, p.formato AS formato, CAST(p.linea AS NVARCHAR(2)) AS linea, CONVERT(VARCHAR(19), p.ini, 126) AS inicio, CONVERT(VARCHAR(19), p.fin, 126) AS fin,
                           CAST(CAST(p.m2 AS INT) AS NVARCHAR(20)) AS m2_programados, CAST(CAST(ROUND(p.m2 * 0.95, 0) AS INT) AS NVARCHAR(20)) AS m2_necesidad, CAST(CAST(p.m2 - ROUND(p.m2 * 0.95, 0) AS INT) AS NVARCHAR(20)) AS m2_stock, N'10' AS umbral_pct
                    FROM #pend p WHERE p.pmes = @m ORDER BY p.ini FOR JSON PATH);
        SET @prog = (SELECT TOP (1) programa_id FROM dbo.ProgramasMensuales WHERE mes = @m AND estado = 'CONFIRMADO');
        SET @ins = DATEADD(DAY, -4, CAST(@m AS DATETIME2(0)));
        SET @mot = CONCAT(N'Minado mensual: lotes agregados al programa de ', CONVERT(CHAR(7), @m, 120));
        IF @prog IS NOT NULL EXEC dbo.sp_vx_programa_modificar @actor_id = @dp, @programa_id = @prog, @motivo = @mot, @agregar = @agr, @instante = @ins;
        ELSE
        BEGIN
            DECLARE @fil NVARCHAR(MAX) = (SELECT ROW_NUMBER() OVER (ORDER BY p.ini) AS fila, p.producto AS producto, p.formato AS formato, CAST(p.linea AS NVARCHAR(2)) AS linea,
                           CONVERT(VARCHAR(10), DATEADD(HOUR, -5, p.ini), 103) + ' ' + CONVERT(VARCHAR(5), DATEADD(HOUR, -5, p.ini), 108) AS inicio,
                           CONVERT(VARCHAR(10), DATEADD(HOUR, -5, p.fin), 103) + ' ' + CONVERT(VARCHAR(5), DATEADD(HOUR, -5, p.fin), 108) AS fin,
                           CAST(CAST(p.m2 AS INT) AS NVARCHAR(20)) AS m2, CAST(CAST(ROUND(p.m2 * 0.95, 0) AS INT) AS NVARCHAR(20)) AS m2_necesidad, CAST(CAST(p.m2 - ROUND(p.m2 * 0.95, 0) AS INT) AS NVARCHAR(20)) AS m2_stock, N'10' AS umbral_pct
                    FROM #pend p WHERE p.pmes = @m ORDER BY p.ini FOR JSON PATH);
            EXEC dbo.sp_vx_produccion_programa_cargar @actor_id = @dp, @filas = @fil, @confirmar = 1, @planta_id = @pl, @mes = @m, @instante = @ins;
        END
        COMMIT; SET @n += 1;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK;
        PRINT '# ERROR programa ' + CONVERT(CHAR(7), @m, 120) + ': ' + ERROR_MESSAGE();
        INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle) VALUES (N'ProgramasMensuales', CONCAT(N'L', @lin, N'|', CONVERT(CHAR(7), @m, 120)), CONVERT(CHAR(7), @m, 120), CAST(@m AS DATETIME2(3)), 'GUARDA_MINADO_L2', LEFT(CONCAT(N'Programa ', CONVERT(CHAR(7), @m, 120), N' L', @lin, N': ', ERROR_MESSAGE()), 400));
    END CATCH
    FETCH cm INTO @m;
END
CLOSE cm; DEALLOCATE cm;
INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle)   -- lote del plan que no quedo, o con otro codigo
SELECT N'ProduccionLotes', CONCAT(N'L', p.linea, N'|', CONVERT(VARCHAR(19), p.ini, 126)), CONVERT(CHAR(7), DATEADD(HOUR, -5, p.ini), 120), CAST(p.ini AS DATETIME2(3)), 'GUARDA_MINADO_L2',
       LEFT(CONCAT(N'Lote ', p.cod, N' del plan: ', CASE WHEN l.lote_id IS NULL THEN N'no quedo cargado.' ELSE CONCAT(N'quedo con el codigo ', l.codigo, N'.') END), 400)
FROM #pend p LEFT JOIN dbo.ProduccionLotes l ON l.linea = p.linea AND l.inicio_prog = p.ini WHERE l.lote_id IS NULL OR l.codigo <> p.cod;
--#INCLUDE errores_fin.inc.sql
SET @np2 = (SELECT COUNT(*) FROM #pend);
PRINT '# 05 programa: meses cargados=' + CAST(@n AS VARCHAR(3)) + ', lotes pendientes de la linea=' + CAST(@np2 AS VARCHAR(3));
