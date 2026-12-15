# VERTEX · Backend

> Detalle técnico de esta carpeta, movido desde el `CLAUDE.md` raíz el 28/11/2026. Claude Code lo carga solo al trabajar aquí; lo general (reglas, fases, servidor) está en el `CLAUDE.md` raíz.

## Backend (`apps/backend`) — Express 5 + TypeScript, `mssql`, `bcrypt`, `jsonwebtoken`
- `src/main.ts`: abre el puerto **3000** enseguida y conecta el pool global de `mssql` con `conectarConReintentos` (`src/shared/db.ts`): nunca se rinde, espera 2, 4, 8, 16, 32 s y luego 60 s entre intentos, y muestra cada intento en su ventana. Mientras no conecta, las rutas de datos responden 503.
- `src/app.ts`: JSON, CORS (`CORS_ORIGIN`) y `GET /health` → `{ status: "ok", db: "conectada" | "sin conexión" }` (`estadoBase()`: `SELECT 1` real con límite de 3 s).
- **`POST /api/identity/login`**
  - Body: `{ credential, password }`, donde `credential` es el email **o** el `username`.
  - Busca un usuario activo en `dbo.Usuarios` y sus roles en `dbo.UsuarioRoles` / `dbo.Roles`, y compara con bcrypt.
  - Respuestas: 200 `{ token }`, 400 si faltan datos, 401 `{ error: "Credenciales inválidas" }`.
  - JWT: `{ userId, email, username, rol: string[] }`, vence en `JWT_EXPIRES_IN` (8h).
  - Si el usuario no existe también ejecuta bcrypt, para que el tiempo de respuesta no delate qué usuarios existen.
- **`GET /api/equipos`** (30/11/2026): `{ equipos: [{ codigo, nombre, linea, caja, toma }] }`, los CEROS activos con al menos una lectura y dónde están conectados hoy (`linea`/`caja`/`toma` null si no están en ninguna toma). Solo ejecuta `dbo.sp_vx_equipos_listar` (`findEquipos`). Lo usa el árbol del dashboard; cualquier rol con sesión.
- **Cambios de estado** (30/11/2026, `src/domains/cambios-estado/`): temporizador de 5 min (`main.ts`, y al abrir la lista) que ejecuta `sp_vx_cambios_estado_detectar`; rutas solo ADMINISTRADOR para listar (`sp_vx_cambios_estado_listar`: pendientes, historial y cortes) y clasificar (`sp_vx_cambio_estado_clasificar`). `GET /api/equipos` devuelve también los CEROS sin toma (`disponible`). Pruebas en `tests/cambios-estado.spec.ts`.
- **`GET /api/equipos/:codigo`** (`src/domains/equipos/`): busca un equipo activo en `dbo.EquiposCero` junto con su área.
  - 200 `{ encontrado: true, codigo, nombre, area }`.
  - 404 `{ encontrado: false, mensaje: "Equipo no encontrado" }`.
  - 503 `{ encontrado: false, mensaje: "Sin conexión a la base de datos" }` si SQL Server no responde.
  - Todas las rutas `/api/equipos/*` exigen token (`authenticate` en `equipos.routes.ts`, desde F04): 401 sin token o con token inválido, 403 con contraseña temporal. Pruebas en `equipos/tests/equipos.spec.ts`.
- **El cálculo de estados vive en `dbo.sp_vx_resumen_estados`** (ver Base de datos); Node solo lo ejecuta (`ejecutarResumenEstados` en `equipos.service.ts`). No hay lógica de estados en Node ni en el frontend.
- **Período** (`leerPeriodo` en el controller, tipo `Periodo` en el service) en `/resumen`, `/bloques` y `/mediciones`:
  - `?dias=N` (1 a 3650): de `MAX(event_time) - N días` al último registro;
  - `?desde=AAAA-MM-DD&hasta=AAAA-MM-DD`: días UTC con los dos extremos incluidos (hasta las 24:00 de `hasta`), recortado al último registro;
  - sin parámetros: toda la historia (`/resumen` exige uno de los dos).
  - 400 si no son válidos; 404 / 503 / 500 con `{ mensaje }`. Nunca se usa el reloj del servidor.
