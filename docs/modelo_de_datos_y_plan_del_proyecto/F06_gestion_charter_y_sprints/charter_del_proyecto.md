# F06 · Gestión · Charter y sprints del proyecto VERTEX

Versión 0.2 del 03/12/2026 (corregida tras la revisión de 3 agentes), **en revisión, no aprobada**. Se apoya en F05 (`../F05_basedatos_diccionario_y_migraciones/`,
también en revisión), en la investigación de energía y precio del m² (`../investigacion_energia_y_precios/`), en las respuestas
del usuario al cuestionario de operación (03/12), en la línea base del repositorio (fases E0, F00–F04, historial de git) y en el
tablero de GitHub de la organización del proyecto.

Nada de este documento cambia una base, el código ni el servidor. Todo lo que se ejecute sale de aquí sprint a sprint, cada uno
con su mensaje 1-4 y el visto bueno del usuario.

---

## 1. Propósito y problema

**Propósito.** Capturar las **horas reales de funcionamiento** de los equipos de la planta (hoy los CEROS de las líneas de
esmaltado; después los motores de los tramos de correa y otros puntos de la fábrica), con sus estados, eventos, paros, energía y
mantenimiento, para que las decisiones de mantenimiento, producción y energía se tomen con hechos medidos y no con calendarios o
repartos.

**Problema.**
- El preventivo de los CEROS lo programa SAP **por calendario** (cada 3 meses, un supuesto no calculado), sin mirar cuántas horas
  trabajó cada equipo.
- No se sabe por qué está parado un CERO (stand-by de producción, sospecha de defecto, orden de mantenimiento, falla, objeto en el
  tanque, sedimentación) ni si era **principal** (para la línea) o **auxiliar**.
- La energía por m² se reparte (kWh de la línea ÷ m² del mes): no se conoce la energía real **por producto y por línea**, ni cuál
  línea produce un mismo producto con menos energía.
- La sedimentación daña impellers y ejes y luego no queda rastro: el CERO se lava, se aparta y meses después falla en una urgencia.
- El Wi-Fi de la planta falla continuamente y TI no tiene mediciones para mejorarlo.
- Los costos (energía, hora de técnico, m²) están dispersos y sin vigencia.

---

## 2. Alcance y fuera de alcance

| En alcance | Fuera de alcance |
|---|---|
| Captura por **Opción B**: un nodo ESP32 por caja de inversores, lectura Modbus del inversor de cada toma (de cualquier marca; GA500 primero), sonda DS18B20 en el CERO que lo identifica | Controlar o mandar motores o inversores (VERTEX solo lee) |
| Horas de marcha, estados, cambios de estado, eventos del inversor, sesiones, interrupciones de energía y de red, bajones de tensión | Integración automática con SAP (VERTEX entrega cifras para que SAP programe mejor; sin paso de datos por ahora) |
| Paros con causa (propuesta del sistema, confirmación de mantenimiento) y calendario de líneas | ERP, nómina, inventario de repuestos como sistema de almacén |
| Mantenimiento como orden: plan, horas-hombre, repuestos usados, componente | Materiales de proceso (esmalte, agua, gas) |
| Producción: programa mensual inmutable, cierre de lote inmutable (correcciones como versión nueva) con m² de primera, segunda y rotura (tercera opcional) | Conteo automático de piezas (prensa, horno, clasificadora): solo como porcentajes de referencia |
| Energía de los CEROS por equipo, toma, línea y producto; cobertura frente a los contadores de línea (que incluyen otros consumos) | Medir la red de 110 V aparte (el inversor ya da el voltaje) |
| Precios con vigencia («hechos ahora, precios después») | Sensores de vibración en el CERO (se retira la variable; se infiere desde el inversor) |
| Cierre mensual: totales, gráfica, archivo comprimido con huella y 4 copias (correo y USB por el usuario), prueba de restauración, purga; historial del mes visible ~10 años | Microservicios (monolito modular, decisión del 28/11) |
| Consola de administrador para ampliar todo **sin migraciones** (plantas, líneas, cajas, tomas, inversores, umbrales, parámetros) | Pantallas en planta (la consola se usa en celular y computador) |
| Piloto de ubicación BLE con acelerómetro (postura) | Ubicación UWB (solo plan B si el piloto BLE no cumple) |

---

## 3. Interesados y roles

| Interesado | Rol en el proyecto | Qué necesita de VERTEX |
|---|---|---|
| Usuario (autor del proyecto, área de mantenimiento) | Dueño del producto; aprueba fases, sprints, pantallas, commits, push y despliegues; completa las causas de paro | Horas reales, paros con causa, órdenes y repuestos por CERO |
| Gerencia de planta | Patrocinador | Costo por m², horas de parada, energía por m², gasto de mantenimiento por CERO |
| Mantenimiento (técnicos propios, 1–2 por intervención) | Usuarios de órdenes y banco | Qué CERO intervenir, horas desde el último mantenimiento, historial |
| Planeación de mantenimiento (SAP) | Consumidor de cifras | Horas reales para pasar del calendario a horas |
| Producción (programador o ingeniero, técnico) | Carga el programa del mes y cierra lotes | Energía por producto y línea, kWh/m², duración estimada |
| Ingenieros de energía y mantenimiento eléctrico | Fuente de factura y contadores por línea | Cobertura de energía: kWh de CEROS medidos ↔ contador de línea (que incluye otros consumos) ↔ factura |
| TI de la planta | Dueño del Wi-Fi y del alojamiento de la empresa | Señal por nodo, tiempo sin red, reconexiones |
| Contabilidad | Única (con el administrador) que ve cifras en pesos (`VER_COSTOS`) | Precios con vigencia y costos del mes |
| Operarios de línea | Indirectos (cambian frecuencia del inversor, conectan CEROS) | Nada en pantalla; sus ajustes quedan como eventos |
| Claude (orquestador y agentes) | Ejecutan lo aprobado: documentos, migraciones, código, pruebas | Reglas de §13 y del `CLAUDE.md` raíz |

---

## 4. Decisiones e indicadores que el sistema debe responder

