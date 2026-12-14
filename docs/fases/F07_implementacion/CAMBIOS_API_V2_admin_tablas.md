# Cambios de API v2 · Administración › Tablas (agente 08, 13/12/2026)

Rutas sin cambio de forma: `GET /api/admin/tablas`, `GET /api/admin/tablas/:tabla`, `GET /api/admin/tablas/:tabla/formulario`,
`POST /api/admin/tablas/:tabla/filas`, `PUT /api/admin/tablas/:tabla/filas/:id`, `GET|POST /api/admin/parametros`.
Cambian los **nombres de tabla** (ahora las del esquema v2), los **campos** (= parámetros del SP `_v2`, sin alias a los viejos) y los **ids**.

## Reglas generales
- **Lista blanca = 65 tablas `v2.*`** (el «66» incluye `schema_migrations`, que vive fuera de `v2` y no se lista). Se mantienen los 8 sectores (`ele, mec, pro, ene, pla, red, usr, par`); las tablas nuevas de lecturas, eventos y retención quedaron repartidas en ellos (de solo lectura, edición `V`).
- **Ids de fila**: numéricos (`number`) en todas las tablas con editor, salvo `Roles` y `Usuarios` (GUID, `string`). `Areas`, `Nodos`, `TiposEquipo`, `PerfilesEquipo`, `Motores`, `Inversores`, `Sondas`, `Equipos` ya no usan GUID.
- **Listas**: las opciones de llave son números en texto (`'3'`); el valor sigue llegando como `string` y el backend lo convierte. Nombres nuevos de fuente solo interesan al backend.
- `FuncionesMotor`: el `id` de fila es `tipo_equipo_num * 1000 + funcion_motor_id` (la llave de v2 es compuesta).
- `Parametros` (antes `ParametrosHistorial`): `GET /api/admin/parametros` igual; `id` = `parametro_num`; `ambitoId` es el número del ámbito en texto (planta_num, sistema_id para LINEA, equipo_num, inversor_num, modelo_inversor_id, variable_num, caja_num para NODO).
- Formularios con **campo selector** (un solo formulario por tabla v2, el backend elige el procedimiento): `AsignacionesEquipo.objeto`, `MovimientosEquipo.accion`, `Usuarios.ficha`, `CostosUnitarios` (tarifa si hay `cop_kwh`, costo si hay `concepto`), `TiposEquipo` (perfil si hay `tipo_equipo_codigo`, grupo nuevo si no), `Cajas` (`mac_nuevo` reemplaza el ESP32). Los campos que no corresponden al selector se dejan vacíos (el backend los ignora y valida lo obligatorio del caso).

## Tablas renombradas o fusionadas (viejo → nuevo)
| Vieja | Nueva | Notas |
|---|---|---|
| Areas | **Secciones** | quita `descripcion`, `tiene_totalizador`; nuevo `orden`; id numérico |
| Lineas | **Sistemas** | quita `descripcion`; nuevo `tipo` (transporte/proceso/almacenamiento); `area_codigo` = código de la sección; `lado_codigo` se conserva; `linea_id` → `sistema_id` |
| TramosLinea | **Tramos** | quita `proceso`; nuevo `tipo` (tramo_linea, mesa, surtidor, ducto, banda); `linea_codigo` = código del sistema |
| CajasInversores | **Cajas** | quita `tomas`, `ubicacion`; `linea_codigo` → `sistema_codigo`; nuevos `mac` (obligatoria al agregar), `firmware`, `intervalo_envio_min`, `codigo` (solo lectura al editar), `mac_nuevo` y `confirmar_traslado` (solo al editar) |
| Nodos + Dispositivos + AsignacionNodoCaja | **Cajas** (el ESP32 es de la caja) | sin formularios de nodo; `PUT` con `mac_nuevo` reemplaza el ESP32 (`sp_vx_nodo_asignar_caja_v2`); no hay «retirar nodo»; ya no hay `nombre`, `tipo`, `lugar_id`, `fecha_instalacion` del nodo |
| Tomas | **Inversores** (la toma es el inversor) | no tiene tabla propia en la lista |
| Lugares | **Ubicaciones** | quita `caja_codigo`, `tramo_codigo`; el resto igual |
| UbicacionesActivo + TomaInversorHistorial | **MovimientosEquipo** | ver abajo |
| CodigosFallaInversor | **CodigosFalla** | igual |
| UmbralesInversor | **Umbrales** | `inversor_id` (guid) → `inversor_num` (lista de inversores) |
| CatalogosValores | **Catalogos** | `codigo` hasta 80, `nombre` hasta 300 |
| TiposEquipo + PerfilesEquipo | **TiposEquipo** | cada fila es un perfil; `tipo_equipo_codigo` = grupo; `tomas_esperadas` → `inversores_esperados` |
| TiposComponente | **Repuestos** | el tipo de componente es un repuesto |
| EquipoMotorHistorial, AsignacionSondaCero, EquipoComponenteHistorial, EquipoRolHistorial, AsignacionBalizaEquipo | **AsignacionesEquipo** | ver abajo |
| MedidoresEnergia | **retirado** | v2 no tiene tabla de medidores; ver `LecturasMedidorEnergia` |
| TarifasEnergia | **CostosUnitarios** | ver abajo |
| ProduccionProductos | igual | solo `nombre` y `activo` (sin espesor, esmalte, absorción) |
| CapacidadLineaFormato | **CapacidadFormato** | `linea_id` → `sistema_id` |
| CalendarioLineas | **CalendarioSistemas** | `linea_id` → `sistema_id` |
| Personal | **Usuarios** (ficha TECNICO) | `personal_id` ya no existe |
| ParametrosHistorial | **Parametros** | ver arriba |
| ConfiguracionSistema, ConfiguracionVariables, ConfiguracionCalculo | **retirados** (absorbidos en Parametros) | |
| Dispositivos, AsignacionNodoCaja, Tomas, TomaInversorHistorial, UbicacionesActivo, EquipoMotorHistorial… | salen de la lista | |

