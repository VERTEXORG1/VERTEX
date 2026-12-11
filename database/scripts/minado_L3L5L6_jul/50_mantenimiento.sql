-- 50_mantenimiento.sql (minado L3/L5/L6 jul; basado en el 50 de L2: tres correctivas, una por relevo de CERO, banco 1 o 2): mantenimiento de los dos relevos de CERO. Las anomalias (sobrecorriente, temperatura alta) ya estan en las lecturas (etapa 20) y sus
-- advertencias las derivo sp_vx_paros_revisar (etapa 30). Aqui: el paro de la falla se confirma, el CERO va al BANCO con orden CORRECTIVA y queda DISPONIBLE al terminar la reparacion.
--  053: sale 18/08 15:10 UTC (10:10 Col), llega al banco 15:40, reparado y DISPONIBLE el 22/08 19:00 UTC (14:00 Col) = 4 dias.   010: sale 22/08 15:10, DISPONIBLE el 26/08 19:00 UTC.
-- Guardas (cambio 10/12): NO detienen; registran por fila en MinadoError (errores_ini/errores_fin.inc.sql). Se detiene solo por base distinta, datos previos que faltan (admin, banco, personal) o error SQL.
-- sp_vx_paro_clasificar, sp_vx_registrar_intervencion, sp_vx_intervencion_repuestos_guardar, sp_vx_intervencion_personal_guardar, sp_vx_equipo_mover. Una transaccion; guarda al final.
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @seed INT = 20260701;
--#INCLUDE plan.inc.sql
--#INCLUDE errores_ini.inc.sql
DECLARE @a UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin');
DECLARE @bco INT, @dis INT = (SELECT lugar_id FROM dbo.Lugares WHERE codigo = 'DISPONIBLES');
DECLARE @k_rod SMALLINT = (SELECT tipo_componente_id FROM dbo.TiposComponente WHERE codigo = 'RODAMIENTO'), @c_el SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'FALLA_ELECTRICA');
IF @a IS NULL OR @dis IS NULL OR @k_rod IS NULL OR @c_el IS NULL THROW 50001, N'Falta admin, BANCO_1, DISPONIBLES, el tipo RODAMIENTO o la causa FALLA_ELECTRICA.', 1;
IF (SELECT COUNT(*) FROM dbo.Personal WHERE codigo IN ('TEC-01', 'TEC-02', 'TEC-03') AND activo = 1) <> 3 THROW 50002, N'Falta personal TEC-01..03.', 1;
IF EXISTS (SELECT 1 FROM dbo.IntervencionesMantenimiento WHERE motivo LIKE N'MINADO L3L5L6/%') THROW 50005, N'Ya hay ordenes de este minado: corre antes 00_vaciar.', 1;
CREATE TABLE #zo (cod VARCHAR(30) COLLATE DATABASE_DEFAULT, caja VARCHAR(8) COLLATE DATABASE_DEFAULT, numt TINYINT, ret DATETIME2(0), lle DATETIME2(0), fin DATETIME2(0), trab INT, esp INT, hal NVARCHAR(500) COLLATE DATABASE_DEFAULT, acc NVARCHAR(500) COLLATE DATABASE_DEFAULT, rep NVARCHAR(MAX), per NVARCHAR(MAX), bcod VARCHAR(20) COLLATE DATABASE_DEFAULT);
INSERT #zo SELECT r.sale, r.caja, r.toma, r.t_sale, r.t_llega, r.t_fin, r.trab, r.esp,
  CASE r.falla WHEN 'oC' THEN N'Desajuste y vibracion, consumo creciente y sobrecorriente repetida; disparo oC; rodamientos con juego y sello con humedad.'
       ELSE N'Desajuste y vibracion, consumo creciente y temperatura del motor alta; disparo oH1; ventilador sucio y rodamiento trasero con ruido.' END,
  CASE r.falla WHEN 'oC' THEN N'Cambio de rodamientos y sello, prueba de aislamiento y de arranque en banco.' ELSE N'Limpieza del ventilador, cambio de rodamientos y sello, prueba de temperatura en banco.' END,
  CASE r.falla WHEN 'oC' THEN N'[{"codigo":"RODAMIENTO_6205_2RS_C3","cantidad":2},{"codigo":"SELLO","cantidad":1}]' ELSE N'[{"codigo":"RODAMIENTO_6202_2RZ_C3","cantidad":2},{"codigo":"SELLO","cantidad":1}]' END,
  N'[{"codigo":"TEC-01","horas":8.00},{"codigo":"TEC-02","horas":6.00},{"codigo":"TEC-03","horas":4.00}]', r.banco FROM #rel r;