| # | Pregunta o decisión | Indicador | Datos (F05) | Desde |
|---|---|---|---|---|
| D1 | ¿Cuándo intervenir cada CERO según su uso real y no por calendario? | **Horas reales de marcha** por equipo y función (bomba/agitador) desde el último mantenimiento, frente al ciclo objetivo (2.160 h, provisional) y a la fecha SAP | `LecturasInversor5min`, `SesionesMarcha`, `ResumenMensualEquipo`, `IntervencionesMantenimiento` | S3 (minado) / S12 (real) |
| D2 | ¿Qué producto y qué línea gastan menos energía en los CEROS? | **kWh de CEROS por producto y por línea** (p. ej. mismo producto con 10 CEROS en una línea y 4 en otra); no es la energía total de la línea | `ResumenMensualToma`, `ProduccionTramos.kwh`, `vw_EnergiaProductoLinea` | S2 (cálculo) / S7 (pantalla) |
| D3 | ¿Cuánta energía de CEROS lleva cada m²? | **kWh de CEROS por m²** por línea, producto y mes (primera, segunda, rotura; tercera opcional) | `ResumenMensualLinea`, `ProduccionLoteCierre` | S2 / S7 |
| D4 | ¿Por qué paran los CEROS y qué pesa más? | **Paros por causa con Pareto**; planeado vs. no planeado; minutos por principal/auxiliar | `Paros`, `CausasParo`, `EquipoRolHistorial`, `CalendarioLineas` | S8 |
| D5 | ¿Qué tan confiables son los CEROS? | **MTBF y MTTR** por equipo, tipo y componente; cumplimiento del preventivo | `Paros`, `IntervencionesMantenimiento`, `Componentes` | S8 |
| D6 | ¿Pudo haber sedimentación o un indicio de falla? ¿Qué CERO debe revisarse antes de usarlo? | **Advertencias, no diagnósticos** (regla del usuario): un motor que venía en estado normal y al arrancar tiene un pico de corriente o par elevado (umbral editable por modelo de inversor, inversor o motor; 2,0× por defecto) genera un cambio de estado con advertencia **«posible sedimentación»** en Cambios de estado; la refuerzan el pico seguido de desconexión o sonda retirada, el apagado al poco tiempo (30–40 min) y el acostado (con baliza). Sin minutos de reposo previos. Los indicios de falla (pico de voltaje, recalentamiento, sobrecorriente) también son advertencias. El usuario revisa y anota la causa. Cada posible sedimentación enciende **«revisar antes de usar»** en el CERO y avisa si se reconecta | `EventosInversor`, `CambiosEstado` (advertencia, refuerzos), `Paros`, `Equipos.revisar_antes_uso`, `EventosPostura` | S2 (cálculo) / S8 (pantalla) / S13 (con postura) |
| D7 | ¿Dónde falla el Wi-Fi y cuánto? | **Calidad del Wi-Fi para TI**: RSSI medio y mínimo, segundos sin red, reconexiones, reinicios y su motivo, ventanas recibidas/esperadas por nodo y mes | `LecturasNodo5min`, `ResumenMensualNodo`, `InterrupcionesEnergiaRed` | S4 |
| D8 | ¿Cuánto cuesta producir un m² y cuánto cuesta un paro? | **Costo por m²** (energía de CEROS + mano de obra de mantenimiento + repuestos), con precios vigentes en cada fecha y por planta | Totales del mes × `TarifasEnergia`, `CostosUnitarios`, `PreciosProducto`, `PreciosRepuesto` | S9a |
| D9 | ¿La red dañó equipos? | Interrupciones (externa, interna, guardamotor del riel) y bajones de bus DC por caja | `InterrupcionesEnergiaRed`, `EventosTension` | S3 |
| D10 | ¿Dónde está un CERO desconectado y lo acostaron? | Zona estimada con confianza; postura > 30 min = mantenimiento probable, salvo que siga a un pico y una desconexión a 30–40 min (entonces refuerza la advertencia de posible sedimentación) | `UbicacionesEquipo`, `EventosPostura` | S13 |

---

## 5. Línea base: lo ya hecho (E0, F00–F04)

Las carpetas no se renombran; el alias solo se usa en documentos y tablas.

| Código | Alias propuesto | Estado | Qué dejó | Marca de git |
|---|---|---|---|---|
| E0 | **E0 · académico · semestre 2026 y entrega** | Cerrada, sustentada (30/11) | 3 fases y 6 sprints con 30 tareas (hitos de GitHub «S1 – Contexto y objetivos» … «S6 – Pruebas, documentación y aceptación»; 30 issues de tareas, 33 en total en el repositorio, todos cerrados); DERS, C4, ADR 0001–0006, login y roles (V007), dashboard demo, captura del ESP32 (V010), caché de estados (V008), batería (V009) | — |
| F00 | **F00 · diagnóstico · repositorio y captura** | Aprobada (28/11) | Inventario de tablas, procedimientos, rutas y datos reales vs. demo | **falta** `fase-F00` |
| F01 | **F01 · captura · evaluación A frente a B** | Aprobada (28/11); F01b (29/11) | 9 informes por rol; elegida **Opción B**, solo sonda en el CERO, Wi-Fi de planta, fuente 110→5 V por caja | `fase-F01` |
| F02a | **F02a · consola · investigación BI/UX** | Aprobada (29/11) | Secciones de la consola, purga 80/50 %, avisos de 24 h, V011–V014 en papel | `fase-F02a` |
| F02b | **F02b · consola · propuestas HTML (P6)** | Aprobada (29/11) | P6 = Distribución + Detalle + ficha del CERO | `fase-F02b` |
| F03 | **F03 · gestión · plan de implementación de P6** | Aprobada (29/11) | 9 etapas (0–8), decisiones D1–D12, estudio del GA500 | `fase-F03` |
| F04 | **F04 · implementación · consola P6 por etapas** | En curso | V011 sondas, V012 cajas/nodos/tomas, V013 cambios de estado, V014 registro de cambios, V015 programa de producción, V016 retención y espacio; árbol con CEROS reales, buscador, refresco cada 5 min, 70 CEROS (10 Disponibles); recuadro en «L» en dashboard, Distribución, Cambios de estado, Registro y Producción (últimos commits sin push ni despliegue) | pendiente al cerrarla |
| F05 | **F05 · base de datos · diccionario y migraciones** | En revisión | V017–V028 en papel: 12 migraciones, 49 tablas nuevas, 29 alteradas; volumen 0,79 GB a 12 meses (120 tomas) | pendiente |
| F06 | **F06 · gestión · charter y sprints** | En revisión | Este documento | pendiente |

**Estado del repositorio (03/12/2026):** último commit `389a54b` (F04), rama `main`. Según la referencia local de
`origin/main` (sin `git fetch`), la rama va **16 commits adelante** sin push: desde `8868803` (plan del Registro de cambios)
hasta `389a54b`, incluidos `5759716` (V014), `3c2c4a9` (V015) y `c0dc07a` (V016), no solo los 5 del 02/12. Antes de S11 hay
que confirmarlo con `git fetch` (con permiso) y verificar qué migraciones V013–V016 están aplicadas en el `VERTEX_DEMO` del
servidor. En GitHub, los hitos «S5» y «S6» de E0 siguen **abiertos** con todos
sus issues cerrados (cerrarlos necesita permiso). Para no confundir con E0, en este charter los sprints de E0 se citan como
**E0-S1 … E0-S6**.

**Producción:** sitio con backend en el servidor (única copia viva de `VERTEX_DEMO`) y sitio demo sin backend en Cloudflare.
Datos reales: solo temperatura del ESP32 del CERO-011; lo demás es demo.

---

## 6. Supuestos y restricciones

**Restricciones**
- SQL Server 2025 Express en un solo servidor; **límite real de 10 GB por base** (lo impone el servidor). Meta: < 60 % de uso.
  `VERTEX_DEMO` ya ocupa ≈ 4,15 GB de datos (≈ 41 %) y crecía ≈ 1,7 GB/mes con la demo: S11 libera espacio antes del volcado.
- Un servidor, una base viva, poca carga: monolito modular; módulos en `apps/frontend/src/modules/<módulo>` y
  `apps/backend/src/domains/<dominio>`; cambios de esquema solo por migraciones nuevas con reversa.
- **Nunca respaldos en el servidor**: el `.bak` se comprime, se sube a Drive, se verifica su huella y se borra del servidor.
  (El guion `respaldo_nocturno.sh` de F04, aún sin activar, guarda 7 copias en el servidor: se rehace en S14.)
- Todo en UTC en la base; la pantalla muestra la hora de la planta (Colombia, UTC−5).
- Sin dependencias de gráficos (SVG puro); interfaz y mensajes en español.
- Wi-Fi de planta malo: el nodo guarda y reenvía; «ahora» es la última llegada de datos, no el reloj del servidor.
- Los CEROS no tienen respaldo de energía (la planta eléctrica y la UPS cubren solo lo crítico).
- Firmware del nodo al 93 % de la flash: NimBLE para la baliza necesita otra partición.

**Supuestos (a confirmar; cada uno tiene su valor por defecto en F05)**
- Planta 24/7; 6 líneas, hoy **4 activas y 2 apagadas por programa** (dato del usuario; cuáles 2 es alternativo
  por periodo, sin pareja fija, cerrado 04/12); no hay línea 7; otra planta en construcción cabe en la misma base.
