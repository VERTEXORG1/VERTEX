-- 15_relevos.sql (minado mensual): CEROS de las tomas, ANTES de las lecturas, con sp_vx_inversor_asignar_toma (historial de tomas), en orden de fecha:
--  C) al empezar cada cambio de lote: si faltan CEROS dobles o sencillos del tipo del producto, se traen del banco (DISPONIBLES: primero los que no tuvieron correctivo, luego los reparados) dentro de la parada (sale +5 min, entra +35/+55 min).
--     Doble faltante -> caja con las tomas 1 y 2 libres, o se saca al banco un sencillo que sobra. Sencillo faltante -> toma 1/2 libre. Los que sobran quedan conectados y apagados (solo sonda): no se tocan.
--  F) falla mayor (#falla): el CERO sale a tf +15 min y entra otro del banco de igual numero de motores a tf +65 min (misma toma/s). La orden correctiva la registra 40_mantenimiento.
-- Motivos con marca «MINADO MENSUAL: cambio entra <lote>» / «falla sale <cero>» / «falla entra (sale <cero>)»: plan.inc.sql y 40_mantenimiento los leen. Una transaccion por evento; el error se registra y sigue. DUDA: mecanica de dobles (@motor_codigo, @numero_en_caja) sin probar.
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
--#INCLUDE plan.inc.sql
--#INCLUDE errores_ini.inc.sql
DECLARE @a UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin'), @dis INT = (SELECT lugar_id FROM dbo.Lugares WHERE codigo = 'DISPONIBLES');
IF @a IS NULL OR @dis IS NULL THROW 50001, N'Falta admin o DISPONIBLES.', 1;
CREATE TABLE #rl_ev (t DATETIME2(0) NOT NULL, tipo CHAR(1) NOT NULL, seq INT NULL, cod VARCHAR(30) COLLATE DATABASE_DEFAULT NULL);
INSERT #rl_ev SELECT l.l0, 'C', l.seq, NULL FROM #lot l WHERE l.cambio_min > 0 AND l.l0 >= @l0run AND l.l0 < @lf
    AND NOT EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial h WHERE h.motivo LIKE N'MINADO MENSUAL: cambio entra %' + l.cod);
INSERT #rl_ev SELECT f.tf, 'F', NULL, f.cod FROM #falla f WHERE f.tf >= @l0run AND f.tf < @lf
    AND NOT EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial h WHERE h.motivo = CONCAT(N'MINADO MENSUAL: falla entra (sale ', f.cod, N')'));
