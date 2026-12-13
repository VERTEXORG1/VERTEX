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
-- V057__v2_mantenimiento.sql   (F07, esquema nuevo, grupo Mantenimiento: 7 tablas nuevas en el esquema v2; la 8a, Personal, ya es v2.Usuarios por V071)
-- ESCRITA, SIN APLICAR. Ejecutar solo en VERTEX_V2:
--   sqlcmd -S localhost -E -d VERTEX_V2 -I -i V057__v2_mantenimiento.sql
-- Requiere V049 (v2.MapaLlaves), V050 (v2.Plantas), V051 (v2.Equipos, v2.Motores, v2.TiposEquipo, v2.Variables, v2.Componentes), V053 (v2.CausasParo,
-- v2.Paros, v2.CiclosMotor y la llave 'Intervencion' de v2.MapaLlaves), V054 (v2.MinadoFila, v2.MinadoChequeo), V070 (v2.Ubicaciones/Catalogos) y V071 (v2.Usuarios).
-- La primera linea (:on error exit) es de sqlcmd: si un lote falla, no corre el siguiente (etapa A = DDL + copia + FK + minado en una transaccion; etapa B = conteos).
-- NO borra ni altera nada de dbo: copia las tablas viejas a v2. Unicos cambios fuera de las tablas nuevas: FK en v2.Paros, v2.CiclosMotor y v2.Componentes (pendientes
-- desde V053/V051) y la traduccion de filas pendiente_dia3 en v2.MinadoFila / v2.MinadoChequeo (UPDATE previsto en la cabecera de V054).
--
-- MAPEO VIEJA -> NUEVA
--   IntervencionesMantenimiento (21) + EjecucionesMantenimiento -> v2.Intervenciones   intervencion_num int: REUSA la llave 'Intervencion' de v2.MapaLlaves (la creo V053,
--        ordenada por fecha_inicio; NO se regenera) y queda IDENTITY (las nuevas siguen desde el maximo). equipo_id/motor_id guid -> equipo_num/motor_id por MapaLlaves
--        'Equipo'/'Motor'. Conserva los nombres que usan los R__*_v2: intervencion_num, equipo_num, clase, estado, retirado_en, fecha_inicio, fecha_fin, reinicia_ciclo,
--        fecha_corte_ciclo, creado_en. lugar_zona_id -> ubicacion_id (Lugares -> Ubicaciones, mismos ids); tipo_componente_id -> repuesto_id (TiposComponente -> Repuestos);
--        fecha_programada -> fecha_programada_sap. NUEVAS: fecha_sugerida_vertex, horas_reales_al_ejecutar, condicion (vacias: no hay de donde copiarlas).
--        Se quita autorizacion_id (AutorizacionesOperacion no tiene destino, hoy 0 filas con valor). registrado_por guid -> FK a v2.Usuarios (guid conservado).
--        NO existe columna `horas` en la vieja ni en la nueva: las horas-hombre viven en IntervencionPersonal.horas (asi lo usa R__sp_vx_graficas_series_v2).
--        EjecucionesMantenimiento (76 filas) NO es de mantenimiento: es el registro de ejecuciones de compilacion/purga (tipo, inicio_utc, filas, resultado). El inventario la
--        marcaba «absorbida en Intervenciones» por el nombre: es un error del inventario, NO se migra aqui (ver dudas en la entrega).
--   IntervencionPersonal (39)   -> v2.IntervencionPersonal   PK (intervencion_num, usuario_id): personal_id -> v2.Usuarios.usuario_id (guid) por personal_codigo (V071: Personal absorbido en Usuarios).
--   IntervencionRepuestos (23)  -> v2.IntervencionRepuestos  PK (intervencion_num, repuesto_id): repuesto_id viejo -> nuevo por #mRep. cantidad -> cantidad_usada; cantidad_programada NUEVA (NULL).
--   PlanesMantenimiento (3)     -> v2.PlanesMantenimiento    plan_id CONSERVADO. perfil_id guid -> tipo_equipo_num (MapaLlaves 'TipoEquipo'); equipo_id guid -> equipo_num. base admite 'CONDICION' (variable_num,
--        limite, sentido, duracion_min). CALENDARIO = por dias, HORAS = por horas de marcha (nombres viejos conservados).
--   CargasOrdenesMant (0)       -> v2.CargasOrdenesMant      carga_id CONSERVADO. planta_id guid -> planta_num.
--   Repuestos (19) + TiposComponente (20) -> v2.Repuestos (22)  repuesto_id smallint. Cada TipoComponente es un Repuesto con el MISMO id (v2.Componentes.repuesto_id ya guarda el tipo_componente_id: V051).
--        Los Repuestos viejos cuyo codigo coincide con su tipo se FUNDEN en esa fila (codigo_sap, unidad, activo, nombre); los que no coinciden (RODAMIENTO_6205..., RODAMIENTO_6202...) son filas
--        nuevas (ids 21 y 22) con generico_id = el tipo (RODAMIENTO). grupo_equipo = v2.TiposEquipo.grupo (CERO / MOTOR_TRAMO_CORREA; el tipo viejo era por grupo, no por perfil);
--        tipo_equipo_num solo cuando el origen tenia perfil (MOTOR_AGITADOR -> CERO_DOBLE). Total esperado: 20 + 2 = 22.
--   PreciosRepuesto (1)         -> v2.PreciosRepuesto        precio_id CONSERVADO. planta_id guid -> planta_num; repuesto_id viejo -> nuevo.
--   Personal (3)                -> YA absorbido en v2.Usuarios por V071 (no se crea tabla; IntervencionPersonal apunta a Usuarios).
--
-- FK AGREGADAS EN OTRAS TABLAS: v2.Paros.intervencion_num -> v2.Intervenciones (FK_v2_Paros_intervencion), v2.CiclosMotor.intervencion_num -> v2.Intervenciones (FK_v2_Ciclos_intervencion),
--   v2.Componentes.repuesto_id -> v2.Repuestos (FK_v2_Componentes_repuesto). Las tres WITH CHECK, con deteccion de huerfanos antes (THROW).
--   NO se toca v2.AsignacionesEquipo.intervencion (sigue guid, 3 filas con valor): ver dudas.
--
-- MINADO (pendiente_dia3 = 1 -> 0):
--   v2.MinadoFila Tabla 'IntervencionesMantenimiento' (29) -> Tabla 'Intervenciones', Clave = intervencion_num (texto). Las ELIMINADA/CANCELADA cuyo guid ya no esta en MapaLlaves
--     (8 hoy) quedan 'viejo:<guid>' (regla de V054). Las vivas (OK, ERROR, CORREGIDA) deben traducirse: si no, THROW.
--   v2.MinadoFila Tabla 'CargasOrdenesMant' (0): el nombre no cambia; solo pendiente_dia3 = 0 (la Clave es carga_id, conservado).
--   v2.MinadoChequeo Tabla 'IntervencionesMantenimiento' (3) -> 'Intervenciones'; 'CargasOrdenesMant' (0) -> pendiente_dia3 = 0.
--
-- TRIGGERS: NO HAY triggers de Mantenimiento que mover. Ni dbo (V025/V028/V030 no los crean: las tablas de Mantenimiento no tienen trigger) ni
--   pendientes_dia3/triggers_dia3.sql (solo trae Archivos, Calendario, Historial de planes, Lotes y Tramos) los tienen. Por eso esta migracion no crea ninguno y no usa
--   dbo.fn_vx_modo_demo_v2(). Si se decide proteger Intervenciones (no borrar), iria en un encargo aparte con el mismo patron de V056.
--
-- IDEMPOTENTE: si las 7 tablas existen, la etapa A no hace nada y la B solo verifica. Estado parcial (1 a 6 existentes) = THROW. No inserta en schema_migrations. Sin ONLINE=ON.
--
-- REVERSA (en este orden):
--   ALTER TABLE v2.Paros DROP CONSTRAINT FK_v2_Paros_intervencion; ALTER TABLE v2.CiclosMotor DROP CONSTRAINT FK_v2_Ciclos_intervencion; ALTER TABLE v2.Componentes DROP CONSTRAINT FK_v2_Componentes_repuesto;
--   DROP TABLE v2.IntervencionRepuestos; DROP TABLE v2.IntervencionPersonal; DROP TABLE v2.Intervenciones; DROP TABLE v2.PlanesMantenimiento; DROP TABLE v2.PreciosRepuesto;
--   DROP TABLE v2.Repuestos; DROP TABLE v2.CargasOrdenesMant;
--   Minado: UPDATE v2.MinadoFila SET pendiente_dia3 = 1, Tabla = 'IntervencionesMantenimiento' WHERE Tabla = 'Intervenciones' (la Clave guid original se recupera desde dbo.MinadoFila por FilaId);
--           UPDATE v2.MinadoChequeo SET Tabla = 'IntervencionesMantenimiento', pendiente_dia3 = 1 WHERE Tabla IN ('Intervenciones', 'CargasOrdenesMant');
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'V057: solo se ejecuta en VERTEX_V2 (base actual: %s).', 16, 1, N'otra');
    SET NOEXEC ON;
