# Etapa 2 · contrato de la API admin-planta (29/11/2026)

Todas: `authenticate` + solo ADMINISTRADOR (otro rol 403, también al leer). Errores `{ error, mensaje, codigo? }`.
400 validación y `CAJA_APAGADA`; 404; 409 `TRASLADO_REQUIERE_CONFIRMACION`, `REEMPLAZO_REQUIERE_CONFIRMACION`, `CAJA_CON_NODO`, `TOMA_CON_INVERSOR`, `CERO_EN_OTRA_TOMA`; 503 sin base.
Reautenticación: con `confirmar_traslado: true` (sondas: `confirmarTraslado: true`) se exige `password_actual`: sin ella 400 "Confirma tu contraseña para continuar.", incorrecta 403, bloqueo 429.
Caja `L1-C01`..`L6-C10`; MAC 12 hex (con o sin `:`/`-`). Todo POST/PATCH lleva `motivo`.

## GET
- `/api/admin/distribucion?linea=1..6` →
  `{ lineas: [ { linea, cajas: [ { linea, posicion, caja, estado: ACTIVA_CON_NODO|ACTIVA_SIN_NODO|APAGADA, activa, ubicacion|null, observaciones|null, nodo: {mac,nombre,desde,firmware_version|null,intervalo_envio_min}|null, tomas_activas, tomas: [ { toma, conectada, inversor: {serie,modelo,perfil|null,desde}|null, cero|null, sonda: {rom,alias|null}|null } ] } ] } ] }`
- `/api/admin/arbol?linea=&solo_activas=true` → `{ lineas: [ { linea, cajas: [ { linea, posicion, caja, estado, nodo: {mac,nombre}|null, tomas: [ { toma, inversor: {serie,modelo}|null, cero|null } ] } ] } ] }`
- `/api/admin/cajas/:codigo` → `{ caja: {linea,posicion,caja,estado,activa,ubicacion,observaciones,creada_en,activada_en,actualizada_en}, nodo: {mac,nombre,fecha_instalacion,intervalo_envio_min,firmware_version,dispositivo,desde}|null, tomas: [como distribución], historial: [{mac,nombre,desde,hasta|null,motivo,usuario}] }`
- `/api/admin/nodos` → `{ nodos: [{mac,nombre,fecha_instalacion,intervalo_envio_min,firmware_version,dispositivo,caja|null,desde}] }`
- `/api/admin/nodos/:mac/historial` → `{ historial: [{mac,caja,desde,hasta|null,motivo,usuario}] }`

## Escrituras
- POST `/cajas/:codigo/activar` | `/desactivar` `{motivo}` → `{caja,activa,cambio[,activada_en]}`
- PATCH `/cajas/:codigo` `{ubicacion?, observaciones?, motivo}` → `{caja,ubicacion,observaciones,cambio}`
- POST `/nodos` `{mac, nombre? (obligatorio al registrar), fecha_instalacion? AAAA-MM-DD, intervalo_envio_min? 1..1440, dispositivo_codigo?, motivo}` → 201/200 `{mac,nombre,fecha_instalacion,intervalo_envio_min,dispositivo,creado,cambio}`
- POST `/cajas/:codigo/nodo` `{mac, motivo, confirmar_traslado?, password_actual?}` → `{mac,caja,desde,cambio,trasladado,caja_anterior,nodo_reemplazado}`
- POST `/nodos/:mac/retirar` `{motivo}` → `{mac,caja_anterior,hasta,cambio}`
- POST `/cajas/:codigo/tomas` `{accion: AGREGAR|QUITAR, numero? 1..8 (obligatorio al quitar), motivo}` → `{caja,numero,activa,cambio}`
- POST `/inversores` `{modelo, serie, perfil_codigo?, motivo}` → 201/200 `{serie,modelo,perfil,creado,cambio}`
- POST `/cajas/:codigo/tomas/:numero/inversor` `{serie, cero_codigo?|null, motivo, confirmar_traslado?, password_actual?}` → `{serie,caja,toma,cero,desde,cambio,trasladado,inversor_reemplazado}`
- Sondas: `POST /ceros/:codigo/sonda` con `confirmarTraslado: true` ahora exige `password_actual`; su 409 conserva `{requiereConfirmacion, ceroActual}`.
