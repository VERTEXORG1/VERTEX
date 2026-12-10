-- 10_calendario_programa.sql (F07 · generador jul-ago · E1 y E2): calendario de lineas (planta 24/7: 4 activas, 2 apagadas por rotacion de 15 dias, L2/L4 -> L3/L5 -> L1/L6),
-- capacidades, programas de julio y agosto de UNA sola linea de tiempo por linea (lotes de 72 h + 6 h de cambio, 24/7; cada lote al programa del mes de su inicio, dec. 106:
-- el ultimo lote de julio continua en agosto) y una edicion reautenticada. Solo procedimientos sp_vx_*. Idempotente por tabla. Sin horario 06-22 ni domingos libres.
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @dp UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'director.produccion1');
IF @dp IS NULL THROW 50404, N'Falta director.produccion1 (bloque 1).', 1;
IF (SELECT COUNT(*) FROM dbo.Lineas WHERE numero BETWEEN 1 AND 6) <> 6 THROW 50404, N'Faltan lineas (bloque 1).', 1;
DECLARE @mot NVARCHAR(300) = N'Rotacion de lineas por programa (generador jul-ago)';
DECLARE @j1 DATETIME2(0) = '2026-07-01T05:00:00', @j10 DATETIME2(0) = '2026-07-10T05:00:00', @j25 DATETIME2(0) = '2026-07-25T05:00:00',
        @a9 DATETIME2(0) = '2026-08-09T05:00:00', @a24 DATETIME2(0) = '2026-08-24T05:00:00', @s1 DATETIME2(0) = '2026-09-01T05:00:00', @s8 DATETIME2(0) = '2026-09-08T05:00:00';
DECLARE @lid UNIQUEIDENTIFIER, @n INT, @ins DATETIME2(3) = '2026-06-20T15:00:00', @fmt NVARCHAR(30), @pz DECIMAL(7, 2);
-- Paso 1. Calendario
IF NOT EXISTS (SELECT 1 FROM dbo.CalendarioLineas WHERE origen = 'MINADO' AND desde < @s1 AND ISNULL(hasta, '9999-12-31') > @j1)
BEGIN
    SET @n = 1;
    WHILE @n <= 6
    BEGIN
        SET @lid = (SELECT linea_id FROM dbo.Lineas WHERE numero = @n);
        IF @n IN (2, 4)
        BEGIN
            EXEC dbo.sp_vx_calendario_lineas_guardar @actor_id = @dp, @linea_id = @lid, @desde = @j1, @estado = 'APAGADA_PROGRAMA', @motivo = @mot, @origen = 'MINADO';
            EXEC dbo.sp_vx_calendario_lineas_guardar @actor_id = @dp, @linea_id = @lid, @desde = @j10, @estado = 'ACTIVA', @motivo = @mot, @origen = 'MINADO';
            EXEC dbo.sp_vx_calendario_lineas_guardar @actor_id = @dp, @linea_id = @lid, @desde = @a9, @hasta = @a24, @estado = 'APAGADA_PROGRAMA', @motivo = @mot, @origen = 'MINADO';
        END
        ELSE
        BEGIN
            EXEC dbo.sp_vx_calendario_lineas_guardar @actor_id = @dp, @linea_id = @lid, @desde = @j1, @estado = 'ACTIVA', @motivo = @mot, @origen = 'MINADO';
            IF @n IN (3, 5)
            BEGIN
                EXEC dbo.sp_vx_calendario_lineas_guardar @actor_id = @dp, @linea_id = @lid, @desde = @j10, @hasta = @j25, @estado = 'APAGADA_PROGRAMA', @motivo = @mot, @origen = 'MINADO';
                EXEC dbo.sp_vx_calendario_lineas_guardar @actor_id = @dp, @linea_id = @lid, @desde = @a24, @hasta = @s8, @estado = 'APAGADA_PROGRAMA', @motivo = @mot, @origen = 'MINADO';
            END
            ELSE
                EXEC dbo.sp_vx_calendario_lineas_guardar @actor_id = @dp, @linea_id = @lid, @desde = @j25, @hasta = @a9, @estado = 'APAGADA_PROGRAMA', @motivo = @mot, @origen = 'MINADO';
        END
        SET @n += 1;
    END
