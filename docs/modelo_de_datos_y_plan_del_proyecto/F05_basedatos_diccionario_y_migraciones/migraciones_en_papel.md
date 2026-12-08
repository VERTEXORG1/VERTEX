# F05 · Base de datos · Migraciones en papel V017–V028

Versión consolidada del 03/12/2026, en revisión y **sin aprobar**. Lista **cerrada** de 12 migraciones; nada se ha aplicado.
Incluye las respuestas del usuario del 03/12: agitador con inversor propio de cualquier marca, límite real de 10 GB,
retención mes a mes con archivo comprimido y copias, banco 2 entre L3 y L4, 6 líneas, todo ampliable desde la consola sin
migraciones y equipo genérico (el CERO es un tipo; después, motores de los tramos de correa). Reemplaza el contrato V017/V018 del
02/12. El detalle de cada columna está en `diccionario_de_datos.md`; **[C]** = decisión del consolidador.

> **Conciliación con C3 (04/12/2026).** El boceto C3 aprobado se concilió con este documento (informe
> `docs/fases/F07_implementacion/conciliacion_C3_F05_F06.md`, §1.9). Se incorporan las FALTA-1…17, 25, 26, 30 y 31 **dentro de
> V017–V028, sin migraciones nuevas** y sin obligar a reinstalar: columnas NULL, tablas opcionales, vistas, procedimientos y
> semillas. Regla 20/80: nada se retira; lo que no tiene pantalla queda en el modelo. Todo es idempotente (`IF OBJECT_ID … IS NULL`,
> `IF COL_LENGTH … IS NULL`, semillas con `MERGE`/`IF NOT EXISTS`). Nombres del C3: `Lugares`, `UbicacionesActivo`, `TIPO_LUGAR`
> (antes `ZonasPlanta`, `UbicacionesEquipo`, `TIPO_ZONA`). `RESUMEN_HORA_EN_BASE` **se retira**: `ResumenMedicionHora` es un paso
> intermedio de la gráfica mensual y la purga lo borra siempre. Las marcas «**C3-n**» remiten a FALTA-n del informe.

> **Sin huecos para el minado (05/12/2026).** Se aplican las decisiones 81–89 de `DECISIONES_CERRADAS.md` y la lista (b) de
> `sin_huecos_minado.md`, otra vez **dentro de V017–V028, sin migraciones nuevas**: todo lo de m², energía, producción,
> mantenimiento, gráficas y proyecciones se **mina** (algunos datos, como **supuesto solo en la demo**) y tiene pantalla; quedan
> **vacíos** solo los datos técnicos del producto, `CostosUnitarios`, `PreciosRepuesto`, `caudal_lh`, `LecturasInversorExtra`
> y las áreas distintas de Líneas. Las placas de los motores están **leídas de las fotos** (`docs/fases/F07_implementacion/placas_motores/`,
> `placa_verificada = 1`): ya no hay «pendiente de fotos». Los tramos de línea se minan **solo como tablas** (sin lecturas de 5 min).
> El plan del minado de julio, tabla por tabla, está en la sección «Plan del minado de julio en `VERTEX_PRUEBA`», al final de las migraciones.

## 0. Reglas comunes

- Cada migración es re-ejecutable (`IF OBJECT_ID … IS NULL`, `IF COL_LENGTH … IS NULL`), se registra en `schema_migrations` y
  tiene su reversa en `database/scripts/NN_revertir_V0xx.sql`, numeradas **15 a 26** (la última existente es `14_revertir_V016.sql`).
- Se aplican primero en `VERTEX_PRUEBA` vacía, con `.bak` previo. El esquema se cierra una vez (V017–V028) y luego **el minado
  va mes a mes**: julio → verificar → cerrar julio (compilar, archivar, copiar, verificar copias, purgar) → agosto… → noviembre.
  El minado solo se revierte con el respaldo.
- Reversa de una tabla con trigger «no borrar» = `DROP TRIGGER` + `DROP TABLE`.
- Las claves cortas se agregan con `ALTER TABLE … ADD <x>_num SMALLINT IDENTITY(1,1) NOT NULL CONSTRAINT UQ_… UNIQUE`; es
  válido porque ninguna de esas tablas tiene ya una columna IDENTITY (sus PK son GUID). IDENTITY en vez de `SEQUENCE` (2/3).
- Los procedimientos `R__*` que cambian se listan en cada migración; se revierten con su versión anterior de git.
- **Después de V028 no hace falta otra migración para crecer**: plantas, líneas (2, 6 o 10 por planta), tramos, cajas, tomas,
  nodos, inversores, marcas y modelos con su mapa, tipos de equipo, funciones de motor, perfiles, umbrales y parámetros se
  crean desde la consola. Ningún CHECK fija cantidades ni listas ampliables (esas van en tablas o en `CatalogosValores`);
  los CHECK que quedan son de coherencia y de estados del sistema. Los procedimientos leen las tablas, nunca «1..6».

| Contrato del 02/12 | Queda así |
|---|---|
| `RecepcionLotes` | **Se retira** (2/3): la llegada queda en `LecturasNodo5min.recibido_en` |
| `TramosSinSenal` + `CortesEnergia` (V013) | **Se funden** en `InterrupcionesEnergiaRed` (V022); `CortesEnergia` pasa a vista |
| `SesionesMarcha` | **Tabla nueva** en V021 (venía del contrato del 02/12, que nunca se aplicó; no existe en el repositorio); la marcha sale del bit de marcha del inversor |
| `LecturasToma` | **Se retira** (3/3): las lecturas sin CERO están en la tabla ancha con `equipo_num` NULL |

---

## V017__plantas_lineas_jerarquia_multiplanta.sql

**Propósito:** planta → línea → (tramo) → caja → toma con FK; plantas y líneas sin número fijo; catálogo de listas cortas;
llenar `Lineas`; una sola identidad para el ESP32; claves cortas; planta semilla en Cúcuta.

```sql
ALTER TABLE dbo.Plantas ADD planta_num TINYINT IDENTITY(1,1) NOT NULL CONSTRAINT UQ_Plantas_num UNIQUE,
    ciudad NVARCHAR(80) NULL, zona_horaria VARCHAR(40) NOT NULL CONSTRAINT DF_Plantas_tz DEFAULT 'America/Bogota',
    moneda CHAR(3) NOT NULL CONSTRAINT DF_Plantas_moneda DEFAULT 'COP',
    opera_24_7 BIT NOT NULL CONSTRAINT DF_Plantas_247 DEFAULT 1;
ALTER TABLE dbo.Areas DROP CONSTRAINT UQ_Areas_codigo;
ALTER TABLE dbo.Areas ADD CONSTRAINT UQ_Areas_planta_codigo UNIQUE (planta_id, codigo),
    tiene_totalizador BIT NOT NULL CONSTRAINT DF_Areas_totalizador DEFAULT 1;
ALTER TABLE dbo.Lineas ADD planta_id UNIQUEIDENTIFIER NULL CONSTRAINT FK_Lineas_planta REFERENCES dbo.Plantas (planta_id),
    numero TINYINT NULL, lado_valor_id SMALLINT NULL,          -- FK a CatalogosValores (LADO_PLANTA), abajo
    centro_costo VARCHAR(20) NULL, linea_num SMALLINT IDENTITY(1,1) NOT NULL CONSTRAINT UQ_Lineas_num UNIQUE;
-- semilla de 6 líneas; luego planta_id, numero y area_id NOT NULL
ALTER TABLE dbo.Lineas DROP CONSTRAINT UQ_Lineas_codigo;
ALTER TABLE dbo.Lineas ADD CONSTRAINT UQ_Lineas_planta_numero UNIQUE (planta_id, numero),
    CONSTRAINT UQ_Lineas_planta_codigo UNIQUE (planta_id, codigo), CONSTRAINT CK_Lineas_numero CHECK (numero > 0);
ALTER TABLE dbo.CajasInversores ADD linea_id UNIQUEIDENTIFIER NULL CONSTRAINT FK_Cajas_linea REFERENCES dbo.Lineas (linea_id),
    caja_num SMALLINT IDENTITY(1,1) NOT NULL CONSTRAINT UQ_Cajas_num UNIQUE, guardamotor_riel NVARCHAR(40) NULL;
-- relleno linea_id desde linea (TINYINT); luego NOT NULL
-- V012 tiene CK_Cajas_posicion (BETWEEN 1 AND 10) y CK_Tomas_numero (BETWEEN 1 AND 8): fijan cantidades; se borran y se
-- vuelven a crear sin tope (revisión del 03/12: sin el DROP, el ADD de CK_Cajas_posicion fallaría por nombre duplicado)
ALTER TABLE dbo.CajasInversores DROP CONSTRAINT CK_Cajas_linea, CK_Cajas_posicion, UQ_Cajas_linea_posicion, UQ_Cajas_codigo;
ALTER TABLE dbo.CajasInversores ADD CONSTRAINT UQ_Cajas_linea_pos UNIQUE (linea_id, posicion),
    CONSTRAINT UQ_Cajas_linea_codigo UNIQUE (linea_id, codigo), CONSTRAINT CK_Cajas_posicion CHECK (posicion > 0);
ALTER TABLE dbo.Tomas DROP CONSTRAINT CK_Tomas_numero;
ALTER TABLE dbo.Tomas ADD CONSTRAINT CK_Tomas_numero CHECK (numero > 0),
    toma_num SMALLINT IDENTITY(1,1) NOT NULL CONSTRAINT UQ_Tomas_num UNIQUE;
ALTER TABLE dbo.Nodos ADD nodo_num SMALLINT IDENTITY(1,1) NOT NULL CONSTRAINT UQ_Nodos_num UNIQUE,
    tipo VARCHAR(14) NOT NULL CONSTRAINT DF_Nodos_tipo DEFAULT 'CAJA' CONSTRAINT CK_Nodos_tipo CHECK (tipo IN ('CAJA','PILOTO','RECEPTOR_BANCO')),   -- RECEPTOR_BANCO: nodo del banco mecánico, sin caja (05/12)
    ultimo_contacto DATETIME2(3) NULL;
-- Dispositivos: CK_Disp_tipo + 'NODO'; un Dispositivo NODO por cada nodo sin enlace; Nodos.dispositivo_id NOT NULL + UQ
ALTER TABLE dbo.ProduccionLotes   ADD linea_id UNIQUEIDENTIFIER NULL CONSTRAINT FK_ProdLotes_linea REFERENCES dbo.Lineas (linea_id);
ALTER TABLE dbo.GraficasMensuales ADD linea_id UNIQUEIDENTIFIER NULL CONSTRAINT FK_GrafMens_linea REFERENCES dbo.Lineas (linea_id);
-- relleno; NOT NULL; DROP CK_ProdLotes_linea y CK_GrafMensuales_linea (1..6); índices y PK por línea pasan a linea_id
CREATE TABLE dbo.CatalogosValores (valor_id SMALLINT IDENTITY CONSTRAINT PK_CatVal PRIMARY KEY,
    catalogo VARCHAR(30) NOT NULL, codigo VARCHAR(30) NOT NULL, nombre NVARCHAR(100) NOT NULL,
    orden SMALLINT NOT NULL DEFAULT 0, activo BIT NOT NULL DEFAULT 1, CONSTRAINT UQ_CatVal UNIQUE (catalogo, codigo));
ALTER TABLE dbo.Lineas ADD CONSTRAINT FK_Lineas_lado FOREIGN KEY (lado_valor_id) REFERENCES dbo.CatalogosValores (valor_id);
CREATE TABLE dbo.TramosLinea (tramo_id INT IDENTITY CONSTRAINT PK_Tramos PRIMARY KEY,
    linea_id UNIQUEIDENTIFIER NOT NULL REFERENCES dbo.Lineas (linea_id), codigo VARCHAR(20) NOT NULL, nombre NVARCHAR(100) NOT NULL,
    orden SMALLINT NOT NULL CHECK (orden > 0), proceso NVARCHAR(60) NULL, longitud_m DECIMAL(7,2) NULL, activo BIT NOT NULL DEFAULT 1,
    velocidad_nominal_m_min DECIMAL(6,2) NULL,   -- agregado 05/12: velocidad fija del tramo (sin lecturas hasta que haya captura de tramos)
    m_min_por_hz DECIMAL(8,4) NULL,              -- agregado 05/12: m/min por cada Hz del inversor = velocidad_nominal_m_min ÷ frecuencia nominal (60 Hz)
    CONSTRAINT UQ_Tramos_codigo UNIQUE (linea_id, codigo), CONSTRAINT UQ_Tramos_orden UNIQUE (linea_id, orden));
ALTER TABLE dbo.CajasInversores ADD tramo_id INT NULL CONSTRAINT FK_Cajas_tramo REFERENCES dbo.TramosLinea (tramo_id);
```

**Semilla:** planta `CI-BOG` («Bogotá») → código `CI-CUC` (por defecto, pregunta abierta), `ciudad = Cúcuta`; **áreas (decisión 83 del 05/12)**: `PASTA` (preparación de pasta),
`ESMALTE` (preparación de esmalte), `PRENSAS` (prensado; el código existente se conserva), `LINEAS`, `HORNOS`, `SELECCION_EMPAQUE`
(selección y empaque, una sola: **reemplaza** `SEL_AUTO`, que se renombra, y `EMPACADO`, que se marca inactiva), `SEMIELABORADOS` (nueva)
y `MANTENIMIENTO` (banco mecánico; se conserva); **se retira `TRANSPORTE`** (inactiva si ya tiene referencias; nada se borra, regla 20/80).
Para eso `Areas` recibe `activo BIT NOT NULL DEFAULT 1` (con `IF COL_LENGTH`). Solo `LINEAS` tiene equipos y datos; las demás se crean **vacías**
y se llenan desde Administración › Tablas; `CatalogosValores` con las listas iniciales (`LADO_PLANTA`, `TIPO_LUGAR`, `ESPECIALIDAD`, `ROL_PERSONAL`,
`MOTIVO_OPERARIO` (VISCOSIDAD, GRAMAJE, OTRO…), `CONCEPTO_COSTO`, `FRANJA_TARIFA`, `CALIDAD_PRODUCTO`, `ADVERTENCIA`, `ORIGEN_FRECUENCIA` (opcional);
diccionario §2 y §14); 6 `Lineas` (`L1`…`L6`,
`numero` 1–6, área `LINEAS`; lado MECANICO para L1, L2, L6 y OPUESTO para L3, L4, L5). **`TramosLinea`: 20 por línea = 120 filas** (`T01`…`T20`,
`orden` 1–20; en la planta real son ≈ 35 por línea y se corrigen desde la consola), con `velocidad_nominal_m_min` fija supuesta por línea y
`m_min_por_hz = velocidad ÷ 60`; es dato **supuesto solo en la demo**, editable. Los tramos no tienen lecturas ni cajas (decisión 82).
Todo es dato inicial editable desde la consola; una planta nueva se crea con sus propias líneas.
**Agregado C3-13 (puntos de acceso):**

```sql
IF OBJECT_ID('dbo.PuntosAcceso') IS NULL
CREATE TABLE dbo.PuntosAcceso (ap_id SMALLINT IDENTITY CONSTRAINT PK_PuntosAcceso PRIMARY KEY,
    planta_id UNIQUEIDENTIFIER NOT NULL REFERENCES dbo.Plantas, nombre VARCHAR(20) NOT NULL,       -- AP-1, AP-2
    bssid CHAR(12) NULL, lado_valor_id SMALLINT NULL REFERENCES dbo.CatalogosValores,              -- LADO_PLANTA
    referencia NVARCHAR(200) NULL, activo BIT NOT NULL DEFAULT 1,
    CONSTRAINT UQ_PuntosAcceso UNIQUE (planta_id, nombre));
CREATE UNIQUE INDEX UX_PuntosAcceso_bssid ON dbo.PuntosAcceso (bssid) WHERE bssid IS NOT NULL;
```

Semilla: `AP-1` (lado de L1·L2·L6) y `AP-2` (lado de L3·L4·L5), `bssid` NULL hasta que el nodo reporte el real (`LecturasNodo5min.bssid`
lo identifica); editables desde la consola. La topología nodo → AP → servidor de Red y nodos sale de aquí.
**Agregado C3-1 (catálogo):** la lista `TIPO_LUGAR` (`PLANTA`, `AREA_LINEAS`, `LINEA`, `FUERA_DE_LINEA`, `BANCO`, `DISPONIBLES`,
`BODEGA`, `LAVADO`) reemplaza a `TIPO_ZONA`; es dato editable, no un CHECK.
**Procedimientos:** `sp_vx_distribucion_obtener`, `sp_vx_arbol_obtener`, `sp_vx_equipos_listar`, `sp_vx_compilacion_datos`,
`sp_vx_compilaciones_listar` y `sp_vx_produccion_programa_cargar` (los tres últimos validan hoy `BETWEEN 1 AND 6`) dejan de suponer «líneas 1..6» y leen `Lineas`;
nuevos `sp_vx_planta_guardar`, `sp_vx_linea_guardar`, `sp_vx_tramo_guardar`, `sp_vx_caja_guardar`, `sp_vx_catalogo_valor_guardar` (consola).
**Reversa (15):** DROP de `TramosLinea`, `PuntosAcceso` y `CatalogosValores`; quitar columnas, UQ y FK nuevos (incluidos `velocidad_nominal_m_min`, `m_min_por_hz` y `Areas.activo`; el tipo `RECEPTOR_BANCO` sale del CHECK de `Nodos`; las áreas renombradas vuelven a `SEL_AUTO`/`EMPACADO`/`TRANSPORTE`); restaurar UQ y CHECK originales
(`CK_Cajas_linea`, `CK_Cajas_posicion` 1–10, `CK_Tomas_numero` 1–8; falla a propósito si ya hay más cajas o tomas: respaldo); vaciar `Lineas`; marcar inactivos los
`Dispositivos` NODO creados; restaurar código y descripción de la planta.
**Minado:** llena el catálogo, las 8 áreas (vacías salvo `LINEAS`), las 2 `PuntosAcceso` y los **120 tramos** (20 por línea, con velocidad fija supuesta).

## V018__equipos_genericos_inversores_modelos_roles_motores_sondas_componentes.sql

**Propósito:** equipo genérico con tipo (`EquiposCero` → `Equipos`; el CERO es un tipo, `MOTOR_TRAMO_CORREA` otro);
funciones de motor en tabla; inversores de cualquier marca (modelo + mapa de registros + catálogo de fallas); CERO
simple/doble con dos tomas en los dobles; rol con historial; placas de los motores leídas de las fotos (`placa_verificada = 1`); dos sondas con posición; componentes serializados.

