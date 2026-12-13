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
-- V054__v2_minado.sql   (F07, esquema nuevo de 66 tablas, grupo Minado: 4 tablas en el esquema v2)
-- ESCRITA, SIN APLICAR. Ejecutar solo en VERTEX_V2:
--   sqlcmd -S localhost -E -d VERTEX_V2 -I -i V054__v2_minado.sql
-- Requiere V049 (esquema v2 y v2.MapaLlaves) y V052/V053 (v2.Paquetes, v2.LecturasMedidorEnergia, v2.SesionesMarcha, v2.Paros, v2.EventosRed,
-- v2.Eventos, v2.CambiosEstado: a ellas apuntan las llaves traducidas).
-- La primera linea (:on error exit) es de sqlcmd: si un lote falla, no corre el siguiente (etapa A = DDL + copia en una transaccion; etapa B = conteos).
-- NO borra ni altera nada de dbo: copia las 4 tablas viejas de minado a v2.
--
-- MAPEO VIEJA -> NUEVA (los nombres de columna se conservan: los usan los R__*_v2 del minado; solo cambian los tipos, mas cortos)
--   MinadoCorrida (17)  -> v2.MinadoCorrida  CorridaId int -> smallint (se CONSERVAN los numeros); Inicio/Fin datetime2(7) -> (3); Bloque 40, Guion 100, Nota 400.
--   MinadoFila (48.684) -> v2.MinadoFila     FilaId bigint -> int (se CONSERVAN); Tabla sysname -> varchar(40); Clave nvarchar(200) -> varchar(100);
--                                            FechaDato datetime2(3) igual; columna NUEVA pendiente_dia3 bit (ver abajo).
--   MinadoError (253)   -> v2.MinadoError    ErrorId bigint -> int, FilaId bigint -> int (se CONSERVAN); Creado/Resuelto -> datetime2(3);
--                                            Detalle/ValorAnterior/ValorNuevo 400 (los procedimientos ya los cortan a 400); Usuario 100.
--   MinadoChequeo (34)  -> v2.MinadoChequeo  Tabla sysname -> varchar(40) traducida; Descripcion 200; Explicacion 1000; columna NUEVA pendiente_dia3 bit.
--   Las 4 tablas viejas no llevan llaves guid ni de equipo/linea/toma: la unica llave a traducir es MinadoFila.Clave (y su Tabla).
--
-- TRADUCCION DE MinadoFila.Tabla / Clave (hoy; las tablas de Lecturas y Eventos ya estan en v2)
--   SesionesMarcha (1.342)            -> SesionesMarcha             Clave igual (sesion_id bigint conservado en V053).
--   Paros (1.229)                     -> Paros                      Clave igual (paro_id conservado).
--   InterrupcionesEnergiaRed (39)     -> EventosRed                 Clave igual (evento_red_id = interrupcion_id conservado; tipo ENERGIA).
--   EventosTension (0)                -> EventosRed                 sin filas hoy (sus eventos nuevos recibirian ids nuevos): si apareciera una, THROW.
--   CambiosEstado (225)               -> CambiosEstado              Clave guid -> cambio_num por MapaLlaves 'CambioEstado' (texto del numero).
--   AvisosLecturasSinIdentificar (0)  -> CambiosEstado              sin filas hoy (V053 los lleva a CambiosEstado tipo LECT_SIN_IDENT con cambio_num nuevo): si apareciera una, THROW.
--   EventosInversor (28.794)          -> Eventos                    Clave igual (evento_id conservado).
--   PaquetesAdquisicion (16.089)      -> Paquetes                   Clave guid -> paquete_id por MapaLlaves 'Paquete'.
--   LecturasMedidorEnergia (103)      -> LecturasMedidorEnergia     Clave 'medidor_id|periodo_desde' -> 'medidor_codigo|desde|hasta' (orden de la PK v2; fechas AAAA-MM-DD).
--   Las filas de estado ELIMINADA o CANCELADA cuyo origen ya no existe (hoy 52 de CambiosEstado, 0 de Paquetes) son historia: si su guid no esta en MapaLlaves,
--   la Clave queda como 'viejo:<guid>' (se conserva el rastro y no choca con el UNIQUE). Las filas VIVAS (OK, ERROR, CORREGIDA) deben traducirse y su origen
--   debe existir en v2: si no, THROW. Las de Paros/EventosRed ELIMINADA o CANCELADA conservan su id numerico aunque la fila origen ya no exista.
--
-- FILAS DE TABLAS QUE AUN NO EXISTEN EN v2 (se migran el dia 3): conservan Tabla y Clave VIEJAS y llevan pendiente_dia3 = 1
--   (ProduccionLotes, ProduccionTramos, ProduccionLoteFechas, ProduccionLoteCierre, ProduccionLoteMes, ProduccionLoteEquipo, ProgramasMensuales,
--    CalendarioLineas, IntervencionesMantenimiento, CargasOrdenesMant). La migracion de cada dominio del dia 3 debe, para sus filas:
--      UPDATE v2.MinadoFila SET Tabla = <nombre destino>, Clave = <llave traducida>, pendiente_dia3 = 0 WHERE Tabla = <nombre viejo> AND pendiente_dia3 = 1
--    (destinos segun ESQUEMA_67_TABLAS: CalendarioLineas -> CalendarioSistemas, IntervencionesMantenimiento -> Intervenciones, ProduccionTramos -> CorridasLote
--    [inferido], ProduccionLoteFechas -> HistorialPlanes, ProduccionLoteMes -> sin tabla [pasa a consulta: decidir si sus 80 filas se cancelan o se dejan]) y lo mismo
--    en v2.MinadoChequeo.Tabla. Mientras pendiente_dia3 = 1, R__sp_vx_minado_revisar_v2 NO revisa esas filas (si no, saldrian todas como FILA_ORIGEN_DESAPARECIDA).
--    Hoy 2 filas de ProgramasMensuales tienen FechaDato fuera del mes de su corrida (dato real) y se copian tal cual; se informan en la etapa B.
--
-- CONSERVA los numeros de CorridaId, FilaId y ErrorId (IDENTITY_INSERT) porque MinadoError y el Detalle de la consola de minado los referencian.
-- NO inserta en schema_migrations. Sin triggers (las viejas no tienen). Interruptor de modo demo: no aplica (no hay triggers de no-borrar en estas tablas).
-- IDEMPOTENTE: si las 4 tablas existen, la etapa A no hace nada y la B solo verifica. Estado parcial (1 a 3 existentes) = THROW. Sin ONLINE=ON.
--
-- REVERSA (en este orden): DROP TABLE v2.MinadoError; DROP TABLE v2.MinadoFila; DROP TABLE v2.MinadoChequeo; DROP TABLE v2.MinadoCorrida;
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'V054: solo se ejecuta en VERTEX_V2 (base actual: %s).', 16, 1, N'otra');
    SET NOEXEC ON;
