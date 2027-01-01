# VERTEX · Operación: servidor, demo, variables y comandos

> Movido desde el `CLAUDE.md` raíz el 28/11/2026. Se lee cuando hay que desplegar, arrancar el entorno o tocar el servidor.

## Servidor de producción (Hetzner, desde el 12/11/2026)
- **`https://vertex.sinerbyte.com` es VERTEX completo** (login real, backend y SQL Server con `VERTEX_DEMO`), en el servidor Hetzner `servidor-sinerbyte` (CX23: 2 núcleos x86, 4 GB + 2 GB de swap, Helsinki, Ubuntu 24.04), compartido con Synerbot. La IP y el acceso SSH están en la memoria local de Claude (`servidor-hetzner-acceso`), no en el repositorio. Instalado en la conv. 42 del proyecto Synerbot.
- **SQL Server 2025 Express** (17.0, gratis; **límite operativo de 10 GB por base**, fijado por el servidor, decisión del usuario del 03/12/2026, no un tope del producto; ~1,4 GB de buffer): `memory.memorylimitmb` = 1800, solo escucha en `127.0.0.1:1433`. Contraseña de `sa` en `/root/.vertex-sql-sa` (solo root; no mostrarla). Herramientas en `/opt/mssql-tools18/bin/sqlcmd` (usar `-C`).
- Bases restauradas desde copias del PC (12/11/2026): `VERTEX_DEMO` (654.470 mediciones, 13/07–14/10/2026) y `VERTEX_REAL` (vacía), nivel de compatibilidad 160, dueño `sa`. Logins `app_demo_user`, `app_real_user` y `vertex_seed_user` con el mismo SID y contraseña que en el PC.
- Código en `/opt/vertex/apps/{backend,frontend}` (usuario de sistema `vertex`):
  - Servicio `vertex` (systemd): `node --env-file=.env dist/main.js`, puerto **3010** (`PORT` en `.env`; el 3000 es de Synerbot), `MemoryMax=400M`.
  - `.env` del servidor: el del PC con `DB_SERVER=127.0.0.1`, `CORS_ORIGIN=https://vertex.sinerbyte.com`, `PORT=3010` y un `JWT_SECRET` propio. Para pasar a datos reales: `DB_NAME=VERTEX_REAL` y `DB_USER=app_real_user` (+ su contraseña) y `systemctl restart vertex`.
  - Frontend compilado con `VITE_API_URL=https://vertex.sinerbyte.com` y `VITE_DEMO_MODE=false`, servido por **nginx** en `127.0.0.1:3011` (`/etc/nginx/sites-available/vertex`), que también reenvía `/api/` y `/health` al 3010 y pasa la IP real (`CF-Connecting-IP` → `X-Forwarded-For`).
  - Registro de tiempos por petición: `/var/log/nginx/vertex-tiempos.log` (`total=` y `backend=` en segundos).
  - Actualizar: copiar el código (sin `node_modules`, `dist` ni `.env`), `npm ci` y `npm run build` como usuario `vertex`, y `systemctl restart vertex`.
- **Túnel de Cloudflare propio** `vertex` (separado del de Synerbot): `/opt/vertex/tunel.yml`, servicio `vertex-tunel`, CNAME `vertex.sinerbyte.com`. Reiniciarlo no afecta al bot.
- Código para el servidor (en GitHub desde el 18/11/2026): `apps/backend/src/main.ts` lee `PORT` (3000 por defecto) y `HOST` (`0.0.0.0` por defecto; en el servidor `HOST=127.0.0.1`, solo nginx llega a la API), y `apps/backend/src/app.ts` usa `trust proxy = loopback`, para que el bloqueo por IP vea la IP del visitante y no la de nginx.
- **Velocidad medida el 12/11/2026** (registro de nginx, `bloques` = `sp_vx_resumen_estados`): 7 d 2,0 s, 15 d 2,5 s, 30 d 3,1 s, Todo 6,3 s; `mediciones` 0,1–0,8 s. El servidor calcula ~2× más lento que el portátil en los períodos cortos. El tablero pide equipo → mediciones → bloques en serie (~3,5–7 s percibidos). No hay calentamiento en el servidor (solo existe en `start-vertex.ps1`).
- **Caché de estados (en desarrollo, V008):** el estado de cada registro solo depende de la historia desde el último mantenimiento, no del período: los bloques se calculan una vez y `sp_vx_resumen_estados_cache` solo recorta y suma. Falta aplicarla, comprobarla con `npm run comparar:estados` (resultados idénticos) y que la API la use; también que el tablero pida en paralelo.
- **24/11/2026:** desplegados V010, sus procedimientos y el backend del repositorio (con `/api/captura/lotes` y `/bateria`; antes el servidor tenía el backend anterior a la batería). Respaldos previos: `/opt/vertex/respaldo-backend-20261124-0957.tgz` y `/var/opt/mssql/backup/VERTEX_DEMO-antes-V010-20261124-0957.bak`. El ESP32 envía a `https://vertex.sinerbyte.com` y sus lecturas del CERO-011 quedan en `VERTEX_DEMO`.
- **24/11/2026 (commit `3835322`):** desplegado el complemento PRUEBA-CERO011 (backend y frontend). Respaldo previo: `/opt/vertex/respaldo-app-20261124-1039.tgz`. **El frontend del servidor es anterior al del repositorio** (sin panel de batería): se le aplicó solo este cambio; al desplegar el frontend completo aparecerá la batería.
- **25/11/2026: el servidor es la única copia viva de las bases.** Su `VERTEX_DEMO` tenía 654.712 mediciones (las 654.470 originales, CERO-011 y las lecturas del ESP32).
- **30/11/2026 (F04, Etapa 2):** desplegados backend y frontend de la Etapa 2 (consola de administrador) copiando el código de git (`git archive` + `rsync` sin `.env`, `node_modules` ni `dist`), `npm ci` y `npm run build` como `vertex`, y `systemctl restart vertex`. Respaldo previo: `/opt/vertex/respaldo-app-20261130-etapa2.tgz`. No hace falta push para actualizar el servidor. Se borró `VERTEX_ENSAYO` y sus `.bak`; quedan `VERTEX_DEMO-antes-V010-20261124-0957.bak` y `VERTEX_DEMO-antes-etapa2-20261130.bak`.

