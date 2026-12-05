# F05 · Base de datos · Diccionario de datos

Versión consolidada del 03/12/2026, en revisión y **sin aprobar**. Junta las tres propuestas independientes (agentes A1, A2
y A3) con la regla de coincidencias (3/3 o 2/3 se adopta) y las respuestas del usuario del 03/12 (agitador con inversor
propio de cualquier marca, límite real de 10 GB, retención mes a mes con archivo comprimido y copias, banco 2, **todo
ampliable desde la consola sin migraciones** y **equipo genérico**: hoy CEROS, después motores de los tramos de correa). Donde no
hubo coincidencia, el consolidador eligió y lo marca **[C]**; la lista está en `ESTADO.md`. Las migraciones que crean todo
esto están en `migraciones_en_papel.md`.

> **Conciliación con C3 (04/12/2026).** El boceto C3 aprobado se concilió con este diccionario (`../../fases/F07_implementacion/conciliacion_C3_F05_F06.md`, §1.9). Regla 20/80: no se retira nada; lo que no tiene pantalla queda con columnas NULL. Todo cabe en V017–V028 (sin migración nueva). Agregado, detalle en §15:
> - **Nombres del C3** (FALTA-1): `ZonasPlanta` → `Lugares`, `UbicacionesEquipo` → `UbicacionesActivo`, catálogo `TIPO_ZONA` → `TIPO_LUGAR`, vista `vw_EquipoLugarVigente`, `sp_vx_lugar_guardar`, `sp_vx_equipo_mover` (V024). Equivalencias en §10.
> - **Producción (V026):** `ProgramaMensualHistorial` y `sp_vx_programa_modificar` (2); 5 variables de «Pegar programa» (3); código de lote `L{línea}-{aamm}-{nn}` (4); espesor, esmalte y absorción opcionales (5); `m2_tercera` en `ProduccionTramoM2` (6).
> - **Cierre (V027):** `linea_id` en `ResumenMensualEquipo` (7); `ventanas_rssi_bajo` (13); `GraficasGuardadas` (pestaña Gráficas del administrador).
> - **Precios (V028):** `vw_CostoOportunidad` (8); `PermisosPestana` y roles `TECNICO`, `DIR_PRODUCCION`, `AUDITOR` (9); 3 calidades e IVA 19 % sin esquema (24).
> - **Bandeja (V021–V023):** causas nuevas, `causa_id`/`resuelto_*` en interrupciones, tensión y sesiones, `vw_Bandeja` (11); `sp_vx_calendario_lineas_guardar` (16).
> - **Red y nodos (V017/V019/V020/V027):** `PuntosAcceso`, `RSSI_DEBIL_DBM`, `RSSI_META_DBM` (13); batería solo del nodo PILOTO (12); `ambito = NODO` (17).
> - **V018:** placas Cemer y Techtop (14). **V025:** sonda DS18B20 (15), `prioridad` (25), `llegada_lugar_en` (26), `sp_vx_revision_confirmar` (30), `vw_CicloEquipo` (31).
> - **Retirado:** el parámetro que guardaba el resumen por hora en la base; `ResumenMedicionHora` es paso intermedio y se borra siempre con la purga. `HORAS_CICLO_OBJETIVO` = 2.160 h ya no es provisional.

## 0. Convenciones

| Tema | Regla |
|---|---|
| Hora | Todo en UTC (`DATETIME2`). La pantalla muestra la hora local de la planta (`Plantas.zona_horaria`, IANA). El instante de una lectura es la hora del RTC del nodo al cierre de la ventana de 5 min. |
| «Ahora» | Es la última llegada de datos de la planta, nunca el reloj del servidor (igual que en V013). |
| Inversores de cualquier marca | Las lecturas usan **magnitudes físicas** (frecuencia, corriente, voltaje, bus DC, potencia, par, energía, contadores), no nombres de un modelo. Qué registro alimenta cada magnitud lo dice el mapa del **modelo** de inversor (`MapaRegistrosInversor`); si un modelo no ofrece una magnitud, la columna queda NULL; si ofrece algo que no tiene columna, va a `LecturasInversorExtra`. El GA500 de Yaskawa es el primer modelo cargado. |
| Claves cortas | Las tablas de alto volumen no repiten GUID de 16 B: usan `toma_num`, `inversor_num`, `equipo_num`, `nodo_num`, `caja_num`, `linea_num`, `variable_num` (`SMALLINT IDENTITY` + `UNIQUE`, añadidas a las tablas existentes, que conservan su GUID como PK). SMALLINT coincide en 2/3; el sufijo `_num` es **[C]**. |
| Enteros escalados | En las lecturas de 5 min cada magnitud es un entero en una unidad fija que el nombre dice: `_chz` = 0,01 Hz, `_ca` = 0,01 A **[C]**, `_dv` = 0,1 V, `_v` = 1 V, `_w` = 1 W, `_wh` = 1 Wh, `_dkwh` = 0,1 kWh, `_dpct` = 0,1 %, `_dc` = 0,1 °C, `_c` = 1 °C. Las vistas `vw_*` las devuelven en unidades reales. |
| Origen | Tablas de pocas filas: `origen VARCHAR(10)` ∈ `CAPTURA`, `SISTEMA`, `MANUAL`, `MINADO`. Tablas de alto volumen: `origen TINYINT` 1 = CAPTURA, 2 = MINADO **[C]**. |
| No borrar | Las tablas de hechos llevan trigger `INSTEAD OF DELETE` (como V011–V015). La única excepción es la purga del cierre mensual (`sp_vx_purga_ejecutar`), auditada. |
| Compresión | `DATA_COMPRESSION = PAGE` en las lecturas de 5 min. |
| Hardware | **E** = existente o ya previsto (nodo ESP32 + inversor por Modbus, sonda DS18B20, RTC). **N** = nuevo. **—** = manual o calculado. |
| Todo se configura desde la consola | Plantas, líneas (una planta nueva puede tener 2 o 10), tramos, cajas, tomas, nodos, inversores, marcas y modelos con su mapa de registros, tipos de equipo, funciones de motor, umbrales y parámetros son **filas**, que el administrador crea y edita desde la consola **sin migraciones**. Ningún CHECK fija cantidades, números de línea, posiciones ni listas que el negocio amplía; ningún procedimiento supone «6 líneas», «2 tomas por caja» ni «CERO». Los CHECK que quedan son solo de coherencia (fechas, rangos físicos, `fin ≥ inicio`) y de **estados del sistema** que el código interpreta (estado de una sesión, de una orden, del cierre). Las semillas son datos iniciales editables, no reglas. Las listas cortas ampliables van en `CatalogosValores` **[C]**. |
| Equipo genérico | El objeto que se mide es un **equipo** (`Equipos`, antes `EquiposCero`) de un **tipo** (`TiposEquipo`): `CERO` hoy; `MOTOR_TRAMO_CORREA` y otros después. Motores, inversores, tomas, sondas, lecturas, sesiones, paros, mantenimiento, componentes y totales del mes cuelgan del equipo, no del CERO. El CERO es un tipo más con dos rasgos propios: es **móvil** (su línea sale de la toma vigente) y tiene **rol** (principal, auxiliar, reserva). Un equipo **fijo** (motor de tramo) tiene planta, línea y tramo propios (`TramosLinea`). |
| Retención | **MES** = detalle de 5 min: en la base solo el mes en curso y el que se está cerrando; al cerrar el mes sale de la base y queda en el archivo comprimido con sus copias (§13). **14d** = catorce días. **10a** = diez años en la base. **∞** = no se purga. |

### Regla «hechos ahora, precios después» (3/3)

Desde el primer día se guarda *cuánto*: kWh, segundos en marcha, arranques, minutos de paro con su causa, horas-hombre,
cantidad de repuestos y m². Los *precios* (tarifa de energía, hora de técnico, hora de línea parada, m², repuestos) viven
en tablas con vigencia (`desde`/`hasta`) y se aplican hacia atrás cuando se conozcan. Por eso los **totales del mes**
(kWh, horas en marcha, arranques) se quedan en la base aunque el detalle de 5 min salga: son los que necesitan los costos.

### Cierre mensual (decidido en F04 Etapa 5, V016; ampliado aquí)

1. Durante el mes, el detalle de 5 min vive en la base (`LecturasInversor5min`, `LecturasNodo5min`, `EstadoRegistros`).
2. Al cerrar el mes: la compilación escribe los totales del mes, los estados (`EstadoTramos`), la gráfica por línea y mes
   (comprimida) y genera **un archivo comprimido por línea y mes** con todo el detalle de 5 min y su huella SHA-256.
3. El archivo se copia a **Google Drive, dos correos y una USB o disco**; cada copia se verifica con la huella (§13). Los
   envíos a los correos y la copia a la USB los hace (o aprueba) el usuario cada vez.
4. Prueba de restauración: desde cada copia se descarga, se verifica la huella, se descomprime, se reimporta en una base
   temporal y se comparan filas y totales con los resúmenes del mes (diferencia 0).
5. Solo con las copias verificadas y la restauración correcta, la purga borra el detalle de 5 min de ese mes. En la base quedan los estados como los
   muestra la lista del dashboard, los eventos, paros, mantenimientos y producción con sus totales del mes.
6. El archivo del mes es la fuente fiel para entrenar agentes; la gráfica es solo para ver (no hay conversión inversa
   gráfica → datos).

Todo lo que se calcula desde el detalle de 5 min (sesiones y huérfanas, eventos y cambios de frecuencia, interrupciones,
paros y sedimentación, kWh por tramo, lote, producto y línea, puntos anómalos) se calcula **antes** del cierre: sobre un mes
purgado no se recalcula.

El minado sigue el mismo ciclo: se mina julio, se prueba y se verifica que coincida; se cierra julio (compilación, archivo,
copias, purga) y solo entonces se mina agosto, y así hasta noviembre.

### Qué se mina y qué queda vacío

| Se mina (mes a mes) en `VERTEX_PRUEBA` | Queda vacío (solo esquema o semilla) |
|---|---|
| Jerarquía y catálogos, modelos de inversor y su mapa, roles y tipo de CERO, lecturas de 5 min (inversor y nodo), sesiones, eventos del inversor, interrupciones, bajones de tensión, paros, calendario de líneas, órdenes de mantenimiento, programa mensual, cierres de lote, resúmenes mensuales, archivos del mes y sus copias; **tramos de correa** (20 por línea en la demo, ≈ 35 reales) con su motor, inversor, toma permanente y sonda, **solo tablas, sin lecturas de 5 min** (decisión 82); placas de los motores (Cemer y Techtop, leídas de la foto); **balizas BLE** (70 + 1 fija de banco), asignaciones, **postura** y receptor de banco: supuesto solo en la demo (hardware N); **coordenadas del plano** de `Lugares` (medidas del dibujo del boceto, supuesto demo); `UbicacionesActivo` (ubicación MANUAL de los CEROS sin toma y por baliza); **medidores de energía** (6 de línea + 1 de planta) y sus lecturas (supuesto demo); postdata en un subconjunto de CEROS; motivo del cambio de frecuencia (~60 %), causas resueltas (~70 %), prioridad y «llega al banco» de las órdenes, desenlace A/B/C, variables del programa, edición reautenticada del programa (1 por mes) | `LecturasInversorExtra` (el GA500 no la usa); `CostosUnitarios` y `PreciosRepuesto` (sin filas: «sin precio»); `EventosInversor.caudal_lh` (NULL: posible adquisición futura); `ProduccionProductos.espesor_mm/esmalte_g_m2/absorcion` (datos técnicos del producto); `Areas` distintas de LINEAS (sin equipos, sin datos); `Lugares` BODEGA_RESERVA y LAVADO (por confirmar). Precios de producto: valores de prueba por producto con `es_estimado = 1` y tarifa estimada de §12 |

---

## 1. Jerarquía

```
Plantas (planta actual: Cúcuta; otra planta = otra fila, con su propio número de líneas)
 └─ Lineas (N por planta; en Cúcuta 6: L1, L2 y L6 del lado del banco 1; L3, L4 y L5 del otro lado)
     ├─ TramosLinea (tramos de correa de la línea; la demo trae 20 por línea, ≈ 35 reales, cada uno con motor, inversor y sonda)
     └─ CajasInversores (N por línea; hoy 36 activas)
         ├─ Nodos (ESP32 de la caja, uno vigente por caja; AsignacionNodoCaja)
         └─ Tomas (N por caja; hoy 2 por caja, 10 cajas por línea = 120); cada toma tiene su inversor vigente (TomaInversorHistorial),
            de cualquier marca y modelo (ModelosInversor → MapaRegistrosInversor)
             └─ Motor conectado en esa toma (TomaInversorHistorial.motor_id)
                 └─ Equipo (Equipos, de un TiposEquipo)
                     · CERO (móvil, 70; su línea sale de la toma vigente; con rol)
                         ├─ Motor con función BOMBA (siempre), con su sonda
                         ├─ Motor con función AGITADOR (solo CERO_DOBLE), con su sonda y su propio inversor
                         └─ Componentes serializados (cuerpo de bomba, reductor 2K, postdata)
                     · MOTOR_TRAMO_CORREA (fijo: planta, línea y tramo propios; minado en la demo: 20 por línea, solo tablas, sin lecturas de 5 min)
                         ├─ Motor con función TRACCION_CORREA, con su inversor y su sonda
                         └─ Componentes serializados (reductor del tramo, …)
Areas = áreas de proceso con totalizador de energía (preparación de pasta, preparación de esmalte, prensado, líneas, hornos,
        selección y empaque, semielaborados y Mantenimiento; no hay área de transporte). No son un nivel de la jerarquía de cajas: las líneas
        pertenecen al área LINEAS; las demás áreas quedan vacías (sin equipos ni datos).
```

Un CERO **simple** tiene un motor (bomba) y ocupa **una toma**. Un CERO **doble** tiene bomba y agitador, cada motor con su
propio inversor y su sonda: ocupa **dos tomas** (respuesta del usuario del 03/12). Las horas, la energía y la temperatura del
agitador se miden igual que las de la bomba, cada una en la fila de su toma.

---

## 2. Tablas de jerarquía (existentes, alteradas en V017)

### Plantas

| Columna | Tipo | Nulo | Descripción | Fuente | Frecuencia | Quién la llena | Retención | Hw |
|---|---|---|---|---|---|---|---|---|
| planta_id, codigo, nombre, descripcion, activo | existentes | — | La semilla actual dice `CI-BOG` «Bogotá»; se corrige a la planta de **Cúcuta** (código por defecto `CI-CUC`, pregunta abierta) | manual | al crear | migración / administrador | ∞ | — |
| planta_num | TINYINT IDENTITY | No | Clave corta | calculado | al crear | sistema | ∞ | — |
| ciudad | NVARCHAR(80) | Sí | Ciudad (la tarifa depende del operador de red) | manual | al crear | administrador | ∞ | — |
| zona_horaria | VARCHAR(40) | No | IANA; por defecto `America/Bogota` | manual | al crear | administrador | ∞ | — |
| moneda | CHAR(3) | No | `COP` | manual | al crear | administrador | ∞ | — |
| opera_24_7 | BIT | No | 1 = trabaja 24/7 los 365 días (planta actual) | manual | al crear | administrador | ∞ | — |

### Areas

| Columna | Tipo | Nulo | Descripción | Fuente | Frecuencia | Quién | Retención | Hw |
|---|---|---|---|---|---|---|---|---|
| (UQ) | — | — | `UQ_Areas_codigo` global pasa a `(planta_id, codigo)` | — | — | migración | — | — |
| tiene_totalizador | BIT | No (def. 1) | El área tiene contador de energía propio | manual | al crear | administrador | ∞ | — |
| activo | BIT | No (def. 1) | **V017 (decisión 83).** Área apagada sin borrarla (regla 20/80): no se ofrece, la historia la conserva. Se marcan inactivas la de empacado y la de transporte si tienen referencias | manual | al cambiar | administrador | ∞ | — |

Semilla de V017 (decisión 83, 05/12): `PASTA` (preparación de pasta), `ESMALTE` (preparación de esmalte), `PRENSAS` (prensado), `LINEAS`, `HORNOS`, `SELECCION_EMPAQUE` (selección y empaque, **una sola**: la antigua de selección automática se renombra a este código y la de empacado se marca inactiva), `SEMIELABORADOS` (nueva) y `MANTENIMIENTO` (banco mecánico, se conserva); se retira el área de transporte (no se siembra; inactiva si ya tiene referencias). Un código con historia no se borra: se marca inactivo y se remapea (regla 20/80). **Origen: semilla; vacías salvo `LINEAS`** (decisión 83: no se mina nada de las demás áreas).

### Lineas (hoy 0 filas; se llena con 6)

