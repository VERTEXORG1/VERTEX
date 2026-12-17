-- ============================================================
-- PERMISOS_pestana_pruebas.sql  (VERTEX_V2; requiere V088). NO deja ningun dato: todo va en BEGIN TRANSACTION ... ROLLBACK.
-- sqlcmd -S localhost -E -C -d VERTEX_V2 -I -f 65001 -b -s"|" -W -i tests/PERMISOS_pestana_pruebas.sql
-- Crea un usuario temporal por cada rol y compara con la matriz acordada el 16/12/2026. Salida: RES|prueba|casos|fallos y FALLO|detalle.
-- ============================================================
SET NOCOUNT ON; SET XACT_ABORT OFF;
GO
DECLARE @esp TABLE (rol VARCHAR(50), ver VARCHAR(200), editar VARCHAR(200), pesos BIT);
INSERT @esp VALUES
 ('TECNICO_OPERATIVO','DASHBOARD,PLANTA,EQUIPOS,PRODUCCION,ENERGIA,RED','',0),
 ('TECNICO_OPERATIVO_PASTA','DASHBOARD,PLANTA,EQUIPOS,PRODUCCION,ENERGIA,RED','',0),
 ('TECNICO','DASHBOARD,PLANTA,EQUIPOS,PRODUCCION,ENERGIA,RED,MANTENIMIENTO','BANDEJA',0),
 ('TECNICO_MECANICO','DASHBOARD,PLANTA,EQUIPOS,PRODUCCION,ENERGIA,RED,MANTENIMIENTO','BANDEJA',0),
 ('TECNICO_ELECTRICO','DASHBOARD,PLANTA,EQUIPOS,PRODUCCION,ENERGIA,RED,MANTENIMIENTO','BANDEJA',0),
 ('ING_MANTENIMIENTO','DASHBOARD,PLANTA,EQUIPOS,BANDEJA,MANTENIMIENTO,PRODUCCION,ENERGIA,RED,GRAFICAS','',1),
 ('ING_MANT_MECANICO','DASHBOARD,PLANTA,EQUIPOS,BANDEJA,MANTENIMIENTO,PRODUCCION,ENERGIA,RED,GRAFICAS','',1),
 ('ING_MANT_ELECTRICO','DASHBOARD,PLANTA,EQUIPOS,BANDEJA,MANTENIMIENTO,PRODUCCION,ENERGIA,RED,GRAFICAS','',1),
 ('GERENTE','DASHBOARD,PLANTA,EQUIPOS,BANDEJA,MANTENIMIENTO,PRODUCCION,ENERGIA,RED,GRAFICAS','',1),
 ('DIRECTOR_PRODUCCION','DASHBOARD,PLANTA,EQUIPOS,ENERGIA,RED,GRAFICAS,BANDEJA','PRODUCCION',1),
 ('CONSULTA','','',0),
 ('ADMINISTRADOR','','DASHBOARD,PLANTA,EQUIPOS,BANDEJA,MANTENIMIENTO,PRODUCCION,ENERGIA,RED,GRAFICAS,ADMINISTRACION',1);
DECLARE @u TABLE (rol VARCHAR(50), id UNIQUEIDENTIFIER DEFAULT NEWID());
DECLARE @f TABLE (d NVARCHAR(300));
BEGIN TRANSACTION;
INSERT @u (rol) SELECT rol FROM @esp;
INSERT v2.Usuarios (usuario_id, username, nombre, activo, puede_entrar, creado_en, debe_cambiar_password, intentos_fallidos)
SELECT id, LOWER(CONCAT('zz.', rol)), N'Prueba', 1, 0, SYSUTCDATETIME(), 0, 0 FROM @u;
INSERT v2.UsuarioRoles (usuario_id, rol_id, asignado_en) SELECT u.id, r.rol_id, SYSUTCDATETIME() FROM @u u JOIN v2.Roles r ON r.codigo = u.rol;

-- 1. Nivel efectivo, 12 roles x 10 pestanas
DECLARE @n TABLE (rol VARCHAR(50), pestana VARCHAR(20), real VARCHAR(6), esp VARCHAR(6));
INSERT @n SELECT e.rol, c.codigo, dbo.fn_vx_nivel_pestana_v2(u.id, c.codigo),
  CASE WHEN ',' + e.editar + ',' LIKE '%,' + c.codigo + ',%' THEN 'EDITAR' WHEN ',' + e.ver + ',' LIKE '%,' + c.codigo + ',%' THEN 'VER' ELSE 'NO' END