- **30/11/2026 (F04, árbol con los CEROS reales, commit `4f76f34`):** desplegado igual que la Etapa 2, sin copia previa del código (regla nueva: git guarda cada versión; la base se respalda solo si cambian tablas o datos). `sp_vx_equipos_listar` aplicado antes en `VERTEX_DEMO`. Comprobado: `/health` conectada, `GET /api/equipos` 401 sin sesión, frontend nuevo servido.
- **30/11/2026 (F04, punto 1: buscador de CEROS y Sonda en la dona, commit `b1cbe66`):** solo frontend, desplegado igual (`git archive` de `apps/frontend` + `rsync`, `npm ci`, `npm run build` como `vertex`). Comprobado: paquete nuevo servido, `/health` conectada.
- **30/11/2026 (F04, punto 2 y 70 CEROS, commits `99a47b0` y `c62ec5f`):** respaldo previo `/var/opt/mssql/backup/VERTEX_DEMO-antes-V013-ceros070-20261130.bak`; en `VERTEX_DEMO` se aplicaron V013, 4 procedimientos y `scripts/11_ceros_001_070_demo.sql` (~17 min; 7.612.219 mediciones; base 4,07 GiB + log 648 MB). Backend y frontend desplegados como siempre; luego solo el frontend (`c62ec5f`). `VERTEX_PRUEBA_P2` borrada y `.env` local de vuelta a `VERTEX_DEMO`. Push hecho (`60a8a52..c62ec5f`): Cloudflare se actualiza desde `main`.
- **01/12/2026 (F04, Registro de cambios, commit `5759716`):** respaldo previo `/var/opt/mssql/backup/VERTEX_DEMO-antes-V014-20261201.bak`; en `VERTEX_DEMO` se aplicaron V014, `sp_vx_planta_auditar` y `sp_vx_auditoria_listar`. Backend y frontend desplegados como siempre. La prueba se hizo en una copia restaurada (`VERTEX_PRUEBA_AUD`, ya borrada). SQL Server Express no admite `BACKUP ... WITH COMPRESSION`.
- **02/12/2026 (F04, Programa de producción, commit `3c2c4a9`):** respaldo previo `/var/opt/mssql/backup/VERTEX_DEMO-antes-V015-20261202.bak`; en `VERTEX_DEMO` se aplicaron V015 y 12 procedimientos/funciones de producción (`fn_vx_produccion_tramo_ceros` primero). Backend y frontend desplegados como siempre. Sin push.
- **02/12/2026 (F04, ajustes de Producción):** en `VERTEX_DEMO` se aplicaron `sp_vx_produccion_lote_accion` y `sp_vx_produccion_lote_detalle`, sin respaldo (solo procedimientos). Backend y frontend desplegados como siempre. Sin push. Ese día se borraron 5 `.bak` viejos de `/var/opt/mssql/backup/` (disco de 37 GB: del 83 % al 62 %); queda `VERTEX_DEMO-antes-V015-20261202.bak`.
- **02/12/2026 (F04, Etapa 5):** con el «sí» del usuario, `GRANT VIEW SERVER PERFORMANCE STATE TO [app_demo_user]` (permiso de servidor, solo lectura; vale para `VERTEX_DEMO` y `VERTEX_PRUEBA`) para que `sp_vx_espacio_obtener` lea el disco con `sys.dm_os_volume_stats`. Al pasar a datos reales hay que dárselo también a `app_real_user`.
- **02/12/2026 (F04, Etapa 5: retención y espacio):** respaldo previo `/var/opt/mssql/backup/VERTEX_DEMO-antes-V016-20261202.bak` (4,2 GB); en `VERTEX_DEMO` se aplicaron V016 y 6 archivos de procedimientos (`sp_vx_espacio_obtener` primero). Umbral de purga en «nunca». Backend y frontend desplegados como siempre; al arrancar, la tarea diaria compila el mes anterior y genera sus 6 gráficas. Sin push.
- **03/12/2026, caída de SQL Server:** el servicio `mssql-server` cayó a las 06:31 y no volvió a arrancar ("Unable to set persistent hive root", errno 13). Causa: `/var/opt/mssql/.system/system/lsa.hiv` y `security.hiv` pertenecían a `root` desde el 29/11 (algo ejecutó SQL Server o `mssql-conf` como root); mientras no se reinició, funcionó. Arreglo (19:14, con el «sí» del usuario): `chown mssql:mssql` de los dos archivos, `systemctl reset-failed` y `start`. Las tres bases quedaron ONLINE sin pérdida de datos. **Regla:** nunca ejecutar `sqlservr` ni `mssql-conf` como root; tras tocar `/var/opt/mssql`, revisar con `find /var/opt/mssql ! -user mssql`.
- **03/12/2026 (F04 aprobada, commit `cfbd3c4`):** desplegado solo el frontend (recuadro en «L» en todas las pestañas de la consola); backend y base sin cambios desde `c0dc07a`. `git archive` de `apps/frontend` + `rsync --delete` sin `node_modules`, `dist` ni `.env*`, `npm ci` y `npm run build` como `vertex`, `systemctl restart vertex`. Comprobado: paquete `index-CLBLySAq.js` servido y `/health` con la base conectada.

