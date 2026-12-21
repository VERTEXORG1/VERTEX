# VERTEX

Sistema de monitoreo industrial: horas de operación, estados, eventos y
mantenimiento de motores en planta. Monorepo con frontend React, backend
Express y base de datos SQL Server.

> **Marco primero:** este proyecto vive dentro de `Desktop\MARCO_DE_TRABAJO_VERTEX`; su `CLAUDE.md` y `00_LEEME_PRIMERO.md` van antes que este índice.

> **Este archivo es un índice corto** (reorganizado el 28/11/2026). El detalle vive en documentos que se leen solo cuando hacen falta, para no gastar tokens en cada conversación.

## Dónde está cada cosa

| Tema | Archivo | Cuándo se lee |
|---|---|---|
| Frontend (login, dashboard, árbol, dona, tendencia, layouts) | `apps/frontend/CLAUDE.md` | Solo, al trabajar en `apps/frontend` |
| Backend (rutas, identidad, captura, errores) | `apps/backend/CLAUDE.md` | Solo, al trabajar en `apps/backend` |
| Base de datos (migraciones, procedimientos, cálculo de estados, memoria) | `database/CLAUDE.md` | Solo, al trabajar en `database` |
| Firmware del ESP32 | `firmware/CLAUDE.md` | Solo, al trabajar en `firmware` |
| Servidor Hetzner, sitio demo de Cloudflare, base local retirada, variables de entorno y comandos | `docs/OPERACION.md` | Al desplegar, arrancar el entorno o tocar el servidor |
| Cada fase: decisiones, archivos tocados, pruebas | `docs/fases/<fase>/ESTADO.md` | Al trabajar o corregir esa fase |

## Fases

| Fase | Estado | Documento |
|---|---|---|
| E0 · Semestre 2026 | Cerrada, sustentada | `docs/fases/E0_semestre_2026/ESTADO.md` |
| F00 · Diagnóstico | Aprobada 28/11 | `docs/fases/F00_diagnostico/ESTADO.md` |
| F01 · Evaluación de captura | Aprobada 29/11 (opción B: nodo por caja) | `docs/fases/F01_evaluacion_captura/ESTADO.md` |
| F02a · Investigación BI/UX | Aprobada 29/11 | `docs/fases/F02a_investigacion_bi_ux/ESTADO.md` |
| F02b · Propuestas HTML | Aprobada 29/11 (P6) | `docs/fases/F02b_propuestas_html/ESTADO.md` |
| F03 · Plan de implementación | Aprobada 29/11 | `docs/fases/F03_plan_implementacion/ESTADO.md` |
| F04 · Implementación de P6 | Aprobada 03/12, `fase-F04` | `docs/fases/F04_implementacion/ESTADO.md` |
| F05 · Base de datos (en papel) | Aprobada 05/12, `fase-F05` | `docs/modelo_de_datos_y_plan_del_proyecto/F05_basedatos_diccionario_y_migraciones/ESTADO.md` |
| F06 · Charter y sprints | Aprobada 05/12, `fase-F06` | `docs/modelo_de_datos_y_plan_del_proyecto/F06_gestion_charter_y_sprints/ESTADO.md` |
| F07 · Modelo nuevo | **Abierta.** Hechos: Gantt, S0–S2, V030, S3 bloques 1–3 (sin push) y boceto C3 aprobado (08/12). Inventario por pestaña hecho y plan aprobado: S3 (V031 + bloques 4–6) → S4 pestañas C3 → S4b consola de cierre → conformidad → julio a VERTEX_DEMO → S5 mes a mes hasta noviembre. V031 por equipo (dec. 111) aplicada y probada en `VERTEX_PRUEBA` (0 FALLO); bloque 1b (tramos con punto) minado y conforme. Bloque 4 conforme. Regla de sonda (V032: equipo solo por sonda, huérfanas re-atribuidas solas, alarma por caja × inversor) y agosto minado y verificado aparte (20/2/6, siembra), conformes 10/12. Bloque 5 (mantenimiento) minado y verificado 27/0/5 (09/12); bloque 6 (producción) revisado y pendiente de correr con «sí». Sello de julio tras minar julio y agosto. Base local `VERTEX_PRUEBA` en SQL 2025 y marco `MARCO_DE_TRABAJO_VERTEX` (10/12). S4: piezas comunes del C3 y pestaña Dashboard con julio real hechas (09/12, sin commit). **10/12: V034 (corte por mes) aplicada local; julio+agosto se re-minan con generador único (escrito, sin correr); ver «Siguiente conversación (10/12/2026)».** **10/12 noche: momento del período, Planta y Equipos; 11/12: Bandeja y Mantenimiento con datos reales, vistos por el usuario (sin commit). 12/12: Producción, Energía y costos y Red y nodos (commits locales). **10/12 (2.ª): plan por fases nuevo; V038 aplicada (cálculo por sonda, kWh por equipo); V039 escrita sin aplicar. **15/12: árbol con periodo y línea, equipo en el Dashboard, marca 1M/2M y dona nueva (commit local, sin push). Sigue: «Siguiente conversación (20/12/2026, 16.ª)».** Antes de preguntar: `DECISIONES_CERRADAS.md` | `docs/fases/F07_implementacion/ESTADO.md` |


