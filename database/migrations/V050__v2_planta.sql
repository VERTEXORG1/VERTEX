SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- V050__v2_planta.sql   (F07, esquema saneado: grupo Planta, 11 tablas, esquema v2)
-- ESCRITA, SIN EJECUTAR. Se ejecuta SOLO en VERTEX_V2 (copia de VERTEX_PRUEBA), despues de V049:
--   sqlcmd -S localhost -E -d VERTEX_V2 -I -i V050__v2_planta.sql
-- Las tablas viejas de dbo NO se alteran ni se borran (los procedimientos actuales siguen funcionando).
-- Los datos se COPIAN de dbo a v2; cada guid viejo queda en v2.MapaLlaves.
--
-- MAPEO (tabla vieja -> v2) y llave nueva
--   Plantas         -> v2.Plantas        planta_num tinyint   (conserva planta_num)
--   Areas           -> v2.Secciones      seccion_id tinyint   (NUEVO, 1..n por creado_en, codigo; guid en MapaLlaves 'Seccion')
--   Lineas          -> v2.Sistemas       sistema_id smallint  (conserva linea_num; guid en 'Sistema'); tipo = 'transporte'
--   TramosLinea     -> v2.Tramos         tramo_id smallint    (conserva tramo_id int); tipo = 'tramo_linea'
--   Lugares         -> v2.Ubicaciones    ubicacion_id smallint(conserva lugar_id); tipo = codigo de TIPO_LUGAR
--   ModelosInversor -> v2.ModelosInversor modelo_inversor_id smallint (conserva)
--   CajasInversores + Nodos + Dispositivos (+AsignacionNodoCaja vigente) -> v2.Cajas  caja_num smallint (conserva caja_num)
--        mac, intervalo_envio_min, firmware (Nodos); clave_hash (Dispositivos); instalada_en. MapaLlaves: 'Caja'
--        (caja_id), 'Nodo' (nodo_id -> caja_num, codigo 'nodo_num=N'), 'Dispositivo' (dispositivo_id -> caja_num, codigo =
--        Dispositivos.codigo). El nodo RECEPTOR_BANCO (nodo_num 38, sin caja, sin lecturas) NO se copia: ver DECISION 1.
--   Inversores + Tomas + TomaPresencia (+TomaInversorHistorial vigente) -> v2.Inversores  inversor_num smallint
--        (CONSERVA inversor_num viejo: las lecturas ya lo tienen, no se reprocesan). posicion_en_caja = Tomas.numero.
--        MapaLlaves: 'Inversor' (inversor_id -> inversor_num) y 'Toma' (toma_id -> inversor_num, codigo 'toma_num=N':
--        sirve para traducir toma_num viejo -> inversor_num en CambiosEstado, SesionesMarcha, Avisos...).
--   MapaRegistrosInversor -> v2.MapaRegistrosInversor  mapa_id smallint (conserva); variable_id guid -> variable_num smallint
--        (dbo.Variables.variable_num). La FK a v2.Variables la crea V051/posterior (v2.Variables aun no existe aqui).
--   PuntosAcceso -> v2.PuntosAcceso  ap_id smallint (conserva); lado = codigo de LADO_PLANTA
--   Balizas      -> v2.Balizas       baliza_id smallint (conserva); lugar_id -> ubicacion_id
--
-- REGLAS DE INTEGRIDAD (EVAL_A): FK WITH CHECK (antes de cada una, consulta de huerfanos: si hay filas, THROW con el
--   detalle y no se crea); UNIQUE (caja, posicion_en_caja), (caja, direccion_modbus), (sistema, posicion), mac, serie,
--   codigos por padre; FK compuesta Cajas (tramo_id, sistema_id) -> Tramos (tramo_id, sistema_id) con UNIQUE
--   en Tramos; CHECK de listas cerradas (tipo de sistema/tramo, protocolo, tipo_dato, estado de baliza, rango Modbus).
--
-- DECISIONES PARA A: 1) nodo receptor del banco; 2) historial ESP32<->caja (result sets al final; no hay
--   Auditoria v2 todavia y dbo.AsignacionNodoCaja sigue intacta); 3) tiene_toma y conectado salen ambos de
--   TomaPresencia.conectada; 4) columnas extra en Ubicaciones (padre_id, sistema_id) y PuntosAcceso (referencia).
-- IDEMPOTENTE (IF OBJECT_ID ... IS NULL, NOT EXISTS). XACT_ABORT + UNA transaccion con TRY/CATCH. Sin ONLINE=ON.
-- Al final: conteos viejo vs nuevo (THROW si difieren; absorciones comparan la suma documentada).
-- Como V045-V049, NO inserta en schema_migrations.
-- REVERSA (orden inverso; solo borra v2, dbo queda igual). Antes quitar las FK que V051+ hayan puesto hacia estas tablas:
--   DROP TABLE v2.Balizas; DROP TABLE v2.PuntosAcceso; DROP TABLE v2.MapaRegistrosInversor; DROP TABLE v2.Inversores;
--   DROP TABLE v2.Cajas; DROP TABLE v2.ModelosInversor; DROP TABLE v2.Ubicaciones; DROP TABLE v2.Tramos;
--   DROP TABLE v2.Sistemas; DROP TABLE v2.Secciones; DROP TABLE v2.Plantas;
--   DELETE v2.MapaLlaves WHERE entidad IN ('Planta','Seccion','Sistema','Caja','Nodo','Dispositivo','Inversor','Toma');
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'V050: solo se ejecuta en VERTEX_V2 (se detiene).', 16, 1);
    SET NOEXEC ON;
END
GO

IF OBJECT_ID(N'v2.MapaLlaves', N'U') IS NULL
BEGIN
    RAISERROR(N'V050: falta v2.MapaLlaves; ejecutar V049 antes.', 16, 1);
    SET NOEXEC ON;
END
GO

