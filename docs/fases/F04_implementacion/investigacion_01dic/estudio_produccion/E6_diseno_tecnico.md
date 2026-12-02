# E6 · Programa de producción: diseño técnico acordado (02/12/2026)

Se hicieron dos estudios, cada uno con 3 agentes independientes, más las correcciones del usuario. El usuario aprobó el diseño con sus ajustes. Los requisitos de pantalla están en `E6_requisitos.md` y el boceto en `E6c.html`.

## Verificado en VERTEX_PRUEBA (02/12/2026)
- El usuario creía que productos, formatos y tramos ya existían. **No existe ninguna tabla de producción**: ni productos, ni formatos, ni lotes, ni tramos de producción. **Al terminar hay que decírselo.**
- `EstadoTramos` (8182 filas) son tramos de estado del motor y no tienen relación con la producción.
- `Lineas` existe pero está vacía. La línea es un número (1..6) en `CajasInversores.linea`.
- `Sensores` tiene 69 filas.
- **Roles que existen:** ADMINISTRADOR, ING_MANTENIMIENTO, TECNICO_MECANICO, TECNICO_ELECTRICO, DIRECTOR_PRODUCCION, CONSULTA y AUDITOR. No existe SUPERVISOR.
- **Variables:** CORRIENTE_MOTOR (A), RPM_MOTOR, TEMPERATURA_MOT, VOLTAJE_MOTOR, VIBRACION_MOT, FRECUENCIA_RED, POTENCIA_MOT, ESTADO_MOTOR y NIVEL_BATERIA. Columnas de `Variables`: codigo, nombre, descripcion, unidad, tipo_dato, estado, es_diagnostico.
- `ConfiguracionCalculo.CORRIENTE_CERO_MAX` = 0.1 A.
- `ConfiguracionSistema` tiene las columnas clave, valor, descripcion, solo_lectura, actualizado_en y actualizado_por.

## Decisiones
1. **Un solo lote EN PROCESO por línea**, con un índice único filtrado. El orden es libre: para adelantar otro lote, primero se detiene el actual.
2. **Acciones del lote:**
   - Iniciar: PROGRAMADO → EN PROCESO, abre el tramo 1.
   - Detener: EN PROCESO → DETENIDO, cierra el tramo.
   - Reanudar: DETENIDO → EN PROCESO, abre un tramo nuevo.
   - Finalizar: EN PROCESO o DETENIDO → TERMINADO.
   - Cancelar: PROGRAMADO, EN PROCESO o DETENIDO → CANCELADO.
   - Todas piden **clave** (middleware `reauthenticate`, con el mismo bloqueo) y **nota de al menos 10 caracteres**.
3. **Código de lote:** `LT-00001`, un consecutivo global que nunca se reinicia y no lleva la línea, porque el lote puede cambiar de línea antes de iniciar. Sale de una tabla contador con UPDLOCK, dentro de la misma transacción de la carga, para que no queden huecos.
4. **Hora real:**
   - Al hacer clic, el lote cambia de estado al instante y el tramo queda "Pendiente de confirmar": `inicio_real` o `fin_real` en NULL.
   - La hora real es el `event_time` del primer paquete de un CERO de esa línea con `received_time >= clic`.
   - Si al hacer clic ningún CERO de la línea envió datos en los últimos `CAMBIO_ESTADO_SIN_DATOS_MIN` minutos, o si pasan `PROD_ESPERA_PAQUETE_MIN` (15) sin paquete, se usa la hora del clic con `fuente='CLIC'`. En pantalla se muestra como "hora del clic, sin paquete de la línea".
   - Se confirma con un procedimiento idempotente, llamado por el temporizador del backend (junto a `iniciarDetector`) y al abrir la pantalla.
   - Nadie puede editar las horas.
5. **Tramos inalterables:**
   - `INSTEAD OF DELETE` lanza error.
   - `AFTER UPDATE` lanza error si cambia una columna que ya tenía valor, o si la fila ya estaba sellada. Las columnas se escriben una sola vez.
   - Al confirmar `fin_real` se **sella** el tramo: se graban la foto por caja y CERO (`ProduccionTramoCajas`, solo inserción), los totales, el formato, el obstruido por pieza y un hash SHA2_256.
6. **m² de primera, segunda y rotura:**
   - Van en la tabla `ProduccionTramoM2`, con `tramo_id` como PK, así se escriben una sola vez.
   - "Guardar m²" pide **clave y nota**. Un trigger bloquea UPDATE y DELETE.
   - Solo se corrigen por la puerta del administrador.