- **17/12/2026 (F07, bloque 4, commit `185e64f`):** subido el `.bak` de `VERTEX_V2` por `scp` y restaurado; backend y frontend desplegados como siempre.
  Nombres: la demo vieja es `VERTEX_PRUEBA_124` y la nueva (modelo v2) es `VERTEX_DEMO` (archivos `VERTEX_V2_NUEVA.mdf/_log.ldf`). Borrados con «sí» la base
  `VERTEX_PRUEBA`, todos los `.bak` de `/var/opt/mssql/backup/` y los `.tgz` de `/opt/vertex`. Rutas 139/0; Producción tarda 3,9 s de promedio, Mantenimiento 2,6 s.
- **20/12/2026 (F07, commits hasta `87b22d1`, push `ed3add4..87b22d1`):** el servidor estaba en V088 (faltaban V089–V095 y los procedimientos renombrados). Por orden del usuario se
  reemplazó el contenido de `VERTEX_DEMO` (mismo nombre y archivos) con `VERTEX_V2-V095-20261220.bak` del PC; `VERTEX_REAL` sin tocar. Respaldo previo:
  `/var/opt/mssql/backup/VERTEX_DEMO-antes-reemplazo-20261220.bak` (borrado el 20/12 tras la confirmación del usuario). Usuarios `app_demo_user` y `vertex_seed_user` enlazados; `vertex_retencion`
  sin login (solo guarda permisos). Código desplegado como siempre; `/health` conectada, `/api/equipos` 401 sin sesión, paquete `index-k1IM6UHk.js`.
- **22/12/2026 (F07, commit `186e224`, push `87b22d1..186e224`):** en `VERTEX_DEMO`, V096, V097 y los procedimientos `recalcular_fin_tentativo`, `cambiar_estado_lote` y `corregir_inicio_real_lote`.
  Respaldo previo verificado: `/var/opt/mssql/backup/VERTEX_DEMO-antes-V096-20261222.bak` (1,2 GB; Express no admite `COMPRESSION`). Backend y frontend desplegados como siempre; `/health` conectada,
  rutas de Producción 401 sin sesión, paquete `index-DFvjiDnl.js`.
- **22/12/2026 (F07, commit `44d5928`):** solo backend. Producción (jul–dic): primera lectura 2,6–3,8 s (antes 3,6–5,2 s) y con el mes en memoria 0,3–1,0 s; mes en curso 1,3 s. Respuesta idéntica en los 6 meses.
  La preparación de meses en memoria de este despliegue se retira: Producción lee del resumen diario.