| Columna | Tipo | Nulo | Descripción | Fuente | Frecuencia | Quién | Retención | Hw |
|---|---|---|---|---|---|---|---|---|
| linea_id, codigo, nombre | existentes | No | `L1`…`L6` | manual | al crear | migración | ∞ | — |
| planta_id | UNIQUEIDENTIFIER | No | Planta de la línea | manual | al crear | migración | ∞ | — |
| numero | TINYINT | No | Número visible dentro de la planta; `UQ (planta_id, numero)`, solo CHECK `numero > 0` (sin tope: cada planta tiene las que tenga) | manual | al crear | administrador (consola) | ∞ | — |
| linea_num | SMALLINT IDENTITY | No | Clave corta | calculado | al crear | sistema | ∞ | — |
| lado_valor_id | SMALLINT | Sí | Lado de la planta (`CatalogosValores`, catálogo `LADO_PLANTA`; en Cúcuta `MECANICO` = lado del banco 1: L1, L2, L6, y `OPUESTO` = L3, L4, L5) **[C]** | manual | al crear | administrador | ∞ | — |
| area_id | UNIQUEIDENTIFIER | No (antes Sí) | Siempre el área `LINEAS` | manual | al crear | migración | ∞ | — |
| centro_costo | VARCHAR(20) | Sí | Centro de costo contable (espera) | manual | cuando se conozca | contabilidad | ∞ | — |

### CajasInversores

| Columna | Tipo | Nulo | Descripción | Fuente | Frecuencia | Quién | Retención | Hw |
|---|---|---|---|---|---|---|---|---|
| linea_id | UNIQUEIDENTIFIER | No | FK a `Lineas`. `linea TINYINT` se conserva como copia (= `Lineas.numero`) para los procedimientos actuales | calculado | al crear | migración | ∞ | — |
| caja_num | SMALLINT IDENTITY | No | Clave corta | calculado | al crear | sistema | ∞ | — |
| guardamotor_riel | NVARCHAR(40) | Sí | Guardamotor del riel aéreo que alimenta la caja; agrupa cajas que caen juntas | manual | al instalar | mantenimiento eléctrico | ∞ | — |
| (CHECK/UQ) | — | — | Se quita `CK_Cajas_linea` (1–6); `UQ (linea, posicion)` → `UQ (linea_id, posicion)`; `UQ_Cajas_codigo` → `UQ (linea_id, codigo)`; `posicion` solo CHECK `> 0` (sin tope) | — | — | migración | — | — |
| tramo_id | INT | Sí | Tramo de correa junto al que está la caja (si aplica) | manual | al instalar | administrador | ∞ | — |

Las cajas y sus tomas se crean desde la consola: `Tomas` no tiene tope por caja (hoy 2; V017 cambia `CK_Tomas_numero` de
1–8 a `> 0`, y `CK_Cajas_posicion` de 1–10 a `> 0`) y el número esperado se deduce de las filas, no de un CHECK.

### TramosLinea (nueva, V017; **minada en la demo: 20 por línea = 120 filas**, ≈ 35 por línea en la planta real)

| Columna | Tipo | Nulo | Descripción | Fuente | Frecuencia | Quién | Retención | Hw |
|---|---|---|---|---|---|---|---|---|
| tramo_id | INT IDENTITY | No | PK | — | — | — | ∞ | — |
| linea_id | UNIQUEIDENTIFIER | No | Línea del tramo | manual | al crear | administrador | ∞ | — |
| codigo, nombre | VARCHAR(20), NVARCHAR(100) | No | `UQ (linea_id, codigo)` (p. ej. `T01`) | manual | al crear | administrador | ∞ | — |
| orden | SMALLINT | No | Orden a lo largo de la línea (CHECK `> 0`, `UQ (linea_id, orden)`) | manual | al crear | administrador | ∞ | — |
| proceso | NVARCHAR(60) | Sí | Qué hace el tramo (salida de prensa, esmaltado, entrada a horno…) | manual | al crear | administrador | ∞ | — |
| longitud_m | DECIMAL(7,2) | Sí | Longitud | manual | al crear | administrador | ∞ | — |
| activo | BIT | No (def. 1) | — | manual | al cambiar | administrador | ∞ | — |
| velocidad_nominal_m_min | DECIMAL(6,2) | Sí | **V017.** Velocidad nominal de la correa (m/min); valor fijo en la demo | manual / supuesto demo | al crear | administrador | ∞ | — |
| m_min_por_hz | DECIMAL(8,4) | Sí | **V017.** m/min de correa por Hz de salida del inversor; = `velocidad_nominal_m_min` ÷ frecuencia nominal (60 Hz). **La velocidad del tramo es fija** (`velocidad_nominal_m_min`) mientras no haya captura de tramos (decisión 82): sin lecturas de 5 min no se calcula `frec_prom_chz` × este factor; ese cálculo (desgaste de correas) entra cuando exista captura | manual / supuesto demo | al crear | administrador | ∞ | — |

**Origen en la demo (decisión 82):** minado de solo tablas: 20 tramos por línea (120), cada uno con su `MOTOR_TRAMO_CORREA` (`Equipos`, `tramo_id`), motor `TRACCION_CORREA` (`Motores`), inversor, toma permanente (`TomaInversorHistorial`) y sonda (`AsignacionSondaCero.funcion_motor_id = TRACCION_CORREA`); **no hay `LecturasInversor5min` ni `LecturasNodo5min` de los tramos** (no ocupan espacio de la parte que se purga). Mientras tanto la velocidad del tramo es la fija `velocidad_nominal_m_min`; las lecturas de tramo y la gráfica «Tramo» (velocidad, corriente, temperatura) llegan con el hardware real. El inversor de cada tramo se liga a su motor por `Inversores.motor_id` (no tiene toma). Editable en Administración › Tablas › Planta.

### CatalogosValores (nueva, V017) **[C]**

Una sola tabla para las listas cortas que el administrador amplía sin migración (en vez de un CHECK por lista).

| Columna | Tipo | Nulo | Descripción | Fuente | Frecuencia | Quién | Retención | Hw |
|---|---|---|---|---|---|---|---|---|
| valor_id | SMALLINT IDENTITY | No | PK | — | — | — | ∞ | — |
| catalogo | VARCHAR(30) | No | `LADO_PLANTA`, `TIPO_ZONA`, `ESPECIALIDAD`, `MOTIVO_OPERARIO`, `ROL_PERSONAL`, `CONCEPTO_COSTO`, `FRANJA_TARIFA`, `CALIDAD_PRODUCTO`, `ADVERTENCIA`… | manual | al crear | administrador | ∞ | — |
| codigo, nombre | VARCHAR(30), NVARCHAR(100) | No | `UQ (catalogo, codigo)` | manual | al crear | administrador | ∞ | — |
| orden, activo | SMALLINT, BIT | No | Orden en pantalla; inactivo = no se ofrece, pero la historia lo conserva | manual | al cambiar | administrador | ∞ | — |

Las columnas que apuntan aquí terminan en `_valor_id`; el procedimiento que guarda valida que el valor sea del catálogo correcto.

### Tomas, Nodos, Dispositivos y tablas con línea fija

| Tabla | Columna | Tipo | Nulo | Descripción | Fuente | Frecuencia | Quién | Retención | Hw |
|---|---|---|---|---|---|---|---|---|---|
| Tomas | toma_num | SMALLINT IDENTITY | No | Clave corta (clave de las lecturas) | calculado | al crear | sistema | ∞ | — |
| Nodos | nodo_num | SMALLINT IDENTITY | No | Clave corta | calculado | al crear | sistema | ∞ | — |
| Nodos | dispositivo_id | UNIQUEIDENTIFIER | **No** (antes Sí) | Una sola identidad del ESP32 (`Dispositivos.tipo = 'NODO'`); hoy 36 nodos sin enlace | calculado | al registrar | sp de nodos | ∞ | E |
| Nodos | tipo | VARCHAR(14) | No (def. `CAJA`) | `CAJA`, `PILOTO` (SIM-CERO010, ESP32-CERO011) o `RECEPTOR_BANCO` (receptor ESP32 del banco mecánico; CHECK ampliado en V017; ancho 14 por el nuevo valor). **Origen: semilla; el receptor de banco es supuesto en la demo (1 en Banco 1, Hw N)** | manual | al crear | administrador | ∞ | E |
| Nodos | lugar_id | INT | Sí | **V024.** Lugar donde está el nodo (FK a `Lugares`); lo usa el receptor de banco (Banco 1). NULL en los nodos de caja (su lugar sale de la caja) | manual | al crear | administrador | ∞ | N |
| Nodos | ultimo_contacto | DATETIME2(3) | Sí | Última llegada | nodo | 5 min | captura | vigente | E |
| Dispositivos | tipo | VARCHAR(30) | No | CHECK ampliado con `NODO` | — | — | migración | ∞ | E |
| ProduccionLotes, GraficasMensuales | linea_id | UNIQUEIDENTIFIER | No (tras relleno) | FK a `Lineas`; se quitan `CK_ProdLotes_linea` y `CK_GrafMensuales_linea` (1–6) | calculado | al crear | migración / sp | ∞ | — |

---

## 3. Inversores de cualquier marca (V018)

| Tabla | Columna | Tipo | Nulo | Descripción | Fuente | Frecuencia | Quién la llena | Retención | Hw |
|---|---|---|---|---|---|---|---|---|---|
| ModelosInversor | modelo_inversor_id | SMALLINT IDENTITY | No | PK | — | — | — | ∞ | — |
| ModelosInversor | marca, modelo | NVARCHAR(60) | No | `UQ (marca, modelo)`. Semilla: Yaskawa GA500; «Por confirmar» (modelo del inversor del agitador mientras no se sepa) | manual | al crear | administrador | ∞ | E |
| ModelosInversor | protocolo | VARCHAR(12) | No | `MODBUS_RTU`, `MODBUS_TCP`, `OTRO` | manual | al crear | administrador | ∞ | E |
| ModelosInversor | funciones_modbus | VARCHAR(20) | Sí | Funciones admitidas (GA500: 03, 08 y 10 hex; no admite la 04) | manual | al crear | administrador | ∞ | E |
| ModelosInversor | baudios, paridad | INT, CHAR(1) | Sí | Parámetros de comunicación por defecto | manual | al crear | electricista | ∞ | E |
| ModelosInversor | notas, activo | NVARCHAR(300), BIT | Sí / No | — | manual | — | administrador | ∞ | — |
| MapaRegistrosInversor | mapa_id | INT IDENTITY | No | PK | — | — | — | ∞ | — |
| MapaRegistrosInversor | modelo_inversor_id, variable_id | SMALLINT, UNIQUEIDENTIFIER | No | Qué variable del catálogo da ese modelo | manual | al crear el modelo | administrador | ∞ | E |
| MapaRegistrosInversor | registro, registro_alto | VARCHAR(12) | registro_alto Sí | Dirección (y la segunda palabra en valores de 32 bits, p. ej. kWh 005C + 005D) | manual (manual del fabricante) | al crear | administrador | ∞ | E |
| MapaRegistrosInversor | tipo_dato | VARCHAR(6) | No | `UINT16`, `INT16`, `UINT32`, `BITS` | manual | al crear | administrador | ∞ | — |
| MapaRegistrosInversor | escala | DECIMAL(12,6) | No | Factor del valor crudo a la unidad de la variable (p. ej. 8192 = corriente nominal) | manual | al crear | administrador | ∞ | — |
| MapaRegistrosInversor | columna_lectura | SYSNAME | Sí | Columna estándar de `LecturasInversor5min` que alimenta; NULL = va a `LecturasInversorExtra` | manual | al crear | administrador | ∞ | — |
| MapaRegistrosInversor | confirmado | BIT | No (def. 0) | 1 = comprobado en banco; 0 = tomado del manual, por confirmar | manual | al probar | electricista | ∞ | — |
| MapaRegistrosInversor | vigente_desde, vigente_hasta | DATETIME2(0) | hasta Sí | Un registro vigente por (modelo, variable) | manual | al cambiar | administrador | ∞ | — |
| Inversores | inversor_num | SMALLINT IDENTITY | No | Clave corta | calculado | al crear | sistema | ∞ | — |
| Inversores | modelo_inversor_id | SMALLINT | No (tras relleno) | Modelo del inversor (los actuales: GA500) | manual | al registrar | administrador | ∞ | E |
| Inversores | corriente_nominal_ca | SMALLINT | Sí | Corriente nominal del inversor (GA500: registro 00AB) | inversor | al primer contacto | nodo | ∞ | E |
| Inversores | corriente_motor_programada_ca | SMALLINT | Sí | Corriente del motor programada en el inversor (GA500: parámetro E2-01, **dirección por confirmar**). «Carga %» sale de la placa | inversor | al conectar y al cambiar | nodo | ∞ | E |
| Inversores | direccion_modbus | TINYINT | Sí | Dirección del esclavo (GA500: H5-01), CHECK 1–247 (rango del protocolo Modbus; el del modelo lo valida la consola) | manual | al instalar | electricista vía consola | ∞ | E |
| Inversores | motor_id | UNIQUEIDENTIFIER | Sí | **V018 (decisión 82).** Motor al que pertenece el inversor cuando no hay toma: el de cada tramo de correa (120, solo tablas). NULL en los inversores de caja | manual | al instalar | administrador | ∞ | — |
| Inversores | potencia_kw, firmware | DECIMAL(6,2), VARCHAR(20) | Sí | Datos del inversor | manual | una vez | administrador | ∞ | E |
| UmbralesInversor | umbral_id | INT IDENTITY | No | PK **[C]** | — | — | — | ∞ | — |
| UmbralesInversor | ambito | VARCHAR(8) | No | `MODELO` (vale para todos los inversores de ese modelo) o `INVERSOR` (uno solo; manda sobre el del modelo) | manual | al cambiar | administrador | ∞ | — |
| UmbralesInversor | modelo_inversor_id, inversor_id | SMALLINT, UNIQUEIDENTIFIER | según ámbito | CHECK de coherencia con el ámbito | manual | al cambiar | administrador | ∞ | — |
| UmbralesInversor | variable_id | UNIQUEIDENTIFIER | No | Variable vigilada | manual | al cambiar | administrador | ∞ | — |
| UmbralesInversor | umbral_min, umbral_max, habilitado | DECIMAL(18,6), BIT | min/max Sí | Límites en unidades reales | manual | al cambiar | administrador | ∞ | — |
| UmbralesInversor | umbral_paro, histeresis | DECIMAL(18,6) | Sí | **C3.** Valor que propone paro (NULL = solo aviso) y banda para no rebotar al volver | manual | al cambiar | administrador | ∞ | — |
| UmbralesInversor | vigente_desde, vigente_hasta, cambiado_por, motivo | — | hasta/motivo Sí | Vigencia: cambiar un umbral no recalcula meses cerrados | manual | al cambiar | administrador | ∞ | — |
| CodigosFallaInversor | codigo_falla_id, modelo_inversor_id | SMALLINT IDENTITY, SMALLINT | No | Catálogo de fallas y alarmas **por modelo** | manual | rara | migración | ∞ | — |
| CodigosFallaInversor | sigla, descripcion, grupo, es_alarma | VARCHAR(8), NVARCHAR(200), VARCHAR(14), BIT | No | GA500: oC, ov, Uv, oH1, oL1, oL2, LF, PF (siglas del estudio F03). Grupos en §14.6 | manual | rara | migración | ∞ | — |
| CodigosFallaInversor | valor_registro | SMALLINT | Sí | Número que entrega el registro de falla del modelo (GA500: 0080). **Se llena desde el manual**, no se inventa | manual | rara | administrador | ∞ | — |

Precedencia de umbrales: `INVERSOR` > `MODELO` > `ConfiguracionVariables` (por variable, como hoy).

**Una sola verdad del mapa:** V012 ya creó `PerfilesRegistros` (modelo en texto) y `PerfilRegistroVariables`. V018 copia su
contenido a `ModelosInversor` y `MapaRegistrosInversor`, rellena `Inversores.modelo_inversor_id` desde `perfil_id`, quita
`perfil_id` y renombra las dos tablas a `*_V012` (congeladas) con vistas de compatibilidad de igual nombre. Desde V018 el
mapa por modelo vive solo en `MapaRegistrosInversor`.

---

## 4. Equipos genéricos (el CERO es un tipo), rol, motores, sondas y componentes (V018)

`EquiposCero` se renombra **`Equipos`** y queda una vista `EquiposCero` (solo los de tipo CERO, mismas columnas) para que el
código actual siga funcionando mientras se adapta **[C]**. Todas las FK que hoy apuntan a `EquiposCero.equipo_id` siguen
válidas (el renombre no cambia la PK).

