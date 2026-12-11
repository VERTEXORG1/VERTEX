-- 20_ciclos_apagados.sql (minado 1b2, lote A): ciclo completo de los 5 CEROS APAGADOS de L2 (058, 039, 029, 069, 021) con fechas dentro del lote A (UTC):
--   senal de baliza ACOSTADO -> traslado al banco (senal BALIZA) -> orden de mantenimiento CERRADA (reinicia el ciclo del motor) -> pieza cambiada -> baliza levanta -> regreso a la linea.
-- Procedimientos normales: sp_vx_postura_registrar (EventosPostura), sp_vx_equipo_mover (UbicacionesActivo), sp_vx_registrar_intervencion (IntervencionesMantenimiento y ContadoresCicloMotor),
-- sp_vx_componente_guardar (Componentes y su instalacion). Los CEROS EN MARCHA (060, 010, 053, 033, 056) NO tienen ciclo: solo eventos.
-- GUARDA DE CHOQUE: antes de escribir nada se comprueba que ningun paso (postura, traslado, orden, regreso) caiga sobre un CERO con lecturas EN MARCHA (seg_marcha > 0) en ese lapso, ni sobre
-- un CERO del conjunto en marcha. Si hay choque: THROW 50900 y NO se escribe nada de esta etapa. Cada paso repite la comprobacion dentro de su propia transaccion (ROLLBACK y se detiene).
-- Cualquier otro error (un procedimiento rechaza la fila) NO detiene: se anota en #err_minado -> MinadoError y se sigue. Re-ejecutable: cada paso comprueba si ya esta hecho.
SET NOCOUNT ON; SET XACT_ABORT OFF;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
--#INCLUDE errores_ini.inc.sql
DECLARE @seed INT = 20260701, @mes CHAR(7) = '2026-07', @banco INT, @linea2 INT;
DECLARE @a UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin');
IF @a IS NULL THROW 50404, N'Falta el administrador.', 1;
DECLARE @A0 DATETIME2(0), @A1 DATETIME2(0);
SELECT @A0 = CAST(inicio_real AS DATETIME2(0)), @A1 = CAST(fin_real AS DATETIME2(0)) FROM dbo.ProduccionLotes WHERE codigo = 'L2-2607-01' AND estado = 'TERMINADO';
IF @A0 IS NULL OR @A1 IS NULL THROW 50404, N'No esta el lote A (L2-2607-01 TERMINADO con inicio y fin reales).', 1;
SELECT @banco = lugar_id FROM dbo.Lugares WHERE codigo = 'BANCO_1' AND activa = 1;
SELECT @linea2 = lugar_id FROM dbo.Lugares WHERE codigo = 'LINEA_2' AND activa = 1;
IF @banco IS NULL OR @linea2 IS NULL THROW 50404, N'Faltan los lugares BANCO_1 o LINEA_2.', 1;

-- CEROS en marcha en A (nunca llevan ciclo)
CREATE TABLE #marcha (cod VARCHAR(30) COLLATE DATABASE_DEFAULT PRIMARY KEY);
INSERT #marcha (cod) VALUES ('CERO-060'), ('CERO-010'), ('CERO-053'), ('CERO-033'), ('CERO-056');
-- Plan de los apagados (f0 = baliza ACOSTADO; dur_h = horas hasta cerrar la orden). Los demas instantes se derivan de f0.
CREATE TABLE #pl (cod VARCHAR(30) COLLATE DATABASE_DEFAULT PRIMARY KEY, f0 DATETIME2(0) NOT NULL, dur_h INT NOT NULL, tipo VARCHAR(9) NOT NULL, clase VARCHAR(12) NOT NULL,
                  subtipo NVARCHAR(50) NOT NULL, comp VARCHAR(30) NULL, hallazgo NVARCHAR(300) NOT NULL, accion NVARCHAR(300) NOT NULL,
                  t_ret DATETIME2(0), t_llega DATETIME2(0), t_ini DATETIME2(0), t_fin DATETIME2(0), t_lev DATETIME2(0), t_reg DATETIME2(0), ang TINYINT, trab INT);
