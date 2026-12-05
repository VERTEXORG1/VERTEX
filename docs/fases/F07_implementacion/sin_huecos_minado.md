# F07 · Sin huecos para el minado (04–05/12/2026)

Fuente que manda: decisiones del usuario del 04/12 noche (`decisiones_04dic_noche_sin_huecos.md`, puntos 1–11). Base: informe
`conciliacion_C3_F05_F06.md` §1.9 y §2, diccionario §15, migraciones V017–V028 y `boceto_C3/boceto_C3_trabajo.html`.
Regla: m², energía, producción, mantenimiento, gráficas y proyecciones → **se mina** y **tiene pantalla**. Solo quedan vacíos los datos
técnicos del producto y lo que la nota dice vacío (`CostosUnitarios`, `PreciosRepuesto`, `caudal_lh`, áreas distintas de Líneas).
Internos calculados: los llenan los procedimientos del minado, sin pantalla. **Dashboard: solo lectura, sin controles nuevos.**

Abreviaturas · ¿Se mina?: **Sí** · **Sí, sup.** = supuesto solo en la demo · **No, vacío** · **Proc.** = lo llenan los procedimientos.
Pantalla: **Existe** (boceto de trabajo) · **Falta `.plano`** · **Adm › Tablas** · **Interno** (sin pantalla). Dic = `diccionario_de_datos.md`,
Mig = `migraciones_en_papel.md`, Ch = `charter_del_proyecto.md`, Bo = boceto de trabajo.

---

## Tabla 1 · Cada FALTA (§1.9) y cada fila de §2