```sql
-- TiposEquipo YA EXISTE desde V002 (PK GUID): aquí es una MODIFICACIÓN, no una creación (05/12). Como su PK es GUID, la clave corta
-- sigue la regla de las claves cortas (IDENTITY + UNIQUE) y las FK de abajo («REFERENCES dbo.TiposEquipo») apuntan a tipo_equipo_num
IF COL_LENGTH('dbo.TiposEquipo','tipo_equipo_num') IS NULL
ALTER TABLE dbo.TiposEquipo ADD tipo_equipo_num SMALLINT IDENTITY(1,1) NOT NULL CONSTRAINT UQ_TipEq_num UNIQUE;
IF COL_LENGTH('dbo.TiposEquipo','es_movil') IS NULL
ALTER TABLE dbo.TiposEquipo ADD es_movil BIT NOT NULL CONSTRAINT DF_TipEq_movil DEFAULT 1,      -- relleno: CERO = móvil
    usa_roles BIT NOT NULL CONSTRAINT DF_TipEq_roles DEFAULT 0, prefijo_codigo VARCHAR(10) NULL;
-- si faltan, también `codigo VARCHAR(30)` (UQ), `nombre NVARCHAR(100)` y `activo BIT DEFAULT 1`, cada una con su IF COL_LENGTH
CREATE TABLE dbo.FuncionesMotor (funcion_motor_id SMALLINT IDENTITY CONSTRAINT PK_FunMot PRIMARY KEY,
    tipo_equipo_id SMALLINT NOT NULL REFERENCES dbo.TiposEquipo (tipo_equipo_num), codigo VARCHAR(20) NOT NULL, nombre NVARCHAR(60) NOT NULL,
    activo BIT NOT NULL DEFAULT 1, CONSTRAINT UQ_FunMot UNIQUE (tipo_equipo_id, codigo));
EXEC sp_rename 'dbo.EquiposCero', 'Equipos';             -- la PK equipo_id y todas las FK siguen válidas
ALTER TABLE dbo.Equipos ADD tipo_equipo_id SMALLINT NULL CONSTRAINT FK_Equipos_tipo REFERENCES dbo.TiposEquipo (tipo_equipo_num),
    planta_id UNIQUEIDENTIFIER NULL CONSTRAINT FK_Equipos_planta REFERENCES dbo.Plantas (planta_id),
    tramo_id INT NULL CONSTRAINT FK_Equipos_tramo REFERENCES dbo.TramosLinea (tramo_id);
-- relleno tipo = CERO y planta; luego NOT NULL. Móvil ⇒ tramo_id NULL lo valida sp_vx_equipo_guardar (depende del tipo)
CREATE VIEW dbo.EquiposCero AS SELECT <columnas de V002…V012> FROM dbo.Equipos e
    JOIN dbo.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_id WHERE t.codigo = 'CERO';   -- compatibilidad [C]
ALTER TABLE dbo.PerfilesEquipo ADD tipo_equipo_id SMALLINT NULL CONSTRAINT FK_Perfiles_tipo REFERENCES dbo.TiposEquipo (tipo_equipo_num);
CREATE TABLE dbo.PerfilesEquipoFuncion (perfil_id UNIQUEIDENTIFIER NOT NULL REFERENCES dbo.PerfilesEquipo,
    funcion_motor_id SMALLINT NOT NULL REFERENCES dbo.FuncionesMotor, CONSTRAINT PK_PerfFun PRIMARY KEY (perfil_id, funcion_motor_id));
CREATE TABLE dbo.ModelosInversor (modelo_inversor_id SMALLINT IDENTITY CONSTRAINT PK_ModInv PRIMARY KEY,
    marca NVARCHAR(60) NOT NULL, modelo NVARCHAR(60) NOT NULL,
    protocolo VARCHAR(12) NOT NULL CHECK (protocolo IN ('MODBUS_RTU','MODBUS_TCP','OTRO')),
    funciones_modbus VARCHAR(20) NULL, baudios INT NULL, paridad CHAR(1) NULL, notas NVARCHAR(300) NULL,
    activo BIT NOT NULL DEFAULT 1, CONSTRAINT UQ_ModInv UNIQUE (marca, modelo));
CREATE TABLE dbo.MapaRegistrosInversor (mapa_id INT IDENTITY CONSTRAINT PK_MapaReg PRIMARY KEY,
    modelo_inversor_id SMALLINT NOT NULL REFERENCES dbo.ModelosInversor,
    variable_id UNIQUEIDENTIFIER NOT NULL REFERENCES dbo.Variables (variable_id),
    registro VARCHAR(12) NOT NULL, registro_alto VARCHAR(12) NULL,
    tipo_dato VARCHAR(6) NOT NULL CHECK (tipo_dato IN ('UINT16','INT16','UINT32','BITS')),
    escala DECIMAL(12,6) NOT NULL DEFAULT 1, columna_lectura SYSNAME NULL,
    confirmado BIT NOT NULL DEFAULT 0, vigente_desde DATETIME2(0) NOT NULL, vigente_hasta DATETIME2(0) NULL);
CREATE UNIQUE INDEX UX_MapaReg_vigente ON dbo.MapaRegistrosInversor (modelo_inversor_id, variable_id) WHERE vigente_hasta IS NULL;
CREATE TABLE dbo.CodigosFallaInversor (codigo_falla_id SMALLINT IDENTITY CONSTRAINT PK_CodFalla PRIMARY KEY,
    modelo_inversor_id SMALLINT NOT NULL REFERENCES dbo.ModelosInversor, sigla VARCHAR(8) NOT NULL,
    descripcion NVARCHAR(200) NOT NULL,
    grupo VARCHAR(14) NOT NULL CHECK (grupo IN ('SOBRECORRIENTE','TENSION','TERMICA','SOBRECARGA','COMUNICACION','OTRA')),
    es_alarma BIT NOT NULL, valor_registro SMALLINT NULL,       -- número del registro de falla: se llena desde el manual
    CONSTRAINT UQ_CodFalla UNIQUE (modelo_inversor_id, sigla));
ALTER TABLE dbo.Inversores ADD inversor_num SMALLINT IDENTITY(1,1) NOT NULL CONSTRAINT UQ_Inv_num UNIQUE,
    modelo_inversor_id SMALLINT NULL CONSTRAINT FK_Inv_modelo REFERENCES dbo.ModelosInversor,
    corriente_nominal_ca SMALLINT NULL, corriente_motor_programada_ca SMALLINT NULL,
    direccion_modbus TINYINT NULL CONSTRAINT CK_Inv_modbus CHECK (direccion_modbus BETWEEN 1 AND 247),
    potencia_kw DECIMAL(6,2) NULL, firmware VARCHAR(20) NULL,
    motor_id UNIQUEIDENTIFIER NULL CONSTRAINT FK_Inv_motor REFERENCES dbo.Motores (motor_id);   -- [C] 05/12: inversor propio de un motor de tramo, sin toma (los tramos no tienen captura todavía)
-- relleno modelo_inversor_id = GA500 en los existentes; luego NOT NULL
-- Una sola verdad del mapa por modelo (revisión del 03/12): V012 ya tiene PerfilesRegistros (modelo_inversor en texto) y
-- PerfilRegistroVariables. Su contenido se copia a ModelosInversor / MapaRegistrosInversor (GA500 → modelo GA500; cada
-- variable → una fila del mapa), modelo_inversor_id se rellena desde Inversores.perfil_id, se quita FK_Inv_perfil y la columna
-- perfil_id, y las dos tablas se renombran a *_V012 (congeladas, solo lectura) con vistas de compatibilidad de igual nombre
EXEC sp_rename 'dbo.PerfilesRegistros', 'PerfilesRegistros_V012';
EXEC sp_rename 'dbo.PerfilRegistroVariables', 'PerfilRegistroVariables_V012';
CREATE VIEW dbo.PerfilesRegistros AS SELECT … FROM dbo.ModelosInversor;                  -- columnas de V012
CREATE VIEW dbo.PerfilRegistroVariables AS SELECT … FROM dbo.MapaRegistrosInversor WHERE vigente_hasta IS NULL;
ALTER TABLE dbo.PerfilesEquipo ADD motores_esperados TINYINT NOT NULL DEFAULT 1, sondas_esperadas TINYINT NOT NULL DEFAULT 1,
    tomas_esperadas TINYINT NOT NULL DEFAULT 1;
ALTER TABLE dbo.Equipos ADD equipo_num SMALLINT IDENTITY(1,1) NOT NULL CONSTRAINT UQ_Equipos_num UNIQUE,
    tiene_postdata BIT NOT NULL CONSTRAINT DF_EqCero_postdata DEFAULT 0;     -- perfil_id NOT NULL tras relleno
CREATE TABLE dbo.EquipoRolHistorial (rol_hist_id INT IDENTITY CONSTRAINT PK_EqRol PRIMARY KEY,
    equipo_id UNIQUEIDENTIFIER NOT NULL REFERENCES dbo.Equipos (equipo_id),
    rol VARCHAR(9) NOT NULL CHECK (rol IN ('PRINCIPAL','AUXILIAR','RESERVA')),
    principal_equipo_id UNIQUEIDENTIFIER NULL REFERENCES dbo.Equipos (equipo_id),
    linea_id UNIQUEIDENTIFIER NULL REFERENCES dbo.Lineas (linea_id),
    desde DATETIME2(3) NOT NULL, hasta DATETIME2(3) NULL, motivo NVARCHAR(300) NULL,
    usuario_id UNIQUEIDENTIFIER NULL, origen VARCHAR(10) NOT NULL DEFAULT 'MANUAL',
    CONSTRAINT CK_EqRol_aux CHECK ((rol = 'AUXILIAR' AND principal_equipo_id IS NOT NULL) OR (rol <> 'AUXILIAR' AND principal_equipo_id IS NULL)),
    CONSTRAINT CK_EqRol_fechas CHECK (hasta IS NULL OR hasta > desde));
CREATE UNIQUE INDEX UX_EqRol_vigente ON dbo.EquipoRolHistorial (equipo_id) WHERE hasta IS NULL;
ALTER TABLE dbo.Motores ADD
    funcion_motor_id SMALLINT NULL CONSTRAINT FK_Motores_funcion REFERENCES dbo.FuncionesMotor,   -- relleno BOMBA; NOT NULL
    tiene_reductor BIT NOT NULL CONSTRAINT DF_Motores_reductor DEFAULT 0,
    corriente_nominal_a DECIMAL(6,2) NULL, voltaje_nominal_v SMALLINT NULL, frecuencia_nominal_hz DECIMAL(4,1) NULL,
    polos TINYINT NULL, factor_potencia DECIMAL(3,2) NULL, eficiencia_pct DECIMAL(4,1) NULL, factor_servicio DECIMAL(3,2) NULL,
    placa_verificada BIT NOT NULL CONSTRAINT DF_Motores_placa DEFAULT 0,
    CONSTRAINT CK_Motores_placa CHECK (placa_verificada = 0 OR corriente_nominal_a IS NOT NULL);
ALTER TABLE dbo.EquipoMotorHistorial ADD funcion_motor_id SMALLINT NULL CONSTRAINT FK_EMHist_funcion REFERENCES dbo.FuncionesMotor;
CREATE UNIQUE INDEX UX_EMHist_equipo_funcion ON dbo.EquipoMotorHistorial (equipo_id, funcion_motor_id) WHERE fecha_fin IS NULL;
ALTER TABLE dbo.AsignacionSondaCero ADD funcion_motor_id SMALLINT NULL CONSTRAINT FK_AsigSC_funcion REFERENCES dbo.FuncionesMotor;
-- relleno BOMBA en ambas; luego NOT NULL
DROP INDEX UX_AsigSC_cero_abierta ON dbo.AsignacionSondaCero;
CREATE UNIQUE INDEX UX_AsigSC_equipo_funcion_abierta ON dbo.AsignacionSondaCero (equipo_id, funcion_motor_id) WHERE hasta IS NULL;
ALTER TABLE dbo.TomaInversorHistorial ADD motor_id UNIQUEIDENTIFIER NULL CONSTRAINT FK_TomaInv_motor REFERENCES dbo.Motores (motor_id);
DROP INDEX UX_TomaInv_cero_abierto ON dbo.TomaInversorHistorial;
CREATE UNIQUE INDEX UX_TomaInv_equipo_motor_abierto ON dbo.TomaInversorHistorial (equipo_id, motor_id)
    WHERE hasta IS NULL AND equipo_id IS NOT NULL;            -- un CERO doble ocupa dos tomas; un fijo, la suya para siempre
CREATE TABLE dbo.TiposComponente (tipo_componente_id SMALLINT IDENTITY CONSTRAINT PK_TipComp PRIMARY KEY,
    codigo VARCHAR(30) NOT NULL CONSTRAINT UQ_TipComp_codigo UNIQUE, nombre NVARCHAR(100) NOT NULL,
    es_serializado BIT NOT NULL DEFAULT 0, tipo_equipo_id SMALLINT NULL REFERENCES dbo.TiposEquipo (tipo_equipo_num),
    perfil_id UNIQUEIDENTIFIER NULL REFERENCES dbo.PerfilesEquipo);       -- NULL = aplica a todos [C]
CREATE TABLE dbo.Componentes (componente_id INT IDENTITY CONSTRAINT PK_Componentes PRIMARY KEY,
    tipo_componente_id SMALLINT NOT NULL REFERENCES dbo.TiposComponente, serie VARCHAR(50) NULL, descripcion NVARCHAR(200) NULL,
    estado VARCHAR(6) NOT NULL DEFAULT 'ACTIVO' CHECK (estado IN ('ACTIVO','BAJA')), creado_en DATETIME2(3) NOT NULL DEFAULT SYSUTCDATETIME());
CREATE TABLE dbo.EquipoComponenteHistorial (hist_id INT IDENTITY CONSTRAINT PK_EqComp PRIMARY KEY,
    equipo_id UNIQUEIDENTIFIER NOT NULL REFERENCES dbo.Equipos, componente_id INT NOT NULL REFERENCES dbo.Componentes,
    desde DATETIME2(3) NOT NULL, hasta DATETIME2(3) NULL, motivo NVARCHAR(300) NULL, intervencion_id UNIQUEIDENTIFIER NULL,
    CHECK (hasta IS NULL OR hasta > desde));
CREATE UNIQUE INDEX UX_EqComp_vigente ON dbo.EquipoComponenteHistorial (componente_id) WHERE hasta IS NULL;
-- triggers no-borrar en EquipoRolHistorial, EquipoComponenteHistorial y MapaRegistrosInversor
```

**Semilla:** `TiposEquipo` `CERO` (móvil, con roles) y `MOTOR_TRAMO_CORREA` (fijo, sin roles); `FuncionesMotor` BOMBA y AGITADOR
(CERO) y TRACCION_CORREA (tramo); perfil `MOTOR_TRAMO` (1/1/1). Los tipos, funciones y perfiles del tramo se **siembran y se usan** en el minado (05/12).
`ModelosInversor`: Yaskawa GA500 (MODBUS_RTU, funciones 03/08/10) y «Por confirmar» (agitador). Mapa del GA500
con los registros del estudio de F03 (diccionario §5) con `confirmado = 0` hasta la prueba de banco; U1-01 = 0040 marcado
«propuesto, no está en F03». `CodigosFallaInversor` del GA500: oC, ov, Uv, oH1, oL1, oL2, LF, PF con `valor_registro` NULL.
Perfiles `CERO_SIMPLE` (1/1/1) y `CERO_DOBLE` (2/2/2); los 70 CEROS en SIMPLE; motores actuales `funcion = BOMBA`; rol
`RESERVA` abierto para los CEROS sin toma; 17 `TiposComponente` del CERO más `MOTOR_TRACCION`, `REDUCTOR_TRAMO` y **`POSTDATA`**
(filtro + sensor de volumen; el PLC del postdata ajusta la frecuencia; diccionario §14.5).
**Agregado C3-14 (placas de los motores):**

```sql
IF COL_LENGTH('dbo.Motores','conexion') IS NULL
ALTER TABLE dbo.Motores ADD conexion VARCHAR(4) NULL CONSTRAINT CK_Motores_conexion CHECK (conexion IN ('Y','D','D_Y')),   -- 'Y' estrella, 'D' triángulo (Δ), 'D_Y' doble sin definir (05/12: antes ESTRELLA/DELTA/DELTA_Y)
    regimen_alterno_json NVARCHAR(600) NULL;   -- la placa trae otros regímenes (conexión Δ y 50 Hz); Cemer: {"D":{"v":275,"a":4.3},"50":{"kw":1.1,"v":[230,400],"a":[4.6,2.7],"rpm":1400,"ef":75}}
IF COL_LENGTH('dbo.Motores','marca') IS NULL
ALTER TABLE dbo.Motores ADD marca NVARCHAR(40) NULL, modelo NVARCHAR(40) NULL,  -- clave del MERGE de la semilla
    potencia_kw DECIMAL(6,2) NULL,              -- 1,32 (Cemer) / 0,55 (Techtop), régimen de 60 Hz
    corriente_nominal_alt_a DECIMAL(6,2) NULL,  -- corriente de la otra conexión (Cemer Δ 4,3 A; Techtop Δ 220 V 2,71 A)
    voltaje_trabajo_v SMALLINT NULL;            -- decisión 90 (05/12): tensión de trabajo en planta, 440 V en los dos motores
-- Agregado 05/12 (resto de la placa, N20); todo NULL salvo lo que trae la placa
IF COL_LENGTH('dbo.Motores','rpm_nominal') IS NULL
ALTER TABLE dbo.Motores ADD rpm_nominal SMALLINT NULL, clase_eficiencia VARCHAR(4) NULL,        -- IE1 / IE3
    montaje VARCHAR(12) NULL,                                                                   -- VERTICAL / IM_B5
    ip VARCHAR(4) NULL, clase_aislamiento CHAR(1) NULL, servicio VARCHAR(8) NULL,               -- IP55, F, S3-75% / S1
    rodamiento_de VARCHAR(20) NULL, rodamiento_nde VARCHAR(20) NULL, peso_kg DECIMAL(5,1) NULL, fabricado VARCHAR(7) NULL;   -- 'aaaa-mm'
```

Semilla (`MERGE` por marca + modelo, `placa_verificada = 1`, `funcion_motor_id` según la función; valores **leídos de las fotos**,
`placas_motores/placa_01` y `placa_02`; `placa_03` y `placa_04` son fotos de planta, no placas):
- **Cemer IE1-MSE90S-4** (BOMBA, vertical; **el mismo** en `CERO_SIMPLE` y en `CERO_DOBLE`). **Decisión 81 (05/12): trabaja en estrella
  480 V, 60 Hz** → `conexion = 'Y'`, `voltaje_nominal_v = 480` (placa), `voltaje_trabajo_v = 440` (decisión 90; a 440 V ≈ 2,7 A reales), `corriente_nominal_a = 2,5`, `corriente_nominal_alt_a = 4,3`,
  `potencia_kw = 1,32`, `frecuencia_nominal_hz = 60`, `rpm_nominal = 1680`, `polos = 4`, `factor_potencia = 0,79`, `eficiencia_pct = 81,5`,
  `factor_servicio` NULL (la placa no lo trae), `clase_eficiencia = 'IE1'`, `montaje = 'VERTICAL'`, `ip = 'IP55'`, `clase_aislamiento = 'F'`,
  `servicio = 'S3-75%'`, `rodamiento_de = rodamiento_nde = '6205 2RS C3'`. `regimen_alterno_json`: conexión Δ **275 V / 4,3 A** y régimen de
  **50 Hz** (1,1 kW, 230/400 V, 4,6/2,7 A, 1400 min⁻¹, 75 %).
- **Techtop T713-4** (AGITADOR, horizontal con reductor, brida IM B5; **solo `CERO_DOBLE`**): `potencia_kw = 0,55` (0,75 HP), `tiene_reductor = 1`,
  `voltaje_nominal_v = 440`, `voltaje_trabajo_v = 440`, `corriente_nominal_a = 1,49`, `corriente_nominal_alt_a = 2,71` (Δ 220 V), `conexion = 'Y'` (**decisión 90**: trabaja en estrella a 440 V; fila 260/440 de la placa; reemplaza el provisional `D` 220 V; editable desde Administración › Tablas), `frecuencia_nominal_hz = 60`, `rpm_nominal = 1715`, `factor_potencia = 0,66`,
  `eficiencia_pct = 81,1`, `factor_servicio = 1,0`, `clase_eficiencia = 'IE3'`, `montaje = 'IM_B5'`, `ip = 'IP55'`, `clase_aislamiento = 'F'`,
  `servicio = 'S1'`, `rodamiento_de = rodamiento_nde = '6202 2RZ C3'`, `peso_kg = 8,2`, `fabricado = '2023-03'`; `regimen_alterno_json`: 230/400 V y
  260/440 V, ambos 2,58/1,49 A.
- La semilla se aplica con `UPDATE` a **todos los motores de su función** (todo motor BOMBA = Cemer; todo AGITADOR = Techtop); los motores nuevos que
  cree el minado o la consola nacen con esos valores. El C3 deja de decir «placa pendiente de fotos».
**Procedimientos:** `sp_vx_inversor_registrar` (modelo), `sp_vx_inversor_asignar_toma` (motor), `sp_vx_sonda_asignar`
(posición; AGITADOR solo en CERO_DOBLE), `sp_vx_toma_configurar`; nuevos `sp_vx_tipo_equipo_guardar`, `sp_vx_funcion_motor_guardar`, `sp_vx_equipo_guardar`,
`sp_vx_modelo_inversor_guardar` y `sp_vx_mapa_registros_guardar`. Los procedimientos que hoy leen `EquiposCero` siguen
funcionando con la vista y se pasan a `Equipos` uno a uno.
El firmware lee el mapa del modelo desde la consola (programación del ESP32, F03 Etapa 8).
**Reversa (16):** quitar de `Motores` las columnas de C3-14 y de la placa completa (`conexion`, `regimen_alterno_json`, `marca`, `modelo`, `potencia_kw`, `corriente_nominal_alt_a`, `rpm_nominal`, `clase_eficiencia`, `montaje`, `ip`, `clase_aislamiento`, `servicio`, `rodamiento_de`, `rodamiento_nde`, `peso_kg`, `fabricado`) y los valores de placa sembrados; `Inversores.motor_id`; de `TiposEquipo` quitar `tipo_equipo_num`, `es_movil`, `usa_roles`, `prefijo_codigo` (la tabla **no** se borra: viene de V002); DROP de la vista `EquiposCero` y renombrar `Equipos` → `EquiposCero` (solo si no hay equipos de otro
tipo; si los hay, respaldo); DROP de las vistas `PerfilesRegistros`/`PerfilRegistroVariables`, renombrar las `*_V012` a su
nombre, devolver `Inversores.perfil_id` y su FK; DROP de las 9 tablas nuevas (sin `TiposEquipo`, que existe desde V002) y de las columnas; recrear `UX_AsigSC_cero_abierta` y `UX_TomaInv_cero_abierto`
(falla a propósito si hay un CERO con dos sondas o dos tomas abiertas: cerrarlas antes).
**Minado:** llena modelos y mapa; perfil con **segunda toma y segundo inversor** en los dobles (agitador con GA500, decisión 8); roles
(PRINCIPAL/AUXILIAR en tomas, 10 RESERVA); segunda sonda en los dobles; **placas completas** (todo BOMBA = Cemer, todo AGITADOR = Techtop,
`placa_verificada = 1`); **postdata** (`Equipos.tiene_postdata = 1` y la pieza `POSTDATA` en `EquipoComponenteHistorial` para un subconjunto
de CEROS, supuesto de la demo: los 24 dobles); y, **solo como tablas** (decisión 82): **120 motores de tramo** (`Equipos` tipo `MOTOR_TRAMO_CORREA`
con `tramo_id`, perfil `MOTOR_TRAMO`, `EquipoMotorHistorial` con `TRACCION_CORREA`), cada uno con su **inversor** GA500 (`Inversores.motor_id`,
sin toma ni caja) y su **sonda** (`Sondas` + `AsignacionSondaCero` con `TRACCION_CORREA`). La placa de esos motores es **supuesta de la demo**
(`placa_verificada = 0`, editable), porque no hay fotos de motores de tramo. `TomaInversorHistorial` de tramo queda para cuando haya captura de tramos.
**Tomas y dobles (corregido el 03/12 con la respuesta del usuario):** la planta tiene **10 cajas por línea y
2 tomas por caja = 20 tomas por línea, 120 en las 6 líneas** (es lo que ya crea V012: 60 cajas, 120 tomas). Un CERO doble
ocupa 2 tomas. La proporción de dobles **no es un supuesto de diseño**: cambia con el mercado y la planta y es un dato que se
configura en la consola (perfil de cada CERO). **Dato de prueba del minado:** 70 CEROS, 60 en toma y 10 en RESERVA; 24 dobles
y 36 simples = 84 tomas ocupadas de 120 (36 libres para intercambios y apagados), es decir 14 tomas ocupadas por línea activa
en promedio. Cabe con holgura; con 120 tomas caben hasta 60 dobles.

