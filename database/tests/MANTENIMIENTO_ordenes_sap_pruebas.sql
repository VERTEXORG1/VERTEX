-- ============================================================
-- MANTENIMIENTO_ordenes_sap_pruebas.sql  (VERTEX_V2; solo comprueba, NO deja ningun dato: cada lote va en BEGIN TRANSACTION ... ROLLBACK)
-- Ejecutar: sqlcmd -S localhost -E -C -d VERTEX_V2 -I -f 65001 -b -s"|" -W -i MANTENIMIENTO_ordenes_sap_pruebas.sql | grep -E "^(RES|FALLO|NOTA)\|"
-- Resultados: lineas RES| (prueba|casos|ok), FALLO| (causa) y NOTA|. Los procedimientos tambien emiten sus filas de salida (ruido).
-- Prueba dbo.sp_vx_ordenes_cargar_v2 y dbo.sp_vx_ordenes_confirmar_v2 reales (sin tocarlos):
--   A  cargar y confirmar una orden electrica y una mecanica para CADA CERO (v2.Equipos con TiposEquipo.grupo = 'CERO'); ubicacion ausente = NULL.
--   B  columnas faltantes (varias a la vez, todas nombradas); ubicacion vacia o inexistente; equipo que no es CERO / no existe.
--   C  ultima orden posterior a la programada (y la igual, valida); numero repetido en el archivo y ya existente; tipo ambiguo; mas de 2000 filas.
--   D  rol sin permiso (cargar y confirmar); confirmar dos veces.
--   E  sin restos: cuentas de Intervenciones, CargasOrdenesMant, AuditoriaAcciones y CambiosEstado iguales a las del inicio.
-- ============================================================
SET NOCOUNT ON; SET QUOTED_IDENTIFIER ON; SET ANSI_NULLS ON;
GO
IF OBJECT_ID('tempdb..#base') IS NOT NULL DROP TABLE #base;
SELECT (SELECT COUNT(*) FROM v2.Intervenciones) AS i, (SELECT COUNT(*) FROM v2.CargasOrdenesMant) AS c,
       (SELECT COUNT(*) FROM dbo.AuditoriaAcciones) AS a, (SELECT COUNT(*) FROM v2.CambiosEstado) AS ce,
       (SELECT COUNT(*) FROM v2.Intervenciones WHERE numero_sap LIKE 'T9%') AS t9 INTO #base;
