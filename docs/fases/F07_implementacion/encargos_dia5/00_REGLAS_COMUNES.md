# Día 5 · frontend a la API v2 — reglas comunes (todos los encargos)

Orquestador: Opus. Agentes: 07 Desarrollador frontend (Sonnet). Orden: **00 primero, solo**; después 01–05 en paralelo.

- Raíz: `C:/Users/ISLENDER/Desktop/MARCO_DE_TRABAJO_VERTEX/06_PROYECTO/apps/frontend/src`.
- Fuente de verdad: los `docs/fases/F07_implementacion/CAMBIOS_API_V2_*.md` que nombra tu encargo. Lee solo esos (son cortos)
  y `PRUEBAS_ESCRITURAS_V2.md` si existe (fallos conocidos del backend: no los "arregles" en el frontend; anótalos).
- Toca **solo** los archivos de tu lista. Si necesitas cambiar otro, no lo hagas: anótalo en tu informe.
- `contracts/*.ts` y `modules/consola/adminApi.ts` son del encargo 00; los demás solo los importan.
- Pruebas compartidas (`modules/c3/c3.test.tsx`, `pestanas.test.tsx`, `barra.test.tsx`) no se tocan: anota qué cambiar.
- Llaves: v2 usa ids numéricos (int) salvo usuarios y roles (siguen guid). Nada de regex de uuid para equipos, CEROS, lotes, tramos.
- Sin estilos nuevos ni cambios visuales: el boceto C3 manda; solo se adapta el dato.
- No arranques servidores ni hagas commit. ≤ 20 llamadas; agrupa comandos.
- Comprobación al final (desde `apps/frontend`): `npx tsc --noEmit -p . 2>&1 | grep -E '<tus carpetas>'` sin errores en tus
  archivos, y `npx vitest run <tus carpetas>` en verde (o fallo explicado).
- Informe ≤ 15 líneas: archivos cambiados, rutas adaptadas, pendientes fuera de tu lista, resultado de tsc y vitest.