END
PRINT '# calendario listo';
-- Paso 2. Capacidad por linea y formato (L1-L2 60x60 12 pz/min, L3-L4 45x45 18, L5-L6 30x60 20)
SET @n = 1;
WHILE @n <= 6
BEGIN
    SET @lid = (SELECT linea_id FROM dbo.Lineas WHERE numero = @n);
    SET @fmt = CASE WHEN @n <= 2 THEN N'60x60' WHEN @n <= 4 THEN N'45x45' ELSE N'30x60' END;
    SET @pz  = CASE WHEN @n <= 2 THEN 12 WHEN @n <= 4 THEN 18 ELSE 20 END;
    IF NOT EXISTS (SELECT 1 FROM dbo.CapacidadLineaFormato WHERE linea_id = @lid)
        EXEC dbo.sp_vx_capacidad_linea_formato_guardar @actor_id = @dp, @linea_id = @lid, @piezas_min = @pz, @formato = @fmt, @vigente_desde = '2026-07-01', @instante = @ins;
    SET @n += 1;
END
PRINT '# capacidades listas';
-- Paso 3. Lotes: una linea de tiempo por linea. Ventanas ACTIVA (UTC) de cada linea; lotes de 72 h, 6 h de cambio; cada ventana deja 8 h libres antes de apagarse
CREATE TABLE #v (linea INT, ini DATETIME2(0), fin DATETIME2(0));
INSERT #v VALUES (1, @j1, @j25), (1, @a9, @s8), (6, @j1, @j25), (6, @a9, @s8),
                 (2, @j10, @a9), (2, @a24, @s8), (4, @j10, @a9), (4, @a24, @s8),
                 (3, @j1, @j10), (3, @j25, @a24), (5, @j1, @j10), (5, @j25, @a24);
CREATE TABLE #l (linea INT, ini DATETIME2(0), fin DATETIME2(0), k INT);
DECLARE @ln INT, @vi DATETIME2(0), @vf DATETIME2(0), @li DATETIME2(0), @lf DATETIME2(0), @k INT = 0;
DECLARE cv CURSOR LOCAL FAST_FORWARD FOR SELECT linea, ini, fin FROM #v ORDER BY linea, ini;
OPEN cv; FETCH cv INTO @ln, @vi, @vf;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @li = DATEADD(HOUR, 1, @vi);
    WHILE @li < @s1 AND DATEDIFF(HOUR, @li, DATEADD(HOUR, -8, @vf)) >= 24
    BEGIN
        SET @lf = DATEADD(HOUR, 72, @li);
        IF @lf > DATEADD(HOUR, -8, @vf) SET @lf = DATEADD(HOUR, -8, @vf);
        SET @k += 1;
        INSERT #l VALUES (@ln, @li, @lf, @k);
        SET @li = DATEADD(HOUR, 6, @lf);
    END
    FETCH cv INTO @ln, @vi, @vf;
