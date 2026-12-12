-- 35_globales.sql (OPCIONAL: corre.sh solo lo llama con GLOBALES=SI): detector de cambios de estado con FOTO de CambiosEstado. El detector (sp_vx_cambios_estado_detectar) revisa todas las lineas con fecha atras y puede cerrar/crear avisos ajenos.
-- Foto antes; detector hasta el fin del rango; despues se BORRAN los avisos nuevos y se DEVUELVEN a su valor de la foto los modificados, salvo los de las tomas del alcance. Modo demo obligatorio (el disparador impide borrar fuera de el).
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
--#INCLUDE plan.inc.sql
IF NOT EXISTS (SELECT 1 FROM #mt) BEGIN PRINT '# 35 sin tramos en el alcance'; RETURN; END
IF dbo.fn_vx_modo_demo() <> 1 THROW 50013, N'Modo demo apagado: no se puede devolver CambiosEstado.', 1;
DROP TABLE IF EXISTS #foto;
SELECT * INTO #foto FROM dbo.CambiosEstado;
DECLARE @hh DATETIME2(3) = (SELECT MAX(h) FROM #mt);
EXEC dbo.sp_vx_cambios_estado_detectar @hasta = @hh;
DECLARE @nuevos INT, @cols NVARCHAR(MAX), @sql NVARCHAR(MAX), @mod INT;
DELETE ce FROM dbo.CambiosEstado ce WHERE NOT EXISTS (SELECT 1 FROM #foto f WHERE f.cambio_id = ce.cambio_id) AND (ce.toma_id IS NULL OR ce.toma_id NOT IN (SELECT toma_id FROM #mt));
SET @nuevos = @@ROWCOUNT;
SELECT @cols = STRING_AGG(CAST(CONCAT('c.', QUOTENAME(x.name), ' = f.', QUOTENAME(x.name)) AS NVARCHAR(MAX)), ', ') FROM sys.columns x WHERE x.object_id = OBJECT_ID('dbo.CambiosEstado') AND x.name <> 'cambio_id' AND x.is_computed = 0 AND x.is_identity = 0 AND TYPE_NAME(x.system_type_id) <> 'timestamp';
SET @sql = N'UPDATE c SET ' + @cols + N' FROM dbo.CambiosEstado c JOIN #foto f ON f.cambio_id = c.cambio_id WHERE (c.toma_id IS NULL OR c.toma_id NOT IN (SELECT toma_id FROM #mt)) AND NOT EXISTS (SELECT f.* INTERSECT SELECT c.*); SET @m = @@ROWCOUNT;';
EXEC sp_executesql @sql, N'@m INT OUTPUT', @m = @mod OUTPUT;
PRINT '# 35 CambiosEstado ajenos: nuevos borrados=' + CAST(@nuevos AS VARCHAR(6)) + ', modificados devueltos=' + CAST(@mod AS VARCHAR(6));