## V019__variables_parametros_umbrales_vigencia_y_correcciones.sql

**Propósito:** describir cada variable, retirar la vibración, guardar el historial de parámetros, umbrales por modelo de
inversor y por inversor, y corregir los valores incoherentes.

```sql
ALTER TABLE dbo.Variables ADD variable_num SMALLINT IDENTITY(1,1) NOT NULL CONSTRAINT UQ_Var_num UNIQUE,
    fuente VARCHAR(10) NULL, alcance VARCHAR(6) NULL,
    es_acumulador BIT NOT NULL CONSTRAINT DF_Var_acum DEFAULT 0, es_estimada BIT NOT NULL CONSTRAINT DF_Var_estim DEFAULT 0,
    columna_lectura SYSNAME NULL, escala DECIMAL(9,6) NOT NULL CONSTRAINT DF_Var_escala DEFAULT 1;
-- relleno; fuente y alcance NOT NULL con CHECK (fuente IN ('INVERSOR','SONDA','NODO','MANUAL','CALCULADO'))
CREATE TABLE dbo.ParametrosHistorial (param_hist_id INT IDENTITY CONSTRAINT PK_ParamHist PRIMARY KEY,
    clave VARCHAR(80) NOT NULL,
    ambito VARCHAR(16) NOT NULL CHECK (ambito IN ('GLOBAL','PLANTA','LINEA','TIPO_EQUIPO','EQUIPO','MODELO_INVERSOR','INVERSOR','VARIABLE','NODO')),
    ambito_id VARCHAR(40) NULL, valor NVARCHAR(500) NOT NULL,
    vigente_desde DATETIME2(3) NOT NULL, vigente_hasta DATETIME2(3) NULL,
    cambiado_por UNIQUEIDENTIFIER NULL, motivo NVARCHAR(300) NULL,
    CHECK (vigente_hasta IS NULL OR vigente_hasta > vigente_desde));
CREATE UNIQUE INDEX UX_ParamHist_vigente ON dbo.ParametrosHistorial (clave, ambito, ambito_id) WHERE vigente_hasta IS NULL;
CREATE TABLE dbo.UmbralesInversor (umbral_id INT IDENTITY CONSTRAINT PK_UmbInv PRIMARY KEY,
    ambito VARCHAR(8) NOT NULL CHECK (ambito IN ('MODELO','INVERSOR')),
    modelo_inversor_id SMALLINT NULL REFERENCES dbo.ModelosInversor, inversor_id UNIQUEIDENTIFIER NULL REFERENCES dbo.Inversores,
    variable_id UNIQUEIDENTIFIER NOT NULL REFERENCES dbo.Variables,
    umbral_min DECIMAL(18,6) NULL, umbral_max DECIMAL(18,6) NULL, habilitado BIT NOT NULL DEFAULT 1,
    umbral_paro DECIMAL(18,6) NULL, histeresis DECIMAL(18,6) NULL,  -- C3 (Administración › Configuración › Umbrales); NULL = solo aviso
    vigente_desde DATETIME2(3) NOT NULL, vigente_hasta DATETIME2(3) NULL, cambiado_por UNIQUEIDENTIFIER NULL, motivo NVARCHAR(300) NULL,
    CONSTRAINT CK_UmbInv_ambito CHECK ((ambito = 'MODELO' AND modelo_inversor_id IS NOT NULL AND inversor_id IS NULL)
                                    OR (ambito = 'INVERSOR' AND inversor_id IS NOT NULL AND modelo_inversor_id IS NULL)),
    CONSTRAINT CK_UmbInv_rango CHECK (umbral_min IS NULL OR umbral_max IS NULL OR umbral_min <= umbral_max));
CREATE UNIQUE INDEX UX_UmbInv_vigente ON dbo.UmbralesInversor (ambito, modelo_inversor_id, inversor_id, variable_id) WHERE vigente_hasta IS NULL;
-- función fn_vx_parametro(@clave, @ambito, @ambito_id, @instante) y fn_vx_umbral(@inversor_id, @variable_id, @instante)
-- (precedencia INVERSOR > MODELO > ConfiguracionVariables); triggers no-borrar
```

**Semilla y correcciones:** variables del diccionario §5; **`FRECUENCIA_RED` se renombra `FRECUENCIA_SALIDA`** (mismo
`variable_id`); `VIBRACION_MOT` y `RPM_MOTOR` → `DESHABILITADA` (`NIVEL_BATERIA` solo para el piloto, C3-12), `ConfiguracionVariables (VIBRACION_MOT,
HABILITADO) = 0`; `OPCION_CAPTURA` A → **B**; `INTERVALO_REGISTRO_MIN` 1 → **5**; `HORAS_CICLO_OBJETIVO` 720 → **2160**
(PROVISIONAL); `TOLERANCIA_HUECO_MIN` 30 con descripción «hueco = SIN_SENAL»; `UMBRAL_ACTUALIDAD_MIN` 6 → 12 **[C]**;
`VOLTAJE_MOTOR.NOMINAL` 440 → NULL; `CORRIENTE_CERO_MAX` solo piloto; `BALIZA_PILA_AVISO_PCT` nueva para la baliza (`BATERIA_AVISO_PCT = 30` se conserva); claves nuevas
del diccionario §14.11. Copia de todos los parámetros a `ParametrosHistorial` con `vigente_desde = 2026-07-01`. `UmbralesInversor`
vacía (los umbrales actuales por variable siguen en `ConfiguracionVariables`).
**Agregado C3-17 y C3-12/13 (parámetros):** el CHECK de `ParametrosHistorial.ambito` admite también `'NODO'` (programar un ESP32
desde la consola, `ambito_id` = `Nodos.nodo_num`; la OTA queda en S12). Semilla idempotente (`ParametrosHistorial`, ámbito GLOBAL,
`vigente_desde = 2026-07-01`, editables y con historial):

| Clave | Valor | Uso en el C3 |
|---|---|---|
| `RSSI_DEBIL_DBM` | −75 | «señal débil» y «ventanas < −75» de Red y nodos |
| `RSSI_META_DBM` | −67 | meta de señal (sugerencia «Repotenciar») |
| `BATERIA_AVISO_PCT` | 30 | aviso de batería del prototipo; **se conserva** además de `BALIZA_PILA_AVISO_PCT` |
| `PREVENTIVO_TOLERANCIA_DIAS` | 7 | días de tolerancia para «preventivo a tiempo» (B3) |
| `IVA_PCT` | 19 | rótulo «sin IVA · IVA 19 %» de Precios |
| `HORAS_CICLO_OBJETIVO` | 2160 | plan por horas = 90 d × 24 h (SAP cada 3 meses calendario); **no** 1.500 |

`NIVEL_BATERIA` **no** se deshabilita del todo: queda habilitada solo para `Nodos.tipo = PILOTO` (el anillo BATERÍA del C3 es del
L1-C01; «no aplica» en los demás). El CHECK de `ambito` se recrea con `DROP CONSTRAINT IF EXISTS` + `ADD`.
**Procedimientos:** cada `sp_vx_*_cambiar` cierra la fila vigente y abre otra en la misma transacción que la `Auditoria`;
nuevo `sp_vx_umbral_inversor_guardar`.
**Reversa (17):** quitar las claves `RSSI_*`, devolver el CHECK de `ambito` sin `'NODO'`, restaurar los valores anteriores, devolver el nombre `FRECUENCIA_RED`, DROP de las 2 tablas y de las columnas.
**Minado:** llena; un cambio de umbral a mitad de noviembre para probar la vigencia; **un cambio de intervalo de envío en un nodo**
(`ParametrosHistorial`, ámbito `NODO`, `ambito_id` = `nodo_num`: el caso «Programar nodo» de Red y nodos, 05/12).

## V020__lecturas_inversor_y_nodo_cada_5min.sql

**Propósito:** lecturas por toma y por nodo cada 5 min con magnitudes neutrales a la marca; reemplaza `RecepcionLotes` y
`LecturasToma`; JSON crudo comprimido 14 días.

```sql
CREATE TABLE dbo.LecturasInversor5min (
    instante DATETIME2(0) NOT NULL,
    toma_num SMALLINT NOT NULL REFERENCES dbo.Tomas (toma_num),
    inversor_num SMALLINT NOT NULL REFERENCES dbo.Inversores (inversor_num),
    equipo_num SMALLINT NULL REFERENCES dbo.Equipos (equipo_num),
    seg_marcha SMALLINT NOT NULL, arranques TINYINT NOT NULL, muestras SMALLINT NOT NULL,
    estado_bits TINYINT NOT NULL, falla_bits SMALLINT NULL,
    frec_ref_chz SMALLINT NULL, frec_prom_chz SMALLINT NULL, frec_min_chz SMALLINT NULL, frec_max_chz SMALLINT NULL,
    frec_cambios TINYINT NOT NULL DEFAULT 0,
    corr_prom_ca SMALLINT NULL, corr_min_ca SMALLINT NULL, corr_max_ca SMALLINT NULL, corr_desv_ca SMALLINT NULL,
    corr_pico_arranque_ca SMALLINT NULL, volt_sal_prom_dv SMALLINT NULL, bus_dc_prom_v SMALLINT NULL, bus_dc_min_v SMALLINT NULL,
    pot_prom_w SMALLINT NULL, pot_max_w SMALLINT NULL, par_prom_dpct SMALLINT NULL, sobrecarga_max_dpct SMALLINT NULL,
    energia_wh SMALLINT NULL, kwh_contador_dkwh INT NULL, horas_oper_contador INT NULL, horas_vent_contador INT NULL,
    arranques_contador INT NULL, t_disipador_max_c TINYINT NULL, falla_codigo SMALLINT NULL, alarma_codigo SMALLINT NULL,
    temp_motor_prom_dc SMALLINT NULL, temp_motor_max_dc SMALLINT NULL,
    anomalia_idx_m SMALLINT NULL, atraso_min SMALLINT NOT NULL, calidad TINYINT NOT NULL, origen TINYINT NOT NULL,
    CONSTRAINT PK_LectInv5 PRIMARY KEY CLUSTERED (instante, toma_num) WITH (DATA_COMPRESSION = PAGE),
    CONSTRAINT CK_LectInv5_seg CHECK (seg_marcha BETWEEN 0 AND 300),
    CONSTRAINT CK_LectInv5_5min CHECK (DATEPART(SECOND, instante) = 0 AND DATEPART(MINUTE, instante) % 5 = 0),
    CONSTRAINT CK_LectInv5_origen CHECK (origen IN (1,2)));
CREATE INDEX IX_LectInv5_toma ON dbo.LecturasInversor5min (toma_num, instante) WITH (DATA_COMPRESSION = PAGE);
CREATE INDEX IX_LectInv5_equipo ON dbo.LecturasInversor5min (equipo_num, instante) INCLUDE (seg_marcha, energia_wh)
    WHERE equipo_num IS NOT NULL WITH (DATA_COMPRESSION = PAGE);
CREATE TABLE dbo.LecturasInversorExtra (instante DATETIME2(0) NOT NULL, toma_num SMALLINT NOT NULL,
    variable_num SMALLINT NOT NULL REFERENCES dbo.Variables (variable_num),
    valor_prom REAL NULL, valor_min REAL NULL, valor_max REAL NULL, origen TINYINT NOT NULL CHECK (origen IN (1,2)),
    CONSTRAINT PK_LectInvExtra PRIMARY KEY CLUSTERED (instante, toma_num, variable_num) WITH (DATA_COMPRESSION = PAGE));
CREATE TABLE dbo.LecturasNodo5min (
    instante DATETIME2(0) NOT NULL, nodo_num SMALLINT NOT NULL REFERENCES dbo.Nodos (nodo_num),
    recibido_en DATETIME2(0) NOT NULL, rssi_prom_dbm SMALLINT NULL, rssi_min_dbm SMALLINT NULL, bssid BINARY(6) NULL,
    canal TINYINT NULL, reconexiones TINYINT NOT NULL DEFAULT 0, seg_sin_red SMALLINT NOT NULL DEFAULT 0,
    causa_reinicio TINYINT NULL, uptime_s INT NOT NULL, cola SMALLINT NOT NULL DEFAULT 0, modbus_errores SMALLINT NOT NULL DEFAULT 0,
    latencia_ms SMALLINT NULL, heap_libre_kb SMALLINT NULL, t_nodo_c TINYINT NULL, v_alim_mv SMALLINT NULL, origen TINYINT NOT NULL,
    CONSTRAINT PK_LectNodo5 PRIMARY KEY CLUSTERED (instante, nodo_num) WITH (DATA_COMPRESSION = PAGE),
    CONSTRAINT CK_LectNodo5_rssi CHECK (rssi_prom_dbm IS NULL OR rssi_prom_dbm BETWEEN -120 AND 0),
    CONSTRAINT CK_LectNodo5_origen CHECK (origen IN (1,2)));
CREATE INDEX IX_LectNodo5_recibido ON dbo.LecturasNodo5min (nodo_num, recibido_en) WITH (DATA_COMPRESSION = PAGE);
ALTER TABLE dbo.RegistrosOriginales ADD payload_comprimido VARBINARY(MAX) NULL;   -- COMPRESS(); raw_payload NULL en filas nuevas
-- trigger TR_LectInv_EstadoPendiente (equivalente al de Mediciones, por equipo_num)
-- vistas vw_LecturasInversor (unidades reales y GUID) y vw_MedicionesUnificadas (Mediciones ∪ despivote de la tabla ancha)
```

**Agregado C3-12 (batería del prototipo):** `IF COL_LENGTH('dbo.LecturasNodo5min','bateria_pct') IS NULL ALTER TABLE
dbo.LecturasNodo5min ADD bateria_pct TINYINT NULL CONSTRAINT CK_LectNodo5_bat CHECK (bateria_pct BETWEEN 0 AND 100)`; solo la llena el
nodo piloto L1-C01 (NULL en los demás; 1 byte por fila, sin cambio apreciable de volumen).
**Procedimientos:** `sp_vx_captura_lote_recibir` acepta el formato por toma (`@nodo_mac`, lecturas por toma ya convertidas
según el mapa del modelo, eventos, salud del nodo); el piloto sigue en `Mediciones`. `sp_vx_estados_recalcular`,
`sp_vx_tendencia_variable`, `sp_vx_get_horas_motor` y producción cambian su `FROM` a `vw_MedicionesUnificadas`.
`sp_vx_purga_ejecutar` borra el JSON crudo de más de `CRUDO_RETENCION_DIAS` (14).
**Reversa (18):** DROP de vistas, trigger y 3 tablas; quitar `payload_comprimido`; procedimientos a su versión de git.
**Minado:** **llena, mes a mes** (tabla principal), desde la activación escalonada de cada caja; `LecturasInversorExtra` vacía.
`LecturasNodo5min` lleva también el diagnóstico (`canal`, `heap_libre_kb`, `t_nodo_c`, `latencia_ms`) y `v_alim_mv`, que es **supuesto de la
demo** (decisión 87: medirlo exige un divisor de tensión en el hardware, sin decidir); `bateria_pct` solo del nodo piloto. **Los 120 motores de tramo
no escriben lecturas** (decisión 82: solo tablas), así que el volumen de 5 min no cambia.

## V021__sesiones_marcha_y_eventos_inversor.sql

**Propósito:** una sola verdad de marcha por toma, con sus totales; arranques con pico, cambios de frecuencia del operario,
fallas y alarmas. Sobreviven al cierre mensual.

```sql
CREATE TABLE dbo.SesionesMarcha (sesion_id BIGINT IDENTITY CONSTRAINT PK_SesMar PRIMARY KEY,
    toma_num SMALLINT NOT NULL, inversor_num SMALLINT NOT NULL, motor_id UNIQUEIDENTIFIER NULL,
    inicio DATETIME2(0) NOT NULL, fin DATETIME2(0) NULL, ultima_lectura DATETIME2(0) NOT NULL,
    estado VARCHAR(16) NOT NULL CHECK (estado IN ('ABIERTA','ASIGNADA','HUERFANA','ASOCIADA_A_MANO','DESCARTADA')),
    equipo_num SMALLINT NULL, sonda_id UNIQUEIDENTIFIER NULL,
    seg_marcha INT NOT NULL DEFAULT 0, kwh DECIMAL(10,3) NOT NULL DEFAULT 0, arranques SMALLINT NOT NULL DEFAULT 0,
    arranque_pico_ca SMALLINT NULL, frec_prom_chz SMALLINT NULL, frec_cambios SMALLINT NOT NULL DEFAULT 0,
    temp_motor_max_dc SMALLINT NULL, rol_cero VARCHAR(9) NULL,
    fin_motivo VARCHAR(12) NULL CHECK (fin_motivo IN ('PARADA','FALLA','CORTE','SIN_SENAL','DESCONEXION')),
    paro_id BIGINT NULL, asociada_por UNIQUEIDENTIFIER NULL, asociada_nota NVARCHAR(300) NULL,
    origen VARCHAR(10) NOT NULL DEFAULT 'CAPTURA',
    CONSTRAINT CK_SesMar_dueno CHECK (estado NOT IN ('ASIGNADA','ASOCIADA_A_MANO') OR equipo_num IS NOT NULL),
    CONSTRAINT CK_SesMar_fin CHECK (fin IS NULL OR fin >= inicio));
CREATE UNIQUE INDEX UX_SesMar_toma_abierta ON dbo.SesionesMarcha (toma_num) WHERE fin IS NULL;
CREATE INDEX IX_SesMar_estado ON dbo.SesionesMarcha (estado, inicio DESC);
CREATE INDEX IX_SesMar_equipo ON dbo.SesionesMarcha (equipo_num, inicio) WHERE equipo_num IS NOT NULL;
CREATE TABLE dbo.EventosInversor (evento_id BIGINT IDENTITY CONSTRAINT PK_EvInv PRIMARY KEY NONCLUSTERED,
    toma_num SMALLINT NOT NULL, inversor_num SMALLINT NOT NULL, equipo_num SMALLINT NULL, instante DATETIME2(1) NOT NULL,
    tipo VARCHAR(17) NOT NULL CHECK (tipo IN ('CAMBIO_FRECUENCIA','ARRANQUE','FALLA','ALARMA','REARME','SOBRECARGA')),
    valor_antes INT NULL, valor_despues INT NULL, codigo_falla_id SMALLINT NULL REFERENCES dbo.CodigosFallaInversor,
    fin DATETIME2(0) NULL,
    motivo_valor_id SMALLINT NULL REFERENCES dbo.CatalogosValores,   -- MOTIVO_OPERARIO (VISCOSIDAD, GRAMAJE, OTRO…); corregible en Bandeja
    origen_frecuencia VARCHAR(16) NOT NULL CONSTRAINT DF_EvInv_origfrec DEFAULT 'DESCONOCIDO'      -- 05/12: quién cambió la frecuencia
        CONSTRAINT CK_EvInv_origfrec CHECK (origen_frecuencia IN ('TECLADO_INVERSOR','PLC_POSTDATA','DESCONOCIDO')),
    caudal_lh DECIMAL(7,2) NULL,                                     -- 05/12: caudal del flujómetro (L/h); dato de posible adquisición, siempre NULL por ahora
    origen TINYINT NOT NULL CHECK (origen IN (1,2)),                 -- ojo: `origen` ya existe (1 CAPTURA / 2 MINADO); por eso la columna nueva es origen_frecuencia
    CONSTRAINT UQ_EvInv UNIQUE CLUSTERED (toma_num, instante, tipo));
CREATE INDEX IX_EvInv_equipo ON dbo.EventosInversor (equipo_num, instante) WHERE equipo_num IS NOT NULL;
-- triggers no-borrar; IntervalosFuncionamiento: INSTEAD OF INSERT que rechaza filas nuevas (congelada) + vista vw_IntervalosFuncionamiento
```