| Tabla | Columna | Tipo | Nulo | Descripción | Fuente | Frecuencia | Quién la llena | Retención | Hw |
|---|---|---|---|---|---|---|---|---|---|
| TiposEquipo | tipo_equipo_id | UNIQUEIDENTIFIER | No | PK existente desde V002 (**V018 es un ALTER, no una creación**) | — | — | — | ∞ | — |
| TiposEquipo | tipo_equipo_num | SMALLINT IDENTITY | No | **V018.** Clave corta (IDENTITY + UNIQUE `UQ_TipEq_num`); las FK de `FuncionesMotor`, `PerfilesEquipo`, `Equipos`, `TiposComponente` y `Repuestos` (`tipo_equipo_id` SMALLINT) apuntan a ella | calculado | al crear | sistema | ∞ | — |
| TiposEquipo | codigo, nombre | VARCHAR(30), NVARCHAR(100) | No | `CERO`, `MOTOR_TRAMO_CORREA` (semilla; el administrador agrega otros) | manual | al crear | administrador | ∞ | — |
| TiposEquipo | es_movil | BIT | No | 1 = cambia de toma y de línea (CERO): su línea sale de la toma vigente. 0 = fijo: planta, línea y tramo propios | manual | al crear | administrador | ∞ | — |
| TiposEquipo | usa_roles | BIT | No | 1 = tiene principal/auxiliar/reserva (CERO) | manual | al crear | administrador | ∞ | — |
| TiposEquipo | prefijo_codigo, activo | VARCHAR(10), BIT | No | Prefijo del código visible (`CERO-`, `MT-`) | manual | al crear | administrador | ∞ | — |
| FuncionesMotor | funcion_motor_id | SMALLINT IDENTITY | No | PK | — | — | — | ∞ | — |
| FuncionesMotor | tipo_equipo_id, codigo, nombre | SMALLINT, VARCHAR(20), NVARCHAR(60) | No | Función del motor dentro de un tipo de equipo: CERO → `BOMBA`, `AGITADOR`; MOTOR_TRAMO_CORREA → `TRACCION_CORREA`. `UQ (tipo_equipo_id, codigo)` | manual | al crear | administrador | ∞ | — |
| PerfilesEquipo | tipo_equipo_id | SMALLINT | No (tras relleno) | Tipo al que aplica el perfil | manual | al crear | administrador | ∞ | — |
| PerfilesEquipo | (filas) | — | — | `CERO_SIMPLE` (solo bomba), `CERO_DOBLE` (bomba + agitador), `MOTOR_TRAMO` (un motor). El perfil estándar actual queda como SIMPLE | manual | semilla | administrador | ∞ | — |
| PerfilesEquipo | motores_esperados, sondas_esperadas, tomas_esperadas | TINYINT | No | 1/1/1 (simple), 2/2/2 (doble), 1/1/1 (tramo); editables | manual | al crear | administrador | ∞ | — |
| PerfilesEquipoFuncion | perfil_id, funcion_motor_id | UNIQUEIDENTIFIER, SMALLINT | No | Qué funciones de motor lleva el perfil (DOBLE = BOMBA + AGITADOR) | manual | al crear | administrador | ∞ | — |
| Equipos | tipo_equipo_id | SMALLINT | No (relleno `CERO`) | Tipo del equipo | manual | al crear | administrador | ∞ | — |
| Equipos | perfil_id | UNIQUEIDENTIFIER | No (antes Sí) | Perfil del tipo (simple, doble, tramo…) | manual | al crear o reformar | mantenimiento | ∞ | — |
| Equipos | equipo_num | SMALLINT IDENTITY | No | Clave corta | calculado | al crear | sistema | ∞ | — |
| Equipos | planta_id | UNIQUEIDENTIFIER | No (tras relleno) | Planta del equipo | manual | al crear | administrador | ∞ | — |
| Equipos | linea_id | existente | Sí | Equipo fijo: su línea. Equipo móvil (CERO): **se congela**, la línea sale de la toma vigente | manual | al crear | administrador | ∞ | — |
| Equipos | tramo_id | INT | Sí | Equipo fijo: su tramo de correa (`TramosLinea`). CHECK lógico en el sp: móvil ⇒ NULL | manual | al crear | administrador | ∞ | — |
| Equipos | tiene_postdata | BIT | No (def. 0) | Lleva filtro + sensor de volumen («postdata»); solo CERO | manual | al cambiar | mantenimiento | ∞ | — |
| Equipos | revisar_antes_uso | BIT | No (def. 0) | **V023.** 1 = hubo una advertencia de posible sedimentación: no usar sin revisión. La enciende `sp_vx_paros_revisar` con la advertencia; la apaga la causa anotada por el usuario que la descarta o el cierre de una intervención de ese CERO. Al reconectarlo con la marca encendida, aviso en Cambios de estado y Distribución | calculado / manual | al ocurrir | sp / mantenimiento (auditado) | ∞ | — |
| Equipos | revisar_cambio_id, revisar_desde | UNIQUEIDENTIFIER, DATETIME2(0) | Sí | **V023.** Cambio de estado con la advertencia que encendió la marca y desde cuándo | calculado | al ocurrir | sp | ∞ | — |
| EquipoRolHistorial | rol_hist_id | INT IDENTITY | No | PK | — | — | — | ∞ | — |
| EquipoRolHistorial | equipo_id | UNIQUEIDENTIFIER | No | Equipo de un tipo con `usa_roles = 1` (hoy solo CERO) | manual | al cambiar | mantenimiento / producción | ∞ | — |
| EquipoRolHistorial | rol | VARCHAR(9) | No | §14.4 | manual | al cambiar | idem | ∞ | — |
| EquipoRolHistorial | principal_equipo_id | UNIQUEIDENTIFIER | Sí | Para un AUXILIAR: el principal al que respalda (CHECK) | manual | al cambiar | idem | ∞ | — |
| EquipoRolHistorial | linea_id | UNIQUEIDENTIFIER | Sí | Línea donde ejerce el rol (NULL en RESERVA) | manual | al cambiar | idem | ∞ | — |
| EquipoRolHistorial | desde, hasta | DATETIME2(3) | hasta Sí | Vigencia; una abierta por CERO | manual | al cambiar | idem | ∞ | — |
| EquipoRolHistorial | motivo, usuario_id, origen | — | motivo/usuario Sí | Trazabilidad | manual | — | — | ∞ | — |
| Motores | funcion_motor_id | SMALLINT | No (relleno `BOMBA`) | Función del motor (`FuncionesMotor`): BOMBA, AGITADOR, TRACCION_CORREA… | manual | al crear | mantenimiento | ∞ | — |
| Motores | tiene_reductor | BIT | No (def. 0) | El motor mueve un reductor (fallas de motor o de reductor en los tramos); el reductor serializado va en `Componentes` | manual | al crear | mantenimiento | ∞ | — |
| Motores | corriente_nominal_a | DECIMAL(6,2) | Sí (llena en bomba y agitador) | Corriente de placa del régimen en que trabaja el motor; base de «Carga %» y sobrecarga. **Cemer: 2,5 A (placa 480 V estrella Y; a 440 V de trabajo ≈ 2,7 A reales)**; **Techtop: 1,49 A (Y, 440 V; decisión 90)**. El otro régimen va en `corriente_nominal_alt_a` y `regimen_alterno_json`. **Origen: semilla (placa leída de la foto, 04/12)**; los motores de tramo quedan NULL (sin placa) | placa | una vez | mantenimiento | ∞ | — |
| Motores | voltaje_nominal_v, frecuencia_nominal_hz, polos, factor_potencia, eficiencia_pct, factor_servicio | SMALLINT / DECIMAL / TINYINT | Sí | Resto de la placa; `polos` permite RPM = f × 120 / polos. **Origen: semilla (placa)**: Cemer 480 V (estrella; 275 V Δ en el alterno), 60 Hz, 4 polos, cos φ 0,79, eficiencia 81,5 %, sin factor de servicio (—); Techtop 440 V (Y), 60 Hz, 4 polos, cos φ 0,66, eficiencia 81,1 %, FS 1,0 | placa | una vez | mantenimiento | ∞ | — |
| Motores | conexion | VARCHAR(4) | Sí | **V018 (C3 FALTA-14).** Conexión en la que trabaja el motor, CHECK `IN ('Y','D','D_Y')`: `Y` (estrella), `D` (triángulo) o `D_Y` si la placa admite las dos y no se fijó. **Cemer = `Y` (480 V, 2,5 A; decisión 81)**; **Techtop = `Y` (440 V, 1,49 A; decisión 90, reemplaza el provisional `D` 220 V)**; ambos trabajan a 440 V. Editable en Administración › Tablas. **Origen: semilla (placa)** | placa | una vez | mantenimiento | ∞ | — |
| Motores | voltaje_trabajo_v | SMALLINT | Sí | **V018 (decisión 90).** Tensión a la que trabaja el motor en la planta: **440 V** en Cemer y Techtop (la placa del Cemer dice 480 V). Base de `VOLTAJE_MOTOR.NOMINAL`. **Origen: semilla** | manual | una vez | mantenimiento | ∞ | — |
| Motores | marca, modelo, potencia_kw, corriente_nominal_alt_a | NVARCHAR(40), NVARCHAR(40), DECIMAL(6,2), DECIMAL(6,2) | Sí | **V018 (C3).** Marca y modelo (clave de la semilla), potencia de placa a 60 Hz y corriente de la otra conexión (Cemer: alterno Δ 275 V = 4,3 A, trabaja en Y 480 V = 2,5 A; Techtop: trabaja en Y 440 V = 1,49 A, alterno Δ 220 V = 2,71 A). **Origen: semilla**: Cemer `IE1-MSE90S-4`, 1,32 kW; Techtop `T713-4`, 0,55 kW | placa | una vez | mantenimiento | ∞ | — |
| Motores | regimen_alterno_json | NVARCHAR(300) | Sí | **V018.** Regímenes de placa distintos del que usa el motor: Δ 275 V / 4,3 A y 50 Hz (1,1 kW, 230/400 V, 4,6/2,7 A, 1400 rpm, ef. 75 %) en el Cemer; 230/400 V (2,58/1,49 A) y 260/440 V (2,58/1,49 A) en el Techtop. **Origen: semilla (placa)** | placa | una vez | mantenimiento | ∞ | — |
| Motores | placa_verificada | BIT | No (def. 0) | 1 = placa leída de la foto (04/12, `docs/fases/F07_implementacion/placas_motores/`); CHECK: verificada ⇒ corriente no nula. Cemer y Techtop = 1; los motores de tramo = 0 (sin placa). **Origen: semilla** | manual | una vez | mantenimiento | ∞ | — |
| Motores | rpm_nominal, clase_eficiencia | SMALLINT, VARCHAR(4) | Sí | **V018 (placa completa).** Velocidad de placa (Cemer 1680; Techtop 1715) y clase (`IE1` Cemer; `IE3` Techtop). **Origen: semilla (placa)** | placa | una vez | mantenimiento | ∞ | — |
| Motores | montaje, ip, clase_aislamiento, servicio | VARCHAR(12), VARCHAR(4), CHAR(1), VARCHAR(8) | Sí | **V018.** Montaje (`VERTICAL` Cemer; `IM_B5` Techtop), grado IP, clase de aislamiento (letra) y servicio (`S3-75 %` Cemer; `S1` Techtop). **Origen: semilla (placa)** | placa | una vez | mantenimiento | ∞ | — |
| Motores | rodamiento_de, rodamiento_nde, peso_kg, fabricado | VARCHAR(20), VARCHAR(20), DECIMAL(5,1), VARCHAR(7) | Sí | **V018.** Rodamientos del lado accionamiento y opuesto (`6205-2RS C3` bomba; `6202-2RZ C3` agitador), peso y mes de fabricación (`AAAA-MM`). **Origen: semilla (placa)** | placa | una vez | mantenimiento | ∞ | — |

Placas sembradas (V018; **verificadas con las fotos del 04/12**, todo motor `BOMBA` = Cemer y todo motor `AGITADOR` = Techtop):

| | Cemer IE1-MSE90S-4 | Techtop T713-4 |
|---|---|---|
| Función, tipo | BOMBA, vertical, T1; en CERO simple y doble | AGITADOR, horizontal con reductor (`tiene_reductor = 1`), IM B5, T2; solo CERO doble |
| Potencia, velocidad | 1,32 kW, 1680 rpm, 60 Hz | 0,55 kW, 1715 rpm, 60 Hz |
| Tensión y corriente de trabajo | **440 V (decisión 90), estrella (Y)**; placa 480 V / 2,5 A (≈ 2,7 A a 440 V) | **440 V, estrella (Y), 1,49 A** (fila 260/440 de la placa) |
| Alterno (`regimen_alterno_json`) | Δ 275 V / 4,3 A; 50 Hz: 1,1 kW, 230/400 V, 4,6/2,7 A, 1400 rpm, ef. 75 % | 380 V / 1,57 A; 230/400 V y 260/440 V: 2,58/1,49 A |
| cos φ, eficiencia, FS | 0,79, 81,5 %, — | 0,66, 81,1 %, 1,0 |
| Clase, servicio | IE1, S3-75 % | IE3, S1 |

Los motores de tramo (`TRACCION_CORREA`) se crean con marca, modelo y placa NULL (`placa_verificada = 0`): su placa se carga cuando se lea.
| EquipoMotorHistorial | funcion_motor_id | SMALLINT | No (relleno `BOMBA`) | Posición del motor en el equipo; un vigente por (equipo, función) | manual | al cambiar motor | mantenimiento | ∞ | — |
| AsignacionSondaCero | funcion_motor_id | SMALLINT | No (relleno `BOMBA`) | De qué motor es la sonda. Índice único `(equipo_id)` → `(equipo_id, funcion_motor_id)`. La tabla conserva su nombre (sirve para cualquier equipo) | manual | al asignar | administrador | ∞ | E (2.ª sonda **N** en los dobles) |
| TomaInversorHistorial | motor_id | UNIQUEIDENTIFIER | No (tras relleno) | Motor que mueve ese inversor (bomba, agitador, tracción…). Índice único `(equipo_id)` → `(equipo_id, motor_id)`: un CERO doble ocupa dos tomas; un equipo fijo queda conectado de forma permanente | manual / sesión | al conectar | administrador / captura | ∞ | E |
| TiposComponente | tipo_componente_id, codigo, nombre | SMALLINT IDENTITY, VARCHAR(30), NVARCHAR(100) | No | Catálogo de partes (§14.5) | manual | semilla | migración | ∞ | — |
| TiposComponente | es_serializado, tipo_equipo_id, perfil_id | BIT, SMALLINT, UNIQUEIDENTIFIER | tipo/perfil Sí | Se sigue pieza por pieza; a qué tipo de equipo y perfil aplica (NULL = a todos) **[C]** | manual | al crear | administrador | ∞ | — |
| Componentes | componente_id, tipo_componente_id, serie, descripcion, estado | INT IDENTITY, SMALLINT, VARCHAR(50)… | serie Sí | Piezas mayores con identidad propia | manual | al alta | mantenimiento | ∞ | — |
| EquipoComponenteHistorial | equipo_id, componente_id, desde, hasta, motivo, intervencion_id | — | hasta/intervención Sí | Qué pieza tuvo cada CERO y cuándo | manual | al cambiar | mantenimiento | ∞ | — |

---

## 5. Catálogo de variables y parámetros con vigencia (V019)

### Variables (columnas nuevas)

| Columna | Tipo | Nulo | Descripción |
|---|---|---|---|
| variable_num | SMALLINT IDENTITY | No | Clave corta (la usa `LecturasInversorExtra`) |
| fuente | VARCHAR(10) | No | `INVERSOR`, `SONDA`, `NODO`, `MANUAL`, `CALCULADO` |
| alcance | VARCHAR(6) | No | `TOMA`, `EQUIPO`, `MOTOR`, `NODO`, `LINEA` |
| es_acumulador | BIT | No | Contador que solo sube (kWh, horas, arranques): se resume con delta y último valor |
| es_estimada | BIT | No | Inferida, no medida (índice de anomalía, carga %) |
| columna_lectura | SYSNAME | Sí | Columna estándar de la tabla ancha (NULL = extra) |
| escala | DECIMAL(9,6) | No (def. 1) | Factor del entero guardado a la unidad real |

### Variables de inversor, sonda y nodo

El registro de cada variable **no** vive en `Variables` sino en `MapaRegistrosInversor`, por modelo. La columna «Registro
GA500» es la semilla del primer modelo, tomada del estudio de F03 (`docs/fases/F03_plan_implementacion/02_estudio_ga500.md`);
el nodo lee con la función 03 en bloques (0020–0028, 0041–0049).