| N.º | Elemento | Pestaña › sector C3 | Tabla.columna F05 (mig.) | Categoría | ¿Se mina? | Pantalla o formulario | Qué falta hacer |
|---|---|---|---|---|---|---|---|
| F1a | Lugares (árbol Cúcuta › Líneas / Fuera de línea › Banco 1, Banco 2, Disponibles) | Planta › Lugares; Dashboard «Ubicación» (lectura) | `Lugares` + `padre_lugar_id`, `TIPO_LUGAR` (V024) | m² planta / mantenimiento | Sí (semilla) | Existe; edición en Adm › Tablas | Dic §10 ok. Bo: «+ Lugar» se queda en Planta |
| F1b | Ubicación MANUAL de CEROS sin toma, «Mover equipo…» | Planta › Lugares; Bandeja «Mover» | `UbicacionesActivo` (V024), `vw_EquipoLugarVigente`, `sp_vx_equipo_mover` | mantenimiento | Sí | Existe | Nada (ya en §15) |
| F2 | Edición del programa confirmado (reautenticación + bitácora) | Producción › Programa del mes | `ProgramaMensualHistorial`, `sp_vx_programa_modificar` (V026) | producción | Sí (1 edición por mes de prueba) | Existe | Mig V026 minado: agregar 1 edición/mes; Ch S3 |
| F3 | Variables de Pegar programa (lanzamiento, turnos, horas, rendimiento) | Producción › Pegar programa | `ProgramasMensuales.fecha_lanzamiento/turnos_dia/horas_turno/rendimiento_pct` (V026) | producción / proyección | Sí | Existe (`.plano` l. 1673) | Mig V026 minado: llenarlas jul–nov |
| F4 | Código de lote `L1-2612-03` | Producción › Flujo, Lotes | `ProduccionLotes.codigo` (V026) | producción | Sí | Existe | Nada |
| F5 | Espesor, esmalte g/m², absorción | Adm › Tablas › Producción (Productos) | `ProduccionProductos.espesor_mm/esmalte_g_m2/absorcion` (V026) | producto técnico | **No, vacío** | Adm › Tablas | Quitar la ficha repetida de Energía › Precios (en curso) |
| F6 | m² de tercera en lotes en curso | Producción › Flujo | `ProduccionTramoM2.m2_tercera` (V026) | m² | Sí | Existe | Mig V026 minado: tercera ≠ NULL |
| F7 | kWh de un CERO por línea, mes cerrado | Energía › Flujo de energía | `ResumenMensualEquipo.linea_id` (V027) | energía | Proc. (compilación) | Existe | Nada |
| F8 | `vw_CostoOportunidad` | Energía › Costo de oportunidad | vista (V028) | proyección / energía | Proc. (vista sobre lo minado) | Existe | Nada |
| F9 | Permisos por pestaña y roles del C3 | Adm › Roles | `PermisosPestana`, roles TECNICO/DIR_PRODUCCION/AUDITOR (V028) | interno | Sí (semilla) | Existe | Nada |
| F10 | Áreas nuevas del Registro de cambios | Adm › Registros | `AuditoriaAcciones` códigos (cada mig.) | interno | Proc. | Existe | Agregar área «Tablas» (Adm › Tablas) |
| F11a | 19 causas (10 existentes + 9 nuevas) | Bandeja; Adm › Tablas › Mantenimiento | `CausasParo` + 9 causas (V023) | mantenimiento | Sí | Existe; edición en Adm › Tablas | Bo l. 1982–1984 dice «nueva V021» → V023 |
| F11b | Resuelto de huérfanas, cortes, bajones | Bandeja › Por revisar / Resueltos | `SesionesMarcha`, `InterrupcionesEnergiaRed`, `EventosTension`.`causa_id/resuelto_por/resuelto_en` (V021/V022) | mantenimiento / red | Sí (≈70 % resueltos) | Existe | Mig V021/V022 minado: resolver ~70 % |
| F11c | Lista unificada de casos | Bandeja | `vw_Bandeja` (V023) | mantenimiento | Proc. | Existe | Nada |
| F12 | Batería del prototipo L1-C01 | Cabecera (anillo), Dashboard (lectura) | `LecturasNodo5min.bateria_pct`, `BATERIA_AVISO_PCT` (V019/V020) | red/captura | Sí (solo nodo PILOTO) | Existe | Nada |
| F13a | Puntos de acceso AP-1/AP-2 | Red y nodos › topología | `PuntosAcceso` (V017) | red/captura | Sí (semilla + bssid minado) | Existe; edición en Adm › Tablas | Nada |
| F13b | Ventanas con RSSI bajo | Red y nodos › tabla RSSI | `ResumenMensualNodo.ventanas_rssi_bajo` (V027) | red/captura | Proc. | Existe | Nada |
| F13c | Constantes −75 / −67 dBm | Red y nodos | `ParametrosHistorial` `RSSI_DEBIL_DBM/RSSI_META_DBM` (V019) | red/captura | Sí (semilla) | Adm › Tablas › Parámetros | Nada |
| F14 | Placas Cemer y Techtop | Equipos › Motores y sondas; Adm › Tablas › Eléctrico | `Motores` (V018) | mantenimiento / energía | Sí (semilla verificada) | Existe con error: el boceto (Equipos › Motores y sondas) aún muestra un texto viejo de placas | Ver Tabla 2 N18–N21 |
| F15 | Sonda DS18B20 como repuesto | Mantenimiento › Repuestos | `TiposComponente`, `Repuestos` `SONDA_DS18B20` (V025) | mantenimiento | Sí | Existe | Nada |
| F16 | Guardar calendario de líneas | Producción › Calendario | `sp_vx_calendario_lineas_guardar` (V023) | producción | Sí (rotación L3/L5, L2/L4…) | Existe | Nada |
| F17 | Programar nodo | Red y nodos › ficha del nodo | `ParametrosHistorial.ambito = NODO` (V019) | red/captura | Sí (1–2 cambios) | Existe (`.plano` l. 3106) | Mig V019 minado: un cambio de intervalo en un nodo |
| F24 | Precios en 3 calidades + IVA | Energía › Precios | `PreciosProducto` (V028), `IVA_PCT` | energía / proyección | Sí (semilla `es_estimado = 1`; TERCERA pendiente de regla) | Existe (`.plano` l. 1679) | Nada |
| F25 | Prioridad de la revisión | Bandeja «Crear revisión» | `IntervencionesMantenimiento.prioridad` (V025) | mantenimiento | Sí | Existe | Mig V025 minado: ~20 % ALTA |
| F26 | «Llega al banco» | Mantenimiento › Órdenes (recorrido) | `IntervencionesMantenimiento.llegada_lugar_en` (V025) | mantenimiento | Sí | Existe | Mig V025 minado |
| F30 | «Confirmar revisión» sin orden | Equipos (banner) | `sp_vx_revision_confirmar` (V025) | mantenimiento | Sí (1–2 casos) | Existe | Nada |
| F31 | Ciclo SAP / horas / I-II-III | Mantenimiento › Ciclo; Dashboard aros (lectura) | `vw_CicloEquipo` (V025) | mantenimiento / proyección | Proc. | Existe | Nada |
| §2-1 | Columnas extra de otras marcas | — | `LecturasInversorExtra` (V020) | interno | No, vacío (el GA500 no la usa) | Interno | Nada |
| §2-2 | Registro sin columna estándar | Adm › Modelos (mapa) | `MapaRegistrosInversor.columna_lectura` (V018) | interno | Sí (semilla GA500) | Existe | Nada |
| §2-3 | Diagnóstico del nodo: canal, memoria, temperatura, latencia | Red y nodos › ficha del nodo | `LecturasNodo5min.canal/heap_libre_kb/t_nodo_c/latencia_ms` (V020) | red/captura | Sí | **Falta `.plano`** (bloque «Diagnóstico» en la ficha del nodo) | Bo; Ch S4 |
| §2-4 | Tensión de la fuente 110→5 V | Red y nodos › ficha del nodo | `LecturasNodo5min.v_alim_mv` (V020) | red/captura | Sí, sup. (hardware N: divisor) | Falta `.plano` (mismo bloque) | Dic: marcar «supuesto demo hasta el divisor» |
| §2-5 | Motivo del cambio de frecuencia | Bandeja › caso «cambio de frecuencia» | `EventosInversor.motivo_valor_id` (V021) | producción | Sí | **Falta `.plano`** (caso nuevo en Bandeja) | Ver Tabla 2 N1–N4 |
| §2-6 | Desenlace A/B/C de sospecha de defecto | Bandeja › Anotar causa (SOSPECHA_DEFECTO) | `Paros.desenlace_defecto` (V023) | mantenimiento | Sí | **Falta `.plano`** (selector A/B/C al anotar) | Mig V023 minado; Ch S8 |
| §2-7 | Puntaje de la firma | — | `Paros.puntaje_firma` (V023) | interno | Proc. | Interno | Nada |
| §2-8 | Causa sugerida | Bandeja | `Paros.causa_sugerida_id` (V023) | mantenimiento | Proc. | Existe | Nada |
| §2-9 | CERO con postdata (filtro + sensor de volumen, PLC que ajusta la frecuencia) | Equipos › Componentes; Adm › Tablas › Mecánico | `Equipos.tiene_postdata`, componente `POSTDATA` (V018) | mantenimiento / producción | Sí (subconjunto de CEROS) | **Falta `.plano`** (pieza «Postdata» en el despiece + marca en ficha) | Mig V018 minado: p. ej. los 24 dobles con postdata |
| §2-10 | Balizas BLE | Equipos › Toma, rol y lugar; Adm › Tablas › Mecánico | `Balizas` (V024) | mantenimiento / ubicación | Sí, sup. | **Falta `.plano`** + Adm › Tablas | Tabla 2 N6–N10 |
| §2-11 | Baliza pegada a cada CERO | Adm › Tablas › Mecánico | `AsignacionBalizaEquipo` (V024) | mantenimiento | Sí, sup. | Adm › Tablas | Tabla 2 N6 |
| §2-12 | Postura (acostado = mantenimiento) | Equipos › vida 30 d; Mantenimiento › recorrido | `EventosPostura` (V024) | mantenimiento | Sí, sup. | **Falta `.plano`** (franja «Postura» en vida 30 d) | Tabla 2 N7 |
| §2-13 | Coordenadas del plano | Planta › Lugares | `Lugares.x_m/y_m/ancho_m/alto_m` (V024) | m² planta | Sí, sup. (medidas del dibujo del boceto) | Existe; Adm › Tablas | Dic §14.10: «NULL hasta el plano» → supuesto demo |
| §2-14 | Tramos de correa | Adm › Tablas › Planta | `TramosLinea` (V017) | producción / mantenimiento | Sí (20 por línea) | Adm › Tablas; **falta `.plano`** en Gráficas (ámbito «Tramo») | Tabla 2 N11–N14 |
| §2-15 | Motores de tramo | Adm › Tablas › Mecánico | `Equipos` tipo `MOTOR_TRAMO_CORREA` (V018) | mantenimiento / energía | Sí | Adm › Tablas; Gráficas `.plano` | Tabla 2 N12 |
| §2-16 | Función de tracción | Adm › Tablas › Eléctrico | `FuncionesMotor.TRACCION_CORREA` (V018) | mantenimiento | Sí (semilla) | Adm › Tablas | Nada |
| §2-17 | Medidores de energía | Energía › **Medidores** (subpestaña nueva) | `MedidoresEnergia` (V028) | energía | Sí, sup. | **Falta `.plano`** + Adm › Tablas › Energía | Tabla 2 N16 |
| §2-18 | Lecturas de contadores y cobertura | Energía › Medidores | `LecturasMedidorEnergia` (V028) | energía | Sí, sup. | **Falta `.plano`** | Tabla 2 N17 |
| §2-19 | Hora de técnico / hora de línea parada | Adm › Tablas › Energía | `CostosUnitarios` (V028) | energía / costos | **No, vacío** (decisión 2) | Adm › Tablas | Dic §12: quitar el rango 15.000–18.000 como semilla; Mig V028 |
| §2-20 | Precio de repuestos | Adm › Tablas › Energía | `PreciosRepuesto` (V028) | costos | **No, vacío** (decisión 2) | Adm › Tablas | Nada (ya vacío) |
| §2-21 | Costo por m², mano de obra y repuestos (informe S9a) | Energía › Costo de oportunidad | vistas sobre `ResumenMensual*` + precios (V028) | proyección / energía | Proc. (mano de obra y repuestos salen «sin precio») | **Falta `.plano`** (bloque «Informe mensual de costos») | Ch S9a |
| §2-22 | m² para stock | Producción › Programa del mes | `ProduccionLotes.m2_stock` (V026) | m² / producción | Sí | **Falta columna** (hoy solo en Lotes › «Datos opcionales», l. 1665) | Tabla 2 N23 |
| §2-23 | Umbral % | Producción › Programa del mes | `ProduccionLotes.umbral_pct` (V026) | producción | Sí | Falta columna | Tabla 2 N23 |
| §2-24 | m² esperados | Producción › Programa del mes | `ProduccionLotes.m2_esperados` (calculada, V026) | m² / proyección | Proc. (columna calculada) | Falta columna | Tabla 2 N23 |
| §2-25 | Duración estimada | Producción › Programa del mes | `ProduccionLotes.duracion_estimada_h` (V026) | proyección | Proc. | Falta columna | Tabla 2 N23 |
| §2-26 | Fecha tentativa de fin | Producción › Programa del mes | **no existe**: `ProduccionLotes.fin_tentativo` (V026) | proyección | Proc. | Falta columna | Dic §11 y Mig V026: agregar |
| §2-27 | Cierre de lote (censado/digitado, versión) | Producción › Lotes y cierre | `ProduccionLoteCierre` (V026) | m² | Sí | Existe (`.plano` l. 1652) | Nada |
| §2-28 | Fallas, alarmas, bus DC por toma del mes | — | `ResumenMensualToma` (V027) | interno | Proc. (compilación) | Interno | Nada |
| §2-29 | Parámetros con vigencia por ámbito | Adm › Tablas › Parámetros | `ParametrosHistorial` (V019) | interno / proyección | Sí (semilla + cambio a mitad de nov.) | Existe en «Configuración» → pasa a Adm › Tablas | Bo |
| §2-30 | Umbrales del inversor | Adm › Tablas › Eléctrico | `UmbralesInversor` (V019) | mantenimiento | Sí | Existe en «Configuración» → Adm › Tablas | Bo |
| §2-31 | Catálogos cortos | Adm › Tablas › Parámetros | `CatalogosValores` (V017) | interno | Sí (semilla) | Existe en «Configuración» → Adm › Tablas | Bo |
| §2-32 | Tipos de equipo y perfiles | Adm › Tablas › Parámetros | `TiposEquipo`, `PerfilesEquipo` (V002, alteradas V018) | interno | Sí (semilla) | Existe en «Configuración» → Adm › Tablas | Bo |
| §2-33 | Planta (una: Cúcuta) | Adm › Tablas › Planta | `Plantas` (V017) | interno | Sí (semilla) | Existe → Adm › Tablas | Nada |
| §2-34 | Áreas con totalizador | Adm › Tablas › Planta | `Areas` (V017) | interno / futuro | **No, vacío** (solo LINEAS con datos; decisión 8) | Adm › Tablas | Tabla 2 N15 |
| §2-35 | Totales de sesión, `fin_motivo`, `rol_cero` | Bandeja (solo huérfana) | `SesionesMarcha` (V021) | interno | Proc. | Interno (huérfana: Existe) | Nada |
| §2-36 | Foto de parámetros del cierre | — | `CompilacionesMensuales.parametros_json/parametros_hash` (V027) | interno | Proc. | Interno | Nada |
| §2-37 | Ejecuciones de mantenimiento de la base | — | `EjecucionesMantenimiento` (V016) | interno | Proc. | Interno | Nada |
| §2-38 | Gráfica comprimida del mes | Adm › Cierres mensuales (ver el mes) | `GraficasMensuales.svg_comprimido` (V027) | gráficas | Proc. (compilación) | **Falta `.plano`** («Ver gráfica del mes» en la fila del cierre); DUDA-1/2 siguen | Bo; Ch S10 |
| §2-39 | Resumen por hora | — | `ResumenMedicionHora` (V016) | interno | Proc. (paso intermedio; la purga lo borra) | Interno | Nada |