**Semilla:** `SESION_VENTANA_SONDA_MIN = 30`.
**Procedimientos:** `sp_vx_sesiones_revisar` (nuevo): abre, cierra y asigna sesiones; al asociar a mano hace
`UPDATE LecturasInversor5min SET equipo_num = … WHERE toma_num = … AND instante BETWEEN inicio AND fin` (no traslada filas);
solo se puede asociar a mano mientras el mes no esté purgado.
**Agregado C3-11 (resuelto de sesiones huérfanas):** `ALTER TABLE dbo.SesionesMarcha ADD causa_id SMALLINT NULL REFERENCES dbo.CausasParo
(causa_id), resuelto_por UNIQUEIDENTIFIER NULL, resuelto_en DATETIME2(0) NULL` (con `IF COL_LENGTH`); la columna `causa_id` se agrega al
final de V023, cuando `CausasParo` ya existe (se crea ahí la FK). Alimenta `vw_Bandeja` (V023).
**Reversa (19):** quitar `causa_id`, `resuelto_por`, `resuelto_en`, `EventosInversor.origen_frecuencia` y `caudal_lh`; DROP de las 2 tablas, la vista y el trigger de congelación.
**Minado:** llena (sesiones ASIGNADAS; ≈ 40 HUÉRFANAS en el último mes; 2–6 cambios de frecuencia por día y CERO en marcha, más
con postdata; arranques por sesión; fallas raras; Uv junto con los bajones). **Cambios de frecuencia (supuesto de la demo):** `motivo_valor_id` en
≈ 60 % de ellos (VISCOSIDAD, GRAMAJE, OTRO), `origen_frecuencia = 'DESCONOCIDO'` en todos (el GA500 aún no dice si la referencia vino del teclado o del
PLC; tarea del estudio del GA500) y `caudal_lh` NULL. **≈ 70 % de las huérfanas** quedan resueltas (`causa_id`, `resuelto_por`, `resuelto_en`).

## V022__interrupciones_energia_red_y_bajones_tension.sql (+ corrección de `sp_vx_estados_recalcular`)

**Propósito:** un solo dueño para cortes y falta de red, bajones de tensión vistos por el bus DC, **y que un hueco deje de
ser mantenimiento**.

```sql
CREATE TABLE dbo.InterrupcionesEnergiaRed (interrupcion_id BIGINT IDENTITY CONSTRAINT PK_Interr PRIMARY KEY,
    alcance VARCHAR(6) NOT NULL CHECK (alcance IN ('NODO','CAJA','LINEA','PLANTA')),
    clase VARCHAR(14) NOT NULL CHECK (clase IN ('RED_LOCAL','RED_TOTAL','ENERGIA_CAJA','ENERGIA_PLANTA','FALLA_NODO','SIN_DATOS')),
    planta_id UNIQUEIDENTIFIER NOT NULL, linea_id UNIQUEIDENTIFIER NULL, caja_id UNIQUEIDENTIFIER NULL, nodo_num SMALLINT NULL,
    inicio DATETIME2(3) NOT NULL, fin DATETIME2(3) NULL,
    duracion_min AS CAST(DATEDIFF(SECOND, inicio, fin) / 60.0 AS DECIMAL(10,1)) PERSISTED,
    nodos_afectados INT NOT NULL DEFAULT 1, tomas_en_marcha INT NOT NULL DEFAULT 0, lecturas_recuperadas INT NOT NULL DEFAULT 0,
    causa_reinicio TINYINT NULL,
    causa VARCHAR(16) NULL CHECK (causa IN ('RED_EXTERNA','INTERNA','GUARDAMOTOR_RIEL','GUARDAMOTOR_CAJA','WIFI_PLANTA','PROGRAMADA','DESCONOCIDA')),
    clasificado_por UNIQUEIDENTIFIER NULL, clasificado_en DATETIME2(3) NULL, nota NVARCHAR(500) NULL,
    origen VARCHAR(10) NOT NULL DEFAULT 'SISTEMA' CHECK (origen IN ('SISTEMA','MANUAL','MINADO')),
    CONSTRAINT CK_Interr_fin CHECK (fin IS NULL OR fin >= inicio),
    CONSTRAINT CK_Interr_coherencia CHECK (
           (alcance = 'PLANTA' AND clase IN ('ENERGIA_PLANTA','RED_TOTAL'))
        OR (alcance = 'CAJA'   AND caja_id IS NOT NULL AND clase IN ('ENERGIA_CAJA','SIN_DATOS'))
        OR (alcance = 'LINEA'  AND linea_id IS NOT NULL AND clase IN ('ENERGIA_CAJA','RED_LOCAL','SIN_DATOS'))
        OR (alcance = 'NODO'   AND nodo_num IS NOT NULL AND clase IN ('RED_LOCAL','FALLA_NODO','SIN_DATOS'))));
CREATE UNIQUE INDEX UX_Interr_nodo   ON dbo.InterrupcionesEnergiaRed (nodo_num, inicio) WHERE alcance = 'NODO';
CREATE UNIQUE INDEX UX_Interr_planta ON dbo.InterrupcionesEnergiaRed (planta_id, inicio) WHERE alcance = 'PLANTA';
CREATE INDEX IX_Interr_inicio ON dbo.InterrupcionesEnergiaRed (inicio, fin) INCLUDE (alcance, clase, caja_id);
CREATE TABLE dbo.EventosTension (evento_id BIGINT IDENTITY CONSTRAINT PK_EvTens PRIMARY KEY,
    alcance VARCHAR(6) NOT NULL CHECK (alcance IN ('TOMA','CAJA','LINEA','PLANTA')),
    planta_id UNIQUEIDENTIFIER NOT NULL, linea_id UNIQUEIDENTIFIER NULL, caja_id UNIQUEIDENTIFIER NULL, toma_num SMALLINT NULL,
    inicio DATETIME2(0) NOT NULL, fin DATETIME2(0) NULL, bus_dc_min_v SMALLINT NOT NULL, bus_dc_tipico_v SMALLINT NOT NULL,
    tomas_afectadas INT NOT NULL,
    origen_deteccion VARCHAR(12) NOT NULL CHECK (origen_deteccion IN ('ALARMA_UV','BUS_DC_BAJO','BROWNOUT_NODO')),
    origen VARCHAR(10) NOT NULL DEFAULT 'SISTEMA', CHECK (fin IS NULL OR fin >= inicio));
CREATE INDEX IX_EvTens_inicio ON dbo.EventosTension (inicio) INCLUDE (alcance, caja_id);
EXEC sp_rename 'dbo.CortesEnergia', 'CortesEnergia_V013';   -- sus filas se copian como PLANTA / ENERGIA_PLANTA
CREATE VIEW dbo.CortesEnergia AS SELECT … FROM dbo.InterrupcionesEnergiaRed WHERE clase = 'ENERGIA_PLANTA';  -- columnas de V013
```

**Reglas** (en `sp_vx_interrupciones_revisar`, nuevo; `sp_vx_cambios_estado_detectar` deja de escribir cortes):
- Hueco de un nodo > `SENAL_HUECO_INTERVALOS` × intervalo. Si ≥ `SENAL_TOTAL_PCT` % de los nodos callan → PLANTA:
  `ENERGIA_PLANTA` sin lecturas recuperadas, `RED_TOTAL` con ellas.
- Un nodo solo: con lecturas recuperadas → `RED_LOCAL`; sin lecturas, con `causa_reinicio` POWERON/BROWNOUT y vecinos vivos →
  `ENERGIA_CAJA` (varias cajas del mismo `guardamotor_riel` a la vez → una fila por caja con causa sugerida `GUARDAMOTOR_RIEL`);
  PANIC/WDT → `FALLA_NODO`; sin evidencia → `SIN_DATOS`.
- `EventosTension`: bus DC mínimo < `TENSION_BUS_DC_MIN_PCT` del típico, o alarma de baja tensión, en ≥ 1 toma; simultáneo en
  varias cajas se agrupa.

**Corrección de `R__sp_vx_estados_recalcular.sql`** (hoy, línea ≈ 266: `CASE WHEN hueco = 1 THEN 'MANTENIMIENTO'`; la decisión
del 29/11 de F02a nunca se aplicó):
- Un hueco > `TOLERANCIA_HUECO_MIN` **ya no es MANTENIMIENTO**: el tramo se marca `SIN_SENAL` (fuera de la dona de operación),
  no reinicia el ciclo y, si cae dentro de una `InterrupcionesEnergiaRed`, se rotula con su clase.
- `MANTENIMIENTO` solo con una `IntervencionesMantenimiento` que cubra el periodo o, cuando exista la baliza, con un
  `EventosPostura` ACOSTADO > `POSTURA_MANT_MIN` confirmado.
- Razón `'1 hueco > tolerancia'` → `'sin señal'`; la leyenda de la dona en el frontend se ajusta.

**Agregado C3-11 (resuelto):** `InterrupcionesEnergiaRed` y `EventosTension` reciben `causa_id SMALLINT NULL`, `resuelto_por UNIQUEIDENTIFIER NULL`,
`resuelto_en DATETIME2(0) NULL` (FK a `CausasParo` se agrega en V023 por orden de creación; `IF COL_LENGTH`). Un corte, falta de red o
bajón queda «resuelto» al anotarle causa.
**Reversa (20):** quitar las 3 columnas de C3-11; DROP de la vista; renombrar `CortesEnergia_V013` → `CortesEnergia`; DROP de las 2 tablas; procedimientos a su versión de git.
**Minado:** llena (red débil en las cajas acordadas, caídas totales, 3–4 cortes de planta en nov–dic, 2–4 disparos de guardamotor
del riel, bajones 1–3 por mes), generado por los procedimientos; **≈ 70 % de los cortes, caídas de red y bajones quedan resueltos con causa** (`causa_id`,
`resuelto_por`, `resuelto_en`), el resto queda en «Por revisar» de la Bandeja.

## V023__paros_causas_y_calendario_lineas.sql

**Propósito:** un vocabulario de causas (hoy hay tres), paros con alcance y rol, advertencias de posible sedimentación e indicios de falla y líneas apagadas por
programa que no son falla. Sin tabla de turnos (24/7).

```sql
CREATE TABLE dbo.CausasParo (causa_id SMALLINT IDENTITY CONSTRAINT PK_CausasParo PRIMARY KEY,
    codigo VARCHAR(30) NOT NULL CONSTRAINT UQ_CausasParo_codigo UNIQUE, nombre NVARCHAR(100) NOT NULL,
    grupo VARCHAR(14) NOT NULL CHECK (grupo IN ('PRODUCCION','CALIDAD','MANTENIMIENTO','FALLA','OPERACION','ENERGIA','PROGRAMA','PENDIENTE')),
    planificado BIT NOT NULL, es_falla BIT NOT NULL, firma NVARCHAR(300) NULL,
    activo BIT NOT NULL DEFAULT 1);   -- decisión 85 (05/12): `activo` nace aquí, donde se crea la tabla (no en V021); apaga una causa sin borrarla
CREATE TABLE dbo.Paros (paro_id BIGINT IDENTITY CONSTRAINT PK_Paros PRIMARY KEY,
    alcance VARCHAR(6) NOT NULL CHECK (alcance IN ('EQUIPO','TOMA','CAJA','TRAMO','LINEA','PLANTA')),
    planta_id UNIQUEIDENTIFIER NOT NULL, linea_id UNIQUEIDENTIFIER NULL, caja_id UNIQUEIDENTIFIER NULL,
    tramo_id INT NULL REFERENCES dbo.TramosLinea,
    toma_id UNIQUEIDENTIFIER NULL, equipo_id UNIQUEIDENTIFIER NULL,
    inicio DATETIME2(0) NOT NULL, fin DATETIME2(0) NULL, conectado BIT NOT NULL DEFAULT 0,
    rol_cero VARCHAR(9) NULL, detiene_linea BIT NOT NULL DEFAULT 0,
    estado VARCHAR(10) NOT NULL DEFAULT 'PROPUESTO' CHECK (estado IN ('PROPUESTO','CONFIRMADO','DESCARTADO')),
    causa_sugerida_id SMALLINT NULL REFERENCES dbo.CausasParo, puntaje_firma TINYINT NULL CHECK (puntaje_firma BETWEEN 0 AND 100),
    causa_id SMALLINT NULL REFERENCES dbo.CausasParo,
    desenlace_defecto CHAR(1) NULL CHECK (desenlace_defecto IN ('A','B','C')),
    sesion_id BIGINT NULL REFERENCES dbo.SesionesMarcha, interrupcion_id BIGINT NULL REFERENCES dbo.InterrupcionesEnergiaRed,
    intervencion_id UNIQUEIDENTIFIER NULL, cambio_id UNIQUEIDENTIFIER NULL,
    nota NVARCHAR(500) NULL, clasificado_por UNIQUEIDENTIFIER NULL, clasificado_en DATETIME2(3) NULL,
    origen VARCHAR(10) NOT NULL DEFAULT 'SISTEMA' CHECK (origen IN ('SISTEMA','MANUAL','MINADO')),
    CONSTRAINT CK_Paros_alcance CHECK ((alcance = 'EQUIPO' AND equipo_id IS NOT NULL) OR (alcance = 'TRAMO' AND tramo_id IS NOT NULL) OR (alcance = 'TOMA' AND toma_id IS NOT NULL)
        OR (alcance = 'CAJA' AND caja_id IS NOT NULL) OR (alcance = 'LINEA' AND linea_id IS NOT NULL) OR alcance = 'PLANTA'),
    CONSTRAINT CK_Paros_conf CHECK (estado <> 'CONFIRMADO' OR causa_id IS NOT NULL),
    CONSTRAINT CK_Paros_fin CHECK (fin IS NULL OR fin >= inicio));
CREATE INDEX IX_Paros_equipo ON dbo.Paros (equipo_id, inicio) WHERE equipo_id IS NOT NULL;
CREATE INDEX IX_Paros_pendientes ON dbo.Paros (estado, inicio DESC) WHERE estado = 'PROPUESTO';
CREATE TABLE dbo.CalendarioLineas (cal_id INT IDENTITY CONSTRAINT PK_CalLin PRIMARY KEY,
    linea_id UNIQUEIDENTIFIER NOT NULL REFERENCES dbo.Lineas, desde DATETIME2(0) NOT NULL, hasta DATETIME2(0) NULL,
    estado VARCHAR(16) NOT NULL CHECK (estado IN ('ACTIVA','APAGADA_PROGRAMA','PARO_PROGRAMADO')),
    motivo NVARCHAR(300) NULL, registrado_por UNIQUEIDENTIFIER NULL, origen VARCHAR(10) NOT NULL DEFAULT 'MANUAL',
    CHECK (hasta IS NULL OR hasta > desde));
CREATE UNIQUE INDEX UX_CalLin_vigente ON dbo.CalendarioLineas (linea_id) WHERE hasta IS NULL;
ALTER TABLE dbo.CambiosEstado ADD causa_id SMALLINT NULL REFERENCES dbo.CausasParo, paro_id BIGINT NULL REFERENCES dbo.Paros,
    advertencia_valor_id SMALLINT NULL REFERENCES dbo.CatalogosValores,   -- ADVERTENCIA: POSIBLE_SEDIMENTACION, PICO_VOLTAJE…
    refuerzos TINYINT NULL CHECK (refuerzos BETWEEN 0 AND 3), evento_id BIGINT NULL;   -- arranque que la originó
ALTER TABLE dbo.SesionesMarcha ADD CONSTRAINT FK_SesMar_paro FOREIGN KEY (paro_id) REFERENCES dbo.Paros (paro_id);
-- Marca «revisar antes de usar» (revisión del 03/12): un CERO sospechoso de sedimentación no vuelve a usarse sin revisión
ALTER TABLE dbo.Equipos ADD revisar_antes_uso BIT NOT NULL CONSTRAINT DF_Equipos_revisar DEFAULT 0,
    revisar_cambio_id UNIQUEIDENTIFIER NULL,          -- CambiosEstado con la advertencia que la encendió
    revisar_desde DATETIME2(0) NULL;
-- triggers no-borrar en Paros y CalendarioLineas; el sp valida que no se solapen periodos de una línea
```

**Advertencias, no diagnósticos (regla del usuario del 03/12; la misma en el diccionario §9 y §14.1 y en el charter D6):**
- **Posible sedimentación.** Si un motor venía en estado normal y al arrancar tiene un pico de corriente o par elevado
  (≥ `SEDIM_PICO_FACTOR` × su corriente típica de arranque; parámetro editable por modelo de inversor, inversor o equipo en
  `ParametrosHistorial`, 2,0 por defecto), `sp_vx_paros_revisar` registra un **cambio de estado con advertencia
  «POSIBLE_SEDIMENTACION»** en `CambiosEstado`. **No hay minutos de reposo previos** en la regla: el CERO puede usarse como
  tanque y conectarse solo para arrancar. Luego, las secuencias que la refuerzan suben `CambiosEstado.refuerzos` (0–3): pico
  seguido de desconexión o sonda retirada; apagado al poco tiempo (`SEDIM_DESCONEXION_MIN`–`MAX`, 30–40 min, editables);
  acostado (cuando haya baliza; un acostado tras pico y desconexión refuerza la advertencia, no se toma como mantenimiento).
- **Indicios de falla** (pico de voltaje o de bus DC, recalentamiento del motor, sobrecorriente): también son advertencias
  en `CambiosEstado` (`PICO_VOLTAJE`, `RECALENTAMIENTO`, `SOBRECORRIENTE`; catálogo `ADVERTENCIA` en `CatalogosValores`,
  ampliable), con los umbrales de `UmbralesInversor`.
- Ninguna advertencia es una causa: el usuario la revisa en Cambios de estado y anota la causa (`causa_id`, con
  `sp_vx_cambio_estado_clasificar`); solo entonces el paro queda `CONFIRMADO` con causa `SEDIMENTACION` u otra.
**Marca «revisar antes de usar»:** se enciende (`revisar_antes_uso = 1`, `revisar_cambio_id`, `revisar_desde`) con cada
advertencia de posible sedimentación; se apaga cuando el usuario anota una causa que la descarta o al cerrar una intervención
de ese CERO (`sp_vx_intervencion_cerrar`, V025), con auditoría. Mientras esté encendida, `sp_vx_sesiones_revisar` genera un
aviso en Cambios de estado y en Distribución al reconectarlo.
**Semilla:** 10 causas (diccionario §14.1) y equivalencias de los vocabularios viejos; `CalendarioLineas` desde el 01/07 con
**4 líneas `ACTIVA` y 2 `APAGADA_PROGRAMA`** (hecho del usuario del 03/12). Cuáles 2 es **alternativo** (cerrado 04/12): sin pareja
fija; en el minado se alternan parejas distintas por periodo (p. ej. L3-L5, L2-L4, L1-L2, L2-L5).
**Procedimientos:** nuevos `sp_vx_paros_revisar` (propone paros y causa sugerida; registra las advertencias de posible
sedimentación e indicios de falla y la marca «revisar antes de usar») y `sp_vx_paro_clasificar` (retroactivo permitido); `sp_vx_cambio_estado_clasificar` enlaza `causa_id`.
**Agregado C3-11, C3-16 (causas, `vw_Bandeja`, calendario):**

```sql
-- causas nuevas (MERGE por codigo; codigo, nombre, grupo, planificado, es_falla)
-- ATASCAMIENTO_BOMBA (FALLA,0,1) · SIN_CONEXION (ENERGIA,0,0) · BAJON_TENSION (ENERGIA,0,0) · SIN_SENAL_WIFI (ENERGIA,0,0)
-- FALTA_ESMALTE (PRODUCCION,0,0) · CAMBIO_FORMATO (PROGRAMA,1,0) · LIMPIEZA_PROGRAMADA (MANTENIMIENTO,1,0)
-- PRUEBA_PENDIENTE (PENDIENTE,0,0) · OTRA (PENDIENTE,0,0)        -- «Falla del inversor» del C3 = FALLA_ELECTRICA / FALLA_MECANICA
IF COL_LENGTH('dbo.SesionesMarcha','causa_id') IS NOT NULL AND NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name='FK_SesMarcha_causa')
    ALTER TABLE dbo.SesionesMarcha ADD CONSTRAINT FK_SesMarcha_causa FOREIGN KEY (causa_id) REFERENCES dbo.CausasParo (causa_id);
-- igual para InterrupcionesEnergiaRed (FK_IntEnRed_causa) y EventosTension (FK_EvTension_causa)
IF COL_LENGTH('dbo.Paros','nota_descarte') IS NULL ALTER TABLE dbo.Paros ADD nota_descarte NVARCHAR(300) NULL;   -- motivo al descartar un paro propuesto (B3)
CREATE OR ALTER VIEW dbo.vw_Bandeja AS
    -- una fila por caso: tipo (ADVERTENCIA, PARO, NODO_SIN_SENAL, SESION_HUERFANA, CORTE_ENERGIA, BAJON_TENSION, REVISAR_ANTES_USO),
    -- equipo/caja/línea, instante, causa_id y causa sugerida, estado (PENDIENTE / RESUELTO), resuelto_por/en
    -- UNION ALL de CambiosEstado (+ advertencia_valor_id), Paros, InterrupcionesEnergiaRed, EventosTension, SesionesMarcha, Equipos.revisar_antes_uso;
    ;
```

