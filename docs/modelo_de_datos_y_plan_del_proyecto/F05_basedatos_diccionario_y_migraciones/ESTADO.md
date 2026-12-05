# F05 · Base de datos · Diccionario y migraciones — ESTADO

**Estado:** **aprobada el 05/12/2026** (marca `fase-F05`). Solo documentos: nada se aplicó a ninguna base ni se tocó código; se aplica en S2.
**Conversación:** 03/12/2026. Tres agentes independientes (A1, A2, A3) propusieron el diccionario; un consolidador los
juntó por coincidencias (3/3 o 2/3 se adopta; si no, la opción más simple, marcada **[C]**) y aplicó las respuestas del
usuario del 03/12.

## Entregables

| Archivo | Contenido |
|---|---|
| `diccionario_de_datos.md` | Convenciones, jerarquía, cada tabla nueva o alterada con tipo, nulidad, fuente, frecuencia, quién la llena, retención y hardware; catálogos con sus valores |
| `migraciones_en_papel.md` | Lista cerrada V017–V028: propósito, DDL, semilla, procedimientos, reversa (scripts 15–26) y si el minado la llena; resumen y cálculo de volumen frente a 10 GB |
| `ESTADO.md` | Este archivo |

Resumen: **12 migraciones, 49 tablas nuevas, 29 tablas existentes alteradas** (recontado el 03/12), 4 vistas nuevas y 4 de
compatibilidad (`CortesEnergia`, `EquiposCero`, `PerfilesRegistros`, `PerfilRegistroVariables`). Volumen (120 tomas, 60 nodos): 12 meses ≈ 0,79 GB (8 % de 10 GB); 10 años ≈ 2,2 GB (22 %).

## Respuestas del usuario incorporadas (03/12)

1. El agitador tiene **inversor propio, de cualquier marca**: `ModelosInversor` + `MapaRegistrosInversor` + `CodigosFallaInversor`
   por modelo; lecturas con magnitudes neutras; `UmbralesInversor` por modelo y por inversor; un CERO doble = 2 tomas e inversores.
2. Límite real **10 GB** (lo impone el servidor).
3. Retención **mes a mes**: en la base solo el detalle del mes en curso y del que se cierra; quedan estados, eventos, paros,
   mantenimiento, producción y totales del mes.
4. **No hay conversión gráfica → datos**: la gráfica se guarda comprimida solo para ver; los datos fieles son el archivo
   comprimido del mes con huella SHA-256 y 4 copias verificadas (DRIVE, CORREO_1, CORREO_2, USB; sin direcciones).
5. Banco 2 entre L3 y L4, ~20–25 m abajo del banco 1; L1, L2, L6 del lado del banco mecánico; **no existe línea 7**.
6. **Todo ampliable desde la consola sin migraciones** (plantas, número de líneas, tramos, cajas, tomas, inversores, modelos,
   umbrales, parámetros): sin CHECK de cantidades ni listas; listas cortas en `CatalogosValores`.
7. **Equipo genérico**: `EquiposCero` → `Equipos` con `TiposEquipo` (`CERO`, `MOTOR_TRAMO_CORREA`), `FuncionesMotor` y
   `TramosLinea`; motores, inversores, lecturas, paros, mantenimiento y totales cuelgan del equipo. Los tipos nuevos **no se minan**.

## Decisiones por coincidencia

«otra» = ese agente propuso otra forma; el detalle está en sus propuestas.

