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
-- V059__v2_energia_retencion.sql   (F07, grupo Energia y Retencion: 4 tablas nuevas en v2; ResumenDiarioEquipo y ResumenDiarioCaja ya existen por V075-V079)
-- ESCRITA, SIN APLICAR. Ejecutar solo en VERTEX_V2:
--   sqlcmd -S localhost -E -d VERTEX_V2 -I -i V059__v2_energia_retencion.sql
-- Requiere V049 (v2.MapaLlaves), V050 (v2.Plantas), V053/V057 (v2.Intervenciones), V056 (dbo.fn_vx_modo_demo_v2), V070 (v2.Catalogos, v2.Sistemas), V071 (v2.Usuarios).
-- No toca tablas de Produccion (V058). NO borra ni altera nada de dbo. Cambio fuera de las 4 tablas nuevas: v2.AsignacionesEquipo (intervencion guid -> intervencion_num).
-- La primera linea (:on error exit) es de sqlcmd: si un lote falla, no corre el siguiente (etapa A = DDL + copia + ajuste en una transaccion; etapa T = trigger; etapa B = conteos).
--
-- MAPEO VIEJA -> NUEVA
--   TarifasEnergia (1) + CostosUnitarios (2) -> v2.CostosUnitarios (3)   UNA tabla, dos formas de fila (CK_v2_Costos_forma):
--        TARIFA  (franja_catalogo_id NOT NULL, planta_num NOT NULL, cop_kwh NOT NULL; concepto/valor_* NULL)  <- TarifasEnergia (franja_valor_id = catalogo_id: los ids de Catalogos se conservaron)
--        COSTO   (concepto_catalogo_id NOT NULL, planta_num NULL = todas; valor_cop o rango min/max)         <- CostosUnitarios (concepto_valor_id = catalogo_id)
--        Nombres que ya usa R__sp_vx_graficas_series_v2: planta_num, franja_catalogo_id, cop_kwh, desde, hasta. costo_id NUEVO (identity; las ids viejas no se conservan: nada las referencia).
--        Vigencia: un solo registro vigente (hasta NULL) por (planta, franja, concepto).
--   ArchivosMensuales (0) + CopiasArchivoMensual (0) + CompilacionesMensuales (0) -> v2.ArchivosDetalle   archivo_id CONSERVADO (identity).
--        Fila de ARCHIVO (tipo GRAFICA | DATOS_5MIN): planta_num, mes, sistema_id (linea_id -> MapaLlaves 'Sistema'), nombre_archivo, huella_sha256, tamano_bytes, filas, tablas_incluidas,
--          version_formato, generado_en, generado_por, + 4 copias como columnas (USB, CORREO_1, CORREO_2, DRIVE): copia_<d>_en / _verificado_en / _huella_ok / _referencia / _por / _nota
--          (copiado_en, verificado_en, huella_ok, referencia, registrado_por, nota de cada CopiasArchivoMensual; UQ viejo = una copia por destino, por eso cabe en columnas).
--        Fila de COMPILACION (tipo COMPILACION, mes-nivel, sistema_id NULL, sin archivo ni huella): estado (COMPILADO|ARCHIVADO|PURGADO), filas (= filas_detalle), filas_resumen, compilado_utc,
--          purga_iniciada_utc, purgado_utc, filas_purgadas, parametros_json, parametros_hash, filas_ancha, filas_nodo, archivado_en. planta_num = la planta unica (la vieja no la tenia).
--        Nombres que ya usan los R__*_v2: mes (date, dia 1), tipo, filas, purgado_utc (sp_vx_sesion_resolver_v2, sp_vx_restauracion_comparar_v2 con tipo = 'DATOS_5MIN').
--        HUELLAS: huella_sha256, nombre_archivo, tamano_bytes y filas se copian byte a byte (etapa B compara fila a fila con el origen). Los nombres de tabla escritos DENTRO de los archivos
--          sellados (archivo-formato.ts) se resuelven con v2.MapaLlaves.tabla_vieja: el mapa es permanente y esta migracion no lo toca.
--   EjecucionesMantenimiento (76) -> v2.TareasProgramadas   (historial de compilacion/purga: NO es de mantenimiento). tarea_id = ejecucion_id CONSERVADO. tipo COMPILAR|PURGAR, inicio_utc,
--        fin_utc, filas, resultado (OK|ERROR|OMITIDA), mensaje. NUEVAS: mes, programada_utc, origen, usuario_id. Una fila SIN inicio_utc/resultado es una tarea PROGRAMADA aun no ejecutada.
--   GraficasGuardadas (0) + GraficasMensuales (0) -> v2.GraficasGuardadas   tipo VISTA (grafica guardada de un usuario: usuario_id, nombre, variables_json, rango) | MENSUAL (svg del mes por
--        sistema: mes, sistema_id, svg, svg_comprimido). grafica_id de las VISTA CONSERVADO; las MENSUAL siguen despues. linea (int) se descarta: sistema_id lo reemplaza (se comprueba = Sistemas.numero).
--   ResumenMensualToma / ResumenMensualNodo / ResumenMensualEquipo / ResumenMensualLinea -> CONSULTAS sobre v2.ResumenDiarioEquipo / v2.ResumenDiarioCaja (no hay tabla; nada que migrar aqui).
--
-- AJUSTE v2.AsignacionesEquipo: agrega intervencion_num int NULL con FK_v2_Asig_intervencion -> v2.Intervenciones; traduce la columna guid `intervencion` por MapaLlaves 'Intervencion';
--   comprueba (filas con guid) = (filas con numero) y SOLO ENTONCES quita la columna guid. Ningun R__*_v2.sql la usa (verificado con grep); si hay dependencias en la base, THROW.
--
-- TRIGGER: TR_v2_ArchivosDetalle_no_borrar (INSTEAD OF DELETE, fusiona TR_ArchMes_no_borrar + TR_CopiaArch_no_borrar) con el interruptor dbo.fn_vx_modo_demo_v2() (patron V056: 1 = deja borrar, 0 = bloquea).
--   Es el trigger 1 de pendientes_dia3/triggers_dia3.sql ya adaptado a v2; los otros triggers de ese archivo NO son de este grupo.
--
-- MINADO: no hay filas de MinadoFila/MinadoChequeo de estas tablas (se comprueba; si hubiera con pendiente_dia3 = 1, THROW).
-- IDEMPOTENTE: si las 4 tablas existen, la etapa A solo completa el ajuste de AsignacionesEquipo si falta; la B solo verifica (correrla justo tras A: los conteos son iguales al origen). Estado parcial
--   (1 a 3 tablas existentes) = THROW. No inserta en schema_migrations. Sin ONLINE=ON.
--
-- REVERSA (en este orden):
--   DROP TRIGGER v2.TR_v2_ArchivosDetalle_no_borrar;
--   DROP TABLE v2.GraficasGuardadas; DROP TABLE v2.TareasProgramadas; DROP TABLE v2.ArchivosDetalle; DROP TABLE v2.CostosUnitarios;
--   AsignacionesEquipo: ALTER TABLE v2.AsignacionesEquipo ADD intervencion uniqueidentifier NULL;
--     UPDATE a SET a.intervencion = m.guid_viejo FROM v2.AsignacionesEquipo a JOIN v2.MapaLlaves m ON m.entidad = N'Intervencion' AND m.num_nuevo = a.intervencion_num;
--     ALTER TABLE v2.AsignacionesEquipo DROP CONSTRAINT FK_v2_Asig_intervencion; ALTER TABLE v2.AsignacionesEquipo DROP COLUMN intervencion_num;
-- ============================================================
SET NOCOUNT ON;
GO

IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'V059: solo se ejecuta en VERTEX_V2 (base actual: %s).', 16, 1, N'otra');
    SET NOEXEC ON;
END;
GO

-- ====================================================================
-- ETAPA A: comprobaciones, DDL, copia y ajuste de AsignacionesEquipo (una transaccion)
-- ====================================================================
DECLARE @n_exist int, @n int, @m nvarchar(2000), @planta tinyint, @con_guid int, @con_num int, @hay_guid bit, @hay_num bit, @hacer_tablas bit, @hacer_ajuste bit;

BEGIN TRY
    IF OBJECT_ID(N'v2.MapaLlaves', N'U') IS NULL OR OBJECT_ID(N'v2.Plantas', N'U') IS NULL OR OBJECT_ID(N'v2.Sistemas', N'U') IS NULL OR OBJECT_ID(N'v2.Catalogos', N'U') IS NULL
       OR OBJECT_ID(N'v2.Usuarios', N'U') IS NULL OR OBJECT_ID(N'v2.Intervenciones', N'U') IS NULL OR OBJECT_ID(N'v2.AsignacionesEquipo', N'U') IS NULL
       OR OBJECT_ID(N'v2.MinadoFila', N'U') IS NULL OR OBJECT_ID(N'v2.MinadoChequeo', N'U') IS NULL OR OBJECT_ID(N'dbo.fn_vx_modo_demo_v2', N'FN') IS NULL
        THROW 59050, N'V059: falta V049-V057/V070/V071 (MapaLlaves, Plantas, Sistemas, Catalogos, Usuarios, Intervenciones, AsignacionesEquipo, MinadoFila, MinadoChequeo o dbo.fn_vx_modo_demo_v2 no existen).', 1;

    SELECT @n = COUNT(*) FROM (VALUES (N'ArchivosMensuales'), (N'CopiasArchivoMensual'), (N'CompilacionesMensuales'), (N'GraficasMensuales'),
                                      (N'GraficasGuardadas'), (N'TarifasEnergia'), (N'CostosUnitarios'), (N'EjecucionesMantenimiento')) t(n)
    WHERE OBJECT_ID(N'dbo.' + n, N'U') IS NULL;
    IF @n > 0
        THROW 59051, N'V059: faltan tablas viejas en dbo (ArchivosMensuales, CopiasArchivoMensual, CompilacionesMensuales, GraficasMensuales, GraficasGuardadas, TarifasEnergia, CostosUnitarios o EjecucionesMantenimiento).', 1;

    SELECT @n_exist = COUNT(*) FROM (VALUES (N'CostosUnitarios'), (N'ArchivosDetalle'), (N'TareasProgramadas'), (N'GraficasGuardadas')) t(n)
    WHERE OBJECT_ID(N'v2.' + n, N'U') IS NOT NULL;
    IF @n_exist NOT IN (0, 4)
        THROW 59052, N'V059: estado parcial (existen algunas de las 4 tablas v2 de Energia y Retencion pero no todas). Revisar a mano.', 1;

    SET @hacer_tablas = CASE WHEN @n_exist = 0 THEN 1 ELSE 0 END;
    SET @hay_guid = CASE WHEN COL_LENGTH(N'v2.AsignacionesEquipo', N'intervencion') IS NOT NULL THEN 1 ELSE 0 END;
    SET @hay_num  = CASE WHEN COL_LENGTH(N'v2.AsignacionesEquipo', N'intervencion_num') IS NOT NULL THEN 1 ELSE 0 END;
    SET @hacer_ajuste = @hay_guid;
    IF @hay_guid = 0 AND @hay_num = 0
        THROW 59053, N'V059: v2.AsignacionesEquipo no tiene ni intervencion ni intervencion_num. Revisar a mano.', 1;

    IF @hacer_tablas = 1
    BEGIN
        -- ---------- Comprobaciones previas sobre los datos viejos (no se corrige nada) ----------
        -- Tarifas y costos: planta mapeada; franja/concepto existen en Catalogos con la categoria correcta
        SELECT @n = COUNT(*) FROM dbo.TarifasEnergia t WHERE NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m WHERE m.entidad = N'Planta' AND m.guid_viejo = t.planta_id);
        IF @n > 0 THROW 59054, N'V059: hay tarifas cuya planta_id no esta en MapaLlaves ''Planta''.', 1;
        SELECT @n = COUNT(*) FROM dbo.CostosUnitarios c WHERE c.planta_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m WHERE m.entidad = N'Planta' AND m.guid_viejo = c.planta_id);
        IF @n > 0 THROW 59054, N'V059: hay costos cuya planta_id no esta en MapaLlaves ''Planta''.', 1;
        SELECT @n = COUNT(*) FROM dbo.TarifasEnergia t WHERE NOT EXISTS (SELECT 1 FROM v2.Catalogos c WHERE c.catalogo_id = t.franja_valor_id AND c.catalogo = 'FRANJA_TARIFA');
        IF @n > 0 THROW 59055, N'V059: hay tarifas cuya franja no existe en v2.Catalogos (FRANJA_TARIFA).', 1;
        SELECT @n = COUNT(*) FROM dbo.CostosUnitarios k WHERE NOT EXISTS (SELECT 1 FROM v2.Catalogos c WHERE c.catalogo_id = k.concepto_valor_id AND c.catalogo = 'CONCEPTO_COSTO');
        IF @n > 0 THROW 59055, N'V059: hay costos cuyo concepto no existe en v2.Catalogos (CONCEPTO_COSTO).', 1;

        -- Archivos
        SELECT @n = COUNT(*) FROM dbo.ArchivosMensuales a WHERE NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m WHERE m.entidad = N'Planta' AND m.guid_viejo = a.planta_id);
        IF @n > 0 THROW 59056, N'V059: hay archivos mensuales cuya planta_id no esta en MapaLlaves ''Planta''.', 1;
        SELECT @n = COUNT(*) FROM dbo.ArchivosMensuales a WHERE a.linea_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m WHERE m.entidad = N'Sistema' AND m.guid_viejo = a.linea_id);
        IF @n > 0 THROW 59057, N'V059: hay archivos mensuales cuya linea_id no esta en MapaLlaves ''Sistema''.', 1;
        SELECT @n = COUNT(*) FROM dbo.ArchivosMensuales a WHERE NOT EXISTS (SELECT 1 FROM v2.Usuarios u WHERE u.usuario_id = a.generado_por);
        IF @n > 0 THROW 59058, N'V059: hay archivos mensuales con generado_por que no existe en v2.Usuarios.', 1;
        SELECT @n = COUNT(*) FROM dbo.CopiasArchivoMensual c WHERE NOT EXISTS (SELECT 1 FROM v2.Usuarios u WHERE u.usuario_id = c.registrado_por);
        IF @n > 0 THROW 59058, N'V059: hay copias de archivo con registrado_por que no existe en v2.Usuarios.', 1;
        SELECT @n = COUNT(*) FROM dbo.CopiasArchivoMensual c WHERE NOT EXISTS (SELECT 1 FROM dbo.ArchivosMensuales a WHERE a.archivo_id = c.archivo_id);
        IF @n > 0 THROW 59059, N'V059: hay copias de archivo sin archivo (archivo_id huerfano).', 1;
        SELECT @n = COUNT(*) FROM (SELECT archivo_id, destino FROM dbo.CopiasArchivoMensual GROUP BY archivo_id, destino HAVING COUNT(*) > 1) d;
        IF @n > 0 THROW 59059, N'V059: hay mas de una copia por (archivo, destino): no cabe en las 4 columnas de copia.', 1;

        -- Compilaciones: la vieja no tiene planta; hace falta una sola planta para asignarla
        SELECT @n = COUNT(*) FROM dbo.CompilacionesMensuales;
        IF @n > 0 AND (SELECT COUNT(*) FROM v2.Plantas) <> 1
            THROW 59060, N'V059: hay compilaciones viejas pero v2.Plantas no tiene exactamente 1 planta (no se sabe a cual asignarlas).', 1;
        SELECT @planta = MIN(planta_num) FROM v2.Plantas;

        -- Graficas
        SELECT @n = COUNT(*) FROM dbo.GraficasGuardadas g WHERE NOT EXISTS (SELECT 1 FROM v2.Usuarios u WHERE u.usuario_id = g.usuario_id);
        IF @n > 0 THROW 59061, N'V059: hay graficas guardadas con usuario_id que no existe en v2.Usuarios.', 1;
        SELECT @n = COUNT(*) FROM dbo.GraficasMensuales g WHERE NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m WHERE m.entidad = N'Sistema' AND m.guid_viejo = g.linea_id);
        IF @n > 0 THROW 59062, N'V059: hay graficas mensuales cuya linea_id no esta en MapaLlaves ''Sistema''.', 1;
        SELECT @n = COUNT(*) FROM dbo.GraficasMensuales g
        JOIN v2.MapaLlaves m ON m.entidad = N'Sistema' AND m.guid_viejo = g.linea_id
        JOIN v2.Sistemas s ON s.sistema_id = m.num_nuevo
        WHERE s.numero <> g.linea;
        IF @n > 0 THROW 59062, N'V059: hay graficas mensuales cuyo numero de linea no coincide con v2.Sistemas.numero.', 1;

        -- Minado: no deben quedar filas pendientes de estas tablas
        SELECT @n = (SELECT COUNT(*) FROM v2.MinadoFila WHERE pendiente_dia3 = 1 AND Tabla IN ('TarifasEnergia', 'CostosUnitarios', 'ArchivosMensuales', 'CopiasArchivoMensual', 'CompilacionesMensuales', 'GraficasMensuales', 'GraficasGuardadas', 'EjecucionesMantenimiento'))
                  + (SELECT COUNT(*) FROM v2.MinadoChequeo WHERE pendiente_dia3 = 1 AND Tabla IN ('TarifasEnergia', 'CostosUnitarios', 'ArchivosMensuales', 'CopiasArchivoMensual', 'CompilacionesMensuales', 'GraficasMensuales', 'GraficasGuardadas', 'EjecucionesMantenimiento'));
        IF @n > 0 THROW 59063, N'V059: hay filas de minado pendientes (pendiente_dia3 = 1) de tablas de Energia y Retencion; esta migracion no las traduce.', 1;
    END;

    IF @hacer_ajuste = 1
    BEGIN
        -- AsignacionesEquipo.intervencion: todo guid con valor debe estar en MapaLlaves 'Intervencion'
        EXEC sys.sp_executesql N'SELECT @n = COUNT(*) FROM v2.AsignacionesEquipo a WHERE a.intervencion IS NOT NULL
            AND NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m WHERE m.entidad = N''Intervencion'' AND m.guid_viejo = a.intervencion);', N'@n int OUTPUT', @n = @n OUTPUT;
        IF @n > 0 THROW 59064, N'V059: hay AsignacionesEquipo.intervencion (guid) que no esta en MapaLlaves ''Intervencion''.', 1;
        SELECT @n = COUNT(*) FROM sys.sql_expression_dependencies d
        WHERE d.referenced_id = OBJECT_ID(N'v2.AsignacionesEquipo') AND d.referenced_minor_id = COLUMNPROPERTY(OBJECT_ID(N'v2.AsignacionesEquipo'), N'intervencion', 'ColumnId');
        IF @n > 0 THROW 59065, N'V059: hay objetos (vistas, procedimientos o funciones) que dependen de v2.AsignacionesEquipo.intervencion; no se quita.', 1;
    END;

    IF @hacer_tablas = 1 OR @hacer_ajuste = 1
    BEGIN
        BEGIN TRANSACTION;

        IF @hacer_tablas = 1
        BEGIN
        -- 1) CostosUnitarios (absorbe TarifasEnergia)
        CREATE TABLE v2.CostosUnitarios (
            costo_id             int IDENTITY(1, 1) NOT NULL CONSTRAINT PK_v2_CostosUnitarios PRIMARY KEY,
            planta_num           tinyint      NULL CONSTRAINT FK_v2_Costos_planta REFERENCES v2.Plantas (planta_num),
            franja_catalogo_id   smallint     NULL CONSTRAINT FK_v2_Costos_franja REFERENCES v2.Catalogos (catalogo_id),
            concepto_catalogo_id smallint     NULL CONSTRAINT FK_v2_Costos_concepto REFERENCES v2.Catalogos (catalogo_id),
            desde                date         NOT NULL,
            hasta                date         NULL,
            cop_kwh              decimal(10, 2) NULL CONSTRAINT CK_v2_Costos_cop CHECK (cop_kwh >= 0),
            valor_cop            decimal(12, 2) NULL,
            valor_min_cop        decimal(12, 2) NULL,
            valor_max_cop        decimal(12, 2) NULL,
            fuente               nvarchar(300) NOT NULL,
            es_estimado          bit          NOT NULL CONSTRAINT DF_v2_Costos_estimado DEFAULT 1,
            CONSTRAINT CK_v2_Costos_fechas CHECK (hasta IS NULL OR hasta >= desde),
            CONSTRAINT CK_v2_Costos_forma CHECK (
                (franja_catalogo_id IS NOT NULL AND concepto_catalogo_id IS NULL AND planta_num IS NOT NULL AND cop_kwh IS NOT NULL
                    AND valor_cop IS NULL AND valor_min_cop IS NULL AND valor_max_cop IS NULL)
                OR (franja_catalogo_id IS NULL AND concepto_catalogo_id IS NOT NULL AND cop_kwh IS NULL
                    AND (valor_cop IS NOT NULL OR (valor_min_cop IS NOT NULL AND valor_max_cop IS NOT NULL))))
        );
        CREATE UNIQUE INDEX UX_v2_Costos_vigente ON v2.CostosUnitarios (planta_num, franja_catalogo_id, concepto_catalogo_id) WHERE hasta IS NULL;
        CREATE INDEX IX_v2_Costos_franja ON v2.CostosUnitarios (planta_num, franja_catalogo_id, desde) WHERE franja_catalogo_id IS NOT NULL;

        -- 2) ArchivosDetalle (absorbe ArchivosMensuales + CopiasArchivoMensual + CompilacionesMensuales)
        CREATE TABLE v2.ArchivosDetalle (
            archivo_id          int IDENTITY(1, 1) NOT NULL CONSTRAINT PK_v2_ArchivosDetalle PRIMARY KEY,
            planta_num          tinyint      NOT NULL CONSTRAINT FK_v2_ArchDet_planta REFERENCES v2.Plantas (planta_num),
            mes                 date         NOT NULL CONSTRAINT CK_v2_ArchDet_dia1 CHECK (DATEPART(DAY, mes) = 1),
            sistema_id          smallint     NULL CONSTRAINT FK_v2_ArchDet_sistema REFERENCES v2.Sistemas (sistema_id),
            tipo                varchar(12)  NOT NULL CONSTRAINT CK_v2_ArchDet_tipo CHECK (tipo IN ('GRAFICA', 'DATOS_5MIN', 'COMPILACION')),
            nombre_archivo      nvarchar(200) NULL,
            huella_sha256       binary(32)   NULL,
            tamano_bytes        bigint       NULL,
            filas               bigint       NOT NULL CONSTRAINT DF_v2_ArchDet_filas DEFAULT 0,
            tablas_incluidas    varchar(200) NULL,
            version_formato     varchar(20)  NULL,
            generado_en         datetime2(3) NOT NULL CONSTRAINT DF_v2_ArchDet_generado DEFAULT SYSUTCDATETIME(),
            generado_por        uniqueidentifier NULL CONSTRAINT FK_v2_ArchDet_generado_por REFERENCES v2.Usuarios (usuario_id),
            copia_usb_en              datetime2(3)  NULL,
            copia_usb_verificado_en   datetime2(3)  NULL,
            copia_usb_huella_ok       bit           NULL,
            copia_usb_referencia      nvarchar(200) NULL,
            copia_usb_por             uniqueidentifier NULL CONSTRAINT FK_v2_ArchDet_usb_por REFERENCES v2.Usuarios (usuario_id),
            copia_usb_nota            nvarchar(300) NULL,
            copia_correo1_en              datetime2(3)  NULL,
            copia_correo1_verificado_en   datetime2(3)  NULL,
            copia_correo1_huella_ok       bit           NULL,
            copia_correo1_referencia      nvarchar(200) NULL,
            copia_correo1_por             uniqueidentifier NULL CONSTRAINT FK_v2_ArchDet_correo1_por REFERENCES v2.Usuarios (usuario_id),
            copia_correo1_nota            nvarchar(300) NULL,
            copia_correo2_en              datetime2(3)  NULL,
            copia_correo2_verificado_en   datetime2(3)  NULL,
            copia_correo2_huella_ok       bit           NULL,
            copia_correo2_referencia      nvarchar(200) NULL,
            copia_correo2_por             uniqueidentifier NULL CONSTRAINT FK_v2_ArchDet_correo2_por REFERENCES v2.Usuarios (usuario_id),
            copia_correo2_nota            nvarchar(300) NULL,
            copia_drive_en              datetime2(3)  NULL,
            copia_drive_verificado_en   datetime2(3)  NULL,
            copia_drive_huella_ok       bit           NULL,
            copia_drive_referencia      nvarchar(200) NULL,
            copia_drive_por             uniqueidentifier NULL CONSTRAINT FK_v2_ArchDet_drive_por REFERENCES v2.Usuarios (usuario_id),
            copia_drive_nota            nvarchar(300) NULL,
            estado              varchar(10)  NULL CONSTRAINT CK_v2_ArchDet_estado CHECK (estado IN ('COMPILADO', 'ARCHIVADO', 'PURGADO')),
            filas_resumen       int          NULL,
            compilado_utc       datetime2(3) NULL,
            purga_iniciada_utc  datetime2(3) NULL,
            purgado_utc         datetime2(3) NULL,
            filas_purgadas      bigint       NULL,
            parametros_json     nvarchar(max) NULL,
            parametros_hash     varbinary(32) NULL,
            filas_ancha         bigint       NULL,
            filas_nodo          bigint       NULL,
            archivado_en        datetime2(3) NULL,
            CONSTRAINT CK_v2_ArchDet_copia_usb CHECK ((copia_usb_en IS NOT NULL AND copia_usb_por IS NOT NULL AND (copia_usb_huella_ok IS NULL OR copia_usb_verificado_en IS NOT NULL))
                OR (copia_usb_en IS NULL AND copia_usb_verificado_en IS NULL AND copia_usb_huella_ok IS NULL AND copia_usb_referencia IS NULL AND copia_usb_por IS NULL AND copia_usb_nota IS NULL)),
            CONSTRAINT CK_v2_ArchDet_copia_correo1 CHECK ((copia_correo1_en IS NOT NULL AND copia_correo1_por IS NOT NULL AND (copia_correo1_huella_ok IS NULL OR copia_correo1_verificado_en IS NOT NULL))
                OR (copia_correo1_en IS NULL AND copia_correo1_verificado_en IS NULL AND copia_correo1_huella_ok IS NULL AND copia_correo1_referencia IS NULL AND copia_correo1_por IS NULL AND copia_correo1_nota IS NULL)),
            CONSTRAINT CK_v2_ArchDet_copia_correo2 CHECK ((copia_correo2_en IS NOT NULL AND copia_correo2_por IS NOT NULL AND (copia_correo2_huella_ok IS NULL OR copia_correo2_verificado_en IS NOT NULL))
                OR (copia_correo2_en IS NULL AND copia_correo2_verificado_en IS NULL AND copia_correo2_huella_ok IS NULL AND copia_correo2_referencia IS NULL AND copia_correo2_por IS NULL AND copia_correo2_nota IS NULL)),
            CONSTRAINT CK_v2_ArchDet_copia_drive CHECK ((copia_drive_en IS NOT NULL AND copia_drive_por IS NOT NULL AND (copia_drive_huella_ok IS NULL OR copia_drive_verificado_en IS NOT NULL))
                OR (copia_drive_en IS NULL AND copia_drive_verificado_en IS NULL AND copia_drive_huella_ok IS NULL AND copia_drive_referencia IS NULL AND copia_drive_por IS NULL AND copia_drive_nota IS NULL)),
            CONSTRAINT CK_v2_ArchDet_forma CHECK (
                (tipo IN ('GRAFICA', 'DATOS_5MIN') AND nombre_archivo IS NOT NULL AND huella_sha256 IS NOT NULL AND tamano_bytes > 0 AND tablas_incluidas IS NOT NULL
                    AND version_formato IS NOT NULL AND generado_por IS NOT NULL AND estado IS NULL)
                OR (tipo = 'COMPILACION' AND sistema_id IS NULL AND nombre_archivo IS NULL AND huella_sha256 IS NULL AND tamano_bytes IS NULL
                    AND estado IS NOT NULL AND compilado_utc IS NOT NULL)),
            CONSTRAINT CK_v2_ArchDet_purga CHECK (tipo <> 'COMPILACION'
                OR ((estado = 'PURGADO' AND purgado_utc IS NOT NULL) OR (estado IN ('COMPILADO', 'ARCHIVADO') AND purgado_utc IS NULL))),
            CONSTRAINT CK_v2_ArchDet_archivado CHECK (tipo <> 'COMPILACION' OR estado <> 'ARCHIVADO' OR archivado_en IS NOT NULL)
        );
        CREATE UNIQUE INDEX UX_v2_ArchDet_clave ON v2.ArchivosDetalle (planta_num, mes, tipo, sistema_id);
        CREATE INDEX IX_v2_ArchDet_mes ON v2.ArchivosDetalle (mes, tipo) INCLUDE (filas, purgado_utc);

        -- 3) TareasProgramadas (+ historial de ejecuciones: absorbe EjecucionesMantenimiento = registro de compilacion/purga)
        CREATE TABLE v2.TareasProgramadas (
            tarea_id       int IDENTITY(1, 1) NOT NULL CONSTRAINT PK_v2_TareasProgramadas PRIMARY KEY,
            tipo           varchar(10)   NOT NULL CONSTRAINT CK_v2_Tareas_tipo CHECK (tipo IN ('COMPILAR', 'PURGAR')),
            mes            date          NULL CONSTRAINT CK_v2_Tareas_dia1 CHECK (mes IS NULL OR DATEPART(DAY, mes) = 1),
            programada_utc datetime2(3)  NULL,
            inicio_utc     datetime2(3)  NULL,
            fin_utc        datetime2(3)  NULL,
            filas          bigint        NOT NULL CONSTRAINT DF_v2_Tareas_filas DEFAULT 0,
            resultado      varchar(10)   NULL CONSTRAINT CK_v2_Tareas_resultado CHECK (resultado IN ('OK', 'ERROR', 'OMITIDA')),
            mensaje        nvarchar(400) NULL,
            origen         varchar(10)   NOT NULL CONSTRAINT DF_v2_Tareas_origen DEFAULT 'SISTEMA' CONSTRAINT CK_v2_Tareas_origen CHECK (origen IN ('SISTEMA', 'USUARIO')),
            usuario_id     uniqueidentifier NULL CONSTRAINT FK_v2_Tareas_usuario REFERENCES v2.Usuarios (usuario_id),
            CONSTRAINT CK_v2_Tareas_estado CHECK ((inicio_utc IS NOT NULL AND resultado IS NOT NULL)
                OR (inicio_utc IS NULL AND resultado IS NULL AND fin_utc IS NULL AND programada_utc IS NOT NULL)),
            CONSTRAINT CK_v2_Tareas_fin CHECK (fin_utc IS NULL OR fin_utc >= inicio_utc)
        );
        CREATE INDEX IX_v2_Tareas_tipo_inicio ON v2.TareasProgramadas (tipo, inicio_utc);

        -- 4) GraficasGuardadas (absorbe GraficasMensuales: tipo VISTA = de un usuario, MENSUAL = svg del mes)
        CREATE TABLE v2.GraficasGuardadas (
            grafica_id      int IDENTITY(1, 1) NOT NULL CONSTRAINT PK_v2_GraficasGuardadas PRIMARY KEY,
            tipo            varchar(7)    NOT NULL CONSTRAINT CK_v2_GrafGuard_tipo CHECK (tipo IN ('VISTA', 'MENSUAL')),
            usuario_id      uniqueidentifier NULL CONSTRAINT FK_v2_GrafGuard_usuario REFERENCES v2.Usuarios (usuario_id),
            nombre          nvarchar(100) NULL,
            variables_json  nvarchar(400) NULL CONSTRAINT CK_v2_GrafGuard_vars CHECK (variables_json IS NULL OR ISJSON(variables_json) = 1),
            rango_desde     datetime2(0)  NULL,
            rango_hasta     datetime2(0)  NULL,
            mes             date          NULL CONSTRAINT CK_v2_GrafGuard_dia1 CHECK (mes IS NULL OR DATEPART(DAY, mes) = 1),
            sistema_id      smallint      NULL CONSTRAINT FK_v2_GrafGuard_sistema REFERENCES v2.Sistemas (sistema_id),
            svg             nvarchar(max) NULL,
            svg_comprimido  varbinary(max) NULL,
            creada_en       datetime2(3)  NOT NULL CONSTRAINT DF_v2_GrafGuard_creada DEFAULT SYSUTCDATETIME(),
            CONSTRAINT CK_v2_GrafGuard_forma CHECK (
                (tipo = 'VISTA' AND usuario_id IS NOT NULL AND nombre IS NOT NULL AND variables_json IS NOT NULL
                    AND mes IS NULL AND sistema_id IS NULL AND svg IS NULL AND svg_comprimido IS NULL)
                OR (tipo = 'MENSUAL' AND mes IS NOT NULL AND sistema_id IS NOT NULL AND usuario_id IS NULL AND nombre IS NULL
                    AND variables_json IS NULL AND rango_desde IS NULL AND rango_hasta IS NULL))
        );
        CREATE UNIQUE INDEX UX_v2_GrafGuard_vista ON v2.GraficasGuardadas (usuario_id, nombre) WHERE tipo = 'VISTA';
        CREATE UNIQUE INDEX UX_v2_GrafGuard_mensual ON v2.GraficasGuardadas (mes, sistema_id) WHERE tipo = 'MENSUAL';

        -- ---------- Copia ----------
        -- Tarifas primero, costos despues (ids nuevos; nada los referencia)
        INSERT v2.CostosUnitarios (planta_num, franja_catalogo_id, concepto_catalogo_id, desde, hasta, cop_kwh, valor_cop, valor_min_cop, valor_max_cop, fuente, es_estimado)
        SELECT mp.num_nuevo, t.franja_valor_id, NULL, t.desde, t.hasta, t.cop_kwh, NULL, NULL, NULL, t.fuente, t.es_estimado
        FROM dbo.TarifasEnergia t
        JOIN v2.MapaLlaves mp ON mp.entidad = N'Planta' AND mp.guid_viejo = t.planta_id
        ORDER BY t.tarifa_id;
        SET @n = @@ROWCOUNT;
        INSERT v2.CostosUnitarios (planta_num, franja_catalogo_id, concepto_catalogo_id, desde, hasta, cop_kwh, valor_cop, valor_min_cop, valor_max_cop, fuente, es_estimado)
        SELECT mp.num_nuevo, NULL, k.concepto_valor_id, k.desde, k.hasta, NULL, k.valor_cop, k.valor_min_cop, k.valor_max_cop, k.fuente, k.es_estimado
        FROM dbo.CostosUnitarios k
        LEFT JOIN v2.MapaLlaves mp ON mp.entidad = N'Planta' AND mp.guid_viejo = k.planta_id
        ORDER BY k.costo_id;
        PRINT CONCAT(N'V059 A: CostosUnitarios = ', @n, N' tarifa(s) + ', @@ROWCOUNT, N' costo(s).');

        -- Archivos con sus 4 copias (archivo_id conservado)
        SET IDENTITY_INSERT v2.ArchivosDetalle ON;
        INSERT v2.ArchivosDetalle (archivo_id, planta_num, mes, sistema_id, tipo, nombre_archivo, huella_sha256, tamano_bytes, filas, tablas_incluidas, version_formato, generado_en, generado_por,
            copia_usb_en, copia_usb_verificado_en, copia_usb_huella_ok, copia_usb_referencia, copia_usb_por, copia_usb_nota,
            copia_correo1_en, copia_correo1_verificado_en, copia_correo1_huella_ok, copia_correo1_referencia, copia_correo1_por, copia_correo1_nota,
            copia_correo2_en, copia_correo2_verificado_en, copia_correo2_huella_ok, copia_correo2_referencia, copia_correo2_por, copia_correo2_nota,
            copia_drive_en, copia_drive_verificado_en, copia_drive_huella_ok, copia_drive_referencia, copia_drive_por, copia_drive_nota)
        SELECT a.archivo_id, mp.num_nuevo, a.mes, ms.num_nuevo, a.tipo, a.nombre_archivo, a.huella_sha256, a.tamano_bytes, a.filas, a.tablas_incluidas, a.version_formato, a.generado_en, a.generado_por,
            cusb.copiado_en, cusb.verificado_en, cusb.huella_ok, cusb.referencia, cusb.registrado_por, cusb.nota,
            ccorreo1.copiado_en, ccorreo1.verificado_en, ccorreo1.huella_ok, ccorreo1.referencia, ccorreo1.registrado_por, ccorreo1.nota,
            ccorreo2.copiado_en, ccorreo2.verificado_en, ccorreo2.huella_ok, ccorreo2.referencia, ccorreo2.registrado_por, ccorreo2.nota,
            cdrive.copiado_en, cdrive.verificado_en, cdrive.huella_ok, cdrive.referencia, cdrive.registrado_por, cdrive.nota
        FROM dbo.ArchivosMensuales a
        JOIN v2.MapaLlaves mp ON mp.entidad = N'Planta' AND mp.guid_viejo = a.planta_id
        LEFT JOIN v2.MapaLlaves ms ON ms.entidad = N'Sistema' AND ms.guid_viejo = a.linea_id
        LEFT JOIN dbo.CopiasArchivoMensual cusb ON cusb.archivo_id = a.archivo_id AND cusb.destino = 'USB'
        LEFT JOIN dbo.CopiasArchivoMensual ccorreo1 ON ccorreo1.archivo_id = a.archivo_id AND ccorreo1.destino = 'CORREO_1'
        LEFT JOIN dbo.CopiasArchivoMensual ccorreo2 ON ccorreo2.archivo_id = a.archivo_id AND ccorreo2.destino = 'CORREO_2'
        LEFT JOIN dbo.CopiasArchivoMensual cdrive ON cdrive.archivo_id = a.archivo_id AND cdrive.destino = 'DRIVE'
        ORDER BY a.archivo_id;
        SET @n = @@ROWCOUNT;
        SET IDENTITY_INSERT v2.ArchivosDetalle OFF;
        PRINT CONCAT(N'V059 A: ArchivosDetalle (archivos) = ', @n, N' fila(s).');

        INSERT v2.ArchivosDetalle (planta_num, mes, sistema_id, tipo, filas, generado_en, estado, filas_resumen, compilado_utc, purga_iniciada_utc, purgado_utc, filas_purgadas,
                                   parametros_json, parametros_hash, filas_ancha, filas_nodo, archivado_en)
        SELECT @planta, c.mes, NULL, 'COMPILACION', c.filas_detalle, c.compilado_utc, c.estado, c.filas_resumen, c.compilado_utc, c.purga_iniciada_utc, c.purgado_utc, c.filas_purgadas,
               c.parametros_json, c.parametros_hash, c.filas_ancha, c.filas_nodo, c.archivado_en
        FROM dbo.CompilacionesMensuales c
        ORDER BY c.compilacion_id;
        PRINT CONCAT(N'V059 A: ArchivosDetalle (compilaciones) = ', @@ROWCOUNT, N' fila(s).');

        -- Ejecuciones de compilacion/purga (tarea_id = ejecucion_id)
        SET IDENTITY_INSERT v2.TareasProgramadas ON;
        INSERT v2.TareasProgramadas (tarea_id, tipo, inicio_utc, fin_utc, filas, resultado, mensaje, origen)
        SELECT e.ejecucion_id, e.tipo, e.inicio_utc, e.fin_utc, e.filas, e.resultado, e.mensaje, 'SISTEMA'
        FROM dbo.EjecucionesMantenimiento e ORDER BY e.ejecucion_id;
        SET @n = @@ROWCOUNT;
        SET IDENTITY_INSERT v2.TareasProgramadas OFF;
        PRINT CONCAT(N'V059 A: TareasProgramadas = ', @n, N' fila(s).');

        -- Graficas: VISTA (grafica_id conservado), luego MENSUAL
        SET IDENTITY_INSERT v2.GraficasGuardadas ON;
        INSERT v2.GraficasGuardadas (grafica_id, tipo, usuario_id, nombre, variables_json, rango_desde, rango_hasta, creada_en)
        SELECT g.grafica_id, 'VISTA', g.usuario_id, g.nombre, g.variables_json, g.rango_desde, g.rango_hasta, g.creada_en
        FROM dbo.GraficasGuardadas g ORDER BY g.grafica_id;
        SET @n = @@ROWCOUNT;
        SET IDENTITY_INSERT v2.GraficasGuardadas OFF;
        PRINT CONCAT(N'V059 A: GraficasGuardadas (VISTA) = ', @n, N' fila(s).');
        INSERT v2.GraficasGuardadas (tipo, mes, sistema_id, svg, svg_comprimido, creada_en)
        SELECT 'MENSUAL', g.mes, ms.num_nuevo, g.svg, g.svg_comprimido, g.generada_utc
        FROM dbo.GraficasMensuales g
        JOIN v2.MapaLlaves ms ON ms.entidad = N'Sistema' AND ms.guid_viejo = g.linea_id
        ORDER BY g.mes, g.linea;
        PRINT CONCAT(N'V059 A: GraficasGuardadas (MENSUAL) = ', @@ROWCOUNT, N' fila(s).');
        END;  -- @hacer_tablas

        -- ---------- Ajuste: AsignacionesEquipo.intervencion (guid) -> intervencion_num (int, FK) ----------
        IF @hacer_ajuste = 1
        BEGIN
            IF COL_LENGTH(N'v2.AsignacionesEquipo', N'intervencion_num') IS NULL
                ALTER TABLE v2.AsignacionesEquipo ADD intervencion_num int NULL CONSTRAINT FK_v2_Asig_intervencion REFERENCES v2.Intervenciones (intervencion_num);

            EXEC sys.sp_executesql N'UPDATE a SET a.intervencion_num = m.num_nuevo FROM v2.AsignacionesEquipo a
                JOIN v2.MapaLlaves m ON m.entidad = N''Intervencion'' AND m.guid_viejo = a.intervencion WHERE a.intervencion IS NOT NULL;';
            EXEC sys.sp_executesql N'SELECT @g = COUNT(a.intervencion), @c = COUNT(a.intervencion_num),
                @x = SUM(CASE WHEN (a.intervencion IS NULL AND a.intervencion_num IS NOT NULL) OR (a.intervencion IS NOT NULL AND a.intervencion_num IS NULL) THEN 1 ELSE 0 END)
                FROM v2.AsignacionesEquipo a;', N'@g int OUTPUT, @c int OUTPUT, @x int OUTPUT', @g = @con_guid OUTPUT, @c = @con_num OUTPUT, @x = @n OUTPUT;
            IF @con_guid <> @con_num OR ISNULL(@n, 0) > 0
            BEGIN
                SET @m = CONCAT(N'V059: AsignacionesEquipo con guid = ', @con_guid, N', con numero = ', @con_num, N', filas sin par = ', ISNULL(@n, 0), N'. No se quita la columna guid.');
                THROW 59066, @m, 1;
            END;
            EXEC sys.sp_executesql N'ALTER TABLE v2.AsignacionesEquipo DROP COLUMN intervencion;';
            PRINT CONCAT(N'V059 A: AsignacionesEquipo.intervencion_num = ', @con_num, N' = ', @con_guid, N' (guid); columna guid quitada.');
        END;

        COMMIT TRANSACTION;
        PRINT N'V059 etapa A: tablas v2 de Energia y Retencion creadas y copiadas (si faltaban); ajuste de AsignacionesEquipo hecho (si faltaba).';
    END
    ELSE PRINT N'V059 etapa A: las 4 tablas v2 ya existen y AsignacionesEquipo ya esta ajustada; solo se verifica.';
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH
GO

