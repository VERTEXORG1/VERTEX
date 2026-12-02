SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- V016_retencion_pruebas.sql
-- Pruebas de V016 (retencion y espacio) y sus procedimientos.
-- Ejecutar SOLO en VERTEX_PRUEBA (copia de VERTEX_DEMO):
--   bash %USERPROFILE%/.vertex/pruebas/sqlrun.sh database/tests/V016_retencion_pruebas.sql
-- Crea un mes sintetico (2026-01, 2 CEROS, 2 variables, 3 dias) que NO existe en la copia,
-- lo compila y lo purga; al terminar borra todo lo que creo (mediciones, resumen, grafica,
-- compilacion, bitacora y auditoria) y restablece el umbral. No toca los demas meses.
-- Sale con error (51000) si alguna prueba falla.
-- ============================================================

SET NOCOUNT ON;
GO

IF DB_NAME() <> 'VERTEX_PRUEBA'
    RAISERROR (N'Estas pruebas solo se ejecutan en VERTEX_PRUEBA.', 20, 1) WITH LOG;
GO

IF OBJECT_ID('tempdb..#t') IS NOT NULL DROP TABLE #t;
CREATE TABLE #t (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
IF OBJECT_ID('tempdb..#ini') IS NOT NULL DROP TABLE #ini;
SELECT ISNULL((SELECT MAX(ejecucion_id) FROM dbo.EjecucionesMantenimiento), 0) AS ejec,
       ISNULL((SELECT MAX(fecha) FROM dbo.Auditoria), '2000-01-01') AS auditoria,
       (SELECT valor FROM dbo.ConfiguracionSistema WHERE clave = 'retencion_umbral_pct') AS umbral,
       (SELECT COUNT(*) FROM dbo.CompilacionesMensuales WHERE mes = '2026-01-01') AS ene
INTO #ini;
IF OBJECT_ID('tempdb..#ec') IS NOT NULL DROP TABLE #ec;
SELECT equipo_id, pendiente_desde, version, actualizado_en INTO #ec FROM dbo.EstadoCalculo;
IF EXISTS (SELECT 1 FROM #ini WHERE ene > 0) OR EXISTS (SELECT 1 FROM dbo.Mediciones WHERE event_time >= '2026-01-01' AND event_time < '2026-02-01')
    THROW 51000, N'Enero de 2026 ya tiene datos: la prueba necesita ese mes vacio.', 1;
GO

CREATE OR ALTER PROCEDURE #esperar_error @nombre NVARCHAR(200), @sql NVARCHAR(MAX), @num INT
AS
BEGIN
    BEGIN TRY
        EXEC sp_executesql @sql;
        INSERT INTO #t VALUES (@nombre, 0, N'No fallo');
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        INSERT INTO #t VALUES (@nombre, CASE WHEN ERROR_NUMBER() = @num THEN 1 ELSE 0 END, CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
    END CATCH
END
GO
CREATE OR ALTER PROCEDURE #ok @nombre NVARCHAR(200), @cond BIT, @detalle NVARCHAR(500) = NULL
AS INSERT INTO #t VALUES (@nombre, ISNULL(@cond, 0), @detalle);
GO

DECLARE @admin UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin.demo');
DECLARE @consulta UNIQUEIDENTIFIER = (SELECT TOP (1) u.usuario_id FROM dbo.Usuarios u JOIN dbo.UsuarioRoles ur ON ur.usuario_id = u.usuario_id
                                      JOIN dbo.Roles r ON r.rol_id = ur.rol_id WHERE r.codigo = 'CONSULTA');
DECLARE @s NVARCHAR(MAX), @c BIT, @x NVARCHAR(500);

-- 1) Espacio: 1 fila, porcentaje coherente
DECLARE @pct DECIMAL(5, 1), @um INT;
CREATE TABLE #esp (datos_usados_mb DECIMAL(14,1), datos_archivo_mb DECIMAL(14,1), log_usados_mb DECIMAL(14,1), log_archivo_mb DECIMAL(14,1),
                   disco_total_mb DECIMAL(14,1), disco_libre_mb DECIMAL(14,1), reserva_mb DECIMAL(14,1), capacidad_mb DECIMAL(14,1),
                   porcentaje DECIMAL(5,1), limite VARCHAR(12), umbral_pct INT, ultima_compilacion DATE, ultima_purga_utc DATETIME2(3));
