# F07 · Decisiones cerradas del usuario

**Cómo usarlo:** antes de preguntar al usuario o marcar algo como pendiente, buscar aquí; si está, se aplica sin preguntar. Si una decisión cambia, se edita la fila (no se duplica) con la fecha nueva.

Si dos fuentes se contradicen, gana la más reciente y se anota en la fila. Abreviaturas de fuente: **F07** = `docs/fases/F07_implementacion/ESTADO.md`; **F05** y **F06** = los `ESTADO.md` de `docs/modelo_de_datos_y_plan_del_proyecto/F05_…` y `F06_…`; **CONC** = `conciliacion_C3_F05_F06.md`; **NOCHE** = `decisiones_04dic_noche_sin_huecos.md` (notas de la sesión local_215c06eb, 04/12 noche; la más reciente); **F03** = `docs/fases/F03_plan_implementacion/ESTADO.md`; **CLAUDE** = `CLAUDE.md` raíz.

## 1. Alcance y arquitectura

| N.º | Decisión | Fecha | Fuente |
|---|---|---|---|
| 1 | Alcance del proyecto = toda la planta; foco actual = líneas / esmaltado / CEROS. Una sola planta, **Cúcuta** (código `CI-CUC`) | 04/12 | NOCHE, F05 |
| 2 | Las áreas grandes (preparación de pasta, preparación de esmalte, prensado, líneas, hornos, selección y empaque, semielaborados) se crean **vacías, sin datos ni minado**. Solo Líneas (zona de esmaltado, CEROS) tiene equipos y datos. Repetido tres veces por el usuario: no minar otras áreas | 04/12 | NOCHE |
| 3 | Equipo genérico: `EquiposCero` → `Equipos` con `TiposEquipo` (`CERO`, `MOTOR_TRAMO_CORREA`), `FuncionesMotor`, `TramosLinea`; prensas, hornos, etc. se agregan después sin migraciones que rehagan lo existente. Ubicación genérica: cualquier equipo en cualquier área; la línea es un tipo de zona más | 03–04/12 | F05, F07, NOCHE |
| 4 | Todo ampliable desde la consola sin migraciones (plantas, líneas, tramos, cajas, tomas, inversores, modelos, umbrales, parámetros): sin CHECK de cantidades ni listas; listas cortas en `CatalogosValores` | 03/12 | F05 |
| 5 | Arquitectura: monolito modular (un servidor, una base); no se pasa a microservicios | 28/11 | CLAUDE, NOCHE |
| 6 | **Regla 20/80:** nada de F05 se retira aunque el boceto no lo use; lo que no tenga pantalla queda en el modelo (columnas NULL, tablas listas para cruzar) y se alimenta después. Nada debe obligar a reinstalar o rehacer el proyecto | 04/12 | F07 |
| 7 | **Sin huecos para el minado:** todo lo de m², energía, producción, mantenimiento, gráficas o proyecciones tiene tabla completa, se **mina** y tiene formulario o pestaña en el boceto (`.plano`, «BORRADOR · por pulir»). Solo pueden quedar vacías las características técnicas del producto (espesor, esmalte g/m², absorción, peso por litro…) y lo que se marque explícitamente como vacío | 04/12 | NOCHE, F07 |
| 8 | Inversor: Yaskawa **GA500** en bomba y agitador; el mapa de registros sale del estudio de F03. Agitador con inversor propio de cualquier marca (`ModelosInversor` + `MapaRegistrosInversor` + `CodigosFallaInversor`); un CERO doble = 2 tomas e inversores | 03–04/12 | F05, F03 |
| 9 | Opción de captura **B** (nodo por caja de inversores): solo sonda en el CERO, Wi-Fi de planta, fuente 110→5 V por caja; la Opción A queda intacta con selector A/B en la consola | 29/11 | CLAUDE, F03 |

## 2. Base de datos y retención

