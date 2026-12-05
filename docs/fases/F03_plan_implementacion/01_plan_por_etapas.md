# F03 · Plan por etapas para llevar P6 a la aplicación

**Estado:** borrador, 29/11/2026, pendiente de aprobación. Todavía no hay código.

**Cómo lo hice.** Cuatro agentes con Sonnet 5.5, cada uno con una sola tarea y sin cambiar archivos:
1. Ingeniero de base de datos
2. Desarrollador backend
3. Desarrollador frontend
4. Ingeniero de pruebas y despliegue

Yo uní sus resultados en este plan.

Después sumé dos agentes más, también con Sonnet 5.5:
5. Ingeniero de firmware y web: las etapas 7 y 8.
6. Ingeniero electrónico: la etapa 8.

Lo que tomaron de internet va en **negrilla**; las referencias están al final.

**Reglas que valen para todas las etapas**
- Monolito modular: carpetas nuevas en `apps/backend/src/domains/<dominio>` y `apps/frontend/src/modules/consola/`.
- Toda escritura en la base va por un `sp_vx_*`, con transacción y `THROW`.
- Cada cambio del administrador deja una fila en `Auditoria`, con el antes y el después.
- Las rutas nuevas exigen token. Leer y escribir: solo el Administrador (decisión D1), con reautenticación en el traslado de sonda y en las marcas de mantenimiento.
- Las migraciones se prueban primero en una base de ensayo (`VERTEX_ENSAYO`, restaurada de un `.bak` en el servidor), nunca primero en `VERTEX_DEMO`.
- Cada etapa termina con pruebas en verde, revisión visual en `localhost:5173` (a 1360 px y a 375 px), tu aprobación y un commit `F03:`.

---

## Etapa 0 · Preparación (sin cambios visibles)

| Capa | Qué se hace |
|---|---|
| Git | Copia fija de la Opción A: la marca `opcion-A` sobre el commit actual (pendiente del 29/11). |
| Base | Restaurar `VERTEX_ENSAYO` desde un `.bak`. Confirmar en el servidor qué migraciones están aplicadas (V008, V009, V010). Aplicar V010 en `VERTEX_REAL` si falta. |
| Backend | Exigir token en `/api/equipos/*`, que hoy no lo pide. Esto incluye ajustar el frontend y `start-vertex.ps1`. |
| Frontend | Sin dirección propia (D2): la consola se abre dentro de VERTEX, desde el menú, con el selector Opción A / Opción B (se construye en la Etapa 1). Guardar `.claude/launch.json` en git. |
| Docs | Corregir `docs/OPERACION.md` con el límite de espacio por base [corregido en S0 (05/12/2026): límite operativo de 10 GB por base, fijado por el servidor, decisión del usuario del 03/12/2026]. |
| Respaldo | Revisado el 29/11/2026: GitHub guarda solo el código, no la base. En el servidor hay un único `.bak`, hecho a mano el 24/11 (414 MB), y ningún respaldo automático de la base. El respaldo diario de Hetzner, si está contratado, es una foto del disco entera y solo se ve en el panel de Hetzner. **Plan:** 1) el usuario confirma en el panel de Hetzner que los respaldos están activos; 2) un `.bak` automático cada noche en el servidor, guardando los últimos 7; 3) una copia semanal al Google Drive del correo de respaldo del usuario (el correo no se escribe en el repositorio; la autorización la da el usuario); 4) una copia a USB, que hace el usuario; 5) ubicar el `.bak` del 12/11 que quedó en otro correo, posiblemente el de la universidad. |
| Pruebas | `npm test`, `typecheck`, `lint` y `build` en verde. El dashboard sigue igual con token. |
| Cloudflare | Sí lo afecta (el token en las llamadas a `/api/equipos`). Revisar en local con `VITE_DEMO_MODE=true`. |

## Etapa 1 · Sondas (V011) y esqueleto de la consola