END;
GO

-- ====================================================================
-- ETAPA A: comprobaciones, DDL, copia, FK y minado (una transaccion)
-- ====================================================================
DECLARE @n_exist int, @n int, @m nvarchar(2000);

-- Solo numeros en las temporales: la base es Latin1_General_CI_AS y tempdb Modern_Spanish_CI_AS (ver V051).
IF OBJECT_ID(N'tempdb..#mRep') IS NOT NULL DROP TABLE #mRep;

BEGIN TRY
    IF OBJECT_ID(N'v2.MapaLlaves', N'U') IS NULL OR OBJECT_ID(N'v2.Equipos', N'U') IS NULL OR OBJECT_ID(N'v2.Motores', N'U') IS NULL
       OR OBJECT_ID(N'v2.Plantas', N'U') IS NULL OR OBJECT_ID(N'v2.TiposEquipo', N'U') IS NULL OR OBJECT_ID(N'v2.Variables', N'U') IS NULL
       OR OBJECT_ID(N'v2.Componentes', N'U') IS NULL OR OBJECT_ID(N'v2.CausasParo', N'U') IS NULL OR OBJECT_ID(N'v2.Paros', N'U') IS NULL
       OR OBJECT_ID(N'v2.CiclosMotor', N'U') IS NULL OR OBJECT_ID(N'v2.MinadoFila', N'U') IS NULL OR OBJECT_ID(N'v2.MinadoChequeo', N'U') IS NULL
       OR OBJECT_ID(N'v2.Ubicaciones', N'U') IS NULL OR OBJECT_ID(N'v2.Usuarios', N'U') IS NULL
        THROW 57050, N'V057: falta V049-V054/V070/V071 (MapaLlaves, Equipos, Motores, Plantas, TiposEquipo, Variables, Componentes, CausasParo, Paros, CiclosMotor, MinadoFila, MinadoChequeo, Ubicaciones o Usuarios no existen).', 1;

    SELECT @n = COUNT(*) FROM (VALUES (N'IntervencionesMantenimiento'), (N'IntervencionPersonal'), (N'IntervencionRepuestos'), (N'PlanesMantenimiento'),
                                      (N'CargasOrdenesMant'), (N'Repuestos'), (N'PreciosRepuesto'), (N'TiposComponente'), (N'Personal'), (N'TiposEquipo')) t(n)
    WHERE OBJECT_ID(N'dbo.' + n, N'U') IS NULL;
    IF @n > 0
        THROW 57051, N'V057: faltan tablas viejas en dbo (IntervencionesMantenimiento, IntervencionPersonal, IntervencionRepuestos, PlanesMantenimiento, CargasOrdenesMant, Repuestos, PreciosRepuesto, TiposComponente, Personal o TiposEquipo).', 1;

    SELECT @n_exist = COUNT(*) FROM (VALUES (N'Intervenciones'), (N'IntervencionPersonal'), (N'IntervencionRepuestos'), (N'PlanesMantenimiento'),
                                            (N'CargasOrdenesMant'), (N'Repuestos'), (N'PreciosRepuesto')) t(n)
    WHERE OBJECT_ID(N'v2.' + n, N'U') IS NOT NULL;
    IF @n_exist NOT IN (0, 7)
        THROW 57052, N'V057: estado parcial (existen algunas de las 7 tablas v2 de Mantenimiento pero no todas). Revisar a mano.', 1;

    IF @n_exist = 0
    BEGIN
        -- ---------- Comprobaciones previas sobre los datos viejos (no se corrige nada) ----------
        -- La llave 'Intervencion' ya existe (V053) y cubre TODAS las intervenciones viejas
        SELECT @n = COUNT(*) FROM dbo.IntervencionesMantenimiento i
        WHERE NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m WHERE m.entidad = N'Intervencion' AND m.guid_viejo = i.intervencion_id);
        IF @n > 0
        BEGIN
            SET @m = CONCAT(N'V057: ', @n, N' intervencion(es) vieja(s) sin llave ''Intervencion'' en v2.MapaLlaves (V053 debia crearlas todas).');
            THROW 57053, @m, 1;
        END;
        SELECT @n = COUNT(*) FROM v2.MapaLlaves m
        WHERE m.entidad = N'Intervencion' AND NOT EXISTS (SELECT 1 FROM dbo.IntervencionesMantenimiento i WHERE i.intervencion_id = m.guid_viejo);
        IF @n > 0
        BEGIN
            SET @m = CONCAT(N'V057: ', @n, N' llave(s) ''Intervencion'' de MapaLlaves sin intervencion vieja.');
            THROW 57053, @m, 1;
        END;

        SELECT @n = COUNT(*) FROM dbo.IntervencionesMantenimiento i
        WHERE i.equipo_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m WHERE m.entidad = N'Equipo' AND m.guid_viejo = i.equipo_id);
        IF @n > 0 THROW 57054, N'V057: hay intervenciones cuyo equipo_id no esta en MapaLlaves ''Equipo''.', 1;
        SELECT @n = COUNT(*) FROM dbo.IntervencionesMantenimiento i
        WHERE i.motor_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m WHERE m.entidad = N'Motor' AND m.guid_viejo = i.motor_id);
        IF @n > 0 THROW 57055, N'V057: hay intervenciones cuyo motor_id no esta en MapaLlaves ''Motor''.', 1;
        SELECT @n = COUNT(*) FROM dbo.IntervencionesMantenimiento i
        WHERE i.paro_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Paros p WHERE p.paro_id = i.paro_id);
        IF @n > 0 THROW 57056, N'V057: hay intervenciones con paro_id que no existe en v2.Paros.', 1;
        SELECT @n = COUNT(*) FROM dbo.IntervencionesMantenimiento i
        WHERE i.lugar_zona_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Ubicaciones u WHERE u.ubicacion_id = i.lugar_zona_id);
        IF @n > 0 THROW 57057, N'V057: hay intervenciones con lugar_zona_id que no existe en v2.Ubicaciones.', 1;
        SELECT @n = COUNT(*) FROM dbo.IntervencionesMantenimiento i
        WHERE i.causa_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.CausasParo c WHERE c.causa_id = i.causa_id);
        IF @n > 0 THROW 57058, N'V057: hay intervenciones con causa_id que no existe en v2.CausasParo.', 1;
        SELECT @n = COUNT(*) FROM dbo.IntervencionesMantenimiento i
        WHERE NOT EXISTS (SELECT 1 FROM v2.Usuarios u WHERE u.usuario_id = i.registrado_por);
        IF @n > 0 THROW 57059, N'V057: hay intervenciones con registrado_por que no existe en v2.Usuarios.', 1;
        SELECT @n = COUNT(*) FROM dbo.IntervencionesMantenimiento i
        WHERE i.tipo_componente_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.TiposComponente t WHERE t.tipo_componente_id = i.tipo_componente_id);
        IF @n > 0 THROW 57057, N'V057: hay intervenciones con tipo_componente_id que no existe en TiposComponente.', 1;

        SELECT @n = COUNT(*) FROM dbo.IntervencionPersonal ip
        WHERE NOT EXISTS (SELECT 1 FROM dbo.Personal p JOIN v2.Usuarios u ON u.personal_codigo = p.codigo WHERE p.personal_id = ip.personal_id);
        IF @n > 0 THROW 57060, N'V057: hay filas de IntervencionPersonal cuyo personal no esta en v2.Usuarios (personal_codigo; V071).', 1;

        -- Repuestos: un codigo de Repuesto viejo que ya es codigo de OTRO tipo no se puede fundir ni crear
        SELECT @n = COUNT(*) FROM dbo.Repuestos r JOIN dbo.TiposComponente t ON t.codigo = r.codigo
        WHERE r.tipo_componente_id IS NULL OR r.tipo_componente_id <> t.tipo_componente_id;
        IF @n > 0 THROW 57061, N'V057: hay Repuestos viejos cuyo codigo es el de un TipoComponente distinto al suyo (no se pueden fundir).', 1;
        SELECT @n = COUNT(*) FROM dbo.Repuestos r
        WHERE r.tipo_equipo_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.TiposEquipo te JOIN v2.TiposEquipo v ON v.grupo = te.codigo WHERE te.tipo_equipo_num = r.tipo_equipo_id);
        IF @n > 0 THROW 57062, N'V057: hay Repuestos con tipo_equipo_id sin grupo equivalente en v2.TiposEquipo.', 1;
        SELECT @n = COUNT(*) FROM dbo.TiposComponente t
        WHERE t.tipo_equipo_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.TiposEquipo te JOIN v2.TiposEquipo v ON v.grupo = te.codigo WHERE te.tipo_equipo_num = t.tipo_equipo_id);
        IF @n > 0 THROW 57062, N'V057: hay TiposComponente con tipo_equipo_id sin grupo equivalente en v2.TiposEquipo.', 1;
        SELECT @n = COUNT(*) FROM (SELECT perfil_id FROM dbo.Repuestos UNION ALL SELECT perfil_id FROM dbo.TiposComponente) x
        WHERE x.perfil_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m WHERE m.entidad = N'TipoEquipo' AND m.guid_viejo = x.perfil_id);
        IF @n > 0 THROW 57063, N'V057: hay Repuestos/TiposComponente con perfil_id que no esta en MapaLlaves ''TipoEquipo''.', 1;

        SELECT @n = COUNT(*) FROM dbo.PreciosRepuesto p
        WHERE p.planta_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m WHERE m.entidad = N'Planta' AND m.guid_viejo = p.planta_id);
        IF @n > 0 THROW 57064, N'V057: hay PreciosRepuesto con planta_id que no esta en MapaLlaves ''Planta''.', 1;
        SELECT @n = COUNT(*) FROM dbo.PlanesMantenimiento p
        WHERE (p.perfil_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m WHERE m.entidad = N'TipoEquipo' AND m.guid_viejo = p.perfil_id))
           OR (p.equipo_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m WHERE m.entidad = N'Equipo' AND m.guid_viejo = p.equipo_id));
        IF @n > 0 THROW 57065, N'V057: hay PlanesMantenimiento con perfil_id o equipo_id sin llave en MapaLlaves.', 1;
        SELECT @n = COUNT(*) FROM dbo.CargasOrdenesMant c
        WHERE NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m WHERE m.entidad = N'Planta' AND m.guid_viejo = c.planta_id)
           OR NOT EXISTS (SELECT 1 FROM v2.Usuarios u WHERE u.usuario_id = c.cargado_por)
           OR (c.confirmado_por IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Usuarios u WHERE u.usuario_id = c.confirmado_por));
        IF @n > 0 THROW 57066, N'V057: hay CargasOrdenesMant con planta o usuario sin equivalente en v2.', 1;

        -- Minado: las filas VIVAS de Intervenciones deben traducirse; las de CargasOrdenesMant deben existir en la tabla nueva (se comprueba tras copiar)
        SELECT @n = COUNT(*) FROM v2.MinadoFila f
        WHERE f.Tabla = 'IntervencionesMantenimiento' AND f.pendiente_dia3 = 1 AND f.Estado IN ('OK', 'ERROR', 'CORREGIDA')
          AND NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m WHERE m.entidad = N'Intervencion' AND m.guid_viejo = TRY_CONVERT(uniqueidentifier, f.Clave));
        IF @n > 0
        BEGIN
            SET @m = CONCAT(N'V057: ', @n, N' fila(s) viva(s) de MinadoFila (IntervencionesMantenimiento) sin llave ''Intervencion'' en MapaLlaves.');
            THROW 57073, @m, 1;
        END;

        BEGIN TRANSACTION;

        -- ---------- DDL ----------
        -- 1) CargasOrdenesMant (Excel de SAP: BORRADOR -> CONFIRMADO con huella)
        CREATE TABLE v2.CargasOrdenesMant (
            carga_id       int IDENTITY(1, 1) NOT NULL CONSTRAINT PK_v2_CargasOrdMant PRIMARY KEY,
            planta_num     tinyint        NOT NULL CONSTRAINT FK_v2_CargasOrdMant_planta REFERENCES v2.Plantas (planta_num),
            estado         varchar(10)    NOT NULL CONSTRAINT DF_v2_CargasOrdMant_estado DEFAULT 'BORRADOR'
                           CONSTRAINT CK_v2_CargasOrdMant_estado CHECK (estado IN ('BORRADOR', 'CONFIRMADO')),
            filas          int            NOT NULL CONSTRAINT CK_v2_CargasOrdMant_filas CHECK (filas >= 0),
            sin_clasificar int            NOT NULL CONSTRAINT DF_v2_CargasOrdMant_sincl DEFAULT 0,
            columna_tipo   nvarchar(100)  NULL,
            archivo_hash   varbinary(32)  NULL,
            cargado_por    uniqueidentifier NOT NULL CONSTRAINT FK_v2_CargasOrdMant_cargado REFERENCES v2.Usuarios (usuario_id),
            cargado_en     datetime2(3)   NOT NULL CONSTRAINT DF_v2_CargasOrdMant_cargado DEFAULT SYSUTCDATETIME(),
            confirmado_por uniqueidentifier NULL CONSTRAINT FK_v2_CargasOrdMant_conf REFERENCES v2.Usuarios (usuario_id),
            confirmado_en  datetime2(3)   NULL,
            CONSTRAINT CK_v2_CargasOrdMant_conf CHECK (estado = 'BORRADOR' OR (confirmado_en IS NOT NULL AND archivo_hash IS NOT NULL AND sin_clasificar = 0))
        );

        -- 2) Repuestos (absorbe TiposComponente: mismos ids que tipo_componente_id; ver cabecera)
        CREATE TABLE v2.Repuestos (
            repuesto_id     smallint     NOT NULL CONSTRAINT PK_v2_Repuestos PRIMARY KEY,
            codigo          varchar(30)  NOT NULL CONSTRAINT UQ_v2_Repuestos_codigo UNIQUE,
            nombre          nvarchar(150) NOT NULL,
            es_serializado  bit          NOT NULL CONSTRAINT DF_v2_Repuestos_serial DEFAULT 0,
            grupo_equipo    varchar(30)  NULL,
            tipo_equipo_num smallint     NULL CONSTRAINT FK_v2_Repuestos_tipo REFERENCES v2.TiposEquipo (tipo_equipo_num),
            generico_id     smallint     NULL CONSTRAINT FK_v2_Repuestos_generico REFERENCES v2.Repuestos (repuesto_id),
            unidad          varchar(6)   NOT NULL CONSTRAINT DF_v2_Repuestos_unidad DEFAULT 'UND',
            codigo_sap      varchar(20)  NULL,
            activo          bit          NOT NULL CONSTRAINT DF_v2_Repuestos_activo DEFAULT 1
        );

        -- 3) PreciosRepuesto (planta NULL = todas las plantas)
        CREATE TABLE v2.PreciosRepuesto (
            precio_id   int IDENTITY(1, 1) NOT NULL CONSTRAINT PK_v2_PreciosRepuesto PRIMARY KEY,
            repuesto_id smallint     NOT NULL CONSTRAINT FK_v2_PrecRep_repuesto REFERENCES v2.Repuestos (repuesto_id),
            planta_num  tinyint      NULL CONSTRAINT FK_v2_PrecRep_planta REFERENCES v2.Plantas (planta_num),
            desde       date         NOT NULL,
            hasta       date         NULL,
            cop_unidad  decimal(12, 2) NOT NULL CONSTRAINT CK_v2_PrecRep_cop CHECK (cop_unidad >= 0),
            fuente      nvarchar(300) NOT NULL,
            CONSTRAINT CK_v2_PrecRep_fechas CHECK (hasta IS NULL OR hasta >= desde)
        );
        CREATE UNIQUE INDEX UX_v2_PrecRep_vigente ON v2.PreciosRepuesto (planta_num, repuesto_id) WHERE hasta IS NULL;

        -- 4) PlanesMantenimiento: base CALENDARIO (dias) | HORAS (horas de marcha) | CONDICION (variable, limite, sentido, duracion)
        CREATE TABLE v2.PlanesMantenimiento (
            plan_id         int IDENTITY(1, 1) NOT NULL CONSTRAINT PK_v2_PlanesMant PRIMARY KEY,
            tipo_equipo_num smallint     NULL CONSTRAINT FK_v2_PlanesMant_tipo REFERENCES v2.TiposEquipo (tipo_equipo_num),
            equipo_num      smallint     NULL CONSTRAINT FK_v2_PlanesMant_equipo REFERENCES v2.Equipos (equipo_num),
            base            varchar(10)  NOT NULL CONSTRAINT CK_v2_PlanesMant_base CHECK (base IN ('CALENDARIO', 'HORAS', 'CONDICION')),
            cada_dias       smallint     NULL CONSTRAINT CK_v2_PlanesMant_dias CHECK (cada_dias > 0),
            cada_horas      int          NULL CONSTRAINT CK_v2_PlanesMant_horas CHECK (cada_horas > 0),
            variable_num    smallint     NULL CONSTRAINT FK_v2_PlanesMant_variable REFERENCES v2.Variables (variable_num),
            limite          decimal(12, 3) NULL,
            sentido         varchar(5)   NULL CONSTRAINT CK_v2_PlanesMant_sentido CHECK (sentido IN ('MAYOR', 'MENOR')),
            duracion_min    int          NULL CONSTRAINT CK_v2_PlanesMant_dur CHECK (duracion_min > 0),
            vigente_desde   date         NOT NULL,
            vigente_hasta   date         NULL,
            CONSTRAINT CK_v2_PlanesMant_dueno CHECK (tipo_equipo_num IS NOT NULL OR equipo_num IS NOT NULL),
            CONSTRAINT CK_v2_PlanesMant_base_valor CHECK ((base = 'CALENDARIO' AND cada_dias IS NOT NULL)
                OR (base = 'HORAS' AND cada_horas IS NOT NULL)
                OR (base = 'CONDICION' AND variable_num IS NOT NULL AND limite IS NOT NULL AND sentido IS NOT NULL AND duracion_min IS NOT NULL)),
            CONSTRAINT CK_v2_PlanesMant_vigencia CHECK (vigente_hasta IS NULL OR vigente_hasta >= vigente_desde)
        );

        -- 5) Intervenciones (la orden de mantenimiento; conserva los nombres de columna de la vieja que usan los R__*_v2)
        CREATE TABLE v2.Intervenciones (
            intervencion_num        int IDENTITY(1, 1) NOT NULL CONSTRAINT PK_v2_Intervenciones PRIMARY KEY,
            equipo_num              smallint     NULL CONSTRAINT FK_v2_Interv_equipo REFERENCES v2.Equipos (equipo_num),
            motor_id                smallint     NULL CONSTRAINT FK_v2_Interv_motor REFERENCES v2.Motores (motor_id),
            tipo_mantenimiento      varchar(20)  NOT NULL CONSTRAINT CK_v2_Interv_tipo CHECK (tipo_mantenimiento IN ('ELECTRICO', 'MECANICO')),
            subtipo                 varchar(50)  NULL,
            clase                   varchar(12)  NOT NULL CONSTRAINT CK_v2_Interv_clase CHECK (clase IN ('PREVENTIVO', 'CORRECTIVO', 'INSPECCION')),
            estado                  varchar(16)  NOT NULL CONSTRAINT CK_v2_Interv_estado CHECK (estado IN ('ABIERTA', 'EN_CURSO', 'ESPERA_REPUESTO', 'CERRADA', 'ANULADA')),
            origen                  varchar(10)  NOT NULL CONSTRAINT DF_v2_Interv_origen DEFAULT 'MANUAL' CONSTRAINT CK_v2_Interv_origen CHECK (origen IN ('MANUAL', 'MINADO', 'ARCHIVO')),
            prioridad               varchar(6)   NOT NULL CONSTRAINT DF_v2_Interv_prio DEFAULT 'NORMAL' CONSTRAINT CK_v2_Interv_prio CHECK (prioridad IN ('NORMAL', 'ALTA')),
            especialidad            varchar(9)   NULL CONSTRAINT CK_v2_Interv_especialidad CHECK (especialidad IN ('MECANICA', 'ELECTRICA')),
            numero_sap              varchar(20)  NULL,
            carga_id                int          NULL CONSTRAINT FK_v2_Interv_carga REFERENCES v2.CargasOrdenesMant (carga_id),
            fecha_programada_sap    date         NULL,
            fecha_sugerida_vertex   date         NULL,
            fecha_ultima_sap        date         NULL,
            fecha_inicio            datetime2(3) NOT NULL,
            fecha_fin               datetime2(3) NULL,
            retirado_en             datetime2(0) NULL,
            regreso_en              datetime2(0) NULL,
            llegada_lugar_en        datetime2(0) NULL,
            trabajo_min             int          NULL,
            espera_repuesto_min     int          NULL,
            horas_reales_al_ejecutar decimal(9, 2) NULL,
            condicion               nvarchar(200) NULL,
            ubicacion_id            smallint     NULL CONSTRAINT FK_v2_Interv_ubicacion REFERENCES v2.Ubicaciones (ubicacion_id),
            repuesto_id             smallint     NULL CONSTRAINT FK_v2_Interv_repuesto REFERENCES v2.Repuestos (repuesto_id),
            causa_id                smallint     NULL CONSTRAINT FK_v2_Interv_causa REFERENCES v2.CausasParo (causa_id),
            paro_id                 bigint       NULL CONSTRAINT FK_v2_Interv_paro REFERENCES v2.Paros (paro_id),
            reinicia_ciclo          bit          NOT NULL,
            fecha_corte_ciclo       datetime2(3) NULL,
            es_retroactivo          bit          NOT NULL,
            registrado_por          uniqueidentifier NOT NULL CONSTRAINT FK_v2_Interv_usuario REFERENCES v2.Usuarios (usuario_id),
            motivo                  nvarchar(500) NOT NULL,
            hallazgos               nvarchar(2000) NULL,
            acciones                nvarchar(2000) NULL,
            creado_en               datetime2(3) NOT NULL CONSTRAINT DF_v2_Interv_creado DEFAULT SYSUTCDATETIME(),
            CONSTRAINT CK_v2_Interv_cerrada_fin CHECK (estado <> 'CERRADA' OR fecha_fin IS NOT NULL),
            CONSTRAINT CK_v2_Interv_regreso CHECK (regreso_en IS NULL OR regreso_en >= retirado_en),
            CONSTRAINT CK_v2_Interv_llegada CHECK (llegada_lugar_en IS NULL OR retirado_en IS NULL OR llegada_lugar_en >= retirado_en)
        );
        CREATE INDEX IX_v2_Interv_equipo ON v2.Intervenciones (equipo_num, fecha_inicio);
        CREATE INDEX IX_v2_Interv_pendientes ON v2.Intervenciones (especialidad, estado, fecha_programada_sap)
            WHERE estado IN ('ABIERTA', 'EN_CURSO', 'ESPERA_REPUESTO');
        CREATE UNIQUE INDEX UX_v2_Interv_numero_sap ON v2.Intervenciones (numero_sap) WHERE numero_sap IS NOT NULL;

        -- 6) IntervencionPersonal (horas-hombre por orden; el tecnico es un v2.Usuarios con personal_codigo)
        CREATE TABLE v2.IntervencionPersonal (
            intervencion_num int NOT NULL CONSTRAINT FK_v2_IntPers_interv REFERENCES v2.Intervenciones (intervencion_num),
            usuario_id       uniqueidentifier NOT NULL CONSTRAINT FK_v2_IntPers_usuario REFERENCES v2.Usuarios (usuario_id),
            horas            decimal(6, 2) NOT NULL CONSTRAINT CK_v2_IntPers_horas CHECK (horas > 0 AND horas <= 200),
            CONSTRAINT PK_v2_IntPers PRIMARY KEY (intervencion_num, usuario_id)
        );

        -- 7) IntervencionRepuestos (cantidad_programada = lo previsto; cantidad_usada = lo consumido)
        CREATE TABLE v2.IntervencionRepuestos (
            intervencion_num    int      NOT NULL CONSTRAINT FK_v2_IntRep_interv REFERENCES v2.Intervenciones (intervencion_num),
            repuesto_id         smallint NOT NULL CONSTRAINT FK_v2_IntRep_repuesto REFERENCES v2.Repuestos (repuesto_id),
            cantidad_programada decimal(9, 2) NULL CONSTRAINT CK_v2_IntRep_prog CHECK (cantidad_programada >= 0),
            cantidad_usada      decimal(9, 2) NULL CONSTRAINT CK_v2_IntRep_usada CHECK (cantidad_usada >= 0),
            sin_existencia      bit      NOT NULL CONSTRAINT DF_v2_IntRep_sinex DEFAULT 0,
            CONSTRAINT PK_v2_IntRep PRIMARY KEY (intervencion_num, repuesto_id),
            CONSTRAINT CK_v2_IntRep_alguna CHECK (cantidad_programada IS NOT NULL OR cantidad_usada IS NOT NULL)
        );

        -- ---------- Datos ----------
        -- CargasOrdenesMant (0 filas hoy; ids conservados)
        SET IDENTITY_INSERT v2.CargasOrdenesMant ON;
        INSERT v2.CargasOrdenesMant (carga_id, planta_num, estado, filas, sin_clasificar, columna_tipo, archivo_hash, cargado_por, cargado_en, confirmado_por, confirmado_en)
        SELECT c.carga_id, pm.num_nuevo, c.estado, c.filas, c.sin_clasificar, c.columna_tipo, c.archivo_hash, c.cargado_por, c.cargado_en, c.confirmado_por, c.confirmado_en
        FROM dbo.CargasOrdenesMant c
        JOIN v2.MapaLlaves pm ON pm.entidad = N'Planta' AND pm.guid_viejo = c.planta_id;
        SET IDENTITY_INSERT v2.CargasOrdenesMant OFF;

        -- Mapa repuesto viejo -> nuevo (solo numeros): fundidos con su tipo (mismo codigo) o filas nuevas a continuacion de los tipos
        CREATE TABLE #mRep (old_id int NOT NULL PRIMARY KEY, new_id smallint NOT NULL, variante bit NOT NULL);
        INSERT #mRep (old_id, new_id, variante)
        SELECT r.repuesto_id, t.tipo_componente_id, 0
        FROM dbo.Repuestos r JOIN dbo.TiposComponente t ON t.tipo_componente_id = r.tipo_componente_id AND t.codigo = r.codigo;
        INSERT #mRep (old_id, new_id, variante)
        SELECT r.repuesto_id,
               CAST((SELECT MAX(tipo_componente_id) FROM dbo.TiposComponente) + ROW_NUMBER() OVER (ORDER BY r.repuesto_id) AS smallint), 1
        FROM dbo.Repuestos r WHERE NOT EXISTS (SELECT 1 FROM #mRep x WHERE x.old_id = r.repuesto_id);

        -- Repuestos: primero los 20 tipos (con los datos del Repuesto fundido), luego las variantes
        INSERT v2.Repuestos (repuesto_id, codigo, nombre, es_serializado, grupo_equipo, tipo_equipo_num, generico_id, unidad, codigo_sap, activo)
        SELECT t.tipo_componente_id, t.codigo, ISNULL(r.nombre, t.nombre), t.es_serializado,
               (SELECT te.codigo FROM dbo.TiposEquipo te WHERE te.tipo_equipo_num = ISNULL(r.tipo_equipo_id, t.tipo_equipo_id)),
               (SELECT pm.num_nuevo FROM v2.MapaLlaves pm WHERE pm.entidad = N'TipoEquipo' AND pm.guid_viejo = ISNULL(r.perfil_id, t.perfil_id)),
               NULL, ISNULL(r.unidad, 'UND'), r.codigo_sap, ISNULL(r.activo, 1)
        FROM dbo.TiposComponente t
        LEFT JOIN #mRep m ON m.new_id = t.tipo_componente_id AND m.variante = 0
        LEFT JOIN dbo.Repuestos r ON r.repuesto_id = m.old_id;
        INSERT v2.Repuestos (repuesto_id, codigo, nombre, es_serializado, grupo_equipo, tipo_equipo_num, generico_id, unidad, codigo_sap, activo)
        SELECT m.new_id, r.codigo, r.nombre, ISNULL(t.es_serializado, 0),
               (SELECT te.codigo FROM dbo.TiposEquipo te WHERE te.tipo_equipo_num = ISNULL(r.tipo_equipo_id, t.tipo_equipo_id)),
               (SELECT pm.num_nuevo FROM v2.MapaLlaves pm WHERE pm.entidad = N'TipoEquipo' AND pm.guid_viejo = ISNULL(r.perfil_id, t.perfil_id)),
               t.tipo_componente_id, r.unidad, r.codigo_sap, r.activo
        FROM dbo.Repuestos r
        JOIN #mRep m ON m.old_id = r.repuesto_id AND m.variante = 1
        LEFT JOIN dbo.TiposComponente t ON t.tipo_componente_id = r.tipo_componente_id;

        -- PreciosRepuesto (ids conservados)
        SET IDENTITY_INSERT v2.PreciosRepuesto ON;
        INSERT v2.PreciosRepuesto (precio_id, repuesto_id, planta_num, desde, hasta, cop_unidad, fuente)
        SELECT p.precio_id, m.new_id, pm.num_nuevo, p.desde, p.hasta, p.cop_unidad, p.fuente
        FROM dbo.PreciosRepuesto p
        JOIN #mRep m ON m.old_id = p.repuesto_id
        LEFT JOIN v2.MapaLlaves pm ON pm.entidad = N'Planta' AND pm.guid_viejo = p.planta_id;
        SET IDENTITY_INSERT v2.PreciosRepuesto OFF;

        -- PlanesMantenimiento (ids conservados; perfil -> tipo_equipo_num)
        SET IDENTITY_INSERT v2.PlanesMantenimiento ON;
        INSERT v2.PlanesMantenimiento (plan_id, tipo_equipo_num, equipo_num, base, cada_dias, cada_horas, vigente_desde, vigente_hasta)
        SELECT p.plan_id, mt.num_nuevo, me.num_nuevo, p.base, p.cada_dias, p.cada_horas, p.vigente_desde, p.vigente_hasta
        FROM dbo.PlanesMantenimiento p
        LEFT JOIN v2.MapaLlaves mt ON mt.entidad = N'TipoEquipo' AND mt.guid_viejo = p.perfil_id
        LEFT JOIN v2.MapaLlaves me ON me.entidad = N'Equipo' AND me.guid_viejo = p.equipo_id;
        SET IDENTITY_INSERT v2.PlanesMantenimiento OFF;

        -- Intervenciones (llave 'Intervencion' de MapaLlaves REUSADA)
        SET IDENTITY_INSERT v2.Intervenciones ON;
        INSERT v2.Intervenciones (intervencion_num, equipo_num, motor_id, tipo_mantenimiento, subtipo, clase, estado, origen, prioridad, especialidad, numero_sap, carga_id,
                                  fecha_programada_sap, fecha_ultima_sap, fecha_inicio, fecha_fin, retirado_en, regreso_en, llegada_lugar_en, trabajo_min, espera_repuesto_min,
                                  ubicacion_id, repuesto_id, causa_id, paro_id, reinicia_ciclo, fecha_corte_ciclo, es_retroactivo, registrado_por, motivo, hallazgos, acciones, creado_en)
        SELECT mi.num_nuevo, me.num_nuevo, mm.num_nuevo, i.tipo_mantenimiento, i.subtipo, i.clase, i.estado, i.origen, i.prioridad, i.especialidad, i.numero_sap, i.carga_id,
               i.fecha_programada, i.fecha_ultima_sap, i.fecha_inicio, i.fecha_fin, i.retirado_en, i.regreso_en, i.llegada_lugar_en, i.trabajo_min, i.espera_repuesto_min,
               i.lugar_zona_id, i.tipo_componente_id, i.causa_id, i.paro_id, i.reinicia_ciclo, i.fecha_corte_ciclo, i.es_retroactivo, i.registrado_por, i.motivo, i.hallazgos, i.acciones, i.creado_en
        FROM dbo.IntervencionesMantenimiento i
        JOIN v2.MapaLlaves mi ON mi.entidad = N'Intervencion' AND mi.guid_viejo = i.intervencion_id
        LEFT JOIN v2.MapaLlaves me ON me.entidad = N'Equipo' AND me.guid_viejo = i.equipo_id
        LEFT JOIN v2.MapaLlaves mm ON mm.entidad = N'Motor' AND mm.guid_viejo = i.motor_id;
        SET IDENTITY_INSERT v2.Intervenciones OFF;

        INSERT v2.IntervencionPersonal (intervencion_num, usuario_id, horas)
        SELECT mi.num_nuevo, u.usuario_id, ip.horas
        FROM dbo.IntervencionPersonal ip
        JOIN v2.MapaLlaves mi ON mi.entidad = N'Intervencion' AND mi.guid_viejo = ip.intervencion_id
        JOIN dbo.Personal p ON p.personal_id = ip.personal_id
        JOIN v2.Usuarios u ON u.personal_codigo = p.codigo;

        INSERT v2.IntervencionRepuestos (intervencion_num, repuesto_id, cantidad_programada, cantidad_usada, sin_existencia)
        SELECT mi.num_nuevo, m.new_id, NULL, ir.cantidad, ir.sin_existencia
        FROM dbo.IntervencionRepuestos ir
        JOIN v2.MapaLlaves mi ON mi.entidad = N'Intervencion' AND mi.guid_viejo = ir.intervencion_id
        JOIN #mRep m ON m.old_id = ir.repuesto_id;

        -- ---------- FK pendientes en otras tablas (con deteccion de huerfanos) ----------
        SELECT @n = COUNT(*) FROM v2.Paros p
        WHERE p.intervencion_num IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Intervenciones i WHERE i.intervencion_num = p.intervencion_num);
        IF @n > 0
        BEGIN
            SET @m = CONCAT(N'V057 FK_v2_Paros_intervencion: ', @n, N' fila(s) de v2.Paros.intervencion_num sin padre en v2.Intervenciones.');
            THROW 57070, @m, 1;
        END;
        ALTER TABLE v2.Paros WITH CHECK ADD CONSTRAINT FK_v2_Paros_intervencion FOREIGN KEY (intervencion_num) REFERENCES v2.Intervenciones (intervencion_num);

        SELECT @n = COUNT(*) FROM v2.CiclosMotor c
        WHERE c.intervencion_num IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Intervenciones i WHERE i.intervencion_num = c.intervencion_num);
        IF @n > 0
        BEGIN
            SET @m = CONCAT(N'V057 FK_v2_Ciclos_intervencion: ', @n, N' fila(s) de v2.CiclosMotor.intervencion_num sin padre en v2.Intervenciones.');
            THROW 57071, @m, 1;
        END;
        ALTER TABLE v2.CiclosMotor WITH CHECK ADD CONSTRAINT FK_v2_Ciclos_intervencion FOREIGN KEY (intervencion_num) REFERENCES v2.Intervenciones (intervencion_num);

        SELECT @n = COUNT(*) FROM v2.Componentes c WHERE NOT EXISTS (SELECT 1 FROM v2.Repuestos r WHERE r.repuesto_id = c.repuesto_id);
        IF @n > 0
        BEGIN
            SET @m = CONCAT(N'V057 FK_v2_Componentes_repuesto: ', @n, N' fila(s) de v2.Componentes.repuesto_id sin padre en v2.Repuestos.');
            THROW 57072, @m, 1;
        END;
        ALTER TABLE v2.Componentes WITH CHECK ADD CONSTRAINT FK_v2_Componentes_repuesto FOREIGN KEY (repuesto_id) REFERENCES v2.Repuestos (repuesto_id);

        -- ---------- Minado: traduccion de las filas pendiente_dia3 = 1 de Mantenimiento ----------
        SELECT @n = COUNT(*) FROM v2.MinadoFila f
        WHERE f.Tabla = 'CargasOrdenesMant' AND f.pendiente_dia3 = 1 AND f.Estado IN ('OK', 'ERROR', 'CORREGIDA')
          AND NOT EXISTS (SELECT 1 FROM v2.CargasOrdenesMant c WHERE c.carga_id = TRY_CONVERT(int, f.Clave));
        IF @n > 0 THROW 57074, N'V057: hay filas vivas de MinadoFila (CargasOrdenesMant) cuya carga no existe en v2.CargasOrdenesMant.', 1;

        UPDATE f SET Tabla = 'Intervenciones',
                     Clave = CONVERT(varchar(100), ISNULL(CONVERT(varchar(10), m.num_nuevo), CONCAT('viejo:', f.Clave))),
                     pendiente_dia3 = 0
        FROM v2.MinadoFila f
        LEFT JOIN v2.MapaLlaves m ON m.entidad = N'Intervencion' AND m.guid_viejo = TRY_CONVERT(uniqueidentifier, f.Clave)
        WHERE f.Tabla = 'IntervencionesMantenimiento' AND f.pendiente_dia3 = 1;
        SET @n = @@ROWCOUNT;
        PRINT CONCAT(N'V057 A: ', @n, N' fila(s) de MinadoFila traducidas IntervencionesMantenimiento -> Intervenciones.');

        UPDATE v2.MinadoFila SET pendiente_dia3 = 0 WHERE Tabla = 'CargasOrdenesMant' AND pendiente_dia3 = 1;
        SET @n = @@ROWCOUNT;
        PRINT CONCAT(N'V057 A: ', @n, N' fila(s) de MinadoFila de CargasOrdenesMant marcadas pendiente_dia3 = 0.');

        UPDATE v2.MinadoChequeo SET Tabla = 'Intervenciones', pendiente_dia3 = 0 WHERE Tabla = 'IntervencionesMantenimiento' AND pendiente_dia3 = 1;
        SET @n = @@ROWCOUNT;
        PRINT CONCAT(N'V057 A: ', @n, N' chequeo(s) de MinadoChequeo traducidos a Intervenciones.');
        UPDATE v2.MinadoChequeo SET pendiente_dia3 = 0 WHERE Tabla = 'CargasOrdenesMant' AND pendiente_dia3 = 1;

        COMMIT TRANSACTION;
        PRINT N'V057 etapa A: tablas v2 de Mantenimiento creadas y copiadas; FK en Paros, CiclosMotor y Componentes; minado traducido.';
    END
    ELSE PRINT N'V057 etapa A: las 7 tablas v2 de Mantenimiento ya existen; solo se verifica.';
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
    DECLARE @c TABLE (tabla nvarchar(60), origen int, destino int);
    INSERT @c (tabla, origen, destino)
    SELECT v.tabla, v.origen, v.destino FROM (VALUES
        (N'Intervenciones',        (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento), (SELECT COUNT(*) FROM v2.Intervenciones)),
        (N'Intervenciones = llave ''Intervencion''', (SELECT COUNT(*) FROM v2.MapaLlaves WHERE entidad = N'Intervencion'), (SELECT COUNT(*) FROM v2.Intervenciones)),
        (N'IntervencionPersonal',  (SELECT COUNT(*) FROM dbo.IntervencionPersonal),  (SELECT COUNT(*) FROM v2.IntervencionPersonal)),
        (N'IntervencionRepuestos', (SELECT COUNT(*) FROM dbo.IntervencionRepuestos), (SELECT COUNT(*) FROM v2.IntervencionRepuestos)),
        (N'PlanesMantenimiento',   (SELECT COUNT(*) FROM dbo.PlanesMantenimiento),   (SELECT COUNT(*) FROM v2.PlanesMantenimiento)),
        (N'CargasOrdenesMant',     (SELECT COUNT(*) FROM dbo.CargasOrdenesMant),     (SELECT COUNT(*) FROM v2.CargasOrdenesMant)),
        (N'PreciosRepuesto',       (SELECT COUNT(*) FROM dbo.PreciosRepuesto),       (SELECT COUNT(*) FROM v2.PreciosRepuesto)),
        (N'Repuestos (tipos + repuestos no fundidos)',
            (SELECT COUNT(*) FROM dbo.TiposComponente) + (SELECT COUNT(*) FROM dbo.Repuestos r WHERE NOT EXISTS
                (SELECT 1 FROM dbo.TiposComponente t WHERE t.tipo_componente_id = r.tipo_componente_id AND t.codigo = r.codigo)),
            (SELECT COUNT(*) FROM v2.Repuestos)),
        (N'Repuestos: codigos viejos que faltan', 0, (SELECT COUNT(*) FROM dbo.Repuestos r WHERE NOT EXISTS (SELECT 1 FROM v2.Repuestos n WHERE n.codigo = r.codigo))),
        (N'Tipos de componente: codigos que faltan', 0, (SELECT COUNT(*) FROM dbo.TiposComponente t WHERE NOT EXISTS (SELECT 1 FROM v2.Repuestos n WHERE n.repuesto_id = t.tipo_componente_id AND n.codigo = t.codigo))),
        (N'Horas-hombre (suma)',   (SELECT CAST(ISNULL(SUM(horas), 0) AS decimal(12, 2)) FROM dbo.IntervencionPersonal), (SELECT CAST(ISNULL(SUM(horas), 0) AS decimal(12, 2)) FROM v2.IntervencionPersonal)),
        (N'Repuestos usados (suma)', (SELECT CAST(ISNULL(SUM(cantidad), 0) AS decimal(12, 2)) FROM dbo.IntervencionRepuestos), (SELECT CAST(ISNULL(SUM(cantidad_usada), 0) AS decimal(12, 2)) FROM v2.IntervencionRepuestos)),
        (N'Paros con intervencion', (SELECT COUNT(*) FROM v2.Paros WHERE intervencion_num IS NOT NULL), (SELECT COUNT(*) FROM v2.Paros p JOIN v2.Intervenciones i ON i.intervencion_num = p.intervencion_num)),
        (N'CiclosMotor con intervencion', (SELECT COUNT(*) FROM v2.CiclosMotor WHERE intervencion_num IS NOT NULL), (SELECT COUNT(*) FROM v2.CiclosMotor c JOIN v2.Intervenciones i ON i.intervencion_num = c.intervencion_num)),
        (N'Componentes con repuesto', (SELECT COUNT(*) FROM dbo.Componentes), (SELECT COUNT(*) FROM v2.Componentes c JOIN v2.Repuestos r ON r.repuesto_id = c.repuesto_id)),
        (N'Minado: filas de Intervenciones', (SELECT COUNT(*) FROM dbo.MinadoFila WHERE Tabla = N'IntervencionesMantenimiento'), (SELECT COUNT(*) FROM v2.MinadoFila WHERE Tabla = 'Intervenciones')),
        (N'Minado: Chequeos de Intervenciones', (SELECT COUNT(*) FROM dbo.MinadoChequeo WHERE Tabla = N'IntervencionesMantenimiento'), (SELECT COUNT(*) FROM v2.MinadoChequeo WHERE Tabla = 'Intervenciones')),
        (N'Minado: pendientes de Mantenimiento que quedan', 0, (SELECT COUNT(*) FROM v2.MinadoFila WHERE Tabla IN ('IntervencionesMantenimiento', 'CargasOrdenesMant') AND pendiente_dia3 = 1)
                                                            + (SELECT COUNT(*) FROM v2.MinadoChequeo WHERE Tabla IN ('IntervencionesMantenimiento', 'CargasOrdenesMant') AND pendiente_dia3 = 1)),
        (N'Minado: filas vivas sin origen', 0, (SELECT COUNT(*) FROM v2.MinadoFila f WHERE f.Tabla = 'Intervenciones' AND f.Estado IN ('OK', 'ERROR', 'CORREGIDA')
                                                  AND NOT EXISTS (SELECT 1 FROM v2.Intervenciones i WHERE CONVERT(varchar(100), i.intervencion_num) = f.Clave))),
        (N'FK creadas (Paros, CiclosMotor, Componentes)', 3, (SELECT COUNT(*) FROM sys.foreign_keys WHERE name IN (N'FK_v2_Paros_intervencion', N'FK_v2_Ciclos_intervencion', N'FK_v2_Componentes_repuesto') AND is_not_trusted = 0))
    ) v (tabla, origen, destino);

    SELECT @n = COUNT(*) FROM @c WHERE origen <> destino;
    IF @n > 0
    BEGIN
        SET @m = (SELECT TOP (1) CONCAT(N'V057 B: ', tabla, N': origen ', origen, N' <> destino ', destino) FROM @c WHERE origen <> destino ORDER BY tabla);
        SET @m = CONCAT(@m, N' (', @n, N' conteo(s) distinto(s)).');
        THROW 57080, @m, 1;
    END;

    -- Misma intervencion, mismos datos propios (por la llave 'Intervencion')
    SELECT @n = COUNT(*)
    FROM dbo.IntervencionesMantenimiento o
    JOIN v2.MapaLlaves k ON k.entidad = N'Intervencion' AND k.guid_viejo = o.intervencion_id
    JOIN v2.Intervenciones d ON d.intervencion_num = k.num_nuevo
    WHERE d.fecha_inicio <> o.fecha_inicio OR ISNULL(d.fecha_fin, '1900-01-01') <> ISNULL(o.fecha_fin, '1900-01-01')
       OR d.clase <> o.clase OR d.estado <> o.estado OR d.reinicia_ciclo <> o.reinicia_ciclo
       OR ISNULL(d.fecha_corte_ciclo, '1900-01-01') <> ISNULL(o.fecha_corte_ciclo, '1900-01-01') OR d.creado_en <> o.creado_en
       OR ISNULL(d.retirado_en, '1900-01-01') <> ISNULL(o.retirado_en, '1900-01-01')
       OR ISNULL(d.paro_id, 0) <> ISNULL(o.paro_id, 0) OR ISNULL(d.numero_sap, '') <> ISNULL(o.numero_sap, '')
       OR CASE WHEN d.equipo_num IS NULL THEN 0 ELSE 1 END <> CASE WHEN o.equipo_id IS NULL THEN 0 ELSE 1 END
       OR CASE WHEN d.motor_id IS NULL THEN 0 ELSE 1 END <> CASE WHEN o.motor_id IS NULL THEN 0 ELSE 1 END;
    IF @n > 0 THROW 57081, N'V057 B: hay intervenciones con fechas, clase, estado, paro, numero_sap, equipo o motor distintos del origen.', 1;

    -- Horas NULL / fechas fuera de orden: informe (son datos reales; la revision del minado las marca)
    SELECT @n = COUNT(*) FROM v2.Intervenciones WHERE fecha_fin < fecha_inicio OR regreso_en < retirado_en;
    PRINT CONCAT(N'V057 B: ', @n, N' intervencion(es) con fecha_fin < fecha_inicio o regreso_en < retirado_en (INTERVENCION_FECHAS_INVERTIDAS las marca).');
    SELECT @n = COUNT(*) FROM v2.MinadoFila WHERE Clave LIKE 'viejo:%' AND Tabla = 'Intervenciones';
    PRINT CONCAT(N'V057 B: ', @n, N' fila(s) historicas de Intervenciones en MinadoFila con Clave ''viejo:<guid>'' (origen inexistente).');
    SELECT @n = COUNT(*) FROM v2.AsignacionesEquipo WHERE intervencion IS NOT NULL;
    PRINT CONCAT(N'V057 B: v2.AsignacionesEquipo.intervencion sigue guid (', @n, N' fila(s) con valor): pendiente de decision.');
    SET @m = CONCAT(N'V057 B: ', (SELECT COUNT(*) FROM v2.Intervenciones), N' intervenciones, ', (SELECT COUNT(*) FROM v2.IntervencionPersonal), N' de personal, ',
                    (SELECT COUNT(*) FROM v2.IntervencionRepuestos), N' de repuestos, ', (SELECT COUNT(*) FROM v2.PlanesMantenimiento), N' planes, ',
                    (SELECT COUNT(*) FROM v2.Repuestos), N' repuestos, ', (SELECT COUNT(*) FROM v2.PreciosRepuesto), N' precios, ', (SELECT COUNT(*) FROM v2.CargasOrdenesMant), N' cargas.');
    PRINT @m;
    PRINT N'V057 B: conteos origen = destino y comprobaciones OK.';
END TRY
BEGIN CATCH
    THROW;
END CATCH
GO
SET NOEXEC OFF;
GO
