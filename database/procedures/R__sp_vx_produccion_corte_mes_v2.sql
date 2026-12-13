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
-- R__sp_vx_produccion_corte_mes_v2.sql  (F07, esquema v2; version de R__sp_vx_produccion_corte_mes.sql)
-- ESCRITA, SIN APLICAR. Corte de produccion de un mes, exacto y sin prorrateo (mes de corte: 05:00 UTC del dia 1 a 05:00 UTC del dia 1 siguiente). Misma logica y parametros
-- (@mes, @instante, @devolver). Piezas solo del nodo de la caja con sensor_piezas = 1 (v2.LecturasNodo5min, instante > ini y <= fin) x area_m2; kWh de los CEROS por equipo;
-- costo = kWh x tarifa UNICA vigente de la planta del sistema.
-- CAMBIOS (ProduccionLoteMes ya NO es tabla: es la vista v2.vw_ProduccionLoteMes, V058):
--   * No se borra ni se rehace ProduccionLoteMes. El resultado por lote x mes (horas, m2, piezas, kwh, costo, desde, hasta, tramos, equipos, ceros...) se calcula en una tabla temporal
--     interna; si quien llama creo antes #corte_mes (lote_id INT, mes DATE, horas DECIMAL(10,2), kwh DECIMAL(12,3), piezas DECIMAL(14,2), m2 DECIMAL(14,4), costo_energia DECIMAL(14,2),
--     desde DATETIME2(3), hasta DATETIME2(3), tramos INT), el procedimiento inserta ahi sus filas (lo usa sp_vx_produccion_lote_cerrar_v2). Con @devolver = 1 las devuelve (linea = Sistemas.codigo).
--   * Tablas: ProduccionTramos -> v2.CorridasLote; linea -> sistema_id; CajasInversores/Tomas/Equipos -> v2.Cajas/v2.Inversores/v2.Equipos (llave equipo_num); LecturasPiezasNodo -> v2.LecturasNodo5min;
--     TarifasEnergia + CatalogosValores -> v2.CostosUnitarios (franja UNICA) + v2.Catalogos. ProduccionLoteEquipo: sin equipo_id guid, hash sobre equipo_num.
--   * Se quita #cm_e0 (se calculaba y no se usaba). Interruptor: dbo.fn_vx_modo_demo_v2() (1 = rehace las filas CORTE_MES del mes; 0 = no toca las ya selladas).
--   * Requiere dbo.fn_vx_lote_equipo_mes_v2(@lote_id, @mes_desde, @mes_hasta, @ahora) (grupo Energia) con columnas mes, equipo_num, equipo_codigo, tipo_equipo, es_cero, sistema_id, kwh,
--     seg_marcha, arranques, ventanas. REVERSA: DROP PROCEDURE dbo.sp_vx_produccion_corte_mes_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_produccion_corte_mes_v2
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
    DECLARE @tope DATETIME2(3) = ISNULL(@instante, @fin);
    DECLARE @calc DATETIME2(3) = ISNULL(@instante, SYSUTCDATETIME());

    CREATE TABLE #cm_seg (lote_id INT NOT NULL, tramo_id INT NOT NULL, sistema_id SMALLINT NOT NULL,
                          area_m2 DECIMAL(9, 4) NOT NULL, ini DATETIME2(3) NOT NULL, fin DATETIME2(3) NOT NULL);
    INSERT #cm_seg (lote_id, tramo_id, sistema_id, area_m2, ini, fin)
    SELECT t.lote_id, t.tramo_id, l.sistema_id, t.area_m2,
           CASE WHEN t.inicio_real > @ini THEN t.inicio_real ELSE @ini END,
           CASE WHEN COALESCE(t.fin_real, @tope) < @fin THEN COALESCE(t.fin_real, @tope) ELSE @fin END
    FROM v2.CorridasLote t
    JOIN v2.ProduccionLotes l ON l.lote_id = t.lote_id
    WHERE t.inicio_real IS NOT NULL
      AND t.inicio_real < @fin AND COALESCE(t.fin_real, @tope) > @ini;
    DELETE FROM #cm_seg WHERE fin <= ini;

    -- Piezas por corrida: solo el nodo de la caja con sensor (final del sistema), ventana de 5 min (instante = fin de ventana)
    SELECT s.tramo_id, s.area_m2, c.caja_num, SUM(CAST(pn.piezas AS BIGINT)) AS piezas
    INTO #cm_pz
    FROM #cm_seg s
    JOIN v2.Cajas c               ON c.sistema_id = s.sistema_id AND c.sensor_piezas = 1
    JOIN v2.LecturasNodo5min pn   ON pn.caja_num = c.caja_num AND pn.instante > s.ini AND pn.instante <= s.fin
    GROUP BY s.tramo_id, s.area_m2, c.caja_num;

    -- kWh y marcha por equipo del lote en el mes
    SELECT d.lote_id, x.equipo_num, x.sistema_id, x.equipo_codigo, CAST(x.es_cero AS INT) AS es_cero, x.kwh, x.seg_marcha, x.arranques, x.ventanas
    INTO #cm_eq
    FROM (SELECT DISTINCT lote_id FROM #cm_seg) d
    CROSS APPLY dbo.fn_vx_lote_equipo_mes_v2(d.lote_id, @mes, @mes, @tope) x;

    CREATE TABLE #cm_res (lote_id INT NOT NULL, mes DATE NOT NULL, estado_lote VARCHAR(12) NULL, horas DECIMAL(10, 2) NULL, kwh DECIMAL(12, 3) NULL,
                          piezas DECIMAL(14, 2) NULL, m2 DECIMAL(14, 4) NULL, costo_energia DECIMAL(14, 2) NULL, calculado_en DATETIME2(3) NULL,
                          desde DATETIME2(3) NULL, hasta DATETIME2(3) NULL, tramos INT NULL, equipos SMALLINT NULL, ceros SMALLINT NULL,
                          equipos_lista NVARCHAR(400) COLLATE DATABASE_DEFAULT NULL, kwh_total DECIMAL(12, 3) NULL, horas_marcha_ceros DECIMAL(10, 2) NULL,
                          tarifa_cop_kwh DECIMAL(12, 4) NULL);

    INSERT INTO #cm_res (lote_id, mes, estado_lote, horas, kwh, piezas, m2, costo_energia, calculado_en, desde, hasta, tramos, equipos, ceros,
                         equipos_lista, kwh_total, horas_marcha_ceros, tarifa_cop_kwh)
    SELECT g.lote_id, @mes, l.estado,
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
           tf.cop_kwh
    FROM (SELECT s.lote_id, MIN(s.ini) AS desde, MAX(s.fin) AS hasta, COUNT(*) AS tramos,
                 SUM(DATEDIFF_BIG(MILLISECOND, s.ini, s.fin)) / 3600000.0 AS horas
          FROM #cm_seg s GROUP BY s.lote_id) g
    JOIN v2.ProduccionLotes l ON l.lote_id = g.lote_id
    LEFT JOIN v2.Sistemas ss ON ss.sistema_id = l.sistema_id
    LEFT JOIN v2.Secciones sc ON sc.seccion_id = ss.seccion_id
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
    OUTER APPLY (SELECT TOP (1) cu.cop_kwh FROM v2.CostosUnitarios cu
                 JOIN v2.Catalogos cv ON cv.catalogo_id = cu.franja_catalogo_id AND cv.catalogo = 'FRANJA_TARIFA' AND cv.codigo = 'UNICA'
                 WHERE cu.planta_num = sc.planta_num AND cu.desde < @mes_sig AND (cu.hasta IS NULL OR cu.hasta >= @mes)
                 ORDER BY cu.desde DESC) tf;

    -- Entrega al llamador (sp_vx_produccion_lote_cerrar_v2 crea #corte_mes antes de llamar)
    IF OBJECT_ID(N'tempdb..#corte_mes') IS NOT NULL
        INSERT INTO #corte_mes (lote_id, mes, horas, kwh, piezas, m2, costo_energia, desde, hasta, tramos)
        SELECT r.lote_id, r.mes, r.horas, r.kwh, r.piezas, r.m2, r.costo_energia, r.desde, r.hasta, r.tramos FROM #cm_res r;

    -- Sello por equipo del mes (origen CORTE_MES): solo en el corte COMPLETO (@instante NULL)
    IF @instante IS NULL
    BEGIN
        BEGIN TRANSACTION;
        IF dbo.fn_vx_modo_demo_v2() = 1
            DELETE FROM v2.ProduccionLoteEquipo WHERE mes = @mes AND origen = 'CORTE_MES';
        INSERT INTO v2.ProduccionLoteEquipo (lote_id, mes, equipo_num, sistema_id, kwh, seg_marcha, arranques, ventanas, origen, sellado_en, hash)
        SELECT e.lote_id, @mes, e.equipo_num, e.sistema_id, e.kwh, e.seg_marcha, e.arranques, e.ventanas, 'CORTE_MES', @calc,
               HASHBYTES('SHA2_256', CONCAT_WS('|', e.lote_id, CONVERT(CHAR(10), @mes, 23), e.equipo_num, e.kwh, e.seg_marcha,
                                                    e.arranques, e.ventanas, CONVERT(VARCHAR(23), @calc, 126)))
        FROM #cm_eq e
        WHERE e.ventanas > 0
          AND NOT EXISTS (SELECT 1 FROM v2.ProduccionLoteEquipo pe WHERE pe.lote_id = e.lote_id AND pe.mes = @mes AND pe.equipo_num = e.equipo_num);
        COMMIT TRANSACTION;
    END

    IF @devolver = 1
        SELECT sx.codigo AS linea, l.codigo AS lote, r.estado_lote, r.mes, r.desde, r.hasta, r.horas, r.m2, r.kwh,
               r.equipos, r.ceros, r.costo_energia
        FROM #cm_res r
        JOIN v2.ProduccionLotes l ON l.lote_id = r.lote_id
        LEFT JOIN v2.Sistemas sx ON sx.sistema_id = l.sistema_id
        ORDER BY sx.codigo, r.desde;

    DROP TABLE #cm_seg; DROP TABLE #cm_pz; DROP TABLE #cm_eq; DROP TABLE #cm_res;
END
GO

SET NOEXEC OFF;
GO