| Capa | Qué se hace |
|---|---|
| Migración | **V011**: tablas `Sondas` y `AsignacionSondaCero`, con vigencias. Una sola asignación abierta por sonda y por CERO. Es reversible. |
| Procedimientos | Escritura con Auditoria: `sp_vx_sonda_registrar`, `sp_vx_sonda_asignar` (exige confirmar el traslado y un motivo), `sp_vx_sonda_desasignar` y `sp_vx_sonda_baja`. Lectura: `sp_vx_sondas_listar` y `sp_vx_sonda_historial`. |
| Backend | Dominio `admin-sondas`. `GET /api/admin/sondas`, `POST /api/admin/ceros/:codigo/sonda`, `POST /api/admin/sondas/:rom/desasignar`, `POST .../baja` y `GET .../historial`. Si la sonda está en otro CERO, responde 409 y pide confirmación. |
| Frontend | Módulo `consola/`: `ConsolaPage` (pestañas Distribución · Detalle), la guardia `RequiereAdmin`, la entrada "Consola" en el menú y `consola.service.ts`. |
| Pruebas | SQL: vigencias sin traslape, la sonda nunca se borra, idempotencia. Rutas: 401 sin token, 403 con otro rol, 400 sin motivo, 409 por traslado. |
| Cloudflare | Sí: aparece la consola, con datos simulados y sin botones de escritura activos. |

## Etapa 2 · Cajas, nodos y tomas (V012): Distribución y Detalle

| Capa | Qué se hace |
|---|---|
| Migración | **V012**: tablas `CajasInversores`, `Nodos`, `Tomas`, `Inversores`, `TomaInversorHistorial`, `PerfilesRegistros` y `TomaPresencia`. Es reversible. Exige decidir D3, sobre el dispositivo del CERO o de la caja. |
| Procedimientos | Escritura con Auditoria: `sp_vx_caja_crear_editar`, `sp_vx_toma_configurar`, `sp_vx_inversor_asignar_toma` y `sp_vx_nodo_cambiar_dispositivo`. Lectura: `sp_vx_distribucion_obtener` y `sp_vx_arbol_obtener`. |
| Backend | Dominio `admin-planta`. `GET /api/admin/distribucion`, `GET /api/admin/arbol`, `GET /api/admin/lineas/:linea/{ceros,sondas,inverters,cajas}` y `GET /api/admin/ceros/:codigo/especificacion`. |
| Frontend | En `distribucion/`, para los cuadros A y C del boceto: `EsquemaLinea`, `CajaNodo`, `TomaInverter` y el selector de línea. En `detalle/`, para B1, B2, D1 y D2: `ArbolConsola`, `TablaNodo`, `PanelEspecificacion`, `HistorialSonda` y `ConfirmarTraslado`. El árbol actual se vuelve genérico, no se copia. |
| Pruebas | SQL: unicidad caja/puerto. Front: el árbol filtra la tabla, el clic en una caja abre su detalle y el estado lleva texto además del color. |
| Cloudflare | Sí: el esquema y el árbol con cajas y tomas ficticias. |

## Etapa 3 · Sesiones, avisos de 24 h, baliza y huérfanas (V013)

| Capa | Qué se hace |
|---|---|
| Base previa | Cambiar la regla del hueco: hasta 24 h cuenta como APAGADO y, pasado ese tiempo, genera un aviso. Toca `fn_vx_estados_parametros`, `sp_vx_estados_recalcular` y `sp_vx_resumen_estados`. `comparar:estados` mostrará diferencias, y son esperadas. |
| Migración | **V013**: tablas `SesionesMarcha`, `LecturasPendientes`, `AvisosAdmin` (un solo aviso abierto por tipo y elemento) y `MarcasEstadoCero`, más 8 claves de configuración. Es reversible. |
| Procedimientos | `sp_vx_avisos_revisar` (automático, cada 5 min); `sp_vx_sesion_asociar_a_mano`, `sp_vx_cero_marcar_estado` y `sp_vx_aviso_atender`, con Auditoria; lectura con `sp_vx_avisos_listar`, `sp_vx_avisos_exportar` y `sp_vx_sesiones_huerfanas_listar`. Se amplía `sp_vx_captura_lote_recibir` (ver D5). |
| Backend | `GET /api/admin/avisos`, `GET /api/admin/avisos/exportar` (CSV), `GET /api/admin/sesiones-huerfanas`, `POST /api/admin/sesiones/:id/asociar` y `POST /api/admin/ceros/:codigo/marca`. Un temporizador en el backend llama a `sp_vx_avisos_revisar` cada 5 min (ver D4). |
| Frontend | `RielAvisos` (baliza, huérfanas, avisos rojo/amarillo/gris), `ExportarLista`, y en el árbol: Sesiones huérfanas y Auditoría. |
| Pruebas | Los tres colores con datos sembrados, sin avisos duplicados. La sesión huérfana se asocia y sus lecturas pasan a `Mediciones`. La marca de mantenimiento abre un ciclo nuevo. El temporizador no se duplica al reiniciar. |
| Cloudflare | Sí: avisos de ejemplo de los tres colores. |