| N.º | Decisión | Fecha | Fuente |
|---|---|---|---|
| 10 | Límite real **10 GB** (lo impone el servidor). Los «50 GB» de OPERACION.md, F02a, bocetos y consola se corrigen en S0 | 03/12 | F05, F06 |
| 11 | Retención **mes a mes**: en la base solo el detalle del mes en curso y del que se cierra; quedan estados, eventos, paros, mantenimiento, producción y totales del mes | 03/12 | F05 |
| 12 | **No hay conversión gráfica → datos:** la gráfica mensual se guarda comprimida solo para ver; los datos fieles son el archivo comprimido del mes con huella SHA-256 y 4 copias verificadas (DRIVE, CORREO_1, CORREO_2, USB; sin direcciones). Un archivo por línea y mes | 03/12 | F05 |
| 13 | Copias a correo y USB: el cierre se detiene hasta que el usuario hace o aprueba cada una. En `VERTEX_PRUEBA` se **simulan**; reales solo al pasar a `VERTEX_DEMO` | 03–04/12 | F05, F06 |
| 14 | Prueba de restauración antes de `ARCHIVADO`: descargar de cada copia, huella, reimportar en base temporal, comparar filas y sumas con diferencia 0 | 03/12 | F05, F06 |
| 15 | **Resumen por hora** (`ResumenMedicionHora`): paso intermedio de la gráfica del mes (720 puntos por variable en vez de 8.640); se calcula al compilar y se borra siempre con la purga. `RESUMEN_HORA_EN_BASE` retirado en los 17 lugares (el código, en S2) | 04/12 | F05, F07, CONC |
| 16 | **Meses cerrados solo en el Dashboard** (estados, totales y gráfica guardada del mes); nunca baja de Drive el detalle de 5 min; las demás pestañas ven solo el mes en curso. (Resuelve DUDA-1 y DUDA-2 de CONC) | 04/12 | F07 |
| 17 | Cierre de lote inmutable: versión nueva con motivo en vez de corregir; trigger sin UPDATE ni DELETE | 03/12 | F05 |
| 18 | Volumen: 120 tomas, 60 nodos; 12 meses ≈ 0,79 GB (8 %); 10 años ≈ 2,2 GB (22 %). Una segunda planta cabe (≈ 4,4 GB a 10 años) | 03/12 | F05 |
| 19 | `CausasParo.activo BIT NOT NULL DEFAULT 1` (V021) para apagar una causa sin borrarla | 04/12 | NOCHE |
| 20 | `VERTEX_DEMO` ≈ 41 % de 10 GB: medir, archivar y purgar `Mediciones` demo y compactar antes del volcado (meta < 60 %) | 03/12 | F06 |
| 21 | Cambio de nombres: `FRECUENCIA_RED` → `FRECUENCIA_SALIDA`; `UMBRAL_ACTUALIDAD_MIN` = 12; `SEDIM_PICO_FACTOR` = 2,0; hueco de datos = `SIN_SENAL` (no `MANTENIMIENTO`); se corrigen valores incoherentes (`OPCION_CAPTURA`, `INTERVALO_REGISTRO_MIN` = 5, planta semilla Cúcuta) | 03/12 | F05 |
| 22 | Purga configurable: 80/50 %; avisos de 24 h por color; SQL Server 2025 Express | 29/11 | CLAUDE (F02a) |

## 3. Minado y demo

| N.º | Decisión | Fecha | Fuente |
|---|---|---|---|
| 23 | Prueba decisiva: minado completo de **julio** en `VERTEX_PRUEBA` con la estructura nueva; agosto–noviembre mes a mes después; diciembre queda como mes en curso | 03/12 | F07, F06 |
| 24 | Si julio queda conforme: pasa a `VERTEX_DEMO`, se **borra `VERTEX_PRUEBA`**, se compila la demo a Drive (detalle comprimido + imagen) y en la base quedan solo eventos y estados. Las herramientas de prueba se conservan (copia, túnel, `.env`, `backend-tunel`, bocetos) | 03–04/12 | F07, F05 |
| 25 | `VERTEX_DEMO` captura datos reales 1–3 meses hasta quedar ajustado; luego la base real (vacía) recibe la estructura nueva y empieza a capturar. `VERTEX_DEMO` se borrará tras ~1 mes de datos reales | 03/12 | F07 |
| 26 | El minado usa los procedimientos normales, sin parámetros hechos a la medida; sin cambios de configuración ni lecturas reales en `VERTEX_PRUEBA` durante el minado | 03/12 | F06 |
| 27 | Datos de prueba del minado: 24 CEROS dobles + 36 simples = 84 de 120 tomas (la proporción real de dobles es un dato configurable, no un supuesto de diseño) | 03/12 | F05, F06 |
| 28 | **Se minan como supuestos solo en la base demo:** medidores y lecturas de energía; balizas y postura; cambio de frecuencia del inversor y su motivo; programa del mes (m² stock, umbral %, m² esperados, duración, fecha tentativa); tramos de línea (20 por línea en la demo; real ≈ 35) | 04/12 | NOCHE |
| 29 | **No se minan, tablas vacías:** `CostosUnitarios`, `PreciosRepuesto` (editables desde Administración › Tablas); `caudal_lh` del flujómetro (NULL); tipos de equipo nuevos; tablas de ubicación base | 03–04/12 | NOCHE, F05 |
| 30 | El minado llena la ubicación MANUAL de CEROS fuera de línea y lugares. (Rotación de líneas ELIMINADA el 10/12: ver dec. 117) | 04/12 | CONC, F07 |
| 31 | Líneas: 6 (no existe línea 7). Banco 2 entre L3 y L4, ~20–25 m abajo del banco 1; L1, L2, L6 del lado del banco mecánico. (Rotación de líneas ELIMINADA el 10/12: ver dec. 117) | 03–04/12 | F05, F07 |
| 32 | 10 cajas por línea × 2 tomas = 120 tomas y 60 nodos (como V012). Corrige el supuesto previo de 36 cajas y 72 tomas | 03/12 | F05 |

## 4. Producción y precios

