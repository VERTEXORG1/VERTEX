SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- V033_registro_minado_pruebas.sql
-- Pruebas del registro del minado (V033): indexar (sin duplicar), revisar (error por fila, corregidos), y cada accion
-- (CAMBIAR_FECHA, CANCELAR, ELIMINAR, CORRER). Solo VERTEX_PRUEBA. Todo dentro de BEGIN TRAN ... ROLLBACK (no deja nada).
-- Usa el mes 2027-11 (sin datos reales) con dos periodos de CalendarioLineas solapados (filas falsas, dentro de la transaccion)
-- y una fila falsa de LecturasMedidorEnergia que no existe. Termina con error 51000 si algo falla.
-- Tambien prueba el interruptor MODO_DEMO_SIN_SELLO (dec. 115): encendido deja borrar/actualizar en tablas protegidas
-- (CalendarioLineas, ProduccionLoteFechas); apagado bloquea igual que antes (error 50400).
-- Limite conocido: CORRER solo se prueba en negativo (tabla sin procedimiento normal); los procedimientos normales
-- (sesiones, paros, interrupciones, lotes) ya tienen sus pruebas S2/S3. El camino REVISION_FALLIDA no se fuerza (requiere romper un chequeo).
-- ============================================================
SET NOCOUNT ON;
GO
IF DB_NAME() <> 'VERTEX_PRUEBA'
    RAISERROR (N'Estas pruebas solo se ejecutan en VERTEX_PRUEBA.', 20, 1) WITH LOG;
GO
DECLARE @r TABLE (id INT IDENTITY(1, 1), n NVARCHAR(200), ok BIT, d NVARCHAR(500));
DECLARE @c1 INT, @c2 INT, @ok BIT, @msg NVARCHAR(400), @n INT, @v NVARCHAR(400);
DECLARE @mes CHAR(7) = '2027-11';
-- Linea sin ningun periodo de calendario abierto ni cruzado con 2027-11; si no hay, se crea una de prueba dentro de la transaccion
DECLARE @l UNIQUEIDENTIFIER = (SELECT TOP (1) li.linea_id FROM dbo.Lineas li
    WHERE NOT EXISTS (SELECT 1 FROM dbo.CalendarioLineas c WHERE c.linea_id = li.linea_id
                      AND (c.hasta IS NULL OR c.hasta > '2027-11-01T00:00:00') AND c.desde < '2027-12-02T00:00:00')
    ORDER BY li.numero);