Tablas que solo se leen y son nuevas en la lista (`V`): LecturasInversor5min, LecturasNodo5min, Paquetes, EventosRed, SesionesMarcha, Eventos, CambiosEstado, BloquesEstado, CiclosMotor, Paros, Intervenciones, IntervencionPersonal, IntervencionRepuestos, CargasOrdenesMant, CorridasLote, ProduccionLoteEquipo, HistorialPlanes, ResumenDiarioEquipo, ResumenDiarioCaja, ArchivosDetalle, TareasProgramadas, UsuarioRoles, Auditoria. Salen: MapaRegistrosInversor sigue (H); `IntervencionesMantenimiento` → `Intervenciones`.

## Formularios con campos que cambian (viejo → nuevo)
- **LecturasMedidorEnergia (H)**: `medidor_id` → `medidor_codigo` (texto, ≤ 20); **nuevos** `alcance` (LINEA | AREA | PLANTA, obligatorio) y `sistema_id` (obligatorio solo con LINEA; prohibido con los otros).
- **CostosUnitarios (H)** (absorbe TarifasEnergia): `planta_id` → `planta_num`. Con `cop_kwh` (+ `franja`, vacío = UNICA) guarda **tarifa**; con `concepto` y `valor_cop`/`valor_min_cop`/`valor_max_cop` guarda **costo**; ambos o ninguno = 400.
- **PreciosProducto (H)**: sin cambio de campos (`producto_id`, `formato_id` siguen enteros).
- **PreciosRepuesto (H)**: `repuesto_id` ahora smallint; `planta_id` → `planta_num`.
- **Plantas**: quita `descripcion`; `activo` se conserva (columna `activa`).
- **Secciones / Sistemas / Tramos / Cajas / Ubicaciones / PuntosAcceso**: ver tabla arriba. En `PuntosAcceso` `lado_codigo` sigue igual.
- **MovimientosEquipo (H)**: campo `accion` (`MOVER` | `ASIGNAR_TOMA`).
  - `MOVER` (`sp_vx_equipo_mover_v2`): `tipo_activo` solo `EQUIPO`; `activo_id` = código del equipo; `lugar_id` → `ubicacion_id`; `inversor_serie` + `toma_numero` → `inversor_num`; nuevo `motor_id`; `fuente`, `desde`, `confianza_pct` igual; el motivo viaja como `@nota`.
  - `ASIGNAR_TOMA` (`sp_vx_inversor_asignar_toma_v2`): `serie`, `caja_codigo`, `toma_numero` (= posición en la caja), `cero_codigo`, `motor_codigo`, `confirmar_traslado`; **quita** `numero_en_caja`.