**Filas: 66** (27 de §1.9, con FALTA-1, 11 y 13 desglosadas; 39 de §2 desglosadas por tabla o columna).

---

## Tabla 2 · Elementos nuevos de las decisiones del 04/12

| N.º | Elemento | Pestaña › sector C3 | Tabla.columna propuesta (mig.) | Categoría | ¿Se mina? | Pantalla o formulario | Qué falta hacer |
|---|---|---|---|---|---|---|---|
| N1 | Origen del cambio de frecuencia (`TECLADO_INVERSOR`/`PLC_POSTDATA`/`DESCONOCIDO`) | Bandeja › caso «cambio de frecuencia» (solo lectura) | `EventosInversor.origen_frecuencia VARCHAR(16) NOT NULL DEF 'DESCONOCIDO'` (V021). **No se llama `origen`**: esa columna ya existe (1 CAPTURA / 2 MINADO) | producción | Sí (siempre DESCONOCIDO) | Falta `.plano` | Dic §7 y §14.7 («hecho por el operario o por el PLC del postdata»); Mig V021 |
| N2 | Motivo (VISCOSIDAD, GRAMAJE, OTRO…) corregible | Bandeja › «cambio de frecuencia» | `EventosInversor.motivo_valor_id` (existe, V021; catálogo `MOTIVO_OPERARIO`) | producción | Sí | Falta `.plano` (selector de motivo) | Mig V021 minado: motivo en ~60 % de los cambios |
| N3 | Caudal del flujómetro (L/h) | Bandeja › «cambio de frecuencia» (muestra «—») | `EventosInversor.caudal_lh DECIMAL(7,2) NULL` (V021) | futuro | **No, vacío** (dato de posible adquisición) | Falta `.plano` (campo en gris) | Dic §7; Mig V021 |
| N4 | Leer el origen de la referencia en el GA500 (botones vs PLC) | — | sin esquema (si existe registro, va al mapa del GA500) | futuro | — | — | Ch: tarea nueva en el estudio del GA500 (S12) |
| N5 | Causa de paro «apagada» sin borrar | Adm › Tablas › Mantenimiento | `CausasParo.activo BIT NOT NULL DEF 1` (Mig ya la tiene en V023, l. 499) | mantenimiento | Sí (todas 1) | Existe (Bo l. 1982 columna «Activa») | Dic §9: agregar la fila. **V023, no V021** (la tabla nace en V023) |
| N6 | Baliza por CERO junto a la sonda (pila, acelerómetro) | Equipos › Toma, rol y lugar; Adm › Tablas | `Balizas` + `pila_pct TINYINT NULL`, `ultima_lectura_en DATETIME2(0) NULL`; `AsignacionBalizaEquipo` (V024) | mantenimiento | Sí, sup. (70 balizas) | Falta `.plano` («Baliza: MAC, pila %, última vez vista») + Adm › Tablas | Dic §10; Mig V024 |
| N7 | Postura: acostado y sin conexión = mantenimiento | Equipos › vida 30 d; Mantenimiento › recorrido | `EventosPostura` (V024); regla en `sp_vx_estados_recalcular` / ciclo | mantenimiento | Sí, sup. (1 acostado por orden de mantenimiento) | Falta `.plano` | Mig V024 minado; Dic §10 |
| N8 | Receptor de banco | Red y nodos (topología); Planta › Lugares (Banco 1) | `Nodos.tipo` + `'RECEPTOR_BANCO'` (CHECK de V017, l. 74) y `Nodos.lugar_id INT NULL` → `Lugares` (V024) | red/captura | Sí, sup. (1 en Banco 1) | Falta `.plano` (nodo en el banco) | Dic §2 y §10; Mig V017/V024 |
| N9 | Baliza fija de referencia en el banco mecánico | Planta › Lugares | `Balizas.es_referencia BIT DEF 0`, `Balizas.lugar_id INT NULL` (V024; fija ⇒ sin `AsignacionBalizaEquipo`) | red/captura | Sí, sup. (1) | Falta `.plano` (mismo bloque) + Adm › Tablas | Dic §10; Mig V024 |
| N10 | Ubicación por baliza | Planta › Lugares; Dashboard (lectura) | `UbicacionesActivo.fuente = BALIZA` (V024) | mantenimiento | Sí, sup. (CEROS en banco) | Existe (leyenda «baliza», Bo l. 1254) | Mig V024 minado |
| N11 | Tramos: 20 por línea (real ≈ 35) | Adm › Tablas › Planta | `TramosLinea` 120 filas + `velocidad_nominal_m_min DECIMAL(6,2) NULL`, `m_min_por_hz DECIMAL(8,4) NULL` (V017) | producción / mantenimiento | Sí | Adm › Tablas; Dashboard **no** (futuro) | Dic §2 «vacía» → minada; Mig V017 l. 94/118 |
| N12 | Motor + inversor por tramo | Adm › Tablas › Mecánico/Eléctrico | `Equipos` (`MOTOR_TRAMO_CORREA`, `tramo_id`), `Motores` (TRACCION_CORREA), `Inversores`, `Tomas`/`CajasInversores.tramo_id`, `TomaInversorHistorial` permanente (V017/V018) | mantenimiento / energía | Sí | Adm › Tablas | Mig V018: «tipo de tramo sin minar» → minado; decidir cajas/nodos de tramo |
| N13 | Sonda por tramo | Adm › Tablas › Eléctrico | `Sondas` + `AsignacionSondaCero.funcion_motor_id = TRACCION_CORREA` (V018) | mantenimiento | Sí | Adm › Tablas | Dic §4 (la tabla sirve para cualquier equipo) |
| N14 | Lecturas del inversor y velocidad por tramo (desgaste de correas) | Gráficas (ámbito «Tramo», solo admin) | `LecturasInversor5min` de las tomas de tramo (hoy **sin lecturas**: los inversores de tramo no tienen toma, ligados al motor por `Inversores.motor_id`); **velocidad fija del tramo** (`velocidad_nominal_m_min`; decisión 82): `frec_prom_chz` × `m_min_por_hz` solo cuando exista captura de tramos (V020) | gráficas / mantenimiento | Sí | Falta `.plano` en Gráficas | Volumen: +120 tomas ≈ +0,3 GB móvil (recalcular frente a 10 GB) |
| N15 | Áreas de planta vacías | Adm › Tablas › Planta | `Areas`: PASTA, ESMALTE, PRENSAS (prensado), LINEAS, HORNOS, `SELECCION_EMPAQUE` (selección y empaque, una sola), `SEMIELABORADOS` (nueva), `MANTENIMIENTO` (banco mecánico) y `Areas.activo` (semilla V017, decisión 83) | futuro | **No, vacío** (solo LINEAS tiene equipos) | Adm › Tablas | Dic §1 y §2; Mig V017 semilla |
| N16 | Medidores supuestos | Energía › Medidores (subpestaña nueva) | `MedidoresEnergia`: 6 de LINEA + 1 de PLANTA (sin medidores de otras áreas) (V028) | energía | Sí, sup. | Falta `.plano` + Adm › Tablas | Mig V028 l. 969 («totalizadores» → solo líneas y planta) |
| N17 | Lecturas de contadores supuestas | Energía › Medidores | `LecturasMedidorEnergia` jul–nov, `fuente = MINADO` (V028) | energía | Sí, sup. | Falta `.plano` (tabla mensual + cobertura) | Ch S9b deja de estar «sin pantalla» |
| N18 | Placa Cemer IE1-MSE90S-4 (vertical, BOMBA, T1; SIMPLE y DOBLE) | Equipos › Motores y sondas; Adm › Tablas | `Motores`: marca, modelo, potencia_kw 1,32, corriente_nominal_a / _alt_a 4,3 / 2,5, voltaje 275/480, conexion, frecuencia 60, rpm 1680, cos φ 0,79, ef. 81,5, FS —, `regimen_alterno_json` (50 Hz: 1,1 kW, 230/400 V, 4,6/2,7 A, 1400, ef. 75), `placa_verificada = 1` (V018) | mantenimiento / energía | Sí (semilla; todo motor BOMBA = Cemer) | Existe con error (Bo l. 1350, 1970) | Dic §4 l. 269–274; Mig V018 l. 242–257 |
| N19 | Placa Techtop T713-4 (horizontal + reductor, IM B5, AGITADOR, T2; solo DOBLE) | ídem | `Motores`: 0,55 kW, **440 V en Y, 1,49 A** (decisión 90; alterno Δ 220 V = 2,71 A), 1715 rpm, cos φ 0,66, ef. 81,1, FS 1,0, `tiene_reductor = 1`; `regimen_alterno_json` (230/400 → 2,58/1,49; 260/440 → 2,58/1,49) (V018) | mantenimiento / energía | Sí (todo motor AGITADOR = Techtop) | ídem | ídem |
| N20 | Resto de la placa | Equipos › Motores y sondas | `Motores` + `rpm_nominal SMALLINT`, `clase_eficiencia VARCHAR(4)` (IE1/IE3), `montaje VARCHAR(12)` (VERTICAL/IM_B5), `ip VARCHAR(4)`, `clase_aislamiento CHAR(1)`, `servicio VARCHAR(8)` (S3-75 %/S1), `rodamiento_de`/`rodamiento_nde VARCHAR(20)`, `peso_kg DECIMAL(5,1)`, `fabricado VARCHAR(7)` (V018) | mantenimiento | Sí | Falta en la placa del Bo (l. 1970) | Dic §4; Mig V018 |
| N21 | Rodamientos como repuestos | Mantenimiento › Repuestos | `Repuestos` RODAMIENTO_6205_2RS_C3 (bomba) y RODAMIENTO_6202_2RZ_C3 (agitador) (V025) | mantenimiento | Sí | Existe | Dic §14.5; Mig V025 semilla |
| N22 | Fotos de placa en el repositorio | — | `docs/fases/F07_implementacion/placas_motores/placa_01..04.jpeg` (03 y 04 no son placas) | — | — | — | F05 `ESTADO.md` l. 113: cambiar la ruta de las fotos |
| N23 | Columnas del Programa del mes | Producción › Programa del mes | `ProduccionLotes.m2_stock`, `umbral_pct`, `m2_esperados`, `duracion_estimada_h`, `fin_tentativo DATETIME2(0)` (nuevo, = inicio + duración) (V026) | producción / proyección | Sí / Proc. | **Falta**: 5 columnas en la tabla del programa | Dic §11; Mig V026; Ch S7 l. 402–403 |
| N24 | Administración › Tablas | Administración (reemplaza «Configuración» de 12 secciones) | sin esquema; procedimientos `sp_vx_*_guardar` existentes + auditoría área «Tablas» | interno | — | **Falta `.plano`** | Ch S6; Bo l. 1934 y 2109 |
| N25 | Prueba de alcance baliza↔banco 8–10 m | — | sin esquema | futuro | — | — | Ch S13: tarea nueva |
| N26 | Dashboard solo lectura | Dashboard | sin esquema | — | — | No se agrega nada | Ch S10: dejarlo escrito |