## Etapa 4 · Ficha del CERO

| Capa | Qué se hace |
|---|---|
| Migración | Pequeña (V013b), solo si D6 lo pide: los "otros datos técnicos" editables. |
| Procedimientos | `sp_vx_motor_cambiar_equipo` (sobre `EquipoMotorHistorial`, que ya existe) y `sp_vx_cero_editar_datos` (lista cerrada de campos), ambos con Auditoria. Lectura: `sp_vx_cero_ficha_obtener` y `sp_vx_paquetes_recientes`. La dona y la tendencia usan los procedimientos que ya existen. |
| Backend | Dominio `admin-ceros`. `GET /api/admin/ceros/:codigo/ficha`, `PATCH /api/admin/ceros/:codigo` (con control de concurrencia) y `GET /api/admin/ceros/:codigo/paquetes?despues=`. La dona y la tendencia reutilizan `/api/equipos/:codigo/bloques` y `/mediciones`. |
| Frontend | En `ficha/`, para B3 y D3: `FichaCero` (la tabla se pliega a una franja), `DatosTecnicos` con "Editar", `CambiarSonda`, `BandaSinDatos` (ámbar a los 10 min, roja a los 15), `PaquetesEsp32`, y `DonutPanel` y `TrendChart` separados del dashboard para reutilizarlos. |
| "En vivo" | El navegador consulta cada 30–60 s, y solo mientras la ficha está abierta y visible. Con 1 a 3 administradores el costo es despreciable. Que el nodo envíe más seguido queda en D7. |
| Pruebas | Edición con concurrencia, cambio de sonda con confirmación, estado vacío sin datos y la banda de atraso. |
| Cloudflare | Sí: dona, tendencia y paquetes inventados; la edición se ve deshabilitada. |

## Etapa 5 · Retención 80/50 % (V014)

| Capa | Qué se hace |
|---|---|
| Migración | **V014**: solo añade las tablas `ResumenVariableHora`, `ResumenVariableDia`, `EjecucionesMantenimiento` y la compilación mensual con su nota de eventos críticos. Es aditiva y reversible. **La reorganización de `Mediciones` (nueva clave y partición diaria) se aplaza:** la limpieza empieza en "nunca" y hay un solo CERO, así que hoy no hace falta. Se hará cuando el volumen lo pida, como migración aparte. |
| Procedimientos | `sp_vx_espacio_obtener`, `sp_vx_purga_ejecutar` (con Auditoria) y `sp_vx_resumenes_calcular`. |
| Backend | `GET /api/admin/espacio` y una tarea diaria de purga. |
| Frontend | `IndicadorEspacio`, una barra con marcas al 50 % y al 80 %. |
| Pruebas | Con 654.470 filas en ensayo: tiempo medido, la purga se detiene en el 50 % y los resúmenes cuadran. Los tiempos no deben empeorar frente a los del 12/11. |
| Cloudflare | Mínimo: un valor fijo en el indicador. |

## Etapa 6 · Despliegue en el servidor
Sigo `docs/OPERACION.md`:
1. Respaldo `.tgz` y `.bak`.
2. Copiar el código sin `node_modules`, `dist` ni `.env`.
3. Ejecutar `npm ci` y el build.
4. Reiniciar el servicio.
5. Revisar `/health` y los tiempos.
6. Tener ensayado el regreso al respaldo.

Se despliega etapa por etapa, no todo al final. El push solo se hace con tu aprobación.