- **Hecho (usuario, ya en V012):** 10 cajas por línea y 2 tomas por caja = 20 tomas por línea, 60 cajas (60 nodos) y 120
  tomas en las 6 líneas. Un CERO doble (bomba + agitador) ocupa 2 tomas. La proporción de dobles cambia con el mercado y la
  planta: es un **dato configurable** en la consola, no un supuesto de diseño. **Dato de prueba del minado:** 70 CEROS, 60 en
  toma y 10 en reserva, 24 dobles + 36 simples = 84 de 120 tomas ocupadas.
- El agitador tiene inversor propio de marca y modelo por confirmar (mapa vacío; la sonda sí se registra).
- Ciclo de preventivo 2.160 h (90 d × 24 h), provisional hasta tener datos.
- Umbral del pico de arranque para la advertencia de posible sedimentación (2,0 × la corriente típica de arranque, editable
  por modelo de inversor, inversor o motor) y ventana de apagado (30–40 min), a calibrar con casos reales. Sin minutos de
  reposo previos (el CERO puede usarse como tanque y conectarse solo para arrancar).

---

## 7. Datos: resumen de F05 y regla de hechos y precios

**Esquema cerrado (en revisión): V017–V028**, reversas `database/scripts/15…26_revertir_V0xx.sql`.

| Migración | De qué trata |
|---|---|
| V017 | Plantas, líneas (se llena `Lineas`), tramos, `CatalogosValores`; se quitan los CHECK de «6 líneas» |
| V018 | Equipos genéricos (`EquiposCero` → `Equipos` + vista), tipos de equipo, funciones de motor, perfiles, modelos de inversor con su mapa de registros (una sola tabla: absorbe `PerfilesRegistros` de V012, que queda como vista) y códigos de falla, rol principal/auxiliar/reserva, componentes |
| V019 | Variables ampliadas, `ParametrosHistorial` con vigencia y ámbito, `UmbralesInversor`; corrección de valores (`OPCION_CAPTURA` = B, intervalo 5 min, ciclo 2.160 h) |
| V020 | Lecturas cada 5 min: `LecturasInversor5min` (tabla ancha, enteros escalados, PAGE), `LecturasInversorExtra`, `LecturasNodo5min` |
| V021 | `SesionesMarcha` (nueva; venía del contrato del 02/12, nunca aplicado) y `EventosInversor` (arranques, frecuencia, fallas) |
| V022 | `InterrupcionesEnergiaRed` (un solo dueño de cortes y falta de red), `EventosTension`; hueco = `SIN_SENAL` (ya no mantenimiento) |
| V023 | `CausasParo`, `Paros` (propuesto/confirmado/descartado); advertencias de posible sedimentación e indicios de falla en `CambiosEstado`; marca «revisar antes de usar» en el equipo, `CalendarioLineas` (4 activas, 2 apagadas) |
| V024 | Zonas, ubicación, balizas y postura (**vacías** hasta el hardware) |
| V025 | Mantenimiento como orden: plan, personal, horas-hombre, repuestos |
| V026 | Programa mensual, capacidad por línea y formato, cierre de lote inmutable (versiones) con kWh |
| V027 | Totales del mes (equipo, toma, línea, nodo; con puntos anómalos, cambios de frecuencia y sesiones huérfanas), archivos del mes y sus copias |
| V028 | Medidores de energía, tarifas, costos unitarios, precios de producto y repuesto (todos con `planta_id`; NULL = todas); permiso `VER_COSTOS` |

Volumen (120 tomas, 60 nodos): 12 meses ≈ 0,79 GB (8 % de 10 GB); 10 años ≈ 2,2 GB (22 %); con una segunda planta ≈ 4,4 GB (44 %); segunda planta y resumen por hora en la base ≈ 5,8 GB (58 %, al borde de la meta).

**Retención mes a mes.** En la base solo vive el detalle de 5 min del mes en curso y del que se cierra. Al cerrar el mes quedan
los estados (como la lista del dashboard), eventos, paros, mantenimientos, producción y los totales del mes (10 años). El detalle
sale en **un archivo comprimido por línea y mes con huella SHA-256**, con **4 copias verificadas** (Drive, correo 1, correo 2,
USB; la base guarda solo el tipo de destino). Los envíos a los dos correos y la copia a la USB los hace o aprueba **el
usuario** en cada cierre; Drive puede ser asistida. Antes de purgar se **restaura** el archivo desde cada copia en una base
temporal y se comparan filas y totales. La purga solo corre con las 4 copias verificadas y la restauración correcta. Todo lo
que se calcula desde el detalle de 5 min (sesiones, eventos, paros, advertencias, kWh por lote, puntos anómalos) se
calcula antes del cierre. La gráfica del mes se guarda comprimida **solo para ver**: no hay conversión gráfica → datos.

**Regla «hechos ahora, precios después».** Desde el primer día se guarda *cuánto* (kWh, segundos en marcha, arranques, minutos
de paro con causa, horas-hombre, repuestos, m²). Los precios viven en tablas con vigencia (`desde`/`hasta`) y se aplican hacia
atrás. Valores iniciales estimados (`es_estimado = 1`, vigentes desde el 01/07/2026), **a reemplazar por la factura y por los
datos de la planta**:

| Concepto | Valor inicial | Fuente |
|---|---|---|
| kWh | **650 COP/kWh** (nivel de tensión 2; rango 550–700) | Superservicios (NT1); el NT2 sale del pliego de un comercializador del mercado (sep 2025), confianza media |
| m² de primera | **Sin promedio ni mediana** (cerrado 04/12): precio por producto, formato y calidad, con vigencia, cargado por el administrador | Usuario |
| IVA | **19 %** (Colombia), parámetro editable | Usuario, 04/12 |
| m² de segunda | **−5 %** de la primera del mismo producto | Regla del usuario |
| Hora de técnico | **15.000–18.000 COP/h** con prestaciones | Usuario |
| Hora de línea parada, repuestos | Sin valor | Pendiente de contabilidad |

Un hecho que no se capturó, o cuyo detalle se purgó sin archivo verificado, no se recupera.

---

## 8. Hardware y fuente de cada dato

**E** = existente o previsto · **N** = nuevo · **—** = manual o calculado.

| Dato | Hardware o fuente | Hw | Frecuencia | Quién lo llena |
|---|---|---|---|---|
| Marcha, frecuencia, corriente, voltaje, bus DC, potencia, kWh, horas y arranques del inversor, fallas y alarmas | Inversor de cada toma por Modbus, leído por el nodo ESP32 de la caja (mapa por modelo; GA500 primero) | E | 5 min | Captura |
| Identidad del CERO y su toma; temperatura del motor (bomba y agitador en los dobles) | Sonda DS18B20 (ROM de 64 bits) en el CERO | E (2.ª sonda de los dobles: N) | 5 min | Captura |
| Hora de cada lectura | RTC del nodo | E | 5 min | Captura |
| RSSI, segundos sin red, reconexiones, reinicios y motivo, errores Modbus | Nodo ESP32 (firmware a ampliar en S12) | E | 5 min | Captura |
| Alimentación de la caja | Fuente 110→5 V por caja; el guardamotor del riel puede dejar una caja sola sin energía | E | — | — |
| Cortes y falta de red | Calculado: % de nodos sin señal y huecos | — | Al ocurrir | Sistema |
| Bajones de tensión | Bus DC y alarma de subtensión del inversor | E | Al ocurrir | Sistema |
| Paros, advertencias y su causa | El sistema propone paros y registra advertencias (posible sedimentación, indicios de falla); el usuario revisa y anota la causa | — | Al ocurrir / después | Sistema + usuario |
| Rol principal/auxiliar/reserva | Consola, con historial | — | Al cambiar | Administrador |
| Órdenes, horas-hombre, repuestos | Manual (referencia de la orden SAP) | — | Por orden | Mantenimiento |
| Programa mensual y cierre de lote (m² censados y digitados) | Manual (pegar programa; cierre en una acción) | — | Mensual / por lote | Producción |
| kWh del contador de línea (incluye otros consumos además de los CEROS) | Contadores por línea y totalizadores existentes | — (planta) | Mensual | Ingenieros / contabilidad |
| Precios | Factura, contabilidad; estimados web mientras tanto | — | Al cambiar | Contabilidad |
| Datos de placa de los motores | Fotos de placa (pendientes) | — | Una vez | Usuario |
| Ubicación del CERO desconectado | Baliza BLE nRF52 con pila en el CERO; nodos ESP32-WROOM-32U con antena externa; receptor extra en el banco | N | 1–15 min | Captura (tras S13) |
| Postura (acostado > 30 min) | Acelerómetro LIS2DH12 en la misma baliza | N | Al ocurrir | Captura (tras S13) |
| Motores de tramo de correa | Inversor de cada tramo, mismo nodo o uno nuevo | E/N | 5 min | Captura (tras S15) |