GO
-- ===== A: 70 CEROS x (electrica + mecanica): cargar y confirmar =====
DECLARE @r TABLE(caso VARCHAR(60), ok BIT, detalle NVARCHAR(400));
DECLARE @adm UNIQUEIDENTIFIER = (SELECT TOP 1 u.usuario_id FROM v2.Usuarios u JOIN v2.UsuarioRoles ur ON ur.usuario_id = u.usuario_id JOIN v2.Roles r ON r.rol_id = ur.rol_id WHERE r.codigo = 'ADMINISTRADOR' AND u.activo = 1 ORDER BY u.username);
DECLARE @map NVARCHAR(MAX) = N'{"numero_sap":"numero_sap","equipo":"equipo","fecha_programada":"fecha_programada","fecha_ultima_sap":"fecha_ultima_sap","descripcion":"descripcion"}';
DECLARE @c TABLE(id INT IDENTITY PRIMARY KEY, codigo VARCHAR(30), equipo_num SMALLINT);
INSERT @c (codigo, equipo_num) SELECT e.codigo, e.equipo_num FROM v2.Equipos e JOIN v2.TiposEquipo te ON te.tipo_equipo_num = e.tipo_equipo_num AND te.grupo = 'CERO' ORDER BY e.codigo;
DECLARE @n INT = (SELECT COUNT(*) FROM @c), @i INT = 1, @cod VARCHAR(30), @en SMALLINT, @filas NVARCHAR(MAX), @cid INT, @ok BIT, @det NVARCHAR(400), @nE INT, @nM INT, @nUb INT, @est VARCHAR(10), @pr DATE, @ul DATE;
IF @adm IS NULL INSERT @r VALUES ('A sin administrador', 0, 'no hay usuario ADMINISTRADOR activo');
INSERT @r VALUES ('A cuenta de CEROS', CASE WHEN @n = 70 THEN 1 ELSE 0 END, CONCAT('ceros=', @n));
BEGIN TRANSACTION;
WHILE @i <= @n AND @adm IS NOT NULL
BEGIN
    SELECT @cod = codigo, @en = equipo_num FROM @c WHERE id = @i;
    SET @filas = CONCAT(N'[{"fila":2,"numero_sap":"T9', RIGHT(CONCAT('000', @i), 3), N'E","equipo":"', @cod, N'","fecha_programada":"2026-12-15","fecha_ultima_sap":"2026-09-01","tipo":"Eléctrico","descripcion":"prueba e"},',
                        N'{"fila":3,"numero_sap":"T9', RIGHT(CONCAT('000', @i), 3), N'M","equipo":"', @cod, N'","fecha_programada":"2026-12-20","fecha_ultima_sap":"2026-09-05","tipo":"MECÁNICO","descripcion":"prueba m"}]');
    BEGIN TRY
        EXEC dbo.sp_vx_ordenes_cargar_v2 @actor_id = @adm, @filas = @filas, @mapeo = @map, @columna_tipo = 'tipo', @archivo_hash = NULL;
        SELECT @cid = MAX(carga_id) FROM v2.CargasOrdenesMant;
        SELECT @est = estado FROM v2.CargasOrdenesMant WHERE carga_id = @cid;
        EXEC dbo.sp_vx_ordenes_confirmar_v2 @actor_id = @adm, @carga_id = @cid;
        SELECT @est = estado FROM v2.CargasOrdenesMant WHERE carga_id = @cid;
        SELECT @nE = SUM(CASE WHEN especialidad = 'ELECTRICA' AND tipo_mantenimiento = 'ELECTRICO' THEN 1 ELSE 0 END),
               @nM = SUM(CASE WHEN especialidad = 'MECANICA' AND tipo_mantenimiento = 'MECANICO' THEN 1 ELSE 0 END),
               @nUb = SUM(CASE WHEN ubicacion_id IS NULL THEN 1 ELSE 0 END)
        FROM v2.Intervenciones WHERE carga_id = @cid AND equipo_num = @en AND clase = 'PREVENTIVO' AND estado = 'ABIERTA' AND origen = 'ARCHIVO';
        SELECT @pr = fecha_programada_sap, @ul = fecha_ultima_sap FROM v2.Intervenciones WHERE numero_sap = CONCAT('T9', RIGHT(CONCAT('000', @i), 3), 'E');
        SET @ok = CASE WHEN @est = 'CONFIRMADO' AND @nE = 1 AND @nM = 1 AND @nUb = 2 AND @pr = '2026-12-15' AND @ul = '2026-09-01' THEN 1 ELSE 0 END;
        SET @det = CONCAT('carga=', @cid, ' estado=', @est, ' E=', @nE, ' M=', @nM, ' ubicNULL=', @nUb, ' prog=', @pr, ' ult=', @ul);
        INSERT @r VALUES (CONCAT('A ', @cod), @ok, @det);
    END TRY
    BEGIN CATCH
        INSERT @r VALUES (CONCAT('A ', @cod), 0, CONCAT(ERROR_NUMBER(), ' ', ERROR_MESSAGE()));
        IF XACT_STATE() <> 1 BEGIN IF @@TRANCOUNT > 0 ROLLBACK; BEGIN TRANSACTION; END
    END CATCH
    SET @i += 1;
