-- 90_corte_mes.sql (minado de motores de tramo MT-xxx, L2 01/07-05/08 y L3 16/07-11/08): corte COMPLETO de produccion de julio y agosto de 2026
-- para que la energia de los MT entre en ProduccionLoteMes (kwh_total, costo) y en ProduccionLoteEquipo (origen CORTE_MES).
-- USO:  sqlcmd -S localhost -E -C -d VERTEX_PRUEBA -b -I -W -f 65001 -v CONFIRMAR=0 -i 90_corte_mes.sql   (simula: siempre ROLLBACK)
--       sqlcmd ... -v CONFIRMAR=1 -i 90_corte_mes.sql                                                     (aplica si 0 fallas)
-- (no hay :setvar aqui: el -v de la linea de comandos manda). Solo VERTEX_PRUEBA. No modifica ningun sp_vx_*.
-- Flujo: foto ANTES -> BEGIN TRAN -> sp_vx_produccion_corte_mes (jul y ago, @instante NULL, @devolver 0) -> foto DESPUES -> GUARDA -> COMPROBACION -> COMMIT/ROLLBACK.
-- NOTA: el sp borra y rehace ProduccionLoteMes del mes (todas las lineas) y las filas CORTE_MES de ProduccionLoteEquipo (modo demo). calculado_en,
--   sellado_en y hash cambian siempre (llevan la hora del corte); por eso NO se comparan. Todo lo demas debe quedar igual salvo lo permitido.
-- GUARDA (cualquier otra diferencia = FALLA y ROLLBACK):
--   ProduccionLoteMes, lotes de L2/L3: solo pueden cambiar kwh_total, costo_energia, calculado_en y -por entrar los MT- equipos y equipos_lista
--     (equipos no puede bajar; ceros, kwh de CEROS, horas, piezas, m2, fechas, tarifa, estado: iguales). Lotes de otras lineas: nada cambia.
--   ProduccionLoteEquipo: solo pueden aparecer/cambiar filas de equipos MT-% de lotes L2/L3; nada se pierde; el resto igual (sin sellado_en/hash).
-- COMPROBACION (por lote x mes de L2/L3, regla independiente que lee LecturasInversor5min -> Tomas -> CajasInversores.linea_id = linea del lote,
--   dentro de los trozos de tramo del lote en el mes de corte 05:00 UTC -> 05:00 UTC):
--   Se elige la regla sobre el ESTADO DESPUES y no sobre el delta, porque kwh_total ya podia incluir MT a 5 min antes del minado (el sp suma todo equipo con
--   lecturas): kwh_total_despues - kwh(CEROS) - suma(otros equipos no CERO y no MT) debe ser = suma kWh de los MT (tolerancia 1 %, minimo 0.01 kWh).
--   Se imprime tambien delta (despues - antes) y ya_incl = suma_mt - delta (MT que kwh_total ya traia), y el conteo de equipos con lecturas vs equipos.
--   razon = (kwh_total_despues - kwh_ceros - otros) / suma_mt   (1.000 = exacto).
-- Toda salida empieza por '# '.
SET NOCOUNT ON;
SET XACT_ABORT ON;
IF DB_NAME() <> N'VERTEX_PRUEBA' THROW 50000, N'# Solo VERTEX_PRUEBA.', 1;
IF '$(CONFIRMAR)' NOT IN ('0', '1') THROW 50001, N'# CONFIRMAR debe ser 0 (simula) o 1 (aplica): -v CONFIRMAR=0|1', 1;

DECLARE @demo BIT = dbo.fn_vx_modo_demo();
DECLARE @clave NVARCHAR(50) = ISNULL((SELECT TOP (1) CAST(valor AS NVARCHAR(50)) FROM dbo.ConfiguracionSistema WHERE clave = 'MODO_DEMO_SIN_SELLO'), N'(sin clave)');
PRINT '# 90 corte mes: CONFIRMAR=$(CONFIRMAR) fn_vx_modo_demo=' + CAST(@demo AS VARCHAR(1)) + ' MODO_DEMO_SIN_SELLO=' + @clave;
IF @demo = 0 PRINT '# AVISO: modo demo apagado; el sp no rehace las filas CORTE_MES de ProduccionLoteEquipo (los MT nuevos si se insertan, los sellados no se tocan).';