- **`GET /api/equipos/:codigo/bloques`**: lo usa el dashboard para la dona y la tabla (una sola ejecución del SP).
  - 200 `{ fecha_referencia, desde, primer_registro, ultimo_registro, horas: { ENCENDIDO, APAGADO, EVENTO, MANTENIMIENTO }, estado_actual, bloques: [{ inicio, fin, duracion_min, segmento, regla, marcas }], ciclos: [{ inicio, fin, completo, horas, tramos: [{ inicio, fin, segmento, regla, marcas }] }] }`, bloques del más reciente al más antiguo.
  - `ciclos`: los ciclos **completos** que toca el período (del fin del mantenimiento anterior al fin del que lo cierra, o al último registro si sigue en curso, `completo: false`), del más antiguo al más reciente, con sus horas y bloques sin recortar. El SP se ejecuta con `@ciclos = 1`.
- **`GET /api/equipos/:codigo/resumen`**: horas por estado más el detalle de cálculo (el dashboard ya no lo usa).
  - 200 `{ fecha_referencia, desde, primer_registro, ultimo_registro, horas, estado_actual, ciclos, mantenimientos }`.
  - `ciclos`: `{ inicio, ultimo_registro, registros_encendido, registros_encendido_con_evento, porcentaje, estado_evento, estado_evento_desde, primera_marca }`; `mantenimientos`: `{ inicio, fin, duracion_min }`.
  - Sin mediciones (CERO-011): `fecha_referencia: null`, horas en cero y listas vacías.
- `GET /api/equipos/:codigo/intervalos` ya no existe (leía `IntervalosFuncionamiento`).
- **`GET /api/equipos/:codigo/bateria`**: `{ nivel, event_time, aviso_pct }`, la última lectura de `NIVEL_BATERIA` del CERO (`equipo_id` del CERO, no del motor) y `ConfiguracionSistema.BATERIA_AVISO_PCT`; `nivel: null` sin lecturas o sin V009; 404 si el equipo no existe.
- **`GET /api/equipos/:codigo/mediciones?variable=CODIGO`** + período: estadísticas por intervalo de una variable, solo con el motor encendido. Solo ejecuta `dbo.sp_vx_tendencia_variable`.
  - Equipos de prueba (`PRUEBA-CERO011`): tras el SP, `conLecturasPrueba` sustituye `puntos` por una consulta directa a `Mediciones` sin filtro de encendido (mismo intervalo y umbral) y añade `dispositivo: { codigo, ultimo_contacto }` (`Dispositivos`).
  - `variable`: CORRIENTE_MOTOR, TEMPERATURA_MOT, VIBRACION_MOT, VOLTAJE_MOTOR, FRECUENCIA_RED, POTENCIA_MOT o RPM_MOTOR; si no, 400.
  - 200 `{ variable, unidad, fecha_referencia, desde, minutos_punto, umbral: { min, max, habilitado } | null, puntos: [{ inicio, dia, promedio, minimo, maximo, lecturas, marcas }] }`.
- `requestTimeout` de `mssql`: 30 s (`main.ts`); "Todo" puede tardar varios segundos.
- Errores de base (`errorDeBase` en `equipos.service.ts`), ambos 503: sin conexión → "Sin conexión a la base de datos"; consulta que agota el `requestTimeout` (`RequestError` con `ETIMEOUT`) → "La base de datos tardó demasiado en responder".
- **Identidad (Fase B, ADR 0007, commits `9a475da` y `6ddee65`):**
  - middlewares `authenticate`, `authorize` y `reauthenticate` (`src/shared/middleware/`), usados en las rutas de identidad;
  - el login devuelve `{ token, debe_cambiar }`; con contraseña temporal el token solo sirve para `POST /api/identity/password/cambiar`;
  - bloqueo de 15 minutos tras 5 fallos, por usuario y por IP (contados en `Auditoria.ip_origen`); 429 solo por IP, 401 genérico en los demás casos;
  - `GET /usuarios` y `/roles`, `POST /usuarios` y `POST /usuarios/:id/restablecer` solo para ADMINISTRADOR e ING_MANTENIMIENTO, con reautenticación; contraseña temporal generada por el servidor y mostrada una sola vez;
  - reglas en los procedimientos de V007 (`sp_vx_login_*`, `sp_vx_password_*`, `sp_vx_usuario_crear`); bcrypt de 12 rondas en Node, también en el `DUMMY_HASH`;
  - pruebas: `npm test` (Vitest + Supertest, repositorio en memoria en `identity/tests/fakeRepositorio.ts`).
