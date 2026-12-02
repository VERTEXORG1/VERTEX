# F04 · Implementación de P6 por etapas

**Estado:** en curso. Se abrió el 29/11/2026. Etapas 0, 1 y 2 hechas y desplegadas; el orden de lo que sigue está en la sección siguiente.

## ORDEN DE TRABAJO VIGENTE (reorganizado el 30/11/2026, aprobado por el usuario) — LEER PRIMERO
Lo hecho y en producción (`vertex.sinerbyte.com`, commits `4f76f34` y `8fb43d5`, sin push): Etapas 0–2 (consola de cajas, nodos y tomas) y el árbol del dashboard con los CEROS reales (`GET /api/equipos` → `sp_vx_equipos_listar`; hoy: Línea N › CEROS › CERO-0xx).

**Lo que YA existe y no se vuelve a proponer como idea nueva:**
- `V011` (Etapa 1): `dbo.Sondas` (ROM única de cada DS18B20, `rom` VARCHAR(16)) y `dbo.AsignacionSondaCero` (cada sonda asignada a un CERO, con `desde`/`hasta`). Rutas `/api/admin/*` de sondas.
- `V012` (Etapa 2): `CajasInversores` (L1-C01…L6-C10), `Nodos` (ESP32 por caja) y `AsignacionNodoCaja`, `Tomas` (1–8 por caja), `Inversores` y `TomaInversorHistorial` (qué CERO está en cada toma, `hasta IS NULL` = vigente), `TomaPresencia`.
- Por eso, mientras un CERO está en una toma, la sonda ya dice cuál es y dónde está.

**Pendiente, en este orden (una sola conversación para 1→3; la 4 va aparte):**
1. ✅ **HECHO Y DESPLEGADO (30/11/2026, commit `b1cbe66`; ver "Punto 1: árbol corregido" al final).** **Árbol corregido** (solo frontend: `jerarquiaDemo.ts`, `ArbolEquipos.tsx`, `ArbolGenerico.tsx` si hace falta, `dashboard.module.css`, pruebas): al abrir "Línea de esmaltado", lo primero es **CEROS** con una casilla pequeña con marca de agua tipo "Ej.: 018, 027"; al escribir el número, el dashboard muestra ese CERO (y el árbol lo marca en su línea). Debajo Línea 1…6 y, dentro de cada línea, los CEROS **directamente** (se quita el nivel intermedio "CEROS"). Mostrarlo en `localhost:5173` y desplegar con su "aprobado".
2. ✅ **HECHO Y DESPLEGADO (30/11/2026, commits `99a47b0` y `c62ec5f`, con push; ver "Punto 2 + CEROS 001–070 + Disponibles" al final).** (Detalle original abajo.) **PLAN APROBADO el 30/11/2026, sin empezar: ver "Punto 2: plan aprobado" al final (reemplaza lo que sigue).** **"Cambió de estado"** (migración `V013`, con respaldo de `VERTEX_DEMO` antes; procedimientos; consola): si entra otro CERO a la misma toma, el anterior queda retirado solo (sin alerta); si un CERO deja de enviar sin reemplazo, o se apaga y queda conectado (la sonda sigue enviando temperatura pero no llega corriente), se registra "Cambió de estado" con prioridad. El administrador lo revisa en una lista de la consola y elige el motivo a mano (retirado, sonda dañada, mantenimiento, apagado, otro). Cada registro guarda quién lo clasificó (usuario o sistema), para automatizarlo después sin rehacer nada.
3. ✅ **HECHO Y DESPLEGADO (01/12/2026, commit `fe28ffd`, sin push; ver "Punto 3: refresco cada 5 min" al final).** **Refresco automático del dashboard cada 5 min** (corregido por el usuario el 30/11/2026; reemplaza el texto anterior de "Estado visible", que quedó viejo): lo ÚNICO que falta es que el dashboard (árbol, dona con Sonda, tendencia y tabla) se actualice solo cada 5 minutos sin recargar la página. Lo demás ya está hecho o descartado: caja real en "Línea", letrero "Sonda" en color (sin punto), buscador "Buscar", Disponibles. **No** hay punto de color por CERO en el árbol ni estado en la casilla. Ya se refrescan solos: la lista "Cambios de estado" de la consola (`useCambiosEstado.ts`) y la detección del servidor (temporizador de 5 min).
4. **Investigación de ubicación** (conversación "Investigación: ubicación de los CEROS en la planta", solo documentos en `docs/fases/F05a_ubicacion_ceros/`): ubicar el CERO cuando está **desconectado, en tránsito o en mantenimiento** (conectado ya se sabe por la sonda y la toma). Opciones: GPS de bajo costo, balizas Bluetooth, Wi-Fi con medición de distancia, red de ESP32 enlazados, UWB; batería pequeña permitida; tabla de ubicación en papel.

**Reglas:** no hacen falta reglas nuevas en `CLAUDE.md` (decisión del 30/11/2026: el error de traspaso fue no nombrar este archivo en el resumen, y la regla ya lo exige). Cada conversación nueva lee primero este archivo y el `CLAUDE.md` de la carpeta que toca, y su primer mensaje es el plan (qué entendió, agentes y modelo, qué se toca, cómo).

