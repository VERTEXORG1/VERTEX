# F07 · Implementación del modelo nuevo (F05 base de datos y F06 gestión)

**Estado:** abierta el 03/12/2026, tras aprobar F04 (marca `fase-F04`).

> Aquí solo lo vigente. Todo lo anterior está en `ESTADO_HISTORICO.md`: buscar el título, nunca leerlo completo.
> Al cerrar una conversación, la sección ya cumplida se mueve al historial.

## Siguiente conversación (31/12/2026, 59.ª) · GLP v97 y permiso de gas por usuario

**Hecho y desplegado (31/12, página v97):** anotando en vertical, las casillas caben sin desplazamiento desde 610 px de alto de pantalla; más baja, crece el tanque que se anota y la otra fila cede. De un tanque a otro, la calculadora se queda y el anterior vuelve a sus datos (medido con toques en 360 y 390 de ancho; la falla que vio Islender es la de la v95). La estación ya abierta se actualiza sola tras 1 min sin tocarla y sin casillas abiertas (`PantallaGas.tsx`).

**Hecho y desplegado (31/12, commit `64e713c`, página v96):**
- **Celular:** el control mide 176 × 154 con la dona, los botones y las vistas; mismo ancho que los tanques. Un solo tanque anotando a la vez: al abrir otro, el anterior se cierra y lo escrito queda en borrador (también en el computador).
- **Barra de VERTEX:** fija en la estación y sin pellizco. Causa probable, sin reproducir: la página ampliada con dos dedos. La pantalla completa sigue. Con «Agregar a pantalla de inicio» se abre sin barras ni letrero de Chrome; en Chrome normal, el letrero sigue.
- **Presión:** «Datos generales», «Resumen» y el manómetro muestran la de la línea antes de la reguladora (la del motor). Las alarmas de V-26 y de 12 psi y la salida siguen con la resta fija de 10 psi (`presion_planta.js`): el 31/12 la diferencia real fue ~5 (45, 45 y 38 en tanques; 38 en la línea) y el 30/12, 10. Falta decidir si se ajusta.
- **Permiso de Insumos de gas por usuario** (Roles › Por usuario): manda sobre el del rol; sin valor, sigue al rol; si el rol da No, no entra.
- **Cisterna del 31/12:** anotada de 8:13 a 13:30, 15.981 gal al 91,5 %, 115 psi, 80 % de propano. Se supuso que quedó vacía. Los pases a T2, T3 y T4 no se anotaron (faltan sus horas).

**Por confirmar por Islender en su celular:** que la barra no se pierda y el icono de inicio. Una lectura suya ya se guardó desde la página el 31/12.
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
**Temporal:** `TEMPORAL/{apertura_glp,anotar_demo,tanques_celular,anotar_celular,barra_celular,permiso_gas,cisterna_31,anotar_parado}`; se borran con su «sí». Las imágenes aprobadas ya están en `IMAGENES_APROBADAS/`.

## (anterior) Siguiente conversación (31/12/2026, 56.ª) · GLP en el celular: verificado por Islender

**Verificado por Islender en su celular (31/12):** la v90 se ve bien.
**Tarea:** la que Islender indique; lo del celular queda cerrado.
**Reloj del Magnatel (31/12, página v91, desplegada):** «Inicio» muestra lo que se leyó en el Magnatel y la aguja parte de ahí, aunque se separe más de 5 puntos del rotogage. El cálculo y el aviso de cierre siguen tomando esa lectura como dudosa (`src/magnatel.js`, parámetro `reloj`).
**Por revisar en T5:** los dos medidores se separan cada vez más; Islender enviará una lectura nueva con los dos lados del rotogage y su hora, y conviene revisar que las salidas de líquido estén cerradas.
**Hecho y desplegado el 31/12, sin tocar la base** (con bocetos aprobados antes):
- Un solo control pequeño (168 × 154) arriba a la derecha, abierto en vertical y en horizontal, con T2 a T5 y las cuatro vistas adentro. Botones de 22 puntos.
- Los nueve botones: una fila junto a «Dashboard» en horizontal; dos filas en vertical (también a 360 de ancho). Blancos con el tema claro.
- En vertical, la vista General aleja la cámara para que T5 salga entero, y los cuadros abren debajo del control.
- Conexión: VERTEX ya no espera los rótulos T1 a T5, que solo existen cuando el 3D dibuja su primer cuadro. La v88 se rendía a los 3 s y no reintentaba.
- Al girar, el control ya no cambia solo. Lo guardado con el control grande no cuenta (clave nueva `glp-control`).
**Causa de las capturas malas, confirmada por Islender:** una pestaña vieja abierta en el celular seguía con el VERTEX anterior. Si algo se ve viejo tras una actualización: cerrar todas las pestañas de VERTEX y abrir una nueva.
**Comprobado en el PC** con la app real, medidas de celular y respuestas simuladas: conexión en vertical, horizontal, al girar y con los rótulos retrasados.
**Si los botones de vertical se ven apretados:** Islender propuso meterlos en un menú dentro de «Dashboard».
**Aparte, sin respuesta de Islender:** que la lectura de un tanque ya cerrado, mientras otro se llena, también corrija el cálculo (`PLAN_APERTURA_Y_LIMITES.md`); galones de la cisterna del 29/12.
**Temporal:** `TEMPORAL/{apertura_glp,anotar_demo}`; se borran con su «sí». `celular_glp` ya se borró.

## (anterior) Siguiente conversación (31/12/2026, 54.ª) · GLP: revisión de la v89 y del celular acostado

**Leer:** `C:\Users\ISLENDER\Desktop\Proyecto_tanques_glp\docs\fases\F02_especialista_y_motor\PLAN_APERTURA_Y_LIMITES.md`, sección «Resultado» (los datos de planta no se escriben aquí: este repositorio es público).
**Hecho y desplegado el 30/12 (noche), sin tocar la base:** página v89 y su motor; el cálculo usa la apertura de cada paso y la bomba entre tanques, se corrige con las lecturas, avisa de pases sin anotar y da el límite de presión y el equilibrio.
- Backend: `calculo.traductor.ts` y `calculo.motor.ts` pasan apertura y bomba al motor; `anotar-gas.ts` acepta `apertura` y `gal` (se copia al servidor con el resto de `apps/backend`).
- Celular acostado: botones en la fila de «Dashboard», control de movimientos en pequeño con sus vistas, y pantalla completa también al tocar la estación. Si la estación tarda en dibujar, VERTEX se conecta cuando ya está lista (antes se rendía y dejaba los botones originales).
**Tarea:** lo que Islender encuentre al mirar la v89 en el computador y en el celular.
**Pendiente:** la lectura de un tanque ya cerrado mientras otro se llena no corrige el cálculo; galones de la cisterna del 29/12.
**Sin comprobar con sesión:** la barra de botones en el celular real y la pantalla completa de Chrome; sin señal; usuario de solo Ver.
**Temporal:** `TEMPORAL/anotar_demo` y `TEMPORAL/apertura_glp`; se borran con su «sí».

## (anterior) Siguiente conversación (30/12/2026, 53.ª) · GLP: apertura de válvulas, bomba, 12 psi y equilibrio

**Leer:** `C:\Users\ISLENDER\Desktop\Proyecto_tanques_glp\docs\fases\F02_especialista_y_motor\PLAN_APERTURA_Y_LIMITES.md` (los datos de planta no se escriben aquí: este repositorio es público). El código, solo por rangos, según la lista de ese plan.
**Tarea:** que el cálculo de GLP use la apertura de cada paso y la bomba entre tanques, se corrija con las lecturas, avise de pases sin anotar y dé el límite de presión hacia la planta y el punto de equilibrio.
**Hecho** en la 53.ª (ver la 54.ª).
**Hecho y desplegado el 30/12:** GLP desde la base, `anotar.mjs` en `VERTEX_DEMO`, página v88 y el turno del 30/12 cargado (VERTEX `c551df1`, página `d99f4d8`).
- `anotar.mjs` entra por SSH y corre `apps/backend/scripts/anotar-gas.ts` en el servidor; destino y clave en `~/.vertex/servidor.json`, fuera de git. `--ensayo` hace todo y lo deshace. Si cambia `anotar-gas.ts`, se copia al servidor.
- `VERTEX_V2` queda para pruebas: no recibe lo que se anota en la web ni por el chat.
**Sin comprobar en pantalla:** la v88 con la sesión de Islender (tarjeta sin barras, estado completo, morado, °C y que se borren las 11 pendientes); sin señal; usuario de solo Ver; celular.
**Datos que solo tiene Islender:** galones de la cisterna del 29/12.
**Temporal:** `TEMPORAL/anotar_demo` (ensayos y listado del turno); se borra con su «sí».
**Sin commit:** esta sección y `PLAN_APERTURA_Y_LIMITES.md`; van con el próximo commit.

## (anterior) Siguiente conversación (30/12/2026, 52.ª) · GLP desplegado desde la base; revisión de Islender en la web

**Leer:** `C:\Users\ISLENDER\Desktop\Proyecto_tanques_glp\docs\fases\F02_especialista_y_motor\PLAN_TODO_EN_BASE.md` («Resultado» de los pasos 6, 7 y 8).
**Hecho y desplegado el 30/12 (pasos 6, 7 y 8):** V110, V111 y procedimientos en `VERTEX_DEMO`; página v87 con su motor; detalle en `docs/OPERACION.md`.
- GLP en `VERTEX_V2` y `VERTEX_DEMO`: 108 lecturas, 44 estados y 3 descargues, iguales. Cálculo: 5.752 valores, diferencia máxima 0,04 puntos y 0,4 psi (el clima se trajo a horas distintas).
- Cisterna del 29/12 cerrada: 14:20 a 20:00, 50 psi, 75 % de propano; faltan los galones.
- `anotar.mjs` escribe solo en `VERTEX_DEMO`, la base de la página publicada: entra por SSH y corre `apps/backend/scripts/anotar-gas.ts` en el servidor. Destino y clave en `~/.vertex/servidor.json`, fuera de git. `--ensayo` hace todo y lo deshace. Ya no escribe `ESTACION_DATOS.js`.
- `VERTEX_V2` queda para pruebas: no recibe lo que se anote en la web ni por el chat.
- Si cambia `anotar-gas.ts`, hay que copiarlo al servidor (no va en `dist`).
- Página v88 publicada (30/12, noche): temperatura en °C, «Inicio» con la última lectura de cada tanque, rechazos en rojo, estado completo en el encabezado, sin barras al anotar. `anotar.mjs` acepta temperatura, cambio de hora de una lectura y pase por bomba de un tanque a otro.
- Primera carga real por el chat en `VERTEX_DEMO`: 37 eventos, 42 escrituras. Detalle en el plan de la maqueta.
**Tarea:** que Islender mire la v88 con su sesión; decidir si el cálculo usa la apertura de cada paso y la bomba de un tanque a otro.
**Sin comprobar en pantalla:** la página publicada con sesión, sin señal, usuario de solo Ver (en la demo existe uno) y celular.
**Resuelto:** `graficas.guardar_grafica_mensual` quedó solo en su archivo, con la versión que ya regía; `R__gas.listar_calculos.sql` está en `orden_aplicacion.txt`.
**Temporal:** `TEMPORAL/anotar_demo` (guiones y registros del ensayo); se borra con su «sí».
**Respaldos:** `VERTEX_V2-V111-20261230.bak` en el PC y en Drive; `VERTEX_DEMO-antes-V110-20261230.bak` en el servidor. Los anteriores y todo `TEMPORAL/` se borraron con su «sí».

## (anterior) Siguiente conversación (30/12/2026, 51.ª) · GLP: pasar lo anotado a la base (paso 6)

**Leer:** `C:\Users\ISLENDER\Desktop\Proyecto_tanques_glp\docs\fases\F02_especialista_y_motor\PLAN_TODO_EN_BASE.md` («Pasos», «Resultado de los pasos 3 y 4» y «Resultado del paso 5»).
**Hecho con commit local en los dos repositorios, sin push ni servidor:** paso 5, página conectada (versión 87).
- VERTEX: `gasConexion.ts` (pone la sesión; la página nunca la recibe), `PantallaGas.tsx`, `gasPuente.ts`; `/situacion?vista=1&conocido=` entrega el estado del motor, y salen los avisos «Presión baja» y «Nivel bajo».
- Página: `conexion.js`, `cola.js`, `anotaciones.js` y `tablero.js`. Contrato entre las dos: `TEMPORAL/glp_paso_5/CONTRATO.md`.
**Comprobado:** `tsc` limpio en los dos; frontend 565 de 565; página 148 de 148; backend 930 de 931: falló una de `correo.cierre.spec.ts`, ajena a GLP, que sola pasa 12 de 12. Vista igual al servidor salvo redondeo en 9 momentos.
**Sin comprobar:** nada visto en navegador ni enviado de verdad a `VERTEX_V2`.
**Tarea:** paso 6, cargar los 79 eventos y lo anotado a mano. El guion lo revisa Opus y correrlo pide su «sí».
**Rescate:** `TEMPORAL/glp_paso_5/rescate/glp_navegador.json` (no borrar hasta cargarlo). Dos lecturas vigentes que no están en los 79 eventos: 29/12 a las 20:25 y a las 20:59. En copias viejas hay una lectura del 28/12 a las 09:40 y cambios del 26/12 01:01 y 28/12 12:30 y 15:05: preguntar antes de cargarlos.
**Tener en cuenta:** `VERTEX_V2` no tiene datos de GLP: hasta el paso 6 la estación local sale sin lecturas.
**Pendiente aparte:** `graficas.guardar_grafica_mensual` sigue escrito en dos archivos (el suyo y `R__retencion.listar_compilaciones.sql`).
**Temporal:** `TEMPORAL/glp_pasos_3_4` y `TEMPORAL/glp_paso_5`. **Respaldo del PC:** `VERTEX_V2-V109-20261230.bak`, sin subir a Drive.

## (anterior) Siguiente conversación (30/12/2026, 50.ª) · GLP: conectar la página (paso 5)

**Leer:** `C:\Users\ISLENDER\Desktop\Proyecto_tanques_glp\docs\fases\F02_especialista_y_motor\PLAN_TODO_EN_BASE.md` («Servidor», «Página», «Pasos» y «Resultado de los pasos 3 y 4»; va allá porque este repositorio es público).
**Hecho con commit local en los dos repositorios, sin push ni servidor:** pasos 3 y 4.
- Rutas en `apps/backend/src/domains/gas`: `estados.*`, `descargues.*`, `situacion.controller.ts` (`/situacion`, `/historial`), `entrada.ts` (validadores comunes); `/lecturas` acepta `soloCompara` y `delOperario`.
- Cálculo: `calculo.service.ts` (cuándo; al anotar y cada 5 min, de a uno), `calculo.hilo.ts`, `calculo.motor.ts`, `calculo.traductor.ts`, `calculo.repository.ts`; `clima.service.ts` cada hora. Arranca en `main.ts`; sin `GLP_DIR` o sin `ESTACION_MOTOR.mjs` no hace nada.
- Base: `gas.listar_calculos` nuevo, aplicado en `VERTEX_V2`; sin migración. `VERTEX_DEMO` sigue en V109.
- En `Proyecto_tanques_glp`: `ESTACION_GLP.html` y `ESTACION_MOTOR.mjs` regenerados (versión 86).
**Comprobado:** igual a la página salvo redondeo, con los 79 eventos; dato tardío, fallo y guardado contra `VERTEX_V2`, todo deshecho (quedó sin datos de GLP); hilo compilado; `tsc` limpio. Suite: 933 de 935; las dos que fallaban eran por el redondeo, se ajustó el caso y su archivo pasa completo (la suite entera no se repitió).
**Tarea:** paso 5, página conectada: envío, cola «Por enviar», situación e iconos.
**Tener en cuenta:**
- A la misma hora el servidor aplica cierre, lectura y después lo demás. Si el cierre se anotó después de la lectura, la página debe enviarlo un segundo más tarde.
- La base no admite nivel 0 de cisterna: el fin del descargue la da por vacía.
- Al corregir van todos los datos (null si no aplica); en descargues, sin `destinos` se conservan los tanques y `[]` los quita.
- La situación vive en memoria: tras reiniciar sale vacía hasta el primer cálculo.
- `ESTACION_MOTOR.mjs` no exporta los avisos «Presión baja» y «Nivel bajo»: faltan en `/situacion`.
- `graficas.guardar_grafica_mensual` sigue escrito en dos archivos (el suyo y `R__retencion.listar_compilaciones.sql`); falta quitar el repetido.
**Aparatos con lecturas a mano (Islender, 30/12):** solo este PC. Antes del paso 5, rescatar lo guardado en su navegador; hasta entonces, no borrar sus datos.
**Temporal:** `TEMPORAL/glp_pasos_3_4` (guiones de comparación; sirven para el paso 6). Se borra con el trabajo desplegado y su «sí».
**Respaldo del PC:** `VERTEX_V2-V109-20261230.bak`, verificado, sin subir a Drive.

## (anterior) Siguiente conversación (30/12/2026, 49.ª) · GLP: todo en la base y un solo cálculo en el servidor

**Decisión de Islender (30/12):** todo lo que se anota y el resultado del cálculo van a la base; el servidor calcula una vez y las pantallas solo muestran. Reemplaza el paso 4 de la 48.ª.
**Leer:** `C:\Users\ISLENDER\Desktop\Proyecto_tanques_glp\docs\fases\F02_especialista_y_motor\PLAN_TODO_EN_BASE.md` («Servidor», «Pasos» y «Por comprobar»; plan aprobado; va allá porque este repositorio es público).
**Hecho, con commit local en los dos repositorios, sin push ni servidor:**
- Paso 1, en `Proyecto_tanques_glp`: `src/operacion.js` y `src/hora.js` separan el cálculo de la pantalla; `build.mjs` genera también `ESTACION_MOTOR.mjs`. Falta mirarla en el navegador.
- Paso 2, en `VERTEX_V2`: V110, V111 y 20 procedimientos aplicados; 173 archivos iguales a la base. `VERTEX_DEMO` sigue en V109.
**Comprobado:** cálculo idéntico antes y después con los 79 eventos; 121 pruebas de la estación en tres zonas horarias; 33 casos de `gas.*` y dos guardados a la vez, todo deshecho; líneas 1 a 6 y gráficas iguales; 833 pruebas del servidor (la 48.ª anotó 836; el código no cambió y no se halló la causa).
**Tarea:** pasos 3 y 4: rutas de estados, descargues, situación e historial, clima por hora, y cálculo en el servidor con `ESTACION_MOTOR.mjs`. Partir de `apps/backend/src/domains/gas/lecturas.*.ts` y de la cabecera de cada `database/procedures/R__gas.*.sql`.
**Tener en cuenta:**
- Las horas dentro de JSON van con segundos (`…T08:00:00.000Z`); sin ellos SQL Server las rechaza.
- `guardar_calculo` exige `punto_partida` en cada ajuste. `horario` y `fijo` no tienen columna: van ahí.
- Al corregir un descargue, `@destinos` NULL conserva los tanques y `'[]'` los quita; galones y propano NULL sí se borran.
- `graficas.guardar_grafica_mensual` está escrito en dos archivos (el suyo y `R__retencion.listar_compilaciones.sql`). En la base está el suyo; falta quitar el repetido.
**Pendiente de Islender, antes del paso 5:** en qué aparatos se anotaron lecturas a mano; no borrar los datos de esos navegadores.
**Respaldo del PC:** `VERTEX_V2-V109-20261230.bak`, verificado, sin subir a Drive.

## (anterior) Siguiente conversación (30/12/2026, 48.ª) · lecturas de GLP: conectar la página

**Situación:** V106 a V109 y las rutas de lecturas están en PC, GitHub y servidor (`62d3b13`). `gas.LecturasTanque` está vacía: la página todavía no guarda en la base.
**Rutas:** `GET /api/gas/lecturas?desde&hasta&equipo&anuladas=1` (Ver); `POST /api/gas/lecturas`, `POST …/corregir` y `POST …/anular` (Editar). Campos: `clave` (UUID que genera la página), `equipo`, `instante` ISO con zona, `nivelIzq`, `nivelDer`, `magnatel`, `presionPsi`, `temperaturaC`, `estimado`; corregir y anular llevan `lecturaId`. 201 nueva, 200 reintento; 400, 403, 404 y 409 con `{error}`.
**Decidido, no volver a preguntar:**
- Quién anota: el permiso «Insumos de gas» del rol. Editar anota, corrige y anula; Ver consulta.
- Todo sigue en la demo, también las lecturas reales de tanques. El paso a la base real será uno solo, cuando la base esté cuadrada; nunca las dos a la vez. No proponer borrar la demo.
- Corregir reemplaza y conserva la anterior. Corregir y anular **no piden motivo**. Quién y cuándo, siempre en la auditoría.
- Un solo decimal; temperatura de −10 a 60 °C.
**Comprobado:** 836 pruebas del servidor y 558 de la página; rutas reales contra `VERTEX_V2`, con tres envíos simultáneos que dejan una lectura. En el servidor, guardar se probó y se deshizo.
**Tarea:** paso 4 de `PLAN_LECTURAS_EN_BASE.md`: puente en `PantallaGas.tsx` y `gasPuente.ts`, y envío, cola y rehacer en la maqueta. Después, paso 5: pasar los eventos ya anotados y comparar niveles.
**Respaldos:** PC, `VERTEX_V2-V108-20261230.bak` (antes de V109), sin subir a Drive. Servidor, `VERTEX_DEMO-antes-V106-20261230.bak`; siguen allí los de V102 y V103, por borrar con su «sí».
**Siguen de la 47.ª:** lo «Decidido», la escritura de `EstadosEquipo`, prensas y molinos, y ESP32.

## (anterior) Siguiente conversación (30/12/2026, 47.ª) · lecturas de los tanques de GLP en la base

**Situación:** etapas 1 a 4 hechas en `VERTEX_V2` (V106, V107 y V108), con commit local y sin push. El servidor sigue en V105.
**Etapa 4 (V108):** sistema `EST_GLP`, «Estación de GLP», en `INSUMOS_GAS`; número 7, porque varias consultas buscan la línea solo por número y 1 a 6 son las líneas. Tipos 4 `TANQUE_GLP`, 5 `BOMBA_GLP` y 6 `CISTERNA_GLP`. Equipos 343 a 347 `GLP-T1` a `GLP-T5`, 348 y 349 `GLP-B1` y `GLP-B2`, 350 `GLP-CIS` (una sola fila para todas las cisternas). Son 198 equipos.
**Detalles de la carga:** T1 está vigente como equipo; su fuera de servicio se anotará como Inactivo. `Equipos` no tiene columna de capacidad: sigue en la página (T1 a T4, 10.000 gal; T5, 34.000). El B3 no se cargó: falta saber si es bomba o compresor. `planta.guardar_equipo` exige tramo a todo equipo fijo; por eso V108 va directo a las tablas.
**Comprobado:** filas anteriores sin cambios; árbol, cajas, CEROS, objetos de Gráficas y resumen de 190 equipos (1 y 2/12) iguales con y sin la carga; tsc limpio; pruebas del servidor bien. `gas.spec.ts` y `permisos-rutas.spec.ts` se cayeron al arrancar (0xC0000409, falla ya conocida) y pasaron al correr cada uno por separado.
**Decidido, no volver a preguntar:**
- 1 Activo, 2 Inactivo, 3 Evento, 4 Mantenimiento, 5 Sin señal. El 5 solo lo escribe el cálculo; `EstadosEquipo` admite 1 a 4.
- En los CEROS el evento tapa a Activo o Inactivo; las dos capas son solo de `EstadosEquipo`.
- No recalcular el histórico: 145 tramos vienen de reglas anteriores y cambiarían.
- Tablas, procedimientos y funciones en uso llevan un nombre que diga la operación que realizan. Migraciones, guiones de una vez y pruebas no se renombran.
- Lo temporal va a `TEMPORAL/` del marco, una subcarpeta por tarea; se borra con su «sí» cuando el trabajo esté desplegado y conforme.
- Revisar respaldos o capturas: solo los del proyecto en curso.
**Tarea:** `gas.LecturasTanque` y sus procedimientos (paso 2 del plan). Antes, Islender decide: quién puede anotar, en qué base se guarda y si una lectura se puede corregir.
**Al escribir `EstadosEquipo`:** validar que `tipo_evento` sea de gas y que no haya evento durante un mantenimiento.
**Leer:** `C:\Users\ISLENDER\Desktop\Proyecto_tanques_glp\docs\fases\F02_especialista_y_motor\PLAN_LECTURAS_EN_BASE.md`, «Tablas», «Decisiones de Islender» y «Pasos».
**Pendiente:** prensas y molinos, cuando Islender dé la lista de máquinas.
**Respaldo:** el único local es el de V106; no incluye V107 ni V108. Drive no se pudo revisar: `rclone` no encontró su configuración en el PC.
**Para el servidor (con «sí»):** respaldo; V106, V107 y V108, enseguida `aplicar_funciones_vistas_y_procedimientos.ps1` y el código, todo junto.
**ESP32:** el lote lleva las lecturas en `puntos` y solo acepta `inversor_num`. Sigue pendiente `@registros` por `@lecturas`.