| Código | Unidad | Fuente | Registro GA500 (semilla) | Columna en `LecturasInversor5min` | Acum. | Estim. | Estado |
|---|---|---|---|---|---|---|---|
| ESTADO_BITS | bits | INVERSOR | 0020 (bit 0 marcha, 1 reversa, 2 listo, 3 falla) | estado_bits, seg_marcha | 0 | 0 | nueva |
| FALLA_GRUPOS | bits | INVERSOR | 0021 | falla_bits | 0 | 0 | nueva |
| FRECUENCIA_REF | Hz | INVERSOR | U1-01: **0040 lo propone solo A1; no está en el estudio F03; `confirmado = 0`** | frec_ref_chz | 0 | 0 | nueva |
| FRECUENCIA_SALIDA | Hz | INVERSOR | 0041 (U1-02) | frec_prom/min/max_chz | 0 | 0 | **`FRECUENCIA_RED` se renombra** (el inversor no mide la red) |
| CORRIENTE_MOTOR | A | INVERSOR | 0042 (U1-03, 8192 = nominal) o 0026 (0,1 A): se elige en banco | corr_prom/min/max_ca, corr_desv_ca | 0 | 0 | se conserva |
| VOLTAJE_MOTOR | V | INVERSOR | 0045 (U1-06) | volt_sal_prom_dv | 0 | 0 | se redefine como voltaje de salida; nominal = tensión de trabajo de los motores (440 V ambos, decisión 90) |
| BUS_DC | V | INVERSOR | 0046 (U1-07) | bus_dc_prom_v, bus_dc_min_v | 0 | 0 | nueva |
| POTENCIA_MOT | kW | INVERSOR | 0047 (U1-08; escala por confirmar en banco) | pot_prom_w, pot_max_w | 0 | 0 | se conserva |
| PAR_PCT | % | INVERSOR | 0048 (U1-09) | par_prom_dpct | 0 | 0 | nueva |
| T_DISIPADOR | °C | INVERSOR | 0068 (U4-08) | t_disipador_max_c | 0 | 0 | nueva |
| ARRANQUES | n | INVERSOR | 0075 (U4-02; hasta 65 535) | arranques, arranques_contador | 1 | 0 | nueva |
| KWH_CONTADOR | kWh | INVERSOR | 005C + 005D (0,1 kWh + MWh) | kwh_contador_dkwh | 1 | 0 | nueva |
| HORAS_INVERSOR | h | INVERSOR | 0098/0099 | horas_oper_contador | 1 | 0 | nueva |
| HORAS_VENTILADOR | h | INVERSOR | 009A/009B | horas_vent_contador | 1 | 0 | nueva |
| FALLA_CODIGO | código | INVERSOR | 0080 (U2-01) | falla_codigo | 0 | 0 | nueva |
| ALARMA_CODIGO | código | INVERSOR | 002A (bits) y 007F (código) | alarma_codigo | 0 | 0 | nueva |
| SOBRECARGA_TERMICA | % | INVERSOR | 07D8 (U4-16) | sobrecarga_max_dpct | 0 | 0 | nueva |
| PICO_CORRIENTE | A | INVERSOR | 07CF (U4-13, 8192 = nominal) | corr_pico_arranque_ca | 0 | 0 | nueva |
| CORRIENTE_NOM_INVERSOR | A | INVERSOR | 00AB | `Inversores.corriente_nominal_ca` | 0 | 0 | nueva (no va en la tabla ancha) |
| CORRIENTE_MOTOR_PROGRAMADA | A | INVERSOR | parámetro E2-01, **dirección por confirmar** | `Inversores.corriente_motor_programada_ca` | 0 | 0 | nueva (pregunta abierta) |
| VELOCIDAD_ESTIMADA | min⁻¹ | INVERSOR | 00AC | no se guarda: = f × 120 / polos | 0 | 1 | `RPM_MOTOR` **DESHABILITADA** en lecturas |
| ENERGIA_INTERVALO | Wh | NODO (P × t) | — | energia_wh | 0 | 0 | nueva |
| SEG_MARCHA | s | INVERSOR (bit de marcha) | — | seg_marcha | 0 | 0 | nueva: base de las horas reales |
| CARGA_PCT | % | CALCULADO | — | vista: corriente ÷ nominal de placa o programada | 0 | 1 | sale de la placa (Cemer/Techtop; corriente nominal de `Motores`) o de E2-01 |
| ANOMALIA_IDX | adim. | CALCULADO | — | anomalia_idx_m (×1000) | 0 | 1 | nueva; **reemplaza a la vibración** |
| TEMP_MOTOR | °C | SONDA | — | temp_motor_prom_dc, temp_motor_max_dc | 0 | 0 | `TEMPERATURA_MOT` se conserva: es la sonda del motor de esa toma (bomba o agitador) |
| RSSI, REINICIO_CAUSA, COLA_LECTURAS, ERRORES_MODBUS, T_NODO, V_ALIM_NODO | varias | NODO | — | columnas de `LecturasNodo5min` | 0 | 0 | nuevas |
| VIBRACION_MOT | mm/s | — | — | — | — | — | **DESHABILITADA**; umbral `HABILITADO = 0` (no habrá sensor) |
| NIVEL_BATERIA | % | NODO (solo `Nodos.tipo = PILOTO`) | — | `LecturasNodo5min.bateria_pct` | 0 | 0 | **HABILITADA solo para el nodo PILOTO** (L1-C01, batería); en los demás nodos «no aplica». Aviso `BATERIA_AVISO_PCT` = 30 (V019/V020, C3 FALTA-12) |
| PIEZAS, OBS_* | — | sensor de piezas | — | siguen en `Mediciones` (V015) | — | — | sin cambio |

### ParametrosHistorial (nueva)

| Columna | Tipo | Nulo | Descripción | Fuente | Frecuencia | Quién | Retención | Hw |
|---|---|---|---|---|---|---|---|---|
| param_hist_id | INT IDENTITY | No | PK | — | — | — | ∞ | — |
| clave | VARCHAR(80) | No | Parámetro de `ConfiguracionCalculo`, `ConfiguracionVariables` o `ConfiguracionSistema` | manual | al cambiar | sp de configuración | ∞ | — |
| ambito, ambito_id | VARCHAR(10), VARCHAR(40) | ambito_id Sí | `GLOBAL`, `PLANTA`, `LINEA`, `TIPO_EQUIPO`, `EQUIPO`, `MODELO_INVERSOR`, `INVERSOR`, `VARIABLE` (cualquier parámetro se ajusta por ámbito desde la consola) | manual | al cambiar | idem | ∞ | — |
| valor | NVARCHAR(500) | No | Valor de ese periodo | manual | al cambiar | idem | ∞ | — |
| vigente_desde, vigente_hasta | DATETIME2(3) | hasta Sí | El cálculo usa el valor vigente en el instante del dato | calculado | al cambiar | idem | ∞ | — |
| cambiado_por, motivo | UNIQUEIDENTIFIER, NVARCHAR(300) | Sí | Trazabilidad (también en `Auditoria`) | manual | al cambiar | administrador | ∞ | — |

Las tablas `Configuracion*` siguen guardando el valor vigente (espejo). Los umbrales por modelo de inversor y por inversor
van en `UmbralesInversor` (§3).

---

## 6. Lecturas cada 5 minutos (V020)

### LecturasInversor5min (nueva, tabla principal del minado)

Una fila por toma con inversor y por ventana de 5 min, **en marcha o no** (se ven el stand-by conectado y los bajones del
bus DC con el motor quieto). El nodo lee el inversor cada segundo (5–10 por segundo en el arranque) según el mapa de su
modelo y envía el resumen de la ventana. Frecuencia: 5 min. Quién: nodo vía `sp_vx_captura_lote_recibir` (o minado).
Retención: **MES**. Hardware: E. Toda magnitud es NULL si el modelo no la ofrece.

| Columna | Tipo | Nulo | Descripción | Fuente |
|---|---|---|---|---|
| instante | DATETIME2(0) | No | Fin de la ventana (RTC, UTC); CHECK minuto múltiplo de 5 y segundo 0 | nodo |
| toma_num | SMALLINT | No | Toma (→ caja → línea → planta) | nodo |
| inversor_num | SMALLINT | No | Inversor vigente en la toma (→ modelo) | calculado |
| equipo_num | SMALLINT | Sí | CERO identificado por su sonda; **NULL = sesión abierta o huérfana** (reemplaza `LecturasToma`); se rellena al asociar | calculado |
| seg_marcha | SMALLINT | No | Segundos con bit de marcha en la ventana (CHECK 0–300): **base de las horas reales** | inversor |
| arranques | TINYINT | No | Arranques en la ventana | inversor |
| muestras | SMALLINT | No | Lecturas Modbus válidas (300 esperadas) | nodo |
| estado_bits, falla_bits | TINYINT, SMALLINT | No / Sí | OR de los bits de estado y de falla en la ventana | inversor |
| frec_ref_chz | SMALLINT | Sí | Referencia de frecuencia al cierre: **lo que ajusta el operario** | inversor |
| frec_prom_chz, frec_min_chz, frec_max_chz | SMALLINT | Sí | Frecuencia de salida en marcha | inversor |
| frec_cambios | TINYINT | No (0) | Cambios de referencia en la ventana (detalle en `EventosInversor`) | nodo |
| corr_prom_ca, corr_min_ca, corr_max_ca | SMALLINT | Sí | Corriente de salida en marcha | inversor |
| corr_desv_ca | SMALLINT | Sí | Desviación típica de la corriente a frecuencia estable (insumo de la anomalía) | nodo |
| corr_pico_arranque_ca | SMALLINT | Sí | Pico de corriente si hubo arranque (advertencia de posible sedimentación) | inversor |
| volt_sal_prom_dv | SMALLINT | Sí | Voltaje de salida | inversor |
| bus_dc_prom_v, bus_dc_min_v | SMALLINT | Sí | Bus DC; el mínimo revela bajones de la red | inversor |
| pot_prom_w, pot_max_w | SMALLINT | Sí | Potencia de salida | inversor |
| par_prom_dpct | SMALLINT | Sí | Par, con signo | inversor |
| sobrecarga_max_dpct | SMALLINT | Sí | Sobrecarga térmica del motor calculada por el inversor | inversor |
| energia_wh | SMALLINT | Sí | Energía integrada P × t en el nodo: **base del kWh por producto** | nodo |
| kwh_contador_dkwh, horas_oper_contador, horas_vent_contador, arranques_contador | INT | Sí | Contadores del inversor al cierre (reconstruyen kWh, horas y arranques si se pierden filas) | inversor |
| t_disipador_max_c | TINYINT | Sí | Temperatura del disipador | inversor |
| falla_codigo, alarma_codigo | SMALLINT | Sí | Primer código de falla y de alarma de la ventana (catálogo del modelo; 0 = ninguno) | inversor |
| temp_motor_prom_dc, temp_motor_max_dc | SMALLINT | Sí | Sonda DS18B20 del motor de esta toma (bomba o agitador según `AsignacionSondaCero.posicion`); NULL sin sonda | sonda |
| anomalia_idx_m | SMALLINT | Sí | Índice de anomalía ×1000, **estimado**; NULL hasta tener línea base | calculado |
| atraso_min | SMALLINT | No | Minutos entre `instante` y la llegada (> 10 = recuperada tras falta de red) | calculado |
| calidad | TINYINT | No | Bits: error Modbus, RTC sin sincronizar, recuperada, muestras < 50 % | nodo |
| origen | TINYINT | No | 1 CAPTURA, 2 MINADO | — |

Claves: `PK CLUSTERED (instante, toma_num)` PAGE; `IX (toma_num, instante)`; `IX (equipo_num, instante) INCLUDE (seg_marcha,
energia_wh) WHERE equipo_num IS NOT NULL`.

### LecturasInversorExtra (nueva, vacía con el GA500)

Variables que un modelo ofrece y no tienen columna estándar (`MapaRegistrosInversor.columna_lectura` NULL). Retención **MES**.

| Columna | Tipo | Nulo | Descripción |
|---|---|---|---|
| instante, toma_num, variable_num | DATETIME2(0), SMALLINT, SMALLINT | No | PK `(instante, toma_num, variable_num)` PAGE |
| valor_prom, valor_min, valor_max | REAL | Sí | En unidades reales |
| origen | TINYINT | No | 1/2 |

### LecturasNodo5min (nueva)

Salud del nodo y de la red Wi-Fi (para TI); una fila por nodo y ventana; también es el **latido** (reemplaza
`RecepcionLotes`: un lote = filas con el mismo `(nodo_num, recibido_en)`). Frecuencia 5 min. Retención **MES** (totales del
mes en `ResumenMensualNodo`).

| Columna | Tipo | Nulo | Descripción | Fuente | Hw |
|---|---|---|---|---|---|
| instante | DATETIME2(0) | No | RTC | nodo | E |
| nodo_num | SMALLINT | No | Nodo | nodo | E |
| recibido_en | DATETIME2(0) | No | Llegada del lote al servidor | servidor | — |
| rssi_prom_dbm, rssi_min_dbm | SMALLINT | Sí | Señal Wi-Fi (NULL = sin asociación); CHECK −120…0 | nodo | E |
| bssid | BINARY(6) | Sí | Punto de acceso al que estaba conectado | nodo | E |
| canal | TINYINT | Sí | Canal Wi-Fi | nodo | E |
| reconexiones | TINYINT | No (0) | Reconexiones Wi-Fi en la ventana | nodo | E |
| seg_sin_red | SMALLINT | No (0) | Segundos sin Wi-Fi en la ventana | nodo | E |
| causa_reinicio | TINYINT | Sí | `esp_reset_reason()` del último arranque (§14.9); en la primera ventana tras arrancar | nodo | E |
| uptime_s | INT | No | Segundos desde el arranque | nodo | E |
| cola | SMALLINT | No (0) | Lecturas guardadas sin enviar | nodo | E |
| modbus_errores | SMALLINT | No (0) | Errores o tiempos agotados al leer el inversor | nodo | E |
| latencia_ms | SMALLINT | Sí | Tiempo de respuesta del último envío | nodo | E |
| heap_libre_kb | SMALLINT | Sí | Memoria libre | nodo | E |
| t_nodo_c | TINYINT | Sí | Temperatura interna del ESP32 (aproxima la ambiente) | nodo | E |
| v_alim_mv | SMALLINT | Sí | Tensión de la fuente 110→5 V (solo con divisor) | nodo | **N** |
| bateria_pct | TINYINT | Sí | **V020 (C3).** Carga de la batería; solo en el nodo `PILOTO` (NULL en los demás); CHECK 0–100 | nodo | E (piloto) |
| origen | TINYINT | No | 1/2 | — | — |

Claves: `PK CLUSTERED (instante, nodo_num)` PAGE; `IX (nodo_num, recibido_en)`.

### Tablas existentes de captura

| Tabla | Cambio | Retención |
|---|---|---|
| Mediciones | **Se congela para la captura de cajas**: queda para el piloto (CERO-010/011) y `PIEZAS`/`OBS_*` | MES (entra en el archivo del mes) |
| RegistrosOriginales (JSON crudo) | Columna nueva `payload_comprimido VARBINARY(MAX)` (`COMPRESS()`); `raw_payload` NULL en filas nuevas | **14d** |
| PaquetesAdquisicion | Sin cambio | 14d |
| EstadoRegistros (caché V008, por registro) | Entra en la purga del cierre (antes «sobrevive a la purga») | MES |
| ResumenMedicionHora (V016, mín/prom/máx por hora) | **Paso intermedio** de la gráfica mensual y del archivo del mes; no es dato fiel. Se **borra siempre con la purga** (sin parámetro) | MES |
| EstadoTramos, CambiosEstado | Se quedan: son los estados tal como los muestra la lista del dashboard | 10a |

---

## 7. Sesiones y eventos del inversor (V021)

