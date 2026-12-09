# VERTEX · Base de datos

> Detalle técnico de esta carpeta, movido desde el `CLAUDE.md` raíz el 28/11/2026. Claude Code lo carga solo al trabajar aquí; lo general (reglas, fases, servidor) está en el `CLAUDE.md` raíz.

## Base de datos (`database/`) — SQL Server, bases `VERTEX_DEMO` y `VERTEX_REAL`
- Migraciones `V001`–`V010` (V007 identidad; **V008 y V009 están en el repositorio sin aplicar** en `VERTEX_DEMO` local, comprobado el 18/11/2026), procedimientos `R__*`, seeds `01`–`03` e instalador `database/scripts/01_install_databases.sql`.
  - **`V013`** (30/11/2026, aplicada en `VERTEX_DEMO`): `CambiosEstado` y `CortesEnergia`, clave `CAMBIO_ESTADO_SIN_DATOS_MIN` = 30. Procedimientos `sp_vx_cambios_estado_detectar` (todo calla → `SIN_DATOS`; inversor sin sonda → `SONDA`; solo sonda → apagado sin aviso; si vuelve a enviar lo cierra el SISTEMA; corte = hueco de toda la planta > 30 min), `sp_vx_cambios_estado_listar` y `sp_vx_cambio_estado_clasificar`. Reversión: `scripts/10_revertir_V013.sql`.
  - **70 CEROS demo** (`scripts/11_ceros_001_070_demo.sql`, idempotente): CERO-001…070, 10 por línea; 10 "Disponibles" (CERO activo sin fila vigente en `TomaInversorHistorial`: 004, 006, 009, 031, 040, 042, 043, 058, 061, 069). Respaldo previo `VERTEX_DEMO-antes-V013-ceros070-20261130.bak`. `sp_vx_equipos_listar` devuelve también los CEROS sin toma con la columna `disponible`.
  - `V010` (24/11/2026, aplicada en `VERTEX_DEMO` local y del servidor, no en `VERTEX_REAL`): captura del dispositivo. `Dispositivos` + `equipo_id` (el dispositivo es del CERO), `clave_hash` (SHA-256 de la clave) y `ultimo_contacto`. Procedimientos `R__sp_vx_dispositivo_credencial` y `R__sp_vx_captura_lote_recibir`.
    - Cada lote crea una fila en `PaquetesAdquisicion`; cada lectura nueva, una en `RegistrosOriginales` (JSON tal como llegó, `record_id` = `event_time` del RTC) y una fila de `Mediciones` por variable con valor (`equipo_id` del CERO, `motor_id` del `EquipoMotorHistorial` en ese instante o NULL, `provenance = 'REAL'`).
    - Duplicados: `UQ_RegOrig_externo` (dispositivo + `record_id`) y además ninguna medición repetida del mismo CERO, variable y `event_time`. Un lote reenviado no inserta nada.
    - `app_demo_user` puede ejecutarlo pese al `DENY INSERT`: encadenamiento de propiedad (procedimiento y tablas de `dbo`).
    - `#r.record_id` y la comparación con `l.[key]` llevan `COLLATE DATABASE_DEFAULT`: tempdb y OPENJSON tienen otra intercalación (error "collation conflict").
  - Registrar un dispositivo: `database/scripts/07_registrar_dispositivo.sql` con `-E` y `-v DISPOSITIVO=… EQUIPO=… CLAVE_HASH=0x…` (el comando de Node que genera clave y hash está en su cabecera). Volver a registrarlo cambia la clave. Registrado: `ESP32-CERO011-01` → CERO-011 (local y servidor; la clave solo está en el `secrets.h` del firmware).
  - Al borrar en `Mediciones` con `sqlcmd` hace falta `-I` (QUOTED_IDENTIFIER): la tabla tiene índices que lo exigen.
  - `V008`: caché del cálculo de estados (`EstadoCalculo`, `EstadoRegistros`, `EstadoTramos`), con `R__fn_vx_estados_parametros`, `R__sp_vx_estados_recalcular` y `R__sp_vx_resumen_estados_cache`; `npm run comparar:estados` (`apps/backend/scripts/comparar-resumen-estados.ts`) compara la caché con `sp_vx_resumen_estados` en muchos períodos y sale con código 1 si hay diferencias. La API todavía no la usa.
  - `V009`: variable `NIVEL_BATERIA` (%, id `66666666-…-601`, también en `01_reference_data.sql`) y `BATERIA_AVISO_PCT = 30` en `ConfiguracionSistema`.
  - `V006`: índice `IX_Mediciones_Equipo_Tiempo (equipo_id, event_time) INCLUDE (variable_id, valor)` para el cálculo de estados (~45 MB).
