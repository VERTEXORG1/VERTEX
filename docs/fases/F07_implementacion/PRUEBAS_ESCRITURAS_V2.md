# Pruebas de escrituras v2 (13-14/12/2026)

Backend en `localhost:3100`, usuario `prueba_v2` (ADMINISTRADOR). Verificación en `VERTEX_V2` con `sqlcmd`.

## 0. Base conectada
Sesión del backend vista en `sys.dm_exec_sessions`: `app_demo_user` sobre `VERTEX_V2`. El login funciona con `prueba_v2`, que solo existe en `v2.Usuarios` de esa base.
Aviso: `apps/backend/.env` dice `DB_NAME=VERTEX_PRUEBA`. El proceso usa `VERTEX_V2` por una variable de entorno de la consola de arranque, porque `--env-file` no pisa variables ya definidas. Es una trampa si alguien arranca sin esa variable.

## 1. Resultados
Tiempos = `time_total` de curl, con la base local.

| Ruta | Método | HTTP | ¿Fila correcta en base? | Tiempo | Nota |
|---|---|---|---|---|---|
| /api/admin/tablas/Secciones/filas | POST | 200 | Sí (id numérico 10, orden 99, activo 1) | 0,32 s | llave numérica |
| /api/admin/tablas/Secciones/filas/10 | PUT | 200 | Sí (nombre, orden 98, activo 0) | 0,24 s | |
| /api/admin/tablas/Secciones/filas | POST (código vacío / orden "abc") | 400 | n/a, sin fila | 0,21 s | «Fila 1: Código: es obligatorio», «Orden: debe ser un entero entre 0 y 255» |
| /api/admin/tablas/Secciones/filas | POST (sin motivo o motivo corto) | 400 | n/a | 0,21 s | «El motivo debe tener al menos 10 caracteres» |
| /api/admin/tablas/Secciones/filas/abc | PUT | 400 | n/a | 0,22 s | «El identificador de la fila no es válido» |
| /api/admin/tablas/Secciones/filas | POST (código ya existente) | 200 | Pisó el nombre de la fila existente | 0,23 s | ver F2 |
| /api/admin/tablas/Catalogos/filas | POST | 200 | Sí (id 168, llave de texto catalogo+codigo) | 0,29 s | |
| /api/admin/tablas/Catalogos/filas/168 | PUT | 200 | Sí | 0,24 s | |
| /api/admin/tablas/Roles/filas | POST | 200 | Sí (rol_id GUID) | 0,28 s | llave GUID |
| /api/admin/tablas/Roles/filas/{guid} | PUT | 200 | Sí | 0,26 s | |
| /api/admin/tablas/FuncionesMotor/filas | POST | 200 | Sí (tipo_equipo 2, funcion 4, ZZ_FUNC) | 0,26 s | llave compuesta |
| /api/admin/tablas/ProduccionProductos/filas | POST | 200 | Sí (id 72) | 0,26 s | |
| /api/admin/parametros | POST | 200 | Sí; la segunda llamada cerró la vigencia anterior (hasta = desde de la nueva) | 0,30 / 0,23 s | |
| /api/admin/parametros | POST (valor vacío) | 400 | n/a | 0,21 s | |
| /api/admin/sondas | POST | 201 | Sí (sonda_id 219, activa) | 0,26 s | repetir el ROM da 409; ROM malo da 400 |
| /api/admin/ceros/CERO-001/sonda | POST | 200 | Sí (asignación 520, sonda 219, equipo 153) | 0,31 s | reemplazó la sonda 1 sin pedir confirmación (por diseño, devuelve `sonda_reemplazada`) |
| /api/admin/sondas/{rom}/historial | GET | 200 | Sí | 0,32 s | |
| /api/admin/sondas/{rom}/desasignar | POST | 200 | Sí (hasta con hora) | 0,26 s | sin motivo da 400 |
| /api/admin/sondas/{rom}/baja | POST | 200 | Sí (estado baja, baja_en con hora) | 0,27 s | |
| /api/admin/opcion | PUT | 200 / 400 | sin cambio (misma opción B) / «debe ser A o B» | 0,26 / 0,22 s | |
| /api/admin/cajas/L1-C01 | PATCH | 200 | Sí (observaciones) | 0,30 s | sin `observaciones` da 400 |
| /api/admin/cajas/L1-C01/desactivar y /activar | POST | 200 | Sí (activa 0 y luego 1) | 0,24 / 0,23 s | |
| /api/admin/nodos | POST | 200 | Sí (intervalo 7, instalada_en 2026-06-16) | 0,25 s | MAC mala da 400 |
| /api/admin/cajas/L1-C01/nodo | POST | 200 | Sí (cambio=false, misma MAC) | 0,25 s | |
| /api/admin/nodos/{mac}/retirar | POST | 400 | n/a | 0,24 s | retirada en la práctica, como se documentó |
| /api/admin/inversores | POST | 201 | Sí (inversor_num 385, caja 1, posición 6, modbus 200, activo 1, conectado 1) | 0,30 s | |
| /api/admin/cajas/L1-C01/tomas | POST (QUITAR / AGREGAR) | 200 | Sí (activo 0 y luego 1) | 0,23 / 0,24 s | sin `numero` da 400 |
| /api/admin/cajas/L1-C01/tomas/6/inversor | POST | 200 | Sí (cambio=false, ya estaba) | 0,34 s | |
| /api/produccion/programa/validar | POST | 200 | n/a (solo valida; sin horas NULL) | 0,22-0,39 s | texto vacío da 400; formato «30×60» pegado como carácter mal codificado da RECHAZADA (es un artefacto del shell, no del backend) |
| /api/produccion/programa | POST (dic-2026) | 409 | n/a | 0,47 s | «ese mes ya tiene programa confirmado» (regla de negocio, correcto) |
| /api/produccion/programa | POST (mar-2027) | **500** | No se creó nada | 0,51 s | **F1** |
| /api/produccion/lotes/271/accion | POST DETENER (y con m2) | 200 | Sí (estado DETENIDO, cierre_tipo, m2 100/20/5 con m2_guardado_en) | 0,53-0,59 s | INICIAR sobre lote en proceso da 409; acción mala da 400 |
| /api/produccion/tramos/144/m2 | PUT | 409 / 400 | n/a | 0,47-0,65 s | tramo abierto, ya guardado, o m2 inválido: mensajes correctos. El camino feliz no se pudo probar sin un lote nuevo |
| /api/produccion/config | PUT | 200 | Sí (vigencia nueva 16, la 15 se cierra; luego se devolvió 15) | 0,58 / 0,53 s | clave inválida da 400 |
| /api/series (CERO-001, 1-31 jul, corr) | GET | 200 | n/a (lectura) | 0,49 s la primera, 0,28 s después | 14,9 kB |
| /api/series (CERO-001, 1-31 jul, rssi) | GET | 200 | n/a | 0,30 s | 30 kB |
| /api/series (CERO-050, 1-31 jul, pot) | GET | 200 | n/a | 0,33 s | |
| /api/series (CERO-001, 10-12 jul, temp) | GET | 200 | n/a | 0,34 s | |
| /api/series (...&inversor_num=145 / 99999 / abc) | GET | 400 | n/a | 0,22-0,24 s | «El CERO-001 no tiene el inversor 145», y «debe ser un número entero positivo» |

