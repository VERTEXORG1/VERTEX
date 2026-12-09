SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- V033__registro_minado.sql   (F07 / S3, registro del minado, 10/12/2026)
-- Cada fila que inyecta el minado queda indexada y las revisiones marcan el error POR FILA, sin detenerse.
--   MinadoCorrida  una corrida de indexado por bloque y mes (Mes 'AAAA-MM').
--   MinadoFila     una fila por fila inyectada (Tabla + Clave = valor de la PK en texto, compuesta separada por '|').
--                  Las lecturas de 5 min NO se indexan fila a fila: se indexa un lote de captura (PaquetesAdquisicion).
--   MinadoChequeo  catalogo de chequeos (que significa, por que pasa, accion sugerida). Se siembra aqui (MERGE).
--   MinadoError    un error por fila mala y chequeo (detalle con los valores concretos); su ciclo de vida:
--                  ABIERTO -> CORREGIDO (la revision ya no lo ve) | CANCELADO (se acepta) | ELIMINADO (se borro la fila).
-- Procedimientos (R__): sp_vx_minado_indexar, sp_vx_minado_revisar, sp_vx_minado_accion y fn_vx_minado_filas.
-- Horas en UTC (hora Colombia = UTC-5). Aditiva e idempotente. NO inserta en schema_migrations.
-- Reversa: scripts/30_revertir_V033.sql.
-- ============================================================
SET NOCOUNT ON;
GO

IF OBJECT_ID('dbo.MinadoCorrida', 'U') IS NULL
BEGIN
    SET XACT_ABORT ON;
    BEGIN TRANSACTION;
    CREATE TABLE dbo.MinadoCorrida (
        CorridaId INT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_MinadoCorrida PRIMARY KEY,
        Bloque    NVARCHAR(40)  NOT NULL,
        Mes       CHAR(7)       NOT NULL,                  -- 'AAAA-MM'
        Guion     NVARCHAR(100) NULL,
        Inicio    DATETIME2(3)  NOT NULL CONSTRAINT DF_MinadoCorrida_ini DEFAULT SYSUTCDATETIME(),
        Fin       DATETIME2(3)  NULL,
        Estado    VARCHAR(10)   NOT NULL CONSTRAINT DF_MinadoCorrida_est DEFAULT 'EN_CURSO',
        Nota      NVARCHAR(400) NULL,
        CONSTRAINT CK_MinadoCorrida_mes CHECK (Mes LIKE '[0-9][0-9][0-9][0-9]-[01][0-9]'),
        CONSTRAINT CK_MinadoCorrida_est CHECK (Estado IN ('EN_CURSO', 'COMPLETA', 'ERROR')),
        CONSTRAINT CK_MinadoCorrida_fin CHECK (Fin IS NULL OR Fin >= Inicio)
    );
    CREATE INDEX IX_MinadoCorrida_mes ON dbo.MinadoCorrida (Mes, CorridaId);
    COMMIT TRANSACTION;
    PRINT '++ Tabla MinadoCorrida creada.';
END
GO

IF OBJECT_ID('dbo.MinadoFila', 'U') IS NULL
BEGIN
    SET XACT_ABORT ON;
    BEGIN TRANSACTION;
    CREATE TABLE dbo.MinadoFila (
        FilaId     BIGINT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_MinadoFila PRIMARY KEY,
        CorridaId  INT           NOT NULL CONSTRAINT FK_MinadoFila_corrida REFERENCES dbo.MinadoCorrida (CorridaId),
        Tabla      SYSNAME       NOT NULL,
        Clave      NVARCHAR(100) NOT NULL,                  -- PK de la fila origen en texto; compuesta separada por '|'
        NumFila    INT           NOT NULL,                  -- orden dentro de la corrida y la tabla
        FechaDato  DATETIME2(3)  NULL,                      -- fecha propia del dato (UTC)
        Estado     VARCHAR(10)   NOT NULL CONSTRAINT DF_MinadoFila_est DEFAULT 'OK',
        CONSTRAINT CK_MinadoFila_est CHECK (Estado IN ('OK', 'ERROR', 'CORREGIDA', 'CANCELADA', 'ELIMINADA'))
    );
    CREATE UNIQUE INDEX UX_MinadoFila_tabla_clave ON dbo.MinadoFila (Tabla, Clave);
    CREATE INDEX IX_MinadoFila_corrida ON dbo.MinadoFila (CorridaId, Tabla, NumFila);
    COMMIT TRANSACTION;
    PRINT '++ Tabla MinadoFila creada.';
END
GO