INSERT INTO #esp EXEC dbo.sp_vx_espacio_obtener;
SELECT @c = CASE WHEN COUNT(*) = 1 AND MAX(porcentaje) BETWEEN 0 AND 999.9 AND MAX(capacidad_mb) <= 51200
                  AND MAX(limite) IN ('DISCO', 'EXPRESS_50GB') AND MAX(datos_usados_mb) > 0 THEN 1 ELSE 0 END,
       @x = CONCAT(MAX(porcentaje), N' % de ', MAX(capacidad_mb), N' MB, limite ', MAX(limite))
FROM #esp;
EXEC #ok N'Espacio: una fila con porcentaje y limite validos', @c, @x;
DROP TABLE #esp;

-- 2) Umbral
SET @s = N'EXEC dbo.sp_vx_retencion_umbral_guardar 40, ''' + CAST(@admin AS NVARCHAR(36)) + N''', N''Prueba de umbral fuera de rango''';
EXEC #esperar_error N'Umbral 40 fuera de rango', @s, 50400;
SET @s = N'EXEC dbo.sp_vx_retencion_umbral_guardar 96, ''' + CAST(@admin AS NVARCHAR(36)) + N''', N''Prueba de umbral fuera de rango''';
EXEC #esperar_error N'Umbral 96 fuera de rango', @s, 50400;
SET @s = N'EXEC dbo.sp_vx_retencion_umbral_guardar 80, ''' + CAST(@admin AS NVARCHAR(36)) + N''', N''corto''';
EXEC #esperar_error N'Motivo obligatorio', @s, 50400;
SET @s = N'EXEC dbo.sp_vx_retencion_umbral_guardar 80, ''' + CAST(@consulta AS NVARCHAR(36)) + N''', N''Prueba sin permiso de administrador''';
EXEC #esperar_error N'Solo el administrador cambia el umbral', @s, 50403;
EXEC dbo.sp_vx_retencion_umbral_guardar 80, @admin, N'Prueba: umbral recomendado de 80 por ciento';
EXEC dbo.sp_vx_espacio_obtener @porcentaje_out = @pct OUTPUT, @umbral_out = @um OUTPUT, @silencioso = 1;
EXEC #ok N'Umbral 80 guardado', @cond = 0, @detalle = NULL;
UPDATE #t SET ok = CASE WHEN @um = 80 THEN 1 ELSE 0 END, detalle = CONCAT(N'umbral leido: ', @um) WHERE nombre = N'Umbral 80 guardado';
SET @c = CASE WHEN EXISTS (SELECT 1 FROM dbo.Auditoria WHERE accion = 'RETENCION_UMBRAL_CAMBIAR' AND resultado = 'EXITO'
                           AND valor_nuevo LIKE '%80%' AND fecha > (SELECT auditoria FROM #ini) AND origen = 'MANUAL') THEN 1 ELSE 0 END;
EXEC #ok N'Auditoria del umbral (antes y despues)', @c;
EXEC dbo.sp_vx_retencion_umbral_guardar NULL, @admin, N'Prueba: volver a nunca despues de probar';
EXEC dbo.sp_vx_espacio_obtener @porcentaje_out = @pct OUTPUT, @umbral_out = @um OUTPUT, @silencioso = 1;
EXEC #ok N'Umbral nunca (NULL)', @cond = 0;
UPDATE #t SET ok = CASE WHEN @um IS NULL THEN 1 ELSE 0 END WHERE nombre = N'Umbral nunca (NULL)';

-- 3) Mes sintetico: 2026-01, 2 CEROS (CORRIENTE y TEMPERATURA), 3 dias x 24 h x 4 lecturas
DECLARE @e1 UNIQUEIDENTIFIER, @e2 UNIQUEIDENTIFIER;
SELECT @e1 = MIN(equipo_id), @e2 = MAX(equipo_id) FROM (SELECT TOP (2) equipo_id FROM dbo.EquiposCero ORDER BY codigo) q;
DECLARE @vc UNIQUEIDENTIFIER = (SELECT variable_id FROM dbo.Variables WHERE codigo = 'CORRIENTE_MOTOR');
DECLARE @vt UNIQUEIDENTIFIER = (SELECT variable_id FROM dbo.Variables WHERE codigo = 'TEMPERATURA_MOT');
;WITH n AS (SELECT TOP (288) ROW_NUMBER() OVER (ORDER BY (SELECT 1)) - 1 AS i FROM sys.all_objects a CROSS JOIN sys.all_objects b)
INSERT INTO dbo.Mediciones (variable_id, equipo_id, valor, unidad, event_time, provenance)
SELECT v.variable_id, e.equipo_id, CAST(10 + (n.i % 4) AS DECIMAL(18, 6)) + CASE WHEN v.variable_id = @vt THEN 50 ELSE 0 END,
       v.unidad, DATEADD(MINUTE, n.i * 15, CAST('2026-01-10T00:00:00' AS DATETIME2(3))), 'SIMULADA'
FROM n
CROSS JOIN (SELECT @e1 AS equipo_id UNION ALL SELECT @e2) e
CROSS JOIN (SELECT variable_id, unidad FROM dbo.Variables WHERE variable_id IN (@vc, @vt)) v;
DECLARE @total BIGINT = (SELECT COUNT_BIG(*) FROM dbo.Mediciones WHERE event_time >= '2026-01-01' AND event_time < '2026-02-01');
EXEC #ok N'Datos sinteticos creados (1152 filas)', @cond = 0;
UPDATE #t SET ok = CASE WHEN @total = 1152 THEN 1 ELSE 0 END, detalle = CAST(@total AS NVARCHAR(20)) WHERE nombre LIKE N'Datos sinteticos%';

-- Una medicion con correccion manual (FK a Mediciones): la purga debe conservarla
DECLARE @mid UNIQUEIDENTIFIER = (SELECT TOP (1) medicion_id FROM dbo.Mediciones WHERE event_time >= '2026-01-01' AND event_time < '2026-02-01' ORDER BY event_time);
INSERT INTO dbo.MedicionesModificacion (medicion_id, valor_anterior, valor_nuevo, usuario_id, fecha_mod, motivo, flag)
VALUES (@mid, 10, 11, @admin, SYSUTCDATETIME(), N'Prueba V016: correccion que la purga debe conservar', 'PRUEBA');

-- 4) Compilacion
SET @s = N'EXEC dbo.sp_vx_compilacion_mensual ''' + CONVERT(CHAR(10), DATEFROMPARTS(YEAR(SYSUTCDATETIME()), MONTH(SYSUTCDATETIME()), 1), 126) + N'''';
EXEC #esperar_error N'No compila el mes en curso', @s, 50400;
SET @s = N'EXEC dbo.sp_vx_compilacion_mensual ''2099-01-01''';
EXEC #esperar_error N'No compila un mes futuro', @s, 50400;
CREATE TABLE #comp (mes DATE, resultado VARCHAR(10), filas_detalle BIGINT, filas_resumen INT, duracion_ms INT, mensaje NVARCHAR(400));
INSERT INTO #comp EXEC dbo.sp_vx_compilacion_mensual @mes = '2026-01-15';
SELECT @c = CASE WHEN mes = '2026-01-01' AND resultado = 'OK' AND filas_detalle = 1152 AND filas_resumen = 288 THEN 1 ELSE 0 END,
       @x = CONCAT(resultado, N' ', filas_detalle, N' -> ', filas_resumen) FROM #comp;