FROM @esp e JOIN @u u ON u.rol = e.rol CROSS JOIN v2.Catalogos c WHERE c.catalogo = 'PESTANA' AND c.activo = 1;
INSERT @f SELECT CONCAT('nivel ', rol, ' ', pestana, ': ', real, ' en vez de ', esp) FROM @n WHERE real <> esp;
SELECT 'RES' a, 'niveles' b, COUNT(*) c, SUM(IIF(real <> esp, 1, 0)) d FROM @n;

-- 2. Pesos por rol
INSERT @f SELECT CONCAT('pesos ', e.rol) FROM @esp e
WHERE e.pesos <> CASE WHEN EXISTS (SELECT 1 FROM v2.Permisos p JOIN v2.Roles r ON r.rol_id = p.rol_id WHERE r.codigo = e.rol AND p.accion = 'VER_COSTOS' AND p.nivel = 'EDITAR') THEN 1 ELSE 0 END;

-- 3. Verificador: cada rol contra BANDEJA, MANTENIMIENTO, PRODUCCION, GRAFICAS y la lista doble
DECLARE @p TABLE (i INT IDENTITY, rol VARCHAR(50), id UNIQUEIDENTIFIER, lista VARCHAR(60), esp BIT);
INSERT @p SELECT e.rol, u.id, l.l, CASE WHEN EXISTS (SELECT 1 FROM STRING_SPLIT(l.l, ',') s WHERE ',' + e.editar + ',' LIKE '%,' + s.value + ',%') THEN 1 ELSE 0 END
FROM @esp e JOIN @u u ON u.rol = e.rol CROSS JOIN (VALUES ('BANDEJA'), ('MANTENIMIENTO'), ('PRODUCCION'), ('GRAFICAS'), ('BANDEJA,MANTENIMIENTO')) l(l);
DECLARE @i INT = 1, @m INT = (SELECT COUNT(*) FROM @p), @id UNIQUEIDENTIFIER, @l VARCHAR(60), @e BIT, @r VARCHAR(50), @ok BIT, @us NVARCHAR(200), @cx VARCHAR(20), @num INT;
WHILE @i <= @m
BEGIN
  SELECT @id = id, @l = lista, @e = esp, @r = rol, @ok = 1, @num = 0 FROM @p WHERE i = @i;
  BEGIN TRY EXEC dbo.sp_vx_actor_verificar_v2 @id, NULL, 'PRUEBA', 'Permisos', NULL, NULL, @us OUTPUT, @cx OUTPUT, @pestanas = @l; END TRY
  BEGIN CATCH SELECT @ok = 0, @num = ERROR_NUMBER(); END CATCH
  IF @ok <> @e OR (@ok = 0 AND @num <> 50403) INSERT @f VALUES (CONCAT('verificador ', @r, ' ', @l, ' ok=', @ok, ' error=', @num));
  SET @i += 1;
END
SELECT 'RES' a, 'verificador' b, @m c, (SELECT COUNT(*) FROM @f WHERE d LIKE 'verificador%') d;