## (anterior) Siguiente conversación (30/12/2026, 46.ª) · mejora de la estructura, etapa 4: cargar sistemas y equipos

**Situación:** etapas 1, 2 y 3 hechas en `VERTEX_V2` (V106, V107 y sus procedimientos), con commit local y sin push. El servidor sigue en V105.
**Etapa 2 (V107):** catálogo `ESTADO_EQUIPO`; `BloquesEstado.segmento` en tinyint; `planta.EstadosEquipo` creada y vacía. 70 tablas. Cambiaron 5 procedimientos; el servidor traduce el número solo en `equipos.service.ts`; claves `ACTIVO` / `INACTIVO` en servidor y pantallas.
**Etapa 3:** de 24 archivos se corrigieron 3; los otros 21 no necesitan cambio. `resumen_estados` da «sin datos» a un tipo sin inversor; `asignar_inversor_punto` rechaza los tipos sin inversor; `asignar_baliza` solo acepta equipos móviles. La regla sale de `planta.TiposEquipo` (`inversores_esperados`, `es_movil`), sin nombres fijos.
**Error corregido:** `asignar_inversor_punto` y `asignar_baliza` no ponían el número de la fila y fallaban al guardar una conexión nueva. El servidor probablemente aún lo tiene.
**Comprobado:** 10 casos de inversor, baliza y resumen sin guardar nada; 190 equipos iguales. En la etapa 2, minutos por estado de 155 equipos, resumen diario, gráficas y resumen de 190 equipos iguales antes y después; restauración de noviembre con 0 diferencias; tsc limpio; 752 pruebas del servidor y 558 de pantallas.
**Decidido, no volver a preguntar:**
- 1 Activo, 2 Inactivo, 3 Evento, 4 Mantenimiento, 5 Sin señal. El 5 solo lo escribe el cálculo; `EstadosEquipo` admite 1 a 4.
- En los CEROS el evento tapa a Activo o Inactivo; las dos capas son solo de `EstadosEquipo`.
- `min_encendido`, `min_apagado`, «línea apagada», «baliza encendida» y el motivo «Apagado» de Cambios de estado no se renombran.
- No recalcular el histórico: 145 tramos vienen de reglas anteriores y cambiarían.
- Una sola palabra: **punto**. Los cambios de nombre en bloque, con un solo comando y sin agentes.
**Pendiente de `EstadosEquipo` (tarea de gas):** el procedimiento que escriba debe validar que `tipo_evento` sea de gas y que no haya evento durante un mantenimiento.
**Noviembre local:** los 5 archivos se regeneraron el 30/12 porque su huella no coincidía con la registrada; ya coincide.
**Tarea:** etapa 4: cargar la estación de GLP y sus tanques en `planta.Sistemas`, `TiposEquipo` y `Equipos`; prensas y molinos, cuando Islender dé la lista de máquinas. Primero la lista de lo que se carga y su «sí». Un tanque lleva `inversores_esperados` 0 y `es_movil` 0. `equipo_num` y `tipo_equipo_num` no son automáticos: se ponen a mano.
**Leer:** `C:\Users\ISLENDER\Desktop\Proyecto_tanques_glp\docs\fases\F02_especialista_y_motor\PLAN_LECTURAS_EN_BASE.md`, «Mejora de la estructura de Vertex».
**Para el servidor (con «sí»):** respaldo; V106 y V107, enseguida `aplicar_funciones_vistas_y_procedimientos.ps1` y el código, todo junto.
**ESP32:** el lote lleva las lecturas en `puntos` y solo acepta `inversor_num`. Sigue pendiente `@registros` por `@lecturas`.

## (anterior) Siguiente conversación (30/12/2026, 45.ª) · mejora de la estructura, etapa 2: estados en número

**Situación:** etapa 1 hecha en `VERTEX_V2` (V106 y sus procedimientos). tsc limpio y 1.310 pruebas pasan; consultas del servidor comprobadas contra la base. Sin commit; el servidor sigue en V105.
**Etapa 1:** `planta.Empresas` (Cerámica Italia, NIT vacío) y `Plantas.empresa_id`; retiradas EMPACADO y SEMIELABORADOS (en el árbol «Semielaborados» es solo un título); «toma» pasó a «punto» en base, datos, servidor y pantallas (T1 → P1). 69 tablas.
**Decidido, no volver a preguntar:**
- Una sola palabra: **punto**. Ni «toma» ni «conexión». Quedan con el nombre viejo solo los registros viejos de auditoría, sus 5 acciones inactivas, `sistema.EquivalenciasLlaves` y las migraciones viejas; en pantalla se leen «punto».
- Los cambios de nombre en bloque se hacen con un solo comando, nunca con agentes.
- Estados: 1 Activo, 2 Inactivo, 3 Evento, 4 Mantenimiento; un evento puede coincidir con Activo o Inactivo.
**Tarea:** etapa 2 (V107): catálogo `ESTADO_EQUIPO` en `sistema.Catalogos`, `BloquesEstado.segmento` (1.555.992 filas) a tinyint, tabla `planta.EstadosEquipo`; 7 procedimientos y 39 archivos por revisar. Los minutos por estado de cada equipo deben dar igual antes y después. Detalle: `C:\Users\ISLENDER\Desktop\Proyecto_tanques_glp\docs\fases\F02_especialista_y_motor\PLAN_LECTURAS_EN_BASE.md`, «Mejora de la estructura de Vertex».
**Para el servidor (con «sí»):** V106, enseguida `aplicar_funciones_vistas_y_procedimientos.ps1` y el código, todo junto; respaldo antes.
**ESP32:** el lote lleva las lecturas en `puntos` y solo acepta `inversor_num`. Sigue pendiente `@registros` por `@lecturas`.

## (anterior) Siguiente conversación (30/12/2026, 44.ª) · mejora de la estructura, etapa 1

**Situación:** plan aprobado por el usuario el 30/12; nada ejecutado y la base sin tocar. Está fuera de este repositorio, que es público: `C:\Users\ISLENDER\Desktop\Proyecto_tanques_glp\docs\fases\F02_especialista_y_motor\PLAN_LECTURAS_EN_BASE.md`, secciones «Áreas y sistemas acordados» y «Mejora de la estructura de Vertex».
**Tarea:** etapa 1: tabla `planta.Empresas`, retirar dos áreas repetidas y cambiar «toma» por «punto». Primero mostrar qué pasa con los permisos y el árbol al quitar `SEMIELABORADOS`; escribir la migración (V106, comprobar que V105 sea la última), revisarla y esperar el «sí» antes de correrla en `VERTEX_V2`, con respaldo.
**Decidido, no volver a preguntar:**
- El esquema `planta` se queda como está.
- Niveles: empresa, planta, área, sistema, equipo, componente. Prensas y molinos son sistemas; se cargan como filas, sin tabla por máquina.
- Estados numéricos 1 Activo, 2 Inactivo, 3 Evento, 4 Mantenimiento; un evento puede coincidir con Activo o Inactivo.
- De 68 a 71 tablas. No se quitan índices.
**Después:** etapas 2 a 4 del plan; recepción del ESP32 (`@registros` por `@lecturas`); los pendientes de la 43.ª.
**Sin commit:** esta sección, y en el repositorio de la estación de GLP su `ESTADO.md` y el plan.

## (anterior) Siguiente conversación (29/12/2026, 43.ª) · elegir el siguiente trabajo

**Situación:** la estación de GLP en VERTEX (`4ae0eaa`) y la maqueta v78 (`05fe659`, en `Desktop\Proyecto_tanques_glp`) están subidas y desplegadas. Detalle en la última línea de `apps/frontend/CAMBIOS.md` y en `docs/OPERACION.md`.
**Subido y desplegado (29/12, `4ae0eaa`):** `gasPuente.ts` (T2 a T5 y las cuatro vistas al pie de la dona), el Tanque 1 del árbol y la maqueta v76 (`cd8232b`).
**Hecho:** el consumo de la estación. Detalle en el `ESTADO.md` de la maqueta, sección «Siguiente conversación» (los datos de planta no se escriben aquí: este repositorio es público).
**Subido y desplegado (29/12):** recarga sola por versión nueva (`src/shared/version.ts`). Empieza a servir desde el despliegue siguiente al que la publique.
**Sin confirmar en pantalla:** tocar el cuerpo del tanque con Aislar encendido, tableta (`--nav:197px`, calculado) y celular.
**Norma:** cambios visuales sencillos, sin imagen previa y sin pruebas (`CLAUDE.md` del marco, puntos 2 y 5).
**Al desplegar desde el PC:** `git -c core.autocrlf=false -c core.eol=lf archive --format=tar.gz`, `scp`, comprobar la huella y extraer allá. «Actualizar todo» incluye la maqueta: buscar esa frase en la sección 38.ª.
**Pendientes, cada uno con su plan y su «sí»:**
1. «Insumos de gas», parte 2: guardar las lecturas en la base (hoy quedan solo en el navegador).
2. Separar del todo LINEAS y MANTENIMIENTO; solo importa cuando un rol tenga una y no la otra.
3. Mejoras 3 y 4 de la auditoría (34.ª).
4. Celular en un teléfono real: pantalla completa en Chrome; en ~1062 px se enciman textos en Mantenimiento y se corta el título de Tendencia.

## (anterior) Siguiente conversación (28/12/2026, 40.ª) · elegir el siguiente trabajo

**Situación:** lo anterior está terminado y subido; PC, GitHub y servidor iguales. Nada a medias.
**Archivos según el trabajo elegido:** permisos, `CONTRATO_PERMISOS_AREAS.md`; estación de GLP, secciones 37.ª y 38.ª de este archivo.
**Pendientes, cada uno con su plan y su «sí»:**
1. «Insumos de gas»: ajustes que el usuario dijo que faltan y qué botones nuevos de la maqueta («Aislar», «Recircular») pasan al árbol o a la barra.
2. «Insumos de gas», parte 2: guardar las lecturas en la base (hoy quedan solo en el navegador).
3. Separar del todo LINEAS y MANTENIMIENTO; solo importa cuando un rol tenga una y no la otra.
4. Mejoras 3 y 4 de la auditoría (34.ª).
**Los cambios dentro de la maqueta** (tanques, cuadros, datos generales) se hacen en la conversación de `Proyecto_tanques_glp`, no aquí. Aquí solo «sube la maqueta».
**Avisar el peso de la conversación** (usuario, 28/12): ver la norma 4 del `CLAUDE.md` del marco.

## (anterior) Siguiente conversación (28/12/2026, 39.ª) · permisos por área y gestión de usuarios

**Hecho (V105):** el rol define las áreas del árbol y el usuario sus pestañas; vale el nivel menor de los dos. Reglas en `CONTRATO_PERMISOS_AREAS.md`. Áreas y pestañas sin permiso salen en gris; el servidor niega sus datos. En Administración › Usuarios, cada fila tiene lápiz, pausa, llave y papelera, y «Crear usuario» abre un diálogo; la página aparte se eliminó.
**Pruebas:** backend 752, frontend 548 y recorrido real en local (solo gas, solo LINEAS, solo MANTENIMIENTO, cambio de rol y suspensión con sesión abierta, retiro y borrado).
**Limitaciones conocidas:**
- LINEAS y MANTENIMIENTO no están del todo separadas: sin MANTENIMIENTO aún se ven CEROS de banco en Bandeja, Energía, Red y Gráficas; sin LINEAS, la pestaña Mantenimiento muestra CEROS en líneas.
- Un suspendido con la estación abierta la sigue viendo hasta que venza su pase.
- BANCO_1, BANCO_2 y DISPONIBLES no tienen sección: `planta.listar_ceros` solo los da al administrador (ya era así).
**Servidor (28/12):** commit `8304a43` y V105 en `VERTEX_DEMO`; `apps/` y rutinas iguales a las del PC.
**Invitado de la estación (28/12):** ya tiene el rol `CONSULTA_GLP` en la web; el usuario entró con su sesión y confirmó que solo ve la estación. No se repitió en la web la prueba de pedir datos ajenos directamente al servidor (en local, negados).

## (anterior) Siguiente conversación (28/12/2026, 38.ª) · usuario de solo consulta de la estación de GLP
**Hecho:** rol `CONSULTA_GLP` (V104). El backend solo le deja la estación y sus propios permisos (lista blanca en `soloGas.ts`); todo lo demás, 403. En pantalla entra directo a la estación: árbol solo con «Insumos de gas», sin salir, sin «Llegó cisterna» y sin anotar lecturas. Simulador, válvulas, «Aislar» y «Recircular» siguen, y no guardan nada en el servidor.
**Probado en el PC con un usuario real de ese rol:** clave temporal, cambio obligatorio, clave final con espacios y tilde, 12 rutas ajenas en 403 y la pantalla completa. Backend 743/743, frontend 533/533, `tsc` 0 errores. Queda desactivado `prueba.glp.local` en `VERTEX_V2` (la auditoría impide borrarlo).
**Crear el usuario (lo hace el administrador en Administración → Usuarios):** usuario nuevo, rol «Consulta GLP»; entrar una vez con la clave temporal y poner la definitiva. La clave no se escribe en ningún documento.
**Servidor (28/12):** commit `b0826b7` y V104 en `VERTEX_DEMO`; `apps/` igual al commit; maqueta v51, la misma del PC. Falta comprobarlo allá con el usuario ya creado.
**nginx (28/12):** ya no anota `/api/gas/ver/` (bloque propio en `sites-available/vertex`; copia previa en `/root/nginx-vertex.previo`).
**«Actualizar todo» incluye la maqueta:** copiar `ESTACION_GLP.html` y `ESTACION_DATOS.js` a la carpeta de `GLP_DIR` (usuario, 28/12). También con «sube la maqueta».
**Pendiente:** los ajustes que el usuario dijo que faltan, qué botones nuevos pasan al árbol y la parte 2 (guardar lecturas en la base), cada uno con su plan. Sin probar: teléfono.

## (anterior) Siguiente conversación (27/12/2026, 37.ª) · «Insumos de gas» abre la estación de GLP (parte 1): desplegado
**Hecho en el PC, con commit:** el área «Insumos de gas» abre la maqueta 3D viva de `Desktop\Proyecto_tanques_glp` con el diseño de Arturo (elegido por el usuario): árbol y barra se mantienen, la barra cambia a los botones de la estación, y al simular hay borde y aviso ámbar.
**Cómo funciona:** el backend (`domains/gas`, solo lectura) lee `ESTACION_GLP.html` y `ESTACION_DATOS.js` de `GLP_DIR` (`.env`) y los entrega con un pase que vence con la sesión. VERTEX mira cada 10 s si hay versión nueva: sin uso, la carga sola; en uso, sale «Nueva versión»; con una lectura a medio anotar, espera. Todo lo que toca la maqueta vive en `gasPuente.ts`.
**No cambiar en la maqueta sin avisar aquí:** los nombres de esos dos archivos ni los `id` de sus botones; si falta uno, VERTEX deja los botones originales. Lo que se añada allá (hoy «Aislar» y «Recircular») se ve solo, dentro del 3D.
**La maqueta y los datos de planta NO van a GitHub (es público).**
**Probado con una copia de la maqueta:** sesión, botones, simulación, versión nueva, archivo a medias, archivo ausente y botón renombrado. El usuario lo miró con su sesión: se ve bien. `tsc` 0 errores; backend 702/702; frontend 529/530 en la suite, y la restante (teclado) solo pasó de 5 s: repetida sola, 3 de 3.
**Sin probar:** teléfono.
**Servidor (27/12):** commit `ad928c0` y copia privada de la maqueta v51 (carpeta de `GLP_DIR`, fuera de la web). Comprobado: `apps/` igual al commit, `/health` conectada, sin sesión no entrega nada. Sin probar allá con sesión. `VERTEX_REAL` y la base no se tocaron.
**«Sube la maqueta»:** copiar `ESTACION_GLP.html` y `ESTACION_DATOS.js` a esa carpeta (con nombre provisional y `mv`); sin compilar ni reiniciar.
**Pendiente:** 1) Los ajustes que el usuario dijo que faltan, y qué botones nuevos pasan al árbol (preparado para niveles: Recirculación → Tanque 2 → Válvulas de líquido). 2) Parte 2, con su propio plan: guardar en la base las lecturas; hoy las anotadas dentro de VERTEX quedan solo en ese navegador.

## (anterior) Siguiente conversación (27/12/2026, 36.ª) · Ficha más rápida y orden de botones: desplegado
**Estado:** commit `fd4fba1` en GitHub y desplegado en `VERTEX_DEMO` (27/12). `VERTEX_REAL` no se tocó.
**Hecho:** V103 (índice `IX_LectInv5_equipo` con frecuencia, potencia y bus DC, 81 → 97 MB) y `ficha.repository.ts` (un solo agrupado; las últimas lecturas solo miran los 15 min finales).
| Ficha, ms en local (mediana) | Antes | Ahora |
|---|---|---|
| CERO-003, julio a diciembre | 1.116 | 545 |
| CERO-001, julio a diciembre | 539 | 243 |
| CERO-003 / CERO-001, noviembre | 276 / 145 | 138 / 106 |
| CERO-003, una semana / un día | 79 / 34 | 64 / 21 |

**Verificado:** 190 equipos en 4 periodos (760 casos), 0 diferencias con la versión anterior; Energía, Producción y Periodo, mismos datos y no más lentos (9 casos); `tsc` 0 errores; pruebas de `equipos` 20/20.
**Botones (aprobado por el usuario, con Arturo y Alfonso):** Dashboard, Equipos, Bandeja, Mantenimiento, Planta, Producción, Energía, Red, Gráficas; las teclas siguen ese orden. Frontend: `tsc` 0 errores, 530/530 pruebas.
**Servidor:** V103 en 37 s. Consulta anterior → nueva, ambas ya con el índice nuevo (ms): CERO-003 julio a diciembre 1.710 → 997, noviembre 335 → 205; CERO-001 720 → 455 y 203 → 123; semana y día, sin cambio. 8 casos, 0 diferencias.
**Comprobado:** huellas de tramos y resúmenes iguales antes y después; procedimientos, funciones, vistas y triggers iguales al PC; `apps/` del servidor igual a `fd4fba1`; `/health` conectada.
**Copia previa:** `/var/opt/mssql/backup/VERTEX_DEMO-antes-V103-20261227.bak` (1,26 GB, verificada); también sigue allí la de antes de V102. El respaldo vigente (local y Drive) es el de V101.
**Sin probar:** varios usuarios a la vez.
**Bandeja por páginas: DESCARTADA por el usuario (27/12).** Se queda como está: todos los casos llegan de una vez. No volver a proponerla. El prototipo se deshizo sin commit.
**Sigue, con su propio plan y su «sí»:** mejoras 3 y 4 de la 34.ª (retirar lo que nadie usa y utilidades comunes del backend) y la conexión de `Desktop\Proyecto_tanques_glp`.

## (anterior) Siguiente conversación (26/12/2026, 35.ª) · V102 desplegada; siguen las mejoras de la auditoría
**Estado:** los commits `3cec8b5` y `58bd94e` están en GitHub y desplegados en `VERTEX_DEMO` (26/12, 16:10). `VERTEX_REAL` no se tocó.
**Base:** V102 con sus dos triggers, `recalcular_estados_equipo`, `listar_estados_pendientes`, `resumen_estados`; relleno de 152 equipos en 21 s, 0 errores; resumen del 1 al 12 de diciembre (1.674 filas de equipo, 550 de caja); sección `INSUMOS_GAS` (id 11).
**Comprobado:** huellas de tramos (T y R) y resúmenes por mes idénticas PC–servidor, 910 tramos de diciembre incluidos, y julio–noviembre iguales a antes del despliegue; procedimientos, vistas, funciones y triggers iguales; `apps/` del servidor igual a `58bd94e`; `/health` conectada; la tarea de 5 min dejó en 0 los 4 equipos pendientes, sin errores.
**Corregido en local:** `produccion.cambiar_estado_lote` tenía las tildes dañadas en `VERTEX_V2` (aplicado antes sin `-f 65001`); se volvió a aplicar el archivo del repositorio. El servidor estaba bien.
**nginx:** compresión en `/etc/nginx/sites-available/vertex` (no en `nginx.conf`, compartido con Synerbot). Probada con un JSON de prueba y con el paquete JS; no medida en una respuesta de la API con sesión.
**Copia previa:** `/var/opt/mssql/backup/VERTEX_DEMO-antes-V102-20261226.bak` (1,26 GB, verificada). El respaldo vigente (local y Drive) sigue siendo el de V101.
**Despliegues:** sacar el código con `git -c core.autocrlf=false archive`; sin eso los archivos llegan con CRLF y todos parecen distintos.
**Sin probar:** lo que ya listaba la 34.ª.
**Sigue, con su propio plan y su «sí»:** mejoras 1 (Ficha) y 2 (Bandeja por páginas) de la 34.ª, detalle en `auditoria_20261226.md`; después, 3 y 4, y la conexión de `Desktop\Proyecto_tanques_glp`.

