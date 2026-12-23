SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__produccion.obtener_detalle_lote.sql  (F07, esquema v2; version de R__sp_vx_produccion_lote_detalle.sql)
-- ESCRITA, SIN APLICAR. Detalle de un lote (lote inexistente: 50404). Mismos 6 resultados y orden: 1 cabecera, 2 tramos, 3 cajas, 4 movimientos sin cierre de tramo, 5 recuadros, 6 cierres.
-- Parametros iguales (@lote_id, @mes). Solo lectura.
-- CAMBIOS: ProduccionTramos + ProduccionTramoM2 -> produccion.CorridasLote (m2_primera.., m2_nota, m2_guardado_* en la fila); Lineas -> planta.Sistemas; Usuarios/Auditoria -> v2.
--   Cabecera: linea = Sistemas.numero, linea_id -> sistema_id, linea_codigo = Sistemas.codigo. Resultado 3 (cajas x CERO): cero_codigo, horas, ah, kwh, seg_marcha, arranques y rol_cero salen EXACTOS de produccion.calcular_corrida_por_cero;
--   piezas, m2, perdida y obstruido_s por caja (diarios) de produccion.calcular_corrida_por_caja. Requiere produccion.calcular_corrida_por_cero, produccion.lote_condicion,
--   produccion.totales_corrida, produccion.calcular_corrida_por_caja. REVERSA: DROP PROCEDURE produccion.obtener_detalle_lote;
-- CAMBIOS 23/12/2026 rendimiento (mismos resultados): las lecturas se leen una sola vez (#lec: solo los CEROS de la linea del lote, por rango de fechas) y de ahi salen los totales
--   (#tot, resultados 2 y 5) y el desglose por CERO (resultado 3); calcular_corrida_por_caja se llama una vez por tramo. OJO: las formulas son COPIA de produccion.calcular_corrida_en_vivo
--   + totales_corrida (#tot) y de produccion.calcular_corrida_por_cero (resultado 3); si cambia una, cambiar la otra.
-- ============================================================
CREATE OR ALTER PROCEDURE produccion.obtener_detalle_lote
    @lote_id INT,
    @mes DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM produccion.Lotes WHERE lote_id = @lote_id)
        THROW 50404, N'El lote no existe.', 1;

    SET @mes = ISNULL(@mes, CAST(DATEADD(HOUR, -5, SYSUTCDATETIME()) AS DATE));
    DECLARE @t1_inicio DATETIME2(3), @ult_fin DATETIME2(3);
    SELECT TOP (1) @t1_inicio = inicio_real FROM produccion.CorridasLote WHERE lote_id = @lote_id ORDER BY numero;
    SELECT TOP (1) @ult_fin = fin_real FROM produccion.CorridasLote WHERE lote_id = @lote_id ORDER BY numero DESC;

    SELECT l.lote_id, l.codigo, p.nombre AS producto, f.codigo AS formato, f.area_m2, ln.numero AS linea, l.estado,
           l.inicio_prog, l.fin_prog, l.m2_programados, l.adelantado, l.creado_en,
           uc.username AS creado_por,
           l.cancelado_en, ux.username AS cancelado_por, l.cancelado_nota,
           DATEDIFF(MINUTE, l.inicio_prog, @t1_inicio) AS atraso_inicio_min,
           CASE WHEN l.estado = 'TERMINADO' THEN DATEDIFF(MINUTE, l.fin_prog, @ult_fin) END AS atraso_fin_min,
           (SELECT TOP (1) o.codigo FROM produccion.Lotes o
            WHERE o.sistema_id = l.sistema_id AND o.estado = 'EN_PROCESO' AND o.lote_id <> l.lote_id) AS en_proceso_linea,
           (SELECT STRING_AGG(o.codigo, ', ') WITHIN GROUP (ORDER BY o.inicio_prog)
            FROM produccion.Lotes o
            WHERE o.sistema_id = l.sistema_id AND o.estado = 'PROGRAMADO' AND o.lote_id <> l.lote_id
              AND o.inicio_prog < l.inicio_prog) AS anteriores,
           l.sistema_id, ln.codigo AS linea_codigo, l.programa_id, l.m2_necesidad, l.m2_stock, l.umbral_pct, l.m2_esperados,
           l.duracion_estimada_h, l.fin_tentativo,
           lc.condicion, lc.estado_codigo, lc.estado_mostrado
    FROM produccion.Lotes l
    LEFT JOIN planta.Sistemas ln       ON ln.sistema_id = l.sistema_id
    LEFT JOIN produccion.lote_condicion(@mes) lc ON lc.lote_id = l.lote_id
    JOIN produccion.Productos p  ON p.producto_id = l.producto_id
    JOIN produccion.Formatos f   ON f.formato_id = l.formato_id
    LEFT JOIN seguridad.Usuarios uc ON uc.usuario_id = l.creado_por
    LEFT JOIN seguridad.Usuarios ux ON ux.usuario_id = l.cancelado_por
    WHERE l.lote_id = @lote_id;

    -- Lecturas del lote, una sola vez: solo los CEROS de los inversores de su linea, por rango de fechas (clave agrupada PK_v2_LectInv5)
    DECLARE @ahora DATETIME2(3) = CAST(SYSUTCDATETIME() AS DATETIME2(3));

    SELECT t.tramo_id, t.numero, l.sistema_id, t.area_m2, t.sellado_en, t.inicio_real AS ini,
           COALESCE(t.fin_real, CASE WHEN @ahora > t.inicio_real THEN @ahora ELSE t.inicio_real END) AS fin
    INTO #tr
    FROM produccion.CorridasLote t
    JOIN produccion.Lotes l ON l.lote_id = t.lote_id
    WHERE t.lote_id = @lote_id;

    DECLARE @desde DATETIME2(3), @hasta DATETIME2(3);
    SELECT @desde = MIN(ini), @hasta = DATEADD(MINUTE, 5, MAX(fin)) FROM #tr WHERE ini IS NOT NULL;

    SELECT iv.inversor_num, cj.caja_num, cj.sistema_id
    INTO #iv
    FROM red.Cajas cj
    JOIN red.Inversores iv ON iv.caja_num = cj.caja_num
    WHERE cj.sistema_id IN (SELECT sistema_id FROM #tr);

    SELECT t.tramo_id, li.inversor_num, v.caja_num, li.instante, li.equipo_num, li.energia_wh, li.seg_marcha, li.corr_prom_ca, li.arranques,
           CASE WHEN te.grupo = 'CERO' THEN 1 ELSE 0 END AS en_totales, CASE WHEN te.codigo LIKE 'CERO%' THEN 1 ELSE 0 END AS en_desglose
    INTO #lec
    FROM #tr t
    JOIN #iv v ON v.sistema_id = t.sistema_id
    JOIN red.LecturasInversor5Min li WITH (INDEX(PK_v2_LectInv5))
      ON li.inversor_num = v.inversor_num AND li.instante >= t.ini AND DATEADD(MINUTE, -5, li.instante) < t.fin
    JOIN planta.Equipos eq ON eq.equipo_num = li.equipo_num
    JOIN planta.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num AND (te.grupo = 'CERO' OR te.codigo LIKE 'CERO%')
    WHERE li.instante >= @desde AND li.instante < @hasta
    OPTION (KEEPFIXED PLAN, HASH JOIN);   -- plan fijo: sin esto se recompila en cada llamada (mas de 2 s)

    -- Totales por tramo, una sola vez (resultados 2 y 5): sellado = lo grabado; sin sellar = formula de calcular_corrida_en_vivo + totales_corrida sobre #lec
    CREATE TABLE #tot (tramo_id INT NOT NULL PRIMARY KEY, piezas_prom DECIMAL(14, 2) NULL, m2_prom DECIMAL(14, 4) NULL, perdida DECIMAL(14, 2) NULL,
                       obstruido_s DECIMAL(12, 4) NULL, horas DECIMAL(12, 4) NULL, ah DECIMAL(14, 4) NULL, kwh DECIMAL(12, 3) NULL);
    INSERT INTO #tot (tramo_id, piezas_prom, m2_prom, perdida, obstruido_s, horas, ah, kwh)
    SELECT t.tramo_id, t.piezas_prom, t.m2_prom, t.perdida, t.obstruido_s, t.horas, t.ah, t.kwh
    FROM produccion.CorridasLote t
    WHERE t.lote_id = @lote_id AND t.sellado_en IS NOT NULL;

    CREATE TABLE #f (tramo_id INT NOT NULL, caja_num SMALLINT NOT NULL, piezas DECIMAL(14, 2) NULL, obs_suma_ms DECIMAL(18, 2) NULL,
                     horas DECIMAL(12, 4) NULL, ah DECIMAL(14, 4) NULL, kwh DECIMAL(12, 3) NULL);
    -- un CERO doble motor da dos lecturas por ventana: kWh y A.h suman; la marcha es la mayor
    INSERT INTO #f (tramo_id, caja_num, horas, ah, kwh)
    SELECT w.tramo_id, w.caja_num, CAST(ISNULL(w.horas, 0) AS DECIMAL(12, 4)), CAST(ISNULL(w.ah, 0) AS DECIMAL(14, 4)), CAST(w.kwh AS DECIMAL(12, 3))
    FROM (SELECT q.tramo_id, q.equipo_num, q.caja_num, MIN(q.instante) AS mn, MAX(q.instante) AS ult,
                 SUM(q.wh) / 1000.0 AS kwh, SUM(q.seg) / 3600.0 AS horas, SUM(q.amp_seg) / 100.0 / 3600.0 AS ah
          FROM (SELECT li.tramo_id, li.equipo_num, li.caja_num, li.instante,
                       SUM(CAST(li.energia_wh AS BIGINT)) AS wh, MAX(CAST(li.seg_marcha AS BIGINT)) AS seg,
                       SUM(CAST(ISNULL(li.corr_prom_ca, 0) AS BIGINT) * li.seg_marcha) AS amp_seg
                FROM #lec li
                JOIN #tr t ON t.tramo_id = li.tramo_id AND t.sellado_en IS NULL
                WHERE li.en_totales = 1 AND li.instante < t.fin
                GROUP BY li.tramo_id, li.equipo_num, li.caja_num, li.instante) q
          GROUP BY q.tramo_id, q.equipo_num, q.caja_num) w
    JOIN #tr t ON t.tramo_id = w.tramo_id
    WHERE CASE WHEN DATEADD(MINUTE, 5, w.ult) > t.fin THEN t.fin ELSE CAST(DATEADD(MINUTE, 5, w.ult) AS DATETIME2(3)) END > CAST(w.mn AS DATETIME2(3))
    OPTION (KEEPFIXED PLAN, HASH JOIN);

    INSERT INTO #f (tramo_id, caja_num, piezas, obs_suma_ms, horas, ah)
    SELECT t.tramo_id, cj.caja_num, CAST(SUM(CAST(pn.piezas AS BIGINT)) AS DECIMAL(14, 2)),
           CAST(SUM(CAST(pn.obs_suma_ms AS BIGINT)) AS DECIMAL(18, 2)), 0, 0
    FROM #tr t
    JOIN red.Cajas cj ON cj.sistema_id = t.sistema_id AND cj.sensor_piezas = 1
    JOIN red.LecturasNodo5Min pn ON pn.caja_num = cj.caja_num AND pn.instante > t.ini AND pn.instante <= t.fin AND pn.piezas IS NOT NULL
    WHERE t.sellado_en IS NULL
    GROUP BY t.tramo_id, cj.caja_num
    OPTION (KEEPFIXED PLAN);

    INSERT INTO #tot (tramo_id, piezas_prom, m2_prom, obstruido_s, horas, ah, kwh)
    SELECT t.tramo_id, CAST(SUM(k.pz) AS DECIMAL(14, 2)), CAST(SUM(k.pz) * MAX(t.area_m2) AS DECIMAL(14, 4)),
           CAST(MAX(CASE WHEN k.pz > 0 THEN k.obs / k.pz / 1000.0 END) AS DECIMAL(12, 4)),
           CAST(SUM(k.horas) AS DECIMAL(12, 4)), CAST(SUM(k.ah) AS DECIMAL(14, 4)), CAST(SUM(k.kwh) AS DECIMAL(12, 3))
    FROM #tr t
    LEFT JOIN (SELECT f.tramo_id, f.caja_num, SUM(f.piezas) AS pz, SUM(f.obs_suma_ms) AS obs, SUM(f.horas) AS horas, SUM(f.ah) AS ah, SUM(f.kwh) AS kwh
               FROM #f f GROUP BY f.tramo_id, f.caja_num) k ON k.tramo_id = t.tramo_id
    WHERE t.sellado_en IS NULL
    GROUP BY t.tramo_id
    OPTION (KEEPFIXED PLAN);

    SELECT t.tramo_id, t.numero, f.codigo AS formato, t.area_m2,
           t.inicio_clic, ui.username AS inicio_por, t.inicio_nota, t.inicio_real, t.inicio_fuente,
           t.cierre_tipo, t.cierre_clic, uf.username AS cierre_por, t.cierre_nota, t.fin_real, t.fin_fuente,
           r.piezas_prom, r.m2_prom, r.perdida, r.obstruido_s, r.horas, r.ah,
           t.sellado_en, CONVERT(VARCHAR(64), t.hash, 2) AS hash,
           t.m2_primera, t.m2_segunda, t.m2_rotura, t.m2_nota, uq.username AS m2_por, t.m2_guardado_en AS m2_en,
           r.kwh, t.m2_tercera
    FROM produccion.CorridasLote t
    JOIN produccion.Formatos f ON f.formato_id = t.formato_id
    LEFT JOIN seguridad.Usuarios ui ON ui.usuario_id = t.inicio_por
    LEFT JOIN seguridad.Usuarios uf ON uf.usuario_id = t.cierre_por
    LEFT JOIN seguridad.Usuarios uq ON uq.usuario_id = t.m2_guardado_por
    LEFT JOIN #tot r ON r.tramo_id = t.tramo_id
    WHERE t.lote_id = @lote_id
    ORDER BY t.numero;

    -- cajas x CERO: horas, kWh, Ah, marcha, arranques y rol con la formula de produccion.calcular_corrida_por_cero (copia); piezas, m2, perdida y obstruido_s por caja (diarios) de produccion.calcular_corrida_por_caja
    SELECT t.tramo_id, x.caja_num, x.piezas, x.m2, x.perdida, x.obstruido_s
    INTO #caja
    FROM #tr t
    CROSS APPLY produccion.calcular_corrida_por_caja(t.tramo_id) x
    WHERE t.ini IS NOT NULL
    OPTION (KEEPFIXED PLAN);

    -- Rol del motor por intervalos [ini, fin): en cada cambio (desde o hasta) se busca una vez el movimiento vigente mas reciente, en vez de lectura por lectura
    WITH mv AS (
        SELECT me.equipo_num, me.inversor_num, me.desde, me.hasta, mo.funcion_motor_id
        FROM planta.MovimientosEquipo me
        JOIN mantenimiento.Motores mo ON mo.motor_id = me.motor_id
        WHERE me.inversor_num IN (SELECT inversor_num FROM #iv)
    ),
    pt AS (
        SELECT equipo_num, inversor_num, desde AS punto FROM mv
        UNION
        SELECT equipo_num, inversor_num, hasta FROM mv WHERE hasta IS NOT NULL
    )
    SELECT pt.equipo_num, pt.inversor_num, pt.punto AS ini,
           LEAD(pt.punto) OVER (PARTITION BY pt.equipo_num, pt.inversor_num ORDER BY pt.punto) AS fin, v.funcion_motor_id
    INTO #rol
    FROM pt
    OUTER APPLY (SELECT TOP (1) mv.funcion_motor_id FROM mv
                 WHERE mv.equipo_num = pt.equipo_num AND mv.inversor_num = pt.inversor_num
                   AND mv.desde <= pt.punto AND (mv.hasta IS NULL OR mv.hasta > pt.punto)
                 ORDER BY mv.desde DESC) v
    OPTION (KEEPFIXED PLAN);

    -- Ventanas completas (f = 1): se suman en enteros; solo las de los bordes de la corrida (borde = su instante) llevan fraccion f. Mismo resultado exacto, sin decimales por lectura
    WITH g AS (
        SELECT li.tramo_id, li.equipo_num, li.caja_num, r.funcion_motor_id, x.borde,
               SUM(CAST(ISNULL(li.energia_wh, 0) AS BIGINT)) AS wh, SUM(CAST(ISNULL(li.seg_marcha, 0) AS BIGINT)) AS seg,
               SUM(CAST(ISNULL(li.corr_prom_ca, 0) AS BIGINT) * ISNULL(li.seg_marcha, 0)) AS amp, SUM(CAST(ISNULL(li.arranques, 0) AS INT)) AS arr
        FROM #lec li
        JOIN #tr t ON t.tramo_id = li.tramo_id
        LEFT JOIN #rol r ON r.equipo_num = li.equipo_num AND r.inversor_num = li.inversor_num AND r.ini <= li.instante AND (r.fin IS NULL OR r.fin > li.instante)
        CROSS APPLY (SELECT CASE WHEN DATEADD(MINUTE, -5, li.instante) >= t.ini AND li.instante <= t.fin THEN NULL ELSE li.instante END AS borde) x
        WHERE li.en_desglose = 1 AND li.instante > t.ini
        GROUP BY li.tramo_id, li.equipo_num, li.caja_num, r.funcion_motor_id, x.borde
    ),
    s AS (
        SELECT g.tramo_id, g.equipo_num, g.caja_num, g.funcion_motor_id, g.wh * o.f AS wh, g.seg * o.f AS seg, g.amp * o.f AS amp, g.arr * o.f AS arr
        FROM g
        JOIN #tr t ON t.tramo_id = g.tramo_id
        CROSS APPLY (SELECT CASE WHEN g.borde IS NULL THEN CAST(1 AS DECIMAL(9, 6))
                                 ELSE CAST(DATEDIFF_BIG(MILLISECOND,
                                      CASE WHEN DATEADD(MINUTE, -5, g.borde) > t.ini THEN DATEADD(MINUTE, -5, g.borde) ELSE t.ini END,
                                      CASE WHEN g.borde < t.fin THEN g.borde ELSE t.fin END) / 300000.0 AS DECIMAL(9, 6)) END AS f) o
    ),
    c AS (
        SELECT s.tramo_id, t.numero, eq.codigo AS cero_codigo, s.caja_num, cj.codigo AS caja_codigo, cj.posicion, fm.codigo AS rol_cero,
               CAST(SUM(s.wh) / 1000.0 AS DECIMAL(12, 3))               AS kwh,
               CAST(SUM(s.seg) AS DECIMAL(14, 2))                       AS seg_marcha,
               CAST(SUM(s.seg) / 3600.0 AS DECIMAL(12, 4))              AS horas,
               CAST(SUM(s.amp) / 100.0 / 3600.0 AS DECIMAL(14, 4))      AS ah,
               CAST(ROUND(SUM(s.arr), 0) AS INT)                        AS arranques
        FROM s
        JOIN #tr t ON t.tramo_id = s.tramo_id
        JOIN planta.Equipos eq ON eq.equipo_num = s.equipo_num
        JOIN red.Cajas cj ON cj.caja_num = s.caja_num
        LEFT JOIN mantenimiento.FuncionesMotor fm ON fm.funcion_motor_id = s.funcion_motor_id AND fm.tipo_equipo_num = eq.tipo_equipo_num
        GROUP BY s.tramo_id, t.numero, s.equipo_num, eq.codigo, s.caja_num, cj.codigo, cj.posicion, fm.codigo
    )
    SELECT c.tramo_id, c.caja_codigo, c.posicion, c.cero_codigo,
           cc.piezas, cc.m2, cc.perdida, cc.obstruido_s, c.horas, c.ah,
           c.kwh, c.seg_marcha, c.arranques, CAST(c.rol_cero AS VARCHAR(9)) AS rol_cero
    FROM c
    LEFT JOIN #caja cc ON cc.tramo_id = c.tramo_id AND cc.caja_num = c.caja_num
    ORDER BY c.numero, c.posicion, c.cero_codigo, c.rol_cero DESC   -- rol: orden fijo entre los dos motores de un CERO (antes variaba)
    OPTION (KEEPFIXED PLAN, HASH JOIN);

    -- motivo = "LT-00001: nota" (produccion.cambiar_estado_lote)
    SELECT a.fecha, a.username, a.accion,
           CASE WHEN a.motivo LIKE l.codigo + ': %' THEN SUBSTRING(a.motivo, LEN(l.codigo) + 3, 1000) ELSE a.motivo END AS nota
    FROM seguridad.Auditoria a
    JOIN produccion.Lotes l ON l.lote_id = @lote_id AND a.entidad_id = l.codigo
    WHERE a.entidad = 'ProduccionLotes' AND a.resultado = 'EXITO'
      AND a.accion IN ('PROD_CANCELAR', 'PROD_FINALIZAR')
      AND JSON_VALUE(a.valor_anterior, '$.estado') IN ('PROGRAMADO', 'DETENIDO')
    ORDER BY a.fecha;

    -- 5) recuadros del lote (todos sus tramos, cualquier estado)
    SELECT CAST(l.m2_programados AS DECIMAL(14, 2))  AS m2_programados,
           CAST(SUM(r.piezas_prom) AS DECIMAL(14, 2)) AS piezas,
           CAST(SUM(r.m2_prom) AS DECIMAL(14, 4))     AS m2_sensor,
           CAST(SUM(t.m2_primera) AS DECIMAL(14, 2))  AS m2_primera,
           CAST(SUM(t.m2_segunda) AS DECIMAL(14, 2))  AS m2_segunda,
           CAST(SUM(t.m2_rotura) AS DECIMAL(14, 2))   AS m2_rotura,
           CAST(SUM(r.horas) AS DECIMAL(14, 4))       AS horas,
           CAST(SUM(r.ah) AS DECIMAL(16, 4))          AS ah,
           CAST(SUM(t.m2_tercera) AS DECIMAL(14, 2))  AS m2_tercera,
           CAST(SUM(r.kwh) AS DECIMAL(14, 3))         AS kwh
    FROM produccion.Lotes l
    LEFT JOIN produccion.CorridasLote t ON t.lote_id = l.lote_id
    LEFT JOIN #tot r ON r.tramo_id = t.tramo_id
    WHERE l.lote_id = @lote_id
    GROUP BY l.m2_programados;

    -- 6) cierres del lote; la version mas alta es la que vale
    SELECT c.version, c.corrige_motivo,
           c.m2_censado,
           c.m2_digitado_primera, c.m2_digitado_segunda, c.m2_digitado_tercera, c.m2_digitado_rotura,
           c.kwh_ceros, c.horas_marcha_ceros, c.ceros_usados, c.nota, u.username AS cerrado_por, c.cerrado_en
    FROM produccion.CierresLote c
    LEFT JOIN seguridad.Usuarios u ON u.usuario_id = c.cerrado_por
    WHERE c.lote_id = @lote_id
    ORDER BY c.version DESC;
END
GO

GO
