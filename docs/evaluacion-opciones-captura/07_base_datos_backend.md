# 07 · Base de datos y backend: modelo para las opciones A y B

Fecha: 28/11/2026. Rol: arquitecto de base de datos y backend. Solo leí `database/` (V001–V010, `R__sp_vx_captura_lote_recibir`), `apps/backend/src/domains/captura/` y el diagnóstico; no modifiqué nada ni consulté servidores. Todo lo que propongo son migraciones nuevas (V011+) y procedimientos `sp_vx_*`; la aplicación sigue escribiendo solo por procedimientos (DENY INSERT/UPDATE/DELETE, encadenamiento de propiedad en `dbo`). Las cifras de volumen son estimados míos, no medidas, salvo donde indico.

## 1. Alcance del rol

Evalué qué cambia en el modelo, en el contrato de `/api/captura/lotes`, en `sp_vx_resumen_estados`, en el volumen y en la auditoría para cada opción. No comparo costo de hardware ni recomiendo una opción. Observación de partida: hoy `sp_vx_captura_lote_recibir` fija `equipo_id = Dispositivos.equipo_id` y el controlador rechaza con 400 todo lote cuyo `equipo` no sea el del dispositivo. Ese acoplamiento "dispositivo = CERO" es lo que hay que romper en ambas opciones, porque el requisito del usuario (la sonda identifica al CERO y la asignación cambia con historial) ya lo exige en A.

## 2. Modelo común (sirve a A y a B)

Migración propuesta **V011 – identidad de sondas y asignaciones**, igual para las dos opciones:

| Tabla | Columnas clave | Nota |
|---|---|---|
| `Sondas` | `sonda_id` (PK), `rom` BINARY(8) UNIQUE (código ROM 64 bits), `rom_hex` calculada, `tipo` (`DS18B20`, `VIBRACION`…), `estado` (`ACTIVA`, `BAJA`, `EXTRAVIADA`), `creada_en`, `observacion` | El ROM es único por construcción del fabricante; se valida el byte de familia (0x28) y el CRC-8 en el backend, no en SQL. Una sonda nunca se borra: pasa a `BAJA`. |
| `AsignacionSondaCero` | `asignacion_id`, `sonda_id` FK, `equipo_id` FK, `vigente_desde` DATETIME2(3), `vigente_hasta` NULL, `motivo`, `usuario_id`, `creada_en` | Historial con vigencia. Restricciones: a lo sumo una fila abierta (`vigente_hasta IS NULL`) por sonda y una por CERO (índices únicos filtrados); sin traslapes (lo verifica el procedimiento con `UPDLOCK, HOLDLOCK`). |
| `AuditoriaAsignaciones` (o reutilizar `Auditoria` de V004) | `usuario_id`, `accion`, `antes` JSON, `despues` JSON, `ip_origen`, `fecha` | Ver §8. |

Procedimientos nuevos (todos con reautenticación en Node, igual que usuarios): `sp_vx_sonda_registrar`, `sp_vx_sonda_asignar(@rom, @equipo_codigo, @desde, @motivo, @usuario)` (cierra la vigencia anterior de la sonda y del CERO en la misma transacción: cubre los dos sentidos del requisito, "otra sonda para un CERO" y "otro CERO para una sonda"), `sp_vx_sonda_desasignar`, `sp_vx_sonda_baja`, `sp_vx_cero_resetear` (cierra la vigencia y deja el CERO sin sonda; no borra mediciones) y lecturas `sp_vx_asignaciones_listar` y `sp_vx_asignacion_historial`.

**Resolución de `equipo_id` por instante.** Mismo patrón que `EquipoMotorHistorial` (ya usado en el procedimiento de captura): para cada lectura, `equipo_id` = la fila de `AsignacionSondaCero` con `sonda_id` del ROM, `vigente_desde <= event_time` y (`vigente_hasta IS NULL OR vigente_hasta > event_time`). `motor_id` se resuelve igual que hoy a partir de ese `equipo_id`. Consecuencia útil: una asignación registrada tarde con `vigente_desde` retroactivo permite reubicar lecturas que estaban en cuarentena (§5). Las mediciones ya guardadas con `equipo_id` no se reescriben (`Mediciones` se trata como inmutable); si una asignación se corrige hacia atrás, se corrige con un procedimiento de reasignación auditado sobre lecturas que aún estén en cuarentena, nunca sobre las ya publicadas [decisión pendiente, §7].