INSERT #pl (cod, f0, dur_h, tipo, clase, subtipo, comp, hallazgo, accion) VALUES
 ('CERO-058', '2026-07-04T14:10:00', 31, 'MECANICO',  'PREVENTIVO', N'Preventivo trimestral',    'RODAMIENTO', N'Rodamiento con holgura leve; sello sin fuga.',                    N'Cambio de rodamientos y engrase; prueba en banco sin carga.'),
 ('CERO-039', '2026-07-07T13:20:00', 26, 'ELECTRICO', 'CORRECTIVO', N'Revision de cableado',     NULL,         N'Borne de potencia flojo con huella de calentamiento.',           N'Reapriete y limpieza de bornes; medicion de aislamiento correcta.'),
 ('CERO-029', '2026-07-10T15:45:00', 29, 'MECANICO',  'PREVENTIVO', N'Preventivo trimestral',    'SELLO',      N'Sello mecanico con desgaste normal.',                            N'Cambio de sello y prueba de estanqueidad.'),
 ('CERO-069', '2026-07-13T12:30:00', 33, 'MECANICO',  'CORRECTIVO', N'Vibracion en el cuerpo',   'IMPELLER',   N'Impeller con desbalance por incrustacion.',                      N'Cambio de impeller y balanceo.'),
 ('CERO-021', '2026-07-17T14:00:00', 27, 'ELECTRICO', 'PREVENTIVO', N'Preventivo trimestral',    NULL,         N'Sin hallazgos; ventilacion del inversor con polvo.',             N'Limpieza de disipador y revision de parametros.');
UPDATE #pl SET t_ret = DATEADD(MINUTE, 20, f0), t_llega = DATEADD(MINUTE, 30, f0), t_ini = DATEADD(MINUTE, 50, f0), t_fin = DATEADD(HOUR, dur_h, f0), t_lev = DATEADD(MINUTE, 30, DATEADD(HOUR, dur_h, f0)),
               t_reg = DATEADD(MINUTE, 60, DATEADD(HOUR, dur_h, f0)), ang = 80 + ABS(CHECKSUM(@seed, cod)) % 11, trab = 240 + ABS(CHECKSUM(@seed, cod, 5)) % 181;

-- GUARDA 1: choque real (antes de escribir nada)
DECLARE @choque NVARCHAR(MAX);
SELECT @choque = STRING_AGG(CONCAT(x.cod, N' (', x.motivo, N')'), N'; ') FROM (
    SELECT p.cod, N'es un CERO en marcha' AS motivo FROM #pl p JOIN #marcha m ON m.cod = p.cod
    UNION
    SELECT p.cod, CONCAT(N'lecturas en marcha ', CONVERT(CHAR(16), MIN(l.instante), 120), N' a ', CONVERT(CHAR(16), MAX(l.instante), 120))
    FROM #pl p JOIN dbo.Equipos e ON e.codigo = p.cod JOIN dbo.LecturasInversor5min l ON l.equipo_num = e.equipo_num
    WHERE l.seg_marcha > 0 AND l.instante > DATEADD(MINUTE, -5, p.f0) AND l.instante <= p.t_reg GROUP BY p.cod) x;
IF @choque IS NOT NULL
BEGIN
    SET @choque = CONCAT(N'CHOQUE: ciclo (postura/traslado/mantenimiento) sobre un CERO en marcha: ', @choque, N'. No se escribio nada.');
    THROW 50900, @choque, 1;
END
-- GUARDA 2 (no es choque): todos los instantes dentro del lote A -> si no, se anota y esa fila se omite
DELETE p OUTPUT N'EventosPostura', deleted.cod, @mes, deleted.f0, 'SIEMBRA_1B2_LOTE_A', N'El ciclo planeado cae fuera del lote A (UTC); fila omitida.' INTO #err_minado (tabla, clave, mes, fecha, codigo, detalle)
FROM #pl p WHERE p.f0 < @A0 OR p.t_reg > @A1;

-- Pasos de cada CERO: 1 POSTURA_ABRE, 2 TRASLADO_BANCO, 3 ORDEN, 4 PIEZA, 5 POSTURA_CIERRA, 6 REGRESO
CREATE TABLE #st (cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL, n TINYINT NOT NULL, paso VARCHAR(16) NOT NULL, PRIMARY KEY (cod, n));
INSERT #st (cod, n, paso) SELECT p.cod, s.n, s.paso FROM #pl p CROSS JOIN (VALUES (1, 'POSTURA_ABRE'), (2, 'TRASLADO_BANCO'), (3, 'ORDEN'), (4, 'PIEZA'), (5, 'POSTURA_CIERRA'), (6, 'REGRESO')) s(n, paso);

