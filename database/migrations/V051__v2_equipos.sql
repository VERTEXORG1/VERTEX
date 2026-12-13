SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO
-- ============================================================
-- V051__v2_equipos.sql   (F07, esquema nuevo de 66 tablas, grupo Equipos: 9 tablas en el esquema v2)
-- ESCRITA, SIN APLICAR. Ejecutar solo en VERTEX_V2:
--   sqlcmd -S localhost -E -d VERTEX_V2 -I -i V051__v2_equipos.sql
-- Requiere V049 (esquema v2 y v2.MapaLlaves) y V050 (v2.Plantas ... v2.Balizas) aplicadas.
-- NO borra ni altera nada de dbo: copia los datos de las tablas viejas a las nuevas (esquema v2).
--
-- PROPOSITO
--   Crear en v2 las 9 tablas de Equipos con llaves cortas, FK WITH CHECK, CHECK de XOR, UNIQUE filtrados de lo abierto
--   (hasta IS NULL) y CHECK desde < hasta; copiar los datos viejos; registrar cada guid viejo en v2.MapaLlaves.
--
-- MAPEO VIEJA -> NUEVA (llave nueva)
--   Equipos (190)                     -> v2.Equipos            equipo_num smallint CONSERVADO (lecturas no se reprocesan)
--   Motores (218)                     -> v2.Motores            motor_id smallint NUEVO (orden por codigo)
--   Sondas (218)                      -> v2.Sondas             sonda_id smallint NUEVO; huella_64 bigint = rom (hex 16) UNIQUE
--   TiposEquipo (2) + PerfilesEquipo(3)-> v2.TiposEquipo       tipo_equipo_num smallint NUEVO, una fila por PERFIL
--                                                              (grupo = codigo del tipo viejo); MapaLlaves guarda perfil_id
--   FuncionesMotor (3) + PerfilesEquipoFuncion (4) -> v2.FuncionesMotor  PK (tipo_equipo_num, funcion_motor_id), una fila
--                                                              por cada par perfil-funcion; funcion_motor_id conserva el codigo viejo
--   Componentes (12)                  -> v2.Componentes        componente_id smallint CONSERVADO; tipo_componente_id -> repuesto_id
--                                                              (la FK a v2.Repuestos la agrega la migracion de Mantenimiento)
--   Variables (41) + ConfiguracionVariables (10) -> v2.Variables  variable_num smallint CONSERVADO; clave/valor -> JSON en ajustes
--   AsignacionSondaCero (218)         -> v2.AsignacionesEquipo (objeto sonda)      \
--   EquipoMotorHistorial (218)        -> v2.AsignacionesEquipo (objeto motor)       |
--   AsignacionBalizaEquipo (70)       -> v2.AsignacionesEquipo (objeto baliza)      | asignacion_num int NUEVO
--   EquipoComponenteHistorial (3)     -> v2.AsignacionesEquipo (objeto componente)  |
--   EquipoRolHistorial (10)           -> v2.AsignacionesEquipo (objeto rol: sistema + rol PRINCIPAL/RESERVA) /
--   TomaInversorHistorial (314)       -> v2.MovimientosEquipo (destino inversor)   \ movimiento_num int NUEVO
--   UbicacionesActivo (59)            -> v2.MovimientosEquipo (destino ubicacion)  /
--   objeto/cual de AsignacionesEquipo son columnas calculadas persistidas sobre 5 columnas de objeto (motor_id, sonda_id,
--   baliza_id, componente_id, sistema_id) con CHECK de que exactamente una tiene valor (asi cada una lleva su FK).
--
-- LLAVES: se traducen con v2.MapaLlaves (entidad = nombre de la tabla nueva): Sistemas (linea_id), Inversores (toma_id; la toma
--   vieja pasa a ser el inversor nuevo), Equipos/Motores/Sondas/TiposEquipo/Variables (registradas aqui). Las tablas con
--   llave entera vieja (Tramos, Ubicaciones, Balizas) se traducen por llave natural: Tramos por (sistema, codigo),
--   Ubicaciones por codigo, Balizas por baliza_id + mac (se exige que V050 conserve baliza_id).
--   Registra ademas en MapaLlaves las entidades Equipos, Motores, Sondas, TiposEquipo, Componentes, Variables,
--   AsignacionesEquipo y MovimientosEquipo (tabla_vieja = origen; guid_viejo NULL y codigo = id viejo en texto cuando era entero).
--
-- NO SE MIGRA (se informa; decision de A): Equipos.area_id/descripcion/revisar_cambio_id/creado_en; EstadoCalculo.primer_registro,
--   ultimo_segmento, parametros, actualizado_en (solo ultimo, pendiente_desde, version); ConfiguracionVariables.descripcion;
--   creado_en en general; TomaInversorHistorial.inversor_id (inversor fisico) y motor_id (el motor ya esta en las asignaciones);
--   EquipoRolHistorial.origen. TomaInversorHistorial con equipo_id NULL (sin equipo no hay movimiento): ver @excluir_toma_sin_equipo.
--
-- REGLAS: FK WITH CHECK; XOR de objeto y de destino; UNIQUE filtrados (hasta IS NULL); CHECK desde < hasta; huella UNIQUE.
--   Antes de cada FK y de cada UNIQUE hay una consulta de huerfanos/duplicados/superposiciones que hace THROW con detalle.
--   Las superposiciones NO se corrigen: se listan y la migracion se detiene.
-- Triggers de inalterable en v2.Sondas, v2.AsignacionesEquipo y v2.MovimientosEquipo (no borrar; modo demo dbo.fn_vx_modo_demo()=1 deja).
-- IDEMPOTENTE: si las 9 tablas ya existen solo verifica conteos. Estado parcial = THROW.
-- No inserta en schema_migrations (lo decide A al cerrar el bloque v2).
--
-- REVERSA (en este orden):
--   DROP TABLE v2.MovimientosEquipo; DROP TABLE v2.AsignacionesEquipo; DROP TABLE v2.Variables; DROP TABLE v2.Componentes;
--   DROP TABLE v2.Sondas; DROP TABLE v2.Motores; DROP TABLE v2.Equipos; DROP TABLE v2.FuncionesMotor; DROP TABLE v2.TiposEquipo;
--   DELETE v2.MapaLlaves WHERE entidad IN (N'Equipo',N'Motor',N'Sonda',N'TipoEquipo',N'Componente',N'Variable',
--                                          N'AsignacionEquipo',N'MovimientoEquipo');
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'V051: solo se ejecuta en VERTEX_V2 (base actual: %s).', 16, 1, N'otra');
    SET NOEXEC ON;
END;
GO

CREATE TABLE #det (det nvarchar(400) NULL);
GO