DECLARE @d nvarchar(2100);
BEGIN TRY
    BEGIN TRANSACTION;

    -- ---------------------------------------------------------------- precondiciones de datos viejos (THROW con detalle)

    SET @d = NULL;
    SELECT @d = STRING_AGG(CAST(x.k AS nvarchar(20)), N', ') FROM (
        SELECT TOP (20) c.caja_num AS k FROM dbo.CajasInversores c WHERE NOT EXISTS (SELECT 1 FROM dbo.AsignacionNodoCaja a WHERE a.caja_id = c.caja_id AND a.hasta IS NULL)) x;
    IF @d IS NOT NULL
    BEGIN
        SET @d = LEFT(N'V050: cajas sin nodo vigente en AsignacionNodoCaja (caja_num): ' + @d, 2000);
        THROW 50502, @d, 1;
    END

    SET @d = NULL;
    SELECT @d = STRING_AGG(CAST(x.k AS nvarchar(20)), N', ') FROM (
        SELECT TOP (20) c.caja_num AS k FROM dbo.CajasInversores c JOIN dbo.AsignacionNodoCaja a ON a.caja_id = c.caja_id AND a.hasta IS NULL GROUP BY c.caja_num HAVING COUNT(*) > 1) x;
    IF @d IS NOT NULL
    BEGIN
        SET @d = LEFT(N'V050: cajas con mas de un nodo vigente (caja_num): ' + @d, 2000);
        THROW 50503, @d, 1;
    END

    SET @d = NULL;
    SELECT @d = STRING_AGG(CAST(x.k AS nvarchar(20)), N', ') FROM (
        SELECT TOP (20) i.inversor_num AS k FROM dbo.Inversores i WHERE (SELECT COUNT(*) FROM dbo.TomaInversorHistorial h WHERE h.inversor_id = i.inversor_id AND h.hasta IS NULL) <> 1) x;
    IF @d IS NOT NULL
    BEGIN
        SET @d = LEFT(N'V050: inversores sin toma vigente o con mas de una (inversor_num): ' + @d, 2000);
        THROW 50504, @d, 1;
    END

    SET @d = NULL;
    SELECT @d = STRING_AGG(CAST(x.k AS nvarchar(20)), N', ') FROM (
        SELECT TOP (20) t.toma_num AS k FROM dbo.Tomas t WHERE (SELECT COUNT(*) FROM dbo.TomaInversorHistorial h WHERE h.toma_id = t.toma_id AND h.hasta IS NULL) <> 1) x;
    IF @d IS NOT NULL
    BEGIN
        SET @d = LEFT(N'V050: tomas vacias o con mas de un inversor vigente (toma_num): ' + @d, 2000);
        THROW 50505, @d, 1;
    END

    SET @d = NULL;
    SELECT @d = STRING_AGG(CAST(x.k AS nvarchar(20)), N', ') FROM (
        SELECT TOP (20) m.mapa_id AS k FROM dbo.MapaRegistrosInversor m LEFT JOIN dbo.Variables v ON v.variable_id = m.variable_id WHERE v.variable_num IS NULL) x;
    IF @d IS NOT NULL
    BEGIN
        SET @d = LEFT(N'V050: MapaRegistrosInversor con variable sin variable_num (mapa_id): ' + @d, 2000);
        THROW 50506, @d, 1;
    END

    IF EXISTS (SELECT 1 FROM dbo.TramosLinea WHERE tramo_id > 32767) OR EXISTS (SELECT 1 FROM dbo.Lugares WHERE lugar_id > 32767)
       OR EXISTS (SELECT 1 FROM dbo.Balizas WHERE baliza_id > 32767) OR EXISTS (SELECT 1 FROM dbo.MapaRegistrosInversor WHERE mapa_id > 32767)
        THROW 50507, N'V050: una llave vieja supera smallint (32767); revisar el tipo de llave.', 1;

    -- ================================================================ 1. Plantas
    IF OBJECT_ID(N'v2.Plantas', N'U') IS NULL
    BEGIN
        CREATE TABLE v2.Plantas (
            planta_num   tinyint IDENTITY(1,1) NOT NULL CONSTRAINT PK_v2_Plantas PRIMARY KEY,
            codigo       varchar(20)   NOT NULL CONSTRAINT UQ_v2_Plantas_codigo UNIQUE,
            nombre       nvarchar(100) NOT NULL,
            ciudad       nvarchar(80)  NULL,
            zona_horaria varchar(40)   NOT NULL,
            moneda       char(3)       NOT NULL,
            opera_24_7   bit           NOT NULL,
            activa       bit           NOT NULL CONSTRAINT DF_v2_Plantas_activa DEFAULT (1)
        );
        SET IDENTITY_INSERT v2.Plantas ON;
        INSERT v2.Plantas (planta_num, codigo, nombre, ciudad, zona_horaria, moneda, opera_24_7, activa)
        SELECT p.planta_num, p.codigo, p.nombre, p.ciudad, p.zona_horaria, p.moneda, p.opera_24_7, p.activo FROM dbo.Plantas p;
        SET IDENTITY_INSERT v2.Plantas OFF;
    END
    INSERT v2.MapaLlaves (entidad, guid_viejo, num_nuevo, tabla_vieja, codigo)
    SELECT 'Planta', p.planta_id, p.planta_num, N'Plantas', p.codigo FROM dbo.Plantas p
    WHERE NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m WHERE m.entidad = 'Planta' AND m.num_nuevo = p.planta_num);

    -- ================================================================ 2. Secciones (Areas)
    IF OBJECT_ID(N'v2.Secciones', N'U') IS NULL
    BEGIN
        CREATE TABLE v2.Secciones (
            seccion_id tinyint IDENTITY(1,1) NOT NULL CONSTRAINT PK_v2_Secciones PRIMARY KEY,
            planta_num tinyint       NOT NULL,
            codigo     varchar(30)   NOT NULL,
            nombre     nvarchar(100) NOT NULL,
            orden      tinyint       NOT NULL,
            activa     bit           NOT NULL CONSTRAINT DF_v2_Secciones_activa DEFAULT (1),
            CONSTRAINT UQ_v2_Secciones_planta_codigo UNIQUE (planta_num, codigo)
        );
        INSERT v2.Secciones (planta_num, codigo, nombre, orden, activa)
        SELECT pm.num_nuevo, a.codigo, a.nombre,
               ROW_NUMBER() OVER (ORDER BY a.creado_en, a.codigo), a.activo
        FROM dbo.Areas a
        JOIN v2.MapaLlaves pm ON pm.entidad = 'Planta' AND pm.guid_viejo = a.planta_id
        ORDER BY a.creado_en, a.codigo;
    END
    INSERT v2.MapaLlaves (entidad, guid_viejo, num_nuevo, tabla_vieja, codigo)
    SELECT 'Seccion', a.area_id, s.seccion_id, N'Areas', a.codigo
    FROM dbo.Areas a
    JOIN v2.MapaLlaves pm ON pm.entidad = 'Planta' AND pm.guid_viejo = a.planta_id
    JOIN v2.Secciones s ON s.planta_num = pm.num_nuevo AND s.codigo = a.codigo
    WHERE NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m WHERE m.entidad = 'Seccion' AND m.num_nuevo = s.seccion_id);

    -- ================================================================ 3. Sistemas (Lineas)
    IF OBJECT_ID(N'v2.Sistemas', N'U') IS NULL
    BEGIN
        CREATE TABLE v2.Sistemas (
            sistema_id   smallint IDENTITY(1,1) NOT NULL CONSTRAINT PK_v2_Sistemas PRIMARY KEY,
            seccion_id   tinyint       NOT NULL,
            tipo         varchar(14)   NOT NULL,
            codigo       varchar(30)   NOT NULL,
            nombre       nvarchar(100) NOT NULL,
            numero       tinyint       NOT NULL,
            alimenta_a   smallint      NULL,
            lado         varchar(12)   NULL,
            centro_costo varchar(20)   NULL,
            plano_x      decimal(7,2)  NULL,
            plano_y      decimal(7,2)  NULL,
            plano_ancho  decimal(7,2)  NULL,
            plano_largo  decimal(7,2)  NULL,
            activo       bit           NOT NULL CONSTRAINT DF_v2_Sistemas_activo DEFAULT (1),
            CONSTRAINT UQ_v2_Sistemas_seccion_codigo UNIQUE (seccion_id, codigo),
            CONSTRAINT CK_v2_Sistemas_tipo CHECK (tipo IN ('transporte','proceso','almacenamiento')),
            CONSTRAINT CK_v2_Sistemas_numero CHECK (numero > 0),
            CONSTRAINT CK_v2_Sistemas_alimenta CHECK (alimenta_a IS NULL OR alimenta_a <> sistema_id)
        );
        SET IDENTITY_INSERT v2.Sistemas ON;
        INSERT v2.Sistemas (sistema_id, seccion_id, tipo, codigo, nombre, numero, alimenta_a, lado, centro_costo,
                            plano_x, plano_y, plano_ancho, plano_largo, activo)
        SELECT l.linea_num, sm.num_nuevo, 'transporte', l.codigo, l.nombre, l.numero, NULL, cv.codigo, l.centro_costo,
               lg.x_m, lg.y_m, lg.ancho_m, lg.alto_m, l.activo
        FROM dbo.Lineas l
        JOIN v2.MapaLlaves sm ON sm.entidad = 'Seccion' AND sm.guid_viejo = l.area_id
        LEFT JOIN dbo.CatalogosValores cv ON cv.valor_id = l.lado_valor_id
        OUTER APPLY (SELECT TOP (1) g.x_m, g.y_m, g.ancho_m, g.alto_m FROM dbo.Lugares g
                     WHERE g.linea_id = l.linea_id ORDER BY g.lugar_id) lg;
        SET IDENTITY_INSERT v2.Sistemas OFF;
    END
    INSERT v2.MapaLlaves (entidad, guid_viejo, num_nuevo, tabla_vieja, codigo)
    SELECT 'Sistema', l.linea_id, l.linea_num, N'Lineas', l.codigo FROM dbo.Lineas l
    WHERE NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m WHERE m.entidad = 'Sistema' AND m.num_nuevo = l.linea_num);

    -- ================================================================ 4. Tramos (TramosLinea)
    IF OBJECT_ID(N'v2.Tramos', N'U') IS NULL
    BEGIN
        CREATE TABLE v2.Tramos (
            tramo_id          smallint IDENTITY(1,1) NOT NULL CONSTRAINT PK_v2_Tramos PRIMARY KEY,
            sistema_id        smallint      NOT NULL,
            orden             smallint      NOT NULL,
            tipo              varchar(14)   NOT NULL CONSTRAINT DF_v2_Tramos_tipo DEFAULT ('tramo_linea'),
            codigo            varchar(20)   NOT NULL,
            nombre            nvarchar(100) NOT NULL,
            longitud_m        decimal(7,2)  NULL,
            velocidad_nominal decimal(6,2)  NULL,
            m_min_por_hz      decimal(8,4)  NULL,
            activo            bit           NOT NULL CONSTRAINT DF_v2_Tramos_activo DEFAULT (1),
            CONSTRAINT UQ_v2_Tramos_sistema_codigo UNIQUE (sistema_id, codigo),
            CONSTRAINT UQ_v2_Tramos_sistema_orden  UNIQUE (sistema_id, orden),
            CONSTRAINT UQ_v2_Tramos_tramo_sistema  UNIQUE (tramo_id, sistema_id),
            CONSTRAINT CK_v2_Tramos_orden CHECK (orden > 0),
            CONSTRAINT CK_v2_Tramos_tipo CHECK (tipo IN ('tramo_linea','banda','ducto','surtidor','mesa'))
        );
        SET IDENTITY_INSERT v2.Tramos ON;
        INSERT v2.Tramos (tramo_id, sistema_id, orden, tipo, codigo, nombre, longitud_m, velocidad_nominal, m_min_por_hz, activo)
        SELECT t.tramo_id, sm.num_nuevo, t.orden, 'tramo_linea', t.codigo, t.nombre, t.longitud_m,
               t.velocidad_nominal_m_min, t.m_min_por_hz, t.activo
        FROM dbo.TramosLinea t
        JOIN v2.MapaLlaves sm ON sm.entidad = 'Sistema' AND sm.guid_viejo = t.linea_id;
        SET IDENTITY_INSERT v2.Tramos OFF;
    END

    -- ================================================================ 5. Ubicaciones (Lugares)
    IF OBJECT_ID(N'v2.Ubicaciones', N'U') IS NULL
    BEGIN
        CREATE TABLE v2.Ubicaciones (
            ubicacion_id smallint IDENTITY(1,1) NOT NULL CONSTRAINT PK_v2_Ubicaciones PRIMARY KEY,
            planta_num   tinyint       NOT NULL,
            seccion_id   tinyint       NULL,
            codigo       varchar(20)   NOT NULL,
            nombre       nvarchar(100) NOT NULL,
            tipo         varchar(20)   NOT NULL,
            referencia   nvarchar(200) NULL,
            plano_x      decimal(7,2)  NULL,
            plano_y      decimal(7,2)  NULL,
            plano_ancho  decimal(7,2)  NULL,
            plano_largo  decimal(7,2)  NULL,
            activa       bit           NOT NULL CONSTRAINT DF_v2_Ubicaciones_activa DEFAULT (1),
            padre_id     smallint      NULL,   -- EXTRA: conserva Lugares.padre_lugar_id (jerarquia de lugares)
            sistema_id   smallint      NULL,   -- EXTRA: conserva Lugares.linea_id (lugares tipo LINEA)
            CONSTRAINT UQ_v2_Ubicaciones_planta_codigo UNIQUE (planta_num, codigo),
            CONSTRAINT CK_v2_Ubicaciones_padre CHECK (padre_id IS NULL OR padre_id <> ubicacion_id)
        );
        SET IDENTITY_INSERT v2.Ubicaciones ON;
        INSERT v2.Ubicaciones (ubicacion_id, planta_num, seccion_id, codigo, nombre, tipo, referencia,
                               plano_x, plano_y, plano_ancho, plano_largo, activa, padre_id, sistema_id)
        SELECT g.lugar_id, pm.num_nuevo,
               COALESCE(sc.num_nuevo,
                        CASE WHEN cv.codigo = 'AREA_LINEAS'
                             THEN (SELECT s.seccion_id FROM v2.Secciones s WHERE s.planta_num = pm.num_nuevo AND s.codigo = 'LINEAS') END),
               g.codigo, g.nombre, ISNULL(cv.codigo, 'SIN_TIPO'), g.referencia,
               g.x_m, g.y_m, g.ancho_m, g.alto_m, g.activa, g.padre_lugar_id, l.linea_num
        FROM dbo.Lugares g
        JOIN v2.MapaLlaves pm ON pm.entidad = 'Planta' AND pm.guid_viejo = g.planta_id
        LEFT JOIN dbo.CatalogosValores cv ON cv.valor_id = g.tipo_valor_id
        LEFT JOIN dbo.Lineas l ON l.linea_id = g.linea_id
        LEFT JOIN v2.MapaLlaves sc ON sc.entidad = 'Seccion' AND sc.guid_viejo = l.area_id;
        SET IDENTITY_INSERT v2.Ubicaciones OFF;
    END

    -- ================================================================ 6. ModelosInversor
    IF OBJECT_ID(N'v2.ModelosInversor', N'U') IS NULL
    BEGIN
        CREATE TABLE v2.ModelosInversor (
            modelo_inversor_id smallint IDENTITY(1,1) NOT NULL CONSTRAINT PK_v2_ModelosInversor PRIMARY KEY,
            marca            nvarchar(60)  NOT NULL,
            modelo           nvarchar(60)  NOT NULL,
            protocolo        varchar(12)   NOT NULL,
            funciones_modbus varchar(20)   NULL,
            baudios          int           NULL,
            paridad          char(1)       NULL,
            notas            nvarchar(300) NULL,
            activo           bit           NOT NULL CONSTRAINT DF_v2_ModelosInversor_activo DEFAULT (1),
            CONSTRAINT UQ_v2_ModelosInversor UNIQUE (marca, modelo),
            CONSTRAINT CK_v2_ModInv_protocolo CHECK (protocolo IN ('MODBUS_RTU','MODBUS_TCP','OTRO'))
        );
        SET IDENTITY_INSERT v2.ModelosInversor ON;
        INSERT v2.ModelosInversor (modelo_inversor_id, marca, modelo, protocolo, funciones_modbus, baudios, paridad, notas, activo)
        SELECT m.modelo_inversor_id, m.marca, m.modelo, m.protocolo, m.funciones_modbus, m.baudios, m.paridad, m.notas, m.activo
        FROM dbo.ModelosInversor m;
        SET IDENTITY_INSERT v2.ModelosInversor OFF;
    END

    -- ================================================================ 7. Cajas (CajasInversores + Nodos + Dispositivos)
    IF OBJECT_ID(N'v2.Cajas', N'U') IS NULL
    BEGIN
        CREATE TABLE v2.Cajas (
            caja_num            smallint IDENTITY(1,1) NOT NULL CONSTRAINT PK_v2_Cajas PRIMARY KEY,
            sistema_id          smallint      NOT NULL,
            tramo_id            smallint      NULL,
            posicion            tinyint       NOT NULL,
            codigo              varchar(8)    NOT NULL,
            riel                nvarchar(40)  NULL,
            sensor_piezas       bit           NOT NULL CONSTRAINT DF_v2_Cajas_sensor DEFAULT (0),
            activa              bit           NOT NULL CONSTRAINT DF_v2_Cajas_activa DEFAULT (1),
            observaciones       nvarchar(500) NULL,
            mac                 char(12)      NOT NULL,
            clave_hash          varbinary(64) NULL,
            firmware            varchar(40)   NULL,
            intervalo_envio_min smallint      NOT NULL,
            instalada_en        datetime2(0)  NULL,
            CONSTRAINT UQ_v2_Cajas_sistema_posicion UNIQUE (sistema_id, posicion),
            CONSTRAINT UQ_v2_Cajas_sistema_codigo   UNIQUE (sistema_id, codigo),
            CONSTRAINT UQ_v2_Cajas_mac              UNIQUE (mac),
            CONSTRAINT CK_v2_Cajas_posicion  CHECK (posicion > 0),
            CONSTRAINT CK_v2_Cajas_mac       CHECK (LEN(mac) = 12 AND mac NOT LIKE '%[^0-9A-F]%'),
            CONSTRAINT CK_v2_Cajas_intervalo CHECK (intervalo_envio_min BETWEEN 1 AND 1440)
        );
        CREATE UNIQUE INDEX UX_v2_Cajas_sensor_piezas ON v2.Cajas (sistema_id) WHERE sensor_piezas = 1;

        SELECT c.caja_id, c.caja_num, c.codigo AS caja_codigo, l.linea_num, c.tramo_id, c.posicion, c.guardamotor_riel,
               c.es_sensor_piezas, c.activa, c.observaciones, c.ubicacion, c.activada_en,
               n.nodo_id, n.nodo_num, n.mac, n.firmware_version, n.intervalo_envio_min, n.fecha_instalacion,
               d.dispositivo_id, d.codigo AS disp_codigo, d.clave_hash
        INTO #cn
        FROM dbo.CajasInversores c
        JOIN dbo.Lineas l ON l.linea_id = c.linea_id
        JOIN dbo.AsignacionNodoCaja a ON a.caja_id = c.caja_id AND a.hasta IS NULL
        JOIN dbo.Nodos n ON n.nodo_id = a.nodo_id
        JOIN dbo.Dispositivos d ON d.dispositivo_id = n.dispositivo_id;

        SET IDENTITY_INSERT v2.Cajas ON;
        INSERT v2.Cajas (caja_num, sistema_id, tramo_id, posicion, codigo, riel, sensor_piezas, activa, observaciones,
                         mac, clave_hash, firmware, intervalo_envio_min, instalada_en)
        SELECT x.caja_num, x.linea_num, x.tramo_id, x.posicion, x.caja_codigo, x.guardamotor_riel, x.es_sensor_piezas, x.activa,
               CASE WHEN x.ubicacion IS NULL THEN x.observaciones
                    WHEN x.observaciones IS NULL THEN LEFT(N'Ubicacion: ' + x.ubicacion, 500)
                    ELSE LEFT(x.observaciones + N' | Ubicacion: ' + x.ubicacion, 500) END,
               x.mac, x.clave_hash, x.firmware_version, x.intervalo_envio_min,
               COALESCE(CAST(x.fecha_instalacion AS datetime2(0)), CAST(x.activada_en AS datetime2(0)))
        FROM #cn x;
        SET IDENTITY_INSERT v2.Cajas OFF;

        INSERT v2.MapaLlaves (entidad, guid_viejo, num_nuevo, tabla_vieja, codigo)
        SELECT 'Caja', x.caja_id, x.caja_num, N'CajasInversores', x.caja_codigo FROM #cn x
        WHERE NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m WHERE m.entidad = 'Caja' AND m.num_nuevo = x.caja_num);
        INSERT v2.MapaLlaves (entidad, guid_viejo, num_nuevo, tabla_vieja, codigo)
        SELECT 'Nodo', x.nodo_id, x.caja_num, N'Nodos', N'nodo_num=' + CAST(x.nodo_num AS nvarchar(10)) FROM #cn x
        WHERE NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m WHERE m.entidad = 'Nodo' AND m.num_nuevo = x.caja_num);
        INSERT v2.MapaLlaves (entidad, guid_viejo, num_nuevo, tabla_vieja, codigo)
        SELECT 'Dispositivo', x.dispositivo_id, x.caja_num, N'Dispositivos', x.disp_codigo FROM #cn x
        WHERE NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m WHERE m.entidad = 'Dispositivo' AND m.num_nuevo = x.caja_num);
        DROP TABLE #cn;
    END

    -- ================================================================ 8. Inversores (Inversores + Tomas + TomaPresencia)
    IF OBJECT_ID(N'v2.Inversores', N'U') IS NULL
    BEGIN
        CREATE TABLE v2.Inversores (
            inversor_num       smallint IDENTITY(1,1) NOT NULL CONSTRAINT PK_v2_Inversores PRIMARY KEY,
            caja_num           smallint     NOT NULL,
            posicion_en_caja   tinyint      NOT NULL,
            direccion_modbus   tinyint      NOT NULL,
            modelo_inversor_id smallint     NOT NULL,
            serie              varchar(50)  NOT NULL,
            kw                 decimal(6,2) NULL,
            corriente_nominal_ca    smallint NULL,
            corriente_programada_ca smallint NULL,
            firmware           varchar(20)  NULL,
            tiene_toma         bit          NOT NULL CONSTRAINT DF_v2_Inversores_tiene_toma DEFAULT (1),
            guardamotor        nvarchar(100) NULL,
            conectado          bit          NOT NULL CONSTRAINT DF_v2_Inversores_conectado DEFAULT (1),
            activo             bit          NOT NULL CONSTRAINT DF_v2_Inversores_activo DEFAULT (1),
            CONSTRAINT UQ_v2_Inversores_serie UNIQUE (serie),
            CONSTRAINT UQ_v2_Inversores_caja_posicion UNIQUE (caja_num, posicion_en_caja),
            CONSTRAINT UQ_v2_Inversores_caja_modbus   UNIQUE (caja_num, direccion_modbus),
            CONSTRAINT CK_v2_Inv_posicion CHECK (posicion_en_caja > 0),
            CONSTRAINT CK_v2_Inv_modbus   CHECK (direccion_modbus BETWEEN 1 AND 247)
        );

        SELECT i.inversor_id, i.inversor_num, i.serie, i.modelo_inversor_id, i.direccion_modbus, i.potencia_kw,
               i.corriente_nominal_ca, i.corriente_motor_programada_ca, i.firmware,
               t.toma_id, t.toma_num, t.numero, t.guardamotor, t.activa, c.caja_num, ISNULL(tp.conectada, 1) AS conectada
        INTO #iv
        FROM dbo.Inversores i
        JOIN dbo.TomaInversorHistorial h ON h.inversor_id = i.inversor_id AND h.hasta IS NULL
        JOIN dbo.Tomas t ON t.toma_id = h.toma_id
        JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
        LEFT JOIN dbo.TomaPresencia tp ON tp.toma_id = t.toma_id;

        SET IDENTITY_INSERT v2.Inversores ON;
        INSERT v2.Inversores (inversor_num, caja_num, posicion_en_caja, direccion_modbus, modelo_inversor_id, serie, kw,
                              corriente_nominal_ca, corriente_programada_ca, firmware, tiene_toma, guardamotor, conectado, activo)
        SELECT x.inversor_num, x.caja_num, x.numero, x.direccion_modbus, x.modelo_inversor_id, x.serie, x.potencia_kw,
               x.corriente_nominal_ca, x.corriente_motor_programada_ca, x.firmware, x.conectada, x.guardamotor, x.conectada, x.activa
        FROM #iv x;
        SET IDENTITY_INSERT v2.Inversores OFF;

        INSERT v2.MapaLlaves (entidad, guid_viejo, num_nuevo, tabla_vieja, codigo)
        SELECT 'Inversor', x.inversor_id, x.inversor_num, N'Inversores', x.serie FROM #iv x
        WHERE NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m WHERE m.entidad = 'Inversor' AND m.num_nuevo = x.inversor_num);
        INSERT v2.MapaLlaves (entidad, guid_viejo, num_nuevo, tabla_vieja, codigo)
        SELECT 'Toma', x.toma_id, x.inversor_num, N'Tomas', N'toma_num=' + CAST(x.toma_num AS nvarchar(10)) FROM #iv x
        WHERE NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m WHERE m.entidad = 'Toma' AND m.num_nuevo = x.inversor_num);
        DROP TABLE #iv;
    END

    -- ================================================================ 9. MapaRegistrosInversor
    IF OBJECT_ID(N'v2.MapaRegistrosInversor', N'U') IS NULL
    BEGIN
        CREATE TABLE v2.MapaRegistrosInversor (
            mapa_id            smallint IDENTITY(1,1) NOT NULL CONSTRAINT PK_v2_MapaRegistrosInversor PRIMARY KEY,
            modelo_inversor_id smallint     NOT NULL,
            variable_num       smallint     NOT NULL,   -- FK a v2.Variables la crea la migracion de Equipos (V051+)
            registro           varchar(12)  NOT NULL,
            registro_alto      varchar(12)  NULL,
            tipo_dato          varchar(6)   NOT NULL,
            escala             decimal(12,6) NOT NULL,
            columna_lectura    sysname      NULL,
            confirmado         bit          NOT NULL CONSTRAINT DF_v2_MapaReg_confirmado DEFAULT (0),
            vigente_desde      datetime2(0) NOT NULL,
            vigente_hasta      datetime2(0) NULL,
            CONSTRAINT CK_v2_MapaReg_tipo CHECK (tipo_dato IN ('UINT16','INT16','UINT32','BITS')),
            CONSTRAINT CK_v2_MapaReg_vigencia CHECK (vigente_hasta IS NULL OR vigente_hasta > vigente_desde)
        );
        CREATE UNIQUE INDEX UX_v2_MapaReg_vigente ON v2.MapaRegistrosInversor (modelo_inversor_id, variable_num)
            WHERE vigente_hasta IS NULL;
        SET IDENTITY_INSERT v2.MapaRegistrosInversor ON;
        INSERT v2.MapaRegistrosInversor (mapa_id, modelo_inversor_id, variable_num, registro, registro_alto, tipo_dato, escala,
                                         columna_lectura, confirmado, vigente_desde, vigente_hasta)
        SELECT m.mapa_id, m.modelo_inversor_id, v.variable_num, m.registro, m.registro_alto, m.tipo_dato, m.escala,
               m.columna_lectura, m.confirmado, CAST(m.vigente_desde AS datetime2(0)), CAST(m.vigente_hasta AS datetime2(0))
        FROM dbo.MapaRegistrosInversor m JOIN dbo.Variables v ON v.variable_id = m.variable_id;
        SET IDENTITY_INSERT v2.MapaRegistrosInversor OFF;
    END

    -- ================================================================ 10. PuntosAcceso
    IF OBJECT_ID(N'v2.PuntosAcceso', N'U') IS NULL
    BEGIN
        CREATE TABLE v2.PuntosAcceso (
            ap_id        smallint IDENTITY(1,1) NOT NULL CONSTRAINT PK_v2_PuntosAcceso PRIMARY KEY,
            planta_num   tinyint      NOT NULL,
            nombre       varchar(20)  NOT NULL,
            bssid        char(12)     NULL,
            ubicacion_id smallint     NULL,   -- sin origen en dbo.PuntosAcceso: queda NULL (ver referencia)
            lado         varchar(12)  NULL,
            referencia   nvarchar(200) NULL,  -- EXTRA: conserva PuntosAcceso.referencia
            activo       bit          NOT NULL CONSTRAINT DF_v2_PuntosAcceso_activo DEFAULT (1),
            CONSTRAINT UQ_v2_PuntosAcceso_planta_nombre UNIQUE (planta_num, nombre)
        );
        CREATE UNIQUE INDEX UX_v2_PuntosAcceso_bssid ON v2.PuntosAcceso (bssid) WHERE bssid IS NOT NULL;
        SET IDENTITY_INSERT v2.PuntosAcceso ON;
        INSERT v2.PuntosAcceso (ap_id, planta_num, nombre, bssid, ubicacion_id, lado, referencia, activo)
        SELECT a.ap_id, pm.num_nuevo, a.nombre, a.bssid, NULL, cv.codigo, a.referencia, a.activo
        FROM dbo.PuntosAcceso a
        JOIN v2.MapaLlaves pm ON pm.entidad = 'Planta' AND pm.guid_viejo = a.planta_id
        LEFT JOIN dbo.CatalogosValores cv ON cv.valor_id = a.lado_valor_id;
        SET IDENTITY_INSERT v2.PuntosAcceso OFF;
    END

    -- ================================================================ 11. Balizas
    IF OBJECT_ID(N'v2.Balizas', N'U') IS NULL
    BEGIN
        CREATE TABLE v2.Balizas (
            baliza_id         smallint IDENTITY(1,1) NOT NULL CONSTRAINT PK_v2_Balizas PRIMARY KEY,
            mac               char(12)     NOT NULL CONSTRAINT UQ_v2_Balizas_mac UNIQUE,
            modelo            nvarchar(60) NOT NULL,
            pila_tipo         varchar(10)  NULL,
            pila_fecha        date         NULL,
            pila_pct          tinyint      NULL,
            estado            varchar(6)   NOT NULL,
            ultima_senal      datetime2(0) NULL,
            ultima_ubicacion  smallint     NULL,   -- sin origen en dbo.Balizas: queda NULL hasta que lo llene la ingesta
            es_referencia     bit          NOT NULL CONSTRAINT DF_v2_Balizas_ref DEFAULT (0),
            ubicacion_id      smallint     NULL,   -- solo la baliza fija (es_referencia = 1)
            CONSTRAINT CK_v2_Balizas_pila   CHECK (pila_pct IS NULL OR pila_pct BETWEEN 0 AND 100),
            CONSTRAINT CK_v2_Balizas_estado CHECK (estado IN ('ACTIVA','BAJA')),
            CONSTRAINT CK_v2_Balizas_fija   CHECK (es_referencia = 0 OR ubicacion_id IS NOT NULL)
        );
        SET IDENTITY_INSERT v2.Balizas ON;
        INSERT v2.Balizas (baliza_id, mac, modelo, pila_tipo, pila_fecha, pila_pct, estado, ultima_senal, ultima_ubicacion,
                           es_referencia, ubicacion_id)
        SELECT b.baliza_id, b.mac, b.modelo, b.pila_tipo, b.pila_instalada_en, b.pila_pct, b.estado,
               CAST(b.ultima_lectura_en AS datetime2(0)), NULL, b.es_referencia, b.lugar_id
        FROM dbo.Balizas b;
        SET IDENTITY_INSERT v2.Balizas OFF;
    END

    -- ================================================================ FK (con consulta de huerfanos antes de cada una)

    -- FK FK_v2_Secciones_Plantas: Secciones(planta_num) -> Plantas(planta_num)
    IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_v2_Secciones_Plantas' AND parent_object_id = OBJECT_ID(N'v2.Secciones'))
    BEGIN
        SET @d = NULL;
        SELECT @d = STRING_AGG(CAST(x.k AS nvarchar(40)), N', ') FROM (
            SELECT TOP (20) c.seccion_id AS k FROM v2.Secciones c
            WHERE c.planta_num IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Plantas p WHERE p.planta_num = c.planta_num)) x;
        IF @d IS NOT NULL
        BEGIN
            SET @d = LEFT(N'V050 huerfanos para FK_v2_Secciones_Plantas (Secciones.planta_num sin padre en Plantas); llaves hijo: ' + @d, 2000);
            THROW 50501, @d, 1;
        END
        ALTER TABLE v2.Secciones WITH CHECK ADD CONSTRAINT FK_v2_Secciones_Plantas
            FOREIGN KEY (planta_num) REFERENCES v2.Plantas (planta_num);
    END

    -- FK FK_v2_Sistemas_Secciones: Sistemas(seccion_id) -> Secciones(seccion_id)
    IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_v2_Sistemas_Secciones' AND parent_object_id = OBJECT_ID(N'v2.Sistemas'))
    BEGIN
        SET @d = NULL;
        SELECT @d = STRING_AGG(CAST(x.k AS nvarchar(40)), N', ') FROM (
            SELECT TOP (20) c.sistema_id AS k FROM v2.Sistemas c
            WHERE c.seccion_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Secciones p WHERE p.seccion_id = c.seccion_id)) x;
        IF @d IS NOT NULL
        BEGIN
            SET @d = LEFT(N'V050 huerfanos para FK_v2_Sistemas_Secciones (Sistemas.seccion_id sin padre en Secciones); llaves hijo: ' + @d, 2000);
            THROW 50501, @d, 1;
        END
        ALTER TABLE v2.Sistemas WITH CHECK ADD CONSTRAINT FK_v2_Sistemas_Secciones
            FOREIGN KEY (seccion_id) REFERENCES v2.Secciones (seccion_id);
    END

    -- FK FK_v2_Sistemas_alimenta: Sistemas(alimenta_a) -> Sistemas(sistema_id)
    IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_v2_Sistemas_alimenta' AND parent_object_id = OBJECT_ID(N'v2.Sistemas'))
    BEGIN
        SET @d = NULL;
        SELECT @d = STRING_AGG(CAST(x.k AS nvarchar(40)), N', ') FROM (
            SELECT TOP (20) c.sistema_id AS k FROM v2.Sistemas c
            WHERE c.alimenta_a IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Sistemas p WHERE p.sistema_id = c.alimenta_a)) x;
        IF @d IS NOT NULL
        BEGIN
            SET @d = LEFT(N'V050 huerfanos para FK_v2_Sistemas_alimenta (Sistemas.alimenta_a sin padre en Sistemas); llaves hijo: ' + @d, 2000);
            THROW 50501, @d, 1;
        END
        ALTER TABLE v2.Sistemas WITH CHECK ADD CONSTRAINT FK_v2_Sistemas_alimenta
            FOREIGN KEY (alimenta_a) REFERENCES v2.Sistemas (sistema_id);
    END

    -- FK FK_v2_Tramos_Sistemas: Tramos(sistema_id) -> Sistemas(sistema_id)
    IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_v2_Tramos_Sistemas' AND parent_object_id = OBJECT_ID(N'v2.Tramos'))
    BEGIN
        SET @d = NULL;
        SELECT @d = STRING_AGG(CAST(x.k AS nvarchar(40)), N', ') FROM (
            SELECT TOP (20) c.tramo_id AS k FROM v2.Tramos c
            WHERE c.sistema_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Sistemas p WHERE p.sistema_id = c.sistema_id)) x;
        IF @d IS NOT NULL
        BEGIN
            SET @d = LEFT(N'V050 huerfanos para FK_v2_Tramos_Sistemas (Tramos.sistema_id sin padre en Sistemas); llaves hijo: ' + @d, 2000);
            THROW 50501, @d, 1;
        END
        ALTER TABLE v2.Tramos WITH CHECK ADD CONSTRAINT FK_v2_Tramos_Sistemas
            FOREIGN KEY (sistema_id) REFERENCES v2.Sistemas (sistema_id);
    END

    -- FK FK_v2_Ubicaciones_Plantas: Ubicaciones(planta_num) -> Plantas(planta_num)
    IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_v2_Ubicaciones_Plantas' AND parent_object_id = OBJECT_ID(N'v2.Ubicaciones'))
    BEGIN
        SET @d = NULL;
        SELECT @d = STRING_AGG(CAST(x.k AS nvarchar(40)), N', ') FROM (
            SELECT TOP (20) c.ubicacion_id AS k FROM v2.Ubicaciones c
            WHERE c.planta_num IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Plantas p WHERE p.planta_num = c.planta_num)) x;
        IF @d IS NOT NULL
        BEGIN
            SET @d = LEFT(N'V050 huerfanos para FK_v2_Ubicaciones_Plantas (Ubicaciones.planta_num sin padre en Plantas); llaves hijo: ' + @d, 2000);
            THROW 50501, @d, 1;
        END
        ALTER TABLE v2.Ubicaciones WITH CHECK ADD CONSTRAINT FK_v2_Ubicaciones_Plantas
            FOREIGN KEY (planta_num) REFERENCES v2.Plantas (planta_num);
    END

    -- FK FK_v2_Ubicaciones_Secciones: Ubicaciones(seccion_id) -> Secciones(seccion_id)
    IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_v2_Ubicaciones_Secciones' AND parent_object_id = OBJECT_ID(N'v2.Ubicaciones'))
    BEGIN
        SET @d = NULL;
        SELECT @d = STRING_AGG(CAST(x.k AS nvarchar(40)), N', ') FROM (
            SELECT TOP (20) c.ubicacion_id AS k FROM v2.Ubicaciones c
            WHERE c.seccion_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Secciones p WHERE p.seccion_id = c.seccion_id)) x;
        IF @d IS NOT NULL
        BEGIN
            SET @d = LEFT(N'V050 huerfanos para FK_v2_Ubicaciones_Secciones (Ubicaciones.seccion_id sin padre en Secciones); llaves hijo: ' + @d, 2000);
            THROW 50501, @d, 1;
        END
        ALTER TABLE v2.Ubicaciones WITH CHECK ADD CONSTRAINT FK_v2_Ubicaciones_Secciones
            FOREIGN KEY (seccion_id) REFERENCES v2.Secciones (seccion_id);
    END

    -- FK FK_v2_Ubicaciones_padre: Ubicaciones(padre_id) -> Ubicaciones(ubicacion_id)
    IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_v2_Ubicaciones_padre' AND parent_object_id = OBJECT_ID(N'v2.Ubicaciones'))
    BEGIN
        SET @d = NULL;
        SELECT @d = STRING_AGG(CAST(x.k AS nvarchar(40)), N', ') FROM (
            SELECT TOP (20) c.ubicacion_id AS k FROM v2.Ubicaciones c
            WHERE c.padre_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Ubicaciones p WHERE p.ubicacion_id = c.padre_id)) x;
        IF @d IS NOT NULL
        BEGIN
            SET @d = LEFT(N'V050 huerfanos para FK_v2_Ubicaciones_padre (Ubicaciones.padre_id sin padre en Ubicaciones); llaves hijo: ' + @d, 2000);
            THROW 50501, @d, 1;
        END
        ALTER TABLE v2.Ubicaciones WITH CHECK ADD CONSTRAINT FK_v2_Ubicaciones_padre
            FOREIGN KEY (padre_id) REFERENCES v2.Ubicaciones (ubicacion_id);
    END

    -- FK FK_v2_Ubicaciones_Sistemas: Ubicaciones(sistema_id) -> Sistemas(sistema_id)
    IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_v2_Ubicaciones_Sistemas' AND parent_object_id = OBJECT_ID(N'v2.Ubicaciones'))
    BEGIN
        SET @d = NULL;
        SELECT @d = STRING_AGG(CAST(x.k AS nvarchar(40)), N', ') FROM (
            SELECT TOP (20) c.ubicacion_id AS k FROM v2.Ubicaciones c
            WHERE c.sistema_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Sistemas p WHERE p.sistema_id = c.sistema_id)) x;
        IF @d IS NOT NULL
        BEGIN
            SET @d = LEFT(N'V050 huerfanos para FK_v2_Ubicaciones_Sistemas (Ubicaciones.sistema_id sin padre en Sistemas); llaves hijo: ' + @d, 2000);
            THROW 50501, @d, 1;
        END
        ALTER TABLE v2.Ubicaciones WITH CHECK ADD CONSTRAINT FK_v2_Ubicaciones_Sistemas
            FOREIGN KEY (sistema_id) REFERENCES v2.Sistemas (sistema_id);
    END

    -- FK FK_v2_Cajas_Sistemas: Cajas(sistema_id) -> Sistemas(sistema_id)
    IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_v2_Cajas_Sistemas' AND parent_object_id = OBJECT_ID(N'v2.Cajas'))
    BEGIN
        SET @d = NULL;
        SELECT @d = STRING_AGG(CAST(x.k AS nvarchar(40)), N', ') FROM (
            SELECT TOP (20) c.caja_num AS k FROM v2.Cajas c
            WHERE c.sistema_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Sistemas p WHERE p.sistema_id = c.sistema_id)) x;
        IF @d IS NOT NULL
        BEGIN
            SET @d = LEFT(N'V050 huerfanos para FK_v2_Cajas_Sistemas (Cajas.sistema_id sin padre en Sistemas); llaves hijo: ' + @d, 2000);
            THROW 50501, @d, 1;
        END
        ALTER TABLE v2.Cajas WITH CHECK ADD CONSTRAINT FK_v2_Cajas_Sistemas
            FOREIGN KEY (sistema_id) REFERENCES v2.Sistemas (sistema_id);
    END

    -- FK FK_v2_Cajas_Tramos: Cajas(tramo_id, sistema_id) -> Tramos(tramo_id, sistema_id)
    IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_v2_Cajas_Tramos' AND parent_object_id = OBJECT_ID(N'v2.Cajas'))
    BEGIN
        SET @d = NULL;
        SELECT @d = STRING_AGG(CAST(x.k AS nvarchar(40)), N', ') FROM (
            SELECT TOP (20) c.caja_num AS k FROM v2.Cajas c
            WHERE c.tramo_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Tramos p WHERE p.tramo_id = c.tramo_id AND p.sistema_id = c.sistema_id)) x;
        IF @d IS NOT NULL
        BEGIN
            SET @d = LEFT(N'V050 huerfanos para FK_v2_Cajas_Tramos (Cajas.tramo_id, sistema_id sin padre en Tramos); llaves hijo: ' + @d, 2000);
            THROW 50501, @d, 1;
        END
        ALTER TABLE v2.Cajas WITH CHECK ADD CONSTRAINT FK_v2_Cajas_Tramos
            FOREIGN KEY (tramo_id, sistema_id) REFERENCES v2.Tramos (tramo_id, sistema_id);
    END

    -- FK FK_v2_Inversores_Cajas: Inversores(caja_num) -> Cajas(caja_num)
    IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_v2_Inversores_Cajas' AND parent_object_id = OBJECT_ID(N'v2.Inversores'))
    BEGIN
        SET @d = NULL;
        SELECT @d = STRING_AGG(CAST(x.k AS nvarchar(40)), N', ') FROM (
            SELECT TOP (20) c.inversor_num AS k FROM v2.Inversores c
            WHERE c.caja_num IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Cajas p WHERE p.caja_num = c.caja_num)) x;
        IF @d IS NOT NULL
        BEGIN
            SET @d = LEFT(N'V050 huerfanos para FK_v2_Inversores_Cajas (Inversores.caja_num sin padre en Cajas); llaves hijo: ' + @d, 2000);
            THROW 50501, @d, 1;
        END
        ALTER TABLE v2.Inversores WITH CHECK ADD CONSTRAINT FK_v2_Inversores_Cajas
            FOREIGN KEY (caja_num) REFERENCES v2.Cajas (caja_num);
    END

    -- FK FK_v2_Inversores_Modelos: Inversores(modelo_inversor_id) -> ModelosInversor(modelo_inversor_id)
    IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_v2_Inversores_Modelos' AND parent_object_id = OBJECT_ID(N'v2.Inversores'))
    BEGIN
        SET @d = NULL;
        SELECT @d = STRING_AGG(CAST(x.k AS nvarchar(40)), N', ') FROM (
            SELECT TOP (20) c.inversor_num AS k FROM v2.Inversores c
            WHERE c.modelo_inversor_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.ModelosInversor p WHERE p.modelo_inversor_id = c.modelo_inversor_id)) x;
        IF @d IS NOT NULL
        BEGIN
            SET @d = LEFT(N'V050 huerfanos para FK_v2_Inversores_Modelos (Inversores.modelo_inversor_id sin padre en ModelosInversor); llaves hijo: ' + @d, 2000);
            THROW 50501, @d, 1;
        END
        ALTER TABLE v2.Inversores WITH CHECK ADD CONSTRAINT FK_v2_Inversores_Modelos
            FOREIGN KEY (modelo_inversor_id) REFERENCES v2.ModelosInversor (modelo_inversor_id);
    END

    -- FK FK_v2_MapaReg_Modelos: MapaRegistrosInversor(modelo_inversor_id) -> ModelosInversor(modelo_inversor_id)
    IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_v2_MapaReg_Modelos' AND parent_object_id = OBJECT_ID(N'v2.MapaRegistrosInversor'))
    BEGIN
        SET @d = NULL;
        SELECT @d = STRING_AGG(CAST(x.k AS nvarchar(40)), N', ') FROM (
            SELECT TOP (20) c.mapa_id AS k FROM v2.MapaRegistrosInversor c
            WHERE c.modelo_inversor_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.ModelosInversor p WHERE p.modelo_inversor_id = c.modelo_inversor_id)) x;
        IF @d IS NOT NULL
        BEGIN
            SET @d = LEFT(N'V050 huerfanos para FK_v2_MapaReg_Modelos (MapaRegistrosInversor.modelo_inversor_id sin padre en ModelosInversor); llaves hijo: ' + @d, 2000);
            THROW 50501, @d, 1;
        END
        ALTER TABLE v2.MapaRegistrosInversor WITH CHECK ADD CONSTRAINT FK_v2_MapaReg_Modelos
            FOREIGN KEY (modelo_inversor_id) REFERENCES v2.ModelosInversor (modelo_inversor_id);
    END

    -- FK FK_v2_PuntosAcceso_Plantas: PuntosAcceso(planta_num) -> Plantas(planta_num)
    IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_v2_PuntosAcceso_Plantas' AND parent_object_id = OBJECT_ID(N'v2.PuntosAcceso'))
    BEGIN
        SET @d = NULL;
        SELECT @d = STRING_AGG(CAST(x.k AS nvarchar(40)), N', ') FROM (
            SELECT TOP (20) c.ap_id AS k FROM v2.PuntosAcceso c
            WHERE c.planta_num IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Plantas p WHERE p.planta_num = c.planta_num)) x;
        IF @d IS NOT NULL
        BEGIN
            SET @d = LEFT(N'V050 huerfanos para FK_v2_PuntosAcceso_Plantas (PuntosAcceso.planta_num sin padre en Plantas); llaves hijo: ' + @d, 2000);
            THROW 50501, @d, 1;
        END
        ALTER TABLE v2.PuntosAcceso WITH CHECK ADD CONSTRAINT FK_v2_PuntosAcceso_Plantas
            FOREIGN KEY (planta_num) REFERENCES v2.Plantas (planta_num);
    END

    -- FK FK_v2_PuntosAcceso_Ubicaciones: PuntosAcceso(ubicacion_id) -> Ubicaciones(ubicacion_id)
    IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_v2_PuntosAcceso_Ubicaciones' AND parent_object_id = OBJECT_ID(N'v2.PuntosAcceso'))
    BEGIN
        SET @d = NULL;
        SELECT @d = STRING_AGG(CAST(x.k AS nvarchar(40)), N', ') FROM (
            SELECT TOP (20) c.ap_id AS k FROM v2.PuntosAcceso c
            WHERE c.ubicacion_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Ubicaciones p WHERE p.ubicacion_id = c.ubicacion_id)) x;
        IF @d IS NOT NULL
        BEGIN
            SET @d = LEFT(N'V050 huerfanos para FK_v2_PuntosAcceso_Ubicaciones (PuntosAcceso.ubicacion_id sin padre en Ubicaciones); llaves hijo: ' + @d, 2000);
            THROW 50501, @d, 1;
        END
        ALTER TABLE v2.PuntosAcceso WITH CHECK ADD CONSTRAINT FK_v2_PuntosAcceso_Ubicaciones
            FOREIGN KEY (ubicacion_id) REFERENCES v2.Ubicaciones (ubicacion_id);
    END

    -- FK FK_v2_Balizas_Ubicaciones: Balizas(ubicacion_id) -> Ubicaciones(ubicacion_id)
    IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_v2_Balizas_Ubicaciones' AND parent_object_id = OBJECT_ID(N'v2.Balizas'))
    BEGIN
        SET @d = NULL;
        SELECT @d = STRING_AGG(CAST(x.k AS nvarchar(40)), N', ') FROM (
            SELECT TOP (20) c.baliza_id AS k FROM v2.Balizas c
            WHERE c.ubicacion_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Ubicaciones p WHERE p.ubicacion_id = c.ubicacion_id)) x;
        IF @d IS NOT NULL
        BEGIN
            SET @d = LEFT(N'V050 huerfanos para FK_v2_Balizas_Ubicaciones (Balizas.ubicacion_id sin padre en Ubicaciones); llaves hijo: ' + @d, 2000);
            THROW 50501, @d, 1;
        END
        ALTER TABLE v2.Balizas WITH CHECK ADD CONSTRAINT FK_v2_Balizas_Ubicaciones
            FOREIGN KEY (ubicacion_id) REFERENCES v2.Ubicaciones (ubicacion_id);
    END

    -- FK FK_v2_Balizas_ultima: Balizas(ultima_ubicacion) -> Ubicaciones(ubicacion_id)
    IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_v2_Balizas_ultima' AND parent_object_id = OBJECT_ID(N'v2.Balizas'))
    BEGIN
        SET @d = NULL;
        SELECT @d = STRING_AGG(CAST(x.k AS nvarchar(40)), N', ') FROM (
            SELECT TOP (20) c.baliza_id AS k FROM v2.Balizas c
            WHERE c.ultima_ubicacion IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Ubicaciones p WHERE p.ubicacion_id = c.ultima_ubicacion)) x;
        IF @d IS NOT NULL
        BEGIN
            SET @d = LEFT(N'V050 huerfanos para FK_v2_Balizas_ultima (Balizas.ultima_ubicacion sin padre en Ubicaciones); llaves hijo: ' + @d, 2000);
            THROW 50501, @d, 1;
        END
        ALTER TABLE v2.Balizas WITH CHECK ADD CONSTRAINT FK_v2_Balizas_ultima
            FOREIGN KEY (ultima_ubicacion) REFERENCES v2.Ubicaciones (ubicacion_id);
    END

    -- ================================================================ conteos viejo vs nuevo (THROW si difieren)
    DECLARE @chk TABLE (concepto varchar(70), viejo int, nuevo int);
    INSERT @chk VALUES
     ('Plantas',                (SELECT COUNT(*) FROM dbo.Plantas),         (SELECT COUNT(*) FROM v2.Plantas)),
     ('Areas -> Secciones',     (SELECT COUNT(*) FROM dbo.Areas),           (SELECT COUNT(*) FROM v2.Secciones)),
     ('Lineas -> Sistemas',     (SELECT COUNT(*) FROM dbo.Lineas),          (SELECT COUNT(*) FROM v2.Sistemas)),
     ('TramosLinea -> Tramos',  (SELECT COUNT(*) FROM dbo.TramosLinea),     (SELECT COUNT(*) FROM v2.Tramos)),
     ('Lugares -> Ubicaciones', (SELECT COUNT(*) FROM dbo.Lugares),         (SELECT COUNT(*) FROM v2.Ubicaciones)),
     ('ModelosInversor',        (SELECT COUNT(*) FROM dbo.ModelosInversor), (SELECT COUNT(*) FROM v2.ModelosInversor)),
     ('CajasInversores -> Cajas',(SELECT COUNT(*) FROM dbo.CajasInversores),(SELECT COUNT(*) FROM v2.Cajas)),
     ('Nodos: total = Cajas + nodos sin caja', (SELECT COUNT(*) FROM dbo.Nodos),
         (SELECT COUNT(*) FROM v2.Cajas) + (SELECT COUNT(*) FROM dbo.Nodos n WHERE NOT EXISTS
             (SELECT 1 FROM dbo.AsignacionNodoCaja a WHERE a.nodo_id = n.nodo_id AND a.hasta IS NULL))),
     ('Dispositivos de nodos con caja = Cajas',
         (SELECT COUNT(DISTINCT n.dispositivo_id) FROM dbo.Nodos n JOIN dbo.AsignacionNodoCaja a ON a.nodo_id = n.nodo_id AND a.hasta IS NULL),
         (SELECT COUNT(*) FROM v2.Cajas)),
     ('Inversores',             (SELECT COUNT(*) FROM dbo.Inversores),      (SELECT COUNT(*) FROM v2.Inversores)),
     ('Tomas -> Inversores',    (SELECT COUNT(*) FROM dbo.Tomas),           (SELECT COUNT(*) FROM v2.Inversores)),
     ('TomaPresencia -> Inversores', (SELECT COUNT(*) FROM dbo.TomaPresencia), (SELECT COUNT(*) FROM v2.Inversores)),
     ('MapaRegistrosInversor',  (SELECT COUNT(*) FROM dbo.MapaRegistrosInversor), (SELECT COUNT(*) FROM v2.MapaRegistrosInversor)),
     ('PuntosAcceso',           (SELECT COUNT(*) FROM dbo.PuntosAcceso),    (SELECT COUNT(*) FROM v2.PuntosAcceso)),
     ('Balizas',                (SELECT COUNT(*) FROM dbo.Balizas),         (SELECT COUNT(*) FROM v2.Balizas)),
     ('MapaLlaves Planta',      (SELECT COUNT(*) FROM dbo.Plantas),         (SELECT COUNT(*) FROM v2.MapaLlaves WHERE entidad = 'Planta')),
     ('MapaLlaves Seccion',     (SELECT COUNT(*) FROM dbo.Areas),           (SELECT COUNT(*) FROM v2.MapaLlaves WHERE entidad = 'Seccion')),
     ('MapaLlaves Sistema',     (SELECT COUNT(*) FROM dbo.Lineas),          (SELECT COUNT(*) FROM v2.MapaLlaves WHERE entidad = 'Sistema')),
     ('MapaLlaves Caja',        (SELECT COUNT(*) FROM dbo.CajasInversores), (SELECT COUNT(*) FROM v2.MapaLlaves WHERE entidad = 'Caja')),
     ('MapaLlaves Nodo (con caja)', (SELECT COUNT(*) FROM v2.Cajas),        (SELECT COUNT(*) FROM v2.MapaLlaves WHERE entidad = 'Nodo')),
     ('MapaLlaves Dispositivo (con caja)', (SELECT COUNT(*) FROM v2.Cajas), (SELECT COUNT(*) FROM v2.MapaLlaves WHERE entidad = 'Dispositivo')),
     ('MapaLlaves Inversor',    (SELECT COUNT(*) FROM dbo.Inversores),      (SELECT COUNT(*) FROM v2.MapaLlaves WHERE entidad = 'Inversor')),
     ('MapaLlaves Toma',        (SELECT COUNT(*) FROM dbo.Tomas),           (SELECT COUNT(*) FROM v2.MapaLlaves WHERE entidad = 'Toma'));

    SET @d = NULL;
    SELECT @d = STRING_AGG(CONCAT(concepto, N' viejo=', viejo, N' nuevo=', nuevo), N'; ') FROM @chk WHERE viejo <> nuevo;
    IF @d IS NOT NULL
    BEGIN
        SET @d = LEFT(N'V050: conteos distintos: ' + @d, 2000);
        THROW 50510, @d, 1;
    END

    COMMIT TRANSACTION;
    SELECT concepto, viejo, nuevo FROM @chk ORDER BY concepto;   -- conteos (todos iguales)
    PRINT N'V050 terminada: 11 tablas de Planta en v2, llaves en v2.MapaLlaves.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH
GO

-- ================================================================ RESULT SETS PARA DECISION DE A (solo lectura; dbo intacta)
-- (a) Historial ESP32 <-> caja: dbo.AsignacionNodoCaja con mac y firmware del nodo. No hay Auditoria v2 todavia:
--     A decide si se vuelca a Auditoria al crearla o se deja en dbo hasta el cierre.
SELECT a.asignacion_id, c.caja_num, n.nodo_num, n.mac, n.firmware_version, a.desde, a.hasta, a.motivo, a.usuario_id
FROM dbo.AsignacionNodoCaja a
JOIN dbo.CajasInversores c ON c.caja_id = a.caja_id
JOIN dbo.Nodos n ON n.nodo_id = a.nodo_id
ORDER BY c.caja_num, a.desde;
-- (b) Nodos sin caja vigente (no se copian a v2.Cajas)
SELECT n.nodo_num, n.mac, n.tipo, n.lugar_id, n.firmware_version, d.codigo AS dispositivo_codigo
FROM dbo.Nodos n JOIN dbo.Dispositivos d ON d.dispositivo_id = n.dispositivo_id
WHERE NOT EXISTS (SELECT 1 FROM dbo.AsignacionNodoCaja a WHERE a.nodo_id = n.nodo_id AND a.hasta IS NULL);
GO
SET NOEXEC OFF;
GO