| Tabla | Columna | Tipo | Nulo | Descripción | Fuente | Frecuencia | Quién | Retención | Hw |
|---|---|---|---|---|---|---|---|---|---|
| SesionesMarcha | sesion_id | BIGINT IDENTITY | No | PK | — | — | — | 10a | — |
| SesionesMarcha | toma_num, inversor_num, motor_id | SMALLINT, SMALLINT, GUID | motor Sí | Dónde y qué motor (bomba o agitador) | calculado | por sesión | `sp_vx_sesiones_revisar` | 10a | E |
| SesionesMarcha | inicio, fin, ultima_lectura | DATETIME2(0) | fin Sí | Marcha continua (`seg_marcha` > 0) | calculado | por sesión | idem | 10a | E |
| SesionesMarcha | estado | VARCHAR(16) | No | `ABIERTA`, `ASIGNADA`, `HUERFANA`, `ASOCIADA_A_MANO`, `DESCARTADA`; CHECK asignada o asociada ⇒ `equipo_num` | calculado / manual | por sesión | sp / administrador | 10a | — |
| SesionesMarcha | equipo_num, sonda_id | SMALLINT, GUID | Sí | Dueño por la sonda | calculado / manual | por sesión | idem | 10a | E |
| SesionesMarcha | seg_marcha, kwh, arranques | INT, DECIMAL(10,3), SMALLINT | No | **Totales** de la sesión (quedan aunque el detalle salga) | calculado | al cerrar | sp | 10a | — |
| SesionesMarcha | arranque_pico_ca, frec_prom_chz, frec_cambios, temp_motor_max_dc | SMALLINT | Sí | Pico al arrancar, frecuencia media, cambios del operario, temperatura máxima | calculado | al cerrar | sp | 10a | — |
| SesionesMarcha | rol_cero | VARCHAR(9) | Sí | Foto del rol al arrancar | calculado | por sesión | sp | 10a | — |
| SesionesMarcha | fin_motivo | VARCHAR(12) | Sí | `PARADA`, `FALLA`, `CORTE`, `SIN_SENAL`, `DESCONEXION` | calculado | al cerrar | sp | 10a | — |
| SesionesMarcha | paro_id, asociada_por, asociada_nota, origen | — | Sí / No | Enlace y trazabilidad | — | — | — | 10a | — |
| EventosInversor | evento_id | BIGINT IDENTITY | No | PK | — | — | — | 10a | — |
| EventosInversor | toma_num, inversor_num, equipo_num | SMALLINT | equipo Sí | Dónde y qué CERO | nodo / calculado | al ocurrir | captura | 10a | E |
| EventosInversor | instante | DATETIME2(1) | No | Momento del evento | nodo | al ocurrir | captura | 10a | E |
| EventosInversor | tipo | VARCHAR(17) | No | §14.7 | inversor | al ocurrir | nodo (lista en el lote) o sp | 10a | E |
| EventosInversor | valor_antes, valor_despues | INT | Sí | Frecuencia en 0,01 Hz (cambio de consigna) o pico en 0,01 A (arranque) | inversor | al ocurrir | nodo | 10a | E |
| EventosInversor | codigo_falla_id, fin | SMALLINT, DATETIME2(0) | Sí | Para FALLA/ALARMA: código del catálogo del modelo y fin | inversor | al ocurrir | sp | 10a | E |
| EventosInversor | motivo_valor_id | SMALLINT | Sí | Catálogo `MOTIVO_OPERARIO`: `VISCOSIDAD` (alarma del postdata), `GRAMAJE`, `CAMBIO_PRODUCTO`, `OTRO` (ampliable). **Editable en Bandeja** (caso «cambio de frecuencia»). **Origen: minado en ~60 % de los cambios**; el resto queda sin motivo | manual | opcional | mantenimiento | 10a | — |
| EventosInversor | origen_frecuencia | VARCHAR(16) | No (def. `DESCONOCIDO`) | **V021 (decisión 84).** Quién hizo el cambio de frecuencia: `TECLADO_INVERSOR` (operario), `PLC_POSTDATA` (el PLC del postdata ajusta la frecuencia) o `DESCONOCIDO`. Solo lectura en Bandeja. **No se llama `origen`**: esa columna ya existe (1 captura / 2 minado). **Origen: minado/captura siempre `DESCONOCIDO`**: hoy no hay registro del GA500 que diga la fuente de la referencia (tarea en el estudio del GA500) | inversor / calculado | al ocurrir | captura | 10a | E |
| EventosInversor | caudal_lh | DECIMAL(7,2) | Sí | **V021.** Caudal del flujómetro (L/h) en el cambio de frecuencia. **Origen: vacío (NULL) sin minar**: dato de posible adquisición futura; la pantalla lo muestra «—» en gris | futuro | al ocurrir | captura | 10a | N |
| EventosInversor | origen | TINYINT | No | 1/2 | — | — | — | 10a | — |

Una sola verdad de marcha: **por toma** = `SesionesMarcha` (bit de marcha del inversor); **por CERO** = `EstadoTramos` (V008).
`IntervalosFuncionamiento` queda **congelada** (sin filas nuevas).

---

## 8. Interrupciones de energía y red, y bajones de tensión (V022)

| Tabla | Columna | Tipo | Nulo | Descripción | Fuente | Frecuencia | Quién | Retención | Hw |
|---|---|---|---|---|---|---|---|---|---|
| InterrupcionesEnergiaRed | interrupcion_id | BIGINT IDENTITY | No | PK. **Dueño único** de cortes y falta de red (reemplaza `TramosSinSenal` del contrato y la tabla `CortesEnergia`) | — | — | — | 10a | — |
| InterrupcionesEnergiaRed | alcance | VARCHAR(6) | No | `NODO`, `CAJA`, `LINEA`, `PLANTA` | calculado | 5 min | `sp_vx_interrupciones_revisar` | 10a | — |
| InterrupcionesEnergiaRed | clase | VARCHAR(14) | No | §14.8 | calculado | 5 min | idem | 10a | E |
| InterrupcionesEnergiaRed | planta_id, linea_id, caja_id, nodo_num | — | según alcance | A quién afecta | calculado | 5 min | idem | 10a | — |
| InterrupcionesEnergiaRed | inicio, fin, duracion_min | DATETIME2(3), calculada PERSISTED | fin Sí | Tramo (fin NULL = en curso) | calculado | 5 min | idem | 10a | — |
| InterrupcionesEnergiaRed | nodos_afectados, tomas_en_marcha, lecturas_recuperadas, causa_reinicio | INT / TINYINT | causa Sí | Tamaño, impacto y evidencia | calculado | 5 min | idem | 10a | E |
| InterrupcionesEnergiaRed | causa | VARCHAR(16) | Sí | `RED_EXTERNA`, `INTERNA`, `GUARDAMOTOR_RIEL`, `GUARDAMOTOR_CAJA`, `WIFI_PLANTA`, `PROGRAMADA`, `DESCONOCIDA` | manual | al clasificar | mantenimiento | 10a | — |
| InterrupcionesEnergiaRed | clasificado_por, clasificado_en, nota, origen | — | Sí / No | Trazabilidad | manual | — | — | 10a | — |
| EventosTension | evento_id, alcance | BIGINT IDENTITY, VARCHAR(6) | No | `TOMA`, `CAJA`, `LINEA`, `PLANTA` (agrupa tomas que lo vieron a la vez) | calculado | 5 min | sp sobre lecturas | 10a | — |
| EventosTension | planta_id, linea_id, caja_id, toma_num | — | según alcance | Dónde | calculado | 5 min | idem | 10a | — |
| EventosTension | inicio, fin | DATETIME2(0) | fin Sí | Bajón sin corte | inversor | 5 min | idem | 10a | E |
| EventosTension | bus_dc_min_v, bus_dc_tipico_v, tomas_afectadas | SMALLINT | No | Profundidad y alcance | inversor / calc. | 5 min | idem | 10a | E |
| EventosTension | origen_deteccion | VARCHAR(12) | No | `ALARMA_UV`, `BUS_DC_BAJO`, `BROWNOUT_NODO` | calculado | 5 min | idem | 10a | E |
| CortesEnergia | — | **VISTA** | — | Compatibilidad: `InterrupcionesEnergiaRed` con clase `ENERGIA_PLANTA`; la tabla de V013 se renombra `CortesEnergia_V013` | calculado | — | — | — | — |

El voltaje lo da el inversor: no se mide la red aparte (respuesta del usuario §6).

---

## 9. Paros, causas y calendario de líneas (V023)

| Tabla | Columna | Tipo | Nulo | Descripción | Fuente | Frecuencia | Quién | Retención | Hw |
|---|---|---|---|---|---|---|---|---|---|
| CausasParo | causa_id, codigo, nombre | SMALLINT IDENTITY, VARCHAR(30), NVARCHAR(100) | No | Catálogo único (§14.1) | manual | semilla | migración | ∞ | — |
| CausasParo | grupo | VARCHAR(14) | No | `PRODUCCION`, `CALIDAD`, `MANTENIMIENTO`, `FALLA`, `OPERACION`, `ENERGIA`, `PROGRAMA`, `PENDIENTE` | manual | semilla | migración | ∞ | — |
| CausasParo | planificado, es_falla | BIT | No | Pérdida de disponibilidad o no; entra o no en MTBF | manual | semilla | migración | ∞ | — |
| CausasParo | firma | NVARCHAR(300) | Sí | Regla automática que la sugiere | manual | semilla | migración | ∞ | — |
| CausasParo | activo | BIT | No (def. 1) | **V023 (decisión 85; la tabla nace en V023, no en V021).** Causa «apagada» sin borrarla: no se ofrece al anotar, pero la historia la conserva; columna «Activa» de Administración › Tablas › Mecánico y mantenimiento. **Origen: semilla (todas 1)** | manual | al cambiar | administrador | ∞ | — |
| Paros | paro_id | BIGINT IDENTITY | No | PK | — | — | — | 10a | — |
| Paros | alcance | VARCHAR(6) | No | `EQUIPO` (CERO, motor de tramo o cualquier otro tipo), `TOMA`, `CAJA`, `TRAMO`, `LINEA`, `PLANTA` (CHECK de coherencia con el objeto; `tramo_id` nueva, NULL salvo alcance TRAMO) | calculado / manual | por paro | sp / mantenimiento | 10a | — |
| Paros | planta_id, linea_id, caja_id, toma_id, equipo_id | UNIQUEIDENTIFIER | según alcance | A quién afecta | calculado | por paro | sp | 10a | — |
| Paros | inicio, fin | DATETIME2(0) | fin Sí | Del fin de una sesión al inicio de la siguiente (o desconexión y reconexión) | calculado | por paro | sp | 10a | E |
| Paros | conectado | BIT | No | El CERO seguía en la toma (stand-by) o fue retirado | calculado | por paro | sp | 10a | E |
| Paros | rol_cero, detiene_linea | VARCHAR(9), BIT | Sí / No | Rol al parar; 1 si era PRINCIPAL con la línea activa | calculado / manual | por paro | sp | 10a | — |
| Paros | estado | VARCHAR(10) | No | `PROPUESTO` (sistema), `CONFIRMADO` (usuario; exige causa), `DESCARTADO` | calculado / manual | por paro | sp / mantenimiento | 10a | — |
| Paros | causa_sugerida_id, puntaje_firma | SMALLINT, TINYINT | Sí | Sugerencia automática y su puntaje (0–100) | calculado | por paro | sp | 10a | — |
| Paros | causa_id | SMALLINT | Sí | Causa confirmada (relleno posterior permitido) | manual | después | mantenimiento | 10a | — |
| Paros | desenlace_defecto | CHAR(1) | Sí | Solo con SOSPECHA_DEFECTO: `A` desapareció con anomalía, `B` desapareció sin anomalía, `C` siguió (no era el CERO) | manual | al cerrar | mantenimiento / producción | 10a | — |
| Paros | sesion_id, interrupcion_id, intervencion_id, cambio_id | — | Sí | Enlaces a lo que lo explica | calculado | por paro | sp | 10a | — |
| Paros | nota, clasificado_por, clasificado_en, origen | — | Sí / No | «Información de relleno»; retroactivo permitido | manual | — | mantenimiento | 10a | — |
| CalendarioLineas | cal_id, linea_id, desde, hasta | INT IDENTITY, GUID, DATETIME2(0) | hasta Sí | Periodo; uno vigente por línea | manual | al cambiar el programa | producción | ∞ | — |
| CalendarioLineas | estado | VARCHAR(16) | No | `ACTIVA`, `APAGADA_PROGRAMA` (**no es falla**), `PARO_PROGRAMADO` | manual | idem | producción | ∞ | — |
| CalendarioLineas | motivo, registrado_por, origen | — | Sí / No | Formato que obligó a encenderla, etc. | manual | idem | producción | ∞ | — |
| CambiosEstado | causa_id, paro_id | SMALLINT, BIGINT | Sí | Enlaza el aviso de V013 al catálogo único; `motivo` queda por compatibilidad (§14.1). La causa la anota el usuario al revisar | manual | al clasificar | mantenimiento | ∞ | — |
| CambiosEstado | advertencia_valor_id | SMALLINT | Sí | **Advertencia, no diagnóstico** (catálogo `ADVERTENCIA` de `CatalogosValores`): `POSIBLE_SEDIMENTACION` (motor en estado normal con pico de corriente o par al arrancar ≥ `SEDIM_PICO_FACTOR`, editable por modelo de inversor, inversor o equipo), `PICO_VOLTAJE`, `RECALENTAMIENTO`, `SOBRECORRIENTE` (umbrales de `UmbralesInversor`); ampliable. Sin minutos de reposo previos (el CERO puede usarse como tanque) | calculado | al ocurrir | sp | ∞ | E |
| CambiosEstado | refuerzos | TINYINT | Sí | 0–3 secuencias que refuerzan la posible sedimentación: desconexión o sonda retirada tras el pico, apagado a los 30–40 min, acostado (con baliza; tras pico y desconexión refuerza, no es mantenimiento) | calculado | al ocurrir | sp | ∞ | E (+N postura) |
| CambiosEstado | evento_id | BIGINT | Sí | Arranque (`EventosInversor`) que originó la advertencia | calculado | al ocurrir | sp | ∞ | — |

Disponibilidad y OEE se calculan sobre las horas con línea `ACTIVA` (24/7 menos `APAGADA_PROGRAMA`). Sin tabla de turnos.
Hoy hay **4 líneas activas y 2 apagadas por programa** (dato del usuario del 03/12). **Cuáles 2 es alternativo** (cerrado
04/12): cambia por periodo (p. ej. hoy L3 y L5; hace 15 días L2 y L4; también L1, L2 o L5) y el administrador lo marca en
`CalendarioLineas`; no hay pareja fija por defecto. En el minado se alternan parejas distintas por periodo.

---

## 10. Lugares, ubicación y postura (V024)

Nombres del C3 (04/12): `Lugares` = antes `ZonasPlanta`; `UbicacionesActivo` = antes `UbicacionesEquipo`; `TIPO_LUGAR` = antes `TIPO_ZONA`. Los nombres viejos se conservan **solo como vistas de compatibilidad** (nada se retira).

| Tabla | Columna | Tipo | Nulo | Descripción | Fuente | Frecuencia | Quién | Retención | Hw |
|---|---|---|---|---|---|---|---|---|---|
| Lugares | lugar_id (antes zona_id), planta_id, codigo, nombre, tipo_valor_id | INT IDENTITY, GUID, VARCHAR(20), NVARCHAR(100), SMALLINT | No | Catálogo `TIPO_LUGAR`: `PLANTA`, `ZONA`, `LINEA`, `FUERA_LINEA`, `TRAMO`, `CAJA`, `BANCO`, `DISPONIBLES`, `BODEGA`, `LAVADO`, `OTRA` (§14.10; ampliable) | manual | semilla / plano | administrador | ∞ | — |
| Lugares | padre_lugar_id | INT | Sí | **V024.** Árbol: Cúcuta › Líneas › Línea n; Cúcuta › Fuera de línea › Banco 1, Banco 2, Disponibles | manual | semilla | administrador | ∞ | — |
| Lugares | linea_id, caja_id, x_m, y_m, ancho_m, alto_m, referencia | — | Sí | Rectángulo en el plano y descripción textual. **Origen: supuesto demo** (medidas del dibujo del boceto) hasta tener el plano real; editable en Administración › Tablas › Planta | manual | plano | administrador | ∞ | — |
| UbicacionesActivo | ubicacion_id, tipo_activo, activo_id, lugar_id, desde, hasta | BIGINT IDENTITY, VARCHAR(12), UNIQUEIDENTIFIER / INT… | hasta Sí | **V024.** Dónde estuvo un activo: `tipo_activo` = `CERO` (equipo), `NODO`, `CAJA`, `COMPONENTE`; una vigente por activo. Los CEROS fijos no la usan | baliza / sonda / manual | al cambiar | sistema / usuario | 10a | **N** (baliza) |
| UbicacionesActivo | confianza_pct, fuente | TINYINT, VARCHAR(7) | No | `SONDA`, `BALIZA`, `MANUAL`; sin RSSI crudo. **El minado llena la `MANUAL`** de los CEROS sin toma (Banco 1/2, Disponibles) | calculado / manual | al cambiar | sistema | 10a | — |
| UbicacionesActivo | nota | NVARCHAR(200) | Sí | Nota de «Mover equipo…» | manual | al mover | usuario | 10a | — |
| vw_EquipoLugarVigente | (vista) | — | — | **V024.** Lugar vigente de cada CERO: toma vigente (`TomaInversorHistorial`) > ubicación manual/baliza (`UbicacionesActivo`) | calculado | — | — | — | — |
| sp_vx_lugar_guardar, sp_vx_equipo_mover | (procedimientos) | — | — | **V024.** Alta/edición de un lugar y «Mover equipo…» (cierra la ubicación vigente y abre otra; audita en `AuditoriaAcciones`) | — | — | — | — | — |
| Balizas | baliza_id, mac, modelo, pila_tipo, pila_instalada_en, estado | — | fechas Sí | Activo BLE nRF52 con acelerómetro. **Origen: supuesto demo** (70 móviles, una por CERO, + 1 fija de banco); Hw N | manual | al alta | administrador | ∞ | **N** |
| Balizas | pila_pct, ultima_lectura_en | TINYINT, DATETIME2(0) | Sí | **V024.** Pila (%) y última vez vista (pantalla «Baliza: MAC, pila %, última vez vista»). Supuesto demo | baliza | por lectura | sistema | ∞ | **N** |
| Balizas | es_referencia, lugar_id | BIT (def. 0), INT | lugar Sí | **V024.** Baliza **fija de referencia** del banco mecánico (`es_referencia = 1`, `lugar_id` = Banco 1); una fija no tiene `AsignacionBalizaEquipo`. La móvil lleva `lugar_id` NULL. Supuesto demo (1), Hw N | manual | al alta | administrador | ∞ | **N** |
| AsignacionBalizaEquipo | baliza_id, equipo_id, desde, hasta | — | hasta Sí | Baliza pegada a cada equipo móvil (CERO), junto a la sonda. **Origen: supuesto demo** (70 asignaciones) | manual | al cambiar | administrador | ∞ | **N** |
| EventosPostura | postura_id, equipo_id, inicio, fin, postura, angulo_max_gr | — | fin Sí | `ACOSTADO` o `INCLINADO`; **regla: acostado y sin conexión = mantenimiento** (> `POSTURA_MANT_MIN` = 30 min; mantenimiento o lavado probable). **Origen: supuesto demo** (un acostado por cada orden de mantenimiento); Hw N | baliza | al ocurrir | sistema | 10a | **N** |