EXEC #ok N'Compila enero: 1152 -> 288 filas por hora', @c, @x;
-- Idempotente
DELETE FROM #comp;
INSERT INTO #comp EXEC dbo.sp_vx_compilacion_mensual @mes = '2026-01-01';
SET @c = CASE WHEN (SELECT filas_resumen FROM #comp) = 288 AND (SELECT COUNT(*) FROM dbo.ResumenMedicionHora WHERE hora >= '2026-01-01' AND hora < '2026-02-01') = 288
              AND (SELECT COUNT(*) FROM dbo.CompilacionesMensuales WHERE mes = '2026-01-01') = 1 THEN 1 ELSE 0 END;
EXEC #ok N'Compilar de nuevo es idempotente', @c;
-- Valores: 4 lecturas por hora con 10,11,12,13 -> min 10, prom 11,5, max 13
SELECT @c = CASE WHEN COUNT(*) = 144 AND MIN(minimo) = 10 AND MAX(maximo) = 13 AND MIN(promedio) = 11.5 AND MAX(promedio) = 11.5 AND MIN(muestras) = 4 THEN 1 ELSE 0 END
FROM dbo.ResumenMedicionHora WHERE variable_id = @vc AND hora >= '2026-01-01' AND hora < '2026-02-01';
EXEC #ok N'Minimo, promedio, maximo y muestras por hora', @c;
SET @c = CASE WHEN (SELECT COUNT(*) FROM dbo.EjecucionesMantenimiento WHERE tipo = 'COMPILAR' AND resultado = 'OK' AND ejecucion_id > (SELECT ejec FROM #ini)) >= 2 THEN 1 ELSE 0 END;
EXEC #ok N'Bitacora de compilaciones', @c;

-- 5) Datos para la grafica (un mes compilado distinto de enero, si lo hay) y grafica
DECLARE @otro DATE = (SELECT TOP (1) mes FROM dbo.CompilacionesMensuales WHERE mes <> '2026-01-01' ORDER BY mes DESC);
IF @otro IS NOT NULL
BEGIN
    -- Devuelve 3 conjuntos de resultados (no se pueden capturar con INSERT EXEC): basta con que no falle
    EXEC dbo.sp_vx_compilacion_datos @otro, 1;
    EXEC #ok N'compilacion_datos linea 1 de un mes compilado (3 conjuntos)', @cond = 1;
END
SET @s = N'EXEC dbo.sp_vx_compilacion_datos ''2026-01-01'', 9';
EXEC #esperar_error N'Linea fuera de 1..6', @s, 50400;
SET @s = N'EXEC dbo.sp_vx_compilacion_datos ''2020-01-01'', 1';
EXEC #esperar_error N'Mes sin compilar', @s, 50404;
EXEC dbo.sp_vx_grafica_guardar '2026-01-01', 1, N'<svg xmlns="http://www.w3.org/2000/svg"><text>uno</text></svg>';
EXEC dbo.sp_vx_grafica_guardar '2026-01-01', 1, N'<svg xmlns="http://www.w3.org/2000/svg"><text>dos</text></svg>';
EXEC dbo.sp_vx_grafica_guardar '2026-01-01', 2, N'<svg xmlns="http://www.w3.org/2000/svg"><text>linea 2</text></svg>';
SET @c = CASE WHEN (SELECT COUNT(*) FROM dbo.GraficasMensuales WHERE mes = '2026-01-01') = 2
               AND (SELECT svg FROM dbo.GraficasMensuales WHERE mes = '2026-01-01' AND linea = 1) LIKE N'%dos%' THEN 1 ELSE 0 END;
EXEC #ok N'Guardar grafica reemplaza la de la misma linea', @c;
CREATE TABLE #lst (mes DATE, estado VARCHAR(10), filas_detalle BIGINT, filas_resumen INT, compilado_utc DATETIME2(3), purgado_utc DATETIME2(3), filas_purgadas BIGINT, graficas INT, lineas_con_grafica VARCHAR(30));
INSERT INTO #lst EXEC dbo.sp_vx_compilaciones_listar;
SET @c = CASE WHEN EXISTS (SELECT 1 FROM #lst WHERE mes = '2026-01-01' AND estado = 'COMPILADO' AND graficas = 2 AND lineas_con_grafica = '1,2') THEN 1 ELSE 0 END;
EXEC #ok N'Listar muestra el mes con sus graficas', @c;
DROP TABLE #lst;
SET @s = N'EXEC dbo.sp_vx_grafica_guardar ''2020-01-01'', 1, N''<svg/>''';
EXEC #esperar_error N'Grafica de un mes sin compilar', @s, 50404;

-- 6) Purga
CREATE TABLE #pur (resultado VARCHAR(10), meses_purgados INT, filas_purgadas BIGINT, porcentaje_antes DECIMAL(5,1), porcentaje_despues DECIMAL(5,1), duracion_ms INT, mensaje NVARCHAR(400));
INSERT INTO #pur EXEC dbo.sp_vx_purga_ejecutar;
SET @c = CASE WHEN (SELECT resultado FROM #pur) = 'OMITIDA' AND (SELECT COUNT(*) FROM dbo.Mediciones WHERE event_time >= '2026-01-01' AND event_time < '2026-02-01') = 1152 THEN 1 ELSE 0 END;
EXEC #ok N'Umbral nunca: la purga se omite y no borra', @c;
SET @s = N'EXEC dbo.sp_vx_purga_ejecutar @lote_filas = 10';
EXEC #esperar_error N'Lote demasiado pequeno', @s, 50400;
-- Llegada tarde: una medicion de enero recibida antes de purgar; se recompila
INSERT INTO dbo.Mediciones (variable_id, equipo_id, valor, unidad, event_time, provenance)
SELECT @vc, @e1, 99, 'A', '2026-01-20T05:30:00', 'SIMULADA';
-- Dos CEROS por variable; el pendiente de estados no debe cambiar por la purga
DECLARE @pend_antes INT = (SELECT COUNT(*) FROM #ec WHERE pendiente_desde IS NOT NULL) + 2; -- + los 2 CEROS marcados por insertar las lecturas de prueba
DELETE FROM #pur;
INSERT INTO #pur EXEC dbo.sp_vx_purga_ejecutar @lote_filas = 1000, @forzar = 1, @max_meses = 1;
SELECT @x = CONCAT(resultado, N', ', filas_purgadas, N' filas, ', mensaje) FROM #pur;
SET @c = CASE WHEN (SELECT resultado FROM #pur) = 'OK' AND (SELECT meses_purgados FROM #pur) = 1 AND (SELECT filas_purgadas FROM #pur) = 1152 THEN 1 ELSE 0 END;
EXEC #ok N'Purga forzada de un mes: 1152 filas (1 conservada por correccion)', @c, @x;
-- Quedan: la medicion con correccion (FK) y nada mas (la de llegada tarde entro en la recompilacion y se borro)
SET @c = CASE WHEN (SELECT estado FROM dbo.CompilacionesMensuales WHERE mes = '2026-01-01') = 'PURGADO'
              AND (SELECT COUNT_BIG(*) FROM dbo.Mediciones WHERE event_time >= '2026-01-01' AND event_time < '2026-02-01') = 1
              AND EXISTS (SELECT 1 FROM dbo.Mediciones WHERE medicion_id = @mid) THEN 1 ELSE 0 END;
EXEC #ok N'Mes PURGADO; solo queda la medicion con correccion manual', @c;
SET @c = CASE WHEN (SELECT COUNT(*) FROM dbo.ResumenMedicionHora WHERE hora >= '2026-01-01' AND hora < '2026-02-01') = 289 THEN 1 ELSE 0 END;
EXEC #ok N'El resumen por hora sigue y incluye la lectura tardia (289)', @c;
SET @c = CASE WHEN (SELECT COUNT(*) FROM dbo.EstadoCalculo WHERE pendiente_desde IS NOT NULL) = @pend_antes THEN 1 ELSE 0 END;
EXEC #ok N'La purga no deja CEROS pendientes de recalculo', @c;
SET @c = CASE WHEN EXISTS (SELECT 1 FROM dbo.Auditoria WHERE accion = 'PURGA_MEDICIONES' AND resultado = 'EXITO' AND origen = 'AUTOMATICO' AND fecha > (SELECT auditoria FROM #ini)) THEN 1 ELSE 0 END;
EXEC #ok N'Auditoria de la purga (automatica)', @c;
DELETE FROM #comp;
INSERT INTO #comp EXEC dbo.sp_vx_compilacion_mensual @mes = '2026-01-01';
SET @c = CASE WHEN (SELECT resultado FROM #comp) = 'OMITIDA' AND (SELECT COUNT(*) FROM dbo.ResumenMedicionHora WHERE hora >= '2026-01-01' AND hora < '2026-02-01') = 289 THEN 1 ELSE 0 END;
EXEC #ok N'Un mes purgado no se recompila', @c;
DELETE FROM #pur;
INSERT INTO #pur EXEC dbo.sp_vx_purga_ejecutar @forzar = 1, @max_meses = 0;
EXEC #ok N'Tope de 0 meses: no purga nada', @cond = 0;
UPDATE #t SET ok = CASE WHEN (SELECT meses_purgados FROM #pur) = 0 THEN 1 ELSE 0 END WHERE nombre LIKE N'Tope de 0%';
DROP TABLE #comp; DROP TABLE #pur;
GO

-- 7) Limpieza: deja todo como estaba
DELETE FROM dbo.MedicionesModificacion WHERE motivo LIKE N'Prueba V016:%';
DELETE FROM dbo.Mediciones WHERE event_time >= '2026-01-01' AND event_time < '2026-02-01' AND provenance = 'SIMULADA';
DELETE FROM dbo.ResumenMedicionHora WHERE hora >= '2026-01-01' AND hora < '2026-02-01';
DELETE FROM dbo.GraficasMensuales WHERE mes = '2026-01-01';
DELETE FROM dbo.CompilacionesMensuales WHERE mes = '2026-01-01';
DELETE FROM dbo.EjecucionesMantenimiento WHERE ejecucion_id > (SELECT ejec FROM #ini);
DELETE FROM dbo.Auditoria WHERE fecha > (SELECT auditoria FROM #ini) AND accion IN ('RETENCION_UMBRAL_CAMBIAR', 'PURGA_MEDICIONES', 'COMPILACION_MENSUAL');
UPDATE dbo.ConfiguracionSistema SET valor = (SELECT umbral FROM #ini) WHERE clave = 'retencion_umbral_pct';
-- Los triggers de estados marcaron CEROS pendientes: se restablece lo que habia
UPDATE c SET pendiente_desde = s.pendiente_desde, version = s.version FROM dbo.EstadoCalculo c JOIN #ec s ON s.equipo_id = c.equipo_id;
GO

-- Resultado
SELECT CASE WHEN ok = 1 THEN 'OK   ' ELSE 'FALLA' END AS resultado, nombre, detalle FROM #t ORDER BY (SELECT 1);
DECLARE @malas INT = (SELECT COUNT(*) FROM #t WHERE ok = 0);
DECLARE @msg NVARCHAR(200) = CONCAT(N'V016: ', (SELECT COUNT(*) FROM #t) - @malas, N' de ', (SELECT COUNT(*) FROM #t), N' pruebas correctas.');
PRINT @msg;
IF @malas > 0 THROW 51000, N'Fallo alguna prueba de V016.', 1;
GO
