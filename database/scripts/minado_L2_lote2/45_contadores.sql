-- 45_contadores.sql (minado L2 lote 2): lecturas semanales del contador de la linea (MED-L2) para 21/07 -> 06/08 (continua las 3 semanas ya registradas hasta el 21/07). Mismo supuesto de cobertura que L3/L5/L6
-- (kWh de inversores / cobertura 0,60-0,74 por contador + ruido semanal +-3 %). Procedimiento normal sp_vx_medidor_lectura_registrar. Idempotente (no repite un periodo_desde).
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
--#INCLUDE plan.inc.sql
DECLARE @a UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin');
IF @a IS NULL THROW 50404, N'Falta el administrador.', 1;
CREATE TABLE #dia (linea_id UNIQUEIDENTIFIER NOT NULL, dia DATE NOT NULL, wh BIGINT NOT NULL, PRIMARY KEY (linea_id, dia));
INSERT #dia SELECT c.linea_id, CAST(DATEADD(SECOND, -1, DATEADD(HOUR, -5, l.instante)) AS DATE), SUM(CAST(l.energia_wh AS BIGINT))
FROM dbo.LecturasInversor5min l JOIN dbo.Tomas t ON t.toma_num = l.toma_num JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id WHERE c.linea = @lin
GROUP BY c.linea_id, CAST(DATEADD(SECOND, -1, DATEADD(HOUR, -5, l.instante)) AS DATE);
CREATE TABLE #sem (d DATE NOT NULL PRIMARY KEY, h DATE NOT NULL);
INSERT #sem SELECT d, CASE WHEN DATEADD(DAY, 7, d) > @dia1 THEN @dia1 ELSE DATEADD(DAY, 7, d) END FROM (SELECT DATEADD(DAY, 7 * n, @dia0) AS d FROM (VALUES (0), (1), (2)) v(n)) q WHERE d < @dia1;
IF NOT EXISTS (SELECT 1 FROM #dia WHERE dia >= @dia0) THROW 50002, N'No hay lecturas para calcular los contadores.', 1;
CREATE TABLE #zc (medidor_id INT NOT NULL, d DATE NOT NULL, h DATE NOT NULL, kwh DECIMAL(12, 1) NOT NULL, PRIMARY KEY (medidor_id, d));
INSERT #zc (medidor_id, d, h, kwh)
SELECT m.medidor_id, s.d, s.h,
       ROUND(ISNULL((SELECT SUM(x.wh) FROM #dia x WHERE x.linea_id = m.linea_id AND x.dia >= s.d AND x.dia < s.h), 0) / 1000.0
             / ((0.60 + (H(m.codigo, 7) % 15) / 100.0) + ((H(m.codigo, s.d) % 61) - 30) / 1000.0), 1)
FROM dbo.MedidoresEnergia m CROSS JOIN #sem s WHERE m.alcance = 'LINEA' AND m.activo = 1 AND m.linea_id = (SELECT linea_id FROM dbo.Lineas WHERE numero = @lin);
DECLARE @mid INT, @d DATE, @h DATE, @kwh DECIMAL(12, 1), @n INT = 0;
DECLARE cc CURSOR LOCAL FAST_FORWARD FOR SELECT medidor_id, d, h, kwh FROM #zc ORDER BY medidor_id, d;
OPEN cc; FETCH cc INTO @mid, @d, @h, @kwh;
WHILE @@FETCH_STATUS = 0
BEGIN
    IF NOT EXISTS (SELECT 1 FROM dbo.LecturasMedidorEnergia WHERE medidor_id = @mid AND periodo_desde = @d)
    BEGIN
        EXEC dbo.sp_vx_medidor_lectura_registrar @actor_id = @a, @medidor_id = @mid, @periodo_desde = @d, @periodo_hasta = @h, @kwh = @kwh, @fuente = 'MINADO',
             @motivo = N'Lectura semanal del contador (supuesto de demo, minado L2 lote 2).';
        SET @n += 1;
    END
    FETCH cc INTO @mid, @d, @h, @kwh;
END
CLOSE cc; DEALLOCATE cc;
PRINT '# 45 lecturas de contador registradas ahora=' + CAST(@n AS VARCHAR(5));
