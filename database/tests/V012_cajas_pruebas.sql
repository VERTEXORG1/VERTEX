SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- V012_cajas_pruebas.sql
-- Pruebas de V012 (cajas, nodos, tomas, inversores) y sus procedimientos.
-- Ejecutar SOLO en una base de pruebas (copia restaurada de VERTEX_DEMO), con una cuenta con
-- escritura:  sqlcmd -b -I -f 65001 -d <BASE_DE_PRUEBAS> -i V012_cajas_pruebas.sql
-- Necesita un usuario ADMINISTRADOR y las cajas L6-C09 y L6-C10 apagadas y sin nodo
-- (la semilla solo activa L6-C01..C04). Usa nodos FFFFFFFFFF.. e inversores FFFF-TEST-..
-- y al terminar borra lo que creo (asignaciones, nodos, inversores, Auditoria de la
-- prueba) y deja esas dos cajas apagadas con sus 2 tomas, como estaban.
-- Sale con error (51000) si alguna prueba falla.
-- (Las pruebas "revertir y volver a aplicar" y la idempotencia de la migracion se
-- hacen ejecutando 09_revertir_V012.sql y V012 + procedimientos a mano.)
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

-- Limpieza (se usa al empezar, por si quedaron restos, y al terminar)
CREATE OR ALTER PROCEDURE #limpiar
AS
BEGIN
    ALTER TABLE dbo.AsignacionNodoCaja DISABLE TRIGGER TR_AsigNC_no_borrar;
    ALTER TABLE dbo.TomaInversorHistorial DISABLE TRIGGER TR_TomaInv_no_borrar;
    ALTER TABLE dbo.Inversores DISABLE TRIGGER TR_Inversores_no_borrar;
    ALTER TABLE dbo.Nodos DISABLE TRIGGER TR_Nodos_no_borrar;

    DELETE h FROM dbo.TomaInversorHistorial h JOIN dbo.Inversores i ON i.inversor_id = h.inversor_id WHERE i.serie LIKE 'FFFF-TEST-%';
    DELETE h FROM dbo.TomaInversorHistorial h JOIN dbo.Tomas t ON t.toma_id = h.toma_id JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
        WHERE c.codigo IN ('L6-C09', 'L6-C10');
    DELETE FROM dbo.Inversores WHERE serie LIKE 'FFFF-TEST-%';
    DELETE a FROM dbo.AsignacionNodoCaja a JOIN dbo.Nodos n ON n.nodo_id = a.nodo_id WHERE n.mac LIKE 'FFFFFFFFFF%';
    DELETE a FROM dbo.AsignacionNodoCaja a JOIN dbo.CajasInversores c ON c.caja_id = a.caja_id WHERE c.codigo IN ('L6-C09', 'L6-C10');
    DELETE FROM dbo.Nodos WHERE mac LIKE 'FFFFFFFFFF%';

    ALTER TABLE dbo.AsignacionNodoCaja ENABLE TRIGGER TR_AsigNC_no_borrar;
    ALTER TABLE dbo.TomaInversorHistorial ENABLE TRIGGER TR_TomaInv_no_borrar;
    ALTER TABLE dbo.Inversores ENABLE TRIGGER TR_Inversores_no_borrar;
    ALTER TABLE dbo.Nodos ENABLE TRIGGER TR_Nodos_no_borrar;

    -- Tomas: dejar solo la 1 y la 2, activas
    DELETE p FROM dbo.TomaPresencia p JOIN dbo.Tomas t ON t.toma_id = p.toma_id JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
        WHERE c.codigo IN ('L6-C09', 'L6-C10') AND t.numero > 2;
    DELETE t FROM dbo.Tomas t JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id WHERE c.codigo IN ('L6-C09', 'L6-C10') AND t.numero > 2;
    UPDATE t SET activa = 1 FROM dbo.Tomas t JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id WHERE c.codigo IN ('L6-C09', 'L6-C10');
    UPDATE p SET conectada = 0, origen = 'CONSOLA' FROM dbo.TomaPresencia p JOIN dbo.Tomas t ON t.toma_id = p.toma_id
        JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id WHERE c.codigo IN ('L6-C09', 'L6-C10');
    UPDATE dbo.CajasInversores SET activa = 0, activada_en = NULL, ubicacion = NULL, observaciones = NULL WHERE codigo IN ('L6-C09', 'L6-C10');

    DELETE FROM dbo.Auditoria
    WHERE entidad_id IN ('L6-C09', 'L6-C10') OR entidad_id LIKE 'L6-C09/%' OR entidad_id LIKE 'L6-C10/%'
       OR entidad_id LIKE 'FFFFFFFFFF%' OR entidad_id LIKE 'FFFF-TEST-%';
END
GO

DECLARE @admin UNIQUEIDENTIFIER = (
    SELECT TOP 1 u.usuario_id FROM dbo.Usuarios u
    JOIN dbo.UsuarioRoles ur ON ur.usuario_id = u.usuario_id
    JOIN dbo.Roles r ON r.rol_id = ur.rol_id AND r.codigo = 'ADMINISTRADOR'
    WHERE u.activo = 1 ORDER BY u.username);