---

## 9. Objetivos medibles

| # | Objetivo | Meta | Se mide en |
|---|---|---|---|
| O1 | Espacio de la base | < 60 % de 10 GB en todo momento; ≤ 2 meses de detalle en la base | Barra de espacio de la consola; S3, S5 |
| O2 | Cada mes minado coincide | 100 % de las comprobaciones del mes (filas esperadas = filas en base; totales = suma del detalle; filas del archivo = filas purgadas) | S3, S5 |
| O3 | Copias y restauración del mes | 4 de 4 copias con huella verificada y restauración en base temporal con 0 diferencias (filas y totales) antes de cada purga | S3, S5, S14 |
| O4 | Horas para SAP | 100 % de los equipos con horas desde el último mantenimiento y comparación con la fecha SAP | S8 |
| O5 | Paros con causa | ≥ 90 % de los paros propuestos confirmados o descartados en ≤ 7 días | S8 |
| O6 | Energía | **Cobertura** = Σ kWh de inversores medidos de la línea ÷ kWh del contador de esa línea (que incluye otros consumos), estable mes a mes (variación ≤ ± 5 puntos porcentuales en 3 meses). Un cuadre ± 5 % directo solo contra un submedidor exclusivo de CEROS, si existe | S9b (no bloquea S11, S12 ni S14) |
| O7 | Captura real | Pérdida < 1 % de ventanas de 5 min en 2 semanas en una caja; sesiones asignadas al CERO correcto | S12 |
| O8 | Ubicación | Caja correcta ≥ 80 %, línea correcta ≥ 85 %, acostado detectado; si no, plan B UWB | S13 |
| O9 | Ampliar sin migraciones | Crear planta, línea, caja, toma, inversor de otra marca, umbral y parámetro solo desde la consola | S6 |
| O10 | Wi-Fi para TI | Informe mensual por nodo entregable a TI | S4, S5 |
| O12 | Historia visible ~10 años | Abrir desde la consola cualquier mes cerrado (estados, totales, gráfica y archivo en solo lectura); re-verificar una vez al año la huella de las 4 copias de cada mes | S10, S14 |
| O11 | Calidad | Pruebas verdes (backend, frontend, SQL) y 3 evaluadores sin hallazgos abiertos tras los 2 correctores, en cada sprint | Todos |

---

## 10. Sprints

Cada sprint: **código · capa · nombre**. Los tamaños son estimados en sesiones de trabajo; las fechas se fijan al aprobar cada
sprint. Fase de los commits: ver §13 (propuesta F07).

**Orden (revisión del 03/12):** S0 va primero, porque la barra de espacio y el umbral de purga del minado calculan sobre
51.200 MB. S2 deja listos **todos** los procedimientos y servicios que el minado y el cierre necesitan, porque tras la purga el
detalle de 5 min ya no está en la base y lo que no se calculó antes se pierde. S7–S10 son solo pantallas, rutas y precios
sobre lo que ya se guardó.

| Sprint | Objetivo corto | Depende de | Tamaño |
|---|---|---|---|
| **S0 · documentación · límite de 10 GB** | Corregir documentos **y código** (procedimiento, backend y pantalla de espacio) que dicen 50 GB | — | 1 |
| **S1 · base de datos · aprobación de F05** | Revisar y aprobar el diccionario y V017–V028 | — | 1–2 |
| **S2 · base de datos · migraciones y procedimientos en VERTEX_PRUEBA** | `VERTEX_PRUEBA` vacía con V001–V028, reversas probadas y todos los procedimientos y servicios que usan el minado y el cierre | S0, S1 | 3–4 |
| **S3 · base de datos · minado de julio** | Piloto completo: julio cada 5 min + cierre mensual + 4 copias + **prueba de restauración** + purga | S2 | 2–3 |
| **S4 · frontend · señal y sesiones** | Señal, sesiones huérfanas, avisos de 24 h e informe Wi-Fi en pantalla (local sobre `VERTEX_PRUEBA`) | S3 | 2 |
| **S5 · base de datos · minado de agosto a noviembre** | Mismo ciclo mes a mes hasta hoy; diciembre queda como mes en curso | S3 | 3–4 |
| **S6 · consola · configuración de planta** | Plantas, líneas, tramos, cajas, tomas, inversores y modelos, umbrales, parámetros y catálogos sin migraciones; quitar todo «1..6» fijo | S5 (o S2 sobre una copia aparte) | 3 |
| **S7 · producción · carga inmutable y cierre de lote (pantallas)** | Programa mensual con confirmación y bloqueo; pantalla de cierre de lote; kWh de CEROS por m² | S5 | 2 |
| **S8 · mantenimiento · paros, órdenes y repuestos (pantallas)** | Bandeja de paros, órdenes, horas-hombre, repuestos, MTBF/MTTR, horas vs. SAP, advertencias de posible sedimentación e indicios de falla y marca «revisar antes de usar» | S5 | 3 |
| **S9a · costos · precios con vigencia** | Precios estimados con vigencia, costo por m² y por paro | S7, S8 | 1–2 |
| **S9b · costos · cobertura con contadores y factura** | Comparar con contadores y factura cuando lleguen (fuera de la ruta crítica) | S9a; datos de terceros | 1 |
| **S10 · frontend · gráficas comparables, exportables e historial** | 2–4+ variables por gráfica, exportar; Distribución con puntos anómalos; **historial del mes** desde el archivo | S5 | 2–3 |
| **S11 · base de datos · espacio y volcado a VERTEX_DEMO** | Liberar espacio en `VERTEX_DEMO`, pasar el esquema y lo minado, desplegar | S4–S8, S9a, S10 aprobados | 2 |
| **S12 · firmware · captura real en una caja** | Nodo + inversor + sonda reales; firmware con RSSI, motivo de reinicio y eventos del inversor | S2 (preparar) / S5 (pruebas en copia aparte) / S11 (servidor) | 3 |
| **S13 · hardware · piloto de ubicación BLE** | 1 línea, 4–6 nodos, 5 balizas con acelerómetro, ~2 semanas | S12 | 3–4 |
| **S14 · operación · paso a datos reales** | Base real con captura estable, cierre mensual real; borrar `VERTEX_DEMO` tras ~1 mes | S11, S12 | 2 |
| **S15 · equipos · motores de tramo de correa** | Extender a los motores de tramo como nuevo tipo de equipo (futuro) | S14 | por definir |