| Tema | A1 | A2 | A3 | Adoptado |
|---|---|---|---|---|
| Claves cortas en tablas grandes | otra | SMALLINT (`_sid`) | SMALLINT (`_n`) | SMALLINT (2/3) |
| Generar la clave corta | IDENTITY | SEQUENCE | IDENTITY | IDENTITY (2/3) |
| Lecturas como enteros escalados | no | sí | sí | sí (2/3) |
| PK agrupada de lecturas | (toma, instante) | (instante, toma) | (instante, toma) | (instante, toma) (2/3) |
| `RecepcionLotes` del contrato | se retira | se retira | se conserva | se retira (2/3) |
| `LecturasToma` del contrato | se retira | se retira | se retira | se retira (3/3) |
| Cortes y falta de red con un solo dueño | sí | sí | sí | sí (3/3); nombre `InterrupcionesEnergiaRed` [C] |
| Clase «energía de caja» | no | sí | sí | `ENERGIA_CAJA` (2/3) |
| Rol del CERO con historial | sí | otra | sí | `EquipoRolHistorial` (2/3) |
| Tipo simple/doble | otra | `PerfilesEquipo` | `PerfilesEquipo` | `PerfilesEquipo` (2/3) |
| Placa en `Motores` | sí | otra | sí | `Motores` (2/3) |
| Segunda sonda con posición | no | sí | sí | sí (2/3), hoy por función de motor |
| Componentes serializados | sí | no | sí | `TiposComponente` + `Componentes` + historial (2/3) |
| Parámetros con vigencia | ámbito | ámbito | ámbito | `ParametrosHistorial` con ámbito (3/3) |
| Líneas apagadas por programa | sí | sí | sí | `CalendarioLineas` con `PARO_PROGRAMADO` |
| Mantenimiento como orden | sí | sí | sí | clase, SAP, estado, lugar; un componente por orden (2/3) |
| Plan de mantenimiento | no | sí | sí | `PlanesMantenimiento` (2/3) |
| kWh en el cierre de lote | no | sí | sí | sí (2/3) |
| Precios | 4 tablas | 4 tablas | 1 tabla (`Precios`) | 4 tablas con vigencia (2/3) |
| Medidores de la planta | sí | sí | sí | `MedidoresEnergia` + lecturas (3/3) |
| Tablas de ubicación | se minan | vacías | vacías | vacías (2/3) |
| `SEDIM_PICO_FACTOR` / `HORAS_CICLO` | coinciden | coinciden | — | 2,0 / 2160 (2/3) |

## Decisiones del consolidador [C]

| Decisión | Razón |
|---|---|
| Sufijo `_num` para claves cortas | Ningún nombre coincidió; es el más legible |
| `_ca` = 0,01 A | Cabe en SMALLINT hasta 327 A con resolución útil |
| `origen` TINYINT 1/2 en tablas grandes | Ahorra bytes por fila |
| Una sola `EventosInversor` | Arranques, frecuencia y fallas comparten forma; menos tablas |
| JSON crudo 14 días comprimido | Basta para depurar; pesa 0,12 GB fijo |
| `UMBRAL_ACTUALIDAD_MIN` 12 | Con envío de 5 min, 6 marca casi siempre «desactualizado» (`SEDIM_REPOSO_PREVIO_MIN` se retiró el 03/12 por respuesta del usuario) |
| `Paros.estado` PROPUESTO/CONFIRMADO/DESCARTADO + causa sugerida | El sistema propone y la persona confirma |
| `PreciosProducto` con producto/formato NULL = general | Una tabla para precio general y por formato |
| `UmbralesInversor` como tabla propia | Precedencia clara INVERSOR > MODELO > variable |
| `LecturasInversorExtra` + magnitudes neutras + mapa por modelo | Admite cualquier marca sin columnas nuevas |
| Un archivo por línea y mes | ~4–8 MB: cabe como adjunto de correo |
| Códigos de áreas sin renombrar | Tienen historia |
| `FRECUENCIA_RED` → `FRECUENCIA_SALIDA` | Lo que se lee es la salida del inversor |
| Lado de la línea por catálogo (`lado_valor_id`) | Sirve a cualquier planta |
| `CatalogosValores` única para listas cortas | Ampliar sin migración con una sola pantalla de consola |
| Renombrar `EquiposCero` → `Equipos` + vista `EquiposCero` | Modelo genérico sin romper el código actual |
| `TiposComponente`/`Repuestos` por tipo de equipo y perfil (NULL = todos) | Reemplaza el CHECK SIMPLE/DOBLE/AMBOS |

## Preguntas abiertas: todas cerradas el 05/12/2026