**Filas: 26.**

---

## Tabla 3 · Administración › Tablas por sector

Edición: **V** ver · **A** agregar · **E** editar · **H** historial inmutable (solo agregar; cierra la fila vigente). Vacía permitida = la
tabla puede quedar sin filas sin romper nada.

| Sector | Tabla | Qué guarda | Edición | ¿Vacía permitida? |
|---|---|---|---|---|
| Eléctrico | `Motores` | Placa de cada motor (bomba, agitador, tracción) | V/A/E | No |
| Eléctrico | `FuncionesMotor` | BOMBA, AGITADOR, TRACCION_CORREA… | V/A/E | No |
| Eléctrico | `ModelosInversor` | Marca y modelo (GA500, «Por confirmar») | V/A/E | No |
| Eléctrico | `MapaRegistrosInversor` | Registro Modbus por modelo y variable | H | No |
| Eléctrico | `CodigosFallaInversor` | Fallas y alarmas por modelo | V/A/E | No |
| Eléctrico | `Inversores` | Cada inversor (serie, dirección Modbus; `motor_id` = inversor de tramo sin toma) | V/A/E | No |
| Eléctrico | `UmbralesInversor` | Aviso, paro, histéresis por modelo o inversor | H | No |
| Eléctrico | `Sondas` | Sondas DS18B20 | V/A/E | No |
| Eléctrico | `TomaInversorHistorial` | Qué inversor y motor hay en cada toma | H | No |
| Eléctrico | `AsignacionSondaCero` | Sonda de cada motor | H | No |
| Eléctrico | `EquipoMotorHistorial` | Motor de cada equipo por función | H | No |
| Mecánico y mantenimiento | `Equipos` | CEROS y motores de tramo (perfil, postdata, revisar antes de usar) | V/A/E | No |
| Mecánico y mantenimiento | `TiposComponente` | Partes (impeller, reductor, sonda…) | V/A/E | No |
| Mecánico y mantenimiento | `Componentes` | Piezas serializadas | V/A/E | Sí |
| Mecánico y mantenimiento | `EquipoComponenteHistorial` | Qué pieza tuvo cada equipo | H | Sí |
| Mecánico y mantenimiento | `EquipoRolHistorial` | Principal / auxiliar / reserva | H | No |
| Mecánico y mantenimiento | `IntervencionesMantenimiento` | Órdenes (cerrada = solo ver) | V/A/E | Sí |
| Mecánico y mantenimiento | `Personal` | Técnicos por código | V/A/E | Sí |
| Mecánico y mantenimiento | `Repuestos` | Catálogo de repuestos | V/A/E | No |
| Mecánico y mantenimiento | `PlanesMantenimiento` | SAP 90 d / 2.160 h | H | No |
| Mecánico y mantenimiento | `CausasParo` | 19 causas (10 + 9 nuevas), `activo` | V/A/E | No |
| Mecánico y mantenimiento | `Balizas` | Balizas BLE (móviles y fija de banco) | V/A/E | Sí |
| Mecánico y mantenimiento | `AsignacionBalizaEquipo` | Baliza de cada CERO | H | Sí |
| Producción | `ProduccionProductos` | Productos (datos técnicos NULL) | V/A/E | No |
| Producción | `ProduccionFormatos` | Formatos y área por pieza | V/A/E | No |
| Producción | `CapacidadLineaFormato` | Piezas/min por línea y formato | H | No |
| Producción | `ProgramasMensuales` | Programa del mes (confirmado: solo con reautenticación) | V/A (E vía `sp_vx_programa_modificar`) | Sí |
| Producción | `ProduccionLotes` | Lotes (sin cierre) | V/A/E | Sí |
| Producción | `ProduccionLoteCierre` | Cierre del lote por versiones | H | Sí |
| Producción | `CalendarioLineas` | Líneas activas / apagadas por periodo | H | No |
| Energía | `MedidoresEnergia` | Contadores de línea y planta | V/A/E | Sí |
| Energía | `LecturasMedidorEnergia` | kWh del contador por periodo | H | Sí |
| Energía | `TarifasEnergia` | COP/kWh con vigencia | H | No |
| Energía | `CostosUnitarios` | Hora técnico, hora línea parada | H | **Sí (vacía)** |
| Energía | `PreciosProducto` | COP/m² por producto × formato × calidad | H | Sí |
| Energía | `PreciosRepuesto` | COP por repuesto | H | **Sí (vacía)** |
| Planta y ubicaciones | `Plantas` | Cúcuta | V/A/E | No |
| Planta y ubicaciones | `Areas` | 8 áreas (solo LINEAS con datos) | V/A/E | No |
| Planta y ubicaciones | `Lineas` | L1–L6, lado | V/A/E | No |
| Planta y ubicaciones | `TramosLinea` | Tramos de correa | V/A/E | Sí |
| Planta y ubicaciones | `CajasInversores` | Cajas | V/A/E | No |
| Planta y ubicaciones | `Tomas` | Tomas por caja | V/A/E | No |
| Planta y ubicaciones | `Lugares` | Árbol de lugares y plano | V/A/E | No |
| Planta y ubicaciones | `UbicacionesActivo` | Dónde estuvo cada activo | H | Sí |
| Red y nodos | `Nodos` | ESP32 (CAJA, PILOTO, RECEPTOR_BANCO) | V/A/E | No |
| Red y nodos | `Dispositivos` | Identidad y clave del ESP32 (clave nunca visible) | V/A/E | No |
| Red y nodos | `AsignacionNodoCaja` | Nodo de cada caja | H | No |
| Red y nodos | `PuntosAcceso` | AP-1, AP-2 | V/A/E | Sí |
| Usuarios y roles | `Usuarios` | Usuarios de la consola | V/A/E | No |
| Usuarios y roles | `Roles` | 7 roles | V/A/E | No |
| Usuarios y roles | `Permisos` | Permisos (VER_COSTOS…) | V | No |
| Parámetros y catálogos | `CatalogosValores` | Listas cortas | V/A/E | No |
| Parámetros y catálogos | `TiposEquipo` | CERO, MOTOR_TRAMO_CORREA | V/A/E | No |
| Parámetros y catálogos | `PerfilesEquipo` | CERO_SIMPLE, CERO_DOBLE, MOTOR_TRAMO | V/A/E | No |
| Parámetros y catálogos | `Variables` | Catálogo de variables | V/A/E | No |
| Parámetros y catálogos | `ParametrosHistorial` | Parámetros por ámbito con vigencia | H | No |
| Parámetros y catálogos | `ConfiguracionSistema` | Valor vigente (espejo) | V | No |
| Parámetros y catálogos | `ConfiguracionVariables` | Valor vigente por variable (espejo) | V | No |
| Parámetros y catálogos | `ConfiguracionCalculo` | Valor vigente del cálculo (espejo) | V | No |
| Parámetros y catálogos | `GraficasGuardadas` | Vistas guardadas de Gráficas (se crean allí) | V | Sí |

