-- motivos_jul.sql (minado L3/L5/L6 jul; solo eventos de las tomas de L3, L5 y L6): ~60 % de los CAMBIO_FRECUENCIA con motivo del catalogo (sp_vx_evento_inversor_clasificar, solo admin), origen DESCONOCIDO (dec. 45). Igual al generador.
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @seed INT = 20260701, @a UNIQUEIDENTIFIER = 'A3B10000-0000-4000-8000-000000000001';
DECLARE @d DATETIME2(0) = '2026-07-01T05:00:00', @h DATETIME2(0) = '2026-07-28T05:00:00';
DECLARE @id BIGINT, @hh INT, @m VARCHAR(30), @o VARCHAR(16), @n INT = 0, @r INT;
SELECT codigo, ROW_NUMBER() OVER (ORDER BY orden, codigo) AS rn INTO #mv FROM dbo.CatalogosValores WHERE catalogo = 'MOTIVO_OPERARIO' AND activo = 1;
DECLARE @nmo INT = (SELECT COUNT(*) FROM #mv);
IF @nmo = 0 THROW 50003, N'El catalogo MOTIVO_OPERARIO no tiene valores activos.', 1;
DECLARE ce CURSOR LOCAL FAST_FORWARD FOR
    SELECT evento_id, h FROM (SELECT e.evento_id, H(e.evento_id, 70) AS h FROM dbo.EventosInversor e
        WHERE e.tipo = 'CAMBIO_FRECUENCIA' AND e.instante > @d AND e.instante <= @h AND e.motivo_valor_id IS NULL AND e.toma_num IN (SELECT tm.toma_num FROM dbo.Tomas tm JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id WHERE cj.linea IN (3, 5, 6))) q WHERE h % 100 < 60 ORDER BY evento_id;
OPEN ce; FETCH ce INTO @id, @hh;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @r = (@hh / 100) % @nmo; SET @m = (SELECT codigo FROM #mv WHERE rn = @r + 1); SET @o = 'DESCONOCIDO';
    CREATE TABLE #x (evento_id BIGINT, tipo VARCHAR(30) COLLATE DATABASE_DEFAULT, motivo VARCHAR(30) COLLATE DATABASE_DEFAULT, origen_frecuencia VARCHAR(16) COLLATE DATABASE_DEFAULT);
    INSERT #x EXEC dbo.sp_vx_evento_inversor_clasificar @evento_id = @id, @motivo_codigo = @m, @usuario_id = @a, @origen_frecuencia = @o;
    DROP TABLE #x; SET @n += 1;
    FETCH ce INTO @id, @hh;
END
CLOSE ce; DEALLOCATE ce;
PRINT '# motivos clasificados=' + CAST(@n AS VARCHAR(9));
