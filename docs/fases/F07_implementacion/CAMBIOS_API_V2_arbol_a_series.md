# Cambios de API v2 · grupo arbol, bandeja, mantenimiento, periodo, series (agente 08, 13/12/2026)

Para el agente de frontend. Solo lo que cambió (viejo → nuevo). Todo lo demás de cada respuesta queda igual.
Ningún objeto retirado (sin gemelo) lo llamaba este grupo; `main.ts` solo cambió un comentario.

## GET /api/arbol
Sin cambios en la respuesta (`linea.numero`, `tramos[].caja_codigo`, `nodo_mac`, `ceros[]` igual).
Por dentro: `nodo_mac` = `v2.Cajas.mac` (la caja lleva su ESP32); CERO = `TiposEquipo.grupo = 'CERO'`.

## GET /api/bandeja?linea&cero&desde&hasta
- Parámetros iguales (`linea` = `Sistemas.numero`).
- Caso (`casos[]`): `toma` → **`posicion_en_caja`** (posición del inversor en la caja) y nuevo **`inversor_num`** (SMALLINT o null).
  `linea` sigue siendo `Sistemas.numero`; `caja` sigue siendo el código de la caja.
- `id` del caso: la clave tras el prefijo es **siempre un entero**. `CE:<cambio_num>` (antes uuid), `EV:<evento_id>`, `PA:<paro_id>`,
  `AV:<cambio_num>` (antes `aviso_id`; ahora es una fila de `v2.CambiosEstado` con tipo `LECT_SIN_IDENT`).
  Un id con uuid responde 400.
- `CE:` ya no incluye los tipos `LECT_SIN_IDENT` (van como `AV:`) ni `CONTROL_RESUMEN` (nuevo en v2, no se muestra: dudas abajo).
- Los textos de título siguen diciendo «toma N» (es la posición del inversor).

## GET /api/bandeja/caso/:id/serie
- `:id` = `CE:`/`EV:`/`AV:`/`PA:` + entero (ver arriba). Respuesta igual.

## GET /api/mantenimiento?desde&hasta
- `ordenes[].id` (uuid) → **`ordenes[].intervencion_num`** (entero).
- `ordenes[].tipo` ahora sale de `Intervenciones.clase` (PREVENTIVO / CORRECTIVO / INSPECCION), no de `tipo_mantenimiento` (que ahora es ELECTRICO/MECANICO).
- `mesCerrado`: ahora = el mes tiene fila COMPILACION en `v2.ArchivosDetalle`.
- Resto (`ceros[]`, `repuestos[]`, `personal[]`) igual.

## GET /api/mantenimiento/kpi?mes
Sin cambios en la respuesta.

## GET /api/periodo/momento?linea&desde&hasta
- `?linea=` acepta **código o número** de la línea (`Sistemas.codigo` / `Sistemas.numero`). Ya no acepta el uuid.
- `linea.id` (uuid) → **`linea.sistema_id`** (SMALLINT).
- `ceros[].ceroId` (uuid) → **`ceros[].equipo_num`**; `ceros[].cajaId` (uuid) → **`ceros[].caja_num`**.
- `cajas[].cajaId` (uuid) → **`cajas[].caja_num`**.

## GET /api/series?cero&desde&hasta&var&toma
- Parámetro `toma` (número de toma) → **`inversor_num`** (entero = `Inversores.inversor_num`; elige uno de los inversores del CERO). Inválido: 400.
- Respuesta: `toma` → **`inversor_num`**; `tomas[]` → **`inversores[]`** con `{ inversor_num, posicion_en_caja, inversor_serie, funcion, caja_num }`
  (antes `{ numero, inversor_serie, funcion, nodo_num }`). El RSSI sale de la caja (`caja_num`); ya no existe `nodo_num`.
- Texto del aviso sin inversor: «no está conectado a un inversor».
- 400 si el inversor pedido no es del CERO: «El CERO-xxx no tiene el inversor N.»

## GET /api/dashboard/resumen?cero&desde&hasta
- `info.tomas[]` → **`info.inversores[]`** (mismos campos que arriba); nuevo `info.caja_num`.
- `ubicacion.lugar_codigo` → **`ubicacion.ubicacion_codigo`**; `ubicacion.lugar_nombre` → **`ubicacion.ubicacion_nombre`**
  (de `vw_EquipoLugarVigente_v2`). `ubicacion.linea`, `caja_codigo`, `caja_posicion` iguales.
- `info.linea` = `Sistemas.numero` de la caja del CERO.

## shared/
- Nuevo `apps/backend/src/shared/ids.ts` (aditivo): `enteroPositivo(valor, max?)`, `esEnteroPositivo`, `MAX_SMALLINT`, `MAX_TINYINT`.
  En `shared/` no había validador de uuid (cada dominio tenía su regex local); no se borró nada.
- `shared/db.ts` y `shared/middleware/*` sin cambios (el usuario sigue siendo uuid: `v2.Usuarios.usuario_id`).