**Procedimiento nuevo C3-16:** `sp_vx_calendario_lineas_guardar (@linea_id, @desde, @hasta, @estado, @motivo, @usuario)` guarda un periodo de
`CalendarioLineas` (`ACTIVA`/`APAGADA_PROGRAMA`), **rechaza solapes** con otro periodo de la misma línea, parte el periodo vigente
si hace falta y audita (`AuditoriaAcciones`, área Calendario); lo llama el botón «Guardar periodo» de Producción › Calendario y el minado
(rotación L3/L5 apagadas ahora, L2/L4 hace 15 días). Semilla de causas idempotente.
**Reversa (21):** DROP de las vistas `vw_Bandeja` y de las FK de C3-11; borrar las causas nuevas si no tienen uso; DROP de las 3 tablas y de las columnas nuevas (incluidas las 3 de `Equipos`).
**Minado:** llena (paros PROPUESTOS y ~70 % CONFIRMADOS; 2–3 advertencias de posible sedimentación con 1–2 refuerzos,
sin postura, cada una con su marca «revisar antes de usar» y la causa anotada como en la revisión real; 4 líneas activas, 2 apagadas y un intercambio por formato al mes).
Los paros con causa `SOSPECHA_DEFECTO` llevan `desenlace_defecto` A, B o C; **1–2 paros quedan `DESCARTADO` con `nota_descarte`**; todas las causas con `activo = 1`.

## V024__zonas_ubicacion_balizas_postura.sql

**Propósito (C3-1):** lugares de la planta y ubicación de los equipos, con los nombres del C3. Las tablas de la baliza BLE con acelerómetro
(hardware **N**, aún sin instalar) **se minan como supuesto solo en la demo** (decisión 28 y N6–N10 del 05/12); `Lugares` y `UbicacionesActivo` **se
siembran y se usan** (Fuera de línea › Banco 1, Banco 2, Disponibles, «Mover equipo…»). `ZonasPlanta` → `Lugares` y `UbicacionesEquipo` → `UbicacionesActivo` (nunca se habían creado en la base:
es solo el nombre en papel). Los nombres viejos `ZonasPlanta`, `UbicacionesEquipo` y la lista `TIPO_ZONA` solo existen como **vistas de
compatibilidad** sobre las nuevas (`CREATE OR ALTER VIEW dbo.ZonasPlanta AS SELECT lugar_id AS zona_id, … FROM dbo.Lugares`).

```sql
CREATE TABLE dbo.Lugares (lugar_id INT IDENTITY CONSTRAINT PK_Lugares PRIMARY KEY, planta_id UNIQUEIDENTIFIER NOT NULL REFERENCES dbo.Plantas,
    padre_lugar_id INT NULL CONSTRAINT FK_Lugares_padre REFERENCES dbo.Lugares (lugar_id),   -- árbol Cúcuta › Líneas › Línea n …
    codigo VARCHAR(20) NOT NULL, nombre NVARCHAR(100) NOT NULL,
    tipo_valor_id SMALLINT NOT NULL REFERENCES dbo.CatalogosValores,       -- TIPO_LUGAR
    linea_id UNIQUEIDENTIFIER NULL, caja_id UNIQUEIDENTIFIER NULL, tramo_id INT NULL, referencia NVARCHAR(200) NULL,
    x_m DECIMAL(7,2) NULL, y_m DECIMAL(7,2) NULL, ancho_m DECIMAL(7,2) NULL, alto_m DECIMAL(7,2) NULL,
    activa BIT NOT NULL DEFAULT 1, CONSTRAINT UQ_Lugares UNIQUE (planta_id, codigo));
CREATE TABLE dbo.UbicacionesActivo (ubicacion_id BIGINT IDENTITY CONSTRAINT PK_UbicActivo PRIMARY KEY,
    tipo_activo VARCHAR(10) NOT NULL CHECK (tipo_activo IN ('EQUIPO','NODO','CAJA','COMPONENTE')),   -- CERO, nodo, caja, pieza (F07 «A»)
    activo_id VARCHAR(40) NOT NULL,                                                                  -- GUID o clave del activo, como texto
    lugar_id INT NOT NULL REFERENCES dbo.Lugares (lugar_id), nota NVARCHAR(300) NULL,
    desde DATETIME2(0) NOT NULL, hasta DATETIME2(0) NULL,
    confianza_pct TINYINT NOT NULL CHECK (confianza_pct BETWEEN 0 AND 100),
    fuente VARCHAR(7) NOT NULL CHECK (fuente IN ('SONDA','BALIZA','MANUAL')), registrado_por UNIQUEIDENTIFIER NULL);
CREATE UNIQUE INDEX UX_UbicActivo_vigente ON dbo.UbicacionesActivo (tipo_activo, activo_id) WHERE hasta IS NULL;   -- una ubicación vigente por activo
CREATE TABLE dbo.Balizas (baliza_id INT IDENTITY CONSTRAINT PK_Balizas PRIMARY KEY, mac CHAR(12) NOT NULL CONSTRAINT UQ_Balizas_mac UNIQUE,
    modelo NVARCHAR(60) NOT NULL, pila_tipo VARCHAR(10) NULL, pila_instalada_en DATE NULL,
    estado VARCHAR(6) NOT NULL DEFAULT 'ACTIVA' CHECK (estado IN ('ACTIVA','BAJA')),
    pila_pct TINYINT NULL CHECK (pila_pct BETWEEN 0 AND 100), ultima_lectura_en DATETIME2(0) NULL,     -- 05/12 (N6): pila y última vez vista
    es_referencia BIT NOT NULL CONSTRAINT DF_Balizas_ref DEFAULT 0,                                    -- 05/12 (N9): baliza fija de referencia (banco mecánico)
    lugar_id INT NULL CONSTRAINT FK_Balizas_lugar REFERENCES dbo.Lugares (lugar_id),                   -- la fija tiene lugar y no tiene AsignacionBalizaEquipo
    CONSTRAINT CK_Balizas_fija CHECK (es_referencia = 0 OR lugar_id IS NOT NULL));
CREATE TABLE dbo.AsignacionBalizaEquipo (asig_id INT IDENTITY CONSTRAINT PK_AsigBal PRIMARY KEY,
    baliza_id INT NOT NULL REFERENCES dbo.Balizas, equipo_id UNIQUEIDENTIFIER NOT NULL REFERENCES dbo.Equipos,
    desde DATETIME2(3) NOT NULL, hasta DATETIME2(3) NULL);
CREATE UNIQUE INDEX UX_AsigBal_baliza ON dbo.AsignacionBalizaEquipo (baliza_id) WHERE hasta IS NULL;
CREATE UNIQUE INDEX UX_AsigBal_cero   ON dbo.AsignacionBalizaEquipo (equipo_id) WHERE hasta IS NULL;
CREATE TABLE dbo.EventosPostura (postura_id BIGINT IDENTITY CONSTRAINT PK_EvPost PRIMARY KEY,
    equipo_id UNIQUEIDENTIFIER NOT NULL REFERENCES dbo.Equipos, inicio DATETIME2(0) NOT NULL, fin DATETIME2(0) NULL,
    postura VARCHAR(9) NOT NULL CHECK (postura IN ('ACOSTADO','INCLINADO')), angulo_max_gr TINYINT NOT NULL);
CREATE INDEX IX_EvPost_equipo ON dbo.EventosPostura (equipo_id, inicio);
-- 05/12 (N8): el receptor de banco es un nodo sin caja que vive en un lugar (Banco 1); Nodos.tipo ya admite 'RECEPTOR_BANCO' (V017)
IF COL_LENGTH('dbo.Nodos','lugar_id') IS NULL
ALTER TABLE dbo.Nodos ADD lugar_id INT NULL CONSTRAINT FK_Nodos_lugar REFERENCES dbo.Lugares (lugar_id);
```

**Semilla C3-1 (`Lugares`, idempotente, editable):** árbol **Cúcuta** (`PLANTA`) › **Líneas** (`AREA_LINEAS`) › **Línea 1…6** (`LINEA`, ligada a
`Lineas`) › **Fuera de línea** (`FUERA_DE_LINEA`) › **Banco 1**, **Banco 2**, **Disponibles** (`BANCO`/`DISPONIBLES`). Los códigos anteriores
quedan como `codigo` de esos lugares: `LINEA_1`…`LINEA_6`; `BANCO_1` (banco mecánico, arriba a la derecha, ~10 m de L6 y ~20 m de
L1, del lado de L1, L2 y L6); `BANCO_2` (entre L3 y L4, ~20–25 m abajo del banco 1); `BODEGA_RESERVA` y `LAVADO` (por
confirmar). **Coordenadas (`x_m`, `y_m`, `ancho_m`, `alto_m`): supuesto de la demo, tomadas de las medidas del dibujo del boceto C3** (editables en
Administración › Tablas; se corrigen cuando exista el plano real); la descripción va en `referencia`.

**Vista y procedimientos (C3-1):**
- `vw_EquipoLugarVigente`: un lugar por CERO con prioridad **toma vigente** (`TomaInversorHistorial` abierta → Caja › Línea n) **>** ubicación `MANUAL`
  o `BALIZA` vigente de `UbicacionesActivo`; sin ninguna, «Disponibles». Columnas: equipo, lugar, fuente (`TOMA`/`MANUAL`/`BALIZA`), desde, nota.
- `sp_vx_lugar_guardar (@planta_id, @lugar_id, @padre, @codigo, @nombre, @tipo, …)`: alta/edición de lugares («+ Lugar»); audita.
- `sp_vx_equipo_mover (@tipo_activo, @activo_id, @lugar_id, @nota, @usuario)`: cierra la ubicación vigente (`hasta`) y abre otra `MANUAL` en
  la misma transacción que la auditoría («Mover equipo…», Bandeja «Mover»); si el destino es caja·toma delega en `sp_vx_toma_configurar`.

**Reversa (22):** DROP de las vistas y de las 5 tablas (`Lugares`, `UbicacionesActivo`, `Balizas`, `AsignacionBalizaEquipo`, `EventosPostura`); quitar `Nodos.lugar_id`.
**Minado (todo lo de baliza, postura y receptor es supuesto solo en la demo; hardware N):** `Lugares` se siembra (con coordenadas supuestas);
**el minado llena `UbicacionesActivo`** con la ubicación de los CEROS sin toma (Banco 1, Banco 2, Disponibles, fechas coherentes con las órdenes):
`fuente = 'MANUAL'` en Disponibles y `fuente = 'BALIZA'` (con `confianza_pct`) en los CEROS que están en un banco; **70 `Balizas` móviles**
(`pila_pct`, `ultima_lectura_en`) con su `AsignacionBalizaEquipo` (una por CERO) más **1 baliza fija** (`es_referencia = 1`, `lugar_id` = Banco 1, sin
asignación); **`EventosPostura` ACOSTADO** en cada orden de mantenimiento (entre `retirado_en` y `regreso_en`), de modo que la regla acostado + sin
conexión = mantenimiento (V022) tenga con qué probarse; **1 nodo `RECEPTOR_BANCO`** con `lugar_id` = Banco 1 (su `Dispositivos` NODO; sin caja y sin
lecturas de 5 min, así que no suma volumen).

## V025__mantenimiento_ordenes_personal_repuestos.sql

**Propósito:** la intervención como orden: clase, lugar, componente, causa, duración real y espera de repuestos, técnicos con
horas-hombre, repuestos con cantidad y plan; retroactivo permitido.

```sql
ALTER TABLE dbo.IntervencionesMantenimiento DROP CONSTRAINT CK_IntMant_retroactivo;
ALTER TABLE dbo.IntervencionesMantenimiento ADD
    clase VARCHAR(12) NULL CONSTRAINT CK_IntMant_clase CHECK (clase IN ('PREVENTIVO','CORRECTIVO','INSPECCION')),
    numero_sap VARCHAR(20) NULL,
    estado VARCHAR(16) NOT NULL CONSTRAINT DF_IntMant_estado DEFAULT 'CERRADA'
        CONSTRAINT CK_IntMant_estado CHECK (estado IN ('ABIERTA','EN_CURSO','ESPERA_REPUESTO','CERRADA','ANULADA')),
    lugar_zona_id INT NULL CONSTRAINT FK_IntMant_zona REFERENCES dbo.Lugares (lugar_id),   -- C3-1: lugar de la orden (nombre de columna conservado)
    tipo_componente_id SMALLINT NULL CONSTRAINT FK_IntMant_comp REFERENCES dbo.TiposComponente (tipo_componente_id),
    causa_id SMALLINT NULL CONSTRAINT FK_IntMant_causa REFERENCES dbo.CausasParo (causa_id),
    paro_id BIGINT NULL CONSTRAINT FK_IntMant_paro REFERENCES dbo.Paros (paro_id),
    retirado_en DATETIME2(0) NULL, regreso_en DATETIME2(0) NULL, trabajo_min INT NULL, espera_repuesto_min INT NULL,
    origen VARCHAR(10) NOT NULL CONSTRAINT DF_IntMant_origen DEFAULT 'MANUAL' CONSTRAINT CK_IntMant_origen CHECK (origen IN ('MANUAL','MINADO'));
-- relleno clase desde subtipo; luego NOT NULL; CHECK (estado <> 'CERRADA' OR fecha_fin IS NOT NULL);
-- CHECK (regreso_en IS NULL OR regreso_en >= retirado_en)
CREATE TABLE dbo.Personal (personal_id INT IDENTITY CONSTRAINT PK_Personal PRIMARY KEY, codigo VARCHAR(20) NOT NULL CONSTRAINT UQ_Personal_codigo UNIQUE,
    rol_valor_id SMALLINT NOT NULL REFERENCES dbo.CatalogosValores,          -- ROL_PERSONAL
    especialidad_valor_id SMALLINT NULL REFERENCES dbo.CatalogosValores,     -- ESPECIALIDAD
    usuario_id UNIQUEIDENTIFIER NULL REFERENCES dbo.Usuarios, activo BIT NOT NULL DEFAULT 1);
CREATE TABLE dbo.IntervencionPersonal (intervencion_id UNIQUEIDENTIFIER NOT NULL REFERENCES dbo.IntervencionesMantenimiento,
    personal_id INT NOT NULL REFERENCES dbo.Personal, horas DECIMAL(6,2) NOT NULL CHECK (horas > 0 AND horas <= 200),
    CONSTRAINT PK_IntPers PRIMARY KEY (intervencion_id, personal_id));
CREATE TABLE dbo.Repuestos (repuesto_id INT IDENTITY CONSTRAINT PK_Repuestos PRIMARY KEY, codigo VARCHAR(30) NOT NULL CONSTRAINT UQ_Repuestos_codigo UNIQUE,
    nombre NVARCHAR(150) NOT NULL, tipo_componente_id SMALLINT NULL REFERENCES dbo.TiposComponente, unidad VARCHAR(6) NOT NULL DEFAULT 'UND',
    tipo_equipo_id SMALLINT NULL REFERENCES dbo.TiposEquipo (tipo_equipo_num), perfil_id UNIQUEIDENTIFIER NULL REFERENCES dbo.PerfilesEquipo,
    codigo_sap VARCHAR(20) NULL, activo BIT NOT NULL DEFAULT 1);
CREATE TABLE dbo.IntervencionRepuestos (intervencion_id UNIQUEIDENTIFIER NOT NULL REFERENCES dbo.IntervencionesMantenimiento,
    repuesto_id INT NOT NULL REFERENCES dbo.Repuestos, cantidad DECIMAL(9,2) NOT NULL CHECK (cantidad > 0),
    sin_existencia BIT NOT NULL DEFAULT 0, CONSTRAINT PK_IntRep PRIMARY KEY (intervencion_id, repuesto_id));
CREATE TABLE dbo.PlanesMantenimiento (plan_id INT IDENTITY CONSTRAINT PK_PlanMant PRIMARY KEY,
    perfil_id UNIQUEIDENTIFIER NULL REFERENCES dbo.PerfilesEquipo, equipo_id UNIQUEIDENTIFIER NULL REFERENCES dbo.Equipos,
    base VARCHAR(10) NOT NULL CHECK (base IN ('CALENDARIO','HORAS')), cada_dias SMALLINT NULL, cada_horas INT NULL,
    vigente_desde DATE NOT NULL, vigente_hasta DATE NULL,
    CHECK (perfil_id IS NOT NULL OR equipo_id IS NOT NULL),
    CHECK ((base = 'CALENDARIO' AND cada_dias IS NOT NULL) OR (base = 'HORAS' AND cada_horas IS NOT NULL)));
```

**Agregado C3-25, C3-26 (columnas) y C3-30, C3-31 (procedimiento y vista):**

```sql
IF COL_LENGTH('dbo.IntervencionesMantenimiento','prioridad') IS NULL
ALTER TABLE dbo.IntervencionesMantenimiento ADD prioridad VARCHAR(6) NOT NULL CONSTRAINT DF_IntMant_prio DEFAULT 'NORMAL'
    CONSTRAINT CK_IntMant_prio CHECK (prioridad IN ('NORMAL','ALTA')),
    llegada_lugar_en DATETIME2(0) NULL;       -- «llega al banco» del recorrido de la orden
-- CHECK (llegada_lugar_en IS NULL OR retirado_en IS NULL OR llegada_lugar_en >= retirado_en)
CREATE OR ALTER VIEW dbo.vw_CicloEquipo AS
    -- por equipo: inicio del ciclo = fin de la última orden con reinicia_ciclo = 1; días de ciclo, día SAP vs PlanesMantenimiento.cada_dias,
    -- horas de marcha del ciclo (Σ seg_marcha / 3600) vs cada_horas (HORAS_CICLO_OBJETIVO = 2160), número de ciclo (I/II/III)
    ;
```

**`sp_vx_revision_confirmar (@equipo_id, @usuario, @nota)` (C3-30):** apaga `Equipos.revisar_antes_uso` sin necesidad de abrir una
orden («Confirmar revisión»); audita (área Equipos). `sp_vx_intervencion_cerrar` sigue apagándola al cerrar una orden.
**Semilla:** `Repuestos` (una fila por cada tipo no motor del diccionario §14.5, sin precio; **C3-15** `SONDA_DS18B20` en `TiposComponente` y en
`Repuestos`, que el C3 muestra como «DS-18»); **rodamientos de los motores (N21, 05/12): `RODAMIENTO_6205_2RS_C3` (bomba Cemer) y
`RODAMIENTO_6202_2RZ_C3` (agitador Techtop)**, sin precio; `PlanesMantenimiento` CALENDARIO
90 días para los dos perfiles del CERO (supuesto de SAP; el del tramo queda sin plan hasta capturarlo); `Personal` con códigos TEC-01…TEC-03, sin nombres.
**Procedimientos:** `sp_vx_registrar_intervencion` acepta `@es_retroactivo` (auditado) y deja de exigir `autorizacion_id`;
nuevos `sp_vx_intervencion_cerrar` (también apaga la marca «revisar antes de usar» de V023),
`sp_vx_intervencion_personal_guardar`, `sp_vx_intervencion_repuestos_guardar`. Dominio
nuevo del backend: `apps/backend/src/domains/mantenimiento`.
**Reversa (23):** DROP de `vw_CicloEquipo` y de las 5 tablas y de las columnas (incluidas `prioridad` y `llegada_lugar_en`); recrear el CHECK solo si no hay retroactivos (si los hay, respaldo).
**Minado:** llena (preventivos ~cada 90 días en algunos CEROS, correctivos ligados a paros FALLA_* y SEDIMENTACION, de 30 min a
8 h y algunos de varios días, 1 técnico y a veces 2, 1–4 repuestos, banco 1 o 2). **Además:** `prioridad = 'ALTA'` en ≈ 20 % de las órdenes
(el resto `NORMAL`), `llegada_lugar_en` en las órdenes con recorrido (entre `retirado_en` y el inicio del trabajo), **1–2 casos de «Confirmar revisión»**
(`sp_vx_revision_confirmar` sin orden) y rodamientos entre los repuestos de los correctivos de motor.

## V026__produccion_programa_mensual_cierre_energia.sql

**Propósito:** los tres requisitos de la pantalla de Producción y la energía real por producto y línea.

