-- 00_rango.sql: SOLO LECTURA. Imprime el rango que minaria la linea en este mes (ultimo dato = L0, fin = LF, lotes del plan) y conteos informativos.
SET NOCOUNT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
--#INCLUDE plan.inc.sql
SELECT '# RANGO L' + CAST(@lin AS VARCHAR(2)) + ' L0=' + FORMAT(@l0run, 'yyyyMMddHHmm') + ' LF=' + FORMAT(@lf, 'yyyyMMddHHmm') + ' LOTES=' + CAST((SELECT COUNT(*) FROM #lot) AS VARCHAR(4)) + ' CEROS_EN_MARCHA_SET=' + CAST((SELECT COUNT(DISTINCT cod) FROM #set) AS VARCHAR(4));
SELECT '# LOTE ' + cod + ' ' + producto + ' ' + formato + ' ' + CAST(CAST(m2 AS INT) AS VARCHAR(9)) + ' m2 cambio=' + cambio + '/' + CAST(cambio_min AS VARCHAR(4)) + ' min prev=' + CAST(prev AS VARCHAR(1)) + ' ' + CONVERT(VARCHAR(16), ini, 126) + ' -> ' + CONVERT(VARCHAR(16), fin, 126) FROM #lot ORDER BY seq;
