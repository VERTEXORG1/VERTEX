# Inventario de dependencias · esquema actual (124 tablas) → esquema de 66

Cuenta B, 12/12/2026. Solo lectura: catálogo de `VERTEX_PRUEBA` (`SELECT` a sys.*), `database/procedures`, `apps/backend/src`
y pantallas del administrador. Hecho por dos agentes Sonnet (09 base, 08 backend) y revisado por el coordinador Opus (comprobé
al azar el SQL dinámico de minado/retención, `QUOTENAME` de admin-tablas y el conteo de `sql.UniqueIdentifier`, que son 38).

## Resumen
- **Base:** 235 objetos (153 procedimientos, 19 vistas, 39 triggers, 24 funciones). Esfuerzo: bajo 24, medio 56, alto 155
  (en procedimientos: 101 de 153 son de esfuerzo alto). Vista puente: basta en 21, en parte en 33 y no basta en 162
  (estos incluyen los 39 triggers, que se recrean sobre la tabla nueva).
- **Por dominio (total/alto):** Planta 46/25 · Equipos 45/35 · Eventos 34/28 · Producción 34/18 · Energía y Retención 24/18 ·
  Seguridad y Configuración 22/10 · Mantenimiento 14/6 · Lecturas 12/11 · Minado 4/4.
- **Backend:** unas 70 rutas en 14 enrutadores, que tocan unas 75 tablas y unos 115 `sp_vx_*`. Vista puente: basta en unas 12,
  en parte en unas 15 y no basta en unas 40. 13 pantallas del administrador, 3 de esfuerzo alto: Tablas, consola de planta y
  distribución, y producción.
- **Llave guid→número:** afecta a unas 12 entidades, a las claves foráneas de unas 70 tablas, a 38 `sql.UniqueIdentifier`,
  9 regex de uuid y `ID_GUID` del backend. Ayuda que las tablas viejas ya tengan `equipo_num`, `inversor_num` y `caja_num`.
- **SQL dinámico que el catálogo no ve** (sección A.3):
  - `sp_vx_minado_accion` tiene una lista blanca de 19 tablas; el catálogo solo ve 8.
  - `sp_vx_restauracion_comparar` usa 5 tablas de lecturas.
  - `fn_vx_minado_filas` y `sp_vx_minado_revisar` comparan nombres de tabla escritos como texto. Fallarían en silencio,
    devolviendo 0 errores.
  - `sp_vx_retencion_umbral_guardar` usa `OBJECT_ID('ParametrosHistorial')` y omitiría la auditoría sin avisar.
  - En el backend, `admin-tablas.repository.ts:63` (con `QUOTENAME`) y su lista blanca de unas 60 tablas.
- **Funciones del administrador afectadas:**
  - Parámetros: 3 tablas pasan a `Parametros`.
  - Permisos: 3 tablas pasan a `Permisos`, y `Personal` pasa a `Usuarios`.
  - Corrección de datos: minado e historiales (8 tablas pasan a 2).
  - admin-tablas, el editor genérico, tiene unos 55 procedimientos de guardado y es el bloque más grande.

## Decisiones pendientes del usuario
1. **Tablas sin destino claro:**
   - AvisosLecturasSinIdentificar
   - AsignacionNodoCaja: se pierde el historial ESP32↔caja.
   - AutorizacionesOperacion
   - EstadoTramos: la usan `estados_recalcular`, `resumen_estados_cache` y `graficas_series`.
   - ProduccionTramoCajas
   - ProduccionLoteConsecutivo (es un SEQUENCE)
   - CompilacionesMensuales
   - GraficasMensuales
   - ResumenMensualToma
   - UsuarioAreas
   - Destinos que el agente supuso: ProduccionTramos→CorridasLote y EstadoCiclos→CiclosMotor.
2. ¿Usuarios y Roles conservan guid? `actor_id` y `usuario_id` van en unas 30 escrituras del backend.
3. Retención: `archivo-formato.ts` guarda nombres de tabla dentro de archivos sellados con huella. ¿Se conserva un mapa de
   nombres viejos para restaurarlos?
4. `Auditoria.entidad` guarda nombres viejos como texto ('Lineas', 'Tomas'…). ¿Se renombran o se conserva el historial?
5. Alcance (completo o sin cambio de llaves guid): sigue pendiente según `COORDINACION.md`. Con las llaves guid sin
   cambiar, la mayoría de los objetos «alto» de Planta y Equipos bajan a «medio».

## Limitaciones
- El esfuerzo se mide por la peor tabla que use cada objeto.
- Las escrituras se detectaron por texto, así que un UPDATE con alias puede escaparse.
- No se revisó a fondo el SQL dinámico de las migraciones de vistas y triggers.

---

# Parte A · Base de datos (procedimientos, vistas, triggers, funciones)

Fuente: catálogo de `VERTEX_PRUEBA` (sys.sql_expression_dependencies), ESQUEMA_67_TABLAS.md, ANALISIS_ESQUEMA_TABLAS.md y lectura de `database/procedures/*.sql`. Solo lectura. 235 objetos: 153 procedimientos, 19 vistas, 39 triggers, 24 funciones. Destinos marcados «inferido» o «sin destino claro» necesitan decisión del usuario.

Criterios: esfuerzo bajo = solo renombre; medio = cambia joins o llaves (guid→num); alto = tabla absorbida, fusionada, consulta o eliminada (cambia lógica). La columna «llave» de la sección 1 marca si cambia el tipo/valor de la llave o de una FK. Dato útil: las tablas viejas ya traen columnas `equipo_num`, `inversor_num`, `toma_num`, `nodo_num`, `caja_num`, `linea_num`; sirven de puente para la migración de llaves (pero `toma_num` y `nodo_num` desaparecen).

Limitación: el esfuerzo se calcula por la peor tabla del objeto; las escrituras se detectaron por texto (INSERT/UPDATE/DELETE/MERGE sobre nombre de tabla), por lo que un UPDATE con alias puede no aparecer.

### 1. Mapeo tabla vieja → nueva (124)

| Vieja | Nueva | Tipo de cambio | Llave cambia |
|---|---|---|---|
| **Lecturas** | | | |
| LecturasInversor5min | LecturasInversor5min (+sonda_id) | igual | sí (toma_num→inversor_num) |
| LecturasNodo5min | LecturasNodo5min | igual | sí (nodo_num→caja_num) |
| LecturasMedidorEnergia | LecturasMedidorEnergia (absorbe MedidoresEnergia) | igual | sí (medidor_id→medidor_codigo) |
| LecturasPiezasNodo | LecturasNodo5min.piezas_contador | absorbida | sí (caja_id guid) |
| LecturasInversorExtra | — | eliminada | no |
| Mediciones | — | eliminada | sí |
| MedicionesModificacion | — | eliminada | sí |
| RegistrosOriginales | Paquetes (contenido_comprimido) | absorbida | sí |
| PaquetesAdquisicion | Paquetes | renombrada | sí (dispositivo→caja_num) |
| ConflictosAdquisicion | — | eliminada | no |
| AvisosLecturasSinIdentificar | ¿Eventos/EventosRed? | sin destino claro | sí |
| Sensores | — (Cajas.sensor_piezas) | eliminada | no |
| **Planta** | | | |
| Plantas | Plantas | igual | sí (planta_id→planta_num) |
| Areas | Secciones | renombrada | sí |
| Lineas | Sistemas | renombrada | sí (linea_id→sistema_id) |
| TramosLinea | Tramos | renombrada | sí (FK linea→sistema) |
| Lugares | Ubicaciones | renombrada | sí (FK) |
| CajasInversores | Cajas | renombrada | sí (caja_id→caja_num) |
| Nodos | Cajas (mac, clave, firmware) | absorbida | sí (nodo_id→caja_num) |
| Dispositivos | Cajas (credencial) | absorbida | sí |
| AsignacionNodoCaja | — (nodo=caja; solo Cajas.instalada_en) | sin destino claro | sí |
| Tomas | Inversores (posicion_en_caja) | absorbida | sí (toma_id→inversor_num) |
| TomaPresencia | Inversores.tiene_toma | absorbida | sí |
| Inversores | Inversores | igual | sí (inversor_id→inversor_num) |
| ModelosInversor | ModelosInversor | igual | no |
| MapaRegistrosInversor | MapaRegistrosInversor | igual | sí (FK variable) |
| PuntosAcceso | PuntosAcceso | igual | sí (FK planta) |
| Balizas | Balizas | igual | no |
| MedidoresEnergia | LecturasMedidorEnergia | absorbida | sí |
| **Equipos** | | | |
| Equipos | Equipos | igual | sí (equipo_id→equipo_num) |
| Motores | Motores | igual | sí (guid→motor_id; por definir) |
| Sondas | Sondas | igual | sí (guid→sonda_id/huella_64; por definir) |
| TiposEquipo | TiposEquipo (absorbe PerfilesEquipo) | igual | sí (guid→codigo) |
| PerfilesEquipo | TiposEquipo | absorbida | sí |
| PerfilesEquipoFuncion | FuncionesMotor | absorbida | sí |
| FuncionesMotor | FuncionesMotor | igual | no |
| Componentes | Componentes | igual | no |
| TiposComponente | Repuestos | absorbida | no |
| Variables | Variables | igual | sí (variable_id→variable_num) |
| ConfiguracionVariables | Variables.ajustes (inferido) | absorbida | sí |
| PerfilesRegistros_V012 | — | eliminada | no |
| PerfilRegistroVariables_V012 | — | eliminada | no |
| AsignacionSondaCero | AsignacionesEquipo | absorbida | sí |
| AsignacionBalizaEquipo | AsignacionesEquipo | absorbida | sí |
| EquipoMotorHistorial | AsignacionesEquipo | absorbida | sí |
| EquipoComponenteHistorial | AsignacionesEquipo | absorbida | sí |
| EquipoRolHistorial | MovimientosEquipo (rol) | absorbida | sí |
| TomaInversorHistorial | MovimientosEquipo (destino inversor) | absorbida | sí |
| UbicacionesActivo | MovimientosEquipo (destino ubicación) | absorbida | sí |
| **Eventos** | | | |
| SesionesMarcha | SesionesMarcha | igual | sí (FK sonda/motor, toma_num) |
| EventosInversor | Eventos | absorbida | sí (toma_num) |
| EventosPostura | Eventos | absorbida | sí (equipo_id) |
| EventosTension | EventosRed | absorbida | sí |
| InterrupcionesEnergiaRed | EventosRed | absorbida | sí (nodo_num→caja) |
| CortesEnergia_V013 | — | eliminada | no |
| Paros | Paros | igual | sí (FK equipo/linea/caja) |
| CausasParo | CausasParo | igual | no |
| AutorizacionesOperacion | — | sin destino claro | sí |
| CambiosEstado | CambiosEstado | igual | sí (FK equipo/toma) |
| EstadoRegistros | BloquesEstado | renombrada | sí (equipo_id) |
| EstadoCalculo | Equipos.calculo (ultimo,pendiente_desde,version) | absorbida | sí |
| EstadoCiclos | CiclosMotor (inferido) | absorbida | sí |
| ContadoresCicloMotor | CiclosMotor | renombrada | sí |
| EstadoTramos | — | sin destino claro | sí |
| ResultadosIndividuales | — | eliminada | sí |
| EjecucionesCalculo | — | eliminada | no |
| IntervalosFuncionamiento | — | eliminada | sí |
| **Producción** | | | |
| ProduccionLotes | ProduccionLotes | igual | sí (FK linea) |
| ProduccionTramos | CorridasLote (inferido) | renombrada | no |
| ProduccionTramoM2 | CorridasLote (m²) | absorbida | no |
| ProduccionTramoCajas | — | sin destino claro | sí |
| ProduccionLoteCierre | ProduccionLoteCierre | igual | no |
| ProduccionLoteEquipo | ProduccionLoteEquipo | igual | sí (equipo_id, linea_id) |
| ProduccionLoteMes | — (consulta) | consulta | no |
| ProduccionLoteFechas | HistorialPlanes | absorbida | no |
| ProgramaMensualHistorial | HistorialPlanes | absorbida | no |
| ProgramasMensuales | ProgramasMensuales | igual | sí (FK planta) |
| ProduccionProductos | ProduccionProductos | igual | no |
| ProduccionFormatos | ProduccionFormatos | igual | no |
| PreciosProducto | PreciosProducto | igual | sí (FK planta) |
| CalendarioLineas | CalendarioSistemas | renombrada | sí (FK linea) |
| CapacidadLineaFormato | CapacidadFormato | renombrada | sí (FK linea) |
| ProduccionLoteConsecutivo | — (SEQUENCE; no figura en las 66) | sin destino claro | no |
| **Mantenimiento** | | | |
| IntervencionesMantenimiento | Intervenciones | renombrada | sí (FK equipo/motor) |
| EjecucionesMantenimiento | Intervenciones | absorbida | no |
| IntervencionPersonal | IntervencionPersonal | igual | sí (FK intervención) |
| IntervencionRepuestos | IntervencionRepuestos | igual | sí (FK intervención) |
| PlanesMantenimiento | PlanesMantenimiento | igual | sí (FK equipo/perfil) |
| CargasOrdenesMant | CargasOrdenesMant | igual | sí (FK planta) |
| Repuestos | Repuestos | igual | sí (FK perfil) |
| PreciosRepuesto | PreciosRepuesto | igual | sí (FK planta) |
| Personal | Usuarios | absorbida | sí (personal_id int→usuario) |
| **Energía y Retención** | | | |
| CostosUnitarios | CostosUnitarios (absorbe TarifasEnergia) | igual | sí (FK planta) |
| TarifasEnergia | CostosUnitarios | absorbida | sí |
| ArchivosMensuales | ArchivosDetalle | renombrada | sí (FK planta/linea) |
| CopiasArchivoMensual | ArchivosDetalle (4 copias como columnas) | absorbida | no |
| CompilacionesMensuales | — (¿TareasProgramadas/ArchivosDetalle?) | sin destino claro | no |
| GraficasMensuales | — | sin destino claro | sí |
| GraficasGuardadas | GraficasGuardadas | igual | no |
| ResumenMensualEquipo | ResumenDiarioEquipo (mes→día) | absorbida | sí |
| ResumenMensualNodo | ResumenDiarioCaja (mes→día) | absorbida | sí |
| ResumenMensualToma | ResumenDiarioEquipo (¿?) | sin destino claro | sí |
| ResumenMensualLinea | — (consulta) | consulta | sí |
| ResumenMedicionHora | — | eliminada | sí |
| **Seguridad y Configuración** | | | |
| Usuarios | Usuarios (absorbe Personal) | igual | por definir |
| Roles | Roles | igual | por definir |
| UsuarioRoles | UsuarioRoles | igual | por definir |
| UsuarioAreas | — (¿Permisos.sección?) | sin destino claro | sí (area_id) |
| Permisos | Permisos | igual | por definir |
| RolPermisos | Permisos (rol) | absorbida | por definir |
| PermisosPestana | Permisos (usuario, pestaña) | absorbida | por definir |
| Auditoria | Auditoria | igual | por definir |
| AuditoriaAcciones | Catalogos | absorbida | no (acción varchar) |
| ConfiguracionSistema | Parametros | absorbida | sí (config_id guid) |
| ConfiguracionCalculo | Parametros | absorbida | sí |
| ParametrosHistorial | Parametros | absorbida | no |
| CatalogosValores | Catalogos | renombrada | no |
| UmbralesInversor | Umbrales | renombrada | sí (inversor/variable) |
| CodigosFallaInversor | CodigosFalla | renombrada | no |
| schema_migrations | schema_migrations | igual | no |
| **Minado** | | | |
| MinadoCorrida | MinadoCorrida | igual | no |
| MinadoFila | MinadoFila | igual | no |
| MinadoError | MinadoError | igual | no |
| MinadoChequeo | MinadoChequeo | igual | no |

Resumen: igual 45, renombrada 16, absorbida 39, pasa a consulta 2, eliminada 12, sin destino claro 10. Nuevas sin origen: TareasProgramadas, Secciones parcial, ResumenDiario* (reciben de ResumenMensual*).

**Sin destino claro (requieren decisión):** AvisosLecturasSinIdentificar, AsignacionNodoCaja, AutorizacionesOperacion, EstadoTramos, ProduccionTramoCajas, ProduccionLoteConsecutivo, CompilacionesMensuales, GraficasMensuales, ResumenMensualToma, UsuarioAreas. Las dos de mayor impacto: AsignacionNodoCaja (se pierde el historial ESP32↔caja al fusionar nodo=caja) y EstadoTramos (la usan sp_vx_estados_recalcular, resumen_estados_cache, graficas_series). AvisosLecturasSinIdentificar alimenta vw_Bandeja, vw_AlarmaLecturasSinIdentificar y 5 procs.

### 2. Objetos por dominio

Vista puente: sí = un view con el nombre viejo sirve sin tocar el objeto; parcial = sirve solo si el view reconstruye las columnas viejas (guid en `legacy_guid` transitorio) y el objeto solo lee; no = escribe en la tabla, depende de tabla eliminada, o es trigger (no se puede poner trigger a una vista salvo INSTEAD OF). Importante: el backend pasa guids a los procedimientos; una vista puente no cambia la firma, así que mientras la API no migre a nums se necesita columna legacy.

#### Lecturas (12 objetos: bajo 0, medio 1, alto 11)

