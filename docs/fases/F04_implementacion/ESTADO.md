# F04 · Implementación de P6 por etapas

**Estado:** en curso. Se abrió el 29/11/2026. Etapas 0 y 1 hechas; sigue la Etapa 2.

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