END
-- 140 ordenes y 70 cargas dentro de la transaccion, antes del rollback
DECLARE @ord INT = (SELECT COUNT(*) FROM v2.Intervenciones WHERE numero_sap LIKE 'T9%'), @conf INT = (SELECT COUNT(*) FROM v2.CargasOrdenesMant WHERE estado = 'CONFIRMADO' AND carga_id > (SELECT c FROM #base));
INSERT @r VALUES ('A total ordenes T9', CASE WHEN @ord = 2 * @n THEN 1 ELSE 0 END, CONCAT('ordenes=', @ord, ' esperadas=', 2 * @n));
INSERT @r VALUES ('A cargas confirmadas', CASE WHEN @conf >= @n THEN 1 ELSE 0 END, CONCAT('confirmadas=', @conf));
IF @@TRANCOUNT > 0 ROLLBACK;
SELECT CONCAT('RES|A cargar y confirmar E+M por CERO|', COUNT(*), '|', SUM(CAST(ok AS INT))) FROM @r;
SELECT CONCAT('FALLO|', caso, '|', detalle) FROM @r WHERE ok = 0;
GO
-- ===== B/C/D: casos negativos, cada uno en su transaccion (el procedimiento usa XACT_ABORT: tras un error se deshace) =====
DECLARE @r TABLE(caso VARCHAR(70), esperado VARCHAR(10), obtenido VARCHAR(10), ok BIT, detalle NVARCHAR(400));
DECLARE @adm UNIQUEIDENTIFIER = (SELECT TOP 1 u.usuario_id FROM v2.Usuarios u JOIN v2.UsuarioRoles ur ON ur.usuario_id = u.usuario_id JOIN v2.Roles r ON r.rol_id = ur.rol_id WHERE r.codigo = 'ADMINISTRADOR' AND u.activo = 1 ORDER BY u.username);
DECLARE @tec UNIQUEIDENTIFIER = (SELECT TOP 1 u.usuario_id FROM v2.Usuarios u JOIN v2.UsuarioRoles ur ON ur.usuario_id = u.usuario_id JOIN v2.Roles r ON r.rol_id = ur.rol_id WHERE r.codigo = 'TECNICO_OPERATIVO' AND u.activo = 1
                                 AND NOT EXISTS (SELECT 1 FROM v2.UsuarioRoles x JOIN v2.Roles y ON y.rol_id = x.rol_id WHERE x.usuario_id = u.usuario_id AND y.codigo IN ('ADMINISTRADOR', 'ING_MANTENIMIENTO')) ORDER BY u.username);
DECLARE @cero VARCHAR(30) = (SELECT TOP 1 e.codigo FROM v2.Equipos e JOIN v2.TiposEquipo te ON te.tipo_equipo_num = e.tipo_equipo_num AND te.grupo = 'CERO' ORDER BY e.codigo);
DECLARE @noCero VARCHAR(30) = (SELECT TOP 1 e.codigo FROM v2.Equipos e JOIN v2.TiposEquipo te ON te.tipo_equipo_num = e.tipo_equipo_num AND te.grupo <> 'CERO' ORDER BY e.codigo);
IF @adm IS NULL INSERT @r VALUES ('sin ADMINISTRADOR', 'x', 'x', 0, 'falta usuario');
IF @tec IS NULL INSERT @r VALUES ('sin TECNICO_OPERATIVO puro', 'x', 'x', 0, 'falta usuario');
IF @noCero IS NULL INSERT @r VALUES ('sin equipo que no sea CERO', 'x', 'x', 0, 'falta equipo');
DECLARE @mapOk NVARCHAR(MAX) = N'{"numero_sap":"numero_sap","equipo":"equipo","fecha_programada":"fecha_programada","fecha_ultima_sap":"fecha_ultima_sap"}';
DECLARE @caso TABLE(id INT IDENTITY PRIMARY KEY, nombre VARCHAR(70), actor UNIQUEIDENTIFIER, mapeo NVARCHAR(MAX), filas NVARCHAR(MAX), esperado VARCHAR(10), debe NVARCHAR(100), confirmar BIT);
DECLARE @f NVARCHAR(MAX);
-- B: columnas faltantes
INSERT @caso (nombre, actor, mapeo, filas, esperado, debe) VALUES
 ('B1 faltan fecha_programada y fecha_ultima_sap', @adm, N'{"numero_sap":"numero_sap","equipo":"equipo"}', CONCAT(N'[{"fila":2,"numero_sap":"T9001","equipo":"', @cero, N'","tipo":"Eléctrico"}]'), '50400', N'fecha_programada, fecha_ultima_sap'),
 ('B2 faltan las cuatro obligatorias', @adm, N'{"descripcion":"descripcion"}', N'[{"fila":2,"descripcion":"x","tipo":"Eléctrico"}]', '50400', N'numero_sap, equipo, fecha_programada, fecha_ultima_sap'),
 ('B3 faltan equipo y fecha_ultima_sap', @adm, N'{"numero_sap":"numero_sap","fecha_programada":"fecha_programada"}', N'[{"fila":2,"numero_sap":"T9001","fecha_programada":"2026-12-15","tipo":"Eléctrico"}]', '50400', N'equipo, fecha_ultima_sap'),
 ('B4 la columna del tipo no viene en el archivo', @adm, @mapOk, CONCAT(N'[{"fila":2,"numero_sap":"T9001","equipo":"', @cero, N'","fecha_programada":"2026-12-15","fecha_ultima_sap":"2026-09-01"}]'), '50400', N'tipo'),
 ('B5 equipo que no es CERO', @adm, @mapOk, CONCAT(N'[{"fila":2,"numero_sap":"T9001","equipo":"', @noCero, N'","fecha_programada":"2026-12-15","fecha_ultima_sap":"2026-09-01","tipo":"Eléctrico"}]'), '50400', N'no es un CERO'),
 ('B6 equipo inexistente', @adm, @mapOk, N'[{"fila":2,"numero_sap":"T9001","equipo":"CERO-999","fecha_programada":"2026-12-15","fecha_ultima_sap":"2026-09-01","tipo":"Eléctrico"}]', '50400', N'no existe'),
 ('B7 fecha_ultima_sap vacia en la fila', @adm, @mapOk, CONCAT(N'[{"fila":2,"numero_sap":"T9001","equipo":"', @cero, N'","fecha_programada":"2026-12-15","fecha_ultima_sap":"","tipo":"Eléctrico"}]'), '50400', N'fecha_ultima_sap'),
 -- C
 ('C1 ultima orden posterior a la programada', @adm, @mapOk, CONCAT(N'[{"fila":2,"numero_sap":"T9001","equipo":"', @cero, N'","fecha_programada":"2026-09-01","fecha_ultima_sap":"2026-12-15","tipo":"Eléctrico"}]'), '50400', N'no puede ser posterior'),
 ('C2 posterior por un dia (fila 3)', @adm, @mapOk, CONCAT(N'[{"fila":2,"numero_sap":"T9001","equipo":"', @cero, N'","fecha_programada":"2026-09-01","fecha_ultima_sap":"2026-09-01","tipo":"Eléctrico"},{"fila":3,"numero_sap":"T9002","equipo":"', @cero, N'","fecha_programada":"2026-09-01","fecha_ultima_sap":"2026-09-02","tipo":"Eléctrico"}]'), '50400', N'Fila 3'),
 ('C3 numero repetido en el archivo', @adm, @mapOk, CONCAT(N'[{"fila":2,"numero_sap":"T9001","equipo":"', @cero, N'","fecha_programada":"2026-12-15","fecha_ultima_sap":"2026-09-01","tipo":"Eléctrico"},{"fila":3,"numero_sap":"T9001","equipo":"', @cero, N'","fecha_programada":"2026-12-16","fecha_ultima_sap":"2026-09-01","tipo":"Mecánico"}]'), '50409', N'repetido'),
 ('C5 fecha programada ilegible', @adm, @mapOk, CONCAT(N'[{"fila":2,"numero_sap":"T9001","equipo":"', @cero, N'","fecha_programada":"pronto","fecha_ultima_sap":"2026-09-01","tipo":"Eléctrico"}]'), '50400', N'no valida'),
 -- D
 ('D1 cargar con rol sin permiso', @tec, @mapOk, CONCAT(N'[{"fila":2,"numero_sap":"T9001","equipo":"', @cero, N'","fecha_programada":"2026-12-15","fecha_ultima_sap":"2026-09-01","tipo":"Eléctrico"}]'), '50403', NULL);
-- C6: mas de 2000 filas
SET @f = (SELECT CONCAT('[', STRING_AGG(CAST(CONCAT(N'{"fila":', value + 2, N',"numero_sap":"T9X', value, N'","equipo":"', @cero, N'","fecha_programada":"2026-12-15","fecha_ultima_sap":"2026-09-01","tipo":"Eléctrico"}') AS NVARCHAR(MAX)), ','), ']') FROM GENERATE_SERIES(1, 2001));
INSERT @caso (nombre, actor, mapeo, filas, esperado, debe) VALUES ('C6 mas de 2000 filas', @adm, @mapOk, @f, '50400', N'2000');
-- D2/D3/C7 se hacen aparte (necesitan una carga previa)
DECLARE @i INT = 1, @n INT = (SELECT COUNT(*) FROM @caso), @nom VARCHAR(70), @act UNIQUEIDENTIFIER, @mp NVARCHAR(MAX), @fl NVARCHAR(MAX), @esp VARCHAR(10), @deb NVARCHAR(100), @en VARCHAR(10), @em NVARCHAR(500), @cid INT, @c0 INT;
WHILE @i <= @n
BEGIN
    SELECT @nom = nombre, @act = actor, @mp = mapeo, @fl = filas, @esp = esperado, @deb = debe FROM @caso WHERE id = @i;
    SET @en = 'ninguno'; SET @em = N'';
    BEGIN TRANSACTION;
    BEGIN TRY
        EXEC dbo.sp_vx_ordenes_cargar_v2 @actor_id = @act, @filas = @fl, @mapeo = @mp, @columna_tipo = 'tipo', @archivo_hash = NULL;
    END TRY
    BEGIN CATCH
        SET @en = CAST(ERROR_NUMBER() AS VARCHAR(10)); SET @em = ERROR_MESSAGE();
    END CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @r VALUES (@nom, @esp, @en, CASE WHEN @en = @esp AND (@deb IS NULL OR @em LIKE N'%' + @deb + N'%') THEN 1 ELSE 0 END, LEFT(CONCAT(@em, N''), 300));
    SET @i += 1;
END
-- C4: numero SAP que ya existe en VERTEX (se carga una vez y se repite)
BEGIN TRANSACTION;
SET @en = 'ninguno'; SET @em = N'';
BEGIN TRY
    SET @fl = CONCAT(N'[{"fila":2,"numero_sap":"T9001","equipo":"', @cero, N'","fecha_programada":"2026-12-15","fecha_ultima_sap":"2026-09-01","tipo":"Eléctrico"}]');
    EXEC dbo.sp_vx_ordenes_cargar_v2 @actor_id = @adm, @filas = @fl, @mapeo = @mapOk, @columna_tipo = 'tipo', @archivo_hash = NULL;
    EXEC dbo.sp_vx_ordenes_cargar_v2 @actor_id = @adm, @filas = @fl, @mapeo = @mapOk, @columna_tipo = 'tipo', @archivo_hash = NULL;
END TRY
BEGIN CATCH
    SET @en = CAST(ERROR_NUMBER() AS VARCHAR(10)); SET @em = ERROR_MESSAGE();
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
INSERT @r VALUES ('C4 numero que ya existe en VERTEX', '50409', @en, CASE WHEN @en = '50409' AND @em LIKE N'%ya existe%' THEN 1 ELSE 0 END, LEFT(@em, 300));
-- C7: tipo ambiguo / desconocido: la carga nace con sin_clasificar y confirmar la rechaza (50409)
BEGIN TRANSACTION;
SET @en = 'ninguno'; SET @em = N'';
BEGIN TRY
    SET @fl = CONCAT(N'[{"fila":2,"numero_sap":"T9001","equipo":"', @cero, N'","fecha_programada":"2026-12-15","fecha_ultima_sap":"2026-09-01","tipo":"Electromecánico"},{"fila":3,"numero_sap":"T9002","equipo":"', @cero, N'","fecha_programada":"2026-12-15","fecha_ultima_sap":"2026-09-01","tipo":"Civil"}]');
    EXEC dbo.sp_vx_ordenes_cargar_v2 @actor_id = @adm, @filas = @fl, @mapeo = @mapOk, @columna_tipo = 'tipo', @archivo_hash = NULL;
    SELECT @cid = MAX(carga_id) FROM v2.CargasOrdenesMant;
    INSERT @r VALUES ('C7a tipo ambiguo y desconocido: sin_clasificar = 2', '2', CAST((SELECT sin_clasificar FROM v2.CargasOrdenesMant WHERE carga_id = @cid) AS VARCHAR(10)), CASE WHEN (SELECT sin_clasificar FROM v2.CargasOrdenesMant WHERE carga_id = @cid) = 2 THEN 1 ELSE 0 END, N'');
    EXEC dbo.sp_vx_ordenes_confirmar_v2 @actor_id = @adm, @carga_id = @cid;
END TRY
BEGIN CATCH
    SET @en = CAST(ERROR_NUMBER() AS VARCHAR(10)); SET @em = ERROR_MESSAGE();
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
INSERT @r VALUES ('C7b confirmar con ordenes sin clasificar', '50409', @en, CASE WHEN @en = '50409' AND @em LIKE N'%por clasificar%' THEN 1 ELSE 0 END, LEFT(@em, 300));
-- D2 confirmar con rol sin permiso (la carga la hizo el administrador); D3 confirmar dos veces; B8 ubicacion vacia o inexistente queda NULL
BEGIN TRANSACTION;
SET @en = 'ninguno'; SET @em = N'';
BEGIN TRY
    SET @fl = CONCAT(N'[{"fila":2,"numero_sap":"T9001","equipo":"', @cero, N'","fecha_programada":"2026-12-15","fecha_ultima_sap":"2026-09-01","tipo":"Eléctrico"}]');
    EXEC dbo.sp_vx_ordenes_cargar_v2 @actor_id = @adm, @filas = @fl, @mapeo = @mapOk, @columna_tipo = 'tipo', @archivo_hash = NULL;
    SELECT @cid = MAX(carga_id) FROM v2.CargasOrdenesMant;
    EXEC dbo.sp_vx_ordenes_confirmar_v2 @actor_id = @tec, @carga_id = @cid;
END TRY
BEGIN CATCH
    SET @en = CAST(ERROR_NUMBER() AS VARCHAR(10)); SET @em = ERROR_MESSAGE();
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
INSERT @r VALUES ('D2 confirmar con rol sin permiso', '50403', @en, CASE WHEN @en = '50403' THEN 1 ELSE 0 END, LEFT(@em, 300));
BEGIN TRANSACTION;
SET @en = 'ninguno'; SET @em = N'';
BEGIN TRY
    EXEC dbo.sp_vx_ordenes_cargar_v2 @actor_id = @adm, @filas = @fl, @mapeo = @mapOk, @columna_tipo = 'tipo', @archivo_hash = NULL;
    SELECT @cid = MAX(carga_id) FROM v2.CargasOrdenesMant;
    EXEC dbo.sp_vx_ordenes_confirmar_v2 @actor_id = @adm, @carga_id = @cid;
    EXEC dbo.sp_vx_ordenes_confirmar_v2 @actor_id = @adm, @carga_id = @cid;
END TRY
BEGIN CATCH
    SET @en = CAST(ERROR_NUMBER() AS VARCHAR(10)); SET @em = ERROR_MESSAGE();
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
INSERT @r VALUES ('D3 confirmar dos veces', '50409', @en, CASE WHEN @en = '50409' AND @em LIKE N'%ya esta confirmada%' THEN 1 ELSE 0 END, LEFT(@em, 300));
-- B8: con la columna ubicacion en el mapeo, vacia o inexistente -> NULL sin error
BEGIN TRANSACTION;
SET @en = 'ninguno'; SET @em = N''; DECLARE @nub INT = -1;
BEGIN TRY
    SET @fl = CONCAT(N'[{"fila":2,"numero_sap":"T9001","equipo":"', @cero, N'","fecha_programada":"2026-12-15","fecha_ultima_sap":"2026-09-01","tipo":"Eléctrico","ubicacion":""},{"fila":3,"numero_sap":"T9002","equipo":"', @cero, N'","fecha_programada":"2026-12-15","fecha_ultima_sap":"2026-09-01","tipo":"Mecánico","ubicacion":"NO EXISTE ESTA UBICACION"}]');
    DECLARE @mapU NVARCHAR(MAX) = N'{"numero_sap":"numero_sap","equipo":"equipo","fecha_programada":"fecha_programada","fecha_ultima_sap":"fecha_ultima_sap","ubicacion":"ubicacion"}';
    EXEC dbo.sp_vx_ordenes_cargar_v2 @actor_id = @adm, @filas = @fl, @mapeo = @mapU, @columna_tipo = 'tipo', @archivo_hash = NULL;
    SELECT @nub = COUNT(*) FROM v2.Intervenciones WHERE numero_sap IN ('T9001', 'T9002') AND ubicacion_id IS NULL;
END TRY
BEGIN CATCH
    SET @en = CAST(ERROR_NUMBER() AS VARCHAR(10)); SET @em = ERROR_MESSAGE();
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
INSERT @r VALUES ('B8 ubicacion vacia/inexistente queda NULL', 'ninguno', @en, CASE WHEN @en = 'ninguno' AND @nub = 2 THEN 1 ELSE 0 END, CONCAT('sin_ubicacion=', @nub, ' ', @em));
SELECT CONCAT('RES|B/C/D casos negativos|', COUNT(*), '|', SUM(CAST(ok AS INT))) FROM @r;
SELECT CONCAT('FALLO|', caso, '|esperado=', esperado, ' obtenido=', obtenido, '|', detalle) FROM @r WHERE ok = 0;
SELECT CONCAT('NOTA|', caso, '|', obtenido, '|', LEFT(detalle, 120)) FROM @r WHERE ok = 1;
GO
-- ===== E: sin restos =====
DECLARE @a INT = (SELECT COUNT(*) FROM v2.Intervenciones), @b INT = (SELECT COUNT(*) FROM v2.CargasOrdenesMant), @c INT = (SELECT COUNT(*) FROM dbo.AuditoriaAcciones),
        @d INT = (SELECT COUNT(*) FROM v2.CambiosEstado), @e INT = (SELECT COUNT(*) FROM v2.Intervenciones WHERE numero_sap LIKE 'T9%');
SELECT CONCAT('RES|E sin restos (Intervenciones, Cargas, Auditoria, CambiosEstado, T9)|5|',
       (CASE WHEN @a = i THEN 1 ELSE 0 END) + (CASE WHEN @b = c THEN 1 ELSE 0 END) + (CASE WHEN @c = a THEN 1 ELSE 0 END) + (CASE WHEN @d = ce THEN 1 ELSE 0 END) + (CASE WHEN @e = t9 THEN 1 ELSE 0 END))
FROM #base;
SELECT CONCAT('FALLO|E restos|antes i=', i, ' c=', c, ' a=', a, ' ce=', ce, ' t9=', t9, '|despues i=', (SELECT COUNT(*) FROM v2.Intervenciones), ' c=', (SELECT COUNT(*) FROM v2.CargasOrdenesMant), ' a=', (SELECT COUNT(*) FROM dbo.AuditoriaAcciones), ' ce=', (SELECT COUNT(*) FROM v2.CambiosEstado))
FROM #base WHERE i <> (SELECT COUNT(*) FROM v2.Intervenciones) OR c <> (SELECT COUNT(*) FROM v2.CargasOrdenesMant) OR a <> (SELECT COUNT(*) FROM dbo.AuditoriaAcciones) OR ce <> (SELECT COUNT(*) FROM v2.CambiosEstado) OR t9 <> (SELECT COUNT(*) FROM v2.Intervenciones WHERE numero_sap LIKE 'T9%');
SELECT CONCAT('NOTA|base|i=', i, ' c=', c, ' a=', a, ' ce=', ce) FROM #base;
DROP TABLE #base;
GO
