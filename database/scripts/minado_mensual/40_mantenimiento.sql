-- 40_mantenimiento.sql (minado mensual): ordenes de mantenimiento de la linea en el rango minado (mismos procedimientos que L3/L5/L6 de julio).
--  A) CORRECTIVO de cada falla relevada en 15_relevos: el CERO sale (retiro = salida de la toma), llega al banco +30 min, vuelve a DISPONIBLES a los 7-12 dias (recortado a 1 h antes del fin de los datos de la corrida; DUDA).
--  B) PREVENTIVO trimestral en la primera parada de cambio desde el 01/10 (lote con prev = 1): cada CERO de la linea con >= 90 dias de marcha y sin preventivo en 80 dias sale al banco, se le hace el preventivo (3-5 h) y vuelve a su toma, dentro de la parada (>= 6 h).
--     Los CEROS con menos de 90 dias de marcha (004, 023, 025, traidos del banco) NO reciben orden: quedan vencidos o por vencer en nov (preventivo pendiente visible).
-- Una transaccion por orden; el error se registra y sigue. Idempotente por la clave al inicio del motivo («MINADO MENSUAL/<cero>/<yyyymmdd>|»).
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
--#INCLUDE plan.inc.sql
--#INCLUDE errores_ini.inc.sql
DECLARE @a UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin'), @dis INT = (SELECT lugar_id FROM dbo.Lugares WHERE codigo = 'DISPONIBLES');
DECLARE @k_rod SMALLINT = (SELECT tipo_componente_id FROM dbo.TiposComponente WHERE codigo = 'RODAMIENTO'), @c_el SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'FALLA_ELECTRICA');
IF @a IS NULL OR @dis IS NULL OR @k_rod IS NULL OR @c_el IS NULL THROW 50001, N'Falta admin, DISPONIBLES, el tipo RODAMIENTO o la causa FALLA_ELECTRICA.', 1;
IF (SELECT COUNT(*) FROM dbo.Personal WHERE codigo IN ('TEC-01', 'TEC-02', 'TEC-03') AND activo = 1) <> 3 THROW 50002, N'Falta personal TEC-01..03.', 1;
CREATE TABLE #mm_o (clave NVARCHAR(80) COLLATE DATABASE_DEFAULT PRIMARY KEY, cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL, toma_id UNIQUEIDENTIFIER NULL, ret DATETIME2(0) NOT NULL, lle DATETIME2(0) NOT NULL, fin DATETIME2(0) NOT NULL,
                 trab INT NOT NULL, esp INT NOT NULL, tipo CHAR(1) NOT NULL, bits INT NOT NULL, banco VARCHAR(20) COLLATE DATABASE_DEFAULT NOT NULL);
INSERT #mm_o (clave, cod, toma_id, ret, lle, fin, trab, esp, tipo, bits, banco)
SELECT CONCAT(N'MINADO MENSUAL/', q.cod, N'/', CONVERT(CHAR(8), q.ret, 112)), q.cod, q.toma_id, q.ret, DATEADD(MINUTE, 30, q.ret),
       CASE WHEN DATEADD(DAY, 7 + H(q.cod, 71) % 6, q.ret) > DATEADD(HOUR, -1, @lf) THEN DATEADD(HOUR, -1, @lf) ELSE DATEADD(DAY, 7 + H(q.cod, 71) % 6, q.ret) END,
       420 + H(q.cod, 72) % 120, 2880, 'A', ISNULL(f.bits, 8), CASE WHEN H(q.cod, 73) % 2 = 0 THEN 'BANCO_1' ELSE 'BANCO_2' END
FROM (SELECT REPLACE(REPLACE(h.motivo, N'MINADO MENSUAL: falla entra (sale ', N''), N')', N'') AS cod, MIN(h.toma_id) AS toma_id, DATEADD(MINUTE, -50, MIN(h.desde)) AS ret
      FROM dbo.TomaInversorHistorial h JOIN dbo.Tomas tm ON tm.toma_id = h.toma_id JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id
      WHERE cj.linea = @lin AND h.motivo LIKE N'MINADO MENSUAL: falla entra (sale %' GROUP BY h.motivo) q
