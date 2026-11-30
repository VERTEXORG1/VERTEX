SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- V011_sondas_pruebas.sql
-- Pruebas de V011 (sondas, asignaciones, OPCION_CAPTURA) y sus procedimientos.
-- Ejecutar SOLO en una base de pruebas (copia restaurada de VERTEX_DEMO), con una cuenta con
-- escritura:  sqlcmd -b -I -f 65001 -d <BASE_DE_PRUEBAS> -i V011_sondas_pruebas.sql
-- Necesita CERO-010 y CERO-011 sin sondas asignadas y un usuario ADMINISTRADOR.
-- Usa sondas con ROM FFFFFFFF........ y al terminar borra lo que creo
-- (sondas, asignaciones, Auditoria de la prueba) y deja OPCION_CAPTURA como estaba.
-- Sale con error (51000) si alguna prueba falla.
-- ============================================================

SET NOCOUNT ON;
GO

IF DB_NAME() IN ('VERTEX_DEMO', 'VERTEX_REAL')
    RAISERROR (N'Estas pruebas no se ejecutan en VERTEX_DEMO ni VERTEX_REAL.', 20, 1) WITH LOG;
GO

CREATE TABLE #t (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
GO

-- Ejecuta @sql y comprueba que falle con el error @num (y, si se da, que el mensaje cumpla @like)
CREATE OR ALTER PROCEDURE #esperar_error @nombre NVARCHAR(200), @sql NVARCHAR(MAX), @num INT, @like NVARCHAR(200) = NULL
AS
BEGIN
    DECLARE @ok BIT = 0, @detalle NVARCHAR(500) = N'no fallo';
    BEGIN TRY
        EXEC sys.sp_executesql @sql;
    END TRY
    BEGIN CATCH
        SET @detalle = CONCAT(N'error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE());
        IF ERROR_NUMBER() = @num AND (@like IS NULL OR ERROR_MESSAGE() COLLATE Latin1_General_CI_AS LIKE @like COLLATE Latin1_General_CI_AS) SET @ok = 1;
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;   -- los procedimientos usan XACT_ABORT: la transaccion queda condenada
    END CATCH
    INSERT #t VALUES (@nombre, @ok, CASE WHEN @ok = 1 THEN NULL ELSE @detalle END);
END
GO

DECLARE @inicio DATETIME2(3) = SYSUTCDATETIME();
DECLARE @admin UNIQUEIDENTIFIER = (
    SELECT TOP 1 u.usuario_id FROM dbo.Usuarios u
    JOIN dbo.UsuarioRoles ur ON ur.usuario_id = u.usuario_id
    JOIN dbo.Roles r ON r.rol_id = ur.rol_id AND r.codigo = 'ADMINISTRADOR'
    WHERE u.activo = 1 ORDER BY u.username);
DECLARE @intruso UNIQUEIDENTIFIER = NEWID();   -- usuario que no existe
DECLARE @s1 VARCHAR(16) = 'FFFFFFFF00000001', @s2 VARCHAR(16) = 'FFFFFFFF00000002', @s3 VARCHAR(16) = 'FFFFFFFF00000003';
DECLARE @opcion_ini VARCHAR(1), @opcion_ini_en DATETIME2(3), @opcion_ini_por UNIQUEIDENTIFIER;
DECLARE @n INT, @n2 INT, @c1 VARCHAR(30), @sql NVARCHAR(MAX);
DECLARE @a NVARCHAR(40), @i NVARCHAR(40);

IF @admin IS NULL THROW 51002, N'No hay usuario ADMINISTRADOR para la prueba.', 1;
SET @a = CAST(@admin AS NVARCHAR(40));
SET @i = CAST(@intruso AS NVARCHAR(40));
IF EXISTS (SELECT 1 FROM dbo.AsignacionSondaCero WHERE hasta IS NULL)
    THROW 51003, N'Hay asignaciones abiertas: las pruebas necesitan CERO-010 y CERO-011 libres.', 1;
SELECT @opcion_ini = valor, @opcion_ini_en = actualizado_en, @opcion_ini_por = actualizado_por
FROM dbo.ConfiguracionSistema WHERE clave = 'OPCION_CAPTURA';
IF @opcion_ini IS NULL THROW 51004, N'Falta OPCION_CAPTURA: aplique V011.', 1;

-- Restos de una corrida anterior interrumpida
ALTER TABLE dbo.AsignacionSondaCero DISABLE TRIGGER TR_AsigSC_no_borrar;
ALTER TABLE dbo.Sondas DISABLE TRIGGER TR_Sondas_no_borrar;
DELETE a FROM dbo.AsignacionSondaCero a JOIN dbo.Sondas s ON s.sonda_id = a.sonda_id WHERE s.rom LIKE 'FFFFFFFF%';
DELETE FROM dbo.Sondas WHERE rom LIKE 'FFFFFFFF%';
ALTER TABLE dbo.AsignacionSondaCero ENABLE TRIGGER TR_AsigSC_no_borrar;
ALTER TABLE dbo.Sondas ENABLE TRIGGER TR_Sondas_no_borrar;
DELETE FROM dbo.Auditoria WHERE entidad_id LIKE 'FFFFFFFF%' OR (accion = 'OPCION_CAPTURA_CAMBIAR' AND detalle LIKE N'Prueba:%');

DECLARE @reg TABLE (sonda_id UNIQUEIDENTIFIER, rom VARCHAR(16), alias NVARCHAR(100), estado VARCHAR(10));
DECLARE @asg TABLE (rom VARCHAR(16), cero VARCHAR(30), desde DATETIME2(3), cambio BIT, trasladada BIT, cero_anterior VARCHAR(30), sonda_reemplazada VARCHAR(16));
DECLARE @des TABLE (rom VARCHAR(16), cambio BIT, cero_anterior VARCHAR(30));
DECLARE @opc TABLE (opcion VARCHAR(1), desde DATETIME2(3), cambio BIT);
DECLARE @h TABLE (rom VARCHAR(16), cero VARCHAR(30), desde DATETIME2(3), hasta DATETIME2(3), motivo NVARCHAR(300), usuario NVARCHAR(50));
DECLARE @l TABLE (rom VARCHAR(16), alias NVARCHAR(100), estado VARCHAR(10), cero VARCHAR(30), desde DATETIME2(3));
DECLARE @o TABLE (opcion VARCHAR(1), desde DATETIME2(3));

-- ---------- Registrar ----------
INSERT @reg EXEC dbo.sp_vx_sonda_registrar @admin, 'ffffffff00000001', N'  Sonda prueba 1 ';
INSERT #t SELECT N'registrar: ROM en mayusculas y alias recortado',
    CASE WHEN EXISTS (SELECT 1 FROM @reg WHERE rom = @s1 AND alias = N'Sonda prueba 1' AND estado = 'activa') THEN 1 ELSE 0 END, NULL;
INSERT @reg EXEC dbo.sp_vx_sonda_registrar @admin, @s2, NULL;
INSERT @reg EXEC dbo.sp_vx_sonda_registrar @admin, @s3, N'Sonda prueba 3';

SET @sql = N'EXEC dbo.sp_vx_sonda_registrar ''' + @a + N''', ''' + @s1 + N''';';
EXEC #esperar_error N'registrar: ROM repetido falla (50409)', @sql, 50409;
SET @sql = N'EXEC dbo.sp_vx_sonda_registrar ''' + @a + N''', ''XYZ'';';
EXEC #esperar_error N'registrar: ROM invalido falla (50400)', @sql, 50400;
SET @sql = N'EXEC dbo.sp_vx_sonda_registrar ''' + @i + N''', ''FFFFFFFF000000AA'';';
EXEC #esperar_error N'registrar: usuario sin permiso falla (50403)', @sql, 50403;
SELECT @n = COUNT(*) FROM dbo.Auditoria WHERE accion = 'SONDA_REGISTRAR' AND entidad_id = 'FFFFFFFF000000AA' AND resultado = 'DENEGADO';
INSERT #t SELECT N'auditoria: el intento sin permiso queda como DENEGADO', CASE WHEN @n = 1 THEN 1 ELSE 0 END, CONCAT(N'filas: ', @n);
SELECT @n = COUNT(*) FROM dbo.Sondas WHERE rom = 'FFFFFFFF000000AA';
INSERT #t SELECT N'registrar: el intento denegado no crea la sonda', CASE WHEN @n = 0 THEN 1 ELSE 0 END, NULL;

-- ---------- Asignar ----------
SET @sql = N'EXEC dbo.sp_vx_sonda_asignar ''' + @a + N''', ''' + @s1 + N''', ''CERO-010'', NULL;';
EXEC #esperar_error N'asignar: sin motivo falla (50400)', @sql, 50400;
SET @sql = N'EXEC dbo.sp_vx_sonda_asignar ''' + @a + N''', ''' + @s1 + N''', ''CERO-010'', N''   '';';
EXEC #esperar_error N'asignar: motivo en blanco falla (50400)', @sql, 50400;
SET @sql = N'EXEC dbo.sp_vx_sonda_asignar ''' + @a + N''', ''' + @s1 + N''', ''CERO-999'', N''x'';';
EXEC #esperar_error N'asignar: CERO inexistente falla (50404)', @sql, 50404;
SET @sql = N'EXEC dbo.sp_vx_sonda_asignar ''' + @i + N''', ''' + @s1 + N''', ''CERO-010'', N''x'';';
EXEC #esperar_error N'asignar: usuario sin permiso falla (50403)', @sql, 50403;

INSERT @asg EXEC dbo.sp_vx_sonda_asignar @admin, @s1, 'CERO-010', N'Instalacion inicial';
INSERT #t SELECT N'asignar: primera asignacion (cambio=1, sin traslado)',
    CASE WHEN EXISTS (SELECT 1 FROM @asg WHERE cero = 'CERO-010' AND cambio = 1 AND trasladada = 0) THEN 1 ELSE 0 END, NULL;

DELETE @asg;
INSERT @asg EXEC dbo.sp_vx_sonda_asignar @admin, @s1, 'CERO-010', N'Repetida';
SELECT @n = COUNT(*) FROM dbo.AsignacionSondaCero a JOIN dbo.Sondas s ON s.sonda_id = a.sonda_id WHERE s.rom = @s1;
INSERT #t SELECT N'asignar: idempotente (cambio=0, sigue 1 fila)',
    CASE WHEN EXISTS (SELECT 1 FROM @asg WHERE cambio = 0) AND @n = 1 THEN 1 ELSE 0 END, NULL;

-- Traslado sin confirmar
SET @sql = N'EXEC dbo.sp_vx_sonda_asignar ''' + @a + N''', ''' + @s1 + N''', ''CERO-011'', N''Mover'';';
EXEC #esperar_error N'asignar: traslado sin confirmar falla (50409 TRASLADO_REQUIERE_CONFIRMACION)', @sql, 50409, N'TRASLADO_REQUIERE_CONFIRMACION%';
SELECT @c1 = e.codigo FROM dbo.AsignacionSondaCero a JOIN dbo.Sondas s ON s.sonda_id = a.sonda_id
    JOIN dbo.EquiposCero e ON e.equipo_id = a.equipo_id WHERE s.rom = @s1 AND a.hasta IS NULL;
INSERT #t SELECT N'asignar: el traslado rechazado no cambia nada', CASE WHEN @c1 = 'CERO-010' THEN 1 ELSE 0 END, @c1;

-- Traslado confirmado
DELETE @asg;
INSERT @asg EXEC dbo.sp_vx_sonda_asignar @admin, @s1, 'CERO-011', N'Mover al CERO-011', 1;
INSERT #t SELECT N'asignar: traslado confirmado (trasladada=1, cero_anterior=CERO-010)',
    CASE WHEN EXISTS (SELECT 1 FROM @asg WHERE cero = 'CERO-011' AND trasladada = 1 AND cero_anterior = 'CERO-010') THEN 1 ELSE 0 END, NULL;
SELECT @n = COUNT(*) FROM dbo.AsignacionSondaCero a JOIN dbo.Sondas s ON s.sonda_id = a.sonda_id WHERE s.rom = @s1;
SELECT @n2 = COUNT(*) FROM dbo.AsignacionSondaCero a JOIN dbo.Sondas s ON s.sonda_id = a.sonda_id WHERE s.rom = @s1 AND a.hasta IS NULL;
INSERT #t SELECT N'asignar: tras el traslado hay 2 filas y 1 abierta', CASE WHEN @n = 2 AND @n2 = 1 THEN 1 ELSE 0 END, CONCAT(@n, N' filas, ', @n2, N' abiertas');

-- Reemplazo: otra sonda al CERO que ya tiene sonda (no hace falta confirmar)
DELETE @asg;
INSERT @asg EXEC dbo.sp_vx_sonda_asignar @admin, @s2, 'CERO-011', N'Sonda anterior danada';
INSERT #t SELECT N'asignar: reemplazo de la sonda del CERO (sonda_reemplazada)',
    CASE WHEN EXISTS (SELECT 1 FROM @asg WHERE cambio = 1 AND trasladada = 0 AND sonda_reemplazada = @s1) THEN 1 ELSE 0 END, NULL;
SELECT @n = COUNT(*) FROM dbo.AsignacionSondaCero a JOIN dbo.Sondas s ON s.sonda_id = a.sonda_id WHERE s.rom = @s1 AND a.hasta IS NULL;
INSERT #t SELECT N'asignar: la sonda reemplazada queda sin asignacion abierta', CASE WHEN @n = 0 THEN 1 ELSE 0 END, NULL;

-- Vigencias sin traslape (por sonda y por CERO); la prueba solo mira filas de las sondas de prueba
SELECT @n = COUNT(*) FROM dbo.AsignacionSondaCero a
JOIN dbo.AsignacionSondaCero b ON a.asignacion_id < b.asignacion_id AND (a.sonda_id = b.sonda_id OR a.equipo_id = b.equipo_id)
JOIN dbo.Sondas s ON s.sonda_id = a.sonda_id AND s.rom LIKE 'FFFFFFFF%'
WHERE a.desde < ISNULL(b.hasta, '9999-12-31') AND b.desde < ISNULL(a.hasta, '9999-12-31');
INSERT #t SELECT N'vigencias: ninguna se traslapa (por sonda ni por CERO)', CASE WHEN @n = 0 THEN 1 ELSE 0 END, CONCAT(@n, N' pares traslapados');
SELECT @n = COUNT(*) FROM dbo.AsignacionSondaCero WHERE hasta IS NOT NULL AND hasta < desde;
INSERT #t SELECT N'vigencias: hasta nunca es anterior a desde', CASE WHEN @n = 0 THEN 1 ELSE 0 END, NULL;

-- Indices unicos filtrados: un segundo registro abierto se rechaza
SET @sql = N'INSERT dbo.AsignacionSondaCero (sonda_id, equipo_id, desde, motivo) '
         + N'SELECT s.sonda_id, e.equipo_id, SYSUTCDATETIME(), N''x'' FROM dbo.Sondas s, dbo.EquiposCero e WHERE s.rom = ''' + @s2 + N''' AND e.codigo = ''CERO-010'';';
EXEC #esperar_error N'indice: una sonda no puede tener dos asignaciones abiertas', @sql, 2601;
SET @sql = N'INSERT dbo.AsignacionSondaCero (sonda_id, equipo_id, desde, motivo) '
         + N'SELECT s.sonda_id, e.equipo_id, SYSUTCDATETIME(), N''x'' FROM dbo.Sondas s, dbo.EquiposCero e WHERE s.rom = ''' + @s3 + N''' AND e.codigo = ''CERO-011'';';
EXEC #esperar_error N'indice: un CERO no puede tener dos sondas abiertas', @sql, 2601;

-- ---------- Desasignar ----------
SET @sql = N'EXEC dbo.sp_vx_sonda_desasignar ''' + @a + N''', ''' + @s2 + N''', NULL;';
EXEC #esperar_error N'desasignar: sin motivo falla (50400)', @sql, 50400;
INSERT @des EXEC dbo.sp_vx_sonda_desasignar @admin, @s2, N'Se retira para revision';
INSERT #t SELECT N'desasignar: cierra la asignacion (cambio=1, cero_anterior=CERO-011)',
    CASE WHEN EXISTS (SELECT 1 FROM @des WHERE cambio = 1 AND cero_anterior = 'CERO-011') THEN 1 ELSE 0 END, NULL;
DELETE @des;
INSERT @des EXEC dbo.sp_vx_sonda_desasignar @admin, @s2, N'Repetida';
INSERT #t SELECT N'desasignar: idempotente (cambio=0)', CASE WHEN EXISTS (SELECT 1 FROM @des WHERE cambio = 0) THEN 1 ELSE 0 END, NULL;
SELECT @n = COUNT(*) FROM dbo.Sondas WHERE rom = @s2 AND estado = 'activa';
INSERT #t SELECT N'desasignar: la sonda sigue activa', CASE WHEN @n = 1 THEN 1 ELSE 0 END, NULL;

-- ---------- Baja y "nunca se borra" ----------
DELETE @asg;
INSERT @asg EXEC dbo.sp_vx_sonda_asignar @admin, @s3, 'CERO-010', N'Sonda 3 al CERO-010';
SET @sql = N'EXEC dbo.sp_vx_sonda_baja ''' + @a + N''', ''' + @s3 + N''', NULL;';
EXEC #esperar_error N'baja: sin motivo falla (50400)', @sql, 50400;
DELETE @des;
INSERT @des EXEC dbo.sp_vx_sonda_baja @admin, @s3, N'Sonda rota';
INSERT #t SELECT N'baja: cambio=1 y cierra la asignacion (cero_anterior=CERO-010)',
    CASE WHEN EXISTS (SELECT 1 FROM @des WHERE cambio = 1 AND cero_anterior = 'CERO-010') THEN 1 ELSE 0 END, NULL;
SELECT @n = COUNT(*) FROM dbo.Sondas s WHERE s.rom = @s3 AND s.estado = 'baja' AND s.baja_en IS NOT NULL AND s.baja_motivo = N'Sonda rota';
SELECT @n2 = COUNT(*) FROM dbo.AsignacionSondaCero a JOIN dbo.Sondas s ON s.sonda_id = a.sonda_id WHERE s.rom = @s3 AND a.hasta IS NULL;
INSERT #t SELECT N'baja: estado baja con fecha y motivo, sin asignacion abierta', CASE WHEN @n = 1 AND @n2 = 0 THEN 1 ELSE 0 END, NULL;
DELETE @des;
INSERT @des EXEC dbo.sp_vx_sonda_baja @admin, @s3, N'Repetida';
INSERT #t SELECT N'baja: idempotente (cambio=0)', CASE WHEN EXISTS (SELECT 1 FROM @des WHERE cambio = 0) THEN 1 ELSE 0 END, NULL;
SET @sql = N'EXEC dbo.sp_vx_sonda_asignar ''' + @a + N''', ''' + @s3 + N''', ''CERO-010'', N''x'';';
EXEC #esperar_error N'asignar: una sonda de baja no se asigna (50400)', @sql, 50400;

SET @sql = N'DELETE FROM dbo.Sondas WHERE rom = ''' + @s3 + N''';';
EXEC #esperar_error N'la sonda nunca se borra (DELETE rechazado)', @sql, 50400;
SELECT @n = COUNT(*) FROM dbo.Sondas WHERE rom = @s3;
INSERT #t SELECT N'la sonda sigue en la tabla despues del DELETE', CASE WHEN @n = 1 THEN 1 ELSE 0 END, NULL;
SET @sql = N'DELETE FROM dbo.AsignacionSondaCero WHERE sonda_id IN (SELECT sonda_id FROM dbo.Sondas WHERE rom = ''' + @s1 + N''');';
EXEC #esperar_error N'el historial de asignaciones no se borra', @sql, 50400;

-- ---------- Lecturas ----------
INSERT @h EXEC dbo.sp_vx_sonda_historial @s1;
INSERT #t SELECT N'historial: 2 asignaciones, la mas reciente primero (CERO-011 abierta... cerrada por el reemplazo)',
    CASE WHEN (SELECT COUNT(*) FROM @h) = 2 AND (SELECT TOP 1 cero FROM @h) = 'CERO-011'
          AND (SELECT COUNT(*) FROM @h WHERE usuario IS NOT NULL AND motivo IS NOT NULL) = 2 THEN 1 ELSE 0 END, NULL;
SET @sql = N'EXEC dbo.sp_vx_sonda_historial ''FFFFFFFF000000BB'';';
EXEC #esperar_error N'historial: sonda inexistente falla (50404)', @sql, 50404;
INSERT @l EXEC dbo.sp_vx_sondas_listar;
INSERT #t SELECT N'listar: incluye las 3 sondas de prueba (la de baja tambien)',
    CASE WHEN (SELECT COUNT(*) FROM @l WHERE rom LIKE 'FFFFFFFF%') = 3 THEN 1 ELSE 0 END, NULL;
DELETE @l;
INSERT @l EXEC dbo.sp_vx_sondas_listar @incluir_baja = 0;
INSERT #t SELECT N'listar: con incluir_baja=0 oculta la de baja',
    CASE WHEN (SELECT COUNT(*) FROM @l WHERE rom LIKE 'FFFFFFFF%') = 2 AND NOT EXISTS (SELECT 1 FROM @l WHERE estado = 'baja') THEN 1 ELSE 0 END, NULL;

-- ---------- Opcion de captura ----------
SET @sql = N'EXEC dbo.sp_vx_opcion_captura_cambiar ''' + @a + N''', ''B'', NULL;';
EXEC #esperar_error N'opcion: sin motivo falla (50400)', @sql, 50400;
SET @sql = N'EXEC dbo.sp_vx_opcion_captura_cambiar ''' + @a + N''', ''C'', N''x'';';
EXEC #esperar_error N'opcion: valor distinto de A/B falla (50400)', @sql, 50400;
SET @sql = N'EXEC dbo.sp_vx_opcion_captura_cambiar ''' + @i + N''', ''B'', N''x'';';
EXEC #esperar_error N'opcion: usuario sin permiso falla (50403)', @sql, 50403;

INSERT @opc EXEC dbo.sp_vx_opcion_captura_cambiar @admin, 'A', N'Prueba: estado inicial';   -- por si no estaba en A
DELETE @opc;
INSERT @opc EXEC dbo.sp_vx_opcion_captura_cambiar @admin, 'b', N'Prueba: pasar a B';
INSERT #t SELECT N'opcion: cambia A -> B (cambio=1)', CASE WHEN EXISTS (SELECT 1 FROM @opc WHERE opcion = 'B' AND cambio = 1) THEN 1 ELSE 0 END, NULL;
INSERT @o EXEC dbo.sp_vx_opcion_captura_leer;
INSERT #t SELECT N'opcion: leer devuelve B con su fecha', CASE WHEN EXISTS (SELECT 1 FROM @o WHERE opcion = 'B' AND desde >= @inicio) THEN 1 ELSE 0 END, NULL;
SELECT @n = COUNT(*) FROM dbo.Auditoria WHERE accion = 'OPCION_CAPTURA_CAMBIAR' AND resultado = 'EXITO' AND fecha >= @inicio;
DELETE @opc;
INSERT @opc EXEC dbo.sp_vx_opcion_captura_cambiar @admin, 'B', N'Prueba: repetida';
SELECT @n2 = COUNT(*) FROM dbo.Auditoria WHERE accion = 'OPCION_CAPTURA_CAMBIAR' AND resultado = 'EXITO' AND fecha >= @inicio;
INSERT #t SELECT N'opcion: idempotente (cambio=0, no escribe otra fila de Auditoria)',
    CASE WHEN EXISTS (SELECT 1 FROM @opc WHERE cambio = 0) AND @n2 = @n THEN 1 ELSE 0 END, NULL;
DELETE @opc;
INSERT @opc EXEC dbo.sp_vx_opcion_captura_cambiar @admin, 'A', N'Prueba: volver a A';
INSERT #t SELECT N'opcion: vuelve a A (cambio=1)', CASE WHEN EXISTS (SELECT 1 FROM @opc WHERE opcion = 'A' AND cambio = 1) THEN 1 ELSE 0 END, NULL;

-- ---------- Auditoria ----------
SELECT @n = COUNT(*) FROM dbo.Auditoria WHERE accion = 'SONDA_REGISTRAR' AND resultado = 'EXITO' AND entidad_id LIKE 'FFFFFFFF%' AND valor_nuevo IS NOT NULL;
INSERT #t SELECT N'auditoria: 3 registros de sonda con valor_nuevo', CASE WHEN @n = 3 THEN 1 ELSE 0 END, CONCAT(N'filas: ', @n);
SELECT @n = COUNT(*) FROM dbo.Auditoria WHERE accion = 'SONDA_ASIGNAR' AND resultado = 'EXITO' AND entidad_id LIKE 'FFFFFFFF%'
    AND valor_anterior IS NOT NULL AND valor_nuevo IS NOT NULL AND detalle IS NOT NULL AND username IS NOT NULL;
INSERT #t SELECT N'auditoria: 4 asignaciones con antes, despues, motivo y usuario', CASE WHEN @n = 4 THEN 1 ELSE 0 END, CONCAT(N'filas: ', @n);
SELECT @n = COUNT(*) FROM dbo.Auditoria WHERE accion IN ('SONDA_DESASIGNAR', 'SONDA_BAJA') AND resultado = 'EXITO' AND entidad_id LIKE 'FFFFFFFF%'
    AND valor_anterior IS NOT NULL AND valor_nuevo IS NOT NULL;
INSERT #t SELECT N'auditoria: desasignar y baja con antes y despues (2 filas)', CASE WHEN @n = 2 THEN 1 ELSE 0 END, CONCAT(N'filas: ', @n);
SELECT @n = COUNT(*) FROM dbo.Auditoria WHERE accion = 'OPCION_CAPTURA_CAMBIAR' AND resultado = 'EXITO' AND fecha >= @inicio
    AND valor_anterior IS NOT NULL AND valor_nuevo IS NOT NULL AND detalle IS NOT NULL;
INSERT #t SELECT N'auditoria: cambios de opcion con antes, despues y motivo (2 filas)', CASE WHEN @n = 2 THEN 1 ELSE 0 END, CONCAT(N'filas: ', @n);
SELECT @n = COUNT(*) FROM dbo.Auditoria WHERE entidad_id LIKE 'FFFFFFFF%' AND resultado = 'DENEGADO';
INSERT #t SELECT N'auditoria: los intentos sin permiso quedaron DENEGADO', CASE WHEN @n >= 2 THEN 1 ELSE 0 END, CONCAT(N'filas: ', @n);

-- ---------- Limpieza ----------
ALTER TABLE dbo.AsignacionSondaCero DISABLE TRIGGER TR_AsigSC_no_borrar;
ALTER TABLE dbo.Sondas DISABLE TRIGGER TR_Sondas_no_borrar;
DELETE a FROM dbo.AsignacionSondaCero a JOIN dbo.Sondas s ON s.sonda_id = a.sonda_id WHERE s.rom LIKE 'FFFFFFFF%';
DELETE FROM dbo.Sondas WHERE rom LIKE 'FFFFFFFF%';
ALTER TABLE dbo.AsignacionSondaCero ENABLE TRIGGER TR_AsigSC_no_borrar;
ALTER TABLE dbo.Sondas ENABLE TRIGGER TR_Sondas_no_borrar;
DELETE FROM dbo.Auditoria WHERE entidad_id LIKE 'FFFFFFFF%' OR (accion = 'OPCION_CAPTURA_CAMBIAR' AND fecha >= @inicio);
UPDATE dbo.ConfiguracionSistema SET valor = @opcion_ini, actualizado_en = @opcion_ini_en, actualizado_por = @opcion_ini_por
WHERE clave = 'OPCION_CAPTURA';
SELECT @n = COUNT(*) FROM dbo.Sondas WHERE rom LIKE 'FFFFFFFF%';
INSERT #t SELECT N'limpieza: no quedan sondas de prueba', CASE WHEN @n = 0 THEN 1 ELSE 0 END, NULL;

-- ---------- Resultado ----------
SELECT CASE ok WHEN 1 THEN 'OK   ' ELSE 'FALLA' END AS res, nombre, detalle FROM #t;
SELECT @n = COUNT(*) FROM #t WHERE ok = 0;
SELECT COUNT(*) AS pruebas, SUM(CAST(ok AS INT)) AS ok, @n AS fallas FROM #t;
IF @n > 0 THROW 51000, N'Fallaron pruebas de V011.', 1;
GO
