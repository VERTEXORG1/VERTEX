# F04 · Implementación de P6 por etapas

**Estado:** por hacer. Se abrió el 29/11/2026.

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

## Por dónde empezar: Etapa 0 (preparación)
- Copia fija de la Opción A con una marca de git (por ejemplo, `opcion-A`).
- Base de ensayo `VERTEX_ENSAYO`, restaurada de un `.bak` del servidor. Confirmar en el servidor qué migraciones están aplicadas (V008, V009, V010).
- Token obligatorio en `/api/equipos/*`, con el ajuste correspondiente en el frontend y en `start-vertex.ps1`.
- Respaldo nocturno de la base en el servidor, guardando los últimos 7, y copia semanal al Google Drive del usuario. **Requiere el visto bueno del usuario.**
- Corregir `docs/OPERACION.md`: 50 GB por base, no 10.
- Guardar `.claude/launch.json` en git cuando se toque el frontend.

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