Excluidas: muchos-a-muchos (`RolPermisos`, `UsuarioRoles`, `UsuarioAreas`, `PerfilesEquipoFuncion`, `IntervencionPersonal`,
`IntervencionRepuestos`, `PermisosPestana` → matriz de Adm › Roles) y las que llena el sistema (lecturas, `Mediciones*`, paquetes,
estados, sesiones, eventos, interrupciones, paros, cambios de estado, resúmenes, compilaciones, archivos y copias, auditoría,
`AutorizacionesOperacion`, consecutivos, congeladas `*_V012`/`_V013`/`IntervalosFuncionamiento`).

**Totales:** tablas del modelo tras V028 = **114 físicas** (62 de V001–V016 + 52 nuevas; Mig dice 53 porque cuenta `TiposEquipo`,
que ya existe desde V002), **110 vivas** (sin las 4 congeladas). **Editables en Administración › Tablas: 60** (11 Eléctrico, 12 Mecánico y
mantenimiento, 7 Producción, 6 Energía, 8 Planta, 4 Red, 3 Usuarios, 9 Parámetros). Tabla 2 no agrega tablas: todo cabe en columnas de V017–V028.

---

## Instrucciones por archivo

### (a) `diccionario_de_datos.md`
1. l. 69 (Qué se mina): pasar a «se mina»: tramos (20/línea) y sus motores, balizas y postura (supuesto), receptor y baliza fija, medidores (supuesto), coordenadas del plano (supuesto). Vacíos solo: `LecturasInversorExtra`, `CostosUnitarios`, `PreciosRepuesto`, `caudal_lh`, datos técnicos del producto, áreas ≠ LINEAS. Quitar «Columnas de placa… NULL hasta las fotos».
2. §1 l. 89–93 y §2 l. 149: tramos minados (20 por línea en la demo, ≈ 35 real); áreas con la lista N15.
3. §2 l. 159: `TramosLinea` + `velocidad_nominal_m_min`, `m_min_por_hz`. l. 181: `Nodos.tipo` + `RECEPTOR_BANCO`.
4. §4 l. 269–274: quitar los textos viejos de «esperando las fotos»; `placa_verificada` «1 = placa leída de la foto»; agregar columnas N20; valores N18/N19.
5. §5 l. 312 y l. 330: «nominal sin valor hasta leer la placa» / «bloqueada hasta la placa» → «sale de la placa (Cemer/Techtop)».
6. §7 l. 469: `motivo_valor_id` editable en Bandeja; agregar filas `origen_frecuencia` y `caudal_lh` (N1, N3). §14.7: CAMBIO_FRECUENCIA = operario **o PLC del postdata**.
7. §9 l. 504–507: fila `CausasParo.activo`.
8. §10 l. 549–551: `Balizas` + `pila_pct`, `ultima_lectura_en`, `es_referencia`, `lugar_id`; `Nodos.lugar_id`; regla acostado + sin conexión = mantenimiento; «Hw N, supuesto en la demo».
9. §11 l. 593: fila `ProduccionLotes.fin_tentativo`. §12 l. 627: `CostosUnitarios` HORA_TECNICO sin semilla (vacía). §12 l. 611: medidores LINEA ×6 + PLANTA.
10. §14.3 l. 720 «Minado: No» → Sí; §14.5 l. 761–766: rodamientos N21, «sin minar» → minado. §14.10 l. 806: coordenadas supuestas del boceto.
11. §15 l. 850: completar la fila V018 con N18–N20; agregar filas V017 (tramos, nodos), V021 (N1, N3), V023 (activo), V024 (N6–N9), V026 (`fin_tentativo`).

