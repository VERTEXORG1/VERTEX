# Cambios de API v2 · equipos, energía, gráficas (agente 08)

Solo lo que cambia para el frontend. Lo no listado queda igual. Sin rutas retiradas (410) en este grupo.

## /api/equipos (equipos.controller / ficha.controller)
- `GET /api/equipos` → `equipos[]`: `linea` (número) **sale**; entra `sistema` (código del sistema, string; null si no está conectado).
  Nuevos campos: `equipo_num`, `perfil` (TiposEquipo.codigo), `rol`, `lugar` (código de ubicación), `tiene_postdata`, `inversor_num`, `sistema_id`.
  `caja` (código) y `toma` (posición del inversor en la caja) y `disponible` igual. Ahora solo trae los CEROS de las secciones que el
  usuario puede ver (ADMINISTRADOR todos; sin área ninguno).
- `GET /api/equipos/:codigo` → igual (`area` = nombre de la sección del equipo).
- `GET /api/equipos/:codigo/bloques|resumen` → sin cambio de forma (mismo procedimiento v2, mismas columnas).
- `GET /api/equipos/:codigo/mediciones` → sin cambio de forma. Equipo inexistente o fuera de las secciones del usuario → 404.
  CERO-011 (prueba): `dispositivo.codigo` ahora es el código de la caja y `ultimo_contacto` el último paquete de esa caja. Solo las 6
  variables de `vw_MedicionesUnificadas_v2` (CORRIENTE, VOLTAJE_MOTOR, POTENCIA_MOT, TEMPERATURA_MOT...) tienen puntos en ese modo.
- `GET /api/equipos/:codigo/bateria` → misma forma; `nivel` ahora = `bateria_pct` del ESP32 de la caja donde está conectado el CERO
  (la tabla Mediciones ya no existe). `nivel: null` si el CERO no está en ninguna caja.
- `GET /api/equipos/:cero/ficha` → `:cero` = código o `equipo_num` (ya no acepta GUID). Respuesta:
  - `cero.equipoId` y `cero.num` **salen**; entra `cero.equipoNum`.
  - `motores[].motorId` pasa de guid a número. `motores[].toma` agrega `inversorNum`; `toma` sigue siendo la posición en la caja.
  - `lugar.vigente.linea` → `lugar.vigente.sistema` (código del sistema).
  - `tomaHistorial[]` agrega `inversorNum`.
  - `motores[].sonda.codigo` (alias o huella en hex de 16 caracteres) y `baliza` igual.

## /api/energia (energia.controller)
- `GET /api/energia/c3?desde&hasta&lote` → forma de la respuesta **sin cambio** (siguen `linea` 1–6 = número del sistema, `caja` = código de caja,
  `loteId`). Cambios de contenido: `medidores` sale de LecturasMedidorEnergia (sin filtro `activo`); `precios.tarifas` = CostosUnitarios con franja;
  `repuestosUnd/Cop` usa `cantidad_usada`; `equipos[].tipo` se arma desde `TiposEquipo.grupo` (CERO / MOTOR_TRAMO_CORREA / otros).

## /api/graficas (graficas.controller)
- Sin cambio de parámetros ni de respuesta (los procedimientos v2 conservan firma y columnas). `usuario_id` sigue siendo guid; `id` de vista
  sigue siendo entero.
