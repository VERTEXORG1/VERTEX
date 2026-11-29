# F02b · Cinco propuestas HTML del dashboard de administrador

**Estado:** el usuario eligió y aprobó **P6** (`bocetos/P6_distribucion_detalle.html`) el 29/11/2026. **Fase aprobada** el 29/11/2026: commit `F02b:` y marca `fase-F02b`, sin push.

## Avance (29/11/2026)
- El usuario pidió primero **bocetos de distribución**, sin datos reales ni funciones, hechos por 5 agentes con perfiles distintos y coordinados por mí (Opus 5.5). Los agentes usaron Sonnet 5.5.
- Encargo común: `bocetos/00_encargo_comun.md` (contexto de Cerámicas Italia, lo mínimo que muestra cada boceto, estilo `--vx-*`, formato de 4 cuadros: A computador, B clic en computador, C celular, D toque en celular).
- Bocetos (HTML estático, sin JS ni recursos externos), con el índice en `bocetos/index.html`:
  - `P1_consola_tablas.html`: perfil HMI / sala de control. Menú lateral, tablas densas y panel de detalle a la derecha.
  - `P2_tarjetas_campo.html`: perfil móvil de campo. Tarjetas grandes y hoja que sube desde abajo.
  - `P3_bandeja_avisos.html`: perfil gestión de alarmas. Bandeja tipo correo con aviso abierto e historial.
  - `P4_tablero_indicadores.html`: perfil BI. Contadores, medidor de espacio y franja de las 35 cajas.
  - `P5_recorrido_planta.html`: perfil espacial. Esquema de la línea con cajas y tomas.
- Revisión: los abrí a 1360 px y comprobé que no tienen nada cortado ni enlaces externos. En P5 corregí una nota que tapaba el riel y los contadores del celular, que se desbordaban.
- **Elección del usuario (29/11/2026): combinación P5 + P1 → `bocetos/P6_distribucion_detalle.html`** (agente Sonnet 5.5).
  - Pantalla principal de P5, con la pestaña renombrada **"Distribución"** (antes "Pendientes"). Muestra el esquema por línea y caja: qué inverter envía señal, cuál está huérfano, la baliza y los avisos de 24 h.
  - **"Detalle"** sigue el estilo de P1, con tablas y panel derecho. Se abre con clic en una caja (ya filtrado a esa caja) o con la pestaña "Detalle", al mismo nivel que "Distribución".
  - Barra superior: Distribución · Detalle · CEROS · Sondas · Sesiones huérfanas · Auditoría.
  - Lo revisé a 1360 px: nada desbordado.
- **Corrección del usuario (29/11/2026): Detalle con árbol.** El Detalle de P6 se rehizo en 3 columnas como P1:
  - **Izquierda:** menú azul con un árbol tipo VS Code: Líneas › Línea L3 › CEROS / Sondas / Inverters / Cajas y nodos, más Sesiones huérfanas, Auditoría y el espacio al pie.
  - **Centro:** la tabla del nodo elegido. B1 es "Línea L3", con su resumen y todos sus CEROS; B2 es "Línea L3 › Sondas", con sonda → CERO → caja/toma.
  - **Derecha:** la especificación de la fila elegida: producto en curso, horas de uso, estado, % de eventos frente al 30 %, historial y traslado con confirmación.
  - La barra superior queda solo con Distribución · Detalle.
  - Celular: D1 con la ruta desplegable y la lista; D2 con el detalle a pantalla completa.
  - Lo revisé: nada desbordado.
- **Adicional pedido por el usuario (29/11/2026), para tener en cuenta:** al elegir un CERO, el panel derecho muestra:
  - **Datos en tiempo real:** lo que se está recibiendo de ese CERO, es decir, temperatura de la sonda y frecuencia, corriente, potencia, estado y falla del inverter, con la hora del último dato.
  - **"Cambiar sonda"** arriba del panel: una lista de sondas que separa las libres (por asignar) de las ya incorporadas, con el CERO en que está cada una. Así se cambia ahí mismo la sonda (su ROM o "huella") del CERO elegido. Si la sonda está en otro CERO, se pide la confirmación del traslado con motivo.
  - Nota: hoy el nodo envía cada 5 min. Para verlo "en vivo" haría falta un envío más seguido mientras alguien mira ese CERO; se decide en F03.
- **Ficha del CERO (29/11/2026):** el usuario la precisó: datos técnicos editables arriba, y debajo la dona, los paquetes del ESP32 en tiempo real con 5 min de atraso y la tendencia, como el dashboard de los ingenieros. La analizaron 3 agentes y recomiendo O2 con URL propia: misma página, la tabla se pliega y la ficha ocupa centro y derecha. Detalle en `bocetos/01_consulta_ficha_cero.md`. El usuario aprobó dibujarla, y ya está en P6:
  - **B3 (computador):** árbol, tabla plegada y ficha. La ficha lleva los datos técnicos con "Cambiar sonda" y "Editar", la dona, los paquetes en vivo y la tendencia con selector de variable.
  - **D3 (celular):** la ficha en una columna.
  - Las bandas ámbar y roja de "sin datos" y la lista de "Cambiar sonda" van fuera del marco, para no tapar la dona.
  - Lo revisé a 1360 px.
- Siguiente paso: que el usuario apruebe P6 o lo corrija; luego, F03.

## Para empezar
- Leer solo este archivo y luego:
  - `docs/fases/F02a_investigacion_bi_ux/01_investigacion_bi_ux.md`: las 6 secciones (Pendientes, CEROS, Sondas, Cajas, Sesiones huérfanas, Auditoría), cómo se ven en el celular y en el computador, y las reglas de accesibilidad.
  - `docs/fases/F02a_investigacion_bi_ux/02_migraciones_propuestas.md` §4 (avisos de 24 h en rojo, amarillo y gris, con lista exportable), §5 (indicador de espacio y purga 80/50 %) y §6 (decisiones del 29/11).
  - `apps/frontend/CLAUDE.md`, solo para respetar el estilo actual: variables `--vx-*`, SVG puro y sin librerías de gráficos.
- Primer mensaje (regla del `CLAUDE.md` raíz), breve y en este orden: 1) agentes; 2) parte de la fase; 3) cómo; 4) qué modelo elige el usuario para la conversación y qué modelo usa cada agente. Después, esperar la aprobación.

## Qué se pide
- Cinco propuestas HTML estáticas, con datos de ejemplo y sin backend, de la sección de administrador de la web publicada. Se usa desde el celular y desde el computador; no hay pantallas en planta.
- Cada propuesta cubre al menos: Pendientes (los 3 avisos de 24 h por color, la baliza, las sesiones huérfanas y "Exportar lista"), la asignación de una sonda a un CERO con su historial y la confirmación del traslado, cajas → tomas → inverters con el último contacto del nodo, y el indicador de espacio.
- Las cinco deben ser distintas entre sí (navegación, densidad, forma de mostrar los avisos) para que el usuario elija una en F03.
- El usuario las revisa en local antes de elegir.

## Reglas
- No se toca el código de `apps/`: las propuestas van en `docs/fases/F02b_propuestas_html/`. Sin push. Commit solo con "aprobado".
- Sin contraseñas, IP ni valores de `.env`. Datos de ejemplo inventados.
- Lo tomado de internet va en **negrilla**, con cita (Autor, año) y referencias APA 7 al final.
- Primera persona y respuestas concisas.