-- ====================================================================
-- ETAPA T: trigger de no borrar (interruptor v2, patron V056)
-- ====================================================================
CREATE OR ALTER TRIGGER v2.TR_v2_ArchivosDetalle_no_borrar ON v2.ArchivosDetalle INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1
    BEGIN
        DELETE x FROM v2.ArchivosDetalle x JOIN deleted d ON x.[archivo_id] = d.[archivo_id];
        RETURN;
    END;
    THROW 50400, N'Los archivos mensuales y su registro de copias no se borran: son la fuente fiel del detalle de 5 minutos.', 1;
END;
GO

-- ====================================================================
-- ETAPA B: conteos origen = destino y comprobaciones finales (solo lectura)
-- ====================================================================
DECLARE @n int, @m nvarchar(2000);
BEGIN TRY
    DECLARE @c TABLE (tabla nvarchar(80), origen decimal(20, 2), destino decimal(20, 2));
    INSERT @c (tabla, origen, destino)
    SELECT v.tabla, v.origen, v.destino FROM (VALUES
        (N'CostosUnitarios (tarifas + costos)', (SELECT COUNT(*) FROM dbo.TarifasEnergia) + (SELECT COUNT(*) FROM dbo.CostosUnitarios), (SELECT COUNT(*) FROM v2.CostosUnitarios)),
        (N'CostosUnitarios: suma cop_kwh', (SELECT ISNULL(SUM(cop_kwh), 0) FROM dbo.TarifasEnergia), (SELECT ISNULL(SUM(cop_kwh), 0) FROM v2.CostosUnitarios)),
        (N'CostosUnitarios: suma valor_cop', (SELECT ISNULL(SUM(valor_cop), 0) FROM dbo.CostosUnitarios), (SELECT ISNULL(SUM(valor_cop), 0) FROM v2.CostosUnitarios)),
        (N'ArchivosDetalle: archivos', (SELECT COUNT(*) FROM dbo.ArchivosMensuales), (SELECT COUNT(*) FROM v2.ArchivosDetalle WHERE tipo IN ('GRAFICA', 'DATOS_5MIN'))),
        (N'ArchivosDetalle: compilaciones', (SELECT COUNT(*) FROM dbo.CompilacionesMensuales), (SELECT COUNT(*) FROM v2.ArchivosDetalle WHERE tipo = 'COMPILACION')),
        (N'ArchivosDetalle: copias (4 columnas)', (SELECT COUNT(*) FROM dbo.CopiasArchivoMensual),
            (SELECT COUNT(copia_usb_en) + COUNT(copia_correo1_en) + COUNT(copia_correo2_en) + COUNT(copia_drive_en) FROM v2.ArchivosDetalle)),
        (N'ArchivosDetalle: suma filas de archivos', (SELECT ISNULL(SUM(filas), 0) FROM dbo.ArchivosMensuales), (SELECT ISNULL(SUM(filas), 0) FROM v2.ArchivosDetalle WHERE tipo IN ('GRAFICA', 'DATOS_5MIN'))),
        (N'ArchivosDetalle: suma bytes', (SELECT ISNULL(SUM(tamano_bytes), 0) FROM dbo.ArchivosMensuales), (SELECT ISNULL(SUM(tamano_bytes), 0) FROM v2.ArchivosDetalle WHERE tipo IN ('GRAFICA', 'DATOS_5MIN'))),
        (N'ArchivosDetalle: huellas distintas del origen', 0, (SELECT COUNT(*) FROM dbo.ArchivosMensuales o LEFT JOIN v2.ArchivosDetalle d ON d.archivo_id = o.archivo_id
            WHERE d.archivo_id IS NULL OR d.huella_sha256 <> o.huella_sha256 OR d.nombre_archivo <> o.nombre_archivo OR d.tipo <> o.tipo OR d.mes <> o.mes)),
        (N'ArchivosDetalle: purgadas', (SELECT COUNT(*) FROM dbo.CompilacionesMensuales WHERE purgado_utc IS NOT NULL), (SELECT COUNT(*) FROM v2.ArchivosDetalle WHERE tipo = 'COMPILACION' AND purgado_utc IS NOT NULL)),
        (N'TareasProgramadas = EjecucionesMantenimiento', (SELECT COUNT(*) FROM dbo.EjecucionesMantenimiento),
            (SELECT COUNT(*) FROM dbo.EjecucionesMantenimiento o JOIN v2.TareasProgramadas t ON t.tarea_id = o.ejecucion_id AND t.tipo = o.tipo AND t.inicio_utc = o.inicio_utc AND t.resultado = o.resultado AND t.filas = o.filas)),
        (N'GraficasGuardadas: VISTA', (SELECT COUNT(*) FROM dbo.GraficasGuardadas), (SELECT COUNT(*) FROM v2.GraficasGuardadas WHERE tipo = 'VISTA')),
        (N'GraficasGuardadas: MENSUAL', (SELECT COUNT(*) FROM dbo.GraficasMensuales), (SELECT COUNT(*) FROM v2.GraficasGuardadas WHERE tipo = 'MENSUAL')),
        (N'AsignacionesEquipo: columna guid quitada', 1, CASE WHEN COL_LENGTH(N'v2.AsignacionesEquipo', N'intervencion') IS NULL THEN 1 ELSE 0 END),
        (N'AsignacionesEquipo: FK a Intervenciones confiable', 1, (SELECT COUNT(*) FROM sys.foreign_keys WHERE name = N'FK_v2_Asig_intervencion' AND is_not_trusted = 0)),
        (N'AsignacionesEquipo: intervencion_num >= 3 (3 antes del ajuste)', 1, CASE WHEN (SELECT COUNT(intervencion_num) FROM v2.AsignacionesEquipo) >= 3 THEN 1 ELSE 0 END),
        (N'Trigger ArchivosDetalle_no_borrar', 1, (SELECT COUNT(*) FROM sys.triggers WHERE name = N'TR_v2_ArchivosDetalle_no_borrar' AND parent_id = OBJECT_ID(N'v2.ArchivosDetalle'))),
        (N'Minado: pendientes de Energia y Retencion', 0, (SELECT COUNT(*) FROM v2.MinadoFila WHERE pendiente_dia3 = 1 AND Tabla IN ('TarifasEnergia', 'CostosUnitarios', 'ArchivosMensuales', 'CopiasArchivoMensual', 'CompilacionesMensuales', 'GraficasMensuales', 'GraficasGuardadas', 'EjecucionesMantenimiento')))
    ) v (tabla, origen, destino);

    SELECT @n = COUNT(*) FROM @c WHERE origen <> destino;
    IF @n > 0
    BEGIN
        SET @m = (SELECT TOP (1) CONCAT(N'V059 B: ', tabla, N': origen ', origen, N' <> destino ', destino) FROM @c WHERE origen <> destino ORDER BY tabla);
        SET @m = CONCAT(@m, N' (', @n, N' conteo(s) distinto(s)).');
        THROW 59080, @m, 1;
    END;

    -- Informe (no bloquea): archivos sin fila de COMPILACION del mismo mes
    SELECT @n = COUNT(*) FROM v2.ArchivosDetalle a WHERE a.tipo IN ('GRAFICA', 'DATOS_5MIN')
        AND NOT EXISTS (SELECT 1 FROM v2.ArchivosDetalle c WHERE c.tipo = 'COMPILACION' AND c.planta_num = a.planta_num AND c.mes = a.mes);
    PRINT CONCAT(N'V059 B: ', @n, N' archivo(s) sin fila de COMPILACION del mismo mes.');
    SET @m = CONCAT(N'V059 B: ', (SELECT COUNT(*) FROM v2.CostosUnitarios), N' costos/tarifas, ', (SELECT COUNT(*) FROM v2.ArchivosDetalle), N' en ArchivosDetalle, ',
                    (SELECT COUNT(*) FROM v2.TareasProgramadas), N' tareas, ', (SELECT COUNT(*) FROM v2.GraficasGuardadas), N' graficas.');
    PRINT @m;
    PRINT N'V059 B: conteos origen = destino y comprobaciones OK.';
END TRY
BEGIN CATCH
    THROW;
END CATCH
GO
SET NOEXEC OFF;
GO