### (b) `migraciones_en_papel.md`
1. V017 l. 74: CHECK `tipo IN ('CAJA','PILOTO','RECEPTOR_BANCO')`; l. 84–87: columnas de velocidad; l. 91–94 semilla `SEMIELABORADOS` y áreas vacías; **Minado l. 118**: «llena catálogo y 120 tramos».
2. V018 l. 124: quitar «placa nula hasta las fotos»; l. 233–245: columnas N20, semilla completa de las dos placas en todos los motores de su función; quitar «Los motores demás siguen con placa NULL»; l. 127: `TiposEquipo` existe desde V002 (GUID): ALTER, no CREATE. **Minado l. 255–257**: quitar «Placas NULL»; agregar postdata, 120 motores de tramo con inversor, toma permanente y sonda.
3. V019 **minado l. 323**: + 1 cambio por «Programar nodo».
4. V020 **minado l. 381**: + tomas de tramo; `v_alim_mv` supuesto.
5. V021 l. 405: `origen_frecuencia`, `caudal_lh`; **minado l. 425**: motivo en ~60 % de los cambios, origen DESCONOCIDO, caudal NULL; ~70 % de huérfanas resueltas.
6. V022 **minado l. 487**: ~70 % resueltas con causa.
7. V023 l. 499: `activo` se queda aquí (no V021). **Minado l. 583**: + desenlace A/B/C en SOSPECHA_DEFECTO, 1–2 descartados con nota.
8. V024 l. 610–618: columnas N6/N9, `Nodos.lugar_id`. **Minado l. 638 y resumen l. 1002**: balizas (70 + 1 fija), asignaciones, postura (acostado en cada orden), receptor de banco, ubicación BALIZA — todo supuesto.
9. V025 **minado l. 707**: prioridad, `llegada_lugar_en`, 1–2 «Confirmar revisión»; semilla de rodamientos.
10. V026: `fin_tentativo`; **minado l. 779**: 5 variables del programa, 1 edición reautenticada por mes, tercera.
11. V027 **minado l. 880**: sin cambio (gráfica comprimida por línea).
12. V028 **minado l. 969**: medidores 6 de línea + 1 de planta (no otras áreas); `CostosUnitarios` y `PreciosRepuesto` vacíos; precios = semilla.
13. Resumen l. 995–1008: «tramos vacíos», «placas NULL», «balizas y postura vacías» fuera; total 52 tablas nuevas (TiposEquipo).
14. Volumen (l. 1018+): sumar 120 tomas de tramo.