- Varios `.sql` están en **UTF-16**: para buscar en ellos, decodificarlos primero; `grep` no los lee.
  - Al editarlos hay que conservar la codificación (UTF-16 LE con BOM) y los finales de línea, que mezclan CRLF y LF.
  - `03_demo_measurements_extended.sql` es la excepción: está en UTF-8 sin BOM.
- **Catálogo de variables:** lo define solo `01_reference_data.sql`, con un MERGE que inserta y actualiza las 8 variables:

| variable_id | codigo | unidad |
|---|---|---|
| `44444444-…-01` | CORRIENTE_MOTOR | A |
| `44444444-…-02` | RPM_MOTOR | RPM |
| `44444444-…-03` | TEMPERATURA_MOT | °C |
| `44444444-…-04` | VOLTAJE_MOTOR | V |
| `55555555-…-01` | VIBRACION_MOT | mm/s |
| `55555555-…-02` | FRECUENCIA_RED | Hz |
| `55555555-…-03` | POTENCIA_MOT | kW |
| `55555555-…-04` | ESTADO_MOTOR | - |

  - `02` usa esos IDs (la corriente y el sensor `SEN-CORR-CERO010-M2` van con `44444444-…-01`).
  - `03` no crea ni modifica variables: valida que existan y, si no, se detiene ("Ejecute primero 01_reference_data.sql"). Las unidades de sus mediciones salen de `dbo.Variables`.
- **Mediciones por minuto de CERO-010** (`apps/backend/scripts/seed-mediciones.ts`, `npm run seed:mediciones`):
  - Del 2026-07-13 (lunes) al último lote de 5 minutos antes de ejecutarlo; una fila por minuto de CORRIENTE, TEMPERATURA, VIBRACION, VOLTAJE y ESTADO_MOTOR (~650 000 filas, ~300–450 MB). Valores deterministas (semilla fija).
  - Turnos: lunes a viernes ~06–22 h UTC, sábado ~06–14 h, domingo apagado. Apagado = filas con `ESTADO_MOTOR = 0` y valores cerca de cero; mantenimiento = sin filas.
  - 4 mantenimientos (el 2.º es el cambio de MOT-CERO010-001 por MOT-CERO010-002 el 2026-09-11 08:00 UTC) y 3 eventos (anomalías dispersas 2–4 días antes y una parada de 20–50 min). Fechas fijas en el script.
  - También inserta `IntervalosFuncionamiento` (cierre `PARADA_NORMAL`, `FALLA` o `MANTENIMIENTO`), `IntervencionesMantenimiento` y `ContadoresCicloMotor` (5 ciclos), con `hallazgos` / `motivo_inicio` que empiezan por `SEED:` para que `sp_vx_restablecer_demo` no los borre.
  - Una sola transacción; no inserta nada si CERO-010 ya tiene datos. `--simular` (`npx tsx scripts/seed-mediciones.ts --simular`) solo calcula y muestra el resumen, sin conectarse.
  - Requisitos, con la cuenta administradora: `database/scripts/03_preparar_seed_mediciones_cero010.sql` (borra los datos simulados anteriores de CERO-010 y alinea `EquipoMotorHistorial`) y, una vez, `04_crear_login_seed.sql` (login `SEED_DB_USER`: SELECT en dbo e INSERT solo en Mediciones, IntervalosFuncionamiento, IntervencionesMantenimiento, ContadoresCicloMotor y Auditoria; toma la contraseña de la variable de entorno).
  - **Los seeds 02 y 03 vuelven a cargar datos de CERO-010** en ese período (03 borra y regenera del 11/09 al 10/10). No re-ejecutarlos sin revisarlos.
  - **Después de cualquier seed o carga de datos**, ejecutar `database/scripts/99_verificar_integridad_variables.sql`.
    - Es de solo lectura y se puede ejecutar con `app_demo_user`.
    - Revisa el catálogo, las mediciones con una unidad distinta a la de su variable, los sensores asociados a otra variable y las mediciones cuya variable no es la de su sensor; además cuenta las mediciones por variable.
    - El resumen final debe decir `OK`.
