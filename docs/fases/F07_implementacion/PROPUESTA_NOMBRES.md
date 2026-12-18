# F07 · Propuesta de nombres claros (17/12/2026, sin aplicar)

> **Revisada el 17/12 (4.ª) leyendo el código de cada objeto:** la lista vigente está en `nombres/grupo1_bandeja_energia_graficas.md`,
> `nombres/grupo2_mantenimiento_planta_produccion.md` y `nombres/grupo3_red_retencion_seguridad.md` (actual · qué hace · propuesto o «igual»).
> Criterio del usuario: solo cambia lo que no dice qué hace; procedimientos con verbo, tablas con sustantivo; abreviaturas comunes (id, min, m2, 5Min) se
> conservan. Las tablas de abajo son la propuesta automática vieja: **no usarlas**. Decisiones pendientes: ver el ESTADO.md.

**Reglas propuestas**
1. Un esquema por módulo, en lugar de `dbo` y `v2`: `planta`, `red`, `produccion`, `mantenimiento`, `energia`, `bandeja`, `graficas`, `retencion`, `seguridad`.
2. Sin prefijos ni sufijos técnicos: fuera `sp_vx_`, `fn_vx_`, `vw_` y `_v2`. El tipo (procedimiento, función, vista) ya lo dice SQL Server.
3. Procedimientos: **verbo + objeto**, en español (`produccion.cerrar_lote`, `red.registrar_nodo`). Nada de `get_` (inglés): `obtener_`.
4. Sin abreviaturas: `calc` → `calculado`, `5min` → `cada_5_min`, `h` → `horas`, `cache` → `en_cache`.
5. No repetir el módulo dentro del nombre (`produccion.produccion_lote_cerrar` → `produccion.cerrar_lote`).
6. Tablas en plural y con palabras completas (`v2.LecturasNodo5min` → `red.LecturasNodoCada5Min`; `schema_migrations` → `retencion.BitacoraMigraciones`).

Cómo se aplicaría (después de aprobar la lista): una migración que crea los esquemas, mueve las tablas (`ALTER SCHEMA … TRANSFER`), recrea cada
procedimiento con su nombre nuevo y borra el viejo; el backend cambia los nombres en sus llamadas. Se ensaya en una copia, con pruebas y rutas 139/0.
Los nombres de abajo salen de las reglas de forma automática: hay que revisarlos uno por uno antes de aplicar.

## Procedimientos, funciones y vistas (206)