DECLARE @bn VARCHAR(20), @cod VARCHAR(30), @caja VARCHAR(8), @num TINYINT, @ret DATETIME2(0), @lle DATETIME2(0), @fin DATETIME2(0), @tra INT, @esp INT, @hal NVARCHAR(500), @acc NVARCHAR(500), @rep NVARCHAR(MAX), @per NVARCHAR(MAX);
DECLARE @tcl DATETIME2(3), @eq UNIQUEIDENTIFIER, @mo UNIQUEIDENTIFIER, @tid UNIQUEIDENTIFIER, @paro BIGINT, @pest VARCHAR(12), @id UNIQUEIDENTIFIER, @mot NVARCHAR(500), @n INT = 0;
BEGIN TRAN;
DECLARE co CURSOR LOCAL FAST_FORWARD FOR SELECT cod, caja, numt, ret, lle, fin, trab, esp, hal, acc, rep, per, bcod FROM #zo ORDER BY ret;
OPEN co; FETCH co INTO @cod, @caja, @num, @ret, @lle, @fin, @tra, @esp, @hal, @acc, @rep, @per, @bn;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @bco = (SELECT lugar_id FROM dbo.Lugares WHERE codigo = @bn);
    SELECT @eq = e.equipo_id FROM dbo.Equipos e WHERE e.codigo = @cod;
    SELECT TOP (1) @mo = mh.motor_id FROM dbo.EquipoMotorHistorial mh WHERE mh.equipo_id = @eq AND mh.fecha_fin IS NULL ORDER BY mh.funcion_motor_id, mh.motor_id;
    SELECT @tid = t.toma_id FROM dbo.Tomas t JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id WHERE c.codigo = @caja AND t.numero = @num;
    SET @paro = NULL; SET @pest = NULL; SET @tcl = DATEADD(MINUTE, 30, @ret);
    SELECT TOP (1) @paro = p.paro_id, @pest = p.estado FROM dbo.Paros p WHERE p.toma_id = @tid AND p.inicio >= DATEADD(HOUR, -1, @ret) AND p.inicio <= DATEADD(HOUR, 3, @ret) ORDER BY p.inicio;
    IF @paro IS NOT NULL AND @pest = 'PROPUESTO'
        EXEC dbo.sp_vx_paro_clasificar @actor_id = @a, @paro_id = @paro, @accion = 'CONFIRMAR', @causa_id = @c_el, @nota = N'Falla del inversor en la toma; el CERO sale al banco (minado L2 jul-ago).', @instante = @tcl;
    SET @mot = CONCAT(N'MINADO L3L5L6/', @cod, N'| Correctivo por falla: el CERO sale de su linea al banco y queda DISPONIBLE al terminar');
    EXEC dbo.sp_vx_equipo_mover @actor_id = @a, @tipo_activo = 'EQUIPO', @activo_id = @cod, @lugar_id = @bco, @nota = N'MINADO L3L5L6 jul-ago: llega al banco por falla', @desde = @ret;
    EXEC dbo.sp_vx_registrar_intervencion @equipo_id = @eq, @motor_id = @mo, @tipo_mantenimiento = 'ELECTRICO', @subtipo = 'CORRECTIVO_PARO', @fecha_inicio = @ret, @fecha_fin = @fin,
         @registrado_por = @a, @motivo = @mot, @hallazgos = @hal, @acciones = @acc, @reinicia_ciclo = 1, @clase = 'CORRECTIVO', @prioridad = 'ALTA', @numero_sap = NULL,
         @estado = 'CERRADA', @lugar_id = @bco, @tipo_componente_id = @k_rod, @causa_id = @c_el, @paro_id = @paro, @retirado_en = @ret, @llegada_lugar_en = @lle, @regreso_en = NULL,
         @trabajo_min = @tra, @espera_repuesto_min = @esp, @origen = 'MINADO', @instante = @fin;
    SET @id = (SELECT TOP (1) intervencion_id FROM dbo.IntervencionesMantenimiento WHERE CHARINDEX(CONCAT(N'MINADO L3L5L6/', @cod, N'|'), motivo) = 1);
    IF @id IS NULL
    BEGIN   -- no quedo la orden: se anota (sobre el paro, si lo hay) y se sigue con el movimiento al banco/DISPONIBLES
        IF @paro IS NOT NULL
            INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle)
            VALUES (N'Paros', CONVERT(NVARCHAR(100), @paro), CONVERT(CHAR(7), DATEADD(HOUR, -5, @ret), 120), CAST(@ret AS DATETIME2(3)), 'GUARDA_MINADO_L2', LEFT(CONCAT(@cod, N': no quedo la orden correctiva MINADO L3L5L6/', @cod, N' (retiro ', CONVERT(VARCHAR(19), @ret, 120), N' UTC).'), 400));
        ELSE PRINT '# AVISO ' + @cod + ': no quedo la orden correctiva y no hay paro al que anotarlo.';
    END
    ELSE
    BEGIN
        EXEC dbo.sp_vx_intervencion_repuestos_guardar @actor_id = @a, @intervencion_id = @id, @repuestos = @rep;
        EXEC dbo.sp_vx_intervencion_personal_guardar @actor_id = @a, @intervencion_id = @id, @personal = @per;
    END
    EXEC dbo.sp_vx_equipo_mover @actor_id = @a, @tipo_activo = 'EQUIPO', @activo_id = @cod, @lugar_id = @dis, @nota = N'MINADO L3L5L6 jul-ago: reparado, DISPONIBLE en el banco', @desde = @fin;
    SET @n += 1;
    FETCH co INTO @cod, @caja, @num, @ret, @lle, @fin, @tra, @esp, @hal, @acc, @rep, @per, @bn;
