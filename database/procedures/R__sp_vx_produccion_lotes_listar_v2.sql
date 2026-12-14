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
-- CAMBIOS 14/12 rendimiento: totales (resultado 2) calculados en bloque con tablas temporales en vez de OUTER APPLY por corrida (ver abajo). El resultado 1 no cambia.
-- Requiere dbo.fn_vx_lote_condicion_v2 y (por logica espejo) dbo.fn_vx_produccion_tramo_resumen_v2 / _ceros_v2. REVERSA: DROP PROCEDURE dbo.sp_vx_produccion_lotes_listar_v2;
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

    -- Totales (resultado 2). CAMBIOS 14/12 rendimiento: antes OUTER APPLY dbo.fn_vx_produccion_tramo_resumen_v2 por corrida (la funcion
    -- se re-ejecutaba 71 veces con cardinalidades mal estimadas: sorts con derrame, ~15 s). Ahora las corridas SIN SELLAR se calculan
    -- en bloque (una pasada por LecturasInversor5min/LecturasNodo5min) con la MISMA formula de dbo.fn_vx_produccion_tramo_ceros_v2 +
    -- dbo.fn_vx_produccion_tramo_resumen_v2 (mismos casts por fila de CERO y por corrida); las selladas siguen leyendo lo grabado.
    DECLARE @now DATETIME2(3) = CAST(SYSUTCDATETIME() AS DATETIME2(3));

    CREATE TABLE #c (tramo_id INT NOT NULL PRIMARY KEY, sistema_id SMALLINT NOT NULL, area_m2 DECIMAL(9, 4) NULL,
                     ini DATETIME2(3) NULL, fin DATETIME2(3) NULL);
    INSERT INTO #c (tramo_id, sistema_id, area_m2, ini, fin)
    SELECT t.tramo_id, l.sistema_id, t.area_m2, t.inicio_real,
           COALESCE(t.fin_real, CASE WHEN @now > t.inicio_real THEN @now ELSE t.inicio_real END)
    FROM @l x
    JOIN v2.ProduccionLotes l ON l.lote_id = x.lote_id AND l.estado IN ('EN_PROCESO', 'TERMINADO')
    JOIN v2.CorridasLote t    ON t.lote_id = l.lote_id
    WHERE t.sellado_en IS NULL;

    -- Lecturas de CERO por (corrida, equipo, caja, instante): un CERO doble motor da dos lecturas por ventana (una por inversor)
    CREATE TABLE #q (tramo_id INT NOT NULL, equipo_num SMALLINT NOT NULL, caja_num SMALLINT NOT NULL, instante DATETIME2(6) NOT NULL,
                     wh BIGINT NULL, seg BIGINT NULL, amp_seg BIGINT NULL);
    INSERT INTO #q (tramo_id, equipo_num, caja_num, instante, wh, seg, amp_seg)
    SELECT c.tramo_id, li.equipo_num, cj.caja_num, li.instante,
           SUM(CAST(li.energia_wh AS BIGINT)),
           MAX(CAST(li.seg_marcha AS BIGINT)),
           SUM(CAST(ISNULL(li.corr_prom_ca, 0) AS BIGINT) * li.seg_marcha)
    FROM #c c
    JOIN v2.Cajas cj                  ON cj.sistema_id = c.sistema_id
    JOIN v2.Inversores iv             ON iv.caja_num = cj.caja_num
    JOIN v2.LecturasInversor5min li   ON li.inversor_num = iv.inversor_num AND li.equipo_num IS NOT NULL
                                     AND li.instante >= c.ini AND li.instante < c.fin
    JOIN v2.Equipos eq                ON eq.equipo_num = li.equipo_num
    JOIN v2.TiposEquipo te            ON te.tipo_equipo_num = eq.tipo_equipo_num AND te.grupo = 'CERO'
    WHERE c.ini IS NOT NULL
    GROUP BY c.tramo_id, li.equipo_num, cj.caja_num, li.instante;

    -- Filas de la corrida como las devuelve la funcion de CEROS: una por CERO y caja (casts iguales) + una de nodo por caja con sensor
    CREATE TABLE #f (tramo_id INT NOT NULL, caja_num SMALLINT NOT NULL, piezas DECIMAL(14, 2) NULL, obs_suma_ms DECIMAL(18, 2) NULL,
                     horas DECIMAL(12, 4) NULL, ah DECIMAL(14, 4) NULL, kwh DECIMAL(12, 3) NULL);
    INSERT INTO #f (tramo_id, caja_num, piezas, obs_suma_ms, horas, ah, kwh)
    SELECT w.tramo_id, w.caja_num, NULL, NULL,
           CAST(ISNULL(w.horas, 0) AS DECIMAL(12, 4)), CAST(ISNULL(w.ah, 0) AS DECIMAL(14, 4)), CAST(w.kwh AS DECIMAL(12, 3))
    FROM (SELECT q.tramo_id, q.equipo_num, q.caja_num, MIN(q.instante) AS mn, MAX(q.instante) AS ult,
                 SUM(q.wh) / 1000.0 AS kwh, SUM(q.seg) / 3600.0 AS horas, SUM(q.amp_seg) / 100.0 / 3600.0 AS ah
          FROM #q q
          GROUP BY q.tramo_id, q.equipo_num, q.caja_num) w
    JOIN #c c ON c.tramo_id = w.tramo_id
    WHERE CASE WHEN DATEADD(MINUTE, 5, w.ult) > c.fin THEN c.fin ELSE CAST(DATEADD(MINUTE, 5, w.ult) AS DATETIME2(3)) END
          > CAST(w.mn AS DATETIME2(3));

    INSERT INTO #f (tramo_id, caja_num, piezas, obs_suma_ms, horas, ah, kwh)
    SELECT c.tramo_id, cj.caja_num,
           CAST(SUM(CAST(pn.piezas AS BIGINT)) AS DECIMAL(14, 2)),
           CAST(SUM(CAST(pn.obs_suma_ms AS BIGINT)) AS DECIMAL(18, 2)),
           CAST(0 AS DECIMAL(12, 4)), CAST(0 AS DECIMAL(14, 4)), NULL
    FROM #c c
    JOIN v2.Cajas cj             ON cj.sistema_id = c.sistema_id AND cj.sensor_piezas = 1
    JOIN v2.LecturasNodo5min pn  ON pn.caja_num = cj.caja_num AND pn.instante > c.ini AND pn.instante <= c.fin
                                AND pn.piezas IS NOT NULL
    WHERE c.ini IS NOT NULL
    GROUP BY c.tramo_id, cj.caja_num;

    -- Resumen por corrida (misma formula de dbo.fn_vx_produccion_tramo_resumen_v2): sin sellar = calculado; sellada = lo grabado
    CREATE TABLE #r (tramo_id INT NOT NULL PRIMARY KEY, piezas_prom DECIMAL(14, 2) NULL, m2_prom DECIMAL(14, 4) NULL,
                     horas DECIMAL(12, 4) NULL, ah DECIMAL(14, 4) NULL, kwh DECIMAL(12, 3) NULL);
    INSERT INTO #r (tramo_id, piezas_prom, m2_prom, horas, ah, kwh)
    SELECT c.tramo_id,
           CAST(SUM(k.pz) AS DECIMAL(14, 2)),
           CAST(SUM(k.pz) * MAX(c.area_m2) AS DECIMAL(14, 4)),
           CAST(SUM(k.horas) AS DECIMAL(12, 4)),
           CAST(SUM(k.ah) AS DECIMAL(14, 4)),
           CAST(SUM(k.kwh) AS DECIMAL(12, 3))
    FROM #c c
    LEFT JOIN (SELECT f.tramo_id, f.caja_num, SUM(f.piezas) AS pz, SUM(f.horas) AS horas, SUM(f.ah) AS ah, SUM(f.kwh) AS kwh
               FROM #f f
               GROUP BY f.tramo_id, f.caja_num) k ON k.tramo_id = c.tramo_id
    GROUP BY c.tramo_id;
    INSERT INTO #r (tramo_id, piezas_prom, m2_prom, horas, ah, kwh)
    SELECT t.tramo_id, t.piezas_prom, t.m2_prom, t.horas, t.ah, t.kwh
    FROM @l x
    JOIN v2.ProduccionLotes l ON l.lote_id = x.lote_id AND l.estado IN ('EN_PROCESO', 'TERMINADO')
    JOIN v2.CorridasLote t    ON t.lote_id = l.lote_id
    WHERE t.sellado_en IS NOT NULL;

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
    LEFT JOIN #r r             ON r.tramo_id = t.tramo_id;
END
GO

SET NOEXEC OFF;
GO