-- ---------- FOTO ANTES ----------
SELECT * INTO #a_lm FROM dbo.ProduccionLoteMes    WHERE mes IN ('2026-07-01', '2026-08-01');
SELECT * INTO #a_le FROM dbo.ProduccionLoteEquipo WHERE mes IN ('2026-07-01', '2026-08-01');
CREATE TABLE #o   (n INT IDENTITY(1, 1) PRIMARY KEY, txt NVARCHAR(400));
CREATE TABLE #dif (n INT IDENTITY(1, 1) PRIMARY KEY, txt NVARCHAR(400));
INSERT #o (txt)
SELECT N'# ANTES lm lote ' + l.codigo + N' L' + CAST(l.linea AS VARCHAR(3)) + N' ' + CONVERT(VARCHAR(7), a.mes, 120) + N' kwh=' + ISNULL(CAST(a.kwh AS VARCHAR(20)), 'NULL')
       + N' kwh_total=' + ISNULL(CAST(a.kwh_total AS VARCHAR(20)), 'NULL') + N' equipos=' + ISNULL(CAST(a.equipos AS VARCHAR(6)), 'NULL') + N' ceros=' + ISNULL(CAST(a.ceros AS VARCHAR(6)), 'NULL')
FROM #a_lm a JOIN dbo.ProduccionLotes l ON l.lote_id = a.lote_id WHERE l.linea IN (2, 3) ORDER BY l.codigo, a.mes;
DECLARE @i INT = 1, @t NVARCHAR(400);
WHILE 1 = 1 BEGIN SELECT @t = txt FROM #o WHERE n = @i; IF @@ROWCOUNT = 0 BREAK; PRINT @t; SET @i += 1; END
TRUNCATE TABLE #o;
DECLARE @a1 INT = (SELECT COUNT(*) FROM #a_lm), @a2 INT = (SELECT COUNT(*) FROM #a_le),
        @a3 INT = (SELECT COUNT(*) FROM #a_le a JOIN dbo.Equipos e ON e.equipo_id = a.equipo_id JOIN dbo.ProduccionLotes l ON l.lote_id = a.lote_id WHERE e.codigo LIKE 'MT-%' AND l.linea IN (2, 3));
PRINT '# ANTES filas ProduccionLoteMes=' + CAST(@a1 AS VARCHAR(9)) + ' ProduccionLoteEquipo=' + CAST(@a2 AS VARCHAR(9)) + ' (de ellas MT en L2/L3=' + CAST(@a3 AS VARCHAR(9)) + ')';

-- ---------- CORTE (dentro de transaccion) ----------
BEGIN TRAN;
EXEC dbo.sp_vx_produccion_corte_mes @mes = '2026-07-01', @devolver = 0;
EXEC dbo.sp_vx_produccion_corte_mes @mes = '2026-08-01', @devolver = 0;

-- ---------- FOTO DESPUES ----------
SELECT * INTO #d_lm FROM dbo.ProduccionLoteMes    WHERE mes IN ('2026-07-01', '2026-08-01');
SELECT * INTO #d_le FROM dbo.ProduccionLoteEquipo WHERE mes IN ('2026-07-01', '2026-08-01');
DECLARE @d1 INT = (SELECT COUNT(*) FROM #d_lm), @d2 INT = (SELECT COUNT(*) FROM #d_le);
PRINT '# DESPUES filas ProduccionLoteMes=' + CAST(@d1 AS VARCHAR(9)) + ' ProduccionLoteEquipo=' + CAST(@d2 AS VARCHAR(9));

-- ---------- GUARDA: ProduccionLoteMes ----------
INSERT #dif (txt) SELECT N'# DIF LM PERDIDA lote ' + CAST(a.lote_id AS VARCHAR(9)) + N' ' + CONVERT(VARCHAR(7), a.mes, 120)
FROM #a_lm a WHERE NOT EXISTS (SELECT 1 FROM #d_lm d WHERE d.lote_id = a.lote_id AND d.mes = a.mes);
INSERT #dif (txt) SELECT N'# DIF LM NUEVA lote ' + CAST(d.lote_id AS VARCHAR(9)) + N' ' + CONVERT(VARCHAR(7), d.mes, 120)
FROM #d_lm d WHERE NOT EXISTS (SELECT 1 FROM #a_lm a WHERE d.lote_id = a.lote_id AND d.mes = a.mes);
-- lotes L2/L3: columnas fijas (todas salvo kwh_total, costo_energia, calculado_en, equipos, equipos_lista)
INSERT #dif (txt) SELECT N'# DIF LM CAMBIO lote ' + l.codigo + N' L' + CAST(l.linea AS VARCHAR(3)) + N' ' + CONVERT(VARCHAR(7), a.mes, 120) + N' (columna fija distinta)'
FROM #a_lm a JOIN #d_lm d ON d.lote_id = a.lote_id AND d.mes = a.mes JOIN dbo.ProduccionLotes l ON l.lote_id = a.lote_id
WHERE l.linea IN (2, 3) AND NOT EXISTS (
  SELECT a.horas, a.kwh, a.piezas, a.m2, a.desde, a.hasta, a.tramos, a.ceros, a.horas_marcha_ceros, a.tarifa_cop_kwh, a.estado_lote
  INTERSECT SELECT d.horas, d.kwh, d.piezas, d.m2, d.desde, d.hasta, d.tramos, d.ceros, d.horas_marcha_ceros, d.tarifa_cop_kwh, d.estado_lote);
INSERT #dif (txt) SELECT N'# DIF LM EQUIPOS BAJA lote ' + l.codigo + N' ' + CONVERT(VARCHAR(7), a.mes, 120) + N' ' + CAST(a.equipos AS VARCHAR(6)) + N'->' + CAST(d.equipos AS VARCHAR(6))
FROM #a_lm a JOIN #d_lm d ON d.lote_id = a.lote_id AND d.mes = a.mes JOIN dbo.ProduccionLotes l ON l.lote_id = a.lote_id
WHERE l.linea IN (2, 3) AND ISNULL(d.equipos, 0) < ISNULL(a.equipos, 0);
-- otras lineas: todo igual salvo calculado_en
INSERT #dif (txt) SELECT N'# DIF LM CAMBIO lote ' + l.codigo + N' L' + ISNULL(CAST(l.linea AS VARCHAR(3)), '?') + N' ' + CONVERT(VARCHAR(7), a.mes, 120) + N' (linea fuera de L2/L3)'
FROM #a_lm a JOIN #d_lm d ON d.lote_id = a.lote_id AND d.mes = a.mes JOIN dbo.ProduccionLotes l ON l.lote_id = a.lote_id
WHERE l.linea NOT IN (2, 3) AND NOT EXISTS (
  SELECT a.horas, a.kwh, a.piezas, a.m2, a.costo_energia, a.desde, a.hasta, a.tramos, a.equipos, a.ceros, a.equipos_lista, a.kwh_total, a.horas_marcha_ceros, a.tarifa_cop_kwh, a.estado_lote
  INTERSECT SELECT d.horas, d.kwh, d.piezas, d.m2, d.costo_energia, d.desde, d.hasta, d.tramos, d.equipos, d.ceros, d.equipos_lista, d.kwh_total, d.horas_marcha_ceros, d.tarifa_cop_kwh, d.estado_lote);

-- ---------- GUARDA: ProduccionLoteEquipo (sin sellado_en ni hash) ----------
INSERT #dif (txt) SELECT N'# DIF LE PERDIDA lote ' + CAST(a.lote_id AS VARCHAR(9)) + N' ' + CONVERT(VARCHAR(7), a.mes, 120) + N' equipo_num ' + CAST(a.equipo_num AS VARCHAR(9)) + N' ' + a.origen
FROM #a_le a WHERE NOT EXISTS (SELECT 1 FROM #d_le d WHERE d.lote_id = a.lote_id AND d.mes = a.mes AND d.equipo_id = a.equipo_id AND d.origen = a.origen);
INSERT #dif (txt) SELECT N'# DIF LE NUEVA lote ' + CAST(d.lote_id AS VARCHAR(9)) + N' ' + CONVERT(VARCHAR(7), d.mes, 120) + N' ' + e.codigo + N' ' + d.origen + N' (no es MT de L2/L3)'
FROM #d_le d JOIN dbo.Equipos e ON e.equipo_id = d.equipo_id JOIN dbo.ProduccionLotes l ON l.lote_id = d.lote_id
WHERE NOT EXISTS (SELECT 1 FROM #a_le a WHERE d.lote_id = a.lote_id AND d.mes = a.mes AND d.equipo_id = a.equipo_id AND d.origen = a.origen)
  AND NOT (e.codigo LIKE 'MT-%' AND l.linea IN (2, 3));
INSERT #dif (txt) SELECT N'# DIF LE CAMBIO lote ' + CAST(d.lote_id AS VARCHAR(9)) + N' ' + CONVERT(VARCHAR(7), d.mes, 120) + N' ' + e.codigo + N' ' + d.origen + N' kwh ' + ISNULL(CAST(a.kwh AS VARCHAR(20)), 'NULL') + N'->' + ISNULL(CAST(d.kwh AS VARCHAR(20)), 'NULL')
FROM #d_le d JOIN #a_le a ON d.lote_id = a.lote_id AND d.mes = a.mes AND d.equipo_id = a.equipo_id AND d.origen = a.origen
JOIN dbo.Equipos e ON e.equipo_id = d.equipo_id JOIN dbo.ProduccionLotes l ON l.lote_id = d.lote_id
WHERE NOT (e.codigo LIKE 'MT-%' AND l.linea IN (2, 3))
  AND NOT EXISTS (SELECT a.equipo_num, a.linea_id, a.kwh, a.seg_marcha, a.arranques, a.ventanas INTERSECT SELECT d.equipo_num, d.linea_id, d.kwh, d.seg_marcha, d.arranques, d.ventanas);

DECLARE @n_dif INT = (SELECT COUNT(*) FROM #dif);
DECLARE @cambiadas INT =
    (SELECT COUNT(*) FROM #a_lm a JOIN #d_lm d ON d.lote_id = a.lote_id AND d.mes = a.mes
     WHERE NOT EXISTS (SELECT a.kwh_total, a.costo_energia, a.equipos, a.equipos_lista INTERSECT SELECT d.kwh_total, d.costo_energia, d.equipos, d.equipos_lista))
  + (SELECT COUNT(*) FROM #d_le d WHERE NOT EXISTS (SELECT 1 FROM #a_le a WHERE d.lote_id = a.lote_id AND d.mes = a.mes AND d.equipo_id = a.equipo_id AND d.origen = a.origen
        AND NOT EXISTS (SELECT a.equipo_num, a.linea_id, a.kwh, a.seg_marcha, a.arranques, a.ventanas INTERSECT SELECT d.equipo_num, d.linea_id, d.kwh, d.seg_marcha, d.arranques, d.ventanas)));
PRINT '# GUARDA diferencias no permitidas=' + CAST(@n_dif AS VARCHAR(9));
SET @i = 1;
WHILE @i <= 50 BEGIN SELECT @t = txt FROM #dif WHERE n = @i; IF @@ROWCOUNT = 0 BREAK; PRINT @t; SET @i += 1; END
IF @n_dif > 50 PRINT '# ... y ' + CAST(@n_dif - 50 AS VARCHAR(9)) + ' diferencias mas (solo se muestran 50)';

-- ---------- COMPROBACION independiente contra LecturasInversor5min ----------
CREATE TABLE #seg (lote_id INT NOT NULL, mes DATE NOT NULL, linea_id UNIQUEIDENTIFIER NOT NULL, ini DATETIME2(3) NOT NULL, fin DATETIME2(3) NOT NULL);
INSERT #seg (lote_id, mes, linea_id, ini, fin)
SELECT l.lote_id, m.mes, l.linea_id,
       CASE WHEN t.inicio_real > w.ini THEN t.inicio_real ELSE w.ini END,
       CASE WHEN COALESCE(t.fin_real, w.fin) < w.fin THEN COALESCE(t.fin_real, w.fin) ELSE w.fin END
FROM dbo.ProduccionTramos t
JOIN dbo.ProduccionLotes l ON l.lote_id = t.lote_id
CROSS JOIN (VALUES (CAST('2026-07-01' AS DATE)), (CAST('2026-08-01' AS DATE))) m (mes)
CROSS APPLY (SELECT DATEADD(HOUR, 5, CAST(m.mes AS DATETIME2(3))) AS ini, DATEADD(HOUR, 5, CAST(DATEADD(MONTH, 1, m.mes) AS DATETIME2(3))) AS fin) w
WHERE l.linea IN (2, 3) AND l.linea_id IS NOT NULL AND t.inicio_real IS NOT NULL
  AND t.inicio_real < w.fin AND COALESCE(t.fin_real, w.fin) > w.ini;
DELETE FROM #seg WHERE fin <= ini;

SELECT s.lote_id, s.mes,
       CAST(SUM(CASE WHEN eq.codigo LIKE 'MT-%' THEN CAST(ISNULL(li.energia_wh, 0) AS BIGINT) ELSE 0 END) / 1000.0 AS DECIMAL(14, 3)) AS suma_mt,
       CAST(SUM(CASE WHEN eq.codigo NOT LIKE 'MT-%' AND te.codigo <> 'CERO' THEN CAST(ISNULL(li.energia_wh, 0) AS BIGINT) ELSE 0 END) / 1000.0 AS DECIMAL(14, 3)) AS suma_otros,
       COUNT(DISTINCT li.equipo_num) AS n_equipos
INTO #w
FROM #seg s
JOIN dbo.CajasInversores cj        ON cj.linea_id = s.linea_id
JOIN dbo.Tomas tm                  ON tm.caja_id = cj.caja_id
JOIN dbo.LecturasInversor5min li   ON li.toma_num = tm.toma_num AND li.equipo_num IS NOT NULL AND li.instante >= s.ini AND li.instante < s.fin
JOIN dbo.Equipos eq                ON eq.equipo_num = li.equipo_num
JOIN dbo.TiposEquipo te            ON te.tipo_equipo_num = eq.tipo_equipo_num
GROUP BY s.lote_id, s.mes;

INSERT #o (txt)
SELECT N'# KWH ' + l.codigo + N' ' + CONVERT(VARCHAR(7), d.mes, 120)
       + N' delta=' + ISNULL(CAST(CAST(d.kwh_total - ISNULL(a.kwh_total, 0) AS DECIMAL(14, 3)) AS VARCHAR(24)), 'NULL')
       + N' suma_mt=' + CAST(ISNULL(w.suma_mt, 0) AS VARCHAR(24))
       + N' ya_incl=' + CAST(CAST(ISNULL(w.suma_mt, 0) - (d.kwh_total - ISNULL(a.kwh_total, 0)) AS DECIMAL(14, 3)) AS VARCHAR(24))
       + N' razon=' + ISNULL(CAST(CAST((d.kwh_total - ISNULL(d.kwh, 0) - ISNULL(w.suma_otros, 0)) / NULLIF(w.suma_mt, 0) AS DECIMAL(10, 4)) AS VARCHAR(24)), 'n/a')
       + N' equipos=' + CAST(ISNULL(d.equipos, 0) AS VARCHAR(6)) + N'/' + CAST(ISNULL(w.n_equipos, 0) AS VARCHAR(6))
       + CASE WHEN ABS(ISNULL(d.kwh_total, 0) - ISNULL(d.kwh, 0) - ISNULL(w.suma_otros, 0) - ISNULL(w.suma_mt, 0)) <= CASE WHEN 0.01 * ISNULL(w.suma_mt, 0) > 0.01 THEN 0.01 * ISNULL(w.suma_mt, 0) ELSE 0.01 END
               AND ISNULL(d.equipos, 0) = ISNULL(w.n_equipos, 0) THEN N' OK' ELSE N' FALLA' END
FROM #d_lm d
JOIN dbo.ProduccionLotes l ON l.lote_id = d.lote_id
LEFT JOIN #a_lm a ON a.lote_id = d.lote_id AND a.mes = d.mes
LEFT JOIN #w w    ON w.lote_id = d.lote_id AND w.mes = d.mes
WHERE l.linea IN (2, 3)
ORDER BY l.codigo, d.mes;
DECLARE @n_kwh INT = (SELECT COUNT(*) FROM #o), @n_kwh_falla INT = (SELECT COUNT(*) FROM #o WHERE txt LIKE N'% FALLA');
SET @i = 1;
WHILE 1 = 1 BEGIN SELECT @t = txt FROM #o WHERE n = @i; IF @@ROWCOUNT = 0 BREAK; PRINT @t; SET @i += 1; END

-- ---------- DECISION ----------
DECLARE @filas_lm INT = (SELECT COUNT(*) FROM #d_lm);
DECLARE @fallas INT = @n_dif + @n_kwh_falla;
DECLARE @accion VARCHAR(8) = CASE WHEN '$(CONFIRMAR)' = '1' AND @fallas = 0 THEN 'COMMIT' ELSE 'ROLLBACK' END;
IF @accion = 'COMMIT' BEGIN COMMIT TRAN; END ELSE BEGIN ROLLBACK TRAN; END
PRINT '# RESUMEN filas_lm=' + CAST(@filas_lm AS VARCHAR(9)) + ' cambiadas=' + CAST(@cambiadas AS VARCHAR(9)) + ' fallas=' + CAST(@fallas AS VARCHAR(9)) + ' accion=' + @accion;