| N.º | Decisión | Fecha | Fuente |
|---|---|---|---|
| 33 | **Sin promedios ni mediana del m²** (VERTEX existe para quitarlos). Precio por producto, formato y calidad, con vigencia editable por el administrador; nunca valores fijos; sin precio vigente no se estima. Costo de oportunidad = m² no producidos × precio vigente del producto del lote | 03–04/12 | F07, F05 |
| 34 | **IVA 19 %** (`IVA_PCT`, editable). Precios con 3 calidades; precio de pérdida usa calidad PRIMERA salvo otra decisión | 04/12 | F05, F07, CONC |
| 35 | Precio de TERCERA sin semilla («por definir»); la tercera se registra como columna opcional en el cierre de lote (admite NULL) | 04/12 | F07, F05 |
| 36 | Datos de producto (m² de tercera, código de lote `L1-2612-03`, espesor, esmalte g/m², absorción y demás de esmaltes): tablas/columnas opcionales; **no bloquean** nada | 04/12 | F07 |
| 37 | Cierre de lote sella los kWh antes de la purga; formulario de cierre de lote se monta en el boceto (verificar primero Producción › Lotes y cierre / «+ Abrir lote») | 03–04/12 | F05, F07 |
| 38 | Programa del mes: `m2_stock`, `umbral_pct`, `m2_esperados`, `duracion_estimada_h` y fecha tentativa se minan y salen como **columnas en Producción › Programa del mes**. Edición reautenticada con bitácora; «Pegar programa» con 5 variables | 04/12 | NOCHE, CONC |
| 39 | ~~No hay sensor de piezas~~ → reescrita 07/12: aún no hay lecturas reales de piezas; el modelo ya las lee por caja (`ProduccionTramoCajas.piezas`) y en la demo se minan. Los m² de un lote abierto salen de piezas × área del formato | 03/12 · 07/12 | F05 · usuario |

## 5. Mantenimiento

| N.º | Decisión | Fecha | Fuente |
|---|---|---|---|
| 40 | **Plan SAP:** preventivo cada **3 meses** calendario (no por falla); en horas = 90 d × 24 h = **2.160 h** (`HORAS_CICLO_OBJETIVO`). El boceto decía 1.500 h: se corrige a 2.160 (corrige también el 720 anterior, que suponía 8 h/día). Resuelve DUDA-3 | 04/12 | F07, F05 |
| 41 | Mantenimiento como orden: clase, SAP, estado, lugar; un componente por orden; tolerancia `PREVENTIVO_TOLERANCIA_DIAS = 7`. Cero costos de la orden en la vista (el costo confidencial queda fuera) | 03–04/12 | F05, F06 |
| 42 | Sedimentación e indicios de falla (pico de voltaje, recalentamiento, sobrecorriente) son **advertencias**, no diagnóstico: pico al arrancar desde estado normal con umbral `SEDIM_PICO_FACTOR` editable; sin minutos de reposo; el usuario anota la causa; marca `Equipos.revisar_antes_uso` y aviso al reconectar | 03/12 | F05, F06 |
| 43 | Paros: el sistema propone y la persona confirma (`PROPUESTO/CONFIRMADO/DESCARTADO`); se agrega «Descartar» en Bandeja (`Paros.nota_descarte`). El motivo del cambio de frecuencia se corrige en Bandeja | 03–04/12 | F05, F07, NOCHE |
| 44 | Se montan en el boceto: botón «Descartar» en Bandeja y **MTBF/MTTR** en Mantenimiento › Ciclo; prioridad de revisión, «llega al banco», «Confirmar revisión» | 04/12 | F07 |
| 45 | Cambio de frecuencia del inversor: `origen` (`TECLADO_INVERSOR` / `PLC_POSTDATA` / `DESCONOCIDO`, defecto DESCONOCIDO), `motivo_valor_id` (VISCOSIDAD, GRAMAJE, OTRO…). Se minan frecuencia y motivo; origen = DESCONOCIDO. Tarea para el estudio del GA500: ver si el inversor informa la fuente de la referencia (botones vs PLC) | 04/12 | NOCHE |
| 46 | CERO acostado y sin conexión = **tiempo de mantenimiento** (siempre se acuesta para mantenimiento) | 04/12 | NOCHE |

## 6. Energía

| N.º | Decisión | Fecha | Fuente |
|---|---|---|---|
| 47 | Medidores y lecturas de contadores: hoy no es posible medirlos; se minan como supuestos solo en demo y tienen **subpestaña en Energía y costos** | 04/12 | NOCHE |
| 48 | Energía = **cobertura** (inversores medidos ÷ contador de línea), no cuadre directo ±5 %; indicador «kWh de CEROS por m²». S9a (precios estimados, en la ruta) y S9b (contadores y factura, fuera de la ruta) | 03/12 | F05, F06 |
| 49 | Cortes de energía y falta de red: estados internos del administrador, detectados comparando con los demás CEROS, sin hardware nuevo; dueño único `InterrupcionesEnergiaRed` | 29/11–03/12 | F03, F05 |
| 50 | Costos con `planta_id` (NULL = todas) en `CostosUnitarios`, `PreciosProducto` y `PreciosRepuesto` | 03/12 | F05 |
| 51 | En Energía › Precios se quita la ficha estática duplicada (espesor/esmalte/absorción por línea), ahora en Administración › Productos y formatos | 04/12 | F07 |