| Módulo | Tipo | Nombre actual | Nombre propuesto |
|---|---|---|---|
| bandeja | procedimiento | `dbo.sp_vx_cambio_estado_clasificar_v2` | `bandeja.clasificar_cambio_estado` |
| bandeja | procedimiento | `dbo.sp_vx_evento_inversor_clasificar_v2` | `bandeja.clasificar_evento_inversor` |
| bandeja | procedimiento | `dbo.sp_vx_paro_clasificar_v2` | `bandeja.clasificar_paro` |
| bandeja | procedimiento | `dbo.sp_vx_cambios_estado_detectar_v2` | `bandeja.detectar_cambios_estado` |
| bandeja | procedimiento | `dbo.sp_vx_caso_gestionar_v2` | `bandeja.gestionar_caso` |
| bandeja | procedimiento | `dbo.sp_vx_causa_paro_guardar_v2` | `bandeja.guardar_causa_paro` |
| bandeja | procedimiento | `dbo.sp_vx_cambios_estado_listar_v2` | `bandeja.listar_cambios_estado` |
| bandeja | procedimiento | `dbo.sp_vx_huerfanas_reatribuir_v2` | `bandeja.reatribuir_huerfanas` |
| bandeja | procedimiento | `dbo.sp_vx_paro_registrar_v2` | `bandeja.registrar_paro` |
| bandeja | procedimiento | `dbo.sp_vx_interrupcion_resolver_v2` | `bandeja.resolver_interrupcion` |
| bandeja | procedimiento | `dbo.sp_vx_sesion_resolver_v2` | `bandeja.resolver_sesion` |
| bandeja | procedimiento | `dbo.sp_vx_interrupciones_revisar_v2` | `bandeja.revisar_interrupciones` |
| bandeja | procedimiento | `dbo.sp_vx_paros_revisar_v2` | `bandeja.revisar_paros` |
| bandeja | procedimiento | `dbo.sp_vx_sesiones_revisar_v2` | `bandeja.revisar_sesiones` |
| bandeja | vista | `dbo.vw_AlarmaLecturasSinIdentificar_v2` | `bandeja.AlarmaLecturasSinIdentificar` |
| bandeja | vista | `dbo.vw_Bandeja_v2` | `bandeja.Bandeja` |
| bandeja | vista | `dbo.vw_LotesFranjaRoja_v2` | `bandeja.LotesFranjaRoja` |
| energia | función | `dbo.fn_vx_energia_linea_v2` | `energia.linea` |
| energia | procedimiento | `dbo.sp_vx_costo_unitario_guardar_v2` | `energia.guardar_costo_unitario` |
| energia | procedimiento | `dbo.sp_vx_medidor_guardar_v2` | `energia.guardar_medidor` |
| energia | procedimiento | `dbo.sp_vx_precio_producto_guardar_v2` | `energia.guardar_precio_producto` |
| energia | procedimiento | `dbo.sp_vx_tarifa_energia_guardar_v2` | `energia.guardar_tarifa` |
| energia | procedimiento | `dbo.sp_vx_costos_listar_v2` | `energia.listar_costos` |
| energia | procedimiento | `dbo.sp_vx_medidor_lectura_registrar_v2` | `energia.registrar_medidor_lectura` |
| energia | procedimiento | `dbo.sp_vx_precios_producto_sembrar_v2` | `energia.sembrar_precios_producto` |
| energia | vista | `dbo.CortesEnergia_v2` | `energia.CortesEnergia` |
| energia | vista | `dbo.vw_CostoOportunidad_v2` | `energia.CostoOportunidad` |
| energia | vista | `dbo.vw_EnergiaProductoLinea_v2` | `energia.EnergiaProductoLinea` |
| graficas | procedimiento | `dbo.sp_vx_graficas_bandas_v2` | `graficas.bandas` |
| graficas | procedimiento | `dbo.sp_vx_grafica_borrar_v2` | `graficas.borrar_grafica` |
| graficas | procedimiento | `dbo.sp_vx_grafica_guardar_v2` | `graficas.guardar_grafica` |
| graficas | procedimiento | `dbo.sp_vx_grafica_vista_guardar_v2` | `graficas.guardar_grafica_vista` |
| graficas | procedimiento | `dbo.sp_vx_graficas_listar_v2` | `graficas.listar` |
| graficas | procedimiento | `dbo.sp_vx_graficas_objetos_v2` | `graficas.objetos` |
| graficas | procedimiento | `dbo.sp_vx_grafica_obtener_v2` | `graficas.obtener_grafica` |
| graficas | procedimiento | `dbo.sp_vx_get_serie_variable_v2` | `graficas.obtener_serie_variable` |
| graficas | procedimiento | `dbo.sp_vx_graficas_series_v2` | `graficas.series` |
| graficas | procedimiento | `dbo.sp_vx_tendencia_variable_v2` | `graficas.tendencia_variable` |
| graficas | vista | `dbo.vw_SerieCorriente_v2` | `graficas.SerieCorriente` |
| mantenimiento | función | `dbo.fn_vx_motor_vigente_v2` | `mantenimiento.motor_vigente` |
| mantenimiento | procedimiento | `dbo.sp_vx_ordenes_cargar_v2` | `mantenimiento.cargar_ordenes` |
| mantenimiento | procedimiento | `dbo.sp_vx_intervencion_cerrar_v2` | `mantenimiento.cerrar_intervencion` |
| mantenimiento | procedimiento | `dbo.sp_vx_orden_clasificar_v2` | `mantenimiento.clasificar_orden` |
| mantenimiento | procedimiento | `dbo.sp_vx_ordenes_confirmar_v2` | `mantenimiento.confirmar_ordenes` |
| mantenimiento | procedimiento | `dbo.sp_vx_revision_confirmar_v2` | `mantenimiento.confirmar_revision` |
| mantenimiento | procedimiento | `dbo.sp_vx_contador_ciclo_inicial_v2` | `mantenimiento.contador_ciclo_inicial` |
| mantenimiento | procedimiento | `dbo.sp_vx_codigo_falla_guardar_v2` | `mantenimiento.guardar_codigo_falla` |
| mantenimiento | procedimiento | `dbo.sp_vx_componente_guardar_v2` | `mantenimiento.guardar_componente` |
| mantenimiento | procedimiento | `dbo.sp_vx_funcion_motor_guardar_v2` | `mantenimiento.guardar_funcion_motor` |
| mantenimiento | procedimiento | `dbo.sp_vx_intervencion_personal_guardar_v2` | `mantenimiento.guardar_intervencion_personal` |
| mantenimiento | procedimiento | `dbo.sp_vx_intervencion_repuestos_guardar_v2` | `mantenimiento.guardar_intervencion_repuestos` |
| mantenimiento | procedimiento | `dbo.sp_vx_motor_guardar_v2` | `mantenimiento.guardar_motor` |
| mantenimiento | procedimiento | `dbo.sp_vx_personal_guardar_v2` | `mantenimiento.guardar_personal` |
| mantenimiento | procedimiento | `dbo.sp_vx_plan_mantenimiento_guardar_v2` | `mantenimiento.guardar_plan` |
| mantenimiento | procedimiento | `dbo.sp_vx_precio_repuesto_guardar_v2` | `mantenimiento.guardar_precio_repuesto` |
| mantenimiento | procedimiento | `dbo.sp_vx_repuesto_guardar_v2` | `mantenimiento.guardar_repuesto` |
| mantenimiento | procedimiento | `dbo.sp_vx_tipo_componente_guardar_v2` | `mantenimiento.guardar_tipo_componente` |
| mantenimiento | procedimiento | `dbo.sp_vx_get_ciclos_motor_v2` | `mantenimiento.obtener_ciclos_motor` |
| mantenimiento | procedimiento | `dbo.sp_vx_get_horas_motor_v2` | `mantenimiento.obtener_horas_motor` |
| mantenimiento | procedimiento | `dbo.sp_vx_get_indicadores_motor_v2` | `mantenimiento.obtener_indicadores_motor` |
| mantenimiento | procedimiento | `dbo.sp_vx_get_intervenciones_v2` | `mantenimiento.obtener_intervenciones` |
| mantenimiento | procedimiento | `dbo.sp_vx_ordenes_pendientes_v2` | `mantenimiento.ordenes_pendientes` |
| mantenimiento | procedimiento | `dbo.sp_vx_registrar_intervencion_v2` | `mantenimiento.registrar_intervencion` |
| mantenimiento | vista | `dbo.vw_CicloEquipo_v2` | `mantenimiento.CicloEquipo` |
| mantenimiento | vista | `dbo.vw_EstadoMotores_v2` | `mantenimiento.EstadoMotores` |
| mantenimiento | vista | `dbo.vw_ResumenIntervenciones_v2` | `mantenimiento.ResumenIntervenciones` |
| planta | función | `dbo.fn_vx_estados_parametros_v2` | `planta.estados_parametros` |
| planta | función | `dbo.fn_vx_planta_id_v2` | `planta.id` |
| planta | función | `dbo.fn_vx_linea_id_v2` | `planta.linea_id` |
| planta | función | `dbo.fn_vx_parametro_v2` | `planta.parametro` |
| planta | función | `dbo.fn_vx_resumen_equipo_calc_v2` | `planta.resumen_equipo_calculado` |
| planta | función | `dbo.fn_vx_ubicacion_cero_en_v2` | `planta.ubicacion_cero_vigente_en` |
| planta | procedimiento | `dbo.sp_vx_planta_guardar_v2` | `planta.guardar` |
| planta | procedimiento | `dbo.sp_vx_area_guardar_v2` | `planta.guardar_area` |
| planta | procedimiento | `dbo.sp_vx_catalogo_valor_guardar_v2` | `planta.guardar_catalogo_valor` |
| planta | procedimiento | `dbo.sp_vx_equipo_guardar_v2` | `planta.guardar_equipo` |
| planta | procedimiento | `dbo.sp_vx_linea_guardar_v2` | `planta.guardar_linea` |
| planta | procedimiento | `dbo.sp_vx_lugar_guardar_v2` | `planta.guardar_lugar` |
| planta | procedimiento | `dbo.sp_vx_parametro_guardar_v2` | `planta.guardar_parametro` |
| planta | procedimiento | `dbo.sp_vx_perfil_equipo_guardar_v2` | `planta.guardar_perfil_equipo` |
| planta | procedimiento | `dbo.sp_vx_tipo_equipo_guardar_v2` | `planta.guardar_tipo_equipo` |
| planta | procedimiento | `dbo.sp_vx_parametro_leer_v2` | `planta.leer_parametro` |
| planta | procedimiento | `dbo.sp_vx_equipos_listar_v2` | `planta.listar_equipos` |
| planta | procedimiento | `dbo.sp_vx_equipo_mover_v2` | `planta.mover_equipo` |
| planta | procedimiento | `dbo.sp_vx_arbol_obtener_v2` | `planta.obtener_arbol` |
| planta | procedimiento | `dbo.sp_vx_distribucion_obtener_v2` | `planta.obtener_distribucion` |
| planta | procedimiento | `dbo.sp_vx_get_estado_datos_v2` | `planta.obtener_estado_datos` |
| planta | procedimiento | `dbo.sp_vx_estados_recalcular_v2` | `planta.recalcular_estados` |
| planta | procedimiento | `dbo.sp_vx_resumen_estados_v2` | `planta.resumen_estados` |
| planta | procedimiento | `dbo.sp_vx_resumen_estados_cache_v2` | `planta.resumen_estados_en_cache` |
| planta | vista | `dbo.vw_EquipoLugarVigente_v2` | `planta.EquipoLugarVigente` |
| planta | vista | `dbo.EquiposCero_v2` | `planta.EquiposCero` |
| planta | vista | `dbo.vw_MedicionesUnificadas_v2` | `planta.MedicionesUnificadas` |
| planta | vista | `dbo.PerfilesRegistros_v2` | `planta.PerfilesRegistros` |
| planta | vista | `dbo.PerfilRegistroVariables_v2` | `planta.PerfilRegistroVariables` |
| planta | vista | `dbo.vw_ResumenMensualEquipo_v2` | `planta.ResumenMensualEquipo` |
| planta | vista | `dbo.vw_ResumenMensualLinea_v2` | `planta.ResumenMensualLinea` |
| planta | vista | `dbo.vw_UbicacionCeroVigente_v2` | `planta.UbicacionCeroVigente` |
| planta | vista | `dbo.UbicacionesEquipo_v2` | `planta.UbicacionesEquipo` |
| planta | vista | `dbo.ZonasPlanta_v2` | `planta.ZonasPlanta` |
| produccion | función | `dbo.fn_vx_corte_lineas_v2` | `produccion.corte_lineas` |
| produccion | función | `dbo.fn_vx_produccion_duracion_h_v2` | `produccion.duracion_horas` |
| produccion | función | `dbo.fn_vx_lote_condicion_v2` | `produccion.lote_condicion` |
| produccion | función | `dbo.fn_vx_lote_equipo_5min_v2` | `produccion.lote_equipo_cada_5_min` |
| produccion | función | `dbo.fn_vx_lote_equipo_mes_v2` | `produccion.lote_equipo_mes` |
| produccion | función | `dbo.fn_vx_lote_equipo_total_v2` | `produccion.lote_equipo_total` |
| produccion | función | `dbo.fn_vx_produccion_tramo_cajas_v2` | `produccion.tramo_cajas` |
| produccion | función | `dbo.fn_vx_produccion_tramo_ceros_v2` | `produccion.tramo_ceros` |
| produccion | función | `dbo.fn_vx_produccion_tramo_resumen_v2` | `produccion.tramo_resumen` |
| produccion | procedimiento | `dbo.sp_vx_produccion_config_cambiar_v2` | `produccion.cambiar_config` |
| produccion | procedimiento | `dbo.sp_vx_produccion_programa_cargar_v2` | `produccion.cargar_programa` |
| produccion | procedimiento | `dbo.sp_vx_produccion_lote_cerrar_v2` | `produccion.cerrar_lote` |
| produccion | procedimiento | `dbo.sp_vx_produccion_horas_confirmar_v2` | `produccion.confirmar_horas` |
| produccion | procedimiento | `dbo.sp_vx_produccion_corte_mes_v2` | `produccion.corte_mes` |
| produccion | procedimiento | `dbo.sp_vx_lote_siguiente_elegir_v2` | `produccion.elegir_lote_siguiente` |
| produccion | procedimiento | `dbo.sp_vx_calendario_lineas_guardar_v2` | `produccion.guardar_calendario_lineas` |
| produccion | procedimiento | `dbo.sp_vx_capacidad_linea_formato_guardar_v2` | `produccion.guardar_capacidad_linea_formato` |
| produccion | procedimiento | `dbo.sp_vx_formato_guardar_v2` | `produccion.guardar_formato` |
| produccion | procedimiento | `dbo.sp_vx_produccion_m2_guardar_v2` | `produccion.guardar_m2` |
| produccion | procedimiento | `dbo.sp_vx_producto_guardar_v2` | `produccion.guardar_producto` |
| produccion | procedimiento | `dbo.sp_vx_tramo_guardar_v2` | `produccion.guardar_tramo` |
| produccion | procedimiento | `dbo.sp_vx_produccion_config_leer_v2` | `produccion.leer_config` |
| produccion | procedimiento | `dbo.sp_vx_produccion_lotes_listar_v2` | `produccion.listar_lotes` |
| produccion | procedimiento | `dbo.sp_vx_produccion_lote_accion_v2` | `produccion.lote_accion` |
| produccion | procedimiento | `dbo.sp_vx_produccion_lote_detalle_v2` | `produccion.lote_detalle` |
| produccion | procedimiento | `dbo.sp_vx_programa_modificar_v2` | `produccion.programa_modificar` |
| produccion | procedimiento | `dbo.sp_vx_captura_lote_recibir_v2` | `produccion.recibir_captura_lote` |
| produccion | procedimiento | `dbo.sp_vx_lotes_vencer_v2` | `produccion.vencer_lotes` |
| red | función | `dbo.fn_vx_conexion_en_v2` | `red.conexion_vigente_en` |
| red | función | `dbo.fn_vx_conexion_en_equipo_v2` | `red.conexion_vigente_en_equipo` |
| red | función | `dbo.fn_vx_corrida_cajas_v2` | `red.corrida_cajas` |
| red | función | `dbo.fn_vx_corrida_ceros_v2` | `red.corrida_ceros` |
| red | función | `dbo.fn_vx_lecturas_equipo_v2` | `red.lecturas_equipo` |
| red | función | `dbo.fn_vx_lecturas_equipo_conexion_v2` | `red.lecturas_equipo_conexion` |
| red | función | `dbo.fn_vx_resumen_caja_calc_v2` | `red.resumen_caja_calculado` |
| red | función | `dbo.fn_vx_tomas_equipo_en_v2` | `red.tomas_equipo_vigente_en` |
| red | función | `dbo.fn_vx_umbral_v2` | `red.umbral` |
| red | procedimiento | `dbo.sp_vx_caja_activar_v2` | `red.activar_caja` |
| red | procedimiento | `dbo.sp_vx_baliza_asignar_v2` | `red.asignar_baliza` |
| red | procedimiento | `dbo.sp_vx_inversor_asignar_toma_v2` | `red.asignar_inversor_toma` |
| red | procedimiento | `dbo.sp_vx_nodo_asignar_caja_v2` | `red.asignar_nodo_caja` |
| red | procedimiento | `dbo.sp_vx_sonda_asignar_v2` | `red.asignar_sonda` |
| red | procedimiento | `dbo.sp_vx_opcion_captura_cambiar_v2` | `red.cambiar_opcion_captura` |
| red | procedimiento | `dbo.sp_vx_toma_configurar_v2` | `red.configurar_toma` |
| red | procedimiento | `dbo.sp_vx_sonda_baja_v2` | `red.dar_de_baja_sonda` |
| red | procedimiento | `dbo.sp_vx_caja_desactivar_v2` | `red.desactivar_caja` |
| red | procedimiento | `dbo.sp_vx_sonda_desasignar_v2` | `red.desasignar_sonda` |
| red | procedimiento | `dbo.sp_vx_dispositivo_credencial_v2` | `red.dispositivo_credencial` |
| red | procedimiento | `dbo.sp_vx_caja_editar_v2` | `red.editar_caja` |
| red | procedimiento | `dbo.sp_vx_sonda_editar_v2` | `red.editar_sonda` |
| red | procedimiento | `dbo.sp_vx_baliza_guardar_v2` | `red.guardar_baliza` |
| red | procedimiento | `dbo.sp_vx_caja_guardar_v2` | `red.guardar_caja` |
| red | procedimiento | `dbo.sp_vx_mapa_registros_guardar_v2` | `red.guardar_mapa_registros` |
| red | procedimiento | `dbo.sp_vx_modelo_inversor_guardar_v2` | `red.guardar_modelo_inversor` |
| red | procedimiento | `dbo.sp_vx_umbral_inversor_guardar_v2` | `red.guardar_umbral_inversor` |
| red | procedimiento | `dbo.sp_vx_opcion_captura_leer_v2` | `red.leer_opcion_captura` |
| red | procedimiento | `dbo.sp_vx_nodos_listar_v2` | `red.listar_nodos` |
| red | procedimiento | `dbo.sp_vx_sondas_listar_v2` | `red.listar_sondas` |
| red | procedimiento | `dbo.sp_vx_nodo_historial_v2` | `red.nodo_historial` |
| red | procedimiento | `dbo.sp_vx_caja_detalle_obtener_v2` | `red.obtener_caja_detalle` |
| red | procedimiento | `dbo.sp_vx_inversor_registrar_v2` | `red.registrar_inversor` |
| red | procedimiento | `dbo.sp_vx_nodo_registrar_editar_v2` | `red.registrar_nodo_editar` |
| red | procedimiento | `dbo.sp_vx_postura_registrar_v2` | `red.registrar_postura` |
| red | procedimiento | `dbo.sp_vx_sonda_registrar_v2` | `red.registrar_sonda` |
| red | procedimiento | `dbo.sp_vx_resumen_estados_sin_lecturas_v2` | `red.resumen_estados_sin_lecturas` |
| red | procedimiento | `dbo.sp_vx_nodo_retirar_caja_v2` | `red.retirar_nodo_caja` |
| red | procedimiento | `dbo.sp_vx_sonda_historial_v2` | `red.sonda_historial` |
| red | vista | `dbo.vw_LecturasInversor_v2` | `red.LecturasInversor` |
| red | vista | `dbo.vw_NodoEquiposVigente_v2` | `red.NodoEquiposVigente` |
| red | vista | `dbo.vw_ResumenMensualCaja_v2` | `red.ResumenMensualCaja` |
| retencion | función | `dbo.fn_vx_detalle_filas_mes_v2` | `retencion.detalle_filas_mes` |
| retencion | función | `dbo.fn_vx_modo_demo_v2` | `retencion.modo_demo` |
| retencion | procedimiento | `dbo.sp_vx_guardado_aplicar_v2` | `retencion.aplicar_guardado` |
| retencion | procedimiento | `dbo.sp_vx_cierre_mes_archivar_v2` | `retencion.archivar_cierre_mes` |
| retencion | procedimiento | `dbo.sp_vx_restauracion_comparar_v2` | `retencion.comparar_restauracion` |
| retencion | procedimiento | `dbo.sp_vx_compilacion_datos_v2` | `retencion.compilacion_datos` |
| retencion | procedimiento | `dbo.sp_vx_compilacion_mensual_v2` | `retencion.compilacion_mensual` |
| retencion | procedimiento | `dbo.sp_vx_purga_ejecutar_v2` | `retencion.ejecutar_purga` |
| retencion | procedimiento | `dbo.sp_vx_retencion_umbral_guardar_v2` | `retencion.guardar_umbral` |
| retencion | procedimiento | `dbo.sp_vx_archivo_mensual_listar_v2` | `retencion.listar_archivo_mensual` |
| retencion | procedimiento | `dbo.sp_vx_compilaciones_listar_v2` | `retencion.listar_compilaciones` |
| retencion | procedimiento | `dbo.sp_vx_espacio_obtener_v2` | `retencion.obtener_espacio` |
| retencion | procedimiento | `dbo.sp_vx_resumen_diario_recalcular_v2` | `retencion.recalcular_resumen_diario` |
| retencion | procedimiento | `dbo.sp_vx_archivo_mensual_registrar_v2` | `retencion.registrar_archivo_mensual` |
| retencion | procedimiento | `dbo.sp_vx_copia_archivo_registrar_v2` | `retencion.registrar_copia_archivo` |
| retencion | procedimiento | `dbo.sp_vx_restablecer_demo_v2` | `retencion.restablecer_demo` |
| seguridad | función | `dbo.fn_vx_nivel_pestana_v2` | `seguridad.nivel_pestana` |
| seguridad | procedimiento | `dbo.sp_vx_usuario_area_asignar_v2` | `seguridad.asignar_usuario_area` |
| seguridad | procedimiento | `dbo.sp_vx_auditar_v2` | `seguridad.auditar` |
| seguridad | procedimiento | `dbo.sp_vx_equipo_rol_cambiar_v2` | `seguridad.cambiar_equipo_rol` |
| seguridad | procedimiento | `dbo.sp_vx_password_cambiar_v2` | `seguridad.cambiar_password` |
| seguridad | procedimiento | `dbo.sp_vx_usuario_crear_v2` | `seguridad.crear_usuario` |
| seguridad | procedimiento | `dbo.sp_vx_permiso_guardar_v2` | `seguridad.guardar_permiso` |
| seguridad | procedimiento | `dbo.sp_vx_permisos_pestana_guardar_v2` | `seguridad.guardar_permisos_pestana` |
| seguridad | procedimiento | `dbo.sp_vx_permisos_rol_guardar_v2` | `seguridad.guardar_permisos_rol` |
| seguridad | procedimiento | `dbo.sp_vx_punto_acceso_guardar_v2` | `seguridad.guardar_punto_acceso` |
| seguridad | procedimiento | `dbo.sp_vx_rol_guardar_v2` | `seguridad.guardar_rol` |
| seguridad | procedimiento | `dbo.sp_vx_usuario_guardar_v2` | `seguridad.guardar_usuario` |
| seguridad | procedimiento | `dbo.sp_vx_auditoria_listar_v2` | `seguridad.listar_auditoria` |
| seguridad | procedimiento | `dbo.sp_vx_permisos_pestana_listar_v2` | `seguridad.listar_permisos_pestana` |
| seguridad | procedimiento | `dbo.sp_vx_login_obtener_usuario_v2` | `seguridad.obtener_login_usuario` |
| seguridad | procedimiento | `dbo.sp_vx_login_registrar_resultado_v2` | `seguridad.registrar_login_resultado` |
| seguridad | procedimiento | `dbo.sp_vx_password_restablecer_admin_v2` | `seguridad.restablecer_password_admin` |
| seguridad | procedimiento | `dbo.sp_vx_resumen_diario_control_v2` | `seguridad.resumen_diario_control` |
| seguridad | procedimiento | `dbo.sp_vx_actor_verificar_v2` | `seguridad.verificar_actor` |
| seguridad | procedimiento | `dbo.sp_vx_permiso_seccion_verificar_v2` | `seguridad.verificar_permiso_seccion` |

