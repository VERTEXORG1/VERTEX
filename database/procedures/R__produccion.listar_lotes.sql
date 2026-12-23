SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__produccion.listar_lotes.sql  (F07, esquema v2; version de R__sp_vx_produccion_lotes_listar.sql)
-- ESCRITA, SIN APLICAR. Tabla principal del Programa de produccion (1 resultado, solo lectura).
-- CAMBIOS DE FIRMA: @linea_id UNIQUEIDENTIFIER -> @sistema_id SMALLINT. @linea TINYINT sigue (= planta.Sistemas.numero; produccion.Lotes ya no guarda la copia `linea`).
--   Columnas del resultado 1: linea = Sistemas.numero; linea_id -> sistema_id; linea_codigo = Sistemas.codigo. m2 por calidad salen de produccion.CorridasLote (ya no hay ProduccionTramoM2).
-- CAMBIOS 23/12/2026: se quito el resultado 2 (totales) porque ninguna pantalla lo usaba (las casillas salen de produccion.obtener_detalle_lote) y tardaba 13 s.
-- Requiere produccion.lote_condicion. REVERSA: DROP PROCEDURE produccion.listar_lotes;
-- ============================================================
CREATE OR ALTER PROCEDURE produccion.listar_lotes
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
    FROM produccion.Lotes l
    JOIN planta.Sistemas s ON s.sistema_id = l.sistema_id
    WHERE (@linea IS NULL OR s.numero = @linea)
      AND (@sistema_id IS NULL OR l.sistema_id = @sistema_id)
      AND (@programa_id IS NULL OR l.programa_id = @programa_id)
      AND (@estado IS NULL OR l.estado = @estado);

    SELECT l.lote_id, l.codigo, p.nombre AS producto, f.codigo AS formato, f.area_m2, ln.numero AS linea, l.estado,
           l.inicio_prog, l.fin_prog, l.m2_programados, l.adelantado,
           CAST(CASE WHEN EXISTS (SELECT 1 FROM produccion.CorridasLote t
                                  WHERE t.lote_id = l.lote_id AND t.sellado_en IS NULL
                                    AND (t.inicio_real IS NULL OR (t.cierre_clic IS NOT NULL AND t.fin_real IS NULL)))
                     THEN 1 ELSE 0 END AS BIT) AS pendiente,
           l.sistema_id, ln.codigo AS linea_codigo, l.programa_id, l.m2_necesidad, l.m2_stock, l.umbral_pct, l.m2_esperados,
           l.duracion_estimada_h, l.fin_tentativo,
           CAST(CASE WHEN ci.version IS NULL THEN 0 ELSE 1 END AS BIT) AS cerrado, ci.version AS cierre_version,
           lc.condicion, lc.estado_codigo, lc.estado_mostrado
    FROM @l x
    JOIN produccion.Lotes l     ON l.lote_id = x.lote_id
    LEFT JOIN planta.Sistemas ln      ON ln.sistema_id = l.sistema_id
    OUTER APPLY (SELECT MAX(c.version) AS version FROM produccion.CierresLote c WHERE c.lote_id = l.lote_id) ci
    LEFT JOIN produccion.lote_condicion(@mes) lc ON lc.lote_id = l.lote_id
    JOIN produccion.Productos p ON p.producto_id = l.producto_id
    JOIN produccion.Formatos f  ON f.formato_id = l.formato_id
    ORDER BY l.inicio_prog, l.numero;
END
GO

GO