## 7. Red, nodos y captura

| N.º | Decisión | Fecha | Fuente |
|---|---|---|---|
| 52 | S4 = **Red y nodos completa** (topología con puntos de acceso, interrupciones 7 d, tabla RSSI, Informe para TI), casos de red/corte/tensión/huérfana en Bandeja, leyenda «Señales», variable RSSI, anillo/barra de batería. Aceptado | 04/12 | F07, CONC |
| 53 | Intervalo de envío del ESP32 inicia en 5 min; el ESP32 convierte lo del inversor y envía el mismo formato de hoy; el paquete de cada caja se mantiene al día; configuración por caja desde la consola | 29/11 | F03 |
| 54 | Lecturas sin CERO se guardan 2 h, con baliza encendida mientras dure y sonido opcional; limpieza de datos inicia en «nunca» con compilación mensual y eventos críticos conservados | 29/11 | F03 |
| 55 | **Balizas** (S13): una baliza BLE por CERO junto a la sonda DS18B20, pila de moneda, acelerómetro. Alcance toma↔banco ≈ 8–10 m no asegurado (prueba de campo en S13). Previstos en el modelo un nodo `RECEPTOR_BANCO` y una baliza fija de referencia en el banco mecánico (hoy no hay nada en el banco) | 04/12 | NOCHE |
| 56 | **Tramos de línea:** la cinta de esmaltado se divide en tramos, cada uno con motor, inversor, velocidad y sonda de temperatura; fin: estudiar velocidad y desgaste de correas. Se editan en Administración › Tablas; **todavía no salen en el Dashboard** (futuro, S15) | 04/12 | NOCHE |
| 57 | Valor por defecto hasta confirmar: E2-01 y dirección de la corriente = NULL; U1-01 = 0040 con `confirmado = 0`; cajas por guardamotor NULL; bodega de reserva y lavado NULL | 03/12 | F05 |

## 8. Equipos, motores y placas

| N.º | Decisión | Fecha | Fuente |
|---|---|---|---|
| 58 | **Bomba (impeller, T1):** Cemer **IE1-MSE90S-4**, motor vertical; el del `CERO_DOBLE` es el **mismo** que el del `CERO_SIMPLE`. 60 Hz: 1,32 kW, 275/480 V Δ/Y, 4,3/2,5 A, 1680 min⁻¹, cos φ 0,79, 81,5 %. 50 Hz: 1,1 kW, 230/400 V, 4,6/2,7 A, 1400 min⁻¹, 75 %. IP55, clase F, S3-75 %, rodamientos 6205 2RS C3 | 04/12 | NOCHE |
| 59 | **Agitador (aspas, T2):** Techtop **T713-4**, horizontal con reductor, brida B5, solo `CERO_DOBLE`: 0,55 kW (0,75 HP), 1715 rpm, IE3 81,1 %, cos φ 0,66, S1, IP55, clase F, 8,2 kg, 2023.03; 220/380 V 2,71/1,57 A; rodamientos 6202 2RZ C3 | 04/12 | NOCHE |
| 60 | Placas verificadas: V018 con `marca`, `modelo`, `potencia_kw`, `corriente_nominal_a` (régimen de 60 Hz), `corriente_nominal_alt_a`, `conexion`, `regimen_alterno_json`, `placa_verificada = 1`. Se quita todo «pendiente de fotos» de placas en F05/F06/boceto. `placa_03` y `placa_04` son fotos de planta (CERO 48 doble, CERO 44 simple; banco de taller bajo el entrepiso) | 04/12 | NOCHE |
| 61 | Geometría y operación del CERO según `operacion-planta-ceros`: mantenimiento trimestral; CEROS en líneas o banco; dibujo oficial del CERO (SVG aprobado 04/12) | 04/12 | CLAUDE (memoria) |

## 9. Pantallas, boceto C3 y Dashboard