**Paralelos posibles:** S1 junto con S0; S10 desde S5; S12 puede preparar firmware desde S2. **Nada que cambie configuración
o meta lecturas en `VERTEX_PRUEBA` corre mientras se mina** (S3, S5): S6 y las pruebas de S12 usan una copia aparte o
esperan a S5; durante cada mes minado la configuración queda congelada. S9b no bloquea S11, S12 ni S14.

### S0 · documentación · límite de 10 GB
- **Objetivo:** que ningún documento, procedimiento ni pantalla diga 50 GB; el límite real es 10 GB por base.
- **Tareas:** inventario con búsqueda de «50 GB», «51200» y `EXPRESS_50GB`; corregir `docs/OPERACION.md` (redactado como
  «límite operativo de 10 GB por base, fijado por el servidor, decisión del usuario del 03/12», no como límite del producto),
  F02a (`01_…`, `02_…`, `ESTADO.md`), F03 (`01_plan_por_etapas.md`, `ESTADO.md`), F04 (`ESTADO.md`, `respaldo_nocturno.md`).
  En código: `database/procedures/R__sp_vx_espacio_obtener.sql` (capacidad 51.200 MB → 10.240 MB y el nombre del límite),
  `database/tests/V016_retencion_pruebas.sql`, backend `apps/backend/src/domains/admin-espacio` (servicio y
  `tests/admin-espacio.spec.ts`), pantalla de espacio `apps/frontend/src/modules/consola/espacio` (`espacio.service.ts`,
  `formato.ts`, `DialogoEspacio.tsx`, `espacio.test.tsx`). Los bocetos de F02b y F04 quedan como registro histórico con una nota.
- **Entregables:** documentos y código corregidos; barra «x % de 10 GB»; aviso del 80 % a los 8 GB.
- **Pruebas:** búsqueda sin resultados vivos de «50 GB»/«51200»; prueba SQL de V016, Jest del backend y Vitest del frontend
  verdes; vista en `localhost:5173`.
- **Terminado:** común (§11) + 0 resultados vivos en la búsqueda; afecta al sitio de Cloudflare (cambia el frontend).
- **Dependencias:** ninguna. **Obligatorio antes de S2.**
- **Agentes/modelo:** 1 agente Sonnet 5.5 (inventario y cambios) + evaluadores de §11.

### S1 · base de datos · aprobación de F05
- **Objetivo:** cerrar el esquema V017–V028 antes de tocar una base.
- **Tareas:** revisión del usuario; resolver o aceptar los valores por defecto de las preguntas abiertas (resumen por hora en
  base, rol fijo o por producto, tercera en el cierre, código de planta, cuántos dobles y cuántas tomas por caja, cuáles 2
  líneas apagadas, etc.); revisión independiente por ≥ 3 agentes; ajustar diccionario y
  migraciones.
- **Entregables:** F05 aprobada, marca `fase-F05`, F05 en la tabla de fases del `CLAUDE.md` raíz.
- **Pruebas:** coherencia diccionario ↔ migraciones (cada columna con fuente, frecuencia, quién, retención, hardware); volumen
  recalculado < 60 % de 10 GB; tomas suficientes para los dobles elegidos.
- **Terminado:** «aprobado» del usuario; commit `F05: …`.
- **Dependencias:** ninguna. Las fotos de placa no bloquean (columnas NULL).
- **Agentes/modelo:** 3 revisores Sonnet 5.5 independientes, sin enfoque asignado; consolidación por coincidencias con Opus 5.5.

### S2 · base de datos · migraciones y procedimientos en VERTEX_PRUEBA
- **Objetivo:** `VERTEX_PRUEBA` vaciada y rehecha desde cero con V001–V028 y con **todo** lo que el minado y el cierre van a
  llamar, sin datos minados.
- **Tareas:**
  - Respaldo comprimido de la `VERTEX_PRUEBA` actual a Drive con huella; recrearla vacía; aplicar migraciones y semillas
    corregidas; escribir reversas 15–26.
  - Procedimientos ajustados: `sp_vx_estados_recalcular` (hueco = `SIN_SENAL`), captura por toma con eventos, distribución,
    árbol, equipos, tendencia, horas, cambios de estado, `sp_vx_compilacion_datos`, `sp_vx_compilaciones_listar`,
    `sp_vx_produccion_programa_cargar` (sin «1..6»), compilación y purga ampliadas; vistas de compatibilidad para el backend actual.
  - Procedimientos nuevos (por migración): sesiones y sesiones huérfanas (`sp_vx_sesiones_revisar`, V021); eventos del
    inversor con cambios de frecuencia, arranques con pico, fallas y alarmas (V021); interrupciones y bajones
    (`sp_vx_interrupciones_revisar`, V022); paros y causas, advertencias de posible sedimentación e indicios de falla y marca «revisar antes de usar»
    (`sp_vx_paros_revisar`, `sp_vx_paro_clasificar`, V023); órdenes, horas-hombre y repuestos (V025); kWh por tramo, lote,
    producto y línea (`sp_vx_produccion_lote_cerrar`, V026); compilación mensual con puntos anómalos, cambios de frecuencia
    y sesiones huérfanas por equipo (V027); registro de copias (`sp_vx_copia_archivo_registrar`, V027); precios y vistas de
    costo (V028).
  - Backend `domains/retencion`: exportación del archivo del mes por línea (CSV comprimido con versión y escalas), huella
    SHA-256, registro en `ArchivosMensuales`, y guion de **restauración** (descomprimir, verificar huella, reimportar en una
    base temporal y comparar con los `ResumenMensual*`).
  - Semilla mínima de prueba (una caja, dos tomas, un día) para que las pruebas no corran sobre una base vacía.
- **Entregables:** `database/migrations/V017…V028`, `database/scripts/15…26`, procedimientos `R__*`, semillas, servicio de
  archivo y restauración.
- **Pruebas:** aplicar → revertir todo → volver a aplicar sin errores; prueba SQL por procedimiento nuevo; exportar y restaurar
  la semilla mínima con diferencia 0; backend y frontend actuales verdes contra `VERTEX_PRUEBA` con la semilla mínima.
- **Terminado:** común + **el guion de minado de S3 solo llama procedimientos y servicios aprobados en S2** (0 parches); ningún
  cambio en `VERTEX_DEMO`.
- **Dependencias:** S0, S1.
- **Agentes/modelo:** 1 implementador Sonnet 5.5 por grupo (jerarquía/equipos; lecturas/eventos/sesiones; paros/mantenimiento/
  producción; cierre/archivo/costos), orquestación Opus 5.5.

### S3 · base de datos · minado de julio (piloto completo)
- **Objetivo:** probar el ciclo entero con un mes antes de repetirlo.
- **Tareas:**
  1. Minar julio cada 5 min con los **procedimientos normales** de S2 (lecturas del inversor y del nodo, sesiones, eventos y
     cambios de frecuencia, interrupciones, bajones, paros con causa propuesta, advertencias de posible sedimentación e indicios de falla, calendario con 4 líneas activas
     y 2 apagadas, órdenes con horas-hombre y repuestos, producción y cierres de lote con kWh, lecturas simuladas de contadores).
     Configuración congelada durante el mes. No se minan baliza, postura, motores de tramo ni vibración.
  2. Verificar que todo coincida (O2).
  3. Compilar julio (totales, estados, gráfica comprimida, puntos anómalos) y generar un archivo por línea con huella SHA-256.
  4. Copias: Drive (asistida); **correo 1, correo 2 y USB las hace o aprueba el usuario** (cada envío de correo necesita su
     permiso; en el minado, destinos reales o registro simulado según su respuesta).
  5. **Prueba de restauración:** descargar el archivo desde cada una de las 4 copias, verificar la huella, descomprimir,
     reimportar en una base temporal y comparar filas por tabla y totales (`seg_marcha`, kWh, arranques) con los
     `ResumenMensual*`; borrar la base temporal.
  6. Solo entonces: purga del detalle de julio, respaldo comprimido de `VERTEX_PRUEBA` a Drive con huella; nada queda en el
     servidor. Agosto no empieza hasta aquí.