LEFT JOIN #falla f ON f.cod = q.cod WHERE q.ret >= DATEADD(DAY, -1, @l0run) AND q.ret < @lf;
INSERT #mm_o (clave, cod, toma_id, ret, lle, fin, trab, esp, tipo, bits, banco)
SELECT CONCAT(N'MINADO MENSUAL/', e.codigo, N'/', CONVERT(CHAR(8), l.l0, 112), N'P'), e.codigo, NULL, DATEADD(MINUTE, 10 + 12 * (ROW_NUMBER() OVER (PARTITION BY l.seq ORDER BY e.codigo) - 1), l.l0), DATEADD(MINUTE, 40 + 12 * (ROW_NUMBER() OVER (PARTITION BY l.seq ORDER BY e.codigo) - 1), l.l0),
       DATEADD(MINUTE, 330, l.l0), 180 + H(e.codigo, 74) % 120, 0, 'P', 0, CASE WHEN H(e.codigo, 73) % 2 = 0 THEN 'BANCO_1' ELSE 'BANCO_2' END
FROM #lot l JOIN (SELECT DISTINCT h.equipo_id FROM dbo.TomaInversorHistorial h JOIN dbo.Tomas tm ON tm.toma_id = h.toma_id JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id WHERE cj.linea = @lin AND h.hasta IS NULL AND h.equipo_id IS NOT NULL) c ON 1 = 1
JOIN dbo.Equipos e ON e.equipo_id = c.equipo_id AND e.codigo LIKE 'CERO-%'
WHERE l.prev = 1 AND l.l0 >= @l0run AND l.l0 < @lf
  AND (SELECT MIN(li.instante) FROM dbo.LecturasInversor5min li WHERE li.equipo_num = e.equipo_num AND li.seg_marcha > 0) <= DATEADD(DAY, -90, l.l0)
  AND NOT EXISTS (SELECT 1 FROM dbo.IntervencionesMantenimiento im WHERE im.equipo_id = e.equipo_id AND im.clase = 'PREVENTIVO' AND im.fecha_inicio > DATEADD(DAY, -80, l.l0));