| Pregunta | Respuesta del usuario (05/12) |
|---|---|
| ¿El rol del CERO es fijo o cambia por producto? | Cambia: principal, auxiliar o en mantenimiento según el momento; historial con vigencia (`EquipoRolHistorial`) |
| E2-01 (corriente del motor) programado en el inversor | Corriente nominal de placa con un pequeño margen; semilla = placa a 440 V (Cemer ≈ 2,7 A, Techtop 1,49 A), editable por motor; el valor real se lee del GA500 en S12 |
| ¿La tercera se registra aparte en el cierre de lote? | Sí: `m2_tercera` (V026) |
| Código de la planta | `CI-CUC` (Cúcuta) |
| Guardamotores | Cada caja tiene un guardamotor general en el riel (10–40 A) y uno antes de cada inversor; ambos valores editables, sin semilla fija |
| ¿Otra planta en la misma base? | Cabe (≈ 30 % a 10 años); no se mina; todo escalable |
| ¿U1-01 = registro 0040? | Dato de la ficha técnica del GA500 (web); `confirmado = 0` hasta verificarlo con el inversor real en S12 |
| Ubicación de bodega de reserva y lavado | Son puntos del plano (Lugares), sin dirección |
| Tramos de correa por línea | 20 por línea en la demo (real ≈ 35), solo tablas, sin lecturas |

**Resueltas el 03/12:** inversor propio del agitador; límite 10 GB; ubicación del banco 2; no hay línea 7; todo configurable
desde la consola; equipo genérico; 10 cajas por línea y 2 tomas por caja (120 tomas); proporción de dobles = dato
configurable (no supuesto); sedimentación e indicios de falla como advertencias sin minutos de reposo; 4 líneas activas y
2 apagadas; nombre de la empresa y su dominio autorizados en el repositorio.

**Cerradas el 04/12 (respuestas ya dadas por el usuario):**
- **Precio del m²:** no se calcula promedio ni mediana; VERTEX existe para quitar los promedios. Precio por producto, formato
  y calidad con vigencia, cargado por el administrador; sin precio vigente no se estima. **IVA 19 %** (`IVA_PCT`, editable).
- **Líneas apagadas:** 2 de 6, alternativas por periodo (L1, L2, L5…; hoy L3 y L5); sin pareja fija.
- **Copias del minado:** correo y USB **simuladas** en `VERTEX_PRUEBA`; reales solo al pasar a `VERTEX_DEMO`.
- **`VERTEX_PRUEBA`:** si julio queda conforme, se vuelca a `VERTEX_DEMO` y se borra esa base; las herramientas se conservan.
- **Inversor:** Yaskawa **GA500** en bomba y agitador (ya en el estudio de F03); el mapa de registros sale de ese estudio.
- **Placas (fotos enviadas con la del CERO):** agitador (aspas) **Techtop T713-4**, 0,55 kW, 1715 rpm, trabaja en estrella a **440 V → 1,49 A** (placa: 2,71/1,57 A a
  220/380 V), cos φ 0,66, IE3, rodamientos 6202-2RZ C3. Bomba (vertical) **Cemer IE1-MSE90S-4**, 60 Hz 1,32 kW, 1680 rpm,
  4,3/2,5 A (275/480 V), cos φ 0,79, rodamientos 6205-2RS C3. Fotos en `docs/fases/F07_implementacion/placas_motores/` (`placa_01`…`04`; la 03 y la 04 son fotos de planta, no placas). La bomba Cemer trabaja en **estrella (Y) 480 V, 60 Hz, 2,5 A**; el régimen Δ 275 V / 4,3 A y el de 50 Hz van en `regimen_alterno_json`. Datos completos (rpm, IE1/IE3, montaje, IP, aislamiento, servicio, rodamientos, peso, fabricado) en columnas de V018; todo motor BOMBA = Cemer y todo AGITADOR = Techtop en el minado.
- **Resumen por hora (`ResumenMedicionHora`, V016 de F04):** no es un dato que se guarde: es un paso intermedio para dibujar
  la gráfica del mes (720 puntos por variable en vez de 8.640). Se calcula al compilar y se borra siempre con la purga. `RESUMEN_HORA_EN_BASE` se retira.