END
CLOSE cv; DEALLOCATE cv;
IF EXISTS (SELECT 1 FROM #l WHERE ini IS NULL OR fin IS NULL OR fin <= ini OR ini < @j1 OR ini >= @s1) THROW 50006, N'Programa: hora NULL o fuera de la ventana.', 1;
DECLARE @mes DATE, @mnext DATE, @filas NVARCHAR(MAX), @lanz DATE, @insp DATETIME2(0), @nl INT;
DECLARE @i INT = 0;
WHILE @i < 2
BEGIN
    SET @mes = CASE WHEN @i = 0 THEN '2026-07-01' ELSE '2026-08-01' END;
    SET @lanz = CASE WHEN @i = 0 THEN '2026-06-26' ELSE '2026-07-27' END;
    SET @insp = CASE WHEN @i = 0 THEN '2026-06-26T17:00:00' ELSE '2026-07-27T17:00:00' END;
    IF NOT EXISTS (SELECT 1 FROM dbo.ProgramasMensuales WHERE mes = @mes)
    BEGIN
        SET @filas = (
            SELECT ROW_NUMBER() OVER (ORDER BY l.linea, l.ini) AS fila,
                   CASE l.k % 4 WHEN 0 THEN N'Diamante' WHEN 1 THEN N'Granito' WHEN 2 THEN N'Marmol' ELSE N'Pizarra' END AS producto,
                   CASE WHEN l.linea <= 2 THEN N'60x60' WHEN l.linea <= 4 THEN N'45x45' ELSE N'30x60' END AS formato,
                   CAST(l.linea AS NVARCHAR(2)) AS linea,
                   FORMAT(DATEADD(HOUR, -5, l.ini), 'dd/MM/yyyy HH:mm') AS inicio,
                   FORMAT(DATEADD(HOUR, -5, l.fin), 'dd/MM/yyyy HH:mm') AS fin,
                   CAST(x.m2 AS NVARCHAR(20)) AS m2,
                   CAST(CAST(ROUND(x.m2 * 0.95, 0) AS INT) AS NVARCHAR(20)) AS m2_necesidad,
                   CAST(x.m2 - CAST(ROUND(x.m2 * 0.95, 0) AS INT) AS NVARCHAR(20)) AS m2_stock,
                   N'10' AS umbral_pct
            FROM #l l
            CROSS APPLY (SELECT CAST(ROUND(DATEDIFF(HOUR, l.ini, l.fin)
                         * CASE WHEN l.linea <= 2 THEN 12 * 0.36 WHEN l.linea <= 4 THEN 18 * 0.2025 ELSE 20 * 0.18 END * 60 * 0.85 / 1.10, 0) AS INT) AS m2) x   -- duracion = m2 / 1,10 / capacidad: cabe en la ventana
            WHERE DATEADD(HOUR, -5, l.ini) >= @mes AND DATEADD(HOUR, -5, l.ini) < DATEADD(MONTH, 1, @mes)
            ORDER BY l.linea, l.ini
            FOR JSON PATH);
        IF @filas IS NULL THROW 50006, N'Programa sin filas.', 1;
        EXEC dbo.sp_vx_produccion_programa_cargar @actor_id = @dp, @filas = @filas, @confirmar = 1, @mes = @mes, @fecha_lanzamiento = @lanz,
             @turnos_dia = 3, @horas_turno = 8, @rendimiento_pct = 85.00, @instante = @insp;
    END
    SET @i += 1;
END
SET @nl = (SELECT COUNT(*) FROM #l);
DECLARE @ncar INT = (SELECT COUNT(*) FROM dbo.ProduccionLotes l JOIN dbo.ProgramasMensuales p ON p.programa_id = l.programa_id WHERE p.mes IN ('2026-07-01', '2026-08-01'));
PRINT '# programas listos: lotes esperados=' + CAST(@nl AS VARCHAR(5)) + ' cargados=' + CAST(@ncar AS VARCHAR(5));
IF @ncar <> @nl
    THROW 50006, N'La carga del programa no dejo todos los lotes esperados.', 1;
-- Paso 4. Una edicion reautenticada de julio (15/07): el cliente reduce 10 % el primer lote de L1 que empieza despues del 16/07
DECLARE @pid INT = (SELECT programa_id FROM dbo.ProgramasMensuales WHERE mes = '2026-07-01');
IF NOT EXISTS (SELECT 1 FROM dbo.ProgramaMensualHistorial WHERE programa_id = @pid)
BEGIN
    DECLARE @cod VARCHAR(20), @m2 DECIMAL(14, 2), @stk DECIMAL(14, 2);
    SELECT TOP 1 @cod = codigo, @m2 = m2_programados, @stk = m2_stock FROM dbo.ProduccionLotes WHERE programa_id = @pid AND linea = 1 AND inicio_prog > '2026-07-16' ORDER BY inicio_prog;
    DECLARE @m2n DECIMAL(14, 2) = ROUND(@m2 * 0.90, 0);
    DECLARE @cambios NVARCHAR(MAX) = (SELECT @cod AS codigo, @m2n AS m2_programados, @m2n - @stk AS m2_necesidad FOR JSON PATH);
    EXEC dbo.sp_vx_programa_modificar @actor_id = @dp, @programa_id = @pid, @motivo = N'El cliente reduce el pedido: -10 % de m2 en el lote (generador jul-ago)', @cambios = @cambios, @instante = '2026-07-15T15:00:00';
END
PRINT '# edicion del programa lista';
