# Encargo 00 · tabla viejo → nuevo (contratos del frontend a API v2)

Ya aplicado en `apps/frontend/src/contracts/*.ts`. Los nombres exportados se conservan salvo los marcados. Los campos van tal cual los
envía el backend (snake_case donde el doc v2 lo dice). `contracts/energia.ts`, `graficas.ts`, `produccion.ts`, `arbol.ts`, `dashboard.ts`,
`roles.ts` y `shared/**`, `adminApi.ts` **no cambian de forma** (solo comentarios o nada).

## Tipos con cambio (contracts)
| Archivo · tipo | Viejo | Nuevo |
|---|---|---|
| bandeja · `CasoBandeja` | `toma: number\|null` | `posicion_en_caja: number\|null` + `inversor_num: number\|null` |
| bandeja · `CasoBandeja.id` | `CE:<uuid>`, `AV:<aviso_id>` | prefijo + **entero**: `CE:<cambio_num>`, `AV:<cambio_num>`, `EV:<evento_id>`, `PA:<paro_id>` (uuid = 400) |
| fichaEquipo · `FichaEquipo.cero` | `equipoId: string`, `num` | `equipoNum: number` (sin `equipoId` ni `num`) |
| fichaEquipo · `FichaMotor.motorId` | `string` | `number` |
| fichaEquipo · `FichaMotor.toma` | `{cajaCodigo,toma,inversor,desde}` | + `inversorNum: number\|null` |
| fichaEquipo · `lugar.vigente.linea` | `number\|string\|null` | `sistema: string\|null` (código del sistema) |
| fichaEquipo · `tomaHistorial[]` | `{cajaCodigo,toma,desde,hasta}` | + `inversorNum: number\|null` |
| mantenimiento · `OrdenMant.id` | `id: string` | `intervencion_num: number`; `tipo` = clase (PREVENTIVO/CORRECTIVO/INSPECCION) |
| mantenimiento · `RespuestaMantenimiento.mesCerrado` | ResumenMensualEquipo | fila COMPILACION en ArchivosDetalle (solo comentario) |
| momento · `Momento.linea` | `id: string` | `sistema_id: number` |
| momento · `CeroMomento` | `ceroId: string`, `cajaId: string\|null` | `equipo_num: number`, `caja_num: number\|null` |
| momento · `CajaMomento` | `cajaId: string` | `caja_num: number` |
| red · `Interrupcion.nodosAfectados` | `nodosAfectados` | `cajasAfectadas` |
| red · `Interrupcion.clase` | CORTE_ENERGIA / FALTA_RED / BAJON_TENSION | SIN_DATOS, FALLA_NODO, ENERGIA_PLANTA, ENERGIA_CAJA, RED_TOTAL, RED_LOCAL |
| red · `NodoRed` | `tipo` CAJA/RECEPTOR_BANCO, `nombre` Nodos.nombre | `tipo` siempre `'CAJA'`; `nombre` = `NODO <caja>`; `nodoNum` = `caja_num` (campos iguales) |
| red · `RespuestaRedC3.receptores` | puede traer filas | siempre `[]`; `resumen.nodos` cuenta solo cajas |
| series · **tipo `Tomas`** (renombrado) | `Tomas = {numero, inversor_serie, funcion, nodo_num}[]` | `Inversores = InversorSerie[]`; `InversorSerie = {inversor_num, posicion_en_caja, inversor_serie, funcion, caja_num}` |
| series · `SeriesRespuesta` | `toma`, `tomas` | `inversor_num`, `inversores` |
| series · `ResumenRespuesta.info` | `tomas` | `inversores` (+ `caja_num: number\|null`) |
| series · `ResumenRespuesta.ubicacion` | `lugar_codigo`, `lugar_nombre` | `ubicacion_codigo`, `ubicacion_nombre` (`linea`, `caja_codigo`, `caja_posicion` iguales) |
| tablas · `FilaEditable.id` | number\|string (GUID Areas) | number en todas salvo Roles y Usuarios (string GUID); tipo igual |
| tablas · `FormularioTabla.sinAlta` | lo enviaba el backend | ya no se envía; queda opcional `@deprecated` (la ficha USUARIO responde 405 al POST) |
| tablas · `ParametroFila.ambitoId` | texto | texto con el número del ámbito (planta_num, sistema_id, equipo_num, inversor_num, modelo_inversor_id, variable_num, caja_num) |

## Parámetros de consulta
| Ruta | Viejo | Nuevo |
|---|---|---|
| `/api/series` | `toma=<n>` | `inversor_num=<entero>` |
| `/api/periodo/momento` | `linea` uuid/número | `linea` = código o número (no uuid) |
| `/api/equipos/:cero/ficha` | código o GUID | código o `equipo_num` |
| `/api/admin/cambios-estado/:id/clasificar` | `:id` guid | `:id` = `cambio_num` entero |