Total de escrituras distintas probadas: 29 rutas/casos con camino feliz. Una falla (F1). Una no se pudo completar (camino feliz de `PUT tramos/:id/m2` y de las acciones INICIAR/FINALIZAR/CANCELAR sobre un lote nuevo, por F1).

## 2. Fallos y observaciones (sin corregir)

- **F1 (falla, 500)**: `POST /api/produccion/programa` con un mes sin programa. Causa verificada en SQL con `EXECUTE AS USER='app_demo_user'`: `The UPDATE permission was denied on the object 'ProduccionLoteConsecutivo'` (la SEQUENCE `v2.ProduccionLoteConsecutivo`). El procedimiento `sp_vx_produccion_programa_cargar_v2` funciona con el usuario administrador del servidor (probado y revertido). Causa probable: falta `GRANT UPDATE ON OBJECT::v2.ProduccionLoteConsecutivo TO app_demo_user` (o `EXECUTE AS OWNER` en el procedimiento). Archivos: `database/migrations/V058__v2_produccion.sql` (creación de la SEQUENCE) y `database/procedures/R__sp_vx_lote_siguiente_elegir_v2.sql:117` (`NEXT VALUE FOR`; el mismo error afecta al `R__sp_vx_produccion_programa_cargar_v2.sql` y a `R__sp_vx_programa_modificar_v2.sql`). El backend lo devuelve como 500 genérico: `apps/backend/src/domains/produccion/produccion.controller.ts:164-171` (`postPrograma` → `responder`).
- **F2 (observación)**: `POST /api/admin/tablas/Secciones/filas` con un código que ya existe devuelve 200 `{"guardadas":1}` y sobrescribe el nombre, en vez de 409 de duplicado. Es un alta que actúa como upsert. Probable origen: el procedimiento de Secciones (alta) o `guardarFilas` en `apps/backend/src/domains/admin-tablas/admin-tablas.service.ts:205-240`. Falta confirmar si es intencional.
- **F3 (observación)**: `apps/backend/.env` apunta a `VERTEX_PRUEBA`; el backend en 3100 usa `VERTEX_V2` por una variable de entorno externa (ver sección 0).
- **F4 (observación)**: `/api/series` ignora en silencio el parámetro viejo `toma` (usa el primer inversor). Solo `inversor_num` filtra. `apps/backend/src/domains/series/series.service.ts:79-86`.
- Nota de método: probar `accion DETENER` obligó a usar un lote real en proceso (271, L6-2612-01), porque no se pudo crear uno nuevo (F1). Se revirtió por SQL (ver sección 3).