## (anterior) Siguiente conversación (26/12/2026, 34.ª) · tramos con la regla del Dashboard: despliegue; después, mejoras de la auditoría
**Estado:** todo en `VERTEX_V2` local. Dos commits locales sin push: `3cec8b5` (punto 34, regla vieja) y el siguiente (regla nueva, V102 nueva, área «Insumos de gas» y auditoría). El servidor no se ha tocado.
**Decisión del usuario (26/12):** los tramos usan la regla del Dashboard (`series.service.ts`, `construirBloques`): EVENTO solo mientras dura (sin fin, 5 min; FALLA, SOBRECARGA, ALARMA); MANTENIMIENTO de retiro a regreso, sin anuladas. Prioridad: MANTENIMIENTO > EVENTO > SIN_SENAL > ENCENDIDO > APAGADO. El Dashboard muestra SIN_SENAL como APAGADO.
**Lo que reemplaza de la 33.ª:** ya no hay acumulados ni semilla 'R'. La V102 vieja se borró; `V102__recalculo_por_evento_y_orden.sql` crea dos triggers (`bandeja.TR_EventosInversor_estado_pendiente`, `mantenimiento.TR_Intervenciones_estado_pendiente`) que marcan el recálculo, también con órdenes SAP. `registrar_intervencion` vuelve a su versión anterior. `CK_v2_Bloques_forma` no cambia.
**Resultado:** diciembre, 152 equipos en 13,5 s (antes 7,5 min); EVENTO 87 h (antes 2.933); 910 tramos. Una lectura nueva: 54 ms por equipo (antes 384).
**Verificado (otro agente):** 152/152 equipos contra `construirBloques`, EVENTO y MANTENIMIENTO exactos, ENCENDIDO/APAGADO hasta 47,5 min en 12 días por los bordes de sesión; incremental = completo; triggers; atrasadas; cambio de mes, también con diciembre compilado y sin lecturas; dos sesiones; `app_demo_user`; julio–noviembre idénticos. Un fallo (número de ciclo con retiro posterior al inicio) corregido en el trigger y repetido: 8/8.
**No probado:** ventana mínima en el primer cálculo de un equipo nuevo si entra un evento a la vez; reversa de V102; exportar y restaurar un mes con datos y 0 filas 'R'; la tarea de 5 min con la regla nueva (con la vieja funcionó).
**CORRECCIÓN:** el Dashboard NO usa `planta.resumen_estados` y ninguna pantalla llama a sus rutas (`/api/equipos/:codigo/bloques` y `/resumen`). El arreglo de MANTENIMIENTO de ese procedimiento no cambia pantallas.
**Despliegue (con su «sí»):** push; respaldo de `VERTEX_DEMO` verificado; V102; `recalcular_estados_equipo`, `listar_estados_pendientes`, `resumen_estados`; `rellenar_tramos_mes_abierto.sql`; resumen del 1 al 12 de diciembre; `planta.guardar_seccion` con `INSUMOS_GAS`; backend y frontend; compresión JSON en nginx (`gzip_types` está comentado). Comprobar 910 tramos de diciembre iguales al PC, julio–noviembre sin cambio, `/health`, memoria y la tarea de 5 min.
**Área «Insumos de gas»:** en `ArbolPlanta.tsx`, antes de Mantenimiento; no abre nada todavía y falta que el usuario la mire. Después, con su propio plan, conectar `Desktop\Proyecto_tanques_glp` (un HTML con datos en el navegador): 1) mostrarlo dentro de VERTEX; 2) guardar lecturas en la base.
**Mejoras de la auditoría, después (`auditoria_20261226.md`, leer solo si hace falta el detalle):** 1) Ficha: índice y un solo agrupado (~70 líneas); 2) Bandeja por páginas (17.674 casos, 12,8 MB; ~250 líneas); 3) retirar `resumen_estados` y sus rutas, `bandeja.Bandeja`, `bandeja.registrar_paro`, `mantenimiento.guardar_repuestos_intervencion`; 4) utilidades comunes del backend.
**Copia previa y pruebas:** `C:\Users\Public\vertex\punto34\`.

## (anterior) Siguiente conversación (26/12/2026, 33.ª) · punto 34 y defecto de MANTENIMIENTO hechos en local; con commit local; falta el servidor
**Hecho solo en `VERTEX_V2` local, con commit:** `V102` (un tramo 'T' admite `reg_enc`, `reg_enc_marca` y `marca` = ciclo ya en evento), `planta.recalcular_estados_equipo`, `planta.listar_estados_pendientes`, `mantenimiento.registrar_intervencion` (con fecha pasada marca el pendiente), `scripts/rellenar_tramos_mes_abierto.sql` y la tarea del backend (`tramosEstado.ts`, `resumenDiario.tarea.ts`). Nadie escribe ya la clase 'R' ni `CiclosMotor` 'E'; lo existente se conserva.
**Cómo funciona:** cada tramo cubre [inicio, fin) y se parte en cada primero de mes; el cálculo sigue desde el último tramo, o desde el inicio del tramo donde cae la lectura atrasada. Semilla 'R' solo al arrancar un equipo sin tramos con acumulados.
**Relleno de diciembre:** 152 equipos, 283 tramos, 0 errores, 7,5 min. Resumen de diciembre recalculado (47 s).
**Verificado (otro agente):** 152/152 equipos iguales a `resumen_estados`; incremental = completo; lecturas atrasadas; cambio de mes, también con diciembre compilado; dos cálculos a la vez; julio–noviembre ('R' y resumen) idénticos. Una lectura nueva: mediana 384 ms por equipo.
**Defecto de MANTENIMIENTO CORREGIDO (26/12, con «sí»; aplicado en local):** en `R__planta.resumen_estados.sql:236` y `R__planta.recalcular_estados_equipo.sql:349` el `fin` sin calificar se tomaba de la orden y no de la lectura; ahora `k.fin` y `k.event_time`. Prueba 6 repetida: 15/15; minutos de mantenimiento iguales a los contados con las lecturas en 9 órdenes de prueba y en las 9 guardadas con lecturas en su periodo (octubre). Las otras 12 no tienen lecturas en su periodo: 0 min. 152/152 equipos siguen iguales y la base no cambió. Una orden sin `fecha_fin` marca solo el intervalo de lectura donde empieza (5 min). Los tramos guardados de julio–noviembre no se recalcularon.
**No probado:** exportar y restaurar de verdad un mes con datos y 0 filas 'R' (con 2026-06, vacío, exporta 0 filas y al comparar para por falta de resumen diario; `detalle_filas_mes` y `comparar_restauracion` sí funcionan sin 'R'); `ejecutar_purga` sin 'R', solo por código; la tarea de 5 min con el backend encendido.
**Límites:** no se recalcula solo si cambia después una postura o un umbral con fecha pasada, ni al cargar órdenes SAP (`cargar_ordenes_sap` no marca el pendiente).
**Copia previa y pruebas:** `C:\Users\Public\vertex\punto34\` (`tramos`, `ciclos`, `resumen`, `equipos` en `.bcp`, formato nativo; guiones en `v\`).
**Sigue:** servidor con su «sí» (incluye push): respaldo, V102, los procedimientos (también `resumen_estados`), relleno, resumen de diciembre y backend.
**Pendiente del usuario:** mirar en la web Gráficas, Bandeja, Ficha y Auditoría (desplegadas el 26/12).

## (anterior) Siguiente conversación (26/12/2026, 32.ª) · punto 34 liviano: tramos de estado sin la clase R
**Plan APROBADO por el usuario (26/12), solo en `VERTEX_V2` local.** No volver a pedir el plan: ejecutar. Commit y servidor, después, cada uno con su «sí». No hace falta el ESP32.
**Objetivo:** que `planta.BloquesEstado` guarde solo tramos (clase 'T') y nadie llene más la clase 'R' (una fila por lectura: 1.554.704, frente a 398 tramos). Sin esto, con datos reales no se calculan los minutos encendido/apagado/evento del resumen diario ni `enc`/`evt` de Gráficas.
**Leer solo:** `database/procedures/R__planta.{recalcular_estados_equipo,listar_estados_pendientes,resumen_estados,calcular_resumen_diario_equipo}.sql`, `database/scripts/rellenar_tramos_mes_abierto.sql`, `apps/backend/src/domains/retencion/{tramosEstado,resumenDiario.tarea}.ts`. Los del punto 34 están escritos con la clase R, SIN COMMIT y sin aplicar en ninguna base: se reescriben.
**Qué se hace:**
1. Migración V102 (confirmar que es el número siguiente): ampliar `CK_v2_Bloques_forma` para que un tramo 'T' pueda guardar `reg_enc` y `reg_enc_marca` (columnas que ya existen). Sin tablas ni columnas nuevas.
2. `recalcular_estados_equipo`: cada tramo guarda sus acumulados al cerrar y es el punto de partida del siguiente. Lectura atrasada (`calculo_pendiente_desde`): recalcular desde el inicio del tramo donde cae. Misma clasificación que `planta.resumen_estados`. No leer ni escribir 'R', salvo como semilla única del último mes cerrado, porque los tramos viejos no traen acumulados.
3. `listar_estados_pendientes`: comparar contra el fin del último tramo, no contra la última 'R'.
4. `mantenimiento.registrar_intervencion`: con fecha pasada, marcar `calculo_pendiente_desde` (hoy no lo hace).
5. Guion de relleno del mes abierto; tarea del backend cada 5 min (ya escrita, casi no cambia).
**Datos comprobados el 26/12:** `mantenimiento.CiclosMotor` clase 'E' (111 filas) no la lee ninguna pantalla (`CicloEquipo` usa la 'C'): decidir si se deja de escribir. Los tramos no tienen `fin` NULL; el último acaba en la última lectura (12/12 05:00). 16 equipos con `calculo_pendiente_desde`. El disparador `red.TR_LecturasInversor5min_estado_pendiente` pone ese pendiente. El detalle de un mes para los cierres cuenta la 'R' (`retencion.detalle_filas_mes`, `ejecutar_purga`, `comparar_restauracion`, `retencion.service.ts:44`).
**Cierres:** julio a noviembre NO se tocan y conservan su 'R'. Desde diciembre no se crea más; la que ya existe de diciembre se queda. Probar que un mes compile, exporte y se restaure con 0 filas 'R'.
**Orden:** guardar antes tramos, ciclos y resumen; un Sonnet (09 Base de datos) escribe la base; Opus hace el backend y revisa el diff; aplicar solo esos archivos, uno por uno; 3 equipos; rellenar diciembre; recalcular su resumen; otro Sonnet verifica contra `resumen_estados` en todos los equipos con lecturas, más lecturas atrasadas, cambio de mes, intervención con fecha pasada, dos cálculos a la vez y julio–noviembre iguales. Costo estimado: 250–350 mil tokens.
**Cuidados:** el servidor tiene 2 núcleos y SQL Server Express; con poca memoria libre en el PC las consultas hacen fila (no lanzar más de 2 comparaciones a la vez). Una variable de tabla grande reutiliza planes malos: usar #temp con `OPTION (RECOMPILE)`; textos en #temp con `COLLATE DATABASE_DEFAULT`.
**Pendiente del usuario:** mirar en la web Gráficas, Bandeja, Ficha y Auditoría (desplegadas el 26/12).

## (anterior) Siguiente conversación (26/12/2026, 31.ª) · consultas rápidas desplegadas; sigue el punto 34 liviano
**Hecho (26/12, commit `9507b75`, push y desplegado en `VERTEX_DEMO` con orden del usuario):** estudio de las 68 tablas terminado (`estudio_tablas_20261226/informe_final.md`) y aceleradas las cuatro consultas lentas.
**Archivos:** `database/procedures/{R__graficas.obtener_series_grafica,R__seguridad.listar_auditoria}.sql` (aplicados en `VERTEX_V2`), `apps/backend/src/domains/bandeja/bandeja.repository.ts`, `apps/backend/src/domains/equipos/ficha.repository.ts`.
| Consulta (ms, SQL o repositorio en local, en caliente) | Antes | Ahora |
|---|---|---|
| Gráfica planta, 12 días, corriente y potencia | 2.352 | ~505 |
| Gráfica L2, noviembre | 3.575 | ~310 |
| Gráfica planta, noviembre, las 16 variables del inversor | 12.709 | ~1.650 |
| Bandeja, julio a diciembre | 1.755 | 1.075 |
| Ficha, julio a diciembre (CERO-001 / CERO-003) | 1.134 / 2.353 | 657 / 1.146 |
| Ficha, noviembre (CERO-001 / CERO-003) | 735 / 677 | 155 / 274 |
| Auditoría, sin filtros | 220 | 46 |

**Con 6 usuarios a la vez (peor caso, gráficas):** planta 12 días 22,8 → 2,5 s; L2 noviembre 7,1 → 1,3 s; planta noviembre 52 → 6–7 s.
**Ajustes tras la primera verificación:** el bloque de nodos reutilizaba el plan de un CERO para toda la planta (defecto anterior; hubo cortes de 180 s) y ahora calcula su plan en cada llamada; `MAXDOP 2`, el mejor con 6 usuarios. Con poca memoria libre en el PC las consultas hacen fila (`RESOURCE_SEMAPHORE`).
**Verificado contra la versión anterior, 0 diferencias de datos:** gráficas, versión final (1.138 casos: todos los CEROS, cajas, tramos, líneas y planta), Auditoría (304 casos), Bandeja (20) y Ficha (180: 70 CEROS en noviembre, 16 en jul-dic y dos días). `tsc` 0 errores; pruebas de los cuatro dominios 109/109.
**En el servidor (mediana, ms, antes → ahora; 15 consultas, 0 diferencias):** planta 12 días 4.407 → 1.935; L2 noviembre 3.020 → 1.352; planta noviembre 16 variables 51.592 → 6.354; Bandeja jul-dic 3.996 → 2.849; Ficha jul-dic 3.386 → 2.209; Ficha noviembre 574–716 → 236–425; Auditoría 359 → 79. Caja por hora, 5 días: 271 → 393 (única más lenta).
**Sin probar:** pantallas (las mira el usuario) y varios usuarios a la vez en Bandeja, Ficha y Auditoría. Con 2 núcleos, los periodos largos siguen sobre 1 s en el servidor.
**Punto 34:** plan aprobado, ver la 32.ª, arriba.
**ESP32:** no hace falta para el punto 34. `captura.repository.ts` envía `@registros` y `red.recibir_lote_ventanas_5min` lo rechaza («formato piloto retirado»); el programa de prueba del ESP32 usa ese formato viejo. Corregir y probar con paquetes simulados antes de conectarlo.
**Después, cada uno con su «sí»:** 1) limpiar `red.PaquetesRecibidos` a 14 días (hasta ~340 MB); 2) quitar `sistema.EquivalenciasLlaves` y unir `sistema.TareasProgramadas` con `seguridad.Auditoria` (68 → 66 tablas); 3) recepción del ESP32: según el código, el backend envía el formato viejo y el procedimiento lo rechaza (sin probar; antes de conectar equipos reales); 4) rehacer el punto 34 sin depender de la clase R; 5) puntos 35 y 28, y Gráficas.

## (anterior) Siguiente conversación (25/12/2026, 30.ª) · estudio para reducir tablas y peso de la base
**Decisión del usuario (25/12):** primero el estudio; el punto 34 (tramos de estado) queda escrito y EN PAUSA. Lo más importante es el tiempo de respuesta: hoy lo más lento son ~2 s, quisiera < 1 s. Ideal suyo: tablas al mínimo (piensa en unas 37; idea, no meta fija).
**Tarea (aprobada, SOLO LECTURA):** por cada una de las 68 tablas de `VERTEX_V2`: quién la escribe, quién la lee (procedimientos, vistas, funciones, disparadores, backend), filas, MB y si repite información. Medir las pantallas que pasan de 1 s. Entregar una lista: quitar, unir, dejar o cambiar por un índice, con ahorro, riesgo y efecto en los cierres. No se cambia nada: cada cambio va después con su «sí» y se compara en tiempo contra lo de hoy.
**Agentes:** 2 Sonnet en paralelo (09 base, 08 backend), máx. 30 llamadas cada uno; Opus consolida. ~200 k tokens entre todos.
**Medido el 25/12 en local:** 68 tablas, 7,53 millones de filas, 937 MB.
| Tabla | Filas | MB | % |
|---|---|---|---|
| `red.LecturasInversor5min` | 3.999.287 | 416 | 44,4 |
| `red.PaquetesRecibidos` | 16.939 | 342 | 36,5 |
| `red.LecturasNodo5min` | 1.857.228 | 115 | 12,3 |
| `planta.BloquesEstado` | 1.555.102 | 35 | 3,7 |

41 tablas tienen entre 1 y 100 filas y 1 está vacía: pesan casi nada.
**Preguntas del estudio:** 1) `PaquetesRecibidos`: qué guarda, quién lo lee y si se aplica `CRUDO_RETENCION_DIAS` = 14 (sin investigar). 2) `BloquesEstado`: la clase 'R' sale de las lecturas y Equipos calcula los estados en vivo (`planta.resumen_estados`) sin usarla; la 'T' la leen `calcular_resumen_diario_equipo` y `obtener_series_grafica`; ¿se puede reducir o quitar? Los cierres archivan y cuentan la 'R' (`retencion.detalle_filas_mes`, `ejecutar_purga`, `comparar_restauracion`): julio a noviembre están cerrados con sus 4 copias y no se rehacen. 3) `sistema.EquivalenciasLlaves` (3 MB): ¿sigue en uso?
**Punto 34 en pausa, SIN COMMIT y sin aplicar en ninguna base** (revisado por Opus; solo sintaxis validada): `database/procedures/R__planta.recalcular_estados_equipo.sql`, `R__planta.listar_estados_pendientes.sql`, `orden_aplicacion.txt`, `database/scripts/rellenar_tramos_mes_abierto.sql`, `apps/backend/src/domains/retencion/{tramosEstado.ts,resumenDiario.tarea.ts}` (`tsc` sin errores).
- No desplegar ni correr el guion de aplicar procedimientos hasta decidir: los crearía. Si el backend local arranca así, solo avisa una vez que falta el procedimiento.
- Si se retoma: solo diciembre y solo local; guardar antes tramos, ciclos y resumen; medir con 3 equipos; rellenar; recalcular el resumen; otro agente compara contra `resumen_estados` y comprueba julio a noviembre. Faltan pruebas. El servidor, con «sí» aparte.
**Después del estudio:** lo que se apruebe de él, puntos 34, 35 (la purga puede ejecutarse sola al 80 %) y 28 de `PENDIENTES_MEJORA.md`, y luego Gráficas.
**No se hace:** cambios en la base, purga, ni nada en `VERTEX_REAL`.

## (anterior) Siguiente conversación (25/12/2026, 29.ª) · cierres con sus cuatro copias
**Estado:** julio a noviembre con las 4 copias verificadas (Drive, Correo 1, Correo 2, USB) y sin purgar; comprobado en la base del servidor. La purga está habilitada en pantalla (papelera roja): solo con orden expresa del usuario.
**Pantalla (publicada el 25/12, vista y aprobada por el usuario):** en Cierres mensuales los botones están en el dibujo: «Cerrar mes» (play), cajas de copia y «Purgar detalle» (candado o papelera; pide escribir PURGAR). El avance sale tenue bajo las cajas solo mientras trabaja; los correos se envían sin confirmar. `tsc` 0 errores; Administración 48/48.
**Archivos:** `apps/frontend/src/modules/pantallas/admin/{Cierres.tsx,cierres.module.css,admin.test.tsx}`.
**Push:** hecho el 25/12 (`7ef6cd3`); `main` igual a GitHub.
**Respaldo (25/12):** `VERTEX_V2-V101-20261225.bak` (696 MB) en `C:\Users\Public\vertex` y en `vertex-drive:VERTEX-respaldos/VERTEX_V2/`, huella SHA-256 igual en ambos; V100 borrado de los dos.
**Después, cada una con su «sí»:** credencial propia de Google para rclone; mostrar al instante lo último visto en Programa de producción; Auditoría y Gráficas con el usuario.
**No se hace:** purga, ni nada en `VERTEX_REAL`.

## (anterior) Siguiente conversación (23/12/2026, 28.ª) · copias por correo y USB de julio a noviembre
**Estado:** julio a noviembre cerrados en `VERTEX_DEMO` (COMPILADO, 5 archivos por mes con la misma huella en base, disco y Drive; restauración correcta; sin purga). Detalle en `docs/OPERACION.md`.
**Copias desde los botones (usuario, 23/12):** «Copiar a correo 1/2» envía por SMTP, comprueba las huellas en Enviados (IMAP) y registra; «Copiar a USB» escribe con el navegador (Chrome o Edge), relee, compara y registra. «Cerrar mes» se apaga con «Mes cerrado». Con las cuatro copias el mes se archiva solo; purgar sigue siendo orden aparte del usuario.
**USB:** los cinco meses ya están en `D:\VERTEX_cierres` con huellas comprobadas; falta registrarlos con el botón (elegir esa carpeta).
**Correo:** `scripts/servidor/configurar_correo.sh` lo corre el usuario en el servidor (cuenta que envía, dos destinos y contraseña de aplicación; nunca por el chat). Probar primero solo julio.
**Archivos:** `apps/backend/src/domains/retencion/{cierre.service,correo.cierre}.ts`, `apps/frontend/src/modules/pantallas/admin/{Cierres.tsx,copiaUsb.ts}`.
**Después, cada una con su «sí»:** respaldo local en V101 y su copia en Drive (reemplaza al V100); credencial propia de Google para rclone; mostrar al instante lo último visto en Programa de producción; Auditoría y Gráficas con el usuario.
**No se hace:** purga, ni nada en `VERTEX_REAL`.

## (anterior) Siguiente conversación (23/12/2026, 27.ª) · cerrar julio, agosto, septiembre y octubre en el servidor
**Estado:** el cierre funciona en `VERTEX_DEMO` (login, Drive, por partes) y la pantalla por mes está desplegada (`16f86ba`). Noviembre: compilado, 5 archivos en Drive y restauración con 0 diferencias. Julio a octubre: sin compilar, con datos completos; julio tiene «Cerrar mes» encendido.
**Sin push:** commits `4b9dc02`, `16f86ba` y el de documentos; al hacerlo se actualiza el sitio de demostración de Cloudflare (cambia `apps/frontend`).
**Tarea (APROBADA por el usuario el 23/12):** cerrar julio, agosto, septiembre y octubre, en ese orden y de uno en uno. Opus directo, sin agentes.
**Archivos:** `apps/backend/src/domains/retencion/cierre.service.ts` (solo si algo falla); `docs/OPERACION.md` (servidor). Acceso SSH en la memoria.
**Pasos, por cada mes:**
1. El usuario pulsa «Cerrar mes» en `vertex.sinerbyte.com` › Administración › Cierres mensuales (paso a paso, un paso por mensaje). Nunca en localhost.
2. Opus vigila `MemoryPeak` y `NRestarts` del servicio `vertex` (`MemoryMax=400M`). **En julio, sobre todo al compilar con sus gráficas: no está medido en el servidor.** Julio trae más lecturas (889.858 filas del inversor; los demás, unas 700.000).
3. Al terminar (~10 min; cada operación de rclone tarda ~1 min): huellas iguales en disco, base y Drive (`rclone hashsum sha256 --download`), `VERTEX_<aaaamm>_restauracion.json` presente, ninguna base `VERTEX_RESTAURA_*` y el mes siguiente encendido.
4. Anotar en `OPERACION.md`; commit con «aprobado», push con orden expresa.
**Después, cada una con su «sí»:** copias a mano de cada mes (CORREO_1, CORREO_2, USB) para archivarlo, guiando paso a paso; respaldo local en V101 y su copia en Drive (reemplaza al V100); mostrar al instante lo último visto en Programa de producción; Auditoría y Gráficas con el usuario.
**No se hace:** purga, ni nada en `VERTEX_REAL`.

## (anterior) Siguiente conversación (23/12/2026, 26.ª) · cierre de mes en el servidor
**Estado:** consulta de lotes hecha y desplegada (`5f3d271`; detalle en la 25.ª, abajo). Push al día.
**Tarea: plan APROBADO por el usuario el 23/12; se ejecuta sin repetir las cuatro líneas.** Dejar funcionando el cierre de mes en el servidor y probarlo con noviembre y Drive real, **sin purgar**. Opus directo, sin agentes, 50–70 mil tokens.
**Archivos:** `database/scripts/crear_login_retencion.sql`; `apps/backend/src/domains/retencion/` (`cierre.service.ts`, `retencion.service.ts`, `retencion.db.ts`, `drive.ts`); `docs/OPERACION.md` (servidor). Acceso SSH en la memoria.
**Visto en el servidor el 23/12 (solo lectura):**
- Procedimientos de `retencion` ya están. Faltan: login `vertex_retencion`; en `/opt/vertex/apps/backend/.env`, `RETENCION_DIR`, `RETENCION_DB_USER`, `RETENCION_DB_PASSWORD`, `RCLONE_REMOTO`; la carpeta de archivos.
- El servicio `vertex` corre con el usuario `vertex`, que no tiene `rclone.conf` (iría en `/opt/vertex/.config/rclone/`); los remotos `vertex-drive:`, `drive:` y `drive-cifrado:` son de root. Drive: 12,4 GB libres; disco: 21 GB libres.
- `VERTEX_DEMO` registra copia DRIVE verificada de noviembre (5 archivos), pero es de la prueba en el PC: `vertex-drive:VERTEX_cierres` no existe. Al cerrar de nuevo se exporta otra vez y esas copias se invalidan.
**Pasos:**
1. Local: en el guion del login, cambiar `dbcreator` (puede borrar cualquier base, también `VERTEX_REAL`) por `CREATE ANY DATABASE`; si el login ya existe, quitarle `dbcreator`. Comprobar en `VERTEX_V2` que la restauración de prueba crea y borra su base temporal con ese permiso.
2. Servidor: crear el login (**la clave la escribe el usuario**: darle el comando; no pedirla por el chat ni mostrarla), variables del `.env`, carpeta privada del usuario `vertex` y `rclone.conf` solo con `vertex-drive` (600). El usuario sabe que así VERTEX también puede ver `VERTEX-respaldos`.
3. Reiniciar `vertex` (corte de segundos) y comprobar `/health`.
4. **El usuario** pulsa «Cerrar mes» de noviembre en Administración › Cierres; Opus vigila el avance y la memoria.
5. Comprobar 5 archivos en Drive con su huella y restauración con 0 diferencias. Queda COMPILADO «en espera de copias» (CORREO_1, CORREO_2 y USB, a mano). Julio–octubre siguen sin cerrar.
6. Anotar en `OPERACION.md`; commit con «aprobado», push con orden expresa.
**Avance (23/12, 26.ª):** paso 1 HECHO: guion sin `dbcreator` (con `CREATE ANY DATABASE` y enlace del usuario huérfano), login local cambiado; restauración de noviembre en `VERTEX_V2`: 1.218.708 filas, 419 conceptos, 0 diferencias.
Paso 2 a medias: listos `/opt/vertex/retencion` (700), `rclone.conf` de `vertex` (600, solo `vertex-drive`), `RETENCION_DIR` y `RCLONE_REMOTO` en el `.env`; falta la clave (la escribe el usuario con `/root/vertex-retencion/clave_retencion.sh`). `vertex` sin reiniciar.
**Memoria (con el «sí» del usuario):** el cierre cargaba cada archivo entero (1.250 MB; el servicio tiene `MemoryMax=400M`). Ahora exporta y restaura por partes, mismo formato: pico 253 MB en local con noviembre, 0 diferencias y contenido idéntico al del código anterior; `tsc` limpio y 35 pruebas de `retencion` en verde.
Backend desplegado en el servidor y `vertex` reiniciado; allá, el archivo de planta (518.888 filas) se exporta en 30 s con pico de 141 MB bajo el tope de 400 MB.
**HECHO (23/12, 13:31–13:40):** pasos 1–5. Clave puesta y cierre de noviembre pulsado por el usuario; 5 archivos en Drive con huella correcta (relectura aparte) y restauración independiente con 0 diferencias. Detalle en `OPERACION.md`.
**Commit** hecho con «aprobado» (23/12); sin push. **Falta:** las copias a mano (CORREO_1, CORREO_2, USB).
**Pantalla Cierres mensuales por mes:** aprobada, commit `16f86ba`, desplegada el 23/12 (dibujo: `dibujo_cierres_por_mes.png`; pruebas: 76 de backend y 36 de Administración).
**No se hace:** purga (antes hay que comprobar que los números no cambian sin el detalle), pantallas, `VERTEX_REAL`.
**Después, cada una con su «sí»:** respaldo local en V101 y su copia en Drive (una sola vez; reemplaza al V100); mostrar al instante lo último visto en Programa de producción; Auditoría y Gráficas con el usuario.

## (anterior) Siguiente conversación (23/12/2026, 25.ª) · limpieza desplegada; respaldo V101 y cierre de mes
**Estado:** limpieza B, C y D HECHA y desplegada (`bb0c76a`), con «está bien» del usuario; detalle en `LIMPIEZA_2026-12-23.md`. `VERTEX_V2` y `VERTEX_DEMO` en V101; `VERTEX_REAL` no se tocó. Detalle en `OPERACION.md`.
**Comprobado:** `tsc` de backend y frontend sin errores. Pruebas: frontend 513 y backend 667 (la caída intermitente de abajo obliga a repetir ese archivo solo). Rutas con los 7 usuarios: 137 de 139; las otras 2 son la carga SAP de los ingenieros de mantenimiento (400 donde el guion espera 403; igual antes de V101).
**Sin probar:** rutas de Administración contra la base real (no hay usuario de prueba administrador).
**Falta, en este orden (cada una con sus cuatro líneas y su «sí»):**
1. Consulta de lotes lenta: **HECHA y aplicada el 23/12 en `VERTEX_V2` y `VERTEX_DEMO`** (`f8c408b` y la corrección siguiente). Solo la usa Administración › Planta › Producción.
   - `listar_lotes`: se quitó el resultado 2 (totales que ninguna pantalla leía; la API devuelve `recuadros: {}`). De 3,5–15 s a menos de 0,2 s.
   - `obtener_detalle_lote`: lee una vez (`#lec`) solo los CEROS de la línea del lote por fecha, y de ahí salen totales y desglose. Planes fijos (`KEEPFIXED PLAN`): sin ellos se recompila en cada llamada (más de 2 s).
   - Comprobado: los 95 lotes con cifras idénticas; `recalcular_fin_tentativo` igual en demo y en real, y un lote sellado igual (prueba deshecha). El orden de los dos motores de un CERO ahora es fijo (BOMBA, AGITADOR).
   - Las fórmulas del detalle son copia de `calcular_corrida_por_cero`, `calcular_corrida_en_vivo` y `totales_corrida`: si cambia una, cambiar la otra.
   - **Servidor:** lista de 26–49 s a 0,2–0,3 s; detalle de los lotes largos (179 y 180) de 6,5–7,2 s a 1,1–1,9 s; lote 271 de 1,2 a 0,4 s; en curso 0,2 s. Mismas cifras en los 5. En el PC local los tiempos varían mucho (poca memoria libre; un pico de 44 s con 3 a la vez): medir en el servidor.
   - Idea pendiente: mostrar al instante lo último visto y actualizar por detrás (frontend, con su «sí»).