**Dispositivos.** Se conserva `Dispositivos` (autenticación por `clave_hash`); `equipo_id` pasa a ser opcional y se deja obsoleto, y `tipo` gana los valores `NODO_A` y `NODO_B`.

## 3. Opción A (un dispositivo por CERO que viaja)

- Modelo mínimo: V011 basta. `Dispositivos` identifica el ESP32 (como hoy); la sonda por ROM identifica al CERO. El dispositivo ya no es "del CERO": viaja con el equipo y la verdad del CERO sale del ROM de la sonda (o, si el usuario prefiere, del dispositivo; ver pendiente). Las mediciones de vibración (ADXL345) y corriente (SCT-013) del mismo dispositivo heredan el CERO de la sonda presente en ese lote, porque no tienen ROM propio.
- Hallazgo: si el dispositivo es el que viaja y la sonda también, hay dos identidades; hay que definir cuál manda. Propongo que el lote lleve ambas (`dispositivo` en el encabezado, `rom` en el cuerpo) y que el CERO se derive del ROM, con `Dispositivos.equipo_id` solo como valor de respaldo mientras no haya asignación (compatibilidad con el prototipo actual).
- Sin tabla de tomas ni cajas. `Nodos` no se usa.

## 4. Opción B (nodo ESP32 fijo por caja de inversores)

Migración adicional **V012 – infraestructura fija** (solo B):

| Tabla | Columnas clave | Nota |
|---|---|---|
| `CajasInversores` | `caja_id`, `codigo` (p. ej. L3-C07), `linea`, `posicion`, `activa` | 60 filas para el cálculo (6 líneas × 10 cajas). |
| `Nodos` | `nodo_id`, `caja_id` UNIQUE, `dispositivo_id` FK a `Dispositivos`, `firmware`, `ultimo_contacto`, `enlace` (`WIFI`, `CELULAR`) | Un nodo por caja; el nodo es un `Dispositivos` más (misma autenticación). Sustituir un nodo por avería = cambiar `dispositivo_id`, con historial. |
| `Tomas` | `toma_id`, `caja_id` FK, `puerto` (1/2), `direccion_modbus` TINYINT, `inversor_id` FK, `activa` | 120 filas. Único (`caja_id`, `puerto`). |
| `Inversores` | `inversor_id`, `fabricante`, `modelo` (GA500…), `serie`, `perfil_registros_id` FK | Un inversor está fijo en una toma; si se cambia, se registra con vigencia (tabla `TomaInversorHistorial`, misma idea que `EquipoMotorHistorial`). |
| `PerfilesRegistros` | `perfil_id`, `modelo`, `mapa` JSON (variable → registro Modbus, escala, unidad) | Para inversores no GA500: un perfil nuevo, sin cambiar firmware ni esquema (el nodo lee el perfil o el backend lo aplica a valores crudos). |
| `AsignacionTomaCero` | no es tabla maestra: **vista derivada** (`vw_toma_cero_vigente`) | El CERO de una toma en un instante = el CERO cuya sonda estuvo presente en esa toma. Hay que registrar la presencia: el nodo informa en cada lectura qué ROM ve en el puerto (`toma`, `rom`); se guarda `TomaPresencia (toma_id, sonda_id, visto_desde, visto_hasta)` mantenida por el procedimiento de captura (abre y cierra tramos cuando cambia el ROM visto). Así la asignación toma-CERO se deriva, no se teclea, y la consola solo administra sonda ↔ CERO. |