```sql
CREATE TABLE dbo.ProgramasMensuales (programa_id INT IDENTITY CONSTRAINT PK_ProgMes PRIMARY KEY,
    planta_id UNIQUEIDENTIFIER NOT NULL REFERENCES dbo.Plantas, mes DATE NOT NULL CHECK (DAY(mes) = 1),
    estado VARCHAR(10) NOT NULL DEFAULT 'BORRADOR' CHECK (estado IN ('BORRADOR','CONFIRMADO')),
    filas INT NOT NULL, m2_total DECIMAL(14,2) NULL, archivo_hash VARBINARY(32) NULL,
    cargado_por UNIQUEIDENTIFIER NOT NULL, cargado_en DATETIME2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
    confirmado_por UNIQUEIDENTIFIER NULL, confirmado_en DATETIME2(3) NULL,
    CONSTRAINT CK_ProgMes_conf CHECK (estado = 'BORRADOR' OR (confirmado_en IS NOT NULL AND archivo_hash IS NOT NULL)));
CREATE UNIQUE INDEX UX_ProgMes_confirmado ON dbo.ProgramasMensuales (planta_id, mes) WHERE estado = 'CONFIRMADO';
ALTER TABLE dbo.ProduccionLotes ADD programa_id INT NULL REFERENCES dbo.ProgramasMensuales,
    m2_necesidad DECIMAL(12,2) NULL CHECK (m2_necesidad >= 0), m2_stock DECIMAL(12,2) NOT NULL DEFAULT 0 CHECK (m2_stock >= 0),
    umbral_pct DECIMAL(5,2) NOT NULL DEFAULT 10 CHECK (umbral_pct BETWEEN 0 AND 100),
    m2_esperados AS CAST((ISNULL(m2_necesidad,0) + m2_stock) * (1 + umbral_pct / 100.0) AS DECIMAL(12,2)) PERSISTED,
    duracion_estimada_h DECIMAL(8,2) NULL,
    fin_tentativo DATETIME2(0) NULL;     -- decisión 88 (05/12): fecha tentativa de fin = inicio_prog + duracion_estimada_h; la llena sp_vx_produccion_programa_cargar (y sp_vx_programa_modificar)
-- trigger TR_ProdLotes_plan_inmutable: con programa CONFIRMADO no cambian producto, formato, línea, inicio_prog,
-- m2_necesidad, m2_stock ni umbral_pct
CREATE TABLE dbo.CapacidadLineaFormato (cap_id INT IDENTITY CONSTRAINT PK_CapLF PRIMARY KEY,
    linea_id UNIQUEIDENTIFIER NOT NULL REFERENCES dbo.Lineas, formato_id INT NOT NULL REFERENCES dbo.ProduccionFormatos,
    piezas_min DECIMAL(7,2) NOT NULL CHECK (piezas_min > 0), vigente_desde DATE NOT NULL, vigente_hasta DATE NULL);
CREATE UNIQUE INDEX UX_CapLF_vigente ON dbo.CapacidadLineaFormato (linea_id, formato_id) WHERE vigente_hasta IS NULL;
CREATE TABLE dbo.ProduccionLoteCierre (lote_id INT NOT NULL REFERENCES dbo.ProduccionLotes,
    version TINYINT NOT NULL DEFAULT 1 CHECK (version > 0), corrige_motivo NVARCHAR(300) NULL,
    CONSTRAINT PK_LoteCierre PRIMARY KEY (lote_id, version),
    CONSTRAINT CK_LoteCierre_correccion CHECK (version = 1 OR corrige_motivo IS NOT NULL),
    m2_censado_primera DECIMAL(12,2) NOT NULL, m2_censado_segunda DECIMAL(12,2) NOT NULL, m2_censado_tercera DECIMAL(12,2) NULL,
    m2_censado_rotura DECIMAL(12,2) NOT NULL, m2_digitado_primera DECIMAL(12,2) NOT NULL, m2_digitado_segunda DECIMAL(12,2) NOT NULL,
    m2_digitado_tercera DECIMAL(12,2) NULL, m2_digitado_rotura DECIMAL(12,2) NOT NULL,
    kwh_ceros DECIMAL(12,3) NULL, horas_marcha_ceros DECIMAL(10,2) NULL, ceros_usados SMALLINT NULL,
    nota NVARCHAR(500) NULL, cerrado_por UNIQUEIDENTIFIER NOT NULL, cerrado_en DATETIME2(3) NOT NULL DEFAULT SYSUTCDATETIME());
-- TR_LoteCierre_inmutable (revisión del 03/12): sin UPDATE ni DELETE; una corrección es una fila nueva (version + 1, con
-- motivo) y los KPI la muestran como «corregido»; vale siempre la versión más alta
ALTER TABLE dbo.ProduccionTramos ADD kwh DECIMAL(12,3) NULL;
ALTER TABLE dbo.ProduccionTramoCajas ADD kwh DECIMAL(12,3) NULL, seg_marcha INT NULL, arranques SMALLINT NULL, rol_cero VARCHAR(9) NULL;
-- TR_ProdTramos_inalterable amplía «se escribe una vez» a las columnas nuevas
CREATE VIEW dbo.vw_EnergiaProductoLinea AS …   -- producto, formato, línea, mes: kWh, m² del cierre, kWh/m², CEROS usados
```

**Agregado C3 (FALTA-2 a 6), todo NULL o con valor por defecto:**

```sql
IF COL_LENGTH('dbo.ProgramasMensuales','fecha_lanzamiento') IS NULL                                  -- C3-3: variables de «Pegar programa»
ALTER TABLE dbo.ProgramasMensuales ADD fecha_lanzamiento DATE NULL, turnos_dia TINYINT NULL, horas_turno TINYINT NULL, rendimiento_pct DECIMAL(5,2) NULL;
-- C3-4: ProduccionLotes.codigo pasa a L{línea}-{aamm}-{nn} (consecutivo por línea y mes, UNIQUE); los lotes viejos LT-xxxxx se renumeran en el minado
-- C3-5: atributos opcionales del producto, editables
IF COL_LENGTH('dbo.ProduccionProductos','espesor_mm') IS NULL
ALTER TABLE dbo.ProduccionProductos ADD espesor_mm DECIMAL(4,1) NULL, esmalte_g_m2 DECIMAL(6,1) NULL, absorcion VARCHAR(20) NULL;
-- C3-6: la tercera también se mide en los lotes en curso
IF COL_LENGTH('dbo.ProduccionTramoM2','m2_tercera') IS NULL ALTER TABLE dbo.ProduccionTramoM2 ADD m2_tercera DECIMAL(12,2) NULL;
-- espesor, esmalte g/m², absorción, peso por litro y demás características técnicas del producto: opcionales, NULL, **no se minan** (decisión del 04/12), no bloquean nada
-- Producción › Programa del mes muestra m2_stock, umbral_pct, m2_esperados, duracion_estimada_h y fin_tentativo (5 columnas, N23): los 5 se minan
CREATE TABLE dbo.ProgramaMensualHistorial (hist_id BIGINT IDENTITY CONSTRAINT PK_ProgMesHist PRIMARY KEY,   -- C3-2: bitácora de la edición
    programa_id INT NOT NULL REFERENCES dbo.ProgramasMensuales, lote_id INT NULL REFERENCES dbo.ProduccionLotes,
    cambiado_en DATETIME2(3) NOT NULL DEFAULT SYSUTCDATETIME(), cambiado_por UNIQUEIDENTIFIER NOT NULL,
    motivo NVARCHAR(300) NOT NULL, antes_json NVARCHAR(MAX) NOT NULL, despues_json NVARCHAR(MAX) NOT NULL, hash_sha256 CHAR(64) NOT NULL);
-- trigger no-borrar y no-actualizar; todo con IF OBJECT_ID … IS NULL
```

**`sp_vx_programa_modificar (@programa_id, @lote_id, @cambios_json, @usuario, @clave, @motivo)` (C3-2):** edita un programa `CONFIRMADO`
con **reautenticación** (usuario y clave) y **motivo obligatorio**; escribe `ProgramaMensualHistorial` (antes/después, hash) y audita. Es el único
camino por el que `TR_ProdLotes_plan_inmutable` deja pasar un cambio de producto, formato, línea, inicio, necesidad, stock o umbral (con
contexto de sesión que fija el procedimiento) y **solo en lotes sin cierre**; «sin nueva carga para ese mes» se mantiene.
**Procedimientos:** `sp_vx_produccion_programa_cargar` pasa a vista previa → resumen (producto, fecha, m²) → confirmar →
CONFIRMADO y **sin nueva carga para ese mes**; nuevo `sp_vx_produccion_lote_cerrar` (kWh por lote, producto y línea desde la
tabla ancha; corrección = versión nueva). Los kWh del tramo y del lote se sellan **antes** de que el mes se purgue: tras la
purga el detalle de 5 min ya no está en la base, así que el procedimiento existe desde S2 y el minado lo usa.
**Reversa (24):** DROP de vista y tablas (incluida `ProgramaMensualHistorial`); quitar las columnas de C3-3, 5 y 6 y `fin_tentativo`; quitar columnas (las calculadas primero); restaurar triggers de V015.
**Minado:** llena (programas de jul a nov confirmados, lotes con necesidad, stock y umbral, cierres con censado ≈ digitado ±
1–3 %, kWh por tramo desde la tabla ancha). **Además (05/12):** las 5 variables de «Pegar programa» (`fecha_lanzamiento`, `turnos_dia`, `horas_turno`,
`rendimiento_pct`) en cada programa de jul a nov; `m2_stock`, `umbral_pct`, `duracion_estimada_h` y `fin_tentativo` en cada lote (`m2_esperados` sale de
la columna calculada); **1 edición reautenticada por mes** (el minado llama a `sp_vx_programa_modificar` con el usuario administrador de prueba y su
clave solo en `VERTEX_PRUEBA`, nunca en el repositorio; deja una fila en `ProgramaMensualHistorial`); `m2_tercera` ≠ NULL en `ProduccionTramoM2` y
en los cierres de lote; códigos de lote `L1-2607-03`. **Quedan vacíos** `espesor_mm`, `esmalte_g_m2`, `absorcion` y demás datos técnicos del producto.

## V027__cierre_mensual_totales_archivos_y_copias.sql

**Propósito:** cierre mes a mes (F04 Etapa 5, V016, ampliado): totales del mes que se quedan, gráfica comprimida solo para ver,
un archivo comprimido con huella por línea y mes con todo el detalle de 5 min, y el registro de sus 4 copias. Solo después,
la purga.

```sql
CREATE TABLE dbo.ResumenMensualEquipo (mes DATE NOT NULL, equipo_num SMALLINT NOT NULL,
    funcion_motor_id SMALLINT NOT NULL REFERENCES dbo.FuncionesMotor, seg_marcha INT NOT NULL,
    horas_marcha AS CAST(seg_marcha / 3600.0 AS DECIMAL(9,2)) PERSISTED, arranques INT NOT NULL, kwh DECIMAL(12,3) NULL,
    horas_contador_ultimo INT NULL, kwh_contador_ultimo_dkwh INT NULL, paros INT NOT NULL,
    min_paro_planificado INT NOT NULL, min_paro_no_planificado INT NOT NULL,
    ordenes SMALLINT NOT NULL, horas_hombre DECIMAL(8,2) NOT NULL, repuestos_cant DECIMAL(9,2) NOT NULL,
    temp_max_dc SMALLINT NULL, anomalia_max_m SMALLINT NULL, puntos_anomalos INT NOT NULL DEFAULT 0,
    cambios_frecuencia INT NOT NULL DEFAULT 0, sesiones_huerfanas SMALLINT NOT NULL DEFAULT 0, CONSTRAINT PK_ResMesEq PRIMARY KEY (mes, equipo_num, funcion_motor_id));
CREATE TABLE dbo.ResumenMensualToma (mes DATE NOT NULL, toma_num SMALLINT NOT NULL, inversor_num SMALLINT NOT NULL,
    seg_marcha INT NOT NULL, arranques INT NOT NULL, kwh DECIMAL(12,3) NULL, kwh_contador_ultimo_dkwh INT NULL,
    horas_contador_ultimo INT NULL, fallas SMALLINT NOT NULL, alarmas SMALLINT NOT NULL, bus_dc_min_v SMALLINT NULL,
    CONSTRAINT PK_ResMesToma PRIMARY KEY (mes, toma_num));
CREATE TABLE dbo.ResumenMensualLinea (mes DATE NOT NULL, linea_id UNIQUEIDENTIFIER NOT NULL, min_activa INT NOT NULL,
    kwh_ceros DECIMAL(12,3) NULL, kwh_medidor DECIMAL(12,1) NULL, min_paro_no_planificado INT NOT NULL,
    m2_primera DECIMAL(14,2) NULL, m2_segunda DECIMAL(14,2) NULL, m2_tercera DECIMAL(14,2) NULL, m2_rotura DECIMAL(14,2) NULL,
    kwh_por_m2 DECIMAL(9,4) NULL, ceros_distintos SMALLINT NOT NULL, CONSTRAINT PK_ResMesLinea PRIMARY KEY (mes, linea_id));
CREATE TABLE dbo.ResumenMensualNodo (mes DATE NOT NULL, nodo_num SMALLINT NOT NULL, rssi_prom_dbm SMALLINT NULL,
    rssi_min_dbm SMALLINT NULL, seg_sin_red INT NOT NULL, reconexiones INT NOT NULL, reinicios SMALLINT NOT NULL,
    modbus_errores INT NOT NULL, ventanas_recibidas INT NOT NULL, ventanas_esperadas INT NOT NULL,
    CONSTRAINT PK_ResMesNodo PRIMARY KEY (mes, nodo_num));
CREATE TABLE dbo.ArchivosMensuales (archivo_id INT IDENTITY CONSTRAINT PK_ArchMes PRIMARY KEY,
    planta_id UNIQUEIDENTIFIER NOT NULL REFERENCES dbo.Plantas, mes DATE NOT NULL CHECK (DAY(mes) = 1),
    linea_id UNIQUEIDENTIFIER NULL REFERENCES dbo.Lineas,
    tipo VARCHAR(12) NOT NULL CHECK (tipo IN ('DATOS_5MIN','GRAFICA')),
    nombre_archivo NVARCHAR(200) NOT NULL, huella_sha256 BINARY(32) NOT NULL, tamano_bytes BIGINT NOT NULL CHECK (tamano_bytes > 0),
    filas BIGINT NOT NULL, tablas_incluidas VARCHAR(200) NOT NULL, version_formato VARCHAR(20) NOT NULL,
    generado_en DATETIME2(3) NOT NULL DEFAULT SYSUTCDATETIME(), generado_por UNIQUEIDENTIFIER NOT NULL,
    CONSTRAINT UQ_ArchMes UNIQUE (planta_id, mes, linea_id, tipo));
CREATE TABLE dbo.CopiasArchivoMensual (copia_id INT IDENTITY CONSTRAINT PK_CopiaArch PRIMARY KEY,
    archivo_id INT NOT NULL REFERENCES dbo.ArchivosMensuales,
    destino VARCHAR(8) NOT NULL CHECK (destino IN ('DRIVE','CORREO_1','CORREO_2','USB')),   -- solo el tipo, nunca la dirección
    copiado_en DATETIME2(3) NOT NULL, verificado_en DATETIME2(3) NULL, huella_ok BIT NULL,
    referencia NVARCHAR(200) NULL, registrado_por UNIQUEIDENTIFIER NOT NULL, nota NVARCHAR(300) NULL,
    CONSTRAINT UQ_CopiaArch UNIQUE (archivo_id, destino),
    CONSTRAINT CK_CopiaArch_verif CHECK (huella_ok IS NULL OR verificado_en IS NOT NULL));
ALTER TABLE dbo.CompilacionesMensuales ADD parametros_json NVARCHAR(MAX) NULL, parametros_hash VARBINARY(32) NULL,
    filas_ancha BIGINT NULL, filas_nodo BIGINT NULL, archivado_en DATETIME2(3) NULL;
-- CHECK de estado ampliado: COMPILADO → ARCHIVADO → PURGADO
ALTER TABLE dbo.GraficasMensuales ADD svg_comprimido VARBINARY(MAX) NULL;   -- COMPRESS(); svg NULL en filas nuevas (solo para ver)
-- triggers no-borrar en ArchivosMensuales y CopiasArchivoMensual
```

**Regla (revisión del 03/12):** todo lo que nace del detalle de 5 min se calcula **antes** de cerrar el mes, porque después de
la purga ese detalle solo está en el archivo: sesiones y huérfanas (`sp_vx_sesiones_revisar`), eventos y cambios de
frecuencia, interrupciones y bajones, paros con causa propuesta y advertencias de posible sedimentación (`sp_vx_paros_revisar`), kWh por
tramo, lote, producto y línea (`sp_vx_produccion_lote_cerrar`) y puntos anómalos por CERO. Sobre un mes `PURGADO` no se
recalcula nada de eso: las pantallas posteriores solo leen lo que se conserva (o el archivo, en solo lectura).

**Flujo del cierre** (procedimientos y backend; todo existe desde S2):
1. `sp_vx_compilacion_mensual`: escribe los 4 resúmenes mensuales (con puntos anómalos, cambios de frecuencia y sesiones
   huérfanas por equipo), cierra los totales de sesiones y tramos, guarda la foto de parámetros (json + hash) y la gráfica por
   línea (comprimida, con los puntos anómalos marcados con el número de CERO) → estado `COMPILADO`.
2. Backend `domains/retencion` (nuevo servicio de archivo): por cada línea exporta el detalle de 5 min del mes
   (`LecturasInversor5min`, `LecturasInversorExtra`, `LecturasNodo5min` de sus cajas, `EstadoRegistros` de sus CEROS,
   y `Mediciones` del piloto; `ResumenMedicionHora` solo como paso intermedio para dibujar la gráfica mensual, no como dato fiel) a un CSV comprimido con encabezado de versión y escalas, calcula la huella
   SHA-256 y registra `ArchivosMensuales` (tipo `DATOS_5MIN`; la gráfica se registra como `GRAFICA`).
3. Copias a Drive, correo 1, correo 2 y USB; `sp_vx_copia_archivo_registrar` guarda cada copia y su verificación de huella.
   **Los envíos a los dos correos y la copia a la USB necesitan al usuario**: enviar un correo requiere su permiso cada vez y
   la USB es física, así que el cierre se detiene en este paso hasta que el usuario hace (o aprueba) cada copia y confirma la
   huella. Solo Drive puede ser asistida. Las direcciones y cuentas no se guardan en la base ni en el repositorio.
4. **Prueba de restauración:** se descarga el archivo desde cada una de las 4 copias, se compara su SHA-256 con
   `ArchivosMensuales.huella_sha256`, se descomprime, se reimporta en una base temporal y se comparan filas por tabla y sumas
   (`seg_marcha`, kWh, arranques) con los `ResumenMensual*`; la base temporal se borra al terminar. Con todas las copias
   `huella_ok = 1` en los 4 destinos (`CIERRE_DESTINOS_REQUERIDOS`) y la restauración con diferencia 0 → estado `ARCHIVADO`.
5. `sp_vx_purga_ejecutar` borra el detalle de 5 min del mes solo si está `ARCHIVADO` y las filas borradas coinciden con
   `ArchivosMensuales.filas` → `PURGADO`. Se amplía a `LecturasInversor5min`, `LecturasInversorExtra`, `LecturasNodo5min`,
   `EstadoRegistros`, `ResumenMedicionHora` (**siempre**, sin parámetro: es un paso intermedio de la gráfica mensual) y `Mediciones`.

No hay conversión inversa gráfica → datos: la gráfica es solo para ver; los datos fieles son el archivo `DATOS_5MIN`.
**Semilla:** `RETENCION_DETALLE = MES`, `CIERRE_DESTINOS_REQUERIDOS`, `RETENCION_TOTALES_ANOS = 10`
(V019); `retencion_umbral_pct` (V016) = 80 con meta 50.
**Agregado C3-7, C3-13 y Gráficas del administrador:**

```sql
-- C3-7: kWh de un CERO por línea en un mes cerrado (un CERO puede cambiar de línea durante el mes)
IF COL_LENGTH('dbo.ResumenMensualEquipo','linea_id') IS NULL
    ALTER TABLE dbo.ResumenMensualEquipo ADD linea_id UNIQUEIDENTIFIER NULL REFERENCES dbo.Lineas;   -- se rellena y entra en la clave (mes, equipo_num, funcion, linea_id)
IF COL_LENGTH('dbo.ResumenMensualNodo','ventanas_rssi_bajo') IS NULL      -- C3-13: ventanas con RSSI < RSSI_DEBIL_DBM
    ALTER TABLE dbo.ResumenMensualNodo ADD ventanas_rssi_bajo INT NULL;
-- Tabla opcional: pestaña «Gráficas», solo del administrador (comparar 2–4 variables y exportar)
IF OBJECT_ID('dbo.GraficasGuardadas') IS NULL
CREATE TABLE dbo.GraficasGuardadas (grafica_id INT IDENTITY CONSTRAINT PK_GrafGuard PRIMARY KEY,
    usuario_id UNIQUEIDENTIFIER NOT NULL REFERENCES dbo.Usuarios, nombre NVARCHAR(100) NOT NULL,
    variables_json NVARCHAR(400) NOT NULL CONSTRAINT CK_GrafGuard_vars CHECK (ISJSON(variables_json) = 1),   -- 2 a 4 variables (la app valida el rango)
    rango_desde DATETIME2(0) NULL, rango_hasta DATETIME2(0) NULL,
    creada_en DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME(), CONSTRAINT UQ_GrafGuard UNIQUE (usuario_id, nombre));
```