- **22/12/2026 (F07, commits `68aa86f` y `e223eb3`, push `1eddee9..e223eb3`):** en `VERTEX_DEMO`, V098, V099 y los procedimientos `calcular_resumen_diario_equipo`, `recalcular_resumen_diario` y
  `controlar_resumen_diario`; resumen relleno del 01/07 al 12/12 (165 días, 20.102 filas, 46 s). Solo backend, sin `VX_PREPARAR_PRODUCCION` en el `.env`. Comparado antes de publicar y después: 0 diferencias en
  44.167 valores. Respaldo previo verificado: `/var/opt/mssql/backup/VERTEX_DEMO-antes-V098-20261222.bak` (1,2 GB).
- **22/12/2026 (F07, commits `d410c92` y `6d19cba`, push `e223eb3..6d19cba`):** en `VERTEX_DEMO`, V100, `calcular_resumen_diario_{equipo,caja}`, `recalcular_resumen_diario` y `controlar_resumen_diario`; resumen
  rellenado del 01/07 al 12/12 (66 s). Backend y frontend, sin `npm ci` (dependencias iguales); paquete `index-yEWd_fu6.js`. Comparado antes y después de publicar: 0 diferencias en 97.018 valores.
  Respaldo previo verificado: `/var/opt/mssql/backup/VERTEX_DEMO-antes-V100-20261222.bak` (1,2 GB).

- **23/12/2026 (F07, commit `027c1b8`, push `6d19cba..027c1b8`):** solo frontend (contenedor común en Energía), sin `npm ci`; paquete `index-dC1Qx-kP.js`, `/health` con la base conectada. Log de `VERTEX_DEMO` reducido de
  3.016 a 264 MB. Respaldo `VERTEX_V2-V100-20261222.bak` subido a `vertex-drive:VERTEX-respaldos/VERTEX_V2/` (`rclone check`: 0 diferencias); borrada allí la huella suelta de V094.
- **23/12/2026 (F07, commit `bb0c76a`, push `7793d82..bb0c76a`):** limpieza B, C y D. Backend y frontend, sin `npm ci`; paquete `index-Dnnh7GLR.js`, `/health` con la base conectada. V101 en `VERTEX_DEMO` después del código: 52 objetos menos,
  68 tablas, 0 dependencias rotas. 18 rutas comparadas antes y después: iguales (el árbol solo cambia su hora). Sin respaldo previo: no toca tablas ni datos; reversa desde git. `VERTEX_REAL` no se tocó.
- **23/12/2026 (F07, cierre de mes en el servidor):** login `vertex_retencion` en `VERTEX_DEMO` con `CREATE ANY DATABASE` (sin `dbcreator`: no puede tocar `VERTEX_DEMO` ni `VERTEX_REAL`); la clave la puso el usuario con
  `/root/vertex-retencion/clave_retencion.sh` (se repite si se pierde: cambia la clave, la guarda en el `.env` y reinicia `vertex`). Archivos en `/opt/vertex/retencion` (700) y `rclone.conf` propio de `vertex` (600, solo `vertex-drive`).
  Backend: el cierre exporta y restaura por partes (antes 1.250 MB; `MemoryMax=400M`). Noviembre cerrado por el usuario en ~9 min, pico de 155 MB: 5 archivos en `vertex-drive:VERTEX_cierres/2026-11` con la misma huella
  que la base y el disco; restauración independiente: 1.218.708 filas, 0 diferencias. Queda COMPILADO, en espera de CORREO_1, CORREO_2 y USB. Sin purga. Cada operación de rclone tarda ~1 min (sin investigar).
- **23/12/2026 (F07, commit `16f86ba`, sin push):** Cierres mensuales por mes (selector, orden desde julio, «Cerrar mes» compila si falta). Backend y frontend, sin `npm ci`; paquete `index-DNV8sIBJ.js`, `/health` con la base conectada.
  La restauración correcta queda en `/opt/vertex/retencion/VERTEX_<aaaamm>_restauracion.json`; la de noviembre se repitió (1.218.708 filas, 0 diferencias). Archivos y Drive cuentan como hechos solo si los archivos están en esa carpeta: no borrarla.
- **23/12/2026 (F07, cierres de julio a octubre):** los cerró el usuario desde la consola, de uno en uno; ~7–11 min cada uno. Filas: julio 1.768.459, agosto 1.296.058, septiembre 1.283.795, octubre 1.330.262.
  Cada mes: 5 archivos con la misma huella en base, disco y Drive, restauración correcta y ninguna base temporal. Quedan COMPILADO, en espera de CORREO_1, CORREO_2 y USB. Sin purga.
  Memoria del servicio (`MemoryMax=400M`): picos de 233, 252, 280 y 304 MB, 0 reinicios. Entre cierres no se libera toda (en reposo 177, 193, 214 y 237 MB; recién arrancado, 60): antes de otra tanda, reiniciar `vertex`.
  rclone tarda ~1 min por operación porque usa la credencial compartida de Google (`rateLimitExceeded`); se resolvería con un `client_id` propio.
