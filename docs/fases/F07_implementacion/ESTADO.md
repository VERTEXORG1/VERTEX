# F07 · Implementación del modelo nuevo (F05 base de datos y F06 gestión)

**Estado:** abierta el 03/12/2026, tras aprobar F04 (marca `fase-F04`).

> Aquí solo lo vigente. Todo lo anterior está en `ESTADO_HISTORICO.md`: buscar el título, nunca leerlo completo.
> Al cerrar una conversación, la sección ya cumplida se mueve al historial.

## Siguiente conversación (17/12/2026) · recorrido por las pestañas
**Antes de nada:** cumplir «Protocolo en CADA mensaje» del `CLAUDE.md` del marco (ya viene cargado). El primer mensaje son las cuatro líneas; nada se ejecuta
hasta el «sí».

**Todo está en commit, sin push.** Lo último: entrada en Dashboard, buscador de CERO y pestaña Equipos (Componentes, Motores y sondas, Baliza, rol y lugar).

**Tarea inmediata: Bandeja, que quede 100 % funcional.** Nada empezado. Primer mensaje: las cuatro líneas y una imagen; esperar el «sí».

*Lo que pidió el usuario (16/12):*
- Los botones «Todos los tipos», «Advertencias» y «Paros» deben filtrar de verdad. Con «Paros» en 0 hoy sale el dibujo del CERO: no tiene lógica.
- **Que «Seleccionar causa», «Anotar causa», «Crear revisión», «Descartar» y «Mover» guarden ya.** Su ejemplo: ve la alerta «arranque» del CERO 9, averigua en planta
  que fue un lavado o un cambio de referencia, elige la causa, pulsa «Anotar causa» y el caso queda cerrado.
- **Historial se mantiene**, para ver lo que se ha cerrado. Esto reemplaza la propuesta de Claude de una sola lista sin Historial (imagen del 16/12, descartada).

*Lo comprobado en código y base (solo lectura):*
- Pendientes e Historial separan por `resuelto` (`bandeja/datosBandeja.ts`, `filtrarCasos`) y los tres botones filtran dentro de la subpestaña abierta. El dibujo del
  CERO con la lista vacía es `vacioCero()` en `bandeja/bandejaSvg.ts`.
- Los botones de acción solo muestran un aviso (`data-toast`, «Solo lectura por ahora»); `domains/bandeja` del backend no tiene ninguna ruta de escritura.
- **Los 3 paros de Historial no los cerró el usuario:** los 796 paros clasificados de la base tienen el mismo autor, `A3B10000-…-0001`, el de los guiones de minado
  (`motivos.sql`). Decírselo al empezar: lo preguntó y aún no se le ha respondido con detalle.
- Del 1 al 11/12, todas las líneas: 807 casos. Paros registrados: 95 cerrados y 14 por confirmar. Además hay 169 casos de grupo «paro» que vienen de `v2.Eventos`.

*Qué existe para guardar (procedimientos presentes en `VERTEX_V2`; falta probarlos):*

| Caso | Procedimiento | Falta |
|---|---|---|
| Paro (`PA:`) | `sp_vx_paro_clasificar_v2` (CONFIRMAR con causa, DESCARTAR con nota) | ruta en el backend y conexión del botón |
| Cambio de estado o aviso (`CE:`, `AV:`) | `sp_vx_cambio_estado_clasificar_v2` (motivo y causa; solo administrador); ya lo llama `domains/cambios-estado` | conectar el botón |
| Evento del inversor (`EV:`: sobrecargas, fallas, frecuencia) | `sp_vx_evento_inversor_clasificar_v2`: **solo cambios de frecuencia**, con motivo de operario; solo administrador | `v2.Eventos` no tiene causa ni cierre: hace falta cambio de base y procedimiento. Es la mayoría de los casos |
| Crear revisión y Mover | sin revisar; `sp_vx_revision_confirmar_v2` confirma una revisión, no la crea | definir qué hace cada uno |

- Falta ver de qué origen es la alerta «arranque» del CERO 9 (probable `EV:`).
- Causas activas: 20, con «Cambio de referencia». **No hay «Lavado»**; la más cercana es «Limpieza programada».
- El número de guion V086 está reservado para el bloque 4.

*Por decidir con el usuario:* quién puede anotar causas (hoy los procedimientos de avisos y eventos solo aceptan administrador; el de paros, también técnicos, ingeniería de
mantenimiento y dirección de producción); si se crea la causa «Lavado»; si un caso cerrado se puede corregir.

**Después:** seguir el recorrido. Faltan Producción, Energía, Red, Gráficas, Mantenimiento y Administración. **La parte 2 (bloque 4: servidor y Cloudflare) va después de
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

**2. Bloque 4 (plan presentado, sin aprobar; nada ejecutado; va después del recorrido).** De los 5 procedimientos del paso 1 los documentos solo nombran `programa_modificar_v2`. Cada paso con su «sí»: 1 respaldo de `VERTEX_V2` y prueba de los 5 procedimientos sin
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
**Arranque local:** `INICIAR_VERTEX.cmd` (servidor 3100, página 5173, base `VERTEX_V2`).
**Archivos a leer:** solo esta sección; el código, después del «sí».
