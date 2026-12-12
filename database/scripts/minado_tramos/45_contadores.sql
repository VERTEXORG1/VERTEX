-- 45_contadores.sql (minado de tramos): recalcula los medidores MED-Lx de las lineas con med = 1 en #lin (L2 y L3) desde TODAS las lecturas de sus tomas (CEROS + MT), como 45_contadores.sql de L3:
-- borra directo sus lecturas semanales con periodo_desde >= med_desde y las siembra de nuevo con sp_vx_medidor_lectura_registrar (misma cobertura 0,60-0,74 por contador y ruido semanal +-3 %). Parametro LINEA (1..6 | TODAS); TRAMO/DESDE/HASTA no aplican (es por linea).
-- Solo toca el medidor de SU linea; las demas lineas quedan intactas (00_conteo lo comprueba). Semanas y med_desde: plan.inc.sql.
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
--#INCLUDE plan.inc.sql
DECLARE @a UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin');
IF @a IS NULL THROW 50404, N'Falta el administrador.', 1;
CREATE TABLE #sel (linea INT NOT NULL PRIMARY KEY, linea_id UNIQUEIDENTIFIER NOT NULL, med_desde DATE NOT NULL);
INSERT #sel SELECT l.linea, ln.linea_id, l.med_desde FROM #lin l JOIN dbo.Lineas ln ON ln.numero = l.linea WHERE l.med = 1 AND (@s_lin = 'TODAS' OR l.linea = TRY_CAST(@s_lin AS INT));
IF NOT EXISTS (SELECT 1 FROM #sel) BEGIN PRINT '# 45 sin lineas con medidor por recalcular en el alcance'; RETURN; END
CREATE TABLE #dia (linea_id UNIQUEIDENTIFIER NOT NULL, dia DATE NOT NULL, wh BIGINT NOT NULL, PRIMARY KEY (linea_id, dia));
INSERT #dia SELECT c.linea_id, CAST(DATEADD(SECOND, -1, DATEADD(HOUR, -5, l.instante)) AS DATE), SUM(CAST(l.energia_wh AS BIGINT))
FROM dbo.LecturasInversor5min l JOIN dbo.Tomas t ON t.toma_num = l.toma_num JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id WHERE c.linea IN (SELECT linea FROM #sel)
GROUP BY c.linea_id, CAST(DATEADD(SECOND, -1, DATEADD(HOUR, -5, l.instante)) AS DATE);
CREATE TABLE #zc (medidor_id INT NOT NULL, d DATE NOT NULL, h DATE NOT NULL, kwh DECIMAL(12, 1) NOT NULL, PRIMARY KEY (medidor_id, d));
INSERT #zc (medidor_id, d, h, kwh)
SELECT m.medidor_id, s.d, s.h, ROUND(ISNULL((SELECT SUM(x.wh) FROM #dia x WHERE x.linea_id = m.linea_id AND x.dia >= s.d AND x.dia < s.h), 0) / 1000.0 / ((0.60 + (H(m.codigo, 7) % 15) / 100.0) + ((H(m.codigo, s.d) % 61) - 30) / 1000.0), 1)
FROM dbo.MedidoresEnergia m JOIN #sel z ON z.linea_id = m.linea_id JOIN #sem s ON s.linea = z.linea AND s.d >= z.med_desde WHERE m.alcance = 'LINEA' AND m.activo = 1;
DELETE x FROM dbo.LecturasMedidorEnergia x JOIN dbo.MedidoresEnergia m ON m.medidor_id = x.medidor_id JOIN #sel z ON z.linea_id = m.linea_id WHERE m.alcance = 'LINEA' AND x.periodo_desde >= z.med_desde;
PRINT '# 45 lecturas de medidor borradas (periodo_desde >= med_desde): ' + CAST(@@ROWCOUNT AS VARCHAR(4));
DECLARE @mid INT, @d DATE, @h DATE, @kwh DECIMAL(12, 1), @n INT = 0;
DECLARE cc CURSOR LOCAL FAST_FORWARD FOR SELECT medidor_id, d, h, kwh FROM #zc ORDER BY medidor_id, d;
OPEN cc; FETCH cc INTO @mid, @d, @h, @kwh;
WHILE @@FETCH_STATUS = 0
BEGIN
    IF NOT EXISTS (SELECT 1 FROM dbo.LecturasMedidorEnergia WHERE medidor_id = @mid AND periodo_desde = @d)
    BEGIN
        EXEC dbo.sp_vx_medidor_lectura_registrar @actor_id = @a, @medidor_id = @mid, @periodo_desde = @d, @periodo_hasta = @h, @kwh = @kwh, @fuente = 'MINADO',
             @motivo = N'Lectura semanal del contador recalculada con los motores de tramo (supuesto de demo).';
        SET @n += 1;
    END
    FETCH cc INTO @mid, @d, @h, @kwh;
END
CLOSE cc; DEALLOCATE cc;
PRINT '# 45 lecturas de contador registradas: ' + CAST(@n AS VARCHAR(5));
