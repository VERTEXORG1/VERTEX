# F04 · Implementación de P6 por etapas

**Estado:** en curso. Se abrió el 29/11/2026. Etapa 0 hecha.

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

## Pendientes para la Etapa 1
- Ensayar V008 y V009 en `VERTEX_ENSAYO` antes de V011 (requiere aprobación).
- `apps/backend/CLAUDE.md` todavía dice que `/api/equipos` va sin autenticación (falta la aprobación para actualizar CLAUDE.md).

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