DECLARE @fx BIGINT, @e INT, @cal0 INT, @lf BIGINT;
DECLARE @calA INT, @calB INT, @eA BIGINT, @eB BIGINT, @eF BIGINT, @fF BIGINT, @fA BIGINT;
BEGIN TRY
    BEGIN TRANSACTION;
    IF @l IS NULL
    BEGIN
        SET @l = NEWID();
        INSERT dbo.Lineas (linea_id, area_id, planta_id, codigo, nombre, numero)
        SELECT TOP (1) @l, area_id, planta_id, 'TV33', N'Linea prueba V033', (SELECT MAX(numero) + 1 FROM dbo.Lineas WHERE planta_id = x.planta_id)
        FROM dbo.Lineas x ORDER BY x.numero;
    END
    UPDATE dbo.ConfiguracionSistema SET valor = N'1' WHERE clave = 'MODO_DEMO_SIN_SELLO';
    INSERT @r (n, ok, d) VALUES (N'fn_vx_modo_demo() = 1 con la clave en 1', CASE WHEN dbo.fn_vx_modo_demo() = 1 THEN 1 ELSE 0 END, N'');
    UPDATE dbo.ConfiguracionSistema SET valor = N'0' WHERE clave = 'MODO_DEMO_SIN_SELLO';
    INSERT @r (n, ok, d) VALUES (N'fn_vx_modo_demo() = 0 con la clave en 0', CASE WHEN dbo.fn_vx_modo_demo() = 0 THEN 1 ELSE 0 END, N'');
    UPDATE dbo.ConfiguracionSistema SET valor = N'1' WHERE clave = 'MODO_DEMO_SIN_SELLO';

    -- ---------- Catalogo ----------
    SELECT @n = COUNT(*) FROM dbo.MinadoChequeo WHERE Activo = 1;
    INSERT @r (n, ok, d) VALUES (N'catalogo sembrado con al menos 30 chequeos activos', CASE WHEN @n >= 30 THEN 1 ELSE 0 END, CONCAT(N'activos=', @n));

    -- ---------- Fixture: dos periodos solapados de la misma linea en 2027-11 ----------
    INSERT dbo.CalendarioLineas (linea_id, desde, hasta, estado, motivo, origen)
    VALUES (@l, '2027-11-02T05:00:00', '2027-11-10T05:00:00', 'ACTIVA', N'prueba V033 A', 'MANUAL');
    SET @calA = SCOPE_IDENTITY();
    INSERT dbo.CalendarioLineas (linea_id, desde, hasta, estado, motivo, origen)
    VALUES (@l, '2027-11-08T05:00:00', '2027-11-12T05:00:00', 'APAGADA_PROGRAMA', N'prueba V033 B', 'MANUAL');
    SET @calB = SCOPE_IDENTITY();

    -- ---------- Indexar ----------
    EXEC dbo.sp_vx_minado_indexar @Mes = @mes, @Bloque = N'PRUEBA', @Guion = N'V033_pruebas', @IncluirCaptura = 0, @Silencioso = 1, @CorridaId = @c1 OUTPUT;
    SELECT @n = COUNT(*) FROM dbo.MinadoFila WHERE Tabla = N'CalendarioLineas' AND CorridaId = @c1 AND Clave IN (CONVERT(NVARCHAR(100), @calA), CONVERT(NVARCHAR(100), @calB));
    INSERT @r (n, ok, d) VALUES (N'indexar: las 2 filas de calendario quedan registradas', CASE WHEN @n = 2 THEN 1 ELSE 0 END, CONCAT(N'filas=', @n));
    SELECT @n = COUNT(*) FROM dbo.MinadoCorrida WHERE CorridaId = @c1 AND Estado = 'COMPLETA' AND Mes = @mes AND Fin IS NOT NULL;
    INSERT @r (n, ok, d) VALUES (N'indexar: corrida COMPLETA con fin', CASE WHEN @n = 1 THEN 1 ELSE 0 END, CONCAT(N'corridas=', @n));

    EXEC dbo.sp_vx_minado_indexar @Mes = @mes, @Bloque = N'PRUEBA', @Guion = N'V033_pruebas', @IncluirCaptura = 0, @Silencioso = 1, @CorridaId = @c2 OUTPUT;
    SELECT @n = COUNT(*) FROM dbo.MinadoFila WHERE Tabla = N'CalendarioLineas' AND Clave IN (CONVERT(NVARCHAR(100), @calA), CONVERT(NVARCHAR(100), @calB));
    INSERT @r (n, ok, d) VALUES (N'indexar otra vez no duplica', CASE WHEN @n = 2 AND @c2 <> @c1 THEN 1 ELSE 0 END, CONCAT(N'filas=', @n, N' corridas distintas=', CASE WHEN @c2 <> @c1 THEN 1 ELSE 0 END));
    SELECT @n = COUNT(*) FROM dbo.MinadoFila WHERE CorridaId = @c2;
    INSERT @r (n, ok, d) VALUES (N'la segunda corrida no registra filas nuevas', CASE WHEN @n = 0 THEN 1 ELSE 0 END, CONCAT(N'filas de la 2a corrida=', @n));


    -- Fila falsa: lectura de medidor que no existe (para FILA_ORIGEN_DESAPARECIDA y ELIMINAR)
    INSERT dbo.MinadoFila (CorridaId, Tabla, Clave, NumFila, FechaDato, Estado)
    VALUES (@c1, N'LecturasMedidorEnergia', N'999999|2027-11-01', 1, '2027-11-01T05:00:00', 'OK');
    SET @fF = SCOPE_IDENTITY();

    -- ---------- Revisar ----------
    EXEC dbo.sp_vx_minado_revisar @Mes = @mes, @Silencioso = 1;
    SELECT @n = COUNT(*) FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId
    WHERE e.Codigo = 'CALENDARIO_SOLAPADO' AND e.Estado = 'ABIERTO' AND f.Tabla = N'CalendarioLineas' AND f.Clave IN (CONVERT(NVARCHAR(100), @calA), CONVERT(NVARCHAR(100), @calB));
    INSERT @r (n, ok, d) VALUES (N'revisar: un error por fila solapada (2)', CASE WHEN @n = 2 THEN 1 ELSE 0 END, CONCAT(N'errores=', @n));
    SELECT @n = COUNT(*) FROM dbo.MinadoFila WHERE Tabla = N'CalendarioLineas' AND Estado = 'ERROR' AND CorridaId = @c1;
    INSERT @r (n, ok, d) VALUES (N'revisar: las filas malas quedan en ERROR', CASE WHEN @n = 2 THEN 1 ELSE 0 END, CONCAT(N'filas ERROR=', @n));
    SELECT @eA = e.ErrorId, @fA = e.FilaId FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId
    WHERE e.Codigo = 'CALENDARIO_SOLAPADO' AND f.Clave = CONVERT(NVARCHAR(100), @calA) AND f.Tabla = N'CalendarioLineas';
    SELECT @eB = e.ErrorId FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId
    WHERE e.Codigo = 'CALENDARIO_SOLAPADO' AND f.Clave = CONVERT(NVARCHAR(100), @calB) AND f.Tabla = N'CalendarioLineas';
    SELECT @v = Detalle FROM dbo.MinadoError WHERE ErrorId = @eA;
    INSERT @r (n, ok, d) VALUES (N'el detalle trae los valores concretos', CASE WHEN @v LIKE N'%2027-11-02%' AND @v LIKE N'%2027-11-08%' THEN 1 ELSE 0 END, LEFT(@v, 300));
    SELECT @eF = ErrorId FROM dbo.MinadoError WHERE FilaId = @fF AND Codigo = 'FILA_ORIGEN_DESAPARECIDA' AND Estado = 'ABIERTO';
    INSERT @r (n, ok, d) VALUES (N'revisar: fila falsa marcada FILA_ORIGEN_DESAPARECIDA', CASE WHEN @eF IS NOT NULL THEN 1 ELSE 0 END, CONCAT(N'ErrorId=', ISNULL(CAST(@eF AS VARCHAR(20)), N'-')));

    EXEC dbo.sp_vx_minado_revisar @Mes = @mes, @Silencioso = 1;
    SELECT @n = COUNT(*) FROM dbo.MinadoError WHERE FilaId IN (@fA, @fF) AND Estado = 'ABIERTO';
    INSERT @r (n, ok, d) VALUES (N'revisar otra vez no duplica errores abiertos', CASE WHEN @n = 2 THEN 1 ELSE 0 END, CONCAT(N'abiertos=', @n));

    -- ---------- Acciones: validaciones ----------
    EXEC dbo.sp_vx_minado_accion @ErrorId = -1, @Accion = 'CANCELAR', @Usuario = N'prueba', @Silencioso = 1, @Ok = @ok OUTPUT, @Mensaje = @msg OUTPUT;
    INSERT @r (n, ok, d) VALUES (N'acción sobre un error que no existe: rechazada', CASE WHEN @ok = 0 THEN 1 ELSE 0 END, @msg);
    EXEC dbo.sp_vx_minado_accion @ErrorId = @eA, @Accion = 'BORRARTODO', @Usuario = N'prueba', @Silencioso = 1, @Ok = @ok OUTPUT, @Mensaje = @msg OUTPUT;
    INSERT @r (n, ok, d) VALUES (N'acción no válida: rechazada', CASE WHEN @ok = 0 THEN 1 ELSE 0 END, @msg);
    EXEC dbo.sp_vx_minado_accion @ErrorId = @eA, @Accion = 'CAMBIAR_FECHA', @Columna = N'motivo', @NuevaFecha = '2027-11-08T05:00:00', @Usuario = N'prueba', @Silencioso = 1, @Ok = @ok OUTPUT, @Mensaje = @msg OUTPUT;
    INSERT @r (n, ok, d) VALUES (N'CAMBIAR_FECHA con columna fuera de la lista blanca: rechazada', CASE WHEN @ok = 0 THEN 1 ELSE 0 END, @msg);
    EXEC dbo.sp_vx_minado_accion @ErrorId = @eA, @Accion = 'CAMBIAR_FECHA', @Columna = N'hasta; DROP TABLE dbo.Lineas', @NuevaFecha = '2027-11-08T05:00:00', @Usuario = N'prueba', @Silencioso = 1, @Ok = @ok OUTPUT, @Mensaje = @msg OUTPUT;
    INSERT @r (n, ok, d) VALUES (N'CAMBIAR_FECHA con nombre de columna malicioso: rechazada', CASE WHEN @ok = 0 THEN 1 ELSE 0 END, @msg);
    EXEC dbo.sp_vx_minado_accion @ErrorId = @eA, @Accion = 'CAMBIAR_FECHA', @Columna = N'hasta', @NuevaFecha = '2031-01-01T05:00:00', @Usuario = N'prueba', @Silencioso = 1, @Ok = @ok OUTPUT, @Mensaje = @msg OUTPUT;
    INSERT @r (n, ok, d) VALUES (N'CAMBIAR_FECHA con fecha fuera del rango 2026-2027: rechazada', CASE WHEN @ok = 0 THEN 1 ELSE 0 END, @msg);
    EXEC dbo.sp_vx_minado_accion @ErrorId = @eA, @Accion = 'CAMBIAR_FECHA', @Columna = N'hasta', @NuevaFecha = NULL, @Usuario = N'prueba', @Silencioso = 1, @Ok = @ok OUTPUT, @Mensaje = @msg OUTPUT;
    INSERT @r (n, ok, d) VALUES (N'CAMBIAR_FECHA sin fecha nueva: rechazada', CASE WHEN @ok = 0 THEN 1 ELSE 0 END, @msg);

    -- ---------- CAMBIAR_FECHA: el hasta del periodo A pasa a 08/05 05:00 (ya no se solapa con B) ----------
    EXEC dbo.sp_vx_minado_accion @ErrorId = @eA, @Accion = 'CAMBIAR_FECHA', @Columna = N'hasta', @NuevaFecha = '2027-11-08T05:00:00', @Usuario = N'prueba', @Silencioso = 1, @Ok = @ok OUTPUT, @Mensaje = @msg OUTPUT;
    INSERT @r (n, ok, d) VALUES (N'CAMBIAR_FECHA: ejecutada', CASE WHEN @ok = 1 THEN 1 ELSE 0 END, @msg);
    SELECT @n = COUNT(*) FROM dbo.CalendarioLineas WHERE cal_id = @calA AND hasta = '2027-11-08T05:00:00';
    INSERT @r (n, ok, d) VALUES (N'CAMBIAR_FECHA: la tabla origen cambió', CASE WHEN @n = 1 THEN 1 ELSE 0 END, CONCAT(N'filas=', @n));
    SELECT @n = COUNT(*) FROM dbo.MinadoError WHERE ErrorId = @eA AND Estado = 'CORREGIDO' AND Accion = 'CAMBIAR_FECHA' AND Usuario = N'prueba'
        AND ValorAnterior LIKE N'2027-11-10%' AND ValorNuevo LIKE N'2027-11-08%';
    INSERT @r (n, ok, d) VALUES (N'CAMBIAR_FECHA: error CORREGIDO con valor anterior y nuevo', CASE WHEN @n = 1 THEN 1 ELSE 0 END, CONCAT(N'filas=', @n));
    SELECT @n = COUNT(*) FROM dbo.MinadoError WHERE ErrorId = @eB AND Estado = 'CORREGIDO';
    INSERT @r (n, ok, d) VALUES (N'la nueva revisión corrige también el error del otro periodo', CASE WHEN @n = 1 THEN 1 ELSE 0 END, CONCAT(N'filas=', @n));
    SELECT @n = COUNT(*) FROM dbo.MinadoFila WHERE FilaId = @fA AND Estado = 'CORREGIDA';
    INSERT @r (n, ok, d) VALUES (N'la fila corregida queda CORREGIDA', CASE WHEN @n = 1 THEN 1 ELSE 0 END, CONCAT(N'filas=', @n));
    EXEC dbo.sp_vx_minado_accion @ErrorId = @eA, @Accion = 'CANCELAR', @Usuario = N'prueba', @Silencioso = 1, @Ok = @ok OUTPUT, @Mensaje = @msg OUTPUT;
    INSERT @r (n, ok, d) VALUES (N'un error ya resuelto no se puede resolver de nuevo', CASE WHEN @ok = 0 THEN 1 ELSE 0 END, @msg);

    -- ---------- Se vuelve a solapar: errores nuevos (el CORREGIDO no cuenta) ----------
    UPDATE dbo.CalendarioLineas SET hasta = '2027-11-10T05:00:00' WHERE cal_id = @calA;
    EXEC dbo.sp_vx_minado_revisar @Mes = @mes, @Silencioso = 1;
    SELECT @n = COUNT(*) FROM dbo.MinadoError WHERE Codigo = 'CALENDARIO_SOLAPADO' AND Estado = 'ABIERTO' AND FilaId IN (SELECT FilaId FROM dbo.MinadoFila WHERE Tabla = N'CalendarioLineas' AND CorridaId = @c1);
    INSERT @r (n, ok, d) VALUES (N'revisar: el solape reaparece como errores nuevos (2)', CASE WHEN @n = 2 THEN 1 ELSE 0 END, CONCAT(N'abiertos=', @n));
    SELECT @eA = ErrorId FROM dbo.MinadoError WHERE FilaId = @fA AND Codigo = 'CALENDARIO_SOLAPADO' AND Estado = 'ABIERTO';
    SELECT @eB = e.ErrorId FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId
    WHERE e.Codigo = 'CALENDARIO_SOLAPADO' AND e.Estado = 'ABIERTO' AND f.Clave = CONVERT(NVARCHAR(100), @calB) AND f.Tabla = N'CalendarioLineas';

    -- ---------- CANCELAR ----------
    EXEC dbo.sp_vx_minado_accion @ErrorId = @eA, @Accion = 'CANCELAR', @Usuario = N'prueba', @Silencioso = 1, @Ok = @ok OUTPUT, @Mensaje = @msg OUTPUT;
    INSERT @r (n, ok, d) VALUES (N'CANCELAR: ejecutada', CASE WHEN @ok = 1 THEN 1 ELSE 0 END, @msg);
    SELECT @n = COUNT(*) FROM dbo.MinadoError WHERE ErrorId = @eA AND Estado = 'CANCELADO' AND Accion = 'CANCELAR' AND Usuario = N'prueba' AND Resuelto IS NOT NULL;
    INSERT @r (n, ok, d) VALUES (N'CANCELAR: error CANCELADO con usuario y fecha', CASE WHEN @n = 1 THEN 1 ELSE 0 END, CONCAT(N'filas=', @n));
    SELECT @n = COUNT(*) FROM dbo.MinadoFila WHERE FilaId = @fA AND Estado = 'CANCELADA';
    INSERT @r (n, ok, d) VALUES (N'CANCELAR: la fila sin otros errores pasa a CANCELADA', CASE WHEN @n = 1 THEN 1 ELSE 0 END, CONCAT(N'filas=', @n));
    EXEC dbo.sp_vx_minado_revisar @Mes = @mes, @Silencioso = 1;
    SELECT @n = COUNT(*) FROM dbo.MinadoError WHERE FilaId = @fA AND Estado = 'ABIERTO';
    INSERT @r (n, ok, d) VALUES (N'un error CANCELADO no se reabre', CASE WHEN @n = 0 THEN 1 ELSE 0 END, CONCAT(N'abiertos=', @n));

    -- ---------- CORRER sin procedimiento normal asociado ----------
    EXEC dbo.sp_vx_minado_accion @ErrorId = @eB, @Accion = 'CORRER', @Usuario = N'prueba', @Silencioso = 1, @Ok = @ok OUTPUT, @Mensaje = @msg OUTPUT;
    INSERT @r (n, ok, d) VALUES (N'CORRER en tabla sin procedimiento normal: rechazada con motivo', CASE WHEN @ok = 0 AND @msg LIKE N'%procedimiento%' THEN 1 ELSE 0 END, @msg);

    -- ---------- CAMBIAR_FECHA fuera del mes de la corrida pero dentro del rango 2026-2027 (dec. 113) ----------
    EXEC dbo.sp_vx_minado_accion @ErrorId = @eB, @Accion = 'CAMBIAR_FECHA', @Columna = N'desde', @NuevaFecha = '2027-06-01T05:00:00', @Usuario = N'prueba', @Silencioso = 1, @Ok = @ok OUTPUT, @Mensaje = @msg OUTPUT;
    INSERT @r (n, ok, d) VALUES (N'CAMBIAR_FECHA fuera del mes pero dentro del rango: aceptada', CASE WHEN @ok = 1 THEN 1 ELSE 0 END, @msg);
    SELECT @n = COUNT(*) FROM dbo.CalendarioLineas WHERE cal_id = @calB AND desde = '2027-06-01T05:00:00';
    INSERT @r (n, ok, d) VALUES (N'CAMBIAR_FECHA fuera del mes: la tabla origen cambió', CASE WHEN @n = 1 THEN 1 ELSE 0 END, CONCAT(N'filas=', @n));

    -- ---------- Modo demo APAGADO: todo bloquea como antes ----------
    UPDATE dbo.ConfiguracionSistema SET valor = N'0' WHERE clave = 'MODO_DEMO_SIN_SELLO';
    EXEC dbo.sp_vx_minado_accion @ErrorId = @eB, @Accion = 'ELIMINAR', @Usuario = N'prueba', @Silencioso = 1, @Ok = @ok OUTPUT, @Mensaje = @msg OUTPUT;
    INSERT @r (n, ok, d) VALUES (N'modo demo apagado: ELIMINAR informa del disparador y no borra', CASE WHEN @ok = 0 AND @msg LIKE N'%disparador%' THEN 1 ELSE 0 END, @msg);
    SELECT @n = COUNT(*) FROM dbo.MinadoError WHERE ErrorId = @eB AND Estado = 'ABIERTO';
    INSERT @r (n, ok, d) VALUES (N'modo demo apagado: el error sigue ABIERTO', CASE WHEN @n = 1 THEN 1 ELSE 0 END, CONCAT(N'filas=', @n));
    SET @lf = (SELECT TOP (1) fecha_id FROM dbo.ProduccionLoteFechas ORDER BY fecha_id);

    -- ---------- Modo demo ENCENDIDO: deja pasar ----------
    UPDATE dbo.ConfiguracionSistema SET valor = N'1' WHERE clave = 'MODO_DEMO_SIN_SELLO';
    IF @lf IS NOT NULL
    BEGIN
        SET @e = 0;
        BEGIN TRY UPDATE dbo.ProduccionLoteFechas SET motivo = N'prueba V033' WHERE fecha_id = @lf; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); END CATCH
        SELECT @n = COUNT(*) FROM dbo.ProduccionLoteFechas WHERE fecha_id = @lf AND motivo = N'prueba V033';
        INSERT @r (n, ok, d) VALUES (N'modo demo encendido: UPDATE en ProduccionLoteFechas pasa y cambia la fila', CASE WHEN @e = 0 AND @n = 1 THEN 1 ELSE 0 END, CONCAT(N'error=', @e, N' filas=', @n));
        SET @e = 0;
        BEGIN TRY DELETE FROM dbo.ProduccionLoteFechas WHERE fecha_id = @lf; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); END CATCH
        SELECT @n = COUNT(*) FROM dbo.ProduccionLoteFechas WHERE fecha_id = @lf;
        INSERT @r (n, ok, d) VALUES (N'modo demo encendido: DELETE en ProduccionLoteFechas pasa y borra la fila', CASE WHEN @e = 0 AND @n = 0 THEN 1 ELSE 0 END, CONCAT(N'error=', @e, N' filas=', @n));
    END
    SET @e = 0;
    BEGIN TRY DELETE FROM dbo.CalendarioLineas WHERE cal_id = @calA; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); END CATCH
    SELECT @n = COUNT(*) FROM dbo.CalendarioLineas WHERE cal_id = @calA;
    INSERT @r (n, ok, d) VALUES (N'modo demo encendido: DELETE directo en CalendarioLineas pasa', CASE WHEN @e = 0 AND @n = 0 THEN 1 ELSE 0 END, CONCAT(N'error=', @e, N' filas=', @n));
    EXEC dbo.sp_vx_minado_accion @ErrorId = @eB, @Accion = 'ELIMINAR', @Usuario = N'prueba', @Silencioso = 1, @Ok = @ok OUTPUT, @Mensaje = @msg OUTPUT;
    INSERT @r (n, ok, d) VALUES (N'modo demo encendido: ELIMINAR borra la fila aunque la tabla tenga disparador', CASE WHEN @ok = 1 THEN 1 ELSE 0 END, @msg);
    SELECT @n = COUNT(*) FROM dbo.CalendarioLineas WHERE cal_id = @calB;
    INSERT @r (n, ok, d) VALUES (N'modo demo encendido: la fila ya no está en la tabla', CASE WHEN @n = 0 THEN 1 ELSE 0 END, CONCAT(N'filas=', @n));

    -- ---------- ELIMINAR de una fila que ya no existe (fila falsa de LecturasMedidorEnergia) ----------
    EXEC dbo.sp_vx_minado_accion @ErrorId = @eF, @Accion = 'ELIMINAR', @Usuario = N'prueba', @Silencioso = 1, @Ok = @ok OUTPUT, @Mensaje = @msg OUTPUT;
    INSERT @r (n, ok, d) VALUES (N'ELIMINAR: ejecutada', CASE WHEN @ok = 1 THEN 1 ELSE 0 END, @msg);
    SELECT @n = COUNT(*) FROM dbo.MinadoError WHERE ErrorId = @eF AND Estado = 'ELIMINADO' AND Accion = 'ELIMINAR';
    INSERT @r (n, ok, d) VALUES (N'ELIMINAR: error ELIMINADO', CASE WHEN @n = 1 THEN 1 ELSE 0 END, CONCAT(N'filas=', @n));
    SELECT @n = COUNT(*) FROM dbo.MinadoFila WHERE FilaId = @fF AND Estado = 'ELIMINADA';
    INSERT @r (n, ok, d) VALUES (N'ELIMINAR: fila ELIMINADA', CASE WHEN @n = 1 THEN 1 ELSE 0 END, CONCAT(N'filas=', @n));

    -- ---------- Resumen de la revisión ----------
    CREATE TABLE #res (Codigo VARCHAR(40), Tabla SYSNAME, Descripcion NVARCHAR(200), Chequeo VARCHAR(12), Detectadas INT, Nuevos INT, Corregidos INT, Abiertos INT, AccionSugerida VARCHAR(20));
    INSERT #res EXEC dbo.sp_vx_minado_revisar @Mes = @mes;
    SELECT @n = COUNT(*) FROM #res;
    INSERT @r (n, ok, d) VALUES (N'revisar devuelve un resumen por código (todo el catálogo)', CASE WHEN @n = (SELECT COUNT(*) FROM dbo.MinadoChequeo) THEN 1 ELSE 0 END, CONCAT(N'filas=', @n));
    SELECT @n = COUNT(*) FROM #res WHERE Chequeo = 'FALLO';
    INSERT @r (n, ok, d) VALUES (N'ningún chequeo falló al correr', CASE WHEN @n = 0 THEN 1 ELSE 0 END, CONCAT(N'fallidos=', @n));
    DROP TABLE #res;

    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @r (n, ok, d) VALUES (N'ERROR INESPERADO', 0, LEFT(CONCAT(ERROR_NUMBER(), N' línea ', ERROR_LINE(), N': ', ERROR_MESSAGE()), 500));