**Resolución por instante.** Para una lectura del inversor de la toma T en el instante t: se busca en `TomaPresencia` la sonda presente en T en t, y de ahí el CERO por `AsignacionSondaCero`. Las variables del inversor (frecuencia, corriente, RPM estimada, voltaje, potencia, estado, fallas) se guardan en `Mediciones` con el `equipo_id` resultante. Las lecturas de temperatura y vibración, que viajan por el mismo cable, se resuelven con su propio ROM.

**Corriente sin sonda** (la luz roja del encargo): la toma tiene corriente > umbral pero `TomaPresencia` vacía. Debe quedar un registro (§5) además de la luz; si no, el dato del inversor no tiene a quién pertenecer.

**Hallazgo:** B cambia la unidad de decisión del CERO a un cruce de tres historiales (presencia de sonda en toma, asignación sonda-CERO, motor montado en el CERO). Es más expresivo, pero cada medición requiere dos resoluciones temporales; el costo se paga al ingerir, no al leer, porque `Mediciones` guarda el `equipo_id` ya resuelto.

## 5. Lecturas sin sonda asignada: cuarentena

Propongo no descartarlas ni publicarlas a un CERO inventado:

1. Nueva tabla `LecturasPendientes` (o uso de `ConflictosAdquisicion`, que hoy está sin lógica): `pendiente_id`, `dispositivo_id`, `rom`, `toma_id` NULL, `event_time`, `variable_id`, `valor`, `motivo` (`SONDA_SIN_ASIGNAR`, `SONDA_DESCONOCIDA`, `ROM_INVALIDO`, `CONFLICTO_ASIGNACION`, `TOMA_SIN_SONDA`), `resuelto`, `resuelto_en`. La lectura cruda sigue guardándose siempre en `RegistrosOriginales` (nada se pierde).
2. El procedimiento responde 200 igualmente (el dispositivo borra su memoria), con contadores nuevos `en_cuarentena` y `sondas_nuevas`.
3. Una sonda con ROM nunca visto se registra automáticamente en `Sondas` con estado `PENDIENTE` y aparece en la consola ("sondas por asignar"). Al asignarla con `vigente_desde` anterior, `sp_vx_cuarentena_liberar` mueve esas lecturas a `Mediciones` con `equipo_id` correcto (única excepción a la inmutabilidad, solo sobre lecturas aún no publicadas).
4. Conflicto (dos nodos reportan el mismo ROM en el mismo instante, o la misma sonda con dos CEROS): se guarda en `ConflictosAdquisicion` y no se publica ninguna de las dos hasta que un administrador resuelva.
5. Retención: purgar la cuarentena resuelta tras N días [PENDIENTE: definir N con el usuario].

## 6. Contrato de la API

Hoy: cuerpo = arreglo de lecturas; el CERO se toma de `equipo`; `lecturas` es un mapa `CODIGO → valor`.

**Versionado.** Propongo el encabezado `X-Contrato: 2` (ausente = versión 1, el ESP32 actual). La versión 1 sigue funcionando sin cambios mientras haya un dispositivo con `Dispositivos.equipo_id` informado; en 2 el cuerpo pasa a objeto `{ version: 2, lecturas: [...] }`. Un solo endpoint, dos validadores en `captura.controller.ts`.

**A (versión 2):**

```
{ "version": 2,
  "lecturas": [ { "seq": 5, "event_time": "...Z",
                  "rom": "28FF...", "lecturas": { "TEMPERATURA_MOT": 31.5, "VIBRACION_MOT": 1.2, "CORRIENTE_MOTOR": 3.1 } } ] }
```
El campo `equipo` desaparece (el servidor lo deriva del ROM); si llega y no coincide con la derivación se registra conflicto, no 400. Para compatibilidad: sin `rom`, se usa `Dispositivos.equipo_id` como hoy.

**B (versión 2, mismo endpoint, un lote por nodo):**

