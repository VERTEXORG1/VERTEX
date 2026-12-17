:on error exit
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO
-- ============================================================
-- V088__v2_permisos_por_rol.sql   (esquema v2)
-- Aplicada en VERTEX_V2 local el 16/12/2026. Ejecutar solo en VERTEX_V2 con un login con permisos de administracion (-E):
--   sqlcmd -S localhost -E -C -d VERTEX_V2 -I -f 65001 -i V088__v2_permisos_por_rol.sql
--   (o por scripts/aplicar_V088.sql, que ademas aplica la funcion y los procedimientos)
-- PROPOSITO: los permisos de pestana pasan a vivir POR ROL en v2.Permisos (rol_id + pestana), y el usuario solo guarda excepciones propias.
--   1. Crea el rol GERENTE (nombre «Gerente») si no existe.
--   2. Inserta por rol las 10 pestanas (NO / VER / EDITAR) y el permiso VER_COSTOS (EDITAR = ve pesos, NO = no los ve) segun la matriz acordada:
--        TECNICO_OPERATIVO, TECNICO_OPERATIVO_PASTA : VER DASHBOARD PLANTA EQUIPOS PRODUCCION ENERGIA RED                      · sin pesos
--        TECNICO, TECNICO_MECANICO, TECNICO_ELECTRICO: lo anterior + VER MANTENIMIENTO, EDITAR BANDEJA                            · sin pesos
--        ING_MANTENIMIENTO, ING_MANT_MECANICO, ING_MANT_ELECTRICO, GERENTE: VER todo menos ADMINISTRACION                       · con pesos
--        DIRECTOR_PRODUCCION: VER DASHBOARD PLANTA EQUIPOS ENERGIA RED GRAFICAS BANDEJA, EDITAR PRODUCCION                      · con pesos
--      Lo no listado se guarda como NO (ADMINISTRACION siempre NO: solo el ADMINISTRADOR la ve, nunca por matriz). CONSULTA, AUDITOR y CONTABILIDAD: sin filas.
--   3. SOLO LA PRIMERA VEZ (cuando GERENTE aun no existia): borra las filas de pestana con usuario_id (carga del 10/12/2026, contradicen lo acordado).
--      No toca las de tipo seccion ni accion existentes. El indice unico UX_v2_Permisos_objeto (rol_id, usuario_id, pestana, accion, seccion_id) admite estas filas
--      (una por rol+pestana y una por rol+accion; los NULL cuentan como iguales).
-- Re-ejecutable: solo inserta lo que falte (no pisa lo que Administracion haya cambiado despues) y no vuelve a borrar filas de usuarios.
-- Comprobaciones finales con THROW 50888 (revierte todo): los 10 roles con sus 10 pestanas y su VER_COSTOS; ADMINISTRACION = NO; primera vez: cero filas de pestana por usuario.
-- REVERSA (manual; solo borra lo de esta migracion, las filas de usuario borradas no se restauran):
--   DELETE p FROM v2.Permisos p JOIN v2.Roles r ON r.rol_id = p.rol_id
--    WHERE r.codigo IN ('TECNICO_OPERATIVO','TECNICO_OPERATIVO_PASTA','TECNICO','TECNICO_MECANICO','TECNICO_ELECTRICO','ING_MANTENIMIENTO','ING_MANT_MECANICO','ING_MANT_ELECTRICO','DIRECTOR_PRODUCCION','GERENTE')
--      AND (p.pestana IS NOT NULL OR p.accion = 'VER_COSTOS');   -- (ojo: tambien borra lo que Administracion haya cambiado despues)
--   DELETE FROM v2.Roles WHERE codigo = 'GERENTE';
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'V088: solo se ejecuta en VERTEX_V2.', 16, 1);
    SET NOEXEC ON;
END;
GO

IF OBJECT_ID(N'v2.Permisos') IS NULL OR OBJECT_ID(N'v2.Roles') IS NULL OR OBJECT_ID(N'v2.Catalogos') IS NULL
BEGIN
    RAISERROR(N'V088: faltan v2.Permisos, v2.Roles o v2.Catalogos. No se hace nada.', 16, 1);
    SET NOEXEC ON;
END;
GO

BEGIN TRANSACTION;

DECLARE @primera BIT = CASE WHEN EXISTS (SELECT 1 FROM v2.Roles WHERE codigo = 'GERENTE') THEN 0 ELSE 1 END;

-- 1. Rol GERENTE
IF @primera = 1
    INSERT INTO v2.Roles (rol_id, codigo, nombre, descripcion, activo, creado_en)
    VALUES (NEWID(), 'GERENTE', N'Gerente', N'Ve todo menos Administracion, con pesos (VER_COSTOS)', 1, SYSUTCDATETIME());

-- 2. Matriz por rol
DECLARE @def TABLE (roles VARCHAR(400) NOT NULL, ver VARCHAR(200) NOT NULL, editar VARCHAR(200) NOT NULL, costos BIT NOT NULL);
INSERT INTO @def (roles, ver, editar, costos) VALUES
 ('TECNICO_OPERATIVO,TECNICO_OPERATIVO_PASTA', 'DASHBOARD,PLANTA,EQUIPOS,PRODUCCION,ENERGIA,RED', '', 0),
 ('TECNICO,TECNICO_MECANICO,TECNICO_ELECTRICO', 'DASHBOARD,PLANTA,EQUIPOS,PRODUCCION,ENERGIA,RED,MANTENIMIENTO', 'BANDEJA', 0),
 ('ING_MANTENIMIENTO,ING_MANT_MECANICO,ING_MANT_ELECTRICO,GERENTE', 'DASHBOARD,PLANTA,EQUIPOS,BANDEJA,MANTENIMIENTO,PRODUCCION,ENERGIA,RED,GRAFICAS', '', 1),
 ('DIRECTOR_PRODUCCION', 'DASHBOARD,PLANTA,EQUIPOS,ENERGIA,RED,GRAFICAS,BANDEJA', 'PRODUCCION', 1);

