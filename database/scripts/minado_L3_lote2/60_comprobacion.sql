-- 60_comprobacion.sql (minado L3 lote 2): SOLO LECTURA. Comprobacion final (0 errores ABIERTOS, lote, piezas, regla del 30 %) y TABLA DE SEGUIMIENTO de siembras especiales. En «cuenta» (2 dias, sin cierre del lote) las comprobaciones del lote no aplican.
-- Los conteos de L3/L5/L6 antes/despues los compara corre.sh (00_conteo.sql). Solo lineas «#».
SET NOCOUNT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
--#INCLUDE plan.inc.sql
DECLARE @ab INT = (SELECT COUNT(*) FROM dbo.MinadoError WHERE Estado = 'ABIERTO');
SELECT '# COMPROBACION errores ABIERTOS (todo el minado) = ' + CAST(@ab AS VARCHAR(9)) + CASE WHEN @ab = 0 THEN '  OK' ELSE '  FALLA (ver lista)' END;
SELECT TOP (30) '# ABIERTO ' + e.Codigo + ' ' + f.Tabla + ' ' + f.Clave + ': ' + LEFT(e.Detalle, 160) FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId WHERE e.Estado = 'ABIERTO' ORDER BY e.Codigo;
SELECT '# COMPROBACION lote ' + l.codigo + ' estado=' + l.estado + ' inicio_real=' + ISNULL(CONVERT(VARCHAR(19), l.inicio_real, 120), 'NULL') + ' fin_real=' + ISNULL(CONVERT(VARCHAR(19), l.fin_real, 120), 'NULL') + ' (UTC)'
FROM dbo.ProduccionLotes l JOIN #plan p ON p.linea = l.linea AND p.ini = l.inicio_prog;
SELECT '# COMPROBACION piezas del nodo = ' + CAST(ISNULL(SUM(CAST(pn.piezas AS BIGINT)), 0) AS VARCHAR(12)) + ' (plan ' + CAST((SELECT pz FROM #plan) AS VARCHAR(12)) + ')'
FROM dbo.LecturasPiezasNodo pn JOIN dbo.CajasInversores c ON c.caja_id = pn.caja_id WHERE c.linea = @lin AND pn.instante > (SELECT ini FROM #plan) AND pn.instante <= (SELECT fin FROM #plan);
SELECT '# COMPROBACION lecturas sin fecha o fuera de rango = ' + CAST(COUNT(*) AS VARCHAR(9)) FROM dbo.LecturasInversor5min li JOIN dbo.Tomas tm ON tm.toma_num = li.toma_num JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id
WHERE cj.linea = @lin AND li.instante > @l0 AND (li.instante IS NULL OR li.instante > (SELECT fin FROM #plan));
-- % acumulado de la regla del 30 % (julio 01 en adelante) de los CEROS de L3 (en marcha y apagados)
;WITH w AS (SELECT eq.codigo AS cod, li.instante, CASE WHEN li.seg_marcha > 0 THEN 1 ELSE 0 END AS enc, CASE WHEN li.seg_marcha > 0 AND (li.temp_motor_prom_dc > 650 OR li.corr_prom_ca > 240) THEN 1 ELSE 0 END AS mk
            FROM dbo.LecturasInversor5min li JOIN dbo.Equipos eq ON eq.equipo_num = li.equipo_num JOIN dbo.Tomas tm ON tm.toma_num = li.toma_num JOIN dbo.CajasInversores c ON c.caja_id = tm.caja_id WHERE c.linea = @lin AND li.instante > @t0 AND eq.codigo LIKE 'CERO-%')
SELECT '# REGLA30 ' + cod + ' acumulado ' + CAST(CAST(SUM(mk) * 100.0 / NULLIF(SUM(enc), 0) AS DECIMAL(6, 2)) AS VARCHAR(10)) + ' % (' + CAST(SUM(mk) AS VARCHAR(9)) + ' de ' + CAST(SUM(enc) AS VARCHAR(9)) + ' registros en marcha)' + CASE WHEN SUM(mk) * 100.0 / NULLIF(SUM(enc), 0) >= 30 THEN '  CRUZA' ELSE '' END
FROM w GROUP BY cod HAVING SUM(enc) > 0 ORDER BY cod;
-- ===== TABLA DE SEGUIMIENTO de siembras especiales: fecha-hora Colombia | linea·lote | CERO | toma | tipo | detalle =====
SELECT '# SIEMBRA | fecha-hora Colombia | linea-lote | CERO | toma | tipo | detalle';
SELECT '# SIEMBRA | ' + CONVERT(VARCHAR(16), DATEADD(HOUR, -5, p.inicio), 120) + ' | L3-' + ISNULL((SELECT TOP (1) l.codigo FROM dbo.ProduccionLotes l JOIN #plan q ON q.linea = l.linea AND q.ini = l.inicio_prog), 'lote 2') + ' | (linea) | - | CAMBIO_REFERENCIA | paro conectado hasta '
     + CONVERT(VARCHAR(16), DATEADD(HOUR, -5, p.fin), 120) + ' Col, Cervino blanco a Solera (30x60), sin produccion'
FROM dbo.Paros p JOIN dbo.CausasParo cz ON cz.causa_id = p.causa_id AND cz.codigo = 'CAMBIO_REFERENCIA' WHERE p.alcance = 'LINEA' AND p.inicio = @l0;
SELECT '# SIEMBRA | ' + CONVERT(VARCHAR(16), DATEADD(HOUR, -5, MIN(li.instante)), 120) + ' | L3-lote 2 | ' + e.codigo + ' | ' + c.codigo + ' toma ' + CAST(MIN(t.numero) AS VARCHAR(2)) + ' | CERO_SOLO_SONDA | conectado y APAGADO: sin lecturas de inversor, solo sonda (identificacion del CERO); '
     + CAST(COUNT(*) AS VARCHAR(9)) + ' ventanas con sonda'
FROM dbo.LecturasInversor5min li JOIN dbo.Equipos e ON e.equipo_num = li.equipo_num JOIN dbo.Tomas t ON t.toma_num = li.toma_num JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
WHERE c.linea = @lin AND li.instante > @l0 AND e.codigo IN ('CERO-070', 'CERO-040', 'CERO-046', 'CERO-055') AND li.temp_motor_prom_dc IS NOT NULL AND li.corr_prom_ca IS NULL GROUP BY e.codigo, c.codigo ORDER BY e.codigo;
SELECT '# SIEMBRA | ' + CONVERT(VARCHAR(16), DATEADD(HOUR, -5, MIN(li.instante)), 120) + ' | L3-lote 2 | ' + e.codigo + ' | ' + c.codigo + ' toma ' + CAST(MIN(t.numero) AS VARCHAR(2)) + ' | ENTRADA_EN_MARCHA | primera lectura con motor en marcha (en julio estaba conectado y apagado)'
FROM dbo.LecturasInversor5min li JOIN dbo.Equipos e ON e.equipo_num = li.equipo_num JOIN dbo.Tomas t ON t.toma_num = li.toma_num JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
WHERE c.linea = @lin AND li.instante > @l0 AND li.seg_marcha > 0 AND e.codigo IN ('CERO-004', 'CERO-023', 'CERO-025') GROUP BY e.codigo, c.codigo ORDER BY e.codigo;
;WITH m AS (SELECT DISTINCT eq.codigo AS cod, li.instante, CASE WHEN li.temp_motor_prom_dc > 650 THEN 'T' ELSE 'C' END AS tp
            FROM dbo.LecturasInversor5min li JOIN dbo.Equipos eq ON eq.equipo_num = li.equipo_num JOIN dbo.Tomas tm ON tm.toma_num = li.toma_num JOIN dbo.CajasInversores c ON c.caja_id = tm.caja_id
            WHERE c.linea = @lin AND li.instante > @l0 AND li.seg_marcha > 0 AND (li.temp_motor_prom_dc > 650 OR li.corr_prom_ca > 240)),
     g AS (SELECT cod, tp, instante, DATEDIFF(MINUTE, '2000-01-01', instante) / 5 - ROW_NUMBER() OVER (PARTITION BY cod, tp ORDER BY instante) AS grp FROM m),
     i AS (SELECT cod, tp, MIN(instante) AS d, MAX(instante) AS h, COUNT(*) AS n FROM g GROUP BY cod, tp, grp)
SELECT '# SIEMBRA | ' + CONVERT(VARCHAR(16), DATEADD(HOUR, -5, DATEADD(MINUTE, -5, i.d)), 120) + ' | L3-lote 2 | ' + i.cod + ' | tomas ' + ISNULL((SELECT STRING_AGG(CAST(x.toma_num AS VARCHAR(4)), '/') FROM (SELECT DISTINCT li2.toma_num FROM dbo.LecturasInversor5min li2 JOIN dbo.Equipos e2 ON e2.equipo_num = li2.equipo_num WHERE e2.codigo = i.cod AND li2.instante = i.d) x), '?')
     + ' | ANOMALIA_LEVE_' + CASE i.tp WHEN 'T' THEN 'TEMPERATURA' ELSE 'SOBRECORRIENTE' END + ' | ' + CAST(i.n AS VARCHAR(4)) + ' ventanas de 5 min'
FROM i ORDER BY i.d, i.cod;
PRINT '# 60 comprobacion lista';
-- sello por equipo y avisos SIN_DATOS / SONDA de los 10 CEROS de L3
SELECT '# COMPROBACION sello ProduccionLoteEquipo ' + l.codigo + ' ' + CONVERT(VARCHAR(7), pe.mes, 120) + ' = ' + CAST(COUNT(*) AS VARCHAR(5)) + ' equipos, kwh=' + CAST(SUM(pe.kwh) AS VARCHAR(20))
FROM dbo.ProduccionLoteEquipo pe JOIN dbo.ProduccionLotes l ON l.lote_id = pe.lote_id WHERE l.codigo LIKE 'L3-2607-0%' GROUP BY l.codigo, pe.mes ORDER BY l.codigo, pe.mes;
SELECT '# COMPROBACION SIN_DATOS/SONDA de los 10 CEROS de L3 detectados desde el 16/07 13:00 = ' + CAST(COUNT(*) AS VARCHAR(5)) + CASE WHEN COUNT(*) = 0 THEN '  OK' ELSE '  FALLA (ver duda 3 del README)' END
FROM dbo.CambiosEstado c JOIN dbo.Equipos e ON e.equipo_id = c.equipo_id WHERE c.tipo IN ('SIN_DATOS', 'SONDA') AND c.detectado_en >= '2026-07-16T13:00:00' AND c.detectado_en < '2026-09-01T05:00:00' AND NOT (c.detectado_en = '2026-07-21T13:00:00' AND c.cerrado_en = '2026-07-16T13:00:00')   -- se excluyen los 9 falsos viejos (etapa 00)
  AND e.codigo IN ('CERO-059', 'CERO-008', 'CERO-065', 'CERO-004', 'CERO-023', 'CERO-025', 'CERO-070', 'CERO-040', 'CERO-046', 'CERO-055');