## Lectura del inverter GA500 (va con las etapas 2 y 7)
El estudio completo está en `02_estudio_ga500.md`. En resumen:
- El ESP32 lee los registros por Modbus con la función 03, en bloques.
- Calcula dentro del nodo carga %, sobrecarga, esfuerzo, un índice de anomalía que reemplaza a la vibración (el variador no la mide), energía y desgaste.
- Envía el formato actual más 14 variables nuevas, que se agregan al catálogo con una migración (V012).

## Umbrales y parámetros, todos ajustables (decisión del usuario, 29/11/2026)
Todo parámetro que entre en un cálculo lo puede ajustar el administrador desde la consola, por CERO y por variable. La idea es dejar cada umbral justo por encima de donde caen la mayoría de las mediciones reales, para que solo lo de más arriba cuente como evento.

**Qué se ajusta:**
- Los umbrales de corriente, potencia, frecuencia, par, carga %, temperatura y anomalía, y los de cualquier otra variable.
- Las tolerancias, la regla del 30 %, el intervalo de envío y los tiempos de los avisos.
- Los valores de referencia del motor: la corriente de placa y la línea base.

**Ayuda para ajustar:** junto a cada umbral, la consola muestra cómo se reparten las mediciones reales de ese CERO en el periodo elegido (gráfico de barras, máximo y valor típico). También muestra un valor sugerido, un poco por encima de la mayoría de las mediciones. El umbral no cambia solo: el administrador decide.

**Dónde se aplica cada ajuste:**
- Los umbrales de estados y eventos se aplican en el servidor (`ConfiguracionCalculo` y los umbrales por variable).
- Los parámetros de los cálculos del ESP32 (carga %, anomalía) llegan al nodo en la respuesta a cada lote, igual que el intervalo.
- Cada cambio pasa por un `sp_vx_*` y queda en Auditoria con su valor anterior, para poder volver atrás.

**Ajustes internos del convertidor, que no son tuyos:** el ESP32 convierte lo que entrega el inverter a las unidades que ya usa VERTEX (A, kW, Hz…). Para eso necesita saber cómo entrega cada número ese modelo de inverter. Eso se comprueba una vez en la prueba de banco y queda guardado en el perfil del modelo. No es una decisión del usuario.

## Etapa 7 · Programar el ESP32 desde la consola

**Es viable desde el computador, con Chrome o Edge. No funciona desde el celular ni con Safari.**
- **El programa esptool-js de Espressif carga el firmware desde el navegador a través de Web Serial (Espressif Systems, 2023).**
- **Web Serial exige HTTPS y que el usuario haga clic para elegir el puerto (MDN Web Docs, s. f.).**
- **En Android, Web Serial solo funciona con un adaptador y con limitaciones (Chrome for Developers, s. f.).**

**Problema que hay que resolver primero:** hoy el Wi-Fi, la dirección y la clave del dispositivo van dentro del programa (en `secrets.h`). Un mismo programa no sirve para todas las cajas.

**Solución:** un único programa, sin secretos, para todos los nodos. Los datos propios de cada caja se escriben aparte, en la memoria NVS del ESP32.

**Configuración independiente por caja (decisión del usuario, 29/11/2026).** Cada caja tiene su propia configuración en la consola:
- el modelo de inverter de cada toma y su perfil de registros (direcciones Modbus, variables y escalas), de `PerfilesRegistros` en V012;
- el intervalo de envío;
- la red Wi-Fi y la clave del dispositivo.

Si dos cajas tienen el mismo inverter, la consola permite copiar la configuración de una a otra. Aun así, cada una se maneja por separado. La configuración se carga al programar el ESP32. Los cambios posteriores llegan en la respuesta a cada lote, igual que el intervalo, sin volver a programar el ESP32. **La memoria NVS se genera a partir de una lista de claves y valores (Espressif Systems, s. f.-a).**