-- Ayudante: si #det trae filas, THROW con cuenta y las primeras 8 (el llamador hace DELETE #det antes de llenarla).
CREATE PROCEDURE #vx051_chk @cod int, @etq nvarchar(200)
AS
BEGIN
    -- Solo variables: la base es Latin1_General_CI_AS y tempdb Modern_Spanish_CI_AS; mezclar literales y variables en un
    -- procedimiento temporal da "collation conflict" (probado 12/12).
    SET NOCOUNT ON;
    DECLARE @n int = (SELECT COUNT(*) FROM #det), @m nvarchar(max) = N'', @sep nvarchar(5) = N'; ', @pre nvarchar(10) = N'V051 ',
            @dos nvarchar(5) = N': ', @fil nvarchar(20) = N' fila(s): ', @d nvarchar(400);
    IF @n > 0
    BEGIN
        DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT TOP (8) det FROM #det ORDER BY det;
        OPEN c; FETCH NEXT FROM c INTO @d;
        WHILE @@FETCH_STATUS = 0 BEGIN SET @m = CONCAT(@m, @d, @sep); FETCH NEXT FROM c INTO @d; END;
        CLOSE c; DEALLOCATE c;
        SET @m = LEFT(CONCAT(@pre, @etq, @dos, @n, @fil, @m), 2040);
        THROW @cod, @m, 1;
    END;
END;
GO

DECLARE @excluir_toma_sin_equipo bit = 1;   -- A 12/12: se excluyen (toma vacia = sin movimiento en el modelo nuevo; no tienen motor). 0 = THROW si TomaInversorHistorial tiene filas sin equipo (decision de A); 1 = se excluyen y se informa
DECLARE @ya bit, @n_exist int, @sql nvarchar(max), @ca sysname;
DECLARE @toma_sin_eq int, @msg nvarchar(2000);

BEGIN TRY
    -- ---------- Requisitos ----------
    IF OBJECT_ID(N'v2.MapaLlaves', N'U') IS NULL OR OBJECT_ID(N'v2.Inversores', N'U') IS NULL
        THROW 51050, N'V051: falta V049/V050 (v2.MapaLlaves o v2.Inversores no existen).', 1;

    DELETE #det;
    INSERT #det
    SELECT CONCAT(x.t, N'.', x.c, N' es ', ISNULL(TYPE_NAME(c.system_type_id), N'(no existe)'), N', se esperaba ', x.e)
    FROM (VALUES (N'Sistemas', N'sistema_id', N'smallint'), (N'Tramos', N'tramo_id', N'smallint'), (N'Tramos', N'sistema_id', N'smallint'),
                 (N'Tramos', N'codigo', N'*'), (N'Ubicaciones', N'ubicacion_id', N'smallint'), (N'Ubicaciones', N'codigo', N'*'),
                 (N'Inversores', N'inversor_num', N'smallint'), (N'Balizas', N'baliza_id', N'smallint'), (N'Balizas', N'mac', N'*'))
         x(t, c, e)
    LEFT JOIN sys.columns c ON c.object_id = OBJECT_ID(N'v2.' + x.t) AND c.name = x.c
    WHERE c.column_id IS NULL OR (x.e <> N'*' AND TYPE_NAME(c.system_type_id) <> x.e);
    EXEC #vx051_chk 51051, N'tipos/columnas de V050 distintos de lo que usa V051';

    DELETE #det;
    INSERT #det
    SELECT n FROM (VALUES (N'Equipos'), (N'Motores'), (N'Sondas'), (N'TiposEquipo'), (N'PerfilesEquipo'), (N'PerfilesEquipoFuncion'),
                          (N'FuncionesMotor'), (N'Componentes'), (N'Variables'), (N'ConfiguracionVariables'), (N'EstadoCalculo'),
                          (N'AsignacionSondaCero'), (N'AsignacionBalizaEquipo'), (N'EquipoMotorHistorial'),
                          (N'EquipoComponenteHistorial'), (N'EquipoRolHistorial'), (N'TomaInversorHistorial'), (N'UbicacionesActivo'),
                          (N'Tomas'), (N'Lineas'), (N'TramosLinea'), (N'Lugares'), (N'Balizas')) t(n)
    WHERE OBJECT_ID(N'dbo.' + n, N'U') IS NULL;
    EXEC #vx051_chk 51052, N'faltan tablas viejas en dbo';

    SELECT @n_exist = COUNT(*) FROM (VALUES (N'Equipos'), (N'Motores'), (N'Sondas'), (N'TiposEquipo'), (N'FuncionesMotor'),
                                           (N'Componentes'), (N'Variables'), (N'AsignacionesEquipo'), (N'MovimientosEquipo')) t(n)
    WHERE OBJECT_ID(N'v2.' + n, N'U') IS NOT NULL;
    IF @n_exist NOT IN (0, 9)
        THROW 51053, N'V051: estado parcial (existen algunas de las 9 tablas v2 de Equipos pero no todas). Revisar a mano.', 1;
    SET @ya = CASE WHEN @n_exist = 9 THEN 1 ELSE 0 END;

    BEGIN TRAN;

    IF @ya = 0
    BEGIN
        -- ---------- Comprobaciones previas sobre los datos viejos (no se corrige nada) ----------
        DELETE #det;
        INSERT #det SELECT CONCAT(N'rol ', r.rol_hist_id, N' ', r.rol, N' principal=', r.principal_equipo_id)
        FROM dbo.EquipoRolHistorial r WHERE r.rol NOT IN (N'PRINCIPAL', N'RESERVA') OR r.principal_equipo_id IS NOT NULL;
        EXEC #vx051_chk 51054, N'EquipoRolHistorial con AUXILIAR o principal_equipo_id: no cabe en AsignacionesEquipo';

        DELETE #det;
        INSERT #det SELECT CONCAT(N'ubicacion ', u.ubicacion_id, N' tipo ', u.tipo_activo) FROM dbo.UbicacionesActivo u WHERE u.tipo_activo <> N'EQUIPO';
        EXEC #vx051_chk 51055, N'UbicacionesActivo de tipo distinto de EQUIPO (CAJA/NODO/COMPONENTE) sin destino en MovimientosEquipo';

        DELETE #det;
        INSERT #det SELECT CONCAT(N'funcion ', f.funcion_motor_id, N' ', f.codigo) FROM dbo.FuncionesMotor f
        WHERE NOT EXISTS (SELECT 1 FROM dbo.PerfilesEquipoFuncion pf WHERE pf.funcion_motor_id = f.funcion_motor_id);
        EXEC #vx051_chk 51056, N'FuncionesMotor sin ningun perfil (se perderian al absorber PerfilesEquipoFuncion)';

        DELETE #det;
        INSERT #det SELECT CONCAT(N'perfil ', p.codigo) FROM dbo.PerfilesEquipo p
        WHERE NOT EXISTS (SELECT 1 FROM dbo.TiposEquipo t WHERE t.tipo_equipo_id = p.tipo_equipo_id);
        EXEC #vx051_chk 51057, N'PerfilesEquipo sin TiposEquipo';

        DELETE #det;
        INSERT #det SELECT CONCAT(N'variable ', v.codigo, N' clave ', c.clave) FROM dbo.ConfiguracionVariables c
        JOIN dbo.Variables v ON v.variable_id = c.variable_id
        GROUP BY v.codigo, c.clave HAVING COUNT(*) > 1;
        EXEC #vx051_chk 51058, N'ConfiguracionVariables con clave repetida por variable (el JSON ajustes la pisaria)';

        -- ---------- Tablas ----------
        CREATE TABLE v2.TiposEquipo (
            tipo_equipo_num      smallint      NOT NULL CONSTRAINT PK_v2_TiposEquipo PRIMARY KEY,
            codigo               varchar(30)   NOT NULL,
            grupo                varchar(30)   NOT NULL,
            nombre               nvarchar(200) NOT NULL,
            descripcion          nvarchar(1000) NULL,
            es_movil             bit           NOT NULL,
            usa_roles            bit           NOT NULL,
            prefijo_codigo       varchar(10)   NULL,
            motores_esperados    tinyint       NOT NULL,
            sondas_esperadas     tinyint       NOT NULL,
            inversores_esperados tinyint       NOT NULL,
            activo               bit           NOT NULL
        );
        CREATE TABLE v2.FuncionesMotor (
            tipo_equipo_num  smallint      NOT NULL,
            funcion_motor_id smallint      NOT NULL,
            codigo           varchar(20)   NOT NULL,
            nombre           nvarchar(120) NOT NULL,
            activo           bit           NOT NULL,
            CONSTRAINT PK_v2_FuncionesMotor PRIMARY KEY (tipo_equipo_num, funcion_motor_id)
        );
        CREATE TABLE v2.Equipos (
            equipo_num             smallint      NOT NULL CONSTRAINT PK_v2_Equipos PRIMARY KEY,
            codigo                 varchar(30)   NOT NULL,
            nombre                 nvarchar(200) NOT NULL,
            tipo_equipo_num        smallint      NOT NULL,
            sistema_id             smallint      NULL,
            tramo_id               smallint      NULL,
            fabricante             nvarchar(200) NULL,
            modelo                 nvarchar(200) NULL,
            serie                  varchar(50)   NULL,
            anio_fabricacion       smallint      NULL,
            tiene_postdata         bit           NOT NULL,
            revisar_antes_uso      bit           NOT NULL,
            revisar_desde          datetime2(6)  NULL,
            calculo_ultimo         datetime2(7)  NULL,
            calculo_pendiente_desde datetime2(7) NULL,
            calculo_version        int           NULL,
            activo                 bit           NOT NULL
        );
        CREATE TABLE v2.Motores (
            motor_id               smallint      NOT NULL CONSTRAINT PK_v2_Motores PRIMARY KEY,
            codigo                 varchar(30)   NOT NULL,
            nombre                 nvarchar(200) NOT NULL,
            descripcion            nvarchar(600) NULL,
            funcion_motor_id       smallint      NOT NULL,
            fabricante             nvarchar(200) NULL,
            marca                  nvarchar(80)  NULL,
            modelo                 nvarchar(200) NULL,
            potencia_kw            decimal(8,3)  NULL,
            rpm_nominal            decimal(8,2)  NULL,
            corriente_nominal_a    decimal(6,2)  NULL,
            corriente_nominal_alt_a decimal(6,2) NULL,
            voltaje_nominal_v      smallint      NULL,
            voltaje_trabajo_v      smallint      NULL,
            frecuencia_nominal_hz  decimal(4,1)  NULL,
            polos                  tinyint       NULL,
            factor_potencia        decimal(3,2)  NULL,
            eficiencia_pct         decimal(4,1)  NULL,
            factor_servicio        decimal(3,2)  NULL,
            tiene_reductor         bit           NOT NULL,
            placa_verificada       bit           NOT NULL,
            conexion               varchar(4)    NULL,
            regimen_alterno_json   nvarchar(1200) NULL,
            clase_eficiencia       varchar(4)    NULL,
            montaje                varchar(12)   NULL,
            ip                     varchar(4)    NULL,
            clase_aislamiento      char(1)       NULL,
            servicio               varchar(8)    NULL,
            rodamiento_de          varchar(20)   NULL,
            rodamiento_nde         varchar(20)   NULL,
            peso_kg                decimal(5,1)  NULL,
            fabricado              varchar(7)    NULL,
            activo                 bit           NOT NULL
        );
        CREATE TABLE v2.Sondas (
            sonda_id     smallint      NOT NULL CONSTRAINT PK_v2_Sondas PRIMARY KEY,
            huella_64    bigint        NOT NULL,
            alias        nvarchar(200) NULL,
            estado       varchar(10)   NOT NULL,
            alta_en      datetime2(7)  NOT NULL,
            alta_por     uniqueidentifier NULL,
            baja_en      datetime2(7)  NULL,
            baja_motivo  nvarchar(600) NULL,
            baja_por     uniqueidentifier NULL
        );
        CREATE TABLE v2.Componentes (
            componente_id smallint     NOT NULL CONSTRAINT PK_v2_Componentes PRIMARY KEY,
            repuesto_id   smallint     NOT NULL,
            serie         varchar(50)  NULL,
            descripcion   nvarchar(400) NULL,
            estado        varchar(6)   NOT NULL
        );
        CREATE TABLE v2.Variables (
            variable_num    smallint      NOT NULL CONSTRAINT PK_v2_Variables PRIMARY KEY,
            codigo          varchar(50)   NOT NULL,
            nombre          nvarchar(200) NOT NULL,
            descripcion     nvarchar(600) NULL,
            unidad          varchar(20)   NOT NULL,
            tipo_dato       varchar(20)   NOT NULL,
            escala          decimal(9,6)  NOT NULL,
            columna_lectura sysname       NULL,
            fuente          varchar(10)   NOT NULL,
            alcance         varchar(6)    NOT NULL,
            es_acumulador   bit           NOT NULL,
            es_estimada     bit           NOT NULL,
            es_diagnostico  bit           NOT NULL,
            ajustes         nvarchar(max) NULL,
            estado          varchar(30)   NOT NULL
        );
        CREATE TABLE v2.AsignacionesEquipo (
            asignacion_num   int           NOT NULL CONSTRAINT PK_v2_AsignacionesEquipo PRIMARY KEY,
            equipo_num       smallint      NOT NULL,
            motor_id         smallint      NULL,
            sonda_id         smallint      NULL,
            baliza_id        smallint           NULL,
            componente_id    smallint      NULL,
            sistema_id       smallint      NULL,
            objeto           AS CAST(CASE WHEN motor_id IS NOT NULL THEN 'motor' WHEN sonda_id IS NOT NULL THEN 'sonda'
                                          WHEN baliza_id IS NOT NULL THEN 'baliza' WHEN componente_id IS NOT NULL THEN 'componente'
                                          ELSE 'rol' END AS varchar(10)) PERSISTED,
            cual             AS CAST(COALESCE(motor_id, sonda_id, baliza_id, componente_id, sistema_id) AS int) PERSISTED,
            funcion_motor_id smallint      NULL,
            rol              varchar(9)    NULL,
            desde            datetime2(7)  NOT NULL,
            hasta            datetime2(7)  NULL,
            motivo           nvarchar(600) NULL,
            quien            uniqueidentifier NULL,
            intervencion     uniqueidentifier NULL
        );
        CREATE TABLE v2.MovimientosEquipo (
            movimiento_num int           NOT NULL CONSTRAINT PK_v2_MovimientosEquipo PRIMARY KEY,
            equipo_num     smallint      NOT NULL,
            inversor_num   smallint      NULL,
            ubicacion_id   smallint      NULL,
            rol            varchar(9)    NULL,
            desde          datetime2(7)  NOT NULL,
            hasta          datetime2(7)  NULL,
            fuente         varchar(10)   NOT NULL,
            confianza      tinyint       NOT NULL,
            quien          uniqueidentifier NULL,
            nota           nvarchar(600) NULL
        );

        -- ---------- Datos: TiposEquipo (una fila por perfil) y FuncionesMotor ----------
        INSERT v2.TiposEquipo (tipo_equipo_num, codigo, grupo, nombre, descripcion, es_movil, usa_roles, prefijo_codigo,
                               motores_esperados, sondas_esperadas, inversores_esperados, activo)
        SELECT ROW_NUMBER() OVER (ORDER BY p.codigo), p.codigo, t.codigo, p.nombre, ISNULL(p.descripcion, t.descripcion),
               t.es_movil, t.usa_roles, t.prefijo_codigo, p.motores_esperados, p.sondas_esperadas, p.tomas_esperadas,
               CASE WHEN p.activo = 1 AND t.activo = 1 THEN 1 ELSE 0 END
        FROM dbo.PerfilesEquipo p JOIN dbo.TiposEquipo t ON t.tipo_equipo_id = p.tipo_equipo_id;

        INSERT v2.MapaLlaves (entidad, guid_viejo, num_nuevo, tabla_vieja, codigo)
        SELECT N'TipoEquipo', p.perfil_id, n.tipo_equipo_num, N'PerfilesEquipo', p.codigo
        FROM dbo.PerfilesEquipo p JOIN v2.TiposEquipo n ON n.codigo = p.codigo;

        INSERT v2.FuncionesMotor (tipo_equipo_num, funcion_motor_id, codigo, nombre, activo)
        SELECT n.tipo_equipo_num, f.funcion_motor_id, f.codigo, f.nombre, f.activo
        FROM dbo.PerfilesEquipoFuncion pf
        JOIN dbo.PerfilesEquipo p ON p.perfil_id = pf.perfil_id
        JOIN v2.TiposEquipo n ON n.codigo = p.codigo
        JOIN dbo.FuncionesMotor f ON f.funcion_motor_id = pf.funcion_motor_id;

        -- ---------- Datos: Motores, Sondas, Componentes, Variables ----------
        INSERT v2.Motores (motor_id, codigo, nombre, descripcion, funcion_motor_id, fabricante, marca, modelo, potencia_kw, rpm_nominal,
            corriente_nominal_a, corriente_nominal_alt_a, voltaje_nominal_v, voltaje_trabajo_v, frecuencia_nominal_hz, polos,
            factor_potencia, eficiencia_pct, factor_servicio, tiene_reductor, placa_verificada, conexion, regimen_alterno_json,
            clase_eficiencia, montaje, ip, clase_aislamiento, servicio, rodamiento_de, rodamiento_nde, peso_kg, fabricado, activo)
        SELECT ROW_NUMBER() OVER (ORDER BY m.codigo), m.codigo, m.nombre, m.descripcion, m.funcion_motor_id, m.fabricante, m.marca, m.modelo,
            m.potencia_kw, m.rpm_nominal, m.corriente_nominal_a, m.corriente_nominal_alt_a, m.voltaje_nominal_v, m.voltaje_trabajo_v,
            m.frecuencia_nominal_hz, m.polos, m.factor_potencia, m.eficiencia_pct, m.factor_servicio, m.tiene_reductor, m.placa_verificada,
            m.conexion, m.regimen_alterno_json, m.clase_eficiencia, m.montaje, m.ip, m.clase_aislamiento, m.servicio, m.rodamiento_de,
            m.rodamiento_nde, m.peso_kg, m.fabricado, m.activo
        FROM dbo.Motores m;

        INSERT v2.MapaLlaves (entidad, guid_viejo, num_nuevo, tabla_vieja, codigo)
        SELECT N'Motor', m.motor_id, n.motor_id, N'Motores', m.codigo FROM dbo.Motores m JOIN v2.Motores n ON n.codigo = m.codigo;

        INSERT v2.Sondas (sonda_id, huella_64, alias, estado, alta_en, alta_por, baja_en, baja_motivo, baja_por)
        SELECT ROW_NUMBER() OVER (ORDER BY s.creada_en, s.rom), CAST(CONVERT(binary(8), s.rom, 2) AS bigint), s.alias, s.estado,
               s.creada_en, s.creada_por, s.baja_en, s.baja_motivo, s.baja_por
        FROM dbo.Sondas s;

        INSERT v2.MapaLlaves (entidad, guid_viejo, num_nuevo, tabla_vieja, codigo)
        SELECT N'Sonda', s.sonda_id, n.sonda_id, N'Sondas', s.rom
        FROM dbo.Sondas s JOIN v2.Sondas n ON n.huella_64 = CAST(CONVERT(binary(8), s.rom, 2) AS bigint);

        INSERT v2.Componentes (componente_id, repuesto_id, serie, descripcion, estado)
        SELECT c.componente_id, c.tipo_componente_id, c.serie, c.descripcion, c.estado FROM dbo.Componentes c;

        INSERT v2.MapaLlaves (entidad, guid_viejo, num_nuevo, tabla_vieja, codigo)
        SELECT N'Componente', NULL, c.componente_id, N'Componentes', CONVERT(nvarchar(60), c.componente_id) FROM dbo.Componentes c;

        INSERT v2.Variables (variable_num, codigo, nombre, descripcion, unidad, tipo_dato, escala, columna_lectura, fuente, alcance,
                             es_acumulador, es_estimada, es_diagnostico, ajustes, estado)
        SELECT v.variable_num, v.codigo, v.nombre, v.descripcion, v.unidad, v.tipo_dato, v.escala, v.columna_lectura, v.fuente, v.alcance,
               v.es_acumulador, v.es_estimada, v.es_diagnostico,
               (SELECT N'{' + STRING_AGG(CONCAT(N'"', STRING_ESCAPE(c.clave, N'json'), N'":',
                           CASE WHEN c.valor IS NULL THEN N'null' ELSE CONCAT(N'"', STRING_ESCAPE(c.valor, N'json'), N'"') END), N',') + N'}'
                FROM dbo.ConfiguracionVariables c WHERE c.variable_id = v.variable_id),
               v.estado
        FROM dbo.Variables v;

        INSERT v2.MapaLlaves (entidad, guid_viejo, num_nuevo, tabla_vieja, codigo)
        SELECT N'Variable', v.variable_id, v.variable_num, N'Variables', v.codigo FROM dbo.Variables v;

        -- ---------- Datos: Equipos (equipo_num conservado) ----------
        INSERT v2.MapaLlaves (entidad, guid_viejo, num_nuevo, tabla_vieja, codigo)
        SELECT N'Equipo', e.equipo_id, e.equipo_num, N'Equipos', e.codigo FROM dbo.Equipos e;

        -- Tramos viejos (llave entera) -> tramo_id nuevo por (sistema, codigo)
        SELECT t.tramo_id AS tramo_viejo, n.tramo_id AS tramo_nuevo, ml.num_nuevo AS sistema_nuevo, COUNT(*) OVER (PARTITION BY t.tramo_id) AS veces
        INTO #mTramo
        FROM dbo.TramosLinea t
        JOIN v2.MapaLlaves ml ON ml.entidad = N'Sistema' AND ml.guid_viejo = t.linea_id
        JOIN v2.Tramos n ON n.sistema_id = ml.num_nuevo AND n.codigo = t.codigo;

        DELETE #det;
        INSERT #det SELECT CONCAT(e.codigo, N': ', CASE WHEN e.perfil_id IS NULL THEN N'' ELSE N'' END,
                                  CASE WHEN pm.num_nuevo IS NULL THEN N'perfil sin TiposEquipo v2 ' ELSE N'' END,
                                  CASE WHEN e.linea_id IS NOT NULL AND sm.num_nuevo IS NULL THEN N'linea sin v2.Sistemas en MapaLlaves ' ELSE N'' END,
                                  CASE WHEN e.tramo_id IS NOT NULL AND mt.tramo_nuevo IS NULL THEN N'tramo sin v2.Tramos (sistema,codigo) ' ELSE N'' END,
                                  CASE WHEN mt.veces > 1 THEN N'tramo ambiguo ' ELSE N'' END,
                                  CASE WHEN mt.tramo_nuevo IS NOT NULL AND mt.sistema_nuevo <> ISNULL(sm.num_nuevo, -1) THEN N'tramo de otro sistema ' ELSE N'' END)
        FROM dbo.Equipos e
        LEFT JOIN v2.MapaLlaves pm ON pm.entidad = N'TipoEquipo' AND pm.guid_viejo = e.perfil_id
        LEFT JOIN v2.MapaLlaves sm ON sm.entidad = N'Sistema' AND sm.guid_viejo = e.linea_id
        LEFT JOIN (SELECT DISTINCT tramo_viejo, tramo_nuevo, sistema_nuevo, veces FROM #mTramo) mt ON mt.tramo_viejo = e.tramo_id
        WHERE pm.num_nuevo IS NULL OR (e.linea_id IS NOT NULL AND sm.num_nuevo IS NULL) OR (e.tramo_id IS NOT NULL AND mt.tramo_nuevo IS NULL)
              OR mt.veces > 1 OR (mt.tramo_nuevo IS NOT NULL AND mt.sistema_nuevo <> ISNULL(sm.num_nuevo, -1));
        EXEC #vx051_chk 51060, N'Equipos con llaves de planta sin traducir (V050/MapaLlaves)';

        SELECT TOP 1 @ca = name FROM sys.columns WHERE object_id = OBJECT_ID(N'dbo.Equipos') AND name LIKE N'a_o[_]fabricacion';
        IF @ca IS NULL THROW 51061, N'V051: no se encontro la columna de anio de fabricacion en dbo.Equipos.', 1;
        SET @sql = N'INSERT v2.Equipos (equipo_num, codigo, nombre, tipo_equipo_num, sistema_id, tramo_id, fabricante, modelo, serie,
                anio_fabricacion, tiene_postdata, revisar_antes_uso, revisar_desde, calculo_ultimo, calculo_pendiente_desde, calculo_version, activo)
            SELECT e.equipo_num, e.codigo, e.nombre, pm.num_nuevo, sm.num_nuevo, mt.tramo_nuevo, e.fabricante, e.modelo, e.num_serie,
                e.' + QUOTENAME(@ca) + N', e.tiene_postdata, e.revisar_antes_uso, e.revisar_desde, ec.ultimo_registro, ec.pendiente_desde, ec.version, e.activo
            FROM dbo.Equipos e
            JOIN v2.MapaLlaves pm ON pm.entidad = N''TipoEquipo'' AND pm.guid_viejo = e.perfil_id
            LEFT JOIN v2.MapaLlaves sm ON sm.entidad = N''Sistema'' AND sm.guid_viejo = e.linea_id
            LEFT JOIN (SELECT DISTINCT tramo_viejo, tramo_nuevo FROM #mTramo) mt ON mt.tramo_viejo = e.tramo_id
            LEFT JOIN dbo.EstadoCalculo ec ON ec.equipo_id = e.equipo_id';
        EXEC sp_executesql @sql;

        -- ---------- Traducciones auxiliares ----------
        SELECT l.lugar_id AS lugar_viejo, u.ubicacion_id AS ubicacion_nueva, COUNT(*) OVER (PARTITION BY l.lugar_id) AS veces
        INTO #mUbic FROM dbo.Lugares l JOIN v2.Ubicaciones u ON u.codigo = l.codigo;

        -- ---------- Staging de asignaciones ----------
        CREATE TABLE #asig (tabla_vieja sysname NOT NULL, guid_viejo uniqueidentifier NULL, id_txt nvarchar(60) NOT NULL,
            equipo_num smallint NULL, motor_id smallint NULL, sonda_id smallint NULL, baliza_id smallint NULL, componente_id smallint NULL,
            sistema_id smallint NULL, funcion_motor_id smallint NULL, rol varchar(9) NULL, desde datetime2(7) NOT NULL,
            hasta datetime2(7) NULL, motivo nvarchar(600) NULL, quien uniqueidentifier NULL, intervencion uniqueidentifier NULL,
            falta nvarchar(100) NOT NULL DEFAULT N'');

        INSERT #asig (tabla_vieja, guid_viejo, id_txt, equipo_num, sonda_id, funcion_motor_id, desde, hasta, motivo, quien, falta)
        SELECT N'AsignacionSondaCero', a.asignacion_id, CONVERT(nvarchar(60), a.asignacion_id), me.num_nuevo, ms.num_nuevo, a.funcion_motor_id,
               a.desde, a.hasta, a.motivo, a.usuario_id,
               CONCAT(CASE WHEN me.num_nuevo IS NULL THEN N'equipo ' END, CASE WHEN ms.num_nuevo IS NULL THEN N'sonda ' END)
        FROM dbo.AsignacionSondaCero a
        LEFT JOIN v2.MapaLlaves me ON me.entidad = N'Equipo' AND me.guid_viejo = a.equipo_id
        LEFT JOIN v2.MapaLlaves ms ON ms.entidad = N'Sonda' AND ms.guid_viejo = a.sonda_id;

        INSERT #asig (tabla_vieja, guid_viejo, id_txt, equipo_num, motor_id, funcion_motor_id, desde, hasta, motivo, quien, falta)
        SELECT N'EquipoMotorHistorial', h.historial_id, CONVERT(nvarchar(60), h.historial_id), me.num_nuevo, mm.num_nuevo, h.funcion_motor_id,
               h.fecha_inicio, h.fecha_fin, h.motivo, h.registrado_por,
               CONCAT(CASE WHEN me.num_nuevo IS NULL THEN N'equipo ' END, CASE WHEN mm.num_nuevo IS NULL THEN N'motor ' END)
        FROM dbo.EquipoMotorHistorial h
        LEFT JOIN v2.MapaLlaves me ON me.entidad = N'Equipo' AND me.guid_viejo = h.equipo_id
        LEFT JOIN v2.MapaLlaves mm ON mm.entidad = N'Motor' AND mm.guid_viejo = h.motor_id;

        INSERT #asig (tabla_vieja, guid_viejo, id_txt, equipo_num, baliza_id, desde, hasta, falta)
        SELECT N'AsignacionBalizaEquipo', NULL, CONVERT(nvarchar(60), b.asig_id), me.num_nuevo, vb.baliza_id, b.desde, b.hasta,
               CONCAT(CASE WHEN me.num_nuevo IS NULL THEN N'equipo ' END, CASE WHEN vb.baliza_id IS NULL THEN N'baliza(id+mac) ' END)
        FROM dbo.AsignacionBalizaEquipo b
        JOIN dbo.Balizas ob ON ob.baliza_id = b.baliza_id
        LEFT JOIN v2.Balizas vb ON vb.baliza_id = b.baliza_id AND vb.mac = ob.mac
        LEFT JOIN v2.MapaLlaves me ON me.entidad = N'Equipo' AND me.guid_viejo = b.equipo_id;

        INSERT #asig (tabla_vieja, guid_viejo, id_txt, equipo_num, componente_id, desde, hasta, motivo, intervencion, falta)
        SELECT N'EquipoComponenteHistorial', NULL, CONVERT(nvarchar(60), h.hist_id), me.num_nuevo, c.componente_id, h.desde, h.hasta,
               h.motivo, h.intervencion_id,
               CONCAT(CASE WHEN me.num_nuevo IS NULL THEN N'equipo ' END, CASE WHEN c.componente_id IS NULL THEN N'componente ' END)
        FROM dbo.EquipoComponenteHistorial h
        LEFT JOIN v2.Componentes c ON c.componente_id = h.componente_id
        LEFT JOIN v2.MapaLlaves me ON me.entidad = N'Equipo' AND me.guid_viejo = h.equipo_id;

        INSERT #asig (tabla_vieja, guid_viejo, id_txt, equipo_num, sistema_id, rol, desde, hasta, motivo, quien, falta)
        SELECT N'EquipoRolHistorial', NULL, CONVERT(nvarchar(60), r.rol_hist_id), me.num_nuevo, ms.num_nuevo, r.rol, r.desde, r.hasta,
               r.motivo, r.usuario_id,
               CONCAT(CASE WHEN me.num_nuevo IS NULL THEN N'equipo ' END, CASE WHEN ms.num_nuevo IS NULL THEN N'sistema(linea) ' END)
        FROM dbo.EquipoRolHistorial r
        LEFT JOIN v2.MapaLlaves me ON me.entidad = N'Equipo' AND me.guid_viejo = r.equipo_id
        LEFT JOIN v2.MapaLlaves ms ON ms.entidad = N'Sistema' AND ms.guid_viejo = r.linea_id;

        DELETE #det;
        INSERT #det SELECT CONCAT(tabla_vieja, N' ', id_txt, N': sin ', falta) FROM #asig WHERE falta <> N'';
        EXEC #vx051_chk 51062, N'historiales de asignacion con llaves sin traducir (huerfanos antes de la FK)';

        -- ---------- Staging de movimientos ----------
        CREATE TABLE #mov (tabla_vieja sysname NOT NULL, guid_viejo uniqueidentifier NULL, id_txt nvarchar(60) NOT NULL,
            equipo_num smallint NULL, inversor_num smallint NULL, ubicacion_id smallint NULL, desde datetime2(7) NOT NULL,
            hasta datetime2(7) NULL, fuente varchar(10) NOT NULL, confianza tinyint NOT NULL, quien uniqueidentifier NULL,
            nota nvarchar(600) NULL, falta nvarchar(100) NOT NULL DEFAULT N'');

        SELECT @toma_sin_eq = COUNT(*) FROM dbo.TomaInversorHistorial WHERE equipo_id IS NULL;
        IF @toma_sin_eq > 0 AND @excluir_toma_sin_equipo = 0
        BEGIN
            DELETE #det;
            INSERT #det SELECT CONCAT(N'historial ', h.historial_id, N' desde ', CONVERT(varchar(19), h.desde, 120), N' hasta ',
                                     ISNULL(CONVERT(varchar(19), h.hasta, 120), N'NULL'))
            FROM dbo.TomaInversorHistorial h WHERE h.equipo_id IS NULL;
            EXEC #vx051_chk 51063, N'TomaInversorHistorial con equipo_id NULL (inversor sin equipo): no cabe en MovimientosEquipo; A decide y pone @excluir_toma_sin_equipo = 1 para excluirlas';
        END;

        INSERT #mov (tabla_vieja, guid_viejo, id_txt, equipo_num, inversor_num, desde, hasta, fuente, confianza, quien, nota, falta)
        SELECT N'TomaInversorHistorial', h.historial_id, CONVERT(nvarchar(60), h.historial_id), me.num_nuevo, mi.num_nuevo, h.desde, h.hasta,
               N'TOMA', 100, h.usuario_id, h.motivo,
               CONCAT(CASE WHEN me.num_nuevo IS NULL THEN N'equipo ' END, CASE WHEN mi.num_nuevo IS NULL THEN N'inversor(toma) ' END)
        FROM dbo.TomaInversorHistorial h
        LEFT JOIN v2.MapaLlaves me ON me.entidad = N'Equipo' AND me.guid_viejo = h.equipo_id
        LEFT JOIN v2.MapaLlaves mi ON mi.entidad = N'Toma' AND mi.guid_viejo = h.toma_id
        WHERE h.equipo_id IS NOT NULL;

        INSERT #mov (tabla_vieja, guid_viejo, id_txt, equipo_num, ubicacion_id, desde, hasta, fuente, confianza, quien, nota, falta)
        SELECT N'UbicacionesActivo', NULL, CONVERT(nvarchar(60), u.ubicacion_id), me.num_nuevo,
               CASE WHEN mu.veces = 1 THEN mu.ubicacion_nueva END, u.desde, u.hasta, u.fuente, u.confianza_pct, u.registrado_por, u.nota,
               CONCAT(CASE WHEN me.num_nuevo IS NULL THEN N'equipo ' END,
                      CASE WHEN mu.ubicacion_nueva IS NULL THEN N'ubicacion(codigo) ' WHEN mu.veces > 1 THEN N'ubicacion ambigua ' END)
        FROM dbo.UbicacionesActivo u
        LEFT JOIN dbo.Equipos oe ON CONVERT(varchar(36), oe.equipo_id) = u.activo_id
        LEFT JOIN v2.MapaLlaves me ON me.entidad = N'Equipo' AND me.guid_viejo = oe.equipo_id
        LEFT JOIN (SELECT DISTINCT lugar_viejo, ubicacion_nueva, veces FROM #mUbic) mu ON mu.lugar_viejo = u.lugar_id;

        DELETE #det;
        INSERT #det SELECT CONCAT(tabla_vieja, N' ', id_txt, N': sin ', falta) FROM #mov WHERE falta <> N'';
        EXEC #vx051_chk 51064, N'historiales de movimiento con llaves sin traducir (huerfanos antes de la FK)';

        -- ---------- Carga de AsignacionesEquipo y MovimientosEquipo ----------
        SELECT ROW_NUMBER() OVER (ORDER BY desde, tabla_vieja, id_txt) AS n, * INTO #asigN FROM #asig;
        INSERT v2.AsignacionesEquipo (asignacion_num, equipo_num, motor_id, sonda_id, baliza_id, componente_id, sistema_id,
                                      funcion_motor_id, rol, desde, hasta, motivo, quien, intervencion)
        SELECT n, equipo_num, motor_id, sonda_id, baliza_id, componente_id, sistema_id, funcion_motor_id, rol, desde, hasta, motivo, quien, intervencion
        FROM #asigN;
        INSERT v2.MapaLlaves (entidad, guid_viejo, num_nuevo, tabla_vieja, codigo)
        SELECT N'AsignacionEquipo', guid_viejo, n, tabla_vieja, CASE WHEN guid_viejo IS NULL THEN id_txt END FROM #asigN;

        SELECT ROW_NUMBER() OVER (ORDER BY desde, tabla_vieja, id_txt) AS n, * INTO #movN FROM #mov;
        INSERT v2.MovimientosEquipo (movimiento_num, equipo_num, inversor_num, ubicacion_id, rol, desde, hasta, fuente, confianza, quien, nota)
        SELECT n, equipo_num, inversor_num, ubicacion_id, NULL, desde, hasta, fuente, confianza, quien, nota FROM #movN;
        INSERT v2.MapaLlaves (entidad, guid_viejo, num_nuevo, tabla_vieja, codigo)
        SELECT N'MovimientoEquipo', guid_viejo, n, tabla_vieja, CASE WHEN guid_viejo IS NULL THEN id_txt END FROM #movN;

        -- ================= RESTRICCIONES (cada una precedida de su consulta de duplicados/huerfanos) =================
        -- TiposEquipo
        DELETE #det; INSERT #det SELECT CONCAT(N'codigo ', codigo) FROM v2.TiposEquipo GROUP BY codigo HAVING COUNT(*) > 1;
        EXEC #vx051_chk 51070, N'duplicados en TiposEquipo.codigo';
        ALTER TABLE v2.TiposEquipo ADD CONSTRAINT UQ_v2_TiposEquipo_codigo UNIQUE (codigo);

        -- FuncionesMotor
        DELETE #det; INSERT #det SELECT CONCAT(N'tipo ', f.tipo_equipo_num, N' funcion ', f.funcion_motor_id) FROM v2.FuncionesMotor f
        WHERE NOT EXISTS (SELECT 1 FROM v2.TiposEquipo t WHERE t.tipo_equipo_num = f.tipo_equipo_num);
        EXEC #vx051_chk 51071, N'huerfanos FuncionesMotor.tipo_equipo_num';
        ALTER TABLE v2.FuncionesMotor WITH CHECK ADD CONSTRAINT FK_v2_FuncMotor_tipo FOREIGN KEY (tipo_equipo_num) REFERENCES v2.TiposEquipo (tipo_equipo_num);
        DELETE #det; INSERT #det SELECT CONCAT(N'tipo ', tipo_equipo_num, N' codigo ', codigo) FROM v2.FuncionesMotor GROUP BY tipo_equipo_num, codigo HAVING COUNT(*) > 1;
        EXEC #vx051_chk 51072, N'duplicados en FuncionesMotor (tipo, codigo)';
        ALTER TABLE v2.FuncionesMotor ADD CONSTRAINT UQ_v2_FuncMotor_codigo UNIQUE (tipo_equipo_num, codigo);

        -- Equipos
        DELETE #det; INSERT #det SELECT CONCAT(N'codigo ', codigo) FROM v2.Equipos GROUP BY codigo HAVING COUNT(*) > 1;
        EXEC #vx051_chk 51073, N'duplicados en Equipos.codigo';
        ALTER TABLE v2.Equipos ADD CONSTRAINT UQ_v2_Equipos_codigo UNIQUE (codigo);
        DELETE #det; INSERT #det SELECT CONCAT(e.codigo, N' tipo ', e.tipo_equipo_num) FROM v2.Equipos e
        WHERE NOT EXISTS (SELECT 1 FROM v2.TiposEquipo t WHERE t.tipo_equipo_num = e.tipo_equipo_num);
        EXEC #vx051_chk 51074, N'huerfanos Equipos.tipo_equipo_num';
        ALTER TABLE v2.Equipos WITH CHECK ADD CONSTRAINT FK_v2_Equipos_tipo FOREIGN KEY (tipo_equipo_num) REFERENCES v2.TiposEquipo (tipo_equipo_num);
        DELETE #det; INSERT #det SELECT CONCAT(e.codigo, N' sistema ', e.sistema_id) FROM v2.Equipos e
        WHERE e.sistema_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Sistemas s WHERE s.sistema_id = e.sistema_id);
        EXEC #vx051_chk 51075, N'huerfanos Equipos.sistema_id';
        ALTER TABLE v2.Equipos WITH CHECK ADD CONSTRAINT FK_v2_Equipos_sistema FOREIGN KEY (sistema_id) REFERENCES v2.Sistemas (sistema_id);
        DELETE #det; INSERT #det SELECT CONCAT(e.codigo, N' tramo ', e.tramo_id) FROM v2.Equipos e
        WHERE e.tramo_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Tramos t WHERE t.tramo_id = e.tramo_id);
        EXEC #vx051_chk 51076, N'huerfanos Equipos.tramo_id';
        ALTER TABLE v2.Equipos WITH CHECK ADD CONSTRAINT FK_v2_Equipos_tramo FOREIGN KEY (tramo_id) REFERENCES v2.Tramos (tramo_id);

        -- Motores
        DELETE #det; INSERT #det SELECT CONCAT(N'codigo ', codigo) FROM v2.Motores GROUP BY codigo HAVING COUNT(*) > 1;
        EXEC #vx051_chk 51077, N'duplicados en Motores.codigo';
        ALTER TABLE v2.Motores ADD CONSTRAINT UQ_v2_Motores_codigo UNIQUE (codigo);
        DELETE #det; INSERT #det SELECT CONCAT(m.codigo, N' funcion ', m.funcion_motor_id) FROM v2.Motores m
        WHERE NOT EXISTS (SELECT 1 FROM v2.FuncionesMotor f WHERE f.funcion_motor_id = m.funcion_motor_id);
        EXEC #vx051_chk 51078, N'Motores.funcion_motor_id sin ninguna funcion en FuncionesMotor (sin FK: la clave de FuncionesMotor es compuesta)';
        ALTER TABLE v2.Motores WITH CHECK ADD CONSTRAINT CK_v2_Motores_conexion CHECK (conexion IS NULL OR conexion IN ('D_Y', 'D', 'Y'));
        ALTER TABLE v2.Motores WITH CHECK ADD CONSTRAINT CK_v2_Motores_placa CHECK (placa_verificada = 0 OR corriente_nominal_a IS NOT NULL);

        -- Sondas
        DELETE #det; INSERT #det SELECT CONCAT(N'huella ', CONVERT(varchar(20), huella_64)) FROM v2.Sondas GROUP BY huella_64 HAVING COUNT(*) > 1;
        EXEC #vx051_chk 51079, N'duplicados en Sondas.huella_64';
        ALTER TABLE v2.Sondas ADD CONSTRAINT UQ_v2_Sondas_huella UNIQUE (huella_64);
        ALTER TABLE v2.Sondas WITH CHECK ADD CONSTRAINT CK_v2_Sondas_estado CHECK (estado IN ('activa', 'baja'));
        ALTER TABLE v2.Sondas WITH CHECK ADD CONSTRAINT CK_v2_Sondas_baja
            CHECK ((estado = 'baja' AND baja_en IS NOT NULL) OR (estado = 'activa' AND baja_en IS NULL));

        -- Componentes y Variables
        ALTER TABLE v2.Componentes WITH CHECK ADD CONSTRAINT CK_v2_Componentes_estado CHECK (estado IN ('ACTIVO', 'BAJA'));
        DELETE #det; INSERT #det SELECT CONCAT(N'codigo ', codigo) FROM v2.Variables GROUP BY codigo HAVING COUNT(*) > 1;
        EXEC #vx051_chk 51080, N'duplicados en Variables.codigo';
        ALTER TABLE v2.Variables ADD CONSTRAINT UQ_v2_Variables_codigo UNIQUE (codigo);
        ALTER TABLE v2.Variables WITH CHECK ADD CONSTRAINT CK_v2_Variables_tipo CHECK (tipo_dato IN ('TEXT', 'BIT', 'INTEGER', 'DECIMAL'));
        ALTER TABLE v2.Variables WITH CHECK ADD CONSTRAINT CK_v2_Variables_estado CHECK (estado IN ('DEFINIDA', 'HABILITADA', 'DESHABILITADA'));
        ALTER TABLE v2.Variables WITH CHECK ADD CONSTRAINT CK_v2_Variables_fuente CHECK (fuente IN ('INVERSOR', 'SONDA', 'NODO', 'MANUAL', 'CALCULADO'));
        ALTER TABLE v2.Variables WITH CHECK ADD CONSTRAINT CK_v2_Variables_alcance CHECK (alcance IN ('TOMA', 'MOTOR', 'EQUIPO', 'NODO', 'LINEA'));
        ALTER TABLE v2.Variables WITH CHECK ADD CONSTRAINT CK_v2_Variables_ajustes CHECK (ajustes IS NULL OR ISJSON(ajustes) = 1);

        -- AsignacionesEquipo: CHECK de forma
        DELETE #det; INSERT #det SELECT CONCAT(N'asignacion ', asignacion_num, N' objetos=', (CASE WHEN motor_id IS NULL THEN 0 ELSE 1 END + CASE WHEN sonda_id IS NULL THEN 0 ELSE 1 END
            + CASE WHEN baliza_id IS NULL THEN 0 ELSE 1 END + CASE WHEN componente_id IS NULL THEN 0 ELSE 1 END + CASE WHEN sistema_id IS NULL THEN 0 ELSE 1 END))
        FROM v2.AsignacionesEquipo
        WHERE (CASE WHEN motor_id IS NULL THEN 0 ELSE 1 END + CASE WHEN sonda_id IS NULL THEN 0 ELSE 1 END + CASE WHEN baliza_id IS NULL THEN 0 ELSE 1 END
            + CASE WHEN componente_id IS NULL THEN 0 ELSE 1 END + CASE WHEN sistema_id IS NULL THEN 0 ELSE 1 END) <> 1;
        EXEC #vx051_chk 51081, N'AsignacionesEquipo sin exactamente un objeto (XOR)';
        ALTER TABLE v2.AsignacionesEquipo WITH CHECK ADD CONSTRAINT CK_v2_Asig_objeto_xor CHECK
            ((CASE WHEN motor_id IS NULL THEN 0 ELSE 1 END + CASE WHEN sonda_id IS NULL THEN 0 ELSE 1 END + CASE WHEN baliza_id IS NULL THEN 0 ELSE 1 END
            + CASE WHEN componente_id IS NULL THEN 0 ELSE 1 END + CASE WHEN sistema_id IS NULL THEN 0 ELSE 1 END) = 1);
        ALTER TABLE v2.AsignacionesEquipo WITH CHECK ADD CONSTRAINT CK_v2_Asig_funcion CHECK
            ((CASE WHEN motor_id IS NOT NULL OR sonda_id IS NOT NULL THEN 1 ELSE 0 END) = (CASE WHEN funcion_motor_id IS NOT NULL THEN 1 ELSE 0 END));
        ALTER TABLE v2.AsignacionesEquipo WITH CHECK ADD CONSTRAINT CK_v2_Asig_rol CHECK
            ((sistema_id IS NOT NULL AND rol IN ('PRINCIPAL', 'RESERVA')) OR (sistema_id IS NULL AND rol IS NULL));

        DELETE #det; INSERT #det SELECT CONCAT(N'asignacion ', asignacion_num, N' equipo ', equipo_num, N' desde ', CONVERT(varchar(19), desde, 120), N' hasta ', CONVERT(varchar(19), hasta, 120))
        FROM v2.AsignacionesEquipo WHERE hasta IS NOT NULL AND hasta <= desde;
        EXEC #vx051_chk 51082, N'AsignacionesEquipo con hasta <= desde';
        ALTER TABLE v2.AsignacionesEquipo WITH CHECK ADD CONSTRAINT CK_v2_Asig_fechas CHECK (hasta IS NULL OR hasta > desde);

        -- funcion de motor/sonda debe existir para el tipo del equipo (comprobacion, no restriccion)
        DELETE #det; INSERT #det SELECT CONCAT(N'asignacion ', a.asignacion_num, N' equipo ', e.codigo, N' ', a.objeto, N' funcion ', a.funcion_motor_id)
        FROM v2.AsignacionesEquipo a JOIN v2.Equipos e ON e.equipo_num = a.equipo_num
        WHERE a.funcion_motor_id IS NOT NULL
          AND NOT EXISTS (SELECT 1 FROM v2.FuncionesMotor f WHERE f.tipo_equipo_num = e.tipo_equipo_num AND f.funcion_motor_id = a.funcion_motor_id);
        EXEC #vx051_chk 51083, N'funcion de motor/sonda que no pertenece al tipo del equipo';

        -- FK de AsignacionesEquipo (huerfanos antes de cada una)
        DELETE #det; INSERT #det SELECT CONCAT(N'asignacion ', a.asignacion_num, N' equipo ', a.equipo_num) FROM v2.AsignacionesEquipo a
        WHERE NOT EXISTS (SELECT 1 FROM v2.Equipos e WHERE e.equipo_num = a.equipo_num);
        EXEC #vx051_chk 51084, N'huerfanos AsignacionesEquipo.equipo_num';
        ALTER TABLE v2.AsignacionesEquipo WITH CHECK ADD CONSTRAINT FK_v2_Asig_equipo FOREIGN KEY (equipo_num) REFERENCES v2.Equipos (equipo_num);
        DELETE #det; INSERT #det SELECT CONCAT(N'asignacion ', a.asignacion_num, N' motor ', a.motor_id) FROM v2.AsignacionesEquipo a
        WHERE a.motor_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Motores m WHERE m.motor_id = a.motor_id);
        EXEC #vx051_chk 51085, N'huerfanos AsignacionesEquipo.motor_id';
        ALTER TABLE v2.AsignacionesEquipo WITH CHECK ADD CONSTRAINT FK_v2_Asig_motor FOREIGN KEY (motor_id) REFERENCES v2.Motores (motor_id);
        DELETE #det; INSERT #det SELECT CONCAT(N'asignacion ', a.asignacion_num, N' sonda ', a.sonda_id) FROM v2.AsignacionesEquipo a
        WHERE a.sonda_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Sondas s WHERE s.sonda_id = a.sonda_id);
        EXEC #vx051_chk 51086, N'huerfanos AsignacionesEquipo.sonda_id';
        ALTER TABLE v2.AsignacionesEquipo WITH CHECK ADD CONSTRAINT FK_v2_Asig_sonda FOREIGN KEY (sonda_id) REFERENCES v2.Sondas (sonda_id);
        DELETE #det; INSERT #det SELECT CONCAT(N'asignacion ', a.asignacion_num, N' baliza ', a.baliza_id) FROM v2.AsignacionesEquipo a
        WHERE a.baliza_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Balizas b WHERE b.baliza_id = a.baliza_id);
        EXEC #vx051_chk 51087, N'huerfanos AsignacionesEquipo.baliza_id';
        ALTER TABLE v2.AsignacionesEquipo WITH CHECK ADD CONSTRAINT FK_v2_Asig_baliza FOREIGN KEY (baliza_id) REFERENCES v2.Balizas (baliza_id);
        DELETE #det; INSERT #det SELECT CONCAT(N'asignacion ', a.asignacion_num, N' componente ', a.componente_id) FROM v2.AsignacionesEquipo a
        WHERE a.componente_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Componentes c WHERE c.componente_id = a.componente_id);
        EXEC #vx051_chk 51088, N'huerfanos AsignacionesEquipo.componente_id';
        ALTER TABLE v2.AsignacionesEquipo WITH CHECK ADD CONSTRAINT FK_v2_Asig_componente FOREIGN KEY (componente_id) REFERENCES v2.Componentes (componente_id);
        DELETE #det; INSERT #det SELECT CONCAT(N'asignacion ', a.asignacion_num, N' sistema ', a.sistema_id) FROM v2.AsignacionesEquipo a
        WHERE a.sistema_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Sistemas s WHERE s.sistema_id = a.sistema_id);
        EXEC #vx051_chk 51089, N'huerfanos AsignacionesEquipo.sistema_id';
        ALTER TABLE v2.AsignacionesEquipo WITH CHECK ADD CONSTRAINT FK_v2_Asig_sistema FOREIGN KEY (sistema_id) REFERENCES v2.Sistemas (sistema_id);

        -- UNIQUE filtrados de lo abierto: primero SUPERPOSICIONES (no se corrigen; se listan y se detiene)
        DELETE #det; INSERT #det SELECT CONCAT(a.objeto, N' ', a.cual, N': asignaciones ', a.asignacion_num, N' y ', b.asignacion_num, N' (equipos ', a.equipo_num, N'/', b.equipo_num, N')')
        FROM v2.AsignacionesEquipo a JOIN v2.AsignacionesEquipo b ON a.objeto = b.objeto AND a.cual = b.cual AND a.asignacion_num < b.asignacion_num
        WHERE a.sistema_id IS NULL AND a.desde < ISNULL(b.hasta, CONVERT(datetime2(7), '9999-12-31')) AND b.desde < ISNULL(a.hasta, CONVERT(datetime2(7), '9999-12-31'));
        EXEC #vx051_chk 51090, N'SUPERPOSICION: un mismo motor/sonda/baliza/componente asignado a la vez a dos equipos o dos veces';
        CREATE UNIQUE INDEX UX_v2_Asig_objeto_abierto ON v2.AsignacionesEquipo (objeto, cual) WHERE hasta IS NULL AND sistema_id IS NULL;

        DELETE #det; INSERT #det SELECT CONCAT(N'equipo ', a.equipo_num, N' ', a.objeto, N' funcion ', a.funcion_motor_id, N': asignaciones ', a.asignacion_num, N' y ', b.asignacion_num)
        FROM v2.AsignacionesEquipo a JOIN v2.AsignacionesEquipo b ON a.equipo_num = b.equipo_num AND a.objeto = b.objeto
             AND a.funcion_motor_id = b.funcion_motor_id AND a.asignacion_num < b.asignacion_num
        WHERE a.desde < ISNULL(b.hasta, CONVERT(datetime2(7), '9999-12-31')) AND b.desde < ISNULL(a.hasta, CONVERT(datetime2(7), '9999-12-31'));
        EXEC #vx051_chk 51091, N'SUPERPOSICION: dos motores o dos sondas a la vez en la misma funcion de un equipo';
        CREATE UNIQUE INDEX UX_v2_Asig_equipo_funcion_abierta ON v2.AsignacionesEquipo (equipo_num, objeto, funcion_motor_id)
            WHERE hasta IS NULL AND funcion_motor_id IS NOT NULL;

        DELETE #det; INSERT #det SELECT CONCAT(N'equipo ', a.equipo_num, N' ', a.objeto, N': asignaciones ', a.asignacion_num, N' y ', b.asignacion_num)
        FROM v2.AsignacionesEquipo a JOIN v2.AsignacionesEquipo b ON a.equipo_num = b.equipo_num AND a.objeto = b.objeto AND a.asignacion_num < b.asignacion_num
        WHERE a.objeto IN ('baliza', 'rol') AND a.desde < ISNULL(b.hasta, CONVERT(datetime2(7), '9999-12-31')) AND b.desde < ISNULL(a.hasta, CONVERT(datetime2(7), '9999-12-31'));
        EXEC #vx051_chk 51092, N'SUPERPOSICION: dos balizas o dos roles a la vez en el mismo equipo';
        CREATE UNIQUE INDEX UX_v2_Asig_equipo_baliza_abierta ON v2.AsignacionesEquipo (equipo_num) WHERE hasta IS NULL AND baliza_id IS NOT NULL;
        CREATE UNIQUE INDEX UX_v2_Asig_equipo_rol_abierto ON v2.AsignacionesEquipo (equipo_num) WHERE hasta IS NULL AND sistema_id IS NOT NULL;

        -- MovimientosEquipo
        DELETE #det; INSERT #det SELECT CONCAT(N'movimiento ', movimiento_num, N' inversor=', inversor_num, N' ubicacion=', ubicacion_id) FROM v2.MovimientosEquipo
        WHERE (CASE WHEN inversor_num IS NULL THEN 0 ELSE 1 END + CASE WHEN ubicacion_id IS NULL THEN 0 ELSE 1 END) <> 1;
        EXEC #vx051_chk 51093, N'MovimientosEquipo sin exactamente un destino (XOR)';
        ALTER TABLE v2.MovimientosEquipo WITH CHECK ADD CONSTRAINT CK_v2_Mov_destino_xor CHECK
            ((CASE WHEN inversor_num IS NULL THEN 0 ELSE 1 END + CASE WHEN ubicacion_id IS NULL THEN 0 ELSE 1 END) = 1);
        ALTER TABLE v2.MovimientosEquipo WITH CHECK ADD CONSTRAINT CK_v2_Mov_confianza CHECK (confianza BETWEEN 0 AND 100);
        ALTER TABLE v2.MovimientosEquipo WITH CHECK ADD CONSTRAINT CK_v2_Mov_fuente CHECK (fuente IN ('MANUAL', 'BALIZA', 'SONDA', 'TOMA'));
        ALTER TABLE v2.MovimientosEquipo WITH CHECK ADD CONSTRAINT CK_v2_Mov_rol CHECK (rol IS NULL OR rol IN ('PRINCIPAL', 'RESERVA'));
        DELETE #det; INSERT #det SELECT CONCAT(N'movimiento ', movimiento_num, N' equipo ', equipo_num, N' desde ', CONVERT(varchar(19), desde, 120), N' hasta ', CONVERT(varchar(19), hasta, 120))
        FROM v2.MovimientosEquipo WHERE hasta IS NOT NULL AND hasta <= desde;
        EXEC #vx051_chk 51094, N'MovimientosEquipo con hasta <= desde';
        ALTER TABLE v2.MovimientosEquipo WITH CHECK ADD CONSTRAINT CK_v2_Mov_fechas CHECK (hasta IS NULL OR hasta > desde);

        DELETE #det; INSERT #det SELECT CONCAT(N'movimiento ', m.movimiento_num, N' equipo ', m.equipo_num) FROM v2.MovimientosEquipo m
        WHERE NOT EXISTS (SELECT 1 FROM v2.Equipos e WHERE e.equipo_num = m.equipo_num);
        EXEC #vx051_chk 51095, N'huerfanos MovimientosEquipo.equipo_num';
        ALTER TABLE v2.MovimientosEquipo WITH CHECK ADD CONSTRAINT FK_v2_Mov_equipo FOREIGN KEY (equipo_num) REFERENCES v2.Equipos (equipo_num);
        DELETE #det; INSERT #det SELECT CONCAT(N'movimiento ', m.movimiento_num, N' inversor ', m.inversor_num) FROM v2.MovimientosEquipo m
        WHERE m.inversor_num IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Inversores i WHERE i.inversor_num = m.inversor_num);
        EXEC #vx051_chk 51096, N'huerfanos MovimientosEquipo.inversor_num';
        ALTER TABLE v2.MovimientosEquipo WITH CHECK ADD CONSTRAINT FK_v2_Mov_inversor FOREIGN KEY (inversor_num) REFERENCES v2.Inversores (inversor_num);
        DELETE #det; INSERT #det SELECT CONCAT(N'movimiento ', m.movimiento_num, N' ubicacion ', m.ubicacion_id) FROM v2.MovimientosEquipo m
        WHERE m.ubicacion_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Ubicaciones u WHERE u.ubicacion_id = m.ubicacion_id);
        EXEC #vx051_chk 51097, N'huerfanos MovimientosEquipo.ubicacion_id';
        ALTER TABLE v2.MovimientosEquipo WITH CHECK ADD CONSTRAINT FK_v2_Mov_ubicacion FOREIGN KEY (ubicacion_id) REFERENCES v2.Ubicaciones (ubicacion_id);

        DELETE #det; INSERT #det SELECT CONCAT(N'inversor ', a.inversor_num, N': movimientos ', a.movimiento_num, N' y ', b.movimiento_num, N' (equipos ', a.equipo_num, N'/', b.equipo_num, N')')
        FROM v2.MovimientosEquipo a JOIN v2.MovimientosEquipo b ON a.inversor_num = b.inversor_num AND a.movimiento_num < b.movimiento_num
        WHERE a.desde < ISNULL(b.hasta, CONVERT(datetime2(7), '9999-12-31')) AND b.desde < ISNULL(a.hasta, CONVERT(datetime2(7), '9999-12-31'));
        EXEC #vx051_chk 51098, N'SUPERPOSICION: un inversor con dos equipos a la vez';
        CREATE UNIQUE INDEX UX_v2_Mov_inversor_abierto ON v2.MovimientosEquipo (inversor_num) WHERE hasta IS NULL AND inversor_num IS NOT NULL;

        DELETE #det; INSERT #det SELECT CONCAT(N'equipo ', a.equipo_num, N' ubicacion: movimientos ', a.movimiento_num, N' y ', b.movimiento_num)
        FROM v2.MovimientosEquipo a JOIN v2.MovimientosEquipo b ON a.equipo_num = b.equipo_num AND a.movimiento_num < b.movimiento_num
        WHERE a.ubicacion_id IS NOT NULL AND b.ubicacion_id IS NOT NULL
          AND a.desde < ISNULL(b.hasta, CONVERT(datetime2(7), '9999-12-31')) AND b.desde < ISNULL(a.hasta, CONVERT(datetime2(7), '9999-12-31'));
        EXEC #vx051_chk 51099, N'SUPERPOSICION: un equipo en dos ubicaciones a la vez';
        CREATE UNIQUE INDEX UX_v2_Mov_equipo_ubicacion_abierta ON v2.MovimientosEquipo (equipo_num) WHERE hasta IS NULL AND ubicacion_id IS NOT NULL;

        -- ---------- Triggers de inalterable (modo demo los deja pasar) ----------
        EXEC (N'CREATE TRIGGER v2.TR_v2_Sondas_no_borrar ON v2.Sondas INSTEAD OF DELETE AS
        BEGIN
            SET NOCOUNT ON;
            IF dbo.fn_vx_modo_demo() = 1
            BEGIN DELETE x FROM v2.Sondas x JOIN deleted d ON x.sonda_id = d.sonda_id; RETURN; END;
            THROW 50400, N''Una sonda no se borra: se da de baja.'', 1;
        END');
        EXEC (N'CREATE TRIGGER v2.TR_v2_AsignacionesEquipo_no_borrar ON v2.AsignacionesEquipo INSTEAD OF DELETE AS
        BEGIN
            SET NOCOUNT ON;
            IF dbo.fn_vx_modo_demo() = 1
            BEGIN DELETE x FROM v2.AsignacionesEquipo x JOIN deleted d ON x.asignacion_num = d.asignacion_num; RETURN; END;
            THROW 50400, N''El historial de asignaciones de equipo no se borra.'', 1;
        END');
        EXEC (N'CREATE TRIGGER v2.TR_v2_MovimientosEquipo_no_borrar ON v2.MovimientosEquipo INSTEAD OF DELETE AS
        BEGIN
            SET NOCOUNT ON;
            IF dbo.fn_vx_modo_demo() = 1
            BEGIN DELETE x FROM v2.MovimientosEquipo x JOIN deleted d ON x.movimiento_num = d.movimiento_num; RETURN; END;
            THROW 50400, N''El historial de movimientos de equipo no se borra.'', 1;
        END');
    END;  -- @ya = 0

    -- ---------- Verificacion: conteos viejos vs nuevos (THROW si difieren) ----------
    SELECT @toma_sin_eq = COUNT(*) FROM dbo.TomaInversorHistorial WHERE equipo_id IS NULL;
    DELETE #det;
    INSERT #det
    SELECT CONCAT(x.t, N': viejo=', x.v, N' nuevo=', x.n)
    FROM (VALUES
        (N'TiposEquipo (PerfilesEquipo)',        (SELECT COUNT(*) FROM dbo.PerfilesEquipo),        (SELECT COUNT(*) FROM v2.TiposEquipo)),
        (N'FuncionesMotor (PerfilesEquipoFuncion)', (SELECT COUNT(*) FROM dbo.PerfilesEquipoFuncion), (SELECT COUNT(*) FROM v2.FuncionesMotor)),
        (N'Equipos',                              (SELECT COUNT(*) FROM dbo.Equipos),               (SELECT COUNT(*) FROM v2.Equipos)),
        (N'Motores',                              (SELECT COUNT(*) FROM dbo.Motores),               (SELECT COUNT(*) FROM v2.Motores)),
        (N'Sondas',                               (SELECT COUNT(*) FROM dbo.Sondas),                (SELECT COUNT(*) FROM v2.Sondas)),
        (N'Componentes',                          (SELECT COUNT(*) FROM dbo.Componentes),           (SELECT COUNT(*) FROM v2.Componentes)),
        (N'Variables',                            (SELECT COUNT(*) FROM dbo.Variables),             (SELECT COUNT(*) FROM v2.Variables)),
        (N'Variables.ajustes (ConfiguracionVariables)', (SELECT COUNT(*) FROM dbo.ConfiguracionVariables),
            (SELECT COUNT(*) FROM v2.Variables v CROSS APPLY OPENJSON(v.ajustes) j WHERE v.ajustes IS NOT NULL)),
        (N'AsignacionesEquipo (sonda+motor+baliza+componente+rol)',
            (SELECT (SELECT COUNT(*) FROM dbo.AsignacionSondaCero) + (SELECT COUNT(*) FROM dbo.EquipoMotorHistorial) + (SELECT COUNT(*) FROM dbo.AsignacionBalizaEquipo)
                  + (SELECT COUNT(*) FROM dbo.EquipoComponenteHistorial) + (SELECT COUNT(*) FROM dbo.EquipoRolHistorial)),
            (SELECT COUNT(*) FROM v2.AsignacionesEquipo)),
        (N'MovimientosEquipo (toma con equipo + ubicaciones)',
            (SELECT (SELECT COUNT(*) FROM dbo.TomaInversorHistorial WHERE equipo_id IS NOT NULL) + (SELECT COUNT(*) FROM dbo.UbicacionesActivo)),
            (SELECT COUNT(*) FROM v2.MovimientosEquipo)),
        (N'MapaLlaves Equipos',  (SELECT COUNT(*) FROM dbo.Equipos),  (SELECT COUNT(*) FROM v2.MapaLlaves WHERE entidad = N'Equipo')),
        (N'MapaLlaves Motores',  (SELECT COUNT(*) FROM dbo.Motores),  (SELECT COUNT(*) FROM v2.MapaLlaves WHERE entidad = N'Motor')),
        (N'MapaLlaves Sondas',   (SELECT COUNT(*) FROM dbo.Sondas),   (SELECT COUNT(*) FROM v2.MapaLlaves WHERE entidad = N'Sonda')),
        (N'MapaLlaves TiposEquipo', (SELECT COUNT(*) FROM dbo.PerfilesEquipo), (SELECT COUNT(*) FROM v2.MapaLlaves WHERE entidad = N'TipoEquipo')),
        (N'MapaLlaves Componentes', (SELECT COUNT(*) FROM dbo.Componentes), (SELECT COUNT(*) FROM v2.MapaLlaves WHERE entidad = N'Componente')),
        (N'MapaLlaves Variables',   (SELECT COUNT(*) FROM dbo.Variables),   (SELECT COUNT(*) FROM v2.MapaLlaves WHERE entidad = N'Variable')),
        (N'MapaLlaves AsignacionesEquipo', (SELECT COUNT(*) FROM v2.AsignacionesEquipo), (SELECT COUNT(*) FROM v2.MapaLlaves WHERE entidad = N'AsignacionEquipo')),
        (N'MapaLlaves MovimientosEquipo',  (SELECT COUNT(*) FROM v2.MovimientosEquipo),  (SELECT COUNT(*) FROM v2.MapaLlaves WHERE entidad = N'MovimientoEquipo')),
        (N'Equipos con equipo_num distinto del viejo', 0,
            (SELECT COUNT(*) FROM v2.Equipos e JOIN v2.MapaLlaves m ON m.entidad = N'Equipo' AND m.num_nuevo = e.equipo_num
             JOIN dbo.Equipos o ON o.equipo_id = m.guid_viejo WHERE o.equipo_num <> e.equipo_num))
    ) x(t, v, n)
    WHERE x.v <> x.n;
    EXEC #vx051_chk 51100, N'conteos viejos vs nuevos distintos';

    COMMIT;

    SET @msg = CONCAT(N'V051 OK. Tablas v2 de Equipos: ', (SELECT COUNT(*) FROM v2.Equipos), N' equipos, ', (SELECT COUNT(*) FROM v2.Motores), N' motores, ',
        (SELECT COUNT(*) FROM v2.Sondas), N' sondas, ', (SELECT COUNT(*) FROM v2.AsignacionesEquipo), N' asignaciones, ',
        (SELECT COUNT(*) FROM v2.MovimientosEquipo), N' movimientos; TomaInversorHistorial sin equipo excluidas: ',
        CASE WHEN @ya = 1 THEN N'(ya migrada)' ELSE CONVERT(nvarchar(20), @toma_sin_eq) END, N'.');
    RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    THROW;
END CATCH;
GO

DROP PROCEDURE #vx051_chk;
DROP TABLE #det;
GO
SET NOEXEC OFF;
GO