`ResumenMensualEquipoLinea` no hace falta: con `linea_id` en la clave basta. La purga **no** toca `GraficasGuardadas` (son preferencias del usuario, no datos).
`ResumenMedicionHora` se borra siempre con la purga; **no existe `RESUMEN_HORA_EN_BASE`**.
**Reversa (25):** DROP de las 7 tablas (con `GraficasGuardadas`) y de las columnas (los meses ya purgados no vuelven a la base: se recuperan del archivo).
**Minado (sin cambio el 05/12):** llena, por la compilación de cada mes (con `linea_id` en los resúmenes por equipo; la gráfica comprimida es una por línea y mes; los motores de tramo no entran porque no tienen lecturas); `GraficasGuardadas` no se mina; el minado de un mes no empieza hasta que el anterior esté `PURGADO`.

## V028__medidores_energia_precios_y_costos.sql

**Propósito:** comparar los kWh de VERTEX con los contadores de la planta y pasar hechos a pesos más tarde.
**Qué se compara (revisión del 03/12):** VERTEX solo mide los kWh de los inversores de los CEROS; el contador de línea incluye
otros consumos de la línea. No se exige un cuadre ± 5 % entre cosas distintas: el indicador es la **cobertura** = Σ kWh de
inversores medidos de la línea ÷ kWh del contador de esa línea, que debe ser estable mes a mes (variación ≤ ± 5 puntos
porcentuales). Un cuadre ± 5 % directo solo vale contra un submedidor que mida solo los CEROS, si algún día existe.
Los indicadores se llaman «kWh de CEROS por m²», no «energía de la línea por m²».

```sql
CREATE TABLE dbo.MedidoresEnergia (medidor_id INT IDENTITY CONSTRAINT PK_Medidores PRIMARY KEY,
    planta_id UNIQUEIDENTIFIER NOT NULL REFERENCES dbo.Plantas, codigo VARCHAR(20) NOT NULL,
    alcance VARCHAR(6) NOT NULL CHECK (alcance IN ('LINEA','AREA','PLANTA')),
    linea_id UNIQUEIDENTIFIER NULL REFERENCES dbo.Lineas, area_id UNIQUEIDENTIFIER NULL REFERENCES dbo.Areas,
    activo BIT NOT NULL DEFAULT 1, CONSTRAINT UQ_Medidores UNIQUE (planta_id, codigo),
    CHECK ((alcance = 'LINEA' AND linea_id IS NOT NULL) OR (alcance = 'AREA' AND area_id IS NOT NULL) OR alcance = 'PLANTA'));
CREATE TABLE dbo.LecturasMedidorEnergia (medidor_id INT NOT NULL REFERENCES dbo.MedidoresEnergia,
    periodo_desde DATE NOT NULL, periodo_hasta DATE NOT NULL, kwh DECIMAL(12,1) NOT NULL CHECK (kwh >= 0),
    fuente VARCHAR(10) NOT NULL CHECK (fuente IN ('CONTADOR','FACTURA','MINADO')), registrado_por UNIQUEIDENTIFIER NOT NULL,
    CONSTRAINT PK_LectMed PRIMARY KEY (medidor_id, periodo_desde), CHECK (periodo_hasta > periodo_desde));
CREATE TABLE dbo.TarifasEnergia (tarifa_id INT IDENTITY CONSTRAINT PK_Tarifas PRIMARY KEY, planta_id UNIQUEIDENTIFIER NOT NULL REFERENCES dbo.Plantas,
    franja_valor_id SMALLINT NOT NULL REFERENCES dbo.CatalogosValores,       -- FRANJA_TARIFA
    desde DATE NOT NULL, hasta DATE NULL, cop_kwh DECIMAL(10,2) NOT NULL CHECK (cop_kwh >= 0),
    fuente NVARCHAR(300) NOT NULL, es_estimado BIT NOT NULL DEFAULT 1);
CREATE UNIQUE INDEX UX_Tarifas_vigente ON dbo.TarifasEnergia (planta_id, franja_valor_id) WHERE hasta IS NULL;
-- Multiplanta (revisión del 03/12): costos y precios con planta_id; NULL = vale para todas las plantas
CREATE TABLE dbo.CostosUnitarios (costo_id INT IDENTITY CONSTRAINT PK_Costos PRIMARY KEY,
    planta_id UNIQUEIDENTIFIER NULL REFERENCES dbo.Plantas,
    concepto_valor_id SMALLINT NOT NULL REFERENCES dbo.CatalogosValores,     -- CONCEPTO_COSTO
    desde DATE NOT NULL, hasta DATE NULL, valor_cop DECIMAL(12,2) NULL, valor_min_cop DECIMAL(12,2) NULL, valor_max_cop DECIMAL(12,2) NULL,
    fuente NVARCHAR(300) NOT NULL, es_estimado BIT NOT NULL DEFAULT 1,
    CHECK (valor_cop IS NOT NULL OR (valor_min_cop IS NOT NULL AND valor_max_cop IS NOT NULL)));
CREATE UNIQUE INDEX UX_Costos_vigente ON dbo.CostosUnitarios (planta_id, concepto_valor_id) WHERE hasta IS NULL;
CREATE TABLE dbo.PreciosProducto (precio_id INT IDENTITY CONSTRAINT PK_PrecProd PRIMARY KEY,
    planta_id UNIQUEIDENTIFIER NULL REFERENCES dbo.Plantas,
    producto_id INT NULL REFERENCES dbo.ProduccionProductos, formato_id INT NULL REFERENCES dbo.ProduccionFormatos,
    calidad_valor_id SMALLINT NOT NULL REFERENCES dbo.CatalogosValores,      -- CALIDAD_PRODUCTO
    desde DATE NOT NULL, hasta DATE NULL, cop_m2 DECIMAL(12,2) NOT NULL CHECK (cop_m2 >= 0),
    fuente NVARCHAR(300) NOT NULL, es_estimado BIT NOT NULL DEFAULT 1);
CREATE UNIQUE INDEX UX_PrecProd_vigente ON dbo.PreciosProducto (planta_id, producto_id, formato_id, calidad_valor_id) WHERE hasta IS NULL;
CREATE TABLE dbo.PreciosRepuesto (precio_id INT IDENTITY CONSTRAINT PK_PrecRep PRIMARY KEY, repuesto_id INT NOT NULL REFERENCES dbo.Repuestos,
    planta_id UNIQUEIDENTIFIER NULL REFERENCES dbo.Plantas,
    desde DATE NOT NULL, hasta DATE NULL, cop_unidad DECIMAL(12,2) NOT NULL CHECK (cop_unidad >= 0), fuente NVARCHAR(300) NOT NULL);
CREATE UNIQUE INDEX UX_PrecRep_vigente ON dbo.PreciosRepuesto (planta_id, repuesto_id) WHERE hasta IS NULL;
-- Precedencia: el valor de la planta gana al general (planta_id NULL)
-- Roles: CONTABILIDAD; Permisos: VER_COSTOS (solo CONTABILIDAD y ADMINISTRADOR)
```

**Semilla (estimados, vigencia desde 2026-07-01, `es_estimado = 1`):** tarifa `UNICA` 650 COP/kWh; **`CostosUnitarios` queda vacía** (decisión del
04/12): ni `HORA_TECNICO` ni `HORA_LINEA_PARADA` se siembran (el rango 15.000–18.000 COP que dio el usuario es solo referencia para cuando lo escriba
en Administración › Tablas; sin ese valor, mano de obra sale «sin precio» en el informe mensual); sin precio general ni por formato del m²
(cerrado 04/12): precios de prueba por producto × formato × calidad (segunda = −5 %), tabla de arriba; `IVA_PCT` = 19 (parámetro sembrado en V019). `PreciosRepuesto` **vacía** (los repuestos salen «sin precio»).
**Agregado C3-9, C3-8 y semilla de precios (idempotente, todo editable):**

```sql
IF OBJECT_ID('dbo.PermisosPestana') IS NULL                                  -- C3-9: matriz usuario × pestaña de Administración › Roles
CREATE TABLE dbo.PermisosPestana (usuario_id UNIQUEIDENTIFIER NOT NULL REFERENCES dbo.Usuarios, pestana VARCHAR(20) NOT NULL,
    nivel VARCHAR(6) NOT NULL CHECK (nivel IN ('NO','VER','EDITAR')), cambiado_por UNIQUEIDENTIFIER NULL,
    cambiado_en DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME(), CONSTRAINT PK_PermPestana PRIMARY KEY (usuario_id, pestana));
-- pestana: DASHBOARD, PLANTA, EQUIPOS, BANDEJA, MANTENIMIENTO, PRODUCCION, ENERGIA, RED, ADMINISTRACION, GRAFICAS (los valores salen de CatalogosValores PESTANA)
-- Roles nuevos (MERGE): TECNICO, DIR_PRODUCCION, AUDITOR; ya existen CONSULTA, ING_MANTENIMIENTO, ADMINISTRADOR; CONTABILIDAD se crea aquí.
-- Presets por rol (filas de plantilla que aplica la consola); el administrador ve todas las pestañas y no depende de esta tabla
CREATE OR ALTER VIEW dbo.vw_CostoOportunidad AS                              -- C3-8
    -- Paros con detiene_linea = 1: minutos × CapacidadLineaFormato.piezas_min × ProduccionFormatos.area_m2 = m² perdidos
    -- × PreciosProducto vigente a la fecha del paro (supuesto: calidad PRIMERA) = COP; por paro, línea y mes.
    -- Línea APAGADA_PROGRAMA no suma; sin precio vigente, el valor queda NULL (no se estima); solo con VER_COSTOS
    ;
```

**Semilla de productos, formatos y precios** (de `investigacion_energia_y_precios/sintesis_energia_y_precio_m2.md`; **editable** desde
Energía › Precios, ninguna tabla es estática; `es_estimado = 1`, `desde = 2026-07-01`, `fuente` = «sintesis_energia_y_precio_m2 · tienda oficial,
leído 03/12/2026»; **IVA 19 %**, `IVA_PCT`): precio por **producto × formato × calidad** (`PRIMERA`/`SEGUNDA`/`TERCERA`) con vigencia.

| Formato (`ProduccionFormatos`) | PRIMERA (COP/m², sin IVA según el rótulo del C3) | SEGUNDA (−5 %) | TERCERA |
|---|---|---|---|
| 30×60 | 46.500 | 44.175 | fila sin precio hasta que el usuario lo dé |
| 60×60 | 48.000 | 45.600 | ídem |
| 31×101 | 65.500 | 62.225 | ídem |
| 58,4×118,4 | 70.900 | 67.355 | ídem |
| 19,3/29×118,4 | 78.700 | 74.765 | ídem |
| (sin formato conocido) | 55.700 (mediana) | 52.915 | ídem |

La semilla crea una fila por cada combinación de producto y formato que el minado use (los productos salen de `ProduccionProductos`); la
calidad TERCERA se siembra con `cop_m2` pendiente y queda **marcada editable** (el usuario aún no dio la regla). El precio de lista de la tienda
**no** es el precio de fábrica (pendiente de la planta). `TarifasEnergia`: 650 COP/kWh.
**Procedimientos:** listados de costos protegidos con `VER_COSTOS`; vistas de costo que multiplican los totales del mes por el
precio vigente en su fecha.
**Reversa (26):** DROP de `vw_CostoOportunidad`, de `PermisosPestana` y de las 6 tablas; borrar los roles TECNICO, DIR_PRODUCCION, AUDITOR y CONTABILIDAD y el permiso.
**Minado (supuesto solo en la demo; hoy no es posible medir contadores):** `MedidoresEnergia` **6 de línea (una por línea, `alcance = 'LINEA'`) + 1 de
planta (`alcance = 'PLANTA'`)**; ninguno de otras áreas (el CHECK admite `AREA`, pero las áreas distintas de Líneas están vacías) y
`LecturasMedidorEnergia` jul–nov simuladas, coherentes con la tabla ancha y con cobertura estable, marcadas `fuente = 'MINADO'` (se reemplazan por la
factura real); precios = solo la semilla; `CostosUnitarios` y `PreciosRepuesto` **vacíos**; `PermisosPestana` y los roles nuevos se siembran, no se minan.

---

## V031__inversor_nodo_energia_linea_conexion_vigente.sql (F07 S3, «sí» 09/12/2026; reescrita por equipo, dec. 111; sin aplicar)

Origen: boceto C3 del 08/12 y decisión 111 (**cada equipo es independiente**: energía por equipo, suma por casillas en pantalla).
Requiere V011, V012, V017, V018, V020, V026, V027 y V030. **Sin volumen nuevo** en la demo (dec. 82: tramos sin lecturas).

> «Tramo» sin más = `TramosLinea` (tramo de la cinta); `ProduccionTramos` = tramo de un lote.

**1. Tramo ↔ nodo ↔ CERO por la caja (sin cambios respecto al papel del 08/12).** «Toma» = punto de la caja (1–8). El inversor
de un tramo ocupa un punto de la caja más cercana en `TomaInversorHistorial` (`motor_id` + `equipo_id` del motor de tramo), igual
que un CERO; el nodo sale de la caja (`AsignacionNodoCaja`). Sin tabla ni columna nueva. La migración comprueba que la FK
`TomaInversorHistorial.equipo_id` apunta a `Equipos`; `sp_vx_inversor_asignar_toma` acepta cualquier tipo de equipo.
Demo: tramo de orden *k* → caja ⌈*k*/2⌉ de su línea.

**2. Motor y sonda → equipo (confirmación, sin columna nueva).** Motor: `EquipoMotorHistorial` con vigencia;
`fn_vx_motor_vigente(@equipo_id, @funcion_motor_id, @instante)`. **Sonda: el enlace ya existe** (`AsignacionSondaCero.equipo_id`
→ `Equipos` tras el renombre de V018, con `funcion_motor_id` desde V018; `sp_vx_sonda_asignar` no filtra por CERO): la migración
solo verifica su FK (error 50500 si no apunta a `Equipos`).

**3. Energía por equipo (dec. 111; `kwh_otros` descartado).**
- `fn_vx_energia_linea(@linea_id, @desde, @hasta)`: una fila **por equipo** conectado a un punto de una caja de la línea en la
  ventana (`kwh`, `seg_marcha`, `arranques`, `ventanas`, `es_cero` solo informativo). Nunca totales por tipo; un tipo nuevo entra solo.
- **Tabla nueva `ProduccionLoteEquipo`** (sello lote × mes × equipo): `lote_id`, `mes` (día 1), `equipo_id`, `equipo_num`,
  `linea_id`, `kwh`, `seg_marcha`, `arranques`, `ventanas` (> 0), `origen` (`CIERRE_LOTE` | `CIERRE_MES`), `sellado_en`, `hash`
  (SHA-256 de la fila). PK (`lote_id`, `mes`, `equipo_id`). Inalterable: `TR_ProdLoteEq_inalterable` (INSTEAD OF UPDATE, DELETE → 50400).
- `fn_vx_lote_equipo_mes(@lote_id, @mes_desde, @mes_hasta, @ahora)`: corta cada tramo del lote en los límites de mes y lee cada
  trozo con `fn_vx_energia_linea`. **Corte exacto por mes, sin prorrateo** (cada lectura de 5 min cae en su mes).
- Quién sella (solo filas con lecturas y que no existan; nunca se reescriben):
  - `sp_vx_cierre_mes_archivar`: el mes que se archiva, para todo lote con tramos en el mes (aunque siga abierto), **antes de la
    purga** de las lecturas de 5 min.
  - `sp_vx_produccion_lote_cerrar`: los meses del lote que aún no están `ARCHIVADO` (una corrección de versión no cambia nada).
- Pantalla Energía y costos: el usuario **marca casillas** (CEROS, tramos, cualquier equipo) y se suma lo marcado: por lote
  (`ProduccionLoteEquipo`) o por mes (`ResumenMensualEquipo`). La selección no se guarda.
- Se conserva para CEROS (dec. 48): `ProduccionTramos.kwh`, `ProduccionLoteCierre.kwh_ceros`, `ProduccionLoteMes.kwh`,
  `ResumenMensualLinea.kwh_ceros` y `vw_EnergiaProductoLinea` (sin cambios). Por eso `fn_vx_produccion_tramo_ceros`,
  `sp_vx_produccion_horas_confirmar` (sello de cajas y hora real), `sp_vx_compilacion_mensual` (`kwh_ceros`, `ceros_distintos`) y la
  lectura posterior a `@fin_real` de `lote_cerrar` filtran tipo CERO: sin el filtro, los tramos con punto contarían como CEROS.
- **Estados para todo equipo con inversor:** `sp_vx_estados_recalcular` deja de filtrar por CERO (`TR_LectInv_EstadoPendiente` ya no
  filtraba). `TR_ProdTramos_inalterable` no cambia.

**4. Consultas por equipo con la conexión vigente en cada instante.**
- `fn_vx_lecturas_equipo_conexion(@equipo_num, @desde, @hasta)` (antes `fn_vx_lecturas_cero`; `fn_vx_lecturas_equipo` de S2 no cambia): filas de la tabla ancha de **cualquier**
  equipo con punto, caja, línea, inversor, `motor_id`, `funcion_motor_id` y nodo vigentes en su instante. Base del contrato de
  series de S4 (Dashboard, Equipos, Gráficas, mantenimiento).
- `vw_NodoEquiposVigente` (por nodo, sus CEROS y tramos) y `fn_vx_conexion_en(@instante)` (la misma foto en una fecha pasada).

**Fuera de la V031:** vigencia de `TramosLinea.activo`; captura real de tramos (S15); órdenes de no-CEROS (no se minan, dec. 111).
**Reversa:** no se escribe (dec. 112: datos minados; si falla, se recrea `VERTEX_PRUEBA`).
**Pruebas** `tests/S3_V031_conexion_energia_pruebas.sql` (`BEGIN TRAN … ROLLBACK`): tramo en un punto de caja y su nodo; motor
vigente antes y después de un cambio; `fn_vx_lecturas_equipo_conexion` con un CERO movido de caja; energía del tramo en su propia fila;
estado de un tramo; `kwh_otros` ausente; `fn_vx_lote_equipo_mes` con un tramo que cruza junio→julio; sello inalterable (UPDATE y
DELETE → 50400); `lote_cerrar` y `cierre_mes_archivar` sellan; cajas del sello solo CEROS.
**Minado (con permiso de corrida aparte):** el bloque 1 agrega los puntos que falten y asigna los 120 inversores de tramo con
`sp_vx_inversor_asignar_toma` (desde 01/07) y deja `TramosLinea.activo` como el boceto (106 activos, 14 inactivos). Re-sellar julio:
`ProduccionLoteEquipo` de julio solo con CEROS mientras los tramos no tengan lecturas.

---

## Procedimientos y vistas que el minado y el cierre llaman (conciliación C3)

Existen desde S2, antes del minado, porque tras la purga el detalle ya no está en la base (ver V027). Se suman a los de cada migración:

| Objeto | Migración | Quién lo llama |
|---|---|---|
| `sp_vx_calendario_lineas_guardar` | V023 | minado (rotación de líneas apagadas); Producción › Calendario |
| `vw_Bandeja` | V023 | Bandeja (pendientes/resueltos, Pareto) y el minado de causas |
| `sp_vx_lugar_guardar`, `sp_vx_equipo_mover` | V024 | minado (ubicación MANUAL de los CEROS sin toma); Planta › Lugares, Bandeja «Mover» |
| `vw_EquipoLugarVigente` | V024 | Dashboard (ubicación), Planta, Equipos |
| `sp_vx_revision_confirmar` | V025 | Equipos «Confirmar revisión» |
| `vw_CicloEquipo` | V025 | Mantenimiento › Ciclo, aros del Dashboard (reinicia con `reinicia_ciclo = 1`) |
| `sp_vx_programa_modificar` | V026 | Producción › Programa del mes (edición reautenticada); el minado lo llama **1 vez por mes** con el usuario de prueba |
| `vw_CostoOportunidad` | V028 | Energía › Costo de oportunidad, cierre mensual |

---

## Resumen de la lista cerrada