| Capa | Qué se hace |
|---|---|
| Firmware | Leer la configuración desde NVS en lugar de `secrets.h`. Reportar su versión en cada lote. Usar una tabla de particiones con dos espacios para actualizar por Wi-Fi (OTA). Hoy el programa ocupa el 93 % de la memoria, así que hay que revisar ese reparto. Compilarlo sin secretos y con número de versión. |
| Base | Columnas `firmware_version` y `ultimo_aprovisionamiento` en `Dispositivos`. `sp_vx_dispositivo_aprovisionar`, que crea o cambia la clave, guarda solo su hash y registra en Auditoria. |
| Backend | Publicar el programa por versiones, accesible solo para el administrador. Una ruta que genera la clave y la memoria NVS en el momento, sin guardarlas en disco, sin dejarlas en los registros y sin caché. |
| Frontend | En la consola, un botón "Programar ESP32" con asistente: comprueba el navegador, muestra el avance y avisa de errores como el controlador USB faltante o el puerto ocupado. |
| Pruebas | ESP32 nuevo, ESP32 ya cargado, carga interrumpida a la mitad, cambio de clave y navegador no compatible. |
| Cloudflare | El botón aparece deshabilitado, con el aviso "Requiere el servidor real". |

**Después: actualizar por Wi-Fi (OTA) los nodos ya instalados.** **OTA necesita dos espacios para el programa y revierte al anterior si el nuevo falla (Espressif Systems, s. f.-b).** Por eso la primera carga por USB ya debe llevar la tabla de particiones definitiva.

## Etapa 8 · Saber si fue corte de luz o desconexión

| Caso | Señal que lo distingue |
|---|---|
| Corte de luz | Todos los nodos de ese circuito callan a la vez, y la señal de 110 V desaparece. |
| Nodo desconectado | Calla un solo nodo, sus vecinos siguen, y la señal de 110 V seguía presente al caer los 5 V. |
| Sonda retirada | El nodo sigue enviando, pero sin temperatura y sin la huella de la sonda. |
| Falla de Wi-Fi | El nodo no se reinicia; al volver envía las lecturas guardadas, sin huecos. |
| Falla del ESP32 | Al volver, el motivo del reinicio es un bloqueo, no un encendido. **El sistema del ESP32 informa el motivo del último reinicio (Espressif Systems, s. f.-c).** |

**Decisión del usuario (29/11/2026): sin hardware nuevo, por comparación entre los CEROS.** El agente proponía un detector de 110 V (sus opciones 2 y 3) y quedó descartado.
- **La regla:** cuando un CERO pierde la sonda o deja de enviar, el servidor revisa los demás CEROS.
  - Si al menos uno sigue consumiendo corriente, no es un corte: ese CERO se apagó o lo desconectaron.
  - Si todos están sin energía, es un **corte de energía**.
- **Los cortes se guardan aparte**, como un dato propio: inicio, fin, duración y CEROS afectados. Tienen su propia lista y su propio informe en la consola.
- **Cómo no confundir un corte con una caída del Wi-Fi:** si se cae el Wi-Fi de la planta, todos los nodos callan a la vez, igual que en un corte. Pero al volver, cada nodo envía lo que guardó con su reloj:
  - si esas lecturas traen corriente, fue el Wi-Fi;
  - si no hay lecturas en ese tiempo, fue un corte.

  Por eso el corte se confirma cuando los nodos vuelven a enviar.

**Dos estados internos, solo para el administrador (decisión del usuario, 29/11/2026).**
- **Corte de energía** y **Sin conectividad de red** se guardan como estados internos. No aparecen en el dashboard de los operativos ni de los ingenieros.
- Ese dashboard sigue igual: la dona, los estados, los ciclos y el mantenimiento no cambian.
- En la consola se ven en una sección propia, **Energía y red**:
  - Horas perdidas por corte de energía y horas sin conectividad, por día, semana o mes, y por caja o nodo.
  - Una línea de tiempo con cada evento: inicio, fin y duración.
  - Para analizar la conectividad: se sugiere que cada paquete incluya también la **intensidad de la señal Wi-Fi** del nodo. Así se ve qué cajas tienen señal débil y dónde haría falta reforzar la red.