```
{ "version": 2,
  "lecturas": [ { "seq": 9, "event_time": "...Z",
                  "tomas": [ { "puerto": 1, "rom": "28FF...", "inversor": { "FRECUENCIA_RED": 41.2, "CORRIENTE_MOTOR": 3.8, "RPM_MOTOR": 1230, "ESTADO_MOTOR": 1, "falla": null },
                               "sonda": { "TEMPERATURA_MOT": 36.1, "VIBRACION_MOT": 0.9 } },
                             { "puerto": 2, "rom": null, "inversor": { "CORRIENTE_MOTOR": 0.0 }, "sonda": null } ] } ] }
```
Los tamaños suben: 2 tomas × ~10 variables por minuto; con 120 lecturas por lote el cuerpo puede pasar de ~25 kB, por lo que conviene bajar el máximo a 30–60 lecturas por lote o aceptar compresión `gzip` [decisión pendiente]. Duplicados: la clave pasa a (`dispositivo`, `record_id`) con `record_id = event_time` (igual que hoy) porque un nodo es un solo dispositivo; la medición se sigue deduplicando por (`equipo_id`, variable, `event_time`).

**Cambios de código en Node:** `VARIABLES_CAPTURA` ya contiene las variables que B necesita (frecuencia, potencia, RPM, estado); faltarían, en su caso, `FALLA_INVERSOR` (código numérico) y una variable de estado del enlace; el procedimiento recibe `@registros` con la estructura expandida y hace la resolución en SQL (Node no resuelve CEROS, igual que no resuelve duplicados hoy).

## 7. Impacto en `sp_vx_resumen_estados` y en la regla de huecos

- El procedimiento solo lee `Mediciones` por `equipo_id` y `event_time`; no necesita cambios estructurales en ninguna de las dos opciones mientras `equipo_id` quede resuelto al insertar.
- **Regla de huecos** (hueco > 30 min entre registros = MANTENIMIENTO y ciclo nuevo): es sensible a la cuarentena y a la reasignación. Una sonda desconectada o sin asignar durante más de 30 min produce un falso MANTENIMIENTO, y un traslado de sonda entre CEROS crea un hueco real en el CERO que la cede (correcto) y un inicio de datos en el que la recibe. Con A, además, un dispositivo sin batería o sin cobertura (microSD con envío diferido) genera huecos que no son mantenimiento; con B, un corte del nodo o del enlace celular hace lo mismo para varias tomas a la vez. Propongo, sin implementarlo, distinguir en la medición el hueco de comunicación del hueco de mantenimiento usando `Nodos/Dispositivos.ultimo_contacto` y un registro de ausencia (`EventosEnlace`) [PENDIENTE: aprobar el cambio de regla con el usuario; toca el cálculo entregado].
- **Corriente en 0 / estado.** Hoy la corriente 0 con `CORRIENTE_CERO_MAX = 0,1 A` decide ENCENDIDO. En B la corriente llega del inversor (valor real de salida del variador, no la pinza) y existe la variable `ESTADO_MOTOR` del inversor; con velocidad variable, "encendido" puede ser frecuencia > 0 con corriente baja en vacío. Hay que revisar `CORRIENTE_CERO_MAX` y las marcas de umbral por frecuencia [PENDIENTE; lo trato también con el rol de dominio].
- Las marcas de temperatura/vibración dependen del nominal por variable; si la vibración se mide a velocidad variable, el umbral fijo de 4,5 mm/s no es comparable entre velocidades [PENDIENTE, fuera de mi rol].

## 8. Volumen y capacidad (SQL Server Express del servidor)

Supuestos míos (estimado): 40 CEROS activos, una lectura por minuto, 24 h × 30 días (cota superior; en turnos reales son menos), y una fila de `Mediciones` por variable. Tamaño por fila de `Mediciones` tomado de los datos que tengo: el seed de 654.470 filas ocupa ~300–450 MB según `CLAUDE.md`, es decir ~0,5–0,7 KB por fila con índices; uso 0,6 KB. `RegistrosOriginales` guarda además el JSON crudo por lectura (~0,3–0,5 KB en A, bastante más en B), que no cuenté en el seed.

