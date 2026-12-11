-- 10_programa.sql (minado L3/L5/L6 jul): carga de los 3 lotes con el procedimiento normal (productos y formatos nuevos los crea la carga), capacidad por linea y formato, y precios por m2.
-- MODO = completa (COMMIT) o cuenta (cuenta y ROLLBACK). Una transaccion. Si julio ya tiene programa CONFIRMADO agrega los lotes con sp_vx_programa_modificar @agregar (requiere 52_aplicar_programa_modificar.sh).
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @modo VARCHAR(10) = '$(MODO)';
DECLARE @seed INT = 20260701;
--#INCLUDE plan.inc.sql
DECLARE @dp UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'director.produccion1'), @adm UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin');
IF @dp IS NULL OR @adm IS NULL THROW 50404, N'Falta director.produccion1 o admin.', 1;
IF (SELECT COUNT(*) FROM dbo.Lineas WHERE numero IN (3, 5, 6)) <> 3 THROW 50404, N'Faltan lineas.', 1;
IF EXISTS (SELECT 1 FROM dbo.ProduccionLotes WHERE linea IN (3, 5, 6) AND inicio_prog >= @t0 AND inicio_prog < @t1) THROW 50005, N'Ya hay lotes de L3/L5/L6 en julio.', 1;
BEGIN TRAN;
DECLARE @filas NVARCHAR(MAX) = (SELECT ROW_NUMBER() OVER (ORDER BY p.linea) AS fila, p.producto AS producto, p.formato AS formato, CAST(p.linea AS NVARCHAR(2)) AS linea,
        FORMAT(DATEADD(HOUR, -5, p.ini), 'dd/MM/yyyy HH:mm') AS inicio, FORMAT(DATEADD(HOUR, -5, p.fin), 'dd/MM/yyyy HH:mm') AS fin,
        CAST(CAST(p.m2 AS INT) AS NVARCHAR(20)) AS m2, CAST(CAST(ROUND(p.m2 * 0.95, 0) AS INT) AS NVARCHAR(20)) AS m2_necesidad, CAST(CAST(p.m2 - ROUND(p.m2 * 0.95, 0) AS INT) AS NVARCHAR(20)) AS m2_stock, N'10' AS umbral_pct
    FROM #plan p ORDER BY p.linea FOR JSON PATH);
DECLARE @prog INT = (SELECT programa_id FROM dbo.ProgramasMensuales WHERE mes = '2026-07-01' AND estado = 'CONFIRMADO');
IF @prog IS NULL
    EXEC dbo.sp_vx_produccion_programa_cargar @actor_id = @dp, @filas = @filas, @confirmar = 1, @mes = '2026-07-01', @fecha_lanzamiento = '2026-06-26',
         @turnos_dia = 3, @horas_turno = 8, @rendimiento_pct = 85.00, @instante = '2026-06-26T17:00:00';
ELSE
BEGIN   -- julio ya tiene programa confirmado: se AGREGAN los 3 lotes con sp_vx_programa_modificar @agregar (52_aplicar_programa_modificar.sh); los lotes existentes no se tocan
    IF NOT EXISTS (SELECT 1 FROM sys.parameters WHERE object_id = OBJECT_ID('dbo.sp_vx_programa_modificar') AND name = '@agregar')
        THROW 50409, N'Falta aplicar 52_aplicar_programa_modificar.sh (sp_vx_programa_modificar sin @agregar).', 1;
    DECLARE @agr NVARCHAR(MAX) = (SELECT p.producto AS producto, p.formato AS formato, CAST(p.linea AS NVARCHAR(2)) AS linea, CONVERT(VARCHAR(19), p.ini, 126) AS inicio, CONVERT(VARCHAR(19), p.fin, 126) AS fin,
            CAST(CAST(p.m2 AS INT) AS NVARCHAR(20)) AS m2_programados, CAST(CAST(ROUND(p.m2 * 0.95, 0) AS INT) AS NVARCHAR(20)) AS m2_necesidad, CAST(CAST(p.m2 - ROUND(p.m2 * 0.95, 0) AS INT) AS NVARCHAR(20)) AS m2_stock, N'10' AS umbral_pct
        FROM #plan p ORDER BY p.linea FOR JSON PATH);
    EXEC dbo.sp_vx_programa_modificar @actor_id = @dp, @programa_id = @prog, @motivo = N'Minado L3, L5 y L6 de julio: lotes agregados al programa confirmado', @agregar = @agr, @instante = '2026-06-26T17:00:00';
END
IF (SELECT COUNT(*) FROM dbo.ProduccionLotes l JOIN #plan p ON p.linea = l.linea AND p.ini = l.inicio_prog AND p.fin = l.fin_prog WHERE l.estado = 'PROGRAMADO') <> 3 THROW 50006, N'La carga no dejo los 3 lotes PROGRAMADO con las horas del plan.', 1;
-- Capacidad (pz/min) tal que duracion = m2 x 1,10 / (cap x area x 60 x 0,85) cuadre con las horas del plan (misma formula que L2)
DECLARE @lin INT, @lid UNIQUEIDENTIFIER, @fmt NVARCHAR(10), @cap DECIMAL(7, 2);
DECLARE cc CURSOR LOCAL FAST_FORWARD FOR SELECT p.linea, p.formato, CAST(ROUND(p.m2 * 1.10 / (DATEDIFF(MINUTE, p.ini, p.fin) / 60.0 * p.area * 60 * 0.85), 2) AS DECIMAL(7, 2)) FROM #plan p ORDER BY p.linea;
OPEN cc; FETCH cc INTO @lin, @fmt, @cap;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @lid = (SELECT linea_id FROM dbo.Lineas WHERE numero = @lin);
    -- [Opus 11/12] Si ya hay capacidad vigente desde el 01/07 o despues, el procedimiento la rechaza (50409): se conserva la existente y se avisa
    IF EXISTS (SELECT 1 FROM dbo.CapacidadLineaFormato c JOIN dbo.ProduccionFormatos f ON f.formato_id = c.formato_id
               WHERE c.linea_id = @lid AND c.vigente_hasta IS NULL AND c.vigente_desde >= '2026-07-01'
                 AND CAST(f.ancho_cm AS NVARCHAR(5)) + N'x' + CAST(f.largo_cm AS NVARCHAR(5)) = REPLACE(@fmt, NCHAR(215), N'x'))
    BEGIN
        PRINT '# AVISO capacidad L' + CAST(@lin AS VARCHAR(2)) + ' ' + @fmt + ': ya hay una vigente desde el 01/07; se conserva (calculada ' + CAST(@cap AS VARCHAR(12)) + ' pz/min, no se guarda)';
        FETCH cc INTO @lin, @fmt, @cap; CONTINUE;
    END
    EXEC dbo.sp_vx_capacidad_linea_formato_guardar @actor_id = @dp, @linea_id = @lid, @piezas_min = @cap, @formato = @fmt, @vigente_desde = '2026-07-01', @instante = '2026-06-20T15:00:00';
    PRINT '# capacidad L' + CAST(@lin AS VARCHAR(2)) + ' ' + @fmt + ' = ' + CAST(@cap AS VARCHAR(12)) + ' pz/min';
    FETCH cc INTO @lin, @fmt, @cap;
END
CLOSE cc; DEALLOCATE cc;
-- Precios por m2 (1.ª y 2.ª) solo si el producto x formato no tiene precio vigente
DECLARE @pid INT, @fid INT, @c VARCHAR(10), @pr DECIMAL(12, 2), @np INT = 0;
DECLARE cpz CURSOR LOCAL FAST_FORWARD FOR SELECT pp.producto_id, pf.formato_id, v.c, v.pr FROM #plan p JOIN dbo.ProduccionProductos pp ON pp.nombre = p.producto JOIN dbo.ProduccionFormatos pf ON pf.ancho_cm = p.ancho AND pf.largo_cm = p.largo
    CROSS APPLY (VALUES ('PRIMERA', p.precio1), ('SEGUNDA', p.precio2)) v (c, pr);
OPEN cpz; FETCH cpz INTO @pid, @fid, @c, @pr;
WHILE @@FETCH_STATUS = 0
BEGIN
    IF NOT EXISTS (SELECT 1 FROM dbo.PreciosProducto x JOIN dbo.CatalogosValores cv ON cv.valor_id = x.calidad_valor_id AND cv.catalogo = 'CALIDAD_PRODUCTO' AND cv.codigo = @c
                   WHERE x.planta_id IS NULL AND x.producto_id = @pid AND x.formato_id = @fid AND x.hasta IS NULL)
    BEGIN
        EXEC dbo.sp_vx_precio_producto_guardar @actor_id = @adm, @calidad = @c, @desde = '2026-07-01', @cop_m2 = @pr, @fuente = N'minado L3 L5 L6 jul: precio estimado, editable en Administracion',
             @producto_id = @pid, @formato_id = @fid, @es_estimado = 1, @motivo = N'Minado L3, L5 y L6 de julio: precio estimado por m2';
        SET @np += 1;
    END
    FETCH cpz INTO @pid, @fid, @c, @pr;
END
CLOSE cpz; DEALLOCATE cpz;
PRINT '# lotes cargados=3, precios nuevos=' + CAST(@np AS VARCHAR(3));
IF @modo = 'cuenta' BEGIN ROLLBACK; PRINT '# modo cuenta: todo deshecho'; END ELSE COMMIT;