- **Cálculo de estados** (ENCENDIDO / APAGADO / EVENTO / MANTENIMIENTO): `database/procedures/R__sp_vx_resumen_estados.sql` (UTF-16 LE con BOM).
  - `EXEC dbo.sp_vx_resumen_estados @equipo_codigo, @desde, @hasta | @dias, @detalle, @ciclos`. `@hasta` se recorta al último registro. Devuelve: 1) minutos por segmento, estado actual, `primer_registro` y `ultimo_registro`; 2) ciclos con contadores; 3) mantenimientos detectados; 4) con `@detalle = 1`, bloques con su regla y marcas; con `@ciclos = 1`, 5) ciclos completos que tocan el período (inicio, fin, completo, minutos por segmento de todo el ciclo) y 6) sus bloques sin recortar, con regla y marcas como el resultado 4.
    - Con `@ciclos = 1` la lectura sigue hasta el cierre del ciclo que contiene `@hasta` (primer registro tras el siguiente hueco; sin hueco, hasta el último registro). `#t` guarda además las filas de esos ciclos fuera del período (`en_periodo = 0`) y numera los bloques por segmento **y** ciclo; los resultados 1–4 solo usan `en_periodo = 1` (idénticos con y sin `@ciclos`, comprobado). El mantenimiento que cierra un ciclo pertenece a ese ciclo.
    - Coste de `@ciclos`: +0,05–0,2 s con caché caliente (7 d 0,76 s, 15 d 1,28 s, 30 d 1,23 s, "Todo" ~6,5 s). Aplicado en `VERTEX_DEMO`; falta en `VERTEX_REAL`.
  - Solo lee `Mediciones`: **nunca se modifican sus filas** ni se usan etiquetas guardadas (`IntervalosFuncionamiento`, `calidad`…); el estado sale de los valores y de `event_time` (nunca `received_time` ni relojes del servidor).
  - Registro = filas del equipo con el mismo `event_time`. El tiempo hasta el siguiente registro se asigna al primero.
  - Reglas: 1) hueco > `TOLERANCIA_HUECO_MIN` entre registros → MANTENIMIENTO y ciclo nuevo (los huecos menores son paquetes perdidos y conservan la regla del registro anterior); 2) contadores del ciclo: registros encendidos y encendidos con marca; si el % supera `PORCENTAJE_EVENTO`, el ciclo entra en estado de evento hasta el siguiente mantenimiento; 3) ciclo en estado de evento → EVENTO; 4a) corriente > 0 → ENCENDIDO (la marca queda registrada); 4b) corriente 0 con alguna marca desde el último mantenimiento → EVENTO; 4c) si no → APAGADO.
  - Corriente 0 = `CORRIENTE_MOTOR <= CORRIENTE_CERO_MAX` (en la demo el motor apagado marca 0,001–0,081 A, no 0); sin lectura de corriente se usa `ESTADO_MOTOR = 0`. Marca = alguna variable habilitada fuera de `UMBRAL_MAX` / `UMBRAL_MIN`.
  - Para un período lee la historia desde el último mantenimiento anterior a su inicio.
  - Rendimiento:
    - La lectura (`INSERT #r`) usa `WITH (INDEX (IX_Mediciones_Equipo_Tiempo))` y `OPTION (MAXDOP 1, ORDER GROUP, LOOP JOIN)`: la agregación hash se desbordaba a tempdb (~10 s) y en paralelo variaba de 0,4 a 12 s. Un columnstore vacío en `#r` habilita el modo batch en las funciones de ventana.
    - `#t` calcula el número de bloque (`LAG` + suma acumulada) con PK `(bloque, event_time)` y `OPTION (MAXDOP 1, RECOMPILE)`, así el resultado 4 agrupa sin ordenar (`ORDER GROUP`). Antes se desbordaba (1 244 páginas, picos de 22 s).
    - Tiempos en el portátil de desarrollo: 7 días ~1,5–2,5 s, toda la historia ~5–8 s (casi todo CPU; con batería la CPU baja a 1,1 GHz). Con poca memoria libre SQL Server reduce las concesiones y alguna sentencia se desborda (ver **Memoria de SQL Server** más abajo).
    - La primera llamada tras cambiar el SP tarda más (compila).
  - Parámetros: `database/scripts/05_parametros_calculo_estados.sql` (idempotente, MERGE; re-ejecutarlo restablece estos valores). Se ejecuta con un login con escritura (`-E`), no con `app_demo_user`.