- **Entregables:** julio cerrado y `PURGADO`; archivos y copias registrados; guion de minado y procedimiento de restauración
  reutilizables.
- **Pruebas y terminado (cifras):** O2 al 100 %; 4 de 4 copias con huella igual; reimportación con 0 filas de diferencia por
  tabla y 0 de diferencia en `seg_marcha`, kWh y arranques; filas purgadas = `ArchivosMensuales.filas`; espacio medido < 60 %
  de 10 GB; el dashboard muestra julio igual antes y después de la purga en lo que se conserva.
- **Dependencias:** S2.
- **Agentes/modelo:** minero Sonnet 5.5; verificador independiente Opus 5.5 (o Sonnet) que no escribió el minado.

### S4 · frontend · señal y sesiones
- **Objetivo:** mostrar lo que V020–V022 ya guardan.
- **Tareas:** «Sesiones huérfanas» desplegable en la columna de Distribución (como la Baliza) con su definición acordada;
  avisos de 24 h Con señal / Sin señal con datos; interrupciones en Cambios de estado; leyenda «Sin señal» en la dona; informe
  de Wi-Fi por nodo y mes para TI (propuesta de pantalla aprobada antes; se entrega a TI solo con permiso del usuario).
- **Entregables:** pantallas en local sobre `VERTEX_PRUEBA`.
- **Pruebas:** Vitest, backend, revisión en `localhost:5173` en celular y computador.
- **Terminado:** común + informe de un mes minado con RSSI y ventanas recibidas/esperadas para el 100 % de los nodos; pantallas
  en < 2 s con un mes; despliegue en S11.
- **Dependencias:** S3.
- **Agentes/modelo:** implementador frontend Sonnet 5.5, implementador backend Sonnet 5.5.

### S5 · base de datos · minado de agosto a noviembre
- **Objetivo:** historia completa hasta hoy.
- **Tareas:** por cada mes (agosto, septiembre, octubre, noviembre): minar → verificar → cerrar (compilación, archivo, 4 copias
  con la intervención del usuario en correo y USB, restauración, purga) → respaldo a Drive con huella. Un mes no empieza hasta
  que el anterior esté `PURGADO`. Diciembre queda como mes en curso con su detalle.
- **Entregables:** 4 meses cerrados; informe de espacio.
- **Pruebas:** O1, O2, O3 por mes; restauración completa de cada mes con diferencia 0.
- **Terminado:** común + los 4 meses con comprobaciones al 100 %.
- **Dependencias:** S3 aprobado (lecciones de julio aplicadas).
- **Agentes/modelo:** igual que S3.

### S6 · consola · configuración de planta
- **Objetivo:** ampliar todo sin migraciones.
- **Tareas:** pantallas y rutas `/api/admin/*` para plantas, líneas (2–10+), tramos, cajas, tomas, nodos, inversores de
  cualquier marca, modelos y su mapa de registros, tipos de equipo, funciones de motor, perfiles, roles del CERO, umbrales por
  modelo e inversor, parámetros por ámbito con vigencia, catálogos cortos; auditoría de cada cambio. Buscar y quitar todo
  valor fijo de líneas, cajas y tomas en backend y frontend (`LINEAS = [1..6]` en `admin-espacio` y en `consola/espacio`,
  cajas demo de 6 × 10 en la consola).
- **Entregables:** módulo de configuración en la consola (propuesta de pantallas aprobada antes de construir).
- **Pruebas:** O9 de punta a punta: crear una planta de prueba con una línea 7 y verla en todas las pantallas; seguridad (solo
  ADMINISTRADOR; nunca en la demo con botones activos).
- **Terminado:** común + 0 resultados de «1..6» fijo en la búsqueda.
- **Dependencias:** S5 (o S2, trabajando sobre una copia aparte de `VERTEX_PRUEBA`).
- **Agentes/modelo:** frontend Sonnet 5.5, backend Sonnet 5.5.

### S7 · producción · carga inmutable y cierre de lote (pantallas)
- **Objetivo:** que los KPI de producción no se puedan «cuadrar» después.
- **Tareas:** al pegar el programa del mes, resumen (producto, fecha, m²) y confirmación; luego bloqueado (sin modificar ni
  recargar); columnas m² necesidad, m² para stock, umbral % (10 % inicial, ajustable), m² esperados calculados, fecha tentativa
  y duración estimada; pantalla de cierre de lote con m² censados y digitados de primera, segunda y rotura (tercera opcional);
  correcciones como versión nueva con motivo, marcadas «corregido»; kWh de CEROS del lote y por m² (calculados en S2).
- **Entregables:** pantalla Producción ampliada; `vw_EnergiaProductoLinea` en pantalla.
- **Pruebas:** intento de recarga rechazado (0 recargas aceptadas); intento de UPDATE del cierre rechazado; m² esperados y kWh/m²
  contra 5 casos a mano.
- **Terminado:** común + esas cifras.
- **Dependencias:** S5.
- **Agentes/modelo:** frontend y backend Sonnet 5.5.

### S8 · mantenimiento · paros, órdenes y repuestos (pantallas)
- **Objetivo:** paros con causa y mantenimiento medible.
- **Tareas:** bandeja de paros propuestos para confirmar o descartar causa (con rol principal/auxiliar); órdenes con plan,
  estado, lugar, componente, referencia SAP; personal y horas-hombre; repuestos usados (cantidad); horas reales vs. fecha SAP;
  MTBF/MTTR; advertencias en Cambios de estado (posible sedimentación sin postura, indicios de falla) para que el usuario anote la causa, y CEROS con «revisar antes de usar». Los cálculos ya existen desde S2.
- **Entregables:** dominio `mantenimiento` en backend; pantallas aprobadas.
- **Pruebas:** O4 y O5; Pareto y MTBF/MTTR contra cálculo a mano sobre lo minado; las 2–3 advertencias de posible sedimentación
  minadas aparecen al 100 % en Cambios de estado, con sus refuerzos, y ningún arranque normal genera advertencia.
- **Terminado:** común + esas cifras.
- **Dependencias:** S5.
- **Agentes/modelo:** frontend y backend Sonnet 5.5; revisión de cálculos Opus 5.5.

### S9a · costos · precios con vigencia
- **Objetivo:** pasar hechos a pesos con el precio vigente en cada fecha (por planta o general).
- **Tareas:** pantallas de tarifas, costos unitarios y precios (solo contabilidad y administrador, `VER_COSTOS`); carga de los
  valores iniciales estimados; informe mensual: costo de energía de CEROS por línea, producto y m²; mano de obra y repuestos
  por CERO.
- **Entregables:** informe de costos; valores con `es_estimado` visibles.
- **Pruebas:** cambiar un precio con vigencia recalcula solo su periodo; precio de planta gana al general; permisos.
- **Terminado:** común.
- **Dependencias:** S7, S8. **No** depende de la factura ni de los contadores.
- **Agentes/modelo:** backend Sonnet 5.5, frontend Sonnet 5.5.

### S9b · costos · cobertura con contadores y factura
- **Objetivo:** comparar la energía de VERTEX con la de la planta cuando haya datos.
- **Tareas:** carga de lecturas de contadores por línea; cobertura = Σ kWh de inversores medidos ÷ kWh del contador (el
  contador incluye otros consumos de la línea); reemplazo de los precios estimados por la factura con nueva vigencia.