DECLARE @intruso UNIQUEIDENTIFIER = NEWID();   -- usuario que no existe
DECLARE @n1 VARCHAR(12) = 'FFFFFFFFFF01', @n2 VARCHAR(12) = 'FFFFFFFFFF02';
DECLARE @i1 VARCHAR(50) = 'FFFF-TEST-0001', @i2 VARCHAR(50) = 'FFFF-TEST-0002';
DECLARE @c9 VARCHAR(8) = 'L6-C09', @c10 VARCHAR(8) = 'L6-C10';
DECLARE @n INT, @n2c INT, @sql NVARCHAR(MAX), @a NVARCHAR(40), @i NVARCHAR(40);

IF @admin IS NULL THROW 51002, N'No hay usuario ADMINISTRADOR para la prueba.', 1;
SET @a = CAST(@admin AS NVARCHAR(40));
SET @i = CAST(@intruso AS NVARCHAR(40));

-- Restos de una corrida interrumpida y comprobacion de partida
EXEC #limpiar;
IF (SELECT COUNT(*) FROM dbo.CajasInversores) <> 60 THROW 51003, N'Se esperaban 60 cajas.', 1;
IF EXISTS (SELECT 1 FROM dbo.CajasInversores WHERE codigo IN (@c9, @c10) AND activa = 1)
    THROW 51004, N'L6-C09 y L6-C10 deben estar apagadas.', 1;

DECLARE @act TABLE (caja VARCHAR(8), activa BIT, cambio BIT, activada_en DATETIME2(3));
DECLARE @des TABLE (caja VARCHAR(8), activa BIT, cambio BIT);
DECLARE @edi TABLE (caja VARCHAR(8), ubicacion NVARCHAR(200), observaciones NVARCHAR(500), cambio BIT);
DECLARE @nod TABLE (mac VARCHAR(12), nombre NVARCHAR(100), fecha_instalacion DATE, intervalo_envio_min INT, dispositivo VARCHAR(50), creado BIT, cambio BIT);
DECLARE @asg TABLE (mac VARCHAR(12), caja VARCHAR(8), desde DATETIME2(3), cambio BIT, trasladado BIT, caja_anterior VARCHAR(8), nodo_reemplazado VARCHAR(12));
DECLARE @ret TABLE (mac VARCHAR(12), caja_anterior VARCHAR(8), hasta DATETIME2(3), cambio BIT);
DECLARE @tom TABLE (caja VARCHAR(8), numero TINYINT, activa BIT, cambio BIT);
DECLARE @inv TABLE (serie VARCHAR(50), modelo NVARCHAR(100), perfil VARCHAR(30), creado BIT, cambio BIT);
DECLARE @ait TABLE (serie VARCHAR(50), caja VARCHAR(8), toma TINYINT, cero VARCHAR(30), desde DATETIME2(3), cambio BIT, trasladado BIT, inversor_reemplazado VARCHAR(50));
DECLARE @arb TABLE (linea TINYINT, posicion TINYINT, caja VARCHAR(8), estado VARCHAR(20), nodo_mac VARCHAR(12), nodo_nombre NVARCHAR(100), toma TINYINT, inversor_serie VARCHAR(50), inversor_modelo NVARCHAR(100), cero VARCHAR(30));
DECLARE @hn TABLE (mac VARCHAR(12), caja VARCHAR(8), desde DATETIME2(3), hasta DATETIME2(3), motivo NVARCHAR(300), usuario NVARCHAR(50));

-- ---------- Siembra de la migracion ----------
INSERT #t SELECT N'migracion: 60 cajas, 6 lineas x 10 posiciones',
    CASE WHEN (SELECT COUNT(DISTINCT linea) FROM dbo.CajasInversores) = 6
          AND (SELECT COUNT(*) FROM dbo.CajasInversores WHERE posicion BETWEEN 1 AND 10) = 60 THEN 1 ELSE 0 END, NULL;
INSERT #t SELECT N'migracion: codigo generado L6-C09 / L6-C10',
    CASE WHEN EXISTS (SELECT 1 FROM dbo.CajasInversores WHERE codigo = 'L6-C09' AND linea = 6 AND posicion = 9)
          AND EXISTS (SELECT 1 FROM dbo.CajasInversores WHERE codigo = 'L6-C10' AND linea = 6 AND posicion = 10) THEN 1 ELSE 0 END, NULL;
INSERT #t SELECT N'migracion: toda caja tiene al menos 2 tomas',
    CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.CajasInversores c WHERE (SELECT COUNT(*) FROM dbo.Tomas t WHERE t.caja_id = c.caja_id) < 2) THEN 1 ELSE 0 END, NULL;
INSERT #t SELECT N'migracion: perfil GA500 con las variables actuales (8)',
    CASE WHEN (SELECT COUNT(*) FROM dbo.PerfilRegistroVariables v JOIN dbo.PerfilesRegistros p ON p.perfil_id = v.perfil_id WHERE p.codigo = 'GA500') = 8 THEN 1 ELSE 0 END, NULL;