| Objeto | Tipo | Tablas que usa | Cambio | Esfuerzo | Vista puente | Nota |
|---|---|---|---|---|---|---|
| fn_vx_conexion_en | función | AsignacionNodoCaja, CajasInversores, Equipos, Inversores, Lineas, Motores (+6 más, 12 en total) | AsignacionNodoCaja→— [sin destino claro]; CajasInversores→Cajas [renombrada]; Equipos [llave]; Inversores [llave]; Lineas→Sistemas [renombrada] (+6) | alto | no |  |
| fn_vx_detalle_filas_mes | función | EstadoRegistros, LecturasInversor5min, LecturasInversorExtra, LecturasNodo5min, Mediciones | EstadoRegistros→BloquesEstado [renombrada]; LecturasInversorExtra→— [eliminada]; Mediciones→— [eliminada] | alto | no |  |
| sp_vx_captura_lote_recibir | proc | AsignacionNodoCaja, AsignacionSondaCero, AvisosLecturasSinIdentificar, CodigosFallaInversor, Dispositivos, EquipoMotorHistorial (+15 más, 21 en total) · vistas: vw_AlarmaLecturasSinIdentificar | AsignacionNodoCaja→— [sin destino claro]; AsignacionSondaCero→AsignacionesEquipo [absorbida]; AvisosLecturasSinIdentificar→¿Eventos/EventosRed? [sin destino claro]; CodigosFallaInversor→CodigosFalla [renombrada]; Dispositivos→Cajas [absorbida] (+14) | alto | no | Camino de ingreso; escribe en ~10 tablas (Mediciones, Sensores, RegistrosOriginales eliminadas; Tomas/Nodos/Dispositivos absorbidas). Reescritura completa, riesgo máximo. |
| sp_vx_graficas_series | proc | AsignacionNodoCaja, CajasInversores, CambiosEstado, CapacidadLineaFormato, CatalogosValores, Equipos (+16 más, 22 en total) · vistas: vw_CicloEquipo, vw_CostoOportunidad | AsignacionNodoCaja→— [sin destino claro]; CajasInversores→Cajas [renombrada]; CambiosEstado [llave]; CapacidadLineaFormato→CapacidadFormato [renombrada]; CatalogosValores→Catalogos [renombrada] (+14) | alto | no |  |
| sp_vx_modificar_medicion_demo | proc | Auditoria, Mediciones, MedicionesModificacion, Permisos, RolPermisos, UsuarioRoles | Mediciones→— [eliminada]; MedicionesModificacion→— [eliminada]; RolPermisos→Permisos [absorbida] | alto | no | Opera sobre Mediciones/MedicionesModificacion eliminadas: se retira o se reescribe sobre LecturasInversor5min. |
| sp_vx_opcion_captura_cambiar | proc | Auditoria, ConfiguracionSistema | ConfiguracionSistema→Parametros [absorbida] | alto | no | escribe: Auditoria, ConfiguracionSistema |
| sp_vx_opcion_captura_leer | proc | ConfiguracionSistema, ParametrosHistorial | ConfiguracionSistema→Parametros [absorbida]; ParametrosHistorial→Parametros [absorbida] | alto | parcial |  |
| sp_vx_resumen_estados_sin_lecturas | proc | IntervencionesMantenimiento | IntervencionesMantenimiento→Intervenciones [renombrada] | medio | parcial |  |
| vw_AlarmaLecturasSinIdentificar | vista | AsignacionNodoCaja, AvisosLecturasSinIdentificar, CajasInversores, Inversores, TomaInversorHistorial, Tomas | AsignacionNodoCaja→— [sin destino claro]; AvisosLecturasSinIdentificar→¿Eventos/EventosRed? [sin destino claro]; CajasInversores→Cajas [renombrada]; Inversores [llave]; TomaInversorHistorial→MovimientosEquipo [absorbida] (+1) | alto | n/a |  |
| vw_LecturasInversor | vista | Equipos, Inversores, LecturasInversor5min, Tomas | Equipos [llave]; Inversores [llave]; Tomas→Inversores [absorbida] | alto | n/a |  |
| vw_MedicionesUnificadas | vista | Equipos, LecturasInversor5min, Mediciones, Variables | Equipos [llave]; Mediciones→— [eliminada]; Variables [llave] | alto | n/a |  |
| vw_SerieCorriente | vista | Mediciones, MedicionesModificacion, Motores, Variables · vistas: EquiposCero | Mediciones→— [eliminada]; MedicionesModificacion→— [eliminada]; Motores [llave]; Variables [llave] | alto | n/a |  |
#### Planta (46 objetos: bajo 2, medio 19, alto 25)

| Objeto | Tipo | Tablas que usa | Cambio | Esfuerzo | Vista puente | Nota |
|---|---|---|---|---|---|---|
| TR_AsigNC_no_borrar | trigger | AsignacionNodoCaja | AsignacionNodoCaja→— [sin destino claro] | alto | no |  |
| TR_Cajas_no_borrar | trigger | CajasInversores | CajasInversores→Cajas [renombrada] | medio | no |  |
| TR_EquiposCero_insertar | trigger | Areas, Equipos, PerfilesEquipo, TiposEquipo | Areas→Secciones [renombrada]; Equipos [llave]; PerfilesEquipo→TiposEquipo [absorbida]; TiposEquipo [llave] | alto | no |  |
| TR_Inversores_no_borrar | trigger | Inversores | Inversores [llave] | medio | no |  |
| TR_MapaReg_no_borrar | trigger | MapaRegistrosInversor | MapaRegistrosInversor [llave] | medio | no |  |
| TR_Nodos_no_borrar | trigger | Nodos | Nodos→Cajas [absorbida] | alto | no |  |
| ZonasPlanta | vista | Lugares | Lugares→Ubicaciones [renombrada] | medio | n/a |  |
| fn_vx_corte_lineas | función | AsignacionNodoCaja, CajasInversores, Lineas, Nodos, Tomas (+2 más, 7 en total) | AsignacionNodoCaja→— [sin destino claro]; CajasInversores→Cajas [renombrada]; Lineas→Sistemas [renombrada]; Nodos→Cajas [absorbida]; Tomas→Inversores [absorbida] | alto | no |  |
| fn_vx_energia_linea | función | CajasInversores, Equipos, LecturasInversor5min, TiposEquipo, Tomas | CajasInversores→Cajas [renombrada]; Equipos [llave]; TiposEquipo [llave]; Tomas→Inversores [absorbida] | alto | parcial |  |
| fn_vx_linea_id | función | Lineas | Lineas→Sistemas [renombrada] | medio | parcial |  |
| fn_vx_planta_id | función | Plantas | Plantas [llave] | medio | parcial |  |
| fn_vx_produccion_tramo_cajas | función | ProduccionTramoCajas, ProduccionTramos | ProduccionTramoCajas→— [sin destino claro]; ProduccionTramos→CorridasLote [renombrada] | alto | no |  |
| fn_vx_ubicacion_cero_en | función | AsignacionBalizaEquipo, CajasInversores, Equipos, Lugares, TiposEquipo, Tomas (+2 más, 8 en total) | AsignacionBalizaEquipo→AsignacionesEquipo [absorbida]; CajasInversores→Cajas [renombrada]; Equipos [llave]; Lugares→Ubicaciones [renombrada]; TiposEquipo [llave] (+2) | alto | parcial |  |
| sp_vx_arbol_obtener | proc | AsignacionNodoCaja, CajasInversores, Equipos, Inversores, Lineas, Motores (+7 más, 13 en total) | AsignacionNodoCaja→— [sin destino claro]; CajasInversores→Cajas [renombrada]; Equipos [llave]; Inversores [llave]; Lineas→Sistemas [renombrada] (+6) | alto | no | Alimenta el árbol del frontend; une 13 tablas, 5 de ellas absorbidas/renombradas. |
| sp_vx_area_guardar | proc | Areas, Plantas | Areas→Secciones [renombrada]; Plantas [llave] | medio | no | escribe: Areas |
| sp_vx_caja_activar | proc | CajasInversores | CajasInversores→Cajas [renombrada] | medio | no | escribe: CajasInversores |
| sp_vx_caja_desactivar | proc | AsignacionNodoCaja, CajasInversores, Nodos | AsignacionNodoCaja→— [sin destino claro]; CajasInversores→Cajas [renombrada]; Nodos→Cajas [absorbida] | alto | no | escribe: CajasInversores |
| sp_vx_caja_detalle_obtener | proc | AsignacionNodoCaja, AsignacionSondaCero, CajasInversores, Dispositivos, EquipoRolHistorial, Equipos (+13 más, 19 en total) · vistas: PerfilesRegistros | AsignacionNodoCaja→— [sin destino claro]; AsignacionSondaCero→AsignacionesEquipo [absorbida]; CajasInversores→Cajas [renombrada]; Dispositivos→Cajas [absorbida]; EquipoRolHistorial→MovimientosEquipo [absorbida] (+11) | alto | no | Usa PerfilesRegistros (V012) y Tomas/TomaPresencia/Nodos/Dispositivos. |
| sp_vx_caja_editar | proc | CajasInversores | CajasInversores→Cajas [renombrada] | medio | no | escribe: CajasInversores |
| sp_vx_caja_guardar | proc | AsignacionNodoCaja, CajasInversores, Lineas, TomaPresencia, Tomas, TramosLinea | AsignacionNodoCaja→— [sin destino claro]; CajasInversores→Cajas [renombrada]; Lineas→Sistemas [renombrada]; TomaPresencia→Inversores.tiene_toma [absorbida]; Tomas→Inversores [absorbida] (+1) | alto | no | escribe: CajasInversores, TomaPresencia, Tomas |
| sp_vx_calendario_lineas_guardar | proc | CalendarioLineas, Lineas | CalendarioLineas→CalendarioSistemas [renombrada]; Lineas→Sistemas [renombrada] | medio | no | escribe: CalendarioLineas |
| sp_vx_capacidad_linea_formato_guardar | proc | CapacidadLineaFormato, Lineas, ProduccionFormatos | CapacidadLineaFormato→CapacidadFormato [renombrada]; Lineas→Sistemas [renombrada] | medio | no | escribe: CapacidadLineaFormato, ProduccionFormatos |
| sp_vx_dispositivo_credencial | proc | Dispositivos, Equipos, Nodos | Dispositivos→Cajas [absorbida]; Equipos [llave]; Nodos→Cajas [absorbida] | alto | parcial |  |
| sp_vx_distribucion_obtener | proc | AsignacionNodoCaja, AsignacionSondaCero, CajasInversores, CatalogosValores, EquipoRolHistorial, Equipos (+12 más, 18 en total) · vistas: PerfilesRegistros | AsignacionNodoCaja→— [sin destino claro]; AsignacionSondaCero→AsignacionesEquipo [absorbida]; CajasInversores→Cajas [renombrada]; CatalogosValores→Catalogos [renombrada]; EquipoRolHistorial→MovimientosEquipo [absorbida] (+11) | alto | no | Usa vistas PerfilesRegistros (resto V012, eliminada) y Tomas/TomaPresencia. |
| sp_vx_evento_inversor_clasificar | proc | CatalogosValores, EventosInversor | CatalogosValores→Catalogos [renombrada]; EventosInversor→Eventos [absorbida] | alto | no | escribe: EventosInversor |
| sp_vx_inversor_asignar_toma | proc | CajasInversores, EquipoMotorHistorial, Equipos, Inversores, Motores, TomaInversorHistorial (+2 más, 8 en total) | CajasInversores→Cajas [renombrada]; EquipoMotorHistorial→AsignacionesEquipo [absorbida]; Equipos [llave]; Inversores [llave]; Motores [llave] (+3) | alto | no | escribe: CajasInversores, TomaInversorHistorial, TomaPresencia |
| sp_vx_inversor_registrar | proc | Inversores, ModelosInversor, Motores · vistas: PerfilesRegistros | Inversores [llave]; Motores [llave] | medio | no | escribe: Inversores |
| sp_vx_linea_guardar | proc | Areas, CajasInversores, CatalogosValores, Lineas, Plantas | Areas→Secciones [renombrada]; CajasInversores→Cajas [renombrada]; CatalogosValores→Catalogos [renombrada]; Lineas→Sistemas [renombrada]; Plantas [llave] | medio | no | escribe: Lineas |
| sp_vx_lugar_guardar | proc | CajasInversores, CatalogosValores, Lineas, Lugares, Plantas, TramosLinea | CajasInversores→Cajas [renombrada]; CatalogosValores→Catalogos [renombrada]; Lineas→Sistemas [renombrada]; Lugares→Ubicaciones [renombrada]; Plantas [llave] (+1) | medio | no | escribe: Lugares |
| sp_vx_mapa_registros_guardar | proc | MapaRegistrosInversor, ModelosInversor, Variables | MapaRegistrosInversor [llave]; Variables [llave] | medio | no | escribe: MapaRegistrosInversor |
| sp_vx_medidor_guardar | proc | Areas, Lineas, MedidoresEnergia, Plantas | Areas→Secciones [renombrada]; Lineas→Sistemas [renombrada]; MedidoresEnergia→LecturasMedidorEnergia [absorbida]; Plantas [llave] | alto | no | escribe: MedidoresEnergia |
| sp_vx_medidor_lectura_registrar | proc | LecturasMedidorEnergia, MedidoresEnergia | MedidoresEnergia→LecturasMedidorEnergia [absorbida] | alto | no | escribe: LecturasMedidorEnergia |
| sp_vx_nodo_asignar_caja | proc | AsignacionNodoCaja, CajasInversores, Nodos | AsignacionNodoCaja→— [sin destino claro]; CajasInversores→Cajas [renombrada]; Nodos→Cajas [absorbida] | alto | no | escribe: AsignacionNodoCaja, CajasInversores |
| sp_vx_nodo_historial | proc | AsignacionNodoCaja, CajasInversores, Nodos, Usuarios | AsignacionNodoCaja→— [sin destino claro]; CajasInversores→Cajas [renombrada]; Nodos→Cajas [absorbida] | alto | no |  |
| sp_vx_nodo_registrar_editar | proc | AsignacionNodoCaja, Dispositivos, Lugares, Nodos | AsignacionNodoCaja→— [sin destino claro]; Dispositivos→Cajas [absorbida]; Lugares→Ubicaciones [renombrada]; Nodos→Cajas [absorbida] | alto | no | escribe: Dispositivos, Nodos |
| sp_vx_nodo_retirar_caja | proc | AsignacionNodoCaja, CajasInversores, Nodos | AsignacionNodoCaja→— [sin destino claro]; CajasInversores→Cajas [renombrada]; Nodos→Cajas [absorbida] | alto | no | escribe: AsignacionNodoCaja, CajasInversores |
| sp_vx_nodos_listar | proc | AsignacionNodoCaja, CajasInversores, Dispositivos, Lugares, Nodos | AsignacionNodoCaja→— [sin destino claro]; CajasInversores→Cajas [renombrada]; Dispositivos→Cajas [absorbida]; Lugares→Ubicaciones [renombrada]; Nodos→Cajas [absorbida] | alto | no |  |
| sp_vx_planta_guardar | proc | Plantas | Plantas [llave] | medio | no | escribe: Plantas |
| sp_vx_punto_acceso_guardar | proc | CatalogosValores, Plantas, PuntosAcceso | CatalogosValores→Catalogos [renombrada]; Plantas [llave]; PuntosAcceso [llave] | medio | no | escribe: PuntosAcceso |
| sp_vx_toma_configurar | proc | CajasInversores, Inversores, TomaInversorHistorial, TomaPresencia, Tomas | CajasInversores→Cajas [renombrada]; Inversores [llave]; TomaInversorHistorial→MovimientosEquipo [absorbida]; TomaPresencia→Inversores.tiene_toma [absorbida]; Tomas→Inversores [absorbida] | alto | no | escribe: CajasInversores, TomaPresencia, Tomas |
| sp_vx_tramo_guardar | proc | Lineas, Plantas, TramosLinea | Lineas→Sistemas [renombrada]; Plantas [llave]; TramosLinea→Tramos [renombrada] | medio | no | escribe: TramosLinea |
| sp_vx_umbral_inversor_guardar | proc | Inversores, ModelosInversor, UmbralesInversor, Variables | Inversores [llave]; UmbralesInversor→Umbrales [renombrada]; Variables [llave] | medio | no | escribe: UmbralesInversor |
| sp_vx_usuario_area_asignar | proc | Areas, UsuarioAreas, Usuarios | Areas→Secciones [renombrada]; UsuarioAreas→— [sin destino claro] | alto | no | escribe: UsuarioAreas |
| vw_EnergiaProductoLinea | vista | Lineas, ProduccionFormatos, ProduccionLoteCierre, ProduccionLoteMes, ProduccionLotes, ProduccionProductos | Lineas→Sistemas [renombrada]; ProduccionLoteMes→— [consulta]; ProduccionLotes [llave] | alto | n/a |  |

Sin cambio (2): sp_vx_modelo_inversor_guardar, sp_vx_planta_auditar

#### Equipos (45 objetos: bajo 1, medio 9, alto 35)

