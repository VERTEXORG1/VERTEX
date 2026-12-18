# Grupo 2 · mantenimiento, planta, produccion (revisión de nombres, 17/12/2026, sin aplicar)

Criterio: procedimientos/funciones con acción llevan verbo en español; tablas y vistas, sustantivo en PascalCase. «igual» = solo se quitan prefijos/sufijos técnicos y se pasa al esquema indicado en la propuesta automática. Cuando el módulo cambia, va en el nombre propuesto (`esquema.Nombre`). Las dudas para el usuario están al final.

| Tipo | Nombre actual | Qué hace (una línea) | Nombre propuesto o «igual» | Razón del cambio (vacía si igual) |
|---|---|---|---|---|
| función | dbo.fn_vx_motor_vigente_v2 | Motor montado en un equipo para una función en un instante (vía AsignacionesEquipo) | mantenimiento.motor_vigente | |
| procedimiento | dbo.sp_vx_ordenes_cargar_v2 | Carga en BORRADOR las órdenes que SAP exporta a Excel (CargasOrdenesMant) | mantenimiento.cargar_ordenes_sap | «ordenes» solo es ambiguo: son las de SAP |
| procedimiento | dbo.sp_vx_intervencion_cerrar_v2 | Avanza, cierra o anula una orden de mantenimiento | mantenimiento.cambiar_estado_intervencion | Hace más que cerrar: avanza/cierra/anula |
| procedimiento | dbo.sp_vx_orden_clasificar_v2 | El director fija la especialidad (eléctrica/mecánica) de una orden de una carga en borrador | mantenimiento.clasificar_orden | |
| procedimiento | dbo.sp_vx_ordenes_confirmar_v2 | Confirma una carga de SAP (BORRADOR a CONFIRMADO, con huella y cruce de control) | mantenimiento.confirmar_carga_ordenes | Confirma la carga completa, no órdenes sueltas |
| procedimiento | dbo.sp_vx_revision_confirmar_v2 | Apaga la marca «revisar antes de uso» de un equipo sin abrir orden | mantenimiento.confirmar_revision | |
| procedimiento | dbo.sp_vx_contador_ciclo_inicial_v2 | Abre el ciclo inicial (ciclo 1) de un CERO que ya funciona y nunca tuvo contador | mantenimiento.abrir_ciclo_inicial | No empezaba por verbo |
| procedimiento | dbo.sp_vx_codigo_falla_guardar_v2 | Crea/edita un código de falla de inversor (marca+modelo+sigla) | red.guardar_codigo_falla | Los códigos son del inversor (ver tabla CodigosFalla) |
| procedimiento | dbo.sp_vx_componente_guardar_v2 | Alta/edición de una pieza (Componentes) y su instalación en un equipo | mantenimiento.guardar_componente | |
| procedimiento | dbo.sp_vx_funcion_motor_guardar_v2 | Alta/edición de una función de motor (BOMBA, AGITADOR, TRACCION_CORREA...) | mantenimiento.guardar_funcion_motor | |
| procedimiento | dbo.sp_vx_intervencion_personal_guardar_v2 | Fija las horas-hombre de una orden (reemplaza IntervencionPersonal) | mantenimiento.guardar_personal_intervencion | Verbo + lo que guarda (personal de la intervención) |
| procedimiento | dbo.sp_vx_intervencion_repuestos_guardar_v2 | Fija los repuestos usados por una orden (reemplaza IntervencionRepuestos) | mantenimiento.guardar_repuestos_intervencion | Mismo orden que la anterior |
| procedimiento | dbo.sp_vx_motor_guardar_v2 | Alta/edición de un motor con datos de placa y, opcional, su montaje en un equipo | mantenimiento.guardar_motor | |
| procedimiento | dbo.sp_vx_personal_guardar_v2 | Crea/edita un técnico (fila de Usuarios con código de personal y especialidad) | mantenimiento.guardar_tecnico | «personal» es vago; es el técnico |
| procedimiento | dbo.sp_vx_plan_mantenimiento_guardar_v2 | Guarda un plan de mantenimiento de un tipo de equipo o equipo (cierra el vigente anterior) | mantenimiento.guardar_plan_mantenimiento | «plan» solo es vago |
| procedimiento | dbo.sp_vx_precio_repuesto_guardar_v2 | Guarda el precio (COP) de un repuesto con vigencia | mantenimiento.guardar_precio_repuesto | |
| procedimiento | dbo.sp_vx_repuesto_guardar_v2 | Crea/edita un repuesto del catálogo (sin precio) | mantenimiento.guardar_repuesto | |
| procedimiento | dbo.sp_vx_tipo_componente_guardar_v2 | Alta/edición de un tipo de componente (rodamiento, MOTOR_TRACCION...), fila de Repuestos | mantenimiento.guardar_tipo_componente | |
| procedimiento | dbo.sp_vx_get_ciclos_motor_v2 | Historial de ciclos (vigente y cerrados) de un motor, solo lectura | mantenimiento.obtener_ciclos_motor | get_ es inglés |
| procedimiento | dbo.sp_vx_get_horas_motor_v2 | Horas por motor y por equipo en un periodo, solo lectura | mantenimiento.obtener_horas_motor | get_ es inglés |
| procedimiento | dbo.sp_vx_get_indicadores_motor_v2 | Indicadores provisionales (utilización, días sin funcionamiento) de un motor | mantenimiento.obtener_indicadores_motor | get_ es inglés |
| procedimiento | dbo.sp_vx_get_intervenciones_v2 | Historial de intervenciones, más recientes primero | mantenimiento.obtener_intervenciones | get_ es inglés |
| procedimiento | dbo.sp_vx_ordenes_pendientes_v2 | Órdenes ABIERTA/EN_CURSO/ESPERA_REPUESTO por fecha programada | mantenimiento.ordenes_pendientes | |
| procedimiento | dbo.sp_vx_registrar_intervencion_v2 | Registra una intervención como orden (retroactivo permitido y auditado) | mantenimiento.registrar_intervencion | |
| vista | dbo.vw_CicloEquipo_v2 | Ciclo de mantenimiento de cada equipo (inicio = fin de la última intervención que reinicia ciclo) | mantenimiento.CicloEquipo | |
| vista | dbo.vw_EstadoMotores_v2 | Por motor: CERO donde está, sección, ciclo vigente y horas del ciclo | mantenimiento.EstadoMotores | |
| vista | dbo.vw_ResumenIntervenciones_v2 | Resumen de intervenciones por CERO y tipo de mantenimiento | mantenimiento.ResumenIntervenciones | |
| tabla | v2.CargasOrdenesMant | Cada carga del Excel de SAP (BORRADOR a CONFIRMADO, con huella) | mantenimiento.CargasOrdenesMantenimiento | «Mant» es ambigua |
| tabla | v2.CiclosMotor | Ciclos por equipo/motor: contador de mantenimiento (clase C) y ciclos de estados (clase T) | mantenimiento.CiclosMotor | |
| tabla | v2.CodigosFalla | Catálogo de códigos de falla de inversor por marca+modelo+sigla | red.CodigosFallaInversor | Es del inversor, no del mantenimiento (duda 3) |
| tabla | v2.Componentes | Piezas (con serie) instaladas en equipos | mantenimiento.Componentes | |
| tabla | v2.FuncionesMotor | Funciones de motor por tipo de equipo | mantenimiento.FuncionesMotor | |
| tabla | v2.HistorialPlanes | Cambios de fechas de lotes, programas y órdenes (tipo LOTE/PROGRAMA/ORDEN_MANT) | produccion.HistorialPlanes | Nace en V058 (producción) y mezcla ambos (duda 4) |
| tabla | v2.Intervenciones | Intervenciones/órdenes de mantenimiento | mantenimiento.Intervenciones | |
| tabla | v2.IntervencionPersonal | Horas-hombre por técnico de cada intervención | mantenimiento.PersonalIntervencion | Sustantivo en orden natural, igual que el procedimiento |
| tabla | v2.IntervencionRepuestos | Repuestos usados por intervención | mantenimiento.RepuestosIntervencion | Igual que la anterior |
| tabla | v2.Motores | Motores con datos de placa | mantenimiento.Motores | |
| tabla | v2.PlanesMantenimiento | Planes de mantenimiento con vigencia | mantenimiento.PlanesMantenimiento | |
| tabla | v2.PreciosRepuesto | Precios de repuestos con vigencia (nunca se sobrescribe) | mantenimiento.PreciosRepuesto | |
| tabla | v2.Repuestos | Catálogo de repuestos (y tipos de componente) | mantenimiento.Repuestos | |
| función | dbo.fn_vx_estados_parametros_v2 | Huella SHA-256 de los parámetros que deciden el cálculo de estados | planta.huella_parametros_estados | No dice que es una huella |
| función | dbo.fn_vx_planta_id_v2 | Resuelve el número de planta a partir de su código (o la única activa) | planta.planta_por_codigo | «id» solo no dice de dónde sale |
| función | dbo.fn_vx_linea_id_v2 | Resuelve el sistema (línea) por (planta, código) | planta.linea_por_codigo | Igual que la anterior |
| función | dbo.fn_vx_parametro_v2 | Valor de un parámetro vigente en un instante (ámbito pedido, si no el GLOBAL) | sistema.valor_parametro | Parametros es configuración general (duda 5) |
| función | dbo.fn_vx_resumen_equipo_calc_v2 | Calcula el resumen diario de un equipo desde lecturas, eventos y bloques de estado | planta.calcular_resumen_diario_equipo | calc es ambigua; falta verbo y «diario» |
| función | dbo.fn_vx_ubicacion_cero_en_v2 | Ubicación vigente de un CERO en un instante (gana la señal más reciente) | planta.ubicacion_cero_vigente_en | |
| procedimiento | dbo.sp_vx_planta_guardar_v2 | Alta/edición de una planta | planta.guardar_planta | «guardar» solo es vago; hay otros guardar_* |
| procedimiento | dbo.sp_vx_area_guardar_v2 | Alta/edición de una sección (antes área) de la planta | planta.guardar_seccion | Inglés/viejo: en v2 es Secciones |
| procedimiento | dbo.sp_vx_catalogo_valor_guardar_v2 | Crea/edita un valor de Catalogos (catálogo+código) | sistema.guardar_catalogo_valor | Catalogos es transversal (duda 5) |
| procedimiento | dbo.sp_vx_equipo_guardar_v2 | Alta/edición de un equipo (CERO o motor de tramo) | planta.guardar_equipo | |
| procedimiento | dbo.sp_vx_linea_guardar_v2 | Alta/edición de una línea (= fila de Sistemas) | planta.guardar_linea | |
| procedimiento | dbo.sp_vx_lugar_guardar_v2 | Alta/edición de una ubicación de planta (antes Lugar) | planta.guardar_ubicacion | Lugar se llama Ubicaciones en v2 |
| procedimiento | dbo.sp_vx_parametro_guardar_v2 | Cambia un parámetro con vigencia (cierra la fila abierta y abre otra) | sistema.guardar_parametro | Ver duda 5 |
| procedimiento | dbo.sp_vx_perfil_equipo_guardar_v2 | Alta/edición de un perfil de equipo (CERO_SIMPLE, CERO_DOBLE, MOTOR_TRAMO) | planta.guardar_perfil_equipo | |
| procedimiento | dbo.sp_vx_tipo_equipo_guardar_v2 | Alta/edición de un tipo (grupo) de equipo; propiedades se aplican a todos sus perfiles | planta.guardar_tipo_equipo | |
| procedimiento | dbo.sp_vx_parametro_leer_v2 | Lee parámetros vigentes de Parametros, solo lectura | sistema.leer_parametro | Ver duda 5 |
| procedimiento | dbo.sp_vx_equipos_listar_v2 | Lista los CEROS activos con lecturas y dónde están conectados hoy (alimenta el árbol) | planta.listar_ceros | Solo lista CEROS, no todos los equipos |
| procedimiento | dbo.sp_vx_equipo_mover_v2 | Pone un CERO en una ubicación y/o toma (cierra y abre movimiento, audita) | planta.mover_equipo | |
| procedimiento | dbo.sp_vx_arbol_obtener_v2 | Árbol de planta: sistema, caja, inversor (toma), CERO; una fila por inversor | planta.obtener_arbol | |
| procedimiento | dbo.sp_vx_distribucion_obtener_v2 | Cajas por línea con su nodo ESP32, firmware, tomas activas | red.obtener_distribucion_cajas | Describe cajas/nodos: es de red |
| procedimiento | dbo.sp_vx_get_estado_datos_v2 | Actualidad de los datos de un motor o equipo (solo lectura) | planta.obtener_actualidad_datos | get_ es inglés; dice qué devuelve |
| procedimiento | dbo.sp_vx_estados_recalcular_v2 | Llena la caché de estados de UN equipo (re-ejecutable) | planta.recalcular_estados_equipo | Aclara que es por equipo |
| procedimiento | dbo.sp_vx_resumen_estados_v2 | Minutos por estado (ENCENDIDO/APAGADO/EVENTO/SIN_SENAL/MANTENIMIENTO) de un equipo, desde lecturas | planta.resumen_estados | |
| procedimiento | dbo.sp_vx_resumen_estados_cache_v2 | Lo mismo, leído de la caché (BloquesEstado + CiclosMotor) | planta.resumen_estados_desde_cache | «en_cache» no dice que lee de ella |
| vista | dbo.vw_EquipoLugarVigente_v2 | Dónde está cada CERO ahora: toma, si no señal manual/baliza, si no DISPONIBLES | planta.EquipoUbicacionVigente | Lugar se llama ubicación (duda 6) |
| vista | dbo.EquiposCero_v2 | Equipos del grupo CERO | planta.EquiposCero | |
| vista | dbo.vw_MedicionesUnificadas_v2 | Mediciones por variable despivotadas de LecturasInversor5min | red.MedicionesPorVariable | Ya no unifica nada (solo una fuente); es de lecturas de red |
| vista | dbo.PerfilesRegistros_v2 | Un perfil de registros por modelo de inversor | red.PerfilesRegistros | Son registros Modbus del inversor |
| vista | dbo.PerfilRegistroVariables_v2 | Variables que lee cada perfil (registros vigentes del mapa del inversor) | red.PerfilRegistroVariables | Igual que la anterior |
| vista | dbo.vw_ResumenMensualEquipo_v2 | Resumen mensual por equipo, agregado al consultar desde ResumenDiarioEquipo | planta.ResumenMensualEquipo | |
| vista | dbo.vw_ResumenMensualLinea_v2 | Resumen mensual por línea: min activa, kWh, m2, kWh/m2, CEROS | planta.ResumenMensualLinea | |
| vista | dbo.vw_UbicacionCeroVigente_v2 | Ubicación vigente de cada CERO ahora, por la señal más reciente (misma foto que la función) | planta.UbicacionCeroVigente | |
| vista | dbo.UbicacionesEquipo_v2 | Movimientos de ubicación de equipos (filas de MovimientosEquipo con ubicación) | planta.MovimientosEquipoUbicacion | Se confunde con la tabla Ubicaciones |
| vista | dbo.ZonasPlanta_v2 | Vista de compatibilidad «zona» sobre Ubicaciones | planta.ZonasPlanta | Candidata a eliminar si nadie usa «zona» (duda 6) |
| tabla | v2.AsignacionesEquipo | Montaje vigente en cada equipo de motor, sonda, baliza, componente, sistema | planta.AsignacionesEquipo | |
| tabla | v2.BloquesEstado | Caché de bloques de estado por equipo | planta.BloquesEstado | |
| tabla | v2.Catalogos | Valores de catálogos (TIPO_LUGAR...) por catálogo+código | sistema.Catalogos | Transversal (duda 5) |
| tabla | v2.Equipos | Equipos (CERO o motor de tramo) | planta.Equipos | |
| tabla | v2.MovimientosEquipo | Historial de ubicación/toma de cada equipo, con vigencia | planta.MovimientosEquipo | |
| tabla | v2.Parametros | Parámetros con vigencia y ámbito (GLOBAL, LINEA...) | sistema.Parametros | Transversal (duda 5) |
| tabla | v2.Plantas | Plantas | planta.Plantas | |
| tabla | v2.ResumenDiarioCaja | Resumen diario por caja: piezas, m2, pérdida, obstrucción | planta.ResumenDiarioCaja | Duda 7 sobre módulo |
| tabla | v2.ResumenDiarioEquipo | Resumen diario por equipo: segundos de marcha, arranques, kWh | planta.ResumenDiarioEquipo | Duda 7 sobre módulo |
| tabla | v2.Sistemas | Líneas de producción (hoy todas tipo «transporte»; el modelo admite también «proceso» y «almacenamiento») | planta.Sistemas | Duda 1 |
| tabla | v2.TiposEquipo | Perfiles de equipo agrupados por grupo (CERO, MOTOR_TRAMO_CORREA) | planta.TiposEquipo | |
| tabla | v2.Ubicaciones | Ubicaciones físicas de la planta (antes Lugares), con padre | planta.Ubicaciones | |
| tabla | v2.Umbrales | Umbrales mínimo/máximo por variable, modelo o inversor | red.Umbrales | Son de variables del inversor (duda 3) |
| tabla | v2.Variables | Catálogo de variables medidas (código, unidad, tipo de dato) | red.Variables | Son las del mapa de registros del inversor (duda 3) |
| función | dbo.fn_vx_corte_lineas_v2 | Por sistema, el último instante con lectura minada (corte) | produccion.corte_lineas | |
| función | dbo.fn_vx_produccion_duracion_h_v2 | Horas estimadas de un lote (m2 esperados / capacidad; si no hay, ventana programada) | produccion.duracion_estimada_horas | h es ambigua; es estimación |
| función | dbo.fn_vx_lote_condicion_v2 | Estado y condición de cada lote en un mes (mes de origen, estado mostrado) | produccion.lote_condicion | |
| función | dbo.fn_vx_lote_equipo_5min_v2 | Consumo en vivo por equipo de un lote, por ventana de 5 min | produccion.lote_equipo_5min | 5Min es abreviatura aceptada |
| función | dbo.fn_vx_lote_equipo_mes_v2 | Energía y marcha de un lote por equipo y mes calendario | produccion.lote_equipo_mes | |
| función | dbo.fn_vx_lote_equipo_total_v2 | kWh y costo por equipo y mes de un lote (sellado o en vivo) | produccion.lote_equipo_total | |
| función | dbo.fn_vx_produccion_tramo_cajas_v2 | Tabla de CEROS de una corrida por caja y CERO (sellada o en vivo) | produccion.detalle_cajas_corrida | «tramo» es el nombre viejo de corrida; existe red.corrida_cajas (duda 2) |
| función | dbo.fn_vx_produccion_tramo_ceros_v2 | Cálculo en vivo de una corrida: fila por caja y CERO + fila de nodo con sensor | produccion.detalle_ceros_corrida | Igual que la anterior |
| función | dbo.fn_vx_produccion_tramo_resumen_v2 | Totales de una corrida (sellados o en vivo) | produccion.resumen_corrida | Igual que la anterior |
| procedimiento | dbo.sp_vx_produccion_config_cambiar_v2 | Cambia los 4 umbrales PROD_* del programa de producción | produccion.cambiar_umbrales_programa | «config» es ambigua |
| procedimiento | dbo.sp_vx_produccion_programa_cargar_v2 | Carga el programa mensual pegado desde Excel (vista previa o atómica) | produccion.cargar_programa | |
| procedimiento | dbo.sp_vx_produccion_lote_cerrar_v2 | Cierra un lote TERMINADO (m2, kWh de CEROS, horas) con cierre inmutable | produccion.cerrar_lote | |
| procedimiento | dbo.sp_vx_produccion_horas_confirmar_v2 | Confirma horas reales pendientes de corridas y sella las cerradas | produccion.confirmar_horas_corridas | Aclara que son horas de corridas |
| procedimiento | dbo.sp_vx_produccion_corte_mes_v2 | Corte de producción de un mes, exacto y sin prorrateo | produccion.corte_mes | |
| procedimiento | dbo.sp_vx_lote_siguiente_elegir_v2 | Tras cerrar un lote, elige el siguiente (SIGUE/ADELANTAR/NUEVO) y desplaza los programados | produccion.elegir_lote_siguiente | |
| procedimiento | dbo.sp_vx_calendario_lineas_guardar_v2 | Guarda un periodo del calendario de una línea (paro, apagada, programa) | produccion.guardar_calendario_lineas | |
| procedimiento | dbo.sp_vx_capacidad_linea_formato_guardar_v2 | Guarda la capacidad (piezas/min) de una línea para un formato, con vigencia | produccion.guardar_capacidad_formato | Alineado con la tabla CapacidadFormato |
| procedimiento | dbo.sp_vx_formato_guardar_v2 | Alta/edición de un formato | produccion.guardar_formato | |
| procedimiento | dbo.sp_vx_produccion_m2_guardar_v2 | Guarda los m2 (primera, segunda, rotura) de una corrida cerrada, una sola vez | produccion.guardar_m2_corrida | «m2» solo no dice de qué |
| procedimiento | dbo.sp_vx_producto_guardar_v2 | Alta/edición de un producto | produccion.guardar_producto | |
| procedimiento | dbo.sp_vx_tramo_guardar_v2 | Alta/edición de un tramo físico de una línea (banda, ducto, mesa...) | planta.guardar_tramo | Tramos es estructura de planta, no producción |
| procedimiento | dbo.sp_vx_produccion_config_leer_v2 | Lee los 4 umbrales PROD_* globales | produccion.leer_umbrales_programa | Par de cambiar_umbrales_programa |
| procedimiento | dbo.sp_vx_produccion_lotes_listar_v2 | Tabla principal y recuadros del Programa de producción | produccion.listar_lotes | |
| procedimiento | dbo.sp_vx_produccion_lote_accion_v2 | Máquina de estados del lote (INICIAR, DETENER, REANUDAR, FINALIZAR, CANCELAR) | produccion.cambiar_estado_lote | «accion» es vago |
| procedimiento | dbo.sp_vx_produccion_lote_detalle_v2 | Detalle de un lote en 6 resultados (cabecera, corridas, cajas, cierres...) | produccion.obtener_detalle_lote | No empezaba por verbo |
| procedimiento | dbo.sp_vx_programa_modificar_v2 | Edición reautenticada de un programa mensual confirmado | produccion.modificar_programa | |
| procedimiento | dbo.sp_vx_captura_lote_recibir_v2 | Camino de ingreso del ESP32: guarda un lote de ventanas de 5 min de una caja | red.recibir_lote_ventanas_5min | Es de red y «lote» choca con lote de producción |
| procedimiento | dbo.sp_vx_lotes_vencer_v2 | Sella el vencimiento de lotes EN_PROCESO pasados de su fin vigente | produccion.vencer_lotes | |
| tabla | v2.CalendarioSistemas | Periodos de paro/apagada/programa de cada línea | produccion.CalendarioSistemas | Se conserva por ahora; ver duda 1 |
| tabla | v2.CapacidadFormato | Piezas por minuto de una línea para un formato, con vigencia | produccion.CapacidadFormato | |
| tabla | v2.CorridasLote | Corridas (antes tramos) de un lote: m2, inicio/fin reales, totales sellados | produccion.CorridasLote | |
| tabla | v2.ProduccionFormatos | Formatos de producto | produccion.Formatos | Repite el módulo |
| tabla | v2.ProduccionLoteCierre | Cierres de lote (versión 1 = cierre; 2+ = corrección con motivo) | produccion.CierresLote | Plural y sin repetir módulo |
| tabla | v2.ProduccionLoteEquipo | Sello por lote, mes y equipo: kWh, segundos de marcha, arranques | produccion.LoteEquipoMes | Dice la granularidad; sin repetir módulo |
| tabla | v2.ProduccionLotes | Lotes de producción | produccion.Lotes | Repite el módulo |
| tabla | v2.ProduccionProductos | Productos | produccion.Productos | Repite el módulo |
| tabla | v2.ProgramasMensuales | Programas mensuales de producción (BORRADOR/CONFIRMADO) | produccion.ProgramasMensuales | |
| tabla | v2.Tramos | Tramos físicos de una línea (banda, ducto, surtidor, mesa) con longitud | planta.Tramos | Estructura de planta (nace en V050); ver también guardar_tramo |