| Tabla | Clave | Valor |
|---|---|---|
| `ConfiguracionCalculo` | `PORCENTAJE_EVENTO` | 30 |
| | `INTERVALO_REGISTRO_MIN` | 1 (dispositivo y demo) |
| | `TOLERANCIA_HUECO_MIN` | 30 (hueco > 30 min = mantenimiento) |
| | `CORRIENTE_CERO_MAX` | 0.1 A |
| `ConfiguracionVariables` | CORRIENTE_MOTOR `UMBRAL_MAX` / `HABILITADO` | 2.5 A / **0** (la demo trabaja a ~5,2 A) |
| | VOLTAJE_MOTOR `NOMINAL` / `UMBRAL_MIN` / `UMBRAL_MAX` / `HABILITADO` | 440 / 396 / 484 V / **0** (la demo está a ~220 V) |
| | VIBRACION_MOT `UMBRAL_MAX` / `HABILITADO` | 4.5 mm/s (ISO 10816-1 Clase I) / 1 |
| | TEMPERATURA_MOT `UMBRAL_MAX` / `HABILITADO` | 65 °C / 1 |

  - Resultado en la demo (CERO-010): 5 ciclos separados por 4 mantenimientos (6 h, 17,5 h, 26 h y 5 h); ninguno supera el 30 %, así que todo el EVENTO viene de la regla 4b (p. ej. desde la marca de vibración del 21/09 06:11 hasta el mantenimiento del 28/09). Septiembre: ENCENDIDO 21 412, APAGADO 8 258, EVENTO 10 920, MANTENIMIENTO 2 610 min.
- **Tendencia**: `database/procedures/R__sp_vx_tendencia_variable.sql` (UTF-16 LE con BOM). `EXEC dbo.sp_vx_tendencia_variable @equipo_codigo, @variable_codigo, @dias | @desde, @hasta [, @minutos_punto]`:
  - 1) `unidad`, `fecha_referencia`, `desde`, `minutos_punto`, `umbral_min`, `umbral_max`, `umbral_habilitado`;
  - 2) por intervalo (`inicio`, `dia`): promedio, mínimo, máximo, lecturas y `marcas` (lecturas fuera del umbral; 0 si está deshabilitado).
  - `@minutos_punto` automático según la duración: ≤ 2 días → 15 min; ≤ 16 días → 60; ≤ 60 días → 240; más → 1440. Intervalos alineados a las 00:00 UTC.
  - Encendido con el mismo criterio que el cálculo de estados: corriente > `CORRIENTE_CERO_MAX`; sin corriente, `ESTADO_MOTOR <> 0`.
  - Usa variables locales `@inicio` / `@fin` y `OPTION (RECOMPILE)`: con el plan del primer período (parameter sniffing) otros períodos eran lentísimos. ~0,1–0,5 s.
  - `sp_vx_get_serie_variable` (puntos sueltos con historial de modificaciones) es otro propósito y no lo usa el dashboard.