-- 4. Guardado por rol y excepcion de usuario (manda el usuario; HEREDA lo devuelve al rol)
DECLARE @adm UNIQUEIDENTIFIER = (SELECT id FROM @u WHERE rol = 'ADMINISTRADOR'), @ger UNIQUEIDENTIFIER = (SELECT id FROM @u WHERE rol = 'GERENTE');
EXEC dbo.sp_vx_permisos_pestana_guardar_v2 @actor_id = @adm, @usuario_objetivo_id = @ger, @motivo = N'prueba de excepcion', @matriz_json = N'[{"pestana":"RED","nivel":"NO"}]';
IF dbo.fn_vx_nivel_pestana_v2(@ger, 'RED') <> 'NO' INSERT @f VALUES ('la excepcion NO no gana al rol');
EXEC dbo.sp_vx_permisos_rol_guardar_v2 @actor_id = @adm, @rol_codigo = 'GERENTE', @motivo = N'prueba de guardado', @matriz_json = N'[{"pestana":"RED","nivel":"EDITAR"}]';
IF dbo.fn_vx_nivel_pestana_v2(@ger, 'RED') <> 'NO' INSERT @f VALUES ('el cambio del rol piso la excepcion');
EXEC dbo.sp_vx_permisos_pestana_guardar_v2 @actor_id = @adm, @usuario_objetivo_id = @ger, @motivo = N'prueba de herencia', @matriz_json = N'[{"pestana":"RED","nivel":"HEREDA"}]';
IF dbo.fn_vx_nivel_pestana_v2(@ger, 'RED') <> 'EDITAR' INSERT @f VALUES ('HEREDA no devuelve al nivel del rol');
IF (SELECT COUNT(*) FROM v2.Permisos p JOIN v2.Roles r ON r.rol_id = p.rol_id WHERE r.codigo = 'GERENTE' AND p.pestana IS NOT NULL) <> 10 INSERT @f VALUES ('el guardado por rol cambio el numero de filas');
-- 5. Usuario inactivo: nada
UPDATE v2.Usuarios SET activo = 0 WHERE usuario_id = @ger;
IF dbo.fn_vx_nivel_pestana_v2(@ger, 'PLANTA') <> 'NO' INSERT @f VALUES ('usuario inactivo con acceso');
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
SELECT 'FALLO' a, d FROM @f;
SELECT 'RES' a, 'total fallos' b, COUNT(*) c FROM @f;
SELECT 'RES' a, 'usuarios zz que quedaron' b, COUNT(*) c FROM v2.Usuarios WHERE username LIKE 'zz.%';
GO
-- 6. Guardados reales negados por rol: escritura rechazada aunque llegue directo al procedimiento. Cada caso en su transaccion.
DECLARE @c TABLE (i INT IDENTITY, rol VARCHAR(50), sp VARCHAR(20));
INSERT @c SELECT r, s FROM (VALUES ('ING_MANT_MECANICO'), ('ING_MANT_ELECTRICO'), ('DIRECTOR_PRODUCCION'), ('TECNICO_OPERATIVO'), ('GERENTE')) a(r) CROSS JOIN (VALUES ('CASO'), ('ORDENES'), ('ROL')) b(s);
DECLARE @i INT = 1, @m INT = (SELECT COUNT(*) FROM @c), @rol VARCHAR(50), @sp VARCHAR(20), @id UNIQUEIDENTIFIER, @num INT, @mal INT = 0, @k BIGINT = (SELECT MIN(evento_id) FROM v2.Eventos);
WHILE @i <= @m
BEGIN
  SELECT @rol = rol, @sp = sp, @id = NEWID(), @num = 0 FROM @c WHERE i = @i;
  BEGIN TRANSACTION;
  INSERT v2.Usuarios (usuario_id, username, nombre, activo, puede_entrar, creado_en, debe_cambiar_password, intentos_fallidos) VALUES (@id, 'zz.caso', N'Prueba', 1, 0, SYSUTCDATETIME(), 0, 0);
  INSERT v2.UsuarioRoles (usuario_id, rol_id, asignado_en) SELECT @id, rol_id, SYSUTCDATETIME() FROM v2.Roles WHERE codigo = @rol;
  BEGIN TRY
    IF @sp = 'CASO' EXEC dbo.sp_vx_caso_gestionar_v2 @actor_id = @id, @origen = 'EV', @clave = @k, @accion = 'DESCARTAR', @nota = N'prueba de permiso';
    IF @sp = 'ROL' EXEC dbo.sp_vx_permisos_rol_guardar_v2 @actor_id = @id, @rol_codigo = 'GERENTE', @motivo = N'prueba de permiso', @matriz_json = N'[{"pestana":"RED","nivel":"EDITAR"}]';
    IF @sp = 'ORDENES' BEGIN DECLARE @us NVARCHAR(200), @cx VARCHAR(20); EXEC dbo.sp_vx_actor_verificar_v2 @id, NULL, 'ORDENES_CARGAR', 'Intervenciones', NULL, NULL, @us OUTPUT, @cx OUTPUT, @pestanas = 'MANTENIMIENTO'; END
  END TRY
  BEGIN CATCH SET @num = ERROR_NUMBER(); END CATCH
  IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
  IF @num <> 50403 BEGIN SET @mal += 1; SELECT 'FALLO' a, CONCAT('escritura no negada: ', @rol, ' ', @sp, ' error=', @num) d; END
  SET @i += 1;
END
SELECT 'RES' a, 'escrituras negadas' b, @m c, @mal d;
GO