-- ---------- Unicidad ----------
SET @sql = N'INSERT INTO dbo.CajasInversores (linea, posicion) VALUES (6, 10);';
EXEC #esperar_error N'unicidad: linea + posicion repetidas fallan (2627)', @sql, 2627;
SET @sql = N'INSERT INTO dbo.Tomas (caja_id, numero) SELECT caja_id, 1 FROM dbo.CajasInversores WHERE codigo = ''L6-C09'';';
EXEC #esperar_error N'unicidad: caja + numero de toma repetidos fallan (2627)', @sql, 2627;
SET @sql = N'INSERT INTO dbo.Nodos (mac, nombre) VALUES (''ZZ'', N''x'');';
EXEC #esperar_error N'nodo: MAC invalida falla (check 547)', @sql, 547;

-- ---------- Nodo ----------
INSERT @nod EXEC dbo.sp_vx_nodo_registrar_editar @admin, 'ff:ff:ff:ff:ff:01', N'  Nodo prueba 1 ', NULL, NULL, NULL, N'Prueba: registrar';
INSERT #t SELECT N'nodo registrar: MAC normalizada, nombre recortado, 5 min y fecha de hoy',
    CASE WHEN EXISTS (SELECT 1 FROM @nod WHERE mac = @n1 AND nombre = N'Nodo prueba 1' AND intervalo_envio_min = 5 AND fecha_instalacion IS NOT NULL AND creado = 1 AND cambio = 1) THEN 1 ELSE 0 END, NULL;
