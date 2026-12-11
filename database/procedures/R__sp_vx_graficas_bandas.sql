SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_graficas_bandas.sql  (F07 / S4, pestana Graficas; contrato apps/frontend/src/contracts/graficas.ts, interfaz Banda)
-- Parametros: @ambito CHAR(1) (C,K,L,P,T), @objeto NVARCHAR(60) (codigo del objeto, como lo lista sp_vx_graficas_objetos),
--             @desde / @hasta DATETIME2 en UTC (hasta exclusivo).
-- Un resultset con columnas: tipo ('lote','paro','corte'), inicio, fin, texto. fin NULL = en curso. Solo bandas que se solapan con el rango.
--   lote  (solo ambitos L y P): ProduccionLotes con inicio_real (no cancelados) de la linea / planta. Texto: codigo + ' - ' + producto.
--   paro  : Paros del ambito. Texto: 'Paro - ' + causa (CausasParo.nombre) o 'sin clasificar'.
--   corte : InterrupcionesEnergiaRed ('Corte de energia - <alcance>') y EventosTension ('Evento de tension - <alcance>') del ambito.
-- Pertenencia: conjunto de cajas del ambito (C = cajas donde se leyo el CERO en el rango; K = la caja; L = cajas de la linea;
--   T = cajas con CajasInversores.tramo_id = el tramo; P = todas). Un registro con caja_id pertenece si su caja esta en el conjunto;
--   sin caja pero con linea, si la linea es la de alguna caja del conjunto; sin caja ni linea (planta), siempre.
--   Paros ademas: C por Paros.equipo_id; T por Paros.tramo_id.
-- Errores: ambito invalido o rango invalido 50400; objeto inexistente 50404.
-- Re-ejecutable (CREATE OR ALTER).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_graficas_bandas
    @ambito CHAR(1),
    @objeto NVARCHAR(60),
    @desde  DATETIME2(0),
    @hasta  DATETIME2(0)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @ambito IS NULL OR @ambito NOT IN ('C', 'K', 'L', 'P', 'T')
        THROW 50400, N'Ambito invalido.', 1;
    IF @desde IS NULL OR @hasta IS NULL OR @hasta <= @desde
        THROW 50400, N'Rango invalido.', 1;

    DECLARE @eq_id UNIQUEIDENTIFIER, @eq_num SMALLINT, @caja_id UNIQUEIDENTIFIER, @linea_id UNIQUEIDENTIFIER,
            @tramo_id INT, @planta_id UNIQUEIDENTIFIER;

    IF @ambito = 'C'
        SELECT @eq_id = e.equipo_id, @eq_num = e.equipo_num FROM dbo.Equipos e WHERE e.codigo = @objeto AND e.codigo LIKE 'CERO-%';
    ELSE IF @ambito = 'K'
        SELECT @caja_id = c.caja_id FROM dbo.CajasInversores c WHERE c.codigo = @objeto;
    ELSE IF @ambito = 'L'
        SELECT @linea_id = l.linea_id FROM dbo.Lineas l
        WHERE l.activo = 1 AND (N'L' + NCHAR(237) + N'nea ' + CAST(l.numero AS NVARCHAR(3)) = @objeto OR l.codigo = @objeto);
    ELSE IF @ambito = 'T'
        SELECT @tramo_id = t.tramo_id FROM dbo.TramosLinea t JOIN dbo.Lineas l ON l.linea_id = t.linea_id
        WHERE l.codigo + N'-' + t.codigo = @objeto;
    ELSE
        SELECT @planta_id = p.planta_id FROM dbo.Plantas p WHERE p.nombre = @objeto;

    IF (@ambito = 'C' AND @eq_id IS NULL) OR (@ambito = 'K' AND @caja_id IS NULL) OR (@ambito = 'L' AND @linea_id IS NULL)
       OR (@ambito = 'T' AND @tramo_id IS NULL) OR (@ambito = 'P' AND @planta_id IS NULL)
        THROW 50404, N'El objeto no existe.', 1;

    -- Conjunto de cajas del ambito
    CREATE TABLE #cajas (caja_id UNIQUEIDENTIFIER PRIMARY KEY, linea_id UNIQUEIDENTIFIER);
    IF @ambito = 'C'
        INSERT #cajas SELECT DISTINCT cj.caja_id, cj.linea_id
        FROM dbo.LecturasInversor5min li
        JOIN dbo.Tomas tm ON tm.toma_num = li.toma_num
        JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id
        WHERE li.equipo_num = @eq_num AND li.instante >= @desde AND li.instante < @hasta;
    ELSE IF @ambito = 'K'
        INSERT #cajas SELECT c.caja_id, c.linea_id FROM dbo.CajasInversores c WHERE c.caja_id = @caja_id;
    ELSE IF @ambito = 'L'
        INSERT #cajas SELECT c.caja_id, c.linea_id FROM dbo.CajasInversores c WHERE c.linea_id = @linea_id;
    ELSE IF @ambito = 'T'
        INSERT #cajas SELECT c.caja_id, c.linea_id FROM dbo.CajasInversores c WHERE c.tramo_id = @tramo_id;
    ELSE
        INSERT #cajas SELECT c.caja_id, c.linea_id FROM dbo.CajasInversores c JOIN dbo.Lineas l ON l.linea_id = c.linea_id WHERE l.planta_id = @planta_id;

    CREATE TABLE #lineas (linea_id UNIQUEIDENTIFIER PRIMARY KEY);
    INSERT #lineas SELECT DISTINCT linea_id FROM #cajas WHERE linea_id IS NOT NULL;

    SELECT b.tipo, b.inicio, b.fin, b.texto
    FROM (
        -- Lotes (solo L y P)
        SELECT CAST('lote' AS VARCHAR(5)) AS tipo, pl.inicio_real AS inicio, pl.fin_real AS fin,
               CAST(ISNULL(pl.codigo, CAST(pl.lote_id AS VARCHAR(20))) + N' ' + NCHAR(183) + N' ' + ISNULL(pr.nombre, N'sin producto') AS NVARCHAR(200)) AS texto
        FROM dbo.ProduccionLotes pl
        LEFT JOIN dbo.ProduccionProductos pr ON pr.producto_id = pl.producto_id
        LEFT JOIN dbo.Lineas ln ON ln.linea_id = pl.linea_id
        WHERE @ambito IN ('L', 'P')
          AND pl.inicio_real IS NOT NULL AND pl.cancelado_en IS NULL
          AND pl.inicio_real < @hasta AND (pl.fin_real IS NULL OR pl.fin_real > @desde)
          AND ((@ambito = 'L' AND pl.linea_id = @linea_id) OR (@ambito = 'P' AND ln.planta_id = @planta_id))
        UNION ALL
        -- Paros
        SELECT 'paro', p.inicio, p.fin,
               N'Paro ' + NCHAR(183) + N' ' + ISNULL(cp.nombre, N'sin clasificar')
        FROM dbo.Paros p
        LEFT JOIN dbo.CausasParo cp ON cp.causa_id = p.causa_id
        WHERE p.inicio < @hasta AND (p.fin IS NULL OR p.fin > @desde)
          AND (   @ambito = 'P'
               OR (@ambito = 'C' AND p.equipo_id = @eq_id)
               OR (@ambito = 'T' AND p.tramo_id = @tramo_id)
               OR p.caja_id IN (SELECT caja_id FROM #cajas)
               OR (p.caja_id IS NULL AND p.equipo_id IS NULL AND p.tramo_id IS NULL AND p.linea_id IN (SELECT linea_id FROM #lineas)))
        UNION ALL
        -- Cortes de energia de la red
        SELECT 'corte', i.inicio, i.fin, N'Corte de energ' + NCHAR(237) + N'a ' + NCHAR(183) + N' ' + ISNULL(i.alcance, N'')
        FROM dbo.InterrupcionesEnergiaRed i
        WHERE i.inicio < @hasta AND (i.fin IS NULL OR i.fin > @desde)
          AND (   @ambito = 'P'
               OR i.caja_id IN (SELECT caja_id FROM #cajas)
               OR (i.caja_id IS NULL AND i.linea_id IN (SELECT linea_id FROM #lineas))
               OR (i.caja_id IS NULL AND i.linea_id IS NULL))
        UNION ALL
        -- Eventos de tension
        SELECT 'corte', t.inicio, t.fin, N'Evento de tensi' + NCHAR(243) + N'n ' + NCHAR(183) + N' ' + ISNULL(t.alcance, N'')
        FROM dbo.EventosTension t
        WHERE t.inicio < @hasta AND (t.fin IS NULL OR t.fin > @desde)
          AND (   @ambito = 'P'
               OR t.caja_id IN (SELECT caja_id FROM #cajas)
               OR (t.caja_id IS NULL AND t.linea_id IN (SELECT linea_id FROM #lineas))
               OR (t.caja_id IS NULL AND t.linea_id IS NULL))
    ) b
    ORDER BY b.inicio, b.tipo;
END
GO