- **Memoria de SQL Server** (`database/scripts/06_configurar_memoria.sql`, UTF-16 LE con BOM; afecta a toda la instancia):
  - `min server memory` = 1024 MB y `max server memory` = 3072 MB. Ejecutar con una cuenta administradora: `sqlcmd -S localhost -E -i database\scripts\06_configurar_memoria.sql`. Idempotente, sin reiniciar el servicio. Volver atrás: 0 y 2147483647.
  - Por qué (diagnóstico del 16/10/2026): con el valor por defecto (16 MB) y el portátil de 7,7 GB con ~1 GB libre, SQL Server cedía su memoria (avisos "memory has been paged out", error 701). Las consultas esperaban memoria (`RESOURCE_SEMAPHORE`, hasta 1 093 s), superaban los 30 s del backend y el dashboard fallaba; también con la instancia recién arrancada. Repetir peticiones (cerrar sesión y entrar) acababa funcionando porque SQL Server recuperaba memoria entre intentos.
  - **Recomendación para el servidor de TI:** fijar `min server memory` / `max server memory` según la RAM del servidor (mínimo ≥ 1 GB para VERTEX; máximo que deje memoria al sistema operativo). "Bloquear páginas en memoria" (cuenta `NT Service\MSSQLSERVER`) queda pendiente: primero se prueba unos días solo con min/max.
  - Diagnóstico rápido: `sys.dm_os_wait_stats` (`RESOURCE_SEMAPHORE`), `sys.dm_os_process_memory` (`process_physical_memory_low`) y el `ERRORLOG`.
  - **22/10/2026:** 7 / 15 / 30 días volvieron a tardar 2–4 s sin ningún cambio en el calentamiento (`start-vertex.ps1` igual desde `e592fe8`). Causa: Windows paginó la memoria de SQL Server (71 avisos "memory has been paged out" desde el 16/10; SQL Server en 340 MB pese a `min server memory` = 1 024; 0,9 GB libres). `min server memory` no impide que Windows quite la memoria: hace falta **"Bloquear páginas en memoria"** para `NT Service\MSSQLSERVER` (`secpol.msc` → Directivas locales → Asignación de derechos de usuario; luego reiniciar `MSSQLSERVER`). Lo hace el usuario como administrador. El calentamiento nunca precalcula resultados: solo compila los planes y sube los datos a memoria; cada período ejecuta el SP (~0,7–1,5 s con caché caliente).
  - En el portátil de desarrollo, MySQL80 arranca solo (~600 MB); si no se usa: `Set-Service MySQL80 -StartupType Manual` y `Stop-Service MySQL80` (como administrador).
  - SQL Server del portátil: Enterprise **Evaluation** 16.0.1000.6 (caduca a los 180 días de instalarse; entonces el servicio no arranca).
- Login SQL `app_demo_user`: solo `SELECT` / `EXECUTE` en `VERTEX_DEMO` (`DENY INSERT/UPDATE/DELETE`).
- **Datos de prueba (solo desarrollo):**
  - `CERO-011` "Equipo de prueba", insertado a mano en `dbo.EquiposCero` de `VERTEX_DEMO`, con el área, tipo y perfil de CERO-010. Sirve para probar el caso "encontrado"; no es un equipo real.
  - Para borrarlo: `DELETE FROM dbo.EquiposCero WHERE codigo = 'CERO-011';` con un login con permisos de escritura, porque `app_demo_user` no los tiene.
  - Equipos reales en la base: solo CERO-010. Ver `docs/equipos-mapping.md`.
- Hashes reales de los 7 usuarios demo: `scripts/create_demo_users.ts`, que lee `DEMO_PWD_*` del `.env` raíz.

## Cambios por fase

Una línea por fase que toque esta carpeta: código de fase, fecha, archivos y qué cambió. Para corregir una fase, leer solo su línea y esos archivos.