DELETE @nod;
INSERT @nod EXEC dbo.sp_vx_nodo_registrar_editar @admin, @n1, N'Nodo prueba 1', NULL, NULL, NULL, N'Prueba: sin cambios';
INSERT #t SELECT N'nodo editar: sin cambios es idempotente (cambio = 0)', CASE WHEN EXISTS (SELECT 1 FROM @nod WHERE cambio = 0 AND creado = 0) THEN 1 ELSE 0 END, NULL;
DELETE @nod;
INSERT @nod EXEC dbo.sp_vx_nodo_registrar_editar @admin, @n1, N'Nodo prueba 1 bis', NULL, 10, NULL, N'Prueba: editar';
INSERT #t SELECT N'nodo editar: cambia nombre e intervalo', CASE WHEN EXISTS (SELECT 1 FROM @nod WHERE nombre = N'Nodo prueba 1 bis' AND intervalo_envio_min = 10 AND cambio = 1) THEN 1 ELSE 0 END, NULL;
INSERT @nod EXEC dbo.sp_vx_nodo_registrar_editar @admin, @n2, N'Nodo prueba 2', NULL, NULL, NULL, N'Prueba: registrar';
SET @sql = N'EXEC dbo.sp_vx_nodo_registrar_editar ''' + @a + N''', ''FFFFFFFFFF03'', N''x'', NULL, 0, NULL, N''m'';';
EXEC #esperar_error N'nodo: intervalo 0 falla (50400)', @sql, 50400;
SET @sql = N'EXEC dbo.sp_vx_nodo_registrar_editar ''' + @i + N''', ''FFFFFFFFFF03'', N''x'', NULL, 5, NULL, N''m'';';
EXEC #esperar_error N'nodo: usuario sin permiso falla (50403)', @sql, 50403;
SELECT @n = COUNT(*) FROM dbo.Nodos WHERE mac = 'FFFFFFFFFF03';
INSERT #t SELECT N'nodo: el intento denegado no crea el nodo', CASE WHEN @n = 0 THEN 1 ELSE 0 END, NULL;

-- ---------- Asignar a caja apagada ----------
SET @sql = N'EXEC dbo.sp_vx_nodo_asignar_caja ''' + @a + N''', ''' + @n1 + N''', ''' + @c9 + N''', N''Prueba'';';
EXEC #esperar_error N'asignar: a una caja apagada falla (50400 CAJA_APAGADA)', @sql, 50400, N'CAJA_APAGADA%';

-- ---------- Activar ----------
SET @sql = N'EXEC dbo.sp_vx_caja_activar ''' + @a + N''', ''' + @c9 + N''', NULL;';
EXEC #esperar_error N'activar: sin motivo falla (50400)', @sql, 50400;
SET @sql = N'EXEC dbo.sp_vx_caja_activar ''' + @i + N''', ''' + @c9 + N''', N''Prueba'';';
EXEC #esperar_error N'activar: usuario sin permiso falla (50403)', @sql, 50403;
SELECT @n = COUNT(*) FROM dbo.CajasInversores WHERE codigo = @c9 AND activa = 1;
INSERT #t SELECT N'activar: el intento denegado no enciende la caja', CASE WHEN @n = 0 THEN 1 ELSE 0 END, NULL;
SET @sql = N'EXEC dbo.sp_vx_caja_activar ''' + @a + N''', ''L9-C99'', N''Prueba'';';
EXEC #esperar_error N'activar: caja inexistente falla (50404)', @sql, 50404;
INSERT @act EXEC dbo.sp_vx_caja_activar @admin, @c9, N'Prueba: activar';
INSERT #t SELECT N'activar: enciende la caja (cambio = 1)', CASE WHEN EXISTS (SELECT 1 FROM @act WHERE activa = 1 AND cambio = 1 AND activada_en IS NOT NULL) THEN 1 ELSE 0 END, NULL;
DELETE @act;
INSERT @act EXEC dbo.sp_vx_caja_activar @admin, @c9, N'Prueba: repetir';
SELECT @n = COUNT(*) FROM dbo.Auditoria WHERE accion = 'CAJA_ACTIVAR' AND entidad_id = @c9 AND resultado = 'EXITO';
INSERT #t SELECT N'activar: idempotente (cambio = 0, una sola fila de Auditoria)', CASE WHEN EXISTS (SELECT 1 FROM @act WHERE cambio = 0) AND @n = 1 THEN 1 ELSE 0 END, CONCAT(N'filas: ', @n);

-- ---------- Editar ----------
INSERT @edi EXEC dbo.sp_vx_caja_editar @admin, @c9, N'  Pasillo 3, tablero norte ', N'Observacion de prueba', N'Prueba: editar';
INSERT #t SELECT N'caja editar: guarda ubicacion y observaciones', CASE WHEN EXISTS (SELECT 1 FROM @edi WHERE ubicacion = N'Pasillo 3, tablero norte' AND cambio = 1)
    AND EXISTS (SELECT 1 FROM dbo.CajasInversores WHERE codigo = @c9 AND observaciones = N'Observacion de prueba') THEN 1 ELSE 0 END, NULL;
DELETE @edi;
INSERT @edi EXEC dbo.sp_vx_caja_editar @admin, @c9, N'Pasillo 3, tablero norte', N'Observacion de prueba', N'Prueba: igual';
INSERT #t SELECT N'caja editar: sin cambios es idempotente', CASE WHEN EXISTS (SELECT 1 FROM @edi WHERE cambio = 0) THEN 1 ELSE 0 END, NULL;

-- ---------- Asignar nodo a caja activa ----------
INSERT @asg EXEC dbo.sp_vx_nodo_asignar_caja @admin, @n1, @c9, N'Prueba: asignar';
INSERT #t SELECT N'asignar: nodo a caja activa (cambio = 1)', CASE WHEN EXISTS (SELECT 1 FROM @asg WHERE cambio = 1 AND trasladado = 0 AND caja = @c9) THEN 1 ELSE 0 END, NULL;
DELETE @asg;
INSERT @asg EXEC dbo.sp_vx_nodo_asignar_caja @admin, @n1, @c9, N'Prueba: repetir';
SELECT @n = COUNT(*) FROM dbo.AsignacionNodoCaja a JOIN dbo.Nodos nn ON nn.nodo_id = a.nodo_id WHERE nn.mac = @n1 AND a.hasta IS NULL;
INSERT #t SELECT N'asignar: repetir no abre otra (cambio = 0) y queda una sola abierta por nodo',
    CASE WHEN EXISTS (SELECT 1 FROM @asg WHERE cambio = 0) AND @n = 1 THEN 1 ELSE 0 END, CONCAT(N'abiertas: ', @n);
SET @sql = N'INSERT INTO dbo.AsignacionNodoCaja (nodo_id, caja_id, desde, motivo) '
         + N'SELECT n.nodo_id, c.caja_id, SYSUTCDATETIME(), N''x'' FROM dbo.Nodos n, dbo.CajasInversores c WHERE n.mac = ''' + @n1 + N''' AND c.codigo = ''L6-C08'';';
EXEC #esperar_error N'unicidad: un nodo no puede tener dos asignaciones abiertas (2601)', @sql, 2601;
SET @sql = N'INSERT INTO dbo.AsignacionNodoCaja (nodo_id, caja_id, desde, motivo) '
         + N'SELECT n.nodo_id, c.caja_id, SYSUTCDATETIME(), N''x'' FROM dbo.Nodos n, dbo.CajasInversores c WHERE n.mac = ''' + @n2 + N''' AND c.codigo = ''' + @c9 + N''';';
EXEC #esperar_error N'unicidad: una caja no puede tener dos asignaciones abiertas (2601)', @sql, 2601;

-- ---------- No se apaga una caja con nodo ----------
SET @sql = N'EXEC dbo.sp_vx_caja_desactivar ''' + @a + N''', ''' + @c9 + N''', N''Prueba'';';
EXEC #esperar_error N'desactivar: caja con nodo falla (50409 CAJA_CON_NODO)', @sql, 50409, N'CAJA_CON_NODO%';
SELECT @n = COUNT(*) FROM dbo.CajasInversores WHERE codigo = @c9 AND activa = 1;
INSERT #t SELECT N'desactivar: la caja con nodo sigue activa', CASE WHEN @n = 1 THEN 1 ELSE 0 END, NULL;

-- ---------- Estado en el arbol ----------
INSERT @arb EXEC dbo.sp_vx_arbol_obtener 6, 0;
INSERT #t SELECT N'arbol: ACTIVA_CON_NODO con su nodo y APAGADA', CASE
    WHEN EXISTS (SELECT 1 FROM @arb WHERE caja = @c9 AND estado = 'ACTIVA_CON_NODO' AND nodo_mac = @n1)
     AND EXISTS (SELECT 1 FROM @arb WHERE caja = @c10 AND estado = 'APAGADA') THEN 1 ELSE 0 END, NULL;

-- ---------- Traslado ----------
INSERT @act EXEC dbo.sp_vx_caja_activar @admin, @c10, N'Prueba: activar';
SET @sql = N'EXEC dbo.sp_vx_nodo_asignar_caja ''' + @a + N''', ''' + @n1 + N''', ''' + @c10 + N''', N''Prueba traslado'';';
EXEC #esperar_error N'traslado: sin confirmar falla (50409 TRASLADO_REQUIERE_CONFIRMACION)', @sql, 50409, N'TRASLADO_REQUIERE_CONFIRMACION%';
SELECT @n = COUNT(*) FROM dbo.AsignacionNodoCaja a JOIN dbo.CajasInversores c ON c.caja_id = a.caja_id JOIN dbo.Nodos nn ON nn.nodo_id = a.nodo_id
WHERE nn.mac = @n1 AND a.hasta IS NULL AND c.codigo = @c9;
INSERT #t SELECT N'traslado: sin confirmar el nodo sigue en su caja', CASE WHEN @n = 1 THEN 1 ELSE 0 END, NULL;
DELETE @asg;
INSERT @asg EXEC dbo.sp_vx_nodo_asignar_caja @admin, @n1, @c10, N'Prueba traslado', 1;
INSERT #t SELECT N'traslado: confirmado mueve el nodo (trasladado = 1, caja anterior)', CASE WHEN EXISTS (SELECT 1 FROM @asg WHERE cambio = 1 AND trasladado = 1 AND caja_anterior = @c9 AND caja = @c10) THEN 1 ELSE 0 END, NULL;
SELECT @n = COUNT(*) FROM dbo.AsignacionNodoCaja a JOIN dbo.Nodos nn ON nn.nodo_id = a.nodo_id WHERE nn.mac = @n1 AND a.hasta IS NULL;
SELECT @n2c = COUNT(*) FROM dbo.AsignacionNodoCaja a JOIN dbo.Nodos nn ON nn.nodo_id = a.nodo_id WHERE nn.mac = @n1;
INSERT #t SELECT N'traslado: una sola asignacion abierta y 2 en el historial', CASE WHEN @n = 1 AND @n2c = 2 THEN 1 ELSE 0 END, CONCAT(N'abiertas: ', @n, N', total: ', @n2c);
INSERT @hn EXEC dbo.sp_vx_nodo_historial @n1;
INSERT #t SELECT N'historial del nodo: 2 filas, la mas reciente abierta', CASE WHEN (SELECT COUNT(*) FROM @hn) = 2 AND EXISTS (SELECT 1 FROM @hn WHERE caja = @c10 AND hasta IS NULL) THEN 1 ELSE 0 END, NULL;
-- Reemplazo
SET @sql = N'EXEC dbo.sp_vx_nodo_asignar_caja ''' + @a + N''', ''' + @n2 + N''', ''' + @c10 + N''', N''Prueba reemplazo'';';
EXEC #esperar_error N'reemplazo: otro nodo en la caja sin confirmar falla (50409 REEMPLAZO_REQUIERE_CONFIRMACION)', @sql, 50409, N'REEMPLAZO_REQUIERE_CONFIRMACION%';

-- ---------- Retirar ----------
INSERT @ret EXEC dbo.sp_vx_nodo_retirar_caja @admin, @n1, N'Prueba: retirar';
INSERT #t SELECT N'retirar: cierra la asignacion (cambio = 1, caja anterior)', CASE WHEN EXISTS (SELECT 1 FROM @ret WHERE cambio = 1 AND caja_anterior = @c10) THEN 1 ELSE 0 END, NULL;
DELETE @ret;
INSERT @ret EXEC dbo.sp_vx_nodo_retirar_caja @admin, @n1, N'Prueba: retirar otra vez';
INSERT #t SELECT N'retirar: idempotente (cambio = 0)', CASE WHEN EXISTS (SELECT 1 FROM @ret WHERE cambio = 0) THEN 1 ELSE 0 END, NULL;
DELETE @arb;
INSERT @arb EXEC dbo.sp_vx_arbol_obtener 6, 0;
INSERT #t SELECT N'arbol: ACTIVA_SIN_NODO tras retirar el nodo', CASE WHEN EXISTS (SELECT 1 FROM @arb WHERE caja = @c10 AND estado = 'ACTIVA_SIN_NODO') THEN 1 ELSE 0 END, NULL;
-- Reemplazo confirmado: n1 en C10, luego n2 con confirmacion
DELETE @asg;
INSERT @asg EXEC dbo.sp_vx_nodo_asignar_caja @admin, @n1, @c10, N'Prueba: volver a asignar';
DELETE @asg;
INSERT @asg EXEC dbo.sp_vx_nodo_asignar_caja @admin, @n2, @c10, N'Prueba reemplazo', 1;
SELECT @n = COUNT(*) FROM dbo.AsignacionNodoCaja a JOIN dbo.CajasInversores c ON c.caja_id = a.caja_id WHERE c.codigo = @c10 AND a.hasta IS NULL;
INSERT #t SELECT N'reemplazo: confirmado deja un solo nodo abierto en la caja',
    CASE WHEN EXISTS (SELECT 1 FROM @asg WHERE nodo_reemplazado = @n1 AND cambio = 1) AND @n = 1 THEN 1 ELSE 0 END, CONCAT(N'abiertas: ', @n);
EXEC dbo.sp_vx_nodo_retirar_caja @admin, @n2, N'Prueba: retirar';

-- ---------- Tomas ----------
INSERT @tom EXEC dbo.sp_vx_toma_configurar @admin, @c9, 'AGREGAR', NULL, N'Prueba: agregar toma';
INSERT #t SELECT N'toma agregar: sin numero usa la primera libre (3)', CASE WHEN EXISTS (SELECT 1 FROM @tom WHERE numero = 3 AND activa = 1 AND cambio = 1) THEN 1 ELSE 0 END, NULL;
DELETE @tom;
INSERT @tom EXEC dbo.sp_vx_toma_configurar @admin, @c9, 'AGREGAR', 3, N'Prueba: repetir';
INSERT #t SELECT N'toma agregar: una toma ya activa es idempotente (cambio = 0)', CASE WHEN EXISTS (SELECT 1 FROM @tom WHERE cambio = 0) THEN 1 ELSE 0 END, NULL;
DELETE @tom;
INSERT @tom EXEC dbo.sp_vx_toma_configurar @admin, @c9, 'QUITAR', 3, N'Prueba: quitar toma';
INSERT #t SELECT N'toma quitar: queda activa = 0 (no se borra)', CASE WHEN EXISTS (SELECT 1 FROM @tom WHERE activa = 0 AND cambio = 1)
    AND EXISTS (SELECT 1 FROM dbo.Tomas t JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id WHERE c.codigo = @c9 AND t.numero = 3 AND t.activa = 0) THEN 1 ELSE 0 END, NULL;
SET @sql = N'EXEC dbo.sp_vx_toma_configurar ''' + @a + N''', ''' + @c9 + N''', ''QUITAR'', 7, N''Prueba'';';
EXEC #esperar_error N'toma quitar: toma inexistente falla (50404)', @sql, 50404;
SET @sql = N'EXEC dbo.sp_vx_toma_configurar ''' + @a + N''', ''' + @c9 + N''', ''QUITAR'', 1, NULL;';
EXEC #esperar_error N'toma: sin motivo falla (50400)', @sql, 50400;
SET @sql = N'EXEC dbo.sp_vx_toma_configurar ''' + @i + N''', ''' + @c9 + N''', ''AGREGAR'', NULL, N''Prueba'';';
EXEC #esperar_error N'toma: usuario sin permiso falla (50403)', @sql, 50403;

-- ---------- Inversores ----------
INSERT @inv EXEC dbo.sp_vx_inversor_registrar @admin, N'GA500', 'ffff-test-0001', NULL, N'Prueba: inversor 1';
INSERT #t SELECT N'inversor registrar: serie en mayusculas y perfil GA500 por el modelo', CASE WHEN EXISTS (SELECT 1 FROM @inv WHERE serie = @i1 AND perfil = 'GA500' AND creado = 1) THEN 1 ELSE 0 END, NULL;
DELETE @inv;
INSERT @inv EXEC dbo.sp_vx_inversor_registrar @admin, N'GA500', @i1, NULL, N'Prueba: repetir';
INSERT #t SELECT N'inversor registrar: repetido es idempotente (cambio = 0)', CASE WHEN EXISTS (SELECT 1 FROM @inv WHERE cambio = 0 AND creado = 0) THEN 1 ELSE 0 END, NULL;
INSERT @inv EXEC dbo.sp_vx_inversor_registrar @admin, N'GA500', @i2, 'GA500', N'Prueba: inversor 2';
SET @sql = N'EXEC dbo.sp_vx_inversor_registrar ''' + @a + N''', N''GA500'', ''FFFF-TEST-0003'', ''NOEXISTE'', N''Prueba'';';
EXEC #esperar_error N'inversor registrar: perfil inexistente falla (50404)', @sql, 50404;

DECLARE @cero_ocupado BIT = CASE WHEN EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial h JOIN dbo.EquiposCero e ON e.equipo_id = h.equipo_id WHERE e.codigo = 'CERO-010' AND h.hasta IS NULL) THEN 1 ELSE 0 END;
DECLARE @cero_existe BIT = CASE WHEN EXISTS (SELECT 1 FROM dbo.EquiposCero WHERE codigo = 'CERO-010') THEN 1 ELSE 0 END;

IF @cero_existe = 1 AND @cero_ocupado = 0
BEGIN
    INSERT @ait EXEC dbo.sp_vx_inversor_asignar_toma @admin, @i1, @c9, 1, 'CERO-010', N'Prueba: inversor 1 con CERO';
    INSERT #t SELECT N'inversor asignar: toma 1 con CERO-010', CASE WHEN EXISTS (SELECT 1 FROM @ait WHERE cero = 'CERO-010' AND cambio = 1) THEN 1 ELSE 0 END, NULL;
    SET @sql = N'EXEC dbo.sp_vx_inversor_asignar_toma ''' + @a + N''', ''' + @i2 + N''', ''' + @c9 + N''', 2, ''CERO-010'', N''Prueba'';';
    EXEC #esperar_error N'inversor asignar: CERO en otra toma sin confirmar falla (50409 CERO_EN_OTRA_TOMA)', @sql, 50409, N'CERO_EN_OTRA_TOMA%';
    DELETE @ait;
    INSERT @ait EXEC dbo.sp_vx_inversor_asignar_toma @admin, @i2, @c9, 2, 'CERO-010', N'Prueba: cambio de CERO', 1;
    SELECT @n = COUNT(*) FROM dbo.TomaInversorHistorial h JOIN dbo.EquiposCero e ON e.equipo_id = h.equipo_id WHERE e.codigo = 'CERO-010' AND h.hasta IS NULL;
    INSERT #t SELECT N'inversor asignar: confirmado, el CERO queda en una sola toma vigente', CASE WHEN @n = 1 THEN 1 ELSE 0 END, CONCAT(N'vigentes: ', @n);
    SELECT @n = COUNT(*) FROM dbo.TomaInversorHistorial h JOIN dbo.Inversores iv ON iv.inversor_id = h.inversor_id
    WHERE iv.serie = @i1 AND h.hasta IS NULL AND h.equipo_id IS NULL;
    INSERT #t SELECT N'inversor asignar: el inversor 1 sigue en su toma, sin CERO', CASE WHEN @n = 1 THEN 1 ELSE 0 END, NULL;
END
ELSE IF @cero_existe = 1
BEGIN
    SET @sql = N'EXEC dbo.sp_vx_inversor_asignar_toma ''' + @a + N''', ''' + @i1 + N''', ''' + @c9 + N''', 1, ''CERO-010'', N''Prueba'';';
    EXEC #esperar_error N'inversor asignar: CERO-010 ya en uso falla (50409 CERO_EN_OTRA_TOMA)', @sql, 50409, N'CERO_EN_OTRA_TOMA%';
    INSERT @ait EXEC dbo.sp_vx_inversor_asignar_toma @admin, @i1, @c9, 1, NULL, N'Prueba: inversor 1 sin CERO';
    INSERT @ait EXEC dbo.sp_vx_inversor_asignar_toma @admin, @i2, @c9, 2, NULL, N'Prueba: inversor 2 sin CERO';
END
ELSE
BEGIN
    INSERT @ait EXEC dbo.sp_vx_inversor_asignar_toma @admin, @i1, @c9, 1, NULL, N'Prueba: inversor 1 sin CERO';
    INSERT @ait EXEC dbo.sp_vx_inversor_asignar_toma @admin, @i2, @c9, 2, NULL, N'Prueba: inversor 2 sin CERO';
END
SELECT @n = COUNT(*) FROM dbo.TomaInversorHistorial h JOIN dbo.Tomas t ON t.toma_id = h.toma_id JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
WHERE c.codigo = @c9 AND h.hasta IS NULL;
INSERT #t SELECT N'inversor asignar: los 2 inversores quedan vigentes en las tomas 1 y 2', CASE WHEN @n = 2 THEN 1 ELSE 0 END, CONCAT(N'vigentes: ', @n);

-- Traslado de un inversor a otra toma
SET @sql = N'EXEC dbo.sp_vx_inversor_asignar_toma ''' + @a + N''', ''' + @i1 + N''', ''' + @c10 + N''', 1, NULL, N''Prueba'';';
EXEC #esperar_error N'inversor traslado: sin confirmar falla (50409 TRASLADO_REQUIERE_CONFIRMACION)', @sql, 50409, N'TRASLADO_REQUIERE_CONFIRMACION%';
SET @sql = N'EXEC dbo.sp_vx_inversor_asignar_toma ''' + @a + N''', ''' + @i1 + N''', ''L6-C08'', 1, NULL, N''Prueba'';';
EXEC #esperar_error N'inversor asignar: a caja apagada falla (50400 CAJA_APAGADA)', @sql, 50400, N'CAJA_APAGADA%';
SET @sql = N'EXEC dbo.sp_vx_toma_configurar ''' + @a + N''', ''' + @c9 + N''', ''QUITAR'', 1, N''Prueba'';';
EXEC #esperar_error N'toma quitar: con inversor vigente falla (50409 TOMA_CON_INVERSOR)', @sql, 50409, N'TOMA_CON_INVERSOR%';
SET @sql = N'EXEC dbo.sp_vx_inversor_asignar_toma ''' + @i + N''', ''' + @i1 + N''', ''' + @c9 + N''', 1, NULL, N''Prueba'';';
EXEC #esperar_error N'inversor asignar: usuario sin permiso falla (50403)', @sql, 50403;

-- ---------- Lecturas ----------
DELETE @arb;
INSERT @arb EXEC dbo.sp_vx_arbol_obtener 6, 1;
INSERT #t SELECT N'arbol: con @solo_activas = 1 no aparecen cajas apagadas', CASE WHEN NOT EXISTS (SELECT 1 FROM @arb WHERE estado = 'APAGADA') AND EXISTS (SELECT 1 FROM @arb WHERE caja = @c9 AND toma = 1 AND inversor_serie = @i1) THEN 1 ELSE 0 END, NULL;
SET @sql = N'EXEC dbo.sp_vx_caja_detalle_obtener ''L9-C99'';';
EXEC #esperar_error N'detalle: caja inexistente falla (50404)', @sql, 50404;
SET @sql = N'EXEC dbo.sp_vx_nodo_historial ''FFFFFFFFFF99'';';
EXEC #esperar_error N'historial del nodo: nodo inexistente falla (50404)', @sql, 50404;
SET @sql = N'DECLARE @x TABLE (v INT); EXEC dbo.sp_vx_caja_detalle_obtener ''L6-C09'' ; EXEC dbo.sp_vx_distribucion_obtener 6;';
EXEC sys.sp_executesql @sql;
INSERT #t VALUES (N'lecturas: caja_detalle y distribucion se ejecutan sin error', 1, NULL);

-- ---------- Auditoria ----------
SELECT @n = COUNT(*) FROM dbo.Auditoria WHERE resultado = 'EXITO' AND valor_nuevo IS NOT NULL AND detalle IS NOT NULL AND username IS NOT NULL
    AND accion IN ('CAJA_ACTIVAR', 'CAJA_EDITAR', 'NODO_REGISTRAR', 'NODO_EDITAR', 'NODO_ASIGNAR_CAJA', 'NODO_RETIRAR_CAJA', 'TOMA_AGREGAR', 'TOMA_QUITAR', 'INVERSOR_REGISTRAR', 'INVERSOR_ASIGNAR_TOMA')
    AND (entidad_id IN (@c9, @c10, @n1, @n2, @i1, @i2) OR entidad_id LIKE 'L6-C09/%');
INSERT #t SELECT N'auditoria: las escrituras exitosas tienen valor_nuevo, motivo y usuario', CASE WHEN @n >= 18 THEN 1 ELSE 0 END, CONCAT(N'filas: ', @n);  -- 18 escrituras con cambio en este ensayo (el reemplazo y el cambio de CERO van en la misma fila)
SELECT @n = COUNT(*) FROM dbo.Auditoria WHERE resultado = 'EXITO' AND valor_anterior IS NOT NULL AND valor_nuevo IS NOT NULL
    AND accion IN ('CAJA_ACTIVAR', 'CAJA_EDITAR', 'NODO_EDITAR', 'NODO_ASIGNAR_CAJA', 'NODO_RETIRAR_CAJA', 'TOMA_AGREGAR', 'TOMA_QUITAR', 'INVERSOR_ASIGNAR_TOMA')
    AND (entidad_id IN (@c9, @c10, @n1, @n2, @i1, @i2) OR entidad_id LIKE 'L6-C09/%');
INSERT #t SELECT N'auditoria: cambios sobre algo existente guardan antes y despues', CASE WHEN @n >= 10 THEN 1 ELSE 0 END, CONCAT(N'filas: ', @n);
SELECT @n = COUNT(*) FROM dbo.Auditoria WHERE accion = 'CAJA_ACTIVAR' AND entidad_id = @c9 AND resultado = 'DENEGADO';
INSERT #t SELECT N'auditoria: el intento sin permiso queda como DENEGADO', CASE WHEN @n = 1 THEN 1 ELSE 0 END, CONCAT(N'filas: ', @n);

-- ---------- Apagar al final ----------
EXEC dbo.sp_vx_nodo_retirar_caja @admin, @n1, N'Prueba: fin';
-- (los inversores siguen en las tomas de L6-C09; apagar no lo impide)
INSERT @des EXEC dbo.sp_vx_caja_desactivar @admin, @c10, N'Prueba: apagar';
INSERT #t SELECT N'desactivar: sin nodo se apaga (cambio = 1)', CASE WHEN EXISTS (SELECT 1 FROM @des WHERE activa = 0 AND cambio = 1) THEN 1 ELSE 0 END, NULL;
DELETE @des;
INSERT @des EXEC dbo.sp_vx_caja_desactivar @admin, @c10, N'Prueba: repetir';
INSERT #t SELECT N'desactivar: idempotente (cambio = 0)', CASE WHEN EXISTS (SELECT 1 FROM @des WHERE cambio = 0) THEN 1 ELSE 0 END, NULL;

-- ---------- Limpieza ----------
EXEC #limpiar;
SELECT @n = COUNT(*) FROM dbo.Nodos WHERE mac LIKE 'FFFFFFFFFF%';
SELECT @n2c = COUNT(*) FROM dbo.Inversores WHERE serie LIKE 'FFFF-TEST-%';
INSERT #t SELECT N'limpieza: no quedan nodos ni inversores de prueba', CASE WHEN @n = 0 AND @n2c = 0 THEN 1 ELSE 0 END, NULL;
SELECT @n = COUNT(*) FROM dbo.CajasInversores c WHERE c.codigo IN (@c9, @c10) AND c.activa = 0
    AND (SELECT COUNT(*) FROM dbo.Tomas t WHERE t.caja_id = c.caja_id AND t.activa = 1) = 2;
INSERT #t SELECT N'limpieza: L6-C09 y L6-C10 apagadas con sus 2 tomas', CASE WHEN @n = 2 THEN 1 ELSE 0 END, NULL;

-- ---------- Resultado ----------
SELECT CASE ok WHEN 1 THEN 'OK   ' ELSE 'FALLA' END AS res, nombre, detalle FROM #t;
SELECT @n = COUNT(*) FROM #t WHERE ok = 0;
SELECT COUNT(*) AS pruebas, SUM(CAST(ok AS INT)) AS ok, @n AS fallas FROM #t;
IF @n > 0 THROW 51000, N'Fallaron pruebas de V012.', 1;
GO
