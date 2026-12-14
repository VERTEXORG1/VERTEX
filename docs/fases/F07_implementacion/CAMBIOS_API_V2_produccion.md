# Cambios de API v2: dominio producción (agente 08)

Rutas y formas de entrada no cambian: ids de lote y tramo siguen siendo enteros (`lote_id`, `tramo_id`); `linea` sigue siendo el número 1-6 (= `Sistemas.numero`). `actor_id` sigue siendo guid (usuarios). No hay rutas retiradas (410) en este grupo.

## GET /api/produccion/lotes  (sp_vx_produccion_lotes_listar_v2)
- Parámetros de la ruta: igual (`linea`, `estado`, `mes`).
- Fila de `lotes`: `linea_id` (guid) -> `sistema_id` (número); `linea` = número de sistema; `linea_codigo` = `Sistemas.codigo`. Los m² por calidad salen ahora de las corridas (mismas columnas).

## GET /api/produccion/lotes/:id  (sp_vx_produccion_lote_detalle_v2)
- Cabecera `lote`: `linea_id` -> `sistema_id`; `linea` y `linea_codigo` como arriba.
- `tramos[]` (corridas): `m2_primera/segunda/rotura`, `m2_nota`, `m2_por`, `m2_en` salen de la misma fila de corrida (antes ProduccionTramoM2). `hash` sigue como texto hex.
- `tramos[].cajas[]`: ahora de `fn_vx_corrida_ceros_v2` / `fn_vx_corrida_cajas_v2`; mismas columnas (`caja_codigo`, `posicion`, `cero_codigo`, `piezas`, `m2`, `perdida`, `obstruido_s`, `horas`, `ah`, `kwh`, `seg_marcha`, `arranques`, `rol_cero`). El sello por caja ya no es tabla: el hash cubre el desglose diario.
- El procedimiento devuelve un 6.º resultado (cierres del lote, versión más alta vale) que la API todavía NO expone.

## POST /api/produccion/programa/validar y /programa  (sp_vx_produccion_programa_cargar_v2)
- Entrada igual (`texto`). Resumen: `planta_id` -> `planta_num` (si el procedimiento lo devuelve). Filas: `linea_id` -> `sistema_id`; `linea` = número; `linea_codigo`.
- El consecutivo de lotes es ahora una SEQUENCE: una carga fallida puede dejar un hueco en `numero` (no en el código por línea/mes).

## POST /api/produccion/lotes/:id/accion  (sp_vx_produccion_lote_accion_v2)
- Entrada igual (accion, nota, m2_primera/segunda/rotura). Respuesta igual: `lote_id, codigo, estado, tramo_id, tramo_numero, m2_tramo_id`.

## PUT /api/produccion/tramos/:id/m2  (sp_vx_produccion_m2_guardar_v2)
- Entrada igual. Devuelve la fila guardada de la corrida (m2 por calidad + nota). "Ya guardado" = `m2_guardado_en` no nulo (409 como antes).

## GET/PUT /api/produccion/config  (sp_vx_produccion_config_leer/cambiar_v2)
- Igual: `clave, valor, descripcion, actualizado_en, actualizado_por`. Ahora viven en `v2.Parametros`.

## GET /api/produccion/c3 y /c3/lote/:loteId  (SQL en línea, c3.repository.ts)
- JSON de respuesta (`RespuestaProduccionC3`, `DetalleLoteC3`) SIN cambios de campos; solo cambian las tablas de origen:
  ProduccionLotes/Tramos/TramoM2 -> v2.ProduccionLotes/v2.CorridasLote; CalendarioLineas -> v2.CalendarioSistemas;
  LecturasPiezasNodo -> v2.LecturasNodo5min (solo cajas con `sensor_piezas = 1`); ProgramasMensuales, ProduccionLoteCierre -> v2;
  fn_vx_lote_equipo_mes / fn_vx_conexion_en -> `_v2`; LecturasInversor5min -> v2 (llave equipo_num).
- Cambios de comportamiento a vigilar:
  1. `ProduccionLoteMes` es ahora la vista `v2.vw_ProduccionLoteMes` (solo meses SELLADOS en ProduccionLoteEquipo) y NO trae `m2`: el respaldo de m² "de LoteMes" queda en null (`m2Censados`/`flujo.m2` caen a cierre o corridas). Los kWh de meses sin sellar no aparecen en `flujo.kwh`.
  2. `mesCerrado` = existe fila COMPILACION en `v2.ArchivosDetalle` para el mes (ya no hay ResumenMensualEquipo ni CompilacionesMensuales).