END CATCH

-- ---------- Indexar rechaza un mes mal escrito (el THROW condena la transaccion: bloque propio, revertido entero) ----------
SET @e = 0;
BEGIN TRY
    BEGIN TRANSACTION;
    EXEC dbo.sp_vx_minado_indexar @Mes = '2027-5', @Bloque = N'PRUEBA', @IncluirCaptura = 0, @Silencioso = 1;
END TRY
BEGIN CATCH
    SET @e = ERROR_NUMBER();
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (n, ok, d) VALUES (N'indexar rechaza un mes mal escrito (50433)', CASE WHEN @e = 50433 THEN 1 ELSE 0 END, CONCAT(N'error=', @e));

-- ---------- Modo demo APAGADO: los disparadores bloquean como antes ----------
-- Un THROW de disparador condena la transaccion (XACT_STATE -1): cada prueba usa su propia transaccion y la revierte entera.
SET @e = 0;
BEGIN TRY
    BEGIN TRANSACTION;
    UPDATE dbo.ConfiguracionSistema SET valor = N'0' WHERE clave = 'MODO_DEMO_SIN_SELLO';
    INSERT dbo.CalendarioLineas (linea_id, desde, hasta, estado, motivo, origen) SELECT TOP (1) linea_id, '2027-11-02T05:00:00', '2027-11-10T05:00:00', 'ACTIVA', N'prueba V033 neg', 'MANUAL' FROM dbo.Lineas ORDER BY numero;
    DELETE FROM dbo.CalendarioLineas WHERE motivo = N'prueba V033 neg';