**Regla de fases:**
- Cada fase tiene su carpeta `docs/fases/<fase>/` con un `ESTADO.md`: estado, conversación, entregables, archivos tocados, pruebas y cómo corregirla. Al aprobarla, se marca aquí y se hace commit solo con "aprobado".
- Para corregir una fase anterior, leer solo su `ESTADO.md` y los archivos que lista, no las demás fases.
- Misma codificación en todo el proyecto (E0, F00, F01, F02…). El código **no** se divide en carpetas por fase: hay una sola versión de cada archivo y git guarda las anteriores.
  - Cada commit empieza por el código de la fase: `F02: consola de administrador, rutas de umbrales`.
  - Al aprobar una fase se crea la marca de git `fase-<código>` (p. ej. `fase-F02`), una foto exacta del proyecto en ese momento.
  - Cada `CLAUDE.md` de carpeta (`apps/frontend`, `apps/backend`, `database`, `firmware`) tiene al lado un `CAMBIOS.md` con la tabla **Cambios por fase** (firmware la conserva en su `CLAUDE.md`): una línea por fase con los archivos que tocó en esa carpeta.
  - El `ESTADO.md` de la fase resume lo que tocó en todas las capas.
- Arquitectura: **monolito modular** (decisión del 28/11/2026). Cada módulo nuevo va en su carpeta (`apps/frontend/src/modules/<módulo>`, `apps/backend/src/domains/<dominio>`) y sus cambios de esquema en migraciones nuevas. No se pasa a microservicios: un servidor, una base y poca carga no lo justifican.

## Estado en una línea
- Producción: `https://vertex.sinerbyte.com` (servidor Hetzner, única copia viva de `VERTEX_DEMO`; el PC no tiene base local). Sitio demo sin backend en Cloudflare Workers. Detalle en `docs/OPERACION.md`.
- Datos reales: lecturas de temperatura del ESP32 en CERO-011. El resto es demo (7.612.219 mediciones en total, CEROS 001–070; 10 sin toma, "Disponibles").

## Estructura

```
apps/
  frontend/            React + Vite (src/modules/{auth,dashboard,...}, src/contracts) · CLAUDE.md propio
  backend/             Express API (src/domains/<dominio>/, src/shared/middleware) · CLAUDE.md propio
database/              migrations/, procedures/, seeds/, scripts/ · CLAUDE.md propio
firmware/              ESP32 del dispositivo de captura · CLAUDE.md propio
scripts/               create_demo_users.ts
docs/                  fases/ (una carpeta por fase), OPERACION.md, evaluacion-opciones-captura/, entrega_final/, entregables_pruebas/, INSTALL_DATABASE.md, equipos-mapping.md, flujo-de-datos.md
instalar.ps1           Instalador de las bases de datos (PowerShell)
start-vertex.ps1       Arranque de desarrollo: SQL Server + backend + frontend + navegador
```

## Convenciones
- La interfaz y los mensajes van en español; el `index.html` tiene `lang="es"` para que el navegador no traduzca la página.
- Las variables CSS `--vx-*` están definidas en `dashboard.module.css` y no se redefinen.
- No hay dependencias de gráficos: la dona y la tendencia son SVG puro. Los íconos son SVG inline.
- Nunca guardar contraseñas, tokens ni hashes en archivos versionados.
- **Commits y respaldos (30/11/2026):** cada avance funcional que el usuario aprueba ("aprobado") se guarda en un commit, para tener un punto de regreso. El push sigue necesitando su permiso cada vez. Antes de desplegar no se copia el código (git guarda cada versión); la base se respalda solo cuando cambian tablas o datos (un procedimiento se revierte aplicando su versión anterior de git). Antes de cualquier push, indicar qué cambios afectan al sitio de Cloudflare (`apps/frontend`) y revisarlos en local (`localhost:5173`). Netlify ya no está vinculado (desde el 18/11/2026).
- Al probar en el navegador con Chrome headless, cerrar todos sus procesos (perfil temporal) al terminar: si quedan abiertos agotan la memoria y SQL Server deja de responder.

## Reglas de trabajo
- Respuesta, economía de tokens y cambio de conversación: `CLAUDE.md` global del usuario (se carga solo; no releer este archivo a mano).
- Frontend: mostrar en `localhost:5173` antes de aprobar.

## Minado demo: los errores se corrigen directo (usuario, 11/12/2026)
- Todo en VERTEX_PRUEBA es sembrado. Un dato sembrado mal se corrige directo, sin historial ni consulta aparte: fecha mal → se corre; CERO mal →
  se cambia; señal que falta → se siembra; aviso o lectura falsa → se borra. Se informa en una línea.
- Lo único que no se toca para acomodar el minado son los procedimientos (sp_vx_*). Un defecto de procedimiento sí se plantea aparte.