- **`POST /api/captura/lotes`** (`src/domains/captura/`, 24/11/2026): recibe los lotes del dispositivo de captura (ESP32).
  - Autenticación del dispositivo, no de usuario: `X-Dispositivo: <codigo>` y `Authorization: Bearer <clave>`; Node compara el SHA-256 de la clave con `Dispositivos.clave_hash` (`sp_vx_dispositivo_credencial`, `timingSafeEqual`). Dispositivo inexistente o clave errónea: el mismo 401.
  - Body: lista de 1 a 120 lecturas `{ equipo, seq, event_time: "…Z", lecturas: { CODIGO: número | null } }`, todas del CERO del dispositivo (si no, 400).
  - Lecturas imposibles de guardar (hora < 2026, > 10 min en el futuro o inválida, variable fuera del catálogo, valor no numérico) cuentan como `rechazadas` pero se responde 200: el dispositivo solo borra su memoria con un 2xx y, si no, reenviaría para siempre.
  - 200 `{ recibidas, nuevas, duplicadas, rechazadas, mediciones }`; 503 sin base (el dispositivo reintenta).
  - Guarda con `sp_vx_captura_lote_recibir`; Node no tiene lógica de duplicados. Pruebas en `captura/tests/captura.spec.ts`.
- Pendiente:
  - V007 y sus cinco procedimientos están aplicados en `VERTEX_DEMO`, no en `VERTEX_REAL`;
  - el resto de dominios (mantenimiento, auditoría): sus archivos vacíos se borraron el 18/11/2026 (también los 6 `*.spec.ts` vacíos, `packages/shared` y `docker-compose.yml`, vacíos); se crearán al implementarlos.
- La autenticación final será contra el Directorio Activo corporativo; la tabla de usuarios es para la demo.

## Cambios por fase

Una línea por fase que toque esta carpeta: código de fase, fecha, archivos y qué cambió. Para corregir una fase, leer solo su línea y esos archivos.