| Objeto | Tipo | Tablas que usa | Cambio | Esfuerzo | Vista puente | Nota |
|---|---|---|---|---|---|---|
| EquiposCero | vista | Equipos, TiposEquipo | Equipos [llave]; TiposEquipo [llave] | medio | n/a |  |
| PerfilRegistroVariables | vista | MapaRegistrosInversor, ModelosInversor · vistas: PerfilesRegistros | MapaRegistrosInversor [llave] | medio | n/a |  |
| PerfilesRegistros | vista | ModelosInversor, PerfilesRegistros_V012 | PerfilesRegistros_V012→— [eliminada] | alto | n/a |  |
| TR_AsigSC_no_borrar | trigger | AsignacionSondaCero | AsignacionSondaCero→AsignacionesEquipo [absorbida] | alto | no |  |
| TR_EqComp_no_borrar | trigger | EquipoComponenteHistorial | EquipoComponenteHistorial→AsignacionesEquipo [absorbida] | alto | no |  |
| TR_EqRol_no_borrar | trigger | EquipoRolHistorial | EquipoRolHistorial→MovimientosEquipo [absorbida] | alto | no |  |
| TR_LectInv_EstadoPendiente | trigger | Equipos, EstadoCalculo | Equipos [llave]; EstadoCalculo→Equipos.calculo [absorbida] | alto | no |  |
| TR_Sondas_no_borrar | trigger | Sondas | Sondas [llave] | medio | no |  |
| TR_TomaInv_no_borrar | trigger | TomaInversorHistorial | TomaInversorHistorial→MovimientosEquipo [absorbida] | alto | no |  |
| UbicacionesEquipo | vista | UbicacionesActivo | UbicacionesActivo→MovimientosEquipo [absorbida] | alto | n/a |  |
| fn_vx_conexion_en_equipo | función | AsignacionNodoCaja, CajasInversores, Equipos, Inversores, Lineas, Motores (+7 más, 13 en total) | AsignacionNodoCaja→— [sin destino claro]; CajasInversores→Cajas [renombrada]; Equipos [llave]; Inversores [llave]; Lineas→Sistemas [renombrada] (+7) | alto | no |  |
| fn_vx_lecturas_equipo | función | Equipos, Inversores, LecturasInversor5min, Mediciones, Variables | Equipos [llave]; Inversores [llave]; Mediciones→— [eliminada]; Variables [llave] | alto | no |  |
| fn_vx_lecturas_equipo_conexion | función | AsignacionNodoCaja, CajasInversores, Equipos, Inversores, Lineas, Motores (+4 más, 10 en total) | AsignacionNodoCaja→— [sin destino claro]; CajasInversores→Cajas [renombrada]; Equipos [llave]; Inversores [llave]; Lineas→Sistemas [renombrada] (+4) | alto | no |  |
| fn_vx_lote_equipo_5min | función | CajasInversores, Equipos, ProduccionLotes, ProduccionTramos, TiposEquipo, Tomas (+1 más, 7 en total) | CajasInversores→Cajas [renombrada]; Equipos [llave]; ProduccionLotes [llave]; ProduccionTramos→CorridasLote [renombrada]; TiposEquipo [llave] (+1) | alto | parcial |  |
| fn_vx_lote_equipo_mes | función | ProduccionLotes, ProduccionTramos | ProduccionLotes [llave]; ProduccionTramos→CorridasLote [renombrada] | medio | parcial |  |
| fn_vx_lote_equipo_total | función | CatalogosValores, Equipos, Lineas, ProduccionLoteEquipo, TarifasEnergia, TiposEquipo | CatalogosValores→Catalogos [renombrada]; Equipos [llave]; Lineas→Sistemas [renombrada]; ProduccionLoteEquipo [llave]; TarifasEnergia→CostosUnitarios [absorbida] (+1) | alto | parcial |  |
| fn_vx_motor_vigente | función | EquipoMotorHistorial, Motores | EquipoMotorHistorial→AsignacionesEquipo [absorbida]; Motores [llave] | alto | parcial |  |
| sp_vx_baliza_asignar | proc | AsignacionBalizaEquipo, Balizas, Equipos | AsignacionBalizaEquipo→AsignacionesEquipo [absorbida]; Equipos [llave] | alto | no | escribe: AsignacionBalizaEquipo |
| sp_vx_baliza_guardar | proc | AsignacionBalizaEquipo, Balizas, Lugares | AsignacionBalizaEquipo→AsignacionesEquipo [absorbida]; Lugares→Ubicaciones [renombrada] | alto | no | escribe: AsignacionBalizaEquipo, Balizas |
| sp_vx_componente_guardar | proc | Componentes, EquipoComponenteHistorial, Equipos, TiposComponente | EquipoComponenteHistorial→AsignacionesEquipo [absorbida]; Equipos [llave]; TiposComponente→Repuestos [absorbida] | alto | no | escribe: Componentes, EquipoComponenteHistorial |
| sp_vx_contador_ciclo_inicial | proc | ContadoresCicloMotor, EquipoMotorHistorial, Equipos, LecturasInversor5min | ContadoresCicloMotor→CiclosMotor [renombrada]; EquipoMotorHistorial→AsignacionesEquipo [absorbida]; Equipos [llave] | alto | no | escribe: ContadoresCicloMotor |
| sp_vx_equipo_guardar | proc | Areas, Equipos, Lineas, PerfilesEquipo, TiposEquipo, TomaInversorHistorial (+1 más, 7 en total) | Areas→Secciones [renombrada]; Equipos [llave]; Lineas→Sistemas [renombrada]; PerfilesEquipo→TiposEquipo [absorbida]; TiposEquipo [llave] (+2) | alto | no | escribe: Equipos |
| sp_vx_equipo_mover | proc | CajasInversores, Componentes, Equipos, Lugares, Nodos, UbicacionesActivo | CajasInversores→Cajas [renombrada]; Equipos [llave]; Lugares→Ubicaciones [renombrada]; Nodos→Cajas [absorbida]; UbicacionesActivo→MovimientosEquipo [absorbida] | alto | no | escribe: UbicacionesActivo |
| sp_vx_equipo_rol_cambiar | proc | EquipoRolHistorial, Equipos, TiposEquipo | EquipoRolHistorial→MovimientosEquipo [absorbida]; Equipos [llave]; TiposEquipo [llave] | alto | no | escribe: EquipoRolHistorial |
| sp_vx_equipos_listar | proc | CajasInversores, EquipoRolHistorial, Equipos, Mediciones, PerfilesEquipo, TomaInversorHistorial (+1 más, 7 en total) · vistas: EquiposCero, vw_EquipoLugarVigente | CajasInversores→Cajas [renombrada]; EquipoRolHistorial→MovimientosEquipo [absorbida]; Equipos [llave]; Mediciones→— [eliminada]; PerfilesEquipo→TiposEquipo [absorbida] (+2) | alto | no |  |
| sp_vx_funcion_motor_guardar | proc | FuncionesMotor, TiposEquipo | TiposEquipo [llave] | medio | no | escribe: FuncionesMotor |
| sp_vx_get_ciclos_motor | proc | ContadoresCicloMotor, Motores · vistas: EquiposCero | ContadoresCicloMotor→CiclosMotor [renombrada]; Motores [llave] | medio | parcial |  |
| sp_vx_get_horas_motor | proc | Motores, ResultadosIndividuales · vistas: EquiposCero | Motores [llave]; ResultadosIndividuales→— [eliminada] | alto | no |  |
| sp_vx_get_serie_variable | proc | MedicionesModificacion, Variables · vistas: vw_MedicionesUnificadas | MedicionesModificacion→— [eliminada]; Variables [llave] | alto | no |  |
| sp_vx_motor_guardar | proc | EquipoMotorHistorial, Equipos, FuncionesMotor, Motores, TiposEquipo | EquipoMotorHistorial→AsignacionesEquipo [absorbida]; Equipos [llave]; Motores [llave]; TiposEquipo [llave] | alto | no | escribe: EquipoMotorHistorial, Motores |
| sp_vx_perfil_equipo_guardar | proc | FuncionesMotor, PerfilesEquipo, PerfilesEquipoFuncion, TiposEquipo | PerfilesEquipo→TiposEquipo [absorbida]; PerfilesEquipoFuncion→FuncionesMotor [absorbida]; TiposEquipo [llave] | alto | no | escribe: PerfilesEquipo, PerfilesEquipoFuncion |
| sp_vx_sonda_asignar | proc | AsignacionSondaCero, Auditoria, EquipoMotorHistorial, Equipos, FuncionesMotor, Sondas | AsignacionSondaCero→AsignacionesEquipo [absorbida]; EquipoMotorHistorial→AsignacionesEquipo [absorbida]; Equipos [llave]; Sondas [llave] | alto | no | escribe: AsignacionSondaCero, Auditoria |
| sp_vx_sonda_baja | proc | AsignacionSondaCero, Auditoria, Equipos, Sondas | AsignacionSondaCero→AsignacionesEquipo [absorbida]; Equipos [llave]; Sondas [llave] | alto | no | escribe: AsignacionSondaCero, Auditoria, Sondas |
| sp_vx_sonda_desasignar | proc | AsignacionSondaCero, Auditoria, Equipos, Sondas | AsignacionSondaCero→AsignacionesEquipo [absorbida]; Equipos [llave]; Sondas [llave] | alto | no | escribe: AsignacionSondaCero, Auditoria |
| sp_vx_sonda_editar | proc | Sondas | Sondas [llave] | medio | no | escribe: Sondas |
| sp_vx_sonda_historial | proc | AsignacionSondaCero, Equipos, FuncionesMotor, Sondas, Usuarios | AsignacionSondaCero→AsignacionesEquipo [absorbida]; Equipos [llave]; Sondas [llave] | alto | parcial |  |
| sp_vx_sonda_registrar | proc | Auditoria, Sondas | Sondas [llave] | medio | no | escribe: Auditoria, Sondas |
| sp_vx_sondas_listar | proc | AsignacionSondaCero, Equipos, FuncionesMotor, Sondas | AsignacionSondaCero→AsignacionesEquipo [absorbida]; Equipos [llave]; Sondas [llave] | alto | parcial |  |
| sp_vx_tendencia_variable | proc | ConfiguracionVariables, Equipos, Variables · vistas: EquiposCero | ConfiguracionVariables→Variables.ajustes [absorbida]; Equipos [llave]; Variables [llave] | alto | parcial |  |
| sp_vx_tipo_componente_guardar | proc | PerfilesEquipo, TiposComponente, TiposEquipo | PerfilesEquipo→TiposEquipo [absorbida]; TiposComponente→Repuestos [absorbida]; TiposEquipo [llave] | alto | no | escribe: TiposComponente |
| sp_vx_tipo_equipo_guardar | proc | TiposEquipo | TiposEquipo [llave] | medio | no | escribe: TiposEquipo |
| vw_CicloEquipo | vista | Equipos, IntervencionesMantenimiento, ParametrosHistorial, PlanesMantenimiento, SesionesMarcha | Equipos [llave]; IntervencionesMantenimiento→Intervenciones [renombrada]; ParametrosHistorial→Parametros [absorbida]; PlanesMantenimiento [llave]; SesionesMarcha [llave] | alto | n/a |  |
| vw_EquipoLugarVigente | vista | CajasInversores, CatalogosValores, Equipos, Lugares, TiposEquipo, TomaInversorHistorial (+2 más, 8 en total) | CajasInversores→Cajas [renombrada]; CatalogosValores→Catalogos [renombrada]; Equipos [llave]; Lugares→Ubicaciones [renombrada]; TiposEquipo [llave] (+3) | alto | n/a |  |
| vw_EstadoMotores | vista | Areas, ContadoresCicloMotor, EquipoMotorHistorial, Motores, ResultadosIndividuales · vistas: EquiposCero | Areas→Secciones [renombrada]; ContadoresCicloMotor→CiclosMotor [renombrada]; EquipoMotorHistorial→AsignacionesEquipo [absorbida]; Motores [llave]; ResultadosIndividuales→— [eliminada] | alto | n/a |  |

Sin cambio (1): sp_vx_get_indicadores_motor

#### Eventos (34 objetos: bajo 1, medio 5, alto 28)

| Objeto | Tipo | Tablas que usa | Cambio | Esfuerzo | Vista puente | Nota |
|---|---|---|---|---|---|---|
| CortesEnergia | vista | InterrupcionesEnergiaRed | InterrupcionesEnergiaRed→EventosRed [absorbida] | alto | n/a |  |
| TR_CambEst_no_borrar | trigger | CambiosEstado | CambiosEstado [llave] | medio | no |  |
| TR_CortesVista_insert | trigger | InterrupcionesEnergiaRed, Plantas | InterrupcionesEnergiaRed→EventosRed [absorbida]; Plantas [llave] | alto | no |  |
| TR_CortesVista_no_borrar | trigger | InterrupcionesEnergiaRed | InterrupcionesEnergiaRed→EventosRed [absorbida] | alto | no |  |
| TR_Cortes_no_borrar | trigger | CortesEnergia_V013 | CortesEnergia_V013→— [eliminada] | alto | no |  |
| TR_EvInv_no_borrar | trigger | EventosInversor | EventosInversor→Eventos [absorbida] | alto | no |  |
| TR_EvTens_no_borrar | trigger | EventosTension | EventosTension→EventosRed [absorbida] | alto | no |  |
| TR_IntFun_congelada | trigger | IntervalosFuncionamiento | IntervalosFuncionamiento→— [eliminada] | alto | no |  |
| TR_Interr_no_borrar | trigger | InterrupcionesEnergiaRed | InterrupcionesEnergiaRed→EventosRed [absorbida] | alto | no |  |
| TR_Mediciones_EstadoPendiente | trigger | EstadoCalculo | EstadoCalculo→Equipos.calculo [absorbida] | alto | no |  |
| TR_Paros_no_borrar | trigger | Paros | Paros [llave] | medio | no |  |
| TR_SesMar_no_borrar | trigger | SesionesMarcha | SesionesMarcha [llave] | medio | no |  |
| fn_vx_estados_parametros | función | ConfiguracionVariables, EventosPostura, IntervencionesMantenimiento, ParametrosHistorial, UmbralesInversor | ConfiguracionVariables→Variables.ajustes [absorbida]; EventosPostura→Eventos [absorbida]; IntervencionesMantenimiento→Intervenciones [renombrada]; ParametrosHistorial→Parametros [absorbida]; UmbralesInversor→Umbrales [renombrada] | alto | parcial |  |
| sp_vx_cambio_estado_clasificar | proc | CambiosEstado, CatalogosValores, CausasParo, Equipos, Paros | CambiosEstado [llave]; CatalogosValores→Catalogos [renombrada]; Equipos [llave]; Paros [llave] | medio | no | escribe: CambiosEstado, Equipos, Paros |
| sp_vx_cambios_estado_detectar | proc | CajasInversores, CambiosEstado, ConfiguracionSistema, Equipos, Mediciones, Tomas (+2 más, 8 en total) · vistas: EquiposCero | CajasInversores→Cajas [renombrada]; CambiosEstado [llave]; ConfiguracionSistema→Parametros [absorbida]; Equipos [llave]; Mediciones→— [eliminada] (+2) | alto | no | Lee Mediciones y LecturasInversor5min; deja solo la segunda. |
| sp_vx_cambios_estado_listar | proc | CajasInversores, CambiosEstado, ConfiguracionSistema, InterrupcionesEnergiaRed, Lineas, Tomas (+1 más, 7 en total) · vistas: CortesEnergia, EquiposCero | CajasInversores→Cajas [renombrada]; CambiosEstado [llave]; ConfiguracionSistema→Parametros [absorbida]; InterrupcionesEnergiaRed→EventosRed [absorbida]; Lineas→Sistemas [renombrada] (+1) | alto | parcial |  |
| sp_vx_estados_recalcular | proc | AsignacionNodoCaja, CajasInversores, ConfiguracionVariables, Equipos, EstadoCalculo, EstadoCiclos (+11 más, 17 en total) | AsignacionNodoCaja→— [sin destino claro]; CajasInversores→Cajas [renombrada]; ConfiguracionVariables→Variables.ajustes [absorbida]; Equipos [llave]; EstadoCalculo→Equipos.calculo [absorbida] (+11) | alto | no | Escribe EstadoCalculo/Ciclos/Registros/Tramos: 4 tablas con destinos distintos (Equipos.calculo, CiclosMotor, BloquesEstado, EstadoTramos sin destino). |
| sp_vx_get_estado_datos | proc | Equipos, LecturasInversor5min, Mediciones, Motores, ResultadosIndividuales · vistas: EquiposCero | Equipos [llave]; Mediciones→— [eliminada]; Motores [llave]; ResultadosIndividuales→— [eliminada] | alto | no |  |
| sp_vx_huerfanas_reatribuir | proc | AsignacionSondaCero, AvisosLecturasSinIdentificar, Equipos, EventosInversor, SesionesMarcha, Tomas (+1 más, 7 en total) | AsignacionSondaCero→AsignacionesEquipo [absorbida]; AvisosLecturasSinIdentificar→¿Eventos/EventosRed? [sin destino claro]; Equipos [llave]; EventosInversor→Eventos [absorbida]; SesionesMarcha [llave] (+1) | alto | no |  |
| sp_vx_interrupcion_resolver | proc | CausasParo, EventosTension, InterrupcionesEnergiaRed | EventosTension→EventosRed [absorbida]; InterrupcionesEnergiaRed→EventosRed [absorbida] | alto | no | escribe: EventosTension, InterrupcionesEnergiaRed |
| sp_vx_interrupciones_revisar | proc | AsignacionNodoCaja, CajasInversores, CodigosFallaInversor, ConfiguracionSistema, EventosTension, InterrupcionesEnergiaRed (+8 más, 14 en total) | AsignacionNodoCaja→— [sin destino claro]; CajasInversores→Cajas [renombrada]; CodigosFallaInversor→CodigosFalla [renombrada]; ConfiguracionSistema→Parametros [absorbida]; EventosTension→EventosRed [absorbida] (+7) | alto | no | escribe: ConfiguracionSistema, EventosTension, InterrupcionesEnergiaRed |
| sp_vx_paro_clasificar | proc | CambiosEstado, CatalogosValores, CausasParo, Equipos, InterrupcionesEnergiaRed, Paros | CambiosEstado [llave]; CatalogosValores→Catalogos [renombrada]; Equipos [llave]; InterrupcionesEnergiaRed→EventosRed [absorbida]; Paros [llave] | alto | no | escribe: InterrupcionesEnergiaRed, Paros |
| sp_vx_paro_registrar | proc | CajasInversores, Equipos, Lineas, Paros, Plantas, SesionesMarcha (+3 más, 9 en total) | CajasInversores→Cajas [renombrada]; Equipos [llave]; Lineas→Sistemas [renombrada]; Paros [llave]; Plantas [llave] (+3) | alto | no | escribe: Paros, SesionesMarcha |
| sp_vx_paros_revisar | proc | CajasInversores, CalendarioLineas, CambiosEstado, CatalogosValores, Equipos, EventosInversor (+12 más, 18 en total) | CajasInversores→Cajas [renombrada]; CalendarioLineas→CalendarioSistemas [renombrada]; CambiosEstado [llave]; CatalogosValores→Catalogos [renombrada]; Equipos [llave] (+10) | alto | no | escribe: Auditoria, CambiosEstado, Paros |
| sp_vx_postura_registrar | proc | Equipos, EventosPostura | Equipos [llave]; EventosPostura→Eventos [absorbida] | alto | no | escribe: EventosPostura |
| sp_vx_resultados_individuales_recalcular | proc | ContadoresCicloMotor, Equipos, LecturasInversor5min, ResultadosIndividuales | ContadoresCicloMotor→CiclosMotor [renombrada]; Equipos [llave]; ResultadosIndividuales→— [eliminada] | alto | no | escribe: ResultadosIndividuales |
| sp_vx_resumen_estados | proc | AsignacionNodoCaja, CajasInversores, ConfiguracionVariables, Equipos, EventosPostura, InterrupcionesEnergiaRed (+7 más, 13 en total) · vistas: EquiposCero | AsignacionNodoCaja→— [sin destino claro]; CajasInversores→Cajas [renombrada]; ConfiguracionVariables→Variables.ajustes [absorbida]; Equipos [llave]; EventosPostura→Eventos [absorbida] (+7) | alto | no | Lee 5 tablas absorbidas; alimenta Dashboard. |
| sp_vx_resumen_estados_cache | proc | Equipos, EstadoCalculo, EstadoCiclos, EstadoRegistros, EstadoTramos, Variables · vistas: EquiposCero | Equipos [llave]; EstadoCalculo→Equipos.calculo [absorbida]; EstadoCiclos→CiclosMotor [absorbida]; EstadoRegistros→BloquesEstado [renombrada]; EstadoTramos→— [sin destino claro] (+1) | alto | no |  |
| sp_vx_revision_confirmar | proc | CambiosEstado, Equipos | CambiosEstado [llave]; Equipos [llave] | medio | no | escribe: CambiosEstado, Equipos |
| sp_vx_sesion_resolver | proc | AsignacionSondaCero, CausasParo, CompilacionesMensuales, Equipos, LecturasInversor5min, SesionesMarcha · vistas: EquiposCero | AsignacionSondaCero→AsignacionesEquipo [absorbida]; CompilacionesMensuales→— [sin destino claro]; Equipos [llave]; SesionesMarcha [llave] | alto | no | escribe: LecturasInversor5min, SesionesMarcha |
| sp_vx_sesiones_revisar | proc | AsignacionSondaCero, CajasInversores, Equipos, InterrupcionesEnergiaRed, Motores, ParametrosHistorial (+5 más, 11 en total) | AsignacionSondaCero→AsignacionesEquipo [absorbida]; CajasInversores→Cajas [renombrada]; Equipos [llave]; InterrupcionesEnergiaRed→EventosRed [absorbida]; Motores [llave] (+4) | alto | no | escribe: SesionesMarcha |
| vw_Bandeja | vista | AvisosLecturasSinIdentificar, CajasInversores, CambiosEstado, Equipos, EventosTension, InterrupcionesEnergiaRed (+4 más, 10 en total) | AvisosLecturasSinIdentificar→¿Eventos/EventosRed? [sin destino claro]; CajasInversores→Cajas [renombrada]; CambiosEstado [llave]; Equipos [llave]; EventosTension→EventosRed [absorbida] (+5) | alto | n/a |  |
| vw_IntervalosFuncionamiento | vista | Equipos, IntervalosFuncionamiento, SesionesMarcha | Equipos [llave]; IntervalosFuncionamiento→— [eliminada]; SesionesMarcha [llave] | alto | n/a |  |