## Dudas para el usuario
1. **Sistemas = línea de producción?** Casi: `v2.Sistemas` nació de `Lineas` (todas con tipo `transporte`), pero el modelo admite también `proceso` y `almacenamiento`. Hoy equivale a línea; si no se van a usar los otros tipos, convendría `Lineas` (y `CalendarioLineas`, que era su nombre viejo). Se dejó `Sistemas`/`CalendarioSistemas` por prudencia.
2. `tramo` se usaba como nombre de corrida en tres funciones de producción; ya existe `red.corrida_cajas` (otro objeto, mismo tema): conviene revisar si se solapan.
3. Mover al módulo `red`: CodigosFalla, Umbrales, Variables, PerfilesRegistros, MedicionesPorVariable, obtener_distribucion_cajas y recibir_lote_ventanas_5min (todos giran en torno al inversor/caja).
4. HistorialPlanes mezcla lotes, programas y órdenes de mantenimiento: se propone producción; podría dividirse.
5. Parametros, Catalogos y sus procedimientos/función son configuración general: propuesta módulo `sistema`.
6. Vistas gemelas: EquipoLugarVigente y UbicacionCeroVigente responden casi lo mismo por vías distintas; y ZonasPlanta es solo compatibilidad: ¿se eliminan?
7. Resúmenes diarios/mensuales (ResumenDiarioCaja/Equipo, ResumenMensual*): quedan en `planta`, pero podrían ir a `energia` o `retencion`.