- **Pantallas:** las del boceto C3 aprobado el 04/12 reemplazan las «propuestas de pantallas» de abajo.

## Pendiente de terceros (no bloquea el esquema)

- Ninguno: placas e inversor cerrados el 04/12 (ver arriba).

## Hallazgos en el repositorio y GitHub

- `R__sp_vx_estados_recalcular.sql` (≈ línea 266) todavía convierte un hueco en `MANTENIMIENTO`; la decisión del 29/11 no se
  aplicó. Se corrige en V022 (hueco = `SIN_SENAL`).
- Valores incoherentes: `OPCION_CAPTURA` = A (se eligió B), `INTERVALO_REGISTRO_MIN` = 1 (el nodo envía cada 5),
  `HORAS_CICLO_OBJETIVO` = 720 (supone 8 h/día; la planta es 24/7), planta semilla «Bogotá» (es Cúcuta). Se corrigen en V017/V019.
- CHECK de «6 líneas» en V012, V015 y V016 (`CK_Cajas_linea`, `CK_ProdLotes_linea`, `CK_GrafMensuales_linea`); se quitan en V017.
  También fijan cantidades `CK_Cajas_posicion` (1–10) y `CK_Tomas_numero` (1–8) de V012: V017 los borra y los recrea como `> 0`.
- «1 a 6» fijo también en `R__sp_vx_compilacion_datos.sql`, `R__sp_vx_compilaciones_listar.sql`,
  `R__sp_vx_produccion_programa_cargar.sql`, en `LINEAS = [1..6]` de `admin-espacio.service.ts` (backend) y
  `consola/espacio/espacio.service.ts` (frontend), y en las cajas demo de la consola.
- `EstadoRegistros` no tiene purga y `RegistrosOriginales.raw_payload` no tiene retención; se cubren en V020/V027.
- El firmware actual solo imprime el RSSI; no envía la salud del nodo que pide `LecturasNodo5min`.
- La referencia U1-01 = 0040 no está en el estudio GA500 de F03.
- No hay sensor de piezas: la producción sale del programa y del cierre de lote.
- Hitos S5 y S6 abiertos en GitHub; faltan las marcas `fase-F00` y `fase-F04`.
- **Límite de 10 GB:** corregido en S0 (05/12/2026) en `docs/OPERACION.md`, F02a, F03, F04, el procedimiento de espacio,
  el backend y la consola; los bocetos de F02b y F04 llevan una nota de registro histórico.

## Propuestas de pantallas (solo propuestas, pendientes de aprobación)

- Consola: **plantas, líneas, tramos, cajas, tomas**; **tipos de equipo, funciones de motor y perfiles**; **modelos de inversor
  y su mapa de registros**; umbrales por modelo e inversor; parámetros por ámbito; catálogos cortos.
- Ficha del equipo (CERO o motor de tramo): placa, motores, inversores, sondas, componentes, rol, totales del mes.
- Bandeja de paros propuestos para confirmar causa.
- Producción: carga del programa mensual con vista previa y confirmación; cierre de lote.
- «Energía y red» para TI: interrupciones, señal Wi-Fi por nodo, bajones de tensión.
- Calendario de líneas en Distribución.
- Horas reales frente a SAP.
- Cierre mensual: compilación, archivo, registro y verificación de las 4 copias, purga.

## Archivos que tocará la implementación

- `database/migrations/V017…V028__*.sql` y `database/scripts/15…26_revertir_V0xx.sql`.
- Procedimientos: `R__sp_vx_estados_recalcular`, `sp_vx_captura_lote_recibir`, `sp_vx_distribucion_obtener`,
  `sp_vx_arbol_obtener`, `sp_vx_equipos_listar`, `sp_vx_tendencia_variable`, `sp_vx_get_horas_motor`,
  `sp_vx_cambios_estado_detectar`, `sp_vx_registrar_intervencion`, `sp_vx_produccion_programa_cargar`,
  `sp_vx_compilacion_mensual`, `sp_vx_purga_ejecutar`, `sp_vx_compilacion_datos`, `sp_vx_compilaciones_listar`, los
  `sp_vx_*_cambiar` y los nuevos listados en cada migración (todos en S2, antes del minado).