| Fase | Fecha | Archivos | Cambio |
|---|---|---|---|
| E0 | hasta 30/11/2026 | (toda la carpeta) | Versión entregada y sustentada en el semestre; punto de partida. |
| F04 | 29/11/2026 | `scripts/respaldo_nocturno.sh`, `scripts/copia_semanal_drive.sh` | Etapa 0: respaldo nocturno (7 copias) y copia semanal a Drive, preparados **sin activar**; se activan al empezar la captura real. `VERTEX_ENSAYO` creada en el servidor; V008 y V009 faltan en todas las bases, V010 solo en `VERTEX_DEMO`. |
| F04 | 29/11/2026 | `migrations/V011__sondas.sql`, `procedures/R__sp_vx_{sonda_*,sondas_listar,opcion_captura_*,actor_admin_verificar}.sql`, `scripts/08_revertir_V011.sql`, `tests/V011_sondas_pruebas.sql` | Etapa 1: sondas y su asignación a cada CERO, más `OPCION_CAPTURA`; aplicado solo en `VERTEX_ENSAYO` (con V008–V010), sin tocar DEMO ni REAL. |
| F04 | 30/11/2026 | `migrations/V012__cajas_nodos_tomas.sql`, 15 `procedures/R__sp_vx_*` (caja, nodo, toma, inversor, distribución, árbol, detalle, historial, `planta_auditar`), `scripts/09_revertir_V012.sql`, `tests/V012_cajas_pruebas.sql`, `seeds/04_prueba_cajas_ensayo.sql` (borrada el 30/11), `seeds/05_demo_planta_ceros.sql`, `seeds/06_demo_mediciones_ceros.sql` | Etapa 2: cajas, nodos y tomas; aplicado solo en `VERTEX_ENSAYO` (con `sa`, respaldo `VERTEX_ENSAYO-antes-datos-20261130.bak`). Semilla 05: CERO-012…029 (3 por línea, motor, sensor, nodo, inversor; 17 con sonda, sin sonda 017/023/029; L2-C07 y L5-C08 sin nodo). Semilla 06: mediciones cada 5 min del 20/09 al 30/11 copiadas del patrón de CERO-010 con variaciones, un mantenimiento (4–26 h) por CERO, 4 en evento sostenido (015/018/024/027), CERO-020 y 026 desconectados al final; re-ejecutable (~3 min), la base pasa a ~2,3 GB. Las semillas 05/06 admiten ENSAYO y DEMO; 04 solo ENSAYO. Falta pasarlo a `VERTEX_DEMO`. |
| F04 | 30/11/2026 | `seeds/04b_demo_cajas.sql` (nueva), `seeds/05_demo_planta_ceros.sql`, `seeds/06_demo_mediciones_ceros.sql` | Etapa 2 pasada a `VERTEX_DEMO` (respaldo `VERTEX_DEMO-antes-etapa2-20261130.bak`): V008, V009, V011, V012 y 27 procedimientos nuevos; los 14 existentes eran idénticos y no se tocaron. 04b = la 04 para DEMO (actor `admin.demo`); 05 usa `admin.demo` si no hay `admin.vertex`; 06 borra su `#b` antes del recálculo (chocaba con la de `sp_vx_estados_recalcular`). Integridad OK; CERO-010 y CERO-011 intactos; base ~1,9 GB. |
| F04 | 30/11/2026 | `seeds/04_prueba_cajas_ensayo.sql` (borrada), `seeds/04b_demo_cajas.sql`, `seeds/05_demo_planta_ceros.sql`, `seeds/06_demo_mediciones_ceros.sql`, `migrations/V011__sondas.sql`, `migrations/V012__cajas_nodos_tomas.sql`, `tests/V011_sondas_pruebas.sql`, `tests/V012_cajas_pruebas.sql` | `VERTEX_ENSAYO` borrada del servidor: fuera la semilla 04 y las menciones al ensayo; 05 y 06 solo admiten `VERTEX_DEMO`; las pruebas se corren en una base de pruebas restaurada. |
| F04 | 30/11/2026 | `procedures/R__sp_vx_equipos_listar.sql` (nuevo) | CEROS activos con lecturas (`EXISTS` sobre `IX_Mediciones_Equipo_Tiempo`) y su línea, caja y toma vigentes; ~20 ms. Aplicado en `VERTEX_DEMO` (sin respaldo: solo un procedimiento nuevo). |
| F04 | 30/11/2026 | `migrations/V013__cambios_estado.sql`, `procedures/R__sp_vx_{cambios_estado_detectar,cambios_estado_listar,cambio_estado_clasificar}.sql`, `procedures/R__sp_vx_equipos_listar.sql`, `scripts/{10_revertir_V013,11_ceros_001_070_demo}.sql` | Punto 2 (commit `99a47b0`): cambios de estado y cortes de energía; 70 CEROS demo con Disponibles; `disponible` en `sp_vx_equipos_listar`. |
| F07 | 05/12/2026 | `procedures/R__sp_vx_espacio_obtener.sql`, `tests/V016_retencion_pruebas.sql` | S0: capacidad 10.240 MB y límite `LIMITE_10GB` (operativo, fijado por el servidor); aplicado solo en `VERTEX_PRUEBA`, a `VERTEX_DEMO` llega en S11 |
| F07 | 05/12/2026 | `migrations/V017…V028`, `scripts/15…26` (reversas), 131 `procedures/R__*` (≈ 55 nuevos), `tests/S2_A…S2_D_*.sql` | S2: modelo nuevo en `VERTEX_PRUEBA` (aplicar → revertir → aplicar), pruebas 276/0 en `BEGIN TRAN … ROLLBACK` con guarda de `VERTEX_PRUEBA`; detalle en `docs/fases/F07_implementacion/ESTADO.md` (S2). `VERTEX_DEMO` sin cambios hasta S11 |
| F07 | 07/12/2026 | `migrations/V029__guardamotor_por_toma.sql`, `scripts/27_revertir_V029.sql`, `scripts/{minado_S3_bloque1.sh,verificar_S3_bloque1.sql}`, `procedures/R__sp_vx_{sonda_asignar,inversor_asignar_toma,nodo_asignar_caja,caja_activar,toma_configurar,rol_guardar,usuario_area_asignar}.sql` | S3 bloque 1: catálogo y ubicaciones minados en `VERTEX_PRUEBA` (78/78); `@desde` opcional, guardamotor por toma, roles digitables y áreas por usuario |
| F07 | 07/12/2026 | `migrations/V030__lote_vencido_cierre_encadenado_ordenes_sap.sql`, `scripts/28_revertir_V030.sql` | S3: fechas vigentes/reales del lote, `ProduccionLoteFechas`, `ProduccionLoteMes`, `CargasOrdenesMant` y órdenes SAP (especialidad, fechas) (decisiones 101–110). Procedimientos `R__sp_vx_{lotes_vencer,lote_siguiente_elegir,ordenes_cargar,orden_clasificar,ordenes_confirmar,ordenes_pendientes}`, `R__vw_vx_lotes_franja_roja`; cambian `lote_cerrar`, `cierre_mes_archivar`, `produccion_horas_confirmar`, `fn_vx_produccion_tramo_ceros` (CERO doble) y `@desde` de 4 sp del bloque 1; `tests/S3_V030_{A,B}_*`, `scripts/rehacer_VERTEX_PRUEBA.sh`. `sp_vx_cambios_estado_detectar` (CERO doble) y pruebas `S2_A…D` autónomas. `VERTEX_PRUEBA` recreada: pruebas S2/S3 0 FALLO en base limpia y minada, bloques 1–2 minados de nuevo |
| F07 | 08/12/2026 | `scripts/{minado_S3_bloque3.sh,verificar_S3_bloque3.sql}`, `scripts/minado_S3_bloque{1,2}.sh` | S3 bloque 3: lecturas de 5 min de julio en `VERTEX_PRUEBA` (fp del motor de cada toma); verificador de 27 chequeos escrito y corrido por un agente auditor (27/0) y conformidad del agente B; los guiones de minado ya no corren su verificador |
| F07 | 09/12/2026 | `migrations/V031__inversor_nodo_energia_linea_conexion_vigente.sql`, `procedures/R__fn_vx_{motor_vigente,energia_linea,conexion_en,lecturas_equipo_conexion,lote_equipo_mes}.sql`, `procedures/R__sp_vx_{inversor_asignar_toma,estados_recalcular,produccion_horas_confirmar,produccion_lote_cerrar,cierre_mes_archivar,compilacion_mensual}.sql`, `R__fn_vx_produccion_tramo_ceros.sql`, `tests/S3_V031_conexion_energia_pruebas.sql` | S3 V031 por equipo (dec. 111): tramo con punto en la caja, energía por equipo, sello `ProduccionLoteEquipo` (lote × mes × equipo, inalterable); sin `kwh_otros`. Aplicada en `VERTEX_PRUEBA` (minada) 08/12: S3_V031 12/0, S2 y S3_V030 0 FALLO. También `R__sp_vx_interrupciones_revisar` (desborde de fecha sin marca) |
| F07 | 09/12/2026 | `scripts/{minado_S3_bloque1b.sh,verificar_S3_bloque1b.sql}`, `scripts/verificar_S3_bloque1.sql` | S3 bloque 1b en `VERTEX_PRUEBA`: 106 tramos activos como el boceto C3, puntos 3–4 por caja y los 120 inversores de tramo con punto desde 01/07; verificador aparte 39/0; el del bloque 1 ajustado (77/1, fallo previo del bloque 3) |
