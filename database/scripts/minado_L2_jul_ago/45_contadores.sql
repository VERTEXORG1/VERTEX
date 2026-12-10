SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @seed INT = 20260701;
DECLARE @a UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin');
IF @a IS NULL THROW 50404, N'Falta el administrador.', 1;
-- (L2, por mes) kWh de inversores por linea y dia de Colombia (ventana (t0, t1], el dia D = D 05:00 UTC a D+1 05:00 UTC)
CREATE TABLE #dia (linea_id UNIQUEIDENTIFIER NOT NULL, dia DATE NOT NULL, wh BIGINT NOT NULL, PRIMARY KEY (linea_id, dia));
INSERT #dia SELECT c.linea_id, CAST(DATEADD(SECOND, -1, DATEADD(HOUR, -5, l.instante)) AS DATE), SUM(CAST(l.energia_wh AS BIGINT))
FROM dbo.LecturasInversor5min l JOIN dbo.Tomas t ON t.toma_num = l.toma_num JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
GROUP BY c.linea_id, CAST(DATEADD(SECOND, -1, DATEADD(HOUR, -5, l.instante)) AS DATE);
CREATE TABLE #sem (d DATE NOT NULL PRIMARY KEY, h DATE NOT NULL);
DECLARE @mes DATE = '$(MES)', @mfin DATE; SET @mfin = DATEADD(MONTH, 1, @mes);
INSERT #sem SELECT d, CASE WHEN DATEADD(DAY, 7, d) > @mfin THEN @mfin ELSE DATEADD(DAY, 7, d) END FROM (SELECT DATEADD(DAY, 7 * n, @mes) AS d FROM (VALUES (0), (1), (2), (3), (4)) v(n)) q WHERE d < @mfin;
IF NOT EXISTS (SELECT 1 FROM #dia WHERE dia >= @mes) THROW 50002, N'No hay lecturas del mes para calcular los contadores.', 1;
-- Contador de cada linea = kWh de inversores / cobertura (0,60-0,74 por linea + ruido semanal de +-3 %)
CREATE TABLE #zc (medidor_id INT NOT NULL, d DATE NOT NULL, h DATE NOT NULL, kwh DECIMAL(12, 1) NOT NULL, PRIMARY KEY (medidor_id, d));
INSERT #zc (medidor_id, d, h, kwh)
SELECT m.medidor_id, s.d, s.h,
       ROUND(ISNULL((SELECT SUM(x.wh) FROM #dia x WHERE x.linea_id = m.linea_id AND x.dia >= s.d AND x.dia < s.h), 0) / 1000.0
             / ((0.60 + (H(m.codigo, 7) % 15) / 100.0) + ((H(m.codigo, s.d) % 61) - 30) / 1000.0), 1)
FROM dbo.MedidoresEnergia m CROSS JOIN #sem s WHERE m.alcance = 'LINEA' AND m.activo = 1 AND m.linea_id = (SELECT linea_id FROM dbo.Lineas WHERE numero = 2);
INSERT #zc (medidor_id, d, h, kwh)
SELECT m.medidor_id, s.d, s.h, ROUND((SELECT SUM(c.kwh) FROM #zc c WHERE c.d = s.d AND c.medidor_id <> m.medidor_id) * (1.08 + (H(m.codigo, s.d) % 9) / 100.0), 1)
FROM dbo.MedidoresEnergia m CROSS JOIN #sem s WHERE m.alcance = 'PLANTA' AND m.activo = 1;
DECLARE @mid INT, @d DATE, @h DATE, @kwh DECIMAL(12, 1), @n INT = 0;
DECLARE cc CURSOR LOCAL FAST_FORWARD FOR SELECT medidor_id, d, h, kwh FROM #zc ORDER BY medidor_id, d;
OPEN cc; FETCH cc INTO @mid, @d, @h, @kwh;
WHILE @@FETCH_STATUS = 0
BEGIN
    IF NOT EXISTS (SELECT 1 FROM dbo.LecturasMedidorEnergia WHERE medidor_id = @mid AND periodo_desde = @d)
    BEGIN
        EXEC dbo.sp_vx_medidor_lectura_registrar @actor_id = @a, @medidor_id = @mid, @periodo_desde = @d, @periodo_hasta = @h, @kwh = @kwh, @fuente = 'MINADO',
             @motivo = N'Lectura semanal del contador (supuesto de demo, minado S3).';
        SET @n += 1;
    END
    FETCH cc INTO @mid, @d, @h, @kwh;
END
CLOSE cc; DEALLOCATE cc;
PRINT '# lecturas de contadores registradas ahora=' + CAST(@n AS VARCHAR(5));