DECLARE @roles TABLE (codigo VARCHAR(50) PRIMARY KEY, ver VARCHAR(200) NOT NULL, editar VARCHAR(200) NOT NULL, costos BIT NOT NULL);
INSERT INTO @roles (codigo, ver, editar, costos)
SELECT LTRIM(RTRIM(s.value)), d.ver, d.editar, d.costos FROM @def d CROSS APPLY STRING_SPLIT(d.roles, ',') s;

IF (SELECT COUNT(*) FROM @roles) <> 10 OR EXISTS (SELECT 1 FROM @roles x WHERE NOT EXISTS (SELECT 1 FROM v2.Roles r WHERE r.codigo = x.codigo))
    THROW 50888, N'V088: falta alguno de los 10 roles de la matriz en v2.Roles.', 1;

DECLARE @pest TABLE (pestana VARCHAR(20) PRIMARY KEY);
INSERT INTO @pest (pestana) VALUES ('DASHBOARD'), ('PLANTA'), ('EQUIPOS'), ('BANDEJA'), ('MANTENIMIENTO'), ('PRODUCCION'), ('ENERGIA'), ('RED'), ('GRAFICAS'), ('ADMINISTRACION');
IF EXISTS (SELECT 1 FROM @pest p WHERE NOT EXISTS (SELECT 1 FROM v2.Catalogos c WHERE c.catalogo = 'PESTANA' AND c.codigo = p.pestana))
    THROW 50888, N'V088: una pestana de la matriz no esta en el catalogo PESTANA.', 1;

INSERT INTO v2.Permisos (rol_id, pestana, nivel, cambiado_por, cambiado_en)
SELECT r.rol_id, p.pestana,
       CASE WHEN p.pestana <> 'ADMINISTRACION' AND p.pestana IN (SELECT LTRIM(RTRIM(value)) FROM STRING_SPLIT(x.editar, ',')) THEN 'EDITAR'
            WHEN p.pestana <> 'ADMINISTRACION' AND p.pestana IN (SELECT LTRIM(RTRIM(value)) FROM STRING_SPLIT(x.ver, ',')) THEN 'VER'
            ELSE 'NO' END,
       NULL, SYSUTCDATETIME()
FROM @roles x
JOIN v2.Roles r ON r.codigo = x.codigo
CROSS JOIN @pest p
WHERE NOT EXISTS (SELECT 1 FROM v2.Permisos q WHERE q.rol_id = r.rol_id AND q.pestana = p.pestana);

INSERT INTO v2.Permisos (rol_id, accion, nivel, cambiado_por, cambiado_en)
SELECT r.rol_id, 'VER_COSTOS', CASE WHEN x.costos = 1 THEN 'EDITAR' ELSE 'NO' END, NULL, SYSUTCDATETIME()
FROM @roles x
JOIN v2.Roles r ON r.codigo = x.codigo
WHERE NOT EXISTS (SELECT 1 FROM v2.Permisos q WHERE q.rol_id = r.rol_id AND q.accion = 'VER_COSTOS');

-- 3. Primera vez: fuera las filas de pestana por usuario (carga del 10/12/2026)
IF @primera = 1
    DELETE FROM v2.Permisos WHERE pestana IS NOT NULL AND usuario_id IS NOT NULL;

-- Comprobaciones
IF (SELECT COUNT(*) FROM v2.Permisos p JOIN v2.Roles r ON r.rol_id = p.rol_id JOIN @roles x ON x.codigo = r.codigo WHERE p.pestana IS NOT NULL) <> 100
    THROW 50888, N'V088: los 10 roles no tienen 10 pestanas cada uno (esperadas 100 filas).', 1;
IF (SELECT COUNT(*) FROM v2.Permisos p JOIN v2.Roles r ON r.rol_id = p.rol_id JOIN @roles x ON x.codigo = r.codigo WHERE p.accion = 'VER_COSTOS') <> 10
    THROW 50888, N'V088: los 10 roles no tienen su fila VER_COSTOS.', 1;
IF EXISTS (SELECT 1 FROM v2.Permisos p JOIN v2.Roles r ON r.rol_id = p.rol_id JOIN @roles x ON x.codigo = r.codigo WHERE p.pestana = 'ADMINISTRACION' AND p.nivel <> 'NO')
    THROW 50888, N'V088: ADMINISTRACION debe quedar en NO para todos los roles.', 1;
IF @primera = 1 AND EXISTS (SELECT 1 FROM v2.Permisos WHERE pestana IS NOT NULL AND usuario_id IS NOT NULL)
    THROW 50888, N'V088: quedaron filas de pestana por usuario.', 1;
IF @primera = 1 AND (SELECT COUNT(*) FROM v2.Permisos WHERE seccion_id IS NOT NULL) <> 3
    THROW 50888, N'V088: las filas de seccion no deben cambiar (eran 3).', 1;

COMMIT TRANSACTION;
GO
SET NOEXEC OFF;
GO