2. Cierre de mes en el servidor: pasos en la 26.ª, arriba.
3. Respaldo local en V101 (reemplaza al V100) y su copia en Drive, después de esos cambios y una sola vez.
4. Auditoría y Gráficas, con el usuario.
Push al día, incluido este archivo.
**Hallazgos sin tocar:** `permisos-rutas.spec.ts` se cae a ratos (proceso, código 0xC0000409), también en `7793d82`.
`database/tests/permisos_rutas_local.cjs` apunta al puerto 3100 y a rutas `/c3` que ya no existen (hoy 3200 y `/vista`).
**Después:** lo pendiente de la 23.ª, abajo (cierre de mes en el servidor, Auditoría y Gráficas).

## (anterior) Siguiente conversación (23/12/2026, 23.ª) · contenedor común en Energía; después, cierre de mes en el servidor
**Estado:** V100 y velocidad desplegadas (`6d19cba`); local en 3200/5273. Sin commit: `ESTADO.md` y `OPERACION.md` (pedir «aprobado»).

**Tarea 1 HECHA el 23/12, con «está bien» del usuario:** contenedor `energia/CajaEnergia.tsx`. El «10 de 10» estaba bien: la lista medía 220 px y tapaba la fila 10 (CERO-070, apagado, 0 kWh); ahora 290 px.
tsc sin errores; suite 510 de 514: 3 selectores de prueba corregidos y 1 por tiempo límite; los dos archivos repetidos pasan (40 y 28).

**Tarea 1 · Energía y costos (diseño APROBADO por el usuario el 23/12, con imagen):** solo `apps/frontend/src/modules/pantallas`.
- Barra: un solo contenedor `fecha › Línea N ▾ › Equipos ▾`, igual al de las otras pestañas (modelo más parecido: `CajaLote` de Producción; también `CajaEquipo.tsx`). Reemplaza «Agregar equipos» y `BotonFechas` sueltos.
- Panel de equipos: **idéntico al actual** (casillas, kWh, «Todos», flecha «Ver uno por uno», Soportes, «Total marcado»); selección de varios. Sin buscador ni textos nuevos.
- **Cerrado al entrar**; se abre solo con «Equipos ▾» y se cierra con otro clic, clic fuera o Esc.
- La línea elegida es la misma del árbol; el lote se sigue eligiendo en el dibujo. Subpestañas y cálculos, sin cambios.
- Archivos: `PantallaEnergia.tsx` (franja ~155–190), `energia/energiaSvg.ts` (panel ~110–125), `energia/energia.css`, `desplegable.tsx`, `franja.css`.
- Revisar: en L3, 01–11/12, el panel dice «10 de 10» CEROS y se ven 9 filas, que ya suman los 1.290,4 kWh. Decir al usuario la causa antes de corregir.
- Un Sonnet 07; Opus revisa el diff. Sin pruebas hasta el «está bien» del usuario (localhost:5273); entonces tsc y vitest de frontend una vez, sin lanzar suites a la vez.

**Desplegado el 23/12** (`027c1b8`, detalle en `OPERACION.md`): frontend, respaldo V100 en Drive y log de `VERTEX_DEMO` en 264 MB. Limpieza: ver la 24.ª, arriba.

**Después, en orden (cada una con sus cuatro líneas y su «sí»):**
2. **Cierre de mes en el servidor.** Está construido (consola › Cierres) pero sin configurar allí: falta el login `vertex_retencion` (`database/scripts/crear_login_retencion.sql`; la clave la pone el usuario) y en el `.env` `RETENCION_*` y
   `RCLONE_REMOTO`. Probar con noviembre y Drive real, sin purgar. Noviembre: compilado y con archivos solo en el PC; faltan CORREO_1, CORREO_2 y USB. Julio–octubre: sin cerrar. Nunca se ha purgado.
   **Antes de purgar:** comprobar que los números no cambian sin el detalle (los bordes del mes, 5 h por UTC−5, y Gráficas lo leen). No urge: la base usa 1,2 de 10 GB.
   En el mismo paso, reducir el log de `VERTEX_DEMO` (3 GB casi vacíos, modelo SIMPLE) a 256 MB, como el 17/12.
3. Auditoría y Gráficas, con el usuario. Planta: lo que pesa es Producción (0,95–1,18 s).
4. Commit, despliegue, respaldo local nuevo y **una sola subida a Drive** (13 GB libres; en `VERTEX-respaldos/VERTEX_V2/` solo hay un `.sha256` de V094, sin su `.bak`).
- **Respaldos que ya corren:** `respaldo-sinerbyte.timer`, 3 a. m., resultado OK: `VERTEX_REAL` a diario; `VERTEX_DEMO` los domingos, 2 copias; suben cifradas a Drive. Cierre **mensual**, no cada 15 días (decidido el 17/12).

## (anterior) Siguiente conversación (22/12/2026, 22.ª) · Planta más rápida, revisar Energía por lote, commit y despliegue de V100
**Estado:** todo lo de la 21.ª desde «Energía y Red» está en local, con commit `d410c92` y sin push. V100 aplicada solo en `VERTEX_V2`. El servidor tiene `e223eb3` y V099.
Meta del usuario: 1 s aceptable, 1,5 s máximo con la red, sin caché en memoria y sin cambiar ningún número.

**Análisis del 22/12 (medido, sin contar red ni navegador; nada programado):**
| Carga | Servidor hoy | Local, código nuevo |
|---|---|---|
| Red, 1 mes / 2 meses | 1,4–1,5 / 2,3–2,8 s | 0,14–0,21 / 0,19–0,25 s |
| Planta completa, 1 mes / 2 meses | 1,2–1,5 / 2,1–2,3 s | 0,7 / 1,8–2,5 s |
- **Red:** ya está resuelta en el código local; en la web sigue lenta porque no se ha desplegado.
- **Planta:** pide 6 veces `/api/periodo/momento` (una por línea) y además Producción, a la vez. Los 6 momentos solos: 0,75–1,5 s un mes y 1,6–2,2 s dos meses en el servidor. Una línea sola: 0,3 / 0,6 s.
  Faltó medir `/api/equipos` (`findEquipos`) y `/api/admin/distribucion` (`leerDistribucion`), que Planta también pide.

**Puntos 1, 2 y 3 HECHOS en local (22/12, 22.ª), commit `d410c92`, sin push:**
- **Planta** (`periodo.repository.ts`, `SQL_CEROS`): días UTC completos desde `planta.ResumenDiarioEquipo`; bordes, días sin calcular, filas no exactas y colchón de atrasadas, de las lecturas. Sin migración nueva.
- **Energía** (`energia.repository.ts`): confirmada la lentitud en periodos cortos; la causa era recompilar la consulta en cada petición. Ahora `PLAN_FIJO` (`shared/resumenDiario.ts`) y `FORCESEEK`. En 2 días o 6 horas queda 0,04–0,1 s por encima del código anterior al resumen.
- **Comparación:** Planta 216 casos y 39.841 valores (6 meses, parciales, 20 rangos al azar, 6 líneas), Energía 26 casos y 45.011 valores: 0 diferencias. La base no tiene lecturas atrasadas: se probaron inventadas en tablas temporales, 30 casos, 0 diferencias.
- **Tiempos** (mediana, sin red): 6 momentos 1,1 → 0,16 s (nov) y 1,7 → 0,16 s (oct-nov); Planta completa 0,96 → 0,59 s y 1,95 → 0,95 s (máximo 1,6 s, una vez). Lo que más pesa ahora es Producción (0,36 / 0,64 s). No hizo falta una sola petición para las 6 líneas.
- **Pruebas:** tsc y vitest de backend y frontend corridos una vez el 22/12; 4 pruebas de fechas corregidas por el calendario nuevo. No correr las suites a la vez: se agota el tiempo.

**Puertos locales (22/12):** VERTEX pasó a 3200 (backend) y 5273 (página); lista de todos los proyectos en `Desktop\Proyectos\PUERTOS.md`. En commit aparte, sin push (`.claude/launch.json`, `start-vertex.ps1`, `CLAUDE.md`, `README.md`, `apps/frontend/README.md`, `docs/OPERACION.md`). El servidor no cambió.

**DESPLEGADO el 22/12 (push `e223eb3..6d19cba`):** V100, 2 funciones y 2 procedimientos en `VERTEX_DEMO`, resumen rellenado (165 días, 66 s), backend y frontend. 253 casos y 97.018 valores: 0 diferencias.
Dentro del servidor: Planta completa 1,34 → 0,72–0,78 s (1 mes) y 2,27 → 0,98–1,0 s (2 meses); Red 1,4 → 0,19 s; Energía 2,2 → 0,39 s (nov). La red suma 0,3–0,6 s. Primera lectura de julio en Red: 0,86 s (no se repitieron los 33 s).
**Respaldos del servidor (22/12, con «conforme»):** borrados V096 y V098; queda solo `VERTEX_DEMO-antes-V100-20261222.bak`, verificado.
**Web con sesión (23/12, 1–12 dic, tiempo en el servidor, sin red):** Energía 0,54 s (antes 1–2), Red 0,22 s (antes 0,72), Planta 1,2 s (manda Producción, 0,95–1,18 s; las 6 líneas 0,27–0,55 s), ficha de Equipos 0,93 s, Bandeja 0,62 s, tendencia de Mantenimiento 0,35–1,4 s. Un mes y dos meses, sin medir en la web.
**Falta:** subir a Drive el respaldo local `VERTEX_V2-V100-20261222.bak` (hecho y verificado; reemplazó al V099). El usuario notó Energía y Red lentas en la página LOCAL durante ese respaldo y con 1,3 GB de memoria libre en el PC; en el servidor no hubo carga.

**Tarea que queda:**
4. **Calendario:** falta el «está bien» del usuario (localhost:5273); tsc y vitest ya corridos.
5. HECHO el 22/12 (arriba): commit, push, respaldo y despliegue de V100 (pasos en la 21.ª, abajo), y medir con la red. Vigilar la primera lectura de julio en Red (33 s una vez en local, no repetida).
6. Después: Bandeja (hasta 1,9 s), ficha de Equipos (hasta 1,5 s) y Gráficas (sin medir).

## (anterior) Siguiente conversación (22/12/2026, 21.ª) · velocidad: resumen diario, revisión del usuario, commit y despliegue
**Hecho en local, con commit y sin push:** Producción y Mantenimiento leen los días UTC completos de `planta.ResumenDiarioEquipo` (V098: `seg_marcha_unica`,
`inversor_min_num`, `lecturas_tarde`) y el resto de las lecturas; V099 (piezas en `IX_LectNodo5_caja_instante`). Reglas en `apps/backend/src/shared/resumenDiario.ts`.
Meta del usuario: 1 s aceptable, 1,5 s máximo con la red, sin parches ni memoria en el proceso.
- Comprobado: 149 casos y 86.733 valores iguales a los de antes; resumen dañado a propósito, iguales; lecturas atrasadas simuladas, 22 de 23 iguales (en el otro, el cálculo
  anterior contaba dos veces el doble motor al cruzar de mes: 55 h).
- Servidor (dentro, sin red, con tablas temporales): Mantenimiento 0,2 s; indicadores 0,12; tendencia 0,35; Producción 1–12 dic 0,3–0,4; agosto 0,5; dos meses 0,75.
  Primera apertura tras reiniciar: hasta 1,2 s, con una medida de 2,5 s.

**Falta, en orden:**
1. Hecho: aprobado por el usuario el 22/12 y con commit.
2. Hecho el 22/12 con orden del usuario: push `1eddee9..e223eb3` y despliegue a `VERTEX_DEMO` (V098, V099, 3 procedimientos, resumen relleno, backend, sin `VX_PREPARAR_PRODUCCION`).
   145 respuestas (6 meses, periodos parciales y 113 fichas de lote), 44.167 valores: 0 diferencias. Dentro del servidor: Producción 0,23–0,71 s; Mantenimiento 0,21–0,36 s
   (con indicadores y tendencia a la vez, 0,34–0,88 s). Primera lectura de una conexión nueva: 1,5 s. La red suma 0,2–0,5 s (medida aparte: petición sin sesión).
   **Falta:** medir en la web con sesión iniciada; respaldos V096 y V098 ya borrados.
   **Energía y Red (22/12, en local, SIN commit ni despliegue):** V100 (10 columnas en `ResumenDiarioEquipo` y `ResumenDiarioCaja`), 2 funciones y 2 procedimientos, aplicada y rellenada en `VERTEX_V2`
   (96 s). Energía (3 consultas) y Red (3) leen de ahí los días completos. 37 casos, 57.177 valores: 0 diferencias; resumen contra lecturas, 0 diferencias en los 165 días. Local: Red 0,14–0,3 s
   (antes 1–5), Energía 0,5–1,3 s (antes 0,7–7). Red fija índices: sin ellos tardaba 16 s, por las cajas sin lecturas. Una primera lectura de julio en Red tardó 33 s y no se repitió: vigilar en el servidor.
   Despliegue, con orden: respaldo → V100 → `calcular_resumen_diario_{equipo,caja}` → `recalcular`/`controlar` → rellenar 01/07–12/12 → backend y frontend. Hace falta respaldo local nuevo (el vigente es V099).
   **Calendario (22/12, sin commit, sin pruebas hasta que el usuario lo vea):** `Fecha` (en `FechaHora.tsx`) en los 16 campos de fecha; el rango del árbol toma ese aspecto y suma «Mes completo».
   **Sigue:** revisión del usuario → tsc y vitest de frontend una vez → «aprobado» → Bandeja (hasta 1,9 s) y ficha de Equipos (hasta 1,5 s) por mirar; Gráficas sin medir.
3. Respaldo local V099 hecho el 22/12 (reemplazó al V097); falta su copia en Drive (cuota de Google). La copia V097 del servidor (`/root/subida_v097`) queda superada.
4. Lo pendiente de la 20.ª, abajo.

## (anterior) Siguiente conversación (22/12/2026, 20.ª) · Producción: revisión del usuario en el servidor
- **Hecho en la 19.ª:** ventanita del historial (`HistorialLote.tsx`, `prd-hist-ven`): clic, Enter o Espacio; acción, fecha y usuario; el primer Escape cierra la ventanita y el segundo el historial. Commit `186e224`, push y despliegue con orden del usuario (detalle en `docs/OPERACION.md`, 22/12/2026).
- **Pruebas:** tsc de los dos OK; backend 628 + `permisos-rutas` 35; frontend 511 + `cajaNodo` 12 (este y `permisos-rutas` se cayeron una vez con el código 3221226505 del proceso de vitest y pasaron al repetirlos solos).
- **Producción no carga en el PC de desarrollo:** `sqlLecturasPeriodo` pide 190 MB y SQL Server solo dispone de 168 MB (`RESOURCE_SEMAPHORE`), por la poca RAM libre. El usuario no quiso poner tope de memoria a la consulta y revisa en el servidor. Allá: julio 6,1 s, agosto a noviembre 4,2–5,0 s, diciembre 1,4 s.
- **Velocidad de Producción (20.ª):** una consulta (kWh y CEROS) era ~90 % del tiempo. Reescrita y con los meses terminados en memoria (`lecturasMemoria.ts`): misma respuesta en los 6 meses. Con eso Producción vuelve a cargar en el PC (1,2–3,4 s).
- **Diferencia entre bases:** `VERTEX_DEMO` conserva lotes de enero 2027 (p. ej. 1300–1302, cargados el 19/12); en `VERTEX_V2` se borraron en la 17.ª.
- **Pendiente:** 1) que el usuario revise Producción en `https://vertex.sinerbyte.com`; 2) tras su confirmación, borrar en el servidor `/var/opt/mssql/backup/VERTEX_DEMO-antes-V096-20261222.bak`; 3) un lote DETENIDO muestra el ícono «Finalizado» (`IcoEstado`), por decidir; 4) respaldo en Drive: ver la línea siguiente.
- **Respaldo en Drive:** pendiente. El 22/12 volvió a fallar por cuota de Google (`RATE_LIMIT_EXCEEDED`); el remoto usa el `client_id` compartido de rclone, y uno propio debería evitarlo (lo crea el usuario en Google Cloud). Copia V097 con huella OK en el servidor, `/root/subida_v097/`; reintentar con `rclone copy /root/subida_v097 vertex-drive:VERTEX-respaldos/VERTEX_V2`. Al comprobarla, borrar `/root/subida_v097` y `/root/subida_drive` (V094).

## (anterior) Siguiente conversación (22/12/2026, 19.ª) · Producción: ventanita del historial, revisión del usuario, suite, documentos y commit
- **Primero (diseño propuesto con imagen en la 18.ª; el usuario lo aprueba al enviar el prompt de inicio):** en el historial desplegado, cambiar la frase larga (`Frase`, fila `prd-hist-frase`) por una **ventanita flotante** pequeña. Cambio de unas 60 líneas en 3 archivos: lo hace Opus, sin agente.
  - Se abre con **clic** en la fila del historial (o Enter/Espacio) y queda fija hasta elegir otra fila, pulsar la misma, clic fuera o Escape. **Nunca** al pasar el cursor. Al abrir la hojita no sale ninguna ventanita abierta.
  - Solo tres datos: **acción** («Cierre del lote»), **fecha y hora en que se registró** y **usuario** con icono. Sin campos, valores ni motivo: lo cambiado ya está en verde. Única excepción: el umbral no tiene columna → «Cambio de umbral a 10 %».
  - Pegada a la fila elegida, a la izquierda, sin tapar esa fila; `position:fixed` calculado (como `CeldaTip`) para que el scroll no la recorte; se cierra o se recoloca al desplazar. Rechazado por el usuario: frase de una línea debajo y ventana grande.
- **Hecho en la 18.ª (sin commit; se suma a lo de la 17.ª, abajo; último commit `ed5a9b5`):**
  - Amarillo (`prd-pasa`, `pasoDeMes`) solo en Inicio real y Fin real de lotes que pasaron de mes; abierto que ya pasó: solo inicio.
  - Las 31 pruebas viejas, arregladas.
  - Carga del programa: selector `FechaHora` con la hora debajo (`dosLineas`), casillas compactas, columna Acción/Historial fija a la derecha; al verificar, el mes elegido pasa al del programa y el borrador lo devuelve; se corrigió que al guardar una fila todas perdían la hora (y desde las 19:00 corrían de día); la carpeta se apaga tras el chulito.
  - Franja: `produccion/CajaLote.tsx` (fecha · línea · lote) en lugar de los m² y el botón de fechas; filtra las dos tablas (el relevo y el cierre usan todas las filas). Botones Programa · Flujo · Calendario; se retiraron «Programa mes», Pegar, el registro y `VentanaFlotante`.
  - Historial por lote: `GET /api/produccion/lotes/:id/historial` (`historial.repository.ts`, `historial.service.ts`, solo lectura: Auditoría + HistorialPlanes, sin repetidos; sin auditoría de carga usa `creado_en`/`creado_por`). Pantalla `produccion/HistorialLote.tsx`: hojita después de Dif., filas completas debajo del lote, último cambio arriba y carga abajo, lo cambiado en verde, sin «Venció sin cierre».