**Receptor y baliza fija del banco (supuesto demo, Hw N):** `Nodos.tipo = 'RECEPTOR_BANCO'` con `Nodos.lugar_id` = Banco 1 recibe a las balizas de los CEROS que llegan al banco; la baliza fija (`es_referencia = 1`) le da la referencia de alcance. Prueba de alcance baliza↔banco de 8–10 m pendiente (charter S13). `UbicacionesActivo.fuente = BALIZA` se llena en la demo con los CEROS del banco.

Mientras no haya baliza, la ubicación de un CERO conectado sale de la toma y su sonda (`vw_EquipoLugarVigente`), sin escribir en estas tablas; la de un CERO fuera de línea es la `MANUAL`.

---

## 11. Mantenimiento como orden (V025) y producción (V026)

### Mantenimiento

| Tabla | Columna | Tipo | Nulo | Descripción | Fuente | Frecuencia | Quién | Retención | Hw |
|---|---|---|---|---|---|---|---|---|---|
| IntervencionesMantenimiento | clase | VARCHAR(12) | No | `PREVENTIVO` (SAP), `CORRECTIVO`, `INSPECCION`; reemplaza `subtipo` libre | manual | por orden | mantenimiento | 10a | — |
| IntervencionesMantenimiento | tipo_mantenimiento | existente | No | Se lee como **especialidad** `MECANICO`/`ELECTRICO` | — | — | — | — | — |
| IntervencionesMantenimiento | numero_sap | VARCHAR(20) | Sí | Número de la orden SAP, digitado (sin integración) | manual | por orden | mantenimiento | 10a | — |
| IntervencionesMantenimiento | estado | VARCHAR(16) | No | `ABIERTA`, `EN_CURSO`, `ESPERA_REPUESTO`, `CERRADA`, `ANULADA`; CHECK cerrada ⇒ `fecha_fin` | manual | al cambiar | mantenimiento | 10a | — |
| IntervencionesMantenimiento | lugar_zona_id | INT | Sí | FK a `Lugares.lugar_id` (nombre de columna conservado): `BANCO_1`, `BANCO_2` o en la línea | manual | por orden | mantenimiento | 10a | — |
| IntervencionesMantenimiento | tipo_componente_id, causa_id, paro_id | SMALLINT, SMALLINT, BIGINT | Sí | Qué se intervino y por qué | manual / calc. | por orden | mantenimiento | 10a | — |
| IntervencionesMantenimiento | retirado_en, regreso_en | DATETIME2(0) | Sí | Fuera de servicio = reparación + espera de repuestos; CHECK regreso ≥ retirado | manual | por orden | mantenimiento | 10a | — |
| IntervencionesMantenimiento | trabajo_min, espera_repuesto_min | INT | Sí | Minutos de trabajo real y de espera (un «día» puede ser 16 o 24 h: se guarda en minutos) | manual | por orden | mantenimiento | 10a | — |
| IntervencionesMantenimiento | es_retroactivo | existente | No | **Ahora permitido** (se quita `CK_IntMant_retroactivo`); auditado | manual | — | — | 10a | — |
| IntervencionesMantenimiento | origen | VARCHAR(10) | No | `MANUAL`, `MINADO` | — | — | — | 10a | — |
| Personal | personal_id, codigo, rol_valor_id, especialidad_valor_id, usuario_id, activo | INT IDENTITY, VARCHAR(20), SMALLINT… | usuario Sí | Técnicos sin login: solo código (TEC-01…), **sin datos personales** | manual | al alta | administrador | ∞ | — |
| IntervencionPersonal | intervencion_id, personal_id, horas | GUID, INT, DECIMAL(6,2) | No | Horas-hombre (1 técnico, a veces 2); CHECK 0 < horas ≤ 200 | manual | por orden | mantenimiento | 10a | — |
| Repuestos | repuesto_id, codigo, nombre, tipo_componente_id, unidad, tipo_equipo_id, perfil_id, codigo_sap, activo | INT IDENTITY… | sap Sí | Catálogo (§14.5), sin precio | manual | semilla | migración | ∞ | — |
| IntervencionRepuestos | intervencion_id, repuesto_id, cantidad, sin_existencia | GUID, INT, DECIMAL(9,2), BIT | No | Consumo por orden y si faltó en almacén | manual | por orden | mantenimiento | 10a | — |
| PlanesMantenimiento | plan_id, perfil_id, equipo_id, base, cada_dias, cada_horas, vigente_desde, vigente_hasta | — | según base | `CALENDARIO` (SAP, 90 días: supuesto) o `HORAS` (propuesta de VERTEX) | manual | rara | mantenimiento | ∞ | — |

Un ciclo de mantenimiento nace solo de una orden con `reinicia_ciclo = 1` (o, más adelante, de una postura confirmada);
**nunca de un hueco de datos**.

### Producción

| Tabla | Columna | Tipo | Nulo | Descripción | Fuente | Frecuencia | Quién | Retención | Hw |
|---|---|---|---|---|---|---|---|---|---|
| ProgramasMensuales | programa_id, planta_id, mes | INT IDENTITY, GUID, DATE (día 1) | No | Un programa por planta y mes | manual | mensual | programador de producción | ∞ | — |
| ProgramasMensuales | estado | VARCHAR(10) | No | `BORRADOR` → `CONFIRMADO` (**inmutable**; carga deshabilitada para ese mes) | manual | mensual | idem | ∞ | — |
| ProgramasMensuales | filas, m2_total, archivo_hash, cargado_por, cargado_en, confirmado_por, confirmado_en | — | confirmado Sí | Resumen mostrado antes de aceptar y huella del archivo | calculado | mensual | sp | ∞ | — |
| ProduccionLotes | programa_id | INT | Sí (lotes V015) | Programa que lo creó | calculado | por lote | sp | ∞ | — |
| ProduccionLotes | m2_necesidad, m2_stock | DECIMAL(12,2) | necesidad Sí / stock No (def. 0) | m² vendidos y m² adicionales para stock | manual | por lote | producción | ∞ | — |
| ProduccionLotes | umbral_pct | DECIMAL(5,2) | No (def. 10) | % de segunda, tercera y rotura; CHECK 0–100 | manual | por lote | producción | ∞ | — |
| ProduccionLotes | m2_esperados | calculada PERSISTED | — | (necesidad + stock) × (1 + umbral/100) | calculado | — | — | ∞ | — |
| ProduccionLotes | duracion_estimada_h | DECIMAL(8,2) | Sí | m² esperados ÷ (piezas/min × área de la pieza × 60) | calculado | por lote | sp | ∞ | — |
| ProduccionLotes | fin_tentativo | DATETIME2(0) | Sí | **V026 (decisión 88).** Fecha tentativa de fin = inicio + `duracion_estimada_h`; columna del Programa del mes junto a `m2_stock`, `umbral_pct`, `m2_esperados` y `duracion_estimada_h`. **Origen: calculado (procedimiento)** | calculado | por lote | sp | ∞ | — |
| CapacidadLineaFormato | cap_id, linea_id, formato_id, piezas_min, vigente_desde, vigente_hasta | — | hasta Sí | Velocidad nominal por línea y formato | manual | al cambiar | producción | ∞ | — |
| ProduccionLoteCierre | lote_id, version | INT FK, TINYINT; PK (lote_id, version) | No | Cierre del lote; **inmutable** (trigger sin UPDATE ni DELETE). Una corrección es una fila nueva `version + 1` con `corrige_motivo` obligatorio; vale la versión más alta y los KPI la muestran como «corregido» | manual | al cerrar | producción | ∞ | — |
| ProduccionLoteCierre | corrige_motivo | NVARCHAR(300) | Sí (No si version > 1) | Por qué se corrigió | manual | al corregir | administrador | ∞ | — |
| ProduccionLoteCierre | m2_censado_primera, _segunda, _tercera, _rotura | DECIMAL(12,2) | tercera Sí | De la clasificadora | manual | al cerrar | producción | ∞ | — |
| ProduccionLoteCierre | m2_digitado_primera, _segunda, _tercera, _rotura | DECIMAL(12,2) | tercera Sí | Digitados | manual | al cerrar | producción | ∞ | — |
| ProduccionLoteCierre | kwh_ceros, horas_marcha_ceros, ceros_usados | DECIMAL(12,3), DECIMAL(10,2), SMALLINT | Sí | Energía y horas reales del lote (Σ tramos) | calculado | al cerrar | sp | ∞ | — |
| ProduccionTramos | kwh | DECIMAL(12,3) | Sí | Energía de los CEROS de la línea en el tramo, escrita una vez al sellar | calculado | al sellar | sp | ∞ | E |
| ProduccionTramoCajas | kwh, seg_marcha, arranques, rol_cero | DECIMAL(12,3), INT, SMALLINT, VARCHAR(9) | Sí | Por CERO del tramo (foto sellada) | calculado | al sellar | sp | ∞ | E |

Los m² de los KPI salen del **cierre del lote** (censado y digitado), no del sensor de piezas.

---

## 12. Medidores de energía, precios y costos (V028)

| Tabla | Columna | Tipo | Nulo | Descripción | Fuente | Frecuencia | Quién | Retención | Hw |
|---|---|---|---|---|---|---|---|---|---|
| MedidoresEnergia | medidor_id, planta_id, codigo, alcance, linea_id, area_id | INT IDENTITY, GUID, VARCHAR(20), VARCHAR(6)… | linea/area Sí | `LINEA`, `AREA`, `PLANTA`: la tabla admite los tres alcances. **Origen: supuesto demo (decisión 86): 6 de `LINEA` (L1–L6) + 1 de `PLANTA`; ninguno de otras áreas** (las áreas distintas de LINEAS quedan sin medidor hasta tener su contador) | manual | al crear | administrador | ∞ | — (existente en planta) |
| LecturasMedidorEnergia | medidor_id, periodo_desde, periodo_hasta, kwh, fuente, registrado_por | — | No | **Origen: supuesto demo** (jul–nov, `fuente = MINADO`; la factura real los reemplaza). **Hecho**: consumo del contador en el periodo. El contador de línea incluye otros consumos además de los CEROS: con VERTEX se calcula la **cobertura** (Σ kWh de inversores medidos ÷ kWh del contador), que debe ser estable mes a mes (± 5 puntos); no un cuadre ± 5 % directo | manual | mensual | mantenimiento eléctrico / contabilidad | ∞ | — |
| TarifasEnergia | tarifa_id, planta_id, franja_valor_id, desde, hasta, cop_kwh, fuente, es_estimado | — | hasta Sí | Catálogo `FRANJA_TARIFA`: `UNICA`, `PUNTA`, `FUERA_PUNTA` | manual | al cambiar | contabilidad | ∞ | — |
| CostosUnitarios | costo_id, planta_id, concepto_valor_id, desde, hasta, valor_cop, valor_min_cop, valor_max_cop, fuente, es_estimado | — | planta/valores Sí | Catálogo `CONCEPTO_COSTO`: `HORA_TECNICO`, `HORA_LINEA_PARADA` (ampliable); valor o rango. `planta_id` NULL = todas las plantas; el de la planta manda | manual | al cambiar | contabilidad | ∞ | — |
| PreciosProducto | precio_id, planta_id, producto_id, formato_id, calidad_valor_id, desde, hasta, cop_m2, fuente, es_estimado | — | planta/producto/formato/hasta Sí | `PRIMERA`, `SEGUNDA`, `TERCERA`. Producto y formato **obligatorios**: no hay precio general, por formato ni promedio (cerrado 04/12, regla del usuario). Precio **sin IVA**; el IVA sale del parámetro `IVA_PCT` = 19 (Colombia, editable con vigencia). `planta_id` NULL = todas | manual | al cambiar | contabilidad | ∞ | — |
| PreciosRepuesto | precio_id, planta_id, repuesto_id, desde, hasta, cop_unidad, fuente | — | planta/hasta Sí | Precio por unidad; `planta_id` NULL = todas | manual | al cambiar | contabilidad | ∞ | — |
| *Origen de las tablas de §12* | — | — | — | `CostosUnitarios` y `PreciosRepuesto`: **vacías**; `TarifasEnergia` y `PreciosProducto`: semilla/minado con `es_estimado = 1`; medidores y lecturas: supuesto demo | — | — | — | — | — |
| Roles / Permisos | rol `CONTABILIDAD`, permiso `VER_COSTOS` | — | — | Solo contabilidad y el administrador ven cifras en pesos | — | semilla | migración | ∞ | — |

### Valores iniciales de precio (estimados, a reemplazar por la factura y por datos de la planta)

Fuente: investigación web del 03/12/2026 (`../investigacion_energia_y_precios/sintesis_energia_y_precio_m2.md`). Todos con `es_estimado = 1` y vigencia desde el 01/07/2026
(inicio de los datos) hasta que se cargue un valor real.

| Tabla | Concepto | Valor inicial | Rango o alternativa | Fuente |
|---|---|---|---|---|
| TarifasEnergia | kWh, franja `UNICA` | **650 COP/kWh** (nivel de tensión 2) | 550–700; alternativa conservadora NT1 sin contribución ≈ 870–900; tarifa regulada NT1 III-2025 con contribución 1.078,80 | Superservicios (SUI) para NT1; el valor NT2 de 650 sale del pliego de un comercializador del mercado (sep 2025), confianza media; estimado |
| CostosUnitarios | HORA_TECNICO | **sin fila (vacía)**: antes se sembraba el rango 15.000–18.000 COP/h; ya no se siembra (decisión del 04/12) | rango informativo del usuario: 15.000–18.000 COP/h con prestaciones | se carga cuando contabilidad lo confirme |
| CostosUnitarios | HORA_LINEA_PARADA | sin fila (desconocido) | — | — |
| PreciosProducto | cada producto × formato × calidad | **sin valor general ni promedio** (cerrado 04/12): el administrador carga el precio de cada producto, formato y calidad con su vigencia; segunda = −5 % de la primera del mismo producto (regla del usuario). Lote sin precio vigente → costo de oportunidad «sin precio», nunca estimado | — | administrador; en el minado, precios de prueba por producto marcados `es_estimado = 1` |
| ParametrosHistorial | `IVA_PCT` | **19 %** (Colombia) | editable con vigencia | usuario, 04/12 |
| PreciosRepuesto | todos | **vacío** (sin minar) | — | se cargan cuando contabilidad los dé; sin precio, mano de obra y repuestos salen «sin precio» en el informe mensual de costos |

El precio de lista no es el precio de fábrica; porcelanatos y piedra sinterizada importados se excluyen (no salen de las líneas de esmaltado).

---

## 13. Cierre mensual: totales del mes, gráficas y archivos con sus copias (V027)

### Totales del mes (se quedan en la base, 10 años)

| Tabla | Columnas | Clave | Quién | Retención |
|---|---|---|---|---|
| ResumenMensualEquipo | mes, equipo_num, **linea_id (V027, C3 FALTA-7: kWh de un CERO por línea en un mes cerrado; NULL si estuvo fuera de línea)**, funcion_motor_id (BOMBA, AGITADOR, TRACCION_CORREA…), seg_marcha, horas_marcha (calc.), arranques, kwh, horas_contador_ultimo, kwh_contador_ultimo_dkwh, paros, min_paro_planificado, min_paro_no_planificado, ordenes, horas_hombre, repuestos_cant, temp_max_dc, anomalia_max_m, puntos_anomalos, cambios_frecuencia, sesiones_huerfanas (las tres últimas añadidas el 03/12: se calculan antes de la purga) | PK (mes, equipo_num, funcion, linea_id) | compilación | 10a |
| ResumenMensualToma | mes, toma_num, inversor_num, seg_marcha, arranques, kwh, kwh_contador_ultimo_dkwh, horas_contador_ultimo, fallas, alarmas, bus_dc_min_v | PK (mes, toma_num) | compilación (energía por caja y línea aunque el CERO se mueva) | 10a |
| ResumenMensualLinea | mes, linea_id, min_activa (calendario), kwh_ceros, kwh_medidor, min_paro_no_planificado, m2_primera, m2_segunda, m2_tercera, m2_rotura, kwh_por_m2, ceros_distintos. `kwh_por_m2` = **kWh de CEROS por m²**; `kwh_ceros ÷ kwh_medidor` = cobertura (el contador incluye otros consumos) | PK (mes, linea_id) | compilación | 10a |
| ResumenMensualNodo | mes, nodo_num, rssi_prom_dbm, rssi_min_dbm, ventanas_rssi_bajo (V027, ventanas < `RSSI_DEBIL_DBM`), seg_sin_red, reconexiones, reinicios, modbus_errores, ventanas_recibidas, ventanas_esperadas | PK (mes, nodo_num) | compilación (informe para TI) | 10a |
| CompilacionesMensuales (V016) | + estado ampliado `COMPILADO` → `ARCHIVADO` (copias verificadas) → `PURGADO`; + parametros_json, parametros_hash, filas_ancha, filas_nodo, archivado_en | existente | compilación | ∞ |
| GraficasMensuales (V016) | + `svg_comprimido VARBINARY(MAX)` (`COMPRESS()`); `svg` queda NULL en filas nuevas. **Solo para ver**: no hay conversión inversa gráfica → datos | existente | compilación | 10a |

