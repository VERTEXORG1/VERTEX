# Fase 0 · Diagnóstico de la captura de datos en VERTEX

Fecha: 28/11/2026. Fuente: el repositorio (`database/`, `apps/backend/`, `firmware/`) y `CLAUDE.md`. No cambié código ni la base; este documento solo describe lo que existe hoy.

## 1. Tablas de adquisición

Creadas en `V003__create_acquisition_and_calculation.sql`; V010 añadió tres columnas a `Dispositivos`.

| Tabla | Columnas clave | Para qué la uso hoy |
|---|---|---|
| `Dispositivos` | `dispositivo_id`, `codigo` (único), `tipo` (`SIMULADOR`, `GATEWAY`, `PLC`, `SENSOR_STANDALONE`), `activo`; V010: `equipo_id` (CERO dueño del dispositivo), `clave_hash` (SHA-256 de la clave), `ultimo_contacto` | Un registro: `ESP32-CERO011-01` → CERO-011, tipo `SENSOR_STANDALONE` |
| `Sensores` | `sensor_id`, `dispositivo_id`, `variable_id`, `equipo_id`, `motor_id`, `codigo` (único), `activo` | Sensores de la demo (p. ej. `SEN-CORR-CERO010-M2`). No guarda el código ROM de una sonda DS18B20 |
| `PaquetesAdquisicion` | `paquete_id`, `dispositivo_id`, `packet_id` (único por dispositivo), `received_time`, `num_registros`, `estado`, `provenance` (`SIMULADA` / `REAL`) | Una fila por lote del ESP32 |
| `RegistrosOriginales` | `registro_id`, `paquete_id`, `dispositivo_id`, `record_id` (único por dispositivo), `raw_payload` (JSON tal como llegó), `received_time` | Una fila por lectura nueva; `record_id` = `event_time` del RTC. Inmutable para la aplicación |
| `Mediciones` | `medicion_id`, `variable_id`, `equipo_id`, `motor_id`, `sensor_id`, `registro_id`, `valor`, `unidad`, `event_time` (hora en la fuente, UTC), `received_time`, `provenance`, `calidad`, `modificada` | Una fila por variable y lectura. Índices `IX_Mediciones_MotorVar_Tiempo` y `IX_Mediciones_Equipo_Tiempo` (V006) |
| `ConflictosAdquisicion` | `conflicto_id`, `medicion_id`, `tipo_conflicto`, `detalle`, `resuelto` | Preparada, sin lógica ni uso |

Relacionadas: `MedicionesModificacion` (cambios a mediciones simuladas), `Variables` (catálogo de 8 variables + `NIVEL_BATERIA` de V009, sin aplicar), `EquipoMotorHistorial` (qué motor estaba montado en cada CERO y cuándo).

## 2. Procedimientos `sp_vx_*` (`database/procedures/`)

| Grupo | Procedimiento | Qué hace |
|---|---|---|
| Captura (V010) | `sp_vx_dispositivo_credencial` | Devuelve el `clave_hash` de un dispositivo activo de un CERO activo |
| | `sp_vx_captura_lote_recibir` | Guarda un lote (ver §4) |
| Estados | `sp_vx_resumen_estados` | Calcula Encendido / Apagado / Evento / Mantenimiento, ciclos y bloques |
| | `sp_vx_estados_recalcular`, `sp_vx_resumen_estados_cache`, `fn_vx_estados_parametros` | Caché de estados (V008, sin aplicar; la API no la usa) |
| Tendencia | `sp_vx_tendencia_variable` | Estadísticas por intervalo de una variable con el motor encendido |
| | `sp_vx_get_serie_variable` | Puntos sueltos con historial de cambios (no lo usa el dashboard) |
| Horas | `sp_vx_get_horas_motor` | Horas por motor y equipo desde `ResultadosIndividuales` |
| Mantenimiento | `sp_vx_registrar_intervencion` | Registra una intervención y puede cerrar el ciclo del motor |
| Identidad (V007) | `sp_vx_login_obtener_usuario`, `sp_vx_login_registrar_resultado`, `sp_vx_password_cambiar`, `sp_vx_password_restablecer_admin`, `sp_vx_usuario_crear` | Login, bloqueo y usuarios |
| Demo | `sp_vx_modificar_medicion_demo`, `sp_vx_restablecer_demo` | Solo en `VERTEX_DEMO` y solo sobre datos simulados |

Los logins de la aplicación (`app_demo_user`) solo tienen `SELECT` / `EXECUTE` con `DENY INSERT/UPDATE/DELETE`; escriben únicamente a través de estos procedimientos (encadenamiento de propiedad en `dbo`).

## 3. Rutas de la API (`apps/backend/src/app.ts`)

