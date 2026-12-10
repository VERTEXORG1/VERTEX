-- 35_ajuste_relevos.sql (minado L2 jul-ago): 021 y 039 estaban sembrados en L2 (cajas C10 y C05) desde el 01/07 y la etapa 20 ya minada los hizo leer en el lote C desde el 05/08,
-- ANTES de su relevo (021 entra 18/08 16:00 UTC; 039 entra 22/08 16:00 UTC; ver #ingreso en plan_L2.inc.sql). Regla de sonda: el CERO de un lote es el que da lecturas por su sonda en la linea.
-- Este paso LIMPIA lo ya minado sin repetir 10-30: borra las lecturas, eventos, mediciones, sesiones y paros de 021/039 de sus tomas de siembra antes del relevo, y RECALCULA las piezas
-- del lote C en esas ventanas (menos CEROS en marcha: cada uno recibe su parte mayor, el total del lote vuelve a ser el del plan). No toca las tomas ni el historial (los usa la etapa 15).
-- En una corrida desde 00 la etapa 20 (ya corregida: #ingreso) no genera esas lecturas y este paso no encuentra nada (idempotente, 0 filas). Se corre solo: bash corre_L2.sh 35 (antes de 40).
-- Los lotes de captura (PaquetesAdquisicion/RegistrosOriginales) conservan las lecturas crudas originales como huella; no se tocan. Una transaccion con guarda de base y modo demo.
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
IF ISNULL(dbo.fn_vx_modo_demo(), 0) <> 1 THROW 50001, N'MODO_DEMO_SIN_SELLO no esta en 1: los disparadores «no borrar» no dejan limpiar.', 1;
DECLARE @seed INT = 20260701;
--#INCLUDE plan_L2.inc.sql
--#INCLUDE errores_ini.inc.sql
IF NOT EXISTS (SELECT 1 FROM dbo.LecturasInversor5min WHERE instante > @t0 AND instante <= @t1) THROW 50002, N'Faltan las lecturas (etapa 20).', 1;
CREATE TABLE #rel35 (equipo_id UNIQUEIDENTIFIER NOT NULL PRIMARY KEY, equipo_num SMALLINT NOT NULL, cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL, desde DATETIME2(0) NOT NULL);
INSERT #rel35 SELECT e.equipo_id, e.equipo_num, e.codigo, g.desde FROM #ingreso g JOIN dbo.Equipos e ON e.codigo = g.cod;
IF (SELECT COUNT(*) FROM #rel35) <> 2 THROW 50404, N'No estan 021 y 039 en Equipos.', 1;
-- tomas de siembra de cada uno (filas del historial que terminan en o antes del relevo: no son las del relevo)
CREATE TABLE #prev35 (equipo_num SMALLINT NOT NULL, toma_num SMALLINT NOT NULL, desde DATETIME2(0) NOT NULL, PRIMARY KEY (equipo_num, toma_num));
INSERT #prev35 SELECT DISTINCT r.equipo_num, tm.toma_num, r.desde FROM #rel35 r JOIN dbo.TomaInversorHistorial h ON h.equipo_id = r.equipo_id AND ISNULL(h.hasta, '9999-12-31') <= r.desde JOIN dbo.Tomas tm ON tm.toma_id = h.toma_id;
CREATE TABLE #cnt35 (orden INT IDENTITY(1, 1), tabla VARCHAR(40) NOT NULL, filas BIGINT NOT NULL);
DECLARE @C_lote INT = (SELECT l.lote_id FROM dbo.ProduccionLotes l JOIN #plan p ON p.ini = l.inicio_prog AND p.fin = l.fin_prog AND p.letra = 'C' WHERE l.linea = 2);
BEGIN TRAN;
-- 1) Sesiones y paros que terminaron antes del relevo (las que cruzan el relevo son del CERO ya en su toma nueva y se dejan)
SELECT s.sesion_id INTO #ses35 FROM dbo.SesionesMarcha s JOIN #prev35 p ON p.equipo_num = s.equipo_num AND p.toma_num = s.toma_num WHERE s.inicio > @t0 AND s.fin IS NOT NULL AND s.fin <= p.desde;
SELECT pa.paro_id INTO #par35 FROM dbo.Paros pa JOIN #rel35 r ON r.equipo_id = pa.equipo_id WHERE pa.inicio > @t0 AND pa.inicio < r.desde AND pa.fin IS NOT NULL AND pa.fin <= r.desde;
UPDATE dbo.SesionesMarcha SET paro_id = NULL WHERE sesion_id IN (SELECT sesion_id FROM #ses35) OR paro_id IN (SELECT paro_id FROM #par35);
UPDATE dbo.Paros SET sesion_id = NULL WHERE paro_id IN (SELECT paro_id FROM #par35) OR sesion_id IN (SELECT sesion_id FROM #ses35);
DELETE FROM dbo.CambiosEstado WHERE paro_id IN (SELECT paro_id FROM #par35); INSERT #cnt35 (tabla, filas) VALUES ('CambiosEstado', @@ROWCOUNT);
DELETE FROM dbo.Paros WHERE paro_id IN (SELECT paro_id FROM #par35); INSERT #cnt35 (tabla, filas) VALUES ('Paros', @@ROWCOUNT);
DELETE FROM dbo.SesionesMarcha WHERE sesion_id IN (SELECT sesion_id FROM #ses35); INSERT #cnt35 (tabla, filas) VALUES ('SesionesMarcha', @@ROWCOUNT);
-- 2) Lecturas crudas, eventos y mediciones de 021/039 en sus tomas de siembra antes del relevo
DELETE e FROM dbo.EventosInversor e JOIN #prev35 p ON p.equipo_num = e.equipo_num AND p.toma_num = e.toma_num WHERE e.instante > @t0 AND e.instante < p.desde; INSERT #cnt35 (tabla, filas) VALUES ('EventosInversor', @@ROWCOUNT);
DELETE li FROM dbo.LecturasInversor5min li JOIN #prev35 p ON p.equipo_num = li.equipo_num AND p.toma_num = li.toma_num WHERE li.instante > @t0 AND li.instante < p.desde; INSERT #cnt35 (tabla, filas) VALUES ('LecturasInversor5min', @@ROWCOUNT);
DELETE m FROM dbo.Mediciones m JOIN #rel35 r ON r.equipo_id = m.equipo_id WHERE m.event_time > @t0 AND m.event_time < r.desde AND m.provenance <> 'REAL'; INSERT #cnt35 (tabla, filas) VALUES ('Mediciones', @@ROWCOUNT);
-- 3) Piezas del lote C en las ventanas anteriores al ultimo relevo: se reparten de nuevo entre los CEROS que SI estaban en marcha (detectados por sonda)
CREATE TABLE #zE35 (t DATETIME2(0) NOT NULL, equipo_id UNIQUEIDENTIFIER NOT NULL, PRIMARY KEY (t, equipo_id));
INSERT #zE35 SELECT DISTINCT li.instante, eq.equipo_id
FROM dbo.LecturasInversor5min li JOIN dbo.Tomas tm ON tm.toma_num = li.toma_num JOIN dbo.CajasInversores c ON c.caja_id = tm.caja_id AND c.linea = 2
JOIN dbo.Equipos eq ON eq.equipo_num = li.equipo_num JOIN dbo.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num AND te.codigo = 'CERO'
WHERE li.instante > @C0 AND li.instante <= (SELECT MAX(desde) FROM #rel35) AND li.seg_marcha > 0 AND li.equipo_num IS NOT NULL;
UPDATE m SET valor = q.pz
FROM dbo.Mediciones m
JOIN (SELECT z.t, z.equipo_id, CAST(ROUND(1.0 * pl.pz / (DATEDIFF(MINUTE, pl.ini, pl.fin) / 5) / n.n, 6) AS DECIMAL(18, 6)) AS pz
      FROM #zE35 z JOIN #plan pl ON pl.letra = 'C' AND z.t > pl.ini AND z.t <= pl.fin
      CROSS APPLY (SELECT COUNT(*) AS n FROM #zE35 z2 WHERE z2.t = z.t) n) q ON q.equipo_id = m.equipo_id AND q.t = m.event_time
JOIN dbo.Variables v ON v.variable_id = m.variable_id AND v.codigo = 'PIEZAS'
WHERE m.provenance = 'SIMULADA' AND ABS(m.valor - q.pz) > 0.0000005;
INSERT #cnt35 (tabla, filas) VALUES ('Mediciones PIEZAS recalculadas', @@ROWCOUNT);
-- Guardas (no detienen; se registran): nada de 021/039 antes de su relevo en sus tomas de siembra, y las piezas del lote C suman el plan
INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle)
SELECT N'ProduccionLotes', CONVERT(NVARCHAR(100), @C_lote), '2026-08', CAST(@C0 AS DATETIME2(3)), 'GUARDA_MINADO_L2',
       LEFT(CONCAT(N'Lote C: quedan ', COUNT(*), N' lecturas de 021/039 en sus tomas de siembra antes del relevo.'), 400)
FROM dbo.LecturasInversor5min li JOIN #prev35 p ON p.equipo_num = li.equipo_num AND p.toma_num = li.toma_num WHERE li.instante > @t0 AND li.instante < p.desde HAVING COUNT(*) > 0;
INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle)
SELECT N'ProduccionLotes', CONVERT(NVARCHAR(100), @C_lote), '2026-08', CAST(@C0 AS DATETIME2(3)), 'GUARDA_MINADO_L2',
       LEFT(CONCAT(N'Lote C: las piezas minadas suman ', CAST(s.pz AS VARCHAR(30)), N' y el plan dice ', CAST(pl.pz AS VARCHAR(30)), N'.'), 400)
FROM (SELECT SUM(m.valor) AS pz FROM dbo.Mediciones m JOIN dbo.Variables v ON v.variable_id = m.variable_id AND v.codigo = 'PIEZAS' WHERE m.provenance = 'SIMULADA' AND m.event_time > @C0 AND m.event_time <= @C1) s
CROSS JOIN #plan pl WHERE pl.letra = 'C' AND ABS(ISNULL(s.pz, 0) - pl.pz) > 5;
COMMIT;
--#INCLUDE errores_fin.inc.sql
SELECT '# ' + c.tabla + ' = ' + CAST(c.filas AS VARCHAR(12)) FROM #cnt35 c ORDER BY c.orden;
PRINT '# ajuste de relevos 021/039 listo (si todo es 0, la etapa 20 ya corrio con el ajuste)';