- `database/seeds/01_reference_data.sql` y `database/scripts/05_parametros_calculo_estados.sql` (valores corregidos).
- Backend: `apps/backend/src/domains/mantenimiento` (nuevo), `domains/retencion` (archivo del mes), captura (formato por toma),
  consola (configuración).
- Firmware: envío por toma según el mapa del modelo y salud del nodo.
- Frontend: consola de configuración, leyenda «Sin señal» de la dona, pantallas propuestas si se aprueban.

## Revisión del 03/12/2026

Tres revisores independientes (solo lectura) y un corrector. Regla: se corrige lo que señalan 3/3 o 2/3; lo de uno solo, si
se verificó en el repositorio como error objetivo; lo demás queda como observación no adoptada.

**Corregido**
- **Tomas (3/3; resuelto con la respuesta del usuario):** el supuesto de 36 cajas y 72 tomas estaba mal. La planta tiene 10
  cajas por línea y 2 tomas por caja = 120 tomas y 60 nodos (lo que ya crea V012, verificado). La proporción de dobles es un
  dato configurable, no de diseño; dato de prueba del minado: 24 dobles + 36 simples = 84 de 120 tomas. Volumen rehecho:
  12 meses ≈ 0,79 GB (8 %); 10 años ≈ 2,2 GB (22 %); segunda planta ≈ 4,4 GB (44 %); el resumen por hora no se guarda en la base (paso intermedio de la gráfica, se borra con la purga).
- **Cálculos antes de la purga (3/3):** regla escrita en V027 y en el diccionario §0; columnas `puntos_anomalos`,
  `cambios_frecuencia` y `sesiones_huerfanas` en `ResumenMensualEquipo`; el lote sella sus kWh antes de la purga.
- **Prueba de restauración (2/3):** paso 4 del flujo de cierre (descargar de cada copia, huella, reimportar en base temporal,
  comparar filas y sumas con diferencia 0) antes de `ARCHIVADO`.
- **Sedimentación (2/3; regla del usuario del 03/12):** no es diagnóstico sino **advertencia**: motor en estado normal con
  pico de corriente o par al arrancar (umbral `SEDIM_PICO_FACTOR` editable por modelo de inversor, inversor o equipo) →
  cambio de estado con advertencia «POSIBLE_SEDIMENTACION» en `CambiosEstado` (`advertencia_valor_id`, `refuerzos` 0–3,
  `evento_id`); refuerzan desconexión o sonda retirada, apagado a los 30–40 min y acostado. Sin minutos de reposo: se
  retiraron `SEDIM_REPOSO_PREVIO_MIN`, `EventosInversor.min_quieto_previo` y `Paros.senales_sedimentacion`. Los indicios de
  falla (pico de voltaje, recalentamiento, sobrecorriente) también son advertencias (catálogo `ADVERTENCIA`). El usuario
  anota la causa. Nueva marca `Equipos.revisar_antes_uso` (con el cambio de estado que la encendió), aviso al reconectar.
- **Líneas (3/3):** 4 activas y 2 apagadas en la semilla de `CalendarioLineas` y en las preguntas (L5–L6 por defecto).
- **Energía (3/3 sobre el ± 5 %):** se compara la cobertura (inversores medidos ÷ contador de línea), no un cuadre directo;
  indicador «kWh de CEROS por m²».
- **Multiplanta en costos (1, error objetivo):** `planta_id` (NULL = todas) en `CostosUnitarios`, `PreciosProducto` y
  `PreciosRepuesto`, dentro de sus índices vigentes.
- **Mapa de registros duplicado (1, verificado en V012):** `PerfilesRegistros`/`PerfilRegistroVariables` pasan a
  `ModelosInversor`/`MapaRegistrosInversor`; las viejas quedan `*_V012` con vistas de compatibilidad.
