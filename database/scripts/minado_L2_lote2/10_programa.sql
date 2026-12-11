-- 10_programa.sql (minado L2 lote 2): agrega el lote L2-2607-02 (Cervino blanco 30x60, 127.500 m2) al programa CONFIRMADO de julio (programa_id 25) con sp_vx_programa_modificar @agregar, y da de alta la capacidad de la linea en ese formato
-- (copiada de la de la linea @lin_cap_ref = L3, 30x60) si no existe. Precios: Cervino 30x60 ya los tiene (L3). Una transaccion; dentro de «cuenta» la deshace el ROLLBACK externo.
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
--#INCLUDE plan.inc.sql
DECLARE @dp UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'director.produccion1'), @prog INT = (SELECT programa_id FROM dbo.ProgramasMensuales WHERE mes = '2026-07-01' AND estado = 'CONFIRMADO');
IF @dp IS NULL THROW 50404, N'Falta director.produccion1.', 1;
IF @prog IS NULL THROW 50404, N'Julio no tiene programa CONFIRMADO.', 1;
IF NOT EXISTS (SELECT 1 FROM sys.parameters WHERE object_id = OBJECT_ID('dbo.sp_vx_programa_modificar') AND name = '@agregar') THROW 50409, N'Falta aplicar 52_aplicar_programa_modificar.sh (sp_vx_programa_modificar sin @agregar).', 1;
IF EXISTS (SELECT 1 FROM dbo.ProduccionLotes l JOIN #plan p ON p.linea = l.linea AND p.ini = l.inicio_prog) THROW 50005, N'El lote de L2 ya esta cargado.', 1;
BEGIN TRAN;
DECLARE @agr NVARCHAR(MAX) = (SELECT p.producto AS producto, p.formato AS formato, CAST(p.linea AS NVARCHAR(2)) AS linea, CONVERT(VARCHAR(19), p.ini, 126) AS inicio, CONVERT(VARCHAR(19), p.fin, 126) AS fin,
        CAST(CAST(p.m2 AS INT) AS NVARCHAR(20)) AS m2_programados, CAST(CAST(ROUND(p.m2 * 0.95, 0) AS INT) AS NVARCHAR(20)) AS m2_necesidad, CAST(CAST(p.m2 - ROUND(p.m2 * 0.95, 0) AS INT) AS NVARCHAR(20)) AS m2_stock, N'10' AS umbral_pct
    FROM #plan p FOR JSON PATH);
EXEC dbo.sp_vx_programa_modificar @actor_id = @dp, @programa_id = @prog, @motivo = N'Minado L2 lote 2: Cervino blanco 30x60 agregado al programa confirmado de julio', @agregar = @agr, @instante = '2026-06-26T17:00:00';
IF (SELECT COUNT(*) FROM dbo.ProduccionLotes l JOIN #plan p ON p.linea = l.linea AND p.ini = l.inicio_prog AND p.fin = l.fin_prog WHERE l.estado = 'PROGRAMADO') <> 1 THROW 50006, N'La carga no dejo el lote PROGRAMADO con las horas del plan.', 1;
-- Capacidad de la linea en el formato del plan: copia de la linea de referencia
DECLARE @lid UNIQUEIDENTIFIER = (SELECT linea_id FROM dbo.Lineas WHERE numero = @lin), @fmt NVARCHAR(10) = (SELECT formato FROM #plan);
DECLARE @cap DECIMAL(7, 2) = (SELECT TOP (1) c.piezas_min FROM dbo.CapacidadLineaFormato c JOIN dbo.Lineas l ON l.linea_id = c.linea_id JOIN dbo.ProduccionFormatos f ON f.formato_id = c.formato_id JOIN #plan p ON p.ancho = f.ancho_cm AND p.largo = f.largo_cm
                              WHERE l.numero = @lin_cap_ref AND c.vigente_hasta IS NULL ORDER BY c.vigente_desde DESC);
IF @cap IS NULL THROW 50404, N'La linea de referencia no tiene capacidad vigente en ese formato.', 1;
IF EXISTS (SELECT 1 FROM dbo.CapacidadLineaFormato c JOIN dbo.ProduccionFormatos f ON f.formato_id = c.formato_id JOIN #plan p ON p.ancho = f.ancho_cm AND p.largo = f.largo_cm WHERE c.linea_id = @lid AND c.vigente_hasta IS NULL)
    PRINT '# 10 capacidad de L2 en ' + @fmt + ': ya existe; se conserva';
ELSE
BEGIN
    EXEC dbo.sp_vx_capacidad_linea_formato_guardar @actor_id = @dp, @linea_id = @lid, @piezas_min = @cap, @formato = @fmt, @vigente_desde = '2026-07-01', @instante = '2026-06-20T15:00:00';
    PRINT '# 10 capacidad L2 ' + @fmt + ' = ' + CAST(@cap AS VARCHAR(12)) + ' pz/min (copiada de la de L' + CAST(@lin_cap_ref AS VARCHAR(2)) + ')';
END
IF NOT EXISTS (SELECT 1 FROM dbo.PreciosProducto x JOIN #plan p ON 1 = 1 JOIN dbo.ProduccionProductos pp ON pp.producto_id = x.producto_id AND pp.nombre = p.producto JOIN dbo.ProduccionFormatos pf ON pf.formato_id = x.formato_id AND pf.ancho_cm = p.ancho AND pf.largo_cm = p.largo
               WHERE x.planta_id IS NULL AND x.hasta IS NULL) PRINT '# AVISO 10: Cervino 30x60 no tiene precio vigente (se esperaba el de L3)';
COMMIT;
PRINT '# 10 lote L2 cargado (PROGRAMADO) en el programa de julio';