DECLARE @t DATETIME2(0), @tipo CHAR(1), @seq INT, @cod VARCHAR(30), @nev INT = 0, @nop INT = 0;
DECLARE @lcod VARCHAR(20), @D INT, @S INT, @cm INT, @ts DATETIME2(0), @te DATETIME2(0), @sd INT, @ss INT, @b VARCHAR(30), @caja VARCHAR(8), @vic VARCHAR(30), @nm INT, @num TINYINT, @ser VARCHAR(30), @m1 VARCHAR(40), @mot VARCHAR(40), @mtv NVARCHAR(300), @mts NVARCHAR(300), @k INT;
DECLARE ce CURSOR LOCAL FAST_FORWARD FOR SELECT t, tipo, seq, cod FROM #rl_ev ORDER BY t;
OPEN ce; FETCH ce INTO @t, @tipo, @seq, @cod;
WHILE @@FETCH_STATUS = 0
BEGIN
    BEGIN TRY
    BEGIN TRAN;
    DROP TABLE IF EXISTS #mm_cur, #selc, #rl_rs;
    IF @tipo = 'C'
    BEGIN
        SELECT @lcod = l.cod, @D = p.dobles, @S = p.puestos - p.dobles, @cm = l.cambio_min FROM #lot l JOIN #prod p ON p.pid = l.pid WHERE l.seq = @seq;
        SET @ts = DATEADD(MINUTE, 5, @t); SET @te = DATEADD(MINUTE, CASE WHEN @cm <= 45 THEN 35 ELSE 55 END, @t); SET @mtv = CONCAT(N'MINADO MENSUAL: cambio entra ', @lcod);
        SELECT e.codigo AS cod, COUNT(*) AS n INTO #mm_cur FROM dbo.TomaInversorHistorial h JOIN dbo.Tomas tm ON tm.toma_id = h.toma_id JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id JOIN dbo.Equipos e ON e.equipo_id = h.equipo_id
        WHERE cj.linea = @lin AND h.hasta IS NULL AND e.codigo LIKE 'CERO-%' GROUP BY e.codigo;
        SELECT c.cod, c.n, ROW_NUMBER() OVER (PARTITION BY c.n ORDER BY ISNULL(pr.pri, 1), c.cod) AS rk INTO #selc FROM #mm_cur c LEFT JOIN (SELECT cod, CAST(0 AS INT) AS pri FROM #pri) pr ON pr.cod = c.cod;
        SET @sd = (SELECT COUNT(*) FROM #mm_cur WHERE n = 2); SET @ss = (SELECT COUNT(*) FROM #mm_cur WHERE n = 1);
        WHILE @sd < @D OR @ss < @S
        BEGIN
            SET @nm = CASE WHEN @sd < @D THEN 2 ELSE 1 END; SET @b = NULL; SET @caja = NULL; SET @vic = NULL; SET @num = NULL;
            SELECT TOP (1) @b = e.codigo FROM dbo.Equipos e JOIN dbo.EquiposCero z ON z.equipo_id = e.equipo_id JOIN dbo.vw_EquipoLugarVigente v ON v.equipo_codigo = e.codigo AND v.lugar_codigo = N'DISPONIBLES'
            WHERE e.activo = 1 AND e.revisar_antes_uso = 0 AND (SELECT COUNT(*) FROM dbo.EquipoMotorHistorial mh WHERE mh.equipo_id = e.equipo_id AND mh.fecha_fin IS NULL) = @nm
              AND NOT EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial h WHERE h.equipo_id = e.equipo_id AND h.hasta IS NULL)
            ORDER BY CASE WHEN EXISTS (SELECT 1 FROM dbo.IntervencionesMantenimiento im WHERE im.equipo_id = e.equipo_id AND im.clase = 'CORRECTIVO' AND im.estado = 'CERRADA') THEN 1 ELSE 0 END, e.codigo;
            IF @b IS NULL AND @lin <> 1   -- sin CERO del tipo en el banco: se trae de una linea APAGADA (L1; L4 antes de diciembre) por traslado, sale de su toma al banco y entra aqui
            BEGIN
                SELECT TOP (1) @b = e.codigo FROM dbo.Equipos e JOIN dbo.TomaInversorHistorial h ON h.equipo_id = e.equipo_id AND h.hasta IS NULL JOIN dbo.Tomas tm ON tm.toma_id = h.toma_id JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id
                WHERE e.codigo LIKE 'CERO-%' AND e.activo = 1 AND (cj.linea = 1 OR (cj.linea = 4 AND @t < '2026-12-01T05:00:00' AND @lin <> 4))
                  AND (SELECT COUNT(*) FROM dbo.EquipoMotorHistorial mh WHERE mh.equipo_id = e.equipo_id AND mh.fecha_fin IS NULL) = @nm
                  AND NOT EXISTS (SELECT 1 FROM dbo.LecturasInversor5min li WHERE li.equipo_num = e.equipo_num AND li.instante > DATEADD(DAY, -1, @t) AND li.seg_marcha > 0)
                ORDER BY cj.linea, e.codigo;
                WHILE @b IS NOT NULL AND EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial h JOIN dbo.Equipos e ON e.equipo_id = h.equipo_id WHERE e.codigo = @b AND h.hasta IS NULL)
                BEGIN
                    SELECT TOP (1) @caja = cj.codigo, @num = tm.numero, @ser = i.serie FROM dbo.TomaInversorHistorial h JOIN dbo.Equipos e ON e.equipo_id = h.equipo_id JOIN dbo.Tomas tm ON tm.toma_id = h.toma_id
                    JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id JOIN dbo.Inversores i ON i.inversor_id = h.inversor_id WHERE e.codigo = @b AND h.hasta IS NULL ORDER BY tm.numero DESC;
                    EXEC dbo.sp_vx_inversor_asignar_toma @actor_id = @a, @serie = @ser, @caja_codigo = @caja, @toma_numero = @num, @cero_codigo = NULL, @motivo = N'MINADO MENSUAL: traslado desde linea apagada', @desde = @ts, @silencioso = 1;
                END
                IF @b IS NOT NULL EXEC dbo.sp_vx_equipo_mover @actor_id = @a, @tipo_activo = 'EQUIPO', @activo_id = @b, @lugar_id = @dis, @nota = N'MINADO MENSUAL: traslado desde linea apagada', @desde = @ts;
                SET @caja = NULL; SET @num = NULL; SET @ser = NULL;
            END
            IF @b IS NULL BEGIN INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle) VALUES (N'ProduccionLotes', CONCAT(N'L', @lin, N'|', @lcod), CONVERT(CHAR(7), DATEADD(HOUR, -5, @t), 120), CAST(@t AS DATETIME2(3)), 'GUARDA_MINADO_L2', LEFT(CONCAT(N'Lote ', @lcod, N': no hay CERO de ', @nm, N' motor(es) en el banco para completar los puestos.'), 400)); BREAK; END
            IF @nm = 2
            BEGIN
                SELECT TOP (1) @caja = cj.codigo FROM dbo.CajasInversores cj WHERE cj.linea = @lin AND NOT EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial h JOIN dbo.Tomas tm ON tm.toma_id = h.toma_id JOIN dbo.Equipos e ON e.equipo_id = h.equipo_id
                       WHERE tm.caja_id = cj.caja_id AND tm.numero IN (1, 2) AND h.hasta IS NULL AND e.codigo LIKE 'CERO-%') ORDER BY cj.codigo;
                IF @caja IS NULL
                BEGIN   -- se saca al banco un sencillo que sobra, solo en su caja
                    SELECT TOP (1) @vic = s.cod, @caja = cj.codigo, @num = tm.numero, @ser = (SELECT TOP (1) i.serie FROM dbo.TomaInversorHistorial h2 JOIN dbo.Inversores i ON i.inversor_id = h2.inversor_id WHERE h2.toma_id = tm.toma_id ORDER BY h2.desde DESC)
                    FROM #selc s JOIN dbo.Equipos e ON e.codigo = s.cod JOIN dbo.TomaInversorHistorial h ON h.equipo_id = e.equipo_id AND h.hasta IS NULL JOIN dbo.Tomas tm ON tm.toma_id = h.toma_id JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id
                    WHERE s.n = 1 AND s.rk > @S AND NOT EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial h3 JOIN dbo.Tomas t3 ON t3.toma_id = h3.toma_id JOIN dbo.Equipos e3 ON e3.equipo_id = h3.equipo_id WHERE t3.caja_id = cj.caja_id AND t3.numero IN (1, 2) AND h3.hasta IS NULL AND e3.codigo LIKE 'CERO-%' AND e3.codigo <> s.cod)
                    ORDER BY s.rk DESC;
                    IF @vic IS NULL BEGIN INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle) VALUES (N'ProduccionLotes', CONCAT(N'L', @lin, N'|', @lcod), CONVERT(CHAR(7), DATEADD(HOUR, -5, @t), 120), CAST(@t AS DATETIME2(3)), 'GUARDA_MINADO_L2', LEFT(CONCAT(N'Lote ', @lcod, N': no hay caja libre para un CERO doble.'), 400)); BREAK; END
                    EXEC dbo.sp_vx_inversor_asignar_toma @actor_id = @a, @serie = @ser, @caja_codigo = @caja, @toma_numero = @num, @cero_codigo = NULL, @motivo = N'MINADO MENSUAL: cambio sale (sobra, al banco)', @desde = @ts, @silencioso = 1;
                    EXEC dbo.sp_vx_equipo_mover @actor_id = @a, @tipo_activo = 'EQUIPO', @activo_id = @vic, @lugar_id = @dis, @nota = N'MINADO MENSUAL: sobra en el cambio de lote, al banco', @desde = @ts;
                    DELETE FROM #selc WHERE cod = @vic; SET @ss -= 1; SET @nop += 1;
                END
                SET @k = 1;
                WHILE @k <= 2
                BEGIN
                    SELECT @mot = MAX(q.codigo) FROM (SELECT m.codigo, ROW_NUMBER() OVER (ORDER BY mh.funcion_motor_id, m.codigo) AS r FROM dbo.EquipoMotorHistorial mh JOIN dbo.Motores m ON m.motor_id = mh.motor_id
                                                      WHERE mh.equipo_id = (SELECT equipo_id FROM dbo.Equipos WHERE codigo = @b) AND mh.fecha_fin IS NULL) q WHERE q.r = @k;
                    SELECT @ser = (SELECT TOP (1) i.serie FROM dbo.TomaInversorHistorial h2 JOIN dbo.Tomas tm ON tm.toma_id = h2.toma_id JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id JOIN dbo.Inversores i ON i.inversor_id = h2.inversor_id WHERE cj.codigo = @caja AND tm.numero = @k ORDER BY h2.desde DESC);
                    EXEC dbo.sp_vx_inversor_asignar_toma @actor_id = @a, @serie = @ser, @caja_codigo = @caja, @toma_numero = @k, @cero_codigo = @b, @motivo = @mtv, @confirmar_traslado = 1, @desde = @te, @silencioso = 1, @motor_codigo = @mot, @numero_en_caja = @k;
                    SET @k += 1; SET @nop += 1;
                END
                SET @sd += 1;
            END
            ELSE
            BEGIN
                SELECT TOP (1) @caja = cj.codigo, @num = tm.numero, @ser = (SELECT TOP (1) i.serie FROM dbo.TomaInversorHistorial h2 JOIN dbo.Inversores i ON i.inversor_id = h2.inversor_id WHERE h2.toma_id = tm.toma_id ORDER BY h2.desde DESC)
                FROM dbo.Tomas tm JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id WHERE cj.linea = @lin AND tm.numero IN (1, 2)
                  AND NOT EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial h WHERE h.toma_id = tm.toma_id AND h.hasta IS NULL AND h.equipo_id IS NOT NULL)
                  AND EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial h2 WHERE h2.toma_id = tm.toma_id) ORDER BY cj.codigo, tm.numero;
                IF @caja IS NULL BEGIN INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle) VALUES (N'ProduccionLotes', CONCAT(N'L', @lin, N'|', @lcod), CONVERT(CHAR(7), DATEADD(HOUR, -5, @t), 120), CAST(@t AS DATETIME2(3)), 'GUARDA_MINADO_L2', LEFT(CONCAT(N'Lote ', @lcod, N': no hay toma libre para un CERO sencillo.'), 400)); BREAK; END
                EXEC dbo.sp_vx_inversor_asignar_toma @actor_id = @a, @serie = @ser, @caja_codigo = @caja, @toma_numero = @num, @cero_codigo = @b, @motivo = @mtv, @confirmar_traslado = 1, @desde = @te, @silencioso = 1;
                SET @ss += 1; SET @nop += 1;
            END
        END
    END
    ELSE
    BEGIN   -- falla: el CERO @cod sale y entra otro del banco con el mismo numero de motores, en la misma/s toma/s
        SET @ts = DATEADD(MINUTE, 15, @t); SET @te = DATEADD(MINUTE, 65, @t); SET @mtv = CONCAT(N'MINADO MENSUAL: falla entra (sale ', @cod, N')'); SET @mts = CONCAT(N'MINADO MENSUAL: falla sale ', @cod);
        SELECT tm.numero, cj.codigo AS caja, (SELECT TOP (1) i.serie FROM dbo.TomaInversorHistorial h2 JOIN dbo.Inversores i ON i.inversor_id = h2.inversor_id WHERE h2.toma_id = tm.toma_id ORDER BY h2.desde DESC) AS serie, ROW_NUMBER() OVER (ORDER BY tm.numero) AS r
        INTO #rl_rs FROM dbo.TomaInversorHistorial h JOIN dbo.Tomas tm ON tm.toma_id = h.toma_id JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id JOIN dbo.Equipos e ON e.equipo_id = h.equipo_id WHERE e.codigo = @cod AND h.hasta IS NULL AND cj.linea = @lin;
        SET @nm = (SELECT COUNT(*) FROM #rl_rs);
        IF @nm = 0 THROW 50006, N'El CERO de la falla no esta en una toma de la linea.', 1;
        SET @b = NULL;
        SELECT TOP (1) @b = e.codigo FROM dbo.Equipos e JOIN dbo.EquiposCero z ON z.equipo_id = e.equipo_id JOIN dbo.vw_EquipoLugarVigente v ON v.equipo_codigo = e.codigo AND v.lugar_codigo = N'DISPONIBLES'
        WHERE e.activo = 1 AND e.revisar_antes_uso = 0 AND (SELECT COUNT(*) FROM dbo.EquipoMotorHistorial mh WHERE mh.equipo_id = e.equipo_id AND mh.fecha_fin IS NULL) = @nm
          AND NOT EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial h WHERE h.equipo_id = e.equipo_id AND h.hasta IS NULL)
        ORDER BY CASE WHEN EXISTS (SELECT 1 FROM dbo.IntervencionesMantenimiento im WHERE im.equipo_id = e.equipo_id AND im.clase = 'CORRECTIVO' AND im.estado = 'CERRADA') THEN 1 ELSE 0 END, e.codigo;
        IF @b IS NULL THROW 50006, N'No hay CERO en el banco para relevar la falla.', 1;
        SET @k = 1;
        WHILE @k <= @nm
        BEGIN
            SELECT @caja = caja, @num = numero, @ser = serie FROM #rl_rs WHERE r = @k;
            EXEC dbo.sp_vx_inversor_asignar_toma @actor_id = @a, @serie = @ser, @caja_codigo = @caja, @toma_numero = @num, @cero_codigo = NULL, @motivo = @mts, @desde = @ts, @silencioso = 1;
            SET @k += 1;
        END
        SET @k = 1;
        WHILE @k <= @nm
        BEGIN
            SELECT @caja = caja, @num = numero, @ser = serie FROM #rl_rs WHERE r = @k;
            SET @mot = NULL;
            IF @nm = 2 SELECT @mot = MAX(q.codigo) FROM (SELECT m.codigo, ROW_NUMBER() OVER (ORDER BY mh.funcion_motor_id, m.codigo) AS r FROM dbo.EquipoMotorHistorial mh JOIN dbo.Motores m ON m.motor_id = mh.motor_id WHERE mh.equipo_id = (SELECT equipo_id FROM dbo.Equipos WHERE codigo = @b) AND mh.fecha_fin IS NULL) q WHERE q.r = @k;
            EXEC dbo.sp_vx_inversor_asignar_toma @actor_id = @a, @serie = @ser, @caja_codigo = @caja, @toma_numero = @num, @cero_codigo = @b, @motivo = @mtv, @confirmar_traslado = 1, @desde = @te, @silencioso = 1, @motor_codigo = @mot, @numero_en_caja = @num;
            SET @k += 1; SET @nop += 1;
        END
    END
    COMMIT; SET @nev += 1;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK;
        PRINT '# ERROR relevo ' + @tipo + ' ' + CONVERT(VARCHAR(19), @t, 126) + ': ' + ERROR_MESSAGE();
        INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle) VALUES (N'TomaInversorHistorial', CONCAT(N'L', @lin, N'|', @tipo, N'|', CONVERT(VARCHAR(19), @t, 126)), CONVERT(CHAR(7), DATEADD(HOUR, -5, @t), 120), CAST(@t AS DATETIME2(3)), 'GUARDA_MINADO_L2', LEFT(CONCAT(N'Relevo de CEROS (', @tipo, N' ', ISNULL(@cod, N''), N'): ', ERROR_MESSAGE()), 400));
    END CATCH
    FETCH ce INTO @t, @tipo, @seq, @cod;
END
CLOSE ce; DEALLOCATE ce;
--#INCLUDE errores_fin.inc.sql
PRINT '# 15 relevos: eventos=' + CAST(@nev AS VARCHAR(4)) + ' asignaciones=' + CAST(@nop AS VARCHAR(4));