## Admin (tipos viven en los servicios de consola/c3.admin, no en contracts; los usan 04/05)
- Cajas: `ubicacion` desaparece (PATCH `{observaciones, motivo}`); `caja_num` nuevo; en `/cajas/:codigo` `creada_en/activada_en/actualizada_en` llegan null; tomas con `inversor_num`.
- Nodos: una fila por caja, `nombre` = `NODO <caja>`, nuevos `caja_num`, `nodo_num`, `ultimo_contacto`; historial `{mac, caja, desde, hasta, motivo, usuario}`.
- `POST /admin/nodos`: cuerpo `{mac, fecha_instalacion, intervalo_envio_min, motivo}` (sin `nombre` ni `dispositivo_codigo`), siempre 200, MAC desconocida 404. `POST /nodos/:mac/retirar`: 400 siempre → quitar botón. Desactivar caja ya no da 409 CAJA_CON_NODO.
- `POST /cajas/:codigo/nodo` = reemplazar ESP32; 409 `REEMPLAZO_REQUIERE_CONFIRMACION` y `TRASLADO_REQUIERE_CONFIRMACION` (en `CODIGOS_CONFIRMACION` ya están).
- Tomas AGREGAR: `numero` obligatorio; QUITAR con CERO → 409 `TOMA_CON_CERO` (antes `TOMA_CON_INVERSOR`); respuesta con `inversor_num`.
- Inversores (crear): obligatorios `caja_codigo`, `posicion_en_caja` (1–8), `direccion_modbus`; opcionales `marca, corriente_nominal_ca, corriente_motor_programada_ca, potencia_kw, firmware`.
- Sondas: `sonda_id` numérico (+ `funcion`), `funcion_codigo` opcional al asignar, historial con `funcion`; motivo ≤ 300.
- Espacio: grupo `MEDICIONES` desaparece; `RESUMENES` suma ResumenDiarioEquipo, ResumenDiarioCaja, ArchivosDetalle, GraficasGuardadas.
- Cambios de estado: `cambio_id`→`cambio_num`, `toma`→`inversor_num` (+`inversor2_num, desde, hasta, ventanas, resuelto_en, modo_detectado`); `interrupciones` nuevo: `interrupcion_id`→`evento_red_id`, `linea`→`sistema`, `nodo_num`→`caja_num`, `nodos_afectados`→`cajas_afectadas`, `tomas_en_marcha`→`inversores_en_marcha`, + `alcance, clase, causa_id, origen`; respuesta del clasificar `cambio_num`.
- Equipos `GET /api/equipos`: `linea` sale; entra `sistema` (código) + `equipo_num, perfil, rol, lugar, tiene_postdata, inversor_num, sistema_id`.
- Minado (claves de tabla): InterrupcionesEnergiaRed y EventosTension→`EventosRed`; ProduccionTramos→`CorridasLote`; CalendarioLineas→`CalendarioSistemas`; IntervencionesMantenimiento→`Intervenciones`; EventosInversor→`Eventos`; ProduccionLoteFechas→`HistorialPlanes`; PaquetesAdquisicion→`Paquetes`; AvisosLecturasSinIdentificar absorbida en `CambiosEstado`; ProduccionLoteMes retirada.

## Admin › Tablas (nombres de tabla, ver CAMBIOS_API_V2_admin_tablas.md para campos)
Areas→Secciones · Lineas→Sistemas · TramosLinea→Tramos · CajasInversores→Cajas (absorbe Nodos/Dispositivos/AsignacionNodoCaja) · Tomas→(Inversores) ·
Lugares→Ubicaciones · UbicacionesActivo+TomaInversorHistorial→MovimientosEquipo (`accion` MOVER|ASIGNAR_TOMA) · CodigosFallaInversor→CodigosFalla ·
UmbralesInversor→Umbrales · CatalogosValores→Catalogos · TiposEquipo+PerfilesEquipo→TiposEquipo · TiposComponente→Repuestos ·
EquipoMotorHistorial/AsignacionSondaCero/EquipoComponenteHistorial/EquipoRolHistorial/AsignacionBalizaEquipo→AsignacionesEquipo (`objeto`) ·
TarifasEnergia→CostosUnitarios · CapacidadLineaFormato→CapacidadFormato · CalendarioLineas→CalendarioSistemas · Personal→Usuarios (`ficha` TECNICO) ·
ParametrosHistorial→Parametros · MedidoresEnergia, ConfiguracionSistema/Variables/Calculo: retirados. Ids numéricos salvo Roles y Usuarios.
`FuncionesMotor` id = `tipo_equipo_num*1000 + funcion_motor_id`. Campos clave: `linea_id`→`sistema_id`, `linea_codigo`→`sistema_codigo`, `lugar_id`→`ubicacion_id`,
`planta_id`→`planta_num`, `inversor_id`→`inversor_num`, `medidor_id`→`medidor_codigo`, `tomas_esperadas`→`inversores_esperados`, `num_serie`→`serie`.

## Errores de tsc/vitest que quedan para 01–05 (consumidores; no los toca 00)
- 01 Dashboard: `DashDona`, `DashResumen` (`lugar_nombre`→`ubicacion_nombre`), `DashTendencia` (`toma/tomas`→`inversor_num/inversores`), `dash.test.tsx`.
- Bandeja: `bandeja.test.tsx` (`toma`). Mantenimiento: `mantSvg.ts:147` (`o.id`→`o.intervencion_num`), `mant.test.tsx`. Red: `red.test.tsx:82` (`nodosAfectados`).
- Compartidas: `pestanas.test.tsx` (ceroId/cajaId/linea.id/equipoId/motorId/lugar.linea/inversorNum) — no se tocan, anotar.