DECLARE @cod VARCHAR(30), @paso VARCHAR(16), @eq UNIQUEIDENTIFIER, @num INT, @mot UNIQUEIDENTIFIER, @eqtxt VARCHAR(40), @iid UNIQUEIDENTIFIER, @tc SMALLINT, @serie VARCHAR(50), @tabla SYSNAME;
DECLARE @f0 DATETIME2(0), @t_ret DATETIME2(0), @t_llega DATETIME2(0), @t_ini DATETIME2(0), @t_fin DATETIME2(0), @t_lev DATETIME2(0), @t_reg DATETIME2(0), @ang TINYINT, @trab INT;
DECLARE @tipo VARCHAR(9), @clase VARCHAR(12), @sub NVARCHAR(50), @comp VARCHAR(30), @hz NVARCHAR(300), @ac NVARCHAR(300), @ini_p DATETIME2(0), @fin_p DATETIME2(0);
DECLARE @t_pz DATETIME2(0);
DECLARE @em NVARCHAR(400), @en INT, @stop BIT = 0, @hechos INT = 0, @hecho BIT;
DECLARE cs CURSOR LOCAL FAST_FORWARD FOR SELECT s.cod, s.paso FROM #st s ORDER BY s.cod, s.n;
OPEN cs; FETCH cs INTO @cod, @paso;
WHILE @@FETCH_STATUS = 0 AND @stop = 0
BEGIN
    SELECT @f0 = f0, @t_ret = t_ret, @t_llega = t_llega, @t_ini = t_ini, @t_fin = t_fin, @t_lev = t_lev, @t_reg = t_reg, @ang = ang, @trab = trab,
           @tipo = tipo, @clase = clase, @sub = subtipo, @comp = comp, @hz = hallazgo, @ac = accion FROM #pl WHERE cod = @cod;
    SELECT @eq = equipo_id, @num = equipo_num FROM dbo.Equipos WHERE codigo = @cod;
    SET @eqtxt = CONVERT(VARCHAR(40), @eq);
    SET @mot = NULL;
    SELECT TOP (1) @mot = h.motor_id FROM dbo.EquipoMotorHistorial h WHERE h.equipo_id = @eq AND h.fecha_fin IS NULL ORDER BY h.funcion_motor_id;
    SET @serie = CASE WHEN @comp IS NULL THEN NULL ELSE CONCAT('1B2-', @comp, '-', RIGHT(@cod, 3)) END;
    SELECT @tabla = CASE @paso WHEN 'POSTURA_ABRE' THEN N'EventosPostura' WHEN 'POSTURA_CIERRA' THEN N'EventosPostura' WHEN 'ORDEN' THEN N'IntervencionesMantenimiento'
                               WHEN 'PIEZA' THEN N'Componentes' ELSE N'UbicacionesActivo' END;
    -- lapso del paso (para la guarda por paso)
    SELECT @ini_p = CASE @paso WHEN 'POSTURA_ABRE' THEN @f0 WHEN 'TRASLADO_BANCO' THEN @t_ret WHEN 'ORDEN' THEN @t_ret WHEN 'PIEZA' THEN @t_ini WHEN 'POSTURA_CIERRA' THEN @t_lev ELSE @t_reg END,
           @fin_p = CASE @paso WHEN 'POSTURA_ABRE' THEN @f0 WHEN 'TRASLADO_BANCO' THEN @t_llega WHEN 'ORDEN' THEN @t_reg WHEN 'PIEZA' THEN @t_fin WHEN 'POSTURA_CIERRA' THEN @t_lev ELSE @t_reg END;
    -- ya hecho?  (re-ejecutable)
    SET @hecho = CASE
        WHEN @eq IS NULL THEN 0
        WHEN @paso = 'POSTURA_ABRE'   AND EXISTS (SELECT 1 FROM dbo.EventosPostura WHERE equipo_id = @eq AND inicio = @f0) THEN 1
        WHEN @paso = 'TRASLADO_BANCO' AND EXISTS (SELECT 1 FROM dbo.UbicacionesActivo WHERE tipo_activo = 'EQUIPO' AND activo_id = @eqtxt AND lugar_id = @banco AND desde = @t_llega) THEN 1
        WHEN @paso = 'ORDEN'          AND EXISTS (SELECT 1 FROM dbo.IntervencionesMantenimiento WHERE equipo_id = @eq AND fecha_inicio = @t_ini) THEN 1
        WHEN @paso = 'PIEZA'          AND (@comp IS NULL OR EXISTS (SELECT 1 FROM dbo.Componentes WHERE serie = @serie)) THEN 1
        WHEN @paso = 'POSTURA_CIERRA' AND EXISTS (SELECT 1 FROM dbo.EventosPostura WHERE equipo_id = @eq AND inicio = @f0 AND fin IS NOT NULL) THEN 1
        WHEN @paso = 'REGRESO'        AND EXISTS (SELECT 1 FROM dbo.UbicacionesActivo WHERE tipo_activo = 'EQUIPO' AND activo_id = @eqtxt AND lugar_id = @linea2 AND desde = @t_reg) THEN 1
        ELSE 0 END;
    IF @hecho = 0
    BEGIN TRY
        IF @eq IS NULL THROW 50404, N'No existe el CERO en Equipos.', 1;
        BEGIN TRAN;
        -- guarda por paso: choque real -> ROLLBACK y se detiene
        IF EXISTS (SELECT 1 FROM #marcha WHERE cod = @cod)
           OR EXISTS (SELECT 1 FROM dbo.LecturasInversor5min l WHERE l.equipo_num = @num AND l.seg_marcha > 0 AND l.instante > DATEADD(MINUTE, -5, @ini_p) AND l.instante <= @fin_p)
            THROW 50900, N'CHOQUE: el paso cae sobre un CERO con lecturas en marcha.', 1;
        IF @paso = 'POSTURA_ABRE'
            EXEC dbo.sp_vx_postura_registrar @actor_id = @a, @equipo_codigo = @cod, @postura = 'ACOSTADO', @angulo_max_gr = @ang, @inicio = @f0, @motivo = N'Baliza: CERO acostado para retiro (siembra 1b2).';
        ELSE IF @paso = 'TRASLADO_BANCO'
            EXEC dbo.sp_vx_equipo_mover @actor_id = @a, @tipo_activo = 'EQUIPO', @activo_id = @eqtxt, @lugar_id = @banco, @nota = N'Visto por la baliza fija del banco (siembra 1b2)', @fuente = 'BALIZA', @confianza_pct = 85, @desde = @t_llega;
        ELSE IF @paso = 'ORDEN'
        BEGIN
            SET @tc = NULL;
            SELECT @tc = tipo_componente_id FROM dbo.TiposComponente WHERE codigo = @comp;
            EXEC dbo.sp_vx_registrar_intervencion @equipo_id = @eq, @motor_id = @mot, @tipo_mantenimiento = @tipo, @subtipo = @sub, @fecha_inicio = @t_ini, @fecha_fin = @t_fin, @registrado_por = @a,
                 @motivo = N'Mantenimiento en banco del CERO apagado (siembra 1b2, lote A).', @hallazgos = @hz, @acciones = @ac, @reinicia_ciclo = 1, @clase = @clase, @estado = 'CERRADA',
                 @lugar_id = @banco, @tipo_componente_id = @tc, @retirado_en = @t_ret, @llegada_lugar_en = @t_llega, @regreso_en = @t_reg, @trabajo_min = @trab, @espera_repuesto_min = 0,
                 @origen = 'MINADO', @instante = @t_reg;
        END
        ELSE IF @paso = 'PIEZA'
        BEGIN
            SET @t_pz = DATEADD(HOUR, -3, @t_fin);
            SET @iid = NULL;
            SELECT @iid = intervencion_id FROM dbo.IntervencionesMantenimiento WHERE equipo_id = @eq AND fecha_inicio = @t_ini;
            EXEC dbo.sp_vx_componente_guardar @actor_id = @a, @tipo_componente_codigo = @comp, @serie = @serie, @descripcion = N'Pieza nueva instalada en el banco (siembra 1b2)', @equipo_codigo = @cod,
                 @desde = @t_pz, @intervencion_id = @iid, @motivo = N'Pieza cambiada en la orden de mantenimiento (siembra 1b2).';
        END
        ELSE IF @paso = 'POSTURA_CIERRA'
            EXEC dbo.sp_vx_postura_registrar @actor_id = @a, @equipo_codigo = @cod, @fin = @t_lev, @motivo = N'Baliza: CERO levantado tras el mantenimiento (siembra 1b2).';
        ELSE IF @paso = 'REGRESO'
            EXEC dbo.sp_vx_equipo_mover @actor_id = @a, @tipo_activo = 'EQUIPO', @activo_id = @eqtxt, @lugar_id = @linea2, @nota = N'Regresa a la linea 2 tras el mantenimiento (siembra 1b2)', @fuente = 'MANUAL', @desde = @t_reg;
        COMMIT;
        SET @hechos += 1;
    END TRY
    BEGIN CATCH
        SET @en = ERROR_NUMBER(); SET @em = LEFT(CONCAT(@paso, N': ', ERROR_MESSAGE()), 400);
        IF @@TRANCOUNT > 0 ROLLBACK;
        IF @en = 50900 SET @stop = 1;   -- choque real: se detiene; se registra y, tras volcar los errores, se relanza
        INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle) VALUES (@tabla, CONCAT(@cod, N'|', @paso), @mes, @f0, 'SIEMBRA_1B2_LOTE_A', @em);
    END CATCH
    FETCH cs INTO @cod, @paso;
END
CLOSE cs; DEALLOCATE cs;
PRINT '# pasos del ciclo de apagados hechos ahora=' + CAST(@hechos AS VARCHAR(9));
--#INCLUDE errores_fin.inc.sql
IF @stop = 1 THROW 50900, N'CHOQUE detectado en un paso (ROLLBACK de ese paso). Revisa MinadoError y las lecturas en marcha del CERO.', 1;