- **TiposEquipo**: campos `codigo`, `tipo_equipo_codigo` (grupo), `nombre`, `descripcion`, `motores_esperados`, `sondas_esperadas`, `inversores_esperados`, `funciones`, `activo`; solo al agregar un **grupo nuevo** (sin `tipo_equipo_codigo`): `es_movil`, `usa_roles`, `prefijo_codigo`. El PUT edita siempre un perfil.
- **Motores**: nuevo `regimen_alterno_json`; `tipo_equipo_codigo` ahora es el **grupo** (CERO, MOTOR_TRAMO_CORREA); el resto igual.
- **FuncionesMotor**: `tipo_equipo_codigo` ahora es el código de **TiposEquipo** (perfil, p. ej. CERO_DOBLE).
- **Inversores**: **quita** `motor_codigo`; **nuevos** `caja_codigo` y `posicion_en_caja` (obligatorios al agregar, solo al agregar); `direccion_modbus` obligatorio al agregar. Cambiar de caja o posición = `MovimientosEquipo` (ASIGNAR_TOMA). `corriente_motor_programada_ca` y `potencia_kw` se conservan como parámetros.
- **Umbrales (H)**: `inversor_id` → `inversor_num`.
- **Sondas**: `rom` = la huella de 64 bits en hexadecimal (16 caracteres); sin otros cambios.
- **AsignacionesEquipo (H)**: campo `objeto` (SONDA | MOTOR | COMPONENTE | BALIZA | ROL).
  - SONDA: `rom`, `equipo_codigo` (vacío = desasignar), `funcion_codigo`, `confirmar_traslado`.
  - MOTOR: `motor_codigo`, `equipo_codigo` (vacío = retirar).
  - COMPONENTE: `componente_id` (smallint), `equipo_codigo` (vacío = retirar).
  - BALIZA: `mac`, `equipo_codigo` (vacío = retirar), `confirmar_reemplazo`.
  - ROL: `equipo_codigo`, `rol` (**solo PRINCIPAL o RESERVA**; AUXILIAR ya no existe, no hay `principal_codigo`), `linea_codigo` (código del sistema; vacío = sin sistema).
- **Equipos**: `linea_codigo` → `sistema_codigo`; `num_serie` → `serie`; **quita** `descripcion`, `area_codigo`, `principal_codigo`; `tipo_equipo_codigo` = grupo y `perfil_codigo` = código del perfil; `rol` solo PRINCIPAL | RESERVA.
- **Componentes**: `tipo_componente_codigo` = código de un repuesto.
- **Repuestos**: `tipo_componente` → `generico` (código de otro repuesto); `tipo_equipo_id` → `tipo_equipo_num`; `perfil_id` desaparece (el perfil es un tipo); **nuevos** `grupo_equipo`, `es_serializado`.
- **PlanesMantenimiento**: `perfil_id` → `tipo_equipo_num`; `equipo_id` → `equipo_num` (smallint); **nuevos** `variable_num`, `limite`, `sentido`, `duracion_min` y `base` = `CONDICION`.
- **CausasParo**: sin cambio de campos (id smallint).
- **Balizas**: `lugar_id` → `ubicacion_id`; `pila_instalada_en` → `pila_fecha`.
- **CapacidadFormato (H)**: `linea_id` → `sistema_id` (smallint). **CalendarioSistemas (H)**: `linea_id` → `sistema_id`.
- **ProduccionProductos**: solo `nombre`, `activo`. **ProduccionFormatos**: igual (`ancho_cm`, `largo_cm`).
- **Usuarios**: campo `ficha`. `USUARIO`: `username` (clave), `nombre`, `email`, `rol_codigo`, `activo`, **solo editar**; el POST con `USUARIO` responde 405 (el alta de cuentas sigue en Administración › Usuarios). `TECNICO` (absorbe Personal): `personal_codigo`, `rol_personal` (catálogo ROL_PERSONAL), `especialidad`, `activo`; se puede agregar y editar. `sinAlta` ya no se envía.
- **Roles**: sin cambio de campos.

## Pendiente fuera de este grupo
Faltan los procedimientos `sp_vx_rol_guardar_v2`, `sp_vx_usuario_guardar_v2` y `sp_vx_producto_guardar_v2` (no existen gemelos `_v2`): los formularios de `Roles`, `Usuarios` (ficha USUARIO) y `ProduccionProductos` fallarán hasta que database los cree; nombres y parámetros están en `tablas.formularios.ts`.