| Ruta | Autenticación | Uso |
|---|---|---|
| `GET /health` | ninguna | Estado del backend y de la base |
| `POST /api/identity/login`, `POST /api/identity/password/cambiar` | usuario / token | Acceso |
| `GET /api/identity/usuarios`, `/roles`; `POST /usuarios`, `/usuarios/:id/restablecer` | token + rol ADMINISTRADOR o ING_MANTENIMIENTO (+ reautenticación al modificar) | Administración de usuarios |
| `GET /api/equipos/:codigo` y `/bateria`, `/bloques`, `/resumen`, `/mediciones` | **ninguna todavía** | Dashboard |
| `POST /api/captura/lotes` | dispositivo (`X-Dispositivo` + `Bearer <clave>`) | ESP32 |

## 4. El endpoint real del ESP32

- `POST /api/captura/lotes` (`src/domains/captura/`), en `https://vertex.sinerbyte.com`.
- Cuerpo: 1 a 120 lecturas `{ equipo, seq, event_time, lecturas: { CODIGO: número | null } }`, todas del CERO del dispositivo.
- Node valida y llama a `sp_vx_captura_lote_recibir`, que por lote crea una fila en `PaquetesAdquisicion`; por lectura nueva, una en `RegistrosOriginales`; y una en `Mediciones` por variable con valor (`equipo_id` del CERO, `motor_id` según `EquipoMotorHistorial`, `provenance = 'REAL'`).
- Duplicados: un lote reenviado no inserta nada (único por dispositivo + `record_id`, y nunca dos mediciones del mismo CERO, variable y `event_time`).
- Lecturas imposibles (hora inválida, variable desconocida) cuentan como rechazadas, pero responde 200 para que el dispositivo vacíe su memoria.
- Firmware: `firmware/vertex_prueba_envio/` (ETAPA 4): una lectura por minuto con la hora del DS3231, lote cada 5 min, cola de 24 h.

**Límite para la Opción B:** hoy el modelo es "un dispositivo = un CERO" (`Dispositivos.equipo_id`). No hay tablas de cajas, tomas, puertos ni códigos ROM de sondas.

## 5. Qué datos son reales y cuáles demo

| Datos | Origen | Detalle |
|---|---|---|
| **Reales** | ESP32 `ESP32-CERO011-01` → CERO-011, desde el 24/11/2026 | Solo temperatura (DS18B20). `CORRIENTE_MOTOR` llega en 0 (no hay sensor). CERO-011 es un equipo de prueba, no un equipo de planta |
| **Demo** | `seed-mediciones.ts` y seeds `02`–`03` | 654.470 mediciones simuladas de CERO-010, 13/07–14/10/2026 (`provenance = 'SIMULADA'`) |

Conteo verificado en `VERTEX_DEMO` del servidor (consulta de solo lectura, 29/11/2026 04:17 UTC):

| Equipo | Origen | Mediciones | Desde | Hasta (UTC) |
|---|---|---|---|---|
| CERO-010 | SIMULADA | 654.470 | 13/07/2026 00:00 | 14/10/2026 03:59 |
| CERO-011 | REAL | 754 (377 lecturas × 2 variables) | 24/11/2026 15:00 | 28/11/2026 01:50 |
| **Total** | | **655.224** | | |

- Lecturas reales: 377 de temperatura (22,38–84,38 °C) y 377 de corriente, todas en 0. Llegaron en 71 lotes; 0 conflictos.
- Último contacto del ESP32: 28/11/2026 01:50 UTC, unas 26 h antes de la consulta (el dispositivo no está enviando ahora).
- Los datos reales se guardan hoy en `VERTEX_DEMO`, junto a los simulados; los separa `provenance`.
- `VERTEX_REAL` está vacía y aún no tiene V007, V010 ni el registro del dispositivo.
- La tendencia de CERO-011 muestra todas sus lecturas por el complemento provisional PRUEBA-CERO011, porque el cálculo normal exige corriente > 0.

## 6. Requisito del usuario para la nueva interfaz (28/11/2026)

- Cada sonda tendrá una huella propia (el código ROM de 64 bits de la DS18B20). El ESP32 la leerá y la enviará con cada lectura.
- Desde la consola de administrador asignaré esa huella a un CERO (p. ej., "esta sonda es del CERO-011"). Desde entonces, cada vez que la sonda esté conectada, sus lecturas se guardarán a nombre de ese CERO.
- La asignación se podrá cambiar en los dos sentidos:
  - otra sonda para un CERO (cuando la sonda falle y se reemplace);
  - otro CERO para una sonda (llevar la sonda de un CERO parado a uno que trabaja, sin repuesto a la mano).
- La interfaz deberá mostrar, registrar y permitir modificar todas las tablas de adquisición (dispositivos, sondas, asignaciones y, según la opción que elija, cajas y tomas), con historial de quién cambió qué y cuándo.
- Hoy nada de esto existe en la base (ver §4): se propondrá en la Fase 2a, sin modificar migraciones ya aplicadas.