### ArchivosMensuales (nueva): un archivo comprimido por línea (o planta) y mes

| Columna | Tipo | Nulo | Descripción | Fuente | Frecuencia | Quién | Retención | Hw |
|---|---|---|---|---|---|---|---|---|
| archivo_id | INT IDENTITY | No | PK | — | — | — | ∞ | — |
| planta_id, mes | UNIQUEIDENTIFIER, DATE (día 1) | No | Planta y mes | calculado | mensual | compilación | ∞ | — |
| linea_id | UNIQUEIDENTIFIER | Sí | Línea; NULL = archivo de planta (nodos sin caja, piloto, datos sin línea) | calculado | mensual | compilación | ∞ | — |
| tipo | VARCHAR(12) | No | `DATOS_5MIN` (detalle comprimido: la fuente fiel para entrenar agentes) o `GRAFICA` (SVG comprimido) | calculado | mensual | compilación | ∞ | — |
| nombre_archivo | NVARCHAR(200) | No | P. ej. `VERTEX_CI-CUC_L1_2026-07_datos5min.csv.gz` | calculado | mensual | compilación | ∞ | — |
| huella_sha256 | BINARY(32) | No | Huella del archivo; cada copia se verifica contra ella | calculado | mensual | compilación | ∞ | — |
| tamano_bytes | BIGINT | No | Tamaño comprimido | calculado | mensual | compilación | ∞ | — |
| filas | BIGINT | No | Filas de detalle que contiene (debe coincidir con las purgadas) | calculado | mensual | compilación | ∞ | — |
| tablas_incluidas | VARCHAR(200) | No | `LecturasInversor5min`, `LecturasInversorExtra`, `LecturasNodo5min`, `EstadoRegistros`, `Mediciones`; `ResumenMedicionHora` solo como insumo de la gráfica (paso intermedio, no dato fiel, se borra con la purga) | calculado | mensual | compilación | ∞ | — |
| version_formato | VARCHAR(20) | No | Versión del formato del archivo (columnas y escalas) | calculado | mensual | compilación | ∞ | — |
| generado_en, generado_por | DATETIME2(3), UNIQUEIDENTIFIER | No | Trazabilidad | calculado | mensual | compilación | ∞ | — |

`UQ (planta_id, mes, linea_id, tipo)`. Un archivo por línea y no por planta **[C]**: así cada archivo cabe como adjunto
de correo (≈ 4–8 MB por línea y mes, estimado).

### CopiasArchivoMensual (nueva): dónde está cada copia

| Columna | Tipo | Nulo | Descripción | Fuente | Frecuencia | Quién | Retención | Hw |
|---|---|---|---|---|---|---|---|---|
| copia_id | INT IDENTITY | No | PK | — | — | — | ∞ | — |
| archivo_id | INT | No | Archivo copiado | — | mensual | administrador / sp | ∞ | — |
| destino | VARCHAR(8) | No | `DRIVE`, `CORREO_1`, `CORREO_2`, `USB`. **Solo el tipo de destino**: las direcciones de correo y la cuenta de Drive no se guardan en la base | manual / sp | mensual | administrador | ∞ | — |
| copiado_en | DATETIME2(3) | No | Cuándo se hizo la copia | manual / sp | mensual | administrador | ∞ | — |
| verificado_en | DATETIME2(3) | Sí | Cuándo se comprobó la huella de la copia | manual / sp | mensual | administrador | ∞ | — |
| huella_ok | BIT | Sí | 1 = la huella de la copia coincide con `ArchivosMensuales.huella_sha256` | calculado | mensual | sp | ∞ | — |
| referencia | NVARCHAR(200) | Sí | Ruta o identificador no sensible (p. ej. carpeta de Drive `VERTEX/2026-07/`, etiqueta de la USB) | manual | mensual | administrador | ∞ | — |
| registrado_por, nota | UNIQUEIDENTIFIER, NVARCHAR(300) | No / Sí | Trazabilidad | manual | mensual | administrador | ∞ | — |

`UQ (archivo_id, destino)`. **La purga de un mes solo corre si los archivos `DATOS_5MIN` de todas sus líneas tienen las
cuatro copias con `huella_ok = 1`** (parámetro `CIERRE_DESTINOS_REQUERIDOS` = DRIVE, CORREO_1, CORREO_2, USB).

---

## 14. Catálogos con sus valores

### 14.1 Causas de paro (`CausasParo`)

| Código | Grupo | Planificado | Falla (MTBF) | Firma que la sugiere |
|---|---|---|---|---|
| STANDBY_PRODUCCION | PRODUCCION | 1 | 0 | Conectado, sin marcha, línea activa; el producto pide menos CEROS |
| SOSPECHA_DEFECTO | CALIDAD | 0 | 0 | Retirado en marcha y reemplazado en la misma toma; lleva `desenlace_defecto` A/B/C |
| ORDEN_MANTENIMIENTO | MANTENIMIENTO | 1 | 0 | Orden preventiva abierta; se reemplaza por uno en stand-by |
| VIBRACION_OBJETO_ESFUERZO | FALLA | 0 | 1 | Anomalía o sobrecarga térmica antes del paro; objeto caído en el tanque |
| FALLA_MECANICA | FALLA | 0 | 1 | Falla del inversor por corriente o sobrecarga, o anomalía alta |
| FALLA_ELECTRICA | FALLA | 0 | 1 | Falla eléctrica del inversor (sobretensión, baja tensión, pérdida de fase, temperatura) |
| SEDIMENTACION | OPERACION | 0 | 1 | Causa que **anota el usuario** al revisar una advertencia `POSIBLE_SEDIMENTACION` (pico al arrancar desde estado normal, reforzado por desconexión o sonda retirada, apagado a los 30–40 min o acostado). El sistema no la asigna solo |
| CORTE_ENERGIA | ENERGIA | 0 | 0 | `InterrupcionesEnergiaRed` clase ENERGIA_* |
| LINEA_APAGADA_PROGRAMA | PROGRAMA | 1 | 0 | `CalendarioLineas` = APAGADA_PROGRAMA; **no es falla** |
| SIN_CLASIFICAR | PENDIENTE | 0 | 0 | Por defecto, hasta que el usuario lo complete |

**Causas nuevas (V023, 9):** `ATASCAMIENTO_BOMBA` (FALLA, falla), `SIN_CONEXION`, `BAJON_TENSION`, `SIN_SENAL_WIFI` (ENERGIA), `FALTA_ESMALTE` (PRODUCCION), `CAMBIO_FORMATO` (PROGRAMA, planificada), `LIMPIEZA_PROGRAMADA` (MANTENIMIENTO, planificada), `PRUEBA_PENDIENTE`, `OTRA` (PENDIENTE). Catálogo total = 10 + 9 = **19**, todas con `activo = 1`.

Equivalencias del legado: `CambiosEstado.motivo` APAGADO → STANDBY_PRODUCCION, MANTENIMIENTO → ORDEN_MANTENIMIENTO,
RETIRADO → SIN_CLASIFICAR, SONDA_DANADA → aviso sin paro, OTRO → SIN_CLASIFICAR. `IntervalosFuncionamiento.tipo_cierre`
PARADA_NORMAL → STANDBY_PRODUCCION, FALLA → FALLA_MECANICA, MANTENIMIENTO → ORDEN_MANTENIMIENTO, DESCONOCIDO → SIN_CLASIFICAR.
`IntervencionesMantenimiento.subtipo` → `clase`.

### 14.2 Variables y registros

Ver §5 (código, unidad, registro del GA500 como semilla del mapa y columna). Solo se citan registros del estudio de F03;
U1-01 (0040) y E2-01 quedan con `confirmado = 0`. El modelo del inversor del agitador queda «Por confirmar», con su mapa vacío
hasta conocerlo: sus lecturas eléctricas llegarán NULL y su sonda sí se registra.

### 14.3 Tipos de equipo, funciones de motor y perfiles (`TiposEquipo`, `FuncionesMotor`, `PerfilesEquipo`)

| Tipo | Móvil | Roles | Funciones de motor | Perfiles | Minado |
|---|---|---|---|---|---|
| `CERO` | Sí | Sí | `BOMBA`, `AGITADOR` | `CERO_SIMPLE`, `CERO_DOBLE` | Sí |
| `MOTOR_TRAMO_CORREA` | No (planta, línea, tramo) | No | `TRACCION_CORREA` | `MOTOR_TRAMO` | **Sí** (20 por línea = 120 en la demo, solo tablas: motor, inversor, toma permanente y sonda; sin lecturas de 5 min) |

El administrador agrega tipos, funciones y perfiles desde la consola; ninguno exige migración.

Perfiles del CERO:

| Código | Motores | Sondas | Tomas | Nota |
|---|---|---|---|---|
| CERO_SIMPLE | 1 (bomba) | 1 | 1 | Perfil por defecto de los 70 CEROS hasta que el usuario marque los dobles |
| CERO_DOBLE | 2 (bomba + agitador) | 2 | 2 | Cada motor con su inversor y su toma. La proporción de dobles cambia con el mercado y la planta: es un dato configurable, no de diseño. Dato de prueba del minado: 24 dobles + 36 simples = 84 de 120 tomas |

### 14.4 Roles de equipo (`EquipoRolHistorial.rol`, solo tipos con `usa_roles = 1`)

| Rol | Significado |
|---|---|
| PRINCIPAL | Si falla, para toda la línea (`Paros.detiene_linea = 1`) |
| AUXILIAR | Uno por principal en productos inestables; se cambia sin traumatismo. Lleva `principal_equipo_id` |
| RESERVA | Stand-by sin toma (los 6–7 de reserva y los «Disponibles») |

### 14.5 Tipos de componente y repuestos (lista de las respuestas del 03/12, §4)

| Código | Nombre | Serializado | Aplica a |
|---|---|---|---|
| MOTOR_BOMBA | Motor de la bomba | sí (vía `Motores`) | AMBOS |
| MOTOR_AGITADOR | Motor del agitador (aspas) | sí (vía `Motores`) | DOBLE |
| CUERPO_BOMBA | Cuerpo de bomba | sí | AMBOS |
| REDUCTOR_2K | Reductor 2K | sí | AMBOS |
| POSTDATA | Filtro + sensor de volumen | sí | los que lo tienen |
| IMPELLER | Impeller | no | AMBOS |
| RODAMIENTO | Rodamientos | no | AMBOS |
| SELLO | Sellos | no | AMBOS |
| EJE | Eje | no | AMBOS |
| CAMPANA | Campana | no | AMBOS |
| PIN_ELASTICO | Pin elástico | no | AMBOS |
| ACOPLE_ARANA | Araña / acople de goma | no | AMBOS |
| VALVULA_SAUDER_3_4 | Válvula Sauder 3/4" | no | según tipo |
| VALVULA_SAUDER_1 | Válvula Sauder 1" | no | según tipo |
| VALVULA_PALANCA_3_4 | Válvula de palanca 3/4" | no | según tipo |
| MANGUERA_APLICACION | Manguera de aplicación | no | según tipo |
| CODO_RETORNO | Codos de retorno | no | según tipo |

`Repuestos` se siembra con una fila por cada tipo no motor de esta lista (unidad `UND`), sin precio (`PreciosRepuesto` vacía), más los **rodamientos de las placas** (minado, V025): `RODAMIENTO_6205_2RS_C3` (bomba Cemer, lado accionamiento) y `RODAMIENTO_6202_2RZ_C3` (agitador Techtop), unidad `UND`.

`TiposComponente.aplica_a` pasa a `tipo_equipo_id` (NULL = cualquier tipo) más `perfil_id` opcional, en vez de un CHECK
`SIMPLE`/`DOBLE`/`AMBOS` **[C]**. Para los motores de tramo se agregan (minados en la demo): `MOTOR_TRACCION` (vía `Motores`) y
`REDUCTOR_TRAMO` (serializado); las fallas de motor o de reductor del tramo se registran como paro del equipo con su
causa y como orden de mantenimiento con `tipo_componente_id`.

### 14.6 Modelos de inversor y grupos de falla

`ModelosInversor`: `Yaskawa GA500` (MODBUS_RTU, funciones 03/08/10) y `Por confirmar` (inversor del agitador).
Grupos de `CodigosFallaInversor`: `SOBRECORRIENTE`, `TENSION`, `TERMICA`, `SOBRECARGA`, `COMUNICACION`, `OTRA`.

### 14.7 Tipos de evento del inversor (`EventosInversor.tipo`)

`CAMBIO_FRECUENCIA` (cambio de la referencia ≥ `FREC_CAMBIO_MIN_HZ`, hecho por el operario **o por el PLC del postdata**; el origen va en `EventosInversor.origen_frecuencia`) · `ARRANQUE` (con pico y minutos
quieto previos) · `FALLA` (con código y duración) · `ALARMA` · `REARME` · `SOBRECARGA` (sobrecarga térmica sobre el umbral).

### 14.8 Clases de interrupción (`InterrupcionesEnergiaRed.clase`)

| Clase | Alcance | Regla |
|---|---|---|
| RED_LOCAL | NODO | El nodo calló y volvió **con** lecturas guardadas del hueco |
| RED_TOTAL | PLANTA | ≥ `SENAL_TOTAL_PCT` % de los nodos callan y vuelven con lecturas |
| ENERGIA_CAJA | CAJA | Un nodo calla, no recupera lecturas y vuelve con reinicio por encendido (POWERON/BROWNOUT) mientras sus vecinos siguen: guardamotor del riel o de la caja |
| ENERGIA_PLANTA | PLANTA | ≥ `SENAL_TOTAL_PCT` % callan sin lecturas recuperadas |
| FALLA_NODO | NODO | Volvió con reinicio por pánico o perro guardián |
| SIN_DATOS | NODO/CAJA/LINEA | No hay evidencia para decidir |

### 14.9 Causa de reinicio del nodo (`causa_reinicio`)

Número del enum `esp_reset_reason_t` del ESP-IDF: 0 UNKNOWN, 1 POWERON, 2 EXT, 3 SW, 4 PANIC, 5 INT_WDT, 6 TASK_WDT, 7 WDT,
8 DEEPSLEEP, 9 BROWNOUT, 10 SDIO. POWERON/BROWNOUT = energía; PANIC/WDT = falla del nodo. (Verificar contra la versión del
ESP-IDF del firmware al implementar.)

### 14.10 Lugares (semilla de `Lugares`, antes `ZonasPlanta`)

| Código | Tipo | Referencia (respuestas del 03/12) |
|---|---|---|
| LINEA_1 … LINEA_6 | LINEA | L1, L2 y L6 a un lado (lado del banco mecánico); L3, L4 y L5 al otro |
| BANCO_1 | BANCO | Banco mecánico, arriba a la derecha; ~10 m de la Línea 6 y ~20 m de la Línea 1 |
| BANCO_2 | BANCO | Entre la Línea 3 y la Línea 4, unos 20–25 m abajo del banco 1 |
| FUERA_LINEA | FUERA_LINEA | Padre de BANCO_1, BANCO_2 y DISPONIBLES (C3) |
| DISPONIBLES | DISPONIBLES | CEROS sin toma y sin mantenimiento (C3; hoy 10 en el minado) |
| BODEGA_RESERVA, LAVADO | BODEGA, LAVADO | Por confirmar (coordenadas NULL) |

Coordenadas `x_m`/`y_m`/`ancho_m`/`alto_m`: **supuesto demo** (medidas del dibujo del boceto) hasta tener el plano real; BODEGA_RESERVA y LAVADO quedan NULL; la referencia textual queda en `Lugares.referencia`. Árbol sembrado: Cúcuta › Líneas › Línea 1…6; Cúcuta › Fuera de línea › Banco 1, Banco 2, Disponibles.

### 14.11 Parámetros nuevos o corregidos

Todos se editan desde la consola y pueden tener valor distinto por ámbito (`ParametrosHistorial.ambito`: planta, línea,
tipo de equipo, equipo, modelo de inversor, inversor); los de esta tabla son los valores globales iniciales.