| Fase | Fecha | Archivos | Cambio |
|---|---|---|---|
| E0 | hasta 30/11/2026 | (toda la carpeta) | Versión entregada y sustentada en el semestre; punto de partida. |
| F04 | 29/11/2026 | `src/domains/equipos/equipos.routes.ts`, `src/domains/equipos/tests/equipos.spec.ts`, `vitest.config.mts` | Etapa 0: token obligatorio en `/api/equipos/*`. |
| F04 | 29/11/2026 | `src/domains/admin-sondas/` (routes, controller, service, tests), `src/app.ts`, `vitest.config.mts` | Etapa 1: rutas `/api/admin/*` (opción A/B y sondas), solo ADMINISTRADOR (D1); 409 si el traslado no se confirma. |
| F04 | 30/11/2026 | `src/domains/admin-planta/` (routes, controller, service, db, tests), `src/shared/middleware/reauthenticate.ts`, `src/domains/admin-sondas/*`, `src/app.ts`, `vitest.config.mts` | Etapa 2: rutas `/api/admin` de distribución, árbol, cajas, nodos, tomas e inversores (contrato en `docs/fases/F04_implementacion/etapa2_contrato_api.md`); `reautenticarSiConfirma`: los traslados de nodo, inversor y sonda piden la contraseña propia. |
| F04 | 30/11/2026 | `src/domains/equipos/{equipos.routes,equipos.controller,equipos.service}.ts`, `tests/equipos.spec.ts` | `GET /api/equipos` para el árbol del dashboard (`sp_vx_equipos_listar`); 401 sin sesión, 503 sin base. |
| F04 | 30/11/2026 | `src/domains/cambios-estado/` (routes, controller, service, tests), `src/domains/equipos/{equipos.service.ts,tests/equipos.spec.ts}`, `src/app.ts`, `src/main.ts`, `vitest.config.mts` | Punto 2 (commit `99a47b0`): cambios de estado por toma con temporizador de 5 min; `/api/equipos` con `disponible`. |
| F07 | 05/12/2026 | `src/domains/admin-espacio/tests/admin-espacio.spec.ts` | S0: el límite que devuelve el procedimiento pasa a `LIMITE_10GB` (el servicio lo devuelve tal cual) |
| F07 | 05/12/2026 | `src/domains/retencion/` (archivo-formato, db, service, tests), `scripts/retencion-cerrar-mes.ts`, `src/domains/captura/{captura.controller,captura.repository}.ts` + prueba, `src/domains/cambios-estado/cambios-estado.service.ts` + prueba, `vitest.config.mts` | S2: cierre del mes (archivo `VX-CSV-1` por línea con SHA-256 → copias simuladas → restaurar en `VERTEX_RESTAURA_*` y comparar, también por tabla → archivar → purgar; solo en `VERTEX_PRUEBA`); vuelta de 5 min con sesiones, cambios de estado y paros; captura: nodo sin CERO → 400; la prueba de captura vuelve a correr |
| F07 | 10/12/2026 | `src/domains/captura/{captura.repository,captura.controller}.ts` | S3 regla de sonda: la captura pide `@con_alarma = 1` y responde `alarma: [{inversor_en_caja, toma_en_caja, desde, ventanas}]` (vacío = apagar baliza); respuesta anterior sin cambios |
| F07 | 10/12/2026 | `src/domains/admin-minado/{admin-minado.routes,controller,repository}.ts`, `src/app.ts` | Registro del minado (V033): `/api/admin/minado/{resumen,errores,columnas-fecha,errores/:id/accion,revisar}` solo ADMINISTRADOR; acciones y revisión vía `sp_vx_minado_accion` / `sp_vx_minado_revisar` (revisar con espera de 5 min) |
| F07 | 10/12/2026 | `src/domains/admin-modelos/` (routes, controller, service, repository, `tests/`), `admin-espacio/{service,controller,routes}` + prueba, `admin-planta.db.ts` (`ejecutarConsulta`), `identity/{identity.service,types/auth.types}.ts` + prueba, `src/app.ts`, `vitest.config.mts` | Administración C3: `GET /api/admin/modelos`, `GET /api/admin/cierres` (mes, archivos, huella, copias), `/espacio` con `grupos` y `limiteMb`; token con claim `nombre` y `correo: null` |
| F07 | 09/12/2026 | `src/domains/arbol/` (routes, controller, service, repository, `tests/arbol.spec.ts`), `src/app.ts`, `vitest.config.mts` | S4 piezas comunes: `GET /api/arbol` (líneas, cajas, CEROS, estado desde `SesionesMarcha`) |
| F07 | 09/12/2026 | `src/domains/series/` (routes, controller, service, repository, `tests/series.spec.ts`), `src/app.ts`, `vitest.config.mts` | S4 contrato de series: `GET /api/series` (variable por CERO y toma, paso 5/15/60/240 min, nominal/umbrales, eventos FALLA/SOBRECARGA/ALARMA/REARME) y `GET /api/dashboard/resumen` (horas por estado, ciclos, info, bloques, ubicación, `info.bateria` solo ADMINISTRADOR desde `LecturasNodo5min.bateria_pct`); < 0,5 s con julio |
| F07 | 10/12/2026 | `src/domains/periodo/` (nuevo), `src/domains/equipos/{ficha.repository,ficha.service,ficha.controller}.ts` + `tests/ficha.spec.ts`, `equipos.routes.ts`, `src/app.ts`, `vitest.config.mts` | `GET /api/periodo/momento` (CERO activo = lecturas del inversor en marcha atribuidas por sonda; caja activa; lote del período; línea por `CalendarioLineas`, sin filas = activa) y `GET /api/equipos/:cero/ficha` (motores, sondas, tomas, baliza, lugar, señales y serie del inversor, mantenimiento, componentes) |
| F07 | 11/12/2026 | `src/domains/bandeja/` y `src/domains/mantenimiento/` (nuevos, solo lectura, con `tests/`), `src/app.ts`, `vitest.config.mts` | `GET /api/bandeja?linea&desde&hasta` y `/api/bandeja/caso/:id/serie` (CambiosEstado, EventosInversor, AvisosLecturasSinIdentificar, Paros; pareto; serie de LecturasInversor5min); `GET /api/mantenimiento?desde&hasta` (ciclo por CERO al corte: calendario SAP contra horas reales, órdenes, repuestos, personal) y `/api/mantenimiento/kpi?mes=` (MTBF, MTTR, preventivo a tiempo) |
| F07 | 10/12/2026 | `src/domains/admin-roles/` y `src/domains/admin-tablas/` (nuevos, con `tests/`), `src/app.ts`, `vitest.config.mts` | Administración tanda 2: `GET/PUT /api/admin/roles` (matriz de permisos por pestaña, sp_vx_permisos_pestana_*), `GET /api/admin/tablas`, `/tablas/:tabla` (lista blanca de 60 tablas, sin columnas sensibles) y `GET/POST /api/admin/parametros` (sp_vx_parametro_guardar); solo ADMINISTRADOR |
| F07 | 10–11/12/2026 | `domains/admin-tablas/{tablas.formularios.ts (nuevo),admin-tablas.{repository,service,controller,routes,types}.ts,tests/admin-tablas.spec.ts}` | Tanda 2c: GET `/api/admin/tablas/:tabla/formulario`, POST `…/filas` (una transacción), PUT `…/filas/:id` (VAE) con los SP de cada tabla (2c-1 Energía 6, 2c-2 Planta 7, 2c-3 Red 3, 2c-4 Parámetros 3); ganchos porFila/clave, vacioDesliga, vacioValor, min/max, spSegun |
| F07 | 11/12/2026 | `domains/admin-tablas/{tablas.formularios,admin-tablas.service,admin-tablas.repository,tablas.catalogo,admin-tablas.types}.ts`, `tests/admin-tablas.spec.ts`, contrato `frontend/src/contracts/tablas.ts` | Tablas: Personal, Repuestos, PlanesMantenimiento, CausasParo y CapacidadLineaFormato pasan `@motivo` al SP (sin `sinMotivo`); Usuarios (VAE solo editar, `sinAlta`, POST 405, sp_vx_usuario_guardar), ProduccionProductos y ProduccionFormatos (VAE, sp_vx_producto_guardar / sp_vx_formato_guardar) con editor |
| F07 | 13/12/2026 | `src/domains/**` (22 dominios), `src/shared/ids.ts` (nuevo) | Día 4 (28.ª): todo el backend a los objetos `_v2` y tablas `v2.*` (VERTEX_V2): llaves numéricas, JSON con nombres nuevos; cambios por ruta en `docs/fases/F07_implementacion/CAMBIOS_API_V2_*.md`; batería del CERO = `Balizas.pila_pct`; login aún en los SP viejos hasta aplicar sus `_v2` |
| F07 | 11/12/2026 | `domains/admin-tablas/{tablas.formularios,admin-tablas.repository}.ts`, `tests/admin-tablas.spec.ts` | Mejora 22: baja lógica de productos; campo `activo` (bit) en el formulario de ProduccionProductos y en sus filas editables (`p.activo`); la fuente de opciones `productos` solo ofrece `activo = 1` (historial sin filtro). Requiere la columna y `@activo` en `sp_vx_producto_guardar` (database) |
| F07 | 14/12/2026 | `domains/{arbol,red,mantenimiento}/*`, `domains/produccion/{c3.repository,c3.service}.ts`, `domains/energia/{energia.repository,energia.service}.ts` y sus pruebas | Árbol con `datosHasta` y líneas apagadas, Red con `lineasApagadas`, Mantenimiento con pendientes; consultas de Producción (CEROS solo de los lotes elegidos, detalle en un lote SQL) y Energía (`leerEnergia` devuelve `{ceros, otros}` en una pasada) más rápidas, mismas respuestas |
| F07 | 14/12/2026 | `domains/energia/{energia.repository,energia.service,energia.types}.ts` y su prueba | Energía C3: `equipos[].horas` y `porLinea` (tramos: horas corregidas por su envío cada 20 min) y `flujo.horasPeriodo`; `flujo.totalKwh` y `lineas` siguen siendo solo CEROS |
| F07 | 14/12/2026 | `src/domains/energia/` (repository, service, types, tests) | Energía C3: `lote`+`desde`/`hasta` recorta el lote al período (400 si no se cruzan); en modo mes `lotes[].kwhPeriodo` (kWh de su línea en el período, una sola consulta `leerEnergiaLotes`) y `sinLote[]` (kWh de línea − Σ lotes: cambios de producto). |
| F07 | 14/12/2026 | `src/domains/produccion/{c3.repository,c3.service,c3.types,c3.controller}.ts` y `tests/c3.spec.ts` | Producción C3: `GET /api/produccion/c3?lote=` y cada fila de flujo gana `lotesMes` (todos los lotes de la línea en el período, m² del cierre × piezas dentro ÷ piezas del lote vía `leerPiezasLote`, kWh por ventana exacta de Energía), `sinLoteKwh` y `loteElegidoId`; sin lote la fila suma los lotes y su kWh es el total de la línea (como Energía); `flujo.m2Total` = todos los lotes y no cambia al elegir; 400/404 del lote |
| F07 | 14/12/2026 | `domains/produccion/{c3.service,c3.repository}.ts` y su prueba | Producción C3: la dona (`avance`) es el avance del lote al terminar el período: 100 si ya terminó; si sigue, lo acumulado desde su inicio ÷ lo programado |