IF OBJECT_ID('dbo.MinadoChequeo', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.MinadoChequeo (
        Codigo         VARCHAR(40)   NOT NULL CONSTRAINT PK_MinadoChequeo PRIMARY KEY,
        Tabla          SYSNAME       NOT NULL,                -- '*' = varias tablas
        Descripcion    NVARCHAR(200) NOT NULL,
        Explicacion    NVARCHAR(MAX) NOT NULL,                -- que significa y por que pasa
        AccionSugerida VARCHAR(20)   NOT NULL,
        Activo         BIT           NOT NULL CONSTRAINT DF_MinadoChequeo_act DEFAULT 1,
        CONSTRAINT CK_MinadoChequeo_acc CHECK (AccionSugerida IN ('CAMBIAR_FECHA', 'CORRER', 'CANCELAR', 'ELIMINAR'))
    );
    PRINT '++ Tabla MinadoChequeo creada.';
END
GO

IF OBJECT_ID('dbo.MinadoError', 'U') IS NULL
BEGIN
    SET XACT_ABORT ON;
    BEGIN TRANSACTION;
    CREATE TABLE dbo.MinadoError (
        ErrorId       BIGINT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_MinadoError PRIMARY KEY,
        FilaId        BIGINT        NOT NULL CONSTRAINT FK_MinadoError_fila REFERENCES dbo.MinadoFila (FilaId),
        Codigo        VARCHAR(40)   NOT NULL CONSTRAINT FK_MinadoError_chequeo REFERENCES dbo.MinadoChequeo (Codigo),
        Detalle       NVARCHAR(400) NOT NULL,                 -- con los valores concretos
        Estado        VARCHAR(10)   NOT NULL CONSTRAINT DF_MinadoError_est DEFAULT 'ABIERTO',
        Creado        DATETIME2(3)  NOT NULL CONSTRAINT DF_MinadoError_creado DEFAULT SYSUTCDATETIME(),
        Resuelto      DATETIME2(3)  NULL,
        Usuario       NVARCHAR(100) NULL,
        Accion        VARCHAR(20)   NULL,
        ValorAnterior NVARCHAR(400) NULL,
        ValorNuevo    NVARCHAR(400) NULL,
        CONSTRAINT CK_MinadoError_est CHECK (Estado IN ('ABIERTO', 'CORREGIDO', 'CANCELADO', 'ELIMINADO')),
        CONSTRAINT CK_MinadoError_acc CHECK (Accion IS NULL OR Accion IN ('CAMBIAR_FECHA', 'CORRER', 'CANCELAR', 'ELIMINAR', 'AUTOMATICA')),
        CONSTRAINT CK_MinadoError_res CHECK ((Estado = 'ABIERTO' AND Resuelto IS NULL) OR (Estado <> 'ABIERTO' AND Resuelto IS NOT NULL))
    );
    -- Un solo error abierto por fila y chequeo
    CREATE UNIQUE INDEX UX_MinadoError_abierto ON dbo.MinadoError (FilaId, Codigo) WHERE Estado = 'ABIERTO';
    CREATE INDEX IX_MinadoError_fila ON dbo.MinadoError (FilaId, Codigo, Estado);
    CREATE INDEX IX_MinadoError_estado ON dbo.MinadoError (Estado, Codigo);
    COMMIT TRANSACTION;
    PRINT '++ Tabla MinadoError creada.';
END
GO

-- ---------- Catalogo de chequeos (siembra; el MERGE no toca la columna Activo de los que ya existen) ----------
SET XACT_ABORT ON;
BEGIN TRANSACTION;
MERGE dbo.MinadoChequeo AS d
USING (VALUES
 ('FECHA_NULA', N'*', N'La fecha propia del dato está vacía', N'La fila indexada ya no tiene la columna de fecha que la ubica en el mes (por ejemplo inicio o desde). Pasa si el guion inyectó la fila sin hora o si alguien la borró a mano. Sin fecha no se sabe a qué mes pertenece.', 'CAMBIAR_FECHA'),
 ('FECHA_FUERA_MES', N'*', N'La fecha del dato cae fuera del mes de la corrida', N'La fila se indexó dentro de un mes, pero su fecha actual quedó antes del primer instante o después del último (mes de Colombia, UTC-5). Pasa por un desborde de hora (UTC contra hora local) o una edición posterior.', 'CAMBIAR_FECHA'),
 ('FILA_ORIGEN_DESAPARECIDA', N'*', N'La fila indexada ya no existe en su tabla', N'El registro del minado apunta a una fila que se borró de la tabla origen sin pasar por la acción ELIMINAR. Pasa si se limpió la tabla a mano o se rehízo la base.', 'CANCELAR'),
 ('REVISION_FALLIDA', N'*', N'Un chequeo no pudo correr', N'Un chequeo de la revisión terminó con error (columna renombrada, bloqueo, tabla ausente). La revisión sigue con los demás; el detalle trae el mensaje. Se cierra solo cuando el chequeo vuelve a correr bien.', 'CANCELAR'),
 ('SESION_FIN_INVALIDO', N'SesionesMarcha', N'Sesión de marcha con fin antes del inicio o cerrada sin fin', N'Una sesión no cerrada (estado distinto de ABIERTA) debe tener fin y el fin no puede ser anterior al inicio. Pasa por un cierre mal derivado de las lecturas de 5 min o una hora editada.', 'CAMBIAR_FECHA'),
 ('SESION_SOLAPADA', N'SesionesMarcha', N'Dos sesiones de la misma toma e inversor se solapan en el tiempo', N'Un inversor en una toma solo puede estar en una sesión a la vez. Pasa si la revisión de sesiones se corrió con rangos distintos y partió dos veces la misma marcha.', 'CORRER'),
 ('SESION_HUERFANA_SIN_REATRIBUIR', N'SesionesMarcha', N'Sesión huérfana sin resolver', N'La sesión quedó sin equipo (HUERFANA) y nadie la asoció ni la descartó. Desde la regla de sonda (V032), cuando una sonda identifica el equipo las huérfanas anteriores pasan solas; si sigue aquí, esa sonda aún no apareció o no se re-atribuyó.', 'CORRER'),
 ('AVISO_LECTURAS_SIN_IDENTIFICAR', N'AvisosLecturasSinIdentificar', N'Aviso de lecturas sin sonda todavía activo', N'Hay ventanas de un inversor sin equipo (sin sonda que lo identifique) y el aviso de la caja sigue ACTIVO. Se resuelve cuando una sonda identifica el equipo y se re-atribuyen las ventanas.', 'CORRER'),
 ('PARO_FIN_INVALIDO', N'Paros', N'Paro con fin anterior al inicio', N'El fin de un paro no puede ser anterior a su inicio. Pasa por un paro derivado de huecos entre sesiones con horas cruzadas.', 'CORRER'),
 ('PARO_SIN_FIN', N'Paros', N'Paro de más de un día sin fin', N'Un paro empezó antes del último día del mes y no tiene fin. Es normal solo si el equipo sigue parado al terminar el mes; si volvió a marchar, la revisión de paros no lo cerró.', 'CORRER'),
 ('PARO_SIN_CAUSA', N'Paros', N'Paro confirmado sin causa', N'Un paro CONFIRMADO debe tener causa. Pasa si se confirmó con la sugerida y la sugerida estaba vacía.', 'CANCELAR'),
 ('PARO_DESCARTADO_SIN_NOTA', N'Paros', N'Paro descartado sin nota de descarte', N'Descartar un paro exige nota para poder auditar el descarte. Pasa si el guion descartó sin pasar la nota.', 'CANCELAR'),
 ('PARO_CLASIFICADO_ANTES_DEL_FIN', N'Paros', N'Paro clasificado antes de que terminara', N'La clasificación retroactiva debe ser posterior al fin (o al inicio si no tiene fin). Una clasificación anterior indica una hora de clasificación mal calculada.', 'CAMBIAR_FECHA'),
 ('INTERRUPCION_FIN_INVALIDO', N'InterrupcionesEnergiaRed', N'Interrupción con fin vacío o anterior al inicio', N'Toda interrupción registrada tiene fin (es el regreso de las lecturas) y no puede ser anterior al inicio. Pasa si el hueco se derivó con una ventana de vuelta mal leída.', 'CAMBIAR_FECHA'),
 ('INTERRUPCION_SIN_RESOLVER', N'InterrupcionesEnergiaRed', N'Interrupción de energía o nodo sin resolver', N'Falta la causa y quien la resolvió. En la demo algunas quedan así a propósito (SIN_DATOS); si no es el caso, falta resolverla desde la Bandeja.', 'CANCELAR'),
 ('RED_LOCAL_SIN_CAUSA', N'InterrupcionesEnergiaRed', N'Interrupción RED_LOCAL sin causa', N'Las caídas de la red local (wifi de la planta) deben quedar con causa (SIN_SENAL_WIFI u otra). Pasa si la interrupción se derivó pero nadie la resolvió.', 'CANCELAR'),
 ('INTERRUPCION_DURACION_INCOHERENTE', N'InterrupcionesEnergiaRed', N'La duración guardada no coincide con inicio y fin', N'duracion_min debe ser el tiempo entre inicio y fin (diferencia de más de un minuto marca el error). Pasa si se editó una de las horas sin recalcular.', 'CORRER'),
 ('BAJON_FIN_INVALIDO', N'EventosTension', N'Bajón de tensión con fin vacío o anterior al inicio', N'Un bajón registrado debe tener fin posterior al inicio. Pasa por una hora de vuelta mal derivada.', 'CAMBIAR_FECHA'),
 ('BAJON_SIN_RESOLVER', N'EventosTension', N'Bajón de tensión sin resolver', N'Falta la causa del bajón y quien lo resolvió. En la demo se deja uno sin resolver a propósito.', 'CANCELAR'),
 ('LOTE_FECHAS_INVERTIDAS', N'ProduccionLotes', N'Lote con fin anterior al inicio', N'Alguna pareja de fechas del lote (programada, vigente o real) tiene el fin antes del inicio. Pasa por una hora corrida a la zona horaria equivocada.', 'CAMBIAR_FECHA'),
 ('LOTE_SIN_CIERRE', N'ProduccionLotes', N'Lote terminado sin cierre', N'Un lote TERMINADO debe tener fin real y su fila en ProduccionLoteCierre. Pasa si el cierre del bloque de producción aún no se corrió o falló.', 'CANCELAR'),
 ('LOTE_VENCIDO_SIN_CERRAR', N'ProduccionLotes', N'Lote programado cuyo fin ya pasó', N'Un lote sigue PROGRAMADO aunque su fin vigente cayó antes de terminar el mes. El procedimiento de vencimiento lo cierra de forma encadenada.', 'CORRER'),
 ('TRAMO_FECHAS_INVERTIDAS', N'ProduccionTramos', N'Tramo de producción con fin antes del inicio', N'El fin real del tramo es anterior a su inicio real, o el tramo tiene cierre sin fin. Pasa por horas de clic mal convertidas.', 'CAMBIAR_FECHA'),
 ('TRAMO_SIN_CIERRE', N'ProduccionTramos', N'Tramo de producción sin fin', N'El tramo empezó antes del último día del mes y no tiene fin real. Pasa si el lote no se cerró.', 'CANCELAR'),
 ('TRAMO_SOLAPADO', N'ProduccionTramos', N'Dos tramos de la misma línea se solapan', N'Una línea solo produce un tramo a la vez. Pasa si el fin de un tramo quedó después del inicio del siguiente.', 'CAMBIAR_FECHA'),
 ('CALENDARIO_FECHAS_INVERTIDAS', N'CalendarioLineas', N'Periodo de calendario con hasta no posterior a desde', N'Un periodo debe terminar después de empezar. La tabla lo impide; si aparece, vino de un cambio de esquema.', 'CAMBIAR_FECHA'),
 ('CALENDARIO_SOLAPADO', N'CalendarioLineas', N'Dos periodos de la misma línea se solapan', N'El calendario de una línea no puede tener dos periodos a la vez (el guardado los parte). Pasa si se inyectó directo.', 'CAMBIAR_FECHA'),
 ('INTERVENCION_FECHAS_INVERTIDAS', N'IntervencionesMantenimiento', N'Orden de mantenimiento con fecha fin o regreso antes del inicio', N'fecha_fin anterior a fecha_inicio, o regreso_en anterior a retirado_en. Pasa por una hora de la orden SAP mal convertida.', 'CAMBIAR_FECHA'),
 ('INTERVENCION_CERRADA_SIN_FIN', N'IntervencionesMantenimiento', N'Orden cerrada sin fecha de fin', N'Una orden CERRADA debe tener fecha_fin. Pasa si se cerró desde la carga SAP sin fecha.', 'CAMBIAR_FECHA'),
 ('INTERVENCION_CORRECTIVA_SIN_CAUSA', N'IntervencionesMantenimiento', N'Correctivo sin causa', N'Un mantenimiento correctivo se clasifica con una causa (paro o falla). Pasa si la orden se cargó sin clasificar.', 'CANCELAR'),
 ('PROGRAMA_SIN_CONFIRMAR', N'ProgramasMensuales', N'Programa mensual sin confirmar', N'El programa de producción del mes quedó cargado pero no confirmado, y los lotes dependen de él.', 'CANCELAR'),
 ('EVENTO_FALLA_SIN_CODIGO', N'EventosInversor', N'Evento FALLA sin código de falla', N'Una falla del inversor debe traer su código del catálogo. Pasa si el código leído no está en CodigosFallaInversor.', 'CANCELAR'),
 ('LOTE_CAPTURA_SIN_REGISTRO', N'PaquetesAdquisicion', N'Lote de captura sin registro original o no procesado', N'El lote debe tener su registro original (con las lecturas comprimidas), registros mayores que cero y estado PROCESADO. Un lote vacío no aporta lecturas.', 'ELIMINAR')
) AS s (Codigo, Tabla, Descripcion, Explicacion, AccionSugerida)
ON d.Codigo = s.Codigo
WHEN MATCHED THEN UPDATE SET Tabla = s.Tabla, Descripcion = s.Descripcion, Explicacion = s.Explicacion, AccionSugerida = s.AccionSugerida
WHEN NOT MATCHED THEN INSERT (Codigo, Tabla, Descripcion, Explicacion, AccionSugerida, Activo)
    VALUES (s.Codigo, s.Tabla, s.Descripcion, s.Explicacion, s.AccionSugerida, 1);
COMMIT TRANSACTION;
PRINT '++ Catálogo MinadoChequeo sembrado.';
GO

-- ============================================================
-- INTERRUPTOR DE MODO DEMO SIN SELLOS (dec. 115)  [pasado a la V033 por el orquestador]
--   Clave MODO_DEMO_SIN_SELLO = 1 en ConfiguracionSistema y dbo.fn_vx_modo_demo() (bit).
--   Los disparadores de «no borrar», «inalterable», «inmutable» y «solo insertar» se recrean (CREATE OR ALTER, no se borra ninguno):
--     modo demo = 1  -> dejan pasar la operacion (los INSTEAD OF ejecutan el DELETE / UPDATE real sobre deleted / inserted por la PK;
--                       los AFTER UPDATE salen sin validar);
--     modo demo = 0  -> mismo comportamiento de antes (mismo THROW).
--   Se apaga con: UPDATE dbo.ConfiguracionSistema SET valor = N'0' WHERE clave = 'MODO_DEMO_SIN_SELLO'.
--   NO se tocan (no son de proteccion): TR_Auditoria_clasificar, TR_LectInv_EstadoPendiente, TR_Mediciones_EstadoPendiente,
--   TR_EquiposCero_insertar, TR_CortesVista_insert, TR_IntFun_congelada (tabla congelada por diseno) y TR_CortesVista_no_borrar
--   (sobre la vista CortesEnergia: borrar en la vista sigue bloqueado; la tabla InterrupcionesEnergiaRed si deja borrar en modo demo).
-- ============================================================
IF NOT EXISTS (SELECT 1 FROM dbo.ConfiguracionSistema WHERE clave = 'MODO_DEMO_SIN_SELLO')
    INSERT INTO dbo.ConfiguracionSistema (clave, valor, descripcion, solo_lectura)
    VALUES ('MODO_DEMO_SIN_SELLO', N'1',
            N'Modo demo sin sellos (dec. 115): 1 = los disparadores de no borrar / inalterable / solo insertar dejan pasar; 0 = bloquean como en produccion. No se borran tablas ni disparadores.', 0);
GO

CREATE OR ALTER FUNCTION dbo.fn_vx_modo_demo ()
RETURNS BIT
AS
BEGIN
    RETURN CASE WHEN EXISTS (SELECT 1 FROM dbo.ConfiguracionSistema WHERE clave = 'MODO_DEMO_SIN_SELLO' AND valor = N'1') THEN CAST(1 AS BIT) ELSE CAST(0 AS BIT) END;
END;
GO

IF OBJECT_ID(N'dbo.ArchivosMensuales', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_ArchMes_no_borrar ON dbo.ArchivosMensuales INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo() = 1
    BEGIN
        DELETE x FROM dbo.ArchivosMensuales x JOIN deleted d ON x.[archivo_id] = d.[archivo_id];
        RETURN;
    END;
    THROW 50400, N''Los archivos mensuales no se borran: son la fuente fiel del detalle de 5 minutos.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.AsignacionNodoCaja', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_AsigNC_no_borrar ON dbo.AsignacionNodoCaja INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo() = 1
    BEGIN
        DELETE x FROM dbo.AsignacionNodoCaja x JOIN deleted d ON x.[asignacion_id] = d.[asignacion_id];
        RETURN;
    END;
    THROW 50400, N''El historial de nodos por caja no se borra.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.AsignacionSondaCero', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_AsigSC_no_borrar ON dbo.AsignacionSondaCero INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo() = 1
    BEGIN
        DELETE x FROM dbo.AsignacionSondaCero x JOIN deleted d ON x.[asignacion_id] = d.[asignacion_id];
        RETURN;
    END;
    THROW 50400, N''El historial de asignaciones de sondas no se borra.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.CajasInversores', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_Cajas_no_borrar ON dbo.CajasInversores INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo() = 1
    BEGIN
        DELETE x FROM dbo.CajasInversores x JOIN deleted d ON x.[caja_id] = d.[caja_id];
        RETURN;
    END;
    THROW 50400, N''Una caja no se borra: se apaga.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.CalendarioLineas', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_CalLin_no_borrar ON dbo.CalendarioLineas INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo() = 1
    BEGIN
        DELETE x FROM dbo.CalendarioLineas x JOIN deleted d ON x.[cal_id] = d.[cal_id];
        RETURN;
    END;
    THROW 50400, N''El calendario de lineas no se borra.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.CambiosEstado', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_CambEst_no_borrar ON dbo.CambiosEstado INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo() = 1
    BEGIN
        DELETE x FROM dbo.CambiosEstado x JOIN deleted d ON x.[cambio_id] = d.[cambio_id];
        RETURN;
    END;
    THROW 50400, N''El historial de cambios de estado no se borra.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.CopiasArchivoMensual', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_CopiaArch_no_borrar ON dbo.CopiasArchivoMensual INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo() = 1
    BEGIN
        DELETE x FROM dbo.CopiasArchivoMensual x JOIN deleted d ON x.[copia_id] = d.[copia_id];
        RETURN;
    END;
    THROW 50400, N''El registro de copias no se borra: se verifica de nuevo.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.CortesEnergia_V013', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_Cortes_no_borrar ON dbo.CortesEnergia_V013 INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo() = 1
    BEGIN
        DELETE x FROM dbo.CortesEnergia_V013 x JOIN deleted d ON x.[corte_id] = d.[corte_id];
        RETURN;
    END;
    THROW 50400, N''El historial de cortes de energia no se borra.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.EquipoComponenteHistorial', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_EqComp_no_borrar ON dbo.EquipoComponenteHistorial INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo() = 1
    BEGIN
        DELETE x FROM dbo.EquipoComponenteHistorial x JOIN deleted d ON x.[hist_id] = d.[hist_id];
        RETURN;
    END;
    THROW 50400, N''El historial de componentes por equipo no se borra.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.EquipoRolHistorial', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_EqRol_no_borrar ON dbo.EquipoRolHistorial INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo() = 1
    BEGIN
        DELETE x FROM dbo.EquipoRolHistorial x JOIN deleted d ON x.[rol_hist_id] = d.[rol_hist_id];
        RETURN;
    END;
    THROW 50400, N''El historial de roles de equipo no se borra.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.EventosInversor', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_EvInv_no_borrar ON dbo.EventosInversor INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo() = 1
    BEGIN
        DELETE x FROM dbo.EventosInversor x JOIN deleted d ON x.[evento_id] = d.[evento_id];
        RETURN;
    END;
    THROW 50400, N''Los eventos del inversor no se borran.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.EventosTension', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_EvTens_no_borrar ON dbo.EventosTension INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo() = 1
    BEGIN
        DELETE x FROM dbo.EventosTension x JOIN deleted d ON x.[evento_id] = d.[evento_id];
        RETURN;
    END;
    THROW 50400, N''El historial de bajones de tension no se borra.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.InterrupcionesEnergiaRed', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_Interr_no_borrar ON dbo.InterrupcionesEnergiaRed INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo() = 1
    BEGIN
        DELETE x FROM dbo.InterrupcionesEnergiaRed x JOIN deleted d ON x.[interrupcion_id] = d.[interrupcion_id];
        RETURN;
    END;
    THROW 50400, N''El historial de interrupciones de energia y red no se borra.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.Inversores', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_Inversores_no_borrar ON dbo.Inversores INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo() = 1
    BEGIN
        DELETE x FROM dbo.Inversores x JOIN deleted d ON x.[inversor_id] = d.[inversor_id];
        RETURN;
    END;
    THROW 50400, N''Un inversor no se borra.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.ProduccionLoteCierre', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_LoteCierre_inmutable ON dbo.ProduccionLoteCierre INSTEAD OF UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo() = 1
    BEGIN
        IF EXISTS (SELECT 1 FROM inserted)
            UPDATE x SET [corrige_motivo] = i.[corrige_motivo],
                [m2_censado_primera] = i.[m2_censado_primera],
                [m2_censado_segunda] = i.[m2_censado_segunda],
                [m2_censado_tercera] = i.[m2_censado_tercera],
                [m2_censado_rotura] = i.[m2_censado_rotura],
                [m2_digitado_primera] = i.[m2_digitado_primera],
                [m2_digitado_segunda] = i.[m2_digitado_segunda],
                [m2_digitado_tercera] = i.[m2_digitado_tercera],
                [m2_digitado_rotura] = i.[m2_digitado_rotura],
                [kwh_ceros] = i.[kwh_ceros],
                [horas_marcha_ceros] = i.[horas_marcha_ceros],
                [ceros_usados] = i.[ceros_usados],
                [nota] = i.[nota],
                [cerrado_por] = i.[cerrado_por],
                [cerrado_en] = i.[cerrado_en]
            FROM dbo.ProduccionLoteCierre x JOIN inserted i ON x.[lote_id] = i.[lote_id] AND x.[version] = i.[version];
        ELSE
            DELETE x FROM dbo.ProduccionLoteCierre x JOIN deleted d ON x.[lote_id] = d.[lote_id] AND x.[version] = d.[version];
        RETURN;
    END;
    THROW 50400, N''El cierre del lote es inmutable: una correccion es una version nueva con su motivo.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.MapaRegistrosInversor', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_MapaReg_no_borrar ON dbo.MapaRegistrosInversor INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo() = 1
    BEGIN
        DELETE x FROM dbo.MapaRegistrosInversor x JOIN deleted d ON x.[mapa_id] = d.[mapa_id];
        RETURN;
    END;
    THROW 50400, N''El mapa de registros no se borra: se cierra su vigencia.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.Nodos', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_Nodos_no_borrar ON dbo.Nodos INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo() = 1
    BEGIN
        DELETE x FROM dbo.Nodos x JOIN deleted d ON x.[nodo_id] = d.[nodo_id];
        RETURN;
    END;
    THROW 50400, N''Un nodo no se borra: se retira de su caja.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.ParametrosHistorial', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_ParamHist_no_borrar ON dbo.ParametrosHistorial INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo() = 1
    BEGIN
        DELETE x FROM dbo.ParametrosHistorial x JOIN deleted d ON x.[param_hist_id] = d.[param_hist_id];
        RETURN;
    END;
    THROW 50400, N''El historial de parametros no se borra: se cierra su vigencia.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.Paros', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_Paros_no_borrar ON dbo.Paros INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo() = 1
    BEGIN
        DELETE x FROM dbo.Paros x JOIN deleted d ON x.[paro_id] = d.[paro_id];
        RETURN;
    END;
    THROW 50400, N''El historial de paros no se borra.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.ProduccionLoteEquipo', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_ProdLoteEq_inalterable ON dbo.ProduccionLoteEquipo INSTEAD OF UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo() = 1
    BEGIN
        IF EXISTS (SELECT 1 FROM inserted)
            UPDATE x SET [equipo_num] = i.[equipo_num],
                [linea_id] = i.[linea_id],
                [kwh] = i.[kwh],
                [seg_marcha] = i.[seg_marcha],
                [arranques] = i.[arranques],
                [ventanas] = i.[ventanas],
                [origen] = i.[origen],
                [sellado_en] = i.[sellado_en],
                [hash] = i.[hash]
            FROM dbo.ProduccionLoteEquipo x JOIN inserted i ON x.[lote_id] = i.[lote_id] AND x.[mes] = i.[mes] AND x.[equipo_id] = i.[equipo_id];
        ELSE
            DELETE x FROM dbo.ProduccionLoteEquipo x JOIN deleted d ON x.[lote_id] = d.[lote_id] AND x.[mes] = d.[mes] AND x.[equipo_id] = d.[equipo_id];
        RETURN;
    END;
    IF EXISTS (SELECT 1 FROM deleted)
        THROW 50400, N''El sello lote x equipo es inalterable: cada fila se escribe una sola vez.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.ProduccionLoteFechas', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_ProdLoteFechas_inmutable ON dbo.ProduccionLoteFechas INSTEAD OF UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo() = 1
    BEGIN
        IF EXISTS (SELECT 1 FROM inserted)
            UPDATE x SET [lote_id] = i.[lote_id],
                [campo] = i.[campo],
                [antes] = i.[antes],
                [despues] = i.[despues],
                [origen] = i.[origen],
                [fuente] = i.[fuente],
                [cambiado_por] = i.[cambiado_por],
                [motivo] = i.[motivo],
                [cambiado_en] = i.[cambiado_en]
            FROM dbo.ProduccionLoteFechas x JOIN inserted i ON x.[fecha_id] = i.[fecha_id];
        ELSE
            DELETE x FROM dbo.ProduccionLoteFechas x JOIN deleted d ON x.[fecha_id] = d.[fecha_id];
        RETURN;
    END;
    THROW 50400, N''La bitacora de fechas del lote es inmutable.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.ProduccionLotes', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_ProdLotes_no_borrar ON dbo.ProduccionLotes INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo() = 1
    BEGIN
        DELETE x FROM dbo.ProduccionLotes x JOIN deleted d ON x.[lote_id] = d.[lote_id];
        RETURN;
    END;
    THROW 50400, N''Los lotes de produccion no se borran: se cancelan.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.ProduccionTramoCajas', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_ProdTrCajas_solo_insertar ON dbo.ProduccionTramoCajas INSTEAD OF UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo() = 1
    BEGIN
        IF EXISTS (SELECT 1 FROM inserted)
            UPDATE x SET [tramo_id] = i.[tramo_id],
                [caja_id] = i.[caja_id],
                [caja_codigo] = i.[caja_codigo],
                [posicion] = i.[posicion],
                [equipo_id] = i.[equipo_id],
                [cero_codigo] = i.[cero_codigo],
                [piezas] = i.[piezas],
                [m2] = i.[m2],
                [perdida] = i.[perdida],
                [obstruido_s] = i.[obstruido_s],
                [horas] = i.[horas],
                [ah] = i.[ah],
                [kwh] = i.[kwh],
                [seg_marcha] = i.[seg_marcha],
                [arranques] = i.[arranques],
                [rol_cero] = i.[rol_cero]
            FROM dbo.ProduccionTramoCajas x JOIN inserted i ON x.[id] = i.[id];
        ELSE
            DELETE x FROM dbo.ProduccionTramoCajas x JOIN deleted d ON x.[id] = d.[id];
        RETURN;
    END;
    THROW 50400, N''La foto de cajas del tramo es inalterable.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.ProduccionTramoM2', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_ProdTrM2_solo_insertar ON dbo.ProduccionTramoM2 INSTEAD OF UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo() = 1
    BEGIN
        IF EXISTS (SELECT 1 FROM inserted)
            UPDATE x SET [m2_primera] = i.[m2_primera],
                [m2_segunda] = i.[m2_segunda],
                [m2_rotura] = i.[m2_rotura],
                [nota] = i.[nota],
                [guardado_por] = i.[guardado_por],
                [guardado_en] = i.[guardado_en],
                [m2_tercera] = i.[m2_tercera]
            FROM dbo.ProduccionTramoM2 x JOIN inserted i ON x.[tramo_id] = i.[tramo_id];
        ELSE
            DELETE x FROM dbo.ProduccionTramoM2 x JOIN deleted d ON x.[tramo_id] = d.[tramo_id];
        RETURN;
    END;
    THROW 50400, N''Los m2 del tramo ya se guardaron: solo el administrador los corrige.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.ProduccionTramos', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_ProdTramos_no_borrar ON dbo.ProduccionTramos INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo() = 1
    BEGIN
        DELETE x FROM dbo.ProduccionTramos x JOIN deleted d ON x.[tramo_id] = d.[tramo_id];
        RETURN;
    END;
    THROW 50400, N''Los tramos de produccion son inalterables: no se borran.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.ProgramaMensualHistorial', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_ProgMesHist_inmutable ON dbo.ProgramaMensualHistorial INSTEAD OF UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo() = 1
    BEGIN
        IF EXISTS (SELECT 1 FROM inserted)
            UPDATE x SET [programa_id] = i.[programa_id],
                [lote_id] = i.[lote_id],
                [cambiado_en] = i.[cambiado_en],
                [cambiado_por] = i.[cambiado_por],
                [motivo] = i.[motivo],
                [antes_json] = i.[antes_json],
                [despues_json] = i.[despues_json],
                [hash_sha256] = i.[hash_sha256]
            FROM dbo.ProgramaMensualHistorial x JOIN inserted i ON x.[hist_id] = i.[hist_id];
        ELSE
            DELETE x FROM dbo.ProgramaMensualHistorial x JOIN deleted d ON x.[hist_id] = d.[hist_id];
        RETURN;
    END;
    THROW 50400, N''La bitacora de ediciones del programa no se cambia ni se borra.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.SesionesMarcha', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_SesMar_no_borrar ON dbo.SesionesMarcha INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo() = 1
    BEGIN
        DELETE x FROM dbo.SesionesMarcha x JOIN deleted d ON x.[sesion_id] = d.[sesion_id];
        RETURN;
    END;
    THROW 50400, N''Las sesiones de marcha no se borran.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.Sondas', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_Sondas_no_borrar ON dbo.Sondas INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo() = 1
    BEGIN
        DELETE x FROM dbo.Sondas x JOIN deleted d ON x.[sonda_id] = d.[sonda_id];
        RETURN;
    END;
    THROW 50400, N''Una sonda no se borra: se da de baja.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.TomaInversorHistorial', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_TomaInv_no_borrar ON dbo.TomaInversorHistorial INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo() = 1
    BEGIN
        DELETE x FROM dbo.TomaInversorHistorial x JOIN deleted d ON x.[historial_id] = d.[historial_id];
        RETURN;
    END;
    THROW 50400, N''El historial de inversores por toma no se borra.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.UmbralesInversor', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_UmbInv_no_borrar ON dbo.UmbralesInversor INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo() = 1
    BEGIN
        DELETE x FROM dbo.UmbralesInversor x JOIN deleted d ON x.[umbral_id] = d.[umbral_id];
        RETURN;
    END;
    THROW 50400, N''El historial de umbrales no se borra: se cierra su vigencia.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.ProduccionTramos', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_ProdTramos_inalterable ON dbo.ProduccionTramos AFTER UPDATE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo() = 1 RETURN;   -- modo demo sin sellos (dec. 115)
    IF EXISTS (
        SELECT 1
        FROM deleted d
        JOIN inserted i ON i.tramo_id = d.tramo_id
        WHERE d.sellado_en IS NOT NULL
           OR i.lote_id <> d.lote_id OR i.numero <> d.numero OR i.linea <> d.linea
           OR i.formato_id <> d.formato_id OR i.area_m2 <> d.area_m2
           OR i.inicio_clic <> d.inicio_clic OR i.inicio_por <> d.inicio_por OR i.inicio_nota <> d.inicio_nota
           OR (d.inicio_real   IS NOT NULL AND (i.inicio_real   IS NULL OR i.inicio_real   <> d.inicio_real))
           OR (d.inicio_fuente IS NOT NULL AND (i.inicio_fuente IS NULL OR i.inicio_fuente <> d.inicio_fuente))
           OR (d.cierre_tipo   IS NOT NULL AND (i.cierre_tipo   IS NULL OR i.cierre_tipo   <> d.cierre_tipo))
           OR (d.cierre_clic   IS NOT NULL AND (i.cierre_clic   IS NULL OR i.cierre_clic   <> d.cierre_clic))
           OR (d.cierre_por    IS NOT NULL AND (i.cierre_por    IS NULL OR i.cierre_por    <> d.cierre_por))
           OR (d.cierre_nota   IS NOT NULL AND (i.cierre_nota   IS NULL OR i.cierre_nota   <> d.cierre_nota))
           OR (d.fin_real      IS NOT NULL AND (i.fin_real      IS NULL OR i.fin_real      <> d.fin_real))
           OR (d.fin_fuente    IS NOT NULL AND (i.fin_fuente    IS NULL OR i.fin_fuente    <> d.fin_fuente))
           OR (d.piezas_prom   IS NOT NULL AND (i.piezas_prom   IS NULL OR i.piezas_prom   <> d.piezas_prom))
           OR (d.m2_prom       IS NOT NULL AND (i.m2_prom       IS NULL OR i.m2_prom       <> d.m2_prom))
           OR (d.perdida       IS NOT NULL AND (i.perdida       IS NULL OR i.perdida       <> d.perdida))
           OR (d.obstruido_s   IS NOT NULL AND (i.obstruido_s   IS NULL OR i.obstruido_s   <> d.obstruido_s))
           OR (d.horas         IS NOT NULL AND (i.horas         IS NULL OR i.horas         <> d.horas))
           OR (d.ah            IS NOT NULL AND (i.ah            IS NULL OR i.ah            <> d.ah))
           OR (d.kwh           IS NOT NULL AND (i.kwh           IS NULL OR i.kwh           <> d.kwh))
           OR (d.hash          IS NOT NULL AND (i.hash          IS NULL OR i.hash          <> d.hash))
    )
        THROW 50400, N''Los tramos de produccion son inalterables: cada dato se escribe una sola vez.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.ProduccionLotes', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_ProdLotes_plan_inmutable ON dbo.ProduccionLotes AFTER UPDATE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo() = 1 RETURN;   -- modo demo sin sellos (dec. 115)
    IF NOT (UPDATE(producto_id) OR UPDATE(formato_id) OR UPDATE(inicio_prog) OR UPDATE(m2_necesidad) OR UPDATE(m2_stock) OR UPDATE(umbral_pct) OR UPDATE(linea) OR UPDATE(linea_id)) RETURN;
    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN deleted d ON d.lote_id = i.lote_id
        JOIN dbo.ProgramasMensuales p ON p.programa_id = d.programa_id AND p.estado = ''CONFIRMADO''
        WHERE EXISTS (SELECT i.producto_id, i.formato_id, i.inicio_prog, i.m2_necesidad, i.m2_stock, i.umbral_pct, i.linea, i.linea_id EXCEPT SELECT d.producto_id, d.formato_id, d.inicio_prog, d.m2_necesidad, d.m2_stock, d.umbral_pct, d.linea, d.linea_id)
          AND NOT (CAST(ISNULL(SESSION_CONTEXT(N''vx_programa_modificar''), 0) AS INT) = 1
                   AND NOT EXISTS (SELECT 1 FROM dbo.ProduccionLoteCierre c WHERE c.lote_id = d.lote_id))
    )
        THROW 50400, N''El programa del mes esta confirmado: producto, formato, linea, inicio, necesidad, stock y umbral solo se cambian con la edicion reautenticada.'', 1;
END;');
GO
PRINT '++ Interruptor MODO_DEMO_SIN_SELLO y 32 disparadores recreados.';
GO