**Herramientas de prueba en el PC (se CONSERVAN entre fases; solo se borran si el usuario lo pide; al cerrar una fase solo se detienen los procesos, regla del 01/12/2026):** viven en `%USERPROFILE%\.vertex\pruebas\`:
- `.env` de prueba: túnel `127.0.0.1:14330`, `VERTEX_PRUEBA`, `JWT_SECRET` propio, sin `SEED_*`.
- `tunel.sh`: túnel SSH al puerto local 14330, se reconecta solo.
- `sqlrun.sh <archivo.sql> [BASE]`: ejecuta en el servidor con `sa`, sin mostrar la clave; por defecto en `VERTEX_PRUEBA`.
- `copia.sql`: rehace `VERTEX_PRUEBA` como copia de `VERTEX_DEMO` (en master); después se borra `/var/opt/mssql/backup/VERTEX_DEMO-para-prueba.bak`.
- `servir.js`: servidor de bocetos.
- `token.js`: firma el token de administrador de 8 h → `token.txt`; se guarda en `sessionStorage` con la clave `vx_token` en `localhost:5173`.

En el servidor queda la copia **`VERTEX_PRUEBA`** (rehecha el 01/12/2026 desde `VERTEX_DEMO`). En `.claude/launch.json` (no se sube a git) van las configuraciones `backend-tunel` (puerto 3000) y `bocetos` (puerto 5190). Acceso al servidor: `%USERPROFILE%\.vertex\ensayo.json` (utf-8-sig, nunca mostrarlo).

## Para empezar
- Leer solo este archivo y luego:
  - `docs/fases/F03_plan_implementacion/ESTADO.md`
  - `docs/fases/F03_plan_implementacion/01_plan_por_etapas.md`: el plan aprobado, con las etapas 0–8 y las decisiones D1–D12.
  - `docs/fases/F03_plan_implementacion/02_estudio_ga500.md`: solo cuando se toque la lectura del inverter.
  - El `CLAUDE.md` de la carpeta que se vaya a tocar (`apps/frontend`, `apps/backend`, `database` o `firmware`).
- Primer mensaje (regla del `CLAUDE.md` raíz), breve y en este orden:
  1. agentes, un perfil y una sola tarea por agente;
  2. qué etapa se hará;
  3. cómo se hará;
  4. qué modelo elige el usuario en el selector y qué modelo usa cada agente.

  Después, esperar la aprobación del usuario.

## Etapa 0 (preparación): hecha y aprobada el 29/11/2026
Agentes (Sonnet 5.5; coordinador Opus 5.5): base de datos, backend, frontend (detenido), pruebas, servidor.
- **Opción A:** marca de git `opcion-A` sobre d0ba46a.
- **`VERTEX_ENSAYO`:** creada en el servidor desde `VERTEX_DEMO-antes-V010-20261124-0957.bak` (654 470 mediciones). Migraciones por objetos (la tabla `schema_migrations` está vacía en las tres bases):

  | Base | V008 | V009 | V010 |
  |---|---|---|---|
  | VERTEX_DEMO | falta | falta | aplicada |
  | VERTEX_REAL (vacía) | falta | falta | falta |
  | VERTEX_ENSAYO | falta | falta | falta |
- **Token en `/api/equipos/*`:** `equipos.routes.ts` usa `authenticate`; pruebas en `domains/equipos/tests/`; el frontend envía `cabeceraAuth()` en `equipos`, `bateria`, `bloques` y `operacion.service.ts`. `start-vertex.ps1` ya no hace el calentamiento a `/api/equipos`. El ESP32 no se afecta (`/api/captura/lotes`, con su clave).
- **Dirección propia de la consola:** descartada (D2). Corregida la fila de la Etapa 0 en `F03/01_plan_por_etapas.md`.
- **Respaldo nocturno:** scripts `database/scripts/respaldo_nocturno.sh` y `copia_semanal_drive.sh`, y la guía `respaldo_nocturno.md`. **Sin activar, por decisión del usuario:** se activa cuando empiece la captura real de planta. Mientras tanto, `.bak` manual antes de cada migración.
- **`docs/OPERACION.md`:** 50 GB por base, con su referencia.
- **`.claude/launch.json`:** guardado en git.
- **Pruebas:** 30 en el backend y 7 en el frontend; typecheck, lint y build sin errores. Modo demo sin errores a 1360 y 375 px. No se probó el modo normal con sesión iniciada: no hay credenciales de prueba ni base local.

## Etapa 1 (sondas V011 y esqueleto de la consola): hecha y aprobada el 29/11/2026 (commit 1469117)
- **Base:**
  - V008, V009 y V010 aplicadas en `VERTEX_ENSAYO` sin errores; las cifras de septiembre de CERO-010 coinciden con las de hoy.
  - `database/migrations/V011__sondas.sql`: tablas `Sondas` y `AsignacionSondaCero`, y la clave `OPCION_CAPTURA` = 'A'.
  - Procedimientos `R__sp_vx_sonda_*`, `R__sp_vx_sondas_listar`, `R__sp_vx_opcion_captura_*` y `R__sp_vx_actor_admin_verificar`.
  - `scripts/08_revertir_V011.sql` y `tests/V011_sondas_pruebas.sql` (51 pruebas en verde; se probó revertir y volver a aplicar).
  - Aplicado solo en `VERTEX_ENSAYO`; `VERTEX_DEMO` y `VERTEX_REAL` siguen sin V008, V009 ni V011 (se suben en la Etapa 6).
- **Backend:** dominio `src/domains/admin-sondas/`, montado en `app.ts`, con las 8 rutas `/api/admin/*`. Leer y escribir: **solo ADMINISTRADOR** (D1). 39 pruebas en verde.
- **Frontend:**
  - `src/modules/consola/`: `ConsolaPage`, `SelectorOpcion` (pide un motivo), `RequiereAdmin`, `puedeVerConsola`, `consola.service.ts` y sus pruebas.
  - La entrada "Consola" va en `Sidebar.tsx`, en la cabecera móvil de `DashboardPage.tsx` y en `App.tsx`.
  - **En demo la consola no se ve** (pedido del usuario: el usuario de la demo solo mira).
  - 11 pruebas en verde.
- **Plan de F03:** la regla de roles (línea 23) ahora dice lo mismo que D1, y la fila de la dirección propia sigue lo que decidió D2.
- **Usuarios de prueba (solo en `VERTEX_ENSAYO`):** `admin.vertex` (ADMINISTRADOR) y `consulta.vertex` (CONSULTA), con contraseña temporal que se cambia en el primer ingreso. Las contraseñas no están en el repositorio: el usuario las tiene en un archivo local.
- **Prueba en local contra `VERTEX_ENSAYO`:**
  - Conexión por túnel SSH al 1433; las variables van en un archivo temporal, nunca en el `.env` del repositorio.
  - `consulta.vertex` ve solo el dashboard y recibe 403 en `/api/admin/*`.
  - `admin.vertex` pasa primero por el cambio obligatorio de contraseña y luego ve Consola y Usuarios.
  - Las 8 rutas funcionaron contra los procedimientos reales: el 409 del traslado sin confirmar, el 400 sin motivo y el 404 de una sonda inexistente.
  - Revisado a 1360 y 375 px. En demo no aparece la consola.
  - Se borró la sonda de prueba.

## Etapa 2: decisiones del usuario (29/11/2026, aprobadas)
- **Planta fija:** 6 líneas con 10 cajas cada una (60 cajas). La línea y la posición vienen fijas en cada caja; el código se genera solo (`L2-C04`).
- **Encender o apagar:** el administrador enciende o apaga cada caja desde la consola, con un motivo que queda en Auditoria. Una caja sin nodo queda apagada. Para apagar una caja con nodo, primero se retira el nodo; el historial no se borra.
- **Al activar una caja se registra:**
  - de la caja: la ubicación en planta y las observaciones;
  - del nodo (ESP32) que la gobierna: su huella única (MAC), el nombre, la fecha de instalación, el intervalo de envío (5 min por defecto) y la versión del programa (la informa el ESP32);
  - de cada toma: el número, el inversor (modelo y serie), el CERO que mueve y la sonda (de la Etapa 1). Hay **2 tomas por caja por defecto, editables**.
  - Las variables salen del modelo del inversor (perfil); son las de hoy. Las 14 nuevas del GA500 se dejan para la Etapa 7, y la red Wi-Fi y la clave también.
- **Reglas:** un ESP32 gobierna una sola caja a la vez. Cambiarlo de caja pide confirmación y la contraseña, y queda en Auditoria. D3: el ESP32 pertenece a la caja.
- **Datos de prueba (`VERTEX_ENSAYO` y demo de Cloudflare):** cajas activas por línea, con un nodo ficticio: L1 = 5, L2 = 7, L3 = 3, L4 = 6, L5 = 8, L6 = 4 (33 activas y 27 apagadas). `VERTEX_REAL` arranca con todas apagadas.
- **Demo de Cloudflare:** la consola aparece con las cajas ficticias, solo para mirar, con los botones deshabilitados (esto cambia lo de la Etapa 1, en la que la consola se ocultaba en la demo).
- **Agentes (Sonnet 5.5; coordinador Opus 5.5):** 1 base de datos, 2 backend, 3 frontend, 4 pruebas, uno después del otro.

## Etapa 2: avance (29/11/2026, sin commit)
- **Base (hecho):** `V012__cajas_nodos_tomas.sql`, 15 `R__sp_vx_*` (caja, nodo, toma, inversor, distribución, árbol, detalle, historial, auxiliar `planta_auditar`), `scripts/09_revertir_V012.sql`, `seeds/04_prueba_cajas_ensayo.sql` (solo ensayo) y `tests/V012_cajas_pruebas.sql`. En `VERTEX_ENSAYO`: `.bak` `VERTEX_ENSAYO-antes-V012-20261129.bak`, 68/68 pruebas, revertir y volver a aplicar sin errores, semilla 5/7/3/6/8/4 con CERO-010 y CERO-011 en tomas. Aplicado con `sa` (autorizado por el usuario solo para ensayo); las cuentas del `.env` no pueden crear tablas ni hacer BACKUP. Express no admite `BACKUP … WITH COMPRESSION`.
- **Backend (hecho):** dominio `admin-planta` (rutas de distribución, árbol, cajas, nodos, tomas e inversores), `reautenticarSiConfirma` en `reauthenticate.ts` (traslado de nodo, inversor y sonda). 64 pruebas en verde. Se omitieron `/lineas/:linea/*` y `/ceros/:codigo/especificacion` (sin procedimiento que las respalde). Contrato de la API en la nota de la sesión (fuera del repo).
- **Frontend (hecho, sin revisar en el navegador):** Distribución y Detalle en `consola/distribucion/` y `consola/detalle/`, `ConfirmarTraslado` con contraseña, `TrasladarSonda`, `fechaColombia.ts` (UTC−5), `plantaDemo.ts` y `dashboard/ArbolGenerico.tsx` (lo usa también `ArbolEquipos`). En demo la consola aparece en solo lectura. 22 pruebas, `tsc -b`, `oxlint` y build en verde.
- **Falta:** prueba en local contra `VERTEX_ENSAYO` y en demo a 1360 y 375 px; mostrarla al usuario; actualizar los `CLAUDE.md` de carpeta con su aprobación; commit con "aprobado".

## Etapa 2: correcciones pedidas por el usuario (29/11/2026, aprobadas) — HACER PRIMERO
Revisó las capturas y rechazó el frontend. El error fue del coordinador: el brief no exigía copiar el boceto y no se comparó con él.
1. **Se quita el selector A/B de la interfaz.** Decide el rol:
   - Demo, consulta, ingenieros y operativos ven **solo el dashboard de VERTEX**, como hoy (= Opción A).
   - El ADMINISTRADOR ve el dashboard **y además** la entrada "Consola" (= Opción B).
   - La consola **no aparece en la demo** (el usuario demo no es administrador). Esto anula la línea "Demo de Cloudflare" de las decisiones de arriba y deja otra vez `puedeVerConsola` en `false` con `DEMO_MODE`.
   - La copia exacta de la Opción A sigue en la marca de git `opcion-A`. La clave `OPCION_CAPTURA` de V011 se queda en la base sin uso en la interfaz; no se borra nada.
2. **Rehacer Distribución y Detalle copiando fielmente el boceto aprobado** `docs/fases/F02b_propuestas_html/bocetos/P6_distribucion_detalle.html`: la misma imagen, distribución y formato. Solo se cambian sus datos fijos por los de la API. Antes de mostrarlo al usuario, comparar lado a lado con el boceto (capturas de los dos a 1360 y 375 px). El usuario eligió P6 por la estética del esquema de planta de P5.
3. **Se mantienen sin cambios:** la base (V012, ya en ensayo) y el backend `admin-planta` (contrato de la API en `docs/fases/F04_implementacion/etapa2_contrato_api.md`). La reautenticación con contraseña en los traslados está bien (el usuario la aprueba).
4. **Pendiente que pidió el usuario, después de las correcciones:** un **arrancador automático** (script `.ps1`) para que él pruebe en local su usuario `admin.vertex` contra `VERTEX_ENSAYO`: túnel SSH, backend en el puerto 3100 con un `.env` temporal fuera del repositorio, frontend y navegador. VERTEX le pedirá cambiar la contraseña temporal en el primer ingreso. El script no debe guardar ni mostrar contraseñas ni la IP en el repositorio.

## Etapa 2: avance del 30/11/2026 (sin commit) — SIGUIENTE PASO
- **Hecho:**
  - Selector A/B quitado (`SelectorOpcion.tsx` borrado). `puedeVerConsola` devuelve `false` en demo; si no, solo ADMINISTRADOR.
  - `start-ensayo.ps1` en la raíz: túnel SSH, backend 3100 con `.env` temporal en `%TEMP%`, Vite y navegador. El destino SSH va en `%USERPROFILE%\.vertex\ensayo.json`, fuera del repo. Hay entrada en `docs/OPERACION.md`. Se ejecuta con la ruta completa. Probado: `/health` conectado a `VERTEX_ENSAYO`.
  - Consola rehecha como copia de P6 (`modules/consola/p6.module.css`, `distribucion/`, `detalle/`, `dialogos/`). La vista previa solo de desarrollo es `apps/frontend/preview-consola.html` + `src/preview/`; **se borra antes del commit**. 20 pruebas, tsc, lint y build en verde.
- **El usuario revisó en local y pidió (aprobado):**
  - **Diseño:** el boceto aprobado es `docs/fases/F04_implementacion/bocetos_etapa2/D4_combinado.html`. Toma la base D3 "Plano en relieve" (cuadrícula, cajas 2.5D, cintas que ganan intensidad hacia la derecha, pulso que baja por los cables de los nodos encendidos). La vista de la caja usa la figura de D2 en los tonos de D3, con estas señales animadas: motor→inversor, motor→sonda, inversor→ESP32 (cian), ESP32 consulta a la sonda (rombo ámbar) y la sonda responde (punto cian). D1, D2 y D3 quedan como referencia.
  - **Navegación:** la barra solo tiene "Dashboard" (vuelve a VERTEX) y "Distribución". Se quita la pestaña "Detalle".
  - **Clic en una caja:** se ve SOLO esa caja, con migas Distribución › Línea › Caja. A la izquierda va el árbol de la caja (Nodo ESP32; Toma n › Inversor, CERO (motor), Sonda). En el centro, la figura con puntos clicables y las acciones (Cambiar nodo, Editar, + Toma, Apagar caja). A la derecha, la ficha técnica del elemento elegido. Antes un clic abría toda la línea, y eso estaba mal.
  - "Cómo leer las marcas" va ARRIBA.
  - Todos los diálogos llevan una X para cerrar (y Esc).
  - Dona, tendencia y datos en vivo: **Etapa 4**, no ahora.
  - `admin.demo` es ADMINISTRADOR desde E0 y se queda así. Cuando el usuario lo pida, se fuerza el cambio de usuario y contraseña.
- **Falta:**
  - Implementar D4 y todo lo anterior en `modules/consola/`.
  - Comparar las capturas lado a lado con D4 a 1280 y 375 px.
  - Mostrarlo al usuario en local.
  - Borrar la vista previa.
  - Actualizar los `CLAUDE.md` con su aprobación.
  - Commit `F04:` cuando diga "aprobado", sin push.

## Pendientes para la Etapa 2 (cajas, nodos y tomas, V012)
- Reautenticación al trasladar una sonda: el middleware `reauthenticate` existe, pero la consola todavía no envía `password_actual`.
- La fecha "desde" de la consola sale en UTC; está pendiente mostrarla en hora de Colombia.
- Para probar en local contra `VERTEX_ENSAYO`, repetir lo de la Etapa 1: túnel SSH y backend en el puerto 3100 con un archivo `.env` temporal fuera del repositorio. Se piden `DB_USER` y `DB_PASSWORD` al `.env` del servidor sin mostrarlos.

## Pendientes del usuario
- Confirmar en el panel de Hetzner si el respaldo diario está activo. El 29/11 la consola no abría desde la red de su casa, aunque sí desde el servidor; se le sugirió probar con datos móviles.
- Ubicar en sus correos el `.bak` del 12/11, posiblemente en el correo de la universidad.
- Hacer la copia a USB.

## Reglas
- Commit solo con "aprobado", empezando por `F04:`. Sin push. Antes de cualquier push, indicar qué afecta al sitio de Cloudflare y revisarlo en `localhost:5173`.
- En el frontend, mostrar los cambios en local antes de aprobarlos.
- Toda escritura en la base va por `sp_vx_*`, con registro en Auditoria. Las migraciones son aditivas, con un `.bak` previo, y se prueban primero en la base de ensayo.
- Sin contraseñas, IP ni valores de `.env`. El correo del usuario no se escribe en el repositorio.
- Lo tomado de internet va en **negrilla**, con (Autor, año) y referencias APA 7 al final.
- Primera persona y respuestas muy concisas; el usuario no es programador.

## Etapa 2: datos de prueba para ver la consola (aprobado el 30/11/2026; hecho en VERTEX_ENSAYO)
Motivo: en `VERTEX_ENSAYO` no hay sondas ni CEROS activos fuera del CERO-010, así que la consola no muestra señales ni marcas.
- **Dónde:** primero en `VERTEX_ENSAYO` (servidor Hetzner, vía `start-ensayo.ps1`). Tras la aprobación del usuario se pasa a `VERTEX_DEMO` (respaldo antes) y luego se BORRA `VERTEX_ENSAYO` y lo hecho para el ensayo: queda solo `VERTEX_DEMO` con todo cargado.
- **Esquema:** aplicar las migraciones de la Etapa 2 (V012 cajas/nodos/tomas y procedimientos `R__sp_vx_*`) si faltan.
- **Planta:** al menos 2 cajas activas por línea (L1–L6) y al menos 3 CEROS activos por línea, con nodo, inversor y sonda; además variedad (cajas apagadas, tomas sin sonda, algún pendiente). CEROS y cajas los elige Claude.
- **Minado:** periodo 20/09/2026 → 30/11/2026. El contador de mantenimiento arranca el 20/09; cada CERO tiene UN mantenimiento en fecha aleatoria dentro del periodo. Regla de eventos: solo la del 30 %.
- **Método para ahorrar trabajo:** NO reminar desde cero. Copiar las lecturas existentes del CERO-010 a los demás CEROS, recortadas al periodo, con variaciones (desfase de tiempos, ruido, distintos periodos de eventos, alertas y fecha de mantenimiento) para que no queden iguales; luego recalcular estados y eventos con los procedimientos existentes.
- **No tocar:** datos actuales del CERO-010 ni las lecturas reales del ESP32 en CERO-011.
- **Agentes:** 2 en serie (Sonnet 5.5): 1) migraciones + cajas/nodos/tomas/inversores/sondas; 2) copia/variación de mediciones + recálculo. Claude (Opus 5.5) revisa.

## Etapa 2: cierre (30/11/2026) — commit 685f4be, sin push
- **Aprobado por el usuario:** consola D4 con los 9 ajustes (scroll en todas las líneas, cabecera clara, "Nodo L1-C01" con punto verde, sonda verde / sin sonda rojo, pulso solo con CERO, "Pendiente" que late y abre sus pendientes, 10 posiciones con las deshabilitadas en gris punteado y "Activar", Dashboard/Distribución/Detalle y "← Volver") y la vista de la caja en una sola pantalla en el computador (sin la leyenda de señales; la figura se escala al alto disponible). Vista previa de desarrollo borrada.
- **Datos de prueba en VERTEX_ENSAYO (hecho):** respaldo `VERTEX_ENSAYO-antes-datos-20261130.bak`; semillas `05_demo_planta_ceros.sql` (CERO-012…029, 3 por línea, 17 sondas, sin sonda 017/023/029, L2-C07 y L5-C08 sin nodo) y `06_demo_mediciones_ceros.sql` (cada 5 min, 20/09–30/11, 1 836 775 mediciones, un mantenimiento de 4–26 h por CERO, evento sostenido en 015/018/024/027, CERO-020 y 026 desconectados al final). La base pasó de 592 MB a 2,3 GB (25 GB libres). Acceso: `sa` con la clave leída en el servidor (`/root/.vertex-sql-sa`, autorizado por el usuario solo para ensayo); SQL Server escucha en 127.0.0.1,1433.
- **Siguiente paso (confirmar con el usuario justo antes, toca producción):** respaldo de `VERTEX_DEMO`; aplicar V012 + procedimientos + una semilla de cajas para DEMO (la 04 solo admite ENSAYO) + 05 + 06, sin tocar CERO-010 ni las lecturas reales de CERO-011; probar `vertex.sinerbyte.com`; después borrar `VERTEX_ENSAYO` y lo hecho solo para el ensayo.
- **Pendiente pedido por el usuario (sin diseñar):** el hueco de mantenimiento (> 30 min) debe ser configurable; un CERO sin lecturas se compara con sus vecinos para distinguir corte de energía de apagado; el mantenimiento se confirma a mano desde la lista de pendientes (el CERO puede desconectarse con su sonda para usar la toma con otro).
## Etapa 2: paso a VERTEX_DEMO (30/11/2026)
- **Respaldo:** `/var/opt/mssql/backup/VERTEX_DEMO-antes-etapa2-20261130.bak` (CHECKSUM, `RESTORE VERIFYONLY` válido). El primer intento se interrumpió y no quedó registrado; se rehízo.
- **Aplicado en DEMO:** V008, V009, V011, V012 y 27 procedimientos nuevos (`R__fn_vx_estados_parametros`, `actor_admin_verificar`, sondas, opción de captura, cajas, nodos, tomas, inversores, distribución, árbol, `planta_auditar`, `estados_recalcular`, `resumen_estados_cache`). Los 14 procedimientos que ya existían en DEMO son idénticos al repositorio y no se tocaron. `schema_migrations` de DEMO está vacía (ninguna migración se registra ahí).
- **Semillas:** nueva `seeds/04b_demo_cajas.sql` (equivalente a la 04, solo DEMO, actor `admin.demo`); `05` usa `admin.vertex` o, si no existe, `admin.demo`; `06` borra su `#b` antes del recálculo (chocaba con la `#b` de `sp_vx_estados_recalcular`: "Invalid column name 'fin'"). Resultado: 33 cajas con nodo, CERO-012…029, 1 838 035 mediciones, caché de estados de los 18. La base pasó a ~1,9 GB.
- **Verificado:** `99_verificar_integridad_variables.sql` = OK; CERO-010 (654 470) y CERO-011 (754 reales) sin cambios; `/health` con base conectada; `/api/equipos/CERO-010|011|015` responden; `sp_vx_resumen_estados` y `sp_vx_tendencia_variable` como `app_demo_user` sin errores.
- **Aprobado por el usuario (30/11):** actualizar el backend (y frontend) del servidor con la Etapa 2, borrar `VERTEX_ENSAYO` y lo hecho solo para el ensayo, y limpiar archivos basura. Hecho (ver la sección siguiente).

- **Prueba frágil:** `planta.test.tsx` "Esc cierra solo el diálogo de encima" falló una vez por tiempo (5 s) con la máquina cargada; luego pasó.

## Etapa 2: despliegue y limpieza (30/11/2026)
- **Desplegado en `vertex.sinerbyte.com`** (sin push): código de `HEAD` copiado al servidor sin `.env`, `node_modules` ni `dist`; `npm ci` + `npm run build` en backend y frontend; `systemctl restart vertex`. Respaldo previo `/opt/vertex/respaldo-app-20261130-etapa2.tgz`. Comprobado: `/health` = `db: "conectada"`, la página de login carga con el nuevo frontend, `/api/equipos/*` y `/api/admin/*` piden sesión (401). Falta que el usuario entre con su cuenta para ver el dashboard de CERO-010/011 y la consola de administrador (Claude no escribe contraseñas en producción).
- **`VERTEX_ENSAYO` borrada** del servidor, con sus respaldos `VERTEX_ENSAYO-antes-V012-20261129.bak` y `VERTEX_ENSAYO-antes-datos-20261130.bak` y su historial en `msdb`. Los usuarios `admin.vertex` y `consulta.vertex` vivían solo ahí. Quedan `VERTEX_DEMO`, `VERTEX_REAL` y los respaldos de DEMO del 24/11 y del 30/11.
- **Repositorio:** borrados `start-ensayo.ps1` y `database/seeds/04_prueba_cajas_ensayo.sql` (solo servían al ensayo); 05 y 06 ahora solo admiten `VERTEX_DEMO`; V011, V012, 04b y las pruebas de V011/V012 ya no nombran `VERTEX_ENSAYO` (las pruebas se corren en una base de pruebas restaurada). `docs/OPERACION.md` sin la sección del ensayo.
- **Equipo:** borrados el `.env` temporal `%TEMP%\vertex-ensayo\`, perfiles de Chrome headless, una copia vieja del repositorio (`%TEMP%\vertex-limpieza`) y salidas de prueba (`%TEMP%\vx`). En el servidor, `/tmp/vx*`.
- **Se conserva:** `%USERPROFILE%\.vertex\ensayo.json` (destino SSH al servidor, fuera del repositorio): lo usan los ayudantes de Claude para entrar al servidor. `.trabajo/` (26 MB, material del semestre, ignorado por git) queda hasta que el usuario decida.

## Árbol del dashboard con los CEROS reales (aprobado por el usuario el 30/11/2026) — HECHO Y DESPLEGADO
- **Problema:** el árbol está fijo en `apps/frontend/src/modules/dashboard/jerarquiaDemo.ts` (CERO-010…013) y `CERO_OPTIONS` en `donutSimulation.ts`; en `VERTEX_DEMO` hay 20 CEROS con lecturas (010–029) en las líneas 1–6 (010 y 011 en L1-C01).
- **Aprobado:**
  1. Backend: `GET /api/equipos` (cualquier usuario con sesión, en `domains/equipos`): CEROS activos con al menos una lectura, con la línea, caja y toma donde están conectados hoy (`TomaInversorHistorial` con `hasta IS NULL` → `Tomas` → `CajasInversores`). Consulta liviana (no contar las 2,5 M de mediciones: `EXISTS`).
  2. Frontend: en "Línea de esmaltado", Línea 1…6 → grupo CEROS → cada CERO (Motor con sensores), armado con esa lista al abrir o recargar el dashboard; un CERO con datos sin toma va en "Sin línea". Las demás ramas de ejemplo quedan iguales. `CeroId` pasa a ser texto. Rutas guardadas que ya no existan caen al valor por defecto.
  3. Sitio demo de Cloudflare (`VITE_DEMO_MODE=true`): sin cambios, sigue con 010–013 simulados.
  4. Mostrarlo en `localhost:5173` antes de desplegar: túnel SSH a `VERTEX_DEMO` del servidor, solo lectura, con un `.env` temporal fuera del repo (borrarlo al terminar). Luego desplegar como en "Etapa 2: despliegue y limpieza" y probar.
- **Cuando se mueve un CERO en la consola**, el árbol lo muestra en la nueva línea al recargar; sus lecturas siguen a nombre del CERO.
- **Para la Etapa 3 (pedido del usuario, 30/11):** además del aviso de 24 h sin sonda, un aviso **inmediato** "Cambió de estado": si una sonda deja de verse en su toma (el nodo la lee aunque el CERO esté apagado), verificar si retiraron el CERO o si la sonda se dañó. Y que la consola acepte el código de la sonda en la toma y muestre el CERO que le corresponde (hoy se escribe el número del CERO).
- **Hecho (30/11/2026):** `R__sp_vx_equipos_listar.sql` (aplicado en `VERTEX_DEMO`, 20 CEROS en ~20 ms), `GET /api/equipos` (`domains/equipos`, pruebas en `equipos.spec.ts`), árbol armado con esa lista (`construirJerarquia` en `jerarquiaDemo.ts`, pruebas en `jerarquiaDemo.test.ts`). Revisado por el usuario en `localhost:5173` (túnel de solo lectura con `app_demo_user`) y desplegado en `vertex.sinerbyte.com` sin push.
- **Acordado con el usuario el 30/11/2026 (siguiente conversación):**
  - Respaldos: no se copia el código antes de desplegar (git lo guarda); la base se respalda solo cuando cambian tablas o datos. Commit en cada avance funcional aprobado; push solo preguntando.
  - **Árbol:** "Línea de esmaltado" → primero **CEROS [casilla]** (solo buscador: se escribe el número y el dashboard muestra ese CERO: conectado o no, línea y caja; sin conexión, su última caja y desde cuándo no envía) y debajo Línea 1…6 con los CEROS de cada línea y un punto de estado.
  - **Dona (solo visualización):** Producto y Estado igual; **Línea** = real ("L4-C03"); nuevo **Sonda** con punto: verde = envía normal; gris = apagado/retirado confirmado (otro CERO empezó a enviar en su toma) o sonda no conectada al ESP32; rojo = cualquier otro cambio ("Cambió de estado").
  - **Refresco** automático cada 5 min sin recargar.
  - **"Cambió de estado"** va primero: si entra otro CERO en la toma, el anterior se da por retirado solo (sin alerta); si un CERO deja de enviar sin reemplazo, o se apaga y queda conectado (la sonda sigue enviando temperatura pero no llega corriente), se marca "Cambió de estado" con prioridad en una lista de la consola de administrador (y en rojo en árbol y dona); el usuario elige el motivo a mano (retirado, sonda dañada, mantenimiento, apagado, otro). Cada registro guarda quién lo clasificó (usuario o sistema) para automatizarlo después sin rehacer.
  - **Ubicación de los CEROS** (investigación aparte): GPS de bajo costo, balizas Bluetooth, Wi-Fi con medición de distancia, red de ESP32 enlazados que calculen la posición por la señal; se permite una batería pequeña. Resultado: documento con costo, precisión, consumo e instalación de cada opción, más una tabla sencilla de ubicación para la base (los cálculos no cambian). Alimenta el mapa de planta del dashboard.
- **Pendiente de limpieza en el PC:** túnel SSH (puerto local 14330), `.env` temporal en `%LOCALAPPDATA%\Temp\vertex-arbol\` y la configuración `backend-tunel` añadida a `.claude/launch.json` (no se sube); se dejaron para que el usuario revise en `localhost:5173`. Borrarlos al terminar la siguiente revisión local.

## Punto 1: árbol corregido (30/11/2026) — HECHO Y DESPLEGADO, commit `b1cbe66`, sin push
- **Pedido y ajustes del usuario:** casilla con marca de agua **"Ej.: 18, 20"** (números sin ceros delante: "CERO" ya es la palabra); el dashboard muestra siempre ese CERO (conectado o no, con o sin lecturas recientes); el árbol **no** lo marca en su línea; en la dona, "Línea" = caja real ("L3-C01") y debajo **Sonda** con un punto de 8 px: **verde = Encendido, gris = solo Apagado, rojo = todo lo demás (Evento, Mantenimiento, error)**. Producto, Estado y Línea llevan una flechita azul (›) alineada con el punto.
- **Cómo quedó:** "Línea de esmaltado" → fila **CEROS** (nivel `buscador`, con la casilla) y Línea 1…6 con los CEROS directamente (sin el nivel intermedio). La casilla busca con Enter o 0,7 s después de la última tecla; "18" o "018" → `CERO-018` (`codigoDeNumero`). El CERO buscado se guarda en `sessionStorage` (`vx_cero_buscado`) y la ruta queda en `RUTA_BUSCADOR`. Un número sin CERO en la base muestra "Equipo no encontrado" (la verificación de siempre). "Sin conexión" cuando el CERO no está en ninguna toma. El punto de Sonda usa `estado_actual` de `/bloques` (último registro del período consultado). Sitio de Cloudflare: misma estructura con 010–013.
- **Archivos:** `apps/frontend/src/modules/dashboard/{jerarquiaDemo.ts,jerarquiaDemo.test.ts,ArbolEquipos.tsx,Sidebar.tsx,DashboardPage.tsx,DonutPanel.tsx,dashboard.module.css}`, `apps/frontend/src/contracts/dashboard.ts` (`linea` admite texto).
- **Pruebas:** 40/40 (Vitest), `tsc -b` y `oxlint` sin errores; revisado por el usuario en `localhost:5173` (computador y teléfono) con CEROS 10 (gris), 12 (verde), 18 (rojo) y 99 (no existe).
- **Despliegue:** frontend copiado de git (`git archive` + `rsync`), `npm ci` y `npm run build` como `vertex`; comprobado que se sirve el paquete nuevo, `/health` conectada y `/api/equipos` 401 sin sesión.
- **Para el punto 2/3:** el rojo de Sonda sumará "Cambió de estado"; el punto de color en el árbol, el estado en la casilla y el refresco cada 5 min siguen pendientes (punto 3).

## Punto 2: plan aprobado (30/11/2026) — SIGUIENTE PASO, sin empezar
Aprobado por el usuario tras corregir las reglas. Se mira **cada toma** con dos señales: **inversor** (corriente, voltaje y demás) y **sonda** (temperatura del CERO).

| Inversor | Sonda | Resultado |
|---|---|---|
| Sí | Sí (la del CERO de esa toma) | Conectado y trabajando (verde) |
| No | Sí | Conectado y **apagado** (gris), **no** es alerta |
| Sí | No (o sonda sin identificar) | **Problema**: sonda sin conectar o dañada → baliza (en la caja, firmware) y "Cambió de estado" con prioridad |
| Calla todo de repente | — | Ver orden siguiente |

Cuando una toma calla: 1) si **los demás nodos también callaron** → **corte de energía** (lista aparte, no culpa del CERO; regla E8 de F03: si al menos un CERO sigue con corriente no es corte); 2) si otros siguen y en esa toma aparece **la sonda de otro CERO** → el anterior queda **apagado** (gris), sin alerta, y el nuevo queda en esa toma (si solo llega su sonda, el nuevo también aparece apagado); 3) si no aparece ninguna sonda → **"Cambió de estado" con prioridad**; el administrador elige el motivo a mano (retirado, sonda dañada, mantenimiento, apagado, otro) con nota opcional.

**Ejemplo del usuario:** L3-C03 toma 2 tenía el CERO-003; lo desconectan y conectan el CERO-001 → CERO-003 = apagado (no alerta); CERO-001 con solo sonda = apagado; con inversor y sin sonda = baliza.

**Hora:** todo se guarda y compara en UTC (sin choque); la hora de Colombia es solo de pantalla (pendiente aparte). "Ahora" para "dejó de enviar" = **la lectura más reciente de toda la planta**, no el reloj del servidor (los datos demo terminan el 30/11 15:15; con el reloj saldrían los 20 CEROS). En la demo saldrían CERO-020 (27/11), 026 (29/11), 011 (28/11) y 010 (14/10).

**Fuera del punto 2 (depende del firmware y de la captura por toma, etapa posterior):** la baliza física y reconocer una sonda nueva en una toma por su código (ROM). Hoy ningún nodo envía por toma; el ESP32 del CERO-011 envía por CERO.

**Qué se hace ahora:**
- **Base (V013, con respaldo de `VERTEX_DEMO` antes):** tabla de "Cambió de estado" (CERO, toma, tipo, detectado en, última lectura, prioridad, estado pendiente/clasificado/cerrado, motivo, nota, **clasificado por SISTEMA o USUARIO**, usuario, fecha) y tabla de cortes de energía (inicio, fin, duración, CEROS afectados). Clave ajustable de 30 min sin datos. Procedimientos: detectar (cada 5 min), listar, clasificar. Las lecturas de inversor se atribuyen al CERO vigente en la toma (`TomaInversorHistorial`): inversor sin temperatura = sonda dañada/sin conectar; solo temperatura = apagado; todo calla = revisar vecinos.
- **CERO reemplazado:** hoy se detecta al asignar otro CERO a la toma en la consola (cierra el anterior como apagado/retirado por SISTEMA, sin alerta); con el código de sonda del nodo será automático.
- **Si el CERO vuelve a enviar:** el aviso se cierra solo (SISTEMA) y queda en el historial.
- **Backend:** temporizador cada 5 min (y al abrir la lista) + rutas solo ADMINISTRADOR (listar y clasificar), con pruebas.
- **Consola:** pestaña **"Cambios de estado"** con contador: Pendientes, Historial y Cortes; botón "Clasificar".
- **Cómo:** respaldar `VERTEX_DEMO` y restaurarlo como base de prueba temporal en el servidor; V013 solo ahí; mostrar en `localhost:5173` (túnel). Con "aprobado": aplicar en `VERTEX_DEMO`, desplegar, borrar la base de prueba, commit `F04:`, documentos al día; push solo preguntando.
- **Después, punto 3** (estado visible): sumar "Cambió de estado" al rojo de Sonda, punto por CERO en el árbol, estado en la casilla CEROS y refresco cada 5 min. Al terminar el 3, borrar las herramientas de prueba.

## Punto 2: hecho en la base de prueba (30/11/2026) — FALTA EL "APROBADO", sin commit
- **Respaldo:** `/var/opt/mssql/backup/VERTEX_DEMO-antes-V013-20261130.bak` (Express no admite `COMPRESSION`). Base de prueba **`VERTEX_PRUEBA_P2`** (restaurada de ese respaldo) con V013 aplicada. `VERTEX_DEMO` sin tocar.
- **Archivos nuevos (sin commit):** `database/migrations/V013__cambios_estado.sql` (`CambiosEstado`, `CortesEnergia`, clave `CAMBIO_ESTADO_SIN_DATOS_MIN` = 30), `database/procedures/R__sp_vx_{cambios_estado_detectar,cambios_estado_listar,cambio_estado_clasificar}.sql`, `database/scripts/10_revertir_V013.sql`; backend `src/domains/cambios-estado/` (service con temporizador de 5 min, controller, routes, `tests/cambios-estado.spec.ts`) + `app.ts`, `main.ts`, `vitest.config.mts`; frontend `modules/consola/cambios/` (`CambiosEstadoPage.tsx`, `DialogoClasificar.tsx`, `cambiosEstado.service.ts`, `useCambiosEstado.ts`) + `ConsolaPage.tsx`, `comun.tsx` (pestaña "Cambios de estado" con contador), `d4.module.css`, `planta.test.tsx`.
- **Reglas aplicadas:** "ahora" = última lectura de la planta; inversor = toda variable salvo `TEMPERATURA_MOT`/`NIVEL_BATERIA`, sonda = `TEMPERATURA_MOT`. Todo calla → `SIN_DATOS` (ALTA); inversor sin sonda → `SONDA` (ALTA); solo sonda → apagado, sin aviso. Vuelve a enviar → lo cierra el SISTEMA. Reemplazo en la toma (consola) → `REEMPLAZADO`/RETIRADO por SISTEMA, sin alerta, y cierra sus avisos. Corte = hueco de toda la planta > 30 min con ≥ 2 CEROS enviando antes. Detección ~4 s la primera vez, ~50 ms después.
- **Comprobado:** en `VERTEX_PRUEBA_P2` salen los 4 esperados (CERO-010, 011, 020, 026), 0 cortes; reemplazo y clasificación probados (deshechos). Backend 74/74, frontend 42/42, `tsc -b` y `oxlint` sin errores.
- **Para revisarlo en local:** `.env` temporal con `DB_NAME=VERTEX_PRUEBA_P2` (volver a `VERTEX_DEMO` o borrarlo al final); servidores `backend-tunel` y `frontend` de `.claude/launch.json`. El usuario debe entrar en `localhost:5173` con **su** usuario administrador (el `tok.txt` es de rol CONSULTA; hay un `tok-admin.txt` local que Claude no puede pasar al navegador).
- **Con "aprobado":** aplicar V013 + 3 procedimientos en `VERTEX_DEMO` (`sqlrun.ps1`), desplegar backend y frontend como en `OPERACION.md`, borrar `VERTEX_PRUEBA_P2`, commit `F04:`, actualizar este archivo y los `CLAUDE.md` de `database`, `apps/backend`, `apps/frontend`. Push solo preguntando.

## Pedidos nuevos del usuario (30/11/2026) — proponer plan y esperar visto bueno
1. **CEROS hasta el CERO-070** (hoy 010–029). Preguntar: ¿001–070 o 030–070? ¿Sin lecturas (el buscador los encuentra, el árbol no) o con lecturas demo? Cambia datos: respaldo antes.
2. **Dónde ver los cambios hechos** (por el sistema o por el usuario), p. ej. el cambio de sonda que hizo y no recuerda en qué CERO: está en `dbo.Auditoria` (acción de sonda) y no hay pantalla para verlo. Ofrecer buscarlo ahora en la auditoría y dejar la pantalla "Registro de cambios" para más adelante (el usuario aceptó que sea después).
3. **Verde de Encendido** claro y natural (propuesta `#4CAF50`) en todo lo que sea encendido: sector de la dona, punto de la leyenda y punto de Sonda. El punto de Sonda sigue de 8 px: borde negro exterior, separación blanca muy fina, borde negro interior y el color dentro. Afecta al sitio de Cloudflare.
- Mostrarlo en `localhost:5173` con la base de prueba, junto con el punto 2, y aprobar todo junto.

## Pedidos nuevos: hechos en la base de prueba (30/11/2026) — FALTA REVISIÓN DEL USUARIO Y "APROBADO", sin commit
- **Cambio de sonda buscado:** en `VERTEX_PRUEBA_P2`, `admin.demo` pasó la sonda del CERO-010 al CERO-029 (~6:41 p. m., motivo "daño en el cero"). En `VERTEX_DEMO` solo hay las sondas de los datos de prueba. Pantalla "Registro de cambios": para más adelante.
- **CEROS 001–070** (`database/scripts/11_ceros_001_070_demo.sql`, idempotente, azar fijo): los 20 existentes no se movieron; 10 por línea; Disponibles = 004 006 009 031 040 042 043 058 061 069 (CERO activo sin fila vigente en `TomaInversorHistorial`). Activó cajas L3-C04, L3-C05, L6-C05 (36 activas). +5.118.960 mediciones copiadas de 012…029 con desfase y factores; .mdf 1,4 → 4,2 GB; ~25 min. Los 50 nuevos sin sonda registrada. `/api/equipos` en caliente pasó de ~0,7 s a ~1,45 s: revisar `sp_vx_equipos_listar`.
- **Pantallas:** `R__sp_vx_equipos_listar.sql` devuelve también los CEROS sin toma con `disponible` (aplicado solo en P2); árbol con grupo "Disponibles" bajo Línea 6; buscador con rótulo "Buscar" y marca de agua "N.º de CERO"; Distribución con bloque "Disponibles" (`consola/distribucion/Disponibles.tsx`, `consola/useDisponibles.ts`); Encendido `#4CAF50` en dona, leyenda y Sonda (`dashboard/colores.ts`); punto de Sonda 8 px con doble borde negro y hueco blanco. Pruebas: frontend 45/45, backend 74/74, `tsc -b` y `oxlint` OK.
- **Con "aprobado" (todo junto con el punto 2):** respaldo de `VERTEX_DEMO`, aplicar V013 + procedimientos + script 11, desplegar backend y frontend, borrar `VERTEX_PRUEBA_P2`, volver `.env` a `VERTEX_DEMO`, commit `F04:`, actualizar `CLAUDE.md` de carpetas. Push solo preguntando. Afecta al sitio de Cloudflare (árbol, buscador, colores).

## Punto 2 + CEROS 001–070 + Disponibles: EN PRODUCCIÓN (30/11/2026) — commit `99a47b0`, sin push
- Corrección final del usuario: el buscador es una fila más del árbol llamada **"Buscar"** (con flechita, `conFlecha` en `ArbolGenerico.tsx`), casilla de 96 px con marca de agua **"CERO #"** (ruta `linea-de-esmaltado/buscar`).
- Respaldo previo: `/var/opt/mssql/backup/VERTEX_DEMO-antes-V013-ceros070-20261130.bak` (1,38 GiB). En `VERTEX_DEMO`: V013, 4 procedimientos y script 11 (~17 min). 70 CEROS, 10 por línea, 10 disponibles; 7.612.219 mediciones; CERO-011 intacto (754); detección: 4 SIN_DATOS (010, 011, 020, 026), 0 cortes. Base: 4,07 GiB + log 648 MB; disco libre ~20 GB.
- Backend y frontend desplegados en `vertex.sinerbyte.com` (200, `/health` conectada). `VERTEX_PRUEBA_P2` borrada. `.env` local en `VERTEX_DEMO`.
- **Pendiente (al día, 30/11/2026):** verificado por el usuario en el sitio: `/api/equipos` carga en menos de 1,5 s con 70 CEROS. Hecho: push (`60a8a52..c62ec5f`, Cloudflare se despliega desde `main`) y `CLAUDE.md` de carpetas, índice y `OPERACION.md` actualizados. El `.env` temporal de `%LOCALAPPDATA%\Temp\vertex-arbol\` apunta a la base borrada (borrar con las herramientas de prueba). Después: Registro de cambios (pantalla), acelerar `/api/equipos`, punto 3.

## Punto 3: refresco cada 5 min (01/12/2026) — HECHO Y DESPLEGADO, commit `fe28ffd`, sin push
- **Qué hace:** cada 5 min, con la pestaña visible, el dashboard vuelve a pedir la lista de equipos (árbol), los bloques (dona, Sonda, estado y tabla), la tendencia (Resumen y Detalle) y la batería, sin recargar ni parpadear: conserva el CERO, el período y el ciclo elegido. En segundo plano se pausa; al volver, si ya pasaron 5 min, se actualiza al instante. Si una actualización falla quedan los datos anteriores (sin error).
- **"Actualizado hh:mm"** (hora del navegador) en gris tenue, como marca de agua: a la derecha del título "Resumen operativo" en el computador y en una línea sobre las tarjetas en el teléfono. Si deja de avanzar, el refresco no está llegando. En el sitio de Cloudflare (modo demo, datos fijos) no aparece.
- **Archivos:** `apps/frontend/src/modules/dashboard/{useRefresco.ts (nuevo), useRefresco.test.ts (nuevo), useBackend.ts (parámetro `refresco`: recarga silenciosa), DashboardPage.tsx, dashboard.module.css}`. La selección de ciclo ahora se guarda por CERO y período (antes por la lista de ciclos), para no volver a "Todo" en cada refresco.
- **Pruebas:** frontend 49/49 (Vitest), `tsc -b` y `oxlint` sin errores; revisado y aprobado por el usuario en `localhost:5173`.
- **Despliegue:** frontend copiado de git (`git archive` + `rsync`), `npm ci` y `npm run build` como `vertex`; comprobado paquete nuevo servido, `/health` conectada, `/api/equipos` 401 sin sesión.
- **Herramientas de prueba borradas:** `%LOCALAPPDATA%\Temp\vertex-arbol\` (`.env`, tokens, `sqlrun.ps1`), túnel SSH del puerto 14330 cerrado y `.claude/launch.json` de vuelta a la versión de git (sin `backend-tunel`). Para otra revisión local con la base habrá que rehacerlas.
- **Pendiente:** push (afecta al sitio de Cloudflare: refresco del dashboard), `CLAUDE.md` de `apps/frontend` (con aprobación), pantalla "Registro de cambios" y el punto 4 (investigación de ubicación, conversación aparte).

## Registro de cambios (pantalla de auditoría): plan acordado el 01/12/2026 — HECHO Y DESPLEGADO (ver la sección final)
- **Qué es:** pestaña **"Registro de cambios"** en la consola, **solo ADMINISTRADOR** (nunca en demo ni en Cloudflare), para ver todo lo que hicieron el sistema o los usuarios. Ejemplo: el cambio de sonda que el usuario hizo y no recuerda en qué CERO.
- **Fuentes (decisión del usuario):** 1) `dbo.Auditoria` completa (V004: `usuario_id`, `username`, `fecha` UTC, `accion`, `entidad`, `entidad_id`, `resultado` EXITO/FALLO/DENEGADO, `contexto_bd`, `valor_anterior`/`valor_nuevo` JSON, `detalle`), **incluidos ingresos al sistema y contraseñas fallidas** (se muestran, con filtro para ocultarlos); 2) **clasificaciones de `dbo.CambiosEstado`** (V013: quién eligió el motivo, SISTEMA o USUARIO, y cuándo), unidas en la misma lista. Hoy escriben en `Auditoria`: `sp_vx_sonda_{registrar,asignar,desasignar,baja}`, `sp_vx_planta_auditar`, `sp_vx_opcion_captura_cambiar`, `sp_vx_usuario_crear`, `sp_vx_password_*`, `sp_vx_login_registrar_resultado`, `sp_vx_actor_admin_verificar`, `sp_vx_registrar_intervencion`, `sp_vx_modificar_medicion_demo`, `sp_vx_restablecer_demo`.
- **Importancia:** el usuario la considera una tabla **muy importante**: de ella saldrán **gráficas y estadísticas** más adelante. Diseñar el procedimiento y la ruta para que sirvan a esas gráficas (categoría de acción estable, fecha UTC, usuario, CERO/caja, resultado; paginado y filtros por rango). Las gráficas **no** van ahora: son una fase aparte (ver abajo).
- **Base:** procedimiento nuevo de solo lectura `sp_vx_auditoria_listar` (filtros: desde/hasta, usuario, categoría de acción, CERO, resultado, incluir ingresos; paginado; orden por fecha descendente) y, si conviene, índice sobre `Auditoria(fecha)`. Sin cambio de tablas → sin respaldo; si se añade índice, respaldo antes. Prueba: copia del procedimiento con otro nombre en `VERTEX_DEMO` (o base de prueba), borrada al terminar.
- **Backend:** `GET /api/admin/auditoria` (solo ADMINISTRADOR) en su dominio, con pruebas.
- **Frontend:** pestaña en la consola: tabla Fecha (hora de Colombia en pantalla si se decide) · Usuario (o "Sistema") · Acción en palabras simples ("Asignó sonda", "Ingresó", "Contraseña fallida", "Clasificó cambio de estado"…) · CERO/caja · Resultado; filtros arriba (fechas, usuario, tipo de acción, casilla "CERO #", ocultar ingresos); al tocar una fila, el antes → después legible. Con pruebas.
- **Agentes (pedido del usuario: los 2–3 más idóneos):** agente de **datos/SQL** (procedimiento, índice, rendimiento), agente de **interfaz** (pestaña, tabla, filtros, detalle) y, si hace falta, uno de **backend** (ruta y pruebas). Modelo Sonnet 5.5; la conversación principal en Opus 5.5 revisa, prueba y despliega.
- **Cómo:** mostrar en `localhost:5173` (rehacer túnel, `.env` temporal fuera del repo y `backend-tunel` en `.claude/launch.json`; se borraron el 01/12), con "aprobado" aplicar en `VERTEX_DEMO`, desplegar backend y frontend como en `OPERACION.md`, commit `F04:`, documentos al día; push solo preguntando. Al terminar, borrar de nuevo las herramientas de prueba.
- **Contexto del usuario:** `VERTEX_DEMO` es demo; cuando haya al menos un mes de datos reales del prototipo se borrará para dejar el espacio a los datos reales. No preocuparse por el volumen de la auditoría demo.
- **Para más adelante (fase aparte, no mezclar):** gráficas y estadísticas en cada tabla (CEROS, corriente, producción, auditoría…). El usuario revisará al final qué procedimientos faltan.

## Registro de cambios y producción: investigación del 01/12/2026 — EN CURSO, sin commit
- Todo está en `investigacion_01dic/` (solo documentos y bocetos; no se tocó base, backend ni frontend). Requisitos del usuario: `00_requisitos.md` (A Registro de cambios, B Programa de producción, C regla Manual/Automático, D catálogo de productos).
- **Registro de cambios:** 5 bocetos independientes R1–R5 (`bocetos_registro/`, comparación en `CUADRO.md`). El usuario eligió **R2 con cambios → `R6.html`**: botones de área arriba; en todas las áreas solo Desde, Hasta y "Limpiar filtros"; contadores sobre la tabla; fecha del día fija arriba al bajar (como R1); al abrir el detalle pide la clave (regla en `CLAVE_DETALLE.md`, 3 agentes coinciden: 10 min renovables con tope de 30, `DETALLE_VISTO` por fila con `jti`). Falta: visto bueno del usuario a la imagen de R6 y luego construirlo (procedimiento, ruta, pestaña, columnas origen/motivo/area/categoria en Auditoria).
- **Producción:** 5 estudios E1–E5 con boceto cada uno (`estudio_produccion/`, cuadro con 17 preguntas pendientes en `CUADRO.md`). Coinciden: tablas propias unidas por línea y fechas, Excel con vista previa, selector por valor con atajo por página, nota obligatoria. El usuario tiene modificaciones que dar ("pasamos al estudio de producción").
- **Productos:** 53 de Cerámicas Italia en `productos/CONSOLIDADO.md` (43 confirmados por 2–3 búsquedas).
- **Avance del boceto (01/12, tarde):** R6 corregido con el usuario: estilo de tabla de R1 (encabezado azul petróleo, franja de fecha azul clara fija, fila bajo el cursor azul tenue); áreas cada una en su recuadro; Desde/Hasta/Limpiar sin recuadro blanco, sobre la cuadrícula, con etiquetas en mayúsculas pequeñas mono color petróleo (gustó). Luego pidió: nombre de área y de contadores fuera del recuadro (mismo estilo de letra) y solo el número dentro; subtítulo "Todo lo que se modificó en el sistema, por una persona o en automático."; quitar "(boceto R6)". 3 agentes de estética hicieron **R7a, R7b, R7c** (casi iguales; R7b pone el subtítulo al frente del título, R7a y R7c debajo). **Falta: que el usuario elija entre R7a/b/c y apruebe; después, construir la pantalla** y pasar al estudio de producción (el usuario tiene modificaciones).
- **Boceto vigente: `bocetos_registro/R8.html`** (01/12, noche; reemplaza R6/R7): título "Registro de cambios" con los botones de área al frente (Todo, Seguridad, Planta, Ajustes, Producción, Mantenimiento; pequeños); subtítulo "Todo lo que se modificó en el sistema, por una persona o en automático."; fila DESDE/HASTA/Limpiar filtros sobre la cuadrícula (etiquetas mono mayúsculas color petróleo); debajo, alineados por columnas: Manuales + Cambios (bajo Desde), Fallos o negados (bajo Hasta, a la derecha), Automáticos (bajo Limpiar filtros); tabla con estilo de R1 y clave para ver el detalle. El usuario va afinando la estética a mano: **antes de cada cambio, decir qué se entendió y luego hacerlo**.
- **R8 APROBADO por el usuario (01/12/2026, noche).** Sin clave: el Registro de cambios es solo de lectura; al tocar una fila el detalle se abre directo. La regla de clave (`CLAVE_DETALLE.md`) queda para el próximo formulario, el que modifica (no borrar). **Siguiente paso: construir la pantalla según R8** (procedimiento `sp_vx_auditoria_listar`, migración con origen/motivo/area/categoria en `Auditoria` con respaldo, `GET /api/admin/auditoria`, pestaña en `apps/frontend/src/modules/consola/`), mostrar en `localhost:5173`, "aprobado", aplicar en VERTEX_DEMO, desplegar, commit. Después, el estudio de producción (el usuario tiene modificaciones a E1–E5).
- Para ver los bocetos: configuración `bocetos` en `.claude/launch.json` (servidor `servir.js` del scratchpad, puerto 5190); quitarla al terminar.
- Regla nueva del usuario (memoria): toda investigación con ≥3 agentes independientes, sin enfoque asignado.

## Registro de cambios: HECHO Y DESPLEGADO (01/12/2026, commit `5759716`, sin push)
- **Pantalla (R8, sin clave):** pestaña "Registro de cambios" de la consola, solo ADMINISTRADOR, nunca en demo. Botones de área (Todo, Seguridad, Planta, Ajustes, Producción, Mantenimiento) con su número, DESDE/HASTA/Limpiar filtros, contadores (Manuales, Cambios, Fallos o negados, Automáticos), tabla con encabezado y día fijos, "Mostrar 25 más" y detalle antes → después al tocar la fila. Horas de Colombia en pantalla; UTC en la base.
  - Diferencias con R8: los números de las áreas responden a las fechas; el día de la semana es el real; "Quién" sin usuario dice "Sistema" si fue automático y "Desconocido" si fue una persona (usuario que no existe); no se refresca sola cada 5 min.
- **Base (V014, aplicada en `VERTEX_DEMO`; respaldo previo `/var/opt/mssql/backup/VERTEX_DEMO-antes-V014-20261201.bak`):** columnas `origen` (MANUAL/AUTOMATICO), `motivo`, `area` (SEG/PLA/AJU/PRO/MAN) y `categoria` en `Auditoria`; catálogo `AuditoriaAcciones` (acción → categoría, área, origen); trigger `TR_Auditoria_clasificar` que las llena al insertar (no se tocaron los procedimientos que escriben, salvo `sp_vx_planta_auditar`, que ahora guarda también `motivo`). 451 filas rellenadas, 0 sin categoría. Revertir: `database/scripts/12_revertir_V014.sql` (antes, volver a la versión anterior de `R__sp_vx_planta_auditar.sql`).
  - `sp_vx_auditoria_listar`: une `Auditoria` con las clasificaciones de `CambiosEstado` hechas por SISTEMA (las del usuario ya están en `Auditoria`); filtros desde/hasta, área, usuario, categoría, CERO, resultado e ingresos; paginado; devuelve filas, contadores y conteo por área. Pensado para las gráficas futuras.
  - Áreas Ajustes y Producción sin acciones todavía (salen en 0).
- **Backend:** dominio `apps/backend/src/domains/auditoria/`, `GET /api/admin/auditoria` (solo ADMINISTRADOR; días de Colombia → UTC; 400 con mensajes en español).
- **Dashboard (pedido del usuario en la revisión):** para el ADMINISTRADOR, arriba del contenido va la barra azul de la consola sin logo (Dashboard activo, Distribución, Cambios de estado con su contador, Registro de cambios) y el fondo de cuadrícula; el menú azul de la izquierda conserva su logo grande. Se quitó el botón "Consola" (computador y teléfono). En el teléfono, bajo la cabecera del dashboard, las pestañas de la consola. Otros roles y modo demo sin cambios. Archivos: `consola/BarraConsola.tsx`, `comun.tsx` (`dashboard`, `sinLogo`), `ConsolaPage.tsx` (`seccionInicial`), `App.tsx`, `dashboard/DashboardPage.tsx`, `dashboard.module.css`.
- **Pruebas:** backend 88/88, frontend 62/62 (Vitest), `tsc` y `oxlint` sin errores; revisado y aprobado por el usuario en `localhost:5173`. La prueba "Esc cierra solo el diálogo de encima" (`planta.test.tsx`) falla a veces con todas juntas; sola pasa.
- **Despliegue:** `git archive` + `rsync`, `npm ci` y `npm run build` como `vertex`, `systemctl restart vertex`; `/health` conectada, `/api/admin/auditoria` 401 sin sesión, paquete nuevo servido.
- **Limpieza:** borrados la copia `VERTEX_PRUEBA_AUD`, el túnel, `%LOCALAPPDATA%\Temp\vertex-arbol\` (`.env`, token, `sqlrun.sh`) y, de `.claude/launch.json`, `backend-tunel` y `bocetos` (vuelve a la versión de git).
- **Pendiente:** push (afecta a Cloudflare solo en código: el dashboard demo no cambia), `CLAUDE.md` (con aprobación), el estudio de producción (E1–E5, el usuario tiene modificaciones; conversación aparte) y el punto 4 (ubicación).


## Programa de producción: boceto E6c APROBADO (02/12/2026) — SIGUIENTE PASO: construir
- El usuario eligió E3 como base y, con cambios, **E6c** (`investigacion_01dic/estudio_produccion/E6c.html`). E6a y E6b quedan de referencia. **Todos los requisitos y ajustes están en `estudio_produccion/E6_requisitos.md`** (leerlo completo antes de planear).
- Resumen: lotes con código único (tabla `Lotes`) y tramos inalterables (tabla de tramos); estados PROGRAMADO / EN PROCESO / DETENIDO / TERMINADO / CANCELADO; Iniciar, Detener, Reanudar, Finalizar y Cancelar con clave + nota (≥10); hora real = primer paquete del ESP32 de la línea después del clic (se guarda también la hora del clic); rol nuevo **Supervisor**; Excel con producto, formato, línea, inicio y fin programados y m² programados; detalle con tabla de CEROS por caja (piezas, m², pérdida, obstruido s/pieza, horas, A·h; piezas y m² = promedio de cajas); m² 1ª/2ª/rotura digitados sin clave; sensor de piezas por caja (conteo + tiempo obstruido) con umbral regulable de cambio de formato.
- **Orden acordado:** se construye en local contra `VERTEX_PRUEBA` (herramientas en `%USERPROFILE%\.vertex\pruebas\`, `backend-tunel` y `bocetos` en `.claude/launch.json`), el usuario lo revisa en `localhost:5173` y solo con su "aprobado" se aplica en `VERTEX_DEMO` (respaldo antes) y se despliega. Sin push hasta que el usuario lo pida.
- **02/12/2026: diseño técnico ACORDADO, construcción SIN EMPEZAR.** Todo está en `estudio_produccion/E6_diseno_tecnico.md`: leerlo completo y no repetir los estudios. Hasta ahora no se ha tocado código ni la base. Orden de trabajo:
  1. V015 en `VERTEX_PRUEBA`.
  2. Procedimientos.
  3. Backend `/api/produccion`.
  4. Pestaña en la consola.
  5. Revisión del usuario en `localhost:5173`.
  6. Con su "aprobado": commit `F04:`, respaldo, `VERTEX_DEMO` y despliegue.
  
  La puerta del administrador (TOTP) va después. Al terminar, decirle al usuario que las tablas de producción NO existían (él creía que sí).
- **02/12/2026: CONSTRUIDO en local, SIN commit, esperando revisión del usuario.** Hecho y probado contra `VERTEX_PRUEBA`:
  - Base de datos: `V015__produccion.sql` y su reversa `13_revertir_V015.sql` (probada dos veces y reaplicada); 13 procedimientos y funciones `R__*produccion*` más `R__sp_vx_actor_produccion_verificar.sql`; pruebas en `database/tests/V015_produccion_pruebas.sql` (36 de 36 OK, solo para PRUEBA). Los datos de prueba quedan para la revisión: LT-00001 a LT-00006, uno por cada estado.
  - Backend: `apps/backend/src/domains/produccion/` con 22 pruebas. Cambios en `app.ts`, `main.ts` (confirmador de horas cada 5 min), `vitest.config.mts` y `captura.controller.ts` (5 variables nuevas).
  - Frontend: `apps/frontend/src/modules/consola/produccion/` con 5 pruebas. Pestaña "Producción" añadida en `comun.tsx`, `ConsolaPage.tsx`, `BarraConsola.tsx`, `registro/textos.ts` y `planta.test.tsx`.
  - Siguiente paso: el usuario revisa en `localhost:5173` (Consola → Producción) con `backend-tunel`. Si responde "aprobado": commit `F04:` sin push, respaldo de `VERTEX_DEMO`, aplicar allí V015 y los procedimientos (no las pruebas) y desplegar.
- **02/12/2026: AJUSTES APROBADOS tras la primera revisión (SIN empezar; aún sin commit de lo anterior).** Plan aprobado por el usuario:
  1. **Fila de resumen del tramo** (en el detalle del lote, arriba de cada tramo, una sola línea): Formato 60×60 · Obstruido 1,22 s/pieza · Piezas (sensor) 8.462 · m² según sensor 3.046 · Horas 189,5 · Corriente 1.010,6 A·h.
  2. **Piezas descendentes de caja en caja** (caja 1 = la más cercana a la prensa): corregir la simulación de `database/tests/V015_produccion_pruebas.sql` (solo PRUEBA) para que nunca suban; con datos reales, si una caja cuenta más que la anterior, mostrarlo en otro color como "aumento anómalo" sin ocultar el número. La pérdida en amarillo y la caja con un solo CERO con sensor están bien.
  3. **m² + cierre en una sola acción:** se digitan m² de primera, segunda y rotura → "Guardar" → tres opciones: **Cerrar lote** (FINALIZAR → TERMINADO), **Pausar lote** (DETENER → DETENIDO) y **Cancelar** (cierra la ventana sin grabar nada; NO cancela el lote). Cerrar o Pausar piden **clave + nota** y graban m² y cambio de estado en una sola transacción (todo o nada). No se pueden dejar m² en un tramo abierto sin cerrarlo: `sp_vx_produccion_m2_guardar` rechaza tramos abiertos; `sp_vx_produccion_lote_accion` recibe los m² opcionales con FINALIZAR/DETENER. La ruta `POST /api/produccion/lotes/:id/accion` acepta los m². En la **tabla principal**, los lotes DETENIDO muestran botón **Reanudar** en su fila (clave + nota). Hoy "Guardar m²" pedía clave y no guardaba: diagnosticar de paso.
  4. **Modo claro / oscuro a elección del usuario** en cada pantalla (la consola hoy no tiene selector; Producción quedó solo en oscuro). Decisión de diseño nueva → estudio con **3 agentes independientes (Sonnet)**: dónde va el selector, si aplica a toda la consola, cómo se guarda (ojo: `logout()` borra las claves `vx_` de localStorage) y la paleta clara. Presentar coincidencias al usuario antes de implementar.
  5. Pruebas (base, backend, frontend) y revisión del usuario en `localhost:5173` con `backend-tunel` (herramientas en `%USERPROFILE%\.vertex\pruebas\`). Sin commit hasta su "aprobado".
- Pendientes ligados: firmware y migración del sensor de piezas (cálculo en `E6_requisitos.md` §8c; estudio con ≥3 agentes), frecuencia (Hz) de la banda por línea, pantalla del administrador para borrar errores de tramos, guardado local del clic si el servidor cae.
- **02/12/2026: AJUSTES 1–3 HECHOS en local (SIN commit), ajuste 4 en estudio (falta el visto bueno del usuario).**
  - **Diagnóstico de "Guardar m²":** la base sí guardaba (tramos 3 y 4 tenían m²). Fallaba la pantalla: tras guardar, el formulario saltaba al tramo anterior sin m², con las casillas vacías, y parecía que no se había guardado. El objetivo ahora es solo el último tramo.
  - **m² + cierre:** `sp_vx_produccion_lote_accion` recibe `@m2_primera/@m2_segunda/@m2_rotura` opcionales (los tres o ninguno, solo con DETENER/FINALIZAR, 50400; tramo con m², 50409) y graba m² y estado en una transacción; devuelve `m2_tramo_id`. `sp_vx_produccion_m2_guardar` rechaza tramos abiertos (50409). La ruta `POST /api/produccion/lotes/:id/accion` acepta los m² y los valida antes de pedir la clave. En la pantalla, EN PROCESO ya no tiene botones Detener/Finalizar: se digitan los m², «Guardar» → Cerrar lote / Pausar lote / Cancelar (no graba). DETENIDO sin m²: Cerrar lote o «Solo guardar m² (sigue detenido)». TERMINADO sin m²: «Guardar m²». Los lotes DETENIDO tienen «Reanudar» en su fila (clave + nota).
  - **Resumen del tramo:** una línea arriba de cada tramo (`ResumenTramo` en `DetalleLote.tsx`, clase `.res`); quitadas las dos líneas `.mini`.
  - **Piezas:** la simulación de `V015_produccion_pruebas.sql` usa la misma hora de paquete en todas las cajas de la línea y una pérdida que solo crece con la posición; prueba nueva «las piezas no suben». En la tabla de CEROS, `aumentosAnomalos()` marca en violeta (`.anom`, `title="aumento anómalo"`, ▲) la caja que cuenta más que la anterior.
  - **Pruebas:** base 42 de 42 OK en `VERTEX_PRUEBA` (procedimientos aplicados); backend 112 de 112 (24 de producción); frontend 69 de 69 (7 de producción).
  - **Modo claro/oscuro (estudio con 3 agentes Sonnet), coincidencias:** la consola D4 y el dashboard ya son claros; solo Producción es oscura. Interruptor sol/luna en `Cabecera` de `comun.tsx`, a la izquierda del usuario o salir (en el celular, dentro del menú). Clave de localStorage **sin** el prefijo `vx_` (p. ej. `tema_vertex`), para que `logout()` no la borre, con try/catch. Paleta clara: fondo `#EEF2F6`, superficie `#FFFFFF`, borde `#CBD5DF`, texto `#0D2B38`, secundario `#4A6272`, acento `#0F7F74`, verde `#1B7F4B`, ámbar `#9A6700`, rojo `#B3261E` (los de `registro.module.css`). Técnica: atributo `data-tema` en `.prod` y `.capa` que redefine sus variables (`--bg --pn …`), sin tocar las `--vx-*`. Fase 1 solo Producción; consola y dashboard oscuros, después (son grandes). Diferencias: el valor por defecto (oscuro, como se aprobó, o `prefers-color-scheme`) y si el botón aparece también en la barra del dashboard. **Decisión del usuario (02/12/2026): inicia en modo claro y después según la escogencia del usuario.**
- **02/12/2026: MODO CLARO/OSCURO HECHO en local (SIN commit).** `consola/tema.ts` (`useTema`, `guardarTema`, clave `tema_vertex` sin prefijo `vx_`, claro por defecto, try/catch); `SelectorTema` (sol/luna) en `comun.tsx`, a la izquierda del rol en `Cabecera` y en el menú del celular, visible solo en la pestaña Producción (fase 1); `ProduccionPage` pone `data-tema` en `.prod`; bloque claro al final de `produccion.module.css` (variables, cuadrícula, etiquetas de estado, avisos, toast, fondos de las ventanas). Pruebas nuevas `consola/tema.test.tsx` (3). Frontend 72 de 72 en la suite completa; `planta.test.tsx` «Esc cierra solo el diálogo de encima» falla a veces corrido solo (intermitente, ajeno a este cambio). Falta: revisión del usuario en `localhost:5173` (el `backend-tunel` del puerto 3000 respondía `db: sin conexión`: reabrir el túnel). Fase 2 posible: consola D4 y dashboard en oscuro.
- **02/12/2026: resumen del tramo como pie de página** (pedido del usuario): `ResumenTramo` va al final de cada tramo, sin recuadro (solo una línea divisoria arriba, letra de 12 px).
- **02/12/2026: diseño de la tabla de CEROS del tramo** (pedido del usuario): clases `.tcw`/`.tc` en `produccion.module.css`; encabezado con tono del acento y línea inferior, mayúsculas pequeñas; cajas alternas con fondo distinto (`.gA`/`.gB`) y línea entre cajas; la caja repetida en gris tenue; CERO como etiqueta; cifras tabulares; fila de total con tono y línea del acento. Revisado en claro y oscuro.
- **02/12/2026: barra superior clavada arriba en todas las pantallas** (pedido del usuario): al final de `consola/d4.module.css`, `.top` y `.ptop` con `position: sticky; top: 0`, `.ptabs` a 52 px; en el dashboard se fija el contenedor `.root.soloBarra` debajo de la cabecera móvil (`top: var(--vx-header-height, 0px)`), que ya era sticky. En el computador el dashboard ocupa 100vh y la barra ya quedaba visible. Probado en Producción, Distribución y el dashboard (computador y celular).
  - Corrección: en el computador, el `top` de la cabecera móvil empujaba la barra del dashboard hacia abajo y dejaba una franja con cuadrícula encima; ahora ese desplazamiento solo vale en el celular vertical (media query al final de `d4.module.css`).