- **23/12/2026 (F07, commit `bdaecc8`, sin push):** copias por correo y USB desde la consola; backend con `npm ci` y frontend, paquete `index-B0SeRO_C.js`, `/health` con la base conectada.
- **25/12/2026 (F07, copias de julio a noviembre):** el usuario configuró el correo con `/root/vertex-retencion/configurar_correo.sh` e hizo las copias desde la consola. Los cinco meses quedaron con 5 archivos verificados en Drive, Correo 1, Correo 2 y USB; sin purga. Cada correo tarda ~2 min (dos partes).
  Pantalla de Cierres publicada tres veces ese día (solo frontend, sin reiniciar `vertex`); vigente `index-DFyo2lZt.js`. Memoria tras los envíos: 211 MB, pico 218 MB, 0 reinicios.
- **26/12/2026 (F07, commit `9507b75`, push `6af4813..9507b75`):** consultas rápidas. En `VERTEX_DEMO`, `graficas.obtener_series_grafica` y `seguridad.listar_auditoria`; solo backend, sin `npm ci`; `/health` con la base conectada.
  15 consultas comparadas antes y después en el servidor: 0 diferencias (tiempos en `ESTADO.md`, 31.ª). Sin respaldo previo: no toca tablas ni datos; reversa desde git. `VERTEX_REAL` no se tocó.
- **27/12/2026 (F07, commit `ad928c0`, push `200ef2d..ad928c0`):** «Insumos de gas» abre la estación de GLP. Backend y frontend, sin `npm ci`; paquete `index-BekgfNFa.js`, `/health` con la base conectada. Nuevo en el `.env` del servidor: `GLP_DIR` (copia privada de la maqueta, v51). Sin cambios de base; reversa desde git.
- **28/12/2026 (F07, commit `b0826b7`, push `e747f35..b0826b7`):** rol de solo consulta de la estación de GLP. Backend y frontend, sin `npm ci`; paquete `index-CbzwuIHu.js`, `/health` con la base conectada. V104 en `VERTEX_DEMO` (una fila en `seguridad.Roles`; sin respaldo previo, la reversa está en la migración). nginx: `/api/gas/ver/` ya no se anota. `VERTEX_REAL` no se tocó.
- **28/12/2026 (F07, commit `8304a43`, push `8034198..8304a43`):** permisos por área y gestión de usuarios. V105, 11 rutinas de `seguridad`, `bandeja.clasificar_cambio_estado` y `mantenimiento.cargar_ordenes_sap` en `VERTEX_DEMO`; backend y frontend, sin `npm ci`; paquete `index-B5YTZZs-.js`, `/health` con la base conectada.
  Niveles por usuario y pestaña comparados antes y después: 230 iguales. Rutinas del PC y del servidor iguales. Sin respaldo completo previo; la reversa está en la migración. Maqueta sin cambios. `VERTEX_REAL` no se tocó.
