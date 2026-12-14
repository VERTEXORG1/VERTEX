# Cambios de API v2: identity, auditoria, cambios-estado, captura, retencion

Agente 08 (backend). Solo lo que cambia para el frontend; lo no listado queda igual.

## identity (usuarios y roles conservan guid en v2)
Sin cambios de ruta, parametros ni respuesta:
- POST /api/identity/login, POST /api/identity/password/cambiar, GET /api/identity/usuarios, GET /api/identity/roles,
  POST /api/identity/usuarios, POST /api/identity/usuarios/:id/restablecer. `usuario_id` y `:id` siguen siendo guid.
- GET /usuarios ahora lee v2.Usuarios y solo lista `puede_entrar = 1` (el personal sin acceso, fusionado en Usuarios, no aparece).

## auditoria
- GET /api/admin/auditoria (registro de cambios): parametros y campos sin cambios (`id` sigue siendo texto: ahora viene de auditoria_num / cambio_num).
  Las filas historicas pueden traer entidad `CajasInversores`; las nuevas, `Cajas`.

## cambios-estado
- GET /api/admin/cambios-estado: respuesta `{ pendientes_total, referencia, clave_min, pendientes, historial, cortes, interrupciones }`.
  - NUEVO `interrupciones` (interrupciones de energia y red, v2.EventosRed tipo ENERGIA).
  - Campos de `pendientes` e `historial`: `cambio_id` -> `cambio_num`; `toma` -> `inversor_num` (+ `inversor2_num`, `desde`, `hasta`, `ventanas`, `resuelto_en`, `modo_detectado`); `clasificado_usuario` = username.
  - `interrupciones`: `interrupcion_id` -> `evento_red_id`; `linea` -> `sistema`; `nodo_num` -> `caja_num`; `nodos_afectados` -> `cajas_afectadas`; `tomas_en_marcha` -> `inversores_en_marcha`; + `alcance`, `clase`, `causa_id`, `origen`.
- POST /api/admin/cambios-estado/:id/clasificar: `:id` es ahora el `cambio_num` (entero positivo, ya no guid); otro valor -> 400 «El aviso no es válido.». Cuerpo igual (`motivo`, `nota`). Respuesta: `cambio_num` en lugar de `cambio_id`.

## captura (ESP32; formato del firmware SIN cambio)
- POST /api/captura/lotes: cabeceras, cuerpo y respuesta `{ recibidas, nuevas, duplicadas, rechazadas, mediciones }` igual. `mediciones` ahora siempre 0.
  Respuesta nueva opcional: `ventanas_nodo`, `eventos`, `omitidas`; cada `alarma[]` agrega `caja_num`, `caja_codigo`, `inversor_num`.
- El dispositivo se identifica por `NODO-<MAC>` = v2.Cajas.mac (la caja es el nodo).

## retencion
Sin rutas HTTP propias en este grupo (servicio interno). Cambia el contenido del archivo mensual DATOS_5MIN:
- Tablas: `LecturasInversor5min` (por linea; `toma_num` -> `inversor_num`), `LecturasNodo5min` (planta; `nodo_num` -> `caja_num`), `BloquesEstado` (planta, solo clase R). Ya no hay `LecturasInversorExtra`, `EstadoRegistros` ni `Mediciones`.
- Base temporal de restauracion: tablas en esquema `v2` de VERTEX_RESTAURA_*.