7. **Puerta del administrador** (se construye DESPUÉS de la pantalla principal, en una migración aparte):
   - Pide la clave, un código TOTP de 6 dígitos (`node:crypto`, app del celular sin internet; el secreto se muestra en base32 y se guarda cifrado, con códigos de respaldo), una nota de al menos 20 caracteres y el código del lote escrito a mano.
   - Cada corrección es una fila en `ProduccionCorrecciones` (ANULAR / CORREGIR, valor anterior y nuevo), encadenada con hash. Nunca se hace UPDATE ni DELETE.
   - Una vista da el valor vigente.
   - En la configuración quedan la opción "segundo administrador", apagada, y la ventana de días.
8. **Carga del programa:**
   - **No se sube ningún archivo** (riesgo de malware). El usuario **copia las filas en Excel y las pega** en la página (texto TSV).
   - Columnas: Producto, Formato (p. ej. 60x60), Línea, Inicio programado y Fin programado (`dd/mm/aaaa hh:mm`, hora de Colombia), y m² programados (coma decimal).
   - Pasos:
     1. Vista previa: el procedimiento devuelve, sin grabar, las filas válidas, los avisos (producto o formato nuevo, choque con otro lote de la línea, fecha pasada) y las rechazadas.
     2. Confirmar: pide la **clave, sin nota**, y graba todo o nada. Máximo 500 filas.
   - Los productos y formatos nuevos se crean solos. El área sale de las medidas: 60×60 = 0,36 m².
   - exceljs **no** se usa en producción.
9. **Sensor de piezas:**
   - Se agregan las variables `PIEZAS`, `OBS_SUMA_MS`, `OBS_MIN_MS`, `OBS_MAX_MS` y `ACTIVO_MS` en `Variables`, y los mismos códigos en `VARIABLES_CAPTURA` (`captura.controller.ts`, que rechaza códigos desconocidos).
   - La caja se saca del historial del CERO en las tomas (`TomaInversorHistorial → Tomas → CajasInversores`).
   - Sin datos, la pantalla muestra "—".
10. **Rol:**
    - Se reutiliza **DIRECTOR_PRODUCCION**, sin migración de roles. En el backend va la constante `ROLES_PRODUCCION = ['ADMINISTRADOR','DIRECTOR_PRODUCCION']`, y en la base un procedimiento nuevo `sp_vx_actor_produccion_verificar`, copia de `sp_vx_actor_admin_verificar`.
    - Quién ve qué se reorganiza al terminar la Etapa 3. Por ahora la pestaña está en la consola, que solo ve el ADMINISTRADOR.
11. **Umbrales en `ConfiguracionSistema`**, editables por el administrador con clave:
    - `PROD_ESPERA_PAQUETE_MIN` = 15
    - `PROD_FORMATO_TOLERANCIA_PCT` = 15
    - `PROD_FORMATO_PAQUETES` = 3
    - `PROD_HUECO_MAX_MIN` = 15 (tope de Δt para horas y A·h)

## Esquema propuesto para V015 (`database/migrations/V015__produccion.sql`)
Patrón de V013: aditiva, re-ejecutable, con su reversa en `database/scripts/13_revertir_V015.sql`.
- `ProduccionProductos(producto_id INT IDENTITY PK, nombre NVARCHAR(100) UQ, creado_en)`.
- `ProduccionFormatos(formato_id INT IDENTITY PK, ancho_cm SMALLINT, largo_cm SMALLINT, UQ(ancho,largo), codigo AS CONCAT(ancho,'×',largo) PERSISTED, area_m2 AS CAST(ancho*largo/10000.0 AS DECIMAL(9,4)) PERSISTED)`.
- `ProduccionLoteConsecutivo(id TINYINT PK CHECK(id=1), ultimo INT)`, con la semilla 0.
- `ProduccionLotes`:
  - Columnas: `lote_id INT IDENTITY PK`, `numero INT UQ`, `codigo AS 'LT-'+RIGHT('0000'+numero,5) PERSISTED`, `producto_id`, `formato_id`, `linea TINYINT CK 1..6`, `inicio_prog`, `fin_prog` (UTC, CK fin>inicio), `m2_programados DECIMAL(12,2) CK>0`, `estado`, `carga_id`, `creado_por`, `creado_en`.
  - Cancelación: `cancelado_por`, `cancelado_en`, `cancelado_nota`.
  - Índices: `UX (linea) WHERE estado='EN_PROCESO'` e `IX (linea, estado, inicio_prog)`.
- `ProduccionTramos`:
  - Identidad: `tramo_id INT IDENTITY PK`, `lote_id`, `numero` (UQ con `lote_id`), `linea`, y `formato_id` y `area_m2`, que se graban al iniciar.
  - Inicio: `inicio_clic`, `inicio_por`, `inicio_nota CK LEN>=10`, `inicio_real NULL`, `inicio_fuente` (PAQUETE o CLIC).
  - Cierre: `cierre_tipo` (DETENER, FINALIZAR o CANCELAR), `cierre_clic`, `cierre_por`, `cierre_nota`, `fin_real`, `fin_fuente`.
  - Totales que se graban al sellar: `piezas_prom`, `m2_prom`, `perdida`, `obstruido_s`, `horas`, `ah`, `sellado_en`, `hash`.
  - Índice: `UX (lote_id) WHERE cierre_clic IS NULL`, un solo tramo abierto por lote.