DECLARE @clave NVARCHAR(80), @cod VARCHAR(30), @tid UNIQUEIDENTIFIER, @ret DATETIME2(0), @lle DATETIME2(0), @fin DATETIME2(0), @tra INT, @esp INT, @tp CHAR(1), @bits INT, @bn VARCHAR(20), @bco INT, @eq UNIQUEIDENTIFIER, @mo UNIQUEIDENTIFIER;
DECLARE @paro BIGINT, @pest VARCHAR(12), @id UNIQUEIDENTIFIER, @mot NVARCHAR(500), @rep NVARCHAR(MAX), @per NVARCHAR(MAX), @n INT = 0, @r INT, @cb VARCHAR(8), @nu TINYINT, @se VARCHAR(30), @mc VARCHAR(40), @tcl DATETIME2(3), @st NVARCHAR(60), @cl VARCHAR(12), @pr VARCHAR(8), @cz SMALLINT, @rg DATETIME2(0), @hz NVARCHAR(500), @ac NVARCHAR(500), @no INT;
DECLARE co CURSOR LOCAL FAST_FORWARD FOR SELECT clave, cod, toma_id, ret, lle, fin, trab, esp, tipo, bits, banco FROM #mm_o ORDER BY ret;
OPEN co; FETCH co INTO @clave, @cod, @tid, @ret, @lle, @fin, @tra, @esp, @tp, @bits, @bn;
WHILE @@FETCH_STATUS = 0
BEGIN
    BEGIN TRY
        IF NOT EXISTS (SELECT 1 FROM dbo.IntervencionesMantenimiento WHERE CHARINDEX(CONCAT(@clave, N'|'), motivo) = 1)
        BEGIN
        BEGIN TRAN;
        SET @bco = (SELECT lugar_id FROM dbo.Lugares WHERE codigo = @bn);
        SELECT @eq = e.equipo_id FROM dbo.Equipos e WHERE e.codigo = @cod;
        SET @mo = NULL; SELECT TOP (1) @mo = mh.motor_id FROM dbo.EquipoMotorHistorial mh WHERE mh.equipo_id = @eq AND mh.fecha_fin IS NULL ORDER BY mh.funcion_motor_id, mh.motor_id;
        IF @tp = 'P'
        BEGIN   -- el CERO sale de su(s) toma(s), va al banco, se trabaja y vuelve a la misma toma
            DROP TABLE IF EXISTS #pr;
            SELECT tm.numero, cj.codigo AS caja, (SELECT TOP (1) i.serie FROM dbo.TomaInversorHistorial h2 JOIN dbo.Inversores i ON i.inversor_id = h2.inversor_id WHERE h2.toma_id = tm.toma_id ORDER BY h2.desde DESC) AS serie, ROW_NUMBER() OVER (ORDER BY tm.numero) AS r
            INTO #pr FROM dbo.TomaInversorHistorial h JOIN dbo.Tomas tm ON tm.toma_id = h.toma_id JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id WHERE h.equipo_id = @eq AND h.hasta IS NULL AND cj.linea = @lin;
            SET @r = 1;
            WHILE @r <= (SELECT COUNT(*) FROM #pr)
            BEGIN
                SELECT @cb = caja, @nu = numero, @se = serie FROM #pr WHERE r = @r;
                EXEC dbo.sp_vx_inversor_asignar_toma @actor_id = @a, @serie = @se, @caja_codigo = @cb, @toma_numero = @nu, @cero_codigo = NULL, @motivo = N'MINADO MENSUAL: preventivo trimestral, el CERO sale al banco', @desde = @ret, @silencioso = 1;
                SET @r += 1;
            END
            EXEC dbo.sp_vx_equipo_mover @actor_id = @a, @tipo_activo = 'EQUIPO', @activo_id = @cod, @lugar_id = @bco, @nota = N'MINADO MENSUAL: llega al banco para el preventivo trimestral', @desde = @lle;
        END
        ELSE
        BEGIN
            SET @paro = NULL; SET @pest = NULL; SET @tcl = DATEADD(MINUTE, 30, @ret);
            SELECT TOP (1) @paro = p.paro_id, @pest = p.estado FROM dbo.Paros p WHERE p.toma_id = @tid AND p.inicio >= DATEADD(HOUR, -1, @ret) AND p.inicio <= DATEADD(HOUR, 3, @ret) ORDER BY p.inicio;
            IF @paro IS NOT NULL AND @pest = 'PROPUESTO' EXEC dbo.sp_vx_paro_clasificar @actor_id = @a, @paro_id = @paro, @accion = 'CONFIRMAR', @causa_id = @c_el, @nota = N'Falla del inversor en la toma; el CERO sale al banco (minado mensual).', @instante = @tcl;
            EXEC dbo.sp_vx_equipo_mover @actor_id = @a, @tipo_activo = 'EQUIPO', @activo_id = @cod, @lugar_id = @bco, @nota = N'MINADO MENSUAL: llega al banco por falla', @desde = @ret;
        END
        SET @mot = CONCAT(@clave, N'| ', CASE WHEN @tp = 'P' THEN N'Preventivo trimestral del CERO (90 dias de marcha): sale al banco y vuelve a su toma' ELSE N'Correctivo por falla: el CERO sale de su linea al banco y queda DISPONIBLE al terminar' END);
        SET @st = CASE WHEN @tp = 'P' THEN N'Preventivo trimestral' ELSE N'CORRECTIVO_PARO' END; SET @cl = CASE WHEN @tp = 'P' THEN 'PREVENTIVO' ELSE 'CORRECTIVO' END; SET @pr = CASE WHEN @tp = 'P' THEN 'NORMAL' ELSE 'ALTA' END;
        SET @cz = CASE WHEN @tp = 'P' THEN NULL ELSE @c_el END; SET @rg = CASE WHEN @tp = 'P' THEN @fin ELSE NULL END;
        SET @hz = CASE WHEN @tp = 'P' THEN N'Revision programada: sin fallas; desgaste normal.' WHEN @bits = 1 THEN N'Desajuste y vibracion, consumo creciente y sobrecorriente repetida; disparo oC; rodamientos con juego y sello con humedad.' ELSE N'Desajuste y vibracion, consumo creciente y temperatura del motor alta; disparo oH1; ventilador sucio y rodamiento trasero con ruido.' END;
        SET @ac = CASE WHEN @tp = 'P' THEN N'Limpieza, ajuste, engrase y prueba de arranque en banco.' WHEN @bits = 1 THEN N'Cambio de rodamientos y sello, prueba de aislamiento y de arranque en banco.' ELSE N'Limpieza del ventilador, cambio de rodamientos y sello, prueba de temperatura en banco.' END;
        EXEC dbo.sp_vx_registrar_intervencion @equipo_id = @eq, @motor_id = @mo, @tipo_mantenimiento = 'ELECTRICO', @subtipo = @st, @fecha_inicio = @ret, @fecha_fin = @fin,
             @registrado_por = @a, @motivo = @mot, @hallazgos = @hz, @acciones = @ac, @reinicia_ciclo = 1, @clase = @cl, @prioridad = @pr, @numero_sap = NULL,
             @estado = 'CERRADA', @lugar_id = @bco, @tipo_componente_id = @k_rod, @causa_id = @cz, @paro_id = @paro, @retirado_en = @ret, @llegada_lugar_en = @lle, @regreso_en = @rg,
             @trabajo_min = @tra, @espera_repuesto_min = @esp, @origen = 'MINADO', @instante = @fin;
        SET @id = (SELECT TOP (1) intervencion_id FROM dbo.IntervencionesMantenimiento WHERE CHARINDEX(CONCAT(@clave, N'|'), motivo) = 1);
        IF @id IS NULL THROW 50006, N'No quedo la orden.', 1;
        SET @rep = CASE WHEN @tp = 'P' THEN N'[{"codigo":"SELLO","cantidad":1}]' WHEN @bits = 1 THEN N'[{"codigo":"RODAMIENTO_6205_2RS_C3","cantidad":2},{"codigo":"SELLO","cantidad":1}]' ELSE N'[{"codigo":"RODAMIENTO_6202_2RZ_C3","cantidad":2},{"codigo":"SELLO","cantidad":1}]' END;
        SET @per = CASE WHEN @tp = 'P' THEN N'[{"codigo":"TEC-01","horas":4.00},{"codigo":"TEC-02","horas":3.00}]' ELSE N'[{"codigo":"TEC-01","horas":8.00},{"codigo":"TEC-02","horas":6.00},{"codigo":"TEC-03","horas":4.00}]' END;
        EXEC dbo.sp_vx_intervencion_repuestos_guardar @actor_id = @a, @intervencion_id = @id, @repuestos = @rep;
        EXEC dbo.sp_vx_intervencion_personal_guardar @actor_id = @a, @intervencion_id = @id, @personal = @per;
        IF @tp = 'P'
        BEGIN   -- regreso a la(s) toma(s) (el mismo CERO)
            SET @r = 1;
            WHILE @r <= (SELECT COUNT(*) FROM #pr)
            BEGIN
                SELECT @cb = caja, @nu = numero, @se = serie FROM #pr WHERE r = @r; SET @mc = NULL;
                IF (SELECT COUNT(*) FROM #pr) = 2 SELECT @mc = MAX(q.codigo) FROM (SELECT m.codigo, ROW_NUMBER() OVER (ORDER BY mh.funcion_motor_id, m.codigo) AS r FROM dbo.EquipoMotorHistorial mh JOIN dbo.Motores m ON m.motor_id = mh.motor_id WHERE mh.equipo_id = @eq AND mh.fecha_fin IS NULL) q WHERE q.r = @r;
                EXEC dbo.sp_vx_inversor_asignar_toma @actor_id = @a, @serie = @se, @caja_codigo = @cb, @toma_numero = @nu, @cero_codigo = @cod, @motivo = N'MINADO MENSUAL: vuelve a su toma tras el preventivo', @confirmar_traslado = 1, @desde = @fin, @silencioso = 1, @motor_codigo = @mc, @numero_en_caja = @nu;
                SET @r += 1;
            END
            DROP TABLE IF EXISTS #pr;
        END
        ELSE EXEC dbo.sp_vx_equipo_mover @actor_id = @a, @tipo_activo = 'EQUIPO', @activo_id = @cod, @lugar_id = @dis, @nota = N'MINADO MENSUAL: reparado, DISPONIBLE en el banco', @desde = @fin;
        COMMIT; SET @n += 1;
        END
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK;
        PRINT '# ERROR orden ' + @clave + ': ' + ERROR_MESSAGE();
        INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle) VALUES (N'IntervencionesMantenimiento', LEFT(@clave, 100), CONVERT(CHAR(7), DATEADD(HOUR, -5, @ret), 120), CAST(@ret AS DATETIME2(3)), 'GUARDA_MINADO_L2', LEFT(CONCAT(@clave, N': ', ERROR_MESSAGE()), 400));
    END CATCH
    FETCH co INTO @clave, @cod, @tid, @ret, @lle, @fin, @tra, @esp, @tp, @bits, @bn;
END
CLOSE co; DEALLOCATE co;
--#INCLUDE errores_fin.inc.sql
SET @no = (SELECT COUNT(*) FROM #mm_o);
PRINT '# 40 ordenes de mantenimiento registradas: ' + CAST(@n AS VARCHAR(4)) + ' (de ' + CAST(@no AS VARCHAR(4)) + ' del rango)';
