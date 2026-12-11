-- 10_programa.sql (minado L3 lote 2): agrega el lote L3-2607-02 (Solera 30x60, 221.000 m2) al programa CONFIRMADO de julio (programa_id 25) con sp_vx_programa_modificar @agregar; comprueba la capacidad de la linea en ese formato
-- (ya existe: solo se comprueba). Precios: Solera 30x60 ya los tiene. Una transaccion; dentro de «cuenta» la deshace el ROLLBACK externo.
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
--#INCLUDE plan.inc.sql
DECLARE @dp UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'director.produccion1'), @prog INT = (SELECT programa_id FROM dbo.ProgramasMensuales WHERE mes = '2026-07-01' AND estado = 'CONFIRMADO');
IF @dp IS NULL THROW 50404, N'Falta director.produccion1.', 1;
IF @prog IS NULL THROW 50404, N'Julio no tiene programa CONFIRMADO.', 1;
IF NOT EXISTS (SELECT 1 FROM sys.parameters WHERE object_id = OBJECT_ID('dbo.sp_vx_programa_modificar') AND name = '@agregar') THROW 50409, N'Falta aplicar 52_aplicar_programa_modificar.sh (sp_vx_programa_modificar sin @agregar).', 1;
IF EXISTS (SELECT 1 FROM dbo.ProduccionLotes l JOIN #plan p ON p.linea = l.linea AND p.ini = l.inicio_prog) THROW 50005, N'El lote de L3 ya esta cargado.', 1;
BEGIN TRAN;
DECLARE @agr NVARCHAR(MAX) = (SELECT p.producto AS producto, p.formato AS formato, CAST(p.linea AS NVARCHAR(2)) AS linea, CONVERT(VARCHAR(19), p.ini, 126) AS inicio, CONVERT(VARCHAR(19), p.fin, 126) AS fin,
        CAST(CAST(p.m2 AS INT) AS NVARCHAR(20)) AS m2_programados, CAST(CAST(ROUND(p.m2 * 0.95, 0) AS INT) AS NVARCHAR(20)) AS m2_necesidad, CAST(CAST(p.m2 - ROUND(p.m2 * 0.95, 0) AS INT) AS NVARCHAR(20)) AS m2_stock, N'10' AS umbral_pct
    FROM #plan p FOR JSON PATH);
EXEC dbo.sp_vx_programa_modificar @actor_id = @dp, @programa_id = @prog, @motivo = N'Minado L3 lote 2: Solera 30x60 agregado al programa confirmado de julio', @agregar = @agr, @instante = '2026-06-26T17:00:00';
IF (SELECT COUNT(*) FROM dbo.ProduccionLotes l JOIN #plan p ON p.linea = l.linea AND p.ini = l.inicio_prog AND p.fin = l.fin_prog WHERE l.estado = 'PROGRAMADO') <> 1 THROW 50006, N'La carga no dejo el lote PROGRAMADO con las horas del plan.', 1;
-- Capacidad de L3 en 30x60 (42,44 pz/min): YA EXISTE vigente, no se copia ni se crea. Se comprueba y se informa.
DECLARE @cap DECIMAL(7, 2) = (SELECT TOP (1) c.piezas_min FROM dbo.CapacidadLineaFormato c JOIN dbo.Lineas l ON l.linea_id = c.linea_id JOIN dbo.ProduccionFormatos f ON f.formato_id = c.formato_id JOIN #plan p ON p.ancho = f.ancho_cm AND p.largo = f.largo_cm
                              WHERE l.numero = @lin AND c.vigente_hasta IS NULL ORDER BY c.vigente_desde DESC);
IF @cap IS NULL THROW 50404, N'L3 no tiene capacidad vigente en ese formato (se esperaba 42,44 pz/min).', 1;
DECLARE @fmt NVARCHAR(10) = (SELECT formato FROM #plan);
PRINT '# 10 capacidad L3 en ' + @fmt + ' = ' + CAST(@cap AS VARCHAR(12)) + ' pz/min (ya existia; no se toca)';
-- Precios de Solera 30x60 (producto 56): ya existen; no se crean
IF NOT EXISTS (SELECT 1 FROM dbo.PreciosProducto x JOIN #plan p ON 1 = 1 JOIN dbo.ProduccionProductos pp ON pp.producto_id = x.producto_id AND pp.nombre = p.producto JOIN dbo.ProduccionFormatos pf ON pf.formato_id = x.formato_id AND pf.ancho_cm = p.ancho AND pf.largo_cm = p.largo
               WHERE x.planta_id IS NULL AND x.hasta IS NULL) PRINT '# AVISO 10: Solera 30x60 no tiene precio vigente (se esperaba el de L3/L5)';
-- Codigo del lote segun convencion L{linea}-{aamm}-{nn}: el lote anterior de L3 en julio es -01, este debe ser L3-2607-02
DECLARE @cod VARCHAR(20) = (SELECT l.codigo FROM dbo.ProduccionLotes l JOIN #plan p ON p.linea = l.linea AND p.ini = l.inicio_prog);
IF @cod <> 'L3-2607-02' PRINT '# AVISO 10: el lote quedo con el codigo ' + ISNULL(@cod, 'NULL') + ' (se esperaba L3-2607-02)';
COMMIT;
PRINT '# 10 lote L3 cargado (PROGRAMADO) en el programa de julio';