- **Pruebas y terminado:** O6 con tres meses de lecturas.
- **Dependencias:** S9a; factura y contadores (de los ingenieros de la planta). **No bloquea S11, S12 ni S14.**
- **Agentes/modelo:** backend Sonnet 5.5.

### S10 · frontend · gráficas comparables, exportables e historial
- **Objetivo:** comparar 2–4+ variables, exportar y ver cualquier mes cerrado.
- **Tareas:** dashboard = un CERO; Distribución = línea completa con puntos anómalos marcados con el número de CERO; exportar
  (CSV y SVG); **historial del mes** (requisito, no opcional): lista de meses cerrados, estados y totales desde la base, gráfica
  comprimida solo para ver y lectura del archivo del mes en solo lectura, con su versión de formato.
- **Entregables:** componente de gráfica SVG reutilizable; pantalla de historial.
- **Pruebas:** Vitest; un mes de 5 min se dibuja en < 2 s en celular y computador; prueba de ida y vuelta: el archivo de julio
  abierto en pantalla muestra lo mismo que el detalle antes de la purga.
- **Terminado:** común + esas cifras.
- **Dependencias:** S5.
- **Agentes/modelo:** frontend Sonnet 5.5.

### S11 · base de datos · espacio y volcado a VERTEX_DEMO
- **Objetivo:** llevar todo lo aprobado al servidor de producción sin pasar de la meta de espacio.
- **Tareas:**
  1. **Antes del volcado, espacio:** `VERTEX_DEMO` ocupa hoy ≈ 4,15 GB de datos (≈ 41 % de 10 GB) y crecía ≈ 1,7 GB/mes con la
     demo. Medir el uso real; detener la generación demo; archivar (con huella, a Drive) y purgar las `Mediciones` demo que no
     se necesiten; compactar los archivos de datos; volver a medir.
  2. Respaldo de `VERTEX_DEMO` comprimido a Drive con huella (nada en el servidor).
  3. Aplicar V017–V028 y volcar lo minado; desplegar backend y frontend (S0, S4, S6–S8, S9a, S10); revisar el sitio de Cloudflare.
  4. `VERTEX_PRUEBA`: se conserva con las herramientas de prueba (túnel, `.env` de pruebas, `backend-tunel`, bocetos). Borrar
     la base solo si el usuario lo pide en el mensaje 1-4 de este sprint, con su respaldo final en Drive.
- **Entregables:** producción al día; `docs/OPERACION.md` al día.
- **Pruebas:** `/health`, recorrido de pantallas, conteos iguales a `VERTEX_PRUEBA`.
- **Terminado:** común + uso de `VERTEX_DEMO` < 60 % de 10 GB después del volcado + permiso explícito de despliegue y de push.
- **Dependencias:** S4–S8, S9a y S10 aprobados (S9b no).
- **Agentes/modelo:** Opus 5.5 (operación delicada) con un verificador Sonnet 5.5.

### S12 · firmware · captura real en una caja
- **Objetivo:** primera caja real con la Opción B.
- **Tareas:** firmware: lectura Modbus por toma según el mapa del modelo, sonda(s) por toma, envío cada 5 min con reenvío,
  eventos en el lote (ARRANQUE con pico, CAMBIO_FRECUENCIA, FALLA, ALARMA), salud del nodo (RSSI, segundos sin red,
  reconexiones, **motivo de reinicio** `esp_reset_reason`, errores Modbus); instalación con nodo + inversor + sonda reales;
  asignación de sesiones.
- **Entregables:** firmware nuevo; caja piloto funcionando.
- **Pruebas:** O7 durante 2 semanas; cada tipo de evento visto al menos una vez en banco.
- **Terminado:** común + O7.
- **Dependencias:** S2 (formato); pruebas vía túnel solo contra una copia aparte o después de S5; S11 para enviar al servidor.
- **Agentes/modelo:** firmware Sonnet 5.5; revisión eléctrica/Modbus Opus 5.5.

### S13 · hardware · piloto de ubicación BLE con acelerómetro
- **Objetivo:** decidir BLE o UWB con datos.
- **Tareas:** 1 línea, 4–6 nodos ESP32-WROOM-32U con antena externa, 5 balizas nRF52 con LIS2DH12; firmware NimBLE en otra
  partición; fingerprinting calibrado y corrección de sesgo por nodo; llenar `UbicacionesEquipo`, `Balizas`, `EventosPostura`;
  sedimentación con postura.
- **Entregables:** informe del piloto (cifras) y decisión.
- **Pruebas:** O8 durante ~2 semanas.
- **Terminado:** común + decisión del usuario.
- **Dependencias:** S12; compra aprobada por el usuario (costo estimado, sin verificar: piloto 250–740 USD).
- **Agentes/modelo:** 3 investigadores Sonnet 5.5 para el análisis; firmware Sonnet 5.5.

### S14 · operación · paso a datos reales
- **Objetivo:** VERTEX con datos reales de planta.
- **Tareas:** base real con el esquema completo; captura de las cajas que se instalen; cierre mensual real con 4 copias (correo
  y USB por el usuario) y restauración; rehacer o retirar `database/scripts/respaldo_nocturno.sh`, que hoy guarda 7 copias en
  el servidor, para que suba a Drive, verifique la huella y borre la copia local; tras ~1 mes estable, borrar `VERTEX_DEMO`
  (con permiso).
- **Entregables:** operación estable; procedimiento de cierre mensual documentado.
- **Pruebas:** O1, O3, O7 en real.
- **Terminado:** común + O7 durante 4 semanas + un cierre real con 4/4 copias y restauración con diferencia 0.
- **Dependencias:** S11, S12.
- **Agentes/modelo:** Opus 5.5 con verificador Sonnet 5.5.

### S15 · equipos · motores de tramo de correa (futuro)
- **Objetivo:** extender el equipo genérico a los motores de los tramos de correa de la línea y después a otros puntos de la fábrica.
- **Tareas:** definir tramos de cada línea y sus motores (`TramosLinea`, tipo `MOTOR_TRAMO_CORREA`) desde la consola; inversores y nodos; umbrales propios. Sin migraciones si el esquema F05 se respeta.
- **Entregables:** por definir al abrir el sprint.
- **Pruebas:** O9 para el tipo nuevo; volumen (≈ +0,15 GB móvil con 60 motores).
- **Terminado:** común.
- **Dependencias:** S14.
- **Agentes/modelo:** por definir.

---

## 11. Definición de terminado común

Un sprint está terminado cuando:
1. Hubo mensaje 1-4 (qué se entendió, agentes y modelo, qué se toca, cómo) y visto bueno antes de empezar.
2. Toda migración tiene reversa probada y respaldo previo de la base afectada (comprimido en Drive con huella; nunca en el servidor).
3. Las pruebas (SQL, backend, frontend, `tsc -b`) están verdes.
4. **Revisión de pruebas:** 3 evaluadores independientes (1: frontend; 2: backend; 3: conformidad, funcionalidad, aplicabilidad y
   seguridad) y 2 correctores que arreglan y relanzan hasta que los evaluadores no tengan hallazgos. **No se guardan informes
   de errores**: solo las lecciones, en el `ESTADO.md` de la fase.
5. Lo de frontend se revisó en `localhost:5173` (celular y computador) y se indicó qué afecta al sitio de Cloudflare.
6. Ningún archivo versionado tiene contraseñas, tokens, hashes, direcciones IP ni correos.
7. El usuario dijo «aprobado» → commit con el código de fase. `CLAUDE.md` de carpeta y `ESTADO.md` se actualizan solo con «sí».
8. Push y despliegue solo con permiso explícito, cada vez.
9. Chrome headless cerrado al terminar las pruebas de navegador.

