# Cambios de API v2: admin-espacio, admin-minado, admin-planta, admin-roles, admin-sondas

Para el agente de frontend. Solo lo que cambia (viejo → nuevo). Lo no listado queda igual. Los usuarios siguen con guid (`usuarioId`); las cajas siguen por código (`L1-C01`).

## admin-planta
- `GET /api/admin/distribucion`, `GET /api/admin/arbol`: igual. Cada caja trae ahora `caja_num` (distribución) y cada toma `inversor_num`. **Desaparece `ubicacion`** de la caja. `nodo.nombre` siempre null; el nodo es el ESP32 de la caja.
- `GET /api/admin/cajas/:codigo`: `caja.ubicacion`, `creada_en`, `activada_en`, `actualizada_en` llegan en null (la caja v2 no los guarda); nuevos `caja_num`, `sistema_id`, `instalada_en`. `nodo.nombre` null. `tomas[].inversor_num` nuevo. El historial es el de ESP32 de la caja.
- `PATCH /api/admin/cajas/:codigo`: **ya no acepta `ubicacion`**; cuerpo `{ observaciones, motivo }` (observaciones obligatoria en el cuerpo; null o vacío la borra). Respuesta: `caja, observaciones, cambio, caja_num`.
- `POST /cajas/:codigo/activar|desactivar`: respuesta con `caja_num` extra. Desactivar **ya no da 409 CAJA_CON_NODO** (toda caja tiene ESP32).
- `GET /api/admin/nodos`: una fila por caja (también apagadas); sin RECEPTOR_BANCO ni PILOTO. Campos nuevos `caja_num`, `nodo_num` (= caja_num), `ultimo_contacto`; `nombre` = `NODO <caja>`.
- `GET /nodos/:mac/historial`: ahora periodos de ESP32 de la caja: `mac, caja, desde, hasta, motivo, usuario`.
- `POST /api/admin/nodos`: **ya no registra** un nodo nuevo; edita el ESP32 de una caja existente. Cuerpo: `mac, fecha_instalacion, intervalo_envio_min, motivo`. **Se quitan `nombre` y `dispositivo_codigo`.** Siempre 200 (nunca 201). MAC desconocida = 404. Para un ESP32 nuevo: `POST /cajas/:codigo/nodo` (reemplaza el de la caja).
- `POST /cajas/:codigo/nodo`: misma ruta; asignar = reemplazar el ESP32 de la caja. Códigos 409: `REEMPLAZO_REQUIERE_CONFIRMACION` (la caja ya tiene otro) y `TRASLADO_REQUIERE_CONFIRMACION` (la MAC está en otra caja: al confirmar, las dos cajas intercambian ESP32). Respuesta: `mac, caja, desde, cambio, trasladado, caja_anterior, nodo_reemplazado, caja_num`.
- `POST /nodos/:mac/retirar`: **retirada en la práctica**: el procedimiento responde 400 con mensaje (el ESP32 es parte de la caja; para cambiarlo, asignar otro; para dejar de usarla, apagar la caja). Quitar el botón.
- `POST /cajas/:codigo/tomas` (AGREGAR/QUITAR): **`numero` ahora es obligatorio también en AGREGAR** (no hay "primera toma libre"). AGREGAR reactiva un inversor ya registrado en esa posición (sin inversor: 404; crearlo con `POST /inversores`). QUITAR con CERO vigente: 409 `TOMA_CON_CERO` (antes `TOMA_CON_INVERSOR`). Respuesta: `caja, numero, activa, cambio, inversor_num`.
- `POST /api/admin/inversores`: un inversor vive en una caja. Al crear son obligatorios `caja_codigo`, `posicion_en_caja` (1-8) y `direccion_modbus` (1-247). Campos nuevos opcionales: `marca, corriente_nominal_ca, corriente_motor_programada_ca, potencia_kw, firmware`. `perfil_codigo` hasta 120 (el perfil es el modelo). Respuesta: `serie, modelo, perfil, creado, cambio, marca, motor, inversor_num, caja, posicion_en_caja`. Al editar no cambia de caja/posición.
- `POST /cajas/:codigo/tomas/:numero/inversor`: igual en cuerpo; respuesta con `inversor_num` y `inversor_reemplazado`. Si la posición la ocupa otro inversor, intercambian posiciones. Nuevos 409 `CERO_EN_OTRA_TOMA`/`TRASLADO_REQUIERE_CONFIRMACION` siguen. (El procedimiento acepta `motor_codigo`; el backend aún no lo recibe: si el CERO tiene varios motores responde 400 `MOTOR_REQUERIDO`.)

