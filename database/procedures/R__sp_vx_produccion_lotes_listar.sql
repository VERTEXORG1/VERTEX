SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_produccion_lotes_listar.sql
-- Tabla principal y recuadros del Programa de produccion (V015).
--   @linea  numero de la linea (Lineas.numero) o NULL (todas)   @estado  PROGRAMADO | EN_PROCESO | DETENIDO |
--                                          TERMINADO | CANCELADO | NULL (todos)
-- Devuelve:
--   1) lotes: lote_id, codigo, producto, formato, area_m2, linea, estado,
--      inicio_prog, fin_prog (UTC), m2_programados, adelantado, pendiente
--      (algun tramo con hora real por confirmar).
--   2) recuadros (una fila): m2_programados (de los lotes filtrados) y, con los
--      tramos reales de los lotes EN_PROCESO o TERMINADO: piezas, m2_sensor,
--      m2_primera, m2_segunda, m2_rotura, horas, ah. Tramo sellado = valores
--      grabados; abierto = calculo en vivo (fn_vx_produccion_tramo_resumen).
-- [S2] (V026) Parametros opcionales al final: @linea_id (GUID de la linea; sirve cuando hay mas de una planta) y
--      @programa_id. Columnas nuevas al final de `lotes`: linea_id, linea_codigo, programa_id, m2_necesidad, m2_stock,
--      umbral_pct, m2_esperados, duracion_estimada_h, fin_tentativo, cerrado (el lote ya tiene cierre) y cierre_version;
--      al final de `recuadros`: m2_tercera y kwh. El filtro @linea usa la copia TINYINT del lote (sin «1..6» fijo).
-- [Lote entre meses] Parametro opcional @mes (DATE; NULL = mes actual, hora de Colombia) y tres columnas al final de `lotes`: condicion
--      (EN_TRANSICION | NULL), estado_codigo (PROGRAMADO|EN_PROCESO|SUSPENDIDO|EN_TRANSICION|CERRADO|CANCELADO) y estado_mostrado (texto), de fn_vx_lote_condicion (dec. 118).
--      Un lote que empieza en un mes y termina en el siguiente es una condicion normal, no un error.
-- Solo lectura. Re-ejecutable.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_produccion_lotes_listar
    @linea  TINYINT     = NULL,
    @estado VARCHAR(12) = NULL,
    @linea_id UNIQUEIDENTIFIER = NULL,
    @programa_id INT = NULL,
    @mes DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET @mes = ISNULL(@mes, CAST(DATEADD(HOUR, -5, SYSUTCDATETIME()) AS DATE));
    SET @estado = NULLIF(UPPER(REPLACE(LTRIM(RTRIM(@estado)), ' ', '_')), '');

    SELECT l.lote_id
    INTO #l
    FROM dbo.ProduccionLotes l
    WHERE (@linea IS NULL OR l.linea = @linea)
      AND (@linea_id IS NULL OR l.linea_id = @linea_id)
      AND (@programa_id IS NULL OR l.programa_id = @programa_id)
      AND (@estado IS NULL OR l.estado = @estado);

    SELECT l.lote_id, l.codigo, p.nombre AS producto, f.codigo AS formato, f.area_m2, l.linea, l.estado,
           l.inicio_prog, l.fin_prog, l.m2_programados, l.adelantado,
           CAST(CASE WHEN EXISTS (SELECT 1 FROM dbo.ProduccionTramos t
                                  WHERE t.lote_id = l.lote_id AND t.sellado_en IS NULL
                                    AND (t.inicio_real IS NULL OR (t.cierre_clic IS NOT NULL AND t.fin_real IS NULL)))
                     THEN 1 ELSE 0 END AS BIT) AS pendiente,
           l.linea_id, ln.codigo AS linea_codigo, l.programa_id, l.m2_necesidad, l.m2_stock, l.umbral_pct, l.m2_esperados,
           l.duracion_estimada_h, l.fin_tentativo,
           CAST(CASE WHEN ci.version IS NULL THEN 0 ELSE 1 END AS BIT) AS cerrado, ci.version AS cierre_version,
           lc.condicion, lc.estado_codigo, lc.estado_mostrado
    FROM #l x
    JOIN dbo.ProduccionLotes l     ON l.lote_id = x.lote_id
    LEFT JOIN dbo.Lineas ln        ON ln.linea_id = l.linea_id
    OUTER APPLY (SELECT MAX(c.version) AS version FROM dbo.ProduccionLoteCierre c WHERE c.lote_id = l.lote_id) ci
    LEFT JOIN dbo.fn_vx_lote_condicion(@mes) lc ON lc.lote_id = l.lote_id
    JOIN dbo.ProduccionProductos p ON p.producto_id = l.producto_id
    JOIN dbo.ProduccionFormatos f  ON f.formato_id = l.formato_id
    ORDER BY l.inicio_prog, l.numero;

    SELECT CAST(ISNULL((SELECT SUM(l.m2_programados) FROM #l x JOIN dbo.ProduccionLotes l ON l.lote_id = x.lote_id), 0) AS DECIMAL(14, 2)) AS m2_programados,
           CAST(SUM(r.piezas_prom) AS DECIMAL(14, 2)) AS piezas,
           CAST(SUM(r.m2_prom) AS DECIMAL(14, 4))     AS m2_sensor,
           CAST(SUM(q.m2_primera) AS DECIMAL(14, 2))  AS m2_primera,
           CAST(SUM(q.m2_segunda) AS DECIMAL(14, 2))  AS m2_segunda,
           CAST(SUM(q.m2_rotura) AS DECIMAL(14, 2))   AS m2_rotura,
           CAST(SUM(r.horas) AS DECIMAL(14, 4))       AS horas,
           CAST(SUM(r.ah) AS DECIMAL(16, 4))          AS ah,
           CAST(SUM(q.m2_tercera) AS DECIMAL(14, 2))  AS m2_tercera,
           CAST(SUM(r.kwh) AS DECIMAL(14, 3))         AS kwh
    FROM #l x
    JOIN dbo.ProduccionLotes l   ON l.lote_id = x.lote_id AND l.estado IN ('EN_PROCESO', 'TERMINADO')
    JOIN dbo.ProduccionTramos t  ON t.lote_id = l.lote_id
    LEFT JOIN dbo.ProduccionTramoM2 q ON q.tramo_id = t.tramo_id
    OUTER APPLY dbo.fn_vx_produccion_tramo_resumen(t.tramo_id) r;
END
GO
