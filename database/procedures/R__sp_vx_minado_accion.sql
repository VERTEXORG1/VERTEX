SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_minado_accion.sql  (F07 / S3 · V033, registro del minado)
-- Resuelve UN error de MinadoError (debe estar ABIERTO). @Accion:
--   CAMBIAR_FECHA  pone @NuevaFecha (UTC) en la columna @Columna de la fila origen. Lista blanca de columnas por tabla, validada
--                  contra sys.columns y armada con QUOTENAME; la fecha nueva debe estar en el rango de cordura 2026-01-01 a 2027-12-31 UTC
--                  (un lote, tramo o paro puede cruzar meses: la coherencia inicio < fin o los solapes los juzga sp_vx_minado_revisar).
--                  Guarda ValorAnterior / ValorNuevo y vuelve a revisar el mes.
--   CORRER         vuelve a correr el procedimiento NORMAL de esa tabla (sin parches): SesionesMarcha / AvisosLecturasSinIdentificar ->
--                  sp_vx_huerfanas_reatribuir (+ sp_vx_sesiones_revisar en las sesiones); Paros -> sp_vx_paros_revisar;
--                  InterrupcionesEnergiaRed y EventosTension -> sp_vx_interrupciones_revisar; ProduccionLotes -> sp_vx_lotes_vencer
--                  (con el fin del mes como instante). Los procedimientos normales manejan su propia transaccion, por eso corren antes
--                  de la transaccion de esta accion. Despues se vuelve a revisar el mes. Otras tablas: sin procedimiento asociado.
--   CANCELAR       el error pasa a CANCELADO (se acepta); la fila pasa a CANCELADA si no le quedan errores abiertos.
--   ELIMINAR       borra la fila de la tabla origen y la marca ELIMINADA. Con dbo.fn_vx_modo_demo() = 1 (dec. 115) los disparadores de
--                  «no borrar» dejan pasar y se borra. Con el modo demo apagado, si la tabla tiene un disparador de «no borrar» activo o la
--                  fila tiene dependientes, NO borra y devuelve el motivo (nunca se desactiva ningun disparador).
-- Una transaccion por accion (XACT_ABORT ON). Resultado en @Ok / @Mensaje y, con @Silencioso = 0, en una fila.
-- Si el error se corrige (la revision ya no lo ve), queda CORREGIDO con Accion, Usuario, ValorAnterior y ValorNuevo.
-- PERMISOS (09/12): WITH EXECUTE AS OWNER. El usuario de la app (app_demo_user) solo tiene EXECUTE; el SQL dinamico (sp_executesql) rompe el
--   encadenamiento de propietario y le negaba UPDATE/DELETE. No se dan permisos a tablas. Como dentro SUSER_SNAME()/USER_NAME() devuelven al
--   propietario (dbo), el actor sale de @Usuario (lo pasa el backend: admin-minado.repository.ts) y, si viene vacio, de ORIGINAL_LOGIN().
--   Al correr como propietario el SQL dinamico es mas delicado: solo se arma con tablas de la lista fija, columnas de la lista blanca validadas
--   contra sys.columns, nombres con QUOTENAME y valores por parametro (nunca concatenados).
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_minado_accion
    @ErrorId    BIGINT,
    @Accion     VARCHAR(20),
    @NuevaFecha DATETIME2(3)  = NULL,
    @Columna    SYSNAME       = NULL,
    @Usuario    NVARCHAR(100) = NULL,
    @Silencioso BIT           = 0,
    @Ok         BIT           = NULL OUTPUT,
    @Mensaje    NVARCHAR(400) = NULL OUTPUT
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @Ok = 0;
    SET @Mensaje = NULL;
    DECLARE @FilaId BIGINT, @Cod VARCHAR(40), @EEst VARCHAR(10), @Tabla SYSNAME, @Clave NVARCHAR(100), @FEst VARCHAR(10), @Mes CHAR(7);
    DECLARE @ahora DATETIME2(3) = SYSUTCDATETIME();
    DECLARE @ant NVARCHAR(400) = NULL, @nue NVARCHAR(400) = NULL;
    DECLARE @propia BIT = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
    DECLARE @abierta BIT = 0, @tx BIT = 0;   -- @tx: esta accion ya abrio transaccion o punto de guardado

    SET @Columna = NULLIF(LTRIM(RTRIM(@Columna)), N'');
    SET @Usuario = ISNULL(NULLIF(LTRIM(RTRIM(@Usuario)), N''), CONVERT(NVARCHAR(100), ORIGINAL_LOGIN()));

    SELECT @FilaId = e.FilaId, @Cod = e.Codigo, @EEst = e.Estado, @Tabla = f.Tabla, @Clave = f.Clave, @FEst = f.Estado, @Mes = c.Mes
    FROM dbo.MinadoError e
    JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId
    JOIN dbo.MinadoCorrida c ON c.CorridaId = f.CorridaId
    WHERE e.ErrorId = @ErrorId;

    IF @FilaId IS NULL BEGIN SET @Mensaje = N'No existe el error indicado.'; GOTO Salir; END
    IF @Accion NOT IN ('CAMBIAR_FECHA', 'CORRER', 'CANCELAR', 'ELIMINAR') BEGIN SET @Mensaje = N'Acción no válida: use CAMBIAR_FECHA, CORRER, CANCELAR o ELIMINAR.'; GOTO Salir; END
    IF @EEst <> 'ABIERTO' BEGIN SET @Mensaje = CONCAT(N'El error ya está ', @EEst, N'; no se puede resolver de nuevo.'); GOTO Salir; END

    DECLARE @d DATE = TRY_CONVERT(DATE, @Mes + '-01', 23);
    DECLARE @ini DATETIME2(3) = DATEADD(HOUR, 5, CAST(@d AS DATETIME2(3)));
    DECLARE @fin DATETIME2(3) = DATEADD(HOUR, 5, CAST(DATEADD(MONTH, 1, @d) AS DATETIME2(3)));

    -- Tablas con registro real y su clave primaria (para ubicar la fila por su Clave)
    DECLARE @pred NVARCHAR(MAX) = NULL, @obj INT = NULL;
    IF @Tabla <> N'(REVISION)' AND @Tabla IN (N'ProduccionLotes', N'ProduccionTramos', N'ProduccionLoteFechas', N'ProduccionLoteCierre', N'ProduccionLoteMes',
         N'ProduccionLoteEquipo', N'ProgramasMensuales', N'CalendarioLineas', N'SesionesMarcha', N'Paros', N'InterrupcionesEnergiaRed', N'EventosTension',
         N'CambiosEstado', N'EventosInversor', N'IntervencionesMantenimiento', N'CargasOrdenesMant', N'LecturasMedidorEnergia',
         N'AvisosLecturasSinIdentificar', N'PaquetesAdquisicion')
    BEGIN
        SET @obj = OBJECT_ID(N'dbo.' + QUOTENAME(@Tabla), N'U');   -- NULL si no es una tabla de dbo: entonces @pred queda NULL y no se arma SQL
        IF @obj IS NOT NULL
        SELECT @pred = CASE WHEN COUNT(*) = 1
                            THEN N'CONVERT(NVARCHAR(100), ' + MAX(QUOTENAME(c.name)) + N') = @clave'
                            ELSE N'CONVERT(NVARCHAR(100), CONCAT_WS(N''|'', ' + STRING_AGG(CONVERT(NVARCHAR(MAX), QUOTENAME(c.name)), N', ') WITHIN GROUP (ORDER BY ic.key_ordinal) + N')) = @clave' END
        FROM sys.indexes i
        JOIN sys.index_columns ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id
        JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
        WHERE i.object_id = @obj AND i.is_primary_key = 1;
    END

    BEGIN TRY
        -- =============================================================== CANCELAR
        IF @Accion = 'CANCELAR'
        BEGIN
            IF @propia = 1 BEGIN TRANSACTION; ELSE SAVE TRANSACTION sp_vx_minado_accion; SET @tx = 1;
            UPDATE dbo.MinadoError SET Estado = 'CANCELADO', Resuelto = @ahora, Usuario = @Usuario, Accion = 'CANCELAR' WHERE ErrorId = @ErrorId;
            UPDATE dbo.MinadoFila SET Estado = 'CANCELADA'
            WHERE FilaId = @FilaId AND Estado IN ('OK', 'ERROR', 'CORREGIDA')
              AND NOT EXISTS (SELECT 1 FROM dbo.MinadoError e WHERE e.FilaId = @FilaId AND e.Estado = 'ABIERTO');
            UPDATE dbo.MinadoFila SET Estado = 'ERROR' WHERE FilaId = @FilaId AND Estado = 'CORREGIDA'
              AND EXISTS (SELECT 1 FROM dbo.MinadoError e WHERE e.FilaId = @FilaId AND e.Estado = 'ABIERTO');
            IF @propia = 1 COMMIT TRANSACTION;
            SET @Ok = 1; SET @Mensaje = N'Error cancelado (aceptado).';
        END

        -- =============================================================== CAMBIAR_FECHA
        ELSE IF @Accion = 'CAMBIAR_FECHA'
        BEGIN
            IF @pred IS NULL BEGIN SET @Mensaje = CONCAT(N'La tabla ', @Tabla, N' no admite cambio de fecha desde el registro del minado.'); GOTO Salir; END
            IF @Columna IS NULL OR @NuevaFecha IS NULL BEGIN SET @Mensaje = N'Falta la columna o la fecha nueva (UTC).'; GOTO Salir; END
            IF @NuevaFecha < '2026-01-01T00:00:00' OR @NuevaFecha >= '2028-01-01T00:00:00'
            BEGIN
                SET @Mensaje = CONCAT(N'La fecha nueva ', CONVERT(VARCHAR(19), @NuevaFecha, 120), N' UTC queda fuera del rango permitido (2026-01-01 a 2027-12-31 UTC).');
                GOTO Salir;
            END
            -- Lista blanca (tabla, columna datetime2)
            DECLARE @bl TABLE (Tabla SYSNAME, Columna SYSNAME, PRIMARY KEY (Tabla, Columna));
            INSERT @bl VALUES
              (N'Paros', N'inicio'), (N'Paros', N'fin'), (N'Paros', N'clasificado_en'),
              (N'SesionesMarcha', N'inicio'), (N'SesionesMarcha', N'fin'), (N'SesionesMarcha', N'ultima_lectura'), (N'SesionesMarcha', N'resuelto_en'),
              (N'InterrupcionesEnergiaRed', N'inicio'), (N'InterrupcionesEnergiaRed', N'fin'), (N'InterrupcionesEnergiaRed', N'resuelto_en'), (N'InterrupcionesEnergiaRed', N'clasificado_en'),
              (N'EventosTension', N'inicio'), (N'EventosTension', N'fin'), (N'EventosTension', N'resuelto_en'),
              (N'CambiosEstado', N'detectado_en'), (N'CambiosEstado', N'ultima_lectura'), (N'CambiosEstado', N'clasificado_en'), (N'CambiosEstado', N'cerrado_en'),
              (N'ProduccionLotes', N'inicio_prog'), (N'ProduccionLotes', N'fin_prog'), (N'ProduccionLotes', N'inicio_vigente'), (N'ProduccionLotes', N'fin_vigente'),
              (N'ProduccionLotes', N'inicio_real'), (N'ProduccionLotes', N'fin_real'),
              (N'ProduccionTramos', N'inicio_clic'), (N'ProduccionTramos', N'inicio_real'), (N'ProduccionTramos', N'cierre_clic'), (N'ProduccionTramos', N'fin_real'),
              (N'CalendarioLineas', N'desde'), (N'CalendarioLineas', N'hasta'),
              (N'IntervencionesMantenimiento', N'fecha_inicio'), (N'IntervencionesMantenimiento', N'fecha_fin'),
              (N'IntervencionesMantenimiento', N'retirado_en'), (N'IntervencionesMantenimiento', N'regreso_en'),
              (N'ProduccionLoteFechas', N'cambiado_en'), (N'ProduccionLoteFechas', N'antes'), (N'ProduccionLoteFechas', N'despues'),
              (N'ProduccionLoteCierre', N'cerrado_en'), (N'ProduccionLoteMes', N'calculado_en'), (N'ProduccionLoteEquipo', N'sellado_en'),
              (N'ProgramasMensuales', N'cargado_en'), (N'ProgramasMensuales', N'confirmado_en'),
              (N'CargasOrdenesMant', N'cargado_en'), (N'CargasOrdenesMant', N'confirmado_en'),
              (N'EventosInversor', N'instante'), (N'EventosInversor', N'fin'),
              (N'AvisosLecturasSinIdentificar', N'desde'), (N'AvisosLecturasSinIdentificar', N'hasta'), (N'AvisosLecturasSinIdentificar', N'resuelto_en'),
              (N'PaquetesAdquisicion', N'received_time');
            IF NOT EXISTS (SELECT 1 FROM @bl WHERE Tabla = @Tabla AND Columna = @Columna)
            BEGIN SET @Mensaje = CONCAT(N'La columna ', @Columna, N' no está permitida para ', @Tabla, N'.'); GOTO Salir; END
            IF NOT EXISTS (SELECT 1 FROM sys.columns c JOIN sys.types t ON t.user_type_id = c.user_type_id
                           WHERE c.object_id = @obj AND c.name = @Columna AND t.name = N'datetime2')
            BEGIN SET @Mensaje = CONCAT(N'La columna ', @Columna, N' no existe en ', @Tabla, N' o no es de fecha y hora.'); GOTO Salir; END

            DECLARE @sql NVARCHAR(MAX), @n INT = 0, @v NVARCHAR(400) = NULL;
            SET @sql = N'SELECT @n = COUNT(*), @v = MAX(CONVERT(NVARCHAR(400), ' + QUOTENAME(@Columna) + N', 121)) FROM dbo.' + QUOTENAME(@Tabla) + N' WHERE ' + @pred + N';';
            EXEC sys.sp_executesql @sql, N'@clave NVARCHAR(100), @n INT OUTPUT, @v NVARCHAR(400) OUTPUT', @clave = @Clave, @n = @n OUTPUT, @v = @v OUTPUT;
            IF @n = 0 BEGIN SET @Mensaje = CONCAT(N'La fila ', @Tabla, N' ', @Clave, N' ya no existe.'); GOTO Salir; END
            SET @ant = ISNULL(@v, N'(vacío)');
            SET @nue = CONVERT(NVARCHAR(400), @NuevaFecha, 121);

            IF @propia = 1 BEGIN TRANSACTION; ELSE SAVE TRANSACTION sp_vx_minado_accion; SET @tx = 1;
            SET @sql = N'UPDATE dbo.' + QUOTENAME(@Tabla) + N' SET ' + QUOTENAME(@Columna) + N' = @nueva WHERE ' + @pred + N';';
            EXEC sys.sp_executesql @sql, N'@clave NVARCHAR(100), @nueva DATETIME2(3)', @clave = @Clave, @nueva = @NuevaFecha;
            -- fecha propia del dato al dia en el registro
            UPDATE f SET FechaDato = x.FechaDato
            FROM dbo.MinadoFila f JOIN dbo.fn_vx_minado_filas() x ON x.Tabla = f.Tabla AND x.Clave = f.Clave
            WHERE f.FilaId = @FilaId;
            EXEC dbo.sp_vx_minado_revisar @Mes = @Mes, @Silencioso = 1;
            SET @abierta = CASE WHEN EXISTS (SELECT 1 FROM dbo.MinadoError WHERE ErrorId = @ErrorId AND Estado = 'ABIERTO') THEN 1 ELSE 0 END;
            UPDATE dbo.MinadoError SET Usuario = @Usuario, Accion = 'CAMBIAR_FECHA', ValorAnterior = @ant, ValorNuevo = @nue WHERE ErrorId = @ErrorId;
            IF @propia = 1 COMMIT TRANSACTION;
            SET @Ok = 1;
            SET @Mensaje = CASE WHEN @abierta = 0 THEN CONCAT(N'Fecha cambiada (', @Columna, N': ', @ant, N' a ', @nue, N'); el error quedó corregido.')
                                ELSE CONCAT(N'Fecha cambiada (', @Columna, N': ', @ant, N' a ', @nue, N'), pero el error sigue abierto.') END;
        END

        -- =============================================================== ELIMINAR
        ELSE IF @Accion = 'ELIMINAR'
        BEGIN
            IF @pred IS NULL BEGIN SET @Mensaje = CONCAT(N'La tabla ', @Tabla, N' no admite borrar filas desde el registro del minado.'); GOTO Salir; END
            DECLARE @trg SYSNAME = CASE WHEN dbo.fn_vx_modo_demo() = 1 THEN NULL
                                ELSE (SELECT TOP (1) t.name FROM sys.triggers t JOIN sys.trigger_events te ON te.object_id = t.object_id
                                      WHERE t.parent_id = @obj AND te.type_desc = N'DELETE' AND t.is_disabled = 0 ORDER BY t.name) END;
            IF @trg IS NOT NULL
            BEGIN
                SET @Mensaje = CONCAT(N'La tabla ', @Tabla, N' está protegida por el disparador ', @trg, N' (modo demo apagado: no se borra, no se toca el disparador). Use CANCELAR para aceptar el error.');
                GOTO Salir;
            END
            DECLARE @sqlb NVARCHAR(MAX), @errn INT = 0, @errm NVARCHAR(400) = NULL, @borradas INT = 0;
            -- XACT_ABORT OFF dentro del lote para poder devolver el error de una clave foranea (dependientes) sin perder la transaccion
            SET @sqlb = N'SET XACT_ABORT OFF; BEGIN TRY DELETE FROM dbo.' + QUOTENAME(@Tabla) + N' WHERE ' + @pred
                      + N'; SET @borradas = @@ROWCOUNT; END TRY BEGIN CATCH SET @errn = ERROR_NUMBER(); SET @errm = LEFT(ERROR_MESSAGE(), 400); END CATCH';

            IF @propia = 1 BEGIN TRANSACTION; ELSE SAVE TRANSACTION sp_vx_minado_accion; SET @tx = 1;
            EXEC sys.sp_executesql @sqlb, N'@clave NVARCHAR(100), @borradas INT OUTPUT, @errn INT OUTPUT, @errm NVARCHAR(400) OUTPUT',
                 @clave = @Clave, @borradas = @borradas OUTPUT, @errn = @errn OUTPUT, @errm = @errm OUTPUT;
            IF @errn <> 0
            BEGIN
                -- Un disparador (THROW) condena la transaccion (XACT_STATE -1): solo cabe revertirla entera
                IF XACT_STATE() = -1 ROLLBACK TRANSACTION;
                ELSE IF @propia = 1 ROLLBACK TRANSACTION;
                ELSE ROLLBACK TRANSACTION sp_vx_minado_accion;
                SET @tx = 0;
                SET @Mensaje = CASE WHEN @errn = 547 THEN CONCAT(N'La fila ', @Tabla, N' ', @Clave, N' tiene filas dependientes; no se borra. ', @errm)
                                    ELSE CONCAT(N'No se pudo borrar (error ', @errn, N'): ', @errm) END;
                GOTO Salir;
            END
            SET @ant = LEFT(CONCAT(@Tabla, N' ', @Clave), 400);
            SET @nue = N'(eliminada)';
            UPDATE dbo.MinadoError SET Estado = 'ELIMINADO', Resuelto = @ahora, Usuario = @Usuario, Accion = 'ELIMINAR', ValorAnterior = @ant, ValorNuevo = @nue
            WHERE FilaId = @FilaId AND Estado = 'ABIERTO';
            UPDATE dbo.MinadoFila SET Estado = 'ELIMINADA' WHERE FilaId = @FilaId;
            IF @propia = 1 COMMIT TRANSACTION;
            SET @Ok = 1; SET @Mensaje = CASE WHEN @borradas = 0 THEN N'La fila ya no existía; quedó marcada como eliminada.' ELSE N'Fila borrada de la tabla origen.' END;
        END

        -- =============================================================== CORRER
        ELSE IF @Accion = 'CORRER'
        BEGIN
            DECLARE @r1 DATETIME2(0), @r2 DATETIME2(0), @toma SMALLINT = NULL, @proc NVARCHAR(100) = NULL;
            IF @pred IS NULL OR @Tabla NOT IN (N'SesionesMarcha', N'AvisosLecturasSinIdentificar', N'Paros', N'InterrupcionesEnergiaRed', N'EventosTension', N'ProduccionLotes')
            BEGIN SET @Mensaje = CONCAT(N'La tabla ', @Tabla, N' no tiene un procedimiento normal asociado; use CAMBIAR_FECHA, CANCELAR o ELIMINAR.'); GOTO Salir; END

            -- Ventana de la fila (se lee con SQL dinamico por la clave; solo tablas de la lista de arriba)
            IF @Tabla = N'SesionesMarcha'
                SELECT @toma = s.toma_num, @r1 = DATEADD(HOUR, -1, s.inicio), @r2 = DATEADD(HOUR, 1, ISNULL(s.fin, s.inicio))
                FROM dbo.SesionesMarcha s WHERE CONVERT(NVARCHAR(100), s.sesion_id) = @Clave;
            ELSE IF @Tabla = N'AvisosLecturasSinIdentificar'
                SELECT @toma = a.toma_num, @r1 = DATEADD(HOUR, -1, a.desde), @r2 = DATEADD(HOUR, 1, a.hasta)
                FROM dbo.AvisosLecturasSinIdentificar a WHERE CONVERT(NVARCHAR(100), a.aviso_id) = @Clave;
            ELSE IF @Tabla = N'Paros'
                SELECT @r1 = DATEADD(DAY, -1, p.inicio), @r2 = DATEADD(DAY, 1, ISNULL(p.fin, p.inicio)) FROM dbo.Paros p WHERE CONVERT(NVARCHAR(100), p.paro_id) = @Clave;
            ELSE IF @Tabla = N'InterrupcionesEnergiaRed'
                SELECT @r1 = DATEADD(DAY, -1, i.inicio), @r2 = DATEADD(DAY, 1, ISNULL(i.fin, i.inicio)) FROM dbo.InterrupcionesEnergiaRed i WHERE CONVERT(NVARCHAR(100), i.interrupcion_id) = @Clave;
            ELSE IF @Tabla = N'EventosTension'
                SELECT @r1 = DATEADD(DAY, -1, e.inicio), @r2 = DATEADD(DAY, 1, ISNULL(e.fin, e.inicio)) FROM dbo.EventosTension e WHERE CONVERT(NVARCHAR(100), e.evento_id) = @Clave;
            ELSE
                SET @r1 = CAST(@ini AS DATETIME2(0));
            IF @r1 IS NULL BEGIN SET @Mensaje = CONCAT(N'La fila ', @Tabla, N' ', @Clave, N' ya no existe; no hay qué correr.'); GOTO Salir; END

            -- Procedimiento normal (maneja su propia transaccion)
            IF @Tabla IN (N'SesionesMarcha', N'AvisosLecturasSinIdentificar')
            BEGIN
                EXEC dbo.sp_vx_huerfanas_reatribuir @toma_num = @toma, @silencioso = 1;
                IF @Tabla = N'SesionesMarcha' EXEC dbo.sp_vx_sesiones_revisar @desde = @r1, @hasta = @r2, @toma_num = @toma;
                SET @proc = N'sp_vx_huerfanas_reatribuir';
            END
            ELSE IF @Tabla = N'Paros'
            BEGIN
                DECLARE @inst3 DATETIME2(3) = @fin;
                EXEC dbo.sp_vx_paros_revisar @desde = @r1, @hasta = @r2, @instante = @inst3;
                SET @proc = N'sp_vx_paros_revisar';
            END
            ELSE IF @Tabla IN (N'InterrupcionesEnergiaRed', N'EventosTension')
            BEGIN
                EXEC dbo.sp_vx_interrupciones_revisar @desde = @r1, @hasta = @r2, @silencioso = 1;
                SET @proc = N'sp_vx_interrupciones_revisar';
            END
            ELSE
            BEGIN
                DECLARE @inst3b DATETIME2(3) = @fin;
                EXEC dbo.sp_vx_lotes_vencer @instante = @inst3b;
                SET @proc = N'sp_vx_lotes_vencer';
            END

            -- Anotacion y nueva revision en una transaccion propia
            IF @propia = 1 BEGIN TRANSACTION; ELSE SAVE TRANSACTION sp_vx_minado_accion; SET @tx = 1;
            EXEC dbo.sp_vx_minado_revisar @Mes = @Mes, @Silencioso = 1;
            SET @abierta = CASE WHEN EXISTS (SELECT 1 FROM dbo.MinadoError WHERE ErrorId = @ErrorId AND Estado = 'ABIERTO') THEN 1 ELSE 0 END;
            UPDATE dbo.MinadoError SET Usuario = @Usuario, Accion = 'CORRER', ValorAnterior = LEFT(@proc, 400), ValorNuevo = LEFT(CASE WHEN @abierta = 0 THEN N'corregido' ELSE N'sigue abierto' END, 400)
            WHERE ErrorId = @ErrorId;
            IF @propia = 1 COMMIT TRANSACTION;
            SET @Ok = 1;
            SET @Mensaje = CASE WHEN @abierta = 0 THEN CONCAT(N'Corrido ', @proc, N'; el error quedó corregido.')
                                ELSE CONCAT(N'Corrido ', @proc, N'; el error sigue abierto (el procedimiento normal no lo resuelve).') END;
        END
    END TRY
    BEGIN CATCH
        DECLARE @condenada BIT = CASE WHEN XACT_STATE() = -1 THEN 1 ELSE 0 END;
        IF @condenada = 1 ROLLBACK TRANSACTION;   -- un THROW de disparador condena la transaccion: se revierte entera
        ELSE IF XACT_STATE() = 1 AND @propia = 1 ROLLBACK TRANSACTION;
        ELSE IF XACT_STATE() = 1 AND @propia = 0 AND @tx = 1 ROLLBACK TRANSACTION sp_vx_minado_accion;
        SET @Ok = 0;
        SET @Mensaje = LEFT(CONCAT(N'Falló la acción ', @Accion, N': ', ERROR_MESSAGE(), CASE WHEN @condenada = 1 THEN N' (se revirtió la transacción)' ELSE N'' END), 400);
    END CATCH

Salir:
    IF @Silencioso = 0 SELECT @ErrorId AS ErrorId, @Accion AS Accion, @Ok AS Ok, @Mensaje AS Mensaje;
END
GO