## admin-sondas
- `GET /api/admin/sondas`: cada sonda trae además `sonda_id` (número) y `funcion` (código de función del motor). Solo ve sondas asignadas de las secciones del usuario (admin: todas).
- `POST /api/admin/sondas` (201): respuesta `sonda_id, rom, alias, estado` (`sonda_id` numérico, antes guid).
- `POST /api/admin/ceros/:codigo/sonda`: cuerpo con `funcion_codigo` opcional (si el CERO tiene varias funciones posibles y no se indica, 400 pidiéndola). Resto igual; motivo hasta 300 caracteres.
- `POST /sondas/:rom/desasignar|baja`, `GET /sondas/:rom/historial`, `GET|PUT /opcion`: igual (motivo máx. 300). Historial: `rom, cero, desde, hasta, motivo, usuario, funcion`. `PUT /opcion` devuelve además `cambio`.

## admin-roles
- `GET|PUT /api/admin/roles`: sin cambios de contrato. Internamente lee `v2.Catalogos` y `v2.Permisos`. Nota: `sp_vx_permisos_pestana_listar_v2` solo trae permisos directos del usuario (los de rol no se suman).

## admin-minado
- `GET /api/admin/minado/columnas-fecha` (lista blanca): **claves de tabla renombradas** (nombres v2): `InterrupcionesEnergiaRed` y `EventosTension` → `EventosRed`; `ProduccionTramos` → `CorridasLote`; `CalendarioLineas` → `CalendarioSistemas`; `IntervencionesMantenimiento` → `Intervenciones`; `EventosInversor` → `Eventos`; `ProduccionLoteFechas` → `HistorialPlanes`; `PaquetesAdquisicion` → `Paquetes` (columna `recibido_en`). `CambiosEstado` suma `desde, hasta, resuelto_en` y absorbe los avisos de lectura sin identificar (`AvisosLecturasSinIdentificar`, ya no existe). Retiradas (sin gemelo): `ProduccionLoteMes`.
- Errores del minado: `tabla` toma esos nombres v2; `errorId` y `filaId` siguen numéricos (ahora INT, hasta 9 dígitos); `loteId` sale ahora de `CorridasLote`.

## admin-espacio
- `GET /api/admin/espacio`: `grupos` pierde `MEDICIONES` (la tabla no existe en v2). El grupo `RESUMENES` ahora suma `ResumenDiarioEquipo`, `ResumenDiarioCaja`, `ArchivosDetalle`, `GraficasGuardadas`. Los demás campos igual.
- Cierres/compilaciones/gráficas/CSV/purga: misma forma. `linea` sigue siendo `Sistemas.numero` (1-6). El archivo de cierre puede traer `planta_num` (el backend no lo expone todavía).
- Compilar un mes ya no puede dar 404 "mes no compilado" ni 409 "mes purgado" al guardar la gráfica (ese control lo hace la compilación).

## Rutas retiradas
Ninguna ruta de estos cinco dominios responde 410: todas tienen gemelo `_v2`. Retirada de hecho: `POST /nodos/:mac/retirar` (400 con mensaje).

## Pendiente fuera de mi grupo
- Frontend: quitar `ubicacion` (cajas), `nombre`/`dispositivo` al editar nodo, botón retirar nodo, grupo `MEDICIONES`; renombrar claves de tabla del minado.
- `database/`: confirmar que `sp_vx_nodo_registrar_editar_v2` y `sp_vx_toma_configurar_v2` (`@guardamotor`) se quedan así; el backend no envía `guardamotor` ni `motor_codigo`.