| | Lecturas/mes | Variables | Filas `Mediciones`/mes | Tamaño estimado/mes (con índices) | + `RegistrosOriginales` |
|---|---|---|---|---|---|
| A (4 variables: T, vibración, corriente, batería) | 40 × 43.200 = 1,73 M | 4 | 6,9 M | ~4,1 GB | +0,7 a 0,9 GB |
| B (9–10 variables por CERO: 7 del inversor + T + vibración + estado) | 1,73 M | ~9 | ~15,6 M | ~9,3 GB | +2 a 4 GB (JSON de dos tomas) |

Consecuencias:
- Con el límite de 10 GB por base que me indicó el usuario para el servidor actual, las dos opciones llenan `VERTEX_REAL` en pocos meses a este ritmo: A en ~2 meses, B en menos de 1,5 meses (suponiendo cota superior de 24 h/día). Con turnos reales (~16 h × 6 días, ~55 % de la cota) el plazo se alarga a ~3,5 y ~2 meses. [PENDIENTE verificar con la documentación de SQL Server 2025 Express si el tope por base sigue siendo 10 GB; no lo verifiqué.]
- Antes de crecer hay que tener política: (1) comprimir con `PAGE` los índices de `Mediciones` y `RegistrosOriginales`; (2) un índice menos pesado: hoy `Mediciones` tiene PK GUID y dos índices no agrupados (el de V006 cuesta ~45 MB por 654 k filas, ~70 B/fila); (3) clave agrupada por (`equipo_id`, `event_time`) en lugar de GUID aleatorio para evitar fragmentación; (4) agregar por minuto lo que sea ráfaga (la vibración, si se mide a más de 1 Hz, se resume en el dispositivo a rms/pico por minuto, no se sube cruda); (5) almacenar `RegistrosOriginales.raw_payload` comprimido (`COMPRESS`) o retener 30–90 días y archivar; (6) tabla de resumen por hora/día para el dashboard, ya que `sp_vx_resumen_estados` sobre "Todo" tardaría varios segundos con 10–100× más filas (hoy 6 s a 654 k filas).
- Particionado por mes en `Mediciones`: disponible solo si la edición lo admite; en Express, ver pendiente. Alternativa: tablas anuales archivadas a una segunda base (`VERTEX_HIST`), cada una bajo su tope.
- Escritura: 40 CEROS × 1/min es ~0,7 lecturas/s y, en A, un lote por CERO cada 5 min (~8 lotes/min); en B ~60 nodos con lote de 5 min (~12 lotes/min). Carga trivial para el motor; el cuello es el espacio, no la tasa.
- La opción que decida el usuario debería fijar primero la cadencia (1 min vs 5 min por variable) porque cambia el volumen por un factor 5.

## 9. Auditoría de cambios de asignación (consola de administrador)

- Rol: reutilizar ADMINISTRADOR e ING_MANTENIMIENTO con reautenticación (patrón de `/usuarios`, ADR 0007).
- Rutas propuestas (JWT + `authorize` + `reauthenticate` en las mutaciones): `GET /api/captura/sondas`, `POST /api/captura/sondas`, `POST /api/captura/asignaciones` (asignar), `POST /api/captura/asignaciones/:id/cerrar`, `GET /api/captura/asignaciones/historial?equipo=&rom=`, `GET /api/captura/cuarentena`, `POST /api/captura/cuarentena/liberar`; y en B además `GET/POST /api/captura/cajas|tomas|nodos|inversores`.
- Cada procedimiento de mutación escribe en la misma transacción una fila de auditoría con usuario, IP, acción, estado antes/después (JSON), motivo obligatorio (texto) y marca de tiempo del servidor. Los registros de auditoría y las asignaciones cerradas no se borran ni se actualizan, salvo cerrar `vigente_hasta`.
- Alertas útiles al cambiar: asignar una sonda que ya tiene CERO (debe pedir confirmación del traslado), asignar a un CERO que ya tiene otra sonda (reemplazo), y dar de baja una sonda con lecturas recientes.
- Cambio con efecto retroactivo: pedir fecha efectiva y mostrar cuántas lecturas en cuarentena se verán afectadas antes de confirmar.

## 10. Riesgos y mitigaciones

