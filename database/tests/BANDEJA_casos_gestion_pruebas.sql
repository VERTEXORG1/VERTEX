-- ============================================================
-- BANDEJA_casos_gestion_pruebas.sql  (VERTEX_V2; solo comprueba, NO deja ningun dato: cada lote va en BEGIN TRANSACTION ... ROLLBACK)
-- Ejecutar: sqlcmd -S localhost -E -C -d VERTEX_V2 -I -f 65001 -b -s"|" -W -i BANDEJA_casos_gestion_pruebas.sql
-- Resultados: lineas que empiezan por RES| (prueba|casos|ok), FALLO| (causa) y NOTA|. El procedimiento tambien emite su fila de salida (ruido).
-- Llama al procedimiento real (corregido el 16/12 tras el error 468 de intercalacion en #m). Sin usuarios activos ING_MANTENIMIENTO y TECNICO salen como FALLO «sin usuario».
-- Prueba dbo.sp_vx_caso_gestionar_v2 y v2.CasosGestion (V087) con EXECUTE AS USER = 'app_demo_user'.
-- ============================================================
SET NOCOUNT ON; SET QUOTED_IDENTIFIER ON; SET ANSI_NULLS ON;
GO
-- ===== A1: ANOTAR «Limpieza programada» en cada CERO y cada origen/tipo que tenga casos =====
DECLARE @r TABLE(prueba VARCHAR(60), cero VARCHAR(30), caso VARCHAR(40), ok BIT, detalle NVARCHAR(400));
DECLARE @adm UNIQUEIDENTIFIER = (SELECT TOP 1 u.usuario_id FROM v2.Usuarios u JOIN v2.UsuarioRoles ur ON ur.usuario_id = u.usuario_id JOIN v2.Roles r ON r.rol_id = ur.rol_id WHERE r.codigo = 'ADMINISTRADOR' AND u.activo = 1 ORDER BY u.username);
DECLARE @cz SMALLINT = (SELECT causa_id FROM v2.CausasParo WHERE codigo = 'LIMPIEZA_PROGRAMADA');
DECLARE @chkEv INT = (SELECT CHECKSUM_AGG(CHECKSUM(*)) FROM v2.Eventos), @nEv INT = (SELECT COUNT(*) FROM v2.Eventos);
DECLARE @c TABLE(id INT IDENTITY PRIMARY KEY, cero VARCHAR(30), origen CHAR(2), tipo VARCHAR(20), clave BIGINT);
INSERT @c (cero, origen, tipo, clave)
SELECT q.codigo, 'EV', e.tipo, MIN(e.evento_id) FROM v2.Eventos e JOIN v2.Equipos q ON q.equipo_num = e.equipo_num
WHERE q.codigo LIKE 'CERO-%' AND e.tipo <> 'POSTURA' GROUP BY q.codigo, e.tipo
UNION ALL SELECT q.codigo, 'PA', 'PROPUESTO', MIN(p.paro_id) FROM v2.Paros p JOIN v2.Equipos q ON q.equipo_num = p.equipo_num
WHERE q.codigo LIKE 'CERO-%' AND p.estado = 'PROPUESTO' GROUP BY q.codigo
UNION ALL SELECT q.codigo, 'CE', 'PENDIENTE', MIN(c.cambio_num) FROM v2.CambiosEstado c JOIN v2.Equipos q ON q.equipo_num = c.equipo_num
WHERE q.codigo LIKE 'CERO-%' AND c.estado = 'PENDIENTE' AND c.tipo <> 'LECT_SIN_IDENT' GROUP BY q.codigo;
DECLARE @i INT = 1, @n INT = (SELECT COUNT(*) FROM @c), @cero VARCHAR(30), @o CHAR(2), @t VARCHAR(20), @k BIGINT, @nota NVARCHAR(100) = N'Prueba bandeja limpieza',
        @ge VARCHAR(10), @gc SMALLINT, @gu UNIQUEIDENTIFIER, @gn NVARCHAR(500), @fe VARCHAR(12), @fc SMALLINT, @ok BIT, @det NVARCHAR(400), @nfilas INT = 0;
BEGIN TRANSACTION;


WHILE @i <= @n
BEGIN
    SELECT @cero = cero, @o = origen, @t = tipo, @k = clave FROM @c WHERE id = @i;
    SET @ge = NULL; SET @gc = NULL; SET @gu = NULL; SET @gn = NULL; SET @fe = NULL; SET @fc = NULL;
    BEGIN TRY
        EXECUTE AS USER = 'app_demo_user';
        EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = @o, @clave = @k, @accion = 'ANOTAR', @causa_id = @cz, @nota = @nota;
        REVERT;
        SELECT @ge = g.estado, @gc = g.causa_id, @gu = g.usuario_id, @gn = g.nota FROM v2.CasosGestion g WHERE g.origen = @o AND g.clave = @k;
        SET @ok = CASE WHEN @ge = 'CERRADO' AND @gc = @cz AND @gu = @adm AND @gn = @nota THEN 1 ELSE 0 END;
        SET @det = CONCAT('g=', @ge, '/', @gc);
        IF @o = 'PA'
        BEGIN
            SELECT @fe = estado, @fc = causa_id FROM v2.Paros WHERE paro_id = @k;
            IF NOT (@fe = 'CONFIRMADO' AND @fc = @cz) SET @ok = 0;
            SET @det = CONCAT(@det, ' paro=', @fe, '/', @fc);
        END
        IF @o = 'CE'
        BEGIN
            SELECT @fe = estado FROM v2.CambiosEstado WHERE cambio_num = @k;
            IF @fe <> 'CLASIFICADO' SET @ok = 0;
            SET @det = CONCAT(@det, ' ce=', @fe);
        END
        INSERT @r VALUES (CONCAT('A1 ', @o, ' ', @t), @cero, CONCAT(@o, ':', @k), @ok, @det);
    END TRY
    BEGIN CATCH
        SET @det = CONCAT(ERROR_NUMBER(), ' ', ERROR_MESSAGE());
        IF XACT_STATE() <> 1 AND @@TRANCOUNT > 0 ROLLBACK;
        IF USER_NAME() = 'app_demo_user' REVERT;
        IF @@TRANCOUNT = 0 BEGIN BEGIN TRANSACTION;    END

        INSERT @r VALUES (CONCAT('A1 ', @o, ' ', @t), @cero, CONCAT(@o, ':', @k), 0, @det);
    END CATCH
    SET @i += 1;
END
DECLARE @chk2 INT = (SELECT CHECKSUM_AGG(CHECKSUM(*)) FROM v2.Eventos), @n2 INT = (SELECT COUNT(*) FROM v2.Eventos);
INSERT @r VALUES ('A1 Eventos sin cambios', NULL, NULL, CASE WHEN @chkEv = @chk2 AND @nEv = @n2 THEN 1 ELSE 0 END, NULL);
SELECT 'RES', prueba, COUNT(*) n, SUM(CAST(ok AS INT)) ok, COUNT(DISTINCT cero) ceros FROM @r GROUP BY prueba ORDER BY prueba;
SELECT 'FALLO', prueba, cero, caso, detalle FROM @r WHERE ok = 0;
SELECT 'NOTA', CONCAT(origen, ' ', tipo, ': ', COUNT(DISTINCT cero), ' CEROS con caso de 70') FROM @c GROUP BY origen, tipo;
IF @@TRANCOUNT > 0 ROLLBACK;
GO

-- ===== A2: grupos (sobrecarga con @hasta, paros de doble motor) =====

DECLARE @r TABLE(prueba VARCHAR(80), cero VARCHAR(30), caso VARCHAR(40), ok BIT, detalle NVARCHAR(400));
DECLARE @adm UNIQUEIDENTIFIER = (SELECT TOP 1 u.usuario_id FROM v2.Usuarios u JOIN v2.UsuarioRoles ur ON ur.usuario_id = u.usuario_id JOIN v2.Roles r ON r.rol_id = ur.rol_id WHERE r.codigo = 'ADMINISTRADOR' AND u.activo = 1 ORDER BY u.username);
DECLARE @cz SMALLINT = (SELECT causa_id FROM v2.CausasParo WHERE codigo = 'LIMPIEZA_PROGRAMADA'), @cz2 SMALLINT = (SELECT causa_id FROM v2.CausasParo WHERE codigo = 'STANDBY_PRODUCCION');
DECLARE @ev BIGINT = (SELECT MIN(evento_id) FROM v2.Eventos WHERE tipo = 'ALARMA' AND equipo_num IS NOT NULL),
        @pa BIGINT = (SELECT MIN(paro_id) FROM v2.Paros WHERE estado = 'PROPUESTO' AND equipo_num IS NOT NULL),
        @ce BIGINT = (SELECT MIN(cambio_num) FROM v2.CambiosEstado WHERE estado = 'PENDIENTE' AND tipo <> 'LECT_SIN_IDENT' AND equipo_num IS NOT NULL),
        @pac BIGINT = (SELECT MIN(p.paro_id) FROM v2.Paros p WHERE p.estado = 'CONFIRMADO' AND p.causa_id <> (SELECT causa_id FROM v2.CausasParo WHERE codigo = 'LIMPIEZA_PROGRAMADA')
                       AND NOT EXISTS (SELECT 1 FROM v2.CasosGestion g WHERE g.origen = 'PA' AND g.clave = p.paro_id)
                       AND (SELECT COUNT(*) FROM v2.Paros p2 WHERE p2.equipo_num = p.equipo_num AND p2.inicio = p.inicio AND ISNULL(p2.fin,'9999-12-31') = ISNULL(p.fin,'9999-12-31') AND p2.estado <> 'DESCARTADO') = 1),
        @evx BIGINT, @u UNIQUEIDENTIFIER, @stage INT, @ok BIT, @det NVARCHAR(400), @n0 INT, @t1 BIGINT, @t2 BIGINT, @en INT, @em NVARCHAR(400), @a NVARCHAR(MAX);

DECLARE @g TABLE(id INT IDENTITY PRIMARY KEY, eq SMALLINT, inv SMALLINT, k BIGINT, i1 DATETIME2(3), h DATETIME2(3));
;WITH s AS (SELECT e.evento_id, e.equipo_num, e.inversor_num, e.instante, ROW_NUMBER() OVER (PARTITION BY e.equipo_num, e.inversor_num ORDER BY e.instante, e.evento_id) rn,
                   COUNT(*) OVER (PARTITION BY e.equipo_num, e.inversor_num) c
            FROM v2.Eventos e JOIN v2.Equipos q ON q.equipo_num = e.equipo_num WHERE e.tipo = 'SOBRECARGA' AND e.inversor_num IS NOT NULL AND q.codigo LIKE 'CERO-%')
INSERT @g (eq, inv, k, i1, h)
SELECT TOP 10 a.equipo_num, a.inversor_num, a.evento_id, a.instante, b.instante FROM s a JOIN s b ON b.equipo_num = a.equipo_num AND b.inversor_num = a.inversor_num AND b.rn = a.rn + 3
WHERE a.rn = 2 AND a.c >= 8 ORDER BY a.equipo_num;
DECLARE @d TABLE(id INT IDENTITY PRIMARY KEY, eq SMALLINT, ini DATETIME2(3), fin DATETIME2(3), k BIGINT, n INT);
INSERT @d (eq, ini, fin, k, n)
SELECT TOP 12 p.equipo_num, p.inicio, p.fin, MIN(CASE WHEN p.estado = 'PROPUESTO' THEN p.paro_id END), COUNT(*) FROM v2.Paros p JOIN v2.Equipos q ON q.equipo_num = p.equipo_num
WHERE q.codigo LIKE 'CERO-%' AND p.estado <> 'DESCARTADO' GROUP BY p.equipo_num, p.inicio, p.fin
HAVING SUM(CASE WHEN p.estado = 'PROPUESTO' THEN 1 ELSE 0 END) >= 2 AND COUNT(*) = SUM(CASE WHEN p.estado = 'PROPUESTO' THEN 1 ELSE 0 END) ORDER BY p.equipo_num;
DECLARE @i INT = 1, @nn INT, @eq SMALLINT, @inv SMALLINT, @k BIGINT, @i1 DATETIME2(3), @h DATETIME2(3), @exp INT, @tot INT, @cer INT, @fuera INT, @acum INT = 0, @ini DATETIME2(3), @fin DATETIME2(3), @acc VARCHAR(10), @cg INT, @pr INT, @otros0 INT, @otros1 INT, @previas INT = (SELECT COUNT(*) FROM v2.CasosGestion); -- @previas: casos reales ya gestionados
BEGIN TRANSACTION;


SELECT @nn = COUNT(*) FROM @g;
INSERT @r VALUES ('A2 grupos de sobrecarga elegidos', NULL, NULL, CASE WHEN @nn >= 5 THEN 1 ELSE 0 END, CONCAT(@nn, ' grupos'));
WHILE @i <= @nn
BEGIN
    SELECT @eq = eq, @inv = inv, @k = k, @i1 = i1, @h = h FROM @g WHERE id = @i;
    SELECT @exp = COUNT(*) FROM v2.Eventos e WHERE e.tipo = 'SOBRECARGA' AND e.equipo_num = @eq AND e.inversor_num = @inv AND e.instante >= @i1 AND e.instante <= DATEADD(SECOND, 1, @h);
    SELECT @tot = COUNT(*) FROM v2.Eventos e WHERE e.tipo = 'SOBRECARGA' AND e.equipo_num = @eq AND e.inversor_num = @inv;
    BEGIN TRY
        EXECUTE AS USER = 'app_demo_user';
        EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @k, @accion = 'ANOTAR', @causa_id = @cz, @nota = N'Grupo sobrecarga prueba', @hasta = @h;
        REVERT;
        SELECT @cer = COUNT(*) FROM v2.CasosGestion g JOIN v2.Eventos e ON g.origen = 'EV' AND e.evento_id = g.clave
          WHERE e.tipo = 'SOBRECARGA' AND e.equipo_num = @eq AND e.inversor_num = @inv AND g.estado = 'CERRADO' AND g.causa_id = @cz AND e.instante >= @i1 AND e.instante <= DATEADD(SECOND, 1, @h);
        SET @acum += @exp;
        SELECT @fuera = (SELECT COUNT(*) FROM v2.CasosGestion) - @acum - @previas;
        INSERT @r VALUES ('A2 sobrecarga agrupada con @hasta', CONCAT('eq', @eq, '/inv', @inv), CONCAT('EV:', @k), CASE WHEN @cer = @exp AND @fuera = 0 AND @exp >= 2 AND @exp < @tot THEN 1 ELSE 0 END,
                          CONCAT('grupo=', @exp, ' cerrados=', @cer, ' filas fuera=', @fuera, ' lecturas del par=', @tot));
    END TRY
    BEGIN CATCH
        SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
        IF XACT_STATE() <> 1 AND @@TRANCOUNT > 0 ROLLBACK;
        IF USER_NAME() = 'app_demo_user' REVERT;
        IF @@TRANCOUNT = 0 BEGIN BEGIN TRANSACTION;   SET @acum = (SELECT COUNT(*) FROM v2.CasosGestion); END

        INSERT @r VALUES ('A2 sobrecarga agrupada con @hasta', CONCAT('eq', @eq), CONCAT('EV:', @k), 0, CONCAT(@en, ' ', @em));
    END CATCH
    SET @i += 1;
END
-- paros de doble motor
SET @i = 1; SELECT @nn = COUNT(*) FROM @d;
INSERT @r VALUES ('A2 grupos de paros doble motor elegidos', NULL, NULL, CASE WHEN @nn >= 2 THEN 1 ELSE 0 END, CONCAT(@nn, ' grupos'));
WHILE @i <= @nn
BEGIN
    SELECT @eq = eq, @ini = ini, @fin = fin, @k = k, @exp = n FROM @d WHERE id = @i;
    SET @acc = CASE WHEN @i % 2 = 1 THEN 'ANOTAR' ELSE 'DESCARTAR' END;
    SELECT @otros0 = COUNT(*) FROM v2.Paros WHERE equipo_num = @eq AND estado = 'PROPUESTO' AND NOT (inicio = @ini AND ISNULL(fin,'9999-12-31') = ISNULL(@fin,'9999-12-31'));
    BEGIN TRY
        EXECUTE AS USER = 'app_demo_user';
        IF @acc = 'ANOTAR' EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'PA', @clave = @k, @accion = 'ANOTAR', @causa_id = @cz, @nota = N'Paro doble motor prueba';
        ELSE EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'PA', @clave = @k, @accion = 'DESCARTAR', @nota = N'Descarte de prueba doble motor';
        REVERT;
        SELECT @pr = COUNT(*) FROM v2.Paros WHERE equipo_num = @eq AND inicio = @ini AND ISNULL(fin,'9999-12-31') = ISNULL(@fin,'9999-12-31') AND estado = CASE WHEN @acc = 'ANOTAR' THEN 'CONFIRMADO' ELSE 'DESCARTADO' END
                 AND (@acc = 'DESCARTAR' OR causa_id = @cz);
        SELECT @cg = COUNT(*) FROM v2.CasosGestion g JOIN v2.Paros p ON g.origen = 'PA' AND p.paro_id = g.clave WHERE p.equipo_num = @eq AND p.inicio = @ini AND ISNULL(p.fin,'9999-12-31') = ISNULL(@fin,'9999-12-31')
                 AND g.estado = CASE WHEN @acc = 'ANOTAR' THEN 'CERRADO' ELSE 'DESCARTADO' END;
        SELECT @otros1 = COUNT(*) FROM v2.Paros WHERE equipo_num = @eq AND estado = 'PROPUESTO' AND NOT (inicio = @ini AND ISNULL(fin,'9999-12-31') = ISNULL(@fin,'9999-12-31'));
        INSERT @r VALUES (CONCAT('A2 paro doble motor ', @acc), CONCAT('eq', @eq), CONCAT('PA:', @k), CASE WHEN @pr = @exp AND @cg = @exp AND @otros0 = @otros1 AND @exp >= 2 THEN 1 ELSE 0 END,
                          CONCAT('miembros=', @exp, ' paros cambiados=', @pr, ' filas gestion=', @cg, ' otros paros propuestos antes/despues=', @otros0, '/', @otros1));
    END TRY
    BEGIN CATCH
        SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
        IF XACT_STATE() <> 1 AND @@TRANCOUNT > 0 ROLLBACK;
        IF USER_NAME() = 'app_demo_user' REVERT;
        IF @@TRANCOUNT = 0 BEGIN BEGIN TRANSACTION;    END

        INSERT @r VALUES (CONCAT('A2 paro doble motor ', @acc), CONCAT('eq', @eq), CONCAT('PA:', @k), 0, CONCAT(@en, ' ', @em));
    END CATCH
    SET @i += 1;
END
IF @@TRANCOUNT > 0 ROLLBACK;
SELECT 'RES' AS k, prueba, COUNT(*) n, SUM(CAST(ok AS INT)) ok FROM @r GROUP BY prueba ORDER BY MIN(CAST(ok AS INT)), prueba;
SELECT 'FALLO' AS k, prueba, caso, detalle FROM @r WHERE ISNULL(ok,0) = 0;
SELECT 'DET' AS k, prueba, detalle FROM @r WHERE ok = 1 AND detalle LIKE '%#%';
IF @@TRANCOUNT > 0 ROLLBACK;
GO

-- ===== A3: corregir =====

DECLARE @r TABLE(prueba VARCHAR(80), cero VARCHAR(30), caso VARCHAR(40), ok BIT, detalle NVARCHAR(400));
DECLARE @adm UNIQUEIDENTIFIER = (SELECT TOP 1 u.usuario_id FROM v2.Usuarios u JOIN v2.UsuarioRoles ur ON ur.usuario_id = u.usuario_id JOIN v2.Roles r ON r.rol_id = ur.rol_id WHERE r.codigo = 'ADMINISTRADOR' AND u.activo = 1 ORDER BY u.username);
DECLARE @cz SMALLINT = (SELECT causa_id FROM v2.CausasParo WHERE codigo = 'LIMPIEZA_PROGRAMADA'), @cz2 SMALLINT = (SELECT causa_id FROM v2.CausasParo WHERE codigo = 'STANDBY_PRODUCCION');
DECLARE @ev BIGINT = (SELECT MIN(evento_id) FROM v2.Eventos WHERE tipo = 'ALARMA' AND equipo_num IS NOT NULL),
        @pa BIGINT = (SELECT MIN(paro_id) FROM v2.Paros WHERE estado = 'PROPUESTO' AND equipo_num IS NOT NULL),
        @ce BIGINT = (SELECT MIN(cambio_num) FROM v2.CambiosEstado WHERE estado = 'PENDIENTE' AND tipo <> 'LECT_SIN_IDENT' AND equipo_num IS NOT NULL),
        @pac BIGINT = (SELECT MIN(p.paro_id) FROM v2.Paros p WHERE p.estado = 'CONFIRMADO' AND p.causa_id <> (SELECT causa_id FROM v2.CausasParo WHERE codigo = 'LIMPIEZA_PROGRAMADA')
                       AND NOT EXISTS (SELECT 1 FROM v2.CasosGestion g WHERE g.origen = 'PA' AND g.clave = p.paro_id)
                       AND (SELECT COUNT(*) FROM v2.Paros p2 WHERE p2.equipo_num = p.equipo_num AND p2.inicio = p.inicio AND ISNULL(p2.fin,'9999-12-31') = ISNULL(p.fin,'9999-12-31') AND p2.estado <> 'DESCARTADO') = 1),
        @evx BIGINT, @u UNIQUEIDENTIFIER, @stage INT, @ok BIT, @det NVARCHAR(400), @n0 INT, @t1 BIGINT, @t2 BIGINT, @en INT, @em NVARCHAR(400), @a NVARCHAR(MAX);
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @ev, @accion = 'ANOTAR', @causa_id = @cz, @nota = N'nota uno', @equipo_destino = NULL, @hasta = NULL;
  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @ev, @accion = 'ANOTAR', @causa_id = @cz2, @nota = N'nota dos', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  SET @a = (SELECT TOP 1 CONCAT(valor_anterior, '#', valor_nuevo) FROM v2.Auditoria WHERE accion = 'CASO_CORREGIR' AND entidad_id = CONCAT('EV:',@ev) ORDER BY auditoria_num DESC);
  SELECT @ok = CASE WHEN g.estado = 'CERRADO' AND g.causa_id = @cz2 AND g.nota = N'nota dos' AND JSON_VALUE(LEFT(@a, CHARINDEX('#', @a) - 1), '$.causa_id') = CAST(@cz AS VARCHAR(10))
                      AND JSON_VALUE(SUBSTRING(@a, CHARINDEX('#', @a) + 1, 4000), '$.causa_id') = CAST(@cz2 AS VARCHAR(10)) THEN 1 ELSE 0 END, @det = LEFT(@a, 300) FROM v2.CasosGestion g WHERE g.origen = 'EV' AND g.clave = @ev;
  INSERT @r VALUES ('A3 EV corregir causa', NULL, NULL, @ok, @det);
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A3 EV corregir causa', NULL, NULL, CASE WHEN @stage = 2 AND @en = -1 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'PA', @clave = @pa, @accion = 'ANOTAR', @causa_id = @cz, @nota = N'nota uno', @equipo_destino = NULL, @hasta = NULL;
  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'PA', @clave = @pa, @accion = 'ANOTAR', @causa_id = @cz2, @nota = N'nota dos', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  SET @a = (SELECT TOP 1 CONCAT(valor_anterior, '#', valor_nuevo) FROM v2.Auditoria WHERE accion = 'CASO_CORREGIR' AND entidad_id = CONCAT('PA:',@pa) ORDER BY auditoria_num DESC);
  SELECT @ok = CASE WHEN g.causa_id = @cz2 AND p.causa_id = @cz2 AND p.estado = 'CONFIRMADO' AND JSON_VALUE(LEFT(@a, CHARINDEX('#', @a) - 1), '$.causa_id') = CAST(@cz AS VARCHAR(10))
                      AND JSON_VALUE(SUBSTRING(@a, CHARINDEX('#', @a) + 1, 4000), '$.causa_id') = CAST(@cz2 AS VARCHAR(10)) THEN 1 ELSE 0 END, @det = CONCAT('paro=', p.estado, '/', p.causa_id, ' g=', g.causa_id) FROM v2.CasosGestion g JOIN v2.Paros p ON p.paro_id = g.clave WHERE g.origen = 'PA' AND g.clave = @pa;
  INSERT @r VALUES ('A3 PA propuesto: anotar y corregir', NULL, NULL, @ok, @det);
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A3 PA propuesto: anotar y corregir', NULL, NULL, CASE WHEN @stage = 2 AND @en = -1 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'PA', @clave = @pac, @accion = 'ANOTAR', @causa_id = @cz, @nota = N'correccion de paro de la carga', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  SET @a = (SELECT TOP 1 CONCAT(valor_anterior, '#', valor_nuevo) FROM v2.Auditoria WHERE accion = 'CASO_CORREGIR' AND entidad_id = CONCAT('PA:',@pac) ORDER BY auditoria_num DESC);
  SELECT @ok = CASE WHEN g.estado = 'CERRADO' AND g.causa_id = @cz AND p.causa_id = @cz AND p.estado = 'CONFIRMADO' AND JSON_VALUE(LEFT(@a, CHARINDEX('#', @a) - 1), '$.fuente_estado') = 'CONFIRMADO'
                      AND JSON_VALUE(SUBSTRING(@a, CHARINDEX('#', @a) + 1, 4000), '$.causa_id') = CAST(@cz AS VARCHAR(10)) THEN 1 ELSE 0 END, @det = CONCAT('paro ', @pac, ' antes causa ', JSON_VALUE(LEFT(@a, CHARINDEX('#', @a) - 1), '$.fuente_causa_id'), ' ahora ', p.causa_id) FROM v2.CasosGestion g JOIN v2.Paros p ON p.paro_id = g.clave WHERE g.origen = 'PA' AND g.clave = @pac;
  INSERT @r VALUES ('A3 PA ya CONFIRMADO por la carga: corregir', NULL, NULL, @ok, @det);
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A3 PA ya CONFIRMADO por la carga: corregir', NULL, NULL, CASE WHEN @stage = 2 AND @en = -1 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'CE', @clave = @ce, @accion = 'ANOTAR', @causa_id = @cz, @nota = N'nota uno', @equipo_destino = NULL, @hasta = NULL;
  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'CE', @clave = @ce, @accion = 'ANOTAR', @causa_id = @cz2, @nota = N'nota dos', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  SET @a = (SELECT TOP 1 CONCAT(valor_anterior, '#', valor_nuevo) FROM v2.Auditoria WHERE accion = 'CASO_CORREGIR' AND entidad_id = CONCAT('CE:',@ce) ORDER BY auditoria_num DESC);
  SELECT @ok = CASE WHEN g.causa_id = @cz2 AND JSON_VALUE(LEFT(@a, CHARINDEX('#', @a) - 1), '$.causa_id') = CAST(@cz AS VARCHAR(10))
                      AND JSON_VALUE(SUBSTRING(@a, CHARINDEX('#', @a) + 1, 4000), '$.causa_id') = CAST(@cz2 AS VARCHAR(10)) THEN 1 ELSE 0 END, @det = CONCAT('ce=', c.estado) FROM v2.CasosGestion g JOIN v2.CambiosEstado c ON c.cambio_num = g.clave WHERE g.origen = 'CE' AND g.clave = @ce;
  INSERT @r VALUES ('A3 CE corregir causa', NULL, NULL, @ok, @det);
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A3 CE corregir causa', NULL, NULL, CASE WHEN @stage = 2 AND @en = -1 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SELECT 'RES' AS k, prueba, COUNT(*) n, SUM(CAST(ok AS INT)) ok FROM @r GROUP BY prueba ORDER BY MIN(CAST(ok AS INT)), prueba;
SELECT 'FALLO' AS k, prueba, caso, detalle FROM @r WHERE ISNULL(ok,0) = 0;
SELECT 'DET' AS k, prueba, detalle FROM @r WHERE ok = 1 AND detalle LIKE '%#%';
IF @@TRANCOUNT > 0 ROLLBACK;
GO

-- ===== A4: descartar =====

DECLARE @r TABLE(prueba VARCHAR(80), cero VARCHAR(30), caso VARCHAR(40), ok BIT, detalle NVARCHAR(400));
DECLARE @adm UNIQUEIDENTIFIER = (SELECT TOP 1 u.usuario_id FROM v2.Usuarios u JOIN v2.UsuarioRoles ur ON ur.usuario_id = u.usuario_id JOIN v2.Roles r ON r.rol_id = ur.rol_id WHERE r.codigo = 'ADMINISTRADOR' AND u.activo = 1 ORDER BY u.username);
DECLARE @cz SMALLINT = (SELECT causa_id FROM v2.CausasParo WHERE codigo = 'LIMPIEZA_PROGRAMADA'), @cz2 SMALLINT = (SELECT causa_id FROM v2.CausasParo WHERE codigo = 'STANDBY_PRODUCCION');
DECLARE @ev BIGINT = (SELECT MIN(evento_id) FROM v2.Eventos WHERE tipo = 'ALARMA' AND equipo_num IS NOT NULL),
        @pa BIGINT = (SELECT MIN(paro_id) FROM v2.Paros WHERE estado = 'PROPUESTO' AND equipo_num IS NOT NULL),
        @ce BIGINT = (SELECT MIN(cambio_num) FROM v2.CambiosEstado WHERE estado = 'PENDIENTE' AND tipo <> 'LECT_SIN_IDENT' AND equipo_num IS NOT NULL),
        @pac BIGINT = (SELECT MIN(p.paro_id) FROM v2.Paros p WHERE p.estado = 'CONFIRMADO' AND p.causa_id <> (SELECT causa_id FROM v2.CausasParo WHERE codigo = 'LIMPIEZA_PROGRAMADA')
                       AND NOT EXISTS (SELECT 1 FROM v2.CasosGestion g WHERE g.origen = 'PA' AND g.clave = p.paro_id)
                       AND (SELECT COUNT(*) FROM v2.Paros p2 WHERE p2.equipo_num = p.equipo_num AND p2.inicio = p.inicio AND ISNULL(p2.fin,'9999-12-31') = ISNULL(p.fin,'9999-12-31') AND p2.estado <> 'DESCARTADO') = 1),
        @evx BIGINT, @u UNIQUEIDENTIFIER, @stage INT, @ok BIT, @det NVARCHAR(400), @n0 INT, @t1 BIGINT, @t2 BIGINT, @en INT, @em NVARCHAR(400), @a NVARCHAR(MAX);
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @ev, @accion = 'DESCARTAR', @causa_id = NULL, @nota = N'corta', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A4 EV descartar con nota corta -> 50400', NULL, NULL, 0, N'no hubo error (esperado 50400)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A4 EV descartar con nota corta -> 50400', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50400 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @ev, @accion = 'DESCARTAR', @causa_id = NULL, @nota = N'Motivo de descarte valido para la prueba', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  SELECT @ok = CASE WHEN g.estado = 'DESCARTADO' AND g.nota = N'Motivo de descarte valido para la prueba' AND g.usuario_id = @adm  THEN 1 ELSE 0 END, @det = g.estado FROM v2.CasosGestion g WHERE g.origen = 'EV' AND g.clave = @ev;
  INSERT @r VALUES ('A4 EV descartar con nota valida', NULL, NULL, @ok, @det);
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A4 EV descartar con nota valida', NULL, NULL, CASE WHEN @stage = 2 AND @en = -1 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @ev, @accion = 'DESCARTAR', @causa_id = NULL, @nota = N'Motivo de descarte valido para la prueba', @equipo_destino = NULL, @hasta = NULL;
  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @ev, @accion = 'ANOTAR', @causa_id = @cz, @nota = N'x', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A4 EV descartado luego ANOTAR -> 50409', NULL, NULL, 0, N'no hubo error (esperado 50409)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A4 EV descartado luego ANOTAR -> 50409', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50409 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @ev, @accion = 'DESCARTAR', @causa_id = NULL, @nota = N'Motivo de descarte valido para la prueba', @equipo_destino = NULL, @hasta = NULL;
  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @ev, @accion = 'DESCARTAR', @causa_id = NULL, @nota = N'Motivo de descarte valido para la prueba', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A4 EV descartado luego DESCARTAR -> 50409', NULL, NULL, 0, N'no hubo error (esperado 50409)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A4 EV descartado luego DESCARTAR -> 50409', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50409 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @ev, @accion = 'DESCARTAR', @causa_id = NULL, @nota = N'Motivo de descarte valido para la prueba', @equipo_destino = NULL, @hasta = NULL;
  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @ev, @accion = 'REVISION', @causa_id = NULL, @nota = NULL, @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A4 EV descartado luego REVISION -> 50409', NULL, NULL, 0, N'no hubo error (esperado 50409)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A4 EV descartado luego REVISION -> 50409', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50409 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @ev, @accion = 'DESCARTAR', @causa_id = NULL, @nota = N'Motivo de descarte valido para la prueba', @equipo_destino = NULL, @hasta = NULL;
  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @ev, @accion = 'ASIGNAR', @causa_id = NULL, @nota = NULL, @equipo_destino = 'CERO-001', @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A4 EV descartado luego ASIGNAR -> 50409', NULL, NULL, 0, N'no hubo error (esperado 50409)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A4 EV descartado luego ASIGNAR -> 50409', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50409 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'PA', @clave = @pa, @accion = 'DESCARTAR', @causa_id = NULL, @nota = N'corta', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A4 PA descartar con nota corta -> 50400', NULL, NULL, 0, N'no hubo error (esperado 50400)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A4 PA descartar con nota corta -> 50400', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50400 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'PA', @clave = @pa, @accion = 'DESCARTAR', @causa_id = NULL, @nota = N'Motivo de descarte valido para la prueba', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  SELECT @ok = CASE WHEN g.estado = 'DESCARTADO' AND g.nota = N'Motivo de descarte valido para la prueba' AND g.usuario_id = @adm AND p.estado = 'DESCARTADO' THEN 1 ELSE 0 END, @det = g.estado FROM v2.CasosGestion g JOIN v2.Paros p ON p.paro_id = g.clave WHERE g.origen = 'PA' AND g.clave = @pa;
  INSERT @r VALUES ('A4 PA descartar con nota valida', NULL, NULL, @ok, @det);
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A4 PA descartar con nota valida', NULL, NULL, CASE WHEN @stage = 2 AND @en = -1 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'PA', @clave = @pa, @accion = 'DESCARTAR', @causa_id = NULL, @nota = N'Motivo de descarte valido para la prueba', @equipo_destino = NULL, @hasta = NULL;
  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'PA', @clave = @pa, @accion = 'ANOTAR', @causa_id = @cz, @nota = N'x', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A4 PA descartado luego ANOTAR -> 50409', NULL, NULL, 0, N'no hubo error (esperado 50409)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A4 PA descartado luego ANOTAR -> 50409', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50409 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'PA', @clave = @pa, @accion = 'DESCARTAR', @causa_id = NULL, @nota = N'Motivo de descarte valido para la prueba', @equipo_destino = NULL, @hasta = NULL;
  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'PA', @clave = @pa, @accion = 'DESCARTAR', @causa_id = NULL, @nota = N'Motivo de descarte valido para la prueba', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A4 PA descartado luego DESCARTAR -> 50409', NULL, NULL, 0, N'no hubo error (esperado 50409)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A4 PA descartado luego DESCARTAR -> 50409', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50409 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'PA', @clave = @pa, @accion = 'DESCARTAR', @causa_id = NULL, @nota = N'Motivo de descarte valido para la prueba', @equipo_destino = NULL, @hasta = NULL;
  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'PA', @clave = @pa, @accion = 'REVISION', @causa_id = NULL, @nota = NULL, @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A4 PA descartado luego REVISION -> 50409', NULL, NULL, 0, N'no hubo error (esperado 50409)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A4 PA descartado luego REVISION -> 50409', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50409 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'PA', @clave = @pa, @accion = 'DESCARTAR', @causa_id = NULL, @nota = N'Motivo de descarte valido para la prueba', @equipo_destino = NULL, @hasta = NULL;
  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'PA', @clave = @pa, @accion = 'ASIGNAR', @causa_id = NULL, @nota = NULL, @equipo_destino = 'CERO-001', @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A4 PA descartado luego ASIGNAR -> 50409', NULL, NULL, 0, N'no hubo error (esperado 50409)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A4 PA descartado luego ASIGNAR -> 50409', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50409 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'CE', @clave = @ce, @accion = 'DESCARTAR', @causa_id = NULL, @nota = N'corta', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A4 CE descartar con nota corta -> 50400', NULL, NULL, 0, N'no hubo error (esperado 50400)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A4 CE descartar con nota corta -> 50400', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50400 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'CE', @clave = @ce, @accion = 'DESCARTAR', @causa_id = NULL, @nota = N'Motivo de descarte valido para la prueba', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  SELECT @ok = CASE WHEN g.estado = 'DESCARTADO' AND g.nota = N'Motivo de descarte valido para la prueba' AND g.usuario_id = @adm  THEN 1 ELSE 0 END, @det = g.estado FROM v2.CasosGestion g WHERE g.origen = 'CE' AND g.clave = @ce;
  INSERT @r VALUES ('A4 CE descartar con nota valida', NULL, NULL, @ok, @det);
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A4 CE descartar con nota valida', NULL, NULL, CASE WHEN @stage = 2 AND @en = -1 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'CE', @clave = @ce, @accion = 'DESCARTAR', @causa_id = NULL, @nota = N'Motivo de descarte valido para la prueba', @equipo_destino = NULL, @hasta = NULL;
  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'CE', @clave = @ce, @accion = 'ANOTAR', @causa_id = @cz, @nota = N'x', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A4 CE descartado luego ANOTAR -> 50409', NULL, NULL, 0, N'no hubo error (esperado 50409)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A4 CE descartado luego ANOTAR -> 50409', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50409 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'CE', @clave = @ce, @accion = 'DESCARTAR', @causa_id = NULL, @nota = N'Motivo de descarte valido para la prueba', @equipo_destino = NULL, @hasta = NULL;
  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'CE', @clave = @ce, @accion = 'DESCARTAR', @causa_id = NULL, @nota = N'Motivo de descarte valido para la prueba', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A4 CE descartado luego DESCARTAR -> 50409', NULL, NULL, 0, N'no hubo error (esperado 50409)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A4 CE descartado luego DESCARTAR -> 50409', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50409 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'CE', @clave = @ce, @accion = 'DESCARTAR', @causa_id = NULL, @nota = N'Motivo de descarte valido para la prueba', @equipo_destino = NULL, @hasta = NULL;
  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'CE', @clave = @ce, @accion = 'REVISION', @causa_id = NULL, @nota = NULL, @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A4 CE descartado luego REVISION -> 50409', NULL, NULL, 0, N'no hubo error (esperado 50409)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A4 CE descartado luego REVISION -> 50409', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50409 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'CE', @clave = @ce, @accion = 'DESCARTAR', @causa_id = NULL, @nota = N'Motivo de descarte valido para la prueba', @equipo_destino = NULL, @hasta = NULL;
  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'CE', @clave = @ce, @accion = 'ASIGNAR', @causa_id = NULL, @nota = NULL, @equipo_destino = 'CERO-001', @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A4 CE descartado luego ASIGNAR -> 50409', NULL, NULL, 0, N'no hubo error (esperado 50409)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A4 CE descartado luego ASIGNAR -> 50409', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50409 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SELECT 'RES' AS k, prueba, COUNT(*) n, SUM(CAST(ok AS INT)) ok FROM @r GROUP BY prueba ORDER BY MIN(CAST(ok AS INT)), prueba;
SELECT 'FALLO' AS k, prueba, caso, detalle FROM @r WHERE ISNULL(ok,0) = 0;
SELECT 'DET' AS k, prueba, detalle FROM @r WHERE ok = 1 AND detalle LIKE '%#%';
IF @@TRANCOUNT > 0 ROLLBACK;
GO

-- ===== A5: revision =====

DECLARE @r TABLE(prueba VARCHAR(80), cero VARCHAR(30), caso VARCHAR(40), ok BIT, detalle NVARCHAR(400));
DECLARE @adm UNIQUEIDENTIFIER = (SELECT TOP 1 u.usuario_id FROM v2.Usuarios u JOIN v2.UsuarioRoles ur ON ur.usuario_id = u.usuario_id JOIN v2.Roles r ON r.rol_id = ur.rol_id WHERE r.codigo = 'ADMINISTRADOR' AND u.activo = 1 ORDER BY u.username);
DECLARE @cz SMALLINT = (SELECT causa_id FROM v2.CausasParo WHERE codigo = 'LIMPIEZA_PROGRAMADA'), @cz2 SMALLINT = (SELECT causa_id FROM v2.CausasParo WHERE codigo = 'STANDBY_PRODUCCION');
DECLARE @ev BIGINT = (SELECT MIN(evento_id) FROM v2.Eventos WHERE tipo = 'ALARMA' AND equipo_num IS NOT NULL),
        @pa BIGINT = (SELECT MIN(paro_id) FROM v2.Paros WHERE estado = 'PROPUESTO' AND equipo_num IS NOT NULL),
        @ce BIGINT = (SELECT MIN(cambio_num) FROM v2.CambiosEstado WHERE estado = 'PENDIENTE' AND tipo <> 'LECT_SIN_IDENT' AND equipo_num IS NOT NULL),
        @pac BIGINT = (SELECT MIN(p.paro_id) FROM v2.Paros p WHERE p.estado = 'CONFIRMADO' AND p.causa_id <> (SELECT causa_id FROM v2.CausasParo WHERE codigo = 'LIMPIEZA_PROGRAMADA')
                       AND NOT EXISTS (SELECT 1 FROM v2.CasosGestion g WHERE g.origen = 'PA' AND g.clave = p.paro_id)
                       AND (SELECT COUNT(*) FROM v2.Paros p2 WHERE p2.equipo_num = p.equipo_num AND p2.inicio = p.inicio AND ISNULL(p2.fin,'9999-12-31') = ISNULL(p.fin,'9999-12-31') AND p2.estado <> 'DESCARTADO') = 1),
        @evx BIGINT, @u UNIQUEIDENTIFIER, @stage INT, @ok BIT, @det NVARCHAR(400), @n0 INT, @t1 BIGINT, @t2 BIGINT, @en INT, @em NVARCHAR(400), @a NVARCHAR(MAX);
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY
  SET @n0 = (SELECT COUNT(*) FROM v2.Intervenciones);
  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @ev, @accion = 'REVISION', @causa_id = NULL, @nota = NULL, @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  SELECT @ok = CASE WHEN g.estado = 'REVISION' AND i.clase = 'INSPECCION' AND i.estado = 'ABIERTA' AND i.equipo_num = (SELECT equipo_num FROM v2.Eventos WHERE evento_id = @ev) AND (SELECT COUNT(*) FROM v2.Intervenciones) = @n0 + 1 THEN 1 ELSE 0 END,
         @det = CONCAT('orden ', g.intervencion_num, ' ', i.clase, '/', i.estado, ' equipo ', i.equipo_num, ' tipo_mant ', i.tipo_mantenimiento) FROM v2.CasosGestion g JOIN v2.Intervenciones i ON i.intervencion_num = g.intervencion_num WHERE g.origen = 'EV' AND g.clave = @ev;
  INSERT @r VALUES ('A5 EV revision crea orden INSPECCION ABIERTA', NULL, NULL, @ok, @det);
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A5 EV revision crea orden INSPECCION ABIERTA', NULL, NULL, CASE WHEN @stage = 2 AND @en = -1 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY
  SET @n0 = (SELECT COUNT(*) FROM v2.Intervenciones);
  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'PA', @clave = @pa, @accion = 'REVISION', @causa_id = NULL, @nota = NULL, @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  SELECT @ok = CASE WHEN g.estado = 'REVISION' AND i.clase = 'INSPECCION' AND i.estado = 'ABIERTA' AND i.equipo_num = (SELECT equipo_num FROM v2.Paros WHERE paro_id = @pa) AND (SELECT COUNT(*) FROM v2.Intervenciones) = @n0 + 1 THEN 1 ELSE 0 END,
         @det = CONCAT('orden ', g.intervencion_num, ' ', i.clase, '/', i.estado, ' equipo ', i.equipo_num, ' tipo_mant ', i.tipo_mantenimiento) FROM v2.CasosGestion g JOIN v2.Intervenciones i ON i.intervencion_num = g.intervencion_num WHERE g.origen = 'PA' AND g.clave = @pa;
  INSERT @r VALUES ('A5 PA revision crea orden', NULL, NULL, @ok, @det);
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A5 PA revision crea orden', NULL, NULL, CASE WHEN @stage = 2 AND @en = -1 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY
  SET @n0 = (SELECT COUNT(*) FROM v2.Intervenciones);
  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'CE', @clave = @ce, @accion = 'REVISION', @causa_id = NULL, @nota = NULL, @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  SELECT @ok = CASE WHEN g.estado = 'REVISION' AND i.clase = 'INSPECCION' AND i.estado = 'ABIERTA' AND i.equipo_num = (SELECT equipo_num FROM v2.CambiosEstado WHERE cambio_num = @ce) AND (SELECT COUNT(*) FROM v2.Intervenciones) = @n0 + 1 THEN 1 ELSE 0 END,
         @det = CONCAT('orden ', g.intervencion_num, ' ', i.clase, '/', i.estado, ' equipo ', i.equipo_num, ' tipo_mant ', i.tipo_mantenimiento) FROM v2.CasosGestion g JOIN v2.Intervenciones i ON i.intervencion_num = g.intervencion_num WHERE g.origen = 'CE' AND g.clave = @ce;
  INSERT @r VALUES ('A5 CE revision crea orden', NULL, NULL, @ok, @det);
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A5 CE revision crea orden', NULL, NULL, CASE WHEN @stage = 2 AND @en = -1 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @ev, @accion = 'REVISION', @causa_id = NULL, @nota = NULL, @equipo_destino = NULL, @hasta = NULL;
  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @ev, @accion = 'REVISION', @causa_id = NULL, @nota = NULL, @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A5 EV repetir revision -> 50409', NULL, NULL, 0, N'no hubo error (esperado 50409)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A5 EV repetir revision -> 50409', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50409 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @ev, @accion = 'REVISION', @causa_id = NULL, @nota = NULL, @equipo_destino = NULL, @hasta = NULL;
  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @ev, @accion = 'ANOTAR', @causa_id = @cz, @nota = N'cerrado tras revision', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  SELECT @ok = CASE WHEN g.estado = 'CERRADO' AND g.causa_id = @cz AND g.intervencion_num IS NOT NULL THEN 1 ELSE 0 END, @det = CONCAT(g.estado, ' orden ', g.intervencion_num) FROM v2.CasosGestion g WHERE g.origen = 'EV' AND g.clave = @ev;
  INSERT @r VALUES ('A5 EV revision y luego ANOTAR cierra', NULL, NULL, @ok, @det);
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A5 EV revision y luego ANOTAR cierra', NULL, NULL, CASE WHEN @stage = 2 AND @en = -1 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @ev, @accion = 'REVISION', @causa_id = NULL, @nota = NULL, @equipo_destino = NULL, @hasta = NULL;
  EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @ev, @accion = 'ANOTAR', @causa_id = @cz, @nota = N'cerrado', @equipo_destino = NULL, @hasta = NULL;
  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @ev, @accion = 'REVISION', @causa_id = NULL, @nota = NULL, @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A5 EV revision, ANOTAR, REVISION -> 50409', NULL, NULL, 0, N'no hubo error (esperado 50409)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A5 EV revision, ANOTAR, REVISION -> 50409', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50409 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @ev, @accion = 'ANOTAR', @causa_id = @cz, @nota = N'cerrado', @equipo_destino = NULL, @hasta = NULL;
  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @ev, @accion = 'REVISION', @causa_id = NULL, @nota = NULL, @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A5 EV cerrado y REVISION -> 50409', NULL, NULL, 0, N'no hubo error (esperado 50409)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A5 EV cerrado y REVISION -> 50409', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50409 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'PA', @clave = @pa, @accion = 'REVISION', @causa_id = NULL, @nota = NULL, @equipo_destino = NULL, @hasta = NULL;
  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'PA', @clave = @pa, @accion = 'ANOTAR', @causa_id = @cz, @nota = N'cerrado tras revision', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  SELECT @ok = CASE WHEN g.estado = 'CERRADO' AND p.estado = 'CONFIRMADO' AND p.causa_id = @cz THEN 1 ELSE 0 END, @det = CONCAT(g.estado, '/', p.estado) FROM v2.CasosGestion g JOIN v2.Paros p ON p.paro_id = g.clave WHERE g.origen = 'PA' AND g.clave = @pa;
  INSERT @r VALUES ('A5 PA revision y luego ANOTAR cierra (paro CONFIRMADO)', NULL, NULL, @ok, @det);
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A5 PA revision y luego ANOTAR cierra (paro CONFIRMADO)', NULL, NULL, CASE WHEN @stage = 2 AND @en = -1 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SELECT 'RES' AS k, prueba, COUNT(*) n, SUM(CAST(ok AS INT)) ok FROM @r GROUP BY prueba ORDER BY MIN(CAST(ok AS INT)), prueba;
SELECT 'FALLO' AS k, prueba, caso, detalle FROM @r WHERE ISNULL(ok,0) = 0;
SELECT 'DET' AS k, prueba, detalle FROM @r WHERE ok = 1 AND detalle LIKE '%#%';
IF @@TRANCOUNT > 0 ROLLBACK;
GO

-- ===== A6: asignar CERO a caso sin equipo (evento creado dentro de la transaccion) =====

DECLARE @r TABLE(prueba VARCHAR(80), cero VARCHAR(30), caso VARCHAR(40), ok BIT, detalle NVARCHAR(400));
DECLARE @adm UNIQUEIDENTIFIER = (SELECT TOP 1 u.usuario_id FROM v2.Usuarios u JOIN v2.UsuarioRoles ur ON ur.usuario_id = u.usuario_id JOIN v2.Roles r ON r.rol_id = ur.rol_id WHERE r.codigo = 'ADMINISTRADOR' AND u.activo = 1 ORDER BY u.username);
DECLARE @cz SMALLINT = (SELECT causa_id FROM v2.CausasParo WHERE codigo = 'LIMPIEZA_PROGRAMADA'), @cz2 SMALLINT = (SELECT causa_id FROM v2.CausasParo WHERE codigo = 'STANDBY_PRODUCCION');
DECLARE @ev BIGINT = (SELECT MIN(evento_id) FROM v2.Eventos WHERE tipo = 'ALARMA' AND equipo_num IS NOT NULL),
        @pa BIGINT = (SELECT MIN(paro_id) FROM v2.Paros WHERE estado = 'PROPUESTO' AND equipo_num IS NOT NULL),
        @ce BIGINT = (SELECT MIN(cambio_num) FROM v2.CambiosEstado WHERE estado = 'PENDIENTE' AND tipo <> 'LECT_SIN_IDENT' AND equipo_num IS NOT NULL),
        @pac BIGINT = (SELECT MIN(p.paro_id) FROM v2.Paros p WHERE p.estado = 'CONFIRMADO' AND p.causa_id <> (SELECT causa_id FROM v2.CausasParo WHERE codigo = 'LIMPIEZA_PROGRAMADA')
                       AND NOT EXISTS (SELECT 1 FROM v2.CasosGestion g WHERE g.origen = 'PA' AND g.clave = p.paro_id)
                       AND (SELECT COUNT(*) FROM v2.Paros p2 WHERE p2.equipo_num = p.equipo_num AND p2.inicio = p.inicio AND ISNULL(p2.fin,'9999-12-31') = ISNULL(p.fin,'9999-12-31') AND p2.estado <> 'DESCARTADO') = 1),
        @evx BIGINT, @u UNIQUEIDENTIFIER, @stage INT, @ok BIT, @det NVARCHAR(400), @n0 INT, @t1 BIGINT, @t2 BIGINT, @en INT, @em NVARCHAR(400), @a NVARCHAR(MAX);
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @ev, @accion = 'ASIGNAR', @causa_id = NULL, @nota = NULL, @equipo_destino = 'CERO-001', @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A6 ASIGNAR sobre caso con CERO -> 50409', NULL, NULL, 0, N'no hubo error (esperado 50409)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A6 ASIGNAR sobre caso con CERO -> 50409', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50409 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'PA', @clave = @pa, @accion = 'ASIGNAR', @causa_id = NULL, @nota = NULL, @equipo_destino = 'CERO-001', @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A6 ASIGNAR sobre PA con CERO -> 50409', NULL, NULL, 0, N'no hubo error (esperado 50409)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A6 ASIGNAR sobre PA con CERO -> 50409', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50409 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY
  INSERT v2.Eventos (tipo, inversor_num, equipo_num, instante, valor_antes, valor_despues, codigo_falla_id, fin, motivo_valor_id, origen_frecuencia, caudal_lh, origen, postura, angulo_max_gr)
  SELECT TOP 1 tipo, inversor_num, NULL, '2000-01-01', valor_antes, valor_despues, codigo_falla_id, NULL, motivo_valor_id, origen_frecuencia, caudal_lh, origen, postura, angulo_max_gr FROM v2.Eventos WHERE tipo = 'ALARMA' ORDER BY evento_id DESC;
  SET @evx = SCOPE_IDENTITY();
  SET @n0 = (SELECT COUNT(*) FROM v2.Intervenciones);
  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @evx, @accion = 'ASIGNAR', @causa_id = NULL, @nota = NULL, @equipo_destino = 'CERO-009', @hasta = NULL;
  REVERT;
  SET @stage = 3;
  SELECT @ok = CASE WHEN g.estado = 'PENDIENTE' AND g.equipo_num_asignado = (SELECT equipo_num FROM v2.Equipos WHERE codigo = 'CERO-009') AND g.usuario_id = @adm AND EXISTS (SELECT 1 FROM v2.Auditoria a WHERE a.accion = 'CASO_ASIGNAR' AND a.entidad_id = CONCAT('EV:', @evx)) THEN 1 ELSE 0 END, @det = CONCAT(g.estado, ' asignado ', g.equipo_num_asignado) FROM v2.CasosGestion g WHERE g.origen = 'EV' AND g.clave = @evx;
  INSERT @r VALUES ('A6 evento sin equipo: asignar', NULL, NULL, @ok, @det);
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A6 evento sin equipo: asignar', NULL, NULL, CASE WHEN @stage = 2 AND @en = -1 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY
  INSERT v2.Eventos (tipo, inversor_num, equipo_num, instante, valor_antes, valor_despues, codigo_falla_id, fin, motivo_valor_id, origen_frecuencia, caudal_lh, origen, postura, angulo_max_gr)
  SELECT TOP 1 tipo, inversor_num, NULL, '2000-01-01', valor_antes, valor_despues, codigo_falla_id, NULL, motivo_valor_id, origen_frecuencia, caudal_lh, origen, postura, angulo_max_gr FROM v2.Eventos WHERE tipo = 'ALARMA' ORDER BY evento_id DESC;
  SET @evx = SCOPE_IDENTITY();
  SET @n0 = (SELECT COUNT(*) FROM v2.Intervenciones);
  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @evx, @accion = 'ASIGNAR', @causa_id = NULL, @nota = NULL, @equipo_destino = 'CERO-009', @hasta = NULL;
  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @evx, @accion = 'ASIGNAR', @causa_id = NULL, @nota = NULL, @equipo_destino = 'CERO-010', @hasta = NULL;
  REVERT;
  SET @stage = 3;
  SELECT @ok = CASE WHEN g.estado = 'PENDIENTE' AND g.equipo_num_asignado = (SELECT equipo_num FROM v2.Equipos WHERE codigo = 'CERO-010') THEN 1 ELSE 0 END, @det = CONCAT(g.estado, ' asignado ', g.equipo_num_asignado) FROM v2.CasosGestion g WHERE g.origen = 'EV' AND g.clave = @evx;
  INSERT @r VALUES ('A6 asignar y corregir a otro CERO', NULL, NULL, @ok, @det);
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A6 asignar y corregir a otro CERO', NULL, NULL, CASE WHEN @stage = 2 AND @en = -1 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY
  INSERT v2.Eventos (tipo, inversor_num, equipo_num, instante, valor_antes, valor_despues, codigo_falla_id, fin, motivo_valor_id, origen_frecuencia, caudal_lh, origen, postura, angulo_max_gr)
  SELECT TOP 1 tipo, inversor_num, NULL, '2000-01-01', valor_antes, valor_despues, codigo_falla_id, NULL, motivo_valor_id, origen_frecuencia, caudal_lh, origen, postura, angulo_max_gr FROM v2.Eventos WHERE tipo = 'ALARMA' ORDER BY evento_id DESC;
  SET @evx = SCOPE_IDENTITY();
  SET @n0 = (SELECT COUNT(*) FROM v2.Intervenciones);
  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @evx, @accion = 'ASIGNAR', @causa_id = NULL, @nota = NULL, @equipo_destino = 'CERO-009', @hasta = NULL;
  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @evx, @accion = 'ASIGNAR', @causa_id = NULL, @nota = NULL, @equipo_destino = 'CERO-009', @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A6 asignar el mismo CERO -> 50400', NULL, NULL, 0, N'no hubo error (esperado 50400)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A6 asignar el mismo CERO -> 50400', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50400 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY
  INSERT v2.Eventos (tipo, inversor_num, equipo_num, instante, valor_antes, valor_despues, codigo_falla_id, fin, motivo_valor_id, origen_frecuencia, caudal_lh, origen, postura, angulo_max_gr)
  SELECT TOP 1 tipo, inversor_num, NULL, '2000-01-01', valor_antes, valor_despues, codigo_falla_id, NULL, motivo_valor_id, origen_frecuencia, caudal_lh, origen, postura, angulo_max_gr FROM v2.Eventos WHERE tipo = 'ALARMA' ORDER BY evento_id DESC;
  SET @evx = SCOPE_IDENTITY();
  SET @n0 = (SELECT COUNT(*) FROM v2.Intervenciones);
  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @evx, @accion = 'ASIGNAR', @causa_id = NULL, @nota = NULL, @equipo_destino = 'CERO-999', @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A6 CERO destino inexistente -> 50404', NULL, NULL, 0, N'no hubo error (esperado 50404)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A6 CERO destino inexistente -> 50404', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50404 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY
  INSERT v2.Eventos (tipo, inversor_num, equipo_num, instante, valor_antes, valor_despues, codigo_falla_id, fin, motivo_valor_id, origen_frecuencia, caudal_lh, origen, postura, angulo_max_gr)
  SELECT TOP 1 tipo, inversor_num, NULL, '2000-01-01', valor_antes, valor_despues, codigo_falla_id, NULL, motivo_valor_id, origen_frecuencia, caudal_lh, origen, postura, angulo_max_gr FROM v2.Eventos WHERE tipo = 'ALARMA' ORDER BY evento_id DESC;
  SET @evx = SCOPE_IDENTITY();
  SET @n0 = (SELECT COUNT(*) FROM v2.Intervenciones);
  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @evx, @accion = 'ASIGNAR', @causa_id = NULL, @nota = NULL, @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A6 ASIGNAR sin destino -> 50400', NULL, NULL, 0, N'no hubo error (esperado 50400)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A6 ASIGNAR sin destino -> 50400', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50400 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY
  INSERT v2.Eventos (tipo, inversor_num, equipo_num, instante, valor_antes, valor_despues, codigo_falla_id, fin, motivo_valor_id, origen_frecuencia, caudal_lh, origen, postura, angulo_max_gr)
  SELECT TOP 1 tipo, inversor_num, NULL, '2000-01-01', valor_antes, valor_despues, codigo_falla_id, NULL, motivo_valor_id, origen_frecuencia, caudal_lh, origen, postura, angulo_max_gr FROM v2.Eventos WHERE tipo = 'ALARMA' ORDER BY evento_id DESC;
  SET @evx = SCOPE_IDENTITY();
  SET @n0 = (SELECT COUNT(*) FROM v2.Intervenciones);
  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @evx, @accion = 'ASIGNAR', @causa_id = NULL, @nota = NULL, @equipo_destino = 'CERO-009', @hasta = NULL;
  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @evx, @accion = 'ANOTAR', @causa_id = @cz, @nota = N'cerrado', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  SELECT @ok = CASE WHEN g.estado = 'CERRADO' AND g.causa_id = @cz AND g.equipo_num_asignado = (SELECT equipo_num FROM v2.Equipos WHERE codigo = 'CERO-009') THEN 1 ELSE 0 END, @det = CONCAT(g.estado, ' asignado ', g.equipo_num_asignado) FROM v2.CasosGestion g WHERE g.origen = 'EV' AND g.clave = @evx;
  INSERT @r VALUES ('A6 asignar y luego ANOTAR conserva CERO', NULL, NULL, @ok, @det);
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A6 asignar y luego ANOTAR conserva CERO', NULL, NULL, CASE WHEN @stage = 2 AND @en = -1 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY
  INSERT v2.Eventos (tipo, inversor_num, equipo_num, instante, valor_antes, valor_despues, codigo_falla_id, fin, motivo_valor_id, origen_frecuencia, caudal_lh, origen, postura, angulo_max_gr)
  SELECT TOP 1 tipo, inversor_num, NULL, '2000-01-01', valor_antes, valor_despues, codigo_falla_id, NULL, motivo_valor_id, origen_frecuencia, caudal_lh, origen, postura, angulo_max_gr FROM v2.Eventos WHERE tipo = 'ALARMA' ORDER BY evento_id DESC;
  SET @evx = SCOPE_IDENTITY();
  SET @n0 = (SELECT COUNT(*) FROM v2.Intervenciones);
  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @evx, @accion = 'REVISION', @causa_id = NULL, @nota = NULL, @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A6 REVISION sin CERO -> 50400', NULL, NULL, 0, N'no hubo error (esperado 50400)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A6 REVISION sin CERO -> 50400', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50400 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY
  INSERT v2.Eventos (tipo, inversor_num, equipo_num, instante, valor_antes, valor_despues, codigo_falla_id, fin, motivo_valor_id, origen_frecuencia, caudal_lh, origen, postura, angulo_max_gr)
  SELECT TOP 1 tipo, inversor_num, NULL, '2000-01-01', valor_antes, valor_despues, codigo_falla_id, NULL, motivo_valor_id, origen_frecuencia, caudal_lh, origen, postura, angulo_max_gr FROM v2.Eventos WHERE tipo = 'ALARMA' ORDER BY evento_id DESC;
  SET @evx = SCOPE_IDENTITY();
  SET @n0 = (SELECT COUNT(*) FROM v2.Intervenciones);
  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @evx, @accion = 'ASIGNAR', @causa_id = NULL, @nota = NULL, @equipo_destino = 'CERO-009', @hasta = NULL;
  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @evx, @accion = 'REVISION', @causa_id = NULL, @nota = NULL, @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  SELECT @ok = CASE WHEN g.estado = 'REVISION' AND i.clase = 'INSPECCION' AND i.estado = 'ABIERTA' AND i.equipo_num = (SELECT equipo_num FROM v2.Equipos WHERE codigo = 'CERO-009') AND (SELECT COUNT(*) FROM v2.Intervenciones) = @n0 + 1 THEN 1 ELSE 0 END,
         @det = CONCAT('orden ', g.intervencion_num, ' ', i.clase, '/', i.estado, ' equipo ', i.equipo_num, ' tipo_mant ', i.tipo_mantenimiento) FROM v2.CasosGestion g JOIN v2.Intervenciones i ON i.intervencion_num = g.intervencion_num WHERE g.origen = 'EV' AND g.clave = @evx;
  INSERT @r VALUES ('A6 asignar y luego REVISION: orden del CERO asignado', NULL, NULL, @ok, @det);
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A6 asignar y luego REVISION: orden del CERO asignado', NULL, NULL, CASE WHEN @stage = 2 AND @en = -1 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SELECT 'RES' AS k, prueba, COUNT(*) n, SUM(CAST(ok AS INT)) ok FROM @r GROUP BY prueba ORDER BY MIN(CAST(ok AS INT)), prueba;
SELECT 'FALLO' AS k, prueba, caso, detalle FROM @r WHERE ISNULL(ok,0) = 0;
SELECT 'DET' AS k, prueba, detalle FROM @r WHERE ok = 1 AND detalle LIKE '%#%';
IF @@TRANCOUNT > 0 ROLLBACK;
GO

-- ===== A7: roles y datos invalidos =====

DECLARE @r TABLE(prueba VARCHAR(80), cero VARCHAR(30), caso VARCHAR(40), ok BIT, detalle NVARCHAR(400));
DECLARE @adm UNIQUEIDENTIFIER = (SELECT TOP 1 u.usuario_id FROM v2.Usuarios u JOIN v2.UsuarioRoles ur ON ur.usuario_id = u.usuario_id JOIN v2.Roles r ON r.rol_id = ur.rol_id WHERE r.codigo = 'ADMINISTRADOR' AND u.activo = 1 ORDER BY u.username);
DECLARE @cz SMALLINT = (SELECT causa_id FROM v2.CausasParo WHERE codigo = 'LIMPIEZA_PROGRAMADA'), @cz2 SMALLINT = (SELECT causa_id FROM v2.CausasParo WHERE codigo = 'STANDBY_PRODUCCION');
DECLARE @ev BIGINT = (SELECT MIN(evento_id) FROM v2.Eventos WHERE tipo = 'ALARMA' AND equipo_num IS NOT NULL),
        @pa BIGINT = (SELECT MIN(paro_id) FROM v2.Paros WHERE estado = 'PROPUESTO' AND equipo_num IS NOT NULL),
        @ce BIGINT = (SELECT MIN(cambio_num) FROM v2.CambiosEstado WHERE estado = 'PENDIENTE' AND tipo <> 'LECT_SIN_IDENT' AND equipo_num IS NOT NULL),
        @pac BIGINT = (SELECT MIN(p.paro_id) FROM v2.Paros p WHERE p.estado = 'CONFIRMADO' AND p.causa_id <> (SELECT causa_id FROM v2.CausasParo WHERE codigo = 'LIMPIEZA_PROGRAMADA')
                       AND NOT EXISTS (SELECT 1 FROM v2.CasosGestion g WHERE g.origen = 'PA' AND g.clave = p.paro_id)
                       AND (SELECT COUNT(*) FROM v2.Paros p2 WHERE p2.equipo_num = p.equipo_num AND p2.inicio = p.inicio AND ISNULL(p2.fin,'9999-12-31') = ISNULL(p.fin,'9999-12-31') AND p2.estado <> 'DESCARTADO') = 1),
        @evx BIGINT, @u UNIQUEIDENTIFIER, @stage INT, @ok BIT, @det NVARCHAR(400), @n0 INT, @t1 BIGINT, @t2 BIGINT, @en INT, @em NVARCHAR(400), @a NVARCHAR(MAX);
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY
  SET @u = (SELECT TOP 1 u.usuario_id FROM v2.Usuarios u JOIN v2.UsuarioRoles ur ON ur.usuario_id = u.usuario_id JOIN v2.Roles r ON r.rol_id = ur.rol_id WHERE u.activo = 1 AND r.codigo = 'ADMINISTRADOR' AND NOT EXISTS (SELECT 1 FROM v2.UsuarioRoles ur2 JOIN v2.Roles r2 ON r2.rol_id = ur2.rol_id WHERE ur2.usuario_id = u.usuario_id AND r2.codigo IN ('ADMINISTRADOR','ING_MANTENIMIENTO','TECNICO','TECNICO_ELECTRICO','TECNICO_MECANICO','DIRECTOR_PRODUCCION') AND r2.codigo <> 'ADMINISTRADOR') ORDER BY u.username);
  IF @u IS NULL SET @u = (SELECT TOP 1 u.usuario_id FROM v2.Usuarios u JOIN v2.UsuarioRoles ur ON ur.usuario_id = u.usuario_id JOIN v2.Roles r ON r.rol_id = ur.rol_id WHERE u.activo = 1 AND r.codigo = 'ADMINISTRADOR' ORDER BY u.username);
  IF @u IS NULL THROW 51000, N'sin usuario activo con ese rol', 1;
  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @u, @origen = 'EV', @clave = @ev, @accion = 'ANOTAR', @causa_id = @cz, @nota = N'rol prueba', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  SELECT @ok = CASE WHEN g.estado = 'CERRADO' AND g.usuario_id = @u THEN 1 ELSE 0 END, @det = g.estado FROM v2.CasosGestion g WHERE g.origen = 'EV' AND g.clave = @ev;
  INSERT @r VALUES ('A7 rol permitido ADMINISTRADOR', NULL, NULL, @ok, @det);
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A7 rol permitido ADMINISTRADOR', NULL, NULL, CASE WHEN @stage = 2 AND @en = -1 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY
  SET @u = (SELECT TOP 1 u.usuario_id FROM v2.Usuarios u JOIN v2.UsuarioRoles ur ON ur.usuario_id = u.usuario_id JOIN v2.Roles r ON r.rol_id = ur.rol_id WHERE u.activo = 1 AND r.codigo = 'ING_MANTENIMIENTO' AND NOT EXISTS (SELECT 1 FROM v2.UsuarioRoles ur2 JOIN v2.Roles r2 ON r2.rol_id = ur2.rol_id WHERE ur2.usuario_id = u.usuario_id AND r2.codigo IN ('ADMINISTRADOR','ING_MANTENIMIENTO','TECNICO','TECNICO_ELECTRICO','TECNICO_MECANICO','DIRECTOR_PRODUCCION') AND r2.codigo <> 'ING_MANTENIMIENTO') ORDER BY u.username);
  IF @u IS NULL SET @u = (SELECT TOP 1 u.usuario_id FROM v2.Usuarios u JOIN v2.UsuarioRoles ur ON ur.usuario_id = u.usuario_id JOIN v2.Roles r ON r.rol_id = ur.rol_id WHERE u.activo = 1 AND r.codigo = 'ING_MANTENIMIENTO' ORDER BY u.username);
  IF @u IS NULL THROW 51000, N'sin usuario activo con ese rol', 1;
  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @u, @origen = 'EV', @clave = @ev, @accion = 'ANOTAR', @causa_id = @cz, @nota = N'rol prueba', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  SELECT @ok = CASE WHEN g.estado = 'CERRADO' AND g.usuario_id = @u THEN 1 ELSE 0 END, @det = g.estado FROM v2.CasosGestion g WHERE g.origen = 'EV' AND g.clave = @ev;
  INSERT @r VALUES ('A7 rol permitido ING_MANTENIMIENTO', NULL, NULL, @ok, @det);
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A7 rol permitido ING_MANTENIMIENTO', NULL, NULL, CASE WHEN @stage = 2 AND @en = -1 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY
  SET @u = (SELECT TOP 1 u.usuario_id FROM v2.Usuarios u JOIN v2.UsuarioRoles ur ON ur.usuario_id = u.usuario_id JOIN v2.Roles r ON r.rol_id = ur.rol_id WHERE u.activo = 1 AND r.codigo = 'TECNICO' AND NOT EXISTS (SELECT 1 FROM v2.UsuarioRoles ur2 JOIN v2.Roles r2 ON r2.rol_id = ur2.rol_id WHERE ur2.usuario_id = u.usuario_id AND r2.codigo IN ('ADMINISTRADOR','ING_MANTENIMIENTO','TECNICO','TECNICO_ELECTRICO','TECNICO_MECANICO','DIRECTOR_PRODUCCION') AND r2.codigo <> 'TECNICO') ORDER BY u.username);
  IF @u IS NULL SET @u = (SELECT TOP 1 u.usuario_id FROM v2.Usuarios u JOIN v2.UsuarioRoles ur ON ur.usuario_id = u.usuario_id JOIN v2.Roles r ON r.rol_id = ur.rol_id WHERE u.activo = 1 AND r.codigo = 'TECNICO' ORDER BY u.username);
  IF @u IS NULL THROW 51000, N'sin usuario activo con ese rol', 1;
  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @u, @origen = 'EV', @clave = @ev, @accion = 'ANOTAR', @causa_id = @cz, @nota = N'rol prueba', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  SELECT @ok = CASE WHEN g.estado = 'CERRADO' AND g.usuario_id = @u THEN 1 ELSE 0 END, @det = g.estado FROM v2.CasosGestion g WHERE g.origen = 'EV' AND g.clave = @ev;
  INSERT @r VALUES ('A7 rol permitido TECNICO', NULL, NULL, @ok, @det);
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A7 rol permitido TECNICO', NULL, NULL, CASE WHEN @stage = 2 AND @en = -1 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY
  SET @u = (SELECT TOP 1 u.usuario_id FROM v2.Usuarios u JOIN v2.UsuarioRoles ur ON ur.usuario_id = u.usuario_id JOIN v2.Roles r ON r.rol_id = ur.rol_id WHERE u.activo = 1 AND r.codigo = 'TECNICO_ELECTRICO' AND NOT EXISTS (SELECT 1 FROM v2.UsuarioRoles ur2 JOIN v2.Roles r2 ON r2.rol_id = ur2.rol_id WHERE ur2.usuario_id = u.usuario_id AND r2.codigo IN ('ADMINISTRADOR','ING_MANTENIMIENTO','TECNICO','TECNICO_ELECTRICO','TECNICO_MECANICO','DIRECTOR_PRODUCCION') AND r2.codigo <> 'TECNICO_ELECTRICO') ORDER BY u.username);
  IF @u IS NULL SET @u = (SELECT TOP 1 u.usuario_id FROM v2.Usuarios u JOIN v2.UsuarioRoles ur ON ur.usuario_id = u.usuario_id JOIN v2.Roles r ON r.rol_id = ur.rol_id WHERE u.activo = 1 AND r.codigo = 'TECNICO_ELECTRICO' ORDER BY u.username);
  IF @u IS NULL THROW 51000, N'sin usuario activo con ese rol', 1;
  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @u, @origen = 'EV', @clave = @ev, @accion = 'ANOTAR', @causa_id = @cz, @nota = N'rol prueba', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  SELECT @ok = CASE WHEN g.estado = 'CERRADO' AND g.usuario_id = @u THEN 1 ELSE 0 END, @det = g.estado FROM v2.CasosGestion g WHERE g.origen = 'EV' AND g.clave = @ev;
  INSERT @r VALUES ('A7 rol permitido TECNICO_ELECTRICO', NULL, NULL, @ok, @det);
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A7 rol permitido TECNICO_ELECTRICO', NULL, NULL, CASE WHEN @stage = 2 AND @en = -1 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY
  SET @u = (SELECT TOP 1 u.usuario_id FROM v2.Usuarios u JOIN v2.UsuarioRoles ur ON ur.usuario_id = u.usuario_id JOIN v2.Roles r ON r.rol_id = ur.rol_id WHERE u.activo = 1 AND r.codigo = 'TECNICO_MECANICO' AND NOT EXISTS (SELECT 1 FROM v2.UsuarioRoles ur2 JOIN v2.Roles r2 ON r2.rol_id = ur2.rol_id WHERE ur2.usuario_id = u.usuario_id AND r2.codigo IN ('ADMINISTRADOR','ING_MANTENIMIENTO','TECNICO','TECNICO_ELECTRICO','TECNICO_MECANICO','DIRECTOR_PRODUCCION') AND r2.codigo <> 'TECNICO_MECANICO') ORDER BY u.username);
  IF @u IS NULL SET @u = (SELECT TOP 1 u.usuario_id FROM v2.Usuarios u JOIN v2.UsuarioRoles ur ON ur.usuario_id = u.usuario_id JOIN v2.Roles r ON r.rol_id = ur.rol_id WHERE u.activo = 1 AND r.codigo = 'TECNICO_MECANICO' ORDER BY u.username);
  IF @u IS NULL THROW 51000, N'sin usuario activo con ese rol', 1;
  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @u, @origen = 'EV', @clave = @ev, @accion = 'ANOTAR', @causa_id = @cz, @nota = N'rol prueba', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  SELECT @ok = CASE WHEN g.estado = 'CERRADO' AND g.usuario_id = @u THEN 1 ELSE 0 END, @det = g.estado FROM v2.CasosGestion g WHERE g.origen = 'EV' AND g.clave = @ev;
  INSERT @r VALUES ('A7 rol permitido TECNICO_MECANICO', NULL, NULL, @ok, @det);
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A7 rol permitido TECNICO_MECANICO', NULL, NULL, CASE WHEN @stage = 2 AND @en = -1 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY
  SET @u = (SELECT TOP 1 u.usuario_id FROM v2.Usuarios u JOIN v2.UsuarioRoles ur ON ur.usuario_id = u.usuario_id JOIN v2.Roles r ON r.rol_id = ur.rol_id WHERE u.activo = 1 AND r.codigo = 'DIRECTOR_PRODUCCION' AND NOT EXISTS (SELECT 1 FROM v2.UsuarioRoles ur2 JOIN v2.Roles r2 ON r2.rol_id = ur2.rol_id WHERE ur2.usuario_id = u.usuario_id AND r2.codigo IN ('ADMINISTRADOR','ING_MANTENIMIENTO','TECNICO','TECNICO_ELECTRICO','TECNICO_MECANICO','DIRECTOR_PRODUCCION') AND r2.codigo <> 'DIRECTOR_PRODUCCION') ORDER BY u.username);
  IF @u IS NULL SET @u = (SELECT TOP 1 u.usuario_id FROM v2.Usuarios u JOIN v2.UsuarioRoles ur ON ur.usuario_id = u.usuario_id JOIN v2.Roles r ON r.rol_id = ur.rol_id WHERE u.activo = 1 AND r.codigo = 'DIRECTOR_PRODUCCION' ORDER BY u.username);
  IF @u IS NULL THROW 51000, N'sin usuario activo con ese rol', 1;
  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @u, @origen = 'EV', @clave = @ev, @accion = 'ANOTAR', @causa_id = @cz, @nota = N'rol prueba', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  SELECT @ok = CASE WHEN g.estado = 'CERRADO' AND g.usuario_id = @u THEN 1 ELSE 0 END, @det = g.estado FROM v2.CasosGestion g WHERE g.origen = 'EV' AND g.clave = @ev;
  INSERT @r VALUES ('A7 rol NO permitido DIRECTOR_PRODUCCION -> 50403', NULL, NULL, 0, N'no hubo error (esperado 50403)'); -- V088: solo ve la Bandeja
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A7 rol NO permitido DIRECTOR_PRODUCCION -> 50403', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50403 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY
  SET @u = (SELECT TOP 1 u.usuario_id FROM v2.Usuarios u JOIN v2.UsuarioRoles ur ON ur.usuario_id = u.usuario_id JOIN v2.Roles r ON r.rol_id = ur.rol_id WHERE u.activo = 1 AND r.codigo = 'TECNICO_OPERATIVO' AND NOT EXISTS (SELECT 1 FROM v2.UsuarioRoles ur2 JOIN v2.Roles r2 ON r2.rol_id = ur2.rol_id WHERE ur2.usuario_id = u.usuario_id AND r2.codigo IN ('ADMINISTRADOR','ING_MANTENIMIENTO','TECNICO','TECNICO_ELECTRICO','TECNICO_MECANICO','DIRECTOR_PRODUCCION') AND r2.codigo <> 'TECNICO_OPERATIVO') ORDER BY u.username);
  IF @u IS NULL SET @u = (SELECT TOP 1 u.usuario_id FROM v2.Usuarios u JOIN v2.UsuarioRoles ur ON ur.usuario_id = u.usuario_id JOIN v2.Roles r ON r.rol_id = ur.rol_id WHERE u.activo = 1 AND r.codigo = 'TECNICO_OPERATIVO' ORDER BY u.username);
  IF @u IS NULL THROW 51000, N'sin usuario activo con ese rol', 1;
  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @u, @origen = 'EV', @clave = @ev, @accion = 'ANOTAR', @causa_id = @cz, @nota = N'rol prueba', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A7 rol NO permitido TECNICO_OPERATIVO -> 50403', NULL, NULL, 0, N'no hubo error (esperado 50403)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A7 rol NO permitido TECNICO_OPERATIVO -> 50403', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50403 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY
  SET @u = (SELECT TOP 1 u.usuario_id FROM v2.Usuarios u JOIN v2.UsuarioRoles ur ON ur.usuario_id = u.usuario_id JOIN v2.Roles r ON r.rol_id = ur.rol_id WHERE u.activo = 1 AND r.codigo = 'ING_MANT_MECANICO' AND NOT EXISTS (SELECT 1 FROM v2.UsuarioRoles ur2 JOIN v2.Roles r2 ON r2.rol_id = ur2.rol_id WHERE ur2.usuario_id = u.usuario_id AND r2.codigo IN ('ADMINISTRADOR','ING_MANTENIMIENTO','TECNICO','TECNICO_ELECTRICO','TECNICO_MECANICO','DIRECTOR_PRODUCCION') AND r2.codigo <> 'ING_MANT_MECANICO') ORDER BY u.username);
  IF @u IS NULL SET @u = (SELECT TOP 1 u.usuario_id FROM v2.Usuarios u JOIN v2.UsuarioRoles ur ON ur.usuario_id = u.usuario_id JOIN v2.Roles r ON r.rol_id = ur.rol_id WHERE u.activo = 1 AND r.codigo = 'ING_MANT_MECANICO' ORDER BY u.username);
  IF @u IS NULL THROW 51000, N'sin usuario activo con ese rol', 1;
  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @u, @origen = 'EV', @clave = @ev, @accion = 'ANOTAR', @causa_id = @cz, @nota = N'rol prueba', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A7 rol NO permitido ING_MANT_MECANICO -> 50403', NULL, NULL, 0, N'no hubo error (esperado 50403)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A7 rol NO permitido ING_MANT_MECANICO -> 50403', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50403 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY
  SET @u = (SELECT TOP 1 u.usuario_id FROM v2.Usuarios u JOIN v2.UsuarioRoles ur ON ur.usuario_id = u.usuario_id JOIN v2.Roles r ON r.rol_id = ur.rol_id WHERE u.activo = 1 AND r.codigo = 'ING_MANT_ELECTRICO' AND NOT EXISTS (SELECT 1 FROM v2.UsuarioRoles ur2 JOIN v2.Roles r2 ON r2.rol_id = ur2.rol_id WHERE ur2.usuario_id = u.usuario_id AND r2.codigo IN ('ADMINISTRADOR','ING_MANTENIMIENTO','TECNICO','TECNICO_ELECTRICO','TECNICO_MECANICO','DIRECTOR_PRODUCCION') AND r2.codigo <> 'ING_MANT_ELECTRICO') ORDER BY u.username);
  IF @u IS NULL SET @u = (SELECT TOP 1 u.usuario_id FROM v2.Usuarios u JOIN v2.UsuarioRoles ur ON ur.usuario_id = u.usuario_id JOIN v2.Roles r ON r.rol_id = ur.rol_id WHERE u.activo = 1 AND r.codigo = 'ING_MANT_ELECTRICO' ORDER BY u.username);
  IF @u IS NULL THROW 51000, N'sin usuario activo con ese rol', 1;
  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @u, @origen = 'EV', @clave = @ev, @accion = 'ANOTAR', @causa_id = @cz, @nota = N'rol prueba', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A7 rol NO permitido ING_MANT_ELECTRICO -> 50403', NULL, NULL, 0, N'no hubo error (esperado 50403)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A7 rol NO permitido ING_MANT_ELECTRICO -> 50403', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50403 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @ev, @accion = 'ANOTAR', @causa_id = 32000, @nota = N'x', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A7 causa inexistente -> 50400', NULL, NULL, 0, N'no hubo error (esperado 50400)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A7 causa inexistente -> 50400', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50400 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY
  UPDATE v2.CausasParo SET activo = 0 WHERE causa_id = @cz2;
  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @ev, @accion = 'ANOTAR', @causa_id = @cz2, @nota = N'x', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A7 causa apagada -> 50400', NULL, NULL, 0, N'no hubo error (esperado 50400)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A7 causa apagada -> 50400', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50400 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @ev, @accion = 'ANOTAR', @causa_id = NULL, @nota = NULL, @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A7 ANOTAR sin causa -> 50400', NULL, NULL, 0, N'no hubo error (esperado 50400)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A7 ANOTAR sin causa -> 50400', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50400 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = 2000000000, @accion = 'ANOTAR', @causa_id = @cz, @nota = N'x', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A7 caso inexistente EV -> 50404', NULL, NULL, 0, N'no hubo error (esperado 50404)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A7 caso inexistente EV -> 50404', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50404 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'PA', @clave = 2000000000, @accion = 'ANOTAR', @causa_id = @cz, @nota = N'x', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A7 caso inexistente PA -> 50404', NULL, NULL, 0, N'no hubo error (esperado 50404)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A7 caso inexistente PA -> 50404', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50404 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'CE', @clave = 2000000000, @accion = 'ANOTAR', @causa_id = @cz, @nota = N'x', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A7 caso inexistente CE -> 50404', NULL, NULL, 0, N'no hubo error (esperado 50404)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A7 caso inexistente CE -> 50404', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50404 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'AV', @clave = 2000000000, @accion = 'ANOTAR', @causa_id = @cz, @nota = N'x', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A7 caso inexistente AV -> 50404', NULL, NULL, 0, N'no hubo error (esperado 50404)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A7 caso inexistente AV -> 50404', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50404 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'AV', @clave = 5000000000, @accion = 'ANOTAR', @causa_id = @cz, @nota = N'x', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A7 caso inexistente AV clave > INT -> 50404', NULL, NULL, 0, N'no hubo error (esperado 50404)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A7 caso inexistente AV clave > INT -> 50404', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50404 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'XX', @clave = @ev, @accion = 'ANOTAR', @causa_id = @cz, @nota = N'x', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A7 origen invalido -> 50400', NULL, NULL, 0, N'no hubo error (esperado 50400)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A7 origen invalido -> 50400', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50400 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = @ev, @accion = 'BORRAR', @causa_id = @cz, @nota = N'x', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A7 accion invalida -> 50400', NULL, NULL, 0, N'no hubo error (esperado 50400)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A7 accion invalida -> 50400', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50400 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SET @stage = 0; SET @ok = NULL; SET @det = NULL;
BEGIN TRANSACTION;


BEGIN TRY

  EXECUTE AS USER = 'app_demo_user';
  SET @stage = 1;

  SET @stage = 2;
EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @adm, @origen = 'EV', @clave = 0, @accion = 'ANOTAR', @causa_id = @cz, @nota = N'x', @equipo_destino = NULL, @hasta = NULL;
  REVERT;
  SET @stage = 3;
  INSERT @r VALUES ('A7 clave 0 -> 50400', NULL, NULL, 0, N'no hubo error (esperado 50400)');
END TRY
BEGIN CATCH
  SET @en = ERROR_NUMBER(); SET @em = ERROR_MESSAGE();
  IF @@TRANCOUNT > 0 ROLLBACK;
  IF USER_NAME() = 'app_demo_user' REVERT;
  INSERT @r VALUES ('A7 clave 0 -> 50400', NULL, NULL, CASE WHEN @stage = 2 AND @en = 50400 THEN 1 ELSE 0 END, CONCAT(N'etapa ', @stage, N': ', @en, N' ', @em));
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;
SELECT 'RES' AS k, prueba, COUNT(*) n, SUM(CAST(ok AS INT)) ok FROM @r GROUP BY prueba ORDER BY MIN(CAST(ok AS INT)), prueba;
SELECT 'FALLO' AS k, prueba, caso, detalle FROM @r WHERE ISNULL(ok,0) = 0;
SELECT 'DET' AS k, prueba, detalle FROM @r WHERE ok = 1 AND detalle LIKE '%#%';
IF @@TRANCOUNT > 0 ROLLBACK;
GO
