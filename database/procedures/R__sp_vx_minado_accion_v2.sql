SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- guarda: solo VERTEX_V2
IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'Solo se aplica en VERTEX_V2 (base actual: %s).', 16, 1, N'otra');
    SET NOEXEC ON;
END;
GO

-- ============================================================
-- R__sp_vx_minado_accion_v2.sql  (F07, registro del minado en el esquema v2)
-- ESCRITA, SIN APLICAR. Version v2 de dbo.sp_vx_minado_accion (la vieja no se toca). Requiere V054 y dbo.sp_vx_minado_revisar_v2.
-- Resuelve UN error de v2.MinadoError (debe estar ABIERTO). @Accion:
--   CAMBIAR_FECHA  pone @NuevaFecha (UTC) en la columna @Columna de la fila origen. Lista blanca de columnas por tabla v2, validada contra sys.columns y
--                  armada con QUOTENAME; la fecha nueva debe estar en el rango 2026-01-01 a 2027-12-31 UTC. Guarda ValorAnterior / ValorNuevo y vuelve a revisar el mes.
--   CORRER         vuelve a correr el procedimiento NORMAL de esa tabla (sin parches), en su version _v2: SesionesMarcha y CambiosEstado tipo LECT_SIN_IDENT
--                  (antes AvisosLecturasSinIdentificar) -> sp_vx_huerfanas_reatribuir_v2 (+ sp_vx_sesiones_revisar_v2 en las sesiones); Paros -> sp_vx_paros_revisar_v2;
--                  EventosRed (antes InterrupcionesEnergiaRed y EventosTension) -> sp_vx_interrupciones_revisar_v2; ProduccionLotes -> sp_vx_lotes_vencer_v2 (dia 3).
--                  SUPUESTO: esos procedimientos _v2 aun no existen (se escriben con su dominio) y se les pasa lo mismo que a los viejos cambiando
--                  @toma_num por @inversor_num: (@inversor_num, @silencioso) / (@desde, @hasta, @inversor_num) / (@desde, @hasta, @instante) / (@desde, @hasta, @silencioso) / (@instante).
--                  EXEC a un procedimiento que no existe compila; falla al correr y la accion devuelve el mensaje (el TRY/CATCH la deja en @Ok = 0).
--   CANCELAR       el error pasa a CANCELADO (se acepta); la fila pasa a CANCELADA si no le quedan errores abiertos.
--   ELIMINAR       borra la fila de la tabla origen y la marca ELIMINADA. Con dbo.fn_vx_modo_demo_v2() = 1 (dec. 115) los disparadores de «no borrar» dejan pasar y se
--                  borra. Con el modo demo apagado, si la tabla tiene un disparador de «no borrar» activo o la fila tiene dependientes, NO borra y devuelve el motivo.
-- Una transaccion por accion (XACT_ABORT ON). Resultado en @Ok / @Mensaje y, con @Silencioso = 0, en una fila.
-- PERMISOS: WITH EXECUTE AS OWNER (igual que el viejo; el actor sale de @Usuario o de ORIGINAL_LOGIN()). El SQL dinamico solo se arma con tablas de la lista fija,
--   columnas de la lista blanca validadas contra sys.columns, nombres con QUOTENAME y valores por parametro.
-- LA LLAVE se arma con la PK v2 de la tabla (CONCAT_WS('|') en el orden de la PK; una sola columna = ella misma), igual que fn_vx_minado_filas_v2.
-- TABLAS DEL DIA 3: las filas con pendiente_dia3 = 1 conservan el nombre viejo y NO estan en la lista (no se pueden actuar hasta que su dominio las migre).
--   La lista ya trae los nombres destino de ESQUEMA_67_TABLAS (ProduccionLotes, CorridasLote, HistorialPlanes, ProduccionLoteCierre, ProduccionLoteEquipo,
--   ProgramasMensuales, CalendarioSistemas, Intervenciones, CargasOrdenesMant): existen desde el dia 3. Sus columnas de fecha son las de las tablas viejas
--   y se validan contra sys.columns al ejecutar: ajustar la lista blanca si el dia 3 renombra alguna.
-- REVERSA: DROP PROCEDURE dbo.sp_vx_minado_accion_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_minado_accion_v2
    @ErrorId    INT,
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
    DECLARE @FilaId INT, @Cod VARCHAR(40), @EEst VARCHAR(10), @Tabla VARCHAR(40), @Clave VARCHAR(100), @FEst VARCHAR(10), @Mes CHAR(7), @Pend BIT;
    DECLARE @ahora DATETIME2(3) = SYSUTCDATETIME();
    DECLARE @ant NVARCHAR(400) = NULL, @nue NVARCHAR(400) = NULL;
    DECLARE @propia BIT = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
    DECLARE @abierta BIT = 0, @tx BIT = 0;   -- @tx: esta accion ya abrio transaccion o punto de guardado

    SET @Columna = NULLIF(LTRIM(RTRIM(@Columna)), N'');
    SET @Usuario = ISNULL(NULLIF(LTRIM(RTRIM(@Usuario)), N''), CONVERT(NVARCHAR(100), ORIGINAL_LOGIN()));

    SELECT @FilaId = e.FilaId, @Cod = e.Codigo, @EEst = e.Estado, @Tabla = f.Tabla, @Clave = f.Clave, @FEst = f.Estado, @Mes = c.Mes, @Pend = f.pendiente_dia3
    FROM v2.MinadoError e
    JOIN v2.MinadoFila f ON f.FilaId = e.FilaId
    JOIN v2.MinadoCorrida c ON c.CorridaId = f.CorridaId
    WHERE e.ErrorId = @ErrorId;

    IF @FilaId IS NULL BEGIN SET @Mensaje = N'No existe el error indicado.'; GOTO Salir; END
    IF @Accion NOT IN ('CAMBIAR_FECHA', 'CORRER', 'CANCELAR', 'ELIMINAR') BEGIN SET @Mensaje = N'Acción no válida: use CAMBIAR_FECHA, CORRER, CANCELAR o ELIMINAR.'; GOTO Salir; END
    IF @EEst <> 'ABIERTO' BEGIN SET @Mensaje = CONCAT(N'El error ya está ', @EEst, N'; no se puede resolver de nuevo.'); GOTO Salir; END

    DECLARE @d DATE = TRY_CONVERT(DATE, @Mes + '-01', 23);
    DECLARE @ini DATETIME2(3) = DATEADD(HOUR, 5, CAST(@d AS DATETIME2(3)));
    DECLARE @fin DATETIME2(3) = DATEADD(HOUR, 5, CAST(DATEADD(MONTH, 1, @d) AS DATETIME2(3)));

    -- Tablas con registro real y su clave primaria (para ubicar la fila por su Clave). Las filas con pendiente_dia3 = 1 (nombre viejo) no entran.
    DECLARE @pred NVARCHAR(MAX) = NULL, @obj INT = NULL;
    IF @Pend = 0 AND @Tabla <> '(REVISION)' AND @Tabla IN ('SesionesMarcha', 'Paros', 'EventosRed', 'CambiosEstado', 'Eventos', 'LecturasMedidorEnergia', 'Paquetes',
         -- existen desde el dia 3:
         'ProduccionLotes', 'CorridasLote', 'HistorialPlanes', 'ProduccionLoteCierre', 'ProduccionLoteEquipo', 'ProgramasMensuales', 'CalendarioSistemas',
         'Intervenciones', 'CargasOrdenesMant')
    BEGIN
        SET @obj = OBJECT_ID(N'v2.' + QUOTENAME(@Tabla), N'U');   -- NULL si no es una tabla de v2: entonces @pred queda NULL y no se arma SQL
        IF @obj IS NOT NULL
        SELECT @pred = CASE WHEN COUNT(*) = 1
                            THEN N'CONVERT(VARCHAR(100), ' + MAX(QUOTENAME(c.name)) + N') = @clave'
                            ELSE N'CONVERT(VARCHAR(100), CONCAT_WS(''|'', ' + STRING_AGG(CONVERT(NVARCHAR(MAX), QUOTENAME(c.name)), N', ') WITHIN GROUP (ORDER BY ic.key_ordinal) + N')) = @clave' END
        FROM sys.indexes i
        JOIN sys.index_columns ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id
        JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
        WHERE i.object_id = @obj AND i.is_primary_key = 1;
    END

    BEGIN TRY
        -- =============================================================== CANCELAR
        IF @Accion = 'CANCELAR'
        BEGIN
            IF @propia = 1 BEGIN TRANSACTION; ELSE SAVE TRANSACTION sp_vx_minado_accion_v2; SET @tx = 1;
            UPDATE v2.MinadoError SET Estado = 'CANCELADO', Resuelto = @ahora, Usuario = @Usuario, Accion = 'CANCELAR' WHERE ErrorId = @ErrorId;
            UPDATE v2.MinadoFila SET Estado = 'CANCELADA'
            WHERE FilaId = @FilaId AND Estado IN ('OK', 'ERROR', 'CORREGIDA')
              AND NOT EXISTS (SELECT 1 FROM v2.MinadoError e WHERE e.FilaId = @FilaId AND e.Estado = 'ABIERTO');
            UPDATE v2.MinadoFila SET Estado = 'ERROR' WHERE FilaId = @FilaId AND Estado = 'CORREGIDA'
              AND EXISTS (SELECT 1 FROM v2.MinadoError e WHERE e.FilaId = @FilaId AND e.Estado = 'ABIERTO');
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
            -- Lista blanca (tabla v2, columna datetime2)
            DECLARE @bl TABLE (Tabla VARCHAR(40), Columna SYSNAME, PRIMARY KEY (Tabla, Columna));
            INSERT @bl VALUES
              ('Paros', 'inicio'), ('Paros', 'fin'), ('Paros', 'clasificado_en'),
              ('SesionesMarcha', 'inicio'), ('SesionesMarcha', 'fin'), ('SesionesMarcha', 'ultima_lectura'), ('SesionesMarcha', 'resuelto_en'),
              ('EventosRed', 'inicio'), ('EventosRed', 'fin'), ('EventosRed', 'resuelto_en'), ('EventosRed', 'clasificado_en'),
              ('CambiosEstado', 'detectado_en'), ('CambiosEstado', 'ultima_lectura'), ('CambiosEstado', 'clasificado_en'), ('CambiosEstado', 'cerrado_en'),
              ('CambiosEstado', 'desde'), ('CambiosEstado', 'hasta'), ('CambiosEstado', 'resuelto_en'),
              ('Eventos', 'instante'), ('Eventos', 'fin'),
              ('Paquetes', 'recibido_en'),
              -- existe desde el dia 3 (nombres destino de ESQUEMA_67_TABLAS; columnas de las tablas viejas, a confirmar):
              ('ProduccionLotes', 'inicio_prog'), ('ProduccionLotes', 'fin_prog'), ('ProduccionLotes', 'inicio_vigente'), ('ProduccionLotes', 'fin_vigente'),
              ('ProduccionLotes', 'inicio_real'), ('ProduccionLotes', 'fin_real'),
              ('CorridasLote', 'inicio_clic'), ('CorridasLote', 'inicio_real'), ('CorridasLote', 'cierre_clic'), ('CorridasLote', 'fin_real'),
              ('CalendarioSistemas', 'desde'), ('CalendarioSistemas', 'hasta'),
              ('Intervenciones', 'fecha_inicio'), ('Intervenciones', 'fecha_fin'), ('Intervenciones', 'retirado_en'), ('Intervenciones', 'regreso_en'),
              ('HistorialPlanes', 'cambiado_en'), ('HistorialPlanes', 'antes'), ('HistorialPlanes', 'despues'),
              ('ProduccionLoteCierre', 'cerrado_en'), ('ProduccionLoteEquipo', 'sellado_en'),
              ('ProgramasMensuales', 'cargado_en'), ('ProgramasMensuales', 'confirmado_en'),
              ('CargasOrdenesMant', 'cargado_en'), ('CargasOrdenesMant', 'confirmado_en');
            IF NOT EXISTS (SELECT 1 FROM @bl WHERE Tabla = @Tabla AND Columna = @Columna)
            BEGIN SET @Mensaje = CONCAT(N'La columna ', @Columna, N' no está permitida para ', @Tabla, N'.'); GOTO Salir; END
            IF NOT EXISTS (SELECT 1 FROM sys.columns c JOIN sys.types t ON t.user_type_id = c.user_type_id
                           WHERE c.object_id = @obj AND c.name = @Columna AND t.name = N'datetime2')
            BEGIN SET @Mensaje = CONCAT(N'La columna ', @Columna, N' no existe en ', @Tabla, N' o no es de fecha y hora.'); GOTO Salir; END

            DECLARE @sql NVARCHAR(MAX), @n INT = 0, @v NVARCHAR(400) = NULL;
            SET @sql = N'SELECT @n = COUNT(*), @v = MAX(CONVERT(NVARCHAR(400), ' + QUOTENAME(@Columna) + N', 121)) FROM v2.' + QUOTENAME(@Tabla) + N' WHERE ' + @pred + N';';
            EXEC sys.sp_executesql @sql, N'@clave VARCHAR(100), @n INT OUTPUT, @v NVARCHAR(400) OUTPUT', @clave = @Clave, @n = @n OUTPUT, @v = @v OUTPUT;
            IF @n = 0 BEGIN SET @Mensaje = CONCAT(N'La fila ', @Tabla, N' ', @Clave, N' ya no existe.'); GOTO Salir; END
            SET @ant = ISNULL(@v, N'(vacío)');
            SET @nue = CONVERT(NVARCHAR(400), @NuevaFecha, 121);

            IF @propia = 1 BEGIN TRANSACTION; ELSE SAVE TRANSACTION sp_vx_minado_accion_v2; SET @tx = 1;
            SET @sql = N'UPDATE v2.' + QUOTENAME(@Tabla) + N' SET ' + QUOTENAME(@Columna) + N' = @nueva WHERE ' + @pred + N';';
            EXEC sys.sp_executesql @sql, N'@clave VARCHAR(100), @nueva DATETIME2(3)', @clave = @Clave, @nueva = @NuevaFecha;
            -- fecha propia del dato al dia en el registro
            UPDATE f SET FechaDato = x.FechaDato
            FROM v2.MinadoFila f JOIN dbo.fn_vx_minado_filas_v2() x ON x.Tabla = f.Tabla AND x.Clave = f.Clave
            WHERE f.FilaId = @FilaId;
            EXEC dbo.sp_vx_minado_revisar_v2 @Mes = @Mes, @Silencioso = 1;
            SET @abierta = CASE WHEN EXISTS (SELECT 1 FROM v2.MinadoError WHERE ErrorId = @ErrorId AND Estado = 'ABIERTO') THEN 1 ELSE 0 END;
            UPDATE v2.MinadoError SET Usuario = @Usuario, Accion = 'CAMBIAR_FECHA', ValorAnterior = @ant, ValorNuevo = @nue WHERE ErrorId = @ErrorId;
            IF @propia = 1 COMMIT TRANSACTION;
            SET @Ok = 1;
            SET @Mensaje = CASE WHEN @abierta = 0 THEN CONCAT(N'Fecha cambiada (', @Columna, N': ', @ant, N' a ', @nue, N'); el error quedó corregido.')
                                ELSE CONCAT(N'Fecha cambiada (', @Columna, N': ', @ant, N' a ', @nue, N'), pero el error sigue abierto.') END;
        END

        -- =============================================================== ELIMINAR
        ELSE IF @Accion = 'ELIMINAR'
        BEGIN
            IF @pred IS NULL BEGIN SET @Mensaje = CONCAT(N'La tabla ', @Tabla, N' no admite borrar filas desde el registro del minado.'); GOTO Salir; END
            DECLARE @trg SYSNAME = CASE WHEN dbo.fn_vx_modo_demo_v2() = 1 THEN NULL
                                ELSE (SELECT TOP (1) t.name FROM sys.triggers t JOIN sys.trigger_events te ON te.object_id = t.object_id
                                      WHERE t.parent_id = @obj AND te.type_desc = N'DELETE' AND t.is_disabled = 0 ORDER BY t.name) END;
            IF @trg IS NOT NULL
            BEGIN
                SET @Mensaje = CONCAT(N'La tabla ', @Tabla, N' está protegida por el disparador ', @trg, N' (modo demo apagado: no se borra, no se toca el disparador). Use CANCELAR para aceptar el error.');
                GOTO Salir;
            END
            DECLARE @sqlb NVARCHAR(MAX), @errn INT = 0, @errm NVARCHAR(400) = NULL, @borradas INT = 0;
            -- XACT_ABORT OFF dentro del lote para poder devolver el error de una clave foranea (dependientes) sin perder la transaccion
            SET @sqlb = N'SET XACT_ABORT OFF; BEGIN TRY DELETE FROM v2.' + QUOTENAME(@Tabla) + N' WHERE ' + @pred
                      + N'; SET @borradas = @@ROWCOUNT; END TRY BEGIN CATCH SET @errn = ERROR_NUMBER(); SET @errm = LEFT(ERROR_MESSAGE(), 400); END CATCH';

            IF @propia = 1 BEGIN TRANSACTION; ELSE SAVE TRANSACTION sp_vx_minado_accion_v2; SET @tx = 1;
            EXEC sys.sp_executesql @sqlb, N'@clave VARCHAR(100), @borradas INT OUTPUT, @errn INT OUTPUT, @errm NVARCHAR(400) OUTPUT',
                 @clave = @Clave, @borradas = @borradas OUTPUT, @errn = @errn OUTPUT, @errm = @errm OUTPUT;
            IF @errn <> 0
            BEGIN
                -- Un disparador (THROW) condena la transaccion (XACT_STATE -1): solo cabe revertirla entera
                IF XACT_STATE() = -1 ROLLBACK TRANSACTION;
                ELSE IF @propia = 1 ROLLBACK TRANSACTION;
                ELSE ROLLBACK TRANSACTION sp_vx_minado_accion_v2;
                SET @tx = 0;
                SET @Mensaje = CASE WHEN @errn = 547 THEN CONCAT(N'La fila ', @Tabla, N' ', @Clave, N' tiene filas dependientes; no se borra. ', @errm)
                                    ELSE CONCAT(N'No se pudo borrar (error ', @errn, N'): ', @errm) END;
                GOTO Salir;
            END
            SET @ant = LEFT(CONCAT(@Tabla, N' ', @Clave), 400);
            SET @nue = N'(eliminada)';
            UPDATE v2.MinadoError SET Estado = 'ELIMINADO', Resuelto = @ahora, Usuario = @Usuario, Accion = 'ELIMINAR', ValorAnterior = @ant, ValorNuevo = @nue
            WHERE FilaId = @FilaId AND Estado = 'ABIERTO';
            UPDATE v2.MinadoFila SET Estado = 'ELIMINADA' WHERE FilaId = @FilaId;
            IF @propia = 1 COMMIT TRANSACTION;
            SET @Ok = 1; SET @Mensaje = CASE WHEN @borradas = 0 THEN N'La fila ya no existía; quedó marcada como eliminada.' ELSE N'Fila borrada de la tabla origen.' END;
        END

        -- =============================================================== CORRER
        ELSE IF @Accion = 'CORRER'
        BEGIN
            DECLARE @r1 DATETIME2(0), @r2 DATETIME2(0), @inv SMALLINT = NULL, @proc NVARCHAR(100) = NULL, @esAviso BIT = 0;
            IF @pred IS NULL OR @Tabla NOT IN ('SesionesMarcha', 'CambiosEstado', 'Paros', 'EventosRed', 'ProduccionLotes')
            BEGIN SET @Mensaje = CONCAT(N'La tabla ', @Tabla, N' no tiene un procedimiento normal asociado; use CAMBIAR_FECHA, CANCELAR o ELIMINAR.'); GOTO Salir; END

            -- Ventana de la fila (se lee por la clave; solo tablas de la lista de arriba)
            IF @Tabla = 'SesionesMarcha'
                SELECT @inv = s.inversor_num, @r1 = DATEADD(HOUR, -1, s.inicio), @r2 = DATEADD(HOUR, 1, ISNULL(s.fin, s.inicio))
                FROM v2.SesionesMarcha s WHERE CONVERT(VARCHAR(100), s.sesion_id) = @Clave;
            ELSE IF @Tabla = 'CambiosEstado'
            BEGIN
                -- solo los avisos de lecturas sin identificar (antes AvisosLecturasSinIdentificar) tenian procedimiento asociado
                SELECT @inv = a.inversor_num, @r1 = DATEADD(HOUR, -1, a.desde), @r2 = DATEADD(HOUR, 1, a.hasta), @esAviso = 1
                FROM v2.CambiosEstado a WHERE CONVERT(VARCHAR(100), a.cambio_num) = @Clave AND a.tipo = 'LECT_SIN_IDENT';
                IF @esAviso = 0 AND EXISTS (SELECT 1 FROM v2.CambiosEstado a WHERE CONVERT(VARCHAR(100), a.cambio_num) = @Clave)
                BEGIN SET @Mensaje = N'El cambio de estado no es un aviso de lecturas sin identificar: no tiene un procedimiento normal asociado; use CAMBIAR_FECHA, CANCELAR o ELIMINAR.'; GOTO Salir; END
            END
            ELSE IF @Tabla = 'Paros'
                SELECT @r1 = DATEADD(DAY, -1, p.inicio), @r2 = DATEADD(DAY, 1, ISNULL(p.fin, p.inicio)) FROM v2.Paros p WHERE CONVERT(VARCHAR(100), p.paro_id) = @Clave;
            ELSE IF @Tabla = 'EventosRed'
                SELECT @r1 = DATEADD(DAY, -1, i.inicio), @r2 = DATEADD(DAY, 1, ISNULL(i.fin, i.inicio)) FROM v2.EventosRed i WHERE CONVERT(VARCHAR(100), i.evento_red_id) = @Clave;
            ELSE
                SET @r1 = CAST(@ini AS DATETIME2(0));
            IF @r1 IS NULL BEGIN SET @Mensaje = CONCAT(N'La fila ', @Tabla, N' ', @Clave, N' ya no existe; no hay qué correr.'); GOTO Salir; END

            -- Procedimiento normal _v2 (maneja su propia transaccion)
            IF @Tabla = 'SesionesMarcha' OR @esAviso = 1
            BEGIN
                EXEC dbo.sp_vx_huerfanas_reatribuir_v2 @inversor_num = @inv, @silencioso = 1;
                IF @Tabla = 'SesionesMarcha' EXEC dbo.sp_vx_sesiones_revisar_v2 @desde = @r1, @hasta = @r2, @inversor_num = @inv;
                SET @proc = N'sp_vx_huerfanas_reatribuir_v2';
            END
            ELSE IF @Tabla = 'Paros'
            BEGIN
                DECLARE @inst3 DATETIME2(3) = @fin;
                EXEC dbo.sp_vx_paros_revisar_v2 @desde = @r1, @hasta = @r2, @instante = @inst3;
                SET @proc = N'sp_vx_paros_revisar_v2';
            END
            ELSE IF @Tabla = 'EventosRed'
            BEGIN
                EXEC dbo.sp_vx_interrupciones_revisar_v2 @desde = @r1, @hasta = @r2, @silencioso = 1;
                SET @proc = N'sp_vx_interrupciones_revisar_v2';
            END
            ELSE
            BEGIN
                DECLARE @inst3b DATETIME2(3) = @fin;
                EXEC dbo.sp_vx_lotes_vencer_v2 @instante = @inst3b;
                SET @proc = N'sp_vx_lotes_vencer_v2';
            END

            -- Anotacion y nueva revision en una transaccion propia
            IF @propia = 1 BEGIN TRANSACTION; ELSE SAVE TRANSACTION sp_vx_minado_accion_v2; SET @tx = 1;
            EXEC dbo.sp_vx_minado_revisar_v2 @Mes = @Mes, @Silencioso = 1;
            SET @abierta = CASE WHEN EXISTS (SELECT 1 FROM v2.MinadoError WHERE ErrorId = @ErrorId AND Estado = 'ABIERTO') THEN 1 ELSE 0 END;
            UPDATE v2.MinadoError SET Usuario = @Usuario, Accion = 'CORRER', ValorAnterior = LEFT(@proc, 400), ValorNuevo = LEFT(CASE WHEN @abierta = 0 THEN N'corregido' ELSE N'sigue abierto' END, 400)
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
        ELSE IF XACT_STATE() = 1 AND @propia = 0 AND @tx = 1 ROLLBACK TRANSACTION sp_vx_minado_accion_v2;
        SET @Ok = 0;
        SET @Mensaje = LEFT(CONCAT(N'Falló la acción ', @Accion, N': ', ERROR_MESSAGE(), CASE WHEN @condenada = 1 THEN N' (se revirtió la transacción)' ELSE N'' END), 400);
    END CATCH

Salir:
    IF @Silencioso = 0 SELECT @ErrorId AS ErrorId, @Accion AS Accion, @Ok AS Ok, @Mensaje AS Mensaje;
END
GO
SET NOEXEC OFF;
GO