END TRY
BEGIN CATCH
    SET @e = ERROR_NUMBER();
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
INSERT @r (n, ok, d) VALUES (N'modo demo apagado: DELETE directo en CalendarioLineas bloqueado (50400)', CASE WHEN @e = 50400 THEN 1 ELSE 0 END, CONCAT(N'error=', @e));

SET @lf = (SELECT TOP (1) fecha_id FROM dbo.ProduccionLoteFechas ORDER BY fecha_id);
IF @lf IS NOT NULL
BEGIN
    SET @e = 0;
    BEGIN TRY
        BEGIN TRANSACTION;
        UPDATE dbo.ConfiguracionSistema SET valor = N'0' WHERE clave = 'MODO_DEMO_SIN_SELLO';
        UPDATE dbo.ProduccionLoteFechas SET motivo = N'prueba V033' WHERE fecha_id = @lf;
    END TRY
    BEGIN CATCH
        SET @e = ERROR_NUMBER();
    END CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @r (n, ok, d) VALUES (N'modo demo apagado: UPDATE en ProduccionLoteFechas bloqueado (50400)', CASE WHEN @e = 50400 THEN 1 ELSE 0 END, CONCAT(N'error=', @e));
    SET @e = 0;
    BEGIN TRY
        BEGIN TRANSACTION;
        UPDATE dbo.ConfiguracionSistema SET valor = N'0' WHERE clave = 'MODO_DEMO_SIN_SELLO';
        DELETE FROM dbo.ProduccionLoteFechas WHERE fecha_id = @lf;
    END TRY
    BEGIN CATCH
        SET @e = ERROR_NUMBER();
    END CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @r (n, ok, d) VALUES (N'modo demo apagado: DELETE en ProduccionLoteFechas bloqueado (50400)', CASE WHEN @e = 50400 THEN 1 ELSE 0 END, CONCAT(N'error=', @e));
    SELECT @n = COUNT(*) FROM dbo.ProduccionLoteFechas WHERE fecha_id = @lf;
    INSERT @r (n, ok, d) VALUES (N'modo demo apagado: la fila sigue en la tabla tras revertir', CASE WHEN @n = 1 THEN 1 ELSE 0 END, CONCAT(N'filas=', @n));
END
ELSE INSERT @r (n, ok, d) VALUES (N'ProduccionLoteFechas sin filas: pruebas de UPDATE/DELETE omitidas', 1, N'sin filas');

SELECT CASE WHEN ok = 1 THEN 'OK' ELSE 'FALLO' END AS Resultado, id, n AS Prueba, d AS Detalle FROM @r ORDER BY id;
SELECT CONCAT('TOTAL OK=', SUM(CASE WHEN ok = 1 THEN 1 ELSE 0 END), ' FALLO=', SUM(CASE WHEN ok = 0 THEN 1 ELSE 0 END)) AS Total FROM @r;
IF EXISTS (SELECT 1 FROM @r WHERE ok = 0) THROW 51000, N'Hay pruebas que fallan.', 1;
GO