### (c) `charter_del_proyecto.md` y `ESTADO.md` de F05/F06
1. S3 l. 332–335 (y S5): agregar al minado lo de (b); **quitar «No se minan baliza, postura, motores de tramo»** (queda solo vibración).
2. S4 l. 355–358: diagnóstico del nodo (§2-3/§2-4) y receptor de banco en la topología.
3. S6 l. 378–391: **Administración › Tablas** (60 tablas por sector) reemplaza las «subpestañas de configuración»; auditoría área «Tablas».
4. S7 l. 402–403: las 5 columnas del Programa del mes son obligatorias (ya no «solo si se agregan al boceto»).
5. S8 l. 414–418: desenlace A/B/C, caso «cambio de frecuencia» con motivo, postura en Equipos.
6. S9a l. 428–430: informe mensual de costos con «sin precio» en mano de obra y repuestos (tablas vacías). S9b l. 437–443: subpestaña Energía › Medidores con datos supuestos; la factura real reemplaza.
7. S12 l. 477: tarea «estudio GA500: ¿informa la fuente de la referencia (teclado vs PLC)?».
8. S13 l. 489–491: `UbicacionesEquipo` → `UbicacionesActivo`; receptor de banco + baliza fija; **prueba de alcance 8–10 m**; tablas ya minadas como supuesto.
9. S15 l. 510–515: tramos ya minados y editables; queda futuro solo mostrarlos en el Dashboard.
10. l. 210: «Fotos de placa (pendientes)» → «placas leídas 04/12 (`placas_motores/`)». l. 295: quitar «Las fotos de placa no bloquean». l. 550 R9: cerrar el riesgo.
11. F05 `ESTADO.md` l. 111–113: ruta de fotos → `docs/fases/F07_implementacion/placas_motores/`; datos completos N18–N20. l. 202: «Fotos de placa: no bloquean» → cerrado.
12. F06 `ESTADO.md` l. 40–41: ya dice cerrado; agregar «fotos en `placas_motores/`».