| Riesgo | A | B | Mitigación |
|---|---|---|---|
| Doble identidad (dispositivo y sonda) | Alto | Medio | Regla única: el CERO sale del ROM; el dispositivo solo autentica. |
| Sonda cambiada y asignación olvidada | Alto (sondas viajan) | Medio | Cuarentena y alerta "sonda sin asignar"; vigencias con fecha retroactiva. |
| Falso MANTENIMIENTO por hueco de comunicación | Alto (sin cobertura, batería) | Alto (enlace del nodo cubre varias tomas) | Registro de ausencia de enlace; revisar la regla de huecos con el usuario. |
| Crecimiento de la base | Alto | Muy alto | Compresión, resumen en el dispositivo, retención, base histórica; ver §8. |
| Complejidad del modelo | Baja | Alta (cuatro historiales cruzados) | Derivar toma-CERO desde la presencia de la sonda, no teclearla. |
| Lectura de un CERO equivocado | Medio | Medio | Conflictos en `ConflictosAdquisicion` y publicación solo cuando no haya ambigüedad. |
| Incompatibilidad con el ESP32 actual | Baja | Baja | Contrato 1 intacto mientras existan dispositivos con `equipo_id`. |

## 11. Criterios medibles para comparar

| Criterio | A | B |
|---|---|---|
| Tablas nuevas | 3 (`Sondas`, `AsignacionSondaCero`, auditoría) + cuarentena | 3 + cuarentena + 5 (`CajasInversores`, `Nodos`, `Tomas`, `Inversores`, `PerfilesRegistros`) + `TomaPresencia` |
| Procedimientos nuevos (estimado) | ~7 | ~14 |
| Resoluciones temporales por medición | 2 (sonda→CERO, CERO→motor) | 3 (toma→sonda, sonda→CERO, CERO→motor) |
| Filas de `Mediciones` por mes (40 CEROS, cota superior) | ~6,9 M | ~15,6 M (estimado) |
| Tamaño por mes con índices | ~4 GB | ~9 GB |
| Meses hasta 10 GB (cota superior / turnos) | ~2 / ~3,5 | ~1 / ~2 |
| Cambio en `sp_vx_resumen_estados` | Ninguno estructural; revisar huecos | Ninguno estructural; revisar huecos y criterio de "encendido" por frecuencia |
| Compatibilidad con el firmware actual | Contrato 1 intacto | Contrato 1 intacto, contrato 2 nuevo para nodos |
| Tiempo de resolución de una sonda reasignada | Una operación | Una operación (la toma se deriva) |

## 12. [PENDIENTE] / preguntas para el usuario

1. En A, cuando el dispositivo y la sonda no coinciden, ¿manda la sonda (propuesta) o el dispositivo?
2. ¿Una reasignación con fecha efectiva retroactiva puede reubicar lecturas ya publicadas, o solo las de cuarentena?
3. ¿Cuántos días se conserva la cuarentena y el JSON crudo?
4. ¿Cadencia final por variable (1 min o 5 min) y qué se resume en el dispositivo (vibración)?
5. Límite real de tamaño por base en SQL Server 2025 Express: [PENDIENTE verificar] y si el servidor definitivo será de la empresa (otro límite y edición, con posible particionado).
6. ¿Se autoriza cambiar la regla de huecos (separar falla de comunicación y mantenimiento)? Afecta al cálculo ya entregado.
7. En B, ¿quién registra el inversor sustituido y desde cuándo (vigencia) y quién mantiene los perfiles de registros de modelos no GA500?
8. ¿Se compromete V011 para `VERTEX_REAL` antes de decidir A/B? Es común a ambas y no estorba a la decisión.

## 13. Referencias

No usé fuentes de internet en este informe: todo lo anterior sale del repositorio (`database/migrations/V003`, `V006`, `V010`, `R__sp_vx_captura_lote_recibir.sql`, `apps/backend/src/domains/captura/captura.controller.ts`, `00_diagnostico.md`) y de estimados míos señalados como tales. Los datos externos que habría que verificar (límite de Express, soporte de compresión y particionado, CRC del ROM de 1-Wire) quedan como [PENDIENTE].
