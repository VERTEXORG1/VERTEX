# F07 · Historial (03/12 a 15/12/2026)

> No leer completo: buscar el título y leer solo ese rango.

## (anterior) Siguiente conversación (01/01/2027, 60.ª) · GLP v98: borde de tanque leído y Resumen sin desplazamiento

**Hecho:** v97 publicada y confirmada por Islender en su celular; casilla de Insumos de gas con —, Ver y Editar (commit `82fee27`). PC, GitHub y servidor iguales. Este traspaso está sin commit: va con la v98.

**Tarea, en dos partes (maqueta, `Proyecto_tanques_glp`). Nada programado todavía.**

**A. Borde de tanque leído: regla aprobada por Islender, sin imagen.**
1. Borde turquesa (rojo, verde y ámbar ya significan algo) en el contenedor del tanque, **solo al guardar**, nunca al seleccionar. Sin más letreros; calculadora y «Guardar» quedan como están.
2. Al guardar un tanque, pierden el borde los leídos **más de una hora antes**; se compara la hora de la lectura, no la de guardado.
3. Mientras nadie guarde, los bordes no cambian, aunque pasen días: el que no tiene borde es el que falta.
4. Cuando los cuatro queden leídos con máximo una hora entre el primero y el último, la ronda está completa: los cuatro con borde un minuto y vuelven a normal.
5. Igual con todos los tanques o uno solo desde el árbol, en vertical, acostado y computador. Sale de las lecturas guardadas (se ve en todos los equipos); al anular una, se quita. Fuera: cisterna, operario y «solo compara».
- Función pura con su prueba (ejemplo real del 31/12: T5 16:59, T4 17:03, T3 17:08, T2 17:10 = completa; después T2 17:54, T3 17:57, T4 18:01, T3 18:05, T2 18:06 = falta T5). Archivos: `src/tablero.js` (`turno`, `guardarLectura`), `src/cuadros.js`, `src/estilos.css`.
- Por qué una hora: en consumo, T2 a T4 bajan 0,5 a 1,5 puntos y 5 a 7 psi por hora; en pases se han visto hasta 23 puntos.

**B. Resumen: lo diseña Arturo (lo pidió Islender; Alfonso no). Primero imagen, antes de programar.**
- **Falla:** con el celular acostado, el Resumen deja desplazamiento. Todo debe caber en una sola pantalla, sin desplazarse.
- **Idea de Islender:** el contenedor del Resumen queda más bajo que el de los controles de movimiento; subirlo, agrandarlo un poco y ajustar la información.
- **Encabezado, si cabe:** «Resumen» centrado y dos datos: última ronda completa con su fecha y hora (hoy sale la hora del computador, que engaña) y lo que falta, con la fecha de su última lectura (ej.: «Falta T5»). Si no cabe: «Ronda completa» y debajo «Falta T4, T5». No agregar filas que obliguen a desplazarse.
- Archivos: `src/resumen.js`, `src/estilos.css` (líneas 164 a 170, 211 y 229), `src/index.html`. Medir acostado a 750 × 380 y 750 × 240, y en vertical.
- La imagen se guarda en `IMAGENES_APROBADAS/` cuando la apruebe. El encargo a Arturo lleva la pantalla real, no una inventada.

**Orden:** cuatro líneas y su «sí» → imagen de Arturo → aprobación → programar A y B juntas → prueba de la regla y medidas → publicar completa con su «sí» (v98).

**Límite conocido, aparte:** la página no acepta una hora anterior a la última lectura de cualquier tanque (`fallaHora`, `src/operacion.js:133`); cambiarlo toca el cálculo.

## (anterior) Siguiente conversación (31/12/2026, 59.ª) · GLP v97 y permiso de gas por usuario

**Hecho y desplegado (31/12, página v97):** anotando en vertical, las casillas caben sin desplazamiento desde 610 px de alto de pantalla; más baja, crece el tanque que se anota y la otra fila cede. De un tanque a otro, la calculadora se queda y el anterior vuelve a sus datos (medido con toques en 360 y 390 de ancho; la falla que vio Islender es la de la v95). La estación ya abierta se actualiza sola tras 1 min sin tocarla y sin casillas abiertas (`PantallaGas.tsx`).

**Hecho y desplegado (31/12, commit `64e713c`, página v96):**
- **Celular:** el control mide 176 × 154 con la dona, los botones y las vistas; mismo ancho que los tanques. Un solo tanque anotando a la vez: al abrir otro, el anterior se cierra y lo escrito queda en borrador (también en el computador).
- **Barra de VERTEX:** fija en la estación y sin pellizco. Causa probable, sin reproducir: la página ampliada con dos dedos. La pantalla completa sigue. Con «Agregar a pantalla de inicio» se abre sin barras ni letrero de Chrome; en Chrome normal, el letrero sigue.
- **Presión:** «Datos generales», «Resumen» y el manómetro muestran la de la línea antes de la reguladora (la del motor). Las alarmas de V-26 y de 12 psi y la salida siguen con la resta fija de 10 psi (`presion_planta.js`): el 31/12 la diferencia real fue ~5 (45, 45 y 38 en tanques; 38 en la línea) y el 30/12, 10. Falta decidir si se ajusta.
- **Permiso de Insumos de gas por usuario** (Roles › Por usuario): casilla con —, Ver y Editar. Muestra lo que aplica hoy; lo que se elige queda fijo para esa persona y manda sobre el rol; si el rol da —, no entra.
- **Cisterna del 31/12:** anotada de 8:13 a 13:30, 15.981 gal al 91,5 %, 115 psi, 80 % de propano. Se supuso que quedó vacía. Los pases a T2, T3 y T4 no se anotaron (faltan sus horas).

**Confirmado por Islender (31/12):** la v97 funciona bien en su celular.
**Tarea:** la que Islender indique.

**PENDIENTE, sin fecha: análisis con tres expertos** (Islender lo aplazó el 31/12; no lanzarlo sin su orden). Solo cálculo e informe corto: no se toca código ni base. Tres agentes Sonnet (200 a 250 mil tokens entre todos), con sus lecturas reales:
1. **Operación:** mejor orden de llenado de T2, T3 y T4 desde T5; cuánto aguanta la planta con dos tanques o uno en consumo.
2. **Térmico:** calor que gana T2 al recircular en 1 h y en 24 h, a qué temperatura llegaría con y sin bomba, y si compensa la electricidad.
3. **Revisor:** repite las cuentas y busca riesgos (presión y llenado máximo del tanque aislado, cavitación, manguera).

**Lo que pide Islender (reemplaza la propuesta de estados combinados):** la app tiene que ser sencilla para que el personal la llene.
- **Tres estados para T2, T3 y T4, uno a la vez:** en consumo · en reserva (aislado) · aislado y recibiendo líquido.
- **Dos eventos separados:** pasar líquido desde T5 (solo líquido) y descargar la cisterna (líquido y presión); este lo llena el operativo.
- **Recircular:** acción solo de T2, no un estado. Si no compensa, queda como una marca sin efecto de evento.
- **Su idea de llenado:** aislar un tanque, pasarle líquido de T5, medir de qué volumen a cuál sube y en cuánto tiempo (de ahí los galones), y seguir con el siguiente mientras los otros dan vapor. T2, hasta 75 en el Magnatel.
- **Lo que observó:** con dos tanques en consumo, el líquido baja ~1 °C mientras se llena el tercero; con uno solo, ~2,5 °C. Le parece que ayuda más el tiempo en reposo que el líquido caliente: comprobarlo.
- **Quiere ver:** energía al líquido en 1 h y en un día, contra no recircular y contra el gasto de la bomba. El retorno entra a T2 por arriba.

**Datos ya guardados (no volver a pedirlos), en `Proyecto_tanques_glp/docs/fases/F02_especialista_y_motor`:**
- `ESTADO.md:260-277`: motor 5 HP (3,73 kW), 1.725 rpm; bomba de paletas, probable Blackmer LGLD de 2"; poleas 10 y 25 cm (~690 rpm, ~70 gal/min estimados). No dice si es la bomba 1 o la 2: tomarlas iguales. Se recircula con la 1, la izquierda.
- `equipo/descargue/7_recirculacion.md`: estudio del 23/12 (tubo, bomba, mezcla, riesgos). `src/seguimiento.js:19`: `TUBO` (T2 = 15 kW con 25 °C de diferencia, ±50 %).
- La placa Cemer que sale al buscar es de los CEROS, no de la estación.
- **Primera cuenta, sin validar** (T2 a 17 °C, aire a 25 °C): gana ~5 kW, ~115 kWh en 24 h; la bomba gasta 1,5 a 4,3 kW, 36 a 103 kWh. A 5 °C ganaría ~12 kW. El amperaje recirculando reduciría el rango.

**Después del informe:** cuatro líneas e imagen del letrero y su menú antes de programar.

**Pendiente, sin programar ni aprobar: la estación no abrió en el celular (31/12, 2:23 p. m.).** El servidor respondió bien; `PantallaGas.tsx` se rinde a los 25 s (`ESPERA_ABRIR_MS`), quita el iframe y «Reintentar» empieza de cero, y la página (~1 MB, ~300 KB comprimida) va con `no-store`. Causa probable: señal lenta; no se confirmó, porque nginx no registra `/api/gas/ver/`. Propuesto: avisar a los 25 s sin botar lo descargado, «Reintentar» a los 90 y copia en el celular por versión, con sesión válida.

**Anotado en `VERTEX_DEMO` el 31/12:** T2 recircula con la bomba 1 desde el 30/12 a las 7:30 p. m. y sigue activo; el pase a T3 y T4 cerró a las 7:20. Al anotar un cierre, preguntar cómo quedó la bomba.
**Sin anotar:** los galones de la cisterna del 29/12.
**Por revisar en T5:** los dos medidores se separan; falta la lectura de 57 con su hora y los dos lados del rotogage.
**Temporal:** `TEMPORAL/` vacía: sus 8 carpetas se borraron el 31/12 con su «sí». Las tres imágenes aprobadas están en `IMAGENES_APROBADAS/`.

## (anterior) Siguiente conversación (28/12/2026, 41.ª) · revisión del celular y siguiente trabajo

**Hecho (40.ª):** VERTEX acomodado a celular (vertical y acostado) y a ventana angosta (768–1439 px); desde 1440 px no cambia. Commits `54a1cfc` y siguiente, desplegado en la web; `apps/` del servidor igual a GitHub. Solo frontend: base, `VERTEX_REAL` y maqueta sin tocar.
**Vertical:** árbol y señales en un panel con ☰; pestañas, fecha y variables deslizables; recuadros en columna.
**Acostado (pedido del usuario):** cada pestaña en una sola pantalla, con la distribución del computador; el Dashboard, los cuatro recuadros en 2×2. Pantalla completa al girar o al primer toque, con los botones del teléfono a la vista (`navigationUI: 'show'`); «atrás» la quita hasta volver a girar. Con las barras de Chrome puestas quedan ~240 px de alto y la página se desplaza (mínimo 360).
**Tamaños para revisar:** 750×380 (acostado sin barras), 750×240 (con barras), 390×750, 1062×620 y 1440×900. Archivos: últimas líneas de `apps/frontend/CAMBIOS.md`.
**Pruebas:** `tsc` 0 errores; frontend 548/548.
**Después (28/12, commit `b3ff13a`, desplegado):** en la estación de GLP el árbol lleva solo información (Ver todos, tanques con su % calculado, Resumen y Opciones); el movimiento queda sobre la maqueta (v59). El usuario decide al verlo si se quitan «Todos los tanques» y «Simulador» de la barra, que quedan repetidos.

**Después (28/12, commit `a57cad8`, desplegado con la maqueta v61):** un solo botón encendido a la vez en la barra, cada uno con lo suyo; «Alarmas» en rojo con su número cuando están ocultas; «Cisterna y consumo» en vez de «Llegó cisterna»; fuera del árbol «Ver todos» y «Datos generales». Falta la opinión del usuario.
**Falta en un teléfono real:** que Chrome entre en pantalla completa y deje los botones. Sin mirar con datos: Medidores, Precios, Repuestos, Calendario, Equipos › Componentes, diálogos y rol solo-GLP. Gráficas y Cierres se desplazan hacia abajo para ver lo que sigue.
**Imperfecto conocido:** en ~1062 px se enciman textos de «SAP lo pide / por horas / ritmo» en Mantenimiento y se corta el título de Tendencia.
**Norma nueva:** acomodar al tamaño una pantalla ya definida no es diseño: no se lanzan Arturo ni Alfonso.
**Al desplegar desde el PC:** `git -c core.autocrlf=false -c core.eol=lf archive`; sin eso los archivos llegan con saltos de línea de Windows.
**Pendientes, cada uno con su plan y su «sí»:** los cuatro de la 40.ª, abajo. La cisterna del 28/12 (lecturas reales, presión sacada al T5) va en `Proyecto_tanques_glp`.

## Punto de partida
- Código: `main` en 389a54b (GitHub), todo lo de F04 desplegado y aceptado por el usuario.
- Modelo: `docs/modelo_de_datos_y_plan_del_proyecto/` (diccionario y migraciones V017–V028 en papel; charter v0.2 con sprints). Pendiente del «aprobado» del usuario para su commit.

## En análisis (03/12/2026, solo documentos)
- A. Ubicación genérica: cualquier equipo (CERO, motor, nodo, caja, componente) puede ubicarse u operar en cualquier área; la línea es un tipo de zona más.
- B. Límites sanos del ESP32 por caja (sondas DS18B20 por pin, inversores por RS-485, sondeo, CPU/RAM/flash, temperatura, Wi-Fi, vigilante).
- C. Mapa de pestañas y vistas nuevo, partiendo de lo ya programado.

## Decisiones del usuario (03/12/2026)
- Precios de producto por producto, formato y calidad, con vigencia editable por el administrador; nunca valores fijos. Costo de oportunidad = m² no producidos × precio vigente del producto del lote.
- Líneas 1 y 4 apagadas fijas (dec. 117, 10/12); sin rotación.
- Prueba decisiva: minado completo de **julio** en `VERTEX_PRUEBA` con la estructura nueva. Si hay conformidad: pasa a `VERTEX_DEMO`, se borra `VERTEX_PRUEBA`, se compila la demo a Drive (detalle comprimido + imagen) y en la base quedan solo eventos y estados. En la prueba, copias de correo y USB simuladas.
- `VERTEX_DEMO` captura datos reales 1–3 meses hasta quedar ajustado; luego la base real (vacía) recibe la estructura nueva y empieza a capturar.

## Avance del 04/12/2026 (boceto C3 de pantallas)
- Boceto unificado C3 aprobado por el usuario en todas sus pestañas (Dashboard, Planta, Equipos, Bandeja, Mantenimiento,
  Producción, Energía y costos, Red y nodos, Administración), con modo claro/oscuro. Está FUERA del repositorio:
  `C:/Users/ISLENDER/AppData/Local/Claude-Data/claude_pzs8sxrjxfjjc/side-session-notes/local_bb03b3d5-5971-4864-8d9e-45e75a780066/analisis_ABC_03dic/C3_unificado/boceto.html`
  (copia fija `boceto_aprobado_04dic.html`; se ve en http://localhost:5191/C3_unificado/boceto.html). Cambios en
  `side-session-notes/local_7c7210d4-…/CAMBIOS_dashboard_ronda1_04dic.md` y `side-session-notes/local_dce4f222-…/CAMBIOS_boceto_C3_04dic_noche.md`.
- **Copia en el repositorio (04/12):** `docs/fases/F07_implementacion/boceto_C3/boceto_C3_aprobado_04dic.html` (versión
  aprobada, autocontenida) y las dos notas de cambios. La carpeta `docs/modelo_de_datos_y_plan_del_proyecto/` ya tiene commit.
- **Preguntas de F05/F06 cerradas (04/12)** con respuestas ya dadas por el usuario: sin promedios de precio del m² (precio por
  producto, formato y calidad), IVA 19 %, líneas apagadas alternativas, copias del minado simuladas, `VERTEX_PRUEBA` se borra
  tras volcar a demo, placas Techtop/Cemer e inversor GA500, resumen por hora solo como paso intermedio de la gráfica.

## Paso siguiente (análisis del 04/12/2026)
No se pasa todavía al cronograma tipo Gantt: el charter dice que las fechas se fijan al aprobar los sprints, y F05 y F06 siguen
«en revisión, no aprobadas» y se escribieron el 03/12, antes del boceto C3. Orden propuesto:
1. ✅ (04/12) **Guardar el boceto C3 en el repositorio** (p. ej. `docs/fases/F07_implementacion/boceto_C3/`) y hacer commit de la carpeta
   `docs/modelo_de_datos_y_plan_del_proyecto/` con «aprobado» del usuario, para no perder trabajo.
2. **Conciliar F05 y F06 con el boceto C3:** variables, tablas y pantallas que el boceto usa y el diccionario no tiene (o al
   revés); reemplazar las propuestas de pantallas P1–P13 del charter (§14) por las pestañas del C3; ajustar S4, S6–S10.
3. **Responder las preguntas abiertas** de F05 y F06 (precio del m² mediana/promedio e IVA, líneas apagadas, copias simuladas o
   reales en el minado, `VERTEX_PRUEBA` se conserva, resumen por hora en base, etc.) y **aprobar F05 (S1) y F06** (marcas `fase-F05`, `fase-F06`).
4. **Cronograma (Gantt):** con los sprints aprobados, poner fechas y dependencias (S0–S15, paralelos del §10) en la herramienta que
   el usuario elija (GanttProject/ProjectLibre, hitos de GitHub o ambos) y crear los hitos S0–S15 en GitHub (con permiso).
5. Arrancar S0 (límite de 10 GB en documentos y código), que puede ir junto con S1.

## Conciliación C3 ↔ F05/F06 (04/12/2026, noche)
Informe del agente: `docs/fases/F07_implementacion/conciliacion_C3_F05_F06.md` (24 «FALTA», 4 dudas, sprints, mapa P1–P13 →
pestañas, 17 lugares del resumen por hora). **Aún no aplicado** a F05/F06.

**Decisiones del usuario sobre el informe (04/12):**
- **Regla 20/80:** nada de F05 se retira aunque el boceto no lo use; lo que no tenga pantalla queda en el modelo (columnas
  NULL, tablas listas para cruzar) y se alimenta después. Nada debe obligar a reinstalar o rehacer el proyecto.
- Datos de producto (m² de tercera, código de lote `L1-2612-03`, espesor, esmalte g/m², absorción y demás características
  de esmaltes): se contemplan como tablas/columnas opcionales; **no bloquean** nada.
- **S10 no se recorta:** se conservan «comparar 2–4 variables» y «exportar». La pestaña **Gráficas** es **solo del
  administrador** (cruce de variables seleccionables); está pendiente de boceto hasta tener datos, pero el modelo la contempla.
- Resto de ajustes de sprints del informe (S4 = Red y nodos completa; calendario de líneas de S6 a S7): aceptados.
- **Resumen por hora:** corregir los 17 lugares de los documentos (se retira `RESUMEN_HORA_EN_BASE`; el código, en S2).
- **Meses cerrados:** solo en el Dashboard (estados, totales y gráfica guardada del mes); nunca baja de Drive el detalle de
  5 min; las demás pestañas ven solo el mes en curso. Confirmado.
- **Plan de mantenimiento:** SAP = preventivo cada **3 meses** calendario (no por falla); en horas = 90 d × 24 h =
  **2.160 h** (valor de F05). El boceto dice 1.500 h: se corrige a 2.160.
- **Configuración:** agregar subpestañas de Administración (líneas, tipos de equipo, perfiles, umbrales, parámetros,
  catálogos…); el administrador ve todas las pestañas.
- **Montar en el boceto** (no dejar sin pantalla): formulario de cierre de lote (verificar primero lo que ya hay en
  Producción › Lotes y cierre / «+ Abrir lote»), botón «Descartar» en Bandeja y MTBF/MTTR en Mantenimiento.
- **Estética al agregar:** sin segundas filas de botones (reducir tamaños/espacios para que quepan en la misma línea);
  cada formulario nuevo en la pestaña que le corresponde.
- **Trabajo largo: delegar varios agentes**, uno por tarea concreta.
- **Caso aparte (después, no ahora):** el tema claro del boceto aprobado «no es competente»; el usuario quiere el claro de
  la versión «desplegada en Claude» (preguntar cuál artefacto exacto), compatible con lo actual.

## Conciliación aplicada (04/12/2026, noche) · pendiente de «aprobado»
- **A (documentos):** las FALTA del informe están dentro de V017–V028 en `diccionario_de_datos.md` (nueva §15 por migración) y
  `migraciones_en_papel.md` (bloques «Agregado C3»); charter v0.3 con S4 = Red y nodos, calendario en S7, S10 completo + Gráficas
  del administrador, §14 = mapa P→pestaña C3; `RESUMEN_HORA_EN_BASE` retirado en los 17 lugares. Agregados del boceto:
  `Paros.nota_descarte`, `PREVENTIVO_TOLERANCIA_DIAS = 7`, `Motores.marca/modelo/potencia_kw/corriente_nominal_alt_a`,
  `UmbralesInversor.umbral_paro/histeresis`, `GraficasGuardadas` (V027), `PermisosPestana` (V028). Precio de TERCERA sin semilla
  («por definir»). F05 y F06 siguen sin aprobar.
- **B (boceto):** `boceto_C3/boceto_C3_trabajo.html` (base `boceto.html` de las 19:56; el aprobado intacto). Todo lo nuevo va en
  `.plano` («BORRADOR · por pulir», borde ámbar) para pulirlo después: Administración › Configuración (12 secciones, incl.
  Productos y formatos), cierre de lote y 5 variables de Pegar programa, Precios con 3 calidades e IVA 19 %, «Descartar» en
  Bandeja, MTBF/MTTR en Mantenimiento › Ciclo, prioridad y «llega al banco», «Confirmar revisión», «Programar nodo», pestaña
  **Gráficas** (solo administrador), 2.160 h. Tema claro = el del frontend desplegado («L» azul marino #1F3864, clave
  `tema_vertex`, claro por defecto). Fragmentos y guía de cada agente en la carpeta de notas de la sesión local_43351645.
- **Sin verificar:** descargas reales de Exportar CSV/SVG, vista < 900 px, tema tras recargar.
- **Por decidir:** ¿se quita de Energía › Precios la ficha estática aprobada (espesor/esmalte/absorción por línea), ahora
  duplicada en Administración › Productos y formatos? El boceto lee `CausasParo.activo`, que no está en el diccionario.

## Pedido del usuario (04/12/2026, 22:20) · siguiente paso
- Quitar lo repetido en Energía › Precios (aprobado; en curso con el integrador).
- **Sin huecos para el minado:** reportar cada FALTA (y cada elemento del §2 del informe sin pantalla) con su **pestaña/sector**.
  Si es de m², energía, producción, mantenimiento, gráficas o proyecciones: tabla completa, se **mina** y tiene formulario o
  pestaña en el boceto. Solo las características técnicas del producto (espesor, esmalte, absorción, peso por litro…) pueden
  quedar vacías.
- **Placas:** fotos nuevas en `placas_motores/` (placa_01–04). El motor vertical del CERO doble es el **mismo** del CERO de un
  solo motor. Quitar todo «pendiente de fotos/PENDIENTE» de placas en F05/F06/boceto si las fotos lo confirman.
- **Que no se repitan preguntas ya respondidas:** crear `DECISIONES_CERRADAS.md` (F07) con todas las respuestas del usuario y
  revisarlo antes de preguntar o de marcar algo como pendiente.

## Sin huecos para el minado (04–05/12/2026) · en curso, sin commit
- Hecho: `DECISIONES_CERRADAS.md` (filas 1–90; consultarlo antes de preguntar), `sin_huecos_minado.md` (Tablas 1–3:
  66 + 26 filas, 60 tablas editables en Administración › Tablas por 8 sectores; instrucciones por archivo), charter y
  `ESTADO.md` de F05/F06, `diccionario_de_datos.md` y `migraciones_en_papel.md` (V017–V028 con plan del minado de julio;
  manda sobre los demás).
- **Completado (05/12, tras el límite de uso):** integrador alineó diccionario, charter y `sin_huecos_minado.md` con migraciones
  (conexión `Y/D/D_Y`, 8 áreas, `tipo_equipo_num` con FK corregidas, `Inversores.motor_id`, `Nodos.tipo` VARCHAR(14),
  19 causas, velocidad fija de tramos, `Motores.voltaje_trabajo_v` = 440). Boceto: Administración › Tablas (8 sectores, 60
  tablas) reemplaza Configuración; Bandeja «Cambio de frecuencia»; Energía › Medidores e «Informe mensual de costos»;
  Programa del mes con 5 columnas (tabla aparte); postdata, baliza/postura, receptor de banco, diagnóstico del nodo;
  Gráficas ámbito «Tramo» (serie inventada: en la demo los tramos no tienen lecturas). Dashboard sin cambios. `node --check`
  y recorrido en el navegador sin errores de JavaScript. Respaldo previo del boceto en el scratchpad de la sesión.
- Por pulir: postdata y receptor en bloques aparte (no dentro del despiece ni de la topología); 5 columnas del programa en
  tabla aparte; en pantalla angosta la fila de botones de Tablas se desplaza de lado.
- Commit 09a79cc (05/12, aprobado). CLAUDE.md índice actualizado con la línea de F07 y la remisión a `DECISIONES_CERRADAS.md`.

## Archivos tocados
- Este `ESTADO.md`; `boceto_C3/` (nuevo; commit 6221254); `conciliacion_C3_F05_F06.md` (nuevo, sin commit); F05 y F06 `ESTADO.md`, `diccionario_de_datos.md`, `migraciones_en_papel.md` y
  `charter_del_proyecto.md` (preguntas cerradas el 04/12).

## Aprobación de F05 y F06 y siguiente paso (05/12/2026)
- F05 y F06 aprobadas (commit 11592e6, marcas `fase-F05` y `fase-F06`); CLAUDE.md al día (1360840). Sin push de nada del 05/12.
- **Siguiente: Gantt e hitos.** Cronograma S0–S15 desde el charter §10 (dependencias, paralelos y tamaños en sesiones) en
  GanttProject/ProjectLibre (archivo MS Project XML en `docs/fases/F07_implementacion/gantt/`) y hitos S0–S15 en GitHub
  (además cerrar los hitos E0 «S5» y «S6»), **con permiso aparte** para GitHub y para el push. Luego S0 junto con S1.

## Gantt de F07 (05/12/2026)
- Entregables en `gantt/`: `F07_cronograma.gan` (GanttProject 3.3, el que se edita), `F07_cronograma.xml` (MS Project XML) y
  `README.md` (tabla de sprints, ruta crítica, paralelos, hitos y costos). Decisión 100: fechas solo de referencia.
- Referencia: S0 el 07/12/2026 → volcado S11 el 25/12 → captura estable 11/01/2027 → borrar `VERTEX_DEMO` 12/02/2027.
  41 sesiones; costo estimado 30,0 M COP (mano de obra 19,7 M; hardware piloto 7,7 M; BLE 2,4 M; servicios 0,3 M).
- Prueba: GanttProject 3.3 abrió el `.gan` y lo exportó a CSV con las mismas fechas, dependencias y costos.
- Pendiente con permiso aparte: crear los hitos S0–S15 en GitHub (los de E0 ya están cerrados) y el push del 05/12.

## S0 · documentación · límite de 10 GB (05/12/2026)
- Código: `R__sp_vx_espacio_obtener.sql` (capacidad 10.240 MB, límite `LIMITE_10GB`), `database/tests/V016_retencion_pruebas.sql`,
  `admin-espacio.spec.ts` y la consola de espacio (`espacio.service.ts`, `formato.ts`, `DialogoEspacio.tsx`, `espacio.test.tsx`;
  demo en 24 % = 2,4 GB de 10 GB). Documentos: `OPERACION.md`, F02a, F03, F04, F05 con la etiqueta «corregido en S0»; bocetos de
  F02b y F04 con nota de registro histórico.
- Pruebas: Vitest backend 144/144, frontend 98/98, `tsc` verde; V016 30/30 en `VERTEX_PRUEBA` (procedimiento aplicado ahí:
  32,8 % de 10 GB). Búsqueda sin resultados vivos. 3 evaluadores Sonnet: sin hallazgos bloqueantes.
- Inventario de «1..6» fijo (16 sitios en backend, frontend y procedimientos), para S6.
- Lección: el backend usa Vitest, no Jest (el charter dice Jest).
- `VERTEX_DEMO` y el servidor no se tocan: el procedimiento y la consola nuevos llegan a producción en S11 (volcado), como todo lo de `VERTEX_PRUEBA`. El push solo con permiso (Cloudflare se actualiza desde `main`).

## S2 · respaldo previo (05/12/2026)
- Remoto `vertex-drive` creado en el servidor (Google Drive del usuario, permiso `drive.file`; la autorización de rclone 1.76 del PC
  se convirtió al formato de rclone 1.60 del servidor). Los remotos de Sinerbyte no se tocaron. La copia semanal de los domingos
  ya tiene destino.
- Copia de `VERTEX_PRUEBA` antes de S2: `VERTEX-respaldos/VERTEX_PRUEBA/VERTEX_PRUEBA-antes-S2-20261205-1040.bak.gz` (920 MB) con
  su `.sha256`; huella verificada bajándola de Drive y `gzip -t` correcto; borrada del servidor.
- Aclarado con el usuario: sin semilla mínima aparte; cada prueba SQL crea y borra sus datos; lo primero que entra es julio (S3).
- **Aprobado por el usuario (05/12, «Sí, recréala»):** borrar y recrear `VERTEX_PRUEBA` vacía; aún no se ha hecho. Sigue: recrearla, aplicar V001–V016 y escribir y aplicar V017–V028 con reversas `database/scripts/15…26` (aplicar → revertir → aplicar), luego procedimientos (4 implementadores Sonnet por grupo), `domains/retencion` (archivo del mes y restauración) y evaluadores. Sin semilla mínima aparte. `CLAUDE.md` (raíz, frontend, backend, database) con la fila de S0 **sin commit**, esperando «aprobado».

## S2 · etapa 1 · VERTEX_PRUEBA recreada (05/12/2026, 16:45 UTC)
- Respaldo confirmado en Drive antes de borrar. `VERTEX_PRUEBA` borrada y creada vacía (Latin1_General_CI_AS, SIMPLE, nivel 160,
  dueño `sa`); aplicadas V001–V016 (registradas en `schema_migrations` con su SHA-256), los 64 `R__*` (dos pasadas por
  dependencias), `seeds/01_reference_data.sql` (catálogos) y `scripts/05_parametros_calculo_estados.sql`. Usuarios
  `app_demo_user` (SELECT/EXECUTE, DENY INSERT/UPDATE/DELETE) y `vertex_seed_user` como antes; sin datos demo ni mediciones.
- Guion: `/root/s2e1/run.sh` en el servidor (archivos pasados a UTF-8; sqlcmd con `-S 127.0.0.1` y `< /dev/null`, si no relee la
  entrada del bucle).
- Verificado: mismas tablas, columnas, procedimientos, funciones, vistas y disparadores que `VERTEX_DEMO`; `sp_vx_espacio_obtener`
  corre como `app_demo_user` (0,1 % de 10 GB). V012 deja la estructura de 60 cajas y 120 tomas; no hay CEROS.
- Para corregir en V017+ (decisión 21): `ConfiguracionSistema` trae `MODO_BASE=DEMO`, `SEEDS_DEMO_APLICADOS=true`,
  `VERSION_ESQUEMA=V005`, `UMBRAL_ACTUALIDAD_MIN=6`, `OPCION_CAPTURA=A`. `CORTES_REVISADO_HASTA` lo escribe el backend al usarla.
- Sigue: etapa 2 (V017–V028 con reversas `scripts/15…26`, aplicar → revertir → aplicar).

## S2 · etapa 2 · V017–V028 y reversas 15–26 (05/12/2026, 17:18 UTC)
- Escritas por 3 implementadores Sonnet (V017–V020, V021–V024, V025–V028) desde el papel; probadas por Opus en el servidor con
  `/root/s2e2/t2.sh`: restaurar la copia de la etapa 1 (`/var/opt/mssql/backup/VERTEX_PRUEBA-S2-etapa1-vacia.bak`) → aplicar
  V017–V028 → reaplicar (idempotencia) → recompilar los `R__` → revertir 26…15 → **foto del esquema idéntica a la etapa 1**
  (objetos, columnas, índices, restricciones, texto de módulos, filas por tabla y configuración) → aplicar otra vez → **igual a la
  primera aplicación**. `VERTEX_PRUEBA` queda con V001–V028.
- Correcciones de Opus: tipo GUID en `vw_EquipoLugarVigente` (V024); reversa 19 apaga el trigger «no borrar» de
  `ParametrosHistorial`; reversa 24 recrea `TR_ProdTramos_inalterable` con el texto exacto de V015; V027 registra
  `retencion_meta_pct` y el umbral 80 en `ParametrosHistorial` (y la reversa 25 lo deshace).
- Decisiones [S2] de los implementadores (comentadas en cada archivo): `tipo_equipo_num` SMALLINT junto al GUID `tipo_equipo_id`
  en `PerfilesEquipo`/`Equipos`; `Motores` reutiliza `modelo`, `potencia_kw`, `rpm_nominal`; `CambiosEstado.tipo` admite
  `ADVERTENCIA`; `CalendarioLineas` sin semilla (la escribe el minado); `Lugares` sin coordenadas; `ProduccionLotes.codigo` pasa
  a columna real; roles nuevos `TECNICO` y `CONTABILIDAD` (se reutiliza `DIRECTOR_PRODUCCION`); `VER_COSTOS` en dominio CONFIG;
  `retencion_meta_pct = 50`; textos con tildes vía `NCHAR()` (archivos solo ASCII).
- Para la etapa 3 (procedimientos): rotos por el esquema nuevo `sp_vx_caja_detalle_obtener`, `sp_vx_distribucion_obtener`,
  `sp_vx_inversor_registrar` (`Inversores.perfil_id`); fallarán al ejecutarse `sp_vx_produccion_programa_cargar` (`codigo`,
  `linea_id`), `sp_vx_registrar_intervencion` (`clase`) y el insert de `GraficasMensuales` (`linea_id`). `PreciosProducto` se
  siembra desde los lotes existentes (vacía en base nueva): definir en la etapa 3 cómo entran los precios sin re-ejecutar V028.
  `IntervalosFuncionamiento` queda congelada (los seeds demo viejos ya no corren). Faltan `fn_vx_parametro` y `fn_vx_umbral`.

## S2 · etapa 3 · procedimientos (05/12/2026, 20:33 UTC, sin commit)
- Commit de etapas 1–2: `a898d0c`. Opus: `R__fn_vx_parametro` (ámbito > GLOBAL en `ParametrosHistorial` > `ConfiguracionSistema`
  > `ConfiguracionCalculo`) y `R__fn_vx_umbral` (INVERSOR > MODELO > `ConfiguracionVariables`). Ayudante solo para `VERTEX_PRUEBA`:
  `scratchpad/vx_prueba.sh` (rechaza otras bases; por eso las migraciones se reaplican desde copia sin el nombre de la base demo).
- 4 implementadores Sonnet (se cortaron una vez por conexión y otra por el límite de 5 h; retomados con créditos extra):
  A jerarquía/equipos/lugares (89 pruebas), B parámetros/lecturas/eventos/sesiones/interrupciones (40), C paros/mantenimiento/
  producción (87), D cierre/archivo/copias/purga/costos/permisos (60). **131 archivos `R__`** (≈ 55 nuevos). Pruebas en
  `database/tests/S2_A…S2_D_*.sql`, cada caso en `BEGIN TRAN … ROLLBACK`. Acciones de auditoría y parámetros nuevos agregados al
  final de V017–V028 (idempotentes) con su borrado en las reversas.
- Integración (Opus, `/root/s2e3/t3.sh`): copia de la etapa 1 → V017–V028 dos veces → 131 `R__` sin fallos → pruebas
  **276 OK / 0 FALLO** → base sin datos de prueba → revertir 26…15 = esquema de la etapa 1 (sin contar `R__`) → aplicar otra vez →
  `R__` → pruebas otra vez 276/0 → foto idéntica a la primera aplicación.
- Correcciones de Opus: `EventosTension.origen_deteccion` VARCHAR(16) (no cabía `BROWNOUT_NODO`); V019 copia los parámetros a
  `ParametrosHistorial` solo la primera vez.
- Decisiones [S2] de cada grupo: en el encabezado de cada `R__` y resumidas en los informes. Las más visibles: los `*_guardar`
  identifican por código; captura con `@lecturas` (JSON) y `@nodo_mac` opcionales; `sp_vx_cambios_estado_detectar` delega cortes
  en `sp_vx_interrupciones_revisar`; `sp_vx_paros_revisar` propone y nunca confirma; código de lote `L{n}-{aamm}-{nn}`;
  precios por `sp_vx_precios_producto_sembrar`; cierre exige copias con huella y `@restauracion_ok = 1` antes de ARCHIVADO.
- Pendiente para la etapa 4 (backend): `sp_vx_dispositivo_credencial` devuelve nodos (backend aún compara `equipo_codigo`);
  llamar `sp_vx_sesiones_revisar`, `sp_vx_interrupciones_revisar` y `sp_vx_paros_revisar` desde la tarea periódica;
  `domains/retencion` con el contrato del grupo D (compilar → gráfica → archivo por línea con SHA-256 → copias → restaurar y
  comparar → archivar → purgar). `V015_produccion_pruebas.sql` y `V016_retencion_pruebas.sql` dependen de datos demo (cubiertos
  en S2_C y S2_D). Rendimiento con ~1 M lecturas/mes sin medir (se mide en S3).

## S2 · etapa 4 · backend `domains/retencion` (05/12/2026, 23:27 UTC, sin commit, espera visto bueno)
- Hecha por Opus sin agentes. Archivos nuevos: `apps/backend/src/domains/retencion/{archivo-formato.ts, retencion.db.ts,
  retencion.service.ts, tests/retencion.spec.ts}` y `apps/backend/scripts/retencion-cerrar-mes.ts` (guion del cierre; sale con 1 si
  hay diferencias). Tocados: `captura.{repository,controller}.ts` + su prueba, `cambios-estado.service.ts` + su prueba,
  `vitest.config.mts` (añade `retencion` y `captura`: la prueba de captura **no estaba en la lista y no corría**).
- Formato `VX-CSV-1`: texto «;» en gzip con encabezado (versión, mes, línea, escalas), bloque por tabla y `fin;<filas>`;
  huella SHA-256 del `.csv.gz`. [S2] Lecturas del inversor → archivo de su línea (toma → caja → línea); nodo, estados y mediciones →
  archivo de planta (`@linea` NULL). Flujo `cerrarMes`: exportar y registrar → copias simuladas en `<dir>/copias/<DESTINO>/` con huella
  releída → restaurar desde la copia DRIVE en `VERTEX_RESTAURA_<aaaamm>_<azar>` (tablas creadas con `SELECT TOP 0 … UNION ALL`, sin
  IDENTITY) verificando la huella de las 4 copias → `sp_vx_restauracion_comparar` → si diferencia 0: archivar y purgar (`@forzar=1`,
  `@mes`); la base temporal se borra siempre. Con diferencias se detiene antes de archivar.
- Vuelta de 5 min (`revisarTodo`): `sp_vx_sesiones_revisar` → `sp_vx_cambios_estado_detectar` (ya llama `sp_vx_interrupciones_revisar`,
  no se repite) → `sp_vx_paros_revisar`; cada paso sigue aunque otro falle. Ojo: en `VERTEX_DEMO` (sin V021/V023) avisará fallo cada
  5 min hasta S11. Captura: un dispositivo de nodo (`equipo_codigo` NULL) recibe 400 en el formato por CERO (el formato del nodo,
  `@lecturas`, se conecta en S12).
- Pruebas: backend **165/165** (11 archivos), frontend **98/98** y `tsc` limpio. Servidor (`/root/s2e4/t4.sh`, log `t4.log`): base de la
  etapa 1 → V017–V028 → 131 `R__` → semilla del grupo D (875 filas, 2025-02) → guion: 3 archivos (L1 288, L2 288, planta 299),
  12 copias verificadas, restauración **diferencia 0** (8 conceptos), ARCHIVADO → purga 875 → PURGADO, detalle restante 0, sin bases
  temporales; luego la base se dejó limpia otra vez (V001–V028 + `R__`, 0 usuarios, 0 archivos).
- Pendiente para S11: copias reales (Drive, correos, USB) y el permiso de crear bases para el login del backend (el guion usó `sa`).
- Etapa 4 aprobada por el usuario (05/12/2026).

## S2 · etapa 5 · cierre (05/12/2026, sin commit)
- Pruebas: backend **168/168** (3 nuevas), `tsc` limpio; frontend **98/98**, `tsc -b` limpio. 3 evaluadores Sonnet (§11).
- Lecciones (correcciones de Opus):
  - La restauración comparaba solo sumas (filas, kWh, segundos): una pérdida en columnas sin suma (`Mediciones.valor`,
    temperaturas, extras) pasaba y luego se purgaba. Ahora `restaurarYComparar` añade por tabla `TABLA_FILAS` y `TABLA_SUMA`
    (`CHECKSUM_AGG(BINARY_CHECKSUM(*))` del mes en origen frente a la base temporal).
  - `cerrarMes` exige `DB_NAME() = VERTEX_PRUEBA` antes de exportar (purga con `@forzar=1`; las copias reales llegan en S11).
  - Base temporal: si ya existe, se detiene sin crearla ni borrarla (antes podía borrar una ajena); `reimportar` valida el nombre.
  - El archivo de planta vacío ya no se escribe en disco; el guion rechaza un valor de argumento que empiece por `--`.
  - Pruebas SQL: marcador `'$2b$PRUEBA'` en `password_hash` (no es un hash bcrypt; `CK_Usuarios_hash` exige el prefijo, por eso
    `'PRUEBA'` solo falló con 547); `S2_C` con la guarda de `VERTEX_PRUEBA` como las demás.
- Servidor (`/root/s2e4/t5.sh`, log `t5.log`): ciclo de la etapa 4 con el código corregido → restauración **18 conceptos,
  diferencia 0** (8 del procedimiento + 10 por tabla), ARCHIVADO, PURGADO, sin bases temporales; base limpia otra vez y pruebas
  S2_A–D **276 OK / 0 FALLO**; 0 usuarios al terminar.
- Queda para S3 (rendimiento): `exportarLinea` carga el mes entero en memoria; con ~1 M lecturas/mes hay que medir y, si hace
  falta, pasar a lectura por partes (`request.stream`) y gzip por bloques. Latentes, sin efecto hoy: `literalSql` con DECIMAL en
  notación científica y fechas con más de 3 decimales o TIME (no existen en las tablas exportadas).
- `CLAUDE.md` raíz, `apps/backend/CLAUDE.md` y `database/CLAUDE.md` actualizados con el «sí» del usuario (05/12/2026).
- Commit `b054488` (05/12/2026), sin push.

## S3 · plan acordado (05/12/2026, empieza tras renovar el límite semanal el 07/12 08:00 UTC)
- (06/12) Se hace en una **conversación nueva** (la de S2 pasó del 50 % por el análisis de tokens). Selector: Opus 5.5. Minero Sonnet 5.5,
  verificador independiente Opus 5.5 (o Sonnet) que no escribió el minado. Referencias: charter S3 (líneas ~329–362),
  `sin_huecos_minado.md`, decisiones 2, 7, 23, 26, 27, 30, 58 de `DECISIONES_CERRADAS.md`.
- Guion de minado en `database/scripts/` (bash + sqlcmd en el servidor, con `nohup` y log), **solo procedimientos normales**,
  por bloques que se prueban uno a uno sobre `VERTEX_PRUEBA` limpia:
  1. Catálogo y ubicaciones: 24 CEROS dobles + 36 simples (84 de 120 tomas), placas Cemer/Techtop, rodamientos, ubicación MANUAL y
     lugares, 120 tramos de correa (motor, inversor sin toma, sonda, velocidad), balizas/receptor/medidores (supuesto demo).
  2. Calendario de líneas con rotación (L3/L5 apagadas ahora, L2/L4 hace 15 días) y programa del mes (+1 edición reautenticada).
  3. Lecturas de 5 min de julio (inversor y nodo), sesiones, eventos y cambios de frecuencia (~60 % con motivo).
  4. Interrupciones, bajones, huérfanas (~70 % resueltas), paros con causa propuesta, sedimentación, indicios de falla, A/B/C.
  5. Mantenimiento: órdenes con horas-hombre y repuestos, prioridad de revisión, «llega al banco», 1–2 «Confirmar revisión».
  6. Producción: lotes con kWh, m² (incl. tercera), lecturas de contadores jul–nov (`fuente = MINADO`).
  Vacíos a propósito: `CostosUnitarios`, `PreciosRepuesto`, `caudal_lh`, `LecturasInversorExtra`, datos técnicos del producto,
  áreas distintas de Líneas; no se mina vibración.
- Luego: O2 al 100 % → compilar julio → archivos por línea con SHA-256 → copias (Drive asistida; correo 1, correo 2 y USB con
  permiso del usuario en cada envío, o registro simulado según responda) → restaurar y comparar (diferencia 0 por tabla) → purga →
  respaldo de `VERTEX_PRUEBA` a Drive con huella. Cifras: espacio < 60 % de 10 GB; dashboard igual antes y después de la purga.
- Antes de escribir el bloque 3, medir el rendimiento de `exportarLinea` con ~1 M lecturas (lección de S2 · etapa 5).
- Sigue: commit `F07: S2 · …` con «aprobado» (sin `.claude/launch.json`) → S3.

- (Plan original de la etapa 5:) **etapa 5 · cierre** (3 evaluadores Sonnet según §11 —avisar antes por el límite
  semanal—, correcciones, `ESTADO.md`/`CLAUDE.md` con permiso, commit `F07: S2 · …` solo con «aprobado»; sin `.claude/launch.json`).

## S3 · bloque 1 · catálogo y ubicaciones (07/12/2026, sin commit)
- Hecho en `VERTEX_PRUEBA` con `database/scripts/minado_S3_bloque1.sh` (log `/root/s3b1/ultimo.log`) y `verificar_S3_bloque1.sql`:
  78/78 chequeos y 2 corridas más sin duplicar. Verificador Opus independiente: CONFORME.
- Cifras: 6 líneas × 10 cajas × 2 tomas (120), cajas encendidas desde 01/07; 70 CEROS (60 en línea al azar con semilla: 24 dobles
  + 36 simples = 84 tomas; 10 Disponibles = 4 dobles + 6 simples, ubicación MANUAL); 120 inversores y 120 guardamotores de toma;
  60 nodos ESP32 (uno por caja); 120 tramos (motor Cemer, inversor sin toma, sonda, 18 m/min); 218 motores y 218 sondas;
  70 balizas + 1 fija del banco y receptor; 7 medidores sin lecturas. Vigencias desde 2026-07-01 00:00 UTC.
- Usuarios (11): admin (tú; sin contraseña utilizable), 1 ING_MANT_MECANICO, 1 ING_MANT_ELECTRICO, 2 TECNICO_MECANICO,
  2 TECNICO_ELECTRICO, 3 TECNICO_OPERATIVO (área LINEAS), 1 DIRECTOR_PRODUCCION; correos `@demo.vertex.local`. Roles anteriores intactos.
- Reglas saltadas con autorización del usuario: V029 (`Tomas.guardamotor`, reversa `scripts/27_revertir_V029.sql` sin ciclo);
  `@desde` opcional en `sp_vx_{sonda_asignar,inversor_asignar_toma,nodo_asignar_caja,caja_activar}`; `@guardamotor` en
  `sp_vx_toma_configurar`; nuevos `sp_vx_rol_guardar` (roles digitables) y `sp_vx_usuario_area_asignar`; un INSERT directo (admin inicial).
- Pendiente posterior (no de S3): que el técnico operativo vea en dashboard, árbol y barra solo su área (`UsuarioAreas`).
- Observaciones menores del verificador, sin corregir: accesos a pestañas por usuario (`PermisosPestana`) no fijados para los
  usuarios nuevos; vigencias a 00:00 UTC se verían 30/06 19:00 en hora de Colombia (bloques siguientes desde 05:00 UTC).

## S3 · bloque 2 · calendario y programa de julio (07/12/2026, sin commit, NO CONFORME)
- Minado en `VERTEX_PRUEBA` con `database/scripts/minado_S3_bloque2.sh` y `verificar_S3_bloque2.sql`: calendario 16 periodos
  (L2/L4 apagadas 01–10/07, L3/L5 10–25/07, L1/L6 25/07–09/08; 05:00 UTC), 6 capacidades, programa de julio CONFIRMADO
  (38 lotes, 5 variables) y 1 edicion reautenticada. 23/23 chequeos e idempotente.
- Verificador Opus: NO CONFORME. (1) la edicion dejo necesidad + stock ≠ programados y su lote pisa 13 h al siguiente;
  (2) `duracion_estimada_h` = 79,2 h > ventana de 72 h (m2_esperados suma el umbral 10 %): cada lote pisa 1 h 12 min al
  siguiente y L3/L5-2607-03 terminan 3 h dentro de APAGADA; (3) la auditoria guarda la fecha real y origen MANUAL (no el
  instante simulado ni MINADO): comportamiento de los procedimientos, sin decidir.
- Ya corregido SOLO en el guion local (sin correr): m2 / 1,10, edicion −10 % con necesidad = programados − stock, 3 chequeos nuevos.
- Julio no se puede rehacer (programa inmutable, calendario no se borra). Decision del usuario: julio pasa despues a
  `VERTEX_DEMO`, no puede quedar con errores → recrear `VERTEX_PRUEBA` y repetir bloques 1–2 (pedir permiso expreso),
  DESPUES de modelar los requisitos nuevos.

## Requisitos nuevos del usuario (07/12/2026) · por analizar contra el modelo
- **Lote vencido sin cierre:** al pasar `fin_prog` sin cierre, el SISTEMA deja el fin ABIERTO (una sola vez, no dia a dia)
  y registra quien cambio la fecha (SISTEMA o persona). Entre el fin programado y el cierre, los m2 se muestran del lote en
  franja ROJA, sin cargarse aun. El supervisor digita fecha y hora reales de cierre → la franja desaparece y el lote se
  queda con los m2 hasta esa hora; lo producido desde ahi (si ya corria el lote siguiente, mismo formato) va al siguiente.
- **Al cerrar, pregunta si sigue el lote del programa:** Si → el siguiente arranca en la fecha real (cambio marcado SISTEMA).
  No → primero ofrece ADELANTAR un lote del programa del mes (lista); si no, ficha tecnica del producto nuevo.
- **Carga de ordenes de mantenimiento** (mientras llega SAP): documento cargado como el programa de produccion; el lector
  clasifica cada orden en ELECTRICA o MECANICA; cada tecnico ve solo sus pendientes. Se deja construido aunque no se use aun.
- Pistas: `ProduccionLotes.adelantado` ya existe; revisar `DECISIONES_CERRADAS.md` antes de proponer.
- **Dudas resueltas el 07/12** → decisiones 101–110 de `DECISIONES_CERRADAS.md` (la 39 reescrita: el modelo ya lee piezas).

## V030 · lote vencido, cierre encadenado y órdenes SAP (07/12/2026, escrita, SIN aplicar ni probar)
- `database/migrations/V030__lote_vencido_cierre_encadenado_ordenes_sap.sql` y `database/scripts/28_revertir_V030.sql`.
- `ProduccionLotes` + `inicio_vigente`, `fin_vigente`, `inicio_real`, `fin_real`, `fin_abierto_en`, `origen_lote`
  (`inicio_prog`/`fin_prog` = plan original). Nuevas: `ProduccionLoteFechas` (inmutable; origen SISTEMA·PERSONA·MINADO,
  fuente DIGITADO·DETECTADO), `ProduccionLoteMes` (lote por mes calendario), `CargasOrdenesMant` (Excel SAP).
  `IntervencionesMantenimiento` + `especialidad`, `carga_id`, `fecha_programada`, `fecha_ultima_sap`; origen `ARCHIVO`;
  `numero_sap` único (no se crea si hay repetidos). Tramos: fuente `CIERRE`.
- Procedimientos pendientes (siguiente conversación):
  - `sp_vx_lotes_vencer` (vuelta de 5 min; sella `fin_abierto_en` una vez + fila FIN_ABIERTO SISTEMA).
  - `sp_vx_produccion_lote_cerrar` (cambia): solo DIRECTOR_PRODUCCION y ADMINISTRADOR; `@fin_real`, `@fuente`; cierra el
    tramo abierto en `@fin_real`; si `@fin_real` < ahora, devuelve lo leído desde `@fin_real` para el lote siguiente.
  - `sp_vx_lote_siguiente_elegir` (@modo SIGUE | ADELANTAR @lote_id | NUEVO @producto/@formato): arranca B con
    `inicio_real` = `A.fin_real`, abre su tramo (fuente CIERRE), reprograma vigentes (SISTEMA) y escribe `ProduccionLoteFechas`.
  - Vista de franja roja (lote EN_PROCESO con ahora > `COALESCE(fin_vigente, fin_prog)`) y m² parciales = piezas × área.
  - `ProduccionLoteMes` desde `sp_vx_cierre_mes_archivar` antes de la purga.
  - `sp_vx_ordenes_cargar` (BORRADOR, mapeo de columnas, «ELECTR»/«MECAN», falta obligatoria → error con su nombre),
    `sp_vx_orden_clasificar`, `sp_vx_ordenes_confirmar`, `sp_vx_ordenes_pendientes` (por especialidad del usuario) y aviso
    en Bandeja si `fecha_ultima_sap` difiere > `PREVENTIVO_TOLERANCIA_DIAS` de la última orden cerrada.
  - Acciones de `AuditoriaAcciones` de lo anterior; pruebas `tests/S3_V030_*.sql` en `BEGIN TRAN … ROLLBACK`.
- El guion del bloque 2 debe usar las columnas nuevas (vigentes/reales, `ProduccionLoteFechas` con origen MINADO e
  instante simulado) antes de repetirse.

## V030 · procedimientos y pruebas (07/12/2026, tarde, sin commit)
- Hecho con 2 implementadores Sonnet (lotes; órdenes SAP) y revisión Opus. `VERTEX_PRUEBA` **recreada** desde
  `VERTEX_PRUEBA-S2-etapa1-vacia.bak` → V017–V030 → 140 `R__` → pruebas en base limpia, **todas 0 FALLO**:
  S2_A 89, S2_B 40, S2_C 87, S2_D 60, S3_V030_A 50, S3_V030_B 34. Guion: `database/scripts/rehacer_VERTEX_PRUEBA.sh` (en el servidor `/root/s3r`).
- Luego bloques 1 y 2 minados de nuevo: 78/78 y 28/28 (2 chequeos V030 nuevos), repetidos sin duplicar. El NO CONFORME
  del bloque 2 queda resuelto en (1) y (2); (3) se cubre con `ProduccionLoteFechas` (origen MINADO, dec. 105).
- Nuevos: `R__sp_vx_{lotes_vencer,lote_siguiente_elegir,ordenes_cargar,orden_clasificar,ordenes_confirmar,ordenes_pendientes}`,
  `R__vw_vx_lotes_franja_roja` (`vw_LotesFranjaRoja`), `tests/S3_V030_{A_lotes,B_ordenes}_pruebas.sql`.
- Cambiados: `sp_vx_produccion_lote_cerrar` (`@fin_real`, `@fuente`; sella el tramo abierto con fuente CIERRE; 4.º resultado =
  lo leído desde `@fin_real`), `sp_vx_cierre_mes_archivar` (llena `ProduccionLoteMes`, prorrateo por tiempo, tarifa UNICA),
  `sp_vx_produccion_horas_confirmar` (la vuelta de 5 min llama a `sp_vx_lotes_vencer`; el backend no cambia).
- Correcciones: V030 §6 quita `CK_ProdTramos_{inicio,fin}_fte` de V015 (impedían CIERRE); §7 acciones de auditoría; §8
  `equipo_id` NULL en órdenes y tipo `CRUCE_SAP` en `CambiosEstado` (aviso de Bandeja). Reversa 28 al día.
  `@desde` de bloque 1 (`caja_activar`, `inversor_asignar_toma`, `nodo_asignar_caja`, `sonda_asignar`): se comparaba el valor
  redondeado a ms con la hora y daba «futuro» (7 fallos de S2_A). `fn_vx_produccion_tramo_ceros`: el CERO doble contaba dos
  veces corriente, piezas y kWh (ahora energía por toma y corriente/piezas una vez).
- Especialidad por rol: `ADMINISTRADOR` e `ING_MANTENIMIENTO` todo; `*_ELECTRICO` eléctricas; `*_MECANICO` mecánicas.
- Usuario (07/12): la especialidad por rol se deja; lo que ve cada rol lo marca el administrador en la pantalla de permisos
  (al construirla, la especialidad de órdenes debe ser configurable por rol, no fija en el procedimiento). El aviso `CRUCE_SAP`
  en el frontend llega con la pantalla de Bandeja del C3 (sprint posterior, no ahora). Pruebas S2_* adaptadas para correr
  también sobre la base minada (línea, caja y tomas propias; meses de 2025; correos únicos): 0 FALLO en base limpia y en
  minada (S2_A 89, S2_B 40, S2_C 87, S2_D 60, S3_A 50, S3_B 34). Defecto real corregido: `sp_vx_cambios_estado_detectar`
  fallaba (PK de `#v`) con un CERO doble en 2 tomas; toma una fila por CERO (la toma abierta más antigua).

## S3 · bloque 3 · lecturas de 5 min de julio (07/12/2026, sin commit, pendiente de verificación independiente)
- `database/scripts/minado_S3_bloque3.sh` (rango por argumentos, `IDEMP=1` fuerza reenvío; los días se corren en orden porque la
  referencia se arrastra) y `verificar_S3_bloque3.sql` (23 chequeos); en el servidor `/root/s3b3`. Solo procedimientos normales:
  `sp_vx_codigo_falla_guardar`, `sp_vx_umbral_inversor_guardar`, `sp_vx_punto_acceso_guardar`, `sp_vx_captura_lote_recibir`
  (formato B, `SIMULADA`), `sp_vx_sesiones_revisar`, `sp_vx_evento_inversor_clasificar`. Día de Colombia (05:05–05:00 UTC),
  semilla 20260701 (SHA2-256), 11 huecos documentados para el bloque 4.
- **Qué se mina y de dónde sale** (todo lo no listado es ruido de simulación sin significado de negocio):
  - Marcha solo con línea ACTIVA y lote; motores de 440 V; factor de potencia y corriente programada de la placa (si faltan,
    el guion aborta: no se inventan). Contadores = suma exacta de las ventanas.
  - Cambio de frecuencia: 0–3 por toma-día en marcha, saltos 0,8–5 Hz, 40–58 Hz, referencia conservada al parar, **sin relación
    con lotes ni horas**. El sistema solo registra el movimiento; no infiere causas. `frec_cambios` = cambios de la ventana.
  - Origen del cambio: siempre `DESCONOCIDO` (decisión 45; si el GA500 distingue botones/PLC se sabrá con la captura real).
  - Motivo (supuesto de demo, decisión 28; editable en Bandeja por quien sea y cuando sea, decisión 43): ~60 % de los cambios,
    uniforme entre los valores activos de `MOTIVO_OPERARIO` (catálogo ampliable por el administrador).
  - `anomalia_idx_m` = NULL hasta tener línea base (diccionario).
  - Códigos GA500 del manual *GA500 Technical Reference* SIEPC71061752B: fallas (registro 0080, tabla 6.14) oC = 7, oH1 = 10,
    oL1 = 11; alarmas (007F, tabla 6.15) oH2 = 4, CALL = 22; bits del 0021 (tabla 6.12) oC 0, oH1 3, oL1 9. Los códigos son
    editables por modelo de inversor (`sp_vx_codigo_falla_guardar`); falta comprobar la pantalla de la consola.
  - Umbral SOBRECARGA_TERMICA del GA500 = 100 % (U4-16 en 0,1 % del nivel de detección oL1: 100 % = disparo), decisión del usuario.
  - Red (supuesto de demo, decisión del usuario): AP-1 (lado MECÁNICO, L1/L2/L6, BSSID 02A0B1000001, canal 1) y AP-2 (lado
    OPUESTO, L3/L4/L5, 02A0B1000002, canal 6); cada nodo reporta el de su lado. RSSI, reconexiones, segundos sin red, uptime y
    huecos sirven para evaluar la señal de la planta (pantalla «Red y nodos», S4).
  - Eventos sembrados a propósito: 5 FALLA (con REARME), 7 ALARMA, 3 SOBRECARGA (115 %), 3 episodios de temperatura > 65 °C.
    El verificador exige que el sistema detecte exactamente esos (no define qué es anomalía).
- **Corrida (07/12, 23:30–23:49 UTC, con permiso):** `/root/s3r/cadena3.sh` = recrear `VERTEX_PRUEBA` + pruebas (S2_A 89/0,
  S2_B 40/0, S2_D 60/0, S3_V030 rc 0) + bloque 1 (78/0) + bloque 2 (28/0) + bloque 3. Logs `rehacer_4.log`, `nohup_b{1,2}_4.log`,
  `/root/s3b3/nohup_b3_4.log`. Bloque 3: **23 OK / 0 FALLO**. Cifras: 749.753 lecturas de inversor, 535.536 de nodo, 1.860 lotes,
  923 ARRANQUE, 2.222 CAMBIO_FRECUENCIA (1.339 con motivo, 60,3 %: VISCOSIDAD 335, GRAMAJE 313, CAMBIO_PRODUCTO 359, OTRO 332),
  936 sesiones, FALLA 5, REARME 5, ALARMA 7, SOBRECARGA 3.
- Verificador escrito por el agente auditor (no minó ni corrigió el guion); el guion lo corrigió el orquestador. Las ALARMA quedan
  sin `fin` (el procedimiento no las cierra; tenerlo en cuenta en el bloque 4). Limitación del catálogo: clave (modelo, sigla),
  así que una sigla no puede ser falla y alarma a la vez (el GA500 tiene oL1 en ambos registros: 11 y 23); revisar en el bloque 4.
- `exportarLinea` (medido con la primera corrida de julio, `/root/s3b3/medir`, fuera de `/opt/vertex`): líneas 5–10 s y
  0,9–1,5 MB; planta 532 mil filas, 5,7 MB, 17 s; total 62 s; pico de memoria 1 GB (carga cada tabla entera).
- **Agente B · verificación independiente (08/12/2026, Opus, solo SELECT): CONFORMIDAD NO.**
  - OK: todas las cifras; nada fuera de 01/07 05:05 – 01/08 05:00 UTC; marcha solo con línea ACTIVA y lote; 440 V; contadores
    exactos; reglas de frecuencia (0–3 por toma-día, saltos de 0,8–5 Hz, 40–58 Hz, sin cambios en paro); origen DESCONOCIDO;
    anomalía NULL; códigos GA500 y umbral de 100 %; AP-1/AP-2 por lado; exactamente los 11 huecos documentados.
  - **FALLO:** en los 24 CEROS dobles, el guion toma el factor de potencia del motor con menor `funcion_motor_id` del equipo y
    no el de `TomaInversorHistorial.motor_id`. Por eso 136.904 de 454.684 ventanas en marcha tienen una potencia incoherente.
  - Verificador complaciente:
    - el chequeo 14 acepta fp 0,60–0,85 y no tiene piso de 1,10 para el pico de arranque;
    - el 13 no exige que la referencia se conserve en paro;
    - el 3 compara la lista de huecos consigo misma;
    - el 15 y el 22 usan `>= 1`, y el 6, el 11 y el 13 tienen umbrales holgados;
    - no cubre BSSID, canal y lado, rangos del nodo, uptime, datos fuera de julio ni conteos exactos.
  - Observaciones (no son fallos):
    - las 7 ALARMA quedan sin `fin`;
    - hay 144 reinicios sin `causa_reinicio`;
    - el nodo no deja rastro tras un hueco (reconexiones, `seg_sin_red` y cola en 0, y uptime continuo).

## Siguiente conversación (08/12/2026) · replantear el orden: julio completo y visible antes de minar más meses
- Hecho: bloque 3 de julio con conformidad del agente B y commit `146974b` (sin push).
- **Decisión del usuario (08/12):** antes de minar agosto a noviembre (S5), julio tiene que estar COMPLETO y VISIBLE en las
  pestañas del boceto C3 aprobado dentro de la app real, y el usuario lo prueba. Con su conformidad se minan los demás meses.
  El cierre y la compilación del mes (O2, archivos por línea con SHA-256, copias, purga) los hace el usuario desde la consola
  de administración, no el orquestador con guiones.
- Boceto de referencia: http://localhost:5191/C3_unificado/boceto_trabajo.html#/0 (= `boceto_C3/boceto_C3_trabajo.html`,
  455.899 bytes; aprobado fijo `boceto_C3_aprobado_04dic.html`). Tiene 9 pestañas (Dashboard, Planta, Equipos, Bandeja,
  Mantenimiento, Producción, Energía y costos, Red y nodos, Administración) con datos de ejemplo escritos en el HTML (1 `fetch`).
- Situación (08/12):
  - `apps/frontend` no tiene esas pestañas.
  - En el backend solo `cambios-estado` y `retencion` leen las tablas nuevas (`LecturasInversor`, `LecturasNodo`,
    `EventosInversor`, `SesionesMarcha`).
  - De julio faltan los bloques 4 (interrupciones, paros, indicios), 5 (mantenimiento) y 6 (producción y contadores).
  - El Gantt (`gantt/README.md`) ponía S4 y S6–S10 después de S5.
- Tareas de la próxima conversación:
  1. Replantear los sprints en este `ESTADO.md` y en `gantt/README.md`:
     - S3 = julio con los bloques 4–6;
     - sprint nuevo: pestañas C3 en `apps/frontend/src/modules/<módulo>` y backend en `apps/backend/src/domains/<dominio>`,
       sobre `VERTEX_PRUEBA` (`backend-tunel` del `.claude/launch.json`);
     - consola de cierre y compilación del mes;
     - prueba de conformidad del usuario en `localhost:5173`;
     - solo entonces S5.
  2. Inventario por pestaña con un agente Sonnet en solo lectura (~60–80 k): datos que muestra el boceto → tabla o
     procedimiento que los tiene → endpoint del backend existente → qué falta (incluye lo que depende de los bloques 4–6).
  3. Proponer el orden de construcción y esperar el «sí».
- Sugerencias del agente B para el bloque 4 (ver bloque 3): chequeo 14 con `@dfp = 24` y motor vigente por instante.

## Boceto C3 · árbol único y selección global (08/12/2026, sin commit)
- Hecho en `boceto_C3/boceto_C3_trabajo.html`; detalle en `boceto_C3/CAMBIOS_boceto_C3_08dic_arbol.md`. Se ve con `boceto-c3`
  (`.claude/launch.json`, puerto 5191). Probado en el navegador: árbol, casillas, aviso, parpadeo, teclas y panel de Energía.
- Decisiones del usuario: un solo árbol en todas las pestañas; casillas CERO y Tramo que se complementan sin depender;
  tramos fijos (el número mayor) con activar, desactivar, agregar o quitar por línea; sin pestañas nuevas («Energía y costos»
  sigue igual; quien no deba ver montos no ve la pestaña); todo equipo con motor e inversor suma a la energía de su línea;
  entrada en Planta sin selección y sin recordar nada; sin buscador; sin pantallas vacías con listas; teclas sin leyenda.
- Pendiente en papel (V031): `Inversores.nodo_id` con vigencia (tramo ↔ nodo ↔ CERO), confirmar `Motores` → equipo, suma de
  energía por todo motor con inversor del equipo vigente en la línea (hoy el sellado de lotes suma solo los CEROS por caja),
  vistas por CERO con la conexión vigente en cada instante (`TomaInversorHistorial`).
- **Replanteo de sprints aprobado («sí», 08/12):** S3 bloques 4–6 → S4 pestañas C3 (frontend y backend sobre `VERTEX_PRUEBA`,
  incluye Red y nodos) → S4b consola de cierre y compilación del mes → conformidad del usuario en `localhost:5173` → S5.
  Registrado en `gantt/README.md`; falta pasarlo al `.gan` en GanttProject y regenerar el `.xml`.
- Sigue pendiente el «sí» al agente del inventario por pestaña (Sonnet, solo lectura, ~60–80 k) y la V031 en papel.

## Siguiente conversación (09/12/2026) · inventario por pestaña y Gantt
- Hecho el 08/12: boceto C3 aprobado (commit `2716a05`, sin push) y replanteo de sprints aprobado («sí»): S3 bloques 4–6 →
  S4 pestañas C3 → S4b consola de cierre → conformidad → S5. Registrado en este archivo, `gantt/README.md` y `CLAUDE.md` raíz
  (esos tres cambios **sin commit**: van con el próximo «aprobado»).
- Tareas:
  1. Inventario por pestaña (el usuario pidió hacerlo): un agente Sonnet en solo lectura, ~60–80 k, informe ≤ 15 líneas por
     pestaña: datos que muestra `boceto_C3/boceto_C3_trabajo.html` → tabla o procedimiento que los tiene (F05, V017–V030) →
     endpoint del backend existente (`apps/backend/src/domains`) → qué falta (incluye lo que depende de los bloques 4–6 y la V031).
  2. Con el inventario, proponer el orden de construcción de S4 y estimar sesiones de S3–S5; esperar el «sí».
  3. Pasar el replanteo a `gantt/F07_cronograma.gan` (GanttProject 3.3) y regenerar el `.xml` (o dejar instrucciones si no se puede editar a mano con seguridad).
- Archivos a leer: este `ESTADO.md` (esta sección y «Siguiente conversación (08/12/2026) · replantear el orden»), `gantt/README.md`.
- Aún pendiente en papel: V031 (sección «Boceto C3 · árbol único y selección global»).
- Servidor del boceto: `boceto-c3` ya corre en el puerto 5191 (no arrancar otro: cae en 5192 y no sirve).

## Inventario por pestaña y plan de S3–S5 (08/12/2026, «sí»)
- Inventario hecho por un agente Sonnet en solo lectura (~106 k tokens). Abreviaturas: LI5/LN5 = `LecturasInversor5min`/`LecturasNodo5min`, SM = `SesionesMarcha`, EI = `EventosInversor`, CE = `CambiosEstado`, TIH = `TomaInversorHistorial`.
  - **Lo que ya existe:**
    - `/api/produccion`: lotes, programa, programa/validar, acción de lote, m² por tramo, config.
    - `/api/admin`: árbol, distribución, cajas, nodos, inversores, sondas, espacio, compilaciones, auditoría, cambios de estado (casi todo exige rol admin).
    - `/api/identity`: usuarios y roles.
    - `/api/equipos`: lee el **modelo viejo** (`fn_vx_lecturas_equipo`), no LI5/LN5.
    - Vistas ya creadas: `vw_Bandeja`, `vw_CicloEquipo`, `vw_CostoOportunidad`, `vw_EnergiaProductoLinea`, `vw_EquipoLugarVigente`, `vw_IntervalosFuncionamiento`.
  - El boceto tiene una **10.ª vista, «Gráficas»** (series por ámbito, `GraficasGuardadas`). Existe `sp_vx_grafica_guardar`; falta el sp de series.
  - **Piezas comunes que faltan:**
    - Árbol de lectura para todos los roles, con estado, lote, RSSI y casillas CERO/Tramo.
    - Selección global.
    - Permisos por pestaña (`PermisosPestana`, `sp_vx_permisos_pestana_guardar`) y `VER_COSTOS` en el backend.
    - Contrato de series sobre LI5/LN5 por CERO, línea y nodo, con SM y EI.
  - **Tamaño y dependencias por pestaña:**

    | Pestaña | Tamaño | Depende de |
    |---|---|---|
    | Dashboard | L | V031 (T1/T2 por TIH), bloque 4 (marcas) |
    | Planta | L | bloque 5 (fuera de línea), V031 |
    | Equipos | L | bloque 4 (SM/EI), bloque 5 (vida del equipo), V031 (Motores→equipo) |
    | Bandeja | L | bloque 4, bloque 6 (costo) |
    | Mantenimiento | M-L | bloque 5 completo, bloque 4 (horas por SM); sp de órdenes sin ruta HTTP |
    | Producción | M | bloque 6 (kWh/m², contadores); la mejor cubierta |
    | Energía y costos | M-L | V031 (energía por todo motor con inversor), bloques 4, 5 y 6 |
    | Red y nodos | M | V031 (`Inversores.nodo_id`), bloque 4 (cortes y bajones) |
    | Administración | M | casi cubierta; faltan PUT de permisos, modelos de inversor y la ruta de ~50 tablas por sector |
    | Gráficas | M-L | sp de series por ámbito |
- **Plan aprobado** (las sesiones son de referencia documental; el único límite real son los créditos):
  - S3: V031 (papel, migración, sellado) → bloque 4 → bloque 5 → bloque 6. Son 7 sesiones.
  - S4 (22 sesiones): piezas comunes 3 · Administración 2 · Producción 2 · Dashboard 2 · Equipos + Gráficas 3 · Planta 2 · Red y nodos 1,5 · Bandeja 2 · Mantenimiento 2 · Energía y costos 2.
  - S4b: consola de cierre, 2 sesiones.
  - Conformidad del usuario con julio en `localhost:5173`.
  - Paso a producción, 1 sesión. Antes se verifica que el respaldo de `VERTEX_DEMO` existe en el servidor; Drive, correo y USB los confirma el usuario. Julio reemplaza `VERTEX_DEMO`, el código nuevo se despliega a la vez y julio queda **sin compilar**.
  - S5: agosto a noviembre mes a mes, 6 sesiones.
  - S7, S8 y S10 bajan a 1 sesión cada uno (sus pantallas entran en S4). S11 queda en 1 (revisión final; el volcado ya es mensual).
- **Ciclo de S5 por mes M:**
  1. Minar M en `VERTEX_PRUEBA` partiendo de M−1, y verificar.
  2. El usuario prueba M y revisa el empalme M−1→M.
  3. Subir M a `VERTEX_DEMO`.
  4. Un agente que no minó prueba el empalme M−1→M **en el servidor**.
  5. El usuario compila M−1 desde la consola en `VERTEX_DEMO`.
  6. Borrar M−1 de `VERTEX_PRUEBA`.
  - Se mina hasta noviembre. Noviembre queda sin compilar hasta que entren datos reales (S14).
- Gantt: `gantt/F07_cronograma.gan` editado a mano (XML válido; tareas nuevas 33 S4b, 34 conformidad, 35 paso a producción) y `gantt/README.md` actualizado. **Pendiente del usuario:** abrir el `.gan` en GanttProject para que recalcule las fechas y exportar el `.xml`.

## S3 · V031 escrita (09/12/2026, «sí» al papel; SIN aplicar ni probar, sin commit)
- Decisión 82 reescrita en `DECISIONES_CERRADAS.md` (inversor de tramo con punto en la caja más cercana; sin lecturas en la demo).
- `database/migrations/V031__inversor_nodo_energia_linea_conexion_vigente.sql`: FK `TomaInversorHistorial.equipo_id` → `Equipos`
  (verifica; ya lo era tras el renombre de V018); `kwh_otros` en `ProduccionTramos`, `ProduccionLoteCierre`, `ProduccionLoteMes`
  y `ResumenMensualLinea`; `TR_ProdTramos_inalterable` + `kwh_otros`; `vw_EnergiaProductoLinea` + `kwh_otros` y `kwh_total`.
- R__ nuevos: `R__fn_vx_motor_vigente.sql`, `R__fn_vx_energia_linea.sql`, `R__fn_vx_conexion_en.sql` (con `vw_NodoEquiposVigente`),
  `R__fn_vx_lecturas_cero.sql`. Las funciones van como R__ (convención del proyecto), no dentro de la migración.
- R__ que cambian: `sp_vx_inversor_asignar_toma` (cualquier equipo), `sp_vx_estados_recalcular` (sin la vista `EquiposCero`),
  `fn_vx_produccion_tramo_ceros` y `sp_vx_produccion_horas_confirmar` (**solo CEROS**: sin este filtro, al dar punto a los tramos
  se habrían contado como CEROS en el sello y en la hora real; el sello guarda `kwh_otros` y lo mete en el hash),
  `sp_vx_produccion_lote_cerrar` (`kwh_otros`; la lectura posterior a `fin_real` separa CEROS y otros), `sp_vx_cierre_mes_archivar`
  (`kwh_otros` prorrateado; `costo_energia` = (kwh + kwh_otros) × tarifa) y `sp_vx_compilacion_mensual` (`kwh_ceros` y
  `ceros_distintos` solo CERO; `kwh_otros` el resto).
- `TR_LectInv_EstadoPendiente` (V020) no filtraba por CERO: no cambia (corregido en el papel).
- Reversa: `29_revertir_V031.sql` escrita y luego borrada el 09/12 (dec. 112: sin reversas con datos minados).
- Pruebas: `database/tests/S3_V031_conexion_energia_pruebas.sql` (10 chequeos en 7 casos, `BEGIN TRAN … ROLLBACK`; el 6b solo corre
  si la base tiene un tramo sellado).
- Pendiente: tabla «Cambios por fase» de `database/CLAUDE.md`; chequeos del punto 2 en el verificador (los escribe otro agente:
  separación minero/verificador).

## Siguiente conversación (09/12/2026) · revisar la V031 contra «cada equipo es independiente» (SOLO LECTURA Y RESPUESTA)
**Aclaración del usuario (09/12, textual en lo esencial):** cada equipo es independiente. Cada equipo toma de un inversor y ese
inversor va a un nodo; un nodo puede tener 1 CERO, 2 CEROS o 3 tramos (ya existe el listado de cuántas señales abarca cada ESP32).
Los tramos nunca debieron «sumar como CEROS». En la tabla de **costos de energía** el usuario **selecciona cada equipo** para que
sume al **costo del producto** o al **costo mensual**. Por ahora solo se minan los CEROS, pero al **agregar cualquier equipo** deben
habilitarse para él todas las consultas y acciones: mantenimiento, consumo eléctrico por lote, consumo por mes y estados, igual
que a un CERO. El usuario está molesto: 5 conversaciones solo leyendo; quiere que la siguiente responda y la que sigue avance.

**Qué hizo la V031 escrita (sin aplicar, sin commit):** separa la energía en dos cifras, `kwh`/`kwh_ceros` (CEROS) y `kwh_otros`
(todo lo demás junto). Eso **no** cumple la selección por equipo: agrupa los no-CERO en una sola cifra. El filtro «solo CERO» que se
puso en `fn_vx_produccion_tramo_ceros` y `horas_confirmar` corrige un defecto del código viejo (contaba todo equipo de la caja como
CERO), pero tampoco es por equipo.

**Tarea de la siguiente conversación (no escribir código ni tocar la base):** responder al usuario, corto:
1. ¿Con la inserción actual (tabla ancha `LecturasInversor5min` por `equipo_num` y toma; `ResumenMensualEquipo` por equipo;
   `TomaInversorHistorial` con vigencias) se puede calcular el costo por producto (lote) y por mes **con la selección de equipos**
   del usuario? Qué falta (p. ej. tabla de selección equipo → suma al costo, sello del tramo por equipo en vez de `kwh_otros`).
2. Lista de lo que debe habilitarse al agregar un equipo (mantenimiento, consumo por lote y por mes, estados) y dónde ya está o falta.
3. Cómo queda la V031: qué se conserva (funciones de conexión vigente, motor vigente, `asignar_toma` y `estados_recalcular` para todo
   equipo) y qué se cambia (`kwh_otros` → detalle por equipo). Pedir «sí» antes de reescribir.
**Leer solo (buscar y leer rangos, no archivos enteros):** esta sección; «S3 · V031 escrita» (arriba); `DECISIONES_CERRADAS.md`
(buscar «Energía y costos», «costo», «48», «82»); `boceto_C3/CAMBIOS_boceto_C3_08dic_arbol.md` y `conciliacion_C3_F05_F06.md`
(buscar «Energía y costos»); sección «Inventario por pestaña» de este ESTADO; `migraciones_en_papel.md` sección «## V031» y
«## V028» (medidores, precios y costos). Si hace falta el esquema: `fn_vx_energia_linea` y `R__sp_vx_compilacion_mensual.sql`
l.95–155 y 309–330. No leer el proyecto entero: no hace falta.

**Respuesta dada y acordada (09/12, «sí»):** decisión 111 en `DECISIONES_CERRADAS.md` (y 82 ajustada).
- Energía por equipo, suma por casillas en pantalla (no se guarda la selección; sin tabla equipo → costo producto/mensual).
- Falta en la base: **sello lote × equipo** (kWh, marcha) al cerrar el lote (la purga mensual saca las lecturas de 5 min);
  `fn_vx_lecturas_cero` → `fn_vx_lecturas_equipo`; revisar el **enlace sonda ↔ equipo** (si falta, agregarlo).
- Se quita `kwh_otros` de las 4 tablas, del trigger y de la vista; `ResumenMensualLinea` guarda solo lo de CEROS (dec. 48) y el
  total por equipo sale de `ResumenMensualEquipo`.

## S3 · V031 reescrita por equipo (09/12/2026, dec. 111; SIN aplicar ni probar, sin commit)
- Papel: `migraciones_en_papel.md` «## V031» reescrita. `kwh_otros` fuera de todo (migración, trigger, vista y 4 R__).
- Migración: FK `TomaInversorHistorial.equipo_id` → `Equipos`; verifica que `AsignacionSondaCero.equipo_id` → `Equipos` (el enlace
  sonda ↔ equipo **ya existía**, sin columna nueva); tabla nueva **`ProduccionLoteEquipo`** (lote × mes × equipo: kWh, seg_marcha,
  arranques, ventanas, origen, sellado_en, hash; PK lote+mes+equipo; `TR_ProdLoteEq_inalterable` INSTEAD OF UPDATE, DELETE → 50400).
  `TR_ProdTramos_inalterable` y `vw_EnergiaProductoLinea` ya no cambian.
- Funciones: `fn_vx_energia_linea` (+ `arranques`, `linea_id`; una fila por equipo), `fn_vx_lecturas_equipo_conexion` (renombrada desde
  `fn_vx_lecturas_cero`; `fn_vx_lecturas_equipo` ya existía en S2 con otro contrato y no se toca), nueva `R__fn_vx_lote_equipo_mes.sql` (corta los tramos del lote por
  mes calendario, **corte exacto, sin prorrateo**). Sin cambio: `fn_vx_motor_vigente`, `fn_vx_conexion_en`, `vw_NodoEquiposVigente`.
- R__: `cierre_mes_archivar` sella el mes (origen `CIERRE_MES`, antes de la purga, también lotes abiertos); `lote_cerrar` sella los
  meses no archivados (`CIERRE_LOTE`) y su lectura posterior a `@fin_real` cuenta solo CEROS; `horas_confirmar`, `tramo_ceros` y
  `compilacion_mensual` quedan con el filtro «solo CERO» sin `kwh_otros`; `asignar_toma` y `estados_recalcular` sin cambio.
  `cierre_mes_archivar` y `lote_cerrar` se restauraron de git antes de editarlos (finales de línea pasados a LF).
- Sin reversa (dec. 112, 09/12: no se escriben ni corren reversas mientras los datos sean minados; `29_revertir_V031.sql` borrado).
  Pruebas `S3_V031_conexion_energia_pruebas.sql` reescritas (4: energía del tramo en su fila;
  6a–6d: sin `kwh_otros`, lote que cruza junio→julio, sello inalterable, cierres que sellan; el 6b/6c solo corre si hay productos y formatos).
- Decisión de diseño a confirmar al aprobar: el sello es por **mes calendario exacto** (no prorrateado como `ProduccionLoteMes`) y
  solo guarda equipos **con lecturas** (`ventanas > 0`).

## S3 · V031 aplicada y probada en VERTEX_PRUEBA (08/12/2026, 23:45 UTC, «sí»; sin commit)
- Usuario aprueba el diseño: sello por **mes calendario exacto** y solo equipos **con lecturas** (`ventanas > 0`).
- Aplicada sobre la base **minada** actual (sin recrear; bloques 1–3 intactos): V031 registrada en `schema_migrations` + 12 R__
  tocados, 0 fallos en la 1.ª pasada. Carpeta del servidor `/root/s3v031` (guion `v031.sh`, salidas `out_*.txt`). Sin reversa (dec. 112).
- Pruebas, 0 FALLO: S3_V031 12/0, S2_A 89, S2_B 40, S2_C 87, S2_D 60, S3_V030_A 50, S3_V030_B 34.
- Corregido en la corrida: (1) prueba 6c de S3_V031: el `THROW` del trigger condena la transacción (3930 en el `SAVE TRANSACTION`);
  ahora va en un lote aparte, una transacción por intento, sobre un lote y equipo existentes (mes 2000-01). (2) Defecto previo, no de
  la V031: `sp_vx_interrupciones_revisar` desbordaba (517) sin `INTERRUPCIONES_REVISADO_HASTA` y con `LecturasNodo5min` (bloque 3):
  `@ini` = 0001-01-01 menos 1 día. Ahora parte de 0001-01-02.
- Queda en la base la función vieja `fn_vx_lecturas_cero` (renombrada en el repo; nadie la usa). Se quita al recrear `VERTEX_PRUEBA`.

## S3 · bloque 1b tras la V031 (09/12/2026, «sí»; sin commit)
- `database/scripts/minado_S3_bloque1b.sh` (servidor `/root/s3b1b`), solo `sp_vx_*`, idempotente (2.ª corrida: 0 cambios):
  - `TramosLinea.activo` como el boceto C3: 106 activos (L1 20, L2 18, L3 16, L4 20, L5 14, L6 18), 14 inactivos.
  - Puntos 3 y 4 en las 60 cajas (tramo Tnn → caja `Lx-Cyy`, yy = ceil(nn/2); impar 3, par 4; guardamotor 1,6–2,5 A): 240 puntos.
  - Los 120 inversores de tramo (también los de tramos inactivos) en su punto desde 01/07 00:00 UTC, con equipo `MT-nnn` y motor.
- Verificador aparte (agente Sonnet): `verificar_S3_bloque1b.sql` 39/0, CONFORME. `verificar_S3_bloque1.sql` ajustado en 9 chequeos
  (cuenta solo puntos 1–2 e inversores de CERO; «tramos sin toma» espera 0): 77/1. El fallo restante es previo, del bloque 3
  («LecturasInversor5min sin lecturas» espera 0); queda pendiente actualizar ese chequeo.
- Decisión del usuario (09/12): **no se sella ni se cierra nada ahora**. El sello de julio se revisa solo después de minar julio y
  agosto; luego: verificar julio → comprimir → a la nube, y en el servidor quedan solo los eventos.

## S3 · bloque 4 · minado de julio (09/12/2026, «sí»; sin commit, sin verificador todavía)
- **Bloque 3 ampliado** con las señales que necesita el bloque 4 (`scripts/minado_S3_bloque3.sh`, cabecera «SEÑALES PARA EL BLOQUE 4»):
  - huecos de nodo con tipo y causa de reinicio: S sin evidencia (3); E energía de caja POWERON/BROWNOUT (6); N falla de nodo PANIC/WDT (2);
  - corte de planta: 23/07 15:00–15:35 (P);
  - red local: L2-C05 y L4-C08, ventanas reenviadas 12 min tarde;
  - 4 escenarios de sedimentación (tipo D), con pico de arranque 4,00× (era 3,00×; ver los pendientes);
  - bajones: 3 de toma, 1 de caja y 1 de línea, con bus DC al 72 %;
  - 10 huérfanas: tomas con inversor y sin CERO, emparejadas con los 10 CERO Disponibles, con el fp y la corriente de placa de su motor;
  - fp por instante, del motor vigente (`desde <= t < hasta`), y `causa_reinicio` en el JSON del nodo.
- **Bloque 4 nuevo** (`scripts/minado_S3_bloque4.sh`, en `/root/s3b4`), siempre por procedimientos normales:
  - Pasos, en este orden:
    1. derivar: `sp_vx_interrupciones_revisar` de julio y `sp_vx_cambios_estado_detectar`;
    2. huérfanas: k 1–5 ASOCIAR, k 6 PRUEBA_PENDIENTE, k 7 DESCARTAR, k 8–10 pendientes;
    3. `sp_vx_paros_revisar` día a día;
    4. Bandeja para el resto.
  - Interrupciones: todas resueltas salvo la última ENERGIA_CAJA y las SIN_DATOS.
  - Bajones: todos resueltos menos el último.
  - Paros:
    - sedimentación: k 1–2 SEDIMENTACION, k 3 FALLA_MECANICA, k 4 pendiente;
    - eléctricos: k 1–3 SOSPECHA_DEFECTO con desenlace A/B/C, el resto FALLA_ELECTRICA;
    - otros: confirmados con la sugerencia el 60 %, descartados el 3 %.
  - `IDEMP=1` repite todo y compara los conteos.
- **Orden de la cadena**: rehacer → b1 → b2 → reaplicar procedimientos → b3 → **b1b** → b4. El 1b va después del 3: si va antes, el 3 cuenta más
  de 84 tomas con equipo y aborta.
  - `/root/s3r/reaplicar_procs.sh` hace falta porque `minado_S3_bloque1.sh` aplica copias viejas de 7 procedimientos (anteriores a la V031).
    Ya se reemplazaron por las actuales en `/root/s3b1`.
- **Cadena 7** (`/root/s3r/cadena7.sh`, registros `*_7.log`): todo RC=0.
  - b3: 1.014 sesiones, 3.250 eventos, 317 MB usados.
  - b1b: 106 tramos activos, 240 puntos, 120 inversores.
  - b4: interrupciones 21 (18 resueltas: ENERGIA_CAJA 6, PLANTA 1, FALLA_NODO 2, RED_LOCAL 9, SIN_DATOS 3) · bajones 5 (LINEA 1, TOMA 4) ·
    paros 798 (475 confirmados, 19 descartados) · A/B/C 1/1/1 · huérfanas 5 asociadas, 1 descartada y 1 PRUEBA_PENDIENTE (las 3 sin
    resolver figuran como «pend») · cambios: POSIBLE_SEDIMENTACION 1 y RECALENTAMIENTO 3.
  - **Falló la idempotencia** (+5 paros en la 2.ª corrida). Causa: los paros de los 5 CERO asociados a mano solo salían en la segunda corrida.
    Ya corregido: las huérfanas se resuelven antes de los paros.
  - **Solo 1 sedimentación de 4**: el pico típico promedia los arranques de 1,1 a 1,4× y la razón quedó entre 1,7 y 2,2 (el umbral es 2,0).
    Ya corregido: el pico del escenario D pasa a 4,00×.
- Las dos correcciones están subidas al servidor. `/root/s3r/cadena8.sh` está lista y **sin correr**: la base de `VERTEX_PRUEBA` es la
  de la cadena 7.

## S3 · bloque 4 · cadena 8 y verificadores (09/12/2026, «sí» de corrida y opción A; sin commit, sin sello)
- **Cadena 8**: todo RC=0. `OK idempotencia` (803 paros, 21 interrupciones, 5 bajones). POSIBLE_SEDIMENTACION 4 y RECALENTAMIENTO 3.
- **Decisión (opción A)**: se acepta lo que da el procedimiento y se ajusta siembra/verificador, sin parchar la base.
  - Bajón de caja → TOMA: la regla (≥2 cajas LINEA, ≥2 tomas CAJA, si no TOMA) se cumple; su caja L5-C02 solo tiene 1 toma con CERO.
  - 9 RED_LOCAL (no 2): son 2 reenvíos reales (L2-C05 10/07, L4-C08 25/07) que el bloque 3 siembra con `recibido_en` distinto por ventana
    (+1–6 s) y el procedimiento agrupa por lote: 4 + 5 lotes. Defecto de la siembra, no del procedimiento. Pendiente menor: sembrar un
    solo `recibido_en` por reenvío si se vuelve a minar julio.
- **Verificadores (agente aparte, Sonnet)**: bloque 1 78/0 · 1b 39/0 · 2 28/0 · 3 30/0 (chequeo 14 con `@dfp = 24` y motor por instante) ·
  **bloque 4 nuevo: OK 21, FALLO 1, AVISO 3**.
  - **FALLO**: la interrupción 10 (ENERGIA_CAJA, L2-C09, 28/07) queda resuelta sin `clasificado_por`, causa ni nota: se resolvió por
    arrastre al clasificarse su paro enlazado (18 resueltas, no 17). Decidir: aceptar (arrastre legítimo) o que el procedimiento
    registre quién/cuándo.
  - **AVISO**: 2 de 796 paros no calzan con el hueco entre sesiones (paro 405, toma 71, 16/07: termina ~4 min antes; paro 665, toma 23,
    corte 23/07: 20 min sin paro).
  - Observación: los huecos S y N también dejan sin lecturas de inversor (la cabecera del bloque 3 dice lo contrario); ajustar el texto.
- No se selló ni cerró ningún mes.

## Decisiones del usuario (09/12/2026)
- **Julio conforme con sus pendientes** (interrupción 10, 2 paros, 9 RED_LOCAL por siembra, 3 huérfanas por resolver). No se corrige ni se re-mina.
- **Regla de sonda desde agosto**: sin sonda, la lectura no se asigna a ningún equipo (hoy `sp_vx_captura_lote_recibir` usa el equipo vigente de
  la toma y `sp_vx_sesiones_revisar` busca un CERO por ventana de tiempo: ambos se cambian). Va a huérfanas, enciende la alarma de la caja
  indicando el inversor 1 o 2, y se re-atribuye sola cuando la sonda identifica el equipo. El minado de julio no manda `sonda_rom`; el de
  agosto sí. Detalle en `docs/PROMPT_MAESTRO.md` §6.
- Sin ciclos de reversa; la reversión se hace una sola vez, al final. Prompt maestro en `docs/PROMPT_MAESTRO.md`.

## S3 · regla de sonda (V032) y minado de agosto (10/12/2026, «sí» y «conforme»; sin commit)
- **Regla de sonda (V032, solo `VERTEX_PRUEBA`)**: `sp_vx_captura_lote_recibir` asigna equipo SOLO por `sonda_rom` (cualquier equipo, no solo
  CEROS); `sp_vx_sesiones_revisar` ya no busca CERO por historial (`asignadas_por_historial` siempre 0; `SESION_VENTANA_SONDA_MIN` sin uso).
  Nuevo `sp_vx_huerfanas_reatribuir` (automático desde la captura al volver la sonda; sin parámetros revisa todo, sirve para la Bandeja):
  pasa ventanas, eventos y sesiones HUERFANA sin causa / ABIERTA al equipo, sin cruzar otro equipo ni cambio de inversor; no toca
  ASOCIADA_A_MANO ni DESCARTADA. Tabla `AvisosLecturasSinIdentificar` (caja × inversor, ACTIVO/RESUELTO), tipo LECTURAS_SIN_IDENTIFICAR en
  `vw_Bandeja` (tipo VARCHAR(30)), vista `vw_AlarmaLecturasSinIdentificar`. Reversa `scripts/29_revertir_V032.sql` (no corrida: una sola al final).
- **Número del inversor en la caja**: `TomaInversorHistorial.numero_en_caja` (1–9) lo programa el administrador (`sp_vx_inversor_asignar_toma
  @numero_en_caja`); si falta, la alarma usa `Tomas.numero` (entrada del ESP32 en la caja). Decisión del usuario 10/12.
- **Señal al nodo**: `captura.repository.ts` pide `@con_alarma = 1` y responde `alarma: [{inversor_en_caja, toma_en_caja, desde, ventanas}]`
  (vacío = apagar baliza); contrato en `firmware/CLAUDE.md`, sin código de firmware (el firmware aún no lee inversores).
- **Compilación mensual**: una sesión HUERFANA solo cuenta para un equipo si ya tiene `equipo_num` (sin historial ni «único CERO»).
- **Pruebas**: `tests/S3_regla_sonda_pruebas.sql` 17/0 (e.4 no distingue regla vieja/nueva: falta fixture con CERO completo). Backend tsc
  limpio, 9 pruebas de captura OK (no cubren `alarma`). `S2_B_lecturas_pruebas.sql` 39/1 por el cambio de regla: se omite (decisión 10/12).
- **Agosto** (`scripts/minado_S3_agosto.sh`, servidor `/root/s3ago/`; mes Colombia (01/08 05:00, 01/09 05:00] UTC; solo CEROS, `sonda_rom`
  por toma, un `recibido` por reenvío; calendario supuesto 06–22 h lun–sáb): 749.141 ventanas de inversor, 535.111 de nodo, 2.184 sin equipo
  (caso b), sesiones 2.484 ASIGNADA / 5 HUERFANA, avisos 3 RESUELTO / 1 ACTIVO, interrupciones 10, bajones 5, paros 476. Casos: (a) L1-C02
  10/08, L4-C09 14/08, L6-C05 21/08 re-atribuidos solos; (b) L3-C07 (toma 54) sin sonda desde 24/08 15:00.
- **Verificador aparte** (`scripts/verificar_S3_agosto.sql`): OK 20, FALLO 2, AVISO 6 — todos de siembra o del umbral, ninguno de la regla:
  FALLO 21 paros 986 (5 min por ventanas), 1169 (abierto: sin sonda no se cierra, correcto con la regla) y hueco 15,5 min toma 8 sin paro;
  FALLO 23 paros 933/934 (07/08 festivo, sin calendario de agosto). AVISOS: julio 749.245 ventanas sin cifra previa para comparar;
  `numero_en_caja` sin sembrar; interrupción 38 resuelta por arrastre; un SIN_DATOS; 22 y 28 repiten el paro 1169.
- **Agosto conforme (10/12/2026)** con esos pendientes. Julio sigue conforme; puede ajustarse o re-minarse más adelante si la mejora lo pide.

## S3 · bloques 5 y 6 (09/12/2026, «sí» de plan y de corrida; sin commit)
- **Bloque 5 · mantenimiento** (`scripts/minado_S3_bloque5.sh`, servidor `/root/s3b5/`; minero Sonnet): RC=0 y `OK idempotencia`.
  - 54 órdenes solo de CEROS (jul–ago): 7 correctivas enlazadas a paros confirmados, 3 inspecciones por advertencia, 44 preventivos
    trimestrales (42 CERRADA, 1 EN_CURSO, 1 ESPERA_REPUESTO); 54 con llegada al banco; horas-hombre 430,65 h en 52 órdenes (89 filas);
    repuestos en 32 órdenes (8 sin existencia); 42 ciclos de motor reiniciados; 2 «Confirmar revisión» (CERO-019, 028); siguen marcados
    «revisar antes de usar» CERO-012, 054, 068; carga SAP de 12 órdenes confirmada (2 clasificadas a mano, 3 avisos CRUCE_SAP).
  - Procedimientos: `sp_vx_registrar_intervencion`, `_intervencion_personal_guardar`, `_intervencion_repuestos_guardar`, `_revision_confirmar`,
    `_ordenes_cargar`, `_orden_clasificar`, `_ordenes_confirmar`. Huecos: no hay repuestos eléctricos en el catálogo; las órdenes no cierran
    las advertencias de `CambiosEstado`; el preventivo de CERO doble reinicia solo el motor principal.
  - **Verificador aparte** (`scripts/verificar_S3_bloque5.sql`, Sonnet): **OK 27, FALLO 0, AVISO 5** (siembra o comportamiento del
    procedimiento): 4 paros de falla sin correctiva (CEROS marcados a propósito; ninguna correctiva abierta a fin de agosto); 26 de 52
    estancias en banco con lecturas de marcha (4.156 ventanas, siembra previa); 16 preventivos en día con marcha; 8 órdenes no retroactivas
    (son la última de su CERO, correcto); 2 preventivos abiertos con `reinicia_ciclo = 1` sin reiniciar (correcto: solo al cerrar).
    Informativo: LI5 jul–ago 1.498.386, LN5 1.070.227, sesiones 3.503; lo minado antes sin cambios (paros 803/476).
- **Bloque 6 · producción** (`scripts/minado_S3_bloque6.sh`, servidor `/root/s3b6/`; minero Sonnet): **NO CORRIDO COMPLETO**.
  - Corrida 1: error de sintaxis T-SQL del guion (expresiones dentro de `EXEC`); no escribió nada.
  - Corrida 2 (09/12 15:38 UTC): L1-2607-01…06 TERMINADO bien (con sello); el lote 115 **L1-2607-07** quedó dañado: `inicio_real` NULL →
    `@instante` NULL → el procedimiento tomó la **hora real del servidor** y selló el tramo 1 del 19/07 al 09/12, abrió el tramo 2 el 09/12 y
    marcó vencido el 09/12. Error del guion **y del orquestador, que lo lanzó sin revisarlo** (regla nueva, ver abajo).
  - **Borrado con autorización expresa del usuario** (excepción puntual a «sin parches», solo `VERTEX_PRUEBA`, `/root/s3b6/borrar_lote115.sql`,
    una transacción con triggers deshabilitados y re-habilitados, 0 quedan deshabilitados): 10 `ProduccionTramoCajas`, 1 `ProduccionTramoM2`,
    2 `ProduccionTramos` (37, 38), 1 `ProduccionLoteFechas` (113, FIN_ABIERTO) y el lote 115 vuelve a PROGRAMADO. Quedan en `Auditoria` 5 filas
    de la corrida fallida (registro histórico). L2–L6: 31 lotes PROGRAMADO sin tocar.
  - **Guion corregido y revisado por el orquestador**: horas tomadas del tramo si falta la del lote (THROW si siguen NULL); pausa solo si cabe
    en el mes; THROW si un tramo detenido no tiene hora de cierre; **cada línea × mes en una transacción** con guarda final (ninguna hora de
    tramo, fecha, cierre, sello ni vencido después del fin del mes; si no, ROLLBACK y THROW 50006); lote que no cabe en el mes queda
    EN_PROCESO y cruza al mes siguiente (`# ARRASTRADO`), se cierra primero en la pasada del mes siguiente. `bash -n` y `SET PARSEONLY` 0 errores.
  - Espera: 6 líneas de julio (L1 desde el lote 07), programa de agosto (~60 lotes, 6 líneas desde 01/08), ~98 lotes cerrados con sello
    lote × mes × equipo, 0–3 EN_PROCESO al cierre de agosto, 70 lecturas de contadores (`fuente = MINADO`). Pendiente de siembra: el
    calendario del bloque 2 deja L1/L6 apagadas hasta el 09/08 pero las lecturas de agosto las muestran trabajando.
- **Regla nueva (usuario, 09/12)**: el orquestador revisa la lógica de cada guion (horas simuladas, NULL, fechas fuera del mes, qué queda si
  falla a mitad) antes de pedir el «sí» de corrida. En `docs/PROMPT_MAESTRO.md` §5.
- **Pregunta del usuario por responder** (siguiente conversación): lotes que cruzan de mes en la vida real (p. ej. 27/07 → 05/08): ¿la energía
  y su costo se parten por mes (parte en julio, parte en agosto) y la compilación del producto une ambos meses para dar el consumo total y los
  m² del lote sin problema?

## Rediseño de producción por mes y prueba local (10/12/2026, «sí»; SIN aplicar, sin commit)
- Respuesta a la pregunta de lotes entre meses: el total del lote ya cuadra al cerrarlo, pero `ProduccionLoteMes` prorratea por tiempo,
  deja m² = 0 en el mes en que el lote sigue abierto y la compilación (`vw_EnergiaProductoLinea`) pone todo el lote en el mes del programa.
  El usuario lo corrigió: decisiones **113–116** (`DECISIONES_CERRADAS.md`).
- Revisión del guion del bloque 6: 2 fallas en arrastrados (pausa y vencido con hora de julio en la pasada de agosto). El bloque 6 del
  servidor **queda sin correr** (dec. 116).
- Espacio: `VERTEX_PRUEBA` en el servidor ≈ 0,65 GB de datos + 0,26 GB de registro; disco C: local con 32 GB libres; servicio
  `MSSQLSERVER` instalado en el PC.
- **Diseño de la V033 (a escribir en la siguiente conversación, agente Sonnet de base de datos):**
  1. `ProduccionLoteMes` → corte exacto por mes (sin prorrateo): horas de tramo dentro del mes, m² censados del mes (piezas × m² por pieza
     del formato, desde las lecturas de 5 min), kWh por equipo (`fn_vx_lote_equipo_mes`), equipos participantes, costo con la tarifa del mes;
     columnas desde/hasta del trozo. Corte a las 23:59 Colombia (04:59 UTC del día 1).
  2. Procedimiento nuevo `sp_vx_produccion_corte_mes` (re-ejecutable, sin esperar archivo ni cierre de lote); `sp_vx_cierre_mes_archivar` lo llama.
  3. `sp_vx_compilacion_mensual` y `vw_EnergiaProductoLinea`: m² del mes real (corte), no del mes del programa.
  4. `sp_vx_produccion_lote_cerrar`: total del lote = suma de sus meses + m² digitados; muestra rotura cruda (censado − digitado).
  5. Interruptor de modo demo (`ConfiguracionSistema`, p. ej. `MODO_DEMO_SIN_SELLO = 1`) que todos los triggers de inalterable y bloqueos
     respetan; no se borran triggers ni tablas.
  6. Pruebas en `database/tests/`.

## Fase 1a · V038 cálculo por sonda y kWh por equipo (10/12/2026, «sí»; aplicada en VERTEX_PRUEBA, sin commit)
- Plan nuevo por fases (usuario, 10/12): 1a base por sonda y kWh → 1b completar lote A (tablas vacías: estados, horas/ciclos, paros,
  eventos, roles/componentes, precios, medidores, permisos; señales de baliza; temperatura y postura como fuentes de EVENTO) →
  2 verificador independiente del lote A → 3 diferencias boceto vs pestañas y pulido (incluye Gráficas y Admin tanda 2) →
  4 lote B → 5 lote C (relevos 053→021 y 010→039 solo al aparecer su sonda) → 6 líneas 3, 5 y 6 → 7 cierre y VERTEX_DEMO.
  `verificar_L2_jul_ago.sql` quedó obsoleto (era del generador de 3 lotes descartado).
- Reglas del usuario (10/12): identidad = sonda; ubicación = caja donde se lee la sonda (conectado) o baliza (desconectado), por la
  señal más reciente, sin ventanas ni tiempos fijos; la toma no decide nada; estado de cada equipo = inversor. Estados del CERO fijos:
  encendido/apagado (corriente del inversor), evento (variables del inversor, temperatura de la sonda, postura de la baliza),
  mantenimiento (hoy por orden; automático a futuro: desconectado + acostado + hacia el banco). Movimiento manual = señal de ubicación (1b).
- Las 240 tomas son correctas: 60 cajas × (tomas 1–2 de CERO + 3–4 de motor de tramo).
- Aplicado (`database/scripts/38_aplicar_V038.sh`): V038 (CK origen CORTE_MES), `fn_vx_ubicacion_cero_en`/`vw_UbicacionCeroVigente`,
  `fn_vx_lote_equipo_5min`, `fn_vx_lote_equipo_total`; por sonda: `sp_vx_compilacion_datos`, `sp_vx_estados_recalcular`,
  `sp_vx_resumen_estados`, `fn_vx_lecturas_equipo_conexion`; el corte de mes llena `ProduccionLoteEquipo`. Pruebas V038 15/15 OK.
  Lote A: 473,92 h, 180.000 m², 2.435,803 kWh en 5 CEROS (162/185/205/208/212), 1.583.272 COP.
- Pendiente 1b: `sp_vx_cambios_estado_detectar` y `fn_vx_conexion_en` siguen por listado; no hay tabla de señales de baliza
  (solo `UbicacionesActivo.desde` fuente BALIZA, 10 filas).

## Fase 3 · `tsc -b` limpio y Administración tanda 2 (10/12/2026, «sí» y «aprobado»; commit local, sin push)
- **tsc -b (agente 07):** 0 errores. EnergiaC3.tsx:44 cast vía `unknown`; `vi`/`waitFor` y `esc` sobraban (quitados);
  prod.test.tsx lee el CSS con `import()` no literal (sin @types/node). Estos 4 archivos llevan además cambios de V044 sin aprobar:
  **no entran en el commit** de la tanda 2; van con el commit de V038–V044.
- **2a · Roles:** contrato `contracts/roles.ts`; backend `domains/admin-roles` (GET/PUT `/api/admin/roles`, sp_vx_permisos_pestana_listar
  y _guardar, solo ADMINISTRADOR); frontend `c3/admin/Roles.tsx` (matriz usuario × 10 pestañas del catálogo —incluye GRAFICAS—,
  atajos, Pesos ●/🔒, guardado inmediato con motivo automático «usuario: Pestaña pasa a «Editar»»; admin fijo en Editar).
- **2b · Tablas:** contrato `contracts/tablas.ts`; backend `domains/admin-tablas` (catálogo 8 sectores / 60 tablas del boceto como lista
  blanca, grilla TOP ≤ 500 con QUOTENAME y sin columnas sensibles; GET/POST `/api/admin/parametros` con sp_vx_parametro_guardar);
  frontend `Tablas.tsx` + `Parametros.tsx` (solo lectura; Editar/Agregar deshabilitados «Tanda siguiente» salvo «+ Agregar vigencia»
  de ParametrosHistorial → PORCENTAJE_EVENTO editable).
- Pruebas: backend tsc limpio y 301/301; frontend tsc -b 0 y 215/215; rutas nuevas 401 sin sesión. **Sin ver en :5173 por el
  usuario; PUT de Roles y POST de parámetros sin probar contra la base.**
- **Tope del «no asignado» QUITADO del plan (usuario, 10/12):** no está en el boceto (Energía › Medidores solo muestra «Cobertura» =
  kWh CEROS ÷ kWh contador) ni tenía regla; con medidor y tramos supuestos sería un número inventado. Se retoma solo con lecturas reales.

## Siguiente conversación (11/12/2026, 6.ª) · Administración tanda 2c-3: Red y nodos («sí» del usuario ya dado)
- **Tarea:** editor de Administración › Tablas para el sector Red (4 tablas), mismo patrón que 2c-1 y 2c-2 (contrato
  `contracts/tablas.ts` §«Tanda 2c»; backend `domains/admin-tablas/tablas.formularios.ts`; frontend genérico `c3/admin/EditorTabla.tsx`
  ya sirve, solo se toca si una tabla pide algo especial).
  - Nodos (VAE) y Dispositivos (VAE) → `sp_vx_nodo_registrar_editar` (leer firma: ¿un SP para las dos?; la clave del dispositivo
    nunca se muestra ni se devuelve).
  - AsignacionNodoCaja (H) → `sp_vx_nodo_asignar_caja` (agregar) y `sp_vx_nodo_retirar_caja` (¿cómo se expresa «retirar» en un
    historial de solo agregar? decidirlo al leer los SP).
  - PuntosAcceso (VAE) → `sp_vx_punto_acceso_guardar`.
- **Pasos:** Opus lee las 3–4 firmas en `database/procedures/` y fija el bloque «2c-3» del contrato → agente 08 Sonnet (y 07 solo si
  hace falta) → Opus: tsc, vitest, formularios en vivo contra :3000 con `~/.vertex/pruebas/token.txt` (solo GET; el token es de
  admin.demo y los SP responden 403 al guardar) → el usuario prueba guardar con su sesión `admin` en :5173.
- **Pendiente antes:** prueba de guardar de 2c-2 por el usuario (Lineas › Editar › descripción); luego revisar fila y Auditoria.
- Mejoras que no bloquean → `PENDIENTES_MEJORA.md` (decisión del usuario: se atienden al final). Después de Red: Parámetros,
  Eléctrico, Mecánico, Usuarios, Producción (orden en la sección 2c-1). Commit de 2c solo con «aprobado».
- Archivos a leer: esta sección, «Administración tanda 2c-2 · Planta» y «Administración tanda 2c-1 · Energía».

## Administración tanda 2c-8 · Producción (11/12/2026, «sí» y «aprobado»; commit)
- **Con editor (H):** CapacidadLineaFormato (`sp_vx_capacidad_linea_formato_guardar`, `sinMotivo` → mejora 21; línea, formato,
  piezas_min > 0, vigente_desde vacío = hoy) y CalendarioLineas (`sp_vx_calendario_lineas_guardar`; línea, desde, hasta vacío =
  sin fin, estado; fechas = día de Colombia → `T05:00:00Z`; @origen 'MANUAL' fijo; con motivo).
- **Solo lectura (V):** ProduccionProductos y ProduccionFormatos (sin SP → mejora 20); ProgramasMensuales, ProduccionLotes y
  ProduccionLoteCierre (se manejan en la pestaña Producción con reautenticación).
- **Ganchos nuevos (agente 08):** `fechaColombia` por campo (sql datetime2), `fijos` por formulario, `min` exclusivo en decimales;
  lista `lineas_activas` (GUID, código). Contrato: bloque «2c-8» de `contracts/tablas.ts`.
- **Pruebas (Opus):** tsc 0; vitest 354/354; contra :3000 Capacidad y Calendario → 200 (líneas L1–L6, formatos 30×60/45×45/60×60);
  las 5 V → 404.
- **Pruebas del usuario con `admin` (11/12, revisadas por Opus):** Capacidad L1 · 60×60 12 → 60 piezas/min desde 2026-12-10
  (cap 21 cerrada al 09/12, cap 34 vigente; PROD_CAPACIDAD_GUARDAR EXITO, sin motivo: mejora 21). Calendario L1 PARO_PROGRAMADO
  10/12 05:00 → 11/12 05:00 UTC: el vigente APAGADA_PROGRAMA se partió y sigue desde el 11/12 (CALENDARIO_LINEA_GUARDAR EXITO,
  antes/después, origen MANUAL, motivo). Datos de prueba que quedan en VERTEX_PRUEBA (fuera de jul–ago). 2c-8 conforme.

## Siguiente conversación (11/12/2026, 19.ª) · lote 2 de L3 (Solera) con el guion de L2
- **Decisiones del usuario (11/12):** los productos rotan entre líneas con un 2.º lote desde julio (cruza a agosto); cada producto usa siempre la misma cantidad y tipo
  de CEROS (Itria 5 puestos/1 doble = 6 motores; Cervino 4/2 = 6; Solera 6/1 = 7; Crosella 7/4 = 11). Cada línea tiene 10 CEROS conectados (los no usados, apagados);
  si faltan del tipo se traen del banco (disponibles primero, luego reparados), puede haber > 10. Relevos de cualquier origen. Julio queda como está.
  Que los CEROS giren sin producción en un cambio de formato es aceptable. Errores de siembra se anotan y se siguen; solo se corrige si falla un procedimiento.
  Plan del lote 2 (Colombia): L2 Cervino 21/07 14:00→05/08 14:00 127.500 m² (HECHO) · L3 Solera 16/07 08:45 (cambio de referencia 45 min)→11/08 08:45 221.000 m²
  (6 puestos, 1 doble: L3 tiene 8 sencillos y 2 dobles, no se trae nada) · L5 Crosella 27/07 16:00→13/08 16:00 127.500 m² (7 puestos, 4 dobles: L5 tiene 1 doble,
  se traen 017D, 032D, 045D) · L6 Itria 18/07 14:00→07/08 ~08:00 180.000 m² (5 puestos, 1 doble: L6 tiene 3 sencillos, se trae 024).
- **Hecho hoy (sin commit):** `database/scripts/minado_L2_lote2/` (agente 09, revisado por Opus): limpieza de residuos del agosto viejo, CERO-021 a L2-C10 toma 1,
  lote L2-2607-02 al programa de julio, capacidad L2 30x60 = 42,44 pz/min, paro de cambio de formato, lecturas, revisión y corte por mes. Corrida completa con «sí»:
  708.333 piezas, jul 88.541 + ago 38.958 m². Verificador 13 `database/scripts/verificar_L2_lote2.sql` (50/5/7, se corre con -i). Corrección con «sí»
  (`corre.sh correccion`, `01_limpieza2.sql`; etapa 30 con detector día a día; etapa 50 con corte completo que sella ProduccionLoteEquipo): sello jul 4 CEROS
  1.181 kWh, ago 523 kWh; 0 SIN_DATOS falsos; L3/L5/L6 intactos.
- **Abierto:** 4 errores de las interrupciones 92/93 (nodos de L2-C06/C07 sin datos desde 21/07): error de siembra, se cierra desde la consola. En el guion para
  L3/L5/L6, los nodos de todas las cajas conectadas deben seguir enviando. 053 no da aviso nuevo porque tiene 2 ADVERTENCIA PENDIENTE de julio (diseño).
  El backend (puerto 3000) apunta a VERTEX_PRUEBA y corre el detector al abrir la Bandeja: no abrir la app durante un minado.
- **Tabla viva:** `docs/fases/F07_implementacion/SEGUIMIENTO_SIEMBRAS.md` (filas 1–28); se actualiza en cada minado.
- **Siguiente:** «aprobado» → commit de lo de hoy; luego lote 2 de L3 reutilizando `minado_L2_lote2` (cambiar `plan.inc.sql`), ciclo 09 → Opus → cuenta → «sí» → completa → 13.
- **Archivos a leer:** esta sección, `minado_L2_lote2/README.md` y `SEGUIMIENTO_SIEMBRAS.md`.

## (Hecha 11/12) Siguiente conversación (11/12/2026, 18.ª) · commit de la revisión por línea y meses siguientes
- **Hecho en la 17.ª (11/12):** commit `2c8333d` (minado L3/L5/L6, `@agregar`, barra superior). Julio queda con UN lote por línea
  (L2 Itria gris 01/07→21/07 180.000 m² · L3 Cervino blanco →16/07 127.500 · L5 Solera →27/07 221.000 · L6 Crosella plata →18/07 127.500; L1/L4 apagadas).
  **El «lote B de L2» del plan viejo (10/12) quedó DESCARTADO por el usuario**; su guion se borró. No retomar planes viejos sin preguntar.
- **Decisión del usuario · minado «por tramos, como un muro»:** cada línea se evalúa sola y solo hasta su último dato minado; con modo demo = 1 lo no
  minado no da alarmas. Los 4 lotes de julio son plantilla para los meses siguientes (se habla al cerrar L2 de julio). Minar una línea a la vez.
  Cambios de formato: sin producción de 07–08 h a 14 h Colombia (verificar al minarlos).
- **Revisión por línea (corrida con «sí», RESULTADO OK):** `database/scripts/revision_por_linea_jul/` (`corre.sh cuenta|completa`, `prueba_modo0.sh`,
  `aplicar_procedimientos.sh aplicar|revertir` con `previo/`). Nuevo `R__fn_vx_corte_lineas` (corte = última lectura de la línea; modo 0 → 9999-12-31,
  sin recorte); tocados `sp_vx_interrupciones_revisar`, `sp_vx_paros_revisar`, `sp_vx_cambios_estado_detectar`, `sp_vx_minado_revisar`.
  Prueba con modo 0 y ROLLBACK: resultados idénticos a los de antes (en operación real se capturan los cortes de energía igual que antes).
  Limpieza (excepción a «sin parches» aprobada): borrados el corte de planta falso 61, el paro 1439, 93 paros falsos y 36 SIN_DATOS; 1440 → causa 4.
  Errores abiertos de julio: 0 (5 cerrados antes a mano: paros 044/015/026 con fin = retiro; correctivas 039/069 aceptadas). Lote A de L2 intacto (conteo igual).
- **Bandeja (con «sí»):** los 22 avisos SIN_DATOS PENDIENTE (de la corrida anterior, 21/07 13:00) clasificados con `sp_vx_cambio_estado_clasificar`:
  20 de L1/L4 → APAGADO (causa 9) y CERO-015 / CERO-044 → MANTENIMIENTO (causa 3). Pendientes SIN_DATOS: 0.
- **Siguiente:** «aprobado» → commit de la revisión por línea; luego hablar de los meses siguientes (plantilla de 4 lotes), una línea a la vez.
- **Archivos a leer:** esta sección y `revision_por_linea_jul/README.md`.

## (Hecha 11/12) Siguiente conversación (11/12/2026, 17.ª) · corregir los errores abiertos de julio y seguir con el lote B de L2
- **Hecho en la 16.ª (11/12, sin commit):** julio de L3, L5 y L6 minado en `VERTEX_PRUEBA` con el ciclo 09 → Opus → corrida → verificador 13.
  El usuario delegó en Opus las decisiones del minado. Decisiones tomadas en su nombre:
  - Precios por m² estimados (1.ª / 2.ª): Cervino blanco y Solera 30×60 48.000 / 45.600; Crosella plata 90×45 52.000 / 49.400 COP.
  - `sp_vx_programa_modificar` ampliado con `@agregar` para sumar lotes a un programa CONFIRMADO, sin tocar los existentes.
    Aplicado con `database/scripts/52_aplicar_programa_modificar.sh`; reversa en `52_revertir_programa_modificar.sql`.
  - Capacidad de L5 30×60 conservada en 20 pz/min (ver mejora 27).
  - Inicio real a las 13:05 aceptado como convención, igual que en L2.
- **Guiones:** `database/scripts/minado_L3L5L6_jul/` (`corre_jul.sh cuenta | completa`, `plan.inc.sql`, README). La corrida completa duró unas 2 h.
  Resultado: 3 lotes TERMINADO (L3 16/07, L6 18/07, L5 27/07 a las 13:00 UTC), 551.490 lecturas y 1.847 eventos.
  Relevos: L5 015→001 y 026→006, L6 044→034. Los que fallan cruzan el 30 % (37 / 33,9 / 39,2 %); los 6 leves quedan en 3,6–11,8 %.
- **Verificador 13:** `database/scripts/verificar_L3L5L6_jul.sql` (solo lectura) dio OK 43 / FALLO 1 / AVISO 11. El fallo es el inicio a las 13:05 (convención aceptada).
  - L2 conserva lecturas, eventos, sesiones y lote. La revisión de julio completo le añadió 7 paros y 10 cambios de estado:
    5 advertencias legítimas y los paros y SIN_DATOS desde el 21/07 porque L2 calla tras el lote A.
    Rehacer o cerrar esos paros y SIN_DATOS al minar el lote B de L2.
  - 79 errores ABIERTOS en julio, todos de esta corrida:
    - Interrupciones al apagarse las cajas tras cada lote: 37 FIN_INVALIDO y 36 SIN_RESOLVER (L3/L5/L6 10 cada uno, L2 6, planta 1).
    - 2 correctivas sin causa (039 y 069, siembra de L2).
    - 4 PARO_SIN_FIN: los paros de falla de 044, 015 y 026 más 1 de planta del 16/07.
  - El texto «correctivas 053 y 010» de la etapa 50 era erróneo: las correctivas de julio son 044, 015 y 026.
  - `99_verificar_integridad_variables` da REVISAR solo por el catálogo (FRECUENCIA_RED / FRECUENCIA_SALIDA), sin relación con el minado.
- **Mejoras anotadas:** 24–27 en `PENDIENTES_MEJORA.md`.
- **Frontend (mismo día, visto conforme por el usuario, sin commit):** `apps/frontend/src/modules/c3/c3.module.css`.
  Barra superior despegada del árbol (márgenes de 20 px como la cabecera), letra de pestañas medio punto menor y sin la línea inferior de la cabecera.
- **Tareas siguientes:**
  1. Corregir los 79 errores desde la consola del administrador.
  2. Decidir el lote B de L2 y el resto de julio.
  3. «aprobado» → commit de lo de hoy.
- **Archivos a leer:** esta sección, `minado_L3L5L6_jul/README.md` y `verificar_L3L5L6_jul.sql`.

## (Hecha 11/12) Siguiente conversación (11/12/2026, 16.ª) · minado de julio en L3, L5 y L6 (datos del usuario, 11/12)
- **Estado al cerrar la 15.ª:** repaso C3 y doble motor con commits locales `8c232c3`, `0a797e4`, `b7e35a4` (10 commits sin push). L2 de julio
  ACEPTADA: no se vuelve a minar. Lecturas de cada lote solo hasta su fin (como L2 hasta el 21/07 13:00 UTC); lo posterior se mina cuando julio quede saneado.
- **Reglas comunes:** todos los lotes arrancan el **01/07 08:00 Colombia (13:00 UTC)**, 24/7 sin paradas (solo paradas programadas en cambios de formato,
  ninguno en julio). L1 y L4 apagadas todo julio. Las líneas siguen activas tras el lote (otro lote vendrá después). Código de lote `Ln-2607-01`.
  Las cifras del usuario son estimadas: el 09 calcula las exactas (m² = m²/día × días; piezas = m² / área de pieza + pérdidas) y las coteja.
  | Línea | Producto | Formato | Días (fin) | m²/día | m² estimados | Piezas (usuario) | 1.ª / 2.ª / rotura | CEROS (doble motor) | Cambios |
  |---|---|---|---|---|---|---|---|---|---|
  | L3 | Cervino blanco | 30×60 (0,18 m²) | 15 (16/07 08:00) | 8.500 | 127.500 (708.333 pzas) | ~712.000 | 92 / 6 / 2 % | 4 (≥2 dobles) | — |
  | L5 | Solera | 30×60 | 26 (27/07 08:00) | 8.500 | 221.000 (1.227.778 pzas) | ~1.300.000 | 89 / 9 / 2 % | 6 (≥1 doble) | 2 CEROS |
  | L6 | Crosella plata | 90×45 (0,405 m²) | 17 (18/07 08:00) | 7.500 | 127.500 (314.815 pzas; usuario dijo 130.000) | ~325.000 | 93 / 5 / 2 % | 7 (≥3 dobles) | 1 CERO |
- **CEROS:** los elige el 09 (los actuales están en sus líneas solo por listado, no son exclusivos). Cajas C01–C10 a elección.
- **Cambio de CERO por falla (L5 ×2, L6 ×1):** secuencia lógica de falla en el CERO que sale: primero desajuste/vibración, luego sube consumo (W/kWh),
  luego temperatura alta y picos de corriente. Cuando los eventos llegan a **≥ 30 % del tiempo en marcha** del CERO (p. ej. 3,4 h de 10 h), todo su
  tiempo pasa a evento y debe saltar la **alerta de prioridad** que ya usa el programa (verificar la regla del 30 % en la base/backend). Entonces se
  cambia: el que sale va a Banco 1 o 2 (mantenimiento), el que entra viene de Disponibles. Sembrar orden **CORRECTIVA** solo si las tablas actuales lo
  permiten (sin tablas nuevas).
- **Fallas para meses futuros:** en cada línea (L3, L5, L6) otros **2 CEROS** en marcha con anomalías leves y recurrentes que no lleguen al cambio, para
  que en septiembre–octubre el Dashboard y la Bandeja los muestren como CEROS a revisar.
- **Antes de minar:** revisar si existen los productos Cervino blanco, Solera, Crosella plata y el formato 90×45; si no, crearlos (Administración › Tablas
  o procedimientos normales). **Preguntar al usuario el precio por m² de 1.ª y 2.ª** de cada producto (Itria gris usó 48.000 / 45.600 estimados).
- **Ciclo (reglas del marco):** 09 escribe guion con el generador único y los procedimientos normales (sin parches; leer «Siguiente conversación
  (10/12/2026)» y el guion de L2 como base) → Opus revisa (horas NULL, fechas dentro del mes, guarda, PARSEONLY) → «sí» → corrida → verificador 13 aparte
  (separación minero/verificador) → errores por fila a la pestaña del administrador. Cada recreación o re-minado pide «sí» nuevo.
- Archivos a leer: esta sección, «Siguiente conversación (10/12/2026)» de este ESTADO, `DECISIONES_CERRADAS.md` (solo lo de minado/eventos/30 %) y el guion
  que minó L2 (buscar «minado L2 lote A» en `database/scripts`).

## (Hecha 11/12) Siguiente conversación (11/12/2026, 15.ª) · usuario revisa Producción, Energía y costos, Red y nodos y Mantenimiento → «aprobado» → commit
- **Hecho en la 14.ª (11/12, «sí» del usuario; sin commit). Ciclo: 2 evaluadores Sonnet por pestaña → corrector 07 (08 en backend) → Opus
  verificó en :5173 claro y oscuro (contraste por JS; el falso positivo de `.prdCajas` era el fondo rgba .04). tsc -b 0, vitest c3 144/144; backend
  energía+mantenimiento+red 38/38+ (mant 16/16).**
  - **Mantenimiento · Fiabilidad (08):** `porCero` evalúa todos los CEROS (sin `slice(0,12)`); sin horas en el mes = 0 h.
  - **Mantenimiento · ciclo (08):** corte efectivo = mín(fin de mes, última llegada de la planta en el mes) (`corteEfectivo`, `SQL_ULTIMA_LLEGADA`);
    julio → 21/07 13:00 UTC. Horas por CERO = MAX(seg_marcha) por instante (CERO-053 tenía 2 inversores, 171 y 172: 948 h → 474 h; en
    SQL_CICLOS y SQL_HORAS_MES). Campo nuevo `horasCalendario`. **Pendiente para el 09:** por qué CERO-053 tiene dos inversores atribuidos.
  - **Mantenimiento · franja (07):** «SAP · horas calendario al corte · al dd/mm hh:mm» (474 h de 2.160) y «VERTEX · horas reales al corte» (474 h).
  - **Mapa de desgaste:** se deja así (decisión del usuario): los CEROS sin ubicación caen en Disponibles hasta que se programen las líneas.
  - **Producción (07):** cajas angostas por subpestaña + `.prdSeg` (5 botones) en la franja; Calendario/Pegar programa solo botones; Flujo sin scroll
    (`ajustarRH` con ResizeObserver); plano «Variables que alimentan el programa» y Piezas/min «—». `claro.css` conserva reglas muertas `.prd-subc`.
  - **Energía (08+07):** contrato `equipos?` (70 CERO, 120 TRAMO = MOTOR_TRAMO_CORREA, kWh null sin corriente; `fn_vx_energia_linea`); franja con
    cajas y 4 subpestañas (nombres del boceto); menú «Agregar equipos ▾» dentro del marco (desmarcar recalcula total, % y cable). Tramos aún sin dibujar.
  - **Red (07):** 5 cajas y «resaltado: ND-x · quitar» en la franja; ficha lateral del nodo (firmware, Modbus, paquetes, diagnóstico «—»);
    panel «Atención» en el árbol (`seleccion.tsx`: redSel/redNodos); «Informe para TI», «Programar nodo» y «Ver la caja» deshabilitados.
  - **Correcciones del usuario (07 + Opus):** cable de energía sobre el total con todos los equipos (`wd = 2 + pc/6`, opacidad 0,35–1; 1 CERO = 5,2 px,
    todos = 18,7 px); correa de tramos (20 por línea) bajo los ventiladores; `energia.service.ts` no copiaba `equipos` (arreglado por Opus);
    `.vxEne`/`.vxRed` con padding 14/20/24 (no tocan el árbol); recuadro del AP se ensancha. **Base (con «sí»):** `CatalogosValores` LADO_PLANTA →
    «Lado banco 1» (MECANICO) y «Lado banco 2» (OPUESTO). vitest c3 146/146.
  - **Grosor por equipos marcados (decisión del usuario):** peso CERO 1, tramo/otro 1/3 sobre el peso de las líneas con CEROS (`wd = 3,1 + 0,072·pc`;
    L2 todo 10,3 / solo CEROS 6,2 / un CERO 3,7, pedido del usuario); opacidad 0,4–1 según kWh marcado; líneas sin CEROS sin cable activo ni correa; kWh y % mostrados
    siguen siendo reales. vitest c3 149/149.
  - **Doble motor (09 + Opus, «sí»; sin commit):** CERO-053 = 2 motores, 2 sondas, inversores 171/172 en L2-C04 (dato correcto; 28 CEROS dobles
    sin lecturas aún). Guion `scripts/49_corregir_horas_equipo_doble_motor.sql` APLICADO: `fn_vx_energia_linea` agrupa por (equipo, instante),
    kWh = SUM, seg_marcha = MAX → CERO-053 473,9 h y 665,7 kWh; los demás iguales. Reversa `49_revertir_…` (= versión previa, comprobado).
    `R__fn_vx_energia_linea.sql` actualizado. **Paso 2 HECHO («sí»):** `sp_vx_produccion_corte_mes '2026-07-01'` (205: 3.410.922 → 1.705.788 s; lote 158 horas_marcha_ceros
    2842,67 → 2369,02). **Guion 50 APLICADO («sí»):** `fn_vx_produccion_tramo_ceros` no perdía kWh pero duplicaba seg_marcha y tomaba A·h solo del motor 1;
    ahora agrupa por (equipo, caja, instante): kWh y A·h = SUMA de motores (decisión del usuario), seg_marcha = MAX (CERO-053 1.398 A·h, 473,8 h);
    `R__fn_vx_produccion_tramo_ceros.sql` actualizado. **Guion 51 APLICADO («sí»):** cierre del lote 158 v2 (corrección con `sp_vx_produccion_lote_cerrar`,
    mismos m² y actor de la v1): horas_marcha_ceros 2842,67 → 2369,02; kWh y m² iguales. Versiones inmutables: v1 intacta, v2 vigente.
  - **Ojo (resuelto en horas, arriba):** el doble inversor de CERO-053 también infla Energía (`flujo.ceros`: 947 h, 665 kWh): revisar con el 09 junto con Mantenimiento.
- **Sigue:** el usuario revisa en :5173 → «aprobado» → commit (frontend c3, backend bandeja/mantenimiento/energía, procedimiento nuevo de la 13.ª).
  Pendientes aparte: dos inversores de CERO-053 (09); rutas de Red (diagnóstico del nodo, informe TI); Planta abrir caja por código; nombre de Bandeja.

## (Hecha 11/12) Siguiente conversación (11/12/2026, 14.ª) · seguir el repaso: Producción → Energía y costos → Red y nodos
- **Hecho en la 13.ª (11/12, «sí» del usuario; sin commit):**
  - **Franja común** (`c3/franja.tsx`: `FranjaProvider`, `RanuraFranja`, `<EnFranja>` por portal): sin título «Pestaña · Línea · CERO» salvo
    Dashboard/Administración/Gráficas; cada pestaña sube su información y botones a la franja `.hd`; «Actualizado» = marca de agua arriba a la
    derecha (`.actualizado` 9px, claro `#3d4f5c`). OJO: lo que va por portal queda fuera de la clase de la vista (CSS propio y onClick propio).
  - **Árbol:** la fila CERO/Tramo bajo el cursor se resalta y la línea pierde el resalte (`.gfila`, `:has`); clic afuera pliega (`plegar()`).
  - **Planta:** toma sin CERO no navega (`.tmLibre[data-nada]`); cabecera de la línea en la franja. **Equipos:** CERO, hilo y subpestañas en la franja.
  - **Bandeja:** franja con «Lectura cada segundo · …» y Pendientes/Historial/Pareto; filtros de tipo al ancho de la lista; filtro por CERO
    (cliente + `?cero=` en backend); sin casos → «Sin eventos hasta el momento» con el dibujo del CERO; encargo de 9 puntos hecho.
    Lentitud resuelta: `dbo.fn_vx_conexion_en_equipo(@instante, @equipo_id)` aplicada en VERTEX_PRUEBA (comparada con la original: 10 instantes,
    0 diferencias) y `bandeja.repository.ts#conexion()` la usa con respaldo a la original (94/94 y 36/36 filas idénticas; 17 s → 0,5 s).
  - **Mantenimiento:** 3 cajas (al ancho del mapa) + Ciclo/Órdenes/Repuestos en la franja; sin CERO no elige uno solo; horas del CERO elegido;
    meses futuros deshabilitados; `.mes` oculto; conector `.eslabon`; `mant.css` reescrito sin CSS muerto. Verificado en :5173.
  - Lección: si Vite sirve un CSS vacío tras una edición rota, `touch` al archivo; validar CSS con postcss/lightningcss antes de entregar.
- **Pendiente para el usuario:** (1) Mantenimiento › Fiabilidad: el backend devuelve solo los 12 CEROS con más horas (`mantenimiento.service.ts:243`);
  si el elegido no está, su fila sale «—» → ¿agente 08 lo corrige (incluir siempre el elegido y evaluar todos)? (2) Mapa de desgaste: «34 CEROS
  (36 sin dibujar)»: solo dibuja L2 y Disponibles (revisar por qué L1, L3–L6 y bancos salen vacíos). (3) Nombre nuevo de Bandeja (lo define el usuario).
- **Sigue:** Producción (3 cajas angostas a la izquierda + Flujo / Calendario y lotes / Cierre / Pegar programa / Programa del mes a la franja) →
  Energía y costos (3 cajas + Flujo de energía / Medidores / Precio / Costos a la franja; obs. 8: selector de equipos dentro de la pantalla) →
  Red y nodos (cajas informativas a la franja). Ciclo: 2 evaluadores Sonnet → corrector 07 (validar CSS) → Opus verifica en :5173 (claro y oscuro).
  Luego «aprobado» del usuario → commit (frontend, backend bandeja, procedimiento nuevo).
- Servidores: `vx-backend`, `vx-frontend`, `boceto-c3` en `.claude/launch.json` (boceto en `06_PROYECTO/BOCETO_C3/`).

## (Hecha 11/12) Siguiente conversación (11/12/2026, 13.ª) · seguir el repaso: Bandeja → Red y nodos
- **Hecho de noche (11/12, autónomo con permiso único del usuario; sin commit):** 2 evaluadores Sonnet por bloque + corrector 07; Opus
  verificó en :5173 (claro y oscuro, contraste medido por JS, `tsc -b` 0; correctores: vitest c3 135/135, dash 240/240).
  - **Común:** árbol: CEROS inactivos elegibles (sin `disabled`), tramo deshabilitado solo si no existe, `.tr.on` gana al hover.
    Emergentes: hook `c3/useCierraAfuera.ts` (clic afuera en captura + Esc), X en `Emergente.tsx`, ficha de Planta cierra con clic
    en cualquier parte y `data-pz` alterna. Tema: fuera las variables oscuras fijas de los CSS de pestañas; `--paper/--net/--yel/--hon`
    en `.root`; nuevo `c3/claro.css` (overrides B:79-101). Opus arregló una llave sin cerrar en `energia.css` (rompía Energía).
  - **Dashboard:** sin «h en marcha»; fechas de ciclo con un ciclo elegido y mantenimiento real; clic en segmento elige ciclo;
    `dUnaLinea`; esquinas `.pl`; cabecera con min/max y «Rango con datos»; tendencia GA500, episodios, Detalle con bandas de bloques;
    sin «Detalle:», sin umbrales, sin «Se muestran N de M»; clase `undefined` quitada.
  - **Planta:** caja/fila sin CERO no navega (`.cj.sinCero`); `.plin`, `.es/.ed` literales; drawer absoluto; sin «PZAS».
  - **Equipos:** Componentes, Motores, Toma y pieza SIN scroll (medido: solo Resumen desplaza); `ajustarEqHd` portado; columna Rol.
- **Para el usuario:** (1) la «fecha bajo Período» del Dashboard no aparece en el código ni en pantalla: señalarla con captura;
  (2) Bandeja: ¿subpestañas y filtro de tipo a la cabecera/árbol como el boceto, o se quedan en la vista?
- **Sigue:** Bandeja (encargo y causa de la lentitud —N+1 de `fn_vx_conexion_en`, 1,6 s por caso— en `REPASO_ENCARGOS.md`; la función nueva necesita «sí») → Mantenimiento → Producción →
  Energía y costos (obs. 8) → Red y nodos. Mismo ciclo. Luego «aprobado» del usuario → commit.

## (Hecha en parte 11/12) Siguiente conversación (11/12/2026, 12.ª) · Fase 3: repaso de pestañas contra el boceto
- **Hecho:** Gráficas con commit `a7ea5e0` (7 commits locales sin push). Plan de este repaso aprobado («sí» del usuario, 11/12).
- **Regla del usuario:** la **barra de arriba NO se toca** (quedó como debe). Todo lo demás, idéntico al boceto
  (`BOCETO_C3/boceto_C3_aprobado.html` + `LEEME.md` con el mapa de líneas): letra, contenedores, scroll, modo oscuro, textos.
  Nombres de variables/procedimientos del boceto se cambian por los reales (base/backend).
- **Ciclo por pestaña:** 2 evaluadores Sonnet en solo lectura (boceto vs código y pantalla; lista de diferencias cada uno) →
  1 corrector Sonnet (07; 08 si toca backend) → Opus verifica con capturas del boceto (:5191, `boceto-c3`) y de la app (:5173),
  claro y oscuro, y revisa que el código se copió íntegro. Cambios de procedimientos: ciclo del marco con «sí».
- **Orden:** común (árbol, emergentes, modo oscuro) → Dashboard → Planta → Equipos → Bandeja → Mantenimiento → Producción →
  Energía y costos → Red y nodos. Costo ~250 k por pestaña (~2,3 M); con el límite semanal > 80 % pedir permiso.
- **Observaciones del usuario (no se pueden olvidar):**
  1. Común · árbol: con Línea 2 elegida no se puede pasar a un CERO o a un tramo (se queda la línea); la fila debe activarse con el cursor (hover).
  2. Común · emergentes: se cierran con clic en cualquier parte o en el mismo sitio (hoy no).
  3. Común · modo oscuro: textos de las pestañas ilegibles.
  4. Dashboard: quitar la fecha añadida bajo «Período»; quitar «473,7 h en marcha» bajo «Estado: Encendido» de la dona (el
     boceto no la lleva). Fechas de inicio/fin de ciclo en la dona solo con mantenimientos (hoy no hay: correcto que no salgan).
  5. Planta: clic en una toma/caja sin CERO lleva a una imagen tipo Equipos y deja activa Planta → no debe llevar a ningún lado.
  6. Equipos: tamaños de contenedores; Componentes, Motores, Tomas y Roles SIN scroll (solo Resumen lo tiene).
  7. Bandeja: tarda ~15 s en cargar → agente 08 mide qué consulta/SP lo causa y propone arreglo.
  8. Energía y costos: muy distinta al boceto; dentro de la pantalla va el selector de equipos (CEROS, tramos y otros equipos,
     estos últimos se permiten aunque no tengan corriente minada).
- Pendientes aparte: guion 48 (copia previa pierde la 1.ª línea); CERO con mantenimiento fuera del rango leído no sale en la dona;
  `PENDIENTES_MEJORA.md` con cambios sin commit de una sesión anterior.
- Archivos a leer: esta sección, `BOCETO_C3/LEEME.md` y, por pestaña, su rango del boceto y su carpeta `apps/frontend/src/modules/c3/`.

## Fase 3 · pestaña Gráficas (11/12/2026, «sí» al plan y a la corrida; commit `a7ea5e0`)
- Contrato `contracts/graficas.ts` (Opus): 37 variables del GV con fuente/escala, ámbitos C/K/L/P/T, agr 5/h/d, solo ADMINISTRADOR,
  período = mes Colombia de la última LI5 (julio).
- **Base (09, revisión Opus PARSEONLY OK; aplicado con `scripts/48_aplicar_graficas.sh`, reversa `48_revertir_graficas.sql`):**
  `sp_vx_graficas_objetos/series/bandas/listar`, `sp_vx_grafica_vista_guardar`, `sp_vx_grafica_borrar`. **Incidente:** el nombre
  inicial `sp_vx_grafica_guardar` pisó el SP del cierre mensual (SVG de GraficasMensuales); restaurado reaplicando
  `R__sp_vx_compilaciones_listar.sql` (sin cambios en git) y renombrado. La copia previa del guion 48 pierde la 1.ª línea (`tail -n +3`): corregir.
- **Verificador 13:** `tests/F07_graficas_pruebas.sql` 80 OK / 0 FALLO / 7 INFO; cuadre contra LI5 por hora y día; base igual.
  INFO: nombre de vista > 100 se trunca en el SP (el backend ya valida 1–100).
- **Backend (08):** `domains/graficas/`, `/api/graficas` (objetos, series, vistas GET/POST/DELETE). tsc 0, vitest 395/395.
- **Frontend (07):** `c3/GraficasC3.tsx`, `c3/graficas/{datosGraficas,graficasSvg,graficas.service}.ts`, `graficas.css`, test; `C3Page.tsx`. tsc -b 0, vitest 238/238.
- **Opus contra :3000 (token admin):** objetos 200 (C 70, K 60, L 6, T 106, P 1 «Cerámica Italia - Cúcuta»); series C/L/K 200 en
  0,4–1 s; P 5 min recorta a 48 h con nota (0,5 s); sin token 401. Sin datos en julio: anom, hh, m2/kwh de tramos, paros (0), EVENTO (0).
- **Falta:** el usuario la ve en :5173 → «aprobado» → commit local.

## (Hecha 11/12) Siguiente conversación (11/12/2026, 11.ª) · Fase 3: pestaña Gráficas
- **Hecho:** Administración completa (8 sectores de Tablas) y mejoras 12–23 de `PENDIENTES_MEJORA.md` (commits `96a345f`, `45880f7`);
  6 commits locales sin push. Abiertas: mejoras 1–11 (se atienden al final, en lista).
- **Tarea:** seguir la Fase 3 en el orden acordado (sección «Siguiente conversación (11/12/2026, 4.ª)»): Administración ✔ →
  **Gráficas** → repaso del resto. Una pestaña a la vez, el boceto C3 manda. Primero mostrar el plan en 4 líneas y esperar «sí».
- Pendiente aparte (encargo propio): CERO con lecturas y mantenimiento fuera del rango leído no sale en la dona.
- Archivos a leer: esta sección, la del 11/12 4.ª y el boceto C3 de Gráficas (buscar su ruta en «Boceto C3 · árbol único», 443).

## Mejoras 22 y 23 (11/12/2026, «sí» y «aprobado»; commit)
- **22 base (09):** V047 `ProduccionProductos.activo` DEFAULT 1 (reversa `scripts/47_revertir_V047.sql`, antes el SP anterior);
  `@activo` en `sp_vx_producto_guardar`; producto inactivo rechazado en usos nuevos (decisión del usuario: rechazar la fila):
  `lote_siguiente_elegir` 50404, `precio_producto_guardar` 50400, `produccion_programa_cargar` (rechaza solo esa fila),
  `programa_modificar` 50409 (aborta el lote de cambios). Verificador aparte `tests/F07_mejora_22_pruebas.sql` 17/0/0;
  `tests/F07_mejoras_16_21_pruebas.sql` ajustado a la salida nueva (columna activo) y corrido 35/0.
- **22 backend (08):** campo `activo` en Productos; fuente `productos` (lista de PreciosProducto) con `activo = 1`. 359/359.
- **23 frontend (07):** botón «Gestionar usuarios» arriba de la lista en `c3/admin/Usuarios.tsx`. 225/225.
- **Prueba del usuario (Auditoria):** Cervino blanco (54) desactivado y reactivado 2 veces con motivo; no aparece en Precios mientras está inactivo. Conforme.

## Mejoras 16–21 de Tablas (11/12/2026, «sí» y «aprobado»; commit)
- **Prueba del usuario (revisada por Opus en Auditoria):** restablecer clave y login de director.produccion1; USUARIO_EDITAR,
  PROD_PRODUCTO_GUARDAR (54), PROD_FORMATO_GUARDAR (59, 90×120), PERSONAL, REPUESTO, PLAN (5) y CAUSA_PARO con motivo. Conforme.
  Capacidad con motivo solo probada por SQL. Datos de prueba quedan en VERTEX_PRUEBA. Mejoras 22 y 23 anotadas.
- **Base (agente 09, revisión Opus PARSEONLY OK):** `@motivo` opcional en personal/repuesto/plan_mantenimiento/causa_paro/
  capacidad_linea_formato_guardar; nuevos `sp_vx_usuario_guardar`, `sp_vx_producto_guardar`, `sp_vx_formato_guardar`; V046
  (acciones USUARIO_EDITAR, PROD_PRODUCTO_GUARDAR, PROD_FORMATO_GUARDAR; reversa `scripts/46_revertir_V046.sql`). Formato en uso
  (lotes o capacidades) no cambia medidas (409).
- **Verificador aparte:** `tests/F07_mejoras_16_21_pruebas.sql` 35/0, base sin cambios.
- **Backend (08):** sin `sinMotivo`; Usuarios (VAE + `sinAlta`), ProduccionProductos y ProduccionFormatos (VAE). tsc 0, vitest 359/359.
- **Frontend (07):** 17 `vigente_hasta` oculto en Agregar (mapa `SOLO_EDICION`); 18 Agregar/Editar/Guardar solo ADMINISTRADOR
  (`leerSesion().rol`); Agregar oculto con `sinAlta`. tsc 0, vitest 224/224.
- **Opus contra :3000:** formularios y tablas de las 8 → 200 (Usuarios 11 filas, `sinAlta`; Productos 7; Formatos 3).
- **Corrección tras la prueba del usuario (Opus):** el PUT de Usuarios daba 500 porque el campo se llamaba `rol` y el SP espera
  `@rol_codigo`; campo y consulta renombrados a `rol_codigo` (formularios, repository, spec). vitest 359/359.
- **Falta:** prueba del usuario con `admin` y con un rol no administrador → «aprobado» → commit. Mejora 22 (baja de productos) anotada.

## (Hecha 11/12) Siguiente conversación (11/12/2026, 10.ª) · Mejoras 16–21 de Tablas
- **Hecho:** los 8 sectores de Tablas con commit (2c-7 `20d267c`, 2c-8 `404490c`); 4 commits locales sin push.
- **Decisión del usuario (11/12):** hacer las mejoras 16–21 de `PENDIENTES_MEJORA.md`. Plan presentado; **falta su «sí» al plan**
  (mostrarlo en 4 líneas y esperar):
  1. Agente 09 Sonnet (escribe, no corre): @motivo en `sp_vx_personal_guardar`, `sp_vx_repuesto_guardar`,
     `sp_vx_plan_mantenimiento_guardar`, `sp_vx_causa_paro_guardar` (16) y `sp_vx_capacidad_linea_formato_guardar` (21);
     nuevos `sp_vx_usuario_guardar` (19: nombre, email, rol, activo; reglas de `sp_vx_usuario_crear`: solo ADMINISTRADOR toca
     a otro ADMINISTRADOR, no apagarse a sí mismo), `sp_vx_producto_guardar` y `sp_vx_formato_guardar` (20). V046 solo si
     Auditoria tiene CHECK de acciones (ver V045). Ojo: algunos .sql están en UTF-16 (`usuario_crear`); leer con iconv.
  2. Opus revisa (`SET PARSEONLY`, transacción, guardas) → «sí» del usuario → aplicar en VERTEX_PRUEBA.
  3. Verificador Sonnet aparte escribe y corre las pruebas SQL (separación minero/verificador).
  4. Agente 08: quitar `sinMotivo` en las 5, editores de Usuarios (hoy V), ProduccionProductos y ProduccionFormatos (hoy V);
     agente 07: mejora 17 (ocultar vigente_hasta en Agregar de PlanesMantenimiento) y 18 (Agregar/Editar solo ADMINISTRADOR).
  5. Opus: tsc, vitest, GET contra :3000; prueba del usuario con `admin`; «aprobado» → commit.
- Archivos a leer: esta sección, `PENDIENTES_MEJORA.md` (filas 16–21) y «Administración tanda 2c-8 · Producción».

## Administración tanda 2c-7 · Usuarios y roles (11/12/2026, «sí»; sin commit)
- **Roles** con editor VAE (`sp_vx_rol_guardar`, :id = rol_id GUID, clave codigo, con @motivo): codigo, nombre, descripcion, activo.
- **Usuarios → solo lectura (V):** el alta exige reautenticación y muestra la clave temporal una vez (Administración › Usuarios);
  no hay SP para editar usuario → mejora 19. Permisos sigue V (se edita en Administración › Roles).
- Contrato: bloque «2c-7» de `contracts/tablas.ts`. Agente 08: `admin-tablas/{tablas.formularios,admin-tablas.service,
  admin-tablas.repository,tablas.catalogo}.ts` y `tests/admin-tablas.spec.ts` (+37 líneas).
- **Pruebas (Opus):** tsc 0; vitest 350/350 (23 archivos); contra :3000 Roles → 200 VAE con 4 campos, Usuarios y Permisos → 404;
  catálogo: Usuarios V sin editor (11 filas), Roles VAE con editor (12 filas: la descripción «7 roles» del catálogo quedó vieja).
- **Pruebas del usuario con `admin` (11/12, revisadas por Opus):** alta TECNICO_OPERATIVO_PASTA (EXITO, motivo); editar
  DIRECTOR_PRODUCCION › descripción ida y vuelta (2 × EXITO con valor_anterior/valor_nuevo; quedó como estaba); apagar
  ADMINISTRADOR rechazado por el SP (sigue activo, sin fila en Auditoria: el 400 va antes de auditar). 2c-7 conforme.

## (Hecha 11/12) Siguiente conversación (11/12/2026, 8.ª) · Administración tanda 2c-7: Usuarios
- **Antes (usuario, sesión `admin` — no `director.produccion1` — en :5173):** repetir las 3 pruebas de 2c-5 (GA500-L1C01T1 con
  «Por confirmar» → modelo_inversor_id 2; Sondas › alias; UmbralesInversor › Agregar vigencia) y probar guardar en 2c-6 (p. ej.
  CausasParo › Editar nombre, Balizas › pila_pct, PlanesMantenimiento › cada_dias). Opus revisa filas y Auditoria.
- **Commit hecho (11/12, «aprobado»):** 2c-5 + V045 + SP corregidos y 2c-6. Sin push.
- **Pruebas del usuario con `admin` (11/12, revisadas por Opus):** solo se guardó CausasParo › STANDBY_PRODUCCION (grupo
  PRODUCCION → CALIDAD; Auditoria con antes/después, EXITO). Segunda vuelta: GA500-L1C01T1 guardado coherente (GA500/id 1);
  Sondas › alias 3 × EXITO (vuelto a «Sonda CERO-001 BOMBA»). UmbralesInversor fallaba («El ámbito INVERSOR lleva solo el
  inversor»: la fila mandaba modelo e inversor) → Opus: `spSegun` en `tablas.formularios.ts` anula el id del otro ámbito + prueba
  (admin-tablas 58/58, tsc 0; **sin commit**). Repetido: umbral_id 13 INVERSOR GA500-L1C01T2 ACTIVO_MS 4/8/paro 6, EXITO.
- **Tarea:** tanda 2c-7 Usuarios, mismo patrón (Opus lee firmas en `database/procedures/` y fija el bloque del contrato → agente 08
  Sonnet → Opus: tsc, vitest, GET contra :3000). Luego Producción. Pendientes de mejora nuevos: 16–18.
- Archivos a leer: esta sección y «Administración tanda 2c-6 · Mecánico».

## Administración tanda 2c-6 · Mecánico (11/12/2026, «sí»; sin commit)
- **11 tablas con editor** (contrato: bloque «2c-6» de `contracts/tablas.ts`): Equipos, TiposComponente, Componentes, Personal,
  Repuestos, PlanesMantenimiento, CausasParo, Balizas (VAE); EquipoComponenteHistorial (`sp_vx_componente_guardar`),
  EquipoRolHistorial (`sp_vx_equipo_rol_cambiar`), AsignacionBalizaEquipo (`sp_vx_baliza_asignar`) (H, hora = ahora UTC).
  IntervencionesMantenimiento en solo lectura (V): las órdenes se manejan en la pestaña Mantenimiento.
- **Ganchos nuevos (agente 08):** `sinMotivo` (vuelve; Personal, Repuestos, PlanesMantenimiento, CausasParo: sus SP no tienen
  @motivo → mejora 16), `soloAlAgregar`/`soloAlEditar` por campo (Equipos: rol y principal solo al agregar; Planes: PUT solo
  cada_dias/cada_horas/vigente_hasta; POST exige un solo dueño), `plantaUnica` (EquipoRolHistorial añade la planta de la línea).
  Archivos: `apps/backend/src/domains/admin-tablas/{tablas.formularios,admin-tablas.service,admin-tablas.repository,
  tablas.catalogo}.ts`, `tests/admin-tablas.spec.ts`.
- **Pruebas (Opus):** tsc 0; vitest 348/348; contra :3000 los 11 formularios responden (Equipos 190 filas, Balizas 71,
  CausasParo 20, Repuestos 19, Componentes 12, Personal 3, Planes 2) e Intervenciones → 404. Guardar: pendiente de la prueba del
  usuario con `admin`.
- **Revisión de las pruebas del usuario (11/12):** GA500-L1C01T1 sigue 'Por confirmar'/id 1 (no se volvió a guardar); 7 intentos
  de SONDA_EDITAR DENEGADO con `director.produccion1` (correcto: solo administrador; mejora 18); UmbralesInversor sin registro.

## (Hecha 11/12) Siguiente conversación (11/12/2026, 7.ª) · Administración tanda 2c-6: Mecánico
- **Antes (usuario, sesión `admin` en :5173):** volver a guardar Inversores › GA500-L1C01T1 con modelo «Por confirmar» (debe quedar
  modelo_inversor_id 2); probar Sondas › Editar alias y UmbralesInversor › Agregar vigencia. Opus revisa fila y Auditoria.
- **Commit pendiente («aprobado»):** 2c-5 Eléctrico, V045, SP corregidos (inversor_registrar, sonda_registrar, sonda_editar,
  umbral_inversor_guardar), guiones de minado con @actor_id, pruebas sp_2c5 y backend admin-tablas (339/339).
- **Tarea:** tanda 2c-6 Mecánico (12 tablas: Equipos, TiposComponente, Componentes, EquipoComponenteHistorial, EquipoRolHistorial,
  IntervencionesMantenimiento, Personal, Repuestos, PlanesMantenimiento, CausasParo, Balizas, AsignacionBalizaEquipo), mismo patrón:
  Opus lee firmas en `database/procedures/` (equipo_guardar, tipo_componente_guardar, componente_guardar, equipo_rol_cambiar, …; las que
  no existan → sin editor y a PENDIENTES_MEJORA) y fija el bloque «2c-6» de `contracts/tablas.ts` → agente 08 Sonnet → Opus: tsc,
  vitest, GET de formularios contra :3000 con `~/.vertex/pruebas/token.txt`. Luego Usuarios y Producción.
- Archivos a leer: esta sección y «V045 y correcciones de SP tras 2c-5», «Administración tanda 2c-5 · Eléctrico».

## V045 y correcciones de SP tras 2c-5 (11/12/2026, «sí» del usuario; aplicada en VERTEX_PRUEBA, sin commit)
- **Bug del usuario:** Inversores › Editar modelo «Por confirmar» decía guardado pero volvía a GA500: `sp_vx_inversor_registrar` al
  editar cambiaba el texto `modelo` y no `modelo_inversor_id`. Corregido (agente 09): al editar resuelve el id por nombre (+marca);
  texto = `ModelosInversor.modelo`. GA500-L1C01T1 quedó incoherente ('Por confirmar', id 1): **el usuario lo vuelve a guardar**.
- **Pendientes 12–15 resueltos:** `sp_vx_sonda_registrar` con @motivo (opcional, al final); nuevo `sp_vx_sonda_editar` (alias) y
  V045 (acción SONDA_EDITAR, área PLA); `sp_vx_umbral_inversor_guardar` con @actor_id (llamadas de minado/pruebas en database/
  actualizadas); listas de variables «codigo · nombre». Backend (08): sin `actorParam` ni `sinMotivo`; Sondas › Editar alias →
  sonda_editar, «Dar de baja» → sonda_baja. Backend tsc 0 y 339/339.
- **Aplicación:** `scripts/45_aplicar_V045.sh` (copias previas en %TEMP%/vx_s45). Pruebas `tests/sp_2c5_correcciones_pruebas.sql`:
  18 casos, 0 fallos (Opus las corrió; el guion se rehízo porque las filas de #t se perdían con el ROLLBACK de cada bloque).
- **Hallazgo (previo, no introducido):** `sp_vx_umbral_inversor_guardar` líneas 95–96 usan el centinela -9E15 en ISNULL sobre
  DECIMAL(18,6) → error 8115 (desbordamiento) al guardar sobre un umbral vigente con algún valor NULL. **Corregido por Opus con «sí»**
  (comparación con IS NULL explícita) y aplicado en VERTEX_PRUEBA: guardar sobre SOBRECARGA_TERMICA de GA500 (min/paro/hist NULL)
  ya no falla (probado en transacción con ROLLBACK); pruebas sp_2c5 18/0.

## Administración tanda 2c-5 · Eléctrico (11/12/2026, pedido del usuario; sin commit)
- **11 tablas con editor:** Motores (placa; sin montaje), FuncionesMotor, ModelosInversor, CodigosFallaInversor, Inversores
  (`sp_vx_inversor_registrar` registra o edita por serie) y Sondas (VAE); MapaRegistrosInversor, UmbralesInversor, TomaInversorHistorial,
  AsignacionSondaCero (equipo vacío → `sp_vx_sonda_desasignar`) y EquipoMotorHistorial (`sp_vx_motor_guardar` con codigo + equipo;
  vacío = retirar) (H). Contrato: bloque «2c-5».
- **Casos especiales:** lista «modelo de inversor» = 'marca|modelo' partido en el backend; UmbralesInversor manda el actor en
  @usuario_id (`actorParam`); Sondas: Agregar = `sp_vx_sonda_registrar` sin motivo (`sinMotivo`), Editar = solo «Dar de baja»
  (`sp_vx_sonda_baja`; otro cambio → 400, no hay SP para el alias). Ganchos nuevos: marcaModelo, nuloDesliga, actorParam, sinMotivo,
  spEditarSegun; tinyint/smallint con min/max. ID GUID: Motores, Inversores, Sondas.
- **Pruebas (Opus):** backend tsc 0 y 339/339; contra :3000 los 11 formularios responden (Motores 218 filas, Inversores 240,
  Sondas 218, CodigosFalla 10, ModelosInversor 2, FuncionesMotor 3; 41 variables, 60 cajas, 70 CEROS). Guardar: pendiente de la
  prueba del usuario con su sesión `admin`.
- **Siguiente:** Mecánico → Usuarios → Producción. Commit de 2c-5 con «aprobado».

## Administración tanda 2c-4 · Parámetros y catálogos (11/12/2026, pedido del usuario; commit)
- **3 tablas con editor** (VAE, porFila): CatalogosValores (`sp_vx_catalogo_valor_guardar`, clave catalogo + codigo, :id valor_id),
  TiposEquipo (`sp_vx_tipo_equipo_guardar`, clave codigo, :id GUID; por defecto es_movil sí y usa_roles no = DEFAULT de V018) y
  PerfilesEquipo (`sp_vx_perfil_equipo_guardar`, clave codigo + tipo; funciones = códigos separados por coma desde
  `PerfilesEquipoFuncion`, si se envían reemplazan). Variables sin editor (falta SP: agente 09, «sí» aparte). Espejos y
  GraficasGuardadas siguen en solo lectura.
- **Pruebas (Opus):** backend tsc 0 y 326/326; contra :3000: CatalogosValores 44 filas, TiposEquipo 2, PerfilesEquipo 3 (CERO_SIMPLE
  con BOMBA), Variables → 404. Guardar: pendiente de la prueba del usuario con su sesión `admin`.
- AP-1 devuelto a MECANICO por el usuario (11/12 00:49 UTC, Auditoria EXITO).
- TiposEquipo probado por el usuario (MOTOR_TRAMO_CORREA, 11/12 01:44 UTC, EXITO).

## Administración tanda 2c-3 · Red y nodos (10/12/2026, «sí»; sin commit)
- **3 tablas con editor:** Nodos (VAE, `sp_vx_nodo_registrar_editar`, :id = nodo_id GUID, clave mac; lugar vacío en Editar → -1 =
  quitar; lista de dispositivos NODO sin nodo + los enlazados), AsignacionNodoCaja (H: fila nueva con caja → `sp_vx_nodo_asignar_caja`
  con «Confirmar traslado»; sin caja → `sp_vx_nodo_retirar_caja`; así se expresa «retirar» sin borrar historial) y PuntosAcceso
  (VAE, `sp_vx_punto_acceso_guardar`, clave planta + nombre).
- **Dispositivos sin editor:** no hay SP que lo edite; el dispositivo NODO nace al registrar el nodo y la clave no se toca desde Tablas.
  Ninguna consulta lee `clave_hash` (prueba que lo verifica).
- **Contrato:** bloque «2c-3» en `contracts/tablas.ts`; `CampoFormulario.min/max` (opcionales). Backend: ganchos `vacioValor`,
  `min/max` (enteros `int`) y `spSegun` (SP según la fila, dentro de la misma transacción); `ID_GUID` = {Areas, Nodos}; `CON_EDITOR`
  sale de las claves de `FORMULARIOS`.
- **Archivos:** backend `admin-tablas/{tablas.formularios, repository, service, tests/admin-tablas.spec}` (agente 08 Sonnet);
  frontend solo el contrato (EditorTabla genérico sirvió sin cambios).
- **Pruebas (Opus):** backend tsc 0 y 321/321; frontend tsc -b 0 y admin 24/24. Contra :3000 (GET, token admin.demo): Nodos 61 filas,
  61 dispositivos, 12 lugares; AsignacionNodoCaja 60 nodos y 60 cajas activas; PuntosAcceso 2 filas (AP-1, AP-2); Dispositivos → 404
  «La tabla no tiene editor»; `conEditor` correcto en las 4. **Guardar probado por el usuario (sesión `admin`, 11/12 00:45–00:46 UTC):**
  PuntosAcceso AP-1 (cambió el lado MECANICO → OPUESTO) y Lineas L1 (descripción, prueba de 2c-2): filas guardadas y Auditoria EXITO.
- **Siguiente:** tanda Parámetros (orden de la sección 2c-1). Commit de 2c solo con «aprobado».

## Administración tanda 2c-1 · Energía (10/12/2026, «sí»; sin commit, sin probar contra la base)
- **Cruce 60 tablas × SP:** todo cubierto salvo Variables, editar Usuarios, ProduccionProductos, ProduccionFormatos y ProduccionLotes
  (necesitan SP nuevo, agente 09, «sí» aparte). Orden de tandas: 2c-1 Energía → Planta → Red → Parámetros → Eléctrico (confirmar si
  `inversor_registrar` edita) → Mecánico → Usuarios → Producción.
- **Contrato** `contracts/tablas.ts` §«Tanda 2c»: `conEditor` en el catálogo; GET `/api/admin/tablas/:tabla/formulario`, POST `…/filas`
  (varias filas = una transacción, «Fila N: …»), PUT `…/filas/:id` (solo VAE). SP: medidor_guardar, medidor_lectura_registrar,
  tarifa_energia_guardar, costo_unitario_guardar, precio_producto_guardar, precio_repuesto_guardar (verifican admin, motivo ≥ 10, auditan).
- **Backend (08):** `domains/admin-tablas/{tablas.formularios.ts (nuevo), repository, service, controller, routes, types, tests}`. Matriz de
  precios = combinaciones de ProduccionLotes con programa ∪ PreciosProducto vigentes ∪ «General» (ProgramasMensuales no tiene producto).
- **Frontend (07):** `c3/admin/{EditorTabla.tsx (nuevo), Tablas.tsx, adminC3.service.ts, admin.module.css, tablas.test.tsx}`; plano de
  PreciosProducto del boceto (TERCERA deshabilitada, IVA calculado, «Fuente» añadida porque el SP la exige).
- **Desvíos del boceto:** Medidores sin Nombre/Multiplicador/Fuente (no existen en la tabla); fila nueva en tablita propia.
- **Pruebas (Opus):** backend tsc 0 y 308/308; frontend tsc -b 0 y 220/220 (planta.test «Esc cierra…» falla solo con la suite
  completa por tiempo; aislado 32/32).
- **Pendiente de decidir:** no existe área «Tablas» en Registros (áreas SEG/PLA/AJU/PRO/MAN); las 6 acciones caen en AJU
  (V028:348–353) y PARAMETRO_GUARDAR en PLA. Pendiente: ver en :5173 y probar POST/PUT contra VERTEX_PRUEBA (escribe datos: «sí» aparte).
- **Prueba real (10/12, «sí»), parcial:** backend :3000 contra VERTEX_PRUEBA. OK: 401 sin sesión en las 3 rutas; los 6 formularios con
  opciones de la base (7 medidores, 19 repuestos, 3 franjas, 2 conceptos); PreciosProducto 3 celdas (Itria gris 60×60; TERCERA
  inactiva) e IVA 19; `conEditor` en las 7 tablas; motivo corto → 400; PUT en H → 405. **Guardar sin probar:** el token de
  `~/.vertex/pruebas/token.js` es de `admin.demo` (E0E0…001), que no existe en VERTEX_PRUEBA → el SP responde 403 (correcto). El único
  administrador de la base es `admin`. **Después (usuario, sesión `admin` en :5173):** POST PreciosRepuesto (precio_id 2, junio) y PUT de MED-L1 guardados y auditados (EXITO). Funciona, pero el usuario lo ve poco amigable → mejoras a `PENDIENTES_MEJORA.md` (se atienden al final).

## Administración tanda 2c-2 · Planta (10/12/2026, «sí»; sin commit)
- **7 tablas con editor:** Plantas, Areas, Lineas, TramosLinea, CajasInversores (fija también las tomas activas), Lugares (VAE) y
  UbicacionesActivo (H, `sp_vx_equipo_mover`, motivo → @nota, con inversor_serie y toma_numero opcionales para mover a una caja).
  Tomas sin editor (no hay SP por toma; se cuentan en la caja).
- **Contrato:** `CampoFormulario.clave` (solo lectura en Editar; el PUT toma la clave de la fila por :id) y `FilaEditable.id: number |
  string` (Areas usa su GUID; se descartó ROW_NUMBER porque podía editar otra fila).
- **Archivos:** backend `admin-tablas/{tablas.formularios, repository, service, types, tests}`; frontend `c3/admin/{EditorTabla, Tablas,
  adminC3.service, tablas.test}`.
- **Pruebas (Opus):** backend tsc 0 y 315/315; frontend tsc -b 0 y 221/221; los 7 formularios responden contra VERTEX_PRUEBA (1 planta,
  9 áreas, 6 líneas, 120 tramos, 60 cajas, 14 lugares). Guardar: pendiente de la prueba del usuario con su sesión `admin`.

## Siguiente conversación (11/12/2026, 5.ª) · Administración tanda 2c: edición de las demás tablas
- **Tarea:** habilitar Editar/Agregar en Administración › Tablas según la edición de cada tabla en el boceto (VAE editar y agregar;
  VA solo agregar —ProgramasMensuales: «Editar…» pide reautenticación, `sp_vx_programa_modificar`—; H solo «+ Agregar vigencia», la
  fila nueva cierra la vigente; V solo ver). Guardar = `sp_vx_*_guardar` existentes + auditoría área «Tablas»; motivo obligatorio.
- **Primer paso (Opus, solo lectura):** cruzar las 60 tablas de `apps/backend/src/domains/admin-tablas/tablas.catalogo.ts` con los
  `sp_vx_*_guardar` de `database/procedures/` → lista: tabla · SP que la guarda · tabla sin SP. Traer la lista al usuario y proponer
  tandas por sector (una a la vez); las tablas sin SP necesitan procedimiento nuevo (agente 09) con «sí» aparte.
- Patrón: contrato en `contracts/tablas.ts` (ampliar), agentes 08 (`domains/admin-tablas`) y 07 (`c3/admin/Tablas.tsx`) Sonnet en
  paralelo, Opus revisa tsc/vitest/401; commit con «aprobado». Después: Gráficas → repaso del resto.
- Pendiente de ver por el usuario en :5173: Roles y Tablas (commit `19fa7ee`); PUT de Roles y POST de parámetros sin probar contra la base.
- Archivos a leer: esta sección y la de arriba («Fase 3 · `tsc -b` limpio y Administración tanda 2»).

## Siguiente conversación (11/12/2026, 4.ª) · Fase 3: boceto C3 vs pestañas
- Hecho (sección de abajo «INFO de la Fase 2 cerrados y V044»). Sin commit.
- Hecho 10/12 («sí»): los 4 SIN_DATOS antiguos (029/039/058/069) clasificados con `sp_vx_cambio_estado_clasificar` (actor `admin`,
  motivo APAGADO, nota «aviso previo a V042»); quedan CLASIFICADO.
- **Tarea · Fase 3:** una pestaña a la vez, boceto manda. Orden propuesto: Administración tanda 2 (PORCENTAJE_EVENTO editable; tope
  del «no asignado» del medidor de línea) → Gráficas → repaso del resto. Primero arreglar los 5 errores de `tsc -b` ya existentes
  (EnergiaC3.tsx:44 cast, pestanas.test.tsx vi/waitFor, prod.test.tsx @types/node, ProduccionC3.tsx `esc`). Agentes 07/08 Sonnet, Opus revisa.
- Pendiente aparte (encargo propio): CERO CON lecturas y mantenimiento fuera del rango leído → no sale en la dona (recorte a 1.ª/última lectura).
- Archivos a leer: esta sección y la de abajo.

## INFO de la Fase 2 cerrados y V044 (10/12/2026, «sí» de plan y de corrida; sin commit)
- **Decisiones del usuario:** a) la dona muestra el mantenimiento aunque el CERO no tenga lecturas (estados independientes: apagado sin
  lecturas = APAGADO; mantenimiento = su tramo y su cambio de estado; tras mantenimiento los contadores de eventos se reinician — ya existía).
  b) Energía SIEMPRE por equipo (CERO y tramo por separado; por minuto, lote —también en curso— y mes); en Energía se suman los equipos que
  se elijan; el medidor de línea es fuente aparte y su diferencia es «no asignado», no se reparte. MED-L2 +41,3 % es esperado: el minado lo
  fijó como kWh CEROS ÷ 0,60–0,74 (tramos y auxiliares sin minar). Al minar los 20 motores de tramo de L2 (lecturas por equipo) recalcular
  MED-L2 = (CEROS + tramos) ÷ 0,90–0,97. c) 021 sin aviso es correcto: los 5 apagados nunca enviaron (el detector los trata como
  «recién asignado»); los avisos de 029/039/058/069 son de una corrida previa a V042. d) **TERCERA no existe**: solo PRIMERA, SEGUNDA y
  ROTURA (pérdida); solo se desactiva (columnas m2_tercera quedan sin uso). Productos (7), formatos (3) y precios sí estaban cargados.
- **V044 aplicada** (`scripts/44_aplicar_V044.sh`; copia previa en `%TEMP%\vx_s44\previo_*.sql`; reversa `scripts/44_revertir_V044.sql`):
  TERCERA activo=0, su precio cerrado hasta 10/12/2026 con fuente « [V044]»; sembrar/guardar precio y m²/lote_accion/lote_cerrar rechazan
  tercera (50400). Nuevo `R__sp_vx_resumen_estados_sin_lecturas.sql` (agente 09; Opus: ciclo nuevo al TERMINAR el mantenimiento) llamado
  desde `sp_vx_resumen_estados` y `_cache` cuando no hay lecturas y hay periodo. Pruebas `tests/V044_tercera_y_dona_sin_lecturas_pruebas_qa.sql`
  (agente 13): 26 OK, 0 FALLO, 5 INFO; la dona de los 5 CEROS coincide en minutos y estado con lo esperado; CERO-010 sin cambios.
- Backend (agente 08): `M2Calidades` = `[primera, segunda, rotura]` (rotura índice 2); typecheck y 285/285. Frontend (agente 07): sin tercera
  en Producción y Energía; 10/10 pruebas; `tsc -b` con 5 errores previos.

## (Hecha 10/12) Siguiente conversación (11/12/2026, 3.ª) · cerrar los INFO de la Fase 2 y empezar la Fase 3 (boceto vs pestañas)
**Punto exacto (10/12, noche):** Fase 2 hecha (sección de abajo): verificador del lote A 92/1/9 (lote A conforme; el FALLO era del
detector → V042), V042 (24/24) y V043 (27/27) aplicadas en `VERTEX_PRUEBA`. Sin commit. Plan por fases en «Fase 1a · V038».
- **Tarea 1 · decidir con el usuario los INFO** (solo análisis y propuesta, sin escribir código hasta su «sí»):
  a) mantenimiento de los 5 apagados sin lecturas NO visible en la dona (EstadoTramos/sp_vx_resumen_estados salen de lecturas; el ciclo
  vive en IntervencionesMantenimiento/UbicacionesActivo/EventosPostura): ¿la dona debe mostrarlo?; b) MED-L2 3.443,5 kWh vs inversores
  2.436,25 (+41,3 %): ¿qué cubre el medidor de línea y cuánto debe diferir?; c) avisos SIN_DATOS de julio en 029/039/058/069 (021 sin
  aviso); d) precio de calidad 0 COP/m².
- **Tarea 2 · Fase 3:** diferencias boceto C3 vs pestañas y pulido (incluye Gráficas y Administración tanda 2; PORCENTAJE_EVENTO
  editable en Administración). Regla: boceto manda, una pestaña a la vez. Agentes: 07 frontend / 08 backend (Sonnet), Opus revisa.
- Regla: quien escribe un procedimiento o guion no escribe ni corre sus pruebas (agente 13). Cada corrida con «sí».
- Archivos a leer: esta sección y la de abajo («Fase 2 · verificador…»). Nada más hasta que la tarea lo pida.

## Fase 2 · verificador independiente del lote A y V042 (10/12/2026, «sí»; sin commit)
- Agente 13: `database/tests/verificar_loteA_fase2_qa.sql` (partes 1–6 solo lectura sobre el lote A; parte 7 = V039 rehecha con datos
  sintéticos 2027 y ROLLBACK). Corrida: **92 OK, 1 FALLO, 9 INFO**; lote A conforme (1–6 sin FALLO). FALLO 7.3h: el detector no era
  idempotente (CERO REEMPLAZADO recibía un SIN_DATOS nuevo en la corrida siguiente) → corregido en V042.
- INFO a decidir: mantenimiento de los 5 apagados sin lecturas NO visible en la dona (EstadoTramos solo de CEROS con lecturas); MED-L2
  3.443,5 kWh vs inversores 2.436,25 (+41,3 %); 029/039/058/069 con SIN_DATOS pendiente de julio, 021 sin aviso; precio de calidad 0 COP/m².
- **V042 aplicada** (`scripts/42_aplicar_V042.sh`; agente 09 escribió, agente 13 probó `tests/V042_detector_y_horas_pruebas_qa.sql`
  24/24 OK): `sp_vx_cambios_estado_detectar` no avisa de un CERO reemplazado que no volvió a leerse; `sp_vx_resultados_individuales_recalcular`
  deja `ContadoresCicloMotor.horas_acumuladas` del contador activo = HORAS_CICLO (decisión del usuario, opción A). Respaldo de las versiones
  previas en `%TEMP%\vx_s42\previo_*.sql`. Resultado: los 5 apagados con contador activo en 0 h; **los 5 en marcha (010/033/053/056/060)
  no tenían contador de ciclo** → V043.
- **V043 aplicada (10/12, «sí»):** procedimiento nuevo `procedures/R__sp_vx_contador_ciclo_inicial.sql` (agente 09; abre el ciclo 1 de un CERO
  con lecturas y sin contador activo, idempotente, audita `CONTADOR_CICLO_INICIAL`; inicio = fecha_inicio del motor vigente de menor
  funcion_motor_id, o 1.ª lectura − 1 s) y `scripts/minado_1b2_loteA/43_contadores_iniciales.sh` (Opus corrigió 2 fallas del guion:
  separador de STRING_AGG y WITH RESULT SETS NONE → INSERT EXEC). Pruebas `tests/V043_contador_ciclo_inicial_pruebas_qa.sql` (agente 13;
  Opus corrigió la 5a, que contradecía su contrato): 27 OK. Resultado: ciclo 1 desde 01/07 00:00 en 010/033/053/056/060 con
  horas_acumuladas = HORAS_CICLO = HORAS_EQUIPO_AGREGADO (473,73 / 473,99 / 473,91 / 473,99 / 473,82 h); apagados en 0 h.
- Pendiente (opcional): llamar a `sp_vx_contador_ciclo_inicial` en la operación real cuando un CERO empiece a enviar lecturas.
- **Siguiente:** decidir los INFO del verificador (dona de los apagados, MED-L2 +41,3 %) y Fase 3 (boceto vs pestañas).

## (Hecha 10/12) Siguiente conversación (11/12/2026, 2.ª) · Fase 2: verificador independiente del lote A
**Punto exacto (10/12, noche):** aplicadas en `VERTEX_PRUEBA` V039, V040 (detector incremental, QA 16/16) y V041
(`sp_vx_resultados_individuales_recalcular`, QA 19/19 tras corregir COLLATE en `#c` y la prueba 4c del propio QA); minado 1b-2 del
lote A corrido (0 errores, 0 choques) + etapa 50: HORAS_EQUIPO_AGREGADO ≈ 473,7–474,0 h en 010/033/053/056/060, HORAS_CICLO 0 h en
los 5 apagados. Detalle en la sección de abajo (tareas 1–3). Sin commit. Backend y frontend locales arrancados (`vx-backend`, `vx-frontend`).
- **Tarea:** agente 13 (QA, Sonnet, nuevo) escribe y corre el verificador del lote A desde los requisitos (no ve los guiones de minado):
  tablas llenas y coherentes, CEROS en marcha sin mantenimiento/postura/traslado/paro, ciclo completo de los apagados dentro del lote,
  horas por reloj (CERO-053 doble), MED-L2 coherente con kWh de inversores y SIN MED-PLANTA ni consumos de L1/L3–L6 (corrección de
  Opus a revisar), estados de los 10 CEROS (9 tramos para 10 CEROS: ¿el mantenimiento de los apagados sin lecturas se ve en la dona?),
  y las 20 pruebas de V039 (mismo autor) como verificación independiente. Opus informa; «sí» del usuario para correr.
- **Pendientes de decisión:** `ContadoresCicloMotor.horas_acumuladas` en 0 (¿sincronizar con ResultadosIndividuales?);
  ResultadosIndividuales no la lee el frontend/backend.
- Luego Fase 3 (boceto vs pestañas). Regla: quien escribe un procedimiento o guion no escribe ni corre sus pruebas.
- Archivos a leer: esta sección y la de abajo («(Hecha 10/12) … correr V039»). Nada más hasta que la tarea lo pida.

## (Hecha 10/12) Siguiente conversación (11/12/2026) · correr V039 (1b-1) y encargo 1b-2: completar el lote A
**Punto exacto (10/12):** V038 aplicada (sección anterior). **1b-1 escrito y revisado por Opus, SIN aplicar**:
`database/scripts/39_aplicar_V039.sh` (guarda MODO_DEMO_SIN_SELLO = 1), `migrations/V039__eventos_sonda_postura_y_conexion_por_sonda.sql`,
`tests/V039_eventos_sonda_postura_pruebas.sql` (17 pruebas, ROLLBACK), R__ tocados: `fn_vx_ubicacion_cero_en` (lectura/baliza/MANUAL, la
más reciente), `fn_vx_conexion_en` y `sp_vx_cambios_estado_detectar` (por sonda), `fn_vx_estados_parametros` v3, `sp_vx_estados_recalcular`
y `sp_vx_resumen_estados` (postura ACOSTADO = marca de evento; temperatura ya por `TEMPERATURA_MOT` UMBRAL_MAX 65 editable; **Opus cambió
`> pe` a `>= pe`**: el 30 % exacto ya dispara), `sp_vx_equipo_mover` (deja fila en UbicacionesActivo), y respetan modo demo
`sp_vx_compilacion_mensual`, `sp_vx_archivo_mensual_registrar`, `sp_vx_produccion_lote_cerrar`. Triggers: los 34 que bloquean respetan
MODO_DEMO_SIN_SELLO = 1 (verificado); no se desactivan a mano.
- **Reglas del usuario (10/12) para el minado 1b-2:**
  - PORCENTAJE_EVENTO (30, `ConfiguracionCalculo`) es INDICADOR de mantenimiento recomendado el mes siguiente; el CERO sigue funcional;
    pasar el tope NO deshace nada. Hoy no es editable en la consola (`sp_vx_parametro_guardar` sin ruta): va en Fase 3, Administración.
  - CEROS en marcha en A (060, 010, 053, 033, 056): SOLO eventos (inversor y temperatura). Nada de mantenimiento, postura acostado,
    traslado ni paro mientras trabajan. Apagados (058, 039, 029, 069, 021): pueden tener ciclo completo (baliza acostado → banco →
    mantenimiento → regreso). Guarda que hace ROLLBACK: solo un choque real (mantenimiento/postura/traslado/paro sobre lecturas en marcha).
  - Llenar con procedimientos normales: estados (EstadoRegistros/Ciclos/Tramos/Calculo), intervalos, ResultadosIndividuales,
    ContadoresCicloMotor, EquipoRolHistorial, Componentes, precios/costos, LecturasMedidorEnergia (7 medidores), PermisosPestana, señales de
    baliza y postura de apagados, eventos leves de tensión. Cambio de formato del 21/07 va con el lote B.
- **Requisito nuevo (usuario, 10/12) · resúmenes previos para el Dashboard:** botones 7, 15, 30 días y «todo», contados hacia atrás desde
  la fecha actual (o la del período elegido). «Todo» = desde el último mantenimiento hasta hoy, y si en el rango hubo varios
  mantenimientos, la dona los muestra todos. Cada ciclo de mantenimiento reinicia SOLO los contadores de eventos (no energía ni lotes).
  Respuesta sin esperar 5–6 s: tablas de resumen precalculadas por CERO y ciclo, mantenidas al llegar las lecturas (incremental, no
  recorrer todo). Ya existen y están vacías `EstadoCiclos`, `EstadoRegistros`, `EstadoTramos`, `EstadoCalculo` y
  `sp_vx_resumen_estados_cache`: revisar si cubren esto antes de crear nada. El detector de relevos (`sp_vx_cambios_estado_detectar`)
  también debe ser incremental (desde el último instante procesado), no recorrer todas las lecturas cada 5 min.
- **Tareas, en orden (cada una con su «sí»):**
  1. ~~Pedir «sí» y correr V039~~ **Hecho 10/12 («sí»)**: migración + 10 procedimientos ok, pruebas V039 20/20 OK, CERO 162 v3:
     ENCENDIDO 2 tramos/5.684 reg., APAGADO 1/3. Sin commit.
  2. ~~Resúmenes previos e incremental~~ **Corregido por el usuario (10/12):** el Dashboard YA tiene 7/15/30/Todo, calendario y
     dona con períodos I, II, III por mantenimiento; «Todo» = todo lo registrado del CERO. Solo faltaba el detector incremental.
     **Hecho 10/12 («sí»): V040** (`scripts/40_aplicar_V040.sh`): marca `DETECTOR_RELEVOS_HASTA` + margen `DETECTOR_RELEVOS_MARGEN_MIN`=60,
     `sp_vx_cambios_estado_detectar` con `@completo`/`@hasta` (agente 09). Pruebas escritas por el agente 13 QA independiente
     (`tests/V040_detector_incremental_pruebas_qa.sql`): 16/16 OK. Reversa `scripts/40_revertir_V040.sql`. Sin commit.
     **Regla nueva (usuario, 10/12):** quien escribe un procedimiento o guion no escribe ni corre sus pruebas (otro agente, el 13).
     Las 20 pruebas de V039 son del mismo autor: la verificación independiente de la Fase 2 las cubre.
  3. **Hecho 10/12 («sí»): minado 1b-2 del lote A** (`scripts/minado_1b2_loteA/41_minado_1b2_loteA.sh` + 10/20/30/90 .sql, se
     conservan para reutilizar en lotes B/C, meses y líneas). Lote L2-2607-01 (01/07 19:05–21/07 13:00 UTC). 0 errores de siembra,
     0 choques. Roles 10 (5 PRINCIPAL, 5 RESERVA), precios 3, costos 2, permisos 100, componentes 12, MED-L2 3 lecturas semanales;
     ciclo completo de los 5 apagados (058 04/07, 039 07/07, 029 10/07, 069 13/07, 021 17/07): postura 5, ubicaciones 30,
     intervenciones 5, contadores 5; estados de 10 CEROS (EstadoRegistros 28.440, Tramos 9, Ciclos 5), CambiosEstado 54.
     Corrección de Opus pedida por el usuario: SOLO MED-L2 (quitado el consumo inventado de L1/L3–L6 y MED-PLANTA); la revisa el verificador.
     **Vacías, pendientes de V041 (NO son decisión del usuario; el usuario pidió llenar todo):** IntervalosFuncionamiento y
     ResultadosIndividuales (sin procedimiento que las escriba) y EventosTension (las lecturas minadas no tienen caídas de tensión:
     se siembran en el generador de lecturas, no después).
     **V041 aplicada (10/12, «sí»; QA 19/19; etapa 50 corrida):** `procedures/R__sp_vx_resultados_individuales_recalcular.sql` (horas por reloj: MAX por
     instante, CERO-053 doble = 473,91 h), `scripts/41b_aplicar_V041.sh` (falta hueco C: pruebas del agente 13),
     `scripts/minado_1b2_loteA/50_intervalos_resultados.sql`, generador: bajones solo con `seg_marcha > 0`. IntervalosFuncionamiento
     es obsoleta (congelada desde V021, `TR_IntFun_congelada`; la marcha sale de SesionesMarcha). Pendiente decidir:
     `ContadoresCicloMotor.horas_acumuladas` en 0. **Decisión del usuario:** lote A sin caídas de tensión; cargarlas en los lotes siguientes.
     **Reglas para minar otras líneas el mismo mes (usuario aceptó el plan L2 jul–ago → sep–nov → otras líneas):**
     a) detector de relevos y `sp_vx_interrupciones_revisar` con recorrido completo al minar meses ya pasados (marcas globales
     `DETECTOR_RELEVOS_HASTA`, `CORTES_REVISADO_HASTA` = 21/07 13:00); b) no cerrar/compilar/archivar un mes hasta que esté minado
     en todas las líneas; c) MED-PLANTA del mes al final, con todas las líneas; d) guarda: un CERO no puede estar en dos líneas a la vez.
  4. Fase 2: verificador independiente del lote A (agente que no minó). Luego Fase 3 (boceto vs pestañas).
- Archivos a leer: esta sección y la anterior («Fase 1a · V038»). Nada más hasta que la tarea lo pida.

## Siguiente conversación (13/12/2026) · Gráficas y Administración tanda 2, con datos de la base
**Punto exacto (12/12/2026):** Producción (corregida: contexto global, proceso del lote), Energía y costos y Red y nodos
HECHAS con datos de `VERTEX_PRUEBA`; **el usuario aún no las ha visto** en `localhost:5173` (lo pidió para el final de las
tres pestañas). Commits locales `44326be` (todo lo previo), `24dec4c` (carpeta `BOCETO_C3/`), `ea845c4` (Red y nodos); sin push.
- **Boceto aprobado fuera de docs:** `06_PROYECTO/BOCETO_C3/` (`boceto_C3_aprobado.html` + `LEEME.md` con mapa de líneas,
  reglas del porte y ajustes finos pendientes). Rangos: Gráficas `vistaGraf` línea 3117–; Administración `vistaAdmin` 2055–2872.
- **Decisión del usuario (12/12):** «guardar» = commit local por pestaña, solo con sus archivos; al terminar las tres pestañas
  se le pregunta para la visualización. Push solo con permiso.
- **Patrón (igual que Producción/Energía/Red):** Opus lee el rango, consulta con sqlcmd y fija `contracts/<x>.ts`; agentes 08
  (`domains/<x>/`, copia literal, middleware `authenticate`, montaje en `app.ts` y `vitest.config.mts`) y 07 (`c3/<x>/`,
  `<X>C3.tsx` en `C3Page.tsx`, contexto global obligatorio: línea resaltada y demás al 30 %, CERO con aro cian, clic en CERO →
  `elegirCero`; sin período = último mes con datos) en paralelo, Sonnet; Opus revisa tsc/vitest/401; commit.
- **Tareas, en orden:**
  1. **Gráficas** (`vistaGraf`, solo ADMINISTRADOR en la barra).
  2. **Administración tanda 2:** Roles y Tablas (hoy «En construcción · tanda 2» en `c3/admin/AdminC3.tsx`).
  3. Preguntar al usuario para ver las cinco pestañas nuevas (Producción, Energía, Red, Gráficas, Admin) en :5173.
- Datos clave de julio: lote 158 L2-2607-01 (180.000 m², 2.435,8 kWh, 5 CEROS 010/033/053/056/060); Energía L2 2.436,25 kWh
  (1.583.563 COP a 650); Red 61 nodos, 6 con lecturas (L2), 2 AP, ResumenMensualNodo e InterrupcionesEnergiaRed vacías.
- Decisiones abiertas: permiso VER_COSTOS (hoy todo usuario con sesión ve pesos); Red: panel «Atención» del árbol y
  subpestaña «Informe para TI» sin portar; Producción: cierre con tercera, variables al lanzar, `ajustarRH`.
- Prueba intermitente: `consola/planta.test.tsx` «Esc cierra solo el diálogo de encima» falló una vez con la suite completa y
  pasó al repetir.
- Archivos a leer: esta sección y `BOCETO_C3/LEEME.md`; del boceto solo el rango de la pestaña en curso.

## (Hecha 12/12) Siguiente conversación (12/12/2026) · Producción y Energía y costos fieles al boceto, con datos de la base
**Punto exacto (11/12/2026):** Bandeja y Mantenimiento HECHAS y vistas por el usuario («se ve bien»); detalle en la sección
(Hecha 11/12) de abajo. **Sin commit** (el commit es local, no toca GitHub; push solo con permiso expreso). Backend :3000 lo
arranca el usuario (`npm run dev` en `apps/backend`); si está apagado, el C3 parece «congelado» (sin árbol ni datos).
- Patrón que funcionó (repetir): Opus consulta las tablas con sqlcmd y fija el contrato en `apps/frontend/src/contracts/<x>.ts`;
  agentes 08 (dominio de solo lectura `apps/backend/src/domains/<x>/`, copia literal del contrato, pruebas con mocks + corrida real
  borrada) y 07 (porte literal en `c3/<x>/`: `*Svg.ts`, `datos*.ts`, `*.service.ts`, css con prefijo propio, pruebas; todo bucle
  con tope; `<X>C3.tsx` conectado en `C3Page.tsx`) en paralelo, Sonnet, ~20–26 llamadas cada uno; Opus revisa tsc/pruebas/ruta 401.
- **Tareas, en orden (cada una con su plan de cuatro líneas y su «sí»; una pestaña a la vez):**
  1. **Producción** (boceto `boceto_C3/boceto_C3_trabajo.html` líneas 1710–1859): ya existe `c3/ProduccionC3.tsx` (10/12,
     anterior al patrón); actualizarla fiel al boceto con el «momento» del período y datos de la base (`/api/produccion`;
     pendiente kWh por lote). Lo no minado en «—».
  2. **Energía y costos** (líneas 1860–1995): mismo ciclo (LecturasInversor5min pot/energía, vw_EnergiaProductoLinea,
     vw_CostoOportunidad, PreciosProducto vacía → «—»; precio con VER_COSTOS).
  3. Después: Red y nodos (1996–), Gráficas. Luego verificador del lote A (agente aparte, no el 09) y lote B.
- Decisiones abiertas de Bandeja (sin respuesta del usuario, quedan así): EventosInversor sin estado → todos en Pendientes;
  abiertos de meses previos siguen saliendo; período ≤ 32 días.
- Pendientes del backend: `es_sensor_piezas` en `/api/admin/distribucion`; kWh por lote en `/api/produccion`; datos de Planta en
  «—»; purga de `LecturasPiezasNodo`. Pendiente de minado: roles, componentes, órdenes de mantenimiento, paros.
- Commit con «aprobado» (V034–V037, procedimientos, guiones 35–37, `minado_L2_loteA`, frontend y backend del 10–11/12: periodo,
  equipos/ficha, bandeja, mantenimiento); push solo con permiso.
- Archivos a leer: esta sección; del boceto solo el rango de la pestaña en curso.

## (Hecha 11/12) Siguiente conversación (11/12/2026) · Bandeja y Mantenimiento fieles al boceto, con datos de la base
**Punto exacto (10/12/2026, cierre de la noche):** tareas 1–3 de la sección siguiente HECHAS y vistas por el usuario en
`localhost:5173` («se ve bien»; detalles menores quedan para después: la meta ahora es activar todas las pestañas). Sin commit.
- **Momento del período (hecho):** backend `GET /api/periodo/momento?linea&desde&hasta` (`apps/backend/src/domains/periodo/`):
  CERO activo = ventanas de `LecturasInversor5min` con `seg_marcha > 0` atribuidas por sonda (`equipo_num`), llegada =
  instante + atraso_min dentro del período; caja activa = ≥ 1 CERO activo; lote = el de mayor solape; línea activa por
  `CalendarioLineas` (sin filas = activa 24/7; apagada solo si APAGADA_PROGRAMA/PARO_PROGRAMADO cubren todo el período); sin
  período = últimos 15 min. Frontend: período global en `seleccion.tsx` (sale del rango del Dashboard, julio por defecto);
  árbol con todos los CEROS y solo los activos elegibles; punto verde en el mapa del Dashboard; dona del período; Planta con
  línea por calendario, animación (wifi, pulsos, motor) solo en cajas con CERO activo, titileo de la caja elegida 3× y fija.
- **Equipos (hecho):** porte del boceto (`c3/EquiposC3.tsx`, `c3/equipos/`; dibujo y PZ reutilizados de `planta/plantaSvg.ts`)
  con 4 subpestañas y ficha real: `GET /api/equipos/:cero/ficha?desde&hasta` (`domains/equipos/ficha.*`). Unidades
  comprobadas: frec cHz/100, corriente cA/100, temp dC/10, pot W/1000, energía Wh/1000. Quitados los textos fijos de motores
  (CEMER/TECHTOP). Aproximaciones: serie del motor = `Motores.codigo`; placa = texto con nominales; sonda = alias/rom.
  En «—» por falta de datos en la base: rol (EquipoRolHistorial 0), componentes (0), órdenes (IntervencionesMantenimiento 0),
  horas por componente (sin columna). Piezas reductor/bomba/aspa conservan textos de catálogo del boceto.
- **Conteos en `VERTEX_PRUEBA` (10/12):** Motores 218, EquipoMotorHistorial 218, AsignacionSondaCero 218, Balizas 71,
  AsignacionBalizaEquipo 70, TomaInversorHistorial 242, UbicacionesActivo 20, LecturasInversor5min 34.128, CambiosEstado 54,
  SesionesMarcha 8, PlanesMantenimiento 2, TiposComponente 20, FuncionesMotor 3 (BOMBA, AGITADOR, TRACCION_CORREA);
  vacías: Componentes, EquipoComponenteHistorial, EquipoRolHistorial, IntervencionesMantenimiento, ResumenMensualEquipo,
  EventosPostura, EstadoTramos.
- Pruebas: backend vitest periodo + equipos 28/28, tsc limpio; frontend tsc limpio, vitest 162/162.
- Entorno: el usuario corre backend :3000 (con recarga, ya sirve las rutas nuevas) y frontend :5173; la revisión visual la hace
  el usuario en su navegador (no abrir el panel del navegador para eso).
- **Tareas, en orden (cada una con su plan de cuatro líneas y su «sí»; una pestaña a la vez):**
  1. **Bandeja: HECHA y vista por el usuario (11/12, «se ve bien»; sin commit).** Backend `domains/bandeja/` (`GET /api/bandeja`,
     `/caso/:id/serie`; CambiosEstado, EventosInversor, AvisosLecturasSinIdentificar, Paros; tope 32 días; abiertos de meses previos
     siguen saliendo) 18/18; frontend `c3/bandeja/` + `BandejaC3.tsx` 10/10, contrato `contracts/bandeja.ts`. En «—»: precio/total
     (sin VER_COSTOS, PreciosProducto vacía), Pareto (Paros 0). Abierto: EventosInversor sin estado → todos en Pendientes. Causa y
     motivo solo avisan. Guarda contra bucle en `bandejaSvg.ts`. El bloqueo visto era el backend :3000 apagado.
     Origen (boceto `boceto_C3/boceto_C3_trabajo.html` líneas 1502–1616): Opus lee el rango y fija el contrato JSON;
     agentes 08 (ruta de solo lectura: CambiosEstado, avisos/alarma por caja V032, paros) y 07 (porte literal en `c3/bandeja/`
     con el patrón de Planta/Equipos: `*Svg.ts`, `datos*.ts`, css acotado con prefijo propio) en paralelo; Opus revisa;
     el usuario la ve en :5173. Datos solo de la base; lo no minado en «—».
  2. **Mantenimiento: HECHO y visto por el usuario (11/12, «se ve bien»; sin commit).** Backend `domains/mantenimiento/`
     (`GET /api/mantenimiento?desde&hasta`, `/kpi?mes=`) 11/11; frontend `c3/mantenimiento/` + `MantenimientoC3.tsx` 10 pruebas
     (frontend 182/182); contrato `contracts/mantenimiento.ts`. Julio: 70 CEROS, 5 con horas (L2); CERO-010 30/90 d, 473,7/2160 h,
     SAP 29/09 antes que horas 10/10. En «—»: órdenes/hitos/MTTR/preventivo (IntervencionesMantenimiento 0), MTBF (Paros 0),
     repuestos usados, rol. «Ahora» proyecta con el ritmo del 21/07. Solo CEROS (vw_CicloEquipo trae 120 equipos más).
     Origen: **Mantenimiento** (líneas 1617–1709, «lógica invertida: SAP llega antes que las horas»): mismo ciclo, tras aprobar
     Bandeja (PlanesMantenimiento, IntervencionesMantenimiento, vw_CicloEquipo, Personal, Repuestos).
  3. Después: Energía y costos, Red y nodos, Gráficas. Luego verificador del lote A (agente aparte, no el 09) y lote B.
- Pendientes del backend: `es_sensor_piezas` en `/api/admin/distribucion`; kWh por lote en `/api/produccion`; datos de Planta en
  «—»; purga de `LecturasPiezasNodo`. Pendiente de minado: roles, componentes, órdenes de mantenimiento (Equipos y
  Mantenimiento los mostrarán al minarse).
- Commit con «aprobado» (V034–V037, procedimientos, guiones 35–37, `minado_L2_loteA`, frontend y backend de esta sesión); push
  solo con permiso.
- Archivos a leer: esta sección; del boceto solo el rango de la pestaña en curso.

## (Hecha 10/12) Siguiente conversación (10/12/2026, noche) · el «momento» del período en todas las pestañas, Planta y Equipos según el boceto
Hecho el 10/12 (sin commit; todo en `VERTEX_PRUEBA` local):
- La 4.ª corrida de `minado_L2_jul_ago` falló en la etapa 40 (la guarda exigía inicio = hora del plan; el sistema toma el primer
  paquete, 19:05). Decisión: no se re-corre; se minó **desde cero solo el lote A** y esa carpeta queda obsoleta (sus cambios del
  agente 09 —guardas a MinadoError, `35_ajuste_relevos`— no se usaron).
- **V036** aplicada (`scripts/36_aplicar_V036_y_sonda.sh`, prueba 13/0): `CajasInversores.es_sensor_piezas` (última caja de cada
  línea, C10); producción por CEROS **por sonda**; el arranque/cierre del tramo exige CERO en marcha; con `MODO_DEMO_SIN_SELLO` = 1 no
  se sella nada (horas_confirmar, lote_cerrar, cierre_mes_archivar).
- **V037** aplicada (`scripts/37_aplicar_V037.sh`, prueba 14/0): `LecturasPiezasNodo` (piezas y obstruido por caja cada 5 min);
  la captura guarda las piezas del nodo aunque el CERO esté apagado; producción toma las piezas solo del nodo con sensor;
  `horas_confirmar` y `fn_vx_produccion_tramo_ceros` leen `LecturasInversor5min` por sonda (llegada = instante + atraso_min), no
  `Mediciones`.
- **Minado del lote A** (`scripts/minado_L2_loteA/corre_loteA.sh`, ~1 min): L2-2607-01 TERMINADO, inicio_real 01/07 19:05 UTC
  (primer paquete), fin 21/07 13:00 UTC, 500.000 pz del nodo L2-C10, 180.000 m² (90/9/1), 2.435,8 kWh, 2.369 h, 34.128 lecturas solo
  de 060/010/053/033/056, 20 anomalías leves, **0 errores** en MinadoError. Julio sin cierre de mes. **Verificador sin correr.**
- Frontend: horas en Colombia (`src/shared/hora/horaColombia.ts`, tsc limpio, vitest 151/151). C3: Producción hecha
  (`c3/ProduccionC3.tsx`); **Planta rehecha fiel al boceto** (`c3/planta/plantaSvg.ts`, `datosPlanta.ts`, `planta.css`,
  `PlantaC3.tsx`), falta la revisión visual del usuario; **Equipos rechazado** (`c3/EquiposC3.tsx` hizo una lista: rehacer).
- `.claude/launch.json` en la raíz del marco (`vx-backend` :3000 con `VERTEX_PRUEBA`, `vx-frontend` :5173).
- Decisiones del usuario (10/12): los errores del minado no detienen la corrida (van a la consola); `@espera` es configurable y no se
  toca; un CERO parado no envía paquetes y no arranca nada; el lote arranca con sonda + lectura del inversor; las piezas solo las
  cuenta el nodo de fin de línea; sin sellos mientras se mina; **una pestaña a la vez y el boceto aprobado manda** (portar sus
  funciones, no reinterpretar).
- **Especificación del «momento» (usuario, 10/12):** con una línea elegida y sin período, todo muestra lo activo **ahora** (producto,
  estado…). Con un período (p. ej. L2, 01/07–31/07): en el **mapa** del Dashboard (abajo a la derecha) los CEROS activos en ese período
  van con **punto verde** (no en el árbol); el **árbol** lista todos los CEROS de la línea, pero **solo los activos son seleccionables**
  (puede haber conectados sin trabajar); la **dona** (arriba a la izquierda) muestra para el CERO elegido lo de ese período (producto
  que generaba, encendido, sonda, comportamiento); lo mismo en **Planta y todas las pestañas**. Activo = sonda + lectura del inversor
  en marcha. Línea apagada/activa = calendario de líneas (hoy Planta la deduce de «algún CERO en marcha ahora»: error, salen todas
  apagadas).
- Tareas, en orden (cada una con su plan de cuatro líneas y su «sí»):
  1. Agente 08 (backend) + 07 (frontend): el período en árbol, Dashboard (mapa, dona) y Planta según la especificación; el backend
     entrega por CERO «activo en el período», el lote/producto del período y la línea activa por calendario.
  2. Usuario revisa Planta; corregir lo que diga.
  3. Equipos fiel al boceto (`boceto_C3_trabajo.html`, desde «02 · EQUIPOS — Narrador», ~línea 1420: imagen interactiva del CERO
     elegido, subpestañas Resumen/Componentes/Motores y sondas/Toma, rol y lugar).
  4. Luego, una a una: Bandeja, Mantenimiento, Energía y costos, Red y nodos, Gráficas.
  5. Verificador del lote A (agente aparte, no el 09) con «sí». 6. Lote B con su empalme.
- Pendientes del backend: `es_sensor_piezas` en `/api/admin/distribucion`; kWh por lote en `/api/produccion`; datos que Planta deja en
  «—» (paquetes de hoy, temperatura/corriente, horas desde mantenimiento, diagnóstico del nodo); purga de `LecturasPiezasNodo`.
- Commit con «aprobado» (V034–V037, procedimientos, guiones 35–37, `minado_L2_loteA`, frontend); push solo con permiso.
- Archivos a leer: esta sección; del boceto solo los rangos que toque la tarea (`boceto_C3/boceto_C3_trabajo.html`) y
  `boceto_C3/CAMBIOS_boceto_C3_08dic_arbol.md`.

## (Reemplazada por la del 10/12 noche) Siguiente conversación (12/12/2026) · resultado del minado de la línea 2, verificador y corrección de «CERO por listado»
Hecho el 10/12 (sin commit):
- **Lotes entre meses cerrado en base, backend y pantalla.** Dec. 118 (6 estados mostrados: Programado, En proceso, Suspendido,
  En transición, Cerrado, Cancelado; códigos de la base intactos). `fn_vx_lote_condicion` (estado_codigo/estado_mostrado), revisor,
  listar/detalle con `@mes`, `sp_vx_programa_modificar` y `sp_vx_calendario_lineas_guardar` alineados: guion 35 aplicado en
  `VERTEX_PRUEBA`, prueba `tests/lote_condicion_pruebas.sql` 19/0. Backend: `?mes=AAAA-MM` en `/lotes` y `/lotes/:id`; errores del minado
  traen `loteId` (también en tramos). Frontend: insignias de 6 estados, selector de mes en Producción, botón «Cambiar estado del lote» en
  `ErroresMinadoPage.tsx` (tsc limpio, vitest 82/82). **Falta mostrarlo en localhost:5173** (el usuario ya inició sesión).
- Decisiones 117–120 (L1 y L4 apagadas fijas, sin rotación; 6 estados; CERO en cualquier línea; minado por línea). V035: causa de paro
  `CAMBIO_REFERENCIA` (aplicada en `VERTEX_PRUEBA`).
- **Minado de la línea 2** (`database/scripts/minado_L2_jul_ago/`, plan en su README): A Itria gris 60×60 01/07 14:00→21/07 08:00;
  cambio de formato 08:00–14:00; B Cervino blanco 30×60 21/07 14:00→05/08 17:00 (cruza el mes); cambio de referencia 1 h; C Solera 30×60
  05/08 18:00→31/08 16:00 (horas Colombia). CEROS A 060/010/053/033/056; B sin 056; C + 069. 053 al banco 18/08 (entra 021, disponible
  22/08); 010 al banco 22/08 (entra 039, disponible 26/08); 060 y 069 con eventos leves para sep–oct. Umbral GA500 2,4 A global.
  **Error de método:** se corrió 4 veces con un solo «sí» corrigiendo en medio (collation de tablas #, orden del vaciado de tomas,
  nombres # que chocaban con procedimientos). Norma: cada corrida pide «sí»; ante fallo, parar y mostrar error y corrección.
  Resultado de la 4.ª corrida: ver la línea «Resultado» al final de esta sección.
- **Verificador independiente** escrito, SIN correr: `database/scripts/verificar_L2_jul_ago.sql` (8 secciones). Hallazgos estáticos:
  1. **Cálculos por listado y no por sonda (NO aceptable, regla del usuario):** captura y sesiones sí van por sonda, pero
     `sp_vx_produccion_corte_mes` (57–66), `sp_vx_produccion_horas_confirmar` (88–95), `fn_vx_produccion_tramo_ceros`,
     `fn_vx_energia_linea` (19–29) y `fn_vx_lote_equipo_mes` sacan los CEROS de la línea de `TomaInversorHistorial`→Tomas→Cajas; el guion
     reparte piezas por el CERO de la toma (`20_lecturas.sql` 187–195). Corregir: que salgan de las lecturas atribuidas por sonda.
  2. 021 y 039 ya estaban en L2 desde la siembra (C10 y C05) y, al estar en el conjunto de C, leen desde el 05/08, antes de su relevo.
  3. El chequeo 2.6 fallará por diseño (B queda Cerrado; «En transición» solo existe mientras está abierto): usar 2.7/2.8.
- Tareas, en orden (ciclo del marco; cada corrida con su «sí»):
  1. Leer el resultado de la 4.ª corrida. Si falló: mostrar error y corrección, sin re-correr. Si terminó: el usuario decide si corre el
     verificador (agente verificador, no el 09) o revisa primero las pestañas (memoria del 10/12: el usuario revisa antes del verificador,
     pero el 10/12 pidió activarlo).
  2. Agente 09: plan para que producción, horas y energía por lote usen los CEROS detectados por sonda (hallazgo 1) y corregir el
     hallazgo 2; Opus revisa; «sí»; aplicar; re-minar L2 con «sí».
  3. Mostrar en localhost:5173 Producción (estados, lote B en transición) y Errores del minado; recorrer todas las pestañas con la L2.
- Commit con «aprobado» (guion 35, V034, V035, función de condición, backend, frontend, guion L2, verificador); push solo con permiso.
- Archivos a leer: esta sección, `database/scripts/minado_L2_jul_ago/README.md`, el informe que imprima el verificador.

## (Reemplazada por la del 12/12) Siguiente conversación (11/12/2026) · cerrar la corrección de lotes entre meses y preparar el minado de la línea 2 (jul–ago)
Hecho el 10/12 (sin commit; sin correr nada):
- **Revisión Opus del generador (`database/scripts/generador/`): NO pasa.** Queda en pausa (el usuario cambió el rumbo: minado por línea).
  Fallas: (1) 20/40/50 cargan `lib.sh` con `$(dirname "")` → abortan (usar `$0`); (2) **grave**: SIGUE (`sp_vx_lote_siguiente_elegir`)
  adelanta en cadena las fechas vigentes de los lotes PROGRAMADO y `plan_lotes.inc.sql` se calcula antes → marcha hasta 14 h fuera del lote;
  además `40_produccion` tiene reglas que el plan no tiene (inicio = fin anterior + 10 min, fin ≥ inicio + 6 h, pausa del arrastrado);
  arreglo: plan fijo (fechas antes del primer SIGUE) y que 40 use sus horas; (3) 4 de 7 casos de sonda caen en línea apagada;
  (4) `00_vaciar` reabre todos los ciclos de motor cerrados (solo el último por motor); (5) correctivas sacan el CERO al banco y la toma
  sigue leyendo (aceptar como error de siembra); (6) 2 cortes de agosto en línea apagada.
- **Estado real de la corrección de lotes que pasan de un mes a otro (base local `VERTEX_PRUEBA`):**
  - Aplicado: V034 (corte de producción por mes exacto, `sp_vx_produccion_corte_mes`, cierre de lote, compilación y vista con el mes real).
  - **NO aplicado:** `R__fn_vx_lote_condicion.sql` (no existe en la base) y el parche de `R__sp_vx_minado_revisar.sql` (la versión de la
    base no usa la condición: seguiría marcando LOTE_VENCIDO/TRAMO_SIN_CIERRE a los lotes en transición). Confirmar que
    `sp_vx_programa_modificar` y `sp_vx_calendario_lineas_guardar` de la base son las versiones del archivo.
  - **Backend y frontend: nada.** Ninguna ruta ni pantalla usa `fn_vx_lote_condicion` / `estado_mostrado` («EN PROCESO · en transición
    desde julio»), y falta la consola de errores con «Cambiar fecha» y «Cambiar estado del lote» (`sp_vx_produccion_lote_accion`).
Tareas, en este orden (ciclo del marco: agente → revisión Opus → «sí» → ejecución):
1. **Cerrar la corrección de lotes entre meses:** agente 09 aplica `fn_vx_lote_condicion` + parche de `sp_vx_minado_revisar` en
   `VERTEX_PRUEBA` local con una prueba en `database/tests/` (lote que cruza el mes = condición, no error); agente 08 expone la condición
   y `estado_mostrado` en las rutas de lotes y la acción «Cambiar estado del lote»; agente 07 lo muestra en Producción y en la consola
   de errores (`apps/frontend/src/modules/admin/ErroresMinadoPage.tsx`). Mostrar en `localhost:5173`.
2. **Escenario nuevo de minado, por línea (pedido del usuario 10/12), empezando por la línea 2, julio–agosto:**
   - Líneas 1 y 4 APAGADAS todo el tiempo (julio a diciembre). **Choca** con la rotación de 2 líneas apagadas cada 15 días
     (`DECISIONES_CERRADAS.md`, generador sección 7): confirmar que la reemplaza.
   - Línea 2: 3 lotes seguidos del 01/07 al 31/08: lote A (julio, 5 CEROS), lote B (empieza en julio y termina en agosto: es el que
     prueba el paso entre meses, 7 CEROS), lote C (agosto, 4 CEROS).
   - **Dato que no cuadra:** la línea 2 hoy tiene 10 cajas con 10 CEROS (060, 058, 010, 053, 039, 033, 056, 029, 069, 021; 058, 053,
     039 y 029 dobles), no los CEROS 001–010. Decidir: usar esos 10 o reubicar CERO-001…010 en la línea 2 (bloque 1/1b).
   - Preguntas a cerrar antes de escribir el guion: (a) ¿4 o 3 productos? (el usuario dijo ambos) y cuáles, con formato; (b) fechas y
     horas de inicio/fin de cada lote y m² programados (o que salgan de la capacidad); (c) qué CEROS de la línea trabajan en cada lote y
     qué hacen los que no (¿apagados o en otra cosa?); (d) ¿hay paradas, cambios de esmalte, fallas, paros y mantenimiento en la línea 2
     o lote limpio?; (e) ¿qué pasa con las líneas 3, 5 y 6 en jul–ago (vacías o después)?; (f) se vacía todo julio y agosto antes
     (todas las líneas) o solo la línea 2; (g) cierre de cada lote: m² reales, segunda/rotura, SIGUE o hueco entre lotes; (h) qué pestañas
     se revisan en `localhost:5173` para darlo por conforme.
   - Con las respuestas: agente 09 escribe el guion de la línea 2 (reusar del generador solo lo que pase la revisión; corregir antes las
     fallas 1–2 si se reusa `plan_lotes`/`40_produccion`), Opus revisa, «sí» y corrida en `VERTEX_PRUEBA` local.
- Commit con «aprobado» (incluye el guion 32, la V034 y el generador); push solo con permiso expreso.
- Archivos a leer: esta sección, `DECISIONES_CERRADAS.md` (solo lo de calendario y lotes entre meses), `R__fn_vx_lote_condicion.sql`,
  `R__sp_vx_minado_revisar.sql` (por partes), `ErroresMinadoPage.tsx` (tarea 1).

## (Reemplazada por la del 11/12) Siguiente conversación (10/12/2026) · revisar el generador único jul–ago, prueba de 1 día, corrida y consola de errores
Hecho el 09–10/12 (sin commit; commit con «aprobado», incluye el guion 32):
- **Cambio de rumbo (usuario, 09/12):** no se corrigen los lotes de julio uno a uno (guion `33_correccion_julio_y_traslado_lotes.sh`
  y `minado_S3_bloque6_agosto.sh` quedan escritos y SIN usar). Se **re-mina julio+agosto en pareja** con un generador único
  «escenario primero»: la marcha sale del plan (línea ACTIVA ∧ lote en curso ∧ sin paro), y el mismo generador servirá para sep–nov.
  Diseño y ajustes: `docs/fases/F07_implementacion/GENERADOR_JUL_AGO.md` (sección 7 = ajustes del usuario).
- **V034 aplicada en `VERTEX_PRUEBA` local** (respaldo previo `C:\Users\Public\vertex\VERTEX_PRUEBA-antes-V034-20261209.bak`):
  corte de producción por mes exacto (23:59 Col) en `ProduccionLoteMes` con `sp_vx_produccion_corte_mes`; cierre de mes, compilación,
  `vw_EnergiaProductoLinea` y cierre de lote usan el mes real; `TR_CortesVista_no_borrar` y `TR_IntFun_congelada` respetan el modo demo.
  Pruebas `tests/V034_corte_mes_pruebas.sql` con datos sintéticos: **19 OK / 0 FALLO**. Guion `scripts/34_aplicar_V034.sh`.
  Corte de julio actual: solo L1 (6 lotes, 427 h, 4.593 kWh, 2,99 M COP), **m² NULL porque el minado viejo no generó PIEZAS**.
- El modo demo (`MODO_DEMO_SIN_SELLO = 1`) ya existía (V033) y lo respetan todos los disparadores.
- Procedimientos tocados (sin aplicar salvo V034): `sp_vx_programa_modificar` (limpia fechas vigentes viejas al reprogramar un PROGRAMADO,
  sirve para aplazar/retomar entre meses), `sp_vx_calendario_lineas_guardar` (recorta periodos cerrados en vez de rechazar),
  `sp_vx_minado_revisar` (PARO_SIN_FIN solo si hubo marcha posterior; no marca lotes/tramos en transición ni en curso al fin de mes),
  `fn_vx_lote_condicion(@mes)` nueva: condición calculada **EN_TRANSICION / TRASLADADO** con `estado_mostrado`
  («EN PROCESO · en transición desde julio»). Se decidió condición calculada, no sexto estado (no rompe los procedimientos).
- **Decisiones del usuario (09/12):** planta 24/7 todos los días; CERO en banco sin lecturas en su toma (solo si se conecta al nodo del
  banco; el modelo no lo tiene); lotes abiertos al cierre de mes no son error; **minado sin .bak ni reversas, pruebas básicas**;
  se vacía julio aunque estaba conforme, con la condición de que **toda falla se pueda corregir desde la consola de errores**
  (cambiar fecha y cambiar estado del lote).
- **Generador escrito, NO corrido** (agente 09; solo `bash -n` y PARSEONLY): `database/scripts/generador/` (`corre_mes.sh`, `lib.sh`,
  `00_vaciar_jul_ago.sql`, `10_calendario_programa`, `20_lecturas.sh`, `30_derivar_resolver`, `40_produccion.sh`, `50_mantenimiento.sh`,
  `60_cierre_revision.sh`, `plan_lotes.inc.sql`, `estancias_banco.inc.sql`). Uso: `bash corre_mes.sh cuenta` (cuenta y deshace);
  `CONFIRMO=SI bash corre_mes.sh prueba 2026-07-02`; `CONFIRMO=SI bash corre_mes.sh completa` (1–1,5 h).
Tareas, en este orden (ciclo del marco: agente → revisión Opus → «sí» → corrida):
1. **Revisión Opus del generador** (no hecha). Riesgos que dejó el agente: PIEZAS se inserta directo en `Mediciones` (única inserción
   de negocio directa); `sp_vx_produccion_programa_cargar` quizá rechace un lote de julio con fin en agosto; `plan_lotes.inc.sql` replica
   reglas de `40_produccion` (si divergen, marcha fuera de lote); faltan 1 sonda «no vuelve» en julio; huérfanas 10 en total; reapertura
   de ciclos de motor tras borrar órdenes sin probar; `20_lecturas` re-envía todo con tomas en banco (lento, idempotente).
2. «sí» → `cuenta` y `prueba 2026-07-02` (revisar `marcha_fuera_de_linea_activa = 0` y `piezas > 0`); luego «sí» → `completa`.
   Esperado en `sp_vx_minado_revisar`: solo los provocados (interrupción, bajón, lecturas sin identificar/huérfanas, sondas).
3. Verificador Sonnet aparte (no el que escribió el generador).
4. **Consola de errores** (agentes 08 y 07): tabla por dominio (Lotes: Lote · Línea · Producto · Inicio/Fin prog. · Inicio/Fin real Col ·
   Estado/condición · conformidad en palabras; Paros: equipo, inicio, fin, clasificado), resumen del lote, botones «Aceptar como está»,
   «Recalcular», «Borrar fila», «Cambiar fecha» y **«Cambiar estado del lote»** (`sp_vx_produccion_lote_accion`). Catálogo:
   `LOTE_VENCIDO_SIN_CERRAR` sugiere trasladar/cancelar, no CORRER. Cada código del catálogo con al menos una acción que lo resuelva.
5. Pestañas en paralelo (07) con julio y agosto en `localhost:5173`; luego Administración tanda 2 (Tablas, Roles/permisos).
- Archivos a leer: esta sección, `GENERADOR_JUL_AGO.md`, `database/scripts/generador/*` (por partes), `R__fn_vx_lote_condicion.sql`,
  `apps/frontend/src/modules/admin/ErroresMinadoPage.tsx` (tarea 4).

## (Reemplazada por la del 10/12) Siguiente conversación (14/12/2026) · lotes de julio a agosto, tabla de errores por lote y Administración tanda 2
Hecho el 09/12 (sin commit: guion 32 y esta nota; commit con «aprobado»):
- Guion `database/scripts/32_minado_correccion_en_bloque.sh <AAAA-MM> [usuario] [--vista]`: aplica la `AccionSugerida` del catálogo
  a los errores ABIERTOS de un mes con `sp_vx_minado_accion`. **Solo se corre cuando el usuario lo pide ese mes** (no es paso fijo;
  la norma «errores de siembra se listan y se sigue» no cambia). Corrido en julio tras respaldo
  `C:\Users\Public\vertex\VERTEX_PRUEBA-antes-s32-20261209.bak`: 44 PARO_CLASIFICADO_ANTES_DEL_FIN corregidos (clasificado_en =
  COALESCE(fin, inicio) + 5 min), 4 cancelados (1 bajón, 3 interrupciones); 39 siguen ABIERTOS porque «Correr» no los resuelve:
  31 LOTE_VENCIDO_SIN_CERRAR, 5 PARO_SIN_FIN, 3 SESION_HUERFANA_SIN_REATRIBUIR. Julio: 44 CORREGIDO / 5 CANCELADO / 39 ABIERTO.
- Análisis de los 31 lotes (todos PROGRAMADO, sin inicio/fin real; solo 10 filas en ProduccionLoteFechas; 0 en tramos, LoteEquipo,
  LoteMes, LoteCierre): no entran en energía ni m² (los cálculos van por ProduccionTramos). El filtro del minado es correcto.
  En la base solo hay programa de julio: línea 1 terminó 6 y le queda 1; líneas 2–6 no arrancaron ninguno (5–7 lotes, 340–504 h).
  Efecto real: `sp_vx_lote_siguiente_elegir` (modo SIGUE) toma el PROGRAMADO más antiguo de la línea.
Tareas, en este orden (ciclo del marco: agente → revisión Opus → «sí» → corrida):
1. **Decisión del usuario (09/12):** los 31 lotes sin arrancar abren agosto. Trasladarlos con el procedimiento normal
   `sp_vx_programa_modificar` (guarda historial), cada línea desde el 01/08 06:00 Col, encadenados en su orden. No usar el
   «Cambiar fecha» del minado ni borrar. Luego revisar julio de nuevo (deben cerrarse los 31 errores). Va con el bloque 6 de
   producción de agosto. El informe de julio mostrará líneas 2–6 sin producción (cierto según los datos).
2. Defecto del catálogo: `LOTE_VENCIDO_SIN_CERRAR` sugiere CORRER, pero `sp_vx_lotes_vencer` solo sella EN_PROCESO; la sugerencia
   debe ser trasladar o cancelar el lote (`sp_vx_produccion_lote_accion` CANCELAR existe: PROGRAMADO → CANCELADO con nota, auditado).
   Revisar también por qué CORRER no cierra los 5 PARO_SIN_FIN ni las 3 huérfanas (¿filtro o datos?).
3. Tabla «Errores del minado» rehecha (pedido del usuario): en vez de Fecha/Tabla/Clave/Descripción/Detalle técnico, columnas del
   dominio por tipo. Lotes: Lote · Línea · Producto · Inicio prog. · Fin prog. · Inicio real · Fin real (fecha y hora Col) · Estado
   · Conformidad en palabras («No arrancó», «Terminó 1 día tarde»), con fechas editables. Paros: equipo, inicio, fin, clasificado.
   Resumen del lote (todo lo ligado, no cada 5 min) antes de decidir; botones con nombre claro y explicación: «Aceptar como está»
   (hoy Cancelar: no borra nada), «Recalcular» (hoy Correr: corre el procedimiento de la tabla), «Borrar fila» (hoy Eliminar:
   solo si nada depende), «Cambiar fecha». Reutilizar `sp_vx_produccion_lote_detalle` si sirve.
4. Administración tanda 2: Tablas (60 tablas por sector) y Roles/permisos (`PermisosPestana`, `VER_COSTOS`).
- Archivos a leer: esta sección y «Administración · tanda 1»; `database/procedures/R__sp_vx_minado_accion.sql`,
  `R__sp_vx_programa_modificar.sql`, `R__sp_vx_lote_siguiente_elegir.sql` (líneas 88–100); frontend
  `apps/frontend/src/modules/admin/ErroresMinadoPage.tsx`.

## Administración · tanda 1 (hecha 09/12; commit con permiso del usuario)
- Base (09): `sp_vx_minado_accion` con `WITH EXECUTE AS OWNER` (actor por `@Usuario`, respaldo `ORIGINAL_LOGIN()`); guion
  `database/scripts/31_admin_minado_permisos_utf8.sh` (local, `sqlcmd -E -f 65001`) corrido en `VERTEX_PRUEBA`: catálogo 33 y
  errores 87 ABIERTO / 1 CANCELADO sin mojibake; ELIMINAR como `app_demo_user` ya no da error 229 (probado con ROLLBACK).
  El control del guion dice «NO EXECUTE» porque solo mira permiso por objeto; `app_demo_user` sí ejecuta (por rol).
- Backend (08): `GET /api/admin/cierres`, `GET /api/admin/modelos` (dominio `admin-modelos`), `/api/admin/espacio` con `grupos` y
  `limiteMb`; token con `nombre` y `correo: null`. tsc limpio, vitest 196/196.
- Frontend (07): `src/modules/c3/admin/` (AdminC3, ArbolAdmin, Cierres, EspacioAdmin, Modelos, Usuarios) reemplaza la consola
  embebida; Registros y Errores del minado reutilizan los de la consola; «Cancelar» pide confirmación. Roles y Tablas «En
  construcción · tanda 2». Modelos abre el modelo con mapa (GA500). tsc, vitest 137/137, build. Probado a 1366×768 sin errores.
- Pendiente tanda 2: Tablas (60 tablas, sectores) y Roles/permisos (`PermisosPestana`, `VER_COSTOS`); botones de copias/purga
  sin endpoint; Registros y Errores con estilo claro de la consola dentro del C3.

## (Hecha) Siguiente conversación (13/12/2026) · S4 · siguiente pestaña con julio: Administración
- Dashboard **aprobado** (09/12, commit «F07: S4 · barra…»). Siguiente según el orden del plan (línea «S4 (22 sesiones)»): **Administración**
  (2 sesiones), que incluye corregir los defectos de «Errores del minado» (permisos con `EXECUTE AS OWNER`, codificación `-f 65001`,
  confirmación de «Cancelar») y la Administración del boceto. Si el usuario prefiere, Equipos + Gráficas reutilizan el contrato de series.
  Mismo ciclo: 08/09 → 07 → revisión Opus → `localhost:5173` → «sí» → «aprobado».
- Barra aprobada por el usuario (09/12): pestañas del mismo ancho, sin números ni ⚙, letra 13/12,5/12/11,5 px («Energía y costos» en dos
  renglones está bien); menú de usuario con silueta ▾ (nombre, Modo claro/oscuro, Cerrar sesión; correo preparado y oculto); Movimiento y
  anillos Batería/Disco apagados con `MOSTRAR_EN_BARRA` (Batería pendiente: el nodo se alimenta de 110 V, el usuario confirmará si hace
  falta); «Usuarios» en Administración; Señales: el administrador ve «Espacio de la base» en lugar de «CERO en marcha».
- Pendiente pequeño de backend: firmar el nombre (y luego el correo) en el token para que el menú no muestre solo el login.
- Reutilizar el contrato de series (`/api/series`, `/api/dashboard/resumen`, `src/contracts/series.ts`). No usar `/api/equipos`.
- Correcciones del Dashboard hechas el 09/12 (pedidas por el usuario): plano con todos los CEROS (C01–C10; 014/022/037/035 ya salen),
  fechas de ciclo solo en el globo (ya no se montan sobre «Sonda»), tendencia Resumen | Detalle, anillos Batería/Disco **solo para el
  administrador** (decisión del usuario), botones Movimiento y modo claro/oscuro (claro por defecto, como el boceto), cabe a 1366×768.
  Ningún nodo de `VERTEX_PRUEBA` tiene `bateria_pct` → el anillo dice «no aplica». Falta probar la dona por ciclos con CERO-035 (L4-C10).
  Supuestos del 08 a confirmar: umbral de temperatura 65 °C fijo en código (no está en la base), RSSI con
  el nodo vigente hoy, SIN_SENAL no se calcula.
- Pendiente de piezas comunes: permisos por pestaña (`PermisosPestana`, `VER_COSTOS`) y matriz de roles del boceto.
- El panel del navegador pierde la sesión al recargar (token en memoria): pedir al usuario el login `admin` una vez y no recargar.

## (Hecha) Siguiente conversación (12/12/2026) · S4 · pestaña Dashboard con julio
Hecho el 09/12 («sí» del usuario; SIN commit hasta «aprobado»; probado en `localhost:5173` con CERO-011 a 1600 px, sin errores de consola):
- Backend (agente 08): `src/domains/series/` con `GET /api/series` y `GET /api/dashboard/resumen`; tsc limpio, vitest 19/19; julio < 0,5 s.
  Estados: MANTENIMIENTO > EVENTO (FALLA/SOBRECARGA) > ENCENDIDO (`SesionesMarcha` no DESCARTADA) > APAGADO; ciclos cortan en
  mantenimiento con `reinicia_ciclo`. Temperatura del inversor (`temp_motor_max_dc`). Instantes en ISO UTC.
- Frontend (agente 07): `modules/c3/Dash*` + `contracts/series.ts`; tsc, vitest 117/117, build. CERO-011: 500 h encendido / 244 h apagado
  (= 744 h), 29 bloques, tendencia hasta el 23/07, nominal 2,7 A, umbrales 65 °C y −75 dBm.
Decisión del usuario (09/12): **opción 1**, pestaña por pestaña con datos reales de julio (`VERTEX_PRUEBA`), empezando por el
**Dashboard**. Nada de pasar primero el boceto con datos simulados. Ciclo: agente 08 (consulta/ruta) y 07 (pestaña igual al boceto),
Opus revisa, se muestra en `localhost:5173`, «sí» del usuario; commit con «aprobado»; push solo con permiso.
- Archivos a leer: esta sección; en el boceto `boceto_C3/boceto_C3_trabajo.html` solo la vista Dashboard (buscar `dash` con grep, no
  leerlo entero) y la tanda «Cabecera y Dashboard» de `CAMBIOS_boceto_C3_08dic_arbol.md`.
- Pieza común que entra con el Dashboard: **contrato de series** sobre `LecturasInversor5min`/`LecturasNodo5min` por CERO, con
  `SesionesMarcha` y `EventosInversor` (lo reutilizan Equipos, Gráficas y Energía). `/api/equipos` actual lee el modelo viejo: no usarlo.
  Fechas Desde → Hasta y botones de variables en la cabecera; «Actualizado HH:MM» arriba a la derecha; dona con medidas del DonutPanel.
- Pendientes de piezas comunes (después): permisos por pestaña (`PermisosPestana`, `VER_COSTOS`) y matriz de roles del boceto (hoy
  Gráficas y Administración solo con `puedeVerConsola()`).
- Servidores `vx-backend`/`vx-frontend` pueden estar corriendo desde otra conversación (3000/5173); se reutilizan. Login `admin` lo hace el usuario.

## (Hecha) Siguiente conversación (11/12/2026) · S4 · piezas comunes del C3
Hecho el 09/12 («sí» del usuario al plan; SIN commit; probado en `localhost:5173` contra `VERTEX_PRUEBA`):
- Backend (agente 08): `apps/backend/src/domains/arbol/` (routes, controller, service, repository, `tests/arbol.spec.ts` 2/2),
  `GET /api/arbol` para cualquier usuario autenticado; montado en `src/app.ts`; spec registrado en `vitest.config.mts`; tsc limpio;
  consultas 0,49 s. Estado del CERO derivado de `SesionesMarcha` (abierta = MARCHA, cerrada = PARO; la base no guarda estado vigente).
  Lote = `ProduccionLotes` EN_PROCESO (hoy ninguno → null). `nodo_mac` sin dos puntos. Bancos 1–2 vacíos; Disponibles 10 sin caja.
- Frontend (agente 07): `src/modules/c3/` (`C3Page.tsx`, `ArbolC3.tsx`, `Senales.tsx`, `seleccion.tsx`, `Emergente.tsx`,
  `arbol.service.ts`, `c3.module.css`, `c3.test.tsx`), `src/contracts/arbol.ts`; `App.tsx` entra a C3 tras el login;
  `consola/ConsolaPage.tsx` con prop `embebida` (Administración = consola antigua, para no perder «Errores del minado»; la
  Administración del boceto llega después). tsc, build y vitest 107/107. Opus corrigió el orden de pestañas al del boceto
  (Dashboard 01 … Red 08, Gráficas 09, ⚙ Administración); entrada en Planta.
- Probado en el navegador: aviso «¿Pasar a Línea 2?», cierre con clic afuera, Esc limpia, tecla 3 → Equipos pide CERO. Defecto 3 de la
  lista de abajo resuelto. Las demás pestañas son marco vacío «En construcción» (el usuario lo notó; se aclaró y eligió la opción 1).
- Señales al pie: criterio provisional del agente 07 (MARCHA/OPERA; nodo sin señal si `rssi_ts` > 12 min; con julio, todos sin señal).

## (Anterior) Piezas comunes · contexto del 09/12
Decisión del usuario (09/12, tarde): la aplicación en `localhost:5173` debe ser el **boceto C3 aprobado** conectado al backend y a
`VERTEX_PRUEBA`, y se trabaja siempre sobre él. Se arranca S4 por las **piezas comunes** (barra, árbol único, selección global,
emergentes que se cierran con clic afuera). Ciclo del marco: agente 07/08 (Sonnet) escribe, Opus revisa, el usuario ve en local y da «sí».
- Archivos a leer: esta sección, «Plan aprobado» (inventario por pestaña) y `boceto_C3/boceto_C3_trabajo.html` (+ `CAMBIOS_boceto_C3_08dic_arbol.md`).
- Servidores: `vx-backend` y `vx-frontend` pueden estar ya corriendo desde otra conversación (puertos 3000/5173); se reutilizan.
- Login local: usuario **`admin`** (sin correo; con correo o usuario personal da «Credencial sin usuario activo» y 5 fallos en
  15 min bloquean la IP aunque luego la clave sea correcta — es a propósito). El panel de la app no comparte sesión con Chrome.

Resultado de la prueba de «Errores del minado» sobre julio (09/12; SIN commit; todo en `VERTEX_PRUEBA`):
| Acción | Caso | Resultado |
|---|---|---|
| CANCELAR (aceptar el error) | lote 120 | **Bien**: error 55 CANCELADO por admin, contador 88→87. No pide confirmación. |
| CORRER | interrupción 17 | **Bien**: corrió `sp_vx_interrupciones_revisar`; sigue ABIERTO (falta causa, correcto). |
| CAMBIAR_FECHA | lote 117, fin_prog → 02/08 06:00 Col | **Falla**: «UPDATE permission denied on ProduccionLotes»; se revirtió. |
| ELIMINAR | paro 232 | **Falla**: «DELETE permission denied on Paros» (error 229). |
Defectos a corregir (agente 09 / 07, revisión Opus, con «sí»; antes de la conformidad de julio):
1. Permisos: `app_demo_user` no tiene UPDATE/DELETE directos y `sp_vx_minado_accion` usa SQL dinámico (rompe el encadenamiento de
   propietario). Arreglo propuesto: `EXECUTE AS OWNER` en el procedimiento (o firma por certificado), no GRANT a la tabla.
2. Codificación: textos de `sp_vx_minado_revisar` / `sp_vx_minado_accion` y del catálogo de chequeos salen como «BajÃ³n», «Ã­».
   Reinstalar con `sqlcmd -f 65001` y regenerar los `Detalle` de julio (revisar de nuevo).
3. Interfaz: con 7 pestañas la última («Errores del minado») queda tapada por los indicadores Batería/Disco a ~1300 px.
   Queda resuelto si la barra del C3 la reemplaza en S4; si no, que la barra se ajuste.
4. «Cancelar» resuelve sin confirmación (las otras sí la tienen); decidir si se pide.
Siguen pendientes de la sección anterior: recuperar los 39 disparadores desde el `.bak` del 10/12 (`VERTEX_PRUEBA_ANTES`, con «sí»),
revisión Opus del frontend del minado, commit con «aprobado» (todo lo de la V033 sigue sin commit) y la V034 de producción.

## (Hecha en parte) Siguiente conversación (10/12/2026, noche) · probar la pestaña «Errores del minado»
Hecho («sí» del usuario; SIN commit; solo en `VERTEX_PRUEBA` local):
- **V033 = registro del minado** (la de producción pasa a **V034**). Agente 09 escribió, Opus revisó:
  `migrations/V033__registro_minado.sql` (MinadoCorrida, MinadoFila, MinadoChequeo con 32 chequeos, MinadoError; interruptor
  `MODO_DEMO_SIN_SELLO = 1` + `fn_vx_modo_demo()`; 32 disparadores no_borrar/inmutable/solo_insertar recreados que en modo demo
  dejan pasar), `procedures/R__fn_vx_minado_filas.sql`, `R__sp_vx_minado_indexar.sql`, `R__sp_vx_minado_revisar.sql`,
  `R__sp_vx_minado_accion.sql` (CAMBIAR_FECHA 2026–2027 con lista blanca, CORRER con procedimientos normales, CANCELAR, ELIMINAR),
  `scripts/30_revertir_V033.sql`, `tests/V033_registro_minado_pruebas.sql` (**49/0**). Intercalación: tempdb local Latin1 → COLLATE DATABASE_DEFAULT.
- Julio indexado sin captura (corrida 3, 2.080 filas) y revisado (0,6 s): **88 errores abiertos** — PARO_CLASIFICADO_ANTES_DEL_FIN 44,
  LOTE_VENCIDO_SIN_CERRAR 32, PARO_SIN_FIN 5, INTERRUPCION_SIN_RESOLVER 3, SESION_HUERFANA_SIN_REATRIBUIR 3, BAJON_SIN_RESOLVER 1.
- Backend (agente 08): `apps/backend/src/domains/admin-minado/` (5 rutas `/api/admin/minado/...`, solo ADMINISTRADOR) + `src/app.ts`; tsc limpio.
- Frontend (agente 07): `apps/frontend/src/modules/admin/ErroresMinadoPage.tsx`, `minado.service.ts`, `minado.module.css`; pestaña en la
  consola (`consola/ConsolaPage.tsx`, `BarraL.tsx`, `BarraConsola.tsx`, `comun.tsx`, `planta.test.tsx`); tsc, build y vitest 79/79.
- Usuario `admin` de `VERTEX_PRUEBA` no tenía contraseña: el usuario se la puso con un guion local (sin guardarla). El login quedó con
  bloqueo de IP 15 min por intentos fallidos (se levanta solo; no se borra `Auditoria`).
- **Falla de Opus:** el respaldo de los disparadores antes de la V033 no se guardó (opciones de sqlcmd incompatibles). La reversa 30 usa
  el texto de las migraciones.

Qué sigue, en este orden:
1. Arrancar `vx-backend` y `vx-frontend` (`.claude/launch.json`), entrar como `admin` en `localhost:5173`, abrir «Errores del minado»
   y probar una acción de cada tipo sobre julio.
2. Con «sí»: restaurar el `.bak` del 10/12 como `VERTEX_PRUEBA_ANTES`, sacar las definiciones de los 39 disparadores a
   `database/respaldos/disparadores_antes_V033.sql` y borrar esa base.
3. Revisión de Opus del frontend (conversión hora Colombia ↔ UTC, confirmaciones). Commit con «aprobado» (incluye lo anterior sin commit).
4. V034 de producción (diseño en «Rediseño de producción por mes y prueba local»; el punto 5 del interruptor ya está en la V033).

## (Hecha) Siguiente conversación (10/12/2026, tarde) · registro del minado y pestaña de errores
Hecho en esta conversación («sí» del usuario):
- Marco nuevo `Desktop\MARCO_DE_TRABAJO_VERTEX` (copia de `MARCO_DE_TRABAJO_IA` + `CLAUDE.md` propio arriba) con el proyecto
  completo en `06_PROYECTO` (copia de VERTEX.APP con git; VERTEX.APP queda como respaldo local). Un agente Sonnet por carpeta escribe;
  Opus revisa antes de ejecutar e informa; el usuario da el último «sí».
- SQL Server del PC actualizado a **2025 Enterprise Developer** (17.0, misma versión que el servidor); `StratumDB` (vacía) borrada.
- `VERTEX_PRUEBA` restaurada en local desde `.bak` del 10/12 (huella verificada; 119 tablas; usuarios enlazados). `.bak` en
  `database/respaldos/` (fuera de git). `VERTEX_DEMO` sin tocar.
- Backend local con `apps/backend/.env` → `VERTEX_PRUEBA` (`/health` = conectada); dashboard en `localhost:5173`
  (configuraciones `vx-backend` y `vx-frontend` de `.claude/launch.json`). Falta entrar con un usuario y ver julio.
- ESTADO compactado: se quitaron las secciones «(Anterior)» (siguen en git).

Qué sigue, en este orden (cada corrida pide «sí»; commit con «aprobado»; push solo con permiso):
1. **Registro del minado:** cada fila que inyecta el minado queda indexada con su número de fila; las pruebas marcan error por fila
   sin detenerse. Agente 09 (Sonnet) escribe la tabla/migración; Opus revisa antes de ejecutar.
2. **Pestaña del administrador** que muestra solo las filas con error (julio: RED_LOCAL, huérfanas, paros, etc.), con la explicación
   de Opus y acciones: cambiar fecha, correr, cancelar, eliminar; modifica directo la base local. Agentes 08 y 07 (Sonnet).
3. **V033** (diseño en «Rediseño de producción por mes y prueba local») y sellos apagados (dec. 115).
4. Corte de mes de julio; sus errores caen en la pestaña. Verificador aparte.
- Pendiente de «aprobado»: commit de lo que está sin commit (V032, bloques 4–5, marco, `.gitignore`).
- Se pueden borrar ~4 GB: `C:\Users\Public\vertex\sql2025` y la copia del `.bak` en `C:\Users\Public\vertex`.

## (Hecha en parte) Siguiente conversación (10/12/2026) · base local, V033 y pantalla de corrección
1. Traer `VERTEX_PRUEBA` del servidor (copia de seguridad `.bak` → restaurar en el SQL Server local; scp; sin tocar `VERTEX_DEMO`).
   Backend local apuntando a la base local (`.env` de prueba, no versionado) y dashboard en `localhost:5173`.
2. Escribir y aplicar la V033 y sus procedimientos (diseño en «Rediseño de producción por mes y prueba local»); apagar sellos y bloqueos.
3. Correr el corte de mes de julio y revisar el reporte por línea × lote (desde–hasta, m², kWh, equipos, costo).
4. Lista de errores de minado de julio (lote, fecha, motivo, cómo corregir) y pestaña de administrador para corregirlos (frontend + backend).
5. Verificador aparte (Sonnet que no escribió la V033). Cada corrida pide «sí»; commit con «aprobado».
- Archivos: `DECISIONES_CERRADAS.md` (113–116), este ESTADO (sección «Rediseño…»), `database/procedures/R__sp_vx_cierre_mes_archivar.sql`,
  `R__sp_vx_produccion_lote_cerrar.sql`, `R__fn_vx_lote_equipo_mes.sql`, `R__sp_vx_compilacion_mensual.sql`, migraciones V030/V031/V026.

## (Hecha 11/12) Siguiente conversación (11/12/2026, 20.ª) · paros abiertos de L3, guion de tramos, luego L5 y L6
- **Hecho (sin commit):** `database/scripts/minado_L3_lote2/` (agente 09, revisado por Opus; etapa 35 nueva borra avisos falsos de otras líneas; etapa 45
  borra y resiembra MED-L3 desde el 15/07) y verificador 13 `database/scripts/verificar_L3_lote2.sql` (39 ok / 2 fallos aceptados: motores giran en el
  cambio de referencia / 4 avisos). Corrida completa: L3-2607-02 Solera 16/07 08:45→11/08 08:45 Col, 1.227.778 piezas exactas; jul 132.901 m² 2.215 kWh,
  ago 88.099 m² 1.498 kWh; 0 SIN_DATOS de CEROS de L3; L2/L5/L6 iguales; 033/056 (L2) devueltos a PENDIENTE a mano (el detector los cerró).
- **Norma nueva (usuario, 11/12):** todo es demo; un dato sembrado mal se corrige directo (borrar, mover, cambiar, sin historial ni dilema). Solo los
  procedimientos no se tocan para acomodar el minado. Está en `06_PROYECTO/CLAUDE.md` y en la memoria.
- **Abierto 1:** 23 paros EQUIPO SIN_SENAL_WIFI abiertos en L3 desde 16/07 13:00 UTC (MT-041..060, 070D ×2, 008, 065), enlazados a SesionesMarcha
  del lote 1 (FK_SesMar_paro impide el DELETE). Ver por qué el cierre de sesiones al cambiar de lote los deja abiertos (¿procedimiento?) y corregir.
- **Abierto 1 CERRADO (11/12, «sí», commit `717166f` previo; guion sin commit):** eran 24 paros, no 23. Causa: la corrida de julio cortó las
  sesiones de L3 a las 16/07 13:00 con SIN_SENAL y el cierre automático exige una sesión que empiece *después* del paro (008/065 reanudan a las
  13:00:00 exactas; 070 apagado; MT sin simular). `minado_L3_lote2/70_paros_abiertos.sql` (agente 09, revisado y simulado): 26 sesiones
  SIN_SENAL→PARADA (incl. 3810/3822 de 059), 22 paros borrados (008, 065, MT-041..060), 1589/1590 (070) abiertos CONFIRMADO causa
  STANDBY_PRODUCCION. L2/L5/L6 iguales. Para L5/L6: incluir esta etapa en su guion. Defecto posible del procedimiento (plantear aparte): un paro no cierra si la siguiente
  sesión empieza en el mismo instante (`s.inicio > p.inicio`).
- **Tramos (usuario, 11/12, «sí»):** los MT no paran nunca (ni cambio de referencia ni de formato; sin mantenimientos): su consumo en esos
  cambios es la energía sin producción del lote. Línea apagada (hoy L1 y L5) = MT sin consumo; no tocar baliza/sonda de CEROS ya minadas.
  Sembrar eventos leves repetidos (temperatura, potencia, corriente) que crezcan, por debajo del 30 % (tope = evento permanente). Cada tramo
  independiente: guion por línea/MT/rango, sin totales guardados.
- **Abierto 2 HECHO (11/12, «sí»; sin commit):** `database/scripts/minado_tramos/` (agente 09, revisado por Opus). MT de L2 (01/07–05/08) y L3
  (16/07–11/08) minados: a 5 min hasta L2 14/07 05:00 y desde ahí a 20 min (usuario: acelerar; `@cad` en plan.inc; energía ×4 por envío; horas de
  marcha de los MT a ¼ desde el corte, aceptado). L5/L6 ya llegaban al fin de datos; L1/L4 apagadas sin filas. 0 paros de MT; 1 sesión continua
  por MT (etapa 25 nueva une las sesiones que la captura partía con SIN_SENAL en cortes de día); regla 30 % máx. 7,5 % (MT-022). MED-L2/MED-L3
  recalculados (etapa 45, ahora dentro de `completa`). Lo fuera del alcance, igual antes/después. Falta: verificador independiente y `corte_mes`
  jul/ago para que la energía de los MT entre a `ProduccionLoteMes`.
- **Lentitud de la captura en L2 (informe `INFORME_LENTITUD_CAPTURA_L2.md`):** defecto de `sp_vx_huerfanas_reatribuir` (`INSERT #anc` recorre
  `PK_LectInv5` hacia atrás desde el final de la tabla; no usa `IX_LectInv5_toma`): ~20 s por llamada en L2, ~4 s en L3, crece con los meses.
  **Aplicado (11/12, «sí»; sin commit):** `WITH (INDEX (IX_LectInv5_toma))` en `p` y `x` de la rama con rango; aplicado en VERTEX_PRUEBA.
  Prueba MT-022 un día: 1.522 ms → 19 ms, mismo resultado; `tests/S3_regla_sonda_pruebas.sql` 17 OK / 0 FALLO. Falta en VERTEX_DEMO (S11).
- **Análisis de tablas (informe `ANALISIS_ESQUEMA_TABLAS.md`, agente Opus independiente):** 124 tablas; objetivo razonable ~61. Opción A
  (limpieza a ~102, sin re-minar, ~30 sp) más adelante; opción B (consolidación a ~62) al crear la base real tras el sello de noviembre.
  Sin decisión del usuario todavía.
- **Abierto 2:** un solo guion de motores de tramo para todas las líneas y meses (mismo perfil de consumo, siguiendo los lotes); luego recalcular los
  medidores (MED-L3 baja de ~5.000 a ~1.300–2.000 kWh/semana sin tramos).
- **Para L5 y L6:** guardar el estado de los CambiosEstado de las demás líneas antes y devolverlo al final (el detector con fecha atrás cierra avisos
  verdaderos); borrar sus SIN_DATOS falsos (detectado 21/07, cerrado antes); nodos de todas las cajas enviando; apagados solo sonda.
- **Abiertos de antes:** interrupciones 92/93 de L2 (4 errores) se cierran desde la consola. No abrir la Bandeja durante un minado.
- **Siguiente:** «aprobado» → commit de lo de hoy; luego abierto 1 → abierto 2 → L5 (Crosella) y L6 (Itria) con el guion de L3.
- **Archivos a leer:** esta sección, `database/scripts/minado_L3_lote2/README.md` y `SEGUIMIENTO_SIEMBRAS.md` (filas 29–34).

## (Hecha 11/12, pasos 1 y 2) Siguiente conversación (11/12/2026, 21.ª) · verificar tramos, corte de mes, luego L5 y L6
- **Hecho en la 20.ª (commit de hoy):** abierto 1 (paros de L3, `minado_L3_lote2/70_paros_abiertos.sql`), abierto 2 (MT de L2 y L3,
  `database/scripts/minado_tramos/`, cadencia 20 min desde L2 14/07), índice forzado en `sp_vx_huerfanas_reatribuir` (×80 más rápido) e
  informes `INFORME_LENTITUD_CAPTURA_L2.md` y `ANALISIS_ESQUEMA_TABLAS.md`. Detalle en la sección de la 20.ª, arriba.
- **Paso 1 (HECHO 11/12, 21.ª):** `database/tests/verificar_tramos_qa.sql` (agente aparte, solo lectura) → 361 OK / 37 FALLA, ninguna de fondo:
  sesión única, 0 paros, huecos ≤ 5/20 min, 0 lecturas con línea apagada, regla 30 % máx. 9,2 %, FUERA idéntico a la corrida (el «ATENCION» era falta
  de `antes.out`). Fallas aceptadas: SIN_SENAL de los 20 MT de L2 el 05/08 19:00 (fin de datos de L2; los CEROS cierran igual), MEDIDOR literal ±1 %
  (por diseño la cobertura es 0,60–0,74 ± 3 %; MEDIDOR_FACTOR 11/12, MED-L3 29/07 a 6,55 %), energía 4,6–4,8× en los 4 MT con sobrecarga.
  Corregido directo: MT-022/029 disparaban la regla del 30 % en la 1.ª hora (`minado_tramos/80_correccion_inicio.sql`, 4+4 lecturas normalizadas,
  4 eventos borrados, estados recalculados; mejora 28). Siguiente: paso 2.
- ~~Paso 1~~ (enunciado original): verificador independiente de los tramos (agente aparte; norma minero/verificador): 1 sesión continua por MT, 0 paros, hueco ≤ 20
  min, regla 30 % < 30 %, energía ×4 en lo de 20 min, MED-L2/MED-L3 coherentes con las lecturas, nada fuera del alcance cambiado.
- **Paso 2 (HECHO 11/12, 21.ª):** `database/scripts/minado_tramos/90_corte_mes.sql` (agente 09; simulado y aplicado con `-v CONFIRMAR=1`, salida
  `90_salida.txt`): guarda 0 diferencias fuera de `kwh_total`/MT; kWh de MT en `kwh_total` cuadran 1,0000 en los 6 lote×mes de L2/L3 (L3-2607-01 ya los
  traía). `costo_energia` sigue solo con CEROS (así está el sp). Siguiente: paso 3.
- ~~Paso 2~~ (enunciado original): `corte_mes` jul y ago (con foto antes/después de las demás líneas) para que la energía de los MT entre a `ProduccionLoteMes`.
- **Paso 3:** L5 (Crosella) y L6 (Itria) con el guion de L3: incluir la etapa 70 (paros abiertos), los tramos con `minado_tramos`
  (`@cad` 20, sin paros, línea apagada sin consumo) y la etapa 25 (unir sesiones); guardar y devolver los CambiosEstado de las demás líneas.
- **Pendientes de decisión del usuario:** opción A de limpieza de tablas (más adelante); defecto posible de `sp_vx_paros_revisar` (no cierra un
  paro si la sesión siguiente empieza en el mismo instante). Interrupciones 92/93 de L2 se cierran desde la consola.
- **Archivos a leer:** esta sección, `database/scripts/minado_tramos/README.md` y `database/scripts/minado_L3_lote2/README.md`.

## (Hecha 12/12) Siguiente conversación (11/12/2026, 22.ª) · L5 y L6
- **Hecho en la 21.ª:** verificador de tramos (361/37, fallas aceptadas), corrección MT-022/029 (`80_correccion_inicio.sql`, mejora 28) y
  `90_corte_mes.sql` aplicado (kWh de MT en `kwh_total` de L2/L3). Detalle en la sección de la 21.ª, arriba. Sin commit.
- **Paso 3:** L5 (Crosella) y L6 (Itria) con el guion de L3 (`minado_L3_lote2`): incluir la etapa 70 (paros abiertos), los tramos con
  `minado_tramos` (`@cad` 20, sin paros, línea apagada sin consumo; vigilar eventos leves en la 1.ª hora del ciclo, mejora 28) y la etapa 25
  (unir sesiones); guardar y devolver los CambiosEstado de las demás líneas. Ciclo: agente 09 escribe → Opus revisa y simula → «sí» → verificador
  aparte (reusar `database/tests/verificar_tramos_qa.sql` ampliando el alcance) → `90_corte_mes.sql`.
- **Pendientes de decisión del usuario:** opción A de limpieza de tablas; defecto posible de `sp_vx_paros_revisar` (no cierra un paro si la sesión
  siguiente empieza en el mismo instante); `costo_energia` solo con CEROS (los MT no suman costo). Interrupciones 92/93 de L2 desde la consola.
- **Archivos a leer:** esta sección, `database/scripts/minado_tramos/README.md` y `database/scripts/minado_L3_lote2/README.md`.

## Minado ago–dic hecho (12/12/2026, 22.ª, autónoma con permiso del usuario)
- **Generador:** `database/scripts/minado_mensual/` (PLAN.md manda; `corre_mes.sh` por mes y líneas, cuenta → completa; tramos con `minado_tramos`).
  Verificador aparte: `database/tests/verificar_minado_mes.sql` (agente 13, `:setvar MES/LINEAS`).
- **Minado:** L5/L6 lote 2 (Crosella / Itria) y agosto de las 4 líneas; septiembre–noviembre L2/L3/L5/L6 con 3–4 lotes por mes; diciembre hasta
  12/12 05:00 UTC con L4 encendida (01/12) y L5 apagada (07/12) en `CalendarioLineas`. CEROS a 5 min, MT a 20 min. Lotes del corte EN_PROCESO.
- **Mantenimiento:** fallas 060 (17/09 → correctivo 19/09), 069 (cruza 06/09, correctivo 01/10: caso de reacción tardía), 064 (cruza 20/10, falla
  04/11), 002 (falla 20/11), con relevo y vuelta al banco; preventivo trimestral en octubre (10 CEROS); 8 CEROS con preventivo vencido a propósito
  (010, 053, 002, 041, 003, 036, 064, 008); al 12/12 cerca del 30 %: 053 22 %, 036 21 %, 008 20 % (posible mantenimiento).
- **Correcciones directas (demo):** 20 paros falsos de MT-081..100; corte de julio rehecho (L6-2607-02); 8 preventivos de octubre quitados
  (`minado_mensual/correccion_preventivos_oct.sql`); `limpieza_final.sql` (paros cerrados, STANDBY, clasificaciones, inicio real de lotes en curso,
  34 SIN_DATOS falsos); `32_minado_correccion_en_bloque.sh` jul–dic + CANCELAR de las 9 guardas. **MinadoError: 0 abiertos.**
- **Aceptado (verificador):** CEROS giran en paros de línea; L3-2608-01 con 9 motores (faltaron 2 dobles; desde sept. se traen de L1/L4);
  paros STANDBY abiertos de CEROS conectados y apagados y el SIN_SENAL de 056 (demo); un CERO de más en marcha en algunos lotes (mejora 29).
- Ningún procedimiento `sp_vx_*` cambió. Sin commit.

## (Hecha 12/12, parcial) Siguiente conversación (12/12/2026, 23.ª) · revisar el minado en el dashboard
- Pendientes que siguen: mejora 29 (CERO de más en marcha), ajustar el verificador a los casos aceptados, commit con «aprobado».

## Revisión del minado y dona (12/12/2026, 23.ª)
- **Permisos autónomos RETIRADOS por el usuario (12/12):** vuelve el protocolo normal (plan → «sí» → ejecutar). Cambios de diseño: mostrar
  imagen antes de tocar código.
- **Hallazgos sin corregir (decisión del usuario: dejarlos por ahora):**
  1. L2 julio: los CEROS apagados 058 (hasta 21/07), 039/029/069/021 (hasta 05/08) no tienen lecturas de sonda (la siembra de julio no las
     hizo); el calendario del CERO arranca en su primera lectura. Corrección propuesta: sembrar sonda (seg_marcha 0), sin señal en sus
     ventanas de banco, y recalcular estados desde 01/07 (~25 mil filas; 45–60 min).
  2. `EstadoRegistros`/`EstadoCiclos` de los CEROS quedan en 2026-11-01 05:00 UTC (los MT llegan al 12/12): el procedimiento de estados no
     avanzó sobre nov–dic de los CEROS en el minado. Acumulado real al 12/12 (desde lecturas): 041 22,6 %, 053 22,3 %, 036 21,3 %, 008 20,1 %.
- **Dona del dashboard (SIN commit, NO aceptada):** backend `series.service.ts` cuenta ALARMA como EVENTO y devuelve `linea_tiempo`
  (tuplas [estado, a, b] en min desde `desde`; pruebas 22/22). Frontend `c3/DashDona.tsx`, `dashComun.ts` (`dDMH`), `dash.module.css`
  (`dbmes`), `contracts/series.ts`, `dash.test.tsx`: aro interno 64–74 por meses con muescas de 2°, nombres de mes, rayas de evento ≥ 1,2°,
  evento externo ≥ 6° (155 pruebas). **El usuario lo rechaza:** la separación entre meses debe verse claramente (≥ ~3 mm en pantalla) y con
  el color del fondo (oscuro en tema oscuro, blanco en claro), como en su dibujo a mano; las rayas rojas «como de manómetro» no son lo pedido.
  Queda para después: primero imagen y «sí»; decidir si se conserva o se revierte lo hecho (`git diff` en esos archivos).

## (Hecha 12/12, en diseño) Siguiente conversación (12/12/2026, 24.ª) · reducción de tablas (opción A)
- Protocolo normal (sin permisos autónomos). Tema: limpieza dirigida 124 → ~102 tablas (opción A de `ANALISIS_ESQUEMA_TABLAS.md`, §4);
  la consolidación a ~62 (opción B) sigue para antes de la base real.
- Pasos propuestos (cada uno con plan corto y «sí» del usuario):
  1. Respaldo `.bak` de `VERTEX_PRUEBA` (≈ 1,6 GB de datos; disco C con 29 GB libres) en `database/respaldos/` y `C:\Users\Public\vertex\`.
  2. Inventario de dependencias por tabla candidata (procedimientos, vistas, servicios del backend, frontend). Ojo: `Mediciones` tiene los
     datos reales del ESP32 de CERO-011: confirmar con el usuario antes de quitarla o migrarla.
  3. Una tabla (o una fusión) por vez: migración nueva (agente 09) → revisión Opus → «sí» → aplicar → pruebas backend/frontend y verificador.
  4. Al final: conteo de tablas, tamaño, `ESTADO.md` y commit con «aprobado».
- **Archivos a leer:** esta sección, `ANALISIS_ESQUEMA_TABLAS.md` (§ resumen y § 4) y `database/CLAUDE.md` (lo carga la app).

## Saneamiento del esquema, grupo por grupo (12/12/2026, 24.ª; solo análisis, sin cambios en la base)
- `VERTEX_PRUEBA` del servidor reemplazada por la local (12/12, 15:48; sin respaldo del servidor por decisión del usuario):
  124 tablas, 153 procedimientos, 3.999.287 lecturas; `.gz` local en `database/respaldos/VERTEX_PRUEBA-local-20261212.bak.gz`.
- Ruta elegida en análisis: consolidar por tandas hacia ~61–64 tablas (pasa por ~100 en la tanda 2), sin re-minado (datos se
  migran con la misma migración). Guardado nuevo propuesto: crudo N días, detalle 5 min con cortes configurables (`15,FIN`,
  `10,20,FIN`) y M meses, `ResumenDiario` por equipo para siempre (reabre dec. 11, 12–14, 16, 106, 113; pendiente de redactar).
- **Grupo Lecturas («sí» del usuario):** de 12 a 4 tablas + `ResumenDiario`. `Paquetes` (= PaquetesAdquisicion + RegistrosOriginales),
  `LecturasInversor5min` (+ `sonda_id`; sin `nodo_num`), `LecturasNodo5min` (+ `piezas_contador` acumulado y `sensor_obstruido_ms`;
  absorbe LecturasPiezasNodo), `LecturasMedidorEnergia` (se queda: consumo total de línea/factura). Se quitan Mediciones (antes
  repuntar 4 SP y 4 servicios y pasar lo real del CERO-011), MedicionesModificacion, LecturasInversorExtra, ConflictosAdquisicion,
  AvisosLecturasSinIdentificar, Sensores.
- Siguiente grupo: Planta, con las 5 secciones del usuario (Semielaborados, Prensas, Líneas de esmaltado, Hornos, Selección y empaque).
- **Grupo Planta («sí» del usuario):** de 19 a 11 tablas. Jerarquía Planta → Sección → Sistema → Tramo → Equipo.
  `Plantas` · `Secciones` (5: Semielaborados, Prensas, Líneas de esmaltado, Hornos de cocción, Selección y empaque; reemplaza Areas) ·
  `Sistemas` (tipo transporte/proceso/almacenamiento, «alimenta a»; Línea 1–6, bandas, atomizadores, prensas, hornos; reemplaza Lineas)
  · `Tramos` (de cualquier sistema de transporte, con orden y tipo) · `Lugares` (cualquier punto fijo de la planta; sin filas que repitan
  líneas) · `Cajas` (= ESP32: une CajasInversores, Nodos, Dispositivos; se quita AsignacionNodoCaja) · `Inversores` (absorbe Tomas y
  TomaPresencia: posición en caja, tiene toma, guardamotor, conectado) · `ModelosInversor` · `MapaRegistrosInversor` · `PuntosAcceso` ·
  `Balizas` (solo CEROS: postura y ubicación sin conexión). Lecturas: la principal pasa a clave (instante, inversor_num).
  MedidoresEnergia entra en LecturasMedidorEnergia. CodigosFalla y Umbrales → Configuración (cargar umbrales de corriente, tensión,
  frecuencia, potencia y temperatura). Sonda = huella de 64 bits que identifica al equipo (cualquier motor).
- **Grupo Equipos («sí»):** de 20 a 10 tablas. `Equipos` (sistema/tramo propios solo en fijos) · `Motores` · `Sondas` (huella 64 bits; una por
  motor: CERO doble = 2 sondas al mismo equipo) · `TiposEquipo` (absorbe PerfilesEquipo) · `FuncionesMotor` (absorbe PerfilesEquipoFuncion)
  · `Componentes` · `TiposComponente` (revisar contra Repuestos en Mantenimiento) · `Variables` (absorbe ConfiguracionVariables) ·
  `AsignacionesEquipo` (motor, sonda, baliza, componente con vigencia) · `MovimientosEquipo` (inversor o ubicación, rol, vigencia; reúne
  TomaInversorHistorial, UbicacionesActivo, EquipoRolHistorial). `Lugares` se renombra `Ubicaciones`. Se quitan los restos V012.
- **Grupo Eventos («sí»):** de 18 a 8 tablas. `SesionesMarcha` · `Eventos` (EventosInversor + EventosPostura) · `EventosRed` (InterrupcionesEnergiaRed
  + EventosTension; dueña única, dec. 49) · `Paros` · `CausasParo` (Configuración decide si va a Catalogos) · `CambiosEstado` (Bandeja) ·
  `BloquesEstado` (= EstadoTramos) · `CiclosMotor` (EstadoCiclos + ContadoresCicloMotor). EstadoRegistros → columna `estado` en
  LecturasInversor5min («sin dato» = ausencia de lectura); EstadoCalculo → 3 columnas en Equipos. Se quitan CortesEnergia_V013,
  ResultadosIndividuales, EjecucionesCalculo, IntervalosFuncionamiento (repuntar vw_EstadoMotores y sp_vx_get_horas_motor).
  AutorizacionesOperacion se revisa en Seguridad.
- **Grupo Producción (aprobado):** de 16 a 11 tablas. `ProduccionLotes` (sistema_id; sin columna `linea` duplicada; número por SEQUENCE) ·
  `CorridasLote` (= ProduccionTramos + ProduccionTramoM2) · `ProduccionLoteCierre` · `ProduccionLoteEquipo` · `HistorialProduccion`
  (ProduccionLoteFechas + ProgramaMensualHistorial, inmutable) · `ProgramasMensuales` · `ProduccionProductos` (solo nombre y activo: sin
  espesor, esmalte, absorción) · `ProduccionFormatos` · `PreciosProducto` (se queda, decisión del usuario) · `CalendarioSistemas` ·
  `CapacidadFormato`. ProduccionLoteMes → consulta; ProduccionTramoCajas → de lecturas; se quita ProduccionLoteConsecutivo.
- **Regla para todas las tablas nuevas:** conservan huellas, sellos y triggers de inalterable, apagados por el interruptor de modo demo
  (dec. 115) para poder corregir el minado.
- **Grupo Mantenimiento («sí»):** 8 tablas. `PlanesMantenimiento` (base días/horas/**condición**: variable, límite, duración) · `Intervenciones`
  (+ fecha_programada_sap, fecha_sugerida_vertex (foto al confirmar), fechas reales, horas_reales_al_ejecutar, condición que disparó) ·
  `IntervencionPersonal` · `IntervencionRepuestos` (+ cantidad_programada SAP y cantidad_usada) · `CargasOrdenesMant` (Excel SAP como el
  programa de producción: ubica CERO, repuestos y fecha) · `Repuestos` (absorbe TiposComponente: código SAP, lleva serie; Equipos baja a 9)
  · `PreciosRepuesto` · `Personal` (revisar en Seguridad). EjecucionesMantenimiento era la bitácora de tareas de la base → `TareasProgramadas`
  en Retención. HistorialProduccion pasa a `HistorialPlanes` (lote, programa y orden de mantenimiento).
- **Grupos Energía y Retención («sí»):** de 14 a 6 tablas. `CostosUnitarios` (absorbe TarifasEnergia; concepto con vigencia) ·
  `ResumenDiarioEquipo` · `ResumenDiarioCaja` (piezas y red) · `ArchivosDetalle` (ArchivosMensuales + CopiasArchivoMensual; 4 copias como
  columnas; un archivo por corte) · `TareasProgramadas` (CompilacionesMensuales + EjecucionesMantenimiento) · `GraficasGuardadas`.
  Se quitan ResumenMensual×4, ResumenMedicionHora, GraficasMensuales. Reescribir dec. 11, 12 y 16; 13 y 14 siguen por corte.
- **Seguridad y Configuración («sí»):** 10 tablas (Usuarios absorbe Personal; Permisos une Permisos, RolPermisos, PermisosPestana y
  UsuarioAreas; Parametros une ConfiguracionSistema, ConfiguracionCalculo y ParametrosHistorial; Catalogos absorbe AuditoriaAcciones;
  Umbrales; CodigosFalla; schema_migrations; se quita AutorizacionesOperacion). **Esquema completo: 66 tablas + 4 de minado** en
  `ESQUEMA_67_TABLAS.md`.

## Siguiente conversación (13/12/2026, 25.ª) · dos evaluadores de conexiones del esquema de 66 tablas
- Protocolo normal: plan corto y «sí» del usuario antes de lanzar agentes.
- Tarea: 2 agentes Sonnet de solo lectura (~25–30 llamadas c/u), cada uno escribe una página en `docs/fases/F07_implementacion/`:
  **A · integridad primero** (llaves foráneas y reglas en la base) y **B · rendimiento primero** (llaves cortas, índices para pestañas
  y resumen diario, mínimo de uniones en tablas grandes). Opus compara contra `VERTEX_PRUEBA` actual (Express, 10 GB, 4 M lecturas):
  espacio, velocidad, costo de migrar, riesgo; recomienda una. Luego: inventario de dependencias y plan de la tanda 1 (guardado
  configurable + resumen diario).
- **Archivos a leer:** esta sección y `ESQUEMA_67_TABLAS.md`.

## Esquema de 66 tablas · evaluadores, V048 y plan completo (12/12/2026, 25.ª)
- Evaluadores A (integridad) y B (rendimiento): `EVAL_A_INTEGRIDAD.md`, `EVAL_B_RENDIMIENTO.md`. Recomendación aceptada: B de
  base + reglas de A en catálogos; FK en lecturas sin índice.
- **V048 aplicada en `VERTEX_PRUEBA`** (`database/migrations/V048__espacio_lecturas_nodo_y_crudo.sql`): `LecturasNodo5min`
  476,9 → 86,8 MB, `RegistrosOriginales` 362,3 → 352,1 MB (−400 MB); conteos de todas las tablas iguales, DBCC limpio.
  `IX_LectInv5_toma` se conserva (hint en `sp_vx_huerfanas_reatribuir`); el crudo ya es gzip: solo se libera con retención.
- Dos cuentas Claude en paralelo (A escritorio orquestador, B terminal coordinador Opus). Coordinación, decisiones cerradas,
  plan de 5 días, numeración de migraciones (A V049–V069, B V070–V089) y turno de base: `COORDINACION.md`.
- Inventario de dependencias (cuenta B): `INVENTARIO_DEPENDENCIAS.md` (235 objetos, 155 de esfuerzo alto; ~70 rutas).
- **Alcance completo decidido por el usuario** (66 tablas con cambio de llaves; Usuarios y Roles conservan guid). Estimado
  150–220 h de trabajo; meta 5 días con dos cuentas (7–8 si se agota la cuota). Esquema nuevo en base paralela
  `VERTEX_V2`; controles automáticos por dominio: equivalencia contra `VERTEX_PRUEBA` + reglas de lógica.
- Pendiente: commit de lo acumulado en `main` (35 archivos) con «aprobado», para abrir el worktree de B.

## Día 1 del paso a 66 tablas (12/12/2026, 25.ª) · hecho en `VERTEX_V2`
- `VERTEX_V2` = copia de `VERTEX_PRUEBA` (datos idénticos). Tablas nuevas en el esquema SQL `v2`, junto a las viejas de `dbo`
  (intactas hasta el día 5). Mapa de llaves `v2.MapaLlaves` con entidad en singular ('Equipo', 'Sistema', 'Toma'...).
- Aplicadas: V049–V051 (núcleo: 21 tablas, 2.174 llaves; 76 tomas vacías excluidas) y V070–V079 (seguridad, parámetros,
  permisos, auditoría, resumen diario y guardado configurable) + 11 procedimientos `_v2`. Total 32 tablas v2.
- Reglas: base Latin1_General_CI_AS y tempdb Modern_Spanish_CI_AS → en procedimientos temporales usar solo variables.
  Usuario sin área asignada no ve nada; ADMINISTRADOR ve todo. Minutos por estado del resumen suman 1.440 por día cerrado.
- Controles: foto de equivalencia en `database/tests/equivalencia/foto` (8 indicadores, de `VERTEX_PRUEBA`); reglas de lógica
  sobre `VERTEX_PRUEBA`: sin errores reales; ajustar 3 falsos positivos (CERO doble en R04a, mes abierto en R06a/b,
  tolerancia de redondeo en R07a → en el diseño nuevo el último mes absorbe el residuo de m²).
- Pendientes de lo hecho: aviso del control nocturno en la Bandeja v2 (día 2, Eventos); nodo receptor del banco (día 3);
  apuntar `fn_vx_modo_demo`, `fn_vx_parametro`, `fn_vx_umbral` a v2 al cerrar; FK de `quien/alta_por` a `v2.Usuarios`.
- Sin commit (pedir «aprobado»): V049–V051, V070–V079, procedimientos `_v2`, `database/tests/equivalencia/`, COORDINACION.md.

## Día 2 del paso a 66 tablas (13/12/2026, 26.ª) · en curso
- Commit del día 1: `6eef91b`.
- V052 Lecturas aplicada en `VERTEX_V2` («sí»): v2.Paquetes 16.939, LecturasInversor5min 3.999.287, LecturasNodo5min 1.857.228,
  LecturasMedidorEnergia 105; 0 excluidas; 36 tablas v2. Índices `IX_LectInv5_toma` e `IX_LectInv5_equipo` (los piden por nombre
  `huerfanas_reatribuir` y `ubicacion_cero_en`).
- Regla (usuario): el equipo medido es el motor; un CERO doble tiene bomba y agitador, cada uno con inversor y sonda. La sonda
  de cada lectura sale de la función del motor de su inversor. Ocho conexiones de octubre sin motor (error del minado): con marcha,
  mayor corriente = bomba (155, 205); solo sonda = CERO parado en el banco (161, 168, 204, 206, 211, 222; 704 lecturas): pasan al
  receptor del banco el día 3 (SELECT de referencia en la cabecera de V052).
- Requisitos para Eventos (V053) y captura: (1) CERO doble sin sonda → cada inversor se reconoce por su corriente frente a la
  nominal; solo agitador = CERO auxiliar agitando, solo bomba = desocupando, ambos = operación; aviso «sin sonda» en la Bandeja
  y baliza/sirena de la caja (V032, `vw_AlarmaLecturasSinIdentificar`). (2) Solo sonda = CERO parado. (3) Sembrar los 8 avisos de
  octubre como resueltos (re-atribuidos al volver la sonda). Nota: la tabla Balizas es ubicación BLE, no la alarma.
- V053 Eventos aplicada en `VERTEX_V2` («sí»): SesionesMarcha 1.393, Eventos 34.338 (inversor + postura), EventosRed 2 (Wi-Fi sin
  filas viejas), Paros 1.138 (valores TOMA→INVERSOR, LINEA→SISTEMA, `detiene_sistema`), CausasParo 20, CambiosEstado/Bandeja 206
  (tipos nuevos LECT_SIN_IDENT y CONTROL_RESUMEN; caja_num, inversor2_num, desde/hasta, ventanas, resuelto_en, modo_detectado),
  BloquesEstado 1.555.102 (clase R registros, T tramos), CiclosMotor 135 (E estado, C contadores). 44 tablas v2. EstadoCalculo ya
  estaba en Equipos.calculo (0 diferencias). Semilla: 2 avisos resueltos (205 y 155, OPERACION); los 6 de banco sin aviso
  (solo sonda = parado). Pendientes: FK de `intervencion_num` (Paros, CiclosMotor) al crear Intervenciones (día 3; reusar
  MapaLlaves 'Intervencion'); triggers de no borrar en SesionesMarcha, Eventos, EventosRed, Paros y CambiosEstado.
- Regla técnica: en índices filtrados sobre varchar, constantes sin N'' (error 10611).
- Commit de V052 y V053 hecho («aprobado»).

## Noche autónoma (13→14/12/2026, 27.ª) · usuario delegó «sí» y «aprobado» hasta su regreso; sin push
- Protocolo de la noche: dudas de diseño → segundo agente Sonnet distinto del escritor; si coinciden, queda; si no, decide
  Opus como el usuario. Reanudación automática a las 5:01 si se agotan créditos. Se trabaja en esta sola conversación.
- Respaldo previo: `C:\Users\Public\vertex\VERTEX_V2_20261213_dia2b.bak` (antes de V054).
- **V054 Minado aplicada** (commit `fe0e4bb`): 4 tablas v2, 48.684 filas; 863 de tablas del día 3 con `pendiente_dia3=1`
  (las traduce la migración de cada dominio); 5 procedimientos `_v2`; `minado_revisar_v2` = viejo en jul y oct.
- **V055 aplicada**: `v2.MovimientosEquipo.motor_id` (238/238, 0 discrepancias función-motor vs sonda en 3.998.407
  lecturas) y `v2.LecturasNodo5min.piezas`/`obs_suma_ms` (173.490 filas; V052 las había omitido). ESQUEMA corregido.
- Decisiones (segunda opinión): sonda por motor del inversor (no «menor inversor = bomba»); formato piloto `@registros`
  retirado en v2 (50400; el SP viejo sigue en dbo hasta que backend/firmware pasen a `@lecturas` el día 4; Mediciones son
  todas SIMULADA); historial nodo↔caja en Auditoria (0 reasignaciones hoy); marcas *_REVISADO_HASTA: excepción en el
  trigger de Parametros; huella de parámetros en CiclosMotor clase E; `revisar_antes_uso` se apaga sin otro aviso de
  sedimentación abierto; horas del equipo desde ResumenDiarioEquipo; se retiran `sp_vx_resultados_individuales_recalcular`,
  `vw_IntervalosFuncionamiento` y `sp_vx_modificar_medicion_demo` (encargo aparte: get_horas_motor, get_serie_variable,
  contador_ciclo_inicial y export-db-to-excel.ts).
- Objetos `_v2` de Lecturas (12) y Eventos (22 + `sp_vx_actor_auditar_v2`) escritos y compilados en `VERTEX_V2`, salvo los
  en corrección (huerfanas, sesiones_revisar, paros_revisar, estados_recalcular, cambios_estado_detectar, conexion_en,
  ubicacion_cero_en). Verificación independiente en curso. Triggers V056 en escritura.
- **V056 triggers aplicada** (16 triggers v2, interruptor en 1 = apagados; excepción de marcas en Parametros; los del día 3
  en `migrations/pendientes_dia3/triggers_dia3.sql`). **V057 Mantenimiento** ensayada limpia y enviada a aplicar con commit
  (comprobar con `git log` y `SELECT COUNT(*) FROM v2.Intervenciones` = 21; si no está, aplicarla: el ensayo dio OK).
- Verificador 1: Lecturas, captura y clasificadores de Eventos OK; diferencias = cambios de diseño anotados.
  Pendiente revisar: `cambios_estado_listar` con @limite=5 da 96 líneas la vieja y 160 la v2.
- Decisiones V057 (escritor y segunda opinión coinciden): EjecucionesMantenimiento → TareasProgramadas con Retención;
  agregar `intervencion_num` con FK a v2.AsignacionesEquipo (3 filas) y quitar la guid (migración aparte, pendiente);
  `sentido` MAYOR/MENOR en planes por condición (aceptado).

- **V057 aplicada** (21 intervenciones, FK de Paros/CiclosMotor/Componentes; commit `4a634a9`).
- Verificador 2 (con transacciones deshechas): estados_recalcular, cambios_estado_detectar, sesiones/paros_revisar,
  huerfanas_reatribuir, conexion_en y sesion_resolver = viejo (0 diferencias), salvo la sonda de la sesión del CERO doble
  206 (v2 correcta por la regla del motor). Observación heredada (viejo y v2 igual): al recalcular cambia el número de
  tramos T (154: 35 → 1; 155: 43 → 59) → revisar la clasificación de tramos (anotar en PENDIENTES_MEJORA).
  `resumen_estados_v2` = viejo (CERO-003/005, jul/oct/dic).
- Reglas: R04a/R06a/b/R07a ajustadas (sin falsos positivos en VERTEX_PRUEBA; R07a también salta lotes del mes abierto);
  `reglas_logica_v2.sql` sin violaciones; `comparar_foto_v2.sql`: estados, paros, lecturas, resumen diario y kWh por equipo
  IGUALES; sesiones, eventos, Bandeja, paquetes, nodo, piezas, minado y medidor iguales a VERTEX_PRUEBA. Pendientes día 3:
  kWh/costo, producción, mantenimiento y resumen mensual.
- Día 3 en escritura: V058 Producción y V059 Energía y Retención (incluye AsignacionesEquipo.intervencion_num).

## Cierre de la capa de base de datos (14/12/2026, 27.ª) · ~97 %, usuario de vuelta (delegación terminada)
- Commits locales (sin push): `7cadccd` (Mantenimiento, Energía, Producción 1, resumen diario), `46c6811` (Producción 2,
  Planta 46, Equipos 45), `000c249` (Seguridad, vw_ResumenMensualLinea_v2, gráfica mensual, correcciones de verificación).
- `ResumenDiarioCaja` recalculado completo (jul→13/12): el llenado inicial usaba nodo_num como caja; piezas 20.090.357 = LecturasNodo5min.
- Corte parcial de diciembre aplicado con `sp_vx_produccion_corte_mes_v2` (9 lotes, 274 filas, 26.668,9 kWh); los cerrados
  igual al viejo. Sellos/triggers: interruptor `MODO_DEMO_SIN_SELLO`=1 (apagados), sin cambios.
- Decisiones: huecos de la SEQUENCE de lotes aceptados (código visible sin huecos); cierre de lote por CERO exacto en la
  ventana real (`fn_vx_corrida_ceros_v2`); CERO por `TiposEquipo.grupo='CERO'` (nunca codigo); medidores sin tabla propia
  (`medidor_guardar_v2` retirado, decisión del esquema); intercambio de posiciones de inversor; gráfica mensual en
  `GraficasGuardadas` tipo MENSUAL; caja sin ubicación propia; activación en Auditoria; perfil = modelo; auditoría por
  sección en el backend; restablecer demo conserva origen MINADO/SEED.
- Verificación independiente (agente 13): Producción, Energía/Retención, Mantenimiento, Planta y Equipos = viejo salvo
  diseño; regla de la sonda cumplida (209 conexiones, 0 diferencias). Defectos corregidos: horas del motor (+1 día),
  tipo CAJA en caja_detalle, CERO sin línea en vw_ResumenMensualLinea_v2, validaciones de mes en grafica_guardar_v2.
- Sin probar (sin casos reales): intervencion_cerrar, plan_mantenimiento_guardar, toma_configurar, equipo_guardar,
  cierre_mes_archivar completo (sin archivos DATOS_5MIN).
- Retiro (día 4): sin llamadas en backend: resultados_individuales_recalcular, vw_IntervalosFuncionamiento,
  grafica_obtener, modificar_medicion_demo, restablecer_demo, actor_auditar, planta_auditar, actor_admin_verificar;
  ~95 objetos dbo con gemelo `_v2` aún llamados por `apps/backend/src` (grep -rlw del nombre viejo).
- Tokens: ~4,5 M en agentes en la noche; retrabajo ~8–10 %. Desde ahora máximo 2 agentes a la vez. Límite semanal ~80 %.

## Día 4 · backend a `_v2` (13/12/2026, 28.ª; «sí»; sin commit)
- Norma nueva del usuario: sin tope de 2 agentes ni freno del 80 %; se elige lo más eficiente.
- `FIRMAS_V2.md` (guion: firmas de los 192 `_v2`). 7 agentes Sonnet por grupos de dominios + revisor Opus: 22 dominios
  pasados (llaves numéricas, JSON nuevo; usuario y rol siguen guid). `tsc` 0 errores; 380/380 pruebas. Cambios de API
  para el frontend en `CAMBIOS_API_V2_*.md` (7). ~1,6 M tokens procesados, ~25 min.
- Decisiones (recomendación del revisor, «sí» del usuario): batería de la ficha CERO = `Balizas.pila_pct` (hecho);
  CONTROL_RESUMEN fuera de la Bandeja; `ver_costos` solo lectura hasta `sp_vx_rol_guardar_v2`; FuncionesMotor id =
  tipo×1000+función; Red sin receptores del banco, cajas «asignadas» por `Cajas.instalada_en`, clases de EventosRed v2.
- Agente 09 escribiendo (sin aplicar): 5 `_v2` de login/password/usuario_crear, `sp_vx_rol/usuario/producto_guardar_v2`,
  m2 en `vw_ProduccionLoteMes`, `fn_vx_tomas_equipo_en_v2` (CERO doble). Tras su revisión y «sí»: aplicar en VERTEX_V2,
  pasar identity a los `_v2`, ficha SQL_TOMAS a la función nueva, c3 m2, y probar rutas contra VERTEX_V2.
- Hecho («sí»): 10 objetos aplicados en VERTEX_V2 (V080 + 9 R__, revisión Opus, PARSEONLY ok); backend: identity a
  `_v2`, ficha con `fn_vx_tomas_equipo_en_v2`, c3 con m2 de la vista. tsc 0; 380/380 (identity.spec a veces tumba
  el worker de vitest en paralelo; solo pasa 11/11). `GRANT SELECT` + `DENY INSERT/UPDATE/DELETE` en esquema v2 a
  `app_demo_user` (igual que dbo). `launch.json`: `vx-backend-v2` (puerto 3100, DB_NAME=VERTEX_V2).
- Usuario de prueba `prueba_v2` (ADMINISTRADOR) en VERTEX_V2; clave en el scratchpad de la sesión (no versionada).
- Prueba de rutas contra VERTEX_V2: login, cambio de clave y ~35 rutas GET responden 200.
- **Lentitud (siguiente):** /api/mantenimiento > 30 s (503), /api/admin/cambios-estado 30 s (503),
  /api/produccion/lotes 30 s, /api/bandeja 26 s, /api/arbol 24 s, /api/equipos/:c/bloques 24 s, /api/energia/c3 21 s,
  /api/admin/distribucion 10 s. Diagnosticar planes (índices v2 / fn_vx_conexion_en_v2) con EVAL_B_RENDIMIENTO.md.
  Sin probar: escrituras (POST/PUT), /api/series (revisar nombre del parámetro), tablas del administrador una por una.

## Lentitud de rutas en VERTEX_V2 (13/12/2026, 29.ª; «sí»; sin commit)
- Causas: índices de LecturasInversor5min sin columnas incluidas (key lookups), LecturasNodo5min sin índice por caja,
  AUTO_CLOSE activo (vacía la caché), y cálculo por corrida sin sellar (modo demo = 1 apaga el sellado a propósito; no se toca).
- Aplicado: `scripts/53_auto_close_off.sql` (V2 y PRUEBA), V081 (índices con INCLUDE + 2 de nodo, ~60–90 MB), R__ reescritos
  por rendimiento: `fn_vx_produccion_tramo_ceros_v2`, `sp_vx_produccion_lotes_listar_v2` (replica a mano tramo_ceros/resumen
  para las sin sellar: si cambia la función, cambiar el listado), `@corte` en `cambios_estado_detectar_v2` e
  `interrupciones_revisar_v2`; backend `mantenimiento.repository.ts` SQL_CICLOS reescrita + OPTION (RECOMPILE) (sin él, 35 s).
- Equivalencia (Opus): tramo_ceros 806 filas/71 corridas 0 dif.; lotes_listar salida idéntica; ciclos 6 cortes 0 dif. y con
  atrasos sintéticos ≤ 1 día 0 dif. (atrasos > 1440 min cambian seg_7d/n_7d; fuera del margen del diseño). tsc 0; vitest mant. 16/16.
- Tiempos (caliente): mantenimiento 21→2,7 s; cambios-estado 18→1,3 s; lotes 14→1,9 s; árbol 8→1,3 s; energía 3→0,9 s;
  bandeja 1,6 s; bloques 1,4 s; distribución 0,05 s. Todas < 3 s.

## Siguiente (34.ª, 14/12/2026) · arreglos de 3 pantallas, auditoría guiada y después el corte
- **Orden (usuario, 14/12):** arreglos → guía L2 → las otras 4 líneas y los 5 CEROS → pruebas manuales del usuario → corte con retiro del
  minado → botón «Editar programa…» (existe en Producción › Programa del mes, desactivado) → push → servidor.
- **Arreglos (imagen y «sí» antes de código):**
  - Red y nodos: `red/redSvg.ts` `topologia()` dibuja dos líneas por fila (10 cajas × 104 px desde cada AP) y se pisan. Seis filas, una por
    línea, siempre completas; línea sin producción en gris «apagada», no en rojo.
  - Árbol, `Senales.tsx`: ESP32/Wi-Fi comparan `rssi_ts` con `Date.now()`; los datos acaban el 12/12 05:00 UTC. En modo demo comparar
    con el último dato cargado; con datos reales sigue la hora actual (para no ocultar una caída total).
  - Mantenimiento, `mantSvg.ts` `mapa()`: el 12.º CERO de L6 cae fuera del dibujo (viewBox 640, paso 57). Todos los CEROS visibles y los 120
    motores de tramo en bloque compacto por línea; parpadean en rojo suave los que tengan casos pendientes en la Bandeja; el equipo elegido en
    el árbol (CERO o tramo) queda siempre resaltado, aunque otros parpadeen.
- **Auditoría (carpeta `auditoria/`):** guía paso a paso por las 9 pestañas y todas sus vistas, con cada dato visible y su valor calculado
  desde `v2.Paquetes` (crudo), sin procedimientos. Modalidades: línea, producto, mes, CERO y tramo. Líneas y meses: L6 ago, L2 sep, L3 oct, L5 nov,
  L4 dic (hasta el 12); L1 solo «completa y apagada». CEROS: 069 (11–15 jul), 036 (16–20 ago), 060 (17–21 sep), 059 (5–9 oct), 017 (30 nov–4 dic), en
  corte corto, producto y mes. Primero L2 completa; el usuario valida el formato.
  Cuadres: productos + entre productos = mes; tramos + CEROS = línea. Tolerancia ±5 min y ±0,1 kWh. Aclarar: tramos con ~1 lectura cada 20 min desde
  agosto y medidor de L2 (125.567 kWh contra 91.650 de sus motores).
- **Corte (plan aceptado en lo general; cada paso con «sí»):** respaldo y prueba de los 5 procedimientos sin caso real → guion V085 (pasa
  `schema_migrations` a `v2`, retira 123 tablas, 39 triggers y 198 objetos viejos, y las 4 tablas de minado con sus procedimientos y pestaña) → ensayo en
  copia → corte. Base final **`VERTEX_DEMO`** (67 tablas); la vieja queda como `VERTEX_PRUEBA_124`. Cambiar la regla 5 del `CLAUDE.md` del marco.
- Lecturas del ESP32 del CERO-011: no importan, eran una prueba. El formato piloto `@registros` da 50400 en v2: resolver antes de capturar datos reales.
- Sitio local: `vx-backend-v2` (3100) y `vx-frontend-v2` (5173) del `launch.json` del marco.

**Avance de la auditoría (14/12/2026, L2 septiembre):**
- Guía para el usuario: `auditoria/GUIA_PRUEBAS_L2_SEPTIEMBRE.xlsx` (236 pruebas, 97 de prioridad 1). Se genera con
  `auditoria/L2_sep/scripts/armar_guia.py 2176.94 650`; crudo en `auditoria/L2_sep/`. Falta que el usuario la recorra.
- Crudo = base: 16.934,2 kWh = tramos 12.308,8 + CEROS 4.625,4; productos + cambios = mes (diferencia 0).
- 16 diferencias entre pantalla y crudo, D-01 a D-16, en la hoja «Diferencias halladas». Ninguna corregida.
- Decisión abierta: MTTR de un correctivo cuyo CERO no regresa a línea (D-08).
- El diseño de Red, árbol y Mantenimiento espera el «sí» del usuario antes de programar.
- Siguen las otras 4 líneas (L6 ago, L3 oct, L5 nov, L4 dic) y los 5 CEROS, cuando el usuario valide el formato.

**Cronograma de la auditoría (14/12/2026).** El usuario salió y autorizó decidir en su nombre solo para estas dos tareas
(mejorar tiempos y hacer la auditoría), sin crear tablas ni cambiar las aprobadas. Commit y push siguen esperando su permiso.

| Paso | Qué se hace | Entrega |
|---|---|---|
| 0 | Tiempos: Producción, Energía y revisión de sesiones cada 5 min | Tabla antes/después |
| 1 | Crudo de L6 agosto, L3 octubre, L5 noviembre y L4 diciembre (1 a 12/12): mes, cada producto y cambios | `auditoria/<línea_mes>/` |
| 2 | Crudo de 5 CEROS: 069 (11–15/07), 036 (16–20/08), 060 (17–21/09), 059 (5–9/10), 017 (30/11–4/12) | `auditoria/CEROS/` |
| 3 | Valores que entrega VERTEX en cada pestaña para los mismos cortes, contra el crudo | `auditoria/comparacion/` |
| 4 | Excel único: pruebas por pestaña, valor crudo, valor de VERTEX, diferencias halladas | `auditoria/GUIA_PRUEBAS_5_LINEAS.xlsx` |
| 5 | El usuario recorre la guía y da el veredicto | Columna «Lo que viste» |
| 6 | Corregir las diferencias aprobadas, repetir las pruebas no conformes y hacer el corte de base | Plan del corte |

**Avance (14/12/2026, 12:00 Colombia; sin commit). La autorización para decidir en nombre del usuario quedó retirada.**
- Pasos 0 a 4 hechos. Guía: `auditoria/GUIA_PRUEBAS_5_LINEAS.xlsx` (`comun/scripts/armar_guia_5.py`): 1.058 pruebas, 938 conformes,
  120 no conformes, 0 sin dato. Compara el crudo con lo que entrega el servicio; la pantalla la confirma el usuario (paso 5).
- Diferencias D-01 a D-18 en la hoja «Diferencias halladas». D-10 y D-16 corregidas. D-01 explica 77 de las 120. Nuevas: D-17 (señales de L5 en
  noviembre, 0 de 10) y D-18 (lote en curso: m² con piezas del producto anterior; `ResumenDiarioCaja` agrupa por día UTC).
- Tiempos del servicio: Producción 2,5–3,5 s → 0,35–0,96 s; Energía ~1,5 → 1,0–1,2 s (meta 0,8 s, falta). Falta medir en pantalla con el equipo libre.
- `sp_vx_sesiones_revisar_v2` aplicada en `VERTEX_V2` local el 14/12 con «sí»: 12 s → 4,2 s; 78 corridas viejo/nuevo iguales (18 con el mismo error).
- **Fallos previos de ese procedimiento, corregidos y aplicados el 14/12 con «sí» (sin commit):** 1) al borrar el detalle de meses viejos, la
  sesión abierta conserva inicio, horas, kWh y arranques (frecuencia promedio solo del detalle que queda); 2) lectura tardía al comienzo de un
  encendido: ajusta el inicio. El tercero (una sola lectura) era un error del guion de prueba. Pruebas: 22/22 casos nuevos, 59 situaciones iguales.
  Límite: si la tarea no corre más de un mes y ese mes se borra, cierra el encendido en la última lectura revisada y abre otro.
- Norma del usuario: antes de una prueba de más de 5 minutos, decir cuánto tarda y esperar el «sí».
- **Prueba del usuario L6-ENE-01 (Línea 6, agosto), corregida el 14/12 (sin commit):** el dibujo de Energía sumaba solo CEROS con todo marcado; ahora
  17.030,3 kWh (9 CEROS 4.283,4 + 20 tramos 12.746,9). Reglas: kWh siempre con cuántos equipos y período; «cada uno» = kWh ÷ horas encendido;
  línea = kWh ÷ horas del período. Comprobado contra la base, julio a diciembre, todas las líneas.
- Arranque del sitio sin ayuda: `INICIAR_VERTEX.cmd` en la raíz del marco (3100 + 5173).

## Siguiente (33.ª) · mejoras pendientes del día 5
- Hecho 13/12 (33.ª, sin commit): los 5 pendientes del día 5 resueltos (detalle en `PENDIENTES_MEJORA.md`).
  Backend (08): `PUT /api/produccion/programa/:id` → `sp_vx_programa_modificar_v2` (probada en v2: 404/400) y
  `motor_codigo` en `POST /api/admin/cajas/:codigo/tomas/:numero/inversor`; tsc 0, vitest 385/385.
  Frontend (07): sin «+ Agregar» en Usuarios; Red «Sin receptores» y títulos v2; Modbus vacío y obligatorio;
  campo «Código del motor»; `vitest.setup.ts` con `asyncUtilTimeout` 3000 (dos pruebas fallaban a veces con toda la
  batería); tsc 0, vitest 261/261 cuatro veces. Revisado en `localhost:5173`: Red («Sin receptores», RSSI v2) y
  Administración › Usuarios (sin «+ Agregar»). La Consola de planta había quedado sin montar desde 5f7db44; decidido
  montarla: Administración › «Planta y equipos» (solo ADMINISTRADOR) con `ConsolaPage embebida` (Distribución, Cambios
  de estado, Producción; sin Registro ni Minado, que ya están en Administración). Vista en 5173: Distribución con
  datos, caja L1-C01 y diálogo de inversor (Modbus vacío, «Código del motor», botón desactivado). vitest 262/262.
  Commit de lo anterior hecho. En curso (decidido 13/12): botón «Modificar programa» en Producción → `PUT /api/produccion/programa/:id`.
  Si no aparece un commit «botón Modificar programa» después, ese botón quedó sin hacer.
- Leer solo: esta sección y `PENDIENTES_MEJORA.md` (sección «Día 5 frontend v2»). Decidir con el usuario punto por punto;
  luego agente por carpeta → revisión Opus → «sí». Frontend contra v2: `vx-backend-v2` + `vx-frontend-v2` (launch.json).
- Hecho 13/12 (32.ª):
  - F1 resuelto: `app_demo_user` tiene DENY INSERT/UPDATE/DELETE de esquema (v2 y dbo); el GRANT de V082 no sirve.
    `programa_cargar_v2` y `programa_modificar_v2` pasan de `sp_sequence_get_range` a `NEXT VALUE FOR` por lote.
    V083 revoca V082 y da VIEW DEFINITION sobre `v2.ProduccionLotes` y la secuencia (el umbral por defecto se lee del
    DEFAULT de la columna). Aplicado en VERTEX_V2.
  - Prueba API: carga, INICIAR, FINALIZAR, PUT m² y CANCELAR en 200; datos de prueba borrados.
    `programa_modificar_v2` sin probar.
  - Día 5 frontend: encargos 00–05 hechos; tsc 0 errores, vitest 259/259; 9 pestañas cargan en `localhost:5173`
    contra v2 (`vx-frontend-v2` en launch.json). Pendientes del día 5 en `PENDIENTES_MEJORA.md`.
- Commits hechos (02e36ed…3c67ee6). Después:
  - Formularios Roles, Productos (crear/editar) y Usuarios (editar) probados por la API: 200; crear usuario desde Tablas = 405
    (a propósito). Los `sp_vx_rol/usuario/producto_guardar_v2` sí existen en VERTEX_V2.
  - `programa_modificar_v2` probado en SQL como app_demo_user (agregar lote: OK, revertido). Ninguna ruta del backend lo usa aún.
  - V084: `v2.ProduccionLotes.m2_esperados` vuelve a ser calculada PERSISTED (V058 la dejó normal y los lotes nuevos
    salían con NULL). Aplicada; 71 lotes sin NULL.
- Siguiente: decidir los pendientes del día 5 (`PENDIENTES_MEJORA.md`); ruta del backend para modificar programa.
- Norma retirada (13/12): ya no se frena por límite semanal; el usuario avisa.

## (Hecha 13/12) Siguiente (32.ª) · corregir F1 y lanzar el día 5
- Hecho 13/12 (31.ª): pruebas de escrituras y `/api/series` → `PRUEBAS_ESCRITURAS_V2.md`. ~29 escrituras OK con fila
  correcta en base; `/api/series` 0,3–0,5 s; base limpia (solo quedan 40 filas de `v2.Auditoria`).
- **F1 (500):** `POST /api/produccion/programa` → `app_demo_user` sin UPDATE sobre la SEQUENCE `v2.ProduccionLoteConsecutivo`
  (`R__sp_vx_lote_siguiente_elegir_v2.sql:117`, V058; `R__sp_vx_programa_modificar_v2.sql` probablemente igual). Agente 09
  escribe migración `GRANT UPDATE ON SEQUENCE…`, Opus revisa, «sí», aplicar; luego probar lote nuevo: INICIAR, FINALIZAR,
  CANCELAR y camino feliz de `PUT tramos/:id/m2`.
- Observaciones (decidir con el usuario): POST Secciones con código repetido sobrescribe (upsert, sin 409); `/api/series`
  ignora `toma` (solo `inversor_num`); el `.env` del backend dice VERTEX_PRUEBA (v2 entra por variable de launch.json).
- Día 5: encargos cerrados en `encargos_dia5/` (`00_REGLAS_COMUNES.md` + 00…05). Lanzar 00 solo; con su tabla viejo→nuevo,
  01–05 en paralelo (agente 07, Sonnet); Opus revisa, tsc + vitest de todo, mostrar en `localhost:5173`. Sin commit.
- Credenciales de `prueba_v2`: `usuario_prueba_v2.txt` en el scratchpad de la sesión 742812112454 (no versionado).

## (Reemplazada por la 31.ª) Siguiente (30.ª) · escrituras y frontend
- Probar escrituras (POST/PUT de admin-tablas, sondas, planta, producción) y `/api/series` contra `vx-backend-v2`; luego día 5,
  frontend contra `CAMBIOS_API_V2_*.md` (8 pestañas, 13 pantallas del administrador). Todo sin commit todavía.
- Credenciales de `prueba_v2`: copiar `usuario_prueba_v2.txt` del scratchpad anterior (no versionado). En bash, `unset SQLCMDUSER SQLCMDPASSWORD` antes de `sqlcmd -E`.

## (Hecha 13/12) Siguiente (29.ª) · lentitud de rutas en VERTEX_V2, luego escrituras y frontend
- Leer solo: la sección «Día 4 · backend a `_v2`» (arriba), `EVAL_B_RENDIMIENTO.md` (grep por tabla) y los
  repositorios de las rutas lentas que se vayan atacando.
- Arrancar `vx-backend-v2` (launch.json, puerto 3100). Por ruta lenta: plan de ejecución (SET STATISTICS IO/TIME o
  plan real) en VERTEX_V2 → índice que falta / consulta → agente 09 escribe migración, Opus revisa, «sí», aplicar.
  Meta: todas < 3 s. Agentes según eficiencia (sin tope de 2).
- Después: probar escrituras (POST/PUT de admin-tablas, sondas, planta, producción) y `/api/series`; luego día 5,
  frontend contra `CAMBIOS_API_V2_*.md` (8 pestañas, 13 pantallas del administrador). Todo sin commit todavía.

## (Hecha 13/12) Siguiente (28.ª) · día 4 del plan (cuenta A frontend, cuenta B backend)
- Backend: ~70 rutas a los `_v2` (llaves numéricas, 38 `sql.UniqueIdentifier`, 9 regex uuid, `admin-tablas`); luego
  frontend (8 pestañas, 13 pantallas del administrador). Firmas nuevas en la cabecera de cada `R__*_v2.sql`.
- Plan corto y «sí» antes de lanzar agentes; revisar el límite semanal.

## Siguiente (27.ª, al reanudar) · hecho
- Leer los informes del verificador 2 (recálculo, detectar, revisores, huérfanas) y del agente de reglas/foto
  (`database/tests/equivalencia/reglas_logica_v2.sql`, `comparar_foto_v2.sql` y sus .txt); corregir lo que salga.
- Repetir la prueba de `sp_vx_resumen_estados_v2` ahora que existe v2.Intervenciones.
- Migración pequeña: AsignacionesEquipo.intervencion → intervencion_num.
- Día 3: Producción (HistorialPlanes, CorridasLote, MinadoFila pendiente_dia3), Energía y Retención (TareasProgramadas
  con EjecucionesMantenimiento, ArchivosDetalle), procedimientos de Mantenimiento; luego Planta y Equipos (91 objetos de B).
- Nota: un ensayo con XACT_ABORT ON deshizo la transacción a mitad y compiló 9 objetos `_v2` nuevos fuera de ella (solo
  objetos nuevos; sin daño). En ensayos, `SET XACT_ABORT OFF` y comprobar @@TRANCOUNT.

## Siguiente conversación (27.ª) · día 2 del paso a 66 tablas, segunda parte
- Leer: la sección anterior, `COORDINACION.md` (reglas y turno), de `INVENTARIO_DEPENDENCIAS.md` las secciones Lecturas,
  Eventos, Minado y A.3, y las cabeceras de V052 y V053.
- V052 y V053 ya con commit.
- Siguen, con el mismo patrón (agente 09 Sonnet escribe → Opus ensaya en `VERTEX_V2` con transacción deshecha → «sí» → aplicar):
  V054 Minado (4 tablas, `minado_accion` con SQL dinámico y lista blanca, `minado_revisar`, `fn_vx_minado_filas`,
  `minado_indexar`, `restauracion_comparar`) → procedimientos y vistas de Lecturas (12) → de Eventos (34, en dos encargos, con las
  reglas de corriente sin sonda y solo sonda = parado) → 39 triggers con modo demo → ajustar las 3 reglas falsas → comparación
  por dominio contra la foto.

## Siguiente conversación (26.ª) · día 2 del paso a 66 tablas
- Leer: esta sección y la anterior, `COORDINACION.md` (decisiones, plan, turno), `ESQUEMA_67_TABLAS.md` (Eventos, Lecturas) y
  de `INVENTARIO_DEPENDENCIAS.md` las secciones Lecturas, Eventos, Minado y A.3.
- Primero: commit de lo del día 1 con «aprobado» del usuario.
- Día 2 cuenta A: Lecturas (Paquetes, LecturasInversor5min/Nodo5min a llaves v2, LecturasMedidorEnergia), Eventos (Bandeja con
  aviso CONTROL_RESUMEN y lecturas sin identificar), Minado (SQL dinámico a mano) y triggers; ajustar las 3 reglas falsas;
  comparación por dominio contra la foto. Patrón: agente 09 Sonnet escribe → Opus ensaya en `VERTEX_V2` con transacción
  deshecha → «sí» del usuario → aplicar.
- Cuenta B (desde lun 14/12 03:00): procedimientos de Planta y Equipos (91 objetos) en su worktree `06_PROYECTO_B`.

## Siguiente conversación (14/12/2026, noche) · seguir las pruebas de la guía y los ajustes por pestaña
- **Hecho y en commit (local, sin push):** tarea de fondo `sp_vx_sesiones_revisar_v2`; Energía (lotes en la caja de cada línea,
  recortados al mes, «Sin lote»); Producción · Flujo (flecha de lotes, mes en la franja, clic en la línea = elegirla como en el
  árbol, clic en vacío = todas; barra del 100 % de la línea partida por lotes; dona con gris = hecho en meses anteriores).
- **Reglas acordadas:** un lote que cruza de mes cuenta solo lo del mes; m² del cierre repartidos por piezas de 5 min; sin lote
  elegido, la línea muestra su mes completo; la caja nombra el primer lote del mes («· y N más»).
- **Cifras de control, agosto 2026:** kWh L2 17.191,7 · L3 17.211,1 · L5 17.383,6 · L6 17.030,3 (total 68.816,7);
  m² L2 253.714 · L3 254.081 · L5 249.604 · L6 253.874 (total 1.011.273). Julio: 1.032.235 m².
- **Del usuario:** ver Producción en pantalla (también en modo claro) y seguir la guía `auditoria/GUIA_PRUEBAS_5_LINEAS.xlsx`.
  - L6-ENE-01: repetir, 17.030,3 kWh. Energía por lote en agosto: L6-2607-02 da 3.323,7 (no 10.575).
  - L6-PRO-03/04/05: fechas 18/07 a 07/08 y elegir L6-2607-02 con la flecha: 10.575 kWh, 180.000 m², 0,059.
- **Por decidir (no tocar sin «sí»):**
  1. Detalle del lote (debajo del Flujo): sus m² y su avance son del lote completo; la fila cuenta solo el mes.
  2. Ese detalle podría dar horas dobles en un CERO con dos motores (CERO-003: 304 contra 152). Sin confirmar.
  3. Diferencias de la auditoría (recomendada D-01) y D-08.
  4. Push a GitHub y despliegue al servidor.
- **Arranque local:** `INICIAR_VERTEX.cmd` (carpeta del marco): servidor 3100, página 5173, base `VERTEX_V2`.
- **Archivos a leer:** esta sección; los del punto que se trabaje: `apps/frontend/src/modules/c3/{ProduccionC3.tsx,produccion/prodSvg.ts}`,
  `apps/backend/src/domains/produccion/c3.service.ts`.
- **Forma de trabajo:** cambios pequeños de pantalla los hace Opus directo; los grandes, agentes Sonnet 07 y 08 con revisión.
  Avisar y cerrar la conversación al 45–50 % de contexto.

**Avance (15/12/2026) · bloque 1 hecho, en commit `aac2ca2` (local, sin push).** Plan por bloques acordado: 1 rápido, 2 medio, 3 complejo, 4 push y despliegue.
- Barra de m² por lote continua, línea tenue entre lotes, porcentajes sin negrita. «Proceso del lote»: avance al cierre del período y parte de meses anteriores.
- CERO de doble motor: kWh, corriente y lecturas quedan por motor; las **horas de la máquina** se cuentan una vez por instante (Equipos y detalle del
  lote; CERO-003 en agosto: 735,5 h, antes 1.470). Equipos muestra la última lectura de cada motor. Las mini-gráficas de Equipos aún promedian los dos motores.
- Medidores (MED-L2 a MED-L6): suman el mes; la semana que cruza de mes se reparte por días (MED-L2 septiembre: 23.413,6 kWh).
- Árbol: la señal se mide al cierre del período elegido (`/api/arbol?hasta`); L5 en noviembre: 10/10.
- **Bloque 2:** Bandeja D-13 y D-14; comprobar D-02, D-12 y D-18. **Bloque 3:** D-09, D-07, MTTR con la baliza (acostado → vertical) y 7 de 9 correctivos
  sin registro de baliza ni regreso; qué mide el contador general. D-04, D-05 y D-06 cerradas.
- La auditoría la lleva el usuario; la guía de Excel ya no se usa. Falta ver el bloque 1 en pantalla con sesión iniciada.
- Colores (15/12): Línea 2 en amarillo `#FFEB3B` en todas las pestañas; en la dona, lo de meses anteriores en azul `#2BE0F0` (es también el color de la Línea 1: cambiarlo cuando arranque).

## (Hecha 15/12) Siguiente conversación (15/12/2026) · bloque 2: Bandeja, Equipos por motor y comprobaciones
- **Hecho:** bloque 1 (ver «Avance (15/12/2026)», justo arriba), en commit `aac2ca2`, sin push. El cambio de la Línea 2 a amarillo no pasó por las pruebas
  automáticas: correrlas una vez junto con el bloque 2. El usuario no ha dicho si ya vio Equipos y Medidores en pantalla.
- **Bloque 2, aprobado por el usuario; nada programado todavía:**
  1. **Pareto de la Bandeja (D-13).** `calcularPareto` (`bandeja.service.ts`) solo cuenta paros que empiezan dentro del período y ya terminaron. Arreglo: contar
     los minutos dentro del período, también de los que vienen de antes o siguen abiertos (tope: la hora actual).
     Hallado en la base: el CERO de doble motor guarda **un paro por motor** con las mismas horas (CERO-039: paros 1920 y 1921), a veces uno confirmado y
     otro propuesto; por eso sus minutos salen dobles y además en «Sin clasificar». Contar una vez por CERO y, si uno está clasificado, manda esa causa.
  2. **Sobrecargas (D-14).** Cada lectura de 5 min es un evento sin fin en `v2.Eventos` (8.217 en septiembre, toda la planta). Agrupar las seguidas del mismo
     inversor en un caso con inicio y fin. Con cortes de 15 min el CERO-069 pasa de 2.060 a 129 y el CERO-060 de 278 a 22. Los tramos (MT) reportan cada
     20 min: con 15 min no se agrupan. Los «8 casos» de la auditoría eran la lista esperada del minado, no salen de agrupar.
     **Por decidir con el usuario:** el corte (propuesta: 60 min).
  3. **Mini-gráficas de Equipos:** una línea por motor en los CEROS dobles (hoy promedian los dos). `equipos/ficha.repository.ts` (SERIE_SELECT) y `equiposSvg.ts`.
  4. **Comprobar si siguen:** D-02 (lista de lotes en Energía), D-12 (piezas/min), D-18 (lote en curso, L4 en diciembre).
- **Después:** bloque 3 (D-09, D-07, MTTR con la baliza y los 7 correctivos sin registro) y bloque 4 (push y despliegue, con permiso expreso).
- **Por decidir:** el paro doble de un CERO de doble motor, ¿se ve como un solo caso en «Pendientes»?; qué mide el contador general de cada línea.
- **Normas nuevas:** color, grosor o texto: sin pruebas ni capturas. No cancelar lecturas de ningún motor: solo las horas de la máquina van una vez.
- **Arranque local:** `INICIAR_VERTEX.cmd` (servidor 3100, página 5173, base `VERTEX_V2`). El sitio pide la contraseña del usuario.
- **Archivos a leer:** esta sección y «Avance (15/12/2026)»; para 1 y 2, `apps/backend/src/domains/bandeja/{bandeja.service.ts,bandeja.repository.ts}`.

## (Hecha 15/12) Siguiente conversación (16/12/2026) · ver el bloque 2 en pantalla y bloque 3
- **Protocolo obligatorio (usuario, 15/12):** antes de leer código o lanzar agentes, primer mensaje corto: entendí · qué toco · cómo · agentes, modelo y
  costo estimado; esperar el «sí». Opus no lee archivos completos ni programa bloques: solo encarga, revisa el diff y corre la prueba final. Código:
  un Sonnet por carpeta. Un cambio de pocas líneas con el contexto ya cargado sí lo hace Opus, avisándolo.
- **Bloque 2 hecho y aprobado el 15/12, commit `87f5cf6`, sin push:**
  - Bandeja: el Pareto cuenta los minutos dentro del período (también paros previos o abiertos), una vez por CERO; paro de doble motor = un caso
    («2 motores»); sobrecargas agrupadas con `SOBRECARGA_CORTE_MIN` = 60 (V085 aplicada en `VERTEX_V2` local; se edita en la consola, 5 a 1440).
    Septiembre: 8.245 lecturas → 2.943 casos; los MT casi no se agrupan porque sus lecturas altas están separadas por horas.
  - Equipos: una línea y un valor por motor en las mini-gráficas (`seriesMotor`), el segundo en violeta; horas de la serie una vez por instante.
  - D-18: el lote en curso cuenta piezas desde su hora de inicio (L4-2612-02: 21.305 m², antes 23.439) y el detalle dice «en curso».
  - D-02 y D-12 comprobadas: resueltas.
- **Documentos (15/12):** historial separado en `ESTADO_HISTORICO.md` y `CAMBIOS.md` por carpeta; normas del marco unificadas.
- **Bloque 3 (15/12), commit `5a4b36d`, sin push:** solo errores de cálculo, por decisión del usuario. D-07: horas y fallas por línea según dónde estaba el CERO en
  ese momento (septiembre L2: 4.162,8 h y 1 falla). D-09: con período pasado, el árbol usa la ubicación del cierre (L2-C09: CERO-069 en septiembre,
  CERO-055 hoy). 424 pruebas del backend pasan. Falta verlo en pantalla.
- **Fallas de línea completa (15/12), sin commit:** Mantenimiento por línea también cuenta los paros con falla sin equipo, en la línea del paro. Planta y suma
  de líneas coinciden de julio a diciembre (septiembre 19 = 19; L2: 5 fallas, MTBF 832,6 h).
- **Descartado:** los 7 correctivos sin regreso son del minado y se dejan así; el MTTR calcula bien (retiro a regreso) y solo cuenta los que lo tienen.
- **Siguiente:** bloque 4: push y despliegue, con permiso expreso (llevar V085).
- **Mejoras anotadas:** «Anotar causa» de la Bandeja solo avisa, no guarda (al programarla, guardar en los paros de los dos motores); la gráfica de un caso
  en un CERO doble mezcla las lecturas de los dos motores.
- **Mejoras (paros de línea):** mostrar las horas paradas por línea en Mantenimiento; comprobar que el registro real de un paro pida el equipo o tramo
  que lo causó (en los 60 paros demo está vacío, es del minado y se deja).
- **Por decidir:** qué mide el contador general de cada línea.
- **Archivos a leer:** solo esta sección. D-07 y D-09: hoja «Diferencias halladas» de `auditoria/GUIA_PRUEBAS_5_LINEAS.xlsx` (solo esas dos filas).

## Cerrada 15/12 · Siguiente conversación (16/12/2026) · plan del bloque 4: push, corte de base y despliegue
- **Hecho (15/12), todo en commit local sin push (hasta `afd5fcf`):** bloques 1, 2 y 3; fallas de línea completa sumadas a su línea; historial separado.
- **Falta que el usuario lo vea en pantalla:** Mantenimiento por línea y árbol de Planta, con el período de septiembre.
- **Tarea:** presentar el plan del bloque 4, sin ejecutar nada. El plan aceptado en lo general está en `ESTADO_HISTORICO.md`, título «Siguiente (34.ª,
  14/12/2026)», punto «Corte (plan aceptado en lo general»: leer solo ese punto. Cada paso lleva su propio «sí».
- **Ojo:** ese plan llama V085 al guion del corte, pero V085 ya es el parámetro `SOBRECARGA_CORTE_MIN`: usar el siguiente número libre.
  V085 está solo en `VERTEX_V2` local y debe llegar al servidor.
- **Permisos:** push con permiso expreso; en producción, respaldo verificado y confirmación justo antes.
- **Regla del usuario (15/12):** solo se corrigen errores de cálculo; los errores de minado se dejan así (p. ej. 7 correctivos sin hora de regreso).
- **Mejoras anotadas:** horas paradas por línea en Mantenimiento; comprobar que el registro real de un paro pida el equipo o tramo que lo causó; «Anotar
  causa» de la Bandeja solo avisa, no guarda; la gráfica de un caso en un CERO doble mezcla los dos motores.
- **Por decidir:** qué mide el contador general de cada línea; el detalle del lote muestra m² y avance del lote completo y la fila solo los del mes; D-01 y D-08.
- **Arranque local:** `INICIAR_VERTEX.cmd` (servidor 3100, página 5173, base `VERTEX_V2`).
- **Archivos a leer:** solo esta sección y el punto indicado del historial.

## Cumplida 15/12/2026 · Siguiente conversación (16/12/2026) · árbol con mes, y después bloque 4
**Hecho (15/12), commit local `fbe6378`, sin push:** mes propio y recorrido en seis pestañas C3; consultas más rápidas, 114 respuestas idénticas a las
de antes, pruebas 426 (servidor) y 320 (página). Los documentos de este cierre están sin commit.

**1. Árbol (primero, esperando decisiones del usuario).** Pidió que el control de inicio esté en el árbol: mes, línea y equipo elegidos ahí llegan a todas
las pestañas, y cada pestaña puede además ver otras fechas. Hoy el árbol no tiene mes: `C3Page.tsx` guarda un rango por pestaña (`rangos`); Dashboard y
Red comparten otro. Línea, banco, CERO y tramo ya son una sola selección (`seleccion.tsx`).
- Propuesta: mes arriba del árbol; la pestaña puede apartarse con un aviso y un botón para volver; un mes nuevo en el árbol las alinea todas; guardar
  lo ya consultado de ese mes y vaciarlo al cerrar sesión.
- Por decidir: (a) esa regla; (b) si elegir línea o equipo dentro de una pestaña mueve el árbol, como hoy, o solo esa pestaña (recomendado);
  (c) mostrar o no las secciones vacías (recomendado: no) y su orden real; (d) cajas como nivel o las dos listas CEROS/Tramos (recomendado: listas).
- Base: 9 secciones (`v2.Secciones`), solo «Líneas de Esmaltado» tiene contenido: 6 líneas, 10 cajas y 20 tramos por línea. Bancos y Disponibles
  son lugares (`v2.Ubicaciones`), no secciones.
- Después de las respuestas: imagen del árbol y «sí» antes de programar.


## Siguiente conversación (19/12/2026, 8.ª, anterior) · MANTENIMIENTO: consola de carga en Órdenes y Repuestos
- **Sin commit** (último commit `f1d0a36`; sin push). Todo lo de abajo lo vio el usuario en `localhost:5173` salvo la tarea pendiente.
- Hecho en la 7.ª (frontend, solo visual, sin pruebas):
  - Bandeja: detalle a la izquierda y lista a la derecha; sin Pareto; Anomalías/Historial + Todos/Advertencias/Paros en una fila de la franja (filtros del ancho de la lista; apagados y solo lectura en Historial). Pruebas de Bandeja ajustadas (402/402 antes de los últimos retoques de franja).
  - Mantenimiento: mapa de CEROS fijo a la izquierda en todas las subpestañas, filas de 8 CEROS (`POR_FILA` en `mapa()`, `mantSvg.ts`); la subpestaña solo cambia el contenedor derecho; hitos y KPIs solo en «SAP y horas». Dona centrada (máx. 320 px) con leyenda de 3 colores en una fila (SAP amarillo, VERTEX verde, cumplido rojo); «Tendencia por mes» bajo la dona, a todo el ancho, 24 px más abajo.
  - Órdenes: franjas de arriba abajo Abierta · En banco · Esperando repuesto · Cerrada; rótulo y número a la izquierda (columna compartida por subgrid), 5 tarjetas por renglón (nº · tipo / CERO), sin «Otras fechas»; un solo scroll vertical.
  - Cargas (CargaSap, CargaRepuestos) incrustadas en el contenedor derecho por portal (`Incrustado.tsx` nuevo, prop `incrustado`).
- **Tarea siguiente (aprobada por el usuario, falta boceto e implementación):**
  - Subpestaña «Tablero» → «Órdenes», sin desplegable. **«SAP vs VERTEX» se retira** (vista `vOrd 'sap'` y su tabla).
  - Encima del tablero de órdenes, una consola pequeña: arriba a la izquierda 3 iconos (cargar archivo, guardar, borrar) con tooltip; al centro «Arrastra aquí tu archivo de órdenes de mantenimiento» (arrastrar y soltar). Guardar usa la misma ruta de CargaSap; al guardar se limpia la consola y las órdenes llenan las franjas.
  - «Repuestos» igual: sin desplegable, la lista de repuestos y encima la misma consola (ruta de CargaRepuestos).
  - Diseño: primero un boceto y «sí»; luego un Sonnet 07 (archivos: `PantallaMantenimiento.tsx`, `mantSvg.ts`, `mant.css`, `CargaSap.tsx`, `CargaRepuestos.tsx`, `Incrustado.tsx`). Sin pruebas hasta su «está bien»; entonces tsc + vitest de pantallas (mant.test.tsx y cargaRepuestos.test.tsx estarán rotas por el cambio de mapa/tarjetas/cargas y hay que ajustarlas).
- Pendiente aparte: despliegue (push + servidor: V093 y procedimientos de la dec. 121 en VERTEX_DEMO, con «sí»).

## (cumplida el 20/12) Siguiente conversación (20/12/2026, 13.ª) · opción B (todos los CEROS que trabajaron en cada punto), reversible a A
- **Decisión del usuario (20/12):** en Equipos/árbol, cada punto de una caja muestra **todos los equipos que trabajaron ahí en el periodo**, cada uno con sus fechas
  (ej. noviembre L6-C05 punto 1: CERO-064 1–4 nov y CERO-065 4–30 nov; punto 2: CERO-030 todo el mes). **Debe quedar reversible a la opción A** (solo los conectados al
  cierre del periodo, como está hoy) si no le gusta cómo se ve: un solo interruptor (p. ej. parámetro `modo=periodo|cierre` en backend con valor por defecto en una constante
  del frontend), sin borrar el camino A.
- **Pasos:** 1) imagen sobre el dibujo oficial de planta (cómo se ven dos CEROS en un mismo punto: el del cierre en el punto, el que salió más tenue al lado, fechas al pasar
  el ratón) y «sí»; 2) backend (08): periodo `SQL_CEROS` y árbol `LUGAR_EN`/`#nv` con `red.conexiones_en_rango(@desde,@hasta)` del periodo completo, devolviendo `desde/hasta`
  por equipo y punto (`posicion_en_caja`); el árbol ya acepta `?desde=`; 3) frontend (07): enviar `desde` del periodo y dibujar. Comprobar 064 noviembre y octubre, 026 julio.
- **Después (segunda tanda de la etapa 2):** Bandeja manda `punto` como campo (rehacer `bandejaSvg.ts`); «toma» → «punto» en textos y pruebas; helpers comunes (cubetas, «ahora», estado del motor).
- **Hecho en la 12.ª (commit local, sin push):** primera tanda de la etapa 2 (4 Sonnet 08): series (`tomasDelCero` por rango; arregla «CERO-026 no está conectado» en julio;
  `leerResumen` usa la conexión al cierre), equipos (`equipos.service` y `ficha.repository` a la función; corregido a `SYSUTCDATETIME`), árbol (`LUGAR_EN` y tramos sobre
  `#cr` = la función; acepta `?desde=` opcional) y periodo (una sola consulta de lugar; `SQL_CEROS` a la función). tsc OK, vitest 73/73. Usuario: «está bien».
  Pendientes menores: ficha sin movimiento ya no cae a «Disponibles» (queda el código de caja); `SQL_LUGAR_HIST`/`SQL_TOMA_HIST` siguen leyendo movimientos directo (son historial).

## (cumplida el 20/12) Siguiente conversación (19/12/2026, 9.ª) · árbol por áreas, fecha común y tope +2 meses: pruebas y commit
- Hecho en la 8.ª (frontend, aprobado por el usuario en `localhost:5173`; commit local, sin push):
  - Mantenimiento: subpestañas sin desplegable «SAP vs VERTEX» (antes «SAP y horas»), «Órdenes» (antes «Tablero») y «Repuestos»; retirada la vista «SAP contra VERTEX». `ConsolaCarga.tsx` nuevo (cargar/guardar/borrar con tooltip, arrastrar y soltar) encima de Órdenes (ruta de CargaSap) y de Repuestos (ruta de CargaRepuestos, clave al guardar); al guardar se limpia y recarga. `Incrustado.tsx` borrado; sin plantilla ni nota de columnas (`descargarPlantillaSap` queda sin uso en `mant.service.ts`). Línea sobre «Abierta». Clic en un CERO desde Órdenes/Repuestos vuelve a «SAP vs VERTEX».
  - Márgenes: cuerpo de Mantenimiento a 9 px de la franja; en Mantenimiento la barra y las subpestañas corridas 14 px a la izquierda (`[data-tema]:has(.vxMant)` en `mant.css`); en el Dashboard barra y franja con padding izquierdo 16 px (`data-pestana` en la raíz de `PantallasPage.tsx`); botón de usuario 89 × 44 px en todas.
  - Pruebas de pantallas ajustadas por un Sonnet (solo *.test.tsx: mant, cargaRepuestos, bandeja): tsc -b limpio; vitest pantallas 404/404 (desde `apps/frontend`; una corrida con `--root` desde la raíz dio 1 fallo, no repetido).
- Después del commit `7306e8c` (sin commit, falta el «está bien» del usuario):
  - Árbol (`ArbolPlanta.tsx`): sin recuadro de ruta (✕) ni «Periodo» (semestres/meses); bloque «Áreas · Planta» con las 8 áreas de V017 (dec. 83); solo «Líneas de esmaltado» se despliega (Todas las líneas, Línea 1…6). Los bancos («Fuera de línea») van dentro del área «Mantenimiento», que también se despliega. Quedan sin uso en el archivo `SEMESTRES`, `semAbierto`, `elegirMes`, `textoMes`, `ruta`/`partesRuta`, `hayAlgo` (limpiar al pasar tsc).
  - Fecha común (`seleccion.tsx`, `cambiarPestana`): la fecha elegida en cualquier pestaña (setRangoLocal, también el Dashboard) pasa a ser la fecha común al cambiar de pestaña; antes se descartaba. Decisión del usuario 19/12: una sola fecha para todas las pestañas, fijada desde cualquiera.
  - Fechas hasta hoy + 2 meses: `topeFechas()` en `BotonFechas.tsx` (fin del mes de hoy + 2; desde diciembre llega a febrero), prop `tope` en `CalendarioArbol.tsx`, también en `CajaEquipo.tsx`/`CajaNodo.tsx` (Dashboard). Retirado el selector «◀ mes ▶» de Producción › Programación por mes (`ProgramacionPorMes` usa la fecha común; borrados `periodoMes`/`sumarMes`). Sin comprobar: que el backend responda «sin datos» y no error con un periodo futuro en cada pestaña (Mantenimiento recorta a «ahora»), y el texto del botón para un mes futuro completo (`mesDePeriodo` usa `rangoMes(ym, hoy)`: puede mostrar «01/01 a 31/01» en vez de «enero 2027»).
  - Al «está bien»: tsc + vitest de pantallas (pantallas.test.tsx tiene pruebas de selchip/Periodo que se romperán; ajustarlas con un Sonnet) y comprobar con un caso que la fecha pasa Dashboard → Planta → Mantenimiento.
- Pendiente aparte: despliegue (push + servidor: V093 y procedimientos de la dec. 121 en VERTEX_DEMO, con «sí»).
- **Tarea:** el usuario dio «está bien» (19/12) al árbol, la fecha común y el tope. Limpiar lo sin uso en `ArbolPlanta.tsx`; correr tsc + vitest de pantallas y ajustar las rotas (Sonnet, solo *.test.tsx); comprobar con sesión que un periodo futuro no da error en cada pestaña y el texto del botón para un mes futuro; luego pedir «aprobado» para el commit.

## (anterior) Siguiente conversación (29/12/2026, 42.ª) · subir y desplegar la barra de GLP y la maqueta v67

**Situación:** hecho y con commit solo en el PC, en dos repositorios: VERTEX (`06_PROYECTO`) y la maqueta (`Desktop\Proyecto_tanques_glp`, v67). **Falta push y despliegue de los dos;** el servidor sigue con el commit `78e87bb` y la maqueta v64.
**VERTEX (solo frontend):** barra de 9 botones; Bombas, Regulación, Descargue y Cámaras en el árbol; ventana «selecciona el tanque» de Aislar y Recircular; T1 a T5 dentro del contenedor de la dona. Detalle en la última línea de `apps/frontend/CAMBIOS.md`.
**Maqueta v65 a v67:** Resumen nuevo (cuatro tanques, total, kilogramos, vapor y presión; sin «Si llega una cisterna») y color del porcentaje por margen, también en el árbol: verde 75–85, amarillo 60–75, rojo desde 86 o por debajo de 60.
**Primera tarea:** listar lo que incluye la actualización y, con el «sí», push de los dos repositorios, despliegue del frontend y copia de la maqueta; al final, comprobar que PC, GitHub y servidor queden iguales.
**Pruebas:** `tsc` 0 errores; frontend 550 de 551: `pantallas.test.tsx` «1–9 cambian de pestaña…» pasó de los 5 s de límite; repetido solo ese archivo, 28 de 28. Maqueta: pasan todas.
**Sin confirmar en pantalla:** tocar el cuerpo del tanque con Aislar encendido, tableta (`--nav:197px`, calculado) y celular.
**Norma nueva:** cambios visuales sencillos, sin imagen previa y sin pruebas (`CLAUDE.md` del marco, puntos 2 y 5).
**Al desplegar desde el PC:** `git -c core.autocrlf=false -c core.eol=lf archive`; sin eso los archivos llegan con saltos de línea de Windows. «Actualizar todo» incluye la maqueta: buscar esa frase en la sección 38.ª.
**Pendientes, cada uno con su plan y su «sí»:**
1. «Insumos de gas», parte 2: guardar las lecturas en la base (hoy quedan solo en el navegador).
2. Separar del todo LINEAS y MANTENIMIENTO; solo importa cuando un rol tenga una y no la otra.
3. Mejoras 3 y 4 de la auditoría (34.ª).
4. Celular en un teléfono real: pantalla completa en Chrome; en ~1062 px se enciman textos en Mantenimiento y se corta el título de Tendencia.