### (d) `boceto_C3_trabajo.html` (todo nuevo en `.plano`; **Dashboard sin cambios**)
1. Administración: `it` l. 2109 `['config','Configuración']` → `['tablas','Tablas']`; `CFG_SEC` l. 1934 → 8 sectores de la Tabla 3 con las 60 tablas (reusar `cfgPl`/`cfgT`).
2. Energía: `SUBS.energia` l. 2122 + `['medidores','Medidores']` (tabla de contadores, lecturas mensuales, cobertura).
3. Producción › Programa del mes: 5 columnas N23.
4. Bandeja: caso «cambio de frecuencia» (motivo editable, origen y caudal solo lectura); selector A/B/C en SOSPECHA_DEFECTO.
5. Equipos: «Baliza y postura» en Toma, rol y lugar; franja de postura en vida 30 d; pieza «Postdata».
6. Red y nodos: receptor de banco en la topología; bloque «Diagnóstico» en la ficha del nodo.
7. Planta › Lugares: receptor y baliza fija en Banco 1.
8. Gráficas: ámbito «Tramo» (velocidad fija `velocidad_nominal_m_min`, corriente y temperatura quedan vacías hasta que haya captura de tramos).
9. Energía › Costo de oportunidad: bloque «Informe mensual de costos». Administración › Cierres: «Ver gráfica del mes».
10. Correcciones: el texto viejo de placas en Equipos › Motores y sondas → datos de placa; voltaje fijo `'220 / 380'` → trabajo 440 V en los dos motores (Cemer placa 480 V, Techtop 260/440 V); l. 1982–1984 «nueva V021» → V023.

### Textos viejos de placas
Retirados en diccionario, migraciones y charter (placas leídas el 04/12; ambos motores trabajan a 440 V, decisión 90). Queda por corregir solo el texto de placas en Equipos › Motores y sondas del boceto, que edita otro agente. Verificado con grep.

No son de placas (no tocar): Dic l. 505/702 y Mig l. 498/566/573 (grupo de causas aún sin clasificar); Bo l. 2437 y 2501 (Dashboard: «2.ª sonda pendiente», se resuelve con el minado de la 2.ª sonda, sin tocar el Dashboard).