END
CLOSE co; DEALLOCATE co;
-- Guardas (no detienen): cada orden del minado debe quedar CERRADA, CORRECTIVA, con retiro y llegada al banco, con horas dentro de la ventana, y su CERO DISPONIBLE en el banco
INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle)
SELECT N'IntervencionesMantenimiento', CONVERT(NVARCHAR(100), i.intervencion_id), CONVERT(CHAR(7), DATEADD(HOUR, -5, COALESCE(i.fecha_inicio, @t0)), 120), CAST(i.fecha_inicio AS DATETIME2(3)),
       CASE WHEN i.fecha_inicio IS NULL OR i.fecha_fin IS NULL THEN 'FECHA_NULA' ELSE 'FECHA_FUERA_MES' END,
       LEFT(CONCAT(N'Orden ', i.motivo, N': fecha_inicio ', ISNULL(CONVERT(VARCHAR(19), i.fecha_inicio, 120), N'VACIA'), N', fecha_fin ', ISNULL(CONVERT(VARCHAR(19), i.fecha_fin, 120), N'VACIA'), N' UTC (ventana ', CONVERT(VARCHAR(19), @t0, 120), N'..', CONVERT(VARCHAR(19), @t1, 120), N').'), 400)
FROM dbo.IntervencionesMantenimiento i WHERE i.motivo LIKE N'MINADO L3L5L6/%' AND (i.fecha_inicio IS NULL OR i.fecha_fin IS NULL OR i.fecha_inicio < @t0 OR i.fecha_fin > @t1);
INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle)
SELECT N'IntervencionesMantenimiento', CONVERT(NVARCHAR(100), i.intervencion_id), CONVERT(CHAR(7), DATEADD(HOUR, -5, COALESCE(i.fecha_inicio, @t0)), 120), CAST(i.fecha_inicio AS DATETIME2(3)), 'GUARDA_MINADO_L2',
       LEFT(CONCAT(N'Orden ', i.motivo, N': estado ', i.estado, N', clase ', ISNULL(i.clase, N'-'), N', retirado_en ', ISNULL(CONVERT(VARCHAR(19), i.retirado_en, 120), N'VACIO'), N', llegada_lugar_en ', ISNULL(CONVERT(VARCHAR(19), i.llegada_lugar_en, 120), N'VACIO'), N' (se esperaba CERRADA, CORRECTIVO, con retiro y llegada).'), 400)
FROM dbo.IntervencionesMantenimiento i WHERE i.motivo LIKE N'MINADO L3L5L6/%' AND (i.estado <> 'CERRADA' OR i.clase <> 'CORRECTIVO' OR i.retirado_en IS NULL OR i.llegada_lugar_en IS NULL);
INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle)   -- 053 y 010 deben quedar DISPONIBLES en el banco (se anota sobre su orden; si no hay orden, solo aviso)
SELECT N'IntervencionesMantenimiento', CONVERT(NVARCHAR(100), i.intervencion_id), CONVERT(CHAR(7), DATEADD(HOUR, -5, COALESCE(i.fecha_inicio, @t0)), 120), CAST(i.fecha_fin AS DATETIME2(3)), 'GUARDA_MINADO_L2',
       LEFT(CONCAT(z.cod, N' deberia quedar DISPONIBLE en el banco y esta en ', ISNULL(v.lugar_codigo, N'(sin lugar)'), N'.'), 400)
FROM #zo z LEFT JOIN dbo.vw_EquipoLugarVigente v ON v.equipo_codigo = z.cod
JOIN dbo.IntervencionesMantenimiento i ON CHARINDEX(CONCAT(N'MINADO L3L5L6/', z.cod, N'|'), i.motivo) = 1
WHERE ISNULL(v.lugar_codigo, N'') <> N'DISPONIBLES';
COMMIT;
--#INCLUDE errores_fin.inc.sql
DECLARE @adv INT = (SELECT COUNT(*) FROM dbo.CambiosEstado c JOIN dbo.CatalogosValores v ON v.valor_id = c.advertencia_valor_id AND v.codigo IN ('RECALENTAMIENTO', 'SOBRECORRIENTE') WHERE c.tipo = 'ADVERTENCIA');
PRINT '# mantenimiento listo: correctivas 053 y 010 al banco (comprobaciones fallidas, si hubo, en MinadoError); advertencias de calor/sobrecorriente abiertas=' + CAST(@adv AS VARCHAR(6));
