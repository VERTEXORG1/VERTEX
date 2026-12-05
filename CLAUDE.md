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
| F04 · Implementación de P6 por etapas | Aprobada (03/12/2026), marca `fase-F04`: consola (Distribución, caja, Cambios de estado, Registro de cambios, Producción, Espacio y retención), árbol con 70 CEROS, refresco cada 5 min y recuadro en «L» en todas las pestañas; todo en GitHub (389a54b) y desplegado | `docs/fases/F04_implementacion/ESTADO.md` |
| F05 · Base de datos: diccionario y migraciones V017–V028 (en papel) | Aprobada (05/12/2026), marca `fase-F05`: 9 preguntas abiertas cerradas; se aplica en S2 sobre `VERTEX_PRUEBA` | `docs/modelo_de_datos_y_plan_del_proyecto/F05_basedatos_diccionario_y_migraciones/ESTADO.md` |
| F06 · Gestión: charter y sprints S0–S15 | Aprobada (05/12/2026), marca `fase-F06`: charter v0.3, alias «código · área · tema», orden de sprints aceptado | `docs/modelo_de_datos_y_plan_del_proyecto/F06_gestion_charter_y_sprints/ESTADO.md` |
| F07 · Implementación del modelo nuevo (F05 base de datos y F06 gestión) | Abierta (03/12/2026). 05/12 (09a79cc): boceto C3 conciliado con F05/F06, «sin huecos para el minado» (`sin_huecos_minado.md`), placas Cemer/Techtop a 440 V y Administración › Tablas en el boceto de trabajo. **Antes de preguntar o marcar algo pendiente, consultar `docs/fases/F07_implementacion/DECISIONES_CERRADAS.md`.** F05 y F06 aprobadas (05/12). Hechos: Gantt (7c16d8e, `docs/fases/F07_implementacion/gantt/`, GanttProject), hitos S0–S15 en GitHub, S1 (= F05) y S0 · límite de 10 GB (14c620a, sin push; a `VERTEX_DEMO` llega en S11). S2 (05/12): V017–V028 con reversas, 131 `R__` y backend `domains/retencion` en `VERTEX_PRUEBA` (SQL 276/0, backend 168, frontend 98, restauración con diferencia 0; sin push). Sigue: S3 minado de julio | `docs/fases/F07_implementacion/ESTADO.md` |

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