| Clave | Valor | Nota |
|---|---|---|
| OPCION_CAPTURA | **B** (antes A) | Elegida el 29/11 (F01b) |
| INTERVALO_REGISTRO_MIN | **5** (antes 1) | Igual a `Nodos.intervalo_envio_min` |
| HORAS_CICLO_OBJETIVO | **2160** (antes 720 = 90 d × 8 h) | 90 d × 24 h = plan SAP de 3 meses calendario (preventivo cada 90 d); ya no provisional. El 1.500 del C3 no se usa |
| TOLERANCIA_HUECO_MIN | 30, pero el hueco pasa a **SIN_SENAL** (antes MANTENIMIENTO) | Corrección de `sp_vx_estados_recalcular` |
| UMBRAL_ACTUALIDAD_MIN | **12** (antes 6) **[C]** | Con envío cada 5 min y Wi-Fi malo, 6 marca «desactualizado» casi siempre |
| VOLTAJE_MOTOR.NOMINAL | **440 V** (los dos motores; decisión 90) | Tensión de trabajo de la planta; placa Cemer 480 V, Techtop 260/440 V; umbrales ±10 % |
| CORRIENTE_CERO_MAX | solo para el piloto | La marcha sale del bit de marcha del inversor |
| BATERIA_AVISO_PCT | **30 (se conserva)**, además de `BALIZA_PILA_AVISO_PCT` = 30 | Batería solo del nodo PILOTO (C3 FALTA-12); el CERO de la Opción B no la tiene |
| RSSI_DEBIL_DBM / RSSI_META_DBM | −75 / −67 | **V019 (C3).** «Señal débil» y meta de señal de la pestaña Red y nodos |
| PROD_UMBRAL_PERDIDA_PCT | 10 | Umbral inicial de segunda, tercera y rotura |
| SEDIM_PICO_FACTOR | 2,0 | Pico ÷ corriente típica de arranque; editable por ámbito `MODELO_INVERSOR`, `INVERSOR` o `EQUIPO` (motor); supuesto a calibrar |
| SEDIM_DESCONEXION_MIN / MAX | 30 / 40 | Minutos tras el arranque que refuerzan la advertencia |

No hay parámetro de minutos de reposo previos (retirado el 03/12 por respuesta del usuario).
| POSTURA_MANT_MIN | 30 | Acostado > 30 min |
| FREC_CAMBIO_MIN_HZ | 0,5 | Cambio mínimo que cuenta como ajuste del operario |
| TENSION_BUS_DC_MIN_PCT | 85 | Bajón si el bus DC < 85 % del típico |
| SENAL_HUECO_INTERVALOS / SENAL_TOTAL_PCT | 2 / 90 | Reglas de interrupción |
| SESION_VENTANA_SONDA_MIN | 30 | Ventana para asignar una sesión a la sonda |
| RETENCION_DETALLE | `MES` | El detalle de 5 min sale de la base al cerrar el mes (reemplaza a «meses de detalle») |
| CIERRE_DESTINOS_REQUERIDOS | DRIVE, CORREO_1, CORREO_2, USB | Copias verificadas antes de purgar |
| CRUDO_RETENCION_DIAS | 14 | JSON crudo comprimido |
| RETENCION_TOTALES_ANOS | 10 | Totales del mes, estados, eventos, paros, mantenimiento y producción |
| retencion_umbral_pct (V016) | 80, meta 50 | Aviso si el cierre se atrasa y el detalle se acumula |

---

## 15. Conciliación con C3 (04/12/2026): tablas, columnas, vistas, procedimientos y catálogos nuevos

Todo cabe en V017–V028; las columnas son NULL u opcionales y no bloquean nada. «FALTA-n» = `../../fases/F07_implementacion/conciliacion_C3_F05_F06.md` §1.9.

| Mig. | Objeto | Detalle | FALTA |
|---|---|---|---|
| V017 | `PuntosAcceso` (nueva) | `punto_id` INT IDENTITY, `planta_id`, `nombre` (AP-1, AP-2), `bssid` BINARY(6) UQ, `lado_valor_id` SMALLINT NULL, `activo`; el `bssid` de `LecturasNodo5min` apunta aquí | 13 |
| V017 | `AuditoriaAcciones` | códigos de área nuevos (Lugares, Tomas, Umbrales, Calendario, Modelos, Roles, Cierres, Producción) en la migración que crea cada procedimiento | 10 |
| V017 | `Areas` (semilla) | PASTA, ESMALTE, PRENSAS, LINEAS, HORNOS, `SELECCION_EMPAQUE` (reemplaza a las dos antiguas de selección y empacado), `SEMIELABORADOS` (nueva), `MANTENIMIENTO` (se conserva); sin área de transporte. Origen: semilla; vacías salvo LINEAS (decisión 83) | S15 |
| V017 | `TramosLinea` | + `velocidad_nominal_m_min` DECIMAL(6,2) NULL, `m_min_por_hz` DECIMAL(8,4) NULL; minado: 20 por línea (120 filas), solo tablas, sin lecturas de 5 min (decisión 82) | S15 |
| V017 | `Nodos` | `tipo` VARCHAR(14) con CHECK `IN ('CAJA','PILOTO','RECEPTOR_BANCO')` (VARCHAR(8) no alcanza para el valor nuevo); `lugar_id` se agrega en V024 | §2-10 |
| V018 | `Motores` | placas sembradas, `placa_verificada = 1`: **Cemer IE1-MSE90S-4** (bomba; 60 Hz, 1,32 kW, 4,3 A a 275 V / 2,5 A a 480 V) y **Techtop T713-4** (agitador; 0,55 kW, 1,49 A a 440 V Y / 2,71 A a 220 V Δ); `conexion` (`Y`/`D`/`D_Y`; **ambos `Y`**, tensión de trabajo 440 V, decisión 90; Cemer con placa 480 V y `corriente_nominal_a = 2,5`) y `regimen_alterno_json` (Δ 275 V / 4,3 A y 50 Hz); todo motor `BOMBA` = Cemer y todo `AGITADOR` = Techtop | 14 |
| V018 | `Motores` (placa completa) | + `rpm_nominal`, `clase_eficiencia`, `montaje`, `ip`, `clase_aislamiento`, `servicio`, `rodamiento_de`, `rodamiento_nde`, `peso_kg`, `fabricado` (§4); `placa_verificada = 1` = placa leída de la foto; motores de tramo (120) con placa NULL y `placa_verificada = 0` | 14 |
| V018 | Minado de tramos y postdata | 120 `MOTOR_TRAMO_CORREA` con motor `TRACCION_CORREA`, inversor, toma permanente y sonda (`AsignacionSondaCero.funcion_motor_id`); `tiene_postdata = 1` en un subconjunto de CEROS (p. ej. los 24 dobles); `TiposEquipo` ya existe desde V002 (ALTER, no CREATE) | S15, §2-9 |
| V019 | Parámetros | `RSSI_DEBIL_DBM = −75`, `RSSI_META_DBM = −67`; `BATERIA_AVISO_PCT = 30` conservado; `NIVEL_BATERIA` habilitada solo para `PILOTO`; `IVA_PCT = 19`; `PREVENTIVO_TOLERANCIA_DIAS = 7` (días de margen para contar un preventivo «a tiempo» en Mantenimiento) | 12, 13, 24 |
| V019 | `ParametrosHistorial.ambito` | admite `NODO` («Programar nodo»: intervalo, canal, etc.); la OTA queda en S12 | 17 |
| V019 | Retirado | Parámetro del resumen por hora en la base (no se siembra) | §5 |
| V020 | `LecturasNodo5min.bateria_pct` | TINYINT NULL, solo nodo `PILOTO` | 12 |
| V020 | `LecturasNodo5min` (diagnóstico) | `canal`, `heap_libre_kb`, `t_nodo_c`, `latencia_ms`, `v_alim_mv`; **`v_alim_mv` = supuesto demo** (decisión 87: requiere un divisor en el hardware, sin decidir). Las tomas de tramo **no** generan lecturas | §2-3, §2-4 |
| V023 | `CausasParo` | + `ATASCAMIENTO_BOMBA`, `SIN_CONEXION`, `BAJON_TENSION`, `SIN_SENAL_WIFI`, `FALTA_ESMALTE`, `CAMBIO_FORMATO`, `LIMPIEZA_PROGRAMADA`, `PRUEBA_PENDIENTE`, `OTRA` (**19 en total = 10 existentes + 9 nuevas**; el «14» del boceto era una muestra; «Falla del inversor» se mapea a `FALLA_ELECTRICA`/`FALLA_MECANICA`) | 11 |
| V023 | `CausasParo.activo` | BIT NOT NULL DEF 1 (decisión 85: va en V023, donde nace la tabla, no en V021); semilla todas 1 | N5 |
| V021 | `EventosInversor` | `origen_frecuencia` VARCHAR(16) NOT NULL DEF `DESCONOCIDO` (`TECLADO_INVERSOR`/`PLC_POSTDATA`/`DESCONOCIDO`; decisión 84) y `caudal_lh` DECIMAL(7,2) NULL (vacío sin minar); `motivo_valor_id` minado en ~60 % de los cambios | §2-5 |
| V021 | `SesionesMarcha` | `causa_id` SMALLINT NULL, `resuelto_por`, `resuelto_en` | 11 |
| V022 | `InterrupcionesEnergiaRed`, `EventosTension` | `causa_id` SMALLINT NULL, `resuelto_por`, `resuelto_en` | 11 |
| V023 | `Paros.nota_descarte` | NVARCHAR(300) NULL: motivo al «Descartar» un caso de Bandeja (estado `DESCARTADO`) | 11 |
| V023 | `vw_Bandeja` | unión de los 7 tipos de caso (advertencia, paro, nodo sin señal, sesión huérfana, corte de energía, bajón de tensión, revisar antes de usar) con estado pendiente/resuelto | 11 |
| V023 | `sp_vx_calendario_lineas_guardar` | Parte periodos, sin solapes; líneas apagadas alternativas por periodo | 16 |
| V024 | `Lugares`, `UbicacionesActivo`, `TIPO_LUGAR`, `vw_EquipoLugarVigente`, `sp_vx_lugar_guardar`, `sp_vx_equipo_mover` | ver §10 y §14.10; equivalencias `ZonasPlanta`/`UbicacionesEquipo`/`TIPO_ZONA` como vistas de compatibilidad | 1 |
| V024 | `Balizas`, `Nodos.lugar_id` | `Balizas` + `pila_pct` TINYINT NULL, `ultima_lectura_en` DATETIME2(0) NULL, `es_referencia` BIT DEF 0, `lugar_id` INT NULL; `Nodos.lugar_id` INT NULL → `Lugares`; receptor de banco (`RECEPTOR_BANCO`) y baliza fija en Banco 1 | N6–N9 |
| V024 | Minado de balizas y postura | 70 balizas móviles + 1 fija, 70 asignaciones, `EventosPostura` (un acostado por orden de mantenimiento), `UbicacionesActivo.fuente = BALIZA` y coordenadas del plano: **todo supuesto en la demo (Hw N)** | §2-10 a §2-13 |
| V025 | `IntervencionesMantenimiento` | `prioridad` VARCHAR(6) (`NORMAL`/`ALTA`, def. `NORMAL`); `llegada_lugar_en` DATETIME2(0) NULL («llega al banco»); `lugar_zona_id` → `Lugares` | 25, 26, 1 |
| V025 | `TiposComponente`, `Repuestos` | semilla `SONDA_DS18B20` (aparece como `DS-18`), unidad `UND`, sin precio | 15 |
| V025 | `sp_vx_revision_confirmar` | Apaga `Equipos.revisar_antes_uso` sin orden, con auditoría («Confirmar revisión») | 30 |
| V025 | `vw_CicloEquipo` | Días SAP, horas reales y ciclo I/II/III desde la última orden con `reinicia_ciclo = 1`; `PlanesMantenimiento` (`CALENDARIO` 90 d = `HORAS_CICLO_OBJETIVO` 2.160 h) | 31 |
| V026 | `ProgramasMensuales` | `fecha_lanzamiento` DATE, `turnos_dia` TINYINT, `horas_turno` TINYINT, `rendimiento_pct` DECIMAL(5,2) (todas NULL) | 3 |
| V026 | `ProgramaMensualHistorial` (nueva) | `historial_id` BIGINT IDENTITY, `programa_id`, `fecha`, `usuario_id`, `motivo` NVARCHAR(300), `antes_json`, `despues_json`, `hash`; 10a | 2 |
| V026 | `sp_vx_programa_modificar` | Exige usuario, clave y motivo; único camino que `TR_ProdLotes_plan_inmutable` deja pasar, solo en lotes sin cierre; «sin nueva carga para ese mes» se mantiene | 2 |
| V026 | `ProduccionLotes.codigo` | `L{línea}-{aamm}-{nn}` (consecutivo por línea y mes, UQ) en vez de `LT-00001` (los lotes minados se renumeran) | 4 |
| V026 | `ProduccionLotes.fin_tentativo` | DATETIME2(0) NULL = inicio + `duracion_estimada_h` (decisión 88); junto con `m2_stock`, `umbral_pct`, `m2_esperados` y `duracion_estimada_h` son las 5 columnas del Programa del mes | N23 |
| V026 | `ProduccionProductos` | `espesor_mm`, `esmalte_g_m2`, `absorcion` (NULL, editables); también opcionales el código de lote y los m² de tercera; ninguno bloquea | 5 |
| V026 | `ProduccionTramoM2.m2_tercera` | DECIMAL(12,2) NULL | 6 |
| V027 | `ResumenMensualEquipo.linea_id`, `ResumenMensualNodo.ventanas_rssi_bajo` | ver §13 | 7, 13 |
| V027 | `GraficasGuardadas` (nueva, opcional) | Vistas guardadas de la pestaña **Gráficas** (solo administrador): `grafica_id` INT IDENTITY, `usuario_id`, `nombre` NVARCHAR(100), `variables_json` (2–4 variables), `rango_desde`, `rango_hasta` (o rango relativo), `creada_en` DATETIME2(0); UQ (`usuario_id`, `nombre`); ∞; no se purga ni se archiva | S10 |
| V028 | `vw_CostoOportunidad` | `Paros` con `detiene_linea = 1` × `piezas_min` × `area_m2` × `PreciosProducto` vigente a la fecha del paro, por línea y mes; supuesto calidad PRIMERA; sin precio vigente no estima | 8 |
| V028 | `PermisosPestana` (nueva) | `usuario_id`, `pestana` VARCHAR(20), `nivel` (`NO`/`VER`/`EDITAR`); PK (`usuario_id`, `pestana`); roles sembrados `TECNICO`, `DIR_PRODUCCION`, `AUDITOR` (`CONSULTA`, `ING_MANTENIMIENTO`, `ADMINISTRADOR` ya existen; `CONTABILIDAD` ya está); el administrador ve todas las pestañas | 9 |
| V028 | `PreciosProducto`, `TarifasEnergia` | Sin esquema: 3 filas PRIMERA/SEGUNDA/TERCERA por producto × formato, rótulo «sin IVA · IVA 19 %». **La semilla de productos, formatos y precios sale de `../investigacion_energia_y_precios/sintesis_energia_y_precio_m2.md`; todo es editable con vigencia** (ninguna tabla estática) | 24 |
| V028 | `MedidoresEnergia`, `LecturasMedidorEnergia` | Demo: 6 medidores de `LINEA` + 1 de `PLANTA` (ninguno de otras áreas; decisión 86) y sus lecturas jul–nov, todo **supuesto demo**; la factura real los reemplaza. Subpestaña Energía › Medidores | N16, N17 |
| V028 | `CostosUnitarios`, `PreciosRepuesto` | **Vacías** (sin semilla: se retira el rango 15.000–18.000 COP/h); mano de obra y repuestos salen «sin precio» en el informe mensual de costos | §2-19, §2-20 |

**Administración › Tablas (C3, reemplaza «Configuración»):** la consola edita **60 tablas por sector** (11 Eléctrico, 12 Mecánico y mantenimiento, 7 Producción, 6 Energía, 8 Planta y ubicaciones, 4 Red y nodos, 3 Usuarios y roles, 9 Parámetros y catálogos), cada una con su modo (ver, agregar, editar o historial inmutable) y si puede quedar vacía; usa los procedimientos `sp_vx_*_guardar` existentes y registra en `AuditoriaAcciones` el área nueva «Tablas». La lista completa está en la Tabla 3 de `../../fases/F07_implementacion/sin_huecos_minado.md`. **El Dashboard es solo lectura**: no gana controles.

**Retirado y aclarado:** el parámetro del resumen por hora en la base ya no existe; `ResumenMedicionHora` es paso intermedio de la gráfica mensual (no dato fiel) y la purga la borra siempre. **Nombres:** donde otro documento diga `ZonasPlanta`, `UbicacionesEquipo` o `TIPO_ZONA`, léase `Lugares`, `UbicacionesActivo` y `TIPO_LUGAR`.