- **Comprobado:** en los 95 lotes de VERTEX_V2 la carga del historial coincide con la base. Pruebas: pantallas de Producción 59/59, backend de Producción 84/84, tsc de los dos OK. **Falta** la suite completa del frontend (una vez, tras el «está bien»). El usuario no ha dado el visto bueno final a la pantalla; Opus no la ha visto.
- **Datos de prueba:** L2-2612-01, L3-2612-01, L4-2612-02 y L6-2612-01 se pusieron EN_PROCESO a mano: su historial no coincide con la fila.
- **Pendiente de decidir:** un lote DETENIDO muestra el ícono «Finalizado» (`IcoEstado`).
- **Sigue:** 1) ventanita; 2) revisión del usuario en localhost:5173 (backend local en el puerto 3100); 3) suite completa; 4) `CAMBIOS.md` de frontend, backend y database (17.ª y 18.ª); 5) commit; 6) push y despliegue a VERTEX_DEMO solo con orden (V096/V097, 3 procedimientos y respaldo nuevo, ver abajo).
- **Archivos a leer:** `apps/frontend/src/modules/pantallas/produccion/HistorialLote.tsx`; las reglas `prd-hist` de `produccion/prod.css`; las pruebas «Historial» de `produccion/prod.test.tsx`; `CeldaTip` en `PantallaProduccion.tsx`.

## (anterior) Siguiente conversación (22/12/2026, 18.ª) · Producción «Programación por mes»: arreglar 31 pruebas, revisión del usuario, commit
- **Hecho en la 17.ª (sin commit; último commit `ed5a9b5`; push y despliegue a VERTEX_DEMO sin orden):**
  - **Arriba «Programa producción <mes>»:** inmutable tras guardar. Columnas Línea, Producto, Formato, Inicio prog., Inicio real, Fin prog., Fin real, m² req., **m² 1.ª**, m² proy. (= req. × (1+umbral)), m² reales, **Dif. = (1.ª − req.)/req. en %** (rojo/verde; tooltip Volumen = reales − proy., Calidad = resto, «1.ª vs req.»). En el mes de origen, lote cerrado después o abierto: «→ ene 2027» / «→ en curso» y m²/Dif. vacíos.
  - **Abajo «Progreso producción»:** solo lotes no cerrados; acciones en línea (Programado: lápiz · iniciar; En curso: lápiz · cerrar; editando: guardar · cancelar). El lápiz edita inicio, umbral y (en curso) fin, m² 1.ª, 2.ª; con los tres llenos el cierre solo pregunta el siguiente. Celdas con error en rojo (`prd-mal`) sin borrar lo digitado. Selector propio `produccion/FechaHora.tsx` (24 h, calendario, Ahora / Inicio prog.).
  - **Clave (decisión del usuario):** carga del programa con 5 min de gracia (`GRACIA_MS`) para corregir filas; después cada fila pide clave (ruta nueva `POST /api/produccion/clave`). Guardar/lanzar programa: siempre clave en el cuadro «¿Estás seguro?». Abajo: cada guardado pide la clave una vez (sirve también para el cierre). Todo queda auditado.
  - **Guía de pasos** en los íconos del marco (`prd-sig` pulso, `prd-hecho`).
  - **Lotes heredados:** cada mes trae los lotes de meses anteriores abiertos o cerrados dentro del mes (`vista.repository.ts` `SQL_LOTES_HEREDADOS`, campos `mesOrigen`/`programaId` en `FilaPrograma`); sus fechas van en ámbar (sin etiqueta). Relevo: iniciar en línea ocupada junta las dos filas (`prd-relevo`) con «Cerrar y seguir» (cierre con `siguienteId`). Límites: mes sin programa propio no muestra heredados; lote de > 2 meses no aparece en los meses intermedios ya cerrados.
  - **Base (VERTEX_V2, aplicados):** `cambiar_estado_lote` (inicio/fin digitados `@instante`, regla 6 h, el siguiente encadenado toma inicio real = fin real), `recalcular_fin_tentativo` (en demo fin = inicio + duración), nuevo `corregir_inicio_real_lote` (en `orden_aplicacion.txt`). Enero 2027 borrado (0 programas ≥ 2027); 4 lotes de dic EN_PROCESO (L2/L3/L4/L6-2612) para probar heredados.
- **Pruebas:** backend tsc OK y `vista.spec.ts` 36/36. Frontend tsc -b OK; **vitest 31 fallas / 504** en `produccion/prod.test.tsx`, `produccion/flujoLote.test.tsx` y `motoresB.test.tsx` (pruebas viejas: sub-vista por defecto ahora «Programación por mes», menú Acciones, clave, columnas). Arreglarlas sin cambiar la pantalla.
- **Sigue:** 1) un Sonnet 07 arregla las 31 pruebas (correr vitest una vez al final); 2) el usuario revisa Producción en localhost:5173 (carga enero, heredados, relevo); 3) CAMBIOS.md de frontend, backend y database; 4) «aprobado» → commit; 5) despliegue a VERTEX_DEMO solo con orden: V096/V097 + los 3 procedimientos + respaldo nuevo de VERTEX_V2. `database/scripts/pruebas_dec121_enero.sql` choca con la regla de 6 h.

## (anterior) Siguiente conversación (21/12/2026, 17.ª) · revisión visual de Mantenimiento, pruebas una vez, commit y despliegue
- **Hecho en la 16.ª (sin commit, sin pruebas del frontend tras los cambios):**
  - Backend Mantenimiento: «Ritmo h/día» = horas del ciclo / días desde el inicio VERTEX (antes 7 días); `SQL_HORAS_MES` y
    `SQL_HORAS_TENDENCIA` con `OPTION (RECOMPILE, …)` en vez de `MAX_GRANT_PERCENT = 10` + caché de meses cerrados en
    `leerHorasMes` (Ciclo de ~10 s a 1–2 s; 0 diferencias en todos los CEROS, 4 rangos). Vigilar memoria en el servidor al desplegar.
    Pruebas backend del dominio 98/98, tsc 0 (`horasMesCache.spec.ts` nuevo).
  - Frontend Mantenimiento (`mantSvg.ts`, `mant.css`, `datosMant.ts`, `mant.service.ts`, `PantallaMantenimiento.tsx`, `PantallasPage.tsx`,
    `claro.css`, `franja.css`, `mant.test.tsx`): sin «Recorrido de la orden»; Fiabilidad sin selector de falla ni Trimestre (Mes = meses del
    rango; Ciclo); franja con `CajaEquipo` (fechas › línea › CERO); las tres subpestañas con el mismo alto de contenedores (`.vxMant.alto`,
    `scrollbar-gutter`); en SAP vs VERTEX el contenedor derecho: 2/3 dona + leyenda + tres casillas, 1/3 «Tendencia por mes» (con eje Y,
    línea separadora arriba); títulos de ambos marcos sobre el borde; Fiabilidad debajo con desplazamiento.
  - Calendario (`CalendarioArbol.tsx`, `CajaEquipo.tsx`, `CajaNodo.tsx`, `BotonFechas.tsx`, `pantallas.module.css`, `dash.module.css`,
    `pantallas.test.tsx`): con el primer día marcado, línea/CERO en marca de agua, «01/07 → …», Esc/clic fuera cancela; nombre del mes legible.
- Pendiente (en orden):
  1. El usuario revisa en `localhost:5173` (Ctrl + F5) la separación tendencia/dona recién hecha; «está bien» → `tsc -b` + `vitest run`
     del frontend una vez y ajustar (riesgo: aserciones de `mant.test.tsx` editadas sin correr, p. ej. horasCalendario en `<title>` del mapa).
  2. Actualizar `apps/frontend/CAMBIOS.md` y `apps/backend/CAMBIOS.md` con la 16.ª.
  3. Commit con «aprobado» (F07), incluye lo de la 15.ª/16.ª.
  4. Despliegue con orden expresa: V096 y V097 en `VERTEX_DEMO`; respaldo nuevo de VERTEX_V2 (vigente V095).
  5. Defectos señalados en el punto 4 de abajo (Bandeja), sin tocar.

## (anterior) Siguiente conversación (20/12/2026, 16.ª) · commit, corrida final y despliegue de Bandeja y periodo largo

Hecho en la 15.ª (todo visto por el usuario, «está bien»; **sin commit**):
- **Bandeja:** sin formulario «BORRADOR» de frecuencia ni «Sospecha de defecto» (V097 la desactiva, fila conservada); causas Viscosidad/Gramaje/Otro con `ambito='FRECUENCIA'` (V096). Clic en «por revisar» abre ventana flotante (alarma · CERO · línea · caja · fecha + selector + guardar); al guardar pasa al historial «… · por <causa> · cerró: <usuario>, <fecha>». Título = alarma específica (p. ej. «Sobretemperatura externa (oH2)»). Botón ampliar historial. Backend Bandeja: tope 366 días.
- **Periodo largo (> 62 días, máx. 365):** solo Dashboard, Bandeja y Mantenimiento, compartido entre ellas; Planta, Equipos, Producción, Energía, Red y Gráficas en gris. ≤ 62 días: común a todas. Sin línea: primera línea activa y su primer CERO (regla nueva en `PantallasPage.tsx`). Calendario de las demás pestañas con tope 62. Producción/Energía/Red siguen en 62 (subir a 366 se descartó: jul–nov tarda 6–7 s; anotado en PENDIENTES_MEJORA).
- **Selección única:** línea, fecha y CERO elegidos en cualquier pestaña valen en todas (`seleccion.tsx`: `loc` siempre null).
- Archivos: backend `bandeja.*` (service, repository, types, spec); frontend `bandeja/*`, `PantallaBandeja.tsx`, `contracts/bandeja.ts`, `seleccion.tsx`, `PantallasPage.tsx`, `CalendarioArbol.tsx`, `BotonFechas.tsx`, `CajaEquipo.tsx`, `CajaNodo.tsx`, `DashCabecera.tsx`, `PantallaMantenimiento.tsx`, `pantallas.module.css` y pruebas (`pantallas`, `pestanas`, `cajaNodo`, `dash`, `energia`, `mant`, `bandeja`); database V096, V097 (aplicadas en VERTEX_V2).
- Pruebas: tsc 0/0; backend 644/644; frontend 504/504 antes del periodo largo; después, carpeta pantallas 408 en verde (falta la corrida completa del frontend una vez).

Pendiente (en orden):
1. ~~Corrida completa `tsc -b` + `vitest run` del frontend una sola vez.~~ Hecho 16.ª: tsc 0 errores; vitest 37/37 archivos, 508/508.
2. Commit con «aprobado» (código F07).
3. Despliegue con orden expresa: aplicar V096 y V097 en `VERTEX_DEMO`; respaldo nuevo de VERTEX_V2 (el vigente es de V095).
4. Posibles defectos señalados (sin tocar): sin alarmas pendientes la Bandeja oculta el historial de cerradas; «Ver equipo →/Ver caja →» ya no se dibujan; formulario «Descartar» con motivo quedó sin uso.

## Siguiente conversación (20/12/2026, 15.ª) · revisar selectores, línea común, calendarios y Bandeja
- **Hecho en la 14.ª (además de lo de abajo):** commit `87b22d1`, push `ed3add4..87b22d1`, `VERTEX_DEMO` del servidor reemplazada con `VERTEX_V2-V095-20261220.bak`
  (mismo nombre; `VERTEX_REAL` sin tocar) y código desplegado; usuario conforme; respaldo previo del servidor borrado.
- **Cambios SIN COMMIT y SIN PRUEBAS (el usuario los está mirando en localhost:5173; front en 5173 con backend v2 en 3100):**
  - Árbol (`ArbolPlanta.tsx`): sin «Ahora elige una línea» ni animación (`guiado`, keyframes, transición de `.tw`); marca y abre `seleccion.linea`/`banco`.
  - Calendario (`CalendarioArbol.tsx` + `pantallas.module.css`): ‹ › sin elegir día = mes completo al cerrar (clic fuera, Esc o clic en el nombre del mes); un día = ese día;
    dos = rango; sin «Mes completo»; pie con lo que queda elegido.
  - Línea única: en `seleccion.tsx` `irA = irAArbol` (la línea elegida en cualquier pestaña cambia árbol y todas las pestañas).
  - Selectores sobre el texto existente (`SelectorTexto.tsx`, reglas en `desplegable.css`): `CajaEquipo` (Dashboard, Equipos, Bandeja) fecha+línea+equipo;
    Planta (`FraseLote`) línea con «Todas las líneas» y lote; fecha solo texto («01/12 a 11/12», `.plApret`). Producción y Energía: clic en línea dibujada → `irA`.
    Mantenimiento y Red sin cambios.
  - Bandeja (`PantallaBandeja.tsx`, `bandeja/bandejaSvg.ts`, `datosBandeja.ts`): figura y gráfica como antes; debajo «De la señal al costo · historial» (filas de
    cerradas, ~3 visibles, scroll); debajo la línea: frase (fecha de cierre si cerrada, `fechaFrase` «3 dic 10:42») · causa sugerida (lista, manita, «Descartar» = -1 →
    DESCARTAR con nota fija «Descartada desde la Bandeja») · disquete (gris hasta elegir) · hojita «Crear revisión». Cerradas fuera de la lista; sin subpestaña Historial;
    sin encabezado del caso; sin «Nota (opcional)».
- **Tarea:** el usuario revisa en local y corrige; con su «está bien», correr una vez tsc -b y vitest frontend (habrá pruebas a ajustar: «Ahora elige una línea» en
  `pantallas.test.tsx`, Bandeja, calendario); «aprobado» = commit; despliegue solo con orden expresa (como el de la 14.ª, solo código).
- Leer: esta sección y solo los archivos que se corrijan.

## Siguiente conversación (20/12/2026, 14.ª) · segunda tanda de la etapa 2 («punto»)
- **Hecho en la 14.ª (sin commit):** Bandeja manda `punto` (= `posicion_en_caja`) en cada ítem; `bandejaSvg.ts` usa `it.punto` (sin él, 1). «Toma» → «punto» en textos,
  mensajes, pruebas y comentarios de frontend (46 archivos) y backend (17 + bandeja); identificadores, campos JSON, rutas, códigos (`TOMA_CON_*`, `ASIGNAR_TOMA`) y SQL
  sin cambio. Hilo del equipo: «Tablero 220 V». Helpers: `pantallas/comun/tiempo.ts` (`diaCol`, `mesCol`, `diaColIso`) en Energía, Mantenimiento y Producción;
  cubetas, «ahora» y estado del motor no tenían copias idénticas (variantes distintas, no se unieron). Arreglado mock `exigirClave` en `permisos-rutas.spec.ts`.
  tsc limpio; vitest frontend 504/504, backend 644/644. Pendiente: revisar si algún `sp_vx_*` arma mensajes con «toma».
- **Hecho en la 13.ª (commits locales, sin push):**
  - `7567b73` opción B en Equipos: `GET /api/arbol?modo=periodo|cierre` (por defecto `cierre`; con `periodo`, `cajas_historial` por línea › caja › punto con `desde/hasta`,
    `red.conexiones_en_rango`). Frontend: `MODO_PUNTOS` en `pantallas/arbol.constantes.ts` (`'cierre'` = volver a la opción A). En el dibujo de la caja (`plantaSvg.ts`)
    un «?» ámbar que titila junto al ventilador del punto con más de un CERO en el periodo; al pasar el ratón, recuadro delante de todo con «CERO-064 · 1 nov → 4 nov».
    Fechas en días UTC (fin a las 00:00 = día anterior). Reglas CSS en `planta/planta.css` y `equipos/equipos.css` (Equipos usa su propia hoja). Comprobado: L6-C05 nov
    (064 1–4, 065 4–30, 030 todo el mes), 064 octubre en L6-C05, 026 julio en L5-C02 hasta el 23. Usuario: «se ve bien».
  - `23ea859` lo pendiente de la 9.ª (árbol por áreas, fecha común, tope hoy + 2 meses, buscador de CERO sin cambio de fecha, caja del caso en Bandeja, índice
    `IX_LectInv5_inversor` en 3 procedimientos, dec. 122–123). Limpio lo sin uso de `ArbolPlanta.tsx`; pruebas pantallas/dash/energia ajustadas (Sonnet). tsc -b limpio,
    vitest frontend 501/501, backend 612/612. Periodo futuro (enero 2027) sin error en árbol, Planta, Mantenimiento, Bandeja, Red, Energía y Producción.
- **Tarea:** segunda tanda de la etapa 2: Bandeja manda `punto` como campo (rehacer `bandejaSvg.ts`); «toma» → «punto» en textos, mensajes y pruebas (dec. 123);
  helpers comunes (cubetas, «ahora», estado del motor). Leer: esta sección, dec. 122–123 de `DECISIONES_CERRADAS.md` y `apps/frontend/src/modules/pantallas/bandeja/bandejaSvg.ts`.
- **Pendientes menores:** botón de fechas con diciembre completo dice «01/12 a 31/12» y no «diciembre 2026» (`mesDePeriodo`/`rangoMes` en `energia/datosEnergia.ts` solo
  reconoce el mes en curso si termina hoy); prueba intermitente «la marca de cada toma… abre un globo» (`consola/planta.test.tsx`, ~5 s); ficha sin movimiento no cae a
  «Disponibles»; `SQL_LUGAR_HIST`/`SQL_TOMA_HIST` leen movimientos directo (historial).
- **Desplegado 20/12 (14.ª):** push hasta `87b22d1` y `VERTEX_DEMO` reemplazada con `VERTEX_V2-V095-20261220.bak` (ver OPERACION.md). Respaldo local vigente: ese `.bak`; falta subirlo a Drive; el respaldo previo del servidor ya se borró (usuario conforme).

## (anterior) Siguiente conversación (20/12/2026, 12.ª) · etapa 2 de la conexión única (backend)
- **Tarea:** etapa 2 del plan (ver «(anterior) 10.ª», punto 2): un Sonnet 08 por dominio, sin archivos compartidos (series, equipos, árbol, periodo, ficha),
  todos a `red.conexiones_en_rango` y un solo `LUGAR_EN`; helpers comunes; «punto» en textos/pruebas; Bandeja manda `punto` como campo (rehacer `bandejaSvg.ts`).
  Primero las cuatro líneas y el «sí». Comprobar al cerrar: Equipos, octubre, Línea 6, CERO-064 (debe aparecer en L6-C05 con el 030), 026 julio y 030 octubre.
- **Hecho en la 11.ª (sin commit):**
  - **V095 aplicada en `VERTEX_V2`** (escrita por Sonnet 09, revisada por Opus): índice `IX_v2_Mov_equipo_desde` en `planta.MovimientosEquipo`
    (la tabla es de `planta`, no de `red`; 297 filas); `red.conexiones_en_rango(@desde,@hasta,@equipo_num)` (una fila por movimiento recortada al rango;
    instante con @desde = @hasta; respaldo por última lectura con `origen='RESPALDO'`, **sin probar con datos**: en octubre no se activó);
    `red.energia_cero_por_instante` (igual a `energia_equipos_sistema`, 0 diferencias en octubre L6); `graficas.obtener_serie_variable/tendencia` ven el CERO por
    dónde estuvo en el periodo (antes: hoy). Falta en `VERTEX_DEMO` (servidor), junto con V087–V094.
  - **Tiempos** (temperatura, admin / técnico operativo; guion `medir.sql` en el scratchpad, no versionado): tendencia 064 oct 710→722 ms admin, técnico vacía→632 ms;
    026 jul 657→452, técnico vacía→470; 030 oct 733→578, técnico 810→599. Serie 064 206→97, 026 148→77, 030 544→102 (técnico 200→110). Antes el técnico no veía 064 ni 026.
  - **Guion renombrado:** `database/scripts/aplicar_funciones_vistas_y_procedimientos.ps1` (antes `aplicar_procedimientos.ps1`). Sin `-Aplicar` solo compara cada R__ con
    `OBJECT_DEFINITION` (desde el CREATE del objeto, sin espacios; SQL Server guarda «CREATE OR ALTER» como «CREATE») y lista NUEVO/DISTINTO; con `-Aplicar` aplica solo esos.
    Corrido: aplicó `graficas.guardar_grafica_mensual` (la base tenía una versión a mano, nunca en git, que filtraba por planta y no devolvía `sistema_id`) y
    `produccion.cambiar_estado_lote` (solo un carácter de comentario). `VERTEX_V2`: 202/202 iguales. Usarlo siempre en modo comparar antes de aplicar (también en el servidor).
  - Referencias al nombre nuevo en V089, V091–V095 y `R__produccion.cambiar_estado_lote` (cabecera). Historial (`ESTADO_HISTORICO`, `CAMBIOS`) sin tocar.
- Siguen sin cambio: lo «Hecho en la 10.ª, además» de la sección de abajo (árbol, desplegable de equipo sin «está bien», memoria SQL) y nada en GitHub ni en la web.

## (anterior) Siguiente conversación (20/12/2026, 11.ª) · etapa 1 de la conexión única (hecha en la 11.ª; ver arriba)
- **Tarea:** la misma etapa 1 de la sección de abajo, **sin `llegada`**: encargar a un Sonnet 09 la migración V095 con `red.conexiones_en_rango`,
  el índice de `MovimientosEquipo`, la TVF `red.energia_cero_por_instante` y el ajuste de `graficas.obtener_serie_variable/tendencia`; revisar, medir y pedir «sí».
  Después, etapa 2 (backend a la función única).
- **Caso que lo prueba (usuario, 20/12):** Equipos, octubre 1–31, Línea 6, CERO-064: el dibujo muestra L6-C05 con CERO-045 y CERO-030 y no aparece el 064
  (es el problema (a)/(b)/(c) de abajo: cada consulta ubica el CERO por un método distinto). El parche de Bandeja (`bandejaSvg.ts`) sigue; la mejora de las
  búsquedas **no se ha ejecutado**. Comprobar al cerrar la etapa 2: 026 julio, 064 octubre y un CERO que no rotó.
- **Hecho en la 10.ª, además (sin commit, sin pruebas: visual):**
  - Árbol (`ArbolPlanta.tsx`): con un CERO elegido en la pestaña, abre y resalta la línea o el banco donde estaba en el periodo y recoge la otra rama (visto: «está muy bien»).
  - Desplegable de equipo (`CajaEquipo.tsx` + `.pbuscaUna` en `dash.module.css`): casilla «Buscar equipo» con lupa siempre bajo CEROS | Tramos;
    CERO → va a la línea/banco donde estaba en el periodo; tramo → en la línea elegida. **La fecha ya no cambia** al buscar (antes saltaba al último mes trabajado). Falta el «está bien».
  - Lentitud local de Planta (15–20 s): no es código; SQL Server espera memoria (`RESOURCE_SEMAPHORE`, hasta 30 s; Windows lo deja en ~560 MB). Arreglo del usuario:
    «Bloquear páginas en memoria» para `NT Service\MSSQLSERVER` (ver database/CLAUDE.md). El servidor no lo sufre (0 esperas), pero no tiene `max server memory`:
    fijarlo (~2,5 GB) en el próximo despliegue.
- **Nada de esto está en GitHub ni en la web:** web = versión del 17/12. Local: 14 commits sin push + ~19 archivos sin commit. Commit con «aprobado», push con orden expresa,
  despliegue (V087–V094 + R__ + código) en conversación aparte.

