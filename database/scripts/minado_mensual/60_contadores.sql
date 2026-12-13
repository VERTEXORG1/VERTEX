-- 60_contadores.sql (minado mensual): contador semanal MED-Lx de la linea (energia), con sp_vx_medidor_lectura_registrar. Desde la primera semana que toca el rango minado: borra directo las lecturas del medidor con periodo_hasta posterior al inicio del rango y las siembra de nuevo
-- (semanas de 7 dias desde esa fecha, la ultima recortada al fin de los datos): kWh de las lecturas existentes / rendimiento del medidor. Una transaccion; el error se registra y sigue.
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
--#INCLUDE plan.inc.sql
--#INCLUDE errores_ini.inc.sql
DECLARE @a UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin'), @lid UNIQUEIDENTIFIER = (SELECT linea_id FROM dbo.Lineas WHERE numero = @lin);
IF @a IS NULL THROW 50404, N'Falta el administrador.', 1;
DECLARE @d0 DATE = CAST(DATEADD(HOUR, -5, @l0run) AS DATE), @mid INT, @d DATE, @h DATE, @kwh DECIMAL(12, 1), @n INT = 0, @from DATE;
BEGIN TRY
    SET @from = ISNULL((SELECT MIN(x.periodo_desde) FROM dbo.LecturasMedidorEnergia x JOIN dbo.MedidoresEnergia m ON m.medidor_id = x.medidor_id WHERE m.alcance = 'LINEA' AND m.activo = 1 AND m.linea_id = @lid AND x.periodo_hasta > @d0), @d0);
    CREATE TABLE #dia (dia DATE NOT NULL PRIMARY KEY, wh BIGINT NOT NULL);
    INSERT #dia SELECT CAST(DATEADD(SECOND, -1, DATEADD(HOUR, -5, l.instante)) AS DATE), SUM(CAST(l.energia_wh AS BIGINT)) FROM dbo.LecturasInversor5min l JOIN dbo.Tomas t ON t.toma_num = l.toma_num JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
        WHERE c.linea = @lin AND l.instante > DATEADD(HOUR, 5, CAST(@from AS DATETIME2(0))) GROUP BY CAST(DATEADD(SECOND, -1, DATEADD(HOUR, -5, l.instante)) AS DATE);
    CREATE TABLE #sem (d DATE NOT NULL PRIMARY KEY, h DATE NOT NULL);
    INSERT #sem SELECT d, CASE WHEN DATEADD(DAY, 7, d) > @dia1 THEN @dia1 ELSE DATEADD(DAY, 7, d) END FROM (SELECT DATEADD(DAY, 7 * (n - 1), @from) AS d FROM (SELECT TOP (40) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS n FROM sys.all_objects) q) w WHERE d < @dia1;
    CREATE TABLE #zc (medidor_id INT NOT NULL, d DATE NOT NULL, h DATE NOT NULL, kwh DECIMAL(12, 1) NOT NULL, PRIMARY KEY (medidor_id, d));
    INSERT #zc (medidor_id, d, h, kwh)
    SELECT m.medidor_id, s.d, s.h, ROUND(ISNULL((SELECT SUM(x.wh) FROM #dia x WHERE x.dia >= s.d AND x.dia < s.h), 0) / 1000.0 / ((0.60 + (H(m.codigo, 7) % 15) / 100.0) + ((H(m.codigo, s.d) % 61) - 30) / 1000.0), 1)
    FROM dbo.MedidoresEnergia m CROSS JOIN #sem s WHERE m.alcance = 'LINEA' AND m.activo = 1 AND m.linea_id = @lid;
    IF NOT EXISTS (SELECT 1 FROM #zc) PRINT '# AVISO 60: la linea no tiene medidor MED-L activo o no hay semanas que sembrar';
    ELSE
    BEGIN
        BEGIN TRAN;
        DELETE x FROM dbo.LecturasMedidorEnergia x JOIN dbo.MedidoresEnergia m ON m.medidor_id = x.medidor_id WHERE m.linea_id = @lid AND m.alcance = 'LINEA' AND x.periodo_desde >= @from;
        PRINT '# 60 lecturas de contador borradas desde ' + CONVERT(VARCHAR(10), @from) + ': ' + CAST(@@ROWCOUNT AS VARCHAR(4));
        DECLARE cc CURSOR LOCAL FAST_FORWARD FOR SELECT medidor_id, d, h, kwh FROM #zc ORDER BY medidor_id, d;
        OPEN cc; FETCH cc INTO @mid, @d, @h, @kwh;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            EXEC dbo.sp_vx_medidor_lectura_registrar @actor_id = @a, @medidor_id = @mid, @periodo_desde = @d, @periodo_hasta = @h, @kwh = @kwh, @fuente = 'MINADO', @motivo = N'Lectura semanal del contador (supuesto de demo, minado mensual).';
            SET @n += 1; FETCH cc INTO @mid, @d, @h, @kwh;
        END
        CLOSE cc; DEALLOCATE cc;
        COMMIT;
    END
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK;
    PRINT '# ERROR contador: ' + ERROR_MESSAGE();
    INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle) VALUES (N'LecturasMedidorEnergia', CONCAT(N'L', @lin, N'|', CONVERT(CHAR(7), @mes, 120)), CONVERT(CHAR(7), @mes, 120), @l0run, 'GUARDA_MINADO_L2', LEFT(CONCAT(N'Contador MED-L', @lin, N': ', ERROR_MESSAGE()), 400));
END CATCH
--#INCLUDE errores_fin.inc.sql
PRINT '# 60 lecturas de contador registradas: ' + CAST(@n AS VARCHAR(5));