- `ProduccionTramoCajas(id PK, tramo_id, caja_id, caja_codigo, posicion, equipo_id, cero_codigo, piezas, m2, perdida, obstruido_s, horas, ah)`. Solo admite INSERT.
- `ProduccionTramoM2(tramo_id PK, m2_primera, m2_segunda, m2_rotura CK>=0, nota CK>=10, guardado_por, guardado_en)`. Solo admite INSERT.
- Nuevas filas en `AuditoriaAcciones` (área PRO): `PROD_PROGRAMA_CARGAR`, `PROD_INICIAR`, `PROD_DETENER`, `PROD_REANUDAR`, `PROD_FINALIZAR`, `PROD_CANCELAR`, `PROD_M2_GUARDAR`, `PROD_HORA_CONFIRMAR` (AUTOMATICO) y `PROD_UMBRAL_CAMBIAR`.
- Las 5 variables del sensor y las 4 claves de configuración.

## Procedimientos (`database/procedures/R__…`)
- `sp_vx_actor_produccion_verificar`
- `fn_vx_produccion_tramo_ceros(@tramo_id)`, función de tabla en línea. Para cada CERO de la línea durante el lapso del tramo (estancia recortada) calcula:
  - **Horas:** tiempo con CORRIENTE_MOTOR > CORRIENTE_CERO_MAX. Se usa LEAD y un Δt con tope de `PROD_HUECO_MAX_MIN`.
  - **A·h:** suma de corriente × Δt.
  - **Piezas:** suma de PIEZAS.
  - **Obstruido:** suma de OBS_SUMA_MS ÷ suma de PIEZAS ÷ 1000.
  - El tramo abierto se calcula hasta "ahora".
- `sp_vx_produccion_lotes_listar(@linea, @estado)`: devuelve los lotes y los 8 recuadros. Los tramos sellados se leen grabados y los abiertos se calculan en vivo. Reglas de los totales:
  - piezas, m² y obstruido: promedio de las cajas;
  - pérdida: piezas de la primera caja menos las de cada caja;
  - horas y A·h: suma.
- `sp_vx_produccion_lote_detalle(@lote_id)`: devuelve la cabecera, los atrasos, los tramos, las cajas y los m².
- `sp_vx_produccion_lote_accion(@actor_id, @lote_id, @accion, @nota, @ip)`: es la máquina de estados, con UPDLOCK y auditoría.
- `sp_vx_produccion_horas_confirmar`: confirma las horas pendientes y sella los tramos. Es idempotente y usa `sp_getapplock`.
- `sp_vx_produccion_m2_guardar`.
- `sp_vx_produccion_programa_cargar(@actor_id, @filas JSON, @confirmar BIT, @ip)`: valida y, si `@confirmar = 1`, graba todo o nada.
- `sp_vx_produccion_config_leer` y `sp_vx_produccion_config_cambiar`.

## Backend (`apps/backend/src/domains/produccion/`, montado en `/api/produccion`)
Patrón del dominio `cambios-estado`: `ejecutarSp` y `PlantaError` de `admin-planta.db.ts`, y `responderError`.

| Ruta | Quién | Clave |
|---|---|---|
| `GET /lotes?linea&estado` | `ROLES_PRODUCCION` | — |
| `GET /lotes/:id` | `ROLES_PRODUCCION` | — |
| `POST /programa/validar` | `ROLES_PRODUCCION` | — |
| `POST /programa` | `ROLES_PRODUCCION` | `reauthenticate` |
| `POST /lotes/:id/accion` | `ROLES_PRODUCCION` | `reauthenticate` |
| `PUT /tramos/:id/m2` | `ROLES_PRODUCCION` | `reauthenticate` |
| `GET /config` | ADMINISTRADOR | — |
| `PUT /config` | ADMINISTRADOR | `reauthenticate` |

- El temporizador de horas se arranca en `main.ts`.
- En `captura.controller.ts` se agregan las 5 variables a `VARIABLES_CAPTURA`.

## Frontend
- Pestaña "Producción" en `apps/frontend/src/modules/consola/`, siguiendo el ejemplo de la pestaña `registro/`, igual al boceto E6c.
- La carga del Excel se hace pegando las filas.
- Ventana de clave y nota para cada acción y para "Guardar m²".
- Ajustes de los umbrales, solo para el administrador.