## (anterior) Siguiente conversación (20/12/2026, 10.ª) · conexión única por movimientos, «punto» y funciones comunes
- Hecho en la 9.ª (sin commit, sin pruebas: visual; falta el «está bien» del usuario, que ya lo vio corregido):
  - Bandeja: el dibujo del caso usaba las tomas de HOY (`D.CAJA`); con CEROS que rotaron (064, 065, 044, 060, 069, 002, 015, 026, 055; 1593 casos jul–dic) solo salía la caja y la gráfica crecía. Parche: `bandejaSvg.ts` arma la caja del caso con el CERO en el punto del texto «toma N» del detalle; `plantaSvg.ts` `escena` acepta `cajaObj`. **Rehacer** cuando el backend mande el número de punto como dato (etapa 2).
  - Raro, sin revisar: casos de nov–dic del CERO-064 siguen en L6-C05 aunque el 065 ya ocupa ese punto.
  - Gráfica del Dashboard (CERO-026, julio, temperatura): «El CERO-026 no está conectado a un inversor» porque `series.repository.ts` `tomasDelCero` usa solo la conexión de hoy (`mv.hasta IS NULL`). Sin corregir: va en la etapa 2.
- Decisiones nuevas 122 (fuente única de conexión = movimientos) y 123 («punto», no «toma»).
- Auditoría (dos Sonnet, solo lectura). Tres métodos para «dónde estaba conectado un CERO»:
  - (a) última lectura de inversor: `red.conexion_en_instante` / `_de_equipo` (bandeja, mantenimiento, ficha, energía, periodo); sin versión por rango; pierde el 2.º punto del doble.
  - (b) movimientos con solape: `LUGAR_EN` de `arbol.repository.ts:67-84`, copiado en `periodo.repository.ts:190-209`.
  - (c) solo hoy (`hasta IS NULL`): `series.repository.ts:76-90`, `equipos.service.ts:68`, `graficas.obtener_serie_variable.sql:49`, `graficas.obtener_tendencia_variable.sql:42`, tramos de `arbol.repository.ts:44-48`, `SQL_LUGAR_HOY/VIGENTE` de periodo/ficha.
  - Existe `red.tomas_de_equipo_en_instante` (escrita, sin aplicar; base para la función por rango). `MovimientosEquipo` solo tiene índices filtrados a filas abiertas (V051:691,698).
  - Duplicados: kWh/seg_marcha por instante ~9 copias (energia.energia_equipos_sistema, produccion.lote_equipo_5min, energia.repository.ts:48, vista.repository.ts:181 y 227, calcular_corrida_por_cero:30, calcular_corrida_en_vivo:45, listar_lotes:75, ficha.repository.ts:236, periodo.repository.ts:91). Llegada `DATEADD(atraso_min, instante)` no sargable en ficha:242/270/284, periodo:95, mantenimiento:138/284/324/350/411. Cubetas con dos épocas (series:100/127, ficha:293). Recorte a «ahora» suelto (vista:65/119/166/214). Estado del motor repartido (ficha SQL_ULTIMAS, periodo SQL_CEROS).
  - «toma» visible: bandeja.service.ts:109/148/409, admin-planta.controller.ts:170/172/239 (+ rutas `/tomas`), tablas.catalogo.ts:18, tablas.formularios.ts:269, cambios-estado.service.ts:5/14/72, frontend consola/caja/Arbol.tsx:69 y CajaPage.tsx:75-112. Pruebas que lo fijan: bandeja.spec.ts:86-91/248-251, admin-planta.spec, series.spec.ts:69.
- **Tarea (plan aprobado por el usuario 20/12; cada etapa: encargo, revisión de Opus y «sí» antes de aplicar):**
  1. Base, migración nueva (09 Base de datos, Sonnet): `red.conexiones_en_rango(@desde,@hasta,@equipo_num NULL)` por movimientos con solape (una fila por tramo e inversor, recortada al rango; para un instante desde = hasta; sin movimiento → última lectura del rango); índice `MovimientosEquipo (equipo_num, desde) INCLUDE (hasta, inversor_num, motor_id, ubicacion_id)`; TVF `red.energia_cero_por_instante`; columna `llegada` persistida + índice en `LecturasInversor5Min` (tabla grande: medir y avisar duración). Ajustar `graficas.obtener_serie_variable/tendencia`. Medir tiempos antes/después con los mismos casos.
  2. Backend (08, un Sonnet por dominio, sin archivos compartidos): series (arreglo del 026), equipos, árbol, periodo y ficha a la función única y un solo `LUGAR_EN`; helpers comunes (cubetas, «ahora», estado del motor); ficha sin ROW_NUMBER; «punto» en textos y pruebas, y Bandeja manda `punto` como campo (rehacer el parche de `bandejaSvg.ts`). Comprobar con 026 julio, 064 octubre y un CERO que no rotó.
  3. Aparte: procedimientos de producción (`calcular_corrida_*`, `lote_equipo_5min`, `listar_lotes`) a la TVF de kWh, uno a uno y medidos.
- Siguen pendientes de la 9.ª (sección de abajo): limpieza de `ArbolPlanta.tsx`, tsc + vitest de pantallas, periodos futuros por pestaña y commit con «aprobado».
- **Hecho en la 10.ª (20/12, autorización temporal del usuario para «sí»/«aprobado» mientras estaba fuera):**
  - Una sola base: `VERTEX_PRUEBA` (modelo viejo, 124 tablas) **borrada**; `.env` del backend → `DB_NAME=VERTEX_V2`; `.env` del túnel → `VERTEX_DEMO`.
    Borrados 7 `.bak` viejos locales (≈ 5,5 GB). Respaldo único: `C:\Users\Public\vertex\VERTEX_V2-V094-20261220.bak` (648 MB, VERIFYONLY ok,
    sha256 `bd1b380f…78ed0`). **Subida a Drive pendiente:** 3 intentos fallaron por cuota de la API de Google (`rateLimitExceeded`,
    `defaultPerMinutePerProject`); copia lista en el servidor `/root/subida_drive/` (huella OK) para reintentar con
    `rclone copy /root/subida_drive vertex-drive:VERTEX-respaldos/VERTEX_V2`; al subir y comprobar, borrar `VERTEX-respaldos/VERTEX_DEMO/` (17/12) y `/root/subida_drive`.
    Papelera de Drive vaciada (74 archivos, 4,7 GB). Servidor: borrado `/root/VERTEX_PRUEBA-local-20261210.bak.gz`.
    `usuarios_prueba.txt` se borró por error y se regeneró (claves nuevas).
  - Índices de `red.LecturasInversor5Min` revisados por el 09 en `VERTEX_V2` (la 1.ª revisión fue sobre VERTEX_PRUEBA, descartada): los 3 se mantienen
    (todos usados, planes con seek). **V094 aplicada en `VERTEX_V2` (102 s):** `IX_LectInv5_toma` → `IX_LectInv5_inversor`; rebuild FILLFACTOR 90
    (fragmentación PK 53 % → 0,2 %); reaplicados `R__bandeja.reatribuir_lecturas_huerfanas`, `R__bandeja.detectar_cambios_estado`, `R__red.detectar_interrupciones` (hint).
    **Pendiente en el servidor** (al desplegar, junto con V087–V093): V094 + esos 3 R__ seguidos.
  - Columna `llegada`: **descartada** (único consumidor, mantenimiento.repository:350, ya usa seek en IX_equipo). Etapa 1 queda sin ella.
  - «toma» en la base vigente: 52 módulos, columnas `red.Inversores.tiene_toma` y `bandeja.AlarmaLecturasSinIdentificar.toma_en_caja` → etapa 2.

## Siguiente conversación (19/12/2026, 7.ª) · después de Producción
- Producción quedó cerrada hasta la regulación final (usuario, 19/12). Commit `0fa8b16` (3.ª a 6.ª conversación), **sin push ni despliegue**.
- Pendiente con orden expresa: push y despliegue al servidor (antes, revisar en localhost:5173 lo que afecta a Cloudflare: `apps/frontend`; la base del servidor necesita V093 y los procedimientos de dec. 121, con «sí»).
- 19/12 (7.ª): retirada la vista «Cerrar lotes del mes» del menú «Programa mes» (frontend; sin commit). Cierre único: ■ de «Progreso del mes». Se perdió la corrección de cierres antiguos (lápiz); la ruta `/lotes/:id/cierre` sigue. Pruebas de pantallas 404/404.
- `moverDia` (sin uso desde `0fa8b16`) borrada: `tsc -b` pasa de nuevo.
- 19/12 (7.ª): experimento «barra de pestañas → árbol de navegación» (perfil junto al logo, sin franja, acordeón) descartado por el usuario; se volvió a `f1d0a36`.
- 19/12 (7.ª, sin commit): Bandeja con columnas intercambiadas, sin Pareto y filtros en la franja (apagados en Historial). Pruebas de pantallas al día.
- Tarea: preguntar al usuario qué sigue (otra pestaña del plan S4/S5 o el despliegue); primero cuatro líneas y esperar «sí».

## Siguiente conversación (19/12/2026, 6.ª, anterior) · PROGRAMA DEL MES: lote cerrado bloqueado y columnas m² proyectados / m² reales

**Hecho en la 5.ª (sin commit):**
- `R__produccion.cambiar_estado_lote.sql` (aplicado en VERTEX_V2):
  - El lote que arranca al cerrar toma `inicio_vigente` = instante del cierre, sin hueco. Antes, al adelantar un lote con OTRO+APLAZAR, se quedaba con el inicio del lote saltado.
  - Cerrar sin piezas ya no falla: el lote queda TERMINADO con `fin_real` NULL, y la corrida también, por `CK_v2_ProduccionLotes_real` y `CK_v2_CorridasLote_fin`.
  - `@fin_lote` se calcula aunque no haya `inicio_real`.
  - Verificado con ROLLBACK en L1 y L5, con y sin piezas, en modos PROGRAMADO y OTRO: OK. Guiones `t.sql`, `t3.sql` y `t4.sql` en el scratchpad.
- Prueba del usuario deshecha: lotes 1279–1282 (L1, enero) en PROGRAMADO, sin inicio ni cierre real y sin corridas.
- Pantalla, tabla «Progreso del mes» (`PantallaProduccion.tsx`, `produccion/prod.css`):
  - Columna Estado entre Umbral y Acción: Programado, En curso, Finalizado, Detenido o Cancelado.
  - «Desde» = inicio real, vigente o programado, con fecha y hora. «Fin» = fin real si lo hay; si no, el tentativo o el vigente.
  - ▶ en verde y ■ en rojo cuando se pueden usar; en gris punteado cuando no.
- Backend: `finReal` en las filas del programa (`vista.service.ts`, `vista.types.ts` y `contracts/produccion.ts`).
- Pruebas: tsc limpio en los dos; frontend 402/402; backend produccion 72/72.
- El usuario aprobó la imagen de la tabla. El commit queda pendiente de su revisión de la pantalla.

**Hecho en la 6.ª (sin commit; imagen aprobada):**
- Base: sin cambios; `modificar_programa` ya rechaza lotes TERMINADO, CANCELADO o con cierre.
- Backend (08): `m2Primera`, `m2Segunda` y `m2Rotura` en `FilaLote` y `FilaPrograma`, del cierre vigente (`CierresLote.m2_digitado_*`; null sin cierre). tsc limpio; produccion 73/73.
- Frontend (07): lote Finalizado/Cancelado sin lápiz y con m² y umbral fijos; columnas «m² proy.» = m² a producir × (1 + umbral/100), «m² reales» = 1ª + 2ª + rotura, «Dif.» = reales − proy. (+, 0, −; «—» sin cierre); encabezados con title. Tooltips flotantes (`CeldaTip`, position fixed) en filas: Producción/Umbral/Total y 1ª/2ª/Rotura/Total. tsc limpio; 505/505.
- Correcciones del usuario (agente 07, «Progreso del mes»): producto de dos palabras en dos renglones; fechas en 4 columnas «Ini. pro.» (desde), «Ini. real», «Fin pro.» (hasta), «Fin real», fecha arriba y hora abajo; encabezados cortos en un renglón con title («m² req.», «Umbral», «m² proy.», «m² reales», «Dif.»); Estado solo con ícono: ▶ verde En curso, ✓ Finalizado (también DETENIDO/CANCELADO), vacío si PROGRAMADO; Acción = botón ⋯ con menú flotante (Modificar, Guardar, Iniciar, Cerrar; lo no disponible en gris con not-allowed; Modificar no disponible en lote cerrado; el lápiz suelto ya no existe). tsc limpio; 506/506.
- Ajuste (Opus): fechas completas dd/mm/aaaa + hora; encabezados «Inicio prog.», «Inicio real», «Fin prog.», «Fin real»; reloj gris «Programado» para lotes sin arrancar; cajas de m² req. 60 px y umbral 36 px. tsc limpio; 506/506.
- Ventana de ■, paso 1 (agentes 08 y 07): una sola lista con «Lotes programados de L<n>» (del mes y del mes siguiente, `siguientesMes`, filtrado por `inicio_prog`; corregido por Opus, el agente filtraba por inicio vigente y dejaba fuera L2/L3-2701-01 y -02) y «Producto nuevo» (catálogo); sin «Otro» ni lápiz; formato filtrado por `catalogo.productos[].formatos` (PreciosProducto ∪ Lotes; solo 4 de 8 productos tienen formatos: los demás muestran todos) y autoseleccionado si hay uno; nota automática «Agregado al cerrar <código>». El SP acepta un siguiente de otro programa (misma línea). Backend 74/74; frontend tsc limpio, 508/508.
- Prueba (19/12): inicio de L5-2701-04 deshecho (corrida 16191 borrada, L5-2701-01…04 con fechas programadas). L1-2701-01 (Servino Blanco) sigue EN_PROCESO, sin inicio real (espera paquete del ESP32). Para probar cierre con cronología: cerrar L2-2612-01 o L3-2612-01 en diciembre y elegir el lote de enero.
- Corregido (Opus): `prod.service.ts` del frontend descartaba `catalogo` y `siguientesMes` (lista vacía en ■). m² reales: el cierre (■) guarda 1ª/2ª/rotura en `CorridasLote`, no en `CierresLote` (solo correcciones del administrador); la fila los toma de `CierresLote` si hay corrección y si no de las corridas (`leerM2Corridas`). Estado Finalizado = ■ gris (el ✓ se confundía con el reloj). Backend 74/74; frontend 508/508.
- Prueba de cierre del usuario (L2-2612-01 → eligió L2-2701-02, la -01 quedó aplazada; la cascada sí se movió en la base) deshecha: L2-2612-01 EN_PROCESO, corrida 16193 borrada, L2-2701-01…04 PROGRAMADO en orden y cadena recalculada.
- Decidido (usuario, 19/12): inicio real = primer paquete del ESP32 (se deja así; se pule con datos reales). «Inicio prog.» y «Fin prog.» se quedan (programa cargado frente a lo real). Producción queda así hasta la regulación final.
- Pendiente: revisión del usuario en localhost:5173 (reiniciar backend) → «aprobado» → commit de la 3.ª a la 6.ª.

**Tarea de la 6.ª (pedido del usuario; primero cuatro líneas e imagen, luego «sí»):**
1. Lote TERMINADO o CANCELADO: sin lápiz ni edición de m² y umbral en la pantalla. Revisar que `modificar_programa` lo rechace en la base y, si no, agregar la guarda.
2. Dos columnas nuevas después de Umbral en «Progreso del mes»:
   - **m² proyectados** = m² a producir × (1 + umbral/100). Tooltip: «64.600 a producir + 6.460 de umbral».
   - **m² reales** = primera + segunda del cierre. Tooltip: «X de primera · Y de segunda». «—» si no hay cierre.
   - El backend añade a cada fila los m² de primera y de segunda (leer `CierresLote` y `CorridasLote`) y `m2Esperados`, que ya existe.
3. Reparto: agente 08 en el backend y agente 07 en el frontend (Sonnet, en paralelo); Opus revisa el diff.
4. Después: revisión del usuario en localhost:5173 → «aprobado» → commit de la 3.ª a la 6.ª conversación. Despliegue y push solo con orden.

## Siguiente conversación (19/12/2026, 5.ª, anterior) · PROGRAMA DEL MES: revisión del usuario, commit y despliegue
**Hecho el 19/12 (4.ª, sin commit; pendiente «aprobado» junto con lo de la 3.ª):** dec. 121 completa.
- Pantalla (agente 07): «Programación del mes de <mes>» solo lectura; «Progreso del mes de <mes>» con m² y umbral editables y ▶/■. Ventana de ■
  por pasos: (1) con piezas en la línea, aviso «La línea está en producción en este momento» + «¿A qué producto corresponde lo que corre ahora?»;
  sin piezas, «¿Con qué producto sigue la línea?»; desplegable con los lotes programados de la línea + «Otro» (lote manual: producto, formato, m²,
  umbral, nota de validación; toma el siguiente lugar y corre los demás); (2) m² de primera y de segunda (rotura calculada); (3) clave.
  ■ = cerrar siempre (también sin piezas); no hay cancelación aparte; el lote saltado se aplaza solo.
- Backend (agente 08): clave solo en INICIAR y FINALIZAR; nota automática; tarea horaria `recalcular_fin_tentativo`; vista con campos nuevos,
  lotes FUERA_PROGRAMA y `catalogo`. tsc limpio, 72/72; front 55/55.
- Base (agente 09 + revisión Opus): V093 y 4 procedimientos aplicados en `VERTEX_V2`. Corregidos: `inicio_fuente` = 'PAQUETE' (la restricción no
  admite 'NODO'); variables que pasaban de un lote a otro; sin capacidad ni piezas la cadena usa el fin programado del lote en curso.
  Pruebas (verificador): 26/26 OK, `database/scripts/pruebas_dec121_enero.sql`.
**Siguiente:** el usuario mira Producción en `localhost:5173` (reiniciar backend); «aprobado» → commit; despliegue con «sí» (V091, V092, V093,
procedimientos, renombrado de rutas). `produciendo` no se probó con un lote en curso real.

## (anterior) Siguiente conversación (19/12/2026, 4.ª) · PROGRAMA DEL MES: tablas, ■ cierre y fin tentativo por hora
**Hecho el 19/12 (3.ª, sin commit; pendiente «aprobado»):** `PantallaProduccion.tsx`, `prod.css`, `prod.test.tsx`, `flujoLote.test.tsx`,
`leerArchivoPrograma.test.ts`. Pegar: título «Pegar programa (.xlsx · .docx · .csv · .txt)», íconos 24 px carpeta/✓/borrador arriba a la izquierda
dentro del cuadro, texto de fondo centrado; verificación: título en el borde «Verificación del programa · <mes>», ▶ lanzar y ✕ descartar en el
borde, sin Estado/Mensaje (fila rechazada roja / aviso ámbar según tema, titila 3 veces cada ~33 s, motivo en `title`), solo las filas se
desplazan; lanzar vacía el cuadro. «Programación por mes» con selector ◀ mes ▶ propio (ve meses futuros; backend ya los acepta). Enero 2027
lanzado en `VERTEX_V2` (programa 47; el backend local usa VERTEX_V2 aunque `.env` diga VERTEX_PRUEBA). Front 502/502 + tsc limpio.
- Normas nuevas: sin letreros de ayuda sin preguntar; en cambios solo de pantalla no correr pruebas (memoria).

**Tarea A · pantalla (Opus, `PantallaProduccion.tsx` función `ProgramaMes`/`ProgramacionPorMes`):**
1. Tabla 1: título «Programación del mes de <mes>» (selector ◀ ▶ sigue), solo lectura, sin columna Acción.
2. Tabla 2: reemplaza «Proyección del programa» (se van sus columnas) por la tabla 1 tal cual con Acción; título «Progreso del mes de <mes>».
   Editables solo m² a producir y umbral. Por fila: ▶ iniciar (o reanudar) y ■ detener (cuadrado, no pausa), con `title`.
3. ■ abre UNA ventana con todo: (a) si la línea aún cuenta piezas (lecturas del nodo recientes): aviso «la línea aún está produciendo» +
   «¿ya se hizo el cambio de formato?»; No → «¿a qué producto corresponde lo que corre ahora?» (texto) + «¿aún así deseas cerrar?»; sin piezas,
   no pregunta; (b) m² de primera y m² de segunda (sin tercera; rotura por diferencia); (c) «¿el siguiente es <lote B programado>?»; No → elegir
   otro lote de la línea (C) o «Nuevo lote» a mano; si elige C: B se **cancela** (cerrado sin ejecutar) o se **aplaza** (C toma la fecha de B y
   B arranca al terminar C); (d) clave (auditoría). Ningún texto de ayuda extra sin preguntar.

**Tarea B · datos (agente 09 base, Sonnet; luego agente 08 backend):** dec. 121.
- Inicio real = primer paquete con piezas tras ▶ o tras el cierre del anterior; inmutable. Hasta el cierre, piezas y kWh son del lote que
  cierra; desde el cierre, del siguiente.
- m² a producir = necesidad × (1 + umbral/100) (quitar `m2_stock` de la fórmula de `cargar_programa`, línea ~204). Piezas = m² ÷ área formato.
- Fin tentativo cada hora: faltan = piezas a producir − piezas hechas (acumuladas desde el inicio real); horas = faltan ÷ piezas de la última
  hora con piezas; hora sin piezas: misma tasa, el fin se corre esa hora. Antes de la primera pieza: piezas/min de `CapacidadFormato`.
  Ejemplo aprobado (10.500 piezas, inicio 02/01 14:00): 15:00 1.200 → 9.300 ÷ 1.200 = 7,75 h → 22:45; 16:00 +2.400 (3.600) → 6.900 ÷ 2.400
  = 2,88 h → 18:52; 17:00 parada → 19:52; 18:00 +1.800 (5.400) → 5.100 ÷ 1.800 = 2,83 h → 20:50.
- Cadena: los lotes no iniciados de esa línea corren inicio y fin conservando su duración, aunque pasen de mes.
- Cambio de estado: `cambiar_estado_lote` (acciones INICIAR/FINALIZAR; DETENER/REANUDAR quedan sin uso en pantalla); `modificar_programa`
  solo m² y umbral; tarea horaria en el backend. Probar en `VERTEX_V2` con enero: hora buena, mala, sin piezas, cadena de 4 lotes, cancelar y
  aplazar. Revisión de Opus antes de correr; «sí» antes de ejecutar.
Siguen pendientes: defectos de `modificar_programa`, despliegue (V091, V092, procedimientos, renombrado de rutas) con «sí», V090, borrar
respaldo viejo `VERTEX_V2_20261217_antes-bloque4.bak` (confirmar), prueba intermitente `pantallas.test.tsx` «1–9 cambian de pestaña».

## (anterior) Siguiente conversación (19/12/2026, 3.ª) · PROGRAMA DEL MES: correcciones de la carga
**Hecho el 19/12 (commits locales, sin push):** `a075950` renombrado sin «C3» (`modules/pantallas`, `Pantalla*`, backend `produccion/vista.*`,
rutas `/api/{produccion,energia,red}/vista`). Siguiente commit: carga del programa en «Pegar programa» (`PantallaProduccion.tsx`, función
`Pegar`): «Cargar archivo» (selector múltiple, soltar archivos o carpeta, Ctrl+V de archivos), «Verificar programa», «Limpiar»; lector
`pantallas/produccion/leerArchivoPrograma.ts` (`jszip`): `.xlsx` 1.ª hoja, `.docx` 1.ª tabla, `.csv`/`.txt`; columnas por encabezado → TSV
canónico del backend (Producto, Formato, Línea, Inicio, Fin, m²; fechas dd/mm/aaaa por el estilo 103 de `cargar_programa`; coma decimal);
tabla verificada con aspecto de Ver/editar + Estado y Mensaje; lápiz/disquete re-verifica; sin Piezas/min en ambas tablas. Front 502/502.
- Carpeta de prueba `Escritorio\PROGRAMA_ENERO_2027` (`L1…L6_enero_2027.xlsx`, 4 lotes encadenados por línea del 01/01 al 31/01, productos y
  metas de `VERTEX_V2`; L1 sin historia: productos como L4). Generador: guion de un solo uso (no versionado).