- **Copias a correo y USB (pedido):** el cierre se detiene hasta que el usuario hace o aprueba cada una.
- **V017 (1, verificado):** `CK_Cajas_posicion` ya existía en V012 (la migración fallaba); se borran y recrean sin tope
  `CK_Cajas_posicion` y `CK_Tomas_numero`.
- **«1 a 6» en código no listado (1, verificado):** tres procedimientos y dos `LINEAS = [1..6]` añadidos a hallazgos y archivos.
- **Cierre de lote inmutable (2/3):** versión nueva con motivo en vez de corregir; trigger sin UPDATE ni DELETE.
- **Recuento (1, verificado):** 29 tablas alteradas (no 24); 4 vistas de compatibilidad y 4 tablas renombradas.
- **Referencias (2/3):** `web_sintesis.md` → ruta real de la síntesis. `SesionesMarcha` es tabla nueva (no existe en el
  repositorio). Fuente del kWh NT2 = pliego de un comercializador, confianza media. Fotos de placa: cerrado el 04/12 (ya no hay nada pendiente de placas).
  `Mediciones` ≈ 560 B medidos en F04 junto al 715 B estimado. `VERTEX_DEMO` hoy ≈ 41 % de 10 GB (nota en el volumen).
- **Nombre de la empresa:** autorizado por el usuario el 03/12/2026; se conserva el código de planta `CI-CUC`.

**Observaciones no adoptadas (un solo revisor, sin error objetivo verificado)**
- Listas fijas en CHECK (`CopiasArchivoMensual.destino`, `Nodos.tipo`, `ModelosInversor.protocolo`,
  `CodigosFallaInversor.grupo`) a pasar a `CatalogosValores`: se dejan como estados del sistema.
- Detectar el cambio de frecuencia con `frec_prom_chz` mientras U1-01 no se confirme en banco.
- Revisar `TomaPresencia` frente a `SesionesMarcha` y `EjecucionesMantenimiento` frente al nuevo cierre.
- Rol vigente en el paro: ya está cubierto por `Paros.rol_cero`.
- Hora de técnico como rango: ya cubierto por `valor_min_cop`/`valor_max_cop`.
- ~~Precio del m² con promedio o mediana~~: cerrado el 04/12 (ver «Cerradas el 04/12»).

## Cómo corregir esta fase

Leer solo este `ESTADO.md`, `diccionario_de_datos.md` y `migraciones_en_papel.md`. Cambiar primero el diccionario y luego la
migración afectada, manteniendo la lista cerrada V017–V028 y la numeración de reversas 15–26. Si cambia una tabla, rehacer el
resumen y el volumen al final de `migraciones_en_papel.md`. Al aprobar: marcar la fase en el `CLAUDE.md` raíz, commit con
«F05: …» y marca `fase-F05`.

- **Conciliación con C3 aplicada (04/12/2026), pendiente de aprobación.** Retirado `RESUMEN_HORA_EN_BASE` y las variantes «con resumen por hora en la base» en este ESTADO; plan por horas 2.160 h; las FALTA-1…17, 25, 26, 30 y 31 del informe `docs/fases/F07_implementacion/conciliacion_C3_F05_F06.md` caben en V017–V028 (sin migraciones nuevas) y se aplican en S2. El diccionario y las migraciones en papel los ajusta otro agente. F05 sigue sin aprobar.

- **05/12: aplicado `sin_huecos_minado.md` (sigue en revisión, NO aprobado).** En este ESTADO: ruta de las fotos de placa y datos completos de ambos motores (Cemer en estrella 480 V / 2,5 A); quitado todo pendiente de placas. Decisiones que el diccionario y las migraciones deben reflejar (las aplican otros agentes): minado de tramos (20 por línea, solo tablas, sin lecturas), balizas, postura, receptor y baliza fija, medidores 6 de línea + 1 de planta; `CostosUnitarios`, `PreciosRepuesto`, `caudal_lh` y áreas distintas de Líneas vacías; áreas sin `TRANSPORTE`, con SEMIELABORADOS y Mantenimiento; `EventosInversor.origen_frecuencia`; `CausasParo.activo` en V023; `ProduccionLotes.fin_tentativo`; Administración › Tablas (60 tablas).