## 3. Qué se revirtió
Todo directo en SQL (con `QUOTED_IDENTIFIER ON`, en una transacción):
- Borradas las filas de prueba: `Secciones` ZZ_TEST_V2, `Catalogos` ZZ_TEST_CAT, `Roles` ZZ_ROL_TEST, `FuncionesMotor` ZZ_FUNC, `ProduccionProductos` «ZZ producto prueba», `Parametros` ZZ_PARAM_TEST (2 vigencias), `Inversores` ZZSERIE001 (385), `Sondas` 219 y su asignación 520.
- `Parametros` PROD_ESPERA_PAQUETE_MIN: borradas las vigencias 16 y 15 de hoy y reabierta la original (parametro_num 35, `vigente_hasta` NULL).
- `AsignacionesEquipo` 186 (sonda 1 en CERO-001): `hasta` de nuevo NULL (la asignación de la sonda de prueba la había cerrado).
- `Cajas` L1-C01: observaciones NULL, intervalo 5, instalada_en 2026-06-15, activa 1.
- Lote 271 y su tramo 144: estado EN_PROCESO; `cierre_*`, `fin_real`, `fin_fuente` y `m2_*` en NULL (como estaban antes de DETENER).
- Comprobado con consultas: 0 filas ZZ restantes y los valores originales de arriba.

Lo que NO se revirtió a propósito:
- `v2.Auditoria`: 40 filas nuevas de esta prueba (son el registro de las acciones; no se borra una bitácora).
- `v2.Usuarios.ultimo_acceso` de `prueba_v2` por los logins.
- Las secuencias/identidades avanzaron (ids 10, 168, 219, 385, 66-69 ya usados; huecos).