| Capa | Qué se hace |
|---|---|
| Firmware | En cada paquete envía el motivo del reinicio, el estado de la sonda, la intensidad de la señal Wi-Fi y cuántas lecturas tuvo guardadas sin poder enviar. No hay cambios de hardware. |
| Base | Una tabla `EventosInfraestructura` (tipo `CORTE_ENERGIA` o `SIN_RED`; caja o nodo; inicio; fin; estado posible o confirmado; CEROS afectados). `sp_vx_clasificar_silencio` aplica la regla, `sp_vx_eventos_infra_listar` lista los eventos y `sp_vx_eventos_infra_resumen` suma las horas por periodo y por caja. Es automático y no pasa por Auditoria; las correcciones manuales sí. No toca `EstadoRegistros` ni el cálculo de la dona. |
| Backend | `GET /api/admin/energia-red?desde&hasta&caja` (resumen y eventos), solo para el administrador. La clasificación va dentro de la revisión automática de cada 5 min. Las rutas de los operativos no reciben estos datos. |
| Frontend | En la consola, la sección "Energía y red" con totales, línea de tiempo y la señal por caja. En Distribución, un aviso de "Corte de energía". |
| Pruebas | Con datos sembrados: un CERO apagado y otros con corriente (no es corte); todos sin datos y sin lecturas guardadas (es corte); todos sin datos, pero con lecturas guardadas al volver (es falta de red); y comprobar que el dashboard de los operativos no cambia. |
| Cloudflare | Eventos de ejemplo, solo en la consola de demostración. |

---

## Decisiones (todas respondidas por el usuario el 29/11/2026)

| # | Tema | Decisión |
|---|---|---|
| D1 | Quién ve la consola | Solo el usuario, como único administrador. |
| D2 | Dirección propia de la consola | **No hace falta.** La consola se abre dentro de VERTEX, desde el menú. **Requisito nuevo:** en la consola hay un **selector Opción A / Opción B** para elegir con cuál se trabaja. La Opción A es la copia exacta de lo que existe hoy y queda intacta (marca de git y el mismo código, que sigue funcionando). La Opción B es la nueva. El cambio queda en Auditoria. Lo demo y lo real siguen separados: el mismo frontend y el mismo backend sirven para las dos bases. |
| D3 | A quién pertenece el ESP32 | A la caja. `equipo_id` de `Dispositivos` admite vacío. |
| D4 | Tareas automáticas | Nada se borra a diario. El temporizador del backend solo revisa los avisos cada 5 min y hace la compilación mensual (ver D9). |
| D5 | Formato de los datos | **Un solo formato.** El ESP32 lee el inverter, interpreta y calcula dentro del nodo, y envía al servidor el mismo formato que se usa hoy. Las variables y los cálculos los define el estudio del GA500 (agente 7). |
| D6 | Datos editables del CERO | La sonda, el motor y el inverter, cada uno identificado por su huella o número. |
| D7 | Intervalo de envío | Lo configura el usuario desde la consola. Empieza en 5 min. |
| D8 | Variables del inverter GA500 | Se toman del manual oficial, que está en internet. Las estudia el agente 7. |
| D9 | Limpieza de datos | **Empieza en "nunca".** El usuario elige desde la consola a qué porcentaje de ocupación se limpia (10 %, 70 %, 80 %, 90 %...). **Cada mes se hace una compilación:** resúmenes y gráficas del mes. Después, el detalle se puede limpiar según el porcentaje elegido. **Los eventos críticos guardan su detalle exacto** (las lecturas de esas horas o días) como nota adjunta, y ese detalle nunca se limpia. La regla de `database/CLAUDE.md` se cambia en este sentido. |
| D10 | Lecturas de una sonda sin CERO | Mientras no se identifique a qué CERO pertenecen, **la baliza de ese inverter queda encendida todo el tiempo**. La baliza puede tener **sonido**, que se activa desde la consola. Esas lecturas se guardan durante un **tiempo que el usuario configura**: empieza en 2 h y se sube o se baja según haga falta. |
| D11 | Corte de luz o desconexión | Se decide comparando con los demás CEROS, sin hardware nuevo. Los cortes de energía y la falta de red son estados internos que solo ve el administrador. |
| D12 | Programa de cada ESP32 | **Cada caja tiene su paquete listo y siempre al día:** todo cambio de parámetros en la consola lo actualiza al momento. Si un ESP32 se daña, se pone uno nuevo y se pulsa "Cargar programa". Cada carga genera una clave nueva, y la del ESP32 retirado deja de valer. |