- **28/12/2026 (F07, commit `54a1cfc`, push `a59e34c..54a1cfc` y su historial):** celular y ventana angosta. Solo frontend, sin `npm ci`; paquete `index-qk50M_pf.js`, `/health` con la base conectada, `apps/` igual a GitHub. Copiar con `git -c core.autocrlf=false -c core.eol=lf archive`.
- **28/12/2026 (F07, commit `09d24d7`):** celular acostado en una pantalla y a pantalla completa. Solo frontend, sin `npm ci`; paquete `index-CrPnCipZ.js`, `/health` con la base conectada, `apps/` igual a GitHub. La subida por tubería (`git archive | ssh`) se colgó: mejor `--format=tar.gz`, `scp`, comprobar la huella y extraer allá.
- **28/12/2026 (F07, commit `b3ff13a`):** árbol de la estación de GLP solo con información y maqueta v59 en `GLP_DIR`. Solo frontend, sin `npm ci`; paquete `index-CUuA9x0C.js`, `/health` con la base conectada, `apps/frontend` igual a GitHub. Base y `VERTEX_REAL` sin tocar.
- **28/12/2026 (F07, commit `ca96a0e`):** porcentaje con color y «Datos generales» en el árbol de la estación de GLP, y maqueta v60 en `GLP_DIR` (la anterior, en `glp_anterior_v59`). Solo frontend, sin `npm ci`; paquete `index-CQkRBv5O.js`, `/health` con la base conectada, `apps/frontend` igual a GitHub. Base y `VERTEX_REAL` sin tocar.
- **28/12/2026 (F07, commit `a57cad8`):** barra de la estación de GLP con un solo botón encendido y maqueta v61 en `GLP_DIR` (la anterior, en `glp_anterior_v60`). Solo frontend, sin `npm ci`; paquete `index-BokJGJTm.js`, `/health` con la base conectada, `apps/frontend` igual a GitHub. En Windows, `git archive` con `-c core.autocrlf=false`: sin eso sube los archivos con CRLF. Base y `VERTEX_REAL` sin tocar.
- **28/12/2026 (F07):** maqueta v62 y sus datos en `GLP_DIR` (la anterior, en `glp_anterior_v61`; borradas de la v51 a la v59 por orden del usuario). Frontend, backend y bases sin tocar.
- **28/12/2026 (F07):** maqueta v63 y sus datos en `GLP_DIR` (la anterior, en `glp_anterior_v62`). Frontend, backend y bases sin tocar.
- **28/12/2026 (F07):** maqueta v64 en `GLP_DIR` (la anterior, en `glp_anterior_v63`). Frontend, backend y bases sin tocar.
- **29/12/2026 (F07, commit `867cfbc`, push `78e87bb..867cfbc`):** barra de 9 botones de la estación de GLP, zonas y cámaras en el árbol, ventana para elegir el tanque, y maqueta v67 en `GLP_DIR` (la anterior, en `glp_anterior_v64`). Solo frontend, sin `npm ci`; paquete `index-CdJxXKJE.js`, `/health` con la base conectada. Backend y bases sin tocar.
- **29/12/2026 (F07, commit `4ae0eaa`, push `db8881c..4ae0eaa`):** T2 a T5 y las cuatro vistas al pie de la dona, «fuera de servicio» del Tanque 1 a la derecha en el árbol, y maqueta v76 en `GLP_DIR` (la anterior, en `glp_anterior_v67`). Solo frontend, sin `npm ci`; paquete `index-Ci3e5CE0.js`, servicio activo. Backend y bases sin tocar.
- **29/12/2026 (F07, commit `bd41bf6`, push `883b7fd..bd41bf6`):** VERTEX se recarga solo cuando hay una versión nueva (`src/shared/version.ts`); las páginas abiertas desde antes necesitan una última recarga a mano. Solo frontend, sin `npm ci`; paquete `index-eJvmya2V.js`, `/health` con la base conectada, `apps/frontend` igual a GitHub. Maqueta, backend y bases sin tocar.
- **30/12/2026 (F07, commit `62d3b13`, push `5dc6a1e..62d3b13`):** V106 a V109, las 162 rutinas, backend (rutas `/api/gas/lecturas`) y frontend, sin `npm ci`; paquete `index-ClQwB34U.js`, `/health` con la base conectada. Web detenida 1 minuto: se compiló antes en una carpeta aparte.
  Respaldo previo verificado: `/var/opt/mssql/backup/VERTEX_DEMO-antes-V106-20261230.bak` (1,3 GB). Mismos conteos antes y después; 1.189 rutinas y columnas iguales en PC y servidor; `apps/` igual a GitHub. `VERTEX_REAL` no se tocó.
- **30/12/2026 (F07, commit `d5179ec`, push `3911c42..d5179ec`):** GLP desde la base. V110, V111 y 22 archivos de procedimientos en `VERTEX_DEMO`; datos de GLP cargados en una transacción (108 lecturas, 44 estados, 3 descargues); backend y frontend, sin `npm ci`; paquete `index-CjBp2lUJ.js`; `GLP_DIR` con la v87 y `ESTACION_MOTOR.mjs`. `/health` con la base conectada.
  Respaldo previo verificado: `/var/opt/mssql/backup/VERTEX_DEMO-antes-V110-20261230.bak` (1,3 GB). 1.255 rutinas y columnas iguales en PC y servidor; 492 archivos de `apps/` iguales a GitHub. Borrados con «sí»: respaldos de antes de V102, V103 y V106 y las carpetas `glp_anterior_v*`. `VERTEX_REAL` no se tocó.