Sin cambio (1): sp_vx_causa_paro_guardar

#### Producción (34 objetos: bajo 6, medio 10, alto 18)

| Objeto | Tipo | Tablas que usa | Cambio | Esfuerzo | Vista puente | Nota |
|---|---|---|---|---|---|---|
| TR_CalLin_no_borrar | trigger | CalendarioLineas | CalendarioLineas→CalendarioSistemas [renombrada] | medio | no |  |
| TR_ProdLoteEq_inalterable | trigger | ProduccionLoteEquipo | ProduccionLoteEquipo [llave] | medio | no |  |
| TR_ProdLoteFechas_inmutable | trigger | ProduccionLoteFechas | ProduccionLoteFechas→HistorialPlanes [absorbida] | alto | no |  |
| TR_ProdLotes_no_borrar | trigger | ProduccionLotes | ProduccionLotes [llave] | medio | no |  |
| TR_ProdLotes_plan_inmutable | trigger | ProduccionLoteCierre, ProgramasMensuales | ProgramasMensuales [llave] | medio | no |  |
| TR_ProdTrCajas_solo_insertar | trigger | ProduccionTramoCajas | ProduccionTramoCajas→— [sin destino claro] | alto | no |  |
| TR_ProdTrM2_solo_insertar | trigger | ProduccionTramoM2 | ProduccionTramoM2→CorridasLote [absorbida] | alto | no |  |
| TR_ProdTramos_no_borrar | trigger | ProduccionTramos | ProduccionTramos→CorridasLote [renombrada] | bajo | no |  |
| TR_ProgMesHist_inmutable | trigger | ProgramaMensualHistorial | ProgramaMensualHistorial→HistorialPlanes [absorbida] | alto | no |  |
| fn_vx_lote_condicion | función | ProduccionLotes, ProduccionTramos | ProduccionLotes [llave]; ProduccionTramos→CorridasLote [renombrada] | medio | parcial |  |
| fn_vx_produccion_duracion_h | función | CapacidadLineaFormato, ProduccionFormatos | CapacidadLineaFormato→CapacidadFormato [renombrada] | medio | parcial |  |
| fn_vx_produccion_tramo_ceros | función | CajasInversores, Equipos, LecturasPiezasNodo, ProduccionLotes, ProduccionTramos, SesionesMarcha (+3 más, 9 en total) | CajasInversores→Cajas [renombrada]; Equipos [llave]; LecturasPiezasNodo→LecturasNodo5min.piezas_contador [absorbida]; ProduccionLotes [llave]; ProduccionTramos→CorridasLote [renombrada] (+3) | alto | parcial |  |
| fn_vx_produccion_tramo_resumen | función | ProduccionTramos | ProduccionTramos→CorridasLote [renombrada] | bajo | sí |  |
| sp_vx_formato_guardar | proc | CapacidadLineaFormato, ProduccionFormatos, ProduccionLotes | CapacidadLineaFormato→CapacidadFormato [renombrada]; ProduccionLotes [llave] | medio | no | escribe: ProduccionFormatos |
| sp_vx_lote_siguiente_elegir | proc | ProduccionFormatos, ProduccionLoteConsecutivo, ProduccionLoteFechas, ProduccionLotes, ProduccionProductos, ProduccionTramos | ProduccionLoteConsecutivo→— [sin destino claro]; ProduccionLoteFechas→HistorialPlanes [absorbida]; ProduccionLotes [llave]; ProduccionTramos→CorridasLote [renombrada] | alto | no | escribe: ProduccionLoteConsecutivo, ProduccionLoteFechas, ProduccionLotes, ProduccionTramos |
| sp_vx_lotes_vencer | proc | Auditoria, ProduccionLoteFechas, ProduccionLotes | ProduccionLoteFechas→HistorialPlanes [absorbida]; ProduccionLotes [llave] | alto | no | escribe: Auditoria, ProduccionLoteFechas |
| sp_vx_precio_producto_guardar | proc | CatalogosValores, Plantas, PreciosProducto, ProduccionFormatos, ProduccionProductos | CatalogosValores→Catalogos [renombrada]; Plantas [llave]; PreciosProducto [llave] | medio | no | escribe: PreciosProducto |
| sp_vx_precios_producto_sembrar | proc | CatalogosValores, PreciosProducto, ProduccionFormatos, ProduccionLotes | CatalogosValores→Catalogos [renombrada]; PreciosProducto [llave]; ProduccionLotes [llave] | medio | no | escribe: PreciosProducto |
| sp_vx_produccion_config_cambiar | proc | ConfiguracionSistema, ParametrosHistorial | ConfiguracionSistema→Parametros [absorbida]; ParametrosHistorial→Parametros [absorbida] | alto | no | escribe: ConfiguracionSistema, ParametrosHistorial |
| sp_vx_produccion_config_leer | proc | ConfiguracionSistema, Usuarios | ConfiguracionSistema→Parametros [absorbida] | alto | parcial |  |
| sp_vx_produccion_corte_mes | proc | CajasInversores, CatalogosValores, Equipos, LecturasPiezasNodo, Lineas, ProduccionLoteEquipo (+7 más, 13 en total) | CajasInversores→Cajas [renombrada]; CatalogosValores→Catalogos [renombrada]; Equipos [llave]; LecturasPiezasNodo→LecturasNodo5min.piezas_contador [absorbida]; Lineas→Sistemas [renombrada] (+7) | alto | no | escribe: ProduccionLoteEquipo, ProduccionLoteMes |
| sp_vx_produccion_horas_confirmar | proc | CajasInversores, Equipos, ProduccionLotes, ProduccionTramoCajas, ProduccionTramos, TiposEquipo (+3 más, 9 en total) | CajasInversores→Cajas [renombrada]; Equipos [llave]; ProduccionLotes [llave]; ProduccionTramoCajas→— [sin destino claro]; ProduccionTramos→CorridasLote [renombrada] (+2) | alto | no | escribe: Auditoria, ProduccionTramoCajas, ProduccionTramos |
| sp_vx_produccion_lote_accion | proc | Lineas, ProduccionFormatos, ProduccionLotes, ProduccionTramoM2, ProduccionTramos | Lineas→Sistemas [renombrada]; ProduccionLotes [llave]; ProduccionTramoM2→CorridasLote [absorbida]; ProduccionTramos→CorridasLote [renombrada] | alto | no | escribe: ProduccionLotes, ProduccionTramoM2, ProduccionTramos |
| sp_vx_produccion_lote_cerrar | proc | CajasInversores, CompilacionesMensuales, Equipos, ProduccionLoteEquipo, ProduccionLoteFechas, ProduccionLoteMes (+7 más, 13 en total) · vistas: vw_EnergiaProductoLinea | CajasInversores→Cajas [renombrada]; CompilacionesMensuales→— [sin destino claro]; Equipos [llave]; ProduccionLoteEquipo [llave]; ProduccionLoteFechas→HistorialPlanes [absorbida] (+6) | alto | no | Lee ProduccionLoteMes (pasa a consulta) y escribe m² en CorridasLote. |
| sp_vx_produccion_lote_detalle | proc | Lineas, ProduccionLotes, ProduccionTramoM2, ProduccionTramos (+5 más, 9 en total) | Lineas→Sistemas [renombrada]; ProduccionLotes [llave]; ProduccionTramoM2→CorridasLote [absorbida]; ProduccionTramos→CorridasLote [renombrada] | alto | parcial |  |
| sp_vx_produccion_lotes_listar | proc | Lineas, ProduccionLotes, ProduccionTramoM2, ProduccionTramos (+3 más, 7 en total) | Lineas→Sistemas [renombrada]; ProduccionLotes [llave]; ProduccionTramoM2→CorridasLote [absorbida]; ProduccionTramos→CorridasLote [renombrada] | alto | parcial |  |
| sp_vx_produccion_m2_guardar | proc | ProduccionLotes, ProduccionTramoM2, ProduccionTramos | ProduccionLotes [llave]; ProduccionTramoM2→CorridasLote [absorbida]; ProduccionTramos→CorridasLote [renombrada] | alto | no | escribe: ProduccionTramoM2 |
| sp_vx_produccion_programa_cargar | proc | Lineas, Plantas, ProduccionLoteConsecutivo, ProduccionLotes, ProgramasMensuales (+2 más, 7 en total) | Lineas→Sistemas [renombrada]; Plantas [llave]; ProduccionLoteConsecutivo→— [sin destino claro]; ProduccionLotes [llave]; ProgramasMensuales [llave] | alto | no | escribe: ProduccionFormatos, ProduccionLoteConsecutivo, ProduccionLotes, ProduccionProductos … |
| sp_vx_programa_modificar | proc | ArchivosMensuales, Lineas, ProduccionLoteConsecutivo, ProduccionLoteFechas, ProduccionLotes, ProgramaMensualHistorial (+4 más, 10 en total) | ArchivosMensuales→ArchivosDetalle [renombrada]; Lineas→Sistemas [renombrada]; ProduccionLoteConsecutivo→— [sin destino claro]; ProduccionLoteFechas→HistorialPlanes [absorbida]; ProduccionLotes [llave] (+2) | alto | no | Escribe ProduccionLoteFechas y ProgramaMensualHistorial → HistorialPlanes (una tabla con discriminador). |
| vw_LotesFranjaRoja | vista | ProduccionFormatos, ProduccionLotes, ProduccionTramos | ProduccionLotes [llave]; ProduccionTramos→CorridasLote [renombrada] | medio | n/a |  |

Sin cambio (4): TR_LoteCierre_inmutable, TR_ProdTramos_inalterable, sp_vx_actor_produccion_verificar, sp_vx_producto_guardar

#### Mantenimiento (14 objetos: bajo 0, medio 8, alto 6)

| Objeto | Tipo | Tablas que usa | Cambio | Esfuerzo | Vista puente | Nota |
|---|---|---|---|---|---|---|
| sp_vx_get_intervenciones | proc | Equipos, IntervencionesMantenimiento, Motores, Usuarios | Equipos [llave]; IntervencionesMantenimiento→Intervenciones [renombrada]; Motores [llave] | medio | parcial |  |
| sp_vx_intervencion_cerrar | proc | CausasParo, ContadoresCicloMotor, Equipos, IntervencionesMantenimiento, Lugares | ContadoresCicloMotor→CiclosMotor [renombrada]; Equipos [llave]; IntervencionesMantenimiento→Intervenciones [renombrada]; Lugares→Ubicaciones [renombrada] | medio | no | escribe: ContadoresCicloMotor, Equipos, IntervencionesMantenimiento |
| sp_vx_intervencion_personal_guardar | proc | IntervencionesMantenimiento, IntervencionPersonal, Personal | IntervencionesMantenimiento→Intervenciones [renombrada]; Personal→Usuarios [absorbida] | alto | no | escribe: IntervencionPersonal |
| sp_vx_intervencion_repuestos_guardar | proc | IntervencionesMantenimiento, IntervencionRepuestos, Repuestos | IntervencionesMantenimiento→Intervenciones [renombrada]; Repuestos [llave] | medio | no | escribe: IntervencionRepuestos |
| sp_vx_orden_clasificar | proc | Auditoria, CargasOrdenesMant, IntervencionesMantenimiento, Roles, UsuarioRoles | CargasOrdenesMant [llave]; IntervencionesMantenimiento→Intervenciones [renombrada] | medio | no | escribe: Auditoria, CargasOrdenesMant, IntervencionesMantenimiento |
| sp_vx_ordenes_cargar | proc | CargasOrdenesMant, Equipos, IntervencionesMantenimiento, Lugares, Plantas (+3 más, 8 en total) | CargasOrdenesMant [llave]; Equipos [llave]; IntervencionesMantenimiento→Intervenciones [renombrada]; Lugares→Ubicaciones [renombrada]; Plantas [llave] | medio | no | escribe: Auditoria, CargasOrdenesMant, IntervencionesMantenimiento |
| sp_vx_ordenes_confirmar | proc | CambiosEstado, CargasOrdenesMant, ConfiguracionSistema, IntervencionesMantenimiento (+3 más, 7 en total) · vistas: EquiposCero | CambiosEstado [llave]; CargasOrdenesMant [llave]; ConfiguracionSistema→Parametros [absorbida]; IntervencionesMantenimiento→Intervenciones [renombrada] | alto | no | escribe: Auditoria, CambiosEstado, CargasOrdenesMant |
| sp_vx_ordenes_pendientes | proc | CargasOrdenesMant, Equipos, IntervencionesMantenimiento, Lugares (+3 más, 7 en total) | CargasOrdenesMant [llave]; Equipos [llave]; IntervencionesMantenimiento→Intervenciones [renombrada]; Lugares→Ubicaciones [renombrada] | medio | parcial |  |
| sp_vx_personal_guardar | proc | CatalogosValores, Personal, Usuarios | CatalogosValores→Catalogos [renombrada]; Personal→Usuarios [absorbida] | alto | no | escribe: Personal |
| sp_vx_plan_mantenimiento_guardar | proc | Equipos, PerfilesEquipo, PlanesMantenimiento, Roles, UsuarioRoles | Equipos [llave]; PerfilesEquipo→TiposEquipo [absorbida]; PlanesMantenimiento [llave] | alto | no | escribe: PlanesMantenimiento |
| sp_vx_precio_repuesto_guardar | proc | Plantas, PreciosRepuesto, Repuestos | Plantas [llave]; PreciosRepuesto [llave]; Repuestos [llave] | medio | no | escribe: PreciosRepuesto |
| sp_vx_registrar_intervencion | proc | AutorizacionesOperacion, ContadoresCicloMotor, Equipos, IntervencionesMantenimiento, Lugares, Mediciones (+5 más, 11 en total) | AutorizacionesOperacion→— [sin destino claro]; ContadoresCicloMotor→CiclosMotor [renombrada]; Equipos [llave]; IntervencionesMantenimiento→Intervenciones [renombrada]; Lugares→Ubicaciones [renombrada] (+4) | alto | no | escribe: AutorizacionesOperacion, ContadoresCicloMotor, Equipos, IntervencionesMantenimiento … |
| sp_vx_repuesto_guardar | proc | PerfilesEquipo, Repuestos, TiposComponente, TiposEquipo | PerfilesEquipo→TiposEquipo [absorbida]; Repuestos [llave]; TiposComponente→Repuestos [absorbida]; TiposEquipo [llave] | alto | no | escribe: Repuestos |
| vw_ResumenIntervenciones | vista | IntervencionesMantenimiento · vistas: EquiposCero | IntervencionesMantenimiento→Intervenciones [renombrada] | medio | n/a |  |
#### Energía y Retención (24 objetos: bajo 3, medio 3, alto 18)