| Migración | Tablas nuevas | Tablas alteradas | Minado |
|---|---|---|---|
| V017 | CatalogosValores, TramosLinea (llena `Lineas`), PuntosAcceso | Plantas, Areas, Lineas, CajasInversores, Tomas, Nodos, Dispositivos, ProduccionLotes, GraficasMensuales | llena catálogo, 8 áreas (vacías salvo Líneas), AP y **120 tramos** |
| V018 | FuncionesMotor, PerfilesEquipoFuncion, ModelosInversor, MapaRegistrosInversor, CodigosFallaInversor, EquipoRolHistorial, TiposComponente, Componentes, EquipoComponenteHistorial | **TiposEquipo (existe desde V002: se modifica)**, Inversores, PerfilesEquipo, EquiposCero → `Equipos` (+ vista), Motores, EquipoMotorHistorial, AsignacionSondaCero, TomaInversorHistorial, PerfilesRegistros y PerfilRegistroVariables → `*_V012` (+ vistas) | llena, con **placas completas**, postdata y **120 motores de tramo** con inversor y sonda (solo tablas) |
| V019 | ParametrosHistorial, UmbralesInversor | Variables, Configuracion* (valores) | llena |
| V020 | LecturasInversor5min, LecturasInversorExtra, LecturasNodo5min | RegistrosOriginales | **llena mes a mes** (Extra vacía) |
| V021 | SesionesMarcha, EventosInversor (con `origen_frecuencia` y `caudal_lh`) | IntervalosFuncionamiento (congelada) | llena (motivo ≈ 60 %, origen DESCONOCIDO, caudal NULL; ≈ 70 % de huérfanas resueltas) |
| V022 | InterrupcionesEnergiaRed, EventosTension | CortesEnergia → `CortesEnergia_V013` + vista | llena |
| V023 | CausasParo, Paros, CalendarioLineas | CambiosEstado, Equipos (marca «revisar antes de usar») | llena |
| V024 | Lugares, UbicacionesActivo, Balizas, AsignacionBalizaEquipo, EventosPostura | Nodos (`lugar_id`) | `Lugares` sembrada (coordenadas supuestas); **el minado llena** `UbicacionesActivo`, 70 + 1 balizas, postura y el receptor de banco (todo supuesto, hardware N) |
| V025 | Personal, IntervencionPersonal, Repuestos, IntervencionRepuestos, PlanesMantenimiento | IntervencionesMantenimiento | llena |
| V026 | ProgramasMensuales, CapacidadLineaFormato, ProduccionLoteCierre, ProgramaMensualHistorial | ProduccionLotes, ProduccionTramos, ProduccionTramoCajas | llena |
| V027 | ResumenMensualEquipo, ResumenMensualToma, ResumenMensualLinea, ResumenMensualNodo, ArchivosMensuales, CopiasArchivoMensual, GraficasGuardadas | CompilacionesMensuales, GraficasMensuales | llena (cierre de cada mes) |
| V028 | MedidoresEnergia, LecturasMedidorEnergia, TarifasEnergia, CostosUnitarios, PreciosProducto, PreciosRepuesto, PermisosPestana | Roles, Permisos (filas) | 6 + 1 medidores y lecturas (supuesto); precios solo semilla; `CostosUnitarios` y `PreciosRepuesto` **vacías** |

**Total: 12 migraciones, 52 tablas nuevas (48 + `PuntosAcceso`, `ProgramaMensualHistorial`, `GraficasGuardadas`, `PermisosPestana`, conciliación C3 del 04/12; el 05/12 se corrige la cuenta:
`TiposEquipo` existe desde V002 y es una modificación, no una creación), 30 tablas existentes alteradas** (recontado el 03/12: la cifra anterior de 24 no
cuadraba con esta tabla; se suman `PerfilesRegistros` y `PerfilRegistroVariables`, y el 05/12 `TiposEquipo`; `Equipos` se cuenta una vez; sin contar
valores de `Configuracion*` ni filas de `Roles`/`Permisos`), 8 vistas nuevas (`vw_LecturasInversor`, `vw_MedicionesUnificadas`, `vw_IntervalosFuncionamiento`,
`vw_EnergiaProductoLinea` y, de la conciliación C3, `vw_EquipoLugarVigente`, `vw_Bandeja`, `vw_CostoOportunidad`, `vw_CicloEquipo`) y 4 vistas de compatibilidad (`CortesEnergia`, `EquiposCero`, `PerfilesRegistros`,
`PerfilRegistroVariables`); 4 tablas renombradas (`CortesEnergia` → `CortesEnergia_V013`, `EquiposCero` → `Equipos`,
`PerfilesRegistros` → `PerfilesRegistros_V012`, `PerfilRegistroVariables` → `PerfilRegistroVariables_V012`), 1 congelada
(`IntervalosFuncionamiento`), 2 tablas del contrato retiradas (`RecepcionLotes`, `LecturasToma`).

---

## Cálculo de volumen unificado frente a 10 GB

**Límite real: 10 GB por base** (lo impone el servidor; respuesta del usuario del 03/12). Cuenta los archivos de datos, no el log.

**Supuestos (rehechos el 03/12 con la respuesta del usuario):** 6 líneas × 10 cajas = **60 cajas = 60 nodos**; **120 tomas**
con inversor (2 por caja, 20 por línea; es lo que crea V012); 70 CEROS (dato de prueba: 24 dobles + 36 simples = 84 tomas
ocupadas). Cada toma escribe su fila esté ocupada o no, así que el volumen no depende de la proporción de dobles (que es un
dato configurable); si se agregan tomas, crece en proporción. Una fila por toma
cada 5 min, en marcha o no (24/7): 288 ventanas/día, ≈ 8.760 por toma y mes. GB decimales. Bytes por fila = datos + ≈ 14 B de
cabecera y ranura + índices. «PAGE» = compresión estimada en ≈ 50 % (las tres propuestas dan 45–55 %; se mide en el minado con
`sp_estimate_data_compression_savings`). **Retención mes a mes:** el detalle de 5 min solo vive en la base durante el mes en
curso y el que se está cerrando (máximo 2 meses); después sale al archivo comprimido. Este cálculo es el régimen del esquema
nuevo. **`VERTEX_DEMO` hoy ocupa ≈ 4,15 GB de datos (≈ 41 % de 10 GB) y crecía ≈ 1,7 GB/mes con la demo de 70 CEROS**
(F04): si el volcado de S11 se hiciera sin liberar espacio, la meta de < 60 % se rompería en semanas. Por eso el charter pone
una tarea antes del volcado: detener la generación demo, archivar y purgar `Mediciones` demo y compactar, con meta < 60 %
después del volcado.

### Parte móvil: detalle de 5 min (como máximo 2 meses en la base)

| Tabla | Filas por mes | B/fila (datos + índices) | GB por mes | GB en la base (2 meses) | Con PAGE (2 meses) |
|---|---|---|---|---|---|
| LecturasInversor5min | 120 × 8.760 = 1.051.000 | 89 + 14 + 37 ≈ 140 | 0,147 | 0,29 | 0,15 |
| LecturasInversorExtra | 0 con el GA500 | ≈ 30 por variable | 0 | 0 | 0 |
| LecturasNodo5min | 60 × 8.760 = 526.000 | 45 + 10 + 21 ≈ 76 | 0,040 | 0,08 | 0,04 |
| EstadoRegistros (V008, ya PAGE) | 70 × 8.760 = 613.000 | ≈ 45 | 0,028 | 0,06 | 0,06 |
| `Mediciones` del piloto (y `ResumenMedicionHora`, transitoria: se borra con la purga) | pequeño | — | < 0,005 | 0,01 | 0,01 |
| JSON crudo comprimido (14 días) | ≈ 242.000 lotes (60 nodos) | ≈ 800 | — | 0,19 (fijo) | 0,19 |
| **Subtotal móvil** | | | | **≈ 0,63 GB** | **≈ 0,45 GB** |

### Parte permanente: lo que se queda (10 años)

| Tabla | Filas por año | B/fila | GB por año |
|---|---|---|---|
| EventosInversor (≈ 15/día/toma) | ≈ 0,66 M | ≈ 70 | 0,05 |
| SesionesMarcha y Paros (≈ 5/día/toma cada una) | ≈ 0,44 M | ≈ 150 | 0,07 |
| EstadoTramos y CambiosEstado (lista del dashboard) | ≈ 50.000 | ≈ 100 | 0,005 |
| Interrupciones, tensión, mantenimiento, producción | < 50.000 | ≈ 200 | 0,01 |
| Resúmenes mensuales (≈ 120 + 140 + 6 + 60 filas/mes), archivos y copias | ≈ 3.900 | ≈ 120 | < 0,001 |
| GraficasMensuales comprimidas (6 por mes) | 72 | ≈ 50 KB | 0,004 |
| Auditoría, parámetros, catálogos | — | — | 0,02 |
| **Total permanente** | | | **≈ 0,16 GB/año** |

### Resultado frente a 10 GB

| Horizonte | Sin comprimir | Con PAGE |
|---|---|---|
| **12 meses** | 0,63 + 0,16 ≈ **0,79 GB (8 %)** | ≈ 0,61 GB (6 %) |
| **10 años** | 0,63 + 1,6 ≈ **2,2 GB (22 %)** | ≈ 2,1 GB (21 %) |
| 10 años, **segunda planta del mismo tamaño en la misma base** | ≈ 4,4 GB (44 %) | ≈ 4,1 GB |

- Todas las variantes quedan bajo la meta del charter (< 60 %). **Regla:** `ResumenMedicionHora` no se guarda en la base; es un paso intermedio de la gráfica mensual y la purga lo borra siempre. La segunda planta **cabe en la misma base**.
- Si un cierre se atrasa, cada mes sin purgar suma ≈ 0,22 GB; el aviso de `retencion_umbral_pct` (80 %) queda muy lejos, así que
  el riesgo real es de orden, no de espacio: el minado de un mes no empieza hasta que el anterior esté `PURGADO`.
- Para comparar: con el diseño anterior (24 meses de detalle en la base) el régimen era ≈ 5,4 GB; con el esquema actual
  (`Mediciones` ≈ 715 B por fila y variable, estimado; F04 midió ≈ 560 B en `VERTEX_DEMO`, con lo que serían ≈ 125 GB/año) las
  ~30 variables del inversor no cabrían en ningún caso.
- **Fuera de la base (archivo del mes):** ≈ 7–13 MB por línea y mes comprimido (20 tomas por línea; estimado), ≈ 45–85 MB por mes con las gráficas,
  ≈ 0,55–1,0 GB por año en **cada** destino (Drive, correo 1, correo 2, USB), ≈ 5,5–10 GB a 10 años: hay que revisar el cupo de
  cada correo y de Drive y la vida útil de la USB (riesgo en el charter). Un archivo por línea cabe como adjunto de correo.
- **Motores de tramo (05/12: tablas minadas, lecturas futuras):** los 120 motores, inversores, sondas y tramos de la demo son **solo tablas**
  (decisión 82): < 1 MB en total y sin lecturas de 5 min, así que **el cálculo de arriba no cambia** (12 meses ≈ 0,79 GB; 10 años ≈ 2,2 GB). Solo si algún
  día se captura cada tramo: cada inversor más suma ≈ 1,2 MB por mes de detalle (≈ 2,5 MB en la base con 2 meses) y ≈ 1,5 MB/año de lo permanente;
  120 motores ≈ +0,3 GB móvil y +0,18 GB/año → 10 años ≈ 4,3 GB (43 %) con una planta; sigue cabiendo bajo la meta de 60 %.
  Tampoco suman volumen las 71 balizas, la postura, el receptor de banco (sin lecturas) ni los medidores y sus lecturas mensuales (decenas de filas por mes).
- **Minado** (jul–nov, mes a mes): en ningún momento hay más de 2 meses de detalle en `VERTEX_PRUEBA` (≈ 0,45 GB) más los
  totales; la restricción del contrato del 02/12 («69 CEROS desde julio no caben») desaparece.

---

## Plan del minado de julio en `VERTEX_PRUEBA` (tabla por tabla, 05/12/2026)

Regla del usuario: **sin huecos**. Todo lo de m², energía, producción, mantenimiento, gráficas y proyecciones se mina y tiene pantalla; el minado usa los
procedimientos normales (sin parámetros hechos a la medida) y no cambia configuración ni deja lecturas reales dentro de `VERTEX_PRUEBA`. Orden: V017–V028
aplicadas en la base vacía con `.bak` previo → semillas → minado de **julio** (primer mes, hasta `PURGADO`) → verificar → agosto…noviembre mes a mes.
Claves de la columna **¿Se mina?**: **Semilla** = la crea la migración; **Sí** = el minado la llena con datos coherentes; **Sí, sup.** = supuesto solo en la demo
(se reemplaza con datos reales; no cambia el esquema); **Proc.** = la llenan los procedimientos (compilación, cierre, vistas); **Vacía** = queda sin filas a propósito.

| Mig. | Tabla o columna | ¿Se mina? | Julio en `VERTEX_PRUEBA` |
|---|---|---|---|
| V017 | `Plantas`, `Areas` | Semilla | Cúcuta (`CI-CUC`); 8 áreas, solo `LINEAS` con equipos; las otras 7 **vacías** (sin equipos, sin datos) |
| V017 | `Lineas`, `CatalogosValores`, `PuntosAcceso` | Semilla / Sí | 6 líneas, catálogos, AP-1 y AP-2 (`bssid` se completa con el que reporta el nodo) |
| V017 | `CajasInversores`, `Tomas`, `Nodos`, `Dispositivos` | Sí | 60 cajas, 120 tomas, 60 nodos (activación escalonada de cada caja) |
| V017 | `TramosLinea` (+ velocidades) | Sí, sup. | 120 tramos (20 por línea, real ≈ 35); `velocidad_nominal_m_min` fija supuesta y `m_min_por_hz`; **sin lecturas** |
| V018 | `TiposEquipo`, `FuncionesMotor`, `PerfilesEquipo`, `TiposComponente` | Semilla | CERO y MOTOR_TRAMO_CORREA; BOMBA, AGITADOR, TRACCION_CORREA; SIMPLE, DOBLE, MOTOR_TRAMO; +`POSTDATA` y rodamientos |
| V018 | `ModelosInversor`, `MapaRegistrosInversor`, `CodigosFallaInversor` | Semilla | GA500 (mapa del estudio de F03, `confirmado = 0` hasta la prueba de banco) y «Por confirmar» |
| V018 | `Equipos` | Sí | 70 CEROS (24 dobles + 36 simples en toma = 84 de 120 tomas; 10 en RESERVA) y **120 motores de tramo** |
| V018 | `Equipos.tiene_postdata`, `EquipoComponenteHistorial` (pieza `POSTDATA`) | Sí, sup. | postdata en los 24 dobles |
| V018 | `Motores` | Sí | **Placas completas**: todo BOMBA = Cemer (Y, placa 480 V / 2,5 A), todo AGITADOR = Techtop (Y, 1,49 A); ambos trabajan a 440 V (decisión 90); todo AGITADOR = Techtop (solo dobles), `placa_verificada = 1`; motores de tramo con placa supuesta (`= 0`) |
| V018 | `Inversores`, `Sondas`, `AsignacionSondaCero`, `TomaInversorHistorial`, `EquipoMotorHistorial`, `EquipoRolHistorial` | Sí | bomba y agitador con GA500 y sonda; 120 inversores y 120 sondas de tramo **solo como tablas** (`Inversores.motor_id`, sin toma) |
| V018 | `Componentes` | Vacía | sin piezas serializadas hasta que el técnico las dé de alta (no es dato operativo faltante: no hay serie que inventar) |
| V019 | `ParametrosHistorial`, `UmbralesInversor`, `Variables`, `Configuracion*` | Semilla / Sí | parámetros (RSSI −75/−67, `IVA_PCT`, `HORAS_CICLO_OBJETIVO` = 2160…), 1 cambio de umbral en noviembre y **1 cambio de intervalo en un nodo** |
| V020 | `LecturasInversor5min` | Sí | 120 tomas × 8.760 ≈ 1,05 M filas por mes (los tramos **no** escriben) |
| V020 | `LecturasNodo5min` | Sí | 60 nodos × 8.760; diagnóstico (canal, heap, temperatura, latencia) y `v_alim_mv` **supuesto**; `bateria_pct` solo del piloto |
| V020 | `LecturasInversorExtra` | **Vacía** | el GA500 no necesita columnas extra (otras marcas, futuro) |
| V020 | `RegistrosOriginales.payload_comprimido` | Sí | JSON de los últimos 14 días |
| V021 | `SesionesMarcha` | Sí / Proc. | sesiones ASIGNADAS y ≈ 40 HUÉRFANAS en el último mes; ≈ 70 % resueltas con causa |
| V021 | `EventosInversor` | Sí | cambios de frecuencia (2–6 por día y CERO en marcha, más con postdata), arranques, fallas, alarmas; `motivo_valor_id` ≈ 60 %; `origen_frecuencia = DESCONOCIDO`; **`caudal_lh` NULL (vacía)** |
| V022 | `InterrupcionesEnergiaRed`, `EventosTension` | Sí / Proc. | caídas de red, cortes de planta, disparos de guardamotor, bajones; ≈ 70 % resueltos con causa |
| V023 | `CausasParo` (`activo`) | Semilla | 10 causas del diccionario §14.1 + 9 nuevas de la Bandeja (el C3 y la Tabla 3 hablan de «14»: cuadrar al aplicar), todas con `activo = 1` |
| V023 | `Paros`, `CambiosEstado` (advertencias) | Sí / Proc. | PROPUESTOS y ≈ 70 % CONFIRMADOS; 2–3 posibles sedimentaciones; `desenlace_defecto` A/B/C en SOSPECHA_DEFECTO; 1–2 DESCARTADOS con nota |
| V023 | `CalendarioLineas` | Sí | 4 activas y 2 apagadas por periodo, rotación (L3/L5 ahora, L2/L4 hace 15 días) con `sp_vx_calendario_lineas_guardar` |
| V024 | `Lugares` | Semilla / Sí, sup. | árbol Cúcuta › Líneas / Fuera de línea › Banco 1, Banco 2, Disponibles; coordenadas del dibujo del boceto (supuesto) |
| V024 | `UbicacionesActivo` | Sí | CEROS sin toma: MANUAL en Disponibles, BALIZA (supuesto) en bancos |
| V024 | `Balizas`, `AsignacionBalizaEquipo`, `EventosPostura` | Sí, sup. | 70 móviles + 1 fija de referencia en Banco 1; ACOSTADO en cada orden de mantenimiento |
| V024 | `Nodos` tipo `RECEPTOR_BANCO` | Sí, sup. | 1 receptor en Banco 1, sin lecturas |
| V025 | `Personal`, `Repuestos`, `PlanesMantenimiento` | Semilla | TEC-01…03; repuestos del §14.5 + sonda + 2 rodamientos, sin precio; plan SAP 90 d |
| V025 | `IntervencionesMantenimiento`, `IntervencionPersonal`, `IntervencionRepuestos` | Sí | preventivos ≈ cada 90 d y correctivos ligados a paros; `prioridad` ALTA ≈ 20 %; `llegada_lugar_en`; 1–2 «Confirmar revisión» |
| V026 | `ProgramasMensuales`, `ProduccionLotes` | Sí | programas confirmados de julio con las 5 variables de «Pegar programa»; lotes con stock, umbral, `m2_esperados`, duración y `fin_tentativo`; códigos `L1-2607-03` |
| V026 | `ProgramaMensualHistorial` | Sí | **1 edición reautenticada por mes** |
| V026 | `CapacidadLineaFormato`, `ProduccionLoteCierre`, `ProduccionTramos*` | Sí | capacidades por línea y formato; cierres censado ≈ digitado ± 1–3 % con tercera ≠ NULL; kWh por tramo desde la tabla ancha |
| V026 | `ProduccionProductos` (espesor, esmalte g/m², absorción, peso por litro) | **Vacía** (columnas NULL) | datos técnicos del producto: no se minan |
| V027 | `ResumenMensual*`, `CompilacionesMensuales`, `ArchivosMensuales`, `CopiasArchivoMensual`, `GraficasMensuales` | Proc. | cierre de julio: resúmenes con `linea_id`, un archivo y una gráfica por línea, **copias simuladas** (reales solo al pasar a `VERTEX_DEMO`), restauración, purga |
| V027 | `GraficasGuardadas` | Vacía | preferencias del administrador, se crean en la pestaña |
| V028 | `MedidoresEnergia`, `LecturasMedidorEnergia` | Sí, sup. | **6 de línea + 1 de planta**; lecturas mensuales `MINADO`; ninguno de otras áreas |
| V028 | `TarifasEnergia`, `PreciosProducto`, `PermisosPestana`, `Roles`/`Permisos` | Semilla | 650 COP/kWh; precios por producto × formato × calidad (`es_estimado = 1`, TERCERA sin valor); roles y permisos por pestaña |
| V028 | `CostosUnitarios` | **Vacía** | hora de técnico y de línea parada no se siembran: «sin precio» |
| V028 | `PreciosRepuesto` | **Vacía** | repuestos «sin precio» |
| V028 | `vw_CostoOportunidad`, `vw_CicloEquipo`, `vw_Bandeja`, `vw_EquipoLugarVigente`, `vw_EnergiaProductoLinea` | Proc. | se calculan sobre lo minado; sin precio vigente el valor queda NULL |

**Vacío a propósito (resumen):** datos técnicos del producto, `CostosUnitarios`, `PreciosRepuesto`, `EventosInversor.caudal_lh`, `LecturasInversorExtra`, las
7 áreas distintas de Líneas, `Componentes` y `GraficasGuardadas`. Todo lo demás de esta lista tiene dato y pantalla.
**Qué es supuesto solo en la demo (se reemplaza por lo real):** tramos y sus velocidades, motores, inversores y sondas de tramo y sus placas, balizas, postura y
receptor de banco, coordenadas de `Lugares`, medidores y sus lecturas, `v_alim_mv`, postdata en los 24 dobles, origen de la frecuencia (DESCONOCIDO).
**Volumen:** sin cambio (ver «Cálculo de volumen»): los tramos no agregan lecturas de 5 min; lo nuevo suma menos de 1 MB.