- Prueba intermitente: `pantallas.test.tsx` «1–9 cambian de pestaña…» a veces pasa de 5 s en la suite completa; sola pasa.
**Tarea:** el usuario dará las correcciones de la carga tras probar la carpeta de enero; cuatro líneas, imagen si es diseño, y ejecutar.
Siguen pendientes de la sección anterior: acciones del lote (cancelar con motivo, corrimiento en cadena, renumerar al cambiar de línea, botón
INICIAR), defectos de `modificar_programa`, despliegue (V091, V092, procedimientos, renombrado de rutas: frontend y backend juntos) con «sí»,
V090, borrar respaldo viejo `VERTEX_V2_20261217_antes-bloque4.bak` (confirmar).

## (anterior) Siguiente conversación (19/12/2026, 2.ª) · PROGRAMA DEL MES: carga, edición y acciones del lote
**Hecho el 18/12 (todo en `VERTEX_V2` local; commits locales, sin push):**
- `3ff0bab` V092: `CierresLote.m2_censado` único (sale del conteo del sensor; se borraron las 4 columnas por calidad); `cerrar_lote` sin
  parámetros censados; diferencia % contra primera+segunda+tercera+rotura digitadas; `EnergiaProductoLinea` reparte calidad con digitados.
  Respaldo previo: `C:\Users\Public\vertex\VERTEX_V2-antes-V092-20261218.bak`.
- `8b8516d` recuadro de cierre en una fila (Censados solo lectura · digitados · [kWh de <mes>] · kWh de CEROS · Fecha fin); campos
  `kwhMes`, `kwhTraslado`, `trasladoMeses` (misma fuente que el Flujo). Lote 210 L2-2608-04: 713,943 (sep) + 211,963 (ago) = 925,906 ✔.
- `9a12724` conteos solo con lo que MARCHÓ (seg_marcha > 0): `cerrar_lote` (ceros_usados y bloque «después del fin»), `corte_mes`,
  `LoteMes.equipos`, `EnergiaProductoLinea.ceros_usados`, backend Producción (`cerosDe`, `cerosVentana`, detalle del lote). Las 68 filas de
  `CierresLote.ceros_usados` recalculadas (65 cambiaron; rango 4–9; lote 210 = 4). Auditoría: resumen mensual por línea, Flujo, Mantenimiento,
  Red y Planta ya estaban bien. tsc limpio; backend 639/639, frontend 496/496.
- Falta que el usuario mire en `localhost:5173` el recuadro de cierre (reiniciar antes el servidor dev del puerto 3100).
**Hecho el 19/12 (preparado con `git add`, falta «aprobado» para el commit):** renombrado sin cambio de lógica, fuera «C3» del código
(2 agentes Sonnet, revisado por Opus; tsc limpio, backend 639/639, frontend 496/496). Frontend `modules/c3` → `modules/pantallas`
(`PantallasPage`, `Pantalla{Dashboard,Produccion,Energia,Equipos,Mantenimiento,Planta,Red,Bandeja,Admin}`, `ArbolPlanta`, `GraficasConsola`,
`temaClaro`, clave del navegador `vx.pantallas.`); backend `produccion/c3.*` → `vista.*`; rutas `/api/{produccion,energia,red}/vista` y
`/api/produccion/vista/lote/:loteId`. `modules/consola` (otro módulo) intacto. Citas a `boceto_C3_aprobado.html` se conservan.
**Plan aprobado para la carga del programa (sigue tras el commit):** «Pegar ejemplo» → «Cargar archivo» (selector de archivos + arrastrar);
acepta `.xlsx` (1.ª hoja), `.docx` (1.ª tabla), `.csv`, `.txt` con `jszip` en `leerArchivoPrograma.ts` (agente Sonnet); «Leer de nuevo» →
«Verificar programa»; se quita «Aún sin filas»; recuadro del mismo tamaño con scroll; tabla al verificar con el aspecto de «Ver / editar»
(selector de línea, casillas, lápiz y disquete) más Estado y Mensaje; sin columna Piezas/min en ambas tablas; selector de línea más ancho.
Después: carpeta `PROGRAMA_ENERO_2027` en el escritorio con un `.xlsx` por línea (productos y formatos ya usados por cada línea).
**Análisis del programa del mes (sin código; el usuario dará orientaciones nuevas que cambiarán bastante cómo se cargan y modifican los programas):**
- Cada fila de «Ver / editar programa del mes» es un lote (`produccion.Lotes`); el código L{línea}-{aamm}-{nn} lo pone la base sola.
  `cargar_programa` ya tiene vista previa (`@confirmar = 0`) y carga.
- Recomendación de especialistas (03 arquitecto Opus, 06 diseñador), NO aprobada aún: no borrar lotes, cancelarlos con motivo; segunda firma
  solo si el lote ya tuvo producción (EN_PROCESO/DETENIDO); corrimiento en cadena de fechas *vigentes* por línea (ritmo del sensor o capacidad
  del formato; programadas y reales intocables; cruza meses; HistorialPlanes); al cambiar de línea un PROGRAMADO se renumera con la línea destino;
  en pantalla botón de estado (▶ ⏸ ⏯) + menú «⋯» + lápiz y disquete; selector de línea más ancho (hoy tapa el número).
- Defectos hallados en `modificar_programa`: no corre la cadena, no renumera el código, a un EN_PROCESO le deja cambiar producto/formato/inicio,
  borra las fechas vigentes en vez de recalcularlas. En la pantalla C3 no hay botón para INICIAR (la base sí tiene INICIAR/DETENER/REANUDAR/
  FINALIZAR/CANCELAR en `cambiar_estado_lote`).
**Tarea:** escuchar las orientaciones nuevas del usuario sobre carga y modificación de programas; replantear el plan con ellas (cuatro líneas,
imagen antes de código) y después ejecutar por agentes. Otros pendientes: nombres poco claros en código («C3»: `c3.service.ts`,
`leerDetalleLoteC3`, `ProduccionC3.tsx`, `adminC3.service.ts`, carpeta `modules/c3`) → inventario y renombrado; despliegue al servidor con «sí»
(V091, V092 y procedimientos de hoy); V090; borrar respaldo viejo `VERTEX_V2_20261217_antes-bloque4.bak` (confirmar).

## (anterior) Siguiente conversación (19/12/2026) · CENSADOS: un solo total por cierre (V092)
**Hecho el 18/12 (commits locales, sin push):** `ec7d1a8` nombres claros; `9e6697c` pulido C3 (menú «Programa mes» con Pegar/Ver/Cerrar lotes del mes/
Registro flotante; lápiz y disquete en Programa, Proyección, Precios de Energía y Cerrar lotes; `POST /api/produccion/lotes/:id/cierre`;
`PUT /api/energia/precios-producto` y `/tarifas` (solo admin); hoja de repuestos (admin + ING mecánico/eléctrico, 5 MB); permiso `CARGAR_ORDENES_MANT`
(V091 + `seguridad.tiene_accion`/`guardar_permiso_accion`, aplicados solo en `VERTEX_V2` local); scroll fino; desplegable abierto resaltado).
Regla nueva: toda edición en pantalla con lápiz y disquete por fila (memoria `editar-con-lapiz-y-disquete`).
**Hallazgo:** `produccion.CierresLote.m2_censado_primera/segunda/rotura` son inventados por el minado (68/68 = copia de los digitados con % redondos).
El sensor solo cuenta piezas; no conoce la calidad. La fecha fin de un lote TERMINADO no se corrige (`cerrar_lote` solo acepta `@fin_real` EN_PROCESO).
**Tarea (propuesta aceptada, falta ejecutar):** 1) agente 09: `V092` deja un solo `m2_censado` en `CierresLote` (lleno con la suma actual; quita las
columnas por calidad); `cerrar_lote` lo toma del conteo del sensor (`m2_corte_total`), sin parámetros censados; ajustar lectores (`obtener_detalle_lote`,
`EnergiaProductoLinea`, disparadores, registro de minado V033) · 2) Opus revisa el guion · respaldo local · «sí» → aplicar en `VERTEX_V2` · 3) en paralelo:
agente 08 (ruta de cierre/corrección sin censados; GET con un solo `censado`) y agente 07 (recuadro: «Censados (m²)» solo lectura + digitados
primera/segunda/rotura + kWh + fecha fin, dos filas) · 4) agente verificador distinto prueba datos (cierre nuevo, corrección v2, energía por producto) ·
5) «aprobado» → commit. Pendientes: V090 (borrar sin uso), despliegue al servidor con «sí» (V091, V092 y procedimientos), borrar el respaldo viejo
`VERTEX_V2_20261217_antes-bloque4.bak` (confirmar), revisión general de botones grandes «Guardar» → lápiz y disquete.
El servidor dev del puerto 3100 debe reiniciarse para tener las rutas nuevas.

## (anterior) Siguiente conversación (18/12/2026) · NOMBRES CLAROS: terminar en local
**Hecho el 17/12 (4.ª, cortada por créditos a las 15:56):** commit `bbb6964` del cierre de mes. Lista de nombres revisada objeto por objeto
(`nombres/grupo1…3`) y tabla final `nombres/equivalencias.csv` (274 objetos + SEQUENCE `produccion.ConsecutivoLote`). **Decisiones cerradas (los 9 puntos):**
- Se queda `Sistemas`: Planta → Sección → Sistema (transporte = línea; proceso = horno/prensa; almacenamiento = compensador/silo; `alimenta_a`) → tramos, CEROS, equipos.
- `Tramos` = piezas físicas; las 3 funciones de producción «tramo» pasan a «corrida». `AvisosBandeja` = antes `CambiosEstado` (la vista `Bandeja` junta 4 tablas).
- Se borran `ZonasPlanta`, `sp_vx_medidor_guardar_v2` y el procedimiento de retirar nodo (y la ruta `POST /nodos/:mac/retirar`).
- Vistas de ubicación vigente: solo renombrar; unificar después (pendiente 33). Resúmenes diarios y mensuales: todos al esquema `planta`.
- Criterio: procedimientos con verbo, tablas con sustantivo, abreviaturas comunes (id, min, m2, 5Min); sin `sp_vx_`, `fn_vx_`, `vw_`, `_v2`; un esquema por módulo.
**Estado al 18/12 (todo local, SIN commit, SIN ejecutar):** backend renombrado (`tsc` limpio, 598/598; `dist/` viejo: recompilar antes de desplegar);
`V089__nombres_claros.sql` escrita (cita `aplicar_procedimientos.ps1`, que no existe); los 199 `R__` sin renombrar (`database/scripts/aplicar_nombres.py`
escrito, sin correr). `VERTEX_V2` sigue con los nombres viejos: **localhost no sirve hasta aplicar V089** (backend y base no coinciden).
**Plan aprobado 18/12:** 1) docs (hecho) · 2) agente 09 renombra `R__`, corrige V089 y su guion de aplicación (sin ejecutar) ‖ agente 02 busca restos sin uso
(solo informe) · 3) Opus revisa diff y V089 · 4) «sí» → agente 13 ensaya en copia de `VERTEX_V2` (V089, procedimientos, tsc, vitest, 139 rutas, cierre de
mes de prueba; ~15 min) · 5) aplicar en `VERTEX_V2`, el usuario revisa localhost (todas las pestañas y Administración › Cierres) · 6) «aprobado» → commit.
Después: despliegue al servidor (cierre de mes + nombres) con su «sí».
**18/12 (hecho, SIN commit):** agente 09 renombró 196 `R__` (formato `R__<esquema>.<nombre>.sql`), borró 3, creó `database/scripts/aplicar_procedimientos.ps1`
(guarda: solo bases con `planta.Sistemas` y `v2` vacío; reemplaza la guarda `DB_NAME()='VERTEX_V2'` de cada `R__`). Ensayo del agente 13 en copia: halló 2 fallos
de V089 (COLLATE en tablas temporales; faltaban `v2.vw_ProduccionLoteMes` → `produccion.LoteMes` (R__ nuevo) y `v2.vw_CorridaCajas` → BORRAR) y
`c3.repository.ts` con el nombre viejo; corregidos (mapa 277 filas). **Aplicado en `VERTEX_V2` local:** respaldo `C:\Users\Public\vertex\VERTEX_V2-antes-V089-20261218.bak`,
V089 2,9 s, 197 archivos de procedimientos 13 s, 204 objetos válidos (`sp_refreshsqlmodule` 0 errores), `tsc` limpio, 598/598, **rutas 139/0**.
**Sigue:** el usuario revisa localhost (`INICIAR_VERTEX.cmd`: todas las pestañas, Producción, Administración › Cierres) → «aprobado» commit →
V090: borrar lo que no tiene uso (lista del agente 02: ~21 procedimientos, 6 funciones, 6 vistas, 3 constantes, guion `retencion-cerrar-mes.ts`;
conservar `registrar_paro`, `guardar_repuestos_intervencion` y las 4 rutas de sondas/opción de captura) → despliegue al servidor con «sí».
Detalles menores: cabeceras de los `R__` aún dicen «esquema v2»; nombres de disparadores conservan el nombre viejo de la tabla (p. ej. `TR_ProduccionLotes_no_borrar`).

## (anterior) Siguiente conversación (17/12/2026, 4.ª) · cierre de mes desde la consola: commit y despliegue
**Hecho el 17/12 (3.ª), todo local; commit `bbb6964` el 17/12** (pedir «aprobado»; incluye también `PROPUESTA_NOMBRES.md` y las notas de la 3.ª):
- **Backend** (`apps/backend/src/domains/retencion/`): `cierre.service.ts`, `cierre.controller.ts`, `cierre.routes.ts` (montado en `/api/admin`, solo
  ADMINISTRADOR), `drive.ts` (rclone `copyto` + `hashsum sha256 --download`), `carga-masiva.ts` (reimportación por bulk, lotes de 50 000), `retencion.db.ts`
  (`conLoginRetencion`: la restauración corre con el login aparte), pruebas `tests/cierre.spec.ts` y `retencion.spec.ts`. 58/58 vitest, `tsc` limpio.
  Rutas: `POST cierres/:mes/cerrar` (exporta → Drive → restauración → archiva si puede; nunca purga), `GET …/estado`, `POST …/copias/drive`,
  `POST …/copias` (CORREO_1/CORREO_2/USB a mano, `huellaConfirmada`), `GET …/archivos/:id/descarga`, `POST …/purgar` (`confirmar:'PURGAR'`, solo ARCHIVADO).
  Variables nuevas: `RETENCION_DIR`, `RCLONE_REMOTO` (def. `vertex-drive:VERTEX_cierres`), `RCLONE_BIN`, `RETENCION_DB_USER`, `RETENCION_DB_PASSWORD`.
- **Frontend** (`c3/admin/Cierres.tsx`, `adminC3.service.ts`, `AdminC3.tsx`): botones «Cerrar mes», «Reintentar Drive», «Registrar copia» (pendientes),
  «Descargar» con SHA-256, «Purgar» solo con mes ARCHIVADO. `tsc -b` y 31/31. **El usuario aún no lo vio en `localhost:5173`.**
- **Base (aplicado solo en `VERTEX_V2` local):** `R__sp_vx_copia_archivo_registrar_v2` sin SQL dinámico (rompía el encadenamiento y `app_demo_user` no
  podía registrar copias); `R__sp_vx_restauracion_comparar_v2` compara **por equipo** (equipos 1M/2M tienen 2 inversores y el resumen diario es por equipo:
  daba 96 diferencias falsas). Login `vertex_retencion` (dbcreator + lectura + EXECUTE del comparar): `database/scripts/crear_login_retencion.sql`,
  contraseña la pone el usuario (`-v CLAVE=`), creado en local.
- **Prueba local (VERTEX_V2, noviembre, rclone a carpeta local):** 5 archivos, 1 218 708 filas, Drive con huella OK ×5, restauración 0 diferencias,
  **87 s en total** (antes 17,5 min). Queda COMPILADO «en espera de copias» (CORREO_1, CORREO_2, USB): no se registraron ni archivó ni purgó.
- Ojo: la huella cambia en cada exportación (no re-exportar un mes con copias: el procedimiento las invalida). La restauración correcta vive en memoria;
  tras reinicio se rehace con los archivos existentes sin re-exportar.
**Sigue (cada paso con su «sí»):** 1) «aprobado» → commit local. 2) el usuario mira la pantalla en `localhost:5173`. 3) despliegue al servidor: login
`vertex_retencion` en `VERTEX_DEMO`, los 2 procedimientos, backend y frontend, variables del `.env`, `RCLONE_REMOTO` real; probar un cierre con Drive real.
4) probar registro manual de copias → ARCHIVADO → purga (en local primero). 5) luego tareas 2–4 de la lista de abajo.

## (anterior) Siguiente conversación (17/12/2026, 3.ª) · tras el despliegue
**Hecho el 17/12 (2.ª):** despliegue completo (pasos 6 y 7, V086 y bitácora en el servidor), limpieza del código (commits `9d697cb`, `01c8fee`, push), servidor
solo con `VERTEX_DEMO` y `VERTEX_REAL` (disco 41 %), copia `VERTEX_DEMO-v2-limpia-20261217.bak.gz` en Drive, retención **mensual** decidida, julio compilado (42 s).
Detalle en los puntos de abajo. **Sin commit:** `PROPUESTA_NOMBRES.md` y estas notas del `ESTADO.md` (pedir «aprobado»).
**Elegir con el usuario la tarea siguiente** (cada una con sus cuatro líneas y su «sí»):
1. **Cierre de mes completo desde la consola:** ruta + botón para archivo comprimido del crudo → Drive real (rclone ya configurado: `vertex-drive:`) →
   verificación de huella → ARCHIVADO → purga. Hoy solo existe `retencion.service.ts` + `scripts/retencion-cerrar-mes.ts` con copias simuladas y en `VERTEX_PRUEBA`.
2. **Nombres claros:** revisar `PROPUESTA_NOMBRES.md` con el usuario y aplicarlo en una migración ensayada (Sonnet por capa).
3. **Emparejar ESP32 desde Administración** (Web Serial: MAC + sondas DS18B20; el servidor guarda caja/CERO/tramo). Primero imagen de la pantalla.
4. Pendientes en `PENDIENTES_MEJORA.md`: Excel de repuestos, barra y datos de Gráficas, tiempos de 3–4 s, tarea diaria a las 00:00.
- `respaldo-sinerbyte.timer` (Synerbot) respalda `VERTEX_DEMO` cada domingo y guarda 2 en el servidor: preguntar si se ajusta.

## (anterior) Siguiente conversación (17/12/2026, 2.ª) · DESPLIEGUE: bloque 4, pasos 6 y 7
**Antes de nada:** cumplir «Protocolo en CADA mensaje» del `CLAUDE.md` del marco (ya viene cargado) en todo pedido nuevo.

**Hecho el 17/12 (pasos 1 a 5, cada uno con «sí»):**
- **1 Respaldo:** `C:\Users\Public\vertex\VERTEX_V2_20261217_antes-bloque4.bak` (1,29 GB, verificado; es la REVERSA del V086). Quedan solo él y
  `VERTEX_PRUEBA-local-20261212.bak` (los demás borrados con «sí»). Falta que el usuario lo copie a USB o Drive.
  Prueba de los 6 procedimientos sin caso real (intervencion_cerrar, plan_mantenimiento_guardar, toma_configurar, equipo_guardar, cierre_mes_archivar,
  programa_modificar_v2): `database/tests/BLOQUE4_procedimientos_sin_caso_pruebas.sql`, 17/17, todo se deshace.
- **2–4 V086** (`database/migrations/V086__v2_corte_retirar_v1.sql`, una transacción, guarda `VERTEX_V2`/`VERTEX_V2_ENSAYO`): retira de dbo 123 tablas,
  39 triggers, 21 vistas, 156 procedimientos y 25 funciones viejos y las 4 `v2.Minado*`; `schema_migrations` pasa a `v2`. Ensayo en copia (22 s,
  233 módulos recompilados sin error, 0 referencias rotas) y **aplicado en `VERTEX_V2` local** (68 tablas en v2; dbo: 154 procs, 23 vistas, 29 funciones,
  todo `_v2`). Rutas: `permisos_rutas_local.cjs` 139/0. Ya no se puede minar. Copia de ensayo borrada.
- Pestaña «Errores del minado» y dominio `admin-minado` retirados (frontend y backend). `tsc -b` del frontend arreglado (fallaba el build de Cloudflare).
- **5 Push hecho:** `7c16d8e..185e64f` en `main` (84 commits; revisados sin claves, IP ni archivos privados). Cloudflare (`workers.dev`) compila solo.

**Sigue (cada paso con su «sí», empezar por las cuatro líneas del paso 6):**
- **6 Servidor:** como primera subida (16/12): base y código de aquí, sin respaldar la de allá ni comparar usuarios. Subir el `.bak` del 17/12 (por SSH,
  ver `docs/OPERACION.md`), restaurarlo con un nombre temporal, desplegar backend y frontend de `185e64f`, medir tiempos (SQL Server Express, 2 núcleos).
  **Hecho el 17/12:** `.bak` en `/var/opt/mssql/backup/` (subida 4,5 min) y restaurado como `VERTEX_V2_NUEVA` (8 s, usuarios sin huérfanos, 71 tablas v2).
  Código de `185e64f` desplegado. El `.env` del servidor apunta **temporalmente** a `DB_NAME=VERTEX_V2_NUEVA` (copia previa: `.env.antes-185e64f`).
  Rutas contra el servidor: 139/0. Tiempos del backend (máximo/promedio, 7 usuarios): Producción 4,5/3,9 s · Mantenimiento 3,9/2,6 · Energía 3,1/2,6 ·
  Red 1,3/1,2 · Bandeja 1,9/0,7 · Dashboard 0,6/0,1 · árbol 0,3/0,1. **Disco al 90 % (3,9 GB libres)**: quedan la `VERTEX_PRUEBA` vieja (4,6 GB) y 4 `.bak`.
- **7 Hecho el 17/12:** `VERTEX_DEMO` vieja → `VERTEX_PRUEBA_124`; `VERTEX_V2_NUEVA` → `VERTEX_DEMO`; `.env` de vuelta a `DB_NAME=VERTEX_DEMO`; rutas 139/0.
  Borrados en el servidor (con «sí»): base `VERTEX_PRUEBA`, los 4 `.bak` y los 3 `.tgz`. Disco: 68 % (12 GB libres). Quedan `VERTEX_DEMO`, `VERTEX_PRUEBA_124`, `VERTEX_REAL`.
  Archivos físicos con nombre cruzado (`VERTEX_V2_NUEVA.mdf` = DEMO nueva; `VERTEX_DEMO.mdf` = PRUEBA_124). Regla del `CLAUDE.md` del marco actualizada.
- **(plan original) 7 Nombres:** la actual `VERTEX_DEMO` del servidor pasa a `VERTEX_PRUEBA_124` y la nueva a `VERTEX_DEMO`. Cambiar la regla del `CLAUDE.md` del marco
  que habla de las bases.
- **Bitácora rellenada (17/12, local):** `database/scripts/registrar_migraciones_V032_V088.sql` (43 filas, idempotente); `VERTEX_V2` local: 75 registradas.
- **Servidor igualado (17/12, con «sí»):** la `VERTEX_DEMO` del servidor venía del `.bak` *antes-bloque4* (sin V086). Respaldo
  `/var/opt/mssql/backup/VERTEX_DEMO-antes-V086-20261217.bak` (15 s), V086 aplicada (copia con la guarda ampliada a `VERTEX_DEMO`; el archivo del repo no cambia)
  y bitácora: dbo 0 tablas, 154 procs, 23 vistas, 29 funciones; v2 68 tablas; 75 migraciones. Rutas 139/0. Disco 74 %.