## Tablas (68)

| Módulo | Nombre actual | Nombre propuesto |
|---|---|---|
| bandeja | `v2.CambiosEstado` | `bandeja.CambiosEstado` |
| bandeja | `v2.CasosGestion` | `bandeja.CasosGestion` |
| bandeja | `v2.CausasParo` | `bandeja.CausasParo` |
| bandeja | `v2.Eventos` | `bandeja.Eventos` |
| bandeja | `v2.Paros` | `bandeja.Paros` |
| bandeja | `v2.SesionesMarcha` | `bandeja.SesionesMarcha` |
| energia | `v2.CostosUnitarios` | `energia.CostosUnitarios` |
| energia | `v2.LecturasMedidorEnergia` | `energia.LecturasMedidorEnergia` |
| energia | `v2.PreciosProducto` | `energia.PreciosProducto` |
| mantenimiento | `v2.CargasOrdenesMant` | `mantenimiento.CargasOrdenesMantenimiento` |
| mantenimiento | `v2.CiclosMotor` | `mantenimiento.CiclosMotor` |
| mantenimiento | `v2.CodigosFalla` | `mantenimiento.CodigosFalla` |
| mantenimiento | `v2.Componentes` | `mantenimiento.Componentes` |
| mantenimiento | `v2.FuncionesMotor` | `mantenimiento.FuncionesMotor` |
| mantenimiento | `v2.HistorialPlanes` | `mantenimiento.HistorialPlanes` |
| mantenimiento | `v2.Intervenciones` | `mantenimiento.Intervenciones` |
| mantenimiento | `v2.IntervencionPersonal` | `mantenimiento.IntervencionPersonal` |
| mantenimiento | `v2.IntervencionRepuestos` | `mantenimiento.IntervencionRepuestos` |
| mantenimiento | `v2.Motores` | `mantenimiento.Motores` |
| mantenimiento | `v2.PlanesMantenimiento` | `mantenimiento.PlanesMantenimiento` |
| mantenimiento | `v2.PreciosRepuesto` | `mantenimiento.PreciosRepuesto` |
| mantenimiento | `v2.Repuestos` | `mantenimiento.Repuestos` |
| planta | `v2.AsignacionesEquipo` | `planta.AsignacionesEquipo` |
| planta | `v2.BloquesEstado` | `planta.BloquesEstado` |
| planta | `v2.Catalogos` | `planta.Catalogos` |
| planta | `v2.Equipos` | `planta.Equipos` |
| planta | `v2.MovimientosEquipo` | `planta.MovimientosEquipo` |
| planta | `v2.Parametros` | `planta.Parametros` |
| planta | `v2.Plantas` | `planta.Plantas` |
| planta | `v2.ResumenDiarioCaja` | `planta.ResumenDiarioCaja` |
| planta | `v2.ResumenDiarioEquipo` | `planta.ResumenDiarioEquipo` |
| planta | `v2.Sistemas` | `planta.Sistemas` |
| planta | `v2.TiposEquipo` | `planta.TiposEquipo` |
| planta | `v2.Ubicaciones` | `planta.Ubicaciones` |
| planta | `v2.Umbrales` | `planta.Umbrales` |
| planta | `v2.Variables` | `planta.Variables` |
| produccion | `v2.CalendarioSistemas` | `produccion.CalendarioSistemas` |
| produccion | `v2.CapacidadFormato` | `produccion.CapacidadFormato` |
| produccion | `v2.CorridasLote` | `produccion.CorridasLote` |
| produccion | `v2.ProduccionFormatos` | `produccion.Formatos` |
| produccion | `v2.ProduccionLoteCierre` | `produccion.LoteCierre` |
| produccion | `v2.ProduccionLoteEquipo` | `produccion.LoteEquipo` |
| produccion | `v2.ProduccionLotes` | `produccion.Lotes` |
| produccion | `v2.ProduccionProductos` | `produccion.Productos` |
| produccion | `v2.ProgramasMensuales` | `produccion.ProgramasMensuales` |
| produccion | `v2.Tramos` | `produccion.Tramos` |
| red | `v2.Balizas` | `red.Balizas` |
| red | `v2.Cajas` | `red.Cajas` |
| red | `v2.EventosRed` | `red.EventosRed` |
| red | `v2.Inversores` | `red.Inversores` |
| red | `v2.LecturasInversor5min` | `red.LecturasInversorCada5Min` |
| red | `v2.LecturasNodo5min` | `red.LecturasNodoCada5Min` |
| red | `v2.MapaRegistrosInversor` | `red.MapaRegistrosInversor` |
| red | `v2.ModelosInversor` | `red.ModelosInversor` |
| red | `v2.Paquetes` | `red.Paquetes` |
| red | `v2.Sondas` | `red.Sondas` |
| retencion | `v2.ArchivosDetalle` | `retencion.ArchivosDetalle` |
| retencion | `v2.schema_migrations` | `retencion.BitacoraMigraciones` |
| retencion | `v2.GraficasGuardadas` | `retencion.GraficasGuardadas` |
| retencion | `v2.MapaLlaves` | `retencion.MapaLlaves` |
| retencion | `v2.TareasProgramadas` | `retencion.TareasProgramadas` |
| seguridad | `v2.Auditoria` | `seguridad.Auditoria` |
| seguridad | `v2.Permisos` | `seguridad.Permisos` |
| seguridad | `v2.PuntosAcceso` | `seguridad.PuntosAcceso` |
| seguridad | `v2.Roles` | `seguridad.Roles` |
| seguridad | `v2.Secciones` | `seguridad.Secciones` |
| seguridad | `v2.UsuarioRoles` | `seguridad.UsuarioRoles` |
| seguridad | `v2.Usuarios` | `seguridad.Usuarios` |