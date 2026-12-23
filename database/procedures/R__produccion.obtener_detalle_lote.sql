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
-- CAMBIOS 23/12/2026 rendimiento (mismos resultados): totales_corrida se calcula una sola vez por tramo (#tot, lo leen los resultados 2 y 5) y calcular_corrida_por_caja
--   una vez por tramo (#caja). El resultado 3 ya no llama a calcular_corrida_por_cero (su plan recorria toda red.LecturasInversor5Min): las lecturas se leen por rango de
--   fechas con PK_v2_LectInv5 (#lec). OJO: la formula por CERO del resultado 3 es COPIA de produccion.calcular_corrida_por_cero; si cambia una, cambiar la otra.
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

    -- totales por tramo, una sola vez (resultados 2 y 5); SELECT INTO conserva los tipos de la funcion
    SELECT t.tramo_id, r.piezas_prom, r.m2_prom, r.perdida, r.obstruido_s, r.horas, r.ah, r.kwh
    INTO #tot
    FROM produccion.CorridasLote t
    CROSS APPLY produccion.totales_corrida(t.tramo_id) r
    WHERE t.lote_id = @lote_id;
    CREATE CLUSTERED INDEX IX_tot ON #tot (tramo_id);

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
    DECLARE @ahora DATETIME2(3) = CAST(SYSUTCDATETIME() AS DATETIME2(3));

    SELECT t.tramo_id, t.numero, l.sistema_id, t.inicio_real AS ini, COALESCE(t.fin_real, @ahora) AS fin
    INTO #tr
    FROM produccion.CorridasLote t
    JOIN produccion.Lotes l ON l.lote_id = t.lote_id
    WHERE t.lote_id = @lote_id AND t.inicio_real IS NOT NULL;

    DECLARE @desde DATETIME2(3), @hasta DATETIME2(3);
    SELECT @desde = MIN(ini), @hasta = DATEADD(MINUTE, 5, MAX(fin)) FROM #tr;

    -- lecturas del lote, leidas una vez por rango de fechas (clave agrupada PK_v2_LectInv5)
    SELECT TOP (0) t.tramo_id, li.inversor_num, li.instante, li.equipo_num, li.energia_wh, li.seg_marcha, li.corr_prom_ca, li.arranques
    INTO #lec
    FROM #tr t
    CROSS JOIN red.LecturasInversor5Min li;

    IF EXISTS (SELECT 1 FROM #tr)
        INSERT INTO #lec (tramo_id, inversor_num, instante, equipo_num, energia_wh, seg_marcha, corr_prom_ca, arranques)
        SELECT t.tramo_id, li.inversor_num, li.instante, li.equipo_num, li.energia_wh, li.seg_marcha, li.corr_prom_ca, li.arranques
        FROM #tr t
        JOIN red.LecturasInversor5Min li WITH (INDEX(PK_v2_LectInv5))
          ON li.instante > t.ini AND DATEADD(MINUTE, -5, li.instante) < t.fin
        WHERE li.instante > @desde AND li.instante < @hasta AND li.equipo_num IS NOT NULL
        OPTION (RECOMPILE);

    -- piezas, m2, perdida y obstruido_s por caja: una vez por tramo
    SELECT t.tramo_id, x.caja_num, x.piezas, x.m2, x.perdida, x.obstruido_s
    INTO #caja
    FROM #tr t
    CROSS APPLY produccion.calcular_corrida_por_caja(t.tramo_id) x;

    WITH w AS (
        SELECT t.tramo_id, t.numero, eq.equipo_num, eq.codigo AS cero_codigo, cj.caja_num, cj.codigo AS caja_codigo, cj.posicion,
               fm.codigo AS rol_cero, o.f,
               CAST(ISNULL(li.energia_wh, 0) AS BIGINT) AS wh, CAST(ISNULL(li.seg_marcha, 0) AS BIGINT) AS seg,
               CAST(ISNULL(li.corr_prom_ca, 0) AS BIGINT) AS corr, CAST(ISNULL(li.arranques, 0) AS INT) AS arr
        FROM #tr t
        JOIN red.Cajas cj ON cj.sistema_id = t.sistema_id
        JOIN red.Inversores iv ON iv.caja_num = cj.caja_num
        JOIN #lec li ON li.tramo_id = t.tramo_id AND li.inversor_num = iv.inversor_num
        JOIN planta.Equipos eq ON eq.equipo_num = li.equipo_num
        JOIN planta.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num AND te.codigo LIKE 'CERO%'
        CROSS APPLY (SELECT CAST(DATEDIFF_BIG(MILLISECOND,
                            CASE WHEN DATEADD(MINUTE, -5, li.instante) > t.ini THEN DATEADD(MINUTE, -5, li.instante) ELSE t.ini END,
                            CASE WHEN li.instante < t.fin THEN li.instante ELSE t.fin END) / 300000.0 AS DECIMAL(9, 6)) AS f) o
        OUTER APPLY (SELECT TOP (1) mo.funcion_motor_id
                     FROM planta.MovimientosEquipo me
                     JOIN mantenimiento.Motores mo ON mo.motor_id = me.motor_id
                     WHERE me.equipo_num = eq.equipo_num AND me.inversor_num = li.inversor_num AND me.motor_id IS NOT NULL
                       AND me.desde <= li.instante AND (me.hasta IS NULL OR me.hasta > li.instante)
                     ORDER BY me.desde DESC) mv
        LEFT JOIN mantenimiento.FuncionesMotor fm ON fm.funcion_motor_id = mv.funcion_motor_id AND fm.tipo_equipo_num = eq.tipo_equipo_num
    ),
    c AS (
        SELECT w.tramo_id, w.numero, w.cero_codigo, w.caja_num, w.caja_codigo, w.posicion, w.rol_cero,
               CAST(SUM(w.wh * w.f) / 1000.0 AS DECIMAL(12, 3))               AS kwh,
               CAST(SUM(w.seg * w.f) AS DECIMAL(14, 2))                       AS seg_marcha,
               CAST(SUM(w.seg * w.f) / 3600.0 AS DECIMAL(12, 4))              AS horas,
               CAST(SUM(w.corr * w.seg * w.f) / 100.0 / 3600.0 AS DECIMAL(14, 4)) AS ah,
               CAST(ROUND(SUM(w.arr * w.f), 0) AS INT)                        AS arranques
        FROM w
        GROUP BY w.tramo_id, w.numero, w.equipo_num, w.cero_codigo, w.caja_num, w.caja_codigo, w.posicion, w.rol_cero
    )
    SELECT c.tramo_id, c.caja_codigo, c.posicion, c.cero_codigo,
           cc.piezas, cc.m2, cc.perdida, cc.obstruido_s, c.horas, c.ah,
           c.kwh, c.seg_marcha, c.arranques, CAST(c.rol_cero AS VARCHAR(9)) AS rol_cero
    FROM c
    LEFT JOIN #caja cc ON cc.tramo_id = c.tramo_id AND cc.caja_num = c.caja_num
    ORDER BY c.numero, c.posicion, c.cero_codigo, c.rol_cero DESC;   -- rol: orden fijo entre los dos motores de un CERO (antes variaba)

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