---

## 12. Riesgos

| # | Riesgo | Efecto | Prob. | Mitigación |
|---|---|---|---|---|
| R1 | Minar antes de aprobar el esquema | Re-minar meses; tokens y tiempo | Media | S1 antes de S2; lista cerrada V017–V028 |
| R2 | Purgar un mes sin copias verificadas | Detalle perdido para siempre | Baja | La purga exige 4 copias con `huella_ok = 1` |
| R3 | Cerrar un mes sin totales (kWh, marcha, arranques) | Costos de ese mes imposibles | Baja | `ResumenMensual*` antes de la purga; comprobación O2 |
| R4 | Parche a la medida en un procedimiento para el minado | La prueba no representa la real | Media | Regla: solo procedimientos normales |
| R5 | Triggers «no borrar» y tramos sellados | Un error solo se corrige restaurando el respaldo | Media | Respaldo a Drive antes de cada mes; mes a mes |
| R6 | Respaldos olvidados en el servidor | Disco lleno, SQL deja de responder | Media | Subir, verificar huella y borrar en el mismo paso |
| R7 | Documentos, procedimiento y pantalla con 50 GB | Decisiones de espacio equivocadas; aviso del 80 % a los 40 GB durante el minado | Alta (hoy) | S0 antes de S2 |
| R8 | Wi-Fi de planta muy malo | Huecos, «sin señal» falsos | Alta | Reenvío del nodo; umbral de actualidad 12 min; informe a TI |
| R9 | Placa de motores sin fotos | «Carga %» y sobrecarga sin base | Alta | Columnas NULL; umbrales inactivos hasta las fotos |
| R10 | Sin factura ni contadores por línea | Costos solo estimados | Alta | Precios con vigencia y `es_estimado`; cobertura (S9b) cuando lleguen |
| R11 | Inversor del agitador de marca desconocida | Lecturas eléctricas del agitador NULL | Media | Mapa por modelo cargable desde la consola |
| R12 | Flash del nodo al 93 % | No cabe NimBLE ni la salud ampliada | Media | Partición nueva; medir en S12 |
| R13 | Precisión BLE insuficiente entre líneas | Ubicación «dudosa» | Media | Piloto con umbrales; plan B UWB |
| R14 | Doble verdad (cortes, marcha) | Cifras distintas en pantallas | Media | Un solo dueño por concepto (F05) |
| R15 | Cifras de costo visibles a todos | Fuga de datos privados | Baja | Permiso `VER_COSTOS`; datos confidenciales del usuario fuera de documentos y cálculos |
| R16 | Push o despliegue sin permiso | Cambios no revisados en producción | Baja | §11 puntos 7–8 |
| R17 | Conversación pesada | Pérdida de contexto | Media | Traspaso a sesión nueva con `ESTADO.md` al día |
| R18 | Chrome headless abierto | Memoria agotada, SQL sin respuesta | Media | Cerrar procesos al terminar |
| R19 | `VERTEX_DEMO` ya usa ≈ 41 % de 10 GB (4,15 GB, demo que crecía ≈ 1,7 GB/mes) | El volcado de S11 rompe la meta de < 60 % en semanas | Alta | Tarea 1 de S11: medir, detener la demo, archivar y purgar `Mediciones` demo, compactar; meta < 60 % tras el volcado |
| R20 | Un procedimiento que lee el detalle de 5 min no existe al purgar el mes | Dato perdido: no se recalcula sobre meses purgados | Media | S2 entrega todos los procedimientos y servicios; el minado solo llama lo aprobado en S2 |
| R21 | Cupo de los correos y de Drive, vida útil de la USB (≈ 0,55–1,0 GB/año en cada destino, 5,5–10 GB a 10 años) | Copias que dejan de existir sin aviso | Media | Revisar el cupo cada año, rotar la USB y re-verificar huellas (O12) |
| R22 | Cambiar configuración o meter lecturas reales en `VERTEX_PRUEBA` mientras se mina | Meses minados que no cuadran (O2) | Media | Configuración congelada durante el minado; S6 y las pruebas de S12 en una copia aparte o después de S5 |
| R23 | Contadores y factura dependen de terceros | Costos solo estimados; volcado bloqueado si se esperaran | Alta | S9 partido: S9a (precios estimados) en la ruta; S9b (cobertura con contadores) fuera de ella |
| R24 | Advertencias tomadas como diagnóstico | Causas mal asignadas | Media | Las advertencias no son causas: el usuario revisa en Cambios de estado y anota la causa |

---

## 13. Control de cambios

- **Datos:** toda variable o tabla nueva pasa primero por el diccionario (F05) y luego por una migración con reversa; lo que sea
  ampliable (plantas, líneas, inversores, umbrales, parámetros, catálogos) se agrega como **fila** desde la consola, sin migración.
- **Charter:** cada cambio sube la versión de este documento y se anota en `ESTADO.md` de F06; se aprueba como cualquier fase.
- **Sprints:** se agregan, parten o reordenan solo con visto bueno del usuario; un sprint no empieza sin su mensaje 1-4.
- **Pantallas:** las mejoras son **propuestas** (§14) hasta que el usuario las apruebe; ninguna se construye sin aprobación.
- **Fases y commits:** cada commit empieza por el código de fase (`F0x: …`) y solo con «aprobado»; al aprobar una fase, marca
  `fase-<código>`. **Propuesta:** cerrar F04 con lo hecho (marca `fase-F04`) y ejecutar los sprints S0–S15 en una fase nueva
  **«F07 · implementación · plan del charter»**, con commits `F07: S3 · …`. También crear la marca `fase-F00` que falta.
- **GitHub (con permiso):** cerrar los hitos E0 «S5» y «S6» (sus issues están cerrados) y crear hitos nuevos con el nombre completo
  del sprint (p. ej. «S2 · base de datos · migraciones en VERTEX_PRUEBA») para no confundirlos con E0.
- **Precios:** se reemplazan por valores reales con nueva vigencia; nunca se sobrescribe un precio anterior.

---

## 14. Propuestas de mejora de pantallas (solo propuestas, pendientes de aprobación)

| # | Propuesta | Sprint donde encajaría |
|---|---|---|
| P1 | Consola de configuración: plantas, líneas, tramos, cajas, tomas; tipos de equipo, funciones y perfiles; modelos de inversor y su mapa; umbrales; parámetros por ámbito; catálogos | S6 |
| P2 | Ficha del equipo (CERO o motor de tramo): placa, motores, inversores, sondas, componentes, rol, totales del mes | S6 / S8 |
| P3 | Bandeja de paros propuestos para confirmar causa | S8 |
| P4 | Horas reales frente a SAP por equipo | S8 |
| P5 | Producción: carga del programa con vista previa y confirmación; cierre de lote | S7 |
| P6 | «Energía y red» para TI: interrupciones, señal Wi-Fi por nodo, bajones de tensión | S4 |
| P7 | Calendario de líneas en Distribución (activa / apagada por programa) | S6 |
| P8 | Cierre mensual: compilación, archivo, registro y verificación de las 4 copias, purga | S3 / S5 |
| P9 | Gráficas comparables (2–4+ variables) y exportables en todas las pantallas | S10 |
| P10 | Mapa de planta con la ubicación estimada de los CEROS desconectados | S13 |
| P11 | Filtro por acción en el servidor para el Registro de cambios (`@accion`) | S6 |
| P12 | Conservar los filtros elegidos al cambiar de pantalla | S10 |
| P13 | Historial del mes: lista de meses cerrados, estados y totales, gráfica comprimida y archivo en solo lectura con su huella (requisito de S10; la forma de la pantalla se aprueba) | S10 |