### Respuestas del usuario (29/11/2026)
- **D1, decidida:** la consola la ve solo el usuario, que es el único administrador. Ningún ingeniero ni otro rol tiene acceso. La guardia y las rutas aceptan solo el rol Administrador.
- **D6, decidida:** los datos editables del CERO son tres piezas que se pueden cambiar y que se identifican por su huella:
  - la sonda (su huella identifica el CERO);
  - el motor (referencia);
  - el inverter (número o huella).

  El ESP32 y el reloj no se editan como datos: si se cambian, basta con volver a cargar el programa.
- **Requisito nuevo (E7):** cargar el programa del ESP32 desde la consola. El usuario conecta el ESP32 al computador y pulsa "Programar". La consola guarda la versión vigente del firmware del proyecto. Está pendiente de un estudio de viabilidad.
- **D7, decidida:** el intervalo de envío del nodo será un parámetro que el administrador cambia desde la consola (1, 2, 3, 5 o 10 min, entre otros). Vale 5 min por defecto.
  - Base de datos: una clave en `ConfiguracionCalculo`, cambiada por un `sp_vx_*` con Auditoria.
  - Backend: el nodo no recibe órdenes, así que conoce el valor en la respuesta a cada lote que envía. El cambio se aplica desde el siguiente envío.
  - Cálculos: los umbrales de atraso (hoy 10 y 15 min) y la tolerancia de huecos parten de un valor inicial calculado con el intervalo. **Todos son modificables por el administrador desde la consola**, por CERO, con Auditoria (ver "Umbrales y parámetros, todos ajustables").
  - El reloj sigue siempre con su batería.
- **E8, decidida (detalle en la Etapa 8):** cuando un CERO deja de consumir energía, se revisa si los demás CEROS están en operación.
  1. Primero se mira el otro CERO de la misma caja.
  2. Si también está apagado, se miran los CEROS de las otras cajas.

  Si alguno está en operación, ese CERO se apagó. Si todos están apagados, es un corte de energía. No requiere hardware nuevo.

## Riesgos principales
- **No hay base local.** La única copia viva está en el servidor, así que hay que sacar un `.bak` antes de cada migración y usar la base de ensayo.
- **Una sola base para A y B.** La copia fija de la Opción A es del código. La base del servidor es una sola y la usan las dos opciones. Por eso todo cambio de la base debe ser aditivo (tablas y columnas nuevas, sin tocar lo que usa A) y llevar un `.bak` previo. La reorganización de `Mediciones` era la única que no cumplía esto, y por eso se aplazó.
- **Memoria del servidor.** El servidor tiene 4 GB de memoria, que comparte con otra aplicación. El servicio de VERTEX tiene un tope de 400 MB. Para probar una migración se enciende una segunda copia del backend contra la base de ensayo, que también gasta memoria. Por eso esa copia se enciende solo mientras dura la prueba y se apaga al terminar, para no afectar a la aplicación en producción.
- **Datos de prueba.** Las pruebas usan datos generados (como la minería de datos de CERO-010), marcados como de prueba, para no mezclarlos con las lecturas reales que el ESP32 envía del CERO-011.
- **Navegador de verificación.** Para revisar las pantallas, Claude abre un navegador oculto (Chrome headless) o el navegador de la app. Si el oculto queda abierto, agota la memoria del PC; hay que cerrarlo al terminar.

## Referencias

Chrome for Developers. (s. f.). *Read from and write to a serial port*. https://developer.chrome.com/docs/capabilities/serial

Espressif Systems. (2023). *esptool-js* [Software]. GitHub. https://github.com/espressif/esptool-js

Espressif Systems. (s. f.-a). *NVS partition generator utility*. ESP-IDF Programming Guide. https://docs.espressif.com/projects/esp-idf/en/stable/esp32/api-reference/storage/nvs_partition_gen.html

Espressif Systems. (s. f.-b). *Over the air updates (OTA)*. ESP-IDF Programming Guide. https://docs.espressif.com/projects/esp-idf/en/stable/esp32/api-reference/system/ota.html

Espressif Systems. (s. f.-c). *Miscellaneous system APIs: Reset reason*. ESP-IDF Programming Guide. https://docs.espressif.com/projects/esp-idf/en/v4.4.5/esp32/api-reference/system/system.html

MDN Web Docs. (s. f.). *Web Serial API*. https://developer.mozilla.org/en-US/docs/Web/API/Web_Serial_API