| Objeto | Tipo | Tablas que usa | Cambio | Esfuerzo | Vista puente | Nota |
|---|---|---|---|---|---|---|
| TR_ArchMes_no_borrar | trigger | ArchivosMensuales | ArchivosMensuales→ArchivosDetalle [renombrada] | medio | no |  |
| TR_CopiaArch_no_borrar | trigger | CopiasArchivoMensual | CopiasArchivoMensual→ArchivosDetalle [absorbida] | alto | no |  |
| sp_vx_archivo_mensual_listar | proc | ArchivosMensuales, CopiasArchivoMensual, Lineas | ArchivosMensuales→ArchivosDetalle [renombrada]; CopiasArchivoMensual→ArchivosDetalle [absorbida]; Lineas→Sistemas [renombrada] | alto | parcial |  |
| sp_vx_archivo_mensual_registrar | proc | ArchivosMensuales, CompilacionesMensuales, CopiasArchivoMensual, Lineas, Plantas | ArchivosMensuales→ArchivosDetalle [renombrada]; CompilacionesMensuales→— [sin destino claro]; CopiasArchivoMensual→ArchivosDetalle [absorbida]; Lineas→Sistemas [renombrada]; Plantas [llave] | alto | no | escribe: ArchivosMensuales, CopiasArchivoMensual |
| sp_vx_cierre_mes_archivar | proc | ArchivosMensuales, CompilacionesMensuales, CopiasArchivoMensual, ProduccionLoteEquipo, ProduccionTramos | ArchivosMensuales→ArchivosDetalle [renombrada]; CompilacionesMensuales→— [sin destino claro]; CopiasArchivoMensual→ArchivosDetalle [absorbida]; ProduccionLoteEquipo [llave]; ProduccionTramos→CorridasLote [renombrada] | alto | no | escribe: CompilacionesMensuales, ProduccionLoteEquipo |
| sp_vx_compilacion_datos | proc | CajasInversores, CompilacionesMensuales, Equipos, Lineas, Plantas, ProduccionLotes (+7 más, 13 en total) | CajasInversores→Cajas [renombrada]; CompilacionesMensuales→— [sin destino claro]; Equipos [llave]; Lineas→Sistemas [renombrada]; Plantas [llave] (+5) | alto | no |  |
| sp_vx_compilacion_mensual (SQL dinámico) | proc | CajasInversores, CalendarioLineas, CompilacionesMensuales, EjecucionesMantenimiento, EquipoMotorHistorial, Equipos (+29 más, 35 en total) · vistas: vw_EnergiaProductoLinea | CajasInversores→Cajas [renombrada]; CalendarioLineas→CalendarioSistemas [renombrada]; CompilacionesMensuales→— [sin destino claro]; EjecucionesMantenimiento→Intervenciones [absorbida]; EquipoMotorHistorial→AsignacionesEquipo [absorbida] (+23) | alto | no | SQL dinámico (columna_lectura de Variables); 4 ResumenMensual → 2 ResumenDiario (cambia granularidad). |
| sp_vx_compilaciones_listar | proc | ArchivosMensuales, CompilacionesMensuales, CopiasArchivoMensual, GraficasMensuales | ArchivosMensuales→ArchivosDetalle [renombrada]; CompilacionesMensuales→— [sin destino claro]; CopiasArchivoMensual→ArchivosDetalle [absorbida]; GraficasMensuales→— [sin destino claro] | alto | no | escribe: GraficasMensuales |
| sp_vx_copia_archivo_registrar | proc | ArchivosMensuales, CopiasArchivoMensual | ArchivosMensuales→ArchivosDetalle [renombrada]; CopiasArchivoMensual→ArchivosDetalle [absorbida] | alto | no | escribe: CopiasArchivoMensual |
| sp_vx_costo_unitario_guardar | proc | CatalogosValores, CostosUnitarios, Plantas | CatalogosValores→Catalogos [renombrada]; CostosUnitarios [llave]; Plantas [llave] | medio | no | escribe: CostosUnitarios |
| sp_vx_costos_listar | proc | CatalogosValores, CostosUnitarios, PreciosProducto, PreciosRepuesto, Repuestos, RolPermisos (+6 más, 12 en total) · vistas: vw_CostoOportunidad | CatalogosValores→Catalogos [renombrada]; CostosUnitarios [llave]; PreciosProducto [llave]; PreciosRepuesto [llave]; Repuestos [llave] (+2) | alto | no | escribe: Auditoria |
| sp_vx_espacio_obtener (SQL dinámico) | proc | CompilacionesMensuales | CompilacionesMensuales→— [sin destino claro] | alto | no | SQL dinámico solo sobre sys.*; no toca tablas VERTEX (la dependencia del catálogo es falsa). Sin cambio. |
| sp_vx_grafica_guardar | proc | CompilacionesMensuales, GraficasMensuales, Lineas, Plantas | CompilacionesMensuales→— [sin destino claro]; GraficasMensuales→— [sin destino claro]; Lineas→Sistemas [renombrada]; Plantas [llave] | alto | no |  |
| sp_vx_grafica_obtener | proc | GraficasMensuales, Lineas | GraficasMensuales→— [sin destino claro]; Lineas→Sistemas [renombrada] | alto | no |  |
| sp_vx_graficas_bandas | proc | CajasInversores, Equipos, EventosTension, InterrupcionesEnergiaRed, Lineas, Paros (+7 más, 13 en total) | CajasInversores→Cajas [renombrada]; Equipos [llave]; EventosTension→EventosRed [absorbida]; InterrupcionesEnergiaRed→EventosRed [absorbida]; Lineas→Sistemas [renombrada] (+5) | alto | parcial |  |
| sp_vx_graficas_objetos | proc | CajasInversores, Equipos, Lineas, Plantas, Tomas, TramosLinea (+1 más, 7 en total) | CajasInversores→Cajas [renombrada]; Equipos [llave]; Lineas→Sistemas [renombrada]; Plantas [llave]; Tomas→Inversores [absorbida] (+1) | alto | parcial |  |
| sp_vx_purga_ejecutar | proc | ArchivosMensuales, CompilacionesMensuales, ConflictosAdquisicion, CopiasArchivoMensual, EjecucionesMantenimiento, Equipos (+9 más, 15 en total) | ArchivosMensuales→ArchivosDetalle [renombrada]; CompilacionesMensuales→— [sin destino claro]; ConflictosAdquisicion→— [eliminada]; CopiasArchivoMensual→ArchivosDetalle [absorbida]; EjecucionesMantenimiento→Intervenciones [absorbida] (+7) | alto | no | Borra por tabla; cambia lista de tablas purgables y retención por Parametros. |
| sp_vx_restauracion_comparar (SQL dinámico) | proc | ArchivosMensuales, CompilacionesMensuales, ResumenMensualNodo, ResumenMensualToma | ArchivosMensuales→ArchivosDetalle [renombrada]; CompilacionesMensuales→— [sin destino claro]; ResumenMensualNodo→ResumenDiarioCaja [absorbida]; ResumenMensualToma→ResumenDiarioEquipo [sin destino claro] | alto | no | SQL dinámico con nombres fijos (incl. EstadoRegistros, Mediciones, LecturasInversorExtra) y toma_num/nodo_num. |
| sp_vx_retencion_umbral_guardar | proc | ConfiguracionSistema, ParametrosHistorial | ConfiguracionSistema→Parametros [absorbida]; ParametrosHistorial→Parametros [absorbida] | alto | no | escribe: ConfiguracionSistema, ParametrosHistorial |
| sp_vx_tarifa_energia_guardar | proc | CatalogosValores, Plantas, TarifasEnergia | CatalogosValores→Catalogos [renombrada]; Plantas [llave]; TarifasEnergia→CostosUnitarios [absorbida] | alto | no | escribe: TarifasEnergia |
| vw_CostoOportunidad | vista | CalendarioLineas, CapacidadLineaFormato, CatalogosValores, Equipos, Lineas, Paros (+4 más, 10 en total) | CalendarioLineas→CalendarioSistemas [renombrada]; CapacidadLineaFormato→CapacidadFormato [renombrada]; CatalogosValores→Catalogos [renombrada]; Equipos [llave]; Lineas→Sistemas [renombrada] (+4) | medio | n/a |  |

Sin cambio (3): sp_vx_grafica_borrar, sp_vx_grafica_vista_guardar, sp_vx_graficas_listar

#### Seguridad y Configuración (22 objetos: bajo 11, medio 1, alto 10)

| Objeto | Tipo | Tablas que usa | Cambio | Esfuerzo | Vista puente | Nota |
|---|---|---|---|---|---|---|
| TR_Auditoria_clasificar | trigger | Auditoria, AuditoriaAcciones | AuditoriaAcciones→Catalogos [absorbida] | alto | no |  |
| TR_ParamHist_no_borrar | trigger | ParametrosHistorial | ParametrosHistorial→Parametros [absorbida] | alto | no |  |
| TR_UmbInv_no_borrar | trigger | UmbralesInversor | UmbralesInversor→Umbrales [renombrada] | medio | no |  |
| fn_vx_modo_demo | función | ConfiguracionSistema | ConfiguracionSistema→Parametros [absorbida] | alto | parcial | Lee ConfiguracionSistema → Parametros; un solo punto, bajo si se conserva el nombre de la clave. |
| fn_vx_parametro | función | ConfiguracionCalculo, ConfiguracionSistema, ParametrosHistorial | ConfiguracionCalculo→Parametros [absorbida]; ConfiguracionSistema→Parametros [absorbida]; ParametrosHistorial→Parametros [absorbida] | alto | parcial | Usada por muchos procs: cambiar firma/semántica rompe en cascada. |
| fn_vx_umbral | función | ConfiguracionVariables, Inversores, UmbralesInversor | ConfiguracionVariables→Variables.ajustes [absorbida]; Inversores [llave]; UmbralesInversor→Umbrales [renombrada] | alto | parcial |  |
| sp_vx_auditoria_listar | proc | Auditoria, CajasInversores, CambiosEstado, Tomas · vistas: EquiposCero | CajasInversores→Cajas [renombrada]; CambiosEstado [llave]; Tomas→Inversores [absorbida] | alto | parcial |  |
| sp_vx_catalogo_valor_guardar | proc | CatalogosValores | CatalogosValores→Catalogos [renombrada] | bajo | sí | escribe: CatalogosValores |
| sp_vx_codigo_falla_guardar | proc | CodigosFallaInversor, ModelosInversor | CodigosFallaInversor→CodigosFalla [renombrada] | bajo | sí | escribe: CodigosFallaInversor |
| sp_vx_parametro_guardar | proc | ConfiguracionCalculo, ConfiguracionSistema, Equipos, Inversores, Lineas, Nodos (+4 más, 10 en total) | ConfiguracionCalculo→Parametros [absorbida]; ConfiguracionSistema→Parametros [absorbida]; Equipos [llave]; Inversores [llave]; Lineas→Sistemas [renombrada] (+4) | alto | no | Escribe 3 tablas → Parametros; alcance por guid de planta/línea/equipo/nodo/inversor/variable/modelo. |
| sp_vx_permisos_pestana_guardar | proc | CatalogosValores, PermisosPestana, Roles, UsuarioRoles, Usuarios | CatalogosValores→Catalogos [renombrada]; PermisosPestana→Permisos [absorbida] | alto | no | escribe: PermisosPestana |
| sp_vx_permisos_pestana_listar | proc | CatalogosValores, PermisosPestana, Roles, UsuarioRoles, Usuarios | CatalogosValores→Catalogos [renombrada]; PermisosPestana→Permisos [absorbida] | alto | parcial |  |
| sp_vx_restablecer_demo | proc | AutorizacionesOperacion, ContadoresCicloMotor, IntervencionesMantenimiento, Mediciones, MedicionesModificacion, ResultadosIndividuales (+4 más, 10 en total) | AutorizacionesOperacion→— [sin destino claro]; ContadoresCicloMotor→CiclosMotor [renombrada]; IntervencionesMantenimiento→Intervenciones [renombrada]; Mediciones→— [eliminada]; MedicionesModificacion→— [eliminada] (+2) | alto | no | Borra Mediciones/ResultadosIndividuales (eliminadas) y Permisos/RolPermisos (fusionadas). |

Sin cambio (9): sp_vx_actor_admin_verificar, sp_vx_actor_mantenimiento_verificar, sp_vx_login_obtener_usuario, sp_vx_login_registrar_resultado, sp_vx_password_cambiar, sp_vx_password_restablecer_admin, sp_vx_rol_guardar, sp_vx_usuario_crear, sp_vx_usuario_guardar

#### Minado (4 objetos: bajo 0, medio 0, alto 4)

| Objeto | Tipo | Tablas que usa | Cambio | Esfuerzo | Vista puente | Nota |
|---|---|---|---|---|---|---|
| fn_vx_minado_filas | función | AvisosLecturasSinIdentificar, CalendarioLineas, CambiosEstado, CargasOrdenesMant, EventosInversor, EventosTension (+12 más, 18 en total) | AvisosLecturasSinIdentificar→¿Eventos/EventosRed? [sin destino claro]; CalendarioLineas→CalendarioSistemas [renombrada]; CambiosEstado [llave]; CargasOrdenesMant [llave]; EventosInversor→Eventos [absorbida] (+11) | alto | no |  |
| sp_vx_minado_accion (SQL dinámico) | proc | AvisosLecturasSinIdentificar, EventosTension, InterrupcionesEnergiaRed, Paros, SesionesMarcha (+3 más, 8 en total) | AvisosLecturasSinIdentificar→¿Eventos/EventosRed? [sin destino claro]; EventosTension→EventosRed [absorbida]; InterrupcionesEnergiaRed→EventosRed [absorbida]; Paros [llave]; SesionesMarcha [llave] | alto | no | SQL dinámico: lista blanca de 19 tablas por nombre y llave en texto; hay que renombrarla. |
| sp_vx_minado_indexar | proc | MinadoCorrida, MinadoFila, PaquetesAdquisicion, RegistrosOriginales | PaquetesAdquisicion→Paquetes [renombrada]; RegistrosOriginales→Paquetes [absorbida] | alto | no | escribe: MinadoCorrida, MinadoFila |
| sp_vx_minado_revisar | proc | AvisosLecturasSinIdentificar, CalendarioLineas, Equipos, EventosInversor, EventosTension, InterrupcionesEnergiaRed (+14 más, 20 en total) | AvisosLecturasSinIdentificar→¿Eventos/EventosRed? [sin destino claro]; CalendarioLineas→CalendarioSistemas [renombrada]; Equipos [llave]; EventosInversor→Eventos [absorbida]; EventosTension→EventosRed [absorbida] (+10) | alto | no | escribe: MinadoCorrida, MinadoError, MinadoFila |
### 3. SQL dinámico (no visto por el catálogo)