- **Limpieza (17/12, con «sí», sin commit):** quitados con `git rm` 175 `R__*` sin objeto en la base (170 viejos, 4 de minado, `modificar_medicion_demo_v2`;
  se quedan 9 `_v2` que crean objetos con otro nombre), ~385 guiones/pruebas/seeds de la época vieja o del minado, `instalar.ps1`, `01_install_databases.sql`,
  `create_demo_users.ts`, 3 guiones de `apps/backend/scripts` y sus comandos de `package.json`, y 25 archivos sin importar del frontend (dashboard P6 viejo) y 2 pruebas.
  Quedan en `database/scripts`: respaldo nocturno, copia semanal a Drive, memoria, `usuarios_prueba.cjs`, bitácora; `retencion` y `retencion-cerrar-mes.ts` se conservan
  (cierre de mes). Compila; pruebas backend 588/588, frontend 486/486. Servidor: borrada `VERTEX_PRUEBA_124`, log de `VERTEX_DEMO` a 256 MB, 19 restos en `/tmp`;
  disco 53 %. Falta: `.bak` antes-V086 (borrar tras la copia a Drive). Las menciones a «minado» en comentarios del backend quedan.
- **Copia a Drive (17/12, con «sí»):** `vertex-drive:VERTEX-respaldos/VERTEX_DEMO/VERTEX_DEMO-v2-limpia-20261217.bak.gz` (614 MB, `.sha256` al lado, `rclone check` 0 dif.).
  Borradas (a la papelera de Drive): `VERTEX-respaldos/VERTEX_PRUEBA/` y `drive-cifrado:vertex-demo/2026-12-06` y `2026-12-13` (demo vieja). En el servidor: sin `.bak`; disco 41 %.
  **Ojo:** `respaldo-sinerbyte.timer` (guion de Synerbot, `/usr/local/sbin/respaldo-sinerbyte.sh`) respalda `VERTEX_DEMO` cada domingo, guarda 2 en
  `/var/backups/sinerbyte/vertex-demo/` y las sube a `drive-cifrado:vertex-demo/`. Push hecho hasta el commit de pendientes. Retención: **mensual** (decidido).
  Propuesta de nombres: `PROPUESTA_NOMBRES.md` (sin aplicar).
- **Compilación de julio en el servidor (17/12):** con `compilarMes` (lo mismo que `POST /api/admin/compilaciones/:mes` de la consola): 42 s
  (6,4 s el resumen, ~36 s las 6 gráficas); 31 días, 3.576 filas por equipo, 1.107 por caja; estado COMPILADO; detalle crudo intacto (1.768.459 filas).
  **Falta para el ciclo completo desde la consola:** el archivo comprimido del crudo → Drive/correos/USB → restaurar → ARCHIVADO → purga existe solo en
  `retencion.service.ts` + `scripts/retencion-cerrar-mes.ts`, con copias **simuladas** y solo en `VERTEX_PRUEBA` (las copias reales eran S11). No hay botón ni ruta.
- (anterior) Los guiones de desarrollo
  `apps/backend/scripts/*.ts` y `scripts/create_demo_users.ts` usan tablas viejas y ya no funcionan (los usuarios se renuevan con `usuarios_prueba.cjs`).
- **GitHub lleva solo código y guiones**, nunca el `.bak` (datos privados).
- **Pendiente en el servidor:** comprobar el rendimiento allí (SQL Server Express, 2 núcleos). En local la lentitud del 16–17/12 fue por procesos de
  Claude dejados vivos (no por los permisos): cerrar toda tarea de fondo al terminar.
- Los formularios que no guardan (abajo) quedan para después del despliegue.

**Código en `main` y en GitHub** (push del 17/12 hasta `c32381a`; el servidor corre el código de `185e64f`, que es el mismo de la app).

**Mantenimiento, puntos 1 a 10: hecho y aprobado por el usuario el 16/12.**
**Recorrido por las pestañas y modo claro: aprobado por el usuario el 16/12.** Modo claro: solo reglas bajo `.claro`/`.c3claro` (`claro.css`, `c3.module.css`); el oscuro no cambia.

**Tarea siguiente (propuesta el 16/12, falta el «sí» del usuario): formularios que no guardan.**
- **No guardan** (casi todos con procedimiento `_v2` ya hecho; falta ruta o pantalla). Producción: editar programa (`PUT /programa/:id` ya existe), variables al cargar, datos opcionales
  del lote, corregir cierre (`produccion_lote_cerrar`), líneas activas (`calendario_lineas_guardar`). Energía: precio m² y kWh, precios por calidad, lectura del contador.
  Bandeja: motivo de frecuencia (`evento_inversor_clasificar`), desenlace A/B/C (`paro_clasificar`). Planta: cambiar nodo, + toma, trasladar sonda (rutas en `admin-planta` y
  `admin-sondas`). Equipos: confirmar revisión (`revision_confirmar`). Administración: modelo de inversor, copia en correo 2 o USB. Purgar sigue bloqueado. Red: «Programar nodo» no tiene cómo; quitar el botón.
- **Programa del mes:** una sola tabla con la proyección, sin recuadro amarillo ni «Piezas/min»; lotes terminados no se editan; pide clave y motivo. «Cambios del programa» sale siempre vacío
  (`c3.service.ts` devuelve `modificaciones: []`) aunque el historial de la base tiene 55 filas.

**Permisos por pestaña y usuarios de prueba: hecho el 16/12, en commit `ec98a5b` (aprobado el 17/12) (no volver a preguntar lo decidido):**
- **Ven:** operativo: Dashboard, Planta, Equipos, Producción, Energía y Red. Técnicos: + Mantenimiento y Bandeja. Ingenieros y gerente: todo menos Administración. Director de producción
  («líder» es el mismo rol): lo del operativo + Gráficas y Bandeja. Administrador: todo.
- **Modifican:** técnicos, solo Bandeja; director, solo Producción (ya guardan Pegar programa y Cerrar lote; los demás botones, al conectar los formularios); ingenieros y gerente, nada.
  El Excel de SAP y crear usuarios: solo el administrador.
- **Pesos:** ingenieros, director, gerente y administrador. Operativos y técnicos ven 🔒; el servidor les manda null.
- **Cómo:** el permiso sale del rol (`v2.Permisos`), la excepción del usuario manda y «Hereda» la quita; se cambia en Administración › Roles. Base: V088 y `fn_vx_nivel_pestana_v2`;
  los procedimientos usan `@pestanas`. Servidor: `pestana(nivel, …)` y `GET /api/identity/permisos` (caché 30 s). Pantalla: `usePermisos()`. Toda ruta o botón nuevo usa esto, no listas de roles.
- **Candado:** en Producción y en los pesos, lo que el rol no puede usar sale con 🔒 y el letrero `SIN_PERMISO` («Tu rol no tiene los permisos necesarios para acceder a esta información.»).
- **Usuarios:** operativo, tec.mecanico, tec.electrico, ing.mecanico, ing.electrico, produccion, gerente. Claves en `database/respaldos/usuarios_prueba.txt` (fuera de git);
  `database/scripts/usuarios_prueba.cjs` las renueva. Respaldo previo: `C:\Users\Public\vertex\VERTEX_V2_20261216_antes-V088.bak`.
- **Pruebas:** `database/tests/PERMISOS_pestana_pruebas.sql` (12 roles × 10 pestañas) y `permisos_rutas_local.cjs` (los siete usuarios contra el servidor, 139 sin fallos).

- **A revisar aparte:** lotes terminados de L5 y L6 con duración estimada de 346 h contra 192 h programadas.

**Mantenimiento, cómo quedó (no volver a preguntar lo decidido):**
- **Demora:** las consultas pedían más memoria de la que SQL Server tenía libre y hacían cola; además todo se pedía dos veces en desarrollo. Ahora se busca por CERO, con tope de
  memoria (`MAX_GRANT_PERCENT = 10`), y las peticiones iguales comparten consulta (`compartir`). Entrada con noviembre: 2-3 s; fiabilidad de 5 meses: 2,4 s.
  La tendencia (6 meses) se pide cuando la pestaña ya cargó. Horas por CERO y línea, julio a noviembre: idénticas a las de antes.
- **Conteo:** SAP desde la última orden; VERTEX desde su primera medición; «N días sin medir» aparte. Un preventivo cerrado reinicia los dos juntos.
- **Orden SAP de un CERO:** de las abiertas, la que vence primero; sin abiertas, la cerrada más reciente; las anuladas no cuentan.
- **MTTR:** sin regreso a línea, hasta el fin de la orden.
- **«Ciclo» en Fiabilidad (16/12, en commit):** las tarjetas son del CERO elegido, con sus fechas arriba; debajo, la planta en esas mismas fechas; sin CERO, un solo aviso.
  Comprobado en los 70 CEROS con cortes de septiembre y noviembre: horas, fallas, MTBF y MTTR idénticos a un cálculo aparte. Falta que el usuario lo vea.
- **Órdenes y Repuestos (16/12, en commit):** la pantalla no se mueve; cada columna y cada tabla lleva su scroll, con el estilo del árbol. En la franja, solo en «Órdenes»: Cargar Excel de SAP, Tablero y
  SAP contra VERTEX (se conserva: compara la fecha de SAP con la fecha por horas; vacía hasta cargar el Excel). Falta que el usuario lo vea.
  Los seis botones miden lo mismo que en «SAP y horas» (`medir`). **Planta:** la oración de la línea ocupa el ancho de su contenedor, repartida entre palabras, con el lote a 5 mm del borde.
  **Equipos · Resumen** (en commit): misma altura que las otras subpestañas, sin scroll; «Clic en una pieza…» arriba y sin el letrero «Despiece»; «Vida del equipo» pasa a «Marcha por día» del período elegido (`vidaEq`), comprobada contra SQL en los 70 CEROS (septiembre y noviembre).
  **Estado al cierre** (en commit): la animación de Planta y Equipos usa `enMarchaAlCierre` (última lectura del período, misma regla del recuadro); `activoEnPeriodo` sigue para listas y Dashboard. Ficha: horas y días del ciclo al corte (`cicloDeCero`) y «Última marcha» si está parado. Lecturas de un motor: exactas, nunca promedios (decisión del usuario).
  **Producción** (en commit): franja igual en todas las subpestañas, solo m² y fecha local por días; «Todos los lotes» primero en cada línea; al elegir lote se pinta al instante desde la base (`respuestaProvisional`) y luego llega el resto.
  **Selección local** (en commit): el árbol (fecha y línea) solo se mueve desde el árbol; el equipo elegido en Dashboard vale en todas las pestañas; lo elegido en las demás pestañas (línea, equipo, «todas las líneas») es local y se borra al cambiar de pestaña (`seleccion.tsx`: `arbolSel` · `comp` · `loc`). Los saltos «Ver equipo» conservan lo elegido.
  **Bandeja** (en commit): el letrero de anomalías se cambió por el contenedor de Equipos (`CajaEquipo sinAuto`), con tramos (`equipo_codigo` MT-xxx en `/api/arbol`); clic por fuera = todas las anomalías de la línea.
  **Fecha por días en Mantenimiento y Energía y costos** (en commit): `BotonFechas` (común con Producción) reemplaza la lista de meses. En Mantenimiento: horas y desgaste al cierre, órdenes por el rango, repuestos y fiabilidad del mes del cierre. En Energía se quitó el botón «Todas las líneas»: se vuelve con clic por fuera.
  **Franjas de Mantenimiento y de Red y nodos** (en commit): horas en un renglón («SAP vs VERTEX») y todo a 40 px. Red: `CajaNodo` con fecha › línea › nodo locales; el nodo se selecciona al escribir (con línea, el número; sin línea, «608» = L6-C08); × o clic por fuera lo quitan.
  **Franja única** (en commit): `franja.css` (`frFila`, `frSubs`, `frSub`) fija alto 40 px, letra y un solo ancho de botón (`--frBtn`: hasta 132 px, el que deja caber los cinco de Producción; en Mantenimiento «Tablero ▾» es una lista con Cargar Excel, Órdenes y SAP contra VERTEX (Cargar Excel muestra la tabla de la plantilla con dos filas de ejemplo)) en Bandeja, Equipos, Producción, Mantenimiento y Energía; una pestaña nueva usa esas clases. **Red:** dibujo de nodos más alto (2040×740) y tabla «Señal Wi-Fi por nodo» de 8 filas con encabezado fijo.
- **Excel de SAP:** `POST /api/mantenimiento/ordenes/sap` (`?confirmar=1` guarda) y `GET .../ordenes/sap/plantilla`; lectura en `cargaSap.ts`. Solo `.xlsx`. Carga solo el administrador
  (`MANTENIMIENTO` = Editar). Un error en cualquier fila, o un número SAP que ya exista, rechaza el archivo entero. `sp_vx_ordenes_cargar_v2` aplicado en `VERTEX_V2` local: ubicación opcional,
  última orden obligatoria. No hay archivo real de SAP: si el usuario comparte uno, ajustar los títulos.
- **Pruebas:** `database/tests/MANTENIMIENTO_ordenes_sap_pruebas.sql` (70 CEROS, orden eléctrica y mecánica, todo se deshace) y conteo contra un cálculo aparte, 70 de 70.

**Bandeja: guarda de verdad (16/12; no volver a preguntar lo decidido):**
- **Alto (16/12, en commit):** los contenedores llegan hasta abajo, con 14 px de margen y sin scroll de pantalla; el tanque se mide sin la barra de scroll (`ajustar`), que lo encogía de más. Falta que el usuario lo vea.
- Subpestañas Anomalías (pendientes y cerrados juntos, con etiqueta), Historial y Pareto. «Todos», «Advertencias» y «Paros» filtran; en 0 sale un texto, no el CERO.
- Anotar causa cierra; Descartar exige nota y no se reabre; Crear revisión deja una orden de inspección abierta y el caso sigue pendiente; un cerrado solo se corrige.
- «Mover» no existe: una falla medida en un CERO no pasa a otro. «Asignar CERO» sale solo en casos sin equipo (hoy no hay ninguno).
- No se crea la causa «Lavado»: es «Limpieza programada».
- Anotan: administrador y técnicos (`BANDEJA` = Editar). Director e ingenieros solo ven (decidido el 16/12; reemplaza la lista anterior).
- Base: tabla `v2.CasosGestion` (**V087**, aplicada en `VERTEX_V2` local) y `sp_vx_caso_gestionar_v2`; `v2.Eventos` no se toca. V086 sigue reservado para el bloque 4.
  Respaldo previo: `C:\Users\Public\vertex\VERTEX_V2_20261216_antes-V087.bak`.
- Comprobado con `database/tests/BANDEJA_casos_gestion_pruebas.sql` (todo se deshace): 276 cierres en los CEROS con casos, grupos, corrección, descarte, revisión y roles.
  Lectura en los 70 CEROS y 4 períodos sin errores. Septiembre, todas las líneas: ~0,65 s (antes ~0,5 s). Guardado real desde la pantalla: hecho por el
  usuario (EV:43616, CERO-009, nota «prueba»).
- Los 796 paros cerrados con autor `A3B10000-…-0001` los cerró la carga de datos demo, no el usuario (ya respondido). Ese id es también la cuenta `admin`:
  sale «Carga automática» solo si no hay fila en `v2.CasosGestion`.
- **Pendiente aparte:** árbol del administrador; el que sale hoy corresponde a un usuario de líneas, que no verá la Bandeja.

**Después:** seguir el recorrido. Faltan Producción, Energía, Red, Gráficas y Administración. **La parte 2 (bloque 4: servidor y Cloudflare) va después de
todo el recorrido.**

**Equipos, cerrado por el usuario el 16/12 (no volver a preguntar):**
- La aplicación entra en Dashboard. El buscador tiene dos casillas iguales (línea y CERO) con la lupa dentro; «Selecciona un equipo» abre el selector.
- Un CERO que no se dibuja lleva un aviso con la causa real: línea apagada por programa, o sin caja.
- Componentes: piezas con serie, repuestos y postdata, con títulos en marca de agua; lo no asignado dice «sin registrar».
- Motores y sondas: «Motores» arriba y «Sondas» debajo (motor, número, desde, hasta; la actual y las anteriores). Ningún CERO ha cambiado de sonda todavía.
- «Baliza, rol y lugar» separados. «Toma» es un término antiguo: es el puesto 1 o 2 del inversor en la caja; en Planta y Dashboard sigue, sin decidir.

**Hecho y decidido el 16/12 (no volver a preguntar):**
- **Evento en «Resumen del período»:** al pasar el cursor sale solo el nombre de la variable (Sobrecarga, Temperatura, Corriente, Voltaje), sin valores ni umbral.
  Frecuencia, potencia y RSSI no tienen tipo de evento en la base.
- **Planta:** sin scroll lateral (la ficha cerrada no ocupa sitio), nombre del producto en azul y desglose hasta el borde inferior con scroll propio.
- **Caja de fecha, línea y equipo:** ancho fijo, CERO a unos 5 mm del borde. Línea sin trabajo: «Apagada» (ni CEROS ni tramos activos) o «Sin CEROS».
- **«Todas las líneas»:** la casilla dice «Elige equipo» y abre debajo. CEROS: se digita el número. Tramos: línea y número (1 a 20 en cada línea; código único `MT-001` a `MT-120`).
- **Al digitar un CERO:** fecha local = su último mes de trabajo; el árbol marca esa línea y conserva su fecha. Al cambiar la fecha local, el CERO se mantiene y la línea
  pasa a donde trabajó en esas fechas; si no trabajó, donde estaba. Los 17 que nunca trabajaron van a su ubicación, sin cambiar la fecha.
  Servidor: `GET /api/periodo/cero`; comprobado con los 70 CEROS en 7 períodos, sin errores.
- **Arrancador:** la copia del escritorio lleva la ruta completa. Falta probarla con VERTEX cerrado del todo.

**Propuesto, sin respuesta:** en Mantenimiento 49 de 70 CEROS salen en rojo al 12/12 (44 con casos sin atender acumulados desde julio, 39 con preventivo vencido).
Propuesta: que titilen solo los CEROS con casos del período consultado.

**0. Dona por meses (decidida por el usuario el 16/12 con imagen; no volver a preguntar):**
- Un solo aro en 1M y 2M, cortado por mes con su nombre por fuera. Dentro de cada mes, una franja por estado: encendido, apagado, evento.
- Cada franja tiene un piso de 3° (o 1/6 del mes si es angosto) y crece con sus horas: el 1 % exacto no se ve. Las horas reales van en la leyenda y el globo.
- El primer día consultado, o el inicio del ciclo elegido, va SIEMPRE en el eje X negativo, con línea azul fluorescente, y avanza como el reloj. Sin hueco en la unión.
- Cada mantenimiento queda en su fecha, con sus dos fechas completas sobre su línea (uno o varios, en «Todo» o con un ciclo elegido); nunca en el centro.
- Los ciclos los marcan los mantenimientos: solo lleva número el que abre un mantenimiento dentro del período. Lo anterior (o todo, si no hay) sale en
  `previo`, sin número ni botón.
- Números romanos y botones de ciclo: solo con dos mantenimientos o más. Cada número va centrado entre sus dos líneas naranjas y con la inclinación de las fechas.
- El nombre del mes va en la mitad de todo su pedazo, con el mantenimiento incluido. La dona va centrada en el contenedor (columnas laterales iguales).
- La dona arranca siempre en el primer día elegido, también en los CEROS que empezaron después: ese tiempo sin datos va en gris y suma como «Apagado».

**Decidido el 15/12:** los eventos de los 2M salen iguales en los dos motores porque el minado los sembró así. La captura sí los registra por motor. No se
corrigen los datos; no volver a proponerlo.

**1. Reglas vigentes (decididas por el usuario, no volver a preguntar):**
- **Pruebas:** lo visual lo evalúa él (sin capturas ni navegador). Datos, cálculos y backend sí los comprueba Claude, contra la base y con pruebas.
- El árbol elige lo grande para todas las pestañas: periodo y línea o banco. Nunca CEROS, tramos ni sus números. Es la fecha «padre».
- Al entrar, la fecha es el último mes con datos. La ✕ y Esc borran todo (fecha, línea, equipo y fecha local) y vuelven a ese mes. Solo se pide
  «Ahora elige una línea»; ya no existe «Ahora elige un periodo».
- La fecha elegida dentro de una pestaña es local y temporal: no mueve el árbol y se borra al cambiar de pestaña. Sin letrero que lo avise.
- Dashboard y Equipos usan la misma caja (`CajaEquipo.tsx`, igual tamaño y letra): fechas (varios meses), línea, y CERO o Tramo con su número. Entra el
  primer CERO que trabajó; con fecha local se conserva el elegido. Los tramos aún no tienen ficha ni gráficas.
- Momento y ficha admiten hasta 366 días (`MAX_DIAS`).
- Planta: oración de la línea (`planta/FraseLote.tsx`); ahí solo se elige el lote; en azul solo la fecha, los CEROS, las piezas por minuto y el lote.
- Recuadro de datos de cada pestaña (menos Mantenimiento, que lleva dos filas): 40 px de alto (`--altoCaja` en `.hd`) y dato principal en 16. «Línea» en la dona dice solo la línea, sin caja ni tomas.
- Todo CERO lleva «1M» o «2M» (`motores.ts`; 28 y 42).
- Dona: ver el punto 0.
- Árbol: se queda pegado a los bordes, unido al logo, como marco fijo (decidido el 17/12). No separarlo ni bajarle la letra.
- Ciclos (`series.service.ts`): el mantenimiento cierra su ciclo y el siguiente arranca en su fin; se numeran solo los abiertos dentro del período.
- A futuro: el árbol se filtra según el rol o área del usuario. Por decidir: guardar en memoria lo ya consultado; elegir el año para 2027.
- Límites conocidos: en rangos largos la lista trae los CEROS conectados en la fecha final; los tramos de la oración de Planta son los activos hoy; el momento
  usa el detalle de 5 min, así que al archivar meses saldrían CEROS «sin trabajo».

**2. Bloque 4 (pasos 1 a 5 hechos el 17/12; ver «Siguiente conversación»).** De los 5 procedimientos del paso 1 los documentos solo nombran `programa_modificar_v2`. Cada paso con su «sí»: 1 respaldo de `VERTEX_V2` y prueba de los 5 procedimientos sin
caso real · 2 guion **V086** (V085 ya está usado) · 3 ensayo en copia · 4 corte local, queda en 67 tablas · 5 push, buscando antes claves, IP o datos
privados · 6 servidor, como primera subida (16/12): base y código de aquí, sin respaldar la base de allá ni comparar usuarios; medir tiempos · 7 cambio de nombres:
la actual pasa a `VERTEX_PRUEBA_124` y la nueva a `VERTEX_DEMO`.
- Ojo: el push publica solo la demo de Cloudflare (`workers.dev`); Netlify ya no interviene. El servidor es SQL Server Express con 2 núcleos: los tiempos
  de menos de 1 s no están garantizados allí. Tras el paso 4 no se puede minar con las herramientas actuales.

**Rendimiento, lo que falta:** Mantenimiento de septiembre (mediana 0,9 s) y la primera carga de Planta pasan a veces de 1 s; picos sueltos de 2 a 4 s sin
causa hallada. Un índice o resumen nuevo se decide tras medir en el servidor.

**Forma de trabajo (15/12):** un agente Sonnet por tarea independiente, hasta 5 en paralelo, máximo 30 llamadas; Opus encarga y revisa el diff; pruebas solo con permiso.
Quien escribe el guion de base no escribe ni corre sus pruebas.

**Falta que el usuario lo vea en pantalla:** los puntos 0 y 1, Mantenimiento por línea y árbol de Planta en septiembre.
**Sigue abierto de antes:** solo se corrigen errores de cálculo, no de minado; horas paradas por línea; pedir equipo o tramo al registrar un paro; la gráfica de un CERO doble mezcla motores; qué mide el contador de línea; m² del lote completo frente al mes; D-01 y D-08.
**Arranque local:** `INICIAR_VERTEX.cmd` (servidor 3200, página 5273 desde el 22/12; antes 3100 y 5173).
**Archivos a leer:** solo esta sección; el código, después del «sí».