- **30/12/2026 (F07, noche):** maqueta v88, su motor y `ESTACION_DATOS.js` (recarga las páginas v87) en `GLP_DIR`; `scripts/anotar-gas.ts` nuevo. Sin reiniciar el servicio ni cambiar la estructura de la base. `VERTEX_REAL` no se tocó.
- **31/12/2026 (F07):** estación de GLP en el celular y maqueta v90 en `GLP_DIR`. Solo frontend, sin `npm ci`. Backend y bases sin tocar.
- **31/12/2026 (F07):** maqueta v91 y su motor en `GLP_DIR` (reloj del Magnatel). Frontend, backend y bases sin tocar.
- **31/12/2026 (F07):** control del celular 1 cm más pequeño (130 × 116): solo frontend, sin `npm ci`, y maqueta v92 en `GLP_DIR`. Backend y bases sin tocar.
- **31/12/2026 (F07):** cuadros de los tanques debajo del control en el celular acostado y cierre al tocar por fuera: solo frontend, sin `npm ci`, y maqueta v93 en `GLP_DIR`. Backend y bases sin tocar.
- **31/12/2026 (F07):** maqueta v94 en `GLP_DIR` (tanques en contenedores separados y teclado de números propio en el celular). Frontend, backend y bases sin tocar.
- **31/12/2026 (F07):** maqueta v95 en `GLP_DIR` (celular acostado: tanques en fila arriba y calculadora debajo del que se anota). Frontend, backend y bases sin tocar.
- **31/12/2026 (F07, commit `64e713c`):** tres procedimientos de `seguridad` en `VERTEX_DEMO` (`nivel_area`, `guardar_permiso_area_usuario`, `listar_secciones_permitidas`; sin cambios de tablas ni respaldo), backend y frontend sin `npm ci`, y maqueta v96 con su motor en `GLP_DIR`. `VERTEX_REAL` no se tocó.
- **31/12/2026 (F07):** maqueta v97 en `GLP_DIR` (casillas sin desplazamiento en vertical) y frontend sin `npm ci` (la estación abierta se actualiza sola). Backend y bases sin tocar.
- **31/12/2026 (F07):** casilla de Insumos de gas por usuario con —, Ver y Editar: solo frontend, sin `npm ci`. Estación, backend y bases sin tocar.
- **01/01/2027 (F07):** maqueta v98 y su motor en `GLP_DIR` (Resumen sin desplazamiento con el celular acostado y borde de tanque leído). Frontend, backend y bases sin tocar.
- **01/01/2027 (F07):** el árbol se recoge al entrar a «Insumos de gas» en el celular: solo frontend, sin `npm ci`. Maqueta, backend y bases sin tocar.

## Base local del PC (retirada el 25/11/2026)
- Se borraron del SQL Server del PC `VERTEX_DEMO` y `VERTEX_REAL` y sus `.bak` viejos de la carpeta `Backup`, para liberar disco y memoria. El servicio `MSSQLSERVER` sigue instalado (lo usa otra base).
- Lo dicho más arriba sobre migraciones aplicadas "en `VERTEX_DEMO` local" es historial: hoy no hay base local.
- Respaldo fuera del repositorio: `.bak` del 12/11/2026 (antes de V010 y sin las lecturas del ESP32), guardado en un correo; falta copiarlo a un segundo correo y a una USB, y después se borra del PC. Para un respaldo al día, sacarlo del servidor.
- Para volver a trabajar en local: restaurar un `.bak` (mejor uno reciente del servidor) con `RESTORE DATABASE … WITH MOVE`, volver a crear los logins (`app_demo_user`, `app_real_user`, `vertex_seed_user`) si faltan y aplicar las migraciones pendientes. Sin eso, `start-vertex.ps1` no pasa de la espera de `db: "conectada"`.
- Pendientes antes de `VERTEX_REAL`: las rutas `/api/equipos/...` no exigen token; V010 y el registro del dispositivo en `VERTEX_REAL`. La base ya separa `event_time` (hora de la lectura en la fuente) de `received_time`.

## Sitio de demostración (Cloudflare)
- GitHub: `https://github.com/VERTEXORG1/VERTEX` (rama `main`), conectado a Cloudflare Workers. **Netlify se desvinculó el 18/11/2026**: ya no hace falta `[skip netlify]` ni avisar de Netlify.
- **Worker `vertex` de Cloudflare** (modo demo, archivos estáticos sin script): desde el 12/11/2026 **ya no tiene el dominio `vertex.sinerbyte.com`** (pasó al servidor); sigue en su dirección `workers.dev` (cuenta `islenderalfonso`).
  - Debe llamarse igual que el `name` de `apps/frontend/wrangler.jsonc`, que define `assets.directory = "./dist/"` y `not_found_handling = "single-page-application"`.
  - Root directory `apps/frontend`; build command `npm run build`; deploy command `npx wrangler deploy`.
  - Variables **de build** (no de runtime): `VITE_DEMO_MODE`, `VITE_DEMO_EMAIL`, `VITE_DEMO_PASSWORD`. Sus valores están solo en el panel de Cloudflare.
  - Build watch paths `apps/frontend/*`: Cloudflare solo compila cuando un push cambia `apps/frontend`.