| N.º | Decisión | Fecha | Fuente |
|---|---|---|---|
| 62 | Boceto C3 aprobado el 04/12 en todas sus pestañas (Dashboard, Planta, Equipos, Bandeja, Mantenimiento, Producción, Energía y costos, Red y nodos, Administración), con modo claro/oscuro. Reemplaza las propuestas P1–P13 del charter; §14 = mapa P→pestaña. Copia en `boceto_C3/boceto_C3_aprobado_04dic.html` | 04/12 | F07, F05, F06 |
| 63 | Lo nuevo se dibuja en `boceto_C3/boceto_C3_trabajo.html` dentro de `.plano` («BORRADOR · por pulir», borde ámbar); el aprobado queda intacto | 04/12 | F07 |
| 64 | **Dashboard = solo lectura** para el operativo: meses anteriores (resumen), eventos del momento y variaciones de frecuencia. No se le agrega botón, formulario ni acceso para editar umbrales o parámetros. Todo lo editable va en Bandeja, otras pestañas o Administración | 04/12 | NOCHE |
| 65 | Estética: sin segundas filas de botones (reducir tamaños/espacios); cada formulario nuevo en la pestaña que le corresponde | 04/12 | F07 |
| 66 | Tema claro = el del frontend desplegado («L» azul marino #1F3864, clave `tema_vertex`, claro por defecto). Caso aparte para después: el usuario quiere el claro de la versión «desplegada en Claude» (preguntar cuál artefacto exacto) | 04/12 | F07 |
| 67 | **S10 no se recorta:** se conservan «comparar 2–4 variables» y «exportar». Pestaña **Gráficas** solo del administrador (cruce de variables); pendiente de boceto hasta tener datos, el modelo ya la contempla (`GraficasGuardadas`, V027) | 04/12 | F07 |
| 68 | Cambios de sprint del informe aceptados: S4 = Red y nodos completa; calendario de líneas pasa de S6 a S7. Pendiente de boceto (no cierra nada): zonas por baliza, Distribución con puntos anómalos | 04/12 | F07, CONC |
| 69 | Consola de P6 (F02b): Distribución + Detalle + ficha del CERO en la misma página; refresco cada 5 min; recuadro en «L» en todas las pestañas | 29/11–03/12 | CLAUDE (F02b, F04) |

## 10. Permisos y administración

| N.º | Decisión | Fecha | Fuente |
|---|---|---|---|
| 70 | La consola la ve solo el usuario/administrador; el administrador ve todas las pestañas; permisos por pestaña (`PermisosPestana`, V028) | 29/11–04/12 | F03, F07 |
| 71 | **Administración › Tablas** (nueva; reemplaza «Configuración de 12 secciones» del boceto de trabajo): todas las tablas que un administrador puede llenar, agrupadas por sector (Eléctrico; Mecánico y mantenimiento; Producción; Planta y ubicaciones; Usuarios y roles; Parámetros y catálogos; Energía…); excluye muchos-a-muchos y las que llena el sistema; contar cuántas son | 04/12 | NOCHE |
| 72 | Subpestañas de Administración para líneas, tipos de equipo, perfiles, umbrales, parámetros, catálogos… (resuelve DUDA-4); en la práctica se concentran en «Tablas» (fila 71). Umbrales y parámetros ajustables por CERO y variable; `UmbralesInversor` con precedencia INVERSOR > MODELO > variable | 03–04/12 | F07, NOCHE, F05 |
| 73 | Nombre de la empresa y su dominio autorizados en el repositorio (03/12); el costo confidencial de la orden de mantenimiento sigue prohibido; hora de línea parada sin valor | 03/12 | F05, F06 |

## 11. Gestión, sprints y trabajo con Claude

| N.º | Decisión | Fecha | Fuente |
|---|---|---|---|
| 74 | Fases: F07 «implementación del modelo nuevo» con commits `F07: S3 · …`; sprints S0–S15 (S0 = corrección 50→10 GB, antes de S2; S2 = migraciones y procedimientos en `VERTEX_PRUEBA`); sprints de E0 se citan E0-S1…S6; fechas se fijan al aprobar los sprints, tamaños en sesiones | 03–04/12 | F06, F07 |
| 75 | Orden: guardar boceto → conciliar F05/F06 → responder preguntas y aprobar F05 (S1) y F06 (marcas `fase-F05`, `fase-F06`) → cronograma Gantt (herramienta a elegir por el usuario) y hitos S0–S15 en GitHub (con permiso) → arrancar S0 | 04/12 | F07 |
| 76 | Todas las preguntas abiertas de F05 y F06 están cerradas el 04/12 (precio del m², líneas apagadas, copias simuladas, `VERTEX_PRUEBA`, placas e inversor, resumen por hora, pantallas); quedan solo los «aprobado» de F05 y F06 | 04/12 | F05, F06 |
| 77 | Trabajo largo: delegar varios agentes, uno por tarea concreta. Investigar con mínimo 3 agentes independientes, decidiendo por coincidencias (3/3 o 2/3) | 03–04/12 | F07, F05 |
| 78 | **Cambio de conversación al ~60 %** del contexto (antes 40 %): cada nueva arranca en ~27–30 % solo leyendo. Sesión nueva limpia («fresh»), sin preguntar, dejando antes el `ESTADO.md` al día | 04/12 | NOCHE |
| 79 | Antes de hacer cambios: plan breve (qué entendí, agentes y modelo, qué se toca, cómo) y esperar aprobación. Commit solo con «aprobado»; push solo con permiso cada vez; respaldos de base solo si cambian tablas/datos | 30/11 | CLAUDE |
| 80 | Pedidos del 04/12 22:20 en curso: quitar lo repetido en Energía › Precios; reportar cada FALTA con su pestaña/sector; crear este archivo y revisarlo antes de preguntar o marcar pendientes | 04/12 | F07 |

## Contradicciones resueltas (gana la más reciente)

- Plan por horas: 1.500 h (boceto) y 720 h (semilla antigua) → **2.160 h** (04/12).
- Cambio de chat: 40 % (memoria, 03/12) → **60 %** (NOCHE, 04/12).
- Límite de base: 50 GB en documentos viejos → **10 GB** (03/12).
- Precio del m² con promedio/mediana (pregunta abierta de F05/F06) → **sin promedios** (04/12).
- «Configuración de 12 secciones» (boceto de trabajo) → **Administración › Tablas** (NOCHE).
- S10 recortado en CONC §4 → **no se recorta** (F07, 04/12).
- Lentes de meses cerrados en varias pantallas (DUDA-2) → **solo Dashboard** (F07).
- Tomas: 36 cajas / 72 tomas → **10 cajas × 2 por línea = 120 tomas** (03/12).
- Tablas de ubicación: A1 «se minan» frente a A2/A3 «vacías» → **vacías** (2/3); el minado solo llena ubicación MANUAL de CEROS y lugares (fila 30).

## Respuestas del 05/12/2026 (revisión de `sin_huecos_minado.md`)

| N.º | Decisión | Fecha | Fuente |
|---|---|---|---|
| 81 | Motor Cemer de la bomba trabaja en **estrella (Y) 480 V, 60 Hz**: `corriente_nominal_a = 2,5`, `conexion = 'Y'`; el régimen Δ 275 V / 4,3 A y el de 50 Hz van en `regimen_alterno_json` | 05/12 | usuario |
| 82 | **Tramos en la demo: sin lecturas** de 5 min (tramos, motores, inversores, sondas y velocidades fijas); no ocupan espacio de la parte que se purga. **Reescrita 09/12 (V031):** el inversor de cada tramo **sí** tiene punto: ocupa un punto de la caja más cercana (demo: tramo de orden *k* → caja ⌈*k*/2⌉ de su línea) en `TomaInversorHistorial` con `motor_id` y `equipo_id` del motor de tramo, igual que un CERO; el nodo sale de la caja. Cuando haya lecturas, sus kWh van **por equipo** (dec. 111; `kwh_otros` descartado) | 05/12 · 09/12 | usuario |
| 83 | **Áreas** (vacías salvo Líneas): preparación de pasta, preparación de esmalte, prensado, líneas, hornos, selección y empaque (una sola; reemplaza `SEL_AUTO` y `EMPACADO`), semielaborados, y se conserva **Mantenimiento** (banco mecánico); se retira `TRANSPORTE` | 05/12 | usuario |
| 84 | Columna del origen del cambio de frecuencia: `EventosInversor.origen_frecuencia` (`origen` ya existe: captura/minado) | 05/12 | técnica |
| 85 | `CausasParo.activo` va en **V023** (donde se crea la tabla) | 05/12 | técnica |
| 86 | Medidores supuestos en la demo: 6 de línea y 1 de planta; ninguno de otras áreas | 05/12 | técnica |
| 87 | `LecturasNodo5min.v_alim_mv`: supuesto en la demo (requiere divisor en el hardware, sin decidir) | 05/12 | técnica |
| 88 | Fecha tentativa del programa: `ProduccionLotes.fin_tentativo` | 05/12 | técnica |
| 89 | «2.ª sonda pendiente» del Dashboard: no se toca (Dashboard sin cambios) | 05/12 | técnica |
| 90 | **Tensión de trabajo de los dos motores: 440 V** (60 Hz). Cemer en **Y** (placa 480 V / 2,5 A; a 440 V la corriente real sube un poco, ≈2,7 A). Techtop en **Y 440 V → 1,49 A** (fila 260/440 de la placa). Reemplaza el provisional Techtop 'D' 220 V | 05/12 | usuario |
| 91 | **F05 y F06 aprobadas** (marcas `fase-F05`, `fase-F06`) | 05/12 | usuario |
| 92 | Rol del CERO cambia (principal, auxiliar, mantenimiento): historial con vigencia | 05/12 | usuario |
| 93 | E2-01 = corriente nominal de placa con pequeño margen; semilla = placa a 440 V (Cemer ≈ 2,7 A, Techtop 1,49 A), editable por motor; valor real se lee del GA500 en S12 | 05/12 | usuario |
| 94 | Código de planta `CI-CUC` (Cúcuta) | 05/12 | usuario |
| 95 | Guardamotores: uno general por caja en el riel (10–40 A) y uno antes de cada inversor; valores editables, sin semilla fija | 05/12 | usuario |
| 96 | U1-01 = 0040 viene de la ficha web del GA500: `confirmado = 0` hasta verificarlo en S12 | 05/12 | usuario |
| 97 | Bodega de reserva y lavado: puntos del plano (Lugares), sin dirección | 05/12 | usuario |
| 98 | Alias con formato **código · área · tema** en fases, sprints y commits (p. ej. `F07: S3 · base de datos · minado de julio · …`) | 05/12 | usuario |
| 99 | Orden de sprints del charter v0.3 aceptado (S0 con S1; S10 desde S5; S9b fuera de la ruta crítica) | 05/12 | usuario |
| 100 | **Fechas del Gantt solo de referencia:** trabajo diario en dúo con Claude y agentes (domingos y festivos incluidos), según horas y tokens; calendario de 7 días, 1 día = 1 sesión (4 h). Un sprint nunca espera una fecha. Costos: hora de programador senior (120.000 COP/h, estimado), Claude Pro 20 USD/mes, Hetzner ~9 USD/mes, TRM 3.200. GitHub: hitos E0 S1–S6 ya cerrados. Herramienta: GanttProject 3.3 (instalado) | 05/12 | usuario |

## Respuestas del 07/12/2026 (lotes vencidos, cierre encadenado, órdenes SAP) · base de la V030

| N.º | Decisión | Fecha | Fuente |
|---|---|---|---|
| 101 | **Cierre de lote:** por ahora solo lo digitan el **director de producción** y el administrador; los técnicos operativos solo ven (dec. 64). A futuro el cierre será automático cuando se identifique la variable de cambio de producción: la fuente de la hora queda `DIGITADO` hoy y `DETECTADO` reservado | 07/12 | usuario |
| 102 | **Lote vencido:** al pasar el fin vigente sin cierre, el SISTEMA sella `fin_abierto_en` una sola vez; las lecturas siguen cargándose al lote abierto (su producto y formato) y la barra se muestra en **franja roja** desde el fin vigente hasta el cierre | 07/12 | usuario |
| 103 | **Nunca hay tramo sin lote:** la hora real digitada cierra el lote A (m², kWh, horas y comparativas hasta ese instante) y en ese mismo instante arranca el B (`B.inicio_real = A.fin_real`, misma línea); lo leído desde esa hora hasta ahora pasa a B. Los tramos no se mueven: el abierto de A se cierra con esa hora y se abre el de B | 07/12 | usuario |
| 104 | **Tras el cierre pregunta si sigue el lote del programa.** Sí → el siguiente toma `inicio_vigente` = cierre real y `fin_vigente` = inicio + duración estimada (cambio marcado SISTEMA). No → adelantar un lote del mes (`adelantado` = 1) o producto nuevo con ficha técnica (`origen_lote` = `FUERA_PROGRAMA`). `inicio_prog`/`fin_prog` quedan como plan original (dec. 17) | 07/12 | usuario |
| 105 | Cada cambio de fecha de un lote queda en `ProduccionLoteFechas` (inmutable): antes, después, origen SISTEMA·PERSONA·MINADO, quién, motivo e instante (el minado pasa el instante simulado; resuelve el punto 3 del NO CONFORME del bloque 2) | 07/12 | técnica |
| 106 | **Lote que pasa de mes:** sigue en el programa de su mes; por mes calendario se guardan horas, kWh, piezas, m² y costo energético hasta la fecha en `ProduccionLoteMes` (la llena el cierre de mes, antes de la purga) | 07/12 | usuario |
| 107 | **Órdenes de mantenimiento por Excel de SAP** (como el programa): `CargasOrdenesMant` BORRADOR → CONFIRMADO con huella; el lector toma solo las columnas que el modelo ya tiene (número SAP como referencia, ubicación → `Lugares`, equipo si viene, fecha propuesta → `fecha_programada`) e ignora el resto; si falta una obligatoria, la carga se detiene y la nombra | 07/12 | usuario |
| 108 | **Eléctrica/mecánica:** al cargar se indica una vez la columna del tipo de orden; el lector busca «ELECTR» / «MECAN» (sin tildes, mayúsculas) y llena `especialidad`; fila sin ninguna de las dos → no se confirma hasta que el director la clasifique. Cada técnico ve solo las pendientes de su especialidad. Sin tabla de reglas | 07/12 | usuario |
| 109 | **Última fecha de SAP:** columna `fecha_ultima_sap DATE NULL` en la orden, solo como cruce de control: si difiere más de `PREVENTIVO_TOLERANCIA_DIAS` (7) de la última orden cerrada en VERTEX para ese equipo, aviso en Bandeja. Nunca reemplaza el ciclo (la verdad son las órdenes cerradas). No es costo (dec. 73) | 07/12 | usuario · técnica |
| 110 | **Ciclo del CERO sin cambios:** al instalar el prototipo se registra el mantenimiento real de ese día (SAP lo alinea) y el ciclo arranca de esa orden; la vista del ciclo (`V025`) no se toca | 07/12 | usuario |
| 111 | **Cada equipo es independiente (energía por equipo, suma por casillas):** todo equipo de la lista tiene motor, inversor, sonda y punto en una caja (el nodo sale de la caja; la línea, de la caja; el número de tramo lo pone el usuario). La base guarda la energía **por equipo**, nunca en totales por tipo (`kwh_otros` descartado): lecturas de 5 min (ya por equipo), `ResumenMensualEquipo` (mes) y un **sello lote × equipo** (kWh y marcha) al cerrar el lote, porque la purga mensual saca las lecturas de 5 min. En Energía y costos el usuario **marca casillas** (CEROS, tramos, cualquier equipo) y la pantalla suma lo marcado para el periodo del lote o del mes (CEROS 100 + tramos 200 = 300); la selección **no se guarda** (no hay tabla «costo del producto / costo mensual»). «kWh de CEROS por m²» (dec. 48) se conserva. Estados, consultas, gráficas y mantenimiento aceptan cualquier equipo (sin filtro de CERO); las órdenes de no-CEROS no se minan | 09/12 | usuario |
| 112 | **Sin guiones de reversa mientras los datos sean minados (demo):** no se escriben ni se corren reversas de migraciones (`scripts/NN_revertir_*.sql`) ni el ciclo aplicar → revertir → aplicar; si algo sale mal, `VERTEX_PRUEBA` se recrea y se vuelve a minar. Se retoma solo al llegar a datos reales (producción). Amplía la regla del 07/12 (que aún pedía escribir la reversa) | 09/12 | usuario |
| 113 | **Tres cálculos de producción, independientes:** (1) **cada 5 min**: m² censados = piezas del contador del nodo × m² por pieza del formato, con su kWh, por línea y lote (gráfica minuto a minuto); (2) **corte de mes** a las 23:59 hora Colombia del último día: por línea, una fila por lote/producto con desde–hasta, m² censados en el mes, kWh, equipos que participaron, costo y variables; **no espera el cierre del lote** (un lote que viene del mes anterior o pasa al siguiente aparece en cada mes con lo suyo, igual que una pausa o desmontaje); (3) **cierre del lote**: solo cuando el usuario digita fecha y hora de fin y m² (primera, segunda, tercera, rotura); va de inicio real a fin real aunque dure 2–3 meses o tenga paradas, y su total = suma de sus meses. La relación kWh/m² del mes usa los m² censados del mes, nunca el mes del programa. Reemplaza el prorrateo por tiempo de la dec. 106 | 10/12 | usuario |
| 114 | **m² censados vs. digitados:** la diferencia entre lo censado por el nodo (entrada al horno) y lo clasificado (primera, segunda…) da la **rotura cruda**. Pendiente a futuro: un segundo conteo a la salida del horno para separar rotura cruda y cocida (no se hace ahora) | 10/12 | usuario |
| 115 | **Sin sellos ni bloqueos mientras sea demo:** se apagan todos los triggers de «inalterable», sellos y bloqueos de edición (interruptor de modo demo; no se borran tablas ni triggers). Se sella una sola vez, al final de noviembre, cuando todo compile y el usuario lo dé por bueno. Suspende la parte «inalterable» de la dec. 111 hasta entonces | 10/12 | usuario |
| 116 | **Prueba local y pantalla de corrección del minado:** se trabaja con una copia local de `VERTEX_PRUEBA` traída del servidor (julio y agosto ya minados; no se vuelve a minar julio). Nueva pestaña del administrador para corregir cualquier dato inyectado por el minado (fechas de lotes, m², tramos, etc.) sin bloqueos; el orquestador entrega la lista de errores (lote, fecha, motivo, cómo corregir). El bloque 6 del servidor queda sin correr | 10/12 | usuario |
| 117 | **Líneas 1 y 4 APAGADAS fijas** de julio a diciembre; L2, L3, L5 y L6 activas. **No hay rotación de líneas**: no se minan ni se proponen pares apagados que cambien cada 15 días (reemplaza la parte de rotación de las dec. 30 y 31; el Gantt no se toca) | 10/12 | usuario |
| 118 | **Seis estados del lote, como se muestran:** Programado, En proceso, Suspendido, En transición, Cerrado y Cancelado. En la base siguen los códigos PROGRAMADO, EN_PROCESO, DETENIDO (= Suspendido), TERMINADO (= Cerrado) y CANCELADO; «En transición» es calculado (`fn_vx_lote_condicion`: lote abierto que nació en un mes anterior) y se muestra sin «desde <mes>». Se quita «Trasladado» | 10/12 | usuario |
| 119 | **Los CEROS no son fijos de una línea:** cualquier CERO puede trabajar en cualquier línea (ubicación genérica, dec. 3); los asignados hoy a cada caja son solo siembra | 10/12 | usuario |
| 120 | **Minado por línea:** primero la línea 2 (jul–ago), se verifica sin errores y que todas las pestañas muestren datos; luego otra línea con el mismo esquema; después las restantes | 10/12 | usuario |
| 121 | **Lote en curso (19/12):** ▶ inicia y ■ cierra (sin pausa); todo cambio de estado pide la clave. Inicio real = primer paquete con piezas tras ▶ o tras el cierre del anterior; no se modifica. Al cerrar solo se digitan m² de primera y de segunda; **sin tercera; rotura = m² censados − primera − segunda** (reemplaza esa parte de la dec. 113). Fin tentativo recalculado cada hora con la tasa de la última hora con piezas; corre en cadena los lotes no iniciados de esa línea. m² a producir = necesidad × (1 + umbral/100), **sin stock**. En Progreso solo se editan m² y umbral | 19/12 | usuario |
| 122 | **Una sola fuente para «dónde estaba conectado un CERO»:** los movimientos registrados (`planta.MovimientosEquipo`, solape con el periodo), con una función por rango; la última lectura del inversor solo cuando falte el movimiento. Nada usa la conexión de hoy para un periodo pasado | 20/12 | usuario |
| 123 | **«Punto», no «toma»:** el inversor ocupa un punto de la caja (`posicion_en_caja`); los motores van al guardamotor y de ahí al inversor, sin enchufe. «Toma» sale de textos, mensajes y pruebas (reemplaza el término de las dec. 4, 8, 18, 27 y 32) | 20/12 | usuario |
