# VERTEX

Sistema de monitoreo industrial: horas de operación, estados, eventos y
mantenimiento de motores en planta. Monorepo con frontend React, backend
Express y base de datos SQL Server.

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
| E0 · Semestre 2026 (plan, tablero, pruebas, entrega del 30/11) | Cerrada, sustentada | `docs/fases/E0_semestre_2026/ESTADO.md` |
| F00 · Diagnóstico del repositorio (Etapa A/B) | Aprobada (28/11/2026) | `docs/fases/F00_diagnostico/ESTADO.md` |
| F01 · Evaluación de captura: A (dispositivo por CERO) frente a B (nodo por caja de inversores) | Aprobada (28/11/2026); F01b aprobada (29/11): elegida B, solo sonda en el CERO, Wi-Fi de planta, fuente 110→5 V por caja; ver `11_aclaraciones_y_decisiones.md` §1c | `docs/fases/F01_evaluacion_captura/ESTADO.md` |
| F02a · Investigación BI/UX y migraciones propuestas para la consola de administrador | Aprobada (29/11/2026): investigación BI/UX y migraciones V011–V014 en papel; decisiones del 29/11 incorporadas (purga 80/50 %, avisos de 24 h por color, SQL 2025 Express, copia fija de la Opción A antes de F03) | `docs/fases/F02a_investigacion_bi_ux/ESTADO.md` |
| F02b · Cinco propuestas HTML del dashboard de administrador | Aprobada (29/11/2026): P6 = Distribución (esquema de planta, de P5) + Detalle (árbol tipo VS Code, tabla y especificación, de P1) + ficha del CERO en la misma página (datos técnicos editables, dona, paquetes del ESP32 en vivo, tendencia); bocetos en `bocetos/` | `docs/fases/F02b_propuestas_html/ESTADO.md` |
| F03 · Plan de implementación de la propuesta elegida | Aprobada (29/11/2026): plan de 9 etapas (0–8) con D1–D12 respondidas. Consola solo para el usuario, selector de Opción A/B, umbrales y parámetros ajustables, programación del ESP32 desde la consola, cortes de energía y falta de red internos, y estudio del GA500 | `docs/fases/F03_plan_implementacion/ESTADO.md` |
| F04 · Implementación de P6 por etapas | En curso: Etapas 0, 1 y 2 hechas. Etapa 2 (30/11/2026, commit 685f4be): consola con diseño D4 (Distribución y vista de una caja, solo ADMINISTRADOR, nunca en demo), V012 cajas/nodos/tomas y datos de prueba (18 CEROS, mediciones cada 5 min). 30/11: V008–V012 y datos de prueba aplicados en `VERTEX_DEMO` (respaldo previo). 30/11: Etapa 2 desplegada en `vertex.sinerbyte.com`; `VERTEX_ENSAYO` y lo del ensayo borrados. 30/11: árbol del dashboard con los CEROS reales (`GET /api/equipos`, Línea 1…6) desplegado. 30/11: punto 1 (buscador de CEROS, caja real y Sonda en la dona) desplegado, commit b1cbe66. 30/11: punto 2 (Cambios de estado, V013), 70 CEROS (001–070, 10 Disponibles), buscador "Buscar", Encendido verde y letrero Sonda desplegados (commits 99a47b0 y c62ec5f, con push). 01/12: punto 3 (refresco del dashboard cada 5 min, "Actualizado hh:mm") desplegado, commit fe28ffd. 02/12: recuadro en «L» (diseño D6) en el dashboard (0adbcfa) y en Distribución con avisos, líneas y Baliza desplegable (d0aa8f2), sin push ni despliegue. 02/12 noche: «L» en Cambios de estado, Registro y Producción (cc9cecf, 4e92f7f), sin push; respaldo en Drive y USB, servidor sin .bak. Sigue: minado en `VERTEX_PRUEBA` (señal y sesiones huérfanas), investigación de ubicación según el "ORDEN DE TRABAJO VIGENTE", pantalla "Registro de cambios" y acelerar `/api/equipos` (~1,45 s con 70 CEROS) | `docs/fases/F04_implementacion/ESTADO.md` |

**Regla de fases:**
- Cada fase tiene su carpeta `docs/fases/<fase>/` con un `ESTADO.md`: estado, conversación, entregables, archivos tocados, pruebas y cómo corregirla. Al aprobarla, se marca aquí y se hace commit solo con "aprobado".
- Para corregir una fase anterior, leer solo su `ESTADO.md` y los archivos que lista, no las demás fases.
- Misma codificación en todo el proyecto (E0, F00, F01, F02…). El código **no** se divide en carpetas por fase: hay una sola versión de cada archivo y git guarda las anteriores.
  - Cada commit empieza por el código de la fase: `F02: consola de administrador, rutas de umbrales`.
  - Al aprobar una fase se crea la marca de git `fase-<código>` (p. ej. `fase-F02`), una foto exacta del proyecto en ese momento.
  - Cada `CLAUDE.md` de carpeta (`apps/frontend`, `apps/backend`, `database`, `firmware`) tiene la tabla **Cambios por fase**: una línea por fase con los archivos que tocó en esa carpeta.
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

## Reglas de trabajo con Claude

**Regla de contexto**
- Al iniciar una sesión nueva (primera conversación del día), leer CLAUDE.md una sola vez y confirmar que se leyó.
- Durante la sesión NO volver a leerlo salvo que el usuario lo pida.

**Regla de inicio de conversación (28/11/2026)**
- Leer solo el `ESTADO.md` de la fase en curso (`docs/fases/<fase>/`) y los archivos que lista.
- Primer mensaje, breve y en este orden: 1) qué se entendió; 2) qué agentes intervienen y con qué modelo; 3) qué fase o parte se ejecutará y qué se toca; 4) cómo se ejecutará. Esperar la aprobación o las correcciones del usuario antes de hacer nada.
- **Obligatorio en cada tema nuevo, no solo al empezar (30/11/2026):** cada vez que el usuario pide algo distinto o corrige lo entendido, se repite ese mensaje y se espera su visto bueno; se mejora el plan juntos y solo después se ejecuta. Así no se pierden trabajos ni tokens.
- **Modelo (29/11/2026):** el primer mensaje indica qué modelo debe elegir el usuario en el selector de la app para esa conversación y qué modelo usará cada agente. Claude asigna el modelo a cada agente al lanzarlo; el usuario no selecciona nada para los agentes.
- Antes de cualquier cambio, pedir información y aprobación. En el frontend, además, mostrar los cambios en local para validarlos.

**Regla de traspaso**
- Lo único automático: cuando la conversación esté pesada, pasar a una nueva sin preguntar, dejando antes el `ESTADO.md` de la fase al día.
- El resumen para la nueva conversación indica la ruta exacta que debe leer (ese `ESTADO.md` y solo los archivos que lista).

**Regla de actualización**
- Al completar una tarea aprobada, preguntar: "¿Apruebas guardar estos cambios en CLAUDE.md?"
- Solo si el usuario responde "sí" o "aprobado", actualizar el `CLAUDE.md` que corresponda (el de la carpeta tocada, o este índice si cambia una fase) y el `ESTADO.md` de la fase.
- No hacer commit de CLAUDE.md hasta que el usuario diga "aprobado".