- Sirve el frontend en **modo demo**, sin backend: solo entra el usuario demo (`VITE_DEMO_EMAIL` / `VITE_DEMO_PASSWORD`); los usuarios de `dbo.Usuarios` no funcionan. Si se olvida la contraseña demo, está en el panel de Cloudflare o en el JavaScript publicado; al cambiarla hay que lanzar un despliegue nuevo.
- Vite copia las variables `VITE_*` dentro del JavaScript público. La contraseña demo debe ser desechable.
- **Reglas de publicación:** antes de cualquier push, indicar qué cambios afectan al sitio (`apps/frontend`). Todo push solo cuando el usuario diga "aprobado", después de revisar los cambios en local (`localhost:5273`).

## Variables de entorno

Ningún `.env` se sube a git (`.gitignore`). Cada carpeta tiene su `.env.example`.

**`apps/backend/.env`**

| Variable | Uso |
|---|---|
| `DB_SERVER`, `DB_PORT` | SQL Server (por defecto `localhost`, `1433`) |
| `DB_USER`, `DB_PASSWORD`, `DB_NAME` | `app_demo_user` sobre `VERTEX_DEMO` |
| `DB_TRUST_SERVER_CERTIFICATE` | `true` por defecto (certificado autofirmado local) |
| `SEED_DB_USER`, `SEED_DB_PASSWORD` | Solo `npm run seed:mediciones`: login de escritura creado con `database/scripts/04_crear_login_seed.sql` |
| `JWT_SECRET` | Obligatorio. Generar con `node -e "console.log(require('crypto').randomBytes(64).toString('hex'))"` |
| `JWT_EXPIRES_IN` | `8h` |
| `RETENCION_DIR`, `RCLONE_REMOTO` | Cierre de mes: carpeta de los archivos y destino en Drive (por defecto `./retencion` y `vertex-drive:VERTEX_cierres`) |
| `RETENCION_DB_USER`, `RETENCION_DB_PASSWORD` | Cierre de mes: login de la restauración de prueba (`database/scripts/crear_login_retencion.sql`) |
| `CORS_ORIGIN` | `http://localhost:5273` (lista separada por comas) |

**`apps/frontend/.env`**

| Variable | Uso |
|---|---|
| `VITE_API_URL` | `http://localhost:3000` |
| `VITE_DEMO_MODE` | `false` en local y en el servidor, `true` en Cloudflare |
| `VITE_DEMO_EMAIL`, `VITE_DEMO_PASSWORD` | Solo en el panel de Cloudflare (variables de build), nunca en el repo |

**`.env` raíz:** instalador y `scripts/create_demo_users.ts` (`VERTEX_DEMO_*`, `DEMO_PWD_*`).

## Comandos de desarrollo

> Desde el 25/11/2026 el PC no tiene base local (ver **Base local del PC**): antes de usar el arranque rápido hay que restaurarla.

**Arranque rápido:** doble clic en el acceso directo "Iniciar VERTEX" del escritorio, que ejecuta
`powershell -ExecutionPolicy Bypass -File start-vertex.ps1`. El script:
- comprueba que el servicio `MSSQLSERVER` está en marcha y, si no, lo arranca (pide permisos de administrador si hacen falta);
- verifica el puerto `DB_PORT`;
- ejecuta `npm install` si falta `node_modules`;
- abre dos terminales ("VERTEX Backend" y "VERTEX Frontend") con `npm run dev`, sin duplicarlas si el 3200 o el 5273 ya están ocupados;
- espera hasta 90 s a que `GET /health` diga `db: "conectada"` y a que Vite (5273) responda, con un aviso cada 15 s. Si no lo logra, **no abre el navegador** y explica si falla el backend o la base (revisar la ventana "VERTEX Backend", que muestra cada intento de conexión);
- calienta las consultas del dashboard (`/bloques` y `/mediciones` de CERO-010, 30 días, una tras otra, con su tiempo; si fallan solo avisa) y abre `http://localhost:5273`.
  - Si el dashboard aun así recibe un error, lo reintenta solo y ofrece "Reintentar"; no hace falta cerrar sesión.
  - Si el calentamiento agota los 30 s, falta memoria en SQL Server (ver **Memoria de SQL Server**).

```bash
# Backend (requiere SQL Server con VERTEX_DEMO instalada)
cd apps/backend
npm install
npm run dev          # tsx watch, http://localhost:3000
npm run typecheck
npm run build && npm start

# Frontend
cd apps/frontend
npm install
npm run dev          # Vite, http://localhost:5273
npm run build        # tsc -b && vite build → dist/
npm run lint         # oxlint
```

## Referencias

Microsoft. (2025). *Editions and supported features of SQL Server 2025*. Microsoft Learn. https://learn.microsoft.com/en-us/sql/sql-server/editions-and-components-of-sql-server-2025
