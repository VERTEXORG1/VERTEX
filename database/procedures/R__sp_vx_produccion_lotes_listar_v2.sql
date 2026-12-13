SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'Solo se aplica en VERTEX_V2.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- ============================================================
-- R__sp_vx_produccion_lotes_listar_v2.sql  (F07, esquema v2; version de R__sp_vx_produccion_lotes_listar.sql)
-- ESCRITA, SIN APLICAR. Tabla principal y recuadros del Programa de produccion (mismos 2 resultados y columnas, solo lectura).
-- CAMBIOS DE FIRMA: @linea_id UNIQUEIDENTIFIER -> @sistema_id SMALLINT. @linea TINYINT sigue (= v2.Sistemas.numero; v2.ProduccionLotes ya no guarda la copia `linea`).
--   Columnas del resultado 1: linea = Sistemas.numero; linea_id -> sistema_id; linea_codigo = Sistemas.codigo. m2 por calidad salen de v2.CorridasLote (ya no hay ProduccionTramoM2).
-- Requiere dbo.fn_vx_lote_condicion_v2 y dbo.fn_vx_produccion_tramo_resumen_v2. REVERSA: DROP PROCEDURE dbo.sp_vx_produccion_lotes_listar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_produccion_lotes_listar_v2
    @linea       TINYINT     = NULL,
    @estado      VARCHAR(12) = NULL,
    @sistema_id  SMALLINT    = NULL,
    @programa_id INT         = NULL,
    @mes         DATE        = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET @mes = ISNULL(@mes, CAST(DATEADD(HOUR, -5, SYSUTCDATETIME()) AS DATE));
    SET @estado = NULLIF(UPPER(REPLACE(LTRIM(RTRIM(@estado)), ' ', '_')), '');

    DECLARE @l TABLE (lote_id INT PRIMARY KEY);
    INSERT INTO @l (lote_id)
    SELECT l.lote_id
    FROM v2.ProduccionLotes l
    JOIN v2.Sistemas s ON s.sistema_id = l.sistema_id
    WHERE (@linea IS NULL OR s.numero = @linea)
      AND (@sistema_id IS NULL OR l.sistema_id = @sistema_id)
      AND (@programa_id IS NULL OR l.programa_id = @programa_id)
      AND (@estado IS NULL OR l.estado = @estado);

    SELECT l.lote_id, l.codigo, p.nombre AS producto, f.codigo AS formato, f.area_m2, ln.numero AS linea, l.estado,
           l.inicio_prog, l.fin_prog, l.m2_programados, l.adelantado,
           CAST(CASE WHEN EXISTS (SELECT 1 FROM v2.CorridasLote t
                                  WHERE t.lote_id = l.lote_id AND t.sellado_en IS NULL
                                    AND (t.inicio_real IS NULL OR (t.cierre_clic IS NOT NULL AND t.fin_real IS NULL)))
                     THEN 1 ELSE 0 END AS BIT) AS pendiente,
           l.sistema_id, ln.codigo AS linea_codigo, l.programa_id, l.m2_necesidad, l.m2_stock, l.umbral_pct, l.m2_esperados,
           l.duracion_estimada_h, l.fin_tentativo,
           CAST(CASE WHEN ci.version IS NULL THEN 0 ELSE 1 END AS BIT) AS cerrado, ci.version AS cierre_version,
           lc.condicion, lc.estado_codigo, lc.estado_mostrado
    FROM @l x
    JOIN v2.ProduccionLotes l     ON l.lote_id = x.lote_id
    LEFT JOIN v2.Sistemas ln      ON ln.sistema_id = l.sistema_id
    OUTER APPLY (SELECT MAX(c.version) AS version FROM v2.ProduccionLoteCierre c WHERE c.lote_id = l.lote_id) ci
    LEFT JOIN dbo.fn_vx_lote_condicion_v2(@mes) lc ON lc.lote_id = l.lote_id
    JOIN v2.ProduccionProductos p ON p.producto_id = l.producto_id
    JOIN v2.ProduccionFormatos f  ON f.formato_id = l.formato_id
    ORDER BY l.inicio_prog, l.numero;

    SELECT CAST(ISNULL((SELECT SUM(l.m2_programados) FROM @l x JOIN v2.ProduccionLotes l ON l.lote_id = x.lote_id), 0) AS DECIMAL(14, 2)) AS m2_programados,
           CAST(SUM(r.piezas_prom) AS DECIMAL(14, 2)) AS piezas,
           CAST(SUM(r.m2_prom) AS DECIMAL(14, 4))     AS m2_sensor,
           CAST(SUM(t.m2_primera) AS DECIMAL(14, 2))  AS m2_primera,
           CAST(SUM(t.m2_segunda) AS DECIMAL(14, 2))  AS m2_segunda,
           CAST(SUM(t.m2_rotura) AS DECIMAL(14, 2))   AS m2_rotura,
           CAST(SUM(r.horas) AS DECIMAL(14, 4))       AS horas,
           CAST(SUM(r.ah) AS DECIMAL(16, 4))          AS ah,
           CAST(SUM(t.m2_tercera) AS DECIMAL(14, 2))  AS m2_tercera,
           CAST(SUM(r.kwh) AS DECIMAL(14, 3))         AS kwh
    FROM @l x
    JOIN v2.ProduccionLotes l  ON l.lote_id = x.lote_id AND l.estado IN ('EN_PROCESO', 'TERMINADO')
    JOIN v2.CorridasLote t     ON t.lote_id = l.lote_id
    OUTER APPLY dbo.fn_vx_produccion_tramo_resumen_v2(t.tramo_id) r;
END
GO

SET NOEXEC OFF;
GO