END;
GO

-- ====================================================================
-- ETAPA A: comprobaciones, DDL y copia (una transaccion)
-- ====================================================================
DECLARE @n_exist int, @n int, @m nvarchar(2000), @lista nvarchar(1000);

IF OBJECT_ID(N'tempdb..#tr') IS NOT NULL DROP TABLE #tr;
IF OBJECT_ID(N'tempdb..#lm') IS NOT NULL DROP TABLE #lm;

BEGIN TRY
    IF OBJECT_ID(N'v2.MapaLlaves', N'U') IS NULL OR OBJECT_ID(N'v2.SesionesMarcha', N'U') IS NULL OR OBJECT_ID(N'v2.Paros', N'U') IS NULL
       OR OBJECT_ID(N'v2.EventosRed', N'U') IS NULL OR OBJECT_ID(N'v2.Eventos', N'U') IS NULL OR OBJECT_ID(N'v2.CambiosEstado', N'U') IS NULL
       OR OBJECT_ID(N'v2.Paquetes', N'U') IS NULL OR OBJECT_ID(N'v2.LecturasMedidorEnergia', N'U') IS NULL
        THROW 54050, N'V054: falta V049/V052/V053 (MapaLlaves, SesionesMarcha, Paros, EventosRed, Eventos, CambiosEstado, Paquetes o LecturasMedidorEnergia no existen).', 1;
    IF OBJECT_ID(N'dbo.MinadoCorrida', N'U') IS NULL OR OBJECT_ID(N'dbo.MinadoFila', N'U') IS NULL
       OR OBJECT_ID(N'dbo.MinadoError', N'U') IS NULL OR OBJECT_ID(N'dbo.MinadoChequeo', N'U') IS NULL
        THROW 54051, N'V054: faltan las tablas viejas Minado* en dbo.', 1;

    SELECT @n_exist = COUNT(*) FROM (VALUES (N'MinadoCorrida'), (N'MinadoFila'), (N'MinadoError'), (N'MinadoChequeo')) t(n)
    WHERE OBJECT_ID(N'v2.' + n, N'U') IS NOT NULL;
    IF @n_exist NOT IN (0, 4)
        THROW 54052, N'V054: estado parcial (existen algunas de las 4 tablas v2 de Minado pero no todas). Revisar a mano.', 1;

    IF @n_exist = 0
    BEGIN
        -- ---------- Sin filas de tablas sin regla de traduccion ----------
        SELECT @n = COUNT(*) FROM dbo.MinadoFila WHERE Tabla IN (N'EventosTension', N'AvisosLecturasSinIdentificar');
        IF @n > 0
            THROW 54060, N'V054: hay filas de EventosTension o AvisosLecturasSinIdentificar en MinadoFila (hoy 0): no tienen regla de traduccion de llave. Decidir antes.', 1;

        -- ---------- Traduccion de las filas ----------
        CREATE TABLE #lm (clave_vieja varchar(100) COLLATE DATABASE_DEFAULT NOT NULL PRIMARY KEY, clave_nueva varchar(100) COLLATE DATABASE_DEFAULT NOT NULL);
        INSERT #lm (clave_vieja, clave_nueva)
        SELECT CONVERT(varchar(100), CONCAT_WS('|', l.medidor_id, l.periodo_desde)),
               CONVERT(varchar(100), CONCAT_WS('|', mm.codigo, l.periodo_desde, l.periodo_hasta))
        FROM dbo.LecturasMedidorEnergia l
        JOIN v2.MapaLlaves mm ON mm.entidad = N'Medidor' AND mm.num_nuevo = l.medidor_id;

        CREATE TABLE #tr (FilaId bigint NOT NULL PRIMARY KEY, TablaN varchar(40) COLLATE DATABASE_DEFAULT NOT NULL,
                          ClaveN varchar(100) COLLATE DATABASE_DEFAULT NULL, Pend bit NOT NULL);
        INSERT #tr (FilaId, TablaN, ClaveN, Pend)
        SELECT f.FilaId,
               CASE WHEN f.Tabla = N'InterrupcionesEnergiaRed' THEN 'EventosRed'
                    WHEN f.Tabla = N'EventosInversor' THEN 'Eventos'
                    WHEN f.Tabla = N'PaquetesAdquisicion' THEN 'Paquetes'
                    ELSE CAST(f.Tabla AS varchar(40)) END,
               CASE WHEN f.Tabla IN (N'SesionesMarcha', N'Paros', N'InterrupcionesEnergiaRed', N'EventosInversor') THEN CAST(f.Clave AS varchar(100))
                    WHEN f.Tabla = N'CambiosEstado' THEN CONVERT(varchar(100), ISNULL(CONVERT(varchar(10), mc.num_nuevo), CONCAT('viejo:', f.Clave)))
                    WHEN f.Tabla = N'PaquetesAdquisicion' THEN CONVERT(varchar(100), ISNULL(CONVERT(varchar(10), mp.num_nuevo), CONCAT('viejo:', f.Clave)))
                    WHEN f.Tabla = N'LecturasMedidorEnergia' THEN lm.clave_nueva
                    WHEN f.Tabla IN (N'ProduccionLotes', N'ProduccionTramos', N'ProduccionLoteFechas', N'ProduccionLoteCierre', N'ProduccionLoteMes',
                                     N'ProduccionLoteEquipo', N'ProgramasMensuales', N'CalendarioLineas', N'IntervencionesMantenimiento', N'CargasOrdenesMant')
                         THEN CAST(f.Clave AS varchar(100))
                    ELSE NULL END,
               CASE WHEN f.Tabla IN (N'ProduccionLotes', N'ProduccionTramos', N'ProduccionLoteFechas', N'ProduccionLoteCierre', N'ProduccionLoteMes',
                                     N'ProduccionLoteEquipo', N'ProgramasMensuales', N'CalendarioLineas', N'IntervencionesMantenimiento', N'CargasOrdenesMant')
                    THEN 1 ELSE 0 END
        FROM dbo.MinadoFila f
        LEFT JOIN v2.MapaLlaves mc ON mc.entidad = N'CambioEstado' AND f.Tabla = N'CambiosEstado' AND mc.guid_viejo = TRY_CONVERT(uniqueidentifier, f.Clave)
        LEFT JOIN v2.MapaLlaves mp ON mp.entidad = N'Paquete' AND f.Tabla = N'PaquetesAdquisicion' AND mp.guid_viejo = TRY_CONVERT(uniqueidentifier, f.Clave)
        LEFT JOIN #lm lm ON f.Tabla = N'LecturasMedidorEnergia' AND lm.clave_vieja = CONVERT(varchar(100), f.Clave) COLLATE DATABASE_DEFAULT;

        -- ---------- Comprobaciones previas (no se corrige nada) ----------
        SELECT @n = COUNT(*), @lista = STRING_AGG(CONVERT(nvarchar(max), x.Tabla), N', ')
        FROM (SELECT DISTINCT f.Tabla FROM #tr t JOIN dbo.MinadoFila f ON f.FilaId = t.FilaId WHERE t.ClaveN IS NULL) x;
        IF @n > 0
        BEGIN
            SET @m = LEFT(CONCAT(N'V054: tablas sin regla de traduccion en MinadoFila: ', @lista, N'.'), 2000);
            THROW 54061, @m, 1;
        END;

        SELECT @n = COUNT(*) FROM #tr t JOIN dbo.MinadoFila f ON f.FilaId = t.FilaId
        WHERE f.Estado IN ('OK', 'ERROR', 'CORREGIDA') AND t.ClaveN LIKE 'viejo:%';
        IF @n > 0
        BEGIN
            SET @m = CONCAT(N'V054: ', @n, N' fila(s) VIVAS de MinadoFila (CambiosEstado o PaquetesAdquisicion) no tienen llave en MapaLlaves.');
            THROW 54062, @m, 1;
        END;

        SELECT @n = COUNT(*) FROM #tr t JOIN dbo.MinadoFila f ON f.FilaId = t.FilaId
        WHERE f.Estado IN ('OK', 'ERROR', 'CORREGIDA') AND t.Pend = 0
          AND NOT ((t.TablaN = 'SesionesMarcha' AND EXISTS (SELECT 1 FROM v2.SesionesMarcha s WHERE s.sesion_id = TRY_CONVERT(bigint, t.ClaveN)))
                OR (t.TablaN = 'Paros' AND EXISTS (SELECT 1 FROM v2.Paros s WHERE s.paro_id = TRY_CONVERT(bigint, t.ClaveN)))
                OR (t.TablaN = 'EventosRed' AND EXISTS (SELECT 1 FROM v2.EventosRed s WHERE s.evento_red_id = TRY_CONVERT(bigint, t.ClaveN)))
                OR (t.TablaN = 'Eventos' AND EXISTS (SELECT 1 FROM v2.Eventos s WHERE s.evento_id = TRY_CONVERT(bigint, t.ClaveN)))
                OR (t.TablaN = 'CambiosEstado' AND EXISTS (SELECT 1 FROM v2.CambiosEstado s WHERE s.cambio_num = TRY_CONVERT(int, t.ClaveN)))
                OR (t.TablaN = 'Paquetes' AND EXISTS (SELECT 1 FROM v2.Paquetes s WHERE s.paquete_id = TRY_CONVERT(int, t.ClaveN)))
                OR (t.TablaN = 'LecturasMedidorEnergia' AND EXISTS (SELECT 1 FROM v2.LecturasMedidorEnergia s
                                                                    WHERE CONVERT(varchar(100), CONCAT_WS('|', s.medidor_codigo, s.desde, s.hasta)) = t.ClaveN)));
        IF @n > 0
        BEGIN
            SET @m = CONCAT(N'V054: ', @n, N' fila(s) VIVAS de MinadoFila traducidas no existen en la tabla v2 destino.');
            THROW 54063, @m, 1;
        END;

        SELECT @n = COUNT(*) FROM (SELECT TablaN, ClaveN FROM #tr GROUP BY TablaN, ClaveN HAVING COUNT(*) > 1) x;
        IF @n > 0
        BEGIN
            SET @m = CONCAT(N'V054: ', @n, N' pareja(s) (Tabla, Clave) repetidas tras traducir: chocarian con el UNIQUE nuevo.');
            THROW 54064, @m, 1;
        END;

        -- Horas NULL o fuera de su mes (solo filas traducidas; las pendientes del dia 3 se copian tal cual y se informan)
        SELECT @n = COUNT(*)
        FROM #tr t JOIN dbo.MinadoFila f ON f.FilaId = t.FilaId JOIN dbo.MinadoCorrida c ON c.CorridaId = f.CorridaId
        WHERE t.Pend = 0 AND (f.FechaDato IS NULL
              OR f.FechaDato < DATEADD(HOUR, 5, CAST(CONCAT(c.Mes, '-01') AS datetime2(3)))
              OR f.FechaDato >= DATEADD(HOUR, 5, CAST(DATEADD(MONTH, 1, CAST(CONCAT(c.Mes, '-01') AS date)) AS datetime2(3))));
        IF @n > 0
        BEGIN
            SET @m = CONCAT(N'V054: ', @n, N' fila(s) traducidas con FechaDato NULL o fuera del mes de su corrida.');
            THROW 54065, @m, 1;
        END;

        SELECT @n = COUNT(*) FROM dbo.MinadoError e
        WHERE NOT EXISTS (SELECT 1 FROM dbo.MinadoFila f WHERE f.FilaId = e.FilaId) OR NOT EXISTS (SELECT 1 FROM dbo.MinadoChequeo c WHERE c.Codigo = e.Codigo);
        IF @n > 0
        BEGIN
            SET @m = CONCAT(N'V054: ', @n, N' error(es) de MinadoError sin fila o sin chequeo padre.');
            THROW 54066, @m, 1;
        END;

        SELECT @n = COUNT(*) FROM dbo.MinadoFila f WHERE NOT EXISTS (SELECT 1 FROM dbo.MinadoCorrida c WHERE c.CorridaId = f.CorridaId);
        IF @n > 0
        BEGIN
            SET @m = CONCAT(N'V054: ', @n, N' fila(s) de MinadoFila sin corrida.');
            THROW 54067, @m, 1;
        END;

        BEGIN TRANSACTION;

        -- ---------- Tablas ----------
        CREATE TABLE v2.MinadoCorrida (
            CorridaId smallint      NOT NULL IDENTITY(1, 1),
            Bloque    nvarchar(40)  NOT NULL,
            Mes       char(7)       NOT NULL,
            Guion     nvarchar(100) NULL,
            Inicio    datetime2(3)  NOT NULL CONSTRAINT DF_v2_MinadoCorrida_ini DEFAULT (SYSUTCDATETIME()),
            Fin       datetime2(3)  NULL,
            Estado    varchar(10)   NOT NULL CONSTRAINT DF_v2_MinadoCorrida_est DEFAULT ('EN_CURSO'),
            Nota      nvarchar(400) NULL,
            CONSTRAINT PK_v2_MinadoCorrida PRIMARY KEY CLUSTERED (CorridaId),
            CONSTRAINT CK_v2_MinadoCorrida_mes CHECK (Mes LIKE '[0-9][0-9][0-9][0-9]-[01][0-9]'),
            CONSTRAINT CK_v2_MinadoCorrida_est CHECK (Estado IN ('EN_CURSO', 'COMPLETA', 'ERROR')),
            CONSTRAINT CK_v2_MinadoCorrida_fin CHECK (Fin IS NULL OR Fin >= Inicio)
        );
        CREATE INDEX IX_v2_MinadoCorrida_mes ON v2.MinadoCorrida (Mes, CorridaId);

        CREATE TABLE v2.MinadoChequeo (
            Codigo          varchar(40)    NOT NULL,
            Tabla           varchar(40)    NOT NULL,
            Descripcion     nvarchar(200)  NOT NULL,
            Explicacion     nvarchar(1000) NOT NULL,
            AccionSugerida  varchar(20)    NOT NULL,
            Activo          bit            NOT NULL CONSTRAINT DF_v2_MinadoChequeo_act DEFAULT (1),
            pendiente_dia3  bit            NOT NULL CONSTRAINT DF_v2_MinadoChequeo_pend DEFAULT (0),
            CONSTRAINT PK_v2_MinadoChequeo PRIMARY KEY CLUSTERED (Codigo),
            CONSTRAINT CK_v2_MinadoChequeo_acc CHECK (AccionSugerida IN ('CAMBIAR_FECHA', 'CORRER', 'CANCELAR', 'ELIMINAR'))
        );

        CREATE TABLE v2.MinadoFila (
            FilaId         int           NOT NULL IDENTITY(1, 1),
            CorridaId      smallint      NOT NULL,
            Tabla          varchar(40)   NOT NULL,
            Clave          varchar(100)  NOT NULL,
            NumFila        int           NOT NULL,
            FechaDato      datetime2(3)  NULL,
            Estado         varchar(10)   NOT NULL CONSTRAINT DF_v2_MinadoFila_est DEFAULT ('OK'),
            pendiente_dia3 bit           NOT NULL CONSTRAINT DF_v2_MinadoFila_pend DEFAULT (0),
            CONSTRAINT PK_v2_MinadoFila PRIMARY KEY CLUSTERED (FilaId) WITH (DATA_COMPRESSION = PAGE),
            CONSTRAINT FK_v2_MinadoFila_corrida FOREIGN KEY (CorridaId) REFERENCES v2.MinadoCorrida (CorridaId),
            CONSTRAINT CK_v2_MinadoFila_est CHECK (Estado IN ('OK', 'ERROR', 'CORREGIDA', 'CANCELADA', 'ELIMINADA'))
        );
        CREATE UNIQUE INDEX UX_v2_MinadoFila_tabla_clave ON v2.MinadoFila (Tabla, Clave) WITH (DATA_COMPRESSION = PAGE);
        CREATE INDEX IX_v2_MinadoFila_corrida ON v2.MinadoFila (CorridaId, Tabla, NumFila) WITH (DATA_COMPRESSION = PAGE);

        CREATE TABLE v2.MinadoError (
            ErrorId       int           NOT NULL IDENTITY(1, 1),
            FilaId        int           NOT NULL,
            Codigo        varchar(40)   NOT NULL,
            Detalle       nvarchar(400) NOT NULL,
            Estado        varchar(10)   NOT NULL CONSTRAINT DF_v2_MinadoError_est DEFAULT ('ABIERTO'),
            Creado        datetime2(3)  NOT NULL CONSTRAINT DF_v2_MinadoError_creado DEFAULT (SYSUTCDATETIME()),
            Resuelto      datetime2(3)  NULL,
            Usuario       nvarchar(100) NULL,
            Accion        varchar(20)   NULL,
            ValorAnterior nvarchar(400) NULL,
            ValorNuevo    nvarchar(400) NULL,
            CONSTRAINT PK_v2_MinadoError PRIMARY KEY CLUSTERED (ErrorId),
            CONSTRAINT FK_v2_MinadoError_fila FOREIGN KEY (FilaId) REFERENCES v2.MinadoFila (FilaId),
            CONSTRAINT FK_v2_MinadoError_chequeo FOREIGN KEY (Codigo) REFERENCES v2.MinadoChequeo (Codigo),
            CONSTRAINT CK_v2_MinadoError_est CHECK (Estado IN ('ABIERTO', 'CORREGIDO', 'CANCELADO', 'ELIMINADO')),
            CONSTRAINT CK_v2_MinadoError_acc CHECK (Accion IS NULL OR Accion IN ('AUTOMATICA', 'CAMBIAR_FECHA', 'CORRER', 'CANCELAR', 'ELIMINAR')),
            CONSTRAINT CK_v2_MinadoError_res CHECK ((Estado = 'ABIERTO' AND Resuelto IS NULL) OR (Estado <> 'ABIERTO' AND Resuelto IS NOT NULL))
        );
        CREATE INDEX IX_v2_MinadoError_fila ON v2.MinadoError (FilaId, Codigo, Estado);
        CREATE INDEX IX_v2_MinadoError_estado ON v2.MinadoError (Estado, Codigo);
        CREATE UNIQUE INDEX UX_v2_MinadoError_abierto ON v2.MinadoError (FilaId, Codigo) WHERE Estado = 'ABIERTO';

        -- ---------- Copia (se conservan los numeros de las llaves) ----------
        SET IDENTITY_INSERT v2.MinadoCorrida ON;
        INSERT v2.MinadoCorrida (CorridaId, Bloque, Mes, Guion, Inicio, Fin, Estado, Nota)
        SELECT CAST(CorridaId AS smallint), LEFT(Bloque, 40), Mes, LEFT(Guion, 100), CAST(Inicio AS datetime2(3)), CAST(Fin AS datetime2(3)), Estado, LEFT(Nota, 400)
        FROM dbo.MinadoCorrida ORDER BY CorridaId;
        SET IDENTITY_INSERT v2.MinadoCorrida OFF;

        INSERT v2.MinadoChequeo (Codigo, Tabla, Descripcion, Explicacion, AccionSugerida, Activo, pendiente_dia3)
        SELECT c.Codigo,
               CASE WHEN c.Tabla IN (N'InterrupcionesEnergiaRed', N'EventosTension') THEN 'EventosRed'
                    WHEN c.Tabla = N'AvisosLecturasSinIdentificar' THEN 'CambiosEstado'
                    WHEN c.Tabla = N'EventosInversor' THEN 'Eventos'
                    WHEN c.Tabla = N'PaquetesAdquisicion' THEN 'Paquetes'
                    ELSE CAST(c.Tabla AS varchar(40)) END,
               LEFT(c.Descripcion, 200), LEFT(CONVERT(nvarchar(max), c.Explicacion), 1000), c.AccionSugerida, c.Activo,
               CASE WHEN c.Tabla IN (N'ProduccionLotes', N'ProduccionTramos', N'ProduccionLoteFechas', N'ProduccionLoteCierre', N'ProduccionLoteMes',
                                     N'ProduccionLoteEquipo', N'ProgramasMensuales', N'CalendarioLineas', N'IntervencionesMantenimiento', N'CargasOrdenesMant')
                    THEN 1 ELSE 0 END
        FROM dbo.MinadoChequeo c;

        SET IDENTITY_INSERT v2.MinadoFila ON;
        INSERT v2.MinadoFila (FilaId, CorridaId, Tabla, Clave, NumFila, FechaDato, Estado, pendiente_dia3)
        SELECT CAST(f.FilaId AS int), CAST(f.CorridaId AS smallint), t.TablaN, t.ClaveN, f.NumFila, f.FechaDato, f.Estado, t.Pend
        FROM dbo.MinadoFila f JOIN #tr t ON t.FilaId = f.FilaId
        ORDER BY f.FilaId;
        SET IDENTITY_INSERT v2.MinadoFila OFF;

        SET IDENTITY_INSERT v2.MinadoError ON;
        INSERT v2.MinadoError (ErrorId, FilaId, Codigo, Detalle, Estado, Creado, Resuelto, Usuario, Accion, ValorAnterior, ValorNuevo)
        SELECT CAST(e.ErrorId AS int), CAST(e.FilaId AS int), e.Codigo, LEFT(e.Detalle, 400), e.Estado, CAST(e.Creado AS datetime2(3)), CAST(e.Resuelto AS datetime2(3)),
               LEFT(e.Usuario, 100), e.Accion, LEFT(e.ValorAnterior, 400), LEFT(e.ValorNuevo, 400)
        FROM dbo.MinadoError e ORDER BY e.ErrorId;
        SET IDENTITY_INSERT v2.MinadoError OFF;

        COMMIT TRANSACTION;
        PRINT N'V054 etapa A: tablas v2.Minado* creadas y copiadas.';
    END
    ELSE PRINT N'V054 etapa A: las 4 tablas v2.Minado* ya existen; solo se verifica.';
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH
GO

-- ====================================================================
-- ETAPA B: conteos origen = destino y comprobaciones finales (solo lectura)
-- ====================================================================
DECLARE @n int, @m nvarchar(2000);
BEGIN TRY
    -- Conteos de las 4 tablas
    IF (SELECT COUNT(*) FROM dbo.MinadoCorrida) <> (SELECT COUNT(*) FROM v2.MinadoCorrida)
       OR (SELECT COUNT(*) FROM dbo.MinadoFila) <> (SELECT COUNT(*) FROM v2.MinadoFila)
       OR (SELECT COUNT(*) FROM dbo.MinadoError) <> (SELECT COUNT(*) FROM v2.MinadoError)
       OR (SELECT COUNT(*) FROM dbo.MinadoChequeo) <> (SELECT COUNT(*) FROM v2.MinadoChequeo)
        THROW 54070, N'V054 B: los conteos de las tablas Minado* no coinciden entre dbo y v2.', 1;

    -- Conteo de MinadoFila por tabla (nombres traducidos)
    SELECT @n = COUNT(*)
    FROM (SELECT CASE WHEN Tabla = N'InterrupcionesEnergiaRed' THEN 'EventosRed' WHEN Tabla = N'EventosInversor' THEN 'Eventos'
                      WHEN Tabla = N'PaquetesAdquisicion' THEN 'Paquetes' ELSE CAST(Tabla AS varchar(40)) END AS Tabla, COUNT(*) AS n
          FROM dbo.MinadoFila GROUP BY CASE WHEN Tabla = N'InterrupcionesEnergiaRed' THEN 'EventosRed' WHEN Tabla = N'EventosInversor' THEN 'Eventos'
                      WHEN Tabla = N'PaquetesAdquisicion' THEN 'Paquetes' ELSE CAST(Tabla AS varchar(40)) END) o
    FULL JOIN (SELECT Tabla, COUNT(*) AS n FROM v2.MinadoFila GROUP BY Tabla) d ON d.Tabla = o.Tabla COLLATE DATABASE_DEFAULT
    WHERE ISNULL(o.n, 0) <> ISNULL(d.n, 0);
    IF @n > 0 THROW 54071, N'V054 B: el conteo de MinadoFila por tabla (con nombres traducidos) no coincide.', 1;

    -- Misma fila, mismos datos propios (por FilaId; la Tabla y la Clave ya se tradujeron)
    SELECT @n = COUNT(*) FROM dbo.MinadoFila o JOIN v2.MinadoFila d ON d.FilaId = o.FilaId
    WHERE d.CorridaId <> o.CorridaId OR d.NumFila <> o.NumFila OR d.Estado <> o.Estado OR ISNULL(d.FechaDato, '1900-01-01') <> ISNULL(o.FechaDato, '1900-01-01');
    IF @n > 0 THROW 54072, N'V054 B: hay filas de MinadoFila con CorridaId, NumFila, Estado o FechaDato distintos del origen.', 1;

    SELECT @n = COUNT(*) FROM dbo.MinadoError o JOIN v2.MinadoError d ON d.ErrorId = o.ErrorId
    WHERE d.FilaId <> o.FilaId OR d.Codigo <> o.Codigo OR d.Estado <> o.Estado;
    IF @n > 0 THROW 54073, N'V054 B: hay errores de MinadoError con FilaId, Codigo o Estado distintos del origen.', 1;

    -- Ninguna llave NULL ni horas NULL / fuera de mes en las filas traducidas
    SELECT @n = COUNT(*) FROM v2.MinadoFila WHERE Tabla IS NULL OR Clave IS NULL OR LEN(Clave) = 0;
    IF @n > 0 THROW 54074, N'V054 B: hay filas con Tabla o Clave vacias.', 1;
    SELECT @n = COUNT(*) FROM v2.MinadoFila f JOIN v2.MinadoCorrida c ON c.CorridaId = f.CorridaId
    WHERE f.pendiente_dia3 = 0 AND f.Tabla <> '(REVISION)' AND (f.FechaDato IS NULL
          OR f.FechaDato < DATEADD(HOUR, 5, CAST(CONCAT(c.Mes, '-01') AS datetime2(3)))
          OR f.FechaDato >= DATEADD(HOUR, 5, CAST(DATEADD(MONTH, 1, CAST(CONCAT(c.Mes, '-01') AS date)) AS datetime2(3))));
    IF @n > 0 THROW 54075, N'V054 B: hay filas traducidas con FechaDato NULL o fuera del mes de su corrida.', 1;

    -- Filas vivas traducidas: su origen existe en v2 (misma regla de la etapa A, ahora sobre v2.MinadoFila)
    SELECT @n = COUNT(*) FROM v2.MinadoFila t
    WHERE t.Estado IN ('OK', 'ERROR', 'CORREGIDA') AND t.pendiente_dia3 = 0 AND t.Tabla <> '(REVISION)'
      AND NOT ((t.Tabla = 'SesionesMarcha' AND EXISTS (SELECT 1 FROM v2.SesionesMarcha s WHERE s.sesion_id = TRY_CONVERT(bigint, t.Clave)))
            OR (t.Tabla = 'Paros' AND EXISTS (SELECT 1 FROM v2.Paros s WHERE s.paro_id = TRY_CONVERT(bigint, t.Clave)))
            OR (t.Tabla = 'EventosRed' AND EXISTS (SELECT 1 FROM v2.EventosRed s WHERE s.evento_red_id = TRY_CONVERT(bigint, t.Clave)))
            OR (t.Tabla = 'Eventos' AND EXISTS (SELECT 1 FROM v2.Eventos s WHERE s.evento_id = TRY_CONVERT(bigint, t.Clave)))
            OR (t.Tabla = 'CambiosEstado' AND EXISTS (SELECT 1 FROM v2.CambiosEstado s WHERE s.cambio_num = TRY_CONVERT(int, t.Clave)))
            OR (t.Tabla = 'Paquetes' AND EXISTS (SELECT 1 FROM v2.Paquetes s WHERE s.paquete_id = TRY_CONVERT(int, t.Clave)))
            OR (t.Tabla = 'LecturasMedidorEnergia' AND EXISTS (SELECT 1 FROM v2.LecturasMedidorEnergia s
                                                               WHERE CONVERT(varchar(100), CONCAT_WS('|', s.medidor_codigo, s.desde, s.hasta)) = t.Clave)));
    IF @n > 0 THROW 54076, N'V054 B: hay filas vivas de MinadoFila cuyo origen no existe en las tablas v2.', 1;

    -- Informes (no son error)
    SELECT @n = COUNT(*) FROM v2.MinadoFila WHERE pendiente_dia3 = 1;
    PRINT CONCAT(N'V054 B: ', @n, N' fila(s) con pendiente_dia3 = 1 (Produccion, Calendario, Programas, Mantenimiento: las traduce la migracion del dia 3).');
    SELECT @n = COUNT(*) FROM v2.MinadoFila f JOIN v2.MinadoCorrida c ON c.CorridaId = f.CorridaId
    WHERE f.pendiente_dia3 = 1 AND (f.FechaDato IS NULL
          OR f.FechaDato < DATEADD(HOUR, 5, CAST(CONCAT(c.Mes, '-01') AS datetime2(3)))
          OR f.FechaDato >= DATEADD(HOUR, 5, CAST(DATEADD(MONTH, 1, CAST(CONCAT(c.Mes, '-01') AS date)) AS datetime2(3))));
    PRINT CONCAT(N'V054 B: de ellas, ', @n, N' con FechaDato fuera del mes de su corrida (dato real, la revision del dia 3 las marca).');
    SELECT @n = COUNT(*) FROM v2.MinadoFila WHERE Clave LIKE 'viejo:%';
    PRINT CONCAT(N'V054 B: ', @n, N' fila(s) historicas (ELIMINADA/CANCELADA) con Clave ''viejo:<guid>'' (origen ya inexistente).');
    PRINT N'V054 B: conteos origen = destino y comprobaciones OK.';
END TRY
BEGIN CATCH
    THROW;
END CATCH
GO
SET NOEXEC OFF;
GO