Búsqueda de EXEC(, EXECUTE(, sp_executesql, QUOTENAME, OBJECT_ID y nombres de tabla entre comillas en `database/procedures/*.sql`. No hay .sql de vistas/triggers fuera de `migrations/` que usen SQL dinámico relevante (no revisados en detalle).

| Archivo:línea | Tabla nombrada como texto | ¿Catálogo la vio? | Efecto |
|---|---|---|---|
| R__sp_vx_compilacion_mensual.sql:351 | LecturasInversor5min (OBJECT_ID) y columnas dinámicas por Variables.columna_lectura | Sí la tabla; no el uso de columnas por nombre | Si LecturasInversor5min cambia columnas (toma_num→inversor_num) y Variables.columna_lectura debe seguir coincidiendo |
| R__sp_vx_compilacion_mensual.sql:360-369 | l.[col] sobre LecturasInversor5min vía sp_executesql (@sqlh) | Sí (tabla); columnas no | Rompe si se renombran columnas de lectura; coordinar con Variables |
| R__sp_vx_minado_accion.sql:71-74 | Lista blanca de 19 tablas: ProduccionLotes, ProduccionTramos, ProduccionLoteFechas, ProduccionLoteCierre, ProduccionLoteMes, ProduccionLoteEquipo, ProgramasMensuales, CalendarioLineas, SesionesMarcha, Paros, InterrupcionesEnergiaRed, EventosTension, CambiosEstado, EventosInversor, IntervencionesMantenimiento, CargasOrdenesMant, LecturasMedidorEnergia, AvisosLecturasSinIdentificar, PaquetesAdquisicion | Parcial: el catálogo registra 8; no ve 11 de las 19 | Todos los nombres cambian o desaparecen (ProduccionLoteMes consulta; EventosTension/Interrupciones→EventosRed; etc.) |
| R__sp_vx_minado_accion.sql:76-80 | OBJECT_ID(N'dbo.'+QUOTENAME(@Tabla)) y llave por PK de sys.indexes | No (resuelve en ejecución) | La llave compuesta se arma por CONCAT_WS('|') en el orden de la PK; si cambia la PK (toma→inversor, mes→día) cambian las claves guardadas en MinadoFila |
| R__sp_vx_minado_accion.sql:118-132 | Lista de (tabla, columna fecha) en @bl: EventosTension.inicio/fin/resuelto_en, CambiosEstado.*, ProduccionLotes.*, ProduccionTramos.*, CalendarioLineas.*, IntervencionesMantenimiento.*, ProduccionLoteFechas.*, ProduccionLoteCierre.cerrado_en, ProduccionLoteMes.calculado_en, ProduccionLoteEquipo.sellado_en, ProgramasMensuales.*, CargasOrdenesMant.*, EventosInversor.*, AvisosLecturasSinIdentificar.*, PaquetesAdquisicion.received_time | No | Nombres de columna también deben revisarse (received_time en Paquetes, etc.) |
| R__sp_vx_minado_accion.sql:140-180 | UPDATE/DELETE/SELECT dinámicos sobre dbo.[@Tabla] | No | Escritura dinámica sobre tablas inmutables (triggers TR_Prod*); al cambiar nombre falla en ejecución, no al compilar |
| R__sp_vx_restauracion_comparar.sql:45-55 | LecturasInversor5min, LecturasInversorExtra, LecturasNodo5min, EstadoRegistros, Mediciones (prefijo @pref = base temporal) | Parcial: catálogo solo ve ArchivosMensuales, CompilacionesMensuales, ResumenMensualNodo, ResumenMensualToma; no ve las 5 de lectura | LecturasInversorExtra y Mediciones eliminadas, EstadoRegistros→BloquesEstado, toma_num/nodo_num; falla en ejecución |
| R__sp_vx_espacio_obtener.sql:46,59 | Solo sys.dm_db_log_space_usage, sys.database_files | Falso positivo del catálogo (CompilacionesMensuales estática) | Sin cambio |
| R__fn_vx_minado_filas.sql:20-64 | Literales N'ProduccionLotes', N'ProduccionTramos', …, N'LecturasMedidorEnergia' como valor Tabla de 14 filas | Sí las tablas (dependencia estática), no los literales | Los literales alimentan MinadoFila.Tabla y la lista blanca de minado_accion; deben cambiar a la vez que los nombres |
| R__sp_vx_minado_revisar.sql:106-496 | ~30 literales N'SesionesMarcha', N'Paros', N'InterrupcionesEnergiaRed', N'EventosTension', N'ProduccionLotes', N'ProduccionTramos', N'CalendarioLineas', N'IntervencionesMantenimiento', N'ProgramasMensuales', N'EventosInversor', N'AvisosLecturasSinIdentificar' en JOIN f.Tabla = … | Sí las tablas (JOIN estático), no los literales | Cada regla de verificación casa por nombre de tabla en texto; una tabla renombrada hace que la regla no encuentre filas (falla silenciosa, 0 errores) |
| R__sp_vx_minado_indexar.sql | PaquetesAdquisicion, RegistrosOriginales (estáticas) | Sí | Paquetes fusiona ambas |
| R__sp_vx_retencion_umbral_guardar.sql:50 | OBJECT_ID('dbo.ParametrosHistorial','U') | No | Existe-o-no: tras fusionar en Parametros devuelve NULL y se omite la auditoría de cambios sin error |
| R__sp_vx_auditoria_listar, caja_*, equipo_guardar, linea_guardar, toma_configurar, usuario_guardar, rol_guardar, permisos_pestana_guardar, parametro_guardar, produccion_config_cambiar, opcion_captura_cambiar, formato_guardar, lote_siguiente_elegir, lotes_vencer, medidor_lectura_registrar, evento_inversor_clasificar, cambio_estado_clasificar, revision_confirmar, inversor_registrar, inversor_asignar_toma, retencion_umbral_guardar | Texto de entidad en Auditoria (p. ej. 'Equipos', 'Lineas', 'Tomas', 'CajasInversores', 'CambiosEstado', 'LecturasMedidorEnergia', 'ProduccionLotes') | No (no es dependencia; es dato) | No rompe la compilación; cambia el valor de Auditoria.entidad y filtros del listado/auditoría. Decidir si se renombra el valor o se conserva histórico |

Otros EXEC encontrados son llamadas normales (sp_getapplock, sp_vx_actor_*_verificar, sp_vx_planta_auditar) sin nombre de tabla. Los objetos con SQL dinámico según el catálogo (OBJETOS_CON_SQL_DINAMICO) son 4: compilacion_mensual, espacio_obtener, minado_accion, restauracion_comparar; la búsqueda añade el patrón de literales en fn_vx_minado_filas y sp_vx_minado_revisar y la comprobación OBJECT_ID de retencion_umbral_guardar.

### 4. Funciones del administrador afectadas (lado base)

#### Parámetros (ConfiguracionSistema / ConfiguracionCalculo / ParametrosHistorial / Umbrales)

| Objeto | Tipo | Tablas | Esfuerzo | Vista puente | ¿Se rompe? |
|---|---|---|---|---|---|
| sp_vx_parametro_guardar | proc | ConfiguracionCalculo, ConfiguracionSistema, Equipos, Inversores, Lineas, Nodos (+4 más, 10 en total) | alto | no | Se rompe. Escribe en ConfiguracionSistema, ConfiguracionCalculo y ParametrosHistorial (3 → Parametros) y calcula el alcance con guids de 7 entidades. |
| sp_vx_opcion_captura_cambiar | proc | Auditoria, ConfiguracionSistema | alto | no | Sí |
| sp_vx_opcion_captura_leer | proc | ConfiguracionSistema, ParametrosHistorial | alto | parcial | Sí |
| sp_vx_produccion_config_cambiar | proc | ConfiguracionSistema, ParametrosHistorial | alto | no | Sí |
| sp_vx_produccion_config_leer | proc | ConfiguracionSistema, Usuarios | alto | parcial | Sí |
| sp_vx_retencion_umbral_guardar | proc | ConfiguracionSistema, ParametrosHistorial | alto | no | Sí |
| sp_vx_umbral_inversor_guardar | proc | Inversores, ModelosInversor, UmbralesInversor, Variables | medio | no | Sí |
| fn_vx_parametro | función | ConfiguracionCalculo, ConfiguracionSistema, ParametrosHistorial | alto | parcial | Se rompe. Lee las 3 tablas; todo proc de cálculo la llama. Mantener firma y devolver desde Parametros. |
| fn_vx_modo_demo | función | ConfiguracionSistema | alto | parcial | Se rompe poco: solo cambia la tabla de origen. |
| fn_vx_umbral | función | ConfiguracionVariables, Inversores, UmbralesInversor | alto | parcial | Sí |
| fn_vx_estados_parametros | función | ConfiguracionVariables, EventosPostura, IntervencionesMantenimiento, ParametrosHistorial, UmbralesInversor | alto | parcial | Sí |
| sp_vx_catalogo_valor_guardar | proc | CatalogosValores | bajo | sí | Solo renombre |
| sp_vx_codigo_falla_guardar | proc | CodigosFallaInversor, ModelosInversor | bajo | sí | Solo renombre |
| sp_vx_modelo_inversor_guardar | proc | ModelosInversor | bajo | sí | No |
| sp_vx_mapa_registros_guardar | proc | MapaRegistrosInversor, ModelosInversor, Variables | medio | no | Sí |
| TR_ParamHist_no_borrar | trigger | ParametrosHistorial | alto | no | Sí |
| TR_UmbInv_no_borrar | trigger | UmbralesInversor | medio | no | Sí |

#### Permisos y acceso (Roles / Permisos / PermisosPestana / Usuarios / AuditoriaAcciones)

| Objeto | Tipo | Tablas | Esfuerzo | Vista puente | ¿Se rompe? |
|---|---|---|---|---|---|
| sp_vx_rol_guardar | proc | Roles | bajo | sí | No |
| sp_vx_permisos_pestana_guardar | proc | CatalogosValores, PermisosPestana, Roles, UsuarioRoles, Usuarios | alto | no | Se rompe. PermisosPestana, RolPermisos y Permisos → una Permisos (rol o usuario, pestaña o acción, sección, nivel). Lógica nueva. |
| sp_vx_permisos_pestana_listar | proc | CatalogosValores, PermisosPestana, Roles, UsuarioRoles, Usuarios | alto | parcial | Se rompe. Misma fusión. |
| sp_vx_usuario_crear | proc | Auditoria, Roles, UsuarioRoles, Usuarios | bajo | sí | No |
| sp_vx_usuario_guardar | proc | Auditoria, Roles, UsuarioRoles, Usuarios | bajo | sí | No |
| sp_vx_usuario_area_asignar | proc | Areas, UsuarioAreas, Usuarios | alto | no | Se rompe. UsuarioAreas no figura en el esquema nuevo (sin destino claro; sección en Permisos). |
| sp_vx_personal_guardar | proc | CatalogosValores, Personal, Usuarios | alto | no | Se rompe. Personal se absorbe en Usuarios (puede_entrar, rol_personal, especialidad). |
| sp_vx_password_cambiar | proc | Auditoria, Usuarios | bajo | sí | No |
| sp_vx_password_restablecer_admin | proc | Auditoria, Roles, UsuarioRoles, Usuarios | bajo | sí | No |
| sp_vx_login_obtener_usuario | proc | Auditoria, Roles, UsuarioRoles, Usuarios | bajo | sí | No |
| sp_vx_login_registrar_resultado | proc | Auditoria, Usuarios | bajo | sí | No |
| sp_vx_actor_admin_verificar | proc | Auditoria, Roles, UsuarioRoles, Usuarios | bajo | sí | No |
| sp_vx_actor_mantenimiento_verificar | proc | Auditoria, Roles, UsuarioRoles, Usuarios | bajo | sí | No |
| sp_vx_actor_produccion_verificar | proc | Auditoria, Roles, UsuarioRoles, Usuarios | bajo | sí | No |
| sp_vx_planta_auditar | proc | Auditoria | bajo | sí | No |
| sp_vx_auditoria_listar | proc | Auditoria, CajasInversores, CambiosEstado, Tomas · vistas: EquiposCero | alto | parcial | Sí |
| TR_Auditoria_clasificar | trigger | Auditoria, AuditoriaAcciones | alto | no | Sí |
| sp_vx_modificar_medicion_demo | proc | Auditoria, Mediciones, MedicionesModificacion, Permisos, RolPermisos, UsuarioRoles | alto | no | Se rompe. Mediciones y MedicionesModificacion se eliminan; la edición de lecturas demo debe pasar a LecturasInversor5min. |
| sp_vx_restablecer_demo | proc | AutorizacionesOperacion, ContadoresCicloMotor, IntervencionesMantenimiento, Mediciones, MedicionesModificacion, ResultadosIndividuales (+4 más, 10 en total) | alto | no | Se rompe. Borra tablas eliminadas y fusionadas. |

#### Corrección de datos y catálogos (minado, clasificar, revisar)

| Objeto | Tipo | Tablas | Esfuerzo | Vista puente | ¿Se rompe? |
|---|---|---|---|---|---|
| sp_vx_minado_accion | proc | AvisosLecturasSinIdentificar, EventosTension, InterrupcionesEnergiaRed, Paros, SesionesMarcha (+3 más, 8 en total) | alto | no | Se rompe. Lista blanca por nombre de tabla; la corrección de datos desde la pestaña del administrador depende de ella. |
| sp_vx_minado_revisar | proc | AvisosLecturasSinIdentificar, CalendarioLineas, Equipos, EventosInversor, EventosTension, InterrupcionesEnergiaRed (+14 más, 20 en total) | alto | no | Falla silenciosa. Los literales de Tabla no casan y las reglas reportan 0 errores. |
| sp_vx_minado_indexar | proc | MinadoCorrida, MinadoFila, PaquetesAdquisicion, RegistrosOriginales | alto | no | Sí |
| fn_vx_minado_filas | función | AvisosLecturasSinIdentificar, CalendarioLineas, CambiosEstado, CargasOrdenesMant, EventosInversor, EventosTension (+12 más, 18 en total) | alto | no | Sí |
| sp_vx_cambio_estado_clasificar | proc | CambiosEstado, CatalogosValores, CausasParo, Equipos, Paros | medio | no | Sí |
| sp_vx_paro_clasificar | proc | CambiosEstado, CatalogosValores, CausasParo, Equipos, InterrupcionesEnergiaRed, Paros | alto | no | Sí |
| sp_vx_evento_inversor_clasificar | proc | CatalogosValores, EventosInversor | alto | no | Sí |
| sp_vx_interrupcion_resolver | proc | CausasParo, EventosTension, InterrupcionesEnergiaRed | alto | no | Sí |
| sp_vx_sesion_resolver | proc | AsignacionSondaCero, CausasParo, CompilacionesMensuales, Equipos, LecturasInversor5min, SesionesMarcha · vistas: EquiposCero | alto | no | Sí |
| sp_vx_huerfanas_reatribuir | proc | AsignacionSondaCero, AvisosLecturasSinIdentificar, Equipos, EventosInversor, SesionesMarcha, Tomas (+1 más, 7 en total) | alto | no | Sí |
| sp_vx_revision_confirmar | proc | CambiosEstado, Equipos | medio | no | Sí |
| sp_vx_orden_clasificar | proc | Auditoria, CargasOrdenesMant, IntervencionesMantenimiento, Roles, UsuarioRoles | medio | no | Sí |
| sp_vx_programa_modificar | proc | ArchivosMensuales, Lineas, ProduccionLoteConsecutivo, ProduccionLoteFechas, ProduccionLotes, ProgramaMensualHistorial (+4 más, 10 en total) | alto | no | Sí |
| sp_vx_produccion_m2_guardar | proc | ProduccionLotes, ProduccionTramoM2, ProduccionTramos | alto | no | Sí |
| sp_vx_produccion_horas_confirmar | proc | CajasInversores, Equipos, ProduccionLotes, ProduccionTramoCajas, ProduccionTramos, TiposEquipo (+3 más, 9 en total) | alto | no | Sí |
| sp_vx_medidor_lectura_registrar | proc | LecturasMedidorEnergia, MedidoresEnergia | alto | no | Sí |
| sp_vx_causa_paro_guardar | proc | CausasParo | bajo | sí | No |
| sp_vx_tipo_equipo_guardar | proc | TiposEquipo | medio | no | Sí |
| sp_vx_funcion_motor_guardar | proc | FuncionesMotor, TiposEquipo | medio | no | Sí |
| sp_vx_perfil_equipo_guardar | proc | FuncionesMotor, PerfilesEquipo, PerfilesEquipoFuncion, TiposEquipo | alto | no | Sí |
| sp_vx_tipo_componente_guardar | proc | PerfilesEquipo, TiposComponente, TiposEquipo | alto | no | Sí |
| sp_vx_repuesto_guardar | proc | PerfilesEquipo, Repuestos, TiposComponente, TiposEquipo | alto | no | Sí |
| sp_vx_componente_guardar | proc | Componentes, EquipoComponenteHistorial, Equipos, TiposComponente | alto | no | Sí |
| sp_vx_producto_guardar | proc | ProduccionProductos | bajo | sí | No |
| sp_vx_formato_guardar | proc | CapacidadLineaFormato, ProduccionFormatos, ProduccionLotes | medio | no | Sí |
| sp_vx_tarifa_energia_guardar | proc | CatalogosValores, Plantas, TarifasEnergia | alto | no | Sí |
| sp_vx_costo_unitario_guardar | proc | CatalogosValores, CostosUnitarios, Plantas | medio | no | Sí |

Observación: la corrección de datos desde la pestaña del administrador (minado_accion, revisar, clasificar) toca tablas con triggers de inalterable; esos triggers se conservan apagados por el interruptor de modo demo (dec. 115), así que hay que recrearlos sobre las tablas nuevas (HistorialPlanes, EventosRed, Eventos, Parametros) con la misma lógica.

### 5. Totales

Objetos: 235 (proc 153, vista 19, trigger 39, función 24).

| Dominio | Total | Bajo (sin cambio + renombre) | Medio | Alto | Sin cambio |
|---|---|---|---|---|---|
| Lecturas | 12 | 0 | 1 | 11 | 0 |
| Planta | 46 | 2 | 19 | 25 | 2 |
| Equipos | 45 | 1 | 9 | 35 | 1 |
| Eventos | 34 | 1 | 5 | 28 | 1 |
| Producción | 34 | 6 | 10 | 18 | 4 |
| Mantenimiento | 14 | 0 | 8 | 6 | 0 |
| Energía y Retención | 24 | 3 | 3 | 18 | 3 |
| Seguridad y Configuración | 22 | 11 | 1 | 10 | 9 |
| Minado | 4 | 0 | 0 | 4 | 0 |
| **Total** | 235 | 24 | 56 | 155 | 20 |

Vista puente (excluidas las 19 vistas, que son la propia vista): sí 21, parcial 33, no 162 (incluye 39 triggers, que siempre se recrean).

Por tipo de esfuerzo en procedimientos solamente: bajo 20, alto 101, medio 32.

Procedimientos de esfuerzo alto: 101. Coincide con el orden de magnitud de ANALISIS (~100 de 153 reescritos), aunque aquí «alto» incluye los que solo pierden una tabla absorbida 1:1 (Tomas→Inversores, Nodos→Cajas, Lineas→Sistemas no cuenta como absorbida).

### 6. Cinco riesgos mayores

1. Cambio de llave guid→num en ~12 entidades (planta, sección, línea→sistema, caja, toma→inversor, equipo, motor, sonda, variable, tipo de equipo). Afecta FKs en ~70 tablas y las firmas de procs que el backend llama con guid; las vistas puente no resuelven comparaciones guid contra num.
2. Fusión Tomas/TomaPresencia/Nodos/Dispositivos/AsignacionNodoCaja en Inversores y Cajas: ~60 objetos las usan; AsignacionNodoCaja queda sin destino y se pierde el historial ESP32↔caja.
3. Eliminación de Mediciones (16 objetos), ResultadosIndividuales y LecturasInversorExtra: sp_vx_captura_lote_recibir, cambios_estado_detectar, equipos_listar, purga, restablecer_demo y la serie de variables dependen de ellas.
4. SQL dinámico y literales de tabla (minado_accion, minado_revisar, fn_vx_minado_filas, restauracion_comparar, compilacion_mensual): fallan en ejecución o, peor, en silencio (minado_revisar reporta 0 errores); el compilador no avisa.
5. Fusión de configuración y permisos (3→Parametros, 3→Permisos, Personal→Usuarios) e historiales (8→2, eventos 4→2): reescritura de lógica del administrador y de triggers de inalterable (HistorialPlanes, Eventos, EventosRed); además EstadoTramos, AutorizacionesOperacion, AvisosLecturasSinIdentificar y CompilacionesMensuales no tienen destino definido.

---

# Parte B · Backend y pantallas del administrador

Solo lectura. Base: `apps/backend/src` (≈ 70 rutas en 14 routers, 22 dominios) y `apps/frontend/src/modules/{admin,c3/admin,consola}`.
Rutas en `src/` = `domains/<dominio>/<archivo>`. «Vista puente» = vista en la base con el nombre/forma vieja sobre la tabla nueva.

### Mapa vieja → nueva (resumen de lo que el código toca)
Absorbidas o renombradas que el backend usa hoy: `Lineas→Sistemas`, `Areas→Secciones`, `Lugares→Ubicaciones`, `TramosLinea→Tramos`, `CajasInversores→Cajas`,
`Tomas→Inversores` (toma→inversor_num), `Nodos`+`Dispositivos`+`AsignacionNodoCaja`→columnas de `Cajas` (mac, clave_hash), `PerfilesEquipo(+Funcion)→TiposEquipo/FuncionesMotor`,
`TiposComponente→Repuestos`, `Personal→Usuarios`, `CatalogosValores/AuditoriaAcciones→Catalogos`, `ConfiguracionSistema/Calculo/ParametrosHistorial→Parametros`,
`Permisos/RolPermisos/PermisosPestana→Permisos`, `CodigosFallaInversor→CodigosFalla`, `UmbralesInversor→Umbrales`, `TarifasEnergia→CostosUnitarios`,
`IntervencionesMantenimiento→Intervenciones`, `ResumenMensual*→ResumenDiarioEquipo/Caja`, `Compilaciones/ArchivosMensuales/CopiasArchivoMensual→ArchivosDetalle`,
`CalendarioLineas→CalendarioSistemas`, `CapacidadLineaFormato→CapacidadFormato`, `EventosInversor/EventosPostura/EventosTension/InterrupcionesEnergiaRed→Eventos/EventosRed`,
`AsignacionSondaCero/EquipoMotorHistorial/EquipoRolHistorial/EquipoComponenteHistorial/AsignacionBalizaEquipo/TomaInversorHistorial/UbicacionesActivo→AsignacionesEquipo/MovimientosEquipo`,
`LecturasInversor5min`/`LecturasNodo5min` se rehacen (PK instante+inversor_num; nodo→caja_num), `LecturasPiezasNodo→LecturasNodo5min.piezas_contador`,
`Mediciones`, `RegistrosOriginales/PaquetesAdquisicion→Paquetes`, `AvisosLecturasSinIdentificar` sin destino claro, `ProduccionTramos` sin destino claro (¿CorridasLote?).
Llaves guid hoy (catalogo.txt): Plantas, Areas, Lineas, CajasInversores, Tomas, Nodos, Dispositivos, Inversores, Equipos, Motores, Sondas, TiposEquipo, PerfilesEquipo, Variables, Roles, Permisos, Usuarios, CambiosEstado, IntervencionesMantenimiento.
Ya numéricas hoy: Lugares, ProduccionLotes/Tramos, Paros, SesionesMarcha, EventosInversor, Balizas, Componentes, Repuestos, Personal, MedidoresEnergia, CatalogosValores, ModelosInversor.
Nota: la base ya tiene columnas paralelas `planta_num, linea_num, caja_num, equipo_num, tipo_equipo_num, nodo_num`: el código mezcla guid y número (p. ej. `Lineas.linea_num AS id`, `JOIN ... ON t.tipo_equipo_num`), lo que facilita el salto pero obliga a revisar cada JOIN.

Leyenda Cambio: R = renombre/absorción de tabla · G = guid→número (tipo/validación) · W = escribe en tabla · SP = depende de reescritura del sp_vx_.

### 1. Rutas por dominio

#### Lecturas
| Ruta | Archivo | sp/tablas | Cambio | Esfuerzo | Vista puente | Nota |
|---|---|---|---|---|---|---|
| POST /api/captura/lotes | captura/captura.repository.ts:6,59-77 | sp_vx_captura_lote_recibir, sp_vx_dispositivo_credencial | SP · R (Dispositivos→Cajas.clave_hash, PaquetesAdquisicion→Paquetes) | Medio | Parcial (el SP se reescribe; el backend solo cambia nombre/parámetros) | Contrato del firmware (mac/clave) no cambia; el ESP32 sigue identificando por mac |
| GET /api/series, GET /api/dashboard/resumen | series/series.repository.ts:65-208 | Equipos, TiposEquipo, vw_EquipoLugarVigente, vw_NodoEquiposVigente, Inversores, FuncionesMotor, LecturasInversor, LecturasNodo, EventosInversor, UmbralesInversor, ConfiguracionVariables, Variables, ConfiguracionSistema, SesionesMarcha, IntervencionesMantenimiento, AsignacionSondaCero, Sondas, ProduccionLotes | R×14 · G (`sql.UniqueIdentifier` equipoId L84,184,200; `cero.equipo_id` en series.service.ts:78,232-237) | Alto | Parcial (lecturas/vistas sí; los parámetros guid y filas con equipo_id string no) | Mayor consumidor de LecturasInversor/Nodo (PK nueva) y de vistas vw_* que hay que recrear |
| GET /api/equipos/:codigo/mediciones y /:codigo/resumen, /bateria, /bloques | equipos/equipos.controller.ts:116-153, equipos.service.ts:91-447, lecturasPrueba.ts:46-74 | sp_vx_equipos_listar, sp_vx_resumen_estados, sp_vx_tendencia_variable; SQL: EquiposCero, Areas, Mediciones, Variables, Dispositivos, ConfiguracionSistema | R · SP · `Mediciones` desaparece (ANALISIS §5: repuntar a LecturasInversor5min primero) | Alto | Parcial (EquiposCero/Areas sí; Mediciones no existe) | lecturasPrueba.ts es de prueba (¿se elimina?) |
| GET /api/red/c3 | red/red.repository.ts:20-72 | Nodos, AsignacionNodoCaja, CajasInversores, Lineas, LecturasNodo, PuntosAcceso, CatalogosValores, Balizas, Lugares, InterrupcionesEnergiaRed | R×10 (Nodos→Cajas, nodo→caja_num) | Alto | Parcial (lectura; Nodos+AsignacionNodoCaja→Cajas exige vista con join) | red.types.ts:… contratos con nodo_num |
| GET /api/energia/c3 | energia/energia.repository.ts:6-156 | fn_vx_energia_linea, fn_vx_conexion_en, Lineas, Equipos, TiposEquipo, LecturasInversor, Tomas, CajasInversores, CalendarioLineas, ProduccionLotes, TarifasEnergia, PreciosProducto, MedidoresEnergia, LecturasMedidorEnergia, vw_CostoOportunidad, IntervencionesMantenimiento, IntervencionRepuestos, PreciosRepuesto, CostosUnitarios | R×15 · SP (fn_) | Alto | Parcial | Archivo con más tablas distintas; TarifasEnergia→CostosUnitarios cambia JOIN y filtro de vigencia |
| GET /api/periodo/momento | periodo/periodo.repository.ts:9-123 | fn_vx_conexion_en, Lineas, CalendarioLineas, CajasInversores, LecturasInversor, ProduccionLotes; `ES_GUID` L50 y `sql.UniqueIdentifier` L105,123 (ref de línea) | R · G | Medio | No (valida/envía guid de línea) | La ref de línea pasa a `sistema` numérico: cambiar regex y tipo mssql |

#### Planta
| Ruta | Archivo | sp/tablas | Cambio | Esfuerzo | Vista puente | Nota |
|---|---|---|---|---|---|---|
| GET /api/arbol | arbol/arbol.repository.ts:33-75 | Lineas, TramosLinea, vw_NodoEquiposVigente, Nodos, Equipos, TiposEquipo, vw_EquipoLugarVigente, SesionesMarcha, LecturasNodo, ProduccionLotes | R×10 | Medio | Sí (solo lectura; bastan vistas Lineas/TramosLinea/Nodos sobre Sistemas/Tramos/Cajas) | Lo más cercano a "solo vistas" |
| GET /api/admin/distribucion, /arbol | admin-planta/admin-planta.service.ts:86-91 | sp_vx_distribucion_obtener, sp_vx_arbol_obtener | SP | Medio | Sí si el SP se reescribe y conserva columnas | |
| GET/PATCH /api/admin/cajas/:codigo; POST …/activar, /desactivar | admin-planta.service.ts:99-138 | sp_vx_caja_detalle_obtener, sp_vx_caja_editar, sp_vx_caja_activar/desactivar | SP · W | Medio | No (escritura) | Ruta por `codigo` (texto): sin cambio de contrato |
| POST /api/admin/cajas/:codigo/nodo | admin-planta.service.ts:164 | sp_vx_nodo_asignar_caja | SP · R (AsignacionNodoCaja desaparece: mac pasa a ser columna de Cajas) | Medio | No | Cambia semántica: «asignar nodo» = escribir mac en Cajas |
| POST /api/admin/cajas/:codigo/tomas; POST …/tomas/:numero/inversor | admin-planta.service.ts:182,207 | sp_vx_toma_configurar, sp_vx_inversor_asignar_toma | SP · R (Tomas→Inversores; `:numero`=posicion_en_caja) | Alto | No | toma_id guid desaparece; la URL por `numero` sobrevive |
| GET/POST /api/admin/nodos, GET /nodos/:mac/historial, POST /nodos/:mac/retirar | admin-planta.service.ts:105-172 | sp_vx_nodos_listar, sp_vx_nodo_registrar_editar, sp_vx_nodo_historial, sp_vx_nodo_retirar_caja | SP · R (Nodos/Dispositivos absorbidos en Cajas) | Alto | No | Rutas por MAC (texto), pero el recurso «nodo» deja de existir como tabla |
| POST /api/admin/inversores | admin-planta.service.ts:190 | sp_vx_inversor_registrar | SP · G (Inversores guid→inversor_num) | Medio | No | |
| Actor (todas las escrituras admin) | admin-planta/admin-planta.db.ts:77 | `actor_id sql.UniqueIdentifier` | Sin cambio si Usuarios conserva guid (decisión pendiente) | Bajo | — | Ver riesgo 3 |

#### Equipos
| Ruta | Archivo | sp/tablas | Cambio | Esfuerzo | Vista puente | Nota |
|---|---|---|---|---|---|---|
| GET /api/equipos, /:codigo | equipos/equipos.service.ts:63-96 | sp_vx_equipos_listar, EquiposCero, Areas | R · SP | Medio | Parcial | |
| GET /api/equipos/:cero/ficha | equipos/ficha.repository.ts:15,122-255 | Equipos, EquipoRolHistorial, EquipoMotorHistorial, Motores, FuncionesMotor, AsignacionSondaCero, Sondas, AsignacionBalizaEquipo, Balizas, vw_EquipoLugarVigente, UbicacionesActivo, Lugares, TomaInversorHistorial, Tomas, CajasInversores, LecturasInversor, vw_CicloEquipo, IntervencionesMantenimiento, EquipoComponenteHistorial, Componentes, TiposComponente, fn_vx_conexion_en | R×20 · G (`ES_GUID` L15, `sql.UniqueIdentifier` ref L130 y equipo_id L255) | Alto | No (valida/envía guid) | El mayor impacto de una sola ruta: 7 historiales → AsignacionesEquipo/MovimientosEquipo |
| POST /api/admin/ceros/:codigo/sonda, /sondas/:rom/{desasignar,baja,historial}, GET/POST /sondas, GET/PUT /opcion | admin-sondas/admin-sondas.service.ts:71-149 | sp_vx_sondas_listar/registrar/asignar/desasignar/baja/historial, sp_vx_opcion_captura_leer/cambiar | SP · R (AsignacionSondaCero→AsignacionesEquipo; Sondas.rom→huella_64) · actor guid L71 | Medio | No | Rutas por `rom` y `codigo`: sin guid; `rom` pasa a `huella_64` (renombre de campo en contrato) |
| GET /api/admin/modelos | admin-modelos/admin-modelos.repository.ts:16-26 | Inversores, ModelosInversor, MapaRegistrosInversor, Variables | R (Variables guid→variable_num) | Bajo | Sí | |

#### Eventos
| Ruta | Archivo | sp/tablas | Cambio | Esfuerzo | Vista puente | Nota |
|---|---|---|---|---|---|---|
| GET /api/bandeja, /caso/:id/serie | bandeja/bandeja.repository.ts:78-301, bandeja.service.ts:224-231 | fn_vx_conexion_en(_equipo); CambiosEstado, EventosInversor, CodigosFallaInversor, CatalogosValores, AvisosLecturasSinIdentificar, Paros, CausasParo, Equipos, Motores, EquipoMotorHistorial, EquipoRolHistorial, ProduccionLotes/Tramos, PreciosProducto, LecturasInversor, Tomas | R×17 · G (`ES_GUID` L224 + `TRY_CAST … UNIQUEIDENTIFIER` L205 para cambio_id; `sql.UniqueIdentifier` caja_id L284) | Alto | No | Clave de caso «CE:<cambio_id>»: si CambiosEstado cambia de PK hay que cambiar prefijos y regex (L231). AvisosLecturasSinIdentificar sin destino |
| GET /api/admin/cambios-estado, POST …/:id/clasificar | cambios-estado/cambios-estado.{controller,service}.ts:6,36-54 | sp_vx_cambios_estado_detectar/listar/clasificar, sp_vx_interrupciones_revisar, sp_vx_sesiones_revisar, sp_vx_paros_revisar | SP · G (`UUID` controller L6/L40; cambioId/actor UniqueIdentifier L36-37) | Medio | No | `:id` es guid de CambiosEstado |

#### Producción
| Ruta | Archivo | sp/tablas | Cambio | Esfuerzo | Vista puente | Nota |
|---|---|---|---|---|---|---|
| GET /api/produccion/c3, /c3/lote/:loteId | produccion/c3.repository.ts:52-160 | fn_vx_lote_equipo_mes, fn_vx_conexion_en; ProduccionTramos, ProduccionLotes/Productos/Formatos, ProduccionLoteMes (pasa a consulta), ProduccionLoteCierre, ProduccionTramoM2, CalendarioLineas, LecturasPiezasNodo, ProgramasMensuales, CompilacionesMensuales, ResumenMensualEquipo | R×10 | Alto | Parcial | ProduccionTramos→CorridasLote (sin confirmar); LoteMes→vista |
| GET/POST /api/produccion/lotes, /lotes/:id, /lotes/:id/accion, /programa(/validar), PUT /tramos/:id/m2, GET/PUT /config | produccion/produccion.service.ts:28-121, produccion.routes.ts:12 | sp_vx_produccion_* (lotes_listar, lote_detalle, programa_cargar, lote_accion, m2_guardar, config_leer/cambiar, horas_confirmar), sp_vx_actor_produccion_verificar | SP · R (ProduccionTramos→CorridasLote, `/tramos/:id/m2` cambia de recurso); actor guid L73-122 | Medio | No | Ids de lote/tramo son int: sin cambio de tipo; `/tramos/:id/m2` a revisar |

#### Mantenimiento
| Ruta | Archivo | sp/tablas | Cambio | Esfuerzo | Vista puente | Nota |
|---|---|---|---|---|---|---|
| GET /api/mantenimiento, /kpi | mantenimiento/mantenimiento.repository.ts:93-255 | fn_vx_conexion_en; Equipos, IntervencionesMantenimiento, LecturasInversor, PlanesMantenimiento, UbicacionesActivo, Lugares, Lineas, EquipoRolHistorial, CompilacionesMensuales, ResumenMensualEquipo, Repuestos, TiposComponente, IntervencionRepuestos, Personal, CatalogosValores, Paros, CausasParo, ParametrosHistorial | R×18 | Alto | Parcial (solo lectura; Personal→Usuarios y Parametros requieren vistas con join) | |
| POST /api/admin/tablas/:tabla/filas (planes, repuestos, personal) | admin-tablas (ver abajo) | sp_vx_plan_mantenimiento_guardar, sp_vx_repuesto_guardar, sp_vx_personal_guardar, sp_vx_tipo_componente_guardar, sp_vx_componente_guardar | SP · R | Medio | No | |

#### Energía y Retención
| Ruta | Archivo | sp/tablas | Cambio | Esfuerzo | Vista puente | Nota |
|---|---|---|---|---|---|---|
| GET /api/admin/espacio, PUT /espacio/umbral, GET /cierres, GET/POST /compilaciones(/:mes), GET …/lineas/:linea/{grafica.svg,datos.csv} | admin-espacio/admin-espacio.service.ts:103-321, csv.ts, grafica-svg.ts | sp_vx_espacio_obtener, sp_vx_compilaciones_listar, sp_vx_archivo_mensual_listar, sp_vx_retencion_umbral_guardar, sp_vx_compilacion_datos, sp_vx_grafica_guardar, sp_vx_compilacion_mensual, sp_vx_purga_ejecutar | SP · R (→ArchivosDetalle, ResumenDiario*, GraficasGuardadas) · actor guid L195 | Alto | No | `:linea` en la URL pasa a `sistema`; `ResumenMensual*` → diario (la forma del dato cambia, no solo el nombre) |
| (servicio) retención / archivo mensual | retencion/retencion.service.ts:35-271, retencion.db.ts, archivo-formato.ts | sp_vx_archivo_mensual_registrar, sp_vx_copia_archivo_registrar, sp_vx_restauracion_comparar, sp_vx_cierre_mes_archivar, sp_vx_purga_ejecutar; SQL: Tomas, CajasInversores, Lineas, LecturasInversor, LecturasInversorExtra | SP · R (LecturasInversorExtra desaparece) | Alto | No | archivo-formato.ts escribe `tabla;<nombre>;…`: los nombres de tabla quedan dentro de archivos con huella ya sellados (compatibilidad de restauración) |
| GET/POST/DELETE /api/graficas/(objetos,series,vistas) | graficas/graficas.repository.ts:4-51 | sp_vx_graficas_objetos/series/bandas/listar, sp_vx_grafica_vista_guardar/borrar | SP · `usuario_id` guid L37-52 | Medio | No | `objetos` devuelve ids de equipos/líneas: revisar graficas.types.ts:18 |

#### Seguridad y Configuración
| Ruta | Archivo | sp/tablas | Cambio | Esfuerzo | Vista puente | Nota |
|---|---|---|---|---|---|---|
| POST /api/identity/login, /password/cambiar, GET/POST /usuarios, /usuarios/:id/restablecer, GET /roles | identity/identity.repository.ts:99-204, usuarios.controller.ts:5-44 | sp_vx_login_obtener_usuario, _registrar_resultado, sp_vx_password_cambiar/restablecer_admin, sp_vx_usuario_crear; SQL: Usuarios, UsuarioRoles, Roles | R menor (Personal absorbida en Usuarios) · G solo si Usuarios cambia PK | Bajo si Usuarios/Roles conservan guid | Sí | `UUID` en usuarios.controller.ts:5,44; auth.types.ts:10 |
| GET /api/admin/roles, PUT /roles/:usuarioId | admin-roles/admin-roles.{repository,service}.ts:5-40, service:6,50 | sp_vx_permisos_pestana_listar/guardar; SQL: CatalogosValores, RolPermisos, Permisos, UsuarioRoles, Roles | SP · R (3 tablas de permisos→Permisos) · G (`UUID` L6/L50, `usuario_objetivo_id` L13,40) | Medio | No | |
| GET /api/admin/auditoria | auditoria/auditoria.service.ts:6-30 | sp_vx_auditoria_listar | Bajo (Auditoria se conserva; Catalogos absorbe AuditoriaAcciones) | Bajo | Sí | Auditoria.auditoria_id guid hoy |
| GET/POST /api/admin/parametros | admin-tablas/admin-tablas.repository.ts:88-111 | sp_vx_parametro_guardar; ParametrosHistorial, Usuarios | R (→Parametros) · usuario_id guid L111 | Medio | Parcial | Fusión de 3 tablas en una |

#### Minado (solo demo)
| Ruta | Archivo | sp/tablas | Cambio | Esfuerzo | Vista puente | Nota |
|---|---|---|---|---|---|---|
| GET /api/admin/minado/{resumen,errores,columnas-fecha}, POST /minado/errores/:errorId/accion, POST /minado/revisar | admin-minado/admin-minado.repository.ts:6-164 | sp_vx_minado_accion/revisar; SQL: MinadoError, MinadoChequeo, MinadoFila, MinadoCorrida, ProduccionTramos (L108) | R mínimo (las 4 tablas se conservan) · ProduccionTramos sin destino | Bajo–medio | Sí | `columnas-fecha` lee INFORMATION_SCHEMA/tablas de destino: las filas de minado apuntan a tablas por nombre |

#### Tabla genérica del administrador (cruza varios dominios)
| Ruta | Archivo | sp/tablas | Cambio | Esfuerzo | Vista puente | Nota |
|---|---|---|---|---|---|---|
| GET /api/admin/tablas, /:tabla, /:tabla/formulario; POST /:tabla/filas; PUT /:tabla/filas/:id | admin-tablas/{catalogo,controller,service,repository,formularios}.ts | ≈ 55 sp_vx_*_guardar (tablas.formularios.ts:43-661); lista blanca TAB_SEC (tablas.catalogo.ts, ≈ 60 tablas); 40 consultas de filas SQL_FILAS_EDITABLES (repository.ts:123-245) y 30 de opciones SQL_OPCIONES (L124-175); `ID_GUID` service.ts:12 | R de ~35 de las 60 tablas de la lista blanca; G (ver §2) | **Alto (el mayor bloque)** | No | Es una pantalla tipo «CRUD por catálogo»: todo cambio de esquema pasa por aquí. Tablas a quitar de TAB_SEC: TomaInversorHistorial, AsignacionSondaCero, EquipoMotorHistorial, EquipoRolHistorial, EquipoComponenteHistorial, AsignacionBalizaEquipo, TiposComponente, CalendarioLineas, CapacidadLineaFormato, TarifasEnergia… |

Rutas sin impacto: `GET /health` (app.ts:44).

### 2. Tipos, contratos y validaciones de guid que cambian

Tipos mssql `sql.UniqueIdentifier` (cambian a SmallInt/Int solo si la entidad cambia de PK; las de actor/usuario dependen de que Usuarios conserve guid):
- Equipo (cambia a equipo_num): series/series.repository.ts:84,184,200; equipos/ficha.repository.ts:130,255; series/series.service.ts:78,232,234,237 (`cero.equipo_id`).
- Línea→Sistema: periodo/periodo.repository.ts:105,123.
- Caja: bandeja/bandeja.repository.ts:284.
- CambiosEstado (cambio_id): cambios-estado/cambios-estado.service.ts:37; bandeja.repository.ts:205 (`TRY_CAST … UNIQUEIDENTIFIER`).
- Actor/usuario (sin cambio si Usuarios sigue guid): admin-espacio.service.ts:195; admin-planta.db.ts:77; admin-sondas.service.ts:71; admin-roles.repository.ts:13,40; admin-tablas.repository.ts:111; cambios-estado.service.ts:36; graficas.repository.ts:37,42,52; identity.repository.ts:107,132,145,156,157,168; produccion.service.ts:73,85,105,122; retencion.service.ts:121,152,262.

Regex/validaciones de uuid:
- admin-roles/admin-roles.service.ts:6,50 (usuario) · cambios-estado/cambios-estado.controller.ts:6,40 (cambio_id) · identity/usuarios.controller.ts:5,44 (usuario)
- bandeja/bandeja.service.ts:224,231 (cambio_id) · equipos/ficha.repository.ts:15,129 (equipo ref) · periodo/periodo.repository.ts:50,104 (línea ref)
- admin-tablas/admin-tablas.service.ts:12 (`ID_GUID`: Areas, Nodos, TiposEquipo, PerfilesEquipo, Motores, Inversores, Sondas, Equipos, Roles, Usuarios), :191 (`String` vs `Number` del id), :254-255 (GUID/regex numérica del `:id`)
- admin-tablas/tablas.formularios.ts:8 (tipo `guid` del formulario), :63,83,84,422,542,551,563,575,583,584 (campos `sql:'guid'`: planta_id, linea_id, area_id, inversor_id, usuario_id, perfil_id, equipo_id), :670 (regex GUID), :679 (`sql.UniqueIdentifier()`), :727 (validación)
- admin-tablas/admin-tablas.repository.ts:124-168 (opciones con `CAST(... AS VARCHAR(36))` para lineas, equipos_guid, perfiles_id, nodos…)
- admin-tablas/admin-tablas.types.ts:18,104 (`FilaEditable.id: number | string`, «string = PK GUID»)

Contratos en `src/contracts` (frontend/back): bandeja.types.ts:44 (clave «CE:<cambio_id>»), energia.types.ts, graficas.types.ts:18, mantenimiento.types.ts, produccion/c3.types.ts:15, red/red.types.ts (nodo_num/caja). Tipos TS que cambian: ids de equipo/línea/caja/toma que viajan como string.

### 3. Pantallas del administrador

| Pantalla | Archivo | Endpoints | Función | Qué se rompe | Esfuerzo |
|---|---|---|---|---|---|
| Parámetros (vigencias) | c3/admin/Parametros.tsx (123 l.), adminC3.service.ts:129-131 | GET/POST /api/admin/parametros | Parámetros (configuración, cálculo, umbrales) | Origen de datos cambia a `Parametros`; el contrato (clave, valor, desde) no varía si el SP conserva las columnas. `key={f.id}` | Bajo |
| Tablas (catálogo CRUD) | c3/admin/Tablas.tsx (278), EditorTabla.tsx (143), adminC3.service.ts:122-138 | GET /tablas, /tablas/:t, /tablas/:t/formulario, POST/PUT /tablas/:t/filas(/:id) | Datos (catálogos, equipos, cajas, inversores, precios) | Lista de tablas (TAB_SEC) dinámica desde el backend: menos tablas visibles, pero textos «Qué guarda» y sectores a reescribir. `id: number \| string` en 3 sitios (service:137, Tablas:119,160, EditorTabla:26,75): al pasar todo a número, `string` desaparece; selects con `valor` guid pasan a numérico; formularios `soloAlAgregar` de equipo/perfil | Alto |
| Umbrales (inversor) | admin vía Tablas (UmbralesInversor, H) + `lista('inversor_id', …, 'guid')` formularios.ts:422 | POST /tablas/UmbralesInversor/filas | Parámetros (umbrales) | Selector de inversor guid→inversor_num; tabla renombrada Umbrales | Medio |
| Modelos de inversor | c3/admin/Modelos.tsx (79) | GET /api/admin/modelos | Datos (catálogo) | `modeloInversorId`, `mapaId` ya numéricos; solo Variables guid→num en mapa | Bajo |
| Usuarios | c3/admin/Usuarios.tsx (51), admin/UsersRolesPage.tsx (312), admin/usuarios.service.ts | GET/POST /api/identity/usuarios, /roles, POST /usuarios/:id/restablecer | Permisos | `usuarioId: string` en service (:48) y Roles.tsx; no cambia si Usuarios sigue guid. Personal se fusiona: aparecen campos puede_entrar, rol_personal, especialidad | Bajo–medio |
| Roles / permisos por pestaña | c3/admin/Roles.tsx (94) | GET /api/admin/roles, PUT /api/admin/roles/:usuarioId | Permisos | `usuarioId` en URL y estado (guid); matriz pestaña/nivel pasa a `Permisos` | Bajo |
| Auditoría | consola/registro/registro.service.ts:82 | GET /api/admin/auditoria | Permisos (auditoría) | Sin cambio si Auditoria se conserva (ya tiene forma) | Bajo |
| Espacio y retención / Cierres | c3/admin/EspacioAdmin.tsx, Cierres.tsx; consola/espacio/* (espacio.service.ts:67-87) | GET /espacio, PUT /espacio/umbral, GET /cierres, GET/POST /compilaciones(/:mes), GET …/lineas/:linea/{grafica.svg,datos.csv} | Datos (retención) | `:linea` en URL (código L1…) debe aceptar sistema; el backend arma el CSV/SVG desde ResumenDiario | Medio |
| Árbol (ArbolAdmin) | c3/admin/ArbolAdmin.tsx (85), consola/caja/Arbol.tsx | GET /api/arbol | Datos (equipos/cajas/inversores) | Solo lectura; tipos TS con ids por código: bajo | Bajo |
| Consola · distribución, cajas, tomas, nodos, sondas | consola/planta.service.ts:14-31, consola/consola.service.ts:17, distribucion/*, caja/*, dialogos/*, adminApi.ts | GET /distribucion, /cajas/:codigo, PATCH /cajas/:codigo, POST /cajas/:codigo/{activar,desactivar,nodo,tomas,tomas/:n/inversor}, /nodos, /sondas, /ceros/:codigo/sonda | Datos (equipos/cajas/inversores) | Rutas por código/mac/rom: URLs no cambian. Se rompen los DTO: `nodo` (deja de ser entidad), `toma`→`inversor`, `rom`→`huella_64`, `linea`→`sistema` en tipos y diálogos (DialogoInversor, DialogoEditarCaja, TrasladarSonda, MarcaToma, LineaDesk/LineaMovil) | Alto |
| Cambios de estado (Bandeja admin) | consola/cambios/CambiosEstadoPage.tsx, cambiosEstado.service.ts:69-74 | GET /api/admin/cambios-estado, POST /:id/clasificar | Datos (correcciones) | `:id` guid; DialogoClasificar; renombre CambiosEstado→CambiosEstado (se conserva) | Bajo |
| Minado (errores) | admin/ErroresMinadoPage.tsx (576), minado.service.ts:48 | /api/admin/minado/* | Datos (minado) | Solo si cambian tablas destino y columnas-fecha; ids de error ya numéricos | Bajo |
| Producción (admin) | consola/produccion/produccion.service.ts:159-189 | /api/produccion/{lotes,programa,tramos/:id/m2,config} | Datos + parámetros (AjustesProduccion) | `tramoId`/`tramo_numero` si ProduccionTramos→CorridasLote | Medio |

### 4. SQL dinámico y plantillas con nombre de tabla
- admin-tablas/admin-tablas.repository.ts:63 — `SET @q = N'SELECT TOP (' + … + N') ' + @cols + N' FROM dbo.' + QUOTENAME(@tabla) + N' ORDER BY ' + @orden;` (lectura genérica de cualquier tabla de la lista blanca; hay que validar el nombre contra la lista nueva; columnas desde INFORMATION_SCHEMA L32-61).
- admin-tablas/admin-tablas.repository.ts:123-175 — objeto `SQL_OPCIONES` (≈ 30 SELECT de listas, con `CAST(... AS VARCHAR(36))` sobre llaves guid) y L176+ `SQL_FILAS_EDITABLES` (≈ 40 SELECT, uno por tabla editable, hasta L245+): nombres de tabla por plantilla de objeto indexado por nombre de tabla.
- admin-tablas/admin-tablas.repository.ts:178-182 — `cat:NOMBRE` arma `... FROM dbo.CatalogosValores WHERE catalogo = @catalogo` (cambia a Catalogos).
- admin-tablas/admin-tablas.repository.ts:~127,245 — consultas de MedidoresEnergia y de CodigosFallaInversor (hardcodeadas con CAST guid a texto).
- admin-tablas/tablas.catalogo.ts:11-… — `TAB_SEC`: lista blanca por nombre de tabla (≈ 60) que alimenta el SQL anterior.
- admin-tablas/tablas.formularios.ts:43-661 — nombre del procedimiento por tabla (≈ 55 `sp_vx_*_guardar`) y tipos por texto `'guid'|'int'|…` (L8,679).
- bandeja/bandeja.repository.ts:109 — `` `… ) u${orden ? ' ORDER BY ' + orden : ''}) f` `` (ORDER BY por concatenación, `orden` interno) y L205-208 (mapa origen→cláusula con `TRY_CAST` por tipo de llave).
- red/red.repository.ts:62 — concatenación solo de literales (`'ND-' + CAST(n.nodo_num …)`): sin riesgo de inyección, sí de nombre de columna.
- No hay `${}` con SQL en el resto del backend; todo lo demás es SQL estático con parámetros.

### 5. Totales

Conteo (≈ 70 rutas; 61 ligadas a base). Esfuerzo por ruta/ bloque:
| Dominio | Rutas | Bajo | Medio | Alto |
|---|---|---|---|---|
| Lecturas (captura, series, equipos-lecturas, red, energía, periodo) | 14 | 0 | 2 | 4 (series, equipos-mediciones, red, energía) |
| Planta (arbol, planta admin) | 17 | 1 | 4 | 2 |
| Equipos (equipos, ficha, sondas, modelos) | 17 | 1 | 2 | 1 |
| Eventos (bandeja, cambios-estado) | 4 | 0 | 1 | 1 |
| Producción | 10 | 0 | 1 | 1 |
| Mantenimiento | 2 (+filas vía admin-tablas) | 0 | 0 | 1 |
| Energía y retención (espacio, retención, gráficas) | 12 | 0 | 1 | 2 |
| Seguridad y configuración | 11 | 3 | 2 | 0 |
| Minado | 5 | 1 | 0 | 0 |
| Tabla genérica admin-tablas | 7 | 0 | 0 | 1 (bloque) |

Vista puente: Sí = ~12 rutas (lecturas simples: arbol, modelos, auditoria, identity, minado); Parcial = ~15 (lecturas con LecturasInversor/Nodo y vw_*); No = ~40 (escrituras, rutas con guid, SP reescritos).
Procedimientos a reescribir que toca el backend: ≈ 115 `sp_vx_*` distintos y 5 `fn_vx_*` (conexion_en, conexion_en_equipo, energia_linea, lote_equipo_mes, lecturas_equipo). Tablas distintas tocadas por SQL directo: ≈ 75 (de 124).

### 6. Cinco riesgos mayores
1. Equipos/Cajas/Inversores cambian de guid a número: afecta tipos mssql, regex y `:id` en ficha, series, periodo, bandeja y la tabla genérica (admin-tablas); vistas puente no sirven donde se valida o envía guid.
2. admin-tablas (catálogo CRUD genérico): ≈ 55 SP de guardado, ≈ 70 consultas por tabla y lista blanca de ≈ 60 tablas atadas a nombres viejos; es el bloque mayor y cualquier fusión (Parametros, Catalogos, Permisos, TiposEquipo) lo toca.
3. Decisión pendiente: ¿Usuarios/Roles conservan guid? El `actor_id`/`usuario_id` guid aparece en ≈ 30 llamadas (todas las escrituras) y `UUID` en 3 controladores; si Usuarios pasa a numérico el cambio es transversal.
4. `Mediciones` y `LecturasPiezasNodo` desaparecen, `LecturasInversor5min/Nodo5min` cambian de clave (toma→inversor, nodo→caja): series, equipos, energía, retención, mantenimiento y c3 dependen de ellas; además las vistas vw_* (EquipoLugarVigente, NodoEquiposVigente, CicloEquipo, CostoOportunidad) y EquiposCero deben recrearse.
5. Siete historiales de asignación (sonda, motor, rol, componente, baliza, toma, ubicación) → AsignacionesEquipo/MovimientosEquipo: la ficha del equipo (≈ 20 tablas) y sondas/planta cambian de contrato; además `archivo-formato.ts` guarda nombres de tabla en archivos ya sellados con huella (compatibilidad de restauración).
