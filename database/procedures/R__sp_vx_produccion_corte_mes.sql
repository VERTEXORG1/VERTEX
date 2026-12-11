SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_produccion_corte_mes.sql   (F07 / S3, V034, dec. 113)
-- Corte de produccion de un mes, EXACTO y sin prorrateo. Una fila por lote x mes en ProduccionLoteMes con lo que el lote hizo
-- DENTRO del mes: no espera el archivo ni el cierre del lote; cubre lotes EN_PROCESO, DETENIDO y TERMINADO con tramos en el mes.
--   Mes de corte: de las 05:00 UTC del dia 1 a las 05:00 UTC del dia 1 siguiente (23:59 Colombia del ultimo dia).
--   desde / hasta : primer inicio y ultimo fin de los trozos de tramo dentro del mes.
--   horas         : suma del tiempo de los trozos (una pausa entre tramos no cuenta).
--   piezas / m2   : [V037] por tramo, las piezas SOLO del NODO del final de la linea (LecturasPiezasNodo de la caja con es_sensor_piezas = 1; ventanas con
--                   instante > inicio del trozo y <= fin del trozo; cuentan aunque su CERO este apagado) x area_m2 del
--                   formato del tramo; el lote suma sus tramos. Sin sensor o sin datos: NULL. No se reparte ni se promedia entre cajas.
--   Sellos        : este procedimiento NO sella nada (ProduccionLoteMes se borra y se rehace); los sellos de lote x mes x equipo viven en
--                   sp_vx_produccion_lote_cerrar y sp_vx_cierre_mes_archivar, que respetan dbo.fn_vx_modo_demo() (MODO_DEMO_SIN_SELLO).
--   kwh           : kWh de los CEROS (fn_vx_lote_equipo_mes, lecturas de 5 min del mes); kwh_total: todos los equipos de la linea.
--   equipos/ceros/equipos_lista : equipos con lecturas en el trozo (y cuantos son CEROS).
--   costo_energia : kwh x COP/kWh de la tarifa UNICA vigente de la planta de la linea en el mes (sin tarifa = NULL, no se estima).
-- @instante: hasta donde cuenta un tramo ABIERTO. NULL = hasta el corte del mes. Nunca se usa el reloj del servidor para fechas
--   de datos (solo calculado_en cuando @instante es NULL).
-- @devolver = 1: devuelve una fila por lote del mes (0 cuando lo llama otro procedimiento).
-- Re-ejecutable: borra y rehace las filas del mes. No lo llames sobre un mes ARCHIVADO/PURGADO (las lecturas ya no estan).
-- [V038] En el corte completo del mes (@instante NULL) tambien llena ProduccionLoteEquipo (lote x mes x equipo, origen CORTE_MES).
-- Requiere V034, V037, V038, fn_vx_lote_equipo_mes y fn_vx_energia_linea.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_produccion_corte_mes
    @mes       DATE,
    @instante  DATETIME2(3) = NULL,
    @devolver  BIT = 1
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @mes IS NULL
        THROW 50400, N'Indica el mes del corte.', 1;
    SET @mes = DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1);
    DECLARE @mes_sig DATE = DATEADD(MONTH, 1, @mes);
    DECLARE @ini DATETIME2(3) = DATEADD(HOUR, 5, CAST(@mes AS DATETIME2(3)));
    DECLARE @fin DATETIME2(3) = DATEADD(HOUR, 5, CAST(@mes_sig AS DATETIME2(3)));
    DECLARE @tope DATETIME2(3) = ISNULL(@instante, @fin);                       -- hasta donde cuenta un tramo abierto
    DECLARE @calc DATETIME2(3) = ISNULL(@instante, SYSUTCDATETIME());           -- solo calculado_en

    -- Trozos de tramo dentro del mes
    CREATE TABLE #cm_seg (lote_id INT NOT NULL, tramo_id INT NOT NULL, linea_id UNIQUEIDENTIFIER NOT NULL,
                          area_m2 DECIMAL(9, 4) NOT NULL, ini DATETIME2(3) NOT NULL, fin DATETIME2(3) NOT NULL);
    INSERT #cm_seg (lote_id, tramo_id, linea_id, area_m2, ini, fin)
    SELECT t.lote_id, t.tramo_id, l.linea_id, t.area_m2,
           CASE WHEN t.inicio_real > @ini THEN t.inicio_real ELSE @ini END,
           CASE WHEN COALESCE(t.fin_real, @tope) < @fin THEN COALESCE(t.fin_real, @tope) ELSE @fin END
    FROM dbo.ProduccionTramos t
    JOIN dbo.ProduccionLotes l ON l.lote_id = t.lote_id
    WHERE t.inicio_real IS NOT NULL AND l.linea_id IS NOT NULL
      AND t.inicio_real < @fin AND COALESCE(t.fin_real, @tope) > @ini;
    DELETE FROM #cm_seg WHERE fin <= ini;

    -- CEROS de la linea POR SONDA (regla V032): equipos con lecturas atribuidas (LecturasInversor5min.equipo_num) a tomas de las cajas de la
    -- linea en el trozo; su estancia va de su primera lectura al fin de su ultima (5 min), por caja. No se usa TomaInversorHistorial.
    SELECT q.tramo_id, q.area_m2, q.caja_id, q.es_sensor_piezas, q.equipo_id, q.toma_numero,
           MIN(q.t_ini) OVER (PARTITION BY q.tramo_id, q.equipo_id, q.caja_id) AS e_ini,
           MAX(q.t_fin) OVER (PARTITION BY q.tramo_id, q.equipo_id, q.caja_id) AS e_fin
    INTO #cm_e0
    FROM (SELECT s.tramo_id, s.area_m2, c.caja_id, c.es_sensor_piezas, eq.equipo_id, tm.numero AS toma_numero,
                 CAST(MIN(li.instante) AS DATETIME2(3)) AS t_ini,
                 CASE WHEN DATEADD(MINUTE, 5, MAX(li.instante)) > s.fin THEN s.fin ELSE CAST(DATEADD(MINUTE, 5, MAX(li.instante)) AS DATETIME2(3)) END AS t_fin
          FROM #cm_seg s
          JOIN dbo.CajasInversores c         ON c.linea_id = s.linea_id
          JOIN dbo.Tomas tm                  ON tm.caja_id = c.caja_id
          JOIN dbo.LecturasInversor5min li   ON li.toma_num = tm.toma_num AND li.equipo_num IS NOT NULL
                                            AND li.instante >= s.ini AND li.instante < s.fin
          JOIN dbo.Equipos eq                ON eq.equipo_num = li.equipo_num
          JOIN dbo.TiposEquipo te            ON te.tipo_equipo_num = eq.tipo_equipo_num AND te.codigo = 'CERO'
          GROUP BY s.tramo_id, s.area_m2, c.caja_id, c.es_sensor_piezas, eq.equipo_id, tm.numero, s.fin) q;

    -- [V037] Piezas por tramo: solo el nodo de la caja con sensor (final de la linea), por ventana de 5 min (instante = fin de ventana); no depende de los CEROS
    SELECT s.tramo_id, s.area_m2, c.caja_id, SUM(CAST(pn.piezas AS BIGINT)) AS piezas
    INTO #cm_pz
    FROM #cm_seg s
    JOIN dbo.CajasInversores c      ON c.linea_id = s.linea_id AND c.es_sensor_piezas = 1
    JOIN dbo.LecturasPiezasNodo pn  ON pn.caja_id = c.caja_id AND pn.instante > s.ini AND pn.instante <= s.fin
    GROUP BY s.tramo_id, s.area_m2, c.caja_id;

    -- kWh y marcha por equipo del lote en el mes (corte exacto a las 05:00 UTC)
    SELECT d.lote_id, x.equipo_id, x.equipo_num, x.linea_id, x.equipo_codigo, CAST(x.es_cero AS INT) AS es_cero, x.kwh, x.seg_marcha, x.arranques, x.ventanas
    INTO #cm_eq
    FROM (SELECT DISTINCT lote_id FROM #cm_seg) d
    CROSS APPLY dbo.fn_vx_lote_equipo_mes(d.lote_id, @mes, @mes, @tope) x;

    BEGIN TRANSACTION;

    DELETE FROM dbo.ProduccionLoteMes WHERE mes = @mes;

    INSERT INTO dbo.ProduccionLoteMes (lote_id, mes, horas, kwh, piezas, m2, costo_energia, calculado_en,
                                       desde, hasta, tramos, equipos, ceros, equipos_lista, kwh_total, horas_marcha_ceros,
                                       tarifa_cop_kwh, estado_lote)
    SELECT g.lote_id, @mes,
           CAST(g.horas AS DECIMAL(10, 2)),
           CAST(q.kwh_ceros AS DECIMAL(12, 3)),
           CAST(p.piezas AS DECIMAL(14, 2)),
           CAST(p.m2 AS DECIMAL(14, 4)),
           CAST(q.kwh_ceros * tf.cop_kwh AS DECIMAL(14, 2)),
           @calc,
           g.desde, g.hasta, g.tramos,
           CAST(ISNULL(q.equipos, 0) AS SMALLINT), CAST(ISNULL(q.ceros, 0) AS SMALLINT),
           LEFT(q.lista, 400),
           CAST(q.kwh_total AS DECIMAL(12, 3)),
           CAST(q.seg_marcha_ceros / 3600.0 AS DECIMAL(10, 2)),
           tf.cop_kwh,
           l.estado
    FROM (SELECT s.lote_id, MIN(s.ini) AS desde, MAX(s.fin) AS hasta, COUNT(*) AS tramos,
                 SUM(DATEDIFF_BIG(MILLISECOND, s.ini, s.fin)) / 3600000.0 AS horas
          FROM #cm_seg s GROUP BY s.lote_id) g
    JOIN dbo.ProduccionLotes l ON l.lote_id = g.lote_id
    LEFT JOIN dbo.Lineas ln ON ln.linea_id = l.linea_id
    OUTER APPLY (SELECT SUM(z.pz_prom) AS piezas, SUM(z.pz_prom * z.area_m2) AS m2
                 FROM (SELECT pz.tramo_id, pz.area_m2, SUM(pz.piezas) AS pz_prom
                       FROM #cm_pz pz JOIN #cm_seg s ON s.tramo_id = pz.tramo_id AND s.lote_id = g.lote_id
                       GROUP BY pz.tramo_id, pz.area_m2) z) p
    OUTER APPLY (SELECT SUM(CASE WHEN e.es_cero = 1 THEN e.kwh END) AS kwh_ceros,
                        SUM(e.kwh) AS kwh_total,
                        SUM(CASE WHEN e.es_cero = 1 THEN CAST(e.seg_marcha AS BIGINT) END) AS seg_marcha_ceros,
                        SUM(CASE WHEN e.ventanas > 0 THEN 1 ELSE 0 END) AS equipos,
                        SUM(CASE WHEN e.ventanas > 0 AND e.es_cero = 1 THEN 1 ELSE 0 END) AS ceros,
                        STRING_AGG(CASE WHEN e.ventanas > 0 THEN CAST(e.equipo_codigo AS NVARCHAR(60)) END, N',') WITHIN GROUP (ORDER BY e.equipo_codigo) AS lista
                 FROM #cm_eq e WHERE e.lote_id = g.lote_id) q
    OUTER APPLY (SELECT TOP (1) te.cop_kwh FROM dbo.TarifasEnergia te
                 JOIN dbo.CatalogosValores cv ON cv.valor_id = te.franja_valor_id AND cv.catalogo = 'FRANJA_TARIFA' AND cv.codigo = 'UNICA'
                 WHERE te.planta_id = ln.planta_id AND te.desde < @mes_sig AND (te.hasta IS NULL OR te.hasta >= @mes)
                 ORDER BY te.desde DESC) tf;

    -- [V038] Sello por equipo del mes (ProduccionLoteEquipo, origen CORTE_MES): solo en el corte COMPLETO del mes (@instante NULL), nunca de un tramo abierto
    -- a medias. Modo demo: se rehacen las filas CORTE_MES del mes. Sin modo demo: no se tocan filas ya selladas (CIERRE_LOTE / CIERRE_MES / CORTE_MES).
    IF @instante IS NULL
    BEGIN
        IF dbo.fn_vx_modo_demo() = 1
            DELETE FROM dbo.ProduccionLoteEquipo WHERE mes = @mes AND origen = 'CORTE_MES';
        INSERT INTO dbo.ProduccionLoteEquipo (lote_id, mes, equipo_id, equipo_num, linea_id, kwh, seg_marcha, arranques, ventanas, origen, sellado_en, hash)
        SELECT e.lote_id, @mes, e.equipo_id, e.equipo_num, e.linea_id, e.kwh, e.seg_marcha, e.arranques, e.ventanas, 'CORTE_MES', @calc,
               HASHBYTES('SHA2_256', CONCAT_WS('|', e.lote_id, CONVERT(CHAR(10), @mes, 23), e.equipo_num, e.kwh, e.seg_marcha,
                                                    e.arranques, e.ventanas, CONVERT(VARCHAR(23), @calc, 126)))
        FROM #cm_eq e
        WHERE e.ventanas > 0
          AND NOT EXISTS (SELECT 1 FROM dbo.ProduccionLoteEquipo pe WHERE pe.lote_id = e.lote_id AND pe.mes = @mes AND pe.equipo_id = e.equipo_id);
    END

    COMMIT TRANSACTION;

    IF @devolver = 1
        SELECT ln.codigo AS linea, l.codigo AS lote, lm.estado_lote, lm.mes, lm.desde, lm.hasta, lm.horas, lm.m2, lm.kwh,
               lm.equipos, lm.ceros, lm.costo_energia
        FROM dbo.ProduccionLoteMes lm
        JOIN dbo.ProduccionLotes l ON l.lote_id = lm.lote_id
        LEFT JOIN dbo.Lineas ln ON ln.linea_id = l.linea_id
        WHERE lm.mes = @mes
        ORDER BY ln.codigo, lm.desde;

    DROP TABLE #cm_seg; DROP TABLE #cm_e0; DROP TABLE #cm_pz; DROP TABLE #cm_eq;
END
GO